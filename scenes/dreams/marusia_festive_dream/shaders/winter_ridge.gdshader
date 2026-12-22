shader_type spatial;
render_mode vertex_lighting, diffuse_lambert, specular_disabled;
uniform sampler2D powder : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D crag : source_color, repeat_enable, filter_linear_mipmap;
varying vec3 surface_color;

void vertex() {
	// All of this basin is distant. Work per vertex, not per display pixel.
	// Fixed mip levels deliberately reject glittering sub-pixel snow grain.
	vec3 p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	vec3 n=normalize(MODEL_NORMAL_MATRIX*NORMAL);
	vec2 face_uv=vec2(dot(p.xz,vec2(.73,.68)),p.y)*.21;
	float stone=dot(textureLod(crag,face_uv,5.).rgb,vec3(.24,.63,.13));
	float grain=textureLod(powder,p.xz*.19,5.).r;
	float grit=.07*(grain-.50)+.04*sin(p.x*.061+p.z*.048);
	float cornice=smoothstep(.51,.85,n.y+clamp(p.y*.0026,-.09,.16)+grit);
	float ravine=smoothstep(-26.,47.,p.y);
	vec3 slate=mix(vec3(.073,.092,.116),vec3(.140,.137,.139),ravine);
	vec3 snow=mix(vec3(.25,.32,.38),vec3(.68,.72,.74),ravine);
	surface_color=mix(slate*(.83+.35*stone),snow*(.81+.33*grain),cornice);
}
void fragment() {
	ALBEDO=surface_color;
	ROUGHNESS=.96;
}
