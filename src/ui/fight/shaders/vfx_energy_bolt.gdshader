shader_type canvas_item;
render_mode blend_mix, unshaded;

// Procedural Traveling Elemental Projectile Shader (Prototype A+ — FightVfxLayer).
// Target pipeline: Godot 4.7 CanvasItem (Forward+/Mobile/Compatibility).
// Complexity: medium (analytic 2D FBM + SDF shapes, 0 texture reads, 0 loops, 0 dynamic branches).
// Renders 4 distinct lush painterly elemental projectiles traveling along +X in local UV space:
//   mode = 0 : Luminous Qi Comet / Seismic Orb Wave (incandescent core + FBM plasma comet tail)
//   mode = 1 : Sweeping Sword-Qi Crescent Wave (curved crescent blade-wave + trailing wind wisps)
//   mode = 2 : Ethereal Piercing Qi-Lance / Light-Blade (blazing condensed spear + streaks)
//   mode = 3 : Graceful Swirling Qi Ribbon / Petal Stream (dual-helix silk + mist + sparkles)
// Strictly blend_mix with soft 4-side edge feathering so zero rectangular border ever clips.

group_uniforms BoltConfig;
uniform int mode : hint_range(0, 3) = 0;
uniform float progress : hint_range(0.0, 1.0) = 0.35;
uniform float opacity : hint_range(0.0, 1.0) = 0.96;
uniform float seed : hint_range(0.0, 100.0) = 1.0;
uniform float reduced_motion : hint_range(0.0, 1.0) = 0.0;
uniform float energy_boost : hint_range(0.75, 2.2) = 1.0;

group_uniforms BoltPalette;
uniform vec4 ink_color : source_color = vec4(0.14, 0.10, 0.08, 1.0);
uniform vec4 mid_color : source_color = vec4(0.75, 0.48, 0.20, 1.0);
uniform vec4 core_color : source_color = vec4(0.96, 0.88, 0.65, 1.0);

const float PI_VAL = 3.14159265;
const float COMET_HEAD_X = 0.72;
const float CRESCENT_LEAD_X = 0.82;
const float LANCE_TIP_X = 0.90;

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
	return 0.62 * value_noise(p) + 0.38 * value_noise(p * 2.13 + vec2(4.3, 1.9));
}

float fbm3(vec2 p) {
	float v = 0.54 * value_noise(p);
	v += 0.30 * value_noise(p * 2.07 + vec2(3.7, 5.1));
	v += 0.16 * value_noise(p * 4.21 + vec2(8.2, 2.4));
	return v;
}

// Mode 0: Luminous Qi Comet / Seismic Orb Wave -> vec4(body_alpha, mid_weight, core_weight, halo_weight)
vec4 eval_qi_comet(vec2 uv, float flow_t, float s) {
	vec2 head_d = vec2((uv.x - COMET_HEAD_X) * 1.48, (uv.y - 0.50) * 2.12);
	float dh = length(head_d);

	float n1 = fbm3(vec2(uv.x * 5.2 - flow_t * 1.55 + s * 1.31, (uv.y - 0.50) * 6.4 + s * 0.73));
	float n2 = fbm2(vec2(uv.x * 10.6 - flow_t * 2.35 + s * 2.17, (uv.y - 0.50) * 10.8));

	float orb_core = 1.0 - smoothstep(0.06, 0.24, dh + (n1 - 0.5) * 0.06);
	float orb_body = 1.0 - smoothstep(0.16, 0.44, dh + (n1 - 0.5) * 0.14);
	float orb_halo = 1.0 - smoothstep(0.24, 0.68, dh + (n1 - 0.5) * 0.16);

	float tail_u = clamp((uv.x - 0.04) / (COMET_HEAD_X - 0.02), 0.0, 1.0);
	float tail_env = smoothstep(0.0, 0.22, tail_u) * (1.0 - smoothstep(0.70, 0.80, uv.x));
	float spine_y = 0.50 + sin(uv.x * 10.5 - flow_t * 2.5 + s) * 0.062 * (1.0 - tail_u);
	float half_w = mix(0.045, 0.255, pow(tail_u, 0.62));
	float dy_tail = abs(uv.y - spine_y);

	float wisp_n = n1 * 0.64 + n2 * 0.36;
	float tail_body = (1.0 - smoothstep(half_w * 0.20, half_w * (0.95 + 0.48 * n1), dy_tail))
			* tail_env
			* smoothstep(0.18, 0.76, wisp_n + tail_u * 0.34);
	float tail_core = (1.0 - smoothstep(0.0, half_w * 0.34, dy_tail))
			* tail_env
			* pow(tail_u, 1.15)
			* (0.60 + 0.40 * n2);

	float body_a = clamp(max(orb_body, tail_body * 0.92) + orb_halo * 0.38, 0.0, 1.0);
	float mid_w = clamp(max(orb_body * 0.96, tail_body * 0.86) + orb_halo * 0.24, 0.0, 1.0);
	float core_w = clamp(max(orb_core, tail_core * 0.82), 0.0, 1.0);
	float halo_w = clamp(orb_halo * 0.54 + tail_body * 0.26, 0.0, 1.0);
	return vec4(body_a, mid_w, core_w, halo_w);
}

// Mode 1: Sweeping Sword-Qi Crescent Wave -> vec4(body_alpha, mid_weight, core_weight, halo_weight)
vec4 eval_sword_crescent(vec2 uv, float flow_t, float s) {
	float y_c = (uv.y - 0.50) * 2.0;
	float y2 = y_c * y_c;
	// Parabolic forward-facing crescent blade spine sweeping sharply back at top/bottom wings.
	float x_lead = CRESCENT_LEAD_X - 0.56 * y2;
	float tip_env = pow(clamp(1.0 - y2 / 0.82, 0.0, 1.0), 0.62);
	float blade_thick = mix(0.032, 0.245, tip_env);
	float dx = x_lead - uv.x;

	float wind_n = fbm3(vec2(uv.x * 7.2 - flow_t * 2.75 + s * 1.13, y_c * 6.2 + s * 0.89));
	float fine_n = value_noise(vec2(uv.x * 16.0 - flow_t * 4.1 + s * 2.71, y_c * 14.0));

	float lead_front = smoothstep(-0.024, 0.012, dx);
	float lead_razor = lead_front * (1.0 - smoothstep(0.010, 0.068 * max(0.32, tip_env), dx)) * tip_env;

	float body_back = 1.0 - smoothstep(blade_thick * 0.42, blade_thick * (1.04 + 0.36 * wind_n), dx);
	float crescent_body = lead_front * body_back * smoothstep(0.02, 0.16, tip_env);

	// Streaming turbulent wind/steel wisps trailing behind the crescent wave.
	float wake_len = mix(0.10, 0.58, pow(tip_env, 0.72));
	float wake_env = smoothstep(0.01, 0.09, dx) * (1.0 - smoothstep(wake_len * 0.32, wake_len, dx));
	float wake_streaks = wake_env * smoothstep(0.24, 0.78, wind_n * 0.62 + fine_n * 0.38) * smoothstep(0.03, 0.20, tip_env);

	// Feathered luminous cutting aura just ahead of the crescent arc.
	float front_aura = (1.0 - smoothstep(0.0, 0.088, abs(dx))) * tip_env * 0.44;
	float blade_inner_glow = crescent_body * smoothstep(0.56, 1.0, 1.0 - dx / max(blade_thick, 0.02)) * 0.58;

	float body_a = clamp(max(crescent_body, wake_streaks * 0.82) + front_aura * 0.58, 0.0, 1.0);
	float mid_w = clamp(crescent_body * (0.72 + 0.28 * wind_n) + wake_streaks * 0.68, 0.0, 1.0);
	float core_w = clamp(lead_razor * 1.15 + blade_inner_glow, 0.0, 1.0);
	float halo_w = clamp(front_aura + wake_streaks * 0.34, 0.0, 1.0);
	return vec4(body_a, mid_w, core_w, halo_w);
}

// Mode 2: Ethereal Piercing Qi-Lance / Light-Blade -> vec4(body_alpha, mid_weight, core_weight, halo_weight)
vec4 eval_qi_lance(vec2 uv, float flow_t, float s) {
	float y_abs = abs(uv.y - 0.50);

	float tip_t = clamp((LANCE_TIP_X - uv.x) / 0.20, 0.0, 1.0);
	float head_w = 0.148 * pow(tip_t, 0.80) * (1.0 - smoothstep(LANCE_TIP_X - 0.01, LANCE_TIP_X + 0.02, uv.x));
	float shaft_u = clamp((uv.x - 0.04) / 0.68, 0.0, 1.0);
	float shaft_w = mix(0.018, 0.090, pow(shaft_u, 0.66));
	float lance_w = mix(shaft_w, head_w, smoothstep(0.64, 0.72, uv.x))
			* (1.0 - smoothstep(0.89, 0.925, uv.x))
			* smoothstep(0.03, 0.12, uv.x);

	float streak_n = fbm3(vec2(uv.x * 9.0 - flow_t * 3.3 + s * 1.71, (uv.y - 0.50) * 14.0 + s * 0.63));
	float lance_core = 1.0 - smoothstep(0.0, max(0.006, lance_w * 0.44), y_abs);
	float lance_body = 1.0 - smoothstep(max(0.008, lance_w * 0.34), max(0.016, lance_w * (1.06 + 0.38 * streak_n)), y_abs);
	float lance_halo = (1.0 - smoothstep(max(0.014, lance_w * 0.68), max(0.042, lance_w * 2.25), y_abs))
			* smoothstep(0.06, 0.34, uv.x)
			* (1.0 - smoothstep(0.88, 0.95, uv.x));

	// Diamond-bright shoulder glint near the spearhead core.
	float d_glint = length(vec2((uv.x - 0.76) * 2.15, (uv.y - 0.50) * 3.10));
	float glint = (1.0 - smoothstep(0.04, 0.32, d_glint)) * 0.72;

	float body_a = clamp(lance_body * (0.76 + 0.24 * streak_n) + lance_halo * 0.46 + glint * 0.48, 0.0, 1.0);
	float mid_w = clamp(lance_body * 0.92 + lance_halo * 0.32, 0.0, 1.0);
	float core_w = clamp(lance_core * 1.12 + glint * 0.82, 0.0, 1.0);
	float halo_w = clamp(lance_halo * 0.62 + glint * 0.52, 0.0, 1.0);
	return vec4(body_a, mid_w, core_w, halo_w);
}

// Mode 3: Graceful Swirling Qi Ribbon / Petal Stream -> vec4(body_alpha, mid_weight, core_weight, halo_weight)
vec4 eval_swirl_ribbon(vec2 uv, float flow_t, float s) {
	float x_env = smoothstep(0.03, 0.24, uv.x) * (1.0 - smoothstep(0.76, 0.94, uv.x));
	float phase = uv.x * 13.2 - flow_t * 3.0 + s * 1.91;
	float amp = mix(0.055, 0.165, sin(clamp(uv.x, 0.0, 1.0) * PI_VAL));

	float y1 = 0.50 + sin(phase) * amp;
	float y2 = 0.50 + sin(phase + PI_VAL) * amp * 0.88;

	float mist_n = fbm3(vec2(uv.x * 5.0 - flow_t * 1.6 + s * 0.83, (uv.y - 0.50) * 6.0 + s * 1.41));
	float spark_n = value_noise(vec2(uv.x * 22.0 - flow_t * 3.4 + s * 3.13, (uv.y - 0.50) * 20.0 + s * 2.27));

	float w1 = mix(0.024, 0.068, 0.5 + 0.5 * cos(phase)) * (0.76 + 0.34 * mist_n);
	float w2 = mix(0.020, 0.058, 0.5 + 0.5 * cos(phase + PI_VAL)) * (0.76 + 0.34 * mist_n);

	float strand1 = (1.0 - smoothstep(w1 * 0.22, w1, abs(uv.y - y1))) * x_env;
	float strand2 = (1.0 - smoothstep(w2 * 0.22, w2, abs(uv.y - y2))) * x_env * 0.88;
	float core1 = (1.0 - smoothstep(0.0, w1 * 0.36, abs(uv.y - y1))) * x_env;
	float core2 = (1.0 - smoothstep(0.0, w2 * 0.32, abs(uv.y - y2))) * x_env * 0.78;

	// Soft feathery mist envelope and fine glittering highlights.
	float mist_env = (1.0 - smoothstep(0.06, 0.34, abs(uv.y - 0.50))) * x_env * (0.36 + 0.64 * mist_n);
	float sparkles = pow(smoothstep(0.74, 0.96, spark_n), 2.0) * mist_env * 1.28;

	float body_a = clamp(max(max(strand1, strand2), mist_env * 0.64) + sparkles * 0.65, 0.0, 1.0);
	float mid_w = clamp(max(strand1, strand2) * 0.94 + mist_env * 0.50, 0.0, 1.0);
	float core_w = clamp(max(core1, core2) + sparkles, 0.0, 1.0);
	float halo_w = clamp(mist_env * 0.60 + sparkles * 0.45, 0.0, 1.0);
	return vec4(body_a, mid_w, core_w, halo_w);
}

void fragment() {
	float reduced = step(0.5, reduced_motion);
	float flow_t = mix(TIME * 2.6 + progress * 2.8, progress * 0.45, reduced);

	// Branchless mode evaluation & selection.
	float mf = float(mode);
	float w0 = 1.0 - step(0.5, abs(mf - 0.0));
	float w1 = 1.0 - step(0.5, abs(mf - 1.0));
	float w2 = 1.0 - step(0.5, abs(mf - 2.0));
	float w3 = 1.0 - step(0.5, abs(mf - 3.0));

	vec4 res = eval_qi_comet(UV, flow_t, seed) * w0
			+ eval_sword_crescent(UV, flow_t, seed) * w1
			+ eval_qi_lance(UV, flow_t, seed) * w2
			+ eval_swirl_ribbon(UV, flow_t, seed) * w3;

	// Strict soft edge guard on all 4 quad sides so zero rectangular border EVER appears.
	float edge_x = smoothstep(0.02, 0.12, UV.x) * (1.0 - smoothstep(0.91, 0.985, UV.x));
	float edge_y = smoothstep(0.02, 0.13, UV.y) * (1.0 - smoothstep(0.87, 0.98, UV.y));
	float quad_guard = edge_x * edge_y;

	// 3-stop painterly luminous shading from icon-sampled palette, scaled cleanly by energy_boost.
	float eb = energy_boost;
	float boost_hi = max(0.0, eb - 1.0);
	vec3 outer_tint = mix(ink_color.rgb, mid_color.rgb * (0.72 * mix(0.92, 1.24, clamp(eb - 0.75, 0.0, 1.0))), 0.58);
	vec3 rgb = mix(outer_tint, mid_color.rgb * (1.18 * (0.84 + 0.16 * eb)), clamp(res.y * (1.00 + 0.14 * eb), 0.0, 1.0));
	vec3 hot_core = mix(core_color.rgb, vec3(1.0, 0.98, 0.92), clamp(boost_hi * 0.42, 0.0, 0.48));
	rgb = mix(rgb, hot_core * (1.02 + 0.22 * eb), clamp(res.z * (0.86 + 0.14 * eb), 0.0, 1.0));
	rgb += mid_color.rgb * (res.w * 0.24 * eb) + hot_core * (res.z * boost_hi * 0.30);

	float fade_in = smoothstep(0.0, 0.09, progress);
	float fade_out = 1.0 - smoothstep(0.82, 1.0, progress);
	float glow_fullness = clamp(res.x + res.w * boost_hi * 0.34, 0.0, 1.0);
	float final_a = clamp(glow_fullness * quad_guard * fade_in * fade_out * opacity, 0.0, 1.0);
	COLOR = vec4(rgb, final_a * COLOR.a);
}
