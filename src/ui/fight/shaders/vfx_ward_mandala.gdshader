shader_type canvas_item;

// W1 Forward Hộ Trận Ward Barrier floating in the open Clash Stage ahead of UnitInfoScrim
// (design/ux/fight-screen.md §2d).
// - Displays 100% of the ornate 512x512 HD Bagua/Lotus ring cleanly with a delicate translucent
//   center energy sheen (~0.10 opacity) instead of harsh center clipping.
// - Supports forward-only absorb_pulse ripples, sharp <= 30% amber fracture cracks,
//   dramatic outward radial shatter_progress shards, and colourblind dashed-double-ring geometry.

uniform float angle_rad = 0.0;
uniform vec4 tint_color : source_color = vec4(0.478, 0.722, 0.847, 1.0);
uniform float opacity : hint_range(0.0, 1.0) = 0.92;
uniform float absorb_pulse : hint_range(0.0, 1.0) = 0.0;
uniform float crack_amount : hint_range(0.0, 1.0) = 0.0;
uniform float shatter_progress : hint_range(0.0, 1.0) = 0.0;
uniform float colourblind_dashed : hint_range(0.0, 1.0) = 0.0;

const float TWO_PI = 6.28318530718;
const float PI_VAL = 3.14159265359;

float hash11(float x) {
	return fract(sin(x * 127.1 + 311.7) * 43758.5453123);
}

void fragment() {
	vec2 p = UV - vec2(0.5);
	float r_raw = length(p);
	float theta_raw = atan(p.y, p.x);

	// Outward radial shard breakup & seam flash during ward shatter.
	float shard_fade = 1.0;
	float shatter_seam = 0.0;
	float sector_gap_cut = 1.0;
	vec2 p_eff = p;
	if (shatter_progress > 0.001) {
		float sector_count = 12.0;
		float sector_w = TWO_PI / sector_count;
		float shifted_ang = theta_raw + PI_VAL;
		float sector_id = floor(shifted_ang / sector_w);
		float local_ang = fract(shifted_ang / sector_w);
		float jitter = hash11(sector_id + 1.3);
		float mid_ang = (sector_id + 0.5) * sector_w - PI_VAL;
		vec2 outward = vec2(cos(mid_ang), sin(mid_ang));

		// Widening crisp gap between flying radial shards + glowing fracture edge.
		float edge_dist = min(local_ang, 1.0 - local_ang);
		float gap_w = mix(0.02, 0.14, shatter_progress);
		sector_gap_cut = smoothstep(gap_w * 0.65, gap_w * 1.15, edge_dist);
		shatter_seam = smoothstep(gap_w * 0.55, gap_w * 1.15, edge_dist)
				* (1.0 - smoothstep(gap_w * 1.15, gap_w * 2.1, edge_dist))
				* (1.0 - smoothstep(0.55, 0.95, shatter_progress));

		float push = shatter_progress * (0.14 + 0.13 * jitter);
		p_eff -= outward * push;

		// Dynamic tangential spin per shard.
		float spin = (jitter - 0.5) * shatter_progress * 0.72;
		float cs_s = cos(spin);
		float sn_s = sin(spin);
		p_eff = mat2(vec2(cs_s, -sn_s), vec2(sn_s, cs_s)) * p_eff;
		shard_fade = 1.0 - smoothstep(0.52, 1.0, shatter_progress);
	}

	float r = length(p_eff);
	float theta = atan(p_eff.y, p_eff.x);

	// Rotate UV around center by angle_rad for steady clockwise Daoist mandala motion.
	float cs = cos(angle_rad);
	float sn = sin(angle_rad);
	vec2 rot_p = mat2(vec2(cs, -sn), vec2(sn, cs)) * p_eff;
	vec2 sample_uv = rot_p + vec2(0.5);

	float in_bounds = step(0.0, sample_uv.x) * step(sample_uv.x, 1.0)
			* step(0.0, sample_uv.y) * step(sample_uv.y, 1.0);
	vec4 tex = texture(TEXTURE, clamp(sample_uv, vec2(0.0), vec2(1.0)));
	float tex_lum = dot(tex.rgb, vec3(0.299, 0.587, 0.114)) * tex.a * in_bounds;

	// Outer circular clip without any harsh center cutout — displays 100% of the ornate ring.
	float outer_clip = 1.0 - smoothstep(0.478, 0.50, r);
	float disk_env = 1.0 - smoothstep(0.435, 0.482, r);
	float ornate_ring = clamp(pow(max(tex_lum, 0.0), 0.92) * 1.32, 0.0, 1.0) * outer_clip;

	// Delicate translucent Daoist center energy sheen (~0.08 - 0.12 opacity across hollow core).
	float shimmer = 0.5 + 0.5 * sin(r * 24.0 - angle_rad * 2.0);
	float center_sheen = mix(0.075, 0.135, smoothstep(0.04, 0.40, r)) * disk_env * (0.88 + 0.12 * shimmer);
	center_sheen *= (1.0 - smoothstep(0.0, 0.42, shatter_progress));

	// Subtle outer energy contour + colourblind 16-dash geometric double-ring redundancy.
	float rel_ang = theta - angle_rad;
	float outer_line = exp(-pow((r - 0.464) / 0.009, 2.0));
	float inner_line = exp(-pow((r - 0.255) / 0.007, 2.0));
	if (colourblind_dashed > 0.5) {
		float dash = smoothstep(-0.08, 0.08, sin(rel_ang * 16.0));
		outer_line *= mix(0.15, 1.20, dash);
		inner_line *= 1.15;
	}
	float proc_ring = clamp(outer_line * 0.72 + inner_line * 0.42, 0.0, 1.0);
	float proc_weight = mix(0.16, 0.85, colourblind_dashed);

	float mask = clamp(max(ornate_ring, proc_ring * proc_weight) + center_sheen, 0.0, 1.0);
	mask *= sector_gap_cut;

	// Low-shield (<= 30%) sharp jagged amber fracture cracks radiating across the barrier.
	float amber_edge = 0.0;
	if (crack_amount > 0.001) {
		float jag = sin(r * 34.0 + theta * 2.0) * 0.16 + sin(r * 62.0) * 0.07;
		float crack_wave = abs(sin((theta + 0.42) * 3.0 + jag));
		float crack_w = mix(0.015, 0.16, crack_amount);
		float crack_cut = (1.0 - smoothstep(crack_w * 0.28, crack_w * 0.72, crack_wave)) * disk_env;
		float crack_rim = smoothstep(crack_w * 0.24, crack_w * 0.85, crack_wave)
				* (1.0 - smoothstep(crack_w * 0.85, crack_w * 1.95, crack_wave))
				* smoothstep(0.08, 0.18, r) * disk_env;
		mask *= (1.0 - crack_cut * 0.92 * crack_amount);
		amber_edge = crack_rim * crack_amount * 1.45;
	}

	// Forward-only crisp absorb ripple expanding cleanly across the floating barrier on block.
	float pulse_ring = 0.0;
	float pulse_fill = 0.0;
	if (absorb_pulse > 0.001) {
		float ripple_r = mix(0.08, 0.48, 1.0 - absorb_pulse);
		pulse_ring = exp(-pow((r_raw - ripple_r) / 0.020, 2.0)) * absorb_pulse * disk_env;
		pulse_fill = absorb_pulse * 0.22 * disk_env;
	}

	vec3 core_ivory = vec3(0.985, 0.962, 0.910);
	vec3 stress_amber = vec3(1.0, 0.560, 0.120);
	float core_hot = smoothstep(0.58, 0.95, ornate_ring);
	vec3 rgb = mix(tint_color.rgb, core_ivory, core_hot * 0.52);
	rgb = mix(rgb, stress_amber * 1.30, clamp(amber_edge * 0.95 + crack_amount * 0.36, 0.0, 0.96));
	rgb = mix(rgb, core_ivory * 1.25, clamp(shatter_seam * 0.85 + absorb_pulse * 0.48 + pulse_ring * 0.80, 0.0, 0.94));
	rgb *= (1.16 + absorb_pulse * 0.45 + shatter_seam * 0.35);

	float alpha = clamp(
		(mask + pulse_ring * 0.72 + pulse_fill + amber_edge * 0.55 + shatter_seam * 0.50 * outer_clip)
		* opacity * shard_fade,
		0.0,
		1.0
	);
	COLOR = vec4(rgb, alpha * COLOR.a);
}
