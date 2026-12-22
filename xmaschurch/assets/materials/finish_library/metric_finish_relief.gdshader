shader_type spatial;

// Share metric-space finishes between authored props and the organ MultiMeshes.
// Transform column lengths include each MultiMesh instance's non-uniform scale.
// Use the same metric axes and rotations for the finish and its matching relief.
uniform sampler2D relief_map : hint_normal, filter_nearest_mipmap, repeat_enable;
uniform float relief_strength : hint_range(0.0, 0.5) = 0.19;
uniform sampler2D finish_map : source_color, filter_nearest_mipmap, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0);
uniform vec2 repeats_per_metre = vec2(1.0);
uniform float finish_metallic : hint_range(0.0, 1.0) = 0.0;
uniform float finish_specular : hint_range(0.0, 1.0) = 0.28;
uniform bool wood_grain = false;
// For unit MultiMesh boxes 0 means follow the longest dimension. For preset
// mesh dimensions (e.g. the lectern) set 1, 2 or 3 for the X, Y or Z axis.
uniform int grain_axis : hint_range(0, 3) = 0;
uniform float roughness_floor : hint_range(0.0, 1.0) = 0.0;
uniform bool varied_instances = false;

varying vec3 metric_point;
varying vec3 surface_direction;
varying flat vec2 variation;
varying flat vec3 metric_x_view;
varying flat vec3 metric_y_view;
varying flat vec3 metric_z_view;

void vertex() {
	vec3 scale_m = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	metric_point = VERTEX * scale_m;
	surface_direction = NORMAL;
	metric_x_view = normalize(MODELVIEW_MATRIX[0].xyz);
	metric_y_view = normalize(MODELVIEW_MATRIX[1].xyz);
	metric_z_view = normalize(MODELVIEW_MATRIX[2].xyz);
	int axis = grain_axis;
	if (wood_grain && axis == 0) {
		axis = (scale_m.y >= scale_m.x && scale_m.y >= scale_m.z) ? 2 : ((scale_m.z >= scale_m.x) ? 3 : 1);
	}
	// Source wood is horizontal. Rotate its U axis along the length of the stock.
	if (axis == 2) {
		metric_point = metric_point.yxz;
		surface_direction = surface_direction.yxz;
		vec3 x_axis = metric_x_view;
		metric_x_view = metric_y_view;
		metric_y_view = x_axis;
	} else if (axis == 3) {
		metric_point = metric_point.zyx;
		surface_direction = surface_direction.zyx;
		vec3 x_axis = metric_x_view;
		metric_x_view = metric_z_view;
		metric_z_view = x_axis;
	}
	variation = varied_instances ? fract(vec2(dot(MODEL_MATRIX[3].xyz, vec3(0.43, 0.71, 0.37)),
			dot(MODEL_MATRIX[3].xyz, vec3(0.73, 0.29, 0.57)))) : vec2(0.0);
}

vec2 relief_gradient(vec2 uv) {
	vec2 slope = texture(relief_map, uv).rg * 2.0 - 1.0;
	float normal_z = sqrt(max(1.0 - dot(slope, slope), 0.36));
	// GL Y points towards decreasing image V. Transform derivatives back to
	// the original view-space surface rather than blending tangent frames.
	return vec2(slope.x, -slope.y) / normal_z;
}

void fragment() {
	vec3 p = metric_point;
	vec3 weights = pow(abs(normalize(surface_direction)), vec3(5.0));
	weights /= max(dot(weights, vec3(1.0)), 0.0001);
	// Triplanar sampling avoids a stretched front or an axial wrap seam on pipes.
	vec2 uv_x = p.zy * repeats_per_metre + variation + vec2(0.13, 0.47);
	vec4 x = texture(finish_map, uv_x);
	vec2 uv_y = p.xz * repeats_per_metre + variation + vec2(0.49, 0.23);
	vec4 y = texture(finish_map, uv_y);
	vec2 uv_z = p.xy * repeats_per_metre + variation;
	vec4 z = texture(finish_map, uv_z);
	vec4 surface = x * weights.x + y * weights.y + z * weights.z;
	ALBEDO = surface.rgb * tint.rgb * (wood_grain ? 1.0 - weights.x * 0.12 : 1.0);
	ROUGHNESS = max(surface.a, roughness_floor);
	METALLIC = finish_metallic;
	SPECULAR = finish_specular;

	vec2 x_slope = relief_gradient(uv_x);
	vec2 y_slope = relief_gradient(uv_y);
	vec2 z_slope = relief_gradient(uv_z);
	vec3 gradient = weights.x * (metric_z_view * x_slope.x + metric_y_view * x_slope.y)
		+ weights.y * (metric_x_view * y_slope.x + metric_z_view * y_slope.y)
		+ weights.z * (metric_x_view * z_slope.x + metric_y_view * z_slope.y);
	vec3 n = normalize(NORMAL);
	NORMAL = normalize(n + relief_strength * (gradient - n * dot(n, gradient)));
}
