@tool
extends Node3D
## The inset sits flush with the 778 mm writing surface. Local +Z faces the chair.
const FORM := preload("res://scenes/props/crafted_fixture_mesh.gd")
const WOOD := preload("res://assets/textures/psx_chapel_finish/oak.png")
const LINEN := preload("res://assets/textures/psx_chapel_finish/linen.png")
const BRONZE := preload("res://assets/materials/finish_library/patinated_bronze.tres")

func _ready() -> void:
	var oak := _finish(WOOD,"996746")
	var walnut := _finish(WOOD,"5c4031")
	var felt := _finish(LINEN,"435446")
	_part("Top",Vector3(0,.75,0),Vector3(1.55,.052,.74),oak)
	_part("Lip",Vector3(0,.715,0),Vector3(1.49,.025,.694),walnut)
	_part("Writing pad",Vector3(-.13,.776,.085),Vector3(1.04,.004,.423),felt)
	_part("Back",Vector3(0,.53,-.294),Vector3(1.34,.371,.047),walnut)
	_part("Apron",Vector3(0,.659,.279),Vector3(1.32,.09,.044),walnut)
	for side in [-1.,1.]:
		var x: float = side*.53
		for z in [-.282,.282]:
			_part("Post",Vector3(side*.665,.354,z),Vector3(.082,.708,.082),walnut)
			_part("Foot",Vector3(side*.665,.064,z),Vector3(.105,.094,.105),oak)
		_part("Case",Vector3(x,.492,0),Vector3(.321,.42,.585),walnut)
		_part("Plinth",Vector3(x,.292,0),Vector3(.354,.042,.628),oak)
		for i in 3:
			var y := .384+i*.127
			_part("Drawer",Vector3(x,y,.307),Vector3(.29,.116,.039),oak)
			_part("Panel",Vector3(x,y,.329),Vector3(.247,.078,.014),walnut)
			_part("Pull",Vector3(x,y,.349),Vector3(.084,.019,.033),BRONZE)

func _finish(texture: Texture2D,tint: String) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = texture
	mat.albedo_color = Color(tint)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	mat.roughness = .87
	return mat

func _part(label: String,at: Vector3,size: Vector3,finish: Material) -> void:
	var part := MeshInstance3D.new()
	part.name = label
	part.mesh = FORM.bevel_box(size,.007)
	part.material_override = finish
	part.position = at
	add_child(part)
