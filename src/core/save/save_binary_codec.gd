class_name SaveBinaryCodec
extends RefCounted
## Binary `TTDB` envelope codec for fast, deterministic saves.
##
## Wire format v1 (default, little-endian):
## - Bytes 0..3: ASCII magic `TTDB` (`0x54 0x54 0x44 0x42`)
## - Byte 4: `uint8` format version (`1`)
## - Bytes 5..8: `uint32` little-endian uncompressed `var_to_bytes` payload length
## - Bytes 9..end: Zstd-compressed `var_to_bytes(payload)` payload
##
## Wire format v2 (reserved native key-interned path for `WorldSimCore` `OPT-17B`, little-endian):
## - Bytes 0..3: ASCII magic `TTDB` (`0x54 0x54 0x44 0x42`)
## - Byte 4: `uint8` format version (`2`)
## - Bytes 5..8: `uint32` little-endian uncompressed v2 payload length
## - Bytes 9..12: `uint32` little-endian flags (bits 0..2 compression mode, bit 3 checksum; mask `0x0F`)
## - Bytes 13..end: compressed key-interned payload whose uncompressed body starts with `TKV2`
##
## Why v1 remains the pure-GDScript default:
## - Pure-GDScript per-value serialization over ~15k people / ~30k items / ~27k-91k events is slower
##   than Godot's C++ `var_to_bytes()` / `bytes_to_var()`, and existing tests pin `FORMAT_VERSION == 1`.
## - [method encode_v2] and `decode()` v2 routing dispatch directly to native `WorldSimCore` when
##   `encode_ttdb_v2` / `decode_ttdb_v2` are bound (with safe v1 fallback on [method encode_v2]).
##
## Security invariants:
## - v1 strictly uses Godot's object-disabled `var_to_bytes()` / `bytes_to_var()` (`allow_objects = false`)
##   and unconditionally scans decoded graphs with [method _contains_object] (D-OPT-17).
## - Rejects non-Dictionary roots, any embedded `TYPE_OBJECT` (including `EncodedObjectAsID`),
##   cycles, and nesting depth >= [constant MAX_CONTAINER_DEPTH] (`1024`).
## - Strictly validates `uncompressed_len <= max_uncompressed_bytes` BEFORE calling `decompress()`
##   or native v2 decoding.

## 4-byte ASCII magic header `TTDB`.
const MAGIC_0: int = 0x54
const MAGIC_1: int = 0x54
const MAGIC_2: int = 0x44
const MAGIC_3: int = 0x42
## Default binary envelope format version (kept at `1` for existing tests and pure-GDScript speed).
const FORMAT_VERSION: int = 1
## Explicit alias for `TTDB` v1 (`var_to_bytes` + Zstd).
const FORMAT_VERSION_V1: int = 1
## Explicit version constant for native key-interned `TTDB` v2 (`OPT-17B`).
const FORMAT_VERSION_V2: int = 2
## Fixed v1 header length in bytes (`4 magic + 1 version + 4 uncompressed_len`).
const HEADER_SIZE: int = 9
## Fixed v2 header length in bytes (`4 magic + 1 version + 4 uncompressed_len + 4 flags`).
const V2_HEADER_SIZE: int = 13
## 4-byte ASCII body magic `TKV2` expected at offset 0 of decompressed `TTDB` v2 payloads.
const V2_BODY_MAGIC_0: int = 0x54
const V2_BODY_MAGIC_1: int = 0x4B
const V2_BODY_MAGIC_2: int = 0x56
const V2_BODY_MAGIC_3: int = 0x32
## Defined flag bitmask for `TTDB` v2 header bytes 9..12 (rejects spoofed v1 Zstd headers in O(1)).
const V2_KNOWN_FLAGS_MASK: int = 0x0F
## Maximum allowed container nesting depth matching native `WorldSimCore::contains_object_variant`.
const MAX_CONTAINER_DEPTH: int = 1024
## Default maximum uncompressed payload size (`256 MiB`) matching [constant SaveStore.MAX_DECOMPRESSED_READ_BYTES].
const DEFAULT_MAX_UNCOMPRESSED_BYTES: int = 268435456


## True if native `WorldSimCore` exposes `encode_ttdb_v2` and `decode_ttdb_v2` (`OPT-17B`).
static func has_native_v2() -> bool:
	var core: RefCounted = WorldSimBackend.get_core()
	return core != null and core.has_method(&"encode_ttdb_v2") and core.has_method(&"decode_ttdb_v2")


## True if [param bytes] begins with the 4-byte `TTDB` magic header.
static func is_ttdb_bytes(bytes: PackedByteArray) -> bool:
	return (
		bytes.size() >= 4
		and bytes[0] == MAGIC_0
		and bytes[1] == MAGIC_1
		and bytes[2] == MAGIC_2
		and bytes[3] == MAGIC_3
	)


## Encodes a Dictionary [param data] into a `TTDB` v1 Zstd binary envelope.
## Returns `{ok, bytes, uncompressed_bytes, stored_bytes, error}`.
## Rejects non-Dictionary roots and any embedded `TYPE_OBJECT`.
static func encode(data: Variant) -> Dictionary:
	if typeof(data) != TYPE_DICTIONARY:
		return {
			"ok": false,
			"bytes": PackedByteArray(),
			"uncompressed_bytes": 0,
			"stored_bytes": 0,
			"error": "SaveBinaryCodec.encode requires a Dictionary root.",
		}
	if _contains_object(data):
		return {
			"ok": false,
			"bytes": PackedByteArray(),
			"uncompressed_bytes": 0,
			"stored_bytes": 0,
			"error": "SaveBinaryCodec.encode refuses payloads containing TYPE_OBJECT.",
		}
	var raw_var: PackedByteArray = var_to_bytes(data)
	var raw_len: int = raw_var.size()
	if raw_len < 4 or raw_len > 0x7FFFFFFF:
		return {
			"ok": false,
			"bytes": PackedByteArray(),
			"uncompressed_bytes": raw_len,
			"stored_bytes": 0,
			"error": "SaveBinaryCodec.encode produced invalid var_to_bytes length %d." % raw_len,
		}
	var compressed: PackedByteArray = raw_var.compress(FileAccess.COMPRESSION_ZSTD)
	if compressed.is_empty():
		return {
			"ok": false,
			"bytes": PackedByteArray(),
			"uncompressed_bytes": raw_len,
			"stored_bytes": 0,
			"error": "SaveBinaryCodec.encode Zstd compression failed.",
		}
	var out := PackedByteArray()
	out.resize(HEADER_SIZE)
	out[0] = MAGIC_0
	out[1] = MAGIC_1
	out[2] = MAGIC_2
	out[3] = MAGIC_3
	out[4] = FORMAT_VERSION
	out.encode_u32(5, raw_len)
	out.append_array(compressed)
	return {
		"ok": true,
		"bytes": out,
		"uncompressed_bytes": raw_len,
		"stored_bytes": out.size(),
		"error": "",
	}


## Encodes a Dictionary [param data] into a `TTDB` v2 key-interned envelope via native
## `WorldSimCore.encode_ttdb_v2` when available, or falls back to [method encode] (`TTDB` v1)
## when native v2 is absent or GDScript fallback is forced.
## Never falls back to v1 when native v2 explicitly rejects a payload (e.g. `TYPE_OBJECT`/cycle).
static func encode_v2(data: Variant) -> Dictionary:
	if typeof(data) != TYPE_DICTIONARY:
		return {
			"ok": false,
			"bytes": PackedByteArray(),
			"uncompressed_bytes": 0,
			"stored_bytes": 0,
			"error": "SaveBinaryCodec.encode_v2 requires a Dictionary root.",
		}
	var core: RefCounted = WorldSimBackend.get_core()
	if core == null or not core.has_method(&"encode_ttdb_v2"):
		return encode(data)
	var native_res: Variant = core.call(&"encode_ttdb_v2", data)
	if not (native_res is Dictionary):
		return {
			"ok": false,
			"bytes": PackedByteArray(),
			"uncompressed_bytes": 0,
			"stored_bytes": 0,
			"error": "SaveBinaryCodec.encode_v2 native encoder returned non-Dictionary result.",
		}
	var res_d: Dictionary = native_res as Dictionary
	if (
		res_d.has("ok")
		and res_d.has("bytes")
		and res_d.has("uncompressed_bytes")
		and res_d.has("stored_bytes")
		and res_d.has("error")
	):
		return res_d
	return {
		"ok": false,
		"bytes": PackedByteArray(),
		"uncompressed_bytes": 0,
		"stored_bytes": 0,
		"error": "SaveBinaryCodec.encode_v2 native encoder returned malformed result.",
	}


## Decodes a `TTDB` v1 Zstd envelope (or `TTDB` v2 key-interned envelope when native
## `WorldSimCore.decode_ttdb_v2` is bound) back into a Dictionary, or returns `null` on any error.
## Strictly enforces [param max_uncompressed_bytes] BEFORE decompression (zip-bomb defense).
## v1 uses `bytes_to_var()` with `allow_objects = false` and unconditional [method _contains_object];
## v2 rejects `TYPE_OBJECT`, cycles, and depth >= [constant MAX_CONTAINER_DEPTH] by construction.
static func decode(bytes: PackedByteArray, max_uncompressed_bytes: int = DEFAULT_MAX_UNCOMPRESSED_BYTES) -> Variant:
	if bytes.size() <= HEADER_SIZE or not is_ttdb_bytes(bytes):
		return null
	var cap: int = max_uncompressed_bytes if max_uncompressed_bytes >= 0 else DEFAULT_MAX_UNCOMPRESSED_BYTES
	var ver: int = bytes[4]
	if ver == FORMAT_VERSION_V2:
		return _decode_v2(bytes, cap)
	if ver != FORMAT_VERSION_V1:
		return null
	var uncompressed_len: int = bytes.decode_u32(5)
	if uncompressed_len < 4 or uncompressed_len > cap or (uncompressed_len & 3) != 0:
		return null
	var compressed: PackedByteArray = bytes.slice(HEADER_SIZE)
	if compressed.is_empty():
		return null
	var raw_var: PackedByteArray = compressed.decompress(uncompressed_len, FileAccess.COMPRESSION_ZSTD)
	if raw_var.size() != uncompressed_len:
		return null
	if (raw_var.decode_u32(0) & 0xFFFF) != TYPE_DICTIONARY:
		return null
	var decoded: Variant = bytes_to_var(raw_var)
	if typeof(decoded) != TYPE_DICTIONARY:
		return null
	if _contains_object(decoded):
		return null
	return decoded


static func _decode_v2(bytes: PackedByteArray, max_uncompressed_bytes: int) -> Variant:
	if bytes.size() <= V2_HEADER_SIZE:
		return null
	var uncompressed_len: int = bytes.decode_u32(5)
	if uncompressed_len < 4 or uncompressed_len > max_uncompressed_bytes:
		return null
	var flags: int = bytes.decode_u32(9)
	if (flags & ~V2_KNOWN_FLAGS_MASK) != 0:
		return null
	var core: RefCounted = WorldSimBackend.get_core()
	if core == null or not core.has_method(&"decode_ttdb_v2"):
		return null
	var decoded: Variant = core.call(&"decode_ttdb_v2", bytes, max_uncompressed_bytes)
	if typeof(decoded) != TYPE_DICTIONARY:
		return null
	return decoded


## Iterative check for any `TYPE_OBJECT` nested anywhere inside Dictionaries (keys or values) or Arrays,
## plus cyclic/excessive-depth rejection. Delegates to native `WorldSimCore.contains_object_variant` when available.
static func _contains_object(root: Variant) -> bool:
	var root_t: int = typeof(root)
	if root_t == TYPE_OBJECT:
		return true
	if root_t != TYPE_DICTIONARY and root_t != TYPE_ARRAY:
		return false
	var native_res: Variant = WorldSimBackend.contains_object_variant(root)
	if native_res is bool:
		return native_res as bool
	var stack: Array = [root]
	var depths: Array[int] = [0]
	while not stack.is_empty():
		var cur: Variant = stack.pop_back()
		var depth: int = int(depths.pop_back())
		var t: int = typeof(cur)
		if t == TYPE_OBJECT:
			return true
		if t == TYPE_DICTIONARY:
			var d: Dictionary = cur as Dictionary
			if d.is_empty():
				continue
			if depth >= MAX_CONTAINER_DEPTH:
				return true
			for k in d:
				var kt: int = typeof(k)
				if kt == TYPE_OBJECT:
					return true
				if kt == TYPE_DICTIONARY or kt == TYPE_ARRAY:
					stack.append(k)
					depths.append(depth + 1)
				var v: Variant = d[k]
				var vt: int = typeof(v)
				if vt == TYPE_OBJECT:
					return true
				if vt == TYPE_DICTIONARY or vt == TYPE_ARRAY:
					stack.append(v)
					depths.append(depth + 1)
		elif t == TYPE_ARRAY:
			var a: Array = cur as Array
			if a.is_empty():
				continue
			if depth >= MAX_CONTAINER_DEPTH:
				return true
			for item in a:
				var it: int = typeof(item)
				if it == TYPE_OBJECT:
					return true
				if it == TYPE_DICTIONARY or it == TYPE_ARRAY:
					stack.append(item)
					depths.append(depth + 1)
	return false
