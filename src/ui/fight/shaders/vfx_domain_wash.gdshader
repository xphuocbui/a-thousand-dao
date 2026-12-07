shader_type canvas_item;
render_mode blend_mix, unshaded;

// Tier-3 full Duel-Scroll HD panoramic (1376x512) Domain Takeover wash on DomainBackdropLayer (z=1).
// Target pipeline: Godot 4.7 CanvasItem (Forward+/Mobile/Compatibility). Complexity: low (1 texture read + 2-octave FBM dissolve).
// Preserves panoramic aspect ratio across 1080p/720p/Diagram:Off while revealing and receding via
// an organic watercolor ink-bleed wash dissolve (calm smooth fade under reduced_motion), graded in
// deep rosewood ink shadows, painterly mineral midtones, warm parchment crests, and antique-brass edges.

group_uniforms DomainTimeline;
uniform float progress : hint_range(0.0, 1.0) = 0.5;
uniform float dim_strength : hint_range(0.0, 1.0) = 0.68;
uniform float reduced_motion : hint_range(0.0, 1.0) = 0.0;

group_uniforms DomainPalette;
uniform vec4 tint_color : source_color = vec4(0.608, 0.494, 0.769, 1.0);
uniform vec4 secondary_color : source_color = vec4(0.788, 0.635, 0.353, 1.0);

group_uniforms PanoramicProjection;
uniform float rect_aspect : hint_range(0.5, 8.0) = 4.0;
uniform float tex_aspect : hint_range(0.5, 6.0) = 2.6875;

const vec3 ROSEWOOD_INK = vec3(0.051, 0.031, 0.024);
const vec3 PARCHMENT_CREST = vec3(0.929, 0.886, 0.800);

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash12(i);
	float b = hash12(i + vec2(1.0, 0.0));
	float c = hash12(i + vec2(0.0, 1.0));
	float d = hash12(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm2(vec2 p) {
	float v = 0.0;
	v += 0.62 * value_noise(p);
	v += 0.38 * value_noise(p * 2.13 + vec2(4.7, 2.9));
	return v;
}

void fragment() {
	vec2 uv = UV;
	float reduced = step(0.5, reduced_motion);
	float motion_on = 1.0 - reduced;

	// Aspect-preserving panoramic projection: keeps celestial discs, peaks, and vortices true-to-proportion.
	float ratio = max(rect_aspect, 0.5) / max(tex_aspect, 0.5);
	float crop_y = clamp(1.0 / min(ratio, 1.18), 0.84, 1.0);
	float span_x = clamp((1.0 / max(ratio, 0.5)) / crop_y * 1.12, 0.78, 1.0);

	vec2 flow_uv;
	flow_uv.x = (uv.x - 0.5) / span_x + 0.5 + (progress - 0.5) * 0.022 * motion_on;
	flow_uv.y = (uv.y - 0.5) * crop_y + 0.5 + sin(uv.x * 6.2831853 + progress * 3.1) * 0.005 * motion_on;

	// Seamless edge feathering outside the panoramic mask (zero edge clamp seam).
	float in_x = smoothstep(0.0, 0.035, flow_uv.x) * (1.0 - smoothstep(0.965, 1.0, flow_uv.x));
	float in_y = smoothstep(0.0, 0.025, flow_uv.y) * (1.0 - smoothstep(0.975, 1.0, flow_uv.y));
	float bounds = in_x * in_y;

	vec4 tex = texture(TEXTURE, clamp(flow_uv, vec2(0.0), vec2(1.0)));
	float raw_mask = dot(tex.rgb, vec3(0.299, 0.587, 0.114)) * tex.a * bounds;
	float mask = smoothstep(0.03, 0.95, raw_mask);

	// Organic ink-bleed / watercolor wash dissolve on enter (0..0.22) and exit (0.76..1.0).
	// Falls back cleanly to a calm uniform fade when reduced_motion is active.
	float wash_noise = fbm2(vec2(uv.x * rect_aspect * 1.85, uv.y * 3.6));
	float radial_bias = length((uv - vec2(0.5)) * vec2(1.0, 1.25)) * 0.34;
	float bleed_field = clamp(wash_noise * 0.68 + radial_bias, 0.0, 1.0);

	float enter_t = clamp(progress / 0.22, 0.0, 1.0);
	float exit_t = clamp((1.0 - progress) / 0.24, 0.0, 1.0);
	float enter_bleed = smoothstep(bleed_field - 0.18, bleed_field + 0.12, enter_t * 1.18);
	float exit_bleed = smoothstep(bleed_field - 0.18, bleed_field + 0.12, exit_t * 1.18);
	float calm_env = smoothstep(0.0, 0.22, progress) * (1.0 - smoothstep(0.76, 1.0, progress));
	float env = mix(enter_bleed * exit_bleed, calm_env, reduced);

	// Subtle ink-wet tide edge along the advancing watercolor front during enter/exit.
	float front_ring = (1.0 - smoothstep(0.18, 0.94, enter_bleed)) * smoothstep(0.02, 0.22, enter_bleed) * (1.0 - step(0.24, progress))
			+ (1.0 - smoothstep(0.18, 0.94, exit_bleed)) * smoothstep(0.02, 0.22, exit_bleed) * step(0.74, progress);
	front_ring *= motion_on;

	// Center clash-stage clarity lift so ink painting breathes behind the combatants.
	vec2 centered = (uv - vec2(0.5)) * vec2(1.08, 1.26);
	float center_glow = 1.0 - smoothstep(0.16, 0.96, length(centered));

	// Restrained antique-brass scroll-edge framing along top & bottom scroll borders.
	float edge_y = min(uv.y, 1.0 - uv.y);
	float edge_x = min(uv.x, 1.0 - uv.x);
	float brass_rule = (1.0 - smoothstep(0.0, 0.012, edge_y)) * 0.82;
	float edge_vignette = (1.0 - smoothstep(0.0, 0.048, edge_y)) * 0.55
			+ (1.0 - smoothstep(0.0, 0.026, edge_x)) * 0.34;
	edge_vignette = clamp(edge_vignette, 0.0, 1.0);

	// Painterly mineral color grading: softly temper excessive chroma into Song-Ming pigment tones.
	float tint_luma = dot(tint_color.rgb, vec3(0.299, 0.587, 0.114));
	vec3 mineral_tint = mix(vec3(tint_luma), tint_color.rgb, 0.80);
	vec3 domain_col = mix(mineral_tint, secondary_color.rgb, smoothstep(0.46, 0.88, mask) * 0.65);
	domain_col = mix(domain_col, PARCHMENT_CREST, smoothstep(0.76, 0.98, mask) * 0.36);

	vec3 wash_col = mix(ROSEWOOD_INK, domain_col * (0.76 + 0.28 * center_glow), clamp(mask * 0.84, 0.0, 0.88));
	wash_col = mix(wash_col, secondary_color.rgb * 0.96, clamp(edge_vignette * 0.30 + brass_rule * 0.55, 0.0, 0.72));
	wash_col = mix(wash_col, ROSEWOOD_INK * 0.7 + secondary_color.rgb * 0.28, clamp(front_ring * 0.38, 0.0, 0.38));

	float alpha = clamp((dim_strength + mask * 0.24 + brass_rule * 0.14) * env, 0.0, 0.92);
	COLOR = vec4(wash_col, alpha * COLOR.a);
}
