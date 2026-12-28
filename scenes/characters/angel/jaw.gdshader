shader_type canvas_item;
render_mode unshaded;

// Only the torso and collar in hair_touch. Both passes sample the same
// head-local matte. The original neck stays behind the garment.
uniform sampler2D jaw_mask : filter_linear, repeat_disable;
uniform vec2 jaw_origin;
uniform vec2 jaw_x;
uniform vec2 jaw_y;
uniform bool write_normal = false;
uniform sampler2D registered_normal : hint_normal, filter_linear, repeat_disable;
uniform vec4 uv_rect;
uniform float part;
varying vec2 slope_x;
varying vec2 slope_y;

void vertex() {
	// Same continuous slope transport as live/layer.gdshader. Neither
	// of these two rigid layers receives a sleeve or eyelid warp.
	mat2 basis = mat2(MODEL_MATRIX[0].xy*vec2(1.,-1.), MODEL_MATRIX[1].xy*vec2(-1.,1.));
	float area = abs(determinant(basis));
	mat2 slopes = mat2(1.);
	if (area > .00000001) {
		slopes = transpose(inverse(basis)) * sqrt(area);
	}
	slope_x = slopes[0];
	slope_y = slopes[1];
}

void fragment() {
	vec2 head_uv = jaw_origin + jaw_x * UV.x + jaw_y * UV.y;
	float visible_part = 1. - texture(jaw_mask, head_uv).r;
	if (write_normal) {
		float alpha = texture(TEXTURE, UV).a;
		if (alpha < .015) discard;
		vec2 canvas_uv = mix(uv_rect.xy, uv_rect.zw, UV);
		vec2 grad = texture(registered_normal, canvas_uv).xy * 2. - 1.;
		vec2 n = normalize(vec3(mat2(slope_x, slope_y) * grad, 1.)).xy;
		COLOR = vec4(.5 + .5*n, part, alpha * visible_part);
	} else {
		COLOR.a *= visible_part;
	}
}
