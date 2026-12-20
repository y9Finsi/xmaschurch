@tool
class_name ConfessionExporter
extends RefCounted

## Экспорт ConfessionData в .dialogue (Dialogue Manager) — рантайм-формат исповеди.
## Узлы: greet (приветствие), start (монолог → вопрос → хвост), verdict (вердикты +
## choose_answer), hold (не уходит). Каждый узел заканчивается на => END: очередь
## сама переключает стадии по сигналу dialogue_ended. Используется плагином
## Confession Studio при сохранении и генератором данных.


static func build_dialogue_text(data: ConfessionData) -> String:
	if data.manual_dialogue_source:
		return FileAccess.get_file_as_string("res://data/dialogues/%s.dialogue" % data.id)
	var who := data.penitent_name if not data.penitent_name.is_empty() else "Прихожанин"
	var lines: Array[String] = []
	var priest := _clean(data.priest_name) if not data.priest_name.is_empty() else "Батюшка"

	var greets := data.get_greet_lines()
	if not greets.is_empty():
		lines.append("~ greet")
		for g in greets:
			lines.append(_who_line(who, g, 1.5))
		lines.append("=> END")
		lines.append("")

	var listen := data.get_listen_lines()
	var options := data.get_question_options()
	if options.size() > 0 and listen.is_empty():
		options = []
	var split := -1
	if options.size() > 0:
		split = clampi(data.question_after_line, 0, listen.size() - 1)
	var head: Array[Dictionary] = []
	var tail: Array[Dictionary] = []
	if listen.is_empty():
		head.append({"text": "…", "pause_after": 0.0})
	elif split >= 0:
		for i in range(listen.size()):
			if i <= split:
				head.append(listen[i])
			else:
				tail.append(listen[i])
	else:
		head = listen
	var after_question := "tail" if not tail.is_empty() else "END"

	# --- start: монолог до вопроса (реплики автопрокручиваются через [next=...])
	lines.append("~ start")
	for i in head.size():
		_append_beat(lines, data, who, head[i], i)
	if options.size() > 0:
		lines.append("=> question")
	elif not tail.is_empty():
		lines.append("=> tail")
	else:
		lines.append("=> END")
	lines.append("")

	# --- question: выбор уточняющего вопроса в паузе
	if options.size() > 0:
		lines.append("~ question")
		var continue_option: Array[String] = ["- %s" % _clean(data.continue_label), "\t=> %s" % after_question]
		if data.continue_first:
			lines.append_array(continue_option)
		for opt in options:
			var player_line := str(opt.get("player_line", ""))
			lines.append("- %s" % _clean(player_line if not player_line.is_empty() else "Спросить"))
			var interrupt := bool(opt.get("interrupt", false))
			lines.append("\tdo mark_interrupted()" if interrupt else "\tdo mark_asked()")
			var t := int(opt.get("temptation_delta", 0))
			var f := int(opt.get("faith_delta", 0))
			if t != 0 or f != 0:
				lines.append("\tdo GameState.apply_deltas(%d, %d)" % [t, f])
			if not player_line.is_empty():
				lines.append("\t%s: %s [next=1.2]" % [priest, _clean(player_line)])
			for a in opt.get("answer_lines", []):
				var a_emo := _emotion_cmd(a, "\t")
				if not a_emo.is_empty():
					lines.append(a_emo)
				lines.append("\t" + _who_line(who, str(a.text), float(a.pause_after)))
			lines.append("\t=> %s" % ("END" if interrupt else after_question))
		if not data.continue_first:
			lines.append_array(continue_option)
		lines.append("")

	# --- tail: монолог после вопроса
	if not tail.is_empty():
		lines.append("~ tail")
		for i in tail.size():
			_append_beat(lines, data, who, tail[i], head.size() + i)
		lines.append("=> END")
		lines.append("")

	# --- verdict: вердикты, запись результата и ответ прихожанина
	var verdicts := data.get_verdicts()
	if not verdicts.is_empty():
		lines.append("~ verdict")
	for i in verdicts.size():
		var v := verdicts[i]
		lines.append("- %s" % _clean(str(v.label)))
		lines.append("\tdo choose_answer(%d)" % i)
		var v_emo := _emotion_cmd(v, "\t")
		if not v_emo.is_empty():
			lines.append(v_emo)
		lines.append("\t" + _who_line(priest, str(v.label), 1.5))
		for r in v.response_lines:
			var r_emo := _emotion_cmd(r, "\t")
			if not r_emo.is_empty():
				lines.append(r_emo)
			lines.append("\t" + _who_line(who, str(r.text), float(r.pause_after)))
		lines.append("\t=> END")
	lines.append("")

	# --- hold: не уходит, пока не ответишь (ждёт ввода игрока)
	var hold := data.get_leave_hold_lines()
	if not hold.is_empty():
		lines.append("~ hold")
		for h in hold:
			lines.append("%s: %s" % [who, _clean(h)])
		if not data.leave_answer_line.is_empty():
			lines.append("%s: %s" % [priest, _clean(data.leave_answer_line)])
		lines.append("=> END")
		lines.append("")

	return "\n".join(lines) + "\n"


static func _append_beat(lines: Array[String], data: ConfessionData, who: String, beat: Dictionary, index: int) -> void:
	for ev in data.get_pause_events():
		if ev.when == "listen" and ev.after_line == index:
			lines.append("do confession_line(%d)" % index)
			break
	var condition := str(beat.get("condition", "")).strip_edges()
	var emo := _emotion_cmd(beat)
	if not emo.is_empty():
		lines.append(emo)
	var line := _who_line(who, str(beat.text), float(beat.pause_after))
	if condition.is_empty():
		lines.append(line)
	else:
		lines.append("if confession_condition(%s)" % JSON.stringify(condition))
		lines.append("\t" + line)
		var fallback := str(beat.get("fallback", ""))
		if not fallback.is_empty():
			lines.append("else")
			lines.append("\t" + _who_line(who, fallback, float(beat.pause_after)))
	var requests := data.get_requests()
	for i in requests.size():
		var req := requests[i]
		if req.after_line != index:
			continue
		if not req.accept_label.is_empty():
			# A declined offer never enters the physical errand or awards its reward.
			lines.append("- " + _clean(req.accept_label))
			lines.append("\tdo await_request(%d)" % i)
			if req.required:
				_append_request_replies(lines, who, req.response_lines, "\t")
			elif not req.response_lines.is_empty() or not req.declined_lines.is_empty():
				if not req.response_lines.is_empty():
					lines.append("\tif request_fulfilled()")
					_append_request_replies(lines, who, req.response_lines, "\t\t")
					if not req.declined_lines.is_empty():
						lines.append("\telse")
						_append_request_replies(lines, who, req.declined_lines, "\t\t")
				else:
					lines.append("\tif not request_fulfilled()")
					_append_request_replies(lines, who, req.declined_lines, "\t\t")
			lines.append("- Отказать")
			_append_request_replies(lines, who, req.declined_lines, "\t")
			continue
		lines.append("do await_request(%d)" % i)
		if not req.response_lines.is_empty() or not req.declined_lines.is_empty():
			lines.append("if request_fulfilled()")
			for reply in req.response_lines:
				var reply_emo := _emotion_cmd(reply, "\t")
				if not reply_emo.is_empty():
					lines.append(reply_emo)
				lines.append("\t" + _who_line(who, str(reply.text), float(reply.pause_after)))
			if not req.declined_lines.is_empty():
				lines.append("else")
				for reply in req.declined_lines:
					lines.append("\t" + _who_line(data.priest_name, str(reply.text), float(reply.pause_after)))


static func _append_request_replies(lines: Array[String], who: String, replies: Array, indent: String) -> void:
	for reply in replies:
		var emotion := _emotion_cmd(reply, indent)
		if not emotion.is_empty():
			lines.append(emotion)
		lines.append(indent + _who_line(who, reply.text, reply.pause_after))


## Команда смены эмоции для Dialogue Manager: do set_emotion("sad").
## Ключ берётся из поля emotion реплики/ответа/вердикта; пусто — команды нет.
static func _emotion_cmd(beat: Dictionary, indent: String = "") -> String:
	var key := str(beat.get("emotion", "")).strip_edges()
	if key.is_empty():
		return ""
	return "%sdo set_emotion(%s)" % [indent, JSON.stringify(key)]


static func _who_line(who: String, text: String, pause: float) -> String:
	var line := "%s: %s" % [who, _clean(text)]
	if pause > 0.0:
		line += " [next=%.2f]" % pause
	return line


static func _clean(text: String) -> String:
	return text.replace("\r", " ").replace("\n", " ").strip_edges()


static func export_dialogue(data: ConfessionData, path: String) -> Error:
	if data == null or path.is_empty():
		return ERR_INVALID_PARAMETER
	if data.manual_dialogue_source:
		return OK # Preserve the hand-authored cue/gesture script in Confession Studio.
	var dir := path.get_base_dir()
	if not DirAccess.dir_exists_absolute(dir):
		DirAccess.make_dir_recursive_absolute(dir)
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(build_dialogue_text(data))
	f.close()
	return OK
