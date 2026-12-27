"""тетрис на время установки. здесь только правила, без рисования."""
import random

WIDTH = 10
SHAPES = [["1111"], ["11", "11"], ["010", "111"], ["011", "110"], ["110", "011"],
          ["100", "111"], ["001", "111"]]
TONES = (235, 190, 215, 160, 135, 205, 115)     # оттенки серого для фигур


class Game:
    def __init__(self, height, rand=random, best=0):
        self.h, self.rand, self.best = height, rand, best
        self.restart()

    def restart(self):
        self.board = [[0] * WIDTH for _ in range(self.h)]
        self.score = self.lines = 0
        self.over = self.paused = False
        self.next = self.pick()
        self.spawn()

    def pick(self):
        number = self.rand.randrange(len(SHAPES))
        return SHAPES[number], TONES[number]

    def spawn(self):
        (self.shape, self.tone), self.next = self.next, self.pick()
        self.x, self.y = (WIDTH - len(self.shape[0])) // 2, 0
        self.over = not self.fits(self.shape, self.x, self.y)

    @staticmethod
    def cells(shape, x, y):
        return [(x + i, y + j) for j, row in enumerate(shape) for i, cell in enumerate(row) if cell == "1"]

    def fits(self, shape, x, y):
        return all(0 <= i < WIDTH and 0 <= j < self.h and not self.board[j][i]
                   for i, j in self.cells(shape, x, y))

    def move(self, dx, dy):
        if self.fits(self.shape, self.x + dx, self.y + dy):
            self.x, self.y = self.x + dx, self.y + dy
            return True
        return False

    def rotate(self):
        turned = ["".join(column) for column in zip(*self.shape[::-1])]
        for dx in (0, -1, 1, -2, 2):             # у стенки фигуру чуть сдвигаем
            if self.fits(turned, self.x + dx, self.y):
                self.shape, self.x = turned, self.x + dx
                return

    def down(self):
        if self.over or self.move(0, 1):
            return
        for i, j in self.cells(self.shape, self.x, self.y):
            self.board[j][i] = self.tone
        rest = [row for row in self.board if not all(row)]
        done = self.h - len(rest)
        self.board = [[0] * WIDTH for _ in range(done)] + rest
        self.lines += done
        self.score += (0, 100, 300, 500, 800)[done]
        self.best = max(self.best, self.score)
        self.spawn()

    def ghost(self):
        y = self.y
        while self.fits(self.shape, self.x, y + 1):
            y += 1
        return y

    def drop(self):
        self.y = self.ghost()
        self.down()

    def delay(self):
        """пауза между шагами падения, секунды."""
        return max(0.08, 0.6 - self.lines // 10 * 0.05)

    def key(self, key):
        if self.over:
            if key == "enter":
                self.restart()
        elif key in ("p", "з"):
            self.paused = not self.paused
        elif not self.paused:
            action = {"left": lambda: self.move(-1, 0), "right": lambda: self.move(1, 0),
                      "up": self.rotate, "down": self.down, " ": self.drop}.get(key)
            if action:
                action()
