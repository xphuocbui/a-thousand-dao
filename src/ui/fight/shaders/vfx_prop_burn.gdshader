shader_type canvas_item;
render_mode blend_mix, unshaded;

// Painted Micro-Prop Burn, Tint & Rim-Light Shader (Prototype A — FightVfxLayer).
// Target pipeline: Godot 4.7 CanvasItem (Forward+/Mobile/Compatibility).
// Complexity: low (5 fixed texture samples + analytic 2-octave FBM, 0 loops, 0 dynamic branches).
// Renders an opaque painted RGBA micro-prop with luminance-preserving pigment tinting,
// alpha-gradient silhouette rim highlight, and organic bottom-to-top spirit-fire dissolve.

group_uniforms PropTimeline;
uniform float dissolve : hint_range(0.0, 1.0) = 0.0;
uniform float opacity : hint_range(0.0, 1.0) = 1.0;
uniform float burn_dir : hint_range(0.0, 1.0) = 1.0;
uniform float seed : hint_range(0.0, 100.0) = 1.0;

group_uniforms PropShading;
uniform vec4 tint_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float tint_strength : hint_range(0.0, 0.85) = 0.30;
uniform vec4 rim_color : source_color = vec4(0.957, 0.898, 0.753, 1.0);
uniform float rim_strength : hint_range(0.0, 2.0) = 0.55;
uniform vec4 burn_color : source_color = vec4(0.855, 0.776, 0.914, 1.0);

const float EMBER_BAND_WIDTH = 0.14;
const float RIM_SAMPLE_PX = 2.0;
const vec3 HOT_CORE_IVORY = vec3(1.0, 0.97, 0.90);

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
	v += 0.62 * value_noise(p);
	v += 0.38 * value_noise(p * 2.23 + vec2(4.7, 2.1));
	return v;
}

void fragment() {
	vec4 base = texture(TEXTURE, UV);
	float base_a = base.a;

	// Alpha-gradient edge detection (4 fixed cardinal taps, zero loop) for crisp luminous rim highlight.
	vec2 px = TEXTURE_PIXEL_SIZE * RIM_SAMPLE_PX;
	float a_l = texture(TEXTURE, clamp(UV - vec2(px.x, 0.0), vec2(0.0), vec2(1.0))).a;
	float a_r = texture(TEXTURE, clamp(UV + vec2(px.x, 0.0), vec2(0.0), vec2(1.0))).a;
	float a_u = texture(TEXTURE, clamp(UV - vec2(0.0, px.y), vec2(0.0), vec2(1.0))).a;
	float a_d = texture(TEXTURE, clamp(UV + vec2(0.0, px.y), vec2(0.0), vec2(1.0))).a;
	float min_neighbor_a = min(min(a_l, a_r), min(a_u, a_d));
	float rim_mask = clamp((base_a - min_neighbor_a) * 1.65, 0.0, 1.0) * smoothstep(0.15, 0.65, base_a);

	// Luminance-preserving gentle pigment tint so painted micro-detail stays rich, never flat monochrome.
	float luma = dot(base.rgb, vec3(0.299, 0.587, 0.114));
	vec3 rich_tint = base.rgb * mix(vec3(1.0), tint_color.rgb * 1.28, 0.72) + tint_color.rgb * (0.14 * luma);
	vec3 shaded = mix(base.rgb, rich_tint, tint_strength);

	// Subtle luminous silhouette rim highlight.
	shaded = mix(shaded, rim_color.rgb, clamp(rim_mask * rim_strength * 0.62, 0.0, 0.85));
	shaded += rim_color.rgb * (rim_mask * rim_strength * 0.24);

	// Organic bottom-to-top (UV.y=1 -> 0) + FBM flame-tongue dissolve field.
	float bottom_to_top = 1.0 - UV.y;
	vec2 flame_uv = vec2(UV.x * 6.5 + seed * 1.37, UV.y * 5.0 + dissolve * 2.2 + seed * 0.71);
	float noise_val = fbm2(flame_uv);
	float dir_field = mix(noise_val, bottom_to_top * 0.68 + noise_val * 0.32, burn_dir);

	// Sweep dissolve threshold smoothly across [-0.14 .. 1.16] so dissolve=0 is 100% solid and dissolve=1 is 0%.
	float thresh = mix(-EMBER_BAND_WIDTH, 1.0 + EMBER_BAND_WIDTH, dissolve);
	float keep_mask = smoothstep(thresh - 0.035, thresh + 0.035, dir_field);

	// Glowing spirit-fire / ember seam right along the active burning front.
	float burn_active = smoothstep(0.01, 0.08, dissolve) * (1.0 - smoothstep(0.92, 1.0, dissolve));
	float dist_to_front = dir_field - thresh;
	float ember_outer = smoothstep(-0.02, 0.04, dist_to_front) * (1.0 - smoothstep(0.04, EMBER_BAND_WIDTH, dist_to_front));
	float ember_core = smoothstep(-0.01, 0.025, dist_to_front) * (1.0 - smoothstep(0.025, EMBER_BAND_WIDTH * 0.45, dist_to_front));
	float ember_w = clamp(ember_outer * burn_active, 0.0, 1.0);
	float core_w = clamp(ember_core * burn_active, 0.0, 1.0);

	vec3 ember_col = mix(burn_color.rgb * 1.25, HOT_CORE_IVORY, core_w * 0.72);
	vec3 final_rgb = mix(shaded, ember_col, clamp(ember_w * 0.94, 0.0, 1.0));
	// Slight char darkening just ahead of the glowing ember edge.
	float char_band = smoothstep(EMBER_BAND_WIDTH * 0.55, EMBER_BAND_WIDTH * 1.15, dist_to_front)
			* (1.0 - smoothstep(EMBER_BAND_WIDTH * 1.15, EMBER_BAND_WIDTH * 2.1, dist_to_front))
			* burn_active;
	final_rgb *= (1.0 - char_band * 0.36);

	float final_a = clamp(base_a * keep_mask * opacity * COLOR.a, 0.0, 1.0);
	COLOR = vec4(final_rgb, final_a);
}
