import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

# команды с правами root только записываются; пароль «good»
FAKES = {
    "sudo": '#!/bin/bash\nread -r p\n[[ $p == good ]] || exit 1\nshift 4\necho "$*" >>"$LOG"\n',
    "getent": '#!/bin/sh\necho "u:x:1000:1000::/h:/bin/bash"\n',
    "systemctl": "#!/bin/sh\nexit 0\n",
}


@unittest.skipIf(os.geteuid() == 0, "скрипт не запускается от root")
class Reinstall(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.home = Path(temp.name)
        fakes = self.home / "fakes"
        fakes.mkdir()
        for name, text in FAKES.items():
            (fakes / name).write_text(text, encoding="utf-8")
            (fakes / name).chmod(0o755)
        shutil.copytree(ROOT, self.home / ".local/share/arven", ignore=shutil.ignore_patterns(".git", "profile"))
        (self.home / ".zshrc").write_text("# чужое\n", encoding="utf-8")
        (self.home / "dots").write_text("shell bash\n", encoding="utf-8")
        (self.home / ".config/kitty").mkdir(parents=True)
        (self.home / ".config/kitty/kitty.conf").symlink_to(self.home / "dots")
        self.env = {"HOME": str(self.home), "PATH": f"{fakes}:{os.environ['PATH']}", "LOG": str(self.home / "log")}

    def run_it(self, password):
        return subprocess.run(["bash", str(ROOT / "bin/arven-reinstall"), "--gui"], env=self.env,
                              input=password + "\n", capture_output=True, text=True, timeout=60)

    def test_wrong_password_changes_nothing(self):
        self.assertEqual(self.run_it("").returncode, 3)
        self.assertEqual(self.run_it("bad").returncode, 4)
        self.assertEqual((self.home / ".zshrc").read_text(encoding="utf-8"), "# чужое\n")

    def test_configs_are_replaced_and_kept(self):
        done = self.run_it("good")
        self.assertEqual(done.returncode, 0, done.stderr)
        self.assertEqual((self.home / ".zshrc").read_bytes(), (ROOT / "defaults/zshrc").read_bytes())
        self.assertFalse((self.home / ".config/kitty/kitty.conf").is_symlink())
        self.assertEqual((self.home / "dots").read_text(encoding="utf-8"), "shell bash\n")
        saved = next((self.home / ".local/state/arven/backup").iterdir())
        self.assertEqual((saved / "zshrc").read_text(encoding="utf-8"), "# чужое\n")
        log = (self.home / "log").read_text(encoding="utf-8")
        for text in ("arven.desktop", "/usr/local/bin/arven-session", "/etc/greetd/config.toml"):
            self.assertIn(text, log)
        if Path("/usr/bin/zsh").exists():
            self.assertIn("usermod -s /usr/bin/zsh", log)


if __name__ == "__main__":
    unittest.main()
