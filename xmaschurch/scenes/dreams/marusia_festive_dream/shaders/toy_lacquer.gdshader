shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform sampler2D atlas : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D lacquer_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D wear_map : filter_linear_mipmap, repeat_enable;
uniform vec4 pigment : source_color = vec4(1.0);
uniform float hard_finish = 0.3;
uniform float glowing = 0.;
varying vec3 object_pos;
varying vec3 object_n;
void vertex() {
	object_pos = VERTEX * vec3(length(MODEL_MATRIX[0].xyz),length(MODEL_MATRIX[1].xyz),length(MODEL_MATRIX[2].xyz));
	object_n = NORMAL;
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
	NORMAL_MAP = texture(lacquer_normal,grain_uv).rgb;
	NORMAL_MAP_DEPTH = .13 + .09*hard_finish;
	EMISSION = glowing * vec3(1.,.51,.18) * (.16+native*.48);
}