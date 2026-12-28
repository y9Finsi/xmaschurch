// Gradient of filtered silhouette coverage, used by cards without authored normals.
vec3 paper_normal(sampler2D paper_source, vec2 p, vec2 center, float strength){
	vec2 dx=vec2(.025,0.),dy=vec2(0.,.018);
	vec2 slope=vec2(texture(paper_source,p-dx).a-texture(paper_source,p+dx).a,
		texture(paper_source,p+dy).a-texture(paper_source,p-dy).a);
	// Only interior pixels: do not turn the authored black contour into a
	// luminous bevel or make tonal changes from neighbouring transparent RGB.
	float body=smoothstep(.72,.97,texture(paper_source,p).a);
	vec3 luminance=vec3(.2126,.7152,.0722);
	vec2 pigment=vec2(dot(texture(paper_source,p-dx*.20).rgb-texture(paper_source,p+dx*.20).rgb,luminance),
		dot(texture(paper_source,p+dy*.20).rgb-texture(paper_source,p-dy*.20).rgb,luminance))*body;
	vec2 axis=clamp((p-center)*vec2(2.,-1.),vec2(-.6),vec2(.6));
	return normalize(vec3((slope*.44+axis*.36+clamp(pigment,vec2(-.22),vec2(.22))*.33)*strength,1.))*.5+.5;
}
