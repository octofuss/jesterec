"""
jesterec app icon, hand-drawn pixel art on a 32×32 grid inside a white macOS squircle.
A bold italic pixel "j" (lightly bit-crushed edges) with sparkles bursting out of it.
  variant "star": the dot of the j is a 4-point sparkle star, smaller sparkles fly up and to the right
  variant "hat":  the dot of the j is a three-pointed jester's hat with bells, sparkles flying off
  variant "crisp": an upright, solid pixel j (no crushed edges), centred, with sparkles on top (the app icon)
python3 tools/make_icon.py <star|hat> <out.png> [size]
"""
import sys, math
from PIL import Image, ImageDraw, ImageFilter

variant = sys.argv[1]; out = sys.argv[2]; SIZE = int(sys.argv[3]) if len(sys.argv) > 3 else 1024
S = 1024; N = 36; C = S / N
INK = (37, 41, 35); SAGE = (163, 184, 160); SAGE_D = (101, 125, 101); SAGE_S = (220, 231, 217); SAGE_P = (238, 243, 236)
RED = (233, 163, 160); RED_D = (169, 95, 92); RED_S = (245, 213, 209); WHITE = (255, 255, 255)

J = [  # '#' solid ink, '+' crushed (lighter) ink
    "...#######..",
    ".....####+..",
    ".....###....",
    ".....###....",
    "....+###....",
    "....###.....",
    "....###.....",
    "...+###.....",
    "...###......",
    "...###......",
    "..+###......",
    "..###.......",
    "#.###.......",
    "#####.......",
    "+###+.......",
]
JX, JY = 9, 16    # top-left of the j on the grid

def mix(c, a):  # colour c at opacity a over white
    return tuple(int(c[i] * a + 255 * (1 - a)) for i in range(3))

cells = {}
def px(x, y, c): cells[(x, y)] = c

for y, row in enumerate(J):
    for x, ch in enumerate(row):
        if ch == '#': px(JX + x, JY + y, INK)
        elif ch == '+': px(JX + x, JY + y, mix(INK, 0.45))

def sparkle(cx, cy, r, color, core):
    """classic pixel sparkle: long thin arms, small diamond core"""
    for k in range(-r, r + 1):
        px(cx + k, cy, color); px(cx, cy + k, color)
    if r >= 3:
        for dx, dy in ((-1, 0), (1, 0), (0, -1), (0, 1), (-1, -1), (1, -1), (-1, 1), (1, 1)):
            if abs(dx) + abs(dy) == 1 or r >= 4: px(cx + dx, cy + dy, color)
        px(cx - 1, cy - 1, mix(color, 0.5)); px(cx + 1, cy - 1, mix(color, 0.5)); px(cx - 1, cy + 1, mix(color, 0.5)); px(cx + 1, cy + 1, mix(color, 0.5))
    px(cx, cy, core)

tx, ty = JX + 8, JY - 5   # where the j's dot belongs (above the stem)

J_CRISP = [
    "...####..",
    "....###..",
    "....###..",
    "....###..",
    "....###..",
    "....###..",
    "....###..",
    "....###..",
    "....###..",
    "....###..",
    "##..###..",
    "#######..",
    ".#####...",
]
if variant == 'crisp':
    cells.clear()
    CX, CY = 13, 17
    for y, row in enumerate(J_CRISP):
        for x, ch in enumerate(row):
            if ch == '#': px(CX + x, CY + y, INK)
    sx = CX + 5           # centre of the stem
    sparkle(sx, CY - 5, 3, RED, RED_D)              # the dot: a sparkle star
    sparkle(sx - 6, CY - 8, 2, SAGE, SAGE_D)
    sparkle(sx + 6, CY - 8, 1, RED, RED)
    for (x, y, c) in ((sx - 2, CY - 11, RED_S), (sx + 3, CY - 12, SAGE), (sx + 8, CY - 4, SAGE_S), (sx - 8, CY - 3, RED_S), (sx + 4, CY - 2, RED_S)):
        px(x, y, c)


if variant == 'crisp':
    pass
elif variant == 'star':
    sparkle(tx, ty, 3, RED, RED_D)
    sparkle(tx + 6, ty - 4, 2, SAGE, SAGE_D)
    sparkle(tx + 9, ty + 1, 1, RED, RED)
    for (x, y, c) in ((tx + 2, ty - 6, RED_S), (tx + 9, ty - 6, SAGE), (tx - 5, ty - 2, SAGE), (tx + 6, ty + 4, RED_S), (tx - 4, ty + 3, RED_S)):
        px(x, y, c)
else:
    # a jester's cap: two floppy side points drooping to bells, a middle point with its own bell
    HAT = [
        "......b......",
        ".....SSS.....",
        ".RRR.SSS.RRR.",
        "R..RRSSSRR..R",
        "b..RRRSRRR..b",
        "...RRRRRRR...",
        "...DDDDDDD...",
    ]
    colors = {"R": RED, "S": SAGE, "D": RED_D}
    hx, hy = tx - 6, JY - 2 - (len(HAT) - 1)
    for y, row in enumerate(HAT):
        for x, ch in enumerate(row):
            if ch in colors: px(hx + x, hy + y, colors[ch])
            elif ch == "b": px(hx + x, hy + y, RED_D if x == 6 else SAGE_D)
    sparkle(tx + 8, hy + 1, 2, RED, RED_D)
    sparkle(tx - 8, hy + 2, 1, SAGE, SAGE_D)
    for (x, y, c) in ((tx + 4, hy - 2, SAGE), (tx - 3, hy - 2, RED_S), (tx + 10, hy + 5, SAGE_S), (tx - 9, hy + 6, RED_S)):
        px(x, y, c)

def squircle(size, n=5.0, inset=0.0):
    a = size / 2 - inset; c = size / 2; pts = []
    for i in range(1440):
        t = 2 * math.pi * i / 1440; ct, st = math.cos(t), math.sin(t)
        pts.append((c + a * math.copysign(abs(ct) ** (2 / n), ct), c + a * math.copysign(abs(st) ** (2 / n), st)))
    return pts

art = Image.new('RGB', (S, S), WHITE)
ad = ImageDraw.Draw(art)
# faint wash: pale sage at the top fading to white, a hint of pink at the bottom
for y in range(S):
    t = y / S
    base = [WHITE[i] + (SAGE_P[i] - WHITE[i]) * max(0, 1 - t * 1.6) + (RED_S[i] - WHITE[i]) * max(0, t - 0.75) * 0.6 for i in range(3)]
    ad.line([(0, y), (S, y)], fill=tuple(int(v) for v in base))
for (x, y), c in cells.items():
    ad.rectangle((x * C, y * C, (x + 1) * C - 1, (y + 1) * C - 1), fill=c)

body = squircle(S, 5, 100)
mask = Image.new('L', (S, S), 0); ImageDraw.Draw(mask).polygon(body, fill=255)
shadow = Image.new('L', (S, S), 0); ImageDraw.Draw(shadow).polygon(body, fill=60)
shadow = shadow.filter(ImageFilter.GaussianBlur(16))
canvas = Image.new('RGBA', (S, S), (0, 0, 0, 0))
canvas.paste(Image.new('RGBA', (S, S), INK + (255,)), (0, 12), shadow)
canvas.paste(art, (0, 0), mask)
ImageDraw.Draw(canvas).line(body + [body[0]], fill=SAGE_S + (255,), width=4)
canvas.resize((SIZE, SIZE), Image.LANCZOS).save(out)
print('ok', out)
