shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

varying float flake_distance;
varying float flake_shade;
varying float flake_alpha;

void vertex() {
	flake_distance = length((VIEW_MATRIX * MODEL_MATRIX[3]).xyz);
	flake_shade = 0.78 + 0.22 * float(INSTANCE_ID % 19) / 18.0;
	flake_alpha = COLOR.a;
	vec2 scale = vec2(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz));
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(INV_VIEW_MATRIX[0].xyz * scale.x, 0.0),
			vec4(INV_VIEW_MATRIX[1].xyz * scale.y, 0.0), INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	POSITION = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
}

void fragment() {
	vec2 shape = (UV - vec2(0.5)) * vec2(1.13, 0.94);
	float radial = 1.0 - smoothstep(0.11, 0.48, length(shape));
	ALBEDO = vec3(0.73, 0.81, 0.92) * flake_shade;
	ALPHA = radial * flake_alpha * 0.44 * smoothstep(0.45, 1.1, flake_distance);
}
