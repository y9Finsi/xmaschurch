extends Node3D
## The same yard log travels from the silhouette to the hand to the floor.
## While in hand use Player's existing placement-interaction branch.

var queue: Node
var item_id := "day1_fedor_log"


func placement_prompt(player: Node3D) -> String:
	if can_place(player):
		return "[E] Положить полено"
	return "Отнесите полено к отметке у аналоя"


func can_place(player: Node3D) -> bool:
	return is_instance_valid(queue) and queue.can_place_fedor_log(player)


func on_dropped(_drop_transform: Transform3D, _impulse: Vector3) -> void:
	if is_instance_valid(queue):
		queue.place_fedor_log(self)
