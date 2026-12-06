shader_type canvas_item;

// Subtle portrait hero-glow rim & hit-flash rim overlay (design/ux/fight-screen.md §2b).
// Highlights only the outer frame perimeter and corner glow so painted faces remain
// 100% unobstructed. Dampens flash pulses into calm steady rims under reduced_motion.

uniform vec4 rim_color : source_color = vec4(0.788, 0.635, 0.353, 1.0);
uniform float rim_strength : hint_range(0.0, 2.0) = 0.0;
uniform float flash_amount : hint_range(0.0, 1.0) = 0.0;
uniform float reduced_motion : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec2 uv = UV;
	float dx = min(uv.x, 1.0 - uv.x);
	float dy = min(uv.y, 1.0 - uv.y);
	float edge_dist = min(dx, dy);

	// Crisp outer border line + soft inner rim halo strictly outside the face zone.
	float outer_line = 1.0 - smoothstep(0.0, 0.038, edge_dist);
	float inner_halo = 1.0 - smoothstep(0.020, 0.155, edge_dist);
	float corner_accent = (1.0 - smoothstep(0.0, 0.18, dx)) * (1.0 - smoothstep(0.0, 0.18, dy));

	float motion_on = 1.0 - step(0.5, reduced_motion);
	float shimmer = 1.0 + 0.14 * sin(TIME * 6.0 + uv.y * 5.0) * motion_on;

	float hero_rim = clamp((outer_line * 0.95 + inner_halo * 0.45 + corner_accent * 0.35), 0.0, 1.0)
			* rim_strength * shimmer;

	// Under reduced_motion, convert hit flash into a gentle steady rim highlight.
	float eff_flash = flash_amount * mix(1.0, 0.38, step(0.5, reduced_motion));
	float flash_rim = (outer_line * 1.0 + inner_halo * 0.65) * eff_flash;

	vec3 hot_white = vec3(0.992, 0.969, 0.918);
	vec3 rgb = mix(rim_color.rgb * 1.15, hot_white, clamp(flash_rim * 0.72 + outer_line * 0.25, 0.0, 0.90));
	float alpha = clamp(hero_rim * 0.68 + flash_rim * 0.78, 0.0, 0.92);
	COLOR = vec4(rgb, alpha * COLOR.a);
}
