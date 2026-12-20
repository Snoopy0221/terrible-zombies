@tool
extends EditorPlugin
## Active Ragdoll toolkit.
##
## The scripts in scripts/ declare global `class_name` types — Subject, BloodSystem,
## Anatomy, Wound, HitZone, Weapon / RangedWeapon / MeleeWeapon / ExplosiveWeapon,
## Grenade — so they are usable project-wide whether or not this plugin is enabled, and
## Subject / BloodSystem can be added from the editor's Add-Node dialog by name. Enabling
## the plugin just lists the toolkit under Project > Plugins and keeps the files grouped
## for copying into other projects. See README.md for the full API.
##
## (We deliberately do NOT call add_custom_type() here: that would clash with the scripts'
## own class_name registrations.)

func _enter_tree() -> void:
	pass

func _exit_tree() -> void:
	pass
