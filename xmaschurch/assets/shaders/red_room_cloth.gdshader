shader_type spatial;
render_mode diffuse_burley;

uniform sampler2D cloth_grain : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D cloth_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec4 velvet : source_color = vec4(0.331, 0.078, 0.102, 1.0);

// Only the two face seams set this. By default the room drapes are unchanged.
// x = signed opening at the inner hem, y = strip span, zw = bow and eye height.
instance uniform vec4 peek_seam = vec4(0.);

vec2 lip_flex(vec2 p) {
	float u = clamp(p.x / max(peek_seam.y,.01),0.,1.);
	float inner = peek_seam.x < 0. ? u : 1.-u;
	float weight = smoothstep(.18,1.,inner);
	float mid = p.y - peek_seam.w;
	float pocket = exp(-mid * mid * (mid < 0. ? 7.5 : 2.8));
	return vec2(peek_seam.x,peek_seam.z) * weight * pocket;
}

void vertex() {
	if (peek_seam.x != 0.) {
		vec2 bow = lip_flex(UV);
		vec2 dx = (lip_flex(UV + vec2(.005,0.)) - bow) / .005;
		vec2 dy = (lip_flex(UV + vec2(0.,.005)) - bow) / .005;
		VERTEX.xz += bow;
		NORMAL = normalize(NORMAL - vec3(dx.y / max(.40,1.+dx.x),dy.y,0.));
	}
}

float hash21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float grain(vec2 p) {
	vec2 i = floor(p);
	vec2 f = smoothstep(vec2(0.0), vec2(1.0), fract(p));
	return mix(mix(hash21(i), hash21(i+vec2(1.0,0.0)), f.x),
		mix(hash21(i+vec2(0.0,1.0)), hash21(i+vec2(1.0,1.0)), f.x), f.y);
}

void fragment() {
	float patch = grain(UV * vec2(5.6, 1.2)) - 0.5;
	float nap = grain(UV * vec2(38.0, 9.0)) - 0.5;
	vec2 weave_uv = UV * vec2(97.0, 82.0);
	float detail = 1.0 - smoothstep(0.26, 0.65, max(fwidth(weave_uv.x), fwidth(weave_uv.y)));
	vec2 thread = cos(weave_uv * 6.2831853);
	float seam = 1.0 - smoothstep(.005, .022, abs(UV.y - .11));
	float crossing = 0.5 + 0.5*cos(UV.x * 6.2831853 * 36.0);
	float needle = (1.0-smoothstep(.004,.012,abs(UV.y-.123)))*smoothstep(.21,.46,crossing)*detail;
	float bottom = mix(.52, 1.0, smoothstep(.035, .61, UV.y));
	float top = mix(1.0,.64,smoothstep(4.32, 5.2, UV.y));
	vec2 fabric_uv = UV * vec2(3.6,4.2);
	float fiber = dot(texture(cloth_grain,fabric_uv).rgb, vec3(.2126,.7152,.0722));
	float weave = clamp((fiber-.10)*1.24,-.13,.17);
	float facing = 1.0 - max(dot(normalize(NORMAL), normalize(VIEW)), 0.0);
	float soft_sheen = facing * facing * (.12 + .32 * (nap + .5));
	ALBEDO = velvet.rgb * (1.0 + patch * .26 + nap * .12 + thread.x * thread.y * .065 * detail)
		* bottom * top * (1.0 - seam * .23 + needle*.22) * (1.0 + soft_sheen + weave*.42);
	NORMAL_MAP = texture(cloth_normal, fabric_uv).rgb;
	NORMAL_MAP_DEPTH = .24;
	ROUGHNESS = clamp(.94 + .15*weave,.91,.97);
	SPECULAR = .12;
}
