shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;
uniform sampler2D atlas : source_color, filter_nearest_mipmap;
uniform bool needles = false;
instance uniform bool fixed_frost = false;
instance uniform float forest_contact_strength : hint_range(0., 1.) = 0.0;
// Standalone close trees only. All far MultiMesh batches retain the authored
// normal, contact and emission path (default 0, no per-instance change).
instance uniform float near_light_response : hint_range(0., 1.) = 0.0;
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
	float distant = smoothstep(36.0, 76.0, length(pos.xz - CAMERA_POSITION_WORLD.xz));
	float root_contact = 1.0 - smoothstep(.55, 4.2, branch_height);
	float canopy_contact = distant * forest_contact_strength * mix(.25, .92, root_contact);
	AO = 1.0 - .34 * canopy_contact;
	AO_LIGHT_AFFECT = .14;
	ALBEDO *= 1.0 - .12 * canopy_contact;
	EMISSION = ALBEDO * .019 * (1.0 - .65 * canopy_contact);
	ROUGHNESS = .98;
	if (near_light_response > .001 && !fixed_frost) {
		float root_distance = length(CAMERA_POSITION_WORLD.xz - MODEL_MATRIX[3].xz);
		float response = near_light_response * (1.0 - smoothstep(18.0, 34.0, root_distance));
		if (response > .001) {
			// Bend the card normal gently towards the actual crown volume. No
			// new texture, no fake highlight, and solid bark keeps mesh normals.
			if (needles) {
				vec2 radial = pos.xz - MODEL_MATRIX[3].xz;
				float spread = length(radial);
				vec3 volume_normal = normalize(vec3(radial.x, max(.16, spread * .32), radial.y));
				vec3 facing = (VIEW_MATRIX * vec4(volume_normal, 0.0)).xyz;
				NORMAL = normalize(normalize(NORMAL) + facing * (.55 * response * smoothstep(.10,.62,spread)));
			}
			// Root/inner-crown contact occludes ambient only. Existing local
			// light shadows, frost, card alpha and source geometry are unchanged.
			AO *= 1.0 - .14 * response * root_contact * (needles ? .60 : 1.0);
			AO_LIGHT_AFFECT *= 1.0 - response;
			EMISSION *= 1.0 - .87 * response;
			// Near cards take their cold hue from the light. Snow only rests on
			// the crown shelves and separates the dark needles below.
			float snow_shelf = snow * response * smoothstep(.24,.74,lift);
			ALBEDO = mix(ALBEDO, ALBEDO * vec3(.93, .97, .96), snow_shelf);
			ROUGHNESS = mix(.98, needles ? mix(.91,.97,snow) : .90, response);
		}
	}
}
