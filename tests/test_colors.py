import contextlib
import importlib.machinery
import importlib.util
import io
import json
import tempfile
import unittest
from pathlib import Path
from unittest import mock

ROOT = Path(__file__).resolve().parent.parent
loader = importlib.machinery.SourceFileLoader("arven_apply_colors", str(ROOT / "bin" / "arven-apply"))
apply = importlib.util.module_from_spec(importlib.util.spec_from_loader(loader.name, loader))
loader.exec_module(apply)
DEFAULTS = json.loads((ROOT / "defaults" / "settings.json").read_text(encoding="utf-8"))
ROLES = set(apply.ROLES.values())


def v4(color="#112233"):
    return {"colors": {role: {"dark": {"color": color}} for role in ROLES}}


def v3(color="#112233"):
    return {"colors": {"dark": {role: color for role in ROLES}}}


class Palette(unittest.TestCase):
    def test_both_matugen_layouts(self):
        for data in (v4(), v3()):
            found = apply.parse_palette(data)
            self.assertEqual(set(found), set(apply.ROLES))
            self.assertEqual(found["accent"], "#112233")

    def test_strange_color_is_refused(self):
        with self.assertRaises(ValueError):
            apply.parse_palette(v4("red\n[core]"))

    def test_window_borders_follow_palette_without_touching_settings(self):
        settings = json.loads(json.dumps(DEFAULTS))
        before = json.dumps(settings)
        result = apply.tinted(settings, apply.parse_palette(v4()))
        self.assertEqual(result["windows"]["active_color"], "#112233FF")
        self.assertEqual(json.dumps(settings), before)
        self.assertIs(apply.tinted(settings, {}), settings)


class Colors(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.home = Path(folder.name)
        (self.home / "arven").mkdir()
        (self.home / "kitty").mkdir()
        (self.home / "kitty" / "kitty.conf").write_text("font_size 11\n")
        for patch in (mock.patch.object(apply, "CONFIG", self.home / "arven"),
                      mock.patch.object(apply.subprocess, "run")):
            patch.start()
            self.addCleanup(patch.stop)
        self.desktop = dict(DEFAULTS["desktop"], wallpaper="", matugen=False)

    def test_off_by_default(self):
        with mock.patch.object(apply, "matugen") as matugen:
            self.assertEqual(apply.colors(self.desktop), {})
        matugen.assert_not_called()
        self.assertEqual((self.home / "kitty" / "kitty.conf").read_text(), "font_size 11\n")

    def test_on_caches_and_adds_one_line_to_kitty(self):
        desktop = dict(self.desktop, matugen=True)
        with mock.patch.object(apply, "matugen", return_value=apply.parse_palette(v4())) as matugen:
            apply.colors(desktop)
            self.assertEqual(apply.colors(desktop)["accent"], "#112233")
        matugen.assert_called_once()
        conf = (self.home / "kitty" / "kitty.conf").read_text()
        self.assertEqual(conf.count("globinclude"), 1)
        self.assertEqual(apply.colors(self.desktop), {})
        self.assertEqual((self.home / "arven" / "kitty-colors.conf").read_text(), "")

    def test_missing_matugen_keeps_default_colors(self):
        with mock.patch.object(apply, "matugen", side_effect=FileNotFoundError("matugen")), \
             contextlib.redirect_stderr(io.StringIO()):
            self.assertEqual(apply.colors(dict(self.desktop, matugen=True)), {})


if __name__ == "__main__":
    unittest.main()
