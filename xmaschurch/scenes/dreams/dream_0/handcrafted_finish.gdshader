shader_type spatial;

// Local metric triplanar maps for authored architecture and props. Projected
// albedo/relief use matching axes; the original palette and silhouettes stay.
uniform sampler2D finish_tex : source_color, repeat_enable, filter_nearest_mipmap;
uniform sampler2D relief_tex : hint_normal, repeat_enable, filter_linear_mipmap;
uniform vec4 base_tone : source_color = vec4(1.0);
uniform vec2 tiling = vec2(1.7,1.7);
uniform float grain : hint_range(0.0, 1.0) = .26;
uniform float relief : hint_range(0.0, 0.5) = .12;
uniform float matte : hint_range(0.0, 1.0) = .88;
uniform float metal : hint_range(0.0, 1.0) = 0.0;
uniform float spec : hint_range(0.0, 1.0) = .24;
uniform bool long_grain = false;
uniform bool painted_wall = false;
uniform bool use_instance_tint = false;
// Fitted, optional wear: no blanket roughness or tint change elsewhere.
uniform vec2 edge_half = vec2(0.0);
uniform bool lower_cement = false;
uniform bool cabinet_grime = false;

varying vec3 p;
varying vec3 world_p;
varying vec3 local_norm;
varying flat vec3 ax;
varying flat vec3 ay;
varying flat vec3 az;

void vertex() {
	world_p = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
	p = VERTEX * vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	local_norm = NORMAL;
	ax = normalize(MODELVIEW_MATRIX[0].xyz);
	ay = normalize(MODELVIEW_MATRIX[1].xyz);
	az = normalize(MODELVIEW_MATRIX[2].xyz);
	if (long_grain) {
		p = p.yxz;
		local_norm = local_norm.yxz;
		vec3 temp = ax;
		ax = ay;
		ay = temp;
	}
}
vec2 surface_slope(vec2 uv) {
	return (texture(relief_tex, uv).rg - .5) * vec2(2.0,-2.0);
}
void fragment() {
	vec3 w = pow(abs(normalize(local_norm)),vec3(5.0));
	w /= max(dot(w,vec3(1.0)),.0001);
	vec2 u = p.zy*tiling+vec2(.17,.61);
	vec2 v = p.xz*tiling+vec2(.59,.24);
	vec2 t = p.xy*tiling;
	vec3 detail = (texture(finish_tex,u).rgb*w.x + texture(finish_tex,v).rgb*w.y + texture(finish_tex,t).rgb*w.z);
	float luma = dot(detail,vec3(.299,.587,.114));
	// Local contrast from the texture without importing the original wash.
	float medium = mix(.74,1.22,smoothstep(.035,.52,luma));
	float stains = 1.0;
	if (painted_wall) {
		// Blotchy rubbed paint at foot level, continuous across adjoining blocks.
		vec2 wall_uv = vec2(world_p.x + world_p.z,world_p.y);
		float foot_wear = (1.0 - smoothstep(.10,.96,world_p.y));
		float freckles = texture(finish_tex,wall_uv*vec2(.58,1.25)).r;
		stains -= foot_wear*(.05+.20*smoothstep(.17,.64,freckles));
	}
	vec3 hue = base_tone.rgb;
	if (edge_half.x > 0.0) {
		vec2 rim = edge_half - abs(p.xy);
		float exposed = 1.0 - smoothstep(.008,.061,min(rim.x, rim.y*1.25));
		float nick = texture(finish_tex,world_p.xy*vec2(5.6,6.2)).r;
		float old_edge = exposed*smoothstep(.075,.37,nick);
		hue = mix(hue,hue*vec3(1.28,1.11,.81),old_edge*.78);
		stains -= .13*(1.0-smoothstep(-.78,-.38,p.y))*medium;
	}
	if (lower_cement) {
		float dirt = (1.0-smoothstep(.14,.52,world_p.y))*smoothstep(.08,.39,texture(finish_tex,world_p.xz*1.4).r);
		stains -= .23*dirt;
	}
	if (cabinet_grime) {
		vec2 recess = (p.xy-vec2(.018,.10))*vec2(6.1,9.6);
		float hands = 1.0-smoothstep(.25,1.32,length(recess));
		stains -= .22*hands*(.55+detail.r) + .07*(1.0-smoothstep(-.25,-.19,p.y));
	}
	ALBEDO = hue * (use_instance_tint ? COLOR.rgb : vec3(1.0)) * mix(1.0,medium,grain) * stains;
	vec2 sx = surface_slope(u);
	vec2 sy = surface_slope(v);
	vec2 sz = surface_slope(t);
	vec3 bump = w.x*(az*sx.x+ay*sx.y) + w.y*(ax*sy.x+az*sy.y) + w.z*(ax*sz.x+ay*sz.y);
	vec3 n = normalize(NORMAL);
	NORMAL = normalize(n + (bump-n*dot(n,bump))*relief);
	ROUGHNESS = clamp(matte + (.5-luma)*.07,.22,.99);
	METALLIC = metal;
	SPECULAR = spec;
}
