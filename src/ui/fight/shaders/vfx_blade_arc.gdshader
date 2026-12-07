shader_type canvas_item;
render_mode blend_mix, unshaded;

// Wide Animated Painterly Crescent Steel-Qi Blade Slash Shader (Prototype A — FightVfxLayer).
// Target pipeline: Godot 4.7 CanvasItem (Forward+/Mobile/Compatibility).
// Complexity: low (polar crescent SDF + angular FBM speed-lines, 0 texture reads, 0 loops).
// Draws a dramatic ~160-degree razor-tapered crescent blade arc sweeping smoothly across theta
// with deep sumi-steel outer shadow, streaked mineral-pigment motion body, incandescent cutting
// edge filament, and dry-brush tail erosion. Strictly blend_mix.

group_uniforms SlashTimeline;
uniform float progress : hint_range(0.0, 1.0) = 0.42;
uniform float opacity : hint_range(0.0, 1.0) = 0.96;
uniform float flip_dir : hint_range(-1.0, 1.0) = 1.0;
uniform float reduced_motion : hint_range(0.0, 1.0) = 0.0;

group_uniforms SlashPalette;
uniform vec4 ink_color : source_color = vec4(0.11, 0.14, 0.18, 1.0);
uniform vec4 mid_color : source_color = vec4(0.50, 0.58, 0.68, 1.0);
uniform vec4 core_color : source_color = vec4(0.95, 0.97, 1.0, 1.0);
uniform float arc_width : hint_range(0.12, 0.48) = 0.30;
uniform float seed : hint_range(0.0, 100.0) = 1.0;
uniform float energy_boost : hint_range(0.75, 2.2) = 1.0;

const float HALF_ARC_RAD = 1.42; // ~163 degree crescent sweep centered around angle 0.0
const float OUTER_RADIUS = 0.86;
const vec3 SUMI_STEEL = vec3(0.06, 0.075, 0.095);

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
	return 0.62 * value_noise(p) + 0.38 * value_noise(p * 2.15 + vec2(3.1, 6.4));
}

void fragment() {
	vec2 p = (UV - vec2(0.5)) * 2.0;
	float r = length(p);
	float raw_ang = atan(p.y, p.x);
	// Flip sweep direction cleanly without branching.
	float dir_s = mix(-1.0, 1.0, step(0.0, flip_dir));
	float ang = raw_ang * dir_s;
	float reduced = step(0.5, reduced_motion);

	// Map polar angle inside [-HALF_ARC_RAD, +HALF_ARC_RAD] -> normalized arc coordinate [0..1].
	float arc_u = (ang + HALF_ARC_RAD) / (2.0 * HALF_ARC_RAD);
	float in_arc_span = smoothstep(-0.02, 0.05, arc_u) * (1.0 - smoothstep(0.95, 1.02, arc_u));

	// Dynamic sweeping head & tail window along arc_u as progress advances.
	float head_e = 1.0 - pow(1.0 - clamp(progress / 0.52, 0.0, 1.0), 3.0);
	float tail_e = clamp((progress - 0.16) / 0.84, 0.0, 1.0);
	tail_e = tail_e * tail_e;
	float head_u = mix(mix(0.08, 1.18, head_e), 1.08, reduced);
	float tail_u = mix(mix(-0.42, 1.04, tail_e), -0.04, reduced);

	float span = max(head_u - tail_u, 0.01);
	float local_u = (arc_u - tail_u) / span;
	float head_mask = 1.0 - smoothstep(0.90, 1.02, local_u);
	float tail_mask = smoothstep(-0.05, 0.28, local_u);
	float sweep_env = in_arc_span * head_mask * tail_mask;

	// Dramatic crescent silhouette: razor-sharp tapered tips, wide sculpted center belly.
	float tip_profile = pow(sin(clamp(arc_u, 0.0, 1.0) * 3.14159265), 0.72);
	float sweep_taper = pow(clamp(local_u / 0.45, 0.0, 1.0), 0.55);
	float local_w = arc_width * tip_profile * mix(1.0, sweep_taper, 0.55 * (1.0 - reduced));

	float r_outer = OUTER_RADIUS - (1.0 - tip_profile) * 0.06;
	float r_inner = max(0.08, r_outer - local_w);

	// Angular FBM motion-streak speed-lines running smoothly along the crescent curve.
	float streak_a = fbm2(vec2(arc_u * 4.2 - progress * 2.4 + seed * 1.1, r * 18.0 + seed * 0.6));
	float streak_b = value_noise(vec2(arc_u * 9.5 - progress * 4.0 + seed * 2.3, r * 30.0));
	float streaks = streak_a * 0.62 + streak_b * 0.38;

	// Sculpted outer cutting edge (razor sharp) and feathery trailing inner edge.
	float outer_edge = 1.0 - smoothstep(r_outer - 0.018, r_outer + 0.016, r);
	float inner_wobble = (streaks - 0.5) * local_w * 0.42;
	float inner_edge = smoothstep(r_inner - 0.03 + inner_wobble, r_inner + local_w * 0.38 + inner_wobble, r);
	float body_mask = outer_edge * inner_edge;

	// Normalized radial position across the crescent blade: 0 = inner wake, 1 = razor cutting edge.
	float rad_t = clamp((r - r_inner) / max(r_outer - r_inner, 0.01), 0.0, 1.0);

	// Trailing ink-wisp erosion as tail sweeps away.
	float tail_dry = (1.0 - smoothstep(0.08, 0.64, local_u)) * 0.78;
	float wake_dry = (1.0 - smoothstep(0.0, 0.55, rad_t)) * 0.45;
	float dry_thresh = clamp(tail_dry + wake_dry, 0.0, 0.88);
	float dry_keep = smoothstep(dry_thresh - 0.16, dry_thresh + 0.14, streaks);

	// 3-layer luminous painterly blade shading:
	// 1) Soft sumi-steel outer shadow wake
	// 2) Brighter shimmering mid_color steel-qi aura body
	// 3) Crisp incandescent white-gold cutting edge along outer crescent curve
	float edge_razor = smoothstep(0.68, 0.92, rad_t) * outer_edge * smoothstep(0.12, 0.58, local_u);
	float inner_shimmer = smoothstep(0.32, 0.84, rad_t) * (0.55 + 0.45 * sin(arc_u * 14.0 - progress * 8.0 + seed)) * (0.65 + 0.35 * streaks);
	float mid_band = smoothstep(0.16, 0.72, rad_t) * (0.74 + 0.26 * streaks);
	float eb = energy_boost;
	float boost_hi = max(0.0, eb - 1.0);
	float outer_aura = (1.0 - smoothstep(r_outer - 0.015, r_outer + 0.068 + boost_hi * 0.032, r))
			* smoothstep(r_inner - 0.04, r_outer, r)
			* tip_profile
			* sweep_env
			* (0.46 * (0.80 + 0.22 * eb));

	vec3 dark_wake = mix(SUMI_STEEL, ink_color.rgb, 0.74);
	vec3 white_gold_edge = mix(core_color.rgb, vec3(1.0, 0.98, 0.90), clamp(0.38 + boost_hi * 0.36, 0.30, 0.78));
	vec3 rgb = mix(dark_wake, mid_color.rgb * ((1.06 + 0.28 * streaks) * (0.84 + 0.16 * eb)), clamp(mid_band, 0.0, 1.0));
	rgb += mid_color.rgb * (inner_shimmer * 0.28 * eb);
	rgb = mix(rgb, white_gold_edge * (1.00 + 0.24 * eb), clamp(edge_razor * (0.90 + 0.12 * eb), 0.0, 1.0));
	rgb += white_gold_edge * (edge_razor * boost_hi * 0.30);

	// Global fade envelope & circular quad guard.
	float fade_in = smoothstep(0.0, 0.06, progress);
	float fade_out = 1.0 - smoothstep(0.76, 1.0, progress);
	float quad_clip = 1.0 - smoothstep(0.89, 0.99, r);

	float alpha = clamp(max(body_mask * dry_keep * sweep_env, outer_aura) * fade_in * fade_out * quad_clip * opacity, 0.0, 1.0);
	COLOR = vec4(rgb, alpha * COLOR.a);
}
