#!/usr/bin/env python3
"""Unregister and remove explicit, owned macOS build artifacts; retain evidence.

The CLI accepts paths only, not replacement tools. Tests import this module and
inject Dependencies directly, so no environment switch can disable process or
LaunchServices checks in a real build.
"""
from __future__ import annotations

import argparse
from dataclasses import dataclass
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
from typing import Callable, Optional


LSREGISTER = Path("/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister")
REPOSITORY = Path(__file__).resolve().parent.parent
TEMPORARY = Path("/tmp").resolve()
BUILD_NAMES = {
    "Build", "Intermediates", "Products", "Debug", "Release", "dmg-staging",
    "module-cache", ".swift-module-cache", "ModuleCache", "ModuleCache.noindex",
    "Index.noindex", "SDKStatCaches.noindex", "SDKExplicitPrecompiledModules",
    "CompilationCache.noindex",
}


class CleanupError(RuntimeError):
    pass


def process_snapshot() -> str:
    result = subprocess.run(["/bin/ps", "-axo", "pid=,ppid=,command=", "-ww"],
                            capture_output=True, text=True, timeout=15)
    if result.returncode:
        raise CleanupError("ps failed; artifacts were retained: " + result.stderr.strip())
    return result.stdout


def unregister_application(app: Path) -> tuple[int, str]:
    result = subprocess.run([str(LSREGISTER), "-u", str(app)], capture_output=True,
                            text=True, timeout=30)
    return result.returncode, (result.stdout + result.stderr).strip()


@dataclass(frozen=True)
class Dependencies:
    processes: Callable[[], str] = process_snapshot
    unregister: Callable[[Path], tuple[int, str]] = unregister_application


def absolute_without_links(value: str) -> Path:
    path = Path(value)
    if not path.is_absolute() or ".." in path.parts:
        raise CleanupError("Cleanup paths must be absolute without '..': " + value)
    # /tmp is macOS's system alias for /private/tmp. No other user-supplied
    # symlink, including a target or an intermediate component, is followed.
    if path.parts[:2] == ("/", "tmp"):
        path = TEMPORARY.joinpath(*path.parts[2:])
    current = Path(path.anchor)
    for part in path.parts[1:]:
        current /= part
        if current.is_symlink():
            raise CleanupError("Refusing symlink cleanup path: " + str(current))
    return path


def checked_root(value: str) -> Path:
    root = absolute_without_links(value)
    repository_build = absolute_without_links(str(REPOSITORY / "native-mac/build"))
    temporary_run = root.parent == TEMPORARY and re.fullmatch(r"seqra-[A-Za-z0-9][A-Za-z0-9._-]*", root.name)
    if root != repository_build and not temporary_run:
        raise CleanupError("Root is not this repository's build directory or a /tmp/seqra-* run: " + str(root))
    if root.exists() and (not root.is_dir() or root.stat().st_uid != os.getuid()):
        raise CleanupError("Cleanup root must be an owned directory: " + str(root))
    return root


def checked_target(root: Path, value: str) -> Path:
    target = absolute_without_links(value)
    try:
        parts = target.relative_to(root).parts
    except ValueError as error:
        raise CleanupError("Target escapes the registered root: " + str(target)) from error
    if not parts:
        raise CleanupError("Refusing to remove the cleanup root itself")
    if any(part in {"Logs", "安装包", "Applications", ".git"} or part.endswith(".xcresult") for part in parts):
        raise CleanupError("Refusing evidence or protected target: " + str(target))
    # Only these containers precede a known disposable build subtree. In
    # particular, 'source', 'home', 'data' and an entire DerivedData are refused.
    position = 1 if parts[0] == "package-work" else 0
    if position < len(parts) and parts[position] in {"DerivedData", "build"}:
        position += 1
    if position >= len(parts) or parts[position] not in BUILD_NAMES:
        raise CleanupError("Target is not an explicit build/cache subtree: " + str(target))
    return target


def inventory(target: Path) -> list[Path]:
    if not target.exists():
        return []
    if not target.is_dir():
        raise CleanupError("Build target must be a directory: " + str(target))
    apps = []
    # Never follow nested links, including dmg-staging/Applications and framework
    # version links. rmtree removes those links, never their external destination.
    def unreadable(error: OSError) -> None:
        raise CleanupError("Cannot inspect build target; artifacts were retained: " + str(error))
    for directory, subdirectories, files in os.walk(target, followlinks=False, onerror=unreadable):
        location = Path(directory)
        if location.name == "Logs" or location.name.endswith(".xcresult"):
            raise CleanupError("Build target contains retained evidence: " + str(location))
        if location.name == "安装包":
            raise CleanupError("Build target contains a delivery directory: " + str(location))
        if location.suffix == ".app":
            apps.append(location)
        for name in subdirectories + files:
            if name in {"Logs", ".git"} or name.endswith(".xcresult"):
                raise CleanupError("Build target contains retained evidence: " + str(location / name))
        for name in files:
            if name.endswith((".sqlite", ".sqlite-wal", ".sqlite-shm", ".dmg")) or (name.startswith("native-planner") and name.endswith(".json")):
                raise CleanupError("Build target contains product data or an installer: " + str(location / name))
        subdirectories[:] = [name for name in subdirectories if not (location / name).is_symlink()]
    return apps


def assert_idle(root: Path, snapshot: str) -> None:
    processes = {}
    for line in snapshot.splitlines():
        if not line.strip():
            continue
        match = re.fullmatch(r"\s*(\d+)\s+(\d+)\s+(.+)", line)
        if not match:
            raise CleanupError("Cannot parse ps snapshot; artifacts were retained")
        processes[int(match[1])] = (int(match[2]), match[3])
    if os.getpid() not in processes:
        raise CleanupError("ps snapshot does not include the cleanup process; artifacts were retained")
    # Our own CLI and shell ancestors legitimately contain target paths. All
    # other app/build processes using this root block deletion, including siblings.
    ignored = set()
    pid = os.getpid()
    while pid and pid not in ignored:
        ignored.add(pid)
        pid = processes.get(pid, (0, ""))[0]
    aliases = [str(root)]
    if root.is_relative_to(TEMPORARY):
        aliases.append("/tmp/" + str(root.relative_to(TEMPORARY)))
    build_command = re.compile(r"(?:^|[/\s])(?:xcodebuild|swiftc|swift-frontend|clang(?:\+\+)?|ld|ninja|make)(?:\s|$)")
    for pid, (_, command) in processes.items():
        if pid in ignored:
            continue
        matches_root = any(re.search(re.escape(alias) + r"(?=/|\s|['\"]|$)", command) for alias in aliases)
        if matches_root and (".app/" in command or ".app" in command or build_command.search(command)):
            raise CleanupError("Active app/build process uses the cleanup root (pid=" + str(pid) + "); artifacts were retained")


def cleanup(root_value: str, target_values: list[str], dependencies: Optional[Dependencies] = None,
            emit: Callable[[str], None] = print) -> None:
    dependencies = dependencies or Dependencies()
    root = checked_root(root_value)
    checked = sorted({checked_target(root, value) for value in target_values}, key=lambda path: (len(path.parts), str(path)))
    if not checked:
        raise CleanupError("At least one explicit build target is required")
    targets = []
    for target in checked:
        if not any(target.is_relative_to(parent) for parent in targets):
            targets.append(target)
    # Validate the whole request before unregistering or deleting anything.
    applications = []
    for target in targets:
        applications.extend(inventory(target))
    existing = [target for target in targets if target.exists()]
    if not existing:
        emit("SEQRA_ARTIFACT_CLEANUP_NOOP targets=" + str(len(targets)))
        return
    assert_idle(root, dependencies.processes())
    for app in sorted(set(applications), key=lambda path: (-len(path.parts), str(path))):
        absolute_without_links(str(app))
        status, detail = dependencies.unregister(app)
        # -10814 is kLSApplicationNotFoundErr: an existing temporary bundle may
        # never have been registered. No other failure is silently discarded.
        codes = re.findall(r"(?<![A-Za-z0-9])-\d{2,}\b", detail)
        if status and (not codes or set(codes) != {"-10814"}):
            raise CleanupError("LaunchServices unregister failed; artifacts were retained: " + str(app) + " status=" + str(status) + " " + detail)
        state = "UNREGISTERED" if status == 0 else "NOT_REGISTERED"
        emit("SEQRA_ARTIFACT_" + state + " " + str(app) + (" detail=" + detail if detail else ""))
    for target in existing:
        # Recheck after external tools run. A newly launched app or an injected
        # symlink must not turn a previously safe request into a destructive one.
        checked_target(root, str(target))
        current_applications = inventory(target)
        if any(app not in applications for app in current_applications):
            raise CleanupError("A new application appeared during cleanup; artifacts were retained: " + str(target))
        assert_idle(root, dependencies.processes())
        if not shutil.rmtree.avoids_symlink_attacks:
            raise CleanupError("This Python cannot safely remove build directory trees")
        shutil.rmtree(target)
        emit("SEQRA_ARTIFACT_REMOVED " + str(target))
    emit("SEQRA_ARTIFACT_CLEANUP_PASSED targets=" + str(len(existing)))


def main(argv: Optional[list[str]] = None, dependencies: Optional[Dependencies] = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", required=True)
    parser.add_argument("targets", nargs="+")
    arguments = parser.parse_args(argv)
    try:
        cleanup(arguments.root, arguments.targets, dependencies)
        return 0
    except (CleanupError, OSError, subprocess.SubprocessError) as error:
        print("SEQRA_ARTIFACT_CLEANUP_FAILED: " + str(error), file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
