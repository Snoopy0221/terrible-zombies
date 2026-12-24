"""Export the pistol's right hand to assets/models/weapons/fp_pistol_hand.glb for Godot.

Run headless from the repo root (PowerShell):
    & "C:\\Program Files\\Blender Foundation\\Blender 5.3\\blender.exe" --background --python art/weapons/pistol_hand_model.py

The other hands are made for the SPAS-12's grip (export_hands_glb.py); this one is fitted to the pistol in
scenes/player.tscn: one hand high on the grip, thumb forward along the frame, index finger on the trigger, the
wrist straight behind the gun. Laid out in real millimetres in the pistol's own space (x right, y towards the
muzzle, z up), then exported at the same scale as the other hands (0.68), so one shader suits them all: the game
scales it back up. The mesh's origin is ORIGIN.
"""
import bpy, math, os, sys
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)
import acid_spitter_model as asm
import spas12_hands as sh

REPO = os.path.abspath(os.path.join(HERE, "..", ".."))
OUT = os.path.join(REPO, "assets", "models", "weapons", "fp_pistol_hand.glb")
SCALE = 0.17
ORIGIN = (0.0, -58.0, -75.0)      # the middle of the grip
RAKE = 0.3057                     # the grip's bottom end leans back
HALF = 17.0                       # half the grip's width, panels included
WRIST = Vector((25, -166, -86))
ARM = Vector((0.2, -1.0, -0.36)).normalized()

# Where the blood shows: knuckles and fingertips (mm).
FLUSHED = [(Vector(c), r) for c, r in (
    ((36, -80, -50), 9), ((36, -84, -72), 9), ((36, -90, -91), 9), ((35, -96, -110), 8),
    ((33, -30, -46), 8), ((33, -24, -74), 8), ((33, -30, -93), 8), ((32, -36, -112), 7),
    ((3, 9, -45), 7), ((-27, -45, -30), 9), ((-25, -14, -35), 8),
    ((-24, -36, -76), 7), ((-24, -42, -95), 7), ((-23, -48, -113), 7))]


def front(z):
    return -32 + (z + 75) * RAKE


def rear(z):
    return -84 + (z + 75) * RAKE


def skeleton():
    pts, rad, edges, nails = [], [], [], []

    def add(p, r):
        pts.append(Vector(p)); rad.append(r)
        return len(pts) - 1

    wrist = add(WRIST, 25)
    prev = wrist
    for d, r in ((72, 30), (170, 33), (310, 35)):
        i = add(WRIST + ARM * d, r)
        edges.append((prev, i)); prev = i

    def finger(joints, radii, nail_out, palm, palm_r):
        prev = add(palm, palm_r)
        edges.append((wrist, prev))
        last = None
        for j, r in zip(joints, radii):
            j = Vector(j)
            if last is not None:      # a slimmer middle on each bone, so the knuckles stand out
                mid = add(last[0].lerp(j, 0.5), (last[1] + r) / 2 * 0.92)
                edges.append((prev, mid)); prev = mid
            i = add(j, r)
            edges.append((prev, i)); prev = i
            last = (j, r)
        d = (Vector(joints[-1]) - Vector(joints[-2])).normalized()
        nails.append((prev, Vector(nail_out).normalized(), d, radii[-1]))

    finger(((29, -80, -51), (25, -36, -47), (17, -8, -45), (3, 9, -45)), (11.0, 9.4, 8.6, 7.6), (0.5, 1, 0.1),
           (27, -124, -62), 15)
    for z, r, reach in ((-74, 10.3, 1.0), (-93.5, 9.9, 0.97), (-112, 8.7, 0.85)):
        f, b = front(z), rear(z)
        joints = ((HALF + r + 2, b + 12, z + 2), (HALF + 0.75 * r, f + 0.55 * r, z),
                  (-3, f + r + 1, z - 2), (-(HALF + 0.6 * r), f - 10 * reach, z - 2))
        finger(joints, (r + 2.2, r, r - 0.6, r - 1.3), (-1, 0.15, 0),
               (25, WRIST.y + (b + 12 - WRIST.y) * 0.52, z + 0.35 * (WRIST.z - z)), r + 5)

    # the thumb: from the heel of the hand, the web high behind the grip, forward along the left of the frame
    prev = wrist
    for p, r in (((17, -128, -58), 16.5), ((3, -98, -42), 13.5), ((-17, -80, -37), 12.0), ((-23.5, -62, -35.5), 9.6),
                 ((-27, -45, -34), 10.6), ((-27, -34, -33.5), 9.2), ((-26, -23, -34), 9.2), ((-24.5, -14.5, -35), 6.6)):
        i = add(p, r)
        edges.append((prev, i)); prev = i
    nails.append((prev, Vector((-1, 0.0, 0.35)).normalized(), Vector((0.05, 1, 0.0)).normalized(), 9.2))
    # the heel of the hand against the back of the grip
    heel = add((12, -112, -94), 15)
    edges.append((wrist, heel))
    return pts, rad, edges, nails


def surface(o):
    """The hand's skin as a tree to cast rays at (model units)."""
    me = o.data
    return BVHTree.FromPolygons([v.co.copy() for v in me.vertices], [tuple(p.vertices) for p in me.polygons])


def add_nails(o, nails, pts, nail_m):
    """Fingernails laid on the skin itself: a small patch dropped onto the fingertip, following its curve, a
    little proud of it in the middle and tucked in at the edges."""
    tree = surface(o)
    parts = [o]
    n = 12
    for idx, out, along, r in nails:
        side = along.cross(out).normalized()
        out = side.cross(along).normalized()
        tip = Vector(pts[idx]) + along * (r * 0.05)
        verts, faces, gone = [], [], set()
        for j in range(n + 1):
            for i in range(n + 1):
                u, v = i / n * 2 - 1, j / n * 2 - 1
                # a rounded square, so the nail has straight sides and round ends
                x, y = u * math.sqrt(1 - v * v * 0.42), v * math.sqrt(1 - u * u * 0.42)
                p = tip + side * (x * r * 0.56) + along * (y * r * 0.72)
                edge = max(abs(u), abs(v))
                hit = tree.ray_cast(Vector(sh.mm(*(p + out * r * 2.5))), -out, sh.mm(r * 2.3))
                if hit[0] is None:      # past the edge of the finger: no nail there
                    gone.add(len(verts))
                    hit = (Vector(sh.mm(*p)),)
                verts.append(hit[0] + out * sh.mm(0.5 * (1 - edge ** 4) - 0.25 * edge ** 8))
        for j in range(n):
            for i in range(n):
                a = j * (n + 1) + i
                quad = (a, a + 1, a + n + 2, a + n + 1)
                if not gone.intersection(quad):
                    faces.append(quad)
        me = bpy.data.meshes.new("nail")
        me.from_pydata(verts, [], faces)
        me.materials.append(nail_m)
        q = bpy.data.objects.new("nail", me)
        bpy.context.scene.collection.objects.link(q)
        me.update()
        if me.polygons[len(faces) // 2].normal.dot(out) < 0:
            me.flip_normals()
        for f in me.polygons:
            f.use_smooth = True
        parts.append(q)
    bpy.ops.object.select_all(action="DESELECT")
    for q in parts:
        q.select_set(True)
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.join()


def add_sleeve(o, fab_m, start, length, r):
    """A tube round the forearm with rings all the way up, so it bends with the arm and its folds have a shape."""
    side = ARM.cross(Vector((0, 0, 1))).normalized()
    up = side.cross(ARM)
    rings, around = 44, 32
    verts, faces = [], []
    for j in range(rings + 1):
        c = WRIST + ARM * (start + length * (j / rings) ** 1.4)
        for i in range(around):
            a = math.tau * i / around
            verts.append(Vector(sh.mm(*(c + (side * math.cos(a) + up * math.sin(a)) * r))))
    for j in range(rings):
        for i in range(around):
            k = (i + 1) % around
            faces.append((j * around + i, j * around + k, (j + 1) * around + k, (j + 1) * around + i))
    me = bpy.data.meshes.new("sleeve")
    me.from_pydata(verts, [], faces)
    me.materials.append(fab_m)
    me.update()
    if me.polygons[0].normal.dot(me.polygons[0].center - Vector(sh.mm(*(WRIST + ARM * start)))) < 0:
        me.flip_normals()
    for f in me.polygons:
        f.use_smooth = True
    q = bpy.data.objects.new("sleeve", me)
    bpy.context.scene.collection.objects.link(q)
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    q.select_set(True)
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.join()


def shade(o, flushed):
    """Vertex colours for shaders/fp_arm.gdshader. Red: how open to the light each point is (between the fingers,
    against the gun). Green: 1 less where blood shows, at the knuckles and fingertips."""
    me = o.data
    verts = [v.co.copy() for v in me.vertices]
    faces = [tuple(p.vertices) for p in me.polygons]

    def box(c, half, lean=0.0):
        b = len(verts)
        for sx in (-1, 1):
            for sy in (-1, 1):
                for sz in (-1, 1):
                    verts.append(Vector(sh.mm(c[0] + sx * half[0], c[1] + sy * half[1] + sz * half[2] * lean, c[2] + sz * half[2])))
        for f in ((0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)):
            faces.append(tuple(b + i for i in f))
    box((0, -58, -75), (16, 26, 50), RAKE)      # the grip
    box((0, 0, -8), (14, 88, 24))               # the frame and slide
    tree = BVHTree.FromPolygons(verts, faces)
    dirs = []
    for k in range(48):
        z = 1 - (k + 0.5) / 24
        a = k * 2.399963
        dirs.append(Vector((math.cos(a) * math.sqrt(1 - z * z), math.sin(a) * math.sqrt(1 - z * z), z)))
    col = me.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
    for i, v in enumerate(me.vertices):
        lit = total = 0.0
        for d in dirs:
            w = d.dot(v.normal)
            if w <= 0.05:
                continue
            total += w
            hit = tree.ray_cast(v.co + v.normal * sh.mm(0.8) + d * sh.mm(0.3), d, sh.mm(45))
            lit += w * (1.0 if hit[0] is None else min(hit[3] / sh.mm(45), 1.0) * 0.6)
        p = v.co / sh.S
        red = max((max(0.0, 1 - (p - c).length / (r * 1.9)) for c, r in flushed), default=0.0)
        col.data[i].color = (lit / max(total, 0.001), 1 - min(red * 1.6, 1.0), 1, 1)
    me.color_attributes.active_color = col
    me.color_attributes.render_color_index = 0


def main():
    asm.reset_scene()
    mats = sh.game_materials()
    pts, rad, edges, nails = skeleton()
    o = sh.build_hand_mesh(lambda: (pts, rad, edges, []), "HandPistol", (WRIST,), mats, levels=2)
    add_nails(o, nails, pts, mats[1])
    add_sleeve(o, mats[2], 58, 410, 40)
    shade(o, FLUSHED)
    c = Vector(sh.mm(*ORIGIN))
    o.data.transform(Matrix.Translation(-c))
    o.data.transform(Matrix.Diagonal((SCALE, SCALE, SCALE, 1)))
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.context.view_layer.objects.active = o
    bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=True, export_yup=True,
                              export_apply=True, export_materials="EXPORT", export_vertex_color="ACTIVE", export_animations=False,
                              export_cameras=False, export_lights=False, export_extras=False)
    k = SCALE * sh.S
    w = (WRIST - Vector(ORIGIN)) * k
    print("[pistol hand] wrist (Godot)", (w.x, w.z, -w.y), "arm", (ARM.x, ARM.z, -ARM.y))


if __name__ == "__main__":
    main()
