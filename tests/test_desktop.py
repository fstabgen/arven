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
        self.assertEqual(user["version"], 8)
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
        self.assertEqual(user, {"panel": {"mode": "dock"}, "version": 8})

    def test_new_settings_are_added_to_old_file(self):
        user = {"version": 7, "panel": {"right": "tray layout wifi bluetooth volume clock"}}
        apply.upgrade(user)
        settings = apply.merge(DEFAULTS, user)
        self.assertEqual(settings["version"], 8)
        self.assertEqual(settings["sound"], {"events": True, "volume": 70, "muted_apps": []})
        self.assertEqual(settings["appearance"], {"icons": "Papirus-Dark", "font": "Noto Sans",
                                                  "font_size": 10, "scale": 1})
        self.assertEqual(settings["notifications"], {"quiet": False, "schedule": False, "from": "23:00", "to": "07:00"})
        self.assertEqual(settings["touchpad"], {"gestures": True, "fingers": 3})
        self.assertEqual(settings["calendar"], {"events": []})
        self.assertEqual(settings["panel"]["right"], "media usage tray layout wifi bluetooth volume clock")
        # свой порядок виджетов не трогаем
        user = {"version": 7, "panel": {"right": "clock tray"}}
        apply.upgrade(user)
        self.assertEqual(user["panel"]["right"], "clock tray")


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
                       {"night": {"mode": "schedule", "from": "25:00"}},
                       {"sound": {"events": "да"}},
                       {"sound": {"volume": 101}},
                       {"sound": {"muted_apps": "Telegram"}},
                       {"sound": {"muted_apps": [""]}},
                       {"appearance": {"font": ""}},
                       {"appearance": {"icons": "a b; rm"}},
                       {"appearance": {"font": "x<y"}},
                       {"appearance": {"font_size": 42}},
                       {"appearance": {"scale": 9}},
                       {"notifications": {"quiet": "нет"}},
                       {"notifications": {"from": "25:00"}},
                       {"touchpad": {"gestures": "да"}},
                       {"touchpad": {"fingers": 5}},
                       {"calendar": {"events": [{"title": "", "date": "2027-01-31"}]}},
                       {"calendar": {"events": [{"title": "встреча", "date": "31.01.2027"}]}},
                       {"calendar": {"events": [{"title": "встреча", "date": "2027-01-31", "time": "25:00"}]}},
                       {"calendar": {"events": "завтра"}}):
            with self.assertRaises(ValueError):
                apply.build(apply.merge(DEFAULTS, change))

    def test_new_sections_and_keys(self):
        text = apply.build(DEFAULTS)
        for part in ("[move]", "enable_snap = true", "preview_base_color = \\#2E344040",
                     "preview_base_border = \\#2E3440CC", "[grid]", "slot_l = <super> KEY_LEFT",
                     "restore = <super> KEY_DOWN", "repeatable_binding_vol_up = KEY_VOLUMEUP",
                     "command_play = playerctl play-pause", "slot_tl = <super> <shift> KEY_LEFT",
                     "slot_br = <super> <ctrl> KEY_RIGHT", "binding_ocr = <super> <shift> KEY_O",
                     "command_ocr =", "arven-ocr", "[vswipe]", "fingers = 3"):
            self.assertIn(part, text)
        off = apply.merge(DEFAULTS, {"touchpad": {"gestures": False}})
        text = apply.build(off)
        self.assertNotIn("[vswipe]", text)
        plugins = next(line for line in text.splitlines() if line.startswith("plugins = "))
        self.assertNotIn("vswipe", plugins)
        changed = apply.merge(DEFAULTS, {"touchpad": {"fingers": 4}})
        self.assertIn("fingers = 4", apply.build(changed))
        changed = apply.merge(DEFAULTS, {"keys": {"grid_left": "<super> KEY_H", "vol_up": "none"},
                                         "calendar": {"events": [{"title": "встреча", "date": "2027-01-31", "time": "09:30"}]}})
        text = apply.build(changed)
        self.assertIn("slot_l = <super> KEY_H", text)
        self.assertIn("repeatable_binding_vol_up = none", text)
        self.assertNotIn("slot_l = <super> KEY_LEFT", text)

    def test_appearance_reaches_qt_and_gtk(self):
        text = apply.build(apply.merge(DEFAULTS, {"appearance": {"icons": "Papirus", "font": "Inter"}}))
        self.assertIn("env QS_ICON_THEME=Papirus quickshell -p", text)
        self.assertIn("QS_ICON_THEME=Papirus", text)
        text = apply.build(apply.merge(DEFAULTS, {"appearance": {"icons": ""}}))
        self.assertNotIn("QS_ICON_THEME", text)
        with tempfile.TemporaryDirectory() as folder:
            config = Path(folder, "arven")
            config.mkdir()
            with mock.patch.object(apply, "CONFIG", config), mock.patch.object(apply.subprocess, "run"):
                apply.theme(True, None, {"icons": "Papirus", "font": "Inter", "font_size": 14, "scale": 1.25})
            ini = Path(folder, "gtk-3.0", "settings.ini").read_text(encoding="utf-8")
            self.assertIn("gtk-icon-theme-name=Papirus", ini)
            self.assertIn("gtk-font-name=Inter 14", ini)
            self.assertIn("gtk-xft-dpi=122880", ini)
            conf = Path(folder, "fontconfig", "fonts.conf").read_text(encoding="utf-8")
            self.assertIn("<family>Inter</family>", conf)
        big = apply.build(apply.merge(DEFAULTS, {"appearance": {"icons": "Papirus", "font": "Inter",
                                                                 "font_size": 14, "scale": 1.25}}))
        self.assertIn("env QS_ICON_THEME=Papirus QT_FONT_DPI=134 QT_SCALE_FACTOR=1.25 quickshell -p", big)

    def test_export_and_import(self):
        with tempfile.TemporaryDirectory() as folder:
            home, config = Path(folder, "home"), Path(folder, "config", "arven")
            home.mkdir()
            env = {"HOME": str(home), "XDG_STATE_HOME": str(home / "state"),
                   "XDG_DATA_HOME": str(home / "data"), "XDG_CONFIG_HOME": str(Path(folder, "config")),
                   "WAYLAND_DISPLAY": ""}
            with mock.patch.object(apply, "CONFIG", config), mock.patch.dict("os.environ", env), \
                    mock.patch("pathlib.Path.home", return_value=home), \
                    mock.patch.object(apply.os, "getuid", create=True, return_value=0), \
                    mock.patch.object(apply.subprocess, "run"), mock.patch.object(apply.subprocess, "Popen"):
                config.mkdir(parents=True)
                user = {"version": 8, "desktop": {"matugen": False, "dark": False},
                        "sound": {"volume": 30}, "appearance": {"icons": "Papirus"}}
                (config / "settings.json").write_text(json.dumps(user), encoding="utf-8")
                copy = home / "my-arven.json"
                with mock.patch.object(apply.sys, "argv", ["arven-apply", "--export", str(copy)]):
                    apply.main()
                self.assertEqual(json.loads(copy.read_text(encoding="utf-8"))["sound"], {"volume": 30})
                # импорт: проверить, записать и применить
                with mock.patch.object(apply.sys, "argv", ["arven-apply", "--import", str(copy)]):
                    apply.main()
                saved = json.loads((config / "settings.json").read_text(encoding="utf-8"))
                self.assertEqual(saved["version"], 8)
                self.assertEqual(saved["sound"], {"events": True, "volume": 30, "muted_apps": []})
                self.assertEqual(saved["appearance"], {"icons": "Papirus", "font": "Noto Sans",
                                                       "font_size": 10, "scale": 1})
                self.assertIn("env QS_ICON_THEME=Papirus quickshell", (config / "wayfire.ini").read_text(encoding="utf-8"))
                # плохой файл не должен портить настройки
                bad = home / "bad.json"
                bad.write_text(json.dumps({"sound": {"volume": 999}}), encoding="utf-8")
                with mock.patch.object(apply.sys, "argv", ["arven-apply", "--import", str(bad)]):
                    with self.assertRaises(SystemExit):
                        apply.main()
                self.assertEqual(json.loads((config / "settings.json").read_text(encoding="utf-8")), saved)
                # импорт файла без сохранённых настроек тоже понятен
                with mock.patch.object(apply.sys, "argv", ["arven-apply", "--import", str(home / "нет.json")]):
                    with self.assertRaises(SystemExit):
                        apply.main()

    def test_night_hours(self):
        rule = {"mode": "schedule", "from": "21:00", "to": "07:00"}
        self.assertEqual([night.wanted(rule, hour * 60) for hour in (20, 21, 3, 7, 12)],
                         [False, True, True, False, False])
        self.assertTrue(night.wanted({"mode": "on"}, 0))
        self.assertFalse(night.wanted({"mode": "off"}, 0))


if __name__ == "__main__":
    unittest.main()
