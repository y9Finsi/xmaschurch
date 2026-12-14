@tool
extends VBoxContainer
## First-run state: collect and validate the itch.io API key.

const ItchConst = preload("res://addons/itch_library_viewer/core/itch_const.gd")
const ItchPaths = preload("res://addons/itch_library_viewer/core/itch_paths.gd")
const ItchServices = preload("res://addons/itch_library_viewer/core/itch_services.gd")
const ItchApiResult = preload("res://addons/itch_library_viewer/core/itch_api_result.gd")

## Emitted once the key has been accepted by itch.io.
signal connected(user: Dictionary)
## Emitted when the user clears their key.
signal disconnected()
## Emitted when the user is done here and wants the library back.
signal back_requested()

const TAB_ICON_PATH: String = "res://addons/itch_library_viewer/icons/itch_tab_icon.svg"

@onready var _header_icon: TextureRect = %HeaderIcon
@onready var _back_button: Button = %BackButton
@onready var _kofi_button: LinkButton = %KofiButton
@onready var _instructions: RichTextLabel = %Instructions
@onready var _key_edit: LineEdit = %KeyEdit
@onready var _connect_button: Button = %ConnectButton
@onready var _open_keys_button: Button = %OpenKeysButton
@onready var _clear_button: Button = %ClearButton
@onready var _status_label: RichTextLabel = %StatusLabel
@onready var _cache_path_label: Label = %CachePathLabel
@onready var _clear_cache_button: Button = %ClearCacheButton

var _services: ItchServices = null
var _busy: bool = false


func _ready() -> void:
	_instructions.meta_clicked.connect(_on_meta_clicked)
	_key_edit.text_submitted.connect(_on_key_submitted)
	_connect_button.pressed.connect(_on_connect_pressed)
	_open_keys_button.pressed.connect(_on_open_keys_pressed)
	_clear_button.pressed.connect(_on_clear_pressed)
	_clear_cache_button.pressed.connect(_on_clear_cache_pressed)
	_kofi_button.pressed.connect(func() -> void: OS.shell_open(ItchConst.KOFI_URL))
	_back_button.pressed.connect(func() -> void: back_requested.emit())


## Shows where the cache lives and how much space it is using, so "Clear cache"
## is never a blind action.
func _update_cache_label() -> void:
	var root: String = ItchPaths.cache_root()
	var bytes: int = ItchPaths.dir_size_bytes(root)
	_cache_path_label.text = "Cache: %s (%s)" % [root, String.humanize_size(bytes)]
	_clear_cache_button.disabled = bytes == 0


## Deletes downloads, covers and the library snapshot. Deliberately leaves the
## API key alone — clearing disk space should not sign you out.
func _on_clear_cache_pressed() -> void:
	ItchPaths.remove_dir_recursive(ItchPaths.cache_root())
	if is_instance_valid(_services):
		_services.covers.clear_memory()
		_services.library.clear()
	_update_cache_label()
	_set_status("Cache cleared.", _dim_color())


func initialize(services: ItchServices) -> void:
	_services = services
	if is_instance_valid(_services) and _services.settings.has_api_key():
		_key_edit.text = _services.settings.get_api_key()
	# Loaded here rather than referenced from the scene, like the tab icon: on
	# a fresh install the SVG may not be imported yet.
	if ResourceLoader.exists(TAB_ICON_PATH):
		_header_icon.texture = load(TAB_ICON_PATH)
	_update_cache_label()
	_refresh_buttons()


## Offers the way back to the library. Hidden on first run and after the key is
## cleared, when there is no library behind this page to return to.
func set_can_return(can_return: bool) -> void:
	_back_button.visible = can_return


## Surfaces an auth failure that happened elsewhere (e.g. a background refresh
## hitting a revoked key) in the same place the user fixes it.
func show_error(message: String) -> void:
	_set_status(message, _error_color())


func _refresh_buttons() -> void:
	var has_key: bool = is_instance_valid(_services) and _services.settings.has_api_key()
	_clear_button.visible = has_key
	_connect_button.disabled = _busy
	_connect_button.text = "Connecting…" if _busy else "Connect"


func _on_meta_clicked(meta: Variant) -> void:
	OS.shell_open(str(meta))


func _on_open_keys_pressed() -> void:
	OS.shell_open(ItchConst.API_KEYS_URL)


func _on_key_submitted(_text: String) -> void:
	_on_connect_pressed()


func _on_clear_pressed() -> void:
	if not is_instance_valid(_services):
		return
	_services.settings.set_api_key("")
	_key_edit.text = ""
	_set_status("", Color.WHITE)
	_refresh_buttons()
	disconnected.emit()


func _on_connect_pressed() -> void:
	if _busy or not is_instance_valid(_services):
		return

	var key: String = _key_edit.text.strip_edges()
	if key.is_empty():
		_set_status("Paste a key first.", _warn_color())
		return

	_busy = true
	_refresh_buttons()
	_set_status("Checking key with itch.io…", _dim_color())

	# The client reads the key from settings, so persist before validating.
	# A rejected key is easy to correct and never leaves the user's machine.
	_services.settings.set_api_key(key)

	var result: ItchApiResult = await _services.api_client.fetch_profile()
	if not is_instance_valid(self):
		return

	_busy = false
	_refresh_buttons()

	if not result.ok:
		_set_status(result.message, _error_color())
		return

	var user: Dictionary = result.data as Dictionary
	var display: String = str(user.get("display_name", "")).strip_edges()
	var username: String = str(user.get("username", "")).strip_edges()
	if display.is_empty():
		display = username
	_set_status("Connected as [b]%s[/b] (@%s)." % [display, username], _ok_color())

	await _report_scopes()
	if not is_instance_valid(self):
		return

	connected.emit(user)


## Surfaces the key's scopes. A personal key is unscoped and can do everything;
## an OAuth token is scoped and will fail later at download time, so it is worth
## saying so up front rather than at the first download.
func _report_scopes() -> void:
	var result: ItchApiResult = await _services.api_client.fetch_credentials_info()
	if not is_instance_valid(self) or not result.ok:
		return
	var info: Dictionary = result.data as Dictionary
	var scopes: Variant = info.get("scopes", null)
	if scopes is Array and not (scopes as Array).is_empty():
		_status_label.text += "\n[color=#c8a]This key is scope-limited (%s). Downloads require an unscoped personal API key.[/color]" \
			% ", ".join(PackedStringArray(scopes as Array))


func _set_status(bbcode: String, color: Color) -> void:
	if bbcode.is_empty():
		_status_label.text = ""
		return
	_status_label.text = "[color=#%s]%s[/color]" % [color.to_html(false), bbcode]


## An editor theme colour with a hard-coded fallback, so status text stays
## legible even in a theme that does not define the entry.
func _theme_color(name: String, fallback: String) -> Color:
	if has_theme_color(name, "Editor"):
		return get_theme_color(name, "Editor")
	return Color(fallback)


func _ok_color() -> Color:
	return _theme_color("success_color", "5fd35f")


func _warn_color() -> Color:
	return _theme_color("warning_color", "e8c34a")


func _error_color() -> Color:
	return _theme_color("error_color", "e56b6b")


func _dim_color() -> Color:
	return Color(1, 1, 1, 0.6)
