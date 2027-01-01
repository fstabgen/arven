"""настоящая установка по плану. без real=True ничего не выполняется: команды только пишутся в журнал.

порядок шагов взят из aster. пароли передаются только через stdin и в журнал не попадают.
"""
import collections
import json
import os
import re
import shlex
import shutil
import signal
import subprocess
import time

from . import desktops
from . import mirrors
from . import netmeter
from .cache import Hashed
from . import disks as d
from . import software as sw

MNT = "/mnt"
TMP_SUDO = "/etc/sudoers.d/99-arven-install"
# эти файлы на EFI-разделе pacman откажется перезаписывать
BOOT_FILES = ("vmlinuz-linux", "initramfs-linux.img", "initramfs-linux-fallback.img", "intel-ucode.img",
              "amd-ucode.img")
LINUX_FS = ("ext4", "ext3", "btrfs", "xfs", "f2fs", "crypto_LUKS", "LVM2_member")
ESP_PEEK = "/run/arven-esp"
MIRRORLIST = "/etc/pacman.d/mirrorlist"
NEEDED = ("lsblk", "sgdisk", "sfdisk", "wipefs", "partprobe", "udevadm", "mkfs.ext4", "mkfs.fat", "mkfs.btrfs",
          "mkswap", "pacstrap", "genfstab", "arch-chroot", "curl")

Plan = collections.namedtuple(
    "Plan", "user host timezone passwords desktop wm loader aur chosen disks before bios source rollback city mirror",
    defaults=(False, "", "auto"))
Step = collections.namedtuple("Step", "title func seconds fatal quick")

# палитра текстовой консоли: зелёный (цвета 2 и 10) заменён на серый, чтобы «OK» от systemd не бросался в глаза
CONSOLE_COLORS = ("vt.default_red=0,170,136,170,0,170,0,170,85,255,170,255,85,255,85,255 "
                  "vt.default_grn=0,0,136,85,0,0,170,170,85,85,170,255,85,85,255,255 "
                  "vt.default_blu=0,0,136,0,170,170,170,170,85,85,170,85,255,255,255,255")


class InstallError(Exception):
    pass


class Skipped(InstallError):
    """программу пропустили клавишей s."""


# эти процессы не убиваем даже принудительно: pacman испортит базу, arch-chroot не отмонтирует за собой
CAREFUL = ("pacman", "arch-chroot", "unshare", "mount", "umount")


def kill_group(group, spare=CAREFUL, proc="/proc"):
    """SIGKILL всем в группе, кроме осторожных."""
    for pid in os.listdir(proc):
        if not pid.isdigit():
            continue
        try:
            with open(os.path.join(proc, pid, "stat"), encoding="utf-8", errors="replace") as file:
                text = file.read()
            comm = text[text.index("(") + 1:text.rindex(")")]
            if int(text[text.rindex(")") + 2:].split()[2]) == group and comm not in spare:
                os.kill(int(pid), signal.SIGKILL)
        except (OSError, ValueError, IndexError):
            continue


def reason(lines):
    """строки, объясняющие неудачу: сообщения об ошибках или хотя бы конец вывода."""
    errors = [line.strip() for line in lines
              if re.match(r"\s*(==> )?(error|ошибка)\b", line, re.I) or "exists in filesystem" in line]
    return " | ".join(list(dict.fromkeys(errors))[:4] or [line.strip() for line in list(lines)[-3:]])


class Runner:
    def __init__(self, real, log_path, delay=0.0):
        self.real, self.delay, self.log_path = real, delay, log_path
        self.line, self.proc, self.cancelled = "", None, False
        self.recent = collections.deque(maxlen=200)     # вывод последней команды
        self.history = collections.deque(maxlen=2000)   # для подробного лога на экране
        self.skippable, self.skipping = "", None        # что можно пропустить и когда об этом попросили
        self.meter = netmeter.Meter()                   # скорость и объём загрузки
        os.makedirs(os.path.dirname(log_path), exist_ok=True)

    def log(self, text):
        self.line = text
        self.history.append(text)
        expected = netmeter.download_size(text)
        if expected:
            self.meter.start(expected)
        with open(self.log_path, "a", encoding="utf-8") as file:
            file.write(text + "\n")

    def check_cancel(self):
        if self.cancelled:
            raise InstallError("прервано пользователем")

    def skip(self):
        """просит пропустить текущую программу. второй раз — принудительно."""
        if not self.skippable:
            return
        again, self.skipping = self.skipping is not None, self.skipping or time.monotonic()
        proc = self.proc
        if not proc or proc.poll() is not None:
            return
        try:
            if again:
                kill_group(proc.pid)
            else:
                os.killpg(proc.pid, signal.SIGTERM)
        except OSError:
            pass

    def check_skip(self):
        if self.skipping is not None:
            raise Skipped(self.skippable)

    def cancel(self):
        self.cancelled = True
        if self.proc and self.proc.poll() is None:
            try:
                os.killpg(self.proc.pid, signal.SIGTERM)
            except OSError:
                pass

    def run(self, argv, input=None, check=True, retries=1, capture=False, cleanup=False):
        if not cleanup:                      # уборка выполняется и после отмены
            self.check_cancel()
            self.check_skip()
        self.log("$ " + shlex.join(argv))
        if not self.real:
            end = time.monotonic() + self.delay
            while time.monotonic() < end and not self.cancelled and self.skipping is None:
                time.sleep(0.05)
            if not cleanup:
                self.check_skip()
            return ""
        for attempt in range(1, retries + 1):
            code, out = self._once(argv, input, capture)
            if code == 0:
                return out
            if not cleanup:
                self.check_cancel()
                self.check_skip()                    # убитую по просьбе команду не повторяем
            if attempt < retries:
                self.log("не вышло (код %d), пробую ещё раз" % code)
                time.sleep(3)
        if check:
            name = argv[2] if argv[0] == "arch-chroot" else argv[0]
            raise InstallError("%s: код %d. %s" % (name, code, reason(self.recent) or shlex.join(argv)))
        return ""

    def _once(self, argv, input, capture):
        self.recent.clear()
        env = dict(os.environ, LANG="C.UTF-8", LC_ALL="C.UTF-8", GIT_TERMINAL_PROMPT="0")
        self.meter.start(0)
        # без этого pacman держит «… downloading...» в буфере и на экране висит одно «Retrieving packages»
        if not capture and shutil.which("stdbuf"):
            argv = ["stdbuf", "-oL", "-eL"] + argv
        try:
            # своя сессия: программы не лезут в клавиатуру и не получают ctrl+c напрямую
            self.proc = subprocess.Popen(
                argv, env=env, stdin=subprocess.PIPE if input else subprocess.DEVNULL,
                stdout=subprocess.PIPE, stderr=subprocess.PIPE if capture else subprocess.STDOUT,
                start_new_session=True)
        except OSError as problem:
            self.log(str(problem))
            return 127, ""
        if input:
            self.proc.stdin.write(input.encode())
            self.proc.stdin.close()
        if capture:
            out = self.proc.stdout.read().decode("utf-8", "replace")
            errors = self.proc.stderr.read().decode("utf-8", "replace").strip()
            self.recent.extend(errors.splitlines())
            self.log(errors)
            return self.proc.wait(), out
        for raw in self.proc.stdout:
            text = raw.decode("utf-8", "replace").rstrip()
            if text:
                self.recent.append(text.split("\r")[-1])
                self.log(text.split("\r")[-1])
        self.proc.stdout.close()
        return self.proc.wait(), ""

    def write(self, path, text, mode=0o644, append=False):
        self.check_cancel()
        self.log("запись %s" % path)
        if self.real:
            os.makedirs(os.path.dirname(path), exist_ok=True)
            with open(path, "a" if append else "w", encoding="utf-8") as file:
                file.write(text)
            os.chmod(path, mode)


def resource_warnings(disks, desktop, programs, memory):
    """хватит ли памяти и места. только советы: установку они не запрещают."""
    heavy = desktop in ("GNOME", "KDE Plasma")
    found = []
    if memory and memory < 1.8 * d.GiB:
        found.append("оперативки всего %s: установка или сборка программ могут не пройти" % d.human(memory))
    elif memory and heavy and memory < 3.6 * d.GiB:
        found.append("оперативки %s: для %s это мало" % (d.human(memory), desktop))
    need = int((8 + (6 if heavy else 3) + 0.6 * programs) * d.GiB)
    root = next((p for disk in disks for p in disk["parts"] if p["mount"] == "/"), None)
    if root and root["size"] < need:
        found.append("на / всего %s, а с выбранным лучше иметь от %s" % (d.human(root["size"]), d.human(need)))
    return found


def memory_size(path="/proc/meminfo"):
    try:
        with open(path) as file:
            return int(re.search(r"^MemTotal:\s+(\d+) kB", file.read(), re.M).group(1)) * 1024
    except (OSError, AttributeError):
        return 0


def disk_state(disks):
    """то, что не должно меняться между составлением плана и записью."""
    return [(disk["path"], disk["size"], disk["table"], disk["busy"],
             [(p["num"], p["start"], p["size"], p["fs"]) for p in disk["parts"]]) for disk in disks]


def ucode():
    try:
        with open("/proc/cpuinfo") as file:
            text = file.read()
    except OSError:
        return []
    return ["intel-ucode"] if "GenuineIntel" in text else ["amd-ucode"] if "AuthenticAMD" in text else []


def branch(source):
    """из какой ветки взят установщик; None, если это не клон git."""
    try:
        found = subprocess.run(["git", "-C", source, "rev-parse", "--abbrev-ref", "HEAD"],
                               capture_output=True, text=True)
    except OSError:
        return None
    return found.stdout.strip() if found.returncode == 0 else None


def gpu():
    try:
        out = subprocess.run(["lspci"], capture_output=True, text=True).stdout.lower()
    except OSError:
        out = ""
    cards = " ".join(line for line in out.splitlines() if "vga" in line or "display" in line or "3d" in line)
    found = ["mesa"]
    if "amd" in cards or "ati " in cards:
        found.append("vulkan-radeon")
    if "intel" in cards:
        found.append("vulkan-intel")
    if "nvidia" in cards:
        found.append("vulkan-nouveau")
    return found


class Install:
    def __init__(self, plan, runner, rescan=d.scan):
        self.p, self.r, self.rescan = plan, runner, rescan
        self.failed = []                     # [(название, команда для повтора)]
        self.skipped = []                    # то же для пропущенных по просьбе
        self.touched = False                 # начали ли менять диски
        self.stale = []                      # старые файлы ядра на EFI-разделе
        self.soft = [s for s in sw.SOFTWARE if s.name in plan.chosen and not s.builtin]
        self.item = desktops.find(plan.desktop)
        self.repo, self.aur_desktop = desktops.packages(plan.desktop, plan.wm)
        self.home = "/home/" + plan.user

    # ── помощники ──
    def chroot(self, *argv, **kw):
        return self.r.run(["arch-chroot", MNT] + list(argv), **kw)

    def as_user(self, *argv, **kw):
        user = self.p.user
        return self.chroot("runuser", "-u", user, "--", "env", "HOME=" + self.home, "USER=" + user, *argv, **kw)

    def write(self, path, text, **kw):
        self.r.write(MNT + path, text, **kw)

    def own(self, *paths):
        self.chroot("chown", "-R", "%s:%s" % (self.p.user, self.p.user), *paths)

    def mounted(self, mount):
        return next((p for disk in self.p.disks for p in disk["parts"] if p["mount"] == mount), None)

    def mirror(self):
        """ставит первыми выбранное или самые быстрые из ближних: живое, но медленное качает часами."""
        if self.p.mirror == "keep":
            self.r.log("зеркала: оставляю mirrorlist как есть")
            return
        if not self.r.real:
            self.r.run(["curl", "-fsSI", "--max-time", "10", "https://geo.mirror.pkgbuild.com"])
            return
        try:
            with open(MIRRORLIST, encoding="utf-8") as file:
                text = file.read()
        except OSError:
            text = ""
        listed = [line.split("=", 1)[1].strip() for line in text.splitlines()
                  if line.strip().startswith("Server") and "=" in line]
        if self.p.mirror == "auto":
            servers = mirrors.candidates(mirrors.load(), self.p.timezone, mirrors.read_zones(), listed[:3])
            best = mirrors.rank(servers, self.r.log, self.r.check_cancel)
            if not best:
                raise InstallError("ни одно зеркало Arch не отвечает. проверьте интернет или включите другую "
                                   "сеть, например раздачу с телефона")
        else:
            best = [self.p.mirror]
        if listed[:len(best)] != best:
            self.r.write(MIRRORLIST, mirrors.prepend(text, best))

    # ── шаги ──
    def preflight(self):
        found = d.problems(self.p.disks, self.p.loader, self.p.bios)
        if found:
            raise InstallError("план неполный: " + ". ".join(found))
        if self.r.real:
            if os.geteuid() != 0:
                raise InstallError("нужны права root")
            if not os.path.isdir("/run/archiso"):
                raise InstallError("настоящая установка работает только с установочной флешки")
            missing = [tool for tool in NEEDED if not shutil.which(tool)]
            if missing:
                raise InstallError("не хватает программ: " + ", ".join(missing))
            if disk_state(self.rescan()) != disk_state(self.p.before):
                raise InstallError("диски изменились после составления плана. запустите установщик заново")
        self.mirror()
        self.r.run(["timedatectl", "set-ntp", "true"], check=False)
        self.check_esp()

    def check_esp(self):
        """systemd-boot кладёт ядра прямо на EFI-раздел, а там могли остаться чужие или старые."""
        efi = self.mounted("efi")
        if self.p.loader != "systemd-boot" or not efi or efi["new"] or efi["format"]:
            return
        self.r.run(["mount", "--mkdir", "-o", "ro", efi["path"], ESP_PEEK])
        try:
            self.stale = [name for name in BOOT_FILES if os.path.exists(os.path.join(ESP_PEEK, name))]
        finally:
            self.r.run(["umount", ESP_PEEK], check=False)
        other = [p["path"] for disk in self.p.disks for p in disk["parts"]
                 if p["fs"] in LINUX_FS and not p["new"] and not p["format"]]
        if self.stale and other:
            raise InstallError("на %s уже лежит ядро Linux, возможно от системы на %s. выберите загрузчик GRUB: "
                               "он её не заденет" % (efi["path"], ", ".join(other)))
    def disks(self):
        self.touched = True
        for cmd in d.commands(self.p.disks, self.p.before, self.p.loader, self.p.rollback):
            try:
                self.r.run(list(cmd), input=cmd.input, retries=3 if cmd[0] == "partprobe" else 1)
            except InstallError as error:
                if cmd[0] != "mount":
                    raise
                # настоящая причина отказа mount есть только в журнале ядра
                kernel = self.r.run(["dmesg"], capture=True, check=False, cleanup=True)
                found = [line for line in kernel.splitlines() if re.search("btrfs|ext4|fat", line, re.I)]
                for line in found[-15:]:
                    self.r.log(line)
                raise InstallError("\n".join([str(error)] + found[-2:])) from None
        for name in self.stale:              # других Linux нет, значит это остатки прошлой установки
            self.r.run(["rm", "-f", MNT + "/boot/" + name])

    def base_packages(self):
        found = ["base", "linux", "linux-firmware", "base-devel", "sudo", "networkmanager", "git", "curl", "nano",
                 "python", "fastfetch", "pipewire", "pipewire-pulse", "pipewire-alsa", "wireplumber",
                 "zram-generator", "noto-fonts", "noto-fonts-emoji", "ttf-jetbrains-mono", "terminus-font",
                 "bash-completion"] + ucode() + gpu()
        if self.p.desktop == "Arven Desktop":
            found.append("zsh")          # нужна уже при создании пользователя
        if self.p.loader == "grub":
            found.append("grub")
        if not self.p.bios:
            found.append("efibootmgr")
        if any(p["fs"] in ("ntfs", "BitLocker") and not p["format"] for disk in self.p.disks for p in disk["parts"]):
            found += ["os-prober", "ntfs-3g"]
        if any(p["format"] == "btrfs" or p["mount"] and p["fs"] == "btrfs"
               for disk in self.p.disks for p in disk["parts"]):
            found.append("btrfs-progs")
        if any(s.source == "flatpak" for s in self.soft):
            found.append("flatpak")
        return list(dict.fromkeys(found))

    def pacstrap(self):
        self.r.run(["pacstrap", "-K", MNT] + self.base_packages(), retries=3)

    def fstab(self):
        text = self.r.run(["genfstab", "-U", MNT], capture=True)
        # после отката у подтома @ будет другой номер, монтируем только по имени
        text = re.sub(r",subvolid=\d+", "", text)
        self.write("/etc/fstab", text)

    def settings(self):
        p = self.p
        self.chroot("ln", "-sf", "/usr/share/zoneinfo/" + p.timezone, "/etc/localtime")
        self.chroot("hwclock", "--systohc", check=False)
        self.write("/etc/locale.gen", "en_US.UTF-8 UTF-8\nru_RU.UTF-8 UTF-8\n")
        self.chroot("locale-gen")
        self.write("/etc/locale.conf", "LANG=ru_RU.UTF-8\n")
        self.write("/etc/vconsole.conf", "KEYMAP=us\nFONT=cyr-sun16\n")
        self.write("/etc/hostname", p.host + "\n")
        self.write("/etc/hosts", "127.0.0.1 localhost\n::1 localhost\n127.0.1.1 %s\n" % p.host)
        self.write("/etc/X11/xorg.conf.d/00-keyboard.conf",
                   'Section "InputClass"\n    Identifier "keyboard"\n    MatchIsKeyboard "on"\n'
                   '    Option "XkbLayout" "us,ru"\n    Option "XkbOptions" "grp:alt_shift_toggle"\nEndSection\n')
        self.write("/etc/systemd/zram-generator.conf", "[zram0]\nzram-size = ram / 2\ncompression-algorithm = zstd\n")
        self.chroot("mkinitcpio", "-P")
        if self.r.real:
            for name, text in wifi_profiles("/var/lib/iwd"):
                self.write("/etc/NetworkManager/system-connections/" + name, text, mode=0o600)

    def branding(self):
        self.r.run(["bash", os.path.join(self.p.source, "defaults", "arven-setup.sh"), MNT])

    def users(self):
        p = self.p
        shell = "/usr/bin/zsh" if p.desktop == "Arven Desktop" else "/bin/bash"
        self.chroot("useradd", "-m", "-G", "wheel", "-s", shell, p.user)
        for name, password in (("root", p.passwords["root"]), (p.user, p.passwords["user"])):
            flags = ["-e"] if isinstance(password, Hashed) else []
            self.chroot("chpasswd", *flags, input="%s:%s\n" % (name, password))
        self.write("/etc/sudoers.d/10-wheel", "%wheel ALL=(ALL:ALL) ALL\n", mode=0o440)
        # на время установки sudo не спрашивает пароль: нужно для AUR. убирается в конце
        self.write(TMP_SUDO, "%s ALL=(ALL:ALL) NOPASSWD: ALL\n" % p.user, mode=0o440)

    def desktop(self):
        packages = self.repo
        if self.p.desktop == "Arven Desktop":
            with open(os.path.join(self.p.source, "packages.txt"), encoding="utf-8") as file:
                packages = list(dict.fromkeys(packages + file.read().split()))
        self.chroot("pacman", "-S", "--noconfirm", "--needed", *packages, retries=3)

    def arven(self):
        share = self.home + "/.local/share/arven"
        self.r.log("копирую Arven в " + share)
        if self.r.real:
            # profile нужен только для сборки ISO, и его ссылки здесь ведут в пустоту.
            # старую копию заменяем целиком, как это делает arven-update
            shutil.rmtree(MNT + share, ignore_errors=True)
            shutil.copytree(self.p.source, MNT + share, symlinks=True,
                            ignore=shutil.ignore_patterns(".git", "__pycache__", "profile"))
            # версия нужна arven-update, чтобы понимать, есть ли новее
            found = subprocess.run(["git", "-C", self.p.source, "rev-parse", "HEAD"], capture_output=True, text=True)
            if found.returncode == 0:
                with open(MNT + share + "/.version", "w", encoding="utf-8") as file:
                    file.write(found.stdout)
        self.own(self.home + "/.local")
        if branch(self.p.source) == "main":
            # иначе первое же обновление предложит «вернуться» на stable
            self.write(self.home + "/.config/arven/channel", "main\n")
            self.own(self.home + "/.config")
        # без .zshrc первый вход с консоли начался бы с мастера настройки zsh
        rc = self.home + "/.zshrc"
        if self.p.desktop == "Arven Desktop" and not (self.r.real and os.path.exists(MNT + rc)):
            with open(os.path.join(self.p.source, "defaults", "zshrc"), encoding="utf-8") as file:
                self.write(rc, file.read())
            self.own(rc)
        config = self.home + "/.config/arven/settings.json"
        # город из простой установки нужен погоде в «Пуске». свои настройки на сохранённом /home не трогаем
        if self.p.city and self.p.desktop == "Arven Desktop" and not (self.r.real and os.path.exists(MNT + config)):
            self.write(config, json.dumps({"version": 4, "launcher": {"city": self.p.city}}) + "\n")
            self.own(self.home + "/.config")
        try:
            self.as_user(share + "/bin/arven-pixdecor")
        except InstallError:
            self.r.check_cancel()
            self.failed.append(("скругления окон", "~/.local/share/arven/bin/arven-pixdecor"))

    def loader(self):
        if self.p.loader == "grub":
            if self.p.bios:
                self.chroot("grub-install", "--target=i386-pc", "--recheck", d.root_disk(self.p.disks)["path"])
            else:
                self.chroot("grub-install", "--target=x86_64-efi", "--efi-directory=/boot/efi",
                            "--bootloader-id=Arven", "--recheck")
            self.chroot("sed", "-i", 's/^GRUB_DISTRIBUTOR=.*/GRUB_DISTRIBUTOR="Arven"/', "/etc/default/grub")
            # сообщения systemd при загрузке видны: quiet из стандартной строки Arch убираем
            self.chroot("sed", "-i", r"/^GRUB_CMDLINE_LINUX_DEFAULT=/ s/\bquiet\b *//", "/etc/default/grub")
            self.write("/etc/default/grub", '\nGRUB_CMDLINE_LINUX="$GRUB_CMDLINE_LINUX %s"\n' % CONSOLE_COLORS,
                       append=True)
            if "os-prober" in self.base_packages():
                self.write("/etc/default/grub", "\nGRUB_DISABLE_OS_PROBER=false\n", append=True)
            self.chroot("grub-mkconfig", "-o", "/boot/grub/grub.cfg")
            return
        self.chroot("bootctl", "install")
        uuid = self.r.run(["blkid", "-s", "UUID", "-o", "value", self.mounted("/")["path"]], capture=True).strip()
        images = "".join("initrd  /%s.img\n" % name for name in ucode()) + "initrd  /initramfs-linux.img\n"
        self.write("/boot/loader/loader.conf", "default arven.conf\ntimeout 4\nconsole-mode max\neditor no\n")
        self.write("/boot/loader/entries/arven.conf",
                   "title   Arven Linux\nlinux   /vmlinuz-linux\n%soptions root=UUID=%s%s rw %s\n" % (
                       images, uuid, " rootflags=subvol=@" if self.p.rollback else "", CONSOLE_COLORS))

    def services(self):
        extra = ["bluetooth", "power-profiles-daemon"] if self.p.desktop == "Arven Desktop" else []
        for name in ["NetworkManager", "systemd-timesyncd", "fstrim.timer", self.item.login] + extra:
            self.chroot("systemctl", "enable", name)
        if self.item.login != "greetd":
            return
        options = "--time --remember"
        program = "tuigreet"
        if self.p.desktop == "Arven Desktop":
            command = self.home + "/.local/share/arven/bin/arven-session"
            # подписи на одном языке: без этого часть на русском, часть на английском и транслитом
            program = "env LC_ALL=en_US.UTF-8 tuigreet"
            options += (" --asterisks --greeting 'a r v e n' --greet-align center --window-padding 1"
                        " --theme 'text=white;time=darkgray;border=darkgray;title=yellow;greet=yellow;"
                        "prompt=white;input=yellow;action=darkgray;button=yellow'")
        else:
            command = {"Hyprland": "start-hyprland", "Niri": "niri-session", "Mango": "mango"}[self.p.wm or self.p.desktop]
            options += " --remember-session --sessions /usr/share/wayland-sessions"
        self.write("/etc/greetd/config.toml", '[terminal]\nvt = 1\n\n[default_session]\n'
                   'command = "%s %s --cmd %s"\nuser = "greeter"\n' % (program, options, command))

    def aur_helper(self):
        package = next(pkg for name, pkg, _ in sw.AUR_HELPERS if name == self.p.aur)
        try:
            self.as_user("bash", "-c", "cd /tmp && git clone https://aur.archlinux.org/%s.git && cd %s && "
                         "makepkg -si --noconfirm" % (package, package), retries=1)
        except InstallError:
            self.r.check_cancel()
            self.failed.append((self.p.aur, "git clone https://aur.archlinux.org/%s.git && cd %s && makepkg -si"
                                % (package, package)))
            raise

    def install_one(self, name, source, packages, skippable=True):
        joined = " ".join(packages)
        retry = {"pacman": "sudo pacman -S --needed " + joined, "aur": "%s -S --needed %s" % (self.p.aur, joined),
                 "flatpak": "flatpak install flathub " + joined,
                 "github": "curl -fLo happ.pkg.tar.zst %s && sudo pacman -U happ.pkg.tar.zst" % joined}[source]
        self.r.skippable, self.r.skipping = name if skippable else "", None
        try:
            if source == "pacman":
                self.chroot("pacman", "-S", "--noconfirm", "--needed", *packages, retries=2)
            elif source == "aur":
                self.as_user(self.p.aur, "-S", "--noconfirm", "--needed", *packages)
            elif source == "flatpak":
                self.chroot("flatpak", "install", "-y", "--noninteractive", "flathub", *packages, retries=2)
            else:
                file = "/var/cache/arven-download.pkg.tar.zst"     # /tmp внутри chroot каждый раз пустой
                self.r.run(["curl", "-fL", packages[0], "-o", MNT + file], retries=3)
                self.chroot("pacman", "-U", "--noconfirm", file)
                self.chroot("rm", "-f", file)
        except Skipped:
            self.skipped.append((name, retry))
            self.r.log("пропустил " + name)
            self.unlock()
        except InstallError:
            self.r.check_cancel()
            self.failed.append((name, retry))
        finally:
            self.r.skippable, self.r.skipping = "", None

    def unlock(self):
        """после прерванного pacman мог остаться замок: без этого не поставится следующая программа."""
        self.r.skippable, self.r.skipping = "", None
        self.r.run(["sh", "-c", 'pgrep -x pacman >/dev/null || rm -f "$1"', "sh", MNT + "/var/lib/pacman/db.lck"],
                   check=False)

    def software(self):
        if any(s.name == "Steam" for s in self.soft):
            self.chroot("sed", "-i", r"/^#\[multilib\]/,/^#Include/ s/^#//", "/etc/pacman.conf")
            self.chroot("pacman", "-Syu", "--noconfirm", retries=2, check=False)
        if any(s.source == "flatpak" for s in self.soft):
            self.chroot("flatpak", "remote-add", "--if-not-exists", "flathub",
                        "https://dl.flathub.org/repo/flathub.flatpakrepo", check=False)
        for package in self.aur_desktop:
            self.install_one(package, "aur", [package], skippable=False)
        for soft in self.soft:
            self.install_one(soft.name, soft.source, list(soft.packages))

    def notes(self):
        """памятки для готовых оболочек: у них своя настройка."""
        name = self.p.desktop
        if name == "serpantinum":
            try:
                self.as_user("git", "clone", "--depth", "1", "https://github.com/ilyamiro/serpantinum",
                             self.home + "/serpantinum", retries=2)
            except InstallError:
                self.r.check_cancel()
                self.failed.append((name, "git clone https://github.com/ilyamiro/serpantinum ~/serpantinum"))
            self.write(self.home + "/post-install.sh", "#!/bin/sh\n# у serpantinum свой интерактивный установщик."
                       " прочитайте его README.\ncd ~/serpantinum && ls && less README.md\n", mode=0o755)
            self.own(self.home + "/post-install.sh")
        elif self.item.kind == "shell":
            self.write(self.home + "/arven-first-run.txt",
                       "%s установлена. добавьте её в автозапуск %s по инструкции: %s\n"
                       % (name, self.p.wm, self.item.url))
            self.own(self.home + "/arven-first-run.txt")

    def rollback_tools(self):
        """снимок перед каждым обновлением и удалением пакетов."""
        with open(os.path.join(self.p.source, "bin", "arven-snapshot"), encoding="utf-8") as file:
            self.write("/usr/local/bin/arven-snapshot", file.read(), mode=0o755)
        self.write("/etc/pacman.d/hooks/00-arven-snapshot.hook",
                   "[Trigger]\nOperation = Upgrade\nOperation = Remove\nType = Package\nTarget = *\n\n"
                   "[Action]\nDescription = Снимок системы перед изменениями\nWhen = PreTransaction\n"
                   "Exec = /usr/local/bin/arven-snapshot create pacman\n")

    def finish(self):
        # в конце, чтобы сама установка не плодила снимки
        if self.p.rollback:
            self.rollback_tools()
        if self.failed or self.skipped:
            lines = "".join("# %s: не поставилось\n%s\n\n" % item for item in self.failed)
            lines += "".join("# %s: пропущено\n%s\n\n" % item for item in self.skipped)
            self.write(self.home + "/arven-retry.sh", "#!/bin/sh\n# этого нет после установки\n\n" + lines,
                       mode=0o755)
            self.own(self.home + "/arven-retry.sh")

    def cleanup(self):
        if not self.touched:                  # ничего не трогали, значит и отмонтировать нечего
            return
        run = lambda *argv: self.r.run(list(argv), check=False, cleanup=True)
        run("rm", "-f", MNT + TMP_SUDO)
        if self.r.real and os.path.isdir(MNT + "/var/log"):
            shutil.copy(self.r.log_path, MNT + "/var/log/arven-install.log")
        run("sync")
        swap = self.mounted("swap")
        if swap:
            run("swapoff", swap["path"])
        run("umount", "-R", MNT)

    def steps(self):
        """seconds — примерная длительность, по ней считается прогресс. quick — быстрые шаги в начале."""
        found = [Step("проверки", self.preflight, 5, True, True),
                 Step("разметка дисков", self.disks, 15, True, True),
                 Step("базовая система", self.pacstrap, 240, True, False),
                 Step("fstab", self.fstab, 2, True, False),
                 Step("язык, время, сеть", self.settings, 40, True, False),
                 Step("оформление Arven", self.branding, 2, False, False),
                 Step("пользователи", self.users, 3, True, False),
                 Step("рабочий стол", self.desktop, 200, True, False)]
        if self.p.desktop == "Arven Desktop":
            found.append(Step("файлы Arven", self.arven, 30, True, False))
        found += [Step("загрузчик", self.loader, 25, True, False),
                  Step("службы", self.services, 3, True, False),
                  Step("помощник AUR", self.aur_helper, 30, False, False)]
        if self.soft or self.aur_desktop:
            found.append(Step("программы", self.software, 30 + 35 * len(self.soft), False, False))
        if self.item.kind == "shell":
            found.append(Step("памятка", self.notes, 5, False, False))
        found.append(Step("завершение", self.finish, 3, False, False))
        return found

    def execute(self, state):
        """выполняет шаги, записывая ход в state. всегда убирает за собой."""
        try:
            for number, step in enumerate(state["steps"]):
                state["step"], state["since"] = number, time.monotonic()
                try:
                    step.func()
                    self.r.check_cancel()
                except Exception as problem:            # noqa: BLE001
                    self.r.log("ошибка на шаге «%s»: %s" % (step.title, problem))
                    if step.fatal or self.r.cancelled:
                        state["error"] = "%s: %s" % (step.title, problem)
                        return
                    state["warned"].add(number)
                    if not any(step.title == name for name, _ in self.failed):
                        self.r.log("продолжаю без этого шага")
        finally:
            try:
                self.cleanup()
            except Exception as problem:                # noqa: BLE001
                self.r.log("уборка: %s" % problem)
            state["finished"] = True


def new_state(install):
    return {"steps": install.steps(), "step": 0, "since": time.monotonic(), "warned": set(),
            "error": None, "finished": False}


def progress(state, now=None):
    """0..1. внутри долгого шага ползёт всё медленнее и не доходит до конца шага."""
    if state["finished"] and not state["error"]:
        return 1.0
    steps = state["steps"]
    total = sum(step.seconds for step in steps)
    done = sum(step.seconds for step in steps[:state["step"]])
    step = steps[state["step"]]
    spent = (now or time.monotonic()) - state["since"]
    part = spent / (spent + step.seconds * 0.6)
    return min(0.99, (done + step.seconds * part) / total)


def wifi_profiles(folder):
    """переносит сети, к которым подключались через iwd, в NetworkManager."""
    found = []
    if not os.path.isdir(folder):
        return found
    for entry in sorted(os.listdir(folder)):
        stem, _, kind = entry.rpartition(".")
        if kind not in ("psk", "open"):
            continue
        try:
            ssid = bytes.fromhex(stem[1:]).decode("utf-8") if stem.startswith("=") else stem
            with open(os.path.join(folder, entry), encoding="utf-8") as file:
                text = file.read()
        except (OSError, ValueError):
            continue
        clean = lambda value: value.replace("\\", "\\\\")
        profile = "[connection]\nid=%s\ntype=wifi\n\n[wifi]\nssid=%s\n" % (clean(ssid), clean(ssid))
        if kind == "psk":
            secret = re.search(r"^Passphrase=(.*)$", text, re.M) or re.search(r"^PreSharedKey=(.*)$", text, re.M)
            if not secret:
                continue
            profile += "\n[wifi-security]\nkey-mgmt=wpa-psk\npsk=%s\n" % secret.group(1)
        name = re.sub(r"[^\w.-]", "_", ssid) + ".nmconnection"
        found.append((name, profile))
    return found
