shader_type spatial;
render_mode cull_disabled, depth_prepass_alpha;
uniform sampler2D painting : source_color, filter_linear_mipmap, repeat_disable;
uniform float nod = 0.;
void vertex(){
	vec3 side = normalize(cross(vec3(0.,1.,0.),INV_VIEW_MATRIX[2].xyz));
	MODELVIEW_MATRIX = VIEW_MATRIX*mat4(vec4(side,0.),vec4(0.,1.,0.,0.),vec4(cross(side,vec3(0.,1.,0.)),0.),MODEL_MATRIX[3]);
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	float chest = 1.-smoothstep(.27,.82,UV.y);
	VERTEX.y += .008*chest*sin(2.65*TIME)-nod*.034*(1.-smoothstep(.13,.28,UV.y));
	VERTEX.x += .009*chest*sin(1.3*TIME);
}
void fragment(){
	vec4 c = texture(painting,UV);
	float glow = exp(-95.*dot((UV-vec2(.83,.64))*vec2(1.,2.4),(UV-vec2(.83,.64))*vec2(1.,2.4)));
	ALBEDO = c.rgb;
	ROUGHNESS = .93;
	EMISSION = c.rgb*(.24+glow*vec3(3.1,2.1,.85)*(1.+.05*sin(TIME*9.)));
	ALPHA = c.a;
}
