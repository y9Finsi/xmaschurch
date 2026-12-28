shader_type spatial;
render_mode cull_disabled, diffuse_lambert;
uniform sampler2D atlas : source_color, filter_nearest_mipmap;
uniform float snow = .55;
instance uniform float pose = 0.;
// Environment stones only. Never apply the stone weathering to an actor,
// cemetery silhouette, torch/lamp, or any of the authored statue poses.
uniform bool pbr_rock = false;
uniform sampler2D rock_relief : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_packed : filter_linear_mipmap, repeat_enable;
varying vec3 world_axis;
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
	world_axis = normalize(MODEL_NORMAL_MATRIX*NORMAL);
	slope = world_axis.y;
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
	if (pbr_rock) {
		float near_material = 1.0 - smoothstep(7.0, 18.0, length(VERTEX));
		if (near_material > .002) {
			// Metric microstructure only; the original rock atlas continues to
			// describe the boulder's sediment layers and authored color.
			vec3 axis = abs(normalize(world_axis));
			vec2 tex_uv = world.xz * 1.65;
			if (axis.y < max(axis.x, axis.z)) {
				tex_uv = vec2(axis.x > axis.z ? world.z : world.x, -world.y) * 1.65;
			}
			vec2 data = texture(rock_packed, tex_uv).rg;
			vec2 bump = texture(rock_relief, tex_uv).rg * 2.0 - 1.0;
			vec3 slope_world = axis.y >= max(axis.x, axis.z) ? vec3(bump.x,0.0,-bump.y)
				: (axis.x > axis.z ? vec3(0.0,bump.y,bump.x) : vec3(bump.x,bump.y,0.0));
			vec3 grad = (VIEW_MATRIX * vec4(slope_world,0.0)).xyz;
			vec3 n = normalize(NORMAL);
			float uncovered = 1.0 - frost;
			NORMAL = normalize(n + (grad - n*dot(n,grad)) * .24 * near_material * uncovered);
			ROUGHNESS = mix(ROUGHNESS, mix(clamp(data.g,.78,.97),.97,frost), near_material);
			AO = mix(1.0, data.r, .55 * near_material * uncovered);
			ALBEDO = mix(ALBEDO, mix(rock,vec3(.66,.69,.72)*(.81+.19*grit),frost),near_material);
			EMISSION *= 1.0 - .94 * near_material;
		}
	}
}
