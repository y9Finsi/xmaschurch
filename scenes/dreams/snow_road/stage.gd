extends "res://scenes/dreams/snow_road/tableaux.gd"
## Player stays in one space from the first snowflake to the glass.
const WIND_SNOW_AMOUNT := 950
const WIND_SNOW_WARMUP := 4.0
var snow:GPUParticles3D
var fog:Environment
var walk:Node3D
var gates_sound:AudioStreamPlayer3D
var funeral_seen:=false
var end_seen:=false
var bottle_seen:=false
var snow_cube_path:Tween
var end_floor:Node3D
var deck:Node3D
var sent:Dictionary={}
var stop_coast:=0.
var glass_glint:OmniLight3D
var childhood_light:OmniLight3D
var pickup_hand:Node3D
var scenic:Node3D
var passage:Node3D
signal father_path_ready
signal garage_final_contact
signal garage_final_approached
signal phone_motion_finished
var _phone_in_motion := false
signal memory_dissolving(marker:StringName)
signal memory_dissolved(marker:StringName)
var garage_final_has_met:=false
var garage_final_in_reach:=false
var _garage_final_armed:=false
var _preparing_father := false
var father_path_open := false
var _father_glimpse: Node3D
var _father_glimpse_mesh: GeometryInstance3D
var _father_glimpse_tween: Tween
var _father_creak: AudioStreamPlayer3D
const FinaleDemon := preload("res://scenes/characters/demon_girl_3d.gd")
var _demon_act: Tween
var _demon_key: OmniLight3D
var _demon_light_intro: Tween
var _demon_retiring_lights:=Vector2.ZERO
var _track_material: ShaderMaterial
var _first_friend:Node3D
var _first_shot:Node3D
var _first_spirit:MeshInstance3D
var _first_bottle:Node3D
var _first_pour_weight:=0.
var _first_pour_motion:Tween
var _grief_nod: Tween
var _first_bottle_rest:Transform3D
var _tea_pour_motion:Tween
var _tea_sip_motion:Tween
var _garage_stations:Array[Dictionary]=[]
var _garage_contact_log:Array=[]
const Dream3Score := preload("res://scenes/dreams/snow_road/dream3_score.gd")
const KITCHEN_TABLE := "res://assets/world_rework_art/kitchen_table/wooden_table_02.glb"
var song:Dream3Score
var _family_wind_tail:Tween
var _family_exit_state:Dictionary = {}

func _ready()->void:
	fog=get_parent().get_node("WorldEnvironment").environment
	walk=get_parent().get_node("Player")
	_mount_road_weather()
	warm_memories()
	last_call()
	dark_memories()
	bottle=preload("res://scenes/dreams/snow_road/bottle.gd").new()
	bottle.name="SixteenStoreys"
	bottle.position=Vector3(0,0,-357.9)
	add_child(bottle)
	demon=preload("res://scenes/characters/demon_girl_3d.tscn").instantiate()
	demon.name="DemonAtTheGlass"
	demon.position=Vector3(2.8,0,-349)
	demon.set("emotion",1)
	demon.prepare_finale_staging()
	add_child(demon)
	demon.hide()
	glass_glint=lamp(self,"GlassReturnsHerFace",Vector3.ZERO,"d5d5d5",0.,3.1)
	_demon_key=lamp(self,"DemonCloseFilament",Vector3.ZERO,"ededed",0.,3.55)
	glass_glint.light_cull_mask=FinaleDemon.FINALE_INK_LAYER
	_demon_key.light_cull_mask=FinaleDemon.FINALE_INK_LAYER
	bottle.exclude_ink_from_reflections(FinaleDemon.FINALE_INK_LAYER)
	playground=stage("Temptation",Vector3(7.2,0,-349.8),-.77)
	box(playground,"PatchOfChildhoodSnow",Vector3(0,-.10,.05),Vector3(3.6,.16,2.4),preload("res://assets/materials/grounds/snow.tres"))
	playground.add_child(Swing.new())
	shadow_actor(playground,"Father",3,Vector3(.5,0,-.92),1.,0.,0)
	_father_glimpse=group(self,"SwingCrossbarInTheFog",playground.position,playground.rotation.y)
	_father_glimpse_mesh=box(_father_glimpse,"DistantGreenBeam",Vector3(0,2.3,0),Vector3(2.46,.078,.086),surface("638279",.41,.15))
	_father_glimpse_mesh.transparency=1.
	_father_glimpse.hide()
	_father_creak=sound(self,"AFirstSwingCreak",FOLEY+"pew_creak.ogg",playground.position+Vector3.UP*1.24,-20.,13.)
	childhood_light=lamp(playground,"LightFromHome",Vector3(-1.,2.9,-.5),"f6cc98",0.,10.,true)
	playground.hide()
	fog=fog.duplicate()
	get_parent().get_node("WorldEnvironment").environment=fog
	wind=AudioStreamPlayer.new()
	wind.stream=preload("res://assets/audio/foley_b/wind_forest.ogg")
	wind.volume_db=-26.
	add_child(wind)
	wind.finished.connect(wind.play)
	_start_arrival_wind.call_deferred()
	song=Dream3Score.new()
	song.name="Dream3Score"
	add_child(song)
	# The art review fixture intentionally removes the story controller.
	song.configure(walk,get_parent().get_node_or_null("Dream3Story/Cemetery") as Node3D,wind)
	passage=preload("res://scenes/dreams/snow_road/memory_passage.gd").new()
	passage.name="MemoryPassage"
	add_child(passage)
	passage.initialize(self,points,walk,fog)
	_bind_memory_cast()
	set_process(true)

func _start_arrival_wind() -> void:
	if await SceneHandoff.wait_until_revealed(get_parent()) and is_instance_valid(wind):
		wind.play()


func _mount_road_weather()->void:
	deck=$SnowRoad
	scenic=$SnowRoad/FloatingMemories
	_track_material=($SnowRoad/UndividedTrack as MeshInstance3D).material_override as ShaderMaterial
	# Static snow and lane collision are authored in road_static.tscn. Only
	# the weather and suspended, animated memories are mounted at runtime.
	var art:=preload("res://scenes/dreams/snow_road/road_art_direction.gd").new()
	deck.add_child(art)
	art.flotsam(scenic)
	var pm:=ParticleProcessMaterial.new()
	pm.emission_shape=ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents=Vector3(14.,5.5,15.)
	pm.direction=Vector3(.29,-1.,.12)
	pm.spread=18.
	pm.initial_velocity_min=1.35
	pm.initial_velocity_max=2.7
	pm.gravity=Vector3(.08,-.13,.025)
	pm.scale_min=.54
	pm.scale_max=1.05
	snow=GPUParticles3D.new()
	snow.name="WindSnow"
	snow.amount=WIND_SNOW_AMOUNT
	snow.lifetime=5.
	snow.preprocess=WIND_SNOW_WARMUP
	snow.visibility_aabb=AABB(Vector3(-20,-20,-20),Vector3(40,40,40))
	snow.process_material=pm
	snow.local_coords=false
	var flake:=SphereMesh.new()
	flake.radius=.018
	flake.height=.036
	flake.radial_segments=4
	flake.rings=1
	flake.material=surface("c2cbd1",0,.18)
	snow.draw_pass_1=flake
	snow.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	TapePreferences.changed.connect(_sync_wind_snow_budget)
	_sync_wind_snow_budget()
	add_child(snow)

func _sync_wind_snow_budget() -> void:
	if not is_instance_valid(snow):
		return
	var low := TapePreferences.uses_low_render_budget()
	var wanted_amount := 380 if low else WIND_SNOW_AMOUNT
	var wanted_warmup := 1.1 if low else WIND_SNOW_WARMUP
	if snow.preprocess != wanted_warmup:
		snow.preprocess = wanted_warmup
	if snow.amount != wanted_amount:
		snow.amount = wanted_amount


func _worn_garage_enamel(tint:Color, stamped:bool) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = preload("res://scenes/dreams/snow_road/garage_iron.gdshader")
	material.set_shader_parameter("coat",Vector3(tint.r,tint.g,tint.b))
	material.set_shader_parameter("corrosion",preload("res://assets/textures/finish_library/iron.png"))
	material.set_shader_parameter("corrosion_normal",preload("res://assets/textures/final_world/rusty_iron_n.png"))
	material.set_shader_parameter("stamped_leaf",stamped)
	return material


func dark_memories()->void:
	var shot:=stage("TheFirstDrink",Vector3(1.09,0,-207),-.24)
	garage(shot,true,false)
	box(shot,"WeatheredHingePost",Vector3(-1.97,1.12,1.32),Vector3(.10,2.24,.10),_worn_garage_enamel(Color("625e56"),false))
	var wing:=box(shot,"OpenGateOnTheSnow",Vector3(-1.99,1.07,.71),Vector3(.09,2.14,1.36),_worn_garage_enamel(Color("534743"),true))
	wing.rotation.y=.14
	var dinner:=stage("Dinner",Vector3(1.05,0,-232),PI/2)
	var dinner_room:=room(dinner)
	_tone_kitchen(dinner_room,.33)
	var table:=_kitchen_table(dinner,"SupperTable",Vector3(-.15,0,-.18),.75)
	for mesh in table.find_children("*","GeometryInstance3D",true,false):
		mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	model(dinner,"ChairAtFarCorner",DRESS+"kitchen_chair.glb",Vector3(.76,0,.26),.81,.31)
	var plate:=model(dinner,"ColdPlate",PROP+"dirty_plate.glb",Vector3(-.40,.756,-.45),.036)
	for m in plate.find_children("*","MeshInstance3D",true,false):
		var ceramic:=m.get_active_material(0).duplicate() as StandardMaterial3D
		if ceramic:
			ceramic.albedo_color=Color(.57,.56,.55)
			ceramic.metallic=0.;ceramic.roughness=.90
			m.material_override=ceramic
	var seated_husband:=shadow_actor(dinner,"Hero",3,Vector3(.76,.125,.29),.96,.012,0)
	seated_husband.look_beat=-.045
	var protecting_wife:=shadow_actor(dinner,"Liza",0,Vector3(-.79,0,.38),.99,.028,1)
	protecting_wife.stage_locked_facing=true
	protecting_wife.rotation.y=-1.70
	var leaning_child:=shadow_actor(dinner,"Daughter",1,Vector3(-.932,0,.415),.94,-.020,0)
	leaning_child.stage_locked_facing=true
	leaning_child.rotation.y=-1.48
	lamp(dinner,"SingleBulb",Vector3(-.54,2.15,-.22),"c9ae90",.92,4.1,false)
	lamp(dinner,"FaceAtSupper",Vector3(.34,1.59,-.45),"d8c2a3",.91,2.26,false)

	var empty:=stage("EmptyHall",Vector3(1.05,0,-254),PI/2)
	var vacant_room:=room(empty)
	_tone_kitchen(vacant_room,.22)
	var fallen:=shadow_actor(empty,"FatherBySofa",3,Vector3(-.16,.028,.50),1.04)
	fallen.rotation.y=-1.13
	fallen.stage_locked_facing=true
	fallen.alternate=false
	var fallen_bottles:=[Vector3(-.25,.01,.45),Vector3(-.08,.01,.12),Vector3(-.39,.01,.27),Vector3(-.72,.01,-.46),Vector3(-1.02,.01,-.63),Vector3(.39,.01,-.69),Vector3(.47,.01,-.58)]
	for i in fallen_bottles.size():
		var pos:Vector3=fallen_bottles[i]
		var b:=model(empty,"EmptyBottle",PROP+"beer_bottle.glb",pos,.27,-i)
		if i%4!=0:
			b.rotation.z=PI/2-.06
			b.position.y=.055
	lamp(empty,"MutedCRT",Vector3(-.63,.61,-1.23),"a5bdf3",1.22,5.2)
	lamp(empty,"CRTOnHisSleeve",Vector3(-.37,.28,.71),"88a5cc",.59,1.50)
	_soften_room_edge(empty,vacant_room)
	for i in [0,5]:
		var litter:=Vector3(-1.62+.32*i,.022,-204.2+fmod(i*.723,1.3))
		var discarded:=model(deck,"DiscardedBottleAtFirstShot",PROP+"beer_bottle.glb",litter,.26,1.42)
		discarded.rotation.z=PI*.48
	var rows:=stage("RepeatedGarages",Vector3(0,0,-275))
	for i in 7:
		var dz:float=-2.-8.*i
		var bays:Array[Node3D]=[]
		var hinges:Array[Node3D]=[]
		for side in [-1.,1.]:
			var offset:=.22 if side>0. else -.14
			var shed:=group(rows,"Station%02d_%s"%[i+1,"Right" if side>0. else "Left"],Vector3(side*4.61,0.,dz+offset),-side*1.10)
			var first_hinge:=garage_doors.size()
			garage(shed,false,true)
			bays.append(shed)
			for j in range(first_hinge,garage_doors.size()):hinges.append(garage_doors[j])
		_garage_stations.append({"number":i+1,"z":rows.global_position.z+dz,"bays":bays,"hinges":hinges,"closed":false})
	gates_sound=sound(rows,"SteelDoorEcho",FOLEY+"door_temple_close.ogg",Vector3(0.,1.14,-50.),-7.,40.)


func glass_eye_line()->Vector3:
	return bottle.glass_eye_line()


func settle_glass_reach(player:CharacterBody3D,head:Node3D)->void:
	await bottle.settle_contact(player,head)


func _tone_kitchen(apt:Node3D,intensity:float)->void:
	var service:=apt.get_node_or_null("ServiceRooms")
	if not service:return
	for l in service.find_children("*","Light3D",true,false):
		(l as Light3D).light_energy*=intensity


func _soften_room_edge(set_piece:Node3D,room_instance:Node3D)->void:
	var entrance_floor:=room_instance.get_node("FloorMain/Mesh") as MeshInstance3D
	var room_bounds:AABB=set_piece.global_transform.affine_inverse()*entrance_floor.global_transform*entrance_floor.get_aabb()
	var x:=room_bounds.position.x
	var y:=room_bounds.end.y
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 24:
		for corner in [[0,0],[0,1],[1,0],[1,0],[0,1],[1,1]]:
			var t:float=(i+int(corner[0]))/24.
			var slide:=float(corner[1])
			var depth:=.24+.071*sin(t*24.)+.039*sin(t*43.)
			var z:=lerpf(room_bounds.position.z+.05,room_bounds.end.z-.06,t)
			st.set_uv(Vector2(slide,t))
			st.add_vertex(Vector3(x+lerpf(-.29,depth,slide),y+.008+.006*sin(t*8.),z))
	st.generate_normals()
	var powder:=ShaderMaterial.new()
	powder.shader=preload("res://scenes/dreams/snow_road/snow_sill.gdshader")
	powder.set_shader_parameter("powder",preload("res://assets/textures/pbr_refboard/snow_powder_color_roughness.png"))
	var sill:=mesh_node(set_piece,"PowderAtExposedSill",st.commit(),Vector3.ZERO,powder)
	sill.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _kitchen_table(p: Node3D, title: String, at: Vector3, height: float) -> Node3D:
	var fitted := model(p, title, KITCHEN_TABLE, at, height)
	# Keep the tabletop footprint at the recipe's scale, including the first glass near its rim.
	fitted.scale = Vector3(1.315654, 1.0, 1.274159)
	return fitted


func garage(p:Node3D,first:bool,make_doors:bool)->void:
	# Garage GLB already authored to metres with the mouth at local +Z.
	var bay:=model(p,"OlegosGarage",BLOCK+"olego_open_garage_bay.glb",Vector3.ZERO,2.7)
	_kitchen_table(p,"Table",Vector3(-.09,0,.47),.70)
	var bottle_here:=model(p,"Bottle",PROP+"beer_bottle.glb",Vector3(.19,.70,.52),.29)
	var shot_here:=model(p,"ShotGlass",PROP+"empty_glass.glb",Vector3(.54 if first else -.08,.70,.68),.118 if first else .10)
	model(p,"LowChair",DRESS+"kitchen_chair.glb",Vector3(-.42,.01,-.21),.74,-.18)
	var hero:=shadow_actor(p,"HimAgain",3,Vector3(-.41,.119,-.21),.96,.031,1)
	hero.scale=Vector3.ONE*.96
	if first:
		if RenderingServer.get_current_rendering_method() != "gl_compatibility":
			var traces := preload("res://scenes/environment/local_traces/local_traces.gd")
			traces.mark(p,"GlassRingOnGarageTable",traces.RING,Vector3(.32,.70,.65),Vector2(.095,.095),-.53,Color("#624838bd"),true)
		_first_friend=shadow_actor(p,"Friend",2,Vector3(.27,0,.29),1.,.055,3)
		_first_bottle=bottle_here
		_first_bottle_rest=bottle_here.transform
		_first_shot=shot_here
		var stream:=CylinderMesh.new();stream.top_radius=.0033;stream.bottom_radius=.0045;stream.radial_segments=6;stream.height=1.
		_first_spirit=mesh_node(p,"StreamIntoTheShot",stream,Vector3.ZERO,surface("d3c1a7",.1,.65))
		_first_spirit.hide()
		var muted_friend:=shadow_actor(p,"SecondFriend",4,Vector3(-.98,0,.16),.94,-.043,2)
		muted_friend._mat.set_shader_parameter("ink_value",.63)
		_first_friend._mat.set_shader_parameter("ink_value",.89)
		lamp(p,"LitRimOfGlass",Vector3(.49,.95,.87),"e4c8a5",1.18,1.05)
	var light:=lamp(p,"Bulb",Vector3(.22,2.03,.93),"c8ac7c",2.2 if first else .56,5.,first)
	orb(p,"Filament",light.position,.056,surface("d7b581",0,1.5))
	if not make_doors:return
	voice_posts.append(p)
	_install_imported_hinges(bay,p)


func _install_imported_hinges(bay:Node3D,host:Node3D)->void:
	var aabb_side:=1. if host.global_position.x>0. else -1.
	var safe_clearance:=INF
	var rigid_count:=0
	for name_hint in ["LeftHinge","RightHinge"]:
		var pivot:=bay.find_child(name_hint,true,false) as Node3D
		if not pivot:
			push_error("Garage model has no authored hinge: "+name_hint)
			continue
		var leaf:=pivot.find_child("Leaf*",true,false) as MeshInstance3D
		if not leaf or not leaf.mesh:
			push_error("Garage hinge is missing its original metal: "+name_hint)
			continue
		var points:=PackedVector3Array()
		var tf:Transform3D=pivot.global_transform.affine_inverse()*leaf.global_transform
		for surface_index in leaf.mesh.get_surface_count():
			var arrays:=leaf.mesh.surface_get_arrays(surface_index)
			var verts:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
			var indic:PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
			if indic.is_empty():
				for v in verts:points.append(tf*v)
			else:
				# The GLB indexes each true half separately while sharing
				# its vertex buffer. Include only this leaf's used vertices.
				var used:={}
				for index in indic:
					if not used.has(index):
						used[index]=true
						points.append(tf*verts[index])
		if points.is_empty():continue
		var collision_bounds:=AABB(points[0],Vector3.ZERO)
		for vertex in points:collision_bounds=collision_bounds.expand(vertex)
		var motor:=AnimatableBody3D.new()
		motor.name="OriginalDoorCollision"
		motor.collision_layer=1
		motor.collision_mask=0
		var shape:=CollisionShape3D.new()
		var form:=BoxShape3D.new()
		form.size=Vector3(maxf(.065,collision_bounds.size.x-.022),collision_bounds.size.y,maxf(.049,collision_bounds.size.z))
		shape.shape=form
		shape.position=collision_bounds.get_center()
		motor.add_child(shape)
		pivot.add_child(motor)
		pivot.set_meta(&"original_garage_leaf",leaf.get_path())
		var authored:=pivot.rotation.y
		var hinge_parent:=pivot.get_parent_node_3d()
		# Keep leaflet, bolts, layer colours, and imported PBR. Sweep the
		# entire real mesh (not a proxy rectangle) to clear the player lane.
		for sample in 11:
			var angle:=lerpf(authored,0.,float(sample)/10.)
			var local:=Transform3D(Basis(Vector3.UP,angle),pivot.position)
			var hinge_frame:=hinge_parent.global_transform*local
			for vertex in points:
				safe_clearance=minf(safe_clearance,(hinge_frame*vertex).x*aabb_side)
		garage_doors.append(pivot)
		rigid_count+=1
	if rigid_count==2:
		var lateral_offset:=maxf(0.,1.46-safe_clearance)
		host.position.x+=aabb_side*lateral_offset
		host.set_meta(&"garage_sweep_clearance",safe_clearance+lateral_offset)

func _process(_delta:float)->void:
	if not is_instance_valid(walk) or not is_instance_valid(snow):return
	snow.global_position=walk.global_position+Vector3.UP*4.3
	if is_instance_valid(demon) and demon.visible:
		_position_demon_light()
	if family_photo_camera and points.NewYear.visible:_align_photo_lens()
	if points.BusStop.visible:stop_block.tick()
	if _first_pour_weight>0. and _first_friend and points.TheFirstDrink.visible:_align_first_pour()
	# Appearance on the road belongs exclusively to MemoryPassage.

func finish_memory(marker:StringName)->void:
	if passage:passage.finish(marker)


func memory_action_pending(marker:StringName)->bool:
	match marker:
		&"FirstApartment":return is_instance_valid(snow_cube_path) and snow_cube_path.is_running()
		&"BusStop":
			# The full scarf/tea choreography supplies its own queue check.
			if has_method(&"_tea_action_pending"):return bool(call(&"_tea_action_pending"))
			for motion:Tween in [gift,_tea_pour_motion,_tea_sip_motion]:
				if is_instance_valid(motion) and motion.is_running():return true
		&"Cemetery": return is_instance_valid(_grief_nod) and _grief_nod.is_running()
		&"FirstDrink":return is_instance_valid(_first_pour_motion) and _first_pour_motion.is_running()
	return marker==_garage_memory_key(_garage_stations.size()-1) and not _garage_final_armed


func _bind_memory_cast()->void:
	passage.set_action_pending_check(memory_action_pending)
	passage.cast_fade_started.connect(_on_memory_fade_started)
	passage.cast_fade_finished.connect(_on_memory_fade_finished)
	passage.watch_cast(&"FirstApartment",_people(points.Tower,[&"Mother",&"Father",&"Boy"]),[],2.55,.78)
	var on_seat:=get_tree().get_nodes_in_group(&"snow_road_swing_boy").filter(points.Childhood.is_ancestor_of)
	passage.watch_cast(&"Swing",swing_people.get_children()+on_seat,[],2.85,.85)
	passage.watch_cast(&"BusStop",[young,receiving],[mobile_thermos,thermal_cap],2.70,.78)
	passage.watch_cast(&"NewYear",[holiday_family,holiday_camera_actor],[],2.60,.88)
	# The kneeling son remains alone. His question and two poses are story
	# beats, but the remaining crowd is the group the player can approach.
	passage.watch_cast(&"Cemetery",mourners.get_children(),[],3.05,.96)
	passage.watch_cast(&"FirstDrink",_people(points.TheFirstDrink,[&"HimAgain",&"Friend",&"SecondFriend"]),[_first_bottle],2.75,.79)
	passage.watch_cast(&"Dinner",_people(points.Dinner,[&"Hero",&"Liza",&"Daughter"]),[],2.65,.78)
	passage.watch_cast(&"EmptyHall",_people(points.EmptyHall,[&"FatherBySofa"]),[],2.65,.88)
	for i in _garage_stations.size():
		var station:=_garage_stations[i]
		var threshold:=PackedVector2Array()
		var people:Array[Node3D]=[]
		for bay:Node3D in station.bays:
			people.append(bay.get_node("HimAgain"))
			var centre:=Vector3.ZERO
			var count:=0
			for hinge:Node3D in station.hinges:
				if not bay.is_ancestor_of(hinge):continue
				centre+=hinge.global_position
				count+=1
			if count>0:
				centre/=float(count)
				threshold.append(Vector2(centre.x,centre.z))
		station["threshold"]=threshold
		passage.watch_cast(_garage_memory_key(i),people,[],2.70,.63,threshold)


func _people(room:Node3D, names:Array[StringName])->Array[Node3D]:
	var actors:Array[Node3D]=[]
	for actor_name in names:
		actors.append(room.get_node(NodePath(actor_name)))
	return actors


func _garage_memory_key(index:int)->StringName:
	return StringName("Garage%d"%(index+1))


func _on_memory_fade_started(marker:StringName,_metres:float)->void:
	memory_dissolving.emit(marker)
	if not str(marker).begins_with("Garage"):return
	var index:=int(str(marker).trim_prefix("Garage"))-1
	if index==_garage_stations.size()-1:
		garage_final_in_reach=true
		garage_final_approached.emit()
	else:
		_close_garage_station(index,false)


func _on_memory_fade_finished(marker:StringName)->void:
	if marker==&"NewYear":
		# Leave the ornaments and readable faces until physical approach.
		# The local room keeps its lamp; the garland itself never pops away.
		create_tween().tween_property(holiday_glow,"light_energy",.16,1.25).set_trans(Tween.TRANS_SINE)
	memory_dissolved.emit(marker)


func arm_final_garage()->void:
	_garage_final_armed=true


func garage_exit_trigger_z() -> float:
	var station := _garage_stations.back() as Dictionary
	var far_edge := INF
	for at: Vector2 in station.threshold:
		far_edge = minf(far_edge, at.y)
	# A player hugging the walkable verge may miss the approach contour.
	# Crossing this plane still plays the last door; it has no collision.
	return far_edge - .72 if is_finite(far_edge) else float(station.z)


func wait_for_phone_motion() -> void:
	if _phone_in_motion:
		await phone_motion_finished


func _finish_phone_motion() -> void:
	_phone_in_motion = false
	phone_motion_finished.emit()


func apply_story_cue(cue:StringName)->void:
	if sent.has(cue):return
	sent[cue]=true
	if passage:passage.cue(cue)
	if is_instance_valid(song):song.story_cue(cue)
	match cue:
		&"entered": song.begin()
		&"apartment_laugh": voice_at(points.Tower,"ChildLaugh","child_laugh",Vector3(-.46,.72,.51),-16.)
		&"swing_father_laugh": voice_at(points.Childhood,"FatherLaugh","father_laugh",Vector3(-.12,1.53,-.79),-14.)
		&"bus_stop_laugh": voice_at(points.BusStop,"LizaLaugh","liza_laugh",Vector3(.45,1.04,0),-15.)
		&"cube_fall":
			moving_cube.show()
			var crest:=cubes.back() as Node3D
			var start:=crest.global_position-Vector3.UP*.0555 # GLB pivot is at its bottom; the BoxMesh used its centre.
			var land:=get_parent().get_node("Dream3Story/Cube") as Marker3D
			var on_the_snow:=Vector3(land.global_position.x,.006,land.global_position.z)
			# A world-space bounce over the rug, then a smaller spring on
			# packed snow. The prop ends at the exact E anchor.
			crest.hide()
			moving_cube.global_position=start
			snow_cube_path=create_tween().set_trans(Tween.TRANS_LINEAR)
			snow_cube_path.tween_method(func(f:float):
				var pos:=start.lerp(on_the_snow,smoothstep(0.,1.,f))
				var fall:=clampf(f/.60,0.,1.)
				pos.y=lerpf(start.y,on_the_snow.y,fall*fall)
				if f>.60 and f<=.84:
					pos.y+=.16*sin(PI*(f-.60)/.24)
				elif f>.84:
					pos.y+=.051*sin(PI*(f-.84)/.16)
				moving_cube.global_position=pos
				var spin:=smoothstep(0.,.94,f)
				moving_cube.rotation=Vector3(spin*TAU*2.,spin*2.4,spin*TAU)
				if f>.96:moving_cube.rotation=Vector3(0.,2.4,0.)
			,0.,1.,.88)
			snow_cube_path.tween_callback(moving_cube.set.bind("global_position",on_the_snow))
			for i in range(4,cubes.size()-1):
				var tw:=create_tween().set_parallel(true)
				tw.tween_property(cubes[i],"position",Vector3(-.62+i*.102,.070,.61+i*.042),.64)
				tw.tween_property(cubes[i],"rotation:z",PI*.5*(i%3),.65)
		&"cube_taken": moving_cube.hide()
		&"bus_stop_tea":stop_block.ask(1)
		&"tea_pour":stop_block.ask(2)
		&"tea_sip":stop_block.ask(3)
		&"new_year_countdown": _start_christmas_countdown()
		&"new_year_plant_star": _reach_for_holiday_crown()
		&"new_year_star_set": _leave_holiday_star()
		&"new_year_flash":_photo_impulse()
		&"new_year_garland":
			garland.show()
			create_tween().tween_property(holiday_glow,"light_energy",.48,.33)
		&"new_year_chimes":
			if holiday_counting and holiday_counting.is_running():holiday_counting.kill()
			_countdown_word("00:00")
			tv.play()
		&"new_year_laughter":
			voice_at(points.NewYear,"DaughtersLaugh","child_laugh",Vector3(-.10,1.36,.12),-15.)
			voice_at(points.NewYear,"ChristmasLaugh","liza_laugh",holiday_camera_actor.position+Vector3.UP*1.46,-18.)
		&"phone_ring": ring.play()
		&"phone_pickup":
			ring.stop()
			var rim:=lamp(phone.receiver,"BakeliteSoftEdge",Vector3(-.16,.07,.08),"b2c1ce",.23,.55)
			rim.shadow_enabled=false
			var edge:=box(phone.receiver,"ReceiverEdge",Vector3(.087,.043,.027),Vector3(.106,.007,.004),surface("414957",.32,.10))
			edge.rotation.z=.07
			var eye := get_viewport().get_camera_3d()
			if eye:
				_phone_in_motion = true
				await phone.lift_to(eye, Transform3D(Basis.from_euler(Vector3(.45, -.7, -.85)), Vector3(.20, -.22, -.30)))
				_finish_phone_motion()
		&"phone_hangup":
			_phone_in_motion = true
			if not phone.rested:
				phone.receiver.reparent(phone, true)
				await phone.put_down()
			var busy := sound(phone, "DeadLine", "res://assets/audio/dream_2/rotary_busy.wav", Vector3.ZERO, -12., 8.)
			busy.finished.connect(busy.queue_free, CONNECT_ONE_SHOT)
			busy.play()
			_finish_phone_motion()
		&"cemetery_reveal": funeral_seen=true
		&"cemetery_start":
			voice_at(funeral,"GrievingWoman","mourner",Vector3(-1.53,1.42,-1.6),-7.)
		&"grief_question":
			var grieving:Node=funeral.get_node("SonAtTheGrave")
			grieving.still_pose=grieving.next_pose
			_grief_nod = create_tween().set_trans(Tween.TRANS_SINE)
			_grief_nod.tween_property(grieving, "base_lean", -.035, .76)
		&"first_pour":
			_first_pour_motion=create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			_first_pour_motion.tween_property(self,"_first_pour_weight",1.,.58)
			_first_pour_motion.tween_interval(.48)
			_first_pour_motion.tween_property(self,"_first_pour_weight",.003,.36)
			_first_pour_motion.tween_callback(_finish_first_pour)
		&"bottle_distant":
			bottle.show_distant()
			bottle_seen=true
		&"garages_slam":
			_close_garage_station(_garage_stations.size()-1,true)
		&"garages_contact":
			# Final contact owns the steel impact and the wind bed only.
			gates_sound.play()
			wind.volume_db=-60.
		&"bottle_reveal":
			bottle.reveal_signature() # Weather and these details are independent.
		&"glass_ready": bottle.show_child_hand()
		&"glass_touch":
			bottle.start_contact()
			wind.volume_db=-63.
		&"glass_fingers": bottle.reach_after_aim()
		&"glass_release": bottle.lower_contact()
		&"demon_start_angel",&"demon_start_demon":
			_enter_demon(cue==&"demon_start_demon")
		&"demon_turn":
			_turn_demon_to_player()
		&"demon_approach":
			_step_demon_to_player()
		&"demon_smile":demon.set("emotion",3)
		&"demon_frown":
			demon.set("emotion",1)
		&"demon_laugh":
			demon.set("emotion",3)
			var laugh:=sound(demon,"SoftLaugh","res://assets/audio/dream_2/handset_chuckle.ogg",Vector3.UP*1.45,-15.,9.)
			laugh.play()
		&"father_offer":_hint_at_father()
		&"father_ending":_run_father_passage()
		&"family_ending": begin_family_departure()
		_:
			if str(cue).begins_with("garage_voice_"):
				var station:=int(str(cue).get_slice("_",2))-1
				if station<0 or station>=_garage_stations.size():return
				var bay:Node3D=_garage_stations[station].bays[station%2]
				var lamp_at:Light3D=bay.get_node("Bulb")
				var beat:=create_tween().set_trans(Tween.TRANS_SINE)
				beat.tween_property(lamp_at,"light_energy",1.98,.30)
				beat.tween_interval(.75)
				beat.tween_property(lamp_at,"light_energy",.56,.78)
				var src:=sound(bay,"TinEcho",FOLEY+"roof_beam.ogg",Vector3(0,1.5,.7),-19.,14.)
				src.finished.connect(src.queue_free)
				src.play()
			elif str(cue).begins_with("garage_line_done_"):
				var station:=int(str(cue).trim_prefix("garage_line_done_"))-1
				if station>=0 and station<_garage_stations.size():
					finish_memory(_garage_memory_key(station))


func begin_family_departure()->void:
	# The role of this cue is to quiet the outgoing room, not commit an
	# ending. Keep its presentation reversible if the bed cannot load.
	_family_exit_state = {
		"wind_db": wind.volume_db, "wind_position": wind.get_playback_position(),
		"wind_playing": wind.playing, "father_hint": _father_glimpse.visible,
	}
	_clear_father_hint()
	_family_wind_tail = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_family_wind_tail.tween_property(wind,"volume_db",-66.,1.)
	_family_wind_tail.tween_callback(wind.stop)


func cancel_family_departure()->void:
	if _family_exit_state.is_empty():return
	if _family_wind_tail and _family_wind_tail.is_valid():_family_wind_tail.kill()
	wind.volume_db = float(_family_exit_state.wind_db)
	if bool(_family_exit_state.wind_playing) and not wind.playing:
		wind.play(float(_family_exit_state.wind_position))
	if bool(_family_exit_state.father_hint):_hint_at_father()
	_family_exit_state.clear()


func garage_story_point(index:int)->Vector3:
	if index<0 or index>=_garage_stations.size():return Vector3(0.,0.,-323.)
	return Vector3(0.,0.,float(_garage_stations[index].z)+(4.44 if index==_garage_stations.size()-1 else 3.75))


func _close_garage_station(index:int,final_hit:bool)->void:
	if index<0 or index>=_garage_stations.size():return
	var station:=_garage_stations[index]
	if station.closed:return
	station.closed=true
	var beam_time:=.51
	var motion:=create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	for pivot in station.hinges:
		motion.tween_property(pivot,"rotation:y",0.,beam_time)
	var wpos:Vector3=walk.global_position
	_garage_contact_log.append([index+1,wpos.z,float(station.z),station.hinges.size()])
	print("D3_ROW_MOTION index=",index+1," player=",wpos," station_z=",station.z," original_leaves=",station.hinges.size()," climax=",final_hit)
	if final_hit:
		motion.finished.connect(func():
			garage_final_has_met=true
			garage_final_contact.emit()
		,CONNECT_ONE_SHOT)
	else:
		var side:Node3D=station.bays[index%2]
		var metal:=sound(side,"DoorTouchesItsFrame",FOLEY+"door_temple_close.ogg",Vector3(0.,1.1,1.68),-18.,14.)
		metal.finished.connect(metal.queue_free)
		motion.finished.connect(metal.play,CONNECT_ONE_SHOT)


func _upright_yaw(toward:Vector3)->float:
	var offset:=toward-demon.global_position
	return atan2(offset.x,offset.z)


func _position_demon_light()->void:
	# World/card-relative modelling lights. Mouse motions do not orbit the
	# key or smuggle the actress's palette into the glass or snowy ground.
	_demon_key.global_position=demon.to_global(Vector3(-.68,1.86,.67))
	glass_glint.global_position=demon.to_global(Vector3(.70,1.69,-.34))


func _enter_demon(trusted:bool)->void:
	var actor:=demon as FinaleDemon
	var p:Vector3=walk.global_position
	demon.global_position=bottle.demon_clear_of_glass(Vector3(p.x+(2.04 if trusted else 2.18),.009,p.z-.48))
	demon.rotation=Vector3(0.,_upright_yaw(p)+(.44 if trusted else .53),0.)
	actor.emotion=FinaleDemon.Emotion.THINKING
	actor.set_finale_ink_opacity(1.)
	actor.set_finale_boot_offsets(Vector3.ZERO,Vector3.ZERO)
	actor.set_finale_attention(bottle.glass_eye_line(),false,true)
	_position_demon_light()
	demon.show()
	_demon_light_intro=create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE)
	_demon_light_intro.tween_property(_demon_key,"light_energy",1.18 if trusted else .98,.62)
	_demon_light_intro.tween_property(glass_glint,"light_energy",.82,.76)
	bottle.lower_contact()


func _turn_demon_to_player()->void:
	if _demon_act and _demon_act.is_valid():_demon_act.kill()
	var actor:=demon as FinaleDemon
	actor.set_finale_attention(walk.global_position,true)
	# The pupils move first; the painted neck then leads one staged turn.
	# Pivot over a planted boot rather than rotating both soles across snow.
	var left_foot:=actor.finale_boot_local(0)
	var plant:=demon.to_global(left_foot)
	var from:float=demon.rotation.y
	var toward:=_upright_yaw(walk.global_position)
	_demon_act=create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_demon_act.tween_method(func(t:float):
		demon.rotation.y=lerp_angle(from,toward,t)
		demon.global_position=plant-demon.global_basis*left_foot
	,0.,1.,.61).set_delay(.15)
	_demon_act.tween_callback(actor.play_action).set_delay(.30)


func wait_for_demon_turn()->void:
	if _demon_act and _demon_act.is_running():
		await _demon_act.finished


func _step_demon_to_player()->void:
	var actor:=demon as FinaleDemon
	var start:=demon.global_position
	var axis:=walk.global_position-start
	axis.y=0.
	var gap:=1.67 if sent.has(&"demon_start_demon") else 1.78
	var stride:=minf(.58,maxf(0.,axis.length()-gap))
	var end:=bottle.demon_clear_of_glass(start+axis.normalized()*stride) as Vector3
	var travel:=end-start
	var in_card:=demon.global_basis.inverse()*travel
	_demon_act=create_tween()
	_demon_act.tween_method(func(t:float):
		var body:=smoothstep(.13,.86,t)
		var lead:=smoothstep(.015,.51,t)
		var follow:=smoothstep(.51,1.,t)*.78
		var lift:=.011*sin(t*PI)
		demon.global_position=start+travel*body+Vector3.UP*lift
		# On every grounded interval the local boot compensates the
		# translated card. The ink itself still shares a single atlas.
		var left:=in_card*(follow-body)
		var right:=in_card*(lead-body)
		left.y=sin(clampf((t-.51)/.49,0.,1.)*PI)*.038-lift
		right.y=sin(clampf((t-.015)/.495,0.,1.)*PI)*.079-lift
		actor.set_finale_boot_offsets(left,right)
	,0.,1.,.86)


func demon_world_eyes()->Vector3:
	return (demon as FinaleDemon).finale_world_eyes()


func demon_shot_eyes_local()->Vector3:
	return demon.to_local(demon_world_eyes())


func demon_shot_target(local_eyes:Vector3)->Vector3:
	# Chase the intentional step, not the sub-pixel blink/breath/lid of the
	# actress whose eye contact is now solving the same tracked camera.
	return demon.to_global(local_eyes)-Vector3.UP*.143


func _hint_at_father()->void:
	_father_glimpse.show()
	_father_creak.play()
	_father_glimpse_tween=create_tween().set_trans(Tween.TRANS_SINE)
	_father_glimpse_tween.tween_property(_father_glimpse_mesh,"transparency",.74,1.18)
	_father_glimpse_tween.tween_interval(1.3)
	_father_glimpse_tween.tween_property(_father_glimpse_mesh,"transparency",.91,1.45)


func _clear_father_hint()->void:
	if _father_glimpse_tween and _father_glimpse_tween.is_valid():_father_glimpse_tween.kill()
	_father_glimpse.hide()
	_father_creak.stop()


func _set_father_passage_visuals(veil:float, dissolve:float, reveal:float)->void:
	_demon_key.light_energy=_demon_retiring_lights.x*(1.-dissolve)
	glass_glint.light_energy=_demon_retiring_lights.y*(1.-veil)
	demon.set_finale_ink_opacity(1.-dissolve)
	bottle.retire_in_weather(dissolve)
	bottle.set_reflection_strength(1.-veil)
	childhood_light.light_energy=3.3*reveal
	_track_material.set_shader_parameter("father_path",reveal)
	if wind.playing:wind.volume_db=lerpf(lerpf(-63.,-35.,veil),-49.,reveal)


func _swap_behind_fog()->void:
	# The walker remains in the original snow world. Only the old destination
	# is retired under cover, never the weather, terrain, sky or camera.
	end_seen=true
	_clear_father_hint()
	# The authored corridor now owns the barriers. Retire only the tagged
	# verge bodies; terrain and end stops stay solid through both endings.
	for verge in deck.find_children("*", "StaticBody3D", true, false):
		if verge is StaticBody3D and verge.has_meta("snow_road_verge"):
			verge.collision_layer=0
	bottle.glass_block.collision_layer=0
	demon.hide()
	playground.show()


func _run_father_passage()->void:
	if _preparing_father:return
	_preparing_father=true
	if is_instance_valid(walk) and walk.has_method("set_footstep_scene_trim"):
		walk.call("set_footstep_scene_trim",-9.0)
	if _father_glimpse_tween and _father_glimpse_tween.is_valid():_father_glimpse_tween.kill()
	if not wind.playing:wind.play()
	if _demon_light_intro and _demon_light_intro.is_running():_demon_light_intro.kill()
	_demon_retiring_lights=Vector2(_demon_key.light_energy,glass_glint.light_energy)
	await passage.father_transition(playground.global_position,_set_father_passage_visuals,_swap_behind_fog)
	father_path_open=true
	father_path_ready.emit()



func voice_at(place:Node3D, source_name:String, take:String, local:Vector3, gain:float)->void:
	var player:=sound(place,source_name,"res://assets/dream3/sound/"+take+".ogg",local,gain,15.)
	player.finished.connect(player.queue_free)
	player.play()


func _draw_drink_stream(mesh:MeshInstance3D,from:Vector3,to:Vector3)->void:
	var v:=to-from
	var length:=v.length()
	if length<.004:return
	mesh.global_position=(from+to)*.5
	mesh.global_basis=Basis(Quaternion(Vector3.UP,v/length)).scaled_local(Vector3(1.,length,1.))


func _align_first_pour()->void:
	# Keep the rigged friend's arm locked at 0 so torso.png's cutout never exposes a duplicate sleeve/hand.
	_first_friend.pouring_bend=0.
	_first_friend._process(0.)
	var grip:Vector3=_first_friend.animated_pin_world(Vector2(.925,.218),&"arm")
	var rim:=_first_shot.to_global(Vector3(0,.117,0))
	var target:=rim+Vector3.UP*.15
	var toward:=grip.direction_to(target)
	var aim:Vector3=Vector3.UP.lerp(toward,_first_pour_weight*.96).normalized()
	_first_bottle.global_basis=Basis(Quaternion(Vector3.UP,aim))
	var held:=grip-aim*.145
	var resting:Vector3=(_first_bottle.get_parent() as Node3D).to_global(_first_bottle_rest.origin)
	_first_bottle.global_position=resting.lerp(held,smoothstep(0.,.32,_first_pour_weight))
	var throat:=_first_bottle.global_position+aim*.285
	_first_spirit.visible=_first_pour_weight>.76 and throat.y>rim.y+.010
	if _first_spirit.visible:_draw_drink_stream(_first_spirit,throat,rim)


func _finish_first_pour()->void:
	_first_spirit.hide()
	_first_friend.pouring_bend=0.
	_first_pour_weight=0.
	_first_bottle.transform=_first_bottle_rest
