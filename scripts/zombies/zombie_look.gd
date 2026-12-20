class_name ZombieLook
extends Resource
## How one kind of zombie looks: body proportions, colours and the bits of
## clothing stuck onto the graybox parts. One look = one .tres file in
## res://resources/zombies/looks/. A ZombieDef lists the looks it can spawn
## with, and each zombie picks one at random.
##
## Proportions change the body parts themselves, so the hitboxes and the
## ragdoll always match what you see. Clothing is decoration only: it rides
## on a part but never takes hits.

enum Sleeves { NONE, SHORT, LONG }
enum Hat { NONE, HAIR, HARD_HAT, CAP }

@export var display_name := "Zombie"
## Rigged model (assets/models/zombies/*.glb). Empty = the code-built
## capsule body below, with its clothing.
@export var model: PackedScene

@export_group("Proportions")
@export_range(0.8, 1.2) var height_scale := 1.0     ## overall height
@export_range(0.8, 1.6) var girth_scale := 1.0      ## torso width, shoulder and hip spacing
@export_range(0.7, 1.4) var limb_scale := 1.0       ## arm and leg thickness
@export_range(0.8, 1.3) var head_scale := 1.0
@export_range(0.8, 1.3) var arm_length := 1.0

@export_group("Colours")
@export var skin_color := Color(0.42, 0.52, 0.36)
@export var shirt_color := Color(0.36, 0.28, 0.3)
@export var pants_color := Color(0.24, 0.27, 0.34)
@export var eye_color := Color(0.95, 0.85, 0.3)
@export var accent_color := Color(0.6, 0.1, 0.1)    ## tie, hat, vest: whatever the extras use
@export var hair_color := Color(0.15, 0.12, 0.1)
@export var shoe_color := Color(0.12, 0.1, 0.09)

@export_group("Clothing")
@export var hat: Hat = Hat.HAIR
@export var sleeves: Sleeves = Sleeves.SHORT
@export var bare_legs := false      ## shorts or a gown: legs show skin
@export var shorts := false         ## with bare_legs: pants_color shorts on the thighs
@export var gown := false           ## a hospital gown hanging from the torso
@export var tie := false
@export var vest := false           ## hi-vis vest in accent_color
@export var belt := true
@export var shoes := true
@export_range(0, 6) var wounds := 2 ## bloody patches on the torso, placed at random
