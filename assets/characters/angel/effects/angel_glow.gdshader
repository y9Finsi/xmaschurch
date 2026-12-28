shader_type spatial;
render_mode  cull_disabled, depth_draw_never, blend_mix;

// Шейдер Ангела для Sprite3D:
// - плавное «проявление» из тьмы (dissolve по шуму с золотой кромкой)
// - мягкое свечение светлых участков (крылья, волосы, платье)
// - лёгкое покачивание и «дыхание» крыльев (вершинная анимация)
// - уважает modulate (COLOR.a) — чтобы работали show_entity/hide_entity

uniform sampler2D sprite_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform float appear : hint_range(0.0, 1.0) = 1.0;
uniform float glow_strength : hint_range(0.0, 4.0) = 1.15;
uniform float glow_pulse_speed : hint_range(0.0, 6.0) = 1.4;
uniform float flutter_strength : hint_range(0.0, 0.35) = 0.075;
uniform float flutter_speed : hint_range(0.0, 8.0) = 1.9;
uniform float sway_strength : hint_range(0.0, 0.2) = 0.03;
uniform float sway_speed : hint_range(0.0, 4.0) = 0.85;
uniform vec3 tint : source_color = vec3(1.0, 0.97, 0.92);
uniform vec3 glow_color : source_color = vec3(1.0, 0.86, 0.55);
uniform vec3 edge_color : source_color = vec3(1.0, 0.95, 0.78);
uniform float edge_width : hint_range(0.01, 0.4) = 0.16;
uniform float rim_strength : hint_range(0.0, 2.0) = 1.44;
uniform vec3 rim_color : source_color = vec3(1.0, 0.92, 0.68);
uniform float rim_px : hint_range(0.5, 6.0) = 2.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x),
		f.y
	);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * noise(p);
		p *= 2.03;
		a *= 0.5;
	}
	return v;
}

void vertex() {
	float wing_t = clamp((abs(UV.x - 0.5) - 0.27) / 0.23, 0.0, 1.0);
	wing_t = wing_t * wing_t * (3.0 - 2.0 * wing_t);
	// Крылья «дышат»: края плавно поднимаются и опускаются
	float flap = sin(TIME * flutter_speed + wing_t * 2.2) * flutter_strength;
	VERTEX.y += flap * wing_t * abs(VERTEX.y) * 2.0;
	// Лёгкий наклон всей фигуры в воздухе
	VERTEX.x += sin(TIME * sway_speed) * sway_strength * UV.y * abs(VERTEX.y) * 2.0;
	VERTEX.z += cos(TIME * sway_speed * 0.7) * sway_strength * 0.4 * abs(VERTEX.y) * 2.0;
}

#include "res://addons/sprite_rig/live/paint.gdshaderinc"
#include "res://addons/sprite_rig/live/paper.gdshaderinc"
global uniform bool xmas_character_lite;
#include "res://addons/sprite_rig/live/light.gdshaderinc"
void fragment() {
	vec2 ink_uv=painted_uv(UV,vec4(0.,.00075*sin(TIME*1.9),TIME,.4),vec4(.5,.46,.25,.16));
	vec4 authored = texture(sprite_tex,ink_uv);
	vec4 tex = paper_cut_sample(sprite_tex,ink_uv,authored,TIME,.8);
	float body = paper_body_fraction(authored.a,tex.a);
	if (tex.a < 0.015) {
		discard;
	}

	// Проявление: шумовая маска + светящаяся кромка
	float n = fbm(UV * vec2(7.0, 10.0) + vec2(0.0, TIME * 0.25));
	// Light travels from the halo down through the flight feathers.
	n = .24*n + .48*UV.y + .28*abs(UV.x-.5)*2.;
	float threshold = appear * 1.25 - .125;
	float mask = smoothstep(n - 0.12, n + 0.12, threshold);
	float edge = smoothstep(n - edge_width, n + 0.02, threshold) * (1.0 - smoothstep(n, n + edge_width * 1.6, threshold));
	edge *= (1.0 - smoothstep(0.92, 1.0, appear));

	float lum = max(max(tex.r, tex.g), tex.b);
	vec3 col = tex.rgb * tint;
	// Мягкое внутреннее свечение светлых участков (крылья/волосы/платье)
	float pulse = 0.82 + 0.18 * sin(TIME * glow_pulse_speed);
	col += glow_color * pow(lum, 2.2) * glow_strength * pulse * 0.45 * body;
	// Тонкая «живая» рябь по ткани и перьям
	col *= 1.0 + 0.035 * sin(TIME * 2.1 + UV.y * 26.0 + UV.x * 8.0);
	// Золотая кромка при появлении
	col += edge_color * edge * 2.6 * body;

	// Святой контур: свечение по краю силуэта (по разнице альфы с соседними пикселями)
	vec2 px = vec2(1.0 / 1024.0, 1.0 / 1536.0) * rim_px;
	float a_up = texture(sprite_tex, ink_uv + vec2(0.0, -px.y)).a;
	float a_down = texture(sprite_tex, ink_uv + vec2(0.0, px.y)).a;
	float a_left = texture(sprite_tex, ink_uv + vec2(-px.x, 0.0)).a;
	float a_right = texture(sprite_tex, ink_uv + vec2(px.x, 0.0)).a;
	float outline = clamp(authored.a - min(min(a_up, a_down), min(a_left, a_right)), 0.0, 1.0);
	paper_light_coverage=body;
	light_coord=ink_uv;
	surface_response=vec3(.18,outline,0.);

	NORMAL_MAP=paper_normal(sprite_tex,ink_uv,vec2(.5,.4),1.);
	NORMAL_MAP_DEPTH=1.44*body;
	ALBEDO = col*.12;
	EMISSION = col*.91;
	ROUGHNESS=.88;
	ALPHA = tex.a * COLOR.a * mask;
}
