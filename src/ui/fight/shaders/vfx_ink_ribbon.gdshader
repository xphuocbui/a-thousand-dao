shader_type canvas_item;
render_mode blend_mix, unshaded;

// Calligraphic Sumi-Ink & Mineral-Pigment Brush Ribbon Shader for FightVfxLayer Line2D strokes.
// Target pipeline: Godot 4.7 CanvasItem (Forward+/Mobile/Compatibility). Complexity: low (analytic noise, 0 extra texture reads).
// Renders a progressively travelling organic calligraphy brushstroke with sharp tapered lead tip,
// dry-brush (feibai) bristle streak evaporation tail, dark sumi-ink outer body, refined mineral
// midtone, and crisp warm-ivory/brass central filament. Strictly blend_mix (never neon additive).

group_uniforms StrokeTimeline;
uniform float head_t : hint_range(0.0, 1.35) = 0.85;
uniform float tail_t : hint_range(-0.35, 1.0) = 0.0;
uniform float opacity : hint_range(0.0, 1.0) = 0.94;
uniform float reduced_motion : hint_range(0.0, 1.0) = 0.0;

group_uniforms InkPigment;
uniform vec4 ink_color : source_color = vec4(0.145, 0.098, 0.082, 1.0);
uniform vec4 mid_color : source_color = vec4(0.812, 0.365, 0.231, 1.0);
uniform vec4 core_color : source_color = vec4(0.957, 0.898, 0.753, 1.0);
uniform float bristle_seed : hint_range(0.0, 100.0) = 1.0;
uniform float dry_brush : hint_range(0.0, 1.0) = 0.48;

const vec3 SUMI_DEEP = vec3(0.067, 0.047, 0.039);
const float MIN_SPAN = 0.004;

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

void fragment() {
	float u_x = UV.x;
	float u_y = UV.y;
	float dist_center = abs(u_y - 0.5) * 2.0;

	// Progressive travel coordinate within [tail_t, head_t].
	float span = max(head_t - tail_t, MIN_SPAN);
	float local_t = (u_x - tail_t) / span;

	// Calligraphic head cutoff (crisp brush tip) and feathered tail envelope.
	float head_mask = 1.0 - smoothstep(0.92, 1.02, local_t);
	float tail_mask = smoothstep(-0.04, 0.24, local_t);
	float global_cap = smoothstep(0.0, 0.04, u_x) * (1.0 - smoothstep(0.95, 1.0, u_x));
	float travel_env = head_mask * tail_mask * global_cap;

	// Organic tapered brush profile: pointed lead tip, confident calligraphic belly, fine trailing whip.
	float tip_taper = pow(clamp(1.0 - max(local_t - 0.72, 0.0) / 0.28, 0.0, 1.0), 0.58);
	float tail_taper = pow(clamp(local_t / 0.42, 0.0, 1.0), 0.52);
	float width_profile = max(0.06, tip_taper * tail_taper);

	// Bristle hair streaks stretched along the stroke (u_x) and fine across width (u_y).
	float seed_off = bristle_seed * 13.73;
	float streak_fine = value_noise(vec2(u_x * 4.5 + seed_off, u_y * 26.0 + seed_off * 0.5));
	float streak_broad = value_noise(vec2(u_x * 2.4 - seed_off * 0.3, u_y * 11.0 + seed_off));
	float bristles = streak_fine * 0.62 + streak_broad * 0.38;

	// Subtle ink-edge hand wobble along the silhouette without jitter under reduced_motion.
	float edge_wobble = (streak_broad - 0.5) * 0.14 * mix(1.0, 0.35, step(0.5, reduced_motion));
	float eff_half_w = clamp(width_profile + edge_wobble, 0.04, 1.0);
	float body_mask = 1.0 - smoothstep(eff_half_w * 0.58, eff_half_w, dist_center);

	// Dry-brush (feibai) evaporation breaks the trailing tail & outer fringe into fine hair fibers.
	float tail_dryness = (1.0 - smoothstep(0.08, 0.62, local_t)) * (0.45 + 0.55 * dry_brush);
	float edge_dryness = smoothstep(eff_half_w * 0.42, eff_half_w * 0.96, dist_center) * (0.35 + 0.65 * dry_brush);
	float dry_thresh = clamp(tail_dryness * 0.72 + edge_dryness * 0.52, 0.0, 0.88);
	float dry_keep = smoothstep(dry_thresh - 0.16, dry_thresh + 0.14, bristles);

	// Three-layer painterly Song-Ming ink shading driven by the art's 3-stop painted palette:
	// 1) Deep sumi-mineral outer edge (`ink_color` grounded by deep sumi),
	// 2) True visual signature pigment belly (`mid_color`),
	// 3) Luminous highlight filament along the central spine (`core_color`).
	float pigment_band = 1.0 - smoothstep(eff_half_w * 0.16, eff_half_w * 0.78, dist_center);
	float core_filament = (1.0 - smoothstep(0.0, eff_half_w * 0.34, dist_center))
			* smoothstep(0.18, 0.78, local_t) * (1.0 - smoothstep(0.92, 1.01, local_t));

	vec3 sumi_outer = mix(SUMI_DEEP, ink_color.rgb, 0.74);
	vec3 mineral_mid = mix(mid_color.rgb * 0.94, core_color.rgb, 0.12);
	vec3 rgb = mix(sumi_outer, mineral_mid, clamp(pigment_band * (0.74 + 0.26 * bristles), 0.0, 1.0));
	rgb = mix(rgb, core_color.rgb, clamp(core_filament * 0.88, 0.0, 0.92));

	float alpha = clamp(body_mask * dry_keep * travel_env * opacity, 0.0, 1.0);
	COLOR = vec4(rgb, alpha * COLOR.a);
}
