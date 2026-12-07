shader_type canvas_item;
render_mode blend_mix, unshaded;

// Procedural Animated Glowing Fracture Fissure & Impact Crater Shader (Prototype A — FightVfxLayer).
// Target pipeline: Godot 4.7 CanvasItem (Forward+/Mobile/Compatibility).
// Complexity: medium (analytic 3x3 Voronoi cell-edge distance f2 - f1 + FBM; 0 texture reads).
// Renders earthen impact fracture cracks splitting radially outward on strike, flaring incandescent
// during [0.05..0.30], cooling into charred fissures, and dissolving smoothly over [0.65..1.0],
// accompanied by an expanding shockwave dust ring.

group_uniforms FissureTimeline;
uniform float progress : hint_range(0.0, 1.0) = 0.28;
uniform float opacity : hint_range(0.0, 1.0) = 0.94;
uniform float reduced_motion : hint_range(0.0, 1.0) = 0.0;

group_uniforms FissurePalette;
uniform vec4 mid_color : source_color = vec4(0.749, 0.482, 0.204, 1.0);
uniform vec4 core_color : source_color = vec4(0.957, 0.855, 0.580, 1.0);
uniform vec4 scorch_color : source_color = vec4(0.118, 0.075, 0.052, 1.0);
uniform float seed : hint_range(0.0, 100.0) = 1.0;
uniform float energy_boost : hint_range(0.75, 2.2) = 1.0;

const float CELL_SCALE = 3.4;
const float CRACK_WIDTH_BASE = 0.078;

vec2 hash22(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.xx + p3.yz) * p3.zy);
}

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

// Returns analytic Voronoi edge distance (f2 - f1) for sharp crystalline/stone fracture lines.
float voronoi_edge(vec2 x, float s) {
	vec2 n = floor(x);
	vec2 f = fract(x);
	float f1 = 8.0;
	float f2 = 8.0;

	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = vec2(float(i), float(j));
			vec2 o = hash22(n + g + vec2(s * 1.73, s * 2.19));
			vec2 r = g + (0.14 + 0.72 * o) - f;
			float d = dot(r, r);
			float is_closer = step(d, f1);
			f2 = mix(min(f2, d), f1, is_closer);
			f1 = min(f1, d);
		}
	}
	return sqrt(f2) - sqrt(f1);
}

void fragment() {
	vec2 p = (UV - vec2(0.5)) * 2.0;
	float r = length(p);
	float ang = atan(p.y, p.x);
	float reduced = step(0.5, reduced_motion);

	// Radial polar-warped domain so fracture veins radiate naturally from impact epicenter.
	float warp_n = value_noise(p * 4.2 + vec2(seed * 2.1, seed * 1.3)) - 0.5;
	vec2 radial_dir = p / max(r, 0.001);
	vec2 warped_p = p * CELL_SCALE + radial_dir * (0.28 * sin(ang * 5.0 + seed)) + vec2(warp_n * 0.42);
	float edge_d = voronoi_edge(warped_p, seed);

	// Secondary fine tributary crack network for high-craft fractured stone realism.
	float edge_fine = voronoi_edge(warped_p * 1.85 + vec2(3.7, -2.1), seed + 11.3);

	// Propagating radial fracture wavefront: splits outward swiftly during progress [0.0..0.34].
	float split_ease = 1.0 - pow(1.0 - clamp(progress / 0.38, 0.0, 1.0), 3.0);
	float blast_r = mix(mix(0.06, 0.90, split_ease), 0.78, reduced);
	float inside_blast = 1.0 - smoothstep(blast_r - 0.16, blast_r + 0.06, r);
	float radial_taper = 1.0 - smoothstep(0.18, 0.92, r);

	// Crack width narrows toward outer tips and widens near impact epicenter.
	float crack_w = CRACK_WIDTH_BASE * mix(1.45, 0.50, clamp(r, 0.0, 1.0));
	// Softened painterly dark-umber mist outer border instead of harsh dry edges.
	float trench_mask = (1.0 - smoothstep(crack_w * 0.35, crack_w * 2.10, edge_d)) * inside_blast * radial_taper;
	float molten_core = (1.0 - smoothstep(0.0, crack_w * 0.72, edge_d)) * inside_blast * radial_taper;
	float fine_crack = (1.0 - smoothstep(0.0, crack_w * 0.56, edge_fine)) * inside_blast * (1.0 - smoothstep(0.08, 0.76, r)) * 0.70;

	// Central crushed impact crater bowl + lush incandescent golden-amber shockwave bloom (0.0..0.28).
	float crater_core = (1.0 - smoothstep(0.06, 0.38, r + warp_n * 0.09)) * inside_blast;
	float impact_bloom_t = smoothstep(0.0, 0.06, progress) * (1.0 - smoothstep(0.14, 0.32, progress));
	float impact_bloom = (1.0 - smoothstep(0.02, 0.54, r + warp_n * 0.07)) * impact_bloom_t * mix(1.0, 0.55, reduced);
	float umber_mist = (1.0 - smoothstep(0.10, 0.78, r + warp_n * 0.14)) * inside_blast * (0.45 + 0.55 * value_noise(p * 3.4 - vec2(progress * 1.4, seed)));

	// Incandescent flare peak [0.04..0.32], cooling gracefully into warm glowing embers [0.32..0.76].
	float eb = energy_boost;
	float boost_hi = max(0.0, eb - 1.0);
	float flare_in = smoothstep(0.0, 0.06, progress);
	float flare_hot = flare_in * (1.0 - smoothstep(0.24, 0.72, progress));
	float glow_power = mix(0.32, 1.15 * (0.80 + 0.22 * eb), flare_hot) * mix(1.0, 0.68, reduced);
	float fade_out = 1.0 - smoothstep(0.64, 1.0, progress);

	// Primary painterly expanding dust-and-ember shockwave ring.
	float ring_p = clamp(progress / 0.62, 0.0, 1.0);
	float ring_r = mix(0.12, 0.88, 1.0 - pow(1.0 - ring_p, 2.5));
	float dust_grain = value_noise(vec2(ang * 3.0 + seed, r * 10.0 - progress * 4.0));
	float ring_band = (1.0 - smoothstep(0.02, 0.13, abs(r - ring_r)))
			* smoothstep(0.0, 0.08, ring_p)
			* (1.0 - smoothstep(0.36, 1.0, ring_p))
			* (0.58 + 0.42 * dust_grain)
			* (1.0 - reduced * 0.65);

	// Secondary crisp glowing shockwave ripple ring expanding cleanly behind the fracture veins.
	float ripple_p = clamp((progress - 0.05) / 0.58, 0.0, 1.0);
	float ripple_r = mix(0.08, 0.92, 1.0 - pow(1.0 - ripple_p, 2.2));
	float ripple_ring = (1.0 - smoothstep(0.008, 0.052, abs(r - ripple_r)))
			* smoothstep(0.0, 0.07, ripple_p)
			* (1.0 - smoothstep(0.45, 1.0, ripple_p))
			* (1.0 - reduced * 0.55);

	// Compose warm dark-umber mist -> blazing molten midtone -> incandescent golden-amber bloom & ripple.
	float crack_vis = clamp(trench_mask * 0.90 + fine_crack * 0.78 + crater_core * 0.62 + umber_mist * 0.34, 0.0, 1.0);
	float heat_mask = clamp((molten_core * 1.15 + fine_crack * 0.62 + crater_core * 0.58 + impact_bloom * 0.85) * glow_power, 0.0, 1.0);

	vec3 warm_umber = mix(scorch_color.rgb, mid_color.rgb * 0.36, 0.46);
	vec3 hot_core = mix(core_color.rgb, vec3(1.0, 0.96, 0.84), clamp(boost_hi * 0.42, 0.0, 0.46));
	vec3 crack_rgb = mix(warm_umber, mid_color.rgb * (1.04 + 0.20 * eb), clamp(heat_mask * (1.06 + 0.14 * eb), 0.0, 1.0));
	crack_rgb = mix(crack_rgb, hot_core * (1.04 + 0.24 * eb), clamp(pow(molten_core, 1.22) * flare_hot * (1.06 + 0.18 * eb) + impact_bloom * (0.86 + 0.14 * eb), 0.0, 1.0));
	crack_rgb += hot_core * ((molten_core * flare_hot * 0.26 + impact_bloom * 0.34) * boost_hi);

	vec3 dust_rgb = mix(warm_umber * 1.35, mid_color.rgb * (0.98 + 0.16 * eb), 0.66);
	vec3 ripple_rgb = mix(mid_color.rgb * (1.04 + 0.18 * eb), hot_core * (1.04 + 0.22 * eb), 0.70);
	vec3 rgb = mix(dust_rgb, crack_rgb, clamp(crack_vis * 1.22 + impact_bloom * 0.85, 0.0, 1.0));
	rgb = mix(rgb, ripple_rgb, clamp(ripple_ring * 0.88, 0.0, 1.0));

	// Guard outer quad boundary so no rectangular edge ever clips.
	float quad_clip = 1.0 - smoothstep(0.82, 0.98, r);
	float total_a = clamp(
			max(max(crack_vis * fade_out, impact_bloom * 0.92), max(ring_band * 0.62, ripple_ring * 0.82))
			* quad_clip * opacity,
			0.0,
			1.0
	);
	COLOR = vec4(rgb, total_a * COLOR.a);
}
