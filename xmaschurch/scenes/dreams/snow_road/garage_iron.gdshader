shader_type spatial;
// Pressed, faded painted steel. Vary rolled grooves smoothly rather than UV
// mapping a wood-grain floor onto two big steel doors of the garages.
uniform vec3 coat : source_color = vec3(.275,.326,.343);
varying vec3 authored_pos;
void vertex(){authored_pos=VERTEX;}
void fragment(){
 float x=authored_pos.x, y=authored_pos.y;
 float ridge=sin((x+.011*sin(2.*y))*38.);
 float rubbed=smoothstep(.72,1.,ridge)*.20;
 float mottled=sin(x*9.1+y*4.)*sin(y*11.3-x*.7);
 float lower=1.-smoothstep(-1.0,-.56,y+.07*mottled);
 ALBEDO=mix(coat*(.85+.15*mottled+rubbed),vec3(.17,.088,.057),lower*.47);
 ROUGHNESS=.77-.18*rubbed;METALLIC=.36;
 NORMAL_MAP=normalize(vec3(cos(x*38.)*.12,0.,1.))*.5+.5;
}
