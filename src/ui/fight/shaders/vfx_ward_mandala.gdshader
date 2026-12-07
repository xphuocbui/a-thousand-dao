shader_type canvas_item;

// Option B Sleek Rectangular Portrait Ward Barrier Frame (design/ux/fight-screen.md §2d).
// Wraps symmetrically around PortraitAnchorA / PortraitAnchorB (grow 14 px @1080p, 10 px @720p):
// - STRICT 0% interior coverage inside the portrait face rect (clean inner cutout at d <= 0).
// - Crisp luminous inner border hugging the antique-brass portrait rim + soft outward aura glow
//   + flowing directional qi wisps along the rectangular perimeter (static under reduced_motion)
//   + carved glowing Daoist corner talisman accents at all 4 corners.
// - Low-shield (ratio <= 0.30, crack_amount > 0): unmistakable glowing amber/gold diagonal
//   fracture cracks cutting across the rectangular barrier edges + perimeter stress notches.
// - Colourblind mode (colourblind_dashed > 0.5): distinct double-dashed geometric perimeter.
// - Absorb pulse (absorb_pulse > 0): crisp luminous ripple flash around the rectangular frame.
// - Shatter (shatter_progress > 0): perimeter segments breaking cleanly outward.

uniform float angle_rad = 0.0;
uniform vec4 tint_color : source_color = vec4(0.478, 0.722, 0.847, 1.0);
uniform float opacity : hint_range(0.0, 1.0) = 0.94;
uniform float absorb_pulse : hint_range(0.0, 1.0) = 0.0;
uniform float crack_amount : hint_range(0.0, 1.0) = 0.0;
uniform float shatter_progress : hint_range(0.0, 1.0) = 0.0;
uniform float colourblind_dashed : hint_range(0.0, 1.0) = 0.0;
uniform vec2 frame_size = vec2(228.0, 278.0);
uniform float border_grow_px = 14.0;
uniform float reduced_motion : hint_range(0.0, 1.0) = 0.0;

const float TWO_PI = 6.28318530718;

float sq(float x) {
	return x * x;
}

float hash11(float x) {
	return fract(sin(x * 127.1 + 311.7) * 43758.5453123);
}

float sd_round_box(vec2 p, vec2 b, float r) {
	vec2 q = abs(p) - b + vec2(r);
	return min(max(q.x, q.y), 0.0) + length(max(q, vec2(0.0))) - r;
}

// Continuous clockwise arc-length coordinate (in pixels) along the rectangular portrait perimeter.
float rect_perimeter_pos(vec2 p, vec2 half_b, out float total_perim) {
	float w = half_b.x * 2.0;
	float h = half_b.y * 2.0;
	total_perim = 2.0 * (w + h);
	vec2 n = p / max(half_b, vec2(1.0));
	if (-n.y >= abs(n.x)) {
		// Top edge: left -> right
		return clamp(p.x + half_b.x, 0.0, w);
	} else if (n.x >= abs(n.y)) {
		// Right edge: top -> bottom
		return w + clamp(p.y + half_b.y, 0.0, h);
	} else if (n.y >= abs(n.x)) {
		// Bottom edge: right -> left
		return w + h + clamp(half_b.x - p.x, 0.0, w);
	} else {
		// Left edge: bottom -> top
		return 2.0 * w + h + clamp(half_b.y - p.y, 0.0, h);
	}
}

void fragment() {
	vec2 fsz = max(frame_size, vec2(64.0));
	float grow = max(border_grow_px, 6.0);
	vec2 inner_half = max(vec2(16.0), fsz * 0.5 - vec2(grow));
	float corner_r = 4.0;

	// Pixel coordinates centered on the portrait.
	vec2 p_px = (UV - vec2(0.5)) * fsz;

	// Perimeter arc-length coordinate for uniform motion, dashes, cracks, and shatter segments.
	float perim_total = 1.0;
	float perim_s = rect_perimeter_pos(p_px, inner_half, perim_total);
	float perim_u = perim_s / max(perim_total, 1.0);

	// Outward perimeter shatter segmentation when the barrier falls.
	float shatter_fade = 1.0;
	float shatter_gap_cut = 1.0;
	float shatter_seam = 0.0;
	vec2 p_eval = p_px;
	if (shatter_progress > 0.001) {
		float seg_count = 16.0;
		float seg_pos = perim_u * seg_count;
		float seg_id = floor(seg_pos);
		float seg_local = fract(seg_pos);
		float jitter = hash11(seg_id + 3.1);

		// Widening break gap between perimeter segments + glowing fracture rim.
		float edge_d = min(seg_local, 1.0 - seg_local);
		float gap_w = mix(0.03, 0.22, shatter_progress);
		shatter_gap_cut = smoothstep(gap_w * 0.65, gap_w * 1.15, edge_d);
		shatter_seam = smoothstep(gap_w * 0.55, gap_w * 1.15, edge_d)
				* (1.0 - smoothstep(gap_w * 1.15, gap_w * 2.25, edge_d))
				* (1.0 - smoothstep(0.50, 0.96, shatter_progress));

		// Push each segment cleanly outward along the nearest edge normal.
		vec2 n_dir = p_px / max(inner_half, vec2(1.0));
		vec2 out_norm = (abs(n_dir.x) > abs(n_dir.y))
				? vec2(sign(p_px.x), 0.0)
				: vec2(0.0, sign(p_px.y));
		float push_px = shatter_progress * grow * (0.42 + 0.36 * jitter);
		p_eval -= out_norm * push_px;
		shatter_fade = 1.0 - smoothstep(0.48, 1.0, shatter_progress);
	}

	float d_raw = sd_round_box(p_px, inner_half, corner_r);
	float d = sd_round_box(p_eval, inner_half, corner_r);
	float u_band = d / grow;
	float u_raw = d_raw / grow;

	// STRICT 0% interior coverage: completely transparent inside portrait face (d <= -0.35 px).
	float inside_cut = smoothstep(-0.35, 0.65, d_raw) * smoothstep(-0.35, 0.65, d);
	// Smooth outer envelope fading before the rect boundary so no hard quad border ever clips.
	float outer_clip = 1.0 - smoothstep(0.84, 1.0, u_raw);

	// 1. Crisp luminous inner rim hugging the brass portrait frame + delicate outer hairline + soft porcelain aura.
	float core_line = exp(-sq((d - 1.55) / 1.10));
	float outer_hairline = exp(-sq((u_band - 0.42) / 0.090)) * 0.54;
	float aura_t = max(u_band - 0.06, 0.0) / 0.38;
	float aura_glow = exp(-pow(max(aura_t, 0.0001), 1.85)) * 0.36;

	// 2. Flowing directional qi wisps traveling smoothly around the rectangular perimeter.
	float motion_on = 1.0 - step(0.5, reduced_motion);
	float flow = angle_rad * motion_on;
	float s_a = 0.5 + 0.5 * sin(perim_u * TWO_PI * 2.0 - flow * 2.1);
	float wisp_a = s_a * s_a * s_a;
	float s_b = 0.5 + 0.5 * sin(perim_u * TWO_PI * 5.0 + flow * 1.3 + u_band * 3.0);
	float wisp_b = sq(sq(s_b));
	float qi_wisp = (wisp_a * 0.66 + wisp_b * 0.34)
			* exp(-sq((u_band - 0.28) / 0.26)) * 0.56;

	// 3. Subtle glowing corner talisman brackets + corner diamond pips at all 4 corners.
	float arm_dist = max(inner_half.x - abs(p_eval.x), inner_half.y - abs(p_eval.y));
	float arm_len = grow * 1.85;
	float corner_bracket = (1.0 - smoothstep(arm_len * 0.50, arm_len, max(arm_dist, 0.0)))
			* exp(-sq((u_band - 0.30) / 0.14));
	vec2 corner_gem_pt = abs(p_eval) - (inner_half + vec2(grow * 0.33));
	float corner_gem = 1.0 - smoothstep(grow * 0.13, grow * 0.28, abs(corner_gem_pt.x) + abs(corner_gem_pt.y));
	float corner_accent = clamp(corner_bracket * 0.72 + corner_gem * 0.96, 0.0, 1.0);

	// 4. Colourblind geometric redundancy: crisp double-dashed perimeter tracks.
	float cb_mask = 0.0;
	if (colourblind_dashed > 0.5) {
		float dash_period = 18.0;
		float dash_outer = smoothstep(-0.10, 0.10, sin((perim_s / dash_period) * TWO_PI));
		float dash_inner = smoothstep(-0.10, 0.10, sin((perim_s / dash_period) * TWO_PI + 3.14159));
		float track_outer = exp(-sq((u_band - 0.48) / 0.095)) * dash_outer;
		float track_inner = exp(-sq((u_band - 0.15) / 0.085)) * dash_inner;
		cb_mask = clamp(track_outer * 0.95 + track_inner * 0.85, 0.0, 1.0);
		core_line *= mix(0.28, 1.15, dash_inner);
		outer_hairline *= mix(0.15, 1.20, dash_outer);
	}

	float base_frame = clamp(
		core_line * 0.96 + outer_hairline + aura_glow + qi_wisp + corner_accent * 0.82,
		0.0,
		1.0
	);
	base_frame = max(base_frame, cb_mask * colourblind_dashed);
	base_frame *= shatter_gap_cut;

	// 5. Low-shield (ratio <= 0.30, crack_amount > 0): unmistakable dark-void fissures framed by
	//    high-contrast glowing amber/gold diagonal fracture lips + perimeter stress notches.
	float crack_glow = 0.0;
	float crack_hot = 0.0;
	float crack_void = 0.0;
	if (crack_amount > 0.001) {
		// 10 diagonal jagged fissures spaced around the perimeter (skewed diagonally across u_band).
		float crack_count = 10.0;
		float jag = sin(u_band * 22.0 + perim_u * TWO_PI * 3.0) * 0.095;
		float diag_phase = fract(perim_u * crack_count + u_band * 0.44 + jag);
		float crack_dist = abs(diag_phase - 0.5) * 2.0;

		// Primary fissure cut: sharp dark trench splitting the barrier ribbon cleanly apart.
		float fissure_w = mix(0.075, 0.19, crack_amount);
		float fissure_cut = (1.0 - smoothstep(fissure_w * 0.30, fissure_w * 0.82, crack_dist))
				* smoothstep(0.01, 0.10, u_raw) * (1.0 - smoothstep(0.76, 0.94, u_raw));
		base_frame *= (1.0 - fissure_cut * 0.94 * crack_amount);
		crack_void = fissure_cut * crack_amount;

		// Incandescent gold fracture lips hugging both sides of the dark fissure trench (never filling the gap).
		float crack_lip = smoothstep(fissure_w * 0.48, fissure_w * 0.92, crack_dist)
				* (1.0 - smoothstep(fissure_w * 0.92, fissure_w * 1.65, crack_dist))
				* (1.0 - smoothstep(0.78, 0.95, u_raw));
		// Warm blazing amber stress halo extending slightly beyond the hot fracture lips.
		float rim_band = smoothstep(fissure_w * 0.72, fissure_w * 1.30, crack_dist)
				* (1.0 - smoothstep(fissure_w * 1.30, fissure_w * 2.85, crack_dist))
				* (1.0 - smoothstep(0.78, 0.96, u_raw));

		// Secondary diagonal branch spur for unmistakable hand-cracked silhouette.
		float spur_phase = fract(perim_u * crack_count - u_band * 0.38 + 0.18);
		float spur_dist = abs(spur_phase - 0.5) * 2.0;
		float spur_glow = (1.0 - smoothstep(0.02, fissure_w * 1.15, spur_dist))
				* smoothstep(0.20, 0.38, u_raw) * (1.0 - smoothstep(0.74, 0.94, u_raw)) * 0.88;

		// Warning amber aura pulsing gently along the whole strained perimeter.
		float stress_pulse = 0.88 + 0.12 * sin(flow * 4.5 + perim_u * TWO_PI * 4.0) * motion_on;
		crack_glow = clamp((rim_band * 1.45 + spur_glow) * crack_amount * stress_pulse, 0.0, 1.45);
		crack_hot = clamp(crack_lip * crack_amount * 1.35, 0.0, 1.15);
	}

	// 6. Absorb pulse: crisp luminous outward ripple flash around the rectangular barrier frame.
	float pulse_ripple = 0.0;
	if (absorb_pulse > 0.001) {
		float ripple_u = mix(0.06, 0.86, 1.0 - absorb_pulse);
		pulse_ripple = exp(-sq((u_raw - ripple_u) / 0.14)) * absorb_pulse;
	}

	// Color composition: restrained mineral porcelain/jade/brass barrier + warm ivory filament + amber/gold fractures.
	vec3 core_ivory = vec3(0.957, 0.918, 0.824);
	vec3 stress_amber = vec3(0.920, 0.520, 0.145);
	vec3 fracture_gold = vec3(0.975, 0.840, 0.430);

	float hot_fil = clamp(core_line * 0.62 + corner_gem * 0.68 + qi_wisp * 0.30, 0.0, 1.0);
	vec3 rgb = mix(tint_color.rgb * 0.94, core_ivory, hot_fil * 0.48);

	if (crack_amount > 0.001) {
		// High-contrast warm amber-gold shift on low-shield barrier + incandescent lips around dark fracture voids.
		vec3 charred_ink = vec3(0.08, 0.038, 0.018);
		rgb = mix(rgb, stress_amber * 1.15, clamp(crack_amount * 0.54 + crack_glow * 0.70, 0.0, 0.94));
		rgb = mix(rgb, fracture_gold * 1.24, clamp(crack_hot * 0.88 + crack_glow * 0.26, 0.0, 0.96));
		rgb = mix(rgb, charred_ink, clamp(crack_void * 0.92, 0.0, 0.92));
	}

	rgb = mix(
		rgb,
		core_ivory * 1.14,
		clamp(pulse_ripple * 0.80 + absorb_pulse * 0.38 + shatter_seam * 0.80, 0.0, 0.92)
	);
	rgb *= (1.04 + absorb_pulse * 0.32 + shatter_seam * 0.30 + crack_glow * 0.18);

	float alpha = clamp(
		(base_frame * 0.92 + crack_glow * 0.84 + crack_hot * 0.70 + crack_void * 0.85 + pulse_ripple * 0.78 + shatter_seam * 0.62)
		* inside_cut * outer_clip * opacity * shatter_fade,
		0.0,
		0.94
	);
	COLOR = vec4(rgb, alpha * COLOR.a);
}
