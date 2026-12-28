extends Control
## The Demoness's gloved palms close from each side of the player's view.
const HANDS := preload("res://assets/characters/demon_girl/roof_eye_cover.png")
const LEFT := Rect2(46, 25, 1010, 468)
const RIGHT := Rect2(454, 539, 1032, 465)
var amount := 0.0:
	set(value):
		amount = value
		queue_redraw()

func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _draw() -> void:
	if amount < .001:
		return
	# Suppress the remaining peripheral light as the fingers seal the view.
	draw_rect(Rect2(Vector2.ZERO, size), Color(.025, .018, .021, smoothstep(.58, 1., amount) * .86))
	for i in 2:
		var closing := smoothstep(0., .86, amount) if i == 0 else smoothstep(.12, 1., amount)
		var side := -1.0 if i == 0 else 1.0
		var region := LEFT if i == 0 else RIGHT
		var width := maxf(size.x * .79, size.y * 1.35)
		var dimensions := Vector2(width, width * region.size.y / region.size.x)
		var inside := Vector2(size.x * .5 + side * width * .36, size.y * (.46 if i == 0 else .44))
		var outside := Vector2(size.x * (.0 if i == 0 else 1.0) + side * width * .55, -dimensions.y * .20)
		var center := outside.lerp(inside, closing)
		draw_set_transform(center, side * .08 * (1.0 - closing), Vector2.ONE)
		draw_texture_rect_region(HANDS, Rect2(-dimensions * .5, dimensions), region, Color(.83, .79, .86))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	draw_rect(Rect2(Vector2.ZERO, size), Color(.025, .018, .021, amount * .12))
