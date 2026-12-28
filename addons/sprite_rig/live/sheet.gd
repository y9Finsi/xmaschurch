extends RefCounted
## A private material per actor. Never replace a scene-specific shader.
const SHADER = preload("res://addons/sprite_rig/live/sheet.gdshader")
const Profile = preload("res://addons/sprite_rig/live/profile.gd")
var material: ShaderMaterial
var art: Texture2D
var _normal: Texture2D
var last_config := Vector4(-1,-1,-1,-1)
var current: Profile
var last_region := Vector4(-1.,-1.,-1.,-1.)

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
		profile.bind_pigment(material)
		material.set_shader_parameter("live_zone",Vector4(profile.center.x,profile.center.y,profile.radius.x,profile.radius.y))
		material.set_shader_parameter("live_style",profile.unified_style())
		material.set_shader_parameter("live_bounce",profile.bounce)
		material.set_shader_parameter("relief",Profile.SURFACE_GAIN)
	if sprite.texture != art:
		art = sprite.texture
		material.set_shader_parameter("art",art)
	# Exact canvas registration only. Dynamic, intentionally cropped art can
	# provide its own corresponding texture; unrelated sprites use a local
	# normal field instead of sampling another character's atlas.
	var candidate := (sprite.get_meta(&"character_normal") if sprite.has_meta(&"character_normal") else (
		profile.sheet_normal if profile.sheet_normal_source_path==art.resource_path else null)) as Texture2D
	if candidate:
		var ratio := float(candidate.get_width())/maxf(1.,candidate.get_height())
		var art_ratio := float(art.get_width())/maxf(1.,art.get_height())
		if absf(ratio-art_ratio)>.006:
			candidate=null
	if candidate!=_normal:
		_normal=candidate
		material.set_shader_parameter("has_sheet_normal",_normal!=null)
		if _normal:
			material.set_shader_parameter("sheet_normal",_normal)
	var tex_size := Vector2(art.get_size())
	var rect := sprite.region_rect if sprite.region_enabled else Rect2(Vector2.ZERO,tex_size)
	var region := Vector4(rect.position.x/tex_size.x,rect.position.y/tex_size.y,rect.end.x/tex_size.x,rect.end.y/tex_size.y)
	if region != last_region:
		last_region = region
		material.set_shader_parameter("sheet_region",region)
	var config := Vector4(sprite.billboard,float(sprite.shaded),sprite.texture_filter,sprite.alpha_scissor_threshold if sprite.alpha_cut == SpriteBase3D.ALPHA_CUT_DISCARD else 0.0)
	if config != last_config:
		last_config = config
		material.render_priority = clampi(sprite.render_priority,-128,127)
		material.set_shader_parameter("emissive",.075 if sprite.shaded else .91)
		material.set_shader_parameter("billboard",int(sprite.billboard))
		material.set_shader_parameter("cutoff",config.w)
		material.set_shader_parameter("pixel_art",sprite.texture_filter == BaseMaterial3D.TEXTURE_FILTER_NEAREST)
	var lag := (displacement*profile.inertia).limit_length(.003)
	material.set_shader_parameter("live_motion",Vector4(lag.x,lag.y,phase*profile.tempo,profile.unified_line()))
