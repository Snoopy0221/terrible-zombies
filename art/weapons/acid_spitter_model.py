"""Acid Spitter refined base model for Terrible Zombies (original design).

Shared module: other scripts import it from Blender with
    import sys, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    import acid_spitter_model as asm

Conventions
- The gun points along +Y, up is +Z. 1 unit = 1 Roblox stud (~4.5 studs long). Origin = the root empty
  (centre of the receiver).
- build_gun(palette, prefix, location) builds one gun and returns a dict of handles (see end of build_gun).
- Static geometry is joined into one mesh per colour slot: <prefix>Body, Trim, Metal, Grip, Glass, Acid,
  Hose, Gauge, Stain (so each can be recoloured on its own in Roblox Studio).
- Moving parts stay separate:
    <prefix>Pump      foregrip under the barrel shroud, origin at its centre; slides along local -Y
                      (pump back) by up to PUMP_TRAVEL studs and returns.
    <prefix>AcidFluid glowing acid (and its bubbles) inside the glass tank, origin at the BOTTOM of the
                      fluid; scale Z from 1 -> ~0.1 to show the acid level dropping.
    <prefix>Needle    pressure-gauge needle, origin on the gauge pivot; rotates about local X
                      (rest = pointing straight up; +X rotation swings it toward -Y / "low").
    <prefix>Valve     valve wheel on top of the tank's rear cap, origin on its stem; spins about local Z.
- <prefix>Muzzle is an empty at the nozzle tip: spawn acid spray / projectiles from it (fires along +Y).

Run on its own to render a test still:  blender --background --python acid_spitter_model.py
"""
import bpy, bmesh, math, os, random
from mathutils import Vector, Matrix

HERE = os.path.dirname(os.path.abspath(__file__))

# palette slot -> (base colour, metallic, roughness, emission strength[, alpha])
CLASSIC = {
    "name": "Hazmat Classic",
    "body":   ((0.85, 0.6, 0.04), 0.0, 0.42, 0.0),      # hazard yellow
    "trim":   ((0.045, 0.048, 0.055), 0.85, 0.38, 0.0),  # dark metal
    "metal":  ((0.6, 0.62, 0.65), 1.0, 0.25, 0.0),       # steel
    "grip":   ((0.025, 0.025, 0.025), 0.0, 0.85, 0.0),   # rubber
    "glass":  ((0.75, 0.95, 0.8), 0.0, 0.04, 0.0, 0.22), # translucent
    "acid":   ((0.18, 0.95, 0.04), 0.0, 0.1, 1.6),         # glowing green
    "bubble": ((0.55, 1.0, 0.35), 0.0, 0.05, 2.2),       # bright bubbles in the acid
    "hose":   ((0.1, 0.16, 0.08), 0.0, 0.65, 0.0),
    "gauge":  ((0.9, 0.88, 0.8), 0.0, 0.5, 0.0),         # gauge face
    "needle": ((0.8, 0.05, 0.02), 0.0, 0.4, 0.0),        # needle + red zone
    "stain":  ((0.11, 0.15, 0.025), 0.2, 0.9, 0.1),        # corrosion / dried acid
}
SLOTS = ("body", "trim", "metal", "grip", "glass", "acid", "bubble", "hose", "gauge", "needle", "stain")

MUZZLE_LOCAL = Vector((0, 2.64, 0.05))
PUMP_LOCAL = Vector((0, 1.2, -0.25))
PUMP_TRAVEL = 0.15
TANK_Y, TANK_Z, TANK_R, TANK_LEN = -0.15, 0.66, 0.26, 0.9
FLUID_R = 0.222
FLUID_BOTTOM_LOCAL = Vector((0, TANK_Y, TANK_Z - FLUID_R))
CAPSULE_LOCAL = Vector((0, TANK_Y, TANK_Z))
GAUGE_LOCAL = Vector((0.0, 0.35, 1.1))
NEEDLE_PIVOT_LOCAL = Vector((0.044, 0.35, 1.1))
VALVE_LOCAL = Vector((0, -0.65, 1.03))


def make_material(name, spec):
    color, metal, rough, emit = spec[:4]
    alpha = spec[4] if len(spec) > 4 else 1.0
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*color, 1)
    b.inputs["Metallic"].default_value = metal
    b.inputs["Roughness"].default_value = rough
    if emit:
        b.inputs["Emission Color"].default_value = (*color, 1)
        b.inputs["Emission Strength"].default_value = emit
    if alpha < 1:
        b.inputs["Alpha"].default_value = alpha
        if hasattr(m, "surface_render_method"):
            m.surface_render_method = "BLENDED"
        if hasattr(m, "blend_method"):
            try:
                m.blend_method = "BLEND"
            except Exception:
                pass
        if hasattr(m, "use_transparency_overlap"):
            m.use_transparency_overlap = False
        m.use_backface_culling = True
    m.diffuse_color = (*color, alpha)
    return m


def make_materials(palette, prefix=""):
    return {k: make_material(f"{prefix}{k}", palette[k]) for k in SLOTS}


# ---------------------------------------------------------------- primitives
ROT = {"X": (0, math.pi / 2, 0), "Y": (math.pi / 2, 0, 0), "Z": (0, 0, 0)}


class _Builder:
    def __init__(self, mats, seed):
        self.mats = mats
        self.objs = []           # (object, group)
        self.rng = random.Random(seed)

    def _add(self, o, mat_key, group, bevel=0.0, smooth=False):
        o.data.materials.append(self.mats[mat_key])
        if bevel:
            mod = o.modifiers.new("Bevel", "BEVEL")
            mod.width = bevel; mod.segments = 2; mod.limit_method = "ANGLE"
        if smooth:
            for p in o.data.polygons:
                p.use_smooth = True
        self.objs.append((o, group or mat_key))
        return o

    def box(self, loc, size, mat, bevel=0.03, rot=(0, 0, 0), group=None):
        bpy.ops.mesh.primitive_cube_add(location=loc, rotation=rot)
        o = bpy.context.object
        o.scale = (size[0] / 2, size[1] / 2, size[2] / 2)
        bpy.ops.object.transform_apply(scale=True)
        return self._add(o, mat, group, bevel)

    def cyl(self, loc, r, d, mat, axis="Y", v=24, r2=None, rot=None, group=None, bevel=0.0):
        rr = rot or ROT[axis]
        if r2 is None:
            bpy.ops.mesh.primitive_cylinder_add(vertices=v, radius=r, depth=d, location=loc, rotation=rr)
        else:
            bpy.ops.mesh.primitive_cone_add(vertices=v, radius1=r, radius2=r2, depth=d, location=loc, rotation=rr)
        return self._add(bpy.context.object, mat, group, bevel=bevel, smooth=True)

    def cyl_dir(self, loc, direction, r, d, mat, v=16, group=None):
        q = Vector((0, 0, 1)).rotation_difference(Vector(direction).normalized())
        return self.cyl(loc, r, d, mat, v=v, rot=q.to_euler(), group=group)

    def torus(self, loc, R, r, mat, axis="Y", group=None, seg=28):
        bpy.ops.mesh.primitive_torus_add(major_radius=R, minor_radius=r, major_segments=seg,
                                         minor_segments=6, location=loc, rotation=ROT[axis])
        return self._add(bpy.context.object, mat, group, smooth=True)

    def blob(self, loc, r, scale, mat, group=None, rot=(0, 0, 0), seg=12, rings=8):
        bpy.ops.mesh.primitive_uv_sphere_add(radius=r, segments=seg, ring_count=rings, location=loc, rotation=rot)
        o = bpy.context.object
        o.scale = scale
        bpy.ops.object.transform_apply(scale=True, rotation=True)
        return self._add(o, mat, group, smooth=True)

    def ico(self, loc, r, mat, group=None, sub=2):
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=sub, radius=r, location=loc)
        return self._add(bpy.context.object, mat, group, smooth=True)

    def _mesh(self, name, verts, faces, mat, group=None, smooth=False):
        me = bpy.data.meshes.new(name)
        me.from_pydata(verts, [], faces)
        me.update()
        o = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(o)
        return self._add(o, mat, group, smooth=smooth)

    def stripe(self, x, t, y0, z0, z1, w, slant, mat, group=None):
        """Slanted parallelogram plate in the YZ plane (hazard stripe), thickness t centred on x."""
        quad = [(y0, z0), (y0 + w, z0), (y0 + w + slant, z1), (y0 + slant, z1)]
        verts = [(x - t / 2, y, z) for y, z in quad] + [(x + t / 2, y, z) for y, z in quad]
        faces = [(0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]
        return self._mesh("Stripe", verts, faces, mat, group)

    def lathe(self, profile, mat, center=(0, 0, 0), v=32, group=None):
        """Surface of revolution about the Y axis. profile = [(radius, y), ...]; open ends."""
        cx, _, cz = center
        verts, faces = [], []
        for r, y in profile:
            for i in range(v):
                a = i * math.tau / v
                verts.append((cx + math.cos(a) * r, y, cz + math.sin(a) * r))
        for j in range(len(profile) - 1):
            for i in range(v):
                a, b = j * v + i, j * v + (i + 1) % v
                faces.append((a, b, b + v, a + v))
        return self._mesh("Lathe", verts, faces, mat, group, smooth=True)

    def cyl_decal(self, ac, yc, sa, sy, radius_fn, mat, center=(0, 0, 0), n=14, lift=0.003, group=None):
        """Irregular stain patch conforming to a surface of revolution about Y (radius_fn(y) -> radius)."""
        cx, _, cz = center
        def P(a, y):
            r = radius_fn(y) + lift
            return (cx + math.cos(a) * r, y, cz + math.sin(a) * r)
        verts = [P(ac, yc)]
        for ring in (0.55, 1.0):
            for i in range(n):
                t = i * math.tau / n
                k = ring * self.rng.uniform(0.7, 1.15) if ring == 1.0 else ring
                drip = 1.0 + (0.9 if (ring == 1.0 and math.sin(t) < -0.7 and self.rng.random() < 0.5) else 0.0)
                verts.append(P(ac + sa * k * math.cos(t), yc + sy * k * math.sin(t) * (1 if math.sin(t) > 0 else drip)))
        faces = [(0, 1 + (i + 1) % n, 1 + i) for i in range(n)]
        for i in range(n):
            a, b = 1 + i, 1 + (i + 1) % n
            faces.append((a, b, b + n, a + n)[::-1])
        return self._mesh("Stain", verts, faces, mat, group, smooth=False)

    def hose(self, pts, r, mat, group=None):
        cu = bpy.data.curves.new("HoseCurve", "CURVE")
        cu.dimensions = "3D"; cu.bevel_depth = r; cu.bevel_resolution = 3; cu.resolution_u = 10
        sp = cu.splines.new("BEZIER")
        sp.bezier_points.add(len(pts) - 1)
        for bp, p in zip(sp.bezier_points, pts):
            bp.co = p
            bp.handle_left_type = bp.handle_right_type = "AUTO"
        o = bpy.data.objects.new("Hose", cu)
        bpy.context.scene.collection.objects.link(o)
        bpy.ops.object.select_all(action="DESELECT")
        o.select_set(True); bpy.context.view_layer.objects.active = o
        bpy.ops.object.convert(target="MESH")
        return self._add(bpy.context.object, mat, group, smooth=True)


def _join(objs, name, origin):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.convert(target="MESH")     # applies bevels
    if len(objs) > 1:
        bpy.ops.object.join()
    o = bpy.context.object
    o.name = name; o.data.name = name
    bpy.context.scene.cursor.location = origin
    bpy.ops.object.origin_set(type="ORIGIN_CURSOR")
    return o


# ---------------------------------------------------------------- the gun
def build_gun(palette=CLASSIC, prefix="", location=(0, 0, 0), seed=7):
    mats = make_materials(palette, prefix)
    B = _Builder(mats, seed)
    rng = B.rng

    # ---------------- receiver
    B.box((0, 0, 0), (0.44, 1.6, 0.5), "body", 0.05)
    for y in (-0.77, 0.77):                                                       # end bands
        B.box((0, y, 0), (0.47, 0.07, 0.53), "trim", 0.015)
    B.box((0, 0.1, 0.27), (0.14, 1.3, 0.05), "trim", 0.01)                        # top rail
    for y in (-0.4, -0.15, 0.1, 0.35, 0.6):                                       # rail notches
        B.box((0, y, 0.3), (0.16, 0.04, 0.02), "trim", 0.004)
    for side in (-1, 1):
        x = side * 0.22
        # hazard stripe band (front of receiver)
        B.box((x + side * 0.004, 0.47, -0.04), (0.012, 0.6, 0.2), "trim", 0.0)
        for y0 in (0.2, 0.32, 0.44, 0.56):
            B.stripe(x + side * 0.011, 0.008, y0, -0.12, 0.04, 0.06, 0.1, "body")
        # warning plate with acid-drop emblem (rear of receiver)
        B.box((x + side * 0.004, -0.42, 0.0), (0.012, 0.36, 0.26), "trim", 0.0)
        B.cyl((x + side * 0.012, -0.42, -0.02), 0.065, 0.008, "acid", "X", 16)
        B.cyl((x + side * 0.012, -0.42, 0.06), 0.032, 0.008, "acid", "X", 3,
              rot=(-math.pi / 2, side * math.pi / 2, 0))                         # drop tip
        for y, z in ((-0.57, 0.1), (-0.27, 0.1), (-0.57, -0.1), (-0.27, -0.1)):
            B.cyl((x + side * 0.012, y, z), 0.014, 0.012, "metal", "X", 8)
        # rivet rows
        for y in (-0.65, -0.15, 0.1, 0.65):
            for z in (0.19, -0.19):
                B.cyl((x + side * 0.003, y, z), 0.022, 0.02, "metal", "X", 8)
    # ---------------- stock
    B.box((0, -1.28, -0.06), (0.3, 0.96, 0.38), "trim", 0.04)
    B.box((0, -1.28, -0.06), (0.32, 0.5, 0.2), "body", 0.03)                      # yellow inlay
    for y in (-1.43, -1.31, -1.19):
        B.box((0, y, -0.06), (0.33, 0.035, 0.21), "trim", 0.004)
    B.box((0, -1.8, -0.07), (0.34, 0.1, 0.5), "grip", 0.03)                        # butt pad
    # ---------------- pistol grip + trigger
    tilt = (math.radians(-15), 0, 0)
    B.box((0, -0.45, -0.5), (0.26, 0.32, 0.66), "grip", 0.05, rot=tilt)
    th = math.radians(-15)
    for dz in (0.0, -0.13, -0.26):                                                # finger grooves
        ly, lz = 0.16, dz
        y = -0.45 + ly * math.cos(th) - lz * math.sin(th)
        z = -0.5 + ly * math.sin(th) + lz * math.cos(th)
        B.box((0, y, z), (0.27, 0.03, 0.05), "trim", 0.008, rot=tilt)
    B.box((0, -0.53, -0.82), (0.29, 0.36, 0.06), "trim", 0.015, rot=tilt)        # grip cap
    B.torus((0, -0.1, -0.39), 0.14, 0.024, "trim", "X")
    B.box((0, -0.12, -0.35), (0.05, 0.05, 0.16), "metal", 0.01, rot=(math.radians(15), 0, 0))

    # ---------------- glass acid tank = detachable CAPSULE (everything from here to the valve wheel)
    ty, tz = TANK_Y, TANK_Z
    half = TANK_LEN / 2
    for y in (ty - half - 0.04, ty + half + 0.04):                                # mounts (stay on the gun)
        B.box((0, y, 0.34), (0.16, 0.09, 0.18), "trim", 0.01)
    capsule_first = len(B.objs)
    B.cyl((0, ty, tz), TANK_R, TANK_LEN, "glass", "Y", 32)
    for y, s in ((ty - half - 0.04, -1), (ty + half + 0.04, 1)):                  # end caps
        B.cyl((0, y, tz), 0.295, 0.09, "trim", "Y", 32, bevel=0.012)
        B.cyl((0, y + s * 0.06, tz), 0.22, 0.04, "trim", "Y", 32, bevel=0.008)
        for i in range(8):                                                        # cap bolts
            a = i * math.tau / 8 + math.pi / 8
            B.cyl((math.cos(a) * 0.25, y + s * 0.05, tz + math.sin(a) * 0.25), 0.018, 0.025, "metal", "Y", 6)
    for y in (ty - 0.2, ty + 0.2):                                                # steel bands
        B.torus((0, y, tz), TANK_R + 0.012, 0.022, "metal", seg=32)
        B.box((0.0, y, tz - TANK_R - 0.02), (0.08, 0.06, 0.05), "metal", 0.01)    # band clamp
    # acid fluid (moving part) + bubbles bulging at its surface
    B.cyl((0, ty, tz), FLUID_R, TANK_LEN - 0.04, "acid", "Y", 32, group="AcidFluid")
    for _ in range(26):
        a = rng.uniform(-math.pi * 0.85, math.pi * 0.85)
        y = ty + rng.uniform(-half + 0.06, half - 0.06)
        r = rng.uniform(0.012, 0.032)
        rad = FLUID_R - r * 0.35
        B.ico((math.cos(a) * rad, y, tz + math.sin(a) * rad), r, "bubble", "AcidFluid", sub=1)

    # pressure gauge on the front cap
    g = GAUGE_LOCAL
    fy = ty + half + 0.04
    B.cyl((0, fy, 0.98), 0.03, 0.08, "metal", "Z", 12)                            # stem
    B.cyl((0, g.y, g.z), 0.115, 0.07, "trim", "X", 32, bevel=0.01)                # housing
    B.torus((0.036, g.y, g.z), 0.105, 0.012, "metal", "X", seg=32)               # bezel
    B.cyl((0.036, g.y, g.z), 0.098, 0.006, "gauge", "X", 32)                      # face
    for i in range(9):                                                            # ticks
        a = math.radians(-120 + i * 30)
        B.box((0.04, g.y - math.sin(a) * 0.075, g.z + math.cos(a) * 0.075), (0.004, 0.008, 0.025), "trim", 0.0,
              rot=(a, 0, 0))
    for i in range(3):                                                            # red zone (high side, -Y)
        a = math.radians(-120 + i * 12)
        B.box((0.04, g.y - math.sin(a) * 0.08, g.z + math.cos(a) * 0.08), (0.004, 0.024, 0.014), "needle", 0.0,
              rot=(a, 0, 0))
    B.cyl((0.04, g.y, g.z), 0.098, 0.004, "glass", "X", 32)                       # gauge glass
    # needle (moving): origin on pivot, rotates about local X
    B.box((NEEDLE_PIVOT_LOCAL.x, g.y, g.z + 0.035), (0.006, 0.012, 0.08), "needle", 0.0, group="Needle")
    B.cyl((NEEDLE_PIVOT_LOCAL.x, g.y, g.z), 0.012, 0.008, "trim", "X", 10, group="Needle")

    # valve wheel on the rear cap (moving): origin on stem, spins about local Z
    vy = ty - half - 0.04
    B.cyl((0, vy, 0.97), 0.028, 0.1, "metal", "Z", 12)
    v = VALVE_LOCAL
    B.torus((0, v.y, v.z), 0.1, 0.016, "trim", "Z", group="Valve", seg=24)
    for i in range(4):
        a = i * math.pi / 4
        B.box((0, v.y, v.z), (0.19, 0.018, 0.014), "trim", 0.0, rot=(0, 0, a), group="Valve")
    B.cyl((0, v.y, v.z + 0.005), 0.03, 0.04, "metal", "Z", 12, group="Valve")
    for i in range(6):                                                            # grip knobs on rim
        a = i * math.tau / 6
        B.blob((math.cos(a) * 0.1, v.y + math.sin(a) * 0.1, v.z), 0.022, (1, 1, 1), "metal", "Valve", seg=8, rings=6)
    # tag the capsule's static pieces so they join into Capsule<Slot> meshes under the Capsule empty
    for i in range(capsule_first, len(B.objs)):
        o, grp = B.objs[i]
        if grp in SLOTS:
            B.objs[i] = (o, "Capsule_" + grp)

    # ---------------- barrel: vented shroud, steel barrel, flared nozzle
    bz = 0.05
    B.cyl((0, 1.2, bz), 0.17, 0.8, "trim", "Y", 28)
    for y in (0.82, 1.58):
        B.torus((0, y, bz), 0.172, 0.022, "metal", seg=28)
    for i in range(5):                                                            # glowing vent slots
        y = 0.94 + i * 0.13
        for a in (0, math.pi / 2, math.pi):
            x, z = math.cos(a) * 0.168, bz + math.sin(a) * 0.168
            B.box((x, y, z), (0.03 if a != math.pi / 2 else 0.1, 0.07, 0.1 if a != math.pi / 2 else 0.03),
                  "acid", 0.0)
    B.cyl((0, 1.98, bz), 0.075, 0.8, "metal", "Y", 20)
    for y in (1.72, 2.12):
        B.cyl((0, y, bz), 0.09, 0.05, "trim", "Y", 20, bevel=0.008)
    noz = [(0.088, 2.24), (0.1, 2.27), (0.1, 2.34), (0.115, 2.4), (0.14, 2.47), (0.165, 2.53),
           (0.18, 2.585), (0.185, 2.62), (0.175, 2.64), (0.155, 2.635), (0.13, 2.6), (0.1, 2.54), (0.08, 2.5)]
    B.lathe(noz, "trim", (0, 0, bz), v=24)
    B.cyl((0, 2.5, bz), 0.08, 0.01, "acid", "Y", 24)                              # glow inside nozzle
    B.torus((0, 2.33, bz), 0.103, 0.014, "metal", seg=24)
    for i in range(6):                                                            # nozzle fins
        a = i * math.tau / 6
        B.box((math.cos(a) * 0.13, 2.42, bz + math.sin(a) * 0.13), (0.02, 0.14, 0.05), "trim", 0.006,
              rot=(0, -a, 0))
    # corrosion stains on barrel/nozzle + acid drips off the nozzle lip
    def nozzle_r(y):
        for (r0, y0), (r1, y1) in zip(noz, noz[1:]):
            if y0 <= y <= y1:
                return r0 + (r1 - r0) * (y - y0) / (y1 - y0)
        return noz[0][0]
    for _ in range(7):                                                            # barrel corrosion
        ac = rng.uniform(-math.pi * 0.55, math.pi * 0.3)
        yc = rng.choice((rng.uniform(1.82, 2.03), 2.19))
        B.cyl_decal(ac, yc, rng.uniform(0.5, 0.85), rng.uniform(0.035, 0.06), lambda y: 0.075, "stain",
                    (0, 0, bz))
    for _ in range(5):                                                            # nozzle bell corrosion
        ac = rng.uniform(-math.pi * 0.6, math.pi * 0.35)
        yc = rng.uniform(2.5, 2.57)
        B.cyl_decal(ac, yc, rng.uniform(0.3, 0.5), rng.uniform(0.03, 0.045), nozzle_r, "stain", (0, 0, bz))
    for x, y, s, r in ((0.0, 2.61, 2.4, 0.03), (0.07, 2.6, 1.6, 0.024), (-0.08, 2.59, 1.3, 0.02)):
        zt = bz - math.sqrt(max(0.18 ** 2 - x ** 2, 0)) + 0.01
        B.blob((x, y, zt - r * s * 0.6), r, (1, 1, s), "acid")
    # pump rail + pump (moving)
    B.cyl((0, 1.19, -0.16), 0.028, 0.78, "metal", "Y", 12)
    B.box((0, 1.56, -0.14), (0.08, 0.05, 0.1), "trim", 0.008)
    p = PUMP_LOCAL
    B.box((0, p.y, p.z - 0.01), (0.22, 0.42, 0.18), "grip", 0.04, group="Pump")
    for i in range(5):
        B.box((0, p.y - 0.16 + i * 0.08, p.z - 0.01), (0.235, 0.03, 0.19), "trim", 0.006, group="Pump")
    B.box((0, p.y, p.z + 0.09), (0.1, 0.42, 0.05), "trim", 0.01, group="Pump")    # rail collar
    # pilot light / drip tube under the barrel
    B.cyl((0, 1.98, -0.1), 0.026, 0.72, "metal", "Y", 10)
    for y in (1.78, 2.15):
        B.box((0, y, -0.04), (0.035, 0.04, 0.1), "trim", 0.005)
    B.cyl((0, 2.36, -0.1), 0.042, 0.03, "trim", "Y", 14)
    B.ico((0, 2.4, -0.1), 0.038, "acid", sub=2)                                # pilot bulb
    for x in (-0.03, 0.03):
        B.box((x, 2.41, -0.1), (0.008, 0.07, 0.085), "trim", 0.0)                # bulb cage
    B.blob((0, 2.41, -0.16), 0.018, (1, 1, 2.0), "acid")                        # hanging drip

    # ---------------- hose: tank front cap -> shroud (right side), with clamps
    hp = [(0.12, ty + half + 0.1, tz - 0.08), (0.24, 0.52, 0.5), (0.27, 0.72, 0.26), (0.165, 0.92, 0.12)]
    B.hose(hp, 0.042, "hose")
    B.cyl_dir(Vector(hp[0]) + Vector((0.02, 0.02, -0.01)), Vector(hp[1]) - Vector(hp[0]), 0.06, 0.07, "metal")
    B.cyl_dir(Vector(hp[3]) + Vector((0.01, -0.02, 0.02)), Vector(hp[3]) - Vector(hp[2]), 0.06, 0.07, "metal")

    # ---------------- sights
    B.box((0, 1.5, 0.25), (0.08, 0.08, 0.06), "trim", 0.01)
    B.box((0, 1.5, 0.3), (0.03, 0.04, 0.08), "metal", 0.005)
    B.ico((0, 1.5, 0.345), 0.012, "acid", sub=1)
    for x in (-0.045, 0.045):
        B.box((x, 0.68, 0.33), (0.025, 0.05, 0.09), "metal", 0.005)

    # ---------------- join per group
    groups = {}
    for o, grp in B.objs:
        groups.setdefault(grp, []).append(o)
    names = {k: k.capitalize() for k in SLOTS}
    names["needle"] = "RedMarks"            # static red gauge marks (the moving needle is "Needle")
    origins = {"Pump": PUMP_LOCAL, "AcidFluid": FLUID_BOTTOM_LOCAL, "Needle": NEEDLE_PIVOT_LOCAL,
               "Valve": VALVE_LOCAL}
    root = bpy.data.objects.new(f"{prefix}AcidSpitter", None)
    root.empty_display_size = 0.5
    bpy.context.scene.collection.objects.link(root)
    capsule = bpy.data.objects.new(f"{prefix}Capsule", None)       # detachable tank: swap it on reload
    capsule.empty_display_size = 0.35
    capsule.location = CAPSULE_LOCAL
    bpy.context.scene.collection.objects.link(capsule)
    capsule.parent = root
    out = {}
    for grp, objs in groups.items():
        if grp.startswith("Capsule_"):
            nm = "Capsule" + ("RedMarks" if grp == "Capsule_needle" else grp[8:].capitalize())
        else:
            nm = names.get(grp, grp)
        o = _join(objs, f"{prefix}{nm}", origins.get(grp, Vector((0, 0, 0))))
        if grp.startswith("Capsule_") or grp in ("AcidFluid", "Needle", "Valve"):
            o.parent = capsule
            o.matrix_parent_inverse = Matrix.Translation(-CAPSULE_LOCAL)
        else:
            o.parent = root
        out[grp] = o
    muzzle = bpy.data.objects.new(f"{prefix}Muzzle", None)
    muzzle.location = MUZZLE_LOCAL
    muzzle.empty_display_size = 0.15
    bpy.context.scene.collection.objects.link(muzzle)
    muzzle.parent = root
    root.location = location
    bpy.context.scene.cursor.location = (0, 0, 0)
    return {
        "root": root, "pump": out["Pump"], "fluid": out["AcidFluid"], "needle": out["Needle"],
        "valve": out["Valve"], "muzzle": muzzle, "mats": mats, "palette": palette, "prefix": prefix,
        "static": [out[g] for g in SLOTS if g in out],
        "capsule": capsule,                                   # empty at the tank centre; children = whole tank
        "capsule_parts": [o for g, o in out.items() if g.startswith("Capsule_") or g in ("AcidFluid", "Needle", "Valve")],
    }


# ---------------------------------------------------------------- staging helpers (shared with meat slinger)
def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def setup_stage(bg=(0.03, 0.045, 0.03), res=(1280, 720)):
    scene = bpy.context.scene
    world = bpy.data.worlds.new("World"); scene.world = world; world.use_nodes = True
    bgn = world.node_tree.nodes["Background"]
    bgn.inputs["Color"].default_value = (*bg, 1); bgn.inputs["Strength"].default_value = 0.6
    for n, loc, e in (("Key", (4, -3, 5), 900), ("Fill", (-4, 3, 2), 300), ("Rim", (0, 6, 2), 350)):
        ld = bpy.data.lights.new(n, "AREA"); ld.energy = e; ld.size = 4
        l = bpy.data.objects.new(n, ld); l.location = loc
        l.rotation_euler = (-Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        scene.collection.objects.link(l)
    engines = {e.identifier for e in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items}
    scene.render.engine = "BLENDER_EEVEE_NEXT" if "BLENDER_EEVEE_NEXT" in engines else "BLENDER_EEVEE"
    scene.view_settings.view_transform = "Standard"
    scene.render.resolution_x, scene.render.resolution_y = res
    return scene


def add_tank_glow(gun, energy=25):
    """Optional render-only green point light inside the tank (not exported)."""
    ld = bpy.data.lights.new("AcidGlow", "POINT"); ld.energy = energy; ld.color = (0.4, 1.0, 0.1)
    ld.shadow_soft_size = 0.2
    if hasattr(ld, "use_shadow"):
        ld.use_shadow = False
    l = bpy.data.objects.new("AcidGlow", ld)
    l.location = gun["root"].matrix_world @ Vector((0.0, TANK_Y, TANK_Z))
    bpy.context.scene.collection.objects.link(l)
    return l


def add_camera(loc, target, lens=42, ortho_scale=None):
    scene = bpy.context.scene
    cd = bpy.data.cameras.new("Cam"); cam = bpy.data.objects.new("Cam", cd)
    scene.collection.objects.link(cam)
    cam.location = loc
    cam.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
    if ortho_scale:
        cd.type = "ORTHO"; cd.ortho_scale = ortho_scale
    else:
        cd.lens = lens
    scene.camera = cam
    return cam


def export_fbx(gun, path):
    """Export one gun (root + all its parts) as FBX for Roblox Studio."""
    bpy.ops.object.select_all(action="DESELECT")
    gun["root"].select_set(True)
    for c in gun["root"].children_recursive:
        c.select_set(True)
    bpy.ops.export_scene.fbx(filepath=path, use_selection=True, object_types={"MESH", "EMPTY"},
                             apply_scale_options="FBX_SCALE_UNITS", axis_forward="-Z", axis_up="Y",
                             bake_anim=False)


def triangle_count(gun):
    return sum(len(p.vertices) - 2 for o in gun["root"].children if o.type == "MESH" for p in o.data.polygons)


if __name__ == "__main__":
    reset_scene()
    setup_stage()
    gun = build_gun()
    print(f"[AcidSpitter] triangles: {triangle_count(gun)}")
    for o in gun["root"].children:
        if o.type == "MESH":
            print("  ", o.name, sum(len(p.vertices) - 2 for p in o.data.polygons))
    add_tank_glow(gun)
    add_camera((5.7, 0.85, 1.9), (0, 0.42, 0.32))
    bpy.context.scene.render.filepath = os.path.join(HERE, "AcidSpitter_refined.png")
    bpy.ops.render.render(write_still=True)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, "AcidSpitter_refined.blend"))
    export_fbx(gun, os.path.join(HERE, "AcidSpitter_refined.fbx"))
    print("[AcidSpitter] refined model ok")
