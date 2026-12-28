@tool
extends SpriteRig3D
## All four standing Angelessa cels share local paint and breathing.
## Pose reuse and the same author-defined contacts stay in the story.

const Surface := preload("res://scenes/characters/angel/angel_surface.gd")
const PILOT_FINISH := preload("res://scenes/characters/angel/angel_pilot_finish.gdshader")
const PROFILE := preload("res://scenes/characters/angel/angel_live.tres")
const POSES := {
	"idle": preload("res://assets/characters/angelessa_direct/provided/angel_provided.rig.tres"),
	"crossed": preload("res://assets/characters/angelessa_direct/crossed/angel_crossed.rig.tres"),
	"thinking": preload("res://assets/characters/angelessa_direct/thinking/angel_thinking.rig.tres"),
	"hair_touch": preload("res://assets/characters/angelessa_direct/hair_touch/angel_hair_touch.rig.tres"),
}
const SURFACE_MASKS := {
	"idle": "res://assets/characters/angel/rig/supplied_v3/provided/materials.png",
	"crossed": "res://assets/characters/angel/rig/supplied_v3/crossed/materials.png",
	"thinking": "res://assets/characters/angel/rig/supplied_v3/thinking/materials.png",
	"hair_touch": "res://assets/characters/angel/rig/supplied_v3/hair_touch/materials.png",
}
const Presence := preload("res://scenes/characters/angel/presence.gd")

class AngelPuppet extends SpriteRig:
	const LIPS := preload("res://scenes/characters/angel/standing_lips.gdshader")
	const SLEEVE := preload("res://scenes/characters/angel/angel_sleeve.gdshader")
	const SETTLE := .68
	var speech_open := 0.0
	var gesture_gain := 1.0
	var transition_gain := 1.0
	var surface := Surface.new()
	var _presence := Presence.new()
	var _entrance := SETTLE
	var _carried: Dictionary = {}
	var _carried_torso_scale := Vector2.ONE

	func _build_bones() -> void:
		super._build_bones()
		Presence.registration(self)

	func reuse_pose(pose: SpriteRigDef) -> void:
		surface.release_jaw()
		super.reuse_pose(pose)
		Presence.registration(self)

	func carry_active_pose() -> void:
		_carried.clear()
		for key in _bones:
			var joint := _bones[key] as Node2D
			if key == "arm_left":
				var spr := joint.get_node("Sprite") as Sprite2D
				if spr.has_meta(&"sleeve_warp"):
					var previous: Dictionary = spr.get_meta(&"sleeve_warp")
					var movement: Vector2 = previous["translation"]
					_carried[key] = Vector3(movement.x,movement.y,previous["angle"])
					continue
			_carried[key] = Vector3(joint.position.x - (_base_pos[key] as Vector2).x,
				joint.position.y - (_base_pos[key] as Vector2).y, joint.rotation)
		_carried_torso_scale = (_bones["torso"] as Node2D).scale
		_entrance = 0.0

	func play_action() -> void:
		carry_active_pose()

	func _apply_pose(delta: float) -> void:
		if rig_def == null or _bones.is_empty():
			return
		if playing and delta > 0.0:
			_time += delta * breath_speed
			_entrance = minf(SETTLE, _entrance + delta)
			_presence.advance(delta, speech_open)
		var cycle := _time * .30 + .16
		var b := Presence.breath(cycle)
		var delayed := Presence.breath(cycle - .083)
		var tail := Presence.breath(cycle - .145)
		var air := b - delayed
		var drag := delayed - tail
		var shift := sin(_time * 1.37 + .46)
		var turn := sin(_time * 1.76 - .28)
		var lean := sin(PI * _entrance / SETTLE) ** 2
		var release := sin(_entrance * 22.0) * exp(-_entrance * 7.6) * (1.-smoothstep(.47,SETTLE,_entrance))
		var pulse := (_presence.cue() + .36 * _presence.energy) * gesture_gain
		var id := rig_def.id
		var crossed := id == "angel_crossed"
		var thinkers := id == "angel_thinking"
		var touching := id == "angel_hair_touch"
		var locked := crossed or thinkers or touching
		var pose_weight := .72 if crossed else 1.0
		var stance := sway_amount * pose_weight
		var breath_y := (b - .35) * breath_depth
		# Local costal expansion about the corset (the waist/boots are planted).
		# Rise leads, the shoulder rolls into release, then hair and wings catch up.
		_joint("torso", Vector2((shift*2.8+air*2.4)*stance,
			-breath_y*12.2-pulse*2.1-release*1.1),
			.65*shift*stance-.52*breath_y+.51*pulse+release*.30)
		var torso := _bones["torso"] as Node2D
		var rise := Vector2(.014 if crossed else .019, .018)
		var scale_t := Vector2.ONE + rise * (breath_y+.18*pulse)
		torso.scale = _carried_torso_scale.lerp(scale_t,smoothstep(0.,.21,_entrance))
		var look := clampf(pointer_look.x, -.65, .65) if pointer_active else 0.0
		var nod_dir := -1.0 if thinkers else 1.0
		_joint("head", Vector2((turn*7.9+look*3.2-drag*2.2)*stance,
			-delayed*2.6 + nod_dir*(4.4*pulse+3.5*lean) - release*1.5),
			(1.44*turn+1.1*look+drag*1.4)*stance+
			nod_dir*(2.5*pulse+2.35*lean*transition_gain)+release*.86)
		var head := _bones["head"] as Node2D
		head.scale = Vector2.ONE / torso.scale
		_joint("wing_l", Vector2(0.0, (-tail + .40) * 2.9 * stance),
			(2.62 * (tail - .40) + 1.11 * sin(_time * 1.11 - .15)) * stance - pulse * .85)
		_joint("wing_r", Vector2(0.0, (-delayed + .43) * 2.9 * stance),
			(-2.40 * (delayed - .37) - 1.12 * sin(_time * 1.11 - .48)) * stance + pulse * .95)
		_joint("hair", Vector2.ZERO, (1.14 * sin(_time * 1.86 - .49) + .5 * pulse + 2.1 * drag) * stance)
		_joint("hair_back", Vector2.ZERO, (1.78 * sin(_time * 1.89 - .88) - .9 * lean + 2.3 * drag - release) * stance)

		if crossed:
			# Hands interlock; sustain as a pair, not two swinging pendulums.
			_joint("arm_left", Vector2(0.0, -.60 * b - .84 * pulse), .20 * turn * stance)
			_joint("arm_right", Vector2(0.0, -.60 * b - .84 * pulse), .20 * turn * stance)
		else:
			var free := 1.0 if not locked else .82
			_joint("arm_right", Vector2(0.0, -delayed * 1.0), -1.46 * sin(_time*1.72-.50) * stance * free + .58 * pulse)
			_joint("arm_left", Vector2.ZERO, 1.28 * sin(_time*1.67-.32) * stance + .60 * pulse)
		if thinkers or touching:
			var point := Vector2(318.0,263.0) if thinkers else Vector2(282.0,200.0)
			var hand := _bones["arm_left"] as Node2D
			var target := _bones["head"] as Node2D
			var hand_home := hand.position
			Presence.pin(hand, point - rig_def.get_layer("arm_left").pivot,
				target.to_global(point - rig_def.get_layer("head").pivot))
			# The loose wrist yields slightly; cap the compensation so the
			# shoulder cut stays hidden under hair/torso throughout the beat.
			hand.position = hand_home + (hand.position - hand_home).limit_length(9.0)

		var mouth := _bones.get("mouth") as Node2D
		if mouth:
			var layer := rig_def.get_layer("mouth")
			var lip_center := Vector2(297,245)
			match id:
				"angel_crossed": lip_center = Vector2(302,265)
				"angel_thinking": lip_center = Vector2(306,275)
				"angel_hair_touch": lip_center = Vector2(329,278)
			Presence.deform_lips(mouth.get_node("Sprite") as Sprite2D,LIPS,
				layer.canvas_uv_rect(Vector2(rig_def.canvas_size)),lip_center,_presence.opening)

		# Each direct draw slot retains the complete author RGBA. Mechanical
		# contacts, not extra pigment, close the seams.
		if rig_def.get_layer("hair_back").parent == "hair":
			_pin_direct_pose(id)
			surface.update_jaw()

	func _pin_direct_pose(id: String) -> void:
		var staged := rig_def
		var pose := "provided" if id == "angel_provided_idle" else id.trim_prefix("angel_")
		var anchor: Vector2={"provided":Vector2(289.5,590.),"crossed":Vector2(292.4,590.7),"thinking":Vector2(300.5,606.3),"hair_touch":Vector2(321.6,609.5)}[pose]
		var torso:=_bones["torso"] as Node2D
		var legs:=_bones["legs"] as Node2D
		var head:=_bones["head"] as Node2D
		var shift:=torso.position-(_base_pos["torso"] as Vector2)
		torso.scale.y-=shift.y/(anchor.y-330.)
		Presence.pin(torso,anchor-staged.get_layer("torso").pivot,legs.to_global(anchor-staged.get_layer("legs").pivot))
		head.scale=Vector2.ONE/torso.scale
		if pose in ["thinking","hair_touch"]:
			var point:=Vector2(318.,263.) if pose=="thinking" else Vector2(282.,200.)
			var hand:=_bones["arm_left"] as Node2D
			var home:=hand.position
			Presence.pin(hand,point-staged.get_layer("arm_left").pivot,head.to_global(point-staged.get_layer("head").pivot))
			hand.position=home+(hand.position-home).limit_length(2.)
		if pose in ["hair_touch","thinking"] and staged.get_layer("shoulder_collar") != null:
			_pin_sleeve_root(staged)
		else:
			_clear_sleeve_warp()
		var back:=_bones["hair_back"] as Node2D
		back.position=_base_pos["hair_back"]
		back.rotation=0.
		back.scale=Vector2.ONE
		if pose=="crossed":
			var arm:=_bones["arm_left"] as Node2D
			arm.position=_base_pos["arm_left"]
			arm.rotation=0.
			arm.scale=Vector2.ONE
		if pose in ["provided","crossed"]:
			var layer:=staged.get_layer("head")
			var head_sprite:=head.get_node("Sprite") as Sprite2D
			var center:=Vector2(297,245) if pose=="provided" else Vector2(299.2,268.0)
			Presence.deform_lips(head_sprite,LIPS,layer.canvas_uv_rect(Vector2(staged.canvas_size)),center,_presence.opening)
		else:
			var head_sprite := head.get_node("Sprite") as Sprite2D
			var material := head_sprite.material as ShaderMaterial
			if material and material.shader == LIPS:
				head_sprite.material = null


	func _pin_sleeve_root(staged: SpriteRigDef) -> void:
		# Preserve the complete previous wrist movement before fixing the root.
		# Only the sleeve's upper/distal zone follows it. The proximal painted
		# shoulder has the exact torso affine, while the elbow blends between.
		var arm := _bones["arm_left"] as Node2D
		var spr := arm.get_node("Sprite") as Sprite2D
		var layer := staged.get_layer("arm_left")
		var home: Vector2 = _base_pos["arm_left"]
		var a := arm.transform
		var local_min := layer.content_offset-layer.pivot
		# Thinking includes a separately painted hand and cuff: its real sleeve root lies lower.
		var band := Vector2(395.,445.) if staged.id=="angel_thinking" else Vector2(260.,315.)
		var warp := {
			"delta":Vector4(a.x.x-1.,a.x.y,a.y.x,a.y.y-1.),
			"translation":arm.position-home,
			"rect":Vector4(local_min.x,local_min.y,layer.content_size.x,layer.content_size.y),
			"band":band-Vector2.ONE*layer.pivot.y,
			"angle":arm.rotation,
		}
		arm.position=home
		arm.rotation=0.
		arm.scale=Vector2.ONE
		var material := spr.material as ShaderMaterial
		if material==null or material.shader!=SLEEVE:
			material=ShaderMaterial.new()
			material.shader=SLEEVE
			spr.material=material
		spr.set_meta(&"sleeve_warp",warp)
		material.set_shader_parameter("sleeve_warp_enabled",true)
		for key in ["delta","translation","rect","band"]:
			material.set_shader_parameter("sleeve_warp_"+key,warp[key])

	func _clear_sleeve_warp() -> void:
		var arm := _bones.get("arm_left") as Node2D
		if arm==null:
			return
		var spr := arm.get_node("Sprite") as Sprite2D
		if spr.has_meta(&"sleeve_warp"):
			spr.remove_meta(&"sleeve_warp")
			var material := spr.material as ShaderMaterial
			if material and material.shader==SLEEVE:
				spr.material=null


	func _joint(key: String, delta_pos: Vector2, angle: float) -> void:
		var b := _bones.get(key) as Node2D
		if b:
			var old: Vector3 = _carried.get(key, Vector3.ZERO)
			var w := smoothstep(0.0, .21, _entrance)
			b.position = (_base_pos[key] as Vector2) + Vector2(old.x,old.y).lerp(delta_pos,w)
			b.rotation = lerpf(old.z,deg_to_rad(angle),w)

@export_enum("idle", "crossed", "thinking", "hair_touch") var current_pose := "idle":
	set(value):
		if value == current_pose or not POSES.has(value):
			return
		current_pose = value
		if is_node_ready():
			_switch_pose()

@export_range(0.0, 3.0, 0.01) var glow_strength := 0.0:
	set(value):
		glow_strength = value
		_apply_glow()

@export_range(0.0, 1.0, 0.01) var scene_opacity := 1.0:
	set(value):
		scene_opacity = value
		_apply_glow()

func _ready() -> void:
	rig_def = POSES[current_pose]
	if motion_profile == null:
		motion_profile = PROFILE
	super._ready()
	visibility_changed.connect(_sync_render_activity)
	if not Engine.is_editor_hint():
		RenderingServer.frame_pre_draw.connect(_sync_head_finish)
	_sync_render_activity()

func _create_rig() -> SpriteRig:
	var puppet := AngelPuppet.new()
	if motion_profile:
		puppet.gesture_gain = minf(1.22, motion_profile.gesture)
		puppet.transition_gain = motion_profile.transition
	return puppet

func play_action() -> void:
	var puppet := get_rig() as AngelPuppet
	if puppet:
		puppet.play_action()
		motion_cue(.48)

func _surface_masks_texture() -> Texture2D:
	var path: String = SURFACE_MASKS.get(current_pose, SURFACE_MASKS["idle"])
	return load(path) as Texture2D if ResourceLoader.exists(path) else null

func set_mouth_open(value: float) -> void:
	var puppet := get_rig() as AngelPuppet
	if puppet:
		puppet.speech_open=clampf(value,0.,1.)

func set_pose(pose_name: String) -> void:
	current_pose = pose_name

func next_emotion() -> void:
	var ids := POSES.keys()
	var next: String = ids[(ids.find(current_pose) + 1) % ids.size()]
	set_pose(next)

func prepare_pose_textures(pose_name: String) -> void:
	if not POSES.has(pose_name):
		return
	var extras := PackedStringArray()
	var mask_path: String = SURFACE_MASKS.get(pose_name, "")
	if not mask_path.is_empty() and ResourceLoader.exists(mask_path):
		extras.append(mask_path)
	warm_rig_def(POSES[pose_name], extras)

func _switch_pose() -> void:
	var target: SpriteRigDef = POSES[current_pose]
	if rig_def == target:
		return
	var puppet := get_rig() as AngelPuppet
	if puppet:
		puppet.carry_active_pose()
	if not reuse_rig_def(target):
		var old_motion := _motion
		var time := _rig._time if _rig else 0.0
		rig_def = target
		_motion = old_motion
		if _rig:
			_rig._time = time
			_rig._apply_pose(0.0)
	_sync_render_activity()
	motion_cue(0.45 * motion_profile.gesture, 0.28 if current_pose == "crossed" else 1.0)
	_apply_glow()

func set_glow_strength(value: float) -> void:
	glow_strength = value

func _bind_surface_layers() -> void:
	var puppet := _rig as AngelPuppet
	if puppet:
		puppet.surface.release_jaw()
	super._bind_surface_layers()
	if not puppet or Engine.is_editor_hint():
		return
	Surface.bind_hair(self)
	puppet.surface.bind_jaw(self)

func _live_finish_shader() -> Shader:
	return PILOT_FINISH

func _configure_finish() -> void:
	super._configure_finish()
	_sync_head_finish(true)
	_apply_glow()

func _sync_head_finish(force: bool = false) -> void:
	if Engine.is_editor_hint() or not _viewport or not _live_material or not _layers:
		return
	if not force and (not is_visible_in_tree() or _viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED):
		return
	Surface.apply_head_material_uv(self)


func _sync_render_activity() -> void:
	if _viewport == null or _rig == null:
		return
	var active := is_visible_in_tree()
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE if active else SubViewport.UPDATE_DISABLED
	_rig.set_process(active)
	if _layers:
		if active:
			_layers.request_update()
		else:
			_layers.render_target_update_mode = SubViewport.UPDATE_DISABLED

func _apply_glow() -> void:
	if _live_material != null:
		_live_material.set_shader_parameter("aura_strength", glow_strength)
		_live_material.set_shader_parameter("aura_color", Color(1.0, 0.93, 0.78))
	if _material:
		_material.albedo_color.a = scene_opacity
		if _live_material != null:
			_live_material.set_shader_parameter("tint", _material.albedo_color)
