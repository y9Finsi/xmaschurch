@tool
extends TextureRect
## A cover image that fills its container's width and derives its own height
## from the image's aspect ratio.
##
## Two constraints shape this:
##
## 1. TextureRect's proportional expand modes report a *zero* minimum height
##    inside a VBoxContainer, so a cover using them collapses to nothing. The
##    height has to be computed from the current width.
## 2. That computation must never run *during* a layout pass. Writing
##    custom_minimum_size from inside a `resized` notification mutates the
##    layout while the engine is still sorting it, which is what makes resizing
##    the sidebar unstable. The write is therefore always deferred to idle,
##    outside the pass that triggered it.

## Fallback aspect (height / width) used before a texture is assigned, matching
## itch.io's 315x250 cover format so the layout does not jump when one arrives.
const DEFAULT_ASPECT: float = 250.0 / 315.0

## Belt and braces: even deferred, a width that alternates between two values
## could ping-pong. Cap how often one frame may act.
const MAX_UPDATES_PER_FRAME: int = 2

var _frame: int = -1
var _updates_this_frame: int = 0
var _update_queued: bool = false


func _ready() -> void:
	resized.connect(_queue_update)
	_apply_height()


## Assigns the cover and re-derives the height in one step.
func set_cover(new_texture: Texture2D) -> void:
	texture = new_texture
	# A deliberate texture change is not layout feedback, so it always applies.
	_updates_this_frame = 0
	_apply_height()


## Coalesces the resize notifications a single drag produces into one deferred
## write, so nothing mutates layout while the engine is mid-sort.
func _queue_update() -> void:
	if _update_queued:
		return
	_update_queued = true
	_apply_height.call_deferred()


func _apply_height() -> void:
	_update_queued = false
	if not is_inside_tree():
		return

	var frame: int = Engine.get_process_frames()
	if frame != _frame:
		_frame = frame
		_updates_this_frame = 0
	_updates_this_frame += 1
	if _updates_this_frame > MAX_UPDATES_PER_FRAME:
		return

	var width: float = size.x
	if width <= 0.0:
		return

	var aspect: float = DEFAULT_ASPECT
	if is_instance_valid(texture) and texture.get_width() > 0:
		aspect = float(texture.get_height()) / float(texture.get_width())

	var wanted: float = maxf(1.0, roundf(width * aspect))
	# Only write on a real change: the write itself triggers another resize.
	if absf(custom_minimum_size.y - wanted) > 0.5:
		custom_minimum_size.y = wanted
