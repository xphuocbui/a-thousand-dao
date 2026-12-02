#pragma once

#include <cmath>
#include <cstdint>

#if defined(_MSC_VER)
#include <intrin.h>
#endif

namespace wc {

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
// 100% Godot-free C++17 header.
struct Pcg32 {
	uint64_t state = 0;
	uint64_t inc = 0;
	static constexpr uint64_t DEFAULT_INC = 1442695040888963407ULL; // PCG_DEFAULT_INC_64

	inline uint32_t next() {
		uint64_t old = state;
		state = old * 6364136223846793005ULL + inc;
		uint32_t xorshifted = static_cast<uint32_t>(((old >> 18u) ^ old) >> 27u);
		uint32_t rot = static_cast<uint32_t>(old >> 59u);
		return (xorshifted >> rot) | (xorshifted << ((-rot) & 31u));
	}

	inline void seed(uint64_t s) {
		state = 0;
		inc = (DEFAULT_INC << 1u) | 1u;
		next();
		state += s;
		next();
	}

	// RandomPCG::randf(): float in [0, 1) with exponent drawn from w1 and significand from w2.
	inline float randf() {
		uint32_t proto_exp_offset = next();
		if (proto_exp_offset == 0u) {
			return 0.0f;
		}
		uint32_t sig = next() | 0x80000001u;
		return std::ldexp(static_cast<float>(sig), -32 - clz32(proto_exp_offset));
	}
};

} // namespace wc
