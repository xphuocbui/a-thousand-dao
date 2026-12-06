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
	// Sweep head rapidly illuminates the full brushwork by mid-progress; tail gracefully clears after.
	float head = mix(-soft * 0.45, 1.32, clamp(progress * 1.55, 0.0, 1.0));
	float tail_p = clamp((progress - 0.34) / 0.66, 0.0, 1.0);
	float tail = mix(-soft * 2.2, 1.22, tail_p);

	float lead_mask = 1.0 - smoothstep(head - soft * 0.55, head + 0.03, proj);
	float trail_mask = smoothstep(tail - soft * 0.85, tail + soft * 0.55, proj);
	float wake = mix(0.18, 1.0, trail_mask);
	float sweep_window = clamp(lead_mask * wake, 0.0, 1.0);

	// Smooth entrance and graceful tail fade so strikes never pop harshly.
	float envelope = smoothstep(0.0, 0.10, progress) * (1.0 - smoothstep(0.76, 1.0, progress));

	// Leading-edge energy crest + white-hot luminance core preserving saturated element tint.
	float crest = exp(-pow((proj - min(head, 1.05)) / max(soft * 0.40, 0.03), 2.0));
	float core_mask = smoothstep(0.62, 0.95, mask);
	vec3 rgb = mix(tint_color.rgb, core_color.rgb, core_mask * 0.56) * intensity;
	rgb += core_color.rgb * crest * 0.36 * mask * envelope;

	float alpha = clamp(pow(mask, 0.85) * sweep_window * envelope * opacity, 0.0, 1.0);
	COLOR = vec4(rgb, alpha * COLOR.a);
}
