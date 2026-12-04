class_name ItemSets
extends RefCounted
## Pure reverse-index lookup over `assets/data/items_sets.json` (Item Database Rule 22, Market F6).
## Caches piece-to-set maps externally keyed by `gd.get_instance_id()` so frozen [GameData] instances
## (ADR-0012) are never mutated and repeated lookups execute in O(1) (`< 0.05 ms`).
##
## Usage:
## [codeblock]
## var sid: String = ItemSets.set_of(gd, "bt-jade-vessel")  # -> "bt-regalia"
## var def: Dictionary = ItemSets.set_def(gd, sid)
## [/codeblock]

## Frozen GameData cache: `gd.get_instance_id() -> {"piece_to_set": Dictionary, "by_id": Dictionary}`.
static var _frozen_cache: Dictionary = {}
## Unfrozen GameData cache: `gd.get_instance_id() -> {"file_src": Variant, "source": Array, "source_len": int, "piece_to_set": Dictionary, "by_id": Dictionary}`.
static var _mutable_cache: Dictionary = {}
static var _cache_mutex: Mutex = Mutex.new()

const _MAX_CACHE_ENTRIES: int = 64


## Returns the authored set id that contains named artifact template [param named_id], or `""` if none.
## Never mutates [param gd] (safe on frozen [GameData], ADR-0012).
static func set_of(gd: GameData, named_id: String) -> String:
	if gd == null or named_id == "":
		return ""
	var entry: Dictionary = _index_for(gd)
	var piece_to_set: Dictionary = entry.get("piece_to_set", {})
	return str(piece_to_set.get(named_id, ""))


## Returns the authored set definition Dictionary for [param set_id], or `{}` if unknown.
static func set_def(gd: GameData, set_id: String) -> Dictionary:
	if gd == null or set_id == "":
		return {}
	var entry: Dictionary = _index_for(gd)
	var by_id: Dictionary = entry.get("by_id", {})
	var rec: Variant = by_id.get(set_id, null)
	return rec if rec is Dictionary else {}


## Returns a shallow copy of the piece template ids belonging to [param set_id], or `[]` if unknown.
static func pieces_of(gd: GameData, set_id: String) -> Array:
	var def: Dictionary = set_def(gd, set_id)
	if def.is_empty():
		return []
	var raw: Variant = def.get("pieces", null)
	return (raw as Array).duplicate() if raw is Array else []


## Clears all cached reverse indexes (primarily for test isolation).
static func clear_cache() -> void:
	_cache_mutex.lock()
	_frozen_cache.clear()
	_mutable_cache.clear()
	_cache_mutex.unlock()


static func _prune_if_full(cache: Dictionary) -> void:
	if cache.size() < _MAX_CACHE_ENTRIES:
		return
	var dead: Array = []
	for cid in cache:
		if not is_instance_id_valid(int(cid)) or instance_from_id(int(cid)) == null:
			dead.append(cid)
	for cid in dead:
		cache.erase(cid)
	if cache.size() >= _MAX_CACHE_ENTRIES:
		cache.clear()


static func _index_for(gd: GameData) -> Dictionary:
	var gid: int = gd.get_instance_id()
	if gd.is_frozen():
		_cache_mutex.lock()
		var cached_f: Variant = _frozen_cache.get(gid, null)
		if cached_f is Dictionary and is_instance_id_valid(gid) and is_same(instance_from_id(gid), gd):
			_cache_mutex.unlock()
			return cached_f as Dictionary
		_cache_mutex.unlock()
		var built_f: Dictionary = _build_index(gd)
		_cache_mutex.lock()
		_prune_if_full(_frozen_cache)
		_frozen_cache[gid] = built_f
		_cache_mutex.unlock()
		return built_f

	var file_src: Variant = gd.file("items_sets") if (gd.registry != null and gd.registry.has_file("items_sets")) else null
	var sets_arr: Array = _raw_sets(gd)
	_cache_mutex.lock()
	var cached_m: Variant = _mutable_cache.get(gid, null)
	if cached_m is Dictionary and is_instance_id_valid(gid) and is_same(instance_from_id(gid), gd):
		var cm: Dictionary = cached_m as Dictionary
		if is_same(cm.get("file_src", null), file_src) and is_same(cm.get("source", null), sets_arr) and int(cm.get("source_len", -1)) == sets_arr.size():
			_cache_mutex.unlock()
			return cm
	_cache_mutex.unlock()
	var built_m: Dictionary = _build_index(gd)
	built_m["file_src"] = file_src
	built_m["source"] = sets_arr
	built_m["source_len"] = sets_arr.size()
	_cache_mutex.lock()
	_prune_if_full(_mutable_cache)
	_mutable_cache[gid] = built_m
	_cache_mutex.unlock()
	return built_m


static func _raw_sets(gd: GameData) -> Array:
	if gd == null or gd.registry == null or not gd.registry.has_file("items_sets"):
		return []
	var f: Dictionary = gd.file("items_sets")
	var raw: Variant = f.get("sets", null)
	return raw as Array if raw is Array else []


static func _build_index(gd: GameData) -> Dictionary:
	var piece_to_set: Dictionary = {}
	var by_id: Dictionary = {}
	for raw_s in _raw_sets(gd):
		if not (raw_s is Dictionary):
			continue
		var s: Dictionary = raw_s as Dictionary
		var sid: String = str(s.get("id", ""))
		if sid == "":
			continue
		if not by_id.has(sid):
			by_id[sid] = s
		var pieces_v: Variant = s.get("pieces", null)
		if not (pieces_v is Array):
			continue
		for raw_p in (pieces_v as Array):
			var pid: String = str(raw_p)
			if pid != "" and not piece_to_set.has(pid):
				piece_to_set[pid] = sid
	return {"piece_to_set": piece_to_set, "by_id": by_id}
