shader_type canvas_item;
render_mode blend_add, unshaded;

// Procedural Additive Radiant Light-Bloom, Tier-3 Charge-Up Gather & Projectile Light Halo Shader
// (FightVfxLayer — Impact-Sync & 4-Tier Power Escalation).
// Target pipeline: Godot 4.7 CanvasItem (Forward+/Mobile/Compatibility).
// Complexity: low-medium (analytic radial/polar SDF + 2D value noise, 0 texture reads, 0 loops, 0 dynamic branches).
// Renders 3 distinct incandescent additive illumination modes with strict circular edge feathering
// so zero rectangular quad border EVER clips even under high additive luminance:
//   mode = 0.0 : Impact Radiance Burst (blazing inverse-square core + chromatic outer glow +
//                anamorphic horizontal glint + 4 tapered starlight rays + crisp expanding shockwave ring)
//   mode = 1.0 : Tier-3 Charge-Up Gather (inward-converging glowing qi rays + pulsing core bloom
//                peaking right as the ultimate launches)
//   mode = 2.0 : Traveling Projectile Light Halo (soft elongated radial incandescent glow riding
//                behind Tier-2 / Tier-3 projectiles to illuminate the dark Duel Scroll & Domain)

group_uniforms BloomTimeline;
uniform float progress : hint_range(0.0, 1.0) = 0.25;
uniform float opacity : hint_range(0.0, 1.0) = 0.90;
uniform float mode : hint_range(0.0, 2.0) = 0.0;
uniform float seed : hint_range(0.0, 100.0) = 1.0;
uniform float reduced_motion : hint_range(0.0, 1.0) = 0.0;

group_uniforms BloomPalette;
uniform vec4 mid_color : source_color = vec4(0.85, 0.56, 0.24, 1.0);
uniform vec4 core_color : source_color = vec4(1.0, 0.94, 0.78, 1.0);

const float PI_VAL = 3.14159265;
const float DIAG_OFFSET_RAD = 0.78539816;
const float GUARD_INNER_R = 0.66;
const float GUARD_OUTER_R = 0.97;
const float REDUCED_INTENSITY = 0.35;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash12(i);
	float b = hash12(i + vec2(1.0, 0.0));
	float c = hash12(i + vec2(0.0, 1.0));
	float d = hash12(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

// Mode 0: Impact Radiance Burst -> vec3 additive RGB (pre-multiplied by circular guard later).
vec3 eval_impact_burst(vec2 p, float r, float ang, float prog, float s, vec3 mid_c, vec3 hot_c) {
	// Rapid hot ignition [0.0..0.14], smooth glowing tail decay [0.14..1.0].
	float flare_up = smoothstep(0.0, 0.075, prog);
	float decay_u = clamp((prog - 0.12) / 0.88, 0.0, 1.0);
	float flare_decay = pow(1.0 - decay_u, 1.85);
	float flash_env = flare_up * flare_decay;
	float hot_spike = flare_up * pow(1.0 - clamp((prog - 0.05) / 0.45, 0.0, 1.0), 1.6);

	float organic_n = value_noise(vec2(ang * 3.0 + s * 1.37, r * 5.2 - prog * 2.4));

	// Blazing inverse-square core flash centered on impact epicenter.
	float core_rad = mix(0.06, 0.15, smoothstep(0.0, 0.18, prog));
	float inv_sq = (core_rad * core_rad) / (r * r + core_rad * core_rad * 1.10);
	float core_flash = inv_sq * (1.0 - smoothstep(0.42, 0.82, r)) * (0.65 * flash_env + 0.72 * hot_spike);

	// Soft chromatic outer radiance illuminating the Duel Scroll.
	float outer_glow = pow(clamp(1.0 - r * 1.04, 0.0, 1.0), 2.15) * (0.84 + 0.16 * organic_n) * flash_env;

	// Subtle horizontal anamorphic glint streak across the impact point.
	float anam_y = exp(-abs(p.y) * 16.5);
	float anam_x = pow(clamp(1.0 - abs(p.x) * 1.04, 0.0, 1.0), 1.55);
	float anam_streak = anam_y * anam_x * (0.45 * flash_env + 0.55 * hot_spike);

	// 4 soft tapered starlight rays angled off-axis from the horizontal glint.
	float star_ang = ang + DIAG_OFFSET_RAD + sin(s * 0.73) * 0.14;
	float ray_lobe = pow(abs(cos(star_ang * 2.0)), 14.0);
	float ray_radial = (1.0 - smoothstep(0.05, 0.84, r)) * smoothstep(0.01, 0.10, r);
	float star_rays = ray_lobe * ray_radial * (0.55 * flash_env + 0.58 * hot_spike);

	// Crisp thin expanding shockwave ring racing rapidly outward.
	float ring_t = clamp(prog / 0.78, 0.0, 1.0);
	float ring_r = mix(0.08, 0.88, 1.0 - pow(1.0 - ring_t, 2.45));
	float ring_w = mix(0.052, 0.022, ring_t);
	float shock_ring = (1.0 - smoothstep(0.005, ring_w, abs(r - ring_r)))
			* smoothstep(0.0, 0.05, prog)
			* (1.0 - smoothstep(0.42, 0.84, prog));

	vec3 rgb = mid_c * (outer_glow * 0.92 + shock_ring * 0.72 + star_rays * 0.36);
	rgb += hot_c * (core_flash * 1.15 + anam_streak * 0.78 + star_rays * 0.54 + shock_ring * 0.42);
	return rgb;
}

// Mode 1: Tier-3 Charge-Up Gather -> inward-converging qi rays + pulsing core bloom.
vec3 eval_charge_gather(vec2 p, float r, float ang, float prog, float s, vec3 mid_c, vec3 hot_c) {
	float env_in = smoothstep(0.0, 0.14, prog);
	float env_out = 1.0 - smoothstep(0.88, 1.0, prog);
	float env = env_in * env_out;

	// Build intensity smoothly toward launch climax around prog ~ 0.84.
	float climax = pow(clamp(prog / 0.86, 0.0, 1.0), 1.35);
	float pulse = 0.88 + 0.12 * sin(prog * PI_VAL * 6.0);

	// 8 primary + 12 secondary slender inward-streaming qi spokes with subtle spiral twist.
	float twist = r * 1.85 - prog * 2.4;
	float spoke_a = pow(0.5 + 0.5 * cos(ang * 8.0 + s * 1.7 + twist), 7.0);
	float spoke_b = pow(0.5 + 0.5 * cos(ang * 12.0 - s * 2.3 - twist * 0.7), 9.0);
	float spokes = clamp(spoke_a + spoke_b * 0.55, 0.0, 1.0);

	// Two staggered inward-contracting radial waves pulling qi into the core.
	float gather_r1 = mix(0.88, 0.08, pow(prog, 1.25));
	float gather_r2 = mix(0.92, 0.12, pow(fract(prog * 1.4 + 0.38), 1.15));
	float wave_1 = 1.0 - smoothstep(0.02, 0.34, abs(r - gather_r1));
	float wave_2 = (1.0 - smoothstep(0.02, 0.28, abs(r - gather_r2))) * 0.58;
	float inward_rays = spokes * (wave_1 + wave_2 + 0.22 * (1.0 - smoothstep(0.08, 0.82, r)))
			* smoothstep(0.04, 0.18, r);

	// Thin crisp contracting focus ring collapsing toward the caster's launch point.
	float focus_ring = (1.0 - smoothstep(0.005, 0.042, abs(r - gather_r1)))
			* smoothstep(0.06, 0.22, prog)
			* (1.0 - smoothstep(0.78, 0.96, prog));

	// Pulsing core bloom swelling hotter right before projectile unleash.
	float core_rad = mix(0.055, 0.16, climax);
	float core_bloom = ((core_rad * core_rad) / (r * r + core_rad * core_rad * 1.2))
			* (1.0 - smoothstep(0.36, 0.78, r))
			* (0.38 + 0.88 * climax) * pulse;
	float soft_aura = pow(clamp(1.0 - r * 1.08, 0.0, 1.0), 2.3) * (0.34 + 0.58 * climax);

	vec3 rgb = mid_c * (inward_rays * 0.88 + soft_aura * 0.72 + focus_ring * 0.68);
	rgb += hot_c * (core_bloom * 1.05 + inward_rays * 0.42 * climax + focus_ring * 0.44);
	return rgb * env;
}

// Mode 2: Traveling Projectile Light Halo -> soft elongated radial incandescent glow along +X.
vec3 eval_projectile_halo(vec2 p, float r, float prog, float s, vec3 mid_c, vec3 hot_c) {
	float fade_in = smoothstep(0.0, 0.10, prog);
	float fade_out = 1.0 - smoothstep(0.80, 1.0, prog);
	float env = fade_in * fade_out;

	// Elongated elliptical glow centered slightly ahead around the projectile core (+X).
	vec2 ep = vec2((p.x - 0.10) * 0.94, p.y * 1.38);
	float er = length(ep);
	float n_flow = value_noise(vec2(p.x * 3.8 - prog * 3.2 + s * 1.4, p.y * 4.4 + s * 0.9));

	float head_halo = pow(clamp(1.0 - er * 1.02, 0.0, 1.0), 2.05);
	float core_glow = (0.042 / (er * er + 0.065)) * (1.0 - smoothstep(0.35, 0.82, er));

	// Soft luminous wake illumination trailing along -X behind the bolt.
	float wake_x = smoothstep(-0.92, 0.22, p.x) * (1.0 - smoothstep(0.24, 0.86, p.x));
	float wake_y = exp(-p.y * p.y * 6.2);
	float wake_glow = wake_x * wake_y * (0.72 + 0.28 * n_flow) * 0.52;

	vec3 rgb = mid_c * (head_halo * 0.86 + wake_glow * 0.78);
	rgb += hot_c * (core_glow * 0.62 + head_halo * 0.24);
	return rgb * env;
}

void fragment() {
	vec2 p = (UV - vec2(0.5)) * 2.0;
	float r = length(p);
	float ang = atan(p.y, p.x);
	float reduced = step(0.5, reduced_motion);

	// Strict circular feather guard: guaranteed 0.0 at every point on the quad boundary (r >= 1.0).
	float circle_guard = 1.0 - smoothstep(GUARD_INNER_R, GUARD_OUTER_R, r);

	vec3 mid_c = mid_color.rgb;
	vec3 hot_c = mix(core_color.rgb, vec3(1.0, 0.98, 0.94), 0.36);

	// Branchless mode selection (0 = Impact Burst, 1 = Tier-3 Charge Gather, 2 = Traveling Halo).
	float w0 = 1.0 - step(0.5, abs(mode - 0.0));
	float w1 = 1.0 - step(0.5, abs(mode - 1.0));
	float w2 = 1.0 - step(0.5, abs(mode - 2.0));

	vec3 active_rgb = eval_impact_burst(p, r, ang, progress, seed, mid_c, hot_c) * w0
			+ eval_charge_gather(p, r, ang, progress, seed, mid_c, hot_c) * w1
			+ eval_projectile_halo(p, r, progress, seed, mid_c, hot_c) * w2;

	// Under reduced_motion: calm soft steady circular halo at 35% intensity, zero sharp flash spikes.
	float calm_env = smoothstep(0.0, 0.22, progress) * (1.0 - smoothstep(0.72, 1.0, progress));
	float calm_radial = pow(clamp(1.0 - r * 1.08, 0.0, 1.0), 2.2);
	vec3 calm_rgb = mix(mid_c, hot_c, calm_radial * 0.45) * calm_radial * calm_env * REDUCED_INTENSITY;

	vec3 final_rgb = mix(active_rgb, calm_rgb, reduced) * circle_guard;
	float final_a = clamp(opacity * circle_guard, 0.0, 1.0);
	COLOR = vec4(final_rgb * final_a, final_a * COLOR.a);
}
