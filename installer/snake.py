"""змейка, чтобы не скучать во время установки. здесь только правила, без рисования."""
import random

MOVES = {"up": (0, -1), "down": (0, 1), "left": (-1, 0), "right": (1, 0)}


class Snake:
    def __init__(self, width, height, rand=random):
        self.width, self.height, self.rand = width, height, rand
        self.best = 0
        self.restart()

    def restart(self):
        y = self.height // 2
        self.body = [(4, y), (3, y), (2, y)]       # голова первая
        self.way, self.turns = "right", []
        self.score, self.dead = 0, False
        self.place_food()

    def place_food(self):
        free = [(x, y) for x in range(self.width) for y in range(self.height) if (x, y) not in self.body]
        self.food = self.rand.choice(free) if free else None

    def turn(self, way):
        last = self.turns[-1] if self.turns else self.way
        dx, dy = MOVES[way]
        if (dx, dy) != (-MOVES[last][0], -MOVES[last][1]) and way != last and len(self.turns) < 3:
            self.turns.append(way)

    def step(self):
        if self.dead:
            return
        if self.turns:
            self.way = self.turns.pop(0)
        dx, dy = MOVES[self.way]
        head = (self.body[0][0] + dx, self.body[0][1] + dy)
        eats = head == self.food
        rest = self.body if eats else self.body[:-1]
        if not (0 <= head[0] < self.width and 0 <= head[1] < self.height) or head in rest:
            self.dead = True
            return
        self.body = [head] + rest
        if eats:
            self.score += 1
            self.best = max(self.best, self.score)
            self.place_food()
