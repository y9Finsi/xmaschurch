shader_type spatial;
render_mode cull_back, depth_draw_never, diffuse_lambert, specular_disabled;

uniform vec4 tint : source_color = vec4(.61,.65,.70,1.0);
uniform float gain : hint_range(0.0,1.0) = 1.0;
varying float visibility;

void vertex() {
	vec3 at = MODEL_MATRIX[3].xyz;
	float range_m = distance(CAMERA_POSITION_WORLD, at);
	visibility = COLOR.a * smoothstep(.45, 1.15, range_m) * (1. - smoothstep(5.8,12.5,range_m));
}

void fragment() {
	ALBEDO = tint.rgb;
	// Receive the physical key. With the key absent the mote is not visible;
	// there is no emissive contribution for native bloom or night guides.
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	ALPHA = visibility * gain * .88;
}
