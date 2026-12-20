shader_type canvas_item;
uniform float cheek_tilt = 0.0;
uniform float openness : hint_range(0.0, 1.0) = 0.0;
varying vec4 tint;

void vertex() {
	tint = COLOR;
}

void fragment() {
	vec2 uv = UV;
	const vec2 atlas = vec2(592.0, 1032.0);
	const vec2 anchor = vec2(314.0, 217.0);
	// Inverse transform; keep the palm against the cheek and leave the lap
	// and both feet completely outside this optional settling gesture.
	const vec2 chin = vec2(319.0, 266.0);
	vec2 v = uv * atlas - chin;
	float head = (1.0 - smoothstep(292.0, 430.0, uv.y * atlas.y))
		* (1.0 - smoothstep(126.0, 208.0, abs(v.x)));
	float angle = cheek_tilt * head;
	float sn = sin(angle), cs = cos(angle);
	uv = (chin + vec2(cs * v.x - sn * v.y, sn * v.x + cs * v.y)) / atlas;
	vec2 p = uv * atlas - anchor;
	// A one-to-one local vertical warp: only move the lips and nearby skin;
	// pin the surrounding area so the nose, chin and hand cannot pick up a seam.
	float falloff = 1.0 - smoothstep(0.37, 1.0, length(p / vec2(22.0, 19.0)));
	float amount = mix(0.27, -0.025, openness);
	uv.y += p.y * falloff * amount / atlas.y;
	COLOR = texture(TEXTURE, uv) * tint;
}
