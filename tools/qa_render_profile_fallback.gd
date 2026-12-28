extends Node
## UI-only regression. Run as the scene below with --headless; no world load.
class TitleFixture extends "res://scenes/ui/main_menu/main_menu.gd":
	func _ready() -> void:
		_load_fonts()
		_build_layout()
		_build_modals()
		set_process(false)
		set_process_unhandled_input(false)

var _failures := 0

func _check(condition: bool, label: String) -> void:
	if not condition:
		_failures += 1
		push_error("RENDER_PROFILE_FALLBACK: " + label)

func _ready() -> void:
	if DisplayServer.get_name() != "headless" or TapePreferences.supports_render_profiles():
		push_error("RENDER_PROFILE_FALLBACK: requires a headless, non-Forward+ renderer")
		get_tree().quit(2)
		return
	# Private test process. Guard the real settings even against accidental saves.
	TapePreferences.storage_path = "user://render-profile-fallback-%d.cfg" % OS.get_process_id()
	var requested := TapePreferences.RENDER_PROFILE_HIGH
	TapePreferences.set_render_profile(requested, false)
	var title := TitleFixture.new()
	add_child(title)
	title._show_graphics()
	var title_option := title._graphics_options[&"render_profile"] as OptionButton
	_check(title_option.disabled and title_option.item_count == 1 and title_option.text == TapePreferences.RENDER_PROFILE_UNAVAILABLE, "title profile shows unsupported state")
	_check(title.get_viewport().gui_get_focus_owner() == title._graphics_options[&"screen_mode"], "title falls back to usable keyboard focus")
	title.queue_free()
	await get_tree().process_frame
	var pause := preload("res://scenes/ui/pause_menu.gd").new()
	add_child(pause)
	pause.show()
	pause._set_page("graphics")
	await get_tree().process_frame
	var pause_option := pause._graphics_rows.find_child("RenderProfile", true, false) as OptionButton
	var screen := pause._graphics_rows.find_child("ScreenMode", true, false) as OptionButton
	_check(pause_option != null and pause_option.disabled and pause_option.item_count == 1 and pause_option.text == TapePreferences.RENDER_PROFILE_UNAVAILABLE, "pause profile shows unsupported state")
	_check(not pause._navigation.has(pause_option) and pause.get_viewport().gui_get_focus_owner() == screen, "pause skips disabled profile in keyboard focus")
	_check(TapePreferences.render_profile == requested and not FileAccess.file_exists(TapePreferences.storage_path), "unsupported UI preserves requested profile and does not save")
	print("RENDER_PROFILE_FALLBACK failures=", _failures, " driver=", RenderingServer.get_current_rendering_driver_name())
	get_tree().quit(1 if _failures else 0)
