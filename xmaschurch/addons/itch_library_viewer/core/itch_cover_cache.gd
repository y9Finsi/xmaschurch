@tool
extends Node
## Cover art: memory cache -> disk cache -> network, in that order.
##
## Covers are only requested for the rows the user can actually see, and the
## pending queue is dropped whenever the filter changes, so scrolling past a
## few hundred items never leaves a backlog of useless requests in flight.

const ItchConst = preload("res://addons/itch_library_viewer/core/itch_const.gd")
const ItchPaths = preload("res://addons/itch_library_viewer/core/itch_paths.gd")
const ItchHttpQueue = preload("res://addons/itch_library_viewer/core/itch_http_queue.gd")
const ItchSettings = preload("res://addons/itch_library_viewer/core/itch_settings.gd")

signal cover_ready(url: String, texture: Texture2D)
## Full-resolution counterpart, for the detail panel.
signal full_cover_ready(url: String, texture: Texture2D)

## Bounds VRAM. Covers are downscaled to the current thumbnail size before
## caching, so the worst case is this many tiles at the largest preset.
const MAX_MEMORY_ENTRIES: int = 200

## Queue priorities. The detail panel's cover is what the user is looking at,
## so it jumps any backlog of grid tiles.
const GRID_PRIORITY: int = 0
const DETAIL_PRIORITY: int = 5

var _queue: ItchHttpQueue = null
var _settings: ItchSettings = null

var _memory: Dictionary = {}
## Insertion order for the LRU eviction, oldest first.
var _memory_order: Array[String] = []
var _in_flight: Dictionary = {}
var _placeholder: Texture2D = null
## Single-slot cache for the detail panel's full-resolution cover. Only one is
## ever resident, so showing a sharp image in a resizable sidebar costs ~1 MB
## rather than multiplying the grid's memory budget.
var _full_url: String = ""
var _full_texture: Texture2D = null
## URLs whose bytes we cannot decode (an actual animated GIF, say). Without
## this, every pass over the visible range would re-download them forever,
## because nothing ever lands in the memory cache.
var _undecodable: Dictionary = {}
## Full-resolution fetches currently in flight, keyed by URL.
var _full_in_flight: Dictionary = {}


func configure(queue: ItchHttpQueue, settings: ItchSettings) -> void:
	_queue = queue
	_settings = settings


## Returns the texture immediately if it is already in memory, otherwise null
## and a `cover_ready` signal later. Callers show the placeholder meanwhile.
func request(url: String) -> Texture2D:
	if url.is_empty() or _undecodable.has(url):
		return get_placeholder()
	if _memory.has(url):
		_touch(url)
		return _memory[url]
	if _in_flight.has(url):
		return null

	_load(url)
	# A cover already on disk resolves without ever suspending, so by now it may
	# be in memory. Returning it here is what lets a fully cached library paint
	# its art on the first pass rather than one debounce later.
	return _memory.get(url, null)


## The neutral tile shown while a cover loads or when a game has none.
func get_placeholder() -> Texture2D:
	if not is_instance_valid(_placeholder):
		var path: String = "res://addons/itch_library_viewer/icons/cover_placeholder.svg"
		if ResourceLoader.exists(path):
			_placeholder = load(path) as Texture2D
	return _placeholder


## Drops everything still queued. Called when the visible set changes so a
## scroll-away does not keep fetching covers nobody is looking at.
func cancel_pending() -> void:
	if is_instance_valid(_queue):
		# Immediate: the caller is not mid-enqueue, and a deferred finish that
		# gets dropped would strand every waiting coroutine.
		_queue.cancel_all(true)
	_in_flight.clear()


func clear_memory() -> void:
	_memory.clear()
	_memory_order.clear()


## Full-resolution cover for the detail panel, whose width follows the sidebar
## and can exceed a grid tile several times over. Returns the texture if it is
## already resident, otherwise null plus a `full_cover_ready` signal later.
func request_full(url: String) -> Texture2D:
	if url.is_empty() or _undecodable.has(url):
		return get_placeholder()
	if url == _full_url and is_instance_valid(_full_texture):
		return _full_texture

	# Resolved synchronously when the bytes are already on disk. Doing it inside
	# a coroutine would emit `full_cover_ready` before this function returns, and
	# the caller would then overwrite the good texture with the null it got back.
	var texture: Texture2D = _from_disk(url, false)
	if is_instance_valid(texture):
		_full_url = url
		_full_texture = texture
		return texture

	# Guard against re-entry: selecting the same item repeatedly, or any caller
	# that runs more than once before the fetch lands, would otherwise spawn a
	# duplicate network request every single time.
	if not _undecodable.has(url) and not _full_in_flight.has(url):
		_full_in_flight[url] = true
		_fetch_full(url)
	return null


func _fetch_full(url: String) -> void:
	var texture: Texture2D = await _fetch(url, DETAIL_PRIORITY, false)
	if not is_instance_valid(self):
		return
	_full_in_flight.erase(url)
	if not is_instance_valid(texture):
		return
	_full_url = url
	_full_texture = texture
	full_cover_ready.emit(url, texture)


## Resolves one grid cover and announces the outcome, whatever it is: an item
## that can never get real art still gets the placeholder rather than being left
## waiting forever.
func _load(url: String) -> void:
	_in_flight[url] = true

	var texture: Texture2D = _from_disk(url, true)
	if not is_instance_valid(texture) and not _undecodable.has(url):
		texture = await _fetch(url, GRID_PRIORITY, true)
		if not is_instance_valid(self):
			return

	_in_flight.erase(url)
	if is_instance_valid(texture):
		_store(url, texture)
		cover_ready.emit(url, texture)
	else:
		cover_ready.emit(url, get_placeholder())


## Decodes the cached copy of `url`, or null if there isn't a usable one.
##
## A file that fails to decode is one of two things. If we have no decoder for
## the format, re-downloading would hand us the same bytes, so it is recorded as
## undecodable and never fetched again. Otherwise it is a truncated or corrupt
## copy, which is deleted so the next request gets a fresh one.
func _from_disk(url: String, downscale: bool) -> Texture2D:
	var path: String = ItchPaths.cover_path(url)
	if not FileAccess.file_exists(path):
		return null

	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
	var texture: Texture2D = _decode(bytes, downscale)
	if is_instance_valid(texture):
		return texture

	if _sniff(bytes).is_empty():
		_undecodable[url] = true
	else:
		DirAccess.remove_absolute(path)
	return null


## Downloads `url`, caches the bytes, and returns the decoded texture. Returns
## null if the request failed or the bytes turned out to be undecodable — in
## which case the URL is recorded so it is not fetched again.
func _fetch(url: String, priority: int, downscale: bool) -> Texture2D:
	if not is_instance_valid(_queue):
		return null

	var task: RefCounted = _queue.enqueue(url, PackedStringArray(), "", priority)
	await task.finished
	if not is_instance_valid(self) or not task.is_ok():
		return null

	var texture: Texture2D = _decode(task.body, downscale)
	if not is_instance_valid(texture):
		_undecodable[url] = true
		return null

	ItchPaths.ensure_dirs()
	var file: FileAccess = FileAccess.open(ItchPaths.cover_path(url), FileAccess.WRITE)
	if file != null:
		file.store_buffer(task.body)
		file.close()
	return texture


## Decodes a cover, choosing the decoder from the bytes rather than the URL.
##
## itch.io's cover URLs routinely disagree with their contents — most `.gif`
## URLs serve PNG data, and some `.jpg` URLs do too. Dispatching on the file
## extension therefore picks the wrong decoder, and while a try-them-all
## fallback recovers, each failed attempt prints an engine-level error into the
## Output dock. Sniffing the magic bytes is both correct and silent.
func _decode(bytes: PackedByteArray, downscale: bool) -> Texture2D:
	var format: String = _sniff(bytes)
	if format.is_empty():
		return null

	var image: Image = Image.new()
	var err: Error = FAILED
	match format:
		"png":
			err = image.load_png_from_buffer(bytes)
		"jpg":
			err = image.load_jpg_from_buffer(bytes)
		"webp":
			err = image.load_webp_from_buffer(bytes)

	if err != OK or image.is_empty():
		return null

	if downscale:
		_downscale(image)
	return ImageTexture.create_from_image(image)


## Identifies an image format from its leading bytes. Returns "" for anything
## Godot's core has no decoder for, animated GIF being the one that shows up in
## practice.
static func _sniff(bytes: PackedByteArray) -> String:
	if bytes.size() < 12:
		return ""
	if bytes[0] == 0x89 and bytes[1] == 0x50 and bytes[2] == 0x4E and bytes[3] == 0x47:
		return "png"
	if bytes[0] == 0xFF and bytes[1] == 0xD8 and bytes[2] == 0xFF:
		return "jpg"
	if bytes[0] == 0x52 and bytes[1] == 0x49 and bytes[2] == 0x46 and bytes[3] == 0x46 \
			and bytes[8] == 0x57 and bytes[9] == 0x45 and bytes[10] == 0x42 and bytes[11] == 0x50:
		return "webp"
	return ""


## itch.io covers are 630px wide; keeping them at full size in memory would
## cost far more VRAM than the grid can ever show.
func _downscale(image: Image) -> void:
	var logical: int = _settings.get_thumbnail_size() if is_instance_valid(_settings) else 128
	var target: int = int(round(logical * ItchConst.editor_scale())) * 2
	if image.get_width() <= target:
		return
	var height: int = maxi(1, int(round(float(image.get_height()) * float(target) / float(image.get_width()))))
	image.resize(target, height, Image.INTERPOLATE_BILINEAR)


func _store(url: String, texture: Texture2D) -> void:
	_memory[url] = texture
	_touch(url)
	while _memory_order.size() > MAX_MEMORY_ENTRIES:
		var oldest: String = _memory_order.pop_front()
		_memory.erase(oldest)


func _touch(url: String) -> void:
	_memory_order.erase(url)
	_memory_order.append(url)
