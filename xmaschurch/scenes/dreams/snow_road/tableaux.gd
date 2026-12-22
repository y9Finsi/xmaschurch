extends "res://scenes/dreams/snow_road/stage_kit.gd"
## Tableaux use a three-quarter open side facing up the road.
var points:Dictionary={}
var cubes:Array[Node3D]=[]
var moving_cube:Node3D
var gift:Tween
var receiving:Node3D
var scarf_transferred:=false
var young:Node3D
var swing_people:Node3D
var family_photo_camera:Marker3D
var garland:Node3D
var daughter_star:Node3D
var holiday_family:Node3D
var holiday_crown:Vector3
var holiday_star_grip_offset:Vector3
var holiday_family_on_crown:=Vector3.ZERO
var phone:Node3D
var funeral:Node3D
var mourners:Node3D
var garage_doors:Array[Node3D]=[]
var voice_posts:Array[Node3D]=[]
var bottle:Node3D
var demon:Node3D
var playground:Node3D
var ring:AudioStreamPlayer3D
var tv:AudioStreamPlayer3D
var wind:AudioStreamPlayer
var indoor_light:OmniLight3D
var flash:SpotLight3D
const LIZA_PHOTO_MASK := (1<<20)-1-(1<<15)
const PHOTOGRAPHER_LAYER := 1<<15
var holiday_camera_actor:Node3D
var holiday_fir:Node3D
var holiday_star_start:=Vector3.ZERO
var holiday_timer_label:Label3D
var holiday_glow:OmniLight3D
var holiday_tick:AudioStreamPlayer3D
var holiday_shutter:AudioStreamPlayer3D
var holiday_counting:Tween
var after_gate:=false
var mobile_thermos:Node3D
var thermal_cap:MeshInstance3D
var thermal_stream:MeshInstance3D
var tea_pour_weight:=0.
var tea_has_cap:=false
var tea_at_lips:=false
var stop_block=preload("res://scenes/dreams/snow_road/bus_blocking.gd").new()
var lens_glint:MeshInstance3D
var flash_envelope:Tween
const FOLEY:="res://assets/audio/foley_b/"

func stage(n:String,at:Vector3,ry:=0.)->Node3D:
	var a:=group(self,n,at,ry)
	points[n]=a
	return a

func warm_memories()->void:
	var home:=stage("Tower",Vector3(.61,0,-16),-.08)
	var parquet:=StandardMaterial3D.new()
	parquet.albedo_texture=preload("res://assets/dream1_apartment/parquet_worn.png")
	parquet.albedo_color=Color("bfb1a5")
	parquet.roughness=.87;parquet.uv1_triplanar=true;parquet.uv1_scale=Vector3(1.15,1.,1.15)
	box(home,"OldFloor",Vector3(0,-.075,.02),Vector3(4.42,.14,3.55),parquet)
	var papered:=StandardMaterial3D.new()
	papered.albedo_texture=preload("res://assets/models/psx_furniture_clean/PSX_Furniture_1_Clean_GLB/GLB_Photo/wall_lounge_2m_T_wallpaper_regency_ps1.png")
	papered.uv1_scale=Vector3(2,1,1)
	papered.roughness=.91
	papered.albedo_color=Color("ad9379")
	var trim:=surface("5e4534")
	box(home,"WallInMemory",Vector3(.47,1.19,-1.55),Vector3(3.64,2.4,.08),papered)
	box(home,"CurtainReturn",Vector3(-1.25,1.20,-.97),Vector3(.12,2.4,1.18),papered)
	box(home,"CeilingShadowLip",Vector3(.48,2.43,-.55),Vector3(3.64,.10,2.12),surface("5d5853"))
	# A real doorway straddles the snow; the family is visible THROUGH the doorway,
	# with a short return wall and the sofa's base grounded, not a flat backboard.
	box(home,"ReturnWall",Vector3(2.19,1.19,-.42),Vector3(.10,2.39,2.05),papered)
	box(home,"ReturnSkirting",Vector3(2.12,.072,-.43),Vector3(.055,.145,2.05),trim)
	box(home,"RearCornice",Vector3(.94,2.36,-1.38),Vector3(2.75,.07,.095),trim)
	var faded:=surface("6b503a")
	box(home,"WalkThroughJambLeft",Vector3(-2.23,1.13,.72),Vector3(.085,2.26,.105),faded)
	box(home,"WalkThroughJambRight",Vector3(2.03,1.13,.72),Vector3(.082,2.26,.105),faded)
	box(home,"WalkThroughLintel",Vector3(-.10,2.26,.72),Vector3(4.34,.105,.12),faded)
	box(home,"PictureRail",Vector3(.93,1.89,-1.38),Vector3(2.73,.032,.044),trim)
	box(home,"Baseboard",Vector3(.93,.07,-1.37),Vector3(2.73,.14,.08),trim)
	model(home,"Sofa",OLD+"sofa_floral_2seat.glb",Vector3(0,0,-.83),.98)
	var side_table:=model(home,"FamilySideTable",OLD+"side_table_round.glb",Vector3(1.39,0,-.48),.55)
	side_table.rotation.y=.22
	model(home,"OldCupAtTheSofa",DRESS+"mug.glb",Vector3(1.36,.56,-.50),.084)
	model(home,"Pendant",DRESS+"pendant.glb",Vector3(0,2.1,0),.48)
	orb(home,"Filament",Vector3(0,2.11,.01),.046,surface("ffd397",0.,2.6))
	lamp(home,"Chandelier",Vector3(-.02,2.03,.07),"f2c59e",.92,4.25,true)
	lamp(home,"FallenTowerWarmth",Vector3(-.35,.88,.80),"eec298",.39,1.92)
	lamp(home,"SofaFacesFill",Vector3(-.89,1.47,.25),"dfc4b1",.43,2.22)
	var fill:=SpotLight3D.new()
	fill.position=Vector3(.0,1.99,.10)
	fill.light_color=Color("ffba75")
	fill.spot_range=4.2
	fill.light_energy=1.46
	fill.spot_angle=47.
	home.add_child(fill)
	fill.look_at(home.to_global(Vector3(.02,.58,-.13)))
	var rug:=model(home,"ThreadbareRug",OLD+"rug_rect.glb",Vector3(.04,.012,.16),.028)
	rug.scale=Vector3(.65,1.,.70)
	# Measured from the actual floral GLB: top cushion .597 m (not the .49 m lower piping), front lip -.37 m,
	# usable seat approx. X ±.70. Hips bear weight on it; soles reach .017.
	var par1:=shadow_actor(home,"Mother",0,Vector3(-.42,.02,-.66),1.055,-.018,1)
	par1.stage_locked_facing=true;par1.rotation.y=-.15
	par1.set_pose_mirrored(true)
	par1.fit_seat(Vector2(.79,.605),Vector3(-.46,.615,-.57),.017,.40,true)
	par1.look_beat=.052
	var par2:=shadow_actor(home,"Father",3,Vector3(.41,.49,-.66),1.075,.015,1)
	par2.stage_locked_facing=true;par2.rotation.y=.10
	par2.set_pose_mirrored(true)
	par2.fit_seat(Vector2(.51959,.60181),Vector3(.42,.615,-.57),.017,.40,false)
	par2.look_beat=-.045
	var block_boy:=shadow_actor(home,"Boy",1,Vector3(.18,.015,.48),1.,-.012,3)
	block_boy.stage_locked_facing=true
	block_boy.rotation.y=-.30
	block_boy.workshop_piece=box(home,"BlockUnderHisFingers",Vector3(.20,.064,.51),Vector3.ONE*.089,surface("bf8962",.04))
	# A child's hand-sized tower, out of the face sightline from either jamb.
	for i in 8:
		var x:float=[-.255,-.140,-.025,-.197,-.083,-.137,-.137,-.137][i]
		var y:float=[.057,.057,.057,.168,.168,.279,.390,.501][i]
		if i==7:
			# The falling GLB has its pivot at the sole. Use that same paint,
			# dimensions and front face at rest (not a flat box changing at takeoff).
			var cap:=group(home,"PaintedCubeTop",Vector3(x,y+.014,.46))
			var top:=model(cap,"RedCubeAtTheTop","res://assets/dream1_apartment/toy_red_cube.glb",Vector3.DOWN*.0555,.112)
			top.rotation.y=-home.rotation.y
			cubes.append(cap)
		else:cubes.append(box(home,"PaintedCube",Vector3(x,y+.014,.46),Vector3.ONE*.111,surface(["a34d3f","d6ad6b","42646d","879573"][i%4])))
	moving_cube=model(self,"RedCube","res://assets/dream1_apartment/toy_red_cube.glb",Vector3(.21,.013,-14.7),.112)
	moving_cube.hide()
	var swing:=stage("Childhood",Vector3(-2.74,0,-48),.23)
	var rig:=Swing.new()
	rig.has_live_rider=true
	swing.add_child(rig)
	swing_people=group(swing,"Figures")
	var pushes:=shadow_actor(swing_people,"Father",3,Vector3(.13,0,-.66),1.02,.046,3)
	pushes.stage_locked_facing=true
	pushes.rotation.y=-.38
	pushes.inspection_pose=0
	pushes.alternate=false
	var boy:=shadow_actor(rig.pivots[1],"Boy",1,Vector3(0,-1.834,.133),.90,-.010,2)
	boy.stage_locked_facing=true
	boy.rotation.y=0.
	rig.bind_live_rider(boy,pushes)
	boy.add_to_group("snow_road_swing_boy")
	lamp(swing,"SkyBetweenSnow",Vector3(-1.7,3.4,.95),"9cc2db",2.45,7.)
	lamp(swing,"ColdAlongCrossbar",Vector3(.55,2.63,1.34),"99bdbc",.91,3.8)
	var stop:=stage("BusStop",Vector3(-1.38,0,-80),.66)
	build_stop(stop)
	# The imported shelter already has a roof and support frame. A second
	# built-out canopy put a redundant black post directly in front of Liza.
	young=shadow_actor(stop,"YoungHero",3,Vector3(-1.15,.14,.29),1.,.025,2)
	receiving=shadow_actor(stop,"Liza",0,Vector3(.45,.15,.19),.91,.018,2)
	receiving.scale=Vector3.ONE*.97
	young.call("set_scarf",1)
	mobile_thermos=model(stop,"Thermos",THERMOS,Vector3(-.93,.71,.22),.23)
	var lid:=CylinderMesh.new()
	lid.top_radius=.036;lid.bottom_radius=.033;lid.height=.040;lid.radial_segments=12;lid.cap_top=false
	thermal_cap=mesh_node(stop,"RedCupFromHisThermos",lid,Vector3.ZERO,surface("88524b",.10))
	var inside:=CylinderMesh.new();inside.top_radius=.0335;inside.bottom_radius=.029;inside.height=.029;inside.radial_segments=16;inside.cap_top=false
	var porcelain:=surface("74403b",.08);porcelain.cull_mode=BaseMaterial3D.CULL_FRONT
	mesh_node(thermal_cap,"HollowInside",inside,Vector3(0.,.005,0.),porcelain)
	thermal_cap.hide()
	var tea:=CylinderMesh.new();tea.top_radius=.0035;tea.bottom_radius=.003;tea.height=1.;tea.radial_segments=6
	thermal_stream=mesh_node(stop,"WarmTea",tea,Vector3.ZERO,surface("c78854",.05,.33))
	thermal_stream.hide()
	stop_block.setup(self)
	var holiday:=stage("NewYear",Vector3(.53,0,-112),1.51)
	var old_room:=room(holiday)
	old_room.get_node("CeilingLamp").position=Vector3(.61,2.22,-1.12)
	_build_christmas(holiday,old_room)


func _build_christmas(holiday:Node3D,old_room:Node3D)->void:
	holiday_family=shadow_actor(holiday,"YoungFather",3,Vector3(-.53,0,-.22),1.02,.015,3)
	holiday_family.rotation.y=-1.24
	holiday_family.stage_locked_facing=true
	holiday_family.alternate=false # hard pins for the planted reach, not billboards
	holiday_family.inspection_pose=0
	holiday_family.inspection_motion=false
	# Keep the room, spin and crown exactly where they were. The new coupled
	# pose has a load-bearing lower forearm under both thighs, and a second
	# hand visibly on her hip. These joints don't slide relative to each other
	# while her non-weight-bearing arm releases the one physical ornament.
	var printed_star:=Vector3(-.53,0.,-.22)+Basis(Vector3.UP,-1.24)*Vector3(.367,1.619,0.)
	var hand_depth:Vector3=holiday_family.global_basis.z.normalized()
	var hand_side:Vector3=holiday_family.global_basis.x.normalized()
	holiday_star_grip_offset=hand_side*.019+hand_depth*.015+Vector3.UP*.012
	var reach_height:=holiday.to_local(_daughter_star_contact()).y
	holiday_family.scale*=(printed_star.y-holiday_star_grip_offset.y)/maxf(reach_height,.01)
	var reach:Vector3=holiday.to_local(_daughter_star_contact()+holiday_star_grip_offset)
	holiday_family.position+=Vector3(printed_star.x-reach.x,0.,printed_star.z-reach.z)
	holiday_family_on_crown=holiday_family.position
	holiday_star_start=holiday_family_on_crown-Vector3(.070,0.,.088)
	holiday_family.position=holiday_star_start
	holiday_fir=model(holiday,"HolidayFir",FIR,Vector3(printed_star.x,0,printed_star.z),printed_star.y-.032)
	holiday_fir.rotate_y(-.42)
	holiday_fir.scale=Vector3(1.62,1.,1.62)
	_density_inside_holiday_fir()
	daughter_star=star(holiday,"StarOnTree",printed_star,.092)
	daughter_star.rotation.y=holiday_family.rotation.y
	holiday_crown=daughter_star.global_position
	daughter_star.global_position=_daughter_star_contact()+holiday_star_grip_offset
	garland=group(holiday,"Garland",holiday_fir.position)
	var radius:PackedFloat32Array=holiday_fir.get_meta(&"fir_radii",PackedFloat32Array())
	var tree_h:float=holiday_fir.get_meta(&"target_height_m")
	for i in 36:
		var t:=lerpf(.23,.90,float(i)/35.)
		var angle:=i*.71
		var band:=floori(t*20.)
		var rr:=.51*(1.-t)+.07 if radius.is_empty() else maxf(.06,radius[band]*1.24)
		if not radius.is_empty() and radius[band]<.06:
			rr=maxf(.06,maxf(radius[maxi(0,band-1)],radius[mini(19,band+1)])*1.18)
		orb(garland,"Bulb",Vector3(sin(angle)*rr,tree_h*t,cos(angle)*rr),.021,surface(["de8057","ddbe7e","c96855","aab77c"][i%4],.05,1.3))
	garland.hide()
	for j in 6:
		var x:float=cos(j*1.7)*.46
		var z:float=sin(j*1.7)*.46
		var g:=group(holiday,"Parcel",holiday_fir.position+Vector3(x+.12,0,z+.16))
		g.rotation.y=j*.35
		box(g,"Box",Vector3(0,.12,0),Vector3(.3,.24,.26),surface(["802f35","d3ad69","657668"][j%3]))
		box(g,"Ribbon",Vector3(0,.122,0),Vector3(.04,.247,.266),surface("e0c07e"))
	holiday_camera_actor=shadow_actor(holiday,"LizaWithCamera",0,Vector3(-1.37,0,1.00),.98,.025,2)
	holiday_camera_actor.stage_locked_facing=true
	holiday_camera_actor.rotation.y=-2.32
	holiday_camera_actor.set_render_layer(PHOTOGRAPHER_LAYER)
	family_photo_camera=Marker3D.new()
	family_photo_camera.name="LizaCamera"
	holiday.add_child(family_photo_camera)
	_align_photo_lens()
	indoor_light=lamp(holiday,"Chandelier",Vector3(-.35,1.93,-.50),"ffc88c",1.28,5.1,true)
	for b in old_room.get_node("CeilingLamp").find_children("*","GeometryInstance3D",true,false):b.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lamp(holiday,"ChristmasFaceFill",Vector3(-1.15,1.53,.52),"ffdab9",.65,2.86)
	holiday_glow=lamp(holiday,"GarlandRoomBounce",holiday_fir.position+Vector3(0,.94,.23),"ffa76e",0.,2.5)
	lamp(holiday,"AmberInTheBoughs",holiday_fir.position+Vector3(-.33,1.01,.35),"e8c899",.47,2.36)
	lamp(holiday,"ColdBeyondTheApartment",Vector3(-2.23,1.12,-.62),"93acca",.39,2.31)
	var cv:=old_room.get_node("TV") as Node3D
	cv.rotation.y=-.65
	var monitor:=QuadMesh.new();monitor.size=Vector2(.333,.226)
	mesh_node(cv,"ChristmasCRT",monitor,Vector3(-.081,.899,.212),surface("2a3847",0,.42))
	holiday_timer_label=lettering(cv,"NewYearCountdown","23:59",Vector3(-.083,.902,.220),.00157,"e4eece")
	holiday_timer_label.no_depth_test=false
	holiday_timer_label.shaded=false
	holiday_timer_label.outline_size=2
	lamp(holiday,"TVAmber",cv.position+Vector3(-.21,1.,.47),"afc7df",.32,2.5)
	flash=SpotLight3D.new()
	flash.name="CamcorderFlash"
	flash.light_color=Color("fff2e2")
	flash.light_energy=0.
	flash.spot_range=4.65
	flash.spot_angle=34.
	flash.spot_attenuation=.92
	holiday.add_child(flash)
	flash.global_transform=family_photo_camera.global_transform
	# A small real flash at the lens reads even from beside the road. It
	# depth-tests like the camera body, and is excluded from Liza's own photo.
	var halo:=QuadMesh.new();halo.size=Vector2(.134,.134)
	var lens_mat:=ShaderMaterial.new();lens_mat.shader=preload("res://scenes/dreams/snow_road/optical_glint.gdshader")
	lens_glint=mesh_node(holiday,"FlashAtLizasLens",halo,Vector3.ZERO,lens_mat)
	lens_glint.layers=PHOTOGRAPHER_LAYER
	lens_glint.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_align_photo_lens()
	tv=sound(holiday,"Chimes",FOLEY+"bell_single.ogg",cv.position+Vector3.UP,-13.,11.)
	holiday_tick=sound(holiday,"TVCountdownTick",FOLEY+"clock_tick.ogg",cv.position+Vector3.UP,-18.,9.)
	holiday_shutter=sound(holiday,"CamcorderShutter",FOLEY+"cassette_click.ogg",family_photo_camera.position,-13.,8.)


func _density_inside_holiday_fir()->void:
	var original:=holiday_fir.find_children("A_LOD0","MeshInstance3D",true,false)[0] as MeshInstance3D
	if original.mesh.get_surface_count()<2:return
	var branch_mesh:=ArrayMesh.new()
	branch_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,original.mesh.surface_get_arrays(1))
	var needles:=original.mesh.surface_get_material(1).duplicate() as StandardMaterial3D
	if needles:
		needles.albedo_color=Color(.74,1.,.80)
		needles.roughness=.95
		branch_mesh.surface_set_material(0,needles)
		original.set_surface_override_material(1,needles)
	# Fill gaps using only the original foliage surface. No new trunks,
	# no lower LODs, and the crown point still shares the hand's world anchor.
	for i in 3:
		var branches:=mesh_node(original,"ChristmasNeedleSprigs",branch_mesh,Vector3(0,-.13*i,0))
		branches.rotation.y=.63+float(i)*1.29
		branches.scale=Vector3(1.-.13*i,.992-.019*i,1.-.13*i)
		branches.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _align_photo_lens()->void:
	if not is_instance_valid(family_photo_camera):return
	var drawn_axle:Vector3=holiday_camera_actor.animated_pin_world(Vector2(.088,.133),&"arm")
	var centre:Vector3=holiday_family.authored_pin(&"frame",Vector2(.540,.442),&"torso").lerp(_daughter_star_contact(),.28)
	if daughter_star:centre=centre.lerp(holiday_fir.global_position+Vector3.UP*.99,.24)
	var dir:=drawn_axle.direction_to(centre)
	family_photo_camera.global_position=drawn_axle+dir*.038
	family_photo_camera.look_at(centre)
	if flash:flash.global_transform=family_photo_camera.global_transform
	if lens_glint:
		# The virtual viewpoint sits in front of her camera; emitting from that
		# viewpoint detached the bulb from the painted physical lens at side angles.
		lens_glint.global_position=holiday_camera_actor.animated_pin_world(Vector2(.101,.126),&"arm")+holiday_camera_actor._paper.global_basis.z.normalized()*.008

	if holiday_shutter:holiday_shutter.global_position=family_photo_camera.global_position


func _photo_impulse()->void:
	_align_photo_lens()
	holiday_shutter.play()
	_flash_fraction(1.)
	flash_envelope=create_tween()
	flash_envelope.tween_interval(.076) # 2–3 exposures at 30 Hz
	flash_envelope.tween_method(_flash_fraction,1.,0.,.194).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

func _flash_fraction(weight:float)->void:
	flash.light_energy=8.4*weight
	(lens_glint.material_override as ShaderMaterial).set_shader_parameter("power",weight)

func _tea_action_pending()->bool:return stop_block.pending()

func _countdown_word(words:String)->void:
	holiday_timer_label.text=words
	if words!="00:00":holiday_tick.play()


func _start_christmas_countdown()->void:
	if holiday_counting and holiday_counting.is_running():holiday_counting.kill()
	holiday_counting=create_tween()
	for digit in ["  03","  02","  01"]:
		holiday_counting.tween_callback(_countdown_word.bind(digit))
		holiday_counting.tween_interval(.85)


func _daughter_star_contact()->Vector3:
	return holiday_family.authored_pin(&"palm",Vector2(.911,.121),&"arm")


func _reach_for_holiday_crown()->void:
	var from:Vector3=holiday_family.position
	var tw:=create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_method(func(t:float):
		holiday_family.position=from.lerp(holiday_family_on_crown,t)
		daughter_star.global_position=_daughter_star_contact()+holiday_star_grip_offset
	,0.,1.,.69)


func _leave_holiday_star()->void:
	var drop_m:=daughter_star.global_position.distance_to(holiday_crown)
	daughter_star.set_meta(&"grip_release_error_m",drop_m)
	# Same 3D prop throughout: only its driving anchor changes on contact.
	daughter_star.global_position=holiday_crown
	holiday_family.set_star_released()
	var tw:=create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(holiday_family,"position",holiday_family.position-Vector3(.081,0.,.165),.66)

func build_stop(p:Node3D) -> void:
	var direct:="res://assets/dream3/bus_stop.glb"
	if ResourceLoader.exists(direct):
		model(p,"YardShelter",direct,Vector3.ZERO,2.65)
	else:
		# Sheet-metal replacement when the licensed external pack is unavailable.
		var paint:=surface("586e70",.52)
		for x in [-1.96,1.96]:
			for z in [-.65,.61]: box(p,"Post",Vector3(x,1.24,z),Vector3(.07,2.48,.07),paint)
			box(p,"SidePanel",Vector3(x,.74,-.10),Vector3(.045,1.22,1.08),paint)
		box(p,"BackPanel",Vector3(0,1.2,-.68),Vector3(4.0,2.28,.075),paint)
		box(p,"Roof",Vector3(0,2.52,-.08),Vector3(4.29,.115,1.72),paint).rotation.x=.042
		box(p,"SnowCap",Vector3(0,2.60,-.08),Vector3(4.32,.065,1.71),preload("res://assets/materials/grounds/snow.tres")).rotation.x=.042
		model(p,"Bench",DRESS+"bench.glb",Vector3(0,0,-.08),.85)
	for m in p.get_node("YardShelter").find_children("*","MeshInstance3D",true,false) if p.has_node("YardShelter") else []:
		for i in m.mesh.get_surface_count():
			var base:=m.get_active_material(i) as StandardMaterial3D
			if base and ("sign" in base.resource_name.to_lower() or "label" in base.resource_name.to_lower()):
				var muted:=base.duplicate() as StandardMaterial3D
				muted.albedo_color*=Color(.49,.49,.49,1.)
				muted.metallic=0.;muted.roughness=.95
				muted.emission_enabled=false
				m.set_surface_override_material(i,muted)
	box(p,"PrintedSchedule",Vector3(1.28,1.62,-.59),Vector3(.43,.59,.029),surface("d1c39e"))
	for i in 7: box(p,"TimetableInk",Vector3(1.26,1.81-i*.05,-.57),Vector3(.27,.009,.005),surface("4c4845"))
	lettering(p,"Timetable","17",Vector3(1.27,1.81,-.55),.0028,"3e3c37")
	box(p,"Tube",Vector3(0,2.35,-.33),Vector3(.80,.055,.095),surface("8d7354",.1,.17))
	lamp(p,"Sodium",Vector3(.02,1.97,.40),"efb681",.69,4.3,false)
	var tube:=box(p,"WarmTube",Vector3(.0,2.24,-.12),Vector3(.76,.051,.074),surface("a7815e",.0,.22))
	var cone:=SpotLight3D.new()
	cone.position=Vector3(0,2.18,.55)
	cone.light_color=Color("ffa355")
	cone.light_energy=2.2
	cone.spot_range=4.4
	cone.spot_angle=53.
	cone.spot_attenuation=1.75
	cone.shadow_enabled=true
	p.add_child(cone)
	cone.look_at(p.to_global(Vector3(-.02,.75,.21)))
	lamp(p,"TeaInTheirHands",Vector3(-.06,1.46,.82),"f5cfa3",1.42,1.68)

func last_call()->void:
	var tel:=stage("LastCall",Vector3(.8,0,-151))
	model(tel,"BedsideCabinet",OLD+"chest_of_drawers.glb",Vector3.ZERO,.78)
	phone=Phone.new()
	phone.name="Phone"
	phone.position.y=.78
	tel.add_child(phone)
	solid(tel,"TableSolid",Vector3(0,.37,0),Vector3(.62,.75,.55))
	var phone_light:=SpotLight3D.new()
	phone_light.name="ColdSpot";phone_light.position=Vector3(-.83,2.67,.76)
	phone_light.light_color=Color("c3cbd1");phone_light.light_energy=3.8;phone_light.spot_angle=31.;phone_light.spot_range=4.2;phone_light.spot_attenuation=1.25;phone_light.shadow_enabled=true
	tel.add_child(phone_light);phone_light.look_at(tel.to_global(Vector3(0,.65,.025)))
	ring=sound(tel,"RotaryRing","res://assets/audio/dream_2/rotary_ring.wav",Vector3.UP*.90,-8.,26.,true)
	funeral=stage("Cemetery",Vector3(-1.13,0,-178),.08)
	var art:=preload("res://scenes/dreams/snow_road/road_art_direction.gd").new()
	funeral.add_child(art)
	art.burial(funeral)
	for j in range(1,9):
		var pos:=Vector3(-2.35+float(j%4)*1.48,.015,-2.68-floor(j/4.)*1.33+.22*sin(j*2.))
		model(funeral,"Cross",CEM+"Gravestone_Cross_01.glb",pos,1.54 if j==0 else 1.11+.22*fmod(j*.27,1.),-.17+j*.055)
	mourners=group(funeral,"Mourners")
	# Two irregular arcs frame the central cross. Empty gaps are deliberate:
	# the viewer can read a face turned away or a hand raised to the mouth.
	for j in 24:
		var row:=j/8
		var a:float=lerpf(-1.48,1.47,float(j%8)/7.)+.11*sin(j*.93)+.072*row
		var side:= -1. if j%8<4 else 1.
		# The head of the cross has a clean gap above it; compressed clusters
		# fall away behind the foreground son's shoulder.
		var pos:=Vector3(-.15+side*.48+sin(a)*(2.06+.60*row)+.19*cos(j*.79),.01,-1.62-cos(a)*(1.49+.96*row)-.21*row+.11*sin(j*.68))
		var actor:=shadow_actor(mourners,"Mourner%02d"%j,[0,3,0,4,2,0][j%6],pos,.86+.09*fmod(j*.283,1.)+.075*row,0.,0)
		actor.alternate=false
		actor.stage_locked_facing=true
		# Each figure faces the actual burial rather than eye-contacting the
		# visitor. Blend the solid funeral arc with a small readable front.
		var toward_grave:=Vector3(-.16,0.,.60)-Vector3(pos.x,0.,pos.z)
		actor.rotation.y=atan2(toward_grave.x,toward_grave.z)*.77+.12*sin(j*1.4)
	var mourner:=shadow_actor(funeral,"SonAtTheGrave",3,Vector3(.79,.01,.89),.98,0.,2)
	mourner.alternate=false
	var angel_rig:=preload("res://scenes/characters/angel/angel_3d.tscn").instantiate() as Node3D
	angel_rig.name="CemeteryAngel"
	angel_rig.position=Vector3(-.15,.01,-6.10)
	angel_rig.set("current_pose","idle")
	angel_rig.set("world_height",1.68)
	angel_rig.set("self_illumination",0.06)
	angel_rig.set("glow_strength",0.0)
	mourners.add_child(angel_rig)
	lamp(funeral,"SnowGlare",Vector3(-1.25,2.72,-.34),"aabbae",.72,5.8)
	funeral.hide()

