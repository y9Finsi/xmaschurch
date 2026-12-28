shader_type spatial;
// The source texture's alpha lies in [252,255] on every pixel, so the
// original silhouette can be retained with depth-writing opaque shading.
render_mode cull_disabled;
uniform sampler2D roof_color : source_color,filter_nearest_mipmap,repeat_enable;
uniform sampler2D roof_normal : hint_normal,filter_nearest_mipmap,repeat_enable;
uniform sampler2D snow_color : source_color,filter_nearest_mipmap,repeat_enable;
uniform sampler2D snow_normal : hint_normal,filter_nearest_mipmap,repeat_enable;
varying vec3 world;
varying float up;
void vertex() {
	world=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	up=normalize(MODEL_NORMAL_MATRIX*NORMAL).y;
}
float spot_hash(vec2 cell) {
	return fract(sin(dot(cell,vec2(127.13,311.77)))*43758.5453);
}
float patch_noise(vec2 p) {
	vec2 i=floor(p);
	vec2 f=smoothstep(vec2(0.),vec2(1.),fract(p));
	return mix(mix(spot_hash(i),spot_hash(i+vec2(1.,0.)),f.x),
		mix(spot_hash(i+vec2(0.,1.)),spot_hash(i+vec2(1.,1.)),f.x),f.y);
}
void fragment() {
	vec3 thatch=texture(roof_color,UV).rgb;
	vec2 snow_uv=world.xz*vec2(1.25,.94);
	vec3 dust=texture(snow_color,snow_uv).rgb;
	// Rough irregular crust, not repeated spots. The lower half keeps more
	// blown snow, as expected on a roof swept toward its own eaves.
	float lip=1.-smoothstep(3.45,4.70,world.y);
	vec2 sweep=world.xz*vec2(.72,1.32);
	float spread=patch_noise(sweep+vec2(3.6,-2.8));
	float grain=patch_noise(sweep*2.9+vec2(-6.1,7.3));
	float sheet=smoothstep(.36,.80,spread*.64+grain*.24+lip*.32);
	float frost=sheet*(.18+lip*.19)*smoothstep(.42,.90,up);
	// Snow caught in the thatch is chalk-white, not an icy blue strip.
	float fiber=dot(thatch,vec3(.213,.715,.072));
	vec3 roof=mix(thatch,vec3(fiber),.18)*mix(.97,1.10,spread);
	ALBEDO=mix(roof,vec3(.62,.67,.70)*(.89+.41*dot(dust,vec3(.20,.65,.15))),frost);
	ROUGHNESS=mix(clamp(.94-(fiber-.14)*.23,.85,.98),.97,frost);
	AO=mix(.91,1.0,smoothstep(.04,.31,fiber+frost*.26));
	SPECULAR=mix(.23,.18,frost);
	// Thatched roof is atlas-UV tangent space; windblown snow is projected
	// from horizontal world metres. Blend in view space, not encoded RGB.
	float fade=1.-smoothstep(7.5,21.,length(VERTEX));
	if (fade>.002) {
		vec3 n=normalize(NORMAL);
		vec3 roof_grad=vec3(0.);
		if (dot(TANGENT,TANGENT)>.02 && dot(BINORMAL,BINORMAL)>.02) {
			vec2 thatch_normal=texture(roof_normal,UV).rg*2.-1.;
			roof_grad=(normalize(TANGENT)*thatch_normal.x+normalize(BINORMAL)*thatch_normal.y)/sqrt(max(.3025,1.-dot(thatch_normal,thatch_normal)));
		}
		vec2 sn=texture(snow_normal,snow_uv).rg*2.-1.;
		vec3 snow_grad=(VIEW_MATRIX*vec4(sn.x,0.,-sn.y,0.)).xyz/sqrt(max(.3025,1.-dot(sn,sn)));
		vec3 grad=mix(roof_grad*.29,snow_grad*.24,frost);
		NORMAL=normalize(n+fade*(grad-n*dot(n,grad)));
	}
}
