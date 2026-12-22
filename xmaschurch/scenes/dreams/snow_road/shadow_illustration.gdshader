shader_type spatial;
render_mode blend_mix, cull_disabled, depth_prepass_alpha;
// Project SpriteRigDef layers evaluated in one draw. Allows real bones and
// normal-mapped light with no separate viewport per mourner. Each layer shares
// a canvas; the underside has a soft underpaint allowance at moving joins.
uniform sampler2D rest_drawing : source_color, filter_linear_mipmap, repeat_disable;
uniform float monochrome=0.;
uniform bool sofa_sit=false;
uniform bool face_camera=true;
uniform bool released_star=false;
uniform float release_turn=0.;
uniform bool staged_tower_actor=false;
uniform bool remove_tea_drawing=false;
uniform bool hide_held_tea=false;
uniform vec4 torso_fill : source_color = vec4(.28,.25,.26,1.);
uniform bool tea_is_flask=false;
uniform bool donor_standing=false;
uniform bool sip_sleeve=false;
uniform sampler2D bus_upper : source_color,filter_linear_mipmap,repeat_disable;
uniform sampler2D bus_fore : source_color,filter_linear_mipmap,repeat_disable;
uniform sampler2D bus_undercoat : source_color,filter_linear_mipmap,repeat_disable;
uniform sampler2D bus_sleeve_mask : filter_linear_mipmap,repeat_disable;
uniform vec4 sip_joints=vec4(0.);
uniform vec2 sip_angles=vec2(0.);
uniform vec2 stand_flex=vec2(0.);
uniform vec3 shoe_l=vec3(0.);
uniform vec3 shoe_r=vec3(0.);
uniform float scene_opacity=1.;
uniform sampler2D legs_art : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D trunk_art : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D head_art : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D arm_art : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D paper_field : filter_linear_mipmap, repeat_disable;
uniform float painted_volume = 1.;
uniform sampler2D paper_normal : hint_normal, filter_linear_mipmap, repeat_disable;
uniform vec2 canvas = vec2(60.,120.);
uniform vec2 trunk_pin;
uniform vec2 neck_pin;
uniform vec2 shoulder_pin;
// All offsets are in the source canvas of the moving layer. The same
// coordinates select pigment, field and normal, including mirrored poses.
uniform vec2 eye_a=vec2(-2.,-2.);
uniform vec2 eye_b=vec2(-2.,-2.);
uniform vec2 eye_radius=vec2(.03,.015);
uniform float eye_close=0.;
uniform vec4 subtle_motion=vec4(0.);
uniform vec4 garment_window=vec4(.50,.43,.32,.15);
uniform vec2 hair_band=vec2(.09,.22);
uniform float strand_shift=0.;
uniform float ink_line=.1;
uniform float relief_volume=1.;
vec2 eye_uv(vec2 st,vec2 pin){
	vec2 delta=st-pin;
	float mask=1.-smoothstep(.92,1.65,length(delta/max(vec2(.001),eye_radius)));
	return st+mask*(vec2(0.,delta.y*(1./max(.24,1.-eye_close)-1.))-subtle_motion.zw);
}
uniform vec3 hinges = vec3(0.);
uniform float inhale = 0.;
uniform float ink_value = 1.;
uniform bool mirror_painting=false;
uniform sampler2D scarf_pigment: source_color,filter_linear_mipmap,repeat_disable;
uniform int scarf_mode=0;
uniform vec2 scarf_at=vec2(.5,.17);
uniform vec2 scarf_size=vec2(.30,.21);
vec4 silk(vec2 p){
	vec2 st=(p-scarf_at)/scarf_size+vec2(.5,.21);
	if(any(lessThan(st,vec2(0.)))||any(greaterThan(st,vec2(1.))))return vec4(0.);
	return texture(scarf_pigment,st);
}
uniform float relief = .22;
// Same wrapped lighting equations as the project's authored live character finish.
// Contact is evaluated between the actual moving painted layers, never against
// an outline of the figure. Black skin stays ink, not a white rim.
uniform vec4 live_style=vec4(0.,.42,.12,.44);
uniform float readable_fill=.41;
uniform bool passage_air=false;
#define SNOW_AIR_TEXTURE_PROFILE
#include "res://scenes/dreams/snow_road/snow_air.gdshaderinc"
#include "res://addons/sprite_rig/live/light.gdshaderinc"
vec2 source_at(vec2 p,vec2 joint,float ang) {
	vec2 delta=p-joint;float co=cos(ang);float si=sin(ang);
	return joint+vec2(co*delta.x+si*delta.y,-si*delta.x+co*delta.y);
}
vec4 over(vec4 bg,vec4 fg){
 float a=fg.a+bg.a*(1.-fg.a);
 return vec4((fg.rgb*fg.a+bg.rgb*bg.a*(1.-fg.a))/max(a,.00001),a);
}
void vertex(){
	float planted=1.-smoothstep(.44,.981,UV.y);
	VERTEX+=mix(shoe_l,shoe_r,smoothstep(.34,.59,UV.x))*smoothstep(.51,.966,UV.y);
	VERTEX.y-=stand_flex.x*planted;
	VERTEX.z+=stand_flex.y*planted+stand_flex.x*.23*sin(3.14159*smoothstep(.46,1.,UV.y));
	// True per-viewport upright billboard, including Liza's separate camcorder.
	vec3 up=normalize(MODEL_MATRIX[1].xyz);
	vec3 cam=INV_VIEW_MATRIX[3].xyz-MODEL_MATRIX[3].xyz;
	vec3 side=normalize(cross(up,normalize(cam)));
	vec3 front=normalize(cross(side,up));
	if(face_camera){
		MODELVIEW_MATRIX=VIEW_MATRIX*mat4(vec4(side*length(MODEL_MATRIX[0].xyz),0.),vec4(up*length(MODEL_MATRIX[1].xyz),0.),vec4(front*length(MODEL_MATRIX[2].xyz),0.),MODEL_MATRIX[3]);
		MODELVIEW_NORMAL_MATRIX=mat3(MODELVIEW_MATRIX);
	}
}
void fragment(){
	float dy=UV.y;
	if(sofa_sit){
		// The painted torso and calves keep their silhouette. Fold the
		// long apron over the seated lap without retouching the drawing.
		dy=UV.y<.61 ? UV.y-.13 : (UV.y<.74 ? mix(.48,.62,(UV.y-.61)/.13) : (UV.y<.90 ? mix(.62,.86,(UV.y-.74)/.16) : mix(.86,1.,(UV.y-.90)/.10)));
	}
	if(dy<0.){discard;}
	vec2 px=vec2(mirror_painting?1.-UV.x:UV.x,dy)*canvas;
	vec2 elbow=vec2(.750,.198)*canvas;
	vec2 old_uv=px/canvas;
	vec2 opened=source_at(px,elbow,release_turn)/canvas;
	bool relocated=released_star && opened.x>.756 && opened.y>.093 && opened.y<.225;
	bool obsolete=released_star && old_uv.x>.757 && old_uv.y>.093 && old_uv.y<.225 && !relocated;
	if(relocated){px=opened*canvas;}
	vec2 torso=source_at(px,trunk_pin,hinges.x);
	torso.y+=inhale*clamp((trunk_pin.y-px.y)/max(1.,trunk_pin.y),0.,1.);
	vec2 hd=source_at(torso,neck_pin,hinges.y);
	vec2 huv=hd/canvas;
	float strand=smoothstep(hair_band.x,hair_band.y,huv.y)*(1.-smoothstep(hair_band.y,hair_band.y+.035,huv.y));
	huv.x+=strand_shift*strand;
	huv=eye_uv(eye_uv(huv,eye_a),eye_b==eye_a?vec2(-2.):eye_b);
	hd=huv*canvas;
	vec2 source_trunk=torso/canvas;
	vec2 textile=(source_trunk-garment_window.xy)/garment_window.zw;
	float jacket=1.-smoothstep(.54,1.,length(textile));
	vec2 dyed_trunk=torso+subtle_motion.xy*jacket*canvas;
	vec2 sleeve=source_at(torso,shoulder_pin,hinges.z);
	vec4 col=texture(legs_art,px/canvas);
	vec2 local=px;
	float turn=0.;
	vec4 t=texture(trunk_art,dyed_trunk/canvas);
	// The disconnected pigment in the donor's trunk was the tip of his old gloved hand.
	if(donor_standing){vec2 id=dyed_trunk/canvas;t.a*=1.-smoothstep(.72,.76,id.x)*smoothstep(.308,.328,id.y)*(1.-smoothstep(.412,.432,id.y));}
	col=over(col,t);if(t.a>.5){local=dyed_trunk;turn=hinges.x;}
	float front_hair=texture(head_art,hd/canvas).a;
	t=texture(head_art,hd/canvas);
	col=over(col,t);if(t.a>.5){local=hd;turn=hinges.x+hinges.y;}
	t=texture(arm_art,sleeve/canvas);
	// Sampling outside the drawing must be transparent: repeat_disable alone
	// stretches edge pixels into long streaks when a hand rotates.
	if(any(lessThan(sleeve/canvas,vec2(0.))) || any(greaterThan(sleeve/canvas,vec2(1.)))){t=vec4(0.);}
	col=over(col,t);if(t.a>.5){local=sleeve;turn=hinges.x+hinges.z;}
	// These are the exact original pixels under the cut joints, never
	// a painted replacement or a halo past the original outer silhouette.
	float neck_seal=1.-smoothstep(.045,.084,length((px-neck_pin)/canvas));
	float cuff_seal=1.-smoothstep(.039,.10,length((px-shoulder_pin)/canvas));
	float hip_seal=1.-smoothstep(.063,.115,length((px-trunk_pin)/canvas));
	vec4 under=texture(rest_drawing,px/canvas);
	under.a*=max(neck_seal,max(cuff_seal,hip_seal));
	if(under.a>col.a && under.a>.37){local=px;turn=0.;}
	col=over(under,col);
	// The authored arm mask includes lavender shirt between the wrist and shoulder.
	// Lay wool over that shirt, but *under* actual auburn hair, the face and hands.
	if(scarf_mode==2){
		vec2 cloth_uv=torso/canvas;
		vec4 fabric=silk(cloth_uv);
		float auburn=front_hair*smoothstep(.016,.060,col.r-col.b);
		float ink=1.-smoothstep(.006,.022,max(col.r,max(col.g,col.b)));
		float above_chin=1.-smoothstep(scarf_at.y-.028,scarf_at.y-.007,cloth_uv.y);
		float glove=t.a*smoothstep(scarf_at.y+.06,scarf_at.y+.10,cloth_uv.y);
		fabric.a*=col.a*(1.-auburn)*(1.-ink*max(above_chin,glove));
		col=over(col,fabric);
	}
	if(scarf_mode==1){vec4 fabric=silk(sleeve/canvas);fabric.a*=col.a;col=over(col,fabric);}
	if(sip_sleeve){
		// Only the nearest original sleeve is rearticulated. The other inked
		// hand stays on the lap. No photos, generated poses or second cup.
		vec2 skin=torso/canvas;
		float clear=texture(bus_sleeve_mask,skin).b;
		vec4 repair=texture(bus_undercoat,skin);
		col=mix(col,repair,clear);
		vec2 hum=source_at(torso,sip_joints.xy*canvas,sip_angles.x);
		vec2 ulna=source_at(hum,sip_joints.zw*canvas,sip_angles.y);
		vec4 up=texture(bus_upper,hum/canvas);
		vec4 low=texture(bus_fore,ulna/canvas);
		if(any(lessThan(hum/canvas,vec2(0.))) || any(greaterThan(hum/canvas,vec2(1.)))){up=vec4(0.);}
		if(any(lessThan(ulna/canvas,vec2(0.))) || any(greaterThan(ulna/canvas,vec2(1.)))){low=vec4(0.);}
		col=over(over(col,up),low);
		if(up.a>.5){local=hum;turn=hinges.x+sip_angles.x;}
		if(low.a>.5){local=ulna;turn=hinges.x+sip_angles.x+sip_angles.y;}
	}
	if(obsolete){col.a=0.;}
	if(staged_tower_actor && t.a<.96){
		vec2 pin=torso/canvas;
		float warm=smoothstep(.011,.056,col.b-col.r)*smoothstep(.018,.065,col.g);
		float cloth=(1.-smoothstep(.40,.49,pin.y))*smoothstep(.13,.20,pin.y);
		col.rgb=mix(col.rgb,torso_fill.rgb*(.9+dot(col.rgb,vec3(.30,.59,.11))*.95),warm*cloth*.71);
	}
	if(remove_tea_drawing||hide_held_tea){
		// Work in the same registered pigment coordinate as the sleeve:
		// the original black fingers remain. No borrowed head, second pair
		// of eyes or stationary clean-up painted over a moving face.
		vec2 st=local/canvas;
		if(!tea_is_flask){
			vec2 cup=(st-vec2(.377,.488))/vec2(.087,.032);
			float area=1.-smoothstep(.94,1.06,length(cup));
			float cream=smoothstep(.11,.27,min(col.r,min(col.g,col.b)));
			float lip=(1.-smoothstep(.003,.009,abs(st.y-.468)))*(1.-smoothstep(.051,.071,abs(st.x-.376)));
			float clear=max(cream,lip)*area;
			// Background above the left glove really is air; below it the
			// seated woman's original skirt and palms continue behind the cup.
			float air=(1.-smoothstep(.478,.491,st.y))*(1.-smoothstep(.399,.432,st.x));
			col.a*=1.-clear*air;
			col.rgb=mix(col.rgb,vec3(.012,.010,.012),clear*(1.-air));
		}else{
			float band=(1.-smoothstep(.059,.082,abs(st.x-.552)))*smoothstep(.356,.372,st.y)*(1.-smoothstep(.552,.573,st.y));
			float metal=smoothstep(.085,.19,min(col.r,min(col.g,col.b)));
			float red=smoothstep(.025,.090,col.r-col.g);
			vec4 behind=texture(trunk_art,vec2(.435,st.y));
			col.rgb=mix(col.rgb,mix(vec3(.036,.029,.035),behind.rgb,behind.a),band*max(red,metal));
		}
	}
	if(released_star){
		// Keep the black glove. Remove only the brass shape in the original
		// ink, then use the existing sleeve pixels to show the relaxed fingers.
		vec2 star_uv=vec2(.916,.136);
		vec2 id=px/canvas;
		float gold=smoothstep(.035,.085,col.r-col.b)*smoothstep(.052,.13,col.g);
		float star_window=1.-smoothstep(.84,1.,length((id-star_uv)/vec2(.080,.041)));
		col.a*=1.-star_window*gold;
	}
	if(col.a*scene_opacity<.004){discard;} ALPHA=col.a*scene_opacity;
	float luminance=dot(col.rgb,vec3(.21,.72,.07));
	float tone=mix(1.,.92+.12*smoothstep(.08,.24,luminance),live_style.w);
	float ink=mix(.66-.16*ink_line,1.,smoothstep(.003,.055,luminance));
	float overlap=texture(arm_art,sleeve/canvas+vec2(-.004,-.004)).a*(1.-t.a);
	float collar=texture(head_art,hd/canvas+vec2(.002,-.006)).a*(1.-texture(head_art,hd/canvas).a);
	vec3 field=texture(paper_field,local/canvas).rgb;
	float pigment=smoothstep(.006,.040,luminance)*(1.-smoothstep(.67,.92,luminance));
	float volume=painted_volume*relief_volume*pigment;
	float broad=(field.r-.5)*1.12;
	float underpainting=field.g*.24;
	vec3 lacquer=field.b*vec3(.048,.023,.016);
	vec3 shaded=col.rgb*(1.+volume*(broad-underpainting))+lacquer*volume;
	shaded=mix(shaded,vec3(dot(shaded,vec3(.22,.66,.12)))*vec3(.92,.97,1.045),monochrome);
	ALBEDO=shaded*tone*ink*ink_value*(1.-min(1.,overlap+collar)*.19*live_style.y);
	float ivory=smoothstep(.57,.85,min(col.r,min(col.g,col.b)));
	float eye_region=1.-smoothstep(.84,1.53,min(length((local/canvas-eye_a)/eye_radius),length((local/canvas-eye_b)/eye_radius)));
	// White shirts, beard and fringe aren't self-lit eyes. Keep the ink visible
	// without making a distant funeral coat as bright as the lamp in front of it.
	EMISSION=ALBEDO*(readable_fill+ivory*eye_region*.105);
	vec3 paper=texture(paper_normal,local/canvas).rgb;
	vec2 bump=paper.xy*2.-1.;
	float cs=cos(turn),sn=sin(turn);
	paper.xy=vec2(cs*bump.x-sn*bump.y,sn*bump.x+cs*bump.y)*.5+.5;
	if(mirror_painting){paper.x=1.-paper.x;}
	NORMAL_MAP=paper;
	NORMAL_MAP_DEPTH=relief;
	ROUGHNESS=clamp(.96-.22*live_style.z*max(0.,col.r-col.b),.65,1.);
	SPECULAR=.16*live_style.z;
	light_coord=local/canvas;
	float cloth=1.-smoothstep(.02,.17,col.r-col.b);
	float hair_glint=field.b*.12*(1.-cloth);
	surface_response=vec3(mix(.21,.055,cloth)+hair_glint,.075*field.g*pigment,0.);
	if (passage_air) {
		// The background has already collected its own air. This semitransparent
		// sprite contributes only the optical distance to the actual paper.
		// Keep alpha for fine hair and the authored fade, never for fog itself.
		vec3 path = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz - CAMERA_POSITION_WORLD;
		float metres = length(path);
		vec4 mist = snow_air_along(CAMERA_POSITION_WORLD, path / max(.001, metres), min(178.0, metres), 10);
		ALBEDO *= mist.a;
		EMISSION = EMISSION * mist.a + mist.rgb * (1.0 - mist.a);
		surface_response.xy *= mist.a;
	}
}
