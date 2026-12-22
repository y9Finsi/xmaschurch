@tool
extends SceneTree

## godot --headless --editor --path . --script res://tools/smoke_periods.gd
const WORLD := "res://main.tscn"


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	for i in 30:
		await process_frame
	EditorInterface.open_scene_from_path(WORLD)
	for i in 30:
		await process_frame
	var world := EditorInterface.get_edited_scene_root()
	if not world or world.scene_file_path != WORLD:
		push_error("Сцена не загрузилась")
		quit(2)
		return
	var dock
	for node in root.find_children("*", "", true, false):
		if node.has_method("_open_period"):
			dock = node
			break
	if not dock:
		push_error("Не найдена панель Sprite Rig")
		quit(3)
		return
	var director = world.get_node("Дни")
	var env = world.get_node("Окружение/Небо и туман")
	var sun = world.get_node("Окружение/Солнце")
	var note = world.get_node("%Аналой/Записка вступления/Записка")
	var fails := 0
	dock._on_reset_preview()
	var base = env.environment
	var energy = sun.light_energy
	for day in 4:
		for phase in range(-1, 3):
			dock._periods.get_child(day * 4 + phase + 1).pressed.emit()
			var selected := EditorInterface.get_selection().get_selected_nodes()
			var path := "Дни/День %d" % day
			if phase >= 0:
				path += "/" + ["День", "Вечер", "Ночь"][phase]
			if selected.size() != 1 or selected[0] != world.get_node(path) or not selected[0].is_visible_in_tree():
				fails += 1
			if note.is_visible_in_tree() != (day == 0):
				fails += 1
			if director.preview_day != day or director.preview_phase != phase:
				fails += 1
			if phase == 2 and (sun.light_energy > 0.09 or env.environment == base):
				fails += 1
			var branch = world.get_node(path)
			branch.show_all.call()
			if director.preview_enabled or env.environment != base:
				fails += 1
			branch.show_period.call()
			if not director.preview_enabled or director.preview_day != day or director.preview_phase != phase:
				fails += 1
			director._notification(Node.NOTIFICATION_EDITOR_PRE_SAVE)
			if env.environment != base or sun.light_energy != energy:
				fails += 1
			director._notification(Node.NOTIFICATION_EDITOR_POST_SAVE)
	dock._on_reset_preview()
	print("PERIODS_RESULT fails=", fails)
	quit(int(fails > 0))
