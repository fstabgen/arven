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


if __name__ == "__main__":
    unittest.main()
