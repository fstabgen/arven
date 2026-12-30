# запуск: python3 -m unittest discover tests
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
from installer import disks as d  # noqa: E402


class Plan(unittest.TestCase):
    def setUp(self):
        self.disks = d.demo()
        self.before = d.snapshot(self.disks)

    def dualboot(self):
        disk = self.disks[0]
        start, size = d.free_regions(disk)[0]
        root = d.create(disk, start, size)
        d.assign(self.disks, root, "/")
        d.assign(self.disks, disk["parts"][0], "efi")
        return disk, root

    def test_dualboot_keeps_windows_and_esp(self):
        disk, root = self.dualboot()
        self.assertEqual(d.problems(self.disks, "grub"), [])
        self.assertEqual(d.warnings(self.disks, self.before), [])
        text = [" ".join(c) for c in d.commands(self.disks, self.before, "grub")]
        self.assertFalse(any("zap" in c or "mkfs.fat" in c or c.startswith("sgdisk -d") for c in text))
        self.assertIn("mkfs.btrfs -f /dev/nvme0n1p3", text)
        self.assertIn("mount --mkdir /dev/nvme0n1p1 /mnt/boot/efi", text)
        self.assertIn("mount --mkdir /dev/nvme0n1p1 /mnt/boot",
                      [" ".join(c) for c in d.commands(self.disks, self.before, "systemd-boot")])

    def test_new_partition_stays_inside_the_gap(self):
        disk, root = self.dualboot()
        windows = disk["parts"][1]
        self.assertGreaterEqual(root["start"], windows["start"] + windows["size"])
        self.assertLessEqual(root["start"] + root["size"], disk["size"] - d.MiB)
        self.assertEqual(d.free_regions(disk), [])

    def test_blank_disk_needs_a_table(self):
        disk = self.disks[1]
        self.assertTrue(d.editable(disk))
        d.new_table(disk)
        self.assertIsNone(d.editable(disk))
        start, size = d.free_regions(disk)[0]
        efi = d.create(disk, start, d.parse_size("512M", size))
        d.assign(self.disks, efi, "efi")
        start, size = d.free_regions(disk)[0]
        d.assign(self.disks, d.create(disk, start, size), "/")
        self.assertEqual(d.problems(self.disks, "systemd-boot"), [])
        text = [" ".join(c) for c in d.commands(self.disks, self.before, "systemd-boot")]
        self.assertEqual(text[0], "sgdisk --zap-all /dev/sda")
        self.assertIn("-t 1:ef00", text[2])
        self.assertNotIn("nvme", " ".join(text))

    def test_efi_and_root_on_different_disks(self):
        blank = self.disks[1]
        d.new_table(blank)
        d.assign(self.disks, d.create(blank, *d.free_regions(blank)[0]), "/")
        d.assign(self.disks, self.disks[0]["parts"][0], "efi")
        self.assertEqual(d.problems(self.disks, "grub"), [])
        text = [" ".join(c) for c in d.commands(self.disks, self.before, "grub")]
        self.assertIn("mount -t btrfs /dev/sda1 /mnt", text)
        self.assertIn("mount --mkdir /dev/nvme0n1p1 /mnt/boot/efi", text)
        self.assertFalse(any("nvme" in c and not c.startswith("mount") for c in text))
        # 260 МБ EFI от Windows тесен для systemd-boot
        self.assertEqual(len(d.warnings(self.disks, self.before, "systemd-boot")), 1)
        self.assertEqual(d.warnings(self.disks, self.before, "grub"), [])

    def test_resize(self):
        disk = self.disks[0]
        start, size = d.free_regions(disk)[0]
        part = d.create(disk, start, 20 * d.GiB)
        self.assertEqual(d.max_size(disk, part), size)
        d.resize(disk, part, size + d.GiB)
        self.assertEqual(part["size"], size)
        d.resize(disk, part, 30 * d.GiB)
        self.assertEqual(d.free_regions(disk)[0][1], size - 30 * d.GiB)
        with self.assertRaises(d.PlanError):
            d.resize(disk, disk["parts"][1], d.GiB)

    def test_suggestion_only_adds(self):
        plan = d.suggest(self.disks)
        self.assertEqual(self.disks, self.before)             # пока не принято, план не меняется
        self.assertEqual(d.problems(plan, "grub"), [])
        self.assertEqual(d.warnings(plan, self.before), [])
        self.assertEqual([p["mount"] for p in plan[0]["parts"]], ["efi", None, "/", "swap"])
        self.assertEqual(plan[1:], self.before[1:])           # пустой диск и флешку не тронули
        text = [" ".join(c) for c in d.commands(plan, self.before, "grub")]
        self.assertFalse(any("zap" in c or "mkfs.fat" in c or c.startswith("sgdisk -d") for c in text))

    def test_suggestion_uses_blank_disk(self):
        del self.disks[0]
        plan = d.suggest(self.disks)
        self.assertTrue(plan[0]["wipe"])
        self.assertEqual([p["mount"] for p in plan[0]["parts"]], ["efi", "/", "swap"])
        self.assertEqual(plan[1], self.disks[1])
        self.assertEqual(d.problems(plan, "systemd-boot"), [])

    def test_suggestion_without_space(self):
        del self.disks[1]
        disk = self.disks[0]
        d.create(disk, *d.free_regions(disk)[0])
        with self.assertRaises(d.PlanError):
            d.suggest(self.disks)

    def test_live_medium_is_locked(self):
        self.assertTrue(self.disks[2]["busy"])
        self.assertIn("занят", d.editable(self.disks[2]))

    def test_one_mount_point_each(self):
        disk, root = self.dualboot()
        other = disk["parts"][1]
        d.assign(self.disks, other, "/")
        self.assertIsNone(root["mount"])
        self.assertIn("Windows", " ".join(d.warnings(self.disks, self.before)))

    def test_problems(self):
        self.assertEqual(len(d.problems(self.disks, "grub")), 2)

    def test_delete(self):
        d.delete(self.disks[0], self.disks[0]["parts"][1])
        self.assertIn(["sgdisk", "-d", "2", "/dev/nvme0n1"], d.commands(self.disks, self.before, "grub"))
        self.assertEqual(len(d.warnings(self.disks, self.before)), 1)

    def test_sizes(self):
        self.assertEqual(d.parse_size("20", 100 * d.GiB), 20 * d.GiB)
        self.assertEqual(d.parse_size("512м", d.GiB), 512 * d.MiB)
        self.assertEqual(d.parse_size("", 7 * d.MiB), 7 * d.MiB)
        for bad in ("abc", "200G", "0"):
            with self.assertRaises(d.PlanError):
                d.parse_size(bad, 100 * d.GiB)


class Lsblk(unittest.TestCase):
    def test_flat_output_is_refused(self):
        with self.assertRaises(d.PlanError):
            d.parse_lsblk({"blockdevices": [
                {"type": "disk", "path": "/dev/vda", "size": d.GiB, "pttype": "gpt"},
                {"type": "part", "path": "/dev/vda1", "size": d.MiB, "start": 2048}]})

    def test_mount_deep_inside_locks_the_disk(self):
        disk, = d.parse_lsblk({"blockdevices": [{"type": "disk", "path": "/dev/sda", "size": d.GiB, "children": [
            {"type": "part", "path": "/dev/sda1", "size": d.MiB, "start": 2048, "children": [
                {"type": "dm", "path": "/dev/mapper/x", "mountpoints": ["/x"]}]}]}]})
        self.assertTrue(disk["busy"])

    def test_scan_asks_for_a_tree(self):
        calls = []
        old = d.subprocess.run
        d.subprocess.run = lambda argv, **kw: calls.append(argv) or type("R", (), {"stdout": '{"blockdevices": []}'})
        try:
            d.scan()
        finally:
            d.subprocess.run = old
        self.assertIn("--tree", calls[0])
        self.assertTrue(calls[0][-1].startswith("NAME,"))

    def test_compare_with_kernel(self):
        disks = d.demo()[:1]
        with tempfile.TemporaryDirectory() as sysfs:
            for part in ("nvme0n1p1", "nvme0n1p2"):
                folder = Path(sysfs, "nvme0n1", part)
                folder.mkdir(parents=True)
                (folder / "partition").write_text("1")
            d.verify(disks, sysfs)
            del disks[0]["parts"][1]
            with self.assertRaises(d.PlanError):
                d.verify(disks, sysfs)


if __name__ == "__main__":
    unittest.main()
