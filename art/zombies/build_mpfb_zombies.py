"""Builds the six realistic zombies from MakeHuman bodies (the MPFB add-on).

Needs the MPFB add-on and the MakeHuman system assets pack in Blender
(install both with art/zombies/install_mpfb.ps1). Run from the project folder:

    blender --background --factory-startup --python art/zombies/build_mpfb_zombies.py
    blender ... --python art/zombies/build_mpfb_zombies.py -- cop jogger --preview <folder>

For each look it:
  1. makes a human with MPFB: body shape, skin, eyes, brows, hair, clothes and
     MPFB's game-engine skeleton with its skin weights;
  2. turns it to face +Y (Godot's -Z, the way zombies face in game) and renames
     the bones to Godot's humanoid names (Hips, Spine, LeftUpperArm, ...);
  3. adds the bits the asset pack doesn't have (hard hat, cop cap, hospital gown);
  4. bakes zombie skin and filthy, bloodied clothes into new textures: pallor,
     bruising, veins, dirt, and wounds that bleed through skin and cloth alike;
  5. thins the meshes to a game budget, adds idle/walk/attack from
     build_zombies.py, and exports assets/models/zombies/<name>.glb.

Everything MPFB makes is CC0, so the models can ship with the game.
"""

import math
import os
import random
import sys

import addon_utils
import bmesh
import bpy
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(os.path.abspath(__file__))
PROJECT = os.path.dirname(os.path.dirname(HERE))
GLB_DIR = os.path.join(PROJECT, "assets", "models", "zombies")
TEX_DIR = os.path.join(HERE, "mpfb_textures")
sys.path.insert(0, HERE)
import build_zombies as bz  # noqa: E402  (animations and the Poser)

addon_utils.enable("bl_ext.user_default.mpfb", default_set=True)
from bl_ext.user_default.mpfb.services.humanservice import HumanService  # noqa: E402

# --- The six looks --------------------------------------------------------
# phenotype values are MakeHuman's 0..1 sliders (gender 0 = female, 1 = male).
# wounds: (bone, direction from the bone to the skin, radius m, drip) - the
# wound sits where a ray from that side hits the body. drip stretches the
# blood downwards.

LOOKS = {
    "office_worker": dict(
        phenotype=dict(gender=1.0, age=0.45, muscle=0.45, weight=0.5, height=0.6, race="caucasian"),
        skin="young_caucasian_male", hair="short02", hair_color=(0.16, 0.11, 0.07), brows="eyebrow001",
        clothes=["male_elegantsuit01", "shoes02"], extras=[],
        wounds=[("Neck", (0.9, 0.3, 0.0), 0.045, 3.0), ("Chest", (-0.35, 1.0, 0.0), 0.06, 2.2),
                ("LeftLowerArm", (0.0, 0.3, 1.0), 0.035, 1.5)],
        grime=0.45),
    "construction_worker": dict(
        phenotype=dict(gender=1.0, age=0.62, muscle=0.85, weight=0.7, height=0.7, race="african"),
        skin="middleage_african_male", hair="short04", hair_color=(0.05, 0.045, 0.04), brows="eyebrow006",
        clothes=["male_worksuit01", "shoes03"], extras=["hard_hat"],
        wounds=[("RightLowerArm", (0.0, 0.4, 1.0), 0.045, 1.6), ("Spine", (0.4, 1.0, 0.0), 0.07, 2.0)],
        grime=0.7),
    "hospital_patient": dict(
        phenotype=dict(gender=0.0, age=0.95, muscle=0.25, weight=0.3, height=0.4, race="caucasian"),
        skin="old_caucasian_female", hair="bob02", hair_color=(0.42, 0.41, 0.4), brows="eyebrow009",
        clothes=[], extras=["gown"],
        wounds=[("Neck", (-0.9, 0.3, 0.0), 0.05, 3.2), ("LeftUpperArm", (0.0, 1.0, 0.0), 0.035, 2.0)],
        grime=0.35),
    "bloated": dict(
        phenotype=dict(gender=1.0, age=0.7, muscle=0.15, weight=1.0, height=0.45, race="caucasian"),
        skin="middleage_caucasian_male", hair=None, brows="eyebrow010",
        targets={"stomach-pregnant-incr": 1.0, "measure-waist-circ-incr": 1.0, "measure-hips-circ-incr": 0.4,
                 "torso-scale-depth-incr": 0.5, "neck-scale-horiz-incr": 0.6},
        pallor=(0.7, 0.82, 0.55),
        clothes=["male_casualsuit06", "shoes05"], extras=[],
        wounds=[("Spine", (0.0, 1.0, -0.2), 0.09, 2.4), ("Chest", (0.6, 1.0, 0.3), 0.05, 1.6),
                ("RightLowerLeg", (0.0, 1.0, 0.0), 0.05, 1.5)],
        grime=0.75),
    "jogger": dict(
        phenotype=dict(gender=0.0, age=0.35, muscle=0.65, weight=0.35, height=0.6, race="asian"),
        skin="young_asian_female", hair="ponytail01", hair_color=(0.04, 0.035, 0.035), brows="eyebrow003",
        clothes=["female_sportsuit01", "shoes06"], extras=[],
        wounds=[("RightUpperLeg", (0.0, 1.0, 0.0), 0.05, 2.0), ("Neck", (0.9, 0.2, 0.0), 0.04, 2.8),
                ("Spine", (-0.5, 1.0, 0.0), 0.05, 1.8)],
        grime=0.4),
    "cop": dict(
        phenotype=dict(gender=1.0, age=0.55, muscle=0.6, weight=0.55, height=0.62, race="african"),
        skin="young_african_male", hair="short03", hair_color=(0.05, 0.045, 0.04), brows="eyebrow002",
        clothes=["male_casualsuit01", "shoes04"], extras=["cop_cap"],
        cloth_tint={"male_casualsuit01": (0.42, 0.48, 0.78)},
        wounds=[("Chest", (0.3, 1.0, 0.2), 0.05, 2.2), ("RightLowerArm", (0.0, 0.4, 1.0), 0.035, 1.5)],
        grime=0.5),
}

# Fraction of faces kept, per kind of mesh (keeps each zombie near 20k triangles).
DECIMATE = {"body": 0.55, "clothes": 0.45, "shoes": 0.35, "gown": 0.6}
MAX_TEX = 1024
TEX_SIZE = {"body": 1024, "clothes": 1024, "shoes": 512, "eyes": 256, "gown": 512}

BONE_NAMES = {
    "pelvis": "Hips", "spine_01": "Spine", "spine_02": "Chest", "spine_03": "UpperChest",
    "neck_01": "Neck", "head": "Head",
}
for _s, _side in (("l", "Left"), ("r", "Right")):
    BONE_NAMES.update({
        "clavicle_" + _s: _side + "Shoulder", "upperarm_" + _s: _side + "UpperArm",
        "lowerarm_" + _s: _side + "LowerArm", "hand_" + _s: _side + "Hand",
        "thigh_" + _s: _side + "UpperLeg", "calf_" + _s: _side + "LowerLeg",
        "foot_" + _s: _side + "Foot", "ball_" + _s: _side + "Toes",
        "thumb_01_" + _s: _side + "ThumbMetacarpal", "thumb_02_" + _s: _side + "ThumbProximal",
        "thumb_03_" + _s: _side + "ThumbDistal",
    })
    for _f, _name in (("index", "Index"), ("middle", "Middle"), ("ring", "Ring"), ("pinky", "Little")):
        BONE_NAMES.update({
            "%s_01_%s" % (_f, _s): _side + _name + "Proximal",
            "%s_02_%s" % (_f, _s): _side + _name + "Intermediate",
            "%s_03_%s" % (_f, _s): _side + _name + "Distal",
        })


# --- Making the human -----------------------------------------------------

def make_human(key, L):
    info = HumanService._create_default_human_info_dict()
    ph = info["phenotype"]
    for k in ("gender", "age", "muscle", "weight", "height"):
        ph[k] = L["phenotype"][k]
    for race in ph["race"]:
        ph["race"][race] = 1.0 if race == L["phenotype"]["race"] else 0.0
    info["name"] = key
    info["rig"] = "game_engine"
    info["eyes"] = "low-poly/low-poly.mhclo"
    info["eyebrows"] = "%s/%s.mhclo" % (L["brows"], L["brows"])
    info["eyelashes"] = "eyelashes01/eyelashes01.mhclo"
    if L["hair"]:
        info["hair"] = "%s/%s.mhclo" % (L["hair"], L["hair"])
    info["clothes"] = ["%s/%s.mhclo" % (c, c) for c in L["clothes"]]
    info["targets"] = [{"target": t, "value": v} for t, v in L.get("targets", {}).items()]
    info["skin_mhmat"] = "%s/%s.mhmat" % (L["skin"], L["skin"])
    info["skin_material_type"] = "GAMEENGINE"
    info["eyes_material_type"] = "GAMEENGINE"
    info["clothes_material_type"] = "GAMEENGINE"
    settings = HumanService.get_default_deserialization_settings()
    settings["subdiv_levels"] = 0
    settings["override_clothes_model"] = "GAMEENGINE"
    body = HumanService.deserialize_from_dict(info, settings)
    rig = body.parent

    # Bake the body shape into the mesh: the shape keys were only MakeHuman's sliders.
    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active = body
    body.select_set(True)
    if body.data.shape_keys:
        bpy.ops.object.shape_key_remove(all=True, apply_mix=True)

    # Face +Y like the game's zombies, then make that the rest orientation.
    bpy.ops.object.select_all(action="DESELECT")
    parts = [rig] + list(rig.children)
    for o in parts:
        o.select_set(True)
    bpy.context.view_layer.objects.active = rig
    rig.rotation_euler = (0, 0, math.pi)
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=False)

    for bone in rig.data.bones:
        if bone.name in BONE_NAMES:
            bone.name = BONE_NAMES[bone.name]  # Blender renames the vertex groups to match
    rig.name = key + "_rig"
    return rig, body


def kind_of(obj, key):
    n = obj.name.lower()
    if obj.type != "MESH":
        return None
    if n.endswith(".body") or n == key + ".body":
        return "body"
    if "shoes" in n:
        return "shoes"
    if "suit" in n:
        return "clothes"
    if "low-poly" in n:
        return "eyes"
    return "other"  # hair, brows, lashes keep MPFB's own materials


# --- Extras the asset pack doesn't have -----------------------------------

def head_box(body):
    vg = body.vertex_groups["Head"].index
    skin = body.vertex_groups["body"].index  # MPFB's hidden helper geometry is not in "body"
    pts = [v.co for v in body.data.vertices
           if any(g.group == vg and g.weight > 0.6 for g in v.groups) and any(g.group == skin for g in v.groups)]
    lo = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    hi = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    return lo, hi


def simple_material(name, color, rough=0.5, metal=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Base Color"].default_value = color
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    return m


def skinned_object(name, bm, rig, groups_for):
    """Mesh object parented to the rig with an armature modifier; groups_for(vert) -> {bone: w}."""
    me = bpy.data.meshes.new(name)
    deform = bm.verts.layers.deform.verify()
    names = sorted({g for v in bm.verts for g in groups_for(v)})
    index = {n: i for i, n in enumerate(names)}
    for v in bm.verts:
        for g, w in groups_for(v).items():
            v[deform][index[g]] = w
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    for n in names:
        ob.vertex_groups.new(name=n)
    ob.parent = rig
    mod = ob.modifiers.new("Armature", "ARMATURE")
    mod.object = rig
    for p in me.polygons:
        p.use_smooth = True
    return ob


def add_hard_hat(key, rig, body):
    lo, hi = head_box(body)
    c = (lo + hi) / 2
    rx, ry = (hi.x - lo.x) / 2 * 1.18, (hi.y - lo.y) / 2 * 1.12
    rim = hi.z - (hi.z - lo.z) * 0.36
    bm = bmesh.new()
    dome = bmesh.ops.create_uvsphere(bm, u_segments=28, v_segments=14, radius=1.0)
    for v in list(dome["verts"]):
        if v.co.z < -0.01:
            bm.verts.remove(v)
    for v in bm.verts:
        v.co = Vector((c.x + v.co.x * rx, c.y + v.co.y * ry - 0.006, rim + v.co.z * (hi.z - rim + 0.035)))
    brim = bmesh.ops.create_cone(bm, cap_ends=True, segments=28, radius1=1.0, radius2=1.0, depth=0.012)
    for v in brim["verts"]:
        v.co = Vector((c.x + v.co.x * rx * 1.22, c.y + v.co.y * ry * 1.3 + 0.012, rim + 0.004 + v.co.z))
    ob = skinned_object(key + ".hard_hat", bm, rig, lambda v: {"Head": 1.0})
    ob.data.materials.append(simple_material(key + "_hard_hat", (0.95, 0.55, 0.06, 1), rough=0.35))
    return ob


def add_cop_cap(key, rig, body):
    lo, hi = head_box(body)
    c = (lo + hi) / 2
    rx, ry = (hi.x - lo.x) / 2 * 1.08, (hi.y - lo.y) / 2 * 1.05
    band_z = hi.z - (hi.z - lo.z) * 0.2
    bm = bmesh.new()
    crown = bmesh.ops.create_cone(bm, cap_ends=True, segments=28, radius1=1.0, radius2=1.28, depth=1.0)
    for v in crown["verts"]:
        t = v.co.z + 0.5  # 0 band .. 1 top
        v.co = Vector((c.x + v.co.x * rx, c.y + v.co.y * ry - 0.012 * t, band_z + t * (hi.z - band_z + 0.012)))
    # Visor: a curved half-ring round the front of the band, sloping down.
    first_visor = len(bm.verts)
    steps = 14
    rows = []
    for out, (scale, drop) in enumerate(((0.98, 0.0), (1.32, 0.03))):
        row = []
        for i in range(steps + 1):
            a = math.pi * (0.15 + 0.7 * i / steps)  # front arc, facing +Y
            row.append(bm.verts.new((c.x + math.cos(a) * rx * scale,
                                     c.y + math.sin(a) * ry * scale, band_z + 0.003 - drop)))
        rows.append(row)
    for i in range(steps):
        bm.faces.new((rows[0][i], rows[0][i + 1], rows[1][i + 1], rows[1][i]))
    visor_count = len(bm.verts) - first_visor
    cap = skinned_object(key + ".cop_cap", bm, rig, lambda v: {"Head": 1.0})
    cap.modifiers.new("Solidify", "SOLIDIFY").thickness = 0.006
    cap.data.materials.append(simple_material(key + "_cap", (0.025, 0.03, 0.07, 1), rough=0.6))
    cap.data.materials.append(simple_material(key + "_visor", (0.02, 0.02, 0.02, 1), rough=0.15))
    for p in cap.data.polygons:
        if p.center.z < band_z + 0.006 and p.center.y > c.y + ry * 0.5:
            p.material_index = 1
    return cap


def add_gown(key, rig, body):
    """Hospital gown: a shell over the torso and upper arms, and a skirt to the knees."""
    dg = bpy.context.evaluated_depsgraph_get()
    src = body.evaluated_get(dg)
    me = bpy.data.meshes.new_from_object(src, preserve_all_data_layers=True, depsgraph=dg)
    bones = rig.data.bones
    neck_z = bones["Neck"].head_local.z - 0.03
    crotch_z = bones["LeftUpperLeg"].head_local.z - 0.06
    knee_z = bones["LeftLowerLeg"].head_local.z + 0.08
    shoulder_x = abs(bones["LeftUpperArm"].head_local.x)
    names = [g.name for g in body.vertex_groups]
    bm = bmesh.new()
    bm.from_mesh(me)
    bpy.data.meshes.remove(me)
    deform = bm.verts.layers.deform.verify()
    arm_ids = {i for i, n in enumerate(names) if "LowerArm" in n or "Hand" in n}
    keep = set()
    for f in bm.faces:
        c = f.calc_center_median()
        if not (crotch_z < c.z < neck_z) or abs(c.x) > shoulder_x + 0.09:
            continue
        if any(v[deform].get(i, 0.0) > 0.15 for v in f.verts for i in arm_ids):
            continue
        keep.add(f)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f not in keep], context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bm.normal_update()
    for v in bm.verts:
        v.co += v.normal * 0.014

    # Skirt: rings from the hips down to the knees, swaying with the thighs.
    hips = [v for v in bm.verts if v.co.z < crotch_z + 0.08]
    cx = sum(v.co.x for v in hips) / max(1, len(hips))
    cy = sum(v.co.y for v in hips) / max(1, len(hips))
    rx = max(abs(v.co.x - cx) for v in hips) + 0.01
    ry = max(abs(v.co.y - cy) for v in hips) + 0.01
    top = crotch_z + 0.16
    rx *= 0.97
    ry *= 0.97
    rings, segs = 8, 40
    ring_verts = []
    weights = {}
    for ri in range(rings):
        t = ri / (rings - 1)
        z = top + (knee_z - top) * t
        flare = 0.9 + 0.28 * t  # starts tucked inside the gown
        ring = []
        for si in range(segs):
            a = 2 * math.pi * si / segs
            fold = 1.0 + 0.035 * math.sin(a * 7 + ri * 0.6) * t  # soft folds towards the hem
            v = bm.verts.new((cx + math.sin(a) * rx * flare * fold, cy + math.cos(a) * ry * flare * fold,
                              z + (0.02 * math.sin(a * 3) * t if ri == rings - 1 else 0.0)))
            side = "LeftUpperLeg" if math.sin(a) < 0 else "RightUpperLeg"
            w = t * (0.4 + 0.6 * min(1.0, abs(math.sin(a)) * 1.6))
            weights[v] = {"Hips": 1.0 - w, side: w} if t > 0 else {"Hips": 1.0}
            ring.append(v)
        ring_verts.append(ring)
    for ri in range(rings - 1):
        for si in range(segs):
            bm.faces.new((ring_verts[ri][si], ring_verts[ri + 1][si],
                          ring_verts[ri + 1][(si + 1) % segs], ring_verts[ri][(si + 1) % segs]))
    name_of = dict(enumerate(names))

    def groups_for(v):
        if v in weights:
            return weights[v]
        return {name_of[i]: w for i, w in v[deform].items() if w > 0.001}
    # Clear the copied layer first; skinned_object writes its own indices.
    copied = {v: groups_for(v) for v in bm.verts}
    for v in bm.verts:
        v[deform].clear()
    gown = skinned_object(key + ".gown", bm, rig, lambda v: copied[v])
    gown.data.materials.append(simple_material(key + "_gown_src", (0.38, 0.6, 0.62, 1)))
    # UVs of its own, for baking.
    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active = gown
    gown.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=0.01)
    bpy.ops.object.mode_set(mode="OBJECT")
    return gown


# --- Baking zombie textures -----------------------------------------------

class Nodes:
    """Small helper for building shader graphs in code."""

    def __init__(self, mat):
        self.nt = mat.node_tree
        self.coord = self.new("ShaderNodeTexCoord").outputs["Object"]

    def new(self, kind, **props):
        n = self.nt.nodes.new(kind)
        for k, v in props.items():
            setattr(n, k, v)
        return n

    def link(self, a, b):
        self.nt.links.new(a, b)

    def noise(self, scale, detail=8.0, rough=0.6, seed_offset=(0, 0, 0)):
        off = self.new("ShaderNodeVectorMath", operation="ADD")
        self.link(self.coord, off.inputs[0])
        off.inputs[1].default_value = seed_offset
        n = self.new("ShaderNodeTexNoise")
        self.link(off.outputs[0], n.inputs["Vector"])
        n.inputs["Scale"].default_value = scale
        n.inputs["Detail"].default_value = detail
        n.inputs["Roughness"].default_value = rough
        return n.outputs["Fac"]

    def ramp(self, value, lo, hi):
        """0 below lo, 1 above hi, smooth between."""
        m = self.new("ShaderNodeMapRange", interpolation_type="SMOOTHSTEP")
        self.link(value, m.inputs["Value"])
        m.inputs["From Min"].default_value = lo
        m.inputs["From Max"].default_value = hi
        return m.outputs["Result"]

    def math(self, op, a, b=None, clamp=False):
        m = self.new("ShaderNodeMath", operation=op, use_clamp=clamp)
        for i, x in enumerate((a, b)):
            if x is None:
                continue
            if isinstance(x, (int, float)):
                m.inputs[i].default_value = x
            else:
                self.link(x, m.inputs[i])
        return m.outputs[0]

    def mix(self, a, b, fac, blend="MIX"):
        m = self.new("ShaderNodeMix", data_type="RGBA", blend_type=blend, clamp_result=True)
        for sock, x in ((m.inputs[0], fac), (m.inputs[6], a), (m.inputs[7], b)):
            if isinstance(x, (int, float)):
                sock.default_value = x
            elif isinstance(x, tuple):
                sock.default_value = x
            else:
                self.link(x, sock)
        return m.outputs[2]

    def hsv(self, color, sat, val):
        h = self.new("ShaderNodeHueSaturation")
        self.link(color, h.inputs["Color"])
        h.inputs["Saturation"].default_value = sat
        h.inputs["Value"].default_value = val
        return h.outputs["Color"]

    def wound_mask(self, wounds, scale=1.0):
        """1 inside any wound, ragged edges, blood running down below each."""
        total = None
        ragged = self.noise(22.0, detail=6, seed_offset=(3.1, 7.2, 1.3))
        for centre, radius, drip in wounds:
            d = self.new("ShaderNodeVectorMath", operation="SUBTRACT")
            self.link(self.coord, d.inputs[0])
            d.inputs[1].default_value = centre
            sep = self.new("ShaderNodeSeparateXYZ")
            self.link(d.outputs[0], sep.inputs[0])
            below = self.math("LESS_THAN", sep.outputs["Z"], 0.0)
            stretch = self.math("MULTIPLY_ADD", below, drip - 1.0)
            stretch.node.inputs[2].default_value = 1.0
            z = self.math("DIVIDE", sep.outputs["Z"], stretch)
            comb = self.new("ShaderNodeCombineXYZ")
            self.link(sep.outputs["X"], comb.inputs["X"])
            self.link(sep.outputs["Y"], comb.inputs["Y"])
            self.link(z, comb.inputs["Z"])
            length = self.new("ShaderNodeVectorMath", operation="LENGTH")
            self.link(comb.outputs[0], length.inputs[0])
            r = radius * scale
            edge = self.math("MULTIPLY_ADD", ragged, r * 0.9)
            edge.node.inputs[2].default_value = r * 0.55
            m = self.new("ShaderNodeMapRange", interpolation_type="SMOOTHSTEP")
            self.link(length.outputs["Value"], m.inputs["Value"])
            self.link(edge, m.inputs["From Max"])
            inner = self.math("MULTIPLY", edge, 0.8)
            self.link(inner, m.inputs["From Min"])
            m.inputs["To Min"].default_value = 1.0
            m.inputs["To Max"].default_value = 0.0
            # Spatter around it.
            spat_n = self.noise(70.0, detail=2, seed_offset=centre)
            spat = self.math("MULTIPLY", self.ramp(spat_n, 0.66, 0.7),
                             self.ramp(self.math("SUBTRACT", r * 2.6, length.outputs["Value"]), 0.0, r))
            one = self.math("MAXIMUM", m.outputs["Result"], spat)
            total = one if total is None else self.math("MAXIMUM", total, one)
        return total


def source_images(mat):
    """(base colour image, normal map image) used by an MPFB game-engine material."""
    base = normal = None
    bsdf = next((n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)
    if bsdf and bsdf.inputs["Base Color"].is_linked:
        n = bsdf.inputs["Base Color"].links[0].from_node
        if n.type == "TEX_IMAGE":
            base = n.image
    for n in mat.node_tree.nodes:
        if n.type == "NORMAL_MAP" and n.inputs["Color"].is_linked:
            src = n.inputs["Color"].links[0].from_node
            if src.type == "TEX_IMAGE":
                normal = src.image
    return base, normal


def bake_zombie_texture(obj, kind, key, L, wounds, eye_centres, mouth):
    """Bakes the zombified colour of obj into a new texture and gives obj a
    plain export-friendly material that uses it."""
    old = obj.data.materials[0] if obj.data.materials else None
    base_img, normal_img = source_images(old) if old else (None, None)
    size = TEX_SIZE[kind]
    target = bpy.data.images.new("%s_%s" % (key, obj.name.split(".")[-1]), size, size)

    tmp = bpy.data.materials.new("bake_tmp")
    tmp.use_nodes = True
    nt = tmp.node_tree
    nt.nodes.clear()
    N = Nodes(tmp)
    if base_img:
        tex = N.new("ShaderNodeTexImage", image=base_img)
        color = tex.outputs["Color"]
    else:
        bsdf = next(n for n in old.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
        rgb = N.new("ShaderNodeRGB")
        rgb.outputs[0].default_value = tuple(bsdf.inputs["Base Color"].default_value)
        color = rgb.outputs[0]
    grime = L["grime"]
    if kind == "eyes":
        color = N.mix(color, (0.78, 0.77, 0.7, 1), 0.72)                          # milky, dead eyes
        wound_list = []
        blood_scale = 1.0
    elif kind == "body":
        color = N.hsv(color, 0.38, 0.92)
        color = N.mix(color, L.get("pallor", (0.74, 0.86, 0.66)) + (1,), 0.75, "MULTIPLY")  # grey-green pallor
        mott = N.ramp(N.noise(6.0, detail=10), 0.45, 0.72)
        color = N.mix(color, (0.3, 0.2, 0.25, 1), N.math("MULTIPLY", mott, 0.5))  # bruising
        vor = N.new("ShaderNodeTexVoronoi", feature="DISTANCE_TO_EDGE")
        N.link(N.coord, vor.inputs["Vector"])
        vor.inputs["Scale"].default_value = 28.0
        veins = N.math("SUBTRACT", 1.0, N.ramp(vor.outputs["Distance"], 0.0, 0.035))
        vein_mask = N.ramp(N.noise(3.5, seed_offset=(9, 1, 4)), 0.5, 0.68)
        color = N.mix(color, (0.2, 0.2, 0.32, 1), N.math("MULTIPLY", N.math("MULTIPLY", veins, vein_mask), 0.4))
        # Dark, sunken eye sockets.
        for centre in eye_centres:
            d = N.new("ShaderNodeVectorMath", operation="DISTANCE")
            N.link(N.coord, d.inputs[0])
            d.inputs[1].default_value = centre
            ring = N.ramp(N.math("SUBTRACT", 0.034, d.outputs["Value"]), 0.0, 0.016)
            color = N.mix(color, (0.12, 0.07, 0.08, 1), N.math("MULTIPLY", ring, 0.75))
        dirt = N.ramp(N.noise(2.5, seed_offset=(2, 5, 8)), 0.55, 0.8)
        color = N.mix(color, (0.28, 0.22, 0.16, 1), N.math("MULTIPLY", dirt, 0.35 * grime))
        wound_list = wounds + [(mouth, 0.016, 3.0)]
        blood_scale = 1.0
    else:
        tint = L.get("cloth_tint", {}).get(obj.name.split(".")[-1])
        if tint:
            color = N.hsv(color, 0.4, 1.0)
            color = N.mix(color, tint + (1,), 1.0, "MULTIPLY")
        color = N.hsv(color, 0.72, 0.86)
        stains = N.ramp(N.noise(4.0, detail=10, seed_offset=(4, 4, 1)), 0.5, 0.75)
        color = N.mix(color, (0.16, 0.12, 0.08, 1), N.math("MULTIPLY", stains, 0.55 * grime))
        sep = N.new("ShaderNodeSeparateXYZ")
        N.link(N.coord, sep.inputs[0])
        low = N.math("SUBTRACT", 1.0, N.ramp(sep.outputs["Z"], 0.05, 0.7))       # mud up the legs
        mud = N.math("MULTIPLY", low, N.ramp(N.noise(9.0, seed_offset=(1, 9, 2)), 0.35, 0.6))
        color = N.mix(color, (0.22, 0.17, 0.11, 1), N.math("MULTIPLY", mud, 0.8 * grime))
        wound_list = wounds
        blood_scale = 1.45  # cloth soaks it up
    if wound_list:
        mask = N.wound_mask(wound_list, blood_scale)
        core = N.ramp(mask, 0.55, 0.9)
        color = N.mix(color, (0.055, 0.008, 0.006, 1), mask)
        color = N.mix(color, (0.1, 0.006, 0.006, 1), N.math("MULTIPLY", core, 0.7))
    emit = N.new("ShaderNodeEmission")
    N.link(color, emit.inputs["Color"])
    out = N.new("ShaderNodeOutputMaterial")
    N.link(emit.outputs[0], out.inputs["Surface"])
    target_node = N.new("ShaderNodeTexImage", image=target)
    nt.nodes.active = target_node

    slots = len(obj.data.materials)
    originals = list(obj.data.materials)
    for i in range(slots):
        obj.data.materials[i] = tmp
    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.bake(type="EMIT", margin=6, use_clear=True)

    os.makedirs(TEX_DIR, exist_ok=True)
    path = os.path.join(TEX_DIR, target.name + ".jpg")
    target.filepath_raw = path
    target.file_format = "JPEG"
    bpy.context.scene.render.image_settings.quality = 88
    try:
        target.save(quality=88)
    except TypeError:
        target.save()
    baked = bpy.data.images.load(path, check_existing=False)

    final = bpy.data.materials.new("%s_%s" % (key, kind if kind != "clothes" else obj.name.split(".")[-1]))
    final.use_nodes = True
    fn = final.node_tree
    bsdf = next(n for n in fn.nodes if n.type == "BSDF_PRINCIPLED")
    t = fn.nodes.new("ShaderNodeTexImage")
    t.image = baked
    fn.links.new(t.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.62 if kind == "body" else (0.3 if kind == "eyes" else 0.85)
    if "Specular IOR Level" in bsdf.inputs:
        bsdf.inputs["Specular IOR Level"].default_value = 0.35
    if normal_img:
        nt_img = fn.nodes.new("ShaderNodeTexImage")
        nt_img.image = normal_img
        normal_img.colorspace_settings.name = "Non-Color"
        nm = fn.nodes.new("ShaderNodeNormalMap")
        fn.links.new(nt_img.outputs["Color"], nm.inputs["Color"])
        fn.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
    for i in range(slots):
        obj.data.materials[i] = final
    bpy.data.materials.remove(tmp)
    for m in originals:
        if m and m.users == 0:
            bpy.data.materials.remove(m)


def wound_points(rig, body, L):
    """Turns each look's (bone, direction) wounds into points on the skin."""
    dg = bpy.context.evaluated_depsgraph_get()
    bvh = BVHTree.FromObject(body, dg)
    out = []
    for bone, direction, radius, drip in L["wounds"]:
        b = rig.data.bones[bone]
        mid = (b.head_local + b.tail_local) / 2
        d = Vector(direction).normalized()
        hit = bvh.ray_cast(mid + d * 0.6, -d)
        out.append(((hit[0] if hit[0] else mid + d * 0.08), radius, drip))
    return out


def eye_and_mouth(rig, objs):
    eyes = next(o for o in objs if "low-poly" in o.name)
    left = [v.co for v in eyes.data.vertices if v.co.x < 0]
    right = [v.co for v in eyes.data.vertices if v.co.x > 0]
    centres = [sum(left, Vector()) / len(left), sum(right, Vector()) / len(right)]
    mid = (centres[0] + centres[1]) / 2
    mouth = mid + Vector((0, 0.012, -0.058))
    return [tuple(c + Vector((0, 0.008, 0))) for c in centres], tuple(mouth)


def prepare_images(objs, L):
    """Shrinks the asset pack's big textures to MAX_TEX and tints the hair, so
    each .glb stays a few MB. Normal maps go to JPEG; anything with alpha to PNG."""
    import numpy as np
    done = {}
    hair = L["hair"] or ""
    for o in objs:
        for mat in o.data.materials:
            if not mat or not mat.node_tree:
                continue
            for n in mat.node_tree.nodes:
                if n.type != "TEX_IMAGE" or not n.image or n.image.name.startswith(o.name.split(".")[0] + "_"):
                    continue
                img = n.image
                tint = L.get("hair_color") if hair and hair in img.name else None
                if img.name in done:
                    n.image = done[img.name]
                    continue
                w, h = img.size
                if max(w, h) <= MAX_TEX and not tint:
                    continue
                copy = img.copy()
                if max(w, h) > MAX_TEX:
                    copy.scale(min(w, MAX_TEX), min(h, MAX_TEX))
                if tint:
                    px = np.empty(len(copy.pixels), dtype=np.float32)
                    copy.pixels.foreach_get(px)
                    px = px.reshape(-1, 4)
                    grey = px[:, :3].mean(axis=1, keepdims=True)
                    px[:, :3] = np.clip(grey * np.array(tint, dtype=np.float32) * 2.2, 0, 1)
                    copy.pixels.foreach_set(px.ravel())
                is_normal = img.colorspace_settings.name == "Non-Color" or "normal" in img.name
                fmt, ext = ("JPEG", ".jpg") if is_normal else ("PNG", ".png")
                os.makedirs(TEX_DIR, exist_ok=True)
                path = os.path.join(TEX_DIR, os.path.splitext(img.name)[0] + ext)
                copy.filepath_raw = path
                copy.file_format = fmt
                copy.save()
                new = bpy.data.images.load(path, check_existing=False)
                new.colorspace_settings.name = img.colorspace_settings.name
                done[img.name] = new
                n.image = new


# --- One zombie -----------------------------------------------------------

def build(key):
    L = LOOKS[key]
    rig, body = make_human(key, L)
    for extra in L["extras"]:
        {"hard_hat": add_hard_hat, "cop_cap": add_cop_cap, "gown": add_gown}[extra](key, rig, body)
    objs = [o for o in rig.children if o.type == "MESH"]
    wounds = wound_points(rig, body, L)
    eyes, mouth = eye_and_mouth(rig, objs)
    for o in objs:
        kind = kind_of(o, key)
        if o.name.endswith(".gown"):
            kind = "gown"
        if kind in ("body", "clothes", "shoes", "eyes", "gown"):
            bake_zombie_texture(o, kind, key, L, wounds, eyes, mouth)
        if kind in DECIMATE:
            mod = o.modifiers.new("Decimate", "DECIMATE")
            mod.ratio = DECIMATE[kind]
    prepare_images(objs, L)
    bz.add_animations(rig, key)
    return rig, objs


def export(rig, key):
    os.makedirs(GLB_DIR, exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    old = rig.location.copy()
    rig.location = Vector()
    rig.select_set(True)
    for o in rig.children:
        o.select_set(True)
    bpy.context.view_layer.objects.active = rig
    path = os.path.join(GLB_DIR, key + ".glb")
    bpy.ops.export_scene.gltf(filepath=path, use_selection=True, export_format="GLB", export_yup=True,
                              export_apply=True, export_animations=True, export_skins=True,
                              export_animation_mode="NLA_TRACKS", export_force_sampling=True,
                              export_morph=False)
    rig.location = old
    dg = bpy.context.evaluated_depsgraph_get()
    tris = 0
    for o in rig.children:
        if o.type == "MESH":
            m = o.evaluated_get(dg).to_mesh()
            tris += sum(len(p.vertices) - 2 for p in m.polygons)
    print("exported %s: %.1f MB, %d triangles, %d bones" % (key, os.path.getsize(path) / 1e6, tris, len(rig.data.bones)))


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    preview = argv[argv.index("--preview") + 1] if "--preview" in argv else None
    keys = [a for a in argv if a in LOOKS] or list(LOOKS)

    for o in list(bpy.data.objects):  # the startup cube, camera and light
        bpy.data.objects.remove(o)
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 1
    scene.cycles.device = "CPU"
    scene.render.bake.margin = 6

    built = []
    for i, key in enumerate(keys):
        rig, objs = build(key)
        export(rig, key)
        rig.location.x = (i - (len(keys) - 1) / 2) * 1.1
        built.append((key, rig))

    if preview:
        bz.PREVIEW_DIR = preview
        cam, width = bz.setup_preview(len(built))
        dist = max(4.8, width + 1.4)
        front = (dist * 0.22, dist, 1.25)
        aim = (0, 0, 0.9)
        bz.render(os.path.join(preview, "mpfb_rest.png"), cam, front, aim)
        first = built[0][1]
        bpy.context.view_layer.update()
        dg = bpy.context.evaluated_depsgraph_get()
        eyes = next(o for o in first.children if "low-poly" in o.name)
        em = eyes.evaluated_get(dg).to_mesh()
        face = eyes.matrix_world @ (sum((v.co for v in em.vertices), Vector()) / len(em.vertices))
        face.z -= 0.03
        bz.render(os.path.join(preview, "mpfb_face.png"), cam, tuple(face + Vector((0.18, 0.6, -0.04))), tuple(face))
        for anim, frame in (("walk", 6), ("attack", 10)):
            for key, rig in built:
                rig.animation_data.action = bz.ANIMS[key][anim]
            scene.frame_set(frame)
            bz.render(os.path.join(preview, "mpfb_%s.png" % anim), cam, front, aim)
            bz.render(os.path.join(preview, "mpfb_%s_side.png" % anim), cam, (dist * 1.05, dist * 0.25, 1.2), aim)
        for key, rig in built:
            rig.animation_data.action = None
            for pb in rig.pose.bones:
                pb.rotation_quaternion = (1, 0, 0, 0)
                pb.location = (0, 0, 0)

    blend = os.path.join(HERE, "zombies_mpfb.blend")
    bpy.ops.wm.save_as_mainfile(filepath=blend)
    print("saved", blend)


if __name__ == "__main__":
    main()
