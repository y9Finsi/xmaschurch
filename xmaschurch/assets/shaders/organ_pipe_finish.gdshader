shader_type spatial;

// Pipe ranks share one tin atlas; local height masks weather the foot and
// lip, not every tube with a repeated dark stripe. Geometry and LOD stay intact.
uniform sampler2D pigment : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D relief_map : hint_normal, filter_nearest_mipmap, repeat_enable;
uniform vec4 tone : source_color = vec4(1.0);
uniform float oxidation = .45;
uniform float mouth = .15;
varying vec3 stock;
varying vec3 local_normal;
varying flat vec3 dimensions;
varying flat float salt;
varying flat vec3 x_view;
varying flat vec3 y_view;
varying flat vec3 z_view;

void vertex() {
	stock = VERTEX;
	local_normal = NORMAL;
	dimensions = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	salt = fract(dot(MODEL_MATRIX[3].xyz, vec3(.43,.39,.63)));
	x_view = normalize(MODELVIEW_MATRIX[0].xyz);
	y_view = normalize(MODELVIEW_MATRIX[1].xyz);
	z_view = normalize(MODELVIEW_MATRIX[2].xyz);
}

void fragment() {
	float half_turn = atan(stock.x,-stock.z) / TAU;
	float v = clamp(stock.y + .5,0.0,1.0);
	vec2 map_pos = vec2(half_turn + salt * .71,(v-.2)*dimensions.y*.56 + salt * .43);
	vec4 old_tin = texture(pigment,map_pos);
	float freckle = smoothstep(.36,.73,texture(pigment,map_pos*vec2(4.0,1.65)+vec2(.370,.81)).a);
	float low = 1.0-smoothstep(.025,.27,v+(old_tin.a-.5)*.095);
	float lip = (1.0-smoothstep(.02,.11,abs(v-mouth))) * smoothstep(.27,.51,stock.z);
	float soot = clamp(oxidation * (.25 + freckle*.28 + low*.40 + lip*.21),.0,.85);
	vec3 clean = tone.rgb * (.57 + .53*old_tin.rgb);
	ALBEDO = mix(clean,clean * vec3(.59,.71,.67),soot);
	ROUGHNESS = max(.63,old_tin.a*.81+soot*.51);
	METALLIC = mix(.42,.23,soot);
	SPECULAR = .26;
	// Build a cylindrical direction frame to avoid the artificial seams of
	// the independent per-panel geometry UVs (also used for the pipe lips).
	vec3 radial = normalize(vec3(stock.x,.002,stock.z));
	vec3 around = normalize(radial.z*x_view-radial.x*z_view);
	vec3 along = y_view;
	vec2 wav = texture(relief_map,map_pos).rg*2.0-1.0;
	vec3 nd = normalize(NORMAL);
	vec3 perturb = around*wav.x + along*wav.y;
	NORMAL = normalize(nd + (perturb-nd*dot(nd,perturb)) * .075 * (1.0-abs(local_normal.y)));
}
