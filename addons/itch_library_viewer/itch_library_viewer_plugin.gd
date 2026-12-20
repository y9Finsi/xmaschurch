@tool
extends EditorPlugin
## itch.io Library Viewer — editor plugin entry point.
##
## Owns the plugin lifecycle: instantiates the service layer and the
## main-screen panel, and tears everything back down in the exact reverse order
## on _exit_tree().

const ItchServices = preload("res://addons/itch_library_viewer/core/itch_services.gd")

const SERVICES_SCENE: PackedScene = preload("res://addons/itch_library_viewer/core/itch_services.tscn")
const MAIN_PANEL_SCENE: PackedScene = preload("res://addons/itch_library_viewer/ui/itch_main_panel.tscn")
const TAB_ICON_PATH: String = "res://addons/itch_library_viewer/icons/itch_tab_icon.svg"
const PLUGIN_NAME: String = "itch.io"

var _services: ItchServices = null
var _panel: Control = null
var _tab_icon: Texture2D = null


func _enter_tree() -> void:
	# 1. Stand up the service layer. Must be a child of the plugin so the
	#    HTTPRequest nodes inside the queues are in the scene tree.
	_services = SERVICES_SCENE.instantiate() as ItchServices
	add_child(_services)

	# 2. Build the main-screen panel.
	_panel = MAIN_PANEL_SCENE.instantiate()

	# 3. Attach it to the editor main screen (the area holding 2D/3D/Script).
	EditorInterface.get_editor_main_screen().add_child(_panel)

	# 4. Hand the panel its dependencies now that both are in the tree.
	_panel.initialize(_services)

	# 5. Hide until the user selects our tab. Very much required.
	_make_visible(false)


func _exit_tree() -> void:
	# 5. (nothing to undo for visibility)

	# 4./1. Cancel every in-flight request first, so no coroutine resumes
	#       against a node we are about to free.
	if is_instance_valid(_services):
		_services.shutdown()

	# 3./2. Detach and free the panel.
	if is_instance_valid(_panel):
		_panel.get_parent().remove_child(_panel)
		_panel.queue_free()
	_panel = null

	# 1. Free the services.
	if is_instance_valid(_services):
		remove_child(_services)
		_services.queue_free()
	_services = null

	# Editor settings are deliberately left intact across enable/disable.


func _has_main_screen() -> bool:
	return true


func _make_visible(visible: bool) -> void:
	if is_instance_valid(_panel):
		_panel.visible = visible


func _get_plugin_name() -> String:
	return PLUGIN_NAME


func _get_plugin_icon() -> Texture2D:
	# Loaded lazily rather than preloaded: on a fresh install the SVG has not
	# been imported yet when this script is first parsed, and a preload() of an
	# unimported resource is a hard parse error that stops the plugin loading.
	if not is_instance_valid(_tab_icon):
		if ResourceLoader.exists(TAB_ICON_PATH):
			_tab_icon = load(TAB_ICON_PATH) as Texture2D
		if not is_instance_valid(_tab_icon):
			return EditorInterface.get_base_control().get_theme_icon("AssetLib", "EditorIcons")
	return _tab_icon
