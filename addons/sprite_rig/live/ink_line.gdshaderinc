// Adapted from Light's Squiggle Paper Cut-Out Shader (CC0 1.0):
// https://godotshaders.com/shader/squiggle-paper-cut-out-shader/
// Squigglevision by tentabrobpy and 2D outline universal by marcbbb (CC0).
// The source's temporal noise-direction displacement is
// evaluated on the *finished* painting, never on individual rig layers.
// Pigment-matched edge, not a second pale outline. Cap the paper pigment
// before lighting to avoid a bright fixed-color fringe under a cinematic key.
vec3 paper_cut_tone(vec3 pigment) {
	return min(max(pigment,vec3(0.))*vec3(.72,.68,.62),vec3(.070,.055,.045));
}

// A procedural, continuous noise field replaces the example noise texture.
// Quantize the phase to six drawings/sec; anchor it in the actor's own UV.
float paper_hash(vec2 p) {
	vec3 h = fract(vec3(p.xyx) * vec3(.1031,.1030,.0973));
	h += dot(h,h.yzx+33.33);
	return fract((h.x+h.y)*h.z);
}
float paper_noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	f = f*f*(3.-2.*f);
	return mix(mix(paper_hash(cell),paper_hash(cell+vec2(1.,0.)),f.x),
	           mix(paper_hash(cell+vec2(0.,1.)),paper_hash(cell+vec2(1.)),f.x),f.y);
}
float paper_edge_noise(vec2 uv, float phase) {
	float tick = floor(phase * 6.);
	vec2 offset = mod(tick,113.) * vec2(3.14159265,2.71828183);
	return paper_noise(uv*vec2(16.,25.)+offset);
}
// A small common floor applies ONLY to the silhouette. An explicitly
// static profile (line=0) and the existing distance fade still go to zero.
float paper_edge_strength(float line) {
	return max(clamp(line,0.,1.65),.48*smoothstep(.002,.08,line));
}
vec2 paper_edge_direction(vec2 uv, float phase) {
	float angle = paper_edge_noise(uv,phase) * 6.2831853;
	return vec2(cos(angle),sin(angle));
}
vec2 ink_contour_offset(vec2 uv, float phase, float strength, vec2 minimum_uv) {
	return paper_edge_direction(uv,phase) * max(clamp(strength,0.,1.65)*vec2(.00117,.00078),minimum_uv);
}

// Sample the real alpha silhouette, not a dilated outline. Bounds protect
// cropped/atlas regions. Clamp the source lookup to texel centres so there is
// no pigment from the next sprite, and treat outside coverage as zero.
vec4 paper_pigment_at(sampler2D source, vec2 uv, vec2 gx, vec2 gy, vec4 bounds, bool lod_zero) {
	float inside = step(bounds.x,uv.x)*step(bounds.y,uv.y)*step(uv.x,bounds.z)*step(uv.y,bounds.w);
	vec2 half_texel = .5/vec2(textureSize(source,0));
	vec2 mid = (bounds.xy+bounds.zw)*.5;
	vec2 lo = min(bounds.xy+half_texel,mid);
	vec2 hi = max(bounds.zw-half_texel,mid);
	vec2 sample_at=clamp(uv,lo,hi);
	vec4 pigment=lod_zero ? textureLod(source,sample_at,0.) : textureGrad(source,sample_at,gx,gy);
	pigment.a *= inside;
	return pigment;
}
vec4 paper_nearer_pigment(vec4 a, vec4 b) {
	return mix(a,b,step(a.a,b.a));
}
// Some authored "opaque" paintings encode coverage as 253/255 throughout.
// Don't treat that interior (or small alpha compression differences) as
// a moving contour. A real alpha transition has a meaningful gradient.
bool paper_alpha_boundary(float alpha, float gradient) {
	return gradient > .025 && (alpha < .97 || gradient > .075);
}
vec4 paper_cut_sample_region(sampler2D source, vec2 uv, vec4 ink, vec4 bounds, float phase, float amplitude, bool lod_zero) {
	vec2 gx = dFdx(uv);
	vec2 gy = dFdy(uv);
	float alpha_edge = fwidth(ink.a);
	float strength = paper_edge_strength(amplitude);
	// In fully covered interior pixels all outputs are identical to the
	// authored shader. At a real coverage transition, change alpha itself
	// in BOTH directions while keeping the original colour/normal UV.
	if (strength > .001 && (ink.a <= .065 || paper_alpha_boundary(ink.a,alpha_edge))) {
		vec2 pixel_uv = abs(gx)+abs(gy);
		vec2 width = min(vec2(.0035,.002125),max(1.0/vec2(textureSize(source,0)),pixel_uv*1.10));
		vec2 minimum_uv = min(pixel_uv*.28,width*.60)*smoothstep(.002,.08,amplitude);
		vec2 offset = ink_contour_offset(uv,phase,strength,minimum_uv);
		vec4 shifted = paper_pigment_at(source,uv+offset,gx,gy,bounds,lod_zero);
		float next_alpha = shifted.a;
		float added = max(0.,next_alpha-ink.a);
		if (added > .0001) {
			// Only newly exposed coverage uses a shade of the nearest actual
			// pigment. No permanent artificial halo; the former static
			// dilation is gone. Original RGB is preserved even in contraction.
			vec4 neighbor = paper_nearer_pigment(shifted,paper_pigment_at(source,uv+offset*1.65,gx,gy,bounds,lod_zero));
			ink.rgb = (ink.rgb*ink.a+paper_cut_tone(neighbor.rgb)*added)/max(next_alpha,.0001);
		}
		ink.a = next_alpha;
	}
	return ink;
}
vec4 paper_cut_sample(sampler2D source, vec2 uv, vec4 ink, float phase, float amplitude) {
	return paper_cut_sample_region(source,uv,ink,vec4(0.,0.,1.,1.),phase,amplitude,false);
}

// Retain the original fraction of the final coverage. Any rim/glint or
// authored spectral emission is weighted by it so the newly exposed paper
// cannot create a duplicate lit outline, even with a bright camera preset.
float paper_body_fraction(float authored_alpha, float finished_alpha) {
	return finished_alpha > .0001 ? clamp(authored_alpha / finished_alpha,0.,1.) : 1.;
}

// A single-draw layered painting has no extra finished texture to sample.
// Approximate a <= .65 pixel translation of its *composited* alpha from
// screen derivatives. Infer newly exposed pigment from premultiplied RGBA
// derivatives in the same direction. Do not shift individual layers,
// body colour UV, eye/normal maps, or the coverage of opaque interiors.
vec4 paper_cut_edge(vec4 ink, vec2 uv, float phase, float strength) {
	vec2 da = vec2(dFdx(ink.a),dFdy(ink.a));
	vec3 premul = ink.rgb*ink.a;
	vec3 px = dFdx(premul);
	vec3 py = dFdy(premul);
	if (strength > .001 && paper_alpha_boundary(ink.a,abs(da.x)+abs(da.y))) {
		vec2 delta = paper_edge_direction(uv,phase) * min(.65,strength*.75);
		float next_alpha = clamp(ink.a+dot(da,delta),0.,1.);
		float added = max(0.,next_alpha-ink.a);
		if (added > .0001) {
			vec3 pigment = max(premul+px*delta.x+py*delta.y,vec3(0.))/max(next_alpha,.0001);
			ink.rgb = (premul+paper_cut_tone(pigment)*added)/max(next_alpha,.0001);
		}
		ink.a = next_alpha;
	}
	return ink;
}
