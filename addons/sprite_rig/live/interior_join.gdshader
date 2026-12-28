shader_type canvas_item;
render_mode unshaded;

// The parent pivots this shallow backing with the jacket/coat. Only original
// paint well INSIDE its rest silhouette is eligible; it cannot extend the
// outer outline or put a second copy of the face over animated features.
uniform vec2 canvas_size = vec2(1.);
uniform vec2 body_band = vec2(.16,.55);
uniform bool write_normal = false;
uniform bool has_join_normal = false;
uniform sampler2D join_normal : hint_normal, filter_linear, repeat_disable;
varying vec2 direction;

void vertex() {
	direction = normalize(MODEL_MATRIX[0].xy);
}

void fragment() {
	vec4 pigment = texture(TEXTURE,UV);
	float body = smoothstep(body_band.x-.017,body_band.x+.027,UV.y)
		*(1.-smoothstep(body_band.y+.046,body_band.y+.113,UV.y));
	if (body < .001 || pigment.a < .91) discard;
	// Check the source, not screen derivatives and not cutout alpha.
	// ≥6 author texels / 1.9% body-height: intentionally keep all true outer edges.
	float radius = max(6., canvas_size.y*.018);
	vec2 span = vec2(radius)/canvas_size;
	float coverage = min(min(texture(TEXTURE,UV + vec2(span.x,0.)).a, texture(TEXTURE,UV - vec2(span.x,0.)).a),
		min(texture(TEXTURE,UV + vec2(0.,span.y)).a, texture(TEXTURE,UV - vec2(0.,span.y)).a));
	float diagonal = min(min(texture(TEXTURE,UV + span*.707).a, texture(TEXTURE,UV - span*.707).a),
		min(texture(TEXTURE,UV + span*vec2(.707,-.707)).a, texture(TEXTURE,UV + span*vec2(-.707,.707)).a));
	float alpha = body * smoothstep(.82,.99,min(coverage,diagonal));
	if (alpha < .001) discard;
	if (write_normal) {
		vec2 slope = has_join_normal ? texture(join_normal,UV).xy*2.-1. : vec2(0.);
		slope = mat2(vec2(direction.x,-direction.y),vec2(direction.y,direction.x))*slope;
		COLOR=vec4(slope*.5+.5,.35,alpha);
	} else {
		COLOR=vec4(pigment.rgb,alpha);
	}
}
