shader_type spatial;

// Only the practical in Dream 1 uses this finish. The source has one combined
// mesh and palette: yellow islands are the shade, blue islands the ceramic.
uniform sampler2D original : source_color, filter_linear_mipmap;
uniform sampler2D fabric : source_color, repeat_enable, filter_linear_mipmap;
varying vec3 local_pos;
void vertex() {
	local_pos = VERTEX;
}
void fragment() {
	vec3 paint = texture(original, UV).rgb;
	float shade = smoothstep(.04,.24,paint.r-paint.b);
	float fiber = texture(fabric,vec2(local_pos.x+local_pos.z,local_pos.y)*1.4).r;
	float fold = .78 + .25*paint.r + .14*fiber;
	vec3 ceramic = vec3(.105,.074,.054)*(.78+.42*paint.b);
	vec3 linen = vec3(.37,.294,.200)*fold;
	ALBEDO = mix(ceramic,linen,shade);
	ROUGHNESS = mix(.64,.94,shade);
	SPECULAR = mix(.22,.11,shade);
	// A dim bulb diffuses through the lower cloth; no white or blue hotspot.
	float mouth = 1. - smoothstep(.90,1.60,local_pos.y);
	EMISSION = vec3(.245,.151,.077)*shade*(.28+.70*mouth)*fold;
}
