extends RefCounted
## Geometric air under the luminaires. No 2D overlays, clipping glow sprites,
## global near fog, or scene/layer exposure changes.
const SCATTER := preload("res://scenes/environment/atmosphere_reset/local_scatter.gdshader")

static func apply_native_glow_fallback(environment: Environment) -> void:
	# Keep only production Forward+ HDR glow. In the lower renderer path
	# lamps retain their authored emissive cores and physical illumination.
	# No camera/screen texture fallback, no second tonemap.
	if environment != null and RenderingServer.get_current_rendering_method() != "forward_plus":
		environment.glow_enabled = false


static func install(
	parent: Node3D, name_tag: StringName, start: Vector3, finish: Vector3,
	radii_a: Vector2, radii_b: Vector2, tint: Color, density: float,
	peak: float, range_fade: Vector2, shape := Vector2.ZERO
) -> MeshInstance3D:
	var direction := (finish-start).normalized()
	var z := (Vector3.FORWARD+Vector3.RIGHT*.0015).slide(direction).normalized()
	var x := direction.cross(z).normalized()
	var extent := Vector3(
		maxf(radii_a.x,radii_b.x)+.012, start.distance_to(finish)*.5,
		maxf(radii_a.y,radii_b.y)+.012)
	var box := BoxMesh.new()
	box.size = extent*2.
	var material := ShaderMaterial.new()
	material.shader = SCATTER
	material.set_shader_parameter(&"half_box",extent)
	material.set_shader_parameter(&"start_radius",radii_a)
	material.set_shader_parameter(&"finish_radius",radii_b)
	material.set_shader_parameter(&"scattering_tint",tint)
	material.set_shader_parameter(&"extinction",density)
	material.set_shader_parameter(&"peak_alpha",peak)
	material.set_shader_parameter(&"range_fade",range_fade)
	material.set_shader_parameter(&"rectangularity",shape.x)
	material.set_shader_parameter(&"split_window",shape.y)
	var air := MeshInstance3D.new()
	air.name = name_tag
	air.mesh = box
	air.material_override = material
	air.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	air.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	air.transform = Transform3D(Basis(x,direction,z),start.lerp(finish,.5))
	parent.add_child(air)
	return air


static func aperture_dust(
	beam: MeshInstance3D, half_width: Vector2, tint: Color, count: int,
	reach: float
) -> CPUParticles3D:
	# Narrow box inside the shaft's bright core, not the visual proxy's bounds.
	# Ray/aperture density and luminance are independent of the camera position.
	var air := CPUParticles3D.new()
	air.name = "ApertureDust"
	air.amount = count * 2
	air.lifetime = 3.8
	air.preprocess = 3.8
	air.fixed_fps = 0
	air.local_coords = true
	air.position = Vector3(0.,-reach*.07,0.)
	air.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	air.emission_box_extents = Vector3(half_width.x,reach*.24,half_width.y)
	air.direction = Vector3(.07,.04,.2)
	air.spread = 37.
	air.gravity = Vector3.ZERO
	air.initial_velocity_min = .010
	air.initial_velocity_max = .044
	air.scale_amount_min = .42
	air.scale_amount_max = 1.22
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.,.18,.68,1.])
	gradient.colors = PackedColorArray([Color(1.,1.,1.,0.), Color.WHITE, Color(1.,1.,1.,.72), Color(1.,1.,1.,0.)])
	air.color_ramp = gradient
	var grain := SphereMesh.new()
	grain.radius = .009
	grain.height = .017
	grain.radial_segments = 4
	grain.rings = 1
	var material := ShaderMaterial.new()
	material.shader = preload("res://scenes/environment/atmosphere_reset/window_dust.gdshader")
	material.set_shader_parameter(&"tint",tint)
	grain.material = material
	air.mesh = grain
	air.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	air.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	beam.add_child(air)
	return air
