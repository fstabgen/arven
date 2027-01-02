import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
from installer import software as sw  # noqa: E402


class Software(unittest.TestCase):
    def test_list_is_consistent(self):
        names = [s.name for s in sw.SOFTWARE]
        self.assertEqual(len(names), len(set(names)))
        self.assertEqual({s.cat for s in sw.SOFTWARE}, set(sw.CATEGORIES))
        self.assertTrue(all(s.packages and s.source in ("pacman", "aur", "flatpak", "github") for s in sw.SOFTWARE))

    def test_builtin_is_not_installed_twice(self):
        self.assertNotIn("firefox", sw.by_source(sw.defaults()).get("pacman", []))
        self.assertEqual(sw.by_source({"Steam", "Zen"}), {"pacman": ["steam"], "aur": ["zen-browser-bin"]})

    def test_every_program_has_tags(self):
        names = {s.name for s in sw.SOFTWARE}
        self.assertEqual(set(sw.TAGS), names)                   # опечаток в названиях нет
        self.assertEqual(set(sw.CATEGORY_TAGS), set(sw.CATEGORIES))
        for soft in sw.SOFTWARE:
            found = sw.tags(soft)
            self.assertEqual(found[0], soft.cat)
            self.assertEqual(len(found), len(set(found)))
        by = {s.name: s for s in sw.SOFTWARE}
        self.assertIn("VPN", sw.tags(by["Happ"]))
        self.assertIn("прокси", sw.tags(by["Happ"]))
        self.assertIn("интернет", sw.tags(by["Firefox"]))
        self.assertIn("браузер", sw.tags(by["Firefox"]))


if __name__ == "__main__":
    unittest.main()
