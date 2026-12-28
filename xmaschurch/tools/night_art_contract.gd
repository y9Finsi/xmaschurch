extends Node
var fails := 0
var checks := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		fails += 1
		push_error("NIGHT_ART_CONTRACT " + label)

func _ready() -> void:
	GameState.reset_game()
	GameState.day = 1
	GameState.phase = GameState.Phase.DAY
	GameState.has_entered_church = true
	GameState.skip_day_spawn = true
	GameState._load_tasks_for_day(1) # Ordinary clear profile; Day 2 starts with overcast/story transitions.
	var world := (load("res://main.tscn") as PackedScene).instantiate() as Node3D
	add_child(world)
	await get_tree().process_frame
	var lighting := world.get_node("Окружение/Небо и туман")
	var air := world.get_node("WorldPracticalAir")
	var axes: Dictionary = {}
	for entry: Array in [
		["ApseWindowAir","Храм/Здание/Lighting/ApseApertureKey", "Храм/Здание"],
		["WestWindowAir","Храм/Здание/Lighting/WestApertureKey","Храм/Здание"],
		["KitchenWindowAir","Жилое крыло/Кухня/Обстановка/Window/SkyBounce","Жилое крыло/Кухня"],
		["LateWindowAir","Жилое крыло/Спальня/Рассеяние от окна","Жилое крыло/Спальня"]
	]:
		var lamp := world.get_node(entry[1]) as SpotLight3D
		var beam := world.get_node(NodePath(entry[2]+"/"+entry[0])) as MeshInstance3D
		var direction := -lamp.global_basis.z.normalized()
		var start := beam.global_position - beam.global_basis.y.normalized()*(beam.mesh as BoxMesh).size.y*.5
		check(start.distance_to(lamp.global_position)<.006, entry[0]+" starts at its actual emitter")
		check(beam.global_basis.y.normalized().dot(direction)>.999, entry[0]+" shares optical axis")
		check(lamp.shadow_enabled, entry[0]+" casts shadows")
		axes[entry[0]] = direction
	var kitchen := world.get_node("Жилое крыло/Кухня/Обстановка")
	var cabinet_mesh: MeshInstance3D = kitchen.get_node("Worktop/PanelDoors")
	var pbr_cabinet: ShaderMaterial = cabinet_mesh.material_override
	for slot in [&"front_atlas",&"paint_normal",&"paint_roughness"]:
		check(pbr_cabinet.get_shader_parameter(slot) is Texture2D,"cabinet "+str(slot)+" resolves")
	var floor_mesh: MeshInstance3D = kitchen.get_node("Lining/Floor")
	var pbr_floor: ShaderMaterial = floor_mesh.material_override
	for slot in [&"fired_surface",&"fired_normal"]:
		check(pbr_floor.get_shader_parameter(slot) is Texture2D,"floor "+str(slot)+" resolves")
	check(axes.size()==4,"four optical axes")
	check(air._tracked.size()==4,"four effects; no duplicate volumes")
	var bath := world.get_node("Двор/Сруб/Фонарь") as OmniLight3D
	for phase in [GameState.Phase.DAY,GameState.Phase.EVENING,GameState.Phase.NIGHT]:
		GameState.set_phase(phase) # Match the real transition that notifies the independent porch light.
		lighting.snap_to_phase()
		await get_tree().create_timer(2.5).timeout
		check(absf(bath.light_energy-[.26,1.872,2.6][phase])<.025,"bath beacon follows the current phase %d" % phase)
		var key: SpotLight3D = kitchen.get_node("Window/SkyBounce")
		var target: float = [.94,.2256,.0376][phase]
		check(GameState.phase==phase and absf(key.light_energy-target)<.003,"rectory phase %d expected %.3f got %.3f in phase %d" % [phase,target,key.light_energy,GameState.phase])
		var spot: SpotLight3D = lighting._strings.pools[0]
		check(spot.global_basis.z.y > .70, "string lamp aims down %d" % phase)
		check((spot.light_energy<.07)==(phase==GameState.Phase.DAY),"holiday lights not a daytime fill %d" % phase)
	var fixture := world.get_node("Двор/Сруб/Крыльцо/Корпус фонаря") as Node3D
	check(bath.global_position.distance_to(fixture.global_position)<.18, "bath light follows its visible fixture")
	check(bath.light_energy>2.5,"roof-routine original beacon value left alone")
	var gls := world.get_node("Храм/Здание/Structure/Glazing/Pane0") as MeshInstance3D
	check(gls.mesh.surface_get_material(0).resource_path.ends_with("chapel_glass.tres"),"B11 shared chapel glass remains assigned")
	# A solid outside wall must never switch the camera into interior air.
	for pair in [[Vector3(6.65,1.7,-8.),0.],[Vector3(7.5,1.7,-3.),0.],[Vector3(6.7,1.7,6.),1.],[Vector3(4.,1.7,12.42),1.],[Vector3(7.5,1.7,5.),1.]]:
		check(is_equal_approx(lighting._outside_weather_mix(pair[0]),pair[1]),"real room side %s" % pair[0])
	for door in [Vector3(0.,1.7,12.),Vector3(7.5,1.7,3.)]:
		var inner: float=lighting._outside_weather_mix(door-Vector3(0,0,.32))
		var sill: float=lighting._outside_weather_mix(door)
		var outer: float=lighting._outside_weather_mix(door+Vector3(0,0,.32))
		check(inner<sill and sill<outer,"continuous air through doorway %s" % door)
	var pocket:=lighting.get("_cemetery_mist") as FogVolume
	if RenderingServer.get_current_rendering_method() == "forward_plus":
		check(pocket!=null,"native night bank registers on Forward+")
		if is_instance_valid(pocket):
			lighting.transition_seconds = .65
			GameState.set_phase(GameState.Phase.EVENING)
			await get_tree().create_timer(.25).timeout
			check(pocket.visible and (pocket.material as FogMaterial).density>.0,"lit night bank still visible during fade-out")
			await get_tree().create_timer(.6).timeout
			check(not pocket.visible and (pocket.material as FogMaterial).density<.00001,"zero bank sleeps only after fade")
	print("NIGHT_ART_CONTRACT checks=",checks," failures=",fails)
	get_tree().quit(0 if fails==0 else 1)
