extends CanvasLayer
## A room, not a campaign scene. The original sofa, television, family markers,
## light and entrance path are staged again in an independently owned world.
signal son_presents_gift

const ROOM := preload("res://scenes/dreams/dream_1/apartment.tscn")
const TREE := preload("res://scenes/events/day_03/day3_tree.gd")
const TV := preload("res://assets/audio/story_a/old_tv.wav")
var room: Node3D
var view: SubViewport
var eye: Camera3D
var screen: SubViewportContainer
var tv: AudioStreamPlayer
var child: Node3D
var son:Node3D
var eye_home := Transform3D.IDENTITY
var ready_frame := false

func _ready() -> void:
	layer = 0
	screen = SubViewportContainer.new()
	screen.stretch = true
	screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(screen)
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	view = SubViewport.new()
	view.own_world_3d = true
	view.audio_listener_enable_3d=true
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	screen.add_child(view)
	room = ROOM.instantiate()
	view.add_child(room)
	var env := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("332a24")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("ffe2bd")
	environment.ambient_light_energy = .35
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = environment
	view.add_child(env)
	eye = Camera3D.new()
	eye.fov = 67.
	eye.near = .03
	room.add_child(eye)
	eye.transform = room.get_node("SofaView").transform
	eye_home = eye.transform
	eye.make_current()
	child = room.get_node("Family/Child")
	var old:=child.get_node("Actor") as Node3D
	old.hide();old.set_process(false)
	son=preload("res://scenes/events/day_02/day2_son_gift.gd").new()
	son.name="Сын с подарком";child.add_child(son)
	room._child_cutout=son.get_node("Silhouette")
	var toy := TREE.ornament(0)
	toy.name = "Подарок сына"
	child.add_child(toy)
	son.eye=eye;son.gift=toy
	toy.scale=Vector3.ONE*.87
	child.position = Vector3(1.73,.016,-1.26)
	var wife:Node3D = room.get_node("Family/Wife")
	wife.hide()
	tv = AudioStreamPlayer.new()
	var home_tv:=TV.duplicate() as AudioStreamWAV
	home_tv.loop_mode=AudioStreamWAV.LOOP_FORWARD
	home_tv.loop_end=roundi(home_tv.get_length()*home_tv.mix_rate)
	tv.stream = home_tv
	tv.volume_db = -18.5
	add_child(tv)
	hide()

func show_room() -> void:
	# Start CRT audio under closed eyes, not at the visual cut.
	tv.play(.47)
	show()
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	if DisplayServer.get_name() != "headless": await RenderingServer.frame_post_draw
	else: await get_tree().process_frame
	ready_frame = true

func _presence(at:Node3D,sample:AudioStream,db:float,pitch:float)->void:
	var sound:=AudioStreamPlayer3D.new()
	sound.stream=sample;sound.volume_db=db;sound.pitch_scale=pitch
	sound.unit_size=1.4;sound.max_distance=7.
	at.add_child(sound);sound.finished.connect(sound.queue_free);sound.play()

func home(player:Node) -> void:
	await get_tree().create_timer(.64,false).timeout
	var actor:=son
	actor.set_walking(true)
	var run := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	run.tween_property(child,"position",Vector3(.33,.016,-.27),1.08)
	var feet:=create_tween()
	feet.tween_interval(.20)
	feet.tween_callback(_presence.bind(child,preload("res://assets/audio/foley_b/step_wood_02.ogg"),-29.5,1.16))
	feet.tween_interval(.37)
	feet.tween_callback(_presence.bind(child,preload("res://assets/audio/foley_b/step_wood_03.ogg"),-29.8,1.13))
	var aim := create_tween().set_trans(Tween.TRANS_SINE)
	var looking := eye.transform.looking_at(Vector3(.42,.71,-.36),Vector3.UP)
	aim.tween_property(eye,"transform",looking,.88)
	await run.finished
	actor.set_walking(false)
	actor.gesture()
	await get_tree().create_timer(.36,false).timeout
	son_presents_gift.emit()
	await player.say_manual_line("Папа! Ты наконец-то вернулся! Смотри, какую игрушку мне подарил Дед Мороз!","Сын")
	room.play_wife_entrance()
	await get_tree().create_timer(.86,false).timeout
	room.wife_gesture()
	_presence(room.get_node("Family/Wife"),preload("res://assets/audio/foley_b/cloth_layers.ogg"),-28.,1.06)
	await player.say_manual_line("Дорогой, пойдём за стол. Мы тебя заждались.","Жена")
	await get_tree().create_timer(.66,false).timeout
	var rising := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	rising.tween_property(eye,"position",eye.position+Vector3(.06,.16,-.24),.39)
	await rising.finished
	tv.stop()
