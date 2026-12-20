# Handoff: Terrible Zombies (v0.4.0, 20 December 2026)

Start here if you're new to the project or picking it back up. This page covers what the game is, where it stands, how to run and build it, where things live, and what to work on next.

- **Repo:** https://github.com/Snoopy0221/terrible-zombies (private: ask the owner to add you under Settings → Collaborators, then accept the invite).
- **Engine:** Godot 4.8 (standard build, GDScript, Jolt physics).
- **Design:** [DESIGN.md](DESIGN.md).
- **Day-by-day log:** [DEVELOPMENT_TRACKER.md](DEVELOPMENT_TRACKER.md).
- **Known rough edges:** [KNOWN_ISSUES.md](KNOWN_ISSUES.md).
- **Setup and workflow:** [CONTRIBUTING.md](../CONTRIBUTING.md).
- **Building it with a friend at the same time:** [WORKING_TOGETHER.md](WORKING_TOGETHER.md) (access, lanes, daily loop, conflicts).

## The game

A first-person, round-based zombie shooter where **physics is the weapon**: shove, throw, topple, crush.
Zombies are bodies rather than health bars. Each has six body regions with their own HP. Shoot off a leg and it crawls; knock it hard enough and it ragdolls, then gets back up.
Rounds get bigger, tougher and faster for as long as you survive, in the style of classic co-op round survival.
Everything is graybox: capsules, boxes and CSG, with no art yet.

## Where it stands

| Phase | State |
|---|---|
| P0 Graybox map and player | ✅ Done |
| P1 First zombie (region HP, knockdowns, ragdolls, get-up) | ✅ Done |
| P2 Weapons | 🟡 Pistol with aim down sights, ammo and reload; combat knife. No shotgun yet. |
| P3 Physics verbs (shove, grab, throw, crush) | Not started; tunables already in `Config` |
| P4 Rounds | 🟡 Rounds, difficulty curves and round HUD done. Pooling, AI LOD, separation and noise still to do. |
| P5–P8 | Not started (barricades, shop, more zombie types, co-op) |
| Builds | ✅ One-command Windows builds into `Builds\`, ready for GitHub Releases |

### Done in the latest stretch

- **Round system:** rounds start automatically, a fixed zombie count per round, a cap on how many are alive at once, then a break. Count, health, speed and spawn rate scale with the round.
- **Slower zombies:** two 15% cuts after playtesting.
- **Aim down the sights:** hold right click.
- **Ammo and reload:** 8-round magazine, 5 magazines in all, R to reload.
- **Combat knife:** replaced the bat, on V.
- **Builds:** `tools/build.ps1` makes standalone, versioned builds. The game version shows in the HUD.
- **Ammo HUD and round HUD.**

### Not tested by hand yet

- **The knife against real zombies.** Its model and animation were checked in renders; the hit code is the bat's.
- **Aim and reload with a real mouse.** They were checked with scripted input.

## Run it

1. Follow the first-time setup in [CONTRIBUTING.md](../CONTRIBUTING.md): Git, Git LFS, Godot 4.8, then clone.
2. Open `project.godot` in Godot and press **F5**. The main scene is `scenes/map.tscn`.
3. Round 1 starts about 3 seconds after the map loads.

### Controls

| Key | Action |
|---|---|
| WASD, mouse | Move, look |
| Shift | Sprint |
| Space | Jump |
| 1 / 2 / 3, mouse wheel | Pistol / Meat Slinger / Acid Spitter |
| Left click | Fire (hold for the Acid Spitter) |
| Right click (hold) | Aim down the sights: zoom in, tighter shots, slower walk, no sprint |
| R | Reload (also automatic when the magazine runs dry) |
| V | Combat knife |
| Esc | Free the mouse (click the window to capture it again) |

### Dev hotkeys (overlay in the top-left; editor and debug builds only)

| Key | Action |
|---|---|
| F1 | Spawn a zombie at this round's strength (it counts toward the round) |
| F2 | Freeze or unfreeze zombie AI |
| F3 | Slow motion on or off |
| F4 | Restart at round 1 |
| F5 / F6 | Skip to the next round / skip ahead 5 rounds |
| F12 | Hide or show the overlay |

## Build and release

From the project folder in PowerShell:

```
.\tools\build.ps1                 # release build into Builds\v<version>_<date>_<time>_<commit>\
.\tools\build.ps1 -Bump patch     # raise the version first (then commit project.godot)
.\tools\build.ps1 -Publish        # also create a GitHub Release with the zip attached
```

- **What you get:** each build folder holds `TerribleZombies.exe` (the whole game, about 100 MB, no Godot needed), `BUILD_INFO.txt`, and a zip to give players or upload to Releases.
- **Git:** builds stay on your PC and are ignored by Git.
- **`-Publish`:** refuses to run with uncommitted or unpushed changes. It needs the GitHub CLI signed in (`gh auth login`).
- **Release vs debug:** release builds hide the dev overlay and hotkeys. `-Debug` keeps them.
- **More detail:** see "Builds and releases" in CONTRIBUTING.md.

## Where things live

| What | Where |
|---|---|
| All gameplay tunables | `scripts/autoload/config.gd` (`Config`) |
| Round difficulty curves | `scripts/rounds/round_curves.gd`, live as `Config.rounds`; table of values in DESIGN.md |
| Round flow (start, spawn, end, break) | `scripts/autoload/round_manager.gd` (`RoundManager`) |
| The only way damage happens | `Combat.apply_hit()` in `scripts/autoload/combat.gd` |
| Signal bus | `scripts/autoload/events.gd` (`Events`) |
| Zombie AI, damage and states | `scripts/zombies/zombie.gd`, `scenes/zombie.tscn` |
| Zombie active-ragdoll body | `scripts/zombies/zombie_body.gd` (on `addons/active_ragdoll`), skin glue `scripts/zombies/zombie_rig.gd` |
| Zombie types | `resources/zombies/*.tres` (only `shambler.tres` so far) |
| Weapon stats | `resources/weapons/pistol.tres`, `knife.tres` |
| Player, aiming, ammo, reload, weapon animation | `scripts/player/player.gd` |
| Pistol and knife models | `scenes/player.tscn` (`Head/Camera3D/Pistol`, `KnifePivot`) |
| Map and spawn points | `scenes/map.tscn` (`ZombieSpawns` markers, `PlayerSpawn`) |
| HUD | `scenes/ui/round_hud.tscn` (round, version), `scenes/ui/ammo_hud.tscn` (ammo) |
| Debug overlay and hotkeys | `scripts/dev/dev_tools.gd` (`DevTools`) |
| Builds | `tools/build.ps1`, `export_presets.cfg`, output in `Builds\` |

## Current balance

| Thing | Value | Change it in |
|---|---|---|
| Pistol | 40 damage, 4 shots/s, 1° hip spread, 0.2° aimed | `pistol.tres` |
| Ammo | 8 per magazine + 32 spare (5 magazines); 1.4 s reload; refills to full each round | `pistol.tres`; `Config.refill_ammo_each_round` |
| Aiming | 80° → 65° FOV in 0.18 s, walk at 60%, no sprint | `pistol.tres` (`ads_*`); `Config.ads_move_multiplier` |
| Knife | 50 damage, 2.5 slashes/s, 1.8 m reach, impulse 6: one stab staggers, two quick stabs knock down | `knife.tres` |
| Zombie speed | Shambler base 1.59 m/s; walk / jog / run 1.59 / 2.54 / 3.74 m/s (±8%). Player walks 5, sprints 8. | `shambler.tres`; tier multipliers in `round_curves.gd` |
| Speed by round | Round 1 all walkers, round 10 mostly joggers, round 20+ all runners | `round_curves.gd` |
| Zombies per round (solo) | 6, 14, 24, 42, 60 at rounds 1, 5, 10, 15, 20; at most 24 alive at once | `round_curves.gd` |
| Zombie health | +35% of base per round to round 9, then +10% a round (×4.2 at round 10, ×10.8 at round 20) | `round_curves.gd` |

- **Ammo refills every round** because there are no pickups or shop yet. Without it, 40 rounds run out early in round 3.
- **Guns fall behind later on.** Health keeps compounding but weapons don't scale, so rounds past about 8 take many shots until the shop (P6) arrives.
- **Checking curve changes:** run `godot --headless --path . --script res://scripts/dev/round_curves_check.gd`. It prints the table and fails if a curve stops rising.

## House rules

- **No magic numbers:** tunables go in `Config` or a weapon/zombie `.tres`, never in scripts.
- **One damage path:** all damage goes through `Combat.apply_hit()`.
- **Signals, not references:** systems talk through `Events`.
- **Short branches and pull requests,** one task each. Pull before you start and push when you stop.
- **Say which scene you're editing.** Two people changing the same `.tscn` usually breaks the merge. `scenes/player.tscn` now holds both weapon models, so coordinate on it.
- **Commit the `.uid` files** Godot creates next to scripts.
- **Large assets:** art and audio go through Git LFS automatically.

## Good next tasks

These can mostly be worked on side by side:

1. **Playtest the knife and aiming** against zombies and tune `knife.tres` / `pistol.tres`. *No file conflicts.*
2. **Zombie pooling:** create zombies once at load and reuse them, instead of a new instance per spawn. *Files: `round_manager.gd`, `zombie.gd`.*
3. **Shotgun (finishes P2):** a new WeaponDef with pellets and spread, a model, and switching between two guns. Ammo, reload and aiming code already exist. *Files: `player.gd`, `scenes/player.tscn`, `resources/weapons/`.*
4. **Physics verbs (P3):** shove, grab and throw props, crush damage. Tunables are already in `Config`. *Files: `player.gd`, new `scripts/props/`.* Clashes with task 3 on `player.gd`, so don't run both at once.
5. **Points and a shop (P6),** so weapons keep up with the health curve and ammo can stop refilling for free.
6. **Bake the navmesh in the editor:** select `NavigationRegion3D` in `map.tscn` and click Bake NavigationMesh. This removes the startup warning. *Touches `map.tscn`.*
7. **Exe icon and file version:** install rcedit and set `application/modify_resources` in `export_presets.cfg`.

## Open questions for the team

1. Setting for the final map (town, mall, island?).
2. Tone: goofy physics or grounded and gritty?
3. Co-op from the start, or single player first?
4. Progression: per-run perks, persistent unlocks, or both?
5. Should ammo stay free every round, or become scarce once there are pickups and a shop?
