@tool
extends SpriteRig3D
## Rear artwork, fixed to the authored world-facing card. Actual stove/sink
## gestures stay within the opaque overlap of the supplied rear cel.
const ACTING := preload("res://scenes/characters/painted_motion.gd")
const MASKS := "res://assets/textures/characters/cook/sliced/rear_v2/finish_surface.res"
const MASKS_FALLBACK := "res://assets/textures/characters/cook/sliced/rear_v2/surface_masks.png"

class RearPose extends SpriteRig:
	var activity := 1.0
	var work_weight := 0.0
	var walk_weight := 0.0
	var clock := 0.0
	var walk_cycle := 0.0
	var walking := false

	func _apply_pose(delta: float) -> void:
		if not _bones.has("torso"):
			return
		if playing:
			clock += delta * breath_speed
		var breath := ACTING.breath(clock,3.8,.85)*breath_depth
		var lag := ACTING.breath(clock,3.8,.85,.23)*breath_depth
		var lean := ACTING.weight(clock,1.65)*sway_amount
		if playing:
			work_weight = lerpf(work_weight,activity,1.-exp(-8.*delta))
			walk_weight = lerpf(walk_weight,1.0 if walking else 0.,1.-exp(-13.*delta))
		# Stir, lift, and return are different speeds; the free elbow trails.
		var work_age := fposmod(clock,2.44)
		var scoop := (ACTING.accent(work_age,.08,.51,1.14)-.48*ACTING.accent(work_age,1.12,1.51,2.26))*work_weight
		var follow := ACTING.accent(work_age,.22,.71,1.57)*work_weight
		var prepare := ACTING.accent(work_age,-.04,.30,.61)*work_weight
		var walk := sin(walk_cycle*PI)*walk_weight
		var step := absf(walk)
		_joint("torso",Vector2(lean*3.6+scoop*2.8+walk*3.4,-3.5*breath-step*5.4),
			.011*lean+.009*scoop+.011*walk,Vector2(1.+.013*breath,1.+.013*breath))
		_joint("head",Vector2.ZERO,.013*lean+.018*follow-.009*walk)
		# Same-drawing seams have no hidden sleeve/back donor. Keep the
		# shoulders on the blouse, let only the distal arcs stir or trail.
		_joint("arm_left",Vector2.ZERO,.006*lean-.012*follow-.009*walk)
		_joint("arm_right",Vector2.ZERO,.007*lean+.014*scoop+.009*walk+.023*prepare)
		_joint("hem",Vector2(1.7*lean+walk*1.4,-1.0*step),.003*lean+.003*walk)
		_joint("leg_left",Vector2(walk*3.,-maxf(0.,walk)*13.),.028*walk)
		_joint("leg_right",Vector2(-walk*3.,-maxf(0.,-walk)*13.),-.028*walk)

	func _joint(key: String,offset: Vector2,angle: float,extent := Vector2.ONE) -> void:
		var b := _bones.get(key) as Node2D
		if b:
			b.position = (_base_pos[key] as Vector2) + offset
			b.rotation = angle
			b.scale = extent

var texture: Texture2D:
	get:
		return load(rig_def.reference_texture) as Texture2D if rig_def else null

func _create_rig() -> SpriteRig:
	var puppet := RearPose.new()
	puppet.process_priority = -1
	return puppet

func _ready() -> void:
	super._ready()
	visibility_changed.connect(_sync_render_activity)
	_sync_render_activity()

func rebuild() -> void:
	super.rebuild()
	_sync_render_activity()

func _authored_live_orientation() -> bool:
	return true

func _surface_masks_texture() -> Texture2D:
	var path := MASKS if ResourceLoader.exists(MASKS) else MASKS_FALLBACK
	return load(path) as Texture2D if ResourceLoader.exists(path) else null

func set_activity(value: float) -> void:
	var puppet := get_rig() as RearPose
	if puppet:
		puppet.activity = clampf(value,0.,1.)
		puppet.walking = false

func set_walk(value: float) -> void:
	var puppet := get_rig() as RearPose
	if puppet:
		puppet.walk_cycle = value
		puppet.walking = true
		puppet.activity = 0.0

func _sync_render_activity() -> void:
	if not _viewport or not _rig:
		return
	var active := is_visible_in_tree()
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE if active else SubViewport.UPDATE_DISABLED
	if _layers:
		_layers.render_target_update_mode = SubViewport.UPDATE_ONCE if active else SubViewport.UPDATE_DISABLED
		if active:
			_layers.request_update()
	_rig.set_process(active)
