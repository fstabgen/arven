import os
import runpy
import tempfile
import unittest
from pathlib import Path
from unittest import mock

ROOT = Path(__file__).resolve().parent.parent


class ShowDesktop(unittest.TestCase):
    def test_new_window_does_not_bring_old_ones_back(self):
        tool = runpy.run_path(str(ROOT / "bin" / "arven-workspaces"))
        windows = {}

        def add(ident, x=100):
            windows[ident] = {"id": ident, "output-id": 1, "role": "toplevel", "mapped": True, "minimized": False,
                              "geometry": {"x": x, "y": 0, "width": 400, "height": 300}}

        def ask(method, data=None):
            if method == "window-rules/list-views":
                return list(windows.values())
            windows[data["view_id"]]["minimized"] = data["state"]

        screen = [{"id": 1, "geometry": {"width": 1920, "height": 1080}, "workspace": {"x": 0}}]
        show = tool["show_desktop"]
        shown = lambda: sorted(i for i, w in windows.items() if not w["minimized"])
        with tempfile.TemporaryDirectory() as folder, mock.patch.dict(os.environ, {"XDG_RUNTIME_DIR": folder}), \
                mock.patch.dict(show.__globals__, {"ask": ask, "outputs": lambda: screen}):
            add(10)
            add(11)
            add(12, x=2000)          # окно на другом столе
            show(1)
            self.assertEqual(shown(), [12])
            add(13)                  # новое окно старые не возвращает
            self.assertEqual(shown(), [12, 13])
            show(1)                  # сворачивает только его
            self.assertEqual(shown(), [12])
            show(1)                  # и только его возвращает
            self.assertEqual(shown(), [12, 13])


if __name__ == "__main__":
    unittest.main()
