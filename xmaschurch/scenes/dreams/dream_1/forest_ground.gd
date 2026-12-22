@tool
extends StaticBody3D
## The rendered snow and collision come from the same low-poly height field.
## X is lateral, Z decreases towards the clearing, and the yard ends at Z=11.
const FINISH := preload("res://scenes/dreams/dream_1/forest_snow.gdshader")
const CELL := .60
const STEPS_X := 60
const STEPS_Z := 70
const ORIGIN := Vector2(-18, -31)


func _ready() -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for z in STEPS_Z:
		for x in STEPS_X:
			var a := ORIGIN + Vector2(x,z) * CELL
			var b := a + Vector2(CELL,0)
			var c := a + Vector2(0,CELL)
			var d := a + Vector2(CELL,CELL)
			for p: Vector2 in [a,b,c, b,d,c]:
				surface.add_vertex(Vector3(p.x,height_at(p.x,p.y),p.y))
	surface.index()
	surface.generate_normals()
	var snow := ShaderMaterial.new()
	snow.shader = FINISH
	snow.set_shader_parameter("powder_map", preload("res://assets/textures/pbr_refboard/snow_powder_color_roughness.png"))
	snow.set_shader_parameter("powder_relief", preload("res://assets/textures/normal_pilot/snow_powder_n.png"))
	snow.set_shader_parameter("grit_map", preload("res://assets/textures/pbr_refboard/snow_compacted_color_roughness.png"))
	snow.set_shader_parameter("grit_relief", preload("res://assets/textures/normal_pilot/snow_compacted_n.png"))
	surface.set_material(snow)
	var field := surface.commit()
	$Snow.mesh = field
	var collision := field.create_trimesh_shape()
	collision.backface_collision = true
	$Collision.shape = collision


static func height_at(x: float, z: float) -> float:
	var seam := 1.0 - smoothstep(8.8, 11.0, z)
	var banks := smoothstep(3.2, 7.5, absf(x))
	var ridge := .23 + .60 * pow(.5 + .5 * sin(z * .28 + x * .38),2.0)
	var wind := banks * (.12 * sin(x * .77 - z * .29) + .09 * sin(x * 1.7 + z * .48))
	var back := 1.12 * (1.0 - smoothstep(-28.5,-20.0,z))
	var outer := .73 * smoothstep(10.0,17.5,absf(x))
	var lane_roll := .075 * sin((z - 11.0) * .30) * smoothstep(-9.5,-3.4,z)
	var base := seam * (banks * ridge + wind + back + outer + lane_roll)
	# One heavy lee-side berm and two staggered right shelves. Keep the
	# packed, curved track and the two authored interaction pads intact.
	var west := .92 * snow_profile(x, z, Vector2(-4.75,-13.8), Vector2(3.08,6.8), -.18)
	var east := .59 * snow_profile(x, z, Vector2(4.15,-15.44), Vector2(2.48,5.68), .28)
	var low_tail := .66 * snow_profile(x, z, Vector2(-1.50,-23.9), Vector2(7.85,5.0), .22)
	var edge := absf(x - footpath_center(z))
	var off_footpath := smoothstep(1.17,2.13,edge)
	var hoof := .12 * snow_profile(x,z,Vector2(4.95,-7.1),Vector2(2.8,4.0),.3)
	var footway := smoothstep(-15.2,-10.5,z)*(1.0-smoothstep(8.5,11.0,z))
	var pad := smoothstep(.60,1.45,Vector2(x+1.73,z+10.90).length())
	# Sculpt the real collision surface; this shallow depression still
	# permits the previous W route without step/jump or changed speed.
	var hollow := .048 * (1.0-smoothstep(.25,1.05,edge)) * footway * pad
	# The exposed shoulders are ledges with a drift rising around their foot,
	# not equally round loose stones centered on unchanged ground.
	var stone_drift := .24 * snow_profile(x,z,Vector2(-3.73,-9.12),Vector2(1.39,1.84),-.21)
	return base + (west+east+low_tail+hoof+stone_drift)*off_footpath*pad - hollow


static func footpath_center(z: float) -> float:
	if z > 5.0:
		return lerpf(-.52,1.0,smoothstep(5.0,11.0,z))
	if z > -4.9:
		return lerpf(.86,-.52,smoothstep(-4.9,5.0,z))
	return lerpf(.15,.86,smoothstep(-11.3,-4.9,z))


static func snow_profile(x: float, z: float, pivot: Vector2, radii: Vector2, lean: float) -> float:
	var h := Vector2(x,z)-pivot
	var q := Vector2(h.x+h.y*lean,h.y)/radii
	return pow(maxf(0.0,1.0-q.length_squared()),2.0)
