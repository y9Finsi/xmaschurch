shader_type spatial;
render_mode cull_disabled;

// The author's atlas is the base, including the hinges. A restrained
// macro grain sits in cabin-local metres rather than stretching atlas
// islands. Both channels of the added grain are the original paired wood.
uniform sampler2D authored_color : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D authored_relief : hint_normal, filter_nearest_mipmap, repeat_enable;
uniform sampler2D authored_orm : filter_nearest_mipmap, repeat_enable;
uniform sampler2D worn_wood : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D wood_relief : hint_normal, filter_nearest_mipmap, repeat_enable;
uniform vec4 tint : source_color = vec4(.85, .76, .64, 1.0);
varying vec2 panel_uv;
varying vec2 panel_m;
varying float face_wood;
varying flat vec3 x_view;
varying flat vec3 y_view;

void vertex() {
	panel_m = VERTEX.xy * vec2(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz));
	panel_uv = vec2(panel_m.y * .66, panel_m.x * 2.95);
	face_wood = abs(NORMAL.z);
	x_view = normalize(MODELVIEW_MATRIX[0].xyz);
	y_view = normalize(MODELVIEW_MATRIX[1].xyz);
}

void fragment() {
	vec2 snapped = (floor(UV*256.0)+.5)/256.0;
	vec3 original = textureGrad(authored_color, snapped,dFdx(UV),dFdy(UV)).rgb;
	vec3 wood = texture(worn_wood, panel_uv).rgb;
	// Dark hinge markings are from the atlas, not a height signal.
	float weight = smoothstep(.035,.21,dot(original, vec3(.2126,.7152,.0722))) * face_wood;
	float board_u = (panel_m.x + .035) / .197;
	float board_side = fract(board_u)-.5;
	float seam = 1.0 - smoothstep(.015,.057,abs(board_side));
	float stain = .75 + .29*fract(sin(floor(board_u+.5)*62.12 + 4.04)*118.77);
	float damp = smoothstep(.08,.76,panel_m.y + .08*sin(panel_m.x*25.0));
	vec3 grain = mix(vec3(.59,.66,.72), vec3(.88,.83,.76), smoothstep(.055,.30,dot(wood, vec3(.22,.65,.13))));
	vec3 finish = (.68+wood*1.64)*grain*stain*mix(.69,1.05,damp)*(1.0-.30*seam);
	ALBEDO = original*tint.rgb*mix(vec3(1.0),finish,.95*weight);
	vec3 channels = texture(authored_orm, UV).rgb;
	float near_leaf = 1.0 - smoothstep(8.0,18.0,length(VERTEX));
	float dry = mix(channels.g,max(.72,channels.g),weight);
	ROUGHNESS = mix(dry,max(.70,dry-.13),weight*near_leaf*(1.0-damp));
	METALLIC = channels.b;
	SPECULAR = mix(.17,.27,weight*near_leaf*(1.0-damp));
	if (near_leaf > .001) {
		// R in the current registered ORM is flat white. The occlusion here
		// is limited to the narrow board recess, not lifted from painted marks.
		AO = 1.0 - .24 * seam * weight * near_leaf;
		vec3 n = normalize(NORMAL);
		vec3 change = vec3(0.0);
		// Imported tangent generation can yield empty frames at atlas seams.
		if (dot(TANGENT,TANGENT) > .02 && dot(BINORMAL,BINORMAL) > .02) {
			vec2 baked = texture(authored_relief, UV).rg * 2.0 - 1.0;
			change = .22 * (normalize(TANGENT) * baked.x + normalize(BINORMAL) * baked.y);
		}
		if (weight > .001) {
			vec2 d = texture(wood_relief, panel_uv).rg * 2.0 - 1.0;
			float shoulder = sign(board_side) * smoothstep(.007,.026,abs(board_side))
				* (1.0-smoothstep(.032,.077,abs(board_side)));
			change += weight * (.27 * (y_view*d.x-x_view*d.y) - .16*x_view*shoulder);
		}
		NORMAL = normalize(n + near_leaf * (change - n * dot(n,change)));
	}
}
