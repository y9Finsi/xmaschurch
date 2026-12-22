extends "res://tools/smoke_dream3.gd"
## Production route with normal F1/W/E. A gallery variant pauses at shot
## marks long enough for actual Runtime MCP camera looks and a still. It does
## not teleport the player or enable stages, lights or props artificially.
const CAPS:=[
	["blocks",-11.2,-11.9,Vector3(.86,.76,-15.5)],
	["swing",-43.1,-43.9,Vector3(-2.10,.82,-48.0)],
	["stop",-74.7,-75.7,Vector3(-.82,1.04,-79.9)],
	["christmas",-108.0,-108.8,Vector3(.62,1.24,-112.2)],
	["grave",-172.4,-174.0,Vector3(-1.43,.71,-177.83)],
	["first_glass",-199.9,-201.0,Vector3(1.06,.99,-206.8)],
	["dinner",-227.8,-228.9,Vector3(.87,.94,-232.)],
	["empty_hall",-248.9,-250.,Vector3(1.23,.56,-254.)],
	["bottle",-347.40,-348.10,Vector3(-.14,1.08,-350.3)],
]
var _gallery_targets:Dictionary={}
var _contact_pins_logged:=false

func _observe_geometry(z:float)->void:
	for row in CAPS:
		var id:String=row[0]
		if z<float(row[1]) and z>float(row[2]) and not _gallery_targets.has(id):
			_gallery_targets[id]=row[3]
			_queue_picture("cast_axis_"+id)
	for i in 7:
		# Read a seat on both sides as the player crosses each open pair,
		# before closing the actual model doors further down the same road.
		var door_z:float=-277.-8.*i
		var id:="garage_%02d"%(i+1)
		if z<door_z+5.8 and z>door_z+4.5 and not _gallery_targets.has(id):
			_gallery_targets[id]=Vector3(-4.08 if i%2==0 else 4.08,.85,door_z+.36)
			_queue_picture("cast_axis_"+id)
	if _seen.has(&"glass_touch") and not _contact_pins_logged:
		_contact_pins_logged=true
		var bottle=_root.get_node("StoryStage").bottle
		var palm:Vector3=bottle.child.authored_pin(&"palm",Vector2(.843,.199),&"arm")
		print("D3_CAST_HAND_ANCHOR condensation_m=",palm.distance_to(bottle.hand.global_position))

func _save_next_picture()->void:
	var label:=str(_screen_due[0].label)
	await super._save_next_picture()
	if not label.begins_with("cast_axis_"):return
	var id:=label.trim_prefix("cast_axis_")
	if _gallery_targets.has(id) and is_instance_valid(_player) and _player.is_inside_tree():
		var centre:Vector3=_gallery_targets[id]
		if id=="swing" and _art_tag.contains("swingstar"):
			await _take_swing(centre)
		elif id!="christmas" or not _holiday_run:
			await _art_look("cast_composed_"+id,centre)


func _take_swing(centre:Vector3)->void:
	# First the REAL player playback. Camera direction goes through the same
	# Runtime mouse events as gameplay; no avatar, weather or camera teleport.
	var stage:=_root.get_node("StoryStage")
	var swing_room:Node3D=stage.points.Childhood
	var swing:Node3D
	for node in swing_room.get_children():
		if node.get_script() and node.get_script().resource_path.ends_with("/memory_swing.gd"):swing=node;break
	if not is_instance_valid(swing):return
	var previous_speed:=Engine.time_scale
	Engine.time_scale=1.
	var yaw:float=_player.rotation.y
	var pitch:float=_player.head.rotation.x
	var actual:=_player.get_viewport().get_camera_3d()
	var dir:=actual.global_position.direction_to(centre)
	_sending=true
	await _send_events([_evkey(KEY_W,false),_evkey(KEY_E,false)])
	_forward=false
	await _art_mouse(atan2(-dir.x,-dir.z),asin(clampf(dir.y,-1.,1.)))
	var file_root:=_frame_folder+"/swing_take"
	DirAccess.make_dir_recursive_absolute(file_root)
	var begin:=Time.get_ticks_msec()
	var seen_phases:Dictionary={}
	var i:=0
	while i<54 and Time.get_ticks_msec()-begin<5250:
		await get_tree().process_frame
		if Time.get_ticks_msec()-begin<i*67:continue
		var shot:=get_viewport().get_texture().get_image()
		if not shot or shot.is_empty():continue
		shot.save_jpg(file_root+"/%03d.jpg"%i,.94)
		seen_phases[swing.phase]=true
		i+=1
	_check(seen_phases.has(0) and seen_phases.has(1),"swing take skipped one of the held exposures")
	print("D3_SWING_TAKE frames=",i," phases=",seen_phases," calibrated_rear_hand_m=",swing.get_meta(&"planted_push_error_m"))

	# Then supplementary close angles to inspect paper, board and contacts.
	# Do not label these as the player walk; the complete GPU take is above.
	var lens:=Camera3D.new()
	lens.fov=40.
	_root.add_child(lens)
	lens.make_current()
	for offset in [Vector3(.20,1.24,3.24),Vector3(-2.26,1.22,2.38)]:
		lens.global_position=swing_room.to_global(offset)
		lens.look_at(swing_room.to_global(Vector3(.47,.79,.01)))
		for phase in 2:
			var angle:=.24 if phase==1 else -.19
			for frame in 115:
				if swing.phase==phase and absf(swing.pivots[1].rotation.x-angle)<.009:break
				await get_tree().process_frame
			var board:Node3D=swing.pivots[1]
			var child:Node3D=swing.rider
			var pelvis:Vector3=child.authored_pin(&"seat",Vector2(.5,.64))
			var on_board:Vector3=board.to_global(Vector3(0.,-1.835,.163))
			var glove:Vector3=swing.pushing_parent.authored_pin(&"palm",Vector2(.929,.625),&"arm")
			var contact:Vector3=child.authored_pin(&"back_contact",Vector2(.54,.574))-child.global_basis.z.normalized()*.023
			var foot_y:=minf(child.paper_pin_world(Vector2(.29,.96)).y,child.paper_pin_world(Vector2(.71,.96)).y)
			var errors:=PackedFloat32Array()
			for side in 2:
				var chain:MeshInstance3D=swing._grips[side*2]
				var end_a:Vector3=chain.to_global(Vector3(0.,-.5,0.))
				var end_b:Vector3=chain.to_global(Vector3(0.,.5,0.))
				var pin:Vector3=child.authored_pin(&"left_grip" if side==0 else &"right_grip",Vector2(.5,.4),&"torso" if side==0 else &"arm")
				errors.append(minf(pin.distance_to(end_a),pin.distance_to(end_b)))
			_check(pelvis.distance_to(on_board)<.017 and foot_y>.12,"rider crossed floor or slid off the board")
			_check(errors[0]<.024 and errors[1]<.024,"rope did not follow the painted glove at a held exposure")
			if phase==1:_check(glove.distance_to(contact)<.040,"father's primary glove missed the child's coat at the rear exposure")
			var angle_name:="front" if absf(offset.x)<.5 else "side"
			var proof:Image=await _bridge.screenshot()
			if proof:proof.save_jpg(_frame_folder+"/swing_"+angle_name+"_pose"+str(phase)+".jpg",.94)
			print("D3_SWING_CONTACT angle=",angle_name," phase=",phase," pelvis_m=",pelvis.distance_to(on_board)," glove_m=",glove.distance_to(contact)," boot_y=",foot_y," chains_m=",errors)
	actual.make_current()
	lens.queue_free()
	await _art_mouse(yaw,pitch)
	Engine.time_scale=previous_speed
	_sending=false

# Optional proof strips are sampled from the current gameplay camera; the
# fixture does not insert a test camera or change a character's animation.
var _contact_started:Dictionary={}
var _contact_frames:Dictionary={}
var _star_contact_logged:=false
var _hold_witness_views:Array[SubViewport]=[]
var _hold_witness_start:=0
var _hold_witness_count:=0
const CONTACTS:=[
	["blocks","apartment_start",26],
	["swing","swing_start",28],
	["tea","tea_pour",18],
	["first_pour","first_pour",17],
	["hands","glass_touch",20],
]


func _process(delta:float)->void:
	super._process(delta)
	if _art_tag.contains("holiday_hold"):_record_holiday_grip()
	if (_art_tag.contains("swingstar") or _art_tag.contains("holiday_hold")) and _seen.has(&"new_year_star_set") and not _star_contact_logged and is_instance_valid(_root):
		var stage:=_root.get_node("StoryStage")
		var mass:Vector3=stage.holiday_family.authored_pin(&"support_arm",Vector2(.559,.365))
		var child_base:Vector3=stage.holiday_family.authored_pin(&"child_seat",Vector2(.555,.361))
		var brace:Vector3=stage.holiday_family.authored_pin(&"brace_arm",Vector2(.599,.279))
		var back:Vector3=stage.holiday_family.authored_pin(&"child_back",Vector2(.596,.275))
		var lock_m:float=stage.daughter_star.get_meta(&"grip_release_error_m",99.)
		_check(lock_m<.021 and mass.distance_to(child_base)<.018 and brace.distance_to(back)<.018,"star, hip support or waist brace lost its registered contact")
		print("D3_STAR_CONTACT star_jump_m=",lock_m," lower_support_m=",mass.distance_to(child_base)," waist_brace_m=",brace.distance_to(back)," feet_y=",stage.holiday_family.position.y)
		_star_contact_logged=true
	if not _art_tag.contains("contacts") or not is_instance_valid(_player) or not _player.is_inside_tree():return
	for row in CONTACTS:
		var name_key:String=row[0]
		var cue_key:=StringName(row[1])
		var limit:int=row[2]
		if not _seen.has(cue_key):continue
		if not _contact_started.has(name_key):
			_contact_started[name_key]=Time.get_ticks_msec()
			_contact_frames[name_key]=0
			DirAccess.make_dir_recursive_absolute(_frame_folder+"/motion_"+name_key)
		var n:int=_contact_frames[name_key]
		if n>=limit or Time.get_ticks_msec()-int(_contact_started[name_key])<n*84:continue
		var frame:=get_viewport().get_texture().get_image()
		if not frame or frame.is_empty():continue
		frame.save_jpg(_frame_folder+"/motion_"+name_key+"/%03d.jpg"%n,.86)
		_contact_frames[name_key]=n+1


func _record_holiday_grip()->void:
	if not _seen.has(&"new_year_start") or not is_instance_valid(_root):return
	if _seen.has(&"warmth_end"):return
	if _hold_witness_start==0:
		var stage:=_root.get_node("StoryStage")
		var room:Node3D=stage.points.NewYear
		var frame:Vector3=stage.holiday_family.authored_pin(&"frame",Vector2(.535,.342))
		var toward:=frame.lerp(stage.holiday_crown,.22)-Vector3.UP*.085
		for position in [Vector3(-2.33,1.49,-.60),Vector3(-1.70,1.49,1.10)]:
			var sample:=SubViewport.new()
			sample.size=Vector2i(580,420)
			sample.world_3d=_root.get_world_3d()
			sample.render_target_update_mode=SubViewport.UPDATE_DISABLED
			add_child(sample)
			var camera:=Camera3D.new()
			camera.fov=49.
			camera.cull_mask=stage.LIZA_PHOTO_MASK
			sample.add_child(camera)
			camera.global_position=room.to_global(position)
			camera.look_at(toward)
			camera.make_current()
			_hold_witness_views.append(sample)
		DirAccess.make_dir_recursive_absolute(_frame_folder+"/grip_left")
		DirAccess.make_dir_recursive_absolute(_frame_folder+"/grip_right")
		_hold_witness_start=Time.get_ticks_msec()
		return
	if _hold_witness_count>79 or Time.get_ticks_msec()-_hold_witness_start<_hold_witness_count*94:return
	var i:=_hold_witness_count
	for index in _hold_witness_views.size():
		var viewport:=_hold_witness_views[index]
		if i>0:
			var frame:=viewport.get_texture().get_image()
			if frame and not frame.is_empty():
				frame.save_jpg(_frame_folder+("/grip_left/" if index==0 else "/grip_right/")+"%03d.jpg"%i,.91)
		viewport.render_target_update_mode=SubViewport.UPDATE_ONCE
	_hold_witness_count+=1


func _case(trust_demon:bool,want_father:bool,clarify:bool,skip_cube:bool,reading:bool)->void:
	await super._case(trust_demon,want_father,clarify,skip_cube,reading)
	if not _mcp_mode or _holiday_run:return
	if not is_instance_valid(get_tree().current_scene) or get_tree().current_scene.scene_file_path!=CHURCH:return
	for tick in 12:await get_tree().process_frame
	var frame:Image=await _bridge.screenshot()
	if frame:frame.save_jpg(_frame_folder+"/day4_after_"+("father" if want_father else "family")+".jpg",.94)
	print("D3_CAST_CONTACTS ",_contact_frames," day4_image=",frame!=null)
