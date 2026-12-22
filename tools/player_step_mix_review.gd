extends Node
## A fresh game through the actual Runtime MCP F1 menu/keys per location.
## Compare the real stereo mixer PCM of steps and the existing wind bed.
const Bridge := preload("res://tools/tape_mcp_probe.gd")
const DEFAULT_RUN := ["church_nave","church_yard","church_day1_morning","dream_1_walk","dream_1_axe","dream_4"]

var bridge := Bridge.new()
var bad := false


func _ready() -> void:
	process_mode=Node.PROCESS_MODE_ALWAYS
	run.call_deferred()


func run() -> void:
	get_tree().current_scene = null
	var boot := Node.new()
	boot.name = "StepReviewBoot"
	get_tree().root.add_child(boot)
	get_tree().current_scene = boot
	if not await bridge.open(self):
		get_tree().quit(2)
		return
	var chosen := OS.get_cmdline_user_args()
	for path in (DEFAULT_RUN if chosen.is_empty() else Array(chosen)):
		await check_location(path)
	print("PLAYER_FOLEY_REVIEW ", "FAIL" if bad else "OK")
	get_tree().quit(1 if bad else 0)


func check_location(id: String) -> void:
	var entry: Dictionary = {}
	for item in DebugMenu._locations:
		if item.id == id:
			entry = item
			break
	var old := get_tree().current_scene
	if not DebugMenu._menu_open:
		await key(KEY_F1, true, true)
	for i in 7: await get_tree().process_frame
	if entry.is_empty() or not DebugMenu._menu_open:
		fail("missing F1 entry: " + id)
		return
	# The debug panel retains its last typed query across scene switches.
	DebugMenu._search.clear()
	DebugMenu._search.text_changed.emit("")
	await get_tree().process_frame
	var search_node := str(DebugMenu._search.get_path())
	await input([{"event_type":"send_text","event_data":{"text":str(entry.title),"node_path":search_node}}])
	for i in 4: await get_tree().process_frame
	var pressed := false
	for button in DebugMenu._list_vbox.find_children("*","Button",true,false):
		if button.text == entry.title and button.is_visible_in_tree():
			await input([{"event_type":"click_node","event_data":{"node_path":str(button.get_path())}}])
			pressed = true
			break
	if not pressed:
		fail("could not select F1 location: " + id)
		return
	var clock := Time.get_ticks_msec()
	while old == get_tree().current_scene or DebugMenu._jump_in_progress or SceneHandoff.busy:
		if Time.get_ticks_msec()-clock>12000:
			fail("scene did not arrive: " + id)
			return
		await get_tree().process_frame
	var scene := get_tree().current_scene
	var player := get_tree().get_first_node_in_group("player") as CharacterBody3D
	if not player or (await bridge.read_node(player)).is_empty():
		fail("MCP did not find Player: " + id)
		return
	var steps := player.get_node("GroundFootsteps") as AudioStreamPlayer3D
	var bed := scene.get_node_or_null("Окружение/Ветер")
	if not bed:
		bed = scene.find_child("DreamOutdoorWind",true,false)
	if not bed and scene.has_node("StoryStage"):
		bed = scene.get_node("StoryStage").wind
	if not bed:
		fail("ambient wind missing: " + id)
		return
	var step_bus := meter(&"ReviewSteps")
	var bed_bus := meter(&"ReviewBed")
	steps.bus = &"ReviewSteps"
	bed.bus = &"ReviewBed"
	await get_tree().create_timer(.90).timeout
	var start := player.global_position
	step_bus.clear_buffer()
	bed_bus.clear_buffer()
	var move := KEY_W
	if id in ["church_kitchen","church_day1_morning"]:move = KEY_S
	await key(move,true)
	await get_tree().create_timer(2.12).timeout
	await key(move,false)
	if start.distance_to(player.global_position)<.6:
		# Some debug spawns face an interactable. Try an unobstructed lateral
		# walk before declaring the emitter unmeasurable.
		step_bus.clear_buffer()
		bed_bus.clear_buffer()
		await key(KEY_A,true)
		await get_tree().create_timer(1.8).timeout
		await key(KEY_A,false)
	var step_level := levels(step_bus)
	var bed_level := levels(bed_bus)
	print("PLAYER_FOLEY ", id, " start=",start," end=",player.global_position," travel=", start.distance_to(player.global_position),
		" native_step_db=",steps.volume_db," native_bed_db=",bed.volume_db,
		" rms_step_db=",step_level.x," rms_ambience_db=",bed_level.x,
		" peak_step_db=",step_level.y," peak_ambience_db=",bed_level.y,
		" take=",steps.stream.resource_path if steps.stream else "-")
	var authored_silence: bool = bed.volume_db <= -75.0
	if start.distance_to(player.global_position) < .6 or step_level.x < -105.:
		fail("walk not measured or muted: " + id)
	elif authored_silence:
		if step_level.y > -60.0:
			fail("steps too loud in an intentionally silent scene: " + id)
	elif step_level.x > bed_level.x - 2.0:
		fail("steps are not below the active ambience: " + id)
	steps.bus = &"Master"
	bed.bus = &"Master"
	AudioServer.remove_bus(AudioServer.get_bus_index(&"ReviewBed"))
	AudioServer.remove_bus(AudioServer.get_bus_index(&"ReviewSteps"))


func meter(bus_name: StringName) -> AudioEffectCapture:
	AudioServer.add_bus()
	var index := AudioServer.get_bus_count() - 1
	AudioServer.set_bus_name(index,bus_name)
	var tap := AudioEffectCapture.new()
	tap.buffer_length = 3.0
	AudioServer.add_bus_effect(index,tap)
	return tap


func levels(tap: AudioEffectCapture) -> Vector2:
	var n := tap.get_frames_available()
	if n <= 0:return Vector2(-160.,-160.)
	var power := 0.0
	var peak := 0.0
	for sample in tap.get_buffer(n):
		power += sample.length_squared()
		peak = maxf(peak,maxf(absf(sample.x),absf(sample.y)))
	return Vector2(linear_to_db(maxf(sqrt(power/(2.0*n)),1.e-8)),linear_to_db(maxf(peak,1.e-8)))


func key(code: int, down: bool, release := false) -> void:
	var e := {"event_type":"key","event_data":{"keycode":code,"physical_keycode":code,"pressed":down}}
	var rows := [e]
	if release:
		var up := e.duplicate(true)
		up.event_data.pressed = false
		rows.append(up)
	await input(rows)


func input(events: Array) -> void:
	var reply := await bridge._send("input.simulate",{"events":events,"summary":true})
	if not reply.get("success",false):fail("MCP input failed: " + str(reply))


func fail(issue: String) -> void:
	bad = true
	print("PLAYER_FOLEY_FAIL ",issue)
