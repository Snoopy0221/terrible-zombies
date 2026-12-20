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
| `ServerStorage/DevTools` | `scripts/dev/dev_tools.gd`: debug overlay plus hotkeys (spawn N, freeze AI, slow-mo, show hitboxes) |

### Folder layout

```
scenes/            map.tscn, player.tscn, zombie.tscn, props/, ui/
scripts/
  autoload/        config.gd, events.gd, round_manager.gd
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
| P4 Rounds | RoundManager, pooling, LOD, separation, noise | 40 zombies at a stable 60 FPS, piling at doors |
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
