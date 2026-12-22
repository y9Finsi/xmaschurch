shader_type canvas_item;
#include "res://scenes/characters/angelessa/pose2_coordinates.gdshaderinc"
uniform float breath_source_px = 0.0;
uniform float foot_angle = 0.0;
uniform float lip_open : hint_range(0.0, 1.0) = 0.0;
varying vec4 tint;

void vertex() {
	tint = COLOR;
}

void fragment() {
	vec2 p = pose2_source(UV);
	// Pinned lap/hand, relaxed shoulders.
	p.y += breath_source_px * (1.0 - smoothstep(655.0, 854.0, p.y));
	const vec2 ankle = vec2(644.0, 1697.0);
	float boot = (1.0 - smoothstep(698.0, 729.0, p.x)) * smoothstep(1648.0, 1742.0, p.y);
	float angle = -foot_angle * boot;
	float sn = sin(angle), cs = cos(angle);
	vec2 ap = p - ankle;
	p = ankle + vec2(cs * ap.x - sn * ap.y, sn * ap.x + cs * ap.y);
	const vec2 lips = vec2(902.0, 443.0);
	vec2 m = p - lips;
	p.y -= m.y * .245 * lip_open * (1.0 - smoothstep(.33, 1.0, length(m / vec2(40.0, 38.0))));
	COLOR = texture(TEXTURE, pose2_uv(p)) * tint;
}
