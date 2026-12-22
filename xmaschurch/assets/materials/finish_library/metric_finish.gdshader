shader_type spatial;

// Share metric-space finishes between authored props and the organ MultiMeshes.
// Transform column lengths include each MultiMesh instance's non-uniform scale.
// We never alter VERTEX, the normal used for lighting, or the original topology.
uniform sampler2D finish_map : source_color, filter_nearest_mipmap, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0);
uniform vec2 repeats_per_metre = vec2(1.0);
uniform float finish_metallic : hint_range(0.0, 1.0) = 0.0;
uniform float finish_specular : hint_range(0.0, 1.0) = 0.28;
uniform bool wood_grain = false;
// For unit MultiMesh boxes 0 means follow the longest dimension. For preset
// mesh dimensions (e.g. the lectern) set 1, 2 or 3 for the X, Y or Z axis.
uniform int grain_axis : hint_range(0, 3) = 0;
uniform bool varied_instances = false;

varying vec3 metric_point;
varying vec3 surface_direction;
varying flat vec2 variation;

void vertex() {
	vec3 scale_m = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	metric_point = VERTEX * scale_m;
	surface_direction = NORMAL;
	int axis = grain_axis;
	if (wood_grain && axis == 0) {
		axis = (scale_m.y >= scale_m.x && scale_m.y >= scale_m.z) ? 2 : ((scale_m.z >= scale_m.x) ? 3 : 1);
	}
	// Source wood is horizontal. Rotate its U axis along the length of the stock.
	if (axis == 2) {
		metric_point = metric_point.yxz;
		surface_direction = surface_direction.yxz;
	} else if (axis == 3) {
		metric_point = metric_point.zyx;
		surface_direction = surface_direction.zyx;
	}
	variation = varied_instances ? fract(vec2(dot(MODEL_MATRIX[3].xyz, vec3(0.43, 0.71, 0.37)),
			dot(MODEL_MATRIX[3].xyz, vec3(0.73, 0.29, 0.57)))) : vec2(0.0);
}

void fragment() {
	vec3 p = metric_point;
	vec3 weights = pow(abs(normalize(surface_direction)), vec3(5.0));
	weights /= max(dot(weights, vec3(1.0)), 0.0001);
	// Triplanar sampling avoids a stretched front or an axial wrap seam on pipes.
	vec4 x = texture(finish_map, p.zy * repeats_per_metre + variation + vec2(0.13, 0.47));
	vec4 y = texture(finish_map, p.xz * repeats_per_metre + variation + vec2(0.49, 0.23));
	vec4 z = texture(finish_map, p.xy * repeats_per_metre + variation);
	vec4 surface = x * weights.x + y * weights.y + z * weights.z;
	ALBEDO = surface.rgb * tint.rgb * (wood_grain ? 1.0 - weights.x * 0.12 : 1.0);
	ROUGHNESS = surface.a;
	METALLIC = finish_metallic;
	SPECULAR = finish_specular;
}
