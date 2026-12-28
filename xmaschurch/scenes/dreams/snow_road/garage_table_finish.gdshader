shader_type spatial;
// Keep the authored table/UV image exactly. Modulate only the close light
// response of the playable garage's surface, not matching kitchen models.
uniform sampler2D original_atlas : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D wood_finish : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D wood_relief : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec4 source_tone : source_color = vec4(1.0);
uniform float original_roughness = .88;
uniform float original_specular = .5;
varying vec3 wood_point;
varying float top;
varying flat vec3 u_view;
varying flat vec3 v_view;
void vertex(){
	wood_point=VERTEX*vec3(length(MODEL_MATRIX[0].xyz),length(MODEL_MATRIX[1].xyz),length(MODEL_MATRIX[2].xyz));
	top=smoothstep(.55,.92,abs(NORMAL.y));
	u_view=normalize(MODELVIEW_MATRIX[0].xyz);
	v_view=-normalize(MODELVIEW_MATRIX[2].xyz);
}
void fragment(){
	ALBEDO=texture(original_atlas,UV).rgb*source_tone.rgb;
	ROUGHNESS=original_roughness;
	SPECULAR=original_specular;
	float close_finish=top*(1.0-smoothstep(5.0,13.0,length(VERTEX)));
	if(close_finish>.001){
		// Surface grain comes from the registered dry wood pair, not from
		// painted scratches, highlights or the decorative ring decal.
		vec2 uv=wood_point.xz*vec2(.82,1.77)+vec2(.18,.61);
		vec4 finish=texture(wood_finish,uv);
		vec2 slope=texture(wood_relief,uv).rg*2.0-1.0;
		vec3 n=normalize(NORMAL);
		vec3 d=u_view*slope.x+v_view*slope.y;
		NORMAL=normalize(n+.17*close_finish*(d-n*dot(n,d)));
		ROUGHNESS=mix(original_roughness,clamp(finish.a,.76,.96),close_finish);
		SPECULAR=mix(original_specular,.27,close_finish);
	}
}
