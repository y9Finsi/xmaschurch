extends Control
## A register strip for what the player has actually heard or played.
## Empty beats never reveal their pitches in either mode.
const UI := preload("res://scenes/ui/tape_ui.gd")
const LINE := Color("#707070")
const GUTTER := Color("#414141")
var _talking := false
var _marks := PackedInt32Array()
var _now := -1
var _error := -1
var density := 1.0:
	set(value):
		density = value
		queue_redraw()


func start_phrase(count: int, listening: bool) -> void:
	_talking = listening
	_marks.resize(count)
	_marks.fill(-1)
	_now = -1 if listening else 0
	_error = -1
	queue_redraw()


func mark(beat: int, pitch: int) -> void:
	if beat >= 0 and beat < _marks.size():
		_marks[beat] = pitch
		_now = beat if _talking else beat + 1
		_error = -1
		queue_redraw()


func reject(beat: int) -> void:
	_error = beat
	queue_redraw()


func _draw() -> void:
	if size.x < 80.0 or size.y < 40.0:
		return
	draw_rect(Rect2(Vector2(.5, .5), size - Vector2.ONE), GUTTER, false, 1.0)
	var left := 22.0 * density
	var right := size.x - left
	var top := roundf(size.y * .32)
	var gap := 9.0 * density
	var low := top + gap * 4.0
	for line in 5:
		var y := top + gap * line
		draw_line(Vector2(left,y),Vector2(right,y),LINE,1.0,true)
	draw_line(Vector2(left,top),Vector2(left,low),UI.DIM,1.3,true)
	draw_line(Vector2(right-4,top),Vector2(right-4,low),LINE,1.0,true)
	draw_line(Vector2(right,top),Vector2(right,low),UI.DIM,2.0,true)

	var count := _marks.size()
	if count == 0:
		return
	var span := (right-left) / float(count)
	var font_size := roundi(13.0 * density)
	var font := UI.BODY
	for i in count:
		var x := left + span * (float(i) + .5)
		var active := i == _now
		var failed := i == _error
		var beat_name := "%02d" % (i + 1)
		var number_width := font.get_string_size(beat_name, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		draw_string(font,Vector2(x - number_width*.5,top-9.0*density),beat_name,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size,UI.INK if active else UI.DIM)
		if active:
			var half := minf(span * .36, 20.0 * density)
			var bracket := Rect2(x-half,top-gap*.55,half*2.0,gap*6.35)
			draw_rect(bracket,Color("#adadad"),false,1.0)
		if failed:
			var c := Vector2(x,top+gap*2)
			var arm := 6.0 * density
			draw_line(c+Vector2(-arm,-arm),c+Vector2(arm,arm),Color.WHITE,2,true)
			draw_line(c+Vector2(-arm,arm),c+Vector2(arm,-arm),Color.WHITE,2,true)
		elif _marks[i] < 0:
			var r := 2.5 * density
			var p := Vector2(x,low+gap*2.32)
			draw_polyline(PackedVector2Array([p+Vector2(-r,0),p+Vector2(0,-r),p+Vector2(r,0),p+Vector2(0,r),p+Vector2(-r,0)]),LINE,1.0,true)
		else:
			_draw_pitch(x, low, gap, _marks[i], UI.INK if active else UI.DIM)


func _draw_pitch(x: float, low: float, gap: float, pitch: int, ink: Color) -> void:
	# Treble staff: E4 is the bottom line; C4 needs a ledger line.
	var y: float = low + [1.0, .5, 0.0, -1.0][pitch] * gap
	if pitch == 0:
		draw_line(Vector2(x-gap,y),Vector2(x+gap,y),ink,1.2,true)
	if pitch == 2:
		draw_string(UI.BODY,Vector2(x-gap*2.05,y+gap*.45),"♭",HORIZONTAL_ALIGNMENT_LEFT,-1,roundi(17*density),ink)
	draw_set_transform(Vector2(x,y), -.35, Vector2(1.20,.73))
	draw_circle(Vector2.ZERO,5.4*density,ink,true,-1,true)
	draw_set_transform(Vector2.ZERO)
	draw_line(Vector2(x+5.0*density,y),Vector2(x+5.0*density,y-gap*2.3),ink,1.6,true)
