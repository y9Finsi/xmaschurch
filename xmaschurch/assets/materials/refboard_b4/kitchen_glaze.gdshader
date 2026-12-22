shader_type spatial;

uniform sampler2D glaze_map : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D glaze_relief : hint_normal, repeat_enable, filter_linear_mipmap;
varying vec3 p;
varying vec3 face;

float grain(vec2 id) {
	vec3 v = fract(id.xyx * vec3(.1031,.1030,.0973));
	v += dot(v, v.yzx + 33.33);
	return fract((v.x + v.y) * v.z);
}

void vertex() {
	p = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
	face = MODEL_NORMAL_MATRIX * NORMAL;
}
void fragment() {
	const vec3 u = vec3(1,0,0);
	const vec3 v = vec3(0,1,0);
	vec2 projected = p.xy;
	vec2 grid = projected / .147;
	vec2 id = floor(grid);
	vec2 f = fract(grid);
	vec2 aperture = min(f,1.0-f) * .147;
	float d = min(aperture.x,aperture.y);
	float mask = smoothstep(.0007,.0028 + min(.004,fwidth(d)*.35), d);
	vec2 uv = projected / .43;
	vec4 measured = texture(glaze_map,uv);
	vec3 tone = mix(vec3(.83,.86,.78),vec3(.98,.99,.91),grain(id)*.76);
	vec3 clay = measured.rgb * tone;
	vec3 mortar = mix(vec3(.215,.216,.182),clay,.28);
	// The colour/relief pair is the ungrouted scan patch. Seams follow the
	// already-authored modular grid; no synthetic per-pixel height noise.
	vec2 slope = (texture(glaze_relief,uv).rg*2.-1.) * vec2(1.,-1.);
	vec3 n = normalize(NORMAL);
	vec3 g = (VIEW_MATRIX*vec4(u*slope.x+v*slope.y,0.)).xyz;
	NORMAL = normalize(n + .14*mask*(g-n*dot(n,g)));
	ALBEDO = mix(mortar,clay,mask);
	float washed = 1.0 - smoothstep(.13,.54,length((p.xy-vec2(10.67,1.13))*vec2(.62,1.46)));
	ROUGHNESS = mix(.93, mix(clamp(.24+measured.a*.66,.46,.82),.36,washed*.31),mask);
	SPECULAR = mix(.23,.47,mask);
	AO = mix(.86,1.0,mask);
}
