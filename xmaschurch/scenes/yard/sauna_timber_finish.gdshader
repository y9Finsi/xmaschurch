shader_type spatial;

// The authored cabin shell has shared box topology instead of hand-unwrapped UVs.
// Object metres keep boards the same width; two passes show dry/oily variation
// without actual displaced vertices or a specular plastic sheen.
uniform sampler2D timber : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D timber_relief : hint_normal, filter_nearest_mipmap, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0);
uniform vec2 scale_m = vec2(.67,.77);
uniform float depth : hint_range(0.,.5) = .20;
uniform float rough : hint_range(0.,1.) = .89;
uniform float near_floor : hint_range(0.,1.) = .1;
uniform bool grain_y = false;
uniform bool bath_floor = false;
uniform bool use_part_tint = false;
// Only the log shell uses the shared cabin origin. Furniture and floorboards
// retain their old object-relative designer grain and damp patches.
uniform bool join_log_courses = false;
instance uniform vec3 sauna_shell_origin = vec3(0.0);
varying vec3 p;
varying vec3 n_local;
varying flat vec3 x_basis;
varying flat vec3 y_basis;
varying flat vec3 z_basis;
varying float room_y;

void vertex() {
	p = VERTEX * vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	n_local = NORMAL;
	x_basis = normalize(MODELVIEW_MATRIX[0].xyz);
	y_basis = normalize(MODELVIEW_MATRIX[1].xyz);
	z_basis = normalize(MODELVIEW_MATRIX[2].xyz);
	room_y = (MODEL_MATRIX * vec4(VERTEX,1.)).y - MODEL_MATRIX[3].y;
	if (join_log_courses) {
		p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - sauna_shell_origin;
		p.y -= 1.38; // Match the standard wall's original vertical origin.
		room_y = p.y;
		n_local = MODEL_NORMAL_MATRIX * NORMAL;
		x_basis = VIEW_MATRIX[0].xyz;
		y_basis = VIEW_MATRIX[1].xyz;
		z_basis = VIEW_MATRIX[2].xyz;
	}
}

vec2 texels(vec2 uv) {
	return (floor(uv*256.0)+.5)/256.0;
}
vec3 color_at(vec2 uv) {
	return textureGrad(timber,texels(uv),dFdx(uv),dFdy(uv)).rgb;
}
vec2 relief_at(vec2 uv) {
	vec2 slope=textureGrad(timber_relief,texels(uv),dFdx(uv),dFdy(uv)).rg*2.-1.;
	return vec2(slope.x,-slope.y);
}

void fragment() {
	vec3 weight = pow(abs(n_local),vec3(7.));
	weight /= max(dot(weight,vec3(1.)),.001);
	vec2 u = (grain_y ? p.zy : p.yz) * scale_m;
	vec2 v = p.xz*scale_m + vec2(.37,.19);
	vec2 w = p.xy*scale_m + vec2(.18, join_log_courses ? 0.0 : .47);
	vec2 a=relief_at(u);
	vec2 b=relief_at(v);
	vec2 c=relief_at(w);
	vec3 grain = weight.x * (grain_y ? z_basis*a.x+y_basis*a.y : y_basis*a.x+z_basis*a.y)
		+ weight.y * (x_basis*b.x+z_basis*b.y)
		+ weight.z * (x_basis*c.x+y_basis*c.y);
	vec3 n = normalize(NORMAL);
	NORMAL = normalize(n + depth*(grain-n*dot(n,grain)));
	float band = (1.-smoothstep(-1.24,-.62,room_y));
	float damp = band * near_floor * (.62+.38*color_at(v*.51).r);
	if (bath_floor) {
		vec2 approach = (p.xz-vec2(.23,-.55))*vec2(.98,.53);
		float wet_path = 1.0 - smoothstep(.25,1.19,length(approach));
		float from_shower = 1.0-smoothstep(.19,1.14,length((p.xz-vec2(2.02,-.55))*vec2(.83,.69)));
		damp = max(wet_path*.65,from_shower*.86)*(.56+.44*color_at(v*.78).r) * weight.y;
	}

	ALBEDO = (use_part_tint ? COLOR.rgb : vec3(1.)) * (color_at(u)*weight.x + color_at(v)*weight.y + color_at(w)*weight.z)*tint.rgb*(1.-damp*.31);
	// Only the tracked-off shower planks carry a thinner water film. Drier
	// boards and wall grains are matte, and the wet lobe fades along beads.
	float wet_floor = bath_floor ? smoothstep(.28,.71,damp) : 0.0;
	float dry_finish = clamp(rough - damp * .16, .72, .97);
	ROUGHNESS = mix(dry_finish, .42, wet_floor * .74);
	SPECULAR = mix(.29,.46,wet_floor);
}
