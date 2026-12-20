"""Draws the slot machine's reel window texture (assets/models/casino/slot_reels.png):
three grimy cream reels showing 7s, BARs and cherries, dark gaps between them,
and a dirty, scratched glass sheen on top.

    python tools/make_slot_reels.py
"""
import os
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

W, H = 768, 384
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "models", "casino", "slot_reels.png")
img = Image.new("RGB", (W, H), (12, 10, 10))
d = ImageDraw.Draw(img)
rng = np.random.default_rng(3)
reel_w = W // 3
symbols = [["7", "BAR", "CH"], ["CH", "7", "BAR"], ["BAR", "BAR", "7"]]
for i in range(3):
    x0 = i * reel_w + 10
    x1 = (i + 1) * reel_w - 10
    # reel face, shaded darker toward top and bottom (it's a drum)
    for y in range(H):
        t = abs(y / H - 0.5) * 2
        c = int(205 - 120 * t * t)
        d.line([(x0, y), (x1, y)], fill=(c, int(c * 0.93), int(c * 0.78)))
    for j, s in enumerate(symbols[i]):
        cy = int(H * (j + 0.5) / 3)
        cx = (x0 + x1) // 2
        if s == "7":
            d.polygon([(cx - 40, cy - 45), (cx + 42, cy - 45), (cx - 5, cy + 48), (cx - 30, cy + 48), (cx + 8, cy - 25), (cx - 40, cy - 25)], fill=(170, 20, 20))
        elif s == "BAR":
            d.rectangle([cx - 55, cy - 24, cx + 55, cy + 24], fill=(25, 22, 20))
            d.rectangle([cx - 46, cy - 15, cx + 46, cy + 15], fill=(215, 200, 160))
            d.text((cx - 18, cy - 7), "BAR", fill=(25, 22, 20))
        else:
            for dx in (-18, 18):
                d.ellipse([cx + dx - 18, cy - 5, cx + dx + 18, cy + 31], fill=(160, 15, 25))
            d.line([(cx - 18, cy), (cx, cy - 40), (cx + 18, cy)], fill=(40, 90, 30), width=5)
img = img.filter(ImageFilter.GaussianBlur(0.8))
a = np.asarray(img).astype(float) / 255
# Grime and a dirty glass sheen.
yy, xx = np.mgrid[0:H, 0:W] / np.array([H, W])[:, None, None]
grime = rng.random((H // 8, W // 8))
grime = np.asarray(Image.fromarray((grime * 255).astype(np.uint8)).resize((W, H), Image.BICUBIC)) / 255
a *= (0.55 + 0.45 * grime)[..., None]
sheen = np.clip(1 - np.abs(xx - yy * 0.6 - 0.25) * 6, 0, 1) * 0.12
a = np.clip(a + sheen[..., None], 0, 1)
for _ in range(40):   # scratches
    x, y = rng.integers(0, W), rng.integers(0, H)
    l = rng.integers(20, 120); ang = rng.uniform(0, np.pi)
    for t in range(l):
        px, py = int(x + np.cos(ang) * t), int(y + np.sin(ang) * t)
        if 0 <= px < W and 0 <= py < H:
            a[py, px] = np.minimum(a[py, px] + 0.15, 1)
Image.fromarray((a * 255).astype(np.uint8)).save(OUT)
print("wrote", OUT)
