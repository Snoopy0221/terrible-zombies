class_name HitZone
extends RefCounted
## Body regions a hit can land in: head, neck, chest, abdomen, limbs.

enum Zone { HEAD, NECK, CHEST, ABDOMEN, ARM_L, ARM_R, LEG_L, LEG_R, PELVIS }

## Lethality + anatomy weighting per zone, from the vitals model.
## bleed: base mL/s for a moderate wound. artery: chance a hit opens a major vessel.
## toughness: resistance to penetration (bone-heavy zones are higher).
const DATA := {
	Zone.HEAD:    {"bleed": 55.0, "artery": 0.35, "toughness": 1.6, "brain": true,  "airway": 0.0, "cord": false},
	Zone.NECK:    {"bleed": 90.0, "artery": 0.80, "toughness": 0.5, "brain": false, "airway": 0.9, "cord": true},
	Zone.CHEST:   {"bleed": 70.0, "artery": 0.50, "toughness": 1.2, "brain": false, "airway": 0.3, "cord": false},
	Zone.ABDOMEN: {"bleed": 45.0, "artery": 0.30, "toughness": 0.6, "brain": false, "airway": 0.0, "cord": false},
	Zone.ARM_L:   {"bleed": 30.0, "artery": 0.20, "toughness": 0.8, "brain": false, "airway": 0.0, "cord": false},
	Zone.ARM_R:   {"bleed": 30.0, "artery": 0.20, "toughness": 0.8, "brain": false, "airway": 0.0, "cord": false},
	Zone.LEG_L:   {"bleed": 40.0, "artery": 0.35, "toughness": 1.0, "brain": false, "airway": 0.0, "cord": false},
	Zone.LEG_R:   {"bleed": 40.0, "artery": 0.35, "toughness": 1.0, "brain": false, "airway": 0.0, "cord": false},
	Zone.PELVIS:  {"bleed": 50.0, "artery": 0.40, "toughness": 1.1, "brain": false, "airway": 0.0, "cord": false},
}

static func zone_name(z: int) -> String:
	return Zone.keys()[z]

static func info(z: int) -> Dictionary:
	return DATA.get(z, DATA[Zone.CHEST])
