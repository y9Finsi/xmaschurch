class_name BlessPromptUI
extends CanvasLayer

const UI := preload("res://scenes/ui/tape_ui.gd")

## Одна строка для текущей просьбы или жеста. Без шкалы прогресса.
var _label: Label
var _requested := ""


func _ready() -> void:
	layer = 90
	_label = Label.new()
	_label.name = "Prompt"
	add_child(_label)
	# Long-running objective uses a separate lane from the action at the reticle.
	UI.prompt(_label, .16)
	hide_all()


func show_prompt(text: String) -> void:
	_label.text = text
	_requested = text
	set_process(not text.is_empty())
	_process(0.0)


func hide_all() -> void:
	show_prompt("")


func _process(_delta: float) -> void:
	var player := get_tree().get_first_node_in_group("player")
	_label.visible = not _requested.is_empty() and (not player or not player.has_method("is_world_hud_masked") or not player.is_world_hud_masked())
