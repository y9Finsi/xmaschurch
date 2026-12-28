shader_type spatial;
// Authored low-poly UV palette + existing metric PBR iron. Leave nothing emissive.
uniform sampler2D palette_map : source_color, filter_nearest, repeat_disable;
uniform sampler2D iron_pbr : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D iron_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform bool rubber = false;
uniform bool timber_seat = false;
uniform sampler2D seat_wood : source_color, filter_linear_mipmap, repeat_enable;
varying vec3 world_n;
varying vec3 local_p;
varying vec3 local_n;
varying vec3 world_p;
varying flat vec3 view_x;
varying flat vec3 view_y;
varying flat vec3 view_z;

void vertex(){
	world_n=normalize(MODEL_NORMAL_MATRIX*NORMAL);
	world_p = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
	local_p = VERTEX * vec3(length(MODEL_MATRIX[0].xyz),length(MODEL_MATRIX[1].xyz),length(MODEL_MATRIX[2].xyz));
	local_n = NORMAL;
	view_x = normalize(MODELVIEW_MATRIX[0].xyz);
	view_y = normalize(MODELVIEW_MATRIX[1].xyz);
	view_z = normalize(MODELVIEW_MATRIX[2].xyz);
}
vec2 slope(vec2 uv){return (texture(iron_normal,uv).rg-.5)*vec2(2.0,-2.0);}
void fragment(){
	vec3 src = texture(palette_map,UV).rgb;
	float val = dot(src,vec3(.25,.62,.13));
	float cool = smoothstep(.02,.30,max(src.g,src.b)-src.r);
	float warm = smoothstep(.04,.40,src.r-src.b);
	vec3 gray = mix(vec3(.035,.044,.047),vec3(.27,.29,.30),sqrt(val));
	vec3 color = mix(gray,mix(vec3(.055,.105,.112),vec3(.20,.29,.28),sqrt(val)),cool*.88);
	color = mix(color,mix(vec3(.10,.05,.038),vec3(.25,.15,.105),sqrt(val)),warm*.90);
	vec3 w=pow(abs(normalize(local_n)),vec3(5.));w/=max(dot(w,vec3(1)),.0001);
	vec2 u=local_p.zy*2.35+vec2(.31,.17),v=local_p.xz*2.35,t=local_p.xy*2.35+vec2(.19,.62);
	vec3 surf=texture(iron_pbr,u).rgb*w.x+texture(iron_pbr,v).rgb*w.y+texture(iron_pbr,t).rgb*w.z;
	float wear=dot(surf,vec3(.30,.58,.12));
	float scuff=smoothstep(.04,.19,wear);
	float lower=(1.-smoothstep(.07,.46,world_p.y));
	if (rubber){
		color=mix(vec3(.046,.048,.045),color*.65,.22+scuff*.34);
	}else{
		color=mix(color,vec3(.15,.10,.079),scuff*lower*.34);
	}
	if (timber_seat){vec3 wood=texture(seat_wood,local_p.xz*vec2(2.4,.74)).rgb;color=mix(vec3(.092,.065,.044),wood*.70,.60);}
	float frosting=smoothstep(.67,.96,normalize(world_n).y)*smoothstep(.16,.29,wear)*.22;
	ALBEDO=mix(color*mix(.68,1.22,scuff),vec3(.50,.57,.65),frosting);
	vec2 sx=slope(u),sy=slope(v),sz=slope(t);
	vec3 bump=w.x*(view_z*sx.x+view_y*sx.y)+w.y*(view_x*sy.x+view_z*sy.y)+w.z*(view_x*sz.x+view_y*sz.y);
	vec3 n=normalize(NORMAL);NORMAL=normalize(n+(bump-n*dot(n,bump))*(rubber?.09:.18));
	ROUGHNESS=rubber?.95:mix(.82,.61,scuff*.64);
	METALLIC=(rubber||timber_seat)?0.0:mix(.08,.27,scuff*.64);
	SPECULAR=rubber?.18:.26;
}
