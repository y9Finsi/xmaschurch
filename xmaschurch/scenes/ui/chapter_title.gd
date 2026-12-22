extends VBoxContainer
## The Day 0 chapter card can play over a cutscene's black or the visible world.
const UI := preload("res://scenes/ui/tape_ui.gd")

var _title: Label
var _subtitle: Label


func _ready() -> void:
	set_anchors_preset(Control.PRESET_CENTER)
	offset_left = -420.0
	offset_right = 420.0
	offset_top = -120.0
	offset_bottom = 120.0
	alignment = BoxContainer.ALIGNMENT_CENTER
	add_theme_constant_override("separation", 18)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title = _add_line("Title", 76, UI.INK, true)
	_subtitle = _add_line("Subtitle", 24, UI.EMPHASIS)
	hide()


func play(title_text: String, subtitle_text: String) -> void:
	_title.text = title_text
	_subtitle.text = subtitle_text
	modulate.a = 0.0
	scale = Vector2.ONE * 1.06
	show()
	await get_tree().process_frame
	pivot_offset = size * 0.5
	var presentation := create_tween()
	presentation.tween_property(self, "modulate:a", 1.0, 0.83).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	presentation.parallel().tween_property(self, "scale", Vector2.ONE, 0.9).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	presentation.tween_interval(1.18)
	presentation.tween_property(self, "modulate:a", 0.0, 0.65).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	presentation.tween_interval(0.05)
	await presentation.finished
	hide()


func _add_line(line_name: String, points: int, ink: Color, display := false) -> Label:
	var line := Label.new()
	line.name = line_name
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.type(line, points, ink, display)
	add_child(line)
	return line
