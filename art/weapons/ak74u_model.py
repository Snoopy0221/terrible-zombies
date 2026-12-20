"""AK-74u-style short carbine (a generic real-world 1970s 5.45 mm AK layout), built in Blender from code.

Stamped receiver with a ribbed dust cover, flip rear sight with a U notch on the cover hinge, tall front
sight post between two ears on the gas block, wooden handguards around the gas tube, bell muzzle booster,
curved magazine that sweeps forward, angled pistol grip, charging handle on the right, no stock (a folding
stock hinge stub at the back). Gun points +Y, +Z is up.

Run alone for a preview render:
    & "C:\\Program Files\\Blender Foundation\\Blender 5.3\\blender.exe" --background --python art/weapons/ak74u_model.py -- <out.png>

Separate parts for animation (see README.md): Magazine (origin at the top of the magazine, where it seats),
Bolt (charging handle on the right, slides back along -Y), Muzzle (empty at the muzzle).
"""
import bpy, math, os, sys
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)
import acid_spitter_model as asm   # shared helpers: materials, primitive builder, stage, camera

# palette slot -> (base colour, metallic, roughness, emission strength)
CLASSIC = {
    "name": "Field Issue",
    "body":   ((0.16, 0.165, 0.17), 0.85, 0.42, 0.0),   # worn grey-silver steel
    "dark":   ((0.02, 0.02, 0.022), 0.5, 0.6, 0.0),      # slots, recesses, bore
    "metal":  ((0.42, 0.43, 0.45), 1.0, 0.28, 0.0),       # rivets, pins, handle, edges
    "wood":   ((0.22, 0.08, 0.035), 0.0, 0.5, 0.0),       # laminated handguards
    "grip":   ((0.2, 0.06, 0.04), 0.0, 0.5, 0.0),         # plum bakelite grip
    "mag":    ((0.13, 0.13, 0.135), 0.8, 0.45, 0.0),      # steel magazine
}
SLOTS = ("body", "dark", "metal", "wood", "grip", "mag")

BARREL_Z = 0.22
SIGHT_Z = 0.6                                   # sight line height (rear notch bottom, front post tip)
MUZZLE_LOCAL = Vector((0, 1.78, BARREL_Z))
MAG_TOP_LOCAL = Vector((0, 0.02, 0.03))         # where the magazine seats (its origin)
MAG_SEGMENTS = 6
MAG_SEG_LEN = 0.135
MAG_CURVE = math.radians(6.5)                   # extra forward sweep per segment
GRIP_TILT = math.radians(-16)
BOLT_LOCAL = Vector((0.175, -0.05, 0.3))        # charging handle on the right
BOLT_TRAVEL = 0.4


def make_materials(palette, prefix=""):
    return {k: asm.make_material(f"{prefix}{k}", palette[k]) for k in SLOTS}


def mag_base_local():
    """Bottom centre of the curved magazine, relative to MAG_TOP_LOCAL."""
    p, a = Vector((0, 0, 0)), 0.0
    for k in range(MAG_SEGMENTS):
        a = MAG_CURVE * (k + 0.5)
        p += Vector((0, math.sin(a), -math.cos(a))) * MAG_SEG_LEN
    return p


def _plate(B, name, outline, y, thick, mat):
    """A flat plate: the (x, z) outline (counter-clockwise seen from behind) extruded 'thick' along Y."""
    n = len(outline)
    verts = [(x, y - thick / 2, z) for x, z in outline] + [(x, y + thick / 2, z) for x, z in outline]
    faces = [tuple(range(n)), tuple(range(2 * n - 1, n - 1, -1))]
    faces += [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)]
    return B._mesh(name, verts, faces, mat)


def build_gun(palette=CLASSIC, prefix="", location=(0, 0, 0), seed=5):
    mats = make_materials(palette, prefix)
    B = asm._Builder(mats, seed)

    # --- receiver with a rounded, ribbed dust cover
    B.box((0, -0.36, 0.17), (0.26, 1.08, 0.3), "body", bevel=0.025)
    B.box((0, -0.4, 0.36), (0.22, 0.98, 0.1), "body", bevel=0.02)
    B.cyl((0, -0.4, 0.38), 0.105, 0.98, "body", axis="Y", v=24)                # rounded cover top
    for i in range(5):                                                          # stamped cover ribs
        y = -0.78 + i * 0.12
        B.box((0, y, 0.487), (0.07, 0.03, 0.006), "dark", bevel=0.0)
    B.box((0, -0.92, 0.42), (0.06, 0.06, 0.05), "metal", bevel=0.012)          # cover release button
    for x in (-0.132, 0.132):                                                   # rivets and pins
        for y, z in ((-0.12, 0.1), (-0.12, 0.24), (-0.5, 0.1), (-0.62, 0.24), (0.05, 0.08), (-0.8, 0.12)):
            B.cyl((x, y, z), 0.018, 0.012, "metal", axis="X", v=10)
    B.box((0.132, -0.3, 0.05), (0.008, 0.8, 0.02), "dark", bevel=0.0)          # side stamping lines
    B.box((-0.132, -0.3, 0.05), (0.008, 0.8, 0.02), "dark", bevel=0.0)
    B.box((0.136, -0.2, 0.3), (0.01, 0.5, 0.06), "dark", bevel=0.0)            # bolt slot (right)
    # selector lever: long flat plate on the right, pivot at the back
    B.box((0.142, -0.48, 0.24), (0.012, 0.46, 0.05), "metal", bevel=0.006, rot=(math.radians(-4), 0, 0))
    B.box((0.142, -0.25, 0.2), (0.016, 0.05, 0.06), "metal", bevel=0.006)      # selector thumb tab
    # rear: folding-stock hinge stub
    B.box((0, -0.94, 0.17), (0.24, 0.08, 0.28), "body", bevel=0.02)
    B.cyl((-0.1, -0.98, 0.17), 0.04, 0.22, "metal", axis="Z", v=14)
    B.box((0, -0.99, 0.08), (0.2, 0.04, 0.08), "dark", bevel=0.01)
    # front trunnion block (carries the rear sight)
    B.box((0, 0.24, 0.24), (0.25, 0.22, 0.38), "body", bevel=0.02)

    # --- rear sight: wide flat-topped leaf, a bit wider than the dust cover, with a rounded U notch.
    # Classic AK sight picture: the front post tip sits level with the top of the leaf (SIGHT_Z),
    # centred in the notch, so the notch bottom is below the sight line.
    ry = 0.26
    B.box((0, ry, 0.45), (0.2, 0.12, 0.05), "body", bevel=0.01)                # hinge block
    B.cyl((0, ry - 0.04, 0.47), 0.022, 0.22, "metal", axis="X", v=12)          # hinge pin
    B.box((0, ry - 0.05, 0.49), (0.07, 0.04, 0.03), "metal", bevel=0.006)      # range slider
    B.box((0, ry - 0.05, 0.505), (0.012, 0.042, 0.004), "dark", bevel=0.0)     # slider index line
    half_w, corner, notch_r, notch_d = 0.135, 0.016, 0.02, 0.036
    outline = [(-half_w, 0.47), (half_w, 0.47)]                                 # (x, z), counter-clockwise
    for i in range(5):                                                          # rounded top-right corner
        a = i * (math.pi / 2) / 4
        outline.append((half_w - corner + math.cos(a) * corner, SIGHT_Z - corner + math.sin(a) * corner))
    outline.append((notch_r, SIGHT_Z))                                          # right shoulder of the notch
    for i in range(9):                                                          # U: down, round bottom, up
        a = i * math.pi / 8
        outline.append((math.cos(a) * notch_r, SIGHT_Z - notch_d + notch_r - math.sin(a) * notch_r))
    outline.append((-notch_r, SIGHT_Z))
    for i in range(5):                                                          # rounded top-left corner
        a = math.pi / 2 + i * (math.pi / 2) / 4
        outline.append((-half_w + corner + math.cos(a) * corner, SIGHT_Z - corner + math.sin(a) * corner))
    _plate(B, "RearLeaf", outline, ry, 0.022, "body")
    B.box((0, ry - 0.012, 0.515), (0.23, 0.003, 0.026), "metal", bevel=0.0)    # worn face band

    # --- handguards (wood) around the barrel and gas tube
    B.box((0, 0.68, 0.16), (0.235, 0.66, 0.24), "wood", bevel=0.05)            # lower handguard
    for i in range(4):                                                          # lower vents/grooves
        y = 0.5 + i * 0.12
        for x in (-0.119, 0.119):
            B.box((x, y, 0.14), (0.008, 0.06, 0.1), "dark", bevel=0.0)
    B.box((0, 0.66, 0.39), (0.17, 0.58, 0.13), "wood", bevel=0.045)            # upper handguard
    B.box((0, 0.66, 0.31), (0.2, 0.6, 0.03), "metal", bevel=0.008)             # gas tube retainer seam
    B.box((0, 1.0, 0.2), (0.245, 0.04, 0.27), "metal", bevel=0.01)             # front handguard cap
    B.box((0, 0.35, 0.2), (0.245, 0.04, 0.27), "metal", bevel=0.01)            # rear handguard band
    B.cyl((0, 1.08, 0.37), 0.045, 0.18, "body", axis="Y", v=16)                # gas tube end

    # --- barrel, gas block with front sight, muzzle booster
    B.cyl((0, 1.25, BARREL_Z), 0.045, 0.6, "metal", axis="Y", v=20)
    B.box((0, 1.16, 0.3), (0.13, 0.15, 0.24), "body", bevel=0.02)              # gas block
    fy = 1.2
    B.box((0, fy, 0.45), (0.12, 0.08, 0.08), "body", bevel=0.01)               # front sight base
    B.box((0, fy, (0.48 + SIGHT_Z - 0.01) / 2), (0.02, 0.022, SIGHT_Z - 0.01 - 0.48), "body", bevel=0.003)  # post
    B.cyl((0, fy, SIGHT_Z - 0.01), 0.01, 0.022, "body", axis="Y", v=14)        # rounded post tip
    for s in (-1, 1):                                                           # ears: straight, then hook in
        B.box((s * 0.05, fy, 0.53), (0.016, 0.05, 0.12), "body", bevel=0.004)
        B.hose([(s * 0.05, fy, 0.585), (s * 0.05, fy, 0.615), (s * 0.038, fy, 0.638),
                (s * 0.024, fy, 0.636)], 0.008, "body")
    B.cyl((0, 1.45, BARREL_Z), 0.07, 0.2, "body", axis="Y", v=20)              # booster body
    B.cyl((0, 1.62, BARREL_Z), 0.07, 0.14, "body", axis="Y", v=20, r2=0.095)   # flared bell
    B.cyl((0, 1.692, BARREL_Z), 0.045, 0.006, "dark", axis="Y", v=18)          # bore opening
    B.cyl((0, 1.37, BARREL_Z), 0.074, 0.03, "metal", axis="Y", v=20)           # booster lock ring

    # --- pistol grip (angled back), trigger, guard
    tilt = (GRIP_TILT, 0, 0)
    B.box((0, -0.68, -0.2), (0.19, 0.26, 0.48), "grip", bevel=0.05, rot=tilt)
    for k in range(5):                                                          # grip ribs on the sides
        z = -0.04 - k * 0.075
        y = -0.68 + (z + 0.2) * math.tan(-GRIP_TILT)
        for x in (-0.097, 0.097):
            B.box((x, y, z), (0.008, 0.2, 0.018), "dark", bevel=0.0, rot=tilt)
    B.box((0, -0.36, -0.1), (0.04, 0.04, 0.22), "body", bevel=0.008)           # guard rear
    B.box((0, -0.17, -0.2), (0.04, 0.42, 0.035), "body", bevel=0.008)          # guard bottom
    B.box((0, 0.02, -0.08), (0.05, 0.05, 0.2), "body", bevel=0.01)             # guard front / mag catch
    B.box((0, -0.24, -0.05), (0.02, 0.035, 0.15), "metal", bevel=0.006, rot=(math.radians(12), 0, 0))

    # --- curved magazine (separate part), built at the gun position, origin where it seats
    mag = []
    p, ref = Vector(MAG_TOP_LOCAL), None
    for k in range(MAG_SEGMENTS):
        a = MAG_CURVE * (k + 0.5)
        d = Vector((0, math.sin(a), -math.cos(a)))
        c = p + d * (MAG_SEG_LEN / 2)
        mag.append(B.box(tuple(c), (0.15, 0.26 + k * 0.006, MAG_SEG_LEN + 0.01), "mag", bevel=0.012,
                         rot=(a, 0, 0)))
        if k % 2 == 1:                                                          # stamped ribs
            mag.append(B.box(tuple(c + Vector((0, 0, 0))), (0.156, 0.03, MAG_SEG_LEN * 0.6), "dark",
                             bevel=0.0, rot=(a, 0, 0)))
        p += d * MAG_SEG_LEN
    a = MAG_CURVE * MAG_SEGMENTS
    mag.append(B.box(tuple(p + Vector((0, math.sin(a), -math.cos(a))) * 0.015), (0.17, 0.32, 0.035),
                     "body", bevel=0.01, rot=(a, 0, 0)))                         # floor plate
    mag.append(B.box(tuple(MAG_TOP_LOCAL + Vector((0, -0.11, 0.01))), (0.13, 0.06, 0.06), "mag", bevel=0.01))

    # --- charging handle (separate part) on the right
    bolt = [
        B.box(tuple(BOLT_LOCAL + Vector((-0.02, 0, 0))), (0.03, 0.05, 0.035), "metal", bevel=0.006),
        B.cyl(tuple(BOLT_LOCAL + Vector((0.03, 0, 0))), 0.028, 0.06, "metal", axis="X", v=12, bevel=0.006),
    ]

    # --- join into named parts
    groups = {}
    for o, g in B.objs:
        if o in mag:
            groups.setdefault("Magazine", []).append(o)
        elif o in bolt:
            groups.setdefault("Bolt", []).append(o)
        else:
            groups.setdefault(g, []).append(o)

    root = bpy.data.objects.new("AK74u", None)
    bpy.context.scene.collection.objects.link(root)
    names = {"body": "Body", "dark": "Detail", "metal": "Metal", "wood": "Wood", "grip": "Grip"}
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
    out = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else os.path.join(HERE, "ak74u_preview.png")
    reset_scene()
    scene = asm.setup_stage(bg=(0.05, 0.05, 0.055))
    gun = build_gun()
    asm.add_camera((2.6, 1.2, 0.9), (0, 0.35, 0.0), lens=34)
    scene.render.filepath = out
    bpy.ops.render.render(write_still=True)
    print(f"[AK74u] triangles={triangle_count(gun)} -> {out}")
