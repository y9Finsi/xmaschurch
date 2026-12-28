shader_type canvas_item;
render_mode unshaded;
#include "res://addons/sprite_rig/live/staged_painted_eyes.gdshaderinc"
#include "res://addons/sprite_rig/live/sleeve_warp.gdshaderinc"
uniform bool staged_eye_layer=false;
uniform sampler2D slope : hint_normal, filter_linear, repeat_disable;
uniform sampler2D registered_ink : filter_linear, repeat_disable;
uniform sampler2D registered_normal : hint_normal, filter_linear, repeat_disable;
uniform bool has_registered_ink = false;
uniform bool has_registered_normal = false;
uniform bool continuous_relief = false;
uniform int legacy_cut_relief = 0; // 1=old, 2=only old fine, 3=only old hull. Atelier A/B only.
uniform sampler2D field : filter_linear, repeat_disable;
uniform vec4 crop;
uniform float part;
uniform float volume;
uniform bool has_field;
uniform bool has_slope;
uniform vec4 join_zone;
uniform vec4 slope_rect = vec4(0.,0.,1.,1.);
varying vec2 axis;
varying vec2 slope_x;
varying vec2 slope_y;
void vertex(){
	axis=normalize(MODEL_MATRIX[0].xy);
	// Transport tangent slopes by the same animated affine transform as the
	// pigment, including a mirrored actor or anisotropic inhale. Eliminate
	// viewport resolution / uniform rig scale, which are not material depth.
	mat2 basis = mat2(MODEL_MATRIX[0].xy*vec2(1.,-1.), MODEL_MATRIX[1].xy*vec2(-1.,1.));
	float area = abs(determinant(basis));
	if (area > .00000001) {
		mat2 slopes = transpose(inverse(basis)) * sqrt(area);
		slope_x = slopes[0];
		slope_y = slopes[1];
	} else {
		slope_x = vec2(1.,0.);
		slope_y = vec2(0.,1.);
	}
}
void fragment(){
	mat2 sleeve_pullback;
	vec2 ink_uv=sleeve_uv(staged_eye_layer?staged_eye_uv(UV):UV,sleeve_pullback);
	if(sleeve_warp_enabled && (any(lessThan(ink_uv,vec2(0.))) || any(greaterThan(ink_uv,vec2(1.))))) discard;
	vec4 source=texture(TEXTURE,ink_uv);
	if(source.a<.015)discard;
	if(staged_eye_layer)source.a=staged_eye_alpha(source.a);
	vec2 canvas_uv=mix(uv_rect.xy,uv_rect.zw,ink_uv);
	vec2 grad;
	if (legacy_cut_relief == 0 && continuous_relief && has_registered_normal) {
		// One continuous authored plate, sampled in each bone's own
		// coordinates. Don't fetch the obsolete per-cut maps in this path.
		grad=texture(registered_normal,canvas_uv).xy*2.-1.;
	} else {
		vec2 v=(canvas_uv-crop.xy)/crop.zw;
		vec2 slope_uv=(canvas_uv-slope_rect.xy)/max(slope_rect.zw-slope_rect.xy,vec2(.0001));
		vec2 fine = has_slope ? texture(slope,slope_uv).xy*2.-1. : vec2(0.);
		vec2 hull = has_field ? texture(field,v).xy*2.-1. : vec2(0.);
		if (!has_field && !has_slope) {
			vec2 dx=vec2(.035,0.),dy=vec2(0.,.021);
			hull=.58*vec2(texture(TEXTURE,ink_uv-dx).a-texture(TEXTURE,ink_uv+dx).a,
				texture(TEXTURE,ink_uv-dy).a-texture(TEXTURE,ink_uv+dy).a);
		}
		hull.y=-hull.y;
		grad=fine*1.18+hull*volume;
		if (legacy_cut_relief == 0) {
			// A cut-piece silhouette is not an actual bevel. Its companion
			// canvas distinguishes real outer shape from a hidden join.
			float interior=0.;
			if (has_registered_ink) {
				vec2 radius=vec2(.020,.009);
				float center=texture(registered_ink,canvas_uv).a;
				float whole=min(min(texture(registered_ink,canvas_uv+vec2(radius.x,0.)).a,
					texture(registered_ink,canvas_uv-vec2(radius.x,0.)).a),
					min(texture(registered_ink,canvas_uv+vec2(0.,radius.y)).a,
					texture(registered_ink,canvas_uv-vec2(0.,radius.y)).a));
				interior=smoothstep(.40,.91,whole)*smoothstep(.72,.96,center);
			}
			float cut = has_field ? smoothstep(.08,.58,length(hull)) : 1.-smoothstep(.64,.99,source.a);
			vec2 quiet = has_registered_normal ? texture(registered_normal,canvas_uv).xy*2.-1. : fine;
			vec2 authored = mix(fine,quiet,interior*cut);
			// Don't count the narrow silhouette twice when authored relief
			// already provides an edge, but retain real local form.
			grad=authored+hull*volume*(1.-interior*cut)*(has_slope?.43:1.);
		}
		if (join_zone.z>0. && join_zone.w>0.) {
			vec2 arm=(canvas_uv-join_zone.xy)/join_zone.zw;
			grad=mix(grad,vec2(arm.x*.15,-arm.y*.74),1.-smoothstep(.45,1.,length(arm)));
		}
		if (legacy_cut_relief == 2) grad = fine*1.18;
		if (legacy_cut_relief == 3) grad = hull*volume;
	}
	if(sleeve_warp_enabled){
		// Map tangent slopes through the same local inverse Jacobian.
		grad=vec2(1.,-1.)*(transpose(sleeve_pullback)*(grad*vec2(1.,-1.)));
	}
	mat2 normal_basis = legacy_cut_relief != 0 ? mat2(vec2(axis.x,-axis.y),vec2(axis.y,axis.x)) : mat2(slope_x,slope_y);
	vec2 n=normalize(vec3(normal_basis*grad,1.)).xy;
	COLOR=vec4(.5+.5*n,part,source.a);
}
