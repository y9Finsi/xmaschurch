extends RefCounted
## Small, local, reusable props; no edits to imported materials or geometry.
static func paint(col:Color, rough := .7, metal := .0, glow := .0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color=col
	m.roughness=rough
	m.metallic=metal
	if glow>0.:
		m.emission_enabled=true
		m.emission=col
		m.emission_energy_multiplier=glow
	return m
static func mesh(parent:Node3D, label:String, what:Mesh, at:Vector3, mat:Material) -> MeshInstance3D:
	var v:=MeshInstance3D.new()
	v.name=label
	v.mesh=what
	v.position=at
	v.material_override=mat
	parent.add_child(v)
	return v
static func box(p:Node3D,label:String,at:Vector3,size:Vector3,m:Material) -> MeshInstance3D:
	var b:=BoxMesh.new()
	b.size=size
	return mesh(p,label,b,at,m)
static func ball(p:Node3D,label:String,at:Vector3,r:float,h:float,m:Material) -> MeshInstance3D:
	var s:=SphereMesh.new()
	s.radial_segments=16
	s.rings=7
	s.radius=r
	s.height=h
	return mesh(p,label,s,at,m)
static func cyl(p:Node3D,label:String,at:Vector3,r:float,h:float,m:Material) -> MeshInstance3D:
	var s:=CylinderMesh.new()
	s.radial_segments=12
	s.rings=0
	s.top_radius=r
	s.bottom_radius=r
	s.height=h
	return mesh(p,label,s,at,m)
static func rod(p:Node3D,label:String,a:Vector3,b:Vector3,r:float,m:Material) -> MeshInstance3D:
	var d:=b-a
	var n:=cyl(p,label,(a+b)*.5,r,maxf(.001,d.length()),m)
	if d.length_squared()>.000001: n.quaternion=Quaternion(Vector3.UP,d.normalized())
	return n
static func sound(p:Node3D,stream:AudioStream,at:Vector3,db:float,pitch:=1.,reach:=12.) -> void:
	if not p.is_inside_tree():return
	var a:=AudioStreamPlayer3D.new()
	a.stream=stream
	a.volume_db=db
	a.pitch_scale=pitch
	a.max_distance=reach
	a.unit_size=2.
	p.add_child(a)
	a.global_position=at
	a.finished.connect(a.queue_free)
	a.play()
