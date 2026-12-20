"""Meat Slinger base model (concept A, "Grinder Launcher") for Terrible Zombies.

Shared module: other scripts import it from Blender with
    import sys, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    import meat_slinger_model as msm

Conventions
- The gun points along +Y, up is +Z. 1 unit = 1 Roblox stud. Origin = the root empty (centre of the receiver).
- build_gun(palette, prefix, location) builds one gun and returns a dict of handles (see bottom of build_gun).
- Static geometry is joined into one mesh per colour slot: <prefix>Paint, Trim, Metal, Wood, Meat, Sauce
  (so each can be recoloured on its own in Roblox Studio).
- Moving parts stay separate: <prefix>Crank (origin on its axle, spins about local X),
  <prefix>HopperMeat (meatballs sitting in the hopper), <prefix>LoadedMeat (the meatball in the muzzle).
- <prefix>Muzzle is an empty at the muzzle tip: spawn shots / sauce from it.

Run on its own to render a test still:  blender --background --python meat_slinger_model.py
"""
import bpy, math, os, random
from mathutils import Vector, Matrix

HERE = os.path.dirname(os.path.abspath(__file__))

# palette slot -> (base colour, metallic, roughness, emission strength)
CLASSIC = {
    "name": "Butcher Classic",
    "paint":    ((0.55, 0.035, 0.03), 0.0, 0.4, 0.0),
    "trim":     ((0.05, 0.05, 0.055), 0.9, 0.4, 0.0),
    "metal":    ((0.62, 0.64, 0.67), 1.0, 0.25, 0.0),
    "wood":     ((0.28, 0.13, 0.05), 0.0, 0.6, 0.0),
    "meat":     ((0.22, 0.045, 0.02), 0.0, 0.65, 0.0),
    "meatdark": ((0.1, 0.025, 0.012), 0.0, 0.75, 0.0),
    "sauce":    ((0.42, 0.02, 0.008), 0.0, 0.12, 0.0),
}

MUZZLE_LOCAL = Vector((0, 1.92, 0.05))
CRANK_PIVOT_LOCAL = Vector((0.3, -0.15, 0.3))
HOPPER_CENTER_LOCAL = Vector((0, -0.15, 1.12))
HOPPER_SHOTS = 4
HOPPER_BALLS_LOCAL = [Vector((0.135 * math.cos(math.radians(a)), -0.15 + 0.135 * math.sin(math.radians(a)), 1.13))
                      for a in (90, 210, 330)] + [Vector((0, -0.15, 1.32))]


def make_material(name, spec):
    color, metal, rough, emit = spec
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*color, 1)
    b.inputs["Metallic"].default_value = metal
    b.inputs["Roughness"].default_value = rough
    if emit:
        b.inputs["Emission Color"].default_value = (*color, 1)
        b.inputs["Emission Strength"].default_value = emit
    m.diffuse_color = (*color, 1)
    return m


def make_materials(palette, prefix=""):
    return {k: make_material(f"{prefix}{k}", palette[k])
            for k in ("paint", "trim", "metal", "wood", "meat", "meatdark", "sauce")}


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

    def cyl(self, loc, r, d, mat, axis="Y", v=24, r2=None, rot=None, group=None):
        rr = rot or ROT[axis]
        if r2 is None:
            bpy.ops.mesh.primitive_cylinder_add(vertices=v, radius=r, depth=d, location=loc, rotation=rr)
        else:
            bpy.ops.mesh.primitive_cone_add(vertices=v, radius1=r, radius2=r2, depth=d, location=loc, rotation=rr)
        return self._add(bpy.context.object, mat, group, smooth=True)

    def torus(self, loc, R, r, mat, axis="Y", group=None):
        bpy.ops.mesh.primitive_torus_add(major_radius=R, minor_radius=r, major_segments=28,
                                         minor_segments=8, location=loc, rotation=ROT[axis])
        return self._add(bpy.context.object, mat, group, smooth=True)

    def blob(self, loc, r, scale, mat, group=None, rot=(0, 0, 0)):
        bpy.ops.mesh.primitive_uv_sphere_add(radius=r, segments=12, ring_count=8, location=loc, rotation=rot)
        o = bpy.context.object
        o.scale = scale
        bpy.ops.object.transform_apply(scale=True, rotation=True)
        return self._add(o, mat, group, smooth=True)

    def meatball(self, loc, r, group, sauce=True):
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=3, radius=r, location=loc)
        o = bpy.context.object
        for vert in o.data.vertices:
            vert.co *= 1 + self.rng.uniform(-0.1, 0.08)
        self._add(o, "meat", group, smooth=True)
        o.data.materials.append(self.mats["meatdark"])
        for p in o.data.polygons:
            if self.rng.random() < 0.3:
                p.material_index = 1
        if sauce:
            for _ in range(3):
                d = Vector((self.rng.uniform(-1, 1), self.rng.uniform(-1, 1), self.rng.uniform(0.3, 1))).normalized()
                self.blob(Vector(loc) + d * r * 0.86, r * 0.32, (1, 1, 0.4), "sauce", group,
                          rot=d.to_track_quat("Z", "Y").to_euler())
        return o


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
def build_gun(palette=CLASSIC, prefix="", location=(0, 0, 0), seed=11):
    mats = make_materials(palette, prefix)
    B = _Builder(mats, seed)

    # receiver
    B.box((0, 0, 0), (0.46, 1.5, 0.56), "paint", 0.06)
    for y in (-0.72, 0.72):
        B.box((0, y, 0), (0.49, 0.07, 0.59), "trim", 0.015)
    B.box((0, 0.05, 0.3), (0.14, 1.25, 0.05), "trim", 0.01)                       # top rail
    for side in (-1, 1):
        B.box((side * 0.235, 0.1, -0.02), (0.02, 0.9, 0.3), "trim", 0.008)       # side panel
        for y in (-0.5, 0.1, 0.62):
            for z in (0.19, -0.2):
                B.cyl((side * 0.24, y, z), 0.028, 0.03, "metal", "X", 8)          # rivets
    # stock + butt pad
    B.box((0, -1.15, -0.07), (0.34, 0.85, 0.42), "wood", 0.06)
    B.box((0, -1.6, -0.08), (0.38, 0.08, 0.5), "trim", 0.025)
    B.box((0, -0.95, -0.07), (0.36, 0.06, 0.44), "trim", 0.01)                   # stock band
    # pistol grip + trigger
    B.box((0, -0.45, -0.5), (0.26, 0.3, 0.62), "wood", 0.06, rot=(math.radians(-15), 0, 0))
    B.torus((0, -0.1, -0.41), 0.14, 0.025, "trim", "X")
    B.box((0, -0.1, -0.36), (0.05, 0.05, 0.16), "metal", 0.01, rot=(math.radians(15), 0, 0))
    # grinder hopper (funnel) with dark inner floor + rim
    B.cyl((0, -0.15, 0.42), 0.17, 0.32, "metal", "Z", 24)
    B.cyl((0, -0.15, 0.8), 0.17, 0.48, "metal", "Z", 32, r2=0.37)
    B.cyl((0, -0.15, 1.03), 0.34, 0.02, "trim", "Z", 32)
    B.torus((0, -0.15, 1.04), 0.37, 0.03, "trim", "Z")
    # sauce dribbling over the hopper rim
    B.blob((0.33, -0.05, 0.93), 0.045, (1, 1, 2.2), "sauce")
    B.blob((-0.2, -0.42, 0.96), 0.04, (1, 1, 1.8), "sauce")
    # grinder tube barrel
    B.cyl((0, 1.2, 0.05), 0.27, 1.0, "metal", "Y", 32)
    for y in (0.85, 1.15, 1.45):
        B.torus((0, y, 0.05), 0.28, 0.03, "trim")
    B.cyl((0, 1.73, 0.05), 0.33, 0.14, "trim", "Y", 32)                          # threaded collar
    for a in range(4):                                                            # collar wings
        ang = a * math.pi / 2 + math.pi / 4
        B.box((math.cos(ang) * 0.38, 1.73, 0.05 + math.sin(ang) * 0.38), (0.12, 0.12, 0.12), "trim", 0.02,
              rot=(0, -ang, 0))
    B.cyl((0, 1.8, 0.05), 0.27, 0.02, "metal", "Y", 32)                          # grinder plate
    for a in range(10):
        ang = a * math.tau / 10
        B.cyl((math.cos(ang) * 0.205, 1.812, 0.05 + math.sin(ang) * 0.205), 0.03, 0.01, "trim", "Y", 8)
    # sauce drips under the muzzle
    for x, z, s in ((0, -0.27, 2.0), (0.13, -0.24, 1.5), (-0.15, -0.22, 1.3)):
        B.blob((x, 1.8, z), 0.04, (1, 1, s), "sauce")
    # foregrip + sights
    B.box((0, 0.95, -0.21), (0.1, 0.3, 0.14), "trim", 0.01)
    B.cyl((0, 0.95, -0.33), 0.12, 0.55, "wood", "Y", 16)
    B.box((0, 1.6, 0.36), (0.1, 0.1, 0.06), "trim", 0.01)
    B.box((0, 1.6, 0.42), (0.035, 0.05, 0.1), "metal", 0.005)
    for x in (-0.05, 0.05):
        B.box((x, 0.55, 0.38), (0.03, 0.06, 0.1), "metal", 0.005)
    # crank (moving part) on the right side
    p = CRANK_PIVOT_LOCAL
    B.cyl((0.27, p.y, p.z), 0.05, 0.12, "metal", "X", 12, group="Crank")
    B.cyl((p.x + 0.04, p.y, p.z), 0.08, 0.07, "trim", "X", 16, group="Crank")
    B.box((p.x + 0.07, p.y, p.z + 0.19), (0.05, 0.09, 0.45), "trim", 0.015, group="Crank")
    B.cyl((p.x + 0.17, p.y, p.z + 0.36), 0.06, 0.2, "wood", "X", 12, group="Crank")
    # meatballs
    # 4 meatballs in the hopper = 4 shots: three in a ring, one stacked on top (HopperBall4 is fired first)
    for i, (x, y, z) in enumerate(HOPPER_BALLS_LOCAL):
        B.meatball((x, y, z), 0.13, f"HopperBall{i + 1}")
    B.meatball((0, 1.86, 0.05), 0.2, "LoadedMeat")

    # join per group
    groups = {}
    for o, g in B.objs:
        groups.setdefault(g, []).append(o)
    names = {"paint": "Paint", "trim": "Trim", "metal": "Metal", "wood": "Wood", "sauce": "Sauce"}
    root = bpy.data.objects.new(f"{prefix}MeatSlinger", None)
    root.empty_display_size = 0.5
    bpy.context.scene.collection.objects.link(root)
    out = {"root": root, "mats": mats, "palette": palette, "prefix": prefix}
    hopper = bpy.data.objects.new(f"{prefix}HopperMeat", None)    # empty holding the 4 hopper meatballs
    hopper.empty_display_size = 0.2
    hopper.location = HOPPER_CENTER_LOCAL
    bpy.context.scene.collection.objects.link(hopper)
    hopper.parent = root
    out["HopperMeat"] = hopper
    for g, objs in groups.items():
        if g == "Crank":
            origin = CRANK_PIVOT_LOCAL
        elif g.startswith("HopperBall"):
            origin = HOPPER_BALLS_LOCAL[int(g[-1]) - 1]
        else:
            origin = Vector((0, 0, 0))
        o = _join(objs, f"{prefix}{names.get(g, g)}", origin)
        if g.startswith("HopperBall"):
            o.parent = hopper
            o.location = origin - HOPPER_CENTER_LOCAL
        else:
            o.parent = root
        out[g] = o
    muzzle = bpy.data.objects.new(f"{prefix}Muzzle", None)
    muzzle.location = MUZZLE_LOCAL
    muzzle.empty_display_size = 0.15
    bpy.context.scene.collection.objects.link(muzzle)
    muzzle.parent = root
    root.location = location
    bpy.context.scene.cursor.location = (0, 0, 0)
    return {
        "root": root, "crank": out["Crank"], "hopper": out["HopperMeat"], "loaded": out["LoadedMeat"],
        "muzzle": muzzle, "mats": mats, "palette": palette, "prefix": prefix,
        "static": [out[g] for g in ("paint", "trim", "metal", "wood", "sauce")],
        "hopper_balls": [out[f"HopperBall{i + 1}"] for i in range(HOPPER_SHOTS)],   # bottom ring..., top
        "ammo": HOPPER_SHOTS,
    }


# ---------------------------------------------------------------- staging helpers
def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def setup_stage(bg=(0.05, 0.035, 0.03), res=(1280, 720)):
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


if __name__ == "__main__":
    reset_scene()
    setup_stage()
    gun = build_gun()
    tris = sum(len(p.vertices) - 2 for o in gun["root"].children if o.type == "MESH" for p in o.data.polygons)
    print(f"[MeatSlinger] triangles: {tris}")
    add_camera((5.4, 1.0, 2.0), (0, 0.3, 0.3))
    bpy.context.scene.render.filepath = os.path.join(HERE, "MeatSlinger_refined.png")
    bpy.ops.render.render(write_still=True)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, "MeatSlinger.blend"))
    print("[MeatSlinger] base model ok")
