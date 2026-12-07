shader_type canvas_item;
render_mode blend_add, unshaded;

// Procedural Painterly Vertical Energy Aura & Portrait Veil Shader
// (FightVfxLayer — Self-Buff, Heal Wash, Curse/Debuff Veil, Persistent Stance Perimeter Aura).
// Target pipeline: Godot 4.7 CanvasItem (Forward+/Mobile/Compatibility).
// Complexity: medium (analytic 2D FBM + rounded-perimeter SDF, 0 texture reads, 0 loops, 0 dynamic branches).
// Renders 6 distinct branchless portrait-wrapping aura modes with strict 4-edge feathered quad_guard == 0.0
// at all quad borders so zero rectangular box border ever appears:
//   mode = 0.0 : Rising Self-Buff / Empower Aura Column (ascending FBM qi-ribbons + bottom ground halo)
//   mode = 1.0 : Gentle Healing Vitality Wash (soft ascending pearlescent mist curtains + dew ripples)
//   mode = 2.0 : Downward-Sinking Curse / Debuff Veil (descending smoky tendrils + contracting hex shimmer)
//   mode = 3.0 : Subtle Persistent Stance Perimeter Aura (breathing outer halo with clear face cutout)
//   mode = 4.0 : Painterly Elemental Stance Ground Bed (curved qi pedestal pool + upward-licking FBM wisps)
//   mode = 5.0 : Continuous Radiating Chân Khí Buff Mist & Rising Plumes (oversized portrait halo + sparks)

group_uniforms AuraTimeline;
uniform float progress : hint_range(0.0, 1.0) = 0.35;
uniform float opacity : hint_range(0.0, 1.0) = 0.90;
uniform float mode : hint_range(0.0, 5.0) = 0.0;
uniform float seed : hint_range(0.0, 100.0) = 1.0;
uniform float reduced_motion : hint_range(0.0, 1.0) = 0.0;
uniform float intensity : hint_range(0.0, 1.5) = 1.0;
uniform float time_s = 0.0;

group_uniforms AuraPalette;
uniform vec4 ink_color : source_color = vec4(0.14, 0.09, 0.08, 1.0);
uniform vec4 mid_color : source_color = vec4(0.84, 0.62, 0.28, 1.0);
uniform vec4 core_color : source_color = vec4(0.98, 0.93, 0.78, 1.0);

const float PI_VAL = 3.14159265;
const float EDGE_MIN = 0.035;
const float EDGE_FADE = 0.165;
const float REDUCED_INTENSITY = 0.58;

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

float fbm2(vec2 p) {
	return 0.62 * value_noise(p) + 0.38 * value_noise(p * 2.13 + vec2(4.7, 2.1));
}

float fbm3(vec2 p) {
	float v = 0.54 * value_noise(p);
	v += 0.30 * value_noise(p * 2.09 + vec2(3.7, 5.3));
	v += 0.16 * value_noise(p * 4.17 + vec2(8.1, 2.7));
	return v;
}

float sd_rounded_box(vec2 p, vec2 b, float r) {
	vec2 q = abs(p) - b + vec2(r);
	return length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - r;
}

// Mode 0: Bold Rising Self-Buff / Empower / Stance Ignition Column
vec3 eval_rising_buff(vec2 uv, float prog, float s, float t_up, vec3 ink_c, vec3 mid_c, vec3 core_c) {
	float env = smoothstep(0.0, 0.12, prog) * (1.0 - smoothstep(0.74, 1.0, prog));
	vec2 p = (uv - vec2(0.5)) * 2.0;

	// Multi-layered ascending FBM qi-ribbons streaming brightly upward (UV.y + t_up).
	float stream_a = fbm3(vec2(uv.x * 6.4 + s * 1.13, uv.y * 2.5 + t_up * 1.65));
	float stream_b = fbm2(vec2(uv.x * 13.8 - s * 1.91, uv.y * 4.4 + t_up * 2.35));
	float fine_fil = pow(smoothstep(0.46, 0.88, stream_b), 1.6);
	float ribbons = pow(smoothstep(0.26, 0.84, stream_a * 0.64 + stream_b * 0.36), 1.28);

	// Luminous framing energy pillars hugging the portrait flanks while keeping center face airy.
	float x_abs = abs(p.x);
	float side_frame = smoothstep(0.14, 0.62, x_abs) * (1.0 - smoothstep(0.78, 0.97, x_abs));
	float inner_veil = (1.0 - smoothstep(0.0, 0.86, x_abs)) * 0.36;
	float vert_col = smoothstep(0.05, 0.28, 1.0 - uv.y) * smoothstep(0.04, 0.22, uv.y);

	// Radiant pooling base flare beneath the portrait feet.
	vec2 gp = vec2(p.x * 0.96, (uv.y - 0.82) * 3.4);
	float ground_halo = pow(clamp(1.0 - length(gp), 0.0, 1.0), 1.85) * (0.76 + 0.24 * stream_a);

	// Dual sweeping upward ignition surge bands climbing bottom-to-top.
	float surge_y1 = mix(0.94, 0.10, pow(prog, 0.78));
	float surge_y2 = mix(1.02, 0.22, pow(prog, 1.15));
	float surge_band1 = exp(-pow((uv.y - surge_y1) * 5.0, 2.0)) * (0.56 + 0.44 * side_frame);
	float surge_band2 = exp(-pow((uv.y - surge_y2) * 6.4, 2.0)) * (0.42 + 0.58 * side_frame) * 0.65;
	float surge_total = surge_band1 + surge_band2;

	float mid_w = ribbons * (side_frame * 1.18 + inner_veil) * vert_col + ground_halo * 1.12 + surge_total * 0.72;
	float core_w = pow(ribbons, 1.9) * side_frame * vert_col * 0.96 + fine_fil * side_frame * vert_col * 0.52 + ground_halo * 0.62 + surge_total * 0.74;
	vec3 warm_rim = mix(mid_c, core_c, 0.38);

	vec3 rgb = mix(ink_c, warm_rim, 0.88) * mid_w * 1.16 + core_c * core_w * 1.08;
	return rgb * env;
}

// Mode 1: Lush Healing Vitality Curtain
vec3 eval_healing_wash(vec2 uv, float prog, float s, float t_up, vec3 ink_c, vec3 mid_c, vec3 core_c) {
	float env = smoothstep(0.0, 0.14, prog) * (1.0 - smoothstep(0.76, 1.0, prog));
	vec2 p = (uv - vec2(0.5)) * 2.0;

	// Silky ascending pearlescent mist curtains rising across the portrait.
	float wave_x = uv.x + sin(uv.y * 5.6 + t_up * 1.75 + s) * 0.060;
	float curtain_a = fbm3(vec2(wave_x * 4.2 + s * 0.77, uv.y * 2.1 + t_up * 0.95));
	float curtain_b = fbm2(vec2(wave_x * 9.4 - s * 1.43, uv.y * 3.8 + t_up * 1.45));
	float mist_curtains = smoothstep(0.20, 0.82, curtain_a * 0.68 + curtain_b * 0.32);

	// Shimmering horizontal spring-water dew ripples + soft luminescence pockets.
	float ripple_phase = uv.y * 17.5 + t_up * 2.9 + curtain_a * 4.4 + s;
	float dew_ripples = pow(0.5 + 0.5 * sin(ripple_phase), 5.0) * smoothstep(0.30, 0.78, curtain_b);
	float bokeh_glow = pow(smoothstep(0.58, 0.92, fbm2(vec2(uv.x * 8.5 + s, uv.y * 6.5 + t_up * 1.3))), 2.0);

	// Dual gentle rising pearlescent vitality sweep waves lifting bottom-to-top.
	float sweep_y1 = mix(0.90, 0.12, pow(prog, 0.86));
	float sweep_y2 = mix(0.98, 0.28, pow(prog, 1.18));
	float soft_sweep = (exp(-pow((uv.y - sweep_y1) * 3.8, 2.0)) + 0.62 * exp(-pow((uv.y - sweep_y2) * 4.8, 2.0))) * (0.68 + 0.32 * curtain_a);

	// Soft radial vitality envelope strongest on lower/outer thirds, keeping face warmly luminous yet readable.
	float body_env = pow(clamp(1.0 - length(vec2(p.x * 0.92, p.y * 0.86)), 0.0, 1.0), 0.68);
	float rim_accent = smoothstep(0.22, 0.74, abs(p.x)) * (1.0 - smoothstep(0.80, 0.97, abs(p.x)));
	vec2 base_p = vec2(p.x * 0.95, (uv.y - 0.84) * 3.6);
	float base_spring = pow(clamp(1.0 - length(base_p), 0.0, 1.0), 1.9) * (0.72 + 0.28 * curtain_b);

	vec3 jade_tint = mix(mid_c, core_c, 0.32);
	vec3 pearl_core = mix(core_c, vec3(0.96, 1.0, 0.96), 0.36);

	float body_w = mist_curtains * (body_env * 0.74 + rim_accent * 0.76) + soft_sweep * body_env * 0.58 + base_spring * 0.72;
	float shimmer_w = dew_ripples * (body_env * 0.82 + rim_accent * 0.64) + soft_sweep * 0.48 + bokeh_glow * (body_env + rim_accent) * 0.56;

	vec3 rgb = mix(ink_c, jade_tint, 0.90) * body_w * 1.10 + pearl_core * shimmer_w * 1.02;
	return rgb * env;
}

// Mode 2: Ominous Descending Curse / Hex Veil
vec3 eval_curse_veil(vec2 uv, float prog, float s, float t_dn, vec3 ink_c, vec3 mid_c, vec3 core_c) {
	float env = smoothstep(0.0, 0.10, prog) * (1.0 - smoothstep(0.75, 1.0, prog));
	vec2 p = (uv - vec2(0.5)) * 2.0;

	// Creeping descending smoky shadow tendrils sinking downward (UV.y - t_dn).
	float drift_x = uv.x + sin(uv.y * 7.8 - t_dn * 2.2 + s * 1.3) * 0.056;
	float tendril_a = fbm3(vec2(drift_x * 6.4 + s * 1.27, uv.y * 2.9 - t_dn * 1.35));
	float tendril_b = fbm2(vec2(drift_x * 13.2 - s * 2.11, uv.y * 4.8 - t_dn * 1.95));
	float tendrils = pow(smoothstep(0.24, 0.82, tendril_a * 0.62 + tendril_b * 0.38), 1.22);

	// Upper-to-lower sinking compression hex band pressing downward across the afflicted portrait.
	float sink_y = mix(0.08, 0.90, pow(prog, 0.84));
	float sink_band = exp(-pow((uv.y - sink_y) * 4.6, 2.0));

	// Crisp double contracting octagonal hex-seal bands tightening inward.
	float hex_r1 = mix(0.90, 0.28, pow(prog, 0.86));
	float hex_r2 = mix(0.72, 0.18, pow(prog, 1.05));
	float oct_dist = max(max(abs(p.x), abs(p.y * 0.92)), (abs(p.x) + abs(p.y * 0.92)) * 0.7071);
	float hex_ring1 = (1.0 - smoothstep(0.010, 0.072, abs(oct_dist - hex_r1))) * (0.72 + 0.28 * tendril_b);
	float hex_ring2 = (1.0 - smoothstep(0.008, 0.056, abs(oct_dist - hex_r2))) * (0.64 + 0.36 * tendril_a) * 0.78;
	float hex_rings = hex_ring1 + hex_ring2;

	// Top-heavy ominous shroud framing upper shoulders & vertical portrait flanks.
	float top_weight = smoothstep(0.04, 0.68, 1.0 - uv.y * 0.68);
	float edge_frame = smoothstep(0.18, 0.68, abs(p.x)) * (1.0 - smoothstep(0.80, 0.97, abs(p.x)));

	vec3 curse_pigment = mix(ink_c * 1.8, mid_c, 0.82);
	vec3 curse_glint = mix(mid_c, core_c, 0.64);

	float shroud_w = tendrils * (edge_frame * 1.12 + top_weight * 0.50) + sink_band * (0.58 + 0.42 * tendril_a);
	float hex_w = hex_rings * 1.04 + sink_band * pow(tendrils, 1.8) * 0.58;

	vec3 rgb = curse_pigment * shroud_w * 1.12 + curse_glint * hex_w * 1.06;
	return rgb * env;
}

// Mode 3: Vivid Persistent Lingering Stance / Status Perimeter Aura (strict 0.0 center-face cutout)
vec3 eval_stance_perimeter(vec2 uv, float prog, float s, float t_up, float reduced, vec3 ink_c, vec3 mid_c, vec3 core_c) {
	// Smooth fade-in via progress; holds steady at progress = 1.0 for persistent lingering auras.
	float env = smoothstep(0.0, 0.16, prog);
	vec2 p = (uv - vec2(0.5)) * 2.0;

	// Rounded rectangle perimeter SDF hugging the outer portrait border while keeping center face 100% clear.
	float d = sd_rounded_box(p, vec2(0.75, 0.79), 0.14);
	// Strict interior cutout: strictly 0.0 for d <= -0.10 so painted faces remain crystal clear.
	float face_guard = smoothstep(-0.10, -0.02, d);
	float outer_band = face_guard * (1.0 - smoothstep(0.05, 0.21, d));
	float crisp_rim = face_guard * (1.0 - smoothstep(0.005, 0.056, abs(d - 0.014)));

	// Flowing rising perimeter flame/qi shimmer licking smoothly along the outer portrait frame.
	float perim_n = fbm3(vec2(uv.x * 5.8 + s * 1.37, uv.y * 3.6 + t_up * 1.05));
	float fine_n = fbm2(vec2(uv.x * 11.4 - s * 0.83, uv.y * 6.8 + t_up * 1.55));
	float flame_lick = pow(smoothstep(0.28, 0.86, perim_n * 0.65 + fine_n * 0.35), 1.30);
	float wisp_mod = 0.56 + 0.68 * flame_lick;

	// Traveling luminous qi glint gliding calmly around the perimeter (static under reduced_motion).
	float ang = atan(p.y, p.x);
	float orbit_phase = mix(t_up * 1.45 + s, s, reduced);
	float travel_glint = pow(0.5 + 0.5 * cos(ang * 2.0 - orbit_phase), 4.0) * crisp_rim;

	// Soft breathing pulse (held steady under reduced_motion).
	float breath = mix(0.86 + 0.14 * sin(t_up * 2.35 + s), 0.90, reduced);

	// Soft luminous corner bloom accents pinned to the 4 outer corners (strictly outside face_guard).
	float corner_rad = smoothstep(0.46, 0.88, abs(p.x) * abs(p.y));
	float corner_glint = pow(corner_rad, 1.35) * outer_band;

	vec3 rim_mid = mix(ink_c, mid_c, 0.90);
	vec3 rim_hot = mix(mid_c, core_c, 0.68);

	vec3 rgb = rim_mid * (outer_band * wisp_mod * 1.02 + corner_glint * 0.64);
	rgb += rim_hot * (crisp_rim * (0.64 + 0.56 * fine_n) * 0.92 + travel_glint * 0.72 + corner_glint * 0.48);
	return rgb * env * breath;
}

// Mode 4: Painterly Elemental Stance Ground Bed (curved qi footing pedestal + rising FBM wisps, zero hollow cutout)
vec3 eval_stance_ground_bed(vec2 uv, float prog, float s, float t_up, float reduced, vec3 ink_c, vec3 mid_c, vec3 core_c) {
	float env = smoothstep(0.0, 0.16, prog);
	float x_norm = (uv.x - 0.5) * 2.0;
	float x_abs = abs(x_norm);

	// Glowing curved horizontal qi foundation pool anchored along uv.y = 0.72..0.88 (thickest in center, graceful corner taper).
	float arc_y = 0.80 - 0.055 * (x_norm * x_norm);
	float horiz_taper = smoothstep(0.98, 0.22, x_abs);
	float pool_band = exp(-pow((uv.y - arc_y) / 0.125, 2.0)) * horiz_taper;
	float pool_core = exp(-pow((uv.y - arc_y) / 0.052, 2.0)) * smoothstep(0.92, 0.16, x_abs);

	// Organic upward-licking FBM elemental flames / qi wisps rising smoothly from uv.y = 0.85 up to uv.y = 0.12.
	float n_a = fbm3(vec2(uv.x * 5.6 + s * 1.19, uv.y * 2.8 + t_up * 1.15));
	float n_b = fbm2(vec2(uv.x * 11.2 - s * 1.73, uv.y * 5.0 + t_up * 1.75));
	float flame_field = pow(smoothstep(0.24, 0.84, n_a * 0.64 + n_b * 0.36), 1.20);
	float rise_env = smoothstep(0.08, 0.58, uv.y) * (1.0 - smoothstep(0.84, 0.96, uv.y));
	float flank_boost = 0.64 + 0.56 * smoothstep(0.16, 0.70, x_abs) * (1.0 - smoothstep(0.76, 0.98, x_abs));
	float wisps = flame_field * rise_env * horiz_taper * flank_boost;

	// Subtle horizontal qi shimmer gliding smoothly along the footing arc (frozen under reduced_motion).
	float glide_t = mix(t_up * 1.85, 0.0, reduced);
	float shimmer = (0.5 + 0.5 * sin(x_norm * 5.2 - glide_t + n_a * 2.4 + s)) * pool_core;
	float breath = mix(0.88 + 0.12 * sin(t_up * 2.25 + s), 0.92, reduced);

	vec3 bed_mid = mix(ink_c, mid_c, 0.92);
	vec3 bed_hot = mix(mid_c, core_c, 0.70);

	vec3 rgb = bed_mid * (pool_band * (0.86 + 0.34 * n_a) * 1.18 + wisps * 1.10);
	rgb += bed_hot * (pool_core * 0.86 + shimmer * 0.58 + pow(wisps, 1.55) * 0.74);
	return rgb * env * breath;
}

float eval_rising_sparks(vec2 uv, float t_rise, float s, float scale_x, float scale_y, float density) {
	vec2 gp = vec2(uv.x * scale_x + sin(uv.y * 5.2 + t_rise * 1.35 + s) * 0.42, uv.y * scale_y + t_rise);
	vec2 cell = floor(gp);
	vec2 f = fract(gp) - vec2(0.5);
	float rnd = hash12(cell + vec2(s * 3.17, s * 1.91));
	float active = step(1.0 - density, rnd);
	vec2 jitter = vec2(hash12(cell + vec2(17.3, 4.1)) - 0.5, hash12(cell + vec2(9.2, 27.7)) - 0.5) * 0.62;
	float d = length(f - jitter);
	float spark = exp(-pow(d / 0.115, 2.0)) * active;
	float twinkle = 0.55 + 0.45 * sin(t_rise * 5.5 + rnd * 31.4159);
	return spark * twinkle;
}

// Mode 5: Continuous Radiating Chân Khí Buff Mist & Rising Plumes (oversized ~1.7x portrait halo)
// Scales smoothly with `intensity`:
//   ~0.35 -> gentle wispy shoulder mist (1-2 stacks)
//   ~0.70 -> billowing qi-mist + rising flames (3-5 stacks)
//   ~1.00 -> Sovereign Qi-Overflow blazing plumes, corona & spark shower (6+ stacks / Empowered)
vec3 eval_buff_qi_mist(vec2 uv, float prog, float s, float t_mist, float inten_raw, float reduced, vec3 ink_c, vec3 mid_c, vec3 core_c) {
	float env = smoothstep(0.0, 0.14, prog);
	float inten = clamp(inten_raw, 0.0, 1.5);
	float tier_billow = smoothstep(0.28, 0.72, inten);
	float tier_sovereign = smoothstep(0.64, 1.02, inten);

	// Elliptical portrait boundary centered slightly low so plumes rise taller above top shoulders (y < 0.5).
	vec2 c = uv - vec2(0.5, 0.54);
	float r = length(vec2(c.x * 1.08, c.y * 0.94));
	float top_rise = smoothstep(0.58, 0.12, uv.y);
	float shoulder_band = smoothstep(0.68, 0.24, uv.y);

	// Soft/clear inner core so portrait face stays sharp; radiating energy blooms across r ~ 0.24..0.47+.
	float inner_clear = smoothstep(0.17, 0.27, r);
	float outer_reach = mix(0.41, 0.49, clamp(inten, 0.0, 1.15)) + top_rise * mix(0.06, 0.15, clamp(inten, 0.0, 1.15));
	float radial_env = inner_clear * (1.0 - smoothstep(outer_reach * 0.62, outer_reach, r));
	float soft_core_halo = (1.0 - smoothstep(0.14, 0.34, r)) * 0.12 * clamp(inten, 0.0, 1.0);

	// Upward-advecting multi-layered FBM qi-mist and rising flame plumes.
	float sway_x = uv.x + sin(uv.y * 6.4 + t_mist * 1.35 + s * 0.7) * 0.032;
	float mist_a = fbm3(vec2(sway_x * 4.8 + s * 1.11, uv.y * 2.6 + t_mist * 0.78));
	float mist_b = fbm2(vec2(sway_x * 9.8 - s * 1.63, uv.y * 4.4 + t_mist * 1.32));
	float wisps = smoothstep(0.22, 0.84, mist_a * 0.65 + mist_b * 0.35);

	// Higher-turbulence rising plumes licking upward past the top shoulders at medium/high stacks.
	float plume_n = fbm3(vec2(sway_x * 7.6 + mist_a * 0.45 - s * 0.89, uv.y * 3.4 + t_mist * 1.68));
	float plumes = pow(smoothstep(0.32, 0.88, plume_n * 0.68 + mist_b * 0.32), 1.35)
			* (0.45 + 0.95 * top_rise) * tier_billow;

	// Sovereign Qi-Overflow corona hugging the elliptical portrait rim + soaring crown flames.
	float corona_ring = exp(-pow((r - 0.285) / 0.052, 2.0)) * (0.65 + 0.55 * mist_b) * (0.28 + 0.88 * tier_sovereign);
	float crown_blaze = pow(smoothstep(0.42, 0.90, plume_n), 1.65)
			* smoothstep(0.52, 0.10, uv.y) * smoothstep(0.42, 0.08, abs(c.x)) * tier_sovereign;

	// Fine upward-drifting glowing qi-sparks constrained to the radiating mist & shoulder zone.
	float spark_mask = radial_env * (0.48 + 0.65 * shoulder_band);
	float spark_density = mix(0.14, 0.38, clamp(inten, 0.0, 1.0));
	float sparks_lo = eval_rising_sparks(uv, t_mist * 1.85, s + 1.7, 13.0, 15.0, spark_density);
	float sparks_hi = eval_rising_sparks(uv, t_mist * 2.55, s + 9.3, 21.0, 23.0, spark_density * 0.82);
	float sparks = (sparks_lo + sparks_hi * 0.85) * spark_mask * (0.40 + 0.85 * clamp(inten, 0.0, 1.15));

	// Gentle breathing pulse (held steady under reduced_motion).
	float breath = mix(0.89 + 0.11 * sin(t_mist * 2.25 + s), 0.93, reduced);

	// Color layering: ink-grounded mid_color mist -> warm rising plumes -> incandescent core_color tips & sparks.
	vec3 mist_col = mix(ink_c, mid_c, 0.88);
	vec3 plume_col = mix(mid_c, core_c, 0.44 + 0.28 * tier_sovereign);

	float mist_w = (wisps * radial_env * (0.72 + 0.42 * shoulder_band) + soft_core_halo) * mix(0.42, 1.10, clamp(inten, 0.0, 1.15));
	float plume_w = (plumes * radial_env * 1.18 + corona_ring * 0.82) * mix(0.35, 1.18, clamp(inten, 0.0, 1.15));
	float core_w = crown_blaze * 0.96 + corona_ring * 0.56 * tier_sovereign + pow(plumes * radial_env, 1.75) * 0.72 + sparks * 1.15;

	vec3 rgb = mist_col * mist_w + plume_col * plume_w + core_c * core_w;
	return rgb * env * breath;
}

void fragment() {
	float reduced = step(0.5, reduced_motion);

	// Strict 4-edge feathered quad guard: strictly 0.0 at every border & corner so zero hard box ever clips.
	float edge_x = smoothstep(EDGE_MIN, EDGE_FADE, UV.x) * (1.0 - smoothstep(1.0 - EDGE_FADE, 1.0 - EDGE_MIN, UV.x));
	float edge_y = smoothstep(EDGE_MIN, EDGE_FADE, UV.y) * (1.0 - smoothstep(1.0 - EDGE_FADE, 1.0 - EDGE_MIN, UV.y));
	float quad_guard = edge_x * edge_y;

	// Dedicated 8% smooth 4-edge guard for oversized mode 5 Chân Khí mist.
	float mist_guard = smoothstep(0.0, 0.08, UV.x) * smoothstep(0.0, 0.08, 1.0 - UV.x)
			* smoothstep(0.0, 0.08, UV.y) * smoothstep(0.0, 0.08, 1.0 - UV.y);

	float t_up = mix(TIME, progress * 0.35, reduced);
	float t_dn = mix(TIME, progress * 0.35, reduced);
	float live_clock = (time_s > 0.0001) ? time_s : TIME;
	float t_mist = mix(live_clock + progress * 0.5, progress * 0.35, reduced);

	// Branchless mode selection: 0=Rising Buff, 1=Healing Wash, 2=Curse Veil, 3=Stance Perimeter, 4=Stance Ground Bed, 5=Buff Qi Mist.
	float w0 = 1.0 - step(0.5, abs(mode - 0.0));
	float w1 = 1.0 - step(0.5, abs(mode - 1.0));
	float w2 = 1.0 - step(0.5, abs(mode - 2.0));
	float w3 = 1.0 - step(0.5, abs(mode - 3.0));
	float w4 = 1.0 - step(0.5, abs(mode - 4.0));
	float w5 = 1.0 - step(0.5, abs(mode - 5.0));

	vec3 ink_c = ink_color.rgb;
	vec3 mid_c = mid_color.rgb;
	vec3 core_c = core_color.rgb;

	vec3 active_rgb = eval_rising_buff(UV, progress, seed, t_up, ink_c, mid_c, core_c) * w0
			+ eval_healing_wash(UV, progress, seed, t_up, ink_c, mid_c, core_c) * w1
			+ eval_curse_veil(UV, progress, seed, t_dn, ink_c, mid_c, core_c) * w2
			+ eval_stance_perimeter(UV, progress, seed, t_up, reduced, ink_c, mid_c, core_c) * w3
			+ eval_stance_ground_bed(UV, progress, seed, t_up, reduced, ink_c, mid_c, core_c) * w4
			+ eval_buff_qi_mist(UV, progress, seed, t_mist, intensity, reduced, ink_c, mid_c, core_c) * w5;

	float active_guard = mix(quad_guard, mist_guard, w5);
	float calm_scale = mix(1.0, REDUCED_INTENSITY, reduced);
	vec3 final_rgb = active_rgb * calm_scale * active_guard;
	float final_a = clamp(opacity * active_guard, 0.0, 1.0);
	COLOR = vec4(final_rgb * final_a, final_a * COLOR.a);
}
