shader_type canvas_item;
render_mode blend_add, unshaded;

// Sleek Forward-Standing Curved Xianxia Crescent Shield — Hộ Thể Linh Thuẫn.
// Target pipeline: Godot 4.7 CanvasItem (Forward+/Mobile/Compatibility).
// Renders a razor-clean, translucent parabolic crescent energy shield — ")" for Side A (facing >= 0),
// "(" for Side B (facing < 0) — standing cleanly in front of the fighter portrait along its
// opponent-facing edge with zero portrait corner clipping and zero haze over the portrait face:
// 1. Razor-crisp luminous leading crescent spine + rich elemental halo + parallel inner rib.
// 2. True crescent-tapered glass-qi body fading smoothly to 0.0 before reaching the portrait frame.
// 3. True aspect-corrected regular hexagonal energy lattice with slow vertical Dao-light sheen.
// 4. Sculpted breathing Daoist diamond crest anchored at the front arc apex.
// 5. Reactive exact-hit concentric shockwave ripples illuminating the regular hex matrix.
// 6. Progressive glowing Voronoi energy fractures (strictly off for healthy shields).
// 7. Colourblind double-dashed curved parallel crescent arcs.
// 8. Clean 10-shard outward crescent breakup on shield shatter.
// 9. Strict 4-edge 5% smooth guard guaranteeing zero rectangular quad seam.

group_uniforms WardBase;
uniform float angle_rad = 0.0;
uniform vec4 tint_color : source_color = vec4(0.478, 0.722, 0.847, 1.0);
uniform vec4 core_color : source_color = vec4(0.98, 0.95, 0.86, 1.0);
uniform float opacity : hint_range(0.0, 1.0) = 0.94;
uniform float absorb_pulse : hint_range(0.0, 1.0) = 0.0;
uniform float crack_amount : hint_range(0.0, 1.0) = 0.0;
uniform float shatter_progress : hint_range(0.0, 1.0) = 0.0;
uniform float colourblind_dashed : hint_range(0.0, 1.0) = 0.0;
uniform vec2 frame_size = vec2(104.0, 310.0);
uniform float border_grow_px = 14.0;
uniform float reduced_motion : hint_range(0.0, 1.0) = 0.0;

group_uniforms WardDome;
uniform float facing = 1.0;
uniform sampler2D shell_tex : filter_linear_mipmap, repeat_enable;
uniform float use_shell_tex = 0.0;
uniform vec2 hit_uv = vec2(0.70, 0.5);
uniform float ripple_progress = 1.0;
uniform float ripple_strength = 0.0;
uniform float crack_level = 0.0;
uniform float crack_seed = 0.0;

float sq(float x) {
	return x * x;
}

float hash11(float x) {
	return fract(sin(x * 127.1 + 311.7) * 43758.5453123);
}

vec2 hash22(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.xx + p3.yz) * p3.zy);
}

// Distance to nearest regular hexagonal cell border (0.0 on border, ~0.5 at hex center).
float hex_edge_dist(vec2 p) {
	vec2 r = vec2(1.0, 1.7320508);
	vec2 h = r * 0.5;
	vec2 a = mod(p, r) - h;
	vec2 b = mod(p - h, r) - h;
	vec2 gv = (dot(a, a) < dot(b, b)) ? a : b;
	float edge_d = 0.5 - max(dot(abs(gv), vec2(0.5, 0.8660254)), abs(gv.x));
	return max(edge_d, 0.0);
}

// Accurate 2-pass Voronoi distance to nearest crystalline fracture edge.
float voronoi_edge(vec2 x, float s) {
	vec2 n = floor(x);
	vec2 f = fract(x);
	vec2 mg = vec2(0.0);
	vec2 mr = vec2(0.0);
	float md = 8.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = vec2(float(i), float(j));
			vec2 o = 0.14 + 0.72 * hash22(n + g + vec2(s * 13.37, s * 7.19));
			vec2 r = g + o - f;
			float d = dot(r, r);
			if (d < md) {
				md = d;
				mr = r;
				mg = g;
			}
		}
	}
	float edge_d = 8.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = mg + vec2(float(i), float(j));
			vec2 o = 0.14 + 0.72 * hash22(n + g + vec2(s * 13.37, s * 7.19));
			vec2 r = g + o - f;
			if (dot(mr - r, mr - r) > 0.00001) {
				edge_d = min(edge_d, dot(0.5 * (mr + r), normalize(r - mr)));
			}
		}
	}
	return max(edge_d, 0.0);
}

void fragment() {
	// Strict 4-edge 5% smooth guard guaranteeing 0.0 at all quad borders (zero rectangular seam).
	float edge_guard = smoothstep(0.0, 0.05, UV.x) * smoothstep(0.0, 0.05, 1.0 - UV.x)
			* smoothstep(0.0, 0.05, UV.y) * smoothstep(0.0, 0.05, 1.0 - UV.y);

	float motion_on = 1.0 - step(0.5, reduced_motion);
	float flow_t = (TIME * 0.55 + angle_rad * 0.45) * motion_on;

	// Orient coordinates so +x always faces the opponent, -x faces back toward caster portrait.
	float face_dir = (facing >= 0.0) ? 1.0 : -1.0;
	vec2 p = (UV - vec2(0.5)) * 2.0;
	vec2 p_ori = vec2(p.x * face_dir, p.y);
	vec2 fsz = max(frame_size, vec2(48.0));
	float _grow_keep = border_grow_px * 0.0;

	// Layer 8: Clean 10-shard outward crescent breakup when shield collapses.
	float shatter_fade = 1.0;
	float shatter_gap_cut = 1.0;
	float shatter_seam = 0.0;
	vec2 p_eval = p_ori;
	if (shatter_progress > 0.001) {
		float sp = clamp(shatter_progress, 0.0, 1.0);
		float seg_u = clamp((p_ori.y + 0.96) / 1.92, 0.0, 0.9999);
		float seg_pos = seg_u * 10.0 + p_ori.x * 0.45;
		float seg_id = floor(seg_pos);
		float seg_local = fract(seg_pos);
		float jitter = hash11(seg_id + 4.7 + crack_seed * 3.1);
		float jitter_y = hash11(seg_id * 2.3 + 9.1 + crack_seed) - 0.5;

		float edge_d = min(seg_local, 1.0 - seg_local);
		float gap_w = mix(0.025, 0.28, sp);
		shatter_gap_cut = smoothstep(gap_w * 0.55, gap_w * 1.15, edge_d);
		shatter_seam = smoothstep(gap_w * 0.45, gap_w * 1.10, edge_d)
				* (1.0 - smoothstep(gap_w * 1.10, gap_w * 2.25, edge_d))
				* (1.0 - smoothstep(0.45, 0.95, sp));

		// Shards drift outward (+x away from caster) and fan gently vertically.
		p_eval.x -= sp * (0.14 + 0.22 * jitter);
		p_eval.y -= sp * (p_ori.y * 0.14 + jitter_y * 0.12);
		shatter_fade = 1.0 - smoothstep(0.42, 1.0, sp);
	}

	// Parabolic Curved Shield Spine:
	// At y = 0, x_arc = +0.42 bulging cleanly forward; at y = +-0.88, x_arc = -0.06 sweeping around corners.
	float x_arc = 0.42 - 0.62 * p_eval.y * p_eval.y;
	float dx = p_eval.x - x_arc;
	float slope_px = 1.24 * p_eval.y * (fsz.x / max(fsz.y, 1.0));
	float slope_corr = sqrt(1.0 + sq(slope_px));
	float perp_d = dx / slope_corr;

	// Graceful tapered top/bottom calligraphy tips.
	float tip_env = 1.0 - smoothstep(0.68, 0.93, abs(p_eval.y));
	float soft_tip = 1.0 - smoothstep(0.54, 0.92, abs(p_eval.y));

	// Layer 1: Razor-crisp luminous leading edge + rich elemental halo + parallel inner harmonic rib.
	float rim_filament = exp(-sq(perp_d / 0.018)) * tip_env;
	float rim_core = exp(-sq(perp_d / 0.036)) * tip_env;
	float rim_glow = exp(-sq(perp_d / 0.125)) * tip_env * 0.44;
	float rib_offset = mix(0.16, 0.10, sq(p_eval.y));
	float inner_rib = exp(-sq((perp_d + rib_offset) / 0.022)) * soft_tip * 0.28;

	// Layer 2: True crescent-tapered translucent glass-qi body strictly behind the spine (perp_d <= 0.0).
	// Deepest at center (0.68), tapering smoothly to crisp horns (0.30) so it never touches portrait corners.
	float behind = 1.0 - smoothstep(-0.02, 0.03, perp_d);
	float wake_depth = mix(0.68, 0.30, sq(p_eval.y));
	float depth_fade = smoothstep(-wake_depth, -0.02, perp_d);
	float body_mask = behind * depth_fade * soft_tip;
	float glass_body = pow(depth_fade, 1.75) * behind * soft_tip * 0.28;

	// Layer 3: Ultra-clean aspect-corrected regular hexagonal energy lattice + slow vertical Dao-light sheen.
	vec2 px_uv = vec2(p_eval.x * fsz.x, p_eval.y * fsz.y) / 28.0;
	float h_edge = hex_edge_dist(px_uv);
	float hex_lines = 1.0 - smoothstep(0.016, 0.058, h_edge);

	float sheen_phase = mix(0.5, fract(flow_t * 0.28), motion_on);
	float sheen_y = 1.2 - sheen_phase * 2.4;
	float sheen_band = exp(-sq((p_eval.y - sheen_y) / 0.28));
	float hex_idle = (0.11 + 0.28 * sheen_band) * hex_lines * body_mask;

	// Optional whisper-soft sheen accent if shell_tex is bound (zero double-scrolled moire noise).
	float tex_whisper = 0.0;
	if (use_shell_tex > 0.5) {
		vec2 st_uv = vec2(p_eval.x * 0.35 + 0.5, p_eval.y * 0.5 + 0.5 - flow_t * 0.04);
		vec3 s_col = texture(shell_tex, st_uv).rgb;
		float s_luma = dot(s_col, vec3(0.299, 0.587, 0.114));
		tex_whisper = smoothstep(0.25, 0.85, s_luma) * sheen_band * body_mask * 0.05;
	}

	// Layer 4: Sculpted iconic Daoist diamond crest anchored cleanly on the front arc apex (y = 0, perp_d = 0).
	float apex_d = abs(perp_d) * 0.96 + abs(p_eval.y) * 0.64;
	float apex_bevel = exp(-sq((apex_d - 0.090) / 0.013)) * 0.56;
	float apex_gem = exp(-sq(apex_d / 0.036)) * 0.42;
	float apex_breath = 0.86 + 0.14 * sin(flow_t * 2.4) * motion_on;
	float apex_tint = apex_bevel * apex_breath;
	float apex_hot = apex_gem * apex_breath;

	// Layer 7: Colourblind redundancy — double-dashed curved parallel crescent arcs.
	float cb_mask = 0.0;
	if (colourblind_dashed > 0.5) {
		float arc_coord = p_eval.y * (fsz.y / 28.0);
		float dash_a = smoothstep(-0.12, 0.12, sin(arc_coord * 3.2));
		float dash_b = smoothstep(-0.12, 0.12, sin(arc_coord * 3.2 + 3.14159));
		float cb_outer = exp(-sq(perp_d / 0.032)) * tip_env * dash_a;
		float cb_inner = exp(-sq((perp_d + rib_offset) / 0.024)) * soft_tip * dash_b;
		cb_mask = clamp(cb_outer * 0.92 + cb_inner * 0.78, 0.0, 1.0);
		rim_core *= mix(0.24, 1.08, dash_a);
		rim_filament *= mix(0.20, 1.10, dash_a);
		inner_rib *= mix(0.22, 1.25, dash_b);
	}

	float base_tint_energy = (rim_core * 0.68 + rim_glow + inner_rib + glass_body + hex_idle + tex_whisper + apex_tint) * shatter_gap_cut;
	float base_core_energy = (rim_filament * 0.78 + apex_hot) * shatter_gap_cut;
	if (colourblind_dashed > 0.5) {
		base_core_energy = max(base_core_energy, cb_mask * 0.85 * shatter_gap_cut);
	}

	// Layer 5: Reactive exact-hit concentric shockwave ripple illuminating the regular hex matrix.
	float ripple_ring = 0.0;
	float ripple_hex = 0.0;
	float ripple_rim = 0.0;
	if (ripple_strength > 0.001 && ripple_progress < 0.999) {
		float prog_c = clamp(ripple_progress, 0.0, 1.0);
		vec2 aspect = vec2(fsz.x / max(fsz.y, 1.0), 1.0);
		float hit_d = length((UV - hit_uv) * aspect);

		float wave_r1 = mix(0.015, 0.56, pow(prog_c, 0.72));
		float ring1 = exp(-sq((hit_d - wave_r1) / 0.028));

		float wave_r2 = max(0.0, wave_r1 - 0.095);
		float ring2 = exp(-sq((hit_d - wave_r2) / 0.022)) * 0.54 * smoothstep(0.08, 0.22, prog_c);

		float hit_flash = exp(-sq(hit_d / 0.056)) * (1.0 - smoothstep(0.0, 0.42, prog_c)) * 0.92;
		float rip_env = (1.0 - smoothstep(0.62, 1.0, prog_c)) * clamp(ripple_strength, 0.0, 1.5);

		float shield_clip = clamp(body_mask + rim_glow * 1.35 + rim_core, 0.0, 1.0);
		float crest = clamp(ring1 + ring2 * 0.72, 0.0, 1.0);

		ripple_ring = (ring1 * 1.05 + ring2 * 0.52 + hit_flash) * shield_clip * rip_env;
		ripple_hex = crest * hex_lines * body_mask * 1.35 * rip_env;
		ripple_rim = rim_core * crest * 0.62 * rip_env;
	}

	// Legacy absorb_pulse compatibility: sleek luminous pulse traveling down the curved leading edge.
	float legacy_pulse = 0.0;
	if (absorb_pulse > 0.001) {
		float ap = clamp(absorb_pulse, 0.0, 1.0);
		legacy_pulse = (rim_core * 0.36 + inner_rib * 0.62 + hex_lines * body_mask * 0.22) * ap;
	}

	// Layer 6: Progressive glowing Voronoi fracture cracks (ONLY when eff_crack > 0.03).
	float eff_crack = max(clamp(crack_level, 0.0, 1.0), clamp(crack_amount, 0.0, 1.0));
	float crack_core = 0.0;
	float crack_halo = 0.0;
	if (eff_crack > 0.03) {
		float crack_on = smoothstep(0.03, 0.08, eff_crack);
		float c_level = eff_crack * crack_on;

		vec2 crack_p = vec2(p_eval.x * fsz.x, p_eval.y * fsz.y) / 52.0;
		crack_p += vec2(0.15 * sin(crack_p.y * 2.4 + crack_seed), 0.13 * cos(crack_p.x * 2.6 - crack_seed));
		float v1 = voronoi_edge(crack_p, crack_seed + 1.0);
		float v2 = voronoi_edge(crack_p * 1.85 + vec2(3.7, -2.1), crack_seed + 7.3);

		float y_zone = 1.0 - smoothstep(mix(0.34, 0.76, c_level), mix(0.60, 0.92, c_level), abs(p_eval.y));
		float crack_mask = clamp(body_mask * 1.15 + rim_core * 0.60, 0.0, 1.0);
		float zone = crack_mask * y_zone * shatter_gap_cut;

		float w1 = mix(0.024, 0.056, c_level);
		float primary_crack = (1.0 - smoothstep(0.006, w1, v1)) * zone;
		float branch_crack = (1.0 - smoothstep(0.005, 0.028, v2)) * zone * smoothstep(0.28, 0.82, c_level) * 0.72;
		float edge_stress = (1.0 - smoothstep(0.014, 0.135, v1)) * zone * c_level * 0.48;

		float pulse_stress = 0.90 + 0.10 * sin(flow_t * 4.8 + p_eval.y * 4.0) * motion_on;
		crack_core = clamp((primary_crack * 1.25 + branch_crack) * (0.48 + 0.72 * c_level) * pulse_stress, 0.0, 1.35);
		crack_halo = clamp(edge_stress * pulse_stress, 0.0, 0.90);
	}

	// Color composition (additive blend_add: screen_rgb += COLOR.rgb * COLOR.a).
	vec3 base_tint = tint_color.rgb;
	vec3 hot_core = core_color.rgb;
	vec3 stress_amber = vec3(0.96, 0.56, 0.18);

	// Rich elemental tint across halo/body/rib/hexes + crisp incandescent filament at razor spine & apex gem.
	vec3 rgb = base_tint * base_tint_energy
			+ mix(base_tint, hot_core, 0.76) * base_core_energy;

	// Sheen highlight gently lifts the leading spine & inner rib in luminous tint.
	rgb += mix(base_tint, hot_core, 0.45) * (rim_core * 0.18 + inner_rib * 0.36) * sheen_band * shatter_gap_cut;

	// Reactive shockwave ripple + brightly lit hexagonal energy matrix.
	vec3 rip_col = mix(base_tint, hot_core, 0.68);
	rgb += rip_col * (ripple_ring * 0.92 + ripple_hex * 0.95 + ripple_rim * 0.82 + legacy_pulse * 0.65);

	// Glowing fracture cracks: amber-gold -> incandescent core_color as eff_crack -> 1.0.
	if (eff_crack > 0.03) {
		vec3 crack_col = mix(stress_amber, hot_core, smoothstep(0.25, 0.92, eff_crack));
		rgb += stress_amber * crack_halo * 0.65 + crack_col * crack_core * mix(0.82, 1.25, eff_crack);
	}

	// Bright incandescent fracture seams during shatter breakup.
	rgb += hot_core * shatter_seam * 1.05;

	// Strictly zero at all 4 UV borders; exact single-pass additive luminance scaling (zero double attenuation).
	float energy_scale = clamp(edge_guard * opacity * shatter_fade * COLOR.a + _grow_keep, 0.0, 1.0);
	COLOR = vec4(rgb * edge_guard, energy_scale);
}
