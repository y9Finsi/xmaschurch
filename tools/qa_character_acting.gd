extends Node
## Technical/visual fixture. The studio and Dream 3 are the actual production
## scenes; the user-facing tools and production cue paths remain unchanged.
const LENS_HEIGHT := 540.0
const SAMPLES := 96
var failures := 0
var checks := 0
var capture_folder := OS.get_environment("GODOT_ACTING_CAPTURE")
var variants_checked := 0
var _bus_only := OS.get_cmdline_user_args().has("bus-only")
var external_runner := false


func _ready() -> void:
	if not external_runner:
		run.call_deferred()


func _ok(ok: bool, label: String) -> void:
	checks += 1
	print("ACTING ", "PASS " if ok else "FAIL ", label)
	if not ok:
		failures += 1


func frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func _native_frame(label: String) -> void:
	if capture_folder.is_empty() or DisplayServer.get_name()=="headless":
		return
	await RenderingServer.frame_post_draw
	var rendered := get_viewport().get_texture().get_image()
	var result := rendered.save_jpg(capture_folder.path_join(label+".jpg"),.92)
	_ok(result==OK,"native frame "+label)


func _measure(layered: Node, tableau: Node, adapter: Node) -> float:
	var rig := layered.get("_rig") as SpriteRig
	if not rig:
		return -1.
	var basis_by_key := {}
	var bounds_by_key := {}
	var h := float(rig.rig_def.canvas_size.y)
	var baseline: float = tableau.clock if tableau else (float(adapter.clock) if adapter and "clock" in adapter else 0.)
	var points_by_key := {}
	for key in rig._bones:
		if key in ["legs","planted","staff","cane","eyes","glint","brows","nose","mouth"]:
			continue
		var spr := rig._bones[key].get_node("Sprite") as Sprite2D
		if not spr.texture:
			continue
		var r := spr.get_rect()
		# Measure the real transformed sprite point, not just pivots, so wrist,
		# hair-tip motion and expanding ribs register on the same height basis.
		var probe := r.get_center() + r.size*Vector2(.16,.28)
		if key in ["head","hair"]:
			probe.y = r.position.y+r.size.y*.32
		points_by_key[key] = probe
	for frame in SAMPLES:
		var dt := 1./24.
		if tableau:
			tableau._process(dt)
		elif adapter and rig.get("external_time") != null:
			rig.external_time = baseline + dt*frame
		rig._apply_pose(dt)
		var inverse := rig.global_transform.affine_inverse()
		for key in points_by_key:
			var joint := rig._bones[key] as Node2D
			var at := inverse*joint.to_global(points_by_key[key]) # registered source pixels
			if not basis_by_key.has(key):
				basis_by_key[key] = at
				bounds_by_key[key] = Rect2(at,Vector2.ZERO)
			else:
				var bounding: Rect2 = bounds_by_key[key]
				bounds_by_key[key] = bounding.expand(at)
	var top := 0.
	for key in bounds_by_key:
		var b: Rect2 = bounds_by_key[key]
		top = maxf(top,b.size.length())
	return top/h


func _studio() -> void:
	var atelier = load("res://tools/character_atelier.tscn").instantiate()
	add_child(atelier)
	await frames(5)
	var demon := 0.
	var smallest := INF
	var biggest := 0.
	for i in atelier.entries.size():
		var e: Dictionary = atelier.entries[i]
		var kind: String = e.kind
		if kind not in ["demon","packed","rear_cook","parish","spirit","snow","tower_mother"]:
			continue
		if kind=="demon" and int(e.data)!=0:
			continue
		atelier._select(i)
		await frames(9)
		var tableau: Node = atelier.get("_tableau")
		var actor: Node = atelier.actor
		var rig: Node = atelier.visual
		var driver: Node
		if kind in ["snow","tower_mother"]:
			rig = tableau.get("_family_live")
		elif kind=="parish":
			driver = actor.get_node_or_null("ParishDrawing")
			rig = driver.get("_close") if driver else null
		elif kind=="spirit":
			driver = actor.get_node_or_null("SpiritDetail")
			rig = driver.get("_close") if driver else null
		elif kind=="packed" and e.data.ends_with("watchman.tscn"):
			rig = actor.get_node_or_null("Figure")
		if not rig:
			_ok(false,"studio rig unavailable "+str(e.data))
			continue
		var amount := _measure(rig,tableau,driver)
		if kind=="demon":
			demon=amount
			print("ACTING_REFERENCE %.2fpx per 540px height, %.4f H" % [amount*LENS_HEIGHT,amount])
		else:
			variants_checked += 1
			smallest=minf(smallest,amount)
			biggest=maxf(biggest,amount)
			_ok(amount>.0035,"%s %s %.2fpx / 540px, %.4f H; shutter %.3fs" % [kind,str(e.data),amount*LENS_HEIGHT,amount,SAMPLES/24.])
	print("ACTING_RANGE variants=",variants_checked," H=",smallest,"..",biggest," demon_H=",demon)
	atelier.queue_free()
	await frames(8)


func _dream() -> void:
	if not capture_folder.is_empty():
		DirAccess.make_dir_recursive_absolute(capture_folder)
	var world = load("res://scenes/dreams/dream_3.tscn").instantiate()
	world.set_script(null)
	world.get_node("Player").free()
	world.get_node("Dream3Story").free()
	var listener := Node3D.new()
	listener.name="Player"
	world.add_child(listener)
	add_child(world)
	var stage: Node = world.get_node("StoryStage")
	var eye := Camera3D.new()
	eye.fov=36. if _bus_only else 52.
	add_child(eye)
	var stop:Node3D=stage.points.BusStop
	stage.passage.cue(&"bus_stop_start")
	var active_stage := Vector3(.84,1.52,-77.7)
	listener.position=active_stage
	eye.position=active_stage
	eye.look_at(stop.global_position+Vector3(0.,1.02,0.))
	eye.make_current()
	for i in 145:
		stage.passage._process(1./60.)
	await frames(10)
	stage.apply_story_cue(&"bus_stop_tea")
	stage.apply_story_cue(&"tea_pour")
	stage.apply_story_cue(&"tea_sip")
	var max_sip := 0.0
	var max_pour := 0.0
	var live_frames := 0
	var stream_frames := 0
	var capture_seat:=false
	var capture_sip:=false
	var capture_pour:=false
	var b = stage.stop_block
	for frame in 575:
		await get_tree().process_frame
		max_sip=maxf(max_sip,stage.receiving.sip_phase)
		max_pour=maxf(max_pour,b.pour)
		if stage.thermal_stream.visible: stream_frames+=1
		if stage.young._key=="young_tea" and stage.young._hybrid_live and stage.young._mat.get_shader_parameter("use_live_card"):
			live_frames+=1
			if not capture_seat and live_frames>=7:
				capture_seat=true
				await _native_frame("bus_live_thermos_grip")
		if not capture_pour and b.pour>.96 and stage.thermal_stream.visible:
			capture_pour=true
			await _native_frame("bus_live_pouring")
		if not capture_sip and stage.receiving.sip_phase>.96:
			capture_sip=true
			await _native_frame("bus_live_sip")
		if b.completed>=3:
			break
	_ok(b.completed==3,"all three original bus cues complete")
	_ok(b.scarf_error<.035,"animated scarf contact error %.4f m" % b.scarf_error)
	_ok(live_frames>18,"real seated young_tea used live hybrid for %d frames" % live_frames)
	_ok(max_sip>.95 and max_pour>.95,"sip aperture %.3f; pour turn %.3f" % [max_sip,max_pour])
	_ok(stream_frames>8,"physical thermos creates visible stream for %d frames" % stream_frames)
	_ok(b.smallest_lip_gap<.06,"minimum termocup/lip gap %.4f m" % b.smallest_lip_gap)
	_ok(stage.young.seat_contact_local.is_equal_approx(Vector3(-.19,.457,-.28)),"original bus seat location")
	_ok(b.seat_eye_error<.092,"seated cel handoff eye-height discontinuity %.4f m" % b.seat_eye_error)
	if _bus_only:
		world.queue_free()
		eye.queue_free()
		await frames(8)
		return

	# Close the bus test with two real tableaux whose interaction bears weight:
	# father/child chains and ornament at the exact tree mount.
	var holiday: Node3D = stage.points.NewYear
	listener.position=holiday.global_position+Vector3(.34,1.3,1.68)
	eye.position=listener.position
	eye.look_at(stage.holiday_family.global_position+Vector3.UP*.94)
	stage.passage.cue(&"new_year_start")
	for i in 145:
		stage.passage._process(1./60.)
	await frames(9)
	var holder: Node3D=stage.holiday_family
	var wrist := stage.daughter_star as Node3D
	var wrist_before := stage._daughter_star_contact() as Vector3
	var first_holder_sheet = holder.get("_family_live")
	_ok(first_holder_sheet!=null and not first_holder_sheet.exact_pose,"coupled holiday family no longer freezes the whole pose")
	stage.apply_story_cue(&"new_year_plant_star")
	await frames(47)
	var contact_gap: float = wrist.global_position.distance_to(stage.holiday_crown)
	_ok(contact_gap<.023,"star reaches the original crown %.4f m" % contact_gap)
	stage.apply_story_cue(&"new_year_star_set")
	await frames(48)
	var after := stage._daughter_star_contact() as Vector3
	_ok(wrist.global_position.distance_to(stage.holiday_crown)<.001 and after.distance_to(wrist_before)>.025,"released star stays on tree while wrist and actor settle")
	await _native_frame("holiday_released_pose")
	var childhood: Node3D = stage.points.Childhood
	listener.position=childhood.global_position+Vector3(.86,1.45,2.1)
	eye.position=listener.position
	eye.look_at(childhood.global_position+Vector3.UP)
	stage.passage.cue(&"swing_start")
	for i in 145:
		stage.passage._process(1./60.)
	await frames(11)
	var swinger: Node3D
	for child in childhood.get_children():
		if child.has_method("bind_live_rider"):
			swinger=child
			break
	if swinger:
		var parent = swinger.get("pushing_parent")
		var rider = swinger.get("rider")
		var min_pitch := INF
		var max_pitch := -INF
		var hand_rect := AABB()
		# Compare the entire cycle, not two endpoints that alias at fixed 30/60
		# FPS. Render cadence affects neither peak nor actual contact sample.
		for frame in 145:
			await get_tree().process_frame
			var pitch: float = swinger.pivots[1].rotation.x
			var hand: Vector3 = parent.authored_pin(&"palm",Vector2(.929,.625),&"arm")
			hand_rect = AABB(hand,Vector3.ZERO) if frame==0 else hand_rect.expand(hand)
			min_pitch=minf(min_pitch,pitch)
			max_pitch=maxf(max_pitch,pitch)
		var thrust := hand_rect.size.length()
		var swing_dx := max_pitch-min_pitch
		_ok(parent.get("_family_live")!=null and rider.get("_family_live")!=null,"real swing child and father are both close multilayer actors")
		_ok(float(swinger.get_meta(&"planted_push_error_m",1.))<.018,"original support calibration retained")
		_ok(swing_dx>.05 and thrust>.012,"pendulum drives actual father toss: pitch %.3f rad, wrist %.3f m" % [swing_dx,thrust])
		await _native_frame("swing_father_live")
	else:
		_ok(false,"real swing setup was not found")

	world.queue_free()
	eye.queue_free()
	await frames(8)


func run() -> void:
	if _bus_only and capture_folder.is_empty():
		capture_folder=OS.get_environment("GODOT_QA_OUTPUT")
	if not capture_folder.is_empty():
		DirAccess.make_dir_recursive_absolute(capture_folder)
	if not _bus_only:
		await _studio()
	await _dream()
	print("ACTING_RESULT checks=",checks," failures=",failures)
	get_tree().quit(0 if failures==0 else 1)
