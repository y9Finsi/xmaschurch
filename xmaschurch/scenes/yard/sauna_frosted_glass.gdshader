shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec3 cold_glass : source_color = vec3(.44,.53,.53);
uniform float story_glaze : hint_range(0.0, 1.0) = 0.0;
uniform float condensation : hint_range(0.0,1.0) = 1.0;
uniform float face_mist : hint_range(0.0,1.0) = 0.0;
uniform vec2 mouth_on_glass = vec2(.5,.45);
uniform vec2 eyes_on_glass = vec2(.5,.36);
varying vec2 pane_uv;

void vertex() {
	pane_uv = vec2(.5 + VERTEX.x / 1.24, .5 - VERTEX.y / 1.31);
}
void fragment() {
	vec2 uv = clamp(pane_uv, 0., 1.);
	vec2 rim = min(uv, 1.-uv);
	float edge = 1.-smoothstep(.012,.155,min(rim.x,rim.y));
	// Narrow warm runoff catches the practical light; no painted tile or
	// bright screen veil. The two clearings use the actual face projection.
	float bead = sin(uv.x*353. + sin(uv.y*9.)*.7 + sin(uv.x*43.)*1.7);
	float streak = smoothstep(.960,.998,bead) * (.26+.74*edge) * smoothstep(.02,.12,uv.y);
	float opening=1.-face_mist;
	float smile=(1.-smoothstep(.54,1.24,length((uv-mouth_on_glass)/vec2(.135,.063)))) * smoothstep(.025,.43,opening);
	float gaze=(1.-smoothstep(.52,1.26,length((uv-eyes_on_glass)/vec2(.155,.084)))) * smoothstep(.35,.78,opening);
	float veil=face_mist*(1.-max(smile,gaze));
	ALBEDO=cold_glass*(.84+edge*.09+streak*.15);
	// Transmitted blue at the perimeter; a very weak reflected stove at
	// the bottom/hinge side. Dry openings over the mouth/eyes remain clear.
	vec2 cell=uv*vec2(33.0,14.0);
	vec2 gid=floor(cell), sub=fract(cell);
	float h=fract(sin(dot(gid,vec2(127.1,311.7)))*43758.5453);
	vec2 ctr=vec2(.18+.64*h,.24+.42*fract(h*27.17));
	float drop=1.-smoothstep(.038,.09,length((sub-ctr)*vec2(1.,1.8)));
	drop*=smoothstep(.41,.64,h);
	float dry=max(smile,gaze);
	float frosting=story_glaze*clamp(edge*.57+streak*.34+drop*.46,0.,1.)*(1.-dry*.82);
	float oven=smoothstep(.48,.94,uv.y)*(1.-smoothstep(.02,.68,uv.x));
	EMISSION=cold_glass*.006 + frosting*mix(vec3(.052,.078,.093),vec3(.149,.078,.035),oven);
	SPECULAR=.26+frosting*.29;
	ROUGHNESS=clamp(.59+edge*.17-streak*.20-frosting*.22,0.,1.);
	ALPHA=clamp(.058+.105*condensation+edge*.17+streak*.09+.63*veil+frosting*.32,.0,.95);
}
