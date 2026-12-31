# зеркала по географии и пропуск программ
import os
import sys
import tempfile
import threading
import time
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT))
from installer import install as inst, mirrors  # noqa: E402

TABLE = mirrors.zones("# комментарий\nRU\t+4310+13156\tAsia/Vladivostok\nRU\t+554521+0373704\tEurope/Moscow\n"
                      "JP,AU\t+353916+1394441\tAsia/Tokyo\nDE\t+5230+01322\tEurope/Berlin\n")


def mirror(country, host, score=1.0, **extra):
    return dict({"url": "https://%s/archlinux/" % host, "protocol": "https", "country_code": country,
                 "score": score, "completion_pct": 1.0, "delay": 100, "active": True}, **extra)


class Choice(unittest.TestCase):
    def test_listing_keeps_only_healthy_https(self):
        data = {"urls": [mirror("RU", "good.ru"), mirror("RU", "old.ru", delay=999999),
                         mirror("RU", "flaky.ru", completion_pct=.5), mirror("RU", "http.ru", protocol="http"),
                         mirror("RU", "evil.ru/$(reboot)"), mirror("RU", "nosync.ru", score=None)]}
        self.assertEqual([url for _, url, _ in mirrors.listing(data)],
                         ["https://good.ru/archlinux/$repo/os/$arch"])

    def test_own_country_first_then_neighbours(self):
        found = [("DE", "de", 1), ("JP", "jp", 1), ("RU", "ru-bad", 5), ("RU", "ru", 1)]
        order = [url for _, url, _ in mirrors.nearest(found, "Asia/Vladivostok", TABLE)]
        self.assertEqual(order, ["ru", "ru-bad", "jp", "de"])

    def test_one_country_does_not_take_all(self):
        found = [("RU", "ru%d" % n, n) for n in range(9)] + [("JP", "jp", 1)]
        chosen = mirrors.candidates(found, "Asia/Vladivostok", TABLE)
        self.assertEqual(chosen[:4], ["ru0", "ru1", "ru2", "jp"])

    def test_fastest_wins_not_nearest_reply(self):
        replies = {"near": (.01, 40_000), "far": (.3, 3_000_000), "dead": None}
        best = mirrors.rank(list(replies), lambda text: None, measure=lambda server, seconds: replies[server])
        self.assertEqual(best, ["far", "near"])
        self.assertEqual(mirrors.rank(["dead"], lambda text: None, measure=lambda *a: None), [])

    def test_search_and_custom(self):
        found = [("RU", "https://mirror.yandex.ru/x", 1), ("JP", "https://mirrors.cat.net/x", 1)]
        self.assertEqual(mirrors.search(found, "jp"), found[1:])
        self.assertEqual(mirrors.search(found, "yandex"), found[:1])
        self.assertEqual(mirrors.custom("https://m.example/arch/"), "https://m.example/arch/$repo/os/$arch")
        self.assertIsNone(mirrors.custom("просто текст"))


class Skip(unittest.TestCase):
    def test_skip_stops_the_program_and_goes_on(self):
        runner = inst.Runner(True, tempfile.mktemp())
        runner.skippable = "AyuGram"
        threading.Timer(.4, runner.skip).start()
        started = time.monotonic()
        with self.assertRaises(inst.Skipped):
            runner.run(["sh", "-c", "sleep 30"], retries=3)
        self.assertLess(time.monotonic() - started, 5)

    def test_second_press_kills_the_stubborn(self):
        runner = inst.Runner(True, tempfile.mktemp())
        runner.skippable = "AyuGram"
        threading.Timer(.4, runner.skip).start()
        threading.Timer(.9, runner.skip).start()
        started = time.monotonic()
        with self.assertRaises(inst.Skipped):
            runner.run(["sh", "-c", "trap '' TERM; sleep 30"])
        self.assertLess(time.monotonic() - started, 5)

    def test_nothing_to_skip(self):
        runner = inst.Runner(True, tempfile.mktemp())
        runner.skip()
        self.assertIsNone(runner.skipping)


if __name__ == "__main__":
    unittest.main()
