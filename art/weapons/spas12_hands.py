"""Hands for the SPAS-12 (Terrible Zombies): the right hand on the pistol grip with the index finger on the
trigger, the left hand cupping the pump forend, both in dark sleeves. Built from code in Blender.

Each hand is a skin-modifier skeleton (wrist, palm, finger and thumb joints with radii in mm, a slimmer middle on
every bone so the knuckles show) smoothed with subdivision, plus fingernails and a sleeve. Used by
spas12_model.build_gun (the game viewmodel: parts HandR and HandL, HandL riding on the Pump) and by the cinematic
render in Documents/Terrible Zombies Weapons/SPAS-12.
"""
import bpy, math
from mathutils import Vector, Matrix

S = 1.0 / 250.0


def mm(*v):
    return tuple(x * S for x in v) if len(v) > 1 else v[0] * S


R = math.radians


def grip_front(z):
    return -134 + (z + 58) * 0.379


def grip_rear(z):
    return -180 + (z + 56) * 0.370


def finger_ring(z, r, reach=1.0):
    """Joint centres (mm) for a finger wrapped round the grip at height z: knuckle on the right side, proximal
    along the right side, middle across the front strap, tip on the left side."""
    yf, yr = grip_front(z), grip_rear(z)
    return [Vector((15 + r + 3, yr + 8, z)),
            Vector((15 + 0.7 * r, yf + 0.7 * r, z - 2)),
            Vector((-4 * reach, yf + r, z - 3)),
            Vector((-(15 + 0.55 * r) * reach, yf - 8 * reach, z - 3))]


def hand_skeleton(trigger=True):
    """(points, radii, edges, nails): nails are (tip index, outward normal) for each finger.
    trigger=False: the index finger wraps the grip too (a closed fist: knife handle, magazine)."""
    pts, rad, edges, nails = [], [], [], []

    def add(p, r):
        pts.append(Vector(p)); rad.append(r)
        return len(pts) - 1

    wrist = add((40, -258, -96), 27)
    forearm = [add((52, -330, -118), 30), add((66, -420, -146), 33), add((80, -560, -182), 35)]
    edges += [(wrist, forearm[0]), (forearm[0], forearm[1]), (forearm[1], forearm[2])]

    # index on the trigger, middle, ring, little finger round the grip
    if trigger:
        index = [Vector(v) for v in ((27, -166, -38), (21, -121, -44), (10, -88, -46), (3, -81, -61))]   # tip curls down onto the trigger
        chains = [(index, (10.0, 9.0, 8.0, 7.2), Vector((0.1, 1, -0.25)))]
    else:
        chains = [(finger_ring(-33, 9.4, 0.95), (10.4, 9.4, 8.6, 8.0), None)]
    for z, r, reach in ((-55, 9.6, 1.0), (-78, 9.2, 0.95), (-99, 8.0, 0.8)):
        ring = finger_ring(z, r, reach)
        chains.append((ring, (r + 1.0, r, r - 0.8, r - 1.4), None))
    for joints, radii, out in chains:
        mcp = joints[0]
        palm_mid = add(Vector((40, -258, -96)).lerp(mcp, 0.55) + Vector((6, 0, 0)), radii[0] + 4.5)
        edges.append((wrist, palm_mid))
        prev = palm_mid
        last = None
        for j, rr in zip(joints, radii):
            if last is not None:   # a slimmer middle on each bone, so the knuckles stand out
                mid = add(last[0].lerp(j, 0.5), (last[1] + rr) / 2 * 0.84)
                edges.append((prev, mid))
                prev = mid
            i = add(j, rr)
            edges.append((prev, i))
            prev = i
            last = (j, rr)
        if out is None:   # wrapped finger: nail faces away from the grip's middle
            c = Vector((0, (grip_front(joints[3].z) + grip_rear(joints[3].z)) / 2, joints[3].z))
            out = (joints[3] - c); out.z = 0
        d = (joints[3] - joints[2]).normalized()
        nails.append((prev, out.normalized(), d, radii[3]))

    # thumb: from the base of the palm, over the web at the top of the backstrap, forward along the left side
    thumb = [((30, -228, -70), 14.5), ((8, -206, -44), 12.0), ((-20, -184, -31), 10.5), ((-25, -152, -26), 9.0)]
    prev = wrist
    for p, rr in thumb:
        i = add(p, rr)
        edges.append((prev, i))
        prev = i
    nails.append((prev, Vector((-1, 0.0, 0.45)).normalized(),
                  (Vector(thumb[3][0]) - Vector(thumb[2][0])).normalized(), 9.0))
    return pts, rad, edges, nails


# forend cross-section (mm): bottom, top and half-width, from spas12_model
FORE_BOTTOM, FORE_TOP, FORE_HALF = 1.0, 56.0, 29.0


def left_hand_skeleton():
    """The left hand on the pump forend: palm cupped under it, fingers wrapped up the right side towards the
    top, thumb up the left side pointing forward; forearm coming back and down to the left."""
    pts, rad, edges, nails = [], [], [], []

    def add(p, r):
        pts.append(Vector(p)); rad.append(r)
        return len(pts) - 1

    wrist = add((-34, 228, -58), 27)
    forearm = [add((-60, 150, -100), 30), add((-88, 60, -150), 33), add((-120, -60, -200), 36),   # to the elbow
               add((-158, -260, -150), 36), add((-175, -500, -70), 38)]                          # upper arm
    edges += [(forearm[2], forearm[3]), (forearm[3], forearm[4])]
    edges += [(wrist, forearm[0]), (forearm[0], forearm[1]), (forearm[1], forearm[2])]
    xr = FORE_HALF
    for y, r, reach in ((362, 9.4, 1.0), (338, 9.8, 1.05), (314, 9.4, 1.0), (292, 8.2, 0.85)):
        joints = [Vector((8, y - 4, FORE_BOTTOM - r - 2)),                         # knuckle under the forend
                  Vector((xr + 0.7 * r, y, FORE_BOTTOM + 0.3 * r)),                # round the bottom-right edge
                  Vector((xr + 0.9 * r, y + 1, FORE_BOTTOM + 30 * reach)),            # up the right side
                  Vector((xr - 2, y + 2, FORE_TOP - 2 + 0.3 * r * reach))]           # curling over the top edge
        radii = (r + 1.0, r, r - 0.8, r - 1.4)
        palm_mid = add(Vector((-34, 228, -58)).lerp(joints[0], 0.55) + Vector((0, 0, -6)), radii[0] + 4.5)
        edges.append((wrist, palm_mid))
        prev, last = palm_mid, None
        for j, rr in zip(joints, radii):
            if last is not None:
                mid = add(last[0].lerp(j, 0.5), (last[1] + rr) / 2 * 0.84)
                edges.append((prev, mid)); prev = mid
            i = add(j, rr)
            edges.append((prev, i)); prev = i
            last = (j, rr)
        out = Vector((joints[3].x, 0, joints[3].z - (FORE_BOTTOM + FORE_TOP) / 2))
        nails.append((prev, out.normalized(), (joints[3] - joints[2]).normalized(), radii[3]))
    thumb = [((-28, 262, -26), 14.0), ((-FORE_HALF - 10, 290, 4), 12.0), ((-FORE_HALF - 9, 322, 24), 10.5),
             ((-FORE_HALF - 7, 350, 36), 9.0)]
    prev = wrist
    for p, rr in thumb:
        i = add(p, rr)
        edges.append((prev, i)); prev = i
    nails.append((prev, Vector((-1, 0, 0.3)).normalized(),
                  (Vector(thumb[3][0]) - Vector(thumb[2][0])).normalized(), 9.0))
    return pts, rad, edges, nails


def skin_material():
    m = bpy.data.materials.new("Skin")
    m.use_nodes = True
    nt = m.node_tree
    b = nt.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (0.56, 0.36, 0.27, 1)
    b.inputs["Roughness"].default_value = 0.52
    for name, val in (("Subsurface Weight", 0.8), ("Subsurface Scale", mm(1.2)), ("Coat Weight", 0.05),
                      ("Coat Roughness", 0.35), ("Specular IOR Level", 0.45)):
        if name in b.inputs:
            b.inputs[name].default_value = val
    if "Subsurface Radius" in b.inputs:
        b.inputs["Subsurface Radius"].default_value = (1.0, 0.35, 0.18)
    tc = nt.nodes.new("ShaderNodeTexCoord")
    # colour: blotchy variation plus redder, darker creases and knuckles (curvature)
    blot = nt.nodes.new("ShaderNodeTexNoise"); blot.inputs["Scale"].default_value = 60.0
    nt.links.new(tc.outputs["Object"], blot.inputs["Vector"])
    geo = nt.nodes.new("ShaderNodeNewGeometry")
    curv = nt.nodes.new("ShaderNodeMapRange")
    curv.inputs["From Min"].default_value = 0.47; curv.inputs["From Max"].default_value = 0.53
    nt.links.new(geo.outputs["Pointiness"], curv.inputs["Value"])
    mix1 = nt.nodes.new("ShaderNodeMix"); mix1.data_type = "RGBA"
    mix1.inputs[6].default_value = (0.5, 0.31, 0.24, 1); mix1.inputs[7].default_value = (0.6, 0.4, 0.3, 1)
    nt.links.new(blot.outputs["Fac"], mix1.inputs["Factor"])
    mix2 = nt.nodes.new("ShaderNodeMix"); mix2.data_type = "RGBA"
    mix2.inputs[7].default_value = (0.62, 0.3, 0.24, 1)
    nt.links.new(mix1.outputs[2], mix2.inputs[6])
    inv = nt.nodes.new("ShaderNodeMath"); inv.operation = "SUBTRACT"; inv.inputs[0].default_value = 1.0
    nt.links.new(curv.outputs["Result"], inv.inputs[1])
    nt.links.new(inv.outputs["Value"], mix2.inputs["Factor"])
    nt.links.new(mix2.outputs[2], b.inputs["Base Color"])
    # bump: pores (fine voronoi), fine wrinkles (stretched noise), all subtle
    pores = nt.nodes.new("ShaderNodeTexVoronoi"); pores.inputs["Scale"].default_value = 1400.0
    nt.links.new(tc.outputs["Object"], pores.inputs["Vector"])
    wr_map = nt.nodes.new("ShaderNodeMapping"); wr_map.inputs["Scale"].default_value = (1.0, 9.0, 1.0)
    nt.links.new(tc.outputs["Object"], wr_map.inputs["Vector"])
    wr = nt.nodes.new("ShaderNodeTexNoise"); wr.inputs["Scale"].default_value = 140.0
    wr.inputs["Detail"].default_value = 8.0
    nt.links.new(wr_map.outputs["Vector"], wr.inputs["Vector"])
    add = nt.nodes.new("ShaderNodeMath"); add.operation = "ADD"
    nt.links.new(pores.outputs["Distance"], add.inputs[0])
    nt.links.new(wr.outputs["Fac"], add.inputs[1])
    bump = nt.nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.22; bump.inputs["Distance"].default_value = mm(0.15)
    nt.links.new(add.outputs["Value"], bump.inputs["Height"])
    nt.links.new(bump.outputs["Normal"], b.inputs["Normal"])
    return m


def nail_material():
    m = bpy.data.materials.new("Nail")
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (0.58, 0.42, 0.38, 1)
    b.inputs["Roughness"].default_value = 0.22
    for name, val in (("Subsurface Weight", 0.4), ("Subsurface Scale", mm(1.0)), ("Coat Weight", 0.6)):
        if name in b.inputs:
            b.inputs[name].default_value = val
    return m


def fabric_material():
    m = bpy.data.materials.new("Sleeve")
    m.use_nodes = True
    nt = m.node_tree
    b = nt.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (0.018, 0.02, 0.018, 1)
    b.inputs["Roughness"].default_value = 0.9
    if "Sheen Weight" in b.inputs:
        b.inputs["Sheen Weight"].default_value = 0.15
    tc = nt.nodes.new("ShaderNodeTexCoord")
    wave = nt.nodes.new("ShaderNodeTexWave"); wave.inputs["Scale"].default_value = 300.0
    nt.links.new(tc.outputs["Object"], wave.inputs["Vector"])
    bump = nt.nodes.new("ShaderNodeBump"); bump.inputs["Strength"].default_value = 0.15
    nt.links.new(wave.outputs["Fac"], bump.inputs["Height"])
    nt.links.new(bump.outputs["Normal"], b.inputs["Normal"])
    return m



SLEEVE_R = ((46, -290, -108), (95, -700, -230))
SLEEVE_L = ((-46, 196, -76), (-120, -60, -200), (-160, -260, -150), (-178, -540, -60))


def build_hand_mesh(skeleton, name, sleeve, materials, levels=1, detail=True):
    """One hand with its nails and sleeve, modifiers applied and joined into a single mesh object (model units).
    materials: (skin, nail, fabric)."""
    skin_m, nail_m, fab_m = materials
    pts, rad, edges, nails = skeleton()
    me = bpy.data.meshes.new(name)
    me.from_pydata([mm(*p) for p in pts], edges, [])
    o = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(o)
    sk = o.modifiers.new("Skin", "SKIN")
    sk.use_smooth_shade = True
    for v, r in zip(me.skin_vertices[0].data, rad):
        v.radius = (mm(r), mm(r))
    me.skin_vertices[0].data[0].use_root = True
    sub = o.modifiers.new("Subdivision", "SUBSURF"); sub.levels = levels; sub.render_levels = levels + 1
    o.data.materials.append(skin_m)
    parts = [o]
    for idx, out, along, r in nails:
        tip = Vector(pts[idx])
        side = along.cross(out).normalized()
        out = side.cross(along).normalized()
        c = tip + out * (r * 0.86) - along * (r * 0.3)
        bpy.ops.mesh.primitive_uv_sphere_add(segments=14 if not detail else 20, ring_count=8, radius=1.0)
        n = bpy.context.object
        n.matrix_world = Matrix.Translation(Vector(mm(*c))) @ Matrix((
            (side.x, along.x, out.x, 0), (side.y, along.y, out.y, 0), (side.z, along.z, out.z, 0), (0, 0, 0, 1)))\
            @ Matrix.Diagonal((mm(r * 0.55), mm(r * 0.75), mm(r * 0.12), 1))
        n.data.materials.append(nail_m)
        parts.append(n)
    chain = [Vector(mm(*p)) for p in sleeve]
    for k in range(len(chain) - 1):
        a, b2 = chain[k], chain[k + 1]
        d = b2 - a
        bpy.ops.mesh.primitive_cylinder_add(vertices=32, radius=1.0, depth=1.0, end_fill_type="NOTHING")
        s = bpy.context.object
        s.matrix_world = Matrix.Translation((a + b2) / 2) @ Vector((0, 0, 1)).rotation_difference(d).to_matrix()\
            .to_4x4() @ Matrix.Diagonal((mm(44), mm(44), d.length, 1))
        s.data.materials.append(fab_m)
        parts.append(s)
        if k > 0:
            bpy.ops.mesh.primitive_uv_sphere_add(segments=32, ring_count=16, radius=mm(44), location=a)
            bpy.context.object.data.materials.append(fab_m)
            parts.append(bpy.context.object)
    bpy.ops.object.select_all(action="DESELECT")
    for p in parts:
        p.select_set(True)
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.convert(target="MESH")       # applies skin + subdivision
    bpy.ops.object.join()
    o = bpy.context.object
    o.name = name; o.data.name = name
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    for p in o.data.polygons:
        p.use_smooth = True
    return o


def game_materials(prefix=""):
    """Simple materials that survive the glTF export (base colour, roughness)."""
    out = []
    for name, col, rough in (("skin", (0.56, 0.37, 0.28), 0.55), ("nail", (0.62, 0.46, 0.42), 0.3),
                             ("sleeve", (0.02, 0.022, 0.02), 0.92)):
        m = bpy.data.materials.get(prefix + name) or bpy.data.materials.new(prefix + name)
        m.use_nodes = True
        b = m.node_tree.nodes["Principled BSDF"]
        b.inputs["Base Color"].default_value = (*col, 1)
        b.inputs["Roughness"].default_value = rough
        m.diffuse_color = (*col, 1)
        out.append(m)
    return tuple(out)


def mirrored(skeleton):
    """The same pose for the other hand: x flipped (edges and radii unchanged)."""
    def build():
        pts, rad, edges, nails = skeleton()
        flip = lambda v: Vector((-v.x, v.y, v.z))
        return ([flip(p) for p in pts], rad, edges,
                [(i, flip(o), flip(d), r) for i, o, d, r in nails])
    return build


def fist_skeleton():
    return hand_skeleton(trigger=False)


# Where each pose's origin goes (mm, the SPAS-12 frame): the middle of the pistol grip for the right hand and the
# fists, the middle of the pump forend for the left hand. The game places these origins on each gun's grip/forend.
GRIP_CENTRE = (0.0, -158.0, -62.0)
FORE_CENTRE = (0.0, 327.0, (FORE_BOTTOM + FORE_TOP) / 2)
