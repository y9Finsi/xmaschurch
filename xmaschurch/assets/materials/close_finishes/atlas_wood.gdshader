shader_type spatial;
render_mode cull_disabled;
#include "res://assets/materials/close_finishes/detail_projection.gdshaderinc"

uniform sampler2D atlas : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D timber_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D timber_roughness : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec4 atlas_tint : source_color = vec4(1.0);
uniform bool vertex_tint = false;
uniform bool cull_back_faces = true;
uniform bool grain_along_vertical = false;
uniform float bump_amount = 0.24;
uniform float roughness_bias = 0.76;
uniform float specular_strength = 0.22;
varying vec3 point;
varying vec3 local_norm;
varying flat vec3 vx;
varying flat vec3 vy;
varying flat vec3 vz;

void vertex() {
	point = VERTEX * vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	local_norm = NORMAL;
	vx = normalize(MODELVIEW_MATRIX[0].xyz);
	vy = normalize(MODELVIEW_MATRIX[1].xyz);
	vz = normalize(MODELVIEW_MATRIX[2].xyz);
}

void fragment() {
	if (cull_back_faces && !FRONT_FACING) discard;
	ALBEDO = (texture(atlas, UV) * atlas_tint).rgb * (vertex_tint ? COLOR.rgb : vec3(1.0));
	vec2 repeat_rate = grain_along_vertical ? vec2(2.8, 1.05) : vec2(1.25, 3.1);
	vec3 w = detail_weights(local_norm);
	NORMAL = detail_normal(timber_normal, point, w, repeat_rate, vx, vy, vz, normalize(NORMAL), bump_amount);
	ROUGHNESS = clamp(roughness_bias + 0.22 * (detail_scalar(timber_roughness, point, w, repeat_rate) - 0.5), 0.65, 0.93);
	SPECULAR = specular_strength;
}
