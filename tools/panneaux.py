"""Planche des panneaux routiers français, dessinés à la cote : assets/reims/panneaux.png (4 x 3 cases de 256 px). Dépendance : pillow."""
from PIL import Image, ImageDraw, ImageFont
S = 1024; o = Image.new('RGBA', (4 * S, 3 * S), (128, 128, 128, 0)); R, B, W, K, Y = (196, 12, 22, 255), (18, 74, 158, 255), (244, 244, 240, 255), (20, 20, 22, 255), (250, 200, 20, 255)
F = lambda s: ImageFont.truetype('assets/fonts/BarlowCondensed-SemiBold.ttf', s)
def case(i):
    im = Image.new('RGBA', (S, S), (0, 0, 0, 0)); return im, ImageDraw.Draw(im)
def put(i, im): o.paste(im, ((i % 4) * S, (i // 4) * S))
C = S // 2; disc = lambda d, r, c: d.ellipse((C - r, C - r, C + r, C + r), fill=c)
def txt(d, t, s, c, y=0): d.text((C, C + y), t, font=F(s), fill=c, anchor='mm')
def bonh(d, x, y, k, c):      # silhouette qui marche
    L = lambda p, w: d.line([(x + a * k, y + b * k) for a, b in p], fill=c, width=int(w * k), joint='curve')
    d.ellipse((x - 9 * k + 4 * k, y - 78 * k, x + 13 * k, y - 60 * k), fill=c); L([(2, -56), (-2, -18)], 17); L([(-2, -20), (14, 6), (12, 36)], 9); L([(-2, -20), (-14, 8), (-30, 32)], 9); L([(2, -52), (20, -38), (30, -26)], 7); L([(2, -52), (-16, -38), (-20, -18)], 7)
im, d = case(0); d.rounded_rectangle((90, 30, S - 90, S - 30), 50, fill=W, outline=K, width=10); d.ellipse((C - 290, 90, C + 290, 670), fill=R); d.ellipse((C - 225, 155, C + 225, 605), fill=W); txt(d, '30', 400, K, -140); txt(d, 'ZONE', 230, K, 310); put(0, im)
im, d = case(1); disc(d, 490, W); disc(d, 470, R); d.rectangle((C - 340, C - 80, C + 340, C + 80), fill=W); put(1, im)
im, d = case(2); d.rounded_rectangle((20, 20, S - 20, S - 20), 50, fill=W); d.rounded_rectangle((45, 45, S - 45, S - 45), 35, fill=B); d.polygon([(C, 130), (C + 230, 430), (C + 85, 430), (C + 85, 890), (C - 85, 890), (C - 85, 430), (C - 230, 430)], fill=W); put(2, im)
im, d = case(3); d.rounded_rectangle((20, 20, S - 20, S - 20), 50, fill=W); d.rounded_rectangle((45, 45, S - 45, S - 45), 35, fill=B); d.polygon([(C, 120), (S - 110, S - 120), (110, S - 120)], fill=W)
for a in range(5): x = 230 + a * 130; d.polygon([(x, S - 150), (x + 62, S - 150), (x + 80, S - 260), (x + 30, S - 260)], fill=K)
bonh(d, C, 640, 4.4, K); put(3, im)
im, d = case(4); d.rounded_rectangle((20, 20, S - 20, S - 20), 50, fill=W); d.rounded_rectangle((45, 45, S - 45, S - 45), 35, fill=B); txt(d, 'P', 900, W, -20); put(4, im)
im, d = case(5); disc(d, 490, W); disc(d, 470, R); disc(d, 375, B); d.line((C - 300, C - 300, C + 300, C + 300), fill=R, width=95); put(5, im)
im, d = case(6); disc(d, 490, W); disc(d, 470, R); disc(d, 375, W); txt(d, '50', 560, K, -10); put(6, im)
im, d = case(7); d.polygon([(C, 15), (S - 15, C), (C, S - 15), (15, C)], fill=W); d.polygon([(C, 150), (S - 150, C), (C, S - 150), (150, C)], fill=Y); put(7, im)
import math
im, d = case(8); q = [(C + r * math.cos(math.pi / 8 + k * math.pi / 4), C + r * math.sin(math.pi / 8 + k * math.pi / 4)) for r in (505,) for k in range(8)]; d.polygon(q, fill=W); d.polygon([(C + (x - C) * .94, C + (y - C) * .94) for x, y in q], fill=R); txt(d, 'STOP', 440, W, -10); put(8, im)
im, d = case(9); T = [(15, 90), (S - 15, 90), (C, S - 60)]; d.polygon(T, fill=R); d.polygon([(185, 185), (S - 185, 185), (C, S - 245)], fill=W); put(9, im)
im, d = case(10); d.rounded_rectangle((20, 20, S - 20, S - 20), 50, fill=W); d.rounded_rectangle((45, 45, S - 45, S - 45), 35, fill=B); d.rounded_rectangle((250, 200, S - 250, 760), 60, fill=W); d.rectangle((310, 270, S - 310, 500), fill=B); d.ellipse((320, 600, 400, 680), fill=B); d.ellipse((S - 400, 600, S - 320, 680), fill=B); d.line((300, 860, 400, 760), fill=W, width=36); d.line((S - 300, 860, S - 400, 760), fill=W, width=36); put(10, im)
im, d = case(11); g = (12, 150, 62, 255)
d.rectangle((C - 165, 40, C + 165, S - 40), fill=g); d.rectangle((40, C - 165, S - 40, C + 165), fill=g); d.rectangle((C - 110, 95, C + 110, S - 95), outline=W, width=22); d.rectangle((95, C - 110, S - 95, C + 110), outline=W, width=22); d.rectangle((C - 98, C - 98, C + 98, C + 98), fill=g); put(11, im)
o.resize((1024, 768), Image.LANCZOS).save('assets/reims/panneaux.png', optimize=True)
