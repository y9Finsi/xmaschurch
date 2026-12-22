extends RefCounted
## Fixed-distance accents. The existing spatial sounds still locate their source.
const STING := preload("res://assets/audio/ui/iron_sting.wav")
const TURN := preload("res://assets/audio/ui/stone_turn.wav")
const SNOW := preload("res://assets/audio/ui/snow_bell.wav")
const TASK := preload("res://assets/audio/ui/task_bells.wav")

static func play(host: Node, sample: AudioStream, db: float, pitch := 1.) -> void:
	if not is_instance_valid(host) or not host.is_inside_tree():
		return
	var voice := AudioStreamPlayer.new()
	voice.name = "Cue_" + sample.resource_path.get_file().get_basename()
	voice.stream = sample
	voice.volume_db = db
	voice.pitch_scale = pitch
	host.add_child(voice,true)
	voice.finished.connect(voice.queue_free, CONNECT_ONE_SHOT)
	voice.play()

static func scare(host: Node, pitch := 1.) -> void:
	play(host,STING,-4.5,pitch)

static func turn(host: Node) -> void:
	play(host,TURN,-12.)

static func snow(host: Node) -> void:
	play(host,SNOW,-17.5)

static func task(host: Node) -> void:
	# The task list lives in an autoload. Keep the bell in the playable world
	# so a restart or debug jump cannot carry an old reward into the next scene.
	if host.is_inside_tree():
		var player := host.get_tree().get_first_node_in_group("player")
		if player:
			play(player,TASK,-13.)
