shader_type spatial;

// Keep the locally authored embroidery motif. Material variation is now wool
// pile aligned to the 2.14 x 12.86 m rug instead of mirrored plastic stripes.
uniform sampler2D pile_normal : hint_normal, repeat_enable, filter_linear_mipmap;

float wool_hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * .1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float wool_cloud(vec2 p) {
	vec2 seed = floor(p);
	vec2 f = fract(p);
	f = f*f*(3.0-2.0*f);
	return mix(mix(wool_hash(seed),wool_hash(seed+vec2(1.0,0.0)),f.x),
		mix(wool_hash(seed+vec2(0.0,1.0)),wool_hash(seed+vec2(1.0)),f.x),f.y);
}

void fragment() {
	vec2 p = vec2(abs(UV.x-0.5)*2.14, UV.y*12.86);
	float edge = min(1.07-p.x,min(p.y,12.86-p.y));
	float border = abs(edge-0.145);
	float braid = abs(border - 0.053*abs(sin(p.y*19.0+p.x*15.0)));
	float y = abs(mod(p.y+0.07,1.44)-0.72);
	float star = min(max(p.x,y), (p.x+y)*0.707);
	float diamond = p.x+y;
	float filigree = min(abs(diamond-0.61),abs(star-0.24));
	float cross = min(max(p.x-0.043,y-0.19),max(p.x-0.14,y-0.04));
	float line = min(abs(border-0.087), min(braid, min(cross,filigree)));
	float gold = 1.0-smoothstep(0.01,0.014+min(0.03,fwidth(line)),line);
	vec2 fabric = UV * vec2(2.14, 12.86);
	float center_wear = 1.0 - smoothstep(0.13,0.58,p.x);
	float dye = wool_cloud(fabric*vec2(4.1, 2.24));
	// One end receives most foot traffic. Edging loses pile and dye in
	// patches; keep the embroidered pattern and the long axial view.
	float entry = 1.0 - smoothstep(0.0,1.65,p.y);
	float hem = (1.0 - smoothstep(.018,.19,edge)) * entry;
	float wear = clamp(center_wear * smoothstep(.28,.78,dye) + hem*(.42+.31*dye),0.0,1.0);
	float tread = wool_cloud(fabric*vec2(19.0,10.0));
	vec3 wool = mix(vec3(0.095,0.007,0.018),vec3(0.269,0.016,0.029), smoothstep(0.18,0.27,edge));
	wool *= 0.88 + 0.23*dye + 0.07*tread;
	wool = mix(wool,vec3(0.187,0.039,0.038),wear*0.36);
	vec3 threads = mix(vec3(0.47,0.237,0.073),vec3(0.68,0.374,0.13),dye);
	threads *= 1.0 - hem*(.16+.14*(1.0-dye));
	ALBEDO = mix(wool, threads, gold);
	ROUGHNESS = 0.98 - 0.095*wear - gold*0.075;
	SPECULAR = 0.16;
	NORMAL_MAP = texture(pile_normal, fabric*vec2(5.3, 6.1)).rgb;
	NORMAL_MAP_DEPTH = mix(0.29,0.17,wear);
}
