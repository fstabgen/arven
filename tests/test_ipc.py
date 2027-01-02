import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


class Ipc(unittest.TestCase):
    def test_function_names_do_not_clash_with_quickshell_subcommands(self):
        # «ipc call цель show» выполняет «ipc show», и функция молча не вызывается
        for path in ROOT.rglob("*.qml"):
            text = path.read_text(encoding="utf-8")
            if "IpcHandler" not in text:
                continue
            for name in ("show", "call", "prop", "wait", "listen"):
                self.assertNotRegex(text, rf"function {name}\(\): void", path.name)

    def test_overview_bindings_call_existing_functions(self):
        apply = (ROOT / "bin" / "arven-apply").read_text(encoding="utf-8")
        shell = (ROOT / "shell" / "shell.qml").read_text(encoding="utf-8")
        handler = shell[shell.index('target: "overview"'):].split("IpcHandler", 1)[0]
        called = re.findall(r'overview \+ "(\w+)"', apply)
        self.assertEqual(len(called), 2)
        for name in called:
            self.assertIn(f"function {name}(", handler)


if __name__ == "__main__":
    unittest.main()
