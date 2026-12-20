# Handoff: Terrible Zombies (December 2026)

Start here if you're new to the project. It says what the game is, where it stands, how to run it, where things live, and what to work on next.

## The game

A first-person, round-based zombie shooter where **physics is the weapon**: shove, throw, topple, crush.
Zombies are bodies rather than health bars. Each one has six body regions with their own HP: shoot off a leg and it crawls, knock it hard enough and it ragdolls, then gets back up.
Rounds get bigger, tougher and faster for as long as you survive, in the style of classic co-op round survival.
The full design is in [DESIGN.md](DESIGN.md).

Engine: **Godot 4.8** (standard build, GDScript, Jolt physics). Everything is graybox: capsules, boxes and CSG, no art yet.

## Where it stands

| Phase | State |
|---|---|
| P0 Graybox map and player | ✅ Done |
| P1 First zombie (region HP, knockdowns, ragdolls, get-up) | ✅ Done |
| P2 Weapons (ammo, reload, shotgun) | Mostly done: pistol with aim, ammo and reload, plus the combat knife; no shotgun yet |
| P3 Physics verbs (shove, grab, throw, crush) | Not started; tunables exist in `Config` |
| P4 Rounds | 🟡 Rounds and difficulty curves done; pooling, AI LOD, separation and noise still to do |
| P5–P8 | Not started (barricades, HUD and shop, more zombie types, co-op) |

Day-by-day progress is in [DEVELOPMENT_TRACKER.md](DEVELOPMENT_TRACKER.md), and known rough edges are in [KNOWN_ISSUES.md](KNOWN_ISSUES.md).

## Run it

1. Follow the first-time setup in [CONTRIBUTING.md](../CONTRIBUTING.md) (Git, Git LFS, Godot 4.8, clone).
2. Open `project.godot` in Godot and press **F5**. The main scene is `scenes/map.tscn`.
3. Round 1 starts about 3 seconds after the map loads.

### Controls

| Key | Action |
|---|---|
| WASD, mouse | Move, look |
| Shift | Sprint |
| Space | Jump |
| Left click | Pistol |
| Right click (hold) | Aim down the sights: zoom in, tighter shots, slower walk, no sprint |
| R | Reload (8-round magazine, 32 spare: 5 magazines in all) |
| V | Combat knife (one stab kills a round-1 zombie with a head hit; two quick stabs knock one down) |
| Esc | Free the mouse (click the window to capture it again) |

### Dev hotkeys (overlay in the top-left)

| Key | Action |
|---|---|
| F1 | Spawn a zombie at this round's strength (it counts toward the round) |
| F2 | Freeze or unfreeze zombie AI |
| F3 | Slow motion on or off |
| F4 | Restart at round 1 |
| F5 / F6 | Skip to the next round / skip ahead 5 rounds |
| F12 | Hide or show the overlay |

## Where things live

| What | Where |
|---|---|
| All gameplay tunables | `scripts/autoload/config.gd` (`Config`) |
| Round difficulty curves (count, health, speed tiers, spawn delay, breaks) | `scripts/rounds/round_curves.gd`, live as `Config.rounds`; the table of values is in DESIGN.md |
| Round flow (start, spawn, end, break) | `scripts/autoload/round_manager.gd` (`RoundManager`) |
| The only way damage happens | `Combat.apply_hit()` in `scripts/autoload/combat.gd` |
| Signal bus (systems talk through it) | `scripts/autoload/events.gd` (`Events`) |
| Zombie body, AI and ragdoll | `scripts/zombies/zombie.gd`, `scenes/zombie.tscn` |
| Zombie types | `resources/zombies/*.tres` (only `shambler.tres` so far) |
| Weapons | `resources/weapons/*.tres`; firing is in `scripts/player/player.gd` |
| Player | `scripts/player/player.gd`, `scenes/player.tscn` |
| Map and spawn points | `scenes/map.tscn` (`ZombieSpawns` markers, `PlayerSpawn`) |
| Round HUD | `scenes/ui/round_hud.tscn`, `scripts/ui/round_hud.gd` |
| Debug overlay and hotkeys | `scripts/dev/dev_tools.gd` (`DevTools`); hidden in release builds |
| Playable builds | `tools/build.ps1` → `Builds\`; see "Builds and releases" in CONTRIBUTING.md |

### Current balance

- **Zombie speed:** the shambler's base speed is 1.59 m/s, after two 15% cuts from playtesting. Walk, jog and run are 1.59, 2.54 and 3.74 m/s (±8% per zombie). The player walks at 5 m/s and sprints at 8.
- **Speed by round:** round 1 is all walkers, round 10 is mostly joggers, and from round 20 every zombie runs.
- **Health:** zombie health rises a fixed amount per round to round 9, then grows 10% a round.
- **The pistol falls behind:** it does 40 damage, so later rounds take many shots until there's a shop and upgrades.
- **Checking curve changes:** after editing a curve, run
  `godot --headless --path . --script res://scripts/dev/round_curves_check.gd`.
  It prints the table and fails if a curve stops rising.

## House rules

- **No magic numbers:** tunables go in `Config`, never in scripts.
- **One damage path:** all damage goes through `Combat.apply_hit()`.
- **Signals, not references:** systems talk through `Events`, not by reaching into each other.
- **One task per branch:** use short branches and pull requests, and say which scene you're editing so two people don't change the same `.tscn` at once. See [CONTRIBUTING.md](../CONTRIBUTING.md).
- **Commit the `.uid` files:** commit the ones Godot creates next to scripts.
- **Large assets:** art and audio go through Git LFS automatically.

## Good next tasks

These can be worked on side by side without touching the same files much:

1. **Zombie pooling.** Instance up to `Config.max_active_zombies` zombies at load and reuse them, instead of `queue_free()` and a new instance per spawn. Files: `round_manager.gd`, `zombie.gd`.
2. **A shotgun (finishes P2).** Ammo, reload and aiming already work for the pistol; a shotgun is a new WeaponDef (pellets > 1, spread) plus a viewmodel. Files: `player.gd`, `resources/weapons/`, `scenes/player.tscn`.
3. **Physics verbs (P3):** shove, grab and throw props, crush damage. The tunables are already in `Config`. Files: `player.gd`, new `scripts/props/`.
4. **Bake the navmesh in the editor.** Select `NavigationRegion3D` in `map.tscn` and click Bake NavigationMesh, which removes the startup warning. This touches `map.tscn`, so coordinate.
5. **Points and a shop (P6),** so weapons can keep up with the health curve.

## Open questions for the team

1. Setting for the final map (town, mall, island?).
2. Tone: goofy physics or grounded and gritty?
3. Co-op from the start, or single player first?
4. Progression: per-run perks, persistent unlocks, or both?
