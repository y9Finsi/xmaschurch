extends RefCounted

## Tracks freed scene ownership rather than treating process-exit cache diagnostics as leaks.
## Only instance IDs/types are stored: the probe must not extend an object's lifetime.
var _watched: Dictionary = {}


static func requested_cycles() -> int:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("qa-cycles="):
			return clampi(arg.get_slice("=", 1).to_int(), 1, 3)
	return 1


func watch(scene: Node) -> void:
	_watched[scene.get_instance_id()] = "scene:" + str(scene.name)
	var pending: Array[Node] = [scene]
	while not pending.is_empty():
		var node: Node = pending.pop_back()
		pending.append_array(node.get_children(true))
		var kind := ""
		if node is SubViewport:
			kind = "SubViewport"
		elif node is AudioStreamPlayer or node is AudioStreamPlayer2D or node is AudioStreamPlayer3D:
			kind = node.get_class()
		elif node is Sprite3D or node is CharacterBody3D or node.name == &"DemonPuppet":
			kind = "actor:" + node.get_class()
		if not kind.is_empty():
			_watched[node.get_instance_id()] = kind


func expect_freed(label: String) -> bool:
	var survivors: Dictionary = {}
	var observed: Dictionary = {}
	for id: int in _watched:
		var kind: String = _watched[id]
		observed[kind] = int(observed.get(kind, 0)) + 1
		if is_instance_id_valid(id):
			var node := instance_from_id(id) as Node
			var path := str(node.get_path()) if node and node.is_inside_tree() else "<orphan>"
			survivors[id] = "%s %s" % [kind, path]
	print("QA LIFECYCLE ", label, " watched=", observed, " survivors=", survivors)
	_watched.clear()
	return survivors.is_empty()


static func snapshot(label: String) -> Vector4i:
	var values := Vector4i(
		int(Performance.get_monitor(Performance.OBJECT_COUNT)),
		int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)),
		int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	)
	print("QA MONITORS ", label, " (objects, resources, nodes, orphans)=", values)
	return values


static func settle(tree: SceneTree, drain_audio := false) -> void:
	# Let deferred frees and renderer-side references drain at a repeatable point.
	for i in 6:
		await tree.process_frame
	if drain_audio:
		# Fixed-FPS simulation may advance game time faster than the audio mixer.
		# Keep ticking an empty tree over real time before sampling audio ownership.
		var deadline := Time.get_ticks_msec() + 800
		while Time.get_ticks_msec() < deadline:
			OS.delay_msec(8)
			await tree.process_frame
