shader_type spatial;
render_mode blend_mix, depth_prepass_alpha, cull_disabled;

// Angelessa only: Demoness light response over the pose's own continuous
// registered form. Keep the pigment, physical joints and painted edges.
#include "res://addons/sprite_rig/live/paint.gdshaderinc"
#include "res://addons/sprite_rig/live/stack_normal.gdshaderinc"

uniform sampler2D live_albedo : source_color, filter_linear, repeat_disable;
uniform sampler2D relief_map : hint_normal, filter_linear_mipmap, repeat_disable;
uniform sampler2D stack : filter_linear, repeat_disable;
uniform sampler2D surface_masks : filter_linear_mipmap, repeat_disable;
uniform bool use_surface_masks;
uniform bool use_relief_map;
uniform bool use_stack;
uniform bool seated_feathers;
// Current paint-viewport UV -> the authored canvas of the active head.
// Default identity also covers static/editor previews without a rig.
uniform vec3 head_material_u = vec3(1.,0.,0.);
uniform vec3 head_material_v = vec3(0.,1.,0.);
uniform vec4 tint : source_color = vec4(1.);
uniform float relief_depth = 1.44;
uniform float readable_fill = 0.1;
uniform float live_bounce = .75;
uniform float aura_strength = 0.;
uniform vec3 aura_color : source_color = vec3(1.,.93,.78);
uniform float seated_arrival = 1.;
uniform int facing_mode;
uniform vec2 sheet_size = vec2(1.);
uniform vec4 live_body = vec4(0.);
global uniform bool xmas_character_lite;

varying vec2 painted_uv_at;
varying vec4 material_response; // matte feathers, gloss, depth order, true painted edge
varying float light_coverage;
varying float stack_coverage;
varying vec4 angel_material; // weighted skin, hair, gold and garment/veil
varying float face_coverage;
varying vec3 strand_axis_view;

void vertex() {
	if (facing_mode==0) {
		vec3 up = normalize(MODEL_MATRIX[1].xyz);
		vec3 front = normalize(mat3(MODEL_MATRIX)*vec3(sin(live_pose.x),0.,cos(live_pose.x)));
		vec3 side = normalize(cross(up,front));
		MODELVIEW_MATRIX = VIEW_MATRIX*mat4(vec4(side*length(MODEL_MATRIX[0].xyz),0.),
			vec4(up*length(MODEL_MATRIX[1].xyz),0.),vec4(front*length(MODEL_MATRIX[2].xyz),0.),MODEL_MATRIX[3]);
		MODELVIEW_NORMAL_MATRIX = transpose(inverse(mat3(MODELVIEW_MATRIX)));
	} else if (facing_mode==1) {
		MODELVIEW_MATRIX = VIEW_MATRIX*mat4(vec4(INV_VIEW_MATRIX[0].xyz*length(MODEL_MATRIX[0].xyz),0.),
			vec4(INV_VIEW_MATRIX[1].xyz*length(MODEL_MATRIX[1].xyz),0.),
			vec4(INV_VIEW_MATRIX[2].xyz*length(MODEL_MATRIX[2].xyz),0.),MODEL_MATRIX[3]);
		MODELVIEW_NORMAL_MATRIX = transpose(inverse(mat3(MODELVIEW_MATRIX)));
	}
	// Lift the clump tangent into light() in the same view basis as the
	// billboard. No screen-space direction or head pose guesses.
	strand_axis_view = normalize(MODELVIEW_NORMAL_MATRIX*vec3(0.,1.,0.));
	float upper = 1.-smoothstep(.24,.62,UV.y);
	float torso_share = 1.-smoothstep(.41,.78,UV.y);
	float from_center = UV.x-anatomy.x;
	float dome = exp(-12.*from_center*from_center);
	// Keep the full-card perspective subtle; the planted part never moves.
	VERTEX.x += sheet_size.x*live_body.x*torso_share*.74;
	VERTEX.z += sheet_size.y*(.020*live_body.y*upper + live_pose.w*(dome-.61)*torso_share);
}

float paint_support(vec2 p, vec2 q) {
	return min(min(texture(live_albedo,p+vec2(q.x,0.)).a, texture(live_albedo,p-vec2(q.x,0.)).a),
		min(texture(live_albedo,p+vec2(0.,q.y)).a,texture(live_albedo,p-vec2(0.,q.y)).a));
}

// Depth separates wings from blonde hair in the moving plate. Starting
// from that plate, rather than a moving silhouette tested against a static
// mask, gives each wing and hair clump the same finish in every pose.
float feather_at(float depth) {
	return seated_feathers ? 1.-smoothstep(.133,.20,depth)
		: 1.-smoothstep(.055,.078,depth);
}

float hair_at(float depth) {
	float front_hair = 1.-smoothstep(.015,.045,abs(depth-(seated_feathers?.73:.74)));
	float rear_hair = seated_feathers ? 1.-smoothstep(.012,.030,abs(depth-.24))
		: 1.-smoothstep(.009,.025,abs(depth-.10));
	return max(front_hair,rear_hair);
}

vec3 filtered_moving_form(vec2 p, vec3 center) {
	// Dequantize the moving form without smearing an occluded feather/hair
	// normal down the neighbour. A range gate preserves a real change in
	// form; unlike a depth-ID test, it does not expose a join between two
	// cuts sharing the same smooth normal (sleeve / collar / body).
	vec2 step_px = 1.8/vec2(textureSize(stack,0));
	vec3 sum = center*2.;
	float count = 2.;
	for (int yi=-1; yi<=1; yi++) {
		for (int xi=-1; xi<=1; xi++) {
			if (xi==0 && yi==0) continue;
			vec4 adjacent = texture(stack,p+vec2(float(xi),float(yi))*step_px);
			vec3 slope = stack_tangent_normal(adjacent);
			float in_range = 1.-smoothstep(.025,.075,length(center.xy-slope.xy));
			float w = smoothstep(.83,.99,adjacent.a)*in_range*((xi==0 || yi==0)?1.:.65);
			sum += slope*w;
			count += w;
		}
	}
	return normalize((sum/count)*2.-1.)*.5+.5;
}

#include "res://addons/sprite_rig/live/pigment.gdshaderinc"

vec3 match_form_response(vec3 encoded, float gain, vec2 detail, float body_weight) {
	// Shape the existing continuous tangent slope, not separate silhouettes.
	// The Demoness's fine+sdf stack has a steeper opaque form field (about
	// 28° median vs 14° standing here); roll the strongest slopes off so
	// skimming light reveals folds instead of exposed plastic bands.
	vec3 decoded = encoded*2.-1.;
	vec2 slope = decoded.xy/max(.65,decoded.z)*gain;
	float power = dot(slope,slope);
	slope *= 1.+body_weight*(.035+.28*smoothstep(.22,.95,power));
	slope += detail;
	slope *= inversesqrt(1.+dot(slope,slope)*mix(.3136,.185,body_weight));
	return normalize(vec3(slope,1.))*.5+.5;
}

void fragment() {
	vec2 p = live_uv(UV);
	vec4 source = texture(live_albedo,p);
	vec4 ink = paper_cut_sample(live_albedo,p,source,live_motion.z,live_motion.w)*tint;
	float arrival = seated_arrival<1.?smoothstep(UV.y*.53,UV.y*.53+.47,seated_arrival):1.;
	ALPHA = ink.a*arrival;
	if (facing_mode==2 && ALPHA<.0015) discard;

	vec2 px = 1./vec2(textureSize(live_albedo,0));
	float interior = smoothstep(.34,.95,paint_support(p,px*2.35))*smoothstep(.60,.99,source.a);
	float true_edge = interior*(1.-smoothstep(.28,.92,paint_support(p,px*7.)));
	vec4 layers = use_stack?texture(stack,p):vec4(0.);
	float depth = use_stack?stack_layer_depth(layers):0.;
	
	stack_coverage = layers.a;
	float registered = smoothstep(.35,.87,stack_coverage);
	float head_owner = (1.-smoothstep(.013,.035,abs(depth-(seated_feathers?.47:.51))))*registered;
	vec3 mask_p = vec3(p,1.);
	vec2 head_mask_uv = vec2(dot(head_material_u,mask_p),dot(head_material_v,mask_p));
	vec4 material_mask = use_surface_masks?texture(surface_masks,mix(p,head_mask_uv,head_owner)):vec4(0.);
	float chroma = ink.r - ink.b;
	// In a valid moving interior, layer ownership takes precedence over
	// the pose's fallback masks. At a blended edge, vary the blend smoothly.
	float wing = mix(material_mask.g,feather_at(depth),registered);
	float hair = mix(material_mask.a,hair_at(depth),registered)*(1.-wing);
	// The seated head includes front locks. Require both warm moving
	// pigment and head ownership to admit the secondary hair mask.
	if (seated_feathers) {
		float head = 1.-smoothstep(.012,.035,abs(depth-.47));
		float blonde = smoothstep(.045,.17,ink.g-ink.b)*(1.-smoothstep(.11,.32,ink.r-ink.g));
		hair = max(hair,head*registered*material_mask.a*blonde*(1.-wing));
	}
	float fabric = use_surface_masks ? material_mask.b : 1.-smoothstep(.02,.17,chroma);
	// The belt/cuffs use the harder finish, not the response of blonde hair.
	float gold = smoothstep(.24,.55,chroma)*smoothstep(.11,.40,ink.g-ink.b)*
		smoothstep(.2,.62,ink.r)*(1.-hair)*(1.-wing);
	float skin = material_mask.r*(1.-hair)*(1.-gold)*(1.-wing);
	float garment = fabric*(1.-hair)*(1.-gold)*(1.-wing)*(1.-skin);
	// The blindfold belongs to the painted head slot, but behaves as matte
	// fabric, not part of the face. Diffuse moves across it without skin sheen.
	float veil = head_owner*garment;
	float face = head_owner*skin*(1.-fabric);
	angel_material = vec4(skin,hair,gold,garment);
	face_coverage = face;
	// Same material response as the reference: default/skin .22, cloth .09,
	// hair .66, hard accent .42; feathers remain matte.
	float gloss = mix(mix(mix(.22,.09,fabric),.66,hair),.42,gold);
	gloss = mix(gloss,.09,wing);

	vec3 neutral = vec3(.5,.5,1.);
	vec3 n = neutral;
	if (use_stack) {
		if (stack_coverage>.12) {
			vec3 mapped = filtered_moving_form(p,stack_tangent_normal(layers));
			// Fade the animated map to flat at partial coverage. A static
			// pose normal is from the wrong place once a sleeve has moved.
			n = mix(neutral,mapped,smoothstep(.12,.72,stack_coverage));
		}
	} else if (use_relief_map) {
		n = texture(relief_map,p).rgb;
	}
	float tangent_gain = mix(mix(mix(1.92,1.70,hair),1.63,skin),1.36,wing);
	// Lift the existing registered cheek planes, not the pigment or UV.
	// Compact strength falls off at high slopes and on the veil; preserves
	// lips, face outline and the independently transported neck seam.
	vec2 planar_slope = n.xy*2.-1.;
	float stable_cheek = face*interior*(1.-true_edge)*(1.-smoothstep(.16,.49,length(planar_slope)));
	n.xy += planar_slope*vec2(.235,.115)*stable_cheek*.5;
	// Reinforce quiet material changes; do not amplify already-strong
	// strokes. Fade below pixel size instead of shimmering at distance.
	float weight = registered*interior*(1.-true_edge)*(1.-wing)*(1.-gold);
	float texels_per_pixel = max(length(dFdx(p)/px),length(dFdy(p)/px));
	float detail_fade = 1.-smoothstep(1.25,3.2,texels_per_pixel);
	float fold_gain = seated_feathers ? 1.85 : 2.45;
	vec2 detail = vec2(0.);
	if (!xmas_character_lite && weight*detail_fade>.005) {
		detail = pigment_gradient(live_albedo,p,px,source.rgb);
		float quiet_fold = 1.-smoothstep(.009,.047,length(detail));
		float strength = mix(mix(.26,fold_gain, fabric),.96,hair);
		strength *= 1.+garment*(1.-veil*.65)*quiet_fold*.55;
		detail *= weight*detail_fade*mix(strength,.44,skin);
	}
	n = match_form_response(n,tangent_gain,detail,weight*(seated_feathers?.60:1.));

	float value = dot(ink.rgb,vec3(.2126,.7152,.0722));
	// An albedo shoulder starts before display white; a log-like shoulder
	// preserves the original differences between two light feather strokes.
	// Keep black ink and dark shaded pigment exactly at their input value.
	float shoulder = max(0.,value-.235);
	float headroom = 1./(1.+shoulder*(.64+.30*wing+.10*hair));
	vec2 chin_offset = (p-anatomy.xy-vec2(0.,.045))/vec2(.16,.034);
	float collar = exp(-dot(chin_offset*chin_offset,vec2(2.0,1.6)));
	// Preserve the upper limit of the original pigment-local chin shade;
	// the stronger contact channel below is driven by the actual layers.
	float local_occlusion = 1.-collar*.105*min(live_style.y,seated_feathers?.80:.62)*(1.-wing);
	ALBEDO = ink.rgb*headroom*local_occlusion*arrival;
	light_coverage = paper_body_fraction(source.a,ink.a)*smoothstep(.12,.88,source.a);
	NORMAL_MAP = mix(vec3(.5,.5,1.),n,interior);
	// Use the reference's softer finite skin slope. Cloth, hair, trim
	// and wings still read the full selected relief of 1.44.
	NORMAL_MAP_DEPTH = relief_depth*light_coverage*mix(1.,.68,skin);
	// Matched to the reference's .96 cloth / .80 skin / .62 hard material,
	// and exactly its highlight multiplier. Do not copy horn gloss to wings.
	float rough_base = mix(mix(.96,.80,skin),.62,max(gold,hair*.5));
	ROUGHNESS = mix(clamp(rough_base-.14*live_style.z*gold,.45,1.),.96,wing);
	SPECULAR = mix(.16*live_style.z+.10*gold+.04*hair,.16*live_style.z,wing)*light_coverage;
	METALLIC = 0.0;
	EMISSION = ALBEDO*readable_fill*(seated_feathers?.40:.47)
		+ aura_color*aura_strength*(.055+.16*true_edge)*source.a*light_coverage*arrival;
	material_response = vec4(wing,gloss,depth,true_edge);
	painted_uv_at = p;
}

void light() {
	float ndl = dot(NORMAL,LIGHT);
	float forward = max(0.,ndl);
	float flute = smoothstep(-.22,.11,ndl)*(1.-smoothstep(.72,1.,ndl));
	float wing_wrap = material_response.x*.085;
	// Same reference cel curve; blend it in at the turning plane rather
	// than lifting the dark rim. The original .86 diffuse peak and the
	// pigment headroom leave room for a glint on white feathers.
	float wrapped = .19+.45*smoothstep(-.28,.17,ndl)+.36*smoothstep(.49,.85,ndl);
	float cel = .86*mix(forward,wrapped,clamp(live_style.w*.53,0.,1.));
	float base = forward*.86+flute*(.10+wing_wrap);
	float turn = smoothstep(-.28,.38,ndl)*mix(.70,.25,material_response.x);
	float diffuse = mix(base,cel,turn);
	// Light-dependent wrap only. No extra emission in an unlit scene.
	vec4 mats = angel_material;
	float material_wrap = .135+.025*mats.x-.054*mats.y-.044*mats.z-.022*mats.w;
	diffuse += material_wrap*(1.-smoothstep(-.30,.32,ndl))*(1.-material_response.x)*light_coverage;
	vec3 incoming = LIGHT_COLOR*ATTENUATION/PI;
	float pigment = smoothstep(.006,.17,max(ALBEDO.r,max(ALBEDO.g,ALBEDO.b)));
	float occlusion = 0.;
	if (use_stack && !xmas_character_lite && live_style.y>.001 && light_coverage>.78) {
		vec2 cast = vec2(LIGHT.x,-LIGHT.y)*vec2(.012,.006)+vec2(0.,-.003);
		vec4 hit = textureLod(stack,painted_uv_at+cast,0.);
		vec4 near_hit = textureLod(stack,painted_uv_at+cast*.55,0.);
		// .10-.13 are also the depth differences across approved sleeve
		// joints. Reserve contact darkening for genuine layer separation.
		occlusion = smoothstep(.12,.24,stack_layer_depth(hit)-material_response.z)*smoothstep(.64,.95,hit.a)*.53;
		occlusion += smoothstep(.12,.24,stack_layer_depth(near_hit)-material_response.z)*smoothstep(.64,.95,near_hit.a)*.47;
		occlusion *= smoothstep(.72,.97,stack_coverage);
	}
	// A soft head catch shadow; leave the ordinary sleeve threshold and
	// ordinary torso AO untouched. Both taps are on the synchronized plate.
	float shade = 1.-occlusion*min(.43,live_style.y*(.29+.035*face_coverage));
	// Keep the reference response to grazing lights, but use Angelessa's
	// cool bounce instead of importing the Demoness's magenta pigment.
	vec3 bounce = vec3(.105,.111,.156)*live_bounce*max(0.,-ndl)*pigment;
	bounce *= 1.-.19*mats.y-.24*mats.z;
	DIFFUSE_LIGHT += (vec3(diffuse)+bounce)*incoming*shade;
	// Base specular lobe, coefficient and pigment protection used by
	// the Demoness. Alpha/true_edge still use the pilot's registered figure
	// mask, so this never paints a highlight on a cut or transparent fringe.
	float protect = smoothstep(.003,.085,max(ALBEDO.r,max(ALBEDO.g,ALBEDO.b)));
	// Hair reflects across the visible locks, weaker along their axes.
	// Leave the broad veil/cloth lobe matte and suppress sheen in shadow.
	vec3 light_view = LIGHT+VIEW;
	vec3 halfway = light_view*inversesqrt(max(.000001,dot(light_view,light_view)));
	float nh = dot(NORMAL,halfway);
	float lit = smoothstep(0.,.24,ndl);
	float gloss = material_response.y;
	float glint = pigment_peak(gloss,nh,ndl,44.)*gloss;
	vec3 strand = strand_axis_view-NORMAL*dot(NORMAL,strand_axis_view);
	float strand_len = max(.03,length(strand));
	float along = abs(dot(halfway,strand))/strand_len;
	float hair_peak = pow(clamp(nh,0.,1.),27.)*(1.-.63*smoothstep(.07,.53,along))*lit*.55;
	float face_peak = pow(clamp(nh,0.,1.),18.)*lit*.135;
	float gold_peak = pow(clamp(nh,0.,1.),62.)*lit*.54;
	glint = mix(mix(glint,face_peak,.76*mats.x),hair_peak,mats.y);
	vec3 reflected = mix(vec3(glint),gold_peak*vec3(1.,.77,.42),mats.z);
	float grazing = 1.-smoothstep(-.52,.08,ndl);
	float rim = material_response.w*grazing*live_style.x;
	vec3 rim_ink = mix(ALBEDO,vec3(1.),mix(.075,.04,material_response.x));
	reflected *= shade*(1.-.75*material_response.x);
	SPECULAR_LIGHT += incoming*protect*
		(reflected*live_style.z*.28+rim_ink*rim*.36)*light_coverage;
}
