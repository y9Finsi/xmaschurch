shader_type spatial;
render_mode cull_disabled, diffuse_lambert;
uniform sampler2D atlas : source_color, filter_nearest_mipmap;
uniform float snow = .55;
instance uniform float pose = 0.;
uniform bool lamp = false;
varying vec3 world;
varying float slope;
varying float elevation;

float fleck(vec3 p){
	vec3 q = fract(p*vec3(.1031,.1030,.0973));
	q += dot(q,q.yzx+33.33);
	return fract((q.x+q.y)*q.z);
}

void vertex(){
	// The plinth stays fixed. Bend the torso from the waist, then bow
	// the head and draw the wing tips inward around the shoulder blades.
	if (pose != 0. && VERTEX.y>1.24) {
		float wing = smoothstep(.38,1.3,abs(VERTEX.x));
		float bend = pose*(.22*smoothstep(1.62,2.55,VERTEX.y)+.36*smoothstep(2.85,3.45,VERTEX.y)*(1.-wing));
		mat2 bow = mat2(vec2(cos(bend),-sin(bend)),vec2(sin(bend),cos(bend)));
		VERTEX.yz = bow*(VERTEX.yz-vec2(2.28,0.))+vec2(2.28,0.);
		NORMAL.yz = bow*NORMAL.yz;
		VERTEX.z -= wing*pose*.59;
		VERTEX.x *= 1.-wing*pose*.17;
	}
	world = (MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	slope = normalize(MODEL_NORMAL_MATRIX*NORMAL).y;
	elevation = world.y-MODEL_MATRIX[3].y;
}
void fragment(){
	vec4 stone = texture(atlas,UV);
	if (stone.a < .45) discard;
	vec3 cell = floor(world*24.);
	float grit = fleck(cell);
	float stain = fleck(floor(cell/6.));
	float pitting = (grit-.5)*.26+(stain-.5)*.23;
	float frost = smoothstep(.45,.88,slope+pitting)*snow;
	float grey = dot(stone.rgb,vec3(.25,.61,.14));
	vec3 rock = mix(stone.rgb,vec3(grey),.64)*vec3(.79,.84,.90);
	rock *= (1.+pitting)*mix(.54,1.,smoothstep(.02,.56,elevation));
	ALBEDO = mix(rock,vec3(.62,.72,.84)*(.8+.2*grit),frost);
	ROUGHNESS = .94;
	SPECULAR = .16;
	EMISSION = ALBEDO*.062;
	if(lamp){
		float ember = smoothstep(.23,.62,stone.r)*smoothstep(.045,.19,stone.r-stone.b);
		EMISSION += vec3(2.,.84,.26)*ember*(.97+.05*sin(TIME*5.3+world.z));
	}
}
