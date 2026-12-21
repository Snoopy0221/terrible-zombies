"""SPAS-12: a dual-mode combat shotgun (Terrible Zombies), built in Blender from code.

A non-functional exterior display/viewmodel prop after the Franchi SPAS-12 (en.wikipedia.org/wiki/Franchi_SPAS-12):
1041 mm long with the stock out, 21.5" barrel, 8-shell magazine tube. Exterior only: boxy black alloy receiver,
perforated heat shield over the barrel, magazine tube under it ending in a cap, a big ribbed polymer forend
(the pump), polymer pistol grip and trigger guard, the aperture rear sight and the winged front blade, and the
stamped-steel folding stock with the arm hook under the butt. No internal parts.

Gun points +Y, +Z is up. Model units: 1 unit = 250 mm (same scale as the AK-74u, so they sit right side by side).

    Preview / presentation renders and a saved .blend:
    & "C:\\Program Files\\Blender Foundation\\Blender 5.3\\blender.exe" --background --python art/weapons/spas12_model.py -- <out_dir>
    Silhouette check only (fast, flat side and top views):
    ... --python art/weapons/spas12_model.py -- <out_dir> silhouette

Separate parts for the game: Pump (the forend, slides back along -Y to rack), Muzzle (empty at the muzzle).
"""
import bpy, math, os, sys
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)
import acid_spitter_model as asm   # shared helpers: materials, primitive builder, stage, camera

R = math.radians
S = 1.0 / 250.0          # model units per millimetre


def mm(*v):
    """Millimetres -> model units (a number or a tuple)."""
    return tuple(x * S for x in v) if len(v) > 1 else v[0] * S


# palette slot -> (base colour, metallic, roughness, emission strength)
CLASSIC = {
    "name": "Modern Two-Tone",
    "body":    ((0.09, 0.092, 0.095), 0.55, 0.48, 0.0),    # tungsten-grey coated receiver
    "polymer": ((0.014, 0.014, 0.015), 0.0, 0.7, 0.0),     # forend, grip, guard: black matte polymer
    "steel":   ((0.05, 0.051, 0.055), 1.0, 0.32, 0.0),     # barrel, tube, stock: blued steel
    "dark":    ((0.008, 0.008, 0.009), 0.3, 0.75, 0.0),    # holes, ports, bore, grooves
    "metal":   ((0.36, 0.37, 0.39), 1.0, 0.3, 0.0),        # worn edges, pins, buttons, sight insert
    "rubber":  ((0.03, 0.03, 0.032), 0.0, 0.85, 0.0),      # butt pad
}
SLOTS = ("body", "polymer", "steel", "dark", "metal", "rubber")

# key heights and stations (mm)
BORE_Z_MM = 58.0
SIGHT_Z_MM = 104.0         # aperture centre = front blade tip: the sight line
REC_REAR, REC_FRONT = -180.0, 120.0
MUZZLE_Y_MM = 580.0
BUTT_Y_MM = -461.0         # 1041 mm overall
BORE_Z = mm(BORE_Z_MM)
SIGHT_Z = mm(SIGHT_Z_MM)
MUZZLE_LOCAL = Vector((0, mm(MUZZLE_Y_MM), BORE_Z))
PUMP_BACK = 0.0            # how far the forend is pulled back, model units (0.3 = racked)


def make_materials(palette, prefix=""):
    return {k: asm.make_material(f"{prefix}{k}", palette[k]) for k in SLOTS}


def _side(B, name, outline_mm, x0, x1, mat, group=None):
    """A side-profile slab: the (y, z) outline in mm (counter-clockwise seen from +X), from x0 to x1 mm."""
    n = len(outline_mm)
    verts = [(mm(x0), mm(y), mm(z)) for y, z in outline_mm] + [(mm(x1), mm(y), mm(z)) for y, z in outline_mm]
    faces = [tuple(range(n - 1, -1, -1)), tuple(range(n, 2 * n))]
    faces += [(i, n + i, n + (i + 1) % n, (i + 1) % n) for i in range(n)]
    o = B._mesh(name, verts, faces, mat, group)
    return o


def _bevel(o, w_mm, seg=2):
    mod = o.modifiers.new("Bevel", "BEVEL")
    mod.width = mm(w_mm); mod.segments = seg; mod.limit_method = "ANGLE"
    return o


def _box(B, c, size, mat, bevel=2.0, rot=(0, 0, 0), group=None):
    """box() in mm."""
    return B.box(mm(*c), mm(*size), mat, bevel=mm(bevel), rot=rot, group=group)


def _cyl(B, c, r, d, mat, axis="Y", v=24, r2=None, group=None, bevel=0.0):
    return B.cyl(mm(*c), mm(r), mm(d), mat, axis=axis, v=v, r2=None if r2 is None else mm(r2), group=group,
                 bevel=mm(bevel))


def _bar(B, a, b, w, t, mat, group=None):
    """A flat bar of width w (X) and thickness t from side point a=(y, z) to b, all mm."""
    (y0, z0), (y1, z1) = a, b
    d = Vector((0, y1 - y0, z1 - z0))
    n = Vector((0, -d.z, d.y)).normalized() * (t / 2)
    outline = [(y0 + n.y, z0 + n.z), (y0 - n.y, z0 - n.z), (y1 - n.y, z1 - n.z), (y1 + n.y, z1 + n.z)]
    if (outline[1][0] - outline[0][0]) * (outline[2][1] - outline[0][1]) \
            - (outline[2][0] - outline[0][0]) * (outline[1][1] - outline[0][1]) < 0:
        outline.reverse()
    return _side(B, "Bar", outline, -w / 2, w / 2, mat, group)


def _ring_mm(B, c, r_out, r_in, depth, mat, axis="Y", v=32, group=None):
    """A short tube (ring) in mm: outer radius, inner radius, depth along the axis."""
    import bmesh
    bm = bmesh.new()
    rings = []
    for d in (-depth / 2, depth / 2):
        for r in (r_out, r_in):
            loop = []
            for k in range(v):
                a = math.tau * k / v
                p = {"Y": (math.cos(a) * r, d, math.sin(a) * r), "X": (d, math.cos(a) * r, math.sin(a) * r)}[axis]
                loop.append(bm.verts.new(mm(*(Vector(p) + Vector(c)))))
            rings.append(loop)
    of, inf, ob, inb = rings
    for k in range(v):
        j = (k + 1) % v
        bm.faces.new((of[k], of[j], ob[j], ob[k]))          # outer wall
        bm.faces.new((inf[k], inb[k], inb[j], inf[j]))      # inner wall
        bm.faces.new((of[k], inf[k], inf[j], of[j]))        # front face
        bm.faces.new((ob[k], ob[j], inb[j], inb[k]))        # back face
    me = bpy.data.meshes.new("Ring")
    bm.to_mesh(me); bm.free()
    o = bpy.data.objects.new("Ring", me)
    bpy.context.scene.collection.objects.link(o)
    for p in me.polygons:
        p.use_smooth = True
    return B._add(o, mat, group)


def _build_raw(palette=CLASSIC, prefix="", location=(0, 0, 0), seed=12):
    """All the separate pieces, each tagged with its visual component."""
    mats = make_materials(palette, prefix)
    B = asm._Builder(mats, seed)
    parts = {}                       # object -> component name (for the presentation collections)

    def tag(o, comp):
        parts[o] = comp
        return o

    # ------------------------------------------------------------------ receiver
    # Boxy alloy receiver: flat top with a low rear hump for the aperture sight, square front, the trigger
    # housing hanging under the rear half.
    rec = _side(B, "Receiver", [(REC_REAR, 6), (REC_FRONT, 6), (REC_FRONT, 74), (REC_FRONT - 8, 82),
                                (-120, 82), (-150, 88), (REC_REAR + 6, 88), (REC_REAR, 80)],
                -22, 22, "body")
    _bevel(rec, 4.0, 3); tag(rec, "Receiver")
    tag(_side(B, "TriggerHousing", [(-175, -34), (-30, -34), (-15, -10), (-15, 7), (-175, 7)],
              -17, 17, "body"), "Receiver")
    _bevel(B.objs[-1][0], 3.0)
    # receiver side flats and a raised reinforcing panel on each side
    for s in (-1, 1):
        tag(_box(B, (s * 22.6, -35, 44), (1.2, 230, 46), "body", bevel=0.6), "Receiver")
        # panel lines (machined steps)
        tag(_box(B, (s * 23.0, -35, 68), (0.8, 236, 1.4), "dark", bevel=0.0), "Receiver")
        tag(_box(B, (s * 23.0, -35, 20), (0.8, 236, 1.4), "dark", bevel=0.0), "Receiver")
        # cross pins through the trigger housing
        for y in (-150, -55):
            tag(_cyl(B, (s * 17.4, y, -14), 2.6, 1.2, "metal", axis="X", v=12), "Receiver")
    # right side: ejection port with the bolt face and the charging handle
    tag(_box(B, (23.2, 20, 50), (1.0, 92, 26), "dark", bevel=0.0), "Receiver")
    tag(_box(B, (22.4, 22, 50), (1.0, 70, 16), "steel", bevel=0.0), "Receiver")       # bolt seen in the port
    tag(_cyl(B, (30, 55, 50), 4.5, 14, "steel", axis="X", v=14, bevel=0.8), "Receiver")  # charging handle
    tag(_cyl(B, (37.5, 55, 50), 6.0, 4, "steel", axis="X", v=16, bevel=1.0), "Receiver")
    # underside loading port, just ahead of the trigger housing
    tag(_box(B, (0, 50, 5.4), (30, 120, 1.2), "dark", bevel=0.0), "Receiver")
    # left side: the large bolt release button and the markings
    tag(_cyl(B, (-24.2, -8, 30), 6.5, 3, "metal", axis="X", v=20, bevel=0.8), "Receiver")
    tag(_box(B, (-23.4, -8, 30), (1.0, 20, 20), "body", bevel=0.4), "Receiver")
    # top: the low rib along the receiver
    tag(_box(B, (0, -20, 84), (10, 240, 5), "body", bevel=1.2), "Receiver")
    # modern touch: a low top rail ahead of the rear sight, under the sight line (exterior only)
    tag(_box(B, (0, -20, 88.5), (14, 196, 4), "body", bevel=1.0), "Receiver")
    for k in range(14):
        tag(_box(B, (0, -110 + k * 14, 92), (18, 8, 5), "body", bevel=0.8), "Receiver")

    # rear aperture sight: a round ring standing on a base between two protective ears
    tag(_box(B, (0, -150, 92), (30, 26, 10), "body", bevel=2.0), "Sights")
    tag(_ring_mm(B, (0, -150, SIGHT_Z_MM), 7.5, 3.2, 5.0, "steel", v=28), "Sights")
    tag(_box(B, (0, -150, 96.5), (5, 5, 3), "steel", bevel=0.6), "Sights")              # ring stem
    for s in (-1, 1):                                                                   # protective ears
        tag(_side(B, "Ear", [(-163, 88), (-137, 88), (-139, 112), (-145, 116), (-161, 112)],
                  s * 12.5 - 2.5, s * 12.5 + 2.5, "body"), "Sights")
        _bevel(B.objs[-1][0], 1.2)

    # ------------------------------------------------------------------ barrel, heat shield, tube
    tag(_cyl(B, (0, (REC_FRONT + MUZZLE_Y_MM) / 2, BORE_Z_MM), 11.0, MUZZLE_Y_MM - REC_FRONT, "steel",
             v=28), "Barrel")
    tag(_ring_mm(B, (0, MUZZLE_Y_MM - 6, BORE_Z_MM), 12.5, 9.2, 12, "steel", v=28), "Barrel")  # threaded muzzle
    tag(_cyl(B, (0, MUZZLE_Y_MM + 0.2, BORE_Z_MM), 9.2, 0.6, "dark", v=24), "Barrel")      # bore
    # barrel collar where it meets the receiver
    tag(_cyl(B, (0, REC_FRONT + 8, BORE_Z_MM), 16, 16, "body", v=28, bevel=1.5), "Barrel")
    # perforated heat shield: a shell over the barrel with rows of round holes
    hs0, hs1 = REC_FRONT + 16, 498.0
    tag(_cyl(B, (0, (hs0 + hs1) / 2, BORE_Z_MM), 17.0, hs1 - hs0, "steel", v=32), "HeatShield")
    tag(_ring_mm(B, (0, hs0 + 3, BORE_Z_MM), 18.5, 11, 6, "steel", v=32), "HeatShield")   # rolled ends
    tag(_ring_mm(B, (0, hs1 - 3, BORE_Z_MM), 18.5, 11, 6, "steel", v=32), "HeatShield")
    n_holes = 11
    for k in range(n_holes):
        y = hs0 + 26 + k * (hs1 - hs0 - 52) / (n_holes - 1)
        for a_deg in (90, 45, 135, 0, 180):          # top, upper sides, sides
            if a_deg in (0, 180) and k % 2:          # side rows are staggered
                continue
            if a_deg in (45, 135) and not k % 2:
                continue
            a = R(a_deg)
            d = Vector((math.cos(a), 0, math.sin(a)))
            c = Vector((0, y, BORE_Z_MM)) + d * 16.85
            hole = B.cyl_dir(mm(*c), d, mm(5.2 if a_deg == 90 else 4.6), mm(0.8), "dark", v=16)
            tag(hole, "HeatShield")
    # magazine tube under the barrel, with the end cap and the barrel band
    tube_z = BORE_Z_MM - 11 - 16
    tag(_cyl(B, (0, (REC_FRONT + 548) / 2, tube_z), 14.0, 548 - REC_FRONT, "steel", v=28), "MagazineTube")
    tag(_cyl(B, (0, 556, tube_z), 15.5, 16, "steel", v=28, bevel=2.0), "MagazineTube")       # cap
    for k in range(10):                                                                       # cap knurling
        a = math.tau * k / 10
        tag(_box(B, (math.cos(a) * 15.6, 556, tube_z + math.sin(a) * 15.6), (1.6, 12, 1.6), "dark",
                 bevel=0.0, rot=(0, -a, 0)), "MagazineTube")
    tag(_cyl(B, (0, 565, tube_z), 4, 3, "steel", v=14), "MagazineTube")                      # sling loop pin
    band = _side(B, "Band", [(520, tube_z - 17), (538, tube_z - 17), (538, BORE_Z_MM + 13),
                             (520, BORE_Z_MM + 13)], -12, 12, "body")
    _bevel(band, 3.0, 3); tag(band, "Barrel")

    # front sight: a ramp base on the barrel with a blade between two protective wings
    fy = 560.0
    tag(_side(B, "FrontBase", [(fy - 22, BORE_Z_MM + 8), (fy + 14, BORE_Z_MM + 8), (fy + 14, BORE_Z_MM + 20),
                               (fy - 8, BORE_Z_MM + 20)], -7, 7, "body"), "Sights")
    _bevel(B.objs[-1][0], 1.2)
    tag(_side(B, "FrontBlade", [(fy - 6, BORE_Z_MM + 19), (fy + 6, BORE_Z_MM + 19), (fy + 3, SIGHT_Z_MM),
                                (fy - 2, SIGHT_Z_MM)], -1.4, 1.4, "steel"), "Sights")
    for s in (-1, 1):
        tag(_side(B, "Wing", [(fy - 10, BORE_Z_MM + 16), (fy + 12, BORE_Z_MM + 16), (fy + 10, SIGHT_Z_MM + 3),
                              (fy - 6, SIGHT_Z_MM + 3)], s * 9 - 1.6, s * 9 + 1.6, "body"), "Sights")
        _bevel(B.objs[-1][0], 0.8)

    # ------------------------------------------------------------------ forend (the pump)
    py = -PUMP_BACK / S
    f0, f1 = 150.0 + py, 410.0 + py
    fz0, fz1 = tube_z - 30, BORE_Z_MM - 2
    fore = _side(B, "Forend", [(f0, fz0 + 8), (f0 + 10, fz0), (f1 - 22, fz0), (f1, fz0 + 14), (f1, fz1 - 6),
                               (f1 - 8, fz1), (f0 + 6, fz1), (f0, fz1 - 8)], -29, 29, "polymer", group="pump")
    _bevel(fore, 7.0, 4); tag(fore, "Forend")
    for s in (-1, 1):
        for k in range(5):                    # deep horizontal grip grooves along each side
            z = fz0 + 12 + k * 8.5
            tag(_box(B, (s * 29.4, (f0 + f1) / 2 + 6, z), (1.2, f1 - f0 - 46, 3.2), "dark", bevel=0.0,
                     group="pump"), "Forend")
        # front finger stop
        tag(_box(B, (s * 27, f1 - 12, fz0 + 18), (6, 10, 30), "polymer", bevel=2.5, group="pump"), "Forend")
    for k in range(9):                        # cross ribs underneath
        tag(_box(B, (0, f0 + 32 + k * 24, fz0 - 0.6), (40, 6, 2.4), "polymer", bevel=1.0, group="pump"),
            "Forend")
    # mode-select button under the forend's front
    tag(_box(B, (0, f1 - 18, fz0 + 0.4), (14, 10, 3), "metal", bevel=1.0, group="pump"), "Forend")

    # ------------------------------------------------------------------ grip, guard, trigger
    grip = _side(B, "Grip", [(-176, -30), (-126, -30), (-134, -58), (-156, -116), (-164, -128),
                             (-198, -124), (-200, -110), (-180, -56)], -15, 15, "polymer")
    _bevel(grip, 6.0, 4); tag(grip, "Grip")
    tag(_box(B, (0, -180, -127.5), (28, 36, 3), "polymer", bevel=1.2, rot=(R(-6), 0, 0)), "Grip")  # cap
    # trigger guard: a large polymer loop, with the push-through safety at its front
    for a, b in (((-122, -34), (-118, -76)), ((-118, -76), (-46, -76)), ((-46, -76), (-34, -60)),
                 ((-34, -60), (-34, -34))):
        tag(_bar(B, a, b, 12, 7, "polymer"), "Grip")
    tag(_cyl(B, (0, -40, -22), 4.2, 40, "metal", axis="X", v=14, bevel=0.6), "Grip")          # safety button
    trig = _side(B, "Trigger", [(-82, -36), (-74, -36), (-78, -52), (-86, -66), (-92, -64), (-86, -50)],
                 -3.5, 3.5, "metal")
    _bevel(trig, 1.0); tag(trig, "Grip")

    # ------------------------------------------------------------------ folding stock (stamped steel)
    hinge = Vector((0, REC_REAR - 8, 70))
    stock = []
    # hinge block on the receiver's rear
    tag(_box(B, (0, REC_REAR - 6, 60), (40, 14, 52), "body", bevel=3), "Stock")
    tag(_cyl(B, (0, REC_REAR - 8, 70), 6, 46, "metal", axis="X", v=16, bevel=0.8), "Stock")
    bp = BUTT_Y_MM + 10                       # front of the butt pad
    # top arm: a U-channel (two side walls + top) running back to the butt plate
    for s in (-1, 1):
        stock.append(_bar(B, (REC_REAR - 8, 70), (bp, 72), 2.2, 14, "steel"))
        stock[-1].location.x = mm(s * 12)
    stock.append(_bar(B, (REC_REAR - 8, 77.5), (bp, 79.5), 26, 2.2, "steel"))
    # lower arm: from the receiver's lower rear corner back to the butt plate's foot (a closed frame)
    for s in (-1, 1):
        stock.append(_bar(B, (REC_REAR - 4, 2), (bp, -52), 2.2, 13, "steel"))
        stock[-1].location.x = mm(s * 11)
    stock.append(_bar(B, (REC_REAR - 4, -4.5), (bp, -58.5), 24, 2.2, "steel"))
    # butt plate and rubber pad
    plate = _side(B, "ButtPlate", [(bp - 6, -78), (bp, -78), (bp + 4, 90), (bp - 2, 96), (bp - 6, 90)],
                  -23, 23, "steel")
    _bevel(plate, 3.0, 3); stock.append(plate)
    pad = _side(B, "ButtPad", [(BUTT_Y_MM, -76), (bp - 6, -78), (bp - 6, 92), (BUTT_Y_MM + 2, 88)],
                -22, 22, "rubber")
    _bevel(pad, 5.0, 3); stock.append(pad)
    for k in range(6):
        stock.append(_box(B, (0, BUTT_Y_MM - 0.4, -60 + k * 28), (38, 1.2, 4), "dark", bevel=0.0))
    # the arm hook: hangs under the butt and curves forward, pivoting on a knurled boss
    stock.append(_cyl(B, (0, bp + 14, -80), 9, 26, "steel", axis="Z", v=20, bevel=1.5))
    hook = [(bp + 14, -88), (bp + 12, -112), (bp + 26, -132), (bp + 58, -136), (bp + 92, -124),
            (bp + 104, -108)]
    for a, b in zip(hook, hook[1:]):
        stock.append(_bar(B, a, b, 16, 9, "steel"))
    stock.append(_cyl(B, (0, bp + 104, -108), 6.5, 16, "steel", axis="X", v=16))
    for o in stock:
        if o.modifiers.get("Bevel") is None:
            _bevel(o, 0.8, 1)
        tag(o, "Stock")
    # sling swivel on the lower stock arm
    tag(_ring_mm(B, (0, -300, -28), 8, 5.5, 3, "steel", axis="X", v=20), "Stock")

    # ------------------------------------------------------------------ markings (left side)
    for text, size, y, z in (("SPAS 12", 11.0, 30, 50),):
        cu = bpy.data.curves.new("Mark", "FONT")
        cu.body = text
        cu.size = mm(size)
        cu.extrude = mm(0.25)
        cu.align_x = "CENTER"; cu.align_y = "CENTER"
        t = bpy.data.objects.new("Mark", cu)
        bpy.context.scene.collection.objects.link(t)
        t.location = mm(-23.4, y, z)
        t.rotation_euler = (R(90), 0, R(-90))
        t.data.materials.append(mats["metal"])
        bpy.ops.object.select_all(action="DESELECT")
        bpy.context.view_layer.objects.active = t
        t.select_set(True)
        bpy.ops.object.convert(target="MESH")
        B.objs.append((t, "metal"))
        tag(t, "Receiver")

    return B, parts, location


def assemble(B, location):
    """Join the parts by material for the game (fewer draw calls); the forend stays its own Pump part."""
    groups = {}
    for o, g in B.objs:
        groups.setdefault("Pump" if g == "pump" else g, []).append(o)
    root = bpy.data.objects.new("SPAS12", None)
    bpy.context.scene.collection.objects.link(root)
    names = {"body": "Receiver", "polymer": "Polymer", "steel": "Steel", "dark": "Detail", "metal": "Metal",
             "rubber": "Pad"}
    for g, objs in groups.items():
        part = asm._join(objs, names.get(g, g), Vector((0, 0, 0)))
        part.parent = root
    muzzle = bpy.data.objects.new("Muzzle", None)
    bpy.context.scene.collection.objects.link(muzzle)
    muzzle.location = MUZZLE_LOCAL
    muzzle.parent = root
    root.location = location
    return {"root": root, "muzzle": muzzle}


def build_gun(palette=CLASSIC, prefix="", location=(0, 0, 0), hands=False):
    """For the game export: the gun joined into parts under one root. hands=True adds both hands (HandR on the
    grip, HandL on the Pump) for renders; the game puts its own (fp_hands.glb, coloured per character)."""
    B, _parts, loc = _build_raw(palette, prefix, location)
    gun = assemble(B, loc)
    if hands:
        import spas12_hands as sh
        mats = sh.game_materials(prefix)
        right = sh.build_hand_mesh(sh.hand_skeleton, "HandR", sh.SLEEVE_R, mats)
        right.parent = gun["root"]
        left = sh.build_hand_mesh(sh.left_hand_skeleton, "HandL", sh.SLEEVE_L, mats)
        left.parent = next(o for o in gun["root"].children if o.name == "Pump")
    return gun


def reset_scene():
    asm.reset_scene()


def triangle_count(gun):
    return sum(len(p.vertices) - 2 for o in gun["root"].children if o.type == "MESH" for p in o.data.polygons)


# ====================================================================== presentation scene
def organise(parts):
    """Presentation: one joined, named object per visual component, each in a logical collection."""
    by_comp = {}
    for o, comp in parts.items():
        by_comp.setdefault(comp, []).append(o)
    top = bpy.data.collections.new("SPAS-12")
    bpy.context.scene.collection.children.link(top)
    layout = {"Receiver group": ("Receiver", "Grip", "Sights"),
              "Barrel group": ("Barrel", "HeatShield", "MagazineTube", "Forend"),
              "Stock group": ("Stock",)}
    root = bpy.data.objects.new("SPAS12_Root", None)
    top.objects.link(root)
    for cname, comps in layout.items():
        col = bpy.data.collections.new(cname)
        top.children.link(col)
        for comp in comps:
            objs = by_comp.get(comp)
            if not objs:
                continue
            o = asm._join(objs, f"SPAS12_{comp}", Vector((0, 0, 0)))
            for c in o.users_collection:
                c.objects.unlink(o)
            col.objects.link(o)
            o.parent = root
            for p in o.data.polygons:
                p.use_smooth = True
            mod = o.modifiers.new("WeightedNormals", "WEIGHTED_NORMAL")   # crisp flats, soft bevels
            mod.keep_sharp = True
    return root


def add_surface_wear(mats):
    """Procedural roughness variation, fine noise bump and subtle edge wear for every material."""
    for key, m in mats.items():
        nt = m.node_tree
        bsdf = nt.nodes["Principled BSDF"]
        base_rough = bsdf.inputs["Roughness"].default_value
        base_col = tuple(bsdf.inputs["Base Color"].default_value)
        tc = nt.nodes.new("ShaderNodeTexCoord")
        # roughness variation: large soft noise
        noise = nt.nodes.new("ShaderNodeTexNoise")
        noise.inputs["Scale"].default_value = 18.0
        noise.inputs["Detail"].default_value = 6.0
        nt.links.new(tc.outputs["Object"], noise.inputs["Vector"])
        ramp = nt.nodes.new("ShaderNodeMapRange")
        ramp.inputs["To Min"].default_value = base_rough * 0.82
        ramp.inputs["To Max"].default_value = min(base_rough * 1.2, 1.0)
        nt.links.new(noise.outputs["Fac"], ramp.inputs["Value"])
        nt.links.new(ramp.outputs["Result"], bsdf.inputs["Roughness"])
        # micro surface: fine noise bump (stipple on polymer, faint brushing on metal)
        fine = nt.nodes.new("ShaderNodeTexNoise")
        fine.inputs["Scale"].default_value = 900.0 if key in ("polymer", "rubber") else 260.0
        if key in ("steel", "body"):
            mapping = nt.nodes.new("ShaderNodeMapping")     # stretch along the gun: a brushed look
            mapping.inputs["Scale"].default_value = (6.0, 0.15, 6.0)
            nt.links.new(tc.outputs["Object"], mapping.inputs["Vector"])
            nt.links.new(mapping.outputs["Vector"], fine.inputs["Vector"])
        else:
            nt.links.new(tc.outputs["Object"], fine.inputs["Vector"])
        bump = nt.nodes.new("ShaderNodeBump")
        bump.inputs["Strength"].default_value = 0.12 if key in ("polymer", "rubber") else 0.05
        bump.inputs["Distance"].default_value = 0.002
        nt.links.new(fine.outputs["Fac"], bump.inputs["Height"])
        nt.links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
        # edge wear on the metal finishes: bevelled edges show a little bare metal
        if key in ("body", "steel"):
            geo = nt.nodes.new("ShaderNodeNewGeometry")
            edge = nt.nodes.new("ShaderNodeMapRange")
            edge.inputs["From Min"].default_value = 0.55
            edge.inputs["From Max"].default_value = 0.75
            nt.links.new(geo.outputs["Pointiness"], edge.inputs["Value"])
            mix = nt.nodes.new("ShaderNodeMix")
            mix.data_type = "RGBA"
            mix.inputs[6].default_value = base_col
            mix.inputs[7].default_value = (0.22, 0.22, 0.23, 1.0)
            wear = nt.nodes.new("ShaderNodeMath")
            wear.operation = "MULTIPLY"
            wear.inputs[1].default_value = 0.35
            nt.links.new(edge.outputs["Result"], wear.inputs[0])
            nt.links.new(wear.outputs["Value"], mix.inputs["Factor"])
            nt.links.new(mix.outputs[2], bsdf.inputs["Base Color"])


def studio(res=(1600, 900)):
    """Neutral studio: soft key, fill and rim area lights, a seamless floor that catches the shadow."""
    scene = bpy.context.scene
    world = bpy.data.worlds.new("Studio"); scene.world = world; world.use_nodes = True
    bg = world.node_tree.nodes["Background"]
    bg.inputs["Color"].default_value = (0.42, 0.43, 0.45, 1); bg.inputs["Strength"].default_value = 0.35
    lights = bpy.data.collections.new("Lighting")
    scene.collection.children.link(lights)
    for name, loc, energy, size in (("Key", (2.5, -2.0, 3.2), 380, 3.0), ("Fill", (-3.0, 1.0, 1.6), 110, 4.0),
                                    ("Rim", (-0.5, 3.6, 2.2), 380, 2.0), ("Top", (0, 0, 4.0), 140, 5.0)):
        ld = bpy.data.lights.new(name, "AREA"); ld.energy = energy; ld.size = size
        lo = bpy.data.objects.new(name, ld); lo.location = loc
        lo.rotation_euler = (Vector((0, 0.1, 0)) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        lights.objects.link(lo)
    # seamless floor: a plane bent up behind the gun
    bpy.ops.mesh.primitive_plane_add(size=20, location=(0, 0, -0.62))
    floor = bpy.context.object; floor.name = "Studio_Floor"
    fm = bpy.data.materials.new("StudioFloor"); fm.use_nodes = True
    b = fm.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (0.5, 0.5, 0.52, 1); b.inputs["Roughness"].default_value = 0.8
    floor.data.materials.append(fm)
    for c in floor.users_collection:
        c.objects.unlink(floor)
    lights.objects.link(floor)
    engines = {e.identifier for e in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items}
    scene.render.engine = "BLENDER_EEVEE_NEXT" if "BLENDER_EEVEE_NEXT" in engines else "BLENDER_EEVEE"
    ee = scene.eevee
    for attr, val in (("use_raytracing", True), ("use_shadows", True), ("taa_render_samples", 64)):
        if hasattr(ee, attr):
            setattr(ee, attr, val)
    scene.view_settings.view_transform = "AgX" if "AgX" in [i.identifier for i in
        type(scene.view_settings).bl_rna.properties["view_transform"].enum_items] else "Filmic"
    scene.view_settings.look = "None"
    scene.render.resolution_x, scene.render.resolution_y = res
    return scene


CAMERAS = (   # name, location, target, lens
    ("Cam_Side",          (9.0, 0.24, 0.05), (0, 0.24, 0.05), 55),
    ("Cam_ThreeQuarter",  (3.3, -2.7, 1.25), (0, -0.05, 0.05), 42),
    ("Cam_FrontThreeQ",   (2.6, 3.9, 0.85), (0, 0.4, 0.1), 42),
    ("Cam_Detail",        (-1.45, -1.05, 0.7), (0, -0.35, 0.22), 55),
)


def add_cameras():
    cams = bpy.data.collections.new("Cameras")
    bpy.context.scene.collection.children.link(cams)
    out = {}
    for name, loc, target, lens in CAMERAS:
        cd = bpy.data.cameras.new(name); cd.lens = lens
        cd.dof.use_dof = name == "Cam_Detail"
        if cd.dof.use_dof:
            cd.dof.focus_distance = (Vector(target) - Vector(loc)).length
            cd.dof.aperture_fstop = 2.8
        cam = bpy.data.objects.new(name, cd)
        cam.location = loc
        cam.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        cams.objects.link(cam)
        out[name] = cam
    return out


def presentation(out):
    reset_scene()
    B, parts, _loc = _build_raw()
    mats = B.mats
    organise(parts)
    add_surface_wear(mats)
    scene = studio()
    cams = add_cameras()
    for name, file in (("Cam_Side", "SPAS12_side.png"), ("Cam_ThreeQuarter", "SPAS12_three_quarter.png"),
                       ("Cam_FrontThreeQ", "SPAS12_front_three_quarter.png"),
                       ("Cam_Detail", "SPAS12_detail_receiver.png")):
        scene.camera = cams[name]
        scene.render.filepath = os.path.join(out, file)
        bpy.ops.render.render(write_still=True)
    scene.camera = cams["Cam_ThreeQuarter"]
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(out, "SPAS12.blend"))
    tris = sum(len(p.vertices) - 2 for o in bpy.data.objects if o.type == "MESH"
               and o.name.startswith("SPAS12_") for p in o.data.polygons)
    print(f"[SPAS12] presentation -> {out}  triangles={tris}")


def silhouette(out):
    """Flat black-on-white side and top views to check proportions against the reference."""
    reset_scene()
    gun = build_gun(hands=False)
    scene = asm.setup_stage(bg=(1, 1, 1), res=(1600, 700))
    for o in gun["root"].children:
        if o.type == "MESH":
            for slot in o.material_slots:
                slot.material = asm.make_material("Ink", ((0, 0, 0), 0, 1, 0))
    for name, loc, target, up in (("SPAS12_sil_side.png", (6, 0.12, 0.0), (0, 0.12, 0.0), None),
                                  ("SPAS12_sil_top.png", (0, 0.12, 6), (0, 0.12, 0), None)):
        cam = asm.add_camera(loc, target, ortho_scale=4.6)
        if "top" in name:
            cam.rotation_euler = (0, 0, R(-90))
        scene.render.filepath = os.path.join(out, name)
        bpy.ops.render.render(write_still=True)
    print(f"[SPAS12] silhouette -> {out}  triangles={triangle_count(gun)}")


if __name__ == "__main__":
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out = argv[0] if argv else HERE
    os.makedirs(out, exist_ok=True)
    if len(argv) > 1 and argv[1] == "silhouette":
        silhouette(out)
    else:
        presentation(out)
