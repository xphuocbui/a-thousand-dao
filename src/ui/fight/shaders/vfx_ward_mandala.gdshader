shader_type canvas_item;
render_mode blend_add, unshaded;

// Living Curved Energy Shield Shell — Hộ Thể Cương Khí (Phase A2 Living Xianxia Duel).
// Target pipeline: Godot 4.7 CanvasItem (Forward+/Mobile/Compatibility).
// Replaces flat rectangular barrier framing with a curved elliptical/spherical Fresnel dome:
// - Thicker, brighter convex front deflection wall on the `facing` side (+1.0 right / -1.0 left)
//   with a graceful wraparound top/bottom/rear halo.
// - Face readability rule: center 60-65% of the portrait stays ultra-transparent (<= 0.08 gossamer
//   sheen); heavy Fresnel energy, hex-cloud lattice, and Daoist micro-accents hug the curved shell.
// - Optional scrolled curved-dome `shell_tex` (`use_shell_tex >= 0.5`) blended with procedural
//   hex-cloud lattice backup (`use_shell_tex < 0.5`).
// - Exact-hit concentric shockwave ripples (`hit_uv`, `ripple_progress`, `ripple_strength`) lighting
//   up the hex-cloud lattice along the wave crest, strictly masked to the dome interior.
// - Progressive glowing Voronoi energy fracture cracks (`crack_level` / legacy `crack_amount`,
//   `crack_seed`) concentrated near the front hemisphere, heating into incandescent `core_color`.
// - Full backward compatibility with all legacy uniforms (`angle_rad`, `tint_color`, `opacity`,
//   `absorb_pulse`, `crack_amount`, `shatter_progress`, `colourblind_dashed`, `frame_size`,
//   `border_grow_px`, `reduced_motion`).
// - Strict 4-edge 5% smooth guard guaranteeing zero rectangular quad clipping.

group_uniforms WardBase;
uniform float angle_rad = 0.0;
uniform vec4 tint_color : source_color = vec4(0.478, 0.722, 0.847, 1.0);
uniform vec4 core_color : source_color = vec4(0.98, 0.95, 0.86, 1.0);
uniform float opacity : hint_range(0.0, 1.0) = 0.94;
uniform float absorb_pulse : hint_range(0.0, 1.0) = 0.0;
uniform float crack_amount : hint_range(0.0, 1.0) = 0.0;
uniform float shatter_progress : hint_range(0.0, 1.0) = 0.0;
uniform float colourblind_dashed : hint_range(0.0, 1.0) = 0.0;
uniform vec2 frame_size = vec2(228.0, 278.0);
uniform float border_grow_px = 14.0;
uniform float reduced_motion : hint_range(0.0, 1.0) = 0.0;

group_uniforms WardDome;
uniform float facing = 1.0;
uniform sampler2D shell_tex : filter_linear_mipmap, repeat_enable;
uniform float use_shell_tex = 0.0;
uniform vec2 hit_uv = vec2(0.75, 0.5);
uniform float ripple_progress = 1.0;
uniform float ripple_strength = 0.0;
uniform float crack_level = 0.0;
uniform float crack_seed = 0.0;

const float TWO_PI = 6.28318530718;
const float HALF_PI = 1.57079632679;

float sq(float x) {
	return x * x;
}

float hash11(float x) {
	return fract(sin(x * 127.1 + 311.7) * 43758.5453123);
}

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

vec2 hash22(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.xx + p3.yz) * p3.zy);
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
	return 0.62 * value_noise(p) + 0.38 * value_noise(p * 2.07 + vec2(4.3, 1.9));
}

// Distance to nearest hexagonal cell border (0.0 on border, ~0.5 at hex center).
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
	// Strict 4-edge 5% smooth guard so zero rectangular quad clipping can ever appear.
	float edge_guard = smoothstep(0.0, 0.05, UV.x) * smoothstep(0.0, 0.05, 1.0 - UV.x)
			* smoothstep(0.0, 0.05, UV.y) * smoothstep(0.0, 0.05, 1.0 - UV.y);

	float motion_on = 1.0 - step(0.5, reduced_motion);
	float flow_t = (TIME * 0.55 + angle_rad * 0.45) * motion_on;

	// Orient coordinates so +x always faces the opponent (convex front barrier wall).
	float face_dir = (facing >= 0.0) ? 1.0 : -1.0;
	vec2 p = (UV - vec2(0.5)) * 2.0;
	vec2 p_ori = vec2(p.x * face_dir, p.y);

	// Slight adaptive margin awareness via frame_size & border_grow_px while keeping elliptical dome shape.
	vec2 fsz = max(frame_size, vec2(64.0));
	float grow_ratio = clamp(border_grow_px / max(min(fsz.x, fsz.y), 64.0), 0.03, 0.16);

	// Forward-bulging elliptical energy dome hugging the portrait.
	float rx = mix(0.82, 0.89, smoothstep(-0.35, 0.45, p_ori.x)) + (grow_ratio - 0.06) * 0.18;
	float ry = 0.87 + (grow_ratio - 0.06) * 0.18;
	vec2 dome_p = vec2(p_ori.x / rx, p_ori.y / ry);

	// Shatter outward radial shard breakup when the shield collapses.
	float shatter_fade = 1.0;
	float shatter_gap_cut = 1.0;
	float shatter_seam = 0.0;
	vec2 dome_eval = dome_p;
	if (shatter_progress > 0.001) {
		float raw_ang = atan(dome_p.y, dome_p.x);
		float shard_u = fract((raw_ang / TWO_PI) + 0.5);
		float seg_count = 14.0;
		float seg_pos = shard_u * seg_count + 0.25 * sin(length(dome_p) * 5.0);
		float seg_id = floor(seg_pos);
		float seg_local = fract(seg_pos);
		float jitter = hash11(seg_id + 4.7 + crack_seed * 3.1);

		float edge_d = min(seg_local, 1.0 - seg_local);
		float gap_w = mix(0.025, 0.24, shatter_progress);
		shatter_gap_cut = smoothstep(gap_w * 0.60, gap_w * 1.15, edge_d);
		shatter_seam = smoothstep(gap_w * 0.50, gap_w * 1.15, edge_d)
				* (1.0 - smoothstep(gap_w * 1.15, gap_w * 2.35, edge_d))
				* (1.0 - smoothstep(0.50, 0.96, shatter_progress));

		vec2 rad_dir = normalize(dome_p + vec2(0.0001, 0.0));
		dome_eval -= rad_dir * (shatter_progress * (0.09 + 0.13 * jitter));
		shatter_fade = 1.0 - smoothstep(0.46, 1.0, shatter_progress);
	}

	float r = length(dome_eval);
	float r_raw = length(dome_p);
	float theta = atan(dome_eval.y, dome_eval.x);

	// Dome masks: strict interior mask & face-readability shell band (center 60-65% ultra-clear).
	float dome_interior = 1.0 - smoothstep(0.96, 1.05, r);
	float dome_outer_env = 1.0 - smoothstep(0.98, 1.14, r_raw);
	float face_clear = smoothstep(0.58, 0.85, r);
	float shell_band = face_clear * dome_interior;

	// Spherical dome Fresnel projection.
	float r_clamped = min(r, 0.996);
	float z_dome = sqrt(max(0.0001, 1.0 - r_clamped * r_clamped));
	float fresnel = pow(clamp(1.0 - z_dome, 0.0, 1.0), 2.35);
	float sphere_scale = asin(r_clamped) / max(r_clamped * HALF_PI, 0.0001);
	vec2 curved_uv = dome_eval * sphere_scale * 0.5 + vec2(0.5);

	// Convex front deflection bias (+x facing opponent = thicker, brighter front barrier wall).
	float cos_front = dome_eval.x / max(r, 0.001);
	float front_bias = smoothstep(-0.24, 0.66, cos_front);
	float front_arc = pow(front_bias, 1.30);

	// 1. Curved Fresnel shell walls: primary outer rim + front deflection crest + graceful rear halo.
	float rim_width = mix(0.032, 0.056, front_arc);
	float outer_rim = exp(-sq((r - 0.935) / rim_width)) * mix(0.42, 1.12, front_arc);
	float front_crest = exp(-sq((r - 0.862) / 0.028)) * front_arc * 0.82;
	float outer_halo = exp(-sq((r - 0.965) / mix(0.070, 0.112, front_arc))) * mix(0.22, 0.50, front_arc) * dome_outer_env;
	float inner_fresnel_fill = fresnel * shell_band * mix(0.18, 0.48, front_arc);

	// 2. Curved dome hex-cloud lattice (procedural fallback + optional scrolled `shell_tex`).
	vec2 hex_uv = curved_uv * vec2(7.6, 8.6) + vec2(-flow_t * 0.42, -flow_t * 0.22);
	float h_edge = hex_edge_dist(hex_uv);
	float hex_lines = 1.0 - smoothstep(0.014, 0.068, h_edge);
	float cloud_mod = fbm2(curved_uv * vec2(4.2, 5.0) + vec2(-flow_t * 0.55, flow_t * 0.30));
	float proc_lattice = hex_lines * (0.42 + 0.58 * smoothstep(0.22, 0.82, cloud_mod))
			+ smoothstep(0.48, 0.88, cloud_mod) * 0.24;

	float tex_mix = clamp(use_shell_tex, 0.0, 1.0);
	float tex_lattice = proc_lattice;
	if (tex_mix > 0.001) {
		vec2 st_uv_a = curved_uv * 1.35 + vec2(-flow_t * 0.14, -flow_t * 0.08);
		vec2 st_uv_b = curved_uv * 1.85 + vec2(flow_t * 0.07, -flow_t * 0.12);
		vec3 s_a = texture(shell_tex, st_uv_a).rgb;
		vec3 s_b = texture(shell_tex, st_uv_b).rgb;
		float s_luma = dot(s_a * 0.68 + s_b * 0.32, vec3(0.299, 0.587, 0.114));
		tex_lattice = smoothstep(0.06, 0.78, s_luma);
	}
	float lattice_pattern = mix(proc_lattice, tex_lattice, tex_mix);
	float shell_lattice = lattice_pattern * shell_band * mix(0.24, 0.64, front_arc);

	// 3. Animated qi-current shimmer flowing smoothly along dome meridians + front Daoist micro-accents.
	float qi_wave_a = 0.5 + 0.5 * sin(theta * 3.0 - flow_t * 2.4 + r * 4.2);
	float qi_wave_b = 0.5 + 0.5 * sin(curved_uv.y * 15.0 - flow_t * 3.2 + curved_uv.x * 5.0);
	float qi_shimmer = (pow(qi_wave_a, 3.0) * 0.58 + pow(qi_wave_b, 4.0) * 0.42)
			* shell_band * mix(0.26, 0.62, front_arc);

	// Sacred geometric Daoist micro-accents pinned to the convex front deflection arc.
	float front_sector = smoothstep(0.45, 0.82, cos_front);
	float tick_ring = exp(-sq((r - 0.900) / 0.018));
	float tick_wave = pow(0.5 + 0.5 * cos(theta * 14.0), 6.0);
	float node_ang = abs(fract((theta / 0.44) + 0.5) - 0.5) * 0.44;
	float front_gem = exp(-sq((r - 0.905) / 0.026)) * (1.0 - smoothstep(0.015, 0.060, node_ang));
	float sacred_accents = (tick_ring * tick_wave * 0.48 + front_gem * 0.72) * front_sector;

	// Ultra-transparent gossamer center sheen (strictly <= 0.06 inside center 60-65% portrait face).
	float gossamer_face = (0.022 + 0.032 * qi_wave_a) * dome_interior * (1.0 - face_clear);

	// 4. Colourblind geometric redundancy: double-dashed curved dome arcs.
	float cb_mask = 0.0;
	if (colourblind_dashed > 0.5) {
		float dash_a = smoothstep(-0.10, 0.10, sin(theta * 18.0));
		float dash_b = smoothstep(-0.10, 0.10, sin(theta * 18.0 + 3.14159));
		float arc_outer = exp(-sq((r - 0.945) / 0.022)) * dash_a;
		float arc_inner = exp(-sq((r - 0.835) / 0.018)) * dash_b;
		cb_mask = clamp(arc_outer * 0.92 + arc_inner * 0.78, 0.0, 1.0);
		outer_rim *= mix(0.32, 1.15, dash_a);
	}

	float base_shell = clamp(
		outer_rim + front_crest + outer_halo + inner_fresnel_fill
		+ shell_lattice + qi_shimmer + sacred_accents + gossamer_face,
		0.0,
		1.45
	);
	base_shell = max(base_shell, cb_mask * colourblind_dashed);
	base_shell *= shatter_gap_cut;

	// 5. Exact-hit concentric shockwave ripple radiating from `hit_uv` across the curved dome.
	float ripple_ring = 0.0;
	float ripple_lattice_lit = 0.0;
	if (ripple_strength > 0.001 && ripple_progress < 0.999) {
		float prog_c = clamp(ripple_progress, 0.0, 1.0);
		vec2 aspect = vec2(fsz.x / max(fsz.y, 1.0), 1.0);
		float hit_d = length((UV - hit_uv) * aspect);

		float wave_r1 = mix(0.02, 1.12, pow(prog_c, 0.72));
		float ring1 = exp(-sq((hit_d - wave_r1) / 0.046));

		float wave_r2 = max(0.0, wave_r1 - 0.13);
		float ring2 = exp(-sq((hit_d - wave_r2) / 0.036)) * 0.56 * smoothstep(0.08, 0.24, prog_c);

		float hit_flash = exp(-sq(hit_d / 0.095)) * (1.0 - smoothstep(0.0, 0.42, prog_c)) * 0.92;
		float rip_env = (1.0 - smoothstep(0.64, 1.0, prog_c)) * clamp(ripple_strength, 0.0, 1.5);

		float crest = clamp(ring1 + ring2 * 0.72, 0.0, 1.0);
		ripple_ring = (ring1 * 1.15 + ring2 * 0.65 + hit_flash) * dome_interior * rip_env;
		ripple_lattice_lit = crest * (0.30 + 1.15 * lattice_pattern) * dome_interior * rip_env;
	}

	// Legacy absorb_pulse compatibility: curved deflection wave along the front barrier wall.
	float legacy_pulse = 0.0;
	if (absorb_pulse > 0.001) {
		float p_r = mix(0.68, 0.98, 1.0 - clamp(absorb_pulse, 0.0, 1.0));
		legacy_pulse = exp(-sq((r - p_r) / 0.075)) * mix(0.45, 1.10, front_arc) * absorb_pulse * dome_interior;
	}

	// 6. Progressive glowing Voronoi / angular energy fracture cracks concentrated near front hemisphere.
	float eff_crack = max(clamp(crack_level, 0.0, 1.0), clamp(crack_amount, 0.0, 1.0));
	float crack_core = 0.0;
	float crack_halo = 0.0;
	if (eff_crack > 0.03) {
		float crack_on = smoothstep(0.03, 0.08, eff_crack);
		float c_level = eff_crack * crack_on;

		// Angular domain warp so Voronoi facets read as sharp jagged spiritual fractures.
		vec2 crack_p = dome_eval * 3.35 + vec2(0.18 * sin(dome_eval.y * 7.5 + crack_seed), 0.14 * cos(dome_eval.x * 6.5 - crack_seed));
		float v1 = voronoi_edge(crack_p, crack_seed + 1.0);
		float v2 = voronoi_edge(crack_p * 1.92 + vec2(3.7, -2.1), crack_seed + 7.3);

		// Concentrated on front impact hemisphere first, spreading around the dome as crack_level -> 1.0.
		float front_zone = smoothstep(mix(0.42, -0.60, c_level), mix(0.86, 0.22, c_level), cos_front);
		float rad_zone = smoothstep(mix(0.66, 0.44, c_level), 0.89, r) * dome_interior;
		float zone = front_zone * rad_zone;

		float w1 = mix(0.028, 0.068, c_level);
		float primary_crack = (1.0 - smoothstep(0.008, w1, v1)) * zone;
		float branch_crack = (1.0 - smoothstep(0.006, 0.032, v2)) * zone * smoothstep(0.32, 0.85, c_level) * 0.78;
		float edge_stress = (1.0 - smoothstep(0.018, 0.165, v1)) * zone * c_level * 0.62;

		float pulse_stress = 0.88 + 0.12 * sin(flow_t * 5.2 + theta * 3.0) * motion_on;
		crack_core = clamp((primary_crack * 1.35 + branch_crack) * (0.45 + 0.75 * c_level) * pulse_stress, 0.0, 1.5);
		crack_halo = clamp(edge_stress * pulse_stress, 0.0, 1.1);
	}

	// Color composition (additive blend_add energy).
	vec3 base_tint = tint_color.rgb;
	vec3 hot_core = core_color.rgb;
	vec3 stress_amber = vec3(0.96, 0.56, 0.18);

	float rim_hot = clamp(outer_rim * 0.46 + front_crest * 0.72 + sacred_accents * 0.62 + qi_shimmer * 0.32, 0.0, 1.0);
	vec3 rgb = mix(base_tint, hot_core, rim_hot * 0.56) * base_shell;

	// Ripple crest lights up the dome & hex-cloud lattice in bright tint -> core_color.
	vec3 rip_col = mix(base_tint, hot_core, 0.76);
	rgb += rip_col * (ripple_ring * 1.15 + ripple_lattice_lit * 0.88 + legacy_pulse * 0.92);

	// Fracture cracks shift amber-gold -> blazing incandescent core_color as crack_level -> 1.0.
	if (eff_crack > 0.03) {
		vec3 crack_col = mix(stress_amber, hot_core, smoothstep(0.25, 0.95, eff_crack));
		rgb += stress_amber * crack_halo * 0.78 + crack_col * crack_core * mix(0.85, 1.38, eff_crack);
	}

	// Shatter seam flash.
	rgb += hot_core * shatter_seam * 1.10;

	// Scale cleanly by strict 4-edge guard, opacity, and shatter fade (zero rectangular clipping).
	float energy_scale = edge_guard * opacity * shatter_fade;
	float out_alpha = clamp(
		(base_shell * 0.82 + ripple_ring * 0.92 + ripple_lattice_lit * 0.70 + legacy_pulse * 0.80
		+ crack_core * 0.92 + crack_halo * 0.55 + shatter_seam * 0.78) * energy_scale * COLOR.a,
		0.0,
		1.0
	);

	// Preserve additive HDR brightness while keeping exact 0.0 at all 4 UV edges.
	COLOR = vec4(rgb * edge_guard, out_alpha);
}
