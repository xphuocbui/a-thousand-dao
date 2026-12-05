class_name RngUtils
extends RefCounted
## Stateless helpers over an injected [RandomNumberGenerator].


## Returns an index chosen with probability proportional to [param weights].
static func weighted_index(rng: RandomNumberGenerator, weights: Array) -> int:
	if weights.is_empty():
		return -1
	var total: float = 0.0
	var last_pos: int = -1
	for i in weights.size():
		var raw: float = float(weights[i])
		if not is_finite(raw):
			return -1
		var w: float = maxf(raw, 0.0)
		total += w
		if w > 0.0:
			last_pos = i
	if total <= 0.0 or not is_finite(total) or last_pos < 0:
		return -1
	return _weighted_index_from_total(rng.randf(), weights, total, last_pos)


## Pure weighted-index selection from a unit roll [param u] in [0.0, 1.0].
static func _weighted_index_from_unit(u: float, weights: Array) -> int:
	if weights.is_empty() or not is_finite(u):
		return -1
	var total: float = 0.0
	var last_pos: int = -1
	for i in weights.size():
		var raw: float = float(weights[i])
		if not is_finite(raw):
			return -1
		var w: float = maxf(raw, 0.0)
		total += w
		if w > 0.0:
			last_pos = i
	if total <= 0.0 or not is_finite(total) or last_pos < 0:
		return -1
	return _weighted_index_from_total(u, weights, total, last_pos)


static func _weighted_index_from_total(u: float, weights: Array, total: float, last_pos: int) -> int:
	var roll: float = u * total
	for i in weights.size():
		var w: float = maxf(float(weights[i]), 0.0)
		roll -= w
		if roll < 0.0:
			return i
	return last_pos


## Picks an element of [param items] weighted by each item's [param key] field.
static func weighted_pick(rng: RandomNumberGenerator, items: Array, key: String = "weight") -> Variant:
	if items.is_empty():
		return null
	var weights: Array = []
	for item in items:
		if not (item is Dictionary):
			return null
		var raw: Variant = (item as Dictionary).get(key, 1.0)
		if raw == null or not (raw is int or raw is float):
			return null
		weights.append(float(raw))
	var i: int = weighted_index(rng, weights)
	return null if i < 0 else items[i]


## Picks a uniformly random element, or null for an empty array.
static func pick(rng: RandomNumberGenerator, items: Array) -> Variant:
	if items.is_empty():
		return null
	return items[rng.randi_range(0, items.size() - 1)]


## Returns true with probability [param p] (clamped to 0..1).
static func chance(rng: RandomNumberGenerator, p: float) -> bool:
	if is_nan(p) or p <= 0.0:
		return false
	if p >= 1.0:
		return true
	return rng.randf() < p


## Uniform float from a two-element range array [lo, hi].
static func range_f(rng: RandomNumberGenerator, bounds: Array) -> float:
	return rng.randf_range(float(bounds[0]), float(bounds[1]))


## Normal sample clamped to [lo, hi].
static func normal_clamped(rng: RandomNumberGenerator, mean: float, sd: float, lo: float, hi: float) -> float:
	return clampf(rng.randfn(mean, sd), lo, hi)


## Returns a shuffled copy of [param items] (Fisher-Yates with the given RNG).
static func shuffled(rng: RandomNumberGenerator, items: Array) -> Array:
	var out: Array = items.duplicate()
	for i in range(out.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: Variant = out[i]
		out[i] = out[j]
		out[j] = tmp
	return out


## A string hash the project owns (32-bit FNV-1a over UTF-8), for keyed streams (ADR-0002 decision 4). Unlike Godot's
static func stable_hash(s: String) -> int:
	var h: int = 2166136261
	for b in s.to_utf8_buffer():
		h = ((h ^ b) * 16777619) & 0xFFFFFFFF
	return h


## Continues an FNV-1a [method stable_hash] state [param h] with suffix [param s] (bit-identical to hashing `a + b`).
static func stable_hash_continue(h: int, s: String) -> int:
	for b in s.to_utf8_buffer():
		h = ((h ^ b) * 16777619) & 0xFFFFFFFF
	return h


## Continues an FNV-1a [method stable_hash] state [param h] with pre-encoded UTF-8 [param bytes].
static func stable_hash_bytes(h: int, bytes: PackedByteArray) -> int:
	for b in bytes:
		h = ((h ^ b) * 16777619) & 0xFFFFFFFF
	return h


## Returns a local [RandomNumberGenerator] seeded via [method stable_hash] of [param key]
static func keyed_rng(key: String) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = stable_hash(key)
	return rng


## Returns a deterministic index in [code]0..count - 1[/code] drawn from [method keyed_rng],
static func keyed_index(key: String, count: int) -> int:
	if count <= 0:
		return -1
	return keyed_rng(key).randi_range(0, count - 1)
