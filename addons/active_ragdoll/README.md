# Active Ragdoll — Godot 4.x toolkit

A physics active-ragdoll humanoid with anchor-tracked upright locomotion, a physiological
injury model (no HP), dismemberment, blood/gore, and weapons. Every system is a
self-contained `class_name` script (under `scripts/`), so they are registered **globally**
and work with or without the plugin enabled.

## Install in another project
Copy this whole `active_ragdoll/` folder into the target project's `addons/` directory
(so it becomes `addons/active_ragdoll/`), then enable **Project > Project Settings >
Plugins > Active Ragdoll** (optional — the `class_name` scripts work even disabled). Or,
for a minimal footprint, copy just the `scripts/*.gd` files you need (each module below
lists its dependencies).

> Note: in the Combat Lab project these same scripts also live loose in `res://scripts/`
> (the running demo uses those). Don't drop this package into *that* project's `addons/` as
> well — Godot refuses two scripts with the same `class_name`.

The systems are deliberately decoupled: the humanoid knows nothing about the gore system,
the weapons, or your game. You wire them together with signals and a couple of public calls.

---

## 1. `Subject` — the active-ragdoll humanoid

**Files:** `subject.gd` (needs `anatomy.gd`, `wound.gd`, `hit_zone.gd`).
Blood visuals are **optional** — see §2.

A fully physics-driven capsule mannequin that stands, walks, takes localized damage,
loses limbs, and collapses — all from one node. Add it to a scene; it builds its own
rigid bodies and joints on `_ready()`.

```gdscript
var s := Subject.new()
add_child(s)
s.walk_to(Vector3(4, 0, 0))     # travel to a world point (null target = stand in place)
```

### How it stays upright (the part you asked to fix)
The pelvis tracks a smooth **upright anchor** (`_drive_root`): it carries the whole
body's weight and springs the pelvis back to a standing point, so the body can't sink or
tip while walking. Posture muscles (`_drive_posture`) hold each bone's orientation; the
trunk gets extra authority (`UPRIGHT_GAIN`) so it never hunches. A heavy hit triggers a
brief **knockdown** (limp), then an `_assist` ramp fades the drive back in so it stands
up smoothly instead of snapping upright. Lose consciousness or both legs → it goes fully
limp (true ragdoll).

### Tuning (Inspector or code — `@export`)
| property | default | meaning |
|---|---|---|
| `walk_speed` | 1.4 | travel speed, m/s |
| `stand_height` | 0.92 | pelvis height when standing, m |
| `strength` | 1.0 | master multiplier on all postural drive (0.5 = weak/drunk, 2 = rigid) |
| `sever_threshold` | 6.0 | accumulated limb damage before a part comes off |

The physics gains (anchor stiffness, posture P/D, foot forces, step length, balance
lines) are documented `const`s at the top of `subject.gd`.

### Signals (your integration points)
```gdscript
s.wounded.connect(func(zone, kind, energy, pos): play_hit_sfx(pos))
s.limb_severed.connect(func(part, pos): spawn_gib(part, pos))
s.died.connect(func(): score += 1)
s.fell.connect(func(): ...)      # went limp while still alive (knockdown)
s.got_up.connect(func(): ...)    # recovered to standing
```

### Applying damage directly (without a weapon)
```gdscript
# body = one of the subject's RigidBody3D parts (from a raycast/area hit)
s.apply_hit(body, world_pos, direction, Wound.Kind.GUNSHOT, energy, impulse)
```

### Public API
- `walk_to(point: Vector3)` — set a travel destination (clear with `move_target = null`).
- `apply_hit(body, world_pos, direction, kind, energy, impulse)` — route a hit.
- `withdraw_blades()` — reopen sealed stab wounds (bleed resumes).
- `bodies: Dictionary` — name → `RigidBody3D` (`"pelvis"`, `"torso"`, `"head"`,
  `"arm_l/r"`, `"forearm_l/r"`, `"hand_l/r"`, `"thigh_l/r"`, `"shin_l/r"`, `"foot_l/r"`).
- `anatomy: Anatomy` — the physiological state (see §3).

---

## 2. `BloodSystem` — gore visuals (optional)

**Files:** `blood_system.gd`.

A pooled set of blood droplets, merging ground pools, and wound decals. It self-registers
in the `"blood"` group, and `Subject` auto-finds it there — so if one `BloodSystem` is
anywhere in the scene, blood "just works" with no wiring. If there isn't one, the subject
runs fine without visuals.

```gdscript
add_child(BloodSystem.new())     # anywhere in the scene; that's all
```

Use it standalone for any gore, not just humanoids:
```gdscript
blood.spray(world_pos, direction, amount)     # amount = number of droplets
blood.wound_decal(parent_node, local_pos)     # stamp a wound mark on any Node3D
```
Caps (`MAX_DROPLETS`, `MAX_POOLS`, `POOL_MAX`, …) are `const`s at the top — raise for
gorier scenes, lower for performance.

---

## 3. `Anatomy` + `Wound` + `HitZone` — the injury model (no HP)

**Files:** `anatomy.gd`, `wound.gd`, `hit_zone.gd`.

A physiological damage model you can use **without** the ragdoll — e.g. for an off-screen
NPC, a creature, or a stats panel. Death comes from blood loss, brain perfusion, airway
damage, or a destroyed brainstem — never a hit-point counter.

```gdscript
var a := Anatomy.new()
var w := Wound.new(Wound.Kind.GUNSHOT, HitZone.Zone.CHEST, hit_pos)
w.bleed_rate = 70.0
a.add_wound(w)
a.tick(delta)                    # call each frame; drains blood, updates perfusion
if not a.alive: print(a.cause_of_death)
a.wound_added.connect(...)       # also: a.died(cause)
```
`HitZone.info(zone)` returns per-region tunables (bleed rate, artery chance, toughness,
brain/airway/cord flags) — edit the table in `hit_zone.gd` to re-balance anatomy.

---

## 4. Weapons — `RangedWeapon` / `MeleeWeapon` / `ExplosiveWeapon` / `Grenade`

**Files:** `weapon.gd` (base) + the one(s) you want; `grenade.gd` for thrown explosives.
They raycast/overlap the world and call `apply_hit` on any `Subject` they find, so they
work on any scene full of subjects.

```gdscript
var gun := RangedWeapon.pistol()      # also smg(), shotgun(), rifle(), rifle_auto()
gun.fire(muzzle_pos, aim_dir, get_tree().current_scene)
```
Per-weapon stats (energy, impulse, pellets, spread, penetration, cooldown) were pulled
from the original game's serialized weapon definitions; tweak the fields or the `static`
factory functions.

---

## Dependency map

```
HitZone ─┐
Wound  ──┼─> Anatomy ──> Subject ──(optional "blood" group)──> BloodSystem
         │                  ^
Weapons ─┴──────────────────┘  (call Subject.apply_hit)
```

Minimum to drop a reactive, bleeding, dismemberable humanoid into another project:
`subject.gd` + `anatomy.gd` + `wound.gd` + `hit_zone.gd`. Add `blood_system.gd` for
visuals and the weapon scripts for ways to hurt it.

## Verifying after you copy them
Two headless regression scenes come with the project:
- `scenes/test_stability.tscn` — asserts the body stays upright idle **and** walking.
- `scenes/test_combat.tscn` — stand / walk / catch / no-fling / collapse / sever.

Run either with the physics clock pinned (headless needs this):
```
godot --headless --fixed-fps 60 --path <project> res://scenes/test_stability.tscn --quit-after 900
```
