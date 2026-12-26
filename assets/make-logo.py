#!/usr/bin/env python3
"""Рисует логотип Arven: assets/logo.svg, assets/logo.txt и обои с подписью.

Нужен python-pillow. Запускать из корня репозитория.
"""
from pathlib import Path
from PIL import Image, ImageDraw

# Симметричный знак в квадрате 560x340, середина x = 280
OUTER = [(280, 0), (545, 229), (503, 270), (280, 80), (57, 270), (15, 229)]
INNER = [(280, 172), (434, 312), (370, 334), (280, 252), (190, 334), (126, 312)]
# Слово arven линиями, чтобы не зависеть от шрифта (высота букв 80)
WORD = [
    [("arc", 0, 0, 80, 0, 360), ("line", [(80, 0), (80, 80)])],
    [("line", [(132, 80), (132, 0)]), ("arc", 132, 0, 188, 180, 285)],
    [("line", [(200, 0), (236, 78), (272, 0)])],
    [("line", [(308, 40), (388, 40)]), ("arc", 308, 0, 388, 40, 360)],
    [("line", [(428, 80), (428, 0)]), ("arc", 428, 0, 500, 180, 360), ("line", [(500, 36), (500, 80)])],
]
WORD_WIDTH, STROKE = 500, 11


def svg():
    import math
    poly = lambda pts: "M" + " L".join(f"{x} {y}" for x, y in pts) + " Z"
    parts = [f'<path d="{poly(OUTER)}"/>', f'<path d="{poly(INNER)}"/>']
    strokes = []
    for letter in WORD:
        for item in letter:
            if item[0] == "line":
                strokes.append("M" + " L".join(f"{x} {y}" for x, y in item[1]))
                continue
            _, left, top, right, start, end = item
            r = (right - left) / 2
            point = lambda deg: (left + r + r * math.cos(math.radians(deg)), top + r + r * math.sin(math.radians(deg)))
            if end - start == 360:
                strokes.append(f"M{left} {top + r} a{r} {r} 0 1 1 {2 * r} 0 a{r} {r} 0 1 1 {-2 * r} 0")
            else:
                (x1, y1), (x2, y2) = point(start), point(end)
                strokes.append(f"M{x1:.1f} {y1:.1f} A{r} {r} 0 {int(end - start > 180)} 1 {x2:.1f} {y2:.1f}")
    return ('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 560 480">\n'
            f'  <g fill="#D8DEE9">{"".join(parts)}</g>\n'
            f'  <path transform="translate(30 388)" d="{" ".join(strokes)}" fill="none" stroke="#D8DEE9" stroke-width="{STROKE}"/>\n'
            '</svg>\n')


def mark():
    """Знак без слова, для панели."""
    paths = "".join("M" + " L".join(f"{x} {y}" for x, y in shape) + " Z" for shape in (OUTER, INNER))
    return ('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 -98 560 530">'
            f'<path fill="#D8DEE9" d="{paths}"/></svg>\n')


def draw(color, scale):
    """Знак со словом на прозрачном фоне (рисуем крупнее и уменьшаем)."""
    k = scale * 4
    img = Image.new("RGBA", (round(560 * k), round(480 * k)), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    for shape in (OUTER, INNER):
        d.polygon([(x * k, y * k) for x, y in shape], fill=color)
    at = lambda x, y: ((x + 30) * k, (y + 388) * k)
    half = STROKE / 2
    for letter in WORD:
        for item in letter:
            if item[0] == "line":
                d.line([at(x, y) for x, y in item[1]], fill=color, width=round(STROKE * k), joint="curve")
            else:
                _, left, top, right, start, end = item
                size = right - left
                box = [*at(left - half, top - half), *at(right + half, top + size + half)]
                d.arc(box, start, end, fill=color, width=round(STROKE * k))
    return img.resize((round(560 * scale), round(480 * scale)), Image.LANCZOS)


ASCII = """\
             ▄██▄
          ▄██▀  ▀██▄
       ▄██▀        ▀██▄
    ▄██▀     ▄▄▄▄     ▀██▄
 ▄██▀     ▄██▀▀▀▀██▄     ▀██▄
 ▀▀    ▄██▀        ▀██▄    ▀▀
       ▀▀            ▀▀

      a   r   v   e   n
"""


def main():
    Path("assets/logo.svg").write_text(svg(), encoding="utf-8")
    Path("assets/mark.svg").write_text(mark(), encoding="utf-8")
    Path("assets/logo.txt").write_text(ASCII, encoding="utf-8")
    for name, color in (("dusk", (216, 222, 233)), ("hills", (46, 52, 64)), ("paper", (110, 102, 88))):
        wall = Image.open(f"wallpapers/plain/{name}.png").convert("RGBA")
        sign = draw(color + (255,), 0.55)
        # правый нижний угол, выше будущей панели
        wall.alpha_composite(sign, (wall.width - sign.width - 130, wall.height - sign.height - 110))
        wall.convert("RGB").save(f"wallpapers/{name}.png")


if __name__ == "__main__":
    main()
