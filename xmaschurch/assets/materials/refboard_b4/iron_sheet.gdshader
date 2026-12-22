shader_type spatial;
// Metric projections are shared by all recorded data channels.
uniform sampler2D steel : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D steel_n : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D steel_arm : repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 tone : source_color = vec3(.92);
uniform vec2 size_m = vec2(2.0);
varying vec3 p;
varying vec3 direction;
varying flat vec3 x_view;
varying flat vec3 y_view;
varying flat vec3 z_view;

void vertex() {
	p = VERTEX * vec3(length(MODEL_MATRIX[0].xyz),length(MODEL_MATRIX[1].xyz),length(MODEL_MATRIX[2].xyz));
	direction = NORMAL;
	x_view = normalize(MODELVIEW_MATRIX[0].xyz);
	y_view = normalize(MODELVIEW_MATRIX[1].xyz);
	z_view = normalize(MODELVIEW_MATRIX[2].xyz);
}

vec2 slope(vec2 uv) {
	return (texture(steel_n,uv).rg * 2.0 - 1.0) * vec2(1.,-1.);
}

void fragment() {
	vec3 weights = pow(abs(normalize(direction)),vec3(7.0));
	weights /= max(dot(weights,vec3(1.0)),.0001);
	vec2 u = p.zy / size_m;
	vec2 v = p.xz / size_m;
	vec2 w = p.xy / size_m;
	vec3 pigment = texture(steel,u).rgb * weights.x + texture(steel,v).rgb * weights.y + texture(steel,w).rgb * weights.z;
	vec3 arm = texture(steel_arm,u).rgb * weights.x + texture(steel_arm,v).rgb * weights.y + texture(steel_arm,w).rgb * weights.z;
	vec2 a = slope(u);
	vec2 b = slope(v);
	vec2 c = slope(w);
	vec3 d = weights.x*(z_view*a.x+y_view*a.y)+weights.y*(x_view*b.x+z_view*b.y)+weights.z*(x_view*c.x+y_view*c.y);
	vec3 n = normalize(NORMAL);
	NORMAL = normalize(n+.24*(d-n*dot(d,n)));
	// The recorded exposed steel/conductive map is not diffuse brightness.
	ALBEDO = pigment * tone;
	METALLIC = clamp(arm.b * .93, 0.0, .93);
	ROUGHNESS = clamp(.12 + arm.g * .78, .40, .93);
	SPECULAR = .42;
	AO = mix(1.,arm.r,.44);
}
