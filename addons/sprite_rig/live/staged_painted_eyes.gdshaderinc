// A full-size cartoon atlas has TWO eyelid centres at different heights.
// Remap each local aperture, never the bone transform of the whole strip.
// Both the painted pass and its dynamically lit normal proxy use this map.
uniform vec2 eye_left = vec2(.427,.1166);
uniform vec2 eye_right = vec2(.55,.1085);
uniform vec2 eye_radius = vec2(.043,.010);
uniform vec2 glance = vec2(0.);
uniform float lid_open = 1.;

vec2 staged_eye_uv(vec2 uv){
	float seam=.4888;
	bool left=uv.x<seam;
	vec2 center=left?eye_left:eye_right;
	vec2 p=uv;
	// Keep the upper/lower lashes distinguishable even at the shortest
	// authored blink; adjacent pixels do not cross the nose or the seam.
	float aperture=mix(.34,1.,clamp(lid_open,0.,1.));
	p.y=center.y+(p.y-center.y)/aperture;
	float iris=1.-smoothstep(.18,1.,length((p-center)/max(eye_radius,vec2(.001))));
	p-=glance*iris*eye_radius*vec2(.19,.14);
	p.x=left?min(p.x,seam-.0002):max(p.x,seam+.0002);
	return p;
}

float staged_eye_alpha(float coverage){
	// The source PNG is unmodified. Its nearly transparent full-canvas
	// remnants must not become ink when the upper lid moves.
	return coverage*smoothstep(.018,.072,coverage);
}
