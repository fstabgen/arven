#!/usr/bin/env python3
"""Установщик Arven. Диски, программы, помощник AUR. Пока НИЧЕГО НЕ ЗАПИСЫВАЕТ.

    python3 arven-install.py          настоящие диски, только чтение
    python3 arven-install.py --demo   выдуманные диски
"""
import json
import os
import shlex
import subprocess
import sys
import textwrap

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

from installer import disks as d  # noqa: E402
from installer import software as sw  # noqa: E402
from installer import tui  # noqa: E402

PLAN = os.path.join(os.environ.get("ARVEN_CACHE", "/tmp/arven"), "plan.json")
SLOTS = (("/", "/ (система)", True), ("efi", "EFI (загрузка)", True),
         ("/home", "/home", False), ("swap", "swap", False))


def short(path):
    return path.replace("/dev/", "")


def fs_text(part):
    return (part["format"] + ", формат") if part["format"] else (part["fs"] or "без ФС")


def header(g, title, hint):
    g.put(0, 0, "", width=g.w, bg=tui.PANEL)
    g.put(2, 0, "ARVEN", tui.WHITE)
    g.put(9, 0, title, tui.TEXT)
    g.put(g.w - 17, 0, "пробный режим", tui.DIM)
    g.put(0, g.h - 1, " " + hint, tui.DIM, tui.PANEL, width=g.w)


class App:
    def __init__(self, term, disks):
        self.term, self.disks = term, disks
        self.before = d.snapshot(disks)
        self.colors = {}
        self.chosen = sw.defaults()
        self.aur = "yay"
        self.cursor, self.scroll = 0, 0
        self.tab, self.row = 0, 0

    # ─────────────────────────── диски ───────────────────────────
    def color(self, part):
        """Свой цвет у каждого раздела; он не меняется, когда добавляют соседние."""
        alive = [p["path"] for disk in self.disks for p in disk["parts"]]
        self.colors = {path: c for path, c in self.colors.items() if path in alive}
        for path in alive:
            if path not in self.colors:
                used = list(self.colors.values())
                self.colors[path] = min(tui.PART_COLORS, key=lambda c: (used.count(c), c))
        return self.colors[part["path"]]

    def segments(self, disk):
        items = [(p["start"], p["size"], p) for p in disk["parts"]]
        items += [(start, size, None) for start, size in d.free_regions(disk)]
        return sorted(items, key=lambda item: item[0])

    def bar(self, g, x, y, w, disk):
        items = self.segments(disk)[:w] if disk["parts"] or not d.editable(disk) else []
        if not items:
            for row in (y, y + 1):
                g.put(x, row, "░" * w, tui.FREE)
            return
        total = sum(size for _, size, _ in items)
        widths = [max(1, round(size / total * w)) for _, size, _ in items]
        while sum(widths) != w:
            big = max(range(len(widths)), key=widths.__getitem__)
            widths[big] += 1 if sum(widths) < w else -1
        for (_, _, part), wide in zip(items, widths):
            for row in (y, y + 1):
                g.put(x, row, ("█" if part else "░") * wide, self.color(part) if part else tui.FREE)
            x += wide

    def lines(self):
        """Строки левой части: (вид, диск, данные, можно ли выбрать)."""
        out = []
        for disk in self.disks:
            out.append(("disk", disk, None, not disk["busy"]))
            out += [("bar", disk, 0, False), ("bar", disk, 1, False)]
            if disk["busy"]:
                out += [("part", disk, p, False) for p in disk["parts"]]
            elif d.editable(disk):
                out.append(("init", disk, None, True))
            else:
                out += [("part", disk, p, True) if p else ("free", disk, (start, size), True)
                        for start, size, p in self.segments(disk)]
            out.append(("gap", None, None, False))
        out.append(("next", None, None, True))
        return out

    def draw_disks(self, g):
        header(g, "Разметка дисков", "↑↓ выбор · Enter действия · Esc выход")
        side = 30 if g.w >= 100 else 27
        left = min(g.w - side - 5, 92)
        lines = self.lines()
        picks = [i for i, line in enumerate(lines) if line[3]]
        self.cursor = max(0, min(self.cursor, len(picks) - 1))
        current = picks[self.cursor]
        room = g.h - 4
        self.scroll = max(min(self.scroll, current - 3), current - room + 2, 0)
        self.scroll = min(self.scroll, max(0, len(lines) - room))
        for y, i in enumerate(range(self.scroll, min(len(lines), self.scroll + room)), 2):
            kind, disk, data, _ = lines[i]
            cur = i == current
            bg, mark = (tui.SEL, "▸ ") if cur else (tui.BG, "  ")
            if kind == "disk":
                note = "занят системой" if disk["busy"] else "изменён" \
                    if d.changed(disk, self.before[self.disks.index(disk)]) else ""
                g.put(1, y, "%s%s  %s  %s" % (mark, disk["path"], d.human(disk["size"]), disk["model"]),
                      tui.DIM if disk["busy"] else tui.WHITE, bg, width=left)
                if note:
                    g.put(left - 14, y, note.rjust(15), tui.DIM, bg)
            elif kind == "bar" and data == 0:
                self.bar(g, 3, y, left - 3, disk)
            elif kind == "part":
                g.put(1, y, mark, tui.WHITE, bg)
                g.put(3, y, "■", self.color(data), bg)
                slot = {"efi": "EFI", None: ""}.get(data["mount"], data["mount"])
                text = " %-10s %8s  %-13s  %s" % (short(data["path"]), d.human(data["size"]), fs_text(data),
                                                 "новый" if data["new"] else data["label"])
                g.put(4, y, text, tui.DIM if disk["busy"] else tui.TEXT, bg, width=left - 12)
                g.put(left - 8, y, ("→ " + slot if slot else "").ljust(9), tui.WHITE, bg)
            elif kind == "free":
                g.put(1, y, "%s░ свободно %s · Enter: создать раздел" % (mark, d.human(data[1])),
                      tui.WHITE if cur else tui.DIM, bg, width=left)
            elif kind == "init":
                g.put(1, y, mark + "Нет таблицы GPT · Enter: создать", tui.WHITE if cur else tui.DIM, bg,
                      width=left)
            elif kind == "next":
                g.put(1, y, mark + "Дальше: программы →", tui.WHITE, bg, width=left)
        self.draw_slots(g, g.w - side - 1, side)

    def draw_slots(self, g, x, w):
        g.box(x, 2, w, g.h - 4, "Разделы системы")
        y = 4
        for mount, label, required in SLOTS:
            found = [(disk, p) for disk in self.disks for p in disk["parts"] if p["mount"] == mount]
            g.put(x + 2, y, label, tui.WHITE)
            if found:
                disk, part = found[0]
                g.put(x + 2, y + 1, "■", self.color(part))
                g.put(x + 4, y + 1, "%s  %s" % (short(part["path"]), d.human(part["size"])), width=w - 6)
                g.put(x + 4, y + 2, fs_text(part), tui.DIM, width=w - 6)
                y += 4
            else:
                g.put(x + 2, y + 1, "не назначен" if required else "не обязателен", tui.DIM)
                y += 3
        found = d.problems(self.disks, "grub")
        text = [line for problem in found for line in textwrap.wrap(problem, w - 4)] or ["✓ Можно продолжать"]
        start = max(y, g.h - 3 - len(text))
        for i, line in enumerate(text[:g.h - 3 - start]):
            g.put(x + 2, start + i, line, tui.DIM if found else tui.WHITE)

    def part_menu(self, disk, part):
        entries = [("Назначить: корень /", "mount", "/"), ("Назначить: EFI", "mount", "efi"),
                   ("Назначить: /home", "mount", "/home"), ("Назначить: swap", "mount", "swap"),
                   ("Не использовать", "mount", None)]
        entries += [("Форматировать в " + fs, "format", fs) for fs in d.FORMATS]
        if not part["new"]:
            entries.append(("Не форматировать", "format", None))
        entries.append(("Удалить раздел", "delete", None))
        title = "%s · %s" % (short(part["path"]), d.human(part["size"]))
        index = self.term.popup(self.draw_disks, title, [e[0] for e in entries])
        if index is None:
            return
        _, action, value = entries[index]
        if action == "delete":
            d.delete(disk, part)
        elif action == "mount":
            d.assign(self.disks, part, value)
        else:
            d.set_format(part, value)

    def disk_menu(self, disk):
        number = self.disks.index(disk)
        entries = ["Новая таблица GPT (стереть весь диск)", "Отменить изменения на этом диске"]
        index = self.term.popup(self.draw_disks, disk["path"], entries)
        if index == 0:
            yes = self.term.popup(self.draw_disks, "Стереть диск?", ["Нет", "Да, новая таблица GPT"],
                                  "Всё на %s пропадёт. Пока только в плане." % disk["path"])
            if yes == 1:
                d.new_table(disk)
        elif index == 1:
            self.disks[number] = d.snapshot(self.before[number])

    def create(self, disk, start, limit):
        text = "Свободно %s. Например 512M или 20G, пусто — всё место." % d.human(limit)
        while True:
            value = self.term.prompt(self.draw_disks, "Размер раздела", text)
            if value is None:
                return
            try:
                size = d.parse_size(value, limit)
                break
            except d.PlanError as problem:
                text = str(problem)
        self.part_menu(disk, d.create(disk, start, size))

    def disks_screen(self):
        for key in self.term.loop(self.draw_disks):
            lines = [line for line in self.lines() if line[3]]
            if key in ("up", "down"):
                self.cursor = (self.cursor + (1 if key == "down" else -1)) % len(lines)
            elif key == "esc":
                if self.term.popup(self.draw_disks, "Выйти из установщика?", ["Остаться", "Выйти"]) == 1:
                    return "quit"
            elif key == "enter":
                kind, disk, data, _ = lines[self.cursor]
                if kind == "disk":
                    self.disk_menu(disk)
                elif kind == "init":
                    self.disk_menu(disk)
                elif kind == "part":
                    self.part_menu(disk, data)
                elif kind == "free":
                    self.create(disk, *data)
                else:
                    found = d.problems(self.disks, "grub")
                    if not found:
                        return "next"
                    self.term.popup(self.draw_disks, "Ещё не всё", ["Понятно"], ". ".join(found) + ".")

    # ────────────────────────── программы ──────────────────────────
    def shown(self):
        return [s for s in sw.SOFTWARE if s.cat == sw.CATEGORIES[self.tab]]

    def draw_software(self, g):
        header(g, "Программы", "←→ вкладки · ↑↓ выбор · Пробел отметить · Enter дальше · Esc назад")
        x = 2
        for i, name in enumerate(sw.CATEGORIES):
            g.put(x, 2, " %s " % name, tui.WHITE if i == self.tab else tui.DIM, tui.SEL if i == self.tab else tui.BG)
            x += len(name) + 2 + (1 if g.w >= 90 else 0)
        g.put(2, 3, "─" * (g.w - 4), tui.LINE)
        items = self.shown()
        room = g.h - 10
        top = max(0, self.row - room + 1)
        for y, i in enumerate(range(top, min(len(items), top + room)), 4):
            soft, cur = items[i], i == self.row
            on = soft.name in self.chosen
            box = "[✓]" if on else "[ ]"
            g.put(2, y, "%s %s %s" % ("▸" if cur else " ", box, soft.name),
                  tui.DIM if soft.builtin else tui.WHITE if cur or on else tui.TEXT,
                  tui.SEL if cur else tui.BG, width=g.w - 16)
            g.put(g.w - 14, y, soft.source.rjust(12), tui.DIM, tui.SEL if cur else tui.BG)
        soft = items[self.row]
        g.put(2, g.h - 5, "─" * (g.w - 4), tui.LINE)
        g.put(2, g.h - 4, soft.about, tui.WHITE, width=g.w - 4)
        names = "GitHub, релиз Happ" if soft.source == "github" else " ".join(soft.packages)
        g.put(2, g.h - 3, "Пакеты: " + names, tui.DIM, width=g.w - 20)
        g.put(g.w - 16, g.h - 3, ("выбрано: %d" % len(self.chosen)).rjust(14), tui.DIM)

    def software_screen(self):
        for key in self.term.loop(self.draw_software):
            items = self.shown()
            if key in ("left", "right", "tab"):
                self.tab = (self.tab + (-1 if key == "left" else 1)) % len(sw.CATEGORIES)
                self.row = 0
            elif key in ("up", "down"):
                self.row = (self.row + (1 if key == "down" else -1)) % len(items)
            elif key == "space":
                if not items[self.row].builtin:
                    self.chosen ^= {items[self.row].name}
            elif key == "enter":
                return "next"
            elif key == "esc":
                return "back"

    # ──────────────────────── помощник AUR ─────────────────────────
    def aur_screen(self):
        sel = [name for name, _, _ in sw.AUR_HELPERS].index(self.aur)

        def draw(g):
            header(g, "Помощник AUR", "↑↓ выбор · Enter дальше · Esc назад")
            w = min(g.w - 4, 70)
            x, y = (g.w - w) // 2, max(2, (g.h - 14) // 2)
            g.box(x, y, w, 13, "Помощник AUR")
            g.put(x + 3, y + 2, "Он ставит программы из AUR, пользовательского репозитория.", tui.DIM)
            for i, (name, _, about) in enumerate(sw.AUR_HELPERS):
                cur = i == sel
                g.put(x + 3, y + 4 + i * 3, (" ▸ " if cur else "   ") + name, tui.WHITE if cur else tui.TEXT,
                      tui.SEL if cur else tui.PANEL, width=w - 6)
                g.put(x + 6, y + 5 + i * 3, about, tui.DIM)
            g.put(x + 3, y + 11, "Если не знаете, что выбрать, берите yay.", tui.WHITE)

        for key in self.term.loop(draw):
            if key in ("up", "down"):
                sel = (sel + 1) % len(sw.AUR_HELPERS)
            elif key in ("enter", "esc"):
                self.aur = sw.AUR_HELPERS[sel][0]
                return "next" if key == "enter" else "back"

    # ─────────────────────────── проверка ──────────────────────────
    def report(self, loader):
        lines = [("! " + text, tui.WHITE) for text in d.warnings(self.disks, self.before, loader)]
        lines += [("Загрузчик: %s · помощник AUR: %s" % (loader, self.aur), tui.WHITE), ("", tui.TEXT)]
        for source, packages in sw.by_source(self.chosen).items():
            lines.append(("%s: %s" % (source, " ".join(packages)), tui.TEXT))
        lines += [("", tui.TEXT), ("Команды для дисков (НЕ выполняются):", tui.DIM)]
        lines += [(shlex.join(cmd), tui.TEXT) for cmd in d.commands(self.disks, self.before, loader)]
        return lines

    def review_screen(self):
        def blank(g):
            header(g, "Проверка", "")

        index = self.term.popup(blank, "Какой загрузчик поставить?", [
            "systemd-boot — простой и быстрый", "GRUB — удобен рядом с Windows"])
        if index is None:
            return "back"
        loader = ("systemd-boot", "grub")[index]
        lines = self.report(loader)
        os.makedirs(os.path.dirname(PLAN), exist_ok=True)
        with open(PLAN, "w", encoding="utf-8") as file:
            json.dump({"loader": loader, "aur": self.aur, "software": sorted(self.chosen),
                       "disks": self.disks}, file, ensure_ascii=False, indent=2)
        top, wrapped = 0, []

        def draw(g):
            header(g, "Проверка плана", "↑↓ прокрутка · Enter завершить · Esc назад")
            wrapped[:] = [(piece, color) for text, color in lines
                          for piece in (textwrap.wrap(text, g.w - 4, subsequent_indent="    ") or [""])]
            for y, (text, color) in enumerate(wrapped[top:top + g.h - 4], 2):
                g.put(2, y, text, color)

        for key in self.term.loop(draw):
            if key == "down":
                top = min(top + 1, max(0, len(wrapped) - self.term.size[1] + 4))
            elif key == "up":
                top = max(0, top - 1)
            elif key == "esc":
                return "back"
            elif key == "enter":
                return "next"

    def run(self):
        screens = (self.disks_screen, self.software_screen, self.aur_screen, self.review_screen)
        step = 0
        while step < len(screens):
            result = screens[step]()
            if result == "quit":
                return
            step += 1 if result == "next" else -1


def main():
    if not sys.stdin.isatty():
        sys.exit("Нужен терминал.")
    try:
        all_disks = d.demo() if "--demo" in sys.argv else d.scan()
    except (OSError, ValueError, subprocess.CalledProcessError) as problem:
        sys.exit("Не удалось прочитать диски: %s" % problem)
    if not all_disks:
        sys.exit("Диски не найдены.")
    term = tui.Terminal()
    term.open()
    try:
        App(term, all_disks).run()
    except KeyboardInterrupt:
        pass
    finally:
        term.close()
    print("Диски не изменены.")


if __name__ == "__main__":
    main()
