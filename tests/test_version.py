import importlib.util
import os
import subprocess
import sys
import tempfile
import unittest
from unittest import mock

ROOT = os.path.join(os.path.dirname(__file__), "..")
sys.path[:0] = [ROOT, os.path.join(ROOT, "profile", "airootfs", "usr", "local", "bin")]
spec = importlib.util.spec_from_file_location("arven_install", os.path.join(ROOT, "arven-install.py"))
ui = importlib.util.module_from_spec(spec)
spec.loader.exec_module(ui)


class Version(unittest.TestCase):
    """ветку установщика выбирают в get.py, до клонирования."""

    def choose(self, answers, current="stable"):
        screen = mock.Mock()
        screen.menu = mock.Mock(side_effect=answers)
        return ui.get.choose_branch(screen, current)

    def test_main_needs_confirmation(self):
        self.assertEqual(self.choose([1, 1]), "main")
        self.assertEqual(self.choose([1, 0, 0]), "stable")
        self.assertEqual(self.choose([1, None, None]), "stable")

    def test_escape_keeps_the_branch(self):
        self.assertEqual(self.choose([None]), "stable")
        self.assertEqual(self.choose([None], current="dev"), "dev")

    def keys(self, *chunks):
        with mock.patch.object(ui.get.termios, "tcgetattr"), mock.patch.object(ui.get.termios, "tcsetattr"), \
                mock.patch.object(ui.get.tty, "setcbreak"), mock.patch("builtins.print"), \
                mock.patch.object(ui.get.os, "read", side_effect=[chunk.encode() for chunk in chunks]):
            return ui.get.wait_enter()

    def test_b_before_enter_asks_for_the_branch(self):
        self.assertFalse(self.keys("\n"))
        self.assertTrue(self.keys("b", "\n"))
        self.assertTrue(self.keys("и\n"))
        self.assertIsNone(self.keys(""))

    def test_arrows_are_not_b(self):
        self.assertFalse(self.keys("\x1b[B", "\x1b[[B", "\n"))

    def test_branch_of_a_clone(self):
        with tempfile.TemporaryDirectory() as folder:
            self.assertIsNone(ui.inst.branch(folder))
            for args in (["init", "-q", "-b", "main"],
                         ["-c", "user.name=t", "-c", "user.email=t@t", "commit", "-q", "--allow-empty", "-m", "x"]):
                subprocess.run(["git", "-C", folder] + args, check=True)
            self.assertEqual(ui.inst.branch(folder), "main")


if __name__ == "__main__":
    unittest.main()
