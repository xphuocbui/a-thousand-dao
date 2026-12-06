shader_type canvas_item;

// Xuan-paper ink-bloom & soft threshold dissolve for cast sigils, talisman stamps,
// Bagua arrays, lotus/vine blooms, and acoustic ripples.
// Converts white-on-black grayscale mask luminance into luminous element brushwork
// bordered by dark sumi-ink edges during entrance bloom and exit dissolve.

uniform float progress : hint_range(0.0, 1.0) = 0.5;
uniform vec4 tint_color : source_color = vec4(0.788, 0.635, 0.353, 1.0);
uniform vec4 ink_rim_color : source_color = vec4(0.098, 0.059, 0.039, 1.0);
uniform float intensity : hint_range(0.0, 3.0) = 1.25;
uniform float opacity : hint_range(0.0, 1.0) = 1.0;
uniform float noise_scale : hint_range(1.0, 24.0) = 6.5;

float hash21(vec2 p) {
	p = fract(p * vec2(127.34, 311.71));
	p += dot(p, p + 34.53);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float amp = 0.5;
	for (int i = 0; i < 3; i++) {
		v += amp * value_noise(p);
		p = p * 2.05 + vec2(13.7, 29.1);
		amp *= 0.5;
	}
	return v;
}

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	float mask = dot(tex.rgb, vec3(0.299, 0.587, 0.114)) * tex.a;

	float paper_noise = fbm(UV * noise_scale);
	float field = mix(mask, paper_noise, 0.36);

	// Phase 1 (0..0.24): wet ink-bloom reveal; Phase 2 (0.24..0.68): radiant hold;
	// Phase 3 (0.68..1.0): organic paper-fiber dissolve.
	float bloom_thresh = 1.0 - smoothstep(0.0, 0.24, progress);
	float dissolve_thresh = smoothstep(0.66, 1.0, progress);
	float active_thresh = max(bloom_thresh, dissolve_thresh);

	float edge_soft = 0.12;
	float reveal = smoothstep(active_thresh - edge_soft, active_thresh + edge_soft, field);
	float rim_active = smoothstep(0.02, 0.18, active_thresh);
	float rim_band = smoothstep(active_thresh - edge_soft * 1.4, active_thresh, field)
			* (1.0 - smoothstep(active_thresh, active_thresh + edge_soft * 1.5, field))
			* rim_active;

	vec3 core_ivory = mix(vec3(0.984, 0.961, 0.910), vec3(1.0), 0.35);
	float core_hot = smoothstep(0.64, 0.95, mask);
	vec3 body_col = mix(tint_color.rgb, core_ivory, core_hot * 0.48) * intensity;
	vec3 rgb = mix(body_col, ink_rim_color.rgb, clamp(rim_band * 0.82, 0.0, 0.82));

	float end_fade = 1.0 - smoothstep(0.88, 1.0, progress);
	float alpha = clamp(pow(mask, 0.88) * reveal * end_fade * opacity, 0.0, 1.0);
	COLOR = vec4(rgb, alpha * COLOR.a);
}
