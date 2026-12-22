extends StaticBody3D

## Сон 2 (Твин Пикс): подход к Ангелу №2 в Красной комнате -> сюрреалистичный монолог -> возврат в День 2.

@export var dream_root_path: NodePath = NodePath("..")
@export var strobe_light_path: NodePath

var _started: bool = false
var _strobe_t: float = 0.0


func _ready() -> void:
	# Родитель инициализирует игрока и скрывает спрайты после _ready детей.
	await get_parent().ready
	var dream := get_node_or_null(dream_root_path)
	if dream and dream.has_method("show_entity"):
		dream.show_entity("angel", 0.9, 2.65)
	if dream and dream.has_method("say"):
		dream.say("Опять эта красная комната... пол двигается?", 3.4)
	var amb := AudioStreamPlayer.new()
	amb.name = "RedRoomMemory"
	var loop_stream := preload("res://assets/audio/story_a/dream_2_red_room.ogg").duplicate() as AudioStreamOggVorbis
	loop_stream.loop = true
	amb.stream = loop_stream
	amb.volume_db = -48.0
	add_child(amb)
	amb.play()
	create_tween().tween_property(amb, "volume_db", -13.0, 1.05)


func _process(delta: float) -> void:
	# The pale wings throw a local pool only once the apparition is actually
	# visible. Do not duplicate the authored appear/fade clock.
	var alpha: float = $AngelSprite.modulate.a if $AngelSprite.visible else 0.0
	$WingBounce.visible = alpha > .003
	$WingBounce.light_energy = .78 * alpha
	_strobe_t += delta
	var light: OmniLight3D = get_node_or_null(strobe_light_path)
	if light:
		light.light_energy = 1.24 + sin(_strobe_t * 1.96) * 0.21 + sin(_strobe_t * 5.2) * 0.06


func get_prompt() -> String:
	return "" if _started else "[E] Поговорить с Ангелом"


func interact(_player: Node = null) -> void:
	if _started:
		return
	_started = true
	var dream := get_node_or_null(dream_root_path)
	if dream and dream.has_method("set_player_locked"):
		dream.set_player_locked(true)
		var actor := get_tree().get_first_node_in_group("player")
		if actor:
			actor.set_interaction_hidden(true)
			actor.crosshair.hide()
	if dream and dream.has_method("say_manual"):
		await get_tree().create_timer(.68,false).timeout
		await dream.say_manual("«Время здесь течёт наоборот. Семья всё ещё ждёт у стола.»", "Ангел")
		await get_tree().create_timer(.55,false).timeout
		await dream.say_manual("«Но завтра тьма выйдет из стен. Не слушай шёпот.»", "Ангел")
	if dream and dream.has_method("finish_dream"):
		dream.finish_dream()
