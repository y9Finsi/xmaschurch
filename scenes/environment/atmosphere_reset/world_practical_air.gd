extends Node3D
## Dust belongs to transmitted light at an actual opening. Keep the two
## chandeliers' real lights, but never draw a phantom cone below them.
const TRACES := preload("res://scenes/environment/local_traces/local_traces.gd")
const SCATTER := preload("res://scenes/environment/atmosphere_reset/local_scatter.gd")
const WINDOW_SHAFT := preload("res://scenes/environment/local_traces/window_aperture_shaft.gdshader")
var _tracked: Array[Dictionary] = []
@onready var _world: Node3D = get_parent()

func _ready() -> void:
	var world_env := _world.get_node_or_null("Окружение/Небо и туман") as WorldEnvironment
	if world_env:
		SCATTER.apply_native_glow_fallback(world_env.environment)
	var church := _world.get_node("Храм/Здание")
	_place_church(church, &"ApseWindowAir", church.get_node_or_null("Lighting/ApseApertureKey"),
		church.get_node_or_null("Structure/NaveAndApse/Apse_2_Rose"),Vector3.BACK,14.70,
		Color(.93,.84,.72),.024,.055,12,true)
	_place_church(church, &"WestWindowAir", church.get_node_or_null("Lighting/WestApertureKey"),
		church.get_node_or_null("Structure/NaveAndApse/Nave_W1_m45"),Vector3.RIGHT,10.10,
		Color(.93,.83,.68),.028,.052,10)
	var wing := _world.get_node("Жилое крыло")
	var kitchen := wing.get_node("Кухня")
	var kitchen_key := kitchen.get_node_or_null("Обстановка/Window/SkyBounce")
	_place(kitchen, &"KitchenWindowAir",kitchen_key, 1.90,
		Vector2(.34,.27),Vector2(.57,.53),Color(.55,.62,.72),.032,.032,Vector2(3.2,6.),
		Vector2(.32,.43),Vector2(.17,.14),7,.94)
	var bedroom := wing.get_node("Спальня")
	var sky := bedroom.get_node_or_null("Рассеяние от окна")
	_place(bedroom, &"LateWindowAir",sky, 1.95,
		Vector2(.40,.29),Vector2(.60,.54),Color(.56,.62,.71),.029,.028,Vector2(3.,5.8),
		Vector2(.29,.40),Vector2(.17,.16),7,1.02)

# Only the two nave keys use the imported opening's real plane and surface.
# Other rooms and outdoor fixtures keep their original local-scatter code.
func _place_church(parent: Node3D, tag: StringName, light: SpotLight3D, pane: MeshInstance3D,
	inward: Vector3, reach: float, tone: Color, density: float, peak: float, count: int, round_aperture := false) -> void:
	if not light or not pane or not pane.mesh or pane.mesh.get_surface_count() < 2:
		return
	# Surface 1 is the actual stained glass, with double-sided thickness. Its
	# bounding box is in the imported object's space, not the outer stone trim.
	var vertices: PackedVector3Array = pane.mesh.surface_get_arrays(1)[Mesh.ARRAY_VERTEX]
	if vertices.is_empty(): return
	var pane_to_church := parent.global_transform.affine_inverse() * pane.global_transform
	var bounds := AABB(pane_to_church*vertices[0],Vector3.ZERO)
	for vertex in vertices:
		bounds = bounds.expand(pane_to_church*vertex)
	var horizontal := inward.cross(Vector3.UP).normalized()
	var center := bounds.get_center()
	var radius_plane := (bounds.size * Vector3(absf(inward.x),0.,absf(inward.z))).length()*.5
	# 12mm inside the true glass face; no air is placed inside masonry or out
	# in the yard. The light and proximal shaft share that measured origin.
	var origin := center + inward * (radius_plane+.012)
	var radii := Vector2(absf(horizontal.dot(bounds.size)),bounds.size.y)*.5-Vector2(.035,.045)
	# The upper rose is a true authored circle, not the rectangular bounds
	# around it. Keep the circular aperture and its matching round footprint.
	if round_aperture:
		radii = Vector2.ONE * minf(radii.x,radii.y)
	var finish := radii + (Vector2.ONE*.75 if round_aperture else Vector2(.25,.48))
	light.global_position = parent.to_global(origin)
	if round_aperture:
		# Aim into the near nave. A visible pool of diffuse daylight belongs
		# beneath the rose, not all the way across the central aisle.
		light.look_at(parent.to_global(Vector3(0.,.06,-5.0)),parent.global_basis.y.normalized())
	# Project the actual photographic pattern in its original shape.
	light.light_projector = _aperture_projector(pane,radii,round_aperture)
	light.light_volumetric_fog_energy = 0.
	var axis := parent.global_basis.inverse()*(-light.global_basis.z.normalized())
	axis = axis.normalized()
	if round_aperture:
		# End at the just-below-floor side of the highest ray. Cap inside the
		# nave if the imported scene changes in the future; never reach behind
		# the southern wall. The shader also depth-clips any opaque blocker.
		reach = minf(reach, minf((origin.y+finish.y-.02)/maxf(.1,-axis.y), (11.85-origin.z)/maxf(.1,axis.z)))
	light.spot_range = reach+.04
	var half := Vector3(finish.x+.012,reach*.5,finish.y+.012)
	var box := BoxMesh.new()
	box.size = half*2.
	var mat := ShaderMaterial.new()
	mat.shader = WINDOW_SHAFT
	mat.set_shader_parameter(&"half_box",half)
	mat.set_shader_parameter(&"start_radius",radii)
	mat.set_shader_parameter(&"finish_radius",finish)
	mat.set_shader_parameter(&"scattering_tint",tone)
	mat.set_shader_parameter(&"extinction",density)
	mat.set_shader_parameter(&"peak_alpha",peak)
	mat.set_shader_parameter(&"range_fade",Vector2(18.,30.) if round_aperture else Vector2(15.,25.))
	mat.set_shader_parameter(&"round_aperture",round_aperture)
	mat.set_shader_parameter(&"end_fade",.38 if round_aperture else .34)
	var mesh := MeshInstance3D.new()
	mesh.name = tag
	mesh.mesh = box
	mesh.material_override = mat
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	# Shear the box; do not construct an orthonormal cone cross-section! This
	# preserves the real vertical and horizontal window edges in space.
	mesh.transform = Transform3D(Basis(horizontal,axis,Vector3.UP),origin+axis*reach*.5)
	parent.add_child(mesh)
	var dust := SCATTER.aperture_dust(mesh,Vector2(minf(.59,radii.x*.62),.56),tone,count,reach)
	dust.position = Vector3(0.,-reach*(.08 if round_aperture else .20),0.)
	dust.emission_box_extents.y = reach*(.24 if round_aperture else .17)
	# Aperture gain tracks the real authored peak for each window.
	_tracked.append({"mesh":mesh,"dust":dust,"lamp":light,"reference":light.light_energy,"last":-1.,"volume":null,"medium_density":0.})
	# The phase controller may have already applied the evening state before
	# this Node's ready; use the authored nominal peak rather than that value.
	_tracked.back().reference = 2.8 if tag == &"ApseWindowAir" else 7.2
	_sync(_tracked.back())

# Small disposable projection texture made from the same existing CC0 source
# as the actual pane. This is a soft transmission mask, not a second light.
func _aperture_projector(pane: MeshInstance3D, radii: Vector2, round_aperture := false) -> ImageTexture:
	var glass := pane.get_active_material(1) as ShaderMaterial
	var photo: Texture2D = glass.get_shader_parameter(&"rose_atlas" if round_aperture else &"lancet_atlas") if glass else null
	var source: Image = photo.get_image() if photo else null
	if source and source.is_compressed() and source.decompress() != OK:
		source = null
	var mask := Image.create(64,64,false,Image.FORMAT_RGB8)
	var aspect := clampf(radii.x/radii.y,.18,1.)
	for y in 64:
		for x in 64:
			var q := (Vector2(x,y)+Vector2(.5,.5))/32.-Vector2.ONE
			q.x /= aspect
			var edge := 1.-smoothstep(.57,1.,q.length()) if round_aperture else (1.-smoothstep(.57,1.,absf(q.x)))*(1.-smoothstep(.57,1.,absf(q.y)))
			var tint := Color.WHITE
			if edge > .001 and source and not source.is_empty():
				var uv := q*.5+Vector2(.5,.5)
				if not round_aperture and radii.x > 1.55: uv.x = fposmod(uv.x*2.,1.)
				var px := source.get_pixel(clampi(roundi(uv.x*(source.get_width()-1)),0,source.get_width()-1),clampi(roundi(uv.y*(source.get_height()-1)),0,source.get_height()-1))
				# Keep a restrained warm base, with only mild reflected colour;
				# use the real photo alpha to dim opaque lead in the cookie.
				var rgb := Color(px.r,px.g,px.b)
				tint = Color.WHITE.lerp(rgb,.28)*lerpf(.44,1.,smoothstep(.15,.80,px.a))
			mask.set_pixel(x,y,Color(tint.r*edge,tint.g*edge,tint.b*edge))
	mask.generate_mipmaps()
	return ImageTexture.create_from_image(mask)

func _place(parent: Node3D, tag: StringName, light: Light3D, length_m: float,
	start: Vector2, finish: Vector2, tone: Color, density: float, peak: float, fade: Vector2,
	shape: Vector2, core: Vector2, count: int, reference: float) -> void:
	if light == null:
		return # No real source; do not create a proxy from an omni or an ornament.
	var near := parent.to_local(light.global_position)
	var far := parent.to_local(light.global_position - light.global_basis.z.normalized()*length_m)
	var mesh := SCATTER.install(parent,tag,near,far,start,finish,tone,density,peak,fade,shape)
	var dust := SCATTER.aperture_dust(mesh,core,tone,count,near.distance_to(far))
	# The kitchen intentionally has zero atmospheric light contribution: its
	# thin authored shaft stays. The bedroom's real spot already illuminates
	# volumetrics. Do not render a second mesh ray.
	var volume: FogVolume
	var env_node := _world.get_node_or_null("Окружение/Небо и туман") as WorldEnvironment
	if light.light_volumetric_fog_energy > .01 and env_node and env_node.environment and env_node.environment.volumetric_fog_enabled:
		volume = TRACES.air(mesh, "LightScattering", Vector3.ZERO, Vector3((start.x+finish.x)*1.32, length_m*.94, (start.y+finish.y)*1.32), density*.82)
		if volume:
			mesh.add_to_group(&"local_proxy_swaps")
			mesh.set_meta(&"unmodified_layers",mesh.layers)
			mesh.layers = 0 # Keep particles, parent transform and visibility.
	_tracked.append({"mesh":mesh,"dust":dust,"lamp":light,"reference":reference,"last":-1.,"volume":volume,"medium_density":density*.82})
	_sync(_tracked.back())

func _process(_delta: float) -> void:
	for entry in _tracked:
		_sync(entry)

func _sync(entry: Dictionary) -> void:
	var lamp: Light3D = entry.lamp
	var day_window := lamp.is_in_group("aperture_window_lights")
	# All four volumes follow actual light output; small cold residential
	# sources may still light a sill at night, but don't draw a bright beam.
	var gain := clampf(lamp.light_energy / float(entry.reference),0.,1.) if lamp.is_visible_in_tree() else 0.
	if not day_window:
		gain *= 0.20 if GameState.phase == GameState.Phase.EVENING else 0. if GameState.phase == GameState.Phase.NIGHT else 1.
	if absf(gain-float(entry.last)) < .007:
		return
	entry.last = gain
	var effect: MeshInstance3D = entry.mesh
	effect.visible = gain > .01
	effect.set_instance_shader_parameter(&"strength",gain)
	if entry.volume != null:
		var physical := entry.volume as FogVolume
		(physical.material as FogMaterial).density = float(entry.medium_density)*gain
	var dust: CPUParticles3D = entry.dust
	(dust.mesh.material as ShaderMaterial).set_shader_parameter(&"gain",gain)
	dust.emitting = effect.visible
