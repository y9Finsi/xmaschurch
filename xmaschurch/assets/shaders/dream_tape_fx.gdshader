shader_type canvas_item;
render_mode unshaded;

// Original Godot tape effect. SamGrady's VHS demo and odditica's bktGlitch
// are visual references; neither engine-specific implementation is bundled.
uniform sampler2D scene_texture : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform float phase = 0.0;
uniform float tape_phase = 0.0;
uniform float amount : hint_range(0.0, 1.0) = 0.0;
uniform float tape_amount : hint_range(0.0, 1.0) = 0.0;
uniform float burst : hint_range(0.0, 1.0) = 0.0;

float hash_seed(vec2 v) {
	vec3 b = fract(vec3(v.xyx) * .1031);
	b += dot(b, b.yxz + 17.17);
	return fract((b.x + b.y) * b.z);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 inset = SCREEN_PIXEL_SIZE * 1.1;
	if (amount > .001) {
		// Existing authored wake sway, unchanged in timing and amplitude.
		vec2 pivot = vec2(.5,.51) + vec2(sin(phase*.97)*.020,cos(phase*.82)*.013)*amount;
		vec2 p = SCREEN_UV - pivot;
		float r = dot(p*vec2(1.06,.94), p);
		float edge = smoothstep(.027,.40,r);
		float swell = amount * (.108+.025*sin(phase*1.45)) * edge;
		float roll = amount * (.012+.045*edge) * sin(phase*1.20);
		mat2 rotation = mat2(vec2(cos(roll), sin(roll)), vec2(-sin(roll), cos(roll)));
		uv = rotation * (p * (1.0 + r * swell - amount * .043)) + pivot;
		uv += amount * vec2(sin(phase * 0.9) * 0.005, sin(phase * 1.38) * 0.004);
	}
	float rail = smoothstep(.28,.65,length((SCREEN_UV-.5)*vec2(1.2,1.0)));
	// Overscan keeps the barrel curve and head switching inside the image.
	float tape = smoothstep(.0,.55,tape_amount);
	vec2 lens = uv - .5;
	uv = .5 + lens * (1.0 + tape*(.089*dot(lens,lens)-.049));
	float field = floor(tape_phase*24.);
	float line = floor(uv.y*420.);
	float jitter = hash_seed(vec2(floor(line/3.),field))-.5;
	float switching = smoothstep(.955,.995,uv.y);
	uv.x += tape*(.00054 + .0036*switching)*jitter;
	float cue = burst * burst;
	float slow = sin(SCREEN_UV.y*19.0 + tape_phase*2.1);
	// A soft tracking slip crosses the tape occasionally. This is a spatial
	// offset, not a flash or a persistent scanline grid.
	float travel = fract(tape_phase * .19 + .67);
	float beat = smoothstep(.60,.78,sin(tape_phase * 1.73));
	float tracking = (1.0-smoothstep(.012,.044,abs(SCREEN_UV.y-travel))) * beat;
	float tear = 0.0;
	if (burst > .001) {
		float band_a = 1.0 - smoothstep(.033,.062,abs(SCREEN_UV.y - (.32 - .13*burst)));
		float band_b = 1.0 - smoothstep(.022,.043,abs(SCREEN_UV.y - (.63 + .14*burst)));
		tear = cue * (band_a*.019 - band_b*.013);
	}
	uv.x += (rail * slow * .0022 + tracking * .006) * tape_amount + tear;
	uv = clamp(uv,inset,1.0-inset);
	vec3 image = textureLod(scene_texture,uv,0.).rgb;
	// Delayed low-bandwidth chroma with a sharp luminance channel.
	vec2 lag = vec2(.0021 + .0006*jitter,0.);
	vec3 chroma = textureLod(scene_texture,uv-lag,1.45).rgb;
	chroma = mix(chroma,textureLod(scene_texture,uv+lag*.55,1.).rgb,.29);
	vec3 diff = chroma-image;
	image += .56*tape*(diff-vec3(dot(diff,vec3(.299,.587,.114))));
	float color_split = rail * tape * .0024 + cue * (.0028 + abs(tear)*.39);
	vec3 edges = image;
	edges.r = texture(scene_texture, clamp(uv+vec2(color_split,0.0),inset,1.0-inset)).r;
	edges.b = texture(scene_texture, clamp(uv-vec2(color_split,0.0),inset,1.0-inset)).b;
	image = mix(image, edges, clamp(.42*tape_amount + .83*burst, 0.0, 1.0));
	float mid = dot(image,vec3(.2126,.7152,.0722));
	// The tape response rolls off the highlights while keeping the toe open.
	float stock = smoothstep(0.,.46,tape_amount);
	vec3 blur = textureLod(scene_texture,uv,2.3).rgb;
	vec3 bleed = textureLod(scene_texture,uv,4.1).rgb;
	float y = dot(blur,vec3(.2126,.7152,.0722));
	float shadows = 1.-smoothstep(.08,.54,mid);
	vec3 graded = mix(vec3(mid),image,.88);
	graded *= mix(vec3(1.07,1.01,.91),vec3(.80,.89,.97),shadows);
	graded += vec3(.006,.012,.018)*shadows*smoothstep(.0,.11,mid);
	graded += (blur-image)*(.06+.14*rail);
	graded += max(vec3(0.),blur-.37)*vec3(.26,.17,.09);
	graded += bleed*smoothstep(.23,.65,y)*.11;
	// Aperture-weighted disk, concentrated at the edges of the lens.
	if (rail > .01 && stock > .01) {
		vec3 disk = blur;
		float sum = 1.;
		vec2 step_uv = SCREEN_PIXEL_SIZE * (.006 / SCREEN_PIXEL_SIZE.y);
		for (int i = 0; i < 10; i++) {
			float a = float(i)*2.399963;
			vec2 tap = vec2(cos(a),sin(a))*sqrt((float(i)+.5)*.1);
			vec3 c = textureLod(scene_texture,uv+tap*step_uv*rail,1.25).rgb;
			float w = 1.+6.*smoothstep(.42,.88,max(c.r,max(c.g,c.b)));
			disk += c*w;
			sum += w;
		}
		graded = mix(graded,disk/sum,.42*rail);
	}
	graded *= 1. - .36*rail;
	graded *= 1. - .095*smoothstep(.04,.33,mid)*(1.-smoothstep(.60,.92,mid));
	image = mix(image,graded,stock);
	float grain = hash_seed(floor(FRAGCOORD.xy*.83) + vec2(floor(tape_phase*12.0),31.4))-.5;
	image += grain * (.045*tape_amount+.012*burst) * smoothstep(.035,.28,mid) * (1.0-smoothstep(.63,.95,mid));
	float dropout = smoothstep(.993,1.,hash_seed(vec2(line,field)));
	float streak = 1.-smoothstep(.0,.065,abs(uv.x-hash_seed(vec2(field,line))));
	image += tape*smoothstep(.014,.13,mid)*(.009*jitter+.038*switching*grain+.11*dropout*streak);
	COLOR = vec4(clamp(image,0.0,1.0),1.0);
}
