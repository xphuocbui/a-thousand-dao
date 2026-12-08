// map_essence_weave.gdshader — Hybrid Map Linh Khí ink-preserving + UV-undulating silk-weave shader.
// Target: desktop Godot 4.7.1 CanvasItem (Forward+ / Compatibility).
// Samples raw 512x512 black-backed hand-painted silk sprites directly on the GPU with edge-pinned
// organic wind undulation, clean black-void luma keying (zero muddy dark halos), mineral-pigment
// brilliance with luminous filament cores, and backbuffer ink-line preservation so hand-inked
// mountain ridges and tree outlines remain razor-sharp dark ink on top of the weaving silk.
shader_type canvas_item;
render_mode blend_mix, unshaded;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform float wave_time = 0.0;
uniform float wave_amp : hint_range(0.0, 0.08) = 0.026;
uniform float ink_lo : hint_range(0.0, 0.5) = 0.12;
uniform float ink_hi : hint_range(0.2, 0.8) = 0.36;

varying vec4 v_mod;

void vertex() {
	v_mod = COLOR;
}

void fragment() {
	// 1. Edge-pinned organic silk undulation: curls gently in mountain wind while borders stay strictly pinned at 0.0.
	float edge_d = min(min(UV.x, 1.0 - UV.x), min(UV.y, 1.0 - UV.y));
	float edge_pin = smoothstep(0.0, 0.16, edge_d);
	vec2 wave = vec2(
		sin(UV.y * 7.2 + wave_time * 1.15 + UV.x * 2.2) * 0.65 + cos(UV.y * 12.6 - wave_time * 0.82) * 0.35,
		cos(UV.x * 6.8 - wave_time * 0.96 + UV.y * 2.4) * 0.65 + sin(UV.x * 11.4 + wave_time * 0.74) * 0.35
	) * wave_amp * edge_pin;
	vec2 uv_w = clamp(UV + wave, vec2(0.0), vec2(1.0));

	// 2. Sample crisp 512x512 black-backed RGB sprite directly with slight negative LOD bias so thin silk threads stay sharp at 12 px/tile.
	vec3 src = texture(TEXTURE, uv_w, -0.65).rgb;
	float m = max(src.r, max(src.g, src.b));

	// 3. Clean #000000 void cut (zero dark muddy halos) + mineral saturation lift & luminous filament core.
	float base_a = pow(smoothstep(0.055, 0.52, m), 0.62);
	if (base_a <= 0.002) {
		discard;
	}
	vec3 norm_rgb = src / max(m, 0.08);
	float n_luma = dot(norm_rgb, vec3(0.3, 0.5, 0.2));
	vec3 sat_rgb = clamp(mix(vec3(n_luma), norm_rgb, 1.62), vec3(0.0), vec3(1.0));

	// 4. Ink-line preservation via screen backbuffer: dark ink ridges (bg_luma < ink_lo) stay razor-sharp on top.
	vec3 bg = texture(screen_tex, SCREEN_UV).rgb;
	float bg_luma = dot(bg, vec3(0.3, 0.5, 0.2));
	float ink_preserve = smoothstep(ink_lo, ink_hi, bg_luma);

	// 5. Parchment- & snow-readable luminous silk: jewel-pigment ribbon body + gleaming white-hot filament core.
	vec3 tinted = sat_rgb * v_mod.rgb;
	float core_t = smoothstep(0.46, 0.90, m);
	// Slightly deepen mineral body contrast over very bright parchment/snow so silk threads stay legible without washing out.
	float bright_bg = smoothstep(0.60, 0.88, bg_luma);
	vec3 body_col = tinted * mix(1.0, 0.86, bright_bg);
	vec3 silk_col = mix(body_col, vec3(1.0), core_t * 0.48);

	float out_a = clamp(base_a * v_mod.a * ink_preserve, 0.0, 0.92);
	COLOR = vec4(silk_col, out_a);
}
