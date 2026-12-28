// Interior breathing on contact-locked memory plates. Everything follows the
// same inverse coordinate, but coat silhouette, hands and the seat never move.
uniform vec4 family_breath_window = vec4(0.);
uniform vec2 family_breath_shift = vec2(0.);

vec2 family_breath_uv(vec2 uv, out vec2 dweight) {
	dweight=vec2(0.);
	if (min(family_breath_window.z,family_breath_window.w)<=0. || all(equal(family_breath_shift,vec2(0.)))) return uv;
	vec2 q=(uv-family_breath_window.xy)/family_breath_window.zw;
	float radius=max(0.,1.-dot(q,q));
	// C2 at the support boundary. Gradients vanish along with the displacement.
	dweight=-6.*q*radius*radius/family_breath_window.zw;
	return uv+family_breath_shift*(radius*radius*radius);
}

vec3 family_breath_normal(vec3 encoded, vec2 dweight, vec2 image_size) {
	if (all(equal(dweight,vec2(0.)))) return encoded;
	// Pull tangent slopes back with the transpose of that exact UV Jacobian.
	// Canvas Y points down, tangent Y up, and the canvas isn't square.
	vec2 slope_axis=vec2(1.,-1.);
	vec2 g=dweight/max(image_size,vec2(.000001))*slope_axis;
	vec2 delta=family_breath_shift*image_size*slope_axis;
	vec3 n=encoded*2.-1.;
	return normalize(vec3(n.xy+g*dot(n.xy,delta),max(.001,n.z)))*.5+.5;
}
