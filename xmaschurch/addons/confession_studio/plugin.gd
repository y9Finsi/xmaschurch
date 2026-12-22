@tool
extends EditorPlugin

## Confession Studio — док-редактор карточек прихожан (data/confessions/*.tres).

const PanelScript := preload("res://addons/confession_studio/confession_studio_panel.gd")

var _panel: Control


func _enter_tree() -> void:
	_panel = PanelScript.new()
	_panel.name = "Confession Studio"
	add_control_to_dock(DOCK_SLOT_RIGHT_UL, _panel)


func _exit_tree() -> void:
	if _panel:
		remove_control_from_docks(_panel)
		_panel.queue_free()
		_panel = null
