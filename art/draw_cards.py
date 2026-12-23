"""Draws every card into web/static/art. Run: python3 art/draw_cards.py

Each function below is one drawing, based on Isabella's sketches. Change a
colour or a shape here, rerun, and only that card changes.
"""
import math
import pathlib
import random
from pen import *

# Five panel colours, by what the card does, so a hand can be read at a glance.
HURT, LIFE, TAKE, TRICK, EQUIP = "#d8806a", "#a9bf9f", "#e3b862", "#8f9fb3", "#dda79b"

CARDS = {}


def card(code, bg):
    def add(f):
        a = Art(bg, len(CARDS) + 1)
        f(a)
        CARDS[code] = a.svg()
        return f
    return add


# ---------------------------------------------------------------- attacks

def sword(a, blade=STEEL, grip=BROWN):
    a.shape(box(-8, 46, 16, 42, 5), grip)
    a.dashes((-7, 60, 7, 56), (-7, 74, 7, 70), w=3.4)
    a.shape(oval(0, 94, 12), YELLOW)
    a.shape(poly((-18, 36), (-18, -84), (0, -112), (18, -84), (18, 36)), blade)
    a.dashes((0, -84, 0, 18), w=3.4)
    a.shape(box(-42, 32, 84, 17, 8), YELLOW)


def knife(a):
    a.shape("M-16 26 L-16 -104 C14 -92 24 -40 20 26 Z", STEEL)
    a.dashes((-5, -66, -5, -10), w=3.4)
    a.shape(box(-19, 24, 42, 80, 12), SLATE)
    a.dot(2, 46, 4), a.dot(2, 80, 4)


def bomb(a, x, y, r, face="mad"):
    a.shape(box(x + r*.3, y - r*1.12, r*.55, r*.4, 4), SLATE)
    a.shape(oval(x, y, r), NAVY)
    a.line(smooth((x-r*.62, y-r*.2), (x-r*.5, y-r*.5), (x-r*.2, y-r*.68), close=False), 5, WHITE)
    if face:
        a.face(x, y+2, r*.33, face, 5, WHITE)


@card("2S", HURT)
def _(a):
    with a.at(158, 140, 42): sword(a)
    a.hit(76, 170), a.spark(252, 214), a.star(40, 104, 12), a.dot(112, 40), a.dot(212, 242, 4)


@card("3S", HURT)
def _(a):
    with a.at(150, 142, 34):
        a.shape(box(-22, -88, 18, 46, 5), SLATE)
        a.shape(box(-10, -104, 20, 212, 8), BROWN)
        a.shape("M8 -92 C28 -88 44 -100 60 -116 C90 -82 90 -46 60 -12 C44 -28 28 -40 8 -36 Z", STEEL)
        a.line(smooth((58, -98), (72, -64), (58, -30), close=False), 3.4)
        a.dashes((-4, 60, 4, 60), (-4, 74, 4, 74), (-4, 88, 4, 88), w=3.4)
    a.hit(68, 146), a.star(222, 226), a.spark(108, 48, 11), a.dot(260, 180)


@card("4S", HURT)
def _(a):
    a.line(smooth((138, 28), (146, 18), (138, 6), close=False)), a.line(smooth((164, 32), (172, 20), (164, 8), close=False))
    flask = "M132 62 L132 100 C92 112 78 146 82 176 C88 220 120 238 150 238 C180 238 212 220 218 176 C222 146 208 112 168 100 L168 62 Z"
    a.shape(flask, STEEL)
    with a.inside(flask):
        a.fill(smooth((60, 140), (105, 130), (150, 142), (195, 130), (240, 142), (240, 260), (60, 260)), PURPLE)
        a.dot(108, 154, 6, GREY), a.dot(196, 158, 5, GREY)
    a.line(flask, 5)
    a.shape(box(126, 40, 48, 26, 6), TAN)
    a.shape("M150 148 C122 148 112 168 116 186 C119 198 128 199 130 204 L130 216 L170 216 L170 204 C172 199 181 198 184 186 C188 168 178 148 150 148 Z", WHITE, 4.5)
    for s in (-1, 1): a.fill(oval(150+s*15, 180, 9, 10), INK)
    a.fill(poly((150, 190), (145, 200), (155, 200)), INK), a.dashes((144, 208, 144, 215), (156, 208, 156, 215), w=3)
    a.hit(246, 100), a.spark(48, 206), a.star(252, 220, 12), a.dot(54, 112)


@card("5S", HURT)
def _(a):
    with a.at(160, 142, 40): knife(a)
    a.hit(82, 126), a.star(244, 204), a.spark(196, 236, 10), a.dashes((236, 28, 246, 16), (256, 44, 270, 38)), a.dot(44, 186)


@card("6S", HURT)
def _(a):
    with a.at(-7, 2, 0):
        a.shape("M148 96 C134 54 76 54 68 104 C64 152 108 192 144 230 L152 186 L132 158 L156 130 Z", RED)
        a.line(smooth((88, 106), (94, 90), (108, 82), close=False), 5, WHITE)
        a.face(104, 128, 12, "sad")
    with a.at(9, -2, 0):
        a.shape("M160 92 C176 50 234 56 238 108 C240 154 196 194 156 230 L166 186 L146 158 L170 130 Z", RED)
        a.face(202, 126, 12, "sad")
    a.shape("M82 160 C74 172 72 182 80 186 C90 186 90 174 82 160 Z", BLUE, 3.6, False)
    a.hit(244, 208), a.dot(48, 214), a.spark(118, 34, 10), a.dashes((150, 44, 154, 60), (170, 40, 168, 54))


@card("7S", HURT)
def _(a):
    a.dashes((150, -10, 150, 96))
    for s in (-1, 1):
        for y0, x1, y1, x2, y2 in ((130, 82, 96, 100, 128), (146, 96, 132, 116, 170), (162, 92, 170, 104, 208), (176, 74, 200, 80, 238)):
            a.line(smooth((150+s*44, y0), (150+s*x1, y1), (150+s*x2, y2), close=False), 6)
    a.shape(bumps(150, 156, 60, 56, 15, .07), CHARCOAL)
    for s in (-1, 1):
        a.shape(oval(150+s*21, 146, 17), WHITE, 4, False), a.fill(oval(150+s*17, 149, 7.5), INK), a.fill(oval(150+s*15, 146, 2.5), WHITE)
        a.fill(oval(150+s*41, 170, 8, 5), PINK)
    a.line(smooth((142, 174), (150, 180), (158, 174), close=False), 4, WHITE)
    a.shape(poly((151, 178), (158, 177), (155, 186)), WHITE, 2.5, False)
    a.hit(244, 62), a.star(50, 98, 11), a.dot(204, 34)


@card("8S", HURT)
def _(a):
    a.line(smooth((166, 90), (186, 60), (214, 74), (208, 100), (190, 92), (206, 58), (238, 56), close=False), 10)
    a.line(smooth((166, 90), (186, 60), (214, 74), (208, 100), (190, 92), (206, 58), (238, 56), close=False), 4, TAN)
    bomb(a, 134, 166, 68)
    a.star(246, 54, 21, ORANGE), a.star(246, 54, 10)
    a.hit(236, 178), a.spark(50, 106, 11), a.dot(228, 238), a.dot(118, 48, 4)


@card("9S", HURT)
def _(a):
    a.shape(oval(150, 146, 96), YELLOW)
    for k in range(3):
        t = math.radians(-90 + 120 * k)
        arc = lambda r, s: [(150+r*math.cos(t+s*q), 146+r*math.sin(t+s*q)) for q in (-.52, -.26, 0, .26, .52)]
        out, inn = arc(80, 1), arc(32, -1)
        a.fill(smooth(*out, close=False).replace(" Z", "") + " L" + " L".join(f"{x} {y}" for x, y in inn) + " Z", INK)
    a.shape(oval(150, 146, 23), WHITE, 4, False), a.face(150, 142, 8, "smile", 3, cheeks=False)
    a.hit(250, 62), a.dashes((36, 100, 22, 90), (32, 196, 18, 204), (262, 206, 276, 216)), a.spark(262, 244, 10)


@card("10S", HURT)
def _(a):
    def germ(x, y, r, n, color, mood, g):
        for i in range(n):
            t = i * 2 * math.pi / n + .3
            a.dashes((x+r*.9*math.cos(t), y+r*.9*math.sin(t), x+r*1.28*math.cos(t), y+r*1.28*math.sin(t)), w=8 if r > 30 else 5)
            a.shape(oval(x+r*1.34*math.cos(t), y+r*1.34*math.sin(t), r*.15 + 2), color, 4, False)
        a.shape(oval(x, y, r), color)
        a.face(x, y-2, g, mood, 4.6 if r > 30 else 3, cheeks=r > 30)
    germ(158, 148, 62, 11, GREEN, "mad", 19), germ(62, 200, 23, 8, GREEN, "w", 8), germ(240, 60, 20, 8, GREEN, "o", 7)
    a.dot(108, 178, 6, FOREST), a.dot(196, 182, 5, FOREST), a.dot(178, 112, 6, FOREST)
    a.hit(250, 222), a.dot(108, 40)


# ---------------------------------------------------------------- blocks

@card("2H", LIFE)
def _(a):
    for s in (-1, 1): a.line(smooth((150+s*70, 124), (150+s*118, 116), (150+s*116, 180), (150+s*66, 186), close=False), 6)
    for s in (-1, 1): a.fill(oval(150+s*32, 76, 7, 8), INK), a.fill(oval(150+s*56, 92, 11, 7), PINK)
    a.shape(smooth((150, 98), (196, 116), (226, 126), (222, 176), (186, 212), (150, 220), (114, 212), (78, 176), (74, 126), (104, 116)), WHITE)
    a.line(smooth((104, 142), (150, 134), (196, 142), close=False)), a.line(smooth((106, 164), (150, 158), (194, 164), close=False)), a.line(smooth((114, 186), (150, 182), (186, 186), close=False))
    a.spark(252, 46), a.star(46, 226, 12), a.dot(254, 224), a.dot(112, 34, 4)


@card("3H", LIFE)
def _(a):
    a.shape(poly((66, 112), (122, 58), (238, 58), (184, 112)), CREAM, shade=False)
    a.shape(poly((184, 112), (238, 58), (238, 172), (184, 230)), "#c49a69", shade=False)
    a.shape(poly((66, 112), (184, 112), (184, 230), (66, 230)), TAN)
    a.face(125, 164, 24, "w", 5.6)
    with a.at(211, 140, -40, .7): a.face(0, 0, 13, "o", cheeks=False)
    with a.at(152, 82, 0, .7): a.face(0, 0, 16, "smile", cheeks=False)
    a.spark(262, 226), a.dot(38, 130), a.star(270, 42, 10), a.dot(214, 32, 4)


SHIELD = "M150 34 C176 56 208 62 232 60 C240 132 212 204 150 240 C88 204 60 132 68 60 C92 62 124 56 150 34 Z"


@card("4H", LIFE)
def _(a):
    a.shape(SHIELD, BROWN)
    with a.at(150, 134, 0, .8), a.at(-150, -134):
        with a.inside(SHIELD):
            a.fill(SHIELD, YELLOW)
            for k in range(-2, 6): a.fill(poly((k*62-30, 260), (k*62+2, 260), (k*62+182, 10), (k*62+150, 10)), RED)
        a.line(SHIELD, 5)
    for x, y in ((92, 76), (208, 76), (150, 52), (150, 224)): a.dot(x, y, 4)
    a.line(smooth((104, 100), (104, 130), (112, 156), close=False), 6, WHITE)
    a.spark(262, 110), a.star(40, 200, 12), a.spark(250, 226, 10), a.dot(42, 120)


@card("5H", LIFE)
def _(a):
    a.shape("M70 116 C64 14 236 14 230 116 C214 78 86 78 70 116 Z", RED)
    a.dashes((102, 50, 110, 80), (134, 36, 138, 70), (166, 36, 162, 70), (198, 50, 190, 80), w=4)
    a.shape("M86 222 C78 168 78 86 150 84 C222 86 222 168 214 222 C200 236 178 232 166 222 L164 176 L136 176 L134 222 C122 232 100 236 86 222 Z", GREY)
    for s in (-1, 1):
        a.shape(smooth((150+s*14, 156), (150+s*34, 138), (150+s*54, 146), (150+s*40, 164)), INK, 4, False), a.fill(oval(150+s*34, 152, 5), WHITE)
    a.line(smooth((104, 118), (120, 102), (142, 98), close=False), 5, WHITE)
    a.dot(100, 206, 4), a.dot(200, 206, 4)
    a.spark(258, 196), a.star(42, 178, 12), a.dot(262, 48), a.dot(48, 238, 4)


# ---------------------------------------------------------------- heals

@card("6H", LIFE)
def _(a):
    roll = ("M54 214 C28 202 32 166 52 150 C50 122 76 98 104 94 C110 58 190 58 196 94 C224 98 250 122 248 150 "
            "C268 166 272 202 246 214 C228 214 222 196 214 182 C206 168 196 162 184 158 C172 163 128 163 116 158 "
            "C104 162 94 168 86 182 C78 196 72 214 54 214 Z")
    a.shape(roll, TAN)
    with a.inside(roll):  # baked stripes
        for s in (-1, 1):
            a.line(f"M{150+s*62} 88 C{150+s*76} 112 {150+s*66} 140 {150+s*52} 168", 11, ORANGE)
            a.line(f"M{150+s*110} 138 C{150+s*100} 152 {150+s*84} 164 {150+s*72} 192", 11, ORANGE)
            a.line(f"M{150+s*124} 178 C{150+s*112} 184 {150+s*98} 194 {150+s*88} 212", 7, ORANGE)
    for s in (-1, 1):
        a.line(f"M{150+s*46} 94 C{150+s*58} 116 {150+s*50} 140 {150+s*34} 158")
        a.line(f"M{150+s*98} 150 C{150+s*86} 156 {150+s*72} 166 {150+s*64} 182")
    a.line("M122 88 C130 80 142 76 154 76", 5, CREAM)
    a.face(150, 114, 17)
    a.plus(238, 56, -1), a.heart(150, 206, 13), a.heart(178, 226, 8), a.dot(98, 46, 4), a.spark(268, 118, 10), a.spark(40, 118, 9)


@card("7H", LIFE)
def _(a):
    tail = "M222 176 C258 186 282 160 272 130 C266 112 246 108 238 120"
    a.line(tail, 27), a.line(tail, 17, CREAM), a.line("M273 138 C270 112 246 108 238 120", 17, ORANGE)
    for x in (112, 142, 192, 220): a.shape(box(x-13, 194, 26, 34, 12), CREAM)
    body = "M84 128 C104 104 140 100 172 100 C218 100 242 126 242 160 C242 196 216 212 168 212 C120 212 84 206 80 176 Z"
    a.shape(body, CREAM)
    with a.inside(body): a.fill(oval(190, 102, 34, 27), ORANGE), a.fill(oval(238, 186, 30, 24), BROWN)
    a.line(body, 5)
    for s in (-1, 1):
        a.shape(f"M{92+s*42} 110 C{92+s*44} 88 {92+s*42} 72 {92+s*38} 62 C{92+s*26} 64 {92+s*12} 74 {92+s*4} 88 Z", ORANGE if s > 0 else CREAM)
        a.fill(f"M{92+s*34} 96 C{92+s*36} 86 {92+s*36} 80 {92+s*34} 74 C{92+s*28} 76 {92+s*22} 80 {92+s*18} 86 Z", PINK)
    head = oval(92, 128, 52, 44)
    a.shape(head, CREAM)
    with a.inside(head): a.fill(oval(130, 92, 34, 28), ORANGE)
    a.line(head, 5), a.face(92, 128, 21, "w", 5.2)
    a.dashes((36, 124, 52, 128), (36, 142, 52, 140), (132, 128, 148, 124), (132, 140, 148, 142), w=3)
    a.plus(196, 56, -1), a.heart(250, 56, 12), a.heart(272, 82, 8), a.spark(36, 214, 11), a.dot(30, 90, 4)


@card("8H", LIFE)
def _(a):
    def pear(k, y=0):
        f = lambda *v: " ".join(f"{n*k + (y if i % 2 else 0)}" for i, n in enumerate(v))
        return (f"M{f(0, -106)} C{f(30, -106, 42, -82, 47, -52)} C{f(53, -18, 82, 2, 82, 42)} C{f(82, 82, 46, 106, 0, 106)} "
                f"C{f(-46, 106, -82, 82, -82, 42)} C{f(-82, 2, -53, -18, -47, -52)} C{f(-42, -82, -30, -106, 0, -106)} Z")
    with a.at(152, 142, 14):
        a.shape(pear(1), FOREST)
        a.shape(pear(.82, 2), "#d9d9a0", 4, False)
        a.shape(oval(0, 50, 34), BROWN), a.line("M-20 42 C-17 32 -10 27 -1 26", 5, TAN)
        a.face(0, -28, 15, "smile")
    a.plus(54, 112, 1), a.heart(258, 200, 13), a.heart(240, 230, 8), a.spark(256, 58, 11), a.dot(46, 222)


@card("9H", LIFE)
def _(a):
    a.shape(bumps(146, 176, 88, 44, 13, .08), WHITE)
    a.face(146, 178, 20), a.dashes((80, 170, 88, 174), (204, 190, 210, 184), (92, 202, 98, 198), w=3.4)
    a.shape("M222 108 C240 108 252 84 270 80 C282 80 278 104 262 116 C280 118 290 134 278 140 C262 146 240 140 222 136 Z", RED)
    top = "M52 146 C48 96 98 70 148 70 C202 70 240 98 240 140 C240 150 230 152 218 148 C176 136 116 140 74 154 C62 158 53 156 52 146 Z"
    a.shape(top, ORANGE)
    with a.inside(top):
        for x in (88, 126, 164, 202): a.line(smooth((x+14, 62), (x-4, 104), (x+8, 160), close=False), 9, CREAM)
    a.line(top, 5)
    a.plus(236, 40, -1), a.heart(48, 226, 12), a.heart(250, 214, 9), a.dot(120, 40, 4), a.spark(30, 176, 9)


@card("10H", LIFE)
def _(a):
    a.line(smooth((102, 138), (76, 128), (62, 104), close=False), 6), a.line(smooth((198, 138), (224, 128), (238, 104), close=False), 6)
    for r in (-34, 34, 0): a.leaf(150, 78, r, 1.35, GREEN)
    a.shape(smooth((150, 64), (184, 78), (200, 122), (188, 180), (164, 230), (150, 242), (136, 230), (112, 180), (100, 122), (116, 78)), ORANGE)
    a.dashes((104, 108, 126, 112), (178, 98, 196, 94), (112, 178, 130, 176), (166, 198, 180, 196))
    a.face(150, 138, 18)
    a.plus(246, 62, -1), a.heart(56, 196, 13), a.heart(238, 204, 10), a.spark(80, 234, 10), a.dot(262, 150)


# ---------------------------------------------------------------- break

@card("JS", TAKE)
def _(a):
    a.shape(box(84, 28, 132, 222, 6), CHARCOAL)
    a.shape("M96 40 L204 40 L204 104 L182 118 L190 138 L160 150 L172 176 L204 170 L204 250 L96 250 L96 180 L120 168 L110 146 L132 132 L118 110 L96 116 Z", BROWN)
    a.dashes((112, 56, 188, 56), (112, 56, 112, 90), (188, 56, 188, 92), (112, 234, 188, 234), (112, 234, 112, 196), (188, 234, 188, 192), w=3.6)
    a.dot(186, 206, 7, YELLOW)
    with a.at(248, 150, 24): a.shape(poly((-14, -30), (12, -34), (16, 24), (2, 32), (-12, 22)), BROWN)
    with a.at(48, 196, -30): a.shape(poly((-10, -24), (12, -20), (8, 22), (-12, 18)), BROWN)
    a.dashes((232, 96, 246, 84), (240, 206, 254, 216), (62, 142, 50, 130)), a.spark(256, 48), a.dot(42, 110), a.dot(262, 236, 4)


@card("JC", TAKE)
def _(a):
    a.shape(box(62, 48, 176, 170, 4), WHITE), a.shape(box(76, 62, 148, 142, 2), STEEL, 4, False)
    a.dashes((92, 100, 116, 76), (188, 192, 212, 168), w=4, color=WHITE)
    a.shape(smooth((150, 74), (168, 88), (164, 106), (200, 98), (206, 112), (170, 130), (172, 152), (190, 184), (174, 192), (150, 164), (126, 192), (110, 184), (128, 152), (130, 130), (94, 112), (100, 98), (136, 106), (132, 88)), INK, 4, False)
    a.dashes((84, 140, 116, 134), (100, 156, 118, 138), (186, 82, 198, 66), (184, 146, 214, 154), (196, 150, 206, 136), (104, 74, 116, 92), w=3)
    for s in (-1, 1):
        a.shape(smooth((150+s*62, 40), (150+s*78, 90), (150+s*76, 140), (150+s*96, 196), (150+s*98, 226), (150+s*126, 228), (150+s*124, 120), (150+s*118, 38)), PINK)
        a.line(smooth((150+s*92, 50), (150+s*100, 110), (150+s*102, 160), close=False), 3.4)
    a.shape(box(34, 26, 232, 18, 8), BROWN), a.shape(box(54, 216, 192, 18, 5), CREAM)
    a.shape(poly((110, 250), (126, 238), (130, 254)), STEEL, 3.6, False), a.shape(poly((184, 242), (200, 248), (186, 258)), STEEL, 3.6, False)


@card("JH", TAKE)
def _(a):
    with a.at(138, 154, -32):
        a.shape("M-96 -48 L62 -48 L50 -30 L68 -14 L52 4 L70 20 L56 34 L64 48 L-96 48 Z", GREEN)
        a.line("M46 -36 L-84 -36 L-84 36 L46 36", 3.4)
        a.shape(oval(-14, 0, 25), CREAM, 4, False)
        a.line(smooth((-6, -11), (-17, -13), (-22, -5), (-6, 5), (-11, 13), (-22, 11), close=False), 4), a.dashes((-14, -18, -14, 18), w=3.4)
    with a.at(236, 82, -14): a.shape("M-20 -30 L20 -26 L18 26 L-14 32 L-22 16 L-8 4 L-24 -10 Z", GREEN)
    a.dashes((190, 60, 184, 44), (212, 146, 230, 150), (212, 34, 214, 18)), a.star(54, 98, 12), a.spark(240, 214), a.dot(268, 142), a.dot(118, 48, 4)


@card("JD", TAKE)
def _(a):
    a.line(smooth((192, 214), (226, 206), (222, 176), close=False), 19), a.line(smooth((192, 214), (226, 206), (222, 176), close=False), 9, CREAM)
    body = smooth((150, 128), (184, 144), (200, 196), (192, 238), (150, 242), (110, 238), (102, 196), (116, 144))
    a.shape(body, CREAM)
    a.shape(box(114, 196, 30, 48, 13), CREAM), a.shape(box(156, 196, 30, 48, 13), CREAM)
    head = smooth((150, 40), (194, 50), (212, 92), (194, 134), (150, 144), (106, 134), (88, 92), (106, 50))
    a.shape(head, CREAM)
    with a.inside(head): a.fill(oval(108, 78, 38, 42), BROWN)
    a.line(head, 5)
    a.shape(smooth((108, 48), (84, 56), (70, 100), (86, 122), (104, 92)), BROWN), a.shape(smooth((192, 48), (216, 56), (230, 100), (214, 122), (196, 92)), TAN)
    a.face(150, 94, 23, "w", 5.6), a.fill(oval(150, 99, 6, 4.5), INK)
    for x, r in ((42, -24), (256, 20)):
        with a.at(x, 222, r):
            a.shape("M-20 -6 C-30 -18 -8 -20 -8 -8 L14 -8 L8 0 L16 8 L-8 8 C-8 20 -30 18 -20 6 Z" if x < 100 else "M20 -6 C30 -18 8 -20 8 -8 L-14 -8 L-20 0 L-12 8 L8 8 C8 20 30 18 20 6 Z", WHITE, 4, False)
    a.spark(258, 58), a.dot(42, 150)


# ---------------------------------------------------------------- steal

@card("QS", TAKE)
def _(a):
    a.shape("M116 58 C104 34 130 40 138 46 C146 28 160 32 162 46 C174 34 196 38 184 60 L176 84 L124 84 Z", TAN)
    a.shape(smooth((150, 82), (190, 98), (228, 158), (222, 220), (150, 238), (78, 220), (72, 158), (110, 98)), TAN)
    a.shape(box(116, 74, 68, 17, 8), RED)
    a.line(smooth((170, 136), (150, 126), (132, 138), (150, 160), (168, 178), (150, 194), (130, 184), close=False), 7), a.dashes((150, 114, 150, 206), w=6)
    for k in range(4): a.shape(oval(58, 234 - k*14, 29, 11), YELLOW, 4.4, False)
    a.shape(oval(238, 234, 29, 12), YELLOW, 4.4, False), a.shape(oval(232, 220, 29, 12), YELLOW, 4.4, False)
    a.spark(252, 74), a.spark(52, 146, 10), a.dot(262, 160), a.star(224, 36, 11, CREAM)


@card("QC", TAKE)
def _(a):
    a.line(smooth((206, 206), (246, 212), (252, 172), (236, 144), close=False), 7), a.line(smooth((206, 206), (246, 212), (252, 172), (236, 144), close=False), 2.5, PINK)
    for s in (-1, 1): a.shape(oval(150+s*58, 74, 36), GREY), a.shape(oval(150+s*58, 76, 21), PINK, 3.6, False)
    a.shape(smooth((150, 66), (196, 86), (218, 150), (212, 216), (150, 238), (88, 216), (82, 150), (104, 86)), GREY)
    a.face(150, 118, 24, "w", 5.6), a.shape(oval(150, 122, 7, 5), PINK, 3, False)
    a.dashes((92, 122, 70, 116), (92, 132, 70, 136), (208, 122, 230, 116), (208, 132, 230, 136), w=3)
    a.shape(poly((112, 198), (184, 166), (190, 200)), YELLOW), a.dot(154, 190, 5, ORANGE), a.dot(174, 188, 4, ORANGE)
    for s in (-1, 1): a.shape(oval(150+s*38, 194, 13, 11), GREY, 4.4, False)
    a.spark(44, 206), a.star(262, 40, 11, CREAM), a.dot(46, 142)


@card("QH", TAKE)
def _(a):
    tail = "M194 224 C250 236 276 186 256 140 C244 120 222 132 226 152 C230 180 214 190 190 194 Z"
    a.shape(tail, GREY)
    with a.inside(tail): a.line(smooth((214, 180), (230, 236), close=False), 13), a.line(smooth((222, 172), (268, 204), close=False), 13), a.line(smooth((218, 150), (276, 158), close=False), 13)
    a.line(tail, 5)
    a.shape(smooth((150, 118), (196, 144), (210, 200), (196, 242), (150, 246), (104, 242), (90, 200), (104, 144)), GREY), a.shape(oval(150, 204, 34, 36), CREAM, 4, False)
    for s in (-1, 1): a.shape(oval(150+s*46, 48, 19), GREY), a.fill(oval(150+s*46, 50, 9), INK)
    head = smooth((150, 40), (192, 50), (222, 98), (190, 134), (150, 142), (110, 134), (78, 98), (108, 50))
    a.shape(head, GREY)
    with a.inside(head):
        a.fill(oval(150, 128, 44, 28), WHITE), a.fill(poly((140, 34), (160, 34), (154, 78), (146, 78)), SLATE)
        for s in (-1, 1): a.fill(oval(150+s*34, 98, 31, 18, s*24), INK)
    a.line(head, 5)
    for s in (-1, 1): a.fill(oval(150+s*26, 94, 6.5), WHITE), a.fill(oval(150+s*25, 95, 3), INK)
    a.fill(oval(150, 110, 7, 5), INK), a.line(smooth((142, 121), (146, 124), (150, 120), (154, 124), (158, 121), close=False), 3.4)
    for s in (-1, 1): a.shape(poly((150, 154), (150+s*27, 142), (150+s*27, 168)), RED, 4.4, False)
    a.shape(oval(150, 155, 7), RED, 4, False)
    a.star(50, 170, 13, CREAM), a.spark(262, 66), a.dot(56, 230)


@card("QD", TAKE)
def _(a):
    with a.at(196, 158, 14):
        a.shape(box(-38, -52, 76, 104, 9), WHITE), a.shape(box(-27, -41, 54, 82, 4), RED, 3.6, False), a.heart(0, 0, 17)
    a.shape(poly((-10, 118), (56, 100), (64, 158), (-10, 176)), NAVY), a.dashes((26, 108, 34, 166), w=6, color=WHITE), a.shape(poly((52, 94), (70, 90), (80, 158), (62, 164)), YELLOW)
    hook = smooth((74, 126), (112, 108), (156, 112), (178, 148), (160, 184), (124, 176), close=False)
    a.line(hook, 21), a.line(hook, 11, STEEL)
    a.dashes((226, 82, 238, 66), (252, 108, 268, 100), (206, 78, 208, 60)), a.spark(112, 48), a.star(56, 226, 13, CREAM), a.spark(262, 230, 10), a.dot(120, 232)


# ---------------------------------------------------------------- Henry VIII

def henry(a, tilt, left, right):
    """The king himself holds up the scales."""
    t = math.radians(tilt)
    lx, ly, rx, ry = 150-88*math.cos(t), 74-88*math.sin(t), 150+88*math.cos(t), 74+88*math.sin(t)
    a.shape(box(144, 66, 12, 66, 3), YELLOW)
    a.line(poly((lx, ly), (rx, ry), close=False), 13), a.line(poly((lx, ly), (rx, ry), close=False), 5, YELLOW)
    a.shape(oval(150, 72, 10), YELLOW, 4.4, False)
    a.shape("M84 280 C86 238 112 226 150 226 C188 226 214 238 216 280 Z", RED)
    a.shape(bumps(150, 232, 40, 12, 10, .14), WHITE, 4, False)
    a.shape(smooth((150, 138), (192, 156), (198, 194), (178, 232), (150, 244), (122, 232), (102, 194), (108, 156)), SKIN)
    a.shape("M102 186 C112 204 124 196 134 200 C144 194 156 194 166 200 C176 196 188 204 198 186 C200 224 178 250 150 250 C122 250 100 224 102 186 Z", ORANGE, 4.4)
    for s in (-1, 1): a.fill(oval(150+s*19, 180, 4.6, 5.2), INK), a.fill(oval(150+s*32, 190, 7, 4.5), PINK)
    a.line(smooth((142, 212), (150, 216), (158, 212), close=False), 4), a.dashes((121, 169, 137, 170), (179, 169, 163, 170), w=4)
    a.shape(smooth((96, 160), (104, 140), (150, 126), (196, 140), (204, 160), (150, 154)), PURPLE)
    a.shape("M116 140 C98 132 84 138 74 154 C88 160 108 158 122 148 Z", WHITE, 4, False)
    for x, y, load in ((lx, ly, left), (rx, ry, right)):
        a.line(poly((x-27, y+50), (x, y), (x+27, y+50), close=False), 3.4)
        load(x, y+50)
        a.shape(f"M{x-34} {y+50} C{x-28} {y+68} {x+28} {y+68} {x+34} {y+50} Z", YELLOW, 4.4)


BIG_HEART = lambda a: lambda x, y: a.heart(x, y-14, 17)


@card("KS", TRICK)
def _(a):
    henry(a, 0, BIG_HEART(a), lambda x, y: a.hit(x, y-18, 23, "-2")), a.dot(44, 208), a.spark(258, 206)


@card("KC", TRICK)
def _(a):
    henry(a, -11, lambda x, y: bomb(a, x, y-17, 18, None), BIG_HEART(a)), a.spark(256, 212), a.star(40, 218, 11)


@card("KH", TRICK)
def _(a):
    henry(a, 11, lambda x, y: bomb(a, x, y-17, 18, None), BIG_HEART(a)), a.star(256, 222, 11), a.spark(42, 212)


@card("KD", TRICK)
def _(a):
    def tag(text, color):
        def put(x, y): a.shape(oval(x, y-16, 24, 19), WHITE, 4, False), a.digit(x, y-16, text, color, .85)
        return put
    henry(a, 0, tag("-2", RED), tag("+1", FOREST)), a.spark(44, 214), a.dot(256, 212), a.star(268, 176, 10)


# ---------------------------------------------------------------- equips

@card("AS", EQUIP)
def _(a):
    with a.at(112, 156, -24): a.shape("M-44 -32 C-66 -14 -66 14 -44 32 L64 24 L64 -24 Z", SLATE), a.shape(box(56, -31, 20, 62, 7), GREY), a.fill(oval(-46, 0, 1), INK)
    a.shape(poly((58, 176), (142, 176), (164, 234), (44, 234)), BROWN)
    a.shape(oval(96, 206, 37), TAN), a.shape(oval(96, 206, 10), YELLOW, 4, False)
    for k in range(6):
        t = k*math.pi/3; a.dashes((96+13*math.cos(t), 206+13*math.sin(t), 96+32*math.cos(t), 206+32*math.sin(t)))
    with a.at(212, 66, 62, .56): sword(a)
    with a.at(248, 152, 82, .46): knife(a)
    with a.at(150, 44, 34, .7): a.dashes((0, 40, 0, -28), w=6), a.shape(poly((-10, -24), (0, -44), (10, -24)), STEEL, 4, False), a.shape(poly((0, 28), (-10, 40), (-10, 52), (0, 44), (10, 52), (10, 40)), RED, 3.6, False)
    a.dashes((186, 118, 204, 108), (190, 134, 210, 134)), a.star(228, 222, 14, RED), a.spark(42, 98, 11, WHITE), a.dot(264, 244)


@card("AH", EQUIP)
def _(a):
    a.shape(heart_path(88, 164, 47), RED), a.face(88, 158, 16, "smile"), a.line(smooth((54, 150), (56, 138), (66, 132), close=False), 4.5, WHITE)
    with a.at(214, 112, 0, .52), a.at(-150, -138):
        a.shape(SHIELD, BLUE, 5)
        with a.inside(SHIELD): a.fill(poly((130, 0), (170, 0), (170, 260), (130, 260)), WHITE), a.fill(poly((40, 96), (260, 96), (260, 132), (40, 132)), WHITE)
        a.line(SHIELD, 5)
    a.line(smooth((104, 92), (128, 60), (162, 60), close=False), 7), a.line("M150 44 L166 61 L148 76", 7)
    a.line(smooth((208, 184), (186, 218), (148, 222), close=False), 7), a.line("M162 206 L145 222 L163 238", 7)
    a.spark(262, 206), a.star(48, 98, 11), a.dot(250, 38), a.dot(56, 232)


@card("AD", EQUIP)
def _(a):
    a.shape(spikes(150, 142, 158, 118, 11, .1), YELLOW, 5, False), a.fill(spikes(150, 142, 122, 98, 11, .1), CREAM)
    for s in (-1, 1):
        a.shape(oval(150+s*34, 240, 23, 14), INK, 4, False)
        a.shape(smooth((150+s*44, 154), (150+s*82, 148), (150+s*100, 164), (150+s*86, 190), (150+s*48, 188)), CHARCOAL)
    a.shape(smooth((150, 138), (194, 154), (206, 206), (186, 238), (150, 242), (114, 238), (94, 206), (106, 154)), WHITE)
    for s in (-1, 1): a.shape(oval(150+s*48, 50, 20), CHARCOAL)
    a.shape(smooth((150, 40), (202, 54), (224, 100), (200, 144), (150, 154), (100, 144), (76, 100), (98, 54)), WHITE)
    for s in (-1, 1):
        a.fill(oval(150+s*32, 100, 21, 17, s*48), CHARCOAL), a.fill(oval(150+s*28, 98, 7), WHITE), a.fill(oval(150+s*27, 99, 3.6), INK), a.fill(oval(150+s*56, 122, 9, 5.5), PINK)
    a.fill(oval(150, 114, 7, 5), INK), a.line(smooth((142, 126), (150, 122), (158, 126), close=False), 4)
    a.dashes((104, 76, 128, 84), (196, 76, 172, 84), w=6)
    a.shape(poly((92, 172), (208, 172), (204, 218), (96, 218)), RED, 4.4, False)
    a.write(150, 179, "COME AT", WHITE), a.write(150, 199, "ME BRO", WHITE)


@card("AC", EQUIP)
def _(a):
    with a.at(150, 140, -14):
        a.shape("M-88 0 C-88 -94 88 -94 88 0 L88 22 C88 116 -88 116 -88 22 Z", "#b98a35")
        for k in range(-5, 6): a.dashes((k*16, 70*math.sqrt(max(0, 1-(k*16/88)**2)) - 2, k*16, 70*math.sqrt(max(0, 1-(k*16/88)**2)) + 18), w=3.4)
        coin = oval(0, 0, 88, 70)
        a.shape(coin, YELLOW, shade=False)
        with a.inside(coin): a.fill(poly((0, -99), (99, -99), (99, 99), (0, 99)), ORANGE)
        a.line(coin, 5), a.line(oval(0, 0, 72, 56), 3.4), a.dashes((0, -55, 0, 55), w=3.4)
        a.fill(oval(-32, -10, 6, 7), INK), a.line(smooth((-46, 14), (-30, 26), (-10, 24), close=False), 4.5)
        a.line(poly((26, -16), (38, -4), close=False), 4.5), a.line(poly((38, -16), (26, -4), close=False), 4.5), a.line(smooth((12, 28), (30, 16), (46, 24), close=False), 4.5)
    a.dashes((104, 42, 98, 28), (150, 32, 150, 16), (198, 38, 206, 24)), a.spark(254, 70), a.spark(46, 206, 11), a.star(252, 226, 13), a.dot(46, 122)


# ---------------------------------------------------------------- jokers

@card("RJ", LIFE)
def _(a):
    a.line(smooth((156, 200), (172, 232), (146, 246), (138, 230), close=False), 6)
    for s in (-1, 1):
        a.shape(smooth((150+s*50, 130), (150+s*82, 82), (150+s*124, 72), (150+s*122, 100), (150+s*132, 122), (150+s*112, 134), (150+s*108, 156), (150+s*82, 156), (150+s*54, 166)), WHITE)
        a.line(smooth((150+s*70, 124), (150+s*92, 106), (150+s*112, 102), close=False), 3.4), a.line(smooth((150+s*70, 142), (150+s*90, 132), (150+s*106, 132), close=False), 3.4)
    a.shape(oval(150, 146, 60), CREAM), a.face(150, 142, 22, "o", 5.4)
    a.line(oval(150, 62, 38, 11), 13), a.line(oval(150, 62, 38, 11), 5, YELLOW)
    a.spark(56, 210), a.spark(246, 214, 16), a.heart(220, 42, 10, PINK), a.dot(106, 226), a.dot(268, 176, 4)


@card("BJ", HURT)
def _(a):
    a.line(smooth((178, 196), (214, 216), (212, 244), (176, 240), close=False), 7), a.shape(poly((182, 226), (156, 240), (182, 254)), RED, 4.4, False)
    for s in (-1, 1):
        a.shape(f"M{150+s*46} 128 C{150+s*66} 88 {150+s*98} 70 {150+s*132} 74 C{150+s*122} 92 {150+s*126} 108 {150+s*136} 128 C{150+s*118} 124 {150+s*108} 134 {150+s*106} 152 C{150+s*92} 142 {150+s*76} 150 {150+s*70} 168 L{150+s*48} 164 Z", CHARCOAL)
        a.shape(f"M{150+s*20} 98 C{150+s*26} 80 {150+s*40} 72 {150+s*46} 54 C{150+s*60} 76 {150+s*56} 100 {150+s*44} 114 Z", CREAM)
    a.shape(oval(150, 150, 60), RED), a.face(150, 142, 22, "mad", 5.6)
    a.shape(poly((143, 153), (150, 153), (146, 163)), WHITE, 2.5, False)
    a.star(52, 216, 13), a.spark(254, 206), a.dot(98, 236, 5, ORANGE), a.dot(236, 42, 5, ORANGE)


# ---------------------------------------------------------------- clubs

@card("2C", HURT)
def _(a):
    with a.at(98, 160, 40, .86): sword(a)
    with a.at(208, 158, -42, .84): knife(a)
    a.shape(spikes(156, 66, 46, 27, 10, .1), YELLOW, 5, False), a.shape(spikes(156, 66, 26, 15, 8), WHITE, 3.6, False)
    a.dashes((156, 6, 156, 14), (216, 38, 230, 28), (98, 48, 86, 38)), a.star(152, 226, 13, RED), a.dot(262, 90), a.dot(34, 110)


@card("3C", HURT)
def _(a):
    def arrow(x, y, r, s):
        with a.at(x, y, r, s): a.dashes((0, 66, 0, -56), w=6), a.shape(poly((-13, -52), (0, -80), (13, -52)), STEEL), a.shape(poly((0, 48), (-13, 60), (-13, 80), (0, 68), (13, 80), (13, 60)), RED, 4)
    with a.at(128, 152, 45):
        a.dashes((-82, 34, 0, 58), (0, 58, 82, 34), w=3.4)
        bow = smooth((-84, 34), (-66, -10), (-30, -28), (0, -20), (30, -28), (66, -10), (84, 34), close=False)
        a.line(bow, 19), a.line(bow, 9, BROWN)
    arrow(130, 150, 45, 1.0), arrow(226, 146, 45, .62), arrow(196, 222, 45, .62)
    a.hit(56, 204, 28), a.spark(256, 44), a.dot(108, 40), a.dot(264, 236, 4)


@card("4C", TAKE)
def _(a):
    a.line(smooth((116, 44), (124, 30), (114, 16), close=False), 4.5), a.line(smooth((178, 40), (188, 26), (178, 12), close=False), 4.5)
    can = "M88 90 L212 90 L200 236 C190 246 110 246 100 236 Z"
    a.shape(can, GREY)
    for x0, x1 in ((112, 118), (188, 182)): a.dashes((x0, 116, x1, 220), w=5)
    a.dashes((150, 192, 150, 222), w=5), a.face(150, 142, 18, "flat", 5)
    a.shape(box(74, 70, 152, 24, 10), SLATE), a.shape(box(132, 52, 36, 18, 7), SLATE)
    a.shape("M196 72 C214 40 244 48 246 34 C262 52 238 66 220 74 Z", YELLOW, 4.4, False), a.line(smooth((212, 68), (228, 56), (240, 48), close=False), 3)
    for x, y in ((60, 124), (246, 112), (52, 196)): a.fill(oval(x, y, 6, 5), INK), a.fill(oval(x-5, y-7, 5, 3.5, 30), WHITE), a.fill(oval(x+5, y-7, 5, 3.5, -30), WHITE)
    a.spark(250, 214, 12, WHITE), a.leaf(56, 246, 60, .7, FOREST)


@card("5C", TRICK)
def _(a):
    sh = smooth((104, 112), (102, 66), (128, 34), (172, 34), (198, 66), (196, 112), close=False)
    a.line(sh, 27), a.line(sh, 17, GREY)
    a.shape(heart_path(150, 158, 84), RED)
    a.line(smooth((86, 138), (88, 116), (104, 106), close=False), 6, WHITE)
    a.shape(oval(150, 152, 17), INK, 4, False), a.shape(poly((143, 162), (157, 162), (163, 194), (137, 194)), INK, 4, False), a.fill(oval(145, 147, 4), WHITE)
    a.heart(48, 206, 13, WHITE), a.heart(256, 62, 11, WHITE), a.spark(256, 206), a.dot(50, 112)


@card("6C", TAKE)
def _(a):
    cols = [RED, ORANGE, YELLOW, GREEN, TEAL, BLUE, PURPLE, PINK]
    a.shape(oval(150, 140, 102), WHITE)
    for i, c in enumerate(cols):
        t0, t1 = (i*math.pi/4 + d for d in (0, math.pi/4 + .02)); mid = (t0+t1)/2
        p = lambda r, t: (150+r*math.cos(t), 140+r*math.sin(t))
        a.fill(poly(p(0, 0), p(99, t0), p(101.5, (t0+mid)/2), p(101.5, mid), p(101.5, (t1+mid)/2), p(99, t1)), c)
    a.line(oval(150, 140, 102), 5)
    ring = lambda r, a0, a1, n=14: [(150+r*math.cos(math.radians(a0+(a1-a0)*k/n)), 140+r*math.sin(math.radians(a0+(a1-a0)*k/n))) for k in range(n+1)]
    a.line(smooth(*ring(48, -50, 230), close=False), 33), a.shape(poly((106, 62), (150, 88), (104, 122)), WHITE, 5, False), a.line(smooth(*ring(48, -50, 230), close=False), 23, WHITE), a.fill(poly((111, 72), (141, 88), (110, 112)), WHITE)
    a.face(150, 140, 12, "smile", 4.2, cheeks=False)
    a.spark(268, 34, 12), a.star(32, 236, 12, RED), a.dot(268, 240), a.dot(36, 98, 4, TEAL)


def die(a, x, y, rot, s, top, left, right, color):
    pips = {1: [(.5, .5)], 2: [(.27, .27), (.73, .73)], 3: [(.25, .25), (.5, .5), (.75, .75)], 4: [(.28, .28), (.72, .28), (.28, .72), (.72, .72)],
            5: [(.25, .25), (.75, .25), (.5, .5), (.25, .75), (.75, .75)], 6: [(.28, .22), (.72, .22), (.28, .5), (.72, .5), (.28, .78), (.72, .78)]}
    with a.at(x, y, rot, s):
        for o, u, v, n, c in (((0, -56), (48, 26), (-48, 26), top, WHITE), ((-48, -30), (48, 26), (0, 54), left, color), ((0, -4), (48, -26), (0, 54), right, GREY)):
            q = lambda i, j: (o[0]+u[0]*i+v[0]*j, o[1]+u[1]*i+v[1]*j)
            a.shape(poly(q(0, 0), q(1, 0), q(1, 1), q(0, 1)), c, 5, False)
            for i, j in pips[n]:
                cx, cy = q(i, j); k = .085
                a.fill(smooth(*[(cx+(u[0]*math.cos(t)+v[0]*math.sin(t))*k, cy+(u[1]*math.cos(t)+v[1]*math.sin(t))*k) for t in [z*math.pi/4 for z in range(8)]]), INK)


@card("7C", LIFE)
def _(a):
    die(a, 92, 134, -14, 1.12, 5, 2, 4, CREAM), die(a, 206, 178, 16, 1.12, 1, 6, 3, CREAM)
    a.dashes((40, 186, 30, 176), (50, 204, 40, 200), (252, 104, 264, 94), (234, 92, 240, 78)), a.spark(168, 56, 16), a.star(116, 236, 13), a.dot(262, 244), a.dot(238, 40)


@card("8C", LIFE)
def _(a):
    die(a, 128, 88, 18, 1.08, 6, 3, 5, CREAM), die(a, 176, 192, -12, 1.08, 2, 4, 1, CREAM)
    a.dashes((196, 60, 210, 50), (204, 80, 220, 76), (106, 208, 92, 214), (110, 226, 98, 238)), a.spark(56, 160, 16), a.star(248, 108, 13), a.dot(258, 230), a.dot(56, 232)


def half_heart(a, flip, ghost=False):
    with a.at(150, 0, 0, 1, flip):
        half = poly((0, 82), (-20, 82), (-20, 60), (-40, 60), (-40, 40), (-84, 40), (-84, 60), (-104, 60), (-104, 122), (-84, 122), (-84, 144), (-62, 144), (-62, 166), (-42, 166), (-42, 188), (-20, 188), (-20, 210), (0, 210))
        if ghost:
            return a.fill(half, WHITE, .4)
        a.shape(half, RED)
        a.fill(poly((-86, 62), (-62, 62), (-62, 82), (-86, 82)), WHITE), a.fill(oval(-46, 110, 6, 7), INK), a.fill(oval(-66, 124, 9, 6), PINK), a.line(smooth((-22, 122), (-12, 130), (-2, 132), close=False), 4.5)


@card("9C", LIFE)
def _(a):
    with a.at(-4, 8): half_heart(a, False)
    with a.at(10, 8): half_heart(a, True, ghost=True)
    a.dashes((54, 206, 66, 194), (74, 224, 82, 210)), a.spark(248, 222, 15, WHITE), a.dot(38, 160)


@card("10C", LIFE)
def _(a):
    with a.at(4, 8): half_heart(a, True)
    with a.at(-10, 8): half_heart(a, False, ghost=True)
    a.dashes((246, 206, 234, 194), (226, 224, 218, 210)), a.spark(52, 222, 15, WHITE), a.dot(270, 160)


# ---------------------------------------------------------------- diamonds

@card("2D", TRICK)
def _(a):
    tail = smooth((214, 160), (252, 150), (268, 190), (254, 226), (236, 214), (236, 188), (212, 182))
    a.shape(tail, BROWN), a.line(smooth((234, 168), (250, 180), (250, 204), close=False), 3.4)
    for x in (110, 134, 186, 208): a.shape(box(x-11, 196, 22, 48, 8), CREAM), a.shape(box(x-12, 230, 24, 15, 5), BROWN, 4.4, False)
    a.shape("M98 214 C92 176 96 150 92 126 L148 108 C152 138 178 142 208 146 C232 152 228 200 220 214 C190 224 128 224 98 214 Z", CREAM)
    a.shape(poly((106, 62), (114, 36), (130, 60)), CREAM)
    a.shape("M96 62 C120 46 152 60 156 96 C158 124 140 138 116 134 C100 146 66 150 58 126 C54 106 78 96 84 86 C84 76 88 68 96 62 Z", CREAM)
    a.shape("M112 58 C138 40 166 62 166 96 C172 116 166 132 172 146 C156 146 144 128 146 106 C142 90 134 74 112 80 C104 76 102 64 112 58 Z", BROWN)
    a.fill(oval(104, 96, 5.5, 6.5), INK), a.fill(oval(114, 112, 9, 6), PINK), a.fill(oval(72, 120, 3.4), INK), a.line(smooth((70, 136), (82, 136), (92, 130), close=False), 4)
    a.shape("M196 82 L166 88 L190 66 C190 24 282 22 282 62 C282 96 222 102 196 82 Z", WHITE, 4.4, False)
    # NEIGH
    for d in ("M202 70 L202 54 L211 70 L211 54", "M225 54 L217 54 L217 70 L225 70", "M217 62 L223 62", "M231 54 L231 70", "M247 57 C240 50 236 58 238 65 C240 73 248 70 248 63 L243 63", "M255 54 L255 70", "M264 54 L264 70", "M255 62 L264 62"): a.line(d, 3.4)
    a.spark(44, 184), a.star(262, 128, 11), a.dot(48, 240)


@card("3D", TRICK)
def _(a):
    for t in range(0, 360, 30):
        r = math.radians(t); a.shape(oval(150+84*math.cos(r), 146+101*math.sin(r), 15), YELLOW, 4.4)
    a.shape(oval(150, 146, 84, 101), YELLOW), a.shape(oval(150, 146, 64, 80), STEEL)
    a.shape("M132 40 C128 22 142 26 150 12 C158 26 172 22 168 40 Z", YELLOW), a.dot(150, 34, 5, RED)
    a.dashes((112, 128, 138, 90), (118, 150, 162, 88), w=5, color=WHITE), a.face(150, 156, 19, "smile", 5)
    a.line(smooth((186, 186), (178, 204), (164, 214), close=False), 5, WHITE)
    a.spark(262, 60), a.star(46, 108, 11, WHITE), a.dot(40, 214), a.spark(262, 222, 10)


@card("4D", LIFE)
def _(a):
    a.shape("M128 24 C86 24 84 84 128 86 L150 104 L160 86 C214 86 214 24 166 24 Z", WHITE, 4.4, False), a.heart(147, 56, 19)
    with a.at(50, 162, 18): a.shape(box(-60, -30, 74, 60, 6), NAVY), a.shape(box(10, -34, 20, 68, 7), WHITE)
    with a.at(250, 162, -18): a.shape(box(-14, -30, 74, 60, 6), RED), a.shape(box(-30, -34, 20, 68, 7), WHITE)
    a.shape("M226 142 C200 120 172 118 148 128 L108 148 C94 160 110 176 126 168 L150 160 L198 206 C212 214 222 202 214 190 L230 196 Z", "#b98560")
    a.shape("M76 146 C100 128 122 126 140 134 L200 188 C210 200 196 214 184 204 L160 184 L178 206 C182 220 166 226 156 216 L136 196 L148 214 C148 228 134 230 126 220 L74 196 Z", SKIN)
    a.dashes((160, 184, 146, 172), (136, 196, 126, 186))
    a.line("M150 160 L126 168 C110 176 94 160 108 148", 5)
    a.spark(56, 226), a.spark(252, 226, 11), a.dashes((226, 104, 238, 92), (72, 104, 62, 92)), a.dot(258, 48)


@card("5D", TAKE)
def _(a):
    for x, r, c in ((226, -10, PINK), (250, 16, YELLOW)):
        with a.at(x, 170, r): a.shape(box(-23, -33, 46, 66, 7), WHITE), a.shape(box(-15, -25, 30, 50, 4), c, 3.4, False)
    a.dashes((122, 214, 118, 240), (118, 240, 106, 244), (154, 214, 158, 240), (158, 240, 170, 244), w=5)
    a.shape("M42 116 C56 158 74 160 84 140 C92 88 128 62 164 70 C204 80 214 122 196 160 C178 210 116 230 78 206 C48 188 38 150 42 116 Z", YELLOW)
    a.line(smooth((156, 70), (152, 46), (172, 32), (184, 46), (172, 54), close=False), 5)
    a.shape(poly((198, 104), (236, 120), (198, 134)), ORANGE), a.dashes((200, 119, 222, 120), w=3.4)
    a.fill(oval(170, 104, 6.5, 7.5), INK), a.fill(oval(168, 101, 2.2), WHITE), a.fill(oval(158, 126, 11, 7), PINK)
    a.shape("M92 156 C104 188 140 188 150 152 C130 162 110 162 92 156 Z", ORANGE)
    a.heart(108, 46, 12), a.heart(84, 72, 8), a.spark(256, 58), a.dot(44, 226), a.dot(218, 238, 4)


@card("6D", TRICK)
def _(a):
    a.line(smooth((76, 126), (84, 186), (150, 204), (216, 186), (224, 126), close=False), 7), a.dashes((150, 204, 150, 238), w=7), a.shape(box(108, 232, 84, 15, 7), SLATE)
    mic = box(102, 32, 96, 150, 47)
    a.shape(mic, GREY)
    with a.inside(mic):
        for y in range(48, 100, 13): a.dashes((90, y, 210, y), w=3)
        a.fill(poly((90, 102), (210, 102), (210, 116), (90, 116)), SLATE)
    a.line(mic, 5), a.face(150, 134, 18, "flat", 4.6)
    a.line("M56 242 L244 38", 17), a.line("M56 242 L244 38", 8, RED)
    a.shape(poly((224, 176), (246, 164), (246, 196)), CREAM, 4, False), a.dashes((258, 170, 270, 188), (270, 170, 258, 188)), a.star(46, 176, 12), a.dot(256, 84), a.dot(58, 112)


@card("7D", TRICK)
def _(a):
    a.shape("M74 280 C70 214 104 184 152 184 C200 184 234 214 230 280 Z", BROWN)
    a.shape(smooth((152, 66), (200, 84), (214, 130), (196, 176), (152, 190), (108, 176), (90, 130), (104, 84)), CREAM)
    a.shape(poly((106, 178), (152, 196), (198, 178), (212, 206), (170, 214), (152, 202), (134, 214), (92, 206)), RED)
    a.shape("M74 100 C70 40 122 28 152 28 C182 28 234 40 230 100 C206 84 98 84 74 100 Z", TAN)
    a.line(smooth((152, 30), (148, 58), (152, 86), close=False), 3.4), a.line(smooth((104, 44), (112, 66), (110, 88), close=False), 3.4), a.line(smooth((200, 44), (192, 66), (194, 88), close=False), 3.4), a.dashes((84, 66, 220, 66), w=3)
    a.shape("M132 30 C124 12 146 14 152 24 C158 14 180 12 172 30 C160 36 144 36 132 30 Z", RED, 4.4, False)
    a.fill(oval(180, 128, 6, 7), INK), a.fill(oval(192, 146, 10, 6), PINK), a.line(smooth((146, 154), (154, 160), (162, 154), close=False), 4)
    a.dashes((88, 158, 56, 212), w=15), a.dashes((88, 158, 56, 212), w=6, color=BROWN)
    a.shape(oval(114, 128, 33), STEEL, 7, False), a.fill(oval(114, 130, 12, 14), INK), a.fill(oval(109, 124, 4.5), WHITE), a.line(smooth((92, 118), (98, 110), (106, 106), close=False), 4, WHITE)
    a.shape(oval(56, 212, 18, 16), CREAM)
    a.spark(256, 128), a.line(smooth((248, 184), (256, 172), (266, 184), (256, 196), (256, 204), close=False), 5), a.fill(oval(256, 216, 4), INK), a.dot(262, 48)


@card("8D", HURT)
def _(a):
    a.shape(bumps(150, 42, 112, 30, 11, .13), STEEL)
    a.shape(poly((124, 54), (206, 54), (178, 116), (222, 116), (120, 254), (140, 160), (90, 160)), YELLOW)
    a.face(150, 126, 18), a.line(smooth((92, 160), (72, 150), (68, 132), close=False), 5.5), a.line(smooth((214, 120), (232, 112), (238, 94), close=False), 5.5)
    for x, y, r in ((52, 196, 10), (244, 176, -14), (206, 230, 6)):
        with a.at(x, y, r, .3), a.at(-150, -150): a.shape(poly((124, 54), (206, 54), (178, 116), (222, 116), (120, 254), (140, 160), (90, 160)), YELLOW, 4, False)
    a.dot(38, 128, 4), a.dot(268, 120, 4), a.spark(90, 232, 10, WHITE)


@card("9D", TAKE)
def _(a):
    a.line(smooth((160, 154), (184, 196), (214, 214), (238, 250), (290, 262), close=False), 17)
    a.line(smooth((160, 154), (184, 196), (214, 214), (238, 250), (290, 262), close=False), 8, TAN)
    back = smooth((66, 134), (100, 98), (158, 96), (196, 122), close=False)
    a.line(back, 17), a.line(back, 8, TAN)
    with a.at(130, 128, 20, .98): sword(a)
    front = smooth((66, 134), (76, 168), (128, 178), (176, 160), (196, 122), close=False)
    a.line(front, 17), a.line(front, 8, TAN)
    for x, y in ((74, 156), (96, 170), (122, 176), (148, 172), (180, 154), (182, 190), (204, 208), (226, 230)): a.dashes((x-3, y+4, x+4, y-4), w=3)
    a.shape(oval(170, 164, 14), TAN)
    a.hit(244, 128), a.dashes((44, 120, 34, 108), (42, 146, 28, 146), (212, 94, 224, 84)), a.spark(248, 48), a.star(48, 222, 13, RED), a.dot(228, 180, 4)


@card("10D", LIFE)
def _(a):
    for s in (-1, 1): a.shape(box(150+s*34-11, 208, 22, 36, 8), CHARCOAL)
    a.shape(bumps(150, 144, 88, 78, 13, .09), WHITE)
    for s in (-1, 1): a.shape(smooth((150+s*44, 116), (150+s*74, 106), (150+s*78, 124), (150+s*54, 134)), SKIN)
    a.shape(smooth((150, 92), (186, 100), (200, 134), (182, 166), (150, 174), (118, 166), (100, 134), (114, 100)), SKIN)
    a.shape(bumps(150, 98, 44, 16, 8, .16), WHITE, 4.4, False), a.face(150, 134, 21, "w", 5.6)
    a.shape("M126 192 C116 188 116 204 128 208 C140 208 140 196 134 192 Z", SKIN, 4, False), a.shape("M174 192 C184 188 184 204 172 208 C160 208 160 196 166 192 Z", SKIN, 4, False)
    a.line(oval(150, 42, 30, 9), 11), a.line(oval(150, 42, 30, 9), 4, YELLOW)
    a.leaf(48, 250, -14, .8, FOREST), a.leaf(62, 252, 18, .7, FOREST), a.leaf(248, 250, 10, .8, FOREST), a.spark(258, 70), a.dot(46, 146), a.dashes((252, 160, 264, 164))


# ---------------------------------------------------------------- the coin

def coin_side(a, color, rim):
    a.shape(oval(150, 135, 124), rim, 6)
    a.shape(oval(150, 135, 100), color, 4)
    for k in range(24):
        c, s = math.cos(k*math.pi/12), math.sin(k*math.pi/12)
        a.dashes((150+c*107, 135+s*107, 150+c*116, 135+s*116), w=3.4)


@card("coin-heads", None)
def _(a):
    coin_side(a, YELLOW, "#d3a144")
    for s in (-1, 1):
        a.fill(oval(150+s*62, 152, 15, 10), PINK), a.fill(oval(150+s*36, 118, 10, 13), INK), a.fill(oval(150+s*36-3, 113, 3.4), WHITE)
    a.shape("M112 148 C132 158 168 158 188 148 C186 200 114 200 112 148 Z", RED, 6, False)
    a.spark(98, 76, 14, WHITE)


@card("coin-tails", None)
def _(a):
    coin_side(a, STEEL, GREY)
    for s in (-1, 1):
        a.line(poly((150+s*48, 108), (150+s*24, 130), close=False), 8), a.line(poly((150+s*24, 108), (150+s*48, 130), close=False), 8)
    a.line(smooth((114, 190), (132, 170), (150, 166), (168, 170), (186, 190), close=False), 7)
    a.shape("M206 140 C196 156 196 170 207 172 C218 170 217 156 206 140 Z", BLUE, 4, False)


# ---------------------------------------------------------------- the table

def wood():
    """Planks for the tabletop, 1200 x 600."""
    rng = random.Random(4)
    a = Art(None, 3)
    line, grain = "#8d6040", "#a87650"
    for row in range(8):
        y, x = row * 75, -rng.randrange(40, 380)
        while x < 1200:
            w = rng.randrange(380, 640)
            a.fill(poly((x, y), (x+w, y), (x+w, y+75), (x, y+75)), rng.choice(["#c69866", "#c0905f", "#cba06f", "#bc8b5a"]))
            for _ in range(5):
                gx, gy, gw = x + rng.randrange(20, w-150), y + rng.randrange(12, 64), rng.randrange(60, 210)
                gw = min(gw, x + w - 16 - gx)
                a.line(smooth((gx, gy), (gx+gw*.4, gy-3), (gx+gw, gy+1), close=False), 2.2, grain)
            if rng.random() < .4:
                kx, ky = x + rng.randrange(60, w-60), y + 38
                a.fill(oval(kx, ky, 17, 9), grain), a.fill(oval(kx, ky, 8, 4), line)
            a.line(poly((x+w, y), (x+w, y+75), close=False), 3.4, line)
            x += w
        a.line(poly((-10, y), (1210, y), close=False), 3.4, line)
    return a.svg().replace("0 0 300 270", "0 0 1200 600")


if __name__ == "__main__":
    out = pathlib.Path(__file__).resolve().parent.parent / "web/static/art"
    out.mkdir(parents=True, exist_ok=True)
    for code, svg in CARDS.items():
        (out / f"{code}.svg").write_text(svg)
    (out.parent / "wood.svg").write_text(wood())
    print(len(CARDS), "drawings,", sum(len(s) for s in CARDS.values()) // 1024, "KB")
