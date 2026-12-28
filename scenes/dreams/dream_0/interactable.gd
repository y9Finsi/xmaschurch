extends StaticBody3D
## Attached by the Dream 1 controller to physical, authored pickup targets.

var _flow: Node
var _key: StringName


func setup(flow: Node, key: StringName) -> void:
	_flow = flow
	_key = key


func get_prompt() -> String:
	if not is_instance_valid(_flow) or not _flow.can_use_prop(_key):
		return ""
	if _key == &"child":
		return "[E] Поговорить с ребёнком"
	return "[Удерживайте E]" if _key == &"dig" else "[E]"


func requires_hold() -> bool:
	return _key == &"dig"


func get_hold_duration() -> float:
	return 1.5


func interact(_actor: Node = null) -> void:
	if is_instance_valid(_flow) and _key != &"dig":
		_flow.use_prop(_key)


func begin_hold() -> void:
	if is_instance_valid(_flow) and _key == &"dig":
		_flow.play_dig_sfx()


func end_hold() -> void:
	if is_instance_valid(_flow) and _key == &"dig":
		_flow.stop_dig_sfx()


func hold_interact() -> void:
	if is_instance_valid(_flow) and _key == &"dig":
		_flow.use_prop(_key)
