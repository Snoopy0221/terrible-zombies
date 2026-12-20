extends CanvasLayer
## Ammo HUD, bottom-right: the current gun's name small on top, rounds in the
## magazine big, spare rounds small, and a prompt underneath (Reloading /
## Press R to reload / No ammo).
## Driven by Events.ammo_changed and Events.weapon_changed, which the player emits.

const LOW_AMMO := 2
const NORMAL_COLOR := Color(0.92, 0.92, 0.92)
const LOW_COLOR := Color(0.95, 0.65, 0.2)
const EMPTY_COLOR := Color(0.85, 0.15, 0.1)

var _magazine_label: Label
var _reserve_label: Label
var _prompt_label: Label
var _weapon_label: Label


func _ready() -> void:
	_magazine_label = _make_label(48, -220.0, -120.0, -44.0)
	_magazine_label.grow_horizontal = Control.GROW_DIRECTION_BEGIN  # 3-digit counts grow left, not into "/ reserve"
	_magazine_label.offset_right = -96.0
	_reserve_label = _make_label(22, -90.0, -96.0, -56.0)
	_reserve_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_reserve_label.offset_right = -20.0
	_prompt_label = _make_label(16, -260.0, -44.0, -16.0)
	_prompt_label.offset_right = -24.0
	_weapon_label = _make_label(18, -260.0, -148.0, -116.0)
	_weapon_label.offset_right = -24.0
	Events.ammo_changed.connect(_on_ammo_changed)
	Events.weapon_changed.connect(_on_weapon_changed)


func _make_label(size: int, left: float, top: float, bottom: float) -> Label:
	var label := Label.new()
	label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	label.offset_left = left
	label.offset_top = top
	label.offset_bottom = bottom
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", maxi(size / 8, 4))
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(label)
	return label


func _on_ammo_changed(in_magazine: int, reserve: int, reloading: bool) -> void:
	_magazine_label.text = str(in_magazine)
	_reserve_label.text = "/ ∞" if Config.unlimited_ammo else "/ %d" % reserve
	var color := NORMAL_COLOR
	if in_magazine == 0:
		color = EMPTY_COLOR
	elif in_magazine <= LOW_AMMO:
		color = LOW_COLOR
	_magazine_label.add_theme_color_override("font_color", color)
	_reserve_label.add_theme_color_override("font_color",
			EMPTY_COLOR if reserve == 0 else NORMAL_COLOR)

	if reloading:
		_prompt_label.text = "Reloading..."
	elif in_magazine == 0 and reserve == 0:
		_prompt_label.text = "No ammo: switch guns (1-3) or use the knife (V)"
	elif in_magazine <= LOW_AMMO and reserve > 0:
		_prompt_label.text = "Press R to reload"
	else:
		_prompt_label.text = ""
	_prompt_label.add_theme_color_override("font_color",
			EMPTY_COLOR if in_magazine == 0 and reserve == 0 else NORMAL_COLOR)


func _on_weapon_changed(weapon: WeaponDef) -> void:
	_weapon_label.text = weapon.display_name if weapon != null else ""
