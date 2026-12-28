shader_type canvas_item;
// Local lip articulation in stable canvas coordinates. The input sprite is
// the cropped head, not an untrimmed 592x1032 texture.
uniform vec4 uv_rect = vec4(0.,0.,1.,1.);
uniform vec2 lip_center = vec2(314.,217.);
uniform float openness : hint_range(0.0, 1.0) = 0.0;
varying vec4 tint;

void vertex() { tint = COLOR; }

void fragment() {
	const vec2 atlas = vec2(592.,1032.);
	vec2 span = max(uv_rect.zw-uv_rect.xy,vec2(.0001));
	vec2 p = (uv_rect.xy + UV * span) * atlas;
	vec2 relative = p - lip_center;
	float f = 1. - smoothstep(.33,1.,length(relative/vec2(21.,19.)));
	// Authored opening is visible at rest; only a bounded local fold moves.
	p.y -= relative.y * f * openness * .41;
	vec2 sample_uv = (p/atlas-uv_rect.xy)/span;
	COLOR = texture(TEXTURE,sample_uv)*tint;
}
