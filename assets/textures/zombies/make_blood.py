"""Makes the blood, wounds and hair the zombies use, from noise (nothing here copies a photo or an
existing texture). Only needed again after changing it:
  blender --background --factory-startup --python assets/textures/zombies/make_blood.py
  godot --headless --path . --import

For the marks Gore paints with decals (scripts/zombies/gore.gd), one picture each, in blood/:
  <kind>_<n>.png        colour and shape
  <kind>_<n>_n.png      (pools and wounds) normal: the swell of the wet part, the lip of a wound
  <kind>_<n>_orm.png    (the same) R 1, G how rough, B 0: wet in the middle, dry at the rim
For blood on the map (shaders/blood_floor.gdshader), a sheet of 4 x 2:
  blood_floor.png       three pools and a spatter; two drag marks, footprints, drops
  blood_floor_n.png     RG normal, B how rough
For hair (shaders/zombie_hair.gdshader):
  zombie_hair.png       R strands (running down), G clumps, B patches, A how long each strand is
"""
import os
import bpy
import numpy as np

OUT = os.path.dirname(os.path.abspath(__file__))
rng = np.random.default_rng(1931)


def noise(h, w, lo, hi, beta=1.6, sx=1.0, sy=1.0):
    """Seamless noise, mean 0 and spread 1. lo..hi: waves across the picture; sx, sy stretch it."""
    fx, fy = np.meshgrid(np.fft.fftfreq(w) * w, np.fft.fftfreq(h) * h)
    f = np.sqrt((fx * sx) ** 2 + (fy * sy) ** 2)
    amp = np.where((f >= lo) & (f <= hi), np.maximum(f, 1e-6) ** -beta, 0.0)
    r = np.fft.ifft2(np.fft.fft2(rng.standard_normal((h, w))) * amp).real
    return (r - r.mean()) / (r.std() + 1e-9)


def step(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def mix(a, b, t):
    t = t[..., None] if np.ndim(a) > np.ndim(t) or np.ndim(b) > np.ndim(t) else t
    return a * (1 - t) + b * t


def grid(h, w):
    y, x = np.mgrid[0:h, 0:w]
    return (x + 0.5) / w - 0.5, (y + 0.5) / h - 0.5


def normal(h):
    """From a height in pixels."""
    dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * 0.5
    dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * 0.5
    n = np.stack([-dx, dy, np.ones_like(h)], -1)
    return n / np.linalg.norm(n, axis=-1, keepdims=True)


def srgb(c):
    c = np.clip(c, 0, 1)
    return np.where(c < 0.0031308, c * 12.92, 1.055 * c ** (1 / 2.4) - 0.055)


def save(name, rgb, a=None):
    h, w = rgb.shape[:2]
    img = bpy.data.images.new(name, w, h, alpha=a is not None)
    img.colorspace_settings.name = "Non-Color"
    img.alpha_mode = "CHANNEL_PACKED"
    out = np.ones((h, w, 4), np.float32)
    out[..., :3] = np.clip(rgb, 0, 1)
    if a is not None:
        out[..., 3] = np.clip(a, 0, 1)
    img.pixels.foreach_set(out[::-1].ravel())
    img.filepath_raw = os.path.join(OUT, name + ".png")
    img.file_format = "PNG"
    img.save()
    bpy.data.images.remove(img)


# Linear colours: a film of it, the depth of a pool, and dried.
THIN = np.array([0.120, 0.0050, 0.0045])
DEEP = np.array([0.042, 0.0014, 0.0016])
DRY = np.array([0.046, 0.0105, 0.0060])


def paint(d, dryness=0.35, film=0.0, rim=0.012):
    """Blood where d > 0 (d: how far in from the edge, as a share of the picture).
    Gives colour, alpha, height (px) and roughness."""
    h, w = d.shape
    px = 1.0 / w
    a = step(-px * 0.8, px * 1.0, d)
    lump = noise(h, w, 2, 26, 1.5)
    fine = noise(h, w, 20, 160, 0.8)
    deep = step(0.004, 0.060, d + lump * 0.006)
    # Dried from the edge in, in tongues, with a dark line where it stopped.
    dry = 1 - step(0.0, 0.035 * (0.4 + dryness * 2), d + lump * 0.010 + fine * 0.002)
    dry = np.maximum(dry, step(1.35 - dryness * 1.2, 1.9 - dryness, lump * 0.7 + fine * 0.25))
    line = np.exp(-((d - rim * 0.35) / (rim * 0.45)) ** 2)
    c = mix(THIN[None, None] * (0.85 + 0.2 * fine[..., None] * 0.5), DEEP[None, None], deep)
    c = mix(c, DRY[None, None] * (1 + 0.25 * fine[..., None]), dry * 0.85)
    c = mix(c, DRY[None, None] * 0.45, line * 0.8)
    c = np.maximum(c, 0)
    swell = step(0.0, 0.028, d) * 5.0 * (1 - dry * 0.6) + dry * fine * 0.20 + deep * noise(h, w, 1, 5, 2) * 0.6
    rough = mix(0.13 + 0.05 * step(-1, 1, lump), 0.80 + 0.06 * fine, dry)
    rough = mix(0.62, rough, step(0.0, 0.030, d))
    return c, a, swell * (w / 512), rough


def blob(h, w, cx, cy, r, wobble=1.0, squash=1.0, turn=0.0):
    x, y = grid(h, w)
    y = y * h / w
    x, y = x - cx, y - cy
    x, y = x * np.cos(turn) + y * np.sin(turn), (-x * np.sin(turn) + y * np.cos(turn)) * squash
    x = x + noise(h, w, 1, 6, 1.7) * 0.022 * wobble
    y = y + noise(h, w, 1, 6, 1.7) * 0.022 * wobble
    e = noise(h, w, 2, 40, 1.45) * 0.017 * wobble
    return r - np.hypot(x, y) + e


def drops(d, count, r0, r1, near, far, cx=0.0, cy=0.0, long=1.0):
    """Drops flung out round (cx, cy); the further, the smaller and longer."""
    h, w = d.shape
    x, y = grid(h, w)
    y = y * h / w
    for _ in range(count):
        a = rng.random() * 2 * np.pi
        t = rng.random() ** 1.5
        q = near + (far - near) * t
        r = (r0 + (r1 - r0) * rng.random() ** 2.5) * (1 - 0.5 * t)
        dx, dy = x - cx - np.cos(a) * q, y - cy - np.sin(a) * q
        u, v = dx * np.cos(a) + dy * np.sin(a), -dx * np.sin(a) + dy * np.cos(a)
        s = 1 + (long - 1) * rng.random()
        d = np.maximum(d, r - np.hypot(u / s, v * (1 + 0.2 * rng.random())))
    return d


def pool(px, r=0.27, kind=0):
    d = blob(px, px, 0, 0, r, 1.5, 1.15, rng.random() * 3)
    for _ in range(4 + kind):      # lobes that ran together
        a = rng.random() * 6.28
        q = r * rng.uniform(0.55, 0.95)
        d = np.maximum(d, blob(px, px, np.cos(a) * q, np.sin(a) * q, r * rng.uniform(0.22, 0.5), 1.2))
    d = drops(d, 9, 0.003, 0.020, r + 0.06, 0.46)
    x, y = grid(px, px)
    return np.minimum(d, 0.485 - np.hypot(x, y))


def splat(px):
    """A gout that hit the floor: a ragged mass of a few lobes, thrown mostly one way, a couple
    of short tongues, and drops that get smaller and longer the further they flew."""
    r = rng.uniform(0.085, 0.13)
    x, y = grid(px, px)
    way = rng.random() * 6.28
    d = blob(px, px, 0, 0, r, 1.6, rng.uniform(1.0, 1.3), way)
    for _ in range(rng.integers(3, 6)):
        a = way + rng.normal() * 0.9
        off = r * rng.uniform(0.6, 1.5)
        d = np.maximum(d, blob(px, px, off * np.cos(a), off * np.sin(a), r * rng.uniform(0.3, 0.65), 1.6))
    for _ in range(rng.integers(1, 4)):
        a = way + rng.normal() * 0.6
        far = r * rng.uniform(1.5, 2.4)
        u, v = x * np.cos(a) + y * np.sin(a), -x * np.sin(a) + y * np.cos(a)
        v = v + noise(px, px, 1, 5, 2) * 0.008
        wide = 0.030 * np.clip(1 - u / far, 0, 1)
        d = np.maximum(d, np.where((u > 0) & (u < far), wide - np.abs(v), -1))
    d = drops(d, 26, 0.002, 0.010, r + 0.02, 0.30, long=1.5)
    for _ in range(38):
        a = way + rng.normal() * 0.65
        far = r + rng.random() ** 1.4 * (0.45 - r)
        size = rng.uniform(0.003, 0.013) * (1.25 - far * 1.8)
        u, v = x * np.cos(a) + y * np.sin(a), -x * np.sin(a) + y * np.cos(a)
        d = np.maximum(d, size * (1 - np.hypot((u - far) / (size * (1 + far * 3.5)), v / size)))
    return np.minimum(d, 0.49 - np.hypot(x, y))


def smear(h, w, tracks=((0.0, 0.34),), heavy=1.0):
    """Dragged along y: streaks that skip and run dry. Gives a coverage like d."""
    x, y = grid(h, w)
    streak = noise(h, w, 3, 120, 0.75, sx=1.0, sy=14.0)
    patch = noise(h, w, 1, 12, 1.4, sy=2.5)
    bend = noise(h, w, 1, 3, 2, sx=6) * 0.012
    d = np.full((h, w), -1.0)
    for cx, half in tracks:
        side = 1 - np.abs(x + bend - cx) / half
        # each streak starts and stops where it likes
        e0, e1 = (0.10 + 0.075 * noise(4, w, 2, 90, 0.7, sy=99)[:1] for _ in range(2))
        ends = np.minimum(y + 0.5 - np.clip(e0, 0.01, 0.3), 0.5 - np.clip(e1, 0.01, 0.3) - y)
        body = np.minimum(side * 1.9, 1.0) + np.clip(ends * 6.0, -0.8, 1.0) - 1.62
        d = np.maximum(d, body * 0.9 + streak * 0.30 + patch * 0.22 + 0.32 * heavy)
    d = np.minimum(d, 0.8 * (np.minimum(0.5 - np.abs(x), 0.5 - np.abs(y)) * 10 - 0.25))
    return d * 0.055


def sole(px_h, px_w, mirrored, wear):
    """One shoe print, toes up."""
    x, y = grid(px_h, px_w)
    if mirrored:
        x = -x
    y = y * px_h / px_w
    fore = 1 - np.hypot((x + 0.02) / 0.25, (y + 0.36) / 0.44)
    heel = 1 - np.hypot((x - 0.01) / 0.19, (y - 0.62) / 0.22)
    arch = 1 - np.hypot((x - 0.08) / 0.11, (y - 0.20) / 0.40)
    d = np.maximum(np.maximum(np.minimum(fore, 0.6), np.minimum(heel, 0.6)), arch * 0.45) * 0.2
    tread = np.sin(y * 62 + np.sin(x * 9) * 1.2)
    d = d - 0.030 * step(0.35, 0.8, tread) - 0.022
    d = d + noise(px_h, px_w, 2, 40, 1.1) * 0.012 - wear
    return np.minimum(d, 0.46 - np.abs(x))


def decal(name, d, dryness, shaped=False, bump=1.0):
    c, a, h, r = paint(d, dryness)
    save("blood/" + name, srgb(c), a)
    if not shaped:
        return
    n = normal(h * bump)
    n = mix(n, np.array([0, 0, 1.0])[None, None], 1 - a)
    save("blood/" + name + "_n", n * 0.5 + 0.5)
    save("blood/" + name + "_orm", np.stack([np.ones_like(r), r, np.zeros_like(r)], -1))


# --- Marks for the decals ------------------------------------------------------------------
for i in range(3):
    decal("pool_%d" % i, pool(512, 0.27, i), 0.25, True)
for i in range(6):
    decal("splat_%d" % i, splat(256), 0.55)
decal("smear_0", smear(512, 256), 0.6)
decal("smear_1", smear(512, 256, ((-0.17, 0.17), (0.2, 0.13)), 0.8), 0.6)
decal("smear_2", smear(512, 256, ((0.03, 0.26),), 1.4), 0.5)
for i in range(2):
    decal("print_%d" % i, sole(256, 128, i == 1, 0.0), 0.9)


def run(h, w):
    """Blood that ran down from a wound at the top."""
    x, y = grid(h, w)
    v = y + 0.5
    d = np.full((h, w), -1.0)
    for k in range(rng.integers(2, 5)):
        cx = rng.uniform(-0.12, 0.12) if k else 0.0
        end = 0.93 if k == 0 else rng.uniform(0.3, 0.8)
        path = cx * np.minimum(v * 5, 1) + 0.05 * np.sin(v * rng.uniform(7, 14) + rng.random() * 6) * v + 0.02 * np.sin(v * 31)
        wide = np.interp(v, [0, 0.12, end * 0.7, end - 0.03, end], [0.20, 0.10, 0.045, 0.075, 0.0]) * (1 if k == 0 else 0.7)
        d = np.maximum(d, np.where(v < end, wide - np.abs(x - path), -1))
    return d + noise(h, w, 2, 40, 1.2, sy=0.4) * 0.008


for i in range(3):
    decal("streak_%d" % i, run(256, 64), 0.35)


def wound(px, core, rim, rays):
    """A hole: black inside, torn wet meat round it, skin pulled up at the lip."""
    x, y = grid(px, px)
    r = np.hypot(x, y)
    a = np.arctan2(y, x)
    wob = noise(px, px, 1, 9, 1.5) * 0.022
    tear = sum(np.cos(a * k + rng.random() * 6.28) / k ** 0.7 for k in rays) * 0.014
    c_edge, r_edge = core + wob * 0.8 + tear, rim + wob * 1.6 + tear * 2.2
    inside = step(c_edge + 0.012, c_edge - 0.012, r)
    cover = step(r_edge + 0.012, r_edge - 0.006, r)
    t = np.clip((r - c_edge) / np.maximum(r_edge - c_edge, 0.01), 0, 1)
    fibre = noise(px, px, 4, 90, 1.0)
    ray = np.sin(a * 23 + fibre * 2.2 + r * 30)
    meat = np.array([0.115, 0.0075, 0.0070])
    fat = np.array([0.20, 0.075, 0.032])
    c = mix(meat[None, None] * (1 + 0.45 * fibre[..., None] * 0.6 + 0.25 * ray[..., None]), DEEP[None, None] * 1.4, 1 - step(0.0, 0.45, t))
    c = mix(c, fat[None, None], step(0.72, 0.86, t + fibre * 0.06) * (1 - step(0.90, 0.99, t)) * step(-0.2, 0.9, fibre) * 0.7)
    c = mix(c, DRY[None, None] * 0.6, step(0.86, 1.0, t))
    c = mix(c, np.array([0.0035, 0.0002, 0.0003])[None, None], inside)
    halo = blob(px, px, 0, 0, rim + 0.055, 1.5)
    halo = drops(halo, 14, 0.004, 0.016, rim + 0.05, 0.46)
    hc, ha, hh, hr = paint(halo, 0.7)
    c = mix(hc, np.maximum(c, 0), cover)
    alpha = np.maximum(cover, ha * 0.94)
    height = -7 * inside * 1.0 + 4.5 * step(0.0, 0.85, t) * cover + (fibre * 0.7 + ray * 0.5) * cover * (1 - inside) + hh * 0.4 * (1 - cover)
    rough = mix(np.maximum(hr, 0.5), 0.22 + 0.1 * step(-1, 1, fibre), cover)
    rough = mix(rough, 0.55, inside)
    return c, alpha, height * px / 256, rough


for i, args in enumerate([(64 * 2, 0.105, 0.19, (3, 5, 7)), (64 * 2, 0.115, 0.21, (2, 5, 9))]):
    c, a, h, r = wound(*args)
    save("blood/hole_%d" % i, srgb(c), a)
    save("blood/hole_%d_n" % i, normal(h) * 0.5 + 0.5)
    save("blood/hole_%d_orm" % i, np.stack([np.ones_like(r), r, r * 0], -1))
for i, args in enumerate([(256, 0.14, 0.33, (2, 3, 5, 8, 13)), (256, 0.12, 0.34, (3, 4, 7, 11))]):
    c, a, h, r = wound(*args)
    e = int(len(a) * 0.3077)      # as much room round it as a hole has (gore.gd, ROOM)
    c = np.dstack([np.pad(c[..., k], e, mode="edge") for k in range(3)])
    a, h, r = np.pad(a, e), np.pad(h, e), np.pad(r, e, mode="edge")
    save("blood/crater_%d" % i, srgb(c), a)
    save("blood/crater_%d_n" % i, normal(h) * 0.5 + 0.5)
    save("blood/crater_%d_orm" % i, np.stack([np.ones_like(r), r, r * 0], -1))

# --- The map's sheet -----------------------------------------------------------------------
P = 512
cells = [pool(P, 0.28, 0), pool(P, 0.25, 2), pool(P, 0.23, 4)]
x, y = grid(P, P)
cells[2] = np.maximum(cells[2], np.where(y > 0, smear(P, P, ((0.0, 0.15),), 1.2), -1))   # someone was pulled out of it
sp = np.full((P, P), -1.0)
for _ in range(5):
    q = rng.uniform(-0.25, 0.25, 2)
    sp = np.maximum(sp, blob(P, P, q[0], q[1], rng.uniform(0.012, 0.055), 0.6))
cells.append(np.minimum(drops(sp, 120, 0.002, 0.016, 0.0, 0.46, long=2.0), 0.485 - np.hypot(x, y)))
cells += [smear(P, P, ((0.0, 0.36),), 1.05), smear(P, P, ((-0.2, 0.15), (0.2, 0.15)), 0.75)]
feet = np.full((P, P), -1.0)
for k in range(4):      # four steps, up the picture, fading
    fh, fw = 150, 75
    s = sole(fh, fw, k % 2 == 1, 0.012 * k) * 0.30
    top, left = 355 - k * 115, 150 + (90 if k % 2 else 0) + int(rng.integers(-6, 7))
    feet[top:top + fh, left:left + fw] = np.maximum(feet[top:top + fh, left:left + fw], s)
cells.append(feet)
dr = np.full((P, P), -1.0)
cells.append(np.minimum(drops(dr, 34, 0.004, 0.030, 0.0, 0.45), 0.485 - np.hypot(x, y)))
dry = [0.35, 0.5, 0.55, 0.75, 0.75, 0.8, 0.95, 0.7]
sheet = np.zeros((P * 2, P * 4, 4), np.float32)
extra = np.zeros((P * 2, P * 4, 3), np.float32)
for i, d in enumerate(cells):
    c, a, h, r = paint(d, dry[i])
    if i >= 3:
        r = np.maximum(r, 0.45)
    # the shape is kept as a distance, so its edge stays sharp close up and doesn't vanish far off
    a = np.clip(0.5 + d * (12.0 if i in (0, 1, 2) else 24.0), 0, 1)
    at = np.s_[P * (i // 4):P * (i // 4 + 1), P * (i % 4):P * (i % 4 + 1)]
    sheet[at] = np.dstack([srgb(c), a])
    extra[at] = np.dstack([normal(h)[..., :2] * 0.5 + 0.5, r])
save("blood_floor", sheet[..., :3], sheet[..., 3])
save("blood_floor_n", extra)

# --- Hair ------------------------------------------------------------------------------------
H = 512
strands = noise(H, H, 24, 200, 0.35, sx=1.0, sy=26.0)
wavy = noise(H, H, 1, 5, 1.8) * 5
yy, xx = np.mgrid[0:H, 0:H]
strands = strands[yy, (xx + wavy.astype(int)) % H] * 0.8 + 0.35 * noise(H, H, 6, 40, 0.8, sy=12)
clumps = noise(H, H, 3, 22, 1.0, sy=5.0)
patches = noise(H, H, 1, 24, 1.35)
lengths = noise(H, H, 10, 150, 0.4, sy=60.0)
save("zombie_hair", np.dstack([0.5 + 0.2 * strands, 0.5 + 0.18 * clumps, 0.5 + 0.17 * patches]), 0.5 + 0.2 * lengths)
print("[blood] done")
