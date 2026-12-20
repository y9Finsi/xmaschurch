extends Label
## One top-of-screen goal presentation for the active player, in church and dreams.
## Call set_objective with authored copy and visibility; this label owns layout only.

const UI := preload("res://scenes/ui/tape_ui.gd")

func _ready() -> void:
	anchor_left = .15
	anchor_right = .85
	anchor_top = 0.0
	anchor_bottom = 0.0
	offset_left = 0.0
	offset_right = 0.0
	offset_top = 21.0
	offset_bottom = 56.0
	horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	TapePreferences.changed.connect(_apply_style)
	_apply_style()


func set_objective(copy: String, allowed: bool) -> void:
	if text != copy:
		text = copy
	visible = allowed and not copy.is_empty()


func _apply_style() -> void:
	UI.type(self, roundi(24.0 * TapePreferences.text_scale), UI.INK, true)
