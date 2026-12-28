shader_type spatial;
render_mode diffuse_burley;

varying vec3 world_point;
uniform sampler2D powder_map : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D powder_relief : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D grit_map : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D grit_relief : hint_normal, repeat_enable, filter_linear_mipmap;

float hash2(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = smoothstep(vec2(0.0),vec2(1.0),fract(p));
	return mix(mix(hash2(i),hash2(i+vec2(1,0)),f.x),
		mix(hash2(i+vec2(0,1)),hash2(i+vec2(1,1)),f.x),f.y);
}

float lane_center(float z) {
	if (z>5.0) { return mix(-.52,1.0,smoothstep(5.0,11.0,z)); }
	if (z>-4.9) { return mix(.86,-.52,smoothstep(-4.9,5.0,z)); }
	return mix(.15,.86,smoothstep(-11.3,-4.9,z));
}

void vertex() {
	world_point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world_point.xz;
	float broad = noise2(p*.22);
	float crust = noise2(p*3.6);
	float grit = hash2(floor(p*22.0));
	float seam = 1.0-smoothstep(8.8,11.0,p.y);
	float spread = mix(1.15,.69,smoothstep(-10.4,5.7,p.y));
	float edge = p.x-lane_center(p.y);
	float track = (1.0-smoothstep(spread*.48,spread+.25*(broad-.5),abs(edge)))
		* smoothstep(-12.1,-9.4,p.y) * seam;
	float step_id = floor(p.y/.69);
	float stride = mod(p.y,.69)-.36;
	float foot_x = edge-.23*(mod(step_id,2.0)*2.0-1.0)-.087*sin(step_id*.81);
	float odd_boot = hash2(vec2(step_id,11.0));
	vec2 toe = vec2(foot_x*mix(9.8,7.7,odd_boot), stride*mix(6.1,4.7,odd_boot));
	toe.x += toe.y*mix(-.27,.19,odd_boot);
	float print_shape = 1.0-smoothstep(.73,1.08,length(toe));
	float heel = (1.0-smoothstep(.43,.79,length(vec2(toe.x*1.18,toe.y+1.06))))*.73;
	print_shape = max(print_shape,heel);
	float breaks = smoothstep(.10,.46,hash2(vec2(step_id,3.0)));
	float shoulders = smoothstep(2.0,6.7,abs(edge)) * seam;
	vec2 powder_uv = p / 1.35;
	vec2 grit_uv = p / vec2(1.10,.55);
	vec4 powder_surface = texture(powder_map, powder_uv);
	vec4 grit_surface = texture(grit_map, grit_uv);
	float powder_detail = dot(powder_surface.rgb, vec3(.24,.63,.13)) - .722;
	float grit_detail = dot(grit_surface.rgb, vec3(.24,.63,.13)) - .208;
	vec3 snow = vec3(.748,.823,.94) * (1.0 + .52*powder_detail
		+ seam*(.16*(broad-.5)+.074*(crust-.5)+.033*(grit-.5)));
	vec3 packed = vec3(.50,.57,.66) * (.96+.10*crust+.56*grit_detail);
	vec3 albedo = mix(snow,packed,track*(.35+.17*broad));
	albedo *= 1.0 - print_shape*breaks*track*(.20+.18*odd_boot);
	albedo *= 1.0 - shoulders*.12*smoothstep(.39,.79,broad*.8+.2*crust);
	ALBEDO = albedo;
	float near_detail = 1.0-smoothstep(9.0,22.0,length(VERTEX));
	if (near_detail > .002) {
		vec2 snow_slope = texture(powder_relief, powder_uv).rg * 2.0 - 1.0;
		vec2 grit_slope = texture(grit_relief, grit_uv).rg * 2.0 - 1.0;
		vec2 slope = mix(snow_slope*.34,grit_slope*.29,track);
		vec3 view_slope = (VIEW_MATRIX * vec4(slope.x,0.0,-slope.y,0.0)).xyz;
		vec3 n = normalize(NORMAL);
		NORMAL = normalize(n + near_detail * (view_slope - n*dot(n,view_slope)));
	}
	// Packed frost in the foot tracks, no lacquer over the pine litter.
	ROUGHNESS = mix(powder_surface.a, grit_surface.a, track*.78);
	SPECULAR = mix(.31,.38,track);
	METALLIC = 0.0;
	// A little snow bounce under the open sky, fading into the closed stands.
	float clearing_bounce = (1.0-smoothstep(2.6,8.0,abs(edge)))
		* smoothstep(-19.0,-12.0,p.y) * (1.0-smoothstep(-9.0,-2.0,p.y));
	EMISSION = vec3(.004,.007,.011) * clearing_bounce;
}
