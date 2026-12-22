// Converts the shared seated atlas UV back to the authored Pose II pixels.
const vec2 atlas = vec2(592.0, 1032.0);
const vec2 registration = vec2(66.0, 2.0);
const vec2 pixels_to_atlas = .75 * vec2(.695, .690);
const vec2 source_origin = vec2(414.0, 124.0);

vec2 pose2_source(vec2 uv) {
	return (uv * atlas - registration) / pixels_to_atlas + source_origin;
}

vec2 pose2_uv(vec2 source) {
	return ((source - source_origin) * pixels_to_atlas + registration) / atlas;
}
