@tool
class_name LivePaintingProfile
extends Resource

const ReliefLibraryType = preload("res://addons/sprite_rig/live/relief_library.gd")

# Global authored finish standard for every character, independent of LOD.
const SURFACE_GAIN := 1.44
const LINE_NEAR := .80
const LINE_FAR := .32

func unified_style(detail := 1.0) -> Vector4:
	return Vector4(SURFACE_GAIN, contact * detail, SURFACE_GAIN, cel * detail)

func unified_line(detail := 1.0) -> float:
	return maxf(LINE_FAR, maxf(LINE_NEAR, line) * detail)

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
## Registered cutwork has a single continuous depth plate. It is still
## sampled in each bone's local coordinates, never pasted on at 3D finish.
@export var continuous_relief := false
## Same original paint in a narrow, eroded interior band behind joined
## parts. No outside contour, shadow, opacity change or second 3D pass.
@export var repair_join_coverage := false
@export var layer_fields: ReliefLibraryType
## Optional matching full-canvas normal for a low-cost authored card.
@export var sheet_normal: Texture2D
@export_file("*.png") var sheet_normal_source_path := ""
@export_range(0, 2) var volume := 1.0
@export_range(0, 2) var bounce := 0.6
@export_range(0, 2) var relief := SURFACE_GAIN
@export_range(0, 2) var gaze := 1.0
@export_range(0, 2) var hair := 0.5
@export_range(0.1, 2) var tempo := 1.0
@export_range(0.1, 2) var breathing := 1.0
@export_range(0, 2) var parallax := 1.0
@export_range(0, 2) var rim := SURFACE_GAIN
@export_range(0, 2) var contact := 0.6
@export_range(0, 2) var highlights := SURFACE_GAIN
@export_range(0, 2) var cel := 0.5
## Zero keeps the original light path. Controls are local to this pose.
@export_group("Pigment response")
@export_range(0, 2) var pigment_detail := 0.0
@export_range(14, 80) var lock_exponent := 44.0
@export_range(0, 1) var peak_scale := .94
@export_range(0, 1) var bright_trim := .24

func bind_pigment(material: ShaderMaterial) -> void:
	material.set_shader_parameter("pigment_response",Vector4(pigment_detail,lock_exponent,peak_scale,bright_trim))

@export_group("Playback")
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
	material.set_shader_parameter("live_motion",Vector4(0.,inertia*.002,0.,unified_line()))
	material.set_shader_parameter("live_zone",Vector4(center.x,center.y,radius.x,radius.y))
	material.set_shader_parameter("live_style",unified_style())
	material.set_shader_parameter("sheet_relief",SURFACE_GAIN)
	material.set_shader_parameter("live_bounce",bounce)
