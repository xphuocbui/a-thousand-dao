class_name SaveBinaryCodec
extends RefCounted
## Binary `TTDB` v1 envelope codec (`var_to_bytes` + Zstd) for fast, deterministic saves.
##
## Wire format (little-endian):
## - Bytes 0..3: ASCII magic `TTDB` (`0x54 0x54 0x44 0x42`)
## - Byte 4: `uint8` format version (`1`)
## - Bytes 5..8: `uint32` little-endian uncompressed `var_to_bytes` payload length
## - Bytes 9..end: Zstd-compressed `var_to_bytes(payload)` payload
##
## Security invariants:
## - Strictly uses Godot's object-disabled `var_to_bytes()` / `bytes_to_var()` (`allow_objects = false`).
## - Rejects non-Dictionary roots and any embedded `TYPE_OBJECT` (including `EncodedObjectAsID`).
## - Strictly validates `uncompressed_len <= max_uncompressed_bytes` BEFORE calling `decompress()`.

## 4-byte ASCII magic header `TTDB`.
const MAGIC_0: int = 0x54
const MAGIC_1: int = 0x54
const MAGIC_2: int = 0x44
const MAGIC_3: int = 0x42
## Current binary envelope format version.
const FORMAT_VERSION: int = 1
## Fixed header length in bytes (`4 magic + 1 version + 4 uncompressed_len`).
const HEADER_SIZE: int = 9
## Default maximum uncompressed payload size (`256 MiB`) matching [constant SaveStore.MAX_DECOMPRESSED_READ_BYTES].
const DEFAULT_MAX_UNCOMPRESSED_BYTES: int = 268435456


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


## Decodes a `TTDB` v1 Zstd binary envelope back into a Dictionary, or returns `null` on any error.
## Strictly enforces [param max_uncompressed_bytes] BEFORE Zstd decompression (zip-bomb defense),
## uses `bytes_to_var()` with `allow_objects = false`, and rejects non-Dictionary roots or any
## embedded `TYPE_OBJECT` (including `EncodedObjectAsID`).
static func decode(bytes: PackedByteArray, max_uncompressed_bytes: int = DEFAULT_MAX_UNCOMPRESSED_BYTES) -> Variant:
	if bytes.size() <= HEADER_SIZE or not is_ttdb_bytes(bytes):
		return null
	if bytes[4] != FORMAT_VERSION:
		return null
	var uncompressed_len: int = bytes.decode_u32(5)
	var cap: int = max_uncompressed_bytes if max_uncompressed_bytes >= 0 else DEFAULT_MAX_UNCOMPRESSED_BYTES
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


## Iterative check for any `TYPE_OBJECT` nested anywhere inside Dictionaries (keys or values) or Arrays,
## plus cyclic/excessive-depth rejection. Delegates to native `WorldSimCore.contains_object_variant` when available.
static func _contains_object(root: Variant) -> bool:
	var native_res: Variant = WorldSimBackend.contains_object_variant(root)
	if native_res is bool:
		return native_res as bool
	var stack: Array = [root]
	var depths: PackedInt32Array = PackedInt32Array([0])
	while not stack.is_empty():
		var cur: Variant = stack.pop_back()
		var depth: int = depths[depths.size() - 1]
		depths.resize(depths.size() - 1)
		var t: int = typeof(cur)
		if t == TYPE_OBJECT:
			return true
		if t == TYPE_DICTIONARY:
			var d: Dictionary = cur as Dictionary
			if d.is_empty():
				continue
			if depth >= 1024:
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
			if depth >= 1024:
				return true
			for item in a:
				var it: int = typeof(item)
				if it == TYPE_OBJECT:
					return true
				if it == TYPE_DICTIONARY or it == TYPE_ARRAY:
					stack.append(item)
					depths.append(depth + 1)
	return false
