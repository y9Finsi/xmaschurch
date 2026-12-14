@tool
extends HFlowContainer
## Search, filters, sort and refresh for the library grid.
##
## A flow container so the controls wrap onto a second row in a narrow editor
## window rather than forcing the whole panel wider than the screen.
##
## Owns no data: it reports what the user picked and the panel re-runs the
## filter over the cached library.

const ItchConst = preload("res://addons/itch_library_viewer/core/itch_const.gd")
const ItchFilter = preload("res://addons/itch_library_viewer/core/itch_library_filter.gd")

signal filters_changed()
signal refresh_requested()
signal settings_requested()
signal thumbnail_size_changed(pixels: int)

@onready var _search_edit: LineEdit = %SearchEdit
@onready var _classification_option: OptionButton = %ClassificationOption
@onready var _platform_button: MenuButton = %PlatformButton
@onready var _sort_option: OptionButton = %SortOption
@onready var _size_option: OptionButton = %SizeOption
@onready var _refresh_button: Button = %RefreshButton
@onready var _settings_button: Button = %SettingsButton
@onready var _status_label: Label = %StatusLabel
@onready var _debounce: Timer = %Debounce

var _classification: String = ItchFilter.ANY_CLASSIFICATION
var _platforms: Array[String] = []


func _ready() -> void:
	_search_edit.text_changed.connect(_on_search_changed)
	_debounce.timeout.connect(func() -> void: filters_changed.emit())

	_classification_option.item_selected.connect(_on_classification_selected)
	_size_option.item_selected.connect(_on_size_selected)
	_sort_option.item_selected.connect(func(_i: int) -> void: filters_changed.emit())
	_refresh_button.pressed.connect(func() -> void: refresh_requested.emit())
	_settings_button.pressed.connect(func() -> void: settings_requested.emit())

	_build_sort_options()
	_build_size_options()
	_build_platform_menu()
	rebuild_classification_options({}, _classification)


# --- Public state ----------------------------------------------------------

func get_query() -> String:
	return _search_edit.text


func get_classification() -> String:
	return _classification


func get_platforms() -> Array[String]:
	return _platforms


func get_sort_mode() -> ItchFilter.SortMode:
	return _sort_option.get_selected_id() as ItchFilter.SortMode


## Clears the search box and every filter back to "show everything".
func reset_filters() -> void:
	_search_edit.text = ""
	_platforms = []
	var popup: PopupMenu = _platform_button.get_popup()
	for i: int in ItchConst.PLATFORM_TRAITS.size():
		popup.set_item_checked(popup.get_item_index(i), false)
	_update_platform_label()
	for index: int in _classification_option.item_count:
		if str(_classification_option.get_item_metadata(index)) == ItchFilter.ANY_CLASSIFICATION:
			_classification_option.select(index)
			_classification = ItchFilter.ANY_CLASSIFICATION
			break
	filters_changed.emit()


func set_status(text: String) -> void:
	_status_label.text = text


func set_refreshing(refreshing: bool) -> void:
	_refresh_button.disabled = refreshing
	_refresh_button.text = "Refreshing…" if refreshing else "Refresh"


## Rebuilds the classification dropdown with live counts, so an empty result is
## self-explanatory before the user even opens it.
func rebuild_classification_options(counts: Dictionary, selected: String) -> void:
	_classification = selected
	_classification_option.clear()

	var total: int = 0
	for id: Variant in counts:
		total += int(counts[id])

	_classification_option.add_item("All (%d)" % total, 0)
	_classification_option.set_item_metadata(0, ItchFilter.ANY_CLASSIFICATION)
	var selected_index: int = 0

	var index: int = 1
	for id: String in ItchConst.CLASSIFICATIONS:
		var count: int = int(counts.get(id, 0))
		if count == 0 and id != selected:
			continue
		_classification_option.add_item("%s (%d)" % [ItchConst.classification_name(id), count], index)
		_classification_option.set_item_metadata(index, id)
		if id == selected:
			selected_index = index
		index += 1

	_classification_option.select(selected_index)
	_classification = str(_classification_option.get_item_metadata(selected_index))


func _build_size_options() -> void:
	_size_option.clear()
	for preset: Dictionary in ItchConst.THUMBNAIL_PRESETS:
		_size_option.add_item(str(preset["label"]), int(preset["size"]))
	_size_option.select(1)


func _on_size_selected(index: int) -> void:
	thumbnail_size_changed.emit(_size_option.get_item_id(index))


## Selects the preset matching (or nearest to) a stored pixel size.
func set_thumbnail_size(pixels: int) -> void:
	var target: int = ItchConst.nearest_thumbnail_preset(pixels)
	for index: int in _size_option.item_count:
		if _size_option.get_item_id(index) == target:
			_size_option.select(index)
			return


func _build_sort_options() -> void:
	_sort_option.clear()
	_sort_option.add_item("Title A–Z", ItchFilter.SortMode.TITLE)
	_sort_option.add_item("Recently added", ItchFilter.SortMode.RECENTLY_ADDED)
	_sort_option.add_item("Recently updated", ItchFilter.SortMode.RECENTLY_UPDATED)
	_sort_option.add_item("Author A–Z", ItchFilter.SortMode.AUTHOR)
	_sort_option.select(0)


## Platform filters live in a checkable menu rather than a row of buttons so the
## toolbar stays readable at narrow widths.
func _build_platform_menu() -> void:
	var popup: PopupMenu = _platform_button.get_popup()
	popup.clear()
	popup.hide_on_checkable_item_selection = false
	for i: int in ItchConst.PLATFORM_TRAITS.size():
		var id: String = ItchConst.PLATFORM_TRAITS[i]
		popup.add_check_item(ItchConst.platform_name(id), i)
	if not popup.id_pressed.is_connected(_on_platform_toggled):
		popup.id_pressed.connect(_on_platform_toggled)


func _on_platform_toggled(id: int) -> void:
	var popup: PopupMenu = _platform_button.get_popup()
	var index: int = popup.get_item_index(id)
	popup.set_item_checked(index, not popup.is_item_checked(index))

	_platforms = []
	for i: int in ItchConst.PLATFORM_TRAITS.size():
		if popup.is_item_checked(popup.get_item_index(i)):
			_platforms.append(ItchConst.PLATFORM_TRAITS[i])

	_update_platform_label()
	filters_changed.emit()


func _update_platform_label() -> void:
	if _platforms.is_empty():
		_platform_button.text = "Any platform"
		return
	if _platforms.size() == 1:
		_platform_button.text = ItchConst.platform_name(_platforms[0])
		return
	_platform_button.text = "%d platforms" % _platforms.size()


func _on_classification_selected(index: int) -> void:
	_classification = str(_classification_option.get_item_metadata(index))
	filters_changed.emit()


func _on_search_changed(_text: String) -> void:
	# Debounced so typing a long query filters once rather than once per key.
	_debounce.start()
