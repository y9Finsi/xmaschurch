shader_type spatial;
render_mode cull_disabled, diffuse_lambert;
#include "res://assets/materials/close_finishes/detail_projection.gdshaderinc"

uniform sampler2D atlas : source_color, filter_nearest_mipmap;
uniform sampler2D bark_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D bark_roughness : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform bool forest_fork = false;
varying vec3 world;
varying vec3 local_p;
varying vec3 local_n;
varying float slope;
varying float elevation;
varying flat vec3 vx;
varying flat vec3 vy;
varying flat vec3 vz;

float fleck(vec3 p) {
	vec3 q = fract(p * vec3(.1031, .1030, .0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	elevation = world.y - MODEL_MATRIX[3].y;
	slope = normalize(MODEL_NORMAL_MATRIX * NORMAL).y;
	local_p = VERTEX * vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	local_n = NORMAL;
	vx = normalize(MODELVIEW_MATRIX[0].xyz);
	vy = normalize(MODELVIEW_MATRIX[1].xyz);
	vz = normalize(MODELVIEW_MATRIX[2].xyz);
}

void fragment() {
	// Preserve the pre-existing cemetery atlas tint, frost, and silhouette.
	vec4 stone = texture(atlas, UV);
	if (stone.a < .45) discard;
	vec3 cell = floor(world * 24.0);
	float grit = fleck(cell);
	float stain = fleck(floor(cell / 6.0));
	float pitting = (grit - .5) * .26 + (stain - .5) * .23;
	float frost = smoothstep(.45, .88, slope + pitting) * .56;
	float grey = dot(stone.rgb, vec3(.25, .61, .14));
	vec3 wood = mix(stone.rgb, vec3(grey), .64) * vec3(.79, .84, .90);
	wood *= (1.0 + pitting) * mix(.54, 1.0, smoothstep(.02, .56, elevation));
	ALBEDO = mix(wood, vec3(.62, .72, .84) * (.8 + .2 * grit), frost);

	float nearby = 1.0 - smoothstep(15.0, 27.0, distance(CAMERA_POSITION_WORLD, world));
	ROUGHNESS = .94;
	if (nearby > .001) {
		vec3 w = detail_weights(local_n);
		vec2 tile = vec2(1.4, .76);
		NORMAL = detail_normal(bark_normal, local_p, w, tile, vx, vy, vz, normalize(NORMAL), .31 * nearby * (1.0 - frost));
		float rough = detail_scalar(bark_roughness, local_p, w, tile);
		ROUGHNESS = mix(.94, clamp(.80 + rough * .16, .84, .96), nearby * (1.0 - frost));
	}
	SPECULAR = .16;
	EMISSION = ALBEDO * .062;
	if (forest_fork) {
		// The raw source is retained through the distant treeline. Nearby the
		// fork has rough moonlit bark without the cemetery's pale self-fill.
		ALBEDO = mix(stone.rgb, ALBEDO, nearby);
		EMISSION = vec3(0.0);
	}
}
