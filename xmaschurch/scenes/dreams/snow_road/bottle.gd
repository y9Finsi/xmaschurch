extends "res://scenes/dreams/snow_road/stage_kit.gd"
## Genuinely walk-up 3D shell, not a background sprite. Family is world-upright.
const WradContact:=preload("res://scenes/dreams/snow_road/wrad_glass_contact.gd")
const GLASS_PROFILE:=[Vector2(7.4,0),Vector2(8,.7),Vector2(8,2.1),Vector2(7.88,31.),Vector2(7.78,35.),Vector2(7.33,36.4),Vector2(6.26,38.2),Vector2(3.3,40.3),Vector2(2.14,41.4),Vector2(2.,48.4),Vector2(2.21,49.),Vector2(2.20,50.1),Vector2(1.94,50.4)]
const WATER_RATE:=.044 # One circulation, shared by the solid memories and its faster silt.
var orbit:Node3D
var _current:Array[SubmergedMemory]=[]
var _silt:MultiMeshInstance3D
var child:Node3D
var hand:Node3D
var reaching:Node3D
var shards:Array[Node3D]=[]
var glass_block:StaticBody3D
var phase:=0.
var _glass_reflection: ReflectionProbe
var _real_glass: MeshInstance3D
var _glaze: ShaderMaterial
var _label: MeshInstance3D
var _paper: ShaderMaterial
var _family: Node3D
var _wife_behind_glass: Node3D
var _held_star: Node3D
var _porch: OmniLight3D
var _porch_bulb: StandardMaterial3D
var _reveal_parts: Array[Node3D]=[]
var _reveal_meshes:Array[GeometryInstance3D]=[]
var _reveal_lamps:Array=[]
var _family_meshes:Array[GeometryInstance3D]=[]
var _bottle_reveal:=0.
var _retiring:=0.
var _souvenirs:Array[GeometryInstance3D]=[]
var _paper_read:=0.
var _flotsam_read:=0.
var _faces_read:=0.
var _silhouette_read:=.04
var _glass_read:=0.
var _optical_ready:=false

class SubmergedMemory:
	var node:Node3D
	var rest:Vector3
	var angle:float
	var radius:float
	var y:float
	var lift:float
	var eddy:float
	var width:float
	var limit:float
	var pin:bool

func shell_mesh() -> ArrayMesh:
	var profile:=GLASS_PROFILE
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ring in profile.size()-1:
		for i in 64:
			for k in [[0,0],[1,0],[0,1],[0,1],[1,0],[1,1]]:
				var slot:=i+int(k[1])
				var layer:=ring+int(k[0])
				var a:=float(slot)*TAU/64.
				var pr:Vector2=profile[layer]
				var axis:=Vector3(sin(a),0,cos(a))
				var low:Vector2=profile[maxi(0,layer-1)]
				var high:Vector2=profile[mini(profile.size()-1,layer+1)]
				st.set_normal((axis+Vector3.UP*(low.x-high.x)/maxf(.02,high.y-low.y)).normalized())
				st.set_uv(Vector2(slot/64.,pr.y/51.))
				st.add_vertex(axis*pr.x+Vector3.UP*pr.y)
	return st.commit()

func _ready() -> void:
	var body:=group(self,"TiltedBottle",Vector3(0,-.6,0))
	body.rotation.z=deg_to_rad(16.5)
	var glaze:=ShaderMaterial.new()
	glaze.shader=preload("res://scenes/dreams/snow_road/bottle_glass.gdshader")
	glaze.render_priority=125
	_glaze=glaze
	var wall:=mesh_node(body,"BlownGlass",shell_mesh(),Vector3.ZERO,glaze)
	_real_glass=wall
	wall.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var cap:=CylinderMesh.new()
	cap.top_radius=2.23
	cap.bottom_radius=2.23
	cap.height=2.1
	cap.radial_segments=60
	mesh_node(body,"CrimpedCap",cap,Vector3(0,50.6,0),surface("7a5943",.65))
	for y in [49.68,50.,51.5]:
		var ridge:=TorusMesh.new()
		ridge.inner_radius=2.18
		ridge.outer_radius=2.29
		ridge.rings=60
		ridge.ring_segments=6
		mesh_node(body,"CapRidge",ridge,Vector3(0,y,0),surface("977c53",.65))
	# Paper follows the curvature; leave all of the lowest 5m clear of text.
	var paper:=SurfaceTool.new()
	paper.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in 24:
		for corner in [[0,0],[0,1],[1,0],[1,0],[0,1],[1,1]]:
			var u:float=(j+int(corner[0]))/24.
			var ang:=lerpf(-.79,.79,u)
			paper.set_normal(Vector3(sin(ang),0,cos(ang)))
			paper.set_uv(Vector2(u,1.-int(corner[1])))
			paper.add_vertex(Vector3(7.98*sin(ang),9.1+6.25*int(corner[1])+.10*sin(u*38.),7.98*cos(ang)))
	paper.generate_normals()
	var label_mat:=ShaderMaterial.new()
	label_mat.shader=preload("res://scenes/dreams/snow_road/bottle_label.gdshader")
	label_mat.render_priority=126
	label_mat.set_shader_parameter("water_mark",preload("res://assets/dream3/bottle_label.svg"))
	_paper=label_mat
	_label=mesh_node(body,"FadedLabel",paper.commit(),Vector3.ZERO,label_mat)
	
	
	var collar:=CylinderMesh.new()
	collar.top_radius=8.
	collar.bottom_radius=8.
	collar.height=.10
	mesh_node(self,"PuntUnderSnow",collar,Vector3(0,-.14,0),surface("344940",.4))
	orbit=group(body,"MemoriesInTheCurrent")
	var things:=[OLD+"sofa_floral_2seat.glb",THERMOS,OLD+"tv_cabinet_crt.glb",BLOCK+"olego_open_garage_bay.glb",DRESS+"bed.glb",BLOCK+"cortino_panelak_1.glb",FIR,"res://assets/dream3/bus_stop.glb"]
	for i in 27:
		var a:=i*1.06
		var y:=1.22+.69*i+.0354*i*i
		var radius:=4.38 if y<34. else lerpf(4.38,1.24,clampf((y-34.)/10.,0.,1.))
		var pos:=Vector3(cos(a)*radius,y,sin(a)*radius)
		var scale_factor:=2.12-i*.060
		if i>=20:
			# The spiral unravels: panes, planks and ribbons separate into smaller scraps up in the neck.
			for h in 5:
				var torn:=box(orbit,"MemorySplinter",pos+Vector3(sin(h*.76)*.55,h*.13,cos(a+h)*.43),Vector3(.11+.25*absf(sin(i+h)),.038,.18+.29*absf(cos(h)))*scale_factor,surface(["50565d","625240","3c4d43","54616b","866757"][h]))
				torn.rotation=Vector3(a+h,a*.35-h,a*1.5-h)
		elif i in [1,12]:
			var swings:=Swing.new()
			swings.name="GreenChildhoodSwings"
			swings.set_meta(&"under_glass",true)
			orbit.add_child(swings)
			swings.position=pos
			swings.scale=Vector3.ONE*scale_factor*.54
			swings.rotation.y=a
			swings.set_process(false)
		elif i in [3,15]:
			var parcel:=group(orbit,"Present",pos,a)
			box(parcel,"Wrapping",Vector3.ZERO,Vector3(.64,.43,.54)*scale_factor,surface("885146"))
			box(parcel,"Ribbon",Vector3.ZERO,Vector3(.12,.442,.55)*scale_factor,surface("caad7a"))
		elif i==13:
			model(orbit,"FirRememberedInTheBottle",FIR,pos,scale_factor,a)
		elif i==9:
			var medal:=TorusMesh.new()
			medal.inner_radius=.23;medal.outer_radius=.31
			medal.rings=24;medal.ring_segments=6
			mesh_node(orbit,"TheWeddingRing",medal,pos,surface("bea46b",.81)).rotation.x=1.09
		elif i%7==0:box(orbit,"TowerBlock",pos,Vector3.ONE*scale_factor*.5,surface("9f4837")).rotation=Vector3(.22,a,.14)
		else:model(orbit,"Memory",things[(i-1)%things.size()],pos,scale_factor,a)
	# A recognisable bus stop is the second landing, paired with her thermos.
	model(orbit,"ShelterByTheThermos",things[7],Vector3(-2.56,3.87,3.46),1.68,.66)
	var snap:=StandardMaterial3D.new()
	snap.albedo_texture=preload("res://assets/dream3/family_print.res")
	snap.cull_mode=BaseMaterial3D.CULL_DISABLED
	var card:=QuadMesh.new()
	card.size=Vector2(.56,.64)
	var memory_print:=mesh_node(orbit,"ChristmasPhotograph",card,Vector3(.19,3.55,4.46),snap)
	memory_print.rotation=Vector3(-.10,.33,.15)
	var bubblemesh:=SphereMesh.new()
	bubblemesh.radius=.5
	bubblemesh.height=1
	bubblemesh.radial_segments=8
	bubblemesh.rings=3
	var tiny:=MultiMesh.new()
	tiny.transform_format=MultiMesh.TRANSFORM_3D
	tiny.mesh=bubblemesh
	tiny.instance_count=150
	var dust:=MultiMeshInstance3D.new()
	dust.name=&"SiltThread"
	_silt=dust
	dust.multimesh=tiny
	var suspended:=ShaderMaterial.new()
	suspended.shader=preload("res://scenes/dreams/snow_road/drift_ink.gdshader")
	suspended.set_shader_parameter("inner_water",1.)
	suspended.set_shader_parameter("original",Color("74847d"))
	dust.material_override=suspended
	dust.layers=1<<10
	dust.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	orbit.add_child(dust)
	for i in 150:
		var t:=i/149.
		var a:=i*2.399
		var y:=1.+46.*t
		var r:=minf(3.5*(1.-t)+1.13+sin(i*9.)*.79,_glass_radius(y+.12)-.24)
		tiny.set_instance_transform(i,Transform3D(Basis.from_scale(Vector3.ONE*(.075+.21*fmod(i*.673,1.)*(1.-t))),Vector3(sin(a)*r,y,cos(a)*r)))
	lamp(self,"IceRim",Vector3(0,4.,5.3),"abdfcc",2.8,13.)
	lamp(self,"FarReflection",Vector3(-3.,25.,6.),"6c9faf",11.,29.)
	lamp(self,"ShoulderReflection",Vector3(-8.,38.,4.),"a5c6b2",9.,22.)
	# Keep an upper thread of shards and a LOWER shelf of identifiable objects
	# at eye height. Objects are behind, not pasted over the two people.
	var cuddle:=model(orbit,"TelevisionInCurrent",OLD+"tv_cabinet_crt.glb",Vector3(-3.66,1.57,2.36),1.46,.23)
	cuddle.rotation.z=-.21
	model(orbit,"SingleHospitalBed",DRESS+"bed.glb",Vector3(1.25,3.75,2.07),1.23,-.64).rotation.z=.23
	model(orbit,"ThermosByOldShelter",THERMOS,Vector3(2.15,1.45,3.87),.94,.27).rotation.z=-.35
	for k in 4:box(orbit,"ChildhoodBlocksNearSurface%d"%k,Vector3(3.04+.35*sin(k*2.1),1.4+k*.47,2.89+.32*cos(k)),Vector3.ONE*(.42-.035*k),surface(["7f4841","bea26e","6a8587","717865"][k])).rotation=Vector3(k*.18,k*.45,-.13*k)
	_prepare_current()
	var art:=preload("res://scenes/dreams/snow_road/road_art_direction.gd").new()
	add_child(art)
	art.panel(self)
	_porch=find_child("PorchSpill",true,false) as OmniLight3D
	var bulb_mesh:=find_child("DoorLamp",true,false) as MeshInstance3D
	if bulb_mesh:_porch_bulb=bulb_mesh.material_override as StandardMaterial3D
	art.horizon_coat(orbit,true)
	var photo_ink:=memory_print.get_active_material(0).duplicate() as ShaderMaterial
	photo_ink.set_shader_parameter("photo_memory",.84)
	memory_print.set_surface_override_material(0,photo_ink) # keep items under glass, never spotlit above the family
	
	var probe:=ReflectionProbe.new()
	_glass_reflection=probe
	probe.name="PanelWindowsInTheGlass";probe.update_mode=ReflectionProbe.UPDATE_ONCE;probe.size=Vector3(49.,54.,42.)
	probe.intensity=.0;probe.position=Vector3(0,24.,0);probe.origin_offset=Vector3(0,-19.,.1);probe.max_distance=81.
	probe.enable_shadows=false;add_child(probe)
	var fam:=group(self,"BehindGlass",Vector3(0,0,7.45))
	_family=fam
	_wife_behind_glass=shadow_actor(fam,"Liza",0,Vector3(-.57,0,-.21),1.,0.,1)
	child=shadow_actor(fam,"Daughter",1,Vector3(.13,.012,.405),1.06,.016,1)
	_held_star=star(fam,"NewYearStar",Vector3(-.13,.52,.36),.114)
	var murk:=ShaderMaterial.new()
	murk.shader=preload("res://scenes/dreams/snow_road/bottle_floor_veil.gdshader")
	# Conceal the continuing snowy track behind the feet, while keeping
	# the suspended memories and the human-scale silhouettes in the clear.
	var floor_set:=PlaneMesh.new()
	floor_set.size=Vector2(12.,11.)
	var footing:=mesh_node(fam,"LowerLiquidAbsorption",floor_set,Vector3(0,.025,-3.98),murk)
	footing.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lamp(fam,"ColdDiffuseInTheLiquid",Vector3(-.52,1.55,1.25),"9cc0c4",.47,2.8)
	hand=group(fam,"DaughtersPalm",Vector3(.27,.86,.50))
	# The palm is now part of the daughter’s rig and remains joined to her sleeve.
	# Only a little condensation is on the player-facing surface.
	var frost:=surface("899da6",.16,.06)
	for i in 4:
		var speck:=orb(hand,"Condensate",Vector3(-.039+i*.026,.073+.012*sin(i),.008),.009,frost)
		speck.scale=Vector3(.36,.69,.22)
	reaching=WradContact.new()
	reaching.name="FathersPalm"
	add_child(reaching)
	reaching.configure(wall,child,PackedVector2Array(GLASS_PROFILE))
	hand.hide()
	glass_block=solid(self,"GlassCollision",Vector3(-.15,1.45,7.19),Vector3(8.,3.,1.12))
	for i in 18:
		var a:=i*2.399
		var v:=Vector3(sin(a)*9.,0,cos(a)*9.)
		if absf(v.x)<3. and v.z>0: continue
		_asphalt_spall(v,a,i)

		for j in 3:
			var end:=v+Vector3(sin(a+j*.45),0.,cos(a+j*.45))*2.3
			stick(self,v+Vector3.UP*.02,end+Vector3.UP*.02,.055,surface("292c31"))
			v=end

	# Retain registered group transforms and collisions between exposures.
	# Whole solids retain normal depth from the first frame.
	for node in get_children():
		if node is Node3D and node!=body and node!=glass_block:_reveal_parts.append(node)
	for node in body.get_children():
		if node is Node3D and node!=_real_glass and node!=_label:_reveal_parts.append(node)
	# All shape and material instances are prepared once and stay in the
	# world, including before the garages and while the player turns back.
	for part in _reveal_parts:
		if part in [_family,reaching]:continue
		if part is GeometryInstance3D:_reveal_meshes.append(part)
		if part is Light3D:_reveal_lamps.append([part,part.light_energy])
		for mesh in part.find_children("*","GeometryInstance3D",true,false):
			if part==orbit:_souvenirs.append(mesh)
			else:_reveal_meshes.append(mesh)
		for light in part.find_children("*","Light3D",true,false):_reveal_lamps.append([light,light.light_energy])
	for mesh in _family.find_children("*","GeometryInstance3D",true,false):
		if mesh.name!=&"InkSilhouette":_family_meshes.append(mesh)
	_apply_optical_materials(0.,0.,0.,0.,0.,0.)
	for mote in _souvenirs:mote.set_instance_shader_parameter("suspended_presence",0.)


func _glass_radius(y:float)->float:
	if y<=GLASS_PROFILE[0].y:return GLASS_PROFILE[0].x
	for i in range(1,GLASS_PROFILE.size()):
		var b:Vector2=GLASS_PROFILE[i]
		if y<=b.y:
			var a:Vector2=GLASS_PROFILE[i-1]
			return lerpf(a.x,b.x,inverse_lerp(a.y,b.y,y))
	return GLASS_PROFILE[-1].x


func _prepare_current()->void:
	var orbit_inverse:=orbit.global_transform.affine_inverse()
	for child_node in orbit.get_children():
		var prop:=child_node as Node3D
		if not prop or prop==_silt:continue
		# Bound each whole prop, including the scale and offsets of imported parts.
		# Bounds are cached once, so moving furniture costs one transform per frame.
		var mesh_nodes:=prop.find_children("*","VisualInstance3D",true,false)
		if prop is VisualInstance3D:mesh_nodes.append(prop)
		var extent:=0.
		var lowest:=0.
		var highest:=0.
		for item in mesh_nodes:
			var shape:=item as VisualInstance3D
			var to_orbit:=orbit_inverse*shape.global_transform
			var bounds:=shape.get_aabb()
			for i in 8:
				var corner:=to_orbit*bounds.get_endpoint(i)-prop.position
				extent=maxf(extent,Vector2(corner.x,corner.z).length())
				lowest=minf(lowest,corner.y)
				highest=maxf(highest,corner.y)
		var motion:=SubmergedMemory.new()
		motion.node=prop
		motion.rest=prop.rotation
		motion.angle=atan2(prop.position.x,prop.position.z)
		motion.pin=prop.name in [&"ChristmasPhotograph",&"ShelterByTheThermos",&"TelevisionInCurrent",&"SingleHospitalBed",&"ThermosByOldShelter"] or str(prop.name).begins_with("ChildhoodBlocksNearSurface")
		motion.eddy=0.43+1.94*float(_current.size())
		var lightness:=1.-smoothstep(.24,1.85,extent)
		motion.lift=lerpf(.16,.42,lightness)
		motion.width=lerpf(.10,.30,lightness)
		var vertical_margin:=.145*extent+.07
		motion.y=clampf(prop.position.y,.26-lowest+motion.lift+vertical_margin,49.1-highest-motion.lift-vertical_margin)
		var low_edge:=motion.y+lowest-motion.lift-vertical_margin
		var high_edge:=motion.y+highest+motion.lift+vertical_margin
		# A whole 360° maximum radius under the tightest glass in its band;
		# the arm/face plane stays in front of this interior clearance.
		var tilt_margin:=maxf(-lowest,highest)*.145
		motion.limit=maxf(.08,minf(6.60,minf(_glass_radius(low_edge),_glass_radius(high_edge))-.25)-extent-tilt_margin)
		motion.width=minf(motion.width,motion.limit*.32)
		motion.radius=minf(Vector2(prop.position.x,prop.position.z).length(),motion.limit-motion.width)
		_current.append(motion)


func _circulate(age:float)->void:
	var turn:=age*WATER_RATE
	for current in _current:
		# Lift travels up the helix; broad furniture responds late and lightly.
		# The separated scraps respond first, closer together toward the neck.
		var wave:=age*.18-current.y*.29
		var pulse:=sin(wave)*.72+sin(wave*.61+current.eddy)*.28
		var angle:=current.angle+turn+.14*sin(wave*.63+current.eddy*.34)
		if current.pin:
			# A shallow return eddy keeps the photograph and its nearby details
			# in the lower composition rather than swinging in front of faces.
			angle=current.angle+.22*sin(turn*2.42+.38)+.05*sin(wave+current.eddy)
		var radius:=current.radius+current.width*sin(wave*.82+current.eddy*.69)
		current.node.position=Vector3(sin(angle)*radius,current.y+current.lift*pulse,cos(angle)*radius)
		var tip:=.097*sin(wave*.82+current.eddy)
		var lean:=.090*sin(wave+current.eddy*.73)
		var follow:=.20*sin(wave*.58+current.eddy) if current.pin else angle-current.angle
		current.node.rotation=current.rest+Vector3(tip,follow,lean)
	_silt.rotation.y=turn*1.52
	_silt.position.y=.085*sin(age*.19-.4)


func _asphalt_spall(where:Vector3,angle:float,seed:int)->void:
	var slab:=SurfaceTool.new()
	slab.begin(Mesh.PRIMITIVE_TRIANGLES)
	const EDGES:=7
	var ring:Array[Vector3]=[]
	var centre:=where+Vector3.UP*(.016+.015*sin(seed*2.3))
	for j in EDGES:
		var phase:=float(j)*TAU/EDGES+angle
		var radius:=.81+.19*sin(seed*1.68+j*1.6)
		var step:=Vector3(cos(phase)*radius,.006+.014*cos(seed+j*2.9),sin(phase)*radius*1.23)
		ring.append(centre+step)
	for j in EDGES:
		var a:=ring[j]
		var b:=ring[(j+1)%EDGES]
		for q in [centre,b,a,a,b,b-Vector3.UP*.055,a,b-Vector3.UP*.055,a-Vector3.UP*.055]:
			var v:Vector3=q
			slab.add_vertex(v)
	slab.generate_normals()
	mesh_node(self,"BrokenRoad",slab.commit(),Vector3.ZERO,surface("393e47",.06))
	for k in 3:
		var off:=Vector3(.95*sin(k*2.4+angle),.012,.95*cos(k*2.4+angle))
		var grit:=orb(self,"RoadSaltAndChips",where+off,.045+.03*absf(sin(seed+k)),surface("505763",.034))
		grit.scale.y=.26


func show_child_hand()->void:
	child.use_authored_pose("glass_reach")
	hand.show()


func start_contact()->void:
	reaching.prepare()


func settle_contact(player:CharacterBody3D,head:Node3D)->void:
	await reaching.move_to_contact(player,head,glass_eye_line())


func reach_after_aim()->void:
	reaching.start_lift()


func lower_contact()->void:
	reaching.lower()


func glass_eye_line()->Vector3:
	var girl:=child.authored_pin(&"eyes",Vector2(.511,.142),&"head") as Vector3
	return Vector3(girl.x-.25,girl.y+.008,girl.z)

func _outer_presence(dist:float)->float:
	return 1.-smoothstep(24.,103.,dist)


func _apply_optical_materials(sil:float, glass:float, paper:float, flotsam:float, faces:float, outer:float)->void:
	var stay:=1.-_retiring
	_glaze.set_shader_parameter("optical_presence",sil*stay)
	_glaze.set_shader_parameter("close_qualities",glass)
	_paper.set_shader_parameter("paper_read",paper*stay)
	# Buildings, cap and ground are opaque from the beginning: fading them
	# via GeometryInstance.transparency made their depth reappear only
	# upon reaching alpha 1, so the screen fog could suddenly unmask them.
	for m in _reveal_meshes:m.transparency=_retiring
	for pair in _reveal_lamps:pair[0].light_energy=float(pair[1])*outer*stay
	for figure in [_family.get_node("Liza"),_family.get_node("Daughter")]:figure.scene_opacity=faces*stay
	for m in _family_meshes:m.transparency=1.-faces*stay
	_glass_reflection.intensity=.58*glass*stay


func set_world_weather(locations: PackedVector4Array, brushes: PackedVector4Array, grade: float, last_stretch: float, swell: float, clearing: float, goal: Vector3)->void:
	for mat in [_glaze,_paper]:
		mat.set_shader_parameter("memory_places",locations)
		mat.set_shader_parameter("memory_brushes",brushes)
		mat.set_shader_parameter("grave_grade",grade)
		mat.set_shader_parameter("finale",last_stretch)
		mat.set_shader_parameter("father_swell",swell)
		mat.set_shader_parameter("father_clear",clearing)
		mat.set_shader_parameter("father_goal",goal)

func _sample_camera_distance(dt:float,eye:Camera3D)->void:
	var front:=global_position+Vector3(0.,0.,7.7)
	var metres:=Vector2(eye.global_position.x-front.x,eye.global_position.z-front.z).length()
	var a:=1.-exp(-dt*2.1)
	_bottle_reveal=lerpf(_bottle_reveal,_outer_presence(metres),a)
	_silhouette_read=lerpf(_silhouette_read,.055+.945*(1.-smoothstep(72.,206.,metres)),a)
	_glass_read=lerpf(_glass_read,1.-smoothstep(13.,92.,metres),a)
	_paper_read=lerpf(_paper_read,1.-smoothstep(17.,109.,metres),a)
	_flotsam_read=lerpf(_flotsam_read,1.-smoothstep(7.,84.,metres),a)
	_faces_read=lerpf(_faces_read,1.-smoothstep(4.,38.,metres),a)
	_apply_optical_materials(_silhouette_read,_glass_read,_paper_read,_flotsam_read,_faces_read,_bottle_reveal)
	# The nearer objects show first. Their own optical distance biases the
	# advance of the same continuous function, not a per-object switch.
	for mote in _souvenirs:
		var pos:=mote.global_position
		var depth:=maxf(0.,front.z-pos.z)*.48+maxf(0.,pos.y-6.)*.42
		var ink:=minf(_flotsam_read,1.-smoothstep(8.,90.,metres+depth))
		mote.set_instance_shader_parameter("suspended_presence",ink*(1.-_retiring))


func show_distant()->void:
	# Narrative cue stays for timing/QA; the bottle never changes presence
	# as a consequence of dialogue or a key press.
	set_meta(&"first_pour_heard",true)


func reveal_signature()->void:
	# The final strike does not make this place or any prop visible.
	set_meta(&"last_garage_heard",true)


func retire_in_weather(weight:float)->void:
	_retiring=clampf(weight,0.,1.)
	if weight>.94:reaching.curtain()


func preview_fully_exposed_for_qa()->void:
	set_process(false)
	_apply_optical_materials(1.,1.,1.,1.,1.,1.)
	# The fixture freezes the distance integrator before its first frame.
	# Resolve the same object-space coverage a close player would see.
	for mote in _souvenirs:mote.set_instance_shader_parameter("suspended_presence",1.)


## Chromatic ink is never sampled back into the world optics. The bottle
## reflects its real environs but not the late composited actress.
func exclude_ink_from_reflections(mask:int)->void:
	if is_instance_valid(_glass_reflection):
		_glass_reflection.cull_mask &= ~mask


func demon_clear_of_glass(at:Vector3)->Vector3:
	var clear:=at
	# Query the existing tilted 64-facet wall at heel, hip and head. One
	# clearance budget covers the actual card width, planted turn and boots.
	for height:float in [.09,.91,1.70]:
		var sample:Vector3=clear+Vector3.UP*height
		var hit = reaching.glass_surface(sample)
		var dist:float=(sample-hit.point).dot(hit.normal)
		var lateral:=Vector3(hit.normal.x,0.,hit.normal.z)
		if dist<.64 and lateral.length_squared()>.01:
			clear+=lateral*((.64-dist)/lateral.length_squared())
	return clear


func set_reflection_strength(weight:float)->void:
	if is_instance_valid(_glass_reflection):
		_glass_reflection.intensity=.58*weight


func _process(delta:float)->void:
	if not visible: return
	phase+=delta
	_circulate(phase)
	var eye:=get_viewport().get_camera_3d()
	if eye:
		var eye_line:Vector3=_wife_behind_glass.animated_pin_world(Vector2(.51,.124),&"head")
		_glaze.set_shader_parameter("reserved_face_glass_ray",eye.global_position.direction_to(eye_line))
		_sample_camera_distance(delta,eye)
		var dim:=1.-smoothstep(-347.5,-333.,eye.global_position.z)
		if _porch:_porch.light_energy=lerpf(2.1,.10,dim)*smoothstep(.0,.82,_bottle_reveal)
		if _porch_bulb:_porch_bulb.emission_energy_multiplier=lerpf(1.7,.09,dim)*smoothstep(.0,.82,_bottle_reveal)
		var toward:=(eye.global_position-_family.global_position)
		toward.y=0.
		toward=toward.normalized()
		if toward.length_squared()>.3:
			var lateral:=Vector3.UP.cross(toward)
			var pinch:Vector3=child.authored_pin(&"star_grip",Vector2(.105,.555))
			_held_star.global_position=pinch-Vector3.UP*.097+lateral*.015+toward*.013
			_held_star.global_basis=Basis(lateral,Vector3.UP,toward).rotated(toward,-.15+.035*sin(phase*1.7))
			if hand.visible:
				hand.global_position=reaching.daughter_pad_on_glass()
