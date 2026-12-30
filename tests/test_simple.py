"""простая установка: варианты разметки, загрузчик, город и порядок экранов."""
import importlib.util
import os
import sys
import tempfile
import unittest
from unittest import mock

ROOT = os.path.join(os.path.dirname(__file__), "..")
sys.path[:0] = [ROOT, os.path.join(ROOT, "profile", "airootfs", "usr", "local", "bin")]
spec = importlib.util.spec_from_file_location("arven_install_simple", os.path.join(ROOT, "arven-install.py"))
ui = importlib.util.module_from_spec(spec)
spec.loader.exec_module(ui)
d, inst = ui.d, ui.inst


class Choices(unittest.TestCase):
    def test_each_disk_has_its_own_variants(self):
        before = d.demo()
        options = d.choices(before)
        self.assertEqual([(kind, disk["path"]) for kind, disk, _ in options],
                         [("free", "/dev/nvme0n1"), ("empty", "/dev/sda"), ("wipe", "/dev/nvme0n1")])
        self.assertEqual(before, d.demo())                    # исходный план не меняется
        for kind, disk, plan in options:
            self.assertEqual(d.problems(plan, d.pick_loader(plan)), [])
            root = next(p for p in disk["parts"] if p["mount"] == "/")
            self.assertEqual(root["format"], "btrfs")
            self.assertTrue({"/", "efi"} <= {p["mount"] for p in disk["parts"]})
            others = [p for x in plan if x["path"] != disk["path"] for p in x["parts"] if p["mount"]]
            self.assertEqual(others, [])                      # другие диски не трогаем

    def test_only_wipe_destroys(self):
        for kind, disk, _ in d.choices(d.demo()):
            self.assertEqual(disk["wipe"] and kind == "free", False)
            lost = d.warnings([disk], [next(x for x in d.demo() if x["path"] == disk["path"])])
            self.assertEqual(bool(lost), kind == "wipe")

    def test_loader(self):
        before = d.demo()
        options = {(kind, disk["path"]): plan for kind, disk, plan in d.choices(before)}
        self.assertEqual(d.pick_loader(before, bios=True), "grub")
        self.assertEqual(d.pick_loader(options["free", "/dev/nvme0n1"]), "grub")     # рядом Windows
        self.assertEqual(d.pick_loader(options["wipe", "/dev/nvme0n1"]), "systemd-boot")
        self.assertEqual(d.pick_loader(options["empty", "/dev/sda"]), "grub")        # Windows на другом диске


class City(unittest.TestCase):
    def test_answer_of_the_service(self):
        data = {"results": [{"name": "Казань", "admin1": "Татарстан", "country": "Россия", "timezone": "Europe/Moscow"},
                            {"name": "где-то", "timezone": "No/Such_Zone"}, {"name": "без пояса"}]}
        self.assertEqual(ui.places.parse(data), [("Казань, Татарстан, Россия", "Europe/Moscow")])
        self.assertEqual(ui.places.parse({}), [])

    def test_no_network(self):
        with mock.patch.object(ui.places.urllib.request, "urlopen", side_effect=OSError):
            self.assertEqual(ui.places.find("kazan"), [])

    def test_zone_names(self):
        self.assertTrue(ui.accounts.known_zone("Europe/Moscow"))
        self.assertFalse(ui.accounts.known_zone("../etc/passwd"))


class Screens(unittest.TestCase):
    def app(self):
        app = ui.App(d.demo(), install=False)
        app.user, app.passwords = "tester", {"root": "pw", "user": "pw"}
        app.city, app.timezone = "kazan", "Europe/Moscow"
        return app

    def test_simple_order_and_way_back(self):
        app, seen = self.app(), []
        answers = {"who_screen": ["next"], "city_screen": ["next", "back"], "software_screen": ["next", "next"],
                   "place_screen": ["back", "next"], "summary_screen": ["next"], "install_screen": ["quit"]}
        for name, results in answers.items():
            setattr(app, name, lambda name=name, results=results: seen.append(name) or results.pop(0))
        answers["city_screen"][:] = ["next"]
        self.assertIsNone(app.simple())
        self.assertEqual(seen, ["who_screen", "city_screen", "software_screen", "place_screen", "software_screen",
                                "place_screen", "summary_screen", "install_screen"])

    def test_back_from_the_first_screen_returns_to_mode(self):
        app = self.app()
        app.who_screen = lambda: "back"
        self.assertEqual(app.simple(), "mode")

    def test_who(self):
        app = self.app()
        app.user, app.passwords = "", {}
        app.ask = mock.Mock(side_effect=["tester", "secret", "secret"])
        self.assertEqual(app.who_screen(), "next")
        self.assertEqual(app.passwords, {"root": "secret", "user": "secret"})

    def test_city_from_the_list(self):
        app = self.app()
        app.ask = mock.Mock(return_value="kazan")
        app.wait = mock.Mock(return_value=[("Казань", "Europe/Moscow")])
        app.menu = mock.Mock(return_value=0)
        self.assertEqual(app.city_screen(), "next")
        self.assertEqual((app.city, app.timezone), ("kazan", "Europe/Moscow"))

    def test_place(self):
        app = self.app()
        app.menu = mock.Mock(return_value=1)
        self.assertEqual(app.place_screen(), "next")
        self.assertEqual(d.root_disk(app.disks)["path"], "/dev/sda")

    def test_summary(self):
        app = self.app()
        app.disks = d.choices(app.before)[1][2]                  # пустой sda, Windows на другом диске
        app.save_answers = lambda: None
        app.loader, app.rollback = d.pick_loader(app.disks), app.btrfs_root()
        with mock.patch.object(ui.inst, "branch", return_value="stable"):
            text = "\n".join(line for line, _ in app.summary())
        for part in ("поставлю Arven на sda", "btrfs, с откатом", "никнейм: tester", "загрузчик: grub"):
            self.assertIn(part, text)
        self.assertNotIn("pw", text.split())

    def test_city_reaches_the_weather_widget(self):
        plan = inst.Plan("tester", "arven", "Europe/Moscow", {"root": "a", "user": "a"}, "Arven Desktop", None,
                         "systemd-boot", "yay", set(), d.choices(d.demo())[0][2], d.demo(), False,
                         os.path.abspath(ROOT), True, "kazan")
        log = tempfile.mktemp()
        job = inst.Install(plan, inst.Runner(False, log))
        state = inst.new_state(job)
        job.execute(state)
        self.assertIsNone(state["error"])
        with open(log) as file:
            self.assertIn(".config/arven/settings.json", file.read())


if __name__ == "__main__":
    unittest.main()
