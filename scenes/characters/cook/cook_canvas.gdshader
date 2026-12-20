shader_type canvas_item;
render_mode unshaded;
#include "res://scenes/characters/cook/cook_deform.gdshaderinc"

void fragment() {
	COLOR = texture(TEXTURE, cook_original_uv(UV));
}
