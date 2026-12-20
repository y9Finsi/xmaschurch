// Project small surface detail independently of the authored colour UVs.
vec3 detail_weights(vec3 local_normal) {
	vec3 w = pow(abs(normalize(local_normal)), vec3(6.0));
	return w / max(dot(w, vec3(1.0)), 0.001);
}

vec3 detail_normal(sampler2D map, vec3 point, vec3 w, vec2 repeat_rate, vec3 vx, vec3 vy, vec3 vz, vec3 n, float amount) {
	vec2 sx = texture(map, vec2(point.z, -point.y) * repeat_rate).rg * 2.0 - 1.0;
	vec2 sy = texture(map, vec2(point.x, point.z) * repeat_rate).rg * 2.0 - 1.0;
	vec2 sz = texture(map, vec2(point.x, -point.y) * repeat_rate).rg * 2.0 - 1.0;
	vec3 local_slope = w.x * vec3(0.0, sx.y, sx.x) + w.y * vec3(sy.x, 0.0, -sy.y) + w.z * vec3(sz.x, sz.y, 0.0);
	vec3 bump = vx * local_slope.x + vy * local_slope.y + vz * local_slope.z;
	return normalize(n + (bump - n * dot(n, bump)) * amount);
}

float detail_scalar(sampler2D map, vec3 point, vec3 w, vec2 repeat_rate) {
	return w.x * texture(map, vec2(point.z, -point.y) * repeat_rate).r
		+ w.y * texture(map, vec2(point.x, point.z) * repeat_rate).r
		+ w.z * texture(map, vec2(point.x, -point.y) * repeat_rate).r;
}
