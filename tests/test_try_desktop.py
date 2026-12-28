import os
import subprocess
import sys
import unittest

TOOL = os.path.join(os.path.dirname(__file__), "..", "tools", "try-desktop.py")


def run(*args):
    return subprocess.run([sys.executable, TOOL] + list(args), capture_output=True, text=True,
                          env=dict(os.environ, USER="tester", SUDO_USER=""))


class TryDesktop(unittest.TestCase):
    def test_every_desktop_dry_runs(self):
        sys.path.insert(0, os.path.join(os.path.dirname(__file__), ".."))
        from installer import desktops
        for item in desktops.DESKTOPS:
            if item.name == "Arven Desktop":
                continue
            done = run("--dry-run", *item.name.split())
            self.assertEqual(done.returncode, 0, item.name + done.stdout + done.stderr)
            self.assertIn("$ systemctl enable " + item.login, done.stdout)
            self.assertNotIn("arch-chroot", done.stdout)

    def test_names(self):
        self.assertIn("Noctalia на Niri", run("--dry-run", "noctalia", "niri").stdout)
        self.assertIn("KDE Plasma", run("--dry-run", "kde", "plasma").stdout)
        self.assertNotEqual(run("--dry-run", "xfce", "niri").returncode, 0)


if __name__ == "__main__":
    unittest.main()
