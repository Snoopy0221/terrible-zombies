"""Generates the tileable casino carpet texture set (assets/textures/casino_carpet/).

A loud 90s casino pattern: deep burgundy ground, a gold diamond lattice, teal and
violet starbursts at the lattice nodes, rings between them, and scattered
confetti chips. Every shape is built from periodic functions of the tile's UV,
so the tile repeats seamlessly. Writes albedo, an OpenGL normal map (from pile
noise and a slight emboss of the pattern) and an ORM map (AO, roughness,
metal). Stains and grime are added in the game by world-space noise
(shaders/grimy_pbr.gdshader), so they never repeat.

    python tools/make_casino_carpet.py
"""
import os
import numpy as np
from PIL import Image

N = 2048
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "textures", "casino_carpet")
rng = np.random.default_rng(7)

u, v = np.meshgrid(np.arange(N) / N, np.arange(N) / N)
TAU = 2 * np.pi


def tile_noise(freq, octaves=4):
    """Tileable value noise: sum of random periodic cosines."""
    out = np.zeros((N, N))
    amp = 1.0
    for o in range(octaves):
        f = freq * 2 ** o
        for _ in range(6):
            kx, ky = rng.integers(-f, f + 1, 2)
            ph = rng.uniform(0, TAU)
            out += amp * np.cos(TAU * (kx * u + ky * v) + ph)
        amp *= 0.5
    out -= out.min()
    return out / out.max()


def smooth(edge0, edge1, x):
    t = np.clip((x - edge0) / (edge1 - edge0), 0, 1)
    return t * t * (3 - 2 * t)


REP = 4  # pattern cells per tile
cu = (u * REP) % 1.0 - 0.5
cv = (v * REP) % 1.0 - 0.5

# Diamond lattice lines (|x|+|y| = const), gold.
diamond = np.abs(cu) + np.abs(cv)
lattice = 1 - smooth(0.012, 0.03, np.abs(diamond - 0.5))
lattice2 = 1 - smooth(0.006, 0.016, np.abs(diamond - 0.44))

# Starburst at the cell centre: 8 rays.
r = np.hypot(cu, cv)
ang = np.arctan2(cv, cu)
rays = (0.5 + 0.5 * np.cos(ang * 8)) ** 6
star = rays * (1 - smooth(0.05, 0.2, r)) + (1 - smooth(0.03, 0.045, r))
# Ring around it.
ring = 1 - smooth(0.008, 0.02, np.abs(r - 0.27))

# Corner motif (the lattice nodes, offset by half a cell): violet flower.
ou = (u * REP + 0.5) % 1.0 - 0.5
ov = (v * REP + 0.5) % 1.0 - 0.5
orr = np.hypot(ou, ov)
oang = np.arctan2(ov, ou)
petals = (0.5 + 0.5 * np.cos(oang * 5)) ** 2
flower = 1 - smooth(0.05 + 0.08 * petals, 0.07 + 0.08 * petals, orr)
flower_core = 1 - smooth(0.025, 0.035, orr)

# Confetti chips: little rotated squares on a finer periodic grid.
CF = 13
fu = (u * CF) % 1.0 - 0.5
fv = (v * CF) % 1.0 - 0.5
cell = (np.floor(u * CF) * 31 + np.floor(v * CF) * 17) % 7
rot = cell / 7 * np.pi
ru = fu * np.cos(rot) - fv * np.sin(rot)
rv = fu * np.sin(rot) + fv * np.cos(rot)
chip = (np.maximum(np.abs(ru), np.abs(rv)) < 0.11).astype(float) * (cell < 3)
chip *= (r > 0.3) * (orr > 0.2)

base = np.array([0.23, 0.035, 0.05])
burg_var = tile_noise(3, 3)[..., None] * 0.35 + 0.82
col = base * burg_var
gold = np.array([0.72, 0.52, 0.18])
teal = np.array([0.05, 0.38, 0.40])
violet = np.array([0.33, 0.10, 0.42])
cream = np.array([0.80, 0.70, 0.52])


def lay(col, mask, c):
    return col * (1 - mask[..., None]) + c * mask[..., None]


col = lay(col, ring, teal)
col = lay(col, star, gold)
col = lay(col, lattice, gold * 0.9)
col = lay(col, lattice2, teal * 0.9)
col = lay(col, flower, violet)
col = lay(col, flower_core, cream)
chip_col = np.where((cell % 3 == 0)[..., None], teal, np.where((cell % 3 == 1)[..., None], cream, gold))
col = col * (1 - chip[..., None]) + chip_col * chip[..., None]

# Pile: fine fibre noise darkens and lightens; worn, faded overall.
fibre = tile_noise(96, 2)
col *= (0.82 + 0.3 * fibre)[..., None]
grey = col.mean(axis=2, keepdims=True)
col = col * 0.8 + grey * 0.2
albedo = np.clip(col, 0, 1)

# Height: pile noise plus a slight emboss of the pattern (inked areas sit lower).
ink = np.clip(lattice + star + ring + flower + chip, 0, 1)
height = fibre * 0.6 + tile_noise(24, 3) * 0.3 - ink * 0.15
gy, gx = np.gradient(np.roll(height, 0), 1.0 / N)
strength = 0.004
nx, ny = -gx * strength, gy * strength
nz = np.ones_like(nx)
ln = np.sqrt(nx ** 2 + ny ** 2 + nz ** 2)
normal = np.stack([nx / ln, ny / ln, nz / ln], axis=-1) * 0.5 + 0.5

ao = 0.8 + 0.2 * fibre
rough = np.clip(0.88 + 0.1 * fibre - 0.08 * ink, 0, 1)
metal = np.zeros_like(ao)
orm = np.stack([ao, rough, metal], axis=-1)

os.makedirs(OUT, exist_ok=True)
def save(name, a, srgb=False):
    a = np.clip(a, 0, 1)
    if srgb:
        a = np.where(a <= 0.0031308, a * 12.92, 1.055 * a ** (1 / 2.4) - 0.055)
    Image.fromarray((a * 255 + 0.5).astype(np.uint8)).save(os.path.join(OUT, name), quality=92)
save("casino_carpet_diff_2k.jpg", albedo, srgb=True)
save("casino_carpet_nor_gl_2k.jpg", normal)
save("casino_carpet_arm_2k.jpg", orm)
print("wrote", OUT)
