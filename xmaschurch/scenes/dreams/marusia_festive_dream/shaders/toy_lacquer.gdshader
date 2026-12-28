shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform sampler2D atlas : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D lacquer_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D wear_map : filter_linear_mipmap, repeat_enable;
uniform vec4 pigment : source_color = vec4(1.0);
uniform float hard_finish = 0.3;
uniform int surface_family = 0;
uniform sampler2D fiber_normal : hint_normal, filter_linear_mipmap, repeat_enable;
varying flat vec3 view_x;
varying flat vec3 view_y;
varying flat vec3 view_z;
uniform float glowing = 0.;
varying vec3 object_pos;
varying vec3 object_n;
void vertex() {
	object_pos = VERTEX * vec3(length(MODEL_MATRIX[0].xyz),length(MODEL_MATRIX[1].xyz),length(MODEL_MATRIX[2].xyz));
	object_n = NORMAL;
	view_x=normalize(MODELVIEW_MATRIX[0].xyz);
	view_y=normalize(MODELVIEW_MATRIX[1].xyz);
	view_z=normalize(MODELVIEW_MATRIX[2].xyz);
}
void fragment() {
	vec3 n = abs(normalize(object_n));
	vec2 grain_uv = n.y >= max(n.x,n.z) ? object_pos.xz : (n.x>n.z ? object_pos.zy : object_pos.xy);
	grain_uv *= 1.8;
	vec3 wear = texture(wear_map,grain_uv).rgb;
	vec3 native = texture(atlas,UV).rgb * pigment.rgb;
	float patina = smoothstep(.49,.85,wear.g);
	ALBEDO = native * (1.-.12*patina) * vec3(.91,.85,.82);
	ROUGHNESS = clamp(mix(.69,.26,hard_finish)+.19*wear.g,.22,.85);
	SPECULAR = mix(.29,.64,hard_finish);
	METALLIC = hard_finish*.16;
	vec3 finish_normal = texture(lacquer_normal,grain_uv).rgb;
	float near_prop = 1.0-smoothstep(7.5,17.5,length(VERTEX));
	NORMAL_MAP = finish_normal;
	NORMAL_MAP_DEPTH = (.13+.09*hard_finish)*(1.0-near_prop);
	if (near_prop > .001) {
		// The selected metric projection shares data/normal registration. Do
		// not feed a local Y/Z grain directly into an unrelated atlas tangent.
		bool top = n.y >= max(n.x,n.z);
		bool xface = !top && n.x > n.z;
		vec3 u = xface ? view_z : view_x;
		vec3 v = top ? -view_z : -view_y;
		float target_rough=.73+.14*wear.g;
		float target_metal=.03;
		float target_spec=.25;
		float relief=.17;
		if (surface_family == 1) {
			finish_normal=texture(fiber_normal,grain_uv*2.0).rgb;
			target_rough=.94;target_metal=0.0;target_spec=.15;relief=.14;
		} else if (surface_family == 2) {
			// Baked dough is rough and porous, not a varnished wood copy.
			target_rough=.92;target_metal=0.0;target_spec=.13;relief=0.0;
		} else if (surface_family == 3) {
			target_rough=.61+.12*wear.g;target_metal=0.0;target_spec=.35;relief=.095;
		} else if (surface_family == 4) {
			target_rough=.62+.13*wear.g;target_metal=.19;target_spec=.36;relief=.14;
		} else if (surface_family == 5) {
			target_rough=.52+.17*wear.g;target_metal=.08;target_spec=.40;relief=.12;
		}
		ROUGHNESS=mix(ROUGHNESS,target_rough,near_prop);
		METALLIC=mix(METALLIC,target_metal,near_prop);
		SPECULAR=mix(SPECULAR,target_spec,near_prop);
		AO=mix(1.0,wear.r,.24*near_prop);
		vec2 slope=finish_normal.rg*2.0-1.0;
		vec3 base=normalize(NORMAL);
		vec3 bump=u*slope.x+v*slope.y;
		NORMAL=normalize(base+(bump-base*dot(base,bump))*(relief*near_prop));
	}
	EMISSION = glowing * vec3(1.,.51,.18) * (.16+native*.48);
}