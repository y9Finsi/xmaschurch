shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_add, shadows_disabled;

// Аура/нимб Ангела: мягкое радиальное сияние + вращающиеся лучи.
// Используется на билборд-Sprite3D (текстура не важна, форма считается из UV).

uniform float intensity : hint_range(0.0, 4.0) = 1.0;
uniform float pulse_speed : hint_range(0.0, 6.0) = 1.6;
uniform float ray_count : hint_range(4.0, 24.0) = 12.0;
uniform float ray_strength : hint_range(0.0, 1.0) = 0.35;
uniform float spin_speed : hint_range(-2.0, 2.0) = 0.12;
uniform vec3 core_color : source_color = vec3(1.0, 0.93, 0.74);
uniform vec3 ray_color : source_color = vec3(1.0, 0.78, 0.42);

void fragment() {
	vec2 p = UV - vec2(0.5);
	float r = length(p) * 2.0;
	float ang = atan(p.y, p.x);

	// Мягкое ядро + широкий ореол
	float falloff = max(1.0 - r, 0.0);
	float core = pow(falloff, 2.2) * 0.55 + pow(falloff, 5.5) * 1.1;
	// Лучи: модуляция по углу с шумом
	float rays = 0.5 + 0.5 * sin(ang * ray_count + TIME * spin_speed * 2.0);
	rays = pow(rays, 6.0) * (0.65 + 0.35 * sin(ang * 3.0 - TIME * spin_speed * 1.3));
	rays *= pow(max(1.0 - r, 0.0), 1.6);
	// Пульсация
	float pulse = 0.8 + 0.2 * sin(TIME * pulse_speed);

	vec3 col = core_color * core * 1.6 + ray_color * rays * ray_strength * 2.2;
	float a = (core * 1.0 + rays * ray_strength) * pulse * intensity;
	ALBEDO = col * pulse;
	ALPHA = clamp(a, 0.0, 1.0) * COLOR.a;
}
