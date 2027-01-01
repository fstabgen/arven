import subprocess
import tempfile
import unittest
from pathlib import Path

SCRIPT = str(Path(__file__).resolve().parent.parent / "bin" / "arven-camera")


def run(prefix):
    return subprocess.run([SCRIPT, prefix], capture_output=True, text=True, check=True).stdout.split()


class Camera(unittest.TestCase):
    def test_reports_who_holds_the_device(self):
        # вместо /dev/video0 обычный файл с тем же поиском по /proc
        with tempfile.TemporaryDirectory() as folder:
            prefix = str(Path(folder).resolve() / "video")
            self.assertEqual(run(prefix), [])
            Path(prefix + "0").touch()
            self.assertEqual(run(prefix), [])
            with open(prefix + "0") as camera:
                holder = subprocess.Popen(["sleep", "5"], stdin=camera)
            try:
                self.assertEqual(run(prefix), ["sleep"])
            finally:
                holder.kill()
                holder.wait()


if __name__ == "__main__":
    unittest.main()
