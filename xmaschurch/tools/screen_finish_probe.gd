extends Node
## Renderer test: black preservation, dark detail and HUD draw order.
const FINISH := preload("res://assets/shaders/vhs.gdshader")


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		get_tree().quit(2)
		return
	call_deferred("_run")


func _run() -> void:
	var plate := CanvasLayer.new()
	plate.layer = 0
	add_child(plate)
	var black := _patch(plate, 0, 1, Color.BLACK)
	_patch(plate, .33, .66, Color(.035, .035, .035))
	_patch(plate, .66, 1, Color(.50, .50, .50))
	var effect := CanvasLayer.new()
	effect.layer = 1
	add_child(effect)
	var filter := _patch(effect, 0, 1, Color.WHITE)
	var mat := ShaderMaterial.new()
	mat.shader = FINISH
	mat.set_shader_parameter("church_palette", true)
	filter.material = mat
	var top := CanvasLayer.new()
	top.layer = 2
	add_child(top)
	var hud := _patch(top, .44, .56, Color(0, 1, .25))
	hud.anchor_top = .08
	hud.anchor_bottom = .16
	var failures := 0
	for danger: float in [0.0, 1.0]:
		mat.set_shader_parameter("grain_amount", lerpf(.04, .20, danger))
		mat.set_shader_parameter("chromatic_aberration", lerpf(.0018, .0108, danger))
		for i in 8:
			await RenderingServer.frame_post_draw
		var frame := get_viewport().get_texture().get_image()
		var width := frame.get_width()
		var height := frame.get_height()
		var black_pixel := frame.get_pixel(roundi(width * .17), roundi(height * .51))
		var dim_pixel := frame.get_pixel(roundi(width * .50), roundi(height * .51))
		var hud_pixel := frame.get_pixel(roundi(width * .50), roundi(height * .12))
		failures += int(maxf(black_pixel.r, maxf(black_pixel.g, black_pixel.b)) > .004)
		failures += int(dim_pixel.r < .012 or dim_pixel.r > .09)
		failures += int(hud_pixel.g < .99 or hud_pixel.r > .004 or absf(hud_pixel.b - .25) > .012)
		print("SCREEN_FINISH danger=", danger, " black=", black_pixel, " dark=", dim_pixel, " hud=", hud_pixel)
	black.queue_free()
	print("SCREEN_FINISH_RESULT checks=6 fails=", failures)
	get_tree().quit(1 if failures else 0)


func _patch(layer: CanvasLayer, left: float, right: float, color: Color) -> ColorRect:
	var rect := ColorRect.new()
	layer.add_child(rect)
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rect.anchor_left = left
	rect.anchor_right = right
	rect.color = color
	return rect
