shader_type spatial;
render_mode blend_mix, depth_prepass_alpha, diffuse_burley, specular_schlick_ggx;

uniform vec4 tint : source_color = vec4(0.92, 0.96, 1.0, 1.0);
uniform float radiance = 1.8;
instance uniform float window_finish = 0.0;
// Authored stained-glass maps, already present in the Gothic kit. Their
// relief is confined to the hand-leaded joints; no second grid is painted.
uniform sampler2D casting_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D casting_orm : filter_linear_mipmap, repeat_enable;
// Restyled existing CC0 GothicLikeStructures glass. RGB = restrained
// colour, alpha = actual geometric came / glass coverage.
uniform sampler2D lancet_atlas : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D rose_atlas : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
instance uniform vec4 glass_frame = vec4(-1.,.89,1.,5.11);
uniform sampler2D window_actor_atlas : source_color, filter_nearest, repeat_disable;
instance uniform float window_actor = 0.0;
instance uniform vec2 window_actor_center = vec2(0.0);
varying vec3 local;

void vertex() {
	local = VERTEX;
}

// Distances in metres, with filtered edges on the lead came.
void fragment() {
	vec2 p = local.xy;
	bool rose = abs(NODE_POSITION_WORLD.y - 12.0) < 0.1 && NODE_POSITION_WORLD.z > 11.0;
	rose = rose || (abs(NODE_POSITION_WORLD.x) < 0.1 && NODE_POSITION_WORLD.z < -11.0 && NODE_POSITION_WORLD.y > 5.0);
	vec2 q = p - vec2(0.015, 2.84);
	float r = length(q);
	float a = atan(q.y, q.x);
	float aa = clamp(length(fwidth(p)), 0.001, 0.06);
	vec2 grid = vec2(p.x + p.y, p.y - p.x) * 2.25;
	vec2 d = abs(fract(grid) - 0.5);
	float joint = (0.5 - max(d.x, d.y)) * 0.31;
	vec2 tile = floor(grid);
	float seed = fract(sin(dot(tile,vec2(13.72,37.21))) * 923.62);
	vec3 cobalt = vec3(0.068,0.108,0.245);
	vec3 amber = vec3(0.60,0.33,0.135);
	vec3 ruby = vec3(0.36,0.077,0.087);
	vec3 glass = mix(cobalt,vec3(0.10,0.285,0.35),seed * seed);
	float band = abs(fract(p.x) - 0.5);
	float ornament = abs(fract(p.y * 0.68) - 0.5) + band;
	if (rose) {
		float petal = abs(cos(6.0*a));
		float scallop = abs(r - 0.67 - 0.82 * petal);
		float spoke = abs(sin(12.0*a))*r/12.0;
		joint = min(min(scallop,spoke),abs(fract(r*2.5 + 0.12)-0.5)*0.4);
		glass = mix(cobalt, vec3(0.12,0.33,0.385), petal*0.8);
		if (r < 0.67 + 0.82 * petal) { glass = ruby; }
		if (scallop < 0.075 || abs(r-1.78) < 0.085 || r < 0.35) { glass = amber; }
	} else if (window_finish == 1.0 || window_finish == 3.0) {
		vec2 grid_side = vec2(p.x + p.y, p.y - p.x) * 1.30;
		vec2 side_dist = abs(fract(grid_side) - 0.5);
		joint = (0.5 - max(side_dist.x, side_dist.y)) * 0.54;
		glass = mix(vec3(0.085, 0.19, 0.27), vec3(0.18, 0.33, 0.34), 0.35 + seed * 0.65);
		if (abs(p.x) > 0.51 && abs(p.x) < 0.66) { glass = vec3(0.47, 0.25, 0.12); }
		if (window_finish == 3.0 && p.y > 2.46 && p.y < 2.96 && p.x > 0.04 && p.x < 0.39) {
			glass = vec3(0.42, 0.53, 0.53);
			joint = min(joint, min(min(p.y - 2.46, 2.96 - p.y), min(p.x - 0.04, 0.39 - p.x)));
		}
	} else {
		if (ornament < 0.33) { glass = ruby; }
		if (abs(ornament - 0.33) < 0.052 || ornament < 0.105 || band > 0.456) { glass = amber; }
		joint = min(joint,abs(ornament - 0.39)*0.76);
	}
	float lead = smoothstep(0.009-aa*0.35,0.016+aa*0.48,joint);
	vec2 frame_extent=max(glass_frame.zw-glass_frame.xy,vec2(.01));
	vec2 picture_uv = (p-glass_frame.xy)/frame_extent;
	picture_uv.y=1.0-picture_uv.y;
	if(!rose){
		// Use two individually-proportioned lancets in the wide bays; the
		// short clerestory uses the atlas' middle medallions, not a squashed arch.
		if(frame_extent.x>3.1){picture_uv.x=fract(picture_uv.x*2.0);}
		if(frame_extent.y<3.1){picture_uv.y=mix(.18,.84,picture_uv.y);}
	}
	vec4 picture=rose?texture(rose_atlas,picture_uv):texture(lancet_atlas,picture_uv);
	vec3 style_glass=picture.rgb*vec3(1.05,1.05,1.04);
	float style_lead=smoothstep(.15,.80,picture.a);
	// The nave wants cooler blue glass at night; the historic apse keeps
	// the richer ruby and cyan. Geometric sash opening and story stay fixed.
	if(window_finish==1.0||window_finish==3.0){
		style_glass=mix(style_glass,style_glass*vec3(.86,.95,1.10),.35);
	}
	glass=mix(glass,style_glass,.90);
	lead=style_lead;
	// Mouth-blown glass has a quiet flow within a sheet. Keep streaks wider than
	// a pixel in the current camera; the old high-frequency moiré did not.
	float detail = 1.0 - smoothstep(.009,.042,aa);
	float flow = sin(p.y*8.6 + sin(p.x*3.1 + seed*3.)*1.35 + seed*5.);
	float grain = sin(dot(p,vec2(26.,38.))) * sin(dot(p,vec2(31.,-19.))) * detail;
	vec2 lead_uv = UV;
	vec2 casting = texture(casting_normal,lead_uv).rg * 2.0 - 1.0;
	vec2 metals = texture(casting_orm,lead_uv).rg;
	float raised = 1.0 - smoothstep(.13,.74,picture.a);
	// A rounded solder came has a modest millimetre-scale crown. Derivatives
	// are applied to the physical view position, independent of atlas UVs.
	float solder_height = raised * (.0020+.00035*metals.r)*detail;
	vec3 dp_x = dFdx(VERTEX), dp_y = dFdy(VERTEX);
	vec3 rx = cross(dp_y,NORMAL), ry = cross(NORMAL,dp_x);
	float det = dot(dp_x,rx);
	vec3 grad = (dFdx(solder_height)*rx + dFdy(solder_height)*ry)
		* sign(det)/max(abs(det),.0000001);
	vec3 bump = normalize(NORMAL - grad);
	float pane_tilt = detail*(1.0-raised)*.013;
	vec2 wave = vec2(flow,cos(p.y*4.4+p.x*2.7+seed*3.));
	NORMAL = normalize(bump + (TANGENT*wave.x + BINORMAL*wave.y)*pane_tilt
		+ (TANGENT*casting.x + BINORMAL*casting.y)*raised*detail*.045);
	// A narrow amber collar around actual rose petals; silver-stained edge,
	// not a flat emission halo. The ordinary nave is deliberately restrained.
	if (rose) {
		// Existing stone tracery and coloured geometric rim, not a painted grid.
		glass *= mix(.91,1.0,smoothstep(.35,.68,picture.a));
	}
	glass *= 1.0 + flow*.043*detail;
	float actor_density = 0.0;
	if (window_actor > 0.0) {
		// Project the head crop onto the glass. Keep its lead lines and cold color.
		vec2 at = (p - window_actor_center) / vec2(0.80, -0.66) + 0.5;
		if (all(greaterThanEqual(at, vec2(0.0))) && all(lessThanEqual(at, vec2(1.0)))) {
			vec2 uv = (vec2(119.0, 0.0) + at * vec2(225.0, 187.0)) / vec2(461.0, 1024.0);
			vec4 actor = texture(window_actor_atlas, uv);
			float eye_and_face = smoothstep(0.06, 0.77, dot(actor.rgb, vec3(0.23, 0.65, 0.12)));
			float opacity = actor.a * window_actor;
			actor_density = opacity;
			glass = mix(glass, mix(glass * 0.10, vec3(0.28, 0.30, 0.35), eye_and_face * 0.74), opacity);
		}
	}
	glass *= (0.83 + 0.27*seed + 0.055*grain) * lead;
	vec3 lit = mix(glass,vec3(dot(glass,vec3(0.6,0.8,0.4)),0.08,0.04),smoothstep(.48,.96,1.0-tint.g));
	ALBEDO = mix(vec3(.038,.041,.045) * (.78+.22*metals.r),glass * 0.38,lead);
	float brightness = (window_finish == 1.0 || window_finish == 3.0) ? 0.52 : (window_finish == 2.0 ? 0.97 : 0.86);
	EMISSION = lit * mix(0.54,1.63,seed) * tint.rgb * radiance * lead * brightness;
	// Real geometry is visible through the panes. At a grazing angle the
	// thicker optical path hides more of the view. Only the face crop
	// becomes less transparent during the story beat, not the whole pane.
	float glass_gate = smoothstep(0.16, 0.95, lead);
	float view_angle = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float clear_fraction = mix(0.35, 0.46, seed) * mix(0.52, 1.0, smoothstep(0.04, 0.72, view_angle));
	clear_fraction *= mix(1.0, 0.73, smoothstep(0.16, 0.86, tint.r - tint.g));
	clear_fraction *= mix(1.0, 0.24, actor_density);
	// Lead casts a shadow; the panes transmit rather than blocking the window.
	ALPHA = IN_SHADOW_PASS ? (1.0 - glass_gate) : (1.0 - glass_gate * clear_fraction);
	// Lead is dark oxidised metal; the panes are dielectric. No screen
	// reflection pass, new lights or additional draw calls on Low.
	ROUGHNESS = mix(.55 + .22*metals.g, clamp(.30+.11*seed+.018*flow,.27,.46), glass_gate);
	METALLIC = (1.0-glass_gate)*.40;
	SPECULAR = mix(.34,.38,glass_gate);
}
