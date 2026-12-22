extends StaticBody3D

## Задачу закрывает еда, а не открытие банки.

var is_opened: bool = false


func _ready() -> void:
	GameState.state_changed.connect(_on_state_changed)


func _on_state_changed() -> void:
	if GameState.phase == GameState.Phase.DAY and not GameState.current_tasks.get("cook", false):
		is_opened = false


func get_prompt() -> String:
	if GameState.day == 1 or (GameState.day2_cemetery_pending() and GameState.day2_stage < GameState.Day2Stage.BREAKFAST):
		return ""
	if is_opened:
		return "[E] Съесть готовый тост с напитком"
	return "[E] Открыть банку и съесть готовый тост"


func interact(player: Node = null) -> void:
	if GameState.day == 1 or (GameState.day2_cemetery_pending() and GameState.day2_stage < GameState.Day2Stage.BREAKFAST):
		return
	if is_opened:
		if player and player.has_method("consume_held_item"):
			var held_open: Node = player.get("held_item")
			if held_open and held_open.get("item_id") == "toasted_toast":
				player.consume_held_item()
				GameState.complete_task("cook")
				if player.has_method("show_temp_hint"):
					player.show_temp_hint(_after_meal())
		return
	is_opened = true
	var tween := create_tween()
	tween.tween_property(self, "position:y", position.y + 0.06, 0.12)
	tween.tween_property(self, "position:y", position.y, 0.12)

	var p := AudioStreamPlayer.new()
	p.stream = load("res://assets/audio/foley_b/can_open.ogg")
	p.pitch_scale = 2.2
	p.volume_db = -12.0
	get_tree().current_scene.add_child(p)
	p.play()
	p.finished.connect(p.queue_free)

	if player and player.has_method("consume_held_item"):
		var held: Node = player.get("held_item")
		if held and held.get("item_id") == "toasted_toast":
			player.consume_held_item()
			GameState.complete_task("cook")
			if player.has_method("show_temp_hint"):
				player.show_temp_hint(_after_meal())
			return

	if player and player.has_method("show_temp_hint"):
		player.show_temp_hint("Банка открыта. К ней бы горячий тост")


func _after_meal() -> String:
	if GameState.day == 3:
		return "К лестнице за храмом." if GameState.roof_work_open() else "Расчищу проход к храму. Потом крест."
	return "Поел. Пора дальше по делам."
