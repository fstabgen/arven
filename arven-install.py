#!/usr/bin/env python3
"""установщик Arven. диски, программы, помощник AUR. пока НИЧЕГО НЕ ЗАПИСЫВАЕТ.

    python3 arven-install.py          настоящие диски, только чтение
    python3 arven-install.py --demo   выдуманные диски

окно, логотип, цвета и клавиши — те же, что при подключении к сети (get.py).
"""
import json
import os
import shlex
import subprocess
import sys
import textwrap

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.join(HERE, "profile", "airootfs", "usr", "local", "bin")]

import get                              # noqa: E402
from installer import disks as d        # noqa: E402
from installer import software as sw    # noqa: E402

PLAN = os.path.join(os.environ.get("ARVEN_CACHE", "/tmp/arven"), "plan.json")
PART_COLORS = ("5b9cf5", "6fcf7f", "e8c45a", "ef6b73", "b98af0", "4fd0cf", "f0955a", "f07fb5")
SLOTS = (("/", "/ (система)", True), ("efi", "EFI (загрузка)", True),
         ("/home", "/home", False), ("swap", "swap", False))
NOTE = "пробный режим"


def short(path):
    return path.replace("/dev/", "")


def wrap(text, width):
    return textwrap.wrap(text, width, subsequent_indent="  ") or [""]


class App(get.UI):
    def __init__(self, disks):
        self.disks = disks
        self.before = d.snapshot(disks)
        self.title = "разметка дисков"
        self.colors = {}
        self.chosen = sw.defaults()
        self.aur = "yay"
        self.page_no, self.cursor = 0, 0
        self.preview = None             # предложение авторазметки, пока не принято
        self.tab, self.row = 0, 0

    # ─────────────────────────── общее ───────────────────────────
    def screen(self, page, hint, width=100, height=30):
        """окно как у get.py, только больше. возвращает холст и поле внутри окна."""
        g, wx, wy, ww, wh = self.frame(page, width, height, NOTE)
        g.put(wx+3, wy+wh-2, hint[:ww-6], get.DIM)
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
        if d.editable(disk):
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
        items = self.segments(disk) if disk["parts"] or not d.editable(disk) else []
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
        hint = "↑↓ выбор · Enter действия · " + ("Esc отменить предложение" if self.preview else "Esc выход")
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
                slot = {"efi": "EFI", None: ""}.get(data["mount"], data["mount"])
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
                g.put(x, row, mark + "нет таблицы GPT: создать", fg if cur else get.DIM, bg)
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
        for mount, label, required in SLOTS:
            part = next((p for disk in disks for p in disk["parts"] if p["mount"] == mount), None)
            g.put(x, row, label, get.TEXT)
            if part:
                g.put(x, row+1, "■", self.color(part, disks))
                g.put(x+2, row+1, "%s  %s" % (short(part["path"])[:11], d.human(part["size"])), get.WHITE)
            else:
                g.put(x, row+1, "не назначен" if required else "не обязателен", get.DIM)
            row += step
        found = d.problems(disks, "grub")
        text = [line for problem in found for line in textwrap.wrap(problem, w - 2)] or ["✓ можно продолжать"]
        for n, line in enumerate(text[:max(0, y + height - row)]):
            g.put(x, row + n, line, get.DIM if found else get.WHITE)

    def part_menu(self, disk, part):
        entries = [("назначить: корень /", "mount", "/"), ("назначить: EFI", "mount", "efi"),
                   ("назначить: /home", "mount", "/home"), ("назначить: swap", "mount", "swap"),
                   ("не использовать", "mount", None)]
        if part["new"]:
            entries.append(("изменить размер", "resize", None))
        entries += [("форматировать в " + fs, "format", fs) for fs in d.FORMATS]
        if not part["new"]:
            entries.append(("не форматировать", "format", None))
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
        index = self.menu("disk", "%s · %s · %s" % (disk["path"], d.human(disk["size"]), disk["model"]),
                          ["новая таблица GPT (стереть весь диск)", "отменить изменения на этом диске"], esc=True)
        if index == 0:
            yes = self.menu("wipe", "всё на %s пропадёт (пока только в плане). продолжить?" % disk["path"],
                            ["нет", "да, новая таблица GPT"], esc=True)
            if yes == 1:
                d.new_table(disk)
        elif index == 1:
            self.disks[number] = d.snapshot(self.before[number])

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
                self.preview, self.cursor = d.suggest(self.disks), 0
            except d.PlanError as problem:
                self.say("auto", str(problem))
        elif kind == "accept":
            self.disks, self.preview, self.cursor = self.preview, None, 99
        elif kind == "reject":
            self.preview, self.cursor = None, 99
        elif kind == "next":
            found = d.problems(self.disks, "grub")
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
                elif self.menu("quit", "выйти из установщика?", ["остаться", "выйти"], esc=True) == 1:
                    return "quit"
            elif key == "enter" and self.act(*picks[self.cursor]):
                return "next"

    # ────────────────────────── программы ──────────────────────────
    def shown(self):
        return [s for s in sw.SOFTWARE if s.cat == sw.CATEGORIES[self.tab]]

    def draw_software(self):
        g, x, y, width, height = self.screen(
            "software", "←→ вкладки · ↑↓ выбор · пробел отметить · Enter дальше · Esc назад")
        cx = x
        for i, name in enumerate(sw.CATEGORIES):
            g.put(cx, y, " %s " % name, get.WHITE if i == self.tab else get.DIM,
                  get.FIELD if i == self.tab else None)
            cx += len(name) + (3 if width >= 80 else 2)
        g.put(x, y+1, "─" * width, get.LINE)
        items, left, room = self.shown(), 28, height - 2
        top = max(0, self.row - room + 1)
        for row, i in enumerate(range(top, min(len(items), top + room)), y+2):
            soft, cur = items[i], i == self.row
            on = soft.name in self.chosen
            text = "%s[%s] %s" % (" ▸ " if cur else "   ", "✓" if on else " ", soft.name)
            fg = get.DIM if soft.builtin else get.WHITE if cur or on else get.TEXT
            g.put(x, row, text[:left].ljust(left), fg, get.FIELD if cur else None)
        for row in range(y+2, y+height):
            g.put(x+left+1, row, "│", get.LINE)

        # подробное описание справа
        soft, dx = items[self.row], x + left + 3
        dw = width - left - 3
        source = {"pacman": "репозитории Arch", "aur": "AUR", "flatpak": "Flatpak", "github": "GitHub"}[soft.source]
        lines = [(soft.name, get.WHITE), ("откуда: " + source, get.DIM), ("", get.DIM)]
        lines += [(line, get.HEAD) for line in textwrap.wrap(soft.about, dw)] + [("", get.DIM)]
        lines += [(line, get.TEXT) for line in textwrap.wrap(soft.details, dw)]
        names = "релиз Happ" if soft.source == "github" else " ".join(soft.packages)
        lines += [("", get.DIM)] + [(line, get.DIM) for line in textwrap.wrap("пакеты: " + names, dw)]
        for row, (line, fg) in enumerate(lines[:height - 3], y+2):
            g.put(dx, row, line, fg)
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
            elif key == "enter":
                return "next"
            elif key == "esc":
                return "back"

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

    # ─────────────────────────── проверка ──────────────────────────
    def report(self, loader):
        lines = [("! " + text, get.WHITE) for text in d.warnings(self.disks, self.before, loader)]
        lines += [("загрузчик: %s · помощник AUR: %s" % (loader, self.aur), get.WHITE), ("", get.TEXT)]
        for source, packages in sw.by_source(self.chosen).items():
            lines.append(("%s: %s" % (source, " ".join(packages)), get.TEXT))
        lines += [("", get.TEXT), ("команды для дисков (НЕ выполняются):", get.DIM)]
        lines += [(shlex.join(cmd), get.TEXT) for cmd in d.commands(self.disks, self.before, loader)]
        return lines

    def review_screen(self):
        self.title = "проверка плана"
        index = self.menu("loader", "какой загрузчик поставить?",
                          ["systemd-boot — простой и быстрый", "GRUB — удобен рядом с Windows"], esc=True)
        if index is None:
            return "back"
        loader = ("systemd-boot", "grub")[index]
        lines = self.report(loader)
        os.makedirs(os.path.dirname(PLAN), exist_ok=True)
        with open(PLAN, "w", encoding="utf-8") as file:
            json.dump({"loader": loader, "aur": self.aur, "software": sorted(self.chosen),
                       "disks": self.disks}, file, ensure_ascii=False, indent=2)
        state = {"top": 0, "max": 0}

        def draw():
            g, x, y, width, height = self.screen("review", "↑↓ прокрутка · Enter завершить · Esc назад")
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

    def run(self):
        screens = (self.disks_screen, self.software_screen, self.aur_screen, self.review_screen)
        step = 0
        while step < len(screens):
            result = screens[step]()
            if result == "quit":
                return
            step = max(0, step + (1 if result == "next" else -1))


def main():
    if not sys.stdin.isatty():
        sys.exit("нужен терминал.")
    try:
        all_disks = d.demo() if "--demo" in sys.argv else d.scan()
    except (OSError, ValueError, subprocess.CalledProcessError) as problem:
        sys.exit("не удалось прочитать диски: %s" % problem)
    if not all_disks:
        sys.exit("диски не найдены.")
    get.COLORS[:] = PART_COLORS
    app = App(all_disks)
    app.open()
    app.size = tuple(get.shutil.get_terminal_size())
    try:
        app.run()
    except KeyboardInterrupt:
        pass
    finally:
        app.close()
    print("диски не изменены.")


if __name__ == "__main__":
    main()
