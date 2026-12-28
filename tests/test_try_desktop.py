import os
import subprocess
import sys
import tempfile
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

    def test_check_shows_what_is_missing(self):
        with tempfile.TemporaryDirectory() as folder:
            fake = os.path.join(folder, "pacman")
            with open(fake, "w") as file:
                file.write('#!/bin/sh\ncase "$*" in *gnome\\ gdm*) echo ":: нет libx для gnome-shell"; '
                           'echo "error: deps" >&2; exit 1;; esac\n')
            os.chmod(fake, 0o755)
            code = ("import importlib.util as u, urllib.request as r, io, sys; r.urlopen=lambda *a, **k: "
                    "io.StringIO('{\\"resultcount\\": 1}'); s=u.spec_from_file_location('t', sys.argv[1]); "
                    "m=u.module_from_spec(s); s.loader.exec_module(m); sys.exit(m.check())")
            done = subprocess.run([sys.executable, "-c", code, TOOL], capture_output=True, text=True,
                                  env=dict(os.environ, PATH=folder + ":" + os.environ["PATH"]))
        self.assertEqual(done.returncode, 1, done.stderr)
        self.assertIn("✗ GNOME\n    error: deps\n    :: нет libx для gnome-shell", done.stdout)
        self.assertIn("✓ XFCE", done.stdout)

    def test_names(self):
        self.assertIn("Noctalia на Niri", run("--dry-run", "noctalia", "niri").stdout)
        self.assertIn("KDE Plasma", run("--dry-run", "kde", "plasma").stdout)
        self.assertNotEqual(run("--dry-run", "xfce", "niri").returncode, 0)


if __name__ == "__main__":
    unittest.main()
