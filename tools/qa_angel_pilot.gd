extends "res://tools/qa_character_surface_motion.gd"
## Deterministic production F6 Atelier comparisons. All three columns use
## equal frame height and exactly the same camera and light fixtures.
const CASES := [[1,"demon"], [8,"standing"], [9,"crossed"], [10,"thinking"],
	[11,"hair"], [12,"seated"], [13,"cheek"]]
const MOVIE := ["demon","standing","seated"]
const PROPS := ["motion_profile","world_height","width_scale","billboard_mode","render_scale",
	"normal_strength","self_illumination","parallax_depth","camera_parallax","ground_shadow",
	"breath_speed","breath_depth","sway_amount"]
const PILOT_FINISH_PATH := "res://scenes/characters/angel/angel_pilot_finish.gdshader"
var _before := false
var figures: Dictionary = {}


func _instance(path: String) -> Node3D:
	var figure := super._instance(path)
	if not _before or OS.get_cmdline_user_args().has("pilot-highlight-ab") or not figure or path not in [ANGEL, SEATED]:
		return figure
	var snapshot := OS.get_environment("XMAS_ANGEL_PILOT_BASELINE")
	var before_name := "angel_3d.gd" if path == ANGEL else "angelessa_3d.gd"
	var replacement: Script = load(snapshot.path_join(before_name))
	if not replacement or not replacement.can_instantiate():
		_assert(false, "load preserved pre-pilot script")
		return figure
	var kept: Dictionary = {}
	for key in PROPS:
		kept[key] = figure.get(key)
	figure.set_script(replacement)
	for key in PROPS:
		figure.set(key, kept[key])
	return figure


func _run() -> void:
	seed(16248105)
	if _out == "":
		_out = "/tmp/xmas-angel-pilot-headless"
	DirAccess.make_dir_recursive_absolute(_out)
	floor_node.hide()
	var movie := OS.get_cmdline_user_args().has("pilot-movie")
	var skip_before := OS.get_cmdline_user_args().has("skip-angel-before") or not strict_native
	var only := OS.get_cmdline_user_args().has("pilot-smoke")
	for before in ([false] if skip_before else [true,false]):
		_before = before
		for c in CASES:
			var id: String = c[1]
			if (before and id not in MOVIE) or (not before and not skip_before and id == "demon"):
				continue
			if OS.get_cmdline_user_args().has("pilot-seated-contact") and id not in ["seated","cheek"]:
				continue
			if OS.get_cmdline_user_args().has("pilot-standing-contact") and id not in ["standing","crossed","thinking","hair"]:
				continue
			if only and id not in ["demon","standing","seated"]:
				continue
			seed(16248105)
			if not _select(c[0]):
				_assert(false,"Atelier failed to load "+id)
				continue
			var rig := _find_rig()
			rig.set_process(false)
			rig._rig.set_process(false)
			rig._rig._time = 0.
			rig._viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
			rig._live_material.set_shader_parameter("tint",Color.WHITE)
			# One identical frontal, orthographic camera in canvas units.
			# The seat's literal world-height and floor position are untouched.
			camera.projection = Camera3D.PROJECTION_ORTHOGONAL
			camera.size = rig.world_height*1.11
			var center := rig._mesh.global_position
			camera.global_position = center+Vector3(0,0,4)
			camera.look_at(center)
			_assert(rig._layers.originals.size()==rig._layers.proxies.size(),"paired layers "+id)
			if id != "demon" and not before:
				_check_pilot(rig,id)
				rig._layers.set_buffer_scale(1.)
			if id != "demon" and before and OS.get_cmdline_user_args().has("pilot-highlight-ab"):
				var shader_path := OS.get_environment("XMAS_ANGEL_PILOT_BASELINE").path_join("angel_pilot_finish.gdshader")
				var old_shader := Shader.new()
				old_shader.code = FileAccess.get_file_as_string(shader_path)
				_assert(not old_shader.code.is_empty(),"exact pre-highlight pilot shader")
				var parameters: Dictionary = {}
				for parameter in rig._live_material.shader.get_shader_uniform_list():
					parameters[parameter.name] = rig._live_material.get_shader_parameter(parameter.name)
				rig._live_material.shader = old_shader
				for key in parameters:
					if parameters[key] != null:
						rig._live_material.set_shader_parameter(key,parameters[key])
				rig._layers.set_buffer_scale(1.)
			rig._layers.request_update()
			rig._rig._apply_pose(0.0)
			await _wait_frames(4)
			var suffix := "before" if before else "after"
			if id == "demon":
				suffix = "ref"
			var marks: Array = []
			var n_total := 174 if not only else 30
			var gloss_ab := OS.get_cmdline_user_args().has("pilot-highlight-ab")
			if gloss_ab and before:
				n_total = 24
			var folder := _out.path_join("%s-%s" % [id,suffix])
			if movie and id in MOVIE:
				DirAccess.make_dir_recursive_absolute(folder)
			light_mode=1
			_update_lighting(0.0)
			for j in n_total:
				# Idle is uninterrupted; a single speech beat in the second
				# half preserves the same test timeline on both revisions.
				if id != "demon" and rig.has_method("set_mouth_open"):
					var voice := 0.0
					if j >= 97 and j <= 119:
						voice = .62*pow(sin(float(j-97)/22.0*PI),2.)*(.7+.3*sin(j*1.2))
					rig.call("set_mouth_open",voice)
				_step(rig,DT*j)
				marks.append(_marks(rig))
				if strict_native and j==12:
					for k in LIGHT_KEYS.size():
						light_mode=k
						_update_lighting(.40)
						await _frame(rig)
						_save(get_viewport().get_texture().get_image(),"%s-%s-%s.png" % [id,suffix,LIGHT_KEYS[k]])
						if gloss_ab and k in [0,1]:
							var old_size := camera.size
							var old_transform := camera.global_transform
							camera.size *= .49
							camera.global_position.y += rig.world_height*.245
							await _frame(rig)
							_save(get_viewport().get_texture().get_image(),"%s-%s-%s-close.png" % [id,suffix,LIGHT_KEYS[k]])
							camera.size = old_size
							camera.global_transform = old_transform
					light_mode=1
					_update_lighting(.40)
				if strict_native and gloss_ab and not before and id != "demon" and j in [40,87,93,110,156]:
					# Motion seam evidence at representative phases of the breath.
					var old_size := camera.size
					var old_transform := camera.global_transform
					camera.size *= .49
					camera.global_position.y += rig.world_height*.245
					await _frame(rig)
					_save(get_viewport().get_texture().get_image(),"%s-%s-motion-%03d-close.png" % [id,suffix,j])
					camera.size = old_size
					camera.global_transform = old_transform
					if j in [40,87,93,110]:
						_record_pilot_registration(rig,id,j)
				if not strict_native and OS.get_cmdline_user_args().has("pilot-seam-cpu") and id!="demon" and j in [40,110]:
					_record_pilot_registration(rig,id,j)
				if strict_native and movie and id in MOVIE and j%2==0:
					await _frame(rig)
					var image := get_viewport().get_texture().get_image()
					_assert(image.save_jpg(folder.path_join("%03d.jpg" % (j/2)),.94)==OK,"movie encode "+id)
			figures[id+"-"+suffix]={"marks":marks,"sampled_fps":30,"color":[rig._viewport.size.x,rig._viewport.size.y],
				"normal":[rig._layers.size.x,rig._layers.size.y],
				"shader":rig._live_material.shader.resource_path}
			print("ANGEL_PILOT ",id," ",suffix," ",rig._viewport.size," / ",rig._layers.size)
	var out := FileAccess.open(_out.path_join("pilot-metrics.json"),FileAccess.WRITE)
	if out:
		out.store_string(JSON.stringify({"cases":figures,"failures":failures}))
		out.close()
	print("ANGEL_PILOT_DONE ",figures.size()," checks failed: ",failures)
	get_tree().quit(0 if failures==0 else 1)


func _check_pilot(rig: SpriteRig3D, id: String) -> void:
	var mat := rig._live_material
	_assert(mat.shader.resource_path==PILOT_FINISH_PATH,"dedicated finish "+id)
	var style: Vector4 = mat.get_shader_parameter("live_style")
	_assert(is_equal_approx(style.x,1.44) and is_equal_approx(style.z,1.44) and
		is_equal_approx(float(mat.get_shader_parameter("relief_depth")),1.44),"three selected gains "+id)
	var canvas := rig.rig_def.canvas_size
	var map_path := rig.rig_def.composite_normal
	_assert(map_path.ends_with("/form.res"),"dedicated surface form "+id)
	var map: Texture2D = load(map_path)
	_assert(map != null and map.get_size()==Vector2(canvas)*2.,"registered two-density normal data "+id)
	for layer in rig.rig_def.layers:
		var b := rig._rig._bones.get(layer.key) as Node2D
		if b == null:
			_assert(false,"missing bone "+layer.key)
			continue
		var art := b.get_node("Sprite") as Sprite2D
		if layer.texture_path.is_empty():
			_assert(art.texture == null,"logical contact joint has no duplicate pigment "+id+"/"+layer.key)
			continue
		_assert(art.texture is PortableCompressedTexture2D and (art.texture.get_size()*art.scale).is_equal_approx(layer.content_size),"native crop pigment "+id+"/"+layer.key)
		_assert((art.offset*art.scale).is_equal_approx(layer.content_offset-layer.pivot),"unaltered logical crop position "+id+"/"+layer.key)

func _record_pilot_registration(rig: SpriteRig3D, id: String, frame: int) -> void:
	var prefix := "%s-seams-%03d" % [id,frame]
	if strict_native:
		_save(rig._viewport.get_texture().get_image(),prefix+"-ink.png")
		_save(rig._layers.get_texture().get_image(),prefix+"-slope.png")
	var transforms: Dictionary = {}
	var order: Array = []
	for layer in rig.rig_def.get_draw_order():
		if layer.texture_path.is_empty():
			continue
		var spr := (rig._rig._bones[layer.key] as Node2D).get_node("Sprite") as Sprite2D
		var rect := spr.get_rect()
		var tx_size := spr.texture.get_size()
		var o := spr.to_global(rect.position)
		var x := spr.to_global(rect.position + Vector2(rect.size.x/tx_size.x,0.))-o
		var y := spr.to_global(rect.position + Vector2(0.,rect.size.y/tx_size.y))-o
		transforms[layer.key]=[x.x,y.x,o.x,x.y,y.y,o.y]
		order.append(layer.key)
	var f := FileAccess.open(_out.path_join(prefix+".json"),FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"bones":transforms,"order":order}))
		f.close()
