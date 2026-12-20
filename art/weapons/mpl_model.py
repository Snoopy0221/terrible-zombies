"""MPL-style compact submachine gun (a generic real-world 1960s 9 mm SMG layout), built in Blender from code.

Long boxy stamped receiver, short barrel with a vented jacket, magazine through the pistol grip, folding
wire stock folded along the right side, hooded front post and notch rear sight. Gun points +Y, +Z is up.

Run alone for a preview render:
    & "C:\\Program Files\\Blender Foundation\\Blender 5.3\\blender.exe" --background --python art/weapons/mpl_model.py -- <out.png>

Separate parts for animation (see README.md): Magazine (origin at the top of the magazine, where it seats in
the grip), Bolt (cocking handle, slides along Y), Muzzle (empty at the barrel tip).
"""
import bpy, math, os, sys
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)
import acid_spitter_model as asm   # shared helpers: materials, primitive builder, stage, camera

# palette slot -> (base colour, metallic, roughness, emission strength)
CLASSIC = {
    "name": "Parkerized",
    "body":   ((0.07, 0.072, 0.078), 0.7, 0.5, 0.0),    # phosphate-finished steel
    "dark":   ((0.02, 0.02, 0.022), 0.5, 0.6, 0.0),      # vents, ports, recesses
    "metal":  ((0.35, 0.36, 0.38), 1.0, 0.3, 0.0),        # worn edges, barrel, wire stock
    "grip":   ((0.012, 0.011, 0.01), 0.0, 0.7, 0.0),      # black plastic grip panels
    "mag":    ((0.1, 0.1, 0.105), 0.8, 0.4, 0.0),         # magazine body
    "dot":    ((0.95, 0.95, 0.9), 0.0, 0.4, 0.6),         # front sight dot
}
SLOTS = ("body", "dark", "metal", "grip", "mag", "dot")

BARREL_Z = 0.3
SIGHT_Z = 0.64                                  # sight line height (aperture centre, post tip)
MUZZLE_LOCAL = Vector((0, 1.86, BARREL_Z))
MAG_TOP_LOCAL = Vector((0, -0.08, -0.05))       # where the magazine seats (its origin)
MAG_TILT = math.radians(-8)                     # grip and magazine lean back
BOLT_LOCAL = Vector((-0.16, 0.55, 0.42))        # cocking handle on the left
BOLT_TRAVEL = 0.35                              # pulled back along -Y


def make_materials(palette, prefix=""):
    return {k: asm.make_material(f"{prefix}{k}", palette[k]) for k in SLOTS}


def build_gun(palette=CLASSIC, prefix="", location=(0, 0, 0), seed=3):
    mats = make_materials(palette, prefix)
    B = asm._Builder(mats, seed)

    # --- receiver: long stamped box with a raised top rib and rounded rear cap
    B.box((0, -0.05, 0.25), (0.28, 1.9, 0.4), "body", bevel=0.035)
    B.box((0, -0.05, 0.47), (0.2, 1.82, 0.06), "body", bevel=0.02)            # top rib
    B.box((0, -0.97, 0.25), (0.34, 0.14, 0.66), "body", bevel=0.06)           # tall rear end plate (stands above the receiver)
    B.box((0, -1.045, 0.2), (0.22, 0.012, 0.36), "dark", bevel=0.0)          # end plate recess
    for x in (-0.05, 0.05):                                                     # top cover grooves
        B.box((x, -0.08, 0.501), (0.014, 1.66, 0.006), "dark", bevel=0.0)
    for x in (-0.146, 0.146):                                                   # raised side ridges
        B.box((x, -0.05, 0.39), (0.014, 1.74, 0.03), "body", bevel=0.006)
        B.box((x, -0.05, 0.08), (0.012, 1.74, 0.02), "body", bevel=0.005)
    for y, z in ((-0.36, 0.12), (-0.05, 0.12), (0.28, 0.14), (0.72, 0.2), (0.72, 0.31)):  # pins
        B.cyl((0, y, z), 0.022, 0.31, "metal", axis="X", v=12)
    B.box((0, 0.12, 0.01), (0.2, 0.62, 0.14), "body", bevel=0.025)            # trigger housing
    for y in (-0.62, 0.05, 0.62):                                               # stamped pressing lines
        for x in (-0.142, 0.142):
            B.box((x, y, 0.25), (0.006, 0.02, 0.3), "dark", bevel=0.0)
    B.box((0.142, 0.42, 0.33), (0.012, 0.42, 0.12), "dark", bevel=0.0)          # ejection port (right)
    B.box((-0.142, 0.4, 0.42), (0.012, 0.75, 0.035), "dark", bevel=0.0)         # cocking slot (left)

    # --- barrel jacket with vents, barrel and muzzle nut
    B.box((0, 1.18, BARREL_Z), (0.22, 0.5, 0.26), "body", bevel=0.03)
    for i in range(4):
        y = 1.0 + i * 0.12
        for x in (-0.112, 0.112):
            B.box((x, y, BARREL_Z), (0.01, 0.06, 0.12), "dark", bevel=0.0)
        B.box((0, y, BARREL_Z + 0.132), (0.1, 0.06, 0.01), "dark", bevel=0.0)
    B.cyl((0, 1.6, BARREL_Z), 0.05, 0.36, "metal", axis="Y", v=20)
    B.cyl((0, 1.8, BARREL_Z), 0.068, 0.1, "body", axis="Y", v=8, bevel=0.01)    # hex muzzle nut
    B.cyl((0, 1.851, BARREL_Z), 0.026, 0.004, "dark", axis="Y", v=16)           # bore

    # --- sights (both line up on SIGHT_Z): front = thin post with a white dot between two
    # guard ears; rear = rounded arch aperture flanked by two tall guard ears, a triangular
    # flip tab on the left ear.
    fy, ry = 1.3, -0.93
    B.box((0, fy, 0.475), (0.12, 0.09, 0.05), "body", bevel=0.01)             # front base on the jacket
    B.box((0, fy, (0.5 + SIGHT_Z) / 2), (0.018, 0.025, SIGHT_Z - 0.5), "body", bevel=0.004)  # post
    B.ico((0, fy - 0.014, SIGHT_Z - 0.012), 0.009, "dot", sub=1)                # white dot
    for x in (-0.05, 0.05):
        B.box((x, fy, 0.585), (0.018, 0.07, 0.17), "body", bevel=0.005)        # front guard ears
    B.box((0, ry, 0.575), (0.22, 0.1, 0.03), "body", bevel=0.008)             # rear base on the end plate
    arch_r, arch_t = 0.045, 0.014
    B.torus((0, ry, SIGHT_Z), arch_r, arch_t / 2 + 0.002, "body", axis="Y", seg=20)  # aperture ring
    for x in (-arch_r, arch_r):                                               # arch legs
        B.box((x, ry, (0.56 + SIGHT_Z) / 2), (arch_t, 0.025, SIGHT_Z - 0.56), "body", bevel=0.0)
    for x in (-0.1, 0.1):                                                     # rear guard ears
        B.box((x, ry, 0.64), (0.022, 0.07, 0.2), "body", bevel=0.006)
    tab = [(-0.111, ry - 0.03, 0.7), (-0.111, ry + 0.03, 0.7), (-0.111, ry, 0.62),
           (-0.16, ry, 0.68)]                                                  # triangular flip tab
    B._mesh("Tab", [tab[0], tab[1], tab[2], tab[3]], [(0, 1, 2), (0, 3, 1), (1, 3, 2), (2, 3, 0)], "body")

    # --- pistol grip (leaning back), magazine well, trigger and guard
    tilt = (MAG_TILT, 0, 0)
    B.box((0, -0.12, -0.27), (0.25, 0.36, 0.62), "grip", bevel=0.05, rot=tilt)
    for k in range(5):                                                          # finger grooves
        z = -0.1 - k * 0.11
        y = -0.12 + 0.18 + (z + 0.27) * math.tan(-MAG_TILT)   # front face of the leaning grip
        B.box((0, y, z), (0.24, 0.02, 0.03), "dark", bevel=0.0, rot=tilt)
    B.box((0, -0.16, -0.6), (0.27, 0.4, 0.05), "body", bevel=0.015, rot=tilt)  # mag well lip
    B.box((0, 0.36, -0.14), (0.05, 0.05, 0.36), "body", bevel=0.01)            # guard front post
    B.box((0, 0.2, -0.31), (0.05, 0.36, 0.04), "body", bevel=0.01)             # guard bottom bar
    B.box((0, 0.24, -0.08), (0.025, 0.04, 0.17), "metal", bevel=0.008, rot=(math.radians(14), 0, 0))
    B.box((-0.13, 0.08, -0.02), (0.03, 0.06, 0.05), "metal", bevel=0.006)      # mag release

    # --- folding wire stock, folded along the right side (butt plate at the front)
    for z in (0.14, 0.36):
        B.cyl((0.175, -0.05, z), 0.018, 1.8, "metal", axis="Y", v=10)
    B.cyl((0.175, -0.97, 0.25), 0.03, 0.3, "body", axis="Z", v=12)              # hinge
    B.box((0.19, 0.88, 0.25), (0.05, 0.06, 0.34), "metal", bevel=0.012)        # butt plate
    B.box((0.19, 0.88, 0.25), (0.06, 0.03, 0.28), "grip", bevel=0.01)

    # --- separate parts
    mag = [
        B.box((0, 0, -0.32), (0.17, 0.26, 0.64), "mag", bevel=0.02),
        B.box((0, 0, -0.65), (0.2, 0.3, 0.05), "body", bevel=0.015),             # base plate
    ]
    bolt = [
        B.cyl((0, 0, 0), 0.03, 0.08, "metal", axis="X", v=12),
        B.cyl((-0.05, 0, 0), 0.042, 0.03, "metal", axis="X", v=12, bevel=0.005),
    ]

    # Move the magazine and bolt pieces into place (they were built about their own origins):
    # the magazine leans back with the grip, pivoting about where it seats.
    from mathutils import Euler
    rot = Euler(tilt).to_matrix()
    base_offsets = {id(o): Vector(off) for o, off in zip(mag, ((0, 0, -0.32), (0, 0, -0.65)))}
    for o in mag:
        o.location = MAG_TOP_LOCAL + rot @ base_offsets[id(o)]
        o.rotation_euler = tilt
    for o in bolt:
        o.location = BOLT_LOCAL + Vector(o.location)

    # --- join into named parts
    groups = {}
    for o, g in B.objs:
        if o in mag:
            groups.setdefault("Magazine", []).append(o)
        elif o in bolt:
            groups.setdefault("Bolt", []).append(o)
        else:
            groups.setdefault(g, []).append(o)

    root = bpy.data.objects.new("MPL", None)
    bpy.context.scene.collection.objects.link(root)
    names = {"body": "Body", "dark": "Detail", "metal": "Metal", "grip": "Grip", "dot": "SightDot"}
    parts = {}
    for g, objs in groups.items():
        origin = MAG_TOP_LOCAL if g == "Magazine" else (BOLT_LOCAL if g == "Bolt" else Vector((0, 0, 0)))
        part = asm._join(objs, names.get(g, g), origin)
        part.parent = root
        parts[part.name] = part

    muzzle = bpy.data.objects.new("Muzzle", None)
    bpy.context.scene.collection.objects.link(muzzle)
    muzzle.location = MUZZLE_LOCAL
    muzzle.parent = root
    root.location = location
    return {"root": root, "mag": parts.get("Magazine"), "bolt": parts.get("Bolt"), "muzzle": muzzle}


def reset_scene():
    asm.reset_scene()


def triangle_count(gun):
    return sum(len(p.vertices) - 2 for o in gun["root"].children if o.type == "MESH" for p in o.data.polygons)


if __name__ == "__main__":
    out = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else os.path.join(HERE, "mpl_preview.png")
    reset_scene()
    scene = asm.setup_stage(bg=(0.05, 0.05, 0.055))
    gun = build_gun()
    asm.add_camera((2.6, 1.2, 0.9), (0, 0.35, 0.0), lens=34)
    scene.render.filepath = out
    bpy.ops.render.render(write_still=True)
    print(f"[MPL] triangles={triangle_count(gun)} -> {out}")
