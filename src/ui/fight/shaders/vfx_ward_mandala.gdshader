shader_type canvas_item;
render_mode blend_add, unshaded;

// Painted Song-Ming Additive Spirit-Barrier Shader — Hộ Thể Linh Thuẫn.
// Target pipeline: Godot 4.7 CanvasItem (Forward+/Mobile/Compatibility).
// Renders the painted 384x512 Song-Ming lotus-and-cloud Spirit-Barrier (`ward_spirit_barrier.webp`),
// cleanly mirrored by `facing` (")" for Side A, "(" for Side B):
// 1. Clean black-pedestal luminance keying & elemental Song-Ming tint/core colorization.
// 2. Subtle living vertical energy shimmer & gentle breathing (frozen under reduced_motion).
// 3. Exact-hit concentric shockwave ripple strictly masked to the painted barrier silhouette.
// 4. Progressive glowing Voronoi fracture veins strictly etched inside the luminous barrier body.
// 5. Colourblind high-contrast rhythmic dashed shimmer accent strictly inside the barrier silhouette.
// 6. Clean outward overload expansion, white-gold flash & organic noise energy dissolve on shatter
//    (zero diagonal stripes, zero out-of-silhouette glow).
// 7. Strict 4-edge 5% smooth guard guaranteeing 0.0 at all 4 UV borders.

group_uniforms WardBase;
uniform float angle_rad = 0.0;
uniform vec4 tint_color : source_color = vec4(0.478, 0.722, 0.847, 1.0);
uniform vec4 core_color : source_color = vec4(0.98, 0.95, 0.86, 1.0);
uniform float opacity : hint_range(0.0, 1.0) = 0.94;
uniform float absorb_pulse : hint_range(0.0, 1.0) = 0.0;
uniform float crack_amount : hint_range(0.0, 1.0) = 0.0;
uniform float shatter_progress : hint_range(0.0, 1.0) = 0.0;
uniform float colourblind_dashed : hint_range(0.0, 1.0) = 0.0;
uniform vec2 frame_size = vec2(240.0, 320.0);
uniform float border_grow_px = 14.0;
uniform float reduced_motion : hint_range(0.0, 1.0) = 0.0;

group_uniforms WardDome;
uniform float facing = 1.0;
uniform sampler2D shell_tex : filter_linear_mipmap, repeat_disable;
uniform float use_shell_tex = 0.0;
uniform vec2 hit_uv = vec2(0.66, 0.5);
uniform float ripple_progress = 1.0;
uniform float ripple_strength = 0.0;
uniform float crack_level = 0.0;
uniform float crack_seed = 0.0;

float sq(float x) {
	return x * x;
}

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

vec2 hash22(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.xx + p3.yz) * p3.zy);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm2(vec2 p) {
	return vnoise(p) * 0.65 + vnoise(p * 2.07 + vec2(17.3, 9.1)) * 0.35;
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
	// Strict 4-edge 5% smooth guard guaranteeing 0.0 at all 4 UV borders.
	float edge_guard = smoothstep(0.0, 0.05, UV.x) * smoothstep(0.0, 0.05, 1.0 - UV.x)
			* smoothstep(0.0, 0.05, UV.y) * smoothstep(0.0, 0.05, 1.0 - UV.y);

	float motion_on = 1.0 - step(0.5, reduced_motion);
	float flow_t = (TIME * 0.55 + angle_rad * 0.45) * motion_on;
	vec2 fsz = max(frame_size, vec2(48.0));
	float _grow_keep = border_grow_px * 0.0;

	// Mirror cleanly by facing so oriented +x always faces the opponent.
	vec2 tex_uv = (facing >= 0.0) ? UV : vec2(1.0 - UV.x, UV.y);

	// Clean Shatter Overload Expansion & Organic Noise Dissolve (zero diagonal stripes).
	float shatter_flash = 0.0;
	float shatter_mask = 1.0;
	if (shatter_progress > 0.001) {
		float sp = clamp(shatter_progress, 0.0, 1.0);
		tex_uv.x -= sp * 0.06;
		tex_uv.y = (tex_uv.y - 0.5) / (1.0 + sp * 0.14) + 0.5;
		shatter_flash = (sp < 0.24) ? (sin(clamp(sp / 0.24, 0.0, 1.0) * 3.14159265) * 1.15) : 0.0;
		float n_dissolve = fbm2(tex_uv * vec2(7.0, 9.0) + vec2(crack_seed * 3.7, 1.9));
		float d_cut = smoothstep(sp * 1.18 - 0.22, sp * 1.18 + 0.06, n_dissolve);
		shatter_mask = mix(1.0, d_cut, smoothstep(0.10, 0.20, sp)) * (1.0 - smoothstep(0.65, 1.0, sp));
	}

	float in_bounds = step(0.0, tex_uv.x) * step(tex_uv.x, 1.0)
			* step(0.0, tex_uv.y) * step(tex_uv.y, 1.0);

	// Painted Spirit-Barrier texture sampling (or clean single crescent arc headless fallback).
	float luma = 0.0;
	float mask = 0.0;
	if (use_shell_tex > 0.5) {
		vec4 tex = texture(shell_tex, clamp(tex_uv, vec2(0.0), vec2(1.0)));
		luma = dot(tex.rgb, vec3(0.299, 0.587, 0.114)) * tex.a * in_bounds;
		mask = smoothstep(0.03, 0.15, luma);
	} else {
		vec2 p_fb = (tex_uv - vec2(0.5)) * 2.0;
		float x_arc = 0.44 - 0.54 * p_fb.y * p_fb.y;
		float dx = p_fb.x - x_arc;
		float tip_env = 1.0 - smoothstep(0.66, 0.90, abs(p_fb.y));
		float rim = exp(-sq(dx / 0.052)) * tip_env;
		float body = (1.0 - smoothstep(-0.02, 0.04, dx)) * smoothstep(-0.56, -0.02, dx) * tip_env;
		luma = clamp(rim * 0.92 + body * 0.34, 0.0, 1.0) * in_bounds;
		mask = smoothstep(0.03, 0.15, luma);
	}

	// Elemental Song-Ming colorization with subtle living shimmer & gentle breathing.
	float hot = smoothstep(0.54, 0.94, luma);
	float shimmer = mix(1.0, 0.90 + 0.10 * sin(tex_uv.y * 9.0 - flow_t * 3.4), motion_on);
	float breath = mix(1.0, 0.94 + 0.06 * sin(flow_t * 2.3), motion_on);
	vec3 rgb = mix(tint_color.rgb, core_color.rgb, hot * 0.72) * (luma * mask * 1.18 * shimmer * breath);

	// Exact-hit concentric ripple shockwave strictly masked to the painted barrier silhouette.
	if (ripple_strength > 0.001 && ripple_progress < 0.999) {
		float prog_c = clamp(ripple_progress, 0.0, 1.0);
		vec2 aspect = vec2(fsz.x / max(fsz.y, 1.0), 1.0);
		float hit_d = length((UV - hit_uv) * aspect);

		float wave_r1 = mix(0.015, 0.58, pow(prog_c, 0.72));
		float ring1 = exp(-sq((hit_d - wave_r1) / 0.032));
		float wave_r2 = max(0.0, wave_r1 - 0.10);
		float ring2 = exp(-sq((hit_d - wave_r2) / 0.024)) * 0.52 * smoothstep(0.08, 0.22, prog_c);
		float hit_bloom = exp(-sq(hit_d / 0.070)) * (1.0 - smoothstep(0.0, 0.44, prog_c)) * 1.15;

		float rip_env = (1.0 - smoothstep(0.62, 1.0, prog_c)) * clamp(ripple_strength, 0.0, 1.5);
		float ripple_energy = (ring1 * 1.10 + ring2 * 0.55 + hit_bloom) * rip_env;
		vec3 rip_col = mix(tint_color.rgb, core_color.rgb, 0.72);
		rgb += rip_col * (ripple_energy * (0.35 + 1.25 * luma) * mask);
	}

	// Legacy absorb_pulse support cleanly masked to the barrier silhouette.
	if (absorb_pulse > 0.001) {
		float ap = clamp(absorb_pulse, 0.0, 1.0);
		rgb += mix(tint_color.rgb, core_color.rgb, 0.65) * (ap * 0.48 * mask * (0.4 + luma));
	}

	// Progressive glowing Voronoi fracture cracks (ONLY when eff_crack > 0.03, strictly inside painted body).
	float eff_crack = max(clamp(crack_level, 0.0, 1.0), clamp(crack_amount, 0.0, 1.0));
	if (eff_crack > 0.03) {
		float crack_on = smoothstep(0.03, 0.08, eff_crack);
		float c_level = eff_crack * crack_on;
		vec2 p_ori = (tex_uv - vec2(0.5)) * 2.0;
		vec2 crack_p = vec2(p_ori.x * fsz.x, p_ori.y * fsz.y) / 48.0;
		crack_p += vec2(0.14 * sin(crack_p.y * 2.4 + crack_seed), 0.12 * cos(crack_p.x * 2.6 - crack_seed));
		float v1 = voronoi_edge(crack_p, crack_seed + 1.0);
		float v2 = voronoi_edge(crack_p * 1.85 + vec2(3.7, -2.1), crack_seed + 7.3);

		float body_luma_mask = mask * smoothstep(0.18, 0.55, luma);
		float w1 = mix(0.022, 0.056, c_level);
		float primary_crack = (1.0 - smoothstep(0.006, w1, v1)) * body_luma_mask;
		float branch_crack = (1.0 - smoothstep(0.005, 0.028, v2)) * body_luma_mask * smoothstep(0.28, 0.82, c_level) * 0.72;
		float edge_stress = (1.0 - smoothstep(0.014, 0.130, v1)) * body_luma_mask * c_level * 0.46;

		float pulse_stress = 0.90 + 0.10 * sin(flow_t * 4.8 + p_ori.y * 4.0) * motion_on;
		float crack_core = clamp((primary_crack * 1.25 + branch_crack) * (0.48 + 0.72 * c_level) * pulse_stress, 0.0, 1.35);
		float crack_halo = clamp(edge_stress * pulse_stress, 0.0, 0.90);

		vec3 stress_amber = vec3(0.96, 0.56, 0.18);
		vec3 crack_col = mix(stress_amber, core_color.rgb, smoothstep(0.25, 0.92, eff_crack));
		rgb += stress_amber * crack_halo * 0.65 + crack_col * crack_core * mix(0.82, 1.25, eff_crack);
	}

	// Colourblind redundancy: rhythmic high-contrast dashed shimmer accent strictly inside barrier silhouette.
	if (colourblind_dashed > 0.5) {
		float arc_coord = (tex_uv.y - 0.5) * 2.0 * (fsz.y / 28.0);
		float dash_a = smoothstep(-0.12, 0.12, sin(arc_coord * 3.4));
		float cb_body = mask * smoothstep(0.35, 0.80, luma);
		rgb *= mix(1.0, mix(0.52, 1.15, dash_a), cb_body);
		rgb += core_color.rgb * (dash_a * cb_body * 0.42);
	}

	// White-gold shatter overload flash strictly inside painted barrier silhouette.
	if (shatter_flash > 0.001) {
		rgb += core_color.rgb * shatter_flash * mask * (0.5 + luma);
	}

	// Strictly zero at all 4 UV borders & dissolved regions; single-pass additive luminance scaling.
	float final_mask = shatter_mask * edge_guard;
	float energy_scale = clamp(final_mask * opacity * COLOR.a + _grow_keep, 0.0, 1.0);
	COLOR = vec4(rgb * smoothstep(0.0, 0.01, final_mask), energy_scale);
}
