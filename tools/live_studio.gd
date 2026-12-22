extends Node3D

const SNOW_CAST:=preload("res://scenes/dreams/snow_road/tableau_actor.gd")
const SNOW_FINISH:=preload("res://scenes/dreams/snow_road/cast_finish.gd")
var snow_lighting:OptionButton
var snow_showing:=false
@export var actors: Array[PackedScene]
@export var cards: Array[CharacterDef]
@onready var panel := $UI/Panel
var actor: Node3D
var yaw := 0.0
var elevation := .12
var radius := 2.45
var crouch := false
var drop := 0.0
var orbit := false
var phase := 0.0
var focus := .9
var expression := 0

func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var labels := {"demon_girl_3d":"Дьяволица", "cook_3d":"Повар", "angelessa_3d":"Ангелесса",
		"watchman":"Сторож", "bedroom_demoness":"В окне"}
	for scene in actors:
		var key := scene.resource_path.get_file().get_basename()
		panel.get_node("Choose").add_item(labels.get(key,key))
	for id in ["angel","demon"]:
		cards.append(load("res://assets/characters/%s/%s.character.tres" % [id,id]))
	for dir in DirAccess.get_directories_at("res://assets/characters/parishioners"):
		var path := "res://assets/characters/parishioners/%s/%s.character.tres" % [dir,dir]
		if ResourceLoader.exists(path):
			cards.append(load(path))
	for card in cards:
		panel.get_node("Choose").add_item(card.display_name)
	for key in SNOW_FINISH.STUDIO_POSES:
		panel.get_node("Choose").add_item("Сон 3 · "+str(key))
	snow_lighting=OptionButton.new()
	snow_lighting.name="SnowRoadLight"
	for text in ["Свет · движущийся","Свет · спереди","Свет · сбоку","Свет · сзади","Свет · темнота"]:snow_lighting.add_item(text)
	panel.add_child(snow_lighting)
	snow_lighting.hide()
	panel.get_node("Choose").item_selected.connect(select)
	panel.get_node("Action").pressed.connect(act)
	panel.get_node("Gain").value_changed.connect(set_inertia)
	select(0)

func select(index: int) -> void:
	if actor:
		remove_child(actor)
		actor.queue_free()
	var snow_index:=index-actors.size()-cards.size()
	snow_showing=snow_index>=0
	if snow_showing:
		var sheet:=SNOW_CAST.new()
		sheet.studio_pose=SNOW_FINISH.STUDIO_POSES[snow_index]
		sheet.name="SnowRoad_"+sheet.studio_pose
		sheet.inspection_facing=false
		actor=sheet
	else:
		actor = actors[index].instantiate() if index < actors.size() else cards[index-actors.size()].create_sprite()
	snow_lighting.visible=snow_showing
	if not snow_showing:
		$Key.light_energy=4.2
		$Fill.light_energy=1.7
		$Camera.environment.ambient_light_energy=.56
	if actor is CharacterSprite:
		actor.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		if actor.base_texture == preload("res://assets/characters/angel/angel.png"):
			var halo := ShaderMaterial.new()
			halo.shader = preload("res://assets/characters/angel/effects/angel_glow.gdshader")
			halo.set_shader_parameter("sprite_tex",actor.base_texture)
			actor.material_override = halo
	if actor.has_method("relax_to_cheek"):
		actor.start_with_hands_on_lap = true
	var tunable := "motion_profile" in actor and actor.motion_profile != null
	if tunable:
		actor.motion_profile = actor.motion_profile.duplicate(false)
	add_child(actor)
	if snow_showing:
		tunable=actor.motion_profile!=null
		# Some actual game assets pivot on the hips or suspended swing plank.
		# Show the entire original silhouette above the studio floor.
		actor.position.y-=actor.paper_pin_world(Vector2(.50,.985)).y
	if actor.has_method("set_arrival"):
		actor.set_arrival(1.)
	if actor.has_node("OutsideActor"):
		actor.position.y = 1.
	focus = actor._height*.5 if snow_showing else (actor.world_height*.5 if actor is SpriteRig3D else .9)
	expression = 0
	reset_view()
	panel.get_node("Gain").visible = tunable
	panel.get_node("Inertia").visible = tunable
	if tunable:
		panel.get_node("Gain").set_value_no_signal(actor.motion_profile.inertia)
		set_inertia(actor.motion_profile.inertia)
	panel.get_node("Action").visible = tunable and (not actor is CharacterSprite or not actor.expressions.is_empty())
	panel.get_node("Action").text = "Жест  ·  Пробел" if actor.has_method("play_greeting") else "Сменить позу  ·  Пробел"

func set_inertia(v: float) -> void:
	actor.motion_profile.inertia = v
	panel.get_node("Inertia").text = "Инерция одежды     %.2f" % v
	if actor.has_method("motion_cue") and actor.has_method("play_greeting"):
		actor.motion_cue()

func act() -> void:
	if snow_showing:
		actor.inspection_pose=1 if actor.inspection_pose!=1 else 0
	elif actor.has_method("next_emotion"):
		actor.next_emotion()
	elif actor.has_method("play_greeting"):
		actor.play_greeting()
	elif actor.has_method("relax_to_cheek"):
		if actor.is_opening_pose:
			actor.relax_to_cheek()
		else:
			select(panel.get_node("Choose").selected)
	elif actor is CharacterSprite:
		var keys: Array = actor.get_emotion_keys()
		if keys.size():
			actor.set_emotion(keys[expression % keys.size()])
			expression += 1

func reset_view() -> void:
	yaw = 0.
	elevation = .12
	radius = 2.45
	crouch = false
	drop = 0.

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			orbit = event.pressed
		elif event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			radius = clampf(radius*(.91 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.1),.62,7.)
	if event is InputEventMouseMotion and orbit and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		yaw -= event.relative.x*.008
		elevation = clampf(elevation+event.relative.y*.005,-.73,.95)
	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_C: crouch = not crouch
			KEY_R: reset_view()
			KEY_SPACE: act()

func _process(dt: float) -> void:
	if panel.get_node("Lamp").button_pressed:
		phase += dt*.95
	$Key.position = Vector3(1.85*cos(phase),1.51+.68*sin(phase*.66),1.19+.53*sin(phase))
	if snow_showing:
		var mode:=snow_lighting.selected
		if mode==1:$Key.position=Vector3(.32,1.6,2.20)
		elif mode==2:$Key.position=Vector3(-2.05,1.38,.23)
		elif mode==3:$Key.position=Vector3(-.75,1.94,-1.40)
		$Key.light_energy=.0 if mode==4 else 4.2
		$Fill.light_energy=.0 if mode==4 else (.20 if mode in [2,3] else .93)
		$Camera.environment.ambient_light_energy=.035 if mode==4 else .38
	drop = lerpf(drop,.62 if crouch else 0.,1.-exp(-10.*dt))
	var point := Vector3(0,focus+.58*clampf(2.-radius,0.,1.),0.)
	$Camera.position = point+Vector3(sin(yaw)*radius,radius*tan(elevation)-drop,cos(yaw)*radius)
	$Camera.position.y = maxf(.12,$Camera.position.y)
	$Camera.look_at(point)
