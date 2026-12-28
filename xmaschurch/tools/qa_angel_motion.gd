extends RefCounted
## Inspect the real production actors through the character atelier. No input
## simulation or GPU/window is needed for bone metrics; the already guarded
## Metal process can optionally append stable-camera rendered frames.
const POSES := ["idle","crossed","thinking","hair_touch","opening","cheek"]
const MOTION_KEYS := ["torso","head","arm_left","arm_right","hair","hair_back","hair_far","hair_side","wing_l","wing_r","legs","foot"]
var failed := 0
var checks := 0
var index := 0
var capture_folder := ""
var chapters: Array[Dictionary] = []

func _ok(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		print("ANGEL_MOTION PASS ",label)
	else:
		failed += 1
		push_error("ANGEL_MOTION FAIL "+label)

func _key_point(rig: SpriteRig,key: String) -> Vector2:
	var layer := rig.rig_def.get_layer(key)
	var joint := rig._bones[key] as Node2D
	# Sample the moving visible distal portion, not the hinge. Convert back
	# out of the color viewport scale for like-for-like height percentages.
	var fraction := Vector2(.51,.68)
	if key == "wing_l" or key == "wing_r":
		fraction = Vector2(.43 if key == "wing_l" else .62,.82)
	elif key == "torso" and layer.packed_texture_path.contains("/angelessa_direct/"):
		fraction.y = .26  # chest excursion; the actual lower waist is intentionally pinned
	elif key == "foot":
		fraction = Vector2(.49,.86)
	elif key == "arm_left" or key == "arm_right":
		fraction.y = .27 if rig.rig_def.id.begins_with("angelessa_") else .77
	var anchor := layer.content_offset + layer.content_size * fraction
	if key == "torso" and layer.packed_texture_path.contains("/angelessa_direct/"):
		# Whole dress and torso share the authored cel. Measure the actual
		# chest above the pinned knee/hand, not a fraction at their anchor.
		if rig.rig_def.id == "angelessa_opening_seated":
			anchor = Vector2(320, 300)
		elif rig.rig_def.id == "angelessa_seated":
			anchor = Vector2(345, 300)
	return rig.to_local(joint.to_global(anchor - layer.pivot))

func _take(atelier: Node) -> void:
	if capture_folder.is_empty():
		return
	await RenderingServer.frame_post_draw
	var frame := atelier.get_viewport().get_texture().get_image()
	if not frame or frame.is_empty() or frame.save_jpg(capture_folder.path_join("%06d.jpg"%index),.91) != OK:
		_ok(false,"save guarded native moving frame "+str(index))
	index += 1

func _frames(tree: SceneTree,n: int) -> void:
	for i in range(n):
		await tree.process_frame

func verify(atelier: Node, output := "") -> bool:
	var tree := atelier.get_tree()
	if not output.is_empty() and DisplayServer.get_name() != "headless":
		capture_folder=output.path_join("angel-motion")
		DirAccess.make_dir_recursive_absolute(capture_folder)
	var entries: Array = atelier.get("entries")
	var previous: int = atelier.get("selected")
	var reports := {}
	for p_i in range(POSES.size()):
		var key: String = POSES[p_i]
		var at := entries.find_custom(func(e: Dictionary) -> bool:
			return (e.kind == "standing" and e.data == key) or (e.kind == "seated" and ((key == "opening" and e.data) or (key == "cheek" and not e.data))))
		var opened := at >= 0 and bool(atelier.call("_select",at))
		_ok(opened,"atelier opens "+key)
		if not opened:
			continue
		var actor := atelier.get("visual") as SpriteRig3D
		var rig := actor.get_rig()
		await _frames(tree,10)
		var stage_anchor := actor.global_transform
		var legs := (rig._bones["legs"] as Node2D).transform
		var lap := (rig._bones.get("lap") as Node2D)
		var lap_initial := lap.transform if lap else Transform2D.IDENTITY
		var aabb := {}
		var low_lip := 1.0
		var high_lip := 0.0
		var now := 0.0
		var next_capture := .27
		var start_capture := index
		var role := "head" if key in ["opening","cheek"] or rig.rig_def.get_layer("mouth").texture_path.is_empty() else "mouth"
		var lip := (rig._bones[role] as Node2D).get_node("Sprite") as Sprite2D
		var anchor_ok := true
		var proxy_checks := [0,0,Transform2D.IDENTITY]
		var native := DisplayServer.get_name() != "headless"
		var check_proxy := func() -> void:
			if actor._layers == null or actor._viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED:
				return
			var normals := actor._layers
			var j := normals.originals.find((rig._bones["wing_l"] as Node2D).get_node("Sprite"))
			if j < 0:
				return
			var current: Transform2D = normals.proxies[j].transform
			if native or not current.is_equal_approx(proxy_checks[2]):
				proxy_checks[0] += 1
				if current.is_equal_approx(normals.originals[j].global_transform.scaled(normals.scale_ratio)):
					proxy_checks[1] += 1
				proxy_checks[2] = current
		if native:
			# Connected after the production buffer. Evaluate only frames the
			# actual color target is going to paint, after its pre-draw sync.
			RenderingServer.frame_pre_draw.connect(check_proxy)
		while now < 4.18:
			await tree.process_frame
			now += clampf(atelier.get_process_delta_time(),.001,.05)
			var envelope := smoothstep(.40,.58,now)*(1.0-smoothstep(1.44,1.58,now))
			actor.call("set_mouth_open",envelope*(.45+.42*sin(now*24.0)))
			var openness := float((lip.material as ShaderMaterial).get_shader_parameter("openness"))
			low_lip = minf(low_lip,openness)
			high_lip = maxf(high_lip,openness)
			anchor_ok = anchor_ok and actor.global_transform == stage_anchor and (rig._bones["legs"] as Node2D).transform == legs
			anchor_ok = anchor_ok and (lap == null or lap.transform == lap_initial)
			for k in MOTION_KEYS:
				if not rig._bones.has(k) or rig.rig_def.get_layer(k).texture_path.is_empty():
					continue
				var sample := _key_point(rig,k)
				if not aabb.has(k):
					aabb[k] = Rect2(sample,Vector2.ZERO)
				aabb[k] = (aabb[k] as Rect2).expand(sample)
			if not capture_folder.is_empty() and now >= next_capture and next_capture < 2.55:
				await _take(atelier)
				next_capture += 1.0/24.0
			if not native:
				check_proxy.call()
		if native:
			RenderingServer.frame_pre_draw.disconnect(check_proxy)
		var magnitudes := {}
		for k in aabb:
			magnitudes[k] = snappedf((aabb[k] as Rect2).size.length()*100.0/float(rig.rig_def.canvas_size.y),.001)
		_ok(anchor_ok and magnitudes.legs < .01,"world + boot + lap pinned "+key)
		_ok(magnitudes.torso > .25 and magnitudes.head > .58 and magnitudes.wing_l > .60 and magnitudes.wing_r > .60 and maxf(magnitudes.get("arm_left",0.),magnitudes.get("arm_right",0.)) > (.22 if key in ["opening","cheek"] else .37),
			"distinct moving body/head/wings/arm as %% height %s %s" % [key,JSON.stringify(magnitudes)])
		if key in ["opening","cheek"]:
			_ok(magnitudes.get("hair_far",0.) > .18,"free long hair still animated "+key)
		_ok(high_lip > .35 and low_lip < .06, "actual changing lip material "+key)
		_ok(proxy_checks[0] > 6 and proxy_checks[1] > proxy_checks[0] * .90,"moving normal proxies registered "+key+" %s/%s" % [proxy_checks[1],proxy_checks[0]])
		_ok(actor._viewport.size.x >= rig.rig_def.canvas_size.x * .75 and actor._viewport.size.y >= rig.rig_def.canvas_size.y * .75,"sharp nearby paint viewport "+key)
		reports[key]={"displacement_percent_nominal_height":magnitudes,"lips":[low_lip,high_lip],
			"render_size":[actor._viewport.size.x,actor._viewport.size.y], "normal_sync":[proxy_checks[1],proxy_checks[0]]}
		if index > start_capture:
			chapters.append({"pose":key,"start":start_capture,"frames":index-start_capture})
		actor.call("set_mouth_open",0.0)

	var open_at := entries.find_custom(func(e: Dictionary) -> bool: return e.kind == "seated" and e.data)
	_ok(open_at >= 0 and bool(atelier.call("_select",open_at)),"mount actual seated transition")
	if open_at >= 0:
		await _frames(tree,12)
		var actor := atelier.get("visual") as SpriteRig3D
		var rig := actor.get_rig()
		var color := actor._viewport
		var normals := actor._layers
		var anchor := actor.global_transform
		var leg := rig._bones["legs"] as Node2D
		var boot := leg.transform
		var counts := [0,0]
		actor.connect("posture_shift_started",func(): counts[0] += 1)
		actor.connect("posture_shift_finished",func(): counts[1] += 1)
		var at := index
		actor.call("relax_to_cheek")
		actor.call("relax_to_cheek")
		var t := 0.
		var next := 0.
		while t < 1.48:
			await tree.process_frame
			t += clampf(atelier.get_process_delta_time(),.001,.05)
			if not capture_folder.is_empty() and t >= next:
				await _take(atelier)
				next += 1.0/24.0
		_ok(actor.get_rig() == rig and actor._viewport == color and actor._layers == normals,"seated transition reuses real viewport/rig/normals")
		_ok(actor.global_transform == anchor and boot == leg.transform, "seated transition never moves chair/planted boot")
		_ok(counts == [1,1] and not actor.get("is_opening_pose"),"seated transition starts/finishes once")
		if index > at:
			chapters.append({"pose":"opening_to_cheek","start":at,"frames":index-at})

	if previous >= 0:
		atelier.call("_select",previous)
	if not output.is_empty():
		DirAccess.make_dir_recursive_absolute(output)
		var file := FileAccess.open(output.path_join("angel-motion.json"),FileAccess.WRITE)
		if file:
			file.store_string(JSON.stringify({"poses":reports,"frames":index,"fps":24,"chapters":chapters,"failed":failed,"checks":checks},"  "))
	print("ANGEL_MOTION_RESULT poses=",reports.size()," frames=",index," checks=",checks," failed=",failed)
	return failed == 0
