import importlib.machinery
import importlib.util
import json
import tempfile
import unittest
from pathlib import Path
from unittest import mock

ROOT = Path(__file__).resolve().parent.parent


def load(name):
    loader = importlib.machinery.SourceFileLoader(name.replace("-", "_"), str(ROOT / "bin" / name))
    module = importlib.util.module_from_spec(importlib.util.spec_from_loader(loader.name, loader))
    loader.exec_module(module)
    return module


apply, night = load("arven-apply"), load("arven-night")
DEFAULTS = json.loads((ROOT / "defaults" / "settings.json").read_text(encoding="utf-8"))


class Upgrade(unittest.TestCase):
    OLD = "swaylock -f -c 1E222A"

    def test_old_default_lock_is_replaced_once(self):
        user = {"version": 3, "apps": {"lock": self.OLD}}
        apply.upgrade(user)
        self.assertEqual(user["apps"]["lock"], "arven-lock")
        self.assertEqual(user["version"], 6)
        user["apps"]["lock"] = self.OLD             # выбрали swaylock сами
        apply.upgrade(user)
        self.assertEqual(user["apps"]["lock"], self.OLD)

    def test_new_modules_reach_untouched_panel_only(self):
        untouched = {"version": 4, "panel": {"right": "tray layout clock"}}
        changed = {"version": 4, "panel": {"right": "clock"}}
        apply.upgrade(untouched)
        apply.upgrade(changed)
        self.assertEqual(untouched["panel"], {})
        self.assertEqual(changed["panel"], {"right": "clock"})

    def test_old_default_switcher_gives_way_to_slide(self):
        user = {"version": 5, "desktop": {"switcher": True}}
        apply.upgrade(user)
        self.assertEqual(user["desktop"], {})
        # включённый заново после обновления не трогаем
        user = {"version": 6, "desktop": {"switcher": True}}
        apply.upgrade(user)
        self.assertTrue(user["desktop"]["switcher"])

    def test_very_old_settings_still_upgrade(self):
        user = {"panel": {"mode": "gnome", "left": "launcher workspaces windows"}}
        apply.upgrade(user)
        self.assertEqual(user, {"panel": {"mode": "dock"}, "version": 6})


class Buttons(unittest.TestCase):
    def test_every_style_draws_every_button(self):
        for style in apply.buttons.STYLES:
            files = apply.button_files(style, 28)
            self.assertEqual(len(files), 8)
            for data in files.values():
                self.assertEqual(data[:8], b"\x89PNG\r\n\x1a\n")
                self.assertEqual(int.from_bytes(data[16:20], "big"), 22)
        with self.assertRaises(ValueError):
            apply.button_files("cross", 28)

    def test_paths_match_written_files(self):
        with tempfile.TemporaryDirectory() as folder, mock.patch.object(apply, "CONFIG", Path(folder)):
            apply.write_buttons(apply.button_files("dots", 28))
            apply.write_buttons(apply.button_files("pills", 28))
            options = apply.button_images("pills", 28)
            images = [Path(v) for k, v in options.items() if k.endswith("_image")]
            self.assertEqual(sorted(images), sorted(Path(folder, "buttons").iterdir()))


class Config(unittest.TestCase):
    def test_new_keys_in_wayfire_ini(self):
        text = apply.build(json.loads(json.dumps(DEFAULTS)))
        for part in ("binding_clipboard = <super> KEY_V", "call clipboard toggle", "arven-clipboard login", "arven-night"):
            self.assertIn(part, text)
        self.assertNotIn("[output:", text)

    def test_displays(self):
        settings = apply.merge(DEFAULTS, {"displays": [
            {"name": "eDP-1", "mode": "1920x1080@60010", "x": 0, "y": 0, "scale": 1.25, "transform": "normal"},
            {"name": "HDMI-A-1", "mode": "off"}]})
        text = apply.build(settings)
        self.assertIn("[output:eDP-1]\nmode = 1920x1080@60010\nposition = 0,0\nscale = 1.25", text)
        self.assertIn("[output:HDMI-A-1]\nmode = off", text)

    def test_bad_values_are_refused(self):
        for change in ({"displays": [{"name": "a]\n[core", "mode": "auto"}]},
                       {"displays": [{"name": "eDP-1", "mode": "1x1\nplugins = x"}]},
                       {"night": {"mode": "on", "temperature": 99}},
                       {"night": {"mode": "schedule", "from": "25:00"}}):
            with self.assertRaises(ValueError):
                apply.build(apply.merge(DEFAULTS, change))

    def test_night_hours(self):
        rule = {"mode": "schedule", "from": "21:00", "to": "07:00"}
        self.assertEqual([night.wanted(rule, hour * 60) for hour in (20, 21, 3, 7, 12)],
                         [False, True, True, False, False])
        self.assertTrue(night.wanted({"mode": "on"}, 0))
        self.assertFalse(night.wanted({"mode": "off"}, 0))


if __name__ == "__main__":
    unittest.main()
