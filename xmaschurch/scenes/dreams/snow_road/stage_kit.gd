extends Node3D
## Scene-scale helpers shared only by the last dream. Distances in metres.
const Actor := preload("res://scenes/dreams/snow_road/tableau_actor.gd")
const Swing := preload("res://scenes/dreams/snow_road/memory_swing.gd")
const Phone := preload("res://scenes/dreams/dream_2_phone.gd")
const APARTMENT := preload("res://scenes/dreams/dream_1/apartment.tscn")
const DRESS := "res://assets/world_rework_art/final_rooms/"
const BLOCK := "res://assets/world_rework_art/dream_1/"
const PROP := "res://assets/models/kitchen_props/"
const OLD := "res://assets/models/psx_furniture_clean/PSX_Furniture_1_Clean_GLB/GLB_Photo/"
const CEM := "res://assets/models/winter_cemetery/"
const FIR := "res://assets/retroworld/3D_Retro_World 0.01/GLTF/Vegetation/Trees/Douglas Fir/Douglas_Fir_A.glb"
const THERMOS := "res://assets/retroworld/3D_Retro_World 0.01/GLTF/Props/Camp/ThermalBottle.glb"
var materials := {}
var loaded := {}
var bounds := {}

func group(p:Node3D,n:String,at:=Vector3.ZERO,ry:=0.) -> Node3D:
	var a:=Node3D.new()
	a.name=n
	a.position=at
	a.rotation.y=ry
	p.add_child(a)
	return a

func surface(c:String,metal:=0.,glow:=0.) -> Material:
	var key:=[c,metal,glow]
	if materials.has(key): return materials[key]
	var m:=StandardMaterial3D.new()
	m.albedo_color=Color(c)
	m.metallic=metal
	m.roughness=.78 if metal<.3 else .42
	if glow>0:
		m.emission_enabled=true
		m.emission=Color(c)
		m.emission_energy_multiplier=glow
	materials[key]=m
	return m

func mesh_node(p:Node3D,n:String,m:Mesh,at:Vector3,mat:Material=null) -> MeshInstance3D:
	var b:=MeshInstance3D.new()
	b.name=n
	b.mesh=m
	b.position=at
	b.material_override=mat
	p.add_child(b)
	return b

func box(p:Node3D,n:String,at:Vector3,size:Vector3,m:Material) -> MeshInstance3D:
	var shape:=BoxMesh.new()
	shape.size=size
	return mesh_node(p,n,shape,at,m)

func solid(p:Node3D,n:String,at:Vector3,size:Vector3) -> StaticBody3D:
	var body:=StaticBody3D.new()
	body.name=n
	body.position=at
	var col:=CollisionShape3D.new()
	var shape:=BoxShape3D.new()
	shape.size=size
	col.shape=shape
	body.add_child(col)
	p.add_child(body)
	return body

func orb(p:Node3D,n:String,at:Vector3,r:float,m:Material) -> MeshInstance3D:
	var sh:=SphereMesh.new()
	sh.radius=r
	sh.height=2.*r
	sh.radial_segments=12
	sh.rings=5
	return mesh_node(p,n,sh,at,m)

func stick(p:Node3D,a:Vector3,b:Vector3,width:float,m:Material) -> MeshInstance3D:
	var k:=box(p,"Strut",(a+b)*.5,Vector3(width,a.distance_to(b),width),m)
	k.quaternion=Quaternion(Vector3.UP,a.direction_to(b))
	return k

func lamp(p:Node3D,n:String,at:Vector3,hue:String,power:float,radius:float,cast:=false) -> OmniLight3D:
	var l:=OmniLight3D.new()
	l.name=n
	l.position=at
	l.light_color=Color(hue)
	l.light_energy=power
	l.omni_range=radius
	l.omni_attenuation=1.35
	l.shadow_enabled=cast
	p.add_child(l)
	return l

func lettering(p:Node3D,n:String,t:String,at:Vector3,pixel:float,colour:String) -> Label3D:
	var l:=Label3D.new()
	l.name=n
	l.position=at
	l.pixel_size=pixel
	l.font_size=48
	l.text=t
	l.modulate=Color(colour)
	l.outline_size=0
	l.double_sided=false
	l.shaded=true
	p.add_child(l)
	return l

func model(p:Node3D,n:String,path:String,at:Vector3,height:float,ry:=0.) -> Node3D:
	var pivot:=group(p,n,at,ry)
	if not loaded.has(path): loaded[path]=load(path)
	var ps:PackedScene=loaded[path]
	if ps==null: return pivot
	var obj:=ps.instantiate() as Node3D
	pivot.add_child(obj)
	pivot.set_meta(&"dream3_source",path)
	pivot.set_meta(&"target_height_m",height)
	var tree_samples:=PackedVector3Array()
	if path==FIR:
		for lod in obj.find_children("A_LOD*", "Node3D", true, false):
			if str(lod.name)!="A_LOD0":lod.free()
		for m in obj.find_children("*","MeshInstance3D",true,false):
			var transform_in_holder:Transform3D=pivot.global_transform.affine_inverse()*m.global_transform
			for surface_index in m.mesh.get_surface_count():
				var points:PackedVector3Array=m.mesh.surface_get_arrays(surface_index)[Mesh.ARRAY_VERTEX]
				for point in points:tree_samples.append(transform_in_holder*point)
	# Furniture, drifting souvenirs and coats are memories; the playable lane,
	# phone pedestal and glass have explicit level-owned physical boundaries.
	for passenger in obj.find_children("*","CollisionObject3D",true,false):
		passenger.collision_layer=0
		passenger.collision_mask=0
	if not bounds.has(path):
		var merged:=AABB()
		var got_bounds:=false
		var geo:=obj.find_children("*","MeshInstance3D",true,false)
		if obj is MeshInstance3D:geo.push_front(obj)
		for item in geo:
			if not item.mesh:continue
			# The GLB root can carry its own rotation, scale and pivot. Bounds
			# belong to the holder, not to the scaled GLB's local coordinate system.
			var tf:Transform3D=pivot.global_transform.affine_inverse()*item.global_transform
			var a:AABB=tf*item.get_aabb()
			merged=merged.merge(a) if got_bounds else a
			got_bounds=true # flat wall/rug meshes count too
		bounds[path]=merged
	var bd:AABB=bounds[path]
	var divisor:=bd.size.y
	# Decorative flat cards use width when Y really has no authored extent;
	# don't multiply them by thousands or send the local projection through NaN.
	if divisor<.0001:divisor=maxf(bd.size.x,bd.size.z)
	if divisor>.00001:
		var k:=height/divisor
		obj.scale*=k
		var origin:=Vector3(bd.get_center().x,bd.position.y,bd.get_center().z)
		if path==FIR and not tree_samples.is_empty():
			# Foliage can lean; ground the asset by the actual foot of the trunk.
			var total:=Vector3.ZERO
			var count:=0
			for point in tree_samples:
				if point.y<bd.position.y+bd.size.y*.065:
					total+=point;count+=1
			if count>0:
				origin.x=total.x/count;origin.z=total.z/count
			var radii:=PackedFloat32Array()
			radii.resize(20)
			for point in tree_samples:
				var band:=clampi(floori((point.y-origin.y)/bd.size.y*20.),0,19)
				var radial:=Vector2(point.x-origin.x,point.z-origin.z).length()*k
				radii[band]=maxf(radii[band],radial)
			pivot.set_meta(&"fir_radii",radii)
		obj.position=(obj.position-origin)*k
	return pivot

func shadow_actor(p:Node3D,n:String,role:int,at:Vector3,size:=1.,lean:=0.,frame:=2) -> Node3D:
	var actor:=Actor.new()
	actor.role=role
	actor.position=at
	actor.name=n
	actor.scale=Vector3.ONE*size
	actor.alternate_lean=lean
	actor.next_pose=frame
	p.add_child(actor)
	return actor

func star(p:Node3D,n:String,at:Vector3,r:float) -> Node3D:
	var a:=group(p,n,at)
	# Five embossed brass rays, not a UI icon.
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 10:
		var ang:=PI*.5 + i*TAU/10.
		var b:=ang+TAU/10.
		var rad:=r if i%2==0 else .42*r
		var rr:=.42*r if i%2==0 else r
		st.add_vertex(Vector3(0,0,.045))
		st.add_vertex(Vector3(cos(b)*rr,sin(b)*rr,0))
		st.add_vertex(Vector3(cos(ang)*rad,sin(ang)*rad,0))
	st.generate_normals()
	var m:=StandardMaterial3D.new()
	m.albedo_color=Color("ffd077")
	m.emission_enabled=true
	m.emission=Color("c98137")
	m.emission_energy_multiplier=.65
	m.metallic=.55
	m.roughness=.32
	m.cull_mode=BaseMaterial3D.CULL_DISABLED
	mesh_node(a,"EmbossedStar",st.commit(),Vector3.ZERO,m)
	return a

func sound(p:Node3D,n:String,path:String,at:Vector3,db:float,reach:float,repeating:=false) -> AudioStreamPlayer3D:
	var a:=AudioStreamPlayer3D.new()
	a.name=n
	a.stream=load(path)
	a.position=at
	a.volume_db=db
	a.unit_size=3.
	a.max_distance=reach
	p.add_child(a)
	if repeating: a.finished.connect(a.play)
	return a

func room(p:Node3D) -> Node3D:
	# A cutaway of the *same* PackedScene; the furniture and architecture retain
	# their authoring transforms. Strip story scripts/actors, not another layout.
	var apt:=APARTMENT.instantiate() as Node3D
	apt.set_script(null)
	for ch in apt.get_children():
		var key:=str(ch.name)
		if key in ["FloorMain","FloorHall","CeilingMain","CeilingHall","WallNorth","WallSouth","PartitionNorth","PartitionSouth","PartitionLintel","Sofa","TV","Rug","WestDresser","CeilingLamp","SkirtN","SkirtS","CasingLeft","CasingRight","CasingTop","ServiceRooms"]:
			if key=="TV":
				for cc in ch.get_children():
					if cc is Light3D: cc.free()
		else: ch.free()
	# Original room contains collisions for its corridors and kitchen, which
	# cross the dream road once the far walls become a cutaway. Retain the
	# original visual transforms; the route owns its own walkable bounds.
	for body in apt.find_children("*","CollisionObject3D",true,false):
		body.collision_layer=0
		body.collision_mask=0
	p.add_child(apt)
	# Local -X is the entrance; the original partition doorway is centred at
	# local z≈-1. Replace only the far blind end with jambs on the same axis.
	var wallmesh=(apt.get_node("WallNorth/Mesh") as MeshInstance3D).mesh
	var wallmat:Material=wallmesh.surface_get_material(0)
	box(apt,"ExitWallLeft",Vector3(4.21,1.33,-1.91),Vector3(.16,2.66,.45),wallmat)
	box(apt,"ExitWallRight",Vector3(4.21,1.33,.87),Vector3(.16,2.66,2.21),wallmat)
	box(apt,"ExitLintel",Vector3(4.21,2.45,-.98),Vector3(.16,.42,1.52),wallmat)
	return apt
