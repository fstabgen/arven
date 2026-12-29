import os
import shutil
import subprocess
import tempfile
import unittest

ROOT = os.path.join(os.path.dirname(__file__), "..")


class Session(unittest.TestCase):
    def start(self, wayfire):
        with tempfile.TemporaryDirectory() as folder:
            os.makedirs(folder + "/arven/bin")
            shutil.copy(ROOT + "/bin/arven-session", folder + "/arven/bin/")
            for name, body in (("arven/bin/arven-apply", ""), ("wayfire", wayfire)):
                with open(os.path.join(folder, name), "w") as file:
                    file.write("#!/bin/sh\n" + body + "\n")
                os.chmod(os.path.join(folder, name), 0o755)
            os.makedirs(folder + "/state/arven")
            env = dict(os.environ, PATH=folder + ":" + os.environ["PATH"], XDG_STATE_HOME=folder + "/state")
            env.pop("LIBGL_ALWAYS_SOFTWARE", None)
            done = subprocess.run([folder + "/arven/bin/arven-session"], env=env, capture_output=True, text=True,
                                  stdin=subprocess.DEVNULL)
            self.screen = done.stdout
            with open(folder + "/state/arven/wayfire.log") as file:
                return done.returncode, file.read().split()

    def test_software_rendering_when_there_is_no_3d(self):
        code, log = self.start('if [ -z "$LIBGL_ALWAYS_SOFTWARE" ]; then echo Failed to create renderer; exit 1; fi\n'
                               'echo software $WLR_RENDERER_ALLOW_SOFTWARE')
        self.assertEqual((code, log), (0, ["software", "1"]))

    def test_other_failures_are_not_retried(self):
        self.assertEqual(self.start("echo crash; exit 3"), (3, ["crash"]))
        self.assertIn("с ошибкой (код 3)", self.screen)
        self.assertIn("crash", self.screen.split("из журнала:")[1])


if __name__ == "__main__":
    unittest.main()
