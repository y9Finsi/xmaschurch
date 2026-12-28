extends StaticBody3D
## Low steel roundabout: tyre-side walkway stays clear; axial hub, deck planks,
## and handrail are independently surfaced rather than one metallic texture.
const IRON:=preload("res://assets/materials/finish_library/forged_iron.tres")
const TIMBER:=preload("res://assets/materials/finish_library/porch_timber.tres")
const PIGMENT:=preload("res://assets/materials/panelka_pack/balcony_steel.tres")
var rotor:Node3D
var omega:=0.
func _ready()->void:
	rotor=Node3D.new();rotor.name="TurningPlatform";add_child(rotor)
	_beam(self,Vector3(0,.01,0),Vector3(0,.42,0),.08,IRON)
	for i in range(-4,5):
		var x:=i*.205;var half:=sqrt(maxf(.02,1.02*1.02-x*x))
		var m:=BoxMesh.new();m.size=Vector3(.191,.075,half*2.);var n:=MeshInstance3D.new();n.mesh=m;n.material_override=TIMBER;n.position=Vector3(x,.31,0);rotor.add_child(n)
	for i in 16:
		var a:=TAU*i/16.;var b:=a+TAU/16.
		_beam(rotor,_rim(a,.27,1.01),_rim(b,.27,1.01),.035,IRON)
	for i in 3:
		var a:=TAU*i/3.;var a0:=_rim(a-.31,.34,.83);var a1:=_rim(a+.31,.34,.83)
		_beam(rotor,a0,a0+Vector3.UP*.61,.029,PIGMENT);_beam(rotor,a1,a1+Vector3.UP*.61,.029,PIGMENT)
		_beam(rotor,a0+Vector3.UP*.61,a1+Vector3.UP*.61,.029,PIGMENT)
		_beam(rotor,_rim(a,.35,.30),_rim(a,.72,.83),.022,IRON)
	var col:=CollisionShape3D.new();var sh:=CylinderShape3D.new();sh.radius=1.03;sh.height=.32;col.shape=sh;col.position.y=.17;add_child(col)
	# Seamless rest (not a motor that spins by itself). Interact to nudge it.
	set_process(false)
func _rim(a:float,y:float,r:float)->Vector3:return Vector3(cos(a)*r,y,sin(a)*r)
func _beam(host:Node3D,a:Vector3,b:Vector3,r:float,mat:Material)->void:
	var m:=CylinderMesh.new();m.top_radius=r;m.bottom_radius=r;m.height=a.distance_to(b);m.radial_segments=7;m.rings=0
	var n:=MeshInstance3D.new();n.mesh=m;n.material_override=mat;n.position=(a+b)*.5;n.quaternion=Quaternion(Vector3.UP,(b-a).normalized());host.add_child(n)
func get_prompt()->String:return "[E] Толкнуть карусель"
func interact(_actor:Node=null)->void:
	omega=minf(omega+.66,1.20);set_process(true)
func _process(delta:float)->void:
	rotor.rotate_y(omega*delta);omega*=exp(-.85*delta)
	if omega<.013:omega=0.;set_process(false)
