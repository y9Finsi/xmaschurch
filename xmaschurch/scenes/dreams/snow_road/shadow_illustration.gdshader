shader_type spatial;
render_mode blend_mix, cull_disabled, depth_prepass_alpha;
// Project SpriteRigDef layers evaluated in one draw. Allows real bones and
// normal-mapped light with no separate viewport per mourner. Each layer shares
// a canvas; the underside has a soft underpaint allowance at moving joins.
// Full close rig on the original fitted story card, preserving seat, flex,
 // mirroring and the hand-drawn special cue overlays. No second silhouette.
uniform bool use_live_card=false;
// Composed viewport UV -> authored prop pigment / IK coordinate, from the real pose.
uniform vec3 live_trunk_x=vec3(1.,0.,0.);
uniform vec3 live_trunk_y=vec3(0.,1.,0.);
uniform vec3 live_cuff_x=vec3(1.,0.,0.);
uniform vec3 live_cuff_y=vec3(0.,1.,0.);
uniform sampler2D live_sheet : source_color,filter_linear,repeat_disable;
uniform sampler2D live_surface : filter_linear,repeat_disable;
uniform bool live_has_surface=false;
#include "res://addons/sprite_rig/live/stack_normal.gdshaderinc"
#include "res://scenes/dreams/snow_road/family_breath.gdshaderinc"
uniform sampler2D rest_drawing : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D rear_drawing : source_color, filter_linear_mipmap, repeat_disable;
uniform bool rear_view=false;
uniform sampler2D rear_normal : hint_normal, filter_linear_mipmap, repeat_disable;
uniform sampler2D rear_field : filter_linear_mipmap, repeat_disable;
uniform bool rear_has_surface=false;
// Cast-exclusive technical fields registered to rest_drawing/rear_drawing.
// RGBA = skin, special (not lit generically), textile, hair. No art texture
// is copied; close rigs share the same registered data through ResourceLoader.
uniform bool use_cast_materials=false;
uniform sampler2D cast_materials : filter_linear_mipmap, repeat_disable;
uniform vec4 cast_material_gloss=vec4(.076,.171,.39,.164);
uniform vec2 parish_visible_uv_y=vec2(0.,1.);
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
uniform float ink_line=.90;
uniform float ink_clock=0.;
#include "res://addons/sprite_rig/live/ink_line.gdshaderinc"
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
uniform float relief = 1.44;
// Same wrapped lighting equations as the project's authored live character finish.
// Contact is evaluated between the actual moving painted layers, never against
// an outline of the figure. Black skin stays ink, not a white rim.
uniform vec4 live_style=vec4(1.44,.42,1.44,.44);
uniform float readable_fill=.41;
uniform bool passage_air=false;
#define SNOW_AIR_TEXTURE_PROFILE
#include "res://scenes/dreams/snow_road/snow_air.gdshaderinc"
global uniform bool xmas_character_lite;
#include "res://addons/sprite_rig/live/light.gdshaderinc"
vec2 source_at(vec2 p,vec2 joint,float ang) {
	vec2 delta=p-joint;float co=cos(ang);float si=sin(ang);
	return joint+vec2(co*delta.x+si*delta.y,-si*delta.x+co*delta.y);
}
vec3 rear_soft_normal(sampler2D source, vec2 uv) {
	vec2 size_at = vec2(textureSize(source,0));
	vec2 dx=vec2(2./size_at.x,0.),dy=vec2(0.,2./size_at.y);
	float gx=texture(source,uv+dx).a-texture(source,uv-dx).a;
	float gy=texture(source,uv+dy).a-texture(source,uv-dy).a;
	return normalize(vec3(-gx*.40,gy*.40,1.))*.5+.5;
}
vec3 rotated_relief(sampler2D normals, vec2 uv, float angle) {
	vec3 n=texture(normals,uv).rgb*2.-1.;
	float si=sin(angle), co=cos(angle);
	// A positive canvas hinge rotates down on the page, opposite the
	// positive tangent-space Y axis. This matches the layered compositor.
	return vec3(co*n.x+si*n.y,co*n.y-si*n.x,n.z);
}
vec4 over(vec4 bg,vec4 fg){
 float a=fg.a+bg.a*(1.-fg.a);
 return vec4((fg.rgb*fg.a+bg.rgb*bg.a*(1.-fg.a))/max(a,.00001),a);
}
// Remove only the two grounded props superseded by their physical versions.
// The registered origin of the pigment can be on the coat, cuff or lap,
// so test the same authored plate at all applicable inverse transforms.
// Same source-over alpha and inverse hinges as the corresponding pigment.
vec4 card_material(vec4 a, float under, vec2 legs, vec2 trunk, vec2 head, vec2 arm) {
	vec4 w = a * vec4((1.-a.y)*(1.-a.z)*(1.-a.w),
		(1.-a.z)*(1.-a.w),1.-a.w,1.);
	float total = dot(w,vec4(1.));
	w.x += under*(1.-total); // exact original pigment under the cut joints
	// Typical opaque interior: one data lookup. Gradients are evaluated
	// before the per-pixel branches, so mips don't depend on neighbor masks.
	vec2 lx=dFdx(legs), ly=dFdy(legs), tx=dFdx(trunk), ty=dFdy(trunk);
	vec2 hx=dFdx(head), hy=dFdy(head), ax=dFdx(arm), ay=dFdy(arm);
	vec4 m = vec4(0.);
	if (w.x > .002) m += textureGrad(cast_materials,legs,lx,ly)*w.x;
	if (w.y > .002) m += textureGrad(cast_materials,trunk,tx,ty)*w.y;
	if (w.z > .002) m += textureGrad(cast_materials,head,hx,hy)*w.z;
	if (w.w > .002) m += textureGrad(cast_materials,arm,ax,ay)*w.w;
	return m / max(.001,dot(w,vec4(1.)));
}
float authored_drink(vec2 uv, bool flask){
	vec3 pigment=texture(rest_drawing,uv).rgb;
	if(flask){
		float cap_window=smoothstep(.477,.497,uv.x)*(1.-smoothstep(.608,.633,uv.x))
			*smoothstep(.354,.369,uv.y)*(1.-smoothstep(.420,.436,uv.y));
		float cap_hue=smoothstep(.012,.065,pigment.r-pigment.g)
			*smoothstep(.038,.085,pigment.r);
		float shell_window=smoothstep(.474,.493,uv.x)*(1.-smoothstep(.618,.632,uv.x))
			*smoothstep(.409,.424,uv.y)*(1.-smoothstep(.570,.578,uv.y));
		float grey=smoothstep(.044,.109,min(pigment.r,min(pigment.g,pigment.b)))
			*(1.-smoothstep(.079,.139,abs(pigment.r-pigment.b)));
		return max(cap_window*cap_hue,shell_window*grey);
	}
	float saucer_window=smoothstep(.290,.321,uv.x)*(1.-smoothstep(.453,.472,uv.x))
		*smoothstep(.457,.466,uv.y)*(1.-smoothstep(.520,.531,uv.y));
	float cream=smoothstep(.058,.123,min(pigment.r,min(pigment.g,pigment.b)));
	float lip=(1.-smoothstep(.006,.013,abs(uv.y-.468)))
		*smoothstep(.294,.318,uv.x)*(1.-smoothstep(.423,.456,uv.x));
	return max(saucer_window*cream,lip);
}

float upper_flask_outline(vec2 uv){
	float left=mix(.484,.473,smoothstep(.417,.466,uv.y));
	return smoothstep(left-.014,left+.005,uv.x)*(1.-smoothstep(.630,.645,uv.x))
		*smoothstep(.350,.361,uv.y)*(1.-smoothstep(.469,.488,uv.y));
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
	vec2 source_uv = vec2(mirror_painting ? 1.-UV.x : UV.x, dy);
	// Keep boots on the ground and preserve the painted eye dots. This
	// mask is solely for the final paper edge, not source pigment coordinates.
	float eye_clearance = min(length((source_uv-eye_a)/eye_radius),length((source_uv-eye_b)/eye_radius));
	float ink_weight = (1.-smoothstep(.88,.995,source_uv.y)) * smoothstep(1.1,1.8,eye_clearance);
	vec2 phase_gradient=vec2(0.);
	vec2 family_live_uv=source_uv;
	if (use_live_card && !rear_view){
		family_live_uv=family_breath_uv(source_uv,phase_gradient);
	}
	vec2 px = source_uv * canvas;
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
	vec4 col;
	vec2 local=px;
	// Coverage-weighted tangent contributors, evaluated only on the
	// no-viewport path after story pigment/geometry is stable.
	vec4 coverage_weights=vec4(0.);
	float under_coverage=0.;
	vec4 sip_weights=vec4(0.);
	vec2 sip_upper_uv = vec2(0.);
	vec2 sip_lower_uv = vec2(0.);
	vec4 t=vec4(0.);
	if (rear_view) {
		// Warp the complete rear drawing gently; the feet share the front's ground anchor.
		// The front's facial and sleeve overlays must never bleed through the back.
		float weight=1.-smoothstep(.54,.94,source_uv.y);
		local=mix(px,torso,weight);
		float back_hair=smoothstep(hair_band.x,hair_band.y,source_uv.y)*(1.-smoothstep(hair_band.y,hair_band.y+.045,source_uv.y));
		local.x+=strand_shift*back_hair*canvas.x;
		col=texture(rear_drawing,local/canvas);
		if (any(lessThan(local,vec2(0.))) || any(greaterThan(local,canvas))) {col.a=0.;}
	} else {
		col=texture(legs_art,px/canvas);
		coverage_weights.x=col.a;
		t=texture(trunk_art,dyed_trunk/canvas);
		// The disconnected pigment in the donor's trunk was the tip of his old gloved hand.
		if(donor_standing){vec2 id=dyed_trunk/canvas;t.a*=1.-smoothstep(.72,.76,id.x)*smoothstep(.308,.328,id.y)*(1.-smoothstep(.412,.432,id.y));}
		coverage_weights.y=t.a;
		col=over(col,t);if(t.a>.5){local=dyed_trunk;}
		float front_hair=texture(head_art,hd/canvas).a;
		t=texture(head_art,hd/canvas);
		coverage_weights.z=t.a;
		col=over(col,t);if(t.a>.5){local=hd;}
		t=texture(arm_art,sleeve/canvas);
		// Sampling outside the drawing must be transparent: repeat_disable alone
		// stretches edge pixels into long streaks when a hand rotates.
		if(any(lessThan(sleeve/canvas,vec2(0.))) || any(greaterThan(sleeve/canvas,vec2(1.)))){t=vec4(0.);}
		coverage_weights.w=t.a;
		col=over(col,t);if(t.a>.5){local=sleeve;}
		// These are the exact original pixels under the cut joints, never
		// a painted replacement or a halo past the original outer silhouette.
		float neck_seal=1.-smoothstep(.045,.084,length((px-neck_pin)/canvas));
		float cuff_seal=1.-smoothstep(.039,.10,length((px-shoulder_pin)/canvas));
		float hip_seal=1.-smoothstep(.063,.115,length((px-trunk_pin)/canvas));
		vec4 under=texture(rest_drawing,px/canvas);
		under.a*=max(neck_seal,max(cuff_seal,hip_seal));
		under_coverage=under.a;
		if(under.a>col.a && under.a>.37){local=px;}
		col=over(under,col);
		if(use_live_card){
			col=texture(live_sheet,family_live_uv);
			if(any(lessThan(source_uv,vec2(0.))) || any(greaterThan(source_uv,vec2(1.)))){col.a=0.;}
			local=source_uv*canvas;
		}
		vec3 live_at=vec3(source_uv,1.);
		vec2 trunk_art_uv=use_live_card?vec2(dot(live_trunk_x,live_at),dot(live_trunk_y,live_at)):torso/canvas;
		vec2 cuff_art_uv=use_live_card?vec2(dot(live_cuff_x,live_at),dot(live_cuff_y,live_at)):sleeve/canvas;
		// The authored arm mask includes lavender shirt between the wrist and shoulder.
		// Lay wool over that shirt, but *under* actual auburn hair, the face and hands.
		if(scarf_mode==2){
			vec2 cloth_uv=trunk_art_uv;
			vec4 fabric=silk(cloth_uv);
			float auburn=front_hair*smoothstep(.016,.060,col.r-col.b);
			float ink=1.-smoothstep(.006,.022,max(col.r,max(col.g,col.b)));
			float above_chin=1.-smoothstep(scarf_at.y-.028,scarf_at.y-.007,cloth_uv.y);
			float glove=t.a*smoothstep(scarf_at.y+.06,scarf_at.y+.10,cloth_uv.y);
			fabric.a*=col.a*(1.-auburn)*(1.-ink*max(above_chin,glove));
			col=over(col,fabric);
		}
		if(scarf_mode==1){vec4 fabric=silk(cuff_art_uv);fabric.a*=col.a;col=over(col,fabric);}
		if(remove_tea_drawing||hide_held_tea){
			vec2 card_uv=use_live_card?source_uv:local/canvas;
			float removed=authored_drink(card_uv,tea_is_flask);
			if(use_live_card){
				removed=max(removed,max(authored_drink(trunk_art_uv,tea_is_flask),authored_drink(cuff_art_uv,tea_is_flask)));
			}
			if(tea_is_flask){
				// Above the mittens there is no hand to protect. Remove the
				// whole old contour, not just its pale pigment. Interpolate
				// the adjacent original shirt and coat across the aperture
				// so there's no flat bottle-shaped patch left in the cloth.
				vec2 cloth=use_live_card?trunk_art_uv:card_uv;
				float outline=upper_flask_outline(cloth);
				if(use_live_card){
					outline=max(outline,upper_flask_outline(cuff_art_uv));
				}
				vec3 left=texture(rest_drawing,vec2(.465,clamp(cloth.y,.344,.466))).rgb;
				vec3 right=texture(rest_drawing,vec2(.651,clamp(cloth.y,.344,.466))).rgb;
				float overlap=smoothstep(.467,.636,cloth.x);
				vec3 fabric=mix(left,right,overlap);
				float lower=smoothstep(.470,.558,card_uv.y);
				float glove_guard=smoothstep(.025,.069,col.r);
				col.rgb=mix(col.rgb,mix(fabric,vec3(.014,.013,.018),lower),removed*glove_guard);
				col.rgb=mix(col.rgb,fabric,outline*(1.-smoothstep(.474,.493,cloth.y)));

			}else{
				// Above the glove the old lip was in empty air; below it the
				// registered sleeve/hand still overlaps the burgundy skirt.
				float air=(1.-smoothstep(.482,.503,card_uv.y))*(1.-smoothstep(.418,.442,card_uv.x));
				float hand=smoothstep(.022,.076,max(col.r,max(col.g,col.b)));
				col.a*=1.-air*removed;
				col.rgb=mix(col.rgb,vec3(.013,.012,.014),removed*(1.-air)*hand);
			}
		}
		if(sip_sleeve){
			// Only the nearest original sleeve is rearticulated. The other inked
			// hand stays on the lap. No photos, generated poses or second cup.
			vec2 skin=trunk_art_uv;
			float clear=texture(bus_sleeve_mask,skin).b;
			vec4 repair=texture(bus_undercoat,skin);
			col=mix(col,repair,clear);
			vec2 hum=source_at(skin*canvas,sip_joints.xy*canvas,sip_angles.x);
			vec2 ulna=source_at(hum,sip_joints.zw*canvas,sip_angles.y);
			vec4 up=texture(bus_upper,hum/canvas);
			vec4 low=texture(bus_fore,ulna/canvas);
			if(any(lessThan(hum/canvas,vec2(0.))) || any(greaterThan(hum/canvas,vec2(1.)))){up=vec4(0.);}
			if(any(lessThan(ulna/canvas,vec2(0.))) || any(greaterThan(ulna/canvas,vec2(1.)))){low=vec4(0.);}
			sip_weights.xy=vec2(up.a,low.a);
			sip_upper_uv=hum/canvas;
			sip_lower_uv=ulna/canvas;
			col=over(over(col,up),low);
			if(up.a>.5){local=hum;}
			if(low.a>.5){local=ulna;}
		}
		if(obsolete){col.a=0.;}
		if(staged_tower_actor && t.a<.96){
			vec2 pin=torso/canvas;
			float warm=smoothstep(.011,.056,col.b-col.r)*smoothstep(.018,.065,col.g);
			float cloth=(1.-smoothstep(.40,.49,pin.y))*smoothstep(.13,.20,pin.y);
			col.rgb=mix(col.rgb,torso_fill.rgb*(.9+dot(col.rgb,vec3(.30,.59,.11))*.95),warm*cloth*.71);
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
	}
	// One edge on the finished silhouette, never outlines on each hinge/layer.
	// Defer the out-of-canvas cut until here so adjacent alpha derivatives
	// see the complete silhouette, before the independent scene fade.
	col.a *= step(0.,dy);
	float authored_alpha=col.a;
	float silhouette_delta=fwidth(authored_alpha);
	col = paper_cut_edge(col,source_uv,ink_clock,paper_edge_strength(ink_line)*ink_weight);
	// The seating cut is intentional geometry, not an animating edge.
	col.a *= step(0.,dy);
	// Hide behind the bench only after the actual paper edge.
	col.a *= step(parish_visible_uv_y.x,source_uv.y)*step(source_uv.y,parish_visible_uv_y.y);
	float body_fraction=paper_body_fraction(authored_alpha,col.a);
	paper_light_coverage=body_fraction*smoothstep(.16,.88,authored_alpha);
	if(col.a*scene_opacity<.004){discard;} ALPHA=col.a*scene_opacity;
	vec3 paper = vec3(.5,.5,1.);
	if (use_live_card && live_has_surface && !sip_sleeve) {
		vec4 field_live = texture(live_surface,family_live_uv);
		vec3 fallback = texture(paper_normal,family_live_uv).rgb;
		paper = mix(fallback,stack_tangent_normal(field_live),smoothstep(.12,.72,field_live.a));
		paper = family_breath_normal(paper,phase_gradient,canvas);
	} else if (rear_view) {
		paper = rear_has_surface ? texture(rear_normal,local/canvas).rgb :
			rear_soft_normal(rear_drawing,local/canvas);
	} else {
		// One-card LOD: tint/lighting are the same, but transport the
		// continuous authored plate through each actual hinge. No hard
		// material choice based on whichever layer crosses alpha .5.
		vec3 n0=rotated_relief(paper_normal,px/canvas,0.);
		vec3 n1=rotated_relief(paper_normal,dyed_trunk/canvas,hinges.x);
		vec3 n2=rotated_relief(paper_normal,hd/canvas,hinges.x+hinges.y);
		vec3 n3=rotated_relief(paper_normal,sleeve/canvas,hinges.x+hinges.z);
		vec4 w=coverage_weights;
		w.xyz*=vec3((1.-w.y)*(1.-w.z)*(1.-w.w),(1.-w.z)*(1.-w.w),1.-w.w);
		vec3 n=(n0*w.x+n1*w.y+n2*w.z+n3*w.w)/max(.001,dot(w,vec4(1.)));
		if (sip_sleeve) {
			if(use_live_card && live_has_surface) {
				vec4 field_live = texture(live_surface,source_uv);
				n = mix(n,stack_tangent_normal(field_live)*2.-1.,smoothstep(.12,.72,field_live.a));
			}
			n=mix(n,rotated_relief(paper_normal,sip_upper_uv,hinges.x+sip_angles.x),sip_weights.x);
			n=mix(n,rotated_relief(paper_normal,sip_lower_uv,hinges.x+sip_angles.x+sip_angles.y),sip_weights.y);
		}
		paper=normalize(vec3(n.xy,max(.22,n.z)))*.5+.5;
	}
	if(mirror_painting){paper.x=1.-paper.x;}
	// Preserve depth over opaque pigment. A tiny soft shape remains on
	// the edge but no specular outline on subpixel transparency.
	float solid = smoothstep(.42,.95,authored_alpha)*(1.-.85*smoothstep(.035,.38,silhouette_delta));
	NORMAL_MAP=mix(vec3(.5,.5,1.),paper,solid);
	NORMAL_MAP_DEPTH=relief*body_fraction;
	float luminance=dot(col.rgb,vec3(.21,.72,.07));
	float tone=mix(1.,.92+.12*smoothstep(.08,.24,luminance),live_style.w);
	float cloth=1.-smoothstep(.02,.17,col.r-col.b);
	float pigment=smoothstep(.006,.040,luminance)*(1.-smoothstep(.67,.92,luminance));
	// Add author-carved color shaping only to the actual static/rear
	// presentation; the living stack already has its own moving volume.
	vec3 field=vec3(.5,0.,0.);
	if (!use_live_card && !xmas_character_lite) {
		field=rear_view?(rear_has_surface?texture(rear_field,local/canvas).rgb:field):texture(paper_field,local/canvas).rgb;
	}
	float volume=painted_volume*relief_volume*pigment;
	vec3 shaded=col.rgb*(1.+volume*((field.r-.5)*1.12-field.g*.24)) + field.b*vec3(.048,.023,.016)*volume*body_fraction;
	shaded=mix(shaded,vec3(dot(shaded,vec3(.22,.66,.12)))*vec3(.92,.97,1.045),monochrome);
	float ink=mix(.66-.16*ink_line,1.,smoothstep(.003,.055,luminance));
	ALBEDO=shaded*tone*ink*ink_value;
	float ivory=smoothstep(.57,.85,min(col.r,min(col.g,col.b)));
	float eye_region=1.-smoothstep(.84,1.53,min(length((local/canvas-eye_a)/eye_radius),length((local/canvas-eye_b)/eye_radius)));
	EMISSION=ALBEDO*(readable_fill+(rear_view?0.:ivory*eye_region*.105*body_fraction));
	ROUGHNESS=clamp(.96-.22*live_style.z*max(0.,col.r-col.b),.65,1.);
	SPECULAR=.16*live_style.z*body_fraction;
	light_coord=local/canvas;
	float hair_glint=field.b*.12*(1.-cloth);
	float gloss=mix(.21,.055,cloth)+hair_glint;
	// These cues change ownership after the original hinge composite. Keep
	// their approved material fallback until they have matching data passes.
	bool unmodified = !use_live_card && !sip_sleeve && scarf_mode==0 &&
		!hide_held_tea && !remove_tea_drawing && !released_star;
	if (!xmas_character_lite && unmodified && use_cast_materials) {
		vec4 m=rear_view?texture(cast_materials,local/canvas):card_material(coverage_weights,
			under_coverage,px/canvas,dyed_trunk/canvas,hd/canvas,sleeve/canvas);
		float hair=m.a;
		float textile=m.b*(1.-hair);
		float skin=m.r*(1.-hair)*(1.-textile);
		gloss=mix(mix(mix(cast_material_gloss.w,cast_material_gloss.x,textile),
			cast_material_gloss.y,skin),cast_material_gloss.z,hair);
		ROUGHNESS=mix(mix(mix(.925,.976,textile),.84,skin),.755,hair);
	}
	float real_edge=smoothstep(.023,.38,silhouette_delta)*smoothstep(.06,.68,authored_alpha);
	surface_response=vec3(gloss,.22*real_edge,0.);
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
