@tool
extends Node3D

## Изоляция локаций в редакторе (ставится на корень сцены-локации, например Мир):
## перечисленные группы (баня, жилое крыло, ограда и т.п.) скрываются в 3D-вьюпорте,
## чтобы не мешать редактировать храм. В игре ничего не меняется — скрипт работает только
## в редакторе, а перед сохранением сцены видимость возвращается (в .tscn остаётся исходная видимость).
## Быстро показать/скрыть всё: галка editor_isolate в инспекторе или кнопка в доке Sprite Rig.

## Скрывать перечисленные группы в редакторе.
@export var editor_isolate: bool = true:
	set(v):
		editor_isolate = v
		_apply()
## Группы-локации, которые прячутся в редакторе (пути от корня сцены).
@export var hide_in_editor: Array[NodePath] = []:
	set(v):
		hide_in_editor = v
		_apply()


func _ready() -> void:
	_apply()


func _notification(what: int) -> void:
	if not Engine.is_editor_hint():
		return
	if what == NOTIFICATION_EDITOR_PRE_SAVE:
		_set_hidden(false)
	elif what == NOTIFICATION_EDITOR_POST_SAVE:
		_apply()


func _apply() -> void:
	if not Engine.is_editor_hint() or not is_inside_tree():
		return
	_set_hidden(editor_isolate)


var _original_visibility: Dictionary = {}


func _set_hidden(hidden: bool) -> void:
	for node in _original_visibility:
		if is_instance_valid(node):
			node.visible = _original_visibility[node]
	_original_visibility.clear()
	if not hidden:
		return
	for p in hide_in_editor:
		var n := get_node_or_null(p) as Node3D
		if n != null and not _original_visibility.has(n):
			_original_visibility[n] = n.visible
			n.visible = false
