extends StaticBody3D
## A target uses the normal player ray. Disabled targets never block another ray.
var caption: Callable
var action: Callable
var seconds := 0.0
## Optional reach after hitting the real collider. Never disable the shape just because
## the player is currently standing on the wrong side of an object.
var within_reach: Callable

static func attach(host: Node3D, label: String, at: Vector3, size: Vector3, describe: Callable, execute: Callable, hold := 0.0) -> StaticBody3D:
	var b = new()
	b.name = label
	b.position = at
	b.caption = describe
	b.action = execute
	b.seconds = hold
	b.collision_layer = 0
	b.collision_mask = 0
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	col.shape = box
	b.add_child(col)
	host.add_child(b)
	return b

func sync() -> void:
	var enabled := is_visible_in_tree() and caption.is_valid() and not str(caption.call()).is_empty()
	if bool(collision_layer) != enabled:
		set_deferred("collision_layer", 2 if enabled else 0)

func get_prompt() -> String:
	if within_reach.is_valid() and not within_reach.call():return ""
	return str(caption.call()) if caption.is_valid() else ""
func requires_hold() -> bool: return seconds > 0.0
func get_hold_duration() -> float: return seconds
func requires_release_after_hold() -> bool: return true
func interact(_actor: Node = null) -> void:
	if not get_prompt().is_empty() and action.is_valid(): action.call()
func hold_interact() -> void: interact()
