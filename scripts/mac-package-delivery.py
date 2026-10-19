#!/usr/bin/env python3
"""Create, verify and publish one Mac installer without replacing a delivery.

Only this helper owns its temporary installer.dmg. The shared artifact cleaner
continues to reject DMGs, including historical installers in build directories.
"""
from __future__ import annotations

import argparse
import errno
import hashlib
import os
from pathlib import Path
import re
import shutil
import signal
import stat
import subprocess
import sys
import tempfile
from typing import Callable


class DeliveryError(RuntimeError):
    pass


class Interrupted(BaseException):
    def __init__(self, signum: int):
        self.signum = signum


def no_links(path: Path) -> Path:
    if not path.is_absolute() or ".." in path.parts:
        raise DeliveryError("Expected an absolute path without '..': " + str(path))
    current = Path(path.anchor)
    for part in path.parts[1:]:
        current /= part
        if current.is_symlink():
            raise DeliveryError("Refusing a symlink path: " + str(current))
    return path


def delivery_root(source_root: Path) -> Path:
    source_root = source_root.resolve(strict=True)
    if not source_root.is_dir():
        raise DeliveryError("Source root is not a directory")

    def common_dir(root: Path) -> Path | None:
        result = subprocess.run(["git", "-C", str(root), "rev-parse", "--git-common-dir"],
                                text=True, capture_output=True, timeout=15)
        if result.returncode:
            return None
        path = Path(result.stdout.strip())
        return (path if path.is_absolute() else root / path).resolve()

    try:
        common = common_dir(source_root)
        # A linked worktree shares the main checkout's .git directory. Verify
        # the candidate instead of deriving the output from the worktree path.
        if common is not None and common.name == ".git":
            candidate = common.parent
            if common_dir(candidate) == common:
                return candidate
    except FileNotFoundError:
        pass  # A source-only checkout can be packaged without Git installed.
    # Standalone/separate-git-dir and source-only checkouts own their delivery.
    return source_root


def destination_for(source_root: Path, version: str) -> Path:
    if not re.fullmatch(r"[0-9][A-Za-z0-9.+_-]*", version):
        raise DeliveryError("Invalid installer version: " + version)
    return delivery_root(source_root) / "安装包" / ("序格-" + version + "-arm64.dmg")


def require_absent_destination(destination: Path) -> None:
    no_links(destination.parent)
    if os.path.lexists(destination):
        raise DeliveryError("Existing installer is protected; refusing to overwrite: " + str(destination))
    if destination.suffix != ".dmg":
        raise DeliveryError("Destination must be a DMG")


def checked_work_root(root: Path) -> Path:
    no_links(root)
    if (root.parent != Path("/tmp").resolve() or
            not re.fullmatch(r"seqra-mac-package\.[A-Za-z0-9_-]+", root.name)):
        raise DeliveryError("Expected this run's /tmp/seqra-mac-package.* directory")
    info = root.stat()
    if not stat.S_ISDIR(info.st_mode) or info.st_uid != os.getuid() or info.st_mode & 0o077:
        raise DeliveryError("Package work directory must be private and owned by this user")
    return root


def run_command(command: list[str]) -> None:
    # On interruption, terminate the hdiutil process group before removing its
    # output. The shell's cleanup relay waits for this helper before app cleanup.
    process = subprocess.Popen(command, start_new_session=True)
    try:
        result = process.wait()
        if result:
            raise subprocess.CalledProcessError(result, command)
    except BaseException:
        if process.poll() is None:
            os.killpg(process.pid, signal.SIGTERM)
            try:
                process.wait(timeout=2)
            except subprocess.TimeoutExpired:
                os.killpg(process.pid, signal.SIGKILL)
                process.wait(timeout=1)
        raise


def digest(path: Path) -> bytes:
    result = hashlib.sha256()
    with path.open("rb") as source:
        for chunk in iter(lambda: source.read(1024 * 1024), b""):
            result.update(chunk)
    return result.digest()


def publish_verified(source: Path, destination: Path) -> None:
    """Atomic creation, never rename/replace over an existing destination."""
    require_absent_destination(destination)
    no_links(source)
    if not stat.S_ISREG(source.stat().st_mode):
        raise DeliveryError("Verified installer is not a regular file")
    destination.parent.mkdir(parents=True, exist_ok=True)
    no_links(destination.parent)
    try:
        # The successful link is the publication point. EEXIST, including a
        # concurrent publisher, is a failure that leaves its installer intact.
        os.link(source, destination)
    except OSError as error:
        if error.errno != errno.EXDEV:
            raise
        # Cross-volume delivery requires one exclusive partial file on the
        # destination filesystem before the same no-replace publication step.
        descriptor, name = tempfile.mkstemp(prefix=".seqra-publish-", suffix=".partial", dir=destination.parent)
        partial = Path(name)
        try:
            with os.fdopen(descriptor, "wb") as output, source.open("rb") as input_file:
                shutil.copyfileobj(input_file, output, length=1024 * 1024)
                output.flush()
                os.fsync(output.fileno())
            if digest(source) != digest(partial):
                raise DeliveryError("Copied installer failed SHA256 verification")
            os.chmod(partial, 0o644)
            os.link(partial, destination)
        finally:
            partial.unlink(missing_ok=True)
    print("SEQRA_DMG_PUBLISHED " + str(destination), flush=True)


def create_and_publish(root: Path, destination: Path,
                       runner: Callable[[list[str]], None] = run_command) -> None:
    root = checked_work_root(root)
    staging = no_links(root / "dmg-staging")
    if not staging.is_dir():
        raise DeliveryError("Missing this run's DMG staging directory")
    temporary = root / "installer.dmg"
    if os.path.lexists(temporary):
        raise DeliveryError("Refusing to reuse a pre-existing temporary installer")
    require_absent_destination(destination)
    print("SEQRA_DMG_TEMP_REGISTERED " + str(temporary), flush=True)
    try:
        runner(["hdiutil", "create", "-volname", "序格", "-srcfolder", str(staging), "-format", "UDZO", str(temporary)])
        runner(["hdiutil", "verify", str(temporary)])
        publish_verified(temporary, destination)
    finally:
        # This exact leaf was absent before this operation in a private owned
        # directory. No scan, glob, historic DMG or delivery file is deleted.
        temporary.unlink(missing_ok=True)
        print("SEQRA_DMG_TEMP_CLEANUP_PASSED " + str(temporary), flush=True)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=["destination", "deliver"])
    parser.add_argument("--source-root", required=True, type=Path)
    parser.add_argument("--version", required=True)
    parser.add_argument("--work-root", type=Path)
    arguments = parser.parse_args()

    def interrupt(signum, _frame):
        # A second signal must not interrupt the bounded child shutdown/finally.
        signal.signal(signal.SIGINT, signal.SIG_IGN)
        signal.signal(signal.SIGTERM, signal.SIG_IGN)
        raise Interrupted(signum)

    signal.signal(signal.SIGINT, interrupt)
    signal.signal(signal.SIGTERM, interrupt)
    try:
        destination = destination_for(arguments.source_root, arguments.version)
        require_absent_destination(destination)
        if arguments.action == "destination":
            print(destination)
        else:
            if arguments.work_root is None:
                raise DeliveryError("deliver requires --work-root")
            create_and_publish(arguments.work_root, destination)
        return 0
    except Interrupted as error:
        print("SEQRA_DMG_DELIVERY_INTERRUPTED signal=" + str(error.signum), file=sys.stderr)
        return 128 + error.signum
    except (DeliveryError, OSError, subprocess.SubprocessError) as error:
        print("SEQRA_DMG_DELIVERY_FAILED: " + str(error), file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
