#pragma once

#include <cstddef>
#include <cstdint>

namespace wc {

// Project-owned 32-bit FNV-1a over UTF-8 (src/core/random/rng_utils.gd, ADR-0002 decision 4).
// 100% Godot-free C++17 header.
static constexpr uint32_t FNV1A_OFFSET = 0x811c9dc5u; // 2166136261u
static constexpr uint32_t FNV1A_PRIME = 0x01000193u;  // 16777619u

inline uint32_t fnv1a_continue(uint32_t h, const uint8_t *data, size_t len) {
	for (size_t i = 0; i < len; ++i) {
		h = (h ^ static_cast<uint32_t>(data[i])) * FNV1A_PRIME;
	}
	return h;
}

inline uint32_t fnv1a_continue_str(uint32_t h, const char *data, size_t len) {
	return fnv1a_continue(h, reinterpret_cast<const uint8_t *>(data), len);
}

inline uint32_t fnv1a(const uint8_t *data, size_t len) {
	return fnv1a_continue(FNV1A_OFFSET, data, len);
}

inline uint32_t fnv1a_str(const char *data, size_t len) {
	return fnv1a_continue_str(FNV1A_OFFSET, data, len);
}

// Formats signed 64-bit integer to decimal ASCII without heap allocation or locale dependency.
// Returns length written into buf (buf must have capacity >= 24).
inline size_t format_i64_ascii(int64_t val, char *buf) {
	char tmp[24];
	size_t n = 0;
	uint64_t u = 0;
	bool neg = val < 0;
	if (neg) {
		u = static_cast<uint64_t>(-(val + 1)) + 1ULL;
	} else {
		u = static_cast<uint64_t>(val);
	}
	if (u == 0) {
		tmp[n++] = '0';
	} else {
		while (u > 0) {
			tmp[n++] = static_cast<char>('0' + (u % 10ULL));
			u /= 10ULL;
		}
	}
	size_t out = 0;
	if (neg) {
		buf[out++] = '-';
	}
	while (n > 0) {
		buf[out++] = tmp[--n];
	}
	return out;
}

inline uint32_t fnv1a_continue_i64(uint32_t h, int64_t val) {
	char buf[24];
	size_t len = format_i64_ascii(val, buf);
	return fnv1a_continue_str(h, buf, len);
}

} // namespace wc
