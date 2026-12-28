shader_type spatial;
render_mode diffuse_burley;

varying vec3 world_point;
uniform sampler2D powder_map : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D powder_relief : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D asphalt_map : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D asphalt_relief : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D near_asphalt_map : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D near_asphalt_relief : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D near_asphalt_ao : hint_default_white, repeat_enable, filter_linear_mipmap;
instance uniform float after_garage = 0.0;
instance uniform float bottle_dug = 0.0;

float grain(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}
float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 s = smoothstep(vec2(0.0), vec2(1.0), fract(p));
	return mix(mix(grain(i), grain(i+vec2(1,0)), s.x),
		mix(grain(i+vec2(0,1)), grain(i+vec2(1,1)), s.x), s.y);
}
float track(vec2 p, vec2 a, vec2 b, float w) {
	vec2 lane = b-a;
	vec2 offset = p-a;
	float along = clamp(dot(offset, lane)/dot(lane,lane),0.0,1.0);
	float d = length(offset - lane*along);
	float r = (value_noise(p*3.5)-0.5)*0.30;
	return 1.0 - smoothstep(w*0.62,w+r,d);
}

void vertex() {
	world_point = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
}
void fragment() {
	vec2 p = world_point.xz;
	float road = 0.0;
	float trail = 0.0;
	road = max(road,track(p,vec2(-4.200,90.100),vec2(11.000,90.100),1.450));
	road = max(road,track(p,vec2(11.000,90.100),vec2(27.400,90.100),1.450));
	// Single shared entrance, aligned with the real tunnel and the courtyard drive.
	road = max(road,track(p,vec2(5.,72.),vec2(5.,86.7),1.41));
	road = max(road,track(p,vec2(5.,86.7),vec2(6.6,89.),1.41));
	road = max(road,track(p,vec2(6.6,89.),vec2(9.1,90.1),1.41));
	// Separate actual garage-door aprons; the north one ends at the closed row.
	road = max(road,track(p,vec2(6.850,51.000),vec2(6.850,38.800),1.550));
	road = max(road,track(p,vec2(10.650,31.000),vec2(10.550,28.900),1.550));
	// Real east perimeter body is x34.10..34.90; loading lay-by ends inside it.
	road = max(road,track(p,vec2(32.350,27.200),vec2(32.100,25.100),1.325));
	road = max(road,track(p,vec2(32.100,25.100),vec2(30.550,24.750),1.325));
	road = max(road,track(p,vec2(30.550,24.750),vec2(28.200,24.890),1.325));
	trail = max(trail,track(p,vec2(16.600,26.540),vec2(16.470,25.500),0.825));
	trail = max(trail,track(p,vec2(16.470,25.500),vec2(14.700,25.400),0.825));
	trail = max(trail,track(p,vec2(14.700,25.400),vec2(13.000,24.300),0.825));
	trail = max(trail,track(p,vec2(13.000,24.300),vec2(8.600,21.100),0.825));
	trail = max(trail,track(p,vec2(8.600,21.100),vec2(8.250,18.300),0.825));
	trail = max(trail,track(p,vec2(8.250,18.300),vec2(5.000,14.400),0.825));
	trail = max(trail,track(p,vec2(5.000,14.400),vec2(2.500,10.000),0.825));
	// The same photographed asphalt/packed snow stretches exist before and after wake.
	float alley = 5.0+11.0*(smoothstep(89.0,95.0,p.y)+1.0-smoothstep(64.0,71.0,p.y));
	float broad = value_noise(p*0.22);
	float clump = value_noise(p*3.8);
	float crisp = grain(floor(p*24.0));
	float worn = (.48 + .20 * broad + .14 * clump);
	float ditches = road;
	// Packed snow is already there at wake-up; only atmospheric visibility changes.
	float fresh_trail = trail * smoothstep(11.0,12.7,p.y);
	vec2 powder_uv = p / 1.35;
	vec2 asphalt_uv = p / 1.32;
	vec4 powder_surface = texture(powder_map, powder_uv);
	vec4 asphalt_surface = texture(asphalt_map, asphalt_uv);
	float powder = dot(powder_surface.rgb, vec3(.24,.63,.13)) - .722;
	float asphalt = dot(asphalt_surface.rgb, vec3(.24,.63,.13)) - .169;
	// Actual photographed frosted asphalt is used close to the camera and
	// within the existing tyre lane only. The far scene and route stay intact.
	float close_paving = (1.0 - smoothstep(8.0,19.0,length(VERTEX))) * smoothstep(.16,.71,ditches);
	vec2 close_uv = p * .50;
	if (close_paving > .002) {
		vec4 scan = texture(near_asphalt_map, close_uv);
		asphalt = mix(asphalt, dot(scan.rgb, vec3(.24,.63,.13)) - .194, close_paving);
		asphalt_surface.a = mix(asphalt_surface.a, scan.a, close_paving);
		AO = mix(1.0, texture(near_asphalt_ao, close_uv).r, close_paving * .59);
	}
	vec3 base_snow = vec3(.748,.823,.94);
	vec3 snow = base_snow * (.93+.05*broad+.045*clump+.028*(crisp-.5)+.52*powder);
	vec3 flattened = vec3(.48,.53,.59) * (.77+.37*worn+.66*asphalt);
	vec3 frozen = snow * (0.66 + .13*worn);
	vec3 albedo = mix(snow,flattened,ditches*.93);
	// Two shallow ruts and staggered boot prints on the inhabited side.
	float axis = mix(18.55,16.,smoothstep(39.,59.,p.y));
	axis = mix(axis,alley,smoothstep(62.,65.,p.y));
	float lateral = p.x-axis+.085*(broad-.5);
	float tyres = 1.-smoothstep(.078,.18,abs(abs(lateral)-.83));
	float stride = floor(p.y/.61);
	vec2 boot = vec2(lateral+.27*sin(.59*stride)+.11*(mod(stride,2.)*2.-1.),mod(p.y,.61)-.305);
	float tread = 1.-smoothstep(.74,1.1,length(boot*vec2(15.,6.8)));
	float grime = smoothstep(.3,.69,clump+.07*crisp);
	// Damp, compact pockets in the ruts receive the same practical and
	// probe radiance as the buildings. After the garage the yard becomes a
	// snow path; there is no asphalt sheen under that weather layer.
	float damp_patch = smoothstep(.39,.74,value_noise(p*vec2(.86,.47)+vec2(.14,3.7))*.72 + grime*.28);
	float rut_wetness = ditches * (.34+.66*tyres) * damp_patch;
	albedo *= (1.-ditches*(tyres*.23*grime + tread*.22)) * (1.0 - rut_wetness*.17);
	float garage = (1.-smoothstep(13.8,14.9,p.x))*(1.-smoothstep(52.5,52.9,p.y))*smoothstep(28.,32.,p.y);
	float wall = 1.-smoothstep(.08,1.16,abs(p.x-14.0));
	albedo *= 1.-(1.-after_garage)*(.33*wall*smoothstep(23.,24.,p.y)*(1.-smoothstep(52.6,53.,p.y))+.085*garage*grime);
	albedo = mix(albedo, frozen, fresh_trail);
	float rink = step(19.05,p.x)*step(p.x,26.15)*step(82.66,p.y)*step(p.y,87.84);
	float scuffs = smoothstep(.88,1.,sin(length((p-vec2(18.,87.5))*vec2(.48,1.))*74.+clump));
	albedo = mix(albedo,vec3(.36,.51,.65)+.14*clump+.085*scuffs,rink);
	albedo *= 1.-.48*step(3.35,p.x)*step(p.x,6.65)*smoothstep(72.,75.,p.y)*(1.-smoothstep(81.,84.,p.y));
	// Snow was brushed away around the body, not cut with a circle.
	vec2 dig = p - vec2(15.3, 26.8);
	float ang = atan(dig.y,dig.x);
	float rim = length(dig*vec2(1.8,2.03)) + .107*sin(5.0*ang) + .064*cos(9.0*ang) + .10*(clump-.5);
	float crushed = (1.0-smoothstep(.57,1.08,rim))*bottle_dug;
	vec2 axis_bottle = vec2(-.352,.936);
	vec2 coords = vec2(dot(dig,vec2(axis_bottle.y,-axis_bottle.x)), dot(dig,axis_bottle));
	float contact = (1.0-smoothstep(.39,1.08,length((coords-vec2(0.0,.036))*vec2(14.0,6.1))))*bottle_dug;
	albedo *= (1.0-crushed*(.12+.13*clump))*(1.0-.29*contact);
	ALBEDO = mix(base_snow*(1.0+.52*powder),albedo,smoothstep(11.0,12.35,p.y));
	float near_detail = 1.0-smoothstep(9.0,22.0,length(VERTEX));
	if (near_detail > .002) {
		vec2 snow_slope = texture(powder_relief, powder_uv).rg * 2.0 - 1.0;
		vec2 paved_slope = texture(asphalt_relief, asphalt_uv).rg * 2.0 - 1.0;
		if (close_paving > .002) {
			paved_slope = mix(paved_slope, texture(near_asphalt_relief, close_uv).rg * 2.0 - 1.0, close_paving);
		}
		vec2 slope = mix(snow_slope*.34,paved_slope*.30,ditches*.87) * (1.0-rut_wetness*.76);
		vec3 view_slope = (VIEW_MATRIX * vec4(slope.x,0.0,-slope.y,0.0)).xyz;
		vec3 n = normalize(NORMAL);
		NORMAL = normalize(n + near_detail * (view_slope - n*dot(n,view_slope)));
	}
	float dry = mix(powder_surface.a, asphalt_surface.a, ditches);
	dry = mix(dry, .76, max(fresh_trail,crushed*.82));
	float wet_roughness = mix(.16, .40, close_paving);
	ROUGHNESS = mix(mix(dry,wet_roughness,sqrt(rut_wetness)), .41+.11*scuffs, rink);
	SPECULAR = mix(.33,.49,max(rut_wetness,rink*.62)) - .08 * close_paving * rut_wetness;
	METALLIC = 0.0;
}
