@tool
extends Control
## Display-only: reads the encounter's existing normalized level, never audio.

const BODY := preload("res://assets/ui/fonts/Inter.ttf")
const PANEL_SIZE := Vector2(260, 74)
const EDGE := Color("#55534a")
const INK := Color("#eee8d8")
const DIM := Color("#cac4b3")
const SIGNAL := Color("#d5c9a8")
const HOT := Color("#c88272")
const HOT_INK := Color("#edab9b")
const TRACK := Color("#3d3c34")
const HOT_TRACK := Color("#533932")
const OFF_TRACK := Color("#292a26")
const METER_X := 12.0
const METER_Y := 33.0
const CELL_STEP := 15.0
const CELL_WIDTH := 12.5
const CELLS := 16
# The last three cells mark high input, not a threshold in the encounter.
const HOT_CELL := 13
const HIGH := float(HOT_CELL) / CELLS

var _status: Label
var _detail: Label
var _key: Label
var _measuring := false
var _level := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	offset_left = -PANEL_SIZE.x - 24.0
	offset_right = -24.0
	offset_top = 68.0 # Clear the centered objective above the meter.
	offset_bottom = offset_top + PANEL_SIZE.y
	pivot_offset = Vector2(PANEL_SIZE.x, 0.0)
	_label(&"Title", "УРОВЕНЬ ШУМА", Rect2(31, 7, 126, 20), 12, INK)
	_status = _label(&"Status", "", Rect2(140, 7, 107, 20), 11, DIM)
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_detail = _label(&"Detail", "", Rect2(12, 47, 237, 21), 12, DIM)
	_key = _label(&"Shortcut", "F8 · выкл.", Rect2(178, 47, 69, 21), 11, DIM)
	_key.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hide()


func show_listening(has_keyboard := true) -> void:
	_measuring = true
	_detail.text = "Шум усиливает шаги ангелов"
	_key.visible = has_keyboard
	_level = 0.0
	set_level(0.0)
	show()


func show_notice(status: String, detail: String) -> void:
	_measuring = false
	_level = 0.0
	_status.text = status
	_status.add_theme_color_override("font_color", DIM)
	_detail.text = detail
	_key.hide()
	queue_redraw()
	show()


func set_level(value: float) -> void:
	if not _measuring:
		return
	_level = clampf(value, 0.0, 1.0)
	var status := "ГРОМКО" if _level >= HIGH else ("СЛЫШНО" if _level > 0.015 else "ТИХО")
	if _status.text != status:
		_status.text = status
		_status.add_theme_color_override("font_color", HOT_INK if _level >= HIGH else DIM)
	queue_redraw()


func _label(key: StringName, copy: String, rect: Rect2, pt: int, color: Color) -> Label:
	var label := Label.new()
	label.name = key
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", BODY)
	label.add_theme_font_size_override("font_size", pt)
	label.add_theme_color_override("font_color", color)
	label.text = copy
	add_child(label)
	label.position = rect.position
	label.size = rect.size
	return label


func _draw() -> void:
	draw_rect(Rect2(Vector2(2, 2), PANEL_SIZE), Color(0.0, 0.0, 0.0, 0.32))
	draw_rect(Rect2(Vector2.ZERO, PANEL_SIZE), Color("#151614e8"))
	draw_rect(Rect2(Vector2(0.5, 0.5), PANEL_SIZE - Vector2.ONE), EDGE, false)
	draw_line(Vector2(1, 0.5), Vector2(22, 0.5), DIM, 1.0)
	_draw_mic()
	for i in CELLS:
		var cell := Rect2(METER_X + i * CELL_STEP, METER_Y, CELL_WIDTH, 8.0)
		var hot := i >= HOT_CELL
		draw_rect(cell, (HOT_TRACK if hot else TRACK) if _measuring else OFF_TRACK)
		var fraction := clampf(_level * CELLS - i, 0.0, 1.0)
		if fraction > 0.0:
			cell.size.x *= fraction
			draw_rect(cell, HOT if hot else SIGNAL)
	if _measuring:
		var tick := METER_X + HOT_CELL * CELL_STEP
		draw_line(Vector2(tick, 44), Vector2(tick, 46), HOT, 1.0)


func _draw_mic() -> void:
	var ink := DIM if _measuring else EDGE.lightened(0.22)
	var capsule := PackedVector2Array([Vector2(17, 12), Vector2(20, 12), Vector2(21, 13),
		Vector2(21, 18), Vector2(20, 19), Vector2(17, 19), Vector2(16, 18), Vector2(16, 13), Vector2(17, 12)])
	draw_polyline(capsule, ink, 1.0, true)
	draw_polyline(PackedVector2Array([Vector2(13, 16), Vector2(13, 19), Vector2(15, 21),
		Vector2(22, 21), Vector2(24, 19), Vector2(24, 16)]), ink, 1.0, true)
	draw_line(Vector2(18.5, 21), Vector2(18.5, 24), ink, 1.0)
	draw_line(Vector2(16, 24), Vector2(21, 24), ink, 1.0)
