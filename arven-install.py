#!/usr/bin/env python3
"""Установщик Arven. Пока только разметка дисков, и она НИЧЕГО НЕ ЗАПИСЫВАЕТ.

    python3 arven-install.py          настоящие диски, только чтение
    python3 arven-install.py --demo   выдуманные диски
"""
import json
import os
import shlex
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.join(HERE, "profile", "airootfs", "usr", "local", "bin")]

import get                       # noqa: E402  окно и клавиши те же, что при подключении к сети
from installer import disks as d  # noqa: E402

PLAN = os.path.join(os.environ.get("ARVEN_CACHE", "/tmp/arven"), "plan.json")
MOUNT_NAMES = {"/": "/", "/home": "/home", "efi": "EFI", "swap": "swap", None: ""}


def part_line(part):
    name = part["path"].replace("/dev/", "")
    fs = (part["format"] + " (формат)") if part["format"] else (part["fs"] or "—")
    mark = "новый" if part["new"] else part["label"]
    return "%-11s %9s  %-14s %-6s %s" % (name, d.human(part["size"]), fs, MOUNT_NAMES[part["mount"]], mark)


def choose(ui, page, text, entries, error="", sel=0):
    """entries: [(подпись, значение)]. Возвращает (значение, номер); Esc — (None, 0)."""
    index = ui.menu(page, text, [label for label, _ in entries], error, sel=min(sel, len(entries) - 1), esc=True)
    return (None, 0) if index is None else (entries[index][1], index)


def edit_part(ui, all_disks, disk, part):
    error = ""
    while True:
        entries = [("Назначить: корень /", ("mount", "/")), ("Назначить: /home", ("mount", "/home")),
                   ("Назначить: EFI (загрузка)", ("mount", "efi")), ("Назначить: swap", ("mount", "swap")),
                   ("Не использовать", ("mount", None))]
        entries += [("Форматировать в " + fs, ("format", fs)) for fs in d.FORMATS]
        entries += [("Не форматировать", ("format", None)), ("Удалить раздел", ("delete", None)),
                    ("Назад", ("back", None))]
        choice, _ = choose(ui, "part", part_line(part), entries, error)
        if choice is None or choice[0] == "back":
            return
        action, value = choice
        if action == "delete":
            d.delete(disk, part)
            return
        if action == "mount":
            d.assign(all_disks, part, value)
            return
        if value is None and part["new"]:
            error = "Новый раздел пуст: выберите файловую систему"
            continue
        d.set_format(part, value)
        return


def add_part(ui, all_disks, disk, start, limit):
    error = ""
    while True:
        text = ui.ask("size", "Размер раздела, свободно %s. Например 512M или 20G, пусто — всё." % d.human(limit))
        if text is None:
            return
        try:
            size = d.parse_size(text, limit)
            break
        except d.PlanError as problem:
            error = str(problem)
            ui.menu("size-error", error, ["Ввести заново"], esc=True)
    edit_part(ui, all_disks, disk, d.create(disk, start, size))


def edit_disk(ui, all_disks, before, number):
    error, sel = "", 0
    while True:
        disk, old = all_disks[number], before[number]
        reason = d.editable(disk)
        entries = []
        if not reason:
            rows = [(part["start"], part_line(part), ("part", part)) for part in disk["parts"]]
            rows += [(start, "%-11s %9s  свободно" % ("", d.human(size)), ("free", (start, size)))
                     for start, size in d.free_regions(disk)]
            entries = [(label, value) for _, label, value in sorted(rows, key=lambda row: row[0])]
        if not disk["busy"]:
            entries.append(("Новая таблица GPT (стереть весь диск)", ("wipe", None)))
        if d.changed(disk, old) or any(part["mount"] for part in disk["parts"]):
            entries.append(("Отменить изменения на этом диске", ("reset", None)))
        entries.append(("Назад", ("back", None)))
        text = "%s · %s · %s" % (disk["path"], d.human(disk["size"]), reason or "выберите раздел")
        choice, sel = choose(ui, "disk%d" % number, text, entries, error, sel)
        error = ""
        if choice is None or choice[0] == "back":
            return
        action, value = choice
        if action == "part":
            edit_part(ui, all_disks, disk, value)
        elif action == "free":
            add_part(ui, all_disks, disk, *value)
        elif action == "reset":
            all_disks[number] = d.snapshot(old)
        elif action == "wipe":
            yes, _ = choose(ui, "wipe", "Всё на %s пропадёт (пока только в плане). Продолжить?" % disk["path"],
                            [("Нет", False), ("Да, новая таблица GPT", True)])
            if yes:
                d.new_table(disk)


def review(ui, all_disks, before):
    loader, _ = choose(ui, "loader", "Какой загрузчик поставить?", [
        ("systemd-boot — простой и быстрый", "systemd-boot"),
        ("GRUB — меню с настройками, удобен рядом с Windows", "grub")])
    if loader is None:
        return
    found = d.problems(all_disks, loader)
    if found:
        choose(ui, "problems", "Так установить не получится:", [(line, None) for line in found])
        return
    lost = d.warnings(all_disks, before)
    lines = ["! " + line for line in lost] + [shlex.join(cmd) for cmd in d.commands(all_disks, before, loader)]
    # строка меню обрезается по ширине окна, поэтому длинные переносим
    wrapped = [piece for line in lines for piece in get.textwrap.wrap(line, 56, subsequent_indent="    ")]
    os.makedirs(os.path.dirname(PLAN), exist_ok=True)
    with open(PLAN, "w", encoding="utf-8") as file:
        json.dump({"loader": loader, "disks": all_disks}, file, ensure_ascii=False, indent=2)
    choose(ui, "review", "Пробный режим: команды показаны, но не выполняются.",
           [(line, None) for line in wrapped] + [("Назад", None)])


def run(ui, all_disks):
    before = d.snapshot(all_disks)
    sel = 0
    while True:
        entries = []
        for number, disk in enumerate(all_disks):
            note = "занят" if disk["busy"] else "изменён" if d.changed(disk, before[number]) else \
                   (disk["table"] or "пустой")
            entries.append(("%-13s %9s  %-8s %s" % (disk["path"], d.human(disk["size"]), note, disk["model"]),
                            ("disk", number)))
        entries += [("Проверить план", ("review", None)), ("Выйти (диски не изменены)", ("quit", None))]
        choice, sel = choose(ui, "disks", "Выберите диск:", entries, sel=sel)
        if choice is None:
            continue
        if choice[0] == "quit":
            return
        if choice[0] == "review":
            review(ui, all_disks, before)
        else:
            edit_disk(ui, all_disks, before, choice[1])


def main():
    if not sys.stdin.isatty():
        sys.exit("Нужен терминал.")
    try:
        all_disks = d.demo() if "--demo" in sys.argv else d.scan()
    except (OSError, ValueError, get.subprocess.CalledProcessError) as problem:
        sys.exit("Не удалось прочитать диски: %s" % problem)
    if not all_disks:
        sys.exit("Диски не найдены.")
    ui = get.UI()
    ui.title = "Разметка дисков (пробный режим)"
    ui.open()
    try:
        run(ui, all_disks)
    except KeyboardInterrupt:
        pass
    finally:
        ui.close()
    print("Диски не изменены.")


if __name__ == "__main__":
    main()
