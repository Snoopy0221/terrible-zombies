# Weapon models (Blender source)

Godot ignores this folder (`art/.gdignore`).

- `meat_slinger_model.py`, `acid_spitter_model.py` build the two guns in Blender from code
  (Meat Slinger "Butcher Classic", Acid Spitter "Hazmat Classic"). In these scripts the gun points +Y,
  +Z is up, and 1 unit = 1 Roblox stud.
- `export_weapons_glb.py` builds each gun alone at the origin and writes:
  - `assets/models/weapons/meat_slinger.glb`
  - `assets/models/weapons/acid_spitter.glb`

  Export settings: glTF binary, +Y up, modifiers applied, Principled BSDF materials, no animation, cameras or
  lights. Every mesh's object rotation is baked into its vertices, so every node rests at rotation 0.
  `LoadedMeat`'s origin is moved to the centre of the meatball.

## Re-export

Blender 5.3. From the repo root in PowerShell:

```powershell
& "C:\Program Files\Blender Foundation\Blender 5.3\blender.exe" --background --python art/weapons/export_weapons_glb.py
```

## Scale and axes

The root node holds a uniform scale (studs to metres for a first-person viewmodel). Its children are in
model units (studs). So the positions below are in model units, local to the parent shown.

| Gun | Root node | Root scale | Length |
|---|---|---|---|
| Meat Slinger | `MeatSlinger` | 0.2 | 0.74 m |
| Acid Spitter | `AcidSpitter` | 0.18 | 0.81 m |

Blender (x, y, z) becomes Godot (x, z, -y). The gun fires toward Godot **-Z**, +Y is up and +X is the gun's
right side.

## Node reference for Godot: Meat Slinger

Static meshes (children of `MeatSlinger`, at the origin): `Paint`, `Trim`, `Metal`, `Wood`, `Sauce`.

| Node | Parent | Position | How it moves |
|---|---|---|---|
| `Crank` | `MeatSlinger` | (0.3, 0.3, 0.15) | Spins about Godot X (`rotation.x`). Negative = top of the handle moves forward (-Z), the "grinding" direction used in the Blender animations. Origin is on the axle. |
| `HopperMeat` | `MeatSlinger` | (0, 1.12, 0.15) | Empty holding the 4 hopper meatballs (the ammo). |
| `HopperBall1` | `HopperMeat` | (0, 0.01, -0.135) | Ring ball (front). Origin at ball centre. Hide when fired. |
| `HopperBall2` | `HopperMeat` | (-0.1169, 0.01, 0.0675) | Ring ball (rear left). |
| `HopperBall3` | `HopperMeat` | (0.1169, 0.01, 0.0675) | Ring ball (rear right). |
| `HopperBall4` | `HopperMeat` | (0, 0.2, 0) | Top ball, fired first (then 3, 2, 1). |
| `LoadedMeat` | `MeatSlinger` | (0, 0.05, -1.86) | Meatball sitting in the muzzle. Origin at ball centre: hide/scale it when the shot leaves. |
| `Muzzle` | `MeatSlinger` | (0, 0.05, -1.92) | Empty (Node3D) at the muzzle tip: spawn shots here, firing along -Z. |

## Node reference for Godot: Acid Spitter

Static meshes (children of `AcidSpitter`, at the origin): `Body`, `Trim`, `Metal`, `Grip`, `Acid`, `Hose`,
`Stain`.

| Node | Parent | Position | How it moves |
|---|---|---|---|
| `Pump` | `AcidSpitter` | (0, -0.25, -1.2) | Slides along Godot Z. Pump back = +Z by up to 0.14 (max 0.15), then returns. |
| `Capsule` | `AcidSpitter` | (0, 0.66, 0.15) | Empty at the tank centre. Its children are the whole detachable tank. For a reload, lift it along +Y (about 0.32 clears the mounts), then swap it. |
| `CapsuleGlass`, `CapsuleTrim`, `CapsuleMetal`, `CapsuleGauge`, `CapsuleRedMarks` | `Capsule` | (0, -0.66, -0.15) | Static parts of the tank (origin = gun origin). They move with `Capsule`. |
| `AcidFluid` | `Capsule` | (0, -0.222, 0) | Origin at the bottom of the fluid. Acid level = `scale.y`: 1 = full, `FLUID_MIN` = 0.08 = empty (a thin film stays). `level = max(0.08, ammo / 100)`. |
| `Needle` | `Capsule` | (0.044, 0.44, -0.5) | Rotates about Godot X (`rotation.x`). 0 = pointing up (normal), about -106° = red zone (-96° to -120°), +70° = no pressure (during reload). |
| `Valve` | `Capsule` | (0, 0.37, 0.5) | Valve wheel. Spins about Godot Y (`rotation.y`). |
| `Muzzle` | `AcidSpitter` | (0, 0.05, -2.64) | Empty (Node3D) at the nozzle tip: spawn acid spray here, firing along -Z. |

## Materials

- Acid Spitter `glass`: alpha 0.22, alpha mode BLEND (see-through tank).
- Acid Spitter `acid` and `bubble`: emissive, with `KHR_materials_emissive_strength` (about 1.5 and 2.2), so
  the acid glows green.

## Node reference for Godot: MPL

`mpl_model.py` builds a generic MPL-style 9 mm SMG (Parkerized): long stamped receiver with a tall rear end plate,
arch aperture rear sight with guard ears, post-and-dot front sight, vented barrel jacket, magazine through the
grip, wire stock folded on the right. Root `MPL`, scale 0.17 (about 0.5 m). Static meshes: `Body`, `Detail`,
`Metal`, `Grip`, `SightDot`. The sight line (aperture centre and post tip) is at model Z 0.64, which is Godot Y
0.109 in the root.

| Node | Parent | How it moves |
|---|---|---|
| `Magazine` | `MPL` | Origin where it seats in the grip. Drop it along -Y for a reload. |
| `Bolt` | `MPL` | Cocking handle on the left. Pull it back along +Z (0.35 model units). |
| `Muzzle` | `MPL` | Empty at the barrel tip. |

## Node reference for Godot: AK-74u

`ak74u_model.py` builds a generic AK-74u-style short carbine (Field Issue: grey steel, dark wood handguards,
plum grip): ribbed dust cover, wide flat-topped rear sight leaf with a U notch, front post between two
in-curving ears, bell muzzle booster, curved magazine, charging handle on the right, no stock. Root `AK74u`,
scale 0.17. Static meshes: `Body`, `Detail`, `Metal`, `Wood`, `Grip`. Sight line at model Z 0.6 (Godot Y 0.102).

| Node | Parent | How it moves |
|---|---|---|
| `Magazine` | `AK74u` | Origin where it seats. Its bottom is at (0, -0.749, -0.265) in its own space (curves forward). |
| `Bolt` | `AK74u` | Charging handle on the right. Pull it back along +Z (0.4 model units). |
| `Muzzle` | `AK74u` | Empty at the muzzle. |
