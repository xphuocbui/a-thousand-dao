#pragma once

#include <cmath>
#include <cstdint>
#ifdef FC_PROBE_ENABLED
#include <cstddef>
#include <vector>
#endif

#if defined(_MSC_VER)
#include <intrin.h>
#endif

namespace fc {

inline int clz32(uint32_t x) {
#if defined(_MSC_VER)
	unsigned long idx = 0;
	_BitScanReverse(&idx, x);
	return 31 - static_cast<int>(idx);
#else
	return __builtin_clz(x);
#endif
}

// Godot-compatible PCG32 (RandomPCG): PCG_DEFAULT_INC_64 and RandomPCG::randf() bit-identical stream.
struct Pcg32 {
	uint64_t state = 0;
	uint64_t inc = 0;
	static constexpr uint64_t DEFAULT_INC = 1442695040888963407ULL; // PCG_DEFAULT_INC_64

#ifdef FC_PROBE_ENABLED
	uint64_t draws = 0;
	std::vector<float> scripted;
	size_t scripted_pos = 0;
	bool strict_scripted = false;
	bool scripted_underrun = false;

	inline void set_scripted(const std::vector<float> &rolls, bool strict = false) {
		scripted = rolls;
		scripted_pos = 0;
		strict_scripted = strict;
		scripted_underrun = false;
	}

	inline void clear_scripted() {
		scripted.clear();
		scripted_pos = 0;
		strict_scripted = false;
		scripted_underrun = false;
	}

	inline uint64_t draw_count() const {
		return draws;
	}

	inline bool had_underrun() const {
		return scripted_underrun;
	}
#endif

	inline uint32_t next() {
		uint64_t old = state;
		state = old * 6364136223846793005ULL + inc;
		uint32_t xorshifted = static_cast<uint32_t>(((old >> 18u) ^ old) >> 27u);
		uint32_t rot = static_cast<uint32_t>(old >> 59u);
		return (xorshifted >> rot) | (xorshifted << ((-rot) & 31u));
	}

	inline uint32_t next_u32() {
#ifdef FC_PROBE_ENABLED
		draws++;
#endif
		return next();
	}

	inline void seed(uint64_t s) {
		state = 0;
		inc = (DEFAULT_INC << 1u) | 1u;
		next();
		state += s;
		next();
#ifdef FC_PROBE_ENABLED
		draws = 0;
#endif
	}

	// RandomPCG::randf(): float in [0, 1) with exponent drawn from w1 and significand from w2.
	inline float randf() {
#ifdef FC_PROBE_ENABLED
		draws++;
		if (!scripted.empty()) {
			if (scripted_pos < scripted.size()) {
				return scripted[scripted_pos++];
			}
			if (strict_scripted) {
				scripted_underrun = true;
				return 0.0f;
			}
		} else if (strict_scripted) {
			scripted_underrun = true;
			return 0.0f;
		}
#endif
		uint32_t proto_exp_offset = next();
		if (proto_exp_offset == 0u) {
			return 0.0f;
		}
		uint32_t sig = next() | 0x80000001u;
		return std::ldexp(static_cast<float>(sig), -32 - clz32(proto_exp_offset));
	}
};

} // namespace fc
