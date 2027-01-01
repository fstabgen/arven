import os
import shutil
import subprocess
import sys
import tempfile
import unittest
from importlib.machinery import SourceFileLoader
from importlib.util import module_from_spec, spec_from_loader
from pathlib import Path
from unittest import mock

ROOT = Path(__file__).resolve().parent.parent
loader = SourceFileLoader("arven_apply_zsh", str(ROOT / "bin" / "arven-apply"))
apply = module_from_spec(spec_from_loader(loader.name, loader))
loader.exec_module(apply)


@unittest.skipUnless(shutil.which("zsh") and shutil.which("git"), "нужны zsh и git")
class Zshrc(unittest.TestCase):
    def shell(self, commands):
        with tempfile.TemporaryDirectory() as home:
            shutil.copy(ROOT / "defaults" / "zshrc", Path(home) / ".zshrc")
            env = {"HOME": home, "ZDOTDIR": home, "PATH": os.environ["PATH"], "TERM": "xterm"}
            return subprocess.run(["zsh", "-ic", commands], env=env, cwd=home,
                                  capture_output=True, text=True, timeout=30)

    def test_loads_and_stays_quiet_inside_substitution(self):
        done = self.shell('cd /tmp; print -r -- "got=$(cd /; pwd)"')
        self.assertEqual(done.returncode, 0, done.stderr)
        self.assertEqual(done.stdout.strip(), "got=/")

    def test_prompt_shows_git_branch(self):
        done = self.shell('git init -q -b main repo && cd repo && vcs_info && print -r -- "$vcs_info_msg_0_"')
        self.assertIn("main", done.stdout, done.stderr)


class Seed(unittest.TestCase):
    def test_own_zshrc_is_kept(self):
        with tempfile.TemporaryDirectory() as home:
            rc = Path(home) / ".zshrc"
            rc.write_text("# моё\n", encoding="utf-8")
            with mock.patch.object(apply.Path, "home", return_value=Path(home)), \
                    mock.patch.object(apply, "CONFIG", Path(home) / ".config" / "arven"):
                apply.seed()
            self.assertEqual(rc.read_text(encoding="utf-8"), "# моё\n")

    def test_untouched_old_default_is_replaced(self):
        old = subprocess.run(["git", "-C", str(ROOT), "show", "562394a:defaults/zshrc"], capture_output=True)
        if old.returncode:
            self.skipTest("нет истории git")
        with tempfile.TemporaryDirectory() as home:
            rc = Path(home) / ".zshrc"
            rc.write_bytes(old.stdout)
            with mock.patch.object(apply.Path, "home", return_value=Path(home)), \
                    mock.patch.object(apply, "CONFIG", Path(home) / ".config" / "arven"):
                apply.seed()
            self.assertEqual(rc.read_bytes(), (ROOT / "defaults" / "zshrc").read_bytes())


if __name__ == "__main__":
    unittest.main()
