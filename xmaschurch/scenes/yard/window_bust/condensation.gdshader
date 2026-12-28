shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, shadows_disabled, fog_disabled;

uniform float density : hint_range(0.0, 0.55) = 0.0;
uniform float bloom : hint_range(0.0, 1.0) = 0.0;

float cell(vec2 v) {
	return fract(sin(dot(v,vec2(67.87,113.1))) * 9548.27);
}

float grain(vec2 p) {
	vec2 id = floor(p);
	vec2 f = fract(p);
	f = f*f*(3.-2.*f);
	return mix(mix(cell(id),cell(id+vec2(1.,0.)),f.x),mix(cell(id+vec2(0.,1.)),cell(id+vec2(1.)),f.x),f.y);
}

void fragment() {
	// The fixed world-space pane quad is a deposit that spreads in place,
	// not a volume, hand mark, billboard, or change to the scene fog.
	vec2 p = UV - vec2(.5,.46+bloom*.052);
	vec2 scale = mix(vec2(.12,.13),vec2(.34,.32),bloom);
	vec2 r = p / scale;
	float n = grain(UV*vec2(10.0,12.0));
	float edge = 1.0-smoothstep(.32,1.15,dot(r,r)+(.5-n)*.42);
	float veil = exp(-1.65*dot(r,r))*.62;
	float drops = grain(UV*vec2(123.,101.));
	float micro_detail = 1.0-smoothstep(.35,1.5,max(fwidth(UV.x)*123.,fwidth(UV.y)*101.));
	float soft_fleck = smoothstep(.70,.97,drops) * micro_detail;
	float graze = 1.0-abs(dot(normalize(NORMAL),normalize(VIEW)));
	ALBEDO = mix(vec3(.25,.33,.41),vec3(.55,.64,.73),soft_fleck*.23+graze*.17);
	ALPHA = density * edge * (.28 + veil + n*.15 + soft_fleck*.14);
}
