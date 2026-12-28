shader_type spatial;
render_mode cull_disabled;
// CC0 photogrammetric detail and its registered OpenGL relief. One set of
// world-metre UVs for pigment, roughness (linear alpha) and relief; route
// UV/UV2 remain authored data.
uniform sampler2D snow_color : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D grit_color : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D snow_normal : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D grit_normal : hint_normal, repeat_enable, filter_linear_mipmap;
// Authorised photographed rock used only through the snowy gate threshold.
uniform sampler2D sill_color : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D sill_normal : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D sill_arm : repeat_enable, filter_linear_mipmap;
uniform vec4 yard_powder : source_color = vec4(.90,.94,.985,1.0);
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
// A sole (toe and heel), not regularly spaced dark oval stamps. Positions
// and missing steps depend on station only, not the camera or elapsed time.
float footprints(float along, float across, float grit, float seed) {
	float steps = along/.71 + .21 * sin(along*.33 + seed);
	float cell = floor(steps), side = mod(cell,2.0)-.5;
	float center = .092*sin(along*.52 + seed) + .36*side + .065*(hash(vec2(cell,seed))-.5);
	vec2 p = vec2(across-center,(fract(steps)-.5)*.71);
	p.x += p.y*(.20*side + .092*sin(cell + seed));
	float toe = length((p-vec2(0.,-.050))/vec2(.058,.096));
	float heel = length((p-vec2(0.,.079))/vec2(.047,.051));
	float print = 1.0-smoothstep(.57,1.13,min(toe,heel)+.18*(grit-.5));
	float weather = smoothstep(.19,.62,noise2(vec2(along*.145,seed))) * smoothstep(.18,.48,hash(vec2(cell+.75,seed)));
	return print * weather;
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
	float foot_near = 1.0 - smoothstep(5.5,12.0,length(VERTEX));
	float boot_pressure = 0.0;
	if (foot_near > .001 && pressure > .01) {
		float main_step = footprints(UV.y, UV.x, grit, 13.7);
		float cross_step = 0.0;
		if (UV.y > 48.0 && UV.y < 64.0) {
			float side_lane = abs(UV.y-51.0) < abs(UV.y-61.0) ? UV.y-51.0 : UV.y-61.0;
			cross_step = footprints(UV.x, side_lane, grit, 27.1) * smoothstep(.65,1.8,abs(UV.x));
		}
		boot_pressure = max(main_step,cross_step*.74) * pressure * foot_near;
	}
	vec2 snow_uv = world.xz / 1.35;
	vec2 grit_uv = world.xz / vec2(1.10,.55);
	vec4 powder_material = texture(snow_color, snow_uv);
	vec4 grit_material = texture(grit_color, grit_uv);
	vec3 powder = powder_material.rgb * (.97 + .06 * chalk);
	// The first two metres overlap the parish material. Match its colour,
	// photo orientation, metric period and response here rather than drawing
	// a second decal on the mesh intersection. Unrelated distant banks stay intact.
	float mouth = (1.0-smoothstep(3.0,10.5,UV2.y)) * (1.0-smoothstep(5.,9.,abs(UV.x)));
	float powder_luma = dot(powder_material.rgb, vec3(.24,.63,.13));
	powder = mix(powder, yard_powder.rgb*(1.0+.62*(powder_luma-.722)), mouth);
	// Only thin, worn patches expose grit: the rest is compressed snow,
	// not a brown soil road painted across the whole switchback.
	float exposed = pressure * mix(.018, .17, smoothstep(.53, .87, chalk * .57 + grit * .43)) + .055 * boot_pressure;
	vec3 pressed = powder * (.83 + .09 * abrasion - .12 * boot_pressure);
	vec3 crust = mix(powder, pressed, pressure);
	// Green packs distance contact from the actual conifer placements. Keep
	// the path and the ordinary near shadows exactly as authored.
	float far_contact = smoothstep(34.0, 76.0, length(VERTEX)) * (1.0 - pressure);
	float ground_contact = mix(COLOR.r, min(COLOR.r, COLOR.g), far_contact);
	ALBEDO = mix(crust, grit_material.rgb, exposed) * ground_contact;
	// Only the ground walked through the iron gate reveals a few edges
	// of an old stone sill: pressure clears the crowns; shallow joints
	// and the windward shoulder keep powder. Nothing is spawned or raised.
	float stone_weight = 0.0;
	float gate_region = (1.0-smoothstep(1.33,1.64,abs(UV.x))) * (1.0-smoothstep(1.0,2.4,abs(UV.y-36.5))) * (1.0-smoothstep(7.,15.,length(VERTEX)));
	vec2 stone_uv = world.xz*.5;
	if (gate_region > .001) {
		float row = floor((UV.y-35.3)/.55);
		vec2 tile = fract(vec2(UV.x/.86 + .47*mod(row,2.0), (UV.y-35.3)/.55));
		vec2 border = min(tile,1.0-tile)*vec2(.86,.55);
		float crown = smoothstep(.018,.064,min(border.x,border.y));
		float blanket = noise2(world.xz*.96)*.61 + chalk*.39;
		stone_weight = gate_region * crown * pressure * smoothstep(.30,.70,blanket + .17*boot_pressure) * .68;
	}
	float compressed_dry = clamp(powder_material.a - .072 - .018 * boot_pressure, .79, .92);
	float base_roughness = mix(mix(powder_material.a, compressed_dry, pressure), grit_material.a, exposed);
	// Trace ice only on heavily compressed micro-patches, never a
	// trail-wide polished film. Moon and lanterns provide all visibility.
	float wet_film = pressure * smoothstep(.78, .97, abrasion) * .22;
	ROUGHNESS = mix(base_roughness, .63, wet_film);
	SPECULAR = .32;
	if (mouth > .001) {
		float yard_rough = clamp(mix(.96-(powder_luma-.722)*.17, powder_material.a,.83),.86,.99);
		ROUGHNESS = mix(ROUGHNESS,yard_rough,mouth*(1.0-pressure));
	}
	vec2 stone_slope = vec2(0.0);
	if (stone_weight > .001) {
		vec3 mineral = texture(sill_color,stone_uv).rgb;
		vec2 data = texture(sill_arm,stone_uv).rg;
		ALBEDO = mix(ALBEDO, mineral * vec3(.78,.80,.83) * ground_contact,stone_weight);
		ROUGHNESS = mix(ROUGHNESS,clamp(data.g,.78,.96),stone_weight);
		AO = mix(1.0,data.r,.60*stone_weight);
		stone_slope = (texture(sill_normal,stone_uv).rg*2.0-1.0)*.32;
	}
	float nearby = 1. - smoothstep(12.,22.,length(VERTEX));
	if (nearby > .001) {
		vec2 s = (texture(snow_normal,snow_uv).rg*2.-1.)*.54;
		vec2 g = (texture(grit_normal,grit_uv).rg*2.-1.)*.42;
		vec2 xy = mix(s*(1.-.30*trodden),g,exposed) * (1. - wet_film*.34);
		xy = mix(xy, stone_slope,stone_weight);
		xy *= mix(1.0,.46/.54,mouth);
		vec3 grad = (VIEW_MATRIX*vec4(xy.x,0.,-xy.y,0.)).xyz;
		vec3 n = normalize(NORMAL);
		NORMAL = normalize(n + nearby*(grad - n*dot(grad,n)));
	}
}
