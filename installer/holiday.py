"""Новогоднее оформление установщика: ёлки из шевронов Arven, гирлянды и снег.

Рисуется только поверх пустых мест вокруг окна, текст установщика не трогает.
В консоли доступны лишь восемь цветов установщика и простые символы.
"""

FULL, STILL, OFF = 0, 1, 2      # всё мигает и падает → замерло → убрано
KEY = "\x05"                    # ctrl+e: такой код приходит с любой раскладкой

GREEN, RED, YELLOW = "6fcf7f", "ef6b73", "e8c45a"
BLUE, PURPLE, CYAN, ORANGE, PINK = "5b9cf5", "b98af0", "4fd0cf", "f0955a", "f07fb5"
LIGHTS = (RED, YELLOW, BLUE, PINK, CYAN, PURPLE, ORANGE)
# (высота, наибольшая половина ширины): берётся самая крупная, что помещается
SIZES = ((25, 19), (19, 14), (14, 11), (9, 7), (7, 4))


def next_mode(mode):
    return (mode + 1) % 3


def tree(height, half):
    """ёлка как {(x от середины, y): (символ, цвет, огонёк ли)}.

    ярусы — вложенные шевроны, как в знаке Arven: светлые плечи, густая тень под ними
    """
    cells = {(0, 0): ("*", YELLOW, False)}
    crown = height - 3                       # звезда сверху и ствол в две строки
    tiers = max(2, round(crown / 6))
    edges = [round(crown * i / tiers) for i in range(tiers + 1)]
    for tier in range(tiers):
        top, bottom = edges[tier] + 1, edges[tier + 1]
        wide = max(2, round(half * (tier + 1.6) / (tiers + 0.6)))
        rows = bottom - top + 1
        for i in range(rows):
            y = top + i
            reach = max(1, round(1 + (wide - 1) * ((i + tier * 0.6) / (rows - 1 + tier * 0.6)) if rows > 1 else wide))
            # снизу по середине вырезан уголок: ярус становится шевроном из знака Arven
            gap = min(reach - 3, round((i - rows * 0.4) * wide / rows)) if i > rows * 0.4 else 0
            for x in range(-reach, reach + 1):
                arm = reach - abs(x)         # расстояние до края яруса
                if abs(x) < gap:
                    continue
                if abs(x) == reach:
                    char = "/" if x < 0 else "\\"
                elif arm <= 2 or abs(x) == gap:
                    char = "▓"               # плечо шеврона
                else:
                    char = "░" if i == rows - 1 else "▒"
                cells[x, y] = (char, GREEN, False)
        # под ярусом — зубцы веток
        hollow = max(0, min(wide - 3, round((rows - 1 - rows * 0.4) * wide / rows)))
        for x in range(-wide, wide + 1):
            if abs(x) >= hollow:
                cells[x, bottom] = ("▀" if x % 3 else "V", GREEN, False)
    # шары и огоньки: раскладка постоянная, без случайных чисел
    spots = sorted(key for key, value in cells.items() if value[0] in "▓▒░")
    for n, (x, y) in enumerate(spots):
        mix = (x * 7 + y * 13 + x * y * 3) % 17
        if mix == 0:
            cells[x, y] = ("o", LIGHTS[(x + y * 3) % len(LIGHTS)], False)
        elif mix in (5, 11) and height > 7:
            cells[x, y] = ("•", LIGHTS[(x * 2 + y) % len(LIGHTS)], True)
    # ствол виден и в вырезе нижнего яруса
    trunk = 0 if half < 6 else 1
    for y in range(height - 1, 0, -1):
        if y < height - 2 and (0, y) in cells:
            break
        for x in range(-trunk, trunk + 1):
            cells[x, y] = ("█", ORANGE, False)
    return cells


def fit(height, width):
    for tall, half in SIZES:
        if tall <= height and half * 2 + 1 <= width:
            return tall, half
    return None


def plant(g, left, bottom, size, beat, window):
    height, half = size
    for (x, y), (char, color, light) in tree(height, half).items():
        if light and beat is not None and (x + y + beat) % 3 == 0:
            color, char = GREEN, "▓"         # огонёк погас
        if x == 0 and y == 0 and beat is not None and beat % 2:
            char = "+"                       # звезда мерцает
        put(g, left + half + x, bottom - height + 1 + y, char, color, window)


def put(g, x, y, char, color, window):
    """только мимо окна и логотипа и только в пустую клетку."""
    wx, wy, ww, wh = window
    if not (0 <= x < g.w and 0 <= y < g.h - 1) or (wx <= x < wx + ww and wy <= y < wy + wh):
        return
    if wy >= 10 and y < wy and (g.w - 60) // 2 <= x < (g.w + 60) // 2:
        return
    if g.c[y][x][0] == " ":
        g.put(x, y, char, color)


def garland(g, row, start, end, beat):
    """провод волной и лампочки на нём."""
    for x in range(max(0, start), min(g.w, end)):
        if x % 6 == 3 and g.c[row + 1][x][0] == " ":
            on = beat is None or (x // 6 + beat) % 3
            g.put(x, row + 1, "•" if on else "o", LIGHTS[(x // 6) % len(LIGHTS)])
        elif x % 6 != 3 and g.c[row][x][0] == " ":
            g.put(x, row, "-" if 1 <= x % 6 <= 5 else ".", GREEN)


def snow(g, window, tick):
    """снежинки летят каждая со своей скоростью; tick = 0 — замерли."""
    height = g.h - 1
    for n in range(g.w * height // 70):
        seed = n * 2654435761 % (1 << 32)
        speed = 1 + seed % 3
        x = (seed // 7 + (tick * speed // 9 + n) % 3 - 1) % g.w
        y = (seed // 977 + tick * speed // 4) % height
        put(g, x, y, ("·", ".", "*")[speed - 1], (115, 190, 235)[speed - 1], window)


def decorate(g, wx, wy, ww, wh, now, mode):
    if mode == OFF:
        return
    moving = mode == FULL
    beat = int(now * 2) if moving else None
    window = (wx, wy, ww, wh)
    big = wy >= 10                       # сверху нарисован логотип 60 клеток шириной
    logo_left = (g.w - 60) // 2 if big else wx
    bottom = g.h - 2
    side = g.w - (wx + ww) - 2           # свободная полоса справа от окна
    size = fit(min(bottom - 2, g.h - 4), side)
    if size and size[0] >= 14:           # широкий экран: большая ёлка и ёлочка слева
        plant(g, wx + ww + 1 + (side - size[1] * 2 - 1) // 2, bottom, size, beat, window)
        small = fit(size[0] - 6, wx - 2)
        if small:
            plant(g, (wx - small[1] * 2 - 1) // 2, bottom, small, beat, window)
    else:                                # узкий: ёлка в углу рядом с логотипом
        corner = fit(min(9, wy - 1), (g.w - 60) // 2 - 1) if big else None
        if corner:
            plant(g, g.w - corner[1] * 2 - 2, wy - 1, corner, beat, window)

    if big and logo_left >= 8:
        garland(g, 0, 0, logo_left, beat)
        garland(g, 0, g.w - logo_left, g.w, beat)

    # гирлянда по рамке окна: только поверх самой линии, надписи не задеваются
    for y in (wy, wy + wh - 1):
        for x in range(wx + 2, wx + ww - 2, 4):
            if g.c[y][x][0] == "─":
                n = (x - wx) // 4 + (y != wy)
                on = beat is None or (n + beat) % 3
                g.put(x, y, "•" if on else "─", LIGHTS[n % len(LIGHTS)] if on else 80)

    snow(g, window, int(now * 4) if moving else 0)
