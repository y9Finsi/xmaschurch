extends Node3D
## The second half of Night 2. State belongs to GameState; dressing, latch,
## shower and the independent memory only consume real actions in the world.
signal staging_beat(tag:String)
const B = GameState.Day2Bath
const S = GameState.Day2Stage
const UI := preload("res://scenes/ui/tape_ui.gd")
const VISION := preload("res://scenes/events/day_02/day2_family_vision.gd")
const DEMON := preload("res://scenes/characters/demon_girl_3d.tscn")
const HOLD := preload("res://assets/audio/foley_b/latch_iron.ogg")
const CLOTH := preload("res://assets/audio/foley_b/cloth_layers.ogg")
const WATER := preload("res://assets/audio/foley_b/wash_loop.ogg")
const HISS := preload("res://assets/audio/foley_b/stove_steam.ogg")
const KNOCK := preload("res://assets/audio/foley_b/knock_bath_01.ogg")
const FALL_STREAKS := preload("res://assets/shaders/dream_1_fall_streaks.gdshader")
const FALL_AIR := preload("res://assets/audio/foley_b/wind_gust.ogg")
const DROP_BELL := preload("res://assets/audio/story_a/dream_1_drop_bell.ogg")
# Across the *east* run (x=24), not behind the opaque north wall of the bath.
const BATH_OBSERVERS := [Vector3(25.58,-.16,-16.64),Vector3(27.40,-.16,-19.58),Vector3(26.68,-.16,-12.80)]
const FENCE_LOOK := Vector3(25.78,1.14,-16.64)
var story: Node3D
var p: CharacterBody3D
var world: Node
var sauna: Node3D
var tap: StaticBody3D
var wrong_basin: StaticBody3D
var sink: Node3D
var latch: MeshInstance3D
var garment: Node3D
var scoop: Node3D
var demon: Node3D
var room: CanvasLayer
var choice: CanvasLayer
var water: AudioStreamPlayer3D
var _old_mouse := Input.MOUSE_MODE_CAPTURED
var _watcher_site := -1
var _seated := false
var _seat_head := Vector3.ZERO
var _saved_move := true
var _saved_look := true
var _washer_heading := Vector2.ZERO
var _wash_fov:=0.
var _camera_lens:Tween
var _seam_seen := Vector3.ZERO
var _stored_origin := Vector3.ZERO
var _original_haze: Material
var _frost_reveal: Tween
var _opening:Node3D
var _pane: CSGBox3D
var _moved_exterior := false
var _approaching := false
var _releasing := false
var _busy := false

func _ready() -> void:
	add_to_group("day2_evening")
	p = story._player
	world = story.cemetery.get_parent()
	sauna = world.get_node("Двор/Баня")
	call_deferred("_dress_world")

func active() -> bool:
	return GameState.day==2 and GameState.day2_story_active and GameState.phase==GameState.Phase.NIGHT

func _dress_world() -> void:
	if not is_instance_valid(story) or not is_instance_valid(world): return
	sink = world.get_node("Жилое крыло/Кухня/Обстановка/Sink")
	var valve := sink.get_node("Cross") as Node3D
	# Match the actual visible spout and valve, not the counter's location.
	tap = story._target("Пустой кран на кухне",story.to_local(valve.global_position+Vector3(.12,-.07,.07)),Vector3(.53,.33,.33),
		func(): return "[E] Открыть кран" if active() and GameState.day2_bath == B.DIRTY_HANDS and not _busy else "",_dry_tap,0)
	var basin := world.get_node("Жилое крыло/Умывальник/Раковина") as Node3D
	wrong_basin = story._target("Старый умывальник",story.to_local(basin.global_position+Vector3(0.,.55,0.)),Vector3(.58,.42,.39),
		func(): return "[E] Осмотреть умывальник" if active() and GameState.day2_bath==B.DIRTY_HANDS else "",
		func(): p.show_temp_hint("Надо к крану на кухне",3.1,false,""),0)
	var iron := preload("res://assets/materials/finish_library/forged_iron.tres")
	latch = story._make_box("Засов в предбаннике",Vector3(.24,.04,.05),Vector3(.52,1.14,2.185),iron)
	sauna.add_child(latch)
	var sleeve := CylinderMesh.new()
	sleeve.top_radius = .12
	sleeve.bottom_radius = .16
	sleeve.height = .61
	sleeve.radial_segments = 9
	garment = Node3D.new()
	garment.name = "Одежда на крюке"
	sauna.add_child(garment)
	garment.position = Vector3(-2.38,.98,2.19)
	var cloth := StandardMaterial3D.new()
	cloth.albedo_color = Color("353238")
	cloth.roughness = .96
	var coat:MeshInstance3D = story._put_mesh(garment,sleeve,Vector3.ZERO,cloth)
	coat.scale = Vector3(1.22,1.0,.64)
	for direction:float in [-1.,1.]:
		var arm:MeshInstance3D = story._put_mesh(garment,sleeve,Vector3(direction*.128,-.06,.012),cloth)
		arm.scale = Vector3(.42,.78,.48)
		arm.rotation.z = direction*.18
	garment.hide()
	scoop = Node3D.new()
	scoop.name = "Ковш у скамейки"
	sauna.add_child(scoop)
	scoop.position = Vector3(-1.09,.72,-1.26)
	var cup := CylinderMesh.new()
	cup.top_radius = .104
	cup.bottom_radius = .069
	cup.height = .112
	cup.radial_segments = 12
	story._put_mesh(scoop,cup,Vector3.ZERO,iron)
	scoop.add_child(story._make_box("Деревянная ручка",Vector3(.32,.029,.04),Vector3(.20,.016,0.),preload("res://assets/materials/grounds/yard_wood.tres")))
	_pane = sauna.get_node("FrostedPane")
	_original_haze = _pane.material
	GameState.state_changed.connect(_sync)
	_sync()
	_resume_checkpoint.call_deferred()

func _sync() -> void:
	if is_instance_valid(wrong_basin): wrong_basin.set_deferred("collision_layer",2 if active() and GameState.day2_bath==B.DIRTY_HANDS else 0)
	if is_instance_valid(tap): tap.set_deferred("collision_layer",2 if active() and GameState.day2_bath==B.DIRTY_HANDS else 0)
	if is_instance_valid(garment): garment.visible = active() and GameState.day2_bath >= B.UNDRESSED and GameState.day2_bath < B.DRESSED
	if active() and is_instance_valid(_pane) and not is_instance_valid(_opening):
		var window := preload("res://scenes/events/day_02/sauna_open_window.tscn").instantiate()
		add_child(window)
		if window.install(sauna, _pane):
			_opening = window
		else:
			window.queue_free()
	if not active():
		if is_instance_valid(_opening):
			_opening.uninstall()
			_opening.queue_free()
			_opening = null
		_release_seat()
		_clean_apparition()

func _resume_checkpoint() -> void:
	# GameState outlives rebuilt main worlds. A torn-down viewport or a seat
	# from the old scene must never become a permanent progression lock.
	if not active():return
	# A main-world rebuild must reconstruct these same observers east of
	# the porch, not put them back at the gate after the porch was visited.
	if GameState.day2_bath in range(B.INSIDE,B.ANSWERED) or (GameState.day2_bath==B.DRY_TAP and GameState.night_beat_day==2):
		ensure_watchers(1)
	if GameState.day2_bath in [B.SHOWER,B.VISION]:
		GameState.set_day2_bath(B.SECOND_LADLE)
	elif GameState.day2_bath==B.CHOICE and GameState.bath_answer!=GameState.BathAnswer.UNSET:
		# The promise was already chosen and scored; don't ask for it again.
		GameState.set_day2_bath(B.ANSWERED)
		story._clear_angels()
		_watcher_site=2
	if GameState.day2_stage==S.COMPLETE and GameState.day2_bath==B.NONE:
		await get_tree().physics_frame
		if is_instance_valid(p) and not _busy and absf(p.global_position.x)<5.7 and p.global_position.z> -8. and p.global_position.z<11.:inspect_hands()

func _mark(tag:String) -> void:
	staging_beat.emit(tag)
	if OS.get_environment("XMAS_QA_CAPTURE")=="1": print("DAY2_MARK ",Engine.get_process_frames()," ",tag)

func _voice(stream:AudioStream,here:Vector3,level:float,pitch := 1.) -> AudioStreamPlayer3D:
	var sound := AudioStreamPlayer3D.new()
	sound.stream = stream
	sound.volume_db = level
	sound.pitch_scale = pitch
	sound.unit_size = 3.6
	sound.max_distance = 13.
	add_child(sound)
	sound.global_position = here
	sound.finished.connect(sound.queue_free)
	sound.play()
	return sound

func _begin() -> bool:
	if _busy or story._locked or not active(): return false
	_busy = true
	story._lock()
	p.lock_interact_until_released()
	return true

func _end() -> void:
	_busy = false
	if story._locked: story._unlock()
	if _seated:p.set_scripted_pause_allowed(true)
	p.lock_interact_until_released()

func ensure_watchers(which:=0) -> void:
	if not active() or GameState.day2_bath >= B.ANSWERED: return
	if _watcher_site == which: return
	if which == 0 and _moved_exterior: return
	var spots:Array = [Vector3(-15.5,-.19,-33.7),Vector3(-13.1,-.19,-35.2),Vector3(-16.8,-.19,-36.2)] if which==0 else BATH_OBSERVERS
	var cam := get_viewport().get_camera_3d()
	if which == 0 and _watcher_site < 0 and not story._angels.is_empty() and cam and cam.is_position_in_frustum(spots[0]+Vector3.UP):
		# Do not move a watched group in plain sight when the player walks backwards.
		return
	for i in 3:
		var node:Node3D
		if story._angels.size()<=i:
			node = story._pursuer(spots[i],.63 if i==0 else .54)
			story._angels.append({"node":node,"seen":true,"route_index":0,"advance":0.,"flank":0.})
		else: node = story._angels[i].node
		node.global_position = spots[i]
		var look_at_player:Vector3 = p.global_position-node.global_position
		node.rotation.y = atan2(look_at_player.x,look_at_player.z)
		node.reset_physics_interpolation()
	_watcher_site = which
	_moved_exterior = which == 1
	_mark("наблюдатели_калитка" if which==0 else "наблюдатели_баня")

func inspect_hands() -> void:
	if GameState.day2_bath!=B.NONE or not _begin(): return
	for i in 3:
		_voice(preload("res://assets/audio/story_a/intro_heartbeat.wav"),p.global_position+Vector3.UP,-18.-4.*i,.97-.08*i)
		await get_tree().create_timer(.42,false).timeout
	_voice(preload("res://assets/audio/foley_b/step_stone_01.ogg"),p.global_position+Vector3(.47,.14,-.41),-27.,.88)
	await story._say(["Неужели всё закончилось? Я в безопасности?"])
	await story._hands.present(get_viewport().get_camera_3d(),1.)
	_mark("ладони_грязь")
	await story._say(["Я же ничего не трогал… Почему руки такие грязные?"])
	await story._hands.lower()
	GameState.set_day2_bath(B.DIRTY_HANDS)
	_end()

func _dry_tap() -> void:
	if GameState.day2_bath != B.DIRTY_HANDS or not _begin(): return
	var wheel:Node3D = sink.get_node_or_null("Cross") if is_instance_valid(sink) else null
	if wheel:
		var twist := create_tween().set_trans(Tween.TRANS_SINE)
		twist.tween_property(wheel,"rotation:y",wheel.rotation.y+1.39,.32)
		await twist.finished
	_voice(preload("res://assets/audio/foley_b/cross_metal.ogg"),tap.global_position,-13.,.64)
	await get_tree().create_timer(.53,false).timeout
	await story._say(["Да что ж такое! Когда уже закончатся эти неудачи?","Придётся идти в баню. За ограду они вроде не заходят… Может, обойдётся"])
	GameState.set_day2_bath(B.DRY_TAP)
	_end()

func can_trigger_bath_approach() -> bool:
	if GameState.day2_bath != B.DRY_TAP or _moved_exterior or _approaching:
		return false
	var cam := get_viewport().get_camera_3d()
	if not is_instance_valid(cam):
		return false
	if not cam.is_position_in_frustum(FENCE_LOOK):
		return false
	var ray := PhysicsRayQueryParameters3D.create(cam.global_position, FENCE_LOOK, 1, [p.get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	# The iron bars are collision geometry but do not conceal the observers.
	return hit.is_empty() or hit.position.distance_to(FENCE_LOOK) < 1.6 or (hit.collider is Node and str(hit.collider.get_path()).contains("Ограда"))


func on_bath_approach() -> void:
	if GameState.day2_bath != B.DRY_TAP or _moved_exterior or _approaching: return
	_approaching = true
	# Move the same stones behind a brief overexposed blink, never visibly across the fence.
	var edge := story._cover as ColorRect
	var flash := create_tween()
	edge.show()
	edge.color = Color(.54,.60,.68,0.)
	flash.tween_property(edge,"color:a",1.,.072)
	flash.tween_callback(func():
		ensure_watchers(1)
		# This scrape, unlike the later knock, comes from outside the rails.
		_voice(preload("res://assets/audio/ui/stone_turn.wav"),FENCE_LOOK,-16.,.78))
	flash.tween_property(edge,"color:a",0.,.25)
	flash.finished.connect(func(): edge.color=Color(0,0,0,0); edge.hide(); _approaching=false; p.show_temp_hint("Они всё ещё тут",3.9))

func portal_prompt(interior:bool) -> String:
	if not active(): return ""
	if interior:
		match GameState.day2_bath:
			B.INSIDE: return "[E] Запереть дверь"
			B.DRESSED: return "[E] Отпереть дверь и выйти"
			B.LEFT: return "[E] Выйти во двор"
		return GameState.day2_evening_goal() if not GameState.day2_evening_goal().is_empty() else "Выйти во двор"
	if GameState.day2_bath==B.DRY_TAP or GameState.day2_bath>=B.INSIDE: return "[E] Войти в баню"
	return GameState.day2_evening_goal() if not GameState.day2_evening_goal().is_empty() else "Сначала нужно вернуться с кладбища"

func portal_allows(interior:bool) -> bool:
	if not active(): return true
	if _busy: return false
	if not interior:
		if GameState.day2_bath==B.DRY_TAP: on_bath_approach()
		if GameState.day2_bath>=B.DRY_TAP: return true
	elif GameState.day2_bath==B.INSIDE:
		_lock_inside()
		return false
	elif GameState.day2_bath in [B.DRESSED,B.LEFT]: return true
	p.show_temp_hint(portal_prompt(interior),2.6,false,"")
	return false

func portal_arrived(from_inside:bool) -> void:
	if not active(): return
	if not from_inside and GameState.day2_bath==B.DRY_TAP:
		GameState.set_day2_bath(B.INSIDE)
	elif from_inside and GameState.day2_bath==B.DRESSED and GameState.leave_day2_bath():
		# Match the real east fence the same figures stood behind. Do the
		# ordinary portal's initial orientation under its existing cover;
		# never rotate or lock an already-sighted player's camera.
		var head:=p.get_node("Head") as Node3D
		var offset:=FENCE_LOOK-head.global_position
		p.rotation.y=atan2(-offset.x,-offset.z)
		head.rotation.x=atan2(offset.y,Vector2(offset.x,offset.z).length())
		p.reset_physics_interpolation();head.reset_physics_interpolation()
		_voice(HOLD,p.global_position+Vector3.UP,-13.,.86)
		await get_tree().create_timer(.58,false).timeout
		if not is_instance_valid(p) or not active():return
		p.show_temp_hint("Статуи вроде исчезли… Но что это, мать его за ногу, было?",6.0)
		_mark("вышел_из_бани")

func _lock_inside() -> void:
	if not _begin(): return
	var slide := create_tween().set_trans(Tween.TRANS_SINE)
	slide.tween_property(latch,"position:x",.66,.39)
	await slide.finished
	_voice(HOLD,latch.global_position,-11.,.86)
	await story._say(["Здесь тепло. Здесь безопасно. Надо отмыть руки"])
	GameState.set_day2_bath(B.LOCKED)
	_end()

func bath_prompt(kind:String) -> String:
	if not active() or _busy: return ""
	var step:=GameState.day2_bath
	match kind:
		"wash":
			if step==B.LOCKED: return "[Удерживайте E] Помыть руки"
			if step==B.SECOND_LADLE: return "[Удерживайте E] Принять душ"
			if step==B.CHOICE: return "[E] Ответить Демонессе"
		"undress":
			if step==B.CLEAN_HANDS: return "[E] Снять одежду"
			if step==B.ANSWERED: return "[E] Одеться"
		"relax":
			if step==B.UNDRESSED or (step in [B.SEATED,B.FIRST_LADLE] and not _seated): return "[E] Сесть на скамейку"
			if step in [B.SEATED,B.FIRST_LADLE] and _seated: return "[E] Подлить кипятка"
		"steam":
			if step in [B.SEATED,B.FIRST_LADLE] and _seated: return "[E] Подлить кипятка"
	return ""

func bath_action(kind:String) -> void:
	if bath_prompt(kind).is_empty(): return
	match kind:
		"wash":
			if GameState.day2_bath==B.LOCKED: await _wash_hands()
			elif GameState.day2_bath==B.CHOICE: await _show_choice()
			else: await _shower()
		"undress": await _clothes()
		"relax","steam":
			if GameState.day2_bath==B.UNDRESSED or (GameState.day2_bath in [B.SEATED,B.FIRST_LADLE] and not _seated): await _sit()
			else: await _ladle()

func _wash_hands() -> void:
	if not _begin(): return
	var basin_water:=_voice(WATER,sauna.get_node("WashInteract").global_position,-16.,1.07)
	basin_water.name="Мытьё ладоней"
	await story._hands.present(get_viewport().get_camera_3d(),1.)
	await story._hands.cleanse()
	_mark("ладони_чистые")
	await get_tree().create_timer(.36,false).timeout
	await story._hands.lower()
	if is_instance_valid(basin_water):
		var closing:=create_tween()
		closing.tween_property(basin_water,"volume_db",-53.,.20)
		closing.tween_callback(basin_water.queue_free)
	GameState.set_day2_bath(B.CLEAN_HANDS)
	_end()

func _clothes() -> void:
	if not _begin(): return
	var dress := GameState.day2_bath==B.ANSWERED
	_voice(CLOTH,garment.global_position,-12.5,.96)
	garment.visible = not dress
	await get_tree().create_timer(.45,false).timeout
	if not dress: await story._say(["Думаю, я заслужил отдых"])
	GameState.set_day2_bath(B.DRESSED if dress else B.UNDRESSED)
	_end()

func _sit() -> void:
	if not _begin(): return
	_saved_move=story._previous_can_move
	_saved_look=story._previous_look
	var existing_seat:=GameState.day2_bath in [B.SEATED,B.FIRST_LADLE]
	var head:Node3D = p.get_node("Head")
	_seat_head = head.position
	var bench:Node3D = sauna.get_node("Interior/SteamBench")
	var seat := p.global_position
	# Keep the capsule at its reachable side of the bench. Only the seated eye
	# moves over the slats; on rising it retraces the same path without pushing.
	var local_seat := p.to_local(bench.global_position+Vector3(.0,1.0,.18))
	local_seat.x = clampf(local_seat.x,-.51,.51)
	local_seat.z = clampf(local_seat.z,-.51,.51)
	local_seat.y = 1.08
	var down := create_tween().set_trans(Tween.TRANS_SINE)
	down.tween_property(head,"position",local_seat,.7)
	await down.finished
	_seated = true
	p.set_look_enabled(true)
	if not existing_seat:
		await story._say(["Какой странный и долгий день…"])
		_voice(preload("res://assets/audio/story_a/intro_breath.ogg"),seat+Vector3.UP,-20.,.79)
		await story._fade(.64,.32)
		await story._fade(0.,.43)
		await story._say(["Почему это происходит со мной? Неужели всё взаправду?"])
		GameState.set_day2_bath(B.SEATED)
	_end()
	p.can_move = false
	p.set_look_enabled(true)
	p.set_scripted_interaction(sauna.get_node("RelaxInteract"))

func _ladle() -> void:
	if not _begin(): return
	p.set_look_enabled(true)
	var second := GameState.day2_bath == B.FIRST_LADLE
	var home := scoop.transform
	var stove:Node3D=sauna.get_node("SteamInteract")
	var arc := create_tween().set_trans(Tween.TRANS_SINE)
	arc.tween_property(scoop,"position",scoop.position+Vector3(.18,.22,.04),.38)
	arc.tween_property(scoop,"rotation:z",-.83,.25)
	await arc.finished
	_voice(HISS,stove.global_position,-12.,1.03 if second else .94)
	var steam := sauna.get_node("SteamParticles") as CPUParticles3D
	steam.speed_scale=1.95
	var lift:=create_tween().set_parallel().set_trans(Tween.TRANS_SINE)
	lift.tween_property(steam,"speed_scale",1.,1.2)
	lift.tween_property(scoop,"transform",home,.52)
	await story._say(["Да… Хорошо всё-таки в бане" if second else "Ох… Благодать"])
	await get_tree().create_timer(.4,false).timeout
	await story._say(["Надо обмыться и идти спать. Уже поздно" if second else "Страшновато выходить. Вдруг эти статуи всё ещё там?"])
	GameState.set_day2_bath(B.SECOND_LADLE if second else B.FIRST_LADLE)
	if second:
		var up:=create_tween().set_trans(Tween.TRANS_SINE)
		up.tween_property(p.get_node("Head"),"position",_seat_head,.56)
		await up.finished
	_end()
	# End the temporary lock first; its snapshot was taken while seated.
	if second:
		_release_seat()

func _release_seat() -> void:
	if not _seated or not is_instance_valid(p): return
	_seated=false
	p.set_scripted_pause_allowed(false)
	p.get_node("Head").position=_seat_head
	p.set_scripted_interaction(null)
	p.can_move=_saved_move
	p.set_look_enabled(_saved_look)
	p.lock_interact_until_released()

func _ensure_demon() -> void:
	if is_instance_valid(demon): return
	sauna.get_node("SaunaScareSprite").hide()
	demon = DEMON.instantiate()
	demon.name = "Демонесса за настоящей рамой"
	demon.world_height = 1.94
	demon.width_scale = 1.0
	demon.self_illumination = .16
	demon.billboard_mode = 2
	demon.emotion = 3 # grin; later the arms-crossed painting, not a duplicate actor.
	demon.position = Vector3(2.38,.12,-2.58)
	sauna.add_child(demon)
	var cold := OmniLight3D.new()
	cold.name = "От снега за стеклом"
	cold.position = Vector3(.48,1.42,.20)
	cold.omni_range=1.34
	cold.light_color=Color("abc7d9")
	cold.light_energy=.40
	demon.add_child(cold)
	# Lower the local condensation only on this instance, never the material of another room.
	if _pane.material is ShaderMaterial:
		var clear := _pane.material.duplicate() as ShaderMaterial
		_pane.material=clear
		clear.set_shader_parameter("condensation",.49)
		clear.set_shader_parameter("story_glaze",1.)

func _set_shower_camera(pitch:float,yaw:float,seconds:float) -> void:
	var head:Node3D = p.get_node("Head")
	var ease:=create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	ease.tween_property(head,"rotation:x",pitch,seconds)
	ease.tween_property(p,"rotation:y",p.rotation.y+angle_difference(p.rotation.y,yaw),seconds)
	await ease.finished

func _glass_coordinates(eye:Vector3,point:Vector3)->Vector2:
	var a:=_pane.to_local(eye);var b:=_pane.to_local(point)
	var t:=clampf(-a.z/(b.z-a.z),0.,1.) if absf(b.z-a.z)>.001 else 1.
	var hit:=a.lerp(b,t)
	return Vector2(.5+hit.x/_pane.size.x,.5-hit.y/_pane.size.y)

func _to_window(seconds:float) -> void:
	var head:Camera3D=p.get_node("Camera3D")
	var target:Vector3=_pane.global_position+Vector3.UP*.12
	if is_instance_valid(demon):
		var eyes:Vector3=demon.finale_world_eyes()
		# Take the eyes from the original skinned painting, not from full height.
		target=eyes-Vector3.UP*.095
		if _pane.material is ShaderMaterial:
			_pane.material.set_shader_parameter("eyes_on_glass",_glass_coordinates(head.global_position,eyes))
			_pane.material.set_shader_parameter("mouth_on_glass",_glass_coordinates(head.global_position,eyes-Vector3.UP*.075))
	if _wash_fov>0:
		if _camera_lens and _camera_lens.is_valid():_camera_lens.kill()
		_camera_lens=create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		_camera_lens.tween_property(head,"fov",maxf(_wash_fov*.84,49.),seconds)
	var delta_eye:Vector3=target-head.global_position
	await _set_shower_camera(atan2(delta_eye.y,Vector2(delta_eye.x,delta_eye.z).length()),atan2(-delta_eye.x,-delta_eye.z),seconds)

func _shower() -> void:
	if not _begin(): return
	GameState.set_day2_bath(B.SHOWER)
	var head:Node3D = p.get_node("Head")
	_stored_origin = p.global_position
	_wash_fov=p.get_node("Camera3D").fov
	_washer_heading = Vector2(head.rotation.x,p.rotation.y)
	water = _voice(WATER,sauna.get_node("WashInteract").global_position,-14.,.93)
	# Prepare the original apartment while the eyes are still in the shower.
	sauna.get_node("WashInteract")._set_stove_quiet(true)
	room = VISION.new()
	room.name = "Короткое возвращение домой"
	room.daughter_arrived.connect(func(): _mark("дочь_встреча"))
	add_child(room)
	await story._say(["Какая приятная вода… Как хорошо смыть с себя всю грязь за этот день"])
	await _set_shower_camera(-.90,p.rotation.y,.42)
	_seam_seen=p.global_position
	_mark("шов_до")
	await story._fade(1.,.57)
	await get_tree().create_timer(.51,false).timeout
	_voice(KNOCK,_pane.global_position,-5.4,1.06)
	_ensure_demon()
	demon.hide()
	var back := p.global_basis.z
	back.y=0.
	back=back.normalized()*.15
	if not p.test_move(p.global_transform,back):
		p.global_position+=back
		p.reset_physics_interpolation()
	var seam_transform := _stored_origin
	await _to_window(.20)
	demon.show()
	if _pane.material is ShaderMaterial:
		var veil := _pane.material as ShaderMaterial
		# Frost clears near the lower face first; the eyes follow under colder sky light.
		veil.set_shader_parameter("face_mist",1.)
		_frost_reveal = create_tween().set_trans(Tween.TRANS_SINE)
		_frost_reveal.tween_method(func(amount:float): veil.set_shader_parameter("face_mist",amount),1.,0.,.69)
	await story._fade(0.,.13)
	_voice(preload("res://assets/audio/story_a/intro_breath.ogg"),head.global_position,-15.5,1.17)
	await get_tree().create_timer(.65,false).timeout
	_mark("улыбка_стекло")
	await story._say([["Демонесса","Тише, тише… Хи-хи."],["ГГ","Кто ты, чёрт возьми?!"],["Демонесса","Ха! Почти угадал. Зови меня как хочешь. Я не пугать тебя пришла. У меня для тебя очень заманчивое предложение."],["ГГ","Проваливай отсюда! Я не хочу тебя слышать!"]])
	demon.emotion=2
	demon.play_action()
	await story._say([["Демонесса","Да не вопи ты. Я могу отправить тебя домой. Хоть сейчас. Ты же скучаешь по ним, да?"],["ГГ","Чт-что? Ты говоришь правду? Почему я должен тебе верить?"],["Демонесса","Тебе не обязательно мне верить. Вот, смотри."]])
	GameState.set_day2_bath(B.VISION)
	_voice(preload("res://assets/audio/dream_2/rotary_line.wav"),_pane.global_position,-23.5,.52)
	if is_instance_valid(water): water.stop();water.queue_free();water=null
	await _plunge_transition(true)
	await room.show_room()
	await get_tree().create_timer(.20,false).timeout
	await story._fade(0.,.38)
	await room.home(p)
	await _plunge_transition(false)
	room.queue_free()
	room=null
	p.global_position = seam_transform
	p.reset_physics_interpolation()
	p.get_node("Camera3D").fov=_wash_fov
	await _set_shower_camera(-.90,_washer_heading.y,.09)
	water = _voice(WATER,sauna.get_node("WashInteract").global_position,-12.,.93)
	await story._fade(0.,.22)
	_mark("шов_после")
	await get_tree().create_timer(.45,false).timeout
	await _to_window(.63)
	demon.emotion=3
	await story._say([["Демонесса","Заманчиво, да, дорогой?"],["ГГ","Подожди… Верни меня обратно!"],["Демонесса","Конечно, конечно. Но не всё так сразу. Если хочешь поскорее вернуться домой, окажи мне услугу. Взамен я дам тебе всё, что захочешь."],["ГГ","Что ты хочешь?"],["Демонесса","Ничего такого. Всего лишь послужи мне. Выполни несколько моих заданий. Ну что, согласен?"]])
	GameState.set_day2_bath(B.CHOICE)
	_end()
	await _show_choice()


func _plunge_transition(into_vision: bool) -> void:
	# Reuse the fall-streak shader, wind and bell from Dream 0 finale_room.gd.
	var cam := p.get_node_or_null("Camera3D") as Camera3D
	var head := p.get_node_or_null("Head") as Node3D
	var start_fov := cam.fov if cam else 70.0
	var start_head_y := head.position.y if head else 1.5
	var start_pitch := head.rotation.x if head else 0.0
	var fx := CanvasLayer.new()
	fx.name = "BathPlungeEffects"
	fx.layer = 31
	add_child(fx)
	var streaks := ColorRect.new()
	streaks.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	streaks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = FALL_STREAKS
	streaks.material = mat
	fx.add_child(streaks)
	var air := AudioStreamPlayer.new()
	air.stream = FALL_AIR
	air.volume_db = -42.0
	air.pitch_scale = 0.82
	add_child(air)
	air.play()
	if into_vision:
		var chime := AudioStreamPlayer.new()
		chime.stream = DROP_BELL
		chime.volume_db = -10.5
		chime.pitch_scale = 0.88
		add_child(chime)
		chime.finished.connect(chime.queue_free, CONNECT_ONE_SHOT)
		chime.play()
	var duration := 1.05 if into_vision else 0.82
	var fade := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	fade.tween_property(story._cover, "color:a", 1.0, duration)
	story._cover.show()
	var plunge := create_tween()
	plunge.tween_method(func(t: float) -> void:
		var accel := pow(t, 2.0)
		var gust := smoothstep(0.05, 0.55, t) * (1.0 - smoothstep(0.84, 1.0, t))
		mat.set_shader_parameter("progress", t)
		mat.set_shader_parameter("intensity", gust * (0.95 if into_vision else 0.78))
		air.pitch_scale = lerpf(0.76, 1.24, t)
		air.volume_db = lerpf(-44.0, -14.5, gust)
		if is_instance_valid(cam):
			cam.fov = start_fov + (15.0 if into_vision else 11.0) * accel
		if is_instance_valid(head):
			head.position.y = start_head_y - (0.34 if into_vision else 0.22) * accel
			head.rotation.x = lerpf(start_pitch, -0.78 if into_vision else -0.62, smoothstep(0.0, 0.9, t))
	, 0.0, 1.0, duration)
	await plunge.finished
	if is_instance_valid(head):
		head.position.y = start_head_y
		head.rotation.x = start_pitch
	if is_instance_valid(cam):
		cam.fov = start_fov
	air.stop()
	air.queue_free()
	fx.queue_free()

func _show_choice() -> void:
	if is_instance_valid(choice) or not _begin(): return
	_ensure_demon()
	while Input.is_action_pressed("interact") or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		await get_tree().process_frame
	_old_mouse=Input.mouse_mode
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	p.set_scripted_pause_allowed(false)
	choice=UI.choices(self,"Ну что, согласен?",[["Оставь меня в покое, чёрт!",_choose.bind(false)],["Думаю, я согласен. Что мне нужно делать?",_choose.bind(true)]],true,"Демонесса")
	# This is a genuine decision, so keyboard-only players must also be
	# able to reach the options. Do not auto-focus an answer under held Enter.
	for option:Button in choice.find_children("*","Button",true,false):
		option.focus_mode=Control.FOCUS_ALL
	_mark("сделка")

func _input(event:InputEvent) -> void:
	if is_instance_valid(choice) and event.is_action_pressed("ui_cancel") and not DebugMenu.is_pause_press(event):
		# Escape belongs to pause; no cancel Back can bypass the pact.
		get_viewport().set_input_as_handled()

func _close_choice() -> void:
	if is_instance_valid(choice):
		choice.queue_free()
		choice=null
		Input.mouse_mode=_old_mouse
	if is_instance_valid(p): p.set_scripted_pause_allowed(true)

func _choose(accepted:bool) -> void:
	if not is_instance_valid(choice): return
	_close_choice()
	if not GameState.record_bath_answer(accepted):
		_end()
		return
	demon.emotion=3 if accepted else 1
	demon.play_action()
	await story._say([["Демонесса","Я вернусь завтра. До скорой встречи" if accepted else "Почему так грубо? Ты с девушкой разговариваешь вообще-то! Не спеши. Я вернусь завтра. До скорой встречи"]])
	await get_tree().create_timer(.39,false).timeout
	_clean_apparition()
	story._clear_angels()
	_watcher_site=2
	GameState.set_day2_bath(B.ANSWERED)
	_end()

func _clean_apparition() -> void:
	if _wash_fov>0. and is_instance_valid(p):
		var head:=p.get_node_or_null("Camera3D") as Camera3D
		if _camera_lens and _camera_lens.is_valid():_camera_lens.kill()
		if head:head.fov=_wash_fov
		_wash_fov=0.
	if is_instance_valid(sauna):sauna.get_node("WashInteract")._set_stove_quiet(false)
	if _frost_reveal and _frost_reveal.is_valid(): _frost_reveal.kill()
	if is_instance_valid(water): water.stop();water.queue_free();water=null
	if is_instance_valid(demon): demon.queue_free();demon=null
	if is_instance_valid(room): room.queue_free();room=null
	if is_instance_valid(_pane) and _original_haze: _pane.material=_original_haze

func _exit_tree() -> void:
	if is_instance_valid(p) and _busy and story._locked:
		p.can_move=story._previous_can_move
		p.set_look_enabled(story._previous_look)
		p.set_scripted_pause_allowed(true)
	if is_instance_valid(choice): Input.mouse_mode=_old_mouse
	_release_seat()
