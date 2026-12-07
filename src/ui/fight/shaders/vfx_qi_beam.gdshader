shader_type canvas_item;
render_mode blend_add, unshaded;

// Procedural Sustained Qi-Beam Attack Shader (FightVfxLayer).
// Author: Antigravity Game Studios (Fight VFX Rework).
// Target pipeline: Godot 4.7 CanvasItem (Forward+/Mobile/Compatibility).
// Complexity: medium (analytic 2D FBM + harmonic ribbons + jagged arcs, 0 texture reads,
// 0 loops, 0 dynamic branches).
// Rendered on a rotated ColorRect stretching from emitter muzzle (UV.x = 0.0) to target
// impact point (UV.x = 1.0) with beam centerline at UV.y = 0.5.
//   beam_style = 0.0 : Blazing Spirit / Celestial Beam (incandescent filament, high-speed
//                      flowing FBM plasma waves along UV.x - TIME * 7.5, helical side ribbons)
//   beam_style = 1.0 : Heavenly Thunder / Lightning Beam (fierce jagged UV.y displacement,
//                      blinding electric core pulse, wrapping high-frequency lightning arcs)
//   beam_style = 2.0 : Eclipse / Prismatic Beam (razor-crisp luminous beam with dark-core /
//                      double-edge chromatic refraction corona & diamond refraction glints)
// Lifecycle driven by progress [0..1]:
//   [0.00..0.14] Shoot-out: spearhead tip rockets from UV.x = 0.0 -> 1.0 with flare
//   [0.14..0.72] Sustained Roar: locked full-length at 1.15x surging width with plasma flow
//   [0.72..1.00] Dissipate: core pinches smoothly inward while outer wisps evaporate cleanly
// Strictly soft endcaps & vertical edge feathering so max_corner_rgb == 0.0 always.

group_uniforms BeamTimeline;
uniform float progress : hint_range(0.0, 1.0) = 0.45;
uniform float opacity : hint_range(0.0, 1.0) = 0.96;
uniform float energy_boost : hint_range(0.75, 2.2) = 1.25;
uniform float beam_style : hint_range(0.0, 2.0) = 0.0;
uniform float seed : hint_range(0.0, 100.0) = 1.0;
uniform float reduced_motion : hint_range(0.0, 1.0) = 0.0;

group_uniforms BeamPalette;
uniform vec4 ink_color : source_color = vec4(0.16, 0.09, 0.24, 1.0);
uniform vec4 mid_color : source_color = vec4(0.88, 0.52, 0.20, 1.0);
uniform vec4 core_color : source_color = vec4(1.0, 0.96, 0.86, 1.0);

const float PI_VAL = 3.14159265;
const float SHOOT_END = 0.14;
const float DISSIPATE_START = 0.72;
const float SUSTAIN_WIDTH_MULT = 1.15;
const float PLASMA_FLOW_SPEED = 7.5;
const float REDUCED_INTENSITY = 0.46;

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

float fbm3(vec2 p) {
	float v = 0.54 * value_noise(p);
	v += 0.30 * value_noise(p * 2.11 + vec2(4.1, 2.7));
	v += 0.16 * value_noise(p * 4.37 + vec2(7.9, 5.3));
	return v;
}

// Sharp triangle-wave jagged displacement for lightning arcs.
float jagged_wave(float x, float t, float s) {
	float n1 = value_noise(vec2(x * 7.5 - t * 3.8 + s * 1.37, s * 0.71)) - 0.5;
	float n2 = value_noise(vec2(x * 18.0 - t * 6.4 + s * 2.91, s * 1.93)) - 0.5;
	float n3 = abs(fract(x * 6.0 - t * 2.1 + s * 0.43) * 2.0 - 1.0) - 0.5;
	return n1 * 0.55 + n2 * 0.30 + n3 * 0.15;
}

// Style 0: Blazing Spirit / Celestial Beam
vec3 eval_celestial_beam(
	vec2 uv,
	float y_s,
	float width_m,
	float flow_x,
	float t_live,
	float s,
	float eb,
	vec3 ink_c,
	vec3 mid_c,
	vec3 hot_c
) {
	float dy = abs(y_s);
	float n_main = fbm3(vec2(uv.x * 5.6 - flow_x, y_s * 6.8 + s * 0.83));
	float n_fine = fbm3(vec2(uv.x * 12.4 - flow_x * 1.45 + s * 1.9, y_s * 13.5 - s * 1.1));

	// Gentle living surge along the beam length.
	float surge = 1.0 + 0.10 * sin(uv.x * 14.0 - t_live * 11.5 + s) + (n_main - 0.5) * 0.24;
	float w = max(0.012, width_m * surge);

	// Intense white-hot central filament + blazing plasma body + soft outer sheath.
	float core_w = 0.056 * w;
	float body_w = 0.145 * w;
	float sheath_w = 0.305 * w;

	float core_fil = exp(-(dy * dy) / max(0.00015, core_w * core_w * 0.55));
	float inner_rod = 1.0 - smoothstep(core_w * 0.45, body_w * (0.86 + 0.36 * n_main), dy);
	float plasma_sheath = (1.0 - smoothstep(body_w * 0.40, sheath_w * (0.82 + 0.42 * n_fine), dy))
			* (0.48 + 0.52 * n_main);

	// High-speed flowing plasma wave crests racing from muzzle -> target.
	float wave_crest = smoothstep(0.38, 0.88, n_main * 0.65 + n_fine * 0.35)
			* (1.0 - smoothstep(0.02, sheath_w * 0.92, dy));

	// Dual counter-phase harmonic helical ribbons weaving tightly around the core.
	float hx_phase = uv.x * 16.5 - flow_x * 1.65 + s * 2.13;
	float end_taper = smoothstep(0.02, 0.16, uv.x) * (1.0 - smoothstep(0.84, 0.98, uv.x));
	float helix_amp = 0.165 * width_m * end_taper;
	float y_h1 = sin(hx_phase) * helix_amp;
	float y_h2 = sin(hx_phase + PI_VAL) * helix_amp;
	float h_thick = max(0.014, 0.036 * width_m);
	float rib1 = (1.0 - smoothstep(h_thick * 0.25, h_thick, abs(y_s - y_h1))) * (0.55 + 0.45 * cos(hx_phase));
	float rib2 = (1.0 - smoothstep(h_thick * 0.25, h_thick, abs(y_s - y_h2))) * (0.55 + 0.45 * cos(hx_phase + PI_VAL));
	float ribbons = clamp(rib1 + rib2, 0.0, 1.35) * end_taper;

	vec3 rgb = ink_c * (plasma_sheath * 0.34);
	rgb += mid_c * (plasma_sheath * 0.88 + inner_rod * 0.92 + wave_crest * 0.64 + ribbons * 0.78) * (0.84 + 0.16 * eb);
	rgb += hot_c * (core_fil * 1.24 + inner_rod * 0.32 + ribbons * 0.56 + wave_crest * 0.22) * (0.88 + 0.18 * eb);
	return rgb;
}

// Style 1: Heavenly Thunder / Lightning Beam
vec3 eval_lightning_beam(
	vec2 uv,
	float y_s,
	float width_m,
	float flow_x,
	float t_live,
	float s,
	float eb,
	vec3 ink_c,
	vec3 mid_c,
	vec3 hot_c
) {
	float end_taper = smoothstep(0.02, 0.14, uv.x) * (1.0 - smoothstep(0.86, 0.98, uv.x));
	// Fierce crackling jagged displacement along UV.y for the central thunderbolt pillar.
	float jag_main = jagged_wave(uv.x, t_live * 2.2, s) * 0.145 * width_m * end_taper;
	float dy_main = abs(y_s - jag_main);

	// Rapid electric pulse modulating blinding core brightness.
	float elec_pulse = 0.88 + 0.22 * sin(t_live * 29.0 + uv.x * 18.0 + s * 3.1);
	float w = max(0.014, width_m * (0.94 + 0.12 * elec_pulse));

	float core_w = 0.052 * w;
	float body_w = 0.142 * w;
	float aura_w = 0.310 * w;

	float n_elec = fbm3(vec2(uv.x * 11.0 - flow_x * 1.4, y_s * 12.0 + s * 1.7));
	float bolt_core = exp(-(dy_main * dy_main) / max(0.00012, core_w * core_w * 0.46)) * elec_pulse;
	float bolt_body = 1.0 - smoothstep(core_w * 0.40, body_w * (0.88 + 0.30 * n_elec), dy_main);
	float bolt_aura = (1.0 - smoothstep(body_w * 0.35, aura_w, abs(y_s))) * (0.45 + 0.55 * n_elec);

	// Two high-frequency crackling forked electric arcs wrapping the vertical pillar.
	float arc_amp = 0.205 * width_m * end_taper;
	float y_arc1 = sin(uv.x * 19.0 - flow_x * 2.1 + s) * arc_amp * 0.65
			+ jagged_wave(uv.x * 1.45, t_live * 3.1, s + 17.3) * arc_amp;
	float y_arc2 = sin(uv.x * 15.0 - flow_x * 1.8 + s + PI_VAL) * arc_amp * 0.65
			+ jagged_wave(uv.x * 1.65, t_live * 2.7, s + 41.7) * arc_amp;

	float arc_thick = max(0.009, 0.022 * width_m);
	float arc1 = (1.0 - smoothstep(arc_thick * 0.25, arc_thick, abs(y_s - y_arc1))) * end_taper;
	float arc2 = (1.0 - smoothstep(arc_thick * 0.25, arc_thick, abs(y_s - y_arc2))) * end_taper;
	float arc_glow1 = exp(-abs(y_s - y_arc1) * 26.0) * end_taper * 0.55;
	float arc_glow2 = exp(-abs(y_s - y_arc2) * 26.0) * end_taper * 0.55;
	float arcs_hot = clamp(arc1 + arc2, 0.0, 1.4);
	float arcs_halo = clamp(arc_glow1 + arc_glow2, 0.0, 1.2);

	vec3 rgb = ink_c * (bolt_aura * 0.30);
	rgb += mid_c * (bolt_aura * 0.85 + bolt_body * 0.96 + arcs_halo * 0.92) * (0.86 + 0.16 * eb);
	rgb += hot_c * (bolt_core * 1.38 + bolt_body * 0.36 + arcs_hot * 1.18) * (0.90 + 0.18 * eb);
	return rgb;
}

// Style 2: Eclipse / Prismatic Beam
vec3 eval_eclipse_prismatic_beam(
	vec2 uv,
	float y_s,
	float width_m,
	float flow_x,
	float t_live,
	float s,
	float eb,
	vec3 ink_c,
	vec3 mid_c,
	vec3 hot_c
) {
	float dy = abs(y_s);
	float w = max(0.012, width_m);
	float n_shim = fbm3(vec2(uv.x * 8.5 - flow_x * 1.15 + s * 1.4, y_s * 9.0 + s * 0.6));

	// Razor-crisp central laser core + subtle dark-core notch framed by twin blazing corona rails!
	float razor_core = exp(-(dy * dy) / max(0.00008, (0.030 * w) * (0.030 * w)));
	float dark_dip = 1.0 - 0.62 * exp(-pow((dy - 0.056 * w) / max(0.008, 0.022 * w), 2.0));
	float rail_pos = 0.098 * w;
	float twin_rails = exp(-pow((dy - rail_pos) / max(0.009, 0.028 * w), 2.0)) * (0.85 + 0.25 * n_shim);

	// Chromatic dispersion side-bands (shifted outer prismatic shimmer above & below centerline).
	float disp = 0.024 * w * (0.82 + 0.18 * sin(uv.x * 22.0 - t_live * 9.0 + s));
	float prism_hi = exp(-pow((y_s - (rail_pos + disp)) / max(0.012, 0.044 * w), 2.0));
	float prism_lo = exp(-pow((y_s + (rail_pos + disp)) / max(0.012, 0.044 * w), 2.0));
	float outer_sheath = (1.0 - smoothstep(rail_pos * 0.65, 0.285 * w, dy)) * (0.45 + 0.55 * n_shim);

	// Crisp diamond refraction flare nodes gliding along the laser spine.
	float node_u = fract(uv.x * 4.5 - flow_x * 0.28 + s * 0.31) - 0.5;
	float node_d = abs(node_u) * 2.2 + dy * 5.2;
	float diamond_glint = pow(clamp(1.0 - node_d / max(0.18, 0.72 * w), 0.0, 1.0), 3.0)
			* smoothstep(0.06, 0.20, uv.x) * (1.0 - smoothstep(0.80, 0.94, uv.x));

	vec3 prism_cool = mix(mid_c, vec3(0.56, 0.84, 1.0), 0.42);
	vec3 prism_warm = mix(mid_c, vec3(1.0, 0.72, 0.42), 0.42);

	vec3 rgb = ink_c * (outer_sheath * 0.52);
	rgb += mid_c * (outer_sheath * 0.76 * dark_dip + twin_rails * 0.94) * (0.84 + 0.18 * eb);
	rgb += prism_cool * (prism_hi * 0.66) * (0.85 + 0.15 * eb);
	rgb += prism_warm * (prism_lo * 0.66) * (0.85 + 0.15 * eb);
	rgb += hot_c * (razor_core * 1.32 + twin_rails * 0.62 + diamond_glint * 1.15) * (0.88 + 0.18 * eb);
	return rgb;
}

void fragment() {
	float reduced = step(0.5, reduced_motion);
	float y_s = UV.y - 0.5;
	float dy = abs(y_s);

	// Strict 4-edge feather guard so ZERO hard rectangular edges EVER appear (max_corner_rgb == 0.0).
	float cap_start = smoothstep(0.015, 0.105, UV.x);
	float cap_end = 1.0 - smoothstep(0.895, 0.985, UV.x);
	float edge_y = 1.0 - smoothstep(0.32, 0.48, dy);
	float quad_guard = cap_start * cap_end * edge_y;

	// Lifecycle phases:
	//   [0.00..0.14] Shoot-out from UV.x = 0.0 -> 1.0 with blazing spearhead flare.
	//   [0.14..0.72] Sustained Roar surging to 1.15x full width.
	//   [0.72..1.00] Dissipate: core pinches smoothly inward while outer wisps evaporate cleanly.
	float shoot_u = clamp(progress / SHOOT_END, 0.0, 1.0);
	float head_x = mix(1.0 - pow(1.0 - shoot_u, 1.75), 1.0, reduced);
	float shoot_mask = 1.0 - smoothstep(head_x - 0.065, head_x + 0.015, UV.x);

	float surge_up = smoothstep(0.04, 0.18, progress);
	float diss_t = clamp((progress - DISSIPATE_START) / (1.0 - DISSIPATE_START), 0.0, 1.0);
	float diss_pinch = 1.0 - smoothstep(0.0, 1.0, pow(diss_t, 0.85));
	float width_live = mix(0.82, SUSTAIN_WIDTH_MULT, surge_up) * mix(1.0, 0.04, 1.0 - diss_pinch);

	// Gentle organic wisp evaporation during dissipate [0.72..1.00].
	float t_live = mix(TIME, 0.0, reduced);
	float flow_x = mix(TIME * PLASMA_FLOW_SPEED, progress * 1.2, reduced);
	float diss_noise = fbm3(vec2(UV.x * 7.5 - flow_x * 0.45 + seed * 1.1, y_s * 9.5 + seed * 0.7));
	float diss_alpha = (1.0 - smoothstep(0.0, 0.96, diss_t)) * smoothstep(diss_t * 0.82 - 0.12, diss_t * 0.82 + 0.24, diss_noise + 0.22);
	float alpha_env = smoothstep(0.0, 0.045, progress) * mix(1.0, diss_alpha, step(0.001, diss_t));

	// Rounded endcap tapering near muzzle (UV.x -> 0) and impact (UV.x -> 1).
	float endcap_round = mix(0.58, 1.0, smoothstep(0.015, 0.11, UV.x) * (1.0 - smoothstep(0.89, 0.985, UV.x)));
	float width_m = width_live * endcap_round;

	vec3 ink_c = ink_color.rgb;
	vec3 mid_c = mid_color.rgb;
	vec3 hot_c = mix(core_color.rgb, vec3(1.0, 0.98, 0.94), 0.44);

	// Branchless style evaluation & selection (0.0 = Celestial, 1.0 = Lightning, 2.0 = Eclipse/Prismatic).
	float w0 = 1.0 - step(0.5, abs(beam_style - 0.0));
	float w1 = 1.0 - step(0.5, abs(beam_style - 1.0));
	float w2 = 1.0 - step(0.5, abs(beam_style - 2.0));

	vec3 active_rgb = eval_celestial_beam(UV, y_s, width_m, flow_x, t_live, seed, energy_boost, ink_c, mid_c, hot_c) * w0
			+ eval_lightning_beam(UV, y_s, width_m, flow_x, t_live, seed, energy_boost, ink_c, mid_c, hot_c) * w1
			+ eval_eclipse_prismatic_beam(UV, y_s, width_m, flow_x, t_live, seed, energy_boost, ink_c, mid_c, hot_c) * w2;

	// Blazing spearhead flare riding UV.x = head_x during shoot-out [0.00..0.18].
	float tip_env = smoothstep(0.0, 0.03, progress) * (1.0 - smoothstep(0.11, 0.20, progress)) * (1.0 - reduced);
	float tip_dx = (UV.x - head_x) * 14.0;
	float tip_dy = y_s * 6.5;
	float tip_flare = exp(-(tip_dx * tip_dx + tip_dy * tip_dy)) * tip_env;
	active_rgb += mix(mid_c, hot_c, 0.68) * (tip_flare * 1.45 * (0.85 + 0.15 * energy_boost));

	// Muzzle & target impact hot spots inside the soft endcaps while sustained.
	float sustain_flare = smoothstep(0.04, 0.14, progress) * (1.0 - smoothstep(0.74, 0.96, progress));
	float muzzle_d = length(vec2((UV.x - 0.075) * 9.5, y_s * 4.8));
	float impact_d = length(vec2((UV.x - 0.925) * 9.5, y_s * 4.2));
	float muzzle_glow = exp(-muzzle_d * muzzle_d * 1.8) * sustain_flare * 0.82;
	float impact_glow = exp(-impact_d * impact_d * 1.5) * smoothstep(0.12, 0.18, progress) * (1.0 - smoothstep(0.74, 0.96, progress)) * 0.98;
	active_rgb += (mid_c * 0.52 + hot_c * 0.72) * (muzzle_glow + impact_glow);

	// Calm steady luminous beam under reduced_motion (zero rapid strobe or flicker).
	float calm_env = smoothstep(0.0, 0.16, progress) * (1.0 - smoothstep(0.74, 1.0, progress));
	float calm_w = max(0.02, 0.12 * endcap_round * mix(1.0, 0.15, diss_t));
	float calm_core = exp(-(dy * dy) / max(0.0003, calm_w * calm_w * 0.55));
	float calm_aura = 1.0 - smoothstep(calm_w * 0.4, calm_w * 2.1, dy);
	vec3 calm_rgb = (mid_c * calm_aura * 0.85 + hot_c * calm_core * 0.92) * calm_env * REDUCED_INTENSITY;

	vec3 final_rgb = mix(active_rgb * shoot_mask * alpha_env, calm_rgb, reduced) * quad_guard;
	float final_a = clamp(opacity * quad_guard * mix(alpha_env, calm_env, reduced), 0.0, 1.0);
	COLOR = vec4(final_rgb * final_a, final_a * COLOR.a);
}
