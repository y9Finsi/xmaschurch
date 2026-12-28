extends "res://tools/day3_jobs_probe.gd"

func run()->void:
	ctx="optional gates"
	await prepare(0)
	d.data.cross_straight=true
	d.data.white_read=true
	GameState.state_changed.emit()
	await wait_(1.8)
	var main:Node=d.setroot.get_node("WorkGateMain")
	var back:Node=d.setroot.get_node("WorkGateChurchyard")
	if not must(not main.get_prompt().is_empty() and not back.get_prompt().is_empty(),"both gates available after cross repair"):return _finish()
	main.hold_interact();await wait_(1.8)
	back.hold_interact();await wait_(1.8)
	if not must(not GameState.front_gate_closed() and not GameState.churchyard_latched,"both gates open in daylight"):return _finish()
	d.data.red_read=true
	d.door.set_open_immediate(true)
	d.data.door_stably_open=true
	for candle:Node in d.candles.targets:_hold_candle(candle)
	GameState.set_phase(GameState.Phase.EVENING)
	await clock_out()
	await wait_(.3)
	if not must(d.data.get("route","")=="gates" and d.data.get("both_gates",false) and not GameState.front_gate_closed() and not GameState.churchyard_latched,"daylight gates remain open at night"):return _finish()
	# Optional instructions must not be presented as a mandatory objective.
	main.hold_interact();await wait_(1.8)
	var bed:Node=w.get_node("Жилое крыло/Спальня/Кровать")
	if not must(not d.data.both_gates and bed.can_sleep() and d._goal=="Вернуться в комнату и лечь спать","one gate closed: optional requests do not block bed"):return _finish()
	_finish()

func _finish()->void:
	print("D3_OPTIONAL_GATES errors=",bad)
	get_tree().quit(1 if bad else 0)
