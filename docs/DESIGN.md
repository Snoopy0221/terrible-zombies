# Terrible Zombies: design (Godot)

The "Dead Weight" handoff's design moved to Godot 4.8, merged with the original round-based FPS plan.
The game is a first-person, round-based zombie shooter where **physics is the weapon**.

## Pillars (unchanged from the handoff)

1. **Physics is the weapon.** Shove, throw, topple, crush, launch.
2. **Zombies are bodies, not health bars.** Hits land on a region: leg gone = crawler, arm gone = can't grab, knockdowns come from impulse rather than damage.
3. **Readable chaos.** The player always knows where the threat is, how hurt they are, and what they're holding.
4. **Solo first, co-op later.** Single player is the target for now (see open questions).
5. **Performance is a feature.** The budgets below are hard limits.

## Core loop

Round starts → survive the horde in and around the building → round cleared → spend points (weapons, perks, barricade planks) → the next round is bigger and tougher.
This is the handoff's "Hold Out" mode, built as the round system from the original plan.

## Godot architecture

| Handoff (Roblox) | Godot |
|---|---|
| `Shared/Config.lua` | `Config` autoload: `scripts/autoload/config.gd` |
| `Shared/HitModel.lua` | `Hit` class: `scripts/combat/hit.gd` |
| `Shared/WeaponDefs.lua` | `WeaponDef` resources: `resources/weapons/*.tres` |
| `Shared/ZombieDefs.lua` | `ZombieDef` resources: `resources/zombies/*.tres` |
| `Net.lua` remotes | `Events` autoload (signal bus); real networking deferred |
| `Director.lua` | `RoundManager` autoload (spawn budget, rounds, pooling) |
| `CombatService.lua` | `Combat.apply_hit(target, hit)`: the only way damage happens |
| `ZombieService` / `ZombieAI` | `zombie.gd` state machine + `NavigationAgent3D` + local separation steering |
| R15 ragdoll | `Skeleton3D` + `PhysicalBoneSimulator3D` / `PhysicalBone3D` |
| Region hitboxes | One `Area3D` per region on a `BoneAttachment3D`, tagged with a `Hit.Region` |
| `PhysicsProps.lua` | `RigidBody3D` props with `body_entered` → `Hit.crush_damage()` |
| `ServerStorage/DevTools` | `scripts/dev/dev_tools.gd`: debug overlay plus hotkeys (spawn, freeze AI, slow-mo, restart, skip rounds) |

### Folder layout

```
scenes/            map.tscn, player.tscn, zombie.tscn, props/, ui/
scripts/
  autoload/        config.gd, events.gd, combat.gd, round_manager.gd
  rounds/          round_curves.gd (difficulty curves)
  ui/              round_hud.gd
  combat/          hit.gd, combat.gd, weapon_def.gd, weapon.gd
  player/          player.gd, stamina, grab/throw, shove
  zombies/         zombie.gd, zombie_def.gd, body_region.gd
  props/           physics_prop.gd, breakable.gd, barricade.gd
  dev/             dev_tools.gd
resources/         weapons/, zombies/
assets/            models, textures, audio
docs/
```

### Key technical rules

- **Pool zombies.** Instance them up to `Config.max_active_zombies` at load and reuse them. Never instance a rig mid-round.
- **One hit pipeline.** All damage goes through `Combat.apply_hit()`, which emits `Events.hit_applied`. No side doors.
- **Tunables live in `Config`,** not as magic numbers in scripts.
- **AI level of detail:** near zombies think every physics frame, mid-range ones every 0.2 s, far ones every 0.6 s. Far zombies never ragdoll.
- **Systems talk through signals** on `Events`.
- **Dev tools from day one.**

## Rounds and difficulty curves

`RoundManager` (autoload, `scripts/autoload/round_manager.gd`) runs rounds by itself from the moment the map loads:
a 3 s "get ready", then round 1. A round has a fixed number of zombies to kill; they spawn one at a time at the `ZombieSpawns` markers (skipping any closer than `Config.min_spawn_distance_from_player`), never more than the max-alive cap at once.
When the last one dies the round ends, a break runs, and the next round starts.
A zombie that leaves the scene alive (fell out of the world) goes back in the spawn queue, so a round can't get stuck.
Player death ends the run (the scene restarts at round 1 for now).

Signals on `Events`: `round_started(round, zombie_count)`, `round_ended(round, next_in)`, `round_progress(remaining, alive)`, plus the existing `zombie_killed`.

The curves are pure functions in `RoundCurves` (`scripts/rounds/round_curves.gd`); the live instance is `Config.rounds`.
They follow the familiar shape of round-based survival: a gentle ramp over the first ten rounds, then no ceiling.

| Curve | Formula (defaults) |
|---|---|
| Zombie count | full = 24 + 6 per extra player. Rounds 1–10: full × lerp(0.25 → 1.0). After round 10: full × (1 + 0.15 per round past 10). Capped at 400. |
| Max alive at once | 24 + 6 per extra player, and never more than `Config.max_active_zombies` (40). |
| Health | Multiplier on `ZombieDef.base_health`, applied to every body region. +0.35 per round through round 9 (linear), then ×1.1 per round from round 10 (compounding). |
| Speed tiers | Walk 1.0×, jog 1.6×, run 2.35× the archetype's `move_speed` (shambler 1.59 / 2.54 / 3.74 m/s, ±8% per zombie). Jog-or-faster share ramps 0 → 100% over rounds 3–10, run share 0 → 100% over rounds 7–18. Run stays well under the player's walk (5 m/s) and sprint (8 m/s). |
| Spawn delay | 2.0 s × 0.95 per round, floor 0.25 s. |
| Break | 10 s + 0.25 s per round, max 20 s (longer rounds, more to do between them once there's a shop). |

Values (shambler; from `scripts/dev/round_curves_check.gd`):

| Round | Zombies (1p) | Zombies (4p) | Health × | Shambler torso / head HP | Walk / jog / run | Spawn delay | Break after |
|---|---|---|---|---|---|---|---|
| 1 | 6 | 11 | 1.00 | 100 / 35 | 100% / 0% / 0% | 2.00 s | 10.0 s |
| 5 | 14 | 24 | 2.40 | 240 / 84 | 71% / 29% / 0% | 1.63 s | 11.0 s |
| 10 | 24 | 42 | 4.18 | 418 / 146 | 0% / 73% / 27% | 1.26 s | 12.3 s |
| 15 | 42 | 74 | 6.73 | 673 / 236 | 0% / 27% / 73% | 0.98 s | 13.5 s |
| 20 | 60 | 105 | 10.84 | 1084 / 379 | 0% / 0% / 100% | 0.75 s | 14.8 s |
| 30 | 96 | 168 | 28.12 | 2812 / 984 | 0% / 0% / 100% | 0.45 s | 17.3 s |
| 50 | 168 | 294 | 189.18 | 18918 / 6621 | 0% / 0% / 100% | 0.25 s | 20.0 s |

Notes for tuning:
- The pistol does 40 damage, so a headshot kills through round 1, takes 3 shots by round 5 and 4 by round 10. The health curve assumes the shop, better guns and upgrades (P6) arrive; until then rounds past ~8 are a slog by design of the curve, not a bug.
- Impulse isn't scaled by round, so knockdowns (knife combos, shove, thrown props) stay as strong at round 30 as at round 1. That keeps physics the answer when guns fall behind, which fits pillar 1.
- To check a change: `godot --headless --path . --script res://scripts/dev/round_curves_check.gd` prints this table and fails if a curve stops rising or the speed shares stop summing to 1.

## Budgets (Godot; lower than the handoff's Roblox numbers)

| Thing | Target |
|---|---|
| Active zombies | 40 |
| Simultaneous ragdolls | 8 |
| Loose debris | 120, oldest removed first, 8 s lifetime |
| FPS | 60 on desktop with a full round |

## Build order

| Phase | Goal | Done when |
|---|---|---|
| P0 Graybox ✅ | CSG map, first-person player (move, sprint, jump) | Walk around the building |
| P1 One zombie ✅ | Chase via navmesh, attack, region HP, ragdoll on knockdown, get-up | Knock a zombie down, it gets back up; a head hit kills it |
| P2 Hit model | `Combat`, pistol + bat + shotgun from WeaponDefs, ammo | Each weapon feels different in impulse |
| P3 Physics verbs | Stamina, shove, grab/throw props, crush damage, kickable hinged doors | Kill a zombie with a thrown crate and with a door |
| P4 Rounds 🟡 | RoundManager ✅, difficulty curves ✅, pooling, LOD, separation, noise | 40 zombies at a stable 60 FPS, piling at doors |
| P5 Barricades & traps | Plank snap points, breach behaviour, explosive barrel | Hold a doorway for a full round |
| P6 HUD & loop | Health, stamina, ammo, round number, points, shop, game over/restart | Full run start to finish |
| P7 Archetypes | Runner, Brute, crawlers from leg loss, limb detach | Each archetype changes how you play |
| P8 Co-op (optional) | Multiplayer, downed/revive | Two players finish 5 rounds |

Map art waits until P4 meets the performance budget.

## Open questions

1. Setting for the final map (town, mall, island?).
2. Tone: goofy physics or grounded and gritty? This also sets how much gore there is.
3. Co-op: build for multiplayer from the start, or stay single player?
4. Progression: per-run perks, persistent unlocks, or both?
