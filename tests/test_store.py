import json
import os
import runpy
import subprocess
import sys
import tempfile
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
