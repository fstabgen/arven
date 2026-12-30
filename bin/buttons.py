"""кнопки окна для pixdecor: рисуем свои картинки вместо встроенных крестиков.

без сторонних библиотек: фигуры задаются расстоянием до края (отсюда сглаживание),
а png собирается вручную через zlib.
"""
import math
import struct
import zlib

STYLES = ("dots", "rings", "pills")
BUTTONS = ("minimize", "maximize", "restore", "close")
# цвета Nord: жёлтый свернуть, зелёный развернуть, красный закрыть
ACCENT = {"minimize": "#EBCB8B", "maximize": "#A3BE8C", "restore": "#A3BE8C", "close": "#BF616A"}
LIGHT, DARK = "#E5E9F0", "#242933"


def segment(x1, y1, x2, y2, width):
    """отрезок с круглыми концами."""
    def distance(x, y):
        dx, dy = x2 - x1, y2 - y1
        t = max(0.0, min(1.0, ((x - x1) * dx + (y - y1) * dy) / (dx * dx + dy * dy)))
        return math.hypot(x - x1 - t * dx, y - y1 - t * dy) - width / 2
    return distance


def box(cx, cy, w, h, radius):
    """прямоугольник со скруглёнными углами; круг и капсула тоже он."""
    def distance(x, y):
        qx, qy = abs(x - cx) - w / 2 + radius, abs(y - cy) - h / 2 + radius
        return math.hypot(max(qx, 0), max(qy, 0)) + min(max(qx, qy), 0) - radius
    return distance


def outline(shape, width):
    return lambda x, y: abs(shape(x, y)) - width / 2


def glyph(button, c, unit):
    """значок внутри кнопки; unit — половина его стороны."""
    stroke = unit * 0.42
    if button == "close":
        return [segment(c - unit, c - unit, c + unit, c + unit, stroke),
                segment(c - unit, c + unit, c + unit, c - unit, stroke)]
    if button == "minimize":
        return [segment(c - unit, c, c + unit, c, stroke)]
    if button == "maximize":
        return [outline(box(c, c, unit * 2, unit * 2, unit * 0.45), stroke)]
    # restore: два квадрата один за другим
    side, shift = unit * 1.45, unit * 0.3
    front = outline(box(c - shift, c + shift, side, side, unit * 0.3), stroke)
    back = [segment(c - unit * 0.3, c - unit, c + unit, c - unit, stroke),
            segment(c + unit, c - unit, c + unit, c + unit * 0.3, stroke)]
    return [front, *back]


def layers(style, button, hover, size):
    """что и каким цветом рисовать, снизу вверх: (фигура, цвет, непрозрачность)."""
    c, k = size / 2, size / 22
    accent = ACCENT[button]
    if style == "dots":
        # цветная точка, при наведении вырастает и показывает значок
        side = (20 if hover else 12) * k
        result = [(box(c, c, side, side, side / 2), accent, 1.0)]
        if hover:
            result += [(shape, DARK, 0.9) for shape in glyph(button, c, 3.8 * k)]
        return result
    if style == "pills":
        # цветная капсула разворачивается в плитку со значком
        if not hover:
            return [(box(c, c, 16 * k, 6 * k, 3 * k), accent, 1.0)]
        return ([(box(c, c, 20 * k, 18 * k, 6 * k), accent, 1.0)]
                + [(shape, DARK, 0.9) for shape in glyph(button, c, 3.8 * k)])
    # rings: значок на еле заметном круге
    red = hover and button == "close"
    back = (accent, 1.0) if red else (LIGHT, 0.2 if hover else 0.08)
    return ([(box(c, c, 20 * k, 20 * k, 10 * k), *back)]
            + [(shape, "#FFFFFF" if red else LIGHT, 0.95) for shape in glyph(button, c, 3.8 * k)])


def pixels(style, button, hover, size):
    """строки RGBA без предумножения альфы, как ждёт png."""
    parts = [(shape, tuple(int(color[i:i + 2], 16) / 255 for i in (1, 3, 5)), alpha)
             for shape, color, alpha in layers(style, button, hover, size)]
    rows = []
    for row in range(size):
        line = bytearray()
        for column in range(size):
            rgb, total = [0.0, 0.0, 0.0], 0.0
            for shape, color, alpha in parts:
                a = alpha * max(0.0, min(1.0, 0.5 - shape(column + 0.5, row + 0.5)))
                if a:
                    rgb = [color[i] * a + rgb[i] * (1 - a) for i in range(3)]
                    total = a + total * (1 - a)
            line += bytes(round(v / total * 255) if total else 0 for v in rgb) + bytes([round(total * 255)])
        rows.append(bytes(line))
    return rows


def png(style, button, hover, size):
    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
    raw = b"".join(b"\0" + row for row in pixels(style, button, hover, size))
    return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", size, size, 8, 6, 0, 0, 0))
            + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b""))
