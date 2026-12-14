@tool
extends VBoxContainer
## Details for the selected library item, plus its downloadable files.

const ItchConst = preload("res://addons/itch_library_viewer/core/itch_const.gd")
const ItchFilter = preload("res://addons/itch_library_viewer/core/itch_library_filter.gd")
const ItchServices = preload("res://addons/itch_library_viewer/core/itch_services.gd")
const ItchApiResult = preload("res://addons/itch_library_viewer/core/itch_api_result.gd")

const UPLOAD_ROW_SCENE: PackedScene = preload("res://addons/itch_library_viewer/ui/itch_upload_row.tscn")

signal extract_requested(archive_path: String, entry: Dictionary, upload: Dictionary)

@onready var _empty_label: Label = %EmptyLabel
@onready var _content: VBoxContainer = %Content
@onready var _cover: TextureRect = %Cover
@onready var _title_label: Label = %TitleLabel
@onready var _author_label: Label = %AuthorLabel
@onready var _meta_label: Label = %MetaLabel
@onready var _description: Label = %Description
@onready var _open_page_button: Button = %OpenPageButton
@onready var _files_status: Label = %FilesStatus
@onready var _uploads_box: VBoxContainer = %UploadsBox

var _services: ItchServices = null
var _entry: Dictionary = {}
## Incremented per selection so a slow uploads fetch for a previously selected
## item cannot overwrite the panel after the user has moved on.
var _generation: int = 0


func _ready() -> void:
	_open_page_button.pressed.connect(_on_open_page_pressed)


func configure(services: ItchServices) -> void:
	_services = services
	_services.covers.full_cover_ready.connect(_on_cover_ready)


func show_entry(entry: Dictionary) -> void:
	# Re-selecting what is already shown would tear down the upload rows and
	# restart the fetch for no reason, so treat it as a no-op.
	if not entry.is_empty() and not _entry.is_empty() \
			and ItchFilter.download_key_id_of(entry) == ItchFilter.download_key_id_of(_entry):
		return

	_generation += 1
	_entry = entry

	var has_entry: bool = not entry.is_empty()
	_empty_label.visible = not has_entry
	_content.visible = has_entry
	if not has_entry:
		return

	_title_label.text = ItchFilter.title_of(entry)

	var author: String = ItchFilter.author_of(entry)
	_author_label.text = "by %s" % author if not author.is_empty() else ""
	_author_label.visible = not author.is_empty()

	_meta_label.text = " · ".join(_meta_parts(entry))

	var description: String = ItchFilter.short_text_of(entry).strip_edges()
	_description.text = description
	_description.visible = not description.is_empty()

	_open_page_button.visible = not ItchFilter.page_url_of(entry).is_empty()

	var cover: Texture2D = _services.covers.request_full(ItchFilter.cover_url_of(entry))
	_cover.set_cover(cover if is_instance_valid(cover) else _services.covers.get_placeholder())

	_load_uploads(_generation)


func _meta_parts(entry: Dictionary) -> PackedStringArray:
	var parts: PackedStringArray = PackedStringArray()
	var classification: String = ItchFilter.classification_of(entry)
	if not classification.is_empty():
		parts.append(ItchConst.classification_name(classification))

	var platforms: PackedStringArray = ItchConst.platform_names(ItchFilter.traits_of(entry))
	if not platforms.is_empty():
		parts.append(", ".join(platforms))
	return parts


func _clear_uploads() -> void:
	for child: Node in _uploads_box.get_children():
		child.queue_free()


func _load_uploads(generation: int) -> void:
	_clear_uploads()
	_files_status.text = "Loading files…"
	_files_status.visible = true

	var game_id: int = ItchFilter.game_id_of(_entry)
	var key_id: int = ItchFilter.download_key_id_of(_entry)
	var result: ItchApiResult = await _services.library.fetch_uploads(game_id, key_id)
	if not is_instance_valid(self) or generation != _generation:
		return

	if not result.ok:
		_files_status.text = result.message
		return

	var uploads: Array = result.data as Array
	if uploads.is_empty():
		_files_status.text = "This item has no downloadable files."
		return

	_files_status.visible = false
	for upload: Variant in uploads:
		if not (upload is Dictionary):
			continue
		var row: PanelContainer = UPLOAD_ROW_SCENE.instantiate()
		_uploads_box.add_child(row)
		row.setup(_services, game_id, key_id, upload as Dictionary)
		row.extract_requested.connect(_on_row_extract_requested)


func _on_row_extract_requested(archive_path: String, upload: Dictionary) -> void:
	extract_requested.emit(archive_path, _entry, upload)


func _on_cover_ready(url: String, texture: Texture2D) -> void:
	if not _entry.is_empty() and ItchFilter.cover_url_of(_entry) == url:
		_cover.set_cover(texture)


func _on_open_page_pressed() -> void:
	var url: String = ItchFilter.page_url_of(_entry)
	if not url.is_empty():
		OS.shell_open(url)
