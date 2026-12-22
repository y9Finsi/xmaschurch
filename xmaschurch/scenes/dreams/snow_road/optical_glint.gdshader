shader_type spatial;
render_mode unshaded,blend_add,cull_disabled,depth_draw_never;
// Physical 12-cm bloom card, still depth tested and excluded from Liza's camera.
// Updating a uniform is immediate; Sprite3D.modulate rebuilds its mesh deferred
// and used to reveal the ring one or two rendered frames AFTER the shutter.
uniform float power=0.;
void vertex(){
	vec3 c=(VIEW_MATRIX*MODEL_MATRIX[3]).xyz;
	POSITION=PROJECTION_MATRIX*vec4(c+vec3(VERTEX.xy,0.),1.);
}
void fragment(){
	vec2 p=UV*2.-1.;float r=length(p);
	float core=1.-smoothstep(.06,.245,r);
	float bloom=exp(-4.7*r*r)*(1.-smoothstep(.48,1.,r));
	float glare=power*(core+.44*bloom);
	if(glare<.002){discard;}
	ALBEDO=vec3(1.21,1.075,.88);ALPHA=clamp(glare,0.,1.);
}
