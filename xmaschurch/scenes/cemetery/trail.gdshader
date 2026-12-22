shader_type spatial;
render_mode cull_disabled;
// CC0 photogrammetric detail and its registered OpenGL relief. One set of
// world-metre UVs for pigment, roughness (linear alpha) and relief; route
// UV/UV2 remain authored data.
uniform sampler2D snow_color : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D grit_color : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D snow_normal : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D grit_normal : hint_normal, repeat_enable, filter_linear_mipmap;
varying vec3 world;
float hash(vec2 p){
	vec3 q = fract(p.xyx * vec3(.1031,.1030,.0973));
	q += dot(q,q.yzx+33.33);
	return fract((q.x+q.y)*q.z);
}
float noise2(vec2 p){
	vec2 i = floor(p), t = smoothstep(vec2(0.),vec2(1.),fract(p));
	return mix(mix(hash(i),hash(i+vec2(1,0)),t.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1)),t.x),t.y);
}
void vertex(){
	world = (MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}
void fragment(){
	// UV.x measures signed distance from the switchback centreline in metres.
	float chalk = noise2(world.xz*3.)*.6 + noise2(world.xz*9.)*.4;
	float grit = hash(floor(world.xz*25.));
	float dist = abs(UV.x);
	if(UV.y>36.){
		dist = min(dist,min(abs(UV.y-51.),abs(UV.y-61.)));
	}
	float edge = dist + .55*chalk + grit*.16;
	float trodden = (1.-smoothstep(1.05,1.85,edge))*smoothstep(4.,9.,UV2.y);
	// Wind has covered most of the boot prints in the woods.
	if(UV.y>-10. && UV.y<(UV.x<0.?61.:47.) && abs(UV.x)>2.2) {
		float step_id = floor(UV.y/.69);
		float side = mod(step_id,2.)-.5;
		vec2 foot = vec2((UV2.x-.29*side)*12.,(fract(UV.y/.69)-.5)*4.6);
		float trace = (1.-smoothstep(.38,1.,length(foot)))*step(.40,hash(vec2(step_id,5.)));
		trodden = max(trodden,trace*.52);
	}
	// Dense snow remains the same mineral surface as its banks. The
	// visible abrasion field crosses the centerline in scale-model metres.
	float abrasion = smoothstep(.44,.82, chalk + .09 * grit);
	float pressure = trodden * mix(.68, 1.0, abrasion);
	// A broken footpath inside the broad passage. These are compacted
	// patches of the existing snow/ground pair, not glossy decals or
	// invented topography; skip wind-covered stations and fade at distance.
	float lane = UV.y < 38.0 ? UV.x : (UV.y < 47.0 ? UV.x : UV2.x);
	float drifted = noise2(vec2(UV.y * .18, 37.09));
	float steps = (UV.y + .23 * noise2(vec2(UV.y * .23, 4.0))) / .71;
	float step_cell = floor(steps);
	float offset = (mod(step_cell, 2.0) - .5) * .38
		+ (hash(vec2(step_cell, 13.7)) - .5) * .28;
	vec2 step_point = vec2((lane - offset) / .17, (fract(steps) - .48) * 4.5);
	float boot_pressure = 1.0 - smoothstep(.51, 1.0, length(step_point) + .11 * grit);
	boot_pressure *= pressure * smoothstep(.22, .65, drifted)
		* (1.0 - smoothstep(8.0, 21.0, length(VERTEX)));
	vec2 snow_uv = world.xz / 1.35;
	vec2 grit_uv = world.xz / vec2(1.10,.55);
	vec4 powder_material = texture(snow_color, snow_uv);
	vec4 grit_material = texture(grit_color, grit_uv);
	vec3 powder = powder_material.rgb * (.97 + .06 * chalk);
	// Only thin, worn patches expose grit: the rest is compressed snow,
	// not a brown soil road painted across the whole switchback.
	float exposed = pressure * mix(.018, .17, smoothstep(.53, .87, chalk * .57 + grit * .43)) + .055 * boot_pressure;
	vec3 pressed = powder * (.83 + .09 * abrasion - .12 * boot_pressure);
	vec3 crust = mix(powder, pressed, pressure);
	ALBEDO = mix(crust, grit_material.rgb, exposed) * COLOR.r;
	float compressed_dry = clamp(powder_material.a - .072 - .018 * boot_pressure, .79, .92);
	float base_roughness = mix(mix(powder_material.a, compressed_dry, pressure), grit_material.a, exposed);
	// Trace ice only on heavily compressed micro-patches, never a
	// trail-wide polished film. Moon and lanterns provide all visibility.
	float wet_film = pressure * smoothstep(.78, .97, abrasion) * .22;
	ROUGHNESS = mix(base_roughness, .63, wet_film);
	SPECULAR = .32;
	float nearby = 1. - smoothstep(12.,22.,length(VERTEX));
	if (nearby > .001) {
		vec2 s = (texture(snow_normal,snow_uv).rg*2.-1.)*.54;
		vec2 g = (texture(grit_normal,grit_uv).rg*2.-1.)*.42;
		vec2 xy = mix(s*(1.-.30*trodden),g,exposed) * (1. - wet_film*.34);
		vec3 grad = (VIEW_MATRIX*vec4(xy.x,0.,-xy.y,0.)).xyz;
		vec3 n = normalize(NORMAL);
		NORMAL = normalize(n + nearby*(grad - n*dot(grad,n)));
	}
}
