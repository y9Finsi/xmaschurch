extends RefCounted
## Scene-local winter optics. No autoload, camera, environment, gameplay
## trigger, save state or frame callback is created by this component.

const AIR := preload("res://scenes/dreams/marusia_festive_dream/shaders/festive_air.gdshader")
const ALPINE := preload("res://scenes/dreams/marusia_festive_dream/shaders/winter_ridge.gdshader")
const POWDER := preload("res://assets/textures/pbr_refboard/snow_powder_color_roughness.png")
const STONE := preload("res://assets/textures/refboard_stone_reset/worn_sandstone_color.png")
const LIFT_SECONDS := 2.55

var _env: Environment
var _sky: ShaderMaterial
var _key: DirectionalLight3D
var _rim: DirectionalLight3D
var _air := ShaderMaterial.new()
var _lattice: ImageTexture
var _noise := FastNoiseLite.new()
var _lift_time := 0.0
var _started := false

func _init() -> void:
	# Same ridged source as the author's early continuous alpine valley.
	_noise.seed = 723
	_noise.frequency = .006
	_noise.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	_noise.fractal_octaves = 6
	_noise.fractal_gain = .39

func install(host: Node3D, env: Environment, sky: ShaderMaterial, key: DirectionalLight3D, rim: DirectionalLight3D) -> void:
	_env = env
	_sky = sky
	_key = key
	_rim = rim
	# Don't multiply a second optical depth over the Snow Road style pass.
	_env.fog_enabled = false
	_env.volumetric_fog_enabled = false
	_env.adjustment_enabled = true
	_env.adjustment_color_correction = null
	_env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_env.tonemap_white = 3.5
	var carrier := MeshInstance3D.new()
	carrier.name = "ValleyAir"
	var quad := QuadMesh.new()
	quad.size = Vector2(2.,2.)
	carrier.mesh = quad
	carrier.custom_aabb = AABB(Vector3(-320.,-135.,-400.), Vector3(640.,310.,760.))
	carrier.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	carrier.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_lattice = _weather_lattice()
	_air.shader = AIR
	_air.set_shader_parameter(&"airflow", _lattice)
	# Opaque firs and landings contribute real depth. Nearby transparent
	# portraits, ice/glass and doorway wisps retain their own alpha on top.
	_air.render_priority = -100
	carrier.material_override = _air
	host.add_child(carrier)
	set_climb(0.)

func set_climb(steady: float) -> void:
	# The route supplies only a time-smoothed, already-earned climb. Camera
	# position, speed, jumps and render delta never enter this film response.
	var t := smoothstep(0., 1., clampf(steady,0.,1.))
	_env.tonemap_exposure = lerpf(.93, .57, t)
	_env.adjustment_contrast = lerpf(1.025, .94, t)
	_env.adjustment_saturation = lerpf(1., .67, t)
	_env.adjustment_brightness = lerpf(1., .87, t)
	_env.ambient_light_color = Color("#d7dfe3").lerp(Color("#9eb2c8"), t)
	_env.ambient_light_energy = lerpf(.61, .42, t)
	_key.light_color = Color("#ffe4bb").lerp(Color("#bed0dd"), t)
	_key.light_energy = lerpf(1.05, .49, t)
	_key.shadow_opacity = lerpf(.51, .28, t)
	_rim.light_color = Color("#cbd9ee").lerp(Color("#9abbd1"), t)
	_rim.light_energy = lerpf(.30, .23, t)
	_air.set_shader_parameter(&"bank_light", Color("#899aa6").lerp(Color("#425363"),t))
	_air.set_shader_parameter(&"high_light", Color("#c0aea2").lerp(Color("#606e80"),t))
	_sky.set_shader_parameter(&"zenith", Color("#567b95").lerp(Color("#1e3146"),t))
	_sky.set_shader_parameter(&"horizon", Color("#c5bdaf").lerp(Color("#4b5969"),t))
	_sky.set_shader_parameter(&"nadir", Color("#8295a1").lerp(Color("#3a4b5a"),t))
	_sky.set_shader_parameter(&"cloud_weight", lerpf(.52,.79,t))
	_sky.set_shader_parameter(&"horizon_blush", .14 * (1.-t))

func advance_reveal(delta: float, on_axe: bool) -> float:
	_started = _started or on_axe
	if not _started:
		return 0.
	if _lift_time >= LIFT_SECONDS:
		return 1.
	_lift_time = minf(LIFT_SECONDS, _lift_time + maxf(delta, 0.))
	var u := clampf(_lift_time / LIFT_SECONDS, 0., 1.)
	# Minimum-jerk travel; both speed and acceleration settle at the ends.
	var revealed := u*u*u*(10.+u*(6.*u-15.))
	revealed = clampf(revealed, 0., 1.)
	_air.set_shader_parameter(&"unveiled", revealed)
	return revealed

func ground_at(x: float, z: float) -> float:
	var p := Vector2(x, (z+39.)*.80)
	var r := p.length()
	var a := atan2(p.y,p.x)
	var noise := _noise.get_noise_2d(x,z)
	var base := -28. + 8.5 * noise
	# Two interlocking, unequal ridgelines: visible saddles, valleys and
	# snowy shoulder in front of slate behind, rather than a necklace of props.
	var spur := r + 12.*sin(a*3.+.54) + 10.*sin(a*5.-.7)
	var near_mass := smoothstep(43.,103.,spur) * (1.-smoothstep(122.,168.,spur))
	var far_mass := smoothstep(99.,172.,r) * (1.-smoothstep(202.,278.,r))
	var shoulder := 36. + 35.*noise + 12.*sin(2.*a-.8) + 7.*sin(5.*a+.32)
	var skyline := 72. + 49.*noise + 14.*sin(3.*a-.32) + 11.*cos(5.*a-.80)
	return base + near_mass*shoulder + far_mass*skyline - 60.*smoothstep(235.,286.,r)

func build_valley(host: Node3D) -> void:
	# The player sees mostly the slopes, not a 595 x 675 m square. Spend
	# vertices along their silhouette; hide the sparse central fan in the
	# deep bank and drop the outer ring beyond both ranges. Watertight: each
	# ring shares its vertices with both neighbours, including the wrap.
	const SECTORS := 112
	const RADII := [33.,47.,58.,68.,78.,87.,96.,104.,112.,120.,128.,136.,144.,152.,160.,168.,176.,184.,192.,201.,211.,224.,240.,265.,300.]
	var rings := RADII.size()
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	vertices.resize(1+rings*SECTORS)
	normals.resize(vertices.size())
	indices.resize(SECTORS*(1+(rings-1)*2)*3)
	vertices[0] = Vector3(0.,ground_at(0.,-39.),-39.)
	normals[0] = Vector3.UP
	for j in rings:
		var r: float = RADII[j]
		for i in SECTORS:
			var a := TAU*float(i)/float(SECTORS)
			var x := r*sin(a)
			var z := r*cos(a)/.80-39.
			vertices[1+j*SECTORS+i] = Vector3(x,ground_at(x,z),z)
	var at := 0
	for j in rings:
		for i in SECTORS:
			var k := 1+j*SECTORS+i
			var left := 1+j*SECTORS+(i+SECTORS-1)%SECTORS
			var right := 1+j*SECTORS+(i+1)%SECTORS
			var outside := mini(k+SECTORS,1+(rings-1)*SECTORS+i)
			var inside := 0 if j==0 else k-SECTORS
			normals[k] = (vertices[outside]-vertices[inside]).cross(vertices[right]-vertices[left]).normalized()
			if j==0:
				indices[at]=0; indices[at+1]=right; indices[at+2]=k; at+=3
			else:
				indices[at]=k-SECTORS; indices[at+1]=right-SECTORS; indices[at+2]=right
				indices[at+3]=k-SECTORS; indices[at+4]=right; indices[at+5]=k; at+=6
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mat := ShaderMaterial.new()
	mat.shader = ALPINE
	mat.set_shader_parameter(&"powder", POWDER)
	mat.set_shader_parameter(&"crag", STONE)
	var landscape := MeshInstance3D.new()
	landscape.name = "ContinuousSnowBasin"
	landscape.mesh = mesh
	landscape.material_override = mat
	landscape.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	landscape.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	host.add_child(landscape)

func _weather_lattice() -> ImageTexture:
	# Hardware-linear read from a deterministic wrapped field. One texture
	# is shared between the valley and the small plume in the doorway.
	var rng := RandomNumberGenerator.new()
	rng.seed = 723050
	var pixels := PackedByteArray()
	pixels.resize(64*64)
	for i in pixels.size():
		pixels[i] = rng.randi() & 255
	return ImageTexture.create_from_image(Image.create_from_data(64,64,false,Image.FORMAT_R8,pixels))

func install_door_fog(threshold: Node3D) -> void:
	# A closed analytic local volume; the box is only the fragment footprint,
	# never the visible prop. The old physical door, hinge and trigger remain.
	var enclosure := BoxMesh.new()
	enclosure.size = Vector3(3.60,3.98,4.40)
	var plume := MeshInstance3D.new()
	plume.name = "Outbreath"
	plume.position = Vector3(0.,1.65,1.52)
	plume.mesh = enclosure
	plume.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	plume.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	# The material fades before this cut; the localized integration doesn't
	# consume fill-rate from the starting table.
	plume.visibility_range_end = 42.
	var smoke := ShaderMaterial.new()
	smoke.shader = preload("res://scenes/dreams/marusia_festive_dream/shaders/door_outbreath.gdshader")
	smoke.set_shader_parameter(&"airflow",_lattice)
	smoke.render_priority = 4
	plume.material_override = smoke
	threshold.add_child(plume)
