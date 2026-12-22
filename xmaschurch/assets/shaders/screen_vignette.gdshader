shader_type canvas_item;

// Мягкая тёмная виньетка-обрамление (для катсцен/снов): затемняет края кадра, центр остаётся чистым.

uniform float strength : hint_range(0.0, 1.0) = 0.72;
uniform float inner_radius : hint_range(0.0, 1.2) = 0.62;
uniform float outer_radius : hint_range(0.2, 2.0) = 1.25;
uniform vec3 tint : source_color = vec3(0.01, 0.012, 0.02);

void fragment() {
	vec2 p = (UV - vec2(0.5)) * vec2(1.0, 0.82) * 2.0;
	float d = length(p);
	float v = smoothstep(inner_radius, outer_radius, d);
	COLOR = vec4(tint, clamp(v * strength, 0.0, 1.0));
}
