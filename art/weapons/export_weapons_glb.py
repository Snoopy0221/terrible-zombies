"""Export the Meat Slinger and Acid Spitter gun models to .glb for Godot.

Run headless from the repo root (PowerShell):
    & "C:\\Program Files\\Blender Foundation\\Blender 5.3\\blender.exe" --background --python art/weapons/export_weapons_glb.py

Writes (paths relative to the repo root):
    assets/models/weapons/meat_slinger.glb   (Butcher Classic palette)
    assets/models/weapons/acid_spitter.glb   (Hazmat Classic palette)
    assets/models/weapons/mpl.glb            (Parkerized)
    assets/models/weapons/ak74u.glb          (Field Issue)
    assets/models/weapons/susie.glb          (Storm Grey)
    assets/models/weapons/spas12.glb         (Parkerized Black)

Each gun is built alone in a fresh scene at the origin by its model module (same folder as this script).
Every mesh's object rotation is baked into its vertices, so all nodes rest at rotation 0.
The root empty gets a uniform scale (studs -> metres for a first-person viewmodel); the children keep their
local transforms in model units. glTF is +Y up, so Blender (x, y, z) becomes Godot (x, z, -y): the gun's
forward (+Y in Blender) is -Z in Godot.
"""
import bpy, os, sys
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)
import meat_slinger_model as msm
import acid_spitter_model as asm
import mpl_model as mpl
import ak74u_model as ak
import susie_model as susie
import spas12_model as spas12

REPO = os.path.abspath(os.path.join(HERE, "..", ".."))
OUT_DIR = os.path.join(REPO, "assets", "models", "weapons")

# root scale: model units (studs) -> metres for the first-person viewmodel
GUNS = (
    ("meat_slinger.glb", msm, msm.CLASSIC, 0.2),
    ("acid_spitter.glb", asm, asm.CLASSIC, 0.18),
    ("mpl.glb", mpl, mpl.CLASSIC, 0.17),
    ("ak74u.glb", ak, ak.CLASSIC, 0.17),
    ("susie.glb", susie, susie.CLASSIC, 0.17),
    ("spas12.glb", spas12, spas12.CLASSIC, 0.17),
)


def bake_rotations(root):
    """Some joined meshes inherit the rotation of the first primitive they were joined from (e.g. the Meat
    Slinger Crank and the Acid Spitter AcidFluid carry a 90 deg object rotation). Bake every mesh's object
    rotation into its vertices (nothing moves on screen) so each node rests at rotation 0 and its axes are
    the gun's axes: Crank spins about Godot X, and AcidFluid's Godot Y scale lowers the acid level."""
    for o in root.children_recursive:
        if o.type == "MESH" and o.rotation_euler.to_matrix() != Matrix.Identity(3):
            o.data.transform(o.rotation_euler.to_matrix().to_4x4())
            o.rotation_euler = (0, 0, 0)


LOADED_MEAT_CENTRE = Vector((0, 1.86, 0.05))   # meatball centre in meat_slinger_model.build_gun


def centre_loaded_meat(gun):
    """LoadedMeat's origin is the gun origin; move it to the meatball centre so it scales/pops in place."""
    o = gun["loaded"]
    o.data.transform(Matrix.Translation(-LOADED_MEAT_CENTRE))
    o.location = o.location + LOADED_MEAT_CENTRE


def export_gun(filename, module, palette, scale):
    module.reset_scene()
    gun = module.build_gun(palette=palette)
    root = gun["root"]
    bake_rotations(root)
    if module is msm:
        centre_loaded_meat(gun)
    root.location = (0, 0, 0)
    root.scale = (scale, scale, scale)
    bpy.context.view_layer.update()

    objs = [root] + list(root.children_recursive)
    bad = [o.name for o in objs if "." in o.name]
    if bad:
        raise RuntimeError(f"unexpected renamed objects: {bad}")
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = root

    os.makedirs(OUT_DIR, exist_ok=True)
    path = os.path.join(OUT_DIR, filename)
    bpy.ops.export_scene.gltf(
        filepath=path,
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
    tris = sum(len(p.vertices) - 2 for o in objs if o.type == "MESH" for p in o.data.polygons)
    print(f"[export] {path}  objects={len(objs)} triangles={tris} size={os.path.getsize(path)} bytes")
    return path


if __name__ == "__main__":
    for args in GUNS:
        export_gun(*args)
    print("[export] done")
