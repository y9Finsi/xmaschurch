#include "res://addons/sprite_rig/live/paint.gdshaderinc"
uniform sampler2D live_albedo : source_color,filter_linear,repeat_disable;
uniform sampler2D relief_map : hint_normal,filter_linear_mipmap,repeat_disable;
uniform vec4 tint : source_color = vec4(1.);
uniform float relief_depth = 1.44;
uniform bool use_relief_map = false;
#include "res://addons/sprite_rig/live/paper.gdshaderinc"
uniform float readable_fill = 0.;
// Opt-in pigment exposure headroom for unusually light authored cels.
// Preserve dark ink and never change the three surface gain values.
uniform float pigment_headroom : hint_range(0.,.45) = 0.;
uniform int facing_mode = 0;
uniform vec4 live_body = vec4(0.);
uniform sampler2D stack : filter_linear,repeat_disable;
#include "res://addons/sprite_rig/live/stack_normal.gdshaderinc"
uniform bool use_stack;
uniform sampler2D surface_masks : filter_linear_mipmap,repeat_disable;
uniform bool use_surface_masks = false;
uniform float aura_strength = 0.0;
uniform vec3 aura_color : source_color = vec3(1.0, 0.93, 0.78);
// Opt-in seated story reveal and feather material. Defaults leave other actors unchanged.
uniform vec2 visible_uv_y = vec2(0.,1.);
uniform float seated_arrival : hint_range(0.0, 1.0) = 1.0;
uniform bool seated_feathers = false;
// Optional accessory mask in the full authoring canvas. G belongs to the
// accessory, not to the underlying deforming sheet (cross/lantern).
uniform int articulated_accessory = 0; // 0=none, 1=cross, 2=lantern
uniform vec3 accessory_inverse_x = vec3(1.,0.,0.);
uniform vec3 accessory_inverse_y = vec3(0.,1.,0.);
uniform float accessory_metallic = 0.;
// Opt-in G subranges, evaluated in accessory rest coordinates. Old G stays a
// single accessory mask for every existing material unless explicitly bound.
uniform bool lantern_split_accent = false;
uniform float lantern_pulse = 1.;
uniform float nod = 0.; // Existing Day 0 Watchman event writes this parameter.
#define LIVE_STACK
global uniform bool xmas_character_lite;
#include "res://addons/sprite_rig/live/light.gdshaderinc"
uniform vec2 sheet_size = vec2(1.);
// Opt-in authored stage card only. Art UVs and relief follow the
// displacement, while each boot is lifted/planted on its own beat.
uniform vec3 stage_boot_left = vec3(0.);
uniform vec3 stage_boot_right = vec3(0.);

// Only the Snow Road variant compiles the local optical integration.
#ifdef XMAS_LIVE_SNOW_ROAD
#define SNOW_AIR_TEXTURE_PROFILE
#include "res://scenes/dreams/snow_road/snow_air.gdshaderinc"
#endif

void vertex(){
	if(facing_mode==0){
		vec3 front=normalize(mat3(MODEL_MATRIX)*vec3(sin(live_pose.x),0.,cos(live_pose.x)));
		vec3 up=normalize(MODEL_MATRIX[1].xyz);
		vec3 side=normalize(cross(up,front));
		MODELVIEW_MATRIX=VIEW_MATRIX*mat4(vec4(side*length(MODEL_MATRIX[0].xyz),0.),vec4(up*length(MODEL_MATRIX[1].xyz),0.),vec4(front,0.),MODEL_MATRIX[3]);
		MODELVIEW_NORMAL_MATRIX=transpose(inverse(mat3(MODELVIEW_MATRIX)));
	}
	if(facing_mode==1){
		vec3 up=INV_VIEW_MATRIX[1].xyz;
		vec3 side=INV_VIEW_MATRIX[0].xyz;
		vec3 front=INV_VIEW_MATRIX[2].xyz;
		MODELVIEW_MATRIX=VIEW_MATRIX*mat4(vec4(side*length(MODEL_MATRIX[0].xyz),0.),vec4(up*length(MODEL_MATRIX[1].xyz),0.),vec4(front,0.),MODEL_MATRIX[3]);
		MODELVIEW_NORMAL_MATRIX=transpose(inverse(mat3(MODELVIEW_MATRIX)));
	}
	float head=1.-smoothstep(anatomy.y-.045,anatomy.y+.04,UV.y);
	float bend=facing_mode==0?live_pose.y*head:0.;
	float dy=(anatomy.y-UV.y)*sheet_size.y;
	float upper=1.-smoothstep(.22,.65,UV.y);
	VERTEX.x+=sheet_size.x*(live_body.x*(1.-smoothstep(.44,.93,UV.y))+(facing_mode==0?.008*head*live_body.w:0.));
	VERTEX.z+=sheet_size.y*live_body.y*.026*upper;
	VERTEX.y+=(cos(bend)-1.)*dy;
	float dome=1./(1.+12.*pow(abs(UV.x-anatomy.x),2.));
	VERTEX.z+=sheet_size.y*(live_pose.w*(dome-.6)*(1.-smoothstep(.51,.94,UV.y)))+sin(bend)*dy;
	if(facing_mode==2){
		vec3 boot=mix(stage_boot_left,stage_boot_right,smoothstep(.458,.522,UV.x));
		VERTEX+=boot*smoothstep(.53,.95,UV.y);
	}
}

void fragment(){
	if(UV.y<visible_uv_y.x || UV.y>visible_uv_y.y) discard;
	vec2 p=live_uv(UV);
	p.x+=live_body.z*.002*sin(p.y*124.+live_motion.z*6.)*(1.-smoothstep(.02,.11,p.y));
	vec4 authored=texture(live_albedo,p);
	vec4 finished=paper_cut_sample(live_albedo,p,authored,live_motion.z,live_motion.w);
	float body=paper_body_fraction(authored.a,finished.a);
	paper_light_coverage=body*smoothstep(.16,.88,authored.a);
	vec2 art_pixel=1./vec2(textureSize(live_albedo,0));
	vec2 sample_in=art_pixel*2.6;
	vec2 sample_out=art_pixel*8.2;
	float inner=min(min(texture(live_albedo,p+vec2(sample_in.x,0.)).a,texture(live_albedo,p-vec2(sample_in.x,0.)).a),
		min(texture(live_albedo,p+vec2(0.,sample_in.y)).a,texture(live_albedo,p-vec2(0.,sample_in.y)).a));
	float near_edge=1.-min(min(texture(live_albedo,p+vec2(sample_out.x,0.)).a,texture(live_albedo,p-vec2(sample_out.x,0.)).a),
		min(texture(live_albedo,p+vec2(0.,sample_out.y)).a,texture(live_albedo,p-vec2(0.,sample_out.y)).a));
	float pigment_support=smoothstep(.30,.89,inner)*smoothstep(.63,.98,authored.a);
	vec4 ink=finished*tint;
	float veil=seated_arrival<1.?smoothstep(UV.y*.53,UV.y*.53+.47,seated_arrival):1.;
	ink.a*=veil;
	if(facing_mode==2 && ink.a<.0015)discard;
	float accessory_mask=0.;
	vec3 accessory_light=vec3(0.);
	if(articulated_accessory>0 && use_surface_masks){
		vec3 live_p=vec3(p,1.);
		vec2 rest_p=vec2(dot(accessory_inverse_x,live_p),dot(accessory_inverse_y,live_p));
		accessory_mask=texture(surface_masks,rest_p).g;
		if(articulated_accessory==2){
			float glass_mask = accessory_mask;
			if(lantern_split_accent){
				glass_mask = smoothstep(.14,.31,accessory_mask)*(1.-smoothstep(.43,.58,accessory_mask));
				accessory_mask = smoothstep(.65,.87,accessory_mask);
			}
			vec2 from_glass=(rest_p-vec2(.315,.397))*vec2(1.,1.35);
			float glow=exp(-92.*dot(from_glass,from_glass))*(.45+.85*glass_mask);
			accessory_light=ink.rgb*vec3(2.8,1.85,.72)*glow*lantern_pulse*body;
		}
	}
	{
		vec4 layers=use_stack?texture(stack,p):vec4(0.);
		vec3 n=use_relief_map?texture(relief_map,p).rgb:paper_normal(live_albedo,p,live_zone.xy,1.);
		float part=0.;
		if(use_stack && layers.a>.12){
			vec3 mapped = stack_tangent_normal(layers);
			// Very low support at a real edge should ease in from the
			// full-card normal, not produce a sudden unrelated light line.
			n = mix(n,mapped,smoothstep(.12,.72,layers.a));
			part = stack_layer_depth(layers);
		}
		float hair=use_stack?1.-smoothstep(.025,.06,abs(part-.78)):0.;
		float cloth=1.-smoothstep(.02,.17,ink.r-ink.b);
		float skin=0.;
		float horn=0.;
		float feathers=0.;
		if(use_surface_masks){
			vec4 mat_mask=texture(surface_masks,p);
			skin=mat_mask.r;
			feathers=seated_feathers?mat_mask.g:0.;
			horn=seated_feathers?0.:(articulated_accessory>0?accessory_mask:mat_mask.g);
			cloth=mat_mask.b;
			hair=pigment_response.x>0. && !xmas_character_lite?mat_mask.a:max(hair,mat_mask.a);
		}
		if(pigment_response.x>0. && !xmas_character_lite){
			// No anatomical interpretation of stack depth across unrelated rigs.
			if(!use_surface_masks) hair=0.;
			float gain=mix(mix(.32,1.,cloth),.68,hair);
			gain=mix(gain,.27,skin)*(1.-horn)*(1.-feathers);
			vec2 delta=pigment_gradient(live_albedo,p,art_pixel,authored.rgb);
			delta*=gain*pigment_response.x*pigment_support*(1.-near_edge);
			vec3 tangent=n*2.-1.;
			if(tangent.z>.01) n=normalize(vec3(tangent.xy+delta*tangent.z,tangent.z))*.5+.5;
		}
		float gloss=mix(mix(mix(.22,.09,cloth),.66,hair),.42,horn);
		// Only the true full figure edge lights; boundary motion uses its
		// own paper amount. Surface detail never invents an interior rim.
		float edge=near_edge*pigment_support;
		float chin=1.-smoothstep(.01,.055,length((p-(anatomy.xy+vec2(0.,.015)))*vec2(.46,1.)));
		float value=dot(ink.rgb,vec3(.21,.72,.07));
		float tone=mix(1.,.92+.12*smoothstep(.08,.24,value),live_style.w);
		tone *= 1.-pigment_headroom*smoothstep(.32,.83,value);
		float bow_contact=articulated_accessory==2?clamp(nod,0.,1.)*.03:0.;
		vec3 seated_tone=seated_feathers?mix(mix(vec3(.909,.916,.957),vec3(.978,.947,.920),skin),vec3(.846,.929,1.025),feathers*.72):vec3(1.);
		ALBEDO=ink.rgb*tone*(1.-chin*(.18*live_style.y+bow_contact))*seated_tone*veil;
		// Transparency/edge antialiasing isn't actual carved depth.
		// Retain the full relief gain inside the painted material, not
		// the high-frequency border of an alpha-cut physical sheet.
		NORMAL_MAP=mix(vec3(.5,.5,1.),n,pigment_support);
		NORMAL_MAP_DEPTH=relief_depth*body*(use_surface_masks?mix(1.,.68,skin):1.);
		float rough_base=use_surface_masks?mix(mix(.96,.80,skin),.62,max(horn,hair*.5)):clamp(.96-.22*live_style.z*max(0.,ink.r-ink.b),.55,1.);
		ROUGHNESS=seated_feathers?clamp(.94+.04*cloth-.025*feathers,.90,.99):clamp(rough_base-.14*live_style.z*horn,.45,1.);
		SPECULAR=(.16*live_style.z+.10*horn+.04*hair)*body;
		METALLIC=accessory_metallic*accessory_mask*body;
		EMISSION=ALBEDO*readable_fill+(aura_color*aura_strength*(.08+.35*edge)*authored.a*body+accessory_light)*veil;
		light_coord=p;
		surface_response=vec3(gloss,edge,part);
		ALPHA=ink.a;
	}

#ifdef XMAS_LIVE_SNOW_ROAD
	if (ink.a > 0.0001) {
		// Same full-length air path as the authored one-card counterpart.
		// Do not touch alpha: it still represents real ink and story fades.
		vec3 path = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz - CAMERA_POSITION_WORLD;
		float metres = length(path);
		vec4 mist = snow_air_along(CAMERA_POSITION_WORLD, path / max(.001, metres), min(178.0, metres), 10);
		ALBEDO *= mist.a;
		EMISSION = EMISSION * mist.a + mist.rgb * (1.0 - mist.a);
		surface_response.xy *= mist.a;
	}
#endif
}
