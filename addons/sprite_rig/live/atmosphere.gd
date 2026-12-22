@tool
extends Node3D

## No screen copy or silhouette viewport updates outside an active cue.
var history: SubViewport
var echo: MeshInstance3D
var heat: MeshInstance3D
var refresh := 0.0

func plate(shader: Shader, dimensions: Vector2) -> MeshInstance3D:
	var card := MeshInstance3D.new()
	var mesh := QuadMesh.new()
	mesh.size = dimensions
	card.mesh = mesh
	card.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.render_priority = -2
	card.material_override = mat
	card.hide()
	add_child(card)
	return card

func setup(source: SubViewport) -> void:
	history = SubViewport.new()
	history.transparent_bg = true
	history.disable_3d = true
	history.size = source.size / 4
	history.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(history)
	var sheet := Sprite2D.new()
	sheet.texture = source.get_texture()
	sheet.centered = false
	sheet.scale = Vector2(history.size)/Vector2(source.size)
	history.add_child(sheet)
	echo = plate(preload("res://addons/sprite_rig/live/echo.gdshader"),Vector2.ONE)
	echo.material_override.set_shader_parameter("history",history.get_texture())
	heat = plate(preload("res://addons/sprite_rig/live/heat.gdshader"),Vector2.ONE)

func update_cue(dt: float, height: float, width: float, angle: float, time: float, haze: float, shade: float) -> void:
	rotation.y = angle
	heat.visible = haze > .015
	echo.visible = shade > .015
	if heat.visible:
		heat.position = Vector3(0,height*.977,-height*.085)
		heat.scale = Vector3(width*.83,height*.24,1)
		heat.material_override.set_shader_parameter("clock",time)
		heat.material_override.set_shader_parameter("energy",haze)
	if echo.visible:
		refresh -= dt
		if refresh <= 0.0:
			history.render_target_update_mode = SubViewport.UPDATE_ONCE
			refresh = .17
		echo.position = Vector3(width*(.17+.05*sin(time*2.)),height*.49,-height*.13)
		echo.scale = Vector3(width,height,1)
		echo.rotation.z = .045*sin(time*1.61)
		echo.material_override.set_shader_parameter("strength",minf(.55,.34*shade))
	else:
		refresh = 0.0
