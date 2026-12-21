class_name PerkCard
extends RefCounted
## The perks as playing cards: each is the ace of its own suit, with its emblem
## (assets/ui/perks/<id>.svg) in the middle. The HUD and the signs in the map
## both draw their cards here.

const PERKS := {
	&"full_house": {"name": "FULL HOUSE", "effect": "Extra health", "suit": "heart",
			"ink": Color("a3161b"), "felt": Color("3d0a0e"), "glow": Color("ff5a50")},
	&"quick_deal": {"name": "QUICK DEAL", "effect": "Faster reload", "suit": "spade",
			"ink": Color("174f94"), "felt": Color("0c2344"), "glow": Color("5fb0ff")},
	&"rebuy": {"name": "REBUY", "effect": "Get back up when you go down", "suit": "club",
			"ink": Color("126239"), "felt": Color("08291a"), "glow": Color("43d183")},
	&"loaded_dice": {"name": "LOADED DICE", "effect": "Extra damage", "suit": "diamond",
			"ink": Color("6d2a9c"), "felt": Color("260d39"), "glow": Color("b86cf0")},
}
const ASPECT := 82.0 / 112.0      ## width / height, as the ammo card

static var _emblems := {}         # id -> texture


## The face of a perk's card, `height` pixels tall, centred on `at`. `turn` is
## how much of its width shows while it flips (1 = flat on, 0 = edge on).
static func draw_face(ci: CanvasItem, id: StringName, at: Vector2, height: float, turn := 1.0) -> void:
	var perk: Dictionary = PERKS[id]
	var u := height / 112.0
	var squash := Vector2(maxf(turn, 0.03), 1.0)
	var size := Vector2(height * ASPECT, height)
	ci.draw_set_transform(at, 0.0, squash)

	var paper := StyleBoxFlat.new()
	paper.bg_color = HudStyle.PAPER
	paper.border_color = HudStyle.GOLD_DARK
	paper.set_border_width_all(maxi(roundi(u), 1))
	paper.set_corner_radius_all(roundi(7.0 * u))
	paper.shadow_color = Color(0, 0, 0, 0.4)
	paper.shadow_size = roundi(4.0 * u)
	ci.draw_style_box(paper, Rect2(-size * 0.5, size))

	var window := StyleBoxFlat.new()
	window.bg_color = perk.felt
	window.border_color = HudStyle.GOLD
	window.set_border_width_all(maxi(roundi(1.5 * u), 1))
	window.set_corner_radius_all(roundi(4.0 * u))
	ci.draw_style_box(window, Rect2(-35.0 * u, -35.0 * u, 70.0 * u, 70.0 * u))
	ci.draw_texture_rect(emblem(id), Rect2(-32.0 * u, -32.0 * u, 64.0 * u, 64.0 * u), false)

	# The ace and its suit, top left and upside down bottom right.
	for angle in [0.0, PI]:
		ci.draw_set_transform_matrix(Transform2D(0.0, squash, 0.0, at) * Transform2D(angle, Vector2.ZERO))
		HudStyle.text(ci, HudStyle.number_font(), Vector2(-28.0, -44.5) * u, "A", roundi(19.0 * u),
				perk.ink, 0.5)
		_suit(ci, perk.suit, Vector2(-13.0, -44.5) * u, 13.0 * u, perk.ink)
	ci.draw_set_transform(Vector2.ZERO)


## The back of a card, the same for every perk.
static func draw_back(ci: CanvasItem, at: Vector2, height: float, turn := 1.0) -> void:
	var s := height / 112.0
	ci.draw_set_transform(at, 0.0, Vector2(maxf(turn, 0.03) * s, s))
	HudStyle.card(ci, Vector2(112.0 * ASPECT, 112.0), false)
	ci.draw_set_transform(Vector2.ZERO)


static func emblem(id: StringName) -> Texture2D:
	if not _emblems.has(id):   # kept: drawing doesn't hold on to the texture
		_emblems[id] = load("res://assets/ui/perks/%s.svg" % id)
	return _emblems[id]


static func _suit(ci: CanvasItem, suit: String, at: Vector2, s: float, color: Color) -> void:
	match suit:
		"heart":
			HudStyle.heart(ci, at, s, color)
		"club":
			HudStyle.club(ci, at, s, color)
		_:
			HudStyle.suit(ci, at, s, color, suit == "diamond")
