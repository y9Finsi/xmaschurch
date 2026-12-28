shader_type spatial;
uniform sampler2D glaze : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D glaze_relief : hint_normal, repeat_enable, filter_linear_mipmap;

varying vec3 p;
varying vec3 tile_local;
varying vec3 world_n;
instance uniform float water_track = 0.0;
void vertex(){
	p = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
	tile_local = VERTEX;
	world_n = MODEL_NORMAL_MATRIX * NORMAL;
}
void fragment(){
	// Same 20 cm square tile on each orthogonal wall and floor, even when
	// the box UV repeats by face or the bathroom wall is rotated.
	vec3 major=abs(world_n);
	bool along_floor=major.y>max(major.x,major.z);
	bool along_side=!along_floor && major.x>major.z;
	vec2 uv=(along_floor ? p.xz : (along_side ? p.zy : p.xy))*5.;
	vec3 world_u=along_side ? vec3(0.,0.,1.) : vec3(1.,0.,0.);
	vec3 world_v=along_floor ? vec3(0.,0.,1.) : vec3(0.,1.,0.);
	vec2 edge = abs(fract(uv)-.5);
	float seam = smoothstep(.456,.49,max(edge.x,edge.y));
	float stain = fract(sin(dot(floor(uv),vec2(17.,61.)))*2453.);
	float deposits = fract(sin(dot(floor(uv * 12.0),vec2(17.14,31.31)))*2491.7);
	vec2 grain_uv=uv*.43;
	vec4 ceramic=texture(glaze,grain_uv);
	vec2 scan=texture(glaze_relief,grain_uv).rg*2.-1.;
	vec2 micro=vec2(scan.x,-scan.y)/sqrt(max(.3136,1.-dot(scan,scan)))*.17*(1.-seam*.78);
	// True slope of the already defined narrow recessed tile joint.
	// It is not generated from diffuse stains or the glaze pixels.
	bool x_edge=edge.x>edge.y;
	float border=clamp((max(edge.x,edge.y)-.456)/.034,0.,1.);
	float seam_slope=.00135*5.*6.*border*(1.-border)/.034;
	vec2 ceramic_gradient=micro+seam_slope*(x_edge ? vec2(sign(fract(uv.x)-.5),0.) : vec2(0.,sign(fract(uv.y)-.5)));
	vec3 n=normalize(NORMAL);
	vec3 gradient=(VIEW_MATRIX*vec4(world_u*ceramic_gradient.x+world_v*ceramic_gradient.y,0.)).xyz;
	NORMAL=normalize(n+gradient-n*dot(n,gradient));
	float ceramic_value=dot(ceramic.rgb,vec3(.2126,.7152,.0722));
	ALBEDO = mix(vec3(.36,.49,.46)*(.77+.21*stain+.04*deposits)*(.95+.10*ceramic_value),vec3(.16,.18,.14),seam);
	// Mineral marks under the faucet/shower and at the tub foot. The
	// larger wall falls off vertically; only the floor receives the stain
	// in the apron immediately next to the tub.
	vec2 leak = tile_local.xy - vec2(-.02, -.82);
	float is_floor = 1.0 - smoothstep(.024,.052,abs(tile_local.y));
	float wet_wall = (1.0-smoothstep(.035,.223,abs(leak.x + .037*sin(leak.y*7.1))))
		* (1.0-smoothstep(.14,.85,abs(leak.y)));
	float wet_floor = 1.0-smoothstep(.29,1.0,length((tile_local.xz-vec2(-.55,-.54))*vec2(1.26,2.28)));
	float wet = water_track*mix(wet_wall,wet_floor,is_floor)*mix(.69,1.0,stain);
	ALBEDO *= mix(vec3(1.0),vec3(.73,.83,.84),wet*(1.0-.55*seam));
	ROUGHNESS = mix(clamp(.48+ceramic.a*.26,.65,.77),.88,seam) - .14*wet*(1.0-seam);
	SPECULAR = .24;
}
