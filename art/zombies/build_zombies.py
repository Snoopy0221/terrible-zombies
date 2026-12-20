"""Builds the six rigged zombie models for Terrible Zombies.

Run from the project folder (Blender 4.2 or newer):

    blender --background --python art/zombies/build_zombies.py

It writes, for each look in LOOKS below:
    assets/models/zombies/<name>.glb   skinned mesh + skeleton + idle/walk/attack
and art/zombies/zombies.blend with all six side by side, for editing by hand.

Conventions, so the models drop straight onto the game's zombie:
- 1 Blender unit = 1 m, feet on the ground at the origin.
- The model faces Blender +Y, which is Godot -Z (the way zombies face in game).
- One skeleton for all six, bone names from Godot's humanoid profile
  (Hips, Spine, Chest, Neck, Head, LeftShoulder, LeftUpperArm, ...), so
  animations retarget without remapping.
- Rest pose is an A-pose; the animations put the arms out in front.
"""

import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Matrix, Quaternion, Vector, noise
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(os.path.abspath(__file__))
PROJECT = os.path.dirname(os.path.dirname(HERE))
GLB_DIR = os.path.join(PROJECT, "assets", "models", "zombies")
PREVIEW_DIR = None  # set with --preview <folder> to render pictures

# --- The six looks --------------------------------------------------------
# Same fields and values as resources/zombies/looks/*.tres, so the code-built
# zombie and the model agree on proportions and colours.

def C(r, g, b):
    return (r, g, b, 1.0)

BASE = dict(
    height=1.0, girth=1.0, limb=1.0, head=1.0, arm_length=1.0, belly=1.0,
    skin=C(0.42, 0.52, 0.36), shirt=C(0.36, 0.28, 0.3), pants=C(0.24, 0.27, 0.34),
    eye=C(0.95, 0.85, 0.3), accent=C(0.6, 0.1, 0.1), hair=C(0.15, 0.12, 0.1),
    shoe=C(0.12, 0.1, 0.09),
    hat="hair", sleeves="short", bare_legs=False, shorts=False, gown=False,
    tie=False, vest=False, belt=True, shoes=True, wounds=2, seed=1,
)

LOOKS = {
    "office_worker": dict(skin=C(0.45, 0.55, 0.4), shirt=C(0.78, 0.77, 0.7),
        pants=C(0.15, 0.16, 0.2), accent=C(0.55, 0.08, 0.1), hair=C(0.12, 0.09, 0.07),
        hat="hair", sleeves="long", tie=True, wounds=2, seed=11),
    "construction_worker": dict(height=1.05, girth=1.15, limb=1.15, skin=C(0.45, 0.5, 0.35),
        shirt=C(0.4, 0.42, 0.48), pants=C(0.22, 0.3, 0.45), accent=C(0.95, 0.45, 0.05),
        shoe=C(0.3, 0.2, 0.1), hat="hard_hat", sleeves="short", vest=True, wounds=3, seed=22),
    "hospital_patient": dict(girth=0.85, limb=0.85, skin=C(0.6, 0.63, 0.55),
        shirt=C(0.55, 0.68, 0.75), eye=C(0.9, 0.15, 0.1), hat="none", sleeves="short",
        bare_legs=True, gown=True, belt=False, shoes=False, wounds=1, seed=33),
    "bloated": dict(height=0.92, girth=1.5, limb=1.3, head=1.1, arm_length=0.9, belly=1.6,
        skin=C(0.45, 0.5, 0.3), shirt=C(0.6, 0.55, 0.4), pants=C(0.3, 0.24, 0.18),
        eye=C(0.7, 0.95, 0.2), hat="none", sleeves="none", wounds=5, seed=44),
    "jogger": dict(height=1.1, girth=0.9, limb=0.9, arm_length=1.1, skin=C(0.4, 0.48, 0.35),
        shirt=C(0.7, 0.12, 0.12), pants=C(0.1, 0.1, 0.12), hair=C(0.6, 0.5, 0.25),
        shoe=C(0.85, 0.85, 0.85), hat="hair", sleeves="none", bare_legs=True, shorts=True,
        belt=False, wounds=2, seed=55),
    "cop": dict(girth=1.05, skin=C(0.42, 0.5, 0.4), shirt=C(0.12, 0.16, 0.3),
        pants=C(0.1, 0.12, 0.22), accent=C(0.08, 0.1, 0.2), hat="cap", sleeves="long",
        wounds=2, seed=66),
}

BLOOD = C(0.3, 0.02, 0.02)
DARK = C(0.05, 0.03, 0.03)
MOUTH = C(0.12, 0.02, 0.02)
BELT = C(0.09, 0.07, 0.05)
STRIPE = C(0.85, 0.85, 0.78)


# --- Skeleton -------------------------------------------------------------

def skeleton(L):
    """Joint positions (metres, facing +Y, character's left at -X) and bones."""
    hs, gs, ls, al = L["height"], L["girth"], L["limb"], L["arm_length"]
    j = {}
    j["pelvis"] = Vector((0, 0, 0.93 * hs))
    j["belly"] = Vector((0, 0.0, 1.09 * hs))
    j["chest"] = Vector((0, 0, 1.27 * hs))
    j["upperchest"] = Vector((0, 0, 1.40 * hs))
    j["neckbase"] = Vector((0, 0, 1.47 * hs))
    j["necktop"] = Vector((0, 0, 1.55 * hs))
    hr = 0.118 * L["head"]
    j["headc"] = Vector((0, 0.005, j["necktop"].z + hr * 0.95))
    j["headtop"] = j["headc"] + Vector((0, 0, hr * 1.15))
    down = Vector((-math.cos(math.radians(48)), 0, -math.sin(math.radians(48))))
    for side, sx in (("L", -1), ("R", 1)):
        d = Vector((sx * abs(down.x), 0, down.z))
        j["clav" + side] = Vector((sx * 0.03, 0, 1.42 * hs))
        j["shoulder" + side] = Vector((sx * (0.165 * gs + 0.02), 0, 1.42 * hs))
        j["elbow" + side] = j["shoulder" + side] + d * 0.29 * hs * al
        j["wrist" + side] = j["elbow" + side] + d * 0.26 * hs * al
        j["hand" + side] = j["wrist" + side] + d * 0.07 * hs
        j["finger" + side] = j["hand" + side] + d * 0.1 * hs
        j["thumb" + side] = j["hand" + side] + Vector((0, 0.05, -0.02)) * hs
        hx = sx * max(0.1 * gs, 0.08 * ls + 0.02)
        j["hip" + side] = Vector((hx, 0, 0.88 * hs))
        j["knee" + side] = Vector((hx, 0.012, 0.48 * hs))
        j["ankle" + side] = Vector((hx, -0.01, 0.085))
        j["ball" + side] = Vector((hx, 0.1, 0.03))
        j["toe" + side] = Vector((hx, 0.16, 0.025))
    # name: (head joint, tail joint, parent)
    bones = {
        "Hips": ("pelvis", "belly", None),
        "Spine": ("belly", "chest", "Hips"),
        "Chest": ("chest", "upperchest", "Spine"),
        "UpperChest": ("upperchest", "neckbase", "Chest"),
        "Neck": ("neckbase", "necktop", "UpperChest"),
        "Head": ("necktop", "headtop", "Neck"),
    }
    for side, name in (("L", "Left"), ("R", "Right")):
        bones.update({
            name + "Shoulder": ("clav" + side, "shoulder" + side, "UpperChest"),
            name + "UpperArm": ("shoulder" + side, "elbow" + side, name + "Shoulder"),
            name + "LowerArm": ("elbow" + side, "wrist" + side, name + "UpperArm"),
            name + "Hand": ("wrist" + side, "finger" + side, name + "LowerArm"),
            name + "UpperLeg": ("hip" + side, "knee" + side, "Hips"),
            name + "LowerLeg": ("knee" + side, "ankle" + side, name + "UpperLeg"),
            name + "Foot": ("ankle" + side, "ball" + side, name + "LowerLeg"),
            name + "Toes": ("ball" + side, "toe" + side, name + "Foot"),
        })
    return j, bones, hr


# --- Body mesh ------------------------------------------------------------

def build_body(name, L, j, hr):
    """Skin-modifier body from a joint graph, plus a sculpted head. Returns a mesh object."""
    gs, ls, belly = L["girth"], L["limb"], L["belly"]
    verts, radii, edges = [], [], []

    def add(p, rx, ry=None):
        verts.append(p.copy())
        radii.append((rx, ry if ry is not None else rx))
        return len(verts) - 1

    def chain(ids):
        for a, b in zip(ids, ids[1:]):
            edges.append((a, b))

    pelvis = add(j["pelvis"], 0.15 * gs, 0.11 * gs)
    bel = add(j["belly"] + Vector((0, 0.02 * (belly - 1), 0)), 0.14 * gs * belly, 0.105 * gs * belly)
    chest = add(j["chest"], 0.16 * gs * (1 + (belly - 1) * 0.4), 0.11 * gs * (1 + (belly - 1) * 0.4))
    upper = add(j["upperchest"], 0.15 * gs, 0.095 * gs)
    nb = add(j["neckbase"], 0.06 * ls, 0.058 * ls)
    nt = add(j["necktop"], 0.05 * ls, 0.05 * ls)
    chain([pelvis, bel, chest, upper, nb, nt])
    for s in "LR":
        sh = add(j["shoulder" + s], 0.055 * ls)
        el = add(j["elbow" + s], 0.042 * ls)
        wr = add(j["wrist" + s], 0.032 * ls)
        ha = add(j["hand" + s], 0.042 * ls, 0.02 * ls)
        fi = add(j["finger" + s], 0.026 * ls, 0.013 * ls)
        th = add(j["thumb" + s], 0.014 * ls)
        chain([upper, sh, el, wr, ha, fi])
        edges.append((ha, th))
        hp = add(j["hip" + s], 0.085 * ls)
        kn = add(j["knee" + s], 0.058 * ls)
        an = add(j["ankle" + s], 0.045 * ls)
        ba = add(j["ball" + s], 0.045 * ls, 0.03 * ls)
        to = add(j["toe" + s], 0.035 * ls, 0.025 * ls)
        chain([pelvis, hp, kn, an, ba, to])

    me = bpy.data.meshes.new(name + "_skel")
    me.from_pydata(verts, edges, [])
    ob = bpy.data.objects.new(name + "_skel", me)
    bpy.context.scene.collection.objects.link(ob)
    skin = ob.modifiers.new("Skin", "SKIN")
    skin.branch_smoothing = 0.6
    skin.use_smooth_shade = True
    for i, r in enumerate(radii):
        sv = me.skin_vertices[0].data[i]
        sv.radius = r
        sv.use_root = i == pelvis
    sub = ob.modifiers.new("Sub", "SUBSURF")
    sub.levels = 2
    sub.render_levels = 2
    dg = bpy.context.evaluated_depsgraph_get()
    body_me = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
    bpy.data.objects.remove(ob)
    bpy.data.meshes.remove(me)

    bm = bmesh.new()
    bm.from_mesh(body_me)
    bpy.data.meshes.remove(body_me)
    part = bm.faces.layers.int.new("part")    # 0 body, 1 head
    feat = bm.faces.layers.int.new("feat")    # head features, see below
    for f in bm.faces:
        f[part] = 0

    # Lumpy, uneven skin so it doesn't read as a mannequin.
    rnd = random.Random(L["seed"])
    off = Vector((rnd.uniform(0, 100), rnd.uniform(0, 100), rnd.uniform(0, 100)))
    for v in bm.verts:
        n = noise.noise(v.co * 9.0 + off)
        v.co += v.normal * n * 0.006

    # Head: an ellipsoid with a jaw pushed forward and a brow.
    rx, ry, rz = hr * 0.88, hr * 1.0, hr * 1.12
    hc = j["headc"]
    res = bmesh.ops.create_uvsphere(bm, u_segments=24, v_segments=16, radius=1.0)
    hverts = res["verts"]
    hfaces = {f for v in hverts for f in v.link_faces}
    for f in hfaces:
        c = f.calc_center_median()  # unit sphere coords: +Y is the face
        f[part] = 1
        code = 0
        for sx in (-1, 1):
            if (c - Vector((0.36 * sx, 0.86, 0.16))).length < 0.24:
                code = 1  # eye socket
        if c.y > 0.55 and (c.x / 0.24) ** 2 + ((c.z + 0.5) / 0.17) ** 2 < 1.0:
            code = 2  # mouth
        if c.z > 0.62 or (c.y < -0.2 and c.z > -0.3) or (abs(c.x) > 0.7 and c.z > 0.15):
            code = 3 if code == 0 else code  # hair
        f[feat] = code
    for v in hverts:
        p = v.co.copy()
        if p.z < 0:  # jaw: forward and a little narrower
            p.y += -p.z * 0.18
            p.x *= 1 - (-p.z) * 0.12
        if p.y > 0.5 and 0.15 < p.z < 0.5:  # brow ridge
            p.y += 0.06
        if p.y > 0.4 and -0.2 < p.z < 0.1 and abs(p.x) < 0.25:  # nose
            p.y += 0.12 * (1 - abs(p.x) / 0.25)
        v.co = hc + Vector((p.x * rx, p.y * ry, p.z * rz))

    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    ob = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(ob)
    for p in mesh.polygons:
        p.use_smooth = True
    return ob, (rx, ry, rz)


# --- Armature -------------------------------------------------------------

def build_armature(name, j, bones):
    arm = bpy.data.armatures.new(name + "_rig")
    rig = bpy.data.objects.new(name + "_rig", arm)
    bpy.context.scene.collection.objects.link(rig)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode="EDIT")
    for bname, (h, t, parent) in bones.items():
        eb = arm.edit_bones.new(bname)
        eb.head = j[h]
        eb.tail = j[t]
        if "Foot" in bname or "Toes" in bname:
            eb.align_roll(Vector((0, 0, 1)))
        else:
            eb.align_roll(Vector((0, 1, 0)))
    for bname, (h, t, parent) in bones.items():
        if parent:
            eb = arm.edit_bones[bname]
            eb.parent = arm.edit_bones[parent]
            eb.use_connect = (eb.head - eb.parent.tail).length < 1e-4
    bpy.ops.object.mode_set(mode="OBJECT")
    # Toes are there for animation; the foot bone does the skinning.
    for b in ("LeftToes", "RightToes"):
        arm.bones[b].use_deform = False
    arm.display_type = "STICK"
    return rig


def bone_segments(rig):
    segs = []
    for b in rig.data.bones:
        segs.append((b.name, b.head_local.copy(), b.tail_local.copy()))
    return segs


def nearest_bone(p, segs, skip=()):
    best, bt, bd = None, 0.0, 1e9
    for name, a, b in segs:
        if name in skip:
            continue
        ab = b - a
        t = max(0.0, min(1.0, (p - a).dot(ab) / ab.length_squared))
        d = (a + ab * t - p).length
        if d < bd:
            best, bt, bd = name, t, d
    return best, bt


# --- Materials ------------------------------------------------------------

def material(name, color, emit=0.0, rough=0.85):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Base Color"].default_value = color
    bsdf.inputs["Roughness"].default_value = rough
    if emit > 0:
        bsdf.inputs["Emission Color"].default_value = color
        bsdf.inputs["Emission Strength"].default_value = emit
    m.diffuse_color = color
    return m


# --- One zombie -----------------------------------------------------------

def build_zombie(key, overrides, x_offset):
    L = dict(BASE)
    L.update(overrides)
    rnd = random.Random(L["seed"])
    j, bones, hr = skeleton(L)
    body, (rx, ry, rz) = build_body(key, L, j, hr)
    rig = build_armature(key, j, bones)
    segs = bone_segments(rig)

    # Automatic (bone heat) weights on the bare body.
    bpy.ops.object.select_all(action="DESELECT")
    body.select_set(True)
    rig.select_set(True)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.parent_set(type="ARMATURE_AUTO")

    mats = {
        "skin": material(key + "_skin", L["skin"]),
        "shirt": material(key + "_shirt", L["shirt"]),
        "pants": material(key + "_pants", L["pants"]),
        "shoe": material(key + "_shoe", L["shoe"], rough=0.6),
        "accent": material(key + "_accent", L["accent"], rough=0.5),
        "hair": material(key + "_hair", L["hair"], rough=0.95),
        "eye": material(key + "_eye", L["eye"], emit=2.5),
        "socket": material("zombie_socket", DARK),
        "mouth": material("zombie_mouth", MOUTH),
        "blood": material("zombie_blood", BLOOD, rough=0.35),
        "belt": material("zombie_belt", BELT, rough=0.5),
        "stripe": material("zombie_stripe", STRIPE, rough=0.4),
    }
    order = list(mats)
    for k in order:
        body.data.materials.append(mats[k])
    mi = {k: i for i, k in enumerate(order)}

    me = body.data
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.faces.ensure_lookup_table()
    part = bm.faces.layers.int["part"]
    feat = bm.faces.layers.int["feat"]
    deform = bm.verts.layers.deform.verify()
    gi = {vg.name: vg.index for vg in body.vertex_groups}

    hs = L["height"]
    waist = 0.98 * hs
    shoulder_z = j["shoulderL"].z
    hc = j["headc"]
    region = {}

    # Base colours by where each face sits on the skeleton.
    for f in bm.faces:
        c = f.calc_center_median()
        if f[part] == 1:
            region[f] = ("Head", 0.5)
            f.material_index = {0: mi["skin"], 1: mi["socket"], 2: mi["mouth"], 3: mi["skin"]}[f[feat]]
            if f[feat] == 3 and L["hat"] == "hair":
                f.material_index = mi["hair"]
            continue
        b, t = nearest_bone(c, segs, skip=("Head",))
        region[f] = (b, t)
        m = "skin"
        if b in ("Hips", "Spine", "Chest", "UpperChest") or "Shoulder" in b:
            m = "shirt" if c.z >= waist else ("pants" if not L["bare_legs"] else "skin")
            if L["gown"]:
                m = "shirt"
            if L["shorts"] and c.z < waist:
                m = "pants"
            if L["sleeves"] == "none" and "Shoulder" in b and t > 0.6:
                m = "skin"
        elif b == "Neck":
            m = "skin"
        elif "UpperArm" in b:
            m = {"none": "skin", "short": "shirt" if t < 0.55 else "skin", "long": "shirt"}[L["sleeves"]]
        elif "LowerArm" in b:
            m = "shirt" if L["sleeves"] == "long" and t < 0.9 else "skin"
        elif "Hand" in b:
            m = "skin"
        elif "UpperLeg" in b:
            if L["bare_legs"]:
                m = "pants" if (L["shorts"] and t < 0.5) else "skin"
            else:
                m = "pants"
        elif "LowerLeg" in b:
            m = "skin" if L["bare_legs"] else "pants"
            if L["shoes"] and t > 0.88:
                m = "shoe"
        elif "Foot" in b or "Toes" in b:
            m = "shoe" if L["shoes"] else "skin"
        if L["belt"] and m in ("shirt", "pants") and abs(c.z - waist) < 0.022 and b in ("Hips", "Spine"):
            m = "belt"
        f.material_index = mi[m]

    # Wounds: blotches of blood on the shirt and skin, and drool down the chin.
    torso_faces = [f for f in bm.faces if f[part] == 0 and region[f][0] in ("Spine", "Chest", "UpperChest", "Hips")
                   and f.calc_center_median().z > waist]
    limb_faces = [f for f in bm.faces if f[part] == 0 and ("Arm" in region[f][0] or "Leg" in region[f][0])]
    body_faces = [f for f in bm.faces if f[part] == 0]
    for i in range(L["wounds"]):
        pool = torso_faces if i % 3 != 2 else limb_faces
        centre = rnd.choice(pool).calc_center_median()
        size = rnd.uniform(0.045, 0.085)
        drip = rnd.uniform(1.0, 2.2)  # blood runs down: stretch the blob below its centre
        n_off = Vector((rnd.uniform(0, 50), rnd.uniform(0, 50), rnd.uniform(0, 50)))
        for f in body_faces:
            d = f.calc_center_median() - centre
            if d.z < 0:
                d.z /= drip
            ragged = 1.0 + 0.45 * noise.noise(f.calc_center_median() * 28.0 + n_off)
            if d.length < size * ragged:
                f.material_index = mi["blood"]
    for f in bm.faces:
        if f[part] == 1 and f[feat] == 0:
            c = (f.calc_center_median() - hc)
            if c.y > ry * 0.6 and c.z < -rz * 0.55 and abs(c.x) < rx * 0.35 and rnd.random() < 0.8:
                f.material_index = mi["blood"]

    # Helpers for extra geometry, all skinned by hand.
    def weight(verts, groups):
        for v in verts:
            dv = v[deform]
            for k in list(dv.keys()):
                del dv[k]
            for g, w in groups.items():
                dv[gi[g]] = w

    def shell(faces, fn, mat):
        """Copy faces (keeping their weights) and move the copy with fn(co, normal)."""
        geom = bmesh.ops.duplicate(bm, geom=list(faces))
        new_faces = [g for g in geom["geom"] if isinstance(g, bmesh.types.BMFace)]
        new_verts = [g for g in geom["geom"] if isinstance(g, bmesh.types.BMVert)]
        bm.normal_update()
        moves = {v: fn(v.co.copy(), v.normal.copy()) for v in new_verts}
        for v, p in moves.items():
            v.co = p
        for f in new_faces:
            f.material_index = mi[mat] if isinstance(mat, str) else mat(f)
            f[part] = 2
        return new_faces, new_verts

    head_faces = [f for f in bm.faces if f[part] == 1]

    def head_dir(co):
        d = co - hc
        return Vector((d.x / rx, d.y / ry, d.z / rz))

    if L["hat"] == "hair":
        hair = [f for f in head_faces if f[feat] == 3]
        shell(hair, lambda co, n: hc + (co - hc) * 1.07 + Vector((0, -0.004, 0.004)), "hair")
    elif L["hat"] in ("hard_hat", "cap"):
        lift = 0.25 if L["hat"] == "hard_hat" else 0.35
        scale = 1.16 if L["hat"] == "hard_hat" else 1.08
        top = [f for f in head_faces if head_dir(f.calc_center_median()).z > lift]
        shell(top, lambda co, n: hc + (co - hc) * scale, "accent")
        rim_z = hc.z + rz * lift
        if L["hat"] == "hard_hat":
            r = bmesh.ops.create_cone(bm, cap_ends=True, segments=24, radius1=rx * 1.45,
                                      radius2=rx * 1.4, depth=0.014)
            for v in r["verts"]:
                v.co = Vector((v.co.x, v.co.y * (ry / rx) * 1.08 + 0.006, v.co.z)) + Vector((hc.x, hc.y, rim_z + 0.004))
        else:
            r = bmesh.ops.create_cube(bm, size=1.0)
            for v in r["verts"]:
                v.co = Vector((v.co.x * rx * 1.5, v.co.y * ry * 0.75, v.co.z * 0.012))
                v.co += Vector((hc.x, hc.y + ry * 1.12, rim_z + 0.01))
        for f in {f for v in r["verts"] for f in v.link_faces}:
            f.material_index = mi["accent"]
            f[part] = 2
        weight(r["verts"], {"Head": 1.0})

    # Eyes: glowing balls sunk into the sockets.
    for sx in (-1, 1):
        d = Vector((0.36 * sx, 0.86, 0.16)).normalized()
        pos = hc + Vector((d.x * rx, d.y * ry * 1.02, d.z * rz)) * 0.93
        r = bmesh.ops.create_uvsphere(bm, u_segments=10, v_segments=6, radius=hr * 0.15)
        for v in r["verts"]:
            v.co += pos
        for f in {f for v in r["verts"] for f in v.link_faces}:
            f.material_index = mi["eye"]
            f[part] = 2
        weight(r["verts"], {"Head": 1.0})

    bm.normal_update()
    bvh = BVHTree.FromBMesh(bm)

    def front_surface(z, x=0.0):
        hit = bvh.ray_cast(Vector((x, 1.0, z)), Vector((0, -1, 0)))
        return hit[0] if hit[0] is not None else Vector((x, 0.15, z))

    if L["vest"]:
        vest_faces = [f for f in bm.faces if f[part] == 0 and region[f][0] in ("Spine", "Chest", "UpperChest", "Hips")
                      and waist - 0.02 < f.calc_center_median().z < shoulder_z - 0.02]
        stripes = (waist + 0.11 * hs, waist + 0.25 * hs)

        def vest_mat(f):
            z = f.calc_center_median().z
            return mi["stripe"] if any(abs(z - s) < 0.018 for s in stripes) else mi["accent"]
        shell(vest_faces, lambda co, n: co + n * 0.014, vest_mat)

    if L["tie"]:
        top = front_surface(j["upperchest"].z - 0.02)
        bottom = front_surface(waist + 0.06)
        r = bmesh.ops.create_cube(bm, size=1.0)
        for v in r["verts"]:
            t = v.co.z + 0.5  # 0 bottom .. 1 top
            p = bottom.lerp(top, t)
            width = 0.045 - 0.02 * t
            v.co = p + Vector((v.co.x * width * 2, 0.004 + v.co.y * 0.008, 0))
        for f in {f for v in r["verts"] for f in v.link_faces}:
            f.material_index = mi["accent"]
            f[part] = 2
        for v in r["verts"]:
            weight([v], {"Chest": 1.0} if v.co.z > j["chest"].z else {"Spine": 1.0})

    if L["gown"]:
        # A skirt from the waist to the knees, swaying with the thighs.
        top_z = waist + 0.02
        bot_z = j["kneeL"].z + 0.04
        rtop = 0.16 * L["girth"]
        rbot = abs(j["hipL"].x) + 0.085 * L["limb"] + 0.06
        rings = 5
        segs_n = 24
        ring_verts = []
        for ri in range(rings):
            t = ri / (rings - 1)
            z = top_z + (bot_z - top_z) * t
            rad = rtop + (rbot - rtop) * t
            ring = []
            for si in range(segs_n):
                a = 2 * math.pi * si / segs_n
                v = bm.verts.new(Vector((math.sin(a) * rad, math.cos(a) * rad * 0.8, z)))
                if t == 0:
                    groups = {"Hips": 1.0}
                else:
                    side = "Left" if math.sin(a) < 0 else "Right"
                    w = min(1.0, t) * (0.5 + 0.5 * min(1.0, abs(math.sin(a)) * 1.5))
                    groups = {"Hips": 1 - w, side + "UpperLeg": w}
                weight([v], groups)
                ring.append(v)
            ring_verts.append(ring)
        for ri in range(rings - 1):
            for si in range(segs_n):
                a, b = ring_verts[ri][si], ring_verts[ri][(si + 1) % segs_n]
                c, d = ring_verts[ri + 1][(si + 1) % segs_n], ring_verts[ri + 1][si]
                f = bm.faces.new((a, d, c, b))
                f.material_index = mi["shirt"]
                f.smooth = True
                f[part] = 2

    bm.normal_update()
    bm.to_mesh(me)
    bm.free()
    me.attributes.remove(me.attributes["part"])
    me.attributes.remove(me.attributes["feat"])
    for p in me.polygons:
        p.use_smooth = True

    add_animations(rig, key)
    rig.location.x = x_offset
    return rig, body


# --- Animations -----------------------------------------------------------

class Poser:
    """Rotates bones about world axes, accounting for what their parents did."""

    def __init__(self, rig):
        self.rig = rig
        self.total = {}

    def reset(self):
        self.total = {}
        for pb in self.rig.pose.bones:
            pb.rotation_mode = "QUATERNION"
            pb.rotation_quaternion = Quaternion()
            pb.location = Vector()

    def _parent_total(self, name):
        parent = self.rig.data.bones[name].parent
        return self.total.get(parent.name, Quaternion()) if parent else Quaternion()

    def aim(self, name, world_dir):
        """Point bone `name` along world_dir, wherever its parent has turned it."""
        b = self.rig.data.bones[name]
        current = self._parent_total(name) @ (b.tail_local - b.head_local).normalized()
        self.rotate(name, current.rotation_difference(world_dir.normalized()))

    def rotate(self, name, world_q):
        """Turn bone `name` by world_q (in world axes) on top of its parent's pose."""
        parent_q = self._parent_total(name)
        local_world = parent_q.inverted() @ world_q @ parent_q
        rest = self.rig.data.bones[name].matrix_local.to_quaternion()
        pb = self.rig.pose.bones[name]
        pb.rotation_quaternion = rest.inverted() @ local_world @ rest
        self.total[name] = world_q @ parent_q

    def hold(self, name):
        """Bone keeps its parent's pose (used so self.total is filled in)."""
        self.total[name] = self._parent_total(name)

    def move(self, name, world_v):
        rest = self.rig.data.bones[name].matrix_local.to_quaternion()
        self.rig.pose.bones[name].location = rest.inverted() @ world_v

    def key(self, frame):
        for pb in self.rig.pose.bones:
            pb.keyframe_insert("rotation_quaternion", frame=frame)
        self.rig.pose.bones["Hips"].keyframe_insert("location", frame=frame)


def rx(deg):
    return Quaternion(Vector((1, 0, 0)), math.radians(deg))


def ry_(deg):
    return Quaternion(Vector((0, 1, 0)), math.radians(deg))


def rz(deg):
    return Quaternion(Vector((0, 0, 1)), math.radians(deg))


def zombie_pose(P, rig, lean=12.0, arm_raise=0.0, arm_sway=0.0, head_tilt=0.0, head_side=0.0,
                twist=0.0, legs=(0.0, 0.0), knees=(5.0, 5.0), bob=0.0, reach=0.0):
    P.reset()
    P.rotate("Hips", rz(twist * 0.5))
    P.move("Hips", Vector((0, 0, bob)))
    P.rotate("Spine", rx(-lean * 0.5))
    P.rotate("Chest", rx(-lean * 0.5) @ rz(-twist))
    P.hold("UpperChest")
    P.rotate("Neck", rx(-head_tilt * 0.4))
    P.rotate("Head", rx(-head_tilt * 0.6) @ ry_(head_side))
    for s, sign in (("Left", -1), ("Right", 1)):
        P.hold(s + "Shoulder")
        sway = arm_sway * (1 if s == "Left" else -1)
        upper = Vector((sign * 0.12, 1.0, math.tan(math.radians(arm_raise + sway)) - 0.05)).normalized()
        P.aim(s + "UpperArm", upper)
        # Aim the forearm and hand too rather than bending them from rest, so
        # rigs whose rest pose already has bent elbows (MPFB) end up the same.
        lower = rx(8 + reach) @ upper  # wrists a touch above the elbows
        P.aim(s + "LowerArm", lower)
        P.aim(s + "Hand", rx(-25) @ lower)
    for (s, leg, knee) in (("Left", legs[0], knees[0]), ("Right", legs[1], knees[1])):
        P.rotate(s + "UpperLeg", rx(leg))
        P.rotate(s + "LowerLeg", rx(-knee))
        P.rotate(s + "Foot", rx(knee - leg))
        P.hold(s + "Toes")


def add_animations(rig, key):
    rig.animation_data_create()
    P = Poser(rig)
    fps = 24
    bpy.context.scene.render.fps = fps

    def action(name, frames, pose_at):
        # Each zombie keeps its own copy, put on an NLA track named after the
        # animation: the exporter writes one glTF animation per track, so every
        # .glb gets exactly idle / walk / attack.
        act = bpy.data.actions.new(key + "_" + name)
        act.use_fake_user = True
        rig.animation_data.action = act
        for f in frames:
            pose_at(P, f)
            P.key(f)
        rig.animation_data.action = None
        track = rig.animation_data.nla_tracks.new()
        track.name = name
        track.strips.new(name, int(frames[0]), act)
        track.mute = True
        ANIMS.setdefault(key, {})[name] = act
        return act

    def idle(P, f):
        p = 2 * math.pi * f / 48
        zombie_pose(P, rig, lean=14 + 2 * math.sin(p), arm_raise=-8 + 4 * math.sin(p + 0.5),
                    arm_sway=3 * math.sin(p * 2), head_tilt=12 + 5 * math.sin(p), head_side=8 * math.sin(p * 0.5 + 1),
                    twist=4 * math.sin(p), bob=-0.01 + 0.006 * math.sin(p))

    def walk(P, f):
        p = 2 * math.pi * f / 32
        s = math.sin(p)
        zombie_pose(P, rig, lean=16, arm_raise=-4 + 3 * math.sin(2 * p), arm_sway=5 * s,
                    head_tilt=14 + 4 * math.sin(2 * p), head_side=10 * s, twist=7 * s,
                    legs=(24 * s, -24 * s),
                    knees=(8 + 30 * max(0.0, math.cos(p)), 8 + 30 * max(0.0, -math.cos(p))),
                    bob=-0.02 + 0.02 * abs(math.cos(p)))

    def smooth(x):
        x = max(0.0, min(1.0, x))
        return x * x * (3 - 2 * x)

    def attack(P, f):
        # Wind up (arms high), swing down onto the target, recover to the idle pose.
        t = f / 24
        if t < 0.35:
            raise_ = -6 + 46 * smooth(t / 0.35)
        elif t < 0.6:
            raise_ = 40 - 65 * smooth((t - 0.35) / 0.25)
        else:
            raise_ = -25 + 19 * smooth((t - 0.6) / 0.4)
        windup = math.sin(min(1.0, t / 0.6) * math.pi)
        strike = math.sin(max(0.0, min(1.0, (t - 0.35) / 0.65)) * math.pi)
        zombie_pose(P, rig, lean=14 - 6 * windup + 22 * strike, arm_raise=raise_,
                    head_tilt=12 + 16 * strike, reach=-8 * strike, bob=-0.01 - 0.03 * strike,
                    legs=(10 * strike, -6 * strike), knees=(5 + 15 * strike, 5))

    action("idle", range(0, 49, 4), idle)
    action("walk", range(0, 33, 2), walk)
    action("attack", range(0, 25, 2), attack)
    P.reset()


ANIMS = {}  # zombie key -> {"idle": Action, "walk": ..., "attack": ...}


# --- Export and preview ---------------------------------------------------

def export_glb(rig, body, key):
    os.makedirs(GLB_DIR, exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    old = rig.location.copy()
    rig.location = Vector()
    rig.select_set(True)
    body.select_set(True)
    bpy.context.view_layer.objects.active = rig
    path = os.path.join(GLB_DIR, key + ".glb")
    kw = dict(filepath=path, use_selection=True, export_format="GLB", export_yup=True,
              export_apply=False, export_animations=True, export_skins=True,
              export_animation_mode="NLA_TRACKS", export_force_sampling=True)
    bpy.ops.export_scene.gltf(**kw)
    rig.location = old
    print("exported", path, os.path.getsize(path), "bytes")


def setup_preview(count):
    sc = bpy.context.scene
    for eng in ("BLENDER_EEVEE", "BLENDER_EEVEE_NEXT", "BLENDER_WORKBENCH"):
        try:
            sc.render.engine = eng
            break
        except TypeError:
            continue
    sc.render.resolution_x = 1800
    sc.render.resolution_y = 800
    world = bpy.data.worlds.new("w")
    world.use_nodes = True
    bg = next(n for n in world.node_tree.nodes if n.type == "BACKGROUND")
    bg.inputs[0].default_value = (0.32, 0.35, 0.4, 1)
    bg.inputs[1].default_value = 0.8
    sc.world = world
    bpy.ops.mesh.primitive_plane_add(size=40)
    bpy.context.object.data.materials.append(material("ground", C(0.35, 0.33, 0.3)))
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy = 3.5
    sun.rotation_euler = (math.radians(50), 0, math.radians(200))
    sc.collection.objects.link(sun)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    width = (count - 1) * 1.1
    cam.data.lens = 35
    return cam, width


def render(path, cam, loc, target):
    cam.location = loc
    d = Vector(target) - Vector(loc)
    cam.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
    bpy.context.scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    print("rendered", path)


def main():
    global PREVIEW_DIR
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if "--preview" in argv:
        PREVIEW_DIR = argv[argv.index("--preview") + 1]
    only = [a for a in argv if a in LOOKS]

    bpy.ops.wm.read_factory_settings(use_empty=True)
    keys = only or list(LOOKS)
    built = []
    for i, key in enumerate(keys):
        x = (i - (len(keys) - 1) / 2) * 1.1
        rig, body = build_zombie(key, LOOKS[key], 0.0)
        export_glb(rig, body, key)
        rig.location.x = x
        built.append((key, rig, body))
        tris = sum(len(p.vertices) - 2 for p in body.data.polygons)
        print(key, "triangles:", tris, "bones:", len(rig.data.bones))

    if PREVIEW_DIR:
        cam, width = setup_preview(len(built))
        dist = max(4.8, width + 1.4)
        front = (dist * 0.22, dist, 1.25)
        aim = (0, 0, 0.9)
        render(os.path.join(PREVIEW_DIR, "rest.png"), cam, front, aim)
        first = built[0][1]
        hz = first.data.bones["Head"].head_local.z + 0.09
        fx = first.location.x
        render(os.path.join(PREVIEW_DIR, "face.png"), cam, (fx + 0.25, 0.95, hz + 0.02), (fx, 0, hz))
        for anim, frames in (("walk", (6, 22)), ("attack", (10,))):
            for key, rig, body in built:
                rig.animation_data.action = ANIMS[key][anim]
            for f in frames:
                bpy.context.scene.frame_set(f)
                render(os.path.join(PREVIEW_DIR, "%s_%d.png" % (anim, f)), cam, front, aim)
                render(os.path.join(PREVIEW_DIR, "%s_%d_side.png" % (anim, f)), cam,
                       (dist * 1.05, dist * 0.25, 1.2), aim)
        for key, rig, body in built:
            rig.animation_data.action = None
        for p in [b for _, r, _ in built for b in r.pose.bones]:
            p.rotation_quaternion = Quaternion()
            p.location = Vector()

    blend = os.path.join(HERE, "zombies.blend")
    bpy.ops.wm.save_as_mainfile(filepath=blend)
    print("saved", blend)


if __name__ == "__main__":
    main()
