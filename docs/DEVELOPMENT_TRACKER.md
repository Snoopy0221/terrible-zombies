# Development tracker

## 2026-12-19: P0 Graybox

Done:
- Folders: `scenes/`, `scripts/`, `assets/`, `resources/`, `docs/`.
- `scenes/map.tscn`: 48 × 48 m walled yard. The building has a start room (12 × 10 m) with 3 outside exits and 2 doors into a back room (8 × 10 m), which has its own exit. Windows, cover (crates, low walls, pillars), and a fenced east strip with 3 gaps as a chokepoint. 8 zombie spawns around the edges, plus a player spawn.
- `scenes/player.tscn` + `scripts/player/player.gd`: capsule 1.8 m tall, radius 0.4 m. WASD, mouse look, Shift sprint, Space jump, Esc frees the mouse.
- Input actions in `project.godot`: move_forward/back/left/right, jump, sprint.
- Foundations: `Config` and `Events` autoloads, `Hit`, `WeaponDef` and `ZombieDef` classes.

## 2026-12-19: P1 One zombie

Done:
- `scenes/zombie.tscn` + `scripts/zombies/zombie.gd`: a graybox body built from capsules, with six regions (head, torso, two arms, two legs). Each region has its own HP and an `Area3D` hitbox.
  - States: Idle, Chase, Attack, Staggered, Down, GettingUp, Dead.
  - Chases the player with `NavigationAgent3D`. Walks straight at the player if there's no navmesh yet.
  - Knockdowns come from impulse summed over `Config.knockdown_window`, scaled by archetype mass. Ragdolls are pooled per zombie (six RigidBody3D parts joined by Generic6DOF joints) and capped by `Config.max_simultaneous_ragdolls`.
  - Gets up by blending from the ragdoll pose back to standing; faster face-down than face-up. A hit during get-up knocks it down again.
  - A head or torso at 0 HP kills it, and the body stays as a ragdoll for `Config.corpse_time`. An arm at 0 HP comes off as physics debris and weakens attacks. A leg at 0 HP slows it to a crawl.
- `Combat` autoload: `apply_hit()` (the only damage path), `fire_ray()` (hitscan), `melee()` (sphere sweep with a wall check). Physics layers are named in `project.godot`.
- `Health` component: player now; barricades and props later.
- Player: pistol on left click (40 damage, impulse 3) and bat on right click or V (20 damage, impulse 12, one swing knocks down), plus a crosshair and health. On death, the scene restarts after 2 s.
- `DevTools` autoload: overlay with FPS, player HP, last hit and every zombie's state and region HP. F1 spawns a zombie, F2 freezes AI, F3 toggles slow-mo, F4 restarts, F12 hides the overlay.
- The map bakes its navmesh at runtime if it isn't baked in the editor.

Next (P2):
- Weapon node with ammo and reload, a shotgun, impact effects and a better swing arc.
