"""сколько сейчас качается: по счётчикам сетевых карт, поэтому видно всё — pacman, git, flatpak, curl."""
import collections
import os
import re
import time

SYS_NET = "/sys/class/net"
WINDOW = 6.0                    # по скольким секундам считаем скорость
SILENT_AFTER = 20               # столько секунд без данных — пишем, что сеть молчит
NOISE = 2048                    # байт в секунду: фоновые пакеты загрузкой не считаем
UNITS = {"B": 1, "KiB": 1024, "MiB": 1024**2, "GiB": 1024**3}


def received(root=SYS_NET):
    """байт принято всеми картами, кроме loopback."""
    total = 0
    try:
        names = os.listdir(root)
    except OSError:
        return 0
    for name in names:
        if name == "lo":
            continue
        try:
            with open(os.path.join(root, name, "statistics", "rx_bytes")) as file:
                total += int(file.read())
        except (OSError, ValueError):
            continue
    return total


def download_size(line):
    """байты из строки pacman «Total Download Size: 5.72 MiB»; None для остальных строк."""
    found = re.match(r"\s*Total Download Size:\s+([\d.]+)\s+(B|KiB|MiB|GiB)", line)
    return int(float(found.group(1)) * UNITS[found.group(2)]) if found else None


def human(size):
    if size >= 1024**3:
        return "%.1f ГБ" % (size / 1024**3)
    if size >= 1024**2:
        return "%.0f МБ" % (size / 1024**2)
    return "%.0f КБ" % (size / 1024)


class Meter:
    def __init__(self, counter=received, clock=time.monotonic):
        self.counter, self.clock = counter, clock
        self.samples = collections.deque()
        self.start(0)

    def start(self, expected):
        """новая загрузка: expected — сколько обещал pacman, 0 — неизвестно."""
        self.expected, self.base, self.moved = expected, self.counter(), self.clock()

    def line(self):
        """строка для экрана. зовётся часто, замеряет раз в полсекунды."""
        now = self.clock()
        if not self.samples or now - self.samples[-1][0] >= .5:
            self.samples.append((now, self.counter()))
            while len(self.samples) > 2 and now - self.samples[1][0] >= WINDOW:
                self.samples.popleft()
        first, last = self.samples[0], self.samples[-1]
        speed = max(0, last[1] - first[1]) / max(last[0] - first[0], .5)
        if speed > NOISE:
            self.moved = now
        got = max(0, last[1] - self.base)
        silent = int(now - self.moved)
        if silent >= SILENT_AFTER:
            text = "сеть молчит %d с" % silent
        else:
            text = "сеть %s/с" % human(speed)
        if self.expected and got < self.expected:
            text += " · скачано %s из %s" % (human(got), human(self.expected))
            if speed > NOISE:
                minutes = int((self.expected - got) / speed / 60) + 1
                text += " · ещё около %d мин" % minutes
        else:
            text += " · принято %s" % human(got)
        return text
