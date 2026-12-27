import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
from installer import accounts, desktops  # noqa: E402


class Accounts(unittest.TestCase):
    def test_names_and_passwords(self):
        self.assertIsNone(accounts.check_user("ignat"))
        for bad in ("", "Ignat", "1user", "root", "a b"):
            self.assertTrue(accounts.check_user(bad), bad)
        self.assertIsNone(accounts.check_host("arven"))
        self.assertTrue(accounts.check_host("-arven"))
        self.assertIsNone(accounts.check_password("p4ss word"))
        self.assertTrue(accounts.check_password(""))
        self.assertTrue(accounts.check_password("пароль"))

    def test_timezone_search(self):
        zones = accounts.timezones()
        self.assertIn("UTC", zones)
        self.assertEqual(accounts.search(["Asia/Vladivostok", "Europe/Moscow"], "vladi"), ["Asia/Vladivostok"])


class Desktops(unittest.TestCase):
    def test_login_managers(self):
        self.assertIn("greetd-tuigreet", desktops.packages("Arven Desktop")[0])
        self.assertEqual(desktops.packages("Arven Desktop")[0].count("greetd-tuigreet"), 1)
        self.assertNotIn("greetd", desktops.packages("GNOME")[0])

    def test_shell_brings_its_window_manager(self):
        repo, aur = desktops.packages("Noctalia", "Niri")
        self.assertTrue({"noctalia", "niri", "firefox"} <= set(repo))
        self.assertEqual(desktops.packages("Caelestia", "Hyprland")[1], ["caelestia-shell"])
        for item in desktops.of_kind("shell"):
            for wm in item.wms:
                self.assertEqual(desktops.find(wm).kind, "wm")


if __name__ == "__main__":
    unittest.main()
