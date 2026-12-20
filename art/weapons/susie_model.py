"""Susie: a long, angular sci-fi pump-action shotgun that fires an energy wave (Terrible Zombies), built in Blender from code.

Our own design after a reference picture: a long flat lower body with two slotted side vents, a
stepped upper housing with pale panels, a top rail with a coil tube over the middle, a wide box muzzle
for the air blast, an angled pistol grip, an open angular stock and a hanging sling. Thin cyan glow strips
in the vents and coil for the "thunder" charge. Gun points +Y, +Z is up.

Run alone for a preview render:
    & "C:\\Program Files\\Blender Foundation\\Blender 5.3\\blender.exe" --background --python art/weapons/susie_model.py -- <out_dir>

Separate parts: Glow (the emissive strips, so the game can pulse them), Muzzle (empty at the muzzle).
"""
import bpy, math, os, sys
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)
import acid_spitter_model as asm   # shared helpers: materials, primitive builder, stage, camera

R = math.radians

# palette slot -> (base colour, metallic, roughness, emission strength)
CLASSIC = {
    "name": "Storm Grey",
    "body":  ((0.055, 0.058, 0.064), 0.75, 0.45, 0.0),   # dark gunmetal
    "panel": ((0.55, 0.57, 0.6), 0.6, 0.35, 0.0),        # pale grey panels
    "dark":  ((0.012, 0.012, 0.014), 0.4, 0.7, 0.0),     # slots, recesses, bore
    "metal": ((0.3, 0.31, 0.33), 1.0, 0.3, 0.0),         # rails, pins, trims
    "strap": ((0.42, 0.43, 0.45), 0.0, 0.8, 0.0),        # sling webbing
    "glow":  ((0.1, 0.65, 1.0), 0.0, 0.3, 2.5),          # thunder charge
}
SLOTS = ("body", "panel", "dark", "metal", "strap", "glow")

BORE_Z = 0.36
MUZZLE_LOCAL = Vector((0, 2.02, BORE_Z))
SIGHT_HOOD_TOP = 0.78     # top of the rear sight hood
SIGHT_POST_TOP = 0.87     # top of the front sight tower: the sight line runs just over the hood to here
PUMP_BACK = 0.0    # how far the pump is pulled back: 0 = forward, 0.3 = racked


def make_materials(palette, prefix=""):
    return {k: asm.make_material(f"{prefix}{k}", palette[k]) for k in SLOTS}


def _side(B, name, outline, x0, x1, mat, group=None):
    """A side-profile slab: the (y, z) outline (counter-clockwise seen from +X) extruded from x0 to x1."""
    n = len(outline)
    verts = [(x0, y, z) for y, z in outline] + [(x1, y, z) for y, z in outline]
    faces = [tuple(range(n - 1, -1, -1)), tuple(range(n, 2 * n))]
    faces += [(i, n + i, n + (i + 1) % n, (i + 1) % n) for i in range(n)]
    return B._mesh(name, verts, faces, mat, group)


def _plate(B, name, outline, y, thick, mat, group=None):
    """A plate: the (x, z) outline (counter-clockwise seen from behind) extruded 'thick' along Y."""
    n = len(outline)
    verts = [(x, y - thick / 2, z) for x, z in outline] + [(x, y + thick / 2, z) for x, z in outline]
    faces = [tuple(range(n)), tuple(range(2 * n - 1, n - 1, -1))]
    faces += [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)]
    return B._mesh(name, verts, faces, mat, group)


def _bar(B, a, b, w, t, mat, group=None):
    """A flat bar of width w (in X) and thickness t from side point a=(y, z) to b."""
    (y0, z0), (y1, z1) = a, b
    d = Vector((0, y1 - y0, z1 - z0))
    n = Vector((0, -d.z, d.y)).normalized() * (t / 2)
    outline = [(y0 + n.y, z0 + n.z), (y0 - n.y, z0 - n.z), (y1 - n.y, z1 - n.z), (y1 + n.y, z1 + n.z)]
    if (outline[1][0] - outline[0][0]) * (outline[2][1] - outline[0][1]) \
            - (outline[2][0] - outline[0][0]) * (outline[1][1] - outline[0][1]) < 0:
        outline.reverse()
    return _side(B, "Bar", outline, -w / 2, w / 2, mat, group)


def build_gun(palette=CLASSIC, prefix="", location=(0, 0, 0), seed=11):
    mats = make_materials(palette, prefix)
    B = asm._Builder(mats, seed)

    # --- lower body: long flat slab, stepped nose
    _side(B, "Lower", [(-0.62, 0.0), (1.62, 0.0), (1.78, 0.08), (1.78, 0.29), (-0.62, 0.29)],
          -0.12, 0.12, "body")
    # pump action: a magazine tube under the barrel with a ribbed pump that slides back to rack
    B.cyl((0, 1.15, -0.07), 0.055, 1.5, "metal", axis="Y", v=20)            # magazine tube
    B.cyl((0, 1.91, -0.07), 0.062, 0.05, "body", axis="Y", v=20)            # tube cap
    B.box((0, 1.86, 0.0), (0.08, 0.06, 0.1), "body", bevel=0.01)            # tube clamp
    py = 1.3 - PUMP_BACK                                                     # pump centre
    _side(B, "Pump", [(py - 0.3, -0.17), (py + 0.26, -0.17), (py + 0.32, -0.11), (py + 0.32, 0.0),
                      (py - 0.32, 0.0), (py - 0.32, -0.11)], -0.1, 0.1, "body", group="pump")
    for k in range(6):                                                       # grip ribs
        B.box((0, py - 0.22 + k * 0.088, -0.175), (0.205, 0.035, 0.03), "panel", bevel=0.006, group="pump")
    for s in (-1, 1):
        B.box((s * 0.102, py, -0.085), (0.006, 0.4, 0.025), "glow", bevel=0.0, group="pump")
    # two slotted side vents on each side, with a glow strip behind the slots
    for s in (-1, 1):
        for y0, y1 in ((-0.05, 0.5), (0.62, 1.17)):
            yc, ln = (y0 + y1) / 2, y1 - y0
            B.box((s * 0.118, yc, 0.145), (0.012, ln, 0.17), "dark", bevel=0.004)
            B.box((s * 0.122, yc, 0.145), (0.004, ln - 0.06, 0.03), "glow", bevel=0.0)
            for k in range(2):
                B.box((s * 0.125, yc, 0.095 + k * 0.1), (0.012, ln - 0.04, 0.03), "panel", bevel=0.004)
        # stamped panel lines along the lower body
        B.box((s * 0.123, 0.55, 0.265), (0.006, 2.2, 0.012), "dark", bevel=0.0)
        B.box((s * 0.123, 0.55, 0.025), (0.006, 2.2, 0.012), "dark", bevel=0.0)

    # --- upper housing: stepped, with pale panels
    _side(B, "Upper", [(-0.7, 0.29), (1.25, 0.29), (1.25, 0.46), (0.95, 0.5), (-0.55, 0.5), (-0.7, 0.44)],
          -0.13, 0.13, "body")
    for s in (-1, 1):
        _side(B, "Panel", [(-0.5, 0.33), (0.35, 0.33), (0.45, 0.43), (-0.5, 0.43)],
              s * 0.13 - 0.006, s * 0.13 + 0.006, "panel")
        _side(B, "PanelFront", [(0.55, 0.33), (1.15, 0.33), (1.15, 0.41), (0.62, 0.41)],
              s * 0.13 - 0.006, s * 0.13 + 0.006, "panel")
        for k in range(4):                                    # small screws
            B.cyl((s * 0.138, -0.42 + k * 0.26, 0.315), 0.012, 0.01, "metal", axis="X", v=10)

    # --- barrel / blast muzzle: a wide box shroud with a dark mouth and cooling fins
    _side(B, "Shroud", [(1.25, 0.26), (1.92, 0.26), (2.0, 0.3), (2.0, 0.44), (1.92, 0.48), (1.25, 0.48)],
          -0.11, 0.11, "body")
    B.box((0, 2.0, BORE_Z), (0.17, 0.02, 0.14), "dark", bevel=0.01)          # mouth
    B.box((0, 1.995, BORE_Z), (0.12, 0.02, 0.008), "glow", bevel=0.0)        # charge line in the mouth
    for k in range(5):                                                       # fins on top
        B.box((0, 1.4 + k * 0.11, 0.5), (0.2, 0.03, 0.04), "metal", bevel=0.006)
    for s in (-1, 1):
        B.box((s * 0.112, 1.6, BORE_Z), (0.01, 0.5, 0.1), "panel", bevel=0.004)

    # --- top rail, rear sight block and coil tube
    _side(B, "Rail", [(-0.62, 0.5), (1.3, 0.5), (1.3, 0.55), (-0.62, 0.55)], -0.05, 0.05, "metal")
    for k in range(18):
        B.box((0, -0.55 + k * 0.105, 0.56), (0.105, 0.04, 0.02), "metal", bevel=0.0)
    # rear sight: a wide, smooth, rounded hood you look over (pale), with a groove across its back
    hood = []
    for k in range(7):                                    # rounded top corners
        a = math.pi / 2 * k / 6
        hood.append((0.15 - 0.06 + 0.06 * math.cos(a), SIGHT_HOOD_TOP - 0.06 + 0.06 * math.sin(a)))
    hood = [(-0.15, 0.5), (0.15, 0.5)] + hood + [(-x, z) for x, z in reversed(hood)]
    _plate(B, "RearHood", hood, -0.36, 0.28, "panel")
    B.box((0, -0.502, 0.64), (0.27, 0.012, 0.022), "dark", bevel=0.0)        # groove across the back
    B.box((0, -0.502, 0.585), (0.27, 0.012, 0.012), "dark", bevel=0.0)
    B.cyl((0, -0.3, SIGHT_HOOD_TOP), 0.016, 0.01, "metal", axis="Z", v=12)   # screw on top
    # coil tube over the middle
    for y in (0.42, 1.08):
        B.box((0, y, 0.6), (0.06, 0.06, 0.1), "body", bevel=0.01)
    B.cyl((0, 0.75, 0.7), 0.085, 0.72, "body", axis="Y", v=24)
    B.cyl((0, 0.39, 0.7), 0.095, 0.05, "panel", axis="Y", v=24)               # pale end caps
    B.cyl((0, 1.12, 0.7), 0.095, 0.05, "panel", axis="Y", v=24)
    for k in range(5):                                                       # glowing coil windings
        B.cyl((0, 0.53 + k * 0.11, 0.7), 0.089, 0.025, "glow", axis="Y", v=24)
    # front sight: a dark square tower with slots, its top just showing over the rear hood
    B.box((0, 1.26, (0.55 + SIGHT_POST_TOP) / 2), (0.1, 0.06, SIGHT_POST_TOP - 0.55), "body", bevel=0.006)
    for k in range(4):
        B.box((0, 1.226, SIGHT_POST_TOP - 0.035 - k * 0.04), (0.08, 0.008, 0.012), "dark", bevel=0.0)
    B.box((0, 1.224, SIGHT_POST_TOP - 0.01), (0.03, 0.006, 0.01), "glow", bevel=0.0)   # aiming dot

    # --- pistol grip, guard, trigger, power cell
    B.box((0, -0.5, -0.17), (0.16, 0.2, 0.46), "body", bevel=0.04, rot=(R(-18), 0, 0))
    for k in range(4):
        B.box((0, -0.43 + 0.04 * k * math.sin(R(18)), -0.08 - 0.08 * k), (0.165, 0.03, 0.02), "dark",
              bevel=0.0, rot=(R(-18), 0, 0))
    B.box((0, -0.53, -0.405), (0.17, 0.24, 0.03), "metal", bevel=0.008, rot=(R(-18), 0, 0))
    _bar(B, (-0.38, -0.12), (-0.08, -0.12), 0.05, 0.03, "body")
    _bar(B, (-0.08, -0.12), (-0.08, 0.0), 0.05, 0.03, "body")
    B.box((0, -0.24, -0.04), (0.025, 0.035, 0.1), "metal", bevel=0.005, rot=(R(12), 0, 0))
    B.box((0, 0.1, -0.08), (0.17, 0.28, 0.16), "body", bevel=0.025)          # power cell
    for s in (-1, 1):
        B.box((s * 0.086, 0.1, -0.08), (0.004, 0.2, 0.03), "glow", bevel=0.0)

    # --- open angular stock
    _bar(B, (-0.62, 0.46), (-1.7, 0.42), 0.09, 0.09, "body")                 # top bar
    _bar(B, (-0.62, 0.06), (-1.7, -0.14), 0.09, 0.08, "body")                # bottom bar
    _bar(B, (-1.12, 0.03), (-1.0, 0.44), 0.07, 0.06, "body")                 # strut (the triangle cut-out)
    _side(B, "Butt", [(-1.82, -0.24), (-1.66, -0.22), (-1.66, 0.48), (-1.8, 0.48)], -0.1, 0.1, "body")
    _side(B, "Pad", [(-1.86, -0.24), (-1.81, -0.24), (-1.79, 0.48), (-1.84, 0.48)], -0.095, 0.095, "dark")
    for s in (-1, 1):
        _bar(B, (-0.7, 0.46), (-1.6, 0.43), 0.0, 0.03, "panel").location.x = s * 0.047

    # --- sling: a hanging strap
    B.box((0.0, 0.85, -0.02), (0.06, 0.06, 0.06), "metal", bevel=0.01)      # front loop
    B.box((0.0, -1.6, -0.18), (0.06, 0.06, 0.06), "metal", bevel=0.01)      # rear loop
    B.hose([(0.13, 0.85, -0.02), (0.15, 0.6, -0.32), (0.15, 0.0, -0.5), (0.15, -0.9, -0.48),
            (0.13, -1.45, -0.3), (0.12, -1.6, -0.18)], 0.022, "strap")
    B.box((0.15, 0.25, -0.43), (0.03, 0.12, 0.07), "metal", bevel=0.006, rot=(R(10), 0, 0))  # strap buckle

    # --- name on both sides of the upper housing
    for s in (-1, 1):
        cu = bpy.data.curves.new("SusieName", "FONT")
        cu.body = "SUSIE"
        cu.size = 0.075
        cu.extrude = 0.003
        cu.align_x = "CENTER"
        cu.align_y = "CENTER"
        t = bpy.data.objects.new("SusieName", cu)
        bpy.context.scene.collection.objects.link(t)
        t.location = (s * 0.138, -0.08 if s > 0 else -0.08, 0.38)
        t.rotation_euler = (R(90), 0, R(90) if s > 0 else R(-90))
        t.data.materials.append(mats["dark"])
        bpy.context.view_layer.objects.active = t
        t.select_set(True)
        bpy.ops.object.convert(target="MESH")
        B.objs.append((t, "dark"))

    # --- join into parts
    groups = {}
    for o, g in B.objs:
        groups.setdefault({"glow": "Glow", "pump": "Pump"}.get(g, g), []).append(o)
    root = bpy.data.objects.new("Susie", None)
    bpy.context.scene.collection.objects.link(root)
    names = {"body": "Body", "panel": "Panels", "dark": "Detail", "metal": "Metal", "strap": "Sling"}
    for g, objs in groups.items():
        part = asm._join(objs, names.get(g, g), Vector((0, 0, 0)))
        part.parent = root
    muzzle = bpy.data.objects.new("Muzzle", None)
    bpy.context.scene.collection.objects.link(muzzle)
    muzzle.location = MUZZLE_LOCAL
    muzzle.parent = root
    root.location = location
    return {"root": root, "muzzle": muzzle}


def reset_scene():
    asm.reset_scene()


def triangle_count(gun):
    return sum(len(p.vertices) - 2 for o in gun["root"].children if o.type == "MESH" for p in o.data.polygons)


def add_energy_wave(origin=MUZZLE_LOCAL, length=3.2, rings=6):
    """Concept of the shot: a cyan shockwave the full size from the muzzle on, the same big rippling ring
    repeated all the way out, with straight streaks of air along it."""
    core = asm.make_material("WaveCore", ((0.55, 0.95, 1.0), 0.0, 0.2, 18.0))
    ring = asm.make_material("WaveRing", ((0.15, 0.75, 1.0), 0.0, 0.2, 9.0, 0.75))
    shell = asm.make_material("WaveStreak", ((0.2, 0.7, 1.0), 0.0, 0.2, 6.0))
    o = Vector(origin)
    RAD = 0.9                                           # every ring is this big, from the first one (20% under 1.12)
    # streaks of shoved air running straight along the wave
    for k in range(14):
        a = k / 14 * math.tau + 0.2
        r = RAD * 0.9
        f = 0.75 + 0.25 * ((k * 7) % 5) / 4                 # slightly uneven ends
        start = Vector((o.x + math.cos(a) * r, o.y + 0.45, o.z + math.sin(a) * r))
        end = Vector((o.x + math.cos(a) * r, o.y + length * f, o.z + math.sin(a) * r))
        d = end - start
        bpy.ops.mesh.primitive_cylinder_add(vertices=6, radius=0.012, depth=d.length,
                                            location=(start + end) / 2)
        ob = bpy.context.object
        ob.rotation_mode = "QUATERNION"
        ob.rotation_quaternion = Vector((0, 0, 1)).rotation_difference(d)
        ob.data.materials.append(shell)
    def wave_ring(y, rad, thick):
        bpy.ops.mesh.primitive_torus_add(major_radius=rad, minor_radius=thick,
                                         major_segments=48, minor_segments=8,
                                         location=(o.x, y, o.z), rotation=(R(90), 0, R(rings - 1) * 17))
        ob = bpy.context.object
        for v in ob.data.vertices:
            a = math.atan2(v.co.y, v.co.x)
            v.co *= 1.0 + 0.07 * math.sin(a * 5 + rings - 1)
        ob.data.materials.append(ring)

    # build-up: small rings right at the muzzle that grow fast into the full-size ring
    BUILD = (0.08, 0.32)                                # y spacing from the muzzle, first to last
    sizes = (0.14, 0.32, 0.55, 0.76)
    for k, rad in enumerate(sizes):
        wave_ring(o.y + BUILD[0] + k / (len(sizes) - 1) * (BUILD[1] - BUILD[0]), rad, 0.012 + 0.013 * k / 3)
    # then the same big rippling ring, evenly spaced to the end
    for k in range(rings):
        wave_ring(o.y + 0.45 + k / (rings - 1) * (length - 0.45), RAD, 0.025)
    for y in (0.6, length / 2 + 0.3, length):
        light = bpy.data.lights.new("WaveLight", "POINT")
        light.color = (0.3, 0.8, 1.0)
        light.energy = 300
        lo = bpy.data.objects.new("WaveLight", light)
        bpy.context.scene.collection.objects.link(lo)
        lo.location = (o.x, o.y + y, o.z)


if __name__ == "__main__":
    out = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else HERE
    os.makedirs(out, exist_ok=True)
    only = sys.argv[sys.argv.index("--") + 2] if "--" in sys.argv and len(sys.argv) > sys.argv.index("--") + 2 else ""
    if only == "wave":
        for name, cam, look, lens in (
            ("Susie_energy_wave_side.png", (6.5, 2.3, 0.6), (0, 2.0, 0.25), 30),
            ("Susie_energy_wave_3q.png", (-3.8, -2.6, 1.6), (0, 1.8, 0.3), 26),
        ):
            asm.reset_scene()
            scene = asm.setup_stage(bg=(0.04, 0.045, 0.055))
            gun = build_gun()
            add_energy_wave()
            asm.add_camera(cam, look, lens=lens)
            scene.render.filepath = os.path.join(out, name)
            bpy.ops.render.render(write_still=True)
        print(f"[Susie] wave -> {out}")
        sys.exit(0)
    for name, cam, look, lens in (
        ("Susie_side.png", (5.6, 0.1, 0.25), (0, 0.1, 0.15), 34),     # right side: muzzle on the right, like the reference
        ("Susie_right_3q.png", (3.4, 2.6, 1.2), (0, 0.2, 0.15), 30),
        ("Susie_left_3q.png", (-3.2, -2.4, 1.1), (0, 0.3, 0.15), 30),
        ("Susie_pump_racked.png", (5.6, 0.1, 0.25), (0, 0.1, 0.15), 34),
    ):
        PUMP_BACK = 0.3 if "racked" in name else 0.0
        asm.reset_scene()
        scene = asm.setup_stage(bg=(0.09, 0.1, 0.11))
        gun = build_gun()
        asm.add_camera(cam, look, lens=lens)
        scene.render.filepath = os.path.join(out, name)
        bpy.ops.render.render(write_still=True)
    print(f"[Susie] triangles={triangle_count(gun)} -> {out}")
