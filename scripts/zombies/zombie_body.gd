class_name ZombieBody
extends Subject
## A zombie's physical body: the active ragdoll from addons/active_ragdoll
## (Subject), fitted to the zombie's rigged model and wired into this game.
##
## From the plugin it keeps the locomotion: the pelvis tracks a travelling
## anchor that carries the body's weight, the feet step to planted targets,
## and when the drive fades the whole thing collapses into a true ragdoll.
##
## The muscles are replaced. The plugin turns every part toward its pose with
## a torque worked out once per physics frame and sized by the part's mass.
## That overshoots: every part spun back and forth at 200-550 degrees a second
## every frame (heads shook, hips buzzed, arms froze in a stiff jitter). Here:
##   - every joint is a spring toward its pose, solved inside the physics step,
##     so it can be as strong as needed and never overshoots;
##   - two invisible kinematic anchors hold the pelvis and torso to their world
##     orientation (upright and facing `heading`; face down when crawling), also
##     with springs, so the body balances without fighting itself;
##   - pose targets move: the arms bob and sway with the steps and reach up for
##     an attack, a hit kicks the trunk and goes slack in the part it hit, and a
##     zombie with two broken legs crawls hand over hand, face down, head up.
##
## The game's HP decides death (Zombie.take_hit); the plugin's blood-loss model
## only drives the bleeding visuals, so it can never kill a zombie.

## Plugin part name -> Hit.Region (for Combat.resolve and region HP).
const PART_REGION := {
	"pelvis": Hit.Region.TORSO, "torso": Hit.Region.TORSO,
	"neck": Hit.Region.HEAD, "head": Hit.Region.HEAD,
	"arm_l": Hit.Region.ARM_L, "forearm_l": Hit.Region.ARM_L, "hand_l": Hit.Region.ARM_L,
	"arm_r": Hit.Region.ARM_R, "forearm_r": Hit.Region.ARM_R, "hand_r": Hit.Region.ARM_R,
	"thigh_l": Hit.Region.LEG_L, "shin_l": Hit.Region.LEG_L, "foot_l": Hit.Region.LEG_L,
	"thigh_r": Hit.Region.LEG_R, "shin_r": Hit.Region.LEG_R, "foot_r": Hit.Region.LEG_R,
}
## Limbs and the trunk as chains of parts (hit reactions go slack per chain).
const CHAINS := {
	"arm_l": ["arm_l", "forearm_l", "hand_l"], "arm_r": ["arm_r", "forearm_r", "hand_r"],
	"leg_l": ["thigh_l", "shin_l", "foot_l"], "leg_r": ["thigh_r", "shin_r", "foot_r"],
	"trunk": ["torso", "neck", "head"],
}
## The parts that come away when an arm is lost, top of the chain first.
const ARM_CHAIN := {
	Hit.Region.ARM_L: ["arm_l", "forearm_l", "hand_l"],
	Hit.Region.ARM_R: ["arm_r", "forearm_r", "hand_r"],
}
## Parts that block the player (on Combat.LAYER_ZOMBIE as well) while standing.
const BLOCKERS := ["pelvis", "torso"]
## Joint swing limits (radians either way), for a corpse that flops believably.
const JOINT_LIMIT := {
	"torso": 0.5, "neck": 0.5, "head": 0.6,
	"arm_l": 2.8, "arm_r": 2.8, "forearm_l": 1.4, "forearm_r": 1.4, "hand_l": 0.8, "hand_r": 0.8,
	"thigh_l": 1.4, "thigh_r": 1.4, "shin_l": 2.0, "shin_r": 2.0, "foot_l": 0.6, "foot_r": 0.6,
}
## Anatomical limits per axis, [lower, upper] radians, in the same terms as the
## spring targets: on the legs +x flexes the hip forward and -x bends the knee;
## on the arms -x raises the arm forward and -x bends the elbow. The arms' zero
## is the zombie rest pose, held straight out in front (~80 degrees up), so the
## arm range is about 90 degrees up from there and 110 down/back. x = bend,
## y = twist, z = sideways. Joints not listed use JOINT_LIMIT on every axis.
## They keep a limp or dead body from folding the wrong way at knees, elbows,
## hips and spine.
## Which way the leg joints turn, measured by locking each joint at a fixed
## angle and looking (scratchpad hipsign/kneesign probes): a negative thigh
## target swings the knee forward (hip flexion), a positive shin target bends
## the knee the natural way (foot back). The same as the arms, where -X lifts
## the arm forward.
const HIP_FLEX_SIGN := -1.0
const KNEE_SIGN := 1.0
const JOINT_RANGE := {
	"torso": {"x": [-0.45, 0.3], "y": [-0.35, 0.35], "z": [-0.3, 0.3]},
	"neck": {"x": [-0.4, 0.35], "y": [-0.5, 0.5], "z": [-0.3, 0.3]},
	"head": {"x": [-0.45, 0.35], "y": [-0.6, 0.6], "z": [-0.3, 0.3]},
	"thigh_l": {"x": [-2.0, 0.35], "y": [-0.5, 0.5], "z": [-0.7, 0.7]},
	"thigh_r": {"x": [-2.0, 0.35], "y": [-0.5, 0.5], "z": [-0.7, 0.7]},
	"shin_l": {"x": [-0.03, 2.4], "y": [-0.08, 0.08], "z": [-0.08, 0.08]},
	"shin_r": {"x": [-0.03, 2.4], "y": [-0.08, 0.08], "z": [-0.08, 0.08]},
	"foot_l": {"x": [-0.9, 0.9], "y": [-0.3, 0.3], "z": [-0.3, 0.3]},
	"foot_r": {"x": [-0.9, 0.9], "y": [-0.3, 0.3], "z": [-0.3, 0.3]},
	"arm_l": {"x": [-1.6, 1.9], "y": [-1.0, 1.0], "z": [-1.6, 1.6]},
	"arm_r": {"x": [-1.6, 1.9], "y": [-1.0, 1.0], "z": [-1.6, 1.6]},
	"forearm_l": {"x": [-2.4, 0.05], "y": [-1.0, 1.0], "z": [-1.3, 1.3]},
	"forearm_r": {"x": [-2.4, 0.05], "y": [-1.0, 1.0], "z": [-1.3, 1.3]},
	"hand_l": {"x": [-0.8, 0.8], "y": [-0.4, 0.4], "z": [-0.4, 0.4]},
	"hand_r": {"x": [-0.8, 0.8], "y": [-0.4, 0.4], "z": [-0.4, 0.4]},
}
## (A forearm's z is its twist along its length, as the arms are held out in
## front in the model's stance: about 75° each way, so a palm can turn over.)
## Muscles: each joint's spring toward the pose, [stiffness N·m/rad, damping N·m·s/rad],
## relative to the parent part. Softer arms swing and lag; the trunk and legs hold.
const MUSCLES := {
	"torso": [1500.0, 80.0], "neck": [900.0, 70.0], "head": [500.0, 35.0],
	"arm_l": [340.0, 14.0], "arm_r": [340.0, 14.0],
	"forearm_l": [110.0, 5.0], "forearm_r": [110.0, 5.0],
	"hand_l": [18.0, 0.8], "hand_r": [18.0, 0.8],
	"thigh_l": [300.0, 15.0], "thigh_r": [300.0, 15.0],
	"shin_l": [250.0, 12.0], "shin_r": [250.0, 12.0],
	"foot_l": [100.0, 6.0], "foot_r": [100.0, 6.0],
}
## World springs from the invisible anchors: [stiffness, damping].
const UPRIGHT := {"pelvis": [3000.0, 260.0], "torso": [3000.0, 260.0]}

# Pose motion (radians). Joint spring targets turn the child opposite to the
# sign given, so "raise" below is a negative target.
const HUNCH := 0.12            ## constant forward stoop of the torso
const LEAN_PER_MPS := 0.06     ## extra stoop per m/s of travel
const ARM_BOB := 0.05          ## arms swing a touch with the steps, opposite the legs
const SWAY_ROLL := 0.5         ## share of the walk style's side-to-side roll it gets (the styles' full roll read as a metronome)
const SWAY_TWIST := 0.6         ## and of its shoulder twist
const SWAY_LURCH := 0.7         ## and of its forward pitch over each step
const SWAY_VARY := 0.45         ## how much each step's sway differs from the last (share)
const SWAY_LAG := 0.7           ## rad the sway's timing drifts off the steps
const SWAY_WEAVE := 0.05        ## rad of slow, wandering list to either side
const ARM_SWAY := 0.05         ## slow, out-of-step drift of each arm
const ARM_RAISE_MAX := 0.25    ## most a walking arm is held up ahead (radians up from hanging along the torso)
const ARM_HANG_COMP := 0.6     ## share of the stoop the arms hang back against: they hang toward the floor, not along the leaning torso
const FOREARM_FLEX := 0.12   ## elbows bend a little, slowly
const ARM_REACH_MAX := 0.25  ## most an arm is held up ahead while walking: a low reach, hands about waist high
const ARM_HANG := -0.6       ## and least: hanging straight down
const ARM_OUT_MAX := 0.4     ## furthest an arm is held out to the side
const ELBOW_MAX := -0.45     ## most the elbow bends while walking
const ARM_LIFT := 0.22       ## (unused: each zombie's arm_lift comes from its ZombieGaitStyle)
# Attack: reach (set by Zombie) brings the arms up and back over the wind-up, elbows bent, and
# holds them there; when Zombie stops setting it they swing down through whoever is in front.
# Shoulder and elbow are absolute: 0 hanging and straight, PI/2 level in front, PI overhead.
const STRIKE_UP := [2.15, 1.85]      ## shoulder at the top: the arm that leads, the other one
const STRIKE_BENT := [1.65, 1.45]    ## elbow
const STRIKE_OUT := [0.38, 0.52]     ## and out to the side
const STRIKE_DOWN := [1.10, 1.25]    ## shoulder at the end of the swing
const STRIKE_ACROSS := 0.42          ## where the arms cross in front of it
const STRIKE_SWING := 0.17           ## s from the top to the bottom
const STRIKE_TIME := 0.62            ## s until the arms are back to walking
const STRIKE_TONE := 2.4             ## arm strength on the way down
const STRIKE_REAR := 0.17            ## rad it rears back
const STRIKE_LUNGE := 0.40           ## and pitches forward with the blow
const STRIKE_STRAIGHT := 0.7         ## share of its stoop it straightens up out of
const STRIKE_TWIST := 0.30           ## the shoulder behind the leading arm drawn back
const STRIKE_CLAW := 0.40            ## fingers (ZombieRig.grip) hooked
# Hit reactions.
const HIT_SLACK_TIME := 0.45   ## a hit chain goes slack this long
const HIT_SLACK := 0.12        ## muscle tone left in it at the moment of the hit
const HIT_KICK := 0.45         ## trunk kick per unit of hit energy, radians
const MAX_KICK := 0.75
const KICK_RECOVER := 5.0      ## how fast the kick fades, per second
const BROKEN_TONE := 0.03      ## a broken limb just hangs
# Walking legs: each leg's hip and knee follow its foot's step target through
# two-bone IK, so knees bend, swing feet lift clear, and the hips dip and rise.
const WALK_CROUCH := 0.0       ## pelvis carried this share lower when walking: soft knees in stance
const HIP_BOB := 0.02          ## share of stand height the hips rise and fall per step
const SWING_LIFT := 0.13       ## m a swinging foot clears the ground at mid-swing
const LEG_IK_TONE := 1.0       ## how hard the leg muscles follow the IK pose
# A hit's jolt: an instant shove on the part hit and the trunk, before the
# muscles pull it back, so the body jerks with the impact.
const JOLT_TRUNK := 1.6        ## m/s given to the torso per unit energy (at the hit point)
const JOLT_PART := 2.2         ## m/s given to a limb that was hit, per unit energy
const JOLT_PELVIS := 0.5       ## m/s given to the pelvis per unit energy

# Reactions: a shot buckles the knees, shoves the body
# along the shot (it staggers to catch itself), and the free hand goes to the
# wound. Wounds leave it stooped; leg wounds leave it limping.
const BUCKLE_DROP := 0.32      ## at full buckle the pelvis sinks this share of its height
const BUCKLE_RECOVER := 0.9    ## buckle fades this much per second, after the hold
const BUCKLE_HOLD := 0.18      ## s a fresh buckle holds before it starts to recover
const BUCKLE_LEG_HIT := 1.4    ## buckle of the leg hit, per unit energy (the other leg gets a quarter)
const BUCKLE_TRUNK_HIT := 0.5  ## buckle of both legs from a body hit, per unit energy
const BUCKLE_ROLL := 0.3       ## rad the hips tip toward a buckled leg
const BUCKLE_KNEE := 0.6       ## extra knee bend of a buckled leg, rad (it folds under)
const BUCKLE_GIVE := 0.65      ## share of the hip-holding lift lost at full buckle: gravity takes it down
# Repeated leg hits: each adds trauma to that leg (fading over a few seconds).
# Enough at once and the leg gives out: it goes down and has to get up again.
const LEG_TRAUMA_PER_ENERGY := 1.0   ## a pistol leg shot adds ~0.5: two quick ones and it drops to its knees
const LEG_TRAUMA_FADE := 0.22        ## per second
const LEG_GIVE_OUT := 0.9            ## trauma at which the legs give out
# Struggle: going down with a leg that won't hold, it pushes up on its arms,
# fails and slumps, then starts dragging itself.
const STRUGGLE_TIME := 1.8
const SIDES: Array[String] = ["l", "r"]
const TARGET_STEP := 0.002     ## rad a target has to move before the physics is told
const TARGET_STEP_COASTED := 0.008   ## and for one that coasts (2 mm at the end of an arm): telling it is most of what a walking zombie costs
## The joints in the order _drive_walk goes through them.
const WALK_ORDER := ["arm_l", "forearm_l", "hand_l", "thigh_l", "shin_l", "foot_l",
		"arm_r", "forearm_r", "hand_r", "thigh_r", "shin_r", "foot_r", "torso", "neck", "head"]
const TARGET_EASE := 0.25      ## share of the way a joint's target moves to a new pose per physics frame (~60 ms)
# A buckle carries the hips forward over the knees (not back into a squat), and
# enough leg trauma drops it forward onto its knees, where it stays a moment
# before it gets back up the same way it gets up off the floor.
const BUCKLE_FORWARD := 0.16   ## m the hips are carried forward at full buckle
const KNEEL_HOLD := 0.7        ## s it stays down on its knees before trying to rise
const STAGGER_PUSH := 0.3      ## m the balance anchor is shoved along the shot, per unit energy
const CLUTCH_TIME := 2.5       ## longest a hand stays on a fresh wound (it lets go sooner as the pain fades)
# Injury reactions from the Active Ragdoll plugin (Subject: Pain,
# Guard, Brace, Reel, Writhe, Twitch), driven here through the zombie's own muscles.
const PAIN_PER_HIT := 2.0      ## pistol hits are light by the plugin's scale; this makes one hurt for ~2 s
const REEL_FORCE := 160.0      ## N per unit energy: the head and chest pushed on along the shot, fading
const GUARD_REACH := 0.14      ## m in front of the wound the guarding hand covers
const BRACE_REACH := 0.35      ## m ahead along the fall a bracing hand goes for the floor
const DEATH_TWITCH_TIME := 2.2 ## s a head-shot body keeps spasming
const DEATH_TWITCH_KICK := 0.9 ## m/s per spasm, fading out
# Dazed: a head or neck hit that doesn't kill rings its bell for a moment.
const DAZE_PER_ENERGY := 1.6   ## s of daze per unit hit energy
const DAZE_MAX := 3.0          ## s
const DAZE_DRIFT := 0.9        ## rad it reels off its line at worst
const DAZE_SLOW := 0.45        ## share of speed it loses at worst
const DAZE_WOBBLE := 0.45      ## how far the knees sag as it staggers
const DAZE_NECK_SLACK := 0.75  ## share of neck strength lost at worst
const DAZE_LOLL := 0.3         ## rad the head lolls side to side
const LOOSE_ARM_TIME := 4.0    ## s a severed arm keeps clenching and twitching
const LOOSE_ARM_RATE := 5.0    ## rad/s of the clench cycle
const LOOSE_ARM_TONE := 0.6    ## muscle tone of the clench at first, fading to 0
const LOOSE_ARM_KICK := 0.6    ## m/s of the odd jerk it gives
# Tripping: a swinging foot that catches a body on the floor (a corpse, a
# crawler, a severed arm) snags there and the zombie lurches over it.
const TRIP_PROBE := 0.09       ## m radius checked around a swinging foot
const TRIP_LURCH := 1.1        ## m/s the trunk is thrown on along the walk
const TRIP_COOLDOWN := 1.2     ## s before it can trip again
const TRIP_FALL_FROM := 0.8    ## m/s: slower than this it only stumbles
const TRIP_FALL_PER_MPS := 0.45 ## chance to go down per m/s above that (wounded legs add more)
const TRIP_CHANCE := 0.08      ## chance a foot that catches a body actually trips; otherwise it steps over
const WOUND_HUNCH := 0.08      ## extra stoop per unit of wound energy to the trunk
const MAX_WOUND_HUNCH := 0.45
# Getting up: hands and knees, then kneeling, then standing (seconds each).
# Getting up goes prone -> hands and knees -> kneeling -> standing. Each stage's
# pose only advances as fast as the body actually keeps up with it, and the
# next stage starts only once the body is really there (hands and knees down,
# then kneeling upright, then on its feet). The lift that holds the hips is only
# as strong as the limbs planted on the floor under them.
const GETUP_STAGE_TIME := [0.7, 0.7, 0.6]   ## quickest each stage can go, s
const GETUP_ARM_TONE := 0.7      ## arm strength while it pushes itself up (share of full)
const GETUP_HANDS_OFF_FLOOR := 0.6   ## how far through kneeling up the hands leave the floor for the thighs
const ARM_SETTLE_TIME := 1.1     ## s the arms take to come back up in front once it's standing
const GETUP_LAG := 0.12        ## hips this far (share of stand height) below plan stall the plan
const GETUP_STRUGGLE := 2.5    ## s stalled before it slumps back and tries the stage again
# Bleeding (visual only): drops per second per mL/s of bleed; wounds clot over CLOT_TIME.
const DRIP_RATE := 0.03
const CLOT_TIME := 30.0
const MAX_BLEEDERS := 10
# Crawling (both legs broken): hand over hand, face down, head up.
const CRAWL_REACH := 0.5      ## how far ahead of the shoulder a hand plants, m
const CRAWL_PRONE := 1.45      ## torso pitch when crawling (90 deg = flat), radians
const CRAWL_HEAD_UP := 0.8     ## neck and head lift so it looks where it's going
const CRAWL_LIFT := 0.28 ## share of its weight the arms take off the floor
# No arms and no legs to stand on: it squirms along like an inchworm. Hips
# hitch up and draw forward while the chest holds the floor, then the chest
# heaves up and lunges while the hips hold, with a side-to-side writhe.
const SQUIRM_PERIOD := 1.1      ## s per hitch-and-lunge
const SQUIRM_SPEED := 0.75      ## m/s it stops shoving at
const SQUIRM_LIFT := 0.75       ## share of its weight the heaving half lifts off the floor
const SQUIRM_TWIST := 22.0      ## writhe torque, N·m
const SQUIRM_TURN := 30.0       ## yaw torque per radian it's off its line, N·m
const SQUIRM_ACCEL_MAX := 14.0  ## shove along at the peak of a heave, m/s² (beats floor friction)
const SQUIRM_ARCH := 0.9         ## spine bend at the peak of a heave, radians
const SQUIRM_SPINE_TONE := 2.5   ## spine muscle boost while heaving
const SQUIRM_HIPS := ["pelvis", "thigh_l", "thigh_r", "shin_l", "shin_r", "foot_l", "foot_r"]
const SQUIRM_CHEST := ["torso", "neck", "head"]
const CRAWL_PULL_MAX := 1100.0 ## strongest pull on the trunk, N (it drags its legs)
# Crawl arm pose, as shoulder flexion (0 = hanging along the body, PI/2 = straight
# out from the chest, PI = past the head): reach out ahead, plant, pull back under.
const CRAWL_FLEX_REACH := 2.4  ## arm out in front, hand down on the floor ahead
const CRAWL_FLEX_PULLED := 1.55 ## arm pulled back, hand under the shoulder
const CRAWL_ELBOW_REACH := 0.25 ## elbow nearly straight when reaching
const CRAWL_ELBOW_PULL := 1.0   ## elbow bent as it hauls
const CRAWL_ARM_TONE := 0.7
const CRAWL_LEG_TONE := 0.03    ## broken legs drag limp
const HAND_KP := 600.0
const HAND_KD := 25.0
const HAND_FORCE_MAX := 160.0
## Wrists: how fast a hand turns its palm where it's put (onto a wound, the
## floor) and how much of its spin that takes over each tick (1 = all of it).
const PALM_RATE := 12.0
const PALM_SPIN_MAX := 14.0
const PALM_BLEND := 0.45
const FINGER_PULL := 0.3        ## how hard the fingers are turned the way asked (the palm always is)
const TWIST_RATE := 4.0         ## per s the forearm muscle takes up the twist the palm still needs
const TWIST_MAX := 1.25         ## rad: a forearm turns about 70° either way
const CLUTCH_ARM_TONE := 0.55   ## the clutching arm: elbow and shoulder bent to bring the hand to the wound
const CLUTCH_BACK := 0.05      ## m behind the middle of the chest a wound is out of a hand's reach
const CLUTCH_OFF := 0.035       ## m out from the wound the palm sits (the hand's own thickness)
## Fingers (ZombieRig.grip, 0 open .. 1 fist).
const GRIP_CLAW := Vector2(0.25, 0.55)   ## a walking zombie's hands hang half-clawed, per zombie
const GRIP_CLUTCH := 0.55       ## squeezing a wound
const GRIP_RATE := 4.0          ## per s the fingers close or open
## Catching its balance: steps go where the body is falling to (its capture
## point: the lean plus how fast it's moving, ahead by sqrt(height / g)),
## quicker than walking steps, and the arms go out.
const STUMBLE_DEADZONE := 0.3   ## m/s the hips can be knocked off the walk before it stumbles
const STUMBLE_WINDOW := 0.3     ## s after a hit a stumble can build (the shove reaches the hips over a few ticks)
const STUMBLE_FULL := 0.8       ## m/s beyond that for a full stumble
const STUMBLE_TIME := 0.8       ## s a full stumble takes to wear off
const STUMBLE_SLACK := 0.85     ## how much the hip drive lets go sideways at a full stumble
const CAPTURE_GAIN := 1.1
const CAPTURE_MAX := 0.6        ## m furthest a catch step lands from the hip
const CATCH_QUICK := 0.55       ## share of the walking stride time a catch stride takes
const BALANCE_ARM_OUT := 0.7    ## rad the arms go out to the side when it's off balance
const BALANCE_ARM_UP := 0.5     ## and forward / up
const BALANCE_ARM_FLAIL := 0.35 ## and how much they wave
# Gait (see _drive_gait).
const STRIDE_TIME_BASE := 1.15  ## s per full stride when barely moving
const STRIDE_TIME_PER_MPS := 0.17 ## quicker stride per m/s
const MIN_STEP_PERIOD := 0.24  ## fastest stepping (s per full stride cycle)
const MAX_STEP := 0.42         ## longest step ahead of the hip, m
const MAX_REACH := 0.5         ## a planted foot further than this from its hip slides along, m
# Running. Above RUN_FROM m/s the walk blends into a run, fully by RUN_FULL: a
# quicker, longer stride where each foot is down for less than half of it (both
# feet are off the ground for a moment), high knees and heels, more lean and
# bounce, and the arms pump with the legs, elbows bent.
## m/s, after the game pace: walkers (4.25) stride out in a fast walk that is
## starting to break into a run, joggers (5.2) mostly run, runners (6.2) run.
const RUN_FROM := 3.4
const RUN_FULL := 5.6
## At sprint speeds the stride quickens instead of only lengthening: a running
## stride takes RUN_STRIDE_TIME at RUN_CADENCE_SPEED m/s and less above it.
const RUN_CADENCE_SPEED := 4.5
const RUN_MIN_STRIDE_TIME := 0.5
const RUN_STRIDE_TIME := 0.68   ## s per full stride when running
const RUN_DUTY := 0.36          ## share of a stride each foot is planted when running (walk: 0.5)
const RUN_MAX_STEP := 0.62
const RUN_MAX_REACH := 0.75
const RUN_SWING_LIFT := 0.42
const RUN_HIP_BOB := 0.05
const RUN_LEAN := 0.24          ## extra forward lean, radians
const RUN_ARM_PUMP := 0.6       ## arm swing each way, radians
const RUN_ARM_FORWARD := 0.15   ## arms carried this far forward of hanging
const RUN_ELBOW := 1.1          ## elbow bend while pumping

## How much it's running, 0 (walking) to 1, eased so it doesn't snap.
var _run := 0.0
var _swing_prev := {}   ## side -> last frame's swing goal, for its velocity

var _squirm_t := 0.0
## -1..1 while squirming: + arches the back (chest up), - pikes (hips up).
var _squirm_arch := 0.0

## Set by Zombie before the body enters the tree.
var rig: ZombieRig
var look: ZombieLook
var mass_multiplier := 1.0
var owner_zombie: Node3D

## Steering, set by the zombie's AI every physics frame.
var travel_dir := Vector3.ZERO   ## horizontal unit vector, or zero to stand still
var desired_heading := 0.0       ## yaw the body turns toward (zombie front = -Z)
var heading := 0.0               ## yaw the anchors hold right now
var crawl_speed := 0.5
var reach := 0.0                 ## 0..1: arms raised for an attack (set by Zombie)
var _reach_left := 0.0            ## what it was after the last update: the same now means Zombie let go of it
var _strike := -1.0              ## s since the blow began, -1 = none

var dead := false
var severed := {}                ## part name -> true (came off with an arm)
var broken_legs := {}            ## "l"/"r" -> true: that leg no longer steps or holds
var broken_arms := {}            ## "l"/"r" -> true: that arm hangs limp
var _mass_total := 0.0
var _ground_frame := -1
var _ground_cache = null
var _anchors := {}               ## "pelvis"/"torso" -> AnimatableBody3D
var _anchor_joints := {}         ## "pelvis"/"torso" -> Generic6DOFJoint3D
var _drives := {}                ## joint -> Drive, what its springs were last set to
var _walk_drives: Array[Drive] = []   ## every joint's Drive in WALK_ORDER, for _drive_walk
var _mass_parts: Array[RigidBody3D] = []   ## the parts still on it, with their masses
var _masses := PackedFloat32Array()
var _com_frame := -1
var _com := Vector3.ZERO
var _trip_query: PhysicsShapeQueryParameters3D
var _ray: PhysicsRayQueryParameters3D
var _trip_look := false          ## looks for something underfoot every other update
var _leg_strength := {"l": 1.0, "r": 1.0}   ## what Subject._leg_power comes to, kept until a leg is hit
var _pelvis: RigidBody3D
var _foot_l: RigidBody3D
var _foot_r: RigidBody3D
## Whether any zombie is off its feet or has lost an arm (Zombie keeps it): if
## not there's no body on the floor to trip over, and no need to look for one.
static var anyone_down := true
## Set by Zombie: out of every player's view. Its legs carry on; what only shows
## (arms, head, fingers) waits until it's looked at.
var unseen := false
## Set by Zombie each physics frame: skip the full update this once if it's just
## walking (see _coast). In a crowd only the nearest ones get every update.
var coast := false
var _coasted := 0.0              ## seconds coasted since the last full update
const DEAD_EVERY := 4           ## physics frames between a resting corpse's updates
var _resting := false
var _ease_share := TARGET_EASE   ## TARGET_EASE for the frames this update covers
var _tick := 1.0 / 60.0
var _step_rate := 1.0            ## strides a second, from the last full update
var _foot_hold := {}             ## side -> [target, its velocity, KP, KD, strength] at the last full update
var _slack := {}                 ## chain -> seconds of hit slack left
var _kick := Vector3.ZERO        ## trunk kick, axis * angle (world)
var _time := 0.0
var _seed := 0.0
var gait := ZombieGaitStyle.new()   ## this zombie's walk and run style (picked in _build)
var _stoop := 0.0                    ## the torso's forward lean this tick (radians)
var arm_motion: ZombieArmMotion      ## what its arms are doing moment to moment (picked in _build)
var _player_ref: WeakRef
var _crawling := false
var _hand_plant := {"l": Vector3.ZERO, "r": Vector3.ZERO}
var _hand_axes := {}            ## side -> {palm, fingers} in the hand part's frame (ZombieRig.hand_axes)
var _grip := {"l": 0.0, "r": 0.0}
var _twist := {"l": 0.0, "r": 0.0}       ## forearm twist the muscles hold (pronation), rad
var _twist_used := {"l": false, "r": false}
var _jolt_window := 0.0
var _stumble := 0.0             ## 0..1: knocked off its feet's support and being carried by it
var _off_balance := 0.0         ## 0..1: how hard it's working to stay up (arms out)
var _hand_reaching := {"l": false, "r": false}
var _hand_reach_t := {"l": 0.0, "r": 0.0}
var _was_swinging := {"l": false, "r": false}
var _sag := 0.0               ## 0..1: the worse leg's buckle (derived each frame)
var _leg_buckle := {"l": 0.0, "r": 0.0}   ## per leg, 0..1: the knee giving way after a hit
var _leg_trauma := {"l": 0.0, "r": 0.0}   ## per leg: recent hits piling up
var _struggle_t := 0.0
var _kneel_hold := 0.0
var _knees_down := false
var _arm_settle := 0.0          ## 1 -> 0 after getting up: the arms hang, then rise
var _knee_local := {"l": Vector3.ZERO, "r": Vector3.ZERO}   ## knee joint in shin space
const KNEE_KP := 500.0          ## knees drawn in under the hips on hands and knees
const KNEE_KD := 25.0
const KNEE_FORCE_MAX := 260.0
var _kneel_pending := false   ## the legs just gave out: hold on the knees before standing
const LEGS_GO_TIME := 0.45    ## s the legs stay slack when they give out
const LEGS_GO_TIP := 0.9      ## m/s the trunk is tipped forward as they go
var _was_crawling := false
var _arm_len := [0.3, 0.33]      ## upper arm, forearm + hand (set from the rig)
var _shoulder_local := {}        ## side -> shoulder in the torso's space
var _arm_rest := {}              ## side -> (shoulder flexion, elbow bend) of the rest pose
var _buckle_hold := 0.0
var _leg_len := [0.42, 0.42, 0.08]   ## thigh, shin, ankle height (set from the rig)
var _hip_local := {}             ## side -> hip joint in the pelvis's space
var _foot_goal := {}             ## side -> where the gait wants that foot this frame
var _wound_hunch := 0.0          ## extra stoop from trunk wounds
var _clutch := {}                ## {side, part, local, t}: a hand held to a wound
var _death_twitch := 0.0         ## s of spasms left after a head kill
var _trip_cd := 0.0              ## s until it can trip again
var _daze := 0.0                 ## s left dazed after a head hit
var _loose_arm := {}             ## side -> s left of a severed arm's twitching
var _own_rids: Array[RID] = []   ## its own bodies, left out of the trip probe
var _head_hit := false           ## the last hit was to the head or neck
var _getup_t := -1.0             ## seconds since it started getting up, -1 = not getting up
var _getup_stage := 0            ## 0 to hands and knees, 1 kneeling up, 2 standing
var _getup_k := 0.0              ## progress through the stage's pose, 0..1
var _getup_stall := 0.0
var _getup_support := 1.0        ## share of its weight its planted limbs can take now
var _bleeders := []              ## [{part, local, rate, age}]
var _drip_acc := 0.0
var _smear_last := {}            ## part name -> last smear point
var _gore: Gore


## One joint's springs as last set, so only what changed is sent to the physics.
class Drive:
	var joint: Generic6DOFJoint3D
	var stiffness: float
	var damping: float
	var eased := Vector3.ZERO      ## the target, eased
	var fresh := true              ## no target yet: the first one is taken as is
	var on := false
	var settled := false           ## at rest at zero with this tone: nothing to send
	var last_tone := -1.0
	static var step := TARGET_STEP  ## how far a target has to move to be sent (set for the zombie being updated)
	var k := -1.0                  ## last set: stiffness, damping, target
	var c := -1.0
	var at := Vector3(INF, INF, INF)

	func _init(j: Generic6DOFJoint3D, muscle: Array) -> void:
		joint = j
		stiffness = muscle[0]
		damping = muscle[1]

	## drive() with a target of zero, which most joints have most of the time.
	func rest(tone: float, ease_share: float) -> void:
		if settled and tone == last_tone:
			return
		drive(tone, Vector3.ZERO, ease_share)
		if eased.length_squared() < 0.0000001 and on:
			eased = Vector3.ZERO
			settled = true

	## drive() with no twist about y, which is all walking asks for.
	func bend(tone: float, x: float, z: float, ease_share: float) -> void:
		if tone != last_tone or not on or eased.y != 0.0:
			drive(tone, Vector3(x, 0.0, z), ease_share)
			if absf(eased.y) < 0.0001:
				eased.y = 0.0
			return
		settled = false
		eased.x += (x - eased.x) * ease_share
		eased.z += (z - eased.z) * ease_share
		if absf(at.x - eased.x) > step:
			at.x = eased.x
			joint.set_param_x(Generic6DOFJoint3D.PARAM_ANGULAR_SPRING_EQUILIBRIUM_POINT, at.x)
		if absf(at.z - eased.z) > step:
			at.z = eased.z
			joint.set_param_z(Generic6DOFJoint3D.PARAM_ANGULAR_SPRING_EQUILIBRIUM_POINT, at.z)

	func drive(tone: float, target: Vector3, ease_share: float) -> void:
		settled = false
		last_tone = tone
		if fresh:
			fresh = false
			eased = target
		else:
			eased = eased.lerp(target, ease_share)
		var want_k := stiffness * tone
		var want_c := damping * maxf(tone, 0.25)
		if want_k <= 0.0:
			if on or k < 0.0:
				on = false
				k = 0.0
				joint.set_flag_x(Generic6DOFJoint3D.FLAG_ENABLE_ANGULAR_SPRING, false)
				joint.set_flag_y(Generic6DOFJoint3D.FLAG_ENABLE_ANGULAR_SPRING, false)
				joint.set_flag_z(Generic6DOFJoint3D.FLAG_ENABLE_ANGULAR_SPRING, false)
			return
		if not on:
			on = true
			k = -1.0   # send everything again
			c = -1.0
			at = Vector3(INF, INF, INF)
			joint.set_flag_x(Generic6DOFJoint3D.FLAG_ENABLE_ANGULAR_SPRING, true)
			joint.set_flag_y(Generic6DOFJoint3D.FLAG_ENABLE_ANGULAR_SPRING, true)
			joint.set_flag_z(Generic6DOFJoint3D.FLAG_ENABLE_ANGULAR_SPRING, true)
		if k < 0.0 or absf(k - want_k) > 0.02 * stiffness:
			k = want_k
			joint.set_param_x(Generic6DOFJoint3D.PARAM_ANGULAR_SPRING_STIFFNESS, k)
			joint.set_param_y(Generic6DOFJoint3D.PARAM_ANGULAR_SPRING_STIFFNESS, k)
			joint.set_param_z(Generic6DOFJoint3D.PARAM_ANGULAR_SPRING_STIFFNESS, k)
		if c < 0.0 or absf(c - want_c) > 0.02 * damping:
			c = want_c
			joint.set_param_x(Generic6DOFJoint3D.PARAM_ANGULAR_SPRING_DAMPING, c)
			joint.set_param_y(Generic6DOFJoint3D.PARAM_ANGULAR_SPRING_DAMPING, c)
			joint.set_param_z(Generic6DOFJoint3D.PARAM_ANGULAR_SPRING_DAMPING, c)
		if absf(at.x - eased.x) > step:
			at.x = eased.x
			joint.set_param_x(Generic6DOFJoint3D.PARAM_ANGULAR_SPRING_EQUILIBRIUM_POINT, at.x)
		if absf(at.y - eased.y) > step:
			at.y = eased.y
			joint.set_param_y(Generic6DOFJoint3D.PARAM_ANGULAR_SPRING_EQUILIBRIUM_POINT, at.y)
		if absf(at.z - eased.z) > step:
			at.z = eased.z
			joint.set_param_z(Generic6DOFJoint3D.PARAM_ANGULAR_SPRING_EQUILIBRIUM_POINT, at.z)


# --- Building --------------------------------------------------------------

func _build() -> void:
	heading = owner_zombie.global_rotation.y if owner_zombie else global_rotation.y
	desired_heading = heading
	_seed = randf() * 100.0
	_phase = randf()   # not every zombie on the same foot
	gait = ZombieGaitStyle.for_look(look)   # each model moves its own way
	arm_motion = ZombieArmMotion.pick(gait.walk, gait.temper)
	var origin: Transform3D = owner_zombie.global_transform if owner_zombie else global_transform
	origin.basis = Basis(Vector3.UP, heading)

	var layout := rig.make_layout(look)
	var rest := {}
	for nm: String in layout:
		var p: Dictionary = layout[nm]
		var body := RigidBody3D.new()
		body.name = nm
		body.top_level = true
		body.mass = float(p.mass) * mass_multiplier
		body.can_sleep = false
		body.linear_damp = 0.25
		body.angular_damp = 0.5
		var shape := CollisionShape3D.new()
		shape.shape = p.shape
		shape.transform = p.shape_xform
		body.add_child(shape)
		add_child(body)
		body.global_transform = origin * Transform3D(Basis.IDENTITY, p.pos)
		body.set_meta("zone", p.zone)
		bodies[nm] = body
		region[nm] = p.region
		limb_damage[nm] = 0.0
		rest[nm] = Transform3D(Basis.IDENTITY, p.pos)

	var all: Array = bodies.values()
	for i in all.size():
		for k in range(i + 1, all.size()):
			(all[i] as RigidBody3D).add_collision_exception_with(all[k])
	for nm: String in layout:
		var p: Dictionary = layout[nm]
		if p.parent == "":
			continue
		var limit: float = JOINT_LIMIT.get(nm, 0.8)
		joints[nm] = _joint("Joint_" + nm, origin * Transform3D(Basis.IDENTITY, p.joint),
				bodies[p.parent], bodies[nm], limit, JOINT_RANGE.get(nm, {}))
	if layout.has("thigh_l") and layout.has("shin_l") and layout.has("foot_l"):
		_leg_len = [((layout.shin_l.joint as Vector3) - (layout.thigh_l.joint as Vector3)).length(),
				((layout.foot_l.joint as Vector3) - (layout.shin_l.joint as Vector3)).length(),
				(layout.foot_l.joint as Vector3).y - 0.0]
		for side: String in ["l", "r"]:
			_hip_local[side] = (layout["thigh_" + side].joint as Vector3) - (layout.pelvis.pos as Vector3)
	if layout.has("arm_l") and layout.has("forearm_l") and layout.has("hand_l"):
		_arm_len = [((layout.forearm_l.joint as Vector3) - (layout.arm_l.joint as Vector3)).length(),
				((layout.hand_l.joint as Vector3) - (layout.forearm_l.joint as Vector3)).length() + 0.07]
		for side: String in ["l", "r"]:
			_shoulder_local[side] = (layout["arm_" + side].joint as Vector3) - (layout.torso.pos as Vector3)
			var upper := (layout["forearm_" + side].joint as Vector3) - (layout["arm_" + side].joint as Vector3)
			var fore := (layout["hand_" + side].joint as Vector3) - (layout["forearm_" + side].joint as Vector3)
			var a_up := atan2(-upper.z, -upper.y)
			_arm_rest[side] = Vector2(a_up, atan2(-fore.z, -fore.y) - a_up)
	for nm in UPRIGHT:
		var anchor := AnimatableBody3D.new()
		anchor.name = "Upright_" + nm
		anchor.top_level = true
		anchor.sync_to_physics = false
		anchor.collision_layer = 0
		anchor.collision_mask = 0
		var shape := CollisionShape3D.new()
		var dot := SphereShape3D.new()
		dot.radius = 0.01
		shape.shape = dot
		anchor.add_child(shape)
		add_child(anchor)
		var at := Transform3D(origin.basis, (bodies[nm] as Node3D).global_position)
		anchor.global_transform = at
		_anchors[nm] = anchor
		_anchor_joints[nm] = _joint("UprightJoint_" + nm, at, anchor, bodies[nm], -1.0)
	stand_height = rig.stand_height
	rig.bind(rest)
	for side: String in ["l", "r"]:
		_hand_axes[side] = rig.hand_axes(side)
	_finish_build()


## A joint from a to b at xform. limit < 0: no limits at all (the anchors), so
## it only turns b, never holds it in place.
func _joint(joint_name: String, xform: Transform3D, a: Node3D, b: Node3D, limit: float, ranges := {}) -> Generic6DOFJoint3D:
	var j := Generic6DOFJoint3D.new()
	j.name = joint_name
	j.top_level = true
	if limit < 0.0:
		j.set_flag_x(Generic6DOFJoint3D.FLAG_ENABLE_LINEAR_LIMIT, false)
		j.set_flag_y(Generic6DOFJoint3D.FLAG_ENABLE_LINEAR_LIMIT, false)
		j.set_flag_z(Generic6DOFJoint3D.FLAG_ENABLE_LINEAR_LIMIT, false)
		j.set_flag_x(Generic6DOFJoint3D.FLAG_ENABLE_ANGULAR_LIMIT, false)
		j.set_flag_y(Generic6DOFJoint3D.FLAG_ENABLE_ANGULAR_LIMIT, false)
		j.set_flag_z(Generic6DOFJoint3D.FLAG_ENABLE_ANGULAR_LIMIT, false)
	else:
		var either := [-limit, limit]
		var x: Array = ranges.get("x", either)
		var y: Array = ranges.get("y", either)
		var z: Array = ranges.get("z", either)
		j.set_param_x(Generic6DOFJoint3D.PARAM_ANGULAR_LOWER_LIMIT, x[0])
		j.set_param_x(Generic6DOFJoint3D.PARAM_ANGULAR_UPPER_LIMIT, x[1])
		j.set_param_y(Generic6DOFJoint3D.PARAM_ANGULAR_LOWER_LIMIT, y[0])
		j.set_param_y(Generic6DOFJoint3D.PARAM_ANGULAR_UPPER_LIMIT, y[1])
		j.set_param_z(Generic6DOFJoint3D.PARAM_ANGULAR_LOWER_LIMIT, z[0])
		j.set_param_z(Generic6DOFJoint3D.PARAM_ANGULAR_UPPER_LIMIT, z[1])
	j.transform = xform
	j.node_a = NodePath("../" + String(a.name))
	j.node_b = NodePath("../" + String(b.name))
	add_child(j)
	return j


func _finish_build() -> void:
	for nm in bodies:
		var body: RigidBody3D = bodies[nm]
		body.set_meta("zombie", owner_zombie)
		body.set_meta("region", PART_REGION[nm])
	_set_layers(true)
	for side: String in ["l", "r"]:
		_knee_local[side] = (bodies["shin_" + side] as Node3D).global_transform.affine_inverse() \
				* (joints["shin_" + side] as Node3D).global_position
	_pelvis = bodies["pelvis"]
	_foot_l = bodies["foot_l"]
	_foot_r = bodies["foot_r"]
	_plant["leg_l"] = _foot_l.global_position
	_plant["leg_r"] = _foot_r.global_position
	_root = (bodies["pelvis"] as Node3D).global_position
	for nm: String in WALK_ORDER:
		var d := Drive.new(joints[nm], MUSCLES[nm])
		_drives[joints[nm]] = d
		_walk_drives.append(d)
	for nm: String in ["pelvis", "torso"]:
		var d := Drive.new(_anchor_joints[nm], UPRIGHT[nm])
		_drives[_anchor_joints[nm]] = d
		_walk_drives.append(d)
	_update_mass()
	# Spawn already standing (no get-up ramp, no spurious got_up signal).
	_assist = 1.0
	_was_active = true


## standing: pelvis and torso block the player. Off it (down or dead), the body
## is a plain ragdoll the player can walk through.
func _set_layers(standing: bool) -> void:
	for nm in bodies:
		if severed.has(nm):
			continue
		var body: RigidBody3D = bodies[nm]
		body.collision_layer = Combat.LAYER_RAGDOLL
		body.collision_mask = Combat.LAYER_WORLD | Combat.LAYER_RAGDOLL | Combat.LAYER_PROPS
		if standing:
			body.collision_mask |= Combat.LAYER_PLAYER
			if nm in BLOCKERS:
				body.collision_layer |= Combat.LAYER_ZOMBIE


# --- Main loop ---------------------------------------------------------------

func _physics_process(tick: float) -> void:
	if coast:
		_coast(tick)
		return
	Drive.step = TARGET_STEP if _coasted <= 0.0 else TARGET_STEP_COASTED
	if _just_walking():
		_walk(tick)
		return
	if dead and _assist <= 0.0 and _death_twitch <= 0.0 and _loose_arm.is_empty() and not _was_alive:
		_lie_dead(tick)
		return
	# Catches up on the frames it coasted through.
	var delta := tick + _coasted
	_ease_share = TARGET_EASE if _coasted <= 0.0 else 1.0 - pow(1.0 - TARGET_EASE, roundf(delta / tick))
	_coasted = 0.0
	_foot_hold.clear()
	_tick = tick
	_time += tick   # (coasting kept this, the heading and the step rhythm going)
	for w in anatomy.wounds:
		w.age += delta   # ages wounds for the bleed visuals; blood is never drained
	_flinch = maxf(0.0, _flinch - delta * 2.5)
	_knockdown = maxf(0.0, _knockdown - delta)
	if not _slack.is_empty():
		for chain: String in _slack.keys():
			_slack[chain] = float(_slack[chain]) - delta
			if float(_slack[chain]) <= 0.0:
				_slack.erase(chain)
	_kick *= exp(-KICK_RECOVER * delta)
	if reach > 0.0:
		_tick_strike(delta)
	_buckle_hold = maxf(0.0, _buckle_hold - delta)
	if _buckle_hold <= 0.0:
		for side: String in _leg_buckle:
			_leg_buckle[side] = maxf(0.0, float(_leg_buckle[side]) - BUCKLE_RECOVER * delta)
	_sag = maxf(_leg_buckle.l, _leg_buckle.r)
	for side: String in _leg_trauma:
		_leg_trauma[side] = maxf(0.0, float(_leg_trauma[side]) - LEG_TRAUMA_FADE * delta)
	_struggle_t = maxf(0.0, _struggle_t - delta)
	_trip_cd = maxf(0.0, _trip_cd - delta)
	if not _loose_arm.is_empty():
		_tick_loose_arms(delta)
	_daze = maxf(0.0, _daze - delta)
	_arm_settle = maxf(0.0, _arm_settle - delta / ARM_SETTLE_TIME)
	_pain = move_toward(_pain, 0.0, PAIN_DECAY * delta)
	if not _clutch.is_empty():
		_clutch.t = float(_clutch.t) - delta
		if float(_clutch.t) <= 0.0 or _pain < PAIN_NOTICE or not is_instance_valid(_clutch.part):
			_clutch = {}
	heading = rotate_toward(heading, desired_heading, Config.zombie_turn_rate * tick)

	var awake := not dead and _knockdown <= 0.0
	var active := awake and _can_stand()
	_crawling = awake and not active
	if _crawling and not _was_crawling:
		_struggle_t = STRUGGLE_TIME   # tries to push itself up before it gives in and crawls
		_hand_plant = {"l": Vector3.ZERO, "r": Vector3.ZERO}
		_hand_reaching = {"l": false, "r": false}
	if _crawling != _was_crawling:
		_slide_legs(_crawling)
	_was_crawling = _crawling
	if active or _crawling:
		_assist = minf(_assist + delta / 0.7, 1.0)
	else:
		_assist = maxf(_assist - delta / 0.35, 0.0)
	var tone := _assist * strength

	if active and _getup_t >= 0.0:
		_getup_t += delta
		_advance_getup(delta)
	if not active or _getup_t >= 0.0:
		_foot_goal.clear()
	if active and _getup_t >= 0.0:
		desired_vel = Vector3.ZERO
		state = State.RECOVER
		_drive_root(delta, tone)
		_tick_getup(tone)
	elif active:
		var slow := 0.75 if not _clutch.is_empty() else 1.0
		var dazed := _daze_share()
		var heading_off := sin(_time * 1.3) * DAZE_DRIFT * dazed   # reels off its line
		var want := travel_dir.rotated(Vector3.UP, heading_off) * walk_speed * slow \
				* (1.0 - 0.6 * _sag) * (1.0 - DAZE_SLOW * dazed)
		if dazed > 0.0:
			# The knees go now and then: a sag on alternate sides as it staggers.
			var wob := sin(_time * 2.6)
			var side := "l" if wob > 0.0 else "r"
			_leg_buckle[side] = maxf(float(_leg_buckle[side]), absf(wob) * DAZE_WOBBLE * dazed)
		desired_vel = desired_vel.move_toward(want, MOVE_ACCEL * delta)
		state = State.WALK if desired_vel.length() > 0.15 else State.STAND
		_drive_root(delta, tone)
		var be := _balance_error()
		_off_balance = move_toward(_off_balance, clampf((be - CATCH_LINE * 0.7) / 0.8, 0.0, 1.0), delta * (5.0 if be > CATCH_LINE * 0.7 else 1.5))
		_drive_gait(delta, tone, be)
	else:
		desired_vel = Vector3.ZERO
		state = State.DEAD if dead else State.FALLEN
		_root = (bodies["pelvis"] as Node3D).global_position
		if _crawling:
			_tick_crawl(delta, tone)
	if active and _getup_t < 0.0 and arm_motion:
		arm_motion.tick(delta, _phase, _player_distance(),
				clampf(Vector2(desired_vel.x, desired_vel.z).length() / 0.6, 0.0, 1.0))
	_place_anchors()
	if active and _getup_t < 0.0 and _is_plain():
		_drive_walk(tone)
	else:
		_drive_muscles(tone if (active or _crawling) else tone * 0.5, not (active or _crawling))
	if active and _getup_t < 0.0:
		_drive_clutch(tone)
	else:
		_off_balance = 0.0
	_tick_reactions(delta, tone, active)
	_tick_grip(delta, active)

	if _was_alive and dead:
		_was_alive = false
		died.emit()
	if active and not _was_active:
		_set_layers(true)
		_getup_t = 0.0   # up through hands and knees, then kneeling
		_getup_stage = 0
		_getup_k = 0.0
		_getup_stall = 0.0
		_kneel_hold = KNEEL_HOLD if _kneel_pending else 0.0
		_kneel_pending = false
		got_up.emit()
	elif _was_active and not active:
		_set_layers(false)
		if not dead:
			fell.emit()
	_was_active = active
	_bleed_visuals(delta)


## Dead, limp and done twitching: a plain ragdoll that the physics may put to
## sleep (a hit, a blast or a bump wakes it). All it still does is bleed, and
## its hands finish falling open.
func _lie_dead(tick: float) -> void:
	if not _resting:
		_resting = true
		for nm in bodies:
			if is_instance_valid(bodies[nm]):
				(bodies[nm] as RigidBody3D).can_sleep = true
	_coasted += tick
	if (Engine.get_physics_frames() + get_instance_id()) % DEAD_EVERY != 0:
		return
	_time += _coasted
	_tick_grip(_coasted, false)
	_bleed_visuals(_coasted)
	_coasted = 0.0


## Upright and simply walking, with nothing going on that needs every frame.
func can_coast() -> bool:
	return _was_active and _knockdown <= 0.0 and _getup_t < 0.0 and not dead and _assist >= 1.0 \
			and _stumble <= 0.0 and _jolt_window <= 0.0 and _sag <= 0.0 and reach <= 0.0 \
			and _slack.is_empty() and _foot_hold.size() == 2 \
			and _coasted < 0.06 and _is_plain()


## Between full updates of a walking zombie: the joints' springs hold the pose
## by themselves, so only the forces that carry it (hips and feet) are worked
## out again, toward where the last full update was sending them.
func _coast(tick: float) -> void:
	_coasted += tick
	_time += tick
	heading = rotate_toward(heading, desired_heading, Config.zombie_turn_rate * tick)
	_phase = fposmod(_phase + tick * _step_rate, 1.0)
	if not unseen:
		_place_anchors()   # (or its head shakes)
	_root += desired_vel * tick
	var pelvis := _pelvis
	var f := (_root - pelvis.global_position) * ROOT_KP - (pelvis.linear_velocity - desired_vel) * ROOT_KD
	f.y += _mass_total * _g()
	pelvis.apply_central_force(f.limit_length(_mass_total * _g() * 3.0) * _assist * strength)
	for side: String in SIDES:
		var h: Array = _foot_hold[side]
		var vel: Vector3 = h[1]
		h[0] = (h[0] as Vector3) + vel * tick
		var foot := _foot_l if side == "l" else _foot_r
		var push := ((h[0] as Vector3) - foot.global_position) * float(h[2]) - (foot.linear_velocity - vel) * float(h[3])
		foot.apply_central_force(push.limit_length(FOOT_FORCE_MAX) * float(h[4]))


# --- Plain walking --------------------------------------------------------------
# Nearly every zombie, nearly all the time, is just walking or running after
# someone. _walk() is one full update of that and nothing else: the same sums as
# _drive_root, _drive_gait, _place_anchors, _drive_muscles and _tick_grip come to
# with no wound, stumble, fall or daze to act out, worked out in one go with
# what they share looked up once. It's about half the cost, which is what a crowd's
# frame rate hangs on. Change one of those, change it here too.

## Whether that's all it's doing. (The ground is this frame's: Zombie looked it up.)
func _just_walking() -> bool:
	return _was_active and _knockdown <= 0.0 and _getup_t < 0.0 and not dead and _assist >= 1.0 \
			and _stumble <= 0.0 and _jolt_window <= 0.0 and _sag <= 0.0 and _buckle_hold <= 0.0 \
			and _slack.is_empty() and _struggle_t <= 0.0 and _flinch <= 0.0 and _guard <= 0.0 \
			and _reel.length_squared() <= 1.0 and _loose_arm.is_empty() and _is_plain() \
			and _ground_frame == Engine.get_physics_frames() and _ground_cache != null


func _walk(tick: float) -> void:
	var hidden := unseen and not _walk_drives[0].fresh
	var delta := tick + _coasted
	var share := TARGET_EASE if _coasted <= 0.0 else 1.0 - pow(1.0 - TARGET_EASE, roundf(delta / tick))
	_ease_share = share
	_coasted = 0.0
	_tick = tick
	_time += tick
	if _kick != Vector3.ZERO:
		_kick *= exp(-KICK_RECOVER * delta)
		if _kick.length_squared() < 0.000001:
			_kick = Vector3.ZERO
	if reach > 0.0:
		_tick_strike(delta)
	if _leg_trauma.l > 0.0 or _leg_trauma.r > 0.0:
		_leg_trauma.l = maxf(0.0, float(_leg_trauma.l) - LEG_TRAUMA_FADE * delta)
		_leg_trauma.r = maxf(0.0, float(_leg_trauma.r) - LEG_TRAUMA_FADE * delta)
	_trip_cd = maxf(0.0, _trip_cd - delta)
	_pain = move_toward(_pain, 0.0, PAIN_DECAY * delta)
	heading = rotate_toward(heading, desired_heading, Config.zombie_turn_rate * tick)
	desired_vel = desired_vel.move_toward(travel_dir * walk_speed, MOVE_ACCEL * delta)
	var vel := desired_vel
	state = State.WALK if vel.length() > 0.15 else State.STAND
	var speed := Vector2(vel.x, vel.z).length()
	var pelvis_xf := _pelvis.global_transform
	var ppos := pelvis_xf.origin
	var ground_y: float = (_ground_cache as Vector3).y
	var g := _g()
	var walking := clampf(speed / 0.6, 0.0, 1.0)

	# The hips (_drive_root).
	_root += vel * tick
	var lead := Vector2(_root.x - ppos.x, _root.z - ppos.z)
	if lead.length_squared() > ROOT_LEAD * ROOT_LEAD:
		lead = lead.normalized() * ROOT_LEAD
		_root.x = ppos.x + lead.x
		_root.z = ppos.z + lead.y
	_root.y = ground_y + stand_height * (1.0 - walking * (WALK_CROUCH + lerpf(HIP_BOB, RUN_HIP_BOB, _run) * (0.5 + 0.5 * cos(_phase * TAU * 2.0))))
	var f := (_root - ppos) * ROOT_KP - (_pelvis.linear_velocity - vel) * ROOT_KD
	f.y += _mass_total * g
	_pelvis.apply_central_force(f.limit_length(_mass_total * g * 3.0) * strength)

	# How far it is off balance (_balance_error).
	var plant_l: Vector3 = _plant.leg_l
	var plant_r: Vector3 = _plant.leg_r
	var off := _center_of_mass() - (plant_l + plant_r) * 0.5
	off.y = 0.0
	var be := off.length() / SUPPORT_RADIUS + pelvis_xf.basis.y.angle_to(Vector3.UP)
	_off_balance = move_toward(_off_balance, clampf((be - CATCH_LINE * 0.7) / 0.8, 0.0, 1.0), delta * (5.0 if be > CATCH_LINE * 0.7 else 1.5))

	# The feet (_drive_gait).
	_run = move_toward(_run, smoothstep(RUN_FROM, RUN_FULL, speed), delta * 2.0)
	var period := clampf(STRIDE_TIME_BASE - STRIDE_TIME_PER_MPS * speed, MIN_STEP_PERIOD * 2.0, STRIDE_TIME_BASE)
	period = lerpf(period * gait.cadence, clampf(RUN_STRIDE_TIME * RUN_CADENCE_SPEED / maxf(speed, 0.1), RUN_MIN_STRIDE_TIME, RUN_STRIDE_TIME), _run)
	var catch_off := Vector3.ZERO
	if be > CATCH_LINE:
		period *= CATCH_QUICK
		var drift := _com_velocity() - vel
		drift.y = 0.0
		var fall := off + drift * sqrt(maxf(stand_height, 0.3) / g)
		if fall.length() > 0.001:
			catch_off = (fall * CAPTURE_GAIN).limit_length(CAPTURE_MAX)
			if catch_off.length() < CATCH_DIST:
				catch_off = fall.normalized() * CATCH_DIST
	_step_rate = 1.0 / period
	_phase = fposmod(_phase + tick * _step_rate, 1.0)
	var duty := lerpf(0.5, RUN_DUTY, _run)
	var swing_share := 1.0 - duty
	var step := (vel.normalized() if speed > 0.05 else -pelvis_xf.basis.z) \
			* clampf(speed * period * duty * 0.5, 0.0, lerpf(MAX_STEP, RUN_MAX_STEP, _run))
	var max_reach := lerpf(MAX_REACH, RUN_MAX_REACH, _run)
	var stepping := speed > 0.05 or be > CATCH_LINE
	var look_down := false
	if anyone_down and _trip_cd <= 0.0:
		_trip_look = not _trip_look
		look_down = _trip_look
	for side: String in SIDES:
		var left := side == "l"
		var leg := "leg_l" if left else "leg_r"
		var hip := ppos + pelvis_xf.basis.x * (-HIP_SPREAD if left else HIP_SPREAD)
		var ph := _phase if left else fposmod(_phase + 0.5, 1.0)
		var power := _leg_power(side)
		var landing := hip + (step + catch_off) * power
		if catch_off != Vector3.ZERO:
			var out := landing - hip
			out.y = 0.0
			landing = hip + out.limit_length(maxf(CAPTURE_MAX, step.length()))
		landing.y = ground_y
		var swinging := ph < swing_share and stepping
		if swinging and look_down:
			var snag = _snagged_on(side)
			if snag != null:
				_trip_cd = TRIP_COOLDOWN   # one roll per catch, not one every frame
				look_down = false
				if randf() < TRIP_CHANCE:
					_trip(side, snag, speed, step.normalized())
					_was_swinging[side] = false
					_foot_goal.erase(side)
					_foot_hold.erase(side)
					continue
		var foot: RigidBody3D = _foot_l if left else _foot_r
		if swinging:
			var t := ph / swing_share
			var tgt := (plant_l if left else plant_r).lerp(landing, t)
			tgt.y = ground_y + lerpf(sin(t * PI), sin(pow(t, 0.7) * PI), _run) \
					* lerpf(SWING_LIFT * float(gait.foot_lift[side]), RUN_SWING_LIFT, _run) * clampf(speed / 0.6, 0.3, 1.0)
			_foot_goal[side] = tgt
			_drive_swing_foot(side, tgt, strength * power * lerpf(0.6, 1.0, _run), delta)
		else:
			var tgt: Vector3 = landing if _was_swinging[side] else (plant_l if left else plant_r)   # the swing just ended: down here
			var away := tgt - hip
			away.y = 0.0
			if away.length_squared() > max_reach * max_reach:
				tgt = hip + away.normalized() * max_reach
				tgt.y = ground_y
			if _was_swinging[side] and Gore.pools_about and _gore_node():
				_gore.tread(self, side, tgt, -foot.global_basis.z)
			_plant[leg] = tgt
			tgt.y = ground_y
			_foot_goal[side] = tgt
			foot.apply_central_force(((tgt - foot.global_position) * FOOT_KP - foot.linear_velocity * FOOT_KD).limit_length(FOOT_FORCE_MAX) * strength)
			_foot_hold[side] = [tgt, Vector3.ZERO, FOOT_KP, FOOT_KD, strength]
			_swing_prev.erase(side)
		_was_swinging[side] = swinging
	if _foot_goal.size() < 2:
		return   # tripped: the rest of it takes that up next frame

	if not hidden:
		arm_motion.tick(delta, _phase, _player_distance(), walking)
	_place_anchors()

	# The springs (_drive_walk) and the fingers (_tick_grip).
	var bob := ARM_BOB * clampf(speed / 1.5, 0.0, 1.0)
	var face := Basis(Vector3.UP, heading)
	var fwd := -face.z
	var pitch := asin(clampf(-pelvis_xf.basis.z.y, -1.0, 1.0))   # the pelvis leans with the stoop; joint targets are relative to it
	var l1: float = _leg_len[0]
	var l2: float = _leg_len[1]
	var i := 0
	for side: String in SIDES:
		if not hidden:
			var arm := strength * _arm_tone(side)
			var pose := _arm_pose(side, bob)
			var quick := share if _strike < 0.0 else maxf(share, 0.5)
			_walk_drives[i].bend(arm, pose.x, pose.y, quick)
			_walk_drives[i + 1].bend(arm, pose.z, _twist[side], quick)
			_walk_drives[i + 2].rest(strength, share)
		# _leg_ik, with no buckle
		var at_hip: Vector3 = _hip_local[side]
		var hip := ppos + face * at_hip
		hip.y = _root.y + at_hip.y
		var d: Vector3 = hip - (_foot_goal[side] as Vector3)
		var ahead := -d.dot(fwd)
		var down := d.y - float(_leg_len[2])
		var span := clampf(sqrt(ahead * ahead + down * down), absf(l1 - l2) + 0.01, l1 + l2 - 0.001)
		var knee := PI - acos(clampf((l1 * l1 + l2 * l2 - span * span) / (2.0 * l1 * l2), -1.0, 1.0))
		var flex := atan2(ahead, down) + acos(clampf((l1 * l1 + span * span - l2 * l2) / (2.0 * l1 * span), -1.0, 1.0)) + pitch
		_walk_drives[i + 3].bend(strength * LEG_IK_TONE, HIP_FLEX_SIGN * flex, 0.0, share)
		_walk_drives[i + 4].bend(strength * LEG_IK_TONE, KNEE_SIGN * knee, 0.0, share)
		_walk_drives[i + 5].rest(strength, share)
		i += 6
		if hidden:
			continue
		# Half-clawed, twitching, hooked as the arms come up to strike.
		var salt := 0.0 if side == "l" else 2.0
		var claw := lerpf(GRIP_CLAW.x, GRIP_CLAW.y, fposmod(_seed * (3.1 if side == "l" else 5.7), 1.0))
		var want := lerpf(claw, STRIKE_CLAW, reach) + sin(_time * 2.3 + _seed * 4.0 + salt) * 0.08
		var grip := move_toward(_grip[side], clampf(want, 0.0, 1.0), GRIP_RATE * delta)
		_grip[side] = grip
		rig.grip[side] = grip
		_twist[side] = move_toward(_twist[side], 0.0, delta * 1.5)
		_twist_used[side] = false
	_walk_drives[12].rest(strength, share)
	if not hidden:
		var drop := lerpf(gait.head_drop, gait.run_head_drop, _run) * _droop()
		var tilt := (gait.head_tilt * 0.5 + sin(_time * 0.7 + _seed) * gait.head_loll) * (1.0 - _run) * 2.0
		var crane := _strike_crane()
		_walk_drives[13].bend(strength, drop * 0.6 + crane.x, tilt * 0.6, share)
		_walk_drives[14].bend(strength, drop * 0.4 + crane.y, tilt * 0.4, share)
	_walk_drives[15].rest(strength, share)
	_walk_drives[16].rest(strength, share)
	if not _bleeders.is_empty():
		_bleed_visuals(delta)


# The plugin's posture and lean torques are replaced by the springs below.
func _drive_posture(_cons: float) -> void:
	pass


func _drive_lean(_cons: float) -> void:
	pass


# --- Muscles -------------------------------------------------------------------

## Smooth noise in -1..1 for this zombie: three unrelated sines at rates set
## by its seed, so it never repeats and no two zombies share it.
func _noise(rate: float, salt: float) -> float:
	var k := _seed * 1.37 + salt * 11.0
	return (sin(_time * rate * (1.0 + fposmod(k, 0.5)) + k)
			+ sin(_time * rate * 2.31 + k * 1.9) * 0.6
			+ sin(_time * rate * 0.47 + k * 3.7) * 0.4) / 2.0


## Where the anchors want the pelvis and torso: upright and facing `heading`,
## stooped forward as it walks, kicked by hits; face down when crawling.
func _place_anchors() -> void:
	if _getup_t < 0.0 and not _crawling and _sag <= 0.0 and _kick.length_squared() < 0.000001 and _leg_buckle.l <= 0.0 and _leg_buckle.r <= 0.0:
		_place_anchors_walking()
		return
	var face := Basis(Vector3.UP, heading)
	var speed := Vector2(desired_vel.x, desired_vel.z).length()
	var kick := Basis.IDENTITY
	if _kick.length() > 0.001:
		kick = Basis(_kick.normalized(), _kick.length())
	var stoop := HUNCH + LEAN_PER_MPS * speed + RUN_LEAN * _run + _wound_hunch + _sag * 0.18   # leans a little over the folding knee
	stoop += lerpf(gait.hunch, gait.run_lean, _run)
	_stoop = stoop
	# This zombie's walk (ZombieGaitStyle): it pitches forward as each foot lands
	# and its shoulders twist with the steps.
	# Toned down (SWAY_*) and never quite the same twice: how big each step's
	# sway is and when it peaks wander on this zombie's own slow noise.
	var stride := clampf(speed / 0.6, 0.0, 1.0) * (1.0 - _run)
	var amp := 1.0 + SWAY_VARY * _noise(1.3, 1.0)
	var late := SWAY_LAG * _noise(1.7, 2.0)
	var blow := _strike_trunk() if reach > 0.0 else Vector3.ZERO
	var blow_up := STRIKE_STRAIGHT * _strike_at().x if reach > 0.0 else 0.0
	stoop += blow.x - stoop * blow_up
	stoop += gait.lurch * SWAY_LURCH * amp * (0.5 + 0.5 * cos(_phase * TAU * 2.0 + late)) * stride
	var twist := Basis(Vector3.UP, sin(_phase * TAU + late) * gait.twist * SWAY_TWIST * amp * stride + blow.y)
	var pelvis_basis := face
	var torso_basis := kick * face * twist * Basis(Vector3.RIGHT, -stoop)
	if _getup_t >= 0.0:
		var pose := _getup_pose()
		pelvis_basis = face * Basis(Vector3.RIGHT, -float(pose.pelvis_pitch))
		torso_basis = face * Basis(Vector3.RIGHT, -float(pose.torso_pitch))
	elif _crawling:
		pelvis_basis = face * Basis(Vector3.RIGHT, -CRAWL_PRONE * 0.9)
		torso_basis = kick * face * Basis(Vector3.RIGHT, -CRAWL_PRONE)
	else:
		var roll := (float(_leg_buckle.l) - float(_leg_buckle.r)) * BUCKLE_ROLL   # hips sag to the buckled side
		pelvis_basis = Basis(-face.z, roll) * face
		# This zombie's walk: a roll over each step, or a list to one side.
		var walking := clampf(speed / 0.6, 0.0, 1.0) * (1.0 - _run)
		var weave := SWAY_WEAVE * _noise(0.6, 3.0)   # drifts off upright now and then
		roll += (sin(_phase * TAU + late) * gait.roll * SWAY_ROLL * amp * walking + gait.lean_side + weave * walking) * (1.0 - _run)
		torso_basis = Basis(-face.z, roll * 0.6 + blow.z) * torso_basis
		if _kick.length() > 0.001:
			pelvis_basis = Basis(_kick.normalized(), _kick.length() * 0.4) * pelvis_basis
	for nm in _anchors:
		var anchor: AnimatableBody3D = _anchors[nm]
		var b := pelvis_basis if nm == "pelvis" else torso_basis
		anchor.global_transform = Transform3D(b, (bodies[nm] as Node3D).global_position)


## _place_anchors for a zombie with no hit, sag, crawl or get-up to show: the
## same poses with those left out.
func _place_anchors_walking() -> void:
	var speed := Vector2(desired_vel.x, desired_vel.z).length()
	_stoop = HUNCH + LEAN_PER_MPS * speed + RUN_LEAN * _run + _wound_hunch + lerpf(gait.hunch, gait.run_lean, _run)
	var stoop := _stoop
	var turn := 0.0
	var roll := gait.lean_side
	var walking := clampf(speed / 0.6, 0.0, 1.0) * (1.0 - _run)
	if walking > 0.0:
		var amp := (1.0 + SWAY_VARY * _noise(1.3, 1.0)) * walking
		var late := SWAY_LAG * _noise(1.7, 2.0)
		var swing := sin(_phase * TAU + late)
		stoop += gait.lurch * SWAY_LURCH * amp * (0.5 + 0.5 * cos(_phase * TAU * 2.0 + late))
		turn = swing * gait.twist * SWAY_TWIST * amp
		roll += swing * gait.roll * SWAY_ROLL * amp + SWAY_WEAVE * _noise(0.6, 3.0) * walking
	var blow := _strike_trunk() if reach > 0.0 else Vector3.ZERO
	var blow_up := STRIKE_STRAIGHT * _strike_at().x if reach > 0.0 else 0.0
	stoop += blow.x - stoop * blow_up
	turn += blow.y
	var face := Basis(Vector3.UP, heading)
	(_anchors.pelvis as Node3D).global_transform = Transform3D(face, _pelvis.global_position)
	(_anchors.torso as Node3D).global_transform = Transform3D(Basis(-face.z, roll * (1.0 - _run) * 0.6 + blow.z)
			* Basis(Vector3.UP, heading + turn) * Basis(Vector3.RIGHT, -stoop), (bodies.torso as Node3D).global_position)


## Nothing wrong with it: on its feet, whole, no wound to hold and not dazed.
func _is_plain() -> bool:
	return severed.is_empty() and broken_arms.is_empty() and broken_legs.is_empty() and _clutch.is_empty() \
			and _guard <= 0.05 and _daze <= 0.0 and _arm_settle <= 0.0 and _foot_goal.size() == 2


## _drive_muscles for a zombie that's simply walking, which is nearly all of them
## nearly all the time: the same springs, with each arm and leg worked out once.
func _drive_walk(tone: float) -> void:
	var share := _ease_share
	var trunk := 1.0
	var trunk_slack := 0.0
	if not _slack.is_empty():
		trunk_slack = _slack_share("trunk")
		trunk = 1.0 - (1.0 - HIT_SLACK) * trunk_slack
	var bob := ARM_BOB * clampf(Vector2(desired_vel.x, desired_vel.z).length() / 1.5, 0.0, 1.0)
	var i := 0
	for side: String in ["l", "r"]:
		var arm := tone
		var leg := tone
		if not _slack.is_empty():
			arm *= 1.0 - (1.0 - HIT_SLACK) * _slack_share("arm_" + side)
			leg *= 1.0 - (1.0 - HIT_SLACK) * _slack_share("leg_" + side)
		var loose := _arm_tone(side)
		var pose := _arm_pose(side, bob)
		var quick := share if _strike < 0.0 else maxf(share, 0.5)
		_walk_drives[i].drive(arm * loose, Vector3(pose.x, 0.0, pose.y), quick)
		_walk_drives[i + 1].drive(arm * loose, Vector3(pose.z, 0.0, float(_twist[side])), quick)
		_walk_drives[i + 2].drive(arm, Vector3.ZERO, share)
		var ik := _leg_ik(side)
		var lb := float(_leg_buckle[side])
		var give := (1.0 - 0.5 * lb) * LEG_IK_TONE
		_walk_drives[i + 3].drive(leg * give, Vector3(HIP_FLEX_SIGN * ik.x, 0.0, 0.0), share)
		_walk_drives[i + 4].drive(leg * give, Vector3(KNEE_SIGN * (ik.y + lb * BUCKLE_KNEE), 0.0, 0.0), share)
		_walk_drives[i + 5].drive(leg, Vector3.ZERO, share)
		i += 6
	_walk_drives[12].drive(tone, Vector3.ZERO, share)
	var drop := lerpf(gait.head_drop, gait.run_head_drop, _run) * _droop()
	var tilt := (gait.head_tilt * 0.5 * (1.0 - _run) + sin(_time * 0.7 + _seed) * gait.head_loll * (1.0 - _run)) * 2.0
	var crane := _strike_crane()
	_walk_drives[13].drive(tone * trunk, Vector3(drop, 0.0, tilt) * 0.6 + Vector3(crane.x, 0, 0), share)
	_walk_drives[14].drive(tone * trunk, Vector3(drop, 0.0, tilt) * 0.4 + Vector3(crane.y, 0, 0), share)
	_walk_drives[15].drive(tone, Vector3.ZERO, share)
	_walk_drives[16].drive(tone * (1.0 - 0.6 * trunk_slack), Vector3.ZERO, share)


## Sets every spring: its tone (limp, slack from a hit, broken, severed) and its
## target (arm bob and sway, attack reach, crawl pose).
## limp: knocked down or dead. The upright anchors let go at once and every joint
## keeps the pose it was in while its strength fades, so the body slumps from
## wherever it was (a dying crawler stays face down) instead of being hauled
## upright and into the standing pose for the moment the muscles take to fade.
func _drive_muscles(tone: float, limp := false) -> void:
	var trunk_slack := _slack_share("trunk")
	for nm in _anchor_joints:
		var t := tone * (1.0 - 0.6 * trunk_slack if nm == "torso" else 1.0)
		if limp:
			t = 0.0
		if _crawling:
			t *= 0.5 if _squirm_arch == 0.0 else 0.1   # squirming: let the spine bend the trunk
		_spring(_anchor_joints[nm], UPRIGHT[nm], t, Vector3.ZERO)

	var speed := Vector2(desired_vel.x, desired_vel.z).length()
	var bob := ARM_BOB * clampf(speed / 1.5, 0.0, 1.0)
	for nm: String in MUSCLES:
		if not joints.has(nm) or not is_instance_valid(joints[nm]):
			continue
		var t := tone
		var target := Vector3.ZERO
		var side := nm.right(1)
		if limp and not (severed.has(nm) and float(_loose_arm.get(side, 0.0)) > 0.0):
			var held: Vector3 = (_drives[joints[nm]] as Drive).eased
			_spring(joints[nm], MUSCLES[nm], 0.0 if severed.has(nm) else t, held)
			continue
		match region[nm]:
			"arm":
				if severed.has(nm):
					t = 0.0
					if float(_loose_arm.get(side, 0.0)) > 0.0:
						# Cut off, the nerves still fire: the elbow and wrist clench and let go.
						var left := float(_loose_arm[side]) / LOOSE_ARM_TIME
						var clench := 0.5 + 0.5 * sin(_time * LOOSE_ARM_RATE + (0.0 if side == "l" else 1.7))
						t = LOOSE_ARM_TONE * left
						target = Vector3(-clench * (1.4 if nm.begins_with("forearm") else 0.7), 0.0, 0.0)
				elif broken_arms.has(side):
					t *= BROKEN_TONE
				elif _crawling:
					target = _crawl_arm_target(nm, side)
					t *= CRAWL_ARM_TONE
				elif _getup_t >= 0.0:
					# Helping itself up: the arm reaches for where the hand is pushing
					# (the floor, then its thigh), stiff enough to bear weight.
					var ik := _arm_ik(side, _getup_hand_goal(side))
					target = Vector3(-ik.x if nm.begins_with("arm") else (-ik.y if nm.begins_with("forearm") else 0.0), 0.0, 0.0)
					t *= GETUP_ARM_TONE
				elif not _clutch.is_empty() and _clutch.side == side and is_instance_valid(_clutch.part):
					# This hand is held to a wound: shoulder and elbow bend to bring
					# it there; the wrist is left to turn the palm onto it.
					if nm.begins_with("hand"):
						t = 0.0
					else:
						target = _clutch_arm_target(nm, side)
						t *= CLUTCH_ARM_TONE
				elif _guard > 0.05 and not _clutch.is_empty():
					t *= lerpf(1.0, 0.3, _guard)   # this one covers it
				else:
					target = _arm_target(nm, side, bob)
					if not nm.begins_with("hand"):
						t *= _arm_tone(side)
					if _arm_settle > 0.0 and not nm.begins_with("hand"):
						# Just up: the arms hang a moment, then come back up in front.
						var ik := _arm_ik(side, _hang_goal(side))
						var hang := Vector3(-ik.x if nm.begins_with("arm") else -ik.y, 0.0, 0.0)
						target = target.lerp(hang, smoothstep(0.0, 1.0, _arm_settle))
				if nm.begins_with("forearm") and not severed.has(nm):
					target.z += float(_twist[side])
				t *= 1.0 - (1.0 - HIT_SLACK) * _slack_share("arm_" + side)
			"leg", "foot":
				if broken_legs.has(side):
					t *= CRAWL_LEG_TONE if _crawling else 0.1
				elif _crawling:
					t *= 0.35   # the good leg drags along, pushing a little with the hauls
					if nm.begins_with("shin"):
						target = Vector3(KNEE_SIGN * 0.5 * (0.5 + 0.5 * sin(_time * 4.0)), 0.0, 0.0)
				elif _getup_t >= 0.0:
					var pose := _getup_pose()
					if nm.begins_with("thigh"):
						target = Vector3(-HIP_FLEX_SIGN * float(pose.hip), 0.0, 0.0)
					elif nm.begins_with("shin"):
						target = Vector3(KNEE_SIGN * float(pose.knee), 0.0, 0.0)
				elif _foot_goal.has(side) and not nm.begins_with("foot"):
					var ik := _leg_ik(side)
					var lb := float(_leg_buckle[side])
					ik += Vector2(0.0, lb * BUCKLE_KNEE)   # the knee folds forward
					target = Vector3(HIP_FLEX_SIGN * ik.x if nm.begins_with("thigh") else KNEE_SIGN * ik.y, 0.0, 0.0)
					t *= 1.0 - 0.5 * lb   # and the leg gives
					t *= LEG_IK_TONE
				elif _sag > 0.0 and nm.begins_with("shin"):
					target = Vector3(-_sag * 0.9, 0.0, 0.0)   # knees bend as it sags
				t *= 1.0 - (1.0 - HIT_SLACK) * _slack_share("leg_" + side)
			_:
				if nm != "torso":
					t *= 1.0 - (1.0 - HIT_SLACK) * trunk_slack
				if _crawling and nm == "torso" and _squirm_arch != 0.0:
					target = Vector3(-SQUIRM_ARCH * _squirm_arch, 0.0, 0.0)
					t *= SQUIRM_SPINE_TONE
				if _crawling and (nm == "neck" or nm == "head"):
					target = Vector3(-CRAWL_HEAD_UP * (0.6 if nm == "neck" else 0.4) * (1.0 + maxf(_squirm_arch, 0.0)), 0.0, 0.0)
				elif (nm == "neck" or nm == "head") and not _crawling and _getup_t < 0.0:
					# How this zombie carries its head (ZombieGaitStyle).
					var share := 0.6 if nm == "neck" else 0.4
					var loll := sin(_time * 0.7 + _seed) * gait.head_loll * (1.0 - _run)   # a heavy head rolls slowly
					var crane := _strike_crane()
					target = Vector3(lerpf(gait.head_drop, gait.run_head_drop, _run) * _droop() * share + (crane.x if nm == "neck" else crane.y), 0.0,
							(gait.head_tilt * 0.5 * (1.0 - _run) + loll) * share * 2.0)
		if _daze > 0.0 and (nm == "neck" or nm == "head"):
			# Rung bell: the neck goes weak and the head lolls side to side.
			var d := _daze_share()
			t *= 1.0 - DAZE_NECK_SLACK * d
			target.z += sin(_time * 1.9) * DAZE_LOLL * d
		_spring(joints[nm], MUSCLES[nm], t, target)


## The body's mass-weighted velocity.
func _com_velocity() -> Vector3:
	var v := Vector3.ZERO
	if severed.is_empty():
		for i in _mass_parts.size():
			v += _mass_parts[i].linear_velocity * _masses[i]
		return v / _mass_total
	var m := 0.0
	for b in bodies.values():
		if is_instance_valid(b):
			v += (b as RigidBody3D).linear_velocity * (b as RigidBody3D).mass
			m += (b as RigidBody3D).mass
	return v / m if m > 0.0 else Vector3.ZERO


## Distance to the player (INF if there isn't one), for the arms to grab at.
func _player_distance() -> float:
	var p: Node3D = _player_ref.get_ref() if _player_ref else null
	if p == null:
		p = get_tree().get_first_node_in_group("player") as Node3D
		if p == null:
			return INF
		_player_ref = weakref(p)
	return (bodies["torso"] as Node3D).global_position.distance_to(p.global_position)


## Arm targets: a bob in time with the steps (left and right opposite), a slow
## drift of its own, and raised for an attack.
func _arm_target(nm: String, side: String, bob: float) -> Vector3:
	if nm.begins_with("hand"):
		return Vector3.ZERO
	var pose := _arm_pose(side, bob)
	return Vector3(pose.x, 0.0, pose.y) if nm.begins_with("arm") else Vector3(pose.z, 0.0, 0.0)


## Both of an arm's joints at once: (shoulder x, shoulder z, elbow x).
func _arm_pose(side: String, bob: float) -> Vector3:
	var s := 1.0 if side == "l" else -1.0
	var step := sin(TAU * (_phase + (0.5 if side == "l" else 0.0)))   # each arm swings with the opposite leg
	var drift := _seed + (0.0 if side == "l" else 7.3)
	# Held where this zombie's style holds them (ZombieGaitStyle), out of the way of an attack.
	# The style's pose plus what the arm is doing now (ZombieArmMotion), never
	# above shoulder height (a reach, not hands up) or further out than a sprawl.
	var held := float(gait.arm_lift[side]) + (float(arm_motion.lift[side]) if arm_motion else 0.0)
	var walk_x := step * bob * gait.arm_bob + sin(_time * 1.3 + drift) * ARM_SWAY * gait.arm_sway \
			- clampf(held, ARM_HANG, ARM_REACH_MAX) + ARM_HANG_COMP * _stoop
	var run_x := step * RUN_ARM_PUMP * gait.pump - RUN_ARM_FORWARD - gait.run_arm_lift
	var walk_z := s * (sin(_time * 0.9 + drift * 1.7) * ARM_SWAY * gait.arm_sway + float(gait.arm_out[side]))
	if arm_motion:
		run_x -= float(arm_motion.lift[side]) * 0.35
		walk_z = s * clampf(s * walk_z + float(arm_motion.out[side]), -0.1, ARM_OUT_MAX)
	var run_z := s * gait.run_arm_out
	var x := maxf(lerpf(walk_x, run_x, _run), -ARM_RAISE_MAX)
	var z := lerpf(walk_z, run_z, _run)
	if _off_balance > 0.0:
		# Off balance: the arms fly out to the sides and wave to catch it.
		var flail := sin(_time * 7.0 + drift) * BALANCE_ARM_FLAIL
		x = lerpf(x, -BALANCE_ARM_UP + flail, _off_balance)
		z = lerpf(z, s * (BALANCE_ARM_OUT + flail * 0.5), _off_balance)
	var walk_f := minf(-FOREARM_FLEX * (0.5 + 0.5 * sin(_time * 1.7 + drift)) + float(gait.elbow[side])
			+ (float(arm_motion.elbow[side]) if arm_motion else 0.0), 0.0)
	walk_f = maxf(walk_f, ELBOW_MAX)   # a bent elbow on a raised arm would point the hand at the sky
	var pose := Vector3(x, z, lerpf(walk_f, -RUN_ELBOW * gait.run_elbow, _run))
	return _strike_pose(side, pose) if reach > 0.0 else pose


# --- The blow -------------------------------------------------------------------

## Zombie sets reach every frame while it winds up or waits its turn; the frame it doesn't, the
## arms come down (or, stopped halfway, just sink).
func _tick_strike(delta: float) -> void:
	if reach != _reach_left:
		_strike = -1.0
		reach = maxf(0.0, reach - delta * 0.5)
	elif _strike >= 0.0 or reach > 0.9:
		_strike = maxf(_strike, 0.0) + delta
		if _strike >= STRIKE_TIME:
			_strike = -1.0
			reach = 0.0
	else:
		reach = maxf(0.0, reach - delta * 2.5)
	_reach_left = reach


## The side whose arm goes higher and comes down first.
func _strike_lead() -> String:
	return "l" if fposmod(_seed, 1.0) < 0.5 else "r"


## How far wound up, 0..1, and how far through the swing, 0..1; the second falls back to 0 as the
## arms go back to walking.
func _strike_at(late := 0.0) -> Vector2:
	if _strike < 0.0:
		return Vector2(smoothstep(0.0, 0.65, reach), 0.0)
	var down := smoothstep(0.0, STRIKE_SWING, _strike - late)
	return Vector2(1.0 - down, down * (1.0 - smoothstep(STRIKE_SWING + 0.10, STRIKE_TIME, _strike)))


## An arm's pose (as _arm_pose) in the blow: up and back, elbow bent, then down across the front.
func _strike_pose(side: String, walk: Vector3) -> Vector3:
	var s := 1.0 if side == "l" else -1.0
	var second := 0 if side == _strike_lead() else 1
	var rest: Vector2 = _arm_rest.get(side, Vector2.ZERO)
	var at := _strike_at(0.05 * second)
	var shake := sin(_time * 5.2 + second * 2.0) * 0.07 + sin(_time * 13.0 + _seed) * 0.03
	# (turned the other way about the chest than a hanging arm: raised, that is outwards)
	var up := Vector3(rest.x - float(STRIKE_UP[second]) + shake, -s * (float(STRIKE_OUT[second]) + shake * 0.5),
			rest.y - float(STRIKE_BENT[second]) - shake)
	var down := Vector3(rest.x - float(STRIKE_DOWN[second]), -s * STRIKE_ACROSS, rest.y - 0.25)
	return walk * maxf(1.0 - at.x - at.y, 0.0) + up * at.x + down * at.y


## How hard an arm is held: a dropped or swinging one goes loose, one that strikes is stiff.
func _arm_tone(side: String) -> float:
	var walk := lerpf(float(arm_motion.tone[side]), 1.0, _run) if arm_motion else 1.0
	if reach <= 0.0:
		return walk
	var at := _strike_at()
	return walk * maxf(1.0 - at.x - at.y, 0.0) + 1.5 * at.x + STRIKE_TONE * at.y


## (stoop, twist, roll) the trunk adds: rearing back, swaying as it waits, then thrown forward.
func _strike_trunk() -> Vector3:
	var at := _strike_at()
	var side := 1.0 if _strike_lead() == "l" else -1.0
	return Vector3(STRIKE_LUNGE * at.y - STRIKE_REAR * at.x, side * STRIKE_TWIST * (at.x - at.y * 1.1),
			(sin(_time * 3.1 + _seed) * 0.09 - side * 0.05) * at.x)


## How much of the way it lets its head hang is left in the blow.
func _droop() -> float:
	if reach <= 0.0:
		return 1.0
	var at := _strike_at()
	return maxf(1.0 - at.x - at.y, 0.0)


## (neck, head) in the blow: the face held up at the player.
func _strike_crane() -> Vector2:
	if reach <= 0.0:
		return Vector2.ZERO
	var at := _strike_at()
	return Vector2(0.12, -0.42 + sin(_time * 4.3 + _seed) * 0.05) * at.x + Vector2(0.05, -0.40) * at.y


## Two-bone IK in the leg's forward/up plane: (hip flexion, knee bend) in
## radians that put this side's ankle over its foot goal. Hip flexion is
## forward-positive, knee bend positive.
func _leg_ik(side: String) -> Vector2:
	var pelvis: Node3D = bodies["pelvis"]
	var face := Basis(Vector3.UP, heading)
	var fwd := -face.z
	# Solve for where the hips are meant to be, not where they are, so the legs
	# lead a drop (a buckle, the bob) instead of holding the body up against it.
	var hip: Vector3 = pelvis.global_position + face * (_hip_local.get(side, Vector3.ZERO) as Vector3)
	hip.y = _root.y + (_hip_local.get(side, Vector3.ZERO) as Vector3).y
	var roll := (float(_leg_buckle.l) - float(_leg_buckle.r)) * BUCKLE_ROLL
	hip.y += (-roll if side == "l" else roll) * HIP_SPREAD
	var goal: Vector3 = _foot_goal[side]
	var ankle := goal + Vector3.UP * float(_leg_len[2])
	var d := hip - ankle
	var forward := -d.dot(fwd)            # how far ahead of the hip the ankle should be
	var down := d.y
	var l1: float = _leg_len[0]
	var l2: float = _leg_len[1]
	var reach := clampf(Vector2(forward, down).length(), absf(l1 - l2) + 0.01, l1 + l2 - 0.001)
	var knee := PI - acos(clampf((l1 * l1 + l2 * l2 - reach * reach) / (2.0 * l1 * l2), -1.0, 1.0))
	var hip_flex := atan2(forward, down) + acos(clampf((l1 * l1 + reach * reach - l2 * l2) / (2.0 * l1 * reach), -1.0, 1.0))
	# The pelvis leans with the stoop; joint targets are relative to it.
	var pelvis_pitch := asin(clampf(-pelvis.global_basis.z.y, -1.0, 1.0))
	return Vector2(hip_flex + pelvis_pitch, knee)


## Arm targets while crawling, by the hand's place in the crawl cycle: it
## swings out ahead (elbow straightening), plants, then hauls back under the
## shoulder (elbow bending) while the other one reaches.
func _crawl_arm_target(nm: String, side: String) -> Vector3:
	var g = _ground_under((bodies["torso"] as Node3D).global_position)
	var ground_y: float = (g as Vector3).y if g != null else 0.0
	var dir := travel_dir if travel_dir != Vector3.ZERO else -Basis(Vector3.UP, heading).z
	var shoulder := _shoulder_pos(side)
	var goal: Vector3
	if _struggle_t > 0.0:
		goal = Vector3(shoulder.x, ground_y + 0.04, shoulder.z) + dir * 0.12   # pushing up
	elif _hand_reaching[side]:
		goal = _reach_goal(side, ground_y, dir)
	else:
		goal = _hand_plant[side]
		if goal == Vector3.ZERO:
			goal = Vector3(shoulder.x, ground_y + 0.04, shoulder.z)
	var ik := _arm_ik(side, goal)
	if nm.begins_with("arm"):
		return Vector3(-ik.x, 0.0, 0.0)
	if nm.begins_with("forearm"):
		return Vector3(-ik.y, 0.0, 0.0)
	return Vector3.ZERO


## Where a reaching hand heads next: while it's still back by the hip it comes
## up beside the shoulder first (elbow folded, clear of the floor), then out
## ahead and down onto the floor.
func _reach_goal(side: String, ground_y: float, dir: Vector3) -> Vector3:
	var shoulder := _shoulder_pos(side)
	var hand: Vector3 = (bodies["hand_" + side] as Node3D).global_position
	var out := (hand - shoulder).dot(dir)
	var floor_under := Vector3(shoulder.x, ground_y + 0.04, shoulder.z)
	var t := float(_hand_reach_t[side])
	if t < 0.2:
		return floor_under + dir * maxf(out, 0.0) + Vector3.UP * 0.14   # pick it up off the floor
	var p := clampf(out / CRAWL_REACH, 0.0, 1.0)
	return floor_under + dir * CRAWL_REACH + Vector3.UP * (0.14 * (1.0 - p) if p < 0.8 else 0.0)   # out ahead, then down


func _shoulder_pos(side: String) -> Vector3:
	var torso: Node3D = bodies["torso"]
	return torso.global_position + torso.global_basis * (_shoulder_local.get(side, Vector3.ZERO) as Vector3)


## Two-bone IK for an arm in the torso's front/up plane: the (shoulder flexion,
## elbow bend) that put the hand on `goal`, as change from the rest pose (arms
## out in front). Absolute flexion: 0 = hanging, PI/2 = straight out, PI = overhead.
func _arm_ik(side: String, goal: Vector3) -> Vector2:
	var torso: Node3D = bodies["torso"]
	var v := torso.global_basis.inverse() * (goal - _shoulder_pos(side))
	var l1: float = _arm_len[0]
	var l2: float = _arm_len[1]
	var plane := Vector2(-v.z, -v.y)   # (toward the front, toward the feet)
	var d := clampf(plane.length(), absf(l1 - l2) + 0.01, l1 + l2 - 0.001)
	var line := atan2(plane.x, plane.y)
	if line < -PI * 0.5:
		line += TAU   # past the head: keep counting up, don't wrap to behind the back
	var a := acos(clampf((l1 * l1 + d * d - l2 * l2) / (2.0 * l1 * d), -1.0, 1.0))
	var elbow := PI - acos(clampf((l1 * l1 + l2 * l2 - d * d) / (2.0 * l1 * l2), -1.0, 1.0))
	var rest: Vector2 = _arm_rest.get(side, Vector2.ZERO)
	return Vector2(clampf(line - a, -0.5, 2.9) - rest.x, elbow - rest.y)   # relative to the rest pose


## Down with a leg that won't hold: it plants its hands, heaves its chest up,
## sags back, heaves again, then gives in and drags itself.
func _tick_struggle(tone: float, ground_y: float, dir: Vector3) -> void:
	var torso: RigidBody3D = bodies["torso"]
	var heave := maxf(0.0, sin((STRUGGLE_TIME - _struggle_t) / STRUGGLE_TIME * TAU * 1.5))
	for side: String in ["l", "r"]:
		if severed.has("hand_" + side) or broken_arms.has(side):
			continue
		var shoulder := _shoulder_pos(side)
		_drive_hand(bodies["hand_" + side], Vector3(shoulder.x, ground_y + 0.04, shoulder.z) + dir * 0.12, tone)
	torso.apply_central_force(Vector3.UP * _mass_total * _g() * 0.55 * heave * tone)


## How slack a chain still is from its last hit, 1 = just hit, 0 = recovered.
func _slack_share(chain: String) -> float:
	return clampf(float(_slack.get(chain, 0.0)) / HIT_SLACK_TIME, 0.0, 1.0)


## Sets a joint's angular springs, skipping it if nothing changed much. The
## target eases toward where it's asked to go (TARGET_EASE per physics frame),
## so a new pose (a hand planting, a get-up stage) blends in rather than snaps.
func _spring(j: Generic6DOFJoint3D, _muscle: Array, tone: float, target: Vector3) -> void:
	(_drives[j] as Drive).drive(tone, target, _ease_share)


# --- Locomotion ----------------------------------------------------------------

## Subject._drive_root, but the pelvis is damped toward the travel velocity rather
## than toward standing still: the plugin's version brakes harder the faster it
## goes, which stalls runners (3.7 m/s) completely.
func _drive_root(delta: float, s: float) -> void:
	var pelvis: RigidBody3D = bodies["pelvis"]
	var ground = _ground_under(pelvis.global_position)
	if ground == null:
		return
	var ppos := pelvis.global_position
	_root += desired_vel * _tick   # (what it coasted is already in)
	# Shoved harder than a wobble: it stumbles. The hips are carried along
	# instead of hauled back to the spot (the drive goes slack sideways for a
	# moment) and the feet have to step to catch the body.
	var drift := pelvis.linear_velocity - desired_vel
	drift.y = 0.0
	# Only a hit starts one (_seed_reactions opens the window), not bumping into
	# a wall or another zombie, nor its own catch steps.
	_jolt_window = maxf(0.0, _jolt_window - delta)
	if _getup_t < 0.0 and _jolt_window > 0.0 and drift.length() > STUMBLE_DEADZONE:
		_stumble = maxf(_stumble, clampf((drift.length() - STUMBLE_DEADZONE) / STUMBLE_FULL, 0.0, 1.0))
	_stumble = move_toward(_stumble, 0.0, delta / STUMBLE_TIME)
	if _stumble > 0.0:
		_root.x = lerpf(_root.x, ppos.x, _stumble * 0.5)
		_root.z = lerpf(_root.z, ppos.z, _stumble * 0.5)
	var lead := Vector2(_root.x - ppos.x, _root.z - ppos.z)
	if lead.length() > ROOT_LEAD:
		var c := lead.normalized() * ROOT_LEAD
		_root.x = ppos.x + c.x
		_root.z = ppos.z + c.y
	var walking := clampf(Vector2(desired_vel.x, desired_vel.z).length() / 0.6, 0.0, 1.0)
	if _sag > 0.0 and _getup_t < 0.0:
		var face_fwd := -Basis(Vector3.UP, heading).z
		var want := ppos + face_fwd * BUCKLE_FORWARD * _sag   # hips pitch forward over the knees
		_root.x = lerpf(_root.x, want.x, 0.25)
		_root.z = lerpf(_root.z, want.z, 0.25)
	var share := 1.0 - BUCKLE_DROP * (0.6 * _sag + 0.4 * minf(_leg_buckle.l, _leg_buckle.r)) - walking * (WALK_CROUCH + lerpf(HIP_BOB, RUN_HIP_BOB, _run) * (0.5 + 0.5 * cos(_phase * TAU * 2.0)))
	if _getup_t >= 0.0:
		share = float(_getup_pose().height)
	_root.y = (ground as Vector3).y + stand_height * share
	var f := (_root - ppos) * ROOT_KP - (pelvis.linear_velocity - desired_vel) * ROOT_KD
	if _stumble > 0.0:
		var slack := 1.0 - STUMBLE_SLACK * _stumble
		f.x *= slack
		f.z *= slack
	f += Vector3.UP * _mass_total * _g()
	if _getup_t >= 0.0:
		f.y *= _getup_support   # only what the planted hands, knees or feet can push
	else:
		f.y *= 1.0 - BUCKLE_GIVE * _sag   # the leg gives: gravity takes the hips down until it catches
	f = f.limit_length(_mass_total * _g() * 3.0)
	pelvis.apply_central_force(f * s)


## Subject._drive_gait with fixes for zombie speeds. The plugin re-plants a foot
## only when its swing passes 95%, and at a quick step rate a swing can skip that
## frame: the foot then stays pinned behind and drags the body to a halt. Here a
## foot plants on the frame its swing ends, a planted foot that falls out of
## reach slides along instead of anchoring the body, the step rate is capped,
## and standing feet don't roll heel to toe.
func _drive_gait(delta: float, cons: float, be: float) -> void:
	_foot_goal.clear()
	var pelvis: RigidBody3D = bodies["pelvis"]
	var speed := Vector2(desired_vel.x, desired_vel.z).length()
	var ground_y := 0.0
	var g = _ground_under(pelvis.global_position)
	if g != null:
		ground_y = (g as Vector3).y

	# A full stride (both steps) takes about a second at a shamble, quicker when
	# running. Each foot lands ahead of the hip by a quarter of the distance the
	# body covers in a stride, then stays put while the body passes over it.
	_run = move_toward(_run, smoothstep(RUN_FROM, RUN_FULL, speed), delta * 2.0)
	var period := clampf(STRIDE_TIME_BASE - STRIDE_TIME_PER_MPS * speed, MIN_STEP_PERIOD * 2.0, STRIDE_TIME_BASE)
	var run_period := clampf(RUN_STRIDE_TIME * RUN_CADENCE_SPEED / maxf(speed, 0.1), RUN_MIN_STRIDE_TIME, RUN_STRIDE_TIME)
	period = lerpf(period * gait.cadence, run_period, _run)
	if be > CATCH_LINE:
		period *= CATCH_QUICK   # quick, short stumbling steps
	_step_rate = 1.0 / period
	_phase = fposmod(_phase + _tick * _step_rate, 1.0)
	var dir := desired_vel.normalized() if speed > 0.05 else -pelvis.global_basis.z
	# Each foot lands ahead of the hip by half the ground the body covers while
	# it's planted, and leaves as far behind.
	var duty := lerpf(0.5, RUN_DUTY, _run)
	var swing_share := 1.0 - duty
	var step_len := clampf(speed * period * duty * 0.5, 0.0, lerpf(MAX_STEP, RUN_MAX_STEP, _run))
	var max_reach := lerpf(MAX_REACH, RUN_MAX_REACH, _run)
	var catch_off := Vector3.ZERO
	if be > CATCH_LINE:
		# Step to where the body is falling to: its lean, plus its drift beyond the
		# walk carried on for sqrt(h / g) (the capture point of an inverted pendulum).
		var drift := _com_velocity() - desired_vel
		drift.y = 0.0
		var fall := _com_offset() + drift * sqrt(maxf(stand_height, 0.3) / _g())
		if fall.length() > 0.001:
			catch_off = (fall * CAPTURE_GAIN).limit_length(CAPTURE_MAX)
			if catch_off.length() < CATCH_DIST:
				catch_off = fall.normalized() * CATCH_DIST

	for side: String in ["l", "r"]:
		var leg := "leg_" + side
		if not _leg_ok(side):
			_was_swinging[side] = false
			continue
		var local_ph: float = _phase if side == "l" else fposmod(_phase + 0.5, 1.0)
		var hx := -HIP_SPREAD if side == "l" else HIP_SPREAD
		var hip := pelvis.global_position + pelvis.global_basis.x * hx
		var power := _leg_power(side)
		var landing := hip + (dir * step_len + catch_off) * power
		if catch_off != Vector3.ZERO:
			var off := (landing - hip)
			off.y = 0.0
			landing = hip + off.limit_length(maxf(CAPTURE_MAX, step_len))
		landing.y = ground_y
		var swinging := local_ph < swing_share and (speed > 0.05 or be > CATCH_LINE)
		if swinging and _trip_cd <= 0.0 and (Engine.get_physics_frames() + get_instance_id()) % 2 == 0:
			var snag = _snagged_on(side)
			if snag != null:
				_trip_cd = TRIP_COOLDOWN   # one roll per catch, not one every frame
				if randf() < TRIP_CHANCE:
					_trip(side, snag, speed, dir)
					_was_swinging[side] = false
					continue
		if swinging:
			var t := local_ph / swing_share
			var base: Vector3 = _plant[leg]
			var tgt := base.lerp(landing, t)
			# Running, the heel kicks up early behind and the knee drives through.
			var arc := lerpf(sin(t * PI), sin(pow(t, 0.7) * PI), _run)
			tgt.y = ground_y + arc * lerpf(SWING_LIFT * float(gait.foot_lift[side]), RUN_SWING_LIFT, _run) * clampf(speed / 0.6, 0.3, 1.0)
			_foot_goal[side] = tgt
			_drive_swing_foot(side, tgt, cons * power * lerpf(0.6, 1.0, _run), delta)
		else:
			if _was_swinging[side]:
				_plant[leg] = landing   # the swing just ended: put the foot down here
			var off: Vector3 = (_plant[leg] as Vector3) - hip
			off.y = 0.0
			if off.length() > max_reach:
				var held := hip + off.normalized() * max_reach
				_plant[leg] = Vector3(held.x, ground_y, held.z)
			var tgt: Vector3 = _plant[leg]   # planted: it doesn't slide
			tgt.y = ground_y
			_foot_goal[side] = tgt
			_drive_foot(leg, tgt, cons)
			_foot_hold[side] = [tgt, Vector3.ZERO, FOOT_KP, FOOT_KD, cons]
		_was_swinging[side] = swinging
		if not swinging:
			_swing_prev.erase(side)


## Like Subject._drive_foot, but damped against the goal's own motion rather
## than the ground: a fast swing would otherwise be held back by the damping
## and trail behind the hips.
func _drive_swing_foot(side: String, target: Vector3, scale: float, delta: float) -> void:
	var foot := _foot_l if side == "l" else _foot_r
	var goal_vel := Vector3.ZERO
	if _swing_prev.has(side) and delta > 0.0:
		goal_vel = (target - (_swing_prev[side] as Vector3)) / delta
	_swing_prev[side] = target
	var f := (target - foot.global_position) * FOOT_KP - (foot.linear_velocity - goal_vel) * FOOT_KD
	foot.apply_central_force(f.limit_length(FOOT_FORCE_MAX) * scale)
	_foot_hold[side] = [target, goal_vel, FOOT_KP, FOOT_KD, scale]


## How dazed it is, 0..1: full for most of it, easing off over the last second.
func _daze_share() -> float:
	return clampf(_daze, 0.0, 1.0)


## A cut-off arm jerks now and then while it clenches, less and less.
func _tick_loose_arms(delta: float) -> void:
	for side: String in _loose_arm.keys():
		var left := float(_loose_arm[side]) - delta
		var hand: RigidBody3D = bodies["hand_" + side]
		if left <= 0.0 or not is_instance_valid(hand):
			_loose_arm.erase(side)
			continue
		_loose_arm[side] = left
		if randf() < delta * 2.5:
			var nm: String = ["arm_", "forearm_", "hand_"][randi() % 3] + side
			var b: RigidBody3D = bodies[nm]
			if is_instance_valid(b):
				b.apply_central_impulse(Vector3(randf_range(-1, 1), randf_range(0.2, 1.0), randf_range(-1, 1)).normalized()
						* b.mass * LOOSE_ARM_KICK * (left / LOOSE_ARM_TIME))


## A body on the floor (a downed or dead zombie's part, or a severed limb)
## touching this swinging foot, or null.
func _snagged_on(side: String):
	var foot: RigidBody3D = bodies["foot_" + side]
	if _own_rids.is_empty():
		for nm in bodies:
			if is_instance_valid(bodies[nm]):
				_own_rids.append((bodies[nm] as RigidBody3D).get_rid())
	if _trip_query == null:
		var ball := SphereShape3D.new()
		ball.radius = TRIP_PROBE
		_trip_query = PhysicsShapeQueryParameters3D.new()
		_trip_query.shape = ball
		_trip_query.collision_mask = Combat.LAYER_RAGDOLL
		_trip_query.exclude = _own_rids
	_trip_query.transform = Transform3D(Basis.IDENTITY, foot.global_position)
	for hit in get_world_3d().direct_space_state.intersect_shape(_trip_query, 4):
		var other := hit.collider as RigidBody3D
		if other == null:
			continue
		var z = other.get_meta("zombie", null)
		if z == null or not is_instance_valid(z):
			return other   # a severed limb or a body part with no owner left
		var ob = z.get("body")
		if ob != null and not ob.is_standing():
			return other   # someone lying on the floor
	return null


## Caught a foot on a body: that foot stops where it is and the leg buckles, the
## trunk carries on and it has to catch itself with the other leg. Moving fast,
## or on legs already hurt, it goes down over the body instead.
func _trip(side: String, snag: RigidBody3D, speed: float, dir: Vector3) -> void:
	_trip_cd = TRIP_COOLDOWN
	var foot: Node3D = bodies["foot_" + side]
	_plant["leg_" + side] = Vector3(foot.global_position.x, foot.global_position.y, foot.global_position.z)
	_phase = 0.5 if side == "l" else 0.0   # that foot is planted now; the other one swings
	_leg_buckle[side] = minf(1.0, float(_leg_buckle[side]) + 0.6)
	_buckle_hold = BUCKLE_HOLD
	var torso: RigidBody3D = bodies["torso"]
	var flat := Vector3(dir.x, 0.0, dir.z).normalized()
	torso.apply_central_impulse(flat * torso.mass * TRIP_LURCH)
	_root += flat * 0.25
	var light := snag.get_meta("zombie", null) == null   # a loose arm: less to fall over
	var chance := maxf(0.0, speed - TRIP_FALL_FROM) * TRIP_FALL_PER_MPS \
			+ (float(_leg_trauma.l) + float(_leg_trauma.r)) * 0.3
	if light:
		chance *= 0.4
	if randf() < chance:
		_drop_to_knees()   # goes over it: down onto hands and knees, then gets up


## Both legs broken: face down, hands take turns reaching ahead, planting and
## hauling the body up to them. With no working arm it can only wriggle.
func _tick_crawl(delta: float, tone: float) -> void:
	var torso: RigidBody3D = bodies["torso"]
	var pelvis_b: RigidBody3D = bodies["pelvis"]
	var g = _ground_under(torso.global_position)
	var ground_y: float = (g as Vector3).y if g != null else torso.global_position.y - 0.2
	var dir := travel_dir if travel_dir != Vector3.ZERO else -Basis(Vector3.UP, heading).z
	_squirm_arch = 0.0   # set again by _squirm() if it's squirming this frame
	if _struggle_t > 0.0:
		_tick_struggle(tone, ground_y, dir)
		return
	var moving := travel_dir != Vector3.ZERO

	# Each hand: planted (gripping, the body hauled up past it) or reaching out
	# ahead. A hand only lets go to reach once the other has a grip and the body
	# has been pulled up to it; it plants when it gets there or touches down.
	var usable := []
	for side: String in ["l", "r"]:
		if not severed.has("hand_" + side) and not broken_arms.has(side):
			usable.append(side)
	var arms := usable.size()
	var pulling := 0
	var outs := {}
	for side: String in usable:
		outs[side] = ((bodies["hand_" + side] as Node3D).global_position - _shoulder_pos(side)).dot(dir)
	for side: String in usable:
		var hand: RigidBody3D = bodies["hand_" + side]
		var other: String = "r" if side == "l" else "l"
		var shoulder := _shoulder_pos(side)
		var ahead := Vector3(shoulder.x, ground_y + 0.04, shoulder.z) + dir * CRAWL_REACH
		var out := (hand.global_position - shoulder).dot(dir)   # how far ahead of the shoulder
		var down := hand.global_position.y - ground_y < 0.1
		if (_hand_plant[side] as Vector3) == Vector3.ZERO or (not _hand_reaching[side] \
				and (_hand_plant[side] as Vector3).y - ground_y > 0.12):
			# Not holding the floor: put it down where it is. One hand at a time
			# reaches, so if the other isn't already, this one reaches out first.
			_hand_plant[side] = Vector3(hand.global_position.x, ground_y + 0.03, hand.global_position.z)
			if moving and not _hand_reaching[other] and side == usable[0]:
				_hand_reaching[side] = true
				_hand_reach_t[side] = 0.0
		if _hand_reaching[side]:
			_hand_reach_t[side] = float(_hand_reach_t[side]) + delta
			var p := clampf(out / CRAWL_REACH, 0.0, 1.0)
			_drive_hand(hand, _reach_goal(side, ground_y, dir), tone)
			_orient_hand(side, Vector3.DOWN, dir, tone * 0.6)
			if (float(_hand_reach_t[side]) > 0.35 and p > 0.75 and hand.global_position.y - ground_y < 0.12) \
					or float(_hand_reach_t[side]) > 1.1:   # lifted, out ahead and back down: grip
				_hand_reaching[side] = false   # touched down: grip here
				_hand_plant[side] = Vector3(hand.global_position.x, ground_y + 0.03, hand.global_position.z)
		else:
			var plant: Vector3 = _hand_plant[side]
			if Vector2(hand.global_position.x - plant.x, hand.global_position.z - plant.z).length() > 0.15:
				_hand_plant[side] = Vector3(hand.global_position.x, ground_y + 0.03, hand.global_position.z)   # slipped: grip again here
			_drive_hand(hand, _hand_plant[side], tone)
			_orient_hand(side, Vector3.DOWN, dir, tone * 0.6)
			# Its turn to reach once the body has been hauled up to it, the other
			# hand is holding, and it's the one further back.
			var others_turn: bool = other in usable and (_hand_reaching[other] or float(outs[other]) < out)
			if moving and out < CRAWL_REACH * 0.2 and not others_turn:
				_hand_reaching[side] = true   # pulled up to it: let go and reach again
				_hand_reach_t[side] = 0.0
			elif moving and down and out > -0.1:
				pulling += 1
	if not moving:
		return
	if arms == 0:
		_squirm(delta, tone, dir)
		return
	# Haul the trunk toward the planted hand(s); surging while a hand pulls.
	var v := torso.linear_velocity
	v.y = 0.0
	# Only a gripping hand can haul it, and only while the shoulder hasn't yet
	# passed it; with no grip it just slides to a stop on the floor.
	var want := crawl_speed * 1.6 * minf(pulling, 1) if arms > 0 else crawl_speed * 0.35   # no arms: a wriggle
	var push := clampf((want - v.dot(dir)) * _mass_total * 25.0, 0.0, CRAWL_PULL_MAX) * tone
	var lift := CRAWL_LIFT * (1.0 if pulling > 0 else 0.4)   # its arms hold its chest up
	torso.apply_central_force(dir * push * 0.7 + Vector3.UP * _mass_total * _g() * lift * tone)
	pelvis_b.apply_central_force(dir * push * 0.3)


## No arms to pull with: the inchworm squirm (see SQUIRM_*).
func _squirm(delta: float, tone: float, dir: Vector3) -> void:
	var torso: RigidBody3D = bodies["torso"]
	var pelvis_b: RigidBody3D = bodies["pelvis"]
	_squirm_t += delta
	var ph := fposmod(_squirm_t / SQUIRM_PERIOD, 1.0)
	var w := absf(sin(ph * TAU))   # 0 at the turnovers, 1 mid-push
	var hips_turn := ph < 0.5
	_squirm_arch = (-w if hips_turn else w)
	var heaving: Array = SQUIRM_HIPS if hips_turn else SQUIRM_CHEST
	# The heaving half comes up off the floor; the whole body is shoved along,
	# each part by its own mass, so only the half still down drags.
	# A steady shove through each heave; it just stops pushing once it's going
	# faster than SQUIRM_SPEED (the heaves make its speed jumpy, so no finer
	# speed control than that).
	var speed := (pelvis_b.linear_velocity + torso.linear_velocity).dot(dir) * 0.5
	var a := SQUIRM_ACCEL_MAX * w if speed < SQUIRM_SPEED else 0.0
	for nm: String in bodies:
		if severed.has(nm):
			continue
		var b: RigidBody3D = bodies[nm]
		var f := dir * a
		if nm in heaving:
			f += Vector3.UP * _g() * SQUIRM_LIFT * w
		b.apply_central_force(f * b.mass * tone)
	# Writhe side to side, and swing the body round onto its line.
	var body_axis := torso.global_position - pelvis_b.global_position
	body_axis.y = 0.0
	var off := 0.0
	if body_axis.length() > 0.05:
		off = clampf(body_axis.normalized().cross(dir).y, -1.0, 1.0)
	var yaw := Vector3.UP * (sin(ph * TAU) * SQUIRM_TWIST + asin(off) * SQUIRM_TURN) * tone
	torso.apply_torque(yaw)
	pelvis_b.apply_torque(-yaw * 0.5)


func _drive_hand(hand: RigidBody3D, target: Vector3, tone: float) -> void:
	var f := (target - hand.global_position) * HAND_KP - hand.linear_velocity * HAND_KD
	hand.apply_central_force(f.limit_length(HAND_FORCE_MAX) * tone)


## Pose while getting up, by time: hands and knees, then kneeling up, then
## standing. Heights are shares of stand_height. "hip" is hip extension and
## "knee" knee bend, in radians; _drive_muscles turns them into joint targets
## (turned into leg targets with HIP_FLEX_SIGN and KNEE_SIGN).
const _GETUP_KEYS := [
	{"height": 0.22, "torso_pitch": 1.45, "pelvis_pitch": 1.3, "hip": -0.2, "knee": 0.3},   # lying
	{"height": 0.45, "torso_pitch": 1.25, "pelvis_pitch": 0.6, "hip": -1.1, "knee": 1.6},   # hands and knees
	{"height": 0.5, "torso_pitch": 0.25, "pelvis_pitch": 0.0, "hip": -0.1, "knee": 1.6},    # kneeling up
	{"height": 1.0, "torso_pitch": HUNCH, "pelvis_pitch": 0.0, "hip": 0.0, "knee": 0.0},    # standing
]


func _getup_pose() -> Dictionary:
	var a: Dictionary = _GETUP_KEYS[_getup_stage]
	var b: Dictionary = _GETUP_KEYS[_getup_stage + 1]
	var k := smoothstep(0.0, 1.0, _getup_k)
	var out := {}
	for key: String in a:
		out[key] = lerpf(float(a[key]), float(b[key]), k)
	return out


## Moves the get-up plan on only as fast as the body follows it, and starts the
## next stage only once the body has really got there.
## Its legs give out: they go slack for a moment (a real fall, the trunk tipped
## forward so it goes down over its knees, not onto its back) and the get-up
## takes over from wherever it lands: hands and knees, kneeling, then up. It
## stays on its knees a beat (KNEEL_HOLD) before it tries to stand.
func _drop_to_knees() -> void:
	for side: String in _leg_buckle:
		_leg_buckle[side] = 0.0
	knock_down(LEGS_GO_TIME)
	_kneel_pending = true
	var fwd := -Basis(Vector3.UP, heading).z
	var torso: RigidBody3D = bodies["torso"]
	torso.apply_impulse(fwd * torso.mass * LEGS_GO_TIP, Vector3.UP * 0.2)


## The knee: where the shin's joint sits (the joint follows the bodies it binds).
func _knee_point(side: String) -> Vector3:
	var shin: Node3D = bodies["shin_" + side]
	return shin.global_transform * _knee_local[side]


func is_kneeling() -> bool:
	return _getup_t >= 0.0 and _getup_stage == 1


func _advance_getup(delta: float) -> void:
	var torso: Node3D = bodies["torso"]
	var pelvis: Node3D = bodies["pelvis"]
	var g = _ground_under(pelvis.global_position)
	var ground_y: float = (g as Vector3).y if g != null else 0.0
	var share := (pelvis.global_position.y - ground_y) / maxf(stand_height, 0.1)
	# What it's resting its weight on right now.
	var hands := 0.0
	var knees := 0.0
	var feet := 0.0
	var legs := 0
	for side: String in ["l", "r"]:
		if not severed.has("hand_" + side) and not broken_arms.has(side) \
				and (bodies["hand_" + side] as Node3D).global_position.y - ground_y < 0.12:
			hands += 0.5
		if _leg_ok(side):
			legs += 1
			if _knee_point(side).y - ground_y < 0.12:
				knees += 1.0   # that knee is on the floor
			if (bodies["foot_" + side] as Node3D).global_position.y - ground_y < 0.14:
				feet += 1.0
	legs = maxi(legs, 1)
	_knees_down = knees >= 1.0
	match _getup_stage:
		0: _getup_support = 0.45 + 0.35 * hands + 0.2 * knees / legs
		1: _getup_support = 0.5 + 0.5 * knees / legs
		_: _getup_support = 0.5 + 0.5 * feet / legs
	_getup_support = clampf(_getup_support, 0.0, 1.0)

	var lag := float(_getup_pose().height) - share
	var follow := clampf(1.0 - maxf(lag, 0.0) / GETUP_LAG, 0.0, 1.0)
	_getup_k = minf(_getup_k + delta / float(GETUP_STAGE_TIME[_getup_stage]) * follow, 1.0)
	_getup_stall = _getup_stall + delta if follow < 0.25 else maxf(0.0, _getup_stall - delta)
	if _getup_stall > GETUP_STRUGGLE:
		_getup_k = maxf(0.0, _getup_k - 0.5)   # can't make it: slumps and tries again
		_getup_stall = 0.0
	if _getup_k < 1.0:
		return
	if _kneel_hold > 0.0 and _getup_stage == 1:
		# Kneeling after its legs gave out: it stays there a beat before it tries them again.
		_kneel_hold -= delta if knees >= 1.0 else delta * 0.3
		return
	var upright := torso.global_basis.y.normalized().dot(Vector3.UP)
	var there := false
	match _getup_stage:
		0: there = knees >= 1.0 and share > 0.33
		1: there = share > 0.42 and upright > 0.8
		2: there = share > 0.88 and upright > 0.85
	if not there:
		return
	if _getup_stage == 2:
		_getup_t = -1.0   # on its feet
		_arm_settle = 1.0
		_getup_support = 1.0
	else:
		_getup_stage += 1
		_getup_k = 0.0


## On hands and knees: the hands press to the floor under the shoulders.
func _tick_getup(tone: float) -> void:
	var g = _ground_under((bodies["torso"] as Node3D).global_position)
	var ground_y: float = (g as Vector3).y if g != null else 0.0
	var fwd := -Basis(Vector3.UP, heading).z
	for side: String in ["l", "r"]:
		if severed.has("hand_" + side) or broken_arms.has(side):
			continue
		_drive_hand(bodies["hand_" + side], _getup_hand_goal(side), tone)
	if _getup_stage != 0:
		return
	# ...and the knees are drawn in under the hips, so it's on its knees rather than its toes.
	for side: String in ["l", "r"]:
		if not _leg_ok(side):
			continue
		var shin: RigidBody3D = bodies["shin_" + side]
		var hip: Vector3 = (bodies["thigh_" + side] as Node3D).global_position
		var knee := _knee_point(side)
		var goal := Vector3(hip.x, ground_y + 0.06, hip.z) + fwd * 0.04
		var vel := shin.linear_velocity + shin.angular_velocity.cross(knee - shin.global_position)
		var f := (goal - knee) * KNEE_KP - vel * KNEE_KD
		shin.apply_force(f.limit_length(KNEE_FORCE_MAX) * tone, knee - shin.global_position)


## Where a hand pushes while getting up. On hands and knees: the floor under
## the shoulder. Kneeling up: it stays on the floor in front of the knees until
## the trunk is nearly upright, then goes to the thigh above the knee and
## presses there as it rises off its knees onto its feet.
func _getup_hand_goal(side: String) -> Vector3:
	var shoulder: Vector3 = (bodies["arm_" + side] as Node3D).global_position
	var g = _ground_under(shoulder)
	var ground_y: float = (g as Vector3).y if g != null else 0.0
	var fwd := -Basis(Vector3.UP, heading).z
	var on_floor := _getup_stage == 0 or (_getup_stage == 1 and _getup_k < GETUP_HANDS_OFF_FLOOR and _kneel_hold <= 0.0)
	if on_floor:
		return Vector3(shoulder.x, ground_y + 0.04, shoulder.z) + fwd * (0.1 if _getup_stage == 0 else 0.04)
	return _thigh_point(side) + fwd * 0.05 + Vector3.DOWN * 0.03   # a little into it: pressing


## On top of the thigh, a third of the way from the knee to the hip. A broken
## or missing leg: where that thigh would be, beside the other.
func _thigh_point(side: String) -> Vector3:
	var leg := side if _leg_ok(side) else ("r" if side == "l" else "l")
	var knee := _knee_point(leg)
	var hip := (bodies["thigh_" + leg] as Node3D).global_position * 2.0 - knee
	var p := knee.lerp(hip, 0.3)
	if leg != side:
		p += (bodies["pelvis"] as Node3D).global_basis.x * (HIP_SPREAD * 2.0 * (-1.0 if side == "l" else 1.0))
	return p


## Arms hanging at its sides, a little forward.
func _hang_goal(side: String) -> Vector3:
	var fwd := -Basis(Vector3.UP, heading).z
	return _shoulder_pos(side) + Vector3.DOWN * (float(_arm_len[0]) + float(_arm_len[1])) * 0.9 + fwd * 0.1


## A hand held to a fresh wound (pressed a little off the skin).
func _drive_clutch(tone: float) -> void:
	if _clutch.is_empty():
		return
	var side: String = _clutch.side
	if severed.has("hand_" + side) or broken_arms.has(side):
		return
	var n := _clutch_normal()
	_drive_hand(bodies["hand_" + side], _clutch_point(), tone)
	# Palm flat on the wound, fingers across the body and a little down.
	var across := Basis(Vector3.UP, heading).x * (1.0 if side == "l" else -1.0) + Vector3.DOWN * 0.35
	_orient_hand(side, -n, across, tone)


## Shoulder and elbow for a hand on the wound. _arm_ik works in the arm's
## forward/down plane; a wound across the body is further than that plane
## shows, so the elbow bends for the real distance and the upper arm swings in
## across the chest for the rest.
func _clutch_arm_target(nm: String, side: String) -> Vector3:
	var goal := _clutch_point()
	var torso: Node3D = bodies["torso"]
	var v := torso.global_basis.inverse() * (goal - _shoulder_pos(side))
	var l1: float = _arm_len[0]
	var l2: float = _arm_len[1]
	var d := clampf(v.length(), absf(l1 - l2) + 0.05, l1 + l2 - 0.01)
	var rest: Vector2 = _arm_rest.get(side, Vector2.ZERO)
	var elbow := PI - acos(clampf((l1 * l1 + l2 * l2 - d * d) / (2.0 * l1 * l2), -1.0, 1.0))
	if nm.begins_with("forearm"):
		return Vector3(-(elbow - rest.y), 0.0, 0.0)
	var a := acos(clampf((l1 * l1 + d * d - l2 * l2) / (2.0 * l1 * d), -1.0, 1.0))
	var line := atan2(-v.z, -v.y)   # forward of straight down
	var s := 1.0 if side == "l" else -1.0
	var inward := -v.x * s          # how far toward the middle of the body the wound is
	var across := atan2(maxf(inward, 0.0), maxf(Vector2(v.y, v.z).length(), 0.05))
	return Vector3(-(clampf(line - a * 0.5, -0.5, 2.4) - rest.x), 0.0, -s * clampf(across, 0.0, 1.0))


## Where the clutching palm goes: on the wound, just off the skin.
func _clutch_point() -> Vector3:
	var part: Node3D = _clutch.part
	return part.to_global(_clutch.local) + _clutch_normal() * CLUTCH_OFF


## Outward from the body at the held wound.
func _clutch_normal() -> Vector3:
	var part: RigidBody3D = _clutch.part
	var at := part.to_global(_clutch.local)
	var n := surface_normal(part, at, -(at - part.global_position))
	return n if n.length() > 0.5 else -Basis(Vector3.UP, heading).z


## Turns a hand at the wrist: its palm toward `palm`, its fingers as near
## `fingers` as that allows. The hand's spin is steered (not pushed with a
## torque, which a body this light can't take stably), relative to the forearm
## so the arm's own swing carries through, and the wrist joint's limits still
## hold it to what a wrist can do.
func _orient_hand(side: String, palm: Vector3, fingers: Vector3, amount: float) -> void:
	if amount <= 0.0 or not _hand_axes.has(side) or severed.has("hand_" + side):
		return
	var hand: RigidBody3D = bodies["hand_" + side]
	var forearm: RigidBody3D = bodies["forearm_" + side]
	var ax: Dictionary = _hand_axes[side]
	var hb := hand.global_basis.orthonormalized()
	var cur_fingers := hb * (ax.fingers as Vector3)
	var cur = _frame(hb * (ax.palm as Vector3), cur_fingers)
	# The fingers only lean the way asked: the palm going on is what matters, and
	# turning it the least way there keeps it in what the wrist and forearm can do.
	var goal = _frame(palm, cur_fingers.normalized().lerp(fingers.normalized(), FINGER_PULL))
	if cur == null or goal == null:
		return
	var q := ((goal as Basis) * (cur as Basis).inverse()).get_rotation_quaternion()
	if q.w < 0.0:
		q = -q
	var angle := q.get_angle()
	var spin := Vector3.ZERO
	if angle > 0.001:
		spin = (q.get_axis().normalized() * angle * PALM_RATE).limit_length(PALM_SPIN_MAX)
	var want := forearm.angular_velocity + spin
	var blend := clampf(PALM_BLEND * amount, 0.0, 1.0)
	hand.angular_velocity = hand.angular_velocity.lerp(want, blend)
	# A palm turns over mostly in the forearm, which twists along its length: the
	# forearm's muscle takes up that share of the turn.
	var along := hand.global_position - forearm.global_position
	if along.length() < 0.01 or angle <= 0.001:
		return
	along = along.normalized()
	var twist_err := (q.get_axis().normalized() * angle).dot(along)
	# The elbow joint's twist axis is fixed in the upper arm (its z, which runs
	# back along the forearm in the model's stance): how it lines up with the
	# forearm now says which way, and how much, a change of target turns it.
	var lined := -(bodies["arm_" + side] as Node3D).global_basis.z.normalized().dot(along)
	_twist[side] = clampf(float(_twist[side]) + twist_err * lined * TWIST_RATE * amount * get_physics_process_delta_time(), -TWIST_MAX, TWIST_MAX)
	_twist_used[side] = true


## A basis with +Z along `palm` and +Y as near `fingers` as is square to it (null if they line up).
func _frame(palm: Vector3, fingers: Vector3):
	var z := palm.normalized()
	var y := fingers - z * fingers.dot(z)
	if y.length() < 0.05:
		y = Vector3.UP - z * z.y
		if y.length() < 0.05:
			return null
	y = y.normalized()
	return Basis(y.cross(z), y, z)


## The fingers: half-clawed while it shambles (each zombie its own way), hooked
## to strike, spread ## to catch the floor, squeezing a wound, digging
## in when it drags itself, and going slack as it dies.
func _tick_grip(delta: float, active: bool) -> void:
	if rig == null:
		return
	for side: String in ["l", "r"]:
		if severed.has("hand_" + side):
			continue
		var claw := lerpf(GRIP_CLAW.x, GRIP_CLAW.y, fposmod(_seed * (3.1 if side == "l" else 5.7), 1.0))
		var goal := claw
		var rate := GRIP_RATE
		if dead:
			goal = 0.3
			rate = 0.6
		elif _crawling:
			goal = 0.05 if _hand_reaching[side] else 0.5   # spread to reach, clawed into the floor to haul
		elif not active:
			goal = 0.05   # going over: hands open for the floor
			rate = 9.0
		elif not _clutch.is_empty() and _clutch.side == side:
			goal = GRIP_CLUTCH + sin(_time * 15.0 + _seed) * 0.06   # squeezing, shaking
		elif _guard > 0.05 and not _clutch.is_empty():
			goal = 0.3
		else:
			goal = lerpf(claw, STRIKE_CLAW, reach)   # fingers hooked as the arms come up to strike
			goal += sin(_time * 2.3 + _seed * 4.0 + (0.0 if side == "l" else 2.0)) * 0.08   # twitching
		_grip[side] = move_toward(float(_grip[side]), clampf(goal, 0.0, 1.0), rate * delta)
		rig.grip[side] = _grip[side]
		if not _twist_used[side]:
			_twist[side] = move_toward(float(_twist[side]), 0.0, delta * 1.5)   # the forearm untwists
		_twist_used[side] = false


## The body surface normal at `point` on `part` (capsule, sphere or box).
func surface_normal(part: RigidBody3D, point: Vector3, dir: Vector3) -> Vector3:
	var cs := part.get_child(0) as CollisionShape3D
	if cs == null:
		return -dir
	var xf := cs.global_transform
	if cs.shape is CapsuleShape3D:
		var half := (cs.shape as CapsuleShape3D).height * 0.5
		var axis := xf.basis.y.normalized()
		var along := clampf((point - xf.origin).dot(axis), -half, half)
		var n := point - (xf.origin + axis * along)
		if n.length() > 0.001:
			return n.normalized()
	elif cs.shape is SphereShape3D:
		var n := point - xf.origin
		if n.length() > 0.001:
			return n.normalized()
	return -dir.normalized()


# --- Plugin overrides ------------------------------------------------------

## Zombies don't faint: only a fresh flinch weakens them, and death switches them off.
func _consciousness() -> float:
	return 0.0 if dead else 1.0 - _flinch


func _leg_ok(side: String) -> bool:
	return not broken_legs.has(side) and super._leg_ok(side)


## It needs both legs to stand: with one broken it goes down and crawls.
func _can_stand() -> bool:
	return _leg_ok("l") and _leg_ok("r")


## One ground probe per physics frame, against the world and props only (not other
## zombies or the player), shared by the root and gait drives.
func _ground_under(p: Vector3):
	var pelvis_pos := (bodies["pelvis"] as Node3D).global_position
	var frame := Engine.get_physics_frames()
	if frame == _ground_frame and p.is_equal_approx(pelvis_pos):
		return _ground_cache
	if _ray == null:
		_ray = PhysicsRayQueryParameters3D.create(p, p, Combat.LAYER_WORLD | Combat.LAYER_PROPS)
	_ray.from = p + Vector3.UP * 0.1
	_ray.to = p + Vector3.DOWN * STAND_PROBE
	var hit := get_world_3d().direct_space_state.intersect_ray(_ray)
	var result = hit.position if not hit.is_empty() else null
	if p.is_equal_approx(pelvis_pos):
		_ground_frame = frame
		_ground_cache = result
	return result


func _leg_power(side: String) -> float:
	return _leg_strength[side]


func _total_mass() -> float:
	return _mass_total


func _center_of_mass() -> Vector3:
	var frame := Engine.get_physics_frames()
	if frame == _com_frame:
		return _com
	var c := Vector3.ZERO
	for i in _mass_parts.size():
		c += _mass_parts[i].global_position * _masses[i]
	_com = c / _mass_total
	_com_frame = frame
	return _com


static var _gravity := -1.0

func _g() -> float:
	if _gravity < 0.0:
		_gravity = super._g()
	return _gravity


## Plugin entry point for its own weapons: route them through the game's damage path.
func apply_hit(body: RigidBody3D, world_pos: Vector3, direction: Vector3,
		_kind: int, energy: float, impulse: float) -> void:
	if owner_zombie == null or not body.has_meta("region"):
		return
	Combat.apply_hit(owner_zombie, Hit.new(null, Hit.Kind.BULLET, energy * Config.blood_damage_per_energy,
			impulse, world_pos, direction, body.get_meta("region")))


# --- Called by Zombie --------------------------------------------------------

## The unsevered part of `hit_region` closest to `point`.
func part_for(hit_region: int, point: Vector3) -> RigidBody3D:
	var best: RigidBody3D = null
	var best_d := INF
	for nm in bodies:
		if severed.has(nm) or PART_REGION[nm] != hit_region:
			continue
		var b: RigidBody3D = bodies[nm]
		var d := b.global_position.distance_squared_to(point)
		if d < best_d:
			best_d = d
			best = b
	return best if best else bodies["torso"]


func push(part: RigidBody3D, impulse: Vector3, point: Vector3) -> void:
	part.apply_impulse(impulse, point - part.global_position)
	_jolt_window = STUMBLE_WINDOW   # shoved: it may stumble


## Caught in a blast: every part is thrown the same way at once, so the whole
## body flies (a push on one part would only yank that limb), the part nearest
## the burst a bit harder and tumbling. Muscles let go so it flies limp.
func blast(near: RigidBody3D, hit: Hit) -> void:
	var dir := hit.direction.normalized() if hit.direction.length() > 0.01 else Vector3.UP
	# Out and up: a burst at chest height would otherwise only slide it along the floor.
	var flat := Vector3(dir.x, 0.0, dir.z)
	if flat.length() > 0.01:
		dir = (flat.normalized() + Vector3.UP * Config.blast_launch_lift).normalized()
	var speed := hit.impulse * Config.blast_launch_per_impulse
	for nm in bodies:
		if severed.has(nm):
			continue
		var b: RigidBody3D = bodies[nm]
		var jitter := Vector3(randf_range(-0.15, 0.15), randf_range(0.0, 0.15), randf_range(-0.15, 0.15))
		b.apply_central_impulse((dir + jitter) * speed * b.mass * (1.3 if b == near else 1.0))
	var spin_axis := dir.cross(Vector3.UP)
	if spin_axis.length() < 0.01:
		spin_axis = Vector3.RIGHT
	near.angular_velocity += spin_axis.normalized() * hit.impulse * Config.blast_spin_per_impulse
	for chain in _slack.keys():
		_slack[chain] = HIT_SLACK_TIME
	_reel = Vector3.ZERO


## A hit's visible reaction: the chain it hit goes slack for a moment, the trunk
## is kicked away from the shot (the anchors then pull it back), and it bleeds.
## No gameplay effect: Zombie owns the damage.
func on_hit(part: RigidBody3D, hit: Hit) -> void:
	var energy := clampf(hit.damage / Config.blood_damage_per_energy, 0.3, 3.0) * Config.zombie_hit_reaction
	if hit.impulse <= 0.0:
		# No-impulse hits (the Acid Spitter's spray) bypass the hit reactions:
		# no shove, flinch, buckle or knee drop, so a stream of them doesn't move
		# the zombie. They still bleed.
		_bleed(part, hit, energy)
		return
	var nm := _body_name(part)
	var chain := "trunk"
	for c in CHAINS:
		if nm in CHAINS[c]:
			chain = c
	if nm == "pelvis":
		chain = "trunk"
	_slack[chain] = HIT_SLACK_TIME
	var flat := Vector3(hit.direction.x, 0.0, hit.direction.z)
	if flat.length() > 0.01:
		var axis := Vector3.UP.cross(flat.normalized())   # tips the top of the trunk along the shot
		var share := 1.0 if chain == "trunk" else (0.12 if chain.begins_with("leg") else 0.35)
		_kick = (_kick + axis * HIT_KICK * energy * share).limit_length(MAX_KICK)
		if _was_active:
			_root += flat.normalized() * STAGGER_PUSH * energy   # shoved: it staggers to catch itself
		_jolt(part, hit.point, flat.normalized(), energy, chain)
	var leg_hit := chain.begins_with("leg")
	if leg_hit:
		var hit_side := chain.right(1)
		var other := "r" if hit_side == "l" else "l"
		_leg_buckle[hit_side] = minf(1.0, float(_leg_buckle[hit_side]) + energy * BUCKLE_LEG_HIT)
		_leg_buckle[other] = minf(1.0, float(_leg_buckle[other]) + energy * BUCKLE_LEG_HIT * 0.25)
		_leg_trauma[hit_side] = float(_leg_trauma[hit_side]) + energy * LEG_TRAUMA_PER_ENERGY
		if float(_leg_trauma[hit_side]) >= LEG_GIVE_OUT and _was_active:
			_leg_trauma[hit_side] = 0.4
			_drop_to_knees()   # the legs give out: down onto its knees
	else:
		for side: String in _leg_buckle:
			_leg_buckle[side] = minf(1.0, float(_leg_buckle[side]) + energy * BUCKLE_TRUNK_HIT * (1.0 if chain == "trunk" else 0.3))
	_buckle_hold = BUCKLE_HOLD
	_sag = maxf(_leg_buckle.l, _leg_buckle.r)
	if leg_hit:
		limb_damage[nm] = float(limb_damage.get(nm, 0.0)) + energy * 2.0   # shorter, weaker steps
		for side in SIDES:
			_leg_strength[side] = super._leg_power(side)
	if chain == "trunk":
		_wound_hunch = minf(MAX_WOUND_HUNCH, _wound_hunch + WOUND_HUNCH * energy)
	_start_clutch(part, hit.point, chain)
	_seed_reactions(nm, hit, energy)
	_bleed(part, hit, energy)


## The instant of impact: the hit part and the trunk are knocked along the shot
## (the torso at the hit point, so it twists too) and the muscles pull it back.
func _jolt(part: RigidBody3D, point: Vector3, dir: Vector3, energy: float, chain: String) -> void:
	var torso: RigidBody3D = bodies["torso"]
	var pelvis: RigidBody3D = bodies["pelvis"]
	var e := minf(energy, 2.0)
	var trunk_share := 1.0 if chain == "trunk" else 0.4
	var at := point if part == torso else torso.global_position + Vector3.UP * 0.15
	torso.apply_impulse(dir * torso.mass * JOLT_TRUNK * e * trunk_share, at - torso.global_position)
	pelvis.apply_central_impulse(dir * pelvis.mass * JOLT_PELVIS * e * trunk_share)
	if part != torso and part != pelvis:
		part.apply_impulse(dir * part.mass * JOLT_PART * e, point - part.global_position)
	if chain == "trunk" and bodies.has("head"):
		var head: RigidBody3D = bodies["head"]
		head.apply_central_impulse(dir * head.mass * JOLT_TRUNK * 0.8 * e)   # the head snaps with it


## What a hit leaves behind: pain (the plugin's pain per wound kind × energy), which
## keeps a hand on the wound and the other arm guarding it while it lasts, and a
## recoil push along the shot that fades over a few frames (Reel).
func _seed_reactions(nm: String, hit: Hit, energy: float) -> void:
	_pain = minf(maxf(_pain, 0.0) + _kind_pain(_wound_kind(hit.kind)) * clampf(energy, 0.3, 2.0) * PAIN_PER_HIT, 1.5)
	_jolt_window = STUMBLE_WINDOW   # knocked back hard enough, it stumbles (_drive_root)
	_head_hit = nm == "head" or nm == "neck"
	if _head_hit:
		_daze = minf(DAZE_MAX, _daze + DAZE_PER_ENERGY * energy)
	var flat := Vector3(hit.direction.x, 0.0, hit.direction.z)
	if flat.length() > 0.01:
		_reel += flat.normalized() * REEL_FORCE * clampf(energy, 0.2, 3.0) * (1.4 if _head_hit else 1.0)


## The plugin's per-frame reactions, on the zombie's own state machine:
## standing, the free arm guards a held wound; falling, the hands go out for the
## floor (Brace); down in pain, it writhes; every hit's recoil fades out (Reel);
## head-shot bodies spasm a moment after death (Twitch).
func _tick_reactions(delta: float, tone: float, active: bool) -> void:
	if dead:
		_guard = 0.0
		_reel = Vector3.ZERO
		if _death_twitch > 0.0:
			_tick_death_twitch(delta)
		return
	if _reel.length_squared() > 1.0:
		(bodies["head"] as RigidBody3D).apply_central_force(_reel * 0.35)
		(bodies["torso"] as RigidBody3D).apply_central_force(_reel)
		_reel = _reel.lerp(Vector3.ZERO, clampf(REEL_DECAY * delta, 0.0, 1.0))
	var guarding := active and _getup_t < 0.0 and not _clutch.is_empty() and _pain > PAIN_NOTICE
	_guard = move_toward(_guard, clampf(_pain, 0.0, 1.0) if guarding else 0.0, GUARD_RISE * delta * (1.0 if guarding else 3.0))
	if _guard > 0.05 and not _clutch.is_empty():
		_drive_guard_hand(tone)
	if not active and not _crawling:   # knocked down: going over, or lying there
		_drive_brace_hands()
		if _pain >= WRITHE_HI:
			_drive_writhe(delta, 1.0 - _flinch)


func _free_hand(side: String) -> bool:
	return not severed.has("hand_" + side) and not broken_arms.has(side)


## The free hand comes across in front of the wound the other one is holding.
func _drive_guard_hand(tone: float) -> void:
	var side := "r" if _clutch.side == "l" else "l"
	if not _free_hand(side) or not is_instance_valid(_clutch.part):
		return
	var part: Node3D = _clutch.part
	var at := part.to_global(_clutch.local)
	var fwd := -Basis(Vector3.UP, heading).z
	_drive_hand(bodies["hand_" + side], at + fwd * GUARD_REACH, tone * _guard)


## Going over: each free hand reaches ahead along the fall for the floor and,
## once there, pushes back up to break it (capped at the plugin's
## BRACE_FORCE_MAX).
func _drive_brace_hands() -> void:
	var pelvis: RigidBody3D = bodies["pelvis"]
	if pelvis.linear_velocity.y > -0.5:
		return
	var g = _ground_under(pelvis.global_position)
	if g == null:
		return
	var gy: float = (g as Vector3).y
	var along := Vector3(pelvis.linear_velocity.x, 0.0, pelvis.linear_velocity.z)
	along = along.normalized() if along.length() > 0.2 else -Basis(Vector3.UP, heading).z
	for side: String in ["l", "r"]:
		if not _free_hand(side):
			continue
		var hand: RigidBody3D = bodies["hand_" + side]
		var shoulder: Vector3 = (bodies["arm_" + side] as Node3D).global_position
		var goal := Vector3(shoulder.x, gy + 0.03, shoulder.z) + along * BRACE_REACH
		_drive_hand(hand, goal, 0.8)
		_orient_hand(side, Vector3.DOWN, along, 0.8)
		if hand.global_position.y < gy + 0.1:
			hand.apply_central_force(Vector3.UP * BRACE_FORCE_MAX * 0.5)


## Spasms after a head kill: a random limb kicks, less and less often and hard.
func _tick_death_twitch(delta: float) -> void:
	_death_twitch -= delta
	_twitch_t += delta
	var fade := clampf(_death_twitch / DEATH_TWITCH_TIME, 0.0, 1.0)
	if _twitch_t < 1.0 / (TWITCH_RATE * (0.4 + 0.6 * fade)):
		return
	_twitch_t = 0.0
	var limbs := ["hand_l", "hand_r", "forearm_l", "forearm_r", "foot_l", "foot_r", "shin_l", "shin_r", "head"]
	var nm: String = limbs[randi() % limbs.size()]
	if severed.has(nm):
		return
	var b: RigidBody3D = bodies[nm]
	b.apply_central_impulse(Vector3(randf_range(-1, 1), randf_range(0.0, 0.8), randf_range(-1, 1)).normalized()
			* b.mass * DEATH_TWITCH_KICK * fade)


## Puts the nearer free hand on a fresh wound to the trunk or the other arm.
func _start_clutch(part: RigidBody3D, point: Vector3, chain: String) -> void:
	if chain.begins_with("leg") or not _was_active:
		return
	var local_x := (Basis(Vector3.UP, heading).inverse() * (point - (bodies["torso"] as Node3D).global_position)).x
	var side := "l" if local_x < 0.0 else "r"
	if chain == "arm_l":
		side = "r"
	elif chain == "arm_r":
		side = "l"
	if severed.has("hand_" + side) or broken_arms.has(side):
		side = "r" if side == "l" else "l"
		if severed.has("hand_" + side) or broken_arms.has(side) or chain == "arm_" + side:
			return
	if chain == "trunk" and (Basis(Vector3.UP, heading).inverse() * (point - (bodies["torso"] as Node3D).global_position)).z > CLUTCH_BACK:
		return   # in the back: out of reach
	_clutch = {"side": side, "part": part, "local": part.to_local(point), "t": CLUTCH_TIME}


func _bleed(part: RigidBody3D, hit: Hit, energy: float) -> void:
	var zone: int = part.get_meta("zone")
	var zi := HitZone.info(zone)
	var artery: bool = randf() < zi.artery * clampf(energy, 0.3, 1.5)
	if _bleeders.size() >= MAX_BLEEDERS:
		_bleeders.pop_front()
	_bleeders.append({"part": part, "local": part.to_local(hit.point),
			"rate": zi.bleed * energy * (2.0 if artery else 1.0), "age": 0.0})
	wounded.emit(zone, _wound_kind(hit.kind), energy, hit.point)
	var gore := _gore_node()
	if gore:
		gore.hit(part, hit.point, hit.direction, surface_normal(part, hit.point, hit.direction), energy)


## Bleeding, seen: drops fall off every open wound (a trail behind a walking
## zombie), a body down on the floor smears as it's dragged, and one lying
## still pools.
func _bleed_visuals(delta: float) -> void:
	var gore := _gore_node()
	if gore == null or _bleeders.is_empty():
		return
	var total := 0.0
	for b: Dictionary in _bleeders:
		b.age = float(b.age) + delta
		if not is_instance_valid(b.part):
			continue   # a severed arm that's been cleared away (checked before the typed read, which errors on a freed node)
		var part: Node3D = b.part
		var rate := float(b.rate) * clampf(1.0 - float(b.age) / CLOT_TIME, 0.0, 1.0)
		total += rate
		_drip_acc += rate * DRIP_RATE * delta
		if _drip_acc >= 1.0:
			_drip_acc -= 1.0
			var rb := part as RigidBody3D
			gore.drip(part.to_global(b.local), rb.linear_velocity if rb else Vector3.ZERO, clampf(rate / 60.0, 0.7, 1.6))
	if _was_active or total <= 0.0:
		_smear_last.clear()
		return
	var torso: RigidBody3D = bodies["torso"]
	var g = _ground_under(torso.global_position)
	if g == null:
		return
	var ground: Vector3 = g
	for nm in ["torso", "pelvis"]:
		var p: Vector3 = (bodies[nm] as Node3D).global_position
		if p.y - ground.y > 0.35:
			_smear_last.erase(nm)
			continue
		var on_floor := Vector3(p.x, ground.y, p.z)
		if not _smear_last.has(nm):
			_smear_last[nm] = on_floor
		elif on_floor.distance_to(_smear_last[nm]) > 0.15:
			gore.smear(_smear_last[nm], on_floor, 0.28)
			_smear_last[nm] = on_floor
	if torso.linear_velocity.length() < 0.15 and torso.global_position.y - ground.y < 0.35:   # lying, not falling
		gore.pool(self, Vector3(torso.global_position.x, ground.y, torso.global_position.z),
				clampf(0.35 + total / 200.0, 0.35, 1.2), delta)


## Limp for at least `seconds` (Zombie keeps it down until it stops moving).
func knock_down(seconds: float) -> void:
	_knockdown = maxf(_knockdown, seconds)


func release() -> void:
	_knockdown = 0.0


func kill() -> void:
	if not dead and _head_hit:
		_death_twitch = DEATH_TWITCH_TIME   # the brain's gone but the nerves fire on
	dead = true


func break_leg(hit_region: int) -> void:
	broken_legs["l" if hit_region == Hit.Region.LEG_L else "r"] = true
	knock_down(0.6)   # the leg folds: it goes down, then struggles and crawls


func break_arm(hit_region: int) -> void:
	broken_arms["l" if hit_region == Hit.Region.ARM_L else "r"] = true


## Detaches an arm. Returns the parts that came off (they keep flying as debris).
func sever_arm(hit_region: int) -> Array:
	var chain: Array = ARM_CHAIN[hit_region]
	var top: String = chain[0]
	if not joints.has(top):
		return []
	_drives.erase(joints[top])
	(joints[top] as Node).queue_free()
	joints.erase(top)
	var parts := []
	for nm: String in chain:
		severed[nm] = true
		var b: RigidBody3D = bodies[nm]
		b.remove_meta("zombie")
		b.remove_meta("region")
		b.collision_layer = Combat.LAYER_RAGDOLL
		b.collision_mask = Combat.LAYER_WORLD | Combat.LAYER_RAGDOLL | Combat.LAYER_PROPS
		parts.append(b)
	var stump := Wound.new(Wound.Kind.CUT, (bodies[top] as Node).get_meta("zone"),
			(bodies[top] as Node3D).global_position)
	stump.is_artery = true
	stump.bleed_rate = 160.0
	anatomy.add_wound(stump)
	var stump_part: RigidBody3D = bodies["torso"]   # arms hang off the torso
	if stump_part:
		_bleeders.append({"part": stump_part, "local": stump_part.to_local((bodies[top] as Node3D).global_position),
				"rate": 160.0, "age": 0.0})
		var gore := _gore_node()
		if gore:
			var at := (bodies[top] as Node3D).global_position
			gore.spray(at, (at - stump_part.global_position).normalized() + Vector3.UP * 0.3, 30, 1.5, 4.5, 0.5)
	_update_mass()
	_loose_arm[top.right(1)] = LOOSE_ARM_TIME
	limb_severed.emit(top, (bodies[top] as Node3D).global_position)
	return parts


## Frees severed parts once they've lain around long enough.
func discard(parts: Array) -> void:
	for b: RigidBody3D in parts:
		if not is_instance_valid(b):
			continue
		var nm := _body_name(b)
		if joints.has(nm):
			_drives.erase(joints[nm])
			(joints[nm] as Node).queue_free()
			joints.erase(nm)
		b.queue_free()


## Something moved the zombie node (spawned by hand, a dev tool, look_at):
## carry every part, the anchor and the foot plants along with it.
func teleport(by: Transform3D) -> void:
	_com_frame = -1
	for nm in bodies:
		if not is_instance_valid(bodies[nm]):
			continue
		var b: RigidBody3D = bodies[nm]
		b.global_transform = by * b.global_transform
		b.linear_velocity = by.basis * b.linear_velocity
	for leg in _plant:
		_plant[leg] = by * (_plant[leg] as Vector3)
	_root = by * _root
	var yaw := by.basis.get_euler().y
	heading = wrapf(heading + yaw, -PI, PI)
	desired_heading = heading
	_place_anchors()


func pelvis() -> RigidBody3D:
	return bodies["pelvis"]


func is_standing() -> bool:
	return _was_active


func is_crawling() -> bool:
	return _crawling


## A crawler drags its legs: the feet and shins slide over the floor instead of
## gripping it, so a foot doesn't catch and pull the ankle apart.
static var _slick: PhysicsMaterial
func _slide_legs(on: bool) -> void:
	if _slick == null:
		_slick = PhysicsMaterial.new()
		_slick.friction = 0.05
	for nm in ["foot_l", "foot_r", "shin_l", "shin_r"]:
		if bodies.has(nm) and is_instance_valid(bodies[nm]):
			(bodies[nm] as RigidBody3D).physics_material_override = _slick if on else null


## Height of the floor under the pelvis, or null.
func floor_under():
	return _ground_under((bodies["pelvis"] as Node3D).global_position)


func is_lying_still() -> bool:
	return (bodies["torso"] as RigidBody3D).linear_velocity.length() < 0.4


# --- Helpers -----------------------------------------------------------------

func _update_mass() -> void:
	_mass_total = 0.0
	_mass_parts.clear()
	_masses.clear()
	_com_frame = -1
	for nm in bodies:
		if not severed.has(nm):
			var b: RigidBody3D = bodies[nm]
			_mass_total += b.mass
			_mass_parts.append(b)
			_masses.append(b.mass)


func _gore_node() -> Gore:
	if _gore == null or not is_instance_valid(_gore):
		_gore = Gore.find(get_tree())
	return _gore if _gore and _gore.is_inside_tree() else null


func is_getting_up() -> bool:
	return _getup_t >= 0.0


static func _wound_kind(kind: Hit.Kind) -> int:
	match kind:
		Hit.Kind.BULLET: return Wound.Kind.GUNSHOT
		Hit.Kind.SHARP: return Wound.Kind.CUT
		Hit.Kind.BLAST: return Wound.Kind.BLAST
	return Wound.Kind.BLUNT
