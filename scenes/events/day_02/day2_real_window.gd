extends Node3D
## Open the existing planks and the ORIGINAL tiled mesh. Preserve its standard
## material and the interpolated UVs; no painted image or additional pretend wall.
var _rear:CSGBox3D
var _void:CSGBox3D
var _originals:Dictionary={}
var _region:Rect2
var _sauna:Node3D

func install(sauna:Node3D,pane:CSGBox3D)->void:
	_sauna=sauna
	var c:=pane.position
	var e:=pane.size*.5
	_region=Rect2(Vector2(c.x-e.x,c.y-e.y),Vector2(e.x*2.,e.y*2.))
	_rear=sauna.get_node("WallBack")
	_void=CSGBox3D.new();_void.name="Проём в венцах";_void.operation=CSGShape3D.OPERATION_SUBTRACTION
	_rear.add_child(_void)
	_void.global_position=sauna.to_global(Vector3(c.x,c.y,_rear.position.z))
	_void.size=Vector3(e.x*2.,e.y*2.,_rear.size.z+.3)
	var rear_tile:Node3D=sauna.get_node("Interior/WashWallRear")
	var pieces:Array=rear_tile.find_children("*","MeshInstance3D",true,false)
	if rear_tile is MeshInstance3D:pieces.append(rear_tile)
	for view:MeshInstance3D in pieces:
		if view.mesh:_aperture(view)
	# The underground set is a separate physical room. Real snow and two
	# depth-separated spruce silhouettes form the exterior through its window.
	var snow:=BoxMesh.new();snow.size=Vector3(9.,.1,8.)
	var ledge:=MeshInstance3D.new();ledge.mesh=snow;ledge.name="Снег за баней"
	ledge.material_override=preload("res://assets/materials/grounds/snow.tres")
	add_child(ledge);ledge.global_position=sauna.to_global(Vector3(2.15,.04,-5.35))
	var pine:=preload("res://scenes/props/spruce_a.tscn")
	for pos in [Vector3(-.4,0.,-6.8),Vector3(4.7,.02,-8.4)]:
		var tip:=pine.instantiate() as Node3D;add_child(tip)
		tip.global_position=sauna.to_global(pos);tip.scale=Vector3.ONE*.76
	var sky:=QuadMesh.new();sky.size=Vector2(10.,5.)
	var distant:=MeshInstance3D.new();distant.mesh=sky
	var night:=StandardMaterial3D.new()
	night.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	night.albedo_color=Color("263247");night.cull_mode=BaseMaterial3D.CULL_DISABLED
	distant.material_override=night;distant.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(distant);distant.global_position=sauna.to_global(Vector3(2.35,2.,-11.4))

func _aperture(view:MeshInstance3D)->void:
	var src:=view.mesh
	var out:=ArrayMesh.new()
	for si in src.get_surface_count():
		if src.surface_get_primitive_type(si)!=Mesh.PRIMITIVE_TRIANGLES:return
		var ar:=src.surface_get_arrays(si)
		var verts:PackedVector3Array=ar[Mesh.ARRAY_VERTEX]
		var normals:PackedVector3Array=ar[Mesh.ARRAY_NORMAL] if ar[Mesh.ARRAY_NORMAL]!=null else PackedVector3Array()
		var uvs:PackedVector2Array=ar[Mesh.ARRAY_TEX_UV] if ar[Mesh.ARRAY_TEX_UV]!=null else PackedVector2Array()
		var ind:PackedInt32Array=ar[Mesh.ARRAY_INDEX] if ar[Mesh.ARRAY_INDEX]!=null else PackedInt32Array()
		if ind.is_empty():
			for idx in verts.size():ind.append(idx)
		var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_material(view.get_active_material(si))
		var count:=0
		for ti in range(0,ind.size(),3):
			var triangle:Array=[]
			for j in range(3):
				var k:=ind[ti+j]
				triangle.append([_sauna.to_local(view.to_global(verts[k])),verts[k],uvs[k] if not uvs.is_empty() else Vector2.ZERO,normals[k] if not normals.is_empty() else Vector3.BACK])
			var mid:=_clip(_clip(triangle,0,_region.position.x,true),0,_region.end.x,false)
			for poly:Array in [_clip(triangle,0,_region.position.x,false),_clip(triangle,0,_region.end.x,true),_clip(mid,1,_region.position.y,false),_clip(mid,1,_region.end.y,true)]:
				for q in range(1,poly.size()-1):
					for v:Array in [poly[0],poly[q],poly[q+1]]:
						st.set_uv(v[2]);st.set_normal(v[3].normalized());st.add_vertex(v[1]);count+=1
		if count:
			st.generate_tangents();st.commit(out)
	if out.get_surface_count()>0:
		_originals[view]=src;view.mesh=out

func _clip(vertices:Array,axis:int,limit:float,greater:bool)->Array:
	if vertices.is_empty():return []
	var out:Array=[]
	var last:Array=vertices.back()
	for here:Array in vertices:
		var x:float=last[0][axis]-limit;var y:float=here[0][axis]-limit
		var was_in:=x>=0. if greater else x<=0.
		var is_in:=y>=0. if greater else y<=0.
		if was_in!=is_in:
			var t:=clampf(x/(x-y),0.,1.)
			out.append([last[0].lerp(here[0],t),last[1].lerp(here[1],t),last[2].lerp(here[2],t),last[3].lerp(here[3],t)])
		if is_in:out.append(here)
		last=here
	return out

func below_sill_blocks(eye:Vector3,legs:Vector3)->bool:
	if not is_instance_valid(_sauna):return false
	var a:=_sauna.to_local(eye);var b:=_sauna.to_local(legs)
	var z:float=_rear.position.z+_rear.size.z*.5
	if (a.z-z)*(b.z-z)>=0 or is_equal_approx(a.z,b.z):return false
	var hit:=a.lerp(b,(z-a.z)/(b.z-a.z))
	return hit.y < _region.position.y and not _region.has_point(Vector2(hit.x,hit.y))

func _exit_tree()->void:
	# When F1 swaps locations without throwing away the complete main world,
	# retain the other days' material resources and room collision untouched.
	for old in _originals:
		if is_instance_valid(old):old.mesh=_originals[old]
	_originals.clear()
	if is_instance_valid(_void):_void.queue_free()
