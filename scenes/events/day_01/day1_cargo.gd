extends Node3D

var routine: Node
var source: StringName
var item_id: String


func on_picked_up(slot: Node3D) -> void:
	if get_parent():
		reparent(slot, false)
	else:
		slot.add_child(self)
	transform = Transform3D.IDENTITY


func on_dropped(_unused_transform: Transform3D, _unused_impulse: Vector3) -> void:
	if is_instance_valid(routine):
		routine.restore_cargo(source, self)
	queue_free()


func drop_prompt() -> String:
	match item_id:
		"day1_dish": return "[Удерживать E] Вернуть посуду на стол"
		"day1_bucket":
			if is_instance_valid(routine) and routine.has_method("show_bucket_drop_prompt") and not routine.show_bucket_drop_prompt():
				return ""
			return "[Удерживать E] Оставить ведро у колодца"
		"day1_branch": return "[Удерживать E] Вернуть ветку на место"
		_: return "[Удерживать E] Вернуть полено на место"
