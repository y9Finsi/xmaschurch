extends SceneTree
## In-game resources, in the actual Atelier entry point. No screenshot capture.
## Run: godot --headless --path . --script tools/qa_character_render_diagnostics.gd
const ATELIER := preload("res://tools/character_atelier.tscn")
const INPUTS := [&"tint",&"art",&"live_albedo",&"stack",&"surface_masks",&"paper_normal",
	&"accessory_inverse_x",&"head_material_u",&"mirror_painting",&"live_motion"]
var failed := 0
var checks := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, key: String) -> void:
	checks+=1
	if not ok:
		failed+=1
		push_error("CHARACTER_RENDER_DIAGNOSTICS "+key)

func _frames(n: int) -> void:
	for i in n:
		await process_frame

func _run() -> void:
	var atelier := ATELIER.instantiate()
	# Use the same interactive entry point, selecting cases explicitly below.
	atelier._check=false
	atelier._capture=false
	root.add_child(atelier)
	await _frames(3)
	var diagnostics = atelier._diagnostics
	for path: String in diagnostics.PATHS:
		var variant: Shader=diagnostics.build(load(path))
		_check(variant!=null,"variant "+path)
		if variant:
			_check(variant.get_shader_uniform_list(false).any(func(p: Dictionary) -> bool: return p.name=="atelier_debug"),
				"shader language reflection "+path)
	var kinds := {}
	for i in atelier.entries.size():
		var e: Dictionary = atelier.entries[i]
		var kind: String=e.kind
		if kind not in ["standing","seated","ensemble","packed","parish","snow","spirit","window"]:
			continue
		var site_id: String=kind if kind!="packed" else str(e.data)
		if kinds.has(site_id):
			continue
		kinds[site_id]=true
		_check(atelier._select(i),"atelier selection "+site_id)
		await _frames(10)
		for mode in range(1,diagnostics.MODES.size()):
			var surfaces: Array[GeometryInstance3D]=[]
			diagnostics._collect(atelier.actor,surfaces)
			var original: Array[ShaderMaterial]=[]
			var shader_ids: Array[int]=[]
			for mesh: GeometryInstance3D in surfaces:
				var material := mesh.material_override as ShaderMaterial
				original.append(material)
				shader_ids.append(material.shader.get_instance_id())
			var process_mode: int=atelier.actor.process_mode
			atelier._diagnostic(mode)
			for item: Dictionary in diagnostics._active:
				var mesh := item.geometry.get_ref() as GeometryInstance3D
				var source := item.material as ShaderMaterial
				var target := mesh.material_override as ShaderMaterial
				_check(source!=target and target.get_shader_parameter(&"atelier_debug")==mode,"private instance "+site_id)
				for name in INPUTS:
					_check(target.get_shader_parameter(name)==source.get_shader_parameter(name),"copied "+str(name)+" "+site_id)
			atelier._diagnostic(0)
			for j in surfaces.size():
				var current := surfaces[j].material_override as ShaderMaterial
				_check(current==original[j] and current.shader.get_instance_id()==shader_ids[j],"original restored "+site_id)
			_check(atelier.actor.process_mode==process_mode and diagnostics._active.is_empty(),"no state left "+site_id)
	atelier.queue_free()
	await _frames(2)
	print("CHARACTER_RENDER_DIAGNOSTICS_RESULT checks=",checks," failed=",failed," routes=",kinds.size())
	quit(int(failed>0))
