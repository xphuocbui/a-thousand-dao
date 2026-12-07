shader_type canvas_item;
render_mode blend_mix, unshaded;

// Restrained portrait hero-glow rim & directional edge hit-glint overlay (design/ux/fight-screen.md §2b).
// Target pipeline: Godot 4.7 CanvasItem (Forward+/Mobile/Compatibility). Complexity: minimal (analytic SDF).
// Concentrates hit-glints strictly along the struck outer edge (`impact_side`) so painted character faces
// remain 100% unobstructed and unwashed. Dampens flash pulses into calm steady rims under reduced_motion.

group_uniforms PortraitRim;
uniform vec4 rim_color : source_color = vec4(0.788, 0.635, 0.353, 1.0);
uniform float rim_strength : hint_range(0.0, 2.0) = 0.0;
uniform vec4 flash_color : source_color = vec4(0.992, 0.969, 0.918, 1.0);
uniform float flash_amount : hint_range(0.0, 1.0) = 0.0;
uniform float impact_side : hint_range(-1.0, 1.0) = 0.0;
uniform float reduced_motion : hint_range(0.0, 1.0) = 0.0;

const vec3 PARCHMENT_GOLD = vec3(0.957, 0.902, 0.768);
const vec3 HOT_IVORY = vec3(0.992, 0.969, 0.918);

void fragment() {
	vec2 uv = UV;
	float dx = min(uv.x, 1.0 - uv.x);
	float dy = min(uv.y, 1.0 - uv.y);
	float edge_dist = min(dx, dy);

	// Crisp outer border hairline + restrained inner halo strictly outside the face zone.
	float outer_line = 1.0 - smoothstep(0.0, 0.032, edge_dist);
	float inner_halo = 1.0 - smoothstep(0.018, 0.125, edge_dist);
	float corner_accent = (1.0 - smoothstep(0.0, 0.16, dx)) * (1.0 - smoothstep(0.0, 0.16, dy));

	float reduced = step(0.5, reduced_motion);
	float motion_on = 1.0 - reduced;
	float shimmer = 1.0 + 0.10 * sin(TIME * 4.8 + uv.y * 4.5) * motion_on;

	float hero_rim = clamp((outer_line * 0.90 + inner_halo * 0.36 + corner_accent * 0.32), 0.0, 1.0)
			* rim_strength * shimmer;

	// Directional impact weighting: -1 concentrates on left border (uv.x -> 0), +1 on right border (uv.x -> 1),
	// 0 applies a balanced frame glint. Top/bottom edges taper gracefully near the struck side.
	float left_w = 1.0 - smoothstep(0.0, 0.58, uv.x);
	float right_w = 1.0 - smoothstep(0.0, 0.58, 1.0 - uv.x);
	float dir_weight = mix(
		1.0,
		mix(left_w, right_w, step(0.0, impact_side)),
		abs(impact_side)
	);
	float struck_edge_dist = mix(
		edge_dist,
		mix(uv.x, 1.0 - uv.x, step(0.0, impact_side)),
		abs(impact_side)
	);
	float struck_glint = (1.0 - smoothstep(0.0, 0.055, struck_edge_dist)) * (1.0 - smoothstep(0.0, 0.45, abs(uv.y - 0.5) * 1.15));

	// Under reduced_motion, convert hit flash into a calm steady rim highlight.
	float eff_flash = flash_amount * mix(1.0, 0.36, reduced);
	float flash_rim = ((outer_line * 0.92 + inner_halo * 0.42) * mix(0.28, 1.0, dir_weight) + struck_glint * 0.65 * abs(impact_side)) * eff_flash;

	float hero_w = hero_rim * 0.56;
	float flash_w = flash_rim * 0.68;
	vec3 hero_rgb = mix(rim_color.rgb * 1.04, PARCHMENT_GOLD, clamp(outer_line * 0.24, 0.0, 0.40));
	vec3 flash_rgb = mix(flash_color.rgb * 1.08, HOT_IVORY, clamp(flash_rim * 0.62 + outer_line * 0.28, 0.0, 0.86));
	float total_w = max(hero_w + flash_w, 0.0001);
	vec3 rgb = (hero_rgb * hero_w + flash_rgb * flash_w) / total_w;
	float alpha = clamp(hero_w + flash_w, 0.0, 0.84);
	COLOR = vec4(rgb, alpha * COLOR.a);
}
