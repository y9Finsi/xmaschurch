
shader_type spatial;
// Existing tint stays the identity of each material. Texture grain is
// sampled in object metres, with a muted value range, not as a replacement RGB.
uniform sampler2D grain_color : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D grain_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float relief : hint_range(0.0, 0.4) = 0.0;
uniform vec4 old_tint : source_color = vec4(1.0);
uniform vec4 exposed_fiber : source_color = vec4(.50,.38,.25,1.0);
uniform vec2 pitch = vec2(3.0);
uniform float mid = .158;
uniform float influence = .22;
uniform float wear = 0.0;
uniform float rough = .94;
uniform float sheen = .16;
varying vec3 object_at;
varying vec3 object_n;
varying flat vec3 view_x;
varying flat vec3 view_y;
varying flat vec3 view_z;

void vertex() {
	object_at = VERTEX * vec3(length(MODEL_MATRIX[0].xyz),length(MODEL_MATRIX[1].xyz),length(MODEL_MATRIX[2].xyz));
	object_n = NORMAL;
	view_x = normalize(MODELVIEW_MATRIX[0].xyz);
	view_y = normalize(MODELVIEW_MATRIX[1].xyz);
	view_z = normalize(MODELVIEW_MATRIX[2].xyz);
}

void fragment() {
	vec3 n = abs(normalize(object_n));
	vec3 weights = pow(n,vec3(6.0));
	weights /= max(dot(weights,vec3(1.0)),.001);
	vec2 x_uv = object_at.zy*pitch+vec2(.137,.991);
	vec2 y_uv = object_at.xz*pitch+vec2(.361,.207);
	vec2 z_uv = object_at.xy*pitch+vec2(.617,.173);
	vec3 src = weights.x*texture(grain_color,x_uv).rgb
		+ weights.y*texture(grain_color,y_uv).rgb
		+ weights.z*texture(grain_color,z_uv).rgb;
	float luma = dot(src,vec3(.213,.715,.072));
	float lift = clamp((luma-mid)/max(mid,.014),-.48,.50);
	float rounded_edge = smoothstep(.058,.31,1.0-max(max(n.x,n.y),n.z));
	float paint_loss = rounded_edge * wear * smoothstep(.10,.47,lift);
	vec3 inherited_paint = old_tint.rgb*(1.0+influence*lift);
	ALBEDO = mix(inherited_paint,exposed_fiber.rgb,paint_loss);
	ROUGHNESS = clamp(rough + .09*paint_loss - .05*lift,.57,.999);
	SPECULAR = sheen;
	if (relief > .001) {
		vec2 sx = (texture(grain_normal,x_uv).rg - .5) * vec2(2.0,-2.0);
		vec2 sy = (texture(grain_normal,y_uv).rg - .5) * vec2(2.0,-2.0);
		vec2 sz = (texture(grain_normal,z_uv).rg - .5) * vec2(2.0,-2.0);
		vec3 bump = weights.x*(view_z*sx.x+view_y*sx.y)
			+ weights.y*(view_x*sy.x+view_z*sy.y) + weights.z*(view_x*sz.x+view_y*sz.y);
		vec3 base = normalize(NORMAL);
		NORMAL = normalize(base + (bump - base*dot(bump,base))*relief);
	}
}

