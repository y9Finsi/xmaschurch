@tool
extends SpriteRig3D

enum Emotion { SURPRISED, THINKING, ANGRY, GRIN }
const POSES := [
	preload("res://assets/characters/demon_girl/demon_girl.rig.tres"),
	preload("res://assets/characters/demon_girl/thinking/thinking.rig.tres"),
	preload("res://assets/characters/demon_girl/angry/angry.rig.tres"),
	preload("res://assets/characters/demon_girl/grin/grin.rig.tres"),
]

@export_group("Expression")
@export var emotion: Emotion = Emotion.SURPRISED:
	set(value):
		emotion = value
		if is_node_ready():
			_select_pose()


func _ready() -> void:
	rig_def = POSES[emotion]
	super._ready()


func _create_rig() -> SpriteRig:
	var puppet := DemonPuppet.new()
	puppet.expression = emotion
	# This 2D viewport contains no Light2D. The 3D quad keeps its PBR composite normal.
	puppet.use_normal_maps = false
	return puppet


func _select_pose() -> void:
	if rig_def != POSES[emotion]:
		rig_def = POSES[emotion]
	play_action()


func rebuild() -> void:
	# Все четыре позы откалиброваны по тому же холсту и точке стоп.
	# Сохраняем живую ViewportTexture, а не меняем квад на неподготовленный viewport.
	if _rig is DemonPuppet and rig_def != null and _rig.rig_def != rig_def:
		var canvas := rig_def.canvas_size
		var wanted_size := Vector2i(maxi(2, roundi(canvas.x * render_scale)),
			maxi(2, roundi(canvas.y * render_scale)))
		if _viewport.size == wanted_size and _rig.rig_def.canvas_size == canvas \
				and _rig.rig_def.feet_pivot == rig_def.feet_pivot:
			_rig.swap_pose(rig_def, emotion)
			_apply_world_size()
			_apply_material()
			return
	super.rebuild()
	if _viewport and not Engine.is_editor_hint():
		_viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE


static func pose_texture_paths(index: int) -> PackedStringArray:
	var unique := {}
	var pose = POSES[index]
	for layer in pose.layers:
		if not layer.texture_path.is_empty():
			unique[layer.texture_path] = true
	if not pose.composite_normal.is_empty():
		unique[pose.composite_normal] = true
	return PackedStringArray(unique.keys())

## Повторить жест текущей эмоции без смены позы.
func play_action() -> void:
	if _rig is DemonPuppet:
		_rig.action_time = 0.0


func next_emotion() -> void:
	emotion = ((emotion + 1) % POSES.size()) as Emotion


class DemonPuppet extends SpriteRig:
	var expression: Emotion
	var action_time := 1.0

	func swap_pose(pose: SpriteRigDef, face: Emotion) -> void:
		# Убрать предыдущие части до сборки новых, сохранив фазу движения и взгляд.
		for node in get_children():
			remove_child(node)
			node.queue_free()
		rig_def = pose
		expression = face
		action_time = 0.0
		rebuild()


	func _apply_pose(delta: float) -> void:
		super._apply_pose(delta)
		if _bones.is_empty():
			return
		if playing:
			action_time = minf(1.0, action_time + delta / 0.95)
		var beat := pow(sin(action_time * PI), 2.0)
		var head: Node2D = _bones.head
		var torso: Node2D = _bones.torso
		var left: Node2D = _bones.arm_left
		var right: Node2D = _bones.arm_right
		var mouth: Node2D = _bones.mouth
		# У рогов почти нет запаса сверху. Компенсируем подъём на вдохе.
		torso.scale.y -= 0.046 * breath_depth
		match expression:
			Emotion.SURPRISED:
				head.rotation += deg_to_rad(3.0 * beat)
				mouth.scale.y += 0.32 * beat
				_bones.brows.position.y -= 7.0 * beat
			Emotion.THINKING:
				left.rotation *= 0.18
				head.rotation -= deg_to_rad(2.5 * beat)
				_bones.glove.rotation -= deg_to_rad(1.8 * beat)
				_bones.brows.position.y -= 4.0 * beat
			Emotion.ANGRY:
				# Обе перекрещенные руки нарисованы на одном переднем слое.
				left.rotation *= 0.15
				right.rotation *= 0.12
				right.position.y -= 6.0 * beat
				head.position.y += 10.0 * beat
				_bones.brows.position.y += 5.0 * beat
			Emotion.GRIN:
				left.rotation *= 0.45
				var laugh := beat * sin(action_time * TAU * 3.0)
				head.position.y += 8.0 * laugh
				head.rotation += deg_to_rad(3.0 * beat)
				mouth.scale.y += 0.16 * (beat + laugh)
