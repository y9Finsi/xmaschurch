shader_type spatial;

// The Loafbrr atlas keeps its hand-authored field, frame and iron islands.
// Add CC0 timber grain only to wood; never paint it across a hinge, plate
// or window gap. Wood normals and roughness are paired with the cropped scan.
uniform sampler2D base_atlas : source_color, filter_nearest_mipmap, repeat_disable;
uniform sampler2D base_relief : hint_normal, filter_nearest_mipmap, repeat_disable;
uniform sampler2D grain_atlas : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D grain_relief : hint_normal, filter_nearest_mipmap, repeat_enable;
uniform vec4 board_tone : source_color = vec4(1.);
uniform int family = 0;
uniform bool is_frame = false;
uniform bool old_pull = false;
uniform bool use_base_relief = false;
varying vec3 local_point;
varying vec3 local_n;
varying flat vec2 salt;
varying flat vec3 right_view;
varying flat vec3 up_view;

void vertex() {
	local_point=VERTEX;
	local_n=NORMAL;
	salt = fract(vec2(dot(MODEL_MATRIX[3].xyz,vec3(.36,.17,.67)),dot(MODEL_MATRIX[3].xyz,vec3(.53,.4,.17))));
	right_view=normalize(MODELVIEW_MATRIX[0].xyz);
	up_view=normalize(MODELVIEW_MATRIX[1].xyz);
}

void fragment() {
	vec2 auv = (floor(UV*512.0)+.5)/512.0;
	vec3 old=textureGrad(base_atlas,auv,dFdx(UV),dFdy(UV)).rgb;
	float warm=clamp(old.r-old.b,.0,1.0);
	float wood=family >= 6 ? 1.0 : smoothstep(.013,.031,warm);
	float projection=wood*smoothstep(.34,.87,abs(local_n.z))*(is_frame ? .28 : 1.0);
	// The imported single leaf has handles modelled into the same surface.
	// Omit only those protruding cells where new attached pulls replace them.
	// The front/back faces, frame and all authored collision stay untouched.
	if (old_pull && abs(local_point.x+.8802)<.042 && abs(local_point.y-1.1184)<.183
			&& (local_point.z<-.004 || local_point.z>.092) && wood<.15) {
		discard;
	}
	float plank_idx=floor((local_point.x+.033)/.164);
	float wear=sin(plank_idx*3.17+salt.x*18.0)*.1;
	vec2 wood_uv=vec2(local_point.x*1.94+salt.x*.28,local_point.y*.68+salt.y*.32);
	vec4 roughwood=texture(grain_atlas,wood_uv);
	float roughgrain=dot(roughwood.rgb,vec3(.26,.62,.12));
	float base_value=dot(old,vec3(.25,.64,.11));
	float damp=1.0-smoothstep(.08,.55+.1*cos(local_point.x*17.),local_point.y);
	float wrist=1.0-smoothstep(.02,.22,length(vec2((local_point.x+.88)*.92,(local_point.y-1.12)*.51)));
	float paint=(family==3 || family==4 || family==6) ? .71 : .0;
	vec3 oak=old*vec3(1.06,.97,.86);
	oak=mix(oak,board_tone.rgb*(.26+base_value*1.5+roughgrain*.56), .56*projection);
	oak *= 1.0 + projection*(wear+roughgrain*.56-.063-damp*.21+wrist*.11);
	vec3 paintwood=board_tone.rgb* (.38 + base_value*1.22 + .56*roughgrain + wear*.46);
	oak=mix(oak,paintwood,paint*wood);
	vec3 cold_iron=old*vec3(1.06,1.005,.96);
	ALBEDO=mix(cold_iron,oak,wood);
	// Exterior portal: no painted light. On the hand-worn oak a satin
	// edge catches a real sconce, while the rain darkens only the bottom.
	// Other doors still use their room-specific authored profiles.
	float portal_wood = (!is_frame && family == 0) ? projection : 0.0;
	float handwear = portal_wood * wrist * (1.0 - damp);
	ALBEDO *= 1.0 + .06 * handwear;
	EMISSION=family == 0 ? vec3(0.0) : ALBEDO*(is_frame ? .024 : .043)*vec3(.81,.87,1.0);
	float wood_roughness = max(.82,roughwood.a);
	wood_roughness = mix(wood_roughness, max(.68, roughwood.a), max(handwear * .88, damp * portal_wood * .42));
	ROUGHNESS=mix(.89,wood_roughness,wood);
	METALLIC=(1.0-wood)*.18;
	SPECULAR=mix(mix(.21,.16,wood), .38, handwear);
	vec3 n=normalize(NORMAL);
	vec3 relief_vec=vec3(0.);
	// A supplied atlas normal belongs to the authored UV chart, not to the
	// metric wood scan. The painted bath leaf has no such atlas normal.
	if (use_base_relief && dot(TANGENT,TANGENT)>.02 && dot(BINORMAL,BINORMAL)>.02) {
		vec2 enc=texture(base_relief,auv).rg*2.0-1.0;
		relief_vec += .145*(normalize(TANGENT)*enc.x+normalize(BINORMAL)*enc.y)/sqrt(max(.3136,1.0-dot(enc,enc)));
	}
	if (projection > .002) {
		vec2 grain_normal=texture(grain_relief,wood_uv).rg*2.0-1.0;
		// wood_uv follows the local X/Y planes and may not share the
		// imported hinge or frame atlas's handedness.
		relief_vec += projection*.12*(right_view*grain_normal.x-up_view*grain_normal.y)/sqrt(max(.3136,1.0-dot(grain_normal,grain_normal)));
	}
	NORMAL=normalize(n+relief_vec-n*dot(n,relief_vec));
}

