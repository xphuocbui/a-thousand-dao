shader_type canvas_item;

// Persistent rotating Ward Mandala ring framing defender's vertical portrait
// (design/ux/fight-screen.md §2d).
// - Keeps the inner portrait face strictly clear while illuminating the outer ring.
// - Supports forward-only absorb_pulse, low-shield (<= 30%) amber fracture notches,
//   outward radial shatter_progress breakup, and colourblind dashed-double-ring geometry.

uniform float angle_rad = 0.0;
uniform vec4 tint_color : source_color = vec4(0.478, 0.722, 0.847, 1.0);
uniform float opacity : hint_range(0.0, 1.0) = 0.88;
uniform float absorb_pulse : hint_range(0.0, 1.0) = 0.0;
uniform float crack_amount : hint_range(0.0, 1.0) = 0.0;
uniform float shatter_progress : hint_range(0.0, 1.0) = 0.0;
uniform float colourblind_dashed : hint_range(0.0, 1.0) = 0.0;

const float TWO_PI = 6.28318530718;

float hash11(float x) {
	return fract(sin(x * 127.1 + 311.7) * 43758.5453123);
}

void fragment() {
	vec2 p = UV - vec2(0.5);
	float r_raw = length(p);
	float theta_raw = atan(p.y, p.x);

	// Outward radial shard displacement during ward shatter.
	float shard_fade = 1.0;
	vec2 p_eff = p;
	if (shatter_progress > 0.001) {
		float sector_count = 12.0;
		float sector_w = TWO_PI / sector_count;
		float sector_id = floor((theta_raw + 3.14159265) / sector_w);
		float jitter = hash11(sector_id + 1.3);
		float mid_ang = (sector_id + 0.5) * sector_w - 3.14159265;
		vec2 outward = vec2(cos(mid_ang), sin(mid_ang));
		float push = shatter_progress * (0.14 + 0.10 * jitter);
		p_eff -= outward * push;

		// Subtle tangential twist per shard.
		float spin = (jitter - 0.5) * shatter_progress * 0.55;
		float cs_s = cos(spin);
		float sn_s = sin(spin);
		p_eff = mat2(vec2(cs_s, -sn_s), vec2(sn_s, cs_s)) * p_eff;
		shard_fade = 1.0 - smoothstep(0.48, 1.0, shatter_progress);
	}

	float r = length(p_eff);
	float theta = atan(p_eff.y, p_eff.x);

	// Rotate UV around center by angle_rad for steady clockwise mandala motion.
	float cs = cos(angle_rad);
	float sn = sin(angle_rad);
	vec2 rot_p = mat2(vec2(cs, -sn), vec2(sn, cs)) * p_eff;
	vec2 sample_uv = rot_p + vec2(0.5);

	float in_bounds = step(0.0, sample_uv.x) * step(sample_uv.x, 1.0)
			* step(0.0, sample_uv.y) * step(sample_uv.y, 1.0);
	vec4 tex = texture(TEXTURE, clamp(sample_uv, vec2(0.0), vec2(1.0)));
	float tex_lum = dot(tex.rgb, vec3(0.299, 0.587, 0.114)) * tex.a * in_bounds;

	// Ring envelope keeps portrait center unobstructed while hugging the frame border.
	float inner_clear = smoothstep(0.32, 0.365, r);
	float outer_clip = 1.0 - smoothstep(0.475, 0.50, r);
	float ring_env = inner_clear * outer_clip;

	// Crisp geometric double-ring & 8-fold Bagua ticks blended with grayscale mandala mask.
	float outer_line = exp(-pow((r - 0.455) / 0.012, 2.0));
	float inner_line = exp(-pow((r - 0.382) / 0.009, 2.0));
	float rel_ang = theta - angle_rad;
	float ticks = pow(max(0.0, cos(rel_ang * 8.0)), 14.0)
			* smoothstep(0.375, 0.395, r) * (1.0 - smoothstep(0.448, 0.465, r));

	// Colourblind geometric redundancy: crisp 16-dash outer ring + solid inner double-ring.
	if (colourblind_dashed > 0.5) {
		float dash = smoothstep(-0.08, 0.08, sin(rel_ang * 16.0));
		outer_line *= mix(0.15, 1.15, dash);
		inner_line *= 1.15;
	}

	float proc_ring = clamp(outer_line * 0.85 + inner_line * 0.65 + ticks * 0.55, 0.0, 1.0);
	float mask = clamp(max(tex_lum * ring_env, proc_ring * 0.72), 0.0, 1.0);

	// Low-shield (<= 30%) amber fracture notches carved across the ring.
	float amber_edge = 0.0;
	if (crack_amount > 0.001) {
		float notch_wave = abs(sin((theta + 0.35) * 3.0 + sin(r * 28.0) * 0.32));
		float notch_width = mix(0.0, 0.22, crack_amount);
		float notch_cut = 1.0 - smoothstep(notch_width * 0.45, notch_width, notch_wave);
		float notch_rim = smoothstep(notch_width * 0.35, notch_width * 1.15, notch_wave)
				* (1.0 - smoothstep(notch_width * 1.15, notch_width * 2.1, notch_wave));
		mask *= (1.0 - notch_cut * 0.88 * crack_amount);
		amber_edge = notch_rim * crack_amount;
	}

	// Forward-only absorb ripple expanding across the mandala face.
	float pulse_ring = 0.0;
	if (absorb_pulse > 0.001) {
		float ripple_r = mix(0.34, 0.49, 1.0 - absorb_pulse);
		pulse_ring = exp(-pow((r_raw - ripple_r) / 0.022, 2.0)) * absorb_pulse;
	}

	vec3 core_ivory = vec3(0.980, 0.957, 0.906);
	vec3 stress_amber = vec3(0.960, 0.620, 0.160);
	float core_hot = smoothstep(0.62, 0.96, mask);
	vec3 rgb = mix(tint_color.rgb, core_ivory, core_hot * 0.55);
	rgb = mix(rgb, stress_amber, clamp(amber_edge * 0.95 + crack_amount * 0.28, 0.0, 0.92));
	rgb = mix(rgb, core_ivory, clamp(absorb_pulse * 0.55 + pulse_ring * 0.75, 0.0, 0.90));
	rgb *= (1.15 + absorb_pulse * 0.45);

	float alpha = clamp((mask + pulse_ring * 0.65) * opacity * shard_fade, 0.0, 1.0);
	COLOR = vec4(rgb, alpha * COLOR.a);
}
