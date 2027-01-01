import os
import runpy
import tempfile
import unittest
from pathlib import Path
from unittest import mock

ROOT = Path(__file__).resolve().parent.parent
tool = runpy.run_path(str(ROOT / "bin" / "arven-appimage"))
OLD = b"\x7fELF" + b"\0" * 20          # без пометки второго типа: ничего из файла не запускается


class AppImage(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.home = Path(folder.name)
        env = mock.patch.dict(os.environ, {"HOME": folder.name, "XDG_DATA_HOME": folder.name + "/data"})
        env.start()
        self.addCleanup(env.stop)

    def test_name_from_file(self):
        self.assertEqual(tool["guess_name"]("Obsidian-1.8.9-x86_64.AppImage"), "Obsidian")
        self.assertEqual(tool["guess_name"]("My_App.appimage"), "My_App")

    def test_install_and_remove(self):
        source = self.home / "Demo-2.0.AppImage"
        source.write_bytes(OLD)
        ident = tool["install"](source)
        target = self.home / "Applications" / "demo.AppImage"
        self.assertTrue(os.access(target, os.X_OK))
        self.assertFalse(source.exists())
        self.assertEqual([(a["id"], a["file"]) for a in tool["installed"]()], [(ident, str(target))])
        self.assertTrue(tool["remove"](ident))
        self.assertFalse(target.exists())
        self.assertEqual(tool["installed"](), [])

    def test_not_a_program(self):
        source = self.home / "page.AppImage"
        source.write_text("<html>")
        with self.assertRaises(ValueError):
            tool["install"](source)
        self.assertTrue(source.exists())


if __name__ == "__main__":
    unittest.main()
