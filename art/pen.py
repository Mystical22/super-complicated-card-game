"""The shared pen for the card drawings.

Every shape goes through the same warp (a gentle hand wobble), line weight and
shading, so all the cards look inked by one hand. Coordinates are on a
300 x 270 panel; the top-left corner is covered by the card's rank.
"""
import math
import re

# One small, slightly faded palette. Everything on every card comes from here.
INK = "#2f2a2c"
CREAM, WHITE, STEEL = "#f3e6c8", "#fdf8ec", "#e4e0d4"
RED, PINK, YELLOW, ORANGE = "#c4553f", "#e3a196", "#e9bd55", "#dc9150"
GREEN, FOREST, TEAL, BLUE = "#93ad7c", "#567a5f", "#7d9f93", "#7389a3"
NAVY, PURPLE, BROWN, TAN = "#465672", "#7f7d9c", "#94664a", "#d9b384"
GREY, SLATE, CHARCOAL, SKIN = "#bfbab0", "#706d72", "#4a4549", "#f0cfb0"


# ---------- path builders (all return absolute path strings) ----------

def poly(*pts, close=True):
    return "M" + " L".join(f"{x} {y}" for x, y in pts) + (" Z" if close else "")


def smooth(*pts, close=True):
    """A curve through every point."""
    n = len(pts)
    if close:
        g = lambda i: pts[i % n]
    else:  # carry the curve on past each end so short strokes stay round
        first = (2.4*pts[0][0]-1.4*pts[1][0] - .4*(pts[min(2, n-1)][0]-pts[1][0])*2, 2.4*pts[0][1]-1.4*pts[1][1] - .4*(pts[min(2, n-1)][1]-pts[1][1])*2)
        last = (2.4*pts[-1][0]-1.4*pts[-2][0] - .4*(pts[max(-3, -n)][0]-pts[-2][0])*2, 2.4*pts[-1][1]-1.4*pts[-2][1] - .4*(pts[max(-3, -n)][1]-pts[-2][1])*2)
        g = lambda i: first if i < 0 else last if i >= n else pts[i]
    out = f"M{pts[0][0]} {pts[0][1]}"
    for i in range(n if close else n - 1):
        (ax, ay), (bx, by), (cx, cy), (dx, dy) = g(i - 1), g(i), g(i + 1), g(i + 2)
        out += f" C{bx+(cx-ax)/6} {by+(cy-ay)/6} {cx-(dx-bx)/6} {cy-(dy-by)/6} {cx} {cy}"
    return out + (" Z" if close else "")


def oval(x, y, rx, ry=None, rot=0):
    ry = rx if ry is None else ry
    a = math.radians(rot)
    pts = []
    for i in range(8):
        t = i * math.pi / 4
        px, py = rx * math.cos(t), ry * math.sin(t)
        pts.append((x + px * math.cos(a) - py * math.sin(a), y + px * math.sin(a) + py * math.cos(a)))
    return smooth(*pts)


def box(x, y, w, h, r=8):
    r = min(r, w / 2, h / 2)
    k = r * 0.45
    return (f"M{x+r} {y} L{x+w-r} {y} C{x+w-k} {y} {x+w} {y+k} {x+w} {y+r} L{x+w} {y+h-r} "
            f"C{x+w} {y+h-k} {x+w-k} {y+h} {x+w-r} {y+h} L{x+r} {y+h} C{x+k} {y+h} {x} {y+h-k} {x} {y+h-r} "
            f"L{x} {y+r} C{x} {y+k} {x+k} {y} {x+r} {y} Z")


def spikes(x, y, r1, r2, n, rot=0):
    return poly(*[(x + (r1 if i % 2 == 0 else r2) * math.cos(rot + i * math.pi / n),
                   y + (r1 if i % 2 == 0 else r2) * math.sin(rot + i * math.pi / n)) for i in range(2 * n)])


def bumps(x, y, rx, ry, n, depth=0.1, rot=0):
    """A fluffy outline: wool, rice, clouds."""
    out = ""
    for i in range(n):
        a, b = rot + i * 2 * math.pi / n, rot + (i + 1) * 2 * math.pi / n
        p = lambda t, k: (x + rx * k * math.cos(t), y + ry * k * math.sin(t))
        if not out:
            out = "M%f %f" % p(a, 1)
        d = (b - a) * 0.12
        out += " C%f %f %f %f %f %f" % (*p(a + d, 1 + depth * 2), *p(b - d, 1 + depth * 2), *p(b, 1))
    return out + " Z"


def heart_path(x, y, s):
    return (f"M{x} {y+s*.95} C{x-s*.5} {y+s*.55} {x-s*1.1} {y+s*.1} {x-s} {y-s*.4} "
            f"C{x-s*.85} {y-s*.95} {x-s*.2} {y-s*.95} {x} {y-s*.35} "
            f"C{x+s*.2} {y-s*.95} {x+s*.85} {y-s*.95} {x+s} {y-s*.4} C{x+s*1.1} {y+s*.1} {x+s*.5} {y+s*.55} {x} {y+s*.95} Z")


class Art:
    def __init__(self, bg, seed=1):
        self.bg, self.seed = bg, seed * 1.7
        self.out, self.defs, self.stack, self.n = [], [], [(1, 0, 0, 1, 0, 0)], 0

    # ---------- transforms ----------
    def at(self, x=0, y=0, rot=0, scale=1, flip=False):
        art = self

        class Ctx:
            def __enter__(s):
                r = math.radians(rot)
                sx = -scale if flip else scale
                b = (sx * math.cos(r), sx * math.sin(r), -scale * math.sin(r), scale * math.cos(r), x, y)
                a = art.stack[-1]
                art.stack.append((a[0]*b[0]+a[2]*b[1], a[1]*b[0]+a[3]*b[1], a[0]*b[2]+a[2]*b[3],
                                  a[1]*b[2]+a[3]*b[3], a[0]*b[4]+a[2]*b[5]+a[4], a[1]*b[4]+a[3]*b[5]+a[5]))

            def __exit__(s, *e):
                art.stack.pop()
        return Ctx()

    def _pt(self, x, y):
        a = self.stack[-1]
        x, y = a[0]*x + a[2]*y + a[4], a[1]*x + a[3]*y + a[5]
        s = self.seed
        dx = 2.0*math.sin(x*.029 + y*.021 + s) + .8*math.sin(y*.09 + s*2)
        dy = 2.0*math.sin(y*.027 - x*.023 + s*1.3) + .8*math.sin(x*.085 + s*3)
        return x + dx, y + dy

    def _path(self, d):
        """Warp a path. Straight lines become slightly bowed curves."""
        tok = re.findall(r"[MLCZ]|-?[\d.]+(?:e-?\d+)?", d)
        i, cur, res = 0, (0, 0), []
        fmt = lambda *ps: " ".join(f"{v:.1f}" for p in ps for v in p)
        while i < len(tok):
            c = tok[i]; i += 1
            if c == "Z":
                res.append("Z"); continue
            k = 3 if c == "C" else 1
            ps = [(float(tok[i+2*j]), float(tok[i+2*j+1])) for j in range(k)]; i += 2 * k
            if c == "M":
                res.append("M" + fmt(self._pt(*ps[0])))
            elif c == "C":
                res.append("C" + fmt(*[self._pt(*p) for p in ps]))
            else:
                (x0, y0), (x1, y1) = cur, ps[0]
                parts = max(1, int(math.hypot(x1-x0, y1-y0) / 45))
                for q in range(parts):
                    f = lambda t: self._pt(x0+(x1-x0)*t, y0+(y1-y0)*t)
                    res.append("C" + fmt(f((q+.33)/parts), f((q+.67)/parts), f((q+1)/parts)))
            cur = ps[-1]
        return "".join(res)

    # ---------- drawing ----------
    def _clip(self, p):
        self.n += 1
        self.defs.append(f'<clipPath id="c{self.n}"><path d="{p}"/></clipPath>')
        return f"c{self.n}"

    def shape(self, d, fill, w=5, shade=True):
        """Flat colour, a soft shadow along the lower right, then the ink."""
        p = self._path(d)
        self.out.append(f'<path d="{p}" fill="{fill}"/>')
        if shade:
            cid = self._clip(p)
            self.out.append(f'<g clip-path="url(#{cid})"><path transform="translate(-8 -8)" fill-rule="evenodd" '
                            f'd="M-99-99H499V499H-99Z{p}" fill="{INK}" opacity=".14"/></g>')
        if w:
            self.out.append(f'<path d="{p}" fill="none" stroke="{INK}" stroke-width="{w}"/>')

    def line(self, d, w=4, color=INK):
        self.out.append(f'<path d="{self._path(d)}" fill="none" stroke="{color}" stroke-width="{w}"/>')

    def fill(self, d, color, opacity=1):
        o = f' opacity="{opacity}"' if opacity != 1 else ""
        self.out.append(f'<path d="{self._path(d)}" fill="{color}"{o}/>')

    def inside(self, d):
        """Draw only inside a shape (stripes, patches, liquid)."""
        art, cid = self, self._clip(self._path(d))

        class Ctx:
            def __enter__(s): art.out.append(f'<g clip-path="url(#{cid})">')
            def __exit__(s, *e): art.out.append("</g>")
        return Ctx()

    # ---------- shared details ----------
    def face(self, x, y, gap=17, mood="w", eye=4.6, color=INK, cheeks=True):
        if cheeks:
            for s in (-1, 1):
                self.fill(oval(x + s*(gap+10), y+10, 7.5, 5), PINK, .9)
        for s in (-1, 1):
            if mood == "sad":
                self.line(smooth((x+s*gap-6, y+2), (x+s*gap, y-3), (x+s*gap+6, y+2), close=False), 4, color)
            else:
                self.fill(oval(x + s*gap, y, eye, eye*1.15), color)
        m = {"w": [(-8, 7), (-4, 11), (0, 7), (4, 11), (8, 7)], "smile": [(-8, 7), (0, 13), (8, 7)],
             "sad": [(-7, 15), (0, 10), (7, 15)], "flat": [(-6, 10), (6, 10)], "mad": [(-7, 14), (0, 10), (7, 14)]}
        if mood == "o":
            self.fill(oval(x, y+12, 5, 6.5), color)
        else:
            self.line(smooth(*[(x+a, y+b) for a, b in m[mood]], close=False), 3.6, color)
        if mood == "mad":
            self.line(poly((x-gap-9, y-13), (x-gap+7, y-7), close=False), 4, color)
            self.line(poly((x+gap+9, y-13), (x+gap-7, y-7), close=False), 4, color)

    def digit(self, x, y, text, color=INK, s=1.0):
        """Hand-drawn -1, +1, -2 and so on."""
        g = {"-": [[(-6, 0), (6, 0)]], "+": [[(-6, 0), (6, 0)], [(0, -6), (0, 6)]],
             "1": [[(-4, -7), (1, -10), (1, 10)]], "2": [[(-6, -5), (0, -10), (6, -5), (-6, 10), (7, 10)]]}
        x -= 7.5 * s
        for ch in text:
            for l in g[ch]:
                self.line(poly(*[(x+a*s, y+b*s) for a, b in l], close=False), 4.4, color)
            x += 16 * s

    def write(self, x, y, text, color=INK, h=12, w=3):
        """Tiny block capitals, centred on x."""
        g = {"A": "M0 1 L.45 0 L.9 1 M.18 .65 L.72 .65", "B": "M0 0 L0 1 L.6 1 L.75 .75 L.55 .5 L0 .5 M0 0 L.5 0 L.65 .25 L.55 .5",
             "C": "M.8 .1 L.4 0 L0 .35 L0 .7 L.4 1 L.8 .9", "E": "M.7 0 L0 0 L0 1 L.7 1 M0 .5 L.55 .5", "M": "M0 1 L0 0 L.45 .55 L.9 0 L.9 1",
             "O": "M.4 0 L0 .3 L0 .7 L.4 1 L.8 .7 L.8 .3 Z", "R": "M0 1 L0 0 L.55 0 L.7 .28 L.5 .52 L0 .52 M.35 .52 L.75 1", "T": "M0 0 L.8 0 M.4 0 L.4 1", " ": ""}
        step = h * 1.12
        x -= (len(text) * step - h*.25) / 2
        for ch in text:
            d = re.sub(r"([\d.]+) ([\d.]+)", lambda m: f"{x+float(m[1])*h} {y+float(m[2])*h}", g[ch])
            if d:
                self.line(d, w, color)
            x += step * (.6 if ch == " " else 1)

    def hit(self, x, y, r=31, text="-1"):
        self.shape(spikes(x, y, r, r*.68, 9, .2), WHITE, 4, False)
        self.digit(x, y, text, RED, r/36)

    def plus(self, x, y, tail=1):
        self.shape(f"M{x-tail*4} {y+17} L{x+tail*16} {y+33} L{x+tail*14} {y+12} Z", WHITE, 4, False)
        self.fill(oval(x, y, 25, 19), WHITE)
        self.line(oval(x, y, 25, 19), 4)
        self.fill(poly((x+tail*1, y+10), (x+tail*13, y+9), (x+tail*12, y+20), (x+tail*2, y+16)), WHITE)
        self.digit(x, y, "+1", FOREST, .8)

    def heart(self, x, y, s=12, color=RED):
        self.shape(heart_path(x, y, s), color, 4, False)

    def spark(self, x, y, r=13, color=YELLOW):
        k = r * .2
        self.shape(f"M{x} {y-r} C{x+k*.6} {y-k} {x+k} {y-k*.6} {x+r} {y} C{x+k} {y+k*.6} {x+k*.6} {y+k} {x} {y+r} "
                   f"C{x-k*.6} {y+k} {x-k} {y+k*.6} {x-r} {y} C{x-k} {y-k*.6} {x-k*.6} {y-k} {x} {y-r} Z", color, 3.6, False)

    def star(self, x, y, r=14, color=YELLOW, rot=-1.57):
        self.shape(spikes(x, y, r, r*.5, 5, rot), color, 3.6, False)

    def dot(self, x, y, r=5, color=CREAM):
        self.shape(oval(x, y, r), color, 3.4, False)

    def leaf(self, x, y, rot=0, s=1, color=GREEN):
        with self.at(x, y, rot, s):
            self.shape("M0 0 C-14 -10 -12 -30 0 -40 C12 -30 14 -10 0 0 Z", color, 4, False)
            self.line(poly((0, 0), (0, -26), close=False), 3)

    def dashes(self, *segs, w=4, color=INK):
        for a, b, c, d in segs:
            self.line(poly((a, b), (c, d), close=False), w, color)

    def svg(self):
        return ('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 300 270">'
                f'<defs>{"".join(self.defs)}</defs><path d="M0 0H300V270H0Z" fill="{self.bg}"/>'
                f'<g stroke-linecap="round" stroke-linejoin="round">{"".join(self.out)}</g></svg>')
