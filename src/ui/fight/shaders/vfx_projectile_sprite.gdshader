shader_type canvas_item;
render_mode blend_add, unshaded;

// Luminous Additive Directional Projectile Sprite Shader (Phase A2 Living Xianxia Duel).
// Target pipeline: Godot 4.7 CanvasItem (Forward+/Mobile/Compatibility).
// Complexity: low (1 texture sample, 0 loops, 0 dynamic branches).
// Renders directional Daoist energy projectiles (sword beams, talisman darts, phoenix feathers,
// frost lances, etc.) with clean black-pedestal luminance keying, three-stop Daoist energy
// colorization, traveling longitudinal qi-pulse shimmer, and strict 4-edge smooth feathering.

group_uniforms ProjectileSprite;
uniform sampler2D sprite_tex : filter_linear_mipmap;
uniform vec4 primary_color : source_color = vec4(0.95, 0.78, 0.35, 1.0);
uniform vec4 core_color : source_color = vec4(1.0, 0.98, 0.88, 1.0);
uniform vec4 accent_color : source_color = vec4(1.0, 0.52, 0.22, 1.0);

group_uniforms ProjectileMotion;
uniform float intensity = 1.0;
uniform float time_s = 0.0;
uniform float shimmer = 0.22;
uniform float alpha_scale = 1.0;

void fragment() {
	vec4 tex = texture(sprite_tex, UV);
	float luma = dot(tex.rgb, vec3(0.299, 0.587, 0.114));

	// Clean black-pedestal mask (also respects source texture alpha if present).
	float mask = smoothstep(0.035, 0.16, luma) * tex.a;

	// Three-stop Daoist energy colorization: outer glow (accent) -> mid-body (primary) -> incandescent core.
	vec3 energy_col = mix(accent_color.rgb, primary_color.rgb, smoothstep(0.12, 0.58, luma));
	energy_col = mix(energy_col, core_color.rgb, smoothstep(0.55, 0.94, luma));

	// Subtle traveling longitudinal qi-pulse so the flying projectile shimmers alive mid-air.
	float pulse = 1.0 + shimmer * (0.5 + 0.5 * sin(UV.x * 16.0 - time_s * 20.0));

	// Strict 4-edge smooth feathering so zero rectangular sprite border ever appears.
	float edge_feather = smoothstep(0.0, 0.05, UV.x) * smoothstep(0.0, 0.05, 1.0 - UV.x)
			* smoothstep(0.0, 0.06, UV.y) * smoothstep(0.0, 0.06, 1.0 - UV.y);

	float energy_alpha = edge_feather * mask * max(intensity, 0.0) * max(alpha_scale, 0.0);
	float final_a = clamp(energy_alpha * COLOR.a, 0.0, 1.0);
	float overbright = max(1.0, energy_alpha);
	vec3 final_rgb = energy_col * mix(0.58, 1.24, luma) * pulse * overbright * smoothstep(0.0, 0.01, edge_feather);

	COLOR = vec4(final_rgb, final_a);
}
