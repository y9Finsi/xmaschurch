shader_type spatial;

float ellipse(vec2 q, vec2 at, vec2 radius) {
	return 1.0 - smoothstep(.86,1.06,length((q-at)/radius));
}

void fragment() {
	// A tiny family print, not a photoreal face decal. Reproduce the same
	// coarse grain and the faded highlights of the printed banknote.
	vec2 q = (floor(UV*vec2(64.0,80.0))+.5)/vec2(64.0,80.0);
	float g = fract(sin(dot(q*74.0,vec2(59.16,34.53)))*4373.54);
	float picture = .52 - .115*abs(q.x-.5)*2.0;
	float figures = max(ellipse(q,vec2(.315,.295),vec2(.116,.172)),ellipse(q,vec2(.651,.325),vec2(.128,.158)));
	figures = max(figures,ellipse(q,vec2(.46,.67),vec2(.124,.185)));
	float clothing = max(ellipse(q,vec2(.32,.61),vec2(.221,.255)),ellipse(q,vec2(.675,.631),vec2(.237,.255)));
	clothing = max(clothing,ellipse(q,vec2(.468,.89),vec2(.211,.188)));
	float silver = mix(picture,.24,clothing);
	silver = mix(silver,.42,figures);
	silver -= .07*max(ellipse(q,vec2(.31,.22),vec2(.12,.091)),ellipse(q,vec2(.651,.232),vec2(.13,.092)));
	vec2 distance_edge = min(UV,1.0-UV);
	float border = smoothstep(.017,.031,min(distance_edge.x,distance_edge.y));
	silver = mix(.57,silver,border);
	ALBEDO = vec3(.86,.66,.48)*(silver + .047*(g-.5));
	ROUGHNESS = .96;
	SPECULAR = .15;
}
