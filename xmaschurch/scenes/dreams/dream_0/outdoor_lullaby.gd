extends AudioStreamPlayer
## Non-diegetic score only after the real staircase exit, alongside wind.

const TRACK := preload("res://assets/audio/dream_1/devtrap_lullaby.ogg")
const SILENT_DB := -80.0
const BED_DB := -20.5
const ENTRY_SECONDS := 57.1
const FADE_IN_SECONDS := .72
const FADE_OUT_SECONDS := 2.25
var _dream: Node
var _fade: Tween
var _fade_db := SILENT_DB


func _ready() -> void:
	_dream = get_parent()
	var score := TRACK.duplicate() as AudioStreamOggVorbis
	score.loop = true
	score.loop_offset = ENTRY_SECONDS
	stream = score
	volume_db = SILENT_DB
	# Do not process indoors or on the stages after the scored walk.
	_dream.connect(&"stairwell_exited", _start_walk)
	set_process(false)
	finished.connect(_stop_score)
	_dream.connect(&"stage_changed", _on_stage_changed)


func _on_stage_changed(stage_name: String) -> void:
	if stage_name == "MEET" and playing:
		_fade_to(BED_DB - 7., 1.45)
	elif stage_name == "GARAGE" and playing:
		_fade_to(SILENT_DB, FADE_OUT_SECONDS, true)
	else:
		_stop_score()


func _start_walk() -> void:
	_fade_db = SILENT_DB
	_apply_gain()
	play(ENTRY_SECONDS)
	set_process(true)
	_fade_to(BED_DB, FADE_IN_SECONDS)


func _fade_to(target_db: float, seconds: float, then_stop := false) -> void:
	_kill_fade()
	_fade = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT).set_pause_mode(Tween.TWEEN_PAUSE_BOUND)
	_fade.tween_method(_gain, db_to_linear(_fade_db), db_to_linear(target_db), seconds)
	if then_stop:
		_fade.tween_callback(_finish_fade)


func _gain(linear: float) -> void:
	_fade_db = maxf(SILENT_DB, linear_to_db(maxf(.0001, linear)))
	_apply_gain()


func _process(_delta: float) -> void:
	_apply_gain()


func _apply_gain() -> void:
	# The original track ramps into a broad late crescendo. If the player
	# lingers, duck that stretch under the wind without altering the file.
	var at := get_playback_position()
	var held := 2.0 + 4.0 * smoothstep(58.0, 78.0, at)
	volume_db = maxf(SILENT_DB, _fade_db - held)


func _finish_fade() -> void:
	set_process(false)
	stop()
	volume_db = SILENT_DB


func _kill_fade() -> void:
	if _fade and _fade.is_valid():
		_fade.kill()


func _stop_score() -> void:
	_kill_fade()
	_fade_db = SILENT_DB
	_finish_fade()
