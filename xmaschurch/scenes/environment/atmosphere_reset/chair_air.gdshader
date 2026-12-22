shader_type spatial;
render_mode unshaded, blend_mix, cull_front, depth_test_disabled, depth_draw_never;

uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform float energy : hint_range(0.0, 1.0) = 1.0;
uniform float cone_height = 2.48;
uniform float top_radius = 0.23;
uniform float bottom_radius = 1.65;

void fragment() {
	vec3 ray_view = normalize(VERTEX);
	// Integrate back to the eye from the exit face, also when inside.
	float start = max(0.,length(VERTEX)-cone_height-1.);
	float raw_depth = textureLod(scene_depth, SCREEN_UV, 0.0).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 ndc = vec3(SCREEN_UV, raw_depth) * 2.0 - 1.0;
#else
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, raw_depth);
#endif
	float end = length(VERTEX);
	if (raw_depth > 0.00001) {
		vec4 opaque = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
		end = min(end, (opaque.z / opaque.w) / min(-.00001, ray_view.z));
	}
	mat4 local_view = inverse(MODEL_MATRIX) * INV_VIEW_MATRIX;
	vec3 origin = (local_view * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 ray = (local_view * vec4(ray_view, 0.0)).xyz;
	float step_width = max(0.0, end - start) / 24.0;
	float layer = 0.0;
	for (int i = 0; i < 24; i++) {
		vec3 along = origin + ray * (start + (float(i) + 0.5) * step_width);
		float height = along.y / cone_height + 0.5;
		float radius = mix(top_radius, bottom_radius, clamp(height,0.,1.));
		float lateral = length(along.xz)/radius;
		float beam = exp(-3.75*lateral*lateral)*(1.-smoothstep(.76,1.,lateral));
		float tip_fade = smoothstep(0.0, 0.14, height) * (1.0 - smoothstep(.81, .99, height));
		layer += beam * tip_fade * step_width;
	}
	ALBEDO = mix(vec3(.80,.60,.38),vec3(.51,.62,.81),smoothstep(.6,4.,start)*.55);
	ALPHA = (1.0 - exp(-layer * mix(.081,.143,smoothstep(.95,2.1,length(origin.xz))))) * energy;
}
