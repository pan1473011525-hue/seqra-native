#!/usr/bin/env python3
"""Packaging path/failure fixtures: no Xcode build, real app or real DMG."""
from __future__ import annotations

import errno
import importlib.util
import os
from pathlib import Path
import shutil
import signal
import subprocess
import sys
import tempfile
import unittest
from unittest import mock

sys.dont_write_bytecode = True
SCRIPTS = Path(__file__).resolve().parent
SPEC = importlib.util.spec_from_file_location("seqra_package_delivery", SCRIPTS / "mac-package-delivery.py")
if SPEC is None or SPEC.loader is None:
    raise RuntimeError("Cannot load package delivery helper")
delivery = importlib.util.module_from_spec(SPEC)
sys.modules[SPEC.name] = delivery
SPEC.loader.exec_module(delivery)


class PackageDeliveryTests(unittest.TestCase):
    def setUp(self):
        self.fixture = tempfile.TemporaryDirectory(prefix="seqra-package-tests.", dir="/tmp")
        self.addCleanup(self.fixture.cleanup)
        self.base = Path(self.fixture.name).resolve()
        self.work = tempfile.TemporaryDirectory(prefix="seqra-mac-package.", dir="/tmp")
        self.addCleanup(self.work.cleanup)
        self.root = Path(self.work.name).resolve()
        (self.root / "dmg-staging").mkdir()
        self.destination = self.base / "主项目 空格/安装包/序格-1.2.3-arm64.dmg"
        self.calls = []

    def runner(self, command):
        self.calls.append(command)
        if command[1] == "create":
            Path(command[-1]).write_bytes(b"verified installer fixture")
        elif command[1] == "verify":
            self.assertTrue(Path(command[-1]).is_file())

    def run_delivery(self, runner=None):
        delivery.create_and_publish(self.root, self.destination, runner or self.runner)

    def cross_volume(self, source, target):
        if Path(source) == self.root / "installer.dmg":
            raise OSError(errno.EXDEV, "fixture different filesystem")
        return self.original_link(source, target)

    def test_real_git_worktree_with_chinese_and_spaces_delivers_to_primary(self):
        primary = self.base / "主项目 有空格"
        worktree = self.base / "managed/工作树 有空格"
        primary.mkdir()
        def git(*args):
            return subprocess.run(["git", "-C", str(primary), *args], check=True, text=True, capture_output=True)
        git("init", "-b", "main")
        (primary / "readme").write_text("fixture")
        git("add", "readme")
        git("-c", "user.name=Fixture", "-c", "user.email=fixture@example.invalid", "commit", "-m", "fixture")
        git("worktree", "add", "-b", "fixture", str(worktree))
        self.assertEqual(delivery.delivery_root(worktree), primary)
        self.assertEqual(delivery.destination_for(worktree, "1.2.3"), primary / "安装包/序格-1.2.3-arm64.dmg")
        self.assertEqual(delivery.delivery_root(primary), primary)

    def test_source_only_checkout_falls_back_to_itself(self):
        source = self.base / "源码 无Git"
        source.mkdir()
        self.assertEqual(delivery.delivery_root(source), source)

    def test_current_checkout_uses_its_actual_git_common_directory(self):
        common = subprocess.run(["git", "-C", str(SCRIPTS.parent), "rev-parse", "--path-format=absolute", "--git-common-dir"],
                                check=True, text=True, capture_output=True).stdout.strip()
        self.assertEqual(delivery.delivery_root(SCRIPTS.parent), Path(common).parent)

    def test_invalid_version_cannot_escape_delivery_directory(self):
        for value in ["", "../old", "1.0/other", "1.0\nextra", "-overwrite"]:
            with self.subTest(value=value), self.assertRaises(delivery.DeliveryError):
                delivery.destination_for(self.base, value)

    def test_existing_destination_is_protected_before_create(self):
        self.destination.parent.mkdir(parents=True)
        self.destination.write_bytes(b"historical")
        with self.assertRaises(delivery.DeliveryError):
            self.run_delivery()
        self.assertEqual(self.destination.read_bytes(), b"historical")
        self.assertEqual(self.calls, [])

    def test_dangling_destination_link_and_parent_link_are_refused(self):
        self.destination.parent.mkdir(parents=True)
        self.destination.symlink_to(self.base / "missing")
        with self.assertRaises(delivery.DeliveryError):
            self.run_delivery()
        self.assertTrue(self.destination.is_symlink())
        self.destination.unlink()
        outside = self.base / "outside"; outside.mkdir()
        linked = self.base / "linked"; linked.symlink_to(outside, target_is_directory=True)
        with self.assertRaises(delivery.DeliveryError):
            delivery.create_and_publish(self.root, linked / "fixture.dmg", self.runner)
        self.assertEqual(list(outside.iterdir()), [])

    def test_success_verifies_before_atomic_publish_and_removes_only_temporary(self):
        historic = self.root / "historical.dmg"; historic.write_bytes(b"keep")
        evidence = self.root / "package.log"; evidence.write_text("keep logs")
        self.run_delivery()
        self.assertEqual([command[1] for command in self.calls], ["create", "verify"])
        self.assertEqual(self.destination.read_bytes(), b"verified installer fixture")
        self.assertFalse((self.root / "installer.dmg").exists())
        self.assertEqual(historic.read_bytes(), b"keep")
        self.assertEqual(evidence.read_text(), "keep logs")

    def test_preexisting_temporary_image_is_never_deleted(self):
        temporary = self.root / "installer.dmg"; temporary.write_bytes(b"not ours")
        with self.assertRaises(delivery.DeliveryError):
            self.run_delivery()
        self.assertEqual(temporary.read_bytes(), b"not ours")

    def test_create_and_verify_failures_never_publish_and_clean_partial_image(self):
        for failing_step in ["create", "verify"]:
            def failing(command):
                self.runner(command)
                if command[1] == failing_step:
                    raise subprocess.CalledProcessError(1, command)
            with self.subTest(step=failing_step), self.assertRaises(subprocess.CalledProcessError):
                self.run_delivery(failing)
            self.assertFalse((self.root / "installer.dmg").exists())
            self.assertFalse(self.destination.exists())

    def test_concurrent_publisher_wins_without_overwrite(self):
        original_link = os.link
        def race(source, destination):
            self.destination.write_bytes(b"concurrent official installer")
            original_link(source, destination)
        with mock.patch.object(delivery.os, "link", side_effect=race), self.assertRaises(FileExistsError):
            self.run_delivery()
        self.assertEqual(self.destination.read_bytes(), b"concurrent official installer")
        self.assertFalse((self.root / "installer.dmg").exists())

    def test_cross_volume_copy_is_verified_published_and_partial_is_removed(self):
        self.original_link = os.link
        self.destination.parent.mkdir(parents=True)
        unrelated = self.destination.parent / ".seqra-publish-historical.partial"
        unrelated.write_bytes(b"keep")
        with mock.patch.object(delivery.os, "link", side_effect=self.cross_volume):
            self.run_delivery()
        self.assertEqual(self.destination.read_bytes(), b"verified installer fixture")
        self.assertEqual(list(self.destination.parent.glob("*.partial")), [unrelated])
        self.assertEqual(unrelated.read_bytes(), b"keep")

    def test_failed_cross_volume_copy_cleans_exclusive_partial_only(self):
        self.original_link = os.link
        def fail_copy(source, output, **_):
            output.write(b"incomplete")
            raise OSError("fixture copy failure")
        with mock.patch.object(delivery.os, "link", side_effect=self.cross_volume), \
             mock.patch.object(delivery.shutil, "copyfileobj", side_effect=fail_copy), self.assertRaises(OSError):
            self.run_delivery()
        self.assertFalse(self.destination.exists())
        self.assertEqual(list(self.destination.parent.glob("*.partial")), [])
        self.assertFalse((self.root / "installer.dmg").exists())

    def test_cross_volume_digest_mismatch_is_not_published(self):
        self.original_link = os.link
        with mock.patch.object(delivery.os, "link", side_effect=self.cross_volume), \
             mock.patch.object(delivery, "digest", side_effect=[b"source", b"changed"]), self.assertRaises(delivery.DeliveryError):
            self.run_delivery()
        self.assertFalse(self.destination.exists())
        self.assertEqual(list(self.destination.parent.glob("*.partial")), [])

    def test_cross_volume_publish_collision_preserves_winner_and_cleans_partial(self):
        original_link = os.link
        def race(source, target):
            if Path(source) == self.root / "installer.dmg":
                raise OSError(errno.EXDEV, "fixture cross volume")
            self.destination.write_bytes(b"winner")
            original_link(source, target)
        with mock.patch.object(delivery.os, "link", side_effect=race), self.assertRaises(FileExistsError):
            self.run_delivery()
        self.assertEqual(self.destination.read_bytes(), b"winner")
        self.assertEqual(list(self.destination.parent.glob("*.partial")), [])

    def test_unowned_public_or_symlink_work_root_is_rejected(self):
        with self.assertRaises(delivery.DeliveryError):
            delivery.create_and_publish(self.base, self.destination, self.runner)
        self.root.chmod(0o755)
        with self.assertRaises(delivery.DeliveryError):
            self.run_delivery()
        self.root.chmod(0o700)
        alias = self.base / "work-link"; alias.symlink_to(self.root, target_is_directory=True)
        with self.assertRaises(delivery.DeliveryError):
            delivery.create_and_publish(alias, self.destination, self.runner)

    def test_sigterm_stops_image_writer_before_temporary_cleanup(self):
        # Real processes exercise interruption; the writer creates only a text
        # fixture and sleeps. No hdiutil, mounted image or application is used.
        child_script = self.base / "interrupt-fixture.py"
        child_script.write_text('''import importlib.util, pathlib, signal, sys
spec = importlib.util.spec_from_file_location("delivery", sys.argv[1])
m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
def interrupt(signum, frame):
    signal.signal(signal.SIGTERM, signal.SIG_IGN)
    raise m.Interrupted(signum)
signal.signal(signal.SIGTERM, interrupt)
def run(command):
    writer = "import os,pathlib,sys,time; pathlib.Path(sys.argv[1]).write_bytes(b'partial'); print('WRITER ' + str(os.getpid()),flush=True); time.sleep(60)"
    m.run_command([sys.executable, "-c", writer, command[-1]])
try:
    m.create_and_publish(pathlib.Path(sys.argv[2]), pathlib.Path(sys.argv[3]), run)
except m.Interrupted as error:
    sys.exit(128 + error.signum)
''')
        process = subprocess.Popen([sys.executable, "-I", str(child_script), str(SCRIPTS / "mac-package-delivery.py"),
                                    str(self.root), str(self.destination)], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
        self.addCleanup(lambda: process.kill() if process.poll() is None else None)
        self.assertTrue(process.stdout.readline().startswith("SEQRA_DMG_TEMP_REGISTERED"))
        ready = process.stdout.readline(); self.assertTrue(ready.startswith("WRITER "), ready)
        writer_pid = int(ready.split()[1])
        process.send_signal(signal.SIGTERM)
        output, _ = process.communicate(timeout=6)
        self.assertEqual(process.returncode, 143, output)
        self.assertIn("SEQRA_DMG_TEMP_CLEANUP_PASSED", output)
        self.assertFalse((self.root / "installer.dmg").exists())
        self.assertFalse(self.destination.exists())
        with self.assertRaises(ProcessLookupError):
            os.kill(writer_pid, 0)

    def test_shell_collision_retains_history_and_records_cleanup_in_run_log(self):
        source = self.base / "script fixture 中文"
        (source / "scripts").mkdir(parents=True)
        (source / "native-mac/Seqra").mkdir(parents=True)
        (source / "native-mac/Seqra/AppBrand.swift").write_text('static let version = "1.2.3"\n')
        for name in ["package-native-mac.sh", "mac-package-delivery.py", "mac-artifact-cleanup.sh", "cleanup-mac-artifacts.py"]:
            shutil.copyfile(SCRIPTS / name, source / "scripts" / name)
        installer = source / "安装包/序格-1.2.3-arm64.dmg"
        installer.parent.mkdir(); installer.write_bytes(b"protected")
        result = subprocess.run(["bash", str(source / "scripts/package-native-mac.sh")],
                                text=True, capture_output=True, timeout=10)
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(installer.read_bytes(), b"protected")
        self.assertIn("refusing to overwrite", result.stdout)
        self.assertIn("SEQRA_ARTIFACT_CLEANUP_NOOP", result.stdout)
        evidence_line = next(line for line in result.stdout.splitlines() if line.startswith("Package evidence: "))
        log = Path(evidence_line.removeprefix("Package evidence: "))
        self.assertIn("refusing to overwrite", log.read_text())
        self.assertIn("SEQRA_ARTIFACT_CLEANUP_NOOP", log.read_text())
        print("RETAINED_PACKAGE_FIXTURE_LOG " + str(log))


if __name__ == "__main__":
    unittest.main(verbosity=2)
