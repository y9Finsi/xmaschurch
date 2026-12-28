extends "res://tools/character_atelier.gd"
## Real Atelier entry point with deterministic studio-only A/B switch.
## A/B uses identical bones, art, camera, scene exposure and paper phase;
## only joint coverage and the normal source differ.
const PROBES := [
	[42,"young_tea"], [37,"father_seat"], [38,"liza_seat"], [56,"girl_home"],
	[2,"demon_thinking"], [8,"angel_idle"], [9,"angel_crossed"], [12,"angelessa_lap"],
	[14,"cook"], [15,"cook_rear"], [16,"watchman"], [18,"parish_rear"], [19,"parish_front"],
]
const MOTION_PROBES := ["young_tea","liza_seat","demon_thinking","angel_idle","angelessa_lap","cook","watchman"]
const DT := 1.0/30.0
const LIGHT_KEYS := ["front","side","back","dim"]
const RIG_KEYS := ["torso","head","hair","arm_left","arm_right","legs","wing_l","wing_r","hair_back","foot","lap","upper","lantern"]
var failures: int
var samples: Dictionary = {}
var strict_native: bool

func _ready() -> void:
	# Bypass gallery autoplay, not its actor list, camera, material or controls.
	_capture = true
	_check = false
	var world_look := get_node_or_null("/root/WorldCameraLook")
	if world_look and world_look.get("_screen") is CanvasLayer:
		world_look.set_process(false)
		(world_look.get("_screen") as CanvasLayer).hide()
	_build_stage()
	_build_list()
	_build_ui()
	_left.hide()
	_record_ui.hide()
	strict_native = DisplayServer.get_name() != "headless"
	if strict_native and OS.get_cmdline_user_args().has("story-only-surface"):
		_run_story.call_deferred()
	else:
		_run.call_deferred()

func _assert(condition: bool, label: String) -> void:
	if not condition:
		failures += 1
		push_error("SURFACE_QA FAIL "+label)

func _find_rig() -> SpriteRig3D:
	if visual is SpriteRig3D:
		return visual
	if _tableau:
		return _tableau.get_node_or_null("RegisteredFamilyRig") as SpriteRig3D
	for id in ["CloseParishRig","CloseSpiritRig","Figure"]:
		var found := actor.find_child(id,true,false) as SpriteRig3D
		if found:
			return found
	return null

func _switch_paint(rig: SpriteRig3D, old: int, support: bool) -> void:
	for proxy in rig._layers.proxies:
		var mat := proxy.material as ShaderMaterial
		mat.set_shader_parameter("legacy_cut_relief",old)
	if rig._layers._coverage:
		rig._layers._coverage.visible = support
	if rig._layers._coverage_slope:
		rig._layers._coverage_slope.visible = support

func _frame(rig: SpriteRig3D) -> void:
	rig._viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	rig._layers.sync()
	rig._layers.render_target_update_mode = SubViewport.UPDATE_ONCE
	if strict_native:
		await RenderingServer.frame_post_draw
	# Parents are frozen; one extra actual frame settles render targets.
	await get_tree().process_frame
	if strict_native:
		await RenderingServer.frame_post_draw

func _save(image: Image, file: String) -> void:
	if image == null or image.is_empty():
		_assert(false,"empty image "+file)
	elif file.ends_with(".jpg"):
		_assert(image.save_jpg(_out.path_join(file),.96) == OK,"save "+file)
	else:
		_assert(image.save_png(_out.path_join(file)) == OK,"save "+file)

func _step(rig: SpriteRig3D, t: float) -> void:
	if _tableau and _tableau.has_method("_process"):
		_tableau.call("_process",DT)
	if rig._rig.get("external_time") != null and actor is CharacterSprite:
		# The adapter supplies the authored clock externally. A fixed-step
		# sample must advance that same clock (not bake a static outfit).
		rig._rig.set("external_time",t)
	clock = t
	cue_clock = t
	_drive_cue(t)
	rig._rig.playing = true
	rig._rig._apply_pose(DT)
	rig._update_live(DT)

func _record_young_registration(rig: SpriteRig3D) -> void:
	var transforms: Dictionary = {}
	for id in ["torso","arm_left","arm_right","legs"]:
		var joint := rig._rig._bones.get(id) as Node2D
		if not joint:
			continue
		var spr := joint.get_node("Sprite") as Sprite2D
		var tint_rect := spr.get_rect()
		var tex_size := spr.texture.get_size()
		var o := spr.to_global(tint_rect.position)
		var x := spr.to_global(tint_rect.position+Vector2(tint_rect.size.x/tex_size.x,0.))-o
		var y := spr.to_global(tint_rect.position+Vector2(0.,tint_rect.size.y/tex_size.y))-o
		transforms[id]={"asset":rig.rig_def.get_layer(id).effective_texture_path(),
			"transform":[x.x,y.x,o.x,x.y,y.y,o.y]}
	var m := FileAccess.open(_out.path_join("young_tea-registration.json"),FileAccess.WRITE)
	if m:
		m.store_string(JSON.stringify(transforms))
		m.close()

func _marks(rig: SpriteRig3D) -> Dictionary:
	var o: Dictionary = {}
	var n: Vector2 = Vector2(rig._viewport.size)
	for id in RIG_KEYS:
		var piece := rig._rig._bones.get(id) as Node2D
		var art := rig.rig_def.get_layer(id)
		if not piece or not art:
			continue
		var center: Vector2
		if art.content_size.length_squared() > .001:
			center = art.content_offset + art.content_size*.5-art.pivot
		else:
			var canvas_height := float(rig.rig_def.canvas_size.y)
			center = Vector2(canvas_height*.055 if id in ["head","hair"] else 0.,canvas_height*.06)
		var pin := piece.global_position/n
		var cue := piece.to_global(center)/n
		o[id] = [pin.x,pin.y,cue.x,cue.y,rad_to_deg(piece.global_rotation)]
	return o

func _run() -> void:
	seed(16248105)
	if _out == "":
		_out = "/tmp/xmas-character-qa-headless"
	DirAccess.make_dir_recursive_absolute(_out)
	for probe in PROBES:
		var label: String = probe[1]
		if not _select(probe[0]):
			_assert(false,"atelier select "+label)
			continue
		await _wait_frames(10)
		var rig := _find_rig()
		if not rig or not rig._layers:
			_assert(false,"live stack "+label)
			continue
		var painted_count := 0
		for layer in rig.rig_def.layers:
			if not layer.texture_path.is_empty():
				painted_count += 1
		_assert(rig._layers.proxies.size() == painted_count,"registered painted proxies "+label)
		var reference_demon := label == "demon_thinking"
		var gain: Vector4 = rig._live_material.get_shader_parameter("live_style")
		var expected_light_gain := 1.44
		if reference_demon:
			var distance := rig.to_local(get_viewport().get_camera_3d().global_position).length()
			expected_light_gain *= 1.0 - smoothstep(4.0,12.0,distance)
			for proxy in rig._layers.proxies:
				_assert(int((proxy.material as ShaderMaterial).get_shader_parameter("legacy_cut_relief")) == 1,"Demoness retains the authored normal mix")
		_assert(is_equal_approx(gain.x,expected_light_gain) and is_equal_approx(gain.z,expected_light_gain)
			and is_equal_approx(float(rig._live_material.get_shader_parameter("relief_depth")),1.44),"three gains "+label)
		if _tableau:
			_tableau.set_process(false)
		rig.set_process(false)
		rig._rig.set_process(false)
		rig.adaptive_paint_resolution = false
		rig._rig._time = 0.0
		_action()
		for j in 17:
			_step(rig,DT*j)
		if strict_native:
			for i in LIGHT_KEYS.size():
				light_mode = i
				_update_lighting(.56)
				for variant in [1,0]:
					_switch_paint(rig,variant,variant==0)
					await _frame(rig)
					_save(get_viewport().get_texture().get_image(),"%s-%s-%s.png" % [label,LIGHT_KEYS[i],"old" if variant==1 else "new"])
			if label == "young_tea":
				_record_young_registration(rig)
				light_mode = 1
				_update_lighting(.56)
				for q in [[1,false,"old"],[0,false,"normal_fix"],[2,false,"old_fine_only"],[3,false,"old_hull_only"],[0,true,"new"]]:
					_switch_paint(rig,q[0],q[1])
					await _frame(rig)
					_save(get_viewport().get_texture().get_image(),"young_tea-bisect-%s.png" % q[2])
					_save(rig._viewport.get_texture().get_image(),"young_tea-ink-%s.png" % q[2])
					_save(rig._layers.get_texture().get_image(),"young_tea-slope-%s.png" % q[2])
		if strict_native and label == "demon_thinking":
			# One actor, three real delivery paths. Keep light, pose, gain
			# and source texture identical while verifying single-card fallbacks.
			_switch_paint(rig,1,true)
			var mat := rig._live_material
			var orig_map: bool = bool(mat.get_shader_parameter("use_relief_map"))
			light_mode = 1
			_update_lighting(.56)
			for kind in ["stack","silhouette","canonical","low"]:
				mat.set_shader_parameter("use_stack",kind in ["stack","low"])
				mat.set_shader_parameter("use_relief_map",kind != "silhouette" and orig_map)
				RenderingServer.global_shader_parameter_set(&"xmas_character_lite",kind=="low")
				await _frame(rig)
				_save(get_viewport().get_texture().get_image(),"demon-normal-path-%s.png" % kind)
			mat.set_shader_parameter("use_stack",true)
			mat.set_shader_parameter("use_relief_map",orig_map)
			RenderingServer.global_shader_parameter_set(&"xmas_character_lite",false)
		var motion: Array = []
		light_mode = 0
		_update_lighting(.56)
		for j in 96:
			_step(rig,DT*j)
			motion.append(_marks(rig))
			if strict_native and label in MOTION_PROBES and j%2==0 and j<60:
				for variant in [1,0]:
					_switch_paint(rig,variant,variant==0)
					await _frame(rig)
					_save(get_viewport().get_texture().get_image(),"%s-motion-%s-%03d.jpg" % [label, "old" if variant==1 else "new", j/2])
		_switch_paint(rig,1 if reference_demon else 0,true)
		var source := Vector2(rig.rig_def.canvas_size)
		samples[label]={"canvas":[source.x,source.y],"viewport":[rig._viewport.size.x,rig._viewport.size.y],
			"surface_buffer":[rig._layers.size.x,rig._layers.size.y],"samples":motion}
		print("SURFACE_QA CASE ",label," pose frames=",motion.size()," color=",rig._viewport.size," normals=",rig._layers.size)
	if strict_native:
		# External work across teams can share this one guarded Metal session.
		var hook := OS.get_environment("XMAS_CHARACTER_QA_HOOK")
		if not hook.is_empty() and ResourceLoader.exists(hook):
			var hook_pass: bool = await load(hook).new().verify(self,_out)
			_assert(hook_pass,"all six Angel/Angelessa original live poses")
	var out := FileAccess.open(_out.path_join("surface-motion.json"),FileAccess.WRITE)
	if out:
		out.store_string(JSON.stringify({"fps":30,"failures":failures,"data":samples}))
		out.close()
	print("SURFACE_QA_DONE cases=%d failures=%d" % [samples.size(),failures])
	if strict_native and OS.get_cmdline_user_args().has("with-story"):
		await _run_story()
	else:
		get_tree().quit(0 if failures==0 else 1)

func _run_story() -> void:
	if is_instance_valid(actor):
		remove_child(actor)
		actor.queue_free()
	camera.current = false
	var world_look := get_node_or_null("/root/WorldCameraLook")
	if world_look and world_look.get("_screen") is CanvasLayer:
		world_look.set_process(true)
		(world_look.get("_screen") as CanvasLayer).show()
	for fixture in [key,fill,rim_light,floor_node]:
		fixture.hide()
	for child in get_children():
		if child is WorldEnvironment:
			remove_child(child)
			child.queue_free()
	var staging = load("res://tools/qa_character_acting.gd").new()
	staging.external_runner = true
	staging.capture_folder = _out.path_join("bus")
	add_child(staging)
	await staging._dream()
	_assert(staging.failures == 0,"actual seated hybrid Bus Stop")
	staging.queue_free()
	# This final fixture owns its own exit code and full story camera.
	# Keep studio/bus status archived separately; don't silently replace it.
	print("SURFACE_QA_INTEGRATED_DONE failures=",failures)
	var tree := get_tree()
	var story := (load("res://tools/dream1_rework_probe.tscn") as PackedScene).instantiate()
	tree.root.add_child(story)
	tree.current_scene = story
