class_name Wound
extends RefCounted
## One injury: where it is, how bad, and how fast it bleeds.

enum Kind { GUNSHOT, STAB, BLUNT, CUT, FRAG, BLAST }

var kind: int = Kind.GUNSHOT
var zone: int = HitZone.Zone.CHEST
var position: Vector3          ## world point of the wound at the moment it was inflicted
var part: String = ""          ## body segment it sits on (so it can be tracked as it moves)
var local_pos: Vector3        ## wound spot in that body's local space (live world via to_global)
var severity: float = 1.0      ## 0..~3, scales bleeding and sever progress
var bleed_rate: float = 0.0    ## mL/s currently draining
var is_artery: bool = false
var is_fracture: bool = false
var is_open: bool = true       ## a plugged (e.g. embedded blade) wound bleeds less
var age: float = 0.0           ## seconds since inflicted

func _init(_kind := Kind.GUNSHOT, _zone := HitZone.Zone.CHEST, _pos := Vector3.ZERO) -> void:
	kind = _kind
	zone = _zone
	position = _pos

## Bleeders slow as they clot; arteries barely clot.
func tick(delta: float) -> float:
	age += delta
	if not is_open:
		return 0.0
	var clot := 1.0 if is_artery else maxf(0.25, 1.0 - age * 0.02)
	return bleed_rate * clot * delta
