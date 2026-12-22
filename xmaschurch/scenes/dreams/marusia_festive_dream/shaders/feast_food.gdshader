shader_type spatial;
render_mode diffuse_burley;
uniform sampler2D dish : source_color,filter_linear_mipmap_anisotropic;
uniform vec3 bbox_min;
uniform vec3 bbox_span = vec3(1.);
uniform vec4 crop;
uniform vec4 crust;
uniform float dish_roughness=.38;
varying vec3 q;
varying vec3 n;
void vertex(){q=(VERTEX-bbox_min)/max(bbox_span,vec3(.00001))-.5;n=NORMAL;}
void fragment(){
	vec2 top=crop.xy+q.xz*crop.zw;
	vec2 side=crust.xy+vec2(sin(atan(q.z,q.x)*3.),-q.y)*crust.zw;
	float blend=smoothstep(.22,.62,normalize(n).y);
	vec3 food=mix(texture(dish,side).rgb,texture(dish,top).rgb,blend);
	ALBEDO=food*vec3(.94,.90,.86);
	ROUGHNESS=clamp(dish_roughness+.18*(.55-dot(food,vec3(.22,.64,.14))),.18,.72);
	SPECULAR=.48;
}
