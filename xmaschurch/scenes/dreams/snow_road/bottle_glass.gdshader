shader_type spatial;
render_mode cull_back,depth_draw_never,fog_disabled;
uniform float optical_presence=.0;
uniform float close_qualities=.0;
uniform vec3 reserved_face_glass_ray=vec3(0.,1.,0.);
uniform vec3 protected_face_world=vec3(0.);
uniform bool protected_face_valid=false;
#include "res://scenes/dreams/snow_road/snow_air.gdshaderinc"
varying vec3 obj;
varying vec3 shell_world;
void vertex(){
	obj=VERTEX;
	shell_world=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}
float hash(vec2 s){return fract(sin(dot(s,vec2(23.33,57.31)))*14735.863);}
void fragment(){
	float rim=pow(1.-clamp(dot(normalize(NORMAL),normalize(VIEW)),0.0,1.0),2.1);
	vec2 grid=vec2(UV.x*161.,obj.y*4.5);
	vec2 cell=floor(grid); vec2 xy=fract(grid)-vec2(.18+.61*hash(cell),.57);
	float seed=hash(cell+15.31);float dr=length(xy*vec2(1.7,.83));
	float bead=(1.-smoothstep(.085,.19,dr))*step(.81,seed);
	float glint=(1.-smoothstep(.017,.066,length(xy-vec2(-.031,.056))))*step(.81,seed);
	float streak=(1.-smoothstep(.024,.071,abs(xy.x)))*smoothstep(-.54,-.20,xy.y)*(1.-smoothstep(-.18,-.06,xy.y))*step(.944,seed);
	float cloudy=.5+.5*sin(obj.y*.48+TIME*.09+sin(UV.x*29.+obj.y*.106)*1.74);
	float seam=pow(.5+.5*cos(UV.x*6.283185*2.+.12*sin(obj.y*.31)),46.);
	float lower=smoothstep(0.,2.1,obj.y)*(1.-smoothstep(2.6,8.,obj.y));
	float forward=1.-smoothstep(.10,.69,abs(NORMAL.x));float eyes=lower*forward;
	vec3 far_tint=vec3(.005,.012,.022)+rim*vec3(.013,.024,.031);
	vec3 near_tint=mix(vec3(.035,.133,.109),vec3(.30,.50,.47),clamp(rim+bead*.12+seam*.13,0.,1.));
	ALBEDO=mix(far_tint,near_tint,close_qualities);
	// A small cleared, optically rough window is centred on Liza's actual
	// moving eyes. Preserve the glass elsewhere, especially in front of the
	// daughter's separate contact. Roughness alone spread the white spec
	// star wider without removing it; suppress the spec source here as well.
	vec3 actual_ray=normalize(shell_world-CAMERA_POSITION_WORLD);
	vec3 face_ray=protected_face_valid ? normalize(protected_face_world-CAMERA_POSITION_WORLD) : reserved_face_glass_ray;
	float face=(1.-smoothstep(.086,.183,length(actual_ray-face_ray)))*smoothstep(.52,.92,close_qualities);
	ROUGHNESS=mix(.083+cloudy*.12+bead*.17,.66,face);
	SPECULAR=mix(.92,.004,face); METALLIC=.12*(1.-face);
	EMISSION=vec3(.078,.143,.137)*(rim*.84*(1.-face*.83)+seam*.27*(1.-face*.86)+glint*.78*(1.-face*.998)+streak*.13*(1.-face*.94))*close_qualities;
	float soft_shape=.30+.68*rim;
	float close_glass=(.112+rim*.49+cloudy*.037+seam*.075+bead*.20+streak*.074-eyes*.034)*(1.-.38*face);
	// The opaque depth pass cannot sample this transparent surface. Intersect
	// exactly the same world atmosphere at this actual fragment, once.
	vec3 path=shell_world-CAMERA_POSITION_WORLD;
	float metres=length(path);
	vec4 fog=snow_air_along(CAMERA_POSITION_WORLD,path/max(.001,metres),min(178.,metres),6);
	// Physical surface opacity does not stand in for extinction. Its colour,
	// glints and scattering are each resolved to this glass depth once, on
	// top of the separately fogged view behind the glass.
	ALBEDO*=fog.a;
	SPECULAR*=mix(.30,1.,fog.a);
	METALLIC*=fog.a;
	float far_shoulder=rim*.008*(1.-close_qualities);
	EMISSION=(EMISSION+far_shoulder*vec3(.56,.74,.99))*fog.a+fog.rgb*(1.-fog.a);
	ALPHA=mix(soft_shape,close_glass,close_qualities)*optical_presence;
}
