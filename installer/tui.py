"""Полноэкранный цветной интерфейс установщика: холст, клавиши, всплывающие окна.

Цветов ровно 16, потому что на установочной флешке это обычная консоль Linux:
там палитру можно переопределить, но фоном бывают только первые восемь.
"""
import os
import re
import select
import shutil
import sys
import termios
import textwrap
import tty

BG, PANEL, SEL, LINE, DIM, TEXT, WHITE, FREE = range(8)
PART_COLORS = (8, 9, 10, 11, 12, 13, 14, 15)
PALETTE = [
    "0c0c0e", "17171b", "30303a", "55555f", "85858f", "c6c6ce", "f4f4f8", "4c4c56",
    "5b9cf5", "6fcf7f", "e8c45a", "ef6b73", "b98af0", "4fd0cf", "f0955a", "f07fb5",
]
VT = os.environ.get("TERM") == "linux"
# в консольном шрифте части знаков нет
SAFE = str.maketrans("╭╮╰╯▸✓·—…→←↑↓", "┌┐└┘>+.-.><^v")
MIN_COLS, MIN_ROWS = 80, 24
KEYS = {"\x1b[A": "up", "\x1b[B": "down", "\x1b[C": "right", "\x1b[D": "left", "\x1b": "esc",
        "\r": "enter", "\n": "enter", "\x7f": "back", "\x08": "back", "\t": "tab", " ": "space"}


def sgr(fg, bg):
    if VT:
        return "\033[0;%d;%dm" % (30 + fg if fg < 8 else 82 + fg, 40 + bg)
    rgb = [tuple(bytes.fromhex(PALETTE[i])) for i in (fg, bg)]
    return "\033[38;2;%d;%d;%d;48;2;%d;%d;%dm" % (rgb[0] + rgb[1])


class Canvas:
    def __init__(self, w, h):
        self.w, self.h = w, h
        self.cells = [[(" ", TEXT, BG)] * w for _ in range(h)]

    def put(self, x, y, text, fg=TEXT, bg=None, width=None):
        """width обрезает и дополняет пробелами."""
        if width is not None:
            text = text[:max(0, width)].ljust(max(0, width))
        if not 0 <= y < self.h:
            return
        for i, ch in enumerate(text, x):
            if 0 <= i < self.w:
                self.cells[y][i] = (ch, fg, self.cells[y][i][2] if bg is None else bg)

    def box(self, x, y, w, h, title="", bg=PANEL):
        for row in range(y, y + h):
            self.put(x, row, " " * w, TEXT, bg)
        self.put(x, y, "╭" + "─" * (w - 2) + "╮", LINE, bg)
        self.put(x, y + h - 1, "╰" + "─" * (w - 2) + "╯", LINE, bg)
        for row in range(y + 1, y + h - 1):
            self.put(x, row, "│", LINE, bg)
            self.put(x + w - 1, row, "│", LINE, bg)
        if title:
            self.put(x + 2, y, " %s " % title[:w - 6], WHITE, bg)


class Terminal:
    def open(self):
        self.fd = sys.stdin.fileno()
        self.old = termios.tcgetattr(self.fd)
        tty.setcbreak(self.fd)
        if VT:
            sys.stdout.write("".join("\033]P%X%s" % (i, c) for i, c in enumerate(PALETTE)))
        sys.stdout.write("\033[?1049h\033[?25l\033[0m\033[2J")
        self.last, self.size, self.queue = [], None, []

    def close(self):
        termios.tcsetattr(self.fd, termios.TCSADRAIN, self.old)
        sys.stdout.write("\033[0m\033[?25h\033[?1049l" + ("\033]R\033[2J\033[H" if VT else ""))
        sys.stdout.flush()

    def canvas(self):
        size = tuple(shutil.get_terminal_size())
        if size != self.size:
            self.size, self.last = size, []
            sys.stdout.write("\033[0m\033[2J")
        return Canvas(*size)

    def show(self, g):
        out = []
        for y, row in enumerate(g.cells):
            if y < len(self.last) and self.last[y] == row:
                continue
            out.append("\033[%d;1H" % (y + 1))
            color = None
            # запись в самое последнее знакоместо прокрутила бы экран
            for ch, fg, bg in (row[:-1] if y == g.h - 1 else row):
                if (fg, bg) != color:
                    color = (fg, bg)
                    out.append(sgr(fg, bg))
                out.append(ch.translate(SAFE) if VT else ch)
        self.last = g.cells
        sys.stdout.write("".join(out))
        sys.stdout.flush()

    def key(self):
        """Следующая клавиша или None, если за полсекунды ничего не нажали."""
        if not self.queue:
            if not select.select([self.fd], [], [], 0.5)[0]:
                return None
            data = os.read(self.fd, 256).decode("utf-8", "ignore")
            for token in re.findall(r"\x1b\[[0-9;]*[~A-Za-z]|.", data, re.S):
                if token in KEYS:
                    self.queue.append(KEYS[token])
                elif len(token) == 1 and token.isprintable():
                    self.queue.append(token)
        return self.queue.pop(0) if self.queue else None

    def loop(self, draw):
        """Рисует draw(холст) и отдаёт нажатия по одному."""
        while True:
            g = self.canvas()
            if g.w < MIN_COLS or g.h < MIN_ROWS:
                g.put(0, 0, "Окно мало, нужно %dx%d" % (MIN_COLS, MIN_ROWS), WHITE)
            else:
                draw(g)
            self.show(g)
            key = self.key()
            if key:
                yield key

    def popup(self, under, title, options, text="", sel=0):
        """Номер выбранного пункта или None по Esc. under(холст) рисует фон."""
        def draw(g):
            under(g)
            w = min(g.w - 4, max([len(o) for o in options] + [len(title) + 4, 46]) + 8)
            lines = textwrap.wrap(text, w - 6)
            room = max(1, min(len(options), g.h - 6 - len(lines)))
            h = room + len(lines) + (5 if lines else 4)
            x, y = (g.w - w) // 2, max(0, (g.h - h) // 2)
            g.box(x, y, w, h, title)
            row = y + 2
            for line in lines:
                g.put(x + 3, row, line, DIM)
                row += 1
            row += 1 if lines else 0
            top = max(0, sel - room + 1)
            for i in range(top, top + room):
                cur = i == sel
                g.put(x + 2, row, (" ▸ " if cur else "   ") + options[i], WHITE if cur else TEXT,
                      SEL if cur else PANEL, width=w - 4)
                row += 1

        for key in self.loop(draw):
            if key == "esc":
                return None
            if key == "enter":
                return sel
            if key in ("up", "down", "tab"):
                sel = (sel + (-1 if key == "up" else 1)) % len(options)

    def prompt(self, under, title, text):
        """Строка ввода; None по Esc."""
        value = ""

        def draw(g):
            under(g)
            w = 56
            lines = textwrap.wrap(text, w - 6)
            h = len(lines) + 6
            x, y = (g.w - w) // 2, (g.h - h) // 2
            g.box(x, y, w, h, title)
            for i, line in enumerate(lines):
                g.put(x + 3, y + 2 + i, line, DIM)
            g.put(x + 3, y + 3 + len(lines), " " + value + "▌", WHITE, SEL, width=w - 6)

        for key in self.loop(draw):
            if key == "esc":
                return None
            if key == "enter":
                return value
            if key == "back":
                value = value[:-1]
            elif len(key) == 1 and len(value) < 20:
                value += key
