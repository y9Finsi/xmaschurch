shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Nave, apse, doorstep and infill have different local UV charts. A common
// metre-space chart puts the same real stone and its relief on both sides
// of every modular joint. All colours are pigments, never light or emission.
uniform sampler2D pigment : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D relief : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D orm : repeat_enable, filter_linear_mipmap_anisotropic;
uniform bool floor_stone = false;
// Local pigment gain only; lights and floor remain unchanged.
uniform vec3 pigment_gain = vec3(1.0);
uniform float span_metres : hint_range(1.0, 6.0) = 4.0;
uniform float relief_strength : hint_range(0.0, 1.0) = 0.35;
// Optional authored-brick microcontrast and contact recess. Defaults preserve
// the shared flagstone/other uses. This is a material-local filtered sample,
// never a scene-wide sharpening effect or a painted AO shadow.
uniform float brick_microcontrast : hint_range(0.0, 0.5) = 0.0;
uniform float brick_joint_depth : hint_range(0.0, 0.2) = 0.055;
uniform float brick_ao_strength : hint_range(0.0, 1.0) = 0.54;
varying vec3 world_p;
varying vec3 world_n;

void vertex() {
	world_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_n = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	vec3 n = normalize(world_n);
	bool cap = abs(n.y) > 0.62;
	// Wall U continues around a 90 degree corner instead of restarting
	// at the opposite edge of each 3/6 metre wall. +V goes down the wall.
	vec3 du = cap ? vec3(1.,0.,0.) : vec3(1.,0.,1.);
	vec3 dv = cap ? vec3(0.,0.,-1.) : vec3(0.,-1.,0.);
	vec2 uv = vec2(dot(world_p,du),dot(world_p,dv)) / span_metres;
	vec3 color = texture(pigment,uv).rgb;
	float near_detail = 1.0-smoothstep(4.5,13.0,length(VERTEX));
	if (!floor_stone && brick_microcontrast>0.001 && near_detail>0.001) {
		vec2 texel=1.0/vec2(textureSize(pigment,0));
		vec3 nearby=(texture(pigment,uv+texel).rgb+texture(pigment,uv-texel).rgb)*0.5;
		color += clamp(color-nearby,vec3(-.045),vec3(.045))*brick_microcontrast*near_detail;
	}
	vec2 arm = texture(orm,uv).rg;
	vec2 relief_xy = texture(relief,uv).rg * 2.0 - 1.0;
	// Build the frame from the metric chart, including the back face.
	// An unrelated imported tangent or a CSG UV reset cannot flip the relief.
	vec3 t = du - n * dot(du,n);
	vec3 b = dv - n * dot(dv,n);
	t *= inversesqrt(max(dot(t,t),0.0001));
	b -= t * dot(t,b);
	b *= inversesqrt(max(dot(b,b),0.0001));
	NORMAL = normalize(mat3(VIEW_MATRIX) * normalize(n + relief_strength * (t*relief_xy.x + b*relief_xy.y*(floor_stone?1.0:-1.0))));

	float joint = 1.0-smoothstep(.48,.91,arm.r);
	float envelope = sin(world_p.x*.65+world_p.z*.36) * sin(world_p.y*.63+world_p.z*.24);
	float rough = clamp(.15 + arm.g * .76, .64, .96);
	float wet = 0.;
	if (floor_stone) {
		// Wear follows the two edges of the runner, not every piece of floor.
		float x = abs(world_p.x);
		float walk = smoothstep(.5,.82,x)*(1.0-smoothstep(.99,1.55,x));
		walk *= smoothstep(-10.6,-9.8,world_p.z)*(1.0-smoothstep(10.5,11.9,world_p.z));
		wet = walk * smoothstep(.65,.97,n.y) * smoothstep(.70,.97,arm.r);
	} else {
		// A shallow salt/damp tide, in physical metres, stops at the plinth.
		float tide=.23+.13*sin((world_p.x+world_p.z)*1.13);
		wet = (1.0-smoothstep(.03,tide,world_p.y))*(1.0-abs(n.y))*.42;
	}
	ALBEDO = color * pigment_gain * (1.0 + envelope*.035) * (1.0-joint*(floor_stone?.055:brick_joint_depth)-wet*.07);
	AO = mix(1.0,arm.r,floor_stone?.63:brick_ao_strength);
	AO_LIGHT_AFFECT = .10;
	ROUGHNESS = mix(rough, max(.47,rough*.68),wet);
	SPECULAR = mix(.29,.40,wet);
	METALLIC = 0.;
}
