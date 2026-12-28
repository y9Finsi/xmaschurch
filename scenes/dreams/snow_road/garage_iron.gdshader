shader_type spatial;
// Old enamel over real steel: frost and oxide are not metallic. Object-metre
// projection follows the moving leaf independently of the camera and snow.
uniform vec3 coat : source_color = vec3(.275,.326,.343);
uniform sampler2D corrosion : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D corrosion_normal : hint_normal, repeat_enable, filter_linear_mipmap;
uniform bool stamped_leaf = false;
varying vec3 metric_p;
varying vec3 axis;
varying flat vec3 view_x;
varying flat vec3 view_y;
varying flat vec3 view_z;
void vertex(){
	metric_p=VERTEX*vec3(length(MODEL_MATRIX[0].xyz),length(MODEL_MATRIX[1].xyz),length(MODEL_MATRIX[2].xyz));
	axis=NORMAL;
	view_x=normalize(MODELVIEW_MATRIX[0].xyz);
	view_y=normalize(MODELVIEW_MATRIX[1].xyz);
	view_z=normalize(MODELVIEW_MATRIX[2].xyz);
}
void fragment(){
	vec3 direction=abs(normalize(axis));
	bool side_face=direction.x>direction.z;
	bool cap=direction.y>max(direction.x,direction.z);
	vec2 p=cap ? metric_p.xz : vec2(side_face ? metric_p.z : metric_p.x,-metric_p.y);
	vec2 uv=p*vec2(1.18,1.43)+vec2(.13,.41);
	vec4 stale=texture(corrosion,uv);
	float lower=1.0-smoothstep(-.97,-.45,metric_p.y+stale.g*.19);
	float scar=smoothstep(.72,.93,stale.a+lower*.15) *.73;
	float ridge=stamped_leaf && !cap ? cos(p.x*52.0):0.0;
	float exposed=smoothstep(.55,.83,-ridge*.34 + stale.r*.68+.27)*(1.0-lower*.75);
	float near_finish=1.0-smoothstep(8.0,17.0,length(VERTEX));
	vec3 oxidized=mix(coat*.61,vec3(.11,.061,.041),scar*lower*.73);
	vec3 pigment=mix(coat, oxidized, clamp(scar+lower*.42,0.0,1.0));
	ALBEDO=mix(coat,pigment*(.96+.12*ridge),near_finish);
	ROUGHNESS=mix(.78,clamp(.65+.31*stale.a+.07*scar-.12*exposed,.62,.97),near_finish);
	METALLIC=mix(.14,.11+.52*exposed,near_finish);
	SPECULAR=.27;
	if (near_finish > .001) {
		vec2 bump=texture(corrosion_normal,uv).rg*2.0-1.0;
		vec3 u=side_face && !cap ? view_z : view_x;
		vec3 v=cap ? -view_z : view_y;
		vec3 n=normalize(NORMAL);
		vec3 g=u*(.17*bump.x+.09*ridge)+.17*v*bump.y;
		NORMAL=normalize(n+(g-n*dot(n,g))*near_finish);
		AO=1.0-.17*lower*scar*near_finish;
	}
}
