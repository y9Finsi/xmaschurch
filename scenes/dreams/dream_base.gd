extends Node3D

## Базовый скрипт для всех снов: управление Ангелом/Демоницей, мыслями и возвратом в храм.

const CHURCH_SCENE := "res://main.tscn"

@export var angel_sprite: Node3D
@export var demon_sprite: Sprite3D
@export var player_path: NodePath = NodePath("Player")

var _player: Node = null
var _finishing: bool = false


func _ready() -> void:
	_player = get_node_or_null(player_path)
	if angel_sprite:
		angel_sprite.visible = false
		if angel_sprite is Sprite3D:
			preload("res://addons/sprite_rig/live/cutout.gd").attach(angel_sprite, 1.0, preload("res://scenes/characters/profiles/winter.tres"))
	if demon_sprite:
		demon_sprite.visible = false
		preload("res://addons/sprite_rig/live/cutout.gd").attach(demon_sprite, 1.0, preload("res://scenes/characters/profiles/winter.tres"))


func show_entity(who: String, alpha: float = 0.92, duration: float = 0.55) -> void:
	var target: Node3D = null
	if who == "angel":
		target = angel_sprite
	elif who == "demon":
		target = demon_sprite
	if not target:
		return
	target.visible = true
	if target is Sprite3D:
		target.modulate.a = 0.0
		var tw := create_tween()
		tw.tween_property(target, "modulate:a", alpha, duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		await tw.finished
	elif target.has_method("set_glow_strength"):
		target.call("set_glow_strength", 0.0)
		var tw := create_tween()
		tw.tween_method(func(v: float): target.call("set_glow_strength", v), 0.0, 1.25 * alpha, duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		await tw.finished
	else:
		await get_tree().create_timer(duration, false).timeout


func hide_entity(who: String, duration: float = 0.35) -> void:
	var target: Node3D = angel_sprite if who == "angel" else demon_sprite
	if not target or not target.visible:
		return
	if target is Sprite3D:
		var tw := create_tween()
		tw.tween_property(target, "modulate:a", 0.0, duration)
		await tw.finished
	elif target.has_method("set_glow_strength"):
		var tw := create_tween()
		tw.tween_method(func(v: float): target.call("set_glow_strength", v), 1.0, 0.0, duration)
		await tw.finished
	target.visible = false


func say(text: String, duration: float = 3.2, spoken := false, speaker := "ГГ · мысль") -> void:
	if _player and _player.has_method("show_temp_hint"):
		_player.show_temp_hint(text, duration, spoken, speaker)


func say_manual(text: String, speaker := "ГГ · мысль") -> void:
	if is_instance_valid(_player) and _player.has_method("say_manual_line"):
		await _player.say_manual_line(text, speaker)


func set_player_locked(locked: bool) -> void:
	if _player and "can_move" in _player:
		_player.can_move = not locked
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if locked else Input.MOUSE_MODE_CAPTURED


func finish_dream() -> void:
	await _return_to_church(SceneHandoff.MORNING)


func _return_to_church(style: StringName, already_black := false, cached: PackedScene = null) -> void:
	if _finishing:
		return
	_finishing = true
	var advance := func(): GameState.advance_phase()
	var result := await SceneHandoff.go(CHURCH_SCENE, style, advance, already_black, cached)
	if result != OK and is_inside_tree():
		_finishing = false
		set_player_locked(false)
