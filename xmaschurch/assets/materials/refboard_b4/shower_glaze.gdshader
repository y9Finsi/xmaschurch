shader_type spatial;
uniform sampler2D surface_map : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D relief_map : hint_normal, repeat_enable, filter_linear_mipmap;
uniform vec3 shower_root;
varying vec3 world;
varying vec3 n_world;
void vertex(){
	world = (MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	n_world = MODEL_NORMAL_MATRIX * NORMAL;
}
void fragment(){
	vec3 u = abs(n_world.z) > abs(n_world.x) ? vec3(1,0,0) : vec3(0,0,1);
	vec3 v = vec3(0,1,0);
	vec3 p = world-shower_root;
	vec2 local = vec2(dot(p,u),p.y);
	vec2 uv = local / .43;
	vec4 tile = texture(surface_map,uv);
	// Film confined to the direct path of the actual riser and droplets.
	// Grout is a different material and dry/matte. No blanket shine on logs.
	vec2 d = vec2((local.x-.04)*1.63,(local.y-.78)*.79);
	float wet = (1.0-smoothstep(.39,1.07,length(d))) * (.78+.22*tile.a)
		* smoothstep(.01,.14,local.y) * (.64+.36*abs(n_world.x));
	float roughness = clamp(.12+tile.a*.85,.52,.89);
	ALBEDO = tile.rgb*vec3(.89,.92,.89)*(1.0-wet*.115);
	ROUGHNESS = mix(roughness,.30,wet*.88);
	SPECULAR = mix(.33,.50,wet);
	vec2 slope = (texture(relief_map,uv).rg*2.-1.) * vec2(1.,-1.);
	vec3 n = normalize(NORMAL);
	vec3 bump = (VIEW_MATRIX * vec4(u*slope.x+v*slope.y,0.)).xyz;
	NORMAL = normalize(n+mix(.23,.09,wet)*(bump-n*dot(n,bump)));
}
