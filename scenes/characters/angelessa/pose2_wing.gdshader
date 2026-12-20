shader_type canvas_item;
#include "res://scenes/characters/angelessa/pose2_coordinates.gdshaderinc"
uniform vec2 shoulder_source_px = vec2(718.0, 528.0);
uniform float sway_rad = 0.0;
varying vec4 tint;

void vertex() {
	tint = COLOR;
}

void fragment() {
	vec2 v = pose2_source(UV) - shoulder_source_px;
	float angle = -sway_rad * smoothstep(127.0, 691.0, length(v));
	float sn = sin(angle), cs = cos(angle);
	vec2 u = pose2_uv(shoulder_source_px + vec2(cs * v.x - sn * v.y, sn * v.x + cs * v.y));
	COLOR = texture(TEXTURE, u) * tint;
}
