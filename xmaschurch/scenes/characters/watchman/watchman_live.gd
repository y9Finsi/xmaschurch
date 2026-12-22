extends MeshInstance3D

const Profile = preload("res://addons/sprite_rig/live/profile.gd")
@export var motion_profile: Profile = preload("res://scenes/characters/profiles/watchman.tres")

func _ready() -> void:
	if motion_profile:
		motion_profile.bind_paper(material_override)
