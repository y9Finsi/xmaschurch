extends SceneTree
# Original TableauActor as gameplay entry point, all scene roles and constrained
# shape/prop presentations. Headless checks actual material/normal bindings.
const ACTOR := preload("res://scenes/dreams/snow_road/tableau_actor.gd")
const FINISH := preload("res://scenes/dreams/snow_road/cast_finish.gd")
var count := 0
var failures: Array[String] = []
var board: SubViewport
var camera: Camera3D
var sample: Node3D
func _initialize() -> void:
	run.call_deferred()
func check(ok: bool, label: String) -> void:
	count+=1
	if not ok:
		failures.append(label)
		print("FAIL tableau: ",label)
func frames(n:=5)->void:
	for i in n:await process_frame
func aim(actor:Node3D,d:=2.5)->void:
	var point:Vector3=actor._paper.global_position
	camera.global_position=point+Vector3(.1,.05,d)
	camera.look_at(point)
func run()->void:
	board=SubViewport.new();board.own_world_3d=true;board.size=Vector2i(640,640);root.add_child(board)
	camera=Camera3D.new();board.add_child(camera);camera.make_current()
	sample=Node3D.new();sample.name="CharacterFixture";board.add_child(sample)
	for key in FINISH.STUDIO_POSES:
		var actor=ACTOR.new();actor.cast_pose=key;actor.studio_detail=true;actor.inspection_facing=false
		sample.add_child(actor);aim(actor);await frames(5)
		var rig=actor._family_live
		var far_response:Vector4=actor._mat.get_shader_parameter("pigment_response")
		check(far_response.x>0. and far_response.z<=1.,key+" bounded card highlights")
		check(is_instance_valid(rig),key+" close rig")
		check(actor.motion_profile.relief==1.44 and actor.motion_profile.rim==1.44 and actor.motion_profile.highlights==1.44,key+" far nominal style")
		check(is_equal_approx(float(actor._mat.get_shader_parameter("relief")),1.44),key+" far relief uniform")
		if rig:
			check(rig.rig_def.layers.size()>=(6 if key=="guest_man" else 7),key+" independently layered rig")
			check(rig.rig_def.canvas_size==actor.current.canvas_size,key+" same native canvas")
			check(rig.rig_def.feet_pivot==actor.current.feet_pivot,key+" native planted pivot")
			check(not actor._paper.visible and rig._mesh.visible,key+" exactly one presentation")
			check(rig._layers!=null and rig.motion_profile.layer_fields!=null and rig.motion_profile.layer_fields.fields.size()>0,key+" SDF moving normals")
			check(bool(rig._live_material.get_shader_parameter("use_surface_masks")),key+" surface mask")
			var response:Vector4=rig._live_material.get_shader_parameter("pigment_response")
			check(response.x>0. and response.z<=1.,key+" registered pigment response")
			var style:Vector4=rig._live_material.get_shader_parameter("live_style")
			check(is_equal_approx(style.x,1.44) and is_equal_approx(style.z,1.44),key+" full rim/highlights")
			check(is_equal_approx(float(rig._live_material.get_shader_parameter("relief_depth")),1.44),key+" full relief")
			var line:Vector4=rig._live_material.get_shader_parameter("live_motion")
			check(line.w>=.79,key+" live line near")
			if key in FINISH.CHILD:
				check(rig.motion_profile.gaze==0.0 and rig._eyes==null,key+" neutral child gaze")
			var bones:Dictionary=rig._rig._bones
			for b in ["legs","torso","head","arm_right"]:
				check(bones.has(b),key+" bone "+b)
			var pin:Vector3=actor.authored_pin(&"palm",Vector2(.6,.4),&"arm")
			check(pin.is_finite(),key+" prop pin finite")
			var chest: Node2D = bones["torso"]
			var rest := chest.position
			var rib := chest.scale
			actor.gesture_body=.07;actor.gesture_arm=.045
			actor._process(.05);await frames()
			if key=="hero_lying":
				# TableauActor suppresses hinge gestures in bed. Only the ribs expand.
				check(is_zero_approx(chest.rotation) and chest.position.is_equal_approx(rest),key+" anchored torso")
				check(not chest.scale.is_equal_approx(rib),key+" independent breathing")
			else:
				check(chest.rotation!=0.0,key+" independent torso motion")
			actor.studio_detail=false
			actor.set_pose_mirrored(true)
			await frames()
			check(actor._hybrid_live and actor._paper.visible and not rig._mesh.visible,key+" fitted mirror uses rig composite")
			check(bool(actor._mat.get_shader_parameter("use_live_card")),key+" active hybrid pigment")
			check(bool(actor._mat.get_shader_parameter("live_has_surface")),key+" active hybrid moving normal")
			actor.set_pose_mirrored(false)
			aim(actor,10.);actor._update_family_detail(camera,.25);await frames()
			check(actor._family_live==null and actor._paper.visible,key+" far uses one card")
		actor.queue_free();await frames(2)
	print("TABLEAU_CHECK ",count-failures.size(),"/",count," PASS; failures=",JSON.stringify(failures))
	quit(0 if failures.is_empty() else 1)
