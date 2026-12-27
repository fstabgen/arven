# запуск: python3 -m unittest discover tests
import random
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT))
from installer import disks as d, install as inst, progress as pr, software as sw  # noqa: E402
from installer.snake import Snake  # noqa: E402


def make(bios=False, loader="systemd-boot", desktop="Arven Desktop", chosen=None, runner=None):
    before = d.demo()
    plan = inst.Plan("ignat", "arven", "Europe/Moscow", {"root": "r00t-secret", "user": "user-secret"}, desktop,
                     None, loader, "yay", chosen or sw.defaults(), d.suggest(before, bios), before, bios, str(ROOT))
    log = tempfile.mktemp()
    return inst.Install(plan, runner(False, log) if runner else inst.Runner(False, log))


def run(job):
    state = inst.new_state(job)
    job.execute(state)
    return state, Path(job.r.log_path).read_text()


class Failing(inst.Runner):
    """команды, в которых есть bad, заканчиваются ошибкой."""
    bad = ""

    def run(self, argv, **kw):
        super().run(argv, **kw)
        if self.bad and self.bad in " ".join(argv):
            raise inst.InstallError("нарочно")
        return ""


class Engine(unittest.TestCase):
    def test_uefi_rehearsal(self):
        state, log = run(make())
        self.assertIsNone(state["error"])
        self.assertEqual(inst.progress(state), 1.0)
        for text in ("pacstrap -K /mnt", "bootctl install", "systemctl enable greetd", "defaults/arven-setup.sh /mnt",
                     "bin/arven-pixdecor", "useradd -m -G wheel", "yay-bin", "umount -R /mnt"):
            self.assertIn(text, log)
        self.assertNotIn("secret", log)
        # временный sudo без пароля убирается
        self.assertIn("rm -f /mnt/etc/sudoers.d/99-arven-install", log)

    def test_bios_uses_grub_on_the_root_disk(self):
        state, log = run(make(bios=True, loader="grub"))
        self.assertIsNone(state["error"])
        self.assertIn("grub-install --target=i386-pc --recheck /dev/nvme0n1", log)
        self.assertNotIn("efibootmgr", log)
        self.assertIn("os-prober", log)                       # рядом осталась Windows

    def test_software_failure_is_not_fatal(self):
        job = make(chosen={"Firefox", "btop"}, runner=Failing)
        job.r.bad = "--needed btop"
        state, log = run(job)
        self.assertIsNone(state["error"])
        self.assertEqual([name for name, _ in job.failed], ["btop"])
        self.assertIn("arven-retry.sh", log)

    def test_fatal_failure_stops_and_cleans_up(self):
        job = make(runner=Failing)
        job.r.bad = "pacstrap"
        state, log = run(job)
        self.assertIn("базовая система", state["error"])
        self.assertNotIn("useradd", log)
        self.assertIn("umount -R /mnt", log)

    def test_failed_checks_touch_nothing(self):
        job = make(runner=Failing)
        job.r.bad = "curl"
        state, log = run(job)
        self.assertTrue(state["error"])
        self.assertNotIn("umount", log)
        self.assertNotIn("sgdisk", log)

    def test_cancel(self):
        job = make()
        job.r.cancel()
        state, log = run(job)
        self.assertIn("прервано", state["error"])
        self.assertNotIn("sgdisk", log)

    def test_wifi_from_iwd(self):
        with tempfile.TemporaryDirectory() as folder:
            (Path(folder) / "Home 5G.psk").write_text("[Security]\nPassphrase=abc12345\n")
            (Path(folder) / ("=%s.open" % "кафе".encode().hex())).write_text("")
            found = dict(inst.wifi_profiles(folder))
        self.assertEqual(len(found), 2)
        self.assertIn("psk=abc12345", found["Home_5G.nmconnection"])
        self.assertIn("ssid=кафе", found["кафе.nmconnection"])


class Bios(unittest.TestCase):
    def test_mbr_on_a_blank_disk(self):
        disks = d.demo()[1:]
        plan = d.suggest(disks, bios=True)
        self.assertEqual(plan[0]["table"], "dos")
        self.assertEqual([p["mount"] for p in plan[0]["parts"]], ["/", "swap"])
        self.assertEqual(d.problems(plan, "grub", bios=True), [])
        self.assertTrue(d.problems(plan, "systemd-boot", bios=True))

    def test_gpt_needs_bios_boot(self):
        disks = d.demo()
        root = d.create(disks[0], *d.free_regions(disks[0])[0])
        d.assign(disks, root, "/")
        self.assertIn("BIOS boot", d.problems(disks, "grub", bios=True)[0])
        plan = d.demo()
        plan = d.suggest(plan, bios=True)
        self.assertEqual([p["mount"] for p in plan[0]["parts"]], [None, None, "bios", "/", "swap"])

    def test_mbr_has_four_places(self):
        disk = d.demo()[1]
        d.new_table(disk, "dos")
        for _ in range(4):
            d.create(disk, d.free_regions(disk)[0][0], d.GiB)
        self.assertEqual(d.free_regions(disk), [])


class Extras(unittest.TestCase):
    def test_snake(self):
        game = Snake(10, 5, random.Random(1))
        game.food = (5, 2)
        game.turn("left")                       # развернуться в себя нельзя
        game.step()
        self.assertEqual((game.score, len(game.body), game.dead), (1, 4, False))
        for _ in range(10):
            game.step()
        self.assertTrue(game.dead)

    def test_mountain(self):
        flat, full = pr.mountain(72, 7, 0), pr.mountain(72, 7, 1)
        self.assertEqual(set(flat), {1})
        self.assertEqual(max(full), 7)
        self.assertAlmostEqual(full.index(7) / 71, pr.SUMMIT, delta=0.03)


if __name__ == "__main__":
    unittest.main()


class RealFiles(unittest.TestCase):
    """все шаги с настоящими записями файлов, но в подставной /mnt и без запуска команд."""

    def install(self, root, desktop="Arven Desktop", **kw):
        class Quiet(inst.Runner):
            def _once(self, argv, input, capture):
                return 0, ""
        old = inst.MNT
        inst.MNT = root
        self.addCleanup(setattr, inst, "MNT", old)
        job = make(desktop=desktop, runner=Quiet, **kw)
        job.r.real = True
        job.preflight = lambda: None                 # проверки требуют live-ISO и root
        return job

    def test_every_step_writes_its_files(self):
        with tempfile.TemporaryDirectory() as root:
            job = self.install(root)
            state, log = run(job)
            self.assertIsNone(state["error"])
            self.assertEqual(state["warned"], set())
            share = Path(root, "home/ignat/.local/share/arven")
            self.assertTrue((share / "bin" / "arven-session").stat().st_mode & 0o100)
            self.assertFalse((share / ".git").exists())
            self.assertFalse((share / "profile").exists())
            self.assertTrue((share / "shell" / "ui").is_symlink() and (share / "shell" / "ui").is_dir())
            self.assertIn("arven-session", Path(root, "etc/greetd/config.toml").read_text())
            self.assertTrue(Path(root, "etc/hostname").exists())

    def test_repeat_over_a_kept_home(self):
        with tempfile.TemporaryDirectory() as root:
            for _ in range(2):
                state, _log = run(self.install(root))
                self.assertIsNone(state["error"])
