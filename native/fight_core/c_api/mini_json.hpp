#pragma once

#include <cctype>
#include <cerrno>
#include <charconv>
#include <cmath>
#include <cstddef>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <string>
#include <utility>
#include <vector>

namespace fc {
namespace json {

struct JsonVal {
	enum class Type : uint8_t {
		NIL = 0,
		BOOL,
		INT,
		DOUBLE,
		STRING,
		ARRAY,
		OBJECT
	};

	Type type = Type::NIL;
	bool bval = false;
	int64_t ival = 0;
	double dval = 0.0;
	std::string sval;
	std::vector<JsonVal> arr;
	std::vector<std::pair<std::string, JsonVal>> obj;

	JsonVal() = default;

	static JsonVal make_nil() {
		return JsonVal();
	}

	static JsonVal make_bool(bool b) {
		JsonVal v;
		v.type = Type::BOOL;
		v.bval = b;
		return v;
	}

	static JsonVal make_int(int64_t i) {
		JsonVal v;
		v.type = Type::INT;
		v.ival = i;
		return v;
	}

	static JsonVal make_double(double d) {
		JsonVal v;
		v.type = Type::DOUBLE;
		v.dval = d;
		return v;
	}

	static JsonVal make_string(std::string s) {
		JsonVal v;
		v.type = Type::STRING;
		v.sval = std::move(s);
		return v;
	}

	static JsonVal make_array() {
		JsonVal v;
		v.type = Type::ARRAY;
		return v;
	}

	static JsonVal make_object() {
		JsonVal v;
		v.type = Type::OBJECT;
		return v;
	}

	const JsonVal *find(const char *key) const {
		if (type != Type::OBJECT || key == nullptr) {
			return nullptr;
		}
		for (const auto &kv : obj) {
			if (kv.first == key) {
				return &kv.second;
			}
		}
		return nullptr;
	}

	const JsonVal *find(const std::string &key) const {
		if (type != Type::OBJECT) {
			return nullptr;
		}
		for (const auto &kv : obj) {
			if (kv.first == key) {
				return &kv.second;
			}
		}
		return nullptr;
	}

	void obj_set(std::string key, JsonVal val) {
		for (auto &kv : obj) {
			if (kv.first == key) {
				kv.second = std::move(val);
				return;
			}
		}
		obj.emplace_back(std::move(key), std::move(val));
	}
};

namespace detail {

inline void append_utf8(std::string &out, uint32_t cp) {
	if (cp <= 0x7Fu) {
		out.push_back(static_cast<char>(cp));
	} else if (cp <= 0x7FFu) {
		out.push_back(static_cast<char>(0xC0u | (cp >> 6)));
		out.push_back(static_cast<char>(0x80u | (cp & 0x3Fu)));
	} else if (cp <= 0xFFFFu) {
		out.push_back(static_cast<char>(0xE0u | (cp >> 12)));
		out.push_back(static_cast<char>(0x80u | ((cp >> 6) & 0x3Fu)));
		out.push_back(static_cast<char>(0x80u | (cp & 0x3Fu)));
	} else if (cp <= 0x10FFFFu) {
		out.push_back(static_cast<char>(0xF0u | (cp >> 18)));
		out.push_back(static_cast<char>(0x80u | ((cp >> 12) & 0x3Fu)));
		out.push_back(static_cast<char>(0x80u | ((cp >> 6) & 0x3Fu)));
		out.push_back(static_cast<char>(0x80u | (cp & 0x3Fu)));
	}
}

struct Parser {
	static constexpr int MAX_DEPTH = 256;

	const char *s = nullptr;
	size_t n = 0;
	size_t pos = 0;
	int depth = 0;
	std::string err;

	bool fail(const std::string &msg) {
		if (err.empty()) {
			err = "json parse error at byte " + std::to_string(pos) + ": " + msg;
		}
		return false;
	}

	void skip_ws() {
		while (pos < n) {
			char c = s[pos];
			if (c == ' ' || c == '\t' || c == '\r' || c == '\n') {
				pos++;
			} else {
				break;
			}
		}
	}

	bool parse_hex4(uint32_t &out) {
		if (pos + 4 > n) {
			return fail("truncated \\uXXXX escape");
		}
		uint32_t v = 0;
		for (int i = 0; i < 4; i++) {
			char c = s[pos++];
			v <<= 4;
			if (c >= '0' && c <= '9') {
				v |= static_cast<uint32_t>(c - '0');
			} else if (c >= 'a' && c <= 'f') {
				v |= static_cast<uint32_t>(c - 'a' + 10);
			} else if (c >= 'A' && c <= 'F') {
				v |= static_cast<uint32_t>(c - 'A' + 10);
			} else {
				return fail("invalid hex digit in \\uXXXX escape");
			}
		}
		out = v;
		return true;
	}

	bool parse_string(std::string &out) {
		if (pos >= n || s[pos] != '"') {
			return fail("expected '\"'");
		}
		pos++;
		out.clear();
		while (pos < n) {
			unsigned char uc = static_cast<unsigned char>(s[pos++]);
			if (uc == '"') {
				return true;
			}
			if (uc < 0x20u) {
				return fail("unescaped control character in string");
			}
			if (uc != '\\') {
				out.push_back(static_cast<char>(uc));
				continue;
			}
			if (pos >= n) {
				return fail("unterminated escape sequence");
			}
			char esc = s[pos++];
			switch (esc) {
				case '"': out.push_back('"'); break;
				case '\\': out.push_back('\\'); break;
				case '/': out.push_back('/'); break;
				case 'b': out.push_back('\b'); break;
				case 'f': out.push_back('\f'); break;
				case 'n': out.push_back('\n'); break;
				case 'r': out.push_back('\r'); break;
				case 't': out.push_back('\t'); break;
				case 'u': {
					uint32_t u1 = 0;
					if (!parse_hex4(u1)) {
						return false;
					}
					if (u1 >= 0xD800u && u1 <= 0xDBFFu) {
						if (pos + 2 > n || s[pos] != '\\' || s[pos + 1] != 'u') {
							return fail("missing low surrogate after high surrogate");
						}
						pos += 2;
						uint32_t u2 = 0;
						if (!parse_hex4(u2)) {
							return false;
						}
						if (u2 < 0xDC00u || u2 > 0xDFFFu) {
							return fail("invalid low surrogate");
						}
						uint32_t cp = 0x10000u + (((u1 - 0xD800u) << 10) | (u2 - 0xDC00u));
						append_utf8(out, cp);
					} else if (u1 >= 0xDC00u && u1 <= 0xDFFFu) {
						return fail("unpaired low surrogate");
					} else {
						append_utf8(out, u1);
					}
					break;
				}
				default:
					return fail(std::string("invalid escape character '\\") + esc + "'");
			}
		}
		return fail("unterminated string");
	}

	bool parse_number(JsonVal &out) {
		size_t start = pos;
		bool is_float = false;

		if (pos < n && s[pos] == '-') {
			pos++;
		}
		if (pos >= n) {
			return fail("unexpected end of number");
		}
		if (s[pos] == '0') {
			pos++;
		} else if (s[pos] >= '1' && s[pos] <= '9') {
			pos++;
			while (pos < n && s[pos] >= '0' && s[pos] <= '9') {
				pos++;
			}
		} else {
			return fail("invalid number");
		}

		if (pos < n && s[pos] == '.') {
			is_float = true;
			pos++;
			if (pos >= n || s[pos] < '0' || s[pos] > '9') {
				return fail("expected digit after decimal point");
			}
			while (pos < n && s[pos] >= '0' && s[pos] <= '9') {
				pos++;
			}
		}
		if (pos < n && (s[pos] == 'e' || s[pos] == 'E')) {
			is_float = true;
			pos++;
			if (pos < n && (s[pos] == '+' || s[pos] == '-')) {
				pos++;
			}
			if (pos >= n || s[pos] < '0' || s[pos] > '9') {
				return fail("expected digit in exponent");
			}
			while (pos < n && s[pos] >= '0' && s[pos] <= '9') {
				pos++;
			}
		}

		if (!is_float) {
			int64_t iv = 0;
			auto res = std::from_chars(s + start, s + pos, iv);
			if (res.ec == std::errc() && res.ptr == s + pos) {
				out = JsonVal::make_int(iv);
				return true;
			}
		}

		double dv = 0.0;
#if defined(__cpp_lib_to_chars) && __cpp_lib_to_chars >= 201611L
		auto dres = std::from_chars(s + start, s + pos, dv);
		if (dres.ec == std::errc() && dres.ptr == s + pos && std::isfinite(dv)) {
			out = JsonVal::make_double(dv);
			return true;
		}
#else
		std::string tmp(s + start, pos - start);
		errno = 0;
		char *endp = nullptr;
		dv = std::strtod(tmp.c_str(), &endp);
		if (errno == 0 && endp == tmp.c_str() + tmp.size() && std::isfinite(dv)) {
			out = JsonVal::make_double(dv);
			return true;
		}
#endif
		return fail("number out of range");
	}

	bool parse_array(JsonVal &out) {
		if (++depth > MAX_DEPTH) {
			return fail("nesting depth exceeded");
		}
		pos++; // '['
		out = JsonVal::make_array();
		skip_ws();
		if (pos < n && s[pos] == ']') {
			pos++;
			depth--;
			return true;
		}
		while (true) {
			skip_ws();
			JsonVal elem;
			if (!parse_value(elem)) {
				return false;
			}
			out.arr.push_back(std::move(elem));
			skip_ws();
			if (pos >= n) {
				return fail("unterminated array");
			}
			if (s[pos] == ']') {
				pos++;
				depth--;
				return true;
			}
			if (s[pos] != ',') {
				return fail("expected ',' or ']' in array");
			}
			pos++;
		}
	}

	bool parse_object(JsonVal &out) {
		if (++depth > MAX_DEPTH) {
			return fail("nesting depth exceeded");
		}
		pos++; // '{'
		out = JsonVal::make_object();
		skip_ws();
		if (pos < n && s[pos] == '}') {
			pos++;
			depth--;
			return true;
		}
		while (true) {
			skip_ws();
			std::string key;
			if (!parse_string(key)) {
				return false;
			}
			skip_ws();
			if (pos >= n || s[pos] != ':') {
				return fail("expected ':' after object key");
			}
			pos++;
			skip_ws();
			JsonVal val;
			if (!parse_value(val)) {
				return false;
			}
			out.obj_set(std::move(key), std::move(val));
			skip_ws();
			if (pos >= n) {
				return fail("unterminated object");
			}
			if (s[pos] == '}') {
				pos++;
				depth--;
				return true;
			}
			if (s[pos] != ',') {
				return fail("expected ',' or '}' in object");
			}
			pos++;
		}
	}

	bool parse_value(JsonVal &out) {
		skip_ws();
		if (pos >= n) {
			return fail("unexpected end of input");
		}
		char c = s[pos];
		if (c == '{') {
			return parse_object(out);
		}
		if (c == '[') {
			return parse_array(out);
		}
		if (c == '"') {
			std::string str;
			if (!parse_string(str)) {
				return false;
			}
			out = JsonVal::make_string(std::move(str));
			return true;
		}
		if (c == 't') {
			if (pos + 4 <= n && std::memcmp(s + pos, "true", 4) == 0) {
				pos += 4;
				out = JsonVal::make_bool(true);
				return true;
			}
			return fail("invalid literal");
		}
		if (c == 'f') {
			if (pos + 5 <= n && std::memcmp(s + pos, "false", 5) == 0) {
				pos += 5;
				out = JsonVal::make_bool(false);
				return true;
			}
			return fail("invalid literal");
		}
		if (c == 'n') {
			if (pos + 4 <= n && std::memcmp(s + pos, "null", 4) == 0) {
				pos += 4;
				out = JsonVal::make_nil();
				return true;
			}
			return fail("invalid literal");
		}
		if (c == '-' || (c >= '0' && c <= '9')) {
			return parse_number(out);
		}
		return fail(std::string("unexpected character '") + c + "'");
	}
};

} // namespace detail

inline bool parse_json(const char *src, size_t len, JsonVal &out, std::string &err) {
	if (src == nullptr) {
		err = "json input is null";
		return false;
	}
	detail::Parser p;
	p.s = src;
	p.n = len;
	if (!p.parse_value(out)) {
		err = std::move(p.err);
		return false;
	}
	p.skip_ws();
	if (p.pos != p.n) {
		err = "json parse error at byte " + std::to_string(p.pos) + ": trailing characters";
		return false;
	}
	return true;
}

inline bool parse_json(const char *src, JsonVal &out, std::string &err) {
	if (src == nullptr) {
		err = "json input is null";
		return false;
	}
	return parse_json(src, std::strlen(src), out, err);
}

// Adapter matching fc::pack::ValAdapter expected by native/fight_core/src/pack_common.hpp.
struct JsonValAdapter {
	using Val = JsonVal;

	static bool is_nil(const Val &v) {
		return v.type == JsonVal::Type::NIL;
	}

	static bool is_dict(const Val &v) {
		return v.type == JsonVal::Type::OBJECT;
	}

	static bool is_array(const Val &v) {
		return v.type == JsonVal::Type::ARRAY;
	}

	static bool is_string(const Val &v) {
		return v.type == JsonVal::Type::STRING;
	}

	static bool is_number(const Val &v) {
		return v.type == JsonVal::Type::INT || v.type == JsonVal::Type::DOUBLE;
	}

	static bool has(const Val &d, const char *key) {
		return d.find(key) != nullptr;
	}

	static const Val &get(const Val &d, const char *key) {
		static const JsonVal kNil;
		const JsonVal *p = d.find(key);
		return p != nullptr ? *p : kNil;
	}

	static double as_double(const Val &v) {
		switch (v.type) {
			case JsonVal::Type::DOUBLE: return v.dval;
			case JsonVal::Type::INT: return static_cast<double>(v.ival);
			case JsonVal::Type::BOOL: return v.bval ? 1.0 : 0.0;
			case JsonVal::Type::STRING: return std::strtod(v.sval.c_str(), nullptr);
			default: return 0.0;
		}
	}

	static int64_t as_int(const Val &v) {
		switch (v.type) {
			case JsonVal::Type::INT: return v.ival;
			case JsonVal::Type::DOUBLE: return static_cast<int64_t>(v.dval);
			case JsonVal::Type::BOOL: return v.bval ? 1 : 0;
			case JsonVal::Type::STRING: return std::strtoll(v.sval.c_str(), nullptr, 10);
			default: return 0;
		}
	}

	static bool as_bool(const Val &v) {
		switch (v.type) {
			case JsonVal::Type::BOOL: return v.bval;
			case JsonVal::Type::INT: return v.ival != 0;
			case JsonVal::Type::DOUBLE: return v.dval != 0.0;
			case JsonVal::Type::STRING: return !v.sval.empty();
			case JsonVal::Type::ARRAY: return !v.arr.empty();
			case JsonVal::Type::OBJECT: return !v.obj.empty();
			default: return false;
		}
	}

	static std::string as_string(const Val &v) {
		switch (v.type) {
			case JsonVal::Type::STRING: return v.sval;
			case JsonVal::Type::INT: return std::to_string(v.ival);
			case JsonVal::Type::BOOL: return v.bval ? "true" : "false";
			case JsonVal::Type::DOUBLE: {
				char buf[64];
				std::snprintf(buf, sizeof(buf), "%.17g", v.dval);
				return std::string(buf);
			}
			default: return std::string();
		}
	}

	template <typename Fn>
	static void for_each_key(const Val &d, Fn &&fn) {
		if (d.type != JsonVal::Type::OBJECT) {
			return;
		}
		for (const auto &kv : d.obj) {
			if (!fn(kv.first, kv.second)) {
				break;
			}
		}
	}

	template <typename Fn>
	static void for_each_elem(const Val &a, Fn &&fn) {
		if (a.type != JsonVal::Type::ARRAY) {
			return;
		}
		for (const auto &elem : a.arr) {
			if (!fn(elem)) {
				break;
			}
		}
	}
};

// Fast streaming JSON writer with %.17g shortest-exact float output and full UTF-8/control-char escaping.
class JsonWriter {
public:
	std::string buf;

	explicit JsonWriter(size_t reserve_bytes = 512) {
		buf.reserve(reserve_bytes);
		need_comma.reserve(16);
	}

	void begin_obj() {
		before_val();
		buf.push_back('{');
		need_comma.push_back(false);
		expect_val = false;
	}

	void end_obj() {
		buf.push_back('}');
		if (!need_comma.empty()) {
			need_comma.pop_back();
		}
	}

	void begin_arr() {
		before_val();
		buf.push_back('[');
		need_comma.push_back(false);
		expect_val = false;
	}

	void end_arr() {
		buf.push_back(']');
		if (!need_comma.empty()) {
			need_comma.pop_back();
		}
	}

	void key(const char *k, size_t len) {
		if (!need_comma.empty()) {
			if (need_comma.back()) {
				buf.push_back(',');
			}
			need_comma.back() = true;
		}
		write_escaped(k, len);
		buf.push_back(':');
		expect_val = true;
	}

	void key(const char *k) {
		key(k, std::strlen(k));
	}

	void key(const std::string &k) {
		key(k.data(), k.size());
	}

	void val_null() {
		before_val();
		buf.append("null", 4);
	}

	void val_bool(bool b) {
		before_val();
		if (b) {
			buf.append("true", 4);
		} else {
			buf.append("false", 5);
		}
	}

	void val_int(int64_t i) {
		before_val();
		char tmp[32];
		auto res = std::to_chars(tmp, tmp + sizeof(tmp), i);
		if (res.ec == std::errc()) {
			buf.append(tmp, static_cast<size_t>(res.ptr - tmp));
		} else {
			int n = std::snprintf(tmp, sizeof(tmp), "%lld", static_cast<long long>(i));
			if (n > 0) {
				buf.append(tmp, static_cast<size_t>(n));
			}
		}
	}

	void val_uint(uint64_t u) {
		before_val();
		char tmp[32];
		auto res = std::to_chars(tmp, tmp + sizeof(tmp), u);
		if (res.ec == std::errc()) {
			buf.append(tmp, static_cast<size_t>(res.ptr - tmp));
		} else {
			int n = std::snprintf(tmp, sizeof(tmp), "%llu", static_cast<unsigned long long>(u));
			if (n > 0) {
				buf.append(tmp, static_cast<size_t>(n));
			}
		}
	}

	void val_double(double d) {
		before_val();
		if (!std::isfinite(d)) {
			buf.append("null", 4);
			return;
		}
		if (d == 0.0) {
			d = 0.0; // normalize -0.0
		}
		char tmp[64];
#if defined(__cpp_lib_to_chars) && __cpp_lib_to_chars >= 201611L
		auto res = std::to_chars(tmp, tmp + sizeof(tmp), d);
		if (res.ec == std::errc()) {
			buf.append(tmp, static_cast<size_t>(res.ptr - tmp));
			return;
		}
#endif
		int n = std::snprintf(tmp, sizeof(tmp), "%.17g", d);
		if (n > 0) {
			buf.append(tmp, static_cast<size_t>(n));
		}
	}

	void val_str(const char *s, size_t len) {
		before_val();
		write_escaped(s, len);
	}

	void val_str(const char *s) {
		if (s == nullptr) {
			val_null();
			return;
		}
		val_str(s, std::strlen(s));
	}

	void val_str(const std::string &s) {
		val_str(s.data(), s.size());
	}

	void val_char(char c) {
		before_val();
		write_escaped(&c, 1);
	}

	void kv_null(const char *k) { key(k); val_null(); }
	void kv_bool(const char *k, bool b) { key(k); val_bool(b); }
	void kv_int(const char *k, int64_t i) { key(k); val_int(i); }
	void kv_uint(const char *k, uint64_t u) { key(k); val_uint(u); }
	void kv_double(const char *k, double d) { key(k); val_double(d); }
	void kv_str(const char *k, const char *s) { key(k); val_str(s); }
	void kv_str(const char *k, const std::string &s) { key(k); val_str(s); }
	void kv_char(const char *k, char c) { key(k); val_char(c); }

private:
	std::vector<bool> need_comma;
	bool expect_val = false;

	void before_val() {
		if (expect_val) {
			expect_val = false;
			return;
		}
		if (!need_comma.empty()) {
			if (need_comma.back()) {
				buf.push_back(',');
			}
			need_comma.back() = true;
		}
	}

	void write_escaped(const char *s, size_t len) {
		static const char kHex[] = "0123456789abcdef";
		buf.push_back('"');
		for (size_t i = 0; i < len; i++) {
			unsigned char uc = static_cast<unsigned char>(s[i]);
			switch (uc) {
				case '"': buf.append("\\\"", 2); break;
				case '\\': buf.append("\\\\", 2); break;
				case '\b': buf.append("\\b", 2); break;
				case '\f': buf.append("\\f", 2); break;
				case '\n': buf.append("\\n", 2); break;
				case '\r': buf.append("\\r", 2); break;
				case '\t': buf.append("\\t", 2); break;
				default:
					if (uc < 0x20u) {
						char esc[6] = { '\\', 'u', '0', '0', kHex[uc >> 4], kHex[uc & 0x0Fu] };
						buf.append(esc, 6);
					} else {
						buf.push_back(static_cast<char>(uc));
					}
					break;
			}
		}
		buf.push_back('"');
	}
};

} // namespace json
} // namespace fc
