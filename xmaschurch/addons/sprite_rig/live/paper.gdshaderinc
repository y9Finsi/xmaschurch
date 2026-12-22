// Gradient of filtered silhouette coverage, used by cards without authored normals.
vec3 paper_normal(sampler2D paper_source, vec2 p, vec2 center, float strength){
	vec2 dx=vec2(.025,0.),dy=vec2(0.,.018);
	vec2 slope=vec2(texture(paper_source,p-dx).a-texture(paper_source,p+dx).a,
		texture(paper_source,p+dy).a-texture(paper_source,p-dy).a);
	vec2 axis=clamp((p-center)*vec2(2.,-1.),vec2(-.6),vec2(.6));
	return normalize(vec3((slope*.44+axis*.36)*strength,1.))*.5+.5;
}
