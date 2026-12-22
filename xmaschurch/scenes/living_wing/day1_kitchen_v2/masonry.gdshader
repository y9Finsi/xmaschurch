shader_type spatial;
uniform bool glazed = false;
uniform sampler2D fired_surface : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D fired_normal : hint_normal, filter_linear_mipmap, repeat_disable;
varying vec3 p;
varying vec3 n;

void vertex() {
	p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	n = MODEL_NORMAL_MATRIX * NORMAL;
}

float grain(vec2 id) {
	vec3 v = fract(id.xyx * vec3(.1031,.1030,.0973));
	v += dot(v, v.yzx + 33.33);
	return fract((v.x + v.y) * v.z);
}

float contact(vec2 center, vec2 half_size) {
	return smoothstep(0., .21, length(max(abs(p.xz-center)-half_size, vec2(0.))));
}

void fragment() {
	bool paving = !glazed;
	// Tangent axes in metres line up even where several wall pieces meet.
	vec3 u = abs(n.z) > .5 ? vec3(1.,0.,0.) : vec3(0.,0.,1.);
	vec3 v = vec3(0.,1.,0.);
	vec2 size = vec2(.147);
	if (paving) {
		u = vec3(.707107,0.,-.707107);
		v = vec3(.707107,0.,.707107);
		size = vec2(.36,.18);
	}
	vec2 coord = vec2(dot(p,u),dot(p,v));
	vec2 grid = coord / size;
	if (!glazed) {grid.x += .5 * mod(floor(grid.y),2.);}
	vec2 cell = floor(grid);
	vec2 edge = (.5 - abs(fract(grid)-.5)) * size;
	float rough = grain(floor(coord*104.));
	float wear = grain(floor(coord*27.));
	float dist = min(edge.x,edge.y) + (rough-.5)*(glazed ? .0006 : .003);
	float joint = glazed ? .0016 : .004;
	float mask = smoothstep(joint-.002,joint+.002+min(.004,fwidth(dist)*.3),dist);
	vec3 base;
	vec3 grout;
	if (paving) {
		base = mix(vec3(.138,.076,.052),vec3(.239,.148,.099),grain(cell));
		grout = vec3(.068,.045,.033);
	} else {
		base = mix(vec3(.427,.455,.392),vec3(.575,.591,.497),grain(cell));
		grout = vec3(.18,.174,.135);
	}
	// Only a registered brick-face micro patch; no second mortar grid.
	// A derivative from the continuous grid preserves proper mips at cell edges.
	vec2 mirror_axis = mix(vec2(1.),vec2(-1.),step(.5,vec2(grain(cell+7.),grain(cell+19.))));
	vec2 micro_uv = vec2(.5) + (fract(grid)-.5)*mirror_axis*.88;
	vec2 micro_dx = dFdx(coord)/size*mirror_axis*.88;
	vec2 micro_dy = dFdy(coord)/size*mirror_axis*.88;
	vec4 clay = vec4(vec3(.22),.74);
	if (paving) { clay = textureGrad(fired_surface,micro_uv,micro_dx,micro_dy); }
	float clay_luma = dot(clay.rgb,vec3(.2126,.7152,.0722));
	vec3 color = mix(grout,base,mask);
	color *= paving ? 1.+mask*clamp((clay_luma-.2206)*1.40,-.10,.10) : (.86 + .16*rough + .12*wear);
	color *= 1. - .18*mask*(1.-smoothstep(joint,joint+.009,dist));
	if (paving) {
		float ao = contact(vec2(12.17,1.81),vec2(.54,.285));
		ao *= contact(vec2(11.98,-2.58),vec2(1.83,.58));
		ao *= contact(vec2(14.32,2.05),vec2(.345,.373));
		ao *= contact(vec2(14.18,-2.37),vec2(.59,.49));
		ao *= contact(vec2(12.14,2.49),vec2(.19,.17));
		color *= mix(.57,1.,ao);
		color *= .66+.34*smoothstep(.0,.28,min(2.87-abs(p.z),min(14.87-p.x,p.x-9.10)));
	} else {
		color *= .72+.28*smoothstep(0.,.45,min(p.y,3.38-p.y));
	}
	// A recessed joint with rolled edges, plus a faint coarser fired surface.
	// Fade subpixel relief at grazing angles so the grout does not sparkle.
	vec2 side = sign(.5-fract(grid));
	vec2 bevel = side * smoothstep(vec2(0.),vec2(joint),edge)
		* (1.-smoothstep(vec2(joint),vec2(joint+.008),edge));
	float fade = 1.-smoothstep(.009,.043,max(length(dFdx(coord)),length(dFdy(coord))));
	vec2 pits = vec2(rough-.5,wear-.5) * .017;
	if (paving && fade > .002) {
		vec2 ng = textureGrad(fired_normal,micro_uv,micro_dx,micro_dy).rg * 2.0 - 1.0;
		pits = vec2(ng.x,-ng.y) * mirror_axis * (.105 * mask);
	}
	vec2 slope = (bevel * (glazed ? .18 : .27) + pits) * fade;
	vec3 face = normalize(n);
	vec3 bump = u*slope.x + v*slope.y;
	NORMAL = normalize(mat3(VIEW_MATRIX) * (face-bump+face*dot(face,bump)));
	ALBEDO = color;
	ROUGHNESS = mix(.98,glazed ? .44 : (.86+.28*(clay.a-.74)),mask);
	SPECULAR = glazed ? .28 : .12;
}
