// Optional sleeve articulation. The root is posed by the torso; only the
// distal wrist carries the existing arm affine. Sample the SAME inverse warp
// in pigment and MovingNormals, without shifting the registered shoulder cut.
uniform bool sleeve_warp_enabled = false;
uniform vec4 sleeve_warp_delta = vec4(0.);
uniform vec2 sleeve_warp_translation = vec2(0.);
uniform vec4 sleeve_warp_rect = vec4(0.,0.,1.,1.);
uniform vec2 sleeve_warp_band = vec2(-78.,-23.);

float sleeve_weight(float y) {
	return 1.-smoothstep(sleeve_warp_band.x,sleeve_warp_band.y,y);
}

vec2 sleeve_uv(vec2 uv, out mat2 pullback) {
	pullback=mat2(1.);
	if (!sleeve_warp_enabled) return uv;
	mat2 D=mat2(sleeve_warp_delta.xy,sleeve_warp_delta.zw);
	mat2 A=mat2(1.)+D;
	vec2 q=sleeve_warp_rect.xy+uv*sleeve_warp_rect.zw;
	vec2 exact=inverse(A)*(q-sleeve_warp_translation);
	// The actual distal affine is unchanged, including the hair/wrist contact.
	vec2 p=q;
	if(exact.y<=sleeve_warp_band.x){
		p=exact;
		pullback=inverse(A);
	} else if(q.y<sleeve_warp_band.y) {
		// Smooth inverse map. Newton steps use the real Jacobian rather than a
		// screen warp, so alpha, pigment and normals follow the original art.
		for(int i=0;i<5;i++) {
			float t=clamp((p.y-sleeve_warp_band.x)/(sleeve_warp_band.y-sleeve_warp_band.x),0.,1.);
			float w=sleeve_weight(p.y);
			float dw=-6.*t*(1.-t)/(sleeve_warp_band.y-sleeve_warp_band.x);
			vec2 d=D*p+sleeve_warp_translation;
			mat2 J=mat2(1.)+w*D+mat2(vec2(0.),d*dw);
			pullback=inverse(J);
			p-=pullback*(p+w*d-q);
		}
	}
	return (p-sleeve_warp_rect.xy)/sleeve_warp_rect.zw;
}
