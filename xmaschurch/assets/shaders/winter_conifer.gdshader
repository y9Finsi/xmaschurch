shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;
uniform sampler2D atlas : source_color, filter_nearest_mipmap;
uniform bool needles = false;
instance uniform bool fixed_frost = false;
varying vec3 pos;
varying float light_side;
varying float variation;
varying float branch_height;
float grain(vec3 p) {
	vec3 q = fract(p * vec3(.1031,.1030,.0973));
	q += dot(q,q.yzx+33.33);
	return fract((q.x+q.y)*q.z);
}
void vertex() {
	pos = (MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	branch_height = pos.y - MODEL_MATRIX[3].y;
	variation = grain(floor(MODEL_MATRIX[3].xyz*10.));
	light_side = (MODEL_NORMAL_MATRIX*NORMAL).y;
	// For the moving fir, evaluate the frost mask in its standing frame.
	if (fixed_frost) {
		vec3 scale = vec3(length(MODEL_MATRIX[0].xyz),length(MODEL_MATRIX[1].xyz),length(MODEL_MATRIX[2].xyz));
		pos = VERTEX * scale;
		branch_height = pos.y;
		light_side = NORMAL.y / scale.y;
	}
}
void fragment() {
	vec4 ink = texture(atlas,UV);
	if (needles && ink.a < .38) discard;
	// The branch atlas is double-sided. Snow collects in broken shelves
	// tied to the branch, with fine coverage driven by the painted needles.
	float value = dot(ink.rgb,vec3(.28,.60,.12));
	float grit = grain(floor(pos*21.));
	// Disappear the ice grains once a pixel covers multiple needles.
	// Do not change the alpha cutoff or thin out the silhouette.
	grit = mix(grit,.5,smoothstep(.34,.95,length(fwidth(pos))*21.0));
	float pocket = grain(floor(pos*vec3(1.9,4.1,1.9)));
	float height = smoothstep(-.1,3.8,branch_height);
	float uplift = max(0.0,light_side);
	// Preserve the painted needle card from below while favoring the
	// upward-facing ledges that would actually carry snow.
	float lift = needles ? mix(abs(light_side), uplift, .30) : uplift;
	float cover = .43*lift + .29*pocket + .11*grit + .10*variation;
	cover += needles ? .29*clamp(value*10.,0.,1.) : .045;
	float snow = smoothstep(.66,.88,cover)*(needles ? .66 : .19);
	vec3 spruce = mix(ink.rgb,vec3(value),.24)*vec3(.67,.76,.65);
	vec3 bark = mix(ink.rgb,vec3(value),.38)*vec3(.77,.73,.68);
	vec3 base = needles ? spruce : bark;
	// Frost picks up its hue from the moon and lamps rather than a
	// saturated blue pigment baked into every tree.
	vec3 frost = vec3(.57,.586,.59)*(.82+.18*grit);
	ALBEDO = mix(base,frost,snow) * mix(.57,1.,height) * mix(.76,1.12,variation);
	EMISSION = ALBEDO*.019;
	ROUGHNESS = .98;
}
