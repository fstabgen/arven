import datetime
import importlib.util
import json
import sys
import unittest
from importlib.machinery import SourceFileLoader
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT))
from installer import progress as pr  # noqa: E402
from installer import holiday  # noqa: E402
sys.path.insert(0, str(ROOT / "profile" / "airootfs" / "usr" / "local" / "bin"))
import get  # noqa: E402

loader = SourceFileLoader("arven_apply", str(ROOT / "bin" / "arven-apply"))
spec = importlib.util.spec_from_loader(loader.name, loader)
apply = importlib.util.module_from_spec(spec)
loader.exec_module(apply)

DEFAULTS = json.loads((ROOT / "defaults" / "settings.json").read_text(encoding="utf-8"))


class Holiday(unittest.TestCase):
    def test_season_edges(self):
        for day, expected in (((2026, 11, 30), False), ((2026, 12, 1), True), ((2026, 12, 31), True),
                              ((2027, 1, 15), True), ((2027, 1, 16), False)):
            self.assertEqual(pr.holidays(datetime.date(*day)), expected, day)

    def test_old_settings_get_defaults(self):
        old = {key: value for key, value in DEFAULTS.items() if key != "holiday"}
        self.assertEqual(apply.merge(DEFAULTS, old)["holiday"], DEFAULTS["holiday"])

    def test_bad_values_rejected(self):
        apply.check_holiday(DEFAULTS["holiday"])
        for bad in ({"mode": "yes"}, {"mode": "on", "snow": "1"}):
            with self.assertRaises(ValueError):
                apply.check_holiday(bad)


class Decorations(unittest.TestCase):
    def screen(self, cols, rows, now=1.0, mode=holiday.FULL):
        g = get.Grid(cols, rows)
        big = rows >= 29 and cols >= 76
        ww, wh = min(100, cols - 2), min(30, rows - 11 if big else rows - 1)
        wx, wy = (cols - ww) // 2, 10 if big else (rows - wh) // 2
        for y in range(wy, wy + wh):
            g.put(wx, y, " " * ww, get.TEXT, get.WIN)
        holiday.decorate(g, wx, wy, ww, wh, now, mode)
        return g, (wx, wy, ww, wh)

    def test_window_stays_clean_on_any_screen(self):
        for size in ((80, 24), (100, 30), (128, 48), (240, 67)):
            g, (wx, wy, ww, wh) = self.screen(*size)
            inside = {g.c[y][x][0] for y in range(wy, wy + wh) for x in range(wx, wx + ww)}
            self.assertEqual(inside, {" "}, size)

    def test_only_console_colours(self):
        source = (ROOT / "arven-install.py").read_text(encoding="utf-8")
        allowed = source.split("PART_COLORS = (")[1].split(")")[0]
        g, _ = self.screen(240, 67)
        used = {cell[1] for row in g.c for cell in row if isinstance(cell[1], str)}
        self.assertTrue(used)
        self.assertEqual([c for c in used if c not in allowed], [])

    def test_modes(self):
        cells = lambda **kw: self.screen(200, 60, **kw)[0].c
        self.assertNotEqual(cells(now=1.0), cells(now=2.0))
        self.assertEqual(cells(now=1.0, mode=holiday.STILL), cells(now=9.0, mode=holiday.STILL))
        self.assertEqual({c[0] for row in cells(mode=holiday.OFF) for c in row}, {" "})
        self.assertEqual(holiday.next_mode(holiday.OFF), holiday.FULL)


if __name__ == "__main__":
    unittest.main()
