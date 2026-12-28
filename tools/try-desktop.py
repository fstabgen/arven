#!/usr/bin/env python3
"""Проверка рабочих столов из установщика без переустановки системы.

  python3 tools/try-desktop.py --check            есть ли все пакеты (ничего не ставит, root не нужен)
  sudo python3 tools/try-desktop.py XFCE          поставить стол поверх этой системы
  sudo python3 tools/try-desktop.py Noctalia Niri оболочка и оконник под неё
  python3 tools/try-desktop.py --dry-run GNOME    только показать команды

Ставить в виртуалке с чистым Arch: сделать её снимок, проверить стол и откатиться к снимку.
Стол ставится тем же кодом, что и в установщике.
"""
import json
import os
import subprocess
import sys
import tempfile
import urllib.parse
import urllib.request

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
from installer import desktops, install  # noqa: E402

LOGINS = ("greetd", "gdm", "sddm", "lightdm")


class Here(install.Install):
    """те же шаги установщика, только для работающей системы, без /mnt и chroot."""

    def __init__(self, plan, runner):
        super().__init__(plan, runner)
        self.home = os.path.expanduser("~" + plan.user)

    def chroot(self, *argv, **kw):
        return self.r.run(list(argv), **kw)


def plan_for(desktop, wm, user):
    empty = dict.fromkeys(install.Plan._fields)
    empty.update(desktop=desktop, wm=wm, user=user, chosen=[], disks=[], rollback=False)
    return install.Plan(**empty)


def pick(argv):
    """имя стола без учёта регистра и, для оболочки, оконник под неё."""
    names = {item.name.lower(): item for item in desktops.DESKTOPS}
    text = " ".join(argv).lower()
    for name in sorted(names, key=len, reverse=True):
        if text == name or text.startswith(name + " "):
            item = names[name]
            rest = text[len(name):].strip()
            if item.kind != "shell":
                if rest:
                    break
                return item.name, None
            wm = next((w for w in item.wms if w.lower() == rest), None) if rest else item.wms[0]
            if wm:
                return item.name, wm
            break
    sys.exit("Не знаю такого стола. Есть: " + ", ".join(i.name for i in desktops.DESKTOPS))


def check():
    """все ли пакеты всех столов находятся в репозиториях и в AUR."""
    broken = False
    # пустая база установленного: проверяем как на чистой системе, а не поверх того, что уже стоит
    clean = tempfile.TemporaryDirectory()
    os.symlink("/var/lib/pacman/sync", os.path.join(clean.name, "sync"))
    for item in desktops.DESKTOPS:
        repo, aur = desktops.packages(item.name, item.wms[0] if item.wms else None)
        found = subprocess.run(["pacman", "-Sp", "--noconfirm", "--dbpath", clean.name, "--print-format", "%n"] + repo,
                               capture_output=True, text=True, stdin=subprocess.DEVNULL)
        problems = []
        if found.returncode:
            # чего именно не хватает, pacman пишет строками «::» в обычный вывод
            problems = found.stderr.strip().splitlines()
            problems += [line for line in found.stdout.splitlines() if line.startswith("::")]
        for name in aur:
            url = "https://aur.archlinux.org/rpc/v5/info?arg[]=" + urllib.parse.quote(name)
            try:
                with urllib.request.urlopen(url, timeout=15) as reply:
                    if not json.load(reply)["resultcount"]:
                        problems.append("в AUR нет пакета " + name)
            except OSError as problem:
                problems.append("AUR не отвечает: %s" % problem)
        print(("✗ " if problems else "✓ ") + item.name)
        for line in problems:
            print("    " + line)
        broken = broken or bool(problems)
    return 1 if broken else 0


def main(argv):
    if argv == ["--check"]:
        return check()
    dry = "--dry-run" in argv
    argv = [a for a in argv if a != "--dry-run"]
    if not argv:
        print(__doc__)
        return 2
    name, wm = pick(argv)
    if name == "Arven Desktop":
        sys.exit("Arven Desktop проверяется обычной установкой: ему нужны файлы из репозитория.")
    user = os.environ.get("SUDO_USER") or (os.environ.get("USER") if dry else None)
    if not dry and (os.geteuid() != 0 or not user or user == "root"):
        sys.exit("Запустите через sudo из-под обычного пользователя.")
    log = "/tmp/arven-try.log" if dry else "/var/log/arven-try.log"
    runner = install.Runner(not dry, log)
    if dry:
        runner.log = print
    install.MNT = ""
    here = Here(plan_for(name, wm, user or "user"), runner)
    try:
        here.chroot("pacman", "-Syu", "--noconfirm", "--needed", "networkmanager", *install.gpu(), retries=2)
        here.desktop()
        # прежний экран входа мешает включить новый
        for login in LOGINS:
            here.chroot("systemctl", "disable", login, check=False)
        here.services()
        if here.item.kind == "shell":
            here.notes()
    except install.InstallError as problem:
        print("Не получилось: %s\nПодробности: %s" % (problem, log))
        return 1
    if here.aur_desktop:
        print("Из AUR поставьте сами: yay -S " + " ".join(here.aur_desktop))
    print("Готово: %s%s. Перезагрузитесь." % (name, " на " + wm if wm else ""))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
