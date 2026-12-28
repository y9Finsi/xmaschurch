#ifndef XMAS_STACK_NORMAL
#define XMAS_STACK_NORMAL
// Transparent canvas blend stores encoded XY and layer order premultiplied.
// Decode before any material/lighting interpretation (including a depth tap).
vec3 stack_tangent_normal(vec4 painted) {
	vec2 xy = clamp(painted.rg/max(.01,painted.a)*2.-1.,vec2(-1.),vec2(1.));
	float z = sqrt(max(0.,1.-dot(xy,xy)));
	return normalize(vec3(xy,z))*.5+.5;
}
float stack_layer_depth(vec4 painted) {
	return clamp(painted.b/max(.01,painted.a),0.,1.);
}
#endif
