# Запуск: python3 -m unittest discover tests
import sys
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
        self.assertIn("mkfs.ext4 -F /dev/nvme0n1p3", text)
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
        self.assertIn("mount /dev/sda1 /mnt", text)
        self.assertIn("mount --mkdir /dev/nvme0n1p1 /mnt/boot/efi", text)
        self.assertFalse(any("nvme" in c and not c.startswith("mount") for c in text))
        # 260 МБ EFI от Windows тесен для systemd-boot
        self.assertEqual(len(d.warnings(self.disks, self.before, "systemd-boot")), 1)
        self.assertEqual(d.warnings(self.disks, self.before, "grub"), [])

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


if __name__ == "__main__":
    unittest.main()
