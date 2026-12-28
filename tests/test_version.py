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
    def choose(self, answers, current="stable", downloaded=True):
        app = ui.App([], install=False)
        app.menu = mock.Mock(side_effect=answers)
        app.wait = mock.Mock(return_value=downloaded)
        with mock.patch.object(ui.inst, "branch", return_value=current):
            return app.choose_version(), app.switch, app.menu.call_count

    def test_stable_by_default(self):
        self.assertEqual(self.choose([0]), (False, None, 1))

    def test_warning_can_be_refused(self):
        self.assertEqual(self.choose([1, 0]), (False, None, 2))

    def test_main_after_warning(self):
        switched, target, _ = self.choose([1, 1])
        self.assertTrue(switched)
        self.assertTrue(target.endswith("repo-main"))

    def test_failed_download_asks_again(self):
        self.assertEqual(self.choose([1, 1, 0], downloaded=False), (False, None, 3))

    def test_no_question_outside_stable(self):
        self.assertEqual(self.choose([], current="main"), (False, None, 0))

    def test_branch_of_a_clone(self):
        with tempfile.TemporaryDirectory() as folder:
            self.assertIsNone(ui.inst.branch(folder))
            for args in (["init", "-q", "-b", "main"],
                         ["-c", "user.name=t", "-c", "user.email=t@t", "commit", "-q", "--allow-empty", "-m", "x"]):
                subprocess.run(["git", "-C", folder] + args, check=True)
            self.assertEqual(ui.inst.branch(folder), "main")


if __name__ == "__main__":
    unittest.main()
