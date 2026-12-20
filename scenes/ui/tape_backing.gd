extends Control
## Translucent backing for rendered text lines and groups of spoken words.
const TEXT_BACKING := Color("#000000ad")
var _stamp: Array
static var _tokens := RegEx.create_from_string(r"[^\p{Z}\s]+")
var group_phrases := false
var _phrase_text := ""
var _phrase_ranges: Array[Vector2i] = []


static func phrase_ranges(text: String) -> Array[Vector2i]:
	var spans: Array[Vector2i] = []
	var words := _tokens.search_all(text)
	for i in range(0, words.size(), 2):
		spans.append(Vector2i(words[i].get_start(), words[mini(i+1, words.size()-1)].get_end()))
	return spans


# One code point per separator keeps inline events and reveal indices intact.
static func spaced_pairs(copy: String) -> String:
	copy = copy.replace("-", "\u2011")
	for span in phrase_ranges(copy):
		var gap := copy.find(" ", span.x)
		if gap >= span.x and gap < span.y:
			copy[gap] = "\u00a0"
		if span.y < copy.length() and copy[span.y] == " ":
			copy[span.y] = "\u2003"
	return copy


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	show_behind_parent = true
	process_mode = Node.PROCESS_MODE_ALWAYS


func _process(_delta: float) -> void:
	var p := get_parent() as Control
	if not p.is_visible_in_tree():
		return
	var value: Array
	if p is RichTextLabel:
		value = [p.text, p.visible_characters, p.size, p.get_theme_font_size("normal_font_size")]
	elif p is Label:
		value = [p.text, p.visible_characters, p.size, p.get_theme_font_size("font_size"), group_phrases]
	if value != _stamp:
		_stamp = value
		queue_redraw()


func _draw() -> void:
	var p := get_parent()
	if p is RichTextLabel:
		if group_phrases:
			_draw_dialogue(p)
			return
		var inset: Vector2 = p.get_theme_stylebox("normal").get_offset()
		for i in p.get_line_count():
			if p.get_line_width(i) <= 0 or (p.visible_characters >= 0 and p.get_line_range(i).x >= p.visible_characters):
				continue
			_strip(Rect2(inset.x, inset.y+p.get_line_offset(i), p.get_line_width(i), p.get_line_height(i)))
	elif p is Label:
		if group_phrases:
			_draw_phrases(p)
			return
		var lines: Array[Rect2] = []
		var count: int = p.get_total_character_count() if p.visible_characters < 0 else p.visible_characters
		for i in count:
			var rect: Rect2 = p.get_character_bounds(i)
			if not rect.has_area():
				continue
			if lines.is_empty() or absf(lines.back().position.y - rect.position.y) > 2.5:
				lines.append(rect)
			else:
				lines[lines.size()-1] = lines.back().merge(rect)
		for rect in lines:
			_strip(rect)


func _draw_phrases(label: Label) -> void:
	if _phrase_text != label.text:
		_phrase_text = label.text
		_phrase_ranges = phrase_ranges(label.text)
	var limit := label.text.length() if label.visible_characters < 0 else label.visible_characters
	var piece := 0
	for span in _phrase_ranges:
		if span.x >= limit:
			break
		var line := Rect2()
		for i in range(span.x, mini(span.y, limit)):
			if label.text[i] in " \t\r\n\u00a0\u202f\u2002\u2003\u2009\u3000":
				continue
			var bounds := Rect2(label.get_character_bounds(i))
			if not bounds.has_area():
				continue
			if line.has_area() and absf(line.position.y - bounds.position.y) > 2.5:
				_strip(line, piece)
				piece += 1
				line = Rect2()
			line = line.merge(bounds) if line.has_area() else bounds
		if line.has_area():
			_strip(line, piece)
			piece += 1


func _draw_dialogue(label: RichTextLabel) -> void:
	var plain := label.get_parsed_text()
	var limit := plain.length() if label.visible_characters < 0 else label.visible_characters
	var inset := label.get_theme_stylebox("normal").get_offset()
	var font := label.get_theme_font("normal_font")
	var pt := label.get_theme_font_size("normal_font_size")
	var piece := 0
	var spans := phrase_ranges(plain)
	for i in label.get_line_count():
		var row := label.get_line_range(i)
		# Wrapped rows can report the last glyph index instead of an exclusive
		# end. The next row start is unambiguous. Spans already omit separators.
		var next := label.get_line_range(i + 1).x if i + 1 < label.get_line_count() else plain.length()
		for span in spans:
			var start := maxi(row.x, span.x)
			var end := mini(limit, mini(next, span.y))
			if end <= start:
				continue
			var left := font.get_string_size(plain.substr(row.x, start-row.x), HORIZONTAL_ALIGNMENT_LEFT, -1, pt).x
			var right := font.get_string_size(plain.substr(row.x, end-row.x), HORIZONTAL_ALIGNMENT_LEFT, -1, pt).x
			_strip(Rect2(inset.x+left, inset.y+label.get_line_offset(i), right-left, label.get_line_height(i)), piece)
			piece += 1


func _strip(bounds: Rect2, piece := -1) -> void:
	if piece < 0:
		draw_rect(bounds.grow_individual(9, 3, 9, 3), TEXT_BACKING)
		return
	var parent := get_parent() as Control
	var pt := parent.get_theme_font_size("normal_font_size" if parent is RichTextLabel else "font_size")
	var pad := clampf(roundf(pt * .41), 7., 16.)
	var angle := minf(.033, 5.0 / maxf(bounds.size.x, 1.))
	draw_set_transform(bounds.get_center(), angle if piece % 2 else -angle)
	draw_rect(Rect2(-bounds.size*.5,bounds.size).grow_individual(pad,4,pad,4), TEXT_BACKING)
	draw_set_transform(Vector2.ZERO)
