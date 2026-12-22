// Shared inverse deformation keeps matte normals and material zones on the
// same painted hands, cuffs and folds as the sprite underneath.
uniform sampler2D motion_map : filter_linear_mipmap, repeat_disable;
uniform vec2 art_canvas = vec2(880.0, 2096.0);
uniform vec3 head_x = vec3(1.0, 0.0, 0.0);
uniform vec3 head_y = vec3(0.0, 1.0, 0.0);
uniform vec3 hands_x = vec3(1.0, 0.0, 0.0);
uniform vec3 hands_y = vec3(0.0, 1.0, 0.0);
uniform vec3 upper_x = vec3(1.0, 0.0, 0.0);
uniform vec3 upper_y = vec3(0.0, 1.0, 0.0);
uniform vec3 hem_x = vec3(1.0, 0.0, 0.0);
uniform vec3 hem_y = vec3(0.0, 1.0, 0.0);

vec2 weighted_uv_map(vec3 p, vec3 ax, vec3 ay) {
	return vec2(dot(p, ax), dot(p, ay));
}

vec2 cook_original_uv(vec2 uv) {
	vec4 w = texture(motion_map, uv);
	vec3 px = vec3(uv * art_canvas, 1.0);
	vec2 q = mix(px.xy, weighted_uv_map(px, upper_x, upper_y), w.b);
	q = mix(q, weighted_uv_map(px, hem_x, hem_y), w.a);
	q = mix(q, weighted_uv_map(px, head_x, head_y), w.r);
	q = mix(q, weighted_uv_map(px, hands_x, hands_y), w.g);
	return q / art_canvas;
}
