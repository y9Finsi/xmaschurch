extends Node
## Live MCP / Low-Dummy proof of light parameters and story phases, not a GPU photometric capture.
var checks := 0
var fails := 0
var mcp: RefCounted

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: fails += 1
	print("WINDOW_LIGHT ", "ok " if ok else "FAIL ", label)

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	TapePreferences.set_render_profile(TapePreferences.RENDER_PROFILE_LOW,false)
	mcp = load("res://tools/tape_mcp_probe.gd").new()
	check(await mcp.open(self), "live Runtime MCP authenticated")
	GameState.reset_game()
	GameState.day = 1
	GameState.phase = GameState.Phase.DAY
	GameState.has_entered_church = true
	GameState.skip_day_spawn = true
	GameState._load_tasks_for_day(1)
	var world := (load("res://main.tscn") as PackedScene).instantiate()
	add_child(world)
	await _frames(8)
	var control: Node = world.get_node("Окружение/Небо и туман")
	var kitchen: SpotLight3D = world.get_node("Жилое крыло/Кухня/Обстановка/Window/SkyBounce")
	var bedroom: SpotLight3D = world.get_node("Жилое крыло/Спальня/Рассеяние от окна")
	var beats: Node = world.get_node("События двора")
	var k_air: MeshInstance3D = world.get_node("Жилое крыло/Кухня/KitchenWindowAir")
	var b_air: MeshInstance3D = world.get_node("Жилое крыло/Спальня/LateWindowAir")
	for pair: Array in [[kitchen,k_air,.94,1.90,.032],[bedroom,b_air,1.02,1.95,.028]]:
		var light: SpotLight3D = pair[0]
		var air: MeshInstance3D = pair[1]
		await _light(light,pair[2],str(light.name)+" day peak")
		check(light.shadow_enabled and light.spot_angle>=46. and light.spot_attenuation>=1.8 and light.light_specular<=.171, str(light.name)+" broad falloff, diffuse and real shadows")
		check(light.light_volumetric_fog_energy==0.0 and air.layers!=0, str(light.name)+" exactly one low/high scatter path")
		check(is_equal_approx((air.mesh as BoxMesh).size.y,pair[3]),str(air.name)+" shortened length")
		check(is_equal_approx((air.material_override as ShaderMaterial).get_shader_parameter("peak_alpha"),pair[4]),str(air.name)+" reduced optical density ceiling")
		var start := air.global_position-air.global_basis.y.normalized()*(air.mesh as BoxMesh).size.y*.5
		check(start.distance_to(light.global_position)<.006 and air.global_basis.y.dot(-light.global_basis.z)>.999,str(air.name)+" follows light origin and direction")
		check((await mcp.read_node(air)).get("class")=="MeshInstance3D", str(air.name)+" actual MCP air node")
	var cook: Light3D = world.get_node("Жилое крыло/Кухня/Свет над готовкой")
	var cook_position := cook.global_position
	var cook_color := cook.light_color
	var cook_range := (cook as OmniLight3D).omni_range
	control.transition_seconds = .80
	GameState.set_phase(GameState.Phase.EVENING)
	await _frames(15)
	check(kitchen.light_energy>.2256 and kitchen.light_energy<.94 and bedroom.light_energy>.2652 and bedroom.light_energy<1.02,"actual phase tween softens rather than snapping")
	await _frames(55)
	await _light(kitchen,.2256,"kitchen dusk")
	await _light(bedroom,.2652,"bedroom dusk")
	check(k_air.get_instance_shader_parameter(&"strength")<.06 and b_air.get_instance_shader_parameter(&"strength")<.06,"dusk air scales with dusk and not authored peak")
	GameState.set_phase(GameState.Phase.NIGHT)
	control.snap_to_phase()
	await _frames(8)
	await _light(kitchen,.0376,"kitchen night")
	await _light(bedroom,.0459,"bedroom night")
	check(not k_air.visible and not b_air.visible,"no visible nighttime shafts")
	beats._set_curtain_progress(.5)
	await _frames(3)
	await _light(bedroom,.0459*.55,"curtain halfway, no daylight flash")
	beats._set_curtain_progress(1.)
	await _frames(3)
	await _light(bedroom,.00459,"closed curtain attenuates existing night")
	control.snap_to_phase()
	await _frames(3)
	await _light(bedroom,.00459,"closed curtain survives phase retarget")
	check(cook.global_position.is_equal_approx(cook_position) and cook.light_color==cook_color and is_equal_approx((cook as OmniLight3D).omni_range,cook_range) and cook.light_energy<=.47,"unrelated cooking fixture unchanged")
	GameState.set_phase(GameState.Phase.DAY)
	control.snap_to_phase()
	await _frames(8)
	await _light(bedroom,1.02,"new daylight resets curtain filter only")
	# The same live phase controller covers normal Day 0 through Day 4.
	# This isolated branch check does not claim a complete story playthrough.
	GameState.day = 2
	GameState.day2_stage = GameState.Day2Stage.MORNING
	GameState._load_tasks_for_day(2)
	control.snap_to_phase()
	await _frames(3)
	await _light(kitchen,.7332,"Day2 overcast kitchen")
	await _light(bedroom,.7956,"Day2 overcast bedroom")
	GameState.day2_stage = GameState.Day2Stage.DUTIES
	control.snap_to_phase()
	await _frames(3)
	await _light(kitchen,.94,"Day2 after overcast")
	GameState.day = 3
	GameState.phase = GameState.Phase.NIGHT
	control.snap_to_phase()
	await _frames(3)
	await _light(kitchen,0.,"Day3 finale night excludes residential sky")
	await _light(bedroom,0.,"Day3 finale night excludes bedroom sky")
	check(not k_air.visible and not b_air.visible,"Day3 finale has no stray shafts")
	GameState.day = 4
	GameState.phase = GameState.Phase.DAY
	control.snap_to_phase()
	await _frames(3)
	await _light(kitchen,.94,"Day4 daylight restored")
	await _light(bedroom,1.02,"Day4 daylight restored bedroom")
	GameState.day = 0
	GameState.phase = GameState.Phase.EVENING
	GameState.has_entered_church = false
	control.snap_to_phase()
	await _frames(3)
	await _light(kitchen,.2256,"Day0 dusk residential")
	await _light(bedroom,.2652,"Day0 dusk bedroom")
	world.queue_free()
	await _frames(10)
	# Restore actual saved Day 1 night's curtains through the real main scene.
	GameState.reset_game()
	GameState.day = 1
	GameState.phase = GameState.Phase.NIGHT
	GameState.has_entered_church = true
	GameState.skip_day_spawn = true
	GameState._load_tasks_for_day(1)
	GameState.day1_routine.merge({"night_door_checked":true,"night_window_seen":true,"night_curtains_closed":true},true)
	world = (load("res://main.tscn") as PackedScene).instantiate()
	add_child(world)
	await _frames(8)
	bedroom = world.get_node("Жилое крыло/Спальня/Рассеяние от окна")
	await _light(bedroom,.00459,"saved closed curtain initial scene restore")
	world.queue_free()
	await _frames(10)
	# Inspect the actual staged dreams, which use different authored lighting.
	GameState.reset_game()
	var dream: Node3D = (load("res://scenes/dreams/dream_0.tscn") as PackedScene).instantiate()
	add_child(dream)
	await _frames(8)
	var apt: Node3D = dream.get_node("Apartment")
	var moon: SpotLight3D = apt.get_node("WinterSky")
	var pane: Node3D = apt.get_node("WindowPane")
	await _light(moon,.46,"apartment night window")
	print("WINDOW APARTMENT source=",moon.position," pane=",pane.position," world source=",moon.global_position," pane world=",pane.global_position," axis=",-moon.basis.z)
	check(apt.to_local(moon.global_position).distance_to(apt.to_local(pane.global_position))<.055 and apt.to_local(moon.global_position).x>apt.to_local(pane.global_position).x and (-moon.basis.z).x>.7,"apartment source on actual inner glass face and points inward")
	check(moon.spot_range<3.3 and moon.light_specular<.15 and moon.spot_attenuation>1.8,"apartment light has near diffuse falloff")
	var dk: Node3D = apt.get_node("ServiceRooms/Kitchen")
	var dkey: SpotLight3D = dk.get_node("KitchenDusk")
	var dglass: MeshInstance3D = dk.get_node("Window")
	var dair: MeshInstance3D = dk.get_node("KitchenApertureAir")
	await _light(dkey,.27,"dream kitchen dusk")
	check(dkey.global_position.distance_to(dglass.global_position)<.07 and (-dkey.basis.z).x>.7 and (-dkey.basis.z).y<-.15,"dream kitchen emitter on actual pane")
	check((dair.mesh as BoxMesh).size.y<1.61 and (dair.material_override as ShaderMaterial).get_shader_parameter("peak_alpha")<.03,"dream kitchen air is short and subtle")
	var dstart := dair.global_position-dair.global_basis.y.normalized()*(dair.mesh as BoxMesh).size.y*.5
	check(dstart.distance_to(dkey.global_position)<.006 and dair.global_basis.y.dot(-dkey.global_basis.z)>.999,"dream kitchen air follows the actual light")
	var entry: Node3D = dream.find_child("Entrance",true,false)
	var landing: SpotLight3D = entry.get_node("WindowLight")
	await _light(landing,.28,"night stairwell sky")
	check(landing.global_position.distance_to((entry.get_node("Transom") as Node3D).global_position)<.11,"stair light starts at actual transom")
	var yard: Node3D = dream.get_node("Yard")
	var spill: SpotLight3D = yard.get_node("Shop/WindowSpill")
	await _light(spill,.29,"inhabited storefront window")
	check(spill.spot_range<=2.8 and (-spill.basis.z).z>.65 and (-spill.basis.z).y<-.50,"store window faces outward only")
	var ghost: Light3D = yard.get_node("Residential/WindowAccent")
	await _light(ghost,0.,"unsupported facade floodlight off")
	check(not ghost.visible,"unsupported facade floodlight disabled")
	yard.transition_after_garage()
	await _frames(3)
	await _light(spill,0.,"empty storefront cannot emit window light")
	check(not spill.visible and (yard.get_node("Shop/ShopFrontWash") as Light3D).light_energy>.8,"physical shop overhang still works")
	dream.queue_free()
	await _frames(10)
	for filename: String in ["dream_1.tscn","dream_2.tscn"]:
		var room: Node = (load("res://scenes/dreams/"+filename) as PackedScene).instantiate()
		add_child(room)
		await _frames(4)
		check(room.find_children("*Window*","Light3D",true,false).is_empty(),filename+" intentionally windowless red room remains unmodified")
		room.queue_free()
		await _frames(8)
	var road: Node = (load("res://scenes/dreams/dream_3.tscn") as PackedScene).instantiate()
	add_child(road)
	await _frames(6)
	var final_spill: SpotLight3D = road.get_node("StoryStage/SixteenStoreys/SixteenStoreysBesideTheGlass/StreetWindowBounce")
	await _light(final_spill,0.,"Dream3 tower light hidden before approach")
	var bottle: Node = road.get_node("StoryStage/SixteenStoreys")
	bottle.preview_fully_exposed_for_qa()
	await _light(final_spill,.42,"Dream3 actual tower flat light at full reveal")
	check(final_spill.spot_range==4. and (-final_spill.basis.z).z>.85 and (-final_spill.basis.z).y<-.3,"tower light localized to exterior glass, no 25m omni")
	var house := final_spill.get_parent()
	var windows: MultiMeshInstance3D = house.get_node("HomesStillAwake")
	# Dummy lacks instance-transform readback; use the very same array item
	# the runtime builder used to populate the actual batched pane geometry.
	var center: Vector3 = final_spill.get_meta(&"source_amber_pane",Vector3.INF)
	check(windows.multimesh.instance_count>0 and final_spill.position.distance_to(center)<.075 and is_equal_approx(center.y,13.635),"tower spot actually attached to a lit flat pane")
	bottle._apply_optical_materials(0.,0.,0.,0.,0.,0.)
	await _light(final_spill,0.,"Dream3 tower light respects reveal fade backwards")
	road.queue_free()
	await _frames(12)
	mcp.socket.close()
	print("WINDOW_LIGHT_RESULT checks=",checks," failures=",fails)
	get_tree().quit(int(fails>0))

func _light(light: Light3D, expected: float, label: String) -> void:
	check((await mcp.read_node(light)).get("class")==light.get_class(),label+" live MCP type")
	check(absf(light.light_energy-expected)<.001,label+": energy %.6f expected %.6f"%[light.light_energy,expected])

func _frames(count: int) -> void:
	for i in count: await get_tree().process_frame
