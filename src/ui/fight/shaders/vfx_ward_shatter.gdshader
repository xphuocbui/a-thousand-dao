shader_type canvas_item;

// Reactive Ornate Ward Mandala Radial Shatter Shader (design/ux/fight-screen.md §2d, Option B).
// Takes a 512x512 HD Bagua / Lotus grayscale mask and erupts it into 12 outward-flying radial
// energy shards with glowing ivory-gold fracture seams right at the target portrait's inner edge.
// Under reduced_motion, renders a calm fading translucent cracked seal without shard scatter.

uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform vec4 tint_color : source_color = vec4(0.847, 0.659, 0.353, 1.0);
uniform float intensity : hint_range(0.0, 3.0) = 1.55;
uniform float opacity : hint_range(0.0, 1.0) = 0.94;
uniform float reduced_motion : hint_range(0.0, 1.0) = 0.0;

const float TWO_PI = 6.28318530718;
const float PI_VAL = 3.14159265359;

float sq(float x) {
	return x * x;
}

float hash11(float x) {
	return fract(sin(x * 127.1 + 311.7) * 43758.5453123);
}

void fragment() {
	vec2 p = UV - vec2(0.5);
	float r_raw = length(p);
	float theta_raw = atan(p.y, p.x);

	float motion_on = 1.0 - step(0.5, reduced_motion);
	float p_eff_t = clamp(progress, 0.0, 1.0);
	float ease_out = 1.0 - pow(max(1.0 - p_eff_t, 0.0001), 2.1);

	float sector_count = 12.0;
	float sector_w = TWO_PI / sector_count;
	float shifted_ang = theta_raw + PI_VAL;
	float sector_id = floor(shifted_ang / sector_w);
	float local_ang = fract(shifted_ang / sector_w);
	float jitter = hash11(sector_id + 2.7);
	float mid_ang = (sector_id + 0.5) * sector_w - PI_VAL;
	vec2 outward = vec2(cos(mid_ang), sin(mid_ang));

	// Widening crisp radial gaps between flying shards + hot fracture edges.
	float edge_dist = min(local_ang, 1.0 - local_ang);
	float gap_w = mix(0.018, 0.165, ease_out) * motion_on;
	float sector_gap_cut = mix(1.0, smoothstep(gap_w * 0.60, gap_w * 1.15, edge_dist), motion_on);
	float shatter_seam = smoothstep(gap_w * 0.48, gap_w * 1.12, edge_dist)
			* (1.0 - smoothstep(gap_w * 1.12, gap_w * 2.35, edge_dist))
			* (1.0 - smoothstep(0.52, 0.96, p_eff_t))
			* motion_on;

	// Outward shard displacement kept strictly inside the circular quad envelope (zero square clipping).
	vec2 p_eff = p * mix(1.0, 1.24, ease_out * motion_on);
	if (motion_on > 0.5) {
		float push = ease_out * (0.060 + 0.068 * jitter);
		p_eff -= outward * push;
		float spin = (jitter - 0.5) * ease_out * 0.72;
		float cs = cos(spin);
		float sn = sin(spin);
		p_eff = mat2(vec2(cs, -sn), vec2(sn, cs)) * p_eff;
	}

	float r = length(p_eff);
	vec2 sample_uv = p_eff + vec2(0.5);
	float in_bounds = step(0.0, sample_uv.x) * step(sample_uv.x, 1.0)
			* step(0.0, sample_uv.y) * step(sample_uv.y, 1.0);
	vec4 tex = texture(TEXTURE, clamp(sample_uv, vec2(0.0), vec2(1.0)));
	float tex_lum = dot(tex.rgb, vec3(0.299, 0.587, 0.114)) * tex.a * in_bounds;

	// Clean circular outer clip on both raw and shard-shifted radii so square quad edges never appear.
	float outer_clip = (1.0 - smoothstep(0.455, 0.496, r)) * (1.0 - smoothstep(0.455, 0.498, r_raw));
	float raw_clip = 1.0 - smoothstep(0.455, 0.498, r_raw);
	float ornate = clamp(pow(max(tex_lum, 0.0001), 0.88) * step(0.002, tex_lum) * 1.42, 0.0, 1.0) * outer_clip;

	// Expanding shockwave crack ring at impact moment (0.0 -> 0.65).
	float shock_r = mix(0.14, 0.45, clamp(p_eff_t * 1.45, 0.0, 1.0));
	float shock_ring = exp(-sq((r_raw - shock_r) / 0.022))
			* (1.0 - smoothstep(0.25, 0.72, p_eff_t))
			* raw_clip * motion_on;

	// Crisp radial fracture spokes flashing during initial break.
	float spoke_flash = shatter_seam * smoothstep(0.08, 0.22, r_raw) * raw_clip;

	float fade_in = smoothstep(0.0, 0.09, p_eff_t);
	float fade_out = 1.0 - smoothstep(0.58, 1.0, p_eff_t);
	float env = fade_in * fade_out;

	vec3 core_ivory = vec3(0.992, 0.968, 0.905);
	vec3 crack_gold = vec3(1.0, 0.72, 0.22);
	float core_hot = smoothstep(0.54, 0.92, ornate);

	vec3 rgb = mix(tint_color.rgb, core_ivory, core_hot * 0.54);
	rgb = mix(rgb, crack_gold * 1.25, clamp(spoke_flash * 0.85, 0.0, 0.90));
	rgb = mix(rgb, core_ivory * 1.30, clamp(shock_ring * 0.85 + spoke_flash * 0.35, 0.0, 0.95));
	rgb *= intensity;

	float body_mask = ornate * sector_gap_cut;
	float alpha = clamp(
		(body_mask + spoke_flash * 0.75 + shock_ring * 0.80) * opacity * env,
		0.0,
		1.0
	);
	COLOR = vec4(rgb, alpha * COLOR.a);
}
