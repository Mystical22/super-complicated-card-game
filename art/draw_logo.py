"""Made the SCCG lettering from the old OCCG logo: the S is built from its C, so it matches.
Run: python3 art/draw_logo.py old.png assets/sccg.png   (needs Pillow; the old logo is in the git history)"""
import sys
from PIL import Image, ImageChops, ImageDraw

K = 8                      # draw the new strokes large, then shrink them smooth
old = Image.open(sys.argv[1]).convert("RGBA").getchannel("A")
W, H = old.size
X, Y = 603, 311            # the C's centre, doubled: (x, y) turns into (X-x, Y-y)


def bezier(p, a, b, q, n=40):
    return [tuple((1-t)**3*p[i] + 3*(1-t)**2*t*a[i] + 3*(1-t)*t*t*b[i] + t**3*q[i] for i in (0, 1))
            for t in (k / n for k in range(n + 1))]


# The top of the C: its left stem down to y=100, and the whole right-hand tip.
top = Image.new("L", old.size)
top.paste(old.crop((203, 0, 403, 100)), (203, 0))
top.paste(old.crop((300, 100, 403, 150)), (300, 100))
bottom = Image.new("L", old.size)
turned = top.rotate(180)   # about the image centre, so move it onto the C's
bottom.paste(turned, (X - (W - 1), Y - (H - 1)))

upper = (bezier((267, 98), (267, 121), (276, 127), (301.5, 137))
         + bezier((301.5, 137), (346, 154), (371.5, 168), (371.5, 213)))
spine = Image.new("L", (W * K, H * K))
edge = upper + [(X - x, Y - y) for x, y in upper]
ImageDraw.Draw(spine).polygon([((x + .5) * K, (y + .5) * K) for x, y in edge], fill=255)
spine = spine.resize(old.size, Image.BOX)

s = ImageChops.lighter(ImageChops.lighter(top, bottom), spine)
alpha = old.copy()
alpha.paste(0, (0, 0, 202, H))
alpha.paste(0, (0, 308, W, H))   # stray specks under the old letters
alpha.paste(s.crop((203, 0, 403, 308)), (4, 0))
out = Image.new("RGBA", old.size, (0, 0, 0, 0))
out.putalpha(alpha)
out.save(sys.argv[2])
