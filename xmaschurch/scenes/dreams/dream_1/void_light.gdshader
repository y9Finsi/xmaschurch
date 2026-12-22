shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform float energy = 1.;
uniform bool floor_pool = false;

void fragment() {
	vec2 p = UV - .5;
	float beam = 0.;
	if (floor_pool) {
		float r = length(p * vec2(1.14,1.));
		beam = pow(1.-smoothstep(.02,.5,r),2.)*.21;
	} else {
		float width = .033+.42*UV.y;
		float x = p.x/width;
		float rays = .87+.09*sin(27.*x+TIME*.29)+.04*cos(43.*x-TIME*.31);
		beam = pow(1.-smoothstep(.02,1.,abs(x)),2.)*rays;
		beam *= smoothstep(0.,.31,UV.y)*(1.-smoothstep(.54,1.,UV.y))*.115;
	}
	ALBEDO = vec3(.94,.71,.47);
	ALPHA = beam * energy * (.93+.07*sin(TIME*1.15));
}
