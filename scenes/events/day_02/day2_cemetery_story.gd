extends Node3D

const S = GameState.Day2Stage
const Target := preload("day2_target.gd")
const MorningConsequences := preload("day2_morning_consequences.gd")
const ViewHands := preload("day2_view_hands.gd")
const Microphone := preload("day2_mic.gd")
const Cues := preload("res://scripts/game_cues.gd")
const OLD_WOMAN := preload("res://assets/characters/parishioners/day1_01_oldwoman/day1_01_oldwoman.character.tres")
const DemonIdentity := preload("res://scenes/characters/demon_identity.gd")
const GRAVE := preload("res://assets/models/winter_cemetery/Gravestone_Cross_01.glb")
const STONE := preload("res://assets/materials/grounds/yard_stone_grain.tres")
const DARK_STONE := preload("res://assets/materials/grounds/winter_rock.tres")
const BRONZE := preload("res://assets/materials/finish_library/patinated_bronze.tres")
const SPRUCE := preload("res://scenes/props/spruce_a.tscn")
const HEART := preload("res://assets/audio/story_a/intro_heartbeat.wav")
const BREATH := preload("res://assets/audio/story_a/intro_breath.ogg")
const LAUGH := preload("res://assets/audio/sfx/it_laughs_at_you.wav")
const CRASH := preload("res://assets/audio/story_a/tree_lands.wav")
const STONE_STEP := preload("res://assets/audio/ui/stone_turn.wav")
const GRAVE_STATION := 48.0
const GRAVE_LATERAL := -2.7
const SILHOUETTE_STATION := -7.0
const LATERAL_FENCE := 18.0
const REVEAL_WALK := 4.8
const PLAYER_CLEARANCE := .39
# No canonical names were found in the script. Only these editable initials show.
const RING_INITIALS := "А · М"

var cemetery: Node3D
var _player: CharacterBody3D
var _mic: Node
var _woman: StaticBody3D
var _ring: MeshInstance3D
var _grave: StaticBody3D
var _tree: Node3D
var _entry: StaticBody3D
var _shade: Node3D
var _silhouette_done := false
var _spoken_scare := false
var _shadow_elapsed:=0.
var _shadow_beat:Tween
var _lit_busy := false
var _locked := false
var _search_warned := false
var _inside_breach := false
var _previous_can_move := true
var _previous_look := true
var _horror_ui: CanvasLayer
var _cover: ColorRect
var _shadow_places: Array[MeshInstance3D] = []
var _tomb_lights: Array[OmniLight3D] = []
var _grave_candle: MeshInstance3D
var _actor_root: Node3D
var _angels: Array[Dictionary] = []
var _trail: Array[Vector3] = []
var _walked := 0.0
var _reveal_point := Vector3.ZERO
var _behind_sound := false
var _scare_shown := false
var _recovering := false
var _poll := 0.0
var _beat := 0.0
var _angel_sound := 1.1
var _sound_rng := RandomNumberGenerator.new()
var _memorial_ring: MeshInstance3D
var _evening: Node3D
var _hands: Node3D
var _air: Node3D
var _gate_target: StaticBody3D
var _gate_moving := false
var _last_world := Vector3.INF
var _noticed_face := false
var _chase_age := 0.
var _fallback_wait := 0.
var _second_step := false
var _track_origin := Vector3.ZERO
var _cut_gust: CPUParticles3D
var _spawned := false
var _built := false
var _waiting_for_bath := false
var _previous_stage := -1
var _morning_art: Node3D
var _story_ray := PhysicsRayQueryParameters3D.new()
var _ray_owner := RID()


func _ready() -> void:
	add_to_group("day2_cemetery_story")
	_sound_rng.randomize()
	_mic = Microphone.new()
	_mic.name = "LocalLevelMeter"
	add_child(_mic)
	GameState.state_changed.connect(_sync)
	_resume_story.call_deferred()


func _resume_story() -> void:
	if _stage(S.CHASE) and _angels.is_empty():
		GameState.set_day2_stage(S.ESCAPED)
	_sync()


func _sync() -> void:
	if not _active():
		if is_instance_valid(_morning_art):
			_morning_art.sync()
		if _built:
			_mic.stop()
			_clear_angels()
			_woman.hide()
			_tomb_fixture(false)
			_set_tree(false)
		_previous_stage = -1
		return
	_get_player()
	if not _built:
		var world := cemetery.get_parent()
		if world.has_method("sauna_is_ready") and not world.sauna_is_ready():
			# Normal Day 2 arrives with the bath already staged. A debug
			# in-place day jump may need the same room from the local queue.
			if not _waiting_for_bath:
				_waiting_for_bath = true
				_resume_after_bath.call_deferred(world)
			return
		_build()
	if not is_instance_valid(_player) or not _built:
		return
	var stage := GameState.day2_stage
	_morning_art.sync()
	_woman.visible = stage == S.MORNING or stage == S.RING
	_woman.collision_layer = 2 if _woman.visible else 0
	_ring.visible = stage == S.RING
	_tomb_fixture(stage >= S.LITIA)
	_set_tree(stage >= S.SEARCH)
	cemetery.set_day2_breach(false)
	if is_instance_valid(_memorial_ring): _memorial_ring.visible = GameState.day2_ring_placed or stage >= S.SEARCH
	if _previous_stage != stage:
		_previous_stage = stage
		if stage == S.MORNING:
			_silhouette_done = false
			_lit_busy = false
		if stage == S.SEARCH:
			_search_warned = GameState.day2_retry > 0
			_noticed_face = GameState.day2_retry>0
			_spoken_scare = GameState.day2_retry>0
			_shadow_elapsed=2.0 if _spoken_scare else 0.0
			if _shadow_beat and _shadow_beat.is_valid(): _shadow_beat.kill()
			_inside_breach = false
			_clear_angels()
		if stage == S.ESCAPED:
			_scare_shown = false
			_behind_sound = false
			_walked = 0.
			_chase_age = 0.
			_fallback_wait = 0.
			_second_step = false
			_last_world = Vector3.INF
			_trail.clear()
		if stage in [S.YARD_SAFE,S.LATCHED,S.COMPLETE]:
			_mic.stop()
			_trail.clear()
			if stage == S.YARD_SAFE or (stage in [S.LATCHED,S.COMPLETE] and GameState.day2_bath < GameState.Day2Bath.ANSWERED):
				_evening.ensure_watchers.call_deferred()
	if is_instance_valid(_gate_target): _gate_target.set_deferred("collision_layer",2 if stage == S.YARD_SAFE else 0)
	_update_goal()


func _active() -> bool:
	return GameState.day == 2 and GameState.day2_story_active


func _get_player() -> CharacterBody3D:
	if not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as CharacterBody3D
	return _player


func _update_goal() -> void:
	if _locked:
		_player.set_routine_objective("")
		_player.set_cemetery_objective("")
		return
	var goal := ""
	match GameState.day2_stage:
		S.MORNING: goal = "Поговорите с пожилой прихожанкой"
		S.RING: goal = "Осмотрите кольцо"
		S.BREAKFAST: goal = "Позавтракайте на кухне"
		S.DUTIES:
			var remaining := PackedStringArray()
			if not GameState.current_tasks.get("clean_yard",false):
				remaining.append("Уберите двор")
			if not GameState.current_tasks.get("fix_organ",false):
				remaining.append("Почините орган")
			goal = " · ".join(remaining)
		S.MOLEBEN: goal = "Отслужите молебен у аналоя"
		S.PILGRIMAGE: goal = "Спуститесь по лесной тропе к кладбищу"
		S.LITIA: goal = "Отслужить заупокойную литию" if GameState.day2_ring_placed else "Найдите могилу Самуила Игнатовича Надеждина"
		S.SEARCH: goal = "Найти выход с кладбища"
		S.ESCAPED,S.CHASE: goal = "Добраться до калитки храма"
		S.YARD_SAFE,S.LATCHED,S.COMPLETE: goal = GameState.day2_evening_goal()
	_player.set_cemetery_objective(goal if GameState.day2_stage >= S.PILGRIMAGE else "")
	_player.set_routine_objective(goal if GameState.day2_stage < S.PILGRIMAGE else "")


func _build() -> void:
	if not is_instance_valid(_get_player()):
		return
	_built = true
	_morning_art = MorningConsequences.new()
	_morning_art.name = "MorningConsequences"
	_morning_art.story = self
	add_child(_morning_art)
	_actor_root = Node3D.new()
	_actor_root.name = "ForestEncounter"
	add_child(_actor_root)
	_woman = _target("Day2MorningVisitor", Vector3(8.20,.055,-5.54), Vector3(.70,1.74,.42),
		func(): return "[E] Поговорить" if _stage(S.MORNING) and not _locked else ("[E] Осмотреть кольцо" if _stage(S.RING) and not _locked else ""),
		_morning_interact)
	var visitor := OLD_WOMAN.create_sprite()
	visitor.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	visitor.shaded = true
	visitor.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	visitor.height = 1.56
	visitor.face_camera = true
	visitor.animation = "breathing"
	visitor.animation_amount = .63
	_woman.add_child(visitor)
	_ring = _ring_mesh()
	_ring.position = Vector3(.19,.94,.26)
	_ring.rotation_degrees = Vector3(-18,24,12)
	_woman.add_child(_ring)
	var sleeve := CapsuleMesh.new()
	sleeve.radius = .075
	sleeve.height = .37
	sleeve.radial_segments = 9
	var cloth := StandardMaterial3D.new()
	cloth.albedo_color = Color("1a1920")
	cloth.roughness = .95
	var offered_hand := _put_mesh(_ring,sleeve,Vector3(-.035,-.16,-.04),cloth)
	offered_hand.rotation_degrees = Vector3(37,0,-21)
	_grave = _target("Могила Самуила Игнатовича Надеждина", _site(GRAVE_STATION,GRAVE_LATERAL),Vector3(1.05,1.35,.42),
		func(): return ("[E] Отслужить заупокойную литию" if GameState.day2_ring_placed else "[E] Положить кольцо") if _stage(S.LITIA) and not _lit_busy and not _locked else "",
		_on_grave, 3)
	_grave.rotation.y = .79
	var stone := GRAVE.instantiate() as Node3D
	_grave.add_child(stone)
	stone.scale = Vector3.ONE * .94
	stone.position.z = -.22
	var foundation := _make_box("Ледяное основание",Vector3(1.14,.20,.51),Vector3(0.,.09,.057),STONE)
	_grave.add_child(foundation)
	var carved := DARK_STONE.duplicate() as Material
	_grave.add_child(_make_box("Тело памятника",Vector3(.95,.91,.35),Vector3(0.,.62,.035),carved))
	_grave.add_child(_make_box("Плечо памятника",Vector3(.88,.10,.34),Vector3(0.,1.115,.034),carved))
	var panel_mat := StandardMaterial3D.new()
	panel_mat.albedo_color = Color("44463e")
	panel_mat.roughness = .93
	var plaque := _make_box("Вставка с именем",Vector3(.79,.34,.03),Vector3(0.,.73,.222),panel_mat)
	_grave.add_child(plaque)
	var engraving := Label3D.new()
	engraving.name = "Гравировка"
	engraving.text = "САМУИЛ ИГНАТОВИЧ\nНАДЕЖДИН"
	engraving.position = Vector3(0.,.73,.24)
	engraving.pixel_size = .0031
	engraving.font_size = 20
	engraving.outline_size = 3
	engraving.outline_modulate = Color("292520")
	engraving.modulate = Color("eee4d4")
	engraving.shaded = true
	engraving.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	_grave.add_child(engraving)
	var stem := CylinderMesh.new()
	stem.top_radius = .052
	stem.bottom_radius = .063
	stem.height = .15
	stem.radial_segments = 9
	var holder := MeshInstance3D.new()
	holder.mesh = stem
	holder.material_override = BRONZE
	holder.position = Vector3(.47,.10,.27)
	_grave.add_child(holder)
	var light := OmniLight3D.new()
	light.name = "Grave votive"
	light.position = Vector3(.46,.91,1.03)
	light.omni_range = 2.4
	light.light_color = Color("ffd0a1")
	light.light_energy = .53
	light.shadow_enabled = true
	_grave.add_child(light)
	_tomb_lights.append(light)
	var flame := SphereMesh.new()
	flame.radius = .038
	flame.height = .085
	var flame_mat := StandardMaterial3D.new()
	flame_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flame_mat.albedo_color = Color("fddaa7")
	_grave_candle = MeshInstance3D.new()
	_grave_candle.mesh = flame
	_grave_candle.material_override = flame_mat
	_grave_candle.position = Vector3(.47,.197,.27)
	_grave.add_child(_grave_candle)
	_memorial_ring = _ring_mesh()
	_memorial_ring.name = "Кольцо у свечи"
	_memorial_ring.position = Vector3(.36,.21,.258)
	_memorial_ring.rotation.z = -.095
	_memorial_ring.scale = Vector3.ONE * ViewHands.OFFERING_RING_SCALE
	_grave.add_child(_memorial_ring)
	_memorial_ring.hide()
	_gate_target = _target("Засов калитки",to_local(Vector3(-14.,.73,-29.74)),Vector3(.51,.52,.24),
		func(): return "[E] Закрыть калитку" if _stage(S.YARD_SAFE) and not _locked and not _gate_moving and _player.global_position.z > -30.05 else "",_close_yard_gate,0)
	_hands = ViewHands.new()
	_hands.name = "Руки героя"
	add_child(_hands)
	_evening = preload("res://scenes/events/day_02/day2_evening.gd").new()
	_evening.name = "Вторая ночь"
	_evening.story = self
	add_child(_evening)
	_air = preload("res://scenes/events/day_02/day2_night_air.gd").new()
	_air.name = "Метель на спуске"
	add_child(_air)
	var gust_tree:=SPRUCE.instantiate() as Node3D
	gust_tree.name="Ель на ветру"
	gust_tree.position=_site(-24.,-2.65)
	gust_tree.scale=Vector3.ONE*.78
	add_child(gust_tree)
	var perch := SPRUCE.instantiate() as Node3D
	perch.name = "Ель у привала"
	perch.position = _site(SILHOUETTE_STATION + .45,-3.68)
	perch.scale = Vector3.ONE * .73
	add_child(perch)
	_air.bind_spruce(gust_tree)
	_build_fallen_tree()
	_build_shadows()
	_horror_ui = CanvasLayer.new()
	_horror_ui.layer = 30
	add_child(_horror_ui)
	_cover = ColorRect.new()
	_cover.color = Color.TRANSPARENT
	_cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_horror_ui.add_child(_cover)
	_cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_cover.hide()


func _resume_after_bath(world: Node) -> void:
	var complete: bool = is_instance_valid(world) and await world.ensure_sauna_ready()
	_waiting_for_bath = false
	if complete and is_inside_tree():
		_sync()


func _stage(value: int) -> bool:
	return _active() and int(GameState.day2_stage) == value


func _target(title: String, at: Vector3, dimensions: Vector3, prompt: Callable, action: Callable, layer := 2) -> StaticBody3D:
	var target := Target.new()
	target.name = title
	target.position = at
	target.prompt = prompt
	target.action = action
	target.collision_layer = layer
	target.collision_mask = 0
	add_child(target)
	_attach_box(target,dimensions,Vector3.UP*dimensions.y*.5)
	return target


func _attach_box(body: StaticBody3D, size: Vector3, center: Vector3) -> CollisionShape3D:
	var box := BoxShape3D.new()
	box.size = size
	var shape := CollisionShape3D.new()
	shape.shape = box
	shape.position = center
	body.add_child(shape)
	return shape


func _make_box(title: String, size: Vector3, center: Vector3, material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var view := MeshInstance3D.new()
	view.name = title
	view.mesh = mesh
	view.position = center
	view.material_override = material
	return view


func _ring_mesh() -> MeshInstance3D:
	var hoop := TorusMesh.new()
	hoop.inner_radius = .028
	hoop.outer_radius = .048
	hoop.rings = 28
	hoop.ring_segments = 10
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("d6a86d")
	mat.metallic = .84
	mat.roughness = .32
	var view := MeshInstance3D.new()
	view.mesh = hoop
	view.material_override = mat
	return view


func _site(station: float, side := 0.) -> Vector3:
	var at: Vector3 = cemetery._point(station,side)
	var terrain: float = cemetery._terrain_surface_y(at)
	if is_finite(terrain):
		at.y = terrain
	return to_local(cemetery.to_global(at))


func _lock() -> void:
	_locked = true
	_previous_can_move = _player.can_move
	_previous_look = bool(_player.get("_look_enabled"))
	_player.can_move = false
	_player.velocity = Vector3.ZERO
	_player.set_look_enabled(false)
	_player.set_interaction_hidden(true)
	_player.set_scripted_pause_allowed(true)
	_update_goal()


func _unlock() -> void:
	_locked = false
	if not is_instance_valid(_player):
		return
	_player.can_move = _previous_can_move
	_player.set_look_enabled(_previous_look)
	_player.set_interaction_hidden(false)
	_player.set_scripted_pause_allowed(false)
	_player.lock_interact_until_released()
	if _active():
		_update_goal()


func _say(lines: Array) -> void:
	for line in lines:
		if not is_instance_valid(_player) or not _active():
			return
		if line is String:
			await _player.say_manual_line(line)
		else:
			await _player.say_manual_line(str(line[1]),str(line[0]))


func _morning_interact() -> void:
	if _stage(S.MORNING):
		await _talk_to_woman()
	elif _stage(S.RING):
		await _inspect_ring()


func _talk_to_woman() -> void:
	if not _stage(S.MORNING) or _locked:
		return
	_lock()
	await _say([
		["Пожилая прихожанка","Доброе утро, батюшка. У меня к вам просьба. Сегодня я уезжаю в областную больницу, на операцию."],
		["Пожилая прихожанка","Не могли бы вы отслужить небольшую заупокойную литию у моего мужа на могиле? Самуил Игнатович Надеждин. Он на старом кладбище, за храмом."],
		["Пожилая прихожанка","Мы с ним всю жизнь не разлучались. Как любили друг друга… А потом его не стало."],
		["ГГ","Конечно. Сегодня после службы схожу к нему."],
		["Пожилая прихожанка","Спасибо вам. Вот, возьмите."],
	])
	if _stage(S.MORNING):
		# The sleeve comes forward with the offered ring. It remains in her
		# hand until the second interaction, rather than jumping to inventory.
		var offered := _ring.position
		var facing := (_player.global_position-_woman.global_position)
		facing.y = 0.
		facing = facing.normalized()
		var start := Vector3(0.,.88,0.) + facing*.10
		_ring.position = start
		GameState.set_day2_stage(S.RING)
		var offer := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		offer.tween_property(_ring,"position",Vector3(0.,offered.y,0.)+facing*.44,.38)
		await offer.finished
	_unlock()


func _inspect_ring() -> void:
	if not _stage(S.RING) or _locked:
		return
	_lock()
	_ring.hide()
	var camera := get_viewport().get_camera_3d()
	var close := _ring_mesh()
	if is_instance_valid(camera):
		close.position = Vector3(.086,-.045,-.36)
		close.rotation_degrees = Vector3(79,13,-16)
		close.material_override.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		camera.add_child(close)
		var marks := Label3D.new()
		marks.text = RING_INITIALS
		marks.position = Vector3(0.,.013,.003)
		marks.rotation.x = -PI*.5
		marks.pixel_size = .00038
		marks.font_size = 17
		marks.outline_size = 2
		marks.modulate = Color("2c190e")
		close.add_child(marks)
	await _say([
		"Кольцо… Моё? «%s». На внутренней стороне наши с женой инициалы. Как оно оказалось у неё?" % RING_INITIALS,
		"Я скучаю по ним. Столько всего натворил… Если справлюсь со службой и вернусь домой, всё ещё можно изменить.",
	])
	if is_instance_valid(close):
		close.free()
	if _stage(S.RING):
		GameState.set_day2_stage(S.BREAKFAST)
	_unlock()


func serve_moleben() -> void:
	if not _stage(S.MOLEBEN) or _locked:
		return
	_lock()
	await _say([
		["ГГ","Господи, услыши молитву мою. Укрепи болящих и тех, кто ныне в дороге."],
		["ГГ","Даруй им помощь и мир. Аминь."],
		"С делами покончено. Уже темно, но я обещал. Пора искать могилу на кладбище.",
	])
	if _stage(S.MOLEBEN):
		GameState.set_day2_stage(S.PILGRIMAGE)
		GameState.set_phase(GameState.Phase.NIGHT)
	_unlock()


func _tomb_fixture(light_on: bool) -> void:
	if not is_instance_valid(_grave):
		return
	for light in _tomb_lights:
		light.visible = light_on
	_grave_candle.visible = light_on


func _spirit_on_tree(camera: Camera3D) -> void:
	if _silhouette_done or _locked or not _stage(S.PILGRIMAGE):
		return
	_silhouette_done = true
	_lock()
	_shade = Node3D.new()
	_shade.name = "Рогатый силуэт"
	_shade.set_meta(&"character_id", DemonIdentity.ID)
	# The actor sits at the tip of a supported branch, closer than the
	# surrounding needles. Calculate the tip from the authentic approach;
	# the supporting branch is fixed once the player starts this beat.
	var trunk_world := to_global(_site(SILHOUETTE_STATION + .45,-3.68) + Vector3.UP*3.62)
	var toward_path := camera.global_position - trunk_world
	toward_path.y = 0.
	var branch_tip := trunk_world + toward_path.normalized()*2.82 - Vector3.UP*.24
	add_child(_shade)
	_shade.global_position = branch_tip
	var limb := CylinderMesh.new()
	limb.height = trunk_world.distance_to(branch_tip) + .34
	limb.top_radius = .084
	limb.bottom_radius = .19
	limb.radial_segments = 7
	var branch := _put_mesh(self,limb,to_local(trunk_world.lerp(branch_tip,.49)),preload("res://assets/materials/grounds/yard_wood.tres"))
	var branch_axis := (branch_tip-trunk_world).normalized()
	var branch_side := branch_axis.cross(Vector3.UP).normalized()
	branch.global_basis = Basis(branch_side,branch_axis,branch_side.cross(branch_axis))
	# Keep the artist's real horn/hair/arm silhouette. Its alpha alone is
	# sampled, so no face or colour leaks out of the branch-side shadow.
	var tint := ShaderMaterial.new()
	tint.shader = preload("res://scenes/events/day_02/day2_tree_spirit.gdshader")
	tint.set_shader_parameter("portrait", DemonIdentity.FULL_ART)
	_build_perched_rig(_shade,tint)
	var painting := QuadMesh.new()
	painting.size = Vector2(.755,1.68)
	painting.subdivide_depth = 26
	painting.subdivide_width = 4
	var perched := _put_mesh(_shade,painting,Vector3(.035,.135,.065),tint)
	perched.name="Силуэт Демонессы на ветви"
	perched.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shade.look_at(Vector3(camera.global_position.x,_shade.global_position.y,camera.global_position.z), Vector3.UP)
	_spatial(_shade.global_position,LAUGH,-10.5,.88)
	# The player is on the real trail; do not fake a cut or change its position.
	_face(_shade.global_position + Vector3.UP*.70)
	await get_tree().create_timer(.49,false).timeout
	await _say([
		["Незнакомка","Не спеши. На этой тропе все к кому-нибудь идут."],
		["ГГ","Кто здесь?"],
		["Незнакомка","Узнаешь. Скоро мы встретимся снова."],
	])
	var fade := create_tween()
	fade.tween_method(func(amount: float) -> void: tint.set_shader_parameter("opacity",amount),1.,0.,.35)
	await fade.finished
	if is_instance_valid(_shade):
		_shade.queue_free()
	if _stage(S.PILGRIMAGE):
		GameState.set_day2_stage(S.LITIA)
	_unlock()


func _build_perched_rig(parent: Node3D, tint: ShaderMaterial) -> SubViewport:
	# The branch's seated deformation receives the alpha of the same
	# articulated Demoness rig; no source RGB is revealed in this encounter.
	var silhouette_rig := preload("res://assets/characters/demon_girl/demon_girl.rig.tres") as SpriteRigDef
	var vp := SubViewport.new()
	vp.name = "PerchedRigViewport"
	vp.size = Vector2i(461,1024)
	vp.transparent_bg = true
	vp.disable_3d = true
	vp.gui_disable_input = true
	vp.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	parent.add_child(vp)
	var puppet := SpriteRig.new()
	puppet.name = "PerchedRig"
	puppet.rig_def = silhouette_rig
	puppet.ground_shadow = false
	puppet.canvas_tilt = false
	puppet.auto_orbit = false
	puppet.use_normal_maps = false
	puppet.breath_depth = 1.0
	puppet.sway_amount = 1.0
	puppet.depth_scale = 0.0
	vp.add_child(puppet)
	var canvas := Vector2(silhouette_rig.canvas_size)
	var rig_scale := float(vp.size.y)/canvas.y
	puppet.set_rig_transform(Vector2(vp.size)*.5-(canvas*.5-silhouette_rig.feet_pivot)*rig_scale,rig_scale)
	tint.set_shader_parameter("portrait", vp.get_texture())
	DemonIdentity.plate_profile(false).bind_paper(tint)
	return vp

func _put_mesh(parent: Node3D, mesh: Mesh, at: Vector3, tint: Material) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.mesh = mesh
	view.material_override = tint
	view.position = at
	parent.add_child(view)
	return view


func _face(at: Vector3) -> void:
	var head := _player.get_node_or_null("Head") as Node3D
	if not is_instance_valid(head):
		return
	var offset: Vector3 = at - head.global_position
	var yaw := atan2(-offset.x,-offset.z)
	var pitch := atan2(offset.y,Vector2(offset.x,offset.z).length())
	var move := create_tween().set_parallel().set_trans(Tween.TRANS_SINE)
	move.tween_property(_player,"rotation:y",_player.rotation.y+angle_difference(_player.rotation.y,yaw),.48)
	move.tween_property(head,"rotation:x",pitch,.48)


func _on_grave() -> void:
	if GameState.day2_ring_placed:
		await _begin_litia()
	elif _stage(S.LITIA) and not _locked:
		_lock()
		await _hands.place_ring(get_viewport().get_camera_3d(), _memorial_ring.global_position, _place_memorial_ring)
		_unlock()


func _place_memorial_ring() -> void:
	GameState.day2_ring_placed = true
	_memorial_ring.show()
	_spatial(_memorial_ring.global_position, preload("res://assets/audio/foley_b/pendant_impact.ogg"), -16., 1.21, 7.)


func _begin_litia() -> void:
	if not _stage(S.LITIA) or not GameState.day2_ring_placed or _lit_busy or _locked:
		return
	_lit_busy = true
	_lock()
	await _consent()
	if not _stage(S.LITIA):
		_unlock()
		_lit_busy = false
		return
	await _say([
		["ГГ","Со святыми упокой, Христе, душу раба Твоего Самуила, идеже несть болезнь, ни печаль, ни воздыхание, но жизнь бесконечная."],
	])
	if not _stage(S.LITIA):
		_unlock()
		_lit_busy = false
		return
	_spatial(to_global(_site(36,.0)),preload("res://assets/audio/foley_b/branch_lift.ogg"),-15.,.79,42.)
	await _say([["ГГ","Вечная память рабу Божию Самуилу."]])
	if not _stage(S.LITIA):
		_lit_busy = false
		_unlock()
		return
	# The crown folds out of the treeline on the held breath after the last line.
	# Do not present a completed log as geometry popping into view.
	_tree.show()
	_tree.rotation_degrees.z = -31.
	var fall:=create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	fall.tween_property(_tree,"rotation_degrees:z",-84.,.40)
	await fall.finished
	_spatial(to_global(_site(36,.0)),CRASH,-4.3,.84,55.)
	_set_tree(true)
	_cut_gust.restart()
	_cut_gust.emitting = true
	await get_tree().create_timer(.53,false).timeout
	await _say(["Ну и ветер… Такую ель завалил"])
	await _say(["Получилось… А ведь раньше я никогда не был батюшкой."])
	if _stage(S.LITIA):
		GameState.set_day2_stage(S.SEARCH)
	_lit_busy = false
	_unlock()


func _consent() -> void:
	_player.set_scripted_pause_allowed(false)
	var panel := PanelContainer.new()
	panel.add_to_group(&"local_escape_overlay")
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_horror_ui.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.offset_left = -260.
	panel.offset_right = 260.
	panel.offset_top = -93.
	panel.offset_bottom = 93.
	var pad := MarginContainer.new()
	for edge in ["left","right","top","bottom"]:
		pad.add_theme_constant_override("margin_" + edge,20)
	panel.add_child(pad)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation",13)
	pad.add_child(body)
	var title := Label.new()
	title.text = "Реагировать на звуки из комнаты?"
	title.add_theme_font_size_override("font_size",24)
	body.add_child(title)
	var note := Label.new()
	note.text = "До конца этой сцены игра измеряет только громкость (система может запросить доступ к микрофону). Ничего не записывает и не отправляет. Громкие звуки делают ангелов шумнее. Можно отключить клавишей F8."
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size.x = 450
	body.add_child(note)
	var choices := HBoxContainer.new()
	body.add_child(choices)
	var no := Button.new()
	no.text = "Играть без микрофона"
	choices.add_child(no)
	var yes := Button.new()
	yes.text = "Включить на эту сцену"
	choices.add_child(yes)
	var result := [false,false]
	no.pressed.connect(func(): result[0] = true)
	yes.pressed.connect(func(): result[0] = true; result[1] = true)
	var previous_mouse := Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	no.grab_focus()
	while not result[0] and _stage(S.LITIA) and is_instance_valid(panel):
		await get_tree().process_frame
		if Input.is_action_just_pressed("ui_cancel"):
			break
	Input.mouse_mode = previous_mouse
	if is_instance_valid(panel):
		panel.queue_free()
	_player.set_scripted_pause_allowed(true)
	_mic.consent = result[1] and _stage(S.LITIA)
	if _mic.consent:
		_mic.begin()


func _build_fallen_tree() -> void:
	var frost := preload("res://assets/materials/grounds/yard_wood.tres")
	_tree = Node3D.new()
	_tree.name = "Ёлка из сна поперёк ворот"
	_tree.position = _site(36) + Vector3(-2.6, .50, -.34)
	add_child(_tree)
	_tree.rotation_degrees = Vector3(6.,12.,-84.)
	var spruce := SPRUCE.instantiate() as Node3D
	spruce.scale = Vector3(1.04,.9,1.04)
	_tree.add_child(spruce)
	var trunk := CylinderMesh.new()
	trunk.height = 6.85
	trunk.top_radius = .11
	trunk.bottom_radius = .33
	trunk.radial_segments = 9
	_put_mesh(_tree,trunk,Vector3.UP*3.4,frost)
	var cut := CylinderMesh.new()
	cut.top_radius = .282
	cut.bottom_radius = .278
	cut.height = .036
	cut.radial_segments = 14
	var endgrain := StandardMaterial3D.new()
	endgrain.albedo_color = Color("998069")
	endgrain.roughness = .93
	_put_mesh(_tree,cut,Vector3.UP*-.023,endgrain)
	_entry = StaticBody3D.new()
	_entry.name = "Завал главного входа"
	_entry.position = _site(36)
	add_child(_entry)
	_attach_box(_entry,Vector3(2.85,2.57,1.12),Vector3(0,1.26,-.055))
	_cut_gust = CPUParticles3D.new()
	_cut_gust.name = "Снег после удара"
	_cut_gust.one_shot = true
	_cut_gust.emitting = false
	_cut_gust.explosiveness = .85
	_cut_gust.amount = 65
	_cut_gust.lifetime = .9
	_cut_gust.direction = Vector3.UP
	_cut_gust.spread = 74.
	_cut_gust.initial_velocity_min = 1.
	_cut_gust.initial_velocity_max = 3.9
	_cut_gust.gravity = Vector3(1.8,-5.,-.3)
	_cut_gust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_cut_gust.emission_box_extents = Vector3(2.2,.12,.32)
	var dust := SphereMesh.new()
	dust.radius = .027
	dust.height = .033
	dust.radial_segments = 5
	dust.rings = 2
	_cut_gust.mesh = dust
	_cut_gust.position = _entry.position+Vector3.UP*.45
	add_child(_cut_gust)


func _set_tree(enabled: bool) -> void:
	if is_instance_valid(_tree):
		_tree.visible = enabled
		_entry.set_deferred("collision_layer",1 if enabled else 0)


func _build_shadows() -> void:
	var ink := StandardMaterial3D.new()
	ink.albedo_color = Color(.016,.018,.026,.50)
	ink.vertex_color_use_as_albedo = true
	ink.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ink.cull_mode = BaseMaterial3D.CULL_DISABLED
	# A short feather opens at the far end of the cast, rather than a hard
	# decal cutout. One little real votive nearby motivates light on the snow.
	var shape:=PackedVector2Array([Vector2(0,-.07),Vector2(-.25,.48),Vector2(-1.5,.87),Vector2(-1.23,1.56),Vector2(-.55,1.3),Vector2(-.24,1.74),Vector2(-.20,2.30),Vector2(.20,2.30),Vector2(.24,1.74),Vector2(.55,1.3),Vector2(1.23,1.56),Vector2(1.5,.87),Vector2(.25,.48)])
	var outer:=PackedVector2Array()
	for pt in shape: outer.append(Vector2(pt.x*1.105,(pt.y-.66)*1.10+.66))
	var surface:=SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in Geometry2D.triangulate_polygon(shape):
		surface.set_color(Color.WHITE)
		surface.add_vertex(Vector3(shape[i].x,.022,-shape[i].y))
	for i in shape.size():
		var j:=(i+1)%shape.size()
		for corner in [ [shape[i],1.], [outer[i],0.], [outer[j],0.], [shape[i],1.], [outer[j],0.], [shape[j],1.] ]:
			var v:Vector2=corner[0]
			surface.set_color(Color(1,1,1,corner[1]))
			surface.add_vertex(Vector3(v.x,.022,-v.y))
	var paper:=surface.commit()
	for angel in cemetery._angels:
		var shade:=_put_mesh(angel,paper,Vector3.ZERO,ink)
		shade.name="Отдельная тень ангела"
		shade.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		shade.top_level=true
		shade.global_position=angel.global_position
		shade.global_rotation.y= -.72 if angel.global_position.x < cemetery.to_global(cemetery._point(49,0)).x else .72
		shade.hide()
		_shadow_places.append(shade)
	var votive:=OmniLight3D.new()
	votive.name="Свечи у первой каменной фигуры"
	add_child(votive)
	votive.global_position=cemetery.to_global(cemetery._point(37.,-2.56))+Vector3(.19,.32,.04)
	votive.light_color=Color("ffd29f");votive.light_energy=.48;votive.light_specular=.23
	votive.omni_range=4.2;votive.omni_attenuation=1.15
	votive.distance_fade_enabled=true;votive.distance_fade_begin=14.;votive.distance_fade_length=5.


func _spatial(at: Vector3, sample: AudioStream, volume: float, pitch := 1., distance := 21.) -> void:
	var voice := AudioStreamPlayer3D.new()
	voice.stream = sample
	voice.volume_db = volume
	voice.pitch_scale = pitch
	voice.unit_size = 5.7 if distance < 30. else 15.
	voice.max_distance = distance
	_actor_root.add_child(voice)
	voice.global_position = at
	voice.finished.connect(voice.queue_free,CONNECT_ONE_SHOT)
	voice.play()


func _physics_process(delta: float) -> void:
	if not _active() or not _built or not is_instance_valid(_get_player()) or _recovering or _locked:
		return
	var camera := get_viewport().get_camera_3d()
	if not is_instance_valid(camera) or camera.get_parent() != _player or not _player.can_move:
		return
	var local: Vector3 = cemetery.to_local(_player.global_position)
	var d: float = float(cemetery.GATE) - 30. - local.z
	var x: float = local.x - float(cemetery._point(d).x)
	var gap_data: Dictionary = cemetery.day2_breach_info()
	_air.drive(_player,d,GameState.day2_stage,delta,cemetery.to_global(gap_data.outside))
	if GameState.day2_stage in [S.YARD_SAFE,S.LATCHED,S.COMPLETE] and _evening._watcher_site < 0 and GameState.day2_bath < GameState.Day2Bath.ANSWERED: _evening.ensure_watchers()
	if _stage(S.ESCAPED) or _stage(S.CHASE):
		# A real crossing of the churchyard plane wins a same-frame capture.
		var at := _player.global_position
		if _stage(S.CHASE) and _last_world.is_finite() and _last_world.z <= -30. and at.z > -30. and absf(at.x+14.) < 1.36:
			GameState.set_day2_stage(S.YARD_SAFE)
			_gate_target.set_deferred("collision_layer",2)
			return
		_last_world = at
	match GameState.day2_stage:
		S.PILGRIMAGE:
			if d >= SILHOUETTE_STATION - 4.5 and absf(x) < 2.4:
				_spirit_on_tree(camera)
		S.SEARCH:
			_search_by_statues(camera,delta,d,x,gap_data)
		S.ESCAPED, S.CHASE:
			_walk_forest(camera,delta)
		S.COMPLETE:
			for projection in _shadow_places:
				projection.hide()


func _search_by_statues(camera: Camera3D, delta: float, d: float, x: float, desc: Dictionary) -> void:
	var signed_x := x*float(desc.side)
	if absf(d-float(desc.station)) < 1.02 and signed_x >16.15 and signed_x <18.: _inside_breach = true
	elif absf(d-float(desc.station)) >1.39 or signed_x <15.8: _inside_breach = false
	if _inside_breach and absf(d-float(desc.station)) <1.09 and signed_x >18.30:
		GameState.set_day2_stage(S.ESCAPED)
		_track_origin = _player.global_position
		_trail.append(_track_origin)
		return
	if d > 36.5 and d < 48.4 and absf(x)<4.3 and not _search_warned:
		var gate := to_global(_site(36.0))+Vector3.UP*.8
		if camera.is_position_in_frustum(gate):
			_search_warned = true
			_notice_blockade()
			return
	if _spoken_scare:_shadow_elapsed+=delta
	_poll += delta
	if _poll < .14:
		return
	_poll = 0.
	var eye := camera.global_position
	var planes := camera.get_frustum()
	for i in cemetery._angels.size():
		var angel: Node3D = cemetery._angels[i]
		var shadow := _shadow_places[i]
		var offset := eye - angel.global_position
		var dist := Vector2(offset.x,offset.z).length()
		if dist < 15.:
			shadow.show()
			var cast_tip:=shadow.to_global(Vector3(.08,.03,-1.62))
			var sees_shadow:=camera.is_position_in_frustum(cast_tip) and _line_clear(eye,cast_tip+Vector3.UP*.11)
			var sees_statue:=dist < 11.5 and camera.is_position_in_frustum(angel.global_position+Vector3.UP*1.4) and _line_clear(eye,angel.global_position+Vector3.UP*1.4)
			if not _spoken_scare and (sees_shadow or sees_statue):
				# Do not rotate the mesh in this beat. Let the player actually see
				# the penumbra move first; the recognisable stone remains still.
				_spoken_scare=true
				_shadow_elapsed=0.
				var angle:=angle_difference(shadow.rotation.y,atan2(-offset.x,-offset.z))
				if absf(angle)<.46:angle=.46 if angle>=0. else -.46
				_shadow_beat=shadow.create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
				_shadow_beat.tween_property(shadow,"rotation:y",shadow.rotation.y+clampf(angle,-.91,.91),.57)
				_shadow_beat.parallel().tween_callback(_evening._mark.bind("тень_до_поворота")).set_delay(.34)
				_spatial(angel.global_position,STONE_STEP,-15.,.75)
				_player.show_temp_hint("Что это было? Не могло же мне показаться…",4.5)
			if not angel.hidden_from(planes,angel.global_position):angel.seen=true
			if _spoken_scare and _shadow_elapsed>.78:
				angel.watch(planes,eye)
				if not _noticed_face and angel.pose != 0 and camera.is_position_in_frustum(angel.global_position+Vector3.UP*1.7) and _line_clear(eye,angel.global_position+Vector3.UP*2.5):
					_noticed_face = true
					_player.show_temp_hint("Что за чертовщина тут творится? Где этот чёртов выход?!",5.2)
		else:
			shadow.hide()


func _walk_forest(camera: Camera3D, delta: float) -> void:
	var now := _player.global_position
	if _trail.is_empty():
		_trail.append(now)
	var trail_step := now.distance_to(_trail.back())
	if trail_step >= .46:
		_walked += trail_step
		_trail.append(now)
		if _trail.size() > 350:
			_trail.pop_front()
			for actor in _angels:
				actor.route_index = maxi(0,int(actor.route_index) - 1)
	if _stage(S.ESCAPED):
		if not _scare_shown and not _behind_sound and _walked >= REVEAL_WALK and now.distance_to(_track_origin)>3.6:
			var facing := -camera.global_transform.basis.z
			facing.y = 0.
			var reveal_spot := now+facing.normalized()*2.6
			reveal_spot.y = _ground_height(reveal_spot,now.y)
			if camera.is_position_in_frustum(reveal_spot+Vector3.UP*1.0) and _line_clear(camera.global_position,reveal_spot+Vector3.UP) and _line_clear(now+Vector3.UP*.62,reveal_spot+Vector3.UP*.62):
				_scare_shown = true
				_flash(reveal_spot)
		# The corridor triggers pursuit from actual footsteps. The forward flash
		# is optional staging: looking away must not skip the pursuit.
		if not _behind_sound and _walked > REVEAL_WALK + 4.5 and _trail.size() > 8:
			_behind_sound = true
			_reveal_point = _trail[maxi(0,_trail.size()-9)]
			_spatial(_reveal_point,STONE_STEP,-7.8,.79)
		if _behind_sound:
			_fallback_wait += delta
			if not _second_step and _fallback_wait > 1.8:
				_second_step = true
				_spatial(_reveal_point,STONE_STEP,-16.,.72)
		if _behind_sound and camera.is_position_in_frustum(_reveal_point+Vector3.UP) and _line_clear(camera.global_position,_reveal_point+Vector3.UP):
			_spawn_pursuers(camera,true)
		elif _behind_sound and (now.distance_to(_reveal_point) > 12. or _fallback_wait > 4.8):
			# A player who refuses to turn can still run; the statues are first
			# shown on their first look, and now have room to follow without spawning on them.
			_spawn_pursuers(camera,false)
		return
	if not _stage(S.CHASE):
		return
	_chase_age += delta
	_beat -= delta
	if _beat <= 0.:
		var danger := clampf(1.-_nearest_distance()/9.,0.,1.)
		Cues.play(_actor_root, HEART,lerpf(-20.5,-13.5,danger),lerpf(1.04,1.17,danger))
		Cues.play(_actor_root, BREATH,lerpf(-29.,-21.,danger),1.03)
		_beat = lerpf(3.0,2.05,danger)
	_angel_sound -= delta
	var heard := false
	var loud: float = _mic.level
	for actor in _angels:
		var node: Node3D = actor.node
		var at := node.global_position
		var gap_squared := Vector2(at.x - now.x, at.z - now.z).length_squared()
		# Current visibility is invariant across these two decisions in this
		# physics tick; the proposed destination still gets its own test.
		var watched := _can_see(camera, at)
		if gap_squared < 1.03 * 1.03 and _chase_age > 2.3 and not watched and _line_clear(now + Vector3.UP * .74, at + Vector3.UP * .74):
			_caught()
			return
		if watched:
			if not actor.seen:
				actor.seen = true
				if not _spawned:
					_spawned = true
					Cues.scare(_actor_root,.89)
					_player.show_temp_hint("Они идут за мной. Стоит отвернуться…",3.7)
			continue
		var next := _next_pursuit_step(actor,delta)
		if next != node.global_position and not _can_see(camera,next):
			var wanted := next - node.global_position
			node.global_position = next
			if wanted.length_squared() > .00001:
				# Updated only when both current and destination volumes are unseen.
				node.rotation.y = atan2(wanted.x,wanted.z)
			heard = true
			if _angel_sound <= 0.:
				_spatial(node.global_position,STONE_STEP,lerpf(-22.,-8.8,loud),lerpf(.83,1.22,loud),18.)
				_angel_sound = lerpf(_sound_rng.randf_range(1.9,3.4),.59,loud)
	if not heard:
		_angel_sound = maxf(_angel_sound,-.04)


func _spawn_pursuers(camera: Camera3D, seen: bool) -> void:
	if _angels.size() > 0 or _trail.size()<5:
		return
	_spawned = seen
	var index := 0
	for i in _trail.size():
		if _trail[i].distance_to(_reveal_point) < .50:
			index = i
			break
	var side := (_trail[mini(index+3,_trail.size()-1)] - _reveal_point).cross(Vector3.UP).normalized()
	if side.is_zero_approx():
		side = camera.global_transform.basis.x.normalized()
	for i in [-1,0,1]:
		var lag := [4,0,8][i+1] as int
		var marker := maxi(0,index-lag)
		var mid: Vector3 = _trail[marker]
		var origin := mid+side*.64*float(i)
		if not _line_clear(mid+Vector3.UP*.89,origin+Vector3.UP*.89): origin = mid
		origin.y = _ground_height(origin,_reveal_point.y)
		var node := _pursuer(origin,.53 if i else .63)
		var face: Vector3 = _player.global_position-origin
		node.rotation.y = atan2(face.x,face.z)
		_angels.append({"node":node,"route_index":marker,"advance":1.88 if i==0 else 1.67 + .04*float(i),"seen":seen,"flank":float(i)})
	GameState.set_day2_stage(S.CHASE)
	if seen:
		Cues.scare(_actor_root,.89)
		_player.show_temp_hint("Они стоят прямо за мной. Надо выбраться из леса!",3.8)


func _pursuer(at: Vector3, model_scale: float) -> Node3D:
	var node := Node3D.new()
	node.name = "Идущий ангел"
	_actor_root.add_child(node,true)
	node.global_position = at
	var record: Array = cemetery._model(cemetery.ANGEL)
	var model := MeshInstance3D.new()
	model.mesh = record[0]
	model.transform = Transform3D(Basis(Vector3.UP,-PI*.5).scaled(Vector3.ONE*model_scale),Vector3.DOWN*1.19)*record[1]
	model.set_instance_shader_parameter("pose",1.)
	node.add_child(model)
	return node


func _can_see(camera: Camera3D, base: Vector3) -> bool:
	var eye := camera.global_position
	# Keep the exact sample order and silhouette edge tests. Avoid creating a
	# new array of five vectors for every current/proposed actor position.
	if _visible_sample(camera, eye, base + Vector3.UP * .35) \
			or _visible_sample(camera, eye, base + Vector3.UP * 1.10) \
			or _visible_sample(camera, eye, base + Vector3.UP * 2.04):
		return true
	var side := camera.global_transform.basis.x * .74
	var chest := base + Vector3.UP * 1.55
	return _visible_sample(camera, eye, chest - side) or _visible_sample(camera, eye, chest + side)


func _visible_sample(camera: Camera3D, eye: Vector3, target: Vector3) -> bool:
	return camera.is_position_in_frustum(target) and _line_clear(eye, target)


func _cast_story_ray(from: Vector3, to: Vector3) -> Dictionary:
	var owner_rid := _player.get_rid()
	if _ray_owner != owner_rid:
		_ray_owner = owner_rid
		_story_ray.exclude = [owner_rid]
		_story_ray.collision_mask = 1
	_story_ray.from = from
	_story_ray.to = to
	return get_world_3d().direct_space_state.intersect_ray(_story_ray)


func _line_clear(from: Vector3, to: Vector3) -> bool:
	return _cast_story_ray(from, to).is_empty()


func _ground_height(position_world: Vector3, fallback: float) -> float:
	var ground := _cast_story_ray(position_world + Vector3.UP * 1.05, position_world + Vector3.DOWN * 1.2)
	return ground.position.y if not ground.is_empty() and ground.normal.y > .54 else fallback

func _next_pursuit_step(actor: Dictionary, delta: float) -> Vector3:
	var node: Node3D = actor.node
	var begin := node.global_position
	var index: int = int(actor.route_index)
	if index >= _trail.size():
		return begin
	var target := _trail[index]
	var normal := (_trail[mini(index+2,_trail.size()-1)]-target).cross(Vector3.UP).normalized()
	var lateral := normal * float(actor.flank) * .52
	if lateral.length_squared()>.01 and _line_clear(target+Vector3.UP*.58,target+lateral+Vector3.UP*.58):
		target += lateral
	if begin.distance_to(target)<.27:
		actor.route_index = mini(index+1,_trail.size()-1)
	var change := begin.move_toward(target,float(actor.advance)*delta)
	# Every sample was traversed by the player. A near-side formation member
	# blends back to that trail, but never crosses a trunk/fence to do so.
	if not _line_clear(begin+Vector3.UP*.58,change+Vector3.UP*.58):
		return begin
	return change


func _nearest_distance() -> float:
	var distance := 50.
	for actor in _angels:
		var node: Node3D = actor.node
		distance = minf(distance,node.global_position.distance_to(_player.global_position))
	return distance


func _flash(at: Vector3) -> void:
	var flash := _pursuer(at,.66)
	var face: Vector3 = _player.global_position-at
	flash.rotation.y = atan2(face.x,face.z)
	Cues.scare(_actor_root,1.04)
	get_tree().create_timer(.31,false).timeout.connect(func():
		if is_instance_valid(flash):
			flash.queue_free(),CONNECT_ONE_SHOT)


func _caught() -> void:
	if _recovering or not _stage(S.CHASE):
		return
	_recovering = true
	_lock()
	_mic.set_muted(true)
	var ear := _player.get_node("Head") as Node3D
	_spatial(ear.global_position+ear.global_basis.x*.25,STONE_STEP,-5.5,.61,4.)
	await _fade(1.,.21)
	if _stage(S.CHASE):
		GameState.day2_retry += 1
		GameState.set_day2_stage(S.SEARCH)
		_player.velocity = Vector3.ZERO
		_player.global_position = to_global(_site(49.,-1.04))+Vector3.UP*.08
		_player.rotation.y = PI
		_player.reset_physics_interpolation()
		var head := _player.get_node_or_null("Head") as Node3D
		if head:
			head.rotation.x = 0.
		await get_tree().physics_frame
	await _fade(0.,.46)
	_recovering = false
	_unlock()
	if _stage(S.SEARCH):
		_mic.set_muted(false)
		_play_return_thoughts()


func _play_return_thoughts() -> void:
	var thoughts := [
		"Почему я снова тут?",
		"Господи, знал бы — взял бы крест у алтаря.",
		"Да когда этот кошмар закончится?",
	]
	var retry := GameState.day2_retry
	for i in thoughts.size():
		if not _stage(S.SEARCH) or _locked or GameState.day2_retry != retry:
			return
		_player.show_temp_hint(thoughts[i], 3.2)
		if i < thoughts.size() - 1:
			await get_tree().create_timer(3.4, false).timeout


func _fade(alpha: float, time: float) -> void:
	_cover.show()
	var tween := create_tween().set_trans(Tween.TRANS_SINE)
	tween.tween_property(_cover,"color:a",alpha,time)
	await tween.finished
	if alpha <= 0.:
		_cover.hide()


func _clear_angels() -> void:
	if is_instance_valid(_actor_root):
		for child in _actor_root.get_children():
			if child is AudioStreamPlayer or child is AudioStreamPlayer3D:
				child.stop()
			child.queue_free()
	_angels.clear()
	_trail.clear()
	for projection in _shadow_places:
		projection.hide()


func _notice_blockade() -> void:
	_lock()
	await _say(["Здесь не пройти. Придётся искать другой выход"])
	_unlock()


func _close_yard_gate() -> void:
	if not _stage(S.YARD_SAFE) or _gate_moving or _player.global_position.z < -30.05: return
	_gate_moving = true
	var rail := get_tree().get_first_node_in_group("church_railings")
	if not is_instance_valid(rail):
		_gate_moving = false
		return
	GameState.set_churchyard_latched(true)
	while is_instance_valid(rail) and _stage(S.YARD_SAFE) and not rail.is_gate_settled(&"Churchyard",true):
		await get_tree().process_frame
	_gate_moving = false
	if _stage(S.YARD_SAFE):
		GameState.set_day2_stage(S.LATCHED)
		_gate_target.set_deferred("collision_layer",0)
		_player.lock_interact_until_released()


func arrived_at_church(body: Node3D) -> void:
	if body != _player: return
	if _stage(S.YARD_SAFE):
		_player.show_temp_hint("Калитка осталась открытой. Надо вернуться к засову.",3.5)
	elif _stage(S.LATCHED) or (_stage(S.COMPLETE) and GameState.day2_bath==GameState.Day2Bath.NONE):
		GameState.set_day2_stage(S.COMPLETE)
		_evening.inspect_hands()
