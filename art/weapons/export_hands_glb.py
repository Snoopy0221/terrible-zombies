"""Export the first-person hands to assets/models/weapons/fp_hands.glb for Godot.

Run headless from the repo root (PowerShell):
    & "C:\\Program Files\\Blender Foundation\\Blender 5.3\\blender.exe" --background --python art/weapons/export_hands_glb.py

One set of hands for every gun (built by spas12_hands.py), each pose a node whose origin is what it holds:
    HandR  right hand on a pistol grip, index finger on the trigger   (origin: middle of the grip)
    HandL  left hand cupping a forend / handguard from below           (origin: middle of the forend)
    FistR  right hand closed round a handle (knife)                    (origin: middle of the handle)
    FistL  left hand closed round a magazine (reloads)                 (origin: middle of what it holds)
Each mesh has three surfaces with materials named skin, nail and sleeve, so the game can colour them for the
character being played. Units are metres at the same scale as the SPAS-12 (0.17 m per model unit), baked into the
meshes; Blender (x, y, z) becomes Godot (x, z, -y).
"""
import bpy, os, sys
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)
import acid_spitter_model as asm
import spas12_hands as sh

REPO = os.path.abspath(os.path.join(HERE, "..", ".."))
OUT = os.path.join(REPO, "assets", "models", "weapons", "fp_hands.glb")
SCALE = 0.17
FLIP = lambda pts: tuple((-p[0], p[1], p[2]) for p in pts)

POSES = (
    ("HandR", sh.hand_skeleton, sh.SLEEVE_R, sh.GRIP_CENTRE),
    ("HandL", sh.left_hand_skeleton, sh.SLEEVE_L, sh.FORE_CENTRE),
    ("FistR", sh.fist_skeleton, sh.SLEEVE_R, sh.GRIP_CENTRE),
    ("FistL", sh.mirrored(sh.fist_skeleton), FLIP(sh.SLEEVE_R), sh.GRIP_CENTRE),
)


def main():
    asm.reset_scene()
    mats = sh.game_materials()
    root = bpy.data.objects.new("FPHands", None)
    bpy.context.scene.collection.objects.link(root)
    objs = [root]
    for name, skel, sleeve, centre in POSES:
        o = sh.build_hand_mesh(skel, name, sleeve, mats, levels=2)
        c = Vector(sh.mm(*centre))
        o.data.transform(Matrix.Translation(-c))
        o.data.transform(Matrix.Diagonal((SCALE, SCALE, SCALE, 1)))
        o.location = c * SCALE
        o.parent = root
        objs.append(o)
    bpy.context.view_layer.update()
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = root
    bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=True, export_yup=True,
                              export_apply=True, export_materials="EXPORT", export_animations=False,
                              export_cameras=False, export_lights=False, export_extras=False)
    tris = sum(len(p.vertices) - 2 for o in objs if o.type == "MESH" for p in o.data.polygons)
    print(f"[hands] {OUT}  poses={len(objs) - 1} triangles={tris} size={os.path.getsize(OUT)} bytes")


if __name__ == "__main__":
    main()
