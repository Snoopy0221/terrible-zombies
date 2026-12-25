"""Makes the zombies' skin and cloth detail from noise (nothing here copies a photo or an existing
texture). Only needed again after changing it:
  blender --background --factory-startup --python assets/textures/zombies/make_zombie_detail.py
  godot --headless --path . --import
All seamless; read by shaders/zombie_skin.gdshader and shaders/zombie_cloth.gdshader.
  zombie_skin.png    RG normal (pores, creases), B veins, A blotches
  zombie_folds.png   RG normal (creases in worn cloth), B where it's torn, A stains
  zombie_weave.png   RG normal (threads), B how high the thread is
"""
import os
import bpy
import numpy as np

OUT = os.path.dirname(os.path.abspath(__file__))
rng = np.random.default_rng(1928)
N = 1024
FX, FY = np.meshgrid(np.fft.fftfreq(N) * N, np.fft.fftfreq(N) * N)


def noise(beta, lo, hi, sx=1.0, sy=1.0):
    f = np.sqrt((FX * sx) ** 2 + (FY * sy) ** 2)
    amp = np.where((f >= lo) & (f <= hi), np.maximum(f, 1e-6) ** -beta, 0.0)
    r = np.fft.ifft2(np.fft.fft2(rng.standard_normal((N, N))) * amp).real
    return (r - r.mean()) / (r.std() + 1e-9)


def step(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def warp(img, dx, dy):
    yy, xx = np.mgrid[0:N, 0:N]
    x, y = xx + dx, yy + dy
    x0, y0 = np.floor(x).astype(int), np.floor(y).astype(int)
    fx, fy = x - x0, y - y0
    g = lambda j, i: img[j % N, i % N]
    return (g(y0, x0) * (1 - fx) + g(y0, x0 + 1) * fx) * (1 - fy) + (g(y0 + 1, x0) * (1 - fx) + g(y0 + 1, x0 + 1) * fx) * fy


def cells(n):
    Y, X = np.mgrid[0:N, 0:N] / N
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


def normal(h):
    dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * 0.5
    dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * 0.5
    n = np.stack([-dx, dy, np.ones_like(h)], -1)
    return n / np.linalg.norm(n, axis=-1, keepdims=True)


def save(name, rg, b, a=None):
    img = bpy.data.images.new(name, N, N, alpha=a is not None)
    img.colorspace_settings.name = "Non-Color"
    img.alpha_mode = "CHANNEL_PACKED"
    out = np.ones((N, N, 4), np.float32)
    out[..., :2] = rg[..., :2] * 0.5 + 0.5
    out[..., 2] = np.clip(b, 0, 1)
    if a is not None:
        out[..., 3] = np.clip(a, 0, 1)
    img.pixels.foreach_set(out[::-1].ravel())
    img.filepath_raw = os.path.join(OUT, name + ".png")
    img.file_format = "PNG"
    img.save()
    print("[zombies]", name)


def ridge(lo, hi, width, bend):
    n = warp(noise(1.6, lo, hi), bend * noise(1.6, 2, 30), bend * noise(1.6, 2, 30))
    return np.exp(-np.abs(n) / width)


# Skin
e1, e2 = cells(74)
crease = 1 - step(0.0, 0.16, e2 - e1)
p1, p2 = cells(46)
pore = 1 - step(0.05, 0.20, p1)
lump = noise(1.3, 5, 40)
veins = np.maximum(ridge(2, 7, 0.035, 26), 0.6 * ridge(5, 18, 0.045, 20)) * step(-0.6, 0.8, noise(1.6, 1, 7))
blotch = 0.5 + 0.17 * noise(1.5, 1, 70)
save("zombie_skin", normal(-1.1 * crease - 2.6 * pore + 1.6 * lump + 0.5 * noise(0.5, 80, 400)), veins, blotch)

# Creased cloth: sharp little ridges running mostly one way, over soft big ones
soft = noise(1.9, 1, 14, sx=1.7)
sharp = -np.abs(warp(noise(1.6, 2, 18, sx=2.0), 40 * noise(1.7, 1, 9), 40 * noise(1.7, 1, 9)))
folds = 26 * soft + 15 * sharp + 0.7 * noise(1.0, 20, 200)
torn = 0.5 + 0.16 * noise(1.25, 3, 90, sy=0.6)
save("zombie_folds", normal(folds * 0.42), torn, 0.5 + 0.17 * noise(1.45, 1, 90))

# Threads, 128 to the tile
Y, X = np.mgrid[0:N, 0:N] / N
t = 128
a = X * t + 0.12 * noise(1.2, 3, 60)
b = Y * t + 0.12 * noise(1.2, 3, 60)
over = (np.floor(a) + np.floor(b)) % 2
hu, hv = np.abs(np.sin(np.pi * b)), np.abs(np.sin(np.pi * a))
h = np.where(over > 0, hu * (0.55 + 0.45 * hv), hv * (0.55 + 0.45 * hu)) * (0.9 + 0.12 * noise(1.0, 4, 200))
save("zombie_weave", normal(2.0 * h + 0.2 * noise(0.2, 120, 500)), h)
