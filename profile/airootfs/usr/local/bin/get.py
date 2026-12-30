#!/usr/bin/env python3
"""Arven get.py: шрифт → проверка сети → Wi-Fi → git clone → arven-install.py

    python3 get.py          настоящий запуск (на live-ISO, от root)
    python3 get.py --demo   только посмотреть: сеть и клонирование выдуманы
"""
import argparse, math, os, re, select, shutil, subprocess, sys, termios
import textwrap, threading, time, tty, urllib.request

REPO = "https://github.com/fstabgen/arven"
# код отсюда выполняется от root, поэтому по умолчанию берём только проверенную ветку.
# другую можно выбрать клавишей b на первом вопросе или так: ARVEN_BRANCH=main python3 /usr/local/bin/get.py
BRANCH = os.environ.get("ARVEN_BRANCH") or "stable"
CACHE = os.environ.get("ARVEN_CACHE", "/tmp/arven")
DEST = os.path.join(CACHE, "repo")
INSTALLER = "arven-install.py"
LOG = os.path.join(CACHE, "get.log")
ATTEMPTS = 2
DEMO = False

W, H = 32, 30          # холст в пикселях: 32 колонки, 15 строк
S = 32 / 421           # масштаб от координат логотипа, увеличенного в 10 раз
BIG = [(276,333),(486,151),(696,333),(665,368),(486,215),(307,368)]
SMALL = [(367,404),(486,292),(605,404),(558,418),(486,354),(414,418)]
BIG = [(16+(x-486)*S, (y-151)*S+1) for x, y in BIG]
SMALL = [(16+(x-486)*S, (y-151)*S+1) for x, y in SMALL]

FONT = (  # буквы по пикселям, между ними всегда два пустых столбца
    (".###.", "....#", ".####", "#...#", "#...#", ".####"),
    ("#.##", "##..", "#...", "#...", "#...", "#..."),
    ("#...#", "#...#", "#...#", ".#.#.", ".#.#.", "..#.."),
    (".###.", "#...#", "#####", "#....", "#....", ".###."),
    ("#.##.", "##..#", "#...#", "#...#", "#...#", "#...#"),
)


TTYMODE = os.environ.get("TERM") == "linux"     # или флаг --tty
# В TTY шрифт может не иметь половинок блоков (вместо них "#"),
# поэтому всё крупное рисуется цветом фона: 1 клетка = 2x1 "пикселя".
TTY_W, TTY_H = 48, 22
TTYFONT = (  # a r v e n: каждая точка — две колонки и одна строка
    ("###.", "...#", ".###", "#..#", ".###"),
    ("###", "#..", "#..", "#..", "#.."),
    ("#...#", "#...#", ".#.#.", ".#.#.", "..#.."),
    (".##.", "#..#", "####", "#...", ".###"),
    ("###.", "#..#", "#..#", "#..#", "#..#"),
)


def tty_word():
    """(номер буквы, колонка, строка); ширина надписи 48."""
    x = 0
    for k, glyph in enumerate(TTYFONT):
        for r, row in enumerate(glyph):
            for i, c in enumerate(row):
                if c == "#":
                    yield k, x + 2*i, r
                    yield k, x + 2*i + 1, r
        x += 2*len(glyph[0]) + 2


def coverage(poly, i, r, k, lift=0.0):
    """Доля клетки, занятая фигурой при масштабе k."""
    pts = [(x*k, (y-1)*k) for x, y in poly]
    return sum(inside(pts, i+(a+.5)/2, 2*r+(b+.5)/2 - lift)
               for a in range(2) for b in range(4)) / 8


def inside(poly, x, y):
    hit = False
    for (ax, ay), (bx, by) in zip(poly, poly[1:] + poly[:1]):
        if (ay > y) != (by > y) and x < ax + (y-ay)*(bx-ax)/(by-ay):
            hit = not hit
    return hit


def ease(t):
    t = max(0.0, min(1.0, t))
    return t*t*(3 - 2*t)


def chevron(buf, poly, t):
    """Плавный подъём и проявление с одной мягкой вспышкой."""
    alpha, lift = ease(t/.8), 2.5*(1 - ease(t/.9))
    if alpha <= 0:
        return
    glow = .78 + .22*math.exp(-((t - .8)/.3)**2)
    if TTYMODE:
        for r in range(17):
            for i in range(TTY_W):
                c = coverage(poly, i, r, 1.5, lift*1.5)
                if c:
                    buf[i, r] = (c, alpha*glow)
        return
    for j in range(H):
        for i in range(W):
            n = sum(inside(poly, i+(a+.5)/4, j+(b+.5)/4 - lift)
                    for a in range(4) for b in range(4))
            if n:
                buf[i, j] = (n/16, alpha*glow)


def word(buf, t):
    if TTYMODE:
        for k, i, r in tty_word():
            alpha = ease((t - k*.12)/.6)
            if alpha > 0:
                buf[i, 17+r] = (1.0, .9*alpha)
        return
    x = 0
    for k, glyph in enumerate(FONT):
        alpha = ease((t - k*.12)/.6)
        for j, row in enumerate(glyph):
            for i, c in enumerate(row):
                if c == "#" and alpha > 0:
                    buf[x+i, 24+j] = (1.0, .78*alpha)
        x += len(glyph[0]) + 2


class Screen:
    def __init__(self, ascii_only):
        self.vt = os.environ.get("TERM") == "linux"
        self.chars = ('#', '"', ',') if ascii_only else ('█', '▀', '▄')

    def color(self, v):
        if self.vt and TTYMODE:
            return "\033[%dm" % (30 + max(1, min(7, round(v*7))))
        if self.vt:            # 15 оттенков из переопределённой палитры консоли
            k = max(1, min(15, round(v*15)))
            return "\033[%dm" % (30+k if k < 8 else 82+k)
        g = round(235*v)
        return "\033[38;2;%d;%d;%dm" % (g, g, g)

    def open(self):
        if self.vt:
            top = 7 if TTYMODE else 15
            sys.stdout.write("".join("\033]P%X%02x%02x%02x" % ((k,) + (round(235*k/top),)*3)
                                     for k in range(1, top+1)))
        sys.stdout.write("\033[?1049h\033[?25l\033[0m\033[2J")

    def close(self):
        sys.stdout.write("\033[0m\033[2J\033[H\033[?25h\033[?1049l")
        if self.vt:
            sys.stdout.write("\033]R")
        sys.stdout.flush()

    def draw(self, buf, status="", status_alpha=0.0, fade=1.0):
        size = shutil.get_terminal_size()
        width, height = (TTY_W, TTY_H) if TTYMODE else (W, H//2)
        x0, y0 = (size.columns - width)//2, max(0, (size.lines - height - 2)//2)
        out = []
        for r in range(height if TTYMODE else 0):
            out.append("\033[%d;%dH" % (y0+r+1, x0+1))
            for i in range(width):
                c, v = buf.get((i, r), (0, 0))
                v *= c*fade
                if v < .07:
                    out.append("\033[0m ")
                elif self.vt:
                    out.append("\033[%dm " % (40 + max(1, min(7, round(v*7)))))
                else:
                    g = round(235*v)
                    out.append("\033[48;2;%d;%d;%dm " % (g, g, g))
            out.append("\033[0m")
        for r in range(0 if TTYMODE else height):
            out.append("\033[%d;%dH" % (y0+r+1, x0+1))
            for i in range(W):
                cells = [buf.get((i, 2*r+d), (0, 0)) for d in (0, 1)]
                top, bot = (cell[0] >= .3 for cell in cells)
                if not (top or bot):
                    out.append(" ")
                    continue
                on = [cell[0]*cell[1] for cell in cells if cell[0] >= .3]
                v = sum(on)/len(on)*fade
                if v < .04:
                    out.append(" ")
                    continue
                ch = self.chars[0] if top and bot else self.chars[1] if top else self.chars[2]
                out.append(self.color(v) + ch)
        msg = status[:size.columns-1]
        out.append("\033[%d;1H\033[0m\033[2K" % (y0+height+2))
        if msg and status_alpha*fade > .05:
            out.append(" "*((size.columns-len(msg))//2) + self.color(.6*status_alpha*fade) + msg)
        sys.stdout.write("".join(out) + "\033[0m")
        sys.stdout.flush()


def play(args=None, ready=None, status=None, only_shimmer=False):
    speed = getattr(args, "speed", 1.0) or 1.0
    size = shutil.get_terminal_size()
    if size.columns < 50 or size.lines < 24:
        raise SystemExit("терминал мал: нужно хотя бы 50x24")
    screen = Screen(getattr(args, "ascii", False))
    say = lambda: status() if status else ""
    intro, period, ramp = 2.5, 2.6, 1.2
    start = time.monotonic()
    end = None                 # момент начала затухания
    buf = {}
    screen.open()
    try:
        while True:
            t = (time.monotonic() - start)*speed + (intro if only_shimmer else 0)
            buf = {}
            chevron(buf, BIG, t - .1)
            chevron(buf, SMALL, t - .55)
            word(buf, t - 1.2)
            s = t - intro
            if s > 0:
                amount = ease(s/ramp)          # перелив нарастает постепенно
                center = -18 + 80*((s % period)/period)
                for (i, j), (c, v) in buf.items():
                    shine = math.exp(-((i*(.67 if TTYMODE else 1) + j*(.8 if TTYMODE else .6) - center)/7)**2)
                    target = .55 + .45*shine
                    buf[i, j] = (c, v + (target - v)*amount)
            done = ready() if ready else t > 7
            if only_shimmer and done and t > intro + 1.5:
                screen.draw(buf, say(), 1)
                break                  # без затухания
            if not only_shimmer and end is None and done and t > intro:
                # если перелив идёт, даём полосе дойти до края
                end = intro + math.ceil(max(s, 0)/period)*period if s > ramp else t
            fade = 1 - ease((t - end - .3)/.7) if end is not None else 1
            screen.draw(buf, say(), ease((t-1.6)/.8), fade)
            if end is not None and t > end + 1.05:
                break
            time.sleep(1/30)
    except KeyboardInterrupt:
        pass
    finally:
        screen.close()


# ═══════════════════════ цвета и сетка ═══════════════════════
BG, WIN, INPUT, LINE, DIM, TEXT, HEAD, WHITE, DARK = 0, 0, 40, 80, 115, 190, 215, 235, 0
FIELD = WHITE           # плашка выбранной строки: серый текст на ней становится чёрным
VT = os.environ.get("TERM") == "linux"
# 16 оттенков консоли; фоном могут быть только номера 0–7
PALETTE = [0, 18, 40, 80, 115, 190, 215, 235, 55, 68, 95, 135, 160, 205, 225, 245]


# Цветной текст ("rrggbb") нужен только установщику. Он перечисляет здесь до восьми цветов,
# и в консоли они занимают номера 8–15; серые тогда берутся из первых восьми.
COLORS = []


def sgr(fg, bg):
    if VT:
        shades = 8 if COLORS else 16
        f = 8 + COLORS.index(fg) if isinstance(fg, str) else min(range(shades), key=lambda i: abs(PALETTE[i] - fg))
        b = min(range(8), key=lambda i: abs(PALETTE[i] - bg))
        return "\033[0;%d;%dm" % (30+f if f < 8 else 82+f, 40+b)
    rgb = tuple(bytes.fromhex(fg)) if isinstance(fg, str) else (fg,)*3
    return "\033[38;2;%d;%d;%d;48;2;%d;%d;%dm" % (rgb + (bg,)*3)


SAFE = str.maketrans("╭╮╰╯▸✓▌·—…→←↑↓‹›", "┌┐└┘>+_.-.><^v<>")


class Grid:
    def __init__(self, w, h):
        self.w, self.h = w, h
        self.box = (0, 0)
        self.c = [[(" ", TEXT, BG)]*w for _ in range(h)]

    def put(self, x, y, s, fg=TEXT, bg=None):
        for i, ch in enumerate(s):
            if 0 <= x+i < self.w and 0 <= y < self.h:
                back = self.c[y][x+i][2] if bg is None else bg
                front = DARK if back == FIELD and isinstance(fg, int) else fg
                self.c[y][x+i] = (ch, front, back)


LETTERS = (  # ARVEN из «#»
    (" ### ", "#   #", "#   #", "#####", "#   #", "#   #", "#   #"),
    ("#### ", "#   #", "#   #", "#### ", "# #  ", "#  # ", "#   #"),
    ("#   #", "#   #", "#   #", "#   #", "#   #", " # # ", "  #  "),
    ("#####", "#    ", "#    ", "#### ", "#    ", "#    ", "#####"),
    ("#   #", "##  #", "##  #", "# # #", "#  ##", "#  ##", "#   #"),
)


def chevrons():
    """(x от центра, y) двух гор. левая половина — зеркало правой."""
    cells = set()
    for top, rows in ((0, 7), (4, 5)):
        for i in range(rows):
            for x in range(max(0, 2*i-3), 2*i+2):
                cells |= {(x, top+i), (-x-1, top+i)}
    return cells


CHEVRONS = chevrons()
BORN = None


def logo(g, cols, top=0):
    """анимированные горы и ARVEN, 60x9."""
    global BORN
    now = time.monotonic()
    BORN = now if BORN is None else BORN
    t = now - BORN
    x0 = (cols - 60) // 2
    for x, y in CHEVRONS:
        side = x if x >= 0 else -x-1
        if 8-y < t*12:                          # горы растут снизу вверх
            wave = .5 + .5*math.sin(t*2.4 + y*.75 + side*.12)
            spark = (side*37 + y*91 + int(t*5)*53) % 29
            ch = "@" if spark == 0 else "+x%##"[min(4, int(wave*5))]
            g.put(x0+14+x, top+y, ch, round(235*(.35 + .65*wave)))
    sweep = (t*16) % 70 - 10                    # блик по буквам
    for k, glyph in enumerate(LETTERS):
        if t > .5 + k*.12:
            for r, row in enumerate(glyph):
                for i, c in enumerate(row):
                    if c == "#":
                        shine = math.exp(-((k*6 + i + r - sweep)/3)**2)
                        g.put(x0+31+k*6+i, top+r, "#", round(235*min(1, .85 - r*.05 + shine*.3)))
    if t > 1.2:
        g.put(x0+31, top+8, "установщик системы", DIM)


# ═══════════════════════════ система ═══════════════════════════
def run(*cmd, timeout=30):
    """(код, вывод). никогда не спрашивает ничего с клавиатуры."""
    try:
        p = subprocess.run(cmd, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
                           stderr=subprocess.STDOUT, timeout=timeout)
        return p.returncode, re.sub(r"\x1b\[[0-9;]*m", "", p.stdout.decode("utf-8", "replace"))
    except (OSError, subprocess.TimeoutExpired) as e:
        return 1, str(e)


def set_font():
    if os.environ.get("TERM") != "linux" or not shutil.which("setfont"):
        return
    try:
        with open("/sys/class/graphics/fb0/virtual_size") as f:
            big = int(f.read().split(",")[0]) >= 2000
    except (OSError, ValueError):
        big = False
    for name in (["ter-v32n"] if big else []) + ["ter-v16n", "cyr-sun16"]:
        if run("setfont", name)[0] == 0:
            return


def online():
    if DEMO:
        return False
    try:
        urllib.request.urlopen(urllib.request.Request(REPO, method="HEAD"), timeout=6).close()
        return True
    except Exception:           # noqa: BLE001
        return False


def interfaces():
    """(проводные с кабелем, беспроводные)."""
    wired, wifi = [], []
    base = "/sys/class/net"
    for name in sorted(os.listdir(base)) if os.path.isdir(base) else []:
        path = os.path.join(base, name)
        if os.path.isdir(os.path.join(path, "wireless")):
            wifi.append(name)
        elif os.path.exists(os.path.join(path, "device")):
            try:
                with open(os.path.join(path, "carrier")) as f:
                    if f.read().strip() == "1":
                        wired.append(name)
            except OSError:
                pass
    return wired, wifi


def wait_online(seconds):
    end = time.monotonic() + seconds
    while True:
        if online():
            return True
        if time.monotonic() >= end:
            return False
        time.sleep(1)


def startup(result):
    if DEMO:
        time.sleep(3)
        result["online"] = False
        return
    time.sleep(1)
    wired, _ = interfaces()
    # с кабелем даём DHCP больше времени
    result["online"] = wait_online(12 if wired else 3)


def scan_wifi(iface):
    """[(имя, защита)], от сильного сигнала к слабому."""
    if DEMO:
        time.sleep(1.5)
        return [("Home_5G", "psk"), ("Cafe Free", "open"), ("TP-Link_42", "psk")]
    run("rfkill", "unblock", "wifi")
    run("iwctl", "device", iface, "set-property", "Powered", "on")
    run("ip", "link", "set", "dev", iface, "up")
    run("iwctl", "station", iface, "scan")
    time.sleep(3)
    nets = []
    for line in run("iwctl", "station", iface, "get-networks")[1].splitlines():
        m = re.match(r"\s*(?:>\s+)?(.+?)\s{2,}(psk|open|8021x|wep)\s+\*+\s*$", line)
        if m:
            nets.append((m.group(1), m.group(2)))
    return nets


def connect_wifi(iface, ssid, password, hidden=False):
    """None — успех, иначе текст ошибки."""
    if DEMO:
        time.sleep(1.5)
        return None if password != "wrong" else "неверный пароль"
    cmd = ["iwctl"] + (["--passphrase", password] if password else [])
    cmd += ["station", iface, "connect-hidden" if hidden else "connect", ssid]
    if run(*cmd)[0] != 0:
        return "не удалось подключиться. проверьте пароль и сигнал."
    return None if wait_online(20) else "Wi-Fi подключён, но интернета нет."


def clone(state):
    """две попытки. пишет прогресс в state, ошибку — в LOG."""
    for n in range(1, ATTEMPTS+1):
        name = "arven" if BRANCH == "stable" else "arven (%s)" % BRANCH
        state["line"] = "клонирую %s, попытка %d из %d" % (name, n, ATTEMPTS)
        if DEMO:
            time.sleep(4)
            state["ok"] = True
            return
        shutil.rmtree(DEST, ignore_errors=True)
        env = dict(os.environ, GIT_TERMINAL_PROMPT="0",
                   GIT_HTTP_LOW_SPEED_LIMIT="1000", GIT_HTTP_LOW_SPEED_TIME="20")
        try:
            with open(LOG, "a") as log:
                state["proc"] = p = subprocess.Popen(
                    ["git", "clone", "--depth", "1", "--branch", BRANCH, REPO, DEST], env=env,
                    stdin=subprocess.DEVNULL, stdout=log, stderr=log)
                code = p.wait(timeout=180)
        except (OSError, subprocess.TimeoutExpired) as e:
            state["error"] = str(e)
            if state.get("proc"):
                state["proc"].kill()
        else:
            if code == 0:
                state["ok"] = True
                return
            state["error"] = "git завершился с кодом %d" % code
        time.sleep(2)


# ═══════════════════════════ интерфейс ═════════════════════════
def lerp(a, b, k):
    return round(a + (b-a)*k)


class UI:
    """чёрный экран, серое окно, плавные переходы."""

    title = "подключение к интернету"

    def open(self):
        self.fd = sys.stdin.fileno()
        self.old = termios.tcgetattr(self.fd)
        tty.setcbreak(self.fd)
        if VT:
            sys.stdout.write("".join("\033]P%X%02x%02x%02x" % (i, v, v, v) for i, v in enumerate(PALETTE)))
            sys.stdout.write("".join("\033]P%X%s" % (8 + i, c) for i, c in enumerate(COLORS)))
        sys.stdout.write("\033[?1049h\033[?25l\033[0m\033[2J")
        self.last = self.source = self.page = self.size = None
        self.changed = 0.0

    def close(self):
        termios.tcsetattr(self.fd, termios.TCSADRAIN, self.old)
        sys.stdout.write("\033[0m\033[?25h\033[?1049l" + ("\033]R\033[2J\033[H" if VT else ""))
        sys.stdout.flush()

    def frame(self, page, width=78, height=22, note=""):
        """Пустой экран с логотипом и окном. Возвращает холст и место окна."""
        now = time.monotonic()
        size = tuple(shutil.get_terminal_size())
        if size != self.size:
            self.size, self.last, self.source = size, None, None
            sys.stdout.write("\033[0m\033[2J")
        if page != self.page:
            self.page, self.changed, self.source = page, now, self.last
        cols, rows = size
        g = Grid(cols, rows)
        big = rows >= 29 and cols >= 76
        ww, wh = min(width, cols-2), min(height, rows-11 if big else rows-1)
        wx, wy = (cols-ww)//2, 10 if big else max(0, (rows-wh)//2)
        if big:
            logo(g, cols)
        for y in range(wy, wy+wh):
            g.put(wx, y, " "*ww, TEXT, WIN)
        g.put(wx, wy, "╭" + "─"*(ww-2) + "╮", LINE)
        g.put(wx, wy+wh-1, "╰" + "─"*(ww-2) + "╯", LINE)
        for y in range(wy+1, wy+wh-1):
            g.put(wx, y, "│", LINE)
            g.put(wx+ww-1, y, "│", LINE)
        g.put(wx+2, wy, " %s " % self.title, WHITE)
        if note:
            g.put(wx+ww-len(note)-4, wy, " %s " % note, DIM)
        return g, wx, wy, ww, wh

    def draw(self, page, text, items=(), sel=0, field=None, error=""):
        now = time.monotonic()
        g, wx, wy, ww, wh = self.frame(page)
        x, y, w = wx+4, wy+2, ww-8
        for line in textwrap.wrap(text, w):
            g.put(x, y, line, HEAD)
            y += 1
        y += 1
        if field is not None:
            g.put(x, y, " "*w, TEXT, INPUT)
            g.put(x+1, y, field[-(w-3):] + ("▌" if int(now*2) % 2 == 0 else ""), WHITE, INPUT)
            y += 2
        room = max(1, wy+wh-3 - y)
        top = max(0, sel - room + 1)
        for i, name in enumerate(items[top:top+room], top):
            cur = i == sel
            g.put(x, y, (" ▸ " if cur else "   ") + name[:w-4].ljust(w-4),
                  WHITE if cur else TEXT, FIELD if cur else None)
            y += 1
        for j, line in enumerate(textwrap.wrap(error, w)[:2]):
            g.put(x, wy+wh-3+j, line, WHITE)

        hint = "↑/↓ выбор  ·  enter — дальше  ·  ctrl+c — выход"
        g.put((g.w - len(hint)) // 2, g.h-1, hint, DIM)    # последняя строка
        self.flush(g)

    def flush(self, g):
        """Плавный переход между экранами и вывод только изменившихся строк."""
        cols, rows = g.w, g.h
        p = (time.monotonic() - self.changed) / .45
        if p < 1 and self.source:
            # логотип над окном не перерисовываем, чтобы он не мигал
            for yy in range(10 if rows >= 29 and cols >= 76 else 0, rows):
                for xx in range(cols):
                    a, b = self.source[yy][xx], g.c[yy][xx]
                    if a == b and a[0] in " ╭╮╰╯─│":
                        continue
                    if isinstance(a[1], str) or isinstance(b[1], str):
                        g.c[yy][xx] = a if p < .4 else b
                    elif p < .4:
                        g.c[yy][xx] = (a[0], lerp(a[1], a[2], ease(p/.4)), a[2])
                    else:
                        k = ease((p-.4)/.6)
                        bg = lerp(a[2], b[2], k)
                        g.c[yy][xx] = (b[0], lerp(bg, b[1], k), bg)
        out = []
        for yy, row in enumerate(g.c):
            if self.last and self.last[yy] == row:
                continue
            out.append("\033[%d;1H" % (yy+1))
            color = None
            for ch, fg, bg in (row[:-1] if yy == rows-1 else row):
                if VT:
                    if ch == "█" and not isinstance(fg, str):
                        ch, bg = " ", fg
                    ch = ch.translate(SAFE)
                if (fg, bg) != color:
                    color = (fg, bg)
                    out.append(sgr(fg, bg))
                out.append(ch)
        sys.stdout.write("".join(out))
        sys.stdout.flush()
        self.last = g.c

    def keys(self, timeout=1/30):
        if not select.select([self.fd], [], [], timeout)[0]:
            return []
        data = os.read(self.fd, 256)
        named = {b"\x1b[A": "up", b"\x1b[B": "down", b"\x1b[C": "right", b"\x1b[D": "left",
                 b"\x1b": "esc"}
        out = []
        # стрелки, нажатые подряд, приходят одним куском
        for piece in re.findall(rb"\x1b(?:\[[0-9;]*[~A-Za-z])?|[^\x1b]+", data):
            if piece.startswith(b"\x1b"):
                out += [named[piece]] if piece in named else []
                continue
            for c in piece.decode("utf-8", "ignore"):
                out.append("enter" if c in "\r\n" else "back" if c in "\x7f\x08" else
                           "down" if c == "\t" else c)
        return out

    def menu(self, page, text, items, error="", sel=0, esc=False):
        """номер пункта; с esc=True клавиша Esc возвращает None."""
        while True:
            self.draw(page, text, items, sel, error=error)
            for k in self.keys():
                if k in ("up", "down"):
                    sel = (sel + (1 if k == "down" else -1)) % len(items)
                elif k == "enter":
                    return sel
                elif k == "esc" and esc:
                    return None

    def ask(self, page, text, secret=False):
        """строка ввода; None — Esc."""
        buf = ""
        while True:
            self.draw(page, text + "  (enter — дальше, esc — назад)",
                      field="•"*len(buf) if secret else buf)
            for k in self.keys():
                if k == "enter":
                    return buf
                if k == "esc":
                    return None
                if k == "back":
                    buf = buf[:-1]
                elif len(k) == 1 and k.isprintable() and len(buf) < 63:
                    buf += k

    def wait(self, page, text, func, *args):
        """выполняет func в фоне, пока крутится индикатор."""
        box = {}

        def work():
            try:
                box["value"] = func(*args)
            except Exception as e:      # noqa: BLE001
                box["error"] = e
        th = threading.Thread(target=work, daemon=True)
        th.start()
        while th.is_alive():
            self.draw(page, text + " " + "|/-\\"[int(time.monotonic()*8) % 4])
            self.keys()
        if "error" in box:
            raise box["error"]
        return box["value"]


def network_menu(ui, error):
    """True — интернет есть, False — пользователь вышел в консоль."""
    nets = None
    while True:
        wifi = ["wlan0"] if DEMO else interfaces()[1]
        iface = wifi[0] if wifi else None
        if iface and nets is None:
            nets = ui.wait("scan", "включаю %s и ищу сети" % iface, scan_wifi, iface)
        nets = nets or []
        items = ["%s  (%s)" % (n, "открытая" if sec == "open" else sec) for n, sec in nets]
        extra = (["обновить список", "скрытая сеть"] if iface else []) + \
                ["проверить подключение (кабель)", "выйти в консоль"]
        text = "выберите сеть Wi-Fi:" if iface else \
               "Wi-Fi адаптер не найден. подключите сетевой кабель или USB-модем."
        i = ui.menu("list", text, items + extra, error)
        error = ""
        if i < len(nets):
            ssid, sec = nets[i]
            if sec not in ("psk", "open"):
                error = "сеть %s не поддерживается меню, используйте iwctl." % sec
                continue
            pw = ui.ask("password", "пароль для «%s»:" % ssid, True) if sec == "psk" else ""
            if pw is None:
                continue
            error = ui.wait("connect", "подключаюсь к %s" % ssid, connect_wifi, iface, ssid, pw)
            if error is None:
                return True
            continue
        choice = extra[i - len(nets)]
        if choice == "обновить список":
            nets = None
        elif choice == "скрытая сеть":
            ssid = ui.ask("ssid", "имя сети:")
            pw = ui.ask("password", "пароль (пусто, если сеть открытая):", True) if ssid else None
            if pw is None:
                continue
            error = ui.wait("connect", "подключаюсь к %s" % ssid, connect_wifi, iface, ssid, pw, True)
            if error is None:
                return True
        elif choice.startswith("проверить"):
            if ui.wait("check", "проверяю подключение", wait_online, 5) or DEMO:
                return True
            error = "интернета пока нет."
        else:
            return False


def wait_enter(fd=0):
    """ждёт Enter. незаметная клавиша b включает выбор ветки.

    True — спросить ветку, False — обычный запуск, None — ввод закрыт.
    """
    print("\nнажмите enter, чтобы запустить установщик ", end="", flush=True)
    old = termios.tcgetattr(fd)
    choose = False
    try:
        tty.setcbreak(fd)
        while True:
            data = os.read(fd, 64)
            if not data or b"\x04" in data:
                print()
                return None
            # в кодах стрелок и F-клавиш есть буквы, их за b принимать нельзя
            text = re.sub(r"\x1b(\[\[?[0-9;]*[~A-Za-z]|O.)?", "", data.decode("utf-8", "ignore"))
            for char in text:
                if char in "\r\n":
                    print()
                    return choose
                if char in "bBиИ" and not choose:
                    choose = True
                    print("\nнажмите enter, чтобы запустить установщик с параметрами выбора ветки ", end="", flush=True)
    finally:
        termios.tcsetattr(fd, termios.TCSADRAIN, old)


def choose_branch(ui, current):
    """из какой ветки клонировать установщик. Esc оставляет как было."""
    ui.title = "ветка установщика"
    sel = 1 if current == "main" else 0
    while True:
        sel = ui.menu("branch", "какой установщик использовать?",
                      ["stable — проверенный", "main — нестабильный, самые новые правки"], sel=sel, esc=True)
        if sel is None:
            return current
        if sel == 0:
            return "stable"
        if ui.menu("branch-warning", "в main попадают непроверенные правки: система может не запуститься или "
                                     "сломаться. код из этой ветки выполняется от root.",
                   ["назад", "да, взять main"], esc=True) == 1:
            return "main"


def animate(job, status, **kw):
    """заставка, пока работает поток job."""
    try:
        play(argparse.Namespace(speed=1.0), ready=lambda: not job.is_alive(), status=status, **kw)
    except SystemExit as e:             # маленький терминал
        print(e)
    while job.is_alive():               # анимацию пропустили через Ctrl+C
        print("\r" + status(), end="", flush=True)
        job.join(0.5)


def main():
    global DEMO, BRANCH
    ap = argparse.ArgumentParser(description="Arven: подключение к сети и запуск установщика.")
    ap.add_argument("--demo", action="store_true", help="ничего не менять и не скачивать")
    opts, rest = ap.parse_known_args()
    DEMO = opts.demo
    if not sys.stdin.isatty():          # запуск через curl | python3
        try:
            fd = os.open("/dev/tty", os.O_RDWR)
        except OSError:
            sys.exit("нет терминала.")
        os.dup2(fd, 0)
    if not DEMO:
        if os.geteuid() != 0:
            sys.exit("запустите от root (или посмотрите с --demo).")
        missing = [c for c in ("git", "iwctl") if not shutil.which(c)]
        if missing:
            sys.exit("не хватает программ: " + ", ".join(missing))
        set_font()
    try:
        choose = wait_enter()
    except (KeyboardInterrupt, termios.error):
        print()
        return
    if choose is None:
        return
    os.makedirs(CACHE, exist_ok=True)

    found, state, error = {}, {}, ""
    try:
        job = threading.Thread(target=startup, args=(found,), daemon=True)
        job.start()
        animate(job, lambda: "проверяю подключение…", only_shimmer=True)
        connected = found.get("online", False)
        while True:
            if not connected:
                ui = UI()
                ui.open()
                try:
                    if not network_menu(ui, error):
                        print_after = "вы в консоли. повторный запуск: python3 get.py"
                        break
                finally:
                    ui.close()
            if choose:                  # сеть уже есть, до клонирования спрашиваем ветку
                ui = UI()
                ui.open()
                try:
                    BRANCH, choose = choose_branch(ui, BRANCH), False
                finally:
                    ui.close()
            state = {"line": "", "ok": False, "error": ""}
            job = threading.Thread(target=clone, args=(state,), daemon=True)
            job.start()
            animate(job, lambda: state["line"])
            if state["ok"]:
                print_after = ""
                break
            connected = False
            error = "клонировать не удалось: %s. подробности: %s" % (state["error"], LOG)
    except KeyboardInterrupt:
        p = state.get("proc")
        if p and p.poll() is None:
            p.kill()
        sys.exit("\nпрервано.")

    if print_after:
        print(print_after)
        return
    if DEMO:
        print("демо: здесь запустился бы %s" % INSTALLER)
        return
    path = os.path.join(DEST, INSTALLER)
    if not os.path.isfile(path):
        sys.exit("репозиторий скачан, но в нём нет %s (%s)." % (INSTALLER, DEST))
    os.chdir(DEST)
    sys.stdout.flush()
    os.execv(sys.executable, [sys.executable, path] + rest)


if __name__ == "__main__":
    main()
