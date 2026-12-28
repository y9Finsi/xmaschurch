shader_type spatial;
uniform sampler2D print_texture : source_color, filter_linear_mipmap, repeat_disable;
void fragment(){
	// A paper copy of Liza's actual holiday exposure, not a stock portrait.
	vec3 print_rgb=texture(print_texture,UV).rgb;
	float value=dot(print_rgb,vec3(.2126,.7152,.0722));
	vec3 faded=mix(print_rgb,vec3(value)*vec3(1.12,.96,.77),.51);
	vec2 edge=min(UV,1.-UV);
	float border=smoothstep(.016,.029,min(edge.x,edge.y));
	ALBEDO=mix(vec3(.72,.62,.48),(.066+faded*.86)*vec3(1.04,.94,.83),border);
	// Minimum paper bounce for the small print in the dim apartment.
	EMISSION=ALBEDO*vec3(.051,.045,.037);
	ROUGHNESS=.96;SPECULAR=.14;
}
