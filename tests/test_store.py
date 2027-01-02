import json
import os
import runpy
import subprocess
import sys
import tempfile
import types
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
# ведёт себя как sudo и pacman: спрашивает пароль и подтверждение в терминале
FAKE = """
import getpass, os, sys
word = getpass.getpass(os.environ["SUDO_PROMPT"])
print("got", len(word))
reply = input(":: Proceed with installation? [Y/n] ")
print("reply", reply)
sys.exit(0 if reply == "y" else 1)
"""
DRIVER = """
import runpy, sys
store = runpy.run_path(%r)
sys.exit(store["gui"](None, [sys.executable, sys.argv[1]], 0.3))
"""


class Store(unittest.TestCase):
    def setUp(self):
        self.store = runpy.run_path(str(ROOT / "bin" / "arven-store"))
        self.names = {s.name: s for s in self.store["sw"].SOFTWARE}

    def test_listing_carries_tags_and_state(self):
        g = self.store["listing"].__globals__
        g["lines"] = lambda *argv: {"firefox"} if argv[:2] == ("pacman", "-Qq") else set()
        items = self.store["listing"]()
        self.assertEqual(len(items), len(self.store["sw"].SOFTWARE))
        by = {item["name"]: item for item in items}
        self.assertTrue(by["Firefox"]["installed"])
        self.assertFalse(by["Telegram"]["installed"])
        self.assertEqual(by["Firefox"]["tags"][0], "браузеры")
        self.assertIn("браузер", by["Firefox"]["tags"])
        self.assertTrue(all(item["tags"] for item in items))
        self.assertIn("details", by["Firefox"])
        self.assertTrue({"pacman", "aur", "flatpak"} <= {item["source"] for item in items})

    def test_remove_uses_the_right_tool(self):
        g = self.store["remove"].__globals__
        calls = []
        g["run"] = lambda *argv, **kw: calls.append(argv)
        g["lines"] = lambda *argv: set()
        self.assertTrue(self.store["remove"](self.names["Discord"]))
        self.assertTrue(self.store["remove"](self.names["Firefox"]))
        self.assertTrue(self.store["remove"](self.names["Sober (Roblox)"]))
        self.assertEqual(calls, [("sudo", "flatpak", "uninstall", "-y", "com.discordapp.Discord"),
                                 ("sudo", "pacman", "-Rns", "--", "firefox"),
                                 ("sudo", "flatpak", "uninstall", "-y", "org.vinegarhq.Sober")])
        g["lines"] = lambda *argv: {"happ-bin"} if argv[:2] == ("pacman", "-Qq") else set()
        calls.clear()
        self.assertTrue(self.store["remove"](self.names["Happ"]))
        self.assertEqual(calls, [("sudo", "pacman", "-Rns", "--", "happ-bin")])
        g["lines"] = lambda *argv: set()
        calls.clear()
        self.assertFalse(self.store["remove"](self.names["Happ"]))
        self.assertEqual(calls, [])

    def test_update_all_covers_system_flatpak_and_aur(self):
        g = self.store["update_all"].__globals__
        calls = []
        g["run"] = lambda *argv, **kw: calls.append(argv)
        g["shutil"] = types.SimpleNamespace(which=lambda name: "/usr/bin/" + name if name in ("flatpak", "paru") else None)
        self.assertTrue(self.store["update_all"]())
        self.assertEqual(calls, [("sudo", "pacman", "-Syu"), ("sudo", "flatpak", "update", "-y"),
                                 ("paru", "-Sua", "--skipreview")])
        calls.clear()
        g["shutil"] = types.SimpleNamespace(which=lambda name: None)
        self.assertTrue(self.store["update_all"]())
        self.assertEqual(calls, [("sudo", "pacman", "-Syu")])

    def test_gui_commands_for_remove_update_and_install(self):
        g = self.store["main"].__globals__
        seen = []
        g["gui"] = lambda soft, command=None, **kw: seen.append((soft, command, kw)) or 0
        self.assertEqual(self.store["main"](["gui", "remove", "VLC"]), 0)
        soft, command, kw = seen[-1]
        self.assertEqual(soft.name, "VLC")
        self.assertEqual(command[1:], [str(ROOT / "bin" / "arven-store"), "remove", "VLC"])
        self.assertEqual(kw["icon_name"], "system-software-remove")
        self.assertIn("VLC", kw["done"])
        self.assertEqual(self.store["main"](["gui", "update"]), 0)
        soft, command, kw = seen[-1]
        self.assertIsNone(soft)
        self.assertEqual(command[1:], [str(ROOT / "bin" / "arven-store"), "update"])
        self.assertEqual(kw["icon_name"], "system-software-update")
        self.assertEqual(self.store["main"](["gui", "Telegram"]), 0)
        soft, command, kw = seen[-1]
        self.assertEqual(soft.name, "Telegram")
        self.assertEqual(command[1:], [str(ROOT / "bin" / "arven-store"), "install", "Telegram"])
        self.assertNotIn("icon_name", kw)

    def test_terminal_remove_reports_result(self):
        g = self.store["terminal"].__globals__
        g["remove"] = lambda soft: True
        g["input"] = lambda *a: ""
        self.assertEqual(self.store["terminal"]("remove", self.names["mpv"]), 0)
        g["remove"] = lambda soft: False
        self.assertEqual(self.store["terminal"]("remove", self.names["mpv"]), 1)
        g["update_all"] = lambda: True
        self.assertEqual(self.store["terminal"]("update"), 0)


class Questions(unittest.TestCase):
    def test_bare_yay_arrow_is_a_question(self):
        store = runpy.run_path(str(ROOT / "bin" / "arven-store"))
        self.assertEqual(store["question"]("==> "), "text")
        self.assertIsNone(store["question"]("==> Making package: foo"))


class Icons(unittest.TestCase):
    def test_icon_path_or_letter(self):
        store = runpy.run_path(str(ROOT / "bin" / "arven-store"))
        names = {s.name: s for s in store["sw"].SOFTWARE}
        self.assertEqual(set(store["ICONS"]) - set(names), set())       # опечаток в названиях нет
        with tempfile.TemporaryDirectory() as folder:
            file = Path(folder, "telegram.svg")
            file.write_text("<svg/>")
            self.assertEqual(store["icon"](names["Telegram"], folder), str(file))
            self.assertEqual(store["icon"](names["Firefox"], folder), "")


class Gui(unittest.TestCase):
    def talk(self, *answers):
        with tempfile.TemporaryDirectory() as folder:
            fake = os.path.join(folder, "fake.py")
            Path(fake).write_text(FAKE)
            run = subprocess.Popen([sys.executable, "-c", DRIVER % str(ROOT / "bin" / "arven-store"), fake],
                                   stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True)
            seen, answers = [], list(answers)
            for line in run.stdout:
                message = json.loads(line)
                seen.append(message)
                if message["t"] == "ask":
                    run.stdin.write(answers.pop(0) + "\n")
                    run.stdin.flush()
            run.stdin.close()
            run.stdout.close()
            run.wait(timeout=20)
            return seen

    def test_password_and_confirmation_go_through_the_window(self):
        seen = self.talk("secret", "y")
        self.assertEqual([m["kind"] for m in seen if m["t"] == "ask"], ["password", "yesno"])
        self.assertIn({"t": "line", "s": "got 6"}, seen)
        self.assertNotIn("secret", json.dumps(seen))        # пароль не возвращается в окно
        self.assertEqual(seen[-1], {"t": "done", "ok": True})

    def test_cancel(self):
        seen = self.talk("\x03")
        self.assertEqual(seen[-1], {"t": "done", "ok": False})


if __name__ == "__main__":
    unittest.main()
