shader_type spatial;
#include "res://assets/materials/close_finishes/detail_projection.gdshaderinc"
uniform int detail_kind = 0;
uniform sampler2D detail_relief : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D detail_roughness : hint_default_white, filter_linear_mipmap, repeat_enable;

uniform bool lit_window;
uniform bool door_panel = false;
uniform bool concrete_panel = false;
uniform sampler2D powdered_paint : source_color, filter_nearest_mipmap, repeat_enable;
instance uniform vec4 door_tint : source_color = vec4(1.0);
uniform vec4 tint : source_color = vec4(1.0);
varying vec3 pos;
varying vec3 piece_center;
varying vec3 panel_vertex;

float rand2(vec2 p) {
	return fract(sin(dot(p, vec2(37.14, 65.73))) * 3471.9);
}

void vertex() {
	pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	piece_center = MODEL_MATRIX[3].xyz;
	panel_vertex = VERTEX;
}

void fragment() {
	vec2 uv = vec2(pos.x + pos.z, pos.y);
	float aggregate = rand2(floor(uv * 22.0));
	float runoff = rand2(floor(uv * vec2(8.0, 0.61)));
	ALBEDO = tint.rgb * COLOR.rgb * (0.80 + 0.18 * aggregate + 0.16 * runoff);
	ROUGHNESS = 0.94;
	// Add a fine continuous cement/old paint value grain, not a new hue.
	// Emissive panes must keep their existing optical treatment.
	if (!lit_window) {
		vec2 surface_uv = uv * (concrete_panel ? vec2(.90909091,1.81818182) : vec2(1.48,1.91));
		float wear = dot(texture(powdered_paint,surface_uv).rgb,vec3(.213,.715,.072));
		float tooth = clamp((wear-(concrete_panel ? .461 : .169))*(concrete_panel ? 1.45 : 3.6), -.20, .20);
		ALBEDO *= 1.0 + tooth * (door_panel ? .81 : .50);
		ROUGHNESS += .04 * tooth;
	}
	if (detail_kind != 0 && !lit_window) {
		vec3 n = normalize(NORMAL);
		vec3 w = detail_weights(mat3(INV_VIEW_MATRIX) * n);
		vec2 tiles = detail_kind == 1 ? vec2(.91, 1.82) : vec2(1.15, .70);
		NORMAL = detail_normal(detail_relief, pos, w, tiles, VIEW_MATRIX[0].xyz, VIEW_MATRIX[1].xyz, VIEW_MATRIX[2].xyz, n, detail_kind == 1 ? .23 : .28);
		ROUGHNESS = detail_kind == 1 ? clamp(detail_scalar(detail_roughness, pos, w, tiles), .80, .93) : .80;
		SPECULAR = .25;
	}

	if (door_panel) {
		vec2 rim = vec2(.431,1.011) - abs(panel_vertex.xy);
		float edge = (1.0-smoothstep(.008,.058,min(rim.x,rim.y))) * smoothstep(.37,.83,runoff);
		vec2 recess = (panel_vertex.xy-vec2(.314,-.025))*vec2(9.6,5.1);
		float hand = 1.0 - smoothstep(.16,.98,length(recess));
		ALBEDO *= door_tint.rgb * (1.0 + .29*edge - .19*hand*aggregate);
		ROUGHNESS -= .10*hand;
	}

	if (lit_window) {
		// Pause lights are in rooms, not in the world; neighbouring panes
		// should not all glow at the same exposure or temperature.
		vec2 seed = floor((piece_center.xz + vec2(piece_center.y * 0.75)) * 14.0);
		float window_strength = mix(.39, 2.22, pow(rand2(seed),1.6));
		float ahead = mix(0.63, 1.0, smoothstep(-0.66, -0.19, pos.y - piece_center.y));
		float curtain = mix(0.78, 1.0, smoothstep(0.17, 0.7, rand2(floor(uv * vec2(10.0, 3.1)))));
		// Keep detail low-frequency for a facade seen through snow.
		float fabric = rand2(seed + vec2(21.0,43.0));
		float blinds = mix(.81,1.0,smoothstep(-.31,.05,pos.y-piece_center.y));
		vec3 temperature = mix(vec3(1.11,.87,.72), vec3(.83,1.0,1.13),step(.69,fabric));
		EMISSION = COLOR.rgb * window_strength * ahead * curtain * blinds * temperature;
	}
}
