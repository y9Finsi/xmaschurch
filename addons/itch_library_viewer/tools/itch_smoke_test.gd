@tool
extends SceneTree
## End-to-end smoke test, runnable without the editor UI.
##
##   godot --headless --path . --script res://addons/itch_library_viewer/tools/itch_smoke_test.gd
##
## The offline checks (filter semantics, ZIP path-traversal safety) always run.
## The network checks run only when ITCH_API_KEY is set in the environment, so
## the test is useful in CI and useful against the real API, without needing a
## key to be meaningful.
##
## This deliberately touches no EditorInterface or EditorSettings — being able
## to run it at all is why the core layer has no editor dependencies.

const ItchConst = preload("res://addons/itch_library_viewer/core/itch_const.gd")
const ItchPaths = preload("res://addons/itch_library_viewer/core/itch_paths.gd")
const ItchFilter = preload("res://addons/itch_library_viewer/core/itch_library_filter.gd")
const ItchZipExtractor = preload("res://addons/itch_library_viewer/core/itch_zip_extractor.gd")
const ItchCoverCache = preload("res://addons/itch_library_viewer/core/itch_cover_cache.gd")
const ItchHttpQueue = preload("res://addons/itch_library_viewer/core/itch_http_queue.gd")
const ItchApiResult = preload("res://addons/itch_library_viewer/core/itch_api_result.gd")
const ItchDownloadJob = preload("res://addons/itch_library_viewer/core/itch_download_job.gd")

const SERVICES_SCENE: PackedScene = preload("res://addons/itch_library_viewer/core/itch_services.tscn")
const MAIN_PANEL_SCENE: PackedScene = preload("res://addons/itch_library_viewer/ui/itch_main_panel.tscn")
const TOOLBAR_SCENE: PackedScene = preload("res://addons/itch_library_viewer/ui/itch_toolbar.tscn")
const DETAIL_SCENE: PackedScene = preload("res://addons/itch_library_viewer/ui/itch_detail_panel.tscn")
const UPLOAD_ROW_SCENE: PackedScene = preload("res://addons/itch_library_viewer/ui/itch_upload_row.tscn")
const EXTRACT_DIALOG_SCENE: PackedScene = preload("res://addons/itch_library_viewer/ui/itch_extract_dialog.tscn")

var _passed: int = 0
var _failed: int = 0


func _initialize() -> void:
	_run()


func _run() -> void:
	print("=== itch_library_viewer smoke test ===\n")

	# The SceneTree root is not "inside the tree" during _initialize(), so any
	# node added before this point never receives _enter_tree/_ready — leaving
	# every service null and making the UI checks pass without testing anything.
	await process_frame

	_test_filter()
	_test_zip_safety()
	await _test_extraction()
	_test_covers()
	await _test_shutdown()
	await _test_ui_wiring()

	if OS.get_environment("ITCH_API_KEY").strip_edges().is_empty():
		print("\n[skip] ITCH_API_KEY not set — skipping network checks.")
	else:
		await _test_network()

	# queue_free() is deferred; without a couple of frames the engine reports
	# leaked instances at exit purely because we quit too early.
	await process_frame
	await process_frame

	print("\n=== %d passed, %d failed ===" % [_passed, _failed])
	quit(1 if _failed > 0 else 0)


# --- Assertions ------------------------------------------------------------

func _check(label: String, condition: bool, detail: String = "") -> void:
	if condition:
		_passed += 1
		print("  PASS  %s" % label)
	else:
		_failed += 1
		print("  FAIL  %s%s" % [label, ("  (%s)" % detail) if not detail.is_empty() else ""])


# --- Offline: filter -------------------------------------------------------

func _make_entry(id: int, title: String, author: String, classification: String,
		short_text: String = "", traits: Array = []) -> Dictionary:
	return {
		"id": id,
		"game_id": id * 10,
		"created_at": "2024-01-%02d 00:00:00" % (id + 1),
		"game": {
			"id": id * 10,
			"title": title,
			"classification": classification,
			"short_text": short_text,
			"traits": traits,
			"user": {"display_name": author, "username": author.to_lower()},
		},
	}


func _test_filter() -> void:
	print("[filter]")
	var entries: Array[Dictionary] = [
		_make_entry(1, "Pixel Tiles Pack", "Alice", "assets", "Top-down tiles"),
		_make_entry(2, "Space Shooter", "Bob", "game", "Arcade blaster", ["p_windows"]),
		_make_entry(3, "Ambient Pixel Sounds", "Carol", "assets", "Loops and stings"),
		_make_entry(4, "Tilemap Editor", "Alice", "tool", "", ["p_linux"]),
	]

	var all: Array[Dictionary] = ItchFilter.apply(entries, "", ItchFilter.ANY_CLASSIFICATION, [], ItchFilter.SortMode.TITLE)
	_check("no filter returns everything", all.size() == 4, "got %d" % all.size())

	var assets: Array[Dictionary] = ItchFilter.apply(entries, "", "assets", [], ItchFilter.SortMode.TITLE)
	_check("classification filter", assets.size() == 2, "got %d" % assets.size())

	# AND semantics: both tokens must match, and they may match different fields.
	var and_hit: Array[Dictionary] = ItchFilter.apply(entries, "pixel tiles", ItchFilter.ANY_CLASSIFICATION, [], ItchFilter.SortMode.TITLE)
	_check("multi-token search is AND", and_hit.size() == 1 and ItchFilter.title_of(and_hit[0]) == "Pixel Tiles Pack",
		"got %d" % and_hit.size())

	var author_hit: Array[Dictionary] = ItchFilter.apply(entries, "alice", ItchFilter.ANY_CLASSIFICATION, [], ItchFilter.SortMode.TITLE)
	_check("search matches author", author_hit.size() == 2, "got %d" % author_hit.size())

	var body_hit: Array[Dictionary] = ItchFilter.apply(entries, "arcade", ItchFilter.ANY_CLASSIFICATION, [], ItchFilter.SortMode.TITLE)
	_check("search matches short_text", body_hit.size() == 1, "got %d" % body_hit.size())

	var no_hit: Array[Dictionary] = ItchFilter.apply(entries, "pixel nonexistent", ItchFilter.ANY_CLASSIFICATION, [], ItchFilter.SortMode.TITLE)
	_check("unmatched token excludes", no_hit.is_empty(), "got %d" % no_hit.size())

	var platform_hit: Array[Dictionary] = ItchFilter.apply(entries, "", ItchFilter.ANY_CLASSIFICATION, ["p_windows"], ItchFilter.SortMode.TITLE)
	_check("platform filter", platform_hit.size() == 1, "got %d" % platform_hit.size())

	# The regression that matters: asset packs carry no traits, so an empty
	# platform list must never hide them.
	var no_platform_filter: Array[Dictionary] = ItchFilter.apply(entries, "", "assets", [], ItchFilter.SortMode.TITLE)
	_check("empty platform list keeps trait-less entries", no_platform_filter.size() == 2)

	var sorted: Array[Dictionary] = ItchFilter.apply(entries, "", ItchFilter.ANY_CLASSIFICATION, [], ItchFilter.SortMode.TITLE)
	_check("title sort", ItchFilter.title_of(sorted[0]) == "Ambient Pixel Sounds", ItchFilter.title_of(sorted[0]))

	var recent: Array[Dictionary] = ItchFilter.apply(entries, "", ItchFilter.ANY_CLASSIFICATION, [], ItchFilter.SortMode.RECENTLY_ADDED)
	_check("recently-added sort", ItchFilter.download_key_id_of(recent[0]) == 4, "got id %d" % ItchFilter.download_key_id_of(recent[0]))

	var counts: Dictionary = ItchFilter.count_by_classification(entries)
	_check("classification counts", counts.get("assets", 0) == 2 and counts.get("game", 0) == 1)


# --- Offline: ZIP path safety ---------------------------------------------

func _test_zip_safety() -> void:
	print("\n[zip safety]")
	var target: String = "/tmp/itch_target"

	var hostile: Array[String] = [
		"../../evil.txt",
		"a/../../evil.txt",
		"../evil.txt",
		"a/b/../../../evil.txt",
		"C:/evil.txt",
	]
	for entry: String in hostile:
		_check("rejects '%s'" % entry, ItchZipExtractor.safe_destination(entry, target).is_empty())

	var benign: Dictionary = {
		"sprites/hero.png": "/tmp/itch_target/sprites/hero.png",
		"readme.txt": "/tmp/itch_target/readme.txt",
		"a/./b.txt": "/tmp/itch_target/a/b.txt",
		"/leading.txt": "/tmp/itch_target/leading.txt",
	}
	for entry: String in benign:
		var got: String = ItchZipExtractor.safe_destination(entry, target)
		_check("accepts '%s'" % entry, got == benign[entry], "got '%s'" % got)

	_check("common_root finds shared folder",
		ItchZipExtractor.common_root(PackedStringArray(["pack/a.png", "pack/b/c.png"])) == "pack")
	_check("common_root empty when roots differ",
		ItchZipExtractor.common_root(PackedStringArray(["pack/a.png", "other/b.png"])).is_empty())
	_check("common_root empty for top-level files",
		ItchZipExtractor.common_root(PackedStringArray(["a.png", "pack/b.png"])).is_empty())


# --- Offline: real extraction against an adversarial archive ---------------

func _test_extraction() -> void:
	print("\n[extraction]")
	var work: String = OS.get_cache_dir().path_join("itch_smoke")
	var target: String = work.path_join("out")
	var sentinel: String = work.path_join("evil.txt")
	# Start from nothing: leftovers from an interrupted run would be skipped by
	# the SKIP_EXISTING policy and make the extraction counts look wrong.
	ItchPaths.remove_dir_recursive(work)
	DirAccess.make_dir_recursive_absolute(target)

	var zip_path: String = work.path_join("adversarial.zip")
	var packer: ZIPPacker = ZIPPacker.new()
	if packer.open(zip_path) != OK:
		_check("built test archive", false, "ZIPPacker.open failed")
		return
	for entry: Array in [
		["pack/sprites/hero.png", "hero"],
		["pack/readme.txt", "readme"],
		["../evil.txt", "pwned"],
		["__MACOSX/pack/._hero.png", "junk"],
	]:
		packer.start_file(entry[0])
		packer.write_file(str(entry[1]).to_utf8_buffer())
		packer.close_file()
	packer.close()

	var extractor: ItchZipExtractor = ItchZipExtractor.new()
	root.add_child(extractor)

	var info: Dictionary = extractor.inspect(zip_path)
	_check("inspect succeeds", bool(info.get("ok", false)))
	_check("inspect skips junk entries", int(info.get("count", 0)) == 3, "got %d" % int(info.get("count", 0)))

	extractor.extract(zip_path, target, "", ItchZipExtractor.ConflictPolicy.SKIP_EXISTING)
	var summary: Dictionary = await extractor.finished

	_check("extracted the safe entries", int(summary.get("extracted", 0)) == 2, "got %d" % int(summary.get("extracted", 0)))
	_check("rejected the traversal entry", (summary.get("rejected", []) as Array).size() == 1,
		str(summary.get("rejected", [])))
	_check("wrote nothing outside the target", not FileAccess.file_exists(sentinel))
	_check("wrote the nested file", FileAccess.file_exists(target.path_join("pack/sprites/hero.png")))

	# Re-extract with strip_root to confirm the wrapper folder is removed.
	var target2: String = work.path_join("out_stripped")
	DirAccess.make_dir_recursive_absolute(target2)
	extractor.extract(zip_path, target2, "pack", ItchZipExtractor.ConflictPolicy.SKIP_EXISTING)
	var summary2: Dictionary = await extractor.finished
	_check("strip_root removes the wrapper folder",
		FileAccess.file_exists(target2.path_join("sprites/hero.png")), str(summary2))

	# A file that is not an archive must fail cleanly, with no engine error from
	# closing a reader that never opened.
	var not_a_zip: String = work.path_join("not_a_zip.bin")
	var junk: FileAccess = FileAccess.open(not_a_zip, FileAccess.WRITE)
	junk.store_string("this is not a zip")
	junk.close()
	# Connected before the call, because a pre-flight failure is reported
	# synchronously — exactly how the extract dialog wires it up.
	var failure: Array = []
	extractor.failed.connect(func(message: String) -> void: failure.append(message), CONNECT_ONE_SHOT)
	extractor.extract(not_a_zip, target, "", ItchZipExtractor.ConflictPolicy.SKIP_EXISTING)
	_check("a non-archive fails with a readable message",
		failure.size() == 1 and str(failure[0]).contains("ZIP"), str(failure))
	_check("a failed open leaves nothing running", not extractor.is_running())

	extractor.queue_free()
	ItchPaths.remove_dir_recursive(work)


func _solid_texture(width: int, height: int) -> Texture2D:
	var image: Image = Image.create(width, height, false, Image.FORMAT_RGBA8)
	image.fill(Color.CORNFLOWER_BLUE)
	return ImageTexture.create_from_image(image)


# --- Covers ----------------------------------------------------------------

func _test_covers() -> void:
	print("\n[covers]")

	var png: PackedByteArray = PackedByteArray([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0, 0, 0, 0])
	var jpg: PackedByteArray = PackedByteArray([0xFF, 0xD8, 0xFF, 0xE0, 0, 0, 0, 0, 0, 0, 0, 0])
	var webp: PackedByteArray = PackedByteArray([0x52, 0x49, 0x46, 0x46, 0, 0, 0, 0, 0x57, 0x45, 0x42, 0x50])
	var gif: PackedByteArray = PackedByteArray([0x47, 0x49, 0x46, 0x38, 0x39, 0x61, 0, 0, 0, 0, 0, 0])

	_check("sniffs PNG", ItchCoverCache._sniff(png) == "png")
	_check("sniffs JPEG", ItchCoverCache._sniff(jpg) == "jpg")
	_check("sniffs WebP", ItchCoverCache._sniff(webp) == "webp")
	# itch.io serves PNG data from .gif URLs, so the bytes must win over the
	# extension; a genuine GIF has no core decoder and must report unknown.
	_check("reports GIF as undecodable", ItchCoverCache._sniff(gif).is_empty())
	_check("handles a truncated buffer", ItchCoverCache._sniff(PackedByteArray([0x89, 0x50])).is_empty())

	# A cover already on disk must come back from request() straight away,
	# otherwise a fully cached library still paints placeholders on first show.
	var cache: ItchCoverCache = ItchCoverCache.new()
	root.add_child(cache)
	var url: String = "https://example.invalid/smoke_cover.png"
	var cover_file: String = ItchPaths.cover_path(url)
	ItchPaths.ensure_dirs()
	var bytes: PackedByteArray = _solid_texture(315, 250).get_image().save_png_to_buffer()
	var out: FileAccess = FileAccess.open(cover_file, FileAccess.WRITE)
	out.store_buffer(bytes)
	out.close()
	_check("a cached cover resolves synchronously", is_instance_valid(cache.request(url)))
	_check("a cover with no cached copy does not", cache.request("https://example.invalid/absent.png") == null)
	DirAccess.remove_absolute(cover_file)
	cache.queue_free()

	_check("preset: exact match", ItchConst.nearest_thumbnail_preset(128) == 128)
	_check("preset: snaps upward", ItchConst.nearest_thumbnail_preset(180) == 192)
	_check("preset: clamps a large custom value", ItchConst.nearest_thumbnail_preset(256) == 192)
	_check("preset: clamps a small custom value", ItchConst.nearest_thumbnail_preset(64) == 96)


## Reproduces the detail panel's nesting: panel -> store -> client -> ticket.
## Each level awaits the one below, so a ticket that is dropped without
## emitting releases every function state in the chain and each waiter reports
## "Object was deleted while awaiting a callback".
class ChainWaiter extends Node:
	var resolved: bool = false
	var depth_reached: int = 0

	func outer(queue: Node, url: String) -> void:
		var result: Variant = await middle(queue, url)
		depth_reached = 3
		resolved = result != null

	func middle(queue: Node, url: String) -> Variant:
		return await inner(queue, url)

	func inner(queue: Node, url: String) -> Variant:
		var task: RefCounted = queue.enqueue(url)
		await task.finished
		return task


# --- Teardown --------------------------------------------------------------

func _test_shutdown() -> void:
	print("\n[teardown]")

	var queue: Node = Node.new()
	queue.set_script(ItchHttpQueue)
	queue.slot_count = 1
	root.add_child(queue)

	# More tickets than slots, so most are still queued when we shut down.
	var tasks: Array[RefCounted] = []
	for i in 5:
		tasks.append(queue.enqueue("https://example.invalid/%d.png" % i))

	queue.shutdown()

	# Synchronously, before anything is freed: a deferred finish here would be
	# dropped by the queue_free() that the plugin does in the same frame,
	# orphaning every coroutine sitting on `await task.finished`.
	var finished: int = 0
	for task: RefCounted in tasks:
		if task.is_done:
			finished += 1
	_check("shutdown finishes queued tickets synchronously", finished == tasks.size(),
		"%d of %d" % [finished, tasks.size()])
	_check("shutdown marks tickets cancelled", tasks[0].cancelled)
	_check("queue reports itself idle after shutdown", not queue.is_busy())

	queue.queue_free()
	await process_frame

	# The reported failure mode: a nested await chain whose queue disappears
	# underneath it. Every level must still unwind.
	var queue2: Node = Node.new()
	queue2.set_script(ItchHttpQueue)
	queue2.slot_count = 1
	root.add_child(queue2)

	var chain: ChainWaiter = ChainWaiter.new()
	root.add_child(chain)
	chain.outer(queue2, "https://example.invalid/chain.png")

	# Free the queue outright while the chain is suspended on the ticket.
	queue2.free()
	await process_frame
	await process_frame

	_check("a nested await chain unwinds when its queue is freed",
		chain.depth_reached == 3, "reached depth %d" % chain.depth_reached)
	_check("the chain still received its ticket", chain.resolved)
	chain.queue_free()
	await process_frame


# --- UI wiring -------------------------------------------------------------
# Instantiating every scene and calling its entry points is what catches a
# @onready pointing at a node that was renamed or never existed — the failure
# mode a headless --editor --quit run does not reach, because these scenes are
# only built once the user opens the tab.

func _test_ui_wiring() -> void:
	print("\n[ui wiring]")
	var services: Node = SERVICES_SCENE.instantiate()
	root.add_child(services)
	_check("services resolved their child nodes",
		services.covers != null and services.settings != null and services.api_queue != null
			and services.library != null and services.downloads != null and services.extractor != null)

	var entries: Array[Dictionary] = [
		_make_entry(1, "Pixel Tiles Pack", "Alice", "assets", "Top-down tiles"),
		_make_entry(2, "Space Shooter", "Bob", "game", "Arcade blaster", ["p_windows"]),
	]

	var panel: Control = MAIN_PANEL_SCENE.instantiate()
	root.add_child(panel)
	panel.initialize(services)
	_check("main panel resolved its scene nodes",
		panel._toolbar != null and panel._grid != null and panel._detail_panel != null
			and panel._setup_panel != null and panel._status_panel != null)

	# A narrow or docked editor window must not push the layout off screen, so
	# nothing in the panel may insist on more width than it can be given.
	var widest: float = maxf(panel._toolbar.get_combined_minimum_size().x,
		maxf(panel._split.get_combined_minimum_size().x,
			panel._setup_panel.get_combined_minimum_size().x))
	_check("the panel fits a narrow editor window", widest <= 400.0, "widest minimum is %d" % widest)

	# The account page is reachable from the toolbar at any time, so it has to
	# lead back to the library rather than only forward through a reconnect.
	services.library._entries = entries
	panel._set_state(panel.State.SETUP)
	_check("the account page offers a way back once there is a library",
		panel._setup_panel._back_button.visible)
	panel._setup_panel.back_requested.emit()
	_check("going back returns to the library", panel._state == panel.State.LIBRARY,
		"state %d" % panel._state)
	services.library.clear()
	panel._set_state(panel.State.SETUP)
	_check("first run has no way back", not panel._setup_panel._back_button.visible)

	var toolbar: HFlowContainer = TOOLBAR_SCENE.instantiate()
	root.add_child(toolbar)
	toolbar.rebuild_classification_options(ItchFilter.count_by_classification(entries), "assets")
	_check("toolbar defaults to the configured classification", toolbar.get_classification() == "assets",
		toolbar.get_classification())
	toolbar.reset_filters()
	_check("reset_filters clears back to all", toolbar.get_classification() == ItchFilter.ANY_CLASSIFICATION
		and toolbar.get_query().is_empty() and toolbar.get_platforms().is_empty())

	# The panel's own grid rather than a bare ItemList, so the display
	# properties the scene sets are part of what is under test.
	var grid: ItemList = panel._grid
	grid.set_entries(entries)
	_check("grid populates", grid.item_count == 2, "got %d" % grid.item_count)
	_check("grid keeps the entry on the item", grid.get_item_metadata(0) is Dictionary)
	_check("grid tiles the covers with the title underneath",
		grid.icon_mode == ItemList.ICON_MODE_TOP and grid.max_columns == 0 and grid.same_column_width,
		"icon_mode=%d max_columns=%d" % [grid.icon_mode, grid.max_columns])

	# EditorSettings does not exist headlessly, so rather than trying to change
	# the setting, assert the invariant that holds either way: the tile always
	# matches the configured width, at itch.io's 630x500 cover aspect.
	var expected: Vector2i = grid.tile_size()
	_check("tile matches the DPI-scaled thumbnail setting", grid.fixed_icon_size == expected,
		"%s vs %s" % [grid.fixed_icon_size, expected])
	_check("tile keeps the cover aspect ratio",
		grid.fixed_icon_size.y == int(round(grid.fixed_icon_size.x * 250.0 / 315.0)), str(grid.fixed_icon_size))
	_check("tile scales with the editor UI scale",
		expected.x == int(round(services.settings.get_thumbnail_size() * ItchConst.editor_scale())))

	grid.refresh_tile_size()
	_check("refresh_tile_size keeps the items", grid.item_count == 2, "got %d" % grid.item_count)
	_check("refresh_tile_size keeps the sizing", grid.fixed_icon_size == expected)

	var detail: VBoxContainer = DETAIL_SCENE.instantiate()
	root.add_child(detail)
	detail.configure(services)
	detail.show_entry(entries[0])
	_check("detail panel shows the entry", detail._title_label.text == "Pixel Tiles Pack",
		detail._title_label.text)
	var generation_before: int = detail._generation
	detail.show_entry(entries[0])
	_check("re-selecting the same item is a no-op", detail._generation == generation_before,
		"%d -> %d" % [generation_before, detail._generation])
	detail.show_entry(entries[1])
	_check("selecting a different item still updates", detail._generation != generation_before)
	detail.show_entry(entries[0])
	detail.show_entry({})

	# The regression that prompted this: TextureRect's proportional expand modes
	# report a zero minimum height in a VBoxContainer, so the cover vanished.
	var cover: TextureRect = detail.get_node("Scroll/Content/Cover")
	cover.size.x = 300.0
	cover.set_cover(_solid_texture(315, 250))
	await process_frame

	# Resizing must not write layout synchronously; the write lands at idle.
	cover.size.x = 300.0
	cover._queue_update()
	_check("resize does not write layout synchronously",
		absf(cover.custom_minimum_size.y - 300.0 * 250.0 / 315.0) < 2.0 or cover._update_queued)
	await process_frame
	_check("cover derives a height from its width",
		cover.custom_minimum_size.y > 0.0, str(cover.custom_minimum_size))
	_check("cover keeps the image aspect ratio",
		absf(cover.custom_minimum_size.y - 300.0 * 250.0 / 315.0) < 2.0, str(cover.custom_minimum_size))
	cover.size.x = 500.0
	cover._queue_update()
	await process_frame
	await process_frame
	_check("cover height follows a wider sidebar",
		absf(cover.custom_minimum_size.y - 500.0 * 250.0 / 315.0) < 2.0, str(cover.custom_minimum_size))

	# A hostile feedback source: alternating widths, many notifications, one
	# frame. Uncapped this is the layout loop that locks the editor up, so the
	# cover must stop acting on them well before the last one.
	await process_frame
	cover.size.x = 400.0
	cover.set_cover(_solid_texture(315, 250))      # deliberate update, always runs
	cover.size.x = 500.0
	cover._apply_height()                               # second update of the frame
	for i: int in 50:
		cover.size.x = 900.0                            # must all be ignored
		cover._apply_height()
	var capped: float = 500.0 * 250.0 / 315.0
	var runaway: float = 900.0 * 250.0 / 315.0
	_check("circuit breaker caps layout updates within one frame",
		absf(cover.custom_minimum_size.y - capped) < 3.0,
		"got %.1f (expected %.1f, runaway would be %.1f)" % [cover.custom_minimum_size.y, capped, runaway])

	var row: PanelContainer = UPLOAD_ROW_SCENE.instantiate()
	root.add_child(row)
	row.setup(services, 10, 1, {"id": 99, "filename": "pack.zip", "size": 1048576, "traits": ["p_windows"]})
	_check("upload row names the file", row._name_label.text == "pack.zip", row._name_label.text)
	_check("upload row shows size and platform",
		row._meta_label.text.contains(String.humanize_size(1048576))
			and row._meta_label.text.contains("Windows"),
		row._meta_label.text)

	var dialog: ConfirmationDialog = EXTRACT_DIALOG_SCENE.instantiate()
	root.add_child(dialog)
	dialog.configure(services)
	_check("extract dialog offers both conflict policies", dialog._conflict_option.item_count == 2,
		"got %d" % dialog._conflict_option.item_count)

	# Let any coroutines started above resume and hit their guards.
	await process_frame
	await process_frame

	for node: Node in [dialog, row, detail, grid, toolbar, panel]:
		node.queue_free()
	services.shutdown()
	services.queue_free()


## Downloads the smallest upload of a real owned asset pack and unpacks it.
## This is the only check that exercises the download URL's query-parameter
## auth, the cross-host CDN redirect, md5 verification and extraction together.
func _test_download_and_extract(services: Node, entry: Dictionary, uploads: Array) -> void:
	print("\n[download + extract]")

	var smallest: Dictionary = {}
	for upload: Variant in uploads:
		if not (upload is Dictionary):
			continue
		var u: Dictionary = upload as Dictionary
		if not str(u.get("filename", "")).to_lower().ends_with(".zip"):
			continue
		if smallest.is_empty() or int(u.get("size", 0)) < int(smallest.get("size", 0)):
			smallest = u
	if smallest.is_empty():
		_check("found a zip upload to test", false)
		return

	print("        downloading %s (%s)" % [smallest.get("filename", "?"), String.humanize_size(int(smallest.get("size", 0)))])

	var job: ItchDownloadJob = services.downloads.start(
		ItchFilter.game_id_of(entry), ItchFilter.download_key_id_of(entry), smallest)
	await job.finished

	_check("download reached DONE", job.state == ItchDownloadJob.State.DONE, job.error_message)
	if job.state != ItchDownloadJob.State.DONE:
		return

	_check("file is on disk", FileAccess.file_exists(job.target_path))
	_check("no .part left behind", not FileAccess.file_exists(job.part_path))

	var on_disk: int = FileAccess.open(job.target_path, FileAccess.READ).get_length()
	_check("size matches what itch.io advertised", on_disk == int(smallest.get("size", 0)),
		"disk %d vs api %d" % [on_disk, int(smallest.get("size", 0))])
	_check("md5 matches the published checksum",
		FileAccess.get_md5(job.target_path).to_lower() == str(smallest.get("md5_hash", "")).to_lower())

	var info: Dictionary = services.extractor.inspect(job.target_path)
	_check("archive is readable", bool(info.get("ok", false)), str(info.get("message", "")))
	if not bool(info.get("ok", false)):
		return
	print("        %d entries, common root '%s'" % [int(info.get("count", 0)), info.get("common_root", "")])

	var out: String = OS.get_cache_dir().path_join("itch_smoke_extract")
	ItchPaths.remove_dir_recursive(out)
	DirAccess.make_dir_recursive_absolute(out)

	services.extractor.extract(job.target_path, out, str(info.get("common_root", "")),
		ItchZipExtractor.ConflictPolicy.SKIP_EXISTING)
	var summary: Dictionary = await services.extractor.finished

	_check("extracted every entry", int(summary.get("extracted", 0)) == int(info.get("count", 0)),
		"%d of %d" % [int(summary.get("extracted", 0)), int(info.get("count", 0))])
	_check("no unsafe entries in a real pack", (summary.get("rejected", []) as Array).is_empty())
	_check("no write errors", (summary.get("errors", []) as Array).is_empty(), str(summary.get("errors", [])))
	print("        extracted %d files to %s" % [int(summary.get("extracted", 0)), out])

	ItchPaths.remove_dir_recursive(out)


# --- Network ---------------------------------------------------------------

func _test_network() -> void:
	print("\n[network]")
	var services: Node = SERVICES_SCENE.instantiate()
	root.add_child(services)
	await _network_checks(services)
	services.shutdown()
	services.queue_free()


## The checks themselves, so every early return does not have to repeat the
## teardown its caller already owns.
func _network_checks(services: Node) -> void:
	var profile: ItchApiResult = await services.api_client.fetch_profile()
	_check("GET /profile", profile.ok, profile.message)
	if not profile.ok:
		return
	var user: Dictionary = profile.data as Dictionary
	print("        authenticated as %s (@%s)" % [user.get("display_name", "?"), user.get("username", "?")])

	var library: ItchApiResult = await services.api_client.fetch_all_owned_keys()
	_check("GET /profile/owned-keys", library.ok, library.message)
	if not library.ok:
		return

	var entries: Array[Dictionary] = []
	for entry: Variant in library.data as Array:
		if entry is Dictionary:
			entries.append(entry)
	print("        %d owned keys" % entries.size())

	var counts: Dictionary = ItchFilter.count_by_classification(entries)
	for id: String in counts:
		print("          %-16s %d" % [ItchConst.classification_name(id), counts[id]])

	_check("library is non-empty", not entries.is_empty())
	if entries.is_empty():
		return

	# Prefer an asset pack, since that is the use case being built for.
	var probe: Dictionary = entries[0]
	for entry: Dictionary in entries:
		if ItchFilter.classification_of(entry) == "assets":
			probe = entry
			break

	print("        probing uploads for '%s'" % ItchFilter.title_of(probe))
	var uploads: ItchApiResult = await services.api_client.fetch_uploads(
		ItchFilter.game_id_of(probe), ItchFilter.download_key_id_of(probe))
	_check("GET /games/:id/uploads", uploads.ok, uploads.message)
	if uploads.ok:
		var list: Array = uploads.data as Array
		_check("uploads list is non-empty", not list.is_empty())
		for upload: Variant in list:
			if upload is Dictionary:
				var u: Dictionary = upload as Dictionary
				print("          %s  %s  md5=%s" % [
					u.get("filename", "?"),
					String.humanize_size(int(u.get("size", 0))),
					"yes" if not str(u.get("md5_hash", "")).is_empty() else "no",
				])

		if OS.get_environment("ITCH_SMOKE_DOWNLOAD").strip_edges().is_empty():
			print("\n[skip] ITCH_SMOKE_DOWNLOAD not set — skipping the real download/extract.")
		else:
			await _test_download_and_extract(services, probe, list)
