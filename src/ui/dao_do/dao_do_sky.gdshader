shader_type canvas_item;
// Celestial Astrolabe GPU Sky Shader for DaoDoCanvas (CosmicSkyBg).
// Runs entirely on GPU with zero CPU redraws when idle:
// 1. Deep obsidian screen-space radial vignette (#0d1424 -> #070b15 -> #03050a).
// 2. Organic domain-warped FBM elemental nebulae anchored to all 9 lands in game world coordinates.
// 3. 2-layer parallax procedural celestial starfield with soft circular falloff and twinkle.
// 4. Screen-space antialiased (fwidth) engraved antique-brass astrolabe rings, 5-fold Wu Xing degree ticks,
//    and faint outer meridian accents centered at world (0, 0).

uniform vec2 u_center = vec2(0.0, 0.0);
uniform float u_scale = 18.0;
uniform vec2 u_view_size = vec2(1920.0, 1080.0);
uniform float u_reduced_motion = 0.0;
uniform float u_colourblind = 0.0;
uniform float u_gate_open = 0.0;

varying vec2 v_local_px;

void vertex() {
	v_local_px = VERTEX;
}

float hash21(vec2 p) {
	p = fract(p * vec2(234.34, 435.345));
	p += dot(p, p + 34.23);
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

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	mat2 rot = mat2(vec2(0.80, 0.60), vec2(-0.60, 0.80));
	for (int i = 0; i < 3; i++) {
		v += a * vnoise(p);
		p = rot * p * 2.03 + vec2(17.1, 31.7);
		a *= 0.5;
	}
	return v;
}

vec3 nebula_contrib(vec2 world_pos, vec2 center, float radius, vec3 tint, float strength, float cloud_mod) {
	float d = length(world_pos - center) / radius;
	if (d >= 1.0) {
		return vec3(0.0);
	}
	float base_env = pow(1.0 - d, 1.85);
	float inner_core = exp(-d * d * 3.8) * 0.35;
	float wisp = mix(base_env * cloud_mod, base_env, 0.28) + inner_core;
	return tint * (wisp * strength);
}

vec3 star_layer(vec2 px, float cell_size, float density, float base_size, float bright_mul, float motion, float seed_offset) {
	vec2 gp = px / cell_size;
	vec2 cell = floor(gp);
	vec2 f = fract(gp);
	vec2 rnd = hash22(cell + seed_offset);
	float prob = hash21(cell + seed_offset * 1.7 + vec2(19.3, 7.1));
	if (prob > density) {
		return vec3(0.0);
	}
	// Keep star well inside cell so circular falloff never clips cell boundary.
	vec2 star_pos = mix(vec2(0.20), vec2(0.80), rnd);
	float dist_px = length((f - star_pos) * cell_size);
	float h_sz = hash21(cell + vec2(41.7, 93.1) + seed_offset);
	float h_col = hash21(cell + vec2(73.2, 11.9) + seed_offset);
	float h_ph = hash21(cell + vec2(12.8, 58.4) + seed_offset);

	float r = base_size * mix(0.65, 1.38, h_sz);
	float core = exp(-(dist_px * dist_px) / max(r * r * 0.42, 0.08));
	float halo = exp(-(dist_px * dist_px) / max(r * r * 3.2, 0.5)) * 0.24;

	// Subtle 4-point celestial cross glint on the brightest near-layer stars.
	float glint = 0.0;
	if (base_size > 1.25 && h_sz > 0.72) {
		vec2 dv = abs((f - star_pos) * cell_size);
		float arm_x = exp(-dv.y * dv.y * 4.5) * exp(-dv.x * 0.38);
		float arm_y = exp(-dv.x * dv.x * 4.5) * exp(-dv.y * 0.38);
		glint = (arm_x + arm_y) * 0.22 * smoothstep(0.72, 1.0, h_sz);
	}

	float twinkle_speed = mix(0.85, 2.15, h_sz);
	float twinkle = mix(1.0, 0.68 + 0.32 * sin(TIME * twinkle_speed + h_ph * 6.2831853), motion);
	float intensity = (core + halo + glint) * mix(0.45, 1.0, h_sz) * bright_mul * twinkle;

	// Warm gold / pale ice / ivory star tints.
	vec3 tint = vec3(0.98, 0.95, 0.88);
	if (h_col < 0.36) {
		tint = vec3(1.0, 0.86, 0.60);
	} else if (h_col > 0.68) {
		tint = vec3(0.74, 0.86, 1.0);
	}
	return tint * intensity;
}

float aa_line(float dist_world, float half_w_world, float px_world) {
	return 1.0 - smoothstep(max(0.0, half_w_world - px_world * 0.6), half_w_world + px_world * 0.85, dist_world);
}

void fragment() {
	vec2 safe_view = max(u_view_size, vec2(1.0));
	vec2 uv = v_local_px / safe_view;
	float safe_scale = max(u_scale, 0.001);
	vec2 world_pos = (v_local_px - safe_view * 0.5) / safe_scale + u_center;
	float motion = 1.0 - clamp(u_reduced_motion, 0.0, 1.0);
	bool cb = u_colourblind > 0.5;

	// 1. Deep obsidian screen-space radial vignette (#0d1424 -> #070b15 -> #03050a).
	vec2 centered_uv = (uv - 0.5) * vec2(1.65, 1.85);
	float vr = length(centered_uv);
	vec3 bg_center = vec3(0.051, 0.078, 0.141);
	vec3 bg_mid = vec3(0.027, 0.043, 0.082);
	vec3 bg_corner = vec3(0.012, 0.020, 0.039);
	vec3 col = mix(bg_center, bg_mid, smoothstep(0.0, 0.58, vr));
	col = mix(col, bg_corner, smoothstep(0.48, 1.18, vr));

	// 2. Organic domain-warped FBM elemental nebulae anchored to all 9 lands in game world coordinates.
	float drift = TIME * 0.014 * motion;
	vec2 np = world_pos * 0.024;
	vec2 warp = vec2(
		fbm(np + vec2(drift, -drift * 0.65)),
		fbm(np + vec2(5.2, 1.3) + vec2(-drift * 0.55, drift * 0.8))
	);
	float wisp = fbm(np * 1.45 + (warp - 0.5) * 1.45);
	float cloud_mod = mix(0.56, 1.40, smoothstep(0.18, 0.82, wisp));

	vec3 fire_tint = cb ? vec3(0.90, 0.62, 0.00) : vec3(0.88, 0.34, 0.23);
	vec3 wood_tint = cb ? vec3(0.34, 0.71, 0.91) : vec3(0.29, 0.70, 0.42);

	vec3 neb = vec3(0.0);
	neb += nebula_contrib(world_pos, vec2(0.0, 54.0), 48.0, fire_tint, 0.11, cloud_mod);                  // Fire (el:hoa)
	neb += nebula_contrib(world_pos, vec2(54.0, 18.0), 46.0, vec3(0.76, 0.57, 0.28), 0.10, cloud_mod);    // Earth (el:tho)
	neb += nebula_contrib(world_pos, vec2(32.0, -44.0), 46.0, vec3(0.85, 0.73, 0.34), 0.10, cloud_mod);   // Metal (el:kim)
	neb += nebula_contrib(world_pos, vec2(-34.0, -47.0), 46.0, vec3(0.26, 0.54, 0.88), 0.11, cloud_mod);  // Water (el:thuy)
	neb += nebula_contrib(world_pos, vec2(-53.0, 16.0), 48.0, wood_tint, 0.10, cloud_mod);                // Wood (el:moc)
	neb += nebula_contrib(world_pos, vec2(0.0, 122.0), 38.0, vec3(0.95, 0.84, 0.41), 0.11, cloud_mod);    // Light (var:quang)
	neb += nebula_contrib(world_pos, vec2(0.0, -106.0), 40.0, vec3(0.45, 0.47, 0.75), 0.11, cloud_mod);   // Darkness (var:am)
	neb += nebula_contrib(world_pos, vec2(-120.0, -37.0), 38.0, vec3(0.64, 0.45, 0.91), 0.11, cloud_mod); // Thunder (var:loi)
	col += neb;

	// 2b. Primordial Ink-Void Well at Chaos center (r < 32.5) — zero purple wash.
	float r_world = length(world_pos);
	float gate_open_f = clamp(u_gate_open, 0.0, 1.0);
	float void_mask = 1.0 - smoothstep(23.5, 32.5, r_world);
	if (void_mask > 0.001) {
		float ink_turb = fbm(world_pos * 0.048 + (warp - 0.5) * 1.15 - vec2(drift * 0.8, drift * 0.5));
		vec3 obsidian_ink = vec3(0.008, 0.012, 0.027); // #020307 deep velvety obsidian-charcoal
		float well_depth = mix(0.84, 0.56, gate_open_f) * void_mask * mix(0.82, 1.0, ink_turb);
		col = mix(col, obsidian_ink, clamp(well_depth, 0.0, 0.90));
		float mist_ring = smoothstep(0.38, 0.78, wisp) * smoothstep(32.5, 19.0, r_world) * smoothstep(5.5, 18.0, r_world);
		col += vec3(0.56, 0.63, 0.75) * (mist_ring * mix(0.042, 0.032, gate_open_f));
	}

	// 3. 2-layer parallax procedural celestial starfield (soft circular falloff).
	vec2 pan_px = u_center * safe_scale;
	vec3 stars_far = star_layer(v_local_px + pan_px * 0.03, 36.0, 0.36, 0.95, 0.34, motion, 3.7);
	vec3 stars_near = star_layer(v_local_px + pan_px * 0.07, 82.0, 0.24, 1.55, 0.56, motion, 19.1);
	float star_veil = 1.0 - void_mask * mix(0.45, 0.22, gate_open_f);
	col += (stars_far + stars_near) * star_veil;

	// 4. Screen-space antialiased (fwidth) engraved antique-brass astrolabe rings, 5-fold Wu Xing ticks,
	//    and the primordial double-line Chaos seal perimeter ring with 8-fold Bagua tick marks.
	float ring_fade = 1.0 - smoothstep(65.0, 125.0, safe_scale);
	if (ring_fade > 0.005) {
		float r = r_world;
		float px_w = max(fwidth(r), 1.0 / safe_scale);
		float half_w = 0.55 * px_w;
		float thin_w = 0.42 * px_w;
		vec3 brass = vec3(0.84, 0.64, 0.34);
		vec3 seal_silver = vec3(0.76, 0.74, 0.68);
		float tau = 6.2831853;

		// Double-line engraved primordial seal ring around Chaos perimeter (r = 31.8) + 8-fold Bagua seal ticks.
		float seal_strength = mix(1.0, 0.52, gate_open_f);
		float seal_outer = aa_line(abs(r - 31.8), half_w * 1.15, px_w) * 0.145;
		float seal_inner = aa_line(abs(r - 30.85), thin_w, px_w) * 0.085;
		float ang_bagua = atan(world_pos.y, world_pos.x);
		float arc8 = abs(fract(ang_bagua * 8.0 / tau + 0.5) - 0.5) * (tau / 8.0) * max(r, 0.001);
		float arc24 = abs(fract(ang_bagua * 24.0 / tau + 0.5) - 0.5) * (tau / 24.0) * max(r, 0.001);
		float band_seal_maj = 1.0 - smoothstep(1.35, 1.75, abs(r - 31.32));
		float band_seal_min = 1.0 - smoothstep(0.45, 0.72, abs(r - 31.32));
		float bagua_maj = aa_line(arc8, half_w * 1.05, px_w) * band_seal_maj * 0.14;
		float bagua_min = aa_line(arc24, thin_w, px_w) * band_seal_min * 0.08;
		float total_seal_a = clamp(max(max(seal_outer, seal_inner), max(bagua_maj, bagua_min)), 0.0, 0.18) * seal_strength * ring_fade;
		col = mix(col, seal_silver, total_seal_a);

		float ring_a = 0.0;
		ring_a = max(ring_a, aa_line(abs(r - 68.0), half_w, px_w) * 0.115);
		ring_a = max(ring_a, aa_line(abs(r - 94.0), half_w, px_w) * 0.115);
		// Hairline companion double-engravings for authentic astrolabe bezel craft.
		ring_a = max(ring_a, aa_line(abs(r - 95.8), thin_w, px_w) * 0.042);

		// 5-fold Wu Xing aligned angles (Fire at +PI/2 in game world space).
		float ang = atan(world_pos.y, world_pos.x) - 1.5707963;

		// 5 major Wu Xing cardinal ticks + 60 fine degree ticks on r=68 and r=94.
		float band68_maj = 1.0 - smoothstep(2.1, 2.5, abs(r - 68.0));
		float band94_maj = 1.0 - smoothstep(2.2, 2.6, abs(r - 94.0));
		float band68_min = 1.0 - smoothstep(0.85, 1.15, abs(r - 68.0));
		float band94_min = 1.0 - smoothstep(0.95, 1.25, abs(r - 94.0));

		float arc5 = abs(fract(ang * 5.0 / tau + 0.5) - 0.5) * (tau / 5.0) * max(r, 0.001);
		float arc60 = abs(fract(ang * 60.0 / tau + 0.5) - 0.5) * (tau / 60.0) * max(r, 0.001);
		float tick_maj = aa_line(arc5, half_w, px_w) * max(band68_maj, band94_maj) * 0.11;
		float tick_min = aa_line(arc60, thin_w, px_w) * max(band68_min, band94_min) * 0.068;

		// Subtle 5-fold Wu Xing meridian hairlines extending between inner/outer rings and faint outer accents.
		float inner_meridian_mask = smoothstep(32.5, 34.5, r) * (1.0 - smoothstep(92.0, 94.0, r));
		float outer_meridian_mask = smoothstep(94.0, 96.0, r) * (1.0 - smoothstep(138.0, 152.0, r));
		float meridian_a = aa_line(arc5, thin_w, px_w) * (inner_meridian_mask * 0.055 + outer_meridian_mask * 0.045);

		// Faint outer celestial azimuth ring at r = 132.
		float outer_ring_a = aa_line(abs(r - 132.0), thin_w, px_w) * 0.052;

		float total_brass_a = clamp(max(max(ring_a, max(tick_maj, tick_min)), max(meridian_a, outer_ring_a)), 0.0, 0.20) * ring_fade;
		col = mix(col, brass, total_brass_a);
	}

	COLOR = vec4(col, 1.0);
}
