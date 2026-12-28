extends "res://scenes/dreams/dream_0/courtyard.gd"
## Split the same parts used by Dream 0 into frame and pendulums.
var pivots: Array[Node3D] = []
var tick := 0.0
var creak: AudioStreamPlayer3D
var phase := -1
# The regular second seat is unchanged unless an actual child is staged.
var has_live_rider:=false
var rider:Node3D
var pushing_parent:Node3D
var _grips:Array[MeshInstance3D]=[]
const REAR_ANGLE:=.24
const FRONT_ANGLE:=-.19
var _push_hinge:=0.
var _relaxed_hinge:=0.
var _beat_tween:Tween
var _push_contact:Vector3

func _ready() -> void:
	_swing(Vector3.ZERO)
	var fixed: Array = []
	for i in _parts.size():
		if i in [0,1,6,7,12]:
			fixed.append(_parts[i])
	_emit_batch(fixed,1)
	for offset in [2,8]:
		var x_pos := -.55 if offset == 2 else .55
		var parts: Array = []
		for j in 4:
			if has_live_rider and offset==8 and j<2:continue
			var tf: Transform3D = _parts[offset+j][0]
			tf.origin -= Vector3(x_pos,2.3,0)
			parts.append([tf,_parts[offset+j][1]])
		_emit_batch(parts,0)
		var geo := get_child(-1)
		var p := Node3D.new()
		p.position = Vector3(x_pos,2.3,0)
		add_child(p)
		geo.reparent(p,false)
		pivots.append(p)
	_parts.clear()
	if has_live_rider:
		# Follow resolved actor joints; chains must not lag a frame behind mittens.
		process_priority=20
		var painted_steel:=StandardMaterial3D.new()
		painted_steel.albedo_color=Color("586957")
		painted_steel.roughness=.94
		for i in 4:
			var link:=MeshInstance3D.new()
			link.name="RiderChainSection%02d"%i
			var rod:=CylinderMesh.new()
			rod.top_radius=.009;rod.bottom_radius=.009;rod.height=1.;rod.radial_segments=5
			link.mesh=rod
			link.material_override=painted_steel
			pivots[1].add_child(link)
			_grips.append(link)
		_seat_contacts()
	creak = AudioStreamPlayer3D.new()
	creak.stream = preload("res://assets/audio/foley_b/pew_creak.ogg")
	creak.max_distance = 12.
	creak.unit_size = 3.
	creak.volume_db = -15.
	add_child(creak)

func _process(delta: float) -> void:
	if not is_visible_in_tree() or pivots.is_empty():
		return
	tick += delta
	var step := int(tick / 1.05)%2
	if step != phase:
		phase = step
		if has_live_rider:
			if _beat_tween and _beat_tween.is_running():_beat_tween.kill()
			_beat_tween=create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			var target:=FRONT_ANGLE if step==0 else REAR_ANGLE
			# Keep the two intended held exposures, with a short real arc so
			# all three parts share the same pivot during the transition.
			_beat_tween.tween_property(pivots[1],"rotation:x",target,.18)
		else:
			pivots[1].rotation.x = -.18 if step == 0 else .29
		var camera := get_viewport().get_camera_3d()
		if step == 1 and camera and camera.global_position.distance_to(global_position) < 13.:
			creak.play()
	if has_live_rider:_seat_contacts()


func bind_live_rider(child:Node3D,adult:Node3D)->void:
	rider=child
	pushing_parent=adult
	var seat:=pivots[1]
	var old_pitch:=seat.rotation.x
	seat.rotation.x=REAR_ANGLE
	# A near-hip/back pin is on the coat just above the board. Solve wrist
	# height by rotating only the already painted arm; feet stay on snow.
	_push_contact=rider.authored_pin(&"back_contact",Vector2(.54,.574))-rider.global_basis.z.normalized()*.023
	var best:=INF
	for i in 33:
		var a:=lerpf(-.30,.10,float(i)/32.)
		var hand:Vector3=adult.sample_arm_pin(&"palm",Vector2(.929,.625),a)
		var miss:=absf(_push_contact.y-hand.y)
		if miss<best:
			best=miss
			_push_hinge=a
	var glove:Vector3=adult.sample_arm_pin(&"palm",Vector2(.929,.625),_push_hinge)
	var plant:=_push_contact-glove
	adult.global_position+=Vector3(plant.x,0.,plant.z)
	# Record the exact fitted rear exposure without altering the visible pose.
	set_meta(&"planted_push_error_m",absf(_push_contact.y-glove.y))
	# Pick the relaxed wrist direction that withdraws from the coat during
	# the forward swing. Rear exposure keeps the ray-fitted contact exactly.
	seat.rotation.x=FRONT_ANGLE
	var forward_coat:Vector3=rider.authored_pin(&"back_contact",Vector2(.54,.574))
	var a:=_push_hinge-.095
	var b:=_push_hinge+.095
	var da:float=adult.sample_arm_pin(&"palm",Vector2(.929,.625),a).distance_squared_to(forward_coat)
	var db:float=adult.sample_arm_pin(&"palm",Vector2(.929,.625),b).distance_squared_to(forward_coat)
	_relaxed_hinge=a if da>db else b
	seat.rotation.x=old_pitch
	_seat_contacts()


func _seat_contacts()->void:
	var seat:=pivots[1]
	for grip in 2:
		var x:float=-.31 if grip==0 else .31
		var from:=Vector3(x,0.,0.)
		var to:=Vector3(x,-1.859,0.)
		var mid:=from.lerp(to,.83)
		if is_instance_valid(rider) and rider.visible:
			var part:=&"left_grip" if grip==0 else &"right_grip"
			var joint:=&"torso" if grip==0 else &"arm"
			var hand:Vector3=rider.authored_pin(part,Vector2(.5,.4),joint)
			var grasp:Vector3=seat.to_local(hand)+Vector3(0.,-.006,-.012)
			mid=mid.lerp(grasp,smoothstep(0.,.72,rider.scene_opacity))
		_fit_link(_grips[grip*2],from,mid)
		_fit_link(_grips[grip*2+1],mid,to)
	if is_instance_valid(pushing_parent) and pushing_parent.visible:
		# The positive pitch brings the low board back towards his hand.
		# When the rider swings away, the same planted man relaxes his sleeve.
		var contact:=smoothstep(FRONT_ANGLE,.21,seat.rotation.x)
		pushing_parent.pouring_bend=lerpf(_relaxed_hinge,_push_hinge,contact)


func _fit_link(link:MeshInstance3D,a:Vector3,b:Vector3)->void:
	var v:=b-a
	link.position=(a+b)*.5
	link.quaternion=Quaternion(Vector3.UP,v.normalized())
	link.scale=Vector3(1.,v.length(),1.)


func _block(_at:Vector3,_size:Vector3)->void:
	if has_meta(&"under_glass"):return # memory inside the bottle is not a walkable obstacle
	# Dream 0 fenced the WHOLE swing as a yard obstacle. Here the player
	# passes under its beam: only the two pairs of planted feet are solid.
	for xx in [-1.18,1.18]:
		for zz in [-.87,.87]:
			super._block(Vector3(xx,.43,zz),Vector3(.12,.86,.12))
