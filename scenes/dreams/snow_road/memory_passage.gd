extends Node3D
## The weather and memory geometry share one physical strip. Future sets
## are already present beyond the traversable fog, not spawned by captions.
const Photometry := preload("res://scenes/dreams/snow_road/snow_road_photometry.gd")
const PAPER_INK := preload("res://scenes/dreams/snow_road/shadow_illustration.gdshader")
const SCARF_INK := preload("res://scenes/dreams/snow_road/scarf_world.gdshader")
const BY_CUE := {&"apartment_start":&"Tower", &"swing_start":&"Childhood", &"bus_stop_start":&"BusStop",
	&"new_year_start":&"NewYear", &"phone_ring":&"LastCall", &"cemetery_start":&"Cemetery",
	&"first_drink_start":&"TheFirstDrink", &"dinner_start":&"Dinner", &"empty_hall_start":&"EmptyHall",
	&"garages_start":&"RepeatedGarages"}
const BY_MARKER:={&"FirstApartment":&"Tower",&"Swing":&"Childhood",&"BusStop":&"BusStop",&"NewYear":&"NewYear",
	&"Cemetery":&"Cemetery",&"FirstDrink":&"TheFirstDrink",&"Dinner":&"Dinner",&"EmptyHall":&"EmptyHall"}
var room_nodes:Dictionary={}
var lamps:Dictionary={}
var blend:Dictionary={}
var allowed:Dictionary={}
var resolved:Dictionary={}
var center:Dictionary={}
var active:StringName=&""
var air:Environment
var photometry:Photometry
var walker:Node3D
var depth_mist:ShaderMaterial
var haze_mesh:MeshInstance3D
var mood:=0. # Camera-independent maximum of the current local light envelopes, for the QA trace.
var grave_grade:=0.
var reveal_weight:=0.
var _hall_crt: OmniLight3D
var _hall_sleeve: OmniLight3D
var father_active:=false
var father_cover:=0.
var father_open:=0.
var father_goal:=Vector3.ZERO
var pocket_places:=PackedVector4Array()
var pocket_brushes:=PackedVector4Array()
var pocket_keys:Array[StringName]=[]
var _cast_air_pixels:Image
var _cast_air_texture:ImageTexture
var _next_cast_air_sample:=0.0
var reverie:Node3D
var bottle: Node3D
var _glass_paper_face:Node3D
var _glaze_weather:ShaderMaterial
var _weather_materials: Array[ShaderMaterial] = []
var drift_nodes:Array[RoadDrifter]=[]
var time:=0.

signal cast_fade_started(marker:StringName, metres:float)
signal cast_fade_finished(marker:StringName)

enum CastState { PLAYING, WAITING_FOR_APPROACH, DISSOLVING, GONE }

# Actor retirement does not belong to the active fog pocket. A player can
# leave one vignette intact, read another, and come back to the first later.
var _cast:Dictionary={}
var _action_pending:Callable

class MemoryCast:
	var actors:Array
	var carried:Array
	var threshold:PackedVector2Array
	var radius:float
	var duration:float
	var state:=CastState.PLAYING

	func _init(people:Array, props:Array, reach:float, seconds:float, contour:PackedVector2Array)->void:
		actors=people
		carried=props
		radius=reach
		duration=seconds
		threshold=contour

	func distance_to(player_at:Vector3)->float:
		var player_xz:=Vector2(player_at.x,player_at.z)
		if threshold.size()==2:
			# Garage pairs own the whole opening across their real hinge
			# centres, not a longitudinal switch through the entire level.
			return player_xz.distance_to(Geometry2D.get_closest_point_to_segment(player_xz,threshold[0],threshold[1]))
		var closest:=INF
		for actor:Node3D in actors:
			if not is_instance_valid(actor):continue
			var at:=actor.global_position
			closest=minf(closest,player_xz.distance_to(Vector2(at.x,at.z)))
		return closest

class RoadDrifter:
	const LANE_EDGE := 4.15
	const LANE_MARGIN := .34
	var node:Node3D
	var anchor:Vector3
	var rest:Vector3
	var growl := 0.
	var buoyancy:float
	var phase:float
	var period:float
	var top_speed:float
	var speed := 0.
	var progress := 0.
	var influence := 0.
	var motion_weight := 0.
	var clear_x:float
	var reach:float
	var local_hull:AABB
	var geometries:Array[GeometryInstance3D]=[]
	var footprints:Array[Rect2]=[]
	var near_radius:float
	var far_radius:float
	var maximum_lift:float
	var hem_slide:float
	var pitch_limit:float
	var roll_limit:float
	var yaw_limit:float
	var response:float
	var sign_x:float
	var elbow:float
	var lane_at_shoulder:float
	var berth_x:float
	var bottle_center:Vector3
	var length_z:float
	var settled := false
	var presence := 1.

	func _init(prop:Node3D,glass:MeshInstance3D)->void:
		node=prop
		anchor=prop.position
		rest=prop.rotation
		sign_x=-1. if anchor.x<0. else 1.
		var mass:=clampf(float(prop.get_meta(&"drift_mass",.60)),0.,1.)
		buoyancy=1.-mass
		phase=float(prop.get_meta(&"sway_phase",0.))
		period=maxf(5.,float(prop.get_meta(&"sway_period",38.)))
		response=lerpf(1.31,.55,buoyancy)
		top_speed=lerpf(.12,.75,pow(buoyancy,1.50))*(1.+.16*sin(phase*.83+.61))
		var tier:=int(prop.get_meta(&"drift_tier",0))
		near_radius=[5.,8.,14.][tier]
		far_radius=[18.,25.,36.][tier]
		maximum_lift=lerpf(.16,.55,buoyancy)*(1.+.22*sin(phase*1.32))
		hem_slide=lerpf(.20,.39,buoyancy)*(1.-.21*sin(phase*1.32))
		pitch_limit=lerpf(.021,.145,buoyancy)*(1.+.25*sin(phase*2.42))
		roll_limit=lerpf(.028,.193,buoyancy)*(1.+.23*sin(phase*1.19))
		# A few light props visibly yaw; the skyline scarcely changes attitude.
		yaw_limit=lerpf(.022,.105,buoyancy)
		if buoyancy>.70 and sin(phase*2.29)>.18: yaw_limit+=.22
		var inv:=prop.global_transform.affine_inverse()
		var measured:=false
		for geometry in prop.find_children("*","GeometryInstance3D",true,false):
			var local:AABB
			if geometry is MeshInstance3D and geometry.mesh:
				local=geometry.get_aabb()
			elif geometry is MultiMeshInstance3D and geometry.multimesh:
				local=geometry.multimesh.get_aabb()
			else: continue
			var aabb:AABB=(inv*geometry.global_transform)*local
			local_hull=local_hull.merge(aabb) if measured else aabb
			measured=true
			geometries.append(geometry)
			footprints.append(Rect2(Vector2(aabb.position.x,aabb.position.z),Vector2(aabb.size.x,aabb.size.z)))
		# The cylindrical sweep stays safe even when the whole object leans or
		# yaws; pose wiggles and the actor's edge are outside this margin.
		var tilt:=absf(pitch_limit)+absf(roll_limit)
		for i in 8:
			var pt:=local_hull.get_endpoint(i)
			reach=maxf(reach,Vector2(pt.x,pt.z).length()+absf(pt.y)*sin(tilt))
		clear_x=LANE_EDGE+LANE_MARGIN+reach
		anchor.x=sign_x*maxf(absf(anchor.x),clear_x+hem_slide+.08)
		node.position=anchor
		if not is_instance_valid(glass):
			settled=true
			return
		# The real glass barrel is tilted. Its side rail and forward edge use
		# the world shape at this prop's height, including its complete sweep.
		var shell:=prop.get_parent_node_3d().global_transform.affine_inverse()*glass.global_transform
		var body:=glass.get_aabb()
		var half_h:=local_hull.size.y*.5+maximum_lift+.15
		var y_low:=clampf((anchor.y-half_h-shell.origin.y)/maxf(shell.basis.y.y,.01),body.position.y,body.end.y)
		var y_high:=clampf((anchor.y+half_h-shell.origin.y)/maxf(shell.basis.y.y,.01),body.position.y,body.end.y)
		bottle_center=shell*Vector3(0.,(y_low+y_high)*.5,0.)
		var radius:=maxf(body.size.x,body.size.z)*.5
		var e0:=shell*Vector3(0.,y_low,0.)
		var e1:=shell*Vector3(0.,y_high,0.)
		var barrel_x:=maxf(sign_x*e0.x,sign_x*e1.x)+radius*Vector2(shell.basis.x.x,shell.basis.z.x).length()
		var barrel_front:=maxf(e0.z,e1.z)+radius*Vector2(shell.basis.x.z,shell.basis.z.z).length()
		berth_x=maxf(clear_x+hem_slide+.27,barrel_x+reach+hem_slide+.76)+mass*1.40+.26*sin(phase)
		lane_at_shoulder=berth_x+.70+mass*.90+.24*cos(phase)
		elbow=maxf(.5,anchor.z-(barrel_front+reach+.37))
		var behind:=lerpf(5.8,11.7,mass)+1.74*sin(phase*2.)+reach*.27
		length_z=maxf(elbow+1.6,anchor.z-(bottle_center.z-behind))

	func distance_xz(p:Vector3)->float:
		var delta:=p-node.position
		var outer:=Vector2(delta.x,delta.z).length()-reach
		if outer>=far_radius: return outer
		# Transform position into this yawing object's frame, then query the
		# individual hulls projected in XZ. A bridge end responds before its
		# centre is nearby; floor/doors retain independent hulls in apartment cuts.
		var loc:=Basis(Vector3.UP,-node.rotation.y)*Vector3(delta.x,0.,delta.z)
		var nearest:=INF
		for rect in footprints:
			var dx:=maxf(maxf(rect.position.x-loc.x,loc.x-rect.end.x),0.)
			var dz:=maxf(maxf(rect.position.y-loc.z,loc.z-rect.end.y),0.)
			nearest=minf(nearest,dx*dx+dz*dz)
		return sqrt(nearest) if nearest<INF else outer

	func lane_at(s:float)->float:
		if s<elbow:
			# Different sizes follow related but not identical streamlines. Solve
			# their lateral approach BEFORE their swept hull meets the shoulder.
			var t:=smoothstep(0.,elbow,s)
			var inlet:=lerpf(absf(anchor.x),lane_at_shoulder,t)
			var bend_room:=maxf(0.,inlet-clear_x-hem_slide-.05)
			return inlet-minf(bend_room,.28+buoyancy*.56)*sin(t*PI)
		return lerpf(lane_at_shoulder,berth_x,smoothstep(elbow,length_z,s))

	func glide(dt:float,player_at:Vector3)->void:
		if settled or dt<=0.: return
		influence=1.-smoothstep(near_radius,far_radius,distance_xz(player_at))
		var residual:=.010+.004*sin(phase*1.81) # never above 1.4% when absent
		var metres_left:=maxf(0.,length_z-progress)
		var near_end:=maxf(.14,smoothstep(0.,3.4,metres_left))
		var target:=top_speed*lerpf(residual,1.,influence)*near_end
		var drag:=exp(-dt/response)
		# Integrate a first-order response exactly over this step rather than
		# recasting the entire scene age under the new weight.
		var push:=target*dt+(speed-target)*response*(1.-drag)
		speed=target+(speed-target)*drag
		var slope:=(lane_at(minf(length_z,progress+.065))-lane_at(progress))/.065
		progress+=minf(metres_left,maxf(0.,push)/sqrt(1.+slope*slope))
		var wake:=lerpf(.003,1.,influence)
		motion_weight=lerpf(motion_weight,wake,1.-exp(-dt/(response*1.31)))
		growl+=TAU/period*dt*lerpf(.13,1.,motion_weight)
		var a:=phase+growl
		var drift_out:=hem_slide*motion_weight*(.77*sin(a*.66+.33)+.23*sin(a*1.19-.67))
		var lift:=maximum_lift*motion_weight*(.78*sin(a*.87+.52)+.22*sin(a*1.13-.39))
		node.position=Vector3(sign_x*(lane_at(progress)+drift_out),anchor.y+lift,anchor.z-progress)
		node.rotation=rest+motion_weight*Vector3(pitch_limit*sin(a*.81-.17),yaw_limit*sin(a*.62+.98),roll_limit*sin(a*.73-.79))
		# Fade small objects only around the back/side, not in front of the
		# hands. Larger structures are mostly occulted by their side route.
		var tail:=3.1+3.9*(1.-buoyancy)
		if progress>length_z-tail:
			var cover:=1.-smoothstep(length_z-tail,length_z-.24,progress)
			if absf(cover-presence)>.008 or cover<=0.:
				presence=cover
				for m in geometries: m.set_instance_shader_parameter(&"suspended_presence",presence)
		if progress>=length_z-.04:
			# The state is terminal, not a hidden return to the entry point.
			# At this point the geometry has already lost all coverage.
			settled=true
			speed=0.
			presence=0.
			node.hide()

func initialize(stage:Node, locations:Dictionary, actor:Node3D,env:Environment)->void:
	walker=actor
	air=env
	bottle=stage.get_node_or_null("SixteenStoreys")
	if bottle:
		_glass_paper_face=bottle.get_node_or_null("BehindGlass/Liza") as Node3D
		var shell:=bottle.get_node_or_null("TiltedBottle/BlownGlass") as MeshInstance3D
		if shell:_glaze_weather=shell.material_override as ShaderMaterial
	# One world-space atmosphere. No camera-following FogVolume, native
	# density animation, or per-trigger visibility in a second fog system.
	air.fog_enabled=false
	air.volumetric_fog_enabled=false
	photometry=Photometry.new()
	photometry.name="SnowRoadPhotometry"
	add_child(photometry)
	photometry.configure(stage.get_parent().get_node_or_null("Dream3Story"),air,
		stage.get_node_or_null("DemonAtTheGlass") as Node3D)
	for raw_key in locations:
		var key:=StringName(raw_key)
		if key==&"Temptation":continue
		var room:Node3D=locations[raw_key]
		room_nodes[key]=room
		center[key]=room.global_position.z
		if key==&"EmptyHall":
			_hall_crt=room.get_node_or_null("MutedCRT") as OmniLight3D
			_hall_sleeve=room.get_node_or_null("CRTOnHisSleeve") as OmniLight3D
		var list:Array=[]
		for l in room.find_children("*","Light3D",true,false):
			if l not in [_hall_crt,_hall_sleeve] and l.name not in [&"CamcorderFlash",&"GarlandRoomBounce"]:
				list.append([l,l.light_energy])
		lamps[key]=list
		blend[key]=0.
		allowed[key]=false
		resolved[key]=false
		room.show()
		pocket_keys.append(key)
		var location:Vector3=room.global_position+Vector3.UP*1.24
		var span:=11.8
		if key==&"RepeatedGarages":
			location=Vector3(0.,1.35,-298.)
			span=37.
		pocket_places.append(Vector4(location.x,location.y,location.z,span))
		pocket_brushes.append(Vector4(.06,8.2 if key==&"NewYear" else 7.2,3.9,0.))
	# Screen-space is used only to composite a world-distance fog integral:
	# near props stay sharp, far geometry and sky share a seamless horizon.
	var q:=QuadMesh.new()
	q.size=Vector2(2.,2.)
	haze_mesh=MeshInstance3D.new()
	haze_mesh.name="DistanceIntegratedAir"
	haze_mesh.mesh=q
	haze_mesh.custom_aabb=AABB(Vector3(-500.,-100.,-500.),Vector3(1000.,200.,1000.))
	haze_mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	depth_mist=ShaderMaterial.new()
	depth_mist.shader=preload("res://scenes/dreams/snow_road/depth_mist.gdshader")
	depth_mist.render_priority=120
	haze_mesh.material_override=depth_mist
	add_child(haze_mesh)
	# Keep the same uniform slots from first instantiation to Day 4. A
	# large room never changes position because the camera turned around.
	while pocket_places.size()<12:
		pocket_places.append(Vector4(0.,0.,10000.,.01))
		pocket_brushes.append(Vector4(0.,1.,1.,0.))
	_weather_materials.append(depth_mist)
	if bottle and bottle.has_method(&"world_weather_materials"):
		_weather_materials.append_array(bottle.world_weather_materials())
	# Locations never change; bind once for opaque depth, glass and paper.
	for material in _weather_materials:
		material.set_shader_parameter(&"memory_places",pocket_places)
		material.set_shader_parameter(&"father_goal",father_goal+Vector3(0,1.12,0))
	if _glaze_weather and is_instance_valid(_glass_paper_face) and _glass_paper_face.has_method(&"animated_pin_world"):
		_glaze_weather.set_shader_parameter(&"protected_face_valid",true)
	_bind_cast_weather(stage)
	reverie=stage.get_node_or_null("SnowRoad/FloatingMemories")
	if reverie:
		var shell:=bottle.get_node_or_null("TiltedBottle/BlownGlass") as MeshInstance3D if bottle else null
		for obj in reverie.get_children():
			if obj is Node3D: drift_nodes.append(RoadDrifter.new(obj,shell))
	_sync_world_weather()

func _bind_cast_weather(stage:Node)->void:
	_cast_air_pixels=Image.create_empty(14,2,false,Image.FORMAT_RGBAF)
	for i in range(12):
		var at:=pocket_places[i]
		_cast_air_pixels.set_pixel(i,0,Color(at.x,at.y,at.z,at.w))
	_write_cast_weather()
	_cast_air_texture=ImageTexture.create_from_image(_cast_air_pixels)
	for node:Node in stage.find_children("*","MeshInstance3D",true,false):
		var surface:Material=(node as MeshInstance3D).material_override
		if surface is ShaderMaterial and surface.shader in [PAPER_INK,SCARF_INK]:
			# Depth prepass still protects near ink. Colour and alpha are
			# evaluated at their true depth, on top of the fogged background.
			surface.render_priority=121 if surface.shader==PAPER_INK else 122
			surface.set_shader_parameter(&"passage_air",true)
			surface.set_shader_parameter(&"snow_air_field",_cast_air_texture)

func _write_cast_weather()->void:
	for i in range(12):
		var brush:=pocket_brushes[i]
		_cast_air_pixels.set_pixel(i,1,Color(brush.x,brush.y,brush.z,brush.w))
	var goal:=father_goal+Vector3(0,1.12,0)
	_cast_air_pixels.set_pixel(12,0,Color(grave_grade,reveal_weight,father_cover,father_open))
	_cast_air_pixels.set_pixel(13,0,Color(goal.x,goal.y,goal.z,1.0))

func _sync_world_weather()->void:
	var goal:=father_goal+Vector3(0,1.12,0)
	for material in _weather_materials:
		material.set_shader_parameter(&"memory_brushes",pocket_brushes)
		material.set_shader_parameter(&"grave_grade",grave_grade)
		material.set_shader_parameter(&"finale",reveal_weight)
		if father_active:
			material.set_shader_parameter(&"father_swell",father_cover)
			material.set_shader_parameter(&"father_clear",father_open)
			material.set_shader_parameter(&"father_goal",goal)
	if _glaze_weather and is_instance_valid(_glass_paper_face) and _glass_paper_face.has_method(&"animated_pin_world"):
		# A world point follows the painted face even in a frozen bottle
		# fixture. The shader builds the corresponding ray in each camera.
		var eyes:Vector3=_glass_paper_face.call(&"animated_pin_world",Vector2(.51,.124),&"head")
		_glaze_weather.set_shader_parameter(&"protected_face_world",eyes)

func cue(c:StringName)->void:
	if BY_CUE.has(c):
		var k:StringName=BY_CUE[c]
		allowed[k]=true
		active=k
	if c==&"cemetery_reveal":
		resolved[&"LastCall"]=true
		allowed[&"Cemetery"]=true
	if c==&"garages_slam": resolved[&"RepeatedGarages"]=true
	if c==&"bottle_reveal": active=&""


## One timeline owns fog, glass, the retiring scene and the return of control.
## Keeps the geometry swap at the optical maximum, not the start of the cue.
func father_transition(goal:Vector3,visuals:Callable,swap:Callable)->void:
	father_active=true
	father_goal=goal
	var timeline:=create_tween()
	timeline.tween_method(func(t:float):_father_weather(t,visuals),0.,2.26,2.26)
	timeline.tween_callback(swap)
	timeline.tween_method(func(t:float):_father_weather(t,visuals),2.26,4.10,1.84)
	await timeline.finished


func _father_weather(age:float,visuals:Callable)->void:
	father_cover=smoothstep(.04,2.24,age)
	father_open=smoothstep(2.26,4.1,age)
	var face_loss:=smoothstep(1.20,2.24,age)
	visuals.call(smoothstep(0.,1.2,age),face_loss,father_open)

func watch_cast(marker:StringName, actors:Array, carried:Array, radius:float, duration:float, threshold:=PackedVector2Array())->void:
	assert(not _cast.has(marker),"One proximity group per memory or garage pair")
	_cast[marker]=MemoryCast.new(actors,carried,radius,duration,threshold)


func set_action_pending_check(check:Callable)->void:
	_action_pending=check


func finish(marker:StringName)->void:
	if BY_MARKER.has(marker):resolved[BY_MARKER[marker]]=true
	var cast:MemoryCast=_cast.get(marker)
	if cast and cast.state==CastState.PLAYING:
		cast.state=CastState.WAITING_FOR_APPROACH


func _physics_process(_dt:float)->void:
	if not is_instance_valid(walker):return
	for marker:StringName in _cast:
		var cast:MemoryCast=_cast[marker]
		if cast.state!=CastState.WAITING_FOR_APPROACH:continue
		if _action_pending.is_valid() and bool(_action_pending.call(marker)):continue
		var metres:=cast.distance_to(walker.global_position)
		if metres<=cast.radius:_fade_cast(marker,cast,metres)


func _fade_cast(marker:StringName, cast:MemoryCast, metres:float)->void:
	# Claim the moment before dispatch or tween callbacks; a second visit
	# cannot restart it. TableauActor.scene_opacity also fades its Contact.
	cast.state=CastState.DISSOLVING
	var fade:=create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	for actor:Node3D in cast.actors:
		if is_instance_valid(actor):
			fade.tween_property(actor,"scene_opacity",0.,cast.duration)
	for prop:Node3D in cast.carried:
		if is_instance_valid(prop) and prop.is_visible_in_tree():
			_fade_carried_prop(fade,prop,cast.duration)
	fade.finished.connect(_finish_cast_fade.bind(marker,cast),CONNECT_ONE_SHOT)
	cast_fade_started.emit(marker,metres)


func _fade_carried_prop(fade:Tween, prop:Node3D, duration:float)->void:
	var meshes:=prop.find_children("*","MeshInstance3D",true,false)
	if prop is MeshInstance3D:meshes.push_front(prop)
	for mesh:MeshInstance3D in meshes:
		if not mesh.mesh or not mesh.is_visible_in_tree():continue
		# Instanced GLBs share source materials with scenery. Fade locally
		# on the held copies, including on renderers without mesh transparency.
		if mesh.material_override is BaseMaterial3D:
			var copy:=_carried_material(fade,mesh.material_override,duration)
			mesh.material_override=copy
		elif mesh.material_override==null:
			for surface in mesh.mesh.get_surface_count():
				var base:=mesh.get_active_material(surface) as BaseMaterial3D
				if base:
					mesh.set_surface_override_material(surface,_carried_material(fade,base,duration))


func _carried_material(fade:Tween, base:BaseMaterial3D, duration:float)->BaseMaterial3D:
	var copy:=base.duplicate() as BaseMaterial3D
	copy.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	var tint:=copy.albedo_color
	tint.a=0.
	fade.tween_property(copy,"albedo_color",tint,duration)
	return copy


func _finish_cast_fade(marker:StringName, cast:MemoryCast)->void:
	cast.state=CastState.GONE
	for actor:Node3D in cast.actors:
		if is_instance_valid(actor):actor.hide()
	for prop:Node3D in cast.carried:
		if is_instance_valid(prop):prop.hide()
	cast_fade_finished.emit(marker)


static func _write_energy(light: Light3D, energy: float) -> void:
	if not is_equal_approx(light.light_energy, energy):
		light.light_energy=energy


func _update_crt(envelope: float) -> void:
	# The CRT stays a distant visual anchor. The sleeve bounce belongs to
	# the memory's proximity envelope, with the original flicker multiplied in.
	var phase := time*4.1
	if is_instance_valid(_hall_crt):
		_write_energy(_hall_crt, 1.09+.12*sin(phase))
	if is_instance_valid(_hall_sleeve):
		_write_energy(_hall_sleeve, (.57+.065*sin(phase-.23))*envelope)


func _process(dt:float)->void:
	if not walker or not air: return
	time+=dt
	var p:=walker.global_position
	photometry.advance(p.z)
	# Movement depends on the player's position, not the camera angle, and
	# is suspended only when the collection is out of the scene tree view.
	if reverie and reverie.is_visible_in_tree():
		var walker_in_road:=reverie.to_local(p)
		for prop in drift_nodes: prop.glide(dt,walker_in_road)

	# Approximate distance to the room envelope, not distance in the
	# direction the player is facing. States can cue a lamp/family, but
	# they do not move a pocket or swap its shape under the camera.
	var nearest_light:=0.
	var light_response:=1.-exp(-dt*1.5)
	for idx in pocket_keys.size():
		var key:=pocket_keys[idx]
		var place:=pocket_places[idx]
		var delta:=Vector3(p.x-place.x,0.,p.z-place.z)
		var z_scale:=.29 if key==&"RepeatedGarages" else 1.
		var metres:=Vector2(delta.x,delta.z*z_scale).length()
		var target:=.065+.935*(1.-smoothstep(6.0,40.0,metres))
		if key==&"Cemetery":target*=.74+.26*(1.-smoothstep(9.,24.,metres))
		var value:=lerpf(float(blend[key]),target,light_response)
		blend[key]=value
		var brush:=pocket_brushes[idx]
		brush.x=value
		pocket_brushes[idx]=brush
		nearest_light=maxf(nearest_light,value)
		var envelope:=smoothstep(.035,.91,value)
		if key==&"EmptyHall":_update_crt(envelope)
		for pair in lamps[key]:
			_write_energy(pair[0], float(pair[1])*envelope)
	mood=nearest_light
	reveal_weight=lerpf(reveal_weight,1.-smoothstep(11.,76.,Vector2(p.x,p.z).distance_to(Vector2(0.,-350.))),1.-exp(-dt*1.09))
	grave_grade=lerpf(grave_grade,(1.-smoothstep(13.,27.,absf(p.z+178.))) if absf(p.z+178.)<31. else 0.,1.-exp(-dt*1.6))
	if time>=_next_cast_air_sample:
		_next_cast_air_sample=time+1.0/120.0
		_write_cast_weather()
		_cast_air_texture.update(_cast_air_pixels)
	_sync_world_weather()
