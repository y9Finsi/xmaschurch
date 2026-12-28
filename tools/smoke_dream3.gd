extends Node

const FestiveCampaign := preload("res://tools/festive_campaign_driver.gd")
## Route regression: optional real GPU and Runtime MCP. Uses the live Player, F1 entries
## and destination scenes, without user saves or desktop focus.
## godot --headless --audio-driver Dummy --fixed-fps 60 --path . res://tools/smoke_dream3.tscn

const SNOW := "res://scenes/dreams/dream_3.tscn"
const CHURCH := "res://main.tscn"
const ENDING := "res://scenes/ui/ending_screen.tscn"
const FAST_LIMIT := 450.0
const READ_LIMIT := 680.0

var standalone := true
var _campaign_attached := false
var _bridge:RefCounted
var _mcp_mode:=false
var _queued:Array=[]
var _sending:=false
var _forward:=false
var _walk_refresh:=0
var _steer_cooldown:=0
var _snapshots:Dictionary={}
var _captions:Array=[]
var _frame_folder:="/tmp/dream3-mcp-live"
var _art_tag:=""
var _looks:Dictionary={}
var _check_mcp_stop:=false
var _need_photo:=false
var _screen_due:Array[Dictionary]=[]
var _art_misses:Array[Dictionary]=[]
var _take_folder:=""
var _take_frame:=0
var _take_started:=0
var _take_trace:=PackedStringArray()
var _take_hold_start:=Vector3.ZERO
var _take_turned:=false
var _take_done:=false
var _take_hold_w:=false
var _score_probe: RefCounted
var _score_only := false
var _audio_capture: AudioEffectCapture
var _audio_output: FileAccess
var _audio_bus:=-1
var _audio_bytes:=0
var _audio_origin:=0
var _audio_deadline:=0
var _audio_times:=PackedStringArray()
var _geometry_zones:Dictionary={}
var _holiday_run:=false
var _holiday_track_start:=0
var _holiday_frame:=0
var _holiday_lane_set:=false
var _eye_started:=0
var _eye_switched:=0
var _eye_samples:Array=[]
var _eye_saved:=false
var _approach_clock:=0
var _approach_key:=""
var _weather_roundtrips:Dictionary={}
var _approach_index:Dictionary={}
var _approach_trace:PackedStringArray=["zone,t_ms,frame,x,z,blend,mood,visible,W,silhouette,paper,objects,faces"]
var _step_lane:=0.0
var _hold_start:=-1.
var _hold_actor_pos:=Vector3.ZERO
var _held_read:=false
var _hold_hint:=""
var _view_checks:Dictionary={}
var _road_checks:Dictionary={}
var _travel_taken:Dictionary={}
var _hold_gate_checked:=false
var _phone_escape_checked := false
var _choice_escape_checked := false
var _escape_round_trip_active := false
var _output_time:=0
var _issues: Array[String] = []
var _root: Node
var _story: Node
var _player: CharacterBody3D
var _seen: Dictionary = {}
var _line := -1
var _wait_line := 0.0
var _e_down := false
var _e_next := 0.0
var _seconds := 0.0
var _reading := false
var _want_father := false
var _want_clarify := false
var _asked := false
var _skip_cube := false
var _pause_checked := false
var _revisited_swing := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if standalone:
		_run.call_deferred()


func _process(_delta:float)->void:
	# Screenshot requests may hold the route coroutine for seconds. The mixer
	# keeps running, so drain it independently and keep its clock intact.
	if _audio_output and Time.get_ticks_msec()>=_audio_deadline:
		_audio_deadline=Time.get_ticks_msec()+85
		_flush_audio_check()
	if _score_probe:
		_score_probe.sample(_player.global_position.z if is_instance_valid(_player) and _player.is_inside_tree() else 0.)
	if _eye_started>0 and not _eye_saved:_capture_demon_eye_frames()
	if (_art_tag.contains("approachproof") or _art_tag.contains("weatherproof") or _art_tag.contains("garageproof") or _art_tag.contains("bottleproof")) and is_instance_valid(_player) and _player.is_inside_tree() and is_instance_valid(_story) and _story.is_inside_tree():_capture_approach_motion()


func _capture_approach_motion()->void:
	var z:float=_player.global_position.z
	var key:=""
	if _art_tag.contains("bottleproof"):
		if z<-195. and z>-350.:key="RepeatedGarages"
	elif _art_tag.contains("garageproof") and not _art_tag.contains("weatherproof"):
		if z<-267. and z>-337.:key="RepeatedGarages"
	elif _art_tag.contains("weatherproof"):
		# Non-overlapping windows, including the long approaches between all
		# memories. A turn across the window boundary can re-enter a window.
		if z > -23.:key="Tower"
		elif z > -63.:key="Childhood"
		elif z > -94.:key="BusStop"
		elif z > -130.:key="NewYear"
		elif z > -162.:key="LastCall"
		elif z > -195.:key="Cemetery"
		elif z > -223.:key="TheFirstDrink"
		elif z > -241.:key="Dinner"
		elif z > -267.:key="EmptyHall"
		elif z > -351.:key="RepeatedGarages"
	elif z<5. and z>-17.:key="Tower"
	elif z<-22. and z>-50.:key="Childhood"
	elif z<-89. and z>-116.:key="NewYear"
	if key=="":return
	var now:=Time.get_ticks_msec()
	if _approach_key!=key:
		_approach_key=key
		_approach_clock=now
		_approach_index[key]=int(_approach_index.get(key,0))
		_approach_clock-=int(_approach_index[key])*100
		DirAccess.make_dir_recursive_absolute(_frame_folder+"/approach_"+key)
		Engine.time_scale=1.
	var index:int=_approach_index[key]
	if now-_approach_clock<index*100:return
	RenderingServer.force_draw(true,0.)
	var source:=get_viewport().get_texture().get_image()
	if not source or source.is_empty():return
	source.resize(800,450,Image.INTERPOLATE_BILINEAR)
	source.save_jpg(_frame_folder+"/approach_"+key+"/%03d.jpg"%index,.87)
	var weather:Node=_root.get_node("StoryStage/MemoryPassage")
	var bott:Node3D=_root.get_node("StoryStage").bottle
	_approach_trace.append("%s,%d,%d,%.4f,%.4f,%.3f,%.3f,%d,%d,%.4f,%.4f,%.4f,%.4f"%[key,now-_approach_clock,index,_player.global_position.x,z,float(weather.blend[key]),weather.mood,int(weather.room_nodes[key].visible),int(Input.is_action_pressed("move_forward")),bott._silhouette_read,bott._paper_read,bott._flotsam_read,bott._faces_read])
	_approach_index[key]=index+1
	var chart:=FileAccess.open(_frame_folder+"/approaches.csv",FileAccess.WRITE)
	if chart:chart.store_string("\n".join(_approach_trace))


func _capture_demon_eye_frames()->void:
	var now:=Time.get_ticks_msec()
	if not is_instance_valid(_root) or now-_eye_started<120:return
	if _eye_switched==0:
		while not _eye_samples.is_empty() and now-int(_eye_samples[0][0])>540:
			_eye_samples.pop_front()
	var demon:Node3D=_root.get_node("StoryStage").demon
	var cam:=get_viewport().get_camera_3d()
	if not is_instance_valid(cam) or not demon.visible:return
	RenderingServer.force_draw(true,0.)
	var source:=get_viewport().get_texture().get_image()
	if not source or source.is_empty():return
	# Camera sees the real cinematically framed actor; no retouch or test quad.
	var centre:=cam.unproject_position(_root.get_node("StoryStage").demon_world_eyes())
	var rect:=Rect2i(Vector2i(centre)-Vector2i(136,92),Vector2i(272,184)).intersection(Rect2i(Vector2i.ZERO,source.get_size()))
	if rect.size.x<140 or rect.size.y<100:return
	_eye_samples.append([now,source.get_region(rect),str(demon._rig._blink_phase),str(demon._rig.lid_open),str(demon.emotion)])
	if _eye_switched==0 or now-_eye_switched<540:return
	var folder:=_frame_folder+"/eyes"
	DirAccess.make_dir_recursive_absolute(folder)
	var trace:=PackedStringArray(["time_ms,blink_phase,ink_lid,emotion"])
	for i in _eye_samples.size():
		var part:Array=_eye_samples[i]
		part[1].save_jpg(folder+"/%03d.jpg"%i,.95)
		trace.append("%d,%s,%s,%s"%[int(part[0])-_eye_switched,part[2],part[3],part[4]])
	var f:=FileAccess.open(folder+"/frames.csv",FileAccess.WRITE)
	if f:f.store_string("\n".join(trace))
	_eye_saved=true
	print("D3_EYE_RUN frames=",_eye_samples.size()," from=",int(_eye_samples[0][0])-_eye_switched," to=",now-_eye_switched," fixed=",_art_tag.contains("stillblink"))


func _run() -> void:
	get_tree().current_scene = null # The probe survives genuine scene changes.
	var kind := "matrix"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("art="):_art_tag=arg.get_slice("=",1)
		if arg.begins_with("lane="):_step_lane=clampf(arg.get_slice("=",1).to_float(),-.8,.8)
		if arg.begins_with("qa="):
			kind = arg.get_slice("=", 1)
	_score_only = _art_tag.begins_with("score")
	Engine.time_scale = 3.0
	if kind.begins_with("mcp_"):
		_mcp_mode=true
		_holiday_run=kind=="mcp_holiday"
		var boot:=Node.new()
		boot.name="Dream3QaBoot"
		get_tree().root.add_child(boot)
		get_tree().current_scene=boot
		_frame_folder+="-"+kind+("-"+_art_tag if not _art_tag.is_empty() else "")
		DirAccess.make_dir_recursive_absolute(_frame_folder)
		_bridge=preload("res://tools/tape_mcp_probe.gd").new()
		if not await _bridge.open(self):
			print("D3_MCP_BLOCKED Runtime not reachable")
			get_tree().quit(2)
			return
		var state:Dictionary=await _bridge.read_node(self)
		if not _check(not state.is_empty(),"Runtime MCP did not return live node state"):
			get_tree().quit(2)
			return
		print("D3_MCP_CONNECTED runtime.get_node_state ",get_path())
		if _art_tag.ends_with("audio") or _art_tag.contains("gate_audio") or _art_tag == "scorefast_mix":_begin_audio_check()
		Engine.time_scale=1. if _art_tag.ends_with("audio") else 2.6
		if kind=="mcp_bake_print":_bake_print()
		elif kind=="mcp_frame":await _frame_print(boot)
		elif kind=="mcp_photo_recheck":await _preview_photo_in_both_dreams(boot)
		else:await _case(kind=="mcp_father",kind=="mcp_father",kind in ["mcp_father","mcp_family_clarify"],kind in ["mcp_family","mcp_family_clarify"] or _holiday_run,_art_tag.ends_with("audio"))
	elif kind == "read":
		await _case(false, false, true, false, true)
	elif kind == "first":
		await _case(false, false, false, true, false)
	elif kind == "campaign":
		await _campaign(false)
		await _campaign(true)
	else:
		await _case(false, false, false, true, false)
		await _case(false, true, true, false, false)
		await _case(true, false, true, true, false)
		await _case(true, true, false, false, false)
	_end_audio_check()
	GameState.red_room_answer = GameState.RedRoomAnswer.TRUST_DEMON
	GameState.reset_game()
	_check(GameState.snow_road_choice == GameState.SnowRoadChoice.UNSET, "new game must clear the final road choice")
	_check(GameState.red_room_answer == GameState.RedRoomAnswer.UNSET, "new game must clear the saved Red Room answer")
	print("DREAM3_SMOKE count=", _issues.size(), " issues=", _issues)
	get_tree().quit(1 if not _issues.is_empty() else 0)


## Seed only the completed bath; drive the real bed and festive audience.
## Then exercise the live Day 3 task callbacks and the final road handoff.
func _campaign(accept: bool) -> void:
	_seconds = 0.0
	_line = -1
	_e_next = 0.0
	_reading = false
	GameState.reset_game()
	await DebugMenu._go_to({"title": "Smoke: Day 2 before bed", "scene": CHURCH, "day": 2, "phase": "night", "spawn_node": "Пробуждение"})
	var church := get_tree().current_scene
	if not _check(is_instance_valid(church) and church.scene_file_path == CHURCH, "campaign church failed to load"):
		return
	# This handoff regression seeds the completed bath, not the Red Room decision.
	GameState.bath_answer=GameState.BathAnswer.ACCEPT if accept else GameState.BathAnswer.REFUSE
	GameState.washed_night_two = true
	var bed := church.find_child("Кровать", true, false)
	if not _check(is_instance_valid(bed) and bed.can_sleep(), "Day 2 bed is blocked after washing"):
		return
	var answer := GameState.red_room_answer
	bed.interact()
	if not _check(await FestiveCampaign.finish(get_tree()), "Day 2 bed and festive audience did not restore Day 3"):
		return
	church = get_tree().current_scene
	_player = get_tree().get_first_node_in_group("player") as CharacterBody3D
	while not _player.can_move or _player.is_fading:
		await _qa_frame()
	var jobs=preload("res://tools/day3_jobs_probe.gd").new()
	jobs.standalone=false;add_child(jobs);jobs.grab_world(church,_player)
	await jobs.jobs("wcd" if accept else "dcw",accept)
	_player.global_position=Vector3(0,18.37,3.76);_player.velocity=Vector3.ZERO
	await get_tree().physics_frame
	await jobs.repair(accept)
	_player.global_position=Vector3(7.5,.1,1.7);await get_tree().create_timer(2.48,false).timeout
	if accept:await jobs.night_setup(true)
	await jobs.clock_out()
	if not _check(not jobs.bad,"full Day 3 chores/roof/clock-out failed"):
		jobs.queue_free();return
	if accept:
		_player.global_position=Vector3(.2,-.1,19.);_player.velocity=Vector3.ZERO
		await jobs.open_gates(false);await jobs.arrival_alt()
		_check(not jobs.bad and GameState.red_room_answer==answer and GameState.day==3 and GameState.snow_road_choice==GameState.SnowRoadChoice.UNSET,"bed branch did not preserve the preceding decisions")
		print("DREAM3_CAMPAIGN answer=",answer," alternative=red-sheet bed destination=",get_tree().current_scene.scene_file_path)
		jobs.queue_free();return
	if not _check(jobs.d.data.route == "sleep" and not church.has_node("Дни/День 3/Ночь/Финал"), "ordinary night still selects the retired encounter"):
		jobs.queue_free();return
	await jobs.bed_to_dream()
	var slept: bool = not jobs.bad
	jobs.queue_free()
	var destination := get_tree().current_scene
	if not _check(slept and is_instance_valid(destination) and destination.scene_file_path == SNOW, "ordinary bed failed to open the snow road"):
		return
	var snow := destination.get_node("Dream3Story")
	_check(snow.debug_red_room == 0 and GameState.red_room_answer == answer and GameState.day == 3
		and GameState.phase == GameState.Phase.NIGHT and GameState.last_ending.is_empty(),
		"production Night 3 handoff lost the real answer, mutated the day, or committed an old ending")
	print("DREAM3_CAMPAIGN answer=", answer, " destination=", destination.scene_file_path, " day=", GameState.day)


func _wait_scene(path: String, limit: float) -> void:
	var deadline := _seconds + limit
	while _seconds < deadline:
		var scene := get_tree().current_scene
		if is_instance_valid(scene) and scene.scene_file_path == path and not SceneHandoff.busy:
			return
		await _qa_frame()


func _qa_frame() -> void:
	await get_tree().physics_frame
	_seconds += Engine.time_scale / Engine.physics_ticks_per_second


# Continue from the Snow Road the campaign's bed actually entered. Do not
# reset scores, use DebugMenu, seed plot flags or swap the active scene.
func play_campaign(want_father: bool, clarify: bool, skip_cube: bool) -> bool:
	assert(not standalone and is_instance_valid(get_tree().current_scene) and get_tree().current_scene.scene_file_path == SNOW)
	_campaign_attached = true
	while SceneHandoff.busy:
		await get_tree().process_frame
	var tempo := Engine.time_scale
	Engine.time_scale = 3.0
	await _case(GameState.red_room_answer == GameState.RedRoomAnswer.TRUST_DEMON, want_father, clarify, skip_cube, false)
	Engine.time_scale = tempo
	return _issues.is_empty()


func _case(trust_demon: bool, want_father: bool, clarify: bool, skip_cube: bool, reading: bool) -> void:
	_want_father = want_father
	_want_clarify = clarify
	_asked = false
	_reading = reading
	_skip_cube = skip_cube
	_pause_checked = false
	_phone_escape_checked = false
	_choice_escape_checked = false
	_escape_round_trip_active = false
	_revisited_swing = false
	_line = -1
	_wait_line = 0.0
	_seconds = 0.0
	_e_next = .1
	_seen.clear()
	var campaign_answer: int = GameState.red_room_answer
	var id := "live campaign"
	if not _campaign_attached:
		GameState.reset_game()
		# Exercise the debug override independently of true campaign state.
		campaign_answer = GameState.RedRoomAnswer.TRUST_ANGEL if trust_demon else GameState.RedRoomAnswer.TRUST_DEMON
		GameState.red_room_answer = campaign_answer
		GameState.temptation = 9 if not trust_demon else 0
		GameState.faith = 9 if trust_demon else 0
		id = "dream_4_trust_demon" if trust_demon else "dream_4"
		DebugMenu._ensure_debug_ui()
		var entry: Dictionary = {}
		for row in DebugMenu.get("_locations"):
			if row.get("id") == id:
				entry = row
				break
		if not _check(not entry.is_empty(), "F1 entry missing: " + id):
			return
		print("DREAM3_LAUNCH ", id, " F1 start")
		if _mcp_mode:
			if not DebugMenu._menu_open:
				await _send_events([_evkey(KEY_F1,true),_evkey(KEY_F1,false)])
			for f in 6:await get_tree().process_frame
			var field:LineEdit=DebugMenu._search
			await _send_events([{"event_type":"send_text","event_data":{"text":str(entry.title),"node_path":str(field.get_path())}}])
			for f in 3:await get_tree().process_frame
			var target:Button
			for child in DebugMenu._list_vbox.find_children("*","Button",true,false):
				if child.text==entry.title and child.is_visible_in_tree():target=child;break
			if not _check(is_instance_valid(target),"F1 button not visible"):
				return
			await _send_events([{"event_type":"click_node","event_data":{"node_path":str(target.get_path())}}])
			await _wait_scene(SNOW,30)
		else:
			DebugMenu.toggle_menu(true)
			await DebugMenu._go_to(entry)
		print("DREAM3_LAUNCH ", id, " F1 done")
	_root = get_tree().current_scene
	if not _check(is_instance_valid(_root) and _root.scene_file_path == SNOW, "Selected route did not open Snow Road"):
		return
	_story = _root.get_node_or_null("Dream3Story")
	_player = _root.get_node_or_null("Player")
	if not _check(is_instance_valid(_story) and is_instance_valid(_player), "live Dream 3 scene is missing Story or Player"):
		return
	if _mcp_mode:
		if _art_tag.begins_with("cast4"):
			var inventory:Dictionary=preload("res://tools/dream3_art/check_live_models.gd").check(_root)
			print("D3_LIVE_MODELS ",JSON.stringify(inventory))
			_check(inventory.issues.is_empty(),"model/rig audit "+str(inventory.issues))
		_story.caption_shown.connect(func(speaker:String,words:String):
			_captions.append([speaker,words])
			print("D3_CAPTION ",speaker,": ",words)
			var air:Node=_root.get_node("StoryStage/MemoryPassage")
			var chapter:StringName=_story._chapter
			if air.BY_MARKER.has(chapter) and not _view_checks.has(chapter):
				var key:StringName=air.BY_MARKER[chapter]
				_view_checks[chapter]=air.blend[key]
				_check(float(air.blend[key])>.70 and bool(air.room_nodes[key].visible),"invisible memory while reading: "+str(chapter))
			if _captions.size() in [1,3,5,11,19,20,22,27,30,33,38,44,48,56,57]:_queue_picture("%02d"%_captions.size())
			if _captions.size()==40:_queue_picture("glass_fingers")
		)
	if _score_only:
		_score_probe = preload("res://tools/dream3_score_probe.gd").new()
		_score_probe.bind(_root.get_node("StoryStage/Dream3Score"))
	var score: AudioStreamPlayer = _root.get_node("StoryStage/Dream3Score")
	var garage_score: AudioStreamPlayer = score.get_node("GarageDistortion")
	var score_before_contact: Array[AudioStreamPlayback] = []
	_story.story_cue.connect(func(cue: StringName):
		_seen[cue] = int(_seen.get(cue, 0)) + 1
		print("DREAM3_CUE ", cue, " at ", int(_seconds), "s")
		if cue == &"phone_pickup":
			_check(not _player.can_move and _player._look_enabled, "phone must lock walking, not the camera")
		if cue == &"cemetery_reveal":
			_check(not is_instance_valid(_story._phone_gate) and _player.can_move, "phone route did not release on the reveal cue")
		if cue == &"cemetery_start":
			var barrier := _story._memory_gate as StaticBody3D
			_check(is_instance_valid(barrier) and barrier.global_position.z < _mark(&"Cemetery").z, "cemetery barrier still blocks the approach")
		if cue == &"cemetery_exit_open":
			_check(not is_instance_valid(_story._memory_gate) and _player.can_move, "grave question finished without releasing the path")
		if str(cue).begins_with("garage_line_done_") or cue in [&"garages_before_slam", &"garages_contact", &"bottle_reveal"]:
			_check(not is_instance_valid(_story._memory_gate), "invisible garage barrier left active at " + str(cue))
		if cue == &"garages_slam":
			score_before_contact.assign([score.get_stream_playback(), garage_score.get_stream_playback()])
		if cue in [&"garages_contact", &"bottle_reveal"]:
			_check(score.playing and garage_score.playing and score_before_contact.size() == 2
				and score_before_contact[0] == score.get_stream_playback()
				and score_before_contact[1] == garage_score.get_stream_playback(),
				"garage crossfade replaced a running score playback at " + str(cue))
			var mix: Dictionary = score.mix_snapshot()
			_check(is_equal_approx(float(mix.seal), 1.0) and float(mix.grit_db) > -30.0,
				"garage/bottle reveal silenced the score early at " + str(cue))
		if cue == &"bottle_reached":
			var glass_delta: Vector3 = _player.global_position - _mark(&"Glass")
			_check(Vector2(glass_delta.x, glass_delta.z).length() <= _story.RANGE + .01
				and score._ended and float(score.mix_snapshot().seal) > .9,
				"score fade must start at the actual bottle, without a hard cut")
		if cue == &"glass_release":
			_check(not score.playing and not garage_score.playing, "garage score restarted after bottle fade")
		if _score_probe:
			_score_probe.sample(_player.global_position.z, str(cue))
		if _mcp_mode and not _score_only and cue==&"new_year_garland":_need_photo=true
		if (_holiday_run or _art_tag.contains("nyproof")) and cue==&"new_year_start":
			_holiday_track_start=Time.get_ticks_msec()
			Engine.time_scale=1.
		if (_holiday_run or _art_tag.contains("nyproof")) and cue in [&"new_year_countdown",&"new_year_plant_star",&"new_year_star_set",&"new_year_flash",&"new_year_garland",&"new_year_chimes",&"new_year_laughter"]:
			print("D3_HOLIDAY_MOMENT ",cue," frame=",_holiday_frame," wall=",Time.get_ticks_msec()-_holiday_track_start)
		if not _mcp_mode:return
		if _audio_output:
			_flush_audio_check()
			_audio_times.append("%d,%d,%s"%[Time.get_ticks_msec()-_audio_origin,_audio_bytes/2,cue])
		if cue in [&"cube_fall",&"cube_rest",&"garages_before_slam",&"garages_slam",&"garages_contact",&"bottle_reveal",&"glass_ready",&"glass_touch",&"demon_close",&"demon_frown",&"father_offer",&"father_ending",&"father_path_walk"]:
			_queue_picture(str(cue))
		if _art_tag.contains("film62") and cue==&"father_offer":
			_begin_finale_take()
		if _art_tag.contains("eyecheck") and cue==&"father_offer":
			Engine.time_scale=1.
			var actress:Node3D=_root.get_node("StoryStage").demon
			actress._rig.freeze_blink=_art_tag.contains("stillblink")
			if not actress._rig.freeze_blink:actress._rig._blink_timer=.17
			_eye_started=Time.get_ticks_msec()
		if _eye_started>0 and cue==&"demon_frown":_eye_switched=Time.get_ticks_msec()
		if _art_tag.contains("garageproof") and cue in [&"garages_before_slam",&"garages_slam",&"garages_contact",&"bottle_reveal"]:
			print("D3_METAL_FRAME ",cue," frame=",_approach_index.get("RepeatedGarages",0)," ms=",Time.get_ticks_msec()-_approach_clock)
		if cue==&"garages_contact":
			var work:Node=_root.get_node("StoryStage")
			var closed:Array=work.garage_doors
			_check(closed.size()==28 and closed.all(func(hinge):return absf(hinge.rotation.y)<.031),"steel sound before the original leaves met")
			var closed_rows:Array=work._garage_contact_log
			var sequential:=closed_rows.size()==7
			for j in closed_rows.size():
				sequential=sequential and closed_rows[j][0]==j+1 and int(closed_rows[j][3])==4 and absf(float(closed_rows[j][1])-float(closed_rows[j][2]))<6.1
			_check(sequential,"wrong road station or leaf closed: "+str(closed_rows))
		if cue==&"garages_before_slam":
			var bott:Node3D=_root.get_node("StoryStage").bottle
			_check(bott._real_glass.visible and bott._label.visible and bott._family.visible and bott.orbit.visible and bott._faces_read<.50,"bottle geometry was not present ahead of the last gate or actors resolved too soon")
		if cue in [&"swing_empty",&"tea_pour",&"tea_sip",&"first_pour",&"cemetery_fade"]:
			_queue_picture(str(cue))
		if _art_tag.contains("film62") and cue==&"father_ending":
			_take_hold_start=_player.global_position
			if _art_tag.contains("held"):_walk(true)
	)
	await get_tree().physics_frame
	await get_tree().physics_frame
	print("DREAM3_LAUNCH ", id, " physics ready")
	_check(GameState.day == 3 and GameState.phase == GameState.Phase.NIGHT, "Snow Road did not retain Day 3 / Night")
	_check(_player.global_position.distance_to(_mark(&"Entry")) < (4.0 if _campaign_attached else .9), "Route missed the road entrance")
	_check(not get_tree().paused and _player.can_move, "Snow Road did not restore control")
	var deadline := READ_LIMIT if _reading else FAST_LIMIT
	while is_instance_valid(_story) and _story.is_inside_tree() and _player.is_inside_tree() and _seconds < deadline:
		if _mcp_mode:
			if _score_only and _want_clarify and _seen.has(&"swing_passed") and not _revisited_swing:
				await _score_backtrack_swing()
			if _holiday_track_start>0 and not _seen.has(&"warmth_end"):
				var elapsed:=Time.get_ticks_msec()-_holiday_track_start
				if elapsed>=_holiday_frame*83:
					RenderingServer.force_draw(true,0.)
					var viewpic:=get_viewport().get_texture().get_image()
					if viewpic and not viewpic.is_empty():
						viewpic.resize(800,450,Image.INTERPOLATE_BILINEAR)
						viewpic.save_jpg(_frame_folder+"/ny_%03d.jpg"%_holiday_frame,.89)
						_holiday_frame+=1
			if _holiday_track_start>0 and _seen.has(&"warmth_end") and not _holiday_run and not _art_tag.ends_with("audio") and not _art_tag.contains("weatherproof") and not _art_tag.contains("bottleproof") and Engine.time_scale==1. and not _seen.has(&"father_offer"):
				Engine.time_scale=2.6
			if _holiday_run and _seen.has(&"warmth_end"):
				_stop_input()
				_check(_holiday_frame>50 and FileAccess.file_exists(_frame_folder+"/liza_in_camera.jpg"),"holiday recording missing frames or separate photo")
				return
			var pp:float=_player.global_position.z
			if (_art_tag.contains("weatherproof") or _art_tag.contains("garageproof")) and _player.can_move:
				var checks:=[-279.,-301.,-318.] if _art_tag.contains("garageproof") else [-29.,-99.,-236.,-319.]
				for sample in checks:
					if pp<sample and pp>sample-.85 and not _weather_roundtrips.has(sample):
						_weather_roundtrips[sample]=true
						await _swing_camera_in_world(sample)
						break
			if (_holiday_run or _art_tag.contains("nyproof")) and absf(_step_lane)>.1 and not _holiday_lane_set and pp<-100. and pp>-104.:
				await _shift_new_year_lane()
			if _art_tag.contains("coverage62"):_observe_geometry(pp)
			var air:Node=_root.get_node("StoryStage/MemoryPassage")
			if pp<3.7 and pp>.3 and not _road_checks.has("before"):
				_road_checks.before=true
				_queue_picture("00_approach")
				_check(bool(air.room_nodes.Tower.visible) and float(air.blend.Childhood)<.11,"preloaded scene/light exposed too soon")
			if pp<-25. and pp>-30. and not _road_checks.has("between"):
				_road_checks.between=true
				_queue_picture("02_between")
				_check(bool(air.room_nodes.Childhood.visible) and float(air.blend.Childhood)<.72,"the upcoming swing must still be in thick air")
			if not _screen_due.is_empty() and not _sending:
				await _save_next_picture()
			if not _score_only and not _art_tag.is_empty() and not _sending and is_instance_valid(_player) and _player.can_move:
				if _art_tag=="film_direction6" and pp< -20. and pp> -25. and not _looks.has("film_road"):
					await _film_walk("road",Vector3(5.65,4.1,-41.4),13.2)
				elif _art_tag=="film_direction6" and pp< -329. and pp> -333. and not _looks.has("film_glass"):
					await _film_walk("glass",Vector3(-.65,5.7,-356.),14.)
				elif _art_tag=="hall" and _story._chapter==&"EmptyHall" and float(air.blend[&"EmptyHall"])>.96 and not _looks.has("empty_hall"):
					await _art_look("empty_hall",Vector3(1.35,.72,-254.3))
					_stop_input()
					print("D3_HALL_QA F1/walk to silent hall; screenshot=",_snapshots.has("empty_hall"))
					return
				elif _art_tag.begins_with("cast4") and _story._chapter==&"EmptyHall" and float(air.blend[&"EmptyHall"])>.96 and not _looks.has("empty_hall"):
					await _art_look("empty_hall",Vector3(1.35,.72,-254.3))
				elif _art_tag.begins_with("cast4") and _seen.has(&"tea_pour") and _story._chapter==&"BusStop" and not _looks.has("liza_seated"):
					await _art_look("liza_seated",air.room_nodes.BusStop.to_global(Vector3(.1,.92,0.)))
				elif pp<-27. and pp>-33. and not _looks.has("side_sky") and not _art_tag.contains("weatherproof"):
					await _art_look("side_sky",Vector3(6.6,5.0,-39.))
				elif _story._chapter==&"Cemetery" and _captions.size()==26 and not _looks.has("grave"):
					await _art_look("grave",Vector3(-1.20,.85,-177.65))
				elif _seen.has(&"garages_slam") and not _looks.has("bottle_scale") and not _art_tag.contains("bottleproof"):
					await _art_look("bottle_scale",Vector3(-2.5,21.,-358.),true)
				elif pp<-337. and pp>-343. and _seen.has(&"bottle_reveal") and not _looks.has("water") and not _art_tag.contains("bottleproof"):
					await _art_look("water",Vector3(-1.7,5.1,-355.7))
			if _art_tag.begins_with("cast4_direction6") and not _sending and Input.is_action_pressed("move_forward"):
				for cutoff in [-21.5,-26.3,-31.6,-36.4,-327.,-333.,-340.,-345.]:
					var gate:=float(cutoff)
					if pp<=gate and pp>gate-1.2 and not _travel_taken.has(gate):
						_travel_taken[gate]=true
						var cam:=_player.get_viewport().get_camera_3d()
						var drift:Node3D=_root.get_node("StoryStage/SnowRoad/FloatingMemories/BeyondTheSwing")
						var target:=drift.global_position if gate>-100. else Vector3(0,2.8,-354.)
						var distance:=cam.global_position.distance_to(target)
						var incoming:Image=await _bridge.screenshot()
						if incoming:
							incoming.save_jpg(_frame_folder+"/moving_%03d.jpg"%absi(roundi(gate)),.94)
							print("D3_TRAVEL_FRAME ",gate," eye_distance=",distance," W_held=",Input.is_action_pressed("move_forward")," uv=",cam.unproject_position(target)," camera=",cam.global_position)
						break
			if _need_photo and not _sending:
				_need_photo=false
				await _liza_photo()
			if int(_seconds)/10>_output_time:
				_output_time=int(_seconds)/10
				var bodies:=[]
				for j in _player.get_slide_collision_count():
					var body:=_player.get_slide_collision(j).get_collider() as Node
					if body:bodies.append(str(body.get_path()))
				print("D3_PROGRESS ",int(_seconds)," p=",_player.global_position," stage=",_story._chapter," hint=",_player._hint_manual," yaw=",_player.rotation.y," W=",Input.is_action_pressed("move_forward")," body=",bodies)
			if not _take_folder.is_empty() and not _take_done:
				_record_finale_frame()

			_pump()
		_tick()
		await get_tree().physics_frame
		_seconds += Engine.time_scale / Engine.physics_ticks_per_second
	_stop_input()
	if not _take_folder.is_empty():
		var times:=FileAccess.open(_take_folder+"/take.csv",FileAccess.WRITE)
		if times:times.store_string("ms,player_x,player_y,player_z,fov,walk_allowed,forward_held,veil,sky_same\n"+"\n".join(_take_trace))
		print("D3_FINALE_TAKE ",_take_folder," frames=",_take_frame," W_held_during_choice=",_take_hold_w," attempted_look_back=",_take_turned)
		_check(_take_frame>=50 and _take_done,"finale recording did not include the road release")
	if _art_tag.contains("eyecheck"):_check(_eye_saved,"missing actual posed eyes video after gesture")
	if _art_tag.contains("weatherproof") or _art_tag.contains("garageproof"):_check(_weather_roundtrips.size()>=3,"missed reverse-view tests")
	if not _art_misses.is_empty():
		print("D3_RESAMPLE ",JSON.stringify(_art_misses))
	_check(_seconds < deadline, "timed out cue=%s position=%s prompt=%s" % [_seen.keys(), _player.global_position if is_instance_valid(_player) and _player.is_inside_tree() else "-", _story.get_prompt() if is_instance_valid(_story) else "-"])
	while SceneHandoff.busy:
		await get_tree().process_frame
	if _mcp_mode:
		var expected:Array=[]
		var ln:=preload("res://scenes/dreams/dream_3_lines.gd")
		for block in [ln.APARTMENT,ln.SWING,ln.BUS_STOP,ln.NEW_YEAR,ln.PHONE,ln.AT_THE_GRAVE,ln.FIRST_DRINK,ln.DINNER,ln.GARAGES,ln.DAUGHTER,ln.GUILT,ln.DEMON_INTRO,ln.DEMON_TEMPT,ln.DEMON_OFFER,ln.CLARIFY if clarify else [],ln.FATHER if want_father else ln.FAMILY]:
			for row in block:expected.append([row[0],row[1]])
		_check(expected==_captions,"captions: actual %d expected %d; exact order and speaker must match"%[_captions.size(),expected.size()])
		print("D3_VISIBILITY ",_view_checks," road=",_road_checks)
		print("D3_MCP_PROOF exact_lines=",_captions.size()," expected=",expected.size()," snapshots=",_snapshots)
	if _score_probe:
		_check(_score_probe.finish(_frame_folder + "/score.csv"), "score PCM dropped or not written")
		_score_probe = null
	_expect_cues(trust_demon)
	_check(GameState.red_room_answer == campaign_answer, "F1 override leaked into the campaign answer")
	_check(_seen.has(&"cube_taken") != _skip_cube, "cube is not truly optional")
	if _want_clarify and (_skip_cube or _mcp_mode):
		_check(_revisited_swing, "missed the backwards walk through the swings")
	_check(_seen.has(&"demon_frown") == clarify and _seen.has(&"demon_laugh") == clarify, "clarification availability or branch failed")
	var dest := get_tree().current_scene
	_check(_seen.has(&"father_path_walk")==want_father, "path to the father opened for the wrong choice")
	if want_father:
		# The authored swing scene closes this branch on its own outcome card.
		# Only the family's choice starts the domestic Morning 4 epilogue.
		var proper_card := is_instance_valid(dest) and dest.scene_file_path == ENDING
		_check(proper_card and GameState.last_ending == "father" and GameState.day == 3
			and GameState.snow_road_choice == GameState.SnowRoadChoice.FATHER, "father's swing did not commit its ending card")
		if proper_card:
			_check(dest.get("title_label").text == str(dest.OUTCOMES["father"]["title"]), "father's ending card has the wrong title")
	else:
		var spirits: bool = _campaign_attached and GameState.day3_routine.get("route", "") == "gates" and GameState.day3_routine.get("praised", false)
		var expected_phase := GameState.Phase.NIGHT if spirits else GameState.Phase.DAY
		_check(is_instance_valid(dest) and dest.scene_file_path == CHURCH and GameState.last_ending.is_empty()
			and GameState.day == 4 and GameState.phase == expected_phase and GameState.snow_road_choice == GameState.SnowRoadChoice.FAMILY,
			"family branch did not enter Day 4 with the remembered choice and correct phase")
		var morning := get_tree().get_first_node_in_group("player") as CharacterBody3D
		if _check(is_instance_valid(morning) and morning.can_move and not bool(morning.get("is_fading")), "Morning 4 player cannot move"):
			var spawn := dest.find_child("Пробуждение", true, false) as Node3D
			_check(is_instance_valid(spawn) and morning.global_position.distance_to(spawn.global_position) < 1.5, "Morning 4 awakening not at the bed")
	print("DREAM3_CASE trust=", "demon" if trust_demon else "angel", " father=", want_father,
		" clarify=", clarify, " skip_cube=", skip_cube, " reading=", reading,
		" time_sec=", int(_seconds), " cues=", _seen.keys())


func _tick() -> void:
	if _escape_round_trip_active or get_tree().paused:
		return
	if not is_instance_valid(_story):
		return
	if not _phone_escape_checked and _seen.has(&"phone_pickup") and not _seen.has(&"phone_hangup") and bool(_player._hint_manual):
		_phone_escape_checked = true
		_escape_round_trip()
		return
	_caption()
	var show_choices := _story.get_node_or_null("NarrativeChoices")
	if is_instance_valid(show_choices) and show_choices.visible:
		if not _choice_escape_checked:
			_choice_escape_checked = true
			_escape_round_trip(show_choices)
			return
		var options := show_choices.get_node("ChoiceRoot/BlackBacking/Choices")
		var after_clarify := _asked
		if _want_clarify and not after_clarify:
			if _click_option(options, 0):
				_asked = true
		else:
			var base_index := 0 if after_clarify else 1
			_click_option(options, base_index + (1 if _want_father else 0))
		return
	if not _player.can_move:
		var hold_w:=_art_tag.contains("film62_held") and _seen.has(&"father_ending") and not _seen.has(&"father_path_walk")
		_walk(hold_w)
		return
	if not _campaign_attached and not _pause_checked and _seen.has(&"cemetery_start"):
		_pause_checked = true
		_pause_round_trip()
		return
	if get_tree().paused:
		return
	var dest: Vector3
	var facing: Vector3
	var phone_done := _seen.has(&"cemetery_reveal")
	if _seen.has(&"father_ending"):
		dest = _mark(&"FatherEnd")
		facing = dest
		if _art_tag.contains("film62") and _mcp_mode and not _take_turned and _player.global_position.x>1.7 and not _sending:
			_take_turned=true
			_film_look_back()
			return
		if _sending and _art_tag.contains("film62") and _take_turned:return
	elif not phone_done and _seen.has(&"cube_fall") and not _skip_cube and not _seen.has(&"cube_taken"):
		facing = _mark(&"Cube")
		dest = Vector3(facing.x, 0.0, facing.z + .8)
	elif _want_clarify and (_skip_cube or _mcp_mode) and not _revisited_swing and _seen.has(&"swing_passed"):
		dest = _mark(&"Swing") + Vector3(0, 0, 10.)
		facing = dest
		_revisited_swing = _player.global_position.z > dest.z - 1.0
	elif not phone_done:
		facing = _mark(&"Phone")
		dest = Vector3(facing.x, 0.0, facing.z + 1.25)
	elif _player.global_position.z > _mark(&"Phone").z - 2.7:
		# Round the real cabinet rather than walking through its collider.
		dest = Vector3(-1.3, 0.0, _mark(&"Phone").z - 3.15)
		if _player.global_position.x > -.80:
			dest.z = maxf(_player.global_position.z, _mark(&"Phone").z + .65)
		facing = dest
	else:
		facing = _mark(&"Glass")
		dest = Vector3(facing.x, 0.0, facing.z + 1.6)
	var prompt := String(_story.get_prompt())
	var want_interact := not prompt.is_empty() and (not _skip_cube or not prompt.contains("кубик"))
	if want_interact and not bool(_player.get("_hint_manual")):
		_walk(false)
		_tap()
		return
	if _reading and bool(_player.get("_hint_manual")):
		_walk(false)
		return
	if (_holiday_run or _art_tag.contains("nyproof")) and _holiday_lane_set and _player.global_position.z>-116. and _player.global_position.z<-101.:
		dest.x=_player.global_position.x
	elif absf(_step_lane)>.025 and not _seen.has(&"father_ending") and absf(dest.z-_player.global_position.z)>8.0 and (not phone_done or _player.global_position.z<_mark(&"Phone").z-3.2):
		dest.x=_step_lane
	var delta := dest - _player.global_position
	delta.y = 0.0
	if delta.length() < .4:
		delta = facing - _player.global_position
		_walk(false)
	else:
		_walk(true)
	var target_yaw:=atan2(-delta.x, -delta.z)
	if not _mcp_mode:_player.rotation.y=target_yaw
	elif not _sending and _queued.is_empty() and Time.get_ticks_msec()>_steer_cooldown:
		var change:=wrapf(target_yaw-_player.rotation.y,-PI,PI)
		if absf(change)>.025:
			_steer_cooldown=Time.get_ticks_msec()+115
			_queued.append({"event_type":"mouse_motion","event_data":{"relative":{"x":-clampf(change,-1.6,1.6)/(_player.mouse_sensitivity*TapePreferences.look),"y":0.}}})


func _score_backtrack_swing() -> void:
	# In audio-only headless tests, use real W/S events instead of relying on
	# display-dependent large mouse deltas to turn through 180 degrees.
	while _sending:await get_tree().process_frame
	_sending = true
	_queued.clear()
	_forward = false
	_score_probe.sample(_player.global_position.z, "backtrack_swing_start")
	await _send_events([_evkey(KEY_W,false),_evkey(KEY_S,true)])
	var target := _mark(&"Swing").z + 9.0
	for i in 420:
		await _qa_frame()
		if _player.global_position.z > target:
			_revisited_swing = true
			break
	await _send_events([_evkey(KEY_S,false)])
	_score_probe.sample(_player.global_position.z, "backtrack_swing_end")
	_sending = false
	if not _revisited_swing:
		_check(false, "headless runtime backtrack key did not reach the previous memory")
		_revisited_swing = true # proceed to collect the rest of the audio trace


func _swing_camera_in_world(location:float)->void:
	while _sending:await get_tree().process_frame
	_sending=true
	_queued.clear()
	_forward=false
	await _send_events([_evkey(KEY_W,false)])
	var origin:=_player.global_position
	var yaw:float=_player.rotation.y
	var pitch:float=_player.head.rotation.x
	# The same live camera sees the forward pocket and remaining fog
	# behind it; the test reverses across each side of the actual boundary.
	await _art_mouse(yaw+PI*.95,pitch)
	await _send_events([_evkey(KEY_W,true)])
	for i in 21:await get_tree().physics_frame
	await _send_events([_evkey(KEY_W,false)])
	var backed:Vector3=_player.global_position
	for i in 3:await get_tree().process_frame
	await _art_mouse(yaw,pitch)
	print("D3_WEATHER_RETURN ",location," forward=",origin," reverse=",backed)
	_sending=false


func _shift_new_year_lane()->void:
	_holiday_lane_set=true
	while _sending:await get_tree().process_frame
	_sending=true
	_queued.clear()
	_forward=false
	await _send_events([_evkey(KEY_W,false)])
	await _art_mouse(0.,0.)
	var key:=KEY_A if _step_lane<_player.global_position.x else KEY_D
	await _send_events([_evkey(key,true)])
	for i in 35:
		if (key==KEY_A and _player.global_position.x<=_step_lane) or (key==KEY_D and _player.global_position.x>=_step_lane):break
		await get_tree().physics_frame
	await _send_events([_evkey(key,false)])
	_check(absf(_player.global_position.x-_step_lane)<.48,"MCP strafe did not reach requested holiday lane")
	print("D3_HOLIDAY_LANE ",_player.global_position," requested=",_step_lane)
	_sending=false


func _caption() -> void:
	if _mcp_mode and _want_father and not _held_read and is_instance_valid(_player) and _story._chapter==&"FirstApartment" and bool(_player._hint_manual):
		if _hold_start<0.:
			_hold_start=_seconds
			_hold_actor_pos=_player.global_position
			_hold_hint=str(_player._hint_full_text)
		if _seconds-_hold_start<7.0:return
		_held_read=true
		_check(_player._hint_full_text==_hold_hint,"unacknowledged caption auto-advanced")
		_check(not _seen.has(&"swing_start") and _player.global_position.z>_mark(&"FirstApartment").z,"held W skipped through first memory")
		print("D3_HOLD kept caption 7s while W held, barrier reached ", _player.global_position)
	if _e_down:
		_e_down = false
		_key(false)
	if not bool(_player.get("_hint_manual")):
		_wait_line = 0.0
		return
	var serial := int(_player.get("_hint_serial"))
	if serial != _line:
		_line = serial
		_wait_line = 0.0
	var hint := _player.get("hint_label") as Label
	_wait_line += Engine.time_scale / Engine.physics_ticks_per_second
	if _reading:
		# Play in order at normal speed. Give each full line enough time
		# to read (not mere machine dispatch or instant text).
		var body: String = _player.get("_hint_full_text")
		var read_for := 2.9 + float(body.length()) / 14.
		if _story and _seen.has(&"phone_pickup") and not _seen.has(&"phone_hangup"):
			read_for=1.90+float(body.length())/17.
		var reveal: Variant = _player.get("_hint_reveal")
		if reveal.is_active():
			_wait_line = 0.0
		elif _wait_line >= read_for:
			_tap()
	elif _wait_line >= .17:
		_tap()


func _tap() -> void:
	if _e_down or _seconds < _e_next:
		return
	_e_down = true
	_e_next = _seconds + .12
	_key(true)


func _key(down: bool) -> void:
	if _mcp_mode:
		_queued.append(_evkey(KEY_E,down))
		return
	var key := InputEventKey.new()
	key.physical_keycode = KEY_E
	key.pressed = down
	Input.parse_input_event(key)


func _stop_input() -> void:
	_walk(false)
	if _e_down:
		_key(false)
		_e_down = false


func _click_option(options: Node, index: int) -> bool:
	var button := options.get_node_or_null("Response%02d" % index) as Button
	if not is_instance_valid(button) or button.disabled:
		return false
	if _mcp_mode:
		if _sending or not _queued.is_empty():return false
		_queued.append({"event_type":"click_node","event_data":{"node_path":str(button.get_path())}})
	else:button.pressed.emit()
	return true


func _escape_round_trip(choice: Node = null) -> void:
	_escape_round_trip_active = true
	_walk(false)
	if _mcp_mode:
		while _sending:
			await get_tree().process_frame
		_sending = true
	var mouse_before := Input.mouse_mode
	var movable := bool(_player.can_move)
	var look := bool(_player._look_enabled)
	var cue_count := _seen.size()
	var result := int(_story._outcome)
	var caption := int(_player._hint_serial)
	await _press_escape()
	var pause_layer := get_tree().get_first_node_in_group(&"gameplay_pause_menu")
	_check(get_tree().paused and is_instance_valid(pause_layer) and pause_layer.is_pause_open(), "physical Escape failed to open Dream 3 pause in a locked beat")
	if get_tree().paused:
		await _press_escape()
	_check(not get_tree().paused and _player.can_move == movable and _player._look_enabled == look
		and Input.mouse_mode == mouse_before, "Escape changed the dream control lock or mouse capture")
	_check(_seen.size() == cue_count and int(_story._outcome) == result and int(_player._hint_serial) == caption,
		"Escape advanced the dream dialogue/branch")
	if choice != null:
		_check(is_instance_valid(choice) and choice.visible, "Escape dismissed the mandatory Dream 3 choice")
	if _mcp_mode:
		_sending = false
	_escape_round_trip_active = false


func _press_escape() -> void:
	if _mcp_mode:
		await _send_events([_evkey(KEY_ESCAPE, true), _evkey(KEY_ESCAPE, false)])
	else:
		for down in [true, false]:
			var key := InputEventKey.new()
			key.keycode = KEY_ESCAPE
			key.physical_keycode = KEY_ESCAPE
			key.pressed = down
			Input.parse_input_event(key)
			await get_tree().process_frame
	for frame in 2:
		await get_tree().process_frame


func _pause_round_trip() -> void:
	_walk(false)
	var before := _seen.size()
	if _mcp_mode:
		while _sending:await get_tree().process_frame
		_sending=true
		await _send_events([_evkey(KEY_F1,true),_evkey(KEY_F1,false)])
	else:DebugMenu.toggle_menu(true)
	await get_tree().process_frame
	await get_tree().process_frame
	_check(get_tree().paused and not _player.can_move and _seen.size() == before, "F1 did not pause the route")
	if _score_probe:
		_score_probe.sample(_player.global_position.z, "F1_pause")
		await get_tree().create_timer(.42, true, false, true).timeout
		_score_probe.sample(_player.global_position.z, "F1_paused")
	if _mcp_mode:
		await _send_events([_evkey(KEY_F1,true),_evkey(KEY_F1,false)])
		for i in 3:await get_tree().process_frame
		_sending=false
	else:DebugMenu.toggle_menu(false)
	_check(not get_tree().paused and _player.can_move, "F1 did not restore movement during route")
	if _score_probe:
		_score_probe.sample(_player.global_position.z, "F1_resume")


func _expect_cues(trust_demon: bool) -> void:
	var required: Array = [&"apartment_start", &"cube_fall", &"swing_start", &"bus_stop_tea",
		&"new_year_flash", &"phone_pickup", &"phone_hangup", &"cemetery_reveal", &"cemetery_exit_open",
		&"first_drink_start", &"bottle_distant", &"dinner_start", &"empty_hall_start",
		&"garage_voice_7", &"garages_slam", &"bottle_reveal", &"glass_ready", &"bottle_reached", &"glass_touch", &"bottle_guilt",
		&"demon_start_demon" if trust_demon else &"demon_start_angel", &"father_offer",
		&"father_ending" if _want_father else &"family_ending"]
	for cue in required:
		_check(_seen.get(cue, 0) == 1, "required cue missing/repeated: " + String(cue))
	for cue in _seen:
		_check(int(_seen[cue]) == 1, "cue repeated: " + String(cue))


func _mark(id: StringName) -> Vector3:
	return (_story.get_node(NodePath(String(id))) as Node3D).global_position


func _check(ok: bool, description: String) -> bool:
	if not ok:
		_issues.append(description)
		print("DREAM3_FAIL ", description)
	return ok


func _begin_audio_check()->void:
	# Record the engine mix without touching the desktop output. The QA app
	# uses Dummy; the same mix is tapped before the driver discards it.
	_audio_bus=AudioServer.get_bus_index("Master")
	if _audio_bus<0:return
	_audio_capture=AudioEffectCapture.new()
	_audio_capture.buffer_length=20.0
	AudioServer.add_bus_effect(_audio_bus,_audio_capture)
	_audio_origin=Time.get_ticks_msec()
	_audio_output=FileAccess.open(_frame_folder+"/mix.wav",FileAccess.WRITE)
	if not _audio_output:return
	_audio_output.store_string("RIFF")
	_audio_output.store_32(0)
	_audio_output.store_string("WAVEfmt ")
	_audio_output.store_32(16)
	_audio_output.store_16(1)
	_audio_output.store_16(1)
	var rate:=int(AudioServer.get_mix_rate()*.5)
	_audio_output.store_32(rate)
	_audio_output.store_32(rate*2)
	_audio_output.store_16(2)
	_audio_output.store_16(16)
	_audio_output.store_string("data")
	_audio_output.store_32(0)


func _flush_audio_check()->void:
	if not _audio_output or not _audio_capture:return
	var count:=_audio_capture.get_frames_available()
	if count<2:return
	var chunk:=_audio_capture.get_buffer(count-(count%2))
	var bytes:=PackedByteArray()
	bytes.resize(chunk.size())
	var offset:=0
	for i in range(0,chunk.size(),2):
		var level:=(chunk[i].x+chunk[i].y+chunk[i+1].x+chunk[i+1].y)*.25
		bytes.encode_s16(offset,roundi(clampf(level,-1.,1.)*32767.))
		offset+=2
	_audio_output.store_buffer(bytes)
	_audio_bytes+=bytes.size()


func _end_audio_check()->void:
	if not _audio_output:return
	_flush_audio_check()
	_audio_output.seek(4)
	_audio_output.store_32(36+_audio_bytes)
	_audio_output.seek(40)
	_audio_output.store_32(_audio_bytes)
	_audio_output.close()
	_audio_output=null
	var f:=FileAccess.open(_frame_folder+"/mix_marks.csv",FileAccess.WRITE)
	if f:f.store_string("ms,sample,cue\n"+"\n".join(_audio_times))
	print("D3_MIX ",_frame_folder," bytes=",_audio_bytes," discarded=",_audio_capture.get_discarded_frames()," times=",_audio_times.size())
	_check(_audio_bytes>80000 and _audio_times.size()>20,"missing actual mixer samples or timestamps")
	_check(_audio_capture.get_discarded_frames()==0,"audio samples lost while capturing the real mix")


func _observe_geometry(z:float)->void:
	const gates:= [-5.0,-10.8,-18.0,-42.,-46.,-52.,-71.5,-76.,-83.,
		-104.,-109.,-115.,-144.,-149.,-158.,-168.5,-173.,-183.,
		-196.,-200.,-209.,-225.,-229.,-236.,-246.,-250.,-258.,-270.,-297.,-321.]
	for gate in gates:
		if z<gate and z>gate-.52 and not _geometry_zones.has(gate):
			_geometry_zones[gate]=true
			_queue_picture("road_%03d"%absi(roundi(gate)))


func _queue_picture(label:String)->void:
	if _score_only:return
	var view:=_player.get_viewport().get_camera_3d()
	_screen_due.append({"label":label,"caption":_captions.size(),"phase":str(_story._chapter),
		"pos":_player.global_position,"cam":view.global_transform,"fov":view.fov,
		"unveiled":_seen.has(&"bottle_reveal"),"ms":Time.get_ticks_msec()})


func _save_next_picture()->void:
	_sending=true
	var order:Dictionary=_screen_due.pop_front()
	var img:Image=await _bridge.screenshot()
	var view:=_player.get_viewport().get_camera_3d()
	var this_pos:=_player.global_position
	var misphase:bool=(order.label in ["garages_before_slam","garages_slam"] and not order.unveiled and _seen.has(&"bottle_reveal"))
	if not img or img.get_width()<100 or order.caption!=_captions.size() or this_pos.distance_to(order.pos)>1.26 or misphase:
		_art_misses.append({"label":order.label,"phase":order.phase,"caption":order.caption,"from":str(order.pos),"to":str(this_pos)})
	elif img.save_jpg(_frame_folder+"/"+str(order.label)+".jpg",.94)==OK:
		_snapshots[order.label]=img.get_size()
		print("D3_CAPTURE ",order.label," pos=",this_pos," cam=",view.global_transform," fov=",view.fov," phase=",order.phase)
	_sending=false


func _begin_finale_take()->void:
	if not _take_folder.is_empty():return
	_take_folder=_frame_folder+"/live_finale"
	DirAccess.make_dir_recursive_absolute(_take_folder)
	Engine.time_scale=1.
	_take_started=Time.get_ticks_msec()


func _record_finale_frame()->void:
	var elapsed:=Time.get_ticks_msec()-_take_started
	if elapsed<_take_frame*1000./15.:return
	# A hidden macOS window renders on demand even while the HUD is static.
	RenderingServer.force_draw(true,0.0)
	var pic:=get_viewport().get_texture().get_image()
	if not pic or pic.is_empty():return
	pic.resize(800,450,Image.INTERPOLATE_BILINEAR)
	pic.save_jpg(_take_folder+"/%04d.jpg"%_take_frame,.92)
	var p:=_player.global_position
	var cam:=get_viewport().get_camera_3d()
	var passage:Node=_root.get_node("StoryStage/MemoryPassage")
	var wind_w:=Input.is_action_pressed("move_forward")
	if _seen.has(&"father_ending") and not _seen.has(&"father_path_walk"):
		_take_hold_w=_take_hold_w or wind_w
		_check(p.distance_to(_take_hold_start)<.095,"W moved the player before the fog path became ready")
	_take_trace.append("%d,%.4f,%.4f,%.4f,%.3f,%d,%d,%.3f,%d"%[elapsed,p.x,p.y,p.z,cam.fov,
		int(_player.can_move),int(wind_w),passage.father_cover,int(passage.air.background_mode==Environment.BG_SKY)])
	_take_frame+=1
	if _seen.has(&"father_path_walk") and p.x>2.5:_take_done=true


func _film_look_back()->void:
	_sending=true
	_queued.clear()
	await _send_events([_evkey(KEY_W,false)])
	_forward=false
	var yaw:=_player.rotation.y
	var pitch:float=_player.head.rotation.x
	for i in 7:
		await _art_mouse(yaw+2.17*float(i+1)/7.,pitch)
	for i in 6:
		await get_tree().process_frame
	for i in 7:
		await _art_mouse(yaw+2.17*(1.-float(i+1)/7.),pitch)
	_sending=false


func _evkey(code:int,down:bool)->Dictionary:
	return {"event_type":"key","event_data":{"keycode":code,"physical_keycode":code,"pressed":down}}

func _send_events(e:Array)->void:
	var response:Dictionary=await _bridge._send("input.simulate",{"events":e,"summary":true})
	if not bool(response.get("success",false)):_check(false,"MCP input failed: "+str(response))

func _pump()->void:
	if _sending or _queued.is_empty():return
	_sending=true
	var events:=_queued.duplicate()
	_queued.clear()
	await _send_events(events)
	_sending=false

func _walk(down:bool)->void:
	if not _mcp_mode:
		if down:Input.action_press("move_forward")
		else:Input.action_release("move_forward")
		return
	if _forward!=down or (down and not Input.is_action_pressed("move_forward") and Time.get_ticks_msec()>_walk_refresh):
		_walk_refresh=Time.get_ticks_msec()+550
		_forward=down
		_queued.append(_evkey(KEY_W,down))

func _art_mouse(yaw:float,pitch:float)->void:
	var scale:float=_player.mouse_sensitivity*TapePreferences.look
	await _send_events([{"event_type":"mouse_motion","event_data":{"relative":{"x":-wrapf(yaw-_player.rotation.y,-PI,PI)/scale,"y":-(pitch-_player.head.rotation.x)/scale}}}])
	for i in 3:await get_tree().process_frame

## Continuous in-game takes. W (and a real mouse look) are sent to Runtime MCP.
## The player's own rendered viewport supplies frames; no free camera/teleport.
func _film_walk(part:String,focus:Vector3,metres:float)->void:
	_looks["film_"+part]=true
	_sending=true
	_queued.clear()
	var before_scale:=Engine.time_scale
	var yaw:float=_player.rotation.y
	var pitch:float=_player.head.rotation.x
	var origin:=_player.global_position
	var folder:=_frame_folder+"/film_"+part
	DirAccess.make_dir_recursive_absolute(folder)
	await _send_events([_evkey(KEY_W,false),_evkey(KEY_E,false)])
	var eye:=_player.get_viewport().get_camera_3d()
	var aim:=eye.global_position.direction_to(focus)
	var shot_yaw:=atan2(-aim.x,-aim.z)*(.76 if part=="road" else 1.)
	var shot_pitch:=asin(clampf(aim.y,-1.,1.))
	await _art_mouse(shot_yaw,shot_pitch)
	Engine.time_scale=1.
	await _send_events([_evkey(KEY_W,true)])
	var n:=0
	var tick:=Time.get_ticks_msec()
	var elapsed:=0
	var trace:=PackedStringArray()
	while origin.distance_to(_player.global_position)<metres and elapsed<6200:
		await get_tree().process_frame
		elapsed=Time.get_ticks_msec()-tick
		if elapsed<n*1000./15.:continue
		var im:=get_viewport().get_texture().get_image()
		if not im or im.is_empty():continue
		im.resize(720,428,Image.INTERPOLATE_BILINEAR)
		im.save_jpg(folder+"/%04d.jpg"%n,.95)
		var d:=eye.global_position.distance_to(focus)
		trace.append("%d,%.4f,%.4f"%[elapsed,_player.global_position.z,d])
		if n%17==0 and n>0:
			aim=eye.global_position.direction_to(focus)
			shot_yaw=lerp_angle(_player.rotation.y,atan2(-aim.x,-aim.z),.19)
			shot_pitch=lerpf(_player.head.rotation.x,asin(clampf(aim.y,-1.,1.)),.21)
			await _art_mouse(shot_yaw,shot_pitch)
		n+=1
	await _send_events([_evkey(KEY_W,false)])
	_forward=false
	Engine.time_scale=before_scale
	await _art_mouse(yaw,pitch)
	var f:=FileAccess.open(folder+"/take.csv",FileAccess.WRITE)
	f.store_string("\n".join(trace))
	print("D3_MOTION_TAKE ",part," frames=",n," metres=",origin.distance_to(_player.global_position)," W + Runtime MCP mouse, live camera")
	_sending=false

func _art_look(id:String,aim:Vector3,wait_for_bottle:=false)->void:
	# A person stops and turns their head, not a staged replacement camera.
	_looks[id]=true
	_sending=true
	var orig_yaw:float=_player.rotation.y
	var orig_pitch:float=_player.head.rotation.x
	await _send_events([_evkey(KEY_W,false),_evkey(KEY_E,false)])
	_forward=false
	if wait_for_bottle:
		for f in 650:
			if _seen.has(&"bottle_reveal"):break
			await get_tree().physics_frame
		for f in 20:await get_tree().physics_frame
	var direction:Vector3=_player.get_viewport().get_camera_3d().global_position.direction_to(aim)
	await _art_mouse(atan2(-direction.x,-direction.z),asin(clampf(direction.y,-1.,1.)))
	var shot:Image=await _bridge.screenshot()
	if _check(shot!=null and shot.get_width()>100,"MCP art camera failed: "+id):
		shot.save_jpg(_frame_folder+"/"+id+".jpg",.95)
		_snapshots[id]=shot.get_size()
		print("D3_ART_LOOK ",id," pos=",_player.global_position," yaw=",_player.rotation.y," pitch=",_player.head.rotation.x)
	if _art_tag.begins_with("cast4_direction"):
		await _art_reference(id)
	await _art_mouse(orig_yaw,orig_pitch)
	_sending=false


## Additional matched stills, distinct from the real moving-player pictures:
## measured pre-pass body position and orientation; the same camera lens is
## used for one supplemental snapshot only. No Player transform is changed.
func _art_reference(id:String)->void:
	var matched:={
		"side_sky":[Vector3(0,.000482,-27.15328),-.6777203,.31822559],
		"liza_seated":[Vector3(.651784,.000482,-75.37883),.54823273,-.16610245],
		"grave":[Vector3(-1.329043,.000482,-173.3797),-.04144677,-.23331392],
		"empty_hall":[Vector3(-.099727,.000482,-248.8511),-.34128505,-.21723315],
		"bottle_scale":[Vector3(-.328039,.000482,-322.3917),.08965433,.65349919],
		"water":[Vector3(-.185539,.000482,-337.2523),.11865541,.304526]}
	if not matched.has(id):return
	var stage=_root.get_node("StoryStage")
	if id=="liza_seated":
		var miss:float=stage.get_meta(&"scarf_contact_error_m",99.)
		var wife=stage.bottle.get_node("BehindGlass/Liza")
		_check(stage.receiving.scarf_mode==2 and stage.young.scarf_mode==0 and wife.scarf_mode==2 and miss<.03,"scarf handover invalid: "+str(miss))
		_check(wife._mat.get_shader_parameter("scarf_pigment")==stage.receiving._mat.get_shader_parameter("scarf_pigment"),"different cloth at finale")
		print("D3_SCARF_PROOF real_metres_between_hand_and_neck=",miss," worn_at_shelter=",stage.receiving.scarf_mode," glass=",wife.scarf_mode," donor=",stage.young.scarf_mode)
	var old:Camera3D=_player.get_viewport().get_camera_3d()
	var temp:=Camera3D.new();temp.fov=old.fov;temp.keep_aspect=old.keep_aspect;temp.near=old.near;temp.far=old.far
	_root.add_child(temp)
	var pose:Array=matched[id]
	temp.global_position=pose[0]+Vector3.UP*(old.global_position.y-_player.global_position.y)
	temp.rotation=Vector3(pose[2],pose[1],0.)
	temp.make_current()
	for step in 3:await get_tree().process_frame
	var shot:Image=await _bridge.screenshot()
	if shot:shot.save_jpg(_frame_folder+"/matched_"+id+".jpg",.95)
	if id in ["liza_seated","water"]:
		# Supplementary detail from the same rendered moment, not a walking frame.
		var actor=stage.receiving if id=="liza_seated" else stage.bottle.get_node("BehindGlass/Liza")
		var neck:Vector3=actor.paper_pin_world(actor.scarf_pin())
		var side:Vector3=old.global_position-neck;side.y=0.
		temp.global_position=neck+side.normalized()*1.70+Vector3.UP*.08
		temp.look_at(neck-Vector3.UP*.13)
		for step in 5:await get_tree().process_frame
		var detail:Image=await _bridge.screenshot()
		if detail:detail.save_jpg(_frame_folder+"/detail_scarf_"+id+".jpg",.95)
	old.make_current();temp.queue_free()
	
func _bake_print()->void:
	# The photos in two separate dreams must always agree, including in an
	# exported build. Store the one exposed frame as native, lossless texture.
	var photo_path:="res://assets/dream3/family_photo.jpg"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("photo_draft="):photo_path=arg.trim_prefix("photo_draft=")
	var original:=Image.load_from_file(ProjectSettings.globalize_path(photo_path))
	if not _check(original!=null and original.get_size()==Vector2i(512,588),"not a Liza camcorder exposure"):return
	var print_texture:=PortableCompressedTexture2D.new()
	print_texture.keep_compressed_buffer=true
	print_texture.create_from_image(original,PortableCompressedTexture2D.COMPRESSION_MODE_LOSSLESS)
	var native_path:="res://assets/dream3/family_print.res"
	if photo_path.begins_with("/tmp/"):native_path="/tmp/dream3-recheck-family_print.res"
	var baked:=ResourceSaver.save(print_texture,native_path)
	_check(baked==OK,"cannot bake the real photograph for both dreams")
	print("D3_BAKED_PRINT ",baked," ",print_texture.get_size())


func _frame_print(boot:Node)->void:
	# Isolated still of the actual photo resource in the Dream 0 apartment,
	# separate from the two input-only route playthroughs and labeled as such.
	var state:=preload("res://scenes/dreams/dream_0.tscn").get_state()
	var lighting:=WorldEnvironment.new()
	for i in state.get_node_count():
		if state.get_node_type(i)!=&"WorldEnvironment":continue
		for j in state.get_node_property_count(i):
			if state.get_node_property_name(i,j)==&"environment":
				lighting.environment=state.get_node_property_value(i,j)
	boot.add_child(lighting)
	var apartment:=preload("res://scenes/dreams/dream_0/apartment.tscn").instantiate()
	boot.add_child(apartment)
	var print_mesh:=apartment.get_node("FadedPhoto") as MeshInstance3D
	var mat:ShaderMaterial=print_mesh.mesh.material
	var texture:Texture2D=mat.get_shader_parameter("print_texture")
	_check(texture.resource_path=="res://assets/dream3/family_print.res" and texture.get_width()==512, "original Dream 0 frame does not use Liza's in-camera shot")
	var cached:=texture.get_image()
	var jpeg:=Image.load_from_file(ProjectSettings.globalize_path("res://assets/dream3/family_photo.jpg"))
	_check(cached and jpeg and cached.get_size()==jpeg.get_size(), "photo import mismatch")
	if cached and jpeg:
		var first:=cached.get_pixel(168,246)
		var second:=jpeg.get_pixel(168,246)
		var other:=cached.get_pixel(350,165)
		var orig:=jpeg.get_pixel(350,165)
		_check(absf(first.r-second.r)+absf(first.g-second.g)+absf(first.b-second.b)<.08 and absf(other.r-orig.r)+absf(other.g-orig.g)+absf(other.b-orig.b)<.08, "old JPG is still cached")
	var cam:=Camera3D.new()
	cam.fov=41
	boot.add_child(cam)
	cam.global_position=print_mesh.global_position+Vector3(.025,.012,.63)
	cam.look_at(print_mesh.global_position)
	cam.make_current()
	for f in 12:await get_tree().process_frame
	var img:Image=await _bridge.screenshot()
	if _check(img!=null and img.get_width()>100,"MCP failed to screenshot the original photo frame"):
		img.save_jpg(_frame_folder+"/dream0_wall_frame.jpg",.93)
		print("D3_FRAME_PROOF ",texture.resource_path," ",texture.get_size()," mcp=",img.get_size())


func _preview_photo_in_both_dreams(boot:Node)->void:
	var input_photo:Texture2D=preload("res://assets/dream3/family_print.res")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("photo_draft="):
			var image:=Image.load_from_file(arg.trim_prefix("photo_draft="))
			if image and image.get_size()==Vector2i(512,588):input_photo=ImageTexture.create_from_image(image)
	var env=WorldEnvironment.new()
	var e:=Environment.new()
	e.background_mode=Environment.BG_COLOR
	e.background_color=Color("#202938")
	e.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color=Color("#d3c7bd")
	e.ambient_light_energy=.72
	env.environment=e
	boot.add_child(env)
	var apartment:=preload("res://scenes/dreams/dream_0/apartment.tscn").instantiate()
	boot.add_child(apartment)
	var print_mesh:=apartment.get_node("FadedPhoto") as MeshInstance3D
	var print_mat:=print_mesh.mesh.material.duplicate() as ShaderMaterial
	print_mat.set_shader_parameter("print_texture",input_photo)
	print_mesh.material_override=print_mat
	var ca:=Camera3D.new()
	ca.fov=41.
	boot.add_child(ca)
	ca.global_position=print_mesh.global_position+Vector3(.025,.012,.63)
	ca.look_at(print_mesh.global_position)
	ca.make_current()
	for f in 10:await get_tree().process_frame
	var shot:Image=await _bridge.screenshot()
	if _check(shot!=null,"Dream 0 photo composition missing"):shot.save_jpg(_frame_folder+"/dream0_photograph.jpg",.95)
	apartment.queue_free()
	var bottle:=preload("res://scenes/dreams/snow_road/bottle.gd").new()
	boot.add_child(bottle)
	bottle.reveal_signature()
	bottle.preview_fully_exposed_for_qa()
	var card:MeshInstance3D=bottle.orbit.get_node("ChristmasPhotograph")
	bottle.orbit.show()
	bottle.set_process(false)
	# Look from inside the same glass, not a re-created card.
	var card_mat:=card.get_active_material(0).duplicate() as Material
	var held_image:Texture2D
	if card_mat is ShaderMaterial:
		card_mat.set_shader_parameter("faded_map",input_photo)
		held_image=card_mat.get_shader_parameter("faded_map")
	else:
		card_mat.albedo_texture=input_photo
		held_image=card_mat.albedo_texture
	card.material_override=card_mat
	ca.fov=43.
	ca.global_position=card.global_position+card.global_basis.z.normalized()*1.04+card.global_basis.x.normalized()*.12
	ca.look_at(card.global_position)
	for f in 10:await get_tree().process_frame
	var in_glass:Image=await _bridge.screenshot()
	if _check(in_glass!=null,"bottle photo composition missing"):in_glass.save_jpg(_frame_folder+"/bottle_photograph.jpg",.95)
	_check(held_image==print_mat.get_shader_parameter("print_texture"),"different photo texture references")
	print("D3_PRINTS verified candidate in both actual geometry/materials: ",input_photo.get_size())


func _liza_photo()->void:
	# Use the screen's actual live episode. Only this second, in-world camera
	# sees what Liza saw; do not change player look, character or position.
	var st:Node=_root.get_node("StoryStage")
	var v:=SubViewport.new()
	v.size=Vector2i(512,588)
	v.world_3d=_root.get_world_3d()
	v.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	add_child(v)
	var c:=Camera3D.new()
	v.add_child(c)
	c.fov=82.
	c.cull_mask=st.LIZA_PHOTO_MASK
	c.global_transform=st.family_photo_camera.global_transform
	c.make_current()
	for i in 3:
		await get_tree().process_frame
		RenderingServer.force_draw(false)
	RenderingServer.force_sync()
	var im:=v.get_texture().get_image()
	if im and not im.is_empty():
		im.save_jpg(_frame_folder+"/liza_in_camera.jpg",.92)
		print("D3_LIZA_PHOTO ",im.get_size()," drawn from camcorder")
	_check(st.holiday_camera_actor.visible,"photo hide leaked into the real player camera")
	v.queue_free()
