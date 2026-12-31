#!/usr/bin/env python3
"""установщик Arven. на установочной флешке это настоящая установка, в другой системе — репетиция.

    python3 arven-install.py             с флешки УСТАНОВКА, иначе настоящие диски только на чтение
    python3 arven-install.py --check     репетиция: настоящие диски, ничего не записывается
    python3 arven-install.py --demo      выдуманные диски (--bios — как на компьютере без UEFI)

окно, логотип, цвета и клавиши — те же, что при подключении к сети (get.py).
"""
import json
import os
import re
import shlex
import signal
import subprocess
import sys
import textwrap
import threading
import time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.join(HERE, "profile", "airootfs", "usr", "local", "bin")]

import get                              # noqa: E402
from installer import accounts          # noqa: E402
from installer import cache             # noqa: E402
from installer import desktops          # noqa: E402
from installer import places            # noqa: E402
from installer import disks as d        # noqa: E402
from installer import holiday           # noqa: E402
from installer import install as inst       # noqa: E402
from installer import mirrors           # noqa: E402
from installer import netmeter          # noqa: E402
from installer import progress as pr        # noqa: E402
from installer import tetris               # noqa: E402
from installer import software as sw    # noqa: E402

PLAN = os.path.join(os.environ.get("ARVEN_CACHE", "/tmp/arven"), "plan.json")
PART_COLORS = ("5b9cf5", "6fcf7f", "e8c45a", "ef6b73", "b98af0", "4fd0cf", "f0955a", "f07fb5")
SLOTS = (("/", "/ (система)", True), ("efi", "EFI (загрузка)", True),
         ("/home", "/home", False), ("swap", "swap", False))
NOTE = "пробный режим"
LOG = os.path.join(os.path.dirname(PLAN), "install.log")
TIP_SECONDS = 10
ANSWERS = os.path.join(os.path.dirname(PLAN), "answers.json")


def short(path):
    return path.replace("/dev/", "")


def wrap(text, width):
    return textwrap.wrap(text, width, subsequent_indent="  ") or [""]


class App(get.UI):
    def __init__(self, disks, bios=False, install=False):
        self.disks = disks
        self.bios, self.real = bios, install
        self.written, self.result, self.loader = False, None, "grub"
        self.city = ""                  # из простой установки, для погоды
        self.rollback = False
        self.before = d.snapshot(disks)
        self.title = "разметка дисков"
        self.colors = {}
        self.chosen = sw.defaults()
        self.aur = "yay"
        self.mirror = "auto"            # «auto», «keep» или адрес зеркала
        self.page_no, self.cursor = 0, 0
        self.preview = None             # предложение авторазметки, пока не принято
        self.tab, self.row = 0, 0
        self.touched = False            # пользователь сам менял список программ
        self.user, self.host, self.passwords = "", "arven", {}
        self.timezone = None
        self.desktop, self.wm = "Arven Desktop", None
        self.kind, self.pick = 0, 0
        self.mood = holiday.FULL        # новогоднее оформление, ctrl+e переключает

    # ─────────────────────────── общее ───────────────────────────
    def keys(self, *args, **kwargs):
        pressed = super().keys(*args, **kwargs)
        for _ in range(pressed.count(holiday.KEY)):
            self.mood = holiday.next_mode(self.mood)
        return [key for key in pressed if key != holiday.KEY]

    def frame(self, *args, **kwargs):
        g, wx, wy, ww, wh = super().frame(*args, **kwargs)
        if pr.holidays():
            holiday.decorate(g, wx, wy, ww, wh, time.monotonic(), self.mood)
        return g, wx, wy, ww, wh

    def screen(self, page, hint, width=100, height=30):
        """окно как у get.py, только больше. возвращает холст и поле внутри окна."""
        g, wx, wy, ww, wh = self.frame(page, width, height, "установка" if self.real else NOTE)
        if pr.holidays() and len(hint) + 16 < g.w:
            hint += "  ·  ctrl+e ёлка"
        g.put(max(0, (g.w - len(hint)) // 2), g.h-1, hint[:g.w-1], get.DIM)    # подсказки внизу
        return g, wx+3, wy+2, ww-6, wh-5

    def events(self, draw):
        """рисует и отдаёт нажатия по одному."""
        while True:
            if tuple(get.shutil.get_terminal_size()) != self.size:
                self.size, self.last, self.source = tuple(get.shutil.get_terminal_size()), None, None
                sys.stdout.write("\033[0m\033[2J")
            if self.size[0] < 80 or self.size[1] < 24:
                g = get.Grid(*self.size)
                g.put(0, 0, "окно мало, нужно 80x24", get.WHITE)
            else:
                g = draw()
            self.flush(g)
            yield from self.keys()

    def say(self, page, text):
        self.menu(page, text, ["понятно"], esc=True)

    # ─────────────────────────── диски ───────────────────────────
    def color(self, part, disks):
        """свой цвет у каждого раздела; он не меняется, когда добавляют соседние."""
        alive = [p["path"] for disk in disks for p in disk["parts"]]
        self.colors = {path: c for path, c in self.colors.items() if path in alive}
        for path in alive:
            if path not in self.colors:
                used = list(self.colors.values())
                self.colors[path] = min(PART_COLORS, key=lambda c: (used.count(c), PART_COLORS.index(c)))
        return self.colors[part["path"]]

    def shown_disks(self):
        return self.preview or self.disks

    def segments(self, disk):
        items = [(p["start"], p["size"], p) for p in disk["parts"]]
        items += [(start, size, None) for start, size in d.free_regions(disk)]
        return sorted(items, key=lambda item: item[0])

    def rows(self, disk):
        """строки под полосой диска: (вид, данные, можно ли выбрать)."""
        if disk["busy"]:
            return [("part", p, False) for p in disk["parts"]]
        if d.editable(disk, self.bios):
            return [("init", None, True)]
        return [("part", p, True) if p else ("free", (start, size), True)
                for start, size, p in self.segments(disk)]

    def pages(self, height):
        """раскладывает диски по страницам. возвращает (страницы, высота полосы)."""
        disks = self.shown_disks()
        order = sorted(range(len(disks)), key=lambda i: disks[i]["busy"])     # флешка установщика в конце
        bar = 1
        for tall in (3, 2):                     # пока всё помещается, полосы повыше
            if sum(len(self.rows(disks[i])) + tall + 2 for i in order) <= height:
                bar = tall
                break
        pages, used = [[]], 0
        for i in order:
            need = len(self.rows(disks[i])) + bar + 2
            if pages[-1] and used + need > height + 1:
                pages.append([])
                used = 0
            pages[-1].append(i)
            used += need
        return pages, bar

    def lines(self, numbers, bar):
        disks, out = self.shown_disks(), []
        for i in numbers:
            disk = disks[i]
            out.append(("disk", i, None, not disk["busy"] and not self.preview))
            out += [("bar", i, row, False) for row in range(bar)]
            out += [(kind, i, data, can and not self.preview) for kind, data, can in self.rows(disk)]
            out.append(("gap", i, None, False))
        return out[:-1]

    def layout(self):
        big = self.size[1] >= 29 and self.size[0] >= 76
        height = min(30, self.size[1] - 11 if big else self.size[1] - 1) - 5
        room = height - 2                       # две строки снизу занимают кнопки
        pages, bar = self.pages(room)
        self.page_no = max(0, min(self.page_no, len(pages) - 1))
        lines = self.lines(pages[self.page_no], bar)
        picks = [(kind, i, data) for kind, i, data, can in lines if can]
        buttons = [("accept", "принять"), ("reject", "отменить")] if self.preview else \
                  [("auto", "авторазметка"), ("next", "дальше →")]
        picks += [(kind, None, None) for kind, _ in buttons]
        self.cursor = max(0, min(self.cursor, len(picks) - 1))
        return pages, bar, lines, picks, buttons

    def bar(self, g, x, y, width, disk, rows_index):
        items = self.segments(disk) if disk["parts"] or not d.editable(disk, self.bios) else []
        items = items[:width]
        if not items:
            g.put(x, y, "░" * width, get.LINE)
            return
        total = sum(size for _, size, _ in items)
        widths = [max(1, round(size / total * width)) for _, size, _ in items]
        while sum(widths) != width:
            big = max(range(len(widths)), key=widths.__getitem__)
            widths[big] += 1 if sum(widths) < width else -1
        for (_, _, part), wide in zip(items, widths):
            if part:
                # штриховкой — то, что только предлагается добавить
                char = "▓" if part["new"] and self.preview else "█"
                g.put(x, y, char * wide, self.color(part, self.shown_disks()))
            else:
                g.put(x, y, "░" * wide, get.LINE)
            x += wide

    def draw_disks(self):
        disks = self.shown_disks()
        hint = "↑↓ выбор · Enter действия · " + ("Esc отменить предложение" if self.preview else "Esc назад")
        big = self.size[1] >= 29 and self.size[0] >= 76
        pages, bar, lines, picks, buttons = self.layout()
        if len(pages) > 1:
            hint = "←→ другие диски · " + hint
        g, x, y, width, height = self.screen("disks-preview" if self.preview else "disks", hint)
        side = 26 if width < 80 else 30
        left = width - side - 3
        room = height - 2
        current = picks[self.cursor]
        at = next((n for n, line in enumerate(lines) if line[3] and (line[0], line[1], line[2]) == current), None)
        top = 0
        if at is not None and len(lines) > room:
            top = max(0, min(at - room // 2, len(lines) - room))
        for row, (kind, i, data, can) in enumerate(lines[top:top+room], y):
            disk = disks[i]
            cur = can and (kind, i, data) == current
            mark, bg = (" ▸ ", get.FIELD) if cur else ("   ", None)
            fg = get.WHITE if cur else get.TEXT
            if cur:
                g.put(x, row, " " * left, fg, get.FIELD)
            if kind == "disk":
                note = "занят системой" if disk["busy"] else \
                       "изменён" if d.changed(disk, self.before[i]) else ""
                title = "%s  %s  %s" % (short(disk["path"]), d.human(disk["size"]), disk["model"])
                g.put(x, row, mark + title[:left-3-len(note)-1], get.DIM if disk["busy"] else get.HEAD, bg)
                g.put(x+left-len(note), row, note, get.DIM, bg)
            elif kind == "bar":
                self.bar(g, x+3, row, left-3, disk, data)
            elif kind == "part":
                state = "+ новый" if data["new"] else "формат" if data["format"] else "остаётся"
                slot = {"efi": "EFI", "bios": "BIOS", None: ""}.get(data["mount"], data["mount"])
                loud = data["new"] or data["format"]
                g.put(x, row, mark, fg, bg)
                g.put(x+3, row, "■", self.color(data, disks), bg)
                g.put(x+5, row, "%-9s %8s" % (short(data["path"])[:9], d.human(data["size"])), fg, bg)
                g.put(x+25, row, (data["format"] or data["fs"] or "—")[:7], get.DIM, bg)
                g.put(x+33, row, state, get.WHITE if loud else get.DIM, bg)
                if slot and left >= 48:
                    g.put(x+left-7, row, ("→ " + slot)[:7], get.WHITE, bg)
            elif kind == "free":
                g.put(x, row, mark + "░ свободно " + d.human(data[1]), fg if cur else get.DIM, bg)
            elif kind == "init":
                g.put(x, row, mark + ("нет таблицы разделов: создать" if self.bios else "нет таблицы GPT: создать"), fg if cur else get.DIM, bg)
        # кнопки прижаты к низу окна
        bx = x
        for kind, label in buttons:
            cur = current[0] == kind
            text = (" ▸ " if cur else "   ") + label + " "
            g.put(bx, y+height-1, text, get.WHITE if cur else get.TEXT, get.FIELD if cur else None)
            bx += len(text) + 2
        status = "это только предложение" if self.preview else \
                 "страница %d из %d" % (self.page_no + 1, len(pages)) if len(pages) > 1 else ""
        g.put(x, y+height-2, status, get.WHITE if self.preview else get.DIM)
        self.draw_slots(g, x + left + 1, y, side + 2, height, disks)
        return g

    def draw_slots(self, g, x, y, w, height, disks):
        for row in range(y, y + height):
            g.put(x, row, "│", get.LINE)
        x += 2
        g.put(x, y, "разделы системы", get.HEAD)
        step = 3 if height >= 17 else 2
        row = y + 2
        slots = SLOTS
        if self.bios:
            target = d.root_disk(disks)
            gpt = bool(target) and target["table"] == "gpt"
            slots = (SLOTS[0], ("bios", "BIOS boot (для GPT)", gpt)) + SLOTS[2:]
        for mount, label, required in slots:
            part = next((p for disk in disks for p in disk["parts"] if p["mount"] == mount), None)
            g.put(x, row, label, get.TEXT)
            if part:
                g.put(x, row+1, "■", self.color(part, disks))
                g.put(x+2, row+1, "%s  %s" % (short(part["path"])[:11], d.human(part["size"])), get.WHITE)
            else:
                g.put(x, row+1, "не назначен" if required else "не обязателен", get.DIM)
            row += step
        found = d.problems(disks, "grub", self.bios)
        text = [line for problem in found for line in textwrap.wrap(problem, w - 2)] or ["✓ можно продолжать"]
        for n, line in enumerate(text[:max(0, y + height - row)]):
            g.put(x, row + n, line, get.DIM if found else get.WHITE)

    def part_menu(self, disk, part):
        if part.get("extended"):
            self.say("extended", "это расширенный раздел MBR: внутри него лежат другие. его самого менять нельзя.")
            return
        entries = [("назначить: корень /", "mount", "/")]
        if not self.bios:
            entries.append(("назначить: EFI", "mount", "efi"))
        elif disk["table"] == "gpt" and (part["new"] or part.get("bios")):
            entries.append(("назначить: BIOS boot", "mount", "bios"))
        entries += [("назначить: /home", "mount", "/home"), ("назначить: swap", "mount", "swap"),
                    ("не использовать", "mount", None)]
        if part["new"]:
            entries.append(("изменить размер", "resize", None))
        entries += [("форматировать в " + fs, "format", fs) for fs in d.FORMATS]
        if not part["new"]:
            entries.append(("не форматировать", "format", None))
        if not d.logical(disk, part):          # удаление логического раздела сдвигает номера остальных
            entries.append(("удалить раздел", "delete", None))
        text = "%s · %s" % (part["path"], d.human(part["size"]))
        if not part["new"]:
            text += " · размер раздела с данными не меняется"
        index = self.menu("part", text, [e[0] for e in entries], esc=True)
        if index is None:
            return
        _, action, value = entries[index]
        if action == "delete":
            d.delete(disk, part)
        elif action == "mount":
            d.assign(self.disks, part, value)
        elif action == "resize":
            size = self.ask_size(d.max_size(disk, part))
            if size:
                d.resize(disk, part, size)
        else:
            d.set_format(part, value)

    def ask_size(self, limit):
        text = "размер, можно до %s. например 512M или 20G, пусто — всё." % d.human(limit)
        while True:
            value = self.ask("size", text)
            if value is None:
                return None
            try:
                return d.parse_size(value, limit)
            except d.PlanError as problem:
                text = "%s. ещё раз." % problem

    def disk_menu(self, number):
        disk = self.disks[number]
        tables = [("gpt", "GPT"), ("dos", "MBR")] if self.bios else [("gpt", "GPT")]
        if self.bios:
            tables.reverse()
        items = ["новая таблица %s (стереть весь диск)" % name for _, name in tables]
        index = self.menu("disk", "%s · %s · %s" % (disk["path"], d.human(disk["size"]), disk["model"]),
                          items + ["отменить изменения на этом диске"], esc=True)
        if index is None:
            return
        if index == len(tables):
            self.disks[number] = d.snapshot(self.before[number])
            return
        kind, name = tables[index]
        yes = self.menu("wipe", "всё на %s пропадёт (пока только в плане). продолжить?" % disk["path"],
                        ["нет", "да, новая таблица " + name], esc=True)
        if yes == 1:
            d.new_table(disk, kind)

    def act(self, kind, number, data):
        """Enter на экране дисков. True — пора идти дальше."""
        if kind in ("disk", "init"):
            self.disk_menu(number)
        elif kind == "part":
            self.part_menu(self.disks[number], data)
        elif kind == "free":
            size = self.ask_size(data[1])
            if size:
                self.part_menu(self.disks[number], d.create(self.disks[number], data[0], size))
        elif kind == "auto":
            try:
                self.preview, self.cursor = d.suggest(self.disks, self.bios), 0
            except d.PlanError as problem:
                self.say("auto", str(problem))
        elif kind == "accept":
            self.disks, self.preview, self.cursor = self.preview, None, 99
        elif kind == "reject":
            self.preview, self.cursor = None, 99
        elif kind == "next":
            found = d.problems(self.disks, "grub", self.bios)
            if not found:
                return True
            self.say("problems", "ещё не всё: " + ". ".join(found) + ".")
        return False

    def disks_screen(self):
        self.title = "разметка дисков"
        for key in self.events(self.draw_disks):
            pages, _, _, picks, _ = self.layout()
            if key in ("up", "down"):
                self.cursor = (self.cursor + (1 if key == "down" else -1)) % len(picks)
            elif key in ("left", "right") and len(pages) > 1:
                self.page_no = (self.page_no + (1 if key == "right" else -1)) % len(pages)
                self.cursor = 0
            elif key == "esc":
                if self.preview:
                    self.preview, self.cursor = None, 0
                else:
                    return "back"
            elif key == "enter" and self.act(*picks[self.cursor]):
                return "next"

    # ────────────────────────── программы ──────────────────────────
    def shown(self):
        return [s for s in sw.SOFTWARE if s.cat == sw.CATEGORIES[self.tab]]

    def two_panes(self, g, x, y, width, height, tabs, tab, items, row, text_of, fg_of, details):
        """вкладки сверху, список слева, подробности справа."""
        cx = x
        for i, name in enumerate(tabs):
            g.put(cx, y, " %s " % name, get.WHITE if i == tab else get.DIM, get.FIELD if i == tab else None)
            cx += len(name) + (3 if width >= 80 else 2)
        g.put(x, y+1, "─" * width, get.LINE)
        left, room = 28, height - 2
        top = max(0, row - room + 1)
        for line, i in enumerate(range(top, min(len(items), top + room)), y+2):
            cur = i == row
            text = (" ▸ " if cur else "   ") + text_of(items[i])
            g.put(x, line, text[:left].ljust(left), get.WHITE if cur else fg_of(items[i]),
                  get.FIELD if cur else None)
        for line in range(y+2, y+height):
            g.put(x+left+1, line, "│", get.LINE)
        dx, dw = x + left + 3, width - left - 3
        lines = []
        for text, fg in details:
            lines += [(piece, fg) for piece in textwrap.wrap(text, dw)] or [("", fg)]
        for line, (text, fg) in enumerate(lines[:height - 3], y+2):
            g.put(dx, line, text, fg)

    def draw_software(self):
        g, x, y, width, height = self.screen(
            "software", "←→ вкладки · ↑↓ выбор · пробел отметить · Enter дальше · Esc назад")
        items = self.shown()
        soft = items[self.row]
        source = {"pacman": "репозитории Arch", "aur": "AUR", "flatpak": "Flatpak", "github": "GitHub"}[soft.source]
        names = "релиз Happ" if soft.source == "github" else " ".join(soft.packages)
        self.two_panes(
            g, x, y, width, height, sw.CATEGORIES, self.tab, items, self.row,
            lambda s: "[%s] %s" % ("✓" if s.name in self.chosen else " ", s.name),
            lambda s: get.DIM if s.builtin else get.WHITE if s.name in self.chosen else get.TEXT,
            [(soft.name, get.WHITE), ("откуда: " + source, get.DIM), ("", get.DIM), (soft.about, get.HEAD),
             ("", get.DIM), (soft.details, get.TEXT), ("", get.DIM), ("пакеты: " + names, get.DIM)])
        g.put(x+width-13, y+height-1, ("выбрано: %d" % len(self.chosen)).rjust(13), get.DIM)
        return g

    def software_screen(self):
        self.title = "программы"
        for key in self.events(self.draw_software):
            items = self.shown()
            if key in ("left", "right"):
                self.tab = (self.tab + (1 if key == "right" else -1)) % len(sw.CATEGORIES)
                self.row = 0
            elif key in ("up", "down"):
                self.row = (self.row + (1 if key == "down" else -1)) % len(items)
            elif key == " " and not items[self.row].builtin:
                self.chosen ^= {items[self.row].name}
                self.touched = True
            elif key == "enter":
                return "next"
            elif key == "esc":
                return "back"

    # ─────────────────────── пользователи ──────────────────────────
    def new_password(self, page, whose, text=None, repeat=None):
        note = ""
        while True:
            first = self.ask(page, note + (text or "придумайте пароль %s:" % whose), True)
            if first is None:
                return None
            problem = accounts.check_password(first)
            if not problem:
                again = self.ask(page + "2", repeat or "повторите пароль %s:" % whose, True)
                if again is None:
                    return None
                if again == first:
                    return first
                problem = "пароли не совпали"
            note = problem + ". "

    def new_name(self, page, text, check):
        note = ""
        while True:
            name = self.ask(page, note + text)
            if name is None:
                return None
            problem = check(name)
            if not problem:
                return name
            note = problem + ". "

    def users_screen(self):
        self.title = "пользователи"
        sel = 0
        while True:
            state = lambda key: "задан" if key in self.passwords else "не задан"
            index = self.menu("users", "кто будет пользоваться системой?", [
                "пароль root:         " + state("root"),
                "имя пользователя:    " + (self.user or "не задано"),
                "пароль пользователя: " + state("user"),
                "имя компьютера:      " + self.host,
                "дальше →"], sel=sel, esc=True)
            if index is None:
                if self.menu("quit", "выйти из установщика?", ["остаться", "выйти"], esc=True) == 1:
                    return "quit"
                continue
            sel = index
            if index in (0, 2):
                key = "root" if index == 0 else "user"
                password = self.new_password(key, "root" if index == 0 else "пользователя")
                if password:
                    self.passwords[key], sel = password, index + 1
            elif index == 1:
                name = self.new_name("user-name", "имя пользователя:", accounts.check_user)
                if name:
                    self.user, sel = name, 2
            elif index == 3:
                self.host = self.new_name("host", "имя компьютера:", accounts.check_host) or self.host
            elif self.user and {"root", "user"} <= set(self.passwords):
                return "next"
            else:
                self.say("users-left", "задайте пароль root, имя пользователя и его пароль.")

    # ─────────────────────── часовой пояс ──────────────────────────
    def timezone_screen(self):
        self.title = "часовой пояс"
        zones = accounts.timezones()
        query, sel = "", zones.index(self.timezone) if self.timezone in zones else 0
        while True:
            found = accounts.search(zones, query)
            sel = max(0, min(sel, len(found) - 1))
            self.draw("timezone", "наберите город латиницей, например vladivostok или moscow",
                      found or ["ничего не найдено"], sel, field=query)
            for key in self.keys():
                if key in ("up", "down") and found:
                    sel = (sel + (1 if key == "down" else -1)) % len(found)
                elif key == "enter" and found:
                    self.timezone = found[sel]
                    return "next"
                elif key == "esc":
                    return "back"
                elif key == "back":
                    query, sel = query[:-1], 0
                elif len(key) == 1 and key.isprintable() and len(query) < 30:
                    query, sel = query + key, 0

    # ───────────────────── простая установка ───────────────────────
    def who_screen(self):
        self.title = "кто ты"
        if self.user and {"root", "user"} <= set(self.passwords):
            index = self.menu("who-kept", "никнейм %s, пароль задан." % self.user,
                              ["оставить", "придумать заново"], esc=True)
            if index is None:
                return "back"
            if index == 0:
                return "next"
        while True:
            name = self.new_name("who", "придумай себе никнейм и пароль — обязательно запомни их. "
                                        "сначала никнейм, строчными латинскими:", accounts.check_user)
            if name is None:
                return "back"
            password = self.new_password("who-password", "", "теперь пароль. запомни его: он же для администратора (root).",
                                         "повтори пароль:")
            if password:
                self.user, self.passwords = name, {"root": password, "user": password}
                return "next"

    def city_screen(self):
        note = ""
        while True:
            self.title = "где ты живёшь"
            query = self.ask("city", note + "напиши свой город латиницей, например kazan:")
            if query is None:
                return "back"
            query, note = query.strip(), ""
            if not query:
                continue
            found = self.wait("city-find", "ищу " + query, places.find, query)
            # без интернета или для редкого названия ищем прямо в именах поясов
            options = [("%s · %s" % pair, pair[1]) for pair in found] or \
                      [(zone, zone) for zone in accounts.search(accounts.timezones(), query)[:6]]
            if not options:
                note = "«%s» не нашёлся, попробуй ближайший большой город. " % query
            items = [text for text, _ in options] + ["ввести другой город", "выбрать пояс из списка"]
            index = self.menu("city-pick", note or "который из них?", items, esc=True)
            if index is None or index == len(options):
                continue
            if index == len(options) + 1:
                if self.timezone_screen() == "next":
                    self.city = ""
                    return "next"
                continue
            self.timezone, self.city = options[index][1], query
            return "next"

    def place_screen(self):
        while True:
            self.title = "куда поставить"
            options = d.choices(self.before, self.bios)
            items = []
            for kind, disk, _ in options:
                name, total = short(disk["path"]), d.human(disk["size"])
                if kind == "free":
                    size = sum(p["size"] for p in disk["parts"] if p["new"])
                    items.append("в свободное место на %s: %s, ничего не удаляется" % (name, d.human(size)))
                elif kind == "empty":
                    items.append("пустой диск %s целиком (%s)" % (name, total))
                else:
                    items.append("весь диск %s (%s): всё на нём сотрётся" % (name, total))
            text = "куда поставить Arven?"
            if all(kind == "wipe" for kind, _, _ in options):
                text += " свободного места нет: можно стереть диск целиком или освободить место в другой системе."
            index = self.menu("place", text, items + ["разметить самому"], esc=True)
            if index is None:
                return "back"
            self.preview, self.cursor, self.page_no = None, 0, 0
            if index < len(options):
                self.disks = options[index][2]
                return "next"
            self.disks, self.title = d.snapshot(self.before), "разметка дисков"
            if self.disks_screen() == "next":
                return "next"

    def summary(self):
        """строки итогов простой установки."""
        root = d.root_disk(self.disks)
        lines = [("поставлю Arven на %s:" % short(root["path"]), get.WHITE)]
        names = {"efi": "EFI", "/": "система", "/home": "/home", "swap": "swap"}
        for mount, name in names.items():
            for disk in self.disks:
                for part in disk["parts"]:
                    if part["mount"] != mount:
                        continue
                    note = part["format"] or "уже есть, не форматируется"
                    if mount == "/" and self.rollback:
                        note += ", с откатом"
                    lines.append(("  %-8s %8s  %s" % (name, d.human(part["size"]), note), get.TEXT))
        warnings = d.warnings(self.disks, self.before, self.loader)
        lines += [("! " + text, get.WHITE) for text in warnings] or \
                 [("то, что уже есть на дисках, не трогаю.", get.DIM)]
        count = len([s for s in sw.SOFTWARE if s.name in self.chosen and not s.builtin])
        lines += [("! " + text, get.WHITE) for text in
                  inst.resource_warnings(self.disks, self.desktop, count, inst.memory_size())]
        if self.bios:
            lines.append(("! в настройках BIOS поставьте загрузку с %s" % root["path"], get.WHITE))
        chosen = [s.name for s in sw.SOFTWARE if s.name in self.chosen and not s.builtin]
        lines += [("", get.TEXT),
                  ("никнейм: %s · пояс: %s" % (self.user, self.timezone), get.WHITE),
                  ("desktop: %s" % self.desktop + (" на " + self.wm if self.wm else ""), get.WHITE),
                  ("загрузчик: %s · помощник AUR: %s" % (self.loader, self.aur), get.WHITE),
                  ("зеркала: " + self.mirror_name(), get.WHITE),
                  ("программы: " + (", ".join(chosen) or "только встроенные"), get.TEXT)]
        branch = inst.branch(HERE)
        if branch == "main":
            lines.append(("! установщик из ветки main: непроверенные правки", get.WHITE))
        return lines

    def summary_screen(self):
        buttons = ["установить" if self.real else "репетиция", "сменить desktop", "поменять что-нибудь"]
        state = {"top": 0, "max": 0, "button": 0}

        def prepare():
            self.title = "итог"
            self.loader = d.pick_loader(self.disks, self.bios)
            self.rollback = self.btrfs_root()
            self.save_answers()
            return self.summary()

        lines = prepare()

        def draw():
            g, x, y, width, height = self.screen("summary", "←→ кнопки · ↑↓ прокрутка · Enter выбрать · Esc назад")
            wrapped = [(piece, fg) for text, fg in lines for piece in wrap(text, width)]
            room = height - 2
            state["max"] = max(0, len(wrapped) - room)
            state["top"] = min(state["top"], state["max"])
            for row, (text, fg) in enumerate(wrapped[state["top"]:state["top"] + room], y):
                g.put(x, row, text, fg)
            bx = x
            for number, label in enumerate(buttons):
                cur = number == state["button"]
                text = (" ▸ " if cur else "   ") + label + " "
                g.put(bx, y+height-1, text, get.WHITE if cur else get.TEXT, get.FIELD if cur else None)
                bx += len(text) + 2
            return g

        for key in self.events(draw):
            if key in ("up", "down"):
                state["top"] = max(0, min(state["max"], state["top"] + (1 if key == "down" else -1)))
            elif key in ("left", "right"):
                state["button"] = (state["button"] + (1 if key == "right" else -1)) % len(buttons)
            elif key == "esc":
                return "back"
            elif key == "enter":
                if state["button"] == 0:
                    return "next"
                if state["button"] == 2:
                    return "advanced"
                self.title = "внешний вид системы"
                self.desktop_screen()
                lines, state["top"] = prepare(), 0

    # ─────────────────────── рабочий стол ──────────────────────────
    def draw_desktop(self):
        g, x, y, width, height = self.screen("desktop", "←→ вкладки · ↑↓ выбор · пробел отметить · Enter дальше · Esc назад")
        items = desktops.of_kind(desktops.KINDS[self.kind][0])
        item = items[self.pick]
        details = [(item.name, get.WHITE), (item.about, get.HEAD), ("", get.DIM), (item.details, get.TEXT),
                   ("", get.DIM), ("страница проекта: " + item.url, get.DIM)]
        if item.wms:
            details.append(("работает с: " + ", ".join(item.wms), get.DIM))
        self.two_panes(
            g, x, y, width, height, [name for _, name in desktops.KINDS], self.kind, items, self.pick,
            lambda i: "(%s) %s" % ("•" if i.name == self.desktop else " ", i.name),
            lambda i: get.WHITE if i.name == self.desktop else get.TEXT, details)
        return g

    def desktop_screen(self):
        self.title = "внешний вид системы"
        for key in self.events(self.draw_desktop):
            items = desktops.of_kind(desktops.KINDS[self.kind][0])
            if key in ("left", "right"):
                self.kind = (self.kind + (1 if key == "right" else -1)) % len(desktops.KINDS)
                self.pick = 0
            elif key in ("up", "down"):
                self.pick = (self.pick + (1 if key == "down" else -1)) % len(items)
            elif key == "esc":
                return "back"
            elif key in ("enter", " "):
                item, wm = items[self.pick], None
                if len(item.wms) == 1:
                    wm = item.wms[0]
                elif item.wms:
                    index = self.menu("wm", "на каком оконном менеджере запускать %s?" % item.name,
                                      list(item.wms), esc=True)
                    if index is None:
                        self.last = self.source = None
                        continue
                    wm = item.wms[index]
                self.desktop, self.wm = item.name, wm
                if not self.touched:        # у больших окружений свои программы для файлов и картинок
                    own = item.kind == "de" and item.name != "Arven Desktop"
                    self.chosen = {s.name for s in sw.SOFTWARE if s.builtin} if own else sw.defaults()
                if key == "enter":
                    return "next"

    # ──────────────────────── помощник AUR ─────────────────────────
    def aur_screen(self):
        self.title = "помощник AUR"
        names = [name for name, _, _ in sw.AUR_HELPERS]
        index = self.menu("aur", "AUR — пользовательский репозиторий Arch. какой помощник поставить? "
                                 "если не знаете, что выбрать, берите yay.",
                          ["%-5s %s" % (name, about) for name, _, about in sw.AUR_HELPERS],
                          sel=names.index(self.aur), esc=True)
        if index is None:
            return "back"
        self.aur = names[index]
        return "next"

    # ─────────────────────────── зеркала ───────────────────────────
    def mirror_name(self):
        if self.mirror == "auto":
            return "подберу быстрое рядом с %s" % self.timezone
        return "как в mirrorlist" if self.mirror == "keep" else mirrors.name(self.mirror)

    def mirror_screen(self):
        self.title = "зеркала"
        found = self.wait("mirrors-load", "получаю список зеркал", mirrors.load)
        found = mirrors.nearest(found, self.timezone, mirrors.read_zones())
        state = {"query": "", "row": 0}

        def options():
            query = state["query"]
            items = [] if query else [("auto", "авто: ближние по поясу, самое быстрое первым"),
                                      ("keep", "оставить /etc/pacman.d/mirrorlist как есть")]
            url = mirrors.custom(query) if query.startswith("http") else None
            if url:
                items.append((url, "взять адрес " + query))
            return items + [(address, "%-3s %s" % (country or "··", mirrors.name(address)))
                            for country, address, _ in mirrors.search(found, query)]

        def draw():
            g, x, y, width, height = self.screen("mirrors", "печатайте: страна (ru, jp) или адрес · "
                                                            "↑↓ выбор · Enter взять · Esc назад")
            items = options()
            state["row"] = min(state["row"], max(0, len(items) - 1))
            g.put(x, y, ("поиск: " + state["query"] + "_")[-width:], get.WHITE)
            room = height - 2
            top = max(0, state["row"] - room + 1)
            for line, (value, label) in enumerate(items[top:top + room], y + 2):
                cur = items.index((value, label)) == state["row"]
                text = ("(•) " if value == self.mirror else "( ) ") + label
                g.put(x, line, text[:width].ljust(width), get.WHITE if cur else get.TEXT, get.FIELD if cur else None)
            if not items:
                g.put(x, y + 2, "ничего не нашлось. можно вписать адрес целиком: https://…", get.DIM)
            return g

        for key in self.events(draw):
            items = options()
            if key in ("up", "down") and items:
                state["row"] = (state["row"] + (1 if key == "down" else -1)) % len(items)
            elif key == "enter" and items:
                self.mirror = items[state["row"]][0]
                return "next"
            elif key == "esc":
                if not state["query"]:
                    return "back"
                state["query"], state["row"] = "", 0
            elif key == "back":
                state["query"], state["row"] = state["query"][:-1], 0
            elif len(key) == 1 and key.isprintable() and len(state["query"]) < 60:
                state["query"], state["row"] = state["query"] + key, 0

    # ─────────────────────────── проверка ──────────────────────────
    def report(self, loader):
        lines = [("! " + text, get.WHITE) for text in d.warnings(self.disks, self.before, loader)]
        count = len([s for s in sw.SOFTWARE if s.name in self.chosen and not s.builtin])
        lines += [("! " + text, get.WHITE) for text in
                  inst.resource_warnings(self.disks, self.desktop, count, inst.memory_size())]
        if self.bios:
            lines.append(("! в настройках BIOS поставьте загрузку с %s" % d.root_disk(self.disks)["path"], get.WHITE))
        look = self.desktop + (" на " + self.wm if self.wm else "")
        repo, aur = desktops.packages(self.desktop, self.wm)
        lines += [("пользователь: %s · компьютер: %s · пояс: %s" % (self.user, self.host, self.timezone), get.WHITE),
                  ("внешний вид: %s · вход: %s" % (look, desktops.find(self.desktop).login), get.WHITE),
                  ("загрузчик: %s · помощник AUR: %s" % (loader, self.aur), get.WHITE),
                  ("зеркала: " + self.mirror_name(), get.WHITE),
                  ("откат обновлений: %s" % ("да, подтома btrfs" if self.rollback else "нет"), get.WHITE),
                  ("", get.TEXT),
                  ("стол, из репозиториев: " + " ".join(repo), get.TEXT)]
        if aur:
            lines.append(("стол, из AUR: " + " ".join(aur), get.TEXT))
        if self.desktop == "Arven Desktop":
            lines.append(("и всё из packages.txt", get.TEXT))
        for source, packages in sw.by_source(self.chosen).items():
            lines.append(("%s: %s" % (source, " ".join(packages)), get.TEXT))
        lines += [("", get.TEXT), ("команды для дисков:", get.DIM)]
        for cmd in d.commands(self.disks, self.before, loader, self.rollback):
            prefix = "echo '%s' | " % cmd.input.strip() if cmd.input else ""
            lines.append((prefix + shlex.join(cmd), get.TEXT))
        return lines

    def review_screen(self):
        self.title = "проверка плана"
        if self.bios:
            loader = "grub"                 # единственный, кто умеет BIOS
        else:
            index = self.menu("loader", "какой загрузчик поставить?",
                              ["systemd-boot — простой и быстрый", "GRUB — удобен рядом с Windows"],
                              sel=("systemd-boot", "grub").index(d.pick_loader(self.disks, self.bios)), esc=True)
            if index is None:
                return "back"
            loader = ("systemd-boot", "grub")[index]
        self.loader = loader
        self.rollback = self.btrfs_root()       # btrfs выбран — откат включаем без вопросов
        self.save_answers()
        lines = self.report(loader)
        branch = inst.branch(HERE)
        if branch in ("stable", "main"):
            lines.insert(0, ("версия Arven: " + branch, get.WHITE))
        os.makedirs(os.path.dirname(PLAN), exist_ok=True)
        with open(PLAN, "w", encoding="utf-8") as file:
            # пароли в план не попадают
            json.dump({"user": self.user, "host": self.host, "timezone": self.timezone,
                       "desktop": self.desktop, "wm": self.wm, "loader": loader, "aur": self.aur, "software": sorted(self.chosen),
                       "disks": self.disks, "rollback": self.rollback, "city": self.city, "mirror": self.mirror}, file, ensure_ascii=False, indent=2)
        state = {"top": 0, "max": 0}

        def draw():
            action = "установить" if self.real else "репетиция установки"
            g, x, y, width, height = self.screen("review", "↑↓ прокрутка · Enter %s · Esc назад" % action)
            wrapped = [(piece, fg) for text, fg in lines for piece in wrap(text, width)]
            state["max"] = max(0, len(wrapped) - height)
            for row, (text, fg) in enumerate(wrapped[state["top"]:state["top"] + height], y):
                g.put(x, row, text, fg)
            return g

        for key in self.events(draw):
            if key in ("up", "down"):
                state["top"] = max(0, min(state["max"], state["top"] + (1 if key == "down" else -1)))
            elif key == "esc":
                return "back"
            elif key == "enter":
                return "next"

    def btrfs_root(self):
        return any(p["mount"] == "/" and p["format"] == "btrfs" for disk in self.disks for p in disk["parts"])

    def save_answers(self):
        cache.save(ANSWERS, {"user": self.user, "host": self.host, "timezone": self.timezone,
                             "passwords": self.passwords, "desktop": self.desktop, "wm": self.wm,
                             "aur": self.aur, "software": self.chosen, "city": self.city,
                             "mirror": self.mirror})

    # ────────────────────────── установка ──────────────────────────
    def confirm(self):
        lost = d.warnings(self.disks, self.before)
        text = "сейчас диски будут изменены, отменить это нельзя. "
        if lost:
            text += "будут стёрты: %s. " % ", ".join(line.split()[0] for line in lost)
        answer = self.ask("confirm", text + "напишите yes, чтобы начать:")
        return answer is not None and answer.strip().lower() == "yes"

    def install_screen(self):
        self.title = "установка"
        if self.real and not self.confirm():
            return "back"
        plan = inst.Plan(self.user, self.host, self.timezone, dict(self.passwords), self.desktop, self.wm,
                         self.loader, self.aur, set(self.chosen), self.disks, self.before, self.bios, HERE,
                         self.rollback, self.city, self.mirror)
        delay = float(os.environ.get("ARVEN_DELAY", "1.2"))
        job = inst.Install(plan, inst.Runner(self.real, LOG, delay=delay))
        state = inst.new_state(job)
        self.written = self.real
        view = {"playing": False, "game": None, "tick": 0.0, "grown": None, "ask": False, "start": time.monotonic(), "end": None,
                "log": False, "top": None, "last": 0, "room": 1}
        tips = pr.tips(self.desktop, self.wm)

        def interrupt(*_):
            view["ask"] = True

        previous = signal.signal(signal.SIGINT, interrupt)
        worker = threading.Thread(target=job.execute, args=(state,), daemon=True)
        worker.start()
        try:
            for key in self.events(lambda: self.draw_install(job, state, view, tips)):
                if view["ask"]:
                    if key in ("y", "н"):
                        job.r.cancel()
                    view["ask"] = False
                elif view["log"]:
                    if key in ("esc", "q", "й", "l", "д", "L", "Д"):
                        view["log"] = False
                    elif key in ("up", "down"):
                        top = view["last"] if view["top"] is None else view["top"]
                        top = max(0, top + (1 if key == "down" else -1))
                        view["top"] = None if top >= view["last"] else top
                    elif key in ("s", "ы", "S", "Ы"):
                        job.r.skip()
                elif key in ("l", "д", "L", "Д") and not view["playing"]:
                    view["log"], view["top"] = True, None
                elif state["finished"]:
                    if key == "enter":
                        break
                elif key in ("s", "ы", "S", "Ы"):
                    job.r.skip()
                elif view["playing"]:
                    if key in ("esc", "q", "й", "g", "п"):
                        view["playing"] = False       # партия сохраняется
                    else:
                        view["game"].key(key)
                elif key in ("g", "п"):
                    rows = self.size[1]
                    window = min(30, rows - 11 if rows >= 29 else rows - 1)
                    view["game"] = view["game"] or tetris.Game(max(10, min(18, window - 5)))
                    view["playing"] = True
        finally:
            signal.signal(signal.SIGINT, previous)
        self.result = state["error"]
        if self.real and state["finished"] and not state["error"]:
            cache.forget(ANSWERS)
        return "quit"

    def draw_percent(self, g, x, y, width, value):
        filled = round(value * (width - 6))
        g.put(x, y, "█" * filled, get.WHITE)
        g.put(x + filled, y, "█" * (width - 6 - filled), get.LINE)
        g.put(x + width - 5, y, "%3d%%" % int(value * 100), get.WHITE)

    def draw_mountain(self, g, x, y, width, height, value, grow):
        """горы заполняются слева направо; на 95% на главной вершине появляется белый флаг."""
        tops = pr.mountain(width, height, grow)
        base = y + height
        done = round(value * width)
        for column, top in enumerate(tops):
            for row in range(top):
                g.put(x + column, base - 1 - row, "█", get.WHITE if column < done else get.LINE)
        if value >= pr.SUMMIT and grow >= 1:
            peak = max(range(width), key=tops.__getitem__)
            roof = base - tops[peak]
            g.put(x + peak, roof - 1, "|", get.WHITE)
            g.put(x + peak, roof - 2, "|", get.WHITE)
            g.put(x + peak + 1, roof - 2, "███", get.WHITE)

    def draw_log(self, job, view):
        hint = "↑↓ листать · l или Esc — назад"
        if job.r.skippable:
            hint += " · s пропустить " + job.r.skippable
        g, x, y, width, height = self.screen("install-log", hint, self.size[0] - 4, self.size[1])
        height += 3                                 # подсказки внизу экрана, место в окне свободно
        lines = []
        for text in job.r.history.copy():
            text = "".join(c if c.isprintable() else " " for c in re.sub(r"\x1b\[[0-9;?]*[A-Za-z]", "", text))
            lines += [text[at:at + width] for at in range(0, max(1, len(text)), width)]
        height -= 1                                 # внизу строка загрузки
        view["last"] = max(0, len(lines) - height)
        top = view["last"] if view["top"] is None else min(view["top"], view["last"])
        for row, text in enumerate(lines[top:top + height], y - 1):
            g.put(x, row, text, get.WHITE if text.startswith("$ ") else get.TEXT)
        if view["ask"]:
            g.put(x, y + height - 1, "прервать установку? y — да, другая клавиша — нет"[:width], get.WHITE)
        elif self.real:
            g.put(x, y + height - 1, job.r.meter.line()[:width], get.WHITE)
        return g

    def draw_install(self, job, state, view, tips):
        if view["log"]:
            return self.draw_log(job, view)
        now = time.monotonic()
        over, error = state["finished"], state["error"]
        if over:
            view["playing"], view["end"] = False, view["end"] or now
        skip = job.r.skippable
        hint = "Enter выйти · l лог" if over else "g тетрис · l лог · ctrl+c прервать"
        if skip and not over:
            hint = "s пропустить · " + hint
        if view["playing"]:
            hint = "←→ двигать · ↑ повернуть · пробел сброс · p пауза · Esc к установке"
        g, x, y, width, height = self.screen("install-game" if view["playing"] else "install", hint)
        height += 2                                 # подсказки внизу экрана, место в окне свободно
        value = inst.progress(state)
        step = state["steps"][state["step"]]
        title = "шаг %d из %d: %s" % (state["step"] + 1, len(state["steps"]), step.title)
        if over:
            title = "установка не удалась" if error else \
                    "готово! система установлена" if self.real else "репетиция окончена, ничего не записано"
        if view["playing"]:
            self.draw_tetris(g, x, y - 1, width, view, state, value, now)
        else:
            g.put(x, y, title[:width], get.WHITE)
            if step.quick and not over or error and not view["grown"]:
                self.draw_percent(g, x, y + 7, width, value)
            else:
                view["grown"] = view["grown"] or now
                grow = get.ease((now - view["grown"]) / 1.5)      # полоса вырастает в горы
                self.draw_mountain(g, x, y + 3, width, 7, value, grow)
            spent = int((view["end"] or now) - view["start"])
            g.put(x, y + 10, "прошло %d:%02d" % divmod(spent, 60), get.DIM)
            if view["grown"]:
                g.put(x + width - 4, y + 10, "%3d%%" % int(value * 100), get.HEAD)
        # компиляция плагина занимает все ядра и память: предупреждаем заранее
        if step.title == "файлы Arven" and not over:
            warning = "сейчас интерфейс может зависнуть, это нормально"
            if not view["playing"]:
                g.put(x, y + 11, warning[:width], get.WHITE)
            elif view["game"].h + 1 < height:
                g.put(x, y + height - 1, warning[:width], get.WHITE)
        if skip and not over:
            if job.r.skipping is None:
                note = "сейчас устанавливается %s. нажмите S, чтобы пропустить" % skip
            elif now - job.r.skipping < 10:
                note = "пропускаю %s…" % skip
            else:
                note = "%s не останавливается. S ещё раз — принудительно" % skip
            if not view["playing"]:
                g.put(x, y + 11, note[:width], get.WHITE)
            elif view["game"].h + 1 < height:
                g.put(x, y + height - 1, note[:width], get.WHITE)
        if error:
            text = textwrap.wrap(error, width)[:8] + ["журнал: " + LOG]
            for row, line in enumerate(text, y + 12):
                g.put(x, row, line, get.WHITE)
        elif not view["playing"]:
            if over and job.failed:
                label = "не всё поставилось"
                tip = "%s. команды для повтора в ~/arven-retry.sh" % ", ".join(name for name, _ in job.failed)
            elif over and job.skipped:
                label = "пропущено"
                tip = "%s. поставить потом: ~/arven-retry.sh" % ", ".join(name for name, _ in job.skipped)
            else:
                label = "совет"
                tip = tips[int((now - view["start"]) // TIP_SECONDS) % len(tips)]
            g.put(x, y + 12, label, get.DIM)
            for row, line in enumerate(textwrap.wrap(tip, width)[:3], y + 13):
                g.put(x, row, line, get.HEAD)
        if view["ask"] and not over:
            g.put(x, y + height - 1, "прервать установку? y — да, другая клавиша — нет"[:width], get.WHITE)
        elif not over and not view["playing"]:
            last, shade = job.r.line, get.DIM
            if self.real:
                if height >= 18:                      # над последней строкой, ниже советов
                    g.put(x, y + height - 2, job.r.meter.line()[:width], get.HEAD)
                elif netmeter.download_size(last) is None and "downloading" not in last:
                    last, shade = job.r.meter.line(), get.HEAD     # на низком экране места на одну строку
            g.put(x, y + height - 1, last[:width], shade)
        return g

    def draw_tetris(self, g, x, y, width, view, state, value, now):
        """слева следующая фигура и ход установки, в середине стакан, справа очки."""
        game = view["game"]
        if not game.paused and not game.over and now - view["tick"] >= game.delay():
            view["tick"] = now
            game.down()
        h, wide = game.h, tetris.WIDTH * 2
        x0 = x + (width - wide) // 2
        g.put(x0 - 1, y, "┌" + "─" * wide + "┐", get.LINE)
        g.put(x0 - 1, y + h + 1, "└" + "─" * wide + "┘", get.LINE)
        for j, row in enumerate(game.board):
            g.put(x0 - 1, y + 1 + j, "│", get.LINE)
            g.put(x0 + wide, y + 1 + j, "│", get.LINE)
            for i, tone in enumerate(row):
                g.put(x0 + i * 2, y + 1 + j, "██" if tone else " .", tone or 40)
        if not game.over:
            for i, j in game.cells(game.shape, game.x, game.ghost()):
                g.put(x0 + i * 2, y + 1 + j, "[]", get.LINE)
            for i, j in game.cells(game.shape, game.x, game.y):
                g.put(x0 + i * 2, y + 1 + j, "██", game.tone)

        side = x0 - x - 3
        g.put(x, y + 1, "дальше", get.DIM)
        shape, tone = game.next
        for i, j in game.cells(shape, 0, 0):
            g.put(x + 9 + i * 2, y + 1 + j, "██", tone)
        g.put(x, y + 4, ("линии %d · уровень %d" % (game.lines, game.lines // 10 + 1))[:side], get.HEAD)
        g.put(x, y + 6, "установка", get.DIM)
        self.draw_percent(g, x, y + 7, side, value)
        shown = state["steps"][:state["step"] + 1][-max(1, h - 9):]
        for row, step in enumerate(shown):
            current = row == len(shown) - 1
            g.put(x, y + 9 + row, ((">" if current else "+") + " " + step.title)[:side],
                  get.WHITE if current else get.DIM)

        right = x0 + wide + 4
        g.put(right, y + 1, "очки", get.DIM)
        g.put(right, y + 2, str(game.score), get.WHITE)
        g.put(right, y + 4, "рекорд", get.DIM)
        g.put(right, y + 5, str(game.best), get.WHITE)
        if game.over or game.paused:
            text = " конец игры " if game.over else "    пауза    "
            g.put(x0 + tetris.WIDTH - len(text) // 2, y + h // 2, text, get.DARK, get.WHITE)
            if game.over:
                g.put(right, y + 7, "Enter —", get.DIM)
                g.put(right, y + 8, "заново", get.DIM)

    def restore(self):
        """предлагает ответы прошлой попытки. True — взяли их."""
        saved = cache.load(ANSWERS)
        if not saved:
            return False
        self.title = "прошлая установка"
        text = "использовать данные прошлой установки? пользователь %s, %s, программ: %d. диски выбираются заново." % (
            saved["user"], saved["desktop"], len(saved["software"]))
        if self.menu("restore", text, ["да, использовать", "нет, ввести заново"], esc=True) != 0:
            return False
        for key in ("user", "host", "timezone", "passwords", "desktop", "wm", "aur"):
            setattr(self, key, saved[key])
        self.chosen, self.touched = saved["software"], True
        self.city = saved.get("city", "")
        self.mirror = saved.get("mirror", "auto")
        return True

    def run(self):
        mode = 0
        while True:
            self.title = "как будем ставить?"
            mode = self.menu("mode", "как будем ставить Arven?",
                             ["просто — пара вопросов, остальное сделаю сам", "расширенно — всё настраиваешь сам"],
                             sel=mode, esc=True)
            if mode is None:
                if self.menu("quit", "выйти из установщика?", ["остаться", "выйти"], esc=True) == 1:
                    return
                mode = 0
                continue
            restored = self.restore()
            if (self.simple if mode == 0 else self.advanced)(restored) != "mode":
                return

    def simple(self, restored=False):
        screens = (self.who_screen, self.city_screen, self.software_screen, self.place_screen,
                   self.summary_screen, self.install_screen)
        step = screens.index(self.place_screen) if restored else 0
        while step < len(screens):
            if screens[step] == self.software_screen:
                self.title = "программы"
            result = screens[step]()
            if result == "quit":
                return
            if result == "advanced":            # всё уже заполнено, можно пройтись и поправить
                return self.advanced(False)
            step += 1 if result == "next" else -1
            if step < 0:
                return "mode"

    def advanced(self, restored=False):
        screens = (self.users_screen, self.timezone_screen, self.disks_screen, self.desktop_screen,
                   self.software_screen, self.aur_screen, self.mirror_screen,
                   self.review_screen,
                   self.install_screen)
        disks, review = screens.index(self.disks_screen), screens.index(self.review_screen)
        step = disks if restored else 0
        while step < len(screens):
            result = screens[step]()
            if result == "quit":
                return
            if restored and step == disks and result == "next":
                step, restored = review, False      # остальное уже известно
                continue
            step = max(0, step + (1 if result == "next" else -1))


def console_messages(level=None, path="/proc/sys/kernel/printk"):
    """сообщения ядра пишутся в консоль поверх окна. возвращает прежние настройки."""
    try:
        with open(path) as file:
            old = file.read()
        if level is not None:
            with open(path, "w") as file:
                file.write(level)
        return old
    except OSError:                         # не root или не Linux: оставляем как есть
        return None


def main():
    if not sys.stdin.isatty():
        sys.exit("нужен терминал.")
    demo = "--demo" in sys.argv
    check = "--check" in sys.argv
    if "--install" in sys.argv and (demo or check):
        sys.exit("--install не работает вместе с --demo и --check.")
    # на установочной флешке ставим по умолчанию. до слова yes диски всё равно не трогаются
    install = not demo and not check and ("--install" in sys.argv or os.path.isdir("/run/archiso"))
    if install and os.geteuid() != 0:
        sys.exit("для установки нужны права root.")
    bios = "--bios" in sys.argv if demo else not os.path.isdir("/sys/firmware/efi")
    try:
        all_disks = d.demo() if demo else d.scan()
    except (OSError, ValueError, subprocess.CalledProcessError) as problem:
        sys.exit("не удалось прочитать диски: %s" % problem)
    if not all_disks:
        sys.exit("диски не найдены.")
    get.COLORS[:] = PART_COLORS
    app = App(all_disks, bios=bios, install=install)
    printk = console_messages("1") if not demo else None     # в журнале ядра (dmesg) всё остаётся
    app.open()
    app.size = tuple(get.shutil.get_terminal_size())
    try:
        app.run()
    except KeyboardInterrupt:
        pass
    finally:
        app.close()
        if printk:
            console_messages(printk)
    if not app.written:
        print("диски не изменены.")
    elif app.result:
        print("установка не удалась: %s\nжурнал: %s" % (app.result, LOG))
    else:
        print("Arven установлен. перезагрузка: reboot (и выньте флешку).")


if __name__ == "__main__":
    main()
