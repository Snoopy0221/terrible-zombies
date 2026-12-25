extends Node
## All gameplay tunables in one place (autoload: Config).
## Change numbers here, not in individual scripts. The game is all feel, so
## expect to tweak these a lot.

# --- Player -------------------------------------------------------------
var player_max_health := 100.0
## Placeholder until the ammo system is designed: reloads never use up the
## reserve, so every gun has unlimited ammo. Set false to count reserve ammo again.
var unlimited_ammo := true
var stamina_max := 100.0
var stamina_regen_per_sec := 20.0
var sprint_stamina_per_sec := 15.0
## Pace of the game: player and zombie movement speeds are multiplied by this
## (0.85 = 15% slower than the original tuning). What follows speed follows
## along (zombie walk/run animation, camera bob). Physics, gravity, jumping,
## acceleration, aiming and weapon timings are not slowed.
var game_pace := 0.85
var shove_stamina_cost := 25.0
var shove_cooldown := 0.8
var shove_impulse := 9.0
var grab_max_mass := 40.0          # kg; heavier props can't be picked up
var throw_max_speed := 14.0        # m/s at full charge
## Aiming down the sights: walk speed multiplier (no sprinting while aimed).
var ads_move_multiplier := 0.6
## Ammo: refill the gun (magazine and reserve) at the start of every round.
## Stands in for ammo pickups and the shop until P6; set false to make ammo scarce.
var refill_ammo_each_round := true
## Weapon switching (1/2/3 or mouse wheel): seconds before the new gun can fire.
var weapon_switch_time := 0.35
## Zombie hits it takes to kill the player. Every zombie hit takes this share
## of max health (rounded up, so the last hit always kills).
var player_hits_to_die := 6
## Seconds between zombie hits on one player, however many are around: the others
## hold their swipe until then, so each hit can be seen and a crowd can't kill at once.
var player_hit_gap := 1.2
## Health regen: after this many seconds without taking damage, the player
## heals player_regen_per_sec HP a second until full.
var player_regen_delay := 5.0
var player_regen_per_sec := 20.0
## Sliding (C while sprinting, scripts/player/player_slide.gd). Speeds are shares of the
## sprint, which is only about 10% faster than a running zombie: a slide is a burst to get
## through a gap, and sliding over and over must not beat sprinting by much (slide_check.gd).
## It costs no stamina, as sprinting doesn't either yet: the cooldown is the limit.
var slide_speed := 1.35            ## at its fastest, just after it starts
var slide_end_speed := 0.65        ## as it ends
var slide_time := 0.8              ## seconds
var slide_cooldown := 1.1          ## seconds after one ends before the next
var slide_min_speed := 0.75        ## you must be running at least this fast to start one
var slide_jump_speed := 1.05       ## the most you keep when you jump out of it (or go off an edge)
var slide_steer := 50.0            ## degrees a second the keys can bend it
var slide_height := 1.1            ## metres tall you are while sliding (1.8 standing)
var slide_eye_height := 0.85       ## metres up your eyes are (1.6 standing)
var slide_squeeze_speed := 0.45    ## share of walking speed while there's no room to stand up

# --- Zombie body model --------------------------------------------------
## Per-region HP as a fraction of the archetype's base HP.
var region_hp_fraction := {
	Hit.Region.HEAD: 0.35,
	Hit.Region.TORSO: 1.0,
	Hit.Region.ARM_L: 0.4,
	Hit.Region.ARM_R: 0.4,
	Hit.Region.LEG_L: 0.5,
	Hit.Region.LEG_R: 0.5,
}
## Impulse summed over this window decides knockdowns.
var knockdown_window := 0.6
## Base impulse needed to ragdoll a 1.0x-mass zombie (scaled by mass).
var knockdown_threshold := 10.0
var stagger_threshold := 4.0
var ragdoll_min_time := 1.2        # seconds down before get-up can start
var getup_time := 1.4
## Hit impulses are multiplied by this when pushing ragdoll parts, so hits
## visibly throw bodies around. Raise it for goofier physics.
var ragdoll_impulse_scale := 6.0
var corpse_time := 10.0            # seconds a dead body stays before despawning
## Active-ragdoll bodies (scripts/zombies/zombie_body.gd on addons/active_ragdoll).
## Hit impulses on a zombie still on its feet are multiplied by this (its muscles
## fight back); once it's down or dead, ragdoll_impulse_scale is used instead.
var standing_hit_impulse_scale := 3.0
## Muscle strength: 1 = the plugin's tuning, lower is floppier, higher is stiffer.
var zombie_strength := 1.0
var zombie_turn_rate := 5.0        # radians per second a zombie turns toward where it's going
## Blood effects only: a hit's damage / this = wound size (40 = one pistol shot).
var blood_damage_per_energy := 40.0
var max_bleeding_wounds := 6       # per zombie; more hits still spray but add no wound
## An arm at 0 HP breaks and hangs limp; it comes off only after taking this
## many times its HP in all (3 = three pistol shots on a round-1 zombie).
var limb_sever_multiplier := 3.0
## How hard zombies flinch when shot: the trunk kick and the slack in the part hit.
var zombie_hit_reaction := 1.0
## Blasts (meatballs, grenades) throw the whole body, not just the part nearest
## the burst: every part gets this many m/s per N·s of the hit's impulse.
## 14 N·s at the centre of a meatball = about 6 m/s.
var blast_launch_per_impulse := 0.42
## A blast hit with at least this much impulse sends the zombie flying limp.
var blast_launch_threshold := 3.0
## Extra tumble given to the part nearest the burst, in rad/s per N·s.
var blast_spin_per_impulse := 0.6
## How steeply blasts throw bodies: upward share for each 1 outward (0.6 = about 30 degrees up).
var blast_launch_lift := 0.6

# --- Damage model -------------------------------------------------------
var crush_min_speed := 3.0         # m/s; slower impacts deal no crush damage
var crush_damage_scale := 0.6      # damage = mass * relative speed * scale
var crush_damage_cap := 120.0      # stops tiny fast objects one-shotting
var blast_line_of_sight := true

# --- Rounds / director --------------------------------------------------
## Round difficulty curves (zombie count, health, speed tiers, spawn delay,
## breaks). Edit the defaults in scripts/rounds/round_curves.gd; the table
## in docs/DESIGN.md shows what they produce.
var rounds := RoundCurves.new()
## Spawn points closer than this to the player are skipped (unless all are).
var min_spawn_distance_from_player := 12.0
var rounds_autostart := true       # false: the map loads with no rounds (testing)

# --- Budgets (hard limits) ----------------------------------------------
var max_active_zombies := 40
var max_simultaneous_ragdolls := 8
var max_loose_debris := 120
var debris_lifetime := 8.0

# --- AI level of detail -------------------------------------------------
var ai_near_distance := 15.0       # full-rate AI inside this
var ai_mid_distance := 35.0
var ai_mid_tick := 0.2             # seconds between AI updates
var ai_far_tick := 0.6

# --- Noise --------------------------------------------------------------
var noise_gunshot_radius := 30.0
var noise_melee_radius := 4.0
var noise_explosion_radius := 50.0

# --- Points (Black Ops 3 style) -----------------------------------------
var points_start := 500
var points_per_hit := 10            ## any hit that doesn't kill a living zombie
var points_kill := 50               ## body kill (guns, blasts)
var points_headshot_kill := 100     ## killing hit to the head
var points_melee_kill := 130        ## killing hit with the knife or another melee weapon
var points_hit_gap := 0.06          ## s: hits on one zombie closer than this are one shot (pellets) and pay once

# --- Mystery box (the roulette table) -----------------------------------
var mystery_box_cost := 950
var mystery_box_spin_time := 4.5    ## seconds the guns cycle above the table before one lands
var mystery_box_take_time := 12.0   ## seconds to take it before it sinks back into the table
var mystery_box_safe_uses := 5      ## spins that always give a gun at each spot
var mystery_box_move_chance := 0.7  ## after that, chance a spin lands the white ball and the box moves
var mystery_box_move_time := 3.0    ## seconds the ball shows before the box leaves
var gun_slots := 2                  ## guns carried at once (the knife is extra)
var player_carries_all_guns := false  ## true: start with every gun, as before the mystery box (testing)

# --- Co-op (prototype, see scripts/net/net.gd) ----------------------------
var net_respawn_time := 5.0         ## seconds a downed co-op player waits to come back

# --- Sound bait (slot machine jackpots, scripts/props/jackpots.gd) --------
var slot_bait_machines := 4         ## in the slots room, picked at random each game, sell jackpots
var slot_bait_cost := 250           ## points to rig a machine
var slot_bait_time := 14.0          ## seconds it rings and draws zombies
var slot_bait_radius := 45.0        ## metres: zombies nearer than this come to it
var slot_bait_rest_time := 40.0     ## seconds before the same machine can ring again
## A zombie this close to a player keeps after the player instead.
var slot_bait_ignore_distance := 4.0
## A zombie that's shot forgets the machine for this long and goes for the player.
var slot_bait_deaf_time := 5.0
## Jackpots a round, shared by everyone.
var slot_bait_per_round := 2

# --- Perks (sold by the perk machines, scripts/props/perk_machine.gd) ------------------
var perk_costs := {&"full_house": 2500, &"quick_deal": 3000, &"rebuy": 1500, &"loaded_dice": 2000}
var perk_full_house_hits := 10      ## zombie hits to go down with Full House (player_hits_to_die without)
var perk_reload_scale := 0.5        ## Quick Deal: reload time multiplier
var perk_damage_scale := 1.5        ## Loaded Dice: damage multiplier against zombies
var perk_rebuy_time := 4.0          ## Rebuy: seconds down before you get back up
var perk_rebuy_mercy := 2.5         ## ...seconds nothing can hurt you after that
var perk_rebuy_push_radius := 4.0   ## ...and zombies this near are thrown back as you do

# --- Pack-a-Punch (the machine in the vault, scripts/props/pack_a_punch.gd) --------------
## What each gun becomes is its own file: resources/weapons/<gun>_pap.tres.
var pack_a_punch_cost := 5000
var pack_a_punch_take_time := 15.0  ## seconds to take the gun back before the machine keeps it

# --- XP and levels (scripts/autoload/progress.gd) -----------------------
var xp_kill := 10
var xp_headshot_kill := 15
var xp_melee_kill := 20
var xp_round := 50                  ## surviving round N pays N times this
var xp_level_base := 500            ## XP from level 1 to 2
var xp_level_step := 250            ## each level after that needs this much more
var game_over_time := 6.0           ## seconds the XP summary shows before a solo game restarts
