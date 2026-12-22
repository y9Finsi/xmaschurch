shader_type spatial;
uniform sampler2D dish : source_color,filter_linear_mipmap_anisotropic;
uniform vec4 crop;
uniform vec4 crust;
uniform vec2 span;
uniform vec4 tint : source_color;
varying vec3 coord;
varying vec3 normal;
void vertex(){coord=VERTEX;normal=NORMAL;}
void fragment(){
	vec2 planar = coord.xz / span;
	vec2 top = crop.xy + planar * crop.zw;
	vec2 strip = crust.xy + vec2(sin(atan(coord.z,coord.x)*3.),-coord.y)*crust.zw;
	vec3 face = texture(dish,top).rgb;
	vec3 side = texture(dish,strip).rgb;
	ALBEDO = mix(side,face,smoothstep(.22,.62,normal.y))*tint.rgb;
	ROUGHNESS = .25;
	SPECULAR = .42;
}
