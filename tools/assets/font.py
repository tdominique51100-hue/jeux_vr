"""Signed-distance font atlas: 0 = Roboto Condensed (text), 1 = Rye (titles). Both under open licences."""
import os, urllib.request
import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy.ndimage import distance_transform_edt as edt
from common import CACHE, OUT, write_raw

URL = ["https://fonts.gstatic.com/s/robotocondensed/v31/ieVo2ZhZI2eCN5jzbjEETS9weq8-_d6T_POl0fRJeyWAovBJ.ttf", "https://fonts.gstatic.com/s/rye/v17/r05XGLJT86YDFg.ttf"]
CHARS = [chr(c) for c in range(32, 127)] + list("àâäçéèêëîïôöùûüÿœæÀÂÄÇÉÈÊËÎÏÔÖÙÛÜŸŒÆ«»‹›’‘“”…–—°•€")
W, H, PX, PAD, UP = 1024, 1024, 52, 6, 4

def main():
    os.makedirs(CACHE, exist_ok=True)
    atlas = np.zeros((H, W), np.uint8); x = y = row = 0; lines = []
    for f, url in enumerate(URL):
        path = f"{CACHE}/font{f}.ttf"
        if not os.path.exists(path): urllib.request.urlretrieve(url, path)
        font = ImageFont.truetype(path, PX * UP)
        cap = -font.getbbox("H", anchor="ls")[1] / UP
        missing = font.getmask("\uffff").getbbox()
        for ch in CHARS:
            b = font.getbbox(ch, anchor="ls"); adv = font.getlength(ch) / UP
            if ch == " " or b[2] <= b[0]: lines.append(f"{f} {ord(ch)} 0 0 0 0 0 0 0 0 {adv/cap:.4f}"); continue
            w, h = b[2] - b[0], b[3] - b[1]; gw, gh = -(-w // UP) + 2*PAD, -(-h // UP) + 2*PAD
            im = Image.new("L", (gw * UP, gh * UP)); ImageDraw.Draw(im).text((PAD*UP - b[0], PAD*UP - b[1]), ch, font=font, fill=255, anchor="ls")
            a = np.asarray(im) > 127; d = (edt(a) - edt(~a)) / UP
            d = d.reshape(gh, UP, gw, UP).mean((1, 3)); s = np.clip(0.5 + d / (2 * PAD), 0, 1)
            if x + gw > W: x, y, row = 0, y + row, 0
            assert y + gh <= H, "atlas plein"
            atlas[y:y+gh, x:x+gw] = np.round(s * 255)
            x0, y1 = (b[0] / UP - PAD) / cap, (-b[1] / UP + PAD) / cap
            lines.append(f"{f} {ord(ch)} {x/W:.6f} {y/H:.6f} {(x+gw)/W:.6f} {(y+gh)/H:.6f} {x0:.4f} {y1-gh/cap:.4f} {x0+gw/cap:.4f} {y1:.4f} {adv/cap:.4f}")
            x += gw; row = max(row, gh)
    write_raw("font", atlas[..., None], 0x8229, 0x1903, 0x1401)
    open(f"{OUT}/font.txt", "w").write("\n".join(lines) + "\n"); print("police :", len(lines), "glyphes")
main()
