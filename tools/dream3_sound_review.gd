extends Node
## Background optical-independent mix check: captures the real AudioServer,
## not a printed "playing" property. No speakers, gameplay or save writes.
var stage
var score:AudioStreamPlayer
var master:AudioEffectCapture
var anchor:Node3D
var eye:Camera3D
var meter:AudioEffectCapture
var bad:=false
func _ready()->void:
	process_mode=Node.PROCESS_MODE_ALWAYS
	check_all.call_deferred()
func check_all()->void:
	var w:Node3D=preload("res://scenes/dreams/dream_4.tscn").instantiate()
	w.set_script(null)
	w.get_node("Dream3Story").set_script(null)
	w.process_mode=Node.PROCESS_MODE_PAUSABLE
	w.get_node("Player").free()
	anchor=Node3D.new()
	anchor.name="Player"
	w.add_child(anchor)
	eye=Camera3D.new()
	anchor.add_child(eye)
	eye.position.y=1.55
	add_child(w)
	eye.make_current()
	get_viewport().audio_listener_enable_3d=true
	stage=w.get_node("StoryStage")
	stage.wind.stop()
	score=stage.song
	var bus := AudioServer.get_bus_index(score.mix_bus())
	ok(bus >= 0, "captures the summed dedicated score bus")
	meter=AudioEffectCapture.new()
	meter.buffer_length=3.0
	AudioServer.add_bus_effect(bus,meter)
	await check_score()
	master=AudioEffectCapture.new()
	master.buffer_length=3.0
	AudioServer.add_bus_effect(0,master)
	meter=master
	await sample("Child",&"apartment_laugh",Vector3(.3,0,-14),1.4)
	await sample("Father",&"swing_father_laugh",Vector3(-1.,0,-46),1.8)
	await sample("Liza",&"bus_stop_laugh",Vector3(1.1,0,-78),1.5)
	await sample("Rotary",&"phone_ring",Vector3(0,0,-146),1.5)
	stage.ring.stop()
	await sample("Mourner",&"cemetery_start",Vector3(-.5,0,-176),2.6)
	for n in stage.find_children("*","AudioStreamPlayer3D",true,false): n.stop()
	await sample("Hands",&"glass_touch",Vector3(0,0,-349),1.2,false,true)
	print("DREAM3_SOUND_REVIEW_", "FAILED" if bad else "OK")
	get_tree().quit(1 if bad else 0)
func sample(label:String,cue:StringName,at:Vector3,duration:float,required:=true,quiet:=false)->void:
	anchor.position=at
	await get_tree().create_timer(.15).timeout
	stage.apply_story_cue(cue)
	meter.clear_buffer()
	await get_tree().create_timer(duration).timeout
	var n:=meter.get_frames_available()
	var x:=meter.get_buffer(n)
	var loudest:=0.
	var energy:=Vector2.ZERO
	for pair in x:
		loudest=maxf(loudest,maxf(absf(pair.x),absf(pair.y)))
		energy+=pair*pair
	var avg:=sqrt((energy.x+energy.y)/maxf(1.,2.*n))
	print("DREAM3_MIX ",label," frames=",n," peak=",snappedf(linear_to_db(maxf(.0000001,loudest)),.1)," dBFS; rms=",snappedf(linear_to_db(maxf(.0000001,avg)),.1))
	if n==0 or (required and loudest<=.00004) or (quiet and loudest>.001) or loudest>=.999:bad=true

func check_score()->void:
	var stream:=score.stream as AudioStreamOggVorbis
	ok(stream!=null and stream.loop and absf(stream.loop_offset-37.961542)<.001 and absf(stream.get_length()-67.5)<.02,"waiting Vorbis ends before baked distortion and loops on a matched phrase")
	var grit := score.get_node("GarageDistortion") as AudioStreamPlayer
	var dense := grit.stream as AudioStreamOggVorbis
	ok(dense != null and dense.loop and absf(dense.get_length()-29.538458)<.02 and grit.bus == score.bus,"matched 65 BPM phrases mix on one score bus")
	await sample("EntryScore",&"entered",Vector3(0,0,4),2.1)
	stage.apply_story_cue(&"warmth_end")
	await sample("AfterWarmMemories",&"warmth_music_check",Vector3(0,0,-112),1.7)
	await sample("ThroughThePhone",&"phone_music_check",Vector3(0,0,-153),1.35)
	ok(score.playing,"phone/warm ending must not stop score")
	var paused_position:=score.get_playback_position()
	get_tree().paused=true
	await get_tree().create_timer(.65,true).timeout
	ok(absf(score.get_playback_position()-paused_position)<.065,"pause holds the live position")
	await sample("PausedSound",&"pause_music_measurement",Vector3(0,0,-153),.35,false,true)
	get_tree().paused=false
	await sample("UnpausedSound",&"unpause_music_measurement",Vector3(0,0,-153),.50)
	ok(score.get_playback_position()>paused_position+.2,"F1 tree unpause resumes the playback clock")

	anchor.position.z=-164.
	await get_tree().create_timer(.44).timeout
	var mid_db:=score.volume_db
	ok(score.playing and mid_db > -13.9 and mid_db < -9.1, "front threshold begins a gradual lift")
	ok(stage.wind.volume_db < -26.2 and stage.wind.volume_db > -43.9, "wind ducks gradually at the same threshold")
	var turning_point:=score.get_playback_position()
	await sample("QuickRetreat",&"retreat_measurement",Vector3(0,0,-155),2.2)
	ok(score.playing and score.get_playback_position()>turning_point+1.9,"retreat during lift keeps the playhead")
	ok(absf(score.volume_db+14.)<.1 and absf(stage.wind.volume_db+26.)<.1,"quick reversal restores the normal balance")
	var before_grave:=score.get_playback_position()
	anchor.position.z=-174.
	await get_tree().create_timer(1.6).timeout
	await sample("CemeteryScoreBright",&"cemetery_music_measurement",Vector3(0,0,-176),1.0)
	ok(score.playing and score.get_playback_position()>before_grave+2.4 and absf(score.volume_db+9.)<.1,"score is louder and uninterrupted at the grave")
	ok(absf(stage.wind.volume_db+44.)<.1,"cemetery wind bed ducked 18 dB without replacing it")
	var paused_at_grave:=score.get_playback_position()
	get_tree().paused=true
	await get_tree().create_timer(.45,true).timeout
	ok(absf(score.get_playback_position()-paused_at_grave)<.07,"F1 holds the playhead at the grave")
	get_tree().paused=false
	await sample("CemeteryAfterPause",&"cemetery_pause_measurement",Vector3(0,0,-176),.5)
	ok(score.playing and score.get_playback_position()>paused_at_grave+.3,"after F1 the music continues in the cemetery")
	var before_exit:=score.get_playback_position()
	anchor.position.z=-191.
	await get_tree().create_timer(.31).timeout
	ok(score.playing and absf(score.get_playback_position()-before_exit-.31)<.16,"leaving cemetery keeps the continuous playhead")
	await sample("AfterCemetery",&"cemetery_exit_measurement",Vector3(0,0,-200),1.98)
	ok(absf(score.volume_db+14.)<.1 and absf(stage.wind.volume_db+26.)<.1,"taking the road restores both normal levels")
	# Keep the real mixer turning across the loop without waiting 201 seconds.
	score.seek(stream.get_length()-.46)
	await sample("AcrossLoop",&"loop_measurement",Vector3(0,0,-212),1.2)
	ok(score.playing and absf(score.get_playback_position()-37.961542-.74)<.20,"real Godot mixer crossed the clean loop")
	await check_crescendo()
	stage.apply_story_cue(&"glass_touch")
	await sample("GlassResidue",&"glass_music_measurement",Vector3(0,0,-349),.6)
	ok(not grit.playing and score.mix_snapshot().grit < .01, "the garage peak does not return at the daughter's line")
	stage.apply_story_cue(&"bottle_guilt")
	await get_tree().create_timer(.73).timeout
	ok(score.playing and score.volume_db < -26.5,"guilt cue fades the quiet residue, not an abrupt stop")
	await get_tree().create_timer(1.1).timeout
	await sample("FinaleSilent",&"ending_music_measurement",Vector3(0,0,-349),.7,false,true)
	ok(not score.playing and score.volume_db < -110.0,"score stays off through finale")
	await sample("FinaleBacktrackSilent",&"ending_backtrack_measurement",Vector3(0,0,-146),.6,false,true)


func check_crescendo() -> void:
	anchor.position.z = -203.
	await sample("FirstPourOmen", &"first_pour", anchor.position, .72)
	var omen: Dictionary = score.mix_snapshot()
	ok(omen.grit > .08 and omen.grit < .22, "first drink offers only a small foreshadow of the baked texture")
	anchor.position.z = -253.
	await get_tree().create_timer(2.2).timeout
	ok(score.mix_snapshot().grit < .01, "foreshadow releases before the EmptyHall exit")

	await sample("EmptyHallRise", &"empty_hall_exit", Vector3(0,0,-259), .55)
	var rise: Dictionary = score.mix_snapshot()
	ok(rise.grit > .3 and rise.grit < .79, "distortion follows a partial approach from EmptyHall")
	anchor.position.z = -249.
	await get_tree().create_timer(.45).timeout
	ok(score.mix_snapshot().grit >= rise.grit - .015, "retreat neither rewinds nor relaunches the build")

	anchor.position.z = -269.1
	await sample("GarageClimax", &"garages_start", anchor.position, .65)
	var crest: Dictionary = score.mix_snapshot()
	ok(crest.grit > .95 and crest.grit_source_s >= 143.15, "maximum uses the original baked section at row entry")
	for i in range(1, 8):
		stage.apply_story_cue(StringName("garage_voice_%d" % i))
		await get_tree().create_timer(.41).timeout
		ok(score.mix_snapshot().voice_duck_db > 4.9, "line %d protects speech and typing" % i)
		stage.apply_story_cue(StringName("garage_line_done_%d" % i))
		await get_tree().create_timer(.36).timeout
	ok(score.mix_snapshot().grit > .97, "music sustains the row rather than firing an isolated sting")

	anchor.position.z = -317.
	stage.apply_story_cue(&"garages_slam")
	await get_tree().create_timer(.23).timeout
	ok(not stage.garage_final_has_met and score.mix_snapshot().seal < .65, "music yields while the closing leaves have not yet collided")
	if not stage.garage_final_has_met:
		await stage.garage_final_contact
	ok(stage.garage_final_has_met, "real garage leaves touched before final sound")
	var sum := meter
	master = AudioEffectCapture.new()
	master.buffer_length = 3.0
	AudioServer.add_bus_effect(0, master)
	meter = master
	await sample("Gate", &"garages_contact", anchor.position, .62)
	meter = sum
	await sample("QuietAfterSteel", &"score_test_gap", anchor.position, 2.95, false, true)
	await get_tree().create_timer(.23).timeout
	ok(score.mix_snapshot().segment == "quiet" and score.mix_snapshot().seal == 0., "music remains silent until the distinct bottle reveal cue")
	await sample("BottleResidue", &"bottle_reveal", Vector3(0,0,-324), 1.46)
	ok(score.mix_snapshot().segment == "residue" and score.mix_snapshot().grit == 0., "only a quiet clean residue can resume")


func ok(value:bool, label:String)->void:
	print("DREAM3_SCORE ", "OK " if value else "FAIL ", label)
	if not value:bad=true
