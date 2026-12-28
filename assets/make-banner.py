#!/usr/bin/env python3
"""Рисует assets/banner.txt: большой знак и слово arven для консоли. Нужен python-pillow."""
import runpy
from pathlib import Path
from PIL import Image, ImageDraw

here = Path(__file__).resolve().parent
logo = runpy.run_path(str(here / "make-logo.py"), run_name="banner")


def blocks(image, width):
    """Картинка в полублоки: в одном знакоместе две точки по высоте."""
    height = max(2, round(image.height * width / image.width / 2) * 2)
    small = image.resize((width, height), Image.LANCZOS).point(lambda v: 255 if v > 100 else 0)
    rows = []
    for y in range(0, height, 2):
        rows.append("".join(" ▀▄█"[(small.getpixel((x, y)) > 0) + 2 * (small.getpixel((x, y + 1)) > 0)]
                            for x in range(width)).rstrip())
    return [row for row in rows if row]


mark = Image.new("L", (560, 380), 0)
draw = ImageDraw.Draw(mark)
draw.polygon(logo["OUTER"], fill=255)
draw.polygon(logo["INNER"], fill=255)

stroke = 17
word = Image.new("L", (logo["WORD_WIDTH"] + 2 * stroke, 80 + 2 * stroke), 0)
draw = ImageDraw.Draw(word)
for letter in logo["WORD"]:
    for item in letter:
        if item[0] == "line":
            points = [(x + stroke, y + stroke) for x, y in item[1]]
            draw.line(points, fill=255, width=stroke, joint="curve")
        else:
            _, left, top, right, start, end = item
            size = right - left
            half = stroke / 2
            draw.arc([left + stroke - half, top + stroke - half, left + stroke + size + half,
                      top + stroke + size + half], start, end, fill=255, width=stroke)

WIDTH = 60
lines = blocks(mark, 44)
lines = [" " * ((WIDTH - 44) // 2) + line for line in lines] + [""] + blocks(word, WIDTH)
(here / "banner.txt").write_text("\n".join(lines) + "\n", encoding="utf-8")
