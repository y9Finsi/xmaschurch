extends RefCounted
## Daylight actor and visibility shared by the kitchen, fence and windbreak.
const ART := preload("res://assets/characters/demon_girl/reference.png")
const HEIGHT := 1.68
const EAST_FENCE_X := 24.0


static func figure(label: String, kitchen_light := false) -> Sprite3D:
	var sprite := Sprite3D.new()
	sprite.name = label
	# The existing standing artwork at deliberately low texel density. There
	# are no glowing eyes or facial close-up in the daylight appearances.
	var source := ART.get_image()
	if source.is_compressed():
		source.decompress()
	var portrait := source.get_region(source.get_used_rect())
	portrait.resize(roundi(72.0 * portrait.get_width() / portrait.get_height()), 72, Image.INTERPOLATE_LANCZOS)
	for y in portrait.get_height():
		for x in portrait.get_width():
			var c := portrait.get_pixel(x, y)
			var gray := c.get_luminance()
			var tone := Color(.105 + .115 * gray, .090 + .105 * gray, .105 + .128 * gray, c.a)
			if kitchen_light:
				# Muted coat and hair separate from the spruce shadows; a
				# crushed color range still obscures every facial feature.
				tone = Color(.24 + .13 * gray, .095 + .14 * gray, .135 + .15 * gray, c.a)
			portrait.set_pixel(x, y, tone)
	sprite.texture = ImageTexture.create_from_image(portrait)
	sprite.centered = false
	sprite.offset.x = -portrait.get_width() * .5
	sprite.pixel_size = HEIGHT / portrait.get_height()
	sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	sprite.alpha_scissor_threshold = .48
	sprite.shaded = not kitchen_light
	sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sprite.hide()
	preload("res://addons/sprite_rig/live/cutout.gd").attach(sprite, .45, preload("res://scenes/characters/profiles/silhouette.tres"))
	return sprite


static func gazing(camera: Camera3D, point: Vector3, threshold := .88) -> bool:
	return camera != null and camera.is_position_in_frustum(point) and \
		-camera.global_basis.z.normalized().dot(camera.global_position.direction_to(point)) >= threshold


static func visible_from(world: World3D, from: Vector3, to: Vector3, player: RID,
		fence: StaticBody3D, pane: StaticBody3D = null) -> bool:
	var exclude: Array[RID] = [player]
	if is_instance_valid(fence):
		# The movement collider is a solid box, but the east ornamental
		# railing has transparent apertures. Only permit a crossing there,
		# above the real plinth and between the actual set-out masonry piers.
		if _east_masonry_blocks(from, to):
			return false
		var fence_plane := (EAST_FENCE_X - from.x) / (to.x - from.x) if absf(to.x - from.x) > .002 else -1.0
		if fence_plane > 0.0 and fence_plane < 1.0:
			var at := from.lerp(to, fence_plane)
			if at.z > -29.6 and at.z < 27.6:
				exclude.append(fence.get_rid())
	if is_instance_valid(pane):
		exclude.append(pane.get_rid())
	var query := PhysicsRayQueryParameters3D.create(from, to, 1, exclude)
	return world.direct_space_state.intersect_ray(query).is_empty()


static func _east_masonry_blocks(from: Vector3, to: Vector3) -> bool:
	if absf(to.x - from.x) < .002:
		return false
	var t1 := (EAST_FENCE_X - .27 - from.x) / (to.x - from.x)
	var t2 := (EAST_FENCE_X + .27 - from.x) / (to.x - from.x)
	var a := from.lerp(to, clampf(minf(t1, t2), 0.0, 1.0))
	var b := from.lerp(to, clampf(maxf(t1, t2), 0.0, 1.0))
	if minf(t1, t2) > 1.0 or maxf(t1, t2) < 0.0:
		return false
	if minf(a.y, b.y) < .28 and maxf(a.z, b.z) > -30.3 and minf(a.z, b.z) < 28.3:
		return true
	if minf(a.y, b.y) > 2.16:
		return false
	# East side dimensions from church_railings.gd's two runs and repair bay.
	for run in [Vector3(-30.0, 14.9, 16), Vector3(17.1, 28.0, 4)]:
		for i in range(int(run.z) + 1):
			var pier := lerpf(run.x, run.y, float(i) / run.z)
			if minf(a.z, b.z) < pier + .27 and maxf(a.z, b.z) > pier - .27:
				return true
	return false
