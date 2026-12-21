class_name PerkHud
extends CanvasLayer
## Perk HUD, above the round chip: one face-down card per perk. Getting a perk
## lifts its card out of the row, flips it over to show the perk with its name
## beside it, then puts it back face up. Losing it turns it face down again.
## Driven by Events.perk_gained and Events.perk_lost.

const CARD := 62.0                       ## height in the row, pixels
const BIG := 150.0                       ## height while it's being shown
const GAP := 7.0
const ROW_AT := Vector2(23.0, -156.0)    ## bottom left of the row, from the bottom-left corner
const LIFT := 14.0                       ## gap between the row and the lifted card
const LIFT_TIME := 0.3
const FLIP_TIME := 0.4
const HOLD_TIME := 1.7
const SETTLE_TIME := 0.35
const TURN_BACK_TIME := 0.3
const SHOW_TIME := LIFT_TIME + FLIP_TIME + HOLD_TIME + SETTLE_TIME

var _hud: Control
var _owned := {}                         # id -> true, once its card is face up
var _queue: Array[StringName] = []       # gained: shown one at a time, first is on now
var _t := 0.0                            # seconds into showing _queue[0]
var _turning_back := {}                  # id -> seconds left of turning face down


func _ready() -> void:
	_hud = HudStyle.canvas(self, _draw_hud)
	Events.perk_gained.connect(_on_perk_gained)
	Events.perk_lost.connect(_on_perk_lost)


func _process(delta: float) -> void:
	if _queue.is_empty() and _turning_back.is_empty():
		return
	if not _queue.is_empty():
		_t += delta
		if _t >= SHOW_TIME:
			_owned[_queue.pop_front()] = true
			_t = 0.0
	for id in _turning_back.keys():
		_turning_back[id] -= delta
		if _turning_back[id] <= 0.0:
			_turning_back.erase(id)
	_hud.queue_redraw()


func _draw_hud() -> void:
	var ids := PerkCard.PERKS.keys()
	for i in ids.size():
		var id: StringName = ids[i]
		if not _queue.is_empty() and _queue[0] == id:
			continue
		if _turning_back.has(id):
			_draw_turning(id, _slot(i), CARD, 1.0 - _turning_back[id] / TURN_BACK_TIME, false)
		elif _owned.has(id):
			PerkCard.draw_face(_hud, id, _slot(i), CARD)
		else:
			PerkCard.draw_back(_hud, _slot(i), CARD)
	if not _queue.is_empty():   # last, so it's on top of the row
		_draw_shown(_queue[0], _slot(ids.find(_queue[0])))


func _slot(index: int) -> Vector2:
	var width := CARD * PerkCard.ASPECT
	return Vector2(ROW_AT.x + width * 0.5 + index * (width + GAP), _hud.size.y + ROW_AT.y - CARD * 0.5)


func _draw_shown(id: StringName, slot: Vector2) -> void:
	var up := smoothstep(0.0, LIFT_TIME, _t) * (1.0 - smoothstep(SHOW_TIME - SETTLE_TIME, SHOW_TIME, _t))
	var raised := Vector2(maxf(slot.x, ROW_AT.x + BIG * PerkCard.ASPECT * 0.5),
			_hud.size.y + ROW_AT.y - CARD - LIFT - BIG * 0.5)
	var at := slot.lerp(raised, up)
	var height := lerpf(CARD, BIG, up)
	_draw_turning(id, at, height, smoothstep(LIFT_TIME, LIFT_TIME + FLIP_TIME, _t), true)

	var shown := LIFT_TIME + FLIP_TIME
	var a := smoothstep(shown - 0.1, shown + 0.15, _t) \
			* (1.0 - smoothstep(shown + HOLD_TIME - 0.2, shown + HOLD_TIME, _t))
	if a > 0.0:
		var perk: Dictionary = PerkCard.PERKS[id]
		var x := at.x + height * PerkCard.ASPECT * 0.5 + 18.0
		HudStyle.text(_hud, HudStyle.title_font(), Vector2(x, at.y - 14.0), perk.name, 34,
				Color(HudStyle.GOLD, a), 0.0, 8)
		HudStyle.text(_hud, HudStyle.head_font(), Vector2(x, at.y + 18.0), perk.effect, 20,
				Color(HudStyle.CREAM, a), 0.0, 6)


## A card part way through turning over: k 0 -> 1, edge on at 0.5.
func _draw_turning(id: StringName, at: Vector2, height: float, k: float, to_face: bool) -> void:
	var turn := absf(cos(k * PI))
	if (k >= 0.5) == to_face:
		PerkCard.draw_face(_hud, id, at, height, turn)
	else:
		PerkCard.draw_back(_hud, at, height, turn)


func _on_perk_gained(id: StringName) -> void:
	if not PerkCard.PERKS.has(id) or _owned.has(id) or _queue.has(id):
		return
	_turning_back.erase(id)
	_queue.append(id)


func _on_perk_lost(id: StringName) -> void:
	if _queue.has(id):
		if _queue[0] == id:
			_t = 0.0
		_queue.erase(id)
	elif _owned.erase(id):
		_turning_back[id] = TURN_BACK_TIME
	_hud.queue_redraw()
