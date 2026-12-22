extends Node3D
## Day 1 silhouette grounding only. The confessional continues to own the
## speakers, seating, animation, scary hit, and phase transitions.
@export var lectern: Node3D
@export var pulse_work_light_on_scare: bool = false
@onready var _contact: MeshInstance3D = $Contact
var _guest: Sprite3D
var _work_light: Light3D
var _recovery: Tween
var _work_energy: float

func _ready() -> void:
	if lectern == null and get_parent().has_signal(&"visitor_arrived"):
		lectern = get_parent() as Node3D
	if lectern:
		_guest = lectern.get_node_or_null("SilhouetteSprite") as Sprite3D
		_work_light = lectern.get_node_or_null("Свет свечей") as Light3D
		if lectern.has_signal(&"blessing_scare"):
			lectern.connect(&"blessing_scare", _on_blessing_scare)
	if _guest:
		_guest.visibility_changed.connect(_sync_guest)
		GameState.state_changed.connect(_sync_guest)
	_sync_guest()


func _sync_guest() -> void:
	var active := (
		_guest != null and _guest.is_visible_in_tree()
		and GameState.day == 1 and GameState.phase == GameState.Phase.EVENING
	)
	_contact.visible = active
	set_process(active)
	if active:
		_update_grounding()


func _process(_delta: float) -> void:
	_update_grounding()


func _update_grounding() -> void:
	# Guest pivots are already on the floor. Clear the thin carpet by one
	# centimetre without shifting any feet, seats or story markers.
	var feet := _guest.global_position
	_contact.global_position = Vector3(feet.x, feet.y + .014, feet.z)
	var physical_width := _guest.region_rect.size.x * _guest.pixel_size
	_contact.scale.x = clampf(physical_width * 1.13, .43, 1.16)


func _on_blessing_scare(id: String) -> void:
	if not pulse_work_light_on_scare or GameState.day != 1 or GameState.phase != GameState.Phase.EVENING:
		return
	if id != "day1_06_silent" or not is_instance_valid(_work_light) or not _work_light.visible:
		return
	if _recovery and _recovery.is_running():
		return
	_work_energy = _work_light.light_energy
	# One brief fall across the floor next to the actor. No camera flash,
	# strobe or separate jump: the existing blessing hit owns the moment.
	_work_light.light_energy = _work_energy * .35
	_recovery = create_tween()
	_recovery.tween_interval(.095)
	_recovery.tween_property(_work_light, "light_energy", _work_energy, .215).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

