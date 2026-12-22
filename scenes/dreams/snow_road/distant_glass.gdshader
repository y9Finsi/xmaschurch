shader_type spatial;
render_mode unshaded, fog_disabled, cull_back, depth_draw_never;
// The 50m shape must register as a volume BEFORE the player can read its
// paper, condensation or family. Fade its distant leading edge out completely
// once real close-range metal/glass reflections occupy enough screen pixels.
uniform float presence=0.;
varying float metres;
void vertex(){metres=distance((MODEL_MATRIX*vec4(VERTEX,1.)).xyz,INV_VIEW_MATRIX[3].xyz);}
void fragment(){
float edge=pow(1.-clamp(dot(normalize(NORMAL),normalize(VIEW)),0.,1.),.75);
ALBEDO=vec3(.009,.018,.023);ALPHA=(smoothstep(12.,130.,metres)*(.14+.20*edge)+.085*edge)*presence;
}
