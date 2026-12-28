shader_type spatial;

uniform sampler2D diffuse_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool slate = false;
// The close woodshed eaves are a different surface from the chapel foundations.
uniform bool woodshed_slates = false;
varying vec3 point;
varying vec3 face;

void vertex() {
	point = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
	face = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	vec3 tex = texture(diffuse_map,UV).rgb;
	vec3 packed = texture(orm,UV).rgb;
	vec2 coord = vec2(point.x + point.z*0.86,point.y + point.z*0.17);
	float weather = texture(diffuse_map,coord*0.064).r;
	float luma = dot(tex,vec3(0.27,0.61,0.12));
	vec3 stone = mix(tex, luma*vec3(0.78,0.87,1.0),0.54);
	float snow = 0.0;
	float damp = 0.0;
	if (slate) {
		stone = tex * vec3(0.43,0.58,0.84);
		float frost = 0.28 * sin(coord.x * 1.84 + coord.y) + 0.16 * sin(point.z*4.0) + weather*1.8 + packed.r*0.58;
		snow = smoothstep(0.72,1.16,frost + face.y*0.18) * smoothstep(0.23,0.7,face.y);
	} else {
		// A discontinuous tide mark where the real snow meets the base.
		// No UV seams: height and spots are measured in metres.
		float tide = .47 + sin(coord.x*.63)*.15 + weather*.64;
		damp = (1.0-smoothstep(.08,tide,point.y)) * (1.0-smoothstep(.20,.80,face.y));
		stone *= mix(0.50,0.88,smoothstep(.02,1.35,point.y)) * (.80+weather*.75);
		stone *= mix(vec3(1.0),vec3(.76,.86,.94),damp);
	}
	ALBEDO = mix(stone,vec3(0.67,0.78,0.94),snow*0.84);
	NORMAL_MAP = texture(relief,UV).rgb;
	NORMAL_MAP_DEPTH = mix(1.18,0.32,snow);
	AO = packed.r;
	AO_LIGHT_AFFECT = 0.5;
	ROUGHNESS = clamp(packed.g+0.12-damp*.09,0.54,0.96);
	if (woodshed_slates) {
		float near_slate = 1.0 - smoothstep(13.0, 23.0, length(VERTEX));
		float joints = 1.0 - smoothstep(.49, .85, packed.r);
		vec3 natural = mix(tex, vec3(luma), .50) * (.66 - .065*joints);
		vec3 cold_dust = vec3(.64,.67,.69);
		ALBEDO = mix(ALBEDO, mix(natural, cold_dust, .61*snow), near_slate);
		NORMAL_MAP_DEPTH = mix(NORMAL_MAP_DEPTH, mix(.36,.15,snow), near_slate);
		ROUGHNESS = mix(ROUGHNESS, mix(clamp(packed.g+.18,.79,.96),.98,snow), near_slate);
		AO_LIGHT_AFFECT = mix(AO_LIGHT_AFFECT,.08,near_slate);
		SPECULAR = mix(.5,.27,near_slate);
	}
}
