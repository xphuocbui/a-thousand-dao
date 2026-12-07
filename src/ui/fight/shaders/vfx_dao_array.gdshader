shader_type canvas_item;
render_mode blend_add, unshaded;

// Procedural Parametric Daoist Sacred-Geometry Casting Mandala (Trận Pháp) Shader.
// Target pipeline: Godot 4.7 CanvasItem (Forward+/Mobile/Compatibility).
// Complexity: analytic polar/SDF sacred geometry — 0 texture reads, 0 loops, 0 dynamic branches.
// Supports 3..12-fold rotational symmetry, 8 distinct branchless inner sacred motifs, 6 distinct
// branchless outer rim ornament styles, 2..4 counter-rotating concentric luminous rings, signed
// counter_spin multiplier for telescoping magnifier stages, 3-harmonic color palette (primary,
// accent, core), smooth bloom-in/spin/dissolve-out, strict radial edge fade to 0.0 at quad edges
// (zero box border ever), and reduced_motion freeze + 0.62x calm luminance.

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

void fragment() {
	float reduced = step(0.5, reduced_motion);

	// Unscaled centered coordinates for strict outer quad radial edge guard (0.0 strictly at quad edges).
	vec2 p_raw = (UV - vec2(0.5)) * 2.0;
	float r_raw = length(p_raw);
	float edge_fade = 1.0 - smoothstep(0.84, 0.98, r_raw);

	// Progress envelope: 0.0..0.18 bloom-in expansion + ignition, 0.18..0.76 energetic spin, 0.76..1.0 dissolve-out.
	float bloom_in = smoothstep(0.0, 0.18, progress);
	float bloom_ease = 1.0 - pow(1.0 - bloom_in, 2.4);
	float dissolve_out = 1.0 - smoothstep(0.76, 1.0, progress);
	float env = smoothstep(0.0, 0.10, progress) * dissolve_out;
	float ignite_surge = exp(-sq((progress - 0.16) / 0.10)) * 0.44 * (1.0 - reduced);

	// Gentle scale bloom during ignition (held calm at 0.98 under reduced_motion).
	float scale_anim = mix(mix(0.48, 1.0, bloom_ease) * mix(1.0, 1.05, smoothstep(0.76, 1.0, progress)), 0.98, reduced);
	vec2 p = p_raw / max(scale_anim, 0.01);
	float r = length(p);
	float ang = atan(p.y, p.x);

	// Integer symmetry order N in [3..12] ensures seamless 2*PI periodicity with zero atan branch seam.
	float n_sym = clamp(floor(symmetry_n + 0.5), 3.0, 12.0);
	float seg = TWO_PI / n_sym;

	// Counter-rotating angular clocks driven by spin_speed * counter_spin (strictly frozen under reduced_motion).
	float spin_clock = mix((progress * 3.2 + TIME * 1.15) * spin_speed * counter_spin, 0.0, reduced);
	float ang_cw = ang + spin_clock + seed * 0.37;
	float ang_ccw = ang - spin_clock * 1.35 + seed * 0.71;
	float ang_mid = ang + spin_clock * 1.65 + seed * 0.53;

	// -------------------------------------------------------------------------
	// 1. Nested counter-rotating concentric luminous rings (ring_count = 2, 3, or 4)
	// -------------------------------------------------------------------------
	float has_ring3 = smoothstep(2.4, 2.6, ring_count);
	float has_ring4 = smoothstep(3.4, 3.6, ring_count);

	// Ring 1 (Outer main ring, r = 0.64, CW)
	float outer_ring = exp(-sq((r - 0.64) / 0.021));
	float outer_core = exp(-sq((r - 0.64) / 0.0082));
	float outer_rim_hi = exp(-sq((r - 0.598) / 0.0095)) * (0.48 + 0.52 * cos(ang_cw * (n_sym * 2.0)));
	float outer_rim_lo = exp(-sq((r - 0.805) / 0.011)) * (0.44 + 0.56 * cos(ang_cw * n_sym));

	// Ring 2 (Inner main ring, r = 0.42, CCW)
	float inner_ring = exp(-sq((r - 0.42) / 0.019));
	float inner_core = exp(-sq((r - 0.42) / 0.0078));
	float inner_scallop = exp(-sq((r - 0.368) / 0.0095)) * (0.45 + 0.55 * cos(ang_ccw * n_sym));

	// Ring 3 (Mid harmonic filigree ring, r = 0.53, counter-rotating faster)
	float mid_ring = exp(-sq((r - 0.53) / 0.014)) * has_ring3;
	float mid_core = exp(-sq((r - 0.53) / 0.006)) * has_ring3;
	float mid_filigree = exp(-sq((r - 0.53) / 0.022)) * (0.40 + 0.60 * cos(ang_mid * (n_sym * 2.0))) * 0.52 * has_ring3;

	// Ring 4 (Inner focal aperture ring r = 0.225 + grand outer halo crown r = 0.815)
	float ap_ring = exp(-sq((r - 0.225) / 0.013)) * (0.65 + 0.35 * cos(ang_cw * n_sym)) * has_ring4;
	float ap_core = exp(-sq((r - 0.225) / 0.0055)) * 0.85 * has_ring4;
	float crown_ring = exp(-sq((r - 0.815) / 0.011)) * (0.55 + 0.45 * cos(ang_ccw * (n_sym * 2.0))) * 0.72 * has_ring4;

	float ring_body = outer_ring * 1.05 + inner_ring * 0.98 + outer_rim_hi * 0.44 + outer_rim_lo * 0.38 + inner_scallop * 0.38;
	float ring_accent = mid_ring * 0.92 + mid_filigree + ap_ring * 0.88 + crown_ring;
	float ring_core = outer_core * 1.10 + inner_core * 1.02 + mid_core * 0.86 + ap_core;

	// -------------------------------------------------------------------------
	// 2. Outer Rim Ornament Band (r ~ 0.67..0.81), 6 branchless styles (outer_band_style = 0..5)
	// -------------------------------------------------------------------------
	float sect_phase = fract((ang_cw / TWO_PI) * n_sym);
	float sect_idx = floor(mod((ang_cw / TWO_PI) * n_sym, n_sym));
	float sect_d = abs(sect_phase - 0.5) * 2.0;

	// Style 0: Classical 3-Bar Bagua Trigram Dashes (pure geometric bars, zero text)
	float bar_ang_mask = 1.0 - smoothstep(0.56, 0.72, sect_d);
	float center_gap = smoothstep(0.09, 0.21, sect_d);
	float b1_broken = step(0.0, sin(sect_idx * 1.5707963 + 0.35 + seed * 0.13));
	float b2_broken = step(0.0, cos(sect_idx * 2.3561945 + 0.75 + seed * 0.19));
	float b3_broken = step(0.0, sin(sect_idx * 3.1415926 + 1.15 + seed * 0.23));
	float bar_inner = exp(-sq((r - 0.688) / 0.0105)) * mix(1.0, center_gap, b1_broken);
	float bar_mid = exp(-sq((r - 0.732) / 0.0105)) * mix(1.0, center_gap, b2_broken);
	float bar_outer = exp(-sq((r - 0.776) / 0.0105)) * mix(1.0, center_gap, b3_broken);
	float divider_pip = exp(-sq((r - 0.732) / 0.016)) * smoothstep(0.84, 0.95, sect_d) * 0.72;
	float ob0_body = (bar_inner + bar_mid + bar_outer) * bar_ang_mask + divider_pip;
	float ob0_acc = divider_pip * 0.95 + bar_mid * bar_ang_mask * 0.45;

	// Style 1: Orbiting Constellation Star-Beads & connecting celestial arcs
	float arc_line = exp(-sq((r - 0.732) / 0.0085)) * 0.62;
	float arc_sub = exp(-sq((r - 0.778) / 0.007)) * (0.35 + 0.65 * cos(ang_cw * n_sym)) * 0.45;
	float star_bead_main = exp(-sq((r - 0.732) / 0.022)) * exp(-sq(sect_d / 0.18));
	float star_bead_cross = (exp(-sq((r - 0.732) / 0.036)) * exp(-sq(sect_d / 0.07)) + exp(-sq((r - 0.732) / 0.009)) * exp(-sq(sect_d / 0.34))) * 0.75;
	float star_bead_div = exp(-sq((r - 0.776) / 0.016)) * smoothstep(0.82, 0.98, sect_d) * 0.85;
	float ob1_body = arc_line + arc_sub + star_bead_main * 1.15 + star_bead_cross;
	float ob1_acc = star_bead_main * 1.25 + star_bead_div * 1.10;

	// Style 2: Scalloped Cloud / Lotus-Petal Filigree Crest
	float scallop_curve = pow(0.5 + 0.5 * cos(ang_cw * n_sym), 0.65);
	float scallop_r = 0.695 + 0.085 * scallop_curve;
	float scallop_rim = exp(-sq((r - scallop_r) / 0.013));
	float scallop_inner = exp(-sq((r - (0.672 + 0.052 * scallop_curve)) / 0.010)) * 0.65;
	float scallop_pearl = exp(-sq((r - 0.728) / 0.018)) * exp(-sq(sect_d / 0.22)) * 0.92;
	float ob2_body = scallop_rim * 1.05 + scallop_inner;
	float ob2_acc = scallop_pearl + scallop_rim * 0.55;

	// Style 3: Razor Sword-Tip / Sawtooth Radiant Spikes
	float spike_r = 0.676 + 0.118 * (1.0 - sect_d);
	float spike_edge = exp(-sq((r - spike_r) / 0.012));
	float spike_fill = smoothstep(0.665, 0.680, r) * (1.0 - smoothstep(spike_r - 0.008, spike_r + 0.012, r)) * 0.42;
	float spike_tip = exp(-sq((r - 0.790) / 0.022)) * exp(-sq(sect_d / 0.12)) * 1.15;
	float ob3_body = spike_edge * 1.10 + spike_fill;
	float ob3_acc = spike_tip + spike_edge * 0.45;

	// Style 4: Double-Engraved Runic Key-Fret / Seal Notches
	float fret_hi = smoothstep(0.36, 0.50, sect_d);
	float fret_r = mix(0.694, 0.768, fret_hi);
	float fret_horiz = exp(-sq((r - fret_r) / 0.011));
	float fret_vert = exp(-sq((sect_d - 0.43) / 0.075)) * smoothstep(0.684, 0.700, r) * (1.0 - smoothstep(0.762, 0.778, r)) * 0.95;
	float fret_frame = (exp(-sq((r - 0.672) / 0.007)) + exp(-sq((r - 0.790) / 0.007))) * 0.55;
	float ob4_body = fret_horiz + fret_vert + fret_frame;
	float ob4_acc = fret_horiz * 0.70 + fret_vert * 0.85;

	// Style 5: Flowing Flame-Lick / Water-Wave Outer Rim
	float wave_phase = mix(spin_clock * 1.4, 0.0, reduced);
	float wave1_r = 0.722 + 0.048 * sin(ang_cw * n_sym + wave_phase);
	float wave2_r = 0.736 + 0.042 * cos(ang_cw * (n_sym * 2.0) - wave_phase * 1.25);
	float wave1 = exp(-sq((r - wave1_r) / 0.013));
	float wave2 = exp(-sq((r - wave2_r) / 0.011)) * 0.82;
	float wave_crest = exp(-sq((r - 0.768) / 0.016)) * pow(0.5 + 0.5 * sin(ang_cw * n_sym + wave_phase), 4.0) * 0.90;
	float ob5_body = wave1 + wave2 * 0.75;
	float ob5_acc = wave2 * 0.95 + wave_crest;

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
	// 3. Inner Sacred Geometry (r <= 0.42), 8 branchless motifs (inner_motif = 0..7)
	// -------------------------------------------------------------------------
	float inside_inner = 1.0 - smoothstep(0.415, 0.440, r);
	float a_fold1 = mod(ang_ccw, seg) - seg * 0.5;
	float a_fold2 = mod(ang_ccw + seg * 0.5, seg) - seg * 0.5;
	float poly_d1 = r * cos(a_fold1);
	float poly_d2 = r * cos(a_fold2);
	float apothem = 0.382 * cos(HALF_TURN / n_sym);

	// Motif 0: Overlapping counter-rotated N-gon Daoist Star
	float m0_l1 = exp(-sq((poly_d1 - apothem) / 0.013)) * inside_inner;
	float m0_l2 = exp(-sq((poly_d2 - apothem) / 0.013)) * inside_inner;
	float m0_in = exp(-sq((max(poly_d1, poly_d2) - apothem * 0.66) / 0.011)) * 0.62 * inside_inner;
	float m0_body = clamp(m0_l1 + m0_l2 + m0_in, 0.0, 1.45);
	float m0_core = clamp(exp(-sq((poly_d1 - apothem) / 0.0055)) + exp(-sq((poly_d2 - apothem) / 0.0055)), 0.0, 1.30) * inside_inner;
	float m0_acc = m0_in * 1.15;

	// Motif 1: Blooming N-Petal Sacred Lotus Mandala
	float lotus_r1 = 0.215 + 0.165 * pow(0.5 + 0.5 * cos(ang_ccw * n_sym), 0.72);
	float lotus_r2 = 0.125 + 0.135 * pow(0.5 + 0.5 * cos(ang_ccw * n_sym + HALF_TURN), 0.85);
	float m1_p1 = exp(-sq((r - lotus_r1) / 0.013)) * inside_inner;
	float m1_p2 = exp(-sq((r - lotus_r2) / 0.012)) * inside_inner;
	float m1_vein = pow(0.5 + 0.5 * cos(ang_ccw * n_sym), 10.0) * smoothstep(0.06, 0.14, r) * (1.0 - smoothstep(lotus_r1 - 0.01, lotus_r1 + 0.02, r)) * 0.55;
	float m1_body = clamp(m1_p1 + m1_p2 * 0.85 + m1_vein, 0.0, 1.45);
	float m1_core = clamp(exp(-sq((r - lotus_r1) / 0.0055)) + exp(-sq((r - lotus_r2) / 0.0055)) * 0.75, 0.0, 1.25) * inside_inner;
	float m1_acc = m1_p2 * 1.10 + m1_vein * 1.20;

	// Motif 2: Sun-and-Moon Eclipse Crescent Halo
	vec2 pe = rot2d(p, -spin_clock * 1.15 + seed * 0.71);
	float sun_ring = exp(-sq((r - 0.295) / 0.014)) * inside_inner;
	float moon_r = length(pe - vec2(0.088, 0.0));
	float moon_arc = exp(-sq((moon_r - 0.232) / 0.013)) * (1.0 - smoothstep(0.305, 0.345, r));
	float eclipse_flare = exp(-sq(length(pe - vec2(-0.295, 0.0)) / 0.065)) * 1.25;
	float corona = pow(0.5 + 0.5 * cos(ang_ccw * n_sym), 6.0) * smoothstep(0.28, 0.31, r) * (1.0 - smoothstep(0.38, 0.42, r)) * 0.75;
	float m2_body = clamp(sun_ring + moon_arc * 0.95 + corona, 0.0, 1.45);
	float m2_core = clamp(exp(-sq((r - 0.295) / 0.006)) + eclipse_flare, 0.0, 1.45) * inside_inner;
	float m2_acc = moon_arc * 1.10 + corona * 1.15;

	// Motif 3: Concentric Guqin/Bell Acoustic Sound-Rings + glowing harmonic chord nodes
	float ac_w1 = 0.145 + 0.012 * sin(ang_ccw * n_sym);
	float ac_w2 = 0.255 + 0.014 * cos(ang_ccw * n_sym);
	float ac_w3 = 0.355 + 0.012 * sin(ang_ccw * n_sym);
	float m3_rings = (exp(-sq((r - ac_w1) / 0.011)) + exp(-sq((r - ac_w2) / 0.012)) + exp(-sq((r - ac_w3) / 0.011))) * inside_inner;
	float m3_nodes = exp(-sq((r - 0.255) / 0.024)) * pow(0.5 + 0.5 * cos(ang_ccw * n_sym), 12.0) * 1.35;
	float m3_chords = (exp(-sq((abs(pe.y) - 0.065) / 0.006)) + exp(-sq((abs(pe.y) - 0.145) / 0.0055))) * (1.0 - smoothstep(0.32, 0.37, r)) * 0.55;
	float m3_body = clamp(m3_rings * 0.85 + m3_chords, 0.0, 1.40);
	float m3_core = clamp(m3_nodes + exp(-sq((r - ac_w2) / 0.005)) * 0.75, 0.0, 1.35) * inside_inner;
	float m3_acc = m3_nodes * 1.20 + m3_rings * 0.45;

	// Motif 4: Sharp Razor Sword-Cross / Bladed Radiant Crest
	float blade_perp = r * abs(sin(a_fold1));
	float blade_w = 0.036 * (1.0 - smoothstep(0.15, 0.405, r)) * smoothstep(0.03, 0.10, r);
	float blade_mask = smoothstep(0.04, 0.10, r) * (1.0 - smoothstep(0.385, 0.415, r));
	float m4_spine = exp(-sq(blade_perp / 0.006)) * blade_mask;
	float m4_edge = exp(-sq((blade_perp - blade_w) / 0.0085)) * blade_mask;
	float m4_guard = exp(-sq((r - 0.145) / 0.011)) * (0.65 + 0.35 * cos(ang_ccw * n_sym));
	float m4_body = clamp(m4_edge * 1.05 + m4_spine * 0.85 + m4_guard * 0.90, 0.0, 1.45);
	float m4_core = clamp(m4_spine * 1.25 + exp(-sq((r - 0.145) / 0.005)) * 0.80, 0.0, 1.35);
	float m4_acc = m4_edge * 0.95 + m4_guard * 0.75;

	// Motif 5: Crystalline Diamond / Frost-Hex Lattice Web
	float m5_outer = exp(-sq((poly_d1 - apothem * 0.95) / 0.012)) * inside_inner;
	float m5_inner = exp(-sq((poly_d2 - apothem * 0.56) / 0.011)) * inside_inner;
	float rib_perp = r * abs(sin(a_fold2));
	float m5_ribs = exp(-sq(rib_perp / 0.0075)) * smoothstep(0.05, 0.11, r) * (1.0 - smoothstep(0.36, 0.40, r));
	float m5_frost = exp(-sq((sin(r * 34.0 - abs(a_fold2) * 8.0)) / 0.22)) * smoothstep(0.14, 0.20, r) * (1.0 - smoothstep(0.31, 0.37, r)) * 0.48;
	float m5_body = clamp(m5_outer + m5_inner * 0.90 + m5_ribs * 0.85 + m5_frost, 0.0, 1.45);
	float m5_core = clamp(exp(-sq((poly_d1 - apothem * 0.95) / 0.005)) + m5_ribs * 0.85, 0.0, 1.30) * inside_inner;
	float m5_acc = m5_inner * 1.10 + m5_frost * 1.25;

	// Motif 6: Swirling Spiral Taiji / Vortex Current arms (integer arm count => zero atan seam)
	float spiral_arms = max(2.0, floor(n_sym * 0.5 + 0.5));
	float sp_mask = smoothstep(0.06, 0.13, r) * (1.0 - smoothstep(0.36, 0.415, r));
	float sp_a = pow(0.5 + 0.5 * cos(ang_ccw * spiral_arms + r * 14.5), 4.5) * sp_mask;
	float sp_b = pow(0.5 + 0.5 * cos(ang_ccw * spiral_arms + r * 14.5 + HALF_TURN), 5.5) * sp_mask;
	float taiji_core = exp(-sq((r - 0.125) / 0.012));
	float m6_body = clamp(sp_a * 1.15 + sp_b * 0.72 + taiji_core * 0.90, 0.0, 1.45);
	float m6_core = clamp(pow(sp_a, 2.2) * 1.10 + exp(-sq((r - 0.125) / 0.0055)) * 0.90, 0.0, 1.30);
	float m6_acc = sp_b * 1.35 + taiji_core * 0.65;

	// Motif 7: Square Imperial Seal / Labyrinth Key-Frame Geometry
	vec2 qs = rot2d(p, -spin_clock * 0.85 + seed * 0.71);
	float ch = max(abs(qs.x), abs(qs.y));
	float ch_min = min(abs(qs.x), abs(qs.y));
	float seal_gap = smoothstep(0.035, 0.065, ch_min);
	float m7_f1 = exp(-sq((ch - 0.285) / 0.013)) * inside_inner;
	float m7_f2 = exp(-sq((ch - 0.205) / 0.012)) * mix(0.25, 1.0, seal_gap) * inside_inner;
	float m7_f3 = exp(-sq((ch - 0.118) / 0.011)) * inside_inner;
	float corner_box = exp(-sq((max(abs(abs(qs.x) - 0.242), abs(abs(qs.y) - 0.242)) - 0.042) / 0.0095)) * inside_inner;
	float m7_body = clamp(m7_f1 + m7_f2 * 0.92 + m7_f3 * 0.85 + corner_box * 0.85, 0.0, 1.45);
	float m7_core = clamp(exp(-sq((ch - 0.285) / 0.0055)) + exp(-sq((ch - 0.118) / 0.0055)) * 0.85, 0.0, 1.30) * inside_inner;
	float m7_acc = m7_f2 * 1.05 + corner_box * 1.15;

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
	// 4. Subtle pulsing N-fold directional qi flare spokes + luminous center jewel
	// -------------------------------------------------------------------------
	float pulse = mix(0.80 + 0.20 * sin(TIME * 6.2 + progress * 9.0 + seed), 0.86, reduced);
	float spokes_major = pow(0.5 + 0.5 * cos(ang_cw * n_sym), 8.0) * smoothstep(0.05, 0.22, r) * (1.0 - smoothstep(0.46, 0.84, r));
	float spokes_minor = pow(0.5 + 0.5 * cos(ang_ccw * n_sym + HALF_TURN / n_sym), 10.0) * smoothstep(0.08, 0.26, r) * (1.0 - smoothstep(0.42, 0.72, r)) * 0.55;
	float qi_spokes = (spokes_major + spokes_minor) * 0.46 * pulse;
	float center_jewel = exp(-sq(r / 0.092)) * (0.68 + 0.32 * pulse);
	float radial_bed = exp(-sq(r / 0.55)) * 0.20;

	// Compose 3-harmonic luminous additive Daoist pigment (primary + accent + incandescent core).
	vec3 mid_glow = primary_color.rgb * (ring_body + outer_band_body * 0.92 + motif_body * 0.88 + qi_spokes + radial_bed);
	vec3 acc_glow = accent_color.rgb * (ring_accent * 0.86 + outer_band_acc * 0.52 + motif_acc * 0.58 + spokes_minor * 0.40 * pulse);
	vec3 hot_glow = core_color.rgb * (ring_core + outer_band_body * 0.44 + motif_core * 0.88 + center_jewel * 0.78 + ignite_surge * (ring_core + motif_core + center_jewel));

	float calm_mult = mix(1.0, REDUCED_BRIGHTNESS, reduced);
	vec3 final_rgb = (mid_glow + acc_glow + hot_glow) * env * calm_mult * edge_fade;
	float final_a = clamp(opacity * env * edge_fade, 0.0, 1.0);
	COLOR = vec4(final_rgb * final_a, final_a * COLOR.a);
}
