shader_type canvas_item;
render_mode blend_mix, unshaded;

// Procedural Hand-Painted Sumi-Ink Shockwave, Ripple, Lotus & Array Ring Shader.
// Target pipeline: Godot 4.7 CanvasItem (Forward+/Mobile/Compatibility). Complexity: low (analytic angular harmonics + FBM).
// Renders 1 to 3 concentric wet-ink brushstrokes expanding smoothly from center, thinning organically,
// and dissolving via parchment ink-grain erosion toward progress = 1.0. Strictly blend_mix.

group_uniforms RingTimeline;
uniform float progress : hint_range(0.0, 1.0) = 0.35;
uniform float opacity : hint_range(0.0, 1.0) = 0.88;
uniform float reduced_motion : hint_range(0.0, 1.0) = 0.0;

group_uniforms RingStyle;
uniform vec4 ring_color : source_color = vec4(0.788, 0.635, 0.353, 1.0);
uniform vec4 core_color : source_color = vec4(0.957, 0.898, 0.753, 1.0);
uniform float ring_count : hint_range(1.0, 3.0) = 1.0;
uniform float ring_thickness : hint_range(0.01, 0.25) = 0.068;
uniform float seed : hint_range(0.0, 100.0) = 1.0;

const vec3 SUMI_OUTER = vec3(0.075, 0.052, 0.042);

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
	float v = 0.0;
	v += 0.60 * value_noise(p);
	v += 0.40 * value_noise(p * 2.17 + vec2(5.2, 1.3));
	return v;
}

// Seamless angular brush-pressure variation around the circle (zero seam at +/- PI).
float angular_brush_wobble(float ang, float s) {
	float w = sin(ang * 3.0 + s * 1.7) * 0.45
			+ cos(ang * 5.0 - s * 2.3) * 0.32
			+ sin(ang * 8.0 + s * 3.9) * 0.23;
	return w;
}

// Evaluates one hand-painted ink ring: returns vec2(ring_alpha, core_filament).
vec2 eval_ring(float r, float ang, float p_ring, float base_thick, float s, float grain, float reduced) {
	float alive = step(0.001, p_ring) * (1.0 - step(1.0, p_ring));
	float eased = 1.0 - pow(1.0 - clamp(p_ring, 0.0, 1.0), 3.0);
	float target_r = mix(mix(0.14, 0.86, eased), mix(0.36, 0.72, eased), reduced);

	// Hand-painted radius perturbation + calligraphic pressure thickness modulation.
	float wobble = angular_brush_wobble(ang, s);
	float r_mod = target_r + wobble * 0.032;
	float thick = base_thick * mix(1.20, 0.42, eased) * (0.82 + 0.32 * cos(ang * 2.0 + s * 1.1));
	thick = max(thick, 0.008);

	float dist = abs(r - r_mod);
	float edge_noise = (grain - 0.5) * thick * 0.95;
	float body = 1.0 - smoothstep(thick * 0.32, thick + edge_noise, dist);
	float core = 1.0 - smoothstep(0.0, thick * 0.36, dist);

	// Smooth fade-in and organic ink-grain erosion toward p_ring -> 1.0.
	float fade_in = smoothstep(0.0, 0.14, p_ring);
	float erode_t = smoothstep(0.42, 0.98, p_ring);
	float erosion = smoothstep(erode_t * 0.86 - 0.12, erode_t * 0.86 + 0.18, grain);
	float fade_out = 1.0 - smoothstep(0.76, 1.0, p_ring);

	float alpha = body * fade_in * fade_out * mix(1.0, erosion, 0.78) * alive;
	float core_w = core * fade_in * (1.0 - smoothstep(0.55, 0.92, p_ring)) * alive;
	return vec2(alpha, core_w);
}

void fragment() {
	vec2 p = (UV - vec2(0.5)) * 2.0;
	float r = length(p);
	float ang = atan(p.y, p.x);
	float reduced = step(0.5, reduced_motion);

	// Seamless 2D parchment grain in ring space.
	vec2 grain_uv = p * 5.2 + vec2(seed * 2.31, seed * 1.47);
	float grain = fbm2(grain_uv);

	// Evaluate up to 3 staggered concentric rings without dynamic branching.
	float w2 = smoothstep(1.35, 1.65, ring_count);
	float w3 = smoothstep(2.35, 2.65, ring_count);

	vec2 r1 = eval_ring(r, ang, progress, ring_thickness, seed, grain, reduced);
	float p2 = clamp((progress - 0.16) / 0.84, 0.0, 1.0);
	vec2 r2 = eval_ring(r, ang, p2, ring_thickness * 0.78, seed + 7.4, grain, reduced) * w2;
	float p3 = clamp((progress - 0.32) / 0.68, 0.0, 1.0);
	vec2 r3 = eval_ring(r, ang, p3, ring_thickness * 0.62, seed + 14.8, grain, reduced) * w3;

	float total_alpha = clamp(r1.x + r2.x * 0.86 + r3.x * 0.74, 0.0, 1.0);
	float total_core = clamp(r1.y + r2.y * 0.80 + r3.y * 0.65, 0.0, 1.0);

	// Guard outer quad boundary so no hard square edge ever clips.
	float quad_clip = 1.0 - smoothstep(0.88, 0.99, r);

	// Sumi-ink outer shadow rim -> mineral pigment body -> delicate ivory/brass inner ridge.
	vec3 ink_rim = mix(SUMI_OUTER, ring_color.rgb * 0.48, 0.45);
	vec3 rgb = mix(ink_rim, ring_color.rgb, clamp(total_alpha * 0.85 + grain * 0.25, 0.0, 1.0));
	rgb = mix(rgb, core_color.rgb, clamp(total_core * 0.82, 0.0, 0.88));

	float final_a = clamp(total_alpha * quad_clip * opacity, 0.0, 1.0);
	COLOR = vec4(rgb, final_a * COLOR.a);
}
