shader_type canvas_item;

// Tier-3 full Duel-Scroll panoramic (512x256) Domain Takeover wash on DomainBackdropLayer (z=1).
// Dims the place painting beneath by ~dim_strength and floods the stage with a flowing
// element-tinted domain mask and restrained gilded rim glow. Static under reduced_motion.

uniform float progress : hint_range(0.0, 1.0) = 0.5;
uniform float dim_strength : hint_range(0.0, 1.0) = 0.70;
uniform vec4 tint_color : source_color = vec4(0.690, 0.376, 1.0, 1.0);
uniform vec4 secondary_color : source_color = vec4(0.788, 0.635, 0.353, 1.0);
uniform float reduced_motion : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec2 uv = UV;
	float env = smoothstep(0.0, 0.16, progress) * (1.0 - smoothstep(0.76, 1.0, progress));

	// Deterministic panoramic drift driven by progress (frozen when reduced_motion >= 0.5).
	float motion_on = 1.0 - step(0.5, reduced_motion);
	vec2 flow_uv = uv;
	flow_uv.x = fract(uv.x + (progress - 0.5) * 0.08 * motion_on);
	flow_uv.y = clamp(uv.y + sin(uv.x * 6.2831853 + progress * 4.2) * 0.012 * motion_on, 0.0, 1.0);

	vec4 tex = texture(TEXTURE, flow_uv);
	float mask = dot(tex.rgb, vec3(0.299, 0.587, 0.114)) * tex.a;

	// Radial clarity pocket in the middle-side portrait lanes so portraits and vitals stay crisp.
	vec2 centered = (uv - vec2(0.5)) * vec2(1.15, 1.35);
	float center_glow = 1.0 - smoothstep(0.15, 0.95, length(centered));

	// Restrained gilded top/bottom scroll rim framing the domain takeover.
	float edge_y = min(uv.y, 1.0 - uv.y);
	float edge_x = min(uv.x, 1.0 - uv.x);
	float rim = (1.0 - smoothstep(0.0, 0.045, edge_y)) * 0.85
			+ (1.0 - smoothstep(0.0, 0.025, edge_x)) * 0.45;
	rim = clamp(rim, 0.0, 1.0);

	vec3 dark_veil = vec3(0.039, 0.024, 0.020);
	vec3 domain_col = mix(tint_color.rgb, secondary_color.rgb, smoothstep(0.45, 0.92, mask));
	vec3 wash_col = mix(dark_veil, domain_col * (0.72 + 0.30 * center_glow), clamp(mask * 0.78, 0.0, 0.88));
	wash_col = mix(wash_col, secondary_color.rgb * 1.15, rim * 0.55);

	// Total overlay alpha combines backdrop dim veil + luminous domain brushwork.
	float alpha = clamp((dim_strength + mask * 0.24 + rim * 0.18) * env, 0.0, 0.92);
	COLOR = vec4(wash_col, alpha * COLOR.a);
}
