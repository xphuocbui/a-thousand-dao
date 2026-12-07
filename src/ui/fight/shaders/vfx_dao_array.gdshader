shader_type canvas_item;
render_mode blend_add, unshaded;

// Procedural Spinning Daoist Casting Formation Array (Trận Pháp) Shader.
// Target pipeline: Godot 4.7 CanvasItem (Forward+/Mobile/Compatibility).
// Complexity: low-medium (analytic polar geometry + double-square octagram SDF;
// 0 loops, 0 texture reads, 0 dynamic branches).
// Renders two counter-rotating ornate concentric luminous rings (r ~ 0.64 outer, r ~ 0.42 inner),
// eight abstract geometric trigram dash-bar groups around the outer halo band (analytic atan
// segmentation, ZERO readable characters), an inscribed rotating 8-point Daoist star /
// double-square octagon inside the inner ring, subtle pulsing directional qi flare spokes,
// smooth progress bloom-in / spin / dissolve-out, strict radial edge fade so zero quad border
// ever appears, and reduced_motion freeze + 0.62x calm luminance.

group_uniforms DaoArrayTimeline;
uniform float progress : hint_range(0.0, 1.0) = 0.35;
uniform float opacity : hint_range(0.0, 1.0) = 0.92;
uniform float spin_speed : hint_range(-4.0, 4.0) = 1.0;
uniform float seed : hint_range(0.0, 100.0) = 1.0;
uniform float reduced_motion : hint_range(0.0, 1.0) = 0.0;

group_uniforms DaoArrayPalette;
uniform vec4 primary_color : source_color = vec4(0.84, 0.65, 0.30, 1.0);
uniform vec4 core_color : source_color = vec4(0.99, 0.94, 0.80, 1.0);

const float TWO_PI = 6.28318530718;
const float INV_SQRT2 = 0.70710678118;
const float REDUCED_BRIGHTNESS = 0.62;

float sq(float x) {
	return x * x;
}

vec2 rot2d(vec2 v, float a) {
	float c = cos(a);
	float s = sin(a);
	return vec2(v.x * c - v.y * s, v.x * s + v.y * c);
}

void fragment() {
	float reduced = step(0.5, reduced_motion);

	// Unscaled centered coordinates for strict outer quad radial edge guard.
	vec2 p_raw = (UV - vec2(0.5)) * 2.0;
	float r_raw = length(p_raw);
	float edge_fade = 1.0 - smoothstep(0.82, 0.98, r_raw);

	// Progress envelope: 0.0..0.18 bloom-in expansion + ignition, 0.18..0.76 energetic spin, 0.76..1.0 dissolve-out.
	float bloom_in = smoothstep(0.0, 0.18, progress);
	float bloom_ease = 1.0 - pow(1.0 - bloom_in, 2.4);
	float dissolve_out = 1.0 - smoothstep(0.76, 1.0, progress);
	float env = smoothstep(0.0, 0.10, progress) * dissolve_out;
	float ignite_surge = exp(-sq((progress - 0.16) / 0.10)) * 0.42 * (1.0 - reduced);

	// Gentle scale bloom during ignition (held calm at 0.98 under reduced_motion).
	float scale_anim = mix(mix(0.48, 1.0, bloom_ease) * mix(1.0, 1.05, smoothstep(0.76, 1.0, progress)), 0.98, reduced);
	vec2 p = p_raw / max(scale_anim, 0.01);
	float r = length(p);
	float ang = atan(p.y, p.x);

	// Counter-rotating angular clocks (strictly frozen under reduced_motion).
	float spin_clock = mix((progress * 3.2 + TIME * 1.15) * spin_speed, 0.0, reduced);
	float ang_cw = ang + spin_clock + seed * 0.37;
	float ang_ccw = ang - spin_clock * 1.35 + seed * 0.71;

	// 1. Two counter-rotating ornate concentric luminous rings (outer r ~ 0.64, inner r ~ 0.42).
	float outer_ring = exp(-sq((r - 0.64) / 0.022));
	float outer_core = exp(-sq((r - 0.64) / 0.0085));
	float outer_rim_hi = exp(-sq((r - 0.595) / 0.010)) * (0.48 + 0.52 * cos(ang_cw * 16.0));
	float outer_rim_lo = exp(-sq((r - 0.805) / 0.012)) * (0.44 + 0.56 * cos(ang_cw * 8.0));

	float inner_ring = exp(-sq((r - 0.42) / 0.020));
	float inner_core = exp(-sq((r - 0.42) / 0.0080));
	float inner_scallop = exp(-sq((r - 0.365) / 0.010)) * (0.45 + 0.55 * cos(ang_ccw * 12.0));

	float ring_body = outer_ring * 1.05 + inner_ring * 0.98 + outer_rim_hi * 0.46 + outer_rim_lo * 0.42 + inner_scallop * 0.40;
	float ring_core = outer_core * 1.12 + inner_core * 1.04;

	// 2. Eight evenly spaced abstract geometric trigram/rune dash bars around the outer halo band (r ~ 0.68..0.78).
	float oct_phase = fract((ang_cw / TWO_PI) * 8.0);
	float oct_idx = floor(mod((ang_cw / TWO_PI) * 8.0 + 8.0, 8.0));
	float oct_d = abs(oct_phase - 0.5) * 2.0;
	float bar_ang_mask = 1.0 - smoothstep(0.56, 0.72, oct_d);
	float center_gap = smoothstep(0.09, 0.21, oct_d);

	// Analytic solid/broken geometric dash patterns per octant (pure geometric dashes, zero text).
	float b1_broken = step(0.0, sin(oct_idx * 1.5707963 + 0.35));
	float b2_broken = step(0.0, cos(oct_idx * 2.3561945 + 0.75));
	float b3_broken = step(0.0, sin(oct_idx * 3.1415926 + 1.15));

	float bar_inner = exp(-sq((r - 0.688) / 0.0105)) * mix(1.0, center_gap, b1_broken);
	float bar_mid = exp(-sq((r - 0.732) / 0.0105)) * mix(1.0, center_gap, b2_broken);
	float bar_outer = exp(-sq((r - 0.776) / 0.0105)) * mix(1.0, center_gap, b3_broken);
	float divider_pip = exp(-sq((r - 0.732) / 0.016)) * smoothstep(0.84, 0.95, oct_d) * 0.72;
	float trigram_band = (bar_inner + bar_mid + bar_outer) * bar_ang_mask + divider_pip;

	// 3. Inscribed rotating 8-point Daoist star / double-square octagon geometry inside the inner ring (r <= 0.42).
	vec2 q1 = rot2d(p, -spin_clock * 1.35 + seed * 0.71);
	vec2 q2 = vec2(q1.x - q1.y, q1.x + q1.y) * INV_SQRT2;
	float sq1_d = max(abs(q1.x), abs(q1.y));
	float sq2_d = max(abs(q2.x), abs(q2.y));
	float star_half = 0.294;
	float star_line1 = exp(-sq((sq1_d - star_half) / 0.013)) * (1.0 - smoothstep(0.425, 0.445, r));
	float star_line2 = exp(-sq((sq2_d - star_half) / 0.013)) * (1.0 - smoothstep(0.425, 0.445, r));
	float star_core1 = exp(-sq((sq1_d - star_half) / 0.0055)) * (1.0 - smoothstep(0.425, 0.445, r));
	float star_core2 = exp(-sq((sq2_d - star_half) / 0.0055)) * (1.0 - smoothstep(0.425, 0.445, r));
	float oct_inner = exp(-sq((max(sq1_d, sq2_d) - 0.205) / 0.011)) * 0.58;
	float star_body = clamp(star_line1 + star_line2 + oct_inner, 0.0, 1.4);
	float star_core = clamp(star_core1 + star_core2, 0.0, 1.3);

	// 4. Subtle pulsing directional qi flare spokes radiating softly from center + jewel core.
	float pulse = mix(0.80 + 0.20 * sin(TIME * 6.2 + progress * 9.0 + seed), 0.86, reduced);
	float spokes_major = pow(0.5 + 0.5 * cos(ang_cw * 8.0), 8.0) * smoothstep(0.05, 0.22, r) * (1.0 - smoothstep(0.46, 0.84, r));
	float spokes_minor = pow(0.5 + 0.5 * cos(ang_ccw * 8.0 + 0.3927), 10.0) * smoothstep(0.08, 0.26, r) * (1.0 - smoothstep(0.42, 0.72, r)) * 0.55;
	float qi_spokes = (spokes_major + spokes_minor) * 0.48 * pulse;
	float center_jewel = exp(-sq(r / 0.095)) * (0.68 + 0.32 * pulse);
	float radial_bed = exp(-sq(r / 0.56)) * 0.22;

	// Compose luminous additive Daoist formation pigment + incandescent antique-gold core.
	vec3 mid_glow = primary_color.rgb * (ring_body + trigram_band * 0.94 + star_body * 0.90 + qi_spokes + radial_bed);
	vec3 hot_glow = core_color.rgb * (ring_core + trigram_band * 0.52 + star_core * 0.86 + center_jewel * 0.78 + ignite_surge * (ring_core + star_core + center_jewel));

	float calm_mult = mix(1.0, REDUCED_BRIGHTNESS, reduced);
	vec3 final_rgb = (mid_glow + hot_glow) * env * calm_mult * edge_fade;
	float final_a = clamp(opacity * env * edge_fade, 0.0, 1.0);
	COLOR = vec4(final_rgb * final_a, final_a * COLOR.a);
}
