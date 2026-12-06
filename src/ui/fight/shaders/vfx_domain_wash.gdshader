shader_type canvas_item;

// Tier-3 full Duel-Scroll HD panoramic (1376x512) Domain Takeover wash on DomainBackdropLayer (z=1).
// Dims the place painting beneath by ~dim_strength and floods the stage with an aspect-preserving,
// razor-sharp element-tinted Chinese ink domain mask and restrained gilded rim glow.
// Static under reduced_motion.

uniform float progress : hint_range(0.0, 1.0) = 0.5;
uniform float dim_strength : hint_range(0.0, 1.0) = 0.70;
uniform vec4 tint_color : source_color = vec4(0.690, 0.376, 1.0, 1.0);
uniform vec4 secondary_color : source_color = vec4(0.788, 0.635, 0.353, 1.0);
uniform float reduced_motion : hint_range(0.0, 1.0) = 0.0;
uniform float rect_aspect : hint_range(0.5, 8.0) = 4.0;
uniform float tex_aspect : hint_range(0.5, 6.0) = 2.6875;

void fragment() {
	vec2 uv = UV;
	float env = smoothstep(0.0, 0.16, progress) * (1.0 - smoothstep(0.76, 1.0, progress));

	// Aspect-preserving panoramic projection: eliminates horizontal squash so solar eclipses,
	// sword vortices, and storm eyes stay crisp and true-to-proportion at 1080p, 720p, and Diagram:Off.
	float ratio = max(rect_aspect, 0.5) / max(tex_aspect, 0.5);
	float crop_y = clamp(1.0 / min(ratio, 1.18), 0.84, 1.0);
	float span_x = clamp((1.0 / max(ratio, 0.5)) / crop_y * 1.12, 0.78, 1.0);

	float motion_on = 1.0 - step(0.5, reduced_motion);
	vec2 flow_uv;
	flow_uv.x = (uv.x - 0.5) / span_x + 0.5 + (progress - 0.5) * 0.028 * motion_on;
	flow_uv.y = (uv.y - 0.5) * crop_y + 0.5 + sin(uv.x * 6.2831853 + progress * 3.6) * 0.007 * motion_on;

	// Seamless black-veil boundary outside the feathered panoramic mask (zero edge wrap seam).
	float in_x = smoothstep(0.0, 0.03, flow_uv.x) * (1.0 - smoothstep(0.97, 1.0, flow_uv.x));
	float in_y = smoothstep(0.0, 0.02, flow_uv.y) * (1.0 - smoothstep(0.98, 1.0, flow_uv.y));
	float bounds = in_x * in_y;

	vec4 tex = texture(TEXTURE, clamp(flow_uv, vec2(0.0), vec2(1.0)));
	float raw_mask = dot(tex.rgb, vec3(0.299, 0.587, 0.114)) * tex.a * bounds;
	float mask = smoothstep(0.02, 0.96, raw_mask);

	// Center clash-stage clarity lift so ink brushwork gleams vibrantly in the open arena.
	vec2 centered = (uv - vec2(0.5)) * vec2(1.12, 1.30);
	float center_glow = 1.0 - smoothstep(0.14, 0.95, length(centered));

	// Restrained gilded top/bottom scroll rim framing the domain takeover.
	float edge_y = min(uv.y, 1.0 - uv.y);
	float edge_x = min(uv.x, 1.0 - uv.x);
	float rim = (1.0 - smoothstep(0.0, 0.042, edge_y)) * 0.85
			+ (1.0 - smoothstep(0.0, 0.022, edge_x)) * 0.42;
	rim = clamp(rim, 0.0, 1.0);

	vec3 dark_veil = vec3(0.039, 0.024, 0.020);
	vec3 ivory_crest = vec3(0.985, 0.960, 0.905);
	vec3 domain_col = mix(tint_color.rgb, secondary_color.rgb, smoothstep(0.42, 0.88, mask));
	domain_col = mix(domain_col, ivory_crest, smoothstep(0.74, 0.98, mask) * 0.42);
	vec3 wash_col = mix(dark_veil, domain_col * (0.78 + 0.34 * center_glow), clamp(mask * 0.86, 0.0, 0.92));
	wash_col = mix(wash_col, secondary_color.rgb * 1.15, rim * 0.55);

	// Total overlay alpha combines backdrop dim veil + crisp luminous domain brushwork.
	float alpha = clamp((dim_strength + mask * 0.26 + rim * 0.18) * env, 0.0, 0.94);
	COLOR = vec4(wash_col, alpha * COLOR.a);
}
