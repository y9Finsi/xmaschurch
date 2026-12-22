@tool
class_name LivePaintingProfile
extends Resource

const ReliefLibraryType = preload("res://addons/sprite_rig/live/relief_library.gd")

@export_group("Motion")

## Coordinates in the original painting, normalized to its full canvas.
@export_range(0, 2) var gesture := 1.0
@export_range(0, 2) var transition := 1.0
@export_range(0.1, 2) var blink_rate := 1.0
@export var driver := "torso"
@export var center := Vector2(0.5, 0.32)
@export var radius := Vector2(0.20, 0.075)
@export_range(0, 2) var inertia := 0.45
@export_range(0, 2) var line := 0.55
@export_group("Light and surface")
@export var moving_normals := false
@export var layer_fields: ReliefLibraryType
@export_range(0, 2) var volume := 1.0
@export_range(0, 2) var bounce := 0.6
@export_range(0, 2) var relief := 0.65
@export_range(0, 2) var gaze := 1.0
@export_range(0, 2) var hair := 0.5
@export_range(0.1, 2) var tempo := 1.0
@export_range(0.1, 2) var breathing := 1.0
@export_range(0, 2) var parallax := 1.0
@export_range(0, 2) var rim := 0.55
@export_range(0, 2) var contact := 0.6
@export_range(0, 2) var highlights := 0.6
@export_range(0, 2) var cel := 0.5
@export var lod := true
@export var follow := true
@export var feet := false
@export_group("Anatomy")
@export var head_pivot := Vector2(.5,.17)
@export var hair_span := Vector2(.07,.21)
@export var join_zone := Vector4.ZERO
@export var join_pose := ""
@export var layer_depths: Dictionary = {}
@export var gaze_layer := ""
@export var left_eye := Vector2.ZERO
@export var right_eye := Vector2.ZERO
@export var eye_radius := Vector2(.043, .011)
@export_group("Story cues")
@export_range(0, 2) var echo := 0.0
@export_range(0, 2) var heat := 0.0
@export_range(0, 2) var glow := 0.0
@export_range(0, 2) var mood := 0.0
@export_range(0, 2) var stillness := 0.0
@export_range(0, 2) var weight := 0.0
@export_range(0, 2) var approach := 0.0
@export_range(0, 2) var curvature := 1.0
@export_range(0, 30) var cadence := 0
## Upper limit for the painted viewport. Camera facing still tracks each frame.
@export_range(0, 60) var paint_fps := 0

## Bind a single-sheet material once. Its shader advances the idle clock.
func bind_paper(material: ShaderMaterial) -> void:
	material.set_shader_parameter("live_motion",Vector4(0.,inertia*.002,0.,line))
	material.set_shader_parameter("live_zone",Vector4(center.x,center.y,radius.x,radius.y))
	material.set_shader_parameter("live_style",Vector4(rim,contact,highlights,cel))
	material.set_shader_parameter("sheet_relief",relief)
	material.set_shader_parameter("live_bounce",bounce)
