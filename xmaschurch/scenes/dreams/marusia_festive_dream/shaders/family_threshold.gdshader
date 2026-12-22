shader_type spatial;
render_mode unshaded, fog_disabled;
void fragment(){
	float glow = 1.0-smoothstep(.04,.69,length(UV-vec2(.5,.4)));
	ALBEDO = mix(vec3(.59,.19,.04),vec3(2.4,1.8,.89),glow);
}
