"""Roulette table for the mystery box (scenes/mystery_box.tscn).

Builds the whole table from code (no .blend to keep in sync) and writes
assets/models/props/roulette_table.glb:

    & "C:\\Program Files\\Blender Foundation\\Blender 5.3\\blender.exe" --background --factory-startup --python art/props/roulette_table.py

Blender axes: +X along the table (the wheel end), -Y is the player's side
(the betting layout reads from there), +Z up. Units are metres. glTF turns
that into Godot's +Y up with the player's side at +Z.

Parts (node names Godot looks for):
  Table  - cabinet, felt, rail, layout, the wheel's bowl and the chips
  Wheel  - the part that spins: pockets, numbers, cone and turret. Its
           origin is the wheel's centre, so rotating it about Y spins it.
Everything of one part is one mesh (one draw call per material).
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "assets", "models", "props", "roulette_table.glb")

# --- Sizes -----------------------------------------------------------------
HALF_X, HALF_Y = 1.3, 0.6       # cabinet footprint (half extents)
CORNER = 0.2
FELT_Z = 0.8                    # top of the felt
WHEEL_X = 0.74                  # wheel centre along the table
WHEEL_R = 0.42                  # bowl radius

# Betting layout: numbers in 12 columns of 3, running from the zero column
# (next to the wheel) toward the far end.
X0 = 0.1        # right edge of the number grid (left edge of the 0 / 00 column)
CW = 0.085      # column width
Y0 = -0.07      # front edge of the number grid
RH = 0.11       # row height
DH = 0.09       # dozens row
OH = 0.09       # outside-bets row
ZW = 0.09       # 0 / 00 column width
TW = 0.09       # "2 to 1" column width
LINE = 0.004

RED_NUMBERS = {1, 3, 5, 7, 9, 12, 14, 16, 18, 19, 21, 23, 25, 27, 30, 32, 34, 36}
WHEEL_ORDER = ["0", "28", "9", "26", "30", "11", "7", "20", "32", "17", "5", "22", "34", "15",
               "3", "24", "36", "13", "1", "00", "27", "10", "25", "29", "12", "8", "19", "31",
               "18", "6", "21", "33", "16", "4", "23", "35", "14", "2"]

# --- Materials ---------------------------------------------------------------
MATS = {
    # name: (base colour, metallic, roughness)
    "felt": ((0.02, 0.2, 0.06), 0.0, 0.95),
    "leather": ((0.02, 0.025, 0.09), 0.0, 0.45),
    "cabinet": ((0.012, 0.014, 0.04), 0.0, 0.6),
    "wood": ((0.28, 0.15, 0.07), 0.0, 0.45),
    "track": ((0.05, 0.035, 0.025), 0.0, 0.35),
    "gold": ((0.85, 0.6, 0.2), 1.0, 0.28),
    "red": ((0.6, 0.02, 0.02), 0.0, 0.5),
    "black": ((0.015, 0.015, 0.015), 0.0, 0.5),
    "green": ((0.02, 0.35, 0.08), 0.0, 0.5),
    "white": ((0.85, 0.85, 0.8), 0.0, 0.7),
    "chip_red": ((0.55, 0.04, 0.05), 0.0, 0.4),
    "chip_blue": ((0.05, 0.12, 0.5), 0.0, 0.4),
    "chip_green": ((0.05, 0.4, 0.2), 0.0, 0.4),
    "chip_cream": ((0.8, 0.75, 0.6), 0.0, 0.4),
}


def make_material(name, colour, metallic, roughness):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Base Color"].default_value = (*colour, 1.0)
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness
    return m


class Part:
    """Collects faces from many pieces into one mesh, one material slot each.
    Pieces are given in the part's own space; origin is where the part sits."""

    def __init__(self, name, origin=(0.0, 0.0, 0.0)):
        self.name = name
        self.origin = Vector(origin)
        self.verts = []
        self.faces = []
        self.mats = []
        self.smooth = []
        self.slots = []

    def add_bm(self, bm, mat, matrix=Matrix(), smooth=False):
        if mat not in self.slots:
            self.slots.append(mat)
        slot = self.slots.index(mat)
        base = len(self.verts)
        for v in bm.verts:
            self.verts.append(matrix @ v.co)
        for f in bm.faces:
            self.faces.append([base + v.index for v in f.verts])
            self.mats.append(slot)
            self.smooth.append(smooth)
        bm.free()

    def add_mesh(self, me, mat, matrix=Matrix()):
        bm = bmesh.new()
        bm.from_mesh(me)
        bm.verts.index_update()
        self.add_bm(bm, mat, matrix)

    def build(self, materials):
        me = bpy.data.meshes.new(self.name)
        me.from_pydata([tuple(v) for v in self.verts], [], self.faces)
        me.update()
        for m in self.slots:
            me.materials.append(materials[m])
        me.polygons.foreach_set("material_index", self.mats)
        me.polygons.foreach_set("use_smooth", self.smooth)
        ob = bpy.data.objects.new(self.name, me)
        ob.location = self.origin
        bpy.context.scene.collection.objects.link(ob)
        return ob


# --- Shapes ------------------------------------------------------------------

def box(part, mat, centre, size, rot_z=0.0):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bm.verts.index_update()
    m = Matrix.Translation(centre) @ Matrix.Rotation(rot_z, 4, "Z") @ Matrix.Diagonal((*size, 1.0))
    part.add_bm(bm, mat, m)


def cylinder(part, mat, centre, r_bottom, r_top, height, segments=32, scale_y=1.0, smooth=True):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=segments,
                          radius1=r_bottom, radius2=r_top, depth=height)
    bm.verts.index_update()
    m = Matrix.Translation(centre) @ Matrix.Diagonal((1.0, scale_y, 1.0, 1.0))
    part.add_bm(bm, mat, m, smooth)


def sphere(part, mat, centre, r):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=16, v_segments=10, radius=r)
    bm.verts.index_update()
    part.add_bm(bm, mat, Matrix.Translation(centre), True)


def rounded_rect(hx, hy, r, steps=8):
    """Outline of a rounded rectangle, counter-clockwise, as (point, outward normal)."""
    out = []
    corners = [(hx - r, hy - r, 0.0), (-hx + r, hy - r, 0.5), (-hx + r, -hy + r, 1.0), (hx - r, -hy + r, 1.5)]
    for cx, cy, start in corners:
        for i in range(steps + 1):
            a = (start + 0.5 * i / steps) * math.pi
            n = Vector((math.cos(a), math.sin(a)))
            out.append((Vector((cx, cy)) + n * r, n))
    return out


def slab(part, mat, hx, hy, r, z0, z1, smooth_sides=False):
    """A rounded-rectangle block from z0 to z1."""
    ring = rounded_rect(hx, hy, r)
    bm = bmesh.new()
    bottom = [bm.verts.new((p.x, p.y, z0)) for p, _ in ring]
    top = [bm.verts.new((p.x, p.y, z1)) for p, _ in ring]
    n = len(ring)
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((bottom[i], bottom[j], top[j], top[i]))
    bm.faces.new(list(reversed(bottom)))
    bm.faces.new(top)
    bm.verts.index_update()
    part.add_bm(bm, mat, Matrix(), smooth_sides)


def tube_ring(part, mat, hx, hy, r, z, tube_r, sides=12):
    """A padded rail: a tube swept round a rounded rectangle."""
    ring = rounded_rect(hx, hy, r, steps=10)
    bm = bmesh.new()
    loops = []
    for p, nrm in ring:
        loop = []
        for k in range(sides):
            a = 2.0 * math.pi * k / sides
            off = Vector((nrm.x * math.cos(a), nrm.y * math.cos(a), math.sin(a))) * tube_r
            loop.append(bm.verts.new((p.x + off.x, p.y + off.y, z + off.z)))
        loops.append(loop)
    n = len(loops)
    for i in range(n):
        a, b = loops[i], loops[(i + 1) % n]
        for k in range(sides):
            k2 = (k + 1) % sides
            bm.faces.new((a[k], b[k], b[k2], a[k2]))
    bm.verts.index_update()
    part.add_bm(bm, mat, Matrix(), True)


def annulus(part, mat, centre, r0, r1, a0, a1, z0, z1, steps=4):
    """A ring segment from angle a0 to a1 (radians), z0..z1 thick."""
    bm = bmesh.new()
    rows = []
    for i in range(steps + 1):
        a = a0 + (a1 - a0) * i / steps
        c, s = math.cos(a), math.sin(a)
        rows.append([bm.verts.new((centre[0] + c * r, centre[1] + s * r, z))
                     for r, z in ((r0, z0), (r1, z0), (r1, z1), (r0, z1))])
    for i in range(steps):
        a, b = rows[i], rows[i + 1]
        for k in range(4):
            k2 = (k + 1) % 4
            bm.faces.new((a[k], a[k2], b[k2], b[k]))
    if abs((a1 - a0) - 2.0 * math.pi) > 1e-6:
        bm.faces.new(rows[0])
        bm.faces.new(list(reversed(rows[-1])))
    bm.verts.index_update()
    part.add_bm(bm, mat, Matrix(), False)


def text(part, mat, body, centre, size, rot_z=0.0):
    """Flat text lying on the table, reading from the player's side."""
    cu = bpy.data.curves.new("t", "FONT")
    cu.body = body
    cu.size = size
    cu.align_x = "CENTER"
    cu.align_y = "CENTER"
    cu.extrude = 0.0006
    cu.resolution_u = 2   # few triangles: the numbers are small
    ob = bpy.data.objects.new("t", cu)
    bpy.context.scene.collection.objects.link(ob)
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
    part.add_mesh(me, mat, Matrix.Translation(centre) @ Matrix.Rotation(rot_z, 4, "Z"))
    bpy.data.objects.remove(ob)
    bpy.data.curves.remove(cu)
    bpy.data.meshes.remove(me)


# --- The table ---------------------------------------------------------------

def build_table(t):
    slab(t, "cabinet", HALF_X - 0.04, HALF_Y - 0.04, CORNER, 0.0, FELT_Z - 0.01, True)
    slab(t, "black", HALF_X - 0.12, HALF_Y - 0.12, CORNER - 0.08, 0.0, 0.08)    # kick plate shadow line
    slab(t, "felt", HALF_X - 0.06, HALF_Y - 0.06, CORNER - 0.02, FELT_Z - 0.01, FELT_Z)
    tube_ring(t, "leather", HALF_X - 0.045, HALF_Y - 0.045, CORNER - 0.005, FELT_Z + 0.012, 0.045)

    z = FELT_Z + 0.0006
    lz = 0.0012

    def hline(x0, x1, y):
        box(t, "white", Vector(((x0 + x1) / 2, y, z)), (abs(x1 - x0) + LINE, LINE, lz))

    def vline(x, y0, y1):
        box(t, "white", Vector((x, (y0 + y1) / 2, z)), (LINE, abs(y1 - y0) + LINE, lz))

    grid_left = X0 - 12 * CW
    top = Y0 + 3 * RH
    # Number grid and the 2 to 1 column.
    for k in range(4):
        hline(grid_left - TW, X0, Y0 + k * RH)
    for c in range(13):
        vline(X0 - c * CW, Y0, top)
    vline(grid_left - TW, Y0, top)
    # Zero column: a pointed end toward the wheel, split into 0 and 00.
    hline(X0, X0 + ZW, top)
    hline(X0, X0 + ZW, Y0)
    hline(X0, X0 + ZW, Y0 + 1.5 * RH)
    vline(X0 + ZW, Y0 + 0.2 * RH, top - 0.2 * RH)
    for y_end, y_mid in ((top, top - 0.2 * RH), (Y0, Y0 + 0.2 * RH)):
        # short diagonals into the point
        mid = Vector((X0 + ZW, y_mid))
        end = Vector((X0 + ZW * 0.7, y_end))
        d = mid - end
        box(t, "white", Vector(((mid.x + end.x) / 2, (mid.y + end.y) / 2, z)),
            (d.length + LINE, LINE, lz), math.atan2(d.y, d.x))
    # Dozens and outside bets under the grid.
    for y in (Y0 - DH, Y0 - DH - OH):
        hline(grid_left, X0, y)
    for c in range(0, 13, 4):
        vline(X0 - c * CW, Y0 - DH, Y0)
    for c in range(0, 13, 2):
        vline(X0 - c * CW, Y0 - DH - OH, Y0 - DH)

    # Numbers on red and black ovals.
    for n in range(1, 37):
        c, r = (n - 1) // 3, (n - 1) % 3
        cx = X0 - (c + 0.5) * CW
        cy = Y0 + (r + 0.5) * RH
        cylinder(t, "red" if n in RED_NUMBERS else "black", Vector((cx, cy, FELT_Z + 0.0008)),
                 0.031, 0.031, 0.0012, 24, 1.3)
        text(t, "white", str(n), Vector((cx, cy, FELT_Z + 0.0015)), 0.036, math.pi / 2)
    text(t, "white", "0", Vector((X0 + ZW * 0.45, Y0 + 0.75 * RH, FELT_Z + 0.0015)), 0.05, math.pi / 2)
    text(t, "white", "00", Vector((X0 + ZW * 0.45, Y0 + 2.25 * RH, FELT_Z + 0.0015)), 0.05, math.pi / 2)
    for r in range(3):
        text(t, "white", "2 to 1", Vector((grid_left - TW / 2, Y0 + (r + 0.5) * RH, FELT_Z + 0.0015)),
             0.022, math.pi / 2)
    for i, label in enumerate(("1st 12", "2nd 12", "3rd 12")):
        cx = X0 - (i * 4 + 2) * CW
        text(t, "white", label, Vector((cx, Y0 - DH / 2, FELT_Z + 0.0015)), 0.04)
    outside = ("1-18", "EVEN", "RED", "BLACK", "ODD", "19-36")
    for i, label in enumerate(outside):
        cx = X0 - (i * 2 + 1) * CW
        cy = Y0 - DH - OH / 2
        if label in ("RED", "BLACK"):
            box(t, "red" if label == "RED" else "black", Vector((cx, cy, FELT_Z + 0.0008)),
                (2 * CW - 0.012, OH - 0.012, 0.0012))
        text(t, "white", label, Vector((cx, cy, FELT_Z + 0.0015)), 0.03)

    # The wheel's bowl (static) and the ball track round the spinning part.
    cylinder(t, "wood", Vector((WHEEL_X, 0.0, FELT_Z + 0.05)), WHEEL_R, WHEEL_R - 0.01, 0.1, 64)
    annulus(t, "gold", (WHEEL_X, 0.0), WHEEL_R - 0.012, WHEEL_R - 0.002, 0, 2 * math.pi,
            FELT_Z + 0.1, FELT_Z + 0.106, 64)
    annulus(t, "track", (WHEEL_X, 0.0), 0.3, WHEEL_R - 0.012, 0, 2 * math.pi,
            FELT_Z + 0.1, FELT_Z + 0.102, 64)
    for k in range(8):   # gold deflectors on the track
        a = k * math.pi / 4 + math.pi / 8
        p = Vector((WHEEL_X + math.cos(a) * 0.35, math.sin(a) * 0.35, FELT_Z + 0.106))
        box(t, "gold", p, (0.03, 0.008, 0.008), a + math.pi / 2)

    # Chips stacked by the wheel, on the player's side.
    stacks = [((0.35, -0.42), "chip_red", 5), ((0.42, -0.36), "chip_blue", 3),
              ((0.5, -0.44), "chip_green", 6), ((0.29, -0.33), "chip_cream", 2),
              ((0.58, -0.37), "chip_red", 2), ((-0.95, 0.38), "chip_blue", 4),
              ((-0.88, 0.42), "chip_cream", 3)]
    for (x, y), mat, count in stacks:
        for k in range(count):
            cylinder(t, mat, Vector((x + 0.002 * (k % 2), y, FELT_Z + 0.0025 + k * 0.0052)),
                     0.02, 0.02, 0.0048, 20)


def build_wheel(w):
    c = (0.0, 0.0)
    z = FELT_Z + 0.012   # sits just above the bowl's rim (FELT_Z + 0.1)
    # Pockets: 38 wedges, red / black, green for 0 and 00, with gold frets.
    n = len(WHEEL_ORDER)
    step = 2.0 * math.pi / n
    for i, label in enumerate(WHEEL_ORDER):
        a0 = i * step
        mat = "green" if label in ("0", "00") else ("red" if int(label) in RED_NUMBERS else "black")
        annulus(w, mat, c, 0.2, 0.295, a0, a0 + step, z + 0.09, z + 0.096, 2)
        mid = a0 + step / 2
        text(w, "white", label, Vector((math.cos(mid) * 0.268, math.sin(mid) * 0.268, z + 0.0965)),
             0.02, mid - math.pi / 2)
        fret = Vector((math.cos(a0) * 0.235, math.sin(a0) * 0.235, z + 0.1))
        box(w, "gold", fret, (0.07, 0.0035, 0.008), a0)
    annulus(w, "gold", c, 0.295, 0.302, 0, 2 * math.pi, z + 0.09, z + 0.1, 64)
    annulus(w, "gold", c, 0.195, 0.2, 0, 2 * math.pi, z + 0.09, z + 0.101, 64)
    # Cone in the middle, spokes and the turret.
    cylinder(w, "wood", Vector((0.0, 0.0, z + 0.105)), 0.2, 0.06, 0.03, 48)
    for k in range(4):
        a = k * math.pi / 2
        box(w, "gold", Vector((math.cos(a) * 0.12, math.sin(a) * 0.12, z + 0.112)), (0.16, 0.008, 0.006), a)
    cylinder(w, "gold", Vector((0.0, 0.0, z + 0.15)), 0.032, 0.022, 0.07, 24)
    cylinder(w, "gold", Vector((0.0, 0.0, z + 0.192)), 0.018, 0.026, 0.018, 24)
    sphere(w, "gold", Vector((0.0, 0.0, z + 0.165)), 0.036)
    for a in (0.0, math.pi / 2):
        box(w, "gold", Vector((0.0, 0.0, z + 0.205)), (0.15, 0.012, 0.012), a)
    for k in range(4):
        a = k * math.pi / 2
        sphere(w, "gold", Vector((math.cos(a) * 0.075, math.sin(a) * 0.075, z + 0.205)), 0.012)


def main():
    for ob in list(bpy.data.objects):
        bpy.data.objects.remove(ob)
    materials = {k: make_material(k, *v) for k, v in MATS.items()}

    table = Part("Table")
    build_table(table)
    wheel = Part("Wheel", (WHEEL_X, 0.0, 0.0))   # modelled about its own centre
    build_wheel(wheel)
    obs = [table.build(materials), wheel.build(materials)]

    bpy.ops.object.select_all(action="DESELECT")
    for ob in obs:
        ob.select_set(True)
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    bpy.ops.export_scene.gltf(
        filepath=OUT,
        export_format="GLB",
        use_selection=True,
        export_yup=True,
        export_apply=True,
        export_materials="EXPORT",
        export_animations=False,
        export_cameras=False,
        export_lights=False,
        export_extras=False,
    )
    tris = sum(len(p.vertices) - 2 for o in obs for p in o.data.polygons)
    print("roulette table: %d triangles -> %s" % (tris, OUT))
    if "--preview" in sys.argv:
        render_preview(sys.argv[sys.argv.index("--preview") + 1])


def render_preview(path):
    scene = bpy.context.scene
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    scene.collection.objects.link(cam)
    cam.location = (-1.2, -2.6, 2.1)
    direction = Vector((0.1, 0.0, 0.85)) - cam.location
    cam.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
    cam.data.lens = 30
    scene.camera = cam
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy = 3.0
    sun.rotation_euler = (0.6, 0.2, 0.4)
    scene.collection.objects.link(sun)
    world = bpy.data.worlds.new("w")
    world.use_nodes = True
    bg = next(n for n in world.node_tree.nodes if n.type == "BACKGROUND")
    bg.inputs["Color"].default_value = (0.25, 0.25, 0.27, 1.0)
    scene.world = world
    try:
        scene.render.engine = "BLENDER_EEVEE"
    except TypeError:
        pass
    scene.render.resolution_x, scene.render.resolution_y = 960, 540
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)


main()
