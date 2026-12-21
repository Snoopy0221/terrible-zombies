"""Builds four random people in 1920s clothes, from MakeHuman bodies (the MPFB add-on).

Same setup as the zombies (art/zombies/build_mpfb_zombies.py: MPFB and its asset
pack, the game-engine skeleton with Godot's humanoid bone names), but alive and
dressed for the twenties:

  gentleman     pinstripe three-piece suit, fedora, polished shoes
  flapper       sleeveless drop-waist dress with fringe tiers and sequins,
                headband with a feather, long pearls, a bob, stockings, lipstick
  newsboy       shirt, wool trousers, suspenders, flat cap, brogues
  lady          long-sleeved drop-waist day dress with a hip sash, cloche hat,
                short pearls, stockings, lipstick

Body, age, ethnicity, skin, face hair, hair colour and the outfit colours are
rolled from a seed, printed at the start; pass --seed N to get the same four
again, or another number for four new people. Run from the project folder:

    blender --background --factory-startup --python art/humans/build_1920s_humans.py
    blender ... --python art/humans/build_1920s_humans.py -- --seed 1927 --preview <folder>

Writes assets/models/humans/<name>.glb (rigged, no animations yet) and
art/humans/humans_1920s.blend. Everything MPFB makes is CC0.
"""

import math
import os
import random
import sys
import time

import bmesh
import bpy
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(os.path.abspath(__file__))
PROJECT = os.path.dirname(os.path.dirname(HERE))
GLB_DIR = os.path.join(PROJECT, "assets", "models", "humans")
TEX_DIR = os.path.join(HERE, "textures")
sys.path.insert(0, os.path.join(PROJECT, "art", "zombies"))
import build_mpfb_zombies as mz  # noqa: E402  (MPFB human, skinning and bake helpers)

mz.TEX_DIR = TEX_DIR  # prepare_images writes its shrunk textures here

DECIMATE = {"body": 0.55, "clothes": 0.45, "shoes": 0.35, "dress": 0.7}
TEX_SIZE = {"body": 1024, "clothes": 1024, "shoes": 512, "dress": 1024}

# --- Period palettes -----------------------------------------------------------

SUITS = [(0.05, 0.05, 0.06), (0.035, 0.045, 0.09), (0.11, 0.075, 0.05), (0.16, 0.16, 0.17), (0.07, 0.09, 0.07)]
SHIRTS = [(0.92, 0.9, 0.84), (0.82, 0.86, 0.92), (0.9, 0.86, 0.76), (0.95, 0.95, 0.95)]
TROUSERS = [(0.22, 0.17, 0.12), (0.2, 0.2, 0.2), (0.17, 0.17, 0.11), (0.12, 0.1, 0.09)]
FLAPPER = [(0.85, 0.7, 0.4), (0.03, 0.03, 0.03), (0.06, 0.32, 0.2), (0.45, 0.04, 0.07), (0.62, 0.62, 0.68)]
DAY_DRESS = [(0.18, 0.24, 0.42), (0.46, 0.2, 0.22), (0.32, 0.38, 0.3), (0.6, 0.5, 0.36), (0.38, 0.3, 0.45)]
HATS = [(0.08, 0.07, 0.06), (0.25, 0.2, 0.15), (0.12, 0.12, 0.13), (0.3, 0.28, 0.24)]
HAIR = [(0.04, 0.03, 0.025), (0.13, 0.08, 0.05), (0.3, 0.2, 0.11), (0.45, 0.33, 0.18), (0.55, 0.42, 0.25),
        (0.35, 0.12, 0.06)]
LIPS = [(0.4, 0.03, 0.05), (0.3, 0.02, 0.06), (0.5, 0.08, 0.08)]
STOCKINGS = [(0.55, 0.42, 0.33), (0.3, 0.24, 0.2), (0.12, 0.1, 0.1)]

ARCHETYPES = {
    "gentleman": dict(gender=1.0, clothes=["male_elegantsuit01", "shoes04", "fedora01"],
                      hair=["short02", "short03", "short04"]),
    "flapper": dict(gender=0.0, clothes=["shoes04"], hair=["bob01", "bob02"]),
    "newsboy": dict(gender=1.0, clothes=["male_casualsuit01", "shoes01"], hair=["short01", "short02", "short04"]),
    "lady": dict(gender=0.0, clothes=["shoes04"], hair=["bob02", "bob01"]),
}
RACES = ["caucasian", "african", "asian"]


def roll(key, rng):
    """A random person for one archetype: MakeHuman sliders plus outfit colours."""
    A = ARCHETYPES[key]
    male = A["gender"] > 0.5
    race = rng.choice(RACES)
    age = rng.uniform(0.42, 0.72)          # MakeHuman: 0.5 is 25 years, 0.75 about 57
    band = "young" if age < 0.6 else "middleage"
    skin = "%s_%s_%s" % (band, race, "male" if male else "female")
    hair_color = rng.choice(HAIR[:3] if race != "caucasian" else HAIR)
    return dict(
        phenotype=dict(gender=min(1.0, max(0.0, A["gender"] + (rng.uniform(-0.08, 0.0) if male else rng.uniform(0.0, 0.08)))),
                       age=age, muscle=rng.uniform(0.3, 0.7), weight=rng.uniform(0.3, 0.68),
                       height=rng.uniform(0.35, 0.75), race=race),
        skin=skin, hair=rng.choice(A["hair"]), hair_color=hair_color,
        brows="eyebrow%03d" % rng.randint(1, 12), clothes=list(A["clothes"]),
        suit=rng.choice(SUITS), shirt=rng.choice(SHIRTS), trousers=rng.choice(TROUSERS),
        dress=rng.choice(FLAPPER if key == "flapper" else DAY_DRESS),
        accent=rng.choice(FLAPPER[:2] + [(0.85, 0.8, 0.7)]),
        hat=rng.choice(HATS), lips=rng.choice(LIPS), stockings=rng.choice(STOCKINGS),
        shoe=rng.choice([(0.03, 0.03, 0.03), (0.16, 0.07, 0.03), (0.25, 0.04, 0.05)]),
        stripes=rng.random() < 0.75)


# --- Fitting things to the body -------------------------------------------------------

class Fit:
    """The body's skin (and hair) as ray-cast targets, and its skin weights for
    anything that should move with it."""

    def __init__(self, rig, body, hair_objs, cloth_objs=()):
        self.rig = rig
        bm = bmesh.new()
        bm.from_mesh(body.data)
        skin = body.vertex_groups["body"].index
        deform = bm.verts.layers.deform.verify()
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if skin not in v[deform]], context="VERTS")
        self.names = [g.name for g in body.vertex_groups]
        self.bm = bm
        self.deform = deform
        bm.faces.ensure_lookup_table()
        self.skin = BVHTree.FromBMesh(bm)
        self.hair = None
        if hair_objs:
            hb = bmesh.new()
            for h in hair_objs:
                hb.from_mesh(h.data)
            self.hair = BVHTree.FromBMesh(hb)
            hb.free()
        self.cloth = None
        if cloth_objs:
            cb = bmesh.new()
            for c in cloth_objs:
                cb.from_mesh(c.data)
            self.cloth = BVHTree.FromBMesh(cb)
            cb.free()
        b = rig.data.bones
        self.z = {n: b[n].head_local.z for n in ("Hips", "Spine", "Chest", "UpperChest", "Neck", "Head",
                                                 "LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "LeftUpperArm")}

    def surface(self, origin, direction, with_hair=False, with_cloth=False):
        """Distance along direction to the outermost of skin, hair and clothes, or None."""
        d = direction.normalized()
        far = origin + d * 0.6
        best = None
        trees = [self.skin] + ([self.hair] if with_hair and self.hair else []) + \
            ([self.cloth] if with_cloth and self.cloth else [])
        for tree in trees:
            hit = tree.ray_cast(far, -d)
            if hit[0] is not None:
                dist = (hit[0] - origin).dot(d)
                best = dist if best is None else max(best, dist)
        return best

    def weights_at(self, p):
        """Skin weights of the body near p."""
        loc, _n, idx, _d = self.skin.find_nearest(p)
        if idx is None:
            return {"Hips": 1.0}
        face = self.bm.faces[idx]
        out = {}
        for v in face.verts:
            for i, w in v[self.deform].items():
                n = self.names[i]
                if n in ("body",) or n.startswith("joint") or n.startswith("helper"):
                    continue
                if n not in self.rig.data.bones:
                    continue
                out[n] = out.get(n, 0.0) + w / len(face.verts)
        total = sum(out.values()) or 1.0
        return {k: v / total for k, v in out.items() if v / total > 0.02}


def head_centre(fit):
    lo, hi = fit.head_lo, fit.head_hi
    return Vector(((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, lo.z + (hi.z - lo.z) * 0.55))


def uv_unwrap(ob):
    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=0.01)
    bpy.ops.object.mode_set(mode="OBJECT")


# --- Hats --------------------------------------------------------------------------------

def dome(fit, theta_max, lift, thickness, puff=0.0, flat_top=0.0, rings=14, segs=32):
    """Rows of points hugging the head (over the hair), top down to theta_max
    (radians from straight up; theta_max(phi) may vary round the head)."""
    c = fit.head_c
    rows = []
    for ri in range(1, rings + 1):
        row = []
        for si in range(segs):
            phi = 2 * math.pi * si / segs
            th = theta_max(phi) * ri / rings
            d = Vector((math.sin(th) * math.sin(phi), math.sin(th) * math.cos(phi), math.cos(th)))
            r = fit.surface(c, d, with_hair=True) or 0.1
            r += thickness + puff * math.sin(math.pi * ri / rings) * (0.5 + 0.5 * (ri / rings))
            p = c + d * r + Vector((0, 0, lift))
            if flat_top and d.z > 0.75:
                p.z = min(p.z, c.z + lift + (fit.surface(c, Vector((0, 0, 1)), True) or 0.1) + flat_top)
            row.append(p)
        for _ in range(3):
            radii = [Vector((q.x - c.x, q.y - c.y, 0)).length for q in row]
            for si, q in enumerate(row):
                want = (radii[si - 1] + 2 * radii[si] + radii[(si + 1) % segs]) / 4
                d = Vector((q.x - c.x, q.y - c.y, 0))
                if d.length > 1e-6:
                    d.normalize()
                    q.x, q.y = c.x + d.x * want, c.y + d.y * want
        rows.append(row)
    top = c + Vector((0, 0, (fit.surface(c, Vector((0, 0, 1)), True) or 0.1) + thickness + lift + puff * 0.2))
    if flat_top:
        top.z = min(top.z, c.z + lift + (fit.surface(c, Vector((0, 0, 1)), True) or 0.1) + flat_top)
    return top, rows


def dome_mesh(bm, top, rows):
    t = bm.verts.new(top)
    vrows = [[bm.verts.new(p) for p in row] for row in rows]
    n = len(rows[0])
    for si in range(n):
        bm.faces.new((t, vrows[0][si], vrows[0][(si + 1) % n]))
    for ri in range(len(vrows) - 1):
        for si in range(n):
            bm.faces.new((vrows[ri][si], vrows[ri + 1][si], vrows[ri + 1][(si + 1) % n], vrows[ri][(si + 1) % n]))
    return vrows


def brim(bm, edge_row, centre, width_of, droop_of):
    """A brim out from a hat's bottom edge; width/droop per angle (phi from the front)."""
    n = len(edge_row)
    outer = []
    for si, v in enumerate(edge_row):
        phi = 2 * math.pi * si / n
        d = Vector((v.co.x - centre.x, v.co.y - centre.y, 0)).normalized()
        outer.append(bm.verts.new(v.co + d * width_of(phi) - Vector((0, 0, droop_of(phi)))))
    for si in range(n):
        bm.faces.new((edge_row[si], outer[si], outer[(si + 1) % n], edge_row[(si + 1) % n]))
    return outer


def add_cloche(key, L, fit):
    """Bell-shaped felt hat pulled low over the brow, a narrow flared brim, a ribbon band."""
    bm = bmesh.new()
    # Lower over the eyes at the front (phi 0 = facing forward, +Y), over the ears at the sides.
    top, rows = dome(fit, lambda phi: math.radians(84 + 20 * (1 - math.cos(phi)) / 2), 0.006, 0.012,
                     puff=0.012)
    vrows = dome_mesh(bm, top, rows)
    bm.verts.index_update()
    band_ids = {v.index for row in vrows[-5:-2] for v in row}
    brim(bm, vrows[-1], fit.head_c, lambda phi: 0.022 + 0.01 * (1 + math.cos(phi)) / 2,
         lambda phi: 0.012)
    ob = mz.skinned_object(key + ".cloche", bm, fit.rig, lambda v: {"Head": 1.0})
    ob.modifiers.new("Solidify", "SOLIDIFY").thickness = 0.004
    ob.data.materials.append(mz.simple_material(key + "_cloche", L["hat"] + (1,), rough=0.9))
    ob.data.materials.append(mz.simple_material(key + "_cloche_band", L["accent"] + (1,), rough=0.5))
    for p in ob.data.polygons:
        if all(i in band_ids for i in p.vertices):
            p.material_index = 1
    return ob


def add_newsboy_cap(key, L, fit):
    """Eight-panel flat cap: a full, slightly flat crown pulled forward, and a short stiff peak."""
    bm = bmesh.new()
    top, rows = dome(fit, lambda phi: math.radians(84 + 8 * (1 - math.cos(phi)) / 2), 0.01, 0.01,
                     puff=0.03, flat_top=0.03)
    # Pull the crown forward over the peak, as these caps sit.
    for row in rows:
        for p in row:
            p.y += 0.022 * max(0.0, (p.z - fit.head_c.z)) / 0.1
    vrows = dome_mesh(bm, top, rows)
    edge = vrows[-1]
    n = len(edge)
    first = len(bm.verts)
    order = sorted((si for si in range(n) if math.cos(2 * math.pi * si / n) > 0.35),
                   key=lambda si: (2 * math.pi * si / n + math.pi) % (2 * math.pi))
    peak = []
    for si in order:
        v = edge[si]
        d = Vector((v.co.x - fit.head_c.x, v.co.y - fit.head_c.y, 0)).normalized()
        out = 0.05 * (0.6 + 0.4 * math.cos(2 * math.pi * si / n))
        peak.append(bm.verts.new(v.co + d * out - Vector((0, 0, 0.018))))
    for k in range(len(order) - 1):
        if (order[k + 1] - order[k]) % n != 1:
            continue
        bm.faces.new((edge[order[k]], peak[k], peak[k + 1], edge[order[k + 1]]))
    ob = mz.skinned_object(key + ".cap", bm, fit.rig, lambda v: {"Head": 1.0})
    ob.modifiers.new("Solidify", "SOLIDIFY").thickness = 0.004
    ob.data.materials.append(mz.simple_material(key + "_cap", L["hat"] + (1,), rough=0.95))
    # A button on top.
    btn = bmesh.new()
    bmesh.ops.create_uvsphere(btn, u_segments=10, v_segments=6, radius=0.009)
    for v in btn.verts:
        v.co += top + Vector((0, 0.02, 0.004))
    b = mz.skinned_object(key + ".cap_button", btn, fit.rig, lambda v: {"Head": 1.0})
    b.data.materials.append(mz.simple_material(key + "_cap_button", L["hat"] + (1,), rough=0.9))
    return ob


def add_headband(key, L, fit):
    """Beaded band round the forehead and a curled feather standing up at one side."""
    c = fit.head_c
    z = fit.head_lo.z + (fit.head_hi.z - fit.head_lo.z) * 0.66
    segs, hw = 40, 0.011
    bm = bmesh.new()
    lo, hi = [], []
    for si in range(segs):
        phi = 2 * math.pi * si / segs
        d = Vector((math.sin(phi), math.cos(phi), 0.0))
        tilt = 0.012 * math.cos(phi)      # lower at the front, across the brow
        o = Vector((c.x, c.y, z - tilt))
        r = (fit.surface(o, d, with_hair=True) or 0.09) + 0.005
        lo.append(bm.verts.new(o + d * r - Vector((0, 0, hw))))
        hi.append(bm.verts.new(o + d * r + Vector((0, 0, hw))))
    for si in range(segs):
        bm.faces.new((lo[si], lo[(si + 1) % segs], hi[(si + 1) % segs], hi[si]))
    band = mz.skinned_object(key + ".headband", bm, fit.rig, lambda v: {"Head": 1.0})
    band.modifiers.new("Solidify", "SOLIDIFY").thickness = 0.003
    band.data.materials.append(mz.simple_material(key + "_headband", L["accent"] + (1,), rough=0.3, metal=0.6))
    # Feather: a curved tapering blade on the left side.
    d = Vector((math.sin(-1.2), math.cos(-1.2), 0.0))   # front-left, over the temple
    base = Vector((c.x, c.y, z)) + d * ((fit.surface(Vector((c.x, c.y, z)), d, True) or 0.09) + 0.01)
    fb = bmesh.new()
    rows = 12
    prev = None
    for i in range(rows + 1):
        t = i / rows
        spine = base + Vector((0, 0, 0.2 * t)) + d * (0.05 * t * t) + Vector((0, -0.04 * t * t, 0))
        w = 0.028 * math.sin(math.pi * min(1.0, t * 1.15)) + 0.002
        side_dir = Vector((0, 1, 0)).cross(d).normalized()
        a = fb.verts.new(spine - side_dir * w)
        b = fb.verts.new(spine + side_dir * w)
        if prev:
            fb.faces.new((prev[0], prev[1], b, a))
        prev = (a, b)
    feather = mz.skinned_object(key + ".feather", fb, fit.rig, lambda v: {"Head": 1.0})
    feather.modifiers.new("Solidify", "SOLIDIFY").thickness = 0.002
    feather.data.materials.append(mz.simple_material(key + "_feather", (0.9, 0.88, 0.82, 1) if L["accent"][0] < 0.5
                                                     else (0.03, 0.03, 0.03, 1), rough=0.8))
    return band


# --- Things on the body -------------------------------------------------------------------

def surface_point(fit, x, z, front=True, offset=0.007):
    d = Vector((0, 1 if front else -1, 0))
    o = Vector((x, 0.0, z))
    r = fit.surface(o, d, with_cloth=True)
    if r is None:
        return None
    return o + d * (r + offset)


def add_pearls(key, L, fit, drop):
    """A rope of pearls round the neck hanging `drop` metres down the chest."""
    zn = fit.z["Neck"] + 0.015
    centre = Vector((0, 0, zn))
    pts = []
    n = 90
    for i in range(n):
        phi = 2 * math.pi * i / n
        sag = drop * max(0.0, math.cos(phi)) ** 2.2
        d = Vector((math.sin(phi), math.cos(phi), 0))
        z = zn - sag
        o = Vector((centre.x, centre.y * (1 - sag / max(drop, 0.01)), z))
        r = fit.surface(o, d, with_cloth=True)
        if r is None:
            continue
        pts.append(o + d * (r + 0.006))
    # Even spacing along the strand.
    beads = []
    step, acc = 0.0135, 0.0
    for a, b in zip(pts, pts[1:] + pts[:1]):
        seg = (b - a).length
        while acc <= seg and seg > 0:
            beads.append(a.lerp(b, acc / seg))
            acc += step
        acc -= seg
    bm = bmesh.new()
    tag = bm.verts.layers.int.new("part")   # which bead a vertex belongs to
    weights = []
    for i, p in enumerate(beads):
        before = set(bm.verts)
        bmesh.ops.create_icosphere(bm, subdivisions=1, radius=0.0055)
        weights.append(fit.weights_at(p))
        for v in set(bm.verts) - before:
            v.co += p
            v[tag] = i
    ob = mz.skinned_object(key + ".pearls", bm, fit.rig, lambda v: weights[v[tag]])
    ob.data.materials.append(mz.simple_material(key + "_pearls", (0.92, 0.9, 0.84, 1), rough=0.15, metal=0.1))
    return ob


def add_suspenders(key, L, fit):
    """Two straps from the waistband, over the shoulders and down the back to a Y."""
    z0 = fit.z["Hips"] + 0.06
    z1 = fit.z["Neck"] - 0.06
    bm = bmesh.new()
    tag = bm.verts.layers.int.new("part")
    weights = []
    for sx in (-1, 1):
        x = 0.085 * sx
        path = []
        for i in range(16):
            z = z0 + (z1 - z0) * i / 15
            p = surface_point(fit, x, z, True, 0.006)
            if p:
                path.append(p)
        # Over the shoulder: cast down from above, front to back.
        top = []
        for i in range(9):
            y = path[-1].y - (path[-1].y + 0.09) * i / 8
            o = Vector((x * 1.15, y, z1 - 0.2))
            r = fit.surface(o, Vector((0, 0, 1)), with_cloth=True)
            if r is not None:
                top.append(o + Vector((0, 0, r + 0.01)))
        back = []
        for i in range(16):
            z = z1 - (z1 - z0) * i / 15
            xb = x * (1 - 0.7 * (i / 15))      # the straps meet low on the back
            p = surface_point(fit, xb, z, False, 0.006)
            if p:
                back.append(p)
        path += top + back
        rows = []
        for k, p in enumerate(path):
            nxt = path[min(k + 1, len(path) - 1)]
            prv = path[max(k - 1, 0)]
            tangent = (nxt - prv).normalized()
            _l, nrm, _i, _d = fit.skin.find_nearest(p)
            side = tangent.cross(nrm).normalized() * 0.017
            a = bm.verts.new(p - side)
            b = bm.verts.new(p + side)
            weights.append(fit.weights_at(p))
            a[tag] = b[tag] = len(weights) - 1
            rows.append((a, b))
        for (a0, b0), (a1, b1) in zip(rows, rows[1:]):
            bm.faces.new((a0, b0, b1, a1))
    ob = mz.skinned_object(key + ".suspenders", bm, fit.rig, lambda v: weights[v[tag]])
    ob.modifiers.new("Solidify", "SOLIDIFY").thickness = 0.003
    ob.data.materials.append(mz.simple_material(key + "_suspenders", (0.08, 0.06, 0.05, 1), rough=0.6))
    return ob


def add_dress(key, L, fit, body, sleeves, hem_drop, fringe):
    """Drop-waist dress: a shell over the torso (and arms, with sleeves) and a
    straight skirt from the hips, in tiers if `fringe`. hem_drop: metres below the knee."""
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(body.evaluated_get(dg), preserve_all_data_layers=True, depsgraph=dg)
    names = [g.name for g in body.vertex_groups]
    bm = bmesh.new()
    bm.from_mesh(me)
    bpy.data.meshes.remove(me)
    deform = bm.verts.layers.deform.verify()
    skin = names.index("body")
    bones = fit.rig.data.bones
    crotch_z = bones["LeftUpperLeg"].head_local.z - 0.05
    armpit_z = bones["LeftUpperArm"].head_local.z - 0.07
    neck_z = fit.z["Neck"] - 0.05
    shoulder_x = abs(bones["LeftUpperArm"].head_local.x)
    hand_ids = {i for i, n in enumerate(names) if "Hand" in n or any(f in n for f in ("Thumb", "Index", "Middle",
                                                                                     "Ring", "Little"))}
    arm_ids = {i for i, n in enumerate(names) if "Arm" in n}
    neck_y = bones["Neck"].head_local.y
    keep = set()
    for f in bm.faces:
        if not all(skin in v[deform] for v in f.verts):
            continue
        c = f.calc_center_median()
        if c.z < crotch_z or c.z > neck_z + 0.07:
            continue
        strap = abs(abs(c.x) - shoulder_x * 0.62) < 0.024
        if not sleeves and strap and not any(v[deform].get(i, 0.0) > 0.3 for v in f.verts for i in arm_ids):
            keep.add(f)      # over the shoulders, front to back
            continue
        # Neckline: round the neck, scooped lower at the front.
        dx, dy = c.x, c.y - neck_y
        scoop = 0.085 + (0.03 if dy > 0 else 0.0)
        if c.z > neck_z - (0.07 if dy > 0 else 0.0) and (dx * dx + dy * dy) ** 0.5 < scoop + 0.02 * (c.z - neck_z) / 0.07:
            continue
        if c.z > neck_z + 0.02 and abs(c.x) < 0.1:
            continue
        armish = any(v[deform].get(i, 0.0) > 0.3 for v in f.verts for i in arm_ids)
        if any(v[deform].get(i, 0.0) > 0.1 for v in f.verts for i in hand_ids):
            continue
        if sleeves:
            keep.add(f)
            continue
        if armish or abs(c.x) > shoulder_x + 0.02:
            continue
        # Sleeveless: bodice up to the armpits, straps over the shoulders.
        if c.z < armpit_z:
            keep.add(f)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f not in keep], context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bm.normal_update()
    for v in bm.verts:
        v.co += v.normal * 0.011
    name_of = dict(enumerate(names))
    copied = {v: {name_of[i]: w for i, w in v[deform].items() if w > 0.001 and name_of[i] in bones}
              for v in bm.verts}

    # Skirt from the dropped waist, in tiers for the fringe dress.
    hips = [v for v in bm.verts if v.co.z < crotch_z + 0.1]
    cx = sum(v.co.x for v in hips) / max(1, len(hips))
    cy = sum(v.co.y for v in hips) / max(1, len(hips))
    rx = max(abs(v.co.x - cx) for v in hips) + 0.012
    ry = max(abs(v.co.y - cy) for v in hips) + 0.012
    knee_z = bones["LeftLowerLeg"].head_local.z
    top = crotch_z + 0.15
    hem = knee_z - hem_drop
    tiers = [(top, hem, 0.0)] if not fringe else \
        [(top, top - (top - hem) * 0.42, 0.0), (top - (top - hem) * 0.32, top - (top - hem) * 0.72, 0.012),
         (top - (top - hem) * 0.62, hem, 0.024)]
    segs = 48
    weights = {}
    for ti, (z_top, z_bot, out) in enumerate(tiers):
        rings = 6
        ring_verts = []
        for ri in range(rings):
            t = ri / (rings - 1)
            z = z_top + (z_bot - z_top) * t
            k = (z_top - z) / max(top - hem, 0.01) + (top - z_top) / max(top - hem, 0.01)
            flare = 0.93 + 0.16 * k + out * 6
            ring = []
            for si in range(segs):
                a = 2 * math.pi * si / segs
                zz = z
                if ri == rings - 1:
                    zz += (0.012 if si % 2 else -0.012) if fringe else 0.008 * math.sin(a * 3)
                v = bm.verts.new((cx + math.sin(a) * rx * flare, cy + math.cos(a) * ry * flare, zz))
                leg = "LeftUpperLeg" if math.sin(a) > 0 else "RightUpperLeg"
                w = min(1.0, k) * (0.35 + 0.55 * min(1.0, abs(math.sin(a)) * 1.6))
                weights[v] = {"Hips": 1.0 - w, leg: w} if w > 0.01 else {"Hips": 1.0}
                ring.append(v)
            ring_verts.append(ring)
        for ri in range(rings - 1):
            for si in range(segs):
                bm.faces.new((ring_verts[ri][si], ring_verts[ri + 1][si],
                              ring_verts[ri + 1][(si + 1) % segs], ring_verts[ri][(si + 1) % segs]))
    for v in bm.verts:
        v[deform].clear()
    ob = mz.skinned_object(key + ".dress", bm, fit.rig, lambda v: weights.get(v) or copied.get(v) or {"Hips": 1.0})
    ob.data.materials.append(mz.simple_material(key + "_dress_src", L["dress"] + (1,)))
    uv_unwrap(ob)
    ob["skirt_top"] = top
    ob["hem"] = hem
    if not fringe:
        # A sash at the dropped waist.
        sb = bmesh.new()
        lo, hi = [], []
        for si in range(segs):
            a = 2 * math.pi * si / segs
            for z, row in ((top - 0.035, lo), (top + 0.02, hi)):
                row.append(sb.verts.new((cx + math.sin(a) * rx * 1.02, cy + math.cos(a) * ry * 1.02, z)))
        for si in range(segs):
            sb.faces.new((lo[si], lo[(si + 1) % segs], hi[(si + 1) % segs], hi[si]))
        sash = mz.skinned_object(key + ".sash", sb, fit.rig, lambda v: {"Hips": 1.0})
        sash.data.materials.append(mz.simple_material(key + "_sash", L["accent"] + (1,), rough=0.4))
    return ob


# --- Colours, baked into textures -----------------------------------------------------------

def bake(obj, key, kind, color_fn):
    """Bakes color_fn(N, source colour, lum, object-space z) into a new texture and
    gives obj a plain material with it (and its normal map, if it had one)."""
    old = obj.data.materials[0] if obj.data.materials else None
    base_img, normal_img = mz.source_images(old) if old else (None, None)
    size = TEX_SIZE[kind]
    target = bpy.data.images.new("%s_%s" % (key, obj.name.split(".")[-1]), size, size)
    tmp = bpy.data.materials.new("bake_tmp")
    tmp.use_nodes = True
    tmp.node_tree.nodes.clear()
    N = mz.Nodes(tmp)
    if base_img:
        color = N.new("ShaderNodeTexImage", image=base_img).outputs["Color"]
    else:
        bsdf = next(n for n in old.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
        rgb = N.new("ShaderNodeRGB")
        rgb.outputs[0].default_value = tuple(bsdf.inputs["Base Color"].default_value)
        color = rgb.outputs[0]
    bw = N.new("ShaderNodeRGBToBW")
    N.link(color, bw.inputs[0])
    sep = N.new("ShaderNodeSeparateXYZ")
    N.link(N.coord, sep.inputs[0])
    out_color = color_fn(N, color, bw.outputs[0], sep)
    emit = N.new("ShaderNodeEmission")
    N.link(out_color, emit.inputs["Color"])
    out = N.new("ShaderNodeOutputMaterial")
    N.link(emit.outputs[0], out.inputs["Surface"])
    node = N.new("ShaderNodeTexImage", image=target)
    tmp.node_tree.nodes.active = node
    originals = list(obj.data.materials)
    for i in range(len(originals)):
        obj.data.materials[i] = tmp
    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.bake(type="EMIT", margin=6, use_clear=True)
    os.makedirs(TEX_DIR, exist_ok=True)
    path = os.path.join(TEX_DIR, target.name + ".jpg")
    target.filepath_raw = path
    target.file_format = "JPEG"
    target.save()
    baked = bpy.data.images.load(path, check_existing=False)
    final = bpy.data.materials.new("%s_%s" % (key, obj.name.split(".")[-1]))
    final.use_nodes = True
    fn = final.node_tree
    bsdf = next(n for n in fn.nodes if n.type == "BSDF_PRINCIPLED")
    t = fn.nodes.new("ShaderNodeTexImage")
    t.image = baked
    fn.links.new(t.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = {"body": 0.55, "shoes": 0.35}.get(kind, 0.8)
    if normal_img:
        ni = fn.nodes.new("ShaderNodeTexImage")
        ni.image = normal_img
        normal_img.colorspace_settings.name = "Non-Color"
        nm = fn.nodes.new("ShaderNodeNormalMap")
        fn.links.new(ni.outputs["Color"], nm.inputs["Color"])
        fn.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
    for i in range(len(originals)):
        obj.data.materials[i] = final
    bpy.data.materials.remove(tmp)
    return final


def stripes(N, per_m, width):
    """1 on thin vertical stripes, per_m to the metre: lines of constant x where the
    cloth faces front or back, of constant y where it faces the sides."""
    nrm = N.new("ShaderNodeSeparateXYZ")
    N.link(N.new("ShaderNodeTexCoord").outputs["Normal"], nrm.inputs[0])
    sx = N.math("LESS_THAN", N.math("FRACT", N.math("MULTIPLY", N.coord_sep.outputs["X"], per_m)), width)
    sy = N.math("LESS_THAN", N.math("FRACT", N.math("MULTIPLY", N.coord_sep.outputs["Y"], per_m)), width)
    side = N.ramp(N.math("SUBTRACT", N.math("ABSOLUTE", nrm.outputs["X"]), N.math("ABSOLUTE", nrm.outputs["Y"])),
                  -0.15, 0.15)
    return N.math("ADD", N.math("MULTIPLY", sx, N.math("SUBTRACT", 1.0, side)), N.math("MULTIPLY", sy, side))


def recolour(N, lum, colour, gain, floor=0.35):
    """The new colour, keeping the source's folds and weave from its brightness."""
    shade = N.math("MULTIPLY", lum, gain, clamp=True)
    shade = N.math("ADD", shade, floor)
    return N.mix((0, 0, 0, 1), colour + (1,), N.math("MINIMUM", shade, 1.0))


def colour_suit(key, L, obj):
    def fn(N, src, lum, sep):
        N.coord_sep = sep
        cloth = N.ramp(lum, 0.32, 0.18)          # dark cloth 1, the white shirt 0
        suit = recolour(N, lum, L["suit"], 3.2)
        if L["stripes"]:
            suit = N.mix(suit, tuple(min(1, c * 2.6 + 0.12) for c in L["suit"]) + (1,),
                         N.math("MULTIPLY", stripes(N, 58, 0.07), 0.8))
        return N.mix(src, suit, cloth)
    bake(obj, key, "clothes", fn)


def colour_casual(key, L, obj, fit):
    belt = fit.z["Hips"] + 0.07
    def fn(N, src, lum, sep):
        N.coord_sep = sep
        shirt = recolour(N, lum, L["shirt"], 2.4)
        if L["stripes"]:
            shirt = N.mix(shirt, tuple(c * 0.55 for c in L["shirt"]) + (1,),
                          N.math("MULTIPLY", stripes(N, 95, 0.12), 0.5))
        wool = recolour(N, lum, L["trousers"], 3.0)
        tweed = N.noise(160.0, detail=3)
        wool = N.mix(wool, tuple(c * 1.6 for c in L["trousers"]) + (1,), N.math("MULTIPLY", N.ramp(tweed, 0.5, 0.75), 0.6))
        upper = N.ramp(sep.outputs["Z"], belt - 0.01, belt + 0.01)
        return N.mix(wool, shirt, upper)
    bake(obj, key, "clothes", fn)


def colour_shoes(key, L, obj, sock):
    def fn(N, src, lum, sep):
        N.coord_sep = sep
        shoe = recolour(N, lum, L["shoe"], 4.0)
        sk = recolour(N, lum, sock, 1.6)
        upper = N.ramp(sep.outputs["Z"], 0.085, 0.105)
        return N.mix(shoe, sk, upper)
    bake(obj, key, "shoes", fn)


def colour_dress(key, L, obj, fringe):
    top, hem = obj["skirt_top"], obj["hem"]
    def fn(N, src, lum, sep):
        N.coord_sep = sep
        base = (L["dress"][0], L["dress"][1], L["dress"][2], 1)
        if fringe:
            # Sequins glinting over the bodice, fine fringe strands on the skirt,
            # and art-deco chevrons round the dropped waist.
            vor = N.new("ShaderNodeTexVoronoi")
            N.link(N.coord, vor.inputs["Vector"])
            vor.inputs["Scale"].default_value = 420.0
            glint = N.ramp(N.noise(90.0, detail=1, seed_offset=(5, 2, 7)), 0.55, 0.8)
            cell = N.ramp(vor.outputs["Distance"], 0.45, 0.2)
            sequin = N.mix(tuple(c * 0.55 for c in base[:3]) + (1,), tuple(min(1, c * 1.7 + 0.15) for c in base[:3]) + (1,),
                           N.math("MULTIPLY", cell, glint))
            strands = stripes(N, 190, 0.45)
            skirt = N.ramp(sep.outputs["Z"], top + 0.01, top - 0.01)
            fr = N.mix(tuple(c * 0.4 for c in base[:3]) + (1,), base, strands)
            colour = N.mix(sequin, fr, skirt)
            # Chevron band just above the skirt.
            at = N.math("ARCTAN2", sep.outputs["X"], sep.outputs["Y"])
            zig = N.math("PINGPONG", N.math("MULTIPLY", at, 24 / (2 * math.pi)), 0.5)
            zz = N.math("SUBTRACT", sep.outputs["Z"], top + 0.03)
            chev = N.math("LESS_THAN", N.math("ABSOLUTE", N.math("SUBTRACT", N.math("MULTIPLY", zz, 14.0), zig)), 0.12)
            band = N.math("MULTIPLY", chev, N.ramp(N.math("ABSOLUTE", zz), 0.06, 0.04))
            gold = (0.85, 0.68, 0.32, 1) if base[0] < 0.6 or base[1] < 0.4 else (0.05, 0.05, 0.05, 1)
            return N.mix(colour, gold, band)
        # Day dress: a small woven check, darker piping at the hem.
        check = N.math("MULTIPLY", stripes(N, 60, 0.2),
                       N.math("LESS_THAN", N.math("FRACT", N.math("MULTIPLY", sep.outputs["Z"], 55.0)), 0.2))
        colour = N.mix(base, tuple(c * 0.7 for c in base[:3]) + (1,), N.math("MULTIPLY", check, 0.6))
        piping = N.ramp(sep.outputs["Z"], hem + 0.04, hem + 0.02)
        return N.mix(colour, tuple(c * 0.45 for c in base[:3]) + (1,), piping)
    bake(obj, key, "dress", fn)


def colour_body(key, L, obj, fit, mouth):
    """Stockings below the knee and lipstick, for the women."""
    knee = fit.z["LeftLowerLeg"] + 0.04
    def fn(N, src, lum, sep):
        N.coord_sep = sep
        legs = N.ramp(sep.outputs["Z"], knee, knee - 0.02)
        colour = N.mix(src, L["stockings"] + (1,), N.math("MULTIPLY", legs, 0.55))
        d = N.new("ShaderNodeVectorMath", operation="DISTANCE")
        N.link(N.coord, d.inputs[0])
        d.inputs[1].default_value = mouth
        lips = N.ramp(d.outputs["Value"], 0.017, 0.011)
        return N.mix(colour, L["lips"] + (1,), N.math("MULTIPLY", lips, 0.75))
    bake(obj, key, "body", fn)


# --- One person ------------------------------------------------------------------------------

def build(key, L):
    rig, body = mz.make_human(key, L)
    objs = [o for o in rig.children if o.type == "MESH"]
    hair = [o for o in objs if L["hair"] and L["hair"] in o.name.lower()]
    cloth = [o for o in objs if "suit" in o.name.lower()]
    fit = Fit(rig, body, hair, cloth)
    fit.head_lo, fit.head_hi = mz.head_box(body)
    fit.head_c = head_centre(fit)
    eyes, mouth = mz.eye_and_mouth(rig, objs)
    female = L["phenotype"]["gender"] < 0.5

    if key == "flapper":
        dress = add_dress(key, L, fit, body, sleeves=False, hem_drop=0.06, fringe=True)
        fit.cloth = BVHTree.FromObject(dress, bpy.context.evaluated_depsgraph_get(), deform=False)
        add_headband(key, L, fit)
        add_pearls(key, L, fit, drop=0.3)
    elif key == "lady":
        dress = add_dress(key, L, fit, body, sleeves=True, hem_drop=0.22, fringe=False)
        fit.cloth = BVHTree.FromObject(dress, bpy.context.evaluated_depsgraph_get(), deform=False)
        add_cloche(key, L, fit)
        add_pearls(key, L, fit, drop=0.08)
    elif key == "newsboy":
        add_suspenders(key, L, fit)
        add_newsboy_cap(key, L, fit)

    for o in [o for o in rig.children if o.type == "MESH"]:
        n = o.name.lower()
        if n.endswith(".body"):
            if female:
                colour_body(key, L, o, fit, mouth)
            o.modifiers.new("Decimate", "DECIMATE").ratio = DECIMATE["body"]
        elif "elegantsuit" in n:
            colour_suit(key, L, o)
            o.modifiers.new("Decimate", "DECIMATE").ratio = DECIMATE["clothes"]
        elif "casualsuit" in n:
            colour_casual(key, L, o, fit)
            o.modifiers.new("Decimate", "DECIMATE").ratio = DECIMATE["clothes"]
        elif "shoes" in n:
            colour_shoes(key, L, o, L["stockings"] if female else (0.04, 0.04, 0.05))
            o.modifiers.new("Decimate", "DECIMATE").ratio = DECIMATE["shoes"]
        elif n.endswith(".dress"):
            colour_dress(key, L, o, fringe=key == "flapper")
            o.modifiers.new("Decimate", "DECIMATE").ratio = DECIMATE["dress"]
        elif "fedora" in n:
            bake(o, key, "shoes", lambda N, src, lum, sep: recolour(N, lum, L["hat"], 0.5, 0.75))
    mz.prepare_images([o for o in rig.children if o.type == "MESH"], L)
    return rig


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
                              export_apply=True, export_animations=False, export_skins=True, export_morph=False)
    rig.location = old
    dg = bpy.context.evaluated_depsgraph_get()
    tris = 0
    for o in rig.children:
        if o.type == "MESH":
            m = o.evaluated_get(dg).to_mesh()
            tris += sum(len(p.vertices) - 2 for p in m.polygons)
    print("exported %s: %.1f MB, %d triangles" % (key, os.path.getsize(path) / 1e6, tris))


# --- Preview ---------------------------------------------------------------------------------

def arms_down(rig):
    """Lets the arms hang (for the pictures only; the exported rest pose is untouched)."""
    bpy.context.view_layer.update()
    for side in ("Left", "Right"):
        pb = rig.pose.bones.get(side + "UpperArm")
        if pb is None:
            continue
        b = pb.bone
        cur = (b.tail_local - b.head_local).normalized()
        want = Vector((math.copysign(0.22, b.head_local.x), 0.03, -1.0)).normalized()
        q = cur.rotation_difference(want)
        h = b.head_local
        pb.matrix = Matrix.Translation(h) @ q.to_matrix().to_4x4() @ Matrix.Translation(-h) @ b.matrix_local
    bpy.context.view_layer.update()


def preview(built, folder):
    sc = bpy.context.scene
    for eng in ("BLENDER_EEVEE", "BLENDER_EEVEE_NEXT"):
        try:
            sc.render.engine = eng
            break
        except TypeError:
            continue
    sc.render.resolution_x = 1800
    sc.render.resolution_y = 1000
    world = bpy.data.worlds.new("w")
    world.use_nodes = True
    bg = next(n for n in world.node_tree.nodes if n.type == "BACKGROUND")
    bg.inputs[0].default_value = (0.2, 0.19, 0.18, 1)
    bg.inputs[1].default_value = 0.9
    sc.world = world
    bpy.ops.mesh.primitive_plane_add(size=40)
    bpy.context.object.data.materials.append(mz.simple_material("floor", (0.25, 0.22, 0.2, 1), rough=0.8))
    for rot, energy in (((50, 0, 210), 3.2), ((60, 0, 40), 1.2)):
        sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
        sun.data.energy = energy
        sun.rotation_euler = tuple(math.radians(a) for a in rot)
        sc.collection.objects.link(sun)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    cam.data.lens = 40
    for _key, rig in built:
        arms_down(rig)

    def shot(name, loc, target):
        cam.location = loc
        cam.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        sc.render.filepath = os.path.join(folder, name)
        bpy.ops.render.render(write_still=True)
        print("rendered", sc.render.filepath)

    width = (len(built) - 1) * 1.1
    shot("humans_front.png", (0.6, width + 3.2, 1.2), (0, 0, 0.92))
    shot("humans_back.png", (-0.6, -(width + 3.2), 1.3), (0, 0, 0.92))
    for key, rig in built:
        x = rig.location.x
        hz = rig.data.bones["Head"].head_local.z + 0.07
        shot("face_%s.png" % key, (x + 0.3, 1.05, hz + 0.05), (x, 0, hz))


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    seed = int(argv[argv.index("--seed") + 1]) if "--seed" in argv else int(time.time()) % 100000
    folder = argv[argv.index("--preview") + 1] if "--preview" in argv else None
    print("SEED", seed)
    rng = random.Random(seed)
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o)
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 1
    scene.cycles.device = "CPU"
    built = []
    keys = list(ARCHETYPES)
    for i, key in enumerate(keys):
        L = roll(key, rng)
        print("PERSON %s: %s, age slider %.2f, %s hair, skin %s" % (key, L["phenotype"]["race"], L["phenotype"]["age"],
                                                                     L["hair"], L["skin"]))
        rig = build(key, L)
        export(rig, key)
        rig.location.x = (i - (len(keys) - 1) / 2) * 1.1
        built.append((key, rig))
    if folder:
        preview(built, folder)
    blend = os.path.join(HERE, "humans_1920s.blend")
    bpy.ops.wm.save_as_mainfile(filepath=blend)
    print("saved", blend)


if __name__ == "__main__":
    main()
