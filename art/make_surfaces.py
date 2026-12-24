"""Makes the surfaces the casino's furniture, trim and walls are covered in, from noise (nothing
here copies a photo or an existing texture). Only needed again after changing it:
  blender --background --python art/make_surfaces.py
  godot --headless --path . --import
Writes two sheets to assets/textures/surfaces/, 4 x 4 tiles of 1024 px, every tile seamless
(the order is KINDS; scripts/dev/casino_surfaces.gd and shaders/surface.gdshaderinc use it):
  surface_color.png    RGB: the colour's variation (0.5 = none), A: the roughness' (0.5 = none)
  surface_shape.png    RG: normal (OpenGL), B: how deep in a hollow (1 = out in the open)
"""
import os
import bpy
import numpy as np

N = 1024
OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets", "textures", "surfaces")
KINDS = ["paint", "wood", "metal", "marble", "fabric", "leather", "plaster", "paper", "ceramic", "rough_wood", "rust", "stone",
         "ceiling_tile", "damask", "concrete", "pile"]
rng = np.random.default_rng(1931)
Y, X = np.mgrid[0:N, 0:N] / N          # v down, u along the grain
FX, FY = np.meshgrid(np.fft.fftfreq(N) * N, np.fft.fftfreq(N) * N)


def noise(beta=1.0, lo=1.0, hi=512.0, sx=1.0, sy=1.0):
    """Seamless noise, mean 0, spread 1: features from N/hi to N/lo pixels, stretched by sx, sy."""
    f = np.sqrt((FX * sx) ** 2 + (FY * sy) ** 2)
    amp = np.where((f >= lo) & (f <= hi), np.maximum(f, 1e-6) ** -beta, 0.0)
    r = np.fft.ifft2(np.fft.fft2(rng.standard_normal((N, N))) * amp).real
    return (r - r.mean()) / (r.std() + 1e-9)


def step(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def warp(img, dx, dy):
    """img read a little off (pixels), wrapping round."""
    yy, xx = np.mgrid[0:N, 0:N]
    x, y = xx + dx, yy + dy
    x0, y0 = np.floor(x).astype(int), np.floor(y).astype(int)
    fx, fy = x - x0, y - y0
    g = lambda j, i: img[j % N, i % N]
    return (g(y0, x0) * (1 - fx) + g(y0, x0 + 1) * fx) * (1 - fy) + (g(y0 + 1, x0) * (1 - fx) + g(y0 + 1, x0 + 1) * fx) * fy


def cells(n):
    """Seamless cells, n to a side: distance to the nearest centre and to the second one."""
    jx, jy = rng.random((n, n)), rng.random((n, n))
    gx, gy = X * n, Y * n
    ix, iy = np.floor(gx).astype(int), np.floor(gy).astype(int)
    d1, d2 = np.full((N, N), 9.0), np.full((N, N), 9.0)
    for oy in (-1, 0, 1):
        for ox in (-1, 0, 1):
            cx, cy = ix + ox, iy + oy
            d = np.hypot(cx + jx[cy % n, cx % n] - gx, cy + jy[cy % n, cx % n] - gy)
            d2 = np.where(d < d1, d1, np.minimum(d2, d))
            d1 = np.minimum(d1, d)
    return d1, d2


def scratches(count, length, width=0.7, along=None):
    """Thin straight scratches, 0..1."""
    out = np.zeros((N, N))
    for _ in range(count):
        a = rng.uniform(0, np.pi) if along is None else rng.normal(along, 0.12)
        l = length * rng.uniform(0.3, 1.0)
        t = np.arange(0, l, 0.5)
        bend = rng.normal(0, 0.0006) * (t - l / 2) ** 2
        x = rng.uniform(0, N) + np.cos(a) * t - np.sin(a) * bend
        y = rng.uniform(0, N) + np.sin(a) * t + np.cos(a) * bend
        s = rng.uniform(0.3, 1.0) * np.sin(np.pi * (t + 0.5) / (l + 1)) ** 0.4
        np.maximum.at(out, (np.round(y).astype(int) % N, np.round(x).astype(int) % N), s)
    f = np.exp(-(FX ** 2 + FY ** 2) * (np.pi * width / N) ** 2 * 2)
    out = np.fft.ifft2(np.fft.fft2(out) * f).real
    return np.clip(out / (out.max() + 1e-9) * 1.6, 0, 1)


def blur(img, px):
    return np.fft.ifft2(np.fft.fft2(img) * np.exp(-(FX ** 2 + FY ** 2) * (np.pi * px / N) ** 2 * 2)).real


def tint(v, warm=0.0):
    """Brightness variation v (0 = none), going warmer where it darkens."""
    return np.stack([0.5 + 0.5 * v * (1 - warm), 0.5 + 0.5 * v, 0.5 + 0.5 * v * (1 + warm)], -1)


# Each: colour (N,N,3 round 0.5), roughness (round 0.5), height in pixels.

def paint():
    peel = noise(0.6, 40, 130)
    dirt = noise(1.6, 1, 60)
    s = scratches(110, 220)
    chips = step(2.35, 2.7, noise(0.9, 8, 200)) * step(-0.2, 1.0, dirt)
    v = 0.05 * dirt + 0.015 * noise(0.2, 100, 500) + 0.10 * s - 0.55 * chips
    return tint(v, 0.1), 0.5 + 0.05 * dirt + 0.10 * s + 0.25 * chips, 0.10 * peel - 0.6 * s - 2.0 * chips


def grain(rings, pores, wob):
    wander = noise(2.0, 1, 12, sx=5.0, sy=0.8)
    r = Y * rings + wander * wob
    ring = 0.5 + 0.5 * np.sin(2 * np.pi * r + 0.6 * noise(1.4, 1, 60, sx=8.0))
    ring = ring ** 2.2
    streak = noise(0.7, 20, 4000, sx=26.0)
    pore = step(1.2, 2.2, noise(0.25, 60, 9000, sx=22.0)) * pores
    return ring, streak, pore


def wood():
    ring, streak, pore = grain(11, 1.0, 1.0)
    figure = noise(1.4, 2, 40, sx=0.7, sy=2.2)      # the shimmer across the grain
    s = scratches(60, 200)
    v = 0.16 - 0.24 * ring + 0.13 * streak - 0.40 * pore + 0.05 * figure + 0.08 * noise(1.8, 1, 8) + 0.10 * s
    return tint(v, 0.20), 0.5 + 0.06 * ring + 0.20 * pore + 0.05 * noise(1.5, 1, 40) + 0.12 * s, 0.10 * streak - 0.9 * pore - 0.7 * s


def rough_wood():
    ring, streak, pore = grain(8, 1.0, 1.4)
    crack = step(2.1, 2.7, noise(0.9, 6, 9000, sx=30.0))
    v = 0.12 - 0.22 * ring + 0.18 * streak - 0.45 * pore - 0.7 * crack + 0.10 * noise(1.8, 1, 10)
    return tint(v, 0.12), 0.55 + 0.12 * pore + 0.05 * streak, 0.9 * streak - 0.8 * ring - 2.0 * pore - 5.0 * crack


def metal():
    brush = noise(0.25, 60, 90000, sx=60.0)
    smudge = noise(1.7, 1, 50)
    s = np.maximum(scratches(240, 260, 0.6), 0.6 * scratches(300, 90, 0.6))
    pit = step(2.3, 2.9, noise(0.8, 30, 300))
    v = 0.04 * brush + 0.025 * smudge + 0.16 * s - 0.40 * pit
    return tint(v, 0.12), 0.5 + 0.05 * brush + 0.035 * smudge + 0.14 * s + 0.25 * pit, 0.05 * brush - 0.5 * s - 1.2 * pit


def shear(img, k=1):
    """Turned a little: each column moved down by k of its distance along. Stays seamless."""
    return np.stack([np.roll(img[:, i], k * i) for i in range(N)], 1)


def marble():
    wx, wy = 16 * noise(1.6, 2, 40), 16 * noise(1.6, 2, 40)
    veins = np.zeros((N, N))
    # Long broken veins, all running roughly the same way, with fine ones branching off.
    for lo, hi, w, a, k in [(1, 9, 0.05, 1.0, 1), (2, 30, 0.05, 0.5, 1), (3, 60, 0.06, 0.25, -1)]:
        n = shear(warp(noise(1.45, lo, hi, sx=2.6, sy=0.8), wx, wy), k)
        fade = shear(noise(1.5, 1, 12), k)
        veins = np.maximum(veins, a * np.exp(-np.abs(n) / (w * (1 + 0.8 * np.clip(fade, 0, 2)))) * step(-0.3, 1.2, fade))
    cloud = shear(noise(1.8, 1, 40, sx=1.8, sy=0.9))
    v = 0.09 * cloud - 0.50 * veins + 0.015 * noise(0.3, 100, 500)
    c = tint(v, 0.0)
    c[..., 0] += 0.03 * veins
    s = scratches(60, 260)
    return c, 0.5 + 0.10 * noise(1.6, 1, 60) + 0.08 * veins + 0.10 * s, -0.2 * veins - 0.3 * s

def stone():
    big = noise(1.6, 1, 60)
    fine = noise(0.35, 90, 500)
    pit = step(1.7, 2.5, noise(0.7, 40, 400))
    v = 0.09 * big + 0.05 * fine - 0.22 * pit
    return tint(v, 0.05), 0.5 + 0.05 * big + 0.12 * pit, 0.4 * noise(1.0, 12, 300) - 1.4 * pit


def concrete():
    """Cast against boards: panels a tile wide with seams and tie holes, clouds, pores, cracks, runs of damp."""
    big = noise(1.8, 1, 24)
    cloud = noise(1.2, 6, 200)
    pore = step(2.0, 2.7, noise(0.5, 60, 500))
    crack = np.exp(-np.abs(warp(noise(1.5, 1, 9), 40 * noise(1.3, 3, 60), 40 * noise(1.3, 3, 60))) / 0.005) * step(0.7, 1.5, noise(1.6, 1, 6))
    runs = step(0.9, 2.2, noise(1.3, 1, 200, sx=0.5, sy=7.0))
    edge = np.minimum(np.minimum(X, 1 - X), np.minimum(Y, 1 - Y))
    seam = np.exp(-(edge / 0.0022) ** 2)
    near = np.exp(-edge / 0.03)
    hx, hy = np.abs(np.abs(X - 0.5) - 0.25), np.abs(np.abs(Y - 0.5) - 0.25)
    hole = 1 - step(0.008, 0.0105, np.hypot(hx, hy))
    v = 0.10 * big + 0.05 * cloud + 0.02 * noise(0.2, 120, 500) - 0.25 * pore - 0.45 * crack - 0.10 * runs - 0.35 * seam - 0.06 * near - 0.45 * hole
    return tint(v, 0.08), 0.5 + 0.04 * cloud - 0.06 * runs + 0.1 * hole, 0.5 * cloud - 1.4 * pore - 2.0 * crack - 2.4 * seam - 3.0 * hole


def ceiling_tile():
    """Mineral-fibre tiles: flat, peppered with pinholes and short worm marks."""
    worm = step(1.35, 1.75, noise(0.75, 40, 230)) * step(-0.4, 0.4, noise(1.0, 8, 60))
    hole = step(2.0, 2.5, noise(0.2, 90, 400))
    stain = noise(1.9, 1, 14)
    tide = np.exp(-np.abs(stain - 1.5) / 0.06)
    v = 0.03 * noise(1.4, 2, 80) - 0.24 * worm - 0.22 * hole - 0.10 * step(1.4, 1.7, stain) - 0.10 * tide
    return tint(v, 0.14), 0.55 + 0.0 * v, -1.5 * worm - 1.3 * hole


def damask():
    """Old patterned wallpaper: a mirrored ornament in a half-drop, raised a hair off the paper."""
    col = np.floor(X * 2)
    u = np.abs((X * 2) % 1 - 0.5) * 2
    v = (Y + 0.5 * (col % 2)) % 1
    y = np.abs(v - 0.5) * 2
    r = np.hypot(u, y * 1.15)
    a = np.arctan2(y * 1.15, u)
    bud = r - (0.20 + 0.07 * np.cos(6 * a))
    leaf = np.abs(r - (0.40 + 0.10 * np.cos(4 * a) + 0.03 * np.cos(12 * a))) - 0.035
    curl = np.abs(np.hypot(u - 0.52, y - 0.55) - 0.16) - 0.028
    ogee = np.abs(u - (0.5 + 0.44 * np.cos(np.pi * y))) - 0.022
    tip = np.hypot(u * 1.8, y - 0.86) - 0.10
    d = np.minimum.reduce([np.maximum(bud, 0.07 - r), leaf, curl, ogee, tip])
    m = 1 - step(-0.006, 0.010, d)
    fibre = noise(0.5, 60, 700, sx=3.0)
    stain = noise(1.9, 1, 16)
    tide = np.exp(-np.abs(stain - 1.1) / 0.05)
    rub = step(-0.9, 0.6, noise(1.5, 2, 60))
    m = m * (0.35 + 0.65 * rub)
    val = 0.26 * m + 0.03 * fibre + 0.06 * stain - 0.12 * tide
    return tint(val, 0.12), 0.55 - 0.16 * m - 0.03 * stain, 0.22 * fibre + 0.9 * blur(m, 2)


def pile():
    """Cut carpet: tufts, brushed this way and that by feet."""
    tuft = noise(0.15, 130, 512)
    brushed = noise(1.5, 3, 30, sx=1.6)
    worn = noise(1.8, 1, 12)
    v = 0.075 * tuft + 0.05 * brushed + 0.05 * worn
    return tint(v, 0.03), 0.6 + 0.02 * worn, 1.1 * noise(0.4, 60, 400)

def fabric():
    t = 112
    wob = 0.10 * noise(1.2, 3, 60)
    a, b = X * t + wob, Y * t + 0.10 * noise(1.2, 3, 60)
    over = (np.floor(a) + np.floor(b)) % 2          # which thread is on top
    hu, hv = np.abs(np.sin(np.pi * b)), np.abs(np.sin(np.pi * a))
    h = np.where(over > 0, hu * (0.55 + 0.45 * hv), hv * (0.55 + 0.45 * hu))
    fuzz = noise(0.2, 120, 512)
    worn = noise(1.7, 1, 24)
    v = 0.34 * (h - 0.62) + 0.06 * fuzz + 0.09 * worn
    return tint(v, 0.03), 0.55 + 0.05 * worn - 0.05 * h, 2.6 * h + 0.35 * fuzz


def leather():
    d1, d2 = cells(58)
    e1, e2 = cells(21)
    pebble = step(0.0, 0.34, d2 - d1)
    crease = 1 - step(0.0, 0.07, np.abs(warp(noise(1.5, 2, 24), 30 * noise(1.8, 1, 9), 30 * noise(1.8, 1, 9))))
    worn = step(0.4, 1.8, noise(1.7, 1, 18))
    v = 0.14 * (pebble - 0.75) - 0.24 * crease + 0.16 * worn + 0.04 * noise(1.5, 1, 50)
    return tint(v, 0.12), 0.5 - 0.10 * worn + 0.16 * (1 - pebble) + 0.1 * crease, 1.9 * pebble - 1.6 * crease + 0.4 * step(0, 0.3, e2 - e1)


def plaster():
    big = noise(1.8, 1, 30)
    trowel = noise(1.3, 5, 130)
    pit = step(2.3, 3.0, noise(0.6, 40, 400))
    crack = np.exp(-np.abs(warp(noise(1.5, 1, 9), 40 * noise(1.3, 3, 60), 40 * noise(1.3, 3, 60))) / 0.006) * step(0.6, 1.4, noise(1.6, 1, 6))
    v = 0.05 * big + 0.02 * trowel + 0.012 * noise(0.2, 120, 500) - 0.18 * pit - 0.55 * crack
    return tint(v, 0.10), 0.55 + 0.03 * trowel, 0.55 * trowel + 0.10 * noise(0.5, 60, 400) - 1.0 * pit - 2.5 * crack


def paper():
    fibre = noise(0.5, 60, 700, sx=3.0) + 0.6 * noise(0.5, 60, 700, sy=3.0)
    stain = noise(1.9, 1, 16)
    bubble = step(1.3, 2.4, noise(1.4, 4, 24))
    tide = np.exp(-np.abs(stain - 0.9) / 0.05)       # the rim an old damp patch leaves
    v = 0.035 * fibre + 0.07 * stain - 0.13 * tide - 0.05 * step(0.9, 1.0, stain)
    return tint(v, 0.18), 0.55 - 0.05 * stain, 0.28 * fibre + 2.2 * blur(bubble, 5)


def ceramic():
    d1, d2 = cells(26)
    craze = 1 - step(0.0, 0.022, d2 - d1)
    craze = craze * step(-0.2, 1.2, noise(1.6, 1, 10))
    smudge = noise(1.6, 1, 60)
    v = 0.035 * smudge - 0.20 * craze
    return tint(v, 0.15), 0.5 + 0.16 * smudge + 0.12 * craze, 0.12 * noise(1.6, 2, 30) - 0.25 * craze


def rust():
    big = noise(1.5, 1, 80)
    patch = step(0.2, 1.1, big)
    fine = noise(0.6, 30, 500)
    c = tint(-0.22 * patch + 0.07 * fine + 0.05 * noise(1.6, 1, 40), 0.0)
    c[..., 0] += 0.20 * patch
    c[..., 2] -= 0.16 * patch
    s = scratches(140, 200)
    return c, 0.5 + 0.28 * patch + 0.1 * s, patch * (0.7 * fine + 0.8) - 0.5 * s


def main():
    color = np.zeros((4 * N, 4 * N, 4), np.float32)
    shape = np.ones((4 * N, 4 * N, 4), np.float32)
    for i, kind in enumerate(KINDS):
        c, r, h = globals()[kind]()
        c = c + (0.5 - c.mean((0, 1)))              # the material's own colour stays the average
        dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * 0.5
        dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * 0.5
        n = np.stack([-dx, dy, np.ones_like(h)], -1)
        n /= np.linalg.norm(n, axis=-1, keepdims=True)
        hollow = np.clip(1 + (h - blur(h, 9)) * 0.30, 0, 1)
        j, k = i // 4, i % 4
        at = (slice(j * N, (j + 1) * N), slice(k * N, (k + 1) * N))
        color[at] = np.concatenate([np.clip(c, 0, 1), np.clip(r, 0, 1)[..., None]], -1)
        shape[at] = np.concatenate([n[..., :2] * 0.5 + 0.5, hollow[..., None], np.ones_like(hollow)[..., None]], -1)
        print("[surfaces]", kind, "colour %.2f-%.2f" % (c.min(), c.max()), "height %.1f" % (h.max() - h.min()))
    os.makedirs(OUT, exist_ok=True)
    for name, data, alpha in [("surface_color", color, True), ("surface_shape", shape, False)]:
        img = bpy.data.images.new(name, 4 * N, 4 * N, alpha=alpha, float_buffer=False)
        img.colorspace_settings.name = "Non-Color"
        img.alpha_mode = "CHANNEL_PACKED"
        img.pixels.foreach_set(data[::-1].ravel())
        img.filepath_raw = os.path.join(OUT, name + ".png")
        img.file_format = "PNG"
        img.save()
    print("[surfaces] saved to", OUT)


main()
