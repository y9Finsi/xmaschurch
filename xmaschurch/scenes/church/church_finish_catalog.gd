@tool
extends RefCounted
## Church-only finishes for authored trim, wax and touch surfaces. All scales
## are in metres; no default glossy StandardMaterial3D on exposed fittings.

const METRIC := preload("res://assets/materials/finish_library/metric_finish_relief.gdshader")
const BRONZE_MAP := preload("res://assets/textures/finish_library/bronze.png")
const BRONZE_RELIEF := preload("res://assets/textures/final_world/bronze_n.png")
const EBONY := preload("res://assets/materials/finish_library/cabinet_ebonized.tres")

static var _bakes: Dictionary = {}
static var _finishes: Dictionary = {}

static func mineral() -> StandardMaterial3D:
	if not _finishes.has(&"limestone"):
		var finish := _standard(&"Lime and slate trim", &"mineral", Color.WHITE, 1.5, .96, .27)
		finish.vertex_color_use_as_albedo = true
		_finishes[&"limestone"] = finish
	return _finishes[&"limestone"]

static func frost() -> StandardMaterial3D:
	if not _finishes.has(&"frost"):
		_finishes[&"frost"] = _standard(&"Sifted snow on mouldings", &"mineral",
			Color("#e3eaf2"), 2.4, .99, .08)
	return _finishes[&"frost"]

static func wax() -> StandardMaterial3D:
	if not _finishes.has(&"wax"):
		_finishes[&"wax"] = _standard(&"Unglazed beeswax", &"wax", Color("#f1dfb9"),
			9.2, .82, .11)
	return _finishes[&"wax"]

static func wick() -> StandardMaterial3D:
	if not _finishes.has(&"wick"):
		_finishes[&"wick"] = _standard(&"Charred cotton wick", &"wax",
			Color("#353029"), 56.0, .98, .10)
	return _finishes[&"wick"]

static func candlestick_bronze() -> StandardMaterial3D:
	if not _finishes.has(&"candlestick"):
		var finish := _projected(&"Handled and oxidised brass", Color("#e9ebdf"), 6.3, .76)
		finish.albedo_texture = BRONZE_MAP
		finish.normal_texture = BRONZE_RELIEF
		finish.normal_scale = .11
		finish.metallic = .39
		finish.metallic_specular = .33
		# The authored turned form includes its own underside lip.
		finish.cull_mode = BaseMaterial3D.CULL_DISABLED
		_finishes[&"candlestick"] = finish
	return _finishes[&"candlestick"]

static func keys(worn: bool) -> ShaderMaterial:
	var key := &"old_keys" if worn else &"keys"
	if not _finishes.has(key):
		var pair: Array = _maps(&"wax")
		var finish := ShaderMaterial.new()
		finish.resource_name = "Older warm organ inserts" if worn else "Matte organ key inserts"
		finish.shader = METRIC
		finish.set_shader_parameter(&"finish_map", pair[0])
		finish.set_shader_parameter(&"relief_map", pair[1])
		finish.set_shader_parameter(&"tint", Color("#d0bba3" if worn else "#e0d0ad"))
		finish.set_shader_parameter(&"repeats_per_metre", Vector2(9.7, 3.8))
		finish.set_shader_parameter(&"relief_strength", .14)
		finish.set_shader_parameter(&"roughness_floor", .75 if worn else .68)
		finish.set_shader_parameter(&"finish_specular", .19)
		finish.set_shader_parameter(&"varied_instances", true)
		_finishes[key] = finish
	return _finishes[key]

static func black_keys() -> ShaderMaterial:
	if not _finishes.has(&"black_keys"):
		var finish := EBONY.duplicate() as ShaderMaterial
		finish.resource_name = "Worn blackwood keytops"
		finish.set_shader_parameter(&"tint", Color("#777169"))
		finish.set_shader_parameter(&"roughness_floor", .83)
		finish.set_shader_parameter(&"finish_specular", .16)
		finish.set_shader_parameter(&"relief_strength", .09)
		_finishes[&"black_keys"] = finish
	return _finishes[&"black_keys"]

static func blackened_liner() -> ShaderMaterial:
	if not _finishes.has(&"liner"):
		var finish := black_keys().duplicate() as ShaderMaterial
		finish.resource_name = "Blackened organ pipe interior"
		finish.set_shader_parameter(&"tint", Color("#413c35"))
		finish.set_shader_parameter(&"roughness_floor", .96)
		finish.set_shader_parameter(&"finish_specular", .08)
		_finishes[&"liner"] = finish
	return _finishes[&"liner"]

static func _projected(title: StringName, tint: Color, scale_m: float, roughness: float) -> StandardMaterial3D:
	var finish := StandardMaterial3D.new()
	finish.resource_name = title
	finish.albedo_color = tint
	finish.roughness = roughness
	finish.normal_enabled = true
	finish.uv1_triplanar = true
	finish.uv1_triplanar_sharpness = 3.8
	finish.uv1_scale = Vector3.ONE * scale_m
	finish.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	return finish

static func _standard(title: StringName, kind: StringName, tint: Color, scale_m: float,
		roughness: float, strength: float) -> StandardMaterial3D:
	var pair := _maps(kind)
	var finish := _projected(title, tint, scale_m, roughness)
	finish.albedo_texture = pair[0]
	finish.normal_texture = pair[1]
	finish.normal_scale = strength
	finish.metallic_specular = .14
	return finish

static func _periodic(noise: FastNoiseLite, pixel: Vector2, period: float) -> float:
	var t := pixel / period
	t = t * t * (Vector2.ONE * 3.0 - 2.0 * t)
	return lerpf(
		lerpf(noise.get_noise_2dv(pixel), noise.get_noise_2dv(pixel - Vector2(period,0)), t.x),
		lerpf(noise.get_noise_2dv(pixel - Vector2(0,period)), noise.get_noise_2dv(pixel - Vector2.ONE*period), t.x), t.y)

static func _maps(kind: StringName) -> Array:
	if _bakes.has(kind):
		return _bakes[kind]
	var size := 128 if kind == &"mineral" else 64
	var stone := kind == &"mineral"
	var height_field := PackedFloat32Array()
	height_field.resize(size * size)
	var grains := FastNoiseLite.new()
	grains.seed = 78911 if stone else 67184
	grains.frequency = .19 if stone else .13
	grains.fractal_octaves = 3
	var body := FastNoiseLite.new()
	body.seed = 53800 if stone else 62513
	body.frequency = .041 if stone else .086
	body.fractal_octaves = 2
	var color := Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
	var normal := Image.create_empty(size, size, false, Image.FORMAT_RGB8)
	for y in size:
		for x in size:
			var p := Vector2(x, y)
			var fine := _periodic(grains, p, size)
			var large := _periodic(body, p, size)
			var fleck := maxf(0.0, absf(fine) - .36)
			if stone:
				height_field[y*size+x] = fine * .43 + large * .19 - fleck * .38
			else:
				height_field[y*size+x] = fine * .16 + large * .037
			var shade := (0.89 + large*.27 + fine*.12 - fleck*.15) if stone else 				(0.951 + large*.072 + fine*.031)
			var warm := large * (.021 if stone else .016)
			color.set_pixel(x,y,Color(shade+warm,shade,shade-warm, .89 if stone else .71))
	for y in size:
		for x in size:
			var west := height_field[y*size+posmod(x-1,size)]
			var east := height_field[y*size+posmod(x+1,size)]
			var north := height_field[posmod(y-1,size)*size+x]
			var south := height_field[posmod(y+1,size)*size+x]
			var bump := Vector3(west-east,south-north,1.0).normalized() * .5 + Vector3.ONE*.5
			normal.set_pixel(x,y,Color(bump.x,bump.y,bump.z))
	color.generate_mipmaps()
	normal.generate_mipmaps(true)
	var a := ImageTexture.create_from_image(color)
	var n := ImageTexture.create_from_image(normal)
	a.resource_name = "%s – authored albedo" % kind
	n.resource_name = "%s – matching surface normal" % kind
	var pair := [a, n]
	_bakes[kind] = pair
	return pair
