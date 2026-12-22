shader_type spatial;

varying vec2 yard;
uniform sampler2D snow_grain : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D packed_grain : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D packed_relief : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float compaction = 0.;
uniform vec3 snow_color : source_color = vec3(0.90, 0.94, 0.985);
uniform vec3 grit_color : source_color = vec3(0.60, 0.60, 0.59);

void vertex() {
	yard = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

float trail(vec2 a, vec2 b, float width_a, float width_b) {
	vec2 axis = b - a;
	float t = clamp(dot(yard - a, axis) / dot(axis, axis), 0.0, 1.0);
	return length(yard - mix(a, b, t)) - mix(width_a, width_b, t);
}

void fragment() {
	float d = trail(vec2(0., 13.55), vec2(0., 27.8), 1.61, 0.92);
	d = min(d, trail(vec2(7.5, 4.45), vec2(16.7, 4.7), 0.67, 0.59));
	d = min(d, trail(vec2(16.7, 4.7), vec2(16.7, -10.5), 0.59, 0.52));
	d = min(d, trail(vec2(16.7, -10.5), vec2(12., -19.1), 0.52, 0.73));
	// A short worn spur toward the chopping block, not a second task route.
	d = min(d, trail(vec2(12.15, -18.4), vec2(17.05, -19.8), 0.37, 0.54));
	d = min(d, trail(vec2(0., 14.05), vec2(21.92, 15.25), 0.87, 0.65));
	d = min(d, trail(vec2(21.92, 15.25), vec2(22.4, 16.2), 0.65, 0.82));
	// Возврат от восточной ограды к дороге и боковому крыльцу.
	d = min(d, trail(vec2(22.4, 16.2), vec2(22.46, 21.4), 0.68, 0.55));
	d = min(d, trail(vec2(22.46, 21.4), vec2(0., 20.55), 0.55, 0.6));
	d = min(d, trail(vec2(7.5, 4.45), vec2(7.5, 14.5), 0.63, 0.59));
	// The long side is an older, less worn path; leave the center and both
	// sides of the well clear for the finale. The grave spur ends at its path.
	float west = trail(vec2(0., 15.8), vec2(-7.8, 15.65), .73, .55);
	west = min(west, trail(vec2(-7.8, 15.65), vec2(-11., 12.3), .55, .46));
	west = min(west, trail(vec2(-11., 12.3), vec2(-11.5, 3.6), .46, .42));
	west = min(west, trail(vec2(-11.5, 3.6), vec2(-11.55, -14.75), .42, .49));
	west = min(west, trail(vec2(-11.55, -14.75), vec2(-3.4, -15.32), .49, .44));
	west = min(west, trail(vec2(-3.4, -15.32), vec2(2.35, -15.64), .44, .42));
	west = min(west, trail(vec2(2.35, -15.64), vec2(8.9, -16.65), .42, .52));
	// An occupied cemetery, not a second road. A worn mouth opens just
	// before the stones; its inner strip fades where the visits end.
	float memorial = trail(vec2(-11.64, -4.03), vec2(-14.50, -4.17), .43, .36);
	memorial = min(memorial, trail(vec2(-14.50, -4.17), vec2(-16.60, -4.76), .36, .27));
	memorial = min(memorial, trail(vec2(-16.60, -4.76), vec2(-16.72, -9.33), .27, .36));
	memorial = min(memorial, trail(vec2(-16.72, -9.33), vec2(-16.28, -12.95), .36, .20));
	float well = abs(length(yard - vec2(-7.8, 19.)) - 1.13) - .38;
	vec2 p = floor(yard * 22.);
	float grit = fract(52.982 * fract(dot(p, vec2(0.06711, 0.00584))));
	float coast = .16 * sin(yard.x*1.9 - yard.y*1.46) + .09 * cos(yard.x*3.3 + yard.y*2.71);
	float edge = 0.053 * sin(yard.x * 4.7 + yard.y * 3.3) + 0.066 * (grit - 0.5) + coast;
	// Thin, uneven traffic fan where the exterior bath stairs meet the yard.
	// It disappears into the base snow; no separate oval decal or curb line.
	float bath = length((yard-vec2(12.38,-19.05))*vec2(.81,.77)) - 1.38;
	// A light second band around the cemetery dissolves into untouched snow.
	float grave_edge = edge + .071 * cos(yard.x * 6.2 - yard.y * 4.8);
	if (min(min(min(d, min(west, well)) + edge, memorial + grave_edge),bath + coast*.82) > 0.0) { discard; }
	float wear = max(1. - smoothstep(-.46, 0., d + edge), .52 * (1. - smoothstep(-.34, 0., west + edge)));
	float cemetery_snow = 1.0 - smoothstep(-.36, 0.0, memorial + grave_edge);
	wear = max(wear, cemetery_snow * (.49 + compaction * .19));
	wear = max(wear, .43 * (1. - smoothstep(-.42, 0., well + edge)));
	wear = max(wear,.49*(1.0-smoothstep(-.78,0.0,bath+coast*.82)));
	float breaks = .82 + .14 * sin(yard.x * .86 + yard.y * 1.61);
	wear *= breaks * (.92 + .13 * compaction);
	// The untouched edge is the same world phase as the underlying plateau.
	vec2 powder_uv = yard / 1.35;
	vec2 packed_uv = yard / vec2(1.10,.55);
	vec4 powder_surface = texture(snow_grain, powder_uv);
	vec4 packed_surface = texture(packed_grain, packed_uv);
	float powder = dot(powder_surface.rgb, vec3(.24,.63,.13)) - .722;
	float packed = dot(packed_surface.rgb, vec3(.24,.63,.13)) - .208;
	float edge_mix = smoothstep(.03,.49,wear);
	// Small fields of darkening/wetness where runoff actually reaches the
	// tracked snow: porch, well and bath fan. Nothing changes outside wear.
	float porch_runoff = 1.0-smoothstep(.42,1.0,length((yard-vec2(.34,15.02))*vec2(1.4,.98)));
	float well_runoff = 1.0-smoothstep(.28,1.0,length((yard-vec2(-7.69,17.88))*vec2(1.8,1.4)));
	float bath_runoff = 1.0-smoothstep(.27,1.0,length((yard-vec2(12.24,-19.20))*vec2(1.3,1.5)));
	float scattered_melt = smoothstep(.09,.67,packed*.88+coast+.28);
	float puddled = max(porch_runoff, max(.76*well_runoff,.91*bath_runoff));
	float wet = max(puddled, scattered_melt*.73) * smoothstep(.10,.45,wear) * mix(.80,1.0,compaction);
	ALBEDO = mix(snow_color * (1.0 + powder * .31),
		grit_color * (.99 + packed * .68), wear) * (1.0 + edge_mix * .018 * (grit-.5))
		* (1.0 - wet * .38);
	EMISSION = ALBEDO * .00465 * vec3(.73,.83,1.0);
	vec2 snow_slope = (texture(relief, powder_uv).rg * 2.0 - 1.0) * .11;
	vec2 tread_slope = (texture(packed_relief, packed_uv).rg * 2.0 - 1.0) * .29;
	vec2 slope = mix(snow_slope, tread_slope, edge_mix) * (1.0 - wet*.68);
	vec3 grad = (VIEW_MATRIX * vec4(slope.x,0.0,-slope.y,0.0)).xyz;
	vec3 n = normalize(NORMAL);
	NORMAL = normalize(n + grad - n*dot(n,grad));
	ROUGHNESS = mix(mix(powder_surface.a, packed_surface.a, edge_mix), .18, sqrt(wet));
	SPECULAR = mix(.33,.50,wet);
	METALLIC = 0.0;
}
