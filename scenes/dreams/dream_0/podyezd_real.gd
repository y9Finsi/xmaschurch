extends Node3D
## PODYEZD PSX author's modular geometry, new metric UVs and exclusively photographed PBR.
## Prototype shows one complete representative storey; story expansion is gated by visual QA.
const ROOT := "res://assets/world_rework_art/dream_0/podyezd_real/"
const PITCH := 2.553
const BASE_Y := 1.272
const LIFT_FRONT := 2.78
const LIFT_DELTA := LIFT_FRONT-3.65
const FONT := preload("res://assets/ui/fonts/Inter.ttf")
const UPPER_WINDOW_BACKING := preload("res://scenes/dreams/dream_0/v10_architecture/tower_upper_backing.tscn")
@export_range(1,9) var storeys := 5
@export_range(0,8) var first_index := 0
@export var include_hero := true
var palette:Dictionary={}
var modules:Dictionary={}
var shaft_doors:Dictionary={}
var flow:Node
var shell:Node3D
var cabin:Node3D
var cabin_floor:=0
var lift_open_floor:=-1
var lift_busy:=false
var call_bodies:Dictionary={}
var ride_panel:StaticBody3D
var balcony_open:=false
var balcony_leaf:StaticBody3D
class BalconyDoor extends StaticBody3D:
	var entrance:Node3D
	func get_prompt()->String:
		return "" if entrance.balcony_open else "[E] Открыть лоджию"
	func interact(_actor:Node=null)->void:
		entrance._open_balcony()

class CallButton extends StaticBody3D:
	var entrance:Node3D
	var floor_index:int
	func get_prompt()->String:
		if entrance.lift_busy or entrance.lift_open_floor==floor_index:return ""
		return "[E] Вызвать лифт"
	func interact(actor:Node=null)->void: entrance._request_lift(floor_index,actor)
class RideButton extends StaticBody3D:
	var entrance:Node3D
	func get_prompt()->String:
		if entrance.lift_busy or entrance.lift_open_floor<1:return ""
		return "[E] Первый этаж"
	func interact(actor:Node=null)->void: entrance._ride_to_ground(actor)


func _ready()->void:
	_make_materials()
	flow=get_parent()
	while flow and not flow.has_method("_warp_player"):flow=flow.get_parent()
	if include_hero:
		shell=_model("hero_shell",Vector3(-2.695,0,4.658),PI,Vector3(1,1.25,1),false,null)
		# The single interior partition uses the original GLTF local space above the active storeys.
		shell.add_child(UPPER_WINDOW_BACKING.instantiate())
	for idx in range(first_index,first_index+storeys):
		_build_floor(idx)
	_build_top_cap(first_index+storeys)
	if first_index==0:
		_ground_entry()
		_make_cabin()
		# The hero begins outside apartment 54; keep the exact world-space start marker.
		var look:=Marker3D.new();look.name="StartLook";look.position=Vector3(-2.65,BASE_Y+4*PITCH+1.57,5.6);add_child(look)

func _maps(name:String,tone:Color,normal_strength:float,repeat:Vector2,metallic:=0.,roughness:=1.)->StandardMaterial3D:
	var m:=StandardMaterial3D.new();m.resource_name="POD photo "+name;m.albedo_color=tone
	m.albedo_texture=load(ROOT+"textures/"+name+"_color.jpg") as Texture2D
	m.normal_enabled=true;m.normal_texture=load(ROOT+"textures/"+name+"_normal.jpg") as Texture2D;m.normal_scale=normal_strength
	m.roughness_texture=load(ROOT+"textures/"+name+"_rough.jpg") as Texture2D;m.roughness=roughness
	m.metallic=metallic;m.metallic_specular=.16;m.uv1_scale=Vector3(repeat.x,repeat.y,1);m.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	m.cull_mode=BaseMaterial3D.CULL_DISABLED
	return m

func _make_materials()->void:
	palette["plaster"]=_maps("plaster",Color("#e0d8c8"),.24,Vector2(.94,.94))
	palette["paint"]=_maps("paint",Color("#809989"),.28,Vector2(.64,.64),0,.86)
	palette["concrete"]=_maps("cast",Color("#c2bfb5"),.20,Vector2(.57,.57))
	# Local old terracotta mosaic: actual authored apartment tile photo atlas,
	# raised small tiles over a separate neutral cement-grout surface.
	palette["entry_panel"]=_maps("cast",Color("#b9ad97"),.11,Vector2(.57,.57))
	var terracotta:=StandardMaterial3D.new();terracotta.resource_name="POD entry terracotta / authored dirty tile photo"
	terracotta.albedo_texture=preload("res://assets/world_rework_art/dream_0/brezhnevka_entry/brezhnevka_entry_dirty_tiles_diff_4k_Mat_BaseColor.png")
	terracotta.albedo_color=Color(1.45,1.30,1.20);terracotta.roughness=.76;terracotta.metallic_specular=.19
	terracotta.normal_enabled=true;terracotta.normal_texture=load(ROOT+"textures/cast_normal.jpg") as Texture2D;terracotta.normal_scale=.075
	terracotta.cull_mode=BaseMaterial3D.CULL_DISABLED;terracotta.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC;palette["entry_terracotta"]=terracotta
	palette["terrazzo"]=_maps("mosaic",Color("#d0cbbb"),.17,Vector2(.90,.90),0,.94)
	var edge:=StandardMaterial3D.new();edge.albedo_color=Color("#b0aa99");edge.roughness=.91;edge.metallic_specular=.10;palette["concrete_edge"]=edge
	var plinth:=edge.duplicate() as StandardMaterial3D;plinth.albedo_color=Color("#474a42");palette["plinth"]=plinth
	var metal:=StandardMaterial3D.new();metal.resource_name="POD rolled metal / photo"
	metal.albedo_texture=preload("res://assets/textures/refboard_b4/metal_plate_02_diff.png");metal.albedo_color=Color("#b0b7ad")
	metal.normal_enabled=true;metal.normal_texture=preload("res://assets/textures/refboard_b4/metal_plate_02_nor_gl.png");metal.normal_scale=.10
	metal.roughness_texture=preload("res://assets/textures/refboard_b4/metal_plate_02_arm.png");metal.roughness_texture_channel=BaseMaterial3D.TEXTURE_CHANNEL_GREEN;metal.roughness=.97;metal.metallic_specular=.13
	metal.metallic=.07;metal.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC;metal.cull_mode=BaseMaterial3D.CULL_DISABLED
	metal.uv1_scale=Vector3(1.3,1.3,1);palette["steel"]=metal
	var smooth:=StandardMaterial3D.new();smooth.albedo_color=Color("#535b54");smooth.roughness=.83;smooth.metallic=.14;smooth.metallic_specular=.13;palette["lift_steel"]=smooth
	var rail:=metal.duplicate() as StandardMaterial3D;rail.albedo_color=Color("#749078");rail.metallic=.26;palette["rail"]=rail
	var wood:=StandardMaterial3D.new();wood.albedo_texture=preload("res://assets/textures/finish_library/wood.png");wood.normal_enabled=true;wood.normal_texture=preload("res://assets/textures/final_world/dark_wood_n.png");wood.normal_scale=.21;wood.albedo_color=Color("#916a4b");wood.roughness=.86;wood.cull_mode=BaseMaterial3D.CULL_DISABLED;palette["wood"]=wood
	palette["leather"]=preload("res://assets/materials/finish_library/binding_leather.tres")
	var brass:=metal.duplicate() as StandardMaterial3D;brass.albedo_color=Color("#b39a69");brass.metallic=.58;palette["brass"]=brass
	var glass:=StandardMaterial3D.new();glass.albedo_color=Color(.63,.73,.77,.23);glass.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA;glass.roughness=.17;glass.cull_mode=BaseMaterial3D.CULL_DISABLED;palette["glass"]=glass
	var lamp:=StandardMaterial3D.new();lamp.albedo_color=Color("#efd6a5");lamp.emission_enabled=true;lamp.emission=Color("#f6d5aa");lamp.emission_energy_multiplier=.72;lamp.roughness=.32;lamp.cull_mode=BaseMaterial3D.CULL_DISABLED;palette["lamp"]=lamp
	palette["rubber"]=metal

func _model(id:String,at:Vector3,yaw:=0.,scale3:=Vector3.ONE,finish:=true,parent:Node3D=null)->Node3D:
	var path:=ROOT+"geometry/"+id+(".gltf" if id in ["hero_shell","mrsanya_door","mrsanya_balcony_door"] else ".glb")
	if not modules.has(id):modules[id]=load(path)
	var source:=modules[id] as PackedScene
	if source==null:push_error("POD missing authored model "+path);return Node3D.new()
	var instance:=source.instantiate() as Node3D
	(instance as Node3D).position=at;instance.rotation.y=yaw;instance.scale=scale3
	(self if parent==null else parent).add_child(instance)
	if finish:
		var meshes:=instance.find_children("*","MeshInstance3D",true,false)
		if instance is MeshInstance3D:meshes.append(instance)
		for child in meshes:
			var mi:=child as MeshInstance3D
			if not mi.mesh:continue
			for i in mi.mesh.get_surface_count():
				var material:=mi.mesh.surface_get_material(i)
				if material==null:continue
				var key:=material.resource_name.trim_prefix("finish_")
				if palette.has(key):mi.set_surface_override_material(i,palette[key])
	return instance

func _box(at:Vector3,size:Vector3,key:String,solid:=true,parent:Node3D=null)->Node3D:
	var target:=self if parent==null else parent
	var body:=StaticBody3D.new() if solid else Node3D.new();body.position=at;target.add_child(body)
	if solid:
		var shape:=BoxShape3D.new();shape.size=size
		var col:=CollisionShape3D.new();col.shape=shape;body.add_child(col)
	if not key.is_empty():
		var mesh:=BoxMesh.new();mesh.size=size
		var instance:=MeshInstance3D.new();instance.mesh=mesh
		var material:Material=palette[key]
		if material is StandardMaterial3D:
			var copy:=material.duplicate() as StandardMaterial3D;var v:=copy.uv1_scale
			copy.uv1_scale=Vector3(v.x*maxf(size.x,size.z),v.y*maxf(size.y,minf(size.x,size.z)),1)
			instance.material_override=copy
		else:instance.material_override=material
		body.add_child(instance)
	return body

func _ramp(x:float,z0:float,z1:float,y0:float,y1:float)->void:
	var body:=StaticBody3D.new();body.position=Vector3(x,(y0+y1)*.5-.032,(z0+z1)*.5)
	body.rotation.x=-atan2(y1-y0,z1-z0);add_child(body)
	var shape:=BoxShape3D.new();shape.size=Vector3(1.38,.06,sqrt(pow(z1-z0,2)+pow(y1-y0,2))+.04)
	var col:=CollisionShape3D.new();col.shape=shape;body.add_child(col)

func _stair_tread_collision(x:float,z0:float,z1:float,y0:float,y1:float)->void:
	# The author mesh has eight rises at .30m spacing, followed by a .60m
	# top tread. A single three-metre ramp sank through the last step by .25m.
	# Its centre-interpolated physical equivalent retains walkability and
	# stays within half of one rise of the actual treads.
	var direction:=signf(z1-z0)
	var first_center:=z0+direction*.15
	var top_center:=z0+direction*2.55
	_ramp(x,z0,first_center,y0,y0)
	_ramp(x,first_center,top_center,y0,y1)
	_ramp(x,top_center,z1,y1,y1)

func _rail_slope(x:float,z0:float,z1:float,y0:float,y1:float)->void:
	var body:=StaticBody3D.new();body.position=Vector3(x,(y0+y1)*.5+.47,(z0+z1)*.5)
	body.rotation.x=-atan2(y1-y0,z1-z0);add_child(body)
	var shape:=BoxShape3D.new();shape.size=Vector3(.05,.91,sqrt(pow(z1-z0,2)+pow(y1-y0,2)))
	var col:=CollisionShape3D.new();col.shape=shape;body.add_child(col)

func _landing(x:float,y:float,z_front:float,z_back:float)->void:
	_landing_part(x,3.,y,z_front,z_back)

func _landing_part(x:float,width:float,y:float,z_front:float,z_back:float)->void:
	_model("POD_Landing",Vector3(x,y,z_back),0,Vector3(width/3.,1,(z_back-z_front)/1.5))
	_box(Vector3(x+width*.5,y-.1,(z_front+z_back)*.5),Vector3(width,.2,z_back-z_front),"")
	
func _wall(id:String,at:Vector3,yaw:float,length:=3.)->Node3D:
	var native_width:=1.6 if id=="POD_ApartmentDoorCompact" else 3.
	var instance:=_model(id,at,yaw,Vector3(length/native_width,1,1))
	# Closed wall sections. Apertures are kept by distinct doorway or window geometry.
	var body:=StaticBody3D.new();body.position=at;body.rotation.y=yaw;add_child(body)
	var shape:=BoxShape3D.new();shape.size=Vector3(length,PITCH,.12)
	var col:=CollisionShape3D.new();col.shape=shape;col.position=Vector3(length*.5,PITCH*.5,-.06);body.add_child(col)
	return instance

func _build_floor(index:int)->void:
	var y:=BASE_Y+index*PITCH
	if index==0:
		_landing_part(-3.35,2.63,y,.15,1.75)
		_landing_part(-.72,.37,y,.82,1.75)
		_landing_part(.72,1.93,y,.15,1.75)
		_landing_part(-.35,1.07,y,.82,1.75)
	else:
		_landing(-3.35,y,.15,1.75)
		_landing(-.35,y,.15,1.75)
	# Single shared landing from the stair foot to the lift door. Keep
	# a minimum 1.10m gallery to the apartments behind the real loggia wall.
	_landing_part(2.65,1.0,y,.15,1.75)
	_landing(-.35,y,1.75,LIFT_FRONT)
	_landing_part(2.65,1.0,y,1.75,LIFT_FRONT)
	# No fixed floor slab intrudes into the vertical path of the real cabin.
	_landing_part(1.86,1.79,y,LIFT_FRONT,3.65)
	_landing_part(-.35,.29,y,LIFT_FRONT,3.65)
	if index==4:_landing_part(3.65,.85,y,1.75,3.65)
	_landing(-3.35,y+PITCH*.5,4.75,6.25)
	_model("POD_StairFlight",Vector3(-.35,y,1.75),PI)
	_stair_tread_collision(-1.05,1.75,4.75,y,y+PITCH*.5)
	_model("POD_StairFlight",Vector3(-3.35,y+PITCH*.5,4.75),0)
	_stair_tread_collision(-2.65,4.75,1.75,y+PITCH*.5,y+PITCH)
	# 1-464D-type compact T-plan: two flights and lift beside one common
	# transverse landing, four apartments opening directly into that landing.
	_wall("POD_ApartmentDoorCompact",Vector3(-3.35,y,1.75),PI*.5,1.60)
	_wall("POD_Wall",Vector3(-3.35,y,4.0),PI*.5,2.25)
	_wall("POD_Wall",Vector3(-3.35,y,6.25),PI*.5,2.25)
	# The source house has a real recessed loggia face at x=1.6805,
	# z=-.144..1.356. The T hall must stop inside this physical shell.
	# Its inside return gives the fourth flat its actual recessed lobby door.
	_wall("POD_Wall",Vector3(1.51,y,1.68),PI*.5,1.53)
	if index==4:
		# The original recessed facade door is beyond the old end of the hall.
		# Keep the existing apartment facade and extend the same right landing
		# to the real opening; no fictional exterior wall or extra building.
		_wall("POD_ApartmentDoorCompact",Vector3(1.51,y,1.68),0,3.5392-1.51)
		_wall("POD_ApartmentDoorCompact",Vector3(4.50,y,1.68),-PI*.5,3.65-1.68)
		_wall("POD_Wall",Vector3(4.50,y,3.65),PI,.85)
		_balcony_access(y)
	else:
		_wall("POD_ApartmentDoorCompact",Vector3(1.51,y,1.68),0,2.14)
		_wall("POD_ApartmentDoorCompact",Vector3(3.65,y,1.75),-PI*.5,1.90)
	_wall("POD_ApartmentDoorCompact",Vector3(3.65,y,3.65),PI,1.50)
	_wall("POD_Wall",Vector3(-.35,y,6.25),PI)
	if index==0:_wall("POD_Wall",Vector3(-3.35,y,.15),0,2.63)
	else:_wall("POD_WindowRadiator",Vector3(-3.35,y,.15),0)
	# The fifth-floor loggia opens at x=1.680 in the authored facade.
	# End the interior wall there, rather than crossing its original deck.
	if index==4:_wall("POD_Wall",Vector3(-.35,y,.15),0,2.03)
	elif index>0:_wall("POD_Wall",Vector3(-.35,y,.15),0,4.0)
	else:_wall("POD_Wall",Vector3(.72,y,.15),0,2.93)
	# The first metre of the original stair enclosure is open to the common
	# landing, like the Tallinn reference. Keep an anchored physical handrail
	# at the rising edge, with the actual shaft wall beyond the lift portal.
	_wall("POD_Wall",Vector3(-.35,y,4.75),PI*.5,4.75-LIFT_FRONT)
	_rail_slope(-.35,1.75,LIFT_FRONT,y,y+(LIFT_FRONT-1.75)*PITCH/6.)
	for k:int in range(5):
		var z:=1.75+(LIFT_FRONT-1.75)*float(k)/4.
		var h:=y+(z-1.75)*PITCH/6.
		_box(Vector3(-.35,h+.46,z),Vector3(.028,.94,.028),"rail",false)
	var hand:=_box(Vector3(-.35,y+.95+(LIFT_FRONT-1.75)*PITCH/12.,(1.75+LIFT_FRONT)*.5),Vector3(.045,.048,sqrt(pow(LIFT_FRONT-1.75,2)+pow((LIFT_FRONT-1.75)*PITCH/6.,2))),"wood",false)
	hand.rotation.x=-atan(PITCH/6.)
	_wall("POD_Wall",Vector3(-.35,y,6.25),PI*.5,1.5)
	# A real entrance floor has a closed under-stair service bay, not an
	# open lower-floor shaft onto the exterior snow. Upper levels are unchanged.
	if index==0:_ground_service_bay(y)
	_rail_slope(-1.77,1.75,4.75,y,y+PITCH*.5)
	_rail_slope(-1.95,4.75,1.75,y+PITCH*.5,y+PITCH)
	for k:int in range(1,9):
		var rise:=float(k)*PITCH/16.
		_box(Vector3(-1.05,y+rise-.013,1.75+float(k)*.30-.008),Vector3(1.36,.017,.018),"concrete_edge",false)
		_box(Vector3(-2.65,y+PITCH*.5+rise-.013,4.75-float(k)*.30+.008),Vector3(1.36,.017,.018),"concrete_edge",false)
	# Thin, unobtrusive painted skirting on uninterrupted wall spans.
	_box(Vector3(-3.265,y+.052,3.15),Vector3(.025,.104,2.70),"plinth",false)
	if index>0:
		_box(Vector3(-1.80,y+.052,.182),Vector3(2.96,.104,.025),"plinth",false)
		_box(Vector3(.58,y+.052,.182),Vector3(1.82,.104,.025),"plinth",false)
	# Original lift doors and adjacent utility cupboards share the common bay.
	_create_elevator_door(index,y)
	# Ground-floor fittings have their own uninterrupted front wall.
	# The right recess previously buried the mailbox model in a return wall.
	if index==0:
		_model("POD_ElectricPanel",Vector3(-3.12,y+.30,.17),0,Vector3(.80,.72,.44))
		for dx:float in [.16,.31]:_box(Vector3(-3.12+dx,y+2.28,.19),Vector3(.037,.48,.037),"rail",false)
		_model("POD_Mailboxes",Vector3(-2.40,y,.18),0,Vector3(1.32,1,1))
		_mount_lamp(Vector3(-1.32,y,.20),0,.46)
	else:
		_model("POD_ElectricPanel",Vector3(.76,y+.30,.17),0,Vector3(.80,.72,.44))
		for dx:float in [.16,.31]:_box(Vector3(.76+dx,y+2.28,.19),Vector3(.048,.48,.048),"rail",false)
		_model("POD_AshCan",Vector3(-3.18,y,1.01))
	_mount_lamp(Vector3(-3.34,y,1.58),PI*.5)
	_mount_lamp(Vector3(4.49 if index==4 else 3.64,y,1.69),-PI*.5)
	_mount_lamp(Vector3(2.10,y,LIFT_FRONT-.018),PI)
	_mount_lamp(Vector3(-2.78,y+PITCH*.5,6.20),PI)
	_label("ЭТАЖ "+str(index+1),Vector3(1.85,y+1.76,LIFT_FRONT-.035),PI,.0020,Color("#4c5145"))
	_label(str(42+index*4),Vector3(-3.30,y+1.57,.95),PI*.5,.0024)
	_label(str(43+index*4),Vector3(2.525 if index==4 else 2.58,y+1.57,1.715),0,.0024)
	_label(str(44+index*4),Vector3(4.45 if index==4 else 3.60,y+1.57,2.70),-PI*.5,.0024)
	_label(str(45+index*4),Vector3(2.90,y+1.57,3.60),PI,.0024)

func _balcony_access(y:float)->void:
	# Measured source mesh in entrance-local coordinates. On level 5 the
	# authentic photo door is at z1.5328 and the deck itself is at y11.486.
	# Its two source triangles are a separate real moving leaf, with
	# all neighbouring facade/window/parapet geometry retained.
	var x0:=3.5392
	var x1:=4.2835
	var mid:=(x0+x1)*.5
	var sill:=11.6561
	var head:=13.6018
	var frame_depth:=.155
	# Fill only the solid wall next to the newly accessible portal.
	_wall("POD_Wall",Vector3(x1,y,1.68),0,4.50-x1)
	_box(Vector3(mid,(head+y+PITCH)*.5,1.61),Vector3(x1-x0,y+PITCH-head,frame_depth),"plaster")
	for x in [x0-.012,x1+.012]:
		_box(Vector3(x,(sill+head)*.5,1.61),Vector3(.024,head-sill,frame_depth),"plaster",false)
	# Exact source deck, parapet and side returns. A continuous short rear
	# collision wall stops the player at the original neighbouring windows.
	var deck_y:=11.486
	var left:=1.680
	var right:=5.476
	var deck_mid:=(left+right)*.5
	_box(Vector3(deck_mid,deck_y-.046,.606),Vector3(right-left,.092,1.50),"").name="BalconyDeck"
	_box(Vector3(deck_mid,12.008,-.011),Vector3(right-left,1.044,.108),"").name="BalconyParapet"
	# The original concrete parapet is only 1.044m tall; a real jump from
	# the raised threshold can clear it. A slim, visibly physical safety
	# extension (not an invisible wall) brings the guard to 1.36m.
	_box(Vector3(deck_mid,12.826,-.011),Vector3(right-left,.040,.048),"rail",true).name="BalconySafetyHandrail"
	for k:int in range(5):
		var x:=lerpf(left+.045,right-.045,float(k)/4.)
		_box(Vector3(x,12.678,-.011),Vector3(.034,.296,.034),"rail",true)
	for x in [left,right]:
		_box(Vector3(x,12.700,.606),Vector3(.12,2.428,1.50),"")
	_box(Vector3((left+x0)*.5,12.70,1.533),Vector3(x0-left,2.428,.10),"")
	_box(Vector3((x1+right)*.5,12.70,1.533),Vector3(right-x1,2.428,.10),"")
	# Low raised source threshold: walk continuously between deck and stair
	# landing through the .744m genuine doorway, with no warp or jump.
	_entry_ramp(mid,x1-x0,1.30,1.5328,deck_y,sill,false)
	_entry_ramp(mid,x1-x0,1.5328,1.82,sill,y,false)
	var leaf:=BalconyDoor.new();leaf.name="BalconyDoor";leaf.entrance=self
	leaf.position=Vector3(x0,sill,1.5328);add_child(leaf);balcony_leaf=leaf
	_model("mrsanya_balcony_door",Vector3(-6.2342,-11.6561,3.1252),PI,Vector3(1,1.25,1),false,leaf)
	var shape:=BoxShape3D.new();shape.size=Vector3(x1-x0,head-sill,.035)
	var col:=CollisionShape3D.new();col.shape=shape;col.position=Vector3((x1-x0)*.5,(head-sill)*.5,0);leaf.add_child(col)

func _open_balcony()->void:
	if balcony_open or not is_instance_valid(balcony_leaf):return
	balcony_open=true
	var open:=create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	open.tween_property(balcony_leaf,"rotation:y",-1.60,.55)

func _ground_service_bay(y:float)->void:
	# Continuous ground slab under both stairs, and a locked service door
	# beneath the return flight at the exact former non-playable railing.
	_landing(-3.35,y,1.75,6.25)
	var center:=-2.56
	var z:=1.805
	_box(Vector3(center,y+PITCH*.5,z),Vector3(1.56,PITCH,.11),"",true)
	_box(Vector3(center,y+.675,z),Vector3(1.56,1.35,.10),"paint",false)
	_box(Vector3(center,y+(PITCH+1.35)*.5,z),Vector3(1.56,PITCH-1.35,.10),"plaster",false)
	_box(Vector3(center,y+.998,z-.068),Vector3(.88,1.996,.04),"lift_steel",false)
	for x in [center-.45,center+.45]:_box(Vector3(x,y+1.015,z-.091),Vector3(.043,2.03,.045),"steel",false)
	_box(Vector3(center,y+2.025,z-.091),Vector3(.94,.043,.045),"steel",false)
	_box(Vector3(center+.32,y+1.04,z-.12),Vector3(.03,.13,.06),"steel",false)
	_label("СЛУЖЕБНОЕ",Vector3(center,y+1.65,z-.098),PI,.0013)

func _mount_lamp(origin:Vector3,yaw:float,energy:=.94)->void:
	_model("POD_CageLamp",origin,yaw)
	var light:=OmniLight3D.new();light.position=origin+Vector3(.12,2.02,.37).rotated(Vector3.UP,yaw)
	light.light_color=Color("#f3ddbd");light.light_energy=energy;light.omni_range=4.0;light.omni_attenuation=1.05;light.light_size=.14;light.shadow_blur=1.3
	light.shadow_enabled=true;light.distance_fade_enabled=true;light.distance_fade_begin=7.0;light.distance_fade_length=7.0;light.distance_fade_shadow=4.0;add_child(light)

func _label(words:String,at:Vector3,yaw:float,pixels:float,tone:=Color("#ded8bd"))->void:
	var plaque:=Label3D.new();plaque.text=words;plaque.font=FONT;plaque.position=at;plaque.rotation.y=yaw
	plaque.font_size=42;plaque.pixel_size=pixels;plaque.outline_size=0;plaque.shaded=true;plaque.modulate=tone;add_child(plaque)

func _create_elevator_door(index:int,y:float)->void:
	var frame:=_model("POD_ElevatorCompact",Vector3(2.15,y,3.65+LIFT_DELTA),PI)
	var left:=_model("POD_ElevatorCompactLeft",Vector3.ZERO,0,Vector3.ONE,true,frame)
	var right:=_model("POD_ElevatorCompactRight",Vector3.ZERO,0,Vector3.ONE,true,frame)
	# Paint the original sheet-metal leaf geometry instead of a noisy bare metal texture.
	for part in [frame,left,right]:
		for mi in part.find_children("*","MeshInstance3D",true,false):
			for n in mi.mesh.get_surface_count():
				var source=mi.mesh.surface_get_material(n)
				if source and source.resource_name=="finish_steel":mi.set_surface_override_material(n,palette["lift_steel"])
	# The two original leaves have no visible gap at their shared edge.
	# Each dark recessed seam moves with its corresponding leaf.
	for leaf in [left,right]:
		_box(Vector3(1.25,1.05,-.085),Vector3(.007,2.09,.006),"rubber",false,leaf)
	var gate:=_box(Vector3(.90,y+1.05,3.70+LIFT_DELTA),Vector3(1.16,2.10,.09),"")
	_box(Vector3(1.815,y+PITCH*.5,3.70+LIFT_DELTA),Vector3(.67,PITCH,.15),"")
	_box(Vector3(-.015,y+PITCH*.5,3.70+LIFT_DELTA),Vector3(.67,PITCH,.15),"")
	_box(Vector3(.90,y+2.3265,3.70+LIFT_DELTA),Vector3(1.16,.453,.15),"")
	shaft_doors[index]={"left":left,"right":right,"gate":gate}
	_label(str(index+1),Vector3(.90,y+2.27,3.55+LIFT_DELTA),PI,.0027)
	var button:=CallButton.new();button.name="LiftCall"+str(index+1);button.entrance=self;button.floor_index=index
	button.position=Vector3(.035,y+1.11,3.57+LIFT_DELTA);add_child(button)
	var shape:=BoxShape3D.new();shape.size=Vector3(.18,.26,.12)
	var col:=CollisionShape3D.new();col.shape=shape;button.add_child(col);call_bodies[index]=button

func _build_top_cap(index:int)->void:
	var y:=BASE_Y+index*PITCH
	_landing(-3.35,y,.15,1.75)
	_landing(-.35,y,.15,1.75)
	_landing_part(2.65,1.0,y,.15,1.75)
	_landing(-.35,y,1.75,3.65)
	_landing_part(2.65,1.0,y,1.75,3.65)
	if index==5:_landing_part(3.65,.85,y,1.75,3.65)
	# In a one-level proof, seal the otherwise absent next floor overhead.
	if storeys==1:
		_box(Vector3(-1.85,y+PITCH-.15,3.2),Vector3(3,.20,6.0),"plaster",false)
		_box(Vector3(-1.85,y+1.25,6.24),Vector3(3,PITCH,.12),"plaster",false)
		_box(Vector3(-.35,y+1.25,3.90),Vector3(.12,PITCH,4.7),"plaster",false)
		_box(Vector3(-3.35,y+1.25,3.15),Vector3(.12,PITCH,6.0),"plaster",false)
	# Cap the actual stairwell above the upper locked continuation. The
	# upper void used to reveal the unrelated exterior facade from below.
	if storeys>1:
		# A weak real ceiling-landing fixture beyond the locked upper gate
		# reveals the closed plaster cap rather than an apparent black hole.
		_mount_lamp(Vector3(-3.34,y,1.02),PI*.5,.48)
		_box(Vector3(-1.85,y+PITCH-.1,3.20),Vector3(3.0,.2,6.1),"plaster",false)
		_wall("POD_Wall",Vector3(-3.35,y,6.25),PI*.5,6.1)
		_wall("POD_Wall",Vector3(-.35,y,6.25),PI*.5,6.1)
		_wall("POD_Wall",Vector3(-.35,y,6.25),PI,3.0)
		_wall("POD_Wall",Vector3(-3.35,y,.15),0,3.0)
	# Topmost accessible level ends in an obvious real handrail, not a fall.
	# Closed grille at the nonstory upper landing. The four lower flights remain unobstructed.
	_box(Vector3(-1.85,y+1.05,1.70),Vector3(2.98,2.1,.07),"",true)
	for k in 13:_box(Vector3(-3.29+k*.24,y+1.05,1.70),Vector3(.035,2.1,.035),"rail",false)
	_box(Vector3(-1.85,y+2.02,1.70),Vector3(2.99,.05,.05),"rail",false)
	
func _ground_entry()->void:
	# Return the exact authored street leaf to its original aperture as a moving object.
	var hinge:=Node3D.new();hinge.name="Hinge";hinge.position=Vector3(-.7195,1.149,0);add_child(hinge)
	# The original physical aperture and moving leaf are both now 2.10 m,
	# matching the 2.084 m apartment doors. Preserve the authored door atlas.
	var leaf_ratio:=2.10/1.817932
	_model("mrsanya_door",Vector3(-2.695+.7195,-1.149*leaf_ratio,4.658),PI,Vector3(1,1.25*leaf_ratio,1),false,hinge)
	_box(Vector3(.7195,1.05,.00),Vector3(1.439,2.10,.045),"",true,hinge)
	_box(Vector3(1.16,1.04,.055),Vector3(.035,.19,.09),"steel",false,hinge)
	_box(Vector3(1.16,1.04,-.055),Vector3(.035,.19,.09),"steel",false,hinge)
	# One continuous interior lintel, flush with the plaster plane, and a
	# fitted painted-steel inner box. Outside cladding/porch stays authored.
	_box(Vector3(0,3.476,.07),Vector3(1.44,.454,.16),"plaster")
	for side:float in [-1.,1.]:
		_box(Vector3(side*.738,2.199,.094),Vector3(.039,2.10,.158),"lift_steel",false)
	_box(Vector3(0,3.268,.094),Vector3(1.515,.038,.158),"lift_steel",false)
	# Low, smooth threshold joins actual exterior stairs to the raised indoor floor.
	_entry_ramp(0,1.439,-.12,.82,1.149,1.272,true)
	_box(Vector3(0,1.269,.82),Vector3(1.39,.025,.045),"lift_steel",false)
	# Source tread rays: y .272/.574/.872 at z −2.985/−2.680/−2.3625,
	# and the actual flat canopy platform begins at z −2.195, y 1.149.
	# Centre the playable slope on the physical tread sequence. A short
	# overlap into the ground/top tread keeps the ~42° walkable surface
	# below the player's max floor angle, without jump or a 0.78m sink.
	_entry_ramp(0,1.42,-3.285,-2.05,.02,1.149,false)
	_entry_ramp(0,1.42,-2.05,-.12,1.149,1.149,false)
	# Original visible treads, stringers and canopy remain untouched.
	for side:float in [-1.,1.]:
		_box(Vector3(side*.81,.82,-1.62),Vector3(.10,1.59,2.88),"",true)
	_mount_lamp(Vector3(1.06,1.23,-.15),PI,.58)
	_label("ПОДЪЕЗД 2",Vector3(0,3.37,-.179),PI,.0015)
	_entry_intercom_panel()

# Small terracotta finish on the actual marked rear portal plane, not a
# new facade: source Object_3 extends x=.7191..1.5734, z=-.14308,
# original porch floor y=1.149, raised canopy underside y=3.492.
func _entry_intercom_panel()->void:
	# Continue the same ceramic finish down across the marked white skirting.
	_box(Vector3(1.14625,2.3205,-.155),Vector3(.854,2.343,.022),"entry_panel",false).name="EntryTerracottaGrout"
	_entry_terracotta_tiles(.71925,1.149,.854,2.343,10,28,"EntryTerracottaTiles")
	# The marked wall face just above the door (not the porch ceiling) is
	# the 243 mm tall raised lintel strip: finish it with the same tile row.
	_box(Vector3(0,3.3705,-.155),Vector3(1.4385,.243,.022),"entry_panel",false).name="EntryTerracottaLintelGrout"
	_entry_terracotta_tiles(-.71925,3.249,1.4385,.243,17,3,"EntryTerracottaLintelTiles")
	# Street-side camera sees this on its left; the existing dark piece on
	# the opposite side is the real moving door handle, not another intercom.
	var base:=Vector3(.944,2.590,-.180)
	var intercom:=Node3D.new();intercom.name="EntryIntercom";intercom.position=base;add_child(intercom)
	_box(Vector3(0,0,-.013),Vector3(.132,.226,.030),"lift_steel",false,intercom)
	_box(Vector3(0,0,-.032),Vector3(.120,.214,.009),"steel",false,intercom)
	for i:int in range(4):
		_box(Vector3(0,.084-float(i)*.008,-.038),Vector3(.074,.004,.004),"plinth",false,intercom)
	var symbols:=["1","2","3","4","5","6","7","8","9","*","0","#"]
	for i:int in range(12):
		var x:float=.035-float(i%3)*.035
		var y:float=.029-float(i / 3)*.031
		_box(Vector3(x,y,-.040),Vector3(.027,.024,.007),"lift_steel",false,intercom)
		_label(symbols[i],base+Vector3(x,y,-.045),PI,.00027)
	_label("ВЫЗОВ",base+Vector3(0,-.096,-.040),PI,.00024)
	for corner:Vector2 in [Vector2(-.051,.095),Vector2(.051,.095),Vector2(-.051,-.095),Vector2(.051,-.095)]:
		_box(Vector3(corner.x,corner.y,-.038),Vector3(.006,.006,.003),"lift_steel",false,intercom)

func _tile_face(st:SurfaceTool,points:Array[Vector3],uvs:Array[Vector2],normal:Vector3)->void:
	for k:int in [0,1,2,0,2,3]:
		st.set_normal(normal);st.set_uv(uvs[k]);st.add_vertex(points[k])

func _entry_terracotta_tiles(x0:float,y0:float,width:float,height:float,columns:int,rows:int,id:String)->void:
	# Approximately 8.5 cm ceramic modules; one batched mesh per actual panel.
	# Recessed beige-grey joints and a 1 mm edge bevel use the same material.
	var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pitch_x:=width/float(columns);var pitch_y:=height/float(rows)
	for row:int in range(rows):
		for col:int in range(columns):
			var l:=x0+float(col)*pitch_x+.00175;var r:=l+pitch_x-.0035
			var b:=y0+float(row)*pitch_y+.00175;var t:=b+pitch_y-.0035
			var a:=Vector3(l,b,-.167);var c:=Vector3(r,b,-.167);var d:=Vector3(r,t,-.167);var e:=Vector3(l,t,-.167)
			var f:=Vector3(l+.001,b+.001,-.174);var g:=Vector3(r-.001,b+.001,-.174);var h:=Vector3(r-.001,t-.001,-.174);var j:=Vector3(l+.001,t-.001,-.174)
			var u:=float(1+posmod(col*7+row*3,8))*.10+.027;var v:=float(1+posmod(col*3+row*5,8))*.1+.027
			var tex:Array[Vector2]=[Vector2(u,v+.040),Vector2(u+.040,v+.040),Vector2(u+.040,v),Vector2(u,v)]
			_tile_face(st,[f,g,h,j],tex,Vector3(0,0,-1))
			_tile_face(st,[a,c,g,f],tex,Vector3(0,-.7,-.7).normalized())
			_tile_face(st,[c,d,h,g],tex,Vector3(.7,0,-.7).normalized())
			_tile_face(st,[d,e,j,h],tex,Vector3(0,.7,-.7).normalized())
			_tile_face(st,[e,a,f,j],tex,Vector3(-.7,0,-.7).normalized())
	st.generate_tangents();var tiles:=MeshInstance3D.new();tiles.name=id;tiles.mesh=st.commit();tiles.material_override=palette["entry_terracotta"];add_child(tiles)

func _entry_ramp(x:float,width:float,z0:float,z1:float,y0:float,y1:float,draw:bool)->void:
	var body:=StaticBody3D.new();body.position=Vector3(x,(y0+y1)*.5-.032,(z0+z1)*.5);body.rotation.x=-atan2(y1-y0,z1-z0);add_child(body)
	var size:=Vector3(width,.06,sqrt(pow(z1-z0,2)+pow(y1-y0,2))+.04)
	var shape:=BoxShape3D.new();shape.size=size
	var col:=CollisionShape3D.new();col.shape=shape;body.add_child(col)
	if draw:
		var mesh:=BoxMesh.new();mesh.size=size;mesh.material=palette["terrazzo"];var visual:=MeshInstance3D.new();visual.mesh=mesh;body.add_child(visual)

func _make_cabin()->void:
	cabin=Node3D.new();cabin.name="MovingElevatorCab";cabin.position=Vector3(.90,BASE_Y,3.67+LIFT_DELTA);add_child(cabin)
	_box(Vector3(0,-.08,.93),Vector3(1.65,.16,1.86),"terrazzo",true,cabin)
	_box(Vector3(0,2.19,.93),Vector3(1.65,.18,1.86),"lift_steel",true,cabin)
	for x:float in [-.82,.82]:
		_box(Vector3(x,1.10,.93),Vector3(.07,2.20,1.86),"wood",true,cabin)
		_box(Vector3(x*.92,.95,.93),Vector3(.035,.04,1.50),"steel",false,cabin)
	_box(Vector3(0,1.10,1.86),Vector3(1.65,2.20,.07),"wood",true,cabin)
	_model("POD_CageLamp",Vector3(-.15,0,1.80),PI,Vector3.ONE,true,cabin)
	var cab_light:=OmniLight3D.new();cab_light.position=Vector3(0,2.04,1.25);cab_light.light_color=Color("#efcaa3");cab_light.light_energy=.78;cab_light.omni_range=2.8;cabin.add_child(cab_light)
	var panel:=RideButton.new();panel.name="CabinFloorOne";panel.entrance=self;panel.position=Vector3(.735,1.12,.50);panel.rotation.y=PI*.5;cabin.add_child(panel);ride_panel=panel
	var box:=BoxShape3D.new();box.size=Vector3(.25,.37,.09);var col:=CollisionShape3D.new();col.shape=box;panel.add_child(col)
	_box(Vector3.ZERO,Vector3(.18,.30,.055),"steel",false,panel)
	for floor_number:int in range(1,6):
		var line:float=.105-(floor_number-1)*.052
		_box(Vector3(0,line,-.036),Vector3(.064,.037,.014),"lift_steel",false,panel)
		var number:=Label3D.new();number.text=str(floor_number);number.font=FONT;number.position=Vector3(0,line,-.046);number.rotation.y=PI;number.font_size=42;number.pixel_size=.00067;number.outline_size=0;number.shaded=true;panel.add_child(number)
	# Cabin door edge and stainless sill frame the threshold; a low flush
	# rail and small ventilation grille give the compact room a real finish.
	_box(Vector3(0,-.018,.04),Vector3(1.57,.035,.08),"lift_steel",false,cabin)
	_box(Vector3(0,2.03,1.815),Vector3(.48,.12,.02),"lift_steel",false,cabin)
	for slot:int in range(8):_box(Vector3(-.19+slot*.055,2.03,1.803),Vector3(.035,.035,.008),"rubber",false,cabin)
	# Real, continuous closed shaft around the moving cabin. Doors are at each storey.
	var shaft_height:=float(storeys)*PITCH
	for x:float in [-.06,1.86]:_box(Vector3(x,BASE_Y+shaft_height*.5,4.64+LIFT_DELTA),Vector3(.13,shaft_height,1.94),"concrete")
	_box(Vector3(.90,BASE_Y+shaft_height*.5,5.61+LIFT_DELTA),Vector3(2.04,shaft_height,.13),"concrete")
	_box(Vector3(.90,BASE_Y+shaft_height,4.64+LIFT_DELTA),Vector3(2.04,.15,1.94),"concrete")

func _request_lift(index:int,_actor:Node=null)->void:
	if lift_busy or not shaft_doors.has(index) or lift_open_floor==index or not cabin:return
	lift_busy=true
	if lift_open_floor>=0:
		await _door_animation(lift_open_floor,false)
	_sound(false)
	if cabin_floor!=index:
		var travel:=create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		travel.tween_property(cabin,"position:y",BASE_Y+index*PITCH,.6+absf(float(index-cabin_floor))*.45)
		await travel.finished
	cabin_floor=index
	await _door_animation(index,true)
	lift_busy=false

func _door_animation(index:int,opening:bool)->void:
	var record:Dictionary=shaft_doors[index]
	var col:CollisionShape3D=(record["gate"] as Node3D).get_child(0) as CollisionShape3D
	if not opening:col.set_deferred("disabled",false);lift_open_floor=-1
	var t:=create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	t.tween_property(record["left"],"position:x",-.585 if opening else 0.,.70)
	t.tween_property(record["right"],"position:x",.585 if opening else 0.,.70)
	await t.finished
	if opening:col.set_deferred("disabled",true);lift_open_floor=index
	_sound(true)

func _ride_to_ground(actor:Node)->void:
	if lift_busy or lift_open_floor<1 or not actor is Node3D or not flow or not cabin:return
	var p:=actor as Node3D
	var rel:=cabin.to_local(p.global_position)
	if absf(rel.x)>.70 or rel.z<.24 or rel.z>1.68:return
	lift_busy=true;flow.call("_lock",true)
	await _door_animation(lift_open_floor,false)
	var start:=cabin.position.y
	var move:=create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	move.tween_method(func(t:float):
		cabin.position.y=lerpf(start,BASE_Y,t)
		p.global_position=cabin.to_global(rel)
		flow.call("_set_story_camera",(p.get_node("Head") as Node3D).global_transform)
		,0.,1.,.85+float(cabin_floor)*.62)
	await move.finished
	cabin_floor=0;cabin.position.y=BASE_Y;p.global_position=cabin.to_global(rel)
	if p is CharacterBody3D:(p as CharacterBody3D).velocity=Vector3.ZERO
	await _door_animation(0,true)
	flow.call("_unlock");lift_busy=false

func _sound(latch:bool)->void:
	var fx:=AudioStreamPlayer3D.new();fx.position=Vector3(.90,BASE_Y+cabin_floor*PITCH+1.,3.73+LIFT_DELTA)
	fx.stream=preload("res://assets/audio/foley_b/latch_iron.ogg") if latch else preload("res://assets/audio/foley_b/door_inner_close.ogg")
	fx.volume_db=-25;fx.max_distance=5.;fx.bus="SFX" if AudioServer.get_bus_index("SFX")>=0 else "Master";add_child(fx);fx.finished.connect(fx.queue_free);fx.play()

