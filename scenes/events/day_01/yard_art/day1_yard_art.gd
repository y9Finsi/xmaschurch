extends Node3D
## Day 1 presentation only. Marker positions and stable public methods are the
## contract with YardRoutine; this scene never counts tasks or owns interaction.
const DRIFT := preload("res://assets/world_rework_art/final_rooms/yard_drift.glb")
const LIMB := preload("res://assets/world_rework_art/final_rooms/yard_branch.glb")
const PAIL := preload("res://assets/world_rework_art/final_rooms/bucket.glb")
const Woodwork := preload("res://scenes/dreams/dream_0/woodwork_art.gd")
const SPADE := preload("res://scenes/events/day_01/yard_art/snow_shovel.glb")
const ROPE_TEXTURE := preload("res://assets/textures/finish_library/wood.png")
const SNOW := preload("res://assets/materials/grounds/snow.tres")
const STONE := preload("res://assets/materials/grounds/well_limestone.tres")
const LAMP := preload("res://assets/final_church_assets/snow_bracket_lantern.glb")
const FINISH := preload("res://scenes/church/opaque_fixture_finish.gd")
const WOOD := preload("res://assets/materials/grounds/yard_wood.tres")

var _spade_finish := ShaderMaterial.new()
var _rope: MeshInstance3D
var _water := ShaderMaterial.new()
var _placed: Node3D
var _splits: Array[Node3D] = []
var _pile: Array[Node3D] = []

func _ready() -> void:
	_spade_finish.shader=preload("res://scenes/events/day_01/yard_art/tool_finish.gdshader")
	_spade_finish.set_shader_parameter("original",preload("res://scenes/events/day_01/yard_art/snow_shovel_shovel_paint.png"))
	_spade_finish.set_shader_parameter("chip_detail",preload("res://assets/textures/final_world/rusty_iron_n.png"))
	_water.shader=preload("res://scenes/events/day_01/yard_art/well_water.gdshader")
	for i in 3:
		var n := get_node("Snow%d" % [i+1])
		_obj(n,DRIFT,Vector3(0,-.045,0),[Vector3(.86,.93,.65),Vector3(.67,1.02,.64),Vector3(.84,.92,.61)][i],[.29,-.27,.66][i],SNOW)
	_swept_bank($EastDriftOuter,false)
	_swept_bank($EastDriftInner,true)
	# Old growth branch assets make the two carried limbs visibly thicker than brush.
	for i in 4:
		var branch := get_node("Branch%d" % [i+1])
		var s: Vector3 = [Vector3(.22,.30,.36),Vector3(.27,.32,.35),Vector3(.43,.55,.62),Vector3(.40,.52,.66)][i]
		_forked(branch,Vector3(0,-.012,0),s,[.46,-.68,-.38,.72][i])
	for i in 3:
		var twig := _forked($BranchPile,Vector3(-.07*i,.04*i, .18*i-.13),Vector3(.23 if i==0 else .42,.46,.46),[.21,-.11,.05][i])
		if i>0: _pile.append(twig)
	var spade:=_obj($Shovel,SPADE,Vector3.ZERO,Vector3.ONE,0.,_spade_finish)
	spade.basis=(Basis(Vector3.RIGHT,-.43)*Basis(Vector3.BACK,-.14)*Basis(Vector3.UP,-1.04)).scaled_local(Vector3.ONE*1.14)
	# A low rack of two stakes provides support. The shovel stays silhouetted
	# against snow on the approach, not the taller brown shelter upright.
	var rack:=Node3D.new()
	rack.name="Tool rack"
	add_child(rack)
	rack.position=$Shovel.position+Vector3(.21,0,-.14)
	for offset in [-.46,.46]:
		var stake:=_cyl(rack,Vector3(offset,.31,0),.045,.035,.66,WOOD,7)
		stake.rotation.z=.035 if offset<0. else -.03
	var bar:=_cyl(rack,Vector3(0,.565,.015),.045,.040,1.08,WOOD,8)
	bar.rotation.z=PI/2
	# The church's own iron-and-amber bracket marks the work corner; the low
	# rack can be seen across the garden without a floating icon or outline.
	var lamp:=_obj(self,LAMP,Vector3(20.12,1.11,9.81),Vector3.ONE*.75,-.82)
	FINISH.apply_local(lamp,FINISH.LANTERN)
	var wick:=OmniLight3D.new()
	wick.name="Work corner lantern glow"
	wick.light_color=Color("#ffce8b")
	wick.light_energy=1.22
	wick.omni_range=3.0
	wick.omni_attenuation=1.08
	wick.light_specular=.18
	wick.shadow_enabled=false
	add_child(wick)
	wick.position=lamp.to_global(Vector3(0,.28,.54))
	_build_woodwork()
	_build_well()
	set_branch_pile(0)
	set_split_count(0)
	set_block_log(false)
	set_well_progress(0)
	# Only the well subtree owns the live shaft/gear; the canonical masonry
	# and collider stay in the shared world even when this branch is hidden.
	$Well.add_to_group(&"interactive_well_art")
	$Well.visibility_changed.connect(_refresh_well_dressing)
	_refresh_well_dressing()

func _exit_tree() -> void:
	# After removal/reparent, rescan the group in its new scene-tree state.
	get_tree().call_group_flags(SceneTree.GROUP_CALL_DEFERRED | SceneTree.GROUP_CALL_UNIQUE, &"shared_well_dressing", &"_sync_well_visual")

func _refresh_well_dressing() -> void:
	get_tree().call_group(&"shared_well_dressing", &"_sync_well_visual")

func _obj(parent: Node, scene: PackedScene, at: Vector3, sz: Vector3, yaw := 0.0, mat: Material = null) -> Node3D:
	var o := scene.instantiate() as Node3D
	parent.add_child(o)
	o.position = at
	o.scale = sz
	o.rotation.y = yaw
	if mat:
		for m: MeshInstance3D in o.find_children("*","MeshInstance3D",true,false):
			m.material_override = mat
	return o

func _forked(parent:Node,at:Vector3,s:Vector3,yaw:float) -> Node3D:
	var joint:=Node3D.new()
	parent.add_child(joint)
	joint.position=at
	joint.rotation.y=yaw
	_obj(joint,LIMB,Vector3.ZERO,s)
	_obj(joint,LIMB,Vector3(.68*s.x,.045*s.y,.35*s.x),Vector3(s.x*.38,s.y*.36,s.z*.42),-.81)
	_obj(joint,LIMB,Vector3(-.74*s.x,.05*s.y,-.25*s.x),Vector3(s.x*.31,s.y*.25,s.z*.30),.63)
	return joint

func _swept_bank(p: Node3D, wall: bool) -> void:
	# Cross sections run from the brick threshold out into the yard. The heel
	# and windblown apron are separately shovellable but share one wind line.
	var cols:=15
	var rows:=8
	var grid:=PackedVector3Array()
	var pigment:=PackedColorArray()
	for j in rows:
		var v:=j/float(rows-1)
		for i in cols:
			var u:=i/float(cols-1)
			var side:=pow(maxf(0.,sin(PI*u)),.52)
			var x:=lerpf(-1.13,1.035,u) if wall else lerpf(-1.18,1.10,u)
			var tail:=sin(u*PI*3.15+.7)*.065+sin(u*PI*6.2)*.033
			var back:float=(-.73+tail*.25) if wall else (-.53+.13*u+tail)
			var front:float=(.24+.40*side+tail+.15*u) if wall else (.22+.40*side+tail-.13*u)
			var z:=lerpf(back,front,v)
			x+=v*(.09 if wall else -.29)
			var h:float
			if wall:
				# Drifts bank higher beside the jamb than in its sheltered centre.
				var crest:=.67+.19*exp(-pow((u-.65)/.25,2))+.07*sin(5*u)
				h=side*crest*pow(1.-v,.88)
				h+=side*.048*sin(8.4*u+6.8*v)*sin(v*PI)
			else:
				var heel:=.37+.13*sin(u*PI*1.6)
				h=side*heel*pow(1.-v,.82)
				h+=side*.047*sin(10.*u+7.*v)*sin(v*PI)
			h=maxf(0.,h)
			# Follow the existing landing and sloping approach. Without this
			# seat a hard triangle of paving sticks up through the thin tail.
			var wz:=p.position.z+z
			var pavement:=.198*(1.-smoothstep(3.68,4.58,wz))
			var wx:=p.position.x+x
			pavement*=smoothstep(6.26,6.34,wx)*(1.-smoothstep(8.65,8.72,wx))
			grid.push_back(Vector3(x,pavement+h-.029,z))
			var shade:=.935+.05*side+.012*sin(14.*u+8.*v)
			pigment.push_back(Color(shade,shade*.995,1.0))
	var tool:=SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in rows-1:
		for i in cols-1:
			var k:=j*cols+i
			for idx in [k,k+1,k+cols,k+1,k+cols+1,k+cols]:
				tool.set_color(pigment[idx]);tool.set_uv(Vector2(grid[idx].x,grid[idx].z));tool.add_vertex(grid[idx])
	for i in cols-1:
		var a:=grid[i]
		var b:=grid[i+1]
		var low_a:=Vector3(a.x,-.052,a.z)
		var low_b:=Vector3(b.x,-.052,b.z)
		for vtx in [a,low_b,b,a,low_a,low_b]:
			tool.set_color(Color(.90,.93,.98));tool.set_uv(Vector2(vtx.x,vtx.y));tool.add_vertex(vtx)
	tool.generate_normals()
	tool.index()
	var mat:=SNOW.duplicate() as ShaderMaterial
	mat.set_shader_parameter("inherit_vertex_color",true)
	var surface:=_mesh(p,tool.commit(),Vector3.ZERO,mat)
	surface.name="Snow against threshold" if wall else "Windblown apron"

func _mesh(p: Node, m: Mesh, at: Vector3, mat: Material) -> MeshInstance3D:
	var inst := MeshInstance3D.new()
	inst.mesh = m
	inst.material_override = mat
	p.add_child(inst)
	inst.position = at
	return inst

func _cyl(p: Node, at: Vector3, bottom: float, top: float, h: float, mat: Material, sides := 12) -> MeshInstance3D:
	var m := CylinderMesh.new()
	m.bottom_radius = bottom
	m.top_radius = top
	m.height = h
	m.radial_segments = sides
	m.rings = 0
	return _mesh(p,m,at,mat)

func _round(p: Node, r: float, h: float, base: float = 0.0) -> Node3D:
	return Woodwork.piece(p,Woodwork.LOG,Vector3(2*r,h,2*r),Vector3(0,base,0))

func _axe(p: Node3D, held: bool) -> Node3D:
	if held:
		return Woodwork.held_axe(p)
	var axe := Woodwork.HATCHET.instantiate() as Node3D
	axe.name = "EmbeddedHatchet"
	p.add_child(axe)
	var cut_point: Vector3 = $ChopBlock.to_global(Vector3(-.085,.57-.018,-.015))
	Woodwork.embedded_axe(axe,cut_point,Vector3(-.94,-.23,-.24),Woodwork.HELD_SCALE)
	return axe

func _build_woodwork() -> void:
	var block := Woodwork.piece($ChopBlock,Woodwork.STUMP,Vector3(.62,.57,.62))
	block.name = "ChoppingBlockWood"
	_axe($Axe,false)
	for i in 4:
		var holder := get_node("Logs/Log%d" % [i+1])
		var r: float = [.128,.145,.116,.132][i]
		var log_ := _round(holder,r,.46+.025*i)
		log_.rotation = Vector3(PI*.5,[.25,-.23,.67,-.50][i],0.)
		log_.position=Vector3(0,r,-.22)
	_placed = _round($ChopBlock,.136,.48)
	_placed.name="PlacedLog"
	_placed.position.y=.57
	for i in 8:
		var tier: int = i/4
		var billet := Woodwork.piece($Stack,Woodwork.SPLIT,Vector3(.52+.024*(i%3),.104,.145),Vector3(.12*tier,.104*tier,(i%4-.5)*.164-.18*tier))
		billet.rotation.y=.055*(i%3)-.045
		_splits.append(billet)
	# Real wood slivers from the same cut mesh, not whole uncut logs.
	for i in 6:
		var th := i*2.39996
		var m := Woodwork.piece($ChopBlock,Woodwork.SPLIT,Vector3(.10+.018*(i%3),.018,.042),Vector3(cos(th)*(.41+.028*i),.003,sin(th)*(.41+.025*i)))
		m.rotation.y=th+.27

func axe_strike_pose(held: Node3D) -> Transform3D:
	# The real placed log has a base-centred unit-height mesh; transformed
	# geometry gives the actual cut contact, including the block's elevation.
	var target: Vector3 = _placed.to_global(Vector3(0.,1.,0.)) if is_instance_valid(_placed) else $ChopBlock.to_global(Vector3(0.,.57,0.))
	return Woodwork.strike_pose(held,target - Vector3.UP*.018)

func axe_swing_step(progress: float, held: Node3D, start: Transform3D) -> void:
	# Keep contact accurate if the player changes position/look during the
	# original swing. The grip remains the same measured shaft point.
	if is_instance_valid(held):
		held.transform = start.interpolate_with(axe_strike_pose(held),clampf(progress,0.,1.))

func axe_windup_pose() -> Transform3D:
	return Woodwork.windup_pose()

func _build_well() -> void:
	# Back-facing lining runs below the real ground aperture; flared at the collar.
	var liner := STONE.duplicate() as ShaderMaterial
	liner.set_shader_parameter("tint",Color(.43,.46,.475))
	liner.set_shader_parameter("sky_bounce",.018)
	var shaft := CylinderMesh.new()
	shaft.height=3.55
	shaft.top_radius=.651
	shaft.bottom_radius=.623
	shaft.cap_top=false
	shaft.cap_bottom=false
	shaft.flip_faces=true
	shaft.radial_segments=24
	shaft.rings=0
	_mesh($Well/Shaft,shaft,Vector3(0,-1.54,0),liner)
	_cyl($Well/Shaft,Vector3(0,-2.76,0),.648,.648,.015,_water,24)
	var fill := OmniLight3D.new()
	fill.position=Vector3(-.19,-1.18,.34)
	fill.light_color=Color("#a1bbc4")
	fill.light_energy=.35
	fill.omni_range=3.1
	fill.light_specular=.12
	fill.shadow_enabled=false
	$Well/Shaft.add_child(fill)
	var rope_mat := StandardMaterial3D.new()
	rope_mat.albedo_texture=ROPE_TEXTURE
	rope_mat.albedo_color=Color("#b8ac91")
	rope_mat.roughness=.98
	rope_mat.texture_filter=BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	_rope=_cyl($Well,Vector3.ZERO,.014,.014,1.,rope_mat,7)
	_rope.name="Hauling rope"
	_bucket($Well/Bucket)
	# Sweat-polished handwheel drum, with a simple side crank on the finished shaft.
	var drum := _cyl($Well,Vector3(.13,1.62,0),.095,.095,.25,WOOD,12)
	drum.rotation.z=PI/2
	var crank := _cyl($Well,Vector3(.935,1.51,0),.025,.025,.22,WOOD,8)
	crank.rotation.x=-.16
	var pin := _cyl($Well,Vector3(.998,1.41,.018),.022,.026,.14,WOOD,9)
	pin.rotation.z=PI/2

func _bucket(p: Node) -> void:
	_obj(p,PAIL,Vector3.ZERO,Vector3.ONE,.03)
	_cyl(p,Vector3(0,.284,0),.134,.14,.008,_water,18)

func set_snow_remaining(index: int, holds_left: int) -> void:
	if index==4:
		$EastDriftOuter.visible=holds_left>=2
		$EastDriftInner.visible=holds_left>=1
	elif index>=1 and index<=3:
		get_node("Snow%d"%index).visible=holds_left>0

func set_source_visible(id: StringName, show_: bool) -> void:
	var s:=String(id)
	var root:=get_node_or_null(("Logs/"+s) if s.begins_with("Log") else s)
	if root is Node3D:root.visible=show_

func set_branch_pile(count: int) -> void:
	for i in _pile.size(): _pile[i].visible=i<count

func set_split_count(count: int) -> void:
	for i in _splits.size(): _splits[i].visible=i<2*count

func set_block_log(show_: bool) -> void:
	if _placed:_placed.visible=show_

func set_well_progress(t: float) -> void:
	if not _rope:return
	t=clampf(t,0.,1.)
	var top: Vector3 = $Well/RopeTop.position
	var p: Vector3 = Vector3(.13,-2.67,.014).lerp(Vector3(.13,.866,.014),t)
	p.z+=.77*smoothstep(.88,1.,t)
	$Well/Bucket.position=p
	var hook:=p+Vector3.UP*.544
	var line:=top-hook
	_rope.position=(top+hook)*.5
	_rope.basis=Basis(Quaternion(Vector3.UP,line.normalized())).scaled_local(Vector3(1,line.length(),1))

func set_bucket_visible(show_: bool) -> void:
	$Well/Bucket.visible=show_
	if _rope:_rope.visible=show_

func make_held_item(id: StringName) -> Node3D:
	var held:=Node3D.new()
	held.name="Held"+String(id)
	match String(id):
		"Shovel":
			var s:=_obj(held,SPADE,Vector3(-.09,.27,-.33),Vector3.ONE*.79,-.62,_spade_finish)
			s.rotation=Vector3(-.32,-.62,2.96)
		"Axe": _axe(held,true)
		"Bucket":
			_bucket(held)
			held.scale=Vector3.ONE*.80
			held.position=Vector3(.0,-.31,.0)
		_:
			if String(id).begins_with("Branch"):
				var branch:=_forked(held,Vector3(-.02,-.035,-.16),Vector3(.28,.39,.46),-1.0)
				branch.rotation.z=.18
			elif String(id).begins_with("Log"):
				var log_:=_round(held,.108,.41)
				log_.rotation=Vector3(-1.14,-.32,.61)
	return held
