shader_type canvas_item;
render_mode blend_add, unshaded;

// Procedural Parametric Ornate Xianxia Daoist Casting Mandala (Trận Pháp / Hỗn Thiên Nghi) Shader.
// Target pipeline: Godot 4.7 CanvasItem (Forward+/Mobile/Compatibility).
// Complexity: pure analytic polar/SDF sacred geometry — 0 texture reads, 0 loops, 0 dynamic branches.
// Features:
//  - Double-beveled architectural track rails with fine N*4 / N*6 / N*8 astronomical degree compass ticks
//  - Procedural ancient Daoist seal-script (Triện Thư) circular glyph inscription track (r = 0.50..0.62)
//  - Vertex node medallions & orbiting astrolabe sub-circles with rotating crosshairs & crescent brackets
//  - Inscribed tangential chord webs + layered counter-rotating filigree across 2..4 concentric rings
//  - 8 branchless tapered-brushwork inner sacred motifs (inner_motif 0..7)
//  - 6 branchless ornate outer crown/rim styles (outer_band_style 0..5)
//  - Subtle drifting luminous rune-sparks along orbital tracks (frozen under reduced_motion)
//  - Rich 3-color multi-band coloring (primary_color, accent_color, core_color)
//  - Strict radial edge fade to 0.0 at quad edges (zero box border ever) & reduced_motion calm freeze.

group_uniforms DaoArrayTimeline;
uniform float progress : hint_range(0.0, 1.0) = 0.35;
uniform float opacity : hint_range(0.0, 1.0) = 0.92;
uniform float spin_speed : hint_range(-4.0, 4.0) = 1.0;
uniform float counter_spin : hint_range(-3.0, 3.0) = 1.0;
uniform float seed : hint_range(0.0, 100.0) = 1.0;
uniform float reduced_motion : hint_range(0.0, 1.0) = 0.0;

group_uniforms DaoArrayGeometry;
uniform float symmetry_n : hint_range(3.0, 12.0) = 8.0;
uniform float inner_motif : hint_range(0.0, 7.0) = 0.0;
uniform float outer_band_style : hint_range(0.0, 5.0) = 0.0;
uniform float ring_count : hint_range(2.0, 4.0) = 2.0;
uniform float complexity : hint_range(0.0, 1.0) = 0.85;
uniform float sub_circles : hint_range(0.0, 1.0) = 0.75;

group_uniforms DaoArrayPalette;
uniform vec4 primary_color : source_color = vec4(0.84, 0.65, 0.30, 1.0);
uniform vec4 accent_color : source_color = vec4(0.95, 0.72, 0.30, 1.0);
uniform vec4 core_color : source_color = vec4(0.99, 0.94, 0.80, 1.0);

const float HALF_TURN = 3.14159265359;
const float TWO_PI = 6.28318530718;
const float REDUCED_BRIGHTNESS = 0.62;

float sq(float x) {
	return x * x;
}

vec2 rot2d(vec2 v, float a) {
	float c = cos(a);
	float s = sin(a);
	return vec2(v.x * c - v.y * s, v.x * s + v.y * c);
}

float hash11(float p) {
	return fract(sin(p * 127.1 + 311.7) * 43758.5453123);
}

void fragment() {
	float reduced = step(0.5, reduced_motion);
	float cpx = clamp(complexity, 0.0, 1.0);
	float sub_w = clamp(sub_circles, 0.0, 1.0);

	// Unscaled centered coordinates for strict outer quad radial edge guard (0.0 strictly at quad edges).
	vec2 p_raw = (UV - vec2(0.5)) * 2.0;
	float r_raw = length(p_raw);
	float edge_fade = 1.0 - smoothstep(0.84, 0.985, r_raw);

	// Progress envelope: 0.0..0.18 bloom-in expansion + ignition, 0.18..0.76 energetic spin, 0.76..1.0 dissolve-out.
	float bloom_in = smoothstep(0.0, 0.18, progress);
	float bloom_ease = 1.0 - pow(max(1.0 - bloom_in, 0.0), 2.4);
	float dissolve_out = 1.0 - smoothstep(0.76, 1.0, progress);
	float env = smoothstep(0.0, 0.10, progress) * dissolve_out;
	float ignite_surge = exp(-sq((progress - 0.16) / 0.10)) * 0.42 * (1.0 - reduced);

	// Gentle scale bloom during ignition (held calm at 0.98 under reduced_motion).
	float scale_anim = mix(mix(0.48, 1.0, bloom_ease) * mix(1.0, 1.04, smoothstep(0.76, 1.0, progress)), 0.98, reduced);
	vec2 p = p_raw / max(scale_anim, 0.01);
	float r = length(p);
	float ang = atan(p.y, p.x);

	// Integer symmetry order N in [3..12] guarantees seamless 2*PI periodicity with zero atan branch seam.
	float n_sym = clamp(floor(symmetry_n + 0.5), 3.0, 12.0);
	float seg = TWO_PI / n_sym;

	// Counter-rotating angular clocks driven by spin_speed * counter_spin (strictly frozen under reduced_motion).
	float spin_clock = mix((progress * 1.25 + TIME * 0.48) * spin_speed * counter_spin, 0.0, reduced);
	float shimmer_clock = mix(TIME * 2.1 + progress * 5.2, 0.0, reduced);
	float ang_cw = ang + spin_clock + seed * 0.37;
	float ang_ccw = ang - spin_clock * 1.18 + seed * 0.71;
	float ang_mid = ang + spin_clock * 0.62 + seed * 0.53;
	float ang_fast = ang - spin_clock * 1.38 + seed * 0.29;

	// Subtle calligraphic brush-weight modulation along angle so curves breathe like gold-ink brushwork.
	float brush_cw = 0.78 + 0.22 * cos(ang_cw * (n_sym * 2.0));
	float brush_ccw = 0.78 + 0.22 * sin(ang_ccw * (n_sym * 2.0));

	// -------------------------------------------------------------------------
	// 1. Double-Beveled Architectural Track Rails + Astronomical Degree Ticks
	// -------------------------------------------------------------------------
	float has_ring3 = smoothstep(2.4, 2.6, ring_count);
	float has_ring4 = smoothstep(3.4, 3.6, ring_count);

	// Outer major architectural rail: crisp double hairline (r = 0.640 +/- 0.014) + inner channel glow
	float o_rail_a = exp(-sq((r - 0.654) / (0.0082 * (0.88 + 0.12 * brush_cw))));
	float o_rail_b = exp(-sq((r - 0.626) / 0.0076));
	float o_rail_core = exp(-sq((r - 0.654) / 0.0036)) + exp(-sq((r - 0.626) / 0.0034)) * 0.85;
	float o_chan_mask = smoothstep(0.624, 0.631, r) * (1.0 - smoothstep(0.649, 0.656, r));
	float o_ticks_fine = pow(max(0.5 + 0.5 * cos(ang_cw * (n_sym * 6.0)), 0.0), 22.0) * o_chan_mask;
	float o_ticks_maj = pow(max(0.5 + 0.5 * cos(ang_cw * (n_sym * 2.0)), 0.0), 28.0) * smoothstep(0.618, 0.626, r) * (1.0 - smoothstep(0.654, 0.664, r));
	float o_bevel_ticks = (o_ticks_fine * 0.85 + o_ticks_maj * 1.15) * mix(0.45, 1.0, cpx);

	// Rune-track inner framing double rail (r = 0.484 +/- 0.011, CCW) + N*4 compass degree ticks
	float m_rail_a = exp(-sq((r - 0.495) / 0.0070));
	float m_rail_b = exp(-sq((r - 0.473) / 0.0068));
	float m_chan_mask = smoothstep(0.471, 0.477, r) * (1.0 - smoothstep(0.491, 0.497, r));
	float m_ticks = pow(max(0.5 + 0.5 * cos(ang_ccw * (n_sym * 4.0)), 0.0), 18.0) * m_chan_mask * mix(0.40, 1.0, cpx);

	// Inner sanctuary double rail (r = 0.415 +/- 0.012, CCW)
	float i_rail_a = exp(-sq((r - 0.427) / (0.0080 * (0.88 + 0.12 * brush_ccw))));
	float i_rail_b = exp(-sq((r - 0.403) / 0.0072));
	float i_rail_core = exp(-sq((r - 0.427) / 0.0035)) + exp(-sq((r - 0.403) / 0.0032)) * 0.80;
	float i_scallop = exp(-sq((r - 0.386) / 0.0068)) * (0.35 + 0.65 * cos(ang_ccw * (n_sym * 2.0))) * 0.48;

	// Ring 3 (Mid counter-rotating harmonic filigree rail at r = 0.322 + outer trim at r = 0.802)
	float r3_inner = exp(-sq((r - 0.322) / 0.0072)) * (0.55 + 0.45 * cos(ang_fast * (n_sym * 2.0))) * has_ring3;
	float r3_ticks = pow(max(0.5 + 0.5 * cos(ang_fast * (n_sym * 4.0)), 0.0), 20.0) * smoothstep(0.312, 0.320, r) * (1.0 - smoothstep(0.326, 0.335, r)) * has_ring3 * cpx;
	float r3_core = exp(-sq((r - 0.322) / 0.0032)) * 0.72 * has_ring3;
	float r3_outer_trim = exp(-sq((r - 0.806) / 0.0072)) * (0.52 + 0.48 * cos(ang_cw * n_sym)) * 0.62 * has_ring3;

	// Ring 4 (Inner focal aperture double-rail r = 0.205 +/- 0.009 + grand outer astronomical crown r = 0.824)
	float ap_rail_a = exp(-sq((r - 0.214) / 0.0068)) * (0.68 + 0.32 * cos(ang_cw * n_sym)) * has_ring4;
	float ap_rail_b = exp(-sq((r - 0.196) / 0.0062)) * has_ring4;
	float ap_core = exp(-sq((r - 0.214) / 0.0030)) * 0.85 * has_ring4;
	float crown_rail_a = exp(-sq((r - 0.830) / 0.0068)) * has_ring4;
	float crown_rail_b = exp(-sq((r - 0.812) / 0.0062)) * has_ring4;
	float crown_ticks = pow(max(0.5 + 0.5 * cos(ang_ccw * (n_sym * 8.0)), 0.0), 22.0) * smoothstep(0.810, 0.816, r) * (1.0 - smoothstep(0.826, 0.833, r)) * has_ring4 * cpx;

	float ring_body = (o_rail_a * 0.95 + o_rail_b * 0.82) + (i_rail_a * 0.90 + i_rail_b * 0.78) + (m_rail_a + m_rail_b) * 0.56 + i_scallop + r3_outer_trim;
	float ring_accent = o_bevel_ticks * 0.95 + m_ticks * 0.90 + r3_inner * 0.88 + r3_ticks * 0.90 + (ap_rail_a + ap_rail_b * 0.75) * 0.82 + (crown_rail_a + crown_rail_b) * 0.62 + crown_ticks * 0.95;
	float ring_core = o_rail_core * 0.78 + i_rail_core * 0.72 + r3_core + ap_core + o_ticks_maj * 0.55;

	// -------------------------------------------------------------------------
	// 2. Procedural Ancient Daoist Rune-Script Band (r = 0.50 .. 0.62)
	//    N*3 segmented seal-script (Triện Thư) cells, 0 texture reads, razor crisp
	// -------------------------------------------------------------------------
	float rune_cells = n_sym * 3.0;
	float rune_u = fract((ang_mid / TWO_PI) * rune_cells);
	float rune_id = floor(mod((ang_mid / TWO_PI) * rune_cells, rune_cells));
	float gx = (rune_u - 0.5) * 2.0;
	float gy = (r - 0.560) / 0.056;
	float glyph_mask = (1.0 - smoothstep(0.68, 0.84, abs(gx))) * (1.0 - smoothstep(0.76, 0.94, abs(gy)));

	// Deterministic per-cell glyph stroke switches
	float h1 = hash11(rune_id + seed * 13.7 + n_sym * 3.1);
	float h2 = hash11(rune_id * 1.73 + seed * 29.3 + inner_motif * 5.3);
	float h3 = hash11(rune_id * 2.41 + seed * 47.1 + outer_band_style * 7.7);
	float h4 = hash11(rune_id * 3.19 + seed * 61.9 + 17.3);

	// Crisp seal-script strokes (horizontal lintels, vertical pillars, stepped hook, diagonal slash, seal square)
	float s_top = exp(-sq((gy - 0.52) / 0.145)) * step(abs(gx), 0.60) * step(0.24, h1);
	float s_mid = exp(-sq(gy / 0.145)) * step(abs(gx), mix(0.36, 0.62, step(0.5, h2))) * step(0.32, fract(h1 + h2));
	float s_bot = exp(-sq((gy + 0.52) / 0.145)) * step(abs(gx), 0.58) * step(0.28, h3);
	float v_pos = mix(0.0, mix(-0.34, 0.34, step(0.5, h2)), step(0.42, h4));
	float s_vert = exp(-sq((gx - v_pos) / 0.150)) * step(abs(gy), 0.66) * step(0.18, h2);
	float s_twin_v = exp(-sq((abs(gx) - 0.42) / 0.135)) * step(abs(gy), 0.54) * step(0.56, h1);
	float diag_sgn = mix(-1.0, 1.0, step(0.5, h3));
	float s_diag = exp(-sq((gx * 0.82 + gy * 0.68 * diag_sgn) / 0.155)) * step(abs(gx), 0.52) * step(abs(gy), 0.58) * step(0.48, h4);
	float s_box = exp(-sq((max(abs(gx), abs(gy - 0.14)) - 0.34) / 0.125)) * step(0.58, fract(h2 + h3));

	float rune_raw = clamp(max(max(s_top, s_mid), max(s_bot, max(s_vert, max(s_twin_v, max(s_diag, s_box))))), 0.0, 1.0);
	float rune_div = exp(-sq((abs(gx) - 0.94) / 0.095)) * exp(-sq(gy / 0.24)) * 0.72;
	float rune_weight = mix(0.42, 1.0, cpx);
	float rune_acc = (rune_raw * glyph_mask * 1.08 + rune_div * 0.65) * rune_weight;
	float rune_core = pow(max(rune_raw, 0.0), 2.4) * glyph_mask * 0.62 * rune_weight;

	// -------------------------------------------------------------------------
	// 3. Vertex Node Medallions, Orbiting Astrolabe Sub-Circles & Tangential Chords
	// -------------------------------------------------------------------------
	float a_node_o = mod(ang_cw + seg * 0.5, seg) - seg * 0.5;
	vec2 pv_o = vec2(r * cos(a_node_o) - 0.640, r * sin(a_node_o));
	float d_vo = length(pv_o);
	float rad_o = mix(0.026, 0.064, sub_w);
	float sub_ring_o1 = exp(-sq((d_vo - rad_o) / 0.0075)) * smoothstep(0.12, 0.45, sub_w);
	float sub_ring_o2 = exp(-sq((d_vo - rad_o * 0.64) / 0.0058)) * smoothstep(0.40, 0.75, sub_w) * 0.82;
	vec2 pvr_o = rot2d(pv_o, spin_clock * 1.65 + seed);
	float sub_cross_o = (exp(-sq(abs(pvr_o.x) / 0.0045)) + exp(-sq(abs(pvr_o.y) / 0.0045))) * (1.0 - smoothstep(rad_o * 0.62, rad_o * 0.88, d_vo)) * smoothstep(0.45, 0.85, sub_w) * 0.75;
	float sub_cres_o = exp(-sq((length(pv_o - vec2(rad_o * 0.28, 0.0)) - rad_o * 1.18) / 0.0060)) * smoothstep(-0.005, 0.015, pv_o.x) * smoothstep(0.55, 0.90, sub_w) * 0.85;
	float sub_pearl_o = exp(-sq(d_vo / mix(0.016, 0.019, sub_w)));

	// Inner counter-rotating orbit vertex medallions (at r = 0.415, half-phase offset)
	float a_node_i = mod(ang_ccw + seg * 0.5, seg) - seg * 0.5;
	vec2 pv_i = vec2(r * cos(a_node_i) - 0.415, r * sin(a_node_i));
	float d_vi = length(pv_i);
	float rad_i = mix(0.018, 0.042, sub_w);
	float sub_ring_i = exp(-sq((d_vi - rad_i) / 0.0062)) * smoothstep(0.20, 0.55, sub_w) * 0.88;
	float sub_pearl_i = exp(-sq(d_vi / 0.0135)) * 0.92;

	// Inscribed tangential architectural chord web connecting outer vertices (r = 0.42..0.64)
	float chord_ap1 = 0.640 * cos(seg * 0.5);
	float chord_d1 = r * cos(a_node_o);
	float chord_band = smoothstep(0.415, 0.440, r) * (1.0 - smoothstep(0.625, 0.650, r));
	float chord_line1 = exp(-sq((chord_d1 - chord_ap1) / 0.0068)) * chord_band * 0.62 * mix(0.35, 1.0, cpx);
	float a_node_o2 = mod(ang_cw, seg) - seg * 0.5;
	float chord_d2 = r * cos(a_node_o2);
	float chord_line2 = exp(-sq((chord_d2 - chord_ap1 * 0.86) / 0.0062)) * chord_band * 0.48 * cpx;

	float astro_acc = clamp(sub_ring_o1 + sub_ring_o2 + sub_cross_o + sub_cres_o + sub_ring_i + chord_line1 + chord_line2, 0.0, 1.85);
	float astro_core = clamp(sub_pearl_o * 1.10 + sub_pearl_i * 0.90 + sub_ring_o1 * 0.35 + sub_cross_o * 0.45, 0.0, 1.50);

	// -------------------------------------------------------------------------
	// 4. Outer Rim Ornament Band (r ~ 0.67..0.815), 6 branchless styles (0..5)
	// -------------------------------------------------------------------------
	float sect_phase = fract((ang_cw / TWO_PI) * n_sym);
	float sect_idx = floor(mod((ang_cw / TWO_PI) * n_sym, n_sym));
	float sect_d = abs(sect_phase - 0.5) * 2.0;

	// Style 0: Classical 3-Bar Bagua Trigram Dashes + Diamond Cartouche Dividers
	float bar_ang_mask = 1.0 - smoothstep(0.54, 0.68, sect_d);
	float center_gap = smoothstep(0.08, 0.19, sect_d);
	float b1_broken = step(0.0, sin(sect_idx * 1.5707963 + 0.35 + seed * 0.13));
	float b2_broken = step(0.0, cos(sect_idx * 2.3561945 + 0.75 + seed * 0.19));
	float b3_broken = step(0.0, sin(sect_idx * 3.1415926 + 1.15 + seed * 0.23));
	float bar_inner = exp(-sq((r - 0.692) / 0.0092)) * mix(1.0, center_gap, b1_broken);
	float bar_mid = exp(-sq((r - 0.736) / 0.0092)) * mix(1.0, center_gap, b2_broken);
	float bar_outer = exp(-sq((r - 0.780) / 0.0092)) * mix(1.0, center_gap, b3_broken);
	float div_diamond = exp(-sq((abs(r - 0.736) / 0.036 + (1.0 - sect_d) / 0.16 - 0.85) / 0.18)) * smoothstep(0.76, 0.92, sect_d);
	float divider_pip = exp(-sq((r - 0.736) / 0.015)) * smoothstep(0.86, 0.96, sect_d) * 0.88;
	float ob0_body = (bar_inner + bar_mid + bar_outer) * bar_ang_mask + div_diamond * 0.65;
	float ob0_acc = divider_pip * 1.10 + bar_mid * bar_ang_mask * 0.68 + div_diamond * 0.72;

	// Style 1: Orbiting Constellation Star-Beads & Interlaced Celestial Arcs
	float arc_line1 = exp(-sq((r - (0.734 + 0.022 * sin(ang_cw * n_sym))) / 0.0072)) * 0.78;
	float arc_line2 = exp(-sq((r - (0.734 - 0.022 * sin(ang_cw * n_sym))) / 0.0072)) * 0.70;
	float star_bead_main = exp(-sq((r - 0.734) / 0.018)) * exp(-sq(sect_d / 0.15));
	float star_bead_cross = (exp(-sq((r - 0.734) / 0.038)) * exp(-sq(sect_d / 0.055)) + exp(-sq((r - 0.734) / 0.0075)) * exp(-sq(sect_d / 0.34))) * 0.92;
	float star_bead_div = exp(-sq((r - 0.778) / 0.014)) * smoothstep(0.84, 0.98, sect_d) * 0.92;
	float ob1_body = arc_line1 + star_bead_main * 1.10 + star_bead_cross;
	float ob1_acc = arc_line2 * 1.10 + star_bead_main * 1.25 + star_bead_div * 1.15;

	// Style 2: Double-Layered Scalloped Cloud / Lotus-Petal Filigree Crest
	float scallop_curve = pow(max(0.5 + 0.5 * cos(ang_cw * n_sym), 0.0), 0.62);
	float scallop_r = 0.696 + 0.088 * scallop_curve;
	float scallop_rim = exp(-sq((r - scallop_r) / (0.0105 * brush_cw)));
	float scallop_bevel = exp(-sq((r - (scallop_r - 0.017)) / 0.0068)) * 0.78;
	float scallop_inner = exp(-sq((r - (0.674 + 0.052 * scallop_curve)) / 0.0078)) * 0.65;
	float scallop_pearl = exp(-sq((r - 0.732) / 0.016)) * exp(-sq(sect_d / 0.18)) * 1.05;
	float ob2_body = scallop_rim * 1.05 + scallop_inner;
	float ob2_acc = scallop_bevel + scallop_pearl + scallop_rim * 0.45;

	// Style 3: Razor Sword-Tip / Sawtooth Radiant Spikes + Twin Fuller Grooves
	float spike_r = 0.678 + 0.122 * (1.0 - sect_d);
	float spike_edge = exp(-sq((r - spike_r) / 0.0095));
	float spike_inner = exp(-sq((r - (spike_r - 0.018)) / 0.0065)) * 0.75;
	float spike_spine = exp(-sq(sect_d / 0.065)) * smoothstep(0.672, 0.695, r) * (1.0 - smoothstep(0.788, 0.808, r)) * 0.95;
	float spike_tip = exp(-sq((r - 0.798) / 0.018)) * exp(-sq(sect_d / 0.10)) * 1.22;
	float ob3_body = spike_edge * 1.12 + spike_spine * 0.82;
	float ob3_acc = spike_inner + spike_tip + spike_spine * 0.65;

	// Style 4: Double-Engraved Runic Key-Fret (Huiwen) / Seal Notches
	float fret_hi = smoothstep(0.35, 0.47, sect_d);
	float fret_r = mix(0.696, 0.774, fret_hi);
	float fret_r2 = mix(0.716, 0.754, fret_hi);
	float fret_horiz = exp(-sq((r - fret_r) / 0.0092)) + exp(-sq((r - fret_r2) / 0.0062)) * 0.62;
	float fret_vert = exp(-sq((sect_d - 0.41) / 0.062)) * smoothstep(0.688, 0.700, r) * (1.0 - smoothstep(0.770, 0.782, r)) * 1.05;
	float fret_frame = (exp(-sq((r - 0.674) / 0.0062)) + exp(-sq((r - 0.796) / 0.0062))) * 0.65;
	float ob4_body = fret_horiz + fret_vert + fret_frame;
	float ob4_acc = fret_horiz * 0.65 + fret_vert * 0.95;

	// Style 5: Braided Flowing Flame-Lick / Ocean-Wave Outer Rim
	float wave_phase = mix(spin_clock * 1.10, 0.0, reduced);
	float wave1_r = 0.726 + 0.050 * sin(ang_cw * n_sym + wave_phase);
	float wave2_r = 0.738 + 0.044 * cos(ang_cw * (n_sym * 2.0) - wave_phase * 1.25);
	float wave1 = exp(-sq((r - wave1_r) / (0.0105 * brush_cw)));
	float wave2 = exp(-sq((r - wave2_r) / 0.0085)) * 0.90;
	float wave_crest = exp(-sq((r - 0.774) / 0.015)) * pow(max(0.5 + 0.5 * sin(ang_cw * n_sym + wave_phase), 0.0), 4.0) * 1.05;
	float ob5_body = wave1 + wave2 * 0.68;
	float ob5_acc = wave2 * 1.05 + wave_crest;

	// Branchless normalized Gaussian blend across outer_band_style 0..5
	float ow0 = exp(-sq((outer_band_style - 0.0) / 0.30));
	float ow1 = exp(-sq((outer_band_style - 1.0) / 0.30));
	float ow2 = exp(-sq((outer_band_style - 2.0) / 0.30));
	float ow3 = exp(-sq((outer_band_style - 3.0) / 0.30));
	float ow4 = exp(-sq((outer_band_style - 4.0) / 0.30));
	float ow5 = exp(-sq((outer_band_style - 5.0) / 0.30));
	float ow_inv = 1.0 / max(ow0 + ow1 + ow2 + ow3 + ow4 + ow5, 0.0001);

	float outer_band_body = (ob0_body * ow0 + ob1_body * ow1 + ob2_body * ow2 + ob3_body * ow3 + ob4_body * ow4 + ob5_body * ow5) * ow_inv;
	float outer_band_acc = (ob0_acc * ow0 + ob1_acc * ow1 + ob2_acc * ow2 + ob3_acc * ow3 + ob4_acc * ow4 + ob5_acc * ow5) * ow_inv;

	// -------------------------------------------------------------------------
	// 5. Richer Inner Sacred Geometry (r <= 0.415), 8 branchless motifs (0..7)
	//    Dual-stroke filigree, tapered brushwork, counter-rotating frames & veins
	// -------------------------------------------------------------------------
	float inside_inner = 1.0 - smoothstep(0.408, 0.432, r);
	float a_fold1 = mod(ang_ccw, seg) - seg * 0.5;
	float a_fold2 = mod(ang_ccw + seg * 0.5, seg) - seg * 0.5;
	float a_fold_cw = mod(ang_cw, seg) - seg * 0.5;
	float poly_d1 = r * cos(a_fold1);
	float poly_d2 = r * cos(a_fold2);
	float poly_dcw = r * cos(a_fold_cw);
	float apothem = 0.376 * cos(HALF_TURN / n_sym);

	// Motif 0: Grand Double-Beveled Overlapping N-gon Daoist Star + Counter-Rotating Core Polygon
	float m0_l1 = (exp(-sq((poly_d1 - apothem) / (0.0102 * brush_ccw))) + exp(-sq((poly_d1 - (apothem - 0.018)) / 0.0062)) * 0.72) * inside_inner;
	float m0_l2 = (exp(-sq((poly_d2 - apothem) / (0.0102 * brush_ccw))) + exp(-sq((poly_d2 - (apothem - 0.018)) / 0.0062)) * 0.72) * inside_inner;
	float m0_in = exp(-sq((poly_dcw - apothem * 0.58) / 0.0085)) * 0.85 * inside_inner;
	float m0_xstar = exp(-sq((poly_d1 - apothem) / 0.0055)) * exp(-sq((poly_d2 - apothem) / 0.018)) * 1.35 * inside_inner;
	float m0_body = clamp(m0_l1 + m0_l2, 0.0, 1.50);
	float m0_core = clamp(exp(-sq((poly_d1 - apothem) / 0.0042)) + exp(-sq((poly_d2 - apothem) / 0.0042)) + m0_xstar, 0.0, 1.45) * inside_inner;
	float m0_acc = clamp(m0_in * 1.25 + (m0_l1 + m0_l2) * 0.30, 0.0, 1.40);

	// Motif 1: Dual-Tier Blooming N-Petal Sacred Lotus Mandala + Calyx Veins & Stamen Crown
	float lotus_r1 = 0.212 + 0.166 * pow(max(0.5 + 0.5 * cos(ang_ccw * n_sym), 0.0), 0.70);
	float lotus_r2 = 0.118 + 0.140 * pow(max(0.5 + 0.5 * cos(ang_cw * n_sym + HALF_TURN), 0.0), 0.82);
	float m1_p1 = (exp(-sq((r - lotus_r1) / (0.0105 * brush_ccw))) + exp(-sq((r - (lotus_r1 - 0.017)) / 0.0062)) * 0.68) * inside_inner;
	float m1_p2 = exp(-sq((r - lotus_r2) / 0.0095)) * inside_inner;
	float m1_vein = pow(max(0.5 + 0.5 * cos(ang_ccw * n_sym), 0.0), 14.0) * smoothstep(0.07, 0.14, r) * (1.0 - smoothstep(lotus_r1 - 0.012, lotus_r1 + 0.015, r)) * 0.88;
	float m1_stamen = exp(-sq((r - 0.135) / 0.010)) * pow(max(0.5 + 0.5 * cos(ang_cw * (n_sym * 2.0)), 0.0), 8.0) * 1.10;
	float m1_body = clamp(m1_p1 + m1_p2 * 0.75 + m1_vein * 0.70, 0.0, 1.50);
	float m1_core = clamp(exp(-sq((r - lotus_r1) / 0.0044)) + exp(-sq((r - lotus_r2) / 0.0044)) * 0.80 + m1_stamen * 0.65, 0.0, 1.38) * inside_inner;
	float m1_acc = clamp(m1_p2 * 1.18 + m1_vein * 1.25 + m1_stamen * 1.05, 0.0, 1.45);

	// Motif 2: Celestial Sun-and-Moon Eclipse Astrolabe Halo + Ecliptic Axis Crosshair
	vec2 pe = rot2d(p, -spin_clock * 1.12 + seed * 0.71);
	float sun_ring = (exp(-sq((r - 0.296) / 0.0105)) + exp(-sq((r - 0.276) / 0.0065)) * 0.72) * inside_inner;
	float moon_r = length(pe - vec2(0.088, 0.0));
	float moon_arc = (exp(-sq((moon_r - 0.232) / 0.0105)) + exp(-sq((moon_r - 0.214) / 0.0060)) * 0.65) * (1.0 - smoothstep(0.305, 0.342, r));
	float eclipse_flare = exp(-sq(length(pe - vec2(-0.296, 0.0)) / 0.056)) * 1.35;
	float corona = pow(max(0.5 + 0.5 * cos(ang_ccw * n_sym), 0.0), 7.0) * smoothstep(0.285, 0.312, r) * (1.0 - smoothstep(0.375, 0.415, r)) * 0.92;
	float ecliptic_axis = (exp(-sq(abs(pe.y) / 0.0055)) + exp(-sq(abs(pe.x) / 0.0055)) * 0.65) * (1.0 - smoothstep(0.28, 0.37, r)) * 0.70;
	float m2_body = clamp(sun_ring + moon_arc * 0.85 + corona * 0.85, 0.0, 1.50);
	float m2_core = clamp(exp(-sq((r - 0.296) / 0.0046)) + eclipse_flare + ecliptic_axis * 0.55, 0.0, 1.50) * inside_inner;
	float m2_acc = clamp(moon_arc * 1.20 + corona * 1.25 + ecliptic_axis * 0.85, 0.0, 1.45);

	// Motif 3: Concentric Guqin/Bell Harmonic Resonance Mandala + Crossed Tensioned Chords
	float ac_w1 = 0.140 + 0.013 * sin(ang_ccw * n_sym);
	float ac_w2 = 0.252 + 0.015 * cos(ang_cw * n_sym);
	float ac_w3 = 0.352 + 0.013 * sin(ang_ccw * n_sym);
	float m3_rings = (exp(-sq((r - ac_w1) / 0.0090)) + exp(-sq((r - ac_w2) / 0.0098)) + exp(-sq((r - ac_w3) / 0.0090))) * inside_inner;
	float m3_nodes = exp(-sq((r - 0.252) / 0.020)) * pow(max(0.5 + 0.5 * cos(ang_ccw * n_sym), 0.0), 14.0) * 1.40;
	float m3_chords_h = (exp(-sq((abs(pe.y) - 0.055) / 0.0048)) + exp(-sq((abs(pe.y) - 0.120) / 0.0048)) + exp(-sq((abs(pe.y) - 0.185) / 0.0045))) * (1.0 - smoothstep(0.32, 0.37, r)) * 0.68;
	float m3_chords_v = exp(-sq((abs(pe.x) - 0.095) / 0.0045)) * (1.0 - smoothstep(0.30, 0.35, r)) * 0.48;
	float m3_body = clamp(m3_rings * 0.90 + m3_chords_h * 0.65, 0.0, 1.45);
	float m3_core = clamp(m3_nodes + exp(-sq((r - ac_w2) / 0.0044)) * 0.80, 0.0, 1.40) * inside_inner;
	float m3_acc = clamp(m3_nodes * 1.25 + m3_chords_h * 0.95 + m3_chords_v * 0.85, 0.0, 1.45);

	// Motif 4: Sharp Razor Sword-Cross / Bladed Sovereign Crest + Cross-Guard Filigree
	float blade_perp = r * abs(sin(a_fold1));
	float blade_w = 0.038 * (1.0 - smoothstep(0.14, 0.405, r)) * smoothstep(0.03, 0.10, r);
	float blade_mask = smoothstep(0.04, 0.10, r) * (1.0 - smoothstep(0.382, 0.412, r));
	float m4_spine = exp(-sq(blade_perp / 0.0048)) * blade_mask;
	float m4_edge = exp(-sq((blade_perp - blade_w) / 0.0072)) * blade_mask;
	float m4_guard = (exp(-sq((r - 0.155) / 0.0092)) + exp(-sq((r - 0.136) / 0.0058)) * 0.70) * (0.65 + 0.35 * cos(ang_ccw * n_sym));
	float m4_chord = exp(-sq((poly_d2 - apothem * 0.72) / 0.0072)) * 0.72 * inside_inner;
	float m4_body = clamp(m4_edge * 1.08 + m4_spine * 0.85 + m4_guard * 0.92, 0.0, 1.50);
	float m4_core = clamp(m4_spine * 1.32 + exp(-sq((r - 0.155) / 0.0042)) * 0.85, 0.0, 1.42);
	float m4_acc = clamp(m4_edge * 0.98 + m4_chord * 1.20 + m4_guard * 0.72, 0.0, 1.45);

	// Motif 5: Triple-Nested Crystalline Diamond / Frost-Hex Lattice Web
	float m5_outer = (exp(-sq((poly_d1 - apothem * 0.96) / 0.0095)) + exp(-sq((poly_d1 - apothem * 0.88) / 0.0058)) * 0.65) * inside_inner;
	float m5_inner = exp(-sq((poly_d2 - apothem * 0.56) / 0.0088)) * inside_inner;
	float m5_core_hex = exp(-sq((poly_dcw - apothem * 0.34) / 0.0072)) * 0.85 * inside_inner;
	float rib_perp = r * abs(sin(a_fold2));
	float m5_ribs = exp(-sq(rib_perp / 0.0062)) * smoothstep(0.05, 0.11, r) * (1.0 - smoothstep(0.36, 0.40, r));
	float m5_frost = exp(-sq((sin(r * 38.0 - abs(a_fold2) * 9.0)) / 0.19)) * smoothstep(0.14, 0.20, r) * (1.0 - smoothstep(0.32, 0.38, r)) * 0.62;
	float m5_body = clamp(m5_outer + m5_inner * 0.88 + m5_ribs * 0.88, 0.0, 1.50);
	float m5_core = clamp(exp(-sq((poly_d1 - apothem * 0.96) / 0.0044)) + m5_ribs * 0.92, 0.0, 1.38) * inside_inner;
	float m5_acc = clamp(m5_inner * 1.15 + m5_core_hex * 1.15 + m5_frost * 1.32, 0.0, 1.48);

	// Motif 6: Swirling Calligraphic Spiral Taiji / Twin-Dragon Vortex Current
	float spiral_arms = max(2.0, floor(n_sym * 0.5 + 0.5));
	float sp_mask = smoothstep(0.06, 0.13, r) * (1.0 - smoothstep(0.355, 0.412, r));
	float sp_phase = ang_ccw * spiral_arms + r * 15.2;
	float sp_a = pow(max(0.5 + 0.5 * cos(sp_phase), 0.0), 5.5) * sp_mask;
	float sp_edge = exp(-sq((cos(sp_phase) - 0.52) / 0.14)) * sp_mask * 0.72;
	float sp_b = pow(max(0.5 + 0.5 * cos(sp_phase + HALF_TURN), 0.0), 6.2) * sp_mask;
	float taiji_core = exp(-sq((r - 0.125) / 0.0095)) + exp(-sq((r - 0.106) / 0.0055)) * 0.65;
	float m6_body = clamp(sp_a * 1.12 + sp_edge * 0.82 + taiji_core * 0.88, 0.0, 1.50);
	float m6_core = clamp(pow(max(sp_a, 0.0), 2.2) * 1.15 + exp(-sq((r - 0.125) / 0.0044)) * 0.92, 0.0, 1.38);
	float m6_acc = clamp(sp_b * 1.38 + sp_edge * 0.95 + taiji_core * 0.58, 0.0, 1.48);

	// Motif 7: Imperial Seal / Triple-Nested Huiwen Labyrinth Key-Frame Geometry
	vec2 qs = rot2d(p, -spin_clock * 0.82 + seed * 0.71);
	float ch = max(abs(qs.x), abs(qs.y));
	float ch_min = min(abs(qs.x), abs(qs.y));
	float seal_gap = smoothstep(0.032, 0.060, ch_min);
	float m7_f1 = (exp(-sq((ch - 0.292) / 0.0102)) + exp(-sq((ch - 0.272) / 0.0062)) * 0.72) * inside_inner;
	float m7_f2 = exp(-sq((ch - 0.206) / 0.0095)) * mix(0.22, 1.0, seal_gap) * inside_inner;
	float m7_f3 = exp(-sq((ch - 0.118) / 0.0088)) * inside_inner;
	float corner_box = exp(-sq((max(abs(abs(qs.x) - 0.244), abs(abs(qs.y) - 0.244)) - 0.044) / 0.0078)) * inside_inner;
	float seal_diag = exp(-sq(abs(abs(qs.x) - abs(qs.y)) / 0.0072)) * smoothstep(0.06, 0.11, ch) * (1.0 - smoothstep(0.26, 0.30, ch)) * 0.72;
	float m7_body = clamp(m7_f1 + m7_f2 * 0.88 + m7_f3 * 0.85, 0.0, 1.50);
	float m7_core = clamp(exp(-sq((ch - 0.292) / 0.0044)) + exp(-sq((ch - 0.118) / 0.0044)) * 0.88, 0.0, 1.38) * inside_inner;
	float m7_acc = clamp(m7_f2 * 1.10 + corner_box * 1.25 + seal_diag * 1.05, 0.0, 1.48);

	// Branchless normalized Gaussian blend across inner_motif 0..7
	float mw0 = exp(-sq((inner_motif - 0.0) / 0.30));
	float mw1 = exp(-sq((inner_motif - 1.0) / 0.30));
	float mw2 = exp(-sq((inner_motif - 2.0) / 0.30));
	float mw3 = exp(-sq((inner_motif - 3.0) / 0.30));
	float mw4 = exp(-sq((inner_motif - 4.0) / 0.30));
	float mw5 = exp(-sq((inner_motif - 5.0) / 0.30));
	float mw6 = exp(-sq((inner_motif - 6.0) / 0.30));
	float mw7 = exp(-sq((inner_motif - 7.0) / 0.30));
	float mw_inv = 1.0 / max(mw0 + mw1 + mw2 + mw3 + mw4 + mw5 + mw6 + mw7, 0.0001);

	float motif_body = (m0_body * mw0 + m1_body * mw1 + m2_body * mw2 + m3_body * mw3 + m4_body * mw4 + m5_body * mw5 + m6_body * mw6 + m7_body * mw7) * mw_inv;
	float motif_core = (m0_core * mw0 + m1_core * mw1 + m2_core * mw2 + m3_core * mw3 + m4_core * mw4 + m5_core * mw5 + m6_core * mw6 + m7_core * mw7) * mw_inv;
	float motif_acc = (m0_acc * mw0 + m1_acc * mw1 + m2_acc * mw2 + m3_acc * mw3 + m4_acc * mw4 + m5_acc * mw5 + m6_acc * mw6 + m7_acc * mw7) * mw_inv;

	// -------------------------------------------------------------------------
	// 6. Floating Luminous Rune-Sparks, Focal Crosshair & Directional Qi Spokes
	// -------------------------------------------------------------------------
	float pulse = mix(0.82 + 0.18 * sin(TIME * 6.2 + progress * 9.0 + seed), 0.88, reduced);
	float spokes_major = pow(max(0.5 + 0.5 * cos(ang_cw * n_sym), 0.0), 10.0) * smoothstep(0.05, 0.22, r) * (1.0 - smoothstep(0.46, 0.84, r));
	float spokes_minor = pow(max(0.5 + 0.5 * cos(ang_ccw * n_sym + HALF_TURN / n_sym), 0.0), 12.0) * smoothstep(0.08, 0.26, r) * (1.0 - smoothstep(0.42, 0.72, r)) * 0.58;
	float qi_spokes = (spokes_major + spokes_minor) * 0.42 * pulse;

	// Drifting luminous dust / rune-sparks orbiting two tracks (strictly frozen under reduced_motion)
	float spk_cells = n_sym * 4.0;
	float spk_ang1 = ang_cw + shimmer_clock * 0.35;
	float spk_u1 = fract((spk_ang1 / TWO_PI) * spk_cells) - 0.5;
	float spk_id1 = floor(mod((spk_ang1 / TWO_PI) * spk_cells, spk_cells));
	float spk_r1 = 0.560 + (hash11(spk_id1 + seed * 7.3) - 0.5) * 0.082;
	float spk_tw1 = 0.45 + 0.55 * sin(shimmer_clock * 2.6 + spk_id1 * 2.13 + seed);
	float spark_1 = exp(-sq((r - spk_r1) / 0.011)) * exp(-sq(spk_u1 / 0.11)) * spk_tw1 * step(0.35, hash11(spk_id1 * 3.7 + seed));

	float spk_ang2 = ang_ccw - shimmer_clock * 0.42;
	float spk_u2 = fract((spk_ang2 / TWO_PI) * spk_cells) - 0.5;
	float spk_id2 = floor(mod((spk_ang2 / TWO_PI) * spk_cells, spk_cells));
	float spk_r2 = 0.742 + (hash11(spk_id2 + seed * 19.1) - 0.5) * 0.075;
	float spk_tw2 = 0.45 + 0.55 * cos(shimmer_clock * 3.1 + spk_id2 * 1.77 + seed);
	float spark_2 = exp(-sq((r - spk_r2) / 0.011)) * exp(-sq(spk_u2 / 0.11)) * spk_tw2 * step(0.40, hash11(spk_id2 * 5.1 + seed));
	float rune_sparks = (spark_1 + spark_2) * mix(0.45, 1.0, cpx) * 0.92;

	// Crisp central focal crosshair & luminous aperture jewel
	vec2 pf = rot2d(p, spin_clock * 1.45 + seed * 0.5);
	float focal_cross = (exp(-sq(abs(pf.x) / 0.0045)) + exp(-sq(abs(pf.y) / 0.0045))) * (1.0 - smoothstep(0.055, 0.115, r)) * 0.85;
	float center_jewel = exp(-sq(r / 0.078)) * (0.70 + 0.30 * pulse);
	float radial_bed = exp(-sq(r / 0.54)) * 0.15;

	// Compose rich 3-color multi-band luminous additive Daoist pigment:
	// - primary_color: architectural double-bevel rails, outer rim structure, primary motif strokes
	// - accent_color:  distinct contrasting hue for seal-script runes, astrolabe medallions, chord web, filigree & sparks
	// - core_color:    incandescent highlights at rail cores, vertex pearls, hot intersections & focal jewel
	vec3 mid_glow = primary_color.rgb * (ring_body + outer_band_body * 0.90 + motif_body * 0.86 + qi_spokes + radial_bed);
	vec3 acc_glow = accent_color.rgb * (ring_accent * 0.92 + rune_acc * 1.05 + astro_acc * 0.96 + outer_band_acc * 0.72 + motif_acc * 0.78 + rune_sparks * 0.90 + spokes_minor * 0.42 * pulse);
	vec3 hot_glow = core_color.rgb * (ring_core + rune_core * 0.75 + astro_core * 0.85 + outer_band_body * 0.32 + motif_core * 0.84 + focal_cross * 0.75 + center_jewel * 0.72 + rune_sparks * 0.55 + ignite_surge * (ring_core + astro_core + motif_core + center_jewel));

	float calm_mult = mix(1.0, REDUCED_BRIGHTNESS, reduced);
	vec3 final_rgb = (mid_glow + acc_glow + hot_glow) * env * calm_mult * edge_fade;
	float final_a = clamp(opacity * env * edge_fade, 0.0, 1.0);
	COLOR = vec4(final_rgb * final_a, final_a * COLOR.a);
}
