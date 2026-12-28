shader_type spatial;

// Keep hand-authored color atlas and use its matching normal where possible.
// A few imported FBX islands have zero UV area; they get oriented metric
// grain instead of a single stretched texel or invalid tangent normal.
uniform sampler2D cabin_color : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D cabin_normal : hint_normal, filter_nearest_mipmap, repeat_enable;
uniform vec4 tint : source_color = vec4(1.);
uniform float rough = .9;
uniform float metal = 0.;
uniform float spec = .24;
uniform float depth : hint_range(0.0,0.5) = .26;
uniform vec2 grain_size = vec2(1.24,.47);
uniform bool recover_uv = true;
uniform bool metric_detail_only = false;
uniform bool weather_exposed = false;
varying vec3 cabin_p;
varying vec3 cabin_local_normal;
varying flat vec3 local_x_view;
varying flat vec3 local_y_view;
varying flat vec3 local_z_view;
varying vec3 cabin_world;

void vertex() {
	cabin_p = VERTEX * vec3(length(MODEL_MATRIX[0].xyz),length(MODEL_MATRIX[1].xyz),length(MODEL_MATRIX[2].xyz));
	cabin_world = (MODEL_MATRIX * vec4(VERTEX,1.)).xyz;
	cabin_local_normal = NORMAL;
	local_x_view = normalize(MODELVIEW_MATRIX[0].xyz);
	local_y_view = normalize(MODELVIEW_MATRIX[1].xyz);
	local_z_view = normalize(MODELVIEW_MATRIX[2].xyz);
}

void fragment() {
	vec3 base = texture(cabin_color, UV).rgb;
	vec3 dpdx = dFdx(VERTEX);
	vec3 dpdy = dFdy(VERTEX);
	vec2 dudx = dFdx(UV);
	vec2 dudy = dFdy(UV);
	float det = dudx.x * dudy.y - dudx.y * dudy.x;
	float quality = abs(det) / max(length(dudx) * length(dudy), 1.e-12);
	bool has_frame = abs(det) > 1.e-9 && quality > .001;
	float fade = 1. - smoothstep(4.,17.,length(VERTEX));
	vec3 axis = abs(normalize(cabin_local_normal));
	bool flat_face = axis.y > .75;
	bool side_face = !flat_face && axis.x > axis.z;
	// Taller wall grain stays along boards; eaves/roof favor a horizontal axis.
	vec2 projected = vec2(side_face ? cabin_p.z : cabin_p.x, flat_face ? cabin_p.z : cabin_p.y) * grain_size + vec2(.371,.617);
	if (!has_frame && recover_uv) {
		vec3 recovered = texture(cabin_color,projected).rgb;
		base *= .72 + clamp(dot(recovered,vec3(.24,.62,.14)),.0,.75)*1.28;
	}
	float damp = (1. - smoothstep(-.22,.63,cabin_world.y)) * .105;
	ALBEDO = base * tint.rgb * mix(vec3(1.),vec3(.77,.83,.89),damp);
	ROUGHNESS = clamp(rough + damp * .06,.84,.99);
	METALLIC = metal;
	SPECULAR = spec;
	if (weather_exposed) {
		// Pine reads by unbleached grain and cracks, not blue highlights. Use
		// the lighter crown of the photographed log separately from its wet foot.
		float grain = dot(base, vec3(.213,.715,.072));
		float dry_wood = smoothstep(.028,.22,grain);
		float waterline = 1.0 - smoothstep(.02,.53,cabin_world.y);
		vec3 silvered = mix(ALBEDO, vec3(dot(ALBEDO,vec3(.213,.715,.072))), .13 * dry_wood);
		ALBEDO = silvered * mix(1.04,1.19,dry_wood) * (1.0 - .09 * waterline);
		ROUGHNESS = clamp(rough + (.5-dry_wood)*.09 - .10*waterline*dry_wood, .73,.98);
		AO = mix(.91, 1.0, dry_wood);
		SPECULAR = mix(spec, .32, waterline * dry_wood);
	}
	vec3 n = normalize(NORMAL);
	if (has_frame && !metric_detail_only && fade>.01) {
		vec2 encoded = texture(cabin_normal, UV).rg * 2. - 1.;
		vec3 derivative = sign(det) * (dpdx * dudy.y - dpdy * dudx.y);
		vec3 tangent = derivative - n * dot(n, derivative);
		float t_len = length(tangent);
		if (t_len > 1.e-10) {
			vec3 t = tangent / t_len;
			vec3 toward_v = sign(det) * (dpdy * dudx.x - dpdx * dudy.x);
			vec3 b = normalize(cross(n, t));
			b *= dot(b, toward_v) < 0. ? 1. : -1.;
			NORMAL = normalize(n + fade * depth * (t * encoded.x + b * encoded.y));
		}
	} else if (fade>.01) {
		vec2 grit = texture(cabin_normal,projected).rg * 2. - 1.;
		// Keep projected X/Z independent on caps. Transform local axes
		// with the instance (including the rotated cabin), not VIEW alone.
		vec3 tv = side_face ? local_z_view : local_x_view;
		vec3 bv = flat_face ? local_z_view : local_y_view;
		vec3 perturbed = tv * grit.x - bv * grit.y;
		NORMAL = normalize(n + depth * fade * (perturbed - n * dot(n,perturbed)));
	}
}
