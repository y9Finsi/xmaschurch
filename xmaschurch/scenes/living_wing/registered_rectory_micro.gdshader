shader_type spatial;
// The artist's large UV print stays fixed; a real matched color + normal
// micro-layer dresses the underlying material in metres, not atlas pixels.
uniform sampler2D authored : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D micro_color : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D micro_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec4 base_tint : source_color = vec4(1.);
uniform vec2 repeats_per_m = vec2(3.,3.);
uniform float reveal = .21;
uniform float shade_strength = .10;
uniform float rough_floor = .91;
uniform float metallic = 0.;
uniform float specular = .2;
uniform float packed_roughness = .45;
uniform float micro_reference = .25;
varying vec3 metric;
varying vec3 local_n;
varying flat vec3 x_view;
varying flat vec3 y_view;
varying flat vec3 z_view;

void vertex() {
	metric = VERTEX*vec3(length(MODEL_MATRIX[0].xyz),length(MODEL_MATRIX[1].xyz),length(MODEL_MATRIX[2].xyz));
	local_n=NORMAL;
	x_view=normalize(MODELVIEW_MATRIX[0].xyz);
	y_view=normalize(MODELVIEW_MATRIX[1].xyz);
	z_view=normalize(MODELVIEW_MATRIX[2].xyz);
}
vec2 grad(sampler2D map,vec2 p,vec2 dx,vec2 dy) {
	vec2 g=textureGrad(map,p,dx,dy).rg*2.-1.;
	return vec2(g.x,-g.y)/sqrt(max(.3136,1.-dot(g,g)));
}
void fragment() {
	vec3 a=texture(authored,UV).rgb * base_tint.rgb;
	vec3 weights=pow(abs(normalize(local_n)),vec3(6.));
	weights=max(vec3(0.),weights-.018);
	weights/=max(dot(vec3(1.),weights),.0001);
	vec2 u=metric.zy*repeats_per_m;
	vec2 v=metric.xz*repeats_per_m;
	vec2 w=metric.xy*repeats_per_m;
	vec2 udx=dFdx(u), udy=dFdy(u), vdx=dFdx(v), vdy=dFdy(v), wdx=dFdx(w), wdy=dFdy(w);
	vec4 d=vec4(0.);
	if (weights.x>.001) { d+=textureGrad(micro_color,u,udx,udy)*weights.x; }
	if (weights.y>.001) { d+=textureGrad(micro_color,v,vdx,vdy)*weights.y; }
	if (weights.z>.001) { d+=textureGrad(micro_color,w,wdx,wdy)*weights.z; }
	float light_value=dot(d.rgb,vec3(.2126,.7152,.0722));
	float paired_detail=clamp((light_value-micro_reference)*1.6,-.32,.32);
	ALBEDO=a*(1.+shade_strength*paired_detail);
	ROUGHNESS=clamp(mix(rough_floor,d.a,packed_roughness),.63,1.);
	METALLIC=metallic;
	SPECULAR=specular;
	float fade=1.-smoothstep(7.,17.,length(VERTEX));
	if (fade>.002) {
		vec2 p=weights.x>.001 ? grad(micro_normal,u,udx,udy) : vec2(0.);
		vec2 q=weights.y>.001 ? grad(micro_normal,v,vdx,vdy) : vec2(0.);
		vec2 r=weights.z>.001 ? grad(micro_normal,w,wdx,wdy) : vec2(0.);
		vec3 projected=weights.x*(z_view*p.x+y_view*p.y)+weights.y*(x_view*q.x+z_view*q.y)+weights.z*(x_view*r.x+y_view*r.y);
		vec3 n=normalize(NORMAL);
		NORMAL=normalize(n+fade*reveal*(projected-n*dot(n,projected)));
	}
}
