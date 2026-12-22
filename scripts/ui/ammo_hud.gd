extends CanvasLayer
## Ammo HUD, bottom-right: the rounds in the magazine on a playing card (a
## spade; a red diamond when they run low), a plaque beside it with the gun's
## name and spare rounds, and a prompt above (Reloading / Press R to reload /
## No ammo). The card flips when a reload finishes or the gun changes.
## Driven by Events.ammo_changed and Events.weapon_changed, which the player emits.

const LOW_AMMO := 2
const CARD := Vector2(82.0, 112.0)
const CARD_AT := Vector2(-69.0, -82.0)     ## its middle, from the bottom-right corner
const PLAQUE_HEIGHT := 62.0
const PLAQUE_MIN := 128.0
const FLIP_TIME := 0.25

var _hud: Control
var _in_magazine := 0
var _reserve := 0
var _reloading := false
var _weapon_name := ""
var _flip := 0.0           # 1 -> 0 while the card turns over


func _ready() -> void:
	_hud = HudStyle.canvas(self, _draw_hud)
	Events.ammo_changed.connect(_on_ammo_changed)
	Events.weapon_changed.connect(_on_weapon_changed)


func _process(delta: float) -> void:
	if _flip > 0.0:
		_flip = maxf(_flip - delta / FLIP_TIME, 0.0)
		_hud.queue_redraw()


func _draw_hud() -> void:
	if _weapon_name == "":
		return   # empty hands: your gun is in the Pack-a-Punch
	var corner := _hud.size
	var low := _in_magazine <= LOW_AMMO
	var c := corner + CARD_AT

	# The gun's plaque, tucked in behind the card.
	var font := HudStyle.head_font()
	var width := maxf(HudStyle.text_width(font, _weapon_name, 22) + 36.0, PLAQUE_MIN)
	var right := c.x - CARD.x * 0.5 - 14.0
	var plaque := Rect2(right - width, corner.y - 26.0 - PLAQUE_HEIGHT, width, PLAQUE_HEIGHT)
	HudStyle.plaque(_hud, plaque)
	var tx := plaque.end.x - 16.0
	HudStyle.text(_hud, font, Vector2(tx, plaque.position.y + 21.0), _weapon_name, 22, HudStyle.GOLD, 1.0)
	var spare := "∞" if Config.unlimited_ammo else str(_reserve)
	var none_left := _reserve == 0 and not Config.unlimited_ammo
	HudStyle.text(_hud, HudStyle.number_font(), Vector2(tx, plaque.position.y + 43.0), spare, 22,
			HudStyle.RED_BRIGHT if none_left else HudStyle.CREAM, 1.0)
	var spare_w := HudStyle.text_width(HudStyle.number_font(), spare, 22)
	HudStyle.text(_hud, font, Vector2(tx - spare_w - 7.0, plaque.position.y + 43.0), "Spare", 15,
			HudStyle.MUTED, 1.0)

	# The rest of the deck, then the card itself.
	_hud.draw_set_transform(c + Vector2(-5.0, 1.0), -0.1)
	HudStyle.card(_hud, CARD, false)
	var turn := absf(cos(_flip * PI))            # 1 -> 0 -> 1: edge-on halfway
	var face_up := _flip < 0.5
	_hud.draw_set_transform(c, 0.03, Vector2(maxf(turn, 0.03), 1.0))
	HudStyle.card(_hud, CARD, face_up)
	if face_up:
		var ink := HudStyle.RED if low else HudStyle.INK
		var digits := str(_in_magazine)
		HudStyle.text(_hud, HudStyle.number_font(), Vector2.ZERO, digits,
				54 if digits.length() < 3 else 40, ink, 0.5)
		for s in [-1.0, 1.0]:
			_hud.draw_set_transform(c, 0.03 + (PI if s > 0.0 else 0.0), Vector2(maxf(turn, 0.03), 1.0))
			HudStyle.suit(_hud, Vector2(-CARD.x * 0.5 + 14.0, -CARD.y * 0.5 + 16.0), 17.0, ink, low)
	_hud.draw_set_transform(Vector2.ZERO)

	var prompt := _prompt_text()
	if prompt != "":
		HudStyle.text(_hud, font, Vector2(corner.x - 26.0, corner.y - 160.0), prompt, 19,
				HudStyle.RED_BRIGHT if none_left and _in_magazine == 0 else HudStyle.CREAM, 1.0, 6)


func _prompt_text() -> String:
	if _reloading:
		return "Reloading..."
	if _in_magazine == 0 and _reserve == 0:
		return "No ammo: switch guns (1-3) or use the knife (V)"
	if _in_magazine <= LOW_AMMO and _reserve > 0:
		return "Press R to reload"
	return ""


func _on_ammo_changed(in_magazine: int, reserve: int, reloading: bool) -> void:
	if in_magazine > _in_magazine:
		_flip = 1.0
	_in_magazine = in_magazine
	_reserve = reserve
	_reloading = reloading
	_hud.queue_redraw()


func _on_weapon_changed(weapon: WeaponDef) -> void:
	var gun := weapon.display_name if weapon != null else ""
	if gun != _weapon_name:
		_flip = 1.0
	_weapon_name = gun
	_hud.queue_redraw()
