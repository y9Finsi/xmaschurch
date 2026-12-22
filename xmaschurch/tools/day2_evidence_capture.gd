extends Node
## Optional QA observer for an isolated, authorised local playthrough.
## Samples only Godot's game framebuffer and pre-fader PCM mix, never system
## audio, a physical microphone, the Mac's desktop or its system volume.
var dir:String
var frames:FileAccess
var wave:FileAccess
var capture:AudioEffectCapture
var origin:int
var next:int
var count:=0
var total:=0
var old_bus:=0.
var phase:Callable
var active:=false

func start(path:String,describe:Callable)->void:
	if path.is_empty() or DisplayServer.get_name()=="headless":return
	dir=path
	phase=describe
	var safe:=OS.get_user_data_dir()
	if not safe.contains("xmas-day2-astra") and not OS.get_environment("DAY2_QA_ISOLATED")=="1":
		push_error("Refusing to record without an isolated QA home")
		return
	DirAccess.make_dir_recursive_absolute(dir.path_join("frames"))
	frames=FileAccess.open(dir.path_join("frames.tsv"),FileAccess.WRITE)
	wave=FileAccess.open(dir.path_join("game.wav"),FileAccess.WRITE)
	if not frames or not wave:return
	frames.store_line("frame\tms\tstage\tbath\tinputW\tcamera\tpcm_frames")
	capture=AudioEffectCapture.new();capture.buffer_length=10.
	AudioServer.add_bus_effect(0,capture)
	old_bus=AudioServer.get_bus_volume_db(0)
	AudioServer.set_bus_volume_db(0,-80.)
	wave.store_string("RIFF");wave.store_32(0);wave.store_string("WAVEfmt ");wave.store_32(16)
	wave.store_16(1);wave.store_16(2);wave.store_32(int(AudioServer.get_mix_rate()))
	wave.store_32(int(AudioServer.get_mix_rate())*4);wave.store_16(4);wave.store_16(16);wave.store_string("data");wave.store_32(0)
	origin=Time.get_ticks_msec()
	process_mode=Node.PROCESS_MODE_ALWAYS
	active=true
	RenderingServer.frame_post_draw.connect(_after_frame)

func _process(_dt:float)->void:
	if active:_audio()

func _audio()->void:
	var n:=capture.get_frames_available()
	if n==0:return
	var raw:=capture.get_buffer(n)
	var bytes:=PackedByteArray();bytes.resize(n*4)
	for i in n:
		bytes.encode_s16(i*4,roundi(clampf(raw[i].x,-1.,1.)*32767.))
		bytes.encode_s16(i*4+2,roundi(clampf(raw[i].y,-1.,1.)*32767.))
	wave.store_buffer(bytes);total+=bytes.size()

func _after_frame()->void:
	if not active:return
	var now:=Time.get_ticks_msec()-origin
	if now < next:return
	next=now+54
	var vp:=get_viewport()
	var im:=vp.get_texture().get_image()
	if not im or im.is_empty():return
	if im.get_width()>832:im.resize(832,roundi(im.get_height()*832./im.get_width()),Image.INTERPOLATE_BILINEAR)
	im.save_jpg(dir.path_join("frames").path_join("%06d.jpg"%count),.82)
	var cam:=vp.get_camera_3d()
	frames.store_line("%s\t%s\t%s\t%s\t%s\t%s\t%s"%[count,now,GameState.day2_stage,GameState.day2_bath,int(Input.is_action_pressed("move_forward")),cam.global_position if cam else Vector3.ZERO,int(total/4)+capture.get_frames_available()])
	frames.flush()
	count+=1

func close()->void:
	if not active:return
	_after_frame()
	_audio()
	active=false
	if RenderingServer.frame_post_draw.is_connected(_after_frame):RenderingServer.frame_post_draw.disconnect(_after_frame)
	frames.close()
	wave.seek(4);wave.store_32(36+total);wave.seek(40);wave.store_32(total);wave.close()
	var discarded:=capture.get_discarded_frames()
	for i in range(AudioServer.get_bus_effect_count(0)-1,-1,-1):
		if AudioServer.get_bus_effect(0,i)==capture:AudioServer.remove_bus_effect(0,i);break
	AudioServer.set_bus_volume_db(0,old_bus)
	print("DAY2 LIVE RECORD frames=",count," audio_bytes=",total," lost_frames=",discarded," elapsed_ms=",Time.get_ticks_msec()-origin)
