shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec3 cold_glass : source_color = vec3(.44,.53,.53);

void fragment() {
	vec2 texel=(floor(UV*110.)+.5)/110.;
	vec2 rim=min(texel,1.-texel);
	float misted_edge=1.-smoothstep(.018,.155,min(rim.x,rim.y));
	// Frost spreads from the colder frame. Its characteristic blur belongs
	// to a roughness/opacity layer, not large plaster height fields.
	float grains=misted_edge*.49;
	ALBEDO=cold_glass * (.86+grains*.07);
	EMISSION=cold_glass*.006;
	SPECULAR=.23;
	ROUGHNESS=.68+grains*.16;
	// The story silhouette still reads through the unblocked pane.
	ALPHA=.16+misted_edge*.15+grains*.038;
}
