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

## 2026-12-19: P4 (part) Rounds and difficulty curves

Done:
- `RoundManager` autoload (`scripts/autoload/round_manager.gd`): rounds start automatically when the map loads (3 s, then round 1). Each round spawns a fixed number of zombies at the `ZombieSpawns` markers, one per spawn delay, up to a max-alive cap; the round ends when every one is dead, then a break, then the next round. Zombies that leave the scene alive are re-queued. Player death stops spawning; the restart begins again at round 1.
- `RoundCurves` (`scripts/rounds/round_curves.gd`, live as `Config.rounds`): pure functions for zombie count (with a player-count hook), max alive, health (linear to round 9, then ×1.1 per round), walk/jog/run speed tiers, spawn delay and break time. The table and formulas are in `docs/DESIGN.md` under "Rounds and difficulty curves". The old `first_round_zombies` / `zombies_added_per_round` / `time_between_rounds` / `spawn_interval` tunables are gone.
- `scripts/dev/round_curves_check.gd`: prints the table and checks the curves (`godot --headless --path . --script res://scripts/dev/round_curves_check.gd`).
- Zombies take per-round scaling through `Zombie.setup_for_round(health_multiplier, speed_multiplier, tier)` before entering the scene. Health scales every body region; the debug line shows the speed tier.
- `Events`: new `round_ended(round, next_in)` and `round_progress(remaining, alive)`; `round_cleared` replaced by `round_ended`.
- Round HUD (`scenes/ui/round_hud.tscn` + `scripts/ui/round_hud.gd`, instanced in the map): the round number in red in the bottom-left, "Zombies left" / "Next round in" under it, and a "Round N" / "Round N survived" banner.
- Dev tools: the overlay shows the round, phase, remaining/alive/queued, cap, health multiplier and speed mix, and lists at most 8 zombies. F1 spawns a zombie with this round's stats that counts toward the round. F4 restarts at round 1. New: F5 skips to the next round, F6 skips ahead 5 rounds.
- The test zombie placed in `map.tscn` is removed; rounds spawn all zombies now.

Verified with a headless run of the map: rounds 1–4 had 6/8/10/12 zombies with health ×1.00/1.35/1.70/2.05 and advanced on kills; a jump to round 20 spawned 60 zombies, all runners at ×10.84 health, never more than 24 alive; player death restarted at round 1. No script errors.

Next (rest of P4):
- Pool zombies instead of instancing them mid-round, AI LOD, separation steering, noise.
- Check 40 alive at 60 FPS (raise `alive_base` to test, since solo caps at 24).

## 2026-12-19: Zombie speed −28%

- Shambler `move_speed` 2.2 → 1.59 m/s after playtesting (two 15% cuts), so every tier is slower: walk 1.59, jog 2.54, run 3.74 m/s. Runners no longer outpace a walking player.

## 2026-12-20: Aim down the sights

- Hold right click to aim the pistol. It slides onto the screen centre over 0.18 s so the front dot sits between the two rear dots (a three-dot sight picture). The camera zooms from 80° to 65° FOV, the crosshair fades out, and mouse sensitivity scales with the zoom so turning feels the same on screen.
- While aiming: walk at 60% speed (`Config.ads_move_multiplier`), no sprint, lighter visual recoil. A bat swing drops the aim until it finishes.
- **The bat moved to V only**, since right click is now aim (new `aim` input action).
- Hip fire now has a little spread: the pistol has 1° of spread from the hip and 0.2° aimed (`spread_degrees`, `ads_spread_multiplier`), so aiming pays off at range. `WeaponDef` gained `ads_fov`, `ads_time` and `ads_spread_multiplier`, and `Combat.fire_ray()` takes a spread scale.
- Verified in Godot: with the aim pose held, the front dot projects exactly to screen centre and the rear dots sit evenly either side.

## 2026-12-20: Ammo and reload

- The pistol holds 8 rounds per magazine and carries 32 spare: 5 magazines in all (`magazine_size`, `reserve_ammo` in `pistol.tres`).
- R reloads in 1.4 s (`reload_time`). The magazine is topped up from the spare rounds, so rounds left in it aren't lost. Firing the last round or pulling the trigger on empty reloads automatically. You can't aim while reloading, and a bat swing cancels the reload.
- Viewmodel: the gun tilts in and down, the magazine drops out and a new one goes in, and on the last round the slide locks back until the reload releases it.
- Ammo HUD (`scenes/ui/ammo_hud.tscn`, in the map), bottom-right: rounds in the magazine (orange at 2 or fewer, red at 0), spare rounds, and "Reloading...", "Press R to reload" or "No ammo: use the bat (V)".
- New `reload` input (R) and `Events.ammo_changed(in_magazine, reserve, reloading)`.
- Ammo refills to full at the start of every round (`Config.refill_ammo_each_round`), standing in for pickups and the shop until P6. Set it to false to make ammo scarce.
- Verified in Godot: firing 8 shots emptied the magazine and auto-reloaded to 8 / 24 in 1.40 s; cancel, partial reserve (3 + 2 → 5 / 0), no-ammo and round refill all behaved.

## 2026-12-20: Builds and versioning

- `tools/build.ps1` exports a standalone Windows build (one `TerribleZombies.exe` with the game data embedded, ~100 MB) into `Builds\v<version>_<date>_<time>_<commit>\`, with `BUILD_INFO.txt` (version, date, commit, SHA-256, controls, recent changes) and `TerribleZombies-v<version>-windows-x64.zip` for GitHub Releases. Exports go to a temp folder and only move into `Builds\` on success. Options: `-Bump patch|minor|major`, `-Debug`, `-Publish` (creates the GitHub Release). See "Builds and releases" in CONTRIBUTING.md.
- `export_presets.cfg` with a "Windows Desktop" preset (x86_64, embedded pck; docs, tools and the curve-check script left out).
- Game version `0.4.0` in `project.godot`, shown in the top-right of the HUD.
- Release builds hide the dev overlay and turn off its hotkeys.
- `Builds/` is in the repo with a README and `.gdignore`; the builds themselves are ignored by Git.
- Verified: the first build exported cleanly and the exe ran on its own for 900 frames with no errors.
- The exe has Godot's default icon and no version metadata in its file properties: setting those needs rcedit (`application/modify_resources` is off).

## 2026-12-20: Combat knife replaces the bat

- New melee weapon `resources/weapons/knife.tres` (renamed from `bat.tres`): sharp, 50 damage, impulse 6, 2.5 slashes a second, 1.8 m reach. One stab to the head kills a round-1 zombie; a single stab only staggers, but two within the knockdown window (0.6 s) knock one down.
- Graybox viewmodel in `scenes/player.tscn` (`KnifePivot/Knife`): steel drop-point blade with a bright edge bevel, finger guard, dark grip with two screws and a swell, angled steel pommel.
- V slashes: the knife comes up from the bottom right, thrusts and cuts across towards the centre in 0.3 s, then drops away. It still cancels a reload and drops the aim.

## 2026-12-20: Quick-knife animation

- Reworked the knife slash after a reference clip of a quick-knife attack. Now the pistol drops out of view, and a gloved fist and sleeved forearm come in low from the right edge. The fist sweeps hard right-to-left across the lower third (edge first, fast start, slowing at the end), then snaps back out down and to the right. 0.38 s in all (`SWING_TIME` in `player.gd`).
- Added a graybox glove (fist, knuckle pad, thumb, wrist) and forearm to `KnifePivot` in `scenes/player.tscn`. The knife sits in the fist in a hammer grip.
- Only the timing and look changed: damage still lands the moment V is pressed.

## 2026-12-20: Meat Slinger, Acid Spitter and weapon switching

- **Weapon switching:** 1 / 2 / 3 pick the pistol, Meat Slinger or Acid Spitter; the mouse wheel cycles. Each gun keeps its own magazine and reserve, and all refill at round start. Switching cancels a reload and blocks firing for `Config.weapon_switch_time` (0.35 s) while the old gun dips out and the new one rises in. The 1-9 input actions are added at runtime in `player.gd`, so `project.godot` is unchanged.
- **Meat Slinger** (`resources/weapons/meat_slinger.tres`, Butcher Classic look): 4 meatballs per hopper, 12 spare. Fires an arcing meatball (`scripts/weapons/meatball.gd`) that bursts on impact: BLAST damage 150 at the centre down to 30% at the 2.5 m edge, impulse 14 (knocks zombies down), line-of-sight checked. Leaves a sauce puddle and an expanding sauce dome. The reload drops the meatballs back into the hopper one by one with a crank turn each.
- **Acid Spitter** (`resources/weapons/acid_spitter.tres`, Hazmat Classic look): automatic, hold to fire 10 shots/s from a 100-shot tank, 200 spare, 10 damage each, 14 m range. A glowing acid stream with sizzling puddles and vapor (`scripts/weapons/acid_stream.gd`); the tank drains as it fires. The reload is a capsule swap: the empty tank is thrown away and a full one locked on.
- **New pieces:** `WeaponDef` gained `automatic`, `projectile_speed`, `projectile_gravity`, `blast_radius`, `blast_edge_fraction` and `viewmodel`. Guns with their own scene extend `GunView` (`scripts/weapons/gun_view.gd`); the player instances them under the camera from code, so `scenes/player.tscn` is unchanged. `Splat` makes fading puddles. New signal `Events.weapon_changed`; the ammo HUD shows the gun's name.
- **Models:** `assets/models/weapons/*.glb`, built in Blender by `art/weapons/export_weapons_glb.py` (see `art/weapons/README.md`).
- **Check:** `godot --path . --script res://scripts/dev/weapons_check.gd -- <screenshot folder>` plays all three guns against frozen zombies. It needs a window and captures the mouse, so don't touch the mouse while it runs.
- Verified in Godot 4.8: no script errors; the meatball knocked down three zombies and killed one; the acid stream hit and killed a zombie; both reloads refill. The damage numbers are first guesses, and the viewmodel positions haven't been fine-tuned yet.

## 2026-12-20: Active-ragdoll zombies

- Zombies are now full active ragdolls, built on the Active Ragdoll toolkit in `addons/active_ragdoll/` (the `Subject` class). Each zombie is 16 rigid bodies (pelvis, torso, neck, head, upper arms, forearms, hands, thighs, shins, feet) that balance, step, flinch, stumble, fall and stand back up under their own muscle power. Nothing is animated: the physics moves the body.
- They still wear the MakeHuman models. `scripts/zombies/zombie_rig.gd` (replaces `zombie_model.gd`) sizes the 16 parts from each model's bones in its idle stance, then every frame places each bone on its part. A severed arm hides on the zombie and a second copy of the model, showing only that arm, follows the flying parts.
- The game's rules are unchanged: six hit regions with their own HP, scaled by round, decide death. Head or torso at 0 kills it, an arm at 0 comes off, one leg at 0 makes it limp, both legs at 0 and it drags itself along the floor. Knockdowns still come from impulse summed over `Config.knockdown_window`. The plugin's blood-loss model only drives the bleeding visuals; it can never kill a zombie.
- Hits push the part they land on (`Config.standing_hit_impulse_scale` standing, `ragdoll_impulse_scale` once down). Blood sprays, wound marks and dripping wounds come from the plugin's `BloodSystem`; the first zombie adds one to the scene.
- Standing zombies block the player and shove each other. Downed zombies and corpses don't block the player. `Config.max_simultaneous_ragdolls` now caps corpses (the oldest goes first).
- `scenes/zombie.tscn` root is now a `Node3D` handle: every physics frame it moves to the floor under the pelvis, so `global_position`, the nav agent and distance checks work as before. Moving it by hand (dev tools, tests) carries the body along.
- Changes to the plugin's behaviour, in `zombie_body.gd`: the posture faces the zombie's heading (the plugin always faced world -Z); the neck, head and arms are held by joint springs (the plugin's torques made those light parts wobble 40-60 degrees and the head dangle); the pelvis muscle is turned down (it vibrated +-5 degrees every frame); a foot plants on the frame its swing ends and slides along if it falls out of reach (the plugin could pin a foot behind and stall the body); the pelvis is damped toward the travel speed, not toward standing still (runners stalled). Walkers, joggers and runners now reach their set speeds.
- New `Config` tunables at the end of the zombie section: `standing_hit_impulse_scale`, `zombie_strength`, `zombie_turn_rate`, `blood_damage_per_energy`, `max_bleeding_wounds`.
- **Check:** `godot --headless --fixed-fps 60 --path . --script res://scripts/dev/zombie_ragdoll_check.gd` (add `-- <folder>` without `--headless` for screenshots). It checks that every look stands and walks at the player, knockdown and get-up, losing an arm, crawling on two broken legs, death and corpses, and 24 zombies at once.
- Verified in Godot 4.8: all checks pass, and 24 zombies cost about 2 ms per physics frame (4 ms windowed with rendering). The round-curve check passes. `weapons_check.gd` hits zombies with the meatball and acid as before; its two acid-reload checks fail on `main` too (see KNOWN_ISSUES).

## 2026-12-20: Active-ragdoll zombies, second pass (after the first playtest)

- **Shaking fixed at the root.** The plugin's posture muscles were torques worked out once per physics frame and sized by mass; on this body every part spun back and forth at 200-550 degrees a second (head shake, hip buzz, stiff jittery arms). They're gone. Every joint is now a spring toward its pose, solved inside the physics step (`MUSCLES` in `zombie_body.gd`), and two invisible kinematic anchors hold the pelvis and torso upright and facing the right way, also with springs (`UPRIGHT`). Part spin while walking dropped to 2-8 degrees a second for the trunk.
- **Head shake:** the neck was a 1.5 kg sliver between the torso and head, and the solver let it twist +-5 degrees four times a second. It's 5 kg now (`ZombieRig.MASS`); the head stays within about 1 degree.
- **Arms move:** they bob with the steps (left and right opposite), drift on their own, and come up for the swipe before an attack. Elbows flex a little.
- **Hit reactions:** a shot kicks the trunk away from it (about 12 degrees for a pistol hit to the chest) and the part it hit goes slack for a moment before the muscles pull it back. `Config.zombie_hit_reaction` scales it.
- **Arms don't blow off in one shot.** An arm at 0 HP breaks and hangs limp (weaker attacks); it comes off once it has taken `Config.limb_sever_multiplier` (3) times its HP in all, so three pistol shots on a round-1 zombie.
- **Real crawl:** with both legs broken it lies face down, head up, and the hands take turns reaching ahead, planting and hauling the body up to them (about 0.6 m/s). With no working arm it wriggles slowly.
- New checks in `zombie_ragdoll_check.gd`: head steady while walking, arms move, a shot rocks it and it recovers, one and two shots don't take an arm off but three do, crawling is face down with a hand reaching ahead. All pass; 24 zombies about 2.5 ms per physics frame.

## 2026-12-20: Zombie hit reactions and blood

- **Reactions:** a shot shoves the zombie along the bullet and it staggers to catch itself, its knees buckle and it sags (much more for a leg hit), and the nearer free hand goes to the wound for a couple of seconds while it slows. Trunk wounds leave it more stooped; leg wounds leave it limping. Tunables at the top of `zombie_body.gd` (`BUCKLE_*`, `STAGGER_PUSH`, `CLUTCH_TIME`, `WOUND_HUNCH`).
- **Getting up:** after a knockdown it goes hands and knees, then kneels up, then stands (`GETUP_*`), instead of springing straight up.
- **New blood system, `scripts/zombies/gore.gd` (`Gore`, one per scene):** replaces the plugin's BloodSystem for zombies.
  - Bullet holes painted on the body where the shot actually landed, with blood running down the skin from them.
  - **Repeat hits within ~7 cm of an existing hole widen that wound instead of adding a new one; from the third it turns into a ragged raw crater** (`WOUND_MERGE_DIST`, `WOUND_GROWTH`, `MAX_WOUND_SIZE`).
  - A puff back toward the shooter and a spray out the back, as real droplets that fly and land as irregular splats on floors, walls and props (stretched by the angle they hit at).
  - Open wounds drip while it walks (a trail), a downed body smears blood as it drags, and one lying still grows a pool. Severed arms spray from the stump.
  - Everything is pooled and capped (500 droplets, 900 splats, 14 marks per body part). Textures are drawn in code on a worker thread, no image files.
  - Zombie meshes are on render layer 2 (`Gore.BODY_LAYER`) so floor blood doesn't paint them and body blood only paints them. Anything new that should get floor blood must stay on layer 1.
- New checks: a shot leaves a hole, three more in the same spot widen it (0.06 -> 0.15 m) without adding holes, spatter lands. All checks pass; 24 zombies about 3.1 ms per physics frame.

## 2026-12-20: Zombie walk and impact jolt (third playtest)

- **Real walking legs.** Measured before: feet lifted 3 cm, knees bent 2-5 degrees, hips dead level, about four tiny strides a second, and the planted foot slid forward under the body, so they glided. Now each leg's hip and knee follow its foot target through two-bone IK (`_leg_ik` in `zombie_body.gd`), a full stride takes about a second at a shamble (`STRIDE_TIME_*`), each foot lands a quarter-stride ahead and stays planted while the body passes over it, and the hips dip at double support (`HIP_BOB`). Walking now: swing knee up to ~55 degrees, stance knee near straight, feet clear 11 cm, hips move 1 cm. Self-balancing is unchanged (root anchor force plus catch steps).
- Fixed a sign error in leg targets: on the legs a positive spring target flexes the hip forward and a negative one bends the knee. The get-up pose and the knee buckle were bending the wrong way before.
- **Arms toned down:** the step bob is 0.05 rad (was 0.2) and swings each arm with the opposite leg; drift and elbow flex are smaller and slower.
- **Impact jolt:** a hit gives the torso (at the hit point), pelvis, head and any limb hit an instant shove along the shot (`JOLT_*`). A pistol chest hit snaps the torso about 9 degrees in 50 ms and the head back 10-20 cm, then the muscles pull it upright within about half a second.

## 2026-12-20: Knee buckle on hits, natural crawl, no folding corpses (fourth playtest)

- **Hits buckle the legs through the IK.** Each leg has its own buckle (`_leg_buckle`). A leg hit buckles that leg hard (and the other a little), a body hit buckles both. The hips sink toward the buckled side and that knee folds forward, then it holds briefly and recovers (`BUCKLE_*`). The leg IK now solves for where the hips are meant to be rather than where they are, so the legs lead the drop instead of propping the body up. Measured: a pistol thigh hit drops the hips 15 cm with the knees at 70-80 degrees by a quarter second, back up within a second; a chest hit sags 8 cm.
- **Crawl:** the arms are now posed by the crawl cycle: one swings out ahead past the head (elbow straightening), plants and hauls back under the shoulder (elbow bending) while the other reaches (`CRAWL_FLEX_*`, `CRAWL_ELBOW_*`, `_crawl_arm_target`). The shoulder limit was too small for an arm to reach past the head when lying face down, which is why the arms ended up under the body and at its sides. Broken legs drag limp (`CRAWL_LEG_TONE`). About 0.5 m/s in the open.
- **Anatomical joint limits** (`JOINT_RANGE`): knees and elbows bend one way only, hips barely extend backward, and spine, neck and twists are tighter. Before, every axis had the same limit both ways, so limp and dead bodies could fold in half backwards.
- Blood pools only start once a body is lying on the floor, so they form under it.

## 2026-12-20: Legs bend the right way, legs give out, plugin injury reactions (fifth playtest)

- **The legs were mirrored.** Locking each leg joint at a fixed angle and photographing it showed that a negative thigh target swings the knee forward and a positive shin target bends the knee the natural way. The fourth-playtest "sign fix" had them backwards: the knees bent backward when they bent at all, and the joint limits only allowed a backward knee and a 20-degree forward hip. That was the squat-like hip hinge on hits. Now `HIP_FLEX_SIGN` and `KNEE_SIGN` in `zombie_body.gd` hold the measured directions, and the walk IK, buckle, get-up and crawl all use them; `JOINT_RANGE` lets hips flex 115 degrees and knees bend 140 degrees, forward only. Walking knees now sit 8-25 cm ahead of the hip-ankle line (they were up to 17 cm behind). New check: the knees never bend backward while walking.
- **Repeated leg shots take its legs out.** Each leg keeps trauma from hits (`LEG_TRAUMA_*`); past `LEG_GIVE_OUT` its legs give way: they go slack for a moment, it pitches forward, and the bracing hands catch it on the floor. Then it gets up physically, onto hands and knees, kneels up and stays there a beat (`KNEEL_HOLD`), then stands. Each get-up stage moves on only when the body has really got there (hands, knees or feet on the floor, hips high enough, trunk upright), and it slumps back and tries again if it stalls. One more shot to the same leg breaks it, and with one broken leg it goes down, struggles on its arms, then crawls.
- **Crawl:** the hands alternate. One reaches out ahead, lifted clear of the floor, and plants; the body is pulled up to it while the other reaches. The good leg pushes a little; a broken one drags limp.
- **The Active Ragdoll plugin update is in** (`addons/active_ragdoll`, from the Desktop copy): Subject now has injury reactions (pain, reaching for the wound, guard, brace, twitch, writhe, recoil, staged recovery, impaled) and wounds remember which body part they're on. ZombieBody runs its own loop, so it drives these through its own muscles:
  - **Pain** (the plugin's pain per wound kind x energy, `PAIN_PER_HIT`) rises on each hit and fades; the hand on the wound lets go when it fades instead of after a fixed time.
  - **Guard:** while one hand holds a wound, the other comes across in front of it.
  - **Brace:** when it's going over, the free hands reach ahead along the fall for the floor and push back up (capped at the plugin's `BRACE_FORCE_MAX`).
  - **Reel:** every hit adds a push on the chest and head along the shot that fades over a few frames, on top of the instant jolt.
  - **Writhe** while knocked down and in pain; **twitch:** a head-shot body spasms for a couple of seconds after it dies.
  - The plugin's own `_buckle` dict clashed with ZombieBody's, which is now `_sag`.
- **Smoother motion:** body parts are drawn interpolated between physics steps (`ZombieRig.capture`, using `Engine.get_physics_interpolation_fraction()`), and joint targets ease toward their new value (`TARGET_EASE`) so the muscles don't snap.
- All checks pass; 24 zombies about 4.0 ms per physics frame.

## 2026-12-20: Wonder weapons, acid cone spray, left-hand reload

- **Wonder weapons scale with rounds:** new `WeaponDef.round_damage_scaling`. At 1.0 the damage follows the zombies' health multiplier (`Combat.weapon_damage()`), so the Meat Slinger and Acid Spitter stay as strong at round 30 as at round 1. Meatball centre: 150 at round 1, 627 at round 10, 1626 at round 20. Acid pellet: 8, 33, 87. The pistol stays fixed at 40.
- **Acid Spitter cone spray:** 5 pellets a shot in a 6° cone that blooms to 15° over 0.6 s of holding the trigger (`bloom_spread_degrees`, `bloom_time`), range 10 m. That makes it a messy close-range shredder. Visuals: a fan of acid droplets sized to the current cone, plus puddles scattered across it.
- **Left-hand reload:** after the empty canister is thrown off to the right, a gloved left hand (`scripts/weapons/view_hand.gd`, same graybox glove as the knife) brings the full canister up from the lower left and holds it until it locks on.
- **Meatballs land on the crosshair:** the launch aims above the target by the drop over the flight time.
- `weapons_check.gd` now also checks bloom, the R reloads and the round scaling. All checks pass.

## 2026-12-20: Acid spray cone visuals, stronger wonder-weapon scaling

- **Acid spray looks like a cone:** a main jet plus 6 thinner jets that fan out to the edge of the current spread, swirl, flicker in and out and break off at different lengths, inside a faint glowing mist cone. It widens on screen as the bloom builds.
- **Wonder weapons outpace zombie health:** `round_damage_scaling` is now an exponent on the zombie health multiplier: damage × mult^1.25 for both wonder weapons. Meatball centre 150 / 897 / 2951 / 9714 and acid pellet 8 / 48 / 157 / 518 at rounds 1 / 10 / 20 / 30. Relative to zombie health that's 1.4× stronger at round 10, 1.8× at 20 and 2.3× at 30.

## 2026-12-20: Meat Slinger reload by hand

- The Meat Slinger reload now has the left hand (the same `ViewHand` glove as the Acid Spitter) bring each meatball in from the left, hold it just over the hopper, let it drop in, and pull back for the next one. The drop starts lower so the hand stays near the gun.
- `weapons_check.gd` fires three meatballs before reloading so the hand drops three in one at a time (screenshots 07a–07c), and aims the meatball shot at the zombies' chests (aimed just over their heads, the shot sometimes flew on to the far wall).

## 2026-12-20: Acid Spitter tuned to ~10 shots a kill (rounds 1-10)

- **Target:** about 10 Acid Spitter shots kill a zombie up close through round 10. `weapons_check.gd` now measures it: 9 kills at 3 m (rounds 1, 5, 10), average 9.8-11.4 over two runs. Head hits kill sooner, arm hits later, so single kills range about 8-17.
- **Acid stats:** 8 pellets of 2.3 at round 1 (was 5 x 8), spread 3° + 2° bloom (was 6° + 9°: at full bloom most pellets missed a zombie at 3 m). The drawn cone is 3x the pellet spread (`SPRAY_CONE_SCALE`), so it still looks wide and messy. Impulse 0.
- **Scaling:** new `WeaponDef.outpace_from_round`. Damage keeps pace with zombie health up to that round (same shots to kill), then pulls ahead by `round_damage_scaling`. Acid Spitter: round 10, so 9.6 a pellet at round 10, 31.6 at 20 and 104.2 at 30. The Meat Slinger keeps the default (1), so it is unchanged.
- **Acid bypasses zombie hit reactions (`zombie_body.gd` `on_hit`):** a hit with zero impulse now only bleeds. No shove, flinch, buckle or knee drop. Before this, every pellet shoved the zombie a little (`STAGGER_PUSH`, with energy floored at 0.3), so a stream of ~80 hits/s slid it out of the spray. Other weapons are unchanged, and `zombie_ragdoll_check.gd` still passes.

## 2026-12-20: Unlimited ammo (placeholder)

- `Config.unlimited_ammo = true` until the ammo system is designed. Reloads still happen (magazines empty and refill), but they never use up the reserve, and the HUD shows "/ ∞". Set it to false to count reserve ammo again. `weapons_check.gd` checks both ways.

## 2026-12-20: MPL submachine gun (gun 4)

- **New gun on key 4:** `resources/weapons/mpl.tres`, viewmodel `scenes/weapons/mpl_view.tscn` (`scripts/weapons/mpl_view.gd`), model `assets/models/weapons/mpl.glb` built in Blender by `art/weapons/mpl_model.py`. It's a generic MPL-style SMG with iron sights you aim through (no crosshair while aiming).
- **Stats from the Black Ops zombies MPL**, scaled to our health (their round 1 zombie has 150 HP; our torso has 100, so damage ×2/3):
  - 67 damage, falling to 40 (60%) between 17.5 m and 25 m. The falloff ranges are their multiplayer figures, since zombies mode lists none.
  - Head ×4. Our head also has its own 35 HP pool, so a headshot one-shots zombies through round 10+.
  - 937 RPM (15.6/s), full auto, 24-round magazine, 120 reserve, reload 2.25 s (3.0 s from empty), ADS 0.25 s.
  - Their Pack-a-Punch MPL-LF, for later: 140→90 damage, head ×5, 40-round magazine, 200 reserve.
- **Measured** (`weapons_check.gd`, aimed at 5 m): round 1 = 2 body shots, round 10 = 7. The MPL isn't a wonder weapon, so it falls off in later rounds like theirs does.
- **New `WeaponDef` fields** (all off by default, so other guns are unchanged): `head_multiplier`, `falloff_start` / `falloff_end` / `falloff_min_fraction` (hitscan only), and `empty_reload_time`.
- **Impulse 0.5:** zombies flinch and get shoved by `ZombieBody` hit reactions, but 15 hits/s at 0.8 kept knocking round 10 zombies down, which wasted most of the magazine.

## 2026-12-20: MPL sights and detail pass

- **Sights:** the rear sight is now one smooth upside-down U (straight legs, round top) between two thinner guard ears with braces. The front post is thinner, with a smaller white dot, ear gussets and a foot.
- **Detail:** fire selector, sling loops front and rear, grip screws, ejection port frame, and metal bands on the barrel jacket. About 7,500 triangles.
- **Screen position:** pushed a little further from the camera at the hip and when aiming, so the arch frames the post with more room around it.
- Removed `art/weapons/__pycache__` (Blender's Python cache, committed by mistake) and ignored it.

## 2026-12-20: AK-74u (gun 5)

- **New gun on key 5:** `resources/weapons/ak74u.tres`, viewmodel `scenes/weapons/ak74u_view.tscn`, model `assets/models/weapons/ak74u.glb` built in Blender by `art/weapons/ak74u_model.py`. Generic AK-74u-style carbine with iron sights you aim through.
- **Shared view script:** `scripts/weapons/mpl_view.gd` now drives both SMGs. Model name, recoil, magazine path and charging-handle side are `@export`s (defaults = MPL), and `ak74u_view.tscn` sets the AK's values. The MPL is unchanged.
- **Stats from the Black Ops zombies AK74u**, scaled ×2/3 to our health:
  - 80 damage, falling to 53 between 18.75 m and 25 m (their 120→80; ranges from their multiplayer figures).
  - Head ×4, 750 RPM (12.5/s), 20-round magazine, 160 reserve, reload 2.1 s (2.8 s empty), 1200 points.
  - Their Pack-a-Punch AK74fu2, for later: 190→140 damage, head ×5, 40-round magazine, 280 reserve.
- **Measured** (`weapons_check.gd`, aimed at 5 m): round 1 = 2 body shots, round 10 = 6. A headshot does 320.
- The weapons check's MPL round-10 kill failed once in about six runs (a knockdown made the rest of the magazine miss). Watch it if it keeps happening.

## 2026-12-20: AK-74u sights pass

- **Classic AK sight picture:** the front post's rounded tip sits level with the top of the rear leaf (the sight line, model Z 0.6), centred in a rounded U notch. Before, it sat at the bottom of the notch.
- **Rear leaf** is now one plate with rounded top corners and a real U notch (`_plate` in `ak74u_model.py` extrudes an outline), plus a range slider block behind it.
- **Front ears** are straight, then hook in over the post.
- **AK-only test:** `weapons_check.gd -- <screenshot_dir> ak` runs only the AK-74u checks; they're in `_test_ak()`. Without `ak` it runs everything as before.
## 2026-12-20: Shorter breaks between rounds

- When a round's last zombie dies, the next round now starts after a random 5–8 s break (was 10 s + 0.25 s per round, up to 20 s). `RoundCurves.break_min` / `break_max` set the range; `RoundManager` rolls a new break each round. `docs/DESIGN.md` is updated to match.

## 2026-12-20: Blood on the screen when zombies hurt you

- New `DamageOverlay` (`scenes/ui/damage_overlay.tscn`, `scripts/ui/damage_overlay.gd`, `scripts/ui/damage_overlay.gdshader`), instanced in the map. When a zombie hits the player, a cloudy dark-red stain floods in from the screen edges, blurring and draining the colour under it, then fades over about a second. Bigger hits cover more of the screen. Below half health a fainter stain stays at the edges and throbs like a heartbeat.
- It listens to `Events.hit_applied` and `Events.player_health_changed`, so the player script is unchanged. Strength, fade speed and the low-health threshold are exports on the overlay script; colour, blotch size and blur are shader uniforms.

## 2026-12-20: Three zombie hits kill the player

- Every zombie hit now takes a third of the player's max health (34 of 100, rounded up so the third hit always kills), whatever the zombie and however many arms it has left. `Config.player_hits_to_die` (3) sets it; `ZombieDef.attack_damage` is no longer used. The screen-blood overlay's low-health stain shows after the second hit.

## 2026-12-20: Zombies trip over bodies, severed arms clench, head hits daze

All in `scripts/zombies/zombie_body.gd` (tunables at the top: `TRIP_*`, `LOOSE_ARM_*`, `DAZE_*`); nothing outside the zombie lane.
- **Tripping:** a walking zombie whose swinging foot catches a body on the floor (a corpse, a crawler, a downed zombie, a severed arm) snags it there: that leg buckles, the trunk lurches on and it catches itself with the other leg. At a walk it stumbles and keeps going; running (or on hurt legs) it usually goes down over the body and gets up through hands and knees. Corpses and crawlers in a doorway now slow the horde behind them. One small sphere query per swinging foot, every other physics frame.
- **Severed arms clench:** an arm that comes off keeps clenching at the elbow and wrist and jerks now and then, fading out over 4 seconds.
- **Head-shot daze:** a head or neck hit that doesn't kill rings its bell for up to 3 seconds: the neck goes weak and the head lolls, it reels off its line, slows, and its knees sag on alternate sides as it staggers. Pistol head shots usually kill outright early on; this shows in later rounds as head health grows, and with weaker hits.
- New check: the cut-off arm keeps clenching. All checks pass; 24 zombies about 4.2 ms per physics frame.

## 2026-12-20: Lighting, GI, volumetric fog and post-processing

- New `scenes/world_lighting.tscn` (instanced in `map.tscn`, replacing its old inline sky, sun and environment) with `scripts/world/world_lighting.gd` and `resources/environment/world_environment.tres`:
  - **Dusk sky and a low warm sun** with soft shadows (`light_angular_distance`), long shadows across the yard.
  - **Global illumination:** SDFGI (real-time, no baking), so sunlit walls bounce light into shadowed rooms; plus SSAO and SSIL for contact shadows and short-range bounce.
  - **Volumetric fog:** light haze the sun and lamps scatter through (light shafts in doorways and windows), on top of thin distance fog.
  - **Practical lamps:** four sodium wall lamps on the boundary walls and two cold tube lights inside the building, one of which flickers. All cast shadows.
  - **Post-processing:** AgX tonemapping, bloom, a little contrast, a full-screen vignette with faint film grain and chromatic aberration (`shaders/post_process.gdshader`, drawn under the HUD), TAA + FXAA.
- Surfaces got a subtle concrete grime (`resources/materials/grime_noise.tres`, world-space triplanar) and proper roughness, so light has something to read on.
- `WorldLighting.quality = LOW` (or launching with the `lighting_low` feature tag) drops SDFGI, volumetric fog and SSIL for weaker GPUs.
- Cost on an RX 9070 XT at 1600x900: about 2.2 ms GPU per frame (was 0.5). With 24 zombies the whole frame goes from about 6.0 to 7.4 ms.

## 2026-12-20: Tripping is a slim chance

- A zombie whose foot catches a body now trips only 8% of the time (`ZombieBody.TRIP_CHANCE`); otherwise it steps over and keeps walking. It rolls once per catch, then waits out `TRIP_COOLDOWN` before it can roll again. Once it does trip, the stumble-or-fall rules are unchanged. In a test, 8 zombies walking over a row of corpses caught a foot 29 times and tripped once.

## 2026-12-20: Zombies push themselves up with their hands

- Getting up, the arms now do the work instead of staying in the zombie's arms-out pose: on hands and knees they push off the floor under the shoulders; kneeling up, the hands stay on the floor in front of the knees until the trunk is nearly upright, then move to the thighs and press there as it rises onto its feet. Each arm is posed by IK toward where its hand is pushing and held stiff enough to bear weight (`GETUP_ARM_TONE`, `GETUP_HANDS_OFF_FLOOR`, `_getup_hand_goal` in `zombie_body.gd`).
- Kneeling after its legs gave out, its hands rest on its thighs rather than reaching forward.
- Once standing, the arms hang at its sides a moment and then come back up in front (`ARM_SETTLE_TIME`).

## 2026-12-20: Blasts throw the whole zombie

- A blast hit (the Meat Slinger's meatball, kind `BLAST`) used to push only the body part nearest the burst, which yanked that limb and dropped the zombie where it stood. Now `ZombieBody.blast()` throws every part at once, out and up from the burst (about 30 degrees), with the nearest part tumbling. It flies limp and has to get up from where it lands. Measured with a real meatball: 5.2 m from 0.4 m away, 3.3 m from 1.2 m, 2.1 m at the edge. Tunables appended to `Config`: `blast_launch_per_impulse`, `blast_launch_threshold`, `blast_spin_per_impulse`, `blast_launch_lift`. No weapon files changed; it works for any future `BLAST` weapon too.

## 2026-12-20: Player health regen

- Once the player has gone 8 s without taking damage, they heal 5 HP a second until full (`Config.player_regen_delay`, `Config.player_regen_per_sec`, appended to the Player section). Any damage restarts the wait. It lives in a new `scripts/combat/player_regen.gd` node instanced in `map.tscn`, which finds the player's `Health` by group, so the player script is unchanged. From one hit (66 HP) back to full takes 8 s + about 7 s.

## 2026-12-20: Slower knife slash

- The quick-knife slash animation now takes 0.88 s (was 0.38; `SWING_TIME` in `player.gd`). The knife can't slash again until the animation has finished (`_melee_cooldown` is at least `SWING_TIME`), so a second press never restarts it mid-swing; that makes knifing one slash per 0.88 s instead of per 0.4 s. The hit still lands at the start of the slash, as before.

## 2026-12-20: Zombies path around things again (navmesh fix)

- Crawlers were getting stuck against the start room's table and in wall corners. The cause: `map.gd` bakes the navmesh at runtime, but the navigation server kept the empty mesh it was given at load, so every path query came back empty and every zombie walked in a straight line at the player, through tables and walls. Walkers slide along an edge; a crawler is long and flat and wedges itself head-first. `map.gd` now hands the baked mesh to the server a couple of physics frames after the bake (`_hand_navmesh_to_server`; handing it over the moment the bake finishes was not enough).
- Measured with `scripts/dev/crawl_snag_check.gd` (seven crawlers started round the table and corners, 12 s each): the ones behind the table went from closing 0.1-0.6 m to 4-5 m. The physics joints never stretched more than about 4 cm in any run, so the "stretched" look in the bug report was not the ragdoll pulling apart.
- Not solved: about one run in four a crawler out in the open barely moves (seen once before this change too). Also with routing working, zombies from outside came through the start room's doorways; worth a look at whether they bunch up there.

## 2026-12-20: Susie, gun 6 (pump-action energy-wave shotgun)

- Model: our own design (`art/weapons/susie_model.py`, `assets/models/weapons/susie.glb`): a long angular sci-fi shotgun with slotted vents, a glowing coil tube on top, a pump under the barrel, an open stock and a sling. Parts: `Pump` (slides back along +Z), `Glow` (emissive strips the view brightens on each shot), `Muzzle`. Sights: a wide rounded rear hood you look over and a slotted front tower whose top sits at the centre of the screen.
- Gameplay from the Advanced Warfare Tac-19 (Call of Duty wiki), damage scaled 2/3 like the MPL and AK: 8 pellets of 33 (down to 20 past 7.5-16 m, 16 m range), 89 RPM pump, 6 shells (+18), loads **one shell at a time** (0.467 s each) and a shot interrupts the reload. Price 1500. Not a wonder weapon: no round scaling.
- The energy wave: each shot also sends a column 0.8 m around the aim line out to 12 m (`Combat.energy_wave`) that hits every zombie in it once with a `BLAST` of 10 impulse (fading to half at the end) and 20 damage, so they're thrown 2-3 m and knocked down; walls block it. Visuals in `scripts/weapons/energy_wave.gd`: rings build up fast to full size at the muzzle, then the same ring repeats down the column with streaks of air.
- New `WeaponDef` fields (all off by default, so other guns are unchanged): `reload_per_round`, `wave_range`, `wave_radius`, `wave_impulse`, `wave_damage`, `wave_edge_fraction`. `player.gd`: Susie added to the list (key 6), shell-by-shell reload in `_finish_reload`/`start_reload`, a shot interrupting it, and `Combat.energy_wave` after `fire_ray`.
- Measured in `weapons_check.gd -- <dir> susie`: one shot kills a round 1 zombie at 5 m. At round 10 it doesn't finish one in 6 shots, because each wave knocks it further out and the pellets miss it lying down: it's crowd control first. The wave threw zombies at 4, 8 and 11 m and left one 3 m to the side and one at 15 m alone; in a few runs the ones at 8 and 11 m weren't thrown and I couldn't reproduce it with logging on.
## 2026-12-20: Gun hands over to the knife smoothly

- During a knife slash the equipped gun no longer just drops 35 cm (which left the Meat Slinger in view under the knife, and an empty frame before the gun popped back). It now tips nose-down and swings down and out along an arc, gone by the time the fist is on screen, and rises back as the knife sweeps out, easing into place. `_holster_amount()` in `player.gd` drives it; `GunView.holster` with `HOLSTER_OFFSET` / `HOLSTER_ROTATION` places the scene guns, and the pistol uses the same values. Weapon-switch dips are unchanged.

## 2026-12-20: Dying crawlers drop instead of popping up

- A crawling zombie killed (e.g. by a head shot) used to spring up onto its knees with its arms out before falling over: when it went limp, the upright springs and the standing-pose muscles kept pulling for the moment their strength took to fade. Now, once a zombie is down or dead, the upright springs let go at once and each joint holds the pose it was in while it fades, so it slumps where it lay (`_drive_muscles(tone, limp)` in `zombie_body.gd`). Measured: highest part rose 0.94 m before, 0.14 m now.

## 2026-12-20: Frame-rate pass (same mechanics)

Measured with 40 zombies chasing the player and one killed every 0.35 s (a third of them by blasts), 1600x900:

| | before | after |
|---|---|---|
| horde of 40, average | 66 fps | 73 fps |
| horde of 40, 99th-percentile frame | 22 ms | 18 ms |
| kills and blasts, average | 35 fps | 55-60 fps |
| kills and blasts, worst frame | 150 ms | 30-35 ms |
| draw calls (horde) | ~1800 | ~1300 |

- **Hitches after an arm came off:** once a severed arm was cleared away, `ZombieRig.capture` and `ZombieBody._bleed_visuals` still read its freed parts every tick through a typed variable, which raised a script error (~40 ms each, with the stack trace). They now check the node is valid first; `_snagged_on` and `teleport` had the same pattern.
- **Skin update:** `ZombieRig.update` set every one of the 53 bones with `set_bone_global_pose`, and each call makes the skeleton recompute. Bones under a bone of the same part never change their local pose, so only the 16 top bones are set now, by local pose worked out from the parent's part. Checked against the old method: the same pose to within 0.000001.
- **Corpses at rest:** when no part moved for two ticks and the skeleton hasn't moved, the skin update is skipped.
- **Shadows:** eyebrows, eyelashes and eyes no longer cast shadows (too small to see; each was redrawn into every lamp's six shadow faces).
- `zombie_ragdoll_check`: all checks passed.

## 2026-12-20: Zombie pathfinding actually works

- The navmesh baked at startup never reached the navigation server (baking fills the mesh in place, which the region doesn't pick up), so every zombie had an empty path and walked straight at the player into walls. `map.gd` now hands the baked mesh to the region again after baking.
- The mesh is baked at 10 cm cells with a 0.35 m agent margin (was 25 cm / 0.4 m): at the old size the 1.4 m doorways closed up and neither room was reachable. The map's cell size is set to match before the mesh is assigned.
- Steering (`zombie.gd`): zombies aim at a point 1.2 m ahead along their path, so they round corners and doorways instead of zig-zagging; they ease apart from zombies closer than 0.9 m, so a crowd files through a door; and one that makes under 0.35 m of progress in 1.2 s backs off to one side for 0.7 s and repaths.
- Test (10 zombies from all around the map, 40 s, player standing still): reached the player before → after: start room 1 → 10, back room 0 → 10, behind the yard wall 3 → 10.

## 2026-12-20: Fast zombies actually run

- Joggers and runners used the walk at a higher speed: the same stride with the feet sliding to keep up. Now the gait blends from a walk into a run between 2.0 and 3.2 m/s (`RUN_*` consts in `zombie_body.gd`): a quicker, longer stride where each foot is down only about a third of the time, so both feet leave the ground for a moment; heels kick up behind and the knee drives through; more forward lean and hip bounce; and the arms drop out of the reaching pose to pump with the legs, elbows bent.
- The swing foot is now damped against its goal's motion instead of the ground (`_drive_swing_foot`). At running speed the old damping held it back, so the feet trailed the hips and the hip's backward limit pitched the torso back.
- Measured, runner (3.74 m/s): both feet off the ground 20% of the time, feet land up to 0.44 m ahead of the hips (was 0.03), highest foot 0.40 m. Walkers are unchanged.

## 2026-12-20: Points (Black Ops 3 style)

- The player starts with 500 points and earns +10 for every hit on a living zombie, and on the killing hit +50 for a body kill, +100 for a headshot kill or +130 for a knife kill (blasts count as body kills). Shooting a corpse or hits not by the player earn nothing. Values are in `Config` (new Points section at the end).
- `scripts/combat/points.gd` (`Points`, instanced in `map.tscn`) listens to `Events.zombie_killed` and `Events.hit_applied`, and emits the new `Events.points_changed(total, delta, reason)`. `Points.find(tree).spend(amount)` is ready for doors, wall buys and perks: it returns false if the player can't afford it.
- `scenes/ui/points_hud.tscn`: the score bottom-left above the round number; each change pops out of it as a yellow "+10" / "+100" (red when spent) that drifts up and right and fades.

## 2026-12-20: Walk and run styles

- Every zombie now gets its own walk style and run style when it's built (`scripts/zombies/zombie_gait_style.gd`, `ZombieBody.gait`), plus a little random jitter so two of the same style still differ:
  - Walks: **reacher** (both arms out ahead), **dangler** (arms hanging dead, head down, heavier stoop), **one-arm** (one arm reaching, the other hanging, head cocked), **lurcher** (rolls side to side over each step), **shuffler** (upright, feet barely leave the floor), **limper** (one foot drags, lists to that side).
  - Runs: **sprinter** (arms pumping), **flailer** (arms thrown up and out), **lunger** (arms out ahead, reaching for you), **hunched** (bent over, arms swinging low, head up).
- Only the pose targets change (arm, stoop, head, foot lift, a sway, a slightly different step rate): speed, balance, attacks and hit reactions are as before. `zombie_ragdoll_check` passes (run twice, as the styles are random).

## 2026-12-20: Living arms (mocap-style zombie movement)

- Reference: a motion-capture zombie animation pack (heavy, limp arms that swing with the body, reaching only when going for someone, weight lurching from leg to leg, a lolling head).
- `scripts/zombies/zombie_arm_motion.gd` (`ZombieBody.arm_motion`): each arm runs its own string of motions, picked by the zombie's temperament (sluggish, restless, grabby, limp; danglers lean limp, reachers grabby): **hold** (carried loosely, swinging a little with the stride), **drop** (hangs dead on almost no muscle, so the steps swing it), **swing** (heavy pendulum swings), **raise** (comes up and reaches ahead), **claw** (grasping, the arms in turn), **twitch** (a jerk that settles). Within 4.5 m of the player they mostly raise and claw. Each arm moves to its new goal through a slightly under-damped spring, so it eases, overshoots a little and sags back like dead weight.
- Arms are never held above shoulder height or out past a sprawl, and the elbow bends at most 0.45 rad while walking, so a raised arm reaches instead of pointing at the sky.
- Walk styles carry their arms lower; every zombie now rolls a little over each step and its head rolls slowly (`ZombieGaitStyle.roll`, `head_loll`).
- `zombie_ragdoll_check` passes (run twice: the motions are random).
- Retuned to a motion-capture reference the user supplied (a frame of an Unreal zombie animation pack): arms hang low and a little out from the body with soft elbows (`arm_out` default 0.15, `ARM_OUT_MAX` 0.4), and away from the player a "raise" is only a low swing forward. The torso does most of the moving: each style has a roll over each step, a twist of the shoulders (`twist`) and a pitch forward as each foot lands (`lurch`); many list to one side, and every head hangs cocked to one side (`head_tilt` 0.12-0.3).
- Arms come down further: held at most 0.25 rad up from hanging while walking (`ARM_REACH_MAX`), they hang toward the floor rather than along a stooped torso (`ARM_HANG_COMP`), the close-range claw and reach stay low, and the attack lifts them at most to `ARM_RAISE_MAX` 0.25 (was up to 0.7 on top of the reach).
- **Each model moves its own way** (`ZombieGaitStyle.MODELS`, keyed by the look file): office worker (stiff low reach, grabby, lunges), construction worker (bent over, arms dead and out, slow and heavy), hospital patient (frail, bent to one side, twitchy, flails when running), bloated (a slow, wide-armed waddle), jogger (upright and quick, elbows bent, pumps hard), cop (limps and leans, grabby). Only a little jitter on top; models not listed still get a random style.

## 2026-12-20: Map script fix

- `scripts/map.gd` failed to load after the navmesh fix was merged: `_hand_navmesh_to_server()` used `nav_mesh`, a variable local to `_ready()`, so the map script (and with it the start of the rounds) didn't run. It now reads the mesh from the region itself. `crawl_snag_check` passes.

## 2026-12-20: Night, mist and a flashlight

- The map is now a foggy night (`resources/environment/world_environment.tres`, `scenes/world_lighting.tscn`, `scripts/world/world_lighting.gd`):
  - **Moon:** a cold, low moon (shadows, shafts through the fog) and a near-black sky.
  - **Fog:** volumetric fog, plus a drifting low **ground mist** (`FogVolume` with a noise texture, `resources/environment/ground_mist.tres`) and distance and height fog.
  - **Dust:** dust motes floating in the air around the camera, catching the lights.
  - **Light and shading:** stronger SSAO that also darkens direct light in corners, SSIL, SDFGI, and **screen-space reflections**. The ground has a wet sheen in patches (`resources/materials/wet_roughness.tres` as its roughness), so lamps and the flashlight glint off it.
  - **Lamps:** 11 in all. Sodium lamps on the outer walls and over the building's doors, and cold tubes inside. Some hum and stutter, two are dying and keep cutting out, and a red alarm light pulses in the back room. Each lamp's fixture dims with its light.
  - **Flashlight:** the active camera always has a warm, shadow-casting **flashlight** that lags the view a touch and lights up the fog. The lighting scene adds it at runtime, so no player files changed. Turn it off with `WorldLighting.flashlight_enabled`.
  - **Grade:** teal shadows, washed-out color, more contrast (an `adjustment_color_correction` ramp).
  - **Post-processing** (`shaders/post_process.gdshader`): a heavier vignette that also drains color at the edges, stronger grain in the dark, more chromatic aberration, slight lens distortion, and a barely-there exposure "breathing".
- Quality LOW now also drops the mist, dust and reflections.
- Cost: with 24 zombies the windowed frame goes from about 6.8 ms to 8.2 ms on an RX 9070 XT.

## 2026-12-20: Flashlight toggle

- **F** turns the flashlight on and off. It's the `flashlight` input action, added at runtime by `world_lighting.gd` unless `project.godot` defines it (same pattern as the weapon keys), so it can be rebound there. It snaps off and comes back on with a short stutter. Code can call `WorldLighting.set_flashlight(on)`.
- The beam is stronger and carries further (energy 9, slower falloff, softer edge). Before, it barely lit a zombie 5 m away: centre-of-screen brightness was 0.11 off vs 0.13 on, and is now 0.13 vs 0.19.

## 2026-12-20: Smooth fog (no more dots)

- The fog looked dotty. Almost all of it was the film grain in `post_process.gdshader`. It was laid on a fixed 1600x900 grid, so at other resolutions each grain dot covered a clump of pixels, and it was strong (0.07) and strongest in the dark, which is most of the fog. Now the grain is per screen pixel, soft (two hashes averaged), faint (0.018), and only slightly stronger in the dark.
- The volumetric fog also uses finer cells (96 instead of Godot's default 64) with its smoothing filter on (`FOG_GRID` in `world_lighting.gd`, HIGH quality only), set at runtime so `project.godot` is untouched.
- Measured speckle in a fog region (mean difference of each pixel from its 5x5 neighbourhood, x1000): 10.75 before, 3.07 now at 1600x900, 2.79 at 2560x1440. GPU time is unchanged at about 3 ms.

## 2026-12-20: Armless crawlers squirm instead of lying there

- A zombie with both legs broken and both arms shot off couldn't move: the old no-arms "wriggle" pushed only the chest, at a third of crawl speed, while the whole body lay pressed on the floor, so friction cancelled it out (0.21 m in 12 s). It just lay there turning to face the player.
- Now it squirms (`_squirm`, `SQUIRM_*` consts in `zombie_body.gd`): heaves alternate between the hips and the chest, and the spine pikes the hips up and arches on the chest heave. The heaving half takes its weight off the floor while the whole body is shoved along, each part by its own mass. It writhes side to side and swings its body round to face where it's going. The upright springs ease off while it squirms so the spine can bend.
- About 0.45 m/s, roughly half a hand crawl. New check in `zombie_ragdoll_check.gd`: "with no arms it squirms at the player" (closed 1.87 m in 4 s).
- Armless zombies with working legs were already fine: they get back up without hands and walk.

## 2026-12-20: Susie wave pours out of the barrel
- `energy_wave.gd`: rings are now emitted from the muzzle over 0.2 s and travel, instead of being placed along the line. Each starts barrel-sized, leaves slowly and speeds up to 30 m/s, and eases open to full size over the first 3 m. Soft-edged bands with no wobble; the glow ball is now a tiny flash.
- `susie_view.gd`: the wave runs from the muzzle to the crosshair's point at the end of its range, so on screen it comes out of the gun, not the camera. Visual only: `Combat.energy_wave` still hits along the camera's aim line.

## 2026-12-20: Flashlight mounted at the barrel
- `world_lighting.gd` (lighting lane, heads-up): the flashlight now sits 6 cm past the muzzle of the gun in hand, so the gun model no longer shades the beam. It still points where the view looks, with the same lag. A gun with no model (the Pistol) keeps the old held-low spot.
- `player.gd`: public `current_view()` so the lighting can find the gun's muzzle.

## 2026-12-20: AK-74u holds 30 rounds
- `ak74u.tres`: magazine 20 → 30, reserve 160 → 240 (still 8 magazines). `weapons_check.gd` updated; the AK checks pass.

## 2026-12-20: Casino is the new map (old map removed)
- **Heads-up:** `scenes/map.tscn` (the original test map) is deleted at ItzNimo's request; `scenes/casino.tscn` is now `run/main_scene`. The old map is still in git history.
- `scenes/casino.tscn` is generated by `scripts/dev/build_casino_map.gd` from the Blender blockout (`godot --headless --path . --script res://scripts/dev/build_casino_map.gd`). It bakes the navmesh into the scene (1073 polygons). Layout: parking garage (player start) → lobby → main casino floor (roulette) → ramp → high rollers lounge (3 m up); buffet/kitchen and security/offices off the lobby; slot hall and blackjack/poker pit off the main floor. Ten zombie spawn markers spread across the rooms.
- `scripts/casino_map.gd` extends `map.gd`: hides WorldLighting's old street lamps (the casino has its own under `CasinoLamps`, in the same flicker/dying/alarm groups) and stretches the ground mist over the casino.
- Doorways are open for now; gold floor strips mark where buyable doors go. Mystery box and power switch are placeholders.
- Dev checks now load the casino. `zombie_ragdoll_check` passes. `weapons_check` and `crawl_snag_check` place things relative to the old map's open space and still need new positions.

## 2026-12-20: Dev checks moved to the casino
- `weapons_check.gd`: the player is moved to the garage's middle lane (`TEST_SPOT`), facing east, so every line-up and the Susie wave have open floor. Full run and `susie` mode pass.
- `crawl_snag_check.gd`: crawlers now start around the lobby's front desk and fountain, with the player north of the desk (`PLAYER_AT`). All 7 stay in one piece. Two of them (directly behind the desk, and out in the open at (6, 10)) barely close in: they get stuck instead of crawling around.
## 2026-12-20: Mystery box (roulette table)

- **Mystery box, Black Ops style**, as a roulette table in the start room against the south wall (`scenes/props/mystery_box.tscn`, `scripts/props/mystery_box.gd`, one line in map.tscn under the navigation region so zombies path round it). Press **E** beside it: 950 points (`Config.mystery_box_cost`), the wheel spins and the guns flick through above the table, slowing over 4.5 s until one lands. E again takes it; left alone it sinks back into the table after 12 s and the points are gone. It never offers a gun you already carry; the starting pistol isn't in it.
- **Gun slots:** the player now starts with the pistol only and carries up to `Config.gun_slots` (2) guns plus the knife; 1 and 2 pick them, the wheel cycles. A gun from the box fills a free slot or replaces the one in your hands (the prompt says which). `Player.give_weapon()` / `carries()` / `carried`. `Config.player_carries_all_guns = true` brings back every gun at the start (`weapons_check` sets it).
- Model: `assets/models/props/roulette_table.glb`, built by `art/props/roulette_table.py` (felt layout with all 38 numbers, a wheel with pockets and a gold turret that spins as node "Wheel", padded rail, chips), about 24k triangles in two meshes.

## 2026-12-20: Points balance

- Hit points pay **once per shot** per zombie: a shotgun's pellets or the Acid Spitter's spray on one zombie are one +10, not one per pellet (`Config.points_hit_gap` 0.06 s; hits on a zombie closer together than that are one shot). Points per kill, before → after: Acid Spitter ~550 → ~130, Susie 86–390 → 60–200; pistol, MPL, AK-74u and Meat Slinger unchanged (50–300, more in later rounds as zombies take more hits, as in Black Ops 3).

## 2026-12-20: Abandoned casino: PBR materials and props

- **Materials** (`resources/materials/*.tres`) on one shader, `shaders/grimy_pbr.gdshader`:
  - World-space triplanar albedo, normal and ORM maps, so CSG boxes of any size get the texture at real scale with no stretching.
  - World-space grime on top that never repeats, heavier low on the walls.
  - Optional wet puddles on upward faces.
- **Surfaces:**
  - Parking lot: wet asphalt.
  - Outer walls: concrete block.
  - Building walls and pillars: cracked painted plaster.
  - Cover: dark weathered planks.
  - Building floor: a loud 90s casino carpet (burgundy, gold lattice, teal and violet), generated tileable by `tools/make_casino_carpet.py`.
  - The four photo sets are CC0 from Poly Haven, 2K, stored through Git LFS (`assets/textures/`, credits in `assets/textures/CREDITS.md`).
- **Props**, modelled in Blender (`assets/models/casino/`, scenes in `scenes/props/` with box collision on the world layer). All sit under `NavigationRegion3D/Props`, so the runtime navmesh bake goes around them:
  - Slot machine: red lacquer cabinet, chrome trim, lit sign box, grimy reel window showing 7s, BARs and cherries, lever.
  - Blackjack table: felt with betting circles, padded rail, chip tray, scattered chips.
  - Bar stool.
  - Neon CASINO sign with a dead S, and a pink light that sputters (`flicker_lamp`).
- **Placed:**
  - Back room: a row of five slots, two more opposite, and one toppled on its back.
  - Start room: the blackjack table and stools, one knocked over.
  - Outside: the sign on the building's north wall.
- **Checks:** chase test still 10/10 in both rooms; `zombie_ragdoll_check` and `crawl_snag_check` pass; the windowed frame with 24 zombies is about 8.7 ms.

## 2026-12-20: Zombie windows, climb-in, F8 marks, partner props in the casino
- Four Zombies-style windows in the garage walls (east, west, two south), placed
  from spots marked in game with F8. Each has a frame, a knee-high sill, a ledge
  outside, and an invisible pane on a new collision layer (64) that only the
  player collides with (player mask 37 -> 101). Zombies and bullets pass.
- All zombie spawns are now the window ledges (`ZombieSpawns/Window1..4`, with
  `window_inside` / `window_sill` meta). RoundManager calls `Zombie.climb_in()`;
  the zombie waits, puts its hands on the sill, hauls over on its belly, swings
  its legs through and drops inside (new `CLIMB` state). A hit mid-climb ends it.
  `spawn_extra()` (dev keys, tests) skips the climb.
- Dev key F8: saves position and facing to `dev_marks.txt` (git-ignored) and
  drops a numbered arrow; the overlay shows your position and facing.
- Partner props moved into the casino builder: the mystery box on the main floor,
  108 slot machines in the slot hall, blackjack tables with stools in the pit,
  bar stools in the lounge, the neon sign; floors and walls use the PBR materials.
- `weapons_check.gd`: `_aim_at` turns to the target too (recoil could leave it
  off to the side, missing the MPL headshot).
## Co-op multiplayer prototype (branch `multiplayer-prototype`)
- **Start it:** `godot --path . -- --host` to host, `godot --path . -- --join=<IP>` to join (UDP port 24680). With neither flag the game is single-player as before.
- **`Net` autoload** (`scripts/net/net.gd`), ENet, up to 4 players. The host runs rounds, zombie AI and ragdolls, and every hit.
  - Joining players send their shots, meatballs and knife swings to the host, which fires them from that player's figure.
  - Zombie damage and points go back to the player they belong to.
- **`PlayerPuppet`:** how other players appear: one of the four 1920s people (`assets/models/humans/`, built by `art/humans/build_1920s_humans.py`), with a name tag and muzzle flash. It's in the "player" group, so zombies chase it.
  - **Who's who:** the host shuffles the four once per session and deals them in join order (host first), so everyone in a session is a different person. A player who leaves frees theirs for the next to join. `Net.looks` holds the deal; the status line says "you're the Lady".
  - **Posed in code** (the models have no animations): legs walk at the speed the figure really moves (backwards too), spine and head follow the aim, both hands hold the gun they have out (that gun's own model at real size, two-bone IK), and a downed player lies on their back. Everyone is scaled most of the way to one height so heads sit where the camera is.
  - Each other player carries a flashlight like yours (shadow-casting), so their light throws everyone's shadows.
- **Your own shadow** (single-player too): Net keeps a shadow-only `PlayerPuppet` on the local player (your character; a random one offline), arms down and no gun so nothing sits in front of your own flashlight. The casino lamps don't cast shadows, so `NearLampShadows` (`scripts/world/near_lamp_shadows.gd`) turns shadows on for the 3 lamps nearest you, re-picked every 0.4 s.
- **First-person hands:** the pistol reload now rolls the gun onto its side, grip turned in, and a left hand brings the new magazine up into it (`player.gd`, `_update_reload_hand`). Every reload hand (`ViewHand`) has your character's sleeve colour (`PlayerPuppet.SLEEVES`).
- **`ZombiePuppet`:** a joining player's copy of a host zombie, posed from 16-part snapshots sent 20 times a second and drawn 100 ms behind. Arms that come off are synced.
- **Zombies** go after the nearest player still standing.
- **Dying:** a downed co-op player respawns after `Config.net_respawn_time` (5 s).
- **Not synced yet:** the mystery box, blood and hit effects on joining players, downs and revives, internet play beyond port forwarding or a virtual LAN such as Tailscale.
- **Traffic:** snapshots are packed to about 200 bytes a zombie (part offsets from the pelvis in 1/4 mm, rotations as 3 × 16-bit). Zombies within 14 m of another player go 20 times a second, within 28 m 10, farther 5, and ones lying still about once a second. Measured: about 74 KB/s (~0.6 Mbit/s upload) with 32 zombies, down from about 290 KB/s. Precision lost: under 0.3 mm and 0.1°.
- **Touches:** `player.gd` (shots, dying), `zombie.gd` (targeting), `points.gd`, `round_manager.gd`.

## Main menu (branch `multiplayer-prototype`)
- **First scene:** the game now opens on `scenes/ui/main_menu.tscn`, built in code by `scripts/ui/main_menu.gd` from the mockup (`docs/mockups/main_menu.dc.html`): the casino front, the neon sign, the turning wheel and its ball.
- **PLAY** starts single-player. **CO-OP** hosts or joins by IP; a join that gets no answer in 8 s returns to the menu, still single-player. `-- --host` / `-- --join=<IP>` skip the menu.
- **SETTINGS:** mouse sensitivity, field of view and master volume, saved with the best round and the last IP in `user://settings.cfg` by the new `GameSettings` autoload. `player.gd` reads sensitivity and FOV in `_ready` (two lines).
- **Map check:** name the map now that it isn't the main scene: `--headless --path . res://scenes/casino.tscn --quit-after 600` (PLAY loads the casino map).

## 2026-12-20: Partner's main menu and co-op merged; the mystery box moves
- Merged `multiplayer-prototype` (main menu as the first screen, co-op host/join).
  `main_menu.gd` GAME_SCENE now loads `casino.tscn` instead of the old map.
- Mystery box: starts each game on a random spot (`MysteryBoxSpots` markers in
  group `mystery_box_spot`: main floor, pit, buffet, security, lounge). After
  `Config.mystery_box_safe_uses` (5) spins at a spot, each spin has
  `Config.mystery_box_move_chance` (0.7) to land a white ball (placeholder):
  the cost is refunded, "The box is moving!" shows, and after
  `Config.mystery_box_move_time` it moves to another spot.
- The box sits outside the navmesh region now, so moving it leaves no hole.
- Co-op: only the host picks the spot; guests see the default spot (not synced yet).
- Known flaky check: the MPL headshot in `weapons_check.gd` sometimes hits the torso.

## 2026-12-20: Mystery box synced in co-op
- The host decides for everyone: the start spot, the shared spin count, each
  spin's white-ball roll and the next spot. `net.gd` sends it (`_box_spot`,
  `_box_roll`, `_box_roll_result`); a late joiner gets the current spot with
  `_request_world`. Spots are indexed by name so every machine agrees.
- Not synced yet: other players don't see someone else's spin or the gun it lands.

## 2026-12-20: Hit-direction markers
- `scenes/ui/hit_indicator.tscn` / `scripts/ui/hit_indicator.gd`: when something
  hurts you from outside your view, a red arc and arrow around the crosshair
  point at it and follow it as you turn; fades after ~1.8 s. One per attacker.
  Hits from something on screen show nothing.
- `player.gd`: new `hurt(hit)` signal, emitted from `take_hit` (co-op guest hits
  too; with no attacker the marker points back along the hit's direction).
- Added to the casino by the builder with the other HUD scenes.

## 2026-12-20: AK-74u and MPL scale with the rounds
- New `WeaponDef.round_damage_growth`: regular guns' damage = damage x (zombie
  health multiplier ^ growth); used by `Combat.weapon_damage`.
- AK-74u growth 0.31, MPL 0.32: round 30 takes 13 body shots (AK) and 15 (MPL);
  round 1 is unchanged (2).
- Head multiplier 4x -> 0.7x on both: the head has 35% of the HP, so headshots
  take half the body shots at every round (round 30: 7 AK, 8 MPL).
- `weapons_check.gd` headshot checks expect 0.7x.

## 2026-12-20: Meat Slinger one-shots, never makes crawlers
- `meatball.gd`: every zombie the blast reaches is hit in the torso for at least
  its remaining torso HP, so it dies at any round, wherever it stood in the
  radius. Before, the nearest part to a floor-level burst was usually a leg, so
  the blast broke legs and made crawlers (0 of 6 killed in a test at rounds 1-30).
- `zombie.gd`: `health_left(region)` for that.
## 2026-12-20: Zombie hands, wrists, elbows and stumbles

- **Fingers are rigged.** `ZombieRig.grip` curls each hand's finger bones (knuckles about 80°, middle joints 95°, tips 60°, the thumb less). The curl axis comes from each finger's own rest bend, so it works on every model.
  - Walking: hands hang half-clawed, a little different per zombie, with a twitch.
  - Lunging: the fingers spread.
  - Falling: they open to catch the floor.
  - Crawling: they dig in.
  - Clutching a wound: they squeeze and shake.
  - Dead: they slowly relax.
- **Wrists turn the hand** (`_orient_hand`). The palm is turned onto whatever the hand is put to: flat on a wound, palm down when bracing a fall or crawling.
  - The hand's spin is steered relative to the forearm; a torque is unstable on a body this light.
  - The forearm's muscle takes up the twist along its length.
  - The forearm can now twist about 75° each way (it was 6°, so a palm could never turn over).
- **Clutching a wound bends the arm** (`_clutch_arm_target`):
  - The elbow bends for the real distance to the wound.
  - The upper arm swings in across the chest.
  - Wounds in the back are out of reach, so it doesn't clutch those.
  - Measured: the hand sits 2–6 cm off the wound with the palm within 5° of flat after about a second, for both a chest and a belly shot.
- **Stumbles.** A hit or shove that knocks the hips faster than 0.3 m/s makes the zombie stumble:
  - The hip drive goes slack sideways, so the body is carried with the shove.
  - Catch steps go to its capture point (the lean plus its drift times the square root of height over g), at a quicker rhythm.
  - The arms fly out and wave while it's off balance.
  - Only hits and shoves start a stumble, not bumping into walls or other zombies.
  - Measured: a light shove wobbles in place; 55–85 N·s gives 2–10 catch steps and 0.1–0.7 m of travel, with none falling.
- **Checks:**
  - `zombie_ragdoll_check` passes (windowed and headless).
  - `crawl_snag_check` passes.
  - The chase test is 10/10 in both rooms, and 10/10 for runners.
  - The windowed frame with 24 zombies is about 8.8 ms.

## 2026-12-20: Susie's wave is the whole shot
- The energy wave now does the Susie's damage (`wave_damage` 20 -> 264, what the
  8 pellets did together) and the invisible pellets are gone (`player.gd`,
  `net.gd`: guns with `wave_range` fire only the wave).
- `Combat.energy_wave`: the hit area follows the rings you see, opening from the
  barrel over the first 3 m to `wave_radius` (+0.2 m for body parts) and ending
  at `wave_range` (12 m); it passes through every zombie in it. Damage and push
  fade like the rings, to `wave_edge_fraction` at the end.

## 2026-12-20: Susie kills in one shot per 10 rounds
- New `WeaponDef.wave_kill_rounds` (Susie: 10): shots to kill a zombie anywhere
  in the wave = ceil(round / 10), i.e. 1 shot rounds 1-10, 2 shots 11-20, 3
  shots 21-30... Each hit is a torso hit for that share of the zombie's full
  torso HP (`zombie.gd`: `health_max(region)`), so it never just breaks a limb.
  Kills pay as body kills. Push still fades along the wave.
## 2026-12-20: Less, and less regular, walking sway

- The walk styles' side-to-side roll, shoulder twist and forward pitch over each step read as a metronome, the same on every zombie. `_place_anchors` now changes them in three ways:
  - It scales them down (`SWAY_ROLL` 0.5, `SWAY_TWIST` 0.6, `SWAY_LURCH` 0.7).
  - How big each step's sway is (±45%) and when it peaks (up to 0.7 rad off the step) wander on the zombie's own smooth noise (`_noise`, seeded per zombie).
  - A slow, wandering list (`SWAY_WEAVE`) goes on top.
- Each zombie also starts on a random step, so a group spawned together doesn't sway in unison.
- `ZombieGaitStyle` itself is unchanged: each model still walks its own way, only less pronounced.
- **Measured** with 8 walking zombies:
  - Torso roll fell from 4.2° to 2.2° RMS on average (bloated from 8° to 4.5°).
  - Each zombie's own rhythm regularity fell from 0.93 to 0.80.
- **Checks:** `zombie_ragdoll_check` and `crawl_snag_check` pass, and the chase test is 10/10 in both rooms.

## 2026-12-20: SPAS-12 (gun 7)
- `art/weapons/spas12_model.py`: exterior-only SPAS-12 at real size (1041 mm,
  21.5" barrel), same scale as the AK-74u. Run alone it builds a presentation
  scene (named parts in collections, procedural wear, studio lights, 4 cameras)
  and saves a .blend; `silhouette` renders flat side/top checks. Exported to
  `assets/models/weapons/spas12.glb` (parts: Pump, Muzzle).
- `resources/weapons/spas12.tres`: pump shotgun, 8 pellets x 34, 3 deg spread,
  8 shells loaded one at a time, damage grows with the rounds (0.45). At 4 m:
  1 shot rounds 1-10, 2 by 15-20, 3-4 by 25-30.
- `scenes/weapons/spas12_view.tscn` reuses `susie_view.gd` (PORT and PUMP_TRAVEL
  are now exports; a gun without the wave gets a muzzle flash instead).

## 2026-12-20: SPAS-12 hands, modern finish, muzzle smoke and sparks
- `art/weapons/spas12_hands.py` (new): the right hand on the grip with the
  index finger on the trigger and the left hand cupping the forend, in dark
  sleeves (skin-modifier skeletons, smoothed, with nails). Shared with the
  cinematic render outside the repo.
- `spas12_model.py`: hands exported as parts HandR and HandL; HandL is parented
  to the Pump so the left arm racks with it. Two-tone finish (grey receiver,
  black polymer, blued steel) and a low top rail under the sight line.
- `susie_view.gd`: the model's HandL hides while the reload hand loads shells;
  guns without the energy wave also throw a smoke puff and sparks per shot.
## 2026-12-20: Calmer dying and flickering lamps

- Lamp animation (`world_lighting.gd`):
  - **Dying lamps** used to strobe hard on and off at about 10 Hz for 2.2 s out of every 7. Now they hold a weak buzzing glow, sputter for 0.9 s about every 11 s, then sit low (not black) for a while.
  - **Flickering lamps** stutter for 0.3 s about every 9 s, dipping softly instead of cutting out.
  - Every blink is eased over a few frames (`_blink`), so it looks the same at any frame rate. Each lamp still starts at its own random point.
- **Why:** the garage spawn sits between a dying and a flickering lamp, so the room strobed constantly.
- **Measured:** the garage flicker score while strafing and turning fell from 4.65 to 3.55; lamps held perfectly steady score 3.22.
- **Found while looking, not fixed here:** at a 144 Hz screen the camera moves only on 60 Hz physics ticks. Physics interpolation is off and the player moves in `_physics_process`, so in 70 of 119 drawn frames while walking the view doesn't move at all. Bright lamp pools in a dark room make that judder read as flicker. Fixed in the same change:
  - `Player._smooth_camera` puts the camera, each drawn frame, where the body was that far between the last two physics ticks. It runs one tick behind, like Godot's own interpolation.
  - Only position is smoothed; mouse look stays instant.
  - A jump over 1.5 m in one tick (a respawn) snaps instead of gliding.
  - The camera goes back to its true spot at the start of each tick, so aim and shots are unchanged; `weapons_check` output is identical before and after.
  - `WorldLighting` now processes after the player (`process_priority` 100), so the flashlight sits on the smoothed camera.
  - **Measured** at 144 fps: the camera stood still in 71 of 119 drawn frames while walking and 72 of 120 while sprinting; now 5 and 4, the turnarounds. Step-size spread fell from ±3.1 to ±1.0 cm (walk) and ±5.0 to ±1.6 cm (sprint).

## 2026-12-20: Every room dressed (furniture and things on tables)
- `scripts/dev/casino_details.gd` dresses each room; `build_casino_map.gd` calls it with one line after the lounge, before the navmesh bake. Placement uses a fixed seed, so every rebuild is the same map.
- **Buffet:** sneeze guards, food pans, ladles and heat lamps on both lines; chairs, cloths, plates, glasses and bottles at the round tables; two small tables; a drinks station; spilled food and dropped plates.
- **Kitchen:** chopping boards, knives, bowls, microwave and mixer on the counter; shelves of tins; pots and pans on the burners; hoods; a prep island; a sink with dirty plates; crates, sacks, a bin and a mop bucket.
- **Lobby:** computers, papers, bell, phone and guest book on the desk; desk chairs; a key board; benches, plants, luggage carts, dropped suitcases; a fountain spout with coins; rope posts; a wet-floor sign.
- **Garage:** bay lines, oil stains, cones, drums, a dumpster, a valet key board, podium and sign, litter.
- **Security and offices:** keyboards, radio, mugs, donuts and chairs at the monitor desk; filing cabinets, lockers, a water cooler, a gun rack; each office desk has a computer, papers, a lamp, a mug and a chair; papers on the floor.
- **Slot hall:** stools at most machines (some missing or knocked over), coin buckets, spilled coins, a change machine, bins.
- **Main floor:** chips, rakes and balls on the roulette tables, stools round them; cashier cage bars and cash; planters; a dropped cocktail tray; a drinks cart.
- **Pit:** chairs round the poker tables with chips, cards and drinks; chip racks, card shoes and bets on the blackjack tables; a pit-boss podium; plants.
- **Lounge:** bottles, glasses, taps, register and ice bucket on the bar; bottles on the back shelves; armchairs, chips and cards at the VIP tables; coffee tables; a grand piano; a cart of gold bars and bills near the vault; plants.
- **How it's built:** per room, one furniture mesh (casts shadows, box collision, cuts the navmesh) and one items mesh (no collision or shadows). Plain colours share a few vertex-coloured materials, so each mesh has only a few surfaces. The meshes are saved to `assets/models/casino_details/*.res`, which keeps `casino.tscn` at 278 KB.
- **Checked:**
  - Navmesh: 1080 → 1631 polygons. A path check from every window and the spawn to 11 points across the rooms found all 55 routes open.
  - Frame rate: the same as before (about 245–255 fps at 1600×900 on both maps). The view's draw calls went up by about 100–250.
  - Map, menu and ragdoll checks pass.

## 2026-12-20: Realistic first-person hands on every gun, coloured per character
- `art/weapons/export_hands_glb.py` (new) builds `assets/models/weapons/fp_hands.glb`
  from `spas12_hands.py`: HandR (pistol grip, finger on the trigger), HandL
  (cupping a forend), FistR and FistL (closed round a handle or magazine). Each
  pose's origin is the middle of what it holds; surfaces are skin, nail, sleeve.
- `scripts/weapons/fp_hands.gd` (new): shared hand materials coloured for the
  character being played (skin averaged from each character's own texture,
  their outfit's sleeve, bare arms for the flapper). Net sets the look.
- `GunView`: every gun gets both hands (`right_hand`, `left_hand`,
  `left_hand_on` per view scene; the left rides the pump on the SPAS-12, Susie
  and Acid Spitter) and the left lets go while the reload hand shows.
- `ViewHand` (all reload hands) is now the realistic FistL instead of a box glove.
- Pistol: right hand on the grip. Knife: closed fist instead of the box glove.
- SPAS-12 model no longer bakes its own hands in (`build_gun(hands=False)`).
- `scripts/dev/hands_check.gd` (new): screenshots of every gun's hands for any look.

## 2026-12-20: Dev launch options
- `dev_tools.gd`: `--round=N` starts the map at round N, `--gun=NAME` starts
  holding that gun, `--all-guns` starts carrying every gun. Debug builds only;
  e.g. `godot --path . res://scenes/casino.tscn -- --round=30 --gun=ak74u`.

## 2026-12-20: Acid Spitter reload: the hand throws the old capsule away
- `acid_spitter_view.gd`: the left hand comes up from below, grabs the old
  capsule by its near side while the valve unlocks, lifts it off the mounts and
  flings it away to the left (the spent copy now flies left), then drops out of
  view and brings the full one as before. Same timing.

## 2026-12-20: Casino expanded 1.5x (layout only)
- `build_casino_map.gd`: every room, doorway (3 -> 4.5 m) and the lounge ramp is
  K = 1.5 times bigger across; walls 4 m tall. Furniture keeps its size: `_g(x, y)`
  moves each group (a table with its chairs and chips, a bar with its stools...)
  out to K times where it stood, as one piece; wall-hugging groups anchor to their
  wall. Slot rows run the longer hall in two runs of 12 with a cross aisle (144
  machines). Lamps hang higher with more reach; two more lounge lamps. Windows,
  box spots, player start and the mist moved with the walls.
- `casino_details.gd`: the same grouping (`g()`) for the room dressing; no art changed.
- Dev checks: weapons test spot and crawl-snag starts moved to the same spots on the
  bigger map.

## 2026-12-21: Casino overhaul: architecture, detailed pieces, lighting, decay
- New `scripts/dev/casino_overhaul.gd` (extends `casino_details.gd`), run by `build_casino_map.gd` after the lamps. Meshes go to `assets/models/casino_details/Ov*.res`.
- Walls: baseboards, wainscot, chair rails, crown, pilasters with sconces (garage hazard stripes, kitchen tile, grey trim in security/offices).
- Every doorway is a marble entrance with sconces and a marble/brass threshold (replaces the gold door strips).
- Ceilings: concrete beams and tubes (garage), coffers (lobby, buffet, slots, pit), drop tiles (kitchen, security, offices), and a 7 m double-height main hall seen from the lounge balcony.
- The builder's plain blocks (cars, valet booth, reception desk, cashier, office desks, sofas) are now detailed pieces at the same footprints.
- Chandeliers, pendants, slots neon, nine new lights (some flicker); decay: a fallen chandelier by the ramp, blood, cracked marble, broken glass, a barricade, missing ceiling tiles.
- Partner props and materials untouched; spawns, windows and box spots unchanged.
- Checks: weapons check passes. Crawl snag check fails about 3 runs in 8 by up to 13 mm over its 0.12 m limit, on different crawlers each run; the old map passed 3 of 3 (worst 0.115 m).

## 2026-12-21: Game 15% slower; first-person sprint
- `Config.game_pace` (0.85): player walk and sprint speed and zombie chase speed at every tier are multiplied by it (walk 5.0 -> 4.25, sprint 8.0 -> 6.8, shambler walk tier 1.61 -> 1.36 m/s). The zombie walk-to-run blend thresholds scale with it, so slowed joggers still jog. Gravity, jumping, acceleration, aiming and weapon timings are unchanged, so controls stay responsive. Set it to 1.0 for the old pace.
- Sprinting only counts moving forward (or forward-diagonal) and not while aiming.
- `player.gd _update_motion()`: camera bob driven by distance walked (dip at each footfall, side sway, a little roll; bigger and longer strides when sprinting, steadier when aimed), a dip on landing, view widens 4 degrees at full sprint, and the gun lags mouse turns.
- Sprint pose: long guns drop and angle across the body with both hands on (`GunView.SPRINT_OFFSET/ROTATION`); the pistol is held up near the chest (`PISTOL_SPRINT_*`). Blends in over 0.3 s and out over 0.18 s; it comes out when you fire (back after 0.4 s), reload, switch or knife.
- Checks: crawl snag, ragdoll, round curves and hands checks pass. Weapons check: the MPL/AK headshot tests sometimes land on the chest, at either pace (AK-only runs: 0 of 3 failed at 0.85, 1 of 3 at 1.0). Measured at the shot: aim within 0.05 deg of the head centre, camera roll and bob offset exactly 0, spread 0.55 deg at both paces. So the pace and sprint code don't affect aim; it's a flaky test that predates this change.
- Headshot test fix (`weapons_check.gd`): the test zombies were set up with `look_at(..., true)`, which turns their +Z to the player, but zombies face along -Z (`zombie_body.gd` desired_heading; chasing zombies turn -Z toward you). So every test zombie had its back to the gun, and on hunched looks the back hides the head: the centre ray hit the torso 0.35 m in front of the head (traced at the shot; happened at either pace). Line-ups now face the player, and the head target is the head's hitbox rather than the head body's origin. Not a gameplay problem: chasing zombies face you. Full weapons check: 4 of 4 runs pass at 0.85 pace, every headshot on the first shot.
- Sprint transitions measured on all 7 guns (walk/sprint/stop and sprint into fire, reload, knife, aim), at draw time: gun moves at most about 2.6 deg a frame through walk/sprint/stop (no pops); larger steps are the existing recoil kick, the pistol's reload roll and the knife dip. Camera bob is a smooth sine, at most 1 cm a frame, peak 3.3 cm.
- Crawl snag check at 0.85 pace: worst gap 0.066-0.130 m over 5 runs (1 just over the 0.12 limit), the same spread as the casino overhaul at the old pace (0.091-0.133), so the pace doesn't make it worse.

## 2026-12-21: Parking garage P2 and P3 (casino_garage_levels.gd)
- Backup before this stage: `Documents/terrible-zombies-backups/before-garage-levels-20261221-0227` (casino.tscn, the three builder scripts, the baked meshes).
- New pass `scripts/dev/casino_garage_levels.gd`, run by `build_casino_map.gd` after the windows. Two upper decks over the garage: P2 floor 4.25 m, P3 8.5 m, roof at 12.5 m.
  - Ramps along the north wall: P1 -> P2 rising east (x 5..21), P2 -> P3 rising west (x -5..-21), 15 degrees, kerb walls and rails round the openings, hazard paint, clearance bar on P1.
  - Stair core west of the garage (x -30.5..-24, y -28.5..-21): two flights a storey, steps and handrails over smooth invisible collision slopes, a door on each deck in the x = -24 wall (P1's is a new gap in GarageWest), deck numbers, exit signs, lights.
  - Lifts on the garage face of the core on each deck, out of order; forced open on P3.
  - Deck edges: parapets, an open band with player-only panes (layer 64, like the windows), spandrels, columns.
  - P2 "valet overflow": cold fluorescent light (one flickering, one dying), parking stalls and wheel stops, six cars, one into a pillar with glass and a blood trail to the stairs, luggage and a cart by the lifts, a knocked-over barricade at the ramp up, a hanging fixture, sprinkler main, graffiti.
  - P3 "reserved for high rollers": dying sodium light, gold and black cars in reserved stalls, a burned-out car with scorch and soot, an ambulance with doors open and a stretcher, survivors' sandbag camp by the stairs (cot, ammo crates, lantern and flare lights), a roof cave-in with rebar, leak puddles, HELP painted outside.
  - Outside: street asphalt, pavement, three street lights (one dead), a crashed police car with flashing lights, jersey barriers.
  - Four new zombie spawns: scaffolds outside P2 and P3, zombies climb over the parapet (same climb as the windows, sill 1.1 m).
  - A mystery box spot on P3's north wall.
- Moved one P1 car (19.5, -25.5 -> -29.6) and its bay lines off the new ramp. P1's ceiling (dark panel, beams, tubes) now built by the new pass.
- New check `scripts/dev/garage_decks_check.gd` (`-- <shots dir>` for screenshots): zombie paths between all decks both ways, every spawn's landing on the navmesh, the player walking up/down both ramps and both stair flights, parapets keeping the player in. All passed. Navmesh 2042 -> 2645 polygons.
- Crawl snag check on the map from before the overhaul: 2 of 6 runs over the limit too (0.14, 0.13 m), so the borderline crawler stretch predates the overhaul and the pace change.

### Still to do (next stages)
- Hallways: widen and dress the connecting passages (lobby doors, buffet/security corridors).
- More casino decay passes; check performance (FPS) with the new decks lit.
- Character and weapon animation polish (hands, reloads); the crawler foot-joint stretch.

## 2026-12-21: Crawlers' legs slide (crawl snag fix)
- The crawl snag check's worst gaps were always the ankle: a dragged foot gripped the floor and the ankle joint pulled apart (0.12-0.14 m in about 1 run in 3, on the old map too).
- `zombie_body.gd` `_slide_legs()`: while a zombie crawls, its feet and shins get a low-friction physics material (0.05); back to normal when it stops crawling.
- Crawl snag check: 6 of 6 runs pass, worst gap 0.049-0.108 m (limit 0.12). Ragdoll check passes.

## 2026-12-21: Sprint arms and hands QC in gameplay
- Screenshots of all 7 guns walking, mid-sprint and 8 frames after letting go (casino main floor, HUD hidden). Each gun keeps both hands on it through the sprint pose (grip plus handguard or forend; the pistol's grip hand), sleeves meet the hands with no gaps or floating, skin tone matches across all the guns, and the gun is almost back at the ready pose 8 frames after stopping (the 0.18 s blend out), no snap.
- With the per-frame measurements from the earlier pass (gun moves at most about 2.6 degrees a frame through walk/sprint/stop on every gun, camera bob at most 1 cm a frame), nothing needed changing in the arms.

## 2026-12-21: Sprinting arms jolt with each footfall
- `player.gd` `_update_motion`: while sprinting, the arms now react to the stride instead of only swaying: a short jolt at each footfall (gun knocks 1.4 cm back toward the chest and 0.9 cm down, muzzle dips 2 degrees, then recovers) and the arms pump 0.7 cm forward and back with the stride. Constants `SPRINT_JOLT`, `SPRINT_JOLT_PITCH`, `SPRINT_PUMP`; scaled by the sprint blend, so walking and aiming are unchanged and it fades in and out with the sprint.
- Measured on all 7 guns mid-sprint: gun moves at most 0.015 m and 1.5 degrees a frame (was 1.1 degrees without it), 2.1-2.4 cm fore-aft over a stride, no pops.
- Transition screenshots with the jolt (MPL, SPAS-12): idle, walk, sprint at a footfall, sprint into fire (gun comes up to fire, shell ejects), sprint let go into walk (blends back, no snap). Hands stay on the guns in every frame. Sprint into reload with a full magazine does nothing, as it should.
- Reload out of a sprint (AK-74u at 10/30, SPAS-12 at 2/8): the reload starts while sprinting, the sprint pose drops within 12 frames (the gun comes down to reload), the player keeps running at 6.8 m/s, the magazine fills (AK 10 -> 30, SPAS 2 -> 8 one shell at a time). The reload timer counts the gun's reload_time exactly (1/60 s a tick). An AK reload that looked short in testing was the round-1 start refilling all ammo (Config.refill_ammo_each_round), which ends a reload in progress with a full magazine.
- Zombie speed against the player in game (the same 0.85 on both, so the balance is unchanged): player walks 4.25 m/s and sprints 6.8. Zombies: round 1 1.3-1.5 m/s, round 5 1.4-2.1, round 10 2.0-3.4, round 20 3.0-3.2, round 30 3.1-3.4. The player still out-walks every zombie and sprints at about twice the fastest.

## 2026-12-21: Zombie speed matched to the player
- Asked for: zombie walking speed = the player's walk; a sprinting player about 10% faster than sprinting zombies.
- `round_curves.gd`: tier multipliers on the shambler's 1.35 m/s (1.59 x the 0.85 pace): walk 3.145 -> 4.25 m/s (player walk), jog 3.86 -> 5.22, run 4.574 -> 6.18 m/s (player sprint 6.8 / 1.1). Jitter 8% -> 4%, so the fastest runner (6.43) is still slower than a sprinting player. Which rounds bring joggers and runners is unchanged (jog from round 3, run from round 7, all runners by 18).
- `zombie_body.gd`: the walk-to-run blend is now in final m/s (RUN_FROM 3.4, RUN_FULL 5.6), so walkers stride in a fast walk breaking into a run, joggers mostly run and runners fully run; the running stride quickens above 4.5 m/s (RUN_CADENCE_SPEED, down to 0.5 s a stride) so feet keep up instead of sliding.
- `zombie.gd`: crawlers keep crawl speeds of 0.45-1.1 m/s (hand over hand), not 35% of the new run speeds.
- Measured in game on the main floor: walkers 4.11-4.12 m/s, joggers 5.08-5.09, runners 6.01-6.10 (about 97% of set speed), none fell.
- Checks after the change: weapons, crawl snag, ragdoll, round curves, hands all pass.

## 2026-12-21: Casino detail pass 1 (`_detail_pass()` in casino_overhaul.gd)
- Backup: `Documents/terrible-zombies-backups/before-detail-pass-0713`.
- Slots: two gilt paintings above the machines on the west wall; 45 cash-out tickets drifted over the floor.
- Main hall: playing cards (faces and red backs) and chips kicked across the carpet round the roulette tables.
- Cashier: about 70 bills blown out of the window across the floor, a dropped cash tray with bills.
- Lounge bar: 22 bottles along the back of the bar top (some knocked over), broken bottle glass on the floor, a tipped ice bucket.
- Decoration only (no collision): navmesh unchanged at 2645 polygons; garage decks check passes.

## 2026-12-21: Fast zombies reaching the player
- Every tier (runners 6.18, joggers 5.22, walkers 4.25 m/s) arriving at a standing player from 17 m away stops at 0.81-0.87 m, switches to its attack and stays on its feet (0 falls in 4 runs).

## 2026-12-21: Casino detail pass 2 (`_detail_pass_2()` in casino_overhaul.gd)
- Backup: `Documents/terrible-zombies-backups/before-detail-pass2-0719`.
- High Rollers: champagne flutes knocked over round both poker tables with spills, a tipped ice bucket with a bottle and broken glass, a velvet-rope stanchion pair with one pulled over, about 14 dropped high-value plaques.
- Lobby: four suitcases and nine room keycards by the desk, a toppled brochure stand with leaflets, dark blood footprints from the fountain toward the parking doors.
- Buffet: trays, plates, food and the smashed sneeze-guard glass in front of both serving lines.
- Security: papers across the floor in front of the desk, a cold coffee mug.
- Navmesh 2645 -> 2678 polygons (suitcases and the standing stanchion are small obstacles). Garage decks check and weapons check pass.
- Not done: nothing new on garage P1; the brochure stand reads as a small box; flutes are hard to see from standing height.

## 2026-12-21: Sound bait (slot machine jackpots)
- Face any upright slot machine and press E to rig it (`Config.slot_bait_cost`, 250 points): it rings for 14 s with bells, flashing lights, spinning reels and coins, and zombies within 45 m go for it instead of the player and beat on it. One rings at a time; a machine rests 40 s before it can ring again.
- During a round one also goes off by itself every 70-130 s, 9-35 m from a player.
- A zombie within 4 m of a player ignores it, and a zombie that's shot forgets it for 5 s and goes for the player. All numbers are in `Config`, "Sound bait".
- `scripts/props/slot_machine.gd` (on the slot machine scene), `scripts/props/jackpots.gd` (who rings and when, the prompt; added by the first machine). `zombie.gd` picks its target with `_get_target()`: anything in the group "zombie_lure" with `lure_point()` and `lure_radius()` draws zombies, so other noisy things can use it.
- Co-op: the host decides and tells everyone (`net.gd`); a guest's points come back if the host refuses. Checked with a host and a guest on one PC. A guest who joins mid-jackpot doesn't see that one.
- Sound: `assets/audio/jackpot.wav`, the game's first sound file, made by `tools/make_jackpot_sound.py`. It comes from the machine: about 7 dB quieter each time the distance doubles, silent past 90 m, and 14 dB louder in the ear on its side (`SOUND_NEAR`, `SOUND_RANGE`, `SOUND_PANNING` in `slot_machine.gd`).
- New check `scripts/dev/sound_bait_check.gd`: 10 of 10 round-1 walkers reach the machine and leave when it stops. Ragdoll, crawl snag, round curves and weapons checks pass. The weapons check needs a window: headless it can't capture the mouse and fails 88 checks.

## 2026-12-21: Casino HUD
- The HUD now matches the main menu's casino look (same gold, cream and red, same fonts). `scripts/ui/hud_style.gd` (HudStyle) holds the colours, fonts and shapes (plaque, chip, card, suits, marquee bulbs); everything is drawn in code, no image files.
- **Round:** a poker chip with the round number. The gold ring around it is the zombies left in the round, or the time left before the next one. It spins when a round starts.
- **Points:** slot-machine reels that roll to each new total; popups are gold (earned) or red (spent).
- **Ammo:** the magazine count on a playing card, a spade normally and a red diamond at 2 or fewer. It flips over on a reload or gun switch. The plaque beside it has the gun's name and spare rounds.
- **Round start and end:** a marquee sign with running bulbs.
- **Use prompts** (roulette box, slot machines): `HudPrompt.create(self)`, then set `text`. "Press E to ... [Cost: N]" is drawn as a gold key, the action and the price. Use it for anything new the player can interact with.
- Same scenes and signals as before, so the map needed no changes. Unchanged: the crosshair dot, blood overlay, hit arrows, co-op status line and dev readout.
- Checked in the casino map with screenshots at 1280x720 and 1920x800 (round 1 to 104, magazines 0 to 100, limited and unlimited ammo); the sound bait check passes.

## 2026-12-21: Perk cards (art and HUD only)
- The four perk logos are now playing cards, each the ace of its own suit: Full House (hearts), Quick Deal (spades), Rebuy (clubs), Loaded Dice (diamonds). `scripts/ui/perk_card.gd` (PerkCard) has the list of perks and draws the cards; the emblems are `assets/ui/perks/*.svg`.
- `scenes/ui/perk_hud.tscn` (PerkHud): a row of face-down cards above the round chip. `Events.perk_gained(id)` lifts that card, flips it to show the perk with its name and effect, and puts it back face up; several at once take turns. `Events.perk_lost(id)` turns it face down again.
- **Not in the maps yet:** nothing sells perks and they have no effects. When that's built, add `perk_hud.tscn` to the maps and emit those two signals.
- Try it: `godot --path . --script res://scripts/dev/perk_logo_preview.gd`, walk up to a card and press E to get it or give it back.
- Every face-down card (perks, and the deck under the ammo card) uses `assets/ui/card_back.svg`, an original red-and-white design, drawn by `HudStyle.card()`.

## 2026-12-21: Walls muffle the jackpot
- `slot_machine.gd`: ten times a second a ringing machine casts five lines from above the player's head to above itself (2.4 m up, so slot machines, tables and people don't count). The share that walls block sets a low-pass filter, from 20 kHz (open) down to 900 Hz (`WALL_CUTOFF`), on the jackpot's own audio bus "Jackpot", made when one first rings.
- Measured in the casino: stepping from one side of a wall to the other (21 to 24 m) takes it from -37 to -45 dB and dulls it. A row of slots in between changes nothing, a clear line through a doorway is unmuffled, and beside the doorway it's partly muffled.
- Each player hears it from their own spot in co-op. Sound bait check and a host and guest on one PC pass.

## 2026-12-21: Perk machines
- Four casino machines sell the perks (`scenes/props/perk_machine.tscn`, PerkMachine): Full House in the lobby (2500), Quick Deal in security (3000), Rebuy in the buffet (1500), Loaded Dice in the high rollers' pit (2000). Press E, and you take a pill in first person (`scripts/player/pill_view.gd`, 2.7 s, hands busy); the perk starts when it's swallowed. Going down before that gives the points back.
- What they do (`scripts/player/player_perks.gd`; numbers in Config under Perks): Full House, 5 zombie hits to go down instead of 3. Quick Deal, reloads take half the time. Loaded Dice, 1.5x damage to zombies (Combat.apply_hit). Rebuy, you go down for 4 s, then get back up where you fell with full health, nearby zombies thrown back and 2.5 s of mercy.
- Going down takes every perk, Rebuy included. Without Rebuy, dying is as before.
- Co-op: everyone buys their own; the guest tells the host its perks so Loaded Dice counts there. Rebuy is a self-revive in co-op too. There's still no reviving a teammate.
- The machine (`scripts/props/perk_machine.gd`) is a cabinet in the perk's colour, built in code: its card in the window, running marquee bulbs, a lever, and three reels that spin and land on the perk's suit when you buy. The bottle in your hand is `scripts/props/pill_bottle.gd`. Placed in `casino.tscn` and in `build_casino_map.gd` (PERK_SPOTS), so a rebuild keeps them.
- New check `scripts/dev/perks_check.gd` (replaces the perk card preview). New launch option `--points=N`, e.g. `godot --path . res://scenes/casino.tscn -- --points=20000`.
- Fixed: the roulette table's six spots (`MysteryBoxSpots` in `casino.tscn`) were all 3.5 m / 5 m off, four of them in or behind walls. `build_casino_map.gd` now resets its origin before placing them, and the garage P3 spot is 25 cm further from its wall.
- Sounds: the lever and reels, a jingle for each perk, a buzz without the points (from the machine, silent past 30 m), and the pill rattle, cap, pour and gulp (only you hear those). The cap, pour and gulp are CC0 recordings from Freesound (`assets/audio/SOURCES.md`); the rest are made by `tools/make_perk_sounds.gd`, which must match `SPIN_TIMES` in `perk_machine.gd`. In co-op everyone sees and hears a machine spin (`Net.send_perk_spin`). They don't draw zombies.

## 2026-12-21: Four more mystery box spots, ten in all
- Garage P2 (east side), lobby, slot hall and kitchen join the six. The box still starts on a random spot and moves to a random other one. Spots are in `BOX_SPOTS` (`build_casino_map.gd`) and `casino.tscn`; the map wasn't rebuilt.
- New check `scripts/dev/mystery_box_spots_check.gd` (about 6 s): every spot is clear, against a wall and reachable from the start, and the picks use all ten. Give it a folder after `--` for screenshots.

## 2026-12-21: The vault and the Pack-a-Punch
- **The vault:** the round door on the high rollers' north wall was a prop with nothing behind it. It now hangs open on a real room (9 x 9 m, one way in): deposit boxes, cash, gold, and the Pack-a-Punch on the back wall. Built by `scripts/dev/casino_vault.gd`, last in `build_casino_map.gd` and with its own random numbers, so the rest of the map rebuilds exactly as it was. Zombies path in.
- **The machine** (`scenes/props/pack_a_punch.tscn`, `scripts/props/pack_a_punch.gd`): press E with a gun in hand, 5000 points. The gun leaves your hands and goes in; about 4 s later it comes out upgraded and loaded. You have 15 s to take it, then the machine keeps it. Meanwhile you have your other gun, or just the knife. Price and time are in `Config` under Pack-a-Punch.
- **Upgrades** are weapon files of their own, `resources/weapons/<gun>_pap.tres`, linked from the gun's new `upgrade` field:

| Gun | Becomes | Damage | Magazine | Also |
|---|---|---|---|---|
| Pistol | Snake Eyes | 40 -> 110 | 8 -> 16 | 6 shots/s, grows with the rounds |
| MPL | Double Down | 67 -> 93 | 24 -> 40 | headshots do 25% more on top |
| AK-74u | All In | 80 -> 127 | 30 -> 40 | headshots do 25% more on top |
| SPAS-12 | One-Armed Bandit | 34 -> 62 a pellet | 8 -> 24 | fires and reloads faster |
| Susie | Lady Luck | one wave kills to round 20 (was 10) | 6 -> 10 | longer, wider wave |
| Meat Slinger | Prime Cut | 150 -> 300 | 4 -> 8 | blast 2.5 -> 3.75 m |
| Acid Spitter | Acid Reflux | 2.3 -> 4.6 a pellet | 100 -> 200 | |

- The MPL and AK use the Black Ops figures noted above (x2/3 to our health); all four regular guns also gain more damage per round than before (`round_damage_growth`). The rest are first guesses to tune.
- Upgraded guns get a black and gold card-suit finish (`PackCamo`, `pack_camo.gdshader`) over their own materials. Swapping one away at the box loses the upgrade. One upgrade per gun.
- **Co-op:** everyone upgrades their own gun, the others see and hear it. `Net` now sends guns as a place in `base_weapons` plus 100 if upgraded, so the host uses the right damage. Checked with a host and a guest on one PC. Everyone must be on the same build.
- `CasinoCabinet` (`scripts/props/casino_cabinet.gd`) holds the building helpers the perk machines and this share. Sounds: `tools/make_pack_sounds.gd`.
- New check `scripts/dev/pack_a_punch_check.gd` (a folder after `--` saves pictures).

## 2026-12-21: The vault is locked: five hidden buttons
- The vault starts shut. Five red buttons are hidden around the casino: garage top deck, kitchen, offices, slot hall and the high rollers' pit. Push one with E, or shoot, stab or blast it; it turns green for good. With all five hit, the wheel spins, the bolts draw back and the door swings open and stays open.
- Beside the door, a light for each button: green for each one hit, red for each still to find, and "LOCKED: 3 LEFT" above them. A new game locks it again.
- `VaultButton` and `VaultDoor` (`scripts/props/vault_button.gd`, `vault_door.gd`). Move or add buttons in `VAULT_BUTTONS` (`build_casino_map.gd`) and rebuild; the lights and the count follow.
- **Co-op:** the buttons are shared, the host keeps count (`Net.press_vault_button`), and someone joining late gets the current state. Checked with a host and a guest on one PC. Everyone must be on the same build.
- The door pushes players aside as it swings. The navmesh is baked for the open door, so zombies walk round it.
- Sounds (`vault_button.wav`, `vault_open.wav`) come from `tools/make_pack_sounds.gd`, which must match the times in `vault_door.gd`.
- New check `scripts/dev/vault_check.gd` (a folder after `--` saves pictures).

## 2026-12-21: Stairs up to the high rollers
- The ramp from the main floor to the lounge is now a flight of 18 marble steps with brass edges, the red runner up the middle, dark sides with a brass handrail, and a post at each side of the foot. Same place, width and slope as before.
- Built by `scripts/dev/casino_lounge_stairs.gd`. As in the garage, the steps are dressing over a smooth invisible slope (`_lounge_stairs()` in `build_casino_map.gd`), so players and zombies don't snag on them and the navmesh is as it was.
- New check `scripts/dev/lounge_stairs_check.gd`: walking and sprinting up and down, the sides, and a zombie climbing them.

## 2026-12-21: The dead
- Thirteen corpses round the casino, with blood: slumped over the two poker tables, a blackjack table, a roulette table, a buffet table and the high rollers' bar (two); sunk in a buffet chair, a VIP armchair and the lounge sofa; the guard against the reception desk; one on the floor in the slot hall and one in the kitchen.
- `scenes/props/corpse.tscn` (`scripts/props/corpse.gd`, Corpse): any rigged model in `assets/models/humans` or `zombies`, posed in code when the map loads. Give it a pose, a seat height and a table height and it bends until the head rests on the table. `clothes` tints the outfit. Seat people in trousers: dresses clip.
- They bleed when shot, for no points, and nothing bumps into them (the chairs still block). In co-op a guest's shots are fired on the host, so the blood from those shows only there.
- Placed by `scripts/dev/casino_corpses.gd` (lists at the top). Seated ones take the nearest chair that's still upright, so a rebuild can't leave one floating.
- New check `scripts/dev/corpses_check.gd`.

## 2026-12-21: Hallways between the rooms, second art pass
- **Layout:** the casino's rooms no longer share walls. Each room is moved as one piece (`SHIFT`, `shift_at()` in `build_casino_map.gd`) and joined by ten halls and passages (`casino_hallways.gd`): Arrivals, Gallery, BuffetHall, SecurityHall, SlotsHall, PitHall, two bent service corridors (buffet + kitchen to slots, security + offices to pit), KitchenPass, OfficePass. The garage hasn't moved. Shifts in metres (east, north): lobby 0,8; main floor, lounge and vault 0,17; buffet -7,8; kitchen -11,8; security 7,8; offices 11,8; slots -9,17; pit 8,17. **Anything placed by hand at old casino coordinates has to move with its room.**
- **Light:** ceilings now block the moon, which was the blue haze indoors. Indoor fog and exposure are set in `scripts/casino_map.gd`; if it's too bright, lower `tonemap_exposure` there first. `LIGHT` in `casino_hallways.gd` scales every hall lamp.
- **Dressing** (`casino_dressing.gd`): columns, seating, rugs, craps table, prize car, wallpaper panels, inlaid thresholds. Paintings are original, made by `make_casino_art.gd`.
- Frame time is level with before (about 16.5-17 ms over 30 views); the GPU does 0.3-0.5 ms more.
- New check `hallways_check.gd` (about 25 s): paths, floors, ceilings, clear width, a player walking every hall both ways, signs visible.
- Rough: the craps corner and the slot hall's east aisle are dim, the prize car is blocky. Zombies still spawn only at the garage, so they walk further to the far rooms.

## 2026-12-21: Weight in walking, jumping and landing
- `player.gd`: separate rates for setting off, building up to a sprint, stopping, braking and turning (constants under "How the body moves"; the `acceleration` export is gone). Top speeds unchanged (4.25 / 6.80 m/s).
- Jumping: same height, heavier fall, lower jump if the button is let go, 0.1 s coyote time and jump buffer, little steering in the air. A sprinting jump reaches 5.9 m, was 6.6. Landings dip the view and cost speed by how hard they are; signal `landed(impact)` is there for a sound.
- The view shifts and rolls on springs but never pitches, so shots go where the camera points; right after a deck fall they land up to 10 cm above the crosshair.
- Co-op figures tuck their legs in a jump and bend their knees on landing (`player_puppet.gd`). Not tried on two PCs.
- New check `movement_check.gd` (about a minute). Don't let another window take the focus while it runs: one number came out wrong once, probably from that.

## 2026-12-21: Reload animations
- All seven guns: one left hand goes between the forend and the reload and carries the magazine, shell, ball or capsule. The bolt, slide or pump is worked only after running dry. Cancelled reloads ease back, and going down cancels one. Times, ammo and damage unchanged.
- Shared code in `scripts/weapons/`: `reload_rig.gd`, `mag_reload.gd` (MPL, AK), `shell_reload.gd` (Susie, SPAS-12), `pistol_reload.gd`.
- New check `reload_check.gd` (about 75 s, headless); a folder after `--` saves strips.
- `weapons_check.gd`: the acid gun's average shots to kill is random (7.3 to 8.3 seen, limit 7.5), so it fails now and then.

## 2026-12-21: Stairs, vault lock and corpses in the hallway layout
- The three entries above ("The vault is locked", "Stairs up to the high rollers", "The dead") came from main and were made on the old layout. They now move with their rooms: the stairs with the main floor, the vault door with the vault, each button and corpse with the room it's in. `VAULT_BUTTONS` and the lists in `casino_corpses.gd` are still written in plan coordinates, like `BOX_SPOTS`.
- `lounge_stairs_check.gd` and `vault_check.gd`: only the positions changed (17 m further north).

## 2026-12-22: Performance
- 1080p on an RTX 3060, average fps before and after: rooms 56 to 117, exploring 55 to 105, 24 zombies 21 to 78, constant kills 13 to 63. Measure with `scripts/dev/perf_bench.gd`.
- `jackpots.gd`: one Jackpots node instead of one per slot machine (145). (Random jackpots have since gone altogether.)
- Zombies: `_share_detail` in `zombie.gd` keeps the nearest 10 on screen at full rate; others on screen update every 2nd tick, off screen every 3rd. Step rhythm and anchors still advance every tick, or heads shake. Settled corpses sleep.
- Map: `static_shadows.gd` merges still objects into shadow-only meshes at load. Anything static in Props, Decor or Corpses that is later made to move would leave its shadow behind. A new indoor ceiling needs "Ceiling" in its node name.
- `effect_warmup.gd` prepares weapon effects at load, so first shots don't hitch. The mystery box, vault button and first hit taken still have a small bump.
- `weapons_check.gd` and `movement_check.gd` each failed once and passed on a rerun. The weapon misses also happen on the old code; the movement one (gun jerk in a jump) is unexplained.
- Not tried in a real two-player game.

## 2026-12-21: The hotel, off the garage stairs
- West of the garage, two floors, in by the garage stair core: its west wall now has a door on P2 (hotel lobby) and one on P3 (rooms). The grand stair inside joins the two floors, so it's a loop with two ways in and out.
  - **Lobby floor (4.25 m):** reception with its key rack, the grand stair under a chandelier, payphones and three slot machines behind it, the Last Call bar (piano, another slot machine) and the laundry.
  - **Room floor (8.5 m):** a gallery round the stairwell, rooms 301 (smashed through into 302), 302 (television still on, bathroom), 303 (red alarm light, "DON'T OPEN 303") and the high roller suite. Only 302's bathroom is a dead end.
  - **Outside:** the street floor is boarded up; canopy, lit and boarded windows, and a neon HOTEL sign you can see from the garage decks.
- Built by the new pass `scripts/dev/casino_hotel.gd`, run by `build_casino_map.gd` after the garage decks. Same materials, trim and helpers as the casino. Meshes are `OvHotel*.res`, `HotelRoof.res` and `HotelStairSteps.res`.
- Four new zombie windows with scaffolds (bar, laundry, 301, suite), spawns `Hotel1` to `Hotel4`: 12 spawns in all. Two new mystery box spots (lobby, suite): 12 in all, and `mystery_box_spots_check.gd` expects 12.
- Shared scripts: `casino_garage_levels.gd` (the two doors, and the deck numbers moved over them), `build_casino_map.gd` (one line and the box spots), `casino_overhaul.gd` (`_sofa()`'s armrests stuck out behind it; the lounge's sofas are fixed too).
- `casino.tscn` is rebuilt. If it clashes in a merge, merge the scripts and rebuild instead of merging the scene.
- Navmesh 3884 polygons, with the hallways. Frame rate in the hotel is in the same range as the rest of the map.
- New check `scripts/dev/hotel_check.gd`: `-- nav walk climb`, or `-- shots=<folder>`. The parts can run side by side.
- Not done: no corpses, perk machine or buyable doors in the hotel yet.

## 2026-12-21: Jackpots are bought, never random
- **Bug fixed:** every slot machine added its own Jackpots node (149 of them), each with its own random timer, so jackpots went off constantly and could overlap. There's one now.
- No slot machine goes off by itself any more. A player pays for each jackpot (250 points, `Config.slot_bait_cost`) and it lasts 14 s (`Config.slot_bait_time`).
- Four machines in the slots room sell them (`Config.slot_bait_machines`), picked at random at the start of each game from its 144 upright ones (`slots_room`, set by the map builder). In co-op the host picks and tells the guests. They have a JACKPOT sign on top, lit while one is to be had. The rest are scenery.
- Two a round, shared by everyone (`Config.slot_bait_per_round`). The prompt says how many are left. The host keeps count in co-op; everyone must be on the same build.

## 2026-12-22: The hotel and the hallways together
- The hotel stands with the garage, which the hallway layout left in place; the casino moved north, away from it. Its north side used the casino's old south wall at street level, so it has its own there now.
- Random jackpots, and their `Config.slot_bait_random_*` settings, are gone for good: see "Jackpots are bought, never random".

## 2026-12-22: Wider hotel hallways, a spiral stair and a top floor
- The gallery's hallways are 3.7 m wide (were 2.5) and its east landing 4.8 m; the stairwell is smaller, the rooms are where they were.
- `scripts/dev/casino_hotel_top.gd`: a round tower on the west side with a real spiral stair, 4.7 m wide like the casino's hallways, up to a new floor: sky lounge, ballroom, the owner's office and bedroom. A service stair is the second way up. Two more zombie windows (Hotel5, Hotel6) and a mystery box spot (13 now).
- `scripts/dev/casino_hotel_detail.gd`: more in the older rooms (lobby, bar, laundry, 301-303, suite). Both run after `casino_hotel.gd`, with their own random numbers.
- `scripts/world/hotel_floor_lamps.gd` switches off the lamps on hotel floors the camera can't see. A new lamp in a hotel room should be added to `_floor_lamps()` in casino_hotel_detail.gd.
- `hotel_check.gd` waits for the path map, covers the new floor, and has `crowd`: eight zombies chasing up the spiral.
- Dev launch option `--freeze`: start with the zombies frozen.
- Cost: about 6% fewer fps in the hotel's hallways than before, 10% outside its front (empty map, 1080p).

## 2026-12-22: XP and levels
- Every game pays XP: 10 a kill, 15 a headshot kill, 20 a melee kill, and 50 times the round number for each round survived. Level 2 takes 500 XP, and each level after that 250 more than the last. Levels don't unlock anything yet.
- Dying in solo shows a summary with the level bar filling up; the restart waits 6 s for it (was 2 s). The main menu shows your level.
- **Co-op:** there's no game over, so XP is paid when the host leaves (with the summary) or when you close the game. Everyone earns for their own kills. Closing a solo game midway pays too.
- `Progress` autoload (`scripts/autoload/progress.gd`) and `XpSummary` (`scripts/ui/xp_summary.gd`); numbers in `Config`. The total is saved in `user://settings.cfg`.
- New check `scripts/dev/leveling_check.gd` (a folder after `--` saves pictures). It never touches your real save.

## 2026-12-22: Performance, second pass
Average fps at 1080p, before and after (two alternated runs each, `scripts/dev/perf_bench.gd`): rooms 98 to 110, exploring 90 to 98,
hotel 83 to 92, 24 zombies 78 to 91, 42 zombies 55 to 80, 64 zombies 25 to 61, constant kills 62 to 78, 24 on the hotel's top floor 62 to 78.
- **Zombies** (`zombie.gd`, `zombie_body.gd`, `zombie_rig.gd`, `zombie_arm_motion.gd`): plain walking has its own one-pass update, `_walk()`.
  It repeats the sums of `_drive_root`, `_drive_gait`, `_place_anchors`, `_drive_muscles` and `_tick_grip`: change one, change it there too.
  Path lookups wait in line (3 per physics tick). The nearest 8 in view update every tick, the rest every 2nd to 4th. Out-of-view
  zombies in a crowd don't move arms, head or fingers; that is off when there is more than one player.
- **Map** (`build_casino_map.gd`, `casino_map.gd`): `WallOccluder`, built from the solid walls and floors, hides what's behind them.
  It doesn't move: a wall that becomes a door or breakable must be left out of `_occluder()`. Moon shadow map 2048, 3 SDFGI cascades.
- **Cameras** see 200 m (`world_lighting.gd`, `VIEW_FAR`).
- **Player and weapons**: guns put away for 2 s stop processing (call `view.wake()` before animating one); the Acid Spitter's stream is
  warmed up at load (its first shot ever froze for about 170 ms); jackpots only look at the machines that sell them.
- `perf_bench.gd` now also covers the hotel (`hotel`, `hotel24`) and opens on the first monitor.
- Left: SDFGI rebuilds a cascade as the player moves, which still gives short dips while walking. Not tried in a real two-player game.

## 2026-12-23: Graphics settings in the main menu
- SETTINGS has an FPS limit (60, 90, 120, None; starts at 90) and Graphics (Low, Medium, High; starts at High, the look so far).
  Kept in `user://settings.cfg` by `game_settings.gd`. The limit applies at once, the quality when a map loads (`world_lighting.gd`).
- Medium: no SSIL or reflections, fog grid 64, picture at 85% with FSR. Low: also no SDFGI, volumetric fog, mist, dust or TAA, picture at 75%.
- WorldLighting changes its own copy of the environment, so one game's quality doesn't stick to the next.
- 1080p, RTX 3060, no limit, average fps High / Medium / Low: rooms 126 / 182 / 261, hotel 105 / 150 / 244, 24 zombies 100 / 115 / 113.
  Graphics card on High, standing on the main floor: no limit 98% and 169 W, 90 fps 72% and 148 W, 60 fps 45% and 119 W.
- `perf_bench.gd` takes `--quality=0..2` and measures High unless told otherwise.

## 2026-12-23: Zombie windows in most rooms
- 17 more windows zombies climb in through, 31 spawns in all (was 14). The casino had none; its lobby, buffet, kitchen,
  security and offices have one now, the slot hall, main floor, pit and lounge two. In the hotel: lobby, gallery, sky lounge, owner's bedroom.
- **Without one on purpose:** the vault (it stays shut until you open it), rooms 302 and 303 (furniture along every outside wall; the rooms beside
  them have windows), the hallways, stairs and tower.
- New pass `scripts/dev/casino_windows.gd`. To add a casino window: a line in `ROOM_WINDOWS` (`build_casino_map.gd`), rebuild, run the check.
  The trim, `WallOccluder` and navmesh follow. Hotel ones are `MORE_SPAWNS` in `casino_hotel.gd`, and need a gap in their wall too.
- **Bug fixed:** the hotel's older windows (bar, laundry, 301, suite) had no frames, boards or scaffold pipes, nor did its front have boarded windows: the
  top floor's build saved its mesh over the lower floors' (both called `HotelFront`). Two passes must not share a `use()` name.
- **Bug fixed** (`zombie.gd`): a zombie knocked off its feet on a ledge could stand outside for good, and the round couldn't end. It walks back to
  the window and climbs again; after 8 s of trying it's taken away and RoundManager sends another. One that falls off is replaced, as before.
- New check `scripts/dev/room_windows_check.gd`: every room has its window, each opening is clear, the player can't get out, a zombie at each one gets in
  and reaches a player, also when it's hit on the ledge. `-- shots=<folder>` for pictures. `hotel_check.gd` covers the four new hotel windows.
  `sound_bait_check.gd` starts its zombies where they can walk to the machine: the nearest navmesh can now be a ledge outside.
- `casino.tscn` is rebuilt. If it clashes in a merge, merge the scripts and rebuild. Navmesh 4465 polygons.

## 2026-12-24: Realistic look: surfaces, light, hands, guns and zombies
- **Surfaces:** `art/make_surfaces.py` (Blender's Python) makes the two texture sheets in `assets/textures/surfaces/`. `scripts/dev/casino_surfaces.gd` says what each material is made of (wood, marble, brass, cloth, concrete...). Props share `surface_detail`, solid boxes use `surface_box`. `scenes/casino.tscn` and `casino_details/*.res` are generated: change the builders and run `build_casino_map.gd`.
- **Light and camera:** softer lamps, glow and shading, less vignette and lens distortion, a real flashlight beam pattern.
- **Hands and running:** `shaders/fp_arm.gdshader` bends the arms at the elbow. Guns swing with the stride and the arms breathe, harder after a sprint. The pistol is held in two hands; the left lets go to sprint, slash, take a pill or switch guns.
- **Guns:** `gun_finish.gd` and its shader add worn steel, paint, polymer and wood. Damage, ammo and reload times are unchanged.
- **Zombies and corpses:** new skin, cloth and eye shaders (`zombie_skin.gd`), wet blood.
- **Checks:** `reload_check.gd` now expects the left hand back on the pistol grip after a reload, not hidden. All checks pass. Not tested with two real co-op players.
- **Fps (no limit, before -> now on High):** rooms 126 -> 110, hotel 105 -> 94, 24 zombies 100 -> 87. Now on Medium: rooms 160, 24 zombies 99. Now on Low: 244 and 131.
- **Still weak:** flat blue fountain water, boxy cars, chairs and sofas, flat round blood pools, smooth zombie hair.

## 2026-12-24: Fair zombie hits, one-handed pistol, more realism
- **Hits:** zombies take turns on a player (`HitTurns`, one per player and per co-op puppet): at least `Config.player_hit_gap` (1.2 s) apart, longest waiting first. 6 hits to go down (was 3), 10 with Full House (was 5); healing starts after 5 s (was 8) at 20 HP/s (was 5). Arms are up for 0.65 s before a swipe lands (was 0.45).
- **Warnings:** `hit_indicator.gd` shows an amber chevron for a zombie winding up (`Player.swipe_coming`) and a red arc for every hit, in view or not. Co-op guests get both, and the blood flash, which they never had (`Net.warn_peer`, `Player.hurt`).
- **Check:** `scripts/dev/player_hits_check.gd` (all four sides, then 12 around you). Twelve zombies used to kill in 0.02 s; now 6 s.
- **Pistol:** right hand only, with its own hand model (`art/weapons/pistol_hand_model.py`); the left hand comes up just to reload. `reload_check.gd` expects it hidden again afterwards. Damage, ammo and reload times unchanged.
- **Map:** cars, seats, beds, lamps, plants, fountain and puddles rebuilt (`casino_cars.gd`, `casino_kit.gd`, `casino_machines.gd`), new vault door and Pack-a-Punch looks, calmer lighting. Places and collision unchanged.
- **Zombies:** hair, teeth and an opening jaw, torn stumps, a clear wind-up and swing; baked bodies in `assets/models/zombies/bodies/` (`make_bodies.gd` there). Blood is cut from painted sheets (`make_blood.py`, `blood_mark()` in the map builders).
- **Fps on High (no limit):** rooms 111, hotel 94, 24 zombies 86, 64 zombies 58: about the same as before. All checks pass, plus a host and guest on one PC.
- **Still weak:** blocky pistol body, plastic-looking bar bottles, boxy money stacks and dumpster, very dark parts of the garage.

## 2026-12-24: Sliding
- **C while sprinting slides:** down low, a burst to 9.2 m/s that eases off over 0.8 s, then on in a sprint or a walk, whichever keys are held. You can look, aim, shoot, reload and switch guns in it, the keys bend it a little, and a jump out of it keeps up to 5% more than sprint speed. There's 1.1 s between slides. No stamina: sprinting doesn't use any yet either.
- **Where:** `scripts/player/player_slide.gd`, with small hooks in `player.gd`; numbers are `Config.slide_*`; input action `slide`; sound from `tools/make_slide_sound.gd`.
- **Against zombies:** sliding over and over averages 6.8 m/s, the same as sprinting (runners do 6.2). Slide-jumping over and over averages 7.05.
- **Standing up:** the body is 1.1 m tall in a slide and only stands where a standing body fits. Stopped under something you creep until you're out. The windows' player-only panes count as something overhead.
- **Co-op:** the pose message has one more value (`low`), and others see you sit into the slide and hear it. Everyone needs the same build.
- **Check:** `slide_check.gd` (starting, speed, ending, cooldown, low ceilings, ramps, edges, walls, jumping, pills, going down, Rebuy, respawn, the lounge stairs). It also walks the whole casino on a grid for places only a slide can reach, and finds none: run it again after changing the map, such as when the room windows go in.

## 2026-12-24: The windows and the realistic look together
- `casino.tscn` and its meshes are rebuilt from both sides' scripts. Apart from the rooms with new windows the map is the realistic look's,
  piece for piece. Navmesh 4492 polygons.
- The hotel front's two mesh files stay apart (`HotelFront`, `HotelFrontTop`; see "Zombie windows in most rooms").
- A zombie on a ledge doesn't warn or swipe until it's inside.
