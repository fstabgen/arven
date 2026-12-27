import importlib.machinery
import importlib.util
import pathlib
import tempfile
import unittest

path = str(pathlib.Path(__file__).resolve().parent.parent / "bin" / "arven-snapshot")
loader = importlib.machinery.SourceFileLoader("arven_snapshot", path)
tool = importlib.util.module_from_spec(importlib.util.spec_from_loader("arven_snapshot", loader))
loader.exec_module(tool)


class Rollback(unittest.TestCase):
    """btrfs подменён обычными папками: проверяется порядок действий."""

    def setUp(self):
        self.top = pathlib.Path(tempfile.mkdtemp())
        self.esp = pathlib.Path(tempfile.mkdtemp())
        (self.top / "@").mkdir()
        (self.top / "@" / "broken").write_text("x")
        snap = self.top / "@snapshots" / "2026-01-01_00-00-00"
        (snap / tool.STASH).mkdir(parents=True)
        (snap / "var/lib/pacman").mkdir(parents=True)
        (snap / "var/lib/pacman/db.lck").write_text("")
        (snap / tool.STASH / "vmlinuz-linux").write_text("old kernel")
        (self.esp / "vmlinuz-linux").write_text("new kernel")
        real, self.fail = tool.run, False
        self.addCleanup(setattr, tool, "run", real)

        def fake(*argv, check=True):
            if argv[2] == "snapshot":
                if self.fail:
                    raise tool.subprocess.CalledProcessError(1, argv)
                import shutil
                shutil.copytree(argv[3], argv[4])
        tool.run = fake

    def test_restores_system_and_kernel(self):
        tool.rollback(self.top, "2026-01-01_00-00-00", self.esp)
        self.assertEqual((self.esp / "vmlinuz-linux").read_text(), "old kernel")
        self.assertFalse((self.top / "@" / "var/lib/pacman/db.lck").exists())
        self.assertEqual(len(list(self.top.glob("@old-*/broken"))), 1)

    def test_failure_leaves_system_as_it_was(self):
        self.fail = True
        with self.assertRaises(tool.subprocess.CalledProcessError):
            tool.rollback(self.top, "2026-01-01_00-00-00", self.esp)
        self.assertTrue((self.top / "@" / "broken").exists())
        self.assertEqual((self.esp / "vmlinuz-linux").read_text(), "new kernel")

    def test_refuses_bad_names(self):
        for name in ("нет", "../@", ""):
            with self.assertRaises(SystemExit):
                tool.rollback(self.top, name, None)
        self.assertTrue((self.top / "@" / "broken").exists())

    def test_keeps_newest(self):
        self.assertEqual(tool.old_names(["b", "a", "c"], keep=2), ["a"])
        self.assertEqual(tool.old_names(["a"], keep=5), [])


if __name__ == "__main__":
    unittest.main()
