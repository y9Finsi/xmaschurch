@tool
extends "res://addons/sprite_rig/rig/scene_isolation.gd"
## Runtime world assembly; editor isolation remains inherited. The untouched
## cold-world tree is sufficient for the intro and all shared navigation.

signal shared_yard_mounted

const WorldStream := preload("res://scripts/world_scene_stream.gd")
const AXE_AND_STUMP := ^"Двор/Сруб/Топор и пень"
const SAUNA_ENTRANCE := ^"Двор/Сруб/Крыльцо/Вход в баню"
const SAUNA_PREPARE_DISTANCE_SQUARED := 64.0
var _sauna_loading := false
var _shared_yard_art: Node3D


func _enter_tree() -> void:
	if Engine.is_editor_hint():
		return
	# Run before the original day scripts enter the tree and cache their
	# siblings. The normal handoff already prepared the chunk off-thread.
	_mount_story_chunk()
	if WorldStream.SAUNA in WorldStream.required_for(scene_file_path, GameState.day):
		_mount_required_sauna()
	if not GameState.state_changed.is_connected(_on_world_period_changed):
		GameState.state_changed.connect(_on_world_period_changed)


func _exit_tree() -> void:
	if not Engine.is_editor_hint() and GameState.state_changed.is_connected(_on_world_period_changed):
		GameState.state_changed.disconnect(_on_world_period_changed)


func _on_world_period_changed() -> void:
	_sync_old_axe()
	# Debug jumps may bypass the covered arrival. Don't reload an active yard
	# while the Day 3 or family route has temporarily borrowed it.
	var required := WorldStream.required_for(scene_file_path, GameState.day)
	if (WorldStream.SHARED_YARD in required and not is_instance_valid(_shared_yard_art)) \
			or (WorldStream.DAY_ONE in required and get_node_or_null(WorldStream.DAY_ONE_NODE) is InstancePlaceholder):
		_mount_story_chunk.call_deferred()
	if is_instance_valid(_shared_yard_art) and _shared_yard_art.get_parent() == get_node_or_null(WorldStream.SHARED_YARD_HOME):
		_shared_yard_art.visible = GameState.day == 1


func _ready() -> void:
	super._ready()
	if not Engine.is_editor_hint():
		_sync_old_axe()
		_warm_sauna_on_approach.call_deferred()


func _sync_old_axe() -> void:
	var axe := get_node_or_null(AXE_AND_STUMP) as Node3D
	if axe != null:
		axe.visible = GameState.day not in [1, 3] and not (
			GameState.day == 4 and GameState.snow_road_choice == GameState.SnowRoadChoice.FAMILY)


func _mount_story_chunk() -> void:
	var required := WorldStream.required_for(scene_file_path, GameState.day)
	if WorldStream.SHARED_YARD in required and not is_instance_valid(_shared_yard_art):
		var yard := _take_story_piece(WorldStream.SHARED_YARD)
		if not WorldStream.mount_shared_yard(self, yard, GameState.day == 1):
			push_error("[World stream] Required shared yard could not be attached.")
			return
		_shared_yard_art = yard
		shared_yard_mounted.emit()
	if WorldStream.DAY_ONE not in required:
		return
	var slot := get_node_or_null(WorldStream.DAY_ONE_NODE) as InstancePlaceholder
	if slot == null:
		return
	if not WorldStream.mount_day_one(self, slot, _take_story_piece(WorldStream.DAY_ONE)):
		push_error("[World stream] Required Day 1 art could not be attached.")


func _take_story_piece(path: String) -> Node3D:
	var piece: Node3D = SceneHandoff.take_prepared_world_chunk(path)
	if piece != null:
		return piece
	# Direct F6 / in-world debug only; normal arrivals collect their packs
	# under the shared transition cover before mounting either controller.
	var packed := ResourceLoader.load(path, "PackedScene") as PackedScene
	return packed.instantiate() as Node3D if packed != null else null


func sauna_is_ready() -> bool:
	return not _sauna_loading and get_node_or_null(WorldStream.SAUNA_NODE) is Node3D


func _warm_sauna_on_approach() -> void:
	var tree := get_tree()
	await tree.process_frame
	if tree.current_scene != self or sauna_is_ready():
		return
	if SceneHandoff.covering(scene_file_path) and not await SceneHandoff.wait_until_revealed(self):
		return
	var player := get_node_or_null(^"Игрок") as Node3D
	var entrance := get_node_or_null(SAUNA_ENTRANCE) as Node3D
	while tree.current_scene == self and not sauna_is_ready() and is_instance_valid(player) and is_instance_valid(entrance):
		# Day 2 is prepared under its handoff. On other days, don't pay to
		# build the bath unless a player actually nears the entrance.
		if not SceneHandoff.busy and player.global_position.distance_squared_to(entrance.global_position) <= SAUNA_PREPARE_DISTANCE_SQUARED:
			if await ensure_sauna_ready():
				return
		await tree.create_timer(.6, false).timeout


func _mount_required_sauna() -> void:
	var slot := get_node_or_null(WorldStream.SAUNA_NODE) as InstancePlaceholder
	if slot == null:
		return
	var piece: Node3D = SceneHandoff.take_prepared_world_chunk(WorldStream.SAUNA)
	if piece == null:
		# Direct F6 only. Normal DAY2 arrivals already prepared the chunk
		# under the common cover, so the authored controller sees the room.
		var packed := ResourceLoader.load(WorldStream.SAUNA, "PackedScene") as PackedScene
		if packed != null:
			piece = packed.instantiate() as Node3D
	if not WorldStream.mount_sauna(slot, piece):
		push_error("[World stream] Required Day 2 sauna could not be attached.")


func ensure_sauna_ready() -> bool:
	var tree := get_tree()
	if _sauna_loading:
		while _sauna_loading and tree.current_scene == self and not SceneHandoff.busy:
			await tree.process_frame
		return sauna_is_ready() and tree.current_scene == self
	if sauna_is_ready():
		return true
	if get_node_or_null(WorldStream.SAUNA_NODE) as InstancePlaceholder == null:
		return false
	_sauna_loading = true
	var packed: PackedScene = await SceneHandoff.load_local_world_pack(WorldStream.SAUNA, self)
	var ready := false
	if packed != null and packed.can_instantiate() and tree.current_scene == self:
		# One complete batch on its own frame; do not expose partial geometry.
		await tree.process_frame
		if tree.current_scene == self and not SceneHandoff.busy:
			var slot := get_node_or_null(WorldStream.SAUNA_NODE) as InstancePlaceholder
			if slot != null:
				ready = WorldStream.mount_sauna(slot, packed.instantiate() as Node3D)
			if ready:
				# CSG collisions are registered by the physics server after attach.
				await tree.physics_frame
				await tree.physics_frame
	_sauna_loading = false
	return ready and tree.current_scene == self
