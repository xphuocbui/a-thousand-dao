shader_type canvas_item;
render_mode blend_mix, unshaded;

// Prototype B Ready-to-Drop AI Video -> Flipbook Sprite-Sheet Player Shader.
// Target pipeline: Godot 4.7 CanvasItem (Forward+/Mobile/Compatibility).
// Complexity: low (2 frame texture samples with temporal crossfade, 0 loops, 0 dynamic branches).
// Plays any cols x rows WebP flipbook at 60 fps via smooth inter-frame blending, optional
// black-background luminance-to-alpha keying, and soft elliptical edge feathering.

group_uniforms FlipbookGrid;
uniform int cols = 4;
uniform int rows = 4;
uniform float progress : hint_range(0.0, 1.0) = 0.0;

group_uniforms FlipbookKeying;
uniform float black_key : hint_range(0.0, 1.0) = 1.0;
uniform float edge_vignette : hint_range(0.0, 1.0) = 1.0;
uniform vec4 tint_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float opacity : hint_range(0.0, 1.0) = 1.0;

const float BLACK_FLOOR = 0.045;
const float BLACK_CEIL = 0.32;

vec2 frame_uv(vec2 local_uv, float idx, float f_cols, float f_rows) {
	float col = mod(idx, f_cols);
	float row = floor(idx / f_cols);
	// Slight inset inside each cell to avoid bleeding across neighboring flipbook tiles under linear filtering.
	vec2 inset_uv = mix(vec2(0.004), vec2(0.996), clamp(local_uv, vec2(0.0), vec2(1.0)));
	return (vec2(col, row) + inset_uv) / vec2(f_cols, f_rows);
}

void fragment() {
	float f_cols = max(1.0, float(cols));
	float f_rows = max(1.0, float(rows));
	float total_frames = max(1.0, f_cols * f_rows);

	// Temporal frame interpolation (floor -> ceil crossfade) for silky 60 fps playback even at 16 frames.
	float frame_f = clamp(progress, 0.0, 0.9999) * max(0.0, total_frames - 1.0);
	float idx0 = floor(frame_f);
	float idx1 = min(idx0 + 1.0, total_frames - 1.0);
	float frac_t = fract(frame_f);

	vec4 c0 = texture(TEXTURE, frame_uv(UV, idx0, f_cols, f_rows));
	vec4 c1 = texture(TEXTURE, frame_uv(UV, idx1, f_cols, f_rows));
	vec4 tex = mix(c0, c1, frac_t);

	// Optional smooth black-key extraction so dark-background AI video clips composite cleanly in blend_mix.
	float use_key = step(0.5, black_key);
	float peak = max(tex.r, max(tex.g, tex.b));
	float luma = dot(tex.rgb, vec3(0.299, 0.587, 0.114));
	float key_alpha = smoothstep(BLACK_FLOOR, BLACK_CEIL, max(peak * 0.78, luma));
	// Un-darken keyed colors slightly so semi-transparent glow wisps don't go muddy gray.
	vec3 keyed_rgb = tex.rgb / max(mix(1.0, max(key_alpha, 0.28), 0.55), 0.001);

	vec3 rgb = mix(tex.rgb, keyed_rgb, use_key) * tint_color.rgb;
	float alpha = mix(tex.a, tex.a * key_alpha, use_key);

	// Soft elliptical edge vignette feathering so no hard rectangular clip edge ever shows.
	vec2 centered = (UV - vec2(0.5)) * 2.0;
	float ellip_r = length(centered);
	float vig = 1.0 - smoothstep(0.70, 0.98, ellip_r);
	alpha *= mix(1.0, vig, clamp(edge_vignette, 0.0, 1.0));

	// Gentle timeline head/tail fade so playback enters & exits smoothly.
	float env = smoothstep(0.0, 0.06, progress) * (1.0 - smoothstep(0.90, 1.0, progress));
	float final_a = clamp(alpha * env * opacity * tint_color.a * COLOR.a, 0.0, 1.0);
	COLOR = vec4(rgb, final_a);
}
