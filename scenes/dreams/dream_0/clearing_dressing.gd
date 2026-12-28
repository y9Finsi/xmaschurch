@tool
extends Node3D
## Visual-only dressing placed outside the playable spine. Trunk at (0,-13.5),
## its collider, stump/axe positions and fall angle are not children of this node.
const FIELD := preload("res://scenes/dreams/dream_0/forest_ground.gd")
const DEAD := preload("res://assets/models/winter_cemetery/Tree_Dead_01.glb")
const SPRUCE := preload("res://scenes/props/spruce_b.tscn")
const PINE := preload("res://scenes/props/pine_a.tscn")
const ROCK_A := preload("res://assets/retroworld/3D_Retro_World 0.01/GLTF/Rocks/Rock_01.glb")
const ROCK_B := preload("res://assets/retroworld/3D_Retro_World 0.01/GLTF/Rocks/Rock_03.glb")
const ROCK_FINISH := preload("res://assets/materials/grounds/winter_rock.tres")
const FORK_FINISH := preload("res://scenes/cemetery/dead_bark.gdshader")
const FORK_NORMAL := preload("res://assets/textures/close_finishes/dead_bark_n.png")
const FORK_ROUGHNESS := preload("res://assets/textures/close_finishes/dead_bark_r.png")
var _fork_materials: Dictionary = {}


func _ready() -> void:
	# Offset rather than gate symmetry: an old fork on the left is
	# foreground, while the lower right crown sits a step deeper.
	_plant(DEAD,&"LeftFork",Vector2(-3.67,-14.69),8.05,.78,-.76,Vector2(-.015,.086),true)
	_plant(SPRUCE,&"WestDarkBacking",Vector2(-6.15,-15.57),8.42,.77,1.05,Vector2(-.022,-.06),false)
	_plant(PINE,&"RightCurtain",Vector2(4.04,-16.85),7.93,.86,.91,Vector2(.033,-.063),true)
	_plant(SPRUCE,&"RightLowBough",Vector2(5.3,-13.9),4.23,.87,-.57,Vector2(-.028,-.028),false)
	_plant(DEAD,&"SplitTwig",Vector2(4.72,-9.84),1.83,.94,1.51,Vector2(.14,.17),false)
	_plant(SPRUCE,&"RearSapling",Vector2(2.22,-23.0),2.53,.94,-1.7,Vector2(.028,-.04),false)
	_rock(ROCK_A,&"WestShoulderRock",Vector2(-3.47,-8.94),Vector3(1.69,.68,1.27),1.35)
	_rock(ROCK_B,&"WestRockToe",Vector2(-4.34,-10.24),Vector3(1.26,.49,.96),1.42)
	_rock(ROCK_A,&"RearSnowLedge",Vector2(1.94,-18.66),Vector3(2.34,.68,1.13),-.40)
	_rock(ROCK_B,&"RearStoneTail",Vector2(3.18,-19.08),Vector3(1.65,.52,1.05),.30)


func _mesh(source: PackedScene) -> Mesh:
	var sample := source.instantiate()
	var vis: MeshInstance3D = sample as MeshInstance3D
	if vis == null:
		for child in sample.find_children("*","MeshInstance3D",true,false):
			if child.mesh:
				vis=child
				break
	assert(vis != null and vis.mesh != null)
	var m := vis.mesh
	sample.free()
	return m


func _plant(source: PackedScene, label: StringName, xz: Vector2, height: float,
	width: float, yaw: float, lean: Vector2, shadow: bool) -> void:
	var m := _mesh(source)
	var box := m.get_aabb()
	var lateral := height / box.size.y
	var br := Basis.from_euler(Vector3(lean.x,yaw,lean.y)).scaled_local(Vector3(lateral*width,lateral,lateral*width))
	var base := Vector3(xz.x,FIELD.height_at(xz.x,xz.y)-.095,xz.y)
	var view := MeshInstance3D.new()
	view.name=label
	view.mesh=m
	if source == DEAD:
		for i in m.get_surface_count():
			var base_finish := m.surface_get_material(i) as StandardMaterial3D
			if not base_finish or not base_finish.albedo_texture:
				continue
			var atlas: Texture2D = base_finish.albedo_texture
			if not _fork_materials.has(atlas):
				var finish := ShaderMaterial.new()
				finish.shader = FORK_FINISH
				finish.set_shader_parameter("atlas", atlas)
				finish.set_shader_parameter("bark_normal", FORK_NORMAL)
				finish.set_shader_parameter("bark_roughness", FORK_ROUGHNESS)
				finish.set_shader_parameter("forest_fork", true)
				_fork_materials[atlas] = finish
			view.set_surface_override_material(i, _fork_materials[atlas])
	view.transform=Transform3D(br,base-br*Vector3(0,box.position.y,0))
	view.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.lod_bias=.80 if shadow else .57
	add_child(view)


func _rock(source: PackedScene, label: StringName, xz: Vector2, dims: Vector3, yaw: float) -> void:
	# Fit to real bounds rather than the imported origin (some rocks have
	# an off-centre pivot). The ground hides the root, not a dark card.
	var m := _mesh(source)
	var box := m.get_aabb()
	var br := Basis(Vector3.UP,yaw).scaled_local(dims/box.size)
	var center := box.get_center()
	var pivot := Vector3(center.x,box.position.y,center.z)
	# The exposed west slab is half-buried by the same shared snow field.
	# This particularly matters under the new low key where any air gap
	# reads like a floating rock.
	var sunk := .43 if label == &"WestShoulderRock" else .24
	var at := Vector3(xz.x,FIELD.height_at(xz.x,xz.y)-sunk,xz.y)
	var view := MeshInstance3D.new()
	view.name=label
	view.mesh=m
	view.material_override=ROCK_FINISH
	view.transform=Transform3D(br,at-br*pivot)
	view.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(view)
	# Transform actual rock points into an unscaled static hull. This lets
	# the player skirt the shoulder voluntarily but not walk through the rock.
	# All four rocks stay outside the authored W / E lane.
	var rock_points := PackedVector3Array()
	for slot in m.get_surface_count():
		var vertices := m.surface_get_arrays(slot)[Mesh.ARRAY_VERTEX] as PackedVector3Array
		for v in vertices:
			rock_points.append(br * (v-pivot))
	var solid := ConvexPolygonShape3D.new()
	solid.points=rock_points
	var body := StaticBody3D.new()
	body.name="%sCollider" % label
	body.position=at
	body.collision_layer=1
	body.collision_mask=0
	var collider := CollisionShape3D.new()
	collider.shape=solid
	body.add_child(collider)
	add_child(body)
