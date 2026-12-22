class_name PillView
extends Node3D
## Taking a perk's pill, first person: the gun drops away, the right hand brings
## up the bottle, its cap pops off, a pill is shaken into the left palm, and the
## palm goes to your mouth. `swallowed` fires as it does; the hands then leave.
## A child of the player's camera, so everything here is in camera space.

signal swallowed(id: StringName)

const TIME := 2.7                   ## seconds in all
## When things happen, as a share of TIME.
const CAP_OFF := 0.27
const POUR := 0.47                  ## the pill leaves the bottle
const LAND := 0.54                  ## ...and is in the palm
const SWALLOW := 0.8
## What's heard and when. Where the sounds come from: assets/audio/SOURCES.md.
const SOUNDS := "res://assets/audio/"
const CAP_LEAD := 0.2                ## seconds of the sound before the cap pops
const POUR_LEAD := 0.26              ## ...and of pills moving before one leaves the bottle
const CUES := [[0.07, "pill_rattle"], [CAP_OFF - CAP_LEAD / TIME, "pill_cap"], [POUR - POUR_LEAD / TIME, "pill_pour"], [SWALLOW, "pill_gulp"]]

const BOTTLE_HEIGHT := 0.115
const PILL_LENGTH := 0.02
const BOTTLE_AWAY := Vector3(0.28, -0.42, -0.3)
const BOTTLE_SHOW := Vector3(0.075, -0.1, -0.33)
const BOTTLE_POUR := Vector3(0.045, -0.045, -0.35)
const PALM_AWAY := Vector3(-0.22, -0.45, -0.25)
const PALM_CATCH := Vector3(-0.045, -0.145, -0.36)
const PALM_MOUTH := Vector3(-0.005, -0.1, -0.1)
const POUR_TILT := 2.05             ## radians the bottle tips over to the left
## The right elbow, and the way the fist model's forearm runs (as the knife hand's).
const ELBOW := Vector3(0.27, -0.42, 0.05)
const FIST_FOREARM := Vector3(-0.17, -0.29, 0.94)

var _id := &""
var _t := -1.0                      ## 0..1 through it, < 0 = not taking one
var _done := false
var _right: Node3D                  ## the fist and the bottle in it
var _left: Node3D                   ## the open palm
var _bottle: PillBottle
var _pill: MeshInstance3D
var _light: OmniLight3D
var _flash: ColorRect
var _sounds: Array[AudioStreamPlayer] = []   ## two, taking turns: a new sound stops its player's last
var _cue := 0                       ## the next of CUES


func _ready() -> void:
	visible = false
	_right = Node3D.new()
	add_child(_right)
	_right.add_child(FPHands.make("FistR"))
	_left = Node3D.new()
	add_child(_left)
	_left.add_child(FPHands.make("HandL"))
	_light = OmniLight3D.new()
	_light.omni_range = 0.9
	_light.light_energy = 0.35
	_light.position = Vector3(0.0, 0.08, -0.15)
	add_child(_light)
	var layer := CanvasLayer.new()
	layer.layer = 4   # under the HUD
	add_child(layer)
	_flash = ColorRect.new()
	_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.visible = false
	layer.add_child(_flash)
	for i in 2:
		var s := AudioStreamPlayer.new()
		add_child(s)
		_sounds.append(s)


func start(id: StringName) -> void:
	_clear()
	_id = id
	_t = 0.0
	_cue = 0
	_done = false
	_bottle = PillBottle.make(id, BOTTLE_HEIGHT, 40)
	_bottle.position.y = -BOTTLE_HEIGHT * 0.2   # held low, so the label shows above the fist
	_right.add_child(_bottle)
	_pill = PillBottle.make_pill(id, PILL_LENGTH)
	add_child(_pill)
	_no_shadows(self)
	_light.light_color = (PerkCard.PERKS[id].glow as Color).lerp(Color.WHITE, 0.6)
	_place()
	visible = true


## Stops before the pill is swallowed. Returns true if one was being taken.
func cancel() -> bool:
	var was := is_active() and not _done
	_t = -1.0
	for s in _sounds:
		s.stop()
	visible = false
	_clear()
	return was


func is_active() -> bool:
	return _t >= 0.0


## 0..1 how far the gun is out of the way.
func holster() -> float:
	if _t < 0.0:
		return 0.0
	return smoothstep(0.0, 0.1, _t) * (1.0 - smoothstep(0.9, 1.0, _t))


func _process(delta: float) -> void:
	if _flash.visible:
		_flash.color.a = move_toward(_flash.color.a, 0.0, delta * 0.45)
		_flash.visible = _flash.color.a > 0.0
	if _t < 0.0:
		return
	_t += delta / TIME
	if _cue < CUES.size() and _t >= CUES[_cue][0]:
		var s := _sounds[_cue % 2]
		s.stream = load(SOUNDS + CUES[_cue][1] + ".wav")
		s.play()
		_cue += 1
	if _t >= SWALLOW and not _done:
		_done = true
		_flash.color = Color(PerkCard.PERKS[_id].glow, 0.3)
		_flash.visible = true
		swallowed.emit(_id)
	if _t >= 1.0:
		_t = -1.0
		visible = false
		_clear()
		return
	_place()


func _place() -> void:
	# Right hand: up with the bottle, tips it over the palm with a shake, leaves.
	var up := smoothstep(0.04, 0.2, _t)
	var tip := smoothstep(0.34, 0.45, _t) * (1.0 - smoothstep(0.56, 0.66, _t))
	var leave := smoothstep(0.58, 0.72, _t)
	var shake := sin(_t * TIME * 34.0) * 0.006 * smoothstep(0.4, 0.44, _t) * (1.0 - smoothstep(0.5, 0.56, _t))
	_right.position = BOTTLE_AWAY.lerp(BOTTLE_SHOW, up).lerp(BOTTLE_POUR, tip).lerp(BOTTLE_AWAY, leave) \
			+ Vector3(0.0, shake, 0.0)
	var roll := POUR_TILT * tip - 0.12 * (1.0 - tip)
	_right.basis = ViewHand._frame(ELBOW - _right.position, Vector3(-sin(roll), cos(roll), 0.12 * (1.0 - tip))) \
			* ViewHand._frame(FIST_FOREARM, Vector3.UP).inverse()

	# The cap flips off and falls out of view.
	var off := maxf(_t - CAP_OFF, 0.0) * TIME
	if _bottle.cap:
		_bottle.cap.visible = off < 0.6
		if off > 0.0:
			_bottle.cap.position = Vector3(-1.5 * off, 0.79 + 7.0 * off - 24.0 * off * off, 1.0 * off)
			_bottle.cap.rotation = Vector3(9.0, 0.0, 14.0) * off

	# Left palm: comes in under the bottle, then to the mouth and away.
	var catch := smoothstep(0.28, 0.42, _t)
	var lift := smoothstep(0.64, SWALLOW, _t)
	var gone := smoothstep(SWALLOW + 0.02, 0.96, _t)
	_left.position = PALM_AWAY.lerp(PALM_CATCH, catch).lerp(PALM_MOUTH, lift).lerp(PALM_AWAY, gone)
	_left.rotation = Vector3(0.75 * lift * (1.0 - gone), -0.35, 0.0)

	# The pill: out of the bottle's mouth, into the palm, and along with it.
	var in_palm := _left.transform * Vector3(0.0, -0.004, 0.0)
	_pill.visible = _t >= POUR and _t < SWALLOW
	if _pill.visible:
		var mouth := _right.transform * Vector3(0.0, BOTTLE_HEIGHT * 0.65, 0.0)
		var fall := clampf((_t - POUR) / (LAND - POUR), 0.0, 1.0)
		_pill.position = mouth.lerp(in_palm, fall * fall)
		_pill.rotation = Vector3(0.3, 0.4, 1.4 + 5.0 * (1.0 - fall))


func _clear() -> void:
	for n: Node in [_bottle, _pill]:
		if is_instance_valid(n):
			n.queue_free()
	_bottle = null
	_pill = null


func _no_shadows(node: Node) -> void:
	for g in node.find_children("*", "GeometryInstance3D", true, false):
		(g as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
