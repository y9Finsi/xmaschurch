shader_type canvas_item;
// Local articulation around the supplied lip pixels, not the padded crop.
uniform vec4 uv_rect = vec4(0.,0.,1.,1.);
uniform vec2 lip_center = vec2(297.,245.);
uniform float openness : hint_range(0.,1.) = 0.;
varying vec4 tint;

void vertex() { tint = COLOR; }

void fragment() {
	const vec2 atlas = vec2(672.,1492.);
	vec2 span=max(uv_rect.zw-uv_rect.xy,vec2(.0001));
	vec2 p=(uv_rect.xy+UV*span)*atlas;
	vec2 d=p-lip_center;
	float f=1.-smoothstep(.26,1.,length(d/vec2(20.,17.)));
	p.y -= d.y * openness * f * .37;
	p.x -= d.x * openness * f * .06;
	COLOR=texture(TEXTURE,(p/atlas-uv_rect.xy)/span)*tint;
}
