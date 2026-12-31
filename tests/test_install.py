# запуск: python3 -m unittest discover tests
import random
import sys
import tempfile
import unittest
from unittest import mock
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT))
from installer import cache, disks as d, install as inst, progress as pr, software as sw  # noqa: E402
from installer.tetris import Game  # noqa: E402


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
    def test_tetris(self):
        game = Game(10, random.Random(1))
        game.board[9] = [1] * 4 + [0] * 4 + [1] * 2
        game.shape, game.x, game.y = ["1111"], 4, 0
        game.key(" ")
        self.assertEqual((game.lines, game.score, game.best, any(game.board[9])), (1, 100, 100, False))
        game.key("p")
        x = game.x
        game.key("left")
        self.assertEqual(game.x, x)             # на паузе не двигается
        game.key("p")
        while not game.over:
            game.key(" ")
        game.key("enter")
        self.assertEqual((game.score, game.over, game.best >= 100), (0, False, True))

    def test_mountain(self):
        flat, full = pr.mountain(72, 7, 0), pr.mountain(72, 7, 1)
        self.assertEqual(set(flat), {1})
        self.assertEqual(max(full), 7)
        self.assertAlmostEqual(full.index(7) / 71, pr.SUMMIT, delta=0.03)



class Iso(unittest.TestCase):
    def test_live_medium_hides_green_like_the_installed_system(self):
        entries = 0
        for path in (ROOT / "profile").rglob("*"):
            if path.suffix not in (".conf", ".cfg") or path.is_symlink():    # resolv.conf — ссылка в пустоту
                continue
            for line in path.read_text(encoding="utf-8").splitlines():
                if "archisobasedir=" in line:
                    entries += 1
                    self.assertTrue(line.endswith(inst.CONSOLE_COLORS), "%s: %s" % (path.name, line))
        self.assertEqual(entries, 11)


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


class Answers(unittest.TestCase):
    ANSWERS = {"user": "ignat", "host": "arven", "timezone": "UTC", "desktop": "Arven Desktop", "wm": None,
               "aur": "yay", "software": {"Firefox", "btop"},
               "passwords": {"root": "r00t-secret", "user": "user-secret"}}

    def test_roundtrip_keeps_only_hashes(self):
        with tempfile.TemporaryDirectory() as folder:
            path = str(Path(folder, "answers.json"))
            cache.save(path, self.ANSWERS)
            self.assertNotIn("secret", Path(path).read_text())
            self.assertEqual(Path(path).stat().st_mode & 0o777, 0o600)
            loaded = cache.load(path)
            self.assertEqual(loaded["software"], {"Firefox", "btop"})
            self.assertTrue(loaded["passwords"]["root"].startswith("$6$"))
            job = make()
            job.p = job.p._replace(passwords=loaded["passwords"])
            _state, log = run(job)
            self.assertIn("chpasswd -e", log)
            self.assertNotIn("$6$", log)
            cache.forget(path)
            self.assertIsNone(cache.load(path))

    def test_broken_cache_is_ignored(self):
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder, "answers.json")
            for text in ("", "[]", '{"desktop": "нет такого"}'):
                path.write_text(text)
                self.assertIsNone(cache.load(str(path)))

    def test_reason(self):
        lines = ["downloading...", "error: failed retrieving file 'x'", "==> ERROR: Failed to install packages"]
        self.assertIn("failed retrieving", inst.reason(lines))
        self.assertIn("==> ERROR", inst.reason(lines))
        self.assertEqual(inst.reason(["a", "b"]), "a | b")


class Leftovers(unittest.TestCase):
    """EFI-раздел с прошлой установки, ядра на нём уже лежат."""

    def install(self, keep_linux):
        before = d.demo()
        old = d.create(before[0], *d.free_regions(before[0])[0])
        old.update(new=False, fs="ext4")
        disks = d.snapshot(before)
        d.assign(disks, disks[0]["parts"][0], "efi")
        if keep_linux:
            d.assign(disks, d.create(disks[1], *self.blank(disks[1])), "/")
        else:
            d.assign(disks, disks[0]["parts"][-1], "/")
        job = make(chosen={"Firefox"})
        job.p = job.p._replace(disks=disks, before=before)
        peek = tempfile.mkdtemp()
        Path(peek, "intel-ucode.img").write_text("x")
        old_dir, inst.ESP_PEEK = inst.ESP_PEEK, peek
        self.addCleanup(setattr, inst, "ESP_PEEK", old_dir)
        return run(job)

    @staticmethod
    def blank(disk):
        d.new_table(disk)
        return d.free_regions(disk)[0]

    def test_own_leftovers_are_removed(self):
        state, log = self.install(keep_linux=False)
        self.assertIsNone(state["error"])
        self.assertLess(log.index("rm -f /mnt/boot/intel-ucode.img"), log.index("pacstrap"))

    def test_another_linux_stops_before_writing(self):
        state, log = self.install(keep_linux=True)
        self.assertIn("GRUB", state["error"])
        for text in ("sgdisk", "mkfs", "rm -f /mnt/boot"):
            self.assertNotIn(text, log)

    def test_resources(self):
        disks = d.suggest(d.demo())
        self.assertEqual(inst.resource_warnings(disks, "Arven Desktop", 5, 8 * d.GiB), [])
        self.assertEqual(len(inst.resource_warnings(disks, "GNOME", 600, d.GiB)), 2)

    def test_rollback_layout(self):
        for loader in ("systemd-boot", "grub"):
            job = make(loader=loader)
            disks = d.snapshot(job.p.disks)
            root = next(p for disk in disks for p in disk["parts"] if p["mount"] == "/")
            root["format"] = "btrfs"
            job.p = job.p._replace(disks=disks, rollback=True)
            state, log = run(job)
            self.assertIsNone(state["error"])
            for text in ("subvolume create /mnt/@", "chattr +C /mnt/@images", "subvol=@,compress=zstd:1",
                         "/mnt/.snapshots", "00-arven-snapshot.hook", "btrfs-progs"):
                self.assertIn(text, log)
            self.assertLess(log.index("subvol=@,"), log.index("pacstrap"))

    def test_no_rollback_by_default(self):
        state, log = run(make())
        self.assertNotIn("subvolume", log)
        self.assertNotIn("arven-snapshot", log)



class Mirrors(unittest.TestCase):
    def pick(self, speeds, listed):
        """speeds: что отвечает curl по имени зеркала. возвращает новый mirrorlist."""
        written = {}

        class Fake:
            real = True

            def run(self, argv, **kw):
                host = argv[-1].split("/")[2]
                return speeds.get(host, "000 0")

            def log(self, text):
                pass

            def write(self, path, text, **kw):
                written[path] = text

        step = inst.Install.__new__(inst.Install)
        step.r = Fake()
        text = "".join("Server = %s\n" % server for server in listed)
        with mock.patch("builtins.open", mock.mock_open(read_data=text)):
            step.mirror()
        return written.get(inst.MIRRORLIST, text)

    def test_fastest_goes_first(self):
        slow, yandex = "https://slow.example/$repo/os/$arch", inst.SPARE_MIRRORS[2]
        result = self.pick({"slow.example": "200 40000", "mirror.yandex.ru": "200 3000000",
                            "fastly.mirror.pkgbuild.com": "404 900000000"}, [slow])
        self.assertEqual(result.splitlines()[:2], ["Server = " + yandex, "Server = " + slow])

    def test_no_mirror_answers(self):
        with self.assertRaises(inst.InstallError):
            self.pick({}, ["https://dead.example/$repo/os/$arch"])

if __name__ == "__main__":
    unittest.main()
