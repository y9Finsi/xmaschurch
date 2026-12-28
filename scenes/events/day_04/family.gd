extends Node3D
## Family branch only. All positions use the existing church's world coordinates.
const WorldStream = preload("res://scripts/world_scene_stream.gd")
const Target = preload("res://scenes/events/day_03/day3_target.gd")
const Props = preload("res://scenes/events/day_03/day3_props.gd")
const UI = preload("res://scenes/ui/tape_ui.gd")
const Room = preload("res://scenes/dreams/dream_0/finale_room.gd")
const ForestReturn = preload("res://scenes/events/day_04/forest_return.gd")
const ART = "res://scenes/dreams/marusia_festive_dream/"
const TABLE = Vector3(12.05,.84,1.76)
const ALTAR = Vector3(0,.04,-6.55)
signal answered(index:int)
var player
var world
var flow
var room = Room.new()
var wood = preload("res://scenes/events/day_03/day3_chores.gd").new()
var yard
var cook
var bucket
var work := {}
var music := AudioStreamPlayer.new()
var remaining := 0
var stage := ""
var pies := []
var gift:Node3D
var _forest_return: ForestReturn
var targets := []
var _ending_retry_target: StaticBody3D

func begin(day_flow, actor) -> void:
	player = actor
	world = get_parent()
	flow = day_flow
	add_child(room)
	add_child(wood)
	add_child(music)
	await get_tree().process_frame
	var exorcism:bool = GameState.day3_routine.get("route","") == "gates" and GameState.day3_routine.get("praised",false)
	if exorcism:
		GameState.set_phase(GameState.Phase.NIGHT)
		world.get_node("Окружение/Небо и туман").snap_to_phase()
	while flow._morning_running:
		await get_tree().process_frame
	room.position = Vector3(0,-150,0)
	if exorcism:
		player.show_temp_hint("Я сам открыл им ворота. Мне их и выгонять.",4.)
		_people(true)
	else:
		_morning()

func _goal(key:String, words:String) -> void:
	stage = key
	player.set_routine_objective(words)
	_sync_targets()

func _sync_targets() -> void:
	for t in targets:
		if is_instance_valid(t):t.sync()

func _on_hand_occupancy_changed() -> void:
	_sync_targets.call_deferred()

func _target(at:Vector3, size:Vector3, key:String, line:String, action:Callable, seconds:=0., available := Callable()) -> void:
	var prompt := func(): return line if stage == key and (not available.is_valid() or available.call()) else ""
	var t = Target.attach(self,key,at,size,prompt,action,seconds)
	targets.append(t)
	t.sync()

func _lock(on:bool) -> void:
	player.velocity = Vector3.ZERO
	player.can_move = not on
	player.set_look_enabled(not on)
	player.set_interaction_hidden(on)
	player.lock_interact_until_released()

func _fade(alpha:float, seconds:float) -> void:
	player.fade_rect.show()
	await create_tween().tween_property(player.fade_rect,"color:a",alpha,seconds).finished

func _people(night:bool) -> void:
	remaining = 3 if night else 8
	for i in remaining:
		var at := Vector3((1 if i%2 else -1)*1.12,0,3.1-2.38*floori(i/2.))
		var person:Node3D
		if night:
			var spirit := Sprite3D.new()
			spirit.texture = preload("res://assets/characters/parishioners/day0_silhouette/base.png")
			spirit.pixel_size = 1.76/spirit.texture.get_height()
			spirit.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
			spirit.modulate = Color(.24,.22,.28)
			spirit.flip_h = i%2 == 0
			spirit.set_meta(&"character_id", &"day0_silhouette")
			preload("res://addons/sprite_rig/live/cutout.gd").attach(spirit, .36, preload("res://scenes/characters/profiles/day0_silhouette.tres"))
			preload("res://scenes/characters/parish_spirit_rig.gd").attach(spirit, preload("res://scenes/characters/profiles/day0_silhouette.tres"))
			person = spirit
			person.position = at + Vector3.UP*.88
		else:
			var guest := preload("res://scenes/dreams/snow_road/tableau_actor.gd").new()
			guest.apartment_pose = guest.PROFILES[[0,1,4,5,3,2,1,0][i]]
			guest.name = "Parishioner%d" % i
			at.x *= .93 if i%3 == 0 else 1.06
			at.z += .32 if i%2 else -.12
			guest.position = at
			person = guest
		add_child(person)
		var key := "night" if night else "bless"
		_target(at+Vector3.UP*.88,Vector3(.76,1.78,.65),key,"[Удерживать E] Изгнать духа" if night else "[E] Благословить",_dismiss.bind(person,night),1.2 if night else 0.)
		person.set_meta("target",targets.back())
	if night:
		_goal("night","Изгнать духов между скамьями · 3")

func _dismiss(person:Node3D, night:bool) -> void:
	var t = person.get_meta("target")
	if not targets.has(t): return
	targets.erase(t)
	t.queue_free()
	Props.sound(self,Room.BELL,person.position,-21.,.85+remaining*.035)
	var dissolve := create_tween().set_parallel()
	dissolve.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	dissolve.tween_property(person,"modulate:a" if night else "scene_opacity",0.,.85)
	if night:
		dissolve.tween_property(person,"position:y",1.24,.85)
	dissolve.chain().tween_callback(person.queue_free)
	remaining -= 1
	if remaining:
		_goal(stage,("Изгнать духов · " if night else "Благословить прихожан · ")+str(remaining))
	elif night:
		_target(Vector3(13.45,.55,-4.47),Vector3(2.15,.65,2.15),"rest","[E] Лечь до утра",_rest)
		_goal("rest","Вернуться в спальню и лечь до утра")
	else:
		music.stop()
		_goal("turn","")
		_lock(true)
		await _look_at(ALTAR+Vector3.UP,.95)
		_altar()
		_lock(false)

func _rest() -> void:
	_lock(true)
	await _fade(1.,.7)
	player.clear_temp_hint()
	GameState.set_phase(GameState.Phase.DAY)
	world.get_node("Окружение/Небо и туман").snap_to_phase()
	flow._sync_phase(true)
	flow._teleport_player(player,flow.morning_spawn.global_position,flow.morning_spawn.global_rotation.y)
	await _fade(0.,1.2)
	_lock(false)
	_morning()

func _morning() -> void:
	for z in [2.,-2.8]:
		var glow := OmniLight3D.new()
		add_child(glow)
		glow.position = Vector3(0,2.85,z)
		glow.light_color = Color("#ffd7a0")
		glow.light_energy = 1.8
		glow.omni_range = 5.
		glow.light_volumetric_fog_energy = .22
	_people(false)
	music.stream = preload("res://scenes/dreams/marusia_festive_dream/feast.ogg")
	music.volume_db = -18
	music.finished.connect(music.play)
	music.play()
	_organ()
	Props.sound(self,preload("res://assets/audio/day1_v2/hunger.ogg"),player.global_position,-11.)
	cook = preload("res://scenes/characters/cook/cook_3d.tscn").instantiate()
	add_child(cook)
	cook.position = Vector3(12.3,.02,.91)
	room._fit_model(load(ART+"kaykit/plate_decorated_A.gltf"),self,Vector3(.44,.035,.44),TABLE)
	for i in 10:
		var offset := Vector3(.125,.035,0).rotated(Vector3.UP,i*TAU/7.) if i<7 else Vector3(.068,.086,0).rotated(Vector3.UP,i*TAU/3.)
		pies.append(room._fit_model(load(ART+"kaykit/cookie.gltf"),self,Vector3(.105,.052,.1),TABLE+offset))
	_target(cook.position+Vector3.UP*.96,Vector3(.85,1.85,.65),"cook","[E] Поздравить с Рождеством",_breakfast)
	_target(TABLE,Vector3(.57,.36,.55),"eat","[E] Съесть пирожок",_eat)
	_goal("cook","Зайти на кухню к кухарке")

func _organ() -> void:
	var notes := [1,3,2,4,3,2,1]
	var i := 0
	while music.playing:
		Props.sound(self,load("res://assets/audio/story_a/organ_reg_1_%d_guide.wav"%notes[i]),Vector3(0,2,-3),-17.,1.,23.)
		i = (i+1)%notes.size()
		await get_tree().create_timer(1.05 if i else 3.,false).timeout

func _look_at(point:Vector3, duration:=.5) -> void:
	var v:Vector3 = player.head.global_position.direction_to(point)
	var yaw:float = player.rotation.y
	var turn := create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	turn.tween_property(player,"rotation:y",yaw+angle_difference(yaw,atan2(-v.x,-v.z)),duration)
	turn.tween_property(player.head,"rotation:x",asin(clampf(v.y,-.98,.98)),duration)
	await turn.finished

func _breakfast() -> void:
	_goal("greeting","")
	_lock(true)
	cook.play_greeting()
	await _look_at(cook.global_position+Vector3.UP*1.16)
	await player.say_manual_line("С Рождеством вас, отче! Заходил тут мужчина. За дрова вам целую корзинку пирожков принёс.","Кухарка")
	await player.say_manual_line("И вас с Рождеством! А я ещё у двери почуял, как пахнет.","ГГ")
	await _look_at(TABLE)
	_goal("eat","Попробовать пирожок со стола")
	_lock(false)

func _eat() -> void:
	if pies.is_empty(): return
	pies.pop_back().queue_free()
	if pies.size()==9:
		_goal("breakfast","")
		_lock(true)
		await _look_at(cook.global_position+Vector3.UP*1.16)
		await player.say_manual_line("Я уж думала, в праздник сама управлюсь. Да куда там… Дров бы наколоть да воды принести.","Кухарка")
		await player.say_manual_line("Сделаю. А как там ваша подруга? Та, что в область уехала?","ГГ")
		if GameState.day2_ring_placed:
			await player.say_manual_line("Я кольцо отнёс, как она просила. На могилу мужа.","ГГ")
		await player.say_manual_line("Операция прошла хорошо! Утром сама позвонила. А я всю ночь за неё молилась.","Кухарка")
		await player.say_manual_line("Кушайте, батюшка. Я пока к людям.","Кухарка")
		await _look_at(TABLE,.6)
		await _fade(1.,.22)
		cook.hide()
		await _fade(0.,.32)
		_jobs()
		_lock(false)
	elif pies.is_empty():
		_goal("jobs","Нарубить четыре полена у бани")

func _jobs() -> void:
	yard = world.get_node_or_null(WorldStream.SHARED_YARD_NODE)
	if not is_instance_valid(yard):
		push_error("[Family] Required shared yard is not mounted.")
		return
	GameState.current_tasks = {"chop_wood":false,"deliver_water":false}
	yard.reparent(self,true)
	yard.show()
	for child in yard.get_children():
		if child is Node3D:
			child.visible = child.name in [&"Axe",&"ChopBlock",&"Stack",&"Logs",&"Well"]
	wood.setup(self,work,yard)
	player.hand_occupancy_changed.connect(_on_hand_occupancy_changed)
	_target(yard.get_node("Well/Rim").global_position,Vector3(1.2,.95,1.1),"water","[Удерживать E] Поднять ведро",_water,1.5, player.hands_available)
	_target(TABLE+Vector3.LEFT*.48,Vector3(.82,.55,.89),"carry","[E] Поставить ведро у стола",_deliver)
	_goal("eat","Нарубить четыре полена у бани · пирожки можно доесть")
	wood.refresh()

func jobs_open() -> bool: return stage in ["eat","jobs"] and yard != null

func finish_job(id:String) -> void:
	GameState.complete_task(id)
	if id=="chop_wood":
		_goal("water","Поднять ведро из колодца перед храмом")
	else:
		_goal("pray","Вернуться к прихожанам между скамьями")

func _water() -> void:
	if stage != "water" or not player.claim_scripted_hands(self):return
	_goal("raising","")
	await create_tween().tween_method(yard.set_well_progress,0.,1.,1.1).finished
	yard.set_bucket_visible(false)
	bucket = yard.make_held_item(&"Bucket")
	player.hand_slot.add_child(bucket)
	_goal("carry","Поставить ведро у левого края кухонного стола")

func _deliver() -> void:
	if stage != "carry" or not is_instance_valid(bucket):return
	bucket.reparent(self,false)
	bucket.transform = Transform3D(Basis.IDENTITY,TABLE+Vector3(-.85,-.81,0))
	player.release_scripted_hands(self)
	finish_job("deliver_water")

func _exit_tree() -> void:
	if is_instance_valid(player):
		player.release_scripted_hands(self)
		if is_instance_valid(bucket) and bucket.get_parent() == player.hand_slot:
			bucket.queue_free()

var speaking := false

func _angel_line(words:String) -> void:
	speaking = true
	await player.say_manual_line(words,"Ангелесса")
	speaking = false
	room.actor.set_mouth_open(0.)

func _process(_dt:float) -> void:
	if speaking:
		var label:Label = player.hint_label
		var index := label.visible_characters-1
		var letter := label.text[index].to_lower() if index>=0 and index<label.text.length()-1 else ""
		var open := 0.
		if letter != "" and letter != letter.to_upper():
			open = .82 if "аеёиоуыэюя".contains(letter) else .28
		room.actor.set_mouth_open(open)
	if stage=="pray" and absf(player.global_position.x)<2.5 and absf(player.global_position.z)<5.8:
		_goal("praying","")
		_lock(true)
		await _look_at(Vector3(0,1.15,-6.5))
		await player.say_manual_line("Батюшка, помолитесь за нас. И благословите на дорогу.","Прихожанин")
		await player.say_manual_line("Господи, сохрани тех, кто в пути, и тех, кто ждёт их дома. Аминь.","ГГ")
		_lock(false)
		_goal("bless","Благословить прихожан · 8")

func _altar() -> void:
	_goal("angel","Подойти к Ангелессе у алтаря")
	room.create(Callable(),Callable())
	room._air.stop()
	room.chair.reparent(self,false)
	room.chair.position = ALTAR
	room.chair.show()
	var light := OmniLight3D.new()
	add_child(light)
	light.position = ALTAR+Vector3(-.9,2.3,1.)
	light.light_color = Color("#ffe5b1")
	light.omni_range = 4.
	light.light_energy = 2.
	create_tween().tween_method(room.actor.set_arrival,0.,1.,1.5)
	_target(ALTAR+Vector3(0,.78,.49),Vector3(1.3,1.6,.85),"angel","[E] Поговорить",_talk)

func _choose(options:Array) -> int:
	var rows := []
	for i in options.size():
		rows.append([options[i],answered.emit.bind(i)])
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var layer := UI.choices(self,"",rows,true,"ГГ")
	var result:int = await answered
	layer.queue_free()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	player.lock_interact_until_released()
	return result

func _talk() -> void:
	_lock(true)
	_goal("talk","")
	var lens:Camera3D = player.get_node("Camera3D")
	var original := lens.fov
	create_tween().set_trans(Tween.TRANS_SINE).tween_property(lens,"fov",original*.78,.7)
	await _look_at(ALTAR+Vector3(0,.93,.53),.7)
	await _angel_line("Помнишь, как ты стоял под окнами? Что бы ты сейчас сказал тому человеку?")
	var first := await _choose(["Я бы сказал ему, сколько всего он пропустил.","Я устал. Просто оставил бы его в покое."])
	room.actor.relax_to_cheek()
	if first==0:
		await _angel_line("А помнишь, как она тянулась к звезде? Ей ведь тогда всего-то и нужно было, чтобы ты её поднял.")
	else:
		await _angel_line("Я знаю. Ты долго шёл. Осталось дойти до своих дверей.")
	var question := await _choose(["Сколько времени прошло?","А что со мной там, в снегу?","Я хочу домой."])
	await _angel_line(["До Нового года полтора часа. Успеешь.","Ель укрыла тебя от ветра. Сил дойти до дома хватит.","Я знаю. Ты ведь уже выбрал, к кому идти."][question])
	await _angel_line("Спасибо тебе за тех, кому ты здесь помог. Возьми подарок. Откроешь, когда вернёшься.")
	await player.say_manual_line("Спасибо.","ГГ")
	await _angel_line("Береги себя и свою семью. Другого шанса не будет. Прощай.")
	await create_tween().tween_method(room.actor.set_arrival,1.,0.,1.4).finished
	room.chair.hide()
	create_tween().set_trans(Tween.TRANS_SINE).tween_property(lens,"fov",original,.65)
	gift = Node3D.new()
	add_child(gift)
	gift.position = ALTAR+Vector3.FORWARD*.05
	room._fit_model(load(ART+"kaykit/present_C_red.gltf"),gift,Vector3(.56,.17,.47),Vector3.UP*.18)
	var box := preload("res://assets/retroworld/3D_Retro_World 0.01/GLTF/Props/Camp/IceBox.glb")
	var bottom := room._fit_model(box,gift,Vector3(.54,.19,.45),Vector3.ZERO)
	_tint(bottom,Color("#98261d"))
	await _look_at(gift.position+Vector3.UP*.18,.65)
	_target(gift.position+Vector3.UP*.23,Vector3(.68,.56,.62),"gift","[E] Взять подарок",_fall)
	_goal("gift","Взять подарок у алтаря")
	_lock(false)

func _drift(t:float, item:Node3D, camera:Camera3D, start:Vector3) -> void:
	# The chair drops first. Loose objects lag, then cross the upward view.
	var lift := smoothstep(.12,.55,t)
	var lag := start.x*.48
	var depth := lerpf(start.z,1.7+lag,lift)
	var height := lerpf(start.y-1.44,4.1+lag,lift)
	item.position = camera.position + Vector3(start.x*1.27-.62*t,height,depth-1.36)

func _fall() -> void:
	_goal("fall","")
	_lock(true)
	await _fade(1.,.42)
	var cam := Camera3D.new()
	room.add_child(cam)
	cam.environment = room.environment()
	# On this camera only: a dark fall, not a glowing volume around the viewer.
	cam.environment.glow_enabled = false
	cam.environment.volumetric_fog_enabled = false
	# The set is below the church. Keep the real terrain out of the upward shot.
	cam.far = 60.
	cam.position = Vector3(0,1.44,1.36)
	cam.rotation.x = -.55
	cam.make_current()
	var proxy := Node3D.new()
	room.add_child(proxy)
	var debris := [
		["res://assets/world_rework_art/house_rooms/iron_bed.glb",Vector3(2,.85,1),Vector3(-1.8,.1,-2.8)],
		["res://scenes/props/altar/candlestick.tscn",Vector3(.22,.56,.22),Vector3(.85,.5,-.7)],
		[ART+"christmas-tree-decorated.glb",Vector3(1.2,2.2,1.2),Vector3(1.9,-1.3,-2.8)],
		["res://scenes/props/wooden_chair.tscn",Vector3(.55,1.,.52),Vector3(-.78,-.8,-.9)]]
	for item in debris:
		var anchor := Node3D.new()
		room.add_child(anchor)
		anchor.position = item[2]
		room._fit_model(load(item[0]),anchor,item[1],Vector3.ZERO)
		var tumble := create_tween().set_parallel()
		tumble.tween_property(anchor,"rotation",Vector3(2.,item[2].x,1.3),Room.DROP_SECONDS)
		tumble.tween_method(_drift.bind(anchor,cam,item[2]),0.,1.,Room.DROP_SECONDS)
	_fade(0.,.4)
	create_tween().tween_callback(_fade.bind(1.,Room.CLOSE_SECONDS)).set_delay(Room.DROP_SECONDS-Room.CLOSE_SECONDS)
	await room.drop(cam, proxy, true)
	cam.reparent(self)
	for sibling in world.get_children():
		if sibling is Node3D and sibling != self and sibling != player:
			sibling.hide()
	for child in get_children():
		if child is Node3D and child != cam and child != gift:
			child.hide()
	_forest_return = ForestReturn.new()
	add_child(_forest_return)
	await _forest_return.wake(cam, gift, player)
	_goal("open","")
	_target(gift.global_position,Vector3.ONE,"open","[E] Открыть подарок",_open)
	player.set_scripted_interaction(targets.back())
	player.set_interaction_hidden(false)
	player.lock_interact_until_released()

func _open() -> void:
	player.set_scripted_interaction(null)
	_lock(true)
	_goal("end","")
	var lid := gift.get_child(0)
	var lift := create_tween().set_trans(Tween.TRANS_SINE)
	lift.tween_property(lid,"position",lid.position+Vector3(0,.32,0),.38)
	lift.tween_callback(_unpack)
	lift.tween_property(lid,"position:x",lid.position.x+.94,.54)
	lift.parallel().tween_property(lid,"position:y",lid.position.y-.18,.54)
	await lift.finished
	var note := preload("res://scenes/ui/note_ui.gd").new()
	note.dramatic_reveal = false
	note.document_type = "ЗАПИСКА"
	add_child(note)
	note.open(["Дальше ты сам"])
	await note.closed
	note.queue_free()
	player.lock_interact_until_released()
	await player.say_manual_line("Мандарины… Кукла для дочки. А на самом дне — звезда.")
	player.fade_rect.get_parent().move_child(player.fade_rect,0)
	await _fade(1.,1.3)
	await player.say_manual_line("Это был не сон… Спасибо.","ГГ")
	await _handoff_family_ending()

func _request_family_ending() -> Error:
	return await GameState.trigger_ending("family")

func _handoff_family_ending() -> void:
	var result := await _request_family_ending()
	if result == OK or not is_inside_tree():
		return
	# The fall is finished and the gift is already open. Keep that camera,
	# the unpacked contents and score, but let the player retry the handoff.
	await _fade(0.,.40)
	player.fade_rect.hide()
	if not is_instance_valid(_ending_retry_target):
		_target(to_local(gift.global_position),Vector3.ONE,"retry_end","[E] Повторить переход",_retry_family_ending)
		_ending_retry_target = targets.back()
	_goal("retry_end","Не удалось открыть титры. Повторить переход")
	player.set_scripted_interaction(_ending_retry_target)
	player.set_interaction_hidden(false)
	player.crosshair.visible = TapePreferences.aim and not player.is_world_hud_masked()
	player.lock_interact_until_released()

func _retry_family_ending() -> void:
	if stage != "retry_end":
		return
	_goal("end", "")
	player.set_scripted_interaction(null)
	_lock(true)
	player.crosshair.hide()
	await _fade(1.,.32)
	await _handoff_family_ending()

func _unpack() -> void:
	# The first note belongs to the reveal, not the later black credits screen.
	GameState.begin_family_ending_music()
	if is_instance_valid(_forest_return):
		_forest_return.fade_air_into_ending()
	room._fit_model(load(ART+"nutcracker-soldier.glb"),gift,Vector3(.1,.32,.09),Vector3(-.12,.07,-.06))
	var star := room._fit_model(load(ART+"christmas-tree-star-gold.glb"),gift,Vector3(.2,.2,.04),Vector3(.08,.11,-.09))
	_tint(star,Color("#c12618"))
	for i in 3:
		var fruit := room._fit_model(load(ART+"christmas-bauble-red.glb"),gift,Vector3(.11,.093,.11),Vector3(.12*i-.1,.105,.09))
		_tint(fruit,Color("#ff861b"))

func _tint(prop:Node3D, color:Color) -> void:
	for mesh in prop.find_children("*","MeshInstance3D",true,false):
		mesh.material_override = Props.paint(color,.57)
