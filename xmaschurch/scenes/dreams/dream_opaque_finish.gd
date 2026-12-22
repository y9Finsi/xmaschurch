
extends RefCounted
## Dream-only opaque finishes. The legacy albedos/paint choices, geometry,
## collision shapes and narrative read targets are still the original ones.
const LOOK := preload("res://scenes/dreams/dream_opaque_finish.gdshader")
const WOOD := preload("res://assets/textures/dream_opaque/Wood058.png")
const PLASTER := preload("res://assets/textures/dream_opaque/Plaster001.png")
const WOOD_N := preload("res://assets/textures/psx_chapel_finish/oak_n.png")
const PLASTER_N := preload("res://assets/textures/dream_opaque/Plaster001_paired_gl.png")
const PAPER := preload("res://assets/textures/finish_library/paper.png")

static func painted_toy(block: Node3D) -> void:
	var parts := block.find_children("*","MeshInstance3D",true,false)
	if block is MeshInstance3D:
		parts.push_front(block)
	for piece: MeshInstance3D in parts:
		if not piece.mesh:
			continue
		for i in piece.mesh.get_surface_count():
			var base := piece.get_active_material(i) as BaseMaterial3D
			# Only these untreated solid source colors are eligible.
			if not base or base.albedo_texture or base.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
				continue
			var dressed := _surface(WOOD,base.albedo_color,Vector2(12.3,6.4),.085,.26,.82,.23)
			dressed.set_shader_parameter(&"grain_normal",WOOD_N)
			dressed.set_shader_parameter(&"relief",.18)
			dressed.set_shader_parameter(&"wear",.35)
			dressed.set_shader_parameter(&"exposed_fiber",Color("#9a7851"))
			piece.set_surface_override_material(i,dressed)


static func note_edge(tone: Color) -> ShaderMaterial:
	return _surface(PAPER,tone,Vector2(17.2,3.8),.64,.23,.98,.09)


static func aged_caulk() -> ShaderMaterial:
	var finish := _surface(PLASTER,Color("#8a8980"),Vector2(6.4,10.9),.169,.36,.96,.16)
	finish.set_shader_parameter(&"grain_normal",PLASTER_N)
	finish.set_shader_parameter(&"relief",.085)
	return finish


static func _surface(color: Texture2D, tint: Color, scale_hint: Vector2, mid: float,
		amount: float, matte: float, specular: float) -> ShaderMaterial:
	var finish := ShaderMaterial.new()
	finish.shader = LOOK
	finish.set_shader_parameter(&"grain_color",color)
	finish.set_shader_parameter(&"old_tint",tint)
	finish.set_shader_parameter(&"pitch",scale_hint)
	finish.set_shader_parameter(&"mid",mid)
	finish.set_shader_parameter(&"influence",amount)
	finish.set_shader_parameter(&"rough",matte)
	finish.set_shader_parameter(&"sheen",specular)
	return finish

