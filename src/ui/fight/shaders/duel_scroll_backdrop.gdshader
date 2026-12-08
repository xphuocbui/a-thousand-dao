shader_type canvas_item;

// Duel Scroll atmospheric backdrop shader (design/ux/fight-screen.md §2a).
// Pure decorative atmosphere (no-environment-conditions.md, Combat Rule 26).
// Mode 1: is_tribulation == true -> deep storm-slate Thiên Kiếp sky gradient (#0D1018)
//         with slow drifting storm-cloud noise and restrained thunder-violet horizon rim
//         (strictly static when reduced_motion == true).
// Mode 0: use_texture == true -> place painting desaturated ~35%, darkened to ~38% exposure,
//         with warm dark-rosewood radial + top/bottom edge vignette (#120B07).
// Mode 2: fallback -> dark mountain-ink wash (#1A1410 -> #261B14) subtly tinted by region_tint.

uniform bool use_texture = false;
uniform bool is_tribulation = false;
uniform bool reduced_motion = false;
uniform vec4 region_tint : source_color = vec4(0.149, 0.106, 0.078, 1.0);
uniform float desaturate : hint_range(0.0, 1.0) = 0.35;
uniform float exposure : hint_range(0.0, 1.0) = 0.38;
uniform float vignette_strength : hint_range(0.0, 1.0) = 0.85;
uniform vec4 vignette_color : source_color = vec4(0.071, 0.043, 0.027, 1.0);
uniform vec4 trib_primary_color : source_color = vec4(0.56, 0.36, 0.88, 1.0);
uniform vec4 trib_shadow_color : source_color = vec4(0.08, 0.05, 0.16, 1.0);

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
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
	for (int i = 0; i < 4; i++) {
		v += amp * value_noise(p);
		p = p * 2.03 + vec2(17.1, 31.7);
		amp *= 0.5;
	}
	return v;
}

void fragment() {
	vec2 uv = UV;
	vec3 col;

	if (is_tribulation) {
		// Mode 1: Heavenly Tribulation (Thiên Kiếp) portrait-synchronized storm sky + lightning veins
		vec3 pri = trib_primary_color.rgb;
		vec3 shd = trib_shadow_color.rgb;
		vec3 sky_top = mix(vec3(0.032, 0.038, 0.064), shd * 0.65, 0.72);
		vec3 sky_mid = mix(vec3(0.051, 0.063, 0.094), shd, 0.80);
		vec3 rim_glow = mix(shd * 1.35, pri * 0.44, 0.68);
		col = mix(sky_top, sky_mid, smoothstep(0.0, 0.65, uv.y));
		float horizon = smoothstep(0.56, 0.96, uv.y) * (1.0 - smoothstep(0.92, 1.0, uv.y) * 0.35);
		col = mix(col, rim_glow, horizon * 0.64);

		float drift = reduced_motion ? 0.0 : TIME * 0.028;
		float n1 = fbm(vec2(uv.x * 4.5 + drift, uv.y * 2.6 - drift * 0.25));
		float n2 = fbm(vec2(uv.x * 8.0 - drift * 0.65 + 3.7, uv.y * 4.2 + 1.9));
		float clouds = smoothstep(0.32, 0.78, n1 * 0.68 + n2 * 0.32);
		vec3 cloud_low = mix(vec3(0.098, 0.114, 0.165), mix(shd * 1.45, pri * 0.28, 0.38), 0.78);
		vec3 cloud_hi = mix(vec3(0.220, 0.173, 0.302), mix(shd * 1.25, pri * 0.56, 0.68), 0.82);
		vec3 cloud_col = mix(cloud_low, cloud_hi, horizon);
		col = mix(col, cloud_col, clouds * 0.48);

		// Subtle boss-tinted lightning veins threading the upper storm bank (static under reduced_motion)
		float vein_n = fbm(vec2(uv.x * 10.5 + drift * 1.35, uv.y * 5.6 - drift * 0.45));
		float vein_ridge = 1.0 - abs(vein_n * 2.0 - 1.0);
		float veins = pow(clamp(vein_ridge, 0.0, 1.0), 6.0) * smoothstep(0.08, 0.88, 1.0 - uv.y) * clouds;
		float pulse = reduced_motion ? 0.52 : (0.46 + 0.54 * abs(sin(TIME * 1.15 + uv.x * 3.2) * cos(TIME * 1.75 + 0.9)));
		col += pri * veins * (0.24 + 0.22 * pulse);
	} else if (use_texture) {
		// Mode 0: Province place painting — desaturate ~35%, darken exposure ~38%
		vec4 tex = texture(TEXTURE, uv);
		float lum = dot(tex.rgb, vec3(0.299, 0.587, 0.114));
		col = mix(tex.rgb, vec3(lum), desaturate);
		col *= exposure;
	} else {
		// Mode 2: Regional / neutral mountain-ink wash (#1A1410 -> #261B14) tinted by region_tint
		vec3 wash_top = vec3(0.102, 0.078, 0.063);     // #1A1410
		vec3 wash_bot = vec3(0.149, 0.106, 0.078);     // #261B14
		col = mix(wash_top, wash_bot, smoothstep(0.0, 1.0, uv.y));
		col = mix(col, region_tint.rgb, 0.26);

		// Subtle static distant ink mountain silhouettes
		float ridge_far = 0.52 + 0.08 * sin(uv.x * 5.2 + 0.7) + 0.04 * sin(uv.x * 13.0 + 2.1);
		float ridge_near = 0.68 + 0.07 * sin(uv.x * 3.8 + 2.4) + 0.03 * cos(uv.x * 9.5);
		float far_mask = smoothstep(ridge_far - 0.03, ridge_far + 0.03, uv.y);
		float near_mask = smoothstep(ridge_near - 0.025, ridge_near + 0.025, uv.y);
		col = mix(col, col * 0.76, far_mask * 0.55);
		col = mix(col, col * 0.62, near_mask * 0.70);
	}

	// Warm dark-rosewood radial + top/bottom edge vignette (#120B07)
	vec2 centered = (uv - vec2(0.5)) * vec2(1.35, 1.45);
	float rad_vig = smoothstep(0.32, 1.08, length(centered));
	float tb_vig = smoothstep(0.26, 0.50, abs(uv.y - 0.5));
	float vig = clamp(max(rad_vig, tb_vig * 0.88) * vignette_strength, 0.0, 0.94);
	col = mix(col, vignette_color.rgb, vig);

	COLOR = vec4(col, 1.0);
}
