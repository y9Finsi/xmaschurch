shader_type spatial;
// Original artist UV charts and silhouettes; only the local material finish
// is harmonised with the winter courtyard. No simulated full-facade light.
uniform sampler2D photo : source_color, filter_nearest_mipmap, repeat_disable;
uniform sampler2D concrete_relief : hint_normal, filter_nearest_mipmap, repeat_enable;
uniform sampler2D concrete_roughness : filter_nearest_mipmap, repeat_enable;
uniform sampler2D roof_powder : source_color, filter_nearest_mipmap, repeat_enable;
uniform vec4 stone_tone : source_color = vec4(.88,.91,.94,1.0);
uniform bool close_surface = true;
uniform bool amber_atlas = true;
varying vec3 world_p;
varying vec3 world_axis;

void vertex() {
	world_p = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
	world_axis = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	vec3 color = texture(photo,UV).rgb;
	vec3 n = normalize(world_axis);
	float luma = dot(color,vec3(.24,.63,.13));
	vec3 pigment = mix(color, vec3(luma), .10) * stone_tone.rgb;
	float settle = smoothstep(.56,.93,n.y) * (.58+.18*sin(world_p.x*.63 + world_p.z*.35));
	vec4 powder = texture(roof_powder,world_p.xz/1.35);
	vec3 snow = vec3(.90,.94,.985) * (1.0+.45*(dot(powder.rgb,vec3(.24,.63,.13))-.722));
	ALBEDO = mix(pigment,snow,settle);
	ROUGHNESS = mix(.91,powder.a,settle);
	SPECULAR = .25;
	METALLIC = 0.0;
	// The actual long-panel atlas contains a handful of amber glass swatches
	// (right-hand strip). Exclude beige walls and roof from any self-emission.
	if (amber_atlas && abs(n.y) < .20 && UV.x>.66 && UV.x<.74) {
		float lamp = smoothstep(.47,.75,color.r) * smoothstep(.26,.41,color.g) * (1.0-smoothstep(.15,.23,color.b));
		EMISSION = color * lamp * .19;
	}
	if (close_surface) {
		float detail = 1.0-smoothstep(8.0,22.0,length(VERTEX));
		float chroma = max(color.r,max(color.g,color.b))-min(color.r,min(color.g,color.b));
		float plaster = smoothstep(.11,.29,luma)*(1.0-smoothstep(.13,.33,chroma))*(1.0-settle);
		vec3 tangent_x = abs(n.z) > abs(n.x) ? vec3(1.,0.,0.) : vec3(0.,0.,1.);
		vec3 tangent_y = vec3(0.,1.,0.);
		vec2 uv = vec2(dot(world_p,tangent_x),-world_p.y) / vec2(1.10,.55);
		vec2 dx = dFdx(uv), dy = dFdy(uv);
		if (detail > .002 && plaster > .001 && abs(n.y)<.2) {
			vec2 grain = textureGrad(concrete_relief,uv,dx,dy).rg*2.0-1.0;
			vec3 bump = tangent_x*grain.x+tangent_y*grain.y;
			vec3 grad = (VIEW_MATRIX*vec4(bump,0.0)).xyz;
			vec3 normal = normalize(NORMAL);
			NORMAL = normalize(normal + (grad-normal*dot(normal,grad))*.19*plaster*detail);
			ROUGHNESS = mix(ROUGHNESS,clamp(textureGrad(concrete_roughness,uv,dx,dy).r,.76,.98),.50*plaster*detail);
		}
	}
}
