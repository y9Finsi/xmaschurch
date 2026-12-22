extends Node

const Service := preload("res://scenes/ui/tape_typing_audio.gd")
const Reveal := preload("res://scenes/ui/tape_text_reveal.gd")
const SAMPLE := "res://assets/audio/ui/typing_key.wav"
var failures := 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().create_timer(6.0).timeout.connect(func(): get_tree().quit(2))
	call_deferred("_run")

func _check(ok: bool, description: String) -> void:
	if not ok:
		failures += 1
	print("TYPING ", "PASS" if ok else "FAIL", " ", description)

func _run() -> void:
	var lbl := Label.new()
	get_tree().root.add_child(lbl)
	lbl.hide()
	Service.tick(lbl)
	_check(lbl.get_node_or_null("TapeTypingTick") == null, "hidden text stays silent")
	lbl.show()
	var wav := load(SAMPLE) as AudioStreamWAV
	_check(wav != null and absf(wav.get_length() - .083) < .004, "real trimmed WAV imports")
	Service.tick(lbl)
	var player := lbl.get_node_or_null("TapeTypingTick") as AudioStreamPlayer
	_check(player != null and player.stream == wav and player.playing, "visible reveal plays via the real AudioStreamPlayer")
	_check(player != null and player.bus == &"Master" and player.volume_db <= -25.0, "quiet and follows main volume")
	Service.stop(lbl)
	Service.tick(lbl)
	_check(player != null and not player.playing, "fast restart doesn't stack ticks")
	await _wait_tick_interval()
	get_tree().paused = true
	Service.tick(lbl)
	_check(player != null and not player.playing, "paused text stays silent")
	get_tree().paused = false
	var rich := RichTextLabel.new()
	get_tree().root.add_child(rich)
	rich.show()
	await get_tree().process_frame
	Service.tick(rich)
	_check(rich.get_node_or_null("TapeTypingTick") is AudioStreamPlayer, "supports addon RichTextLabel")
	await _wait_tick_interval()
	var typed := Label.new()
	typed.text = "Азбука"
	get_tree().root.add_child(typed)
	var reveal := Reveal.new()
	reveal.start(typed, Reveal.MAX_SECONDS, true)
	reveal.advance(.08)
	_check(typed.visible_characters > 0 and typed.get_node_or_null("TapeTypingTick") is AudioStreamPlayer,
		"shared reveal plays a tick for a naturally typed letter")
	await _wait_tick_interval()
	reveal.start(typed, Reveal.MAX_SECONDS, true, true, true)
	reveal.advance(.08)
	var key := typed.get_node("TapeTypingTick") as AudioStreamPlayer
	_check(key.playing and key.pitch_scale <= .94 and key.volume_db > Service.TEXT_VOLUME_DB,
		"thoughts use a lower, more audible key")
	await _wait_tick_interval()
	var skipped := Label.new()
	skipped.text = "Продолжение"
	get_tree().root.add_child(skipped)
	reveal.start(skipped, Reveal.MAX_SECONDS, true)
	reveal.complete_if_active()
	_check(skipped.visible_characters == skipped.text.length() and skipped.get_node_or_null("TapeTypingTick") == null,
		"instant reveal does not play typing audio")
	var punctuation := Label.new()
	punctuation.text = "…!?"
	get_tree().root.add_child(punctuation)
	reveal.start(punctuation, Reveal.MAX_SECONDS, true)
	reveal.advance(.2)
	_check(punctuation.get_node_or_null("TapeTypingTick") == null, "punctuation does not generate a tick")
	reveal.reset()
	typed.queue_free()
	skipped.queue_free()
	punctuation.queue_free()
	lbl.queue_free()
	rich.queue_free()
	await get_tree().process_frame
	print("TYPING_AUDIO_RESULT failures=", failures)
	get_tree().quit(failures)

func _wait_tick_interval() -> void:
	var next_tick := Time.get_ticks_msec() + 100
	while Time.get_ticks_msec() < next_tick:
		await get_tree().process_frame
