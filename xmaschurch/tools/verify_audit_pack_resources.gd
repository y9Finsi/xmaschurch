extends SceneTree
## Run under --main-pack <Windows PCK> from a directory without source files.
## This proves content closure/loadability under Dummy, not executable debug
## behavior, import from a cold checkout, or visual parity.
const ROOTS := [
	"res://main.tscn",
	"res://scenes/events/day_01/day1_world_chunk.tscn",
	"res://scenes/events/day_01/yard_art/day1_yard_art.tscn",
	"res://scenes/yard/sauna_world_chunk.tscn",
	"res://scenes/dreams/dream_0.tscn",
	"res://scenes/dreams/dream_1.tscn",
	"res://scenes/dreams/dream_2.tscn",
	"res://scenes/dreams/dream_3.tscn",
	"res://scenes/ui/ending_screen.tscn",
	"res://scenes/environment/static_world/chapel_dressing_baked.tscn",
	"res://scenes/environment/static_world/winter_yard_baked.tscn",
	"res://scenes/dreams/dream_0/forest_clearing.tscn",
	"res://scenes/dreams/red_room_authored.tscn",
	"res://scenes/church/roof_route.tscn",
	"res://scenes/events/day_02/sauna_open_window.tscn",
	"res://scenes/yard/sauna.tscn",
	"res://data/confessions/day1_01_oldwoman.tres",
	"res://data/confessions/day1_02_man.tres",
	"res://data/confessions/day1_03_boy.tres",
	"res://data/confessions/day1_06_silent.tres",
]

var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _require(condition: bool, label: String) -> void:
	if not condition:
		push_error(label)
		_failures += 1


func _run() -> void:
	_require(not FileAccess.file_exists("res://tools/verify_audit_pack_resources.gd"), "Source checkout visible; proof must load from the pack alone")
	_require(FileAccess.file_exists("res://project.binary"), "Missing packed project")
	var pending := PackedStringArray(ROOTS)
	var visited := {}
	var edges := 0
	var loaded := 0
	while not pending.is_empty():
		var file := pending[pending.size() - 1]
		pending.resize(pending.size() - 1)
		if visited.has(file):
			continue
		visited[file] = true
		if not ResourceLoader.exists(file):
			_require(false, "Missing packed dependency: " + file)
			continue
		for dependency in ResourceLoader.get_dependencies(file):
			edges += 1
			var candidate := ""
			for part: String in dependency.split("::"):
				if part.begins_with("res://"):
					candidate = part
			if candidate.is_empty() and dependency.begins_with("uid://"):
				var uid := ResourceUID.text_to_id(dependency.get_slice("::", 0))
				if ResourceUID.has_id(uid):
					candidate = ResourceUID.get_id_path(uid)
			if not candidate.is_empty():
				pending.append(candidate)
			else:
				_require(false, "Unresolved dependency from " + file + ": " + dependency)
	for file: String in ROOTS:
		var resource := ResourceLoader.load(file)
		_require(resource != null, "Failed to load packed resource: " + file)
		if resource != null:
			loaded += 1
	# Optional manifest is external to the checkout; useful when deciding
	# which newly referenced working-tree resources still need tracking.
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		var manifest := FileAccess.open(args[0], FileAccess.WRITE) if args.size() == 1 and args[0].begins_with("/tmp/") else null
		_require(manifest != null, "Dependency manifest must be a writable /tmp path")
		if manifest != null:
			var paths := PackedStringArray(visited.keys())
			paths.sort()
			manifest.store_string("\n".join(paths) + "\n")
	print("PACK_RESOURCE_RESULT unique_resources=", visited.size(), " edges=", edges, " roots_loaded=", loaded, " failures=", _failures, " debug_host=", OS.is_debug_build())
	quit(int(_failures > 0))
