import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

# без своего import такой тип не находится, и панель не загружается целиком
NEEDS = {
    "Quickshell.Io": "Process|FileView|StdioCollector|SplitParser|IpcHandler|Socket|SocketServer|JsonAdapter",
    "Quickshell.Wayland": "WlrLayershell|WlSessionLock|WlSessionLockSurface|ToplevelManager|IdleInhibitor",
    "Quickshell.Widgets": "IconImage|ClippingRectangle|WrapperItem|WrapperRectangle|WrapperMouseArea",
    "QtQuick.Layouts": "RowLayout|ColumnLayout|GridLayout|StackLayout",
    "QtQuick.Shapes": "Shape|ShapePath",
}


class Imports(unittest.TestCase):
    def test_used_types_are_imported(self):
        missing = []
        for path in ROOT.rglob("*.qml"):
            text = re.sub(r"//.*|/\*[\s\S]*?\*/", "", path.read_text(encoding="utf-8"))
            for module, types in NEEDS.items():
                found = re.search(rf"(?<![\w.])({types})\s*\{{", text)
                if found and not re.search(rf"^import {re.escape(module)}\b", text, re.M):
                    missing.append(f"{path.relative_to(ROOT)}: {found[1]} без import {module}")
        self.assertEqual(missing, [])


if __name__ == "__main__":
    unittest.main()
