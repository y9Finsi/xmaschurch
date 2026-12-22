extends RefCounted
## Applied only to SnowRoad -> Morning 4. Both outgoing rhythms share a bed.
const EYELIDS := preload("res://scenes/dreams/snow_road/dream3_wake_eyelids.gdshader")
const FAMILY_CLOSE := .46
const FATHER_CLOSE := .41
const ROOM_LEAD := .14
const REVEAL := 1.43
const RISE := 2.36


static func family_cover() -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = EYELIDS
	return material


static func prewarm(path: String) -> void:
	if not ResourceLoader.exists(path, "PackedScene"):
		return
	var state := ResourceLoader.load_threaded_get_status(path)
	if state in [ResourceLoader.THREAD_LOAD_INVALID_RESOURCE, ResourceLoader.THREAD_LOAD_FAILED]:
		# Start during the Demoness's dialogue, not at the edit point.
		ResourceLoader.load_threaded_request(path, "PackedScene")


static func consume(path: String, tree: SceneTree) -> PackedScene:
	var state := ResourceLoader.load_threaded_get_status(path)
	while state == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		await tree.process_frame
		state = ResourceLoader.load_threaded_get_status(path)
	if state == ResourceLoader.THREAD_LOAD_LOADED:
		return ResourceLoader.load_threaded_get(path) as PackedScene
	return null
