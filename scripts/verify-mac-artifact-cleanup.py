#!/usr/bin/env python3
"""Filesystem/process fixtures only: never launch an app or modify real artifacts."""
from __future__ import annotations

import importlib.util
import os
from pathlib import Path
import plistlib
import shutil
import signal
import subprocess
import sys
import tempfile
import unittest
from unittest import mock
import uuid


sys.dont_write_bytecode = True
SCRIPTS = Path(__file__).resolve().parent
SPEC = importlib.util.spec_from_file_location("seqra_artifact_cleanup", SCRIPTS / "cleanup-mac-artifacts.py")
if SPEC is None or SPEC.loader is None:
    raise RuntimeError("Cannot load cleanup implementation")
cleanup_module = importlib.util.module_from_spec(SPEC)
sys.modules[SPEC.name] = cleanup_module
SPEC.loader.exec_module(cleanup_module)


class ArtifactCleanupTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory(prefix="seqra-cleanup-test.", dir="/tmp")
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name).resolve()
        self.build = self.root / "DerivedData/Build"
        self.build.mkdir(parents=True)
        self.events = []
        self.calls = []

    def idle(self):
        return f"{os.getpid()} {os.getppid()} python3 cleanup-fixture\n{os.getppid()} 1 fixture-parent\n"

    def unregister(self, app):
        self.assertTrue(app.is_dir(), "unregister must happen before deletion")
        self.calls.append(app)
        self.events.append("unregister " + str(app))
        return 0, ""

    def dependencies(self, **overrides):
        return cleanup_module.Dependencies(processes=overrides.get("processes", self.idle),
                                           unregister=overrides.get("unregister", self.unregister))

    def run_cleanup(self, targets=None, **overrides):
        cleanup_module.cleanup(str(self.root), [str(path) for path in (targets or [self.build])],
                               self.dependencies(**overrides), self.events.append)

    def app(self, name="序格 测试.app"):
        app = self.build / "Products/Debug" / name
        (app / "Contents/Resources").mkdir(parents=True)
        (app / "Contents/Info.plist").write_bytes(plistlib.dumps({"CFBundleIdentifier": "com.seqra.audit.cleanup.fixture"}))
        (app / "Contents/Resources/generated.json").write_text('{"fixture":true}')
        (app / "Contents/Resources/compiled-source.swift").write_text("// disposable copied source")
        return app

    def test_unregister_before_deletion_and_retain_evidence(self):
        app = self.app()
        cache = self.root / "DerivedData/ModuleCache.noindex"
        cache.mkdir()
        (cache / "compiled.pcm").write_text("fixture")
        preserved = ["build.log", "image.png", "source.json", "source/App.swift", "data/seqra.sqlite",
                     "SeqraTests.xcresult/result", "DerivedData/Logs/Build/activity.xcactivitylog"]
        for relative in preserved:
            path = self.root / relative
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(relative)
        self.run_cleanup([self.build, cache])
        self.assertEqual(self.calls, [app])
        self.assertFalse(self.build.exists())
        self.assertFalse(cache.exists())
        for relative in preserved:
            self.assertEqual((self.root / relative).read_text(), relative)
        self.assertLess(next(i for i, event in enumerate(self.events) if event.startswith("unregister ")),
                        next(i for i, event in enumerate(self.events) if event.startswith("SEQRA_ARTIFACT_REMOVED")))

    def test_validates_entire_request_before_deleting(self):
        self.app()
        with self.assertRaises(cleanup_module.CleanupError):
            self.run_cleanup([self.build, self.root / "source"])
        self.assertTrue(self.build.exists())
        self.assertEqual(self.calls, [])

    def test_refuses_root_outside_and_protected_paths(self):
        for target in [self.root, self.root / "source", self.root / "home", self.root / "data",
                       self.root / "DerivedData", self.root / "Logs", self.root / "SeqraTests.xcresult",
                       self.root / "安装包/Debug", Path("/Applications/Seqra.app"),
                       SCRIPTS.parent / "native-mac/Seqra", SCRIPTS.parent / "安装包/Seqra-2.8.3"]:
            with self.subTest(target=target), self.assertRaises(cleanup_module.CleanupError):
                self.run_cleanup([target])
        self.assertTrue(self.build.exists())

    def test_symlink_target_and_component_refused(self):
        external = self.root / "protected"
        external.mkdir()
        marker = external / "keep"
        marker.write_text("protected")
        link = self.root / "Debug"
        link.symlink_to(external, target_is_directory=True)
        for target in [link, link / "Seqra.app"]:
            with self.subTest(target=target), self.assertRaises(cleanup_module.CleanupError):
                self.run_cleanup([target])
        self.assertEqual(marker.read_text(), "protected")

    def test_symlink_root_refused(self):
        link = Path("/tmp") / ("seqra-cleanup-link." + uuid.uuid4().hex)
        link.symlink_to(self.root, target_is_directory=True)
        self.addCleanup(link.unlink)
        with self.assertRaises(cleanup_module.CleanupError):
            cleanup_module.cleanup(str(link), [str(link / "DerivedData/Build")], self.dependencies())

    def test_nested_links_do_not_follow_external_destinations(self):
        app = self.app()
        protected = self.root / "retained-source"
        protected.mkdir()
        (protected / "keep.txt").write_text("keep")
        (app / "Contents/Resources/link").symlink_to(protected, target_is_directory=True)
        staging = self.root / "package-work/dmg-staging"
        staging.mkdir(parents=True)
        (staging / "Applications").symlink_to("/Applications", target_is_directory=True)
        self.run_cleanup([self.build, staging])
        self.assertEqual((protected / "keep.txt").read_text(), "keep")
        self.assertFalse(staging.exists())

    def test_embedded_logs_xcresult_data_or_dmg_block_parent_deletion(self):
        for relative in ["Logs/activity", "saved.xcresult/result", ".git/config", "seqra.sqlite", "seqra.sqlite-wal",
                         "native-planner-old.json", "delivery.dmg"]:
            with self.subTest(relative=relative):
                path = self.build / relative
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_text("retained")
                with self.assertRaises(cleanup_module.CleanupError):
                    self.run_cleanup()
                self.assertEqual(path.read_text(), "retained")
                shutil.rmtree(self.build)
                self.build.mkdir()

    def test_embedded_git_file_and_symlink_are_refused(self):
        git = self.build / ".git"
        git.write_text("gitdir: retained-source")
        with self.assertRaises(cleanup_module.CleanupError):
            self.run_cleanup()
        git.unlink()
        git.symlink_to(SCRIPTS.parent / ".git", target_is_directory=True)
        with self.assertRaises(cleanup_module.CleanupError):
            self.run_cleanup()
        self.assertTrue(git.is_symlink())

    def test_missing_targets_and_legal_missing_root_are_idempotent(self):
        shutil.rmtree(self.build)
        def forbidden():
            raise AssertionError("No process lookup needed for a missing target")
        self.run_cleanup(processes=forbidden)
        self.run_cleanup(processes=forbidden)
        missing = Path("/tmp") / ("seqra-cleanup-missing." + uuid.uuid4().hex)
        cleanup_module.cleanup(str(missing), [str(missing / "DerivedData/Build")],
                               self.dependencies(processes=forbidden), self.events.append)
        self.assertFalse(missing.exists())

    def test_ps_failure_empty_or_malformed_snapshot_retains_build(self):
        self.app()
        def unavailable():
            raise cleanup_module.CleanupError("fixture ps denied")
        for reader in [unavailable, lambda: "", lambda: "not a process table"]:
            with self.subTest(reader=reader), self.assertRaises(cleanup_module.CleanupError):
                self.run_cleanup(processes=reader)
        self.assertTrue(self.build.exists())
        self.assertEqual(self.calls, [])

    def test_active_app_and_build_process_refused(self):
        app = self.app()
        aliases = [str(self.root), str(self.root).replace("/private/tmp/", "/tmp/")]
        for alias in aliases:
            for command in [alias + "/DerivedData/Build/Products/Debug/序格 测试.app/Contents/MacOS/Seqra",
                            "/Applications/Xcode.app/Contents/Developer/usr/bin/xcodebuild -derivedDataPath " + alias + "/DerivedData"]:
                with self.subTest(command=command), self.assertRaises(cleanup_module.CleanupError):
                    self.run_cleanup(processes=lambda command=command: self.idle() + "987654 1 " + command + "\n")
        self.assertTrue(app.exists())
        self.assertEqual(self.calls, [])

    def test_unrelated_similar_prefix_does_not_block(self):
        command = f"987654 1 {self.root}-unrelated/Build/Other.app/Contents/MacOS/Other\n"
        self.run_cleanup(processes=lambda: self.idle() + command)
        self.assertFalse(self.build.exists())

    def test_unknown_unregister_error_retains_all_targets(self):
        self.app()
        cache = self.root / "module-cache"
        cache.mkdir()
        with self.assertRaises(cleanup_module.CleanupError):
            self.run_cleanup([self.build, cache], unregister=lambda app: (1, "registration error -50"))
        self.assertTrue(self.build.exists())
        self.assertTrue(cache.exists())

    def test_known_unregistered_error_is_logged_and_accepted(self):
        self.app()
        self.run_cleanup(unregister=lambda app: (255, "LSRegisterURL failed: -10814"))
        self.assertFalse(self.build.exists())
        self.assertTrue(any("NOT_REGISTERED" in event and "-10814" in event for event in self.events))

    def test_mixed_unregister_error_is_not_accepted(self):
        self.app()
        with self.assertRaises(cleanup_module.CleanupError):
            self.run_cleanup(unregister=lambda app: (1, "errors -10814 and -50"))
        self.assertTrue(self.build.exists())

    def test_process_starting_during_unregister_prevents_delete(self):
        app = self.app()
        snapshots = iter([self.idle(), self.idle() + f"987654 1 {app}/Contents/MacOS/Seqra\n"])
        with self.assertRaises(cleanup_module.CleanupError):
            self.run_cleanup(processes=lambda: next(snapshots))
        self.assertTrue(app.exists())

    def test_app_appearing_after_initial_inventory_is_not_deleted_unregistered(self):
        first = self.app()
        def add_app(app):
            self.app("newly-produced.app")
            return self.unregister(app)
        with self.assertRaises(cleanup_module.CleanupError):
            self.run_cleanup(unregister=add_app)
        self.assertTrue(first.exists())
        self.assertTrue((first.parent / "newly-produced.app").exists())
        self.assertEqual(self.calls, [first])

    def test_symlink_substitution_after_unregister_is_refused(self):
        self.app()
        preserved = self.root / "kept-build"
        outside = self.root / "protected"
        outside.mkdir()
        (outside / "keep").write_text("keep")
        def replace(app):
            self.build.rename(preserved)
            self.build.symlink_to(outside, target_is_directory=True)
            return 0, ""
        with self.assertRaises(cleanup_module.CleanupError):
            self.run_cleanup(unregister=replace)
        self.assertEqual((outside / "keep").read_text(), "keep")
        self.assertTrue(preserved.exists())

    def test_production_tool_paths_ignore_environment_overrides(self):
        with mock.patch.dict(os.environ, {"SEQRA_PS": "/fake/ps", "SEQRA_LSREGISTER": "/fake/lsregister"}), \
             mock.patch.object(cleanup_module.subprocess, "run", return_value=subprocess.CompletedProcess([], 0, self.idle(), "")) as run:
            cleanup_module.process_snapshot()
            self.assertEqual(run.call_args.args[0][0], "/bin/ps")
            cleanup_module.unregister_application(self.root / "Debug/fixture.app")
            self.assertEqual(run.call_args.args[0][0], str(cleanup_module.LSREGISTER))

    def test_cli_has_no_fake_tool_switch(self):
        result = subprocess.run(["/usr/bin/python3", "-I", str(SCRIPTS / "cleanup-mac-artifacts.py"),
                                 "--root", str(self.root), str(self.build), "--ps", "/fake/ps"], capture_output=True, text=True)
        self.assertEqual(result.returncode, 2)
        self.assertTrue(self.build.exists())

    def test_production_cli_with_real_ps_only_removes_fixture_cache(self):
        (self.build / "compiled.o").write_text("isolated fixture")
        evidence = self.root / "build.log"
        evidence.write_text("preserved")
        result = subprocess.run(["/usr/bin/python3", "-I", str(SCRIPTS / "cleanup-mac-artifacts.py"),
                                 "--root", str(self.root), str(self.build)], capture_output=True, text=True, timeout=15)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertFalse(self.build.exists())
        self.assertEqual(evidence.read_text(), "preserved")

    def shell(self, body, fail_unregister=False):
        harness = self.root / "harness"
        harness.mkdir(exist_ok=True)
        helper = harness / "mac-artifact-cleanup.sh"
        shutil.copyfile(SCRIPTS / helper.name, helper)
        # Test-only module wrapper alongside an unchanged helper copy. Production
        # accepts no env/CLI tool overrides and never imports this fixture.
        wrapper = harness / "cleanup-mac-artifacts.py"
        wrapper.write_text("\n".join([
            "import importlib.util, os, sys",
            "sys.dont_write_bytecode = True",
            f"spec = importlib.util.spec_from_file_location('fixture_cleanup', {str(SCRIPTS / 'cleanup-mac-artifacts.py')!r})",
            "module = importlib.util.module_from_spec(spec)",
            "sys.modules[spec.name] = module",
            "spec.loader.exec_module(module)",
            "def processes(): return f'{os.getpid()} {os.getppid()} fixture-python\\n{os.getppid()} 1 fixture-shell\\n'",
            f"deps = module.Dependencies(processes=processes, unregister=lambda app: {(1, 'fixture -50') if fail_unregister else (0, '')!r})",
            "raise SystemExit(module.main(dependencies=deps))",
        ]) + "\n")
        prefix = 'set -euo pipefail\nsource "$1"\nseqra_register_cleanup "$2" "$2/DerivedData/Build"\n'
        command = ["/bin/bash", "-c", prefix + body, "cleanup-test", str(helper), str(self.root)]
        process = subprocess.Popen(command, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                                   text=True, start_new_session=True)
        try:
            stdout, stderr = process.communicate(timeout=15)
            return subprocess.CompletedProcess(command, process.returncode, stdout, stderr)
        finally:
            # Even an intentionally failing relay test must not leave its own
            # sleep process behind. This group contains only this shell fixture.
            try:
                os.killpg(process.pid, signal.SIGKILL)
            except ProcessLookupError:
                pass
            process.wait()

    def test_shell_success_cleans_and_keeps_zero(self):
        self.app()
        result = self.shell("exit 0\n")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertFalse(self.build.exists())

    def test_shell_preserves_original_failure(self):
        self.app()
        result = self.shell("exit 37\n")
        self.assertEqual(result.returncode, 37, result.stdout + result.stderr)
        self.assertFalse(self.build.exists())

    def test_shell_cleanup_failure_changes_success_to_failure(self):
        self.app()
        result = self.shell("exit 0\n", fail_unregister=True)
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        self.assertTrue(self.build.exists())

    def test_shell_cleanup_failure_does_not_replace_original_error(self):
        self.app()
        result = self.shell("exit 37\n", fail_unregister=True)
        self.assertEqual(result.returncode, 37, result.stdout + result.stderr)
        self.assertTrue(self.build.exists())

    def test_shell_signals_keep_signal_failure_and_run_cleanup(self):
        for signal, status in [("INT", 130), ("TERM", 143)]:
            with self.subTest(signal=signal):
                self.build.mkdir(parents=True, exist_ok=True)
                result = self.shell(f"kill -{signal} $$\nexit 0\n")
                self.assertEqual(result.returncode, status, result.stdout + result.stderr)
                self.assertFalse(self.build.exists())

    def test_explicit_cleanup_returns_and_exit_cleanup_is_idempotent(self):
        result = self.shell('seqra_cleanup_registered\nprintf continued > "$2/continued.log"\n')
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertEqual((self.root / "continued.log").read_text(), "continued")
        self.assertIn("SEQRA_ARTIFACT_CLEANUP_NOOP", result.stdout)

    def test_caller_can_append_an_explicit_product_target(self):
        product = self.root / "Debug"
        product.mkdir()
        result = self.shell('SEQRA_CLEANUP_TARGETS+=("$2/Debug")\n')
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertFalse(product.exists())

    def test_relay_must_be_this_shells_child(self):
        result = self.shell(f"SEQRA_CLEANUP_RELAY_PID={os.getpid()}\n")
        self.assertNotEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertTrue(self.build.exists())
        self.assertTrue("not this shell's child" in result.stderr or "Cannot verify ownership" in result.stderr)

    def test_owned_relay_is_stopped_and_waited_before_cleanup(self):
        result = self.shell('/bin/sleep 30 >/dev/null 2>&1 &\nSEQRA_CLEANUP_RELAY_PID=$!\nseqra_cleanup_registered\n[[ -z "$SEQRA_CLEANUP_RELAY_PID" ]]\n')
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertFalse(self.build.exists())


if __name__ == "__main__":
    result = unittest.TextTestRunner(verbosity=2).run(unittest.defaultTestLoader.loadTestsFromTestCase(ArtifactCleanupTests))
    if result.wasSuccessful():
        print(f"SEQRA_MAC_ARTIFACT_CLEANUP_TESTS_PASSED tests={result.testsRun}")
    raise SystemExit(0 if result.wasSuccessful() else 1)
