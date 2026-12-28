shader_type spatial;

// Keep the artist's base atlas. The secondary frost and patina are local
// material layers, not new overlay geometry or fake lamps in the yard.
uniform sampler2D source_atlas : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D relief_map : hint_normal, filter_linear_mipmap, repeat_enable;
// Matched UV-space ORM for the original atlas; other yard families keep
// their existing registered triplanar or authored roughness paths.
uniform sampler2D source_orm : filter_nearest_mipmap, repeat_enable;
uniform float source_orm_strength : hint_range(0.0, 1.0) = 0.0;
uniform sampler2D registered_color : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D registered_data : filter_linear_mipmap, repeat_enable;
uniform float registered_grain = 0.;
uniform bool packed_g_roughness = false;
uniform vec4 tint : source_color = vec4(1.0);
uniform float relief_strength = .18;
uniform float finish_roughness = .92;
uniform float frost_amount = .0;
uniform float metallic_amount = .0;
uniform float sky_bounce = .12;
uniform bool is_iron = false;
uniform float ground_level = -.2;
uniform float stone_contact = 0.;
uniform float footing_wetness : hint_range(0.0, 1.0) = 0.;
uniform float metric_grain = 0.;
uniform float canopy_shadow = 0.;
// Distant fence batches and all uninvolved props maintain their current look.
uniform bool near_physical_finish = false;
varying vec3 world_axis;
varying vec3 finish_point;
varying float up;

void vertex() {
	finish_point = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
	world_axis = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	up = world_axis.y;
}

float broad_grain(vec2 p) {
	return sin(p.x*.74 + p.y*.18)*.29 + cos(p.x*.37 - p.y*1.69)*.21 + sin(p.x*1.8 - p.y*.97)*.16;
}

void fragment() {
	vec3 atlas = texture(source_atlas, UV).rgb * tint.rgb;
	float cloud = broad_grain(finish_point.xz * 17.0) + broad_grain(finish_point.xy * 8.0) * .28;
	float frost = smoothstep(.18,.56,cloud) * smoothstep(.32,.94,up) * frost_amount;
	vec3 old_surface = atlas * (1.0 + cloud * (is_iron ? .10 : .14));
	vec3 triplanar = pow(abs(world_axis),vec3(5.));
	triplanar /= max(.001,dot(triplanar,vec3(1.)));
	float paired_matte = finish_roughness;
	float close = 1.-smoothstep(8.,20.,length(VERTEX));
	float physical = near_physical_finish ? close : 0.0;
	if (source_orm_strength > .001 && registered_grain <= .001) {
		vec2 data = texture(source_orm, UV).rg;
		paired_matte = mix(paired_matte, clamp(.08 + .92 * data.g, .80, .99), source_orm_strength);
		AO = mix(1.0, data.r, source_orm_strength);
	}
	if (registered_grain>.001) {
		// Leave the original perimeter atlas as a small context layer,
		// but opt the entire fence family in to the same photographed
		// body color, corresponding roughness and world-oriented relief.
		vec2 st_x=finish_point.zy*metric_grain;
		vec2 st_y=finish_point.xz*metric_grain;
		vec2 st_z=finish_point.xy*metric_grain;
		vec4 detail=texture(registered_color,st_x)*triplanar.x
			+texture(registered_color,st_y)*triplanar.y
			+texture(registered_color,st_z)*triplanar.z;
		float luma=dot(detail.rgb,vec3(.2126,.7152,.0722));
		// Exposed stone is pale but not plaster-white. Preserve older iron
		// paint islands, while actual wear comes from the iron scan itself.
		vec3 scan=is_iron ? detail.rgb*vec3(1.2,1.18,1.15) : mix(detail.rgb,vec3(luma),.51)*vec3(1.51,1.50,1.48);
		old_surface=mix(old_surface,scan,registered_grain);
		if (is_iron) {
			float iron_variation=clamp(luma-.043,-.025,.025);
			old_surface+=vec3(.60,.53,.50)*iron_variation;
			paired_matte=clamp(detail.a,.76,.96);
		} else if (packed_g_roughness) {
			vec2 data=texture(registered_data,st_x).rg*triplanar.x
				+texture(registered_data,st_y).rg*triplanar.y
				+texture(registered_data,st_z).rg*triplanar.z;
			paired_matte=clamp(data.g,.81,.97);
			AO=mix(1.0, data.r, .63 * physical);
		}
	}
	vec3 fog_lift = is_iron ? vec3(.021,.025,.03) : vec3(.045,.055,.067);
	if (is_iron) {
		old_surface = mix(old_surface, vec3(.15,.075,.050), smoothstep(.37,.67,cloud) * .12);
	}
	// Stone physically darker at damp snow contact, lighter on the dry
	// exposed bevels. Roofed wells also retain believable self-occlusion.
	float contact = (1.-smoothstep(.02,.42,finish_point.y-ground_level)) * stone_contact;
	float shade = (1.-smoothstep(-.42,.91,up)) * canopy_shadow;
	old_surface *= vec3(1.-contact*.99,1.-contact*.87,1.-contact*.69)*(1.-shade);
	// Near masonry reflects the scene, not a boosted post-grade pigment.
	old_surface *= mix(1.0, is_iron ? .95 : .85, physical);
	ALBEDO = mix(old_surface, mix(vec3(.65,.73,.84),vec3(.67,.70,.73),physical), frost);
	// Only the capillary zone at the stone/snow interface can get a wet
	// dielectric lobe. The printed atlas does not control physical wetness;
	// frost explicitly covers the film and restores its matte response.
	float film = footing_wetness * (1. - smoothstep(.045,.41,finish_point.y-ground_level));
	film *= (is_iron ? 0.0 : 1.0 - smoothstep(.035,.13,frost));
	float wet_roughness = mix(registered_grain>.001 ? .51 : .48, .64, physical);
	ROUGHNESS = mix(mix(paired_matte,wet_roughness,film), .98, frost);
	SPECULAR = is_iron ? .28 : .18;
	METALLIC = metallic_amount * (1.0 - frost);
	if (relief_strength > .001 && metric_grain > 0. && close > .005) {
		vec3 w = triplanar;
		vec2 u = (texture(relief_map,finish_point.zy*metric_grain).rg*2.-1.)*vec2(1.,-1.);
		vec2 v = (texture(relief_map,finish_point.xz*metric_grain).rg*2.-1.)*vec2(1.,-1.);
		vec2 q = (texture(relief_map,finish_point.xy*metric_grain).rg*2.-1.)*vec2(1.,-1.);
		vec3 grain = vec3(0.,u.y,u.x)*w.x+vec3(v.x,0.,v.y)*w.y+vec3(q.x,q.y,0.)*w.z;
		vec3 d = (VIEW_MATRIX * vec4(grain,0.)).xyz;
		vec3 n = normalize(NORMAL);
		NORMAL = normalize(n+(d-n*dot(n,d))*relief_strength*close*(1.-frost*.65)*(1.-film*.27));
	} else if (relief_strength > .001 && metric_grain <= 0.) {
		NORMAL_MAP = texture(relief_map, UV).rgb;
		NORMAL_MAP_DEPTH = relief_strength * (1.0 - frost*.65) * (1.0 - film*.27);
	}
	// Low, cool fill only in the material. Lights and the phase grade are intact.
	EMISSION = sky_bounce * (ALBEDO * .47 + fog_lift)
		* mix(.75,1.0,smoothstep(-.3,1.0,up)) * (1.0 - .95 * physical);
}
