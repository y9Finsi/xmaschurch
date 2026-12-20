shader_type spatial;
render_mode cull_back, depth_draw_never, diffuse_lambert, specular_disabled;

uniform sampler2D depth_map : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec4 vapor_color : source_color = vec4(0.71, 0.70, 0.66, 1.0);
uniform float density : hint_range(0.0, 2.0) = 0.37;
uniform float energy : hint_range(0.0, 1.0) = 1.0;
uniform float ambient_air : hint_range(0.0, 0.15) = 0.013;
varying vec3 center_view;
varying float radius_view;
varying float opacity;
varying vec3 anchor_world;

void vertex() {
	center_view = MODELVIEW_MATRIX[3].xyz;
	radius_view = length(MODELVIEW_MATRIX[0].xyz) * 0.5;
	anchor_world = MODEL_MATRIX[3].xyz;
	opacity = COLOR.a;
}

float opaque_ray_depth(vec3 ray, vec2 frag_uv, mat4 inv_projection) {
	float depth = textureLod(depth_map, frag_uv, 0.0).r;
	if (depth <= 0.00001) {
		return 100000.0;
	}
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 ndc = vec3(frag_uv, depth) * 2.0 - 1.0;
#else
	vec3 ndc = vec3(frag_uv * 2.0 - 1.0, depth);
#endif
	vec4 opaque = inv_projection * vec4(ndc, 1.0);
	return (opaque.z / opaque.w) / min(-0.00001, ray.z);
}

void fragment() {
	vec3 ray = normalize(VERTEX);
	float center_projection = dot(center_view, ray);
	float perpendicular_sq = dot(center_view, center_view) - center_projection * center_projection;
	float radius_sq = radius_view * radius_view;
	float half_chord = sqrt(max(0.0, radius_sq - perpendicular_sq));
	float enter = max(0.0, center_projection - half_chord);
	float leave = min(center_projection + half_chord, opaque_ray_depth(ray, SCREEN_UV, INV_PROJECTION_MATRIX));
	float thickness = max(0.0, leave - enter) / max(0.001, 2.0 * radius_view);
	float soft_density = thickness * thickness * (2.1 - thickness);
	vec3 at = (INV_VIEW_MATRIX * vec4(ray * (enter + leave) * 0.5, 1.0)).xyz;
	vec3 local = (at - anchor_world) / max(radius_view, 0.012);
	float slow = sin(local.x * 4.2 + local.y * 3.1 - TIME * .67 + anchor_world.z)
		* cos(local.z * 4.8 - local.y * 4.4 + TIME * .39);
	float wisps = mix(0.63, 1.09, slow * 0.5 + 0.5);
	ALBEDO = vapor_color.rgb * COLOR.rgb;
	EMISSION = ALBEDO * ambient_air;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	ALPHA = min(0.69, soft_density * wisps * density * opacity * energy);
}
