import importlib.machinery
import importlib.util
import pathlib
import tempfile
import unittest

path = str(pathlib.Path(__file__).resolve().parent.parent / "bin" / "arven-server")
loader = importlib.machinery.SourceFileLoader("arven_server", path)
server = importlib.util.module_from_spec(importlib.util.spec_from_loader("arven_server", loader))
loader.exec_module(server)


class Stats(unittest.TestCase):
    def test_memory_and_cpu(self):
        self.assertEqual(server.memory("MemTotal: 100 kB\nMemFree: 1 kB\nMemAvailable: 40 kB\n"), (61440, 102400))
        before = server.cpu_times("cpu  10 0 10 80 0 0 0 0 0 0\n")
        now = server.cpu_times("cpu  30 0 30 140 0 0 0 0 0 0\n")
        self.assertAlmostEqual(server.load(before, now), 40.0)

    def test_temperature(self):
        root = pathlib.Path(tempfile.mkdtemp())
        self.assertIsNone(server.temperature(root))
        (root / "hwmon" / "hwmon0").mkdir(parents=True)
        (root / "hwmon" / "hwmon0" / "name").write_text("coretemp\n")
        (root / "hwmon" / "hwmon0" / "temp1_input").write_text("47000\n")
        self.assertEqual(server.temperature(root), 47.0)

    def test_widgets(self):
        root = pathlib.Path(tempfile.mkdtemp())
        self.assertIsNone(server.battery(root))
        (root / "power_supply" / "BAT0").mkdir(parents=True)
        (root / "power_supply" / "BAT0" / "capacity").write_text("76\n")
        self.assertEqual(server.battery(root), 76)
        self.assertEqual(server.wifi_name("no:a\nyes:дом\\:5G\n"), "дом:5G")


if __name__ == "__main__":
    unittest.main()
