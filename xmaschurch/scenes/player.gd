extends CharacterBody3D

@export var speed: float = 3.5
@export var jump_velocity: float = 4.5
@export var mouse_sensitivity: float = 0.0025

@onready var status_label: Label = $CanvasLayer/StatusLabel
@onready var fade_rect: ColorRect = $CanvasLayer/FadeRect
@onready var head: Node3D = $Head
@onready var raycast: RayCast3D = $Head/RayCast3D
@onready var prompt_label: Label = $CanvasLayer/PromptLabel
var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")

func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_step_player = AudioStreamPlayer.new()
	_step_player.stream = load("res://assets/audio/footstep_wood.ogg")
	_step_player.volume_db = -10.0
	add_child(_step_player)
	GameState.state_changed.connect(_update_hud)
	_update_hud()

func _update_hud() -> void:
	status_label.text = GameState.get_hud_text()

var is_fading: bool = false

func sleep_fade(on_midpoint: Callable) -> void:
	if is_fading:
		return
	is_fading = true
	var tween := create_tween()
	tween.tween_property(fade_rect, "color:a", 1.0, 0.4)
	tween.tween_callback(on_midpoint)
	tween.tween_interval(0.25)
	tween.tween_property(fade_rect, "color:a", 0.0, 0.4)
	tween.tween_callback(func(): is_fading = false)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		Input.mouse_mode = (
			Input.MOUSE_MODE_VISIBLE
			if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
			else Input.MOUSE_MODE_CAPTURED
		)
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-event.relative.x * mouse_sensitivity)
		head.rotate_x(-event.relative.y * mouse_sensitivity)
		head.rotation.x = clamp(head.rotation.x, deg_to_rad(-80), deg_to_rad(80))

var can_move: bool = true
var _step_timer: float = 0.0
var _step_player: AudioStreamPlayer


func _physics_process(delta: float) -> void:
	if not can_move:
		return
	if not is_on_floor():
		velocity.y -= gravity * delta

	if Input.is_action_just_pressed("ui_accept") and is_on_floor():
		velocity.y = jump_velocity

	var input_dir := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var direction := (transform.basis * Vector3(input_dir.x, 0, input_dir.y)).normalized()

	if direction:
		velocity.x = direction.x * speed
		velocity.z = direction.z * speed
	else:
		velocity.x = move_toward(velocity.x, 0, speed)
		velocity.z = move_toward(velocity.z, 0, speed)

	move_and_slide()

	if is_on_floor() and Vector2(velocity.x, velocity.z).length() > 0.5:
		_step_timer -= delta
		if _step_timer <= 0.0:
			_step_timer = 0.45
			if _step_player and _step_player.stream:
				_step_player.pitch_scale = randf_range(0.88, 1.12)
				_step_player.play()
	else:
		_step_timer = 0.05
	
	var target = raycast.get_collider()
	if target and target.has_method("interact"):
		prompt_label.text = target.get_prompt() if target.has_method("get_prompt") else "[E] Взаимодействовать"
		prompt_label.visible = true
		if Input.is_action_just_pressed("interact"):
			target.interact()
	else:
		prompt_label.visible = false
