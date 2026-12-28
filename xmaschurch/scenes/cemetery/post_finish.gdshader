shader_type spatial;
render_mode cull_disabled, diffuse_lambert;
// The metal casting, pane and bulb are separate authored Poly Haven surfaces.
// Keep matched native UV maps, frost only on exposed upward-facing iron.
uniform sampler2D atlas : source_color, filter_linear_mipmap;
uniform sampler2D iron_color_roughness : filter_linear_mipmap;
uniform sampler2D iron_normal : hint_normal, filter_linear_mipmap;
uniform float power : hint_range(0.0,1.0) = 1.0;
uniform int surface_role = 0;
varying vec3 world_axis;
varying vec3 local_point;
void vertex() {
	world_axis = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	local_point = VERTEX;
}
void fragment() {
	vec3 source = texture(atlas, UV).rgb;
	vec3 arm = texture(iron_color_roughness, UV).rgb;
	float near_mix = 1.0-smoothstep(8.0,22.0,length(VERTEX));
	if (surface_role == 0) {
		float frost = smoothstep(.60,.96,world_axis.y)*(.24+.08*sin(local_point.y*23.0));
		float lum = dot(source,vec3(.2126,.7152,.0722));
		vec3 iron = mix(source,vec3(lum),.50)*vec3(.86,.87,.89);
		ALBEDO = mix(iron,vec3(.40,.44,.47),frost);
		AO = mix(.70,1.0,arm.r);
		ROUGHNESS = mix(clamp(arm.g,.60,.94),.97,frost);
		METALLIC = clamp(arm.b,.10,.46)*(1.0-frost);
		SPECULAR = .23;
		NORMAL_MAP = texture(iron_normal,UV).rgb;
		NORMAL_MAP_DEPTH = .48*near_mix*(1.0-.65*frost);
	} else if (surface_role == 1) {
		// Winter grime and condensation; amber diffusion replaces an otherwise
		// clear flat alpha pane, without translucent depth-sort errors in batches.
		float luma=dot(source,vec3(.25,.62,.13));
		float height_mask = smoothstep(3.14,3.24,local_point.y)*(1.0-smoothstep(3.37,3.51,local_point.y));
		ALBEDO = mix(vec3(.055,.058,.06),vec3(.13,.095,.059),.37+.25*luma);
		ROUGHNESS = .47+.12*(1.0-height_mask);
		SPECULAR = .49;
		NORMAL_MAP = texture(iron_normal,UV).rgb;
		NORMAL_MAP_DEPTH = .10*near_mix;
		EMISSION = power*mix(.18,.93,height_mask)*vec3(1.0,.51,.22);
	} else {
		ALBEDO = vec3(.24,.23,.21);
		ROUGHNESS = .5;
		EMISSION = power*1.5*vec3(1.0,.55,.24);
	}
}
