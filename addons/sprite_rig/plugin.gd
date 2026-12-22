@tool
extends EditorPlugin

## Плагин "Sprite Rig 2.5D".
## Вся панель живёт в addons/sprite_rig/ui/sprite_rig_dock.gd (вкладки «Персонажи»,
## «Дни», «Риги»). Здесь только жизненный цикл дока и проброс кликов
## 3D-вьюпорта в кисть постановки (_forward_3d_gui_input).

const DockScript := preload("res://addons/sprite_rig/ui/sprite_rig_dock.gd")

var _dock: VBoxContainer
var _dock_scroll: ScrollContainer


func _enter_tree() -> void:
	_dock = DockScript.new()
	_dock.undo_redo = get_undo_redo()
	# Содержимое панели прокручивается, даже если его минимальный размер
	# больше доступного места в редакторе.
	_dock_scroll = ScrollContainer.new()
	_dock_scroll.name = "Дни и персонажи"
	_dock_scroll.add_child(_dock)
	add_control_to_dock(DOCK_SLOT_RIGHT_UL, _dock_scroll)


func _exit_tree() -> void:
	if is_instance_valid(_dock_scroll):
		remove_control_from_docks(_dock_scroll)
		_dock_scroll.queue_free()
	_dock_scroll = null
	_dock = null


func _forward_3d_gui_input(viewport_camera: Camera3D, event: InputEvent) -> int:
	if _dock != null and is_instance_valid(_dock) and _dock.handle_viewport_input(viewport_camera, event):
		return EditorPlugin.AFTER_GUI_INPUT_STOP
	return EditorPlugin.AFTER_GUI_INPUT_PASS
