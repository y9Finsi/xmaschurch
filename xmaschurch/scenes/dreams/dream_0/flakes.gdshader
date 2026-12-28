shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
uniform bool soft_flakes = true;
varying float opacity;
void vertex(){
	vec3 p = MODEL_MATRIX[3].xyz;
	float d = distance(CAMERA_POSITION_WORLD,p);
	opacity = smoothstep(1.3,3.8,d)*(1.-smoothstep(15.,27.,d));
	if (abs(p.x-16.) < 1.46 && p.z>58.45 && p.y<5.8) opacity=0.;
	MODELVIEW_MATRIX = VIEW_MATRIX*mat4(vec4(INV_VIEW_MATRIX[0].xyz*length(MODEL_MATRIX[0].xyz),0.),
		vec4(INV_VIEW_MATRIX[1].xyz*length(MODEL_MATRIX[1].xyz),0.),INV_VIEW_MATRIX[2],MODEL_MATRIX[3]);
}
void fragment(){
	ALBEDO = vec3(.65,.73,.9);
	ALPHA = .61*opacity*(1.-smoothstep(.1,.5,length(UV-.5)));
}
