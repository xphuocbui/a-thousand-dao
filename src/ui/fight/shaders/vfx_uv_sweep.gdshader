shader_type canvas_item;

// Animated directional UV-sweep reveal for Tier 0-3 combat strike masks.
// Converts grayscale white-on-black mask luminance into transparent luminous
// element-tinted brushwork with a white-hot inner core and soft sweeping trail.

uniform float progress : hint_range(0.0, 1.0) = 0.5;
uniform vec2 sweep_dir = vec2(1.0, 0.0);
uniform float trail_softness : hint_range(0.02, 0.65) = 0.24;
uniform vec4 tint_color : source_color = vec4(1.0, 0.478, 0.102, 1.0);
uniform vec4 core_color : source_color = vec4(0.980, 0.957, 0.906, 1.0);
uniform float intensity : hint_range(0.0, 3.0) = 1.35;
uniform float opacity : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	float mask = dot(tex.rgb, vec3(0.299, 0.587, 0.114)) * tex.a;

	vec2 dir = length(sweep_dir) > 0.0001 ? normalize(sweep_dir) : vec2(1.0, 0.0);
	float proj = dot(UV - vec2(0.5), dir) + 0.5;

	float soft = max(trail_softness, 0.04);
	float head = mix(-soft, 1.0 + soft * 1.35, progress);
	float tail = head - max(soft * 2.4, 0.28);

	float lead_mask = 1.0 - smoothstep(head - soft * 0.55, head + 0.025, proj);
	float trail_mask = smoothstep(tail - soft * 0.85, tail + soft * 0.55, proj);
	float wake = mix(0.20, 1.0, trail_mask);
	float sweep_window = clamp(lead_mask * wake, 0.0, 1.0);

	// Smooth entrance and graceful tail fade so strikes never pop harshly.
	float envelope = smoothstep(0.0, 0.10, progress) * (1.0 - smoothstep(0.76, 1.0, progress));

	// Leading-edge energy crest + white-hot luminance core inside saturated element tint.
	float crest = exp(-pow((proj - head) / max(soft * 0.38, 0.03), 2.0));
	float core_mask = smoothstep(0.50, 0.90, mask);
	vec3 rgb = mix(tint_color.rgb, core_color.rgb, core_mask * 0.80) * intensity;
	rgb += core_color.rgb * crest * 0.42 * mask * envelope;

	float alpha = clamp(mask * sweep_window * envelope * opacity, 0.0, 1.0);
	COLOR = vec4(rgb, alpha * COLOR.a);
}
