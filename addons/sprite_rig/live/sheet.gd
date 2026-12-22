extends RefCounted
## A private material per actor. Never replace a scene-specific shader.
const SHADER = preload("res://addons/sprite_rig/live/sheet.gdshader")
const Profile = preload("res://addons/sprite_rig/live/profile.gd")
var material: ShaderMaterial
var art: Texture2D
var last_config := Vector4(-1,-1,-1,-1)
var current: Profile

func sync(sprite: Sprite3D, profile: Profile, phase: float, displacement: Vector2) -> void:
	if not profile and sprite.material_override == material:
		sprite.material_override = null
	if not sprite.texture or not profile or not sprite.is_visible_in_tree():
		return
	if sprite.material_override and sprite.material_override != material:
		var previous := sprite.material_override as ShaderMaterial
		if not previous or previous.shader != SHADER:
			return
		sprite.material_override = null
	if not material:
		material = ShaderMaterial.new()
		material.shader = SHADER
	if not sprite.material_override:
		sprite.material_override = material
	if current != profile:
		current = profile
		material.set_shader_parameter("live_zone",Vector4(profile.center.x,profile.center.y,profile.radius.x,profile.radius.y))
		material.set_shader_parameter("live_style",Vector4(profile.rim,profile.contact,profile.highlights,profile.cel))
		material.set_shader_parameter("live_bounce",profile.bounce)
		material.set_shader_parameter("relief",profile.relief)
	if sprite.texture != art:
		art = sprite.texture
		material.set_shader_parameter("art",art)
	var config := Vector4(sprite.billboard,float(sprite.shaded),sprite.texture_filter,sprite.alpha_scissor_threshold if sprite.alpha_cut == SpriteBase3D.ALPHA_CUT_DISCARD else 0.0)
	if config != last_config:
		last_config = config
		material.render_priority = clampi(sprite.render_priority,-128,127)
		material.set_shader_parameter("emissive",.075 if sprite.shaded else .91)
		material.set_shader_parameter("billboard",int(sprite.billboard))
		material.set_shader_parameter("cutoff",config.w)
		material.set_shader_parameter("pixel_art",sprite.texture_filter == BaseMaterial3D.TEXTURE_FILTER_NEAREST)
	var lag := (displacement*profile.inertia).limit_length(.003)
	material.set_shader_parameter("live_motion",Vector4(lag.x,lag.y,phase*profile.tempo,profile.line))
