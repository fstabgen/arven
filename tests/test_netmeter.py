# строка загрузки на экране установки
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT))
from installer import install as inst, netmeter  # noqa: E402


class Meter(unittest.TestCase):
    def setUp(self):
        self.now, self.bytes = 0.0, 1000
        self.meter = netmeter.Meter(counter=lambda: self.bytes, clock=lambda: self.now)

    def pass_time(self, seconds, speed):
        for _ in range(int(seconds * 2)):
            self.now += .5
            self.bytes += speed // 2
            text = self.meter.line()
        return text

    def test_speed_and_total_from_pacman(self):
        self.meter.start(netmeter.download_size("Total Download Size:   600.00 MiB"))
        self.assertEqual(self.pass_time(60, 1024**2),
                         "сеть 1 МБ/с · скачано 60 МБ из 600 МБ · ещё около 10 мин")

    def test_silence_is_visible(self):
        self.pass_time(5, 500_000)
        self.assertIn("сеть молчит", self.pass_time(40, 0))

    def test_other_lines_give_nothing(self):
        self.assertIsNone(netmeter.download_size("Total Installed Size:  10.00 MiB"))

    def test_output_is_not_held_in_a_buffer(self):
        runner = inst.Runner(True, tempfile.mktemp())
        runner.run(["sh", "-c", "echo готово"])
        self.assertEqual(list(runner.history)[-1], "готово")


if __name__ == "__main__":
    unittest.main()
