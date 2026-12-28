shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

// Local lamp veil in the bay. The original exposure rail follows the fixture.
instance uniform float exposure : hint_range(0.0, 1.0) = 0.0;

float grain_at(vec2 p) {
	vec2 cell = floor(p);
	vec2 t = smoothstep(vec2(0.0),vec2(1.0),fract(p));
	vec4 k = vec4(dot(cell,vec2(127.1,311.7))) + vec4(0.0,127.1,311.7,438.8);
	vec4 q = fract(sin(k)*41758.314);
	return mix(mix(q.x,q.y,t.x),mix(q.z,q.w,t.x),t.y);
}

void fragment() {
	vec2 p = UV;
	float haze = smoothstep(0.26, 0.92, exposure);
	
	vec2 margin = min(p, 1.0 - p);
	float edge = smoothstep(0.005, 0.205, min(margin.x, margin.y));
	float drift = grain_at(p * vec2(9.7,6.2) + vec2(TIME*.034,-TIME*.079));
	float x = p.x - .51 - (p.y-.24)*.066 - (drift-.5)*.047;
	float width = mix(.078,.37,smoothstep(.14,.72,p.y));
	float cone = exp(-pow(abs(x)/width,1.8))
		* smoothstep(.085,.24,p.y) * (1.0-smoothstep(.32,.88,p.y));
	float filament = exp(-pow(abs(x)/.12,2.0)-pow(abs(p.y-.20)/.095,2.0));
	float scatter = (0.71+.44*drift) * cone;
	// Light stays around the tube even when the camera enters the haze.
	float near_fade = smoothstep(.24,1.5,length(VERTEX));
	ALBEDO = mix(vec3(.67,.39,.18),vec3(.31,.39,.49),exposure*.6);
	ALPHA = edge * near_fade * (.15*scatter+.064*filament) * (.44+.56*haze);
}
