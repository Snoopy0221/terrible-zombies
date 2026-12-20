# Development tracker

## 2026-12-19: P0 Graybox

Done:
- Folders: `scenes/`, `scripts/`, `assets/`, `resources/`, `docs/`.
- `scenes/map.tscn`: 48 × 48 m walled yard. The building has a start room (12 × 10 m) with 3 outside exits and 2 doors into a back room (8 × 10 m), which has its own exit. Windows, cover (crates, low walls, pillars), and a fenced east strip with 3 gaps as a chokepoint. 8 zombie spawns around the edges, plus a player spawn.
- `scenes/player.tscn` + `scripts/player/player.gd`: capsule 1.8 m tall, radius 0.4 m. WASD, mouse look, Shift sprint, Space jump, Esc frees the mouse.
- Input actions in `project.godot`: move_forward/back/left/right, jump, sprint.
- Foundations: `Config` and `Events` autoloads, `Hit`, `WeaponDef` and `ZombieDef` classes.

Next (P1):
- Bake the navmesh in the editor.
- Zombie scene with `NavigationAgent3D`, region hitboxes and a simple state machine.
