@tool
extends ItemList
## The library grid.
##
## An ItemList in icon mode rather than a hand-rolled container: it handles
## thousands of items, keyboard navigation and selection for free.
##
## Covers are fetched only for the rows currently on screen (plus a small
## buffer). Scrolling past a large library therefore costs a handful of
## requests rather than one per owned item.

const ItchConst = preload("res://addons/itch_library_viewer/core/itch_const.gd")
const ItchFilter = preload("res://addons/itch_library_viewer/core/itch_library_filter.gd")
const ItchCoverCache = preload("res://addons/itch_library_viewer/core/itch_cover_cache.gd")
const ItchSettings = preload("res://addons/itch_library_viewer/core/itch_settings.gd")

signal entry_activated(entry: Dictionary)

## Rows above and below the viewport to prefetch, so a slow scroll shows art
## that is already there rather than popping in.
const PREFETCH_ROWS: int = 8

## How many items to request when the item rects are not measurable yet, which
## is the case before the first layout pass.
const FALLBACK_WINDOW: int = 60

var _covers: ItchCoverCache = null
var _settings: ItchSettings = null
var _entries: Array[Dictionary] = []
## Cover URL -> the item indices waiting on it.
var _pending: Dictionary = {}
var _scroll_debounce: Timer = null


func _ready() -> void:
	item_selected.connect(_on_item_selected)

	_scroll_debounce = Timer.new()
	_scroll_debounce.wait_time = 0.08
	_scroll_debounce.one_shot = true
	_scroll_debounce.timeout.connect(_load_visible_covers)
	add_child(_scroll_debounce)

	var scrollbar: VScrollBar = get_v_scroll_bar()
	if is_instance_valid(scrollbar):
		scrollbar.value_changed.connect(func(_v: float) -> void: _scroll_debounce.start())
	resized.connect(func() -> void: _scroll_debounce.start())


func configure(covers: ItchCoverCache, settings: ItchSettings) -> void:
	_covers = covers
	_settings = settings
	if not _covers.cover_ready.is_connected(_on_cover_ready):
		_covers.cover_ready.connect(_on_cover_ready)
	_apply_tile_size()


func _apply_tile_size() -> void:
	fixed_icon_size = tile_size()
	fixed_column_width = fixed_icon_size.x + int(round(16 * ItchConst.editor_scale()))


## The tile dimensions for the current setting, scaled for display DPI. Exposed
## so tests and callers can assert against the same value the grid uses.
func tile_size() -> Vector2i:
	var logical: int = _settings.get_thumbnail_size() if is_instance_valid(_settings) else 128
	var width: int = int(round(logical * ItchConst.editor_scale()))
	# itch.io covers are 315x250, so keep the tiles at that aspect ratio.
	return Vector2i(width, int(round(width * 250.0 / 315.0)))


## Replaces the grid contents. Selection is not preserved: the filter changing
## generally means the previously selected item is no longer on screen.
func set_entries(entries: Array[Dictionary]) -> void:
	_entries = entries
	_pending.clear()
	if is_instance_valid(_covers):
		_covers.cancel_pending()

	clear()
	_apply_tile_size()

	var placeholder: Texture2D = _placeholder()
	for entry: Dictionary in _entries:
		var index: int = add_item(ItchFilter.title_of(entry), placeholder)
		set_item_tooltip(index, _tooltip_for(entry))
		set_item_metadata(index, entry)

	_scroll_debounce.start()


## Re-applies the tile size and re-requests covers at the new resolution,
## keeping the current items, selection and scroll position.
func refresh_tile_size() -> void:
	_apply_tile_size()
	_pending.clear()
	var placeholder: Texture2D = _placeholder()
	for index: int in item_count:
		set_item_icon(index, placeholder)
	_scroll_debounce.start()


func _placeholder() -> Texture2D:
	return _covers.get_placeholder() if is_instance_valid(_covers) else null


func _tooltip_for(entry: Dictionary) -> String:
	var lines: PackedStringArray = PackedStringArray([ItchFilter.title_of(entry)])
	var author: String = ItchFilter.author_of(entry)
	if not author.is_empty():
		lines.append("by %s" % author)
	var short_text: String = ItchFilter.short_text_of(entry).strip_edges()
	if not short_text.is_empty():
		lines.append("")
		lines.append(short_text)
	return "\n".join(lines)


func _on_item_selected(index: int) -> void:
	if index >= 0 and index < _entries.size():
		entry_activated.emit(_entries[index])


# --- Lazy cover loading ----------------------------------------------------

func _load_visible_covers() -> void:
	if not is_instance_valid(_covers) or _entries.is_empty():
		return

	var range_pair: Vector2i = _visible_range()
	for index: int in range(range_pair.x, mini(range_pair.y + 1, _entries.size())):
		var url: String = ItchFilter.cover_url_of(_entries[index])
		if url.is_empty():
			continue
		var texture: Texture2D = _covers.request(url)
		if is_instance_valid(texture):
			set_item_icon(index, texture)
			continue
		# Several items can share a cover URL; remember all of them.
		if not _pending.has(url):
			_pending[url] = PackedInt32Array()
		var waiting: PackedInt32Array = _pending[url]
		if not waiting.has(index):
			waiting.append(index)
			_pending[url] = waiting


## First and last item index currently on screen, widened by PREFETCH_ROWS
## worth of items. Falls back to a generous window if the item rects are not
## available yet (before the first layout pass).
func _visible_range() -> Vector2i:
	var count: int = _entries.size()
	if count == 0:
		return Vector2i(0, -1)

	var scrollbar: VScrollBar = get_v_scroll_bar()
	if not is_instance_valid(scrollbar) or size.y <= 0.0:
		return Vector2i(0, mini(count - 1, FALLBACK_WINDOW))

	var top: float = scrollbar.value
	var bottom: float = top + size.y

	var first: int = -1
	var last: int = -1
	for index: int in count:
		var rect: Rect2 = get_item_rect(index)
		if rect.size == Vector2.ZERO:
			continue
		if rect.position.y + rect.size.y >= top and rect.position.y <= bottom:
			if first < 0:
				first = index
			last = index
		elif last >= 0:
			break

	if first < 0:
		return Vector2i(0, mini(count - 1, FALLBACK_WINDOW))

	# Prefetch a couple of rows either side; column count is unknown here, so
	# approximate a row's worth of items from the tile width.
	var per_row: int = maxi(1, int(size.x / maxf(1.0, float(fixed_column_width))))
	var buffer: int = PREFETCH_ROWS * per_row
	return Vector2i(maxi(0, first - buffer), mini(count - 1, last + buffer))


func _on_cover_ready(url: String, texture: Texture2D) -> void:
	if not _pending.has(url):
		return
	for index: int in _pending[url] as PackedInt32Array:
		if index < item_count:
			set_item_icon(index, texture)
	_pending.erase(url)
