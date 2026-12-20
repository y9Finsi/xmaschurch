@tool
extends Control
## Root control for the itch.io main-screen tab.
##
## Owns a small state machine over mutually exclusive child panels and is the
## only place that decides what the user sees. Everything it needs arrives
## through initialize(); it constructs no services itself.

const ItchPaths = preload("res://addons/itch_library_viewer/core/itch_paths.gd")
const ItchFilter = preload("res://addons/itch_library_viewer/core/itch_library_filter.gd")
const ItchServices = preload("res://addons/itch_library_viewer/core/itch_services.gd")
const ItchSettings = preload("res://addons/itch_library_viewer/core/itch_settings.gd")
const ItchApiResult = preload("res://addons/itch_library_viewer/core/itch_api_result.gd")

const EXTRACT_DIALOG_SCENE: PackedScene = preload("res://addons/itch_library_viewer/ui/itch_extract_dialog.tscn")

enum State {
	SETUP,
	LOADING,
	ERROR,
	EMPTY,
	LIBRARY,
}

@onready var _setup_panel: VBoxContainer = %SetupPanel
@onready var _status_panel: CenterContainer = %StatusPanel
@onready var _status_title: Label = %StatusTitle
@onready var _status_detail: Label = %StatusDetail
@onready var _status_button: Button = %StatusButton
@onready var _library_root: VBoxContainer = %LibraryRoot
@onready var _toolbar: HFlowContainer = %Toolbar
@onready var _split: HSplitContainer = %Split
@onready var _grid: ItemList = %LibraryGrid
@onready var _detail_panel: VBoxContainer = %DetailPanel
@onready var _empty_filter_box: HBoxContainer = %EmptyFilterBox
@onready var _clear_filters_button: Button = %ClearFiltersButton

var _services: ItchServices = null
var _state: State = State.SETUP
var _status_action: Callable = Callable()
var _extract_dialog: ConfirmationDialog = null


func _ready() -> void:
	_status_button.pressed.connect(_on_status_button_pressed)
	_clear_filters_button.pressed.connect(_on_clear_filters_pressed)
	# Deferred for the same reason the cover rect defers its height: never
	# write layout from inside the resize notification that triggered it.
	_split.resized.connect(func() -> void: _clamp_sidebar.call_deferred())


## In a narrow editor window the sidebar would otherwise hold its pixel width
## and squeeze the grid down to a single column, so cap it at half the split.
## A negative split_offset measures the sidebar from the right edge.
func _clamp_sidebar() -> void:
	var half: int = int(_split.size.x * 0.5)
	if _split.split_offset < -half:
		_split.split_offset = -half


## Called by the plugin once this panel and the services are both in the tree.
func initialize(services: ItchServices) -> void:
	_services = services

	_setup_panel.initialize(services)
	_setup_panel.connected.connect(_on_connected)
	_setup_panel.disconnected.connect(_on_disconnected)
	_setup_panel.back_requested.connect(_show_library)

	_grid.configure(services.covers, services.settings)
	_grid.entry_activated.connect(_on_entry_activated)
	_detail_panel.configure(services)
	_detail_panel.extract_requested.connect(_on_extract_requested)

	_toolbar.filters_changed.connect(_apply_filters)
	_toolbar.refresh_requested.connect(_on_refresh_requested)
	_toolbar.settings_requested.connect(func() -> void: _set_state(State.SETUP))
	_toolbar.thumbnail_size_changed.connect(_on_thumbnail_size_changed)
	_toolbar.set_thumbnail_size(services.settings.get_thumbnail_size())

	services.settings.api_key_changed.connect(_on_api_key_changed)
	services.library.library_changed.connect(_on_library_changed)
	services.library.refresh_started.connect(_on_refresh_started)
	services.library.refresh_progress.connect(_on_refresh_progress)
	services.library.refresh_finished.connect(_on_refresh_finished)
	services.library.refresh_failed.connect(_on_refresh_failed)

	_toolbar.rebuild_classification_options({}, services.settings.get_default_classification())

	if not services.settings.has_api_key():
		_set_state(State.SETUP)
		return

	_start_session()


## Renders the cached library immediately, then refreshes behind it only if the
## snapshot is stale — so opening the tab is never a wait.
func _start_session() -> void:
	var had_cache: bool = _services.library.load_from_disk()
	if had_cache:
		_show_library()
	else:
		_show_status_state(State.LOADING, "Loading your itch.io library…", "")

	if _services.library.is_stale():
		_services.library.refresh()


# --- State machine ---------------------------------------------------------

func _set_state(state: State) -> void:
	_state = state
	_setup_panel.visible = state == State.SETUP
	if _setup_panel.visible and is_instance_valid(_services):
		_setup_panel.set_can_return(not _services.library.is_empty())
	_status_panel.visible = state == State.LOADING or state == State.ERROR or state == State.EMPTY
	_library_root.visible = state == State.LIBRARY


func _show_status_state(state: State, title: String, detail: String,
		action_text: String = "", action: Callable = Callable()) -> void:
	_status_title.text = title
	_status_detail.text = detail
	_status_detail.visible = not detail.is_empty()
	_status_action = action
	_status_button.text = action_text
	_status_button.visible = not action_text.is_empty()
	_set_state(state)


func _on_status_button_pressed() -> void:
	if _status_action.is_valid():
		_status_action.call()


# --- Library ---------------------------------------------------------------

func _show_library() -> void:
	if _services.library.is_empty():
		_show_status_state(State.EMPTY,
			"Nothing in your itch.io library yet.",
			"Anything you buy or claim on itch.io will show up here.",
			"Open itch.io", func() -> void: OS.shell_open("https://itch.io"))
		return

	_set_state(State.LIBRARY)
	_toolbar.rebuild_classification_options(
		ItchFilter.count_by_classification(_services.library.get_entries()),
		_toolbar.get_classification())
	_apply_filters()


func _apply_filters() -> void:
	if _state != State.LIBRARY or not is_instance_valid(_services):
		return

	var filtered: Array[Dictionary] = ItchFilter.apply(
		_services.library.get_entries(),
		_toolbar.get_query(),
		_toolbar.get_classification(),
		_toolbar.get_platforms(),
		_toolbar.get_sort_mode())

	_grid.set_entries(filtered)
	_detail_panel.show_entry({})

	# An empty grid because of a filter is a very different problem from an
	# empty library, so it gets its own affordance rather than the empty state.
	_empty_filter_box.visible = filtered.is_empty()

	_update_status_text(filtered.size())


func _update_status_text(shown: int) -> void:
	var total: int = _services.library.get_entries().size()
	var counts: String = "%d of %d" % [shown, total] if shown != total else "%d items" % total
	_toolbar.set_status("%s · %s" % [counts, _services.library.describe_age()])


func _on_entry_activated(entry: Dictionary) -> void:
	_detail_panel.show_entry(entry)


func _on_clear_filters_pressed() -> void:
	_toolbar.reset_filters()


func _on_thumbnail_size_changed(pixels: int) -> void:
	_services.settings.set_value(ItchSettings.KEY_THUMBNAIL_SIZE, pixels)
	# Cached textures were decoded for the old tile width, so at a larger size
	# they would look soft. Dropping them forces a re-decode at the new
	# resolution from the on-disk copies — no network refetch.
	_services.covers.clear_memory()
	_grid.refresh_tile_size()


# --- Refresh ---------------------------------------------------------------

func _on_refresh_requested() -> void:
	if _services.library.is_refreshing():
		return
	if _services.library.is_empty():
		_show_status_state(State.LOADING, "Loading your itch.io library…", "")
	_services.library.refresh()


func _on_refresh_started() -> void:
	_toolbar.set_refreshing(true)


func _on_refresh_progress(loaded: int) -> void:
	if _state == State.LOADING:
		_status_detail.text = "Loaded %d items…" % loaded
		_status_detail.visible = true
	else:
		_toolbar.set_status("Loaded %d items…" % loaded)


func _on_refresh_finished(count: int, was_partial: bool) -> void:
	_toolbar.set_refreshing(false)
	_show_library()
	if was_partial:
		_toolbar.set_status("%d items · partial refresh, some pages failed" % count)


func _on_refresh_failed(result: ItchApiResult) -> void:
	_toolbar.set_refreshing(false)

	if result.is_auth_problem():
		_setup_panel.show_error(result.message)
		_set_state(State.SETUP)
		return

	# A failed refresh must never throw away a cache the user can still browse.
	if not _services.library.is_empty():
		_show_library()
		_toolbar.set_status("Couldn't refresh — showing the cached library.")
		push_warning("[itch] Refresh failed: %s" % result.message)
		return

	_show_status_state(State.ERROR, "Couldn't reach itch.io", result.message,
		"Retry", func() -> void: _on_refresh_requested())


func _on_library_changed() -> void:
	if _state == State.LIBRARY:
		_show_library()


# --- Account ---------------------------------------------------------------

func _on_connected(_user: Dictionary) -> void:
	_start_session()
	if not _services.library.is_refreshing() and _services.library.is_empty():
		_services.library.refresh()


func _on_disconnected() -> void:
	_services.library.clear()
	_set_state(State.SETUP)


func _on_api_key_changed(new_key: String) -> void:
	# The key can also be edited directly in Editor Settings, so react to that
	# rather than assuming our own panel is the only way it changes.
	if new_key.is_empty():
		_set_state(State.SETUP)


# --- Extraction ------------------------------------------------------------

func _on_extract_requested(archive_path: String, entry: Dictionary, _upload: Dictionary) -> void:
	if not is_instance_valid(_extract_dialog):
		_extract_dialog = EXTRACT_DIALOG_SCENE.instantiate()
		add_child(_extract_dialog)
		_extract_dialog.configure(_services)
		_extract_dialog.extracted.connect(_on_extracted)

	var folder: String = ItchPaths.sanitize_filename(ItchFilter.title_of(entry))
	var suggested: String = _services.settings.get_default_extract_dir().path_join(folder)
	_extract_dialog.open_for(archive_path, suggested)


func _on_extracted(summary: Dictionary) -> void:
	var target: String = str(summary.get("target_dir", ""))
	var extracted: int = int(summary.get("extracted", 0))
	var skipped: int = int(summary.get("skipped_existing", 0))
	var rejected: Array = summary.get("rejected", [])
	var errors: Array = summary.get("errors", [])

	var parts: PackedStringArray = PackedStringArray(["Extracted %d files to %s" % [extracted, target]])
	if skipped > 0:
		parts.append("%d already existed" % skipped)
	if not rejected.is_empty():
		parts.append("%d unsafe entries skipped" % rejected.size())
		push_warning("[itch] Skipped unsafe archive entries: %s" % str(rejected))
	if not errors.is_empty():
		parts.append("%d failed" % errors.size())
		push_warning("[itch] Extraction errors: %s" % str(errors))

	_toolbar.set_status(" · ".join(parts))

	if _services.settings.get_rescan_after_extract():
		EditorInterface.get_resource_filesystem().scan()
		# The destination is free text, so it can point outside the project;
		# the FileSystem dock only understands res:// paths.
		if target.begins_with("res://"):
			EditorInterface.get_file_system_dock().navigate_to_path(target)
