extends Node3D

const FINISH := preload("res://scenes/living_wing/rectory_finish.gd")
const BEDROOM_SURFACES := preload("res://scenes/living_wing/bedroom_surface_finish.gd")
const HALL_SURFACES := preload("res://scenes/living_wing/hallway_surface_finish.gd")

const COMPRESSOR := preload("res://assets/audio/story_a/kitchen_fridge_loop.ogg")


func _ready() -> void:
	for path: String in ["Спальня/Обстановка", "Спальня/Кровать/BedModel", "Кухня/Рабочая зона"]:
		FINISH.apply(get_node(path))
	BEDROOM_SURFACES.apply($Спальня)
	HALL_SURFACES.apply(self)
	FINISH.soften_appliance($"Кухня/Рабочая зона")
	FINISH.dress_small_niches(self)
	FINISH.dress_joinery(self)
	_range_room_details()
	var audio: AudioStreamPlayer3D = $"Кухня/Холодильник/Компрессор"
	var loop_stream := COMPRESSOR.duplicate() as AudioStreamOggVorbis
	loop_stream.loop = true
	audio.stream = loop_stream
	audio.play()


# Rectory interior dressing sits within the church's opaque structural shell.
# Keep all furnishing geometry at usable window/roof distances. Only their
# drawing is skipped far outside the grounds; bodies, lights, openings,
# hand-off nodes and interact prompts do not participate in this range.
func _range_room_details() -> void:
	for path: String in ["Спальня", "Кухня", "Кабинет"]:
		for node in get_node(path).find_children("*", "MeshInstance3D", true, false):
			var detail := node as MeshInstance3D
			if detail.mesh and detail.visibility_range_end == 0.0:
				detail.visibility_range_end = 54.0
				detail.visibility_range_end_margin = 6.0
