// map_essence_weave.gdshader — Radiant Glowing Smoke-Strand Donghua Qi shader for the world map.
// Target: desktop Godot 4.7.1 CanvasItem (Forward+ / Compatibility).
// Renders batched sinuous uphill qi streams in 1 draw call using a 100% seamless tileable RGB smoke-strand texture:
//   R = heavy billowing turbulent curl-smoke plumes (soft feathery vapor gradients + transparent air pockets)
//   G = mixed-thickness luminous curling silk threads with soft glowing vapor halos
//   B = smooth multi-scale periodic fluid curl-turbulence warp field
// Encodes 3 distinct smoke-strand weights in UV.y (zero extra vertex attributes):
//   UV.y in [0..1] => Class 0: Heavy billowing smoke-braid plume (lush soft smoke + weaving luminous threads)
//   UV.y in [2..3] => Class 1: Medium silky-smoke ribbon (balanced airy glowing vapor + braided filaments)
//   UV.y in [4..5] => Class 2: Fine glowing stray filament (hair-thin luminous thread + delicate glow halo)
// Vertex COLOR encodes 10-element radiant 4-stop dual-gradient LUT lookup coordinates:
//   R = (element_index + 0.5) / 10.0, G = harmonic hue transition (0..1),
//   B = uphill brilliance (0..1), A = longitudinal & endpoint fade envelope.
// True luminous screen + emissive bloom-flare compositing over `screen_tex` makes every element GLOW vividly
// like spiritual light over both dark mountains and sunlit parchment/snow, while preserving dark sumi-e ink outlines.
shader_type canvas_item;
render_mode blend_mix, unshaded;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform sampler2D filament_tex : repeat_enable, filter_linear;
uniform sampler2D element_lut : filter_linear, repeat_disable;
uniform float wave_time = 0.0;
uniform float flow_speed : hint_range(0.0, 2.0) = 0.34;
uniform float warp_amp : hint_range(0.0, 0.25) = 0.110;
uniform float ink_lo : hint_range(0.0, 0.5) = 0.08;
uniform float ink_hi : hint_range(0.2, 0.8) = 0.22;

varying vec4 v_mod;

void vertex() {
	v_mod = COLOR;
}

void fragment() {
	// Early reject fully faded stream tips before texture taps.
	if (v_mod.a <= 0.005) {
		discard;
	}

	// Decode 3 smoke-strand weight classes from UV.y:
	//   Class 0 ([0..1]): Heavy billowing smoke-braid plume
	//   Class 1 ([2..3]): Medium silky-smoke ribbon
	//   Class 2 ([4..5]): Fine glowing stray filament
	float cls = floor(UV.y * 0.5 + 0.001);
	float w_heavy = 1.0 - step(0.5, cls);
	float w_fine = step(1.5, cls);
	float w_med = 1.0 - w_heavy - w_fine;
	float v_local = clamp(UV.y - cls * 2.0, 0.0, 1.0);
	float v_dist = abs(v_local - 0.5) * 2.0; // 0 at centerline, 1 at strip edges

	// Map V span per class: heavy smoke breathes across full billowing tile; fine threads focus on sharp core strands.
	float v_tex = w_heavy * (0.03 + v_local * 0.94)
		+ w_med * (0.10 + v_local * 0.80)
		+ w_fine * (0.30 + v_local * 0.40);

	// 1. Multi-scale periodic fluid curl-turbulence warp (B channel) — bold billowing eddies on heavy smoke plumes.
	float w1 = texture(filament_tex, vec2(UV.x * 0.38 - wave_time * flow_speed * 0.58, fract(v_tex * 0.78 + wave_time * 0.028))).b;
	float w2 = texture(filament_tex, vec2(UV.x * 0.82 - wave_time * flow_speed * 1.12 + 0.37, fract(v_tex * 0.94 - wave_time * 0.024 + 0.29))).b;
	float warp_class = w_heavy * 1.28 + w_med * 1.00 + w_fine * 0.68;
	float warp_v = ((w1 * 0.62 + w2 * 0.38) - 0.5) * 2.0 * warp_amp * warp_class;
	float warp_u = (w2 - 0.5) * 0.17 * warp_class;

	// 2. Heavy billowing turbulent curl-smoke (R channel): rich feathery clouds with irregular dense puffs & soft wisps.
	float smoke_a = texture(filament_tex, vec2(UV.x * 0.48 + warp_u * 1.25 - wave_time * flow_speed * 0.68, fract(v_tex + warp_v * 1.32 + 0.31))).r;
	float smoke_b = texture(filament_tex, vec2(UV.x * 0.96 - warp_u * 0.90 - wave_time * flow_speed * 1.18 + 0.53, fract(1.0 - v_tex - warp_v * 1.12 + 0.17))).r;
	float raw_smoke = clamp((smoke_a * 0.62 + smoke_b * 0.38) * (0.86 + 0.56 * max(smoke_a, smoke_b)), 0.0, 1.0);

	// 3. Luminous weaving silk threads & glowing vapor halos (G channel): dual-speed braided currents.
	float v_a = fract(v_tex + warp_v);
	float v_b = fract(v_tex - warp_v * 1.25 + (w_heavy * 0.29 + w_med * 0.22 + w_fine * 0.11));
	float strand_a = texture(filament_tex, vec2(UV.x * 0.76 + warp_u - wave_time * flow_speed * 0.96, v_a)).g;
	float strand_b = texture(filament_tex, vec2(UV.x * 1.34 - warp_u * 0.85 - wave_time * flow_speed * 1.56 + 0.47, v_b)).g;

	float gate_a = smoothstep(0.05, 0.62, w1 * 0.72 + w2 * 0.28);
	float gate_b = smoothstep(0.06, 0.64, (1.0 - w1) * 0.58 + w2 * 0.42);
	float sa = strand_a * mix(0.60, 1.0, gate_a);
	float sb = strand_b * mix(0.54, 1.0, gate_b);
	float raw_strands = max(sa, sb * 0.94) + (sa * sb) * 0.74;

	// 4. Soft feathery billowing vapor ramp + crisp weaving inner silk threads (modulated by longitudinal envelope).
	float env = clamp(v_mod.a, 0.0, 1.0);
	// Broad billowy cross-ribbon feathering on heavy smoke so clouds fill out lushly, soft edge fade to exact 0.0.
	float smoke_edge = smoothstep(1.0, mix(0.18, 0.08, w_heavy), v_dist);
	float strand_edge = smoothstep(1.0, 0.14, v_dist);

	// Feathery billowing smoke ramp (ZERO hard plastic cutout — lush dense cores feathering softly into air).
	float smoke_floor = mix(0.24, 0.03, pow(env, 0.50));
	float smoke_veil = pow(clamp((raw_smoke * smoke_edge - smoke_floor) / max(1.0 - smoke_floor, 0.08), 0.0, 1.0), 0.94);

	// Soft luminous glow halo wrapping every thread + focused bright filament core weaving through the smoke.
	float halo_floor = mix(0.24, 0.04, pow(env, 0.52));
	float strand_halo = pow(clamp((raw_strands * strand_edge - halo_floor) / max(1.0 - halo_floor, 0.10), 0.0, 1.0), 1.02);
	float erode_base = mix(0.42, 0.12, pow(env, 0.54));
	float strand_core = smoothstep(erode_base, min(erode_base + 0.34, 0.95), raw_strands * strand_edge);

	// Distinct 3-class weight profile:
	//   Class 0 (Heavy):  substantive billowing glowing smoke clouds + bright internal weaving silk threads
	//   Class 1 (Medium): airy glowing vapor ribbon + bold braided silk filaments
	//   Class 2 (Fine):   hair-fine incandescent glowing stray thread + delicate colored aura halo
	float smoke_w = w_heavy * 1.00 + w_med * 0.62 + w_fine * 0.20;
	float halo_w = w_heavy * 0.52 + w_med * 0.60 + w_fine * 0.64;
	float core_w = w_heavy * 0.88 + w_med * 0.96 + w_fine * 1.00;

	float soft_aura = clamp(smoke_veil * smoke_w + strand_halo * halo_w * (1.0 - smoke_veil * 0.42), 0.0, 1.0);
	float thread_bright = strand_core * core_w;
	float silk_mask = clamp(max(soft_aura * 0.88, thread_bright) + soft_aura * thread_bright * 0.32, 0.0, 1.0);
	float opacity_env = (0.76 + 0.24 * env) * (w_heavy * 0.94 + w_med * 0.96 + w_fine * 1.00);
	float pre_ink_a = silk_mask * opacity_env;
	if (pre_ink_a <= 0.008) {
		discard;
	}

	// 5. Backbuffer sampling for true luminous glow compositing + dark sumi-e ink-line preservation.
	vec3 bg = texture(screen_tex, SCREEN_UV).rgb;
	float bg_luma = dot(bg, vec3(0.3, 0.5, 0.2));
	float ink_preserve = smoothstep(ink_lo, ink_hi, bg_luma);

	// 6. Radiant 10-element 4-stop dual-gradient LUT lookup:
	//    Keep billowing smoke clouds firmly in Stop 0..1.2 (MOST VIVID saturated luminous color — never washed white!),
	//    climb main silk threads through Stop 1.5..2.5, and ignite thread cores & crossings into Stop 2.6..3.0!
	float el_idx = clamp(floor(v_mod.r * 10.0), 0.0, 9.0);
	float row_prim = (el_idx * 2.0 + 0.5) / 20.0;
	float row_harm = (el_idx * 2.0 + 1.5) / 20.0;

	float brilliance = clamp(v_mod.b, 0.0, 1.0);
	float cross_hot = clamp(sa * sb * 1.85, 0.0, 1.0);
	float body_a = clamp(sa * strand_edge * 0.62 + strand_core * 0.38, 0.0, 1.0);
	float body_b = clamp(sb * strand_edge * 0.62 + strand_core * 0.38, 0.0, 1.0);
	float core_peak = smoothstep(0.42, 0.90, raw_strands * strand_edge) * (0.34 + 0.66 * cross_hot);

	// Smoke-only regions stay in vivid Stop 0..1.1 (`0.04..0.38`), while weaving threads ignite up to `0.99`!
	float lum_a = clamp(
		0.04
		+ smoke_veil * 0.16 * (0.4 + 0.6 * brilliance)
		+ body_a * mix(0.36, 0.58, brilliance)
		+ core_peak * mix(0.26, 0.44, brilliance)
		+ w_fine * thread_bright * 0.18,
		0.02,
		0.99
	);
	float lum_b = clamp(
		0.06
		+ smoke_veil * 0.16 * (0.4 + 0.6 * brilliance)
		+ body_b * mix(0.38, 0.60, brilliance)
		+ core_peak * mix(0.26, 0.44, brilliance)
		+ w_fine * thread_bright * 0.20,
		0.04,
		0.99
	);

	vec3 col_prim = textureLod(element_lut, vec2(lum_a, row_prim), 0.0).rgb;
	vec3 col_harm = textureLod(element_lut, vec2(lum_b, row_harm), 0.0).rgb;
	float harm_mix = clamp(v_mod.g * 0.68 + (sb - sa) * 0.56 + w1 * 0.24 - 0.12, 0.0, 1.0);
	vec3 base_col = mix(col_prim, col_harm, harm_mix);

	// Subtle chroma vibrance boost on smoke/aura so colored energy glows richly even over bright parchment & snow.
	float b_luma = dot(base_col, vec3(0.3, 0.5, 0.2));
	vec3 vivid_col = clamp(mix(vec3(b_luma), base_col, 1.24), vec3(0.0), vec3(1.0));

	// Incandescent near-white emissive core color from the top of the element's LUT.
	vec3 core_prim = textureLod(element_lut, vec2(0.96, row_prim), 0.0).rgb;
	vec3 core_harm = textureLod(element_lut, vec2(0.96, row_harm), 0.0).rgb;
	vec3 core_col = mix(core_prim, core_harm, harm_mix);

	// 7. TRUE LUMINOUS SCREEN + EMISSIVE BLOOM-FLARE COMPOSITING OVER `bg`:
	//    Over dark mountains (`bg_luma < 0.45`): strong screen lift lights up the terrain like glowing spirit light!
	//    Over sunlit parchment & snow (`bg_luma > 0.60`): keep vivid jewel chroma un-washed while adding luminous lift!
	vec3 screen_col = vec3(1.0) - (vec3(1.0) - bg) * (vec3(1.0) - vivid_col * 0.92);
	float bright_bg = smoothstep(0.38, 0.78, bg_luma);
	float screen_weight = mix(0.58, 0.18, bright_bg);
	vec3 luminous_body = mix(vivid_col, screen_col, screen_weight);

	// Colored inner glow halo + incandescent emissive bloom flare on bright silk threads & braid crossings!
	float core_flare = clamp(
		thread_bright * (0.42 + 0.58 * core_peak) * (0.74 + 0.26 * brilliance)
		+ w_fine * thread_bright * 0.24,
		0.0,
		1.0
	);
	float aura_glow = clamp(soft_aura * (0.16 + 0.14 * (1.0 - bright_bg)), 0.0, 0.30);
	vec3 glow_col = clamp(
		luminous_body + vivid_col * aura_glow + core_col * core_flare * 0.48,
		vec3(0.0),
		vec3(1.0)
	);

	// Rich billowing smoke reaches ~0.62..0.78 in dense puffs (feathering to 0.0 at edges), bright threads reach 0.94!
	float alpha_shape = mix(soft_aura * 0.78, 0.95, clamp(thread_bright * 1.15, 0.0, 1.0));
	float out_a = clamp(max(pre_ink_a * 0.88, alpha_shape * opacity_env) * ink_preserve, 0.0, 0.94);
	if (out_a <= 0.008) {
		discard;
	}
	COLOR = vec4(glow_col, out_a);
}
