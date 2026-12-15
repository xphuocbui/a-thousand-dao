class_name EventTemplateSource
extends RefCounted
## Unified offline event template source across [code]events_templates.json[/code],

const _EventConditions = preload("res://src/gameplay/events/event_conditions.gd")

var _gd: GameData
var _db: WorldDB
var _builds: BuildGenerator
var _npc_capable_cache: Array = []
var _npc_capable_built: bool = false
var _npc_bucket_cache: Dictionary = {}
var _npc_bucket_meta_cache: Dictionary = {}
var _npc_fill_meta_cache: Dictionary = {}
var _npc_tpl_arr_ref: Variant = null
var _npc_tpl_arr_size: int = -1
var _npc_hook_arr_ref: Variant = null
var _npc_hook_arr_size: int = -1
var _template_by_id: Dictionary = {}
var _template_domain_by_id: Dictionary = {}
var _template_by_id_built: bool = false
var _tpl_id_t_ref: Variant = null
var _tpl_id_t_size: int = -1
var _tpl_id_h_ref: Variant = null
var _tpl_id_h_size: int = -1
var _tpl_id_s_ref: Variant = null
var _tpl_id_s_size: int = -1
var _story_by_id: Dictionary = {}
var _story_by_id_built: bool = false
var _story_arr_ref: Variant = null
var _story_arr_size: int = -1
var _min_choices_cached: int = -1
var _default_cd_cached: int = -1
var _season_cache_active: bool = false
var _season_by_sect_built: bool = false
var _season_known_built: bool = false
var _season_known_frozen: bool = false
var _season_by_sect: Dictionary = {}
var _season_sect_lazy: Dictionary = {}
var _season_ord_map: Dictionary = {}
var _season_ord_next: int = 0
var _season_met_att_recs: Array = []
var _season_known: Array = []
var _season_known_ords: Array = []
var _season_known_set: Dictionary = {}
var _season_living_snap: Array = []
var _season_extra_ord: int = 0
var _season_cast_by_key: Dictionary = {}
var _kn_cache_db_id: int = 0
var _kn_cache_ev_tbl_ref: Variant = null
var _kn_cache_ev_diff: int = -1
var _kn_cache_ev_idx_size: int = -1
var _kn_ev_recs: Array = []
var _kn_ev_ords: PackedInt32Array = PackedInt32Array()
var _kn_ev_set: Dictionary = {}


func _init(gd: GameData, db: WorldDB, builds: BuildGenerator) -> void:
	_gd = gd
	_db = db
	_builds = builds


## Prebuilds O(1) sect/known/cast indexes for the NPC seasonal event pass so _bind_npc never scans 5,000+ people.
func begin_npc_season_cache() -> void:
	_season_by_sect = {}
	_season_known = []
	_season_known_ords = []
	_season_known_set = {}
	_season_living_snap = []
	_season_extra_ord = 0
	_season_cast_by_key = {}
	_season_by_sect_built = true
	_season_known_built = true
	_season_known_frozen = true
	if _db == null:
		_season_cache_active = true
		return
	for p in _db.living():
		if not bool(p.get("alive", false)) or bool(p.get("is_beast", false)):
			continue
		var sid: String = str(p.get("sect_id", ""))
		if sid != "":
			var slist: Variant = _season_by_sect.get(sid)
			if slist == null:
				_season_by_sect[sid] = [p]
			else:
				(slist as Array).append(p)
		var pid: String = str(p.get("id", ""))
		if bool(p.get("met_player", false)) or int(p.get("attitude", 0)) != 0 or _db.has_events(pid):
			_season_known.append(p)
		var ck: String = str(p.get("cast_key", ""))
		if ck != "":
			_season_cast_by_key[ck] = p
	_season_cache_active = true


## Sets prebuilt seasonal lookup indexes (passing empty by_sect/known defers building them lazily until first needed).
func set_npc_season_cache(
	by_sect: Dictionary,
	known: Array,
	cast_by_key: Dictionary,
	lazy_sect_known: bool = false,
	known_ords: Array = [],
	known_set: Dictionary = {},
	living_snap: Array = []
) -> void:
	_season_by_sect = by_sect
	_season_sect_lazy = {}
	_season_ord_map = {}
	_season_ord_next = 0
	_season_met_att_recs = []
	_season_known = known
	_season_known_ords = known_ords
	_season_known_set = known_set
	_season_living_snap = living_snap
	_season_extra_ord = 0
	_season_cast_by_key = cast_by_key
	_season_by_sect_built = not lazy_sect_known
	_season_known_built = not lazy_sect_known
	_season_known_frozen = false
	_season_cache_active = true


## Activates lazy ordinal-indexed seasonal NPC lookup caches so sect-mate and known-NPC pools
func set_npc_season_ord_cache(ord_map: Dictionary, ord_next: int, met_att_recs: Array) -> void:
	_season_by_sect = {}
	_season_sect_lazy = {}
	_season_ord_map = ord_map
	_season_ord_next = ord_next
	_season_met_att_recs = met_att_recs
	_season_known = []
	_season_known_ords = []
	_season_known_set = {}
	_season_living_snap = []
	_season_extra_ord = 0
	_season_cast_by_key = {}
	_season_by_sect_built = false
	_season_known_built = false
	_season_known_frozen = false
	_season_cache_active = true


func _sort_recs_by_ord(recs: Array) -> Array:
	var n: int = recs.size()
	if n <= 1:
		return recs
	var packed := PackedInt64Array()
	packed.resize(n)
	for i in n:
		var p: Dictionary = recs[i]
		var pid: String = str(p["id"])
		var ov: Variant = _season_ord_map.get(pid)
		var oi: int
		if ov == null:
			oi = _season_ord_next
			_season_ord_next += 1
			_season_ord_map[pid] = oi
		else:
			oi = int(ov)
		packed[i] = (oi << 24) | i
	packed.sort()
	var out: Array = []
	out.resize(n)
	for i in n:
		out[i] = recs[packed[i] & 0xFFFFFF]
	return out


func _season_sect_members(sect_id: String) -> Array:
	if _season_by_sect_built:
		var hit_e: Variant = _season_by_sect.get(sect_id)
		return hit_e as Array if hit_e is Array else []
	var hit_l: Variant = _season_sect_lazy.get(sect_id)
	if hit_l is Array:
		return hit_l as Array
	if _db != null and _db.is_inheritance_index_ready() and not _season_ord_map.is_empty():
		var raw: Array = []
		var packed := PackedInt64Array()
		var ord_m: Dictionary = _season_ord_map
		var bucket_v: Variant = _db.inheritance_by_sect_view().get(sect_id)
		if bucket_v is Array:
			var barr: Array = bucket_v as Array
			var bn: int = barr.size()
			raw.resize(bn)
			packed.resize(bn)
			var cnt: int = 0
			for i in bn:
				var p: Dictionary = barr[i]
				if p["alive"] and not p.get("is_beast", false) and p.get("sect_id") == sect_id:
					var pid: Variant = p["id"]
					var ov: Variant = ord_m.get(pid)
					var oi: int
					if ov == null:
						oi = _season_ord_next
						_season_ord_next += 1
						ord_m[pid] = oi
					else:
						oi = int(ov)
					raw[cnt] = p
					packed[cnt] = (oi << 24) | cnt
					cnt += 1
			if cnt != bn:
				raw.resize(cnt)
				packed.resize(cnt)
		var pl_id: String = _db.player_id()
		if pl_id != "":
			var pl: Dictionary = _db.peek_record("people", pl_id)
			if (
				not pl.is_empty()
				and pl.get("alive", false)
				and not pl.get("is_beast", false)
				and pl.get("sect_id") == sect_id
			):
				var ov_p: Variant = ord_m.get(pl_id)
				var oi_p: int
				if ov_p == null:
					oi_p = _season_ord_next
					_season_ord_next += 1
					ord_m[pl_id] = oi_p
				else:
					oi_p = int(ov_p)
				var idx_p: int = raw.size()
				raw.append(pl)
				packed.append((oi_p << 24) | idx_p)
		var rn: int = raw.size()
		var sorted: Array
		if rn <= 1:
			sorted = raw
		else:
			packed.sort()
			sorted = []
			sorted.resize(rn)
			for i in rn:
				sorted[i] = raw[packed[i] & 0xFFFFFF]
		_season_sect_lazy[sect_id] = sorted
		return sorted
	_ensure_season_by_sect()
	var hit_f: Variant = _season_by_sect.get(sect_id)
	return hit_f as Array if hit_f is Array else []


## True once [member _season_known] has been read (frozen) during the active NPC season pass.
func is_season_known_frozen() -> bool:
	return _season_known_frozen


## Keeps prebuilt [member _season_known] bit-identical with lazy scan order if an NPC gains its first
func note_season_event_people(person_ids: Array) -> void:
	if not _season_cache_active or not _season_known_built or _season_known_frozen or _db == null:
		return
	for raw_pid in person_ids:
		var pid: String = str(raw_pid)
		if pid == "":
			continue
		var prec: Dictionary = _db.peek_record("people", pid)
		if prec.is_empty() or not bool(prec.get("alive", false)) or bool(prec.get("is_beast", false)):
			continue
		if _season_known.find(prec) >= 0:
			continue
		var ord_i: int = _season_living_snap.find(prec) if not _season_living_snap.is_empty() else -1
		if ord_i < 0:
			ord_i = _season_living_snap.size() + _season_extra_ord
			_season_extra_ord += 1
		var n_k: int = _season_known_ords.size()
		if n_k == 0 or ord_i >= int(_season_known_ords[n_k - 1]):
			_season_known.append(prec)
			_season_known_ords.append(ord_i)
		else:
			var lo: int = 0
			var hi: int = n_k
			while lo < hi:
				var mid: int = (lo + hi) >> 1
				if int(_season_known_ords[mid]) < ord_i:
					lo = mid + 1
				else:
					hi = mid
			_season_known.insert(lo, prec)
			_season_known_ords.insert(lo, ord_i)


func _ensure_season_by_sect() -> void:
	if _season_by_sect_built:
		return
	_season_by_sect = {}
	if _db != null:
		for p in _db.living_raw():
			if not bool(p.get("alive", false)) or bool(p.get("is_beast", false)):
				continue
			var sid: String = str(p.get("sect_id", ""))
			if sid != "":
				var slist: Variant = _season_by_sect.get(sid)
				if slist == null:
					_season_by_sect[sid] = [p]
				else:
					(slist as Array).append(p)
	_season_by_sect_built = true


func _ensure_season_known() -> void:
	if _season_known_built:
		return
	_season_known = []
	if _db != null:
		if not _season_ord_map.is_empty() and _db.is_living_index_ready():
			_sync_known_event_cache()
			if _season_met_att_recs.is_empty():
				_season_known = _kn_ev_recs
			else:
				var extra: Array = []
				var seen_ex := {}
				for p_v in _season_met_att_recs:
					var p: Dictionary = p_v as Dictionary
					if p.get("alive", false) and not p.get("is_beast", false):
						var pid: String = str(p["id"])
						if not _kn_ev_set.has(pid) and not seen_ex.has(pid):
							seen_ex[pid] = true
							extra.append(p)
				if extra.is_empty():
					_season_known = _kn_ev_recs
				else:
					var merged: Array = _kn_ev_recs.duplicate()
					merged.append_array(extra)
					_season_known = _sort_recs_by_ord(merged)
		else:
			for p in _db.living_raw():
				if not bool(p.get("alive", false)) or bool(p.get("is_beast", false)):
					continue
				var pid: String = str(p.id)
				if bool(p.get("met_player", false)) or int(p.get("attitude", 0)) != 0 or _db.has_events(pid):
					_season_known.append(p)
	_season_known_built = true


func _sync_known_event_cache() -> void:
	var db_id: int = _db.get_instance_id()
	var ev_tbl: Dictionary = _db.table_view("events")
	var cur_ev_total: int = ev_tbl.size()
	var cur_next_id: int = _db.next_id_of("events")
	var cur_diff: int = cur_next_id - cur_ev_total
	var ev_idx: Dictionary = _db.event_index_view()
	var cur_idx_size: int = ev_idx.size()
	var living_d: Dictionary = _db.living_table_view()
	if (
		_kn_cache_db_id != db_id
		or not is_same(_kn_cache_ev_tbl_ref, ev_tbl)
		or cur_diff != _kn_cache_ev_diff
		or cur_idx_size < _kn_cache_ev_idx_size
		or cur_idx_size <= 128
		or _kn_cache_ev_idx_size < 0
	):
		_kn_cache_db_id = db_id
		_kn_cache_ev_tbl_ref = ev_tbl
		_kn_cache_ev_diff = cur_diff
		_kn_cache_ev_idx_size = cur_idx_size
		var raw: Array = []
		var packed := PackedInt64Array()
		var kset := {}
		var ord_m: Dictionary = _season_ord_map
		for k in ev_idx:
			var p_v: Variant = living_d.get(k)
			if p_v == null:
				continue
			var p: Dictionary = p_v as Dictionary
			if not p["alive"] or p.get("is_beast"):
				continue
			var eb: Variant = ev_idx[k]
			if eb is Array and not (eb as Array).is_empty():
				kset[k] = true
				var ov: Variant = ord_m.get(k)
				var oi: int
				if ov == null:
					oi = _season_ord_next
					_season_ord_next += 1
					ord_m[k] = oi
				else:
					oi = int(ov)
				packed.append((oi << 24) | raw.size())
				raw.append(p)
		var n_s: int = raw.size()
		var sorted: Array = []
		var ords := PackedInt32Array()
		if n_s > 0:
			packed.sort()
			sorted.resize(n_s)
			ords.resize(n_s)
			for i in n_s:
				var pk: int = packed[i]
				sorted[i] = raw[pk & 0xFFFFFF]
				ords[i] = pk >> 24
		_kn_ev_recs = sorted
		_kn_ev_ords = ords
		_kn_ev_set = kset
		return
	# Incremental path: compact dead entries from _kn_ev_recs, then insert only newly added ev_idx tail keys.
	var recs: Array = _kn_ev_recs
	var ords: PackedInt32Array = _kn_ev_ords
	var kset: Dictionary = _kn_ev_set
	var w: int = 0
	var n_r: int = recs.size()
	for i in n_r:
		var p: Dictionary = recs[i]
		if p["alive"]:
			if w != i:
				recs[w] = p
				ords[w] = ords[i]
			w += 1
		else:
			kset.erase(p["id"])
	if w != n_r:
		recs.resize(w)
		ords.resize(w)
	if cur_idx_size > _kn_cache_ev_idx_size:
		var ev_keys: Array = ev_idx.keys()
		var ord_m: Dictionary = _season_ord_map
		for i in range(_kn_cache_ev_idx_size, cur_idx_size):
			var k: Variant = ev_keys[i]
			if kset.has(k):
				continue
			var p_v: Variant = living_d.get(k)
			if p_v == null:
				continue
			var p: Dictionary = p_v as Dictionary
			if not p.get("alive", false) or p.get("is_beast", false):
				continue
			var eb: Variant = ev_idx[k]
			if not (eb is Array) or (eb as Array).is_empty():
				continue
			kset[k] = true
			var ov: Variant = ord_m.get(k)
			var oi: int
			if ov == null:
				oi = _season_ord_next
				_season_ord_next += 1
				ord_m[k] = oi
			else:
				oi = int(ov)
			var cur_n: int = recs.size()
			if cur_n == 0 or oi > ords[cur_n - 1]:
				recs.append(p)
				ords.append(oi)
			else:
				var lo: int = 0
				var hi: int = cur_n
				while lo < hi:
					var mid: int = (lo + hi) >> 1
					if ords[mid] < oi:
						lo = mid + 1
					else:
						hi = mid
				recs.insert(lo, p)
				ords.insert(lo, oi)
		_kn_cache_ev_idx_size = cur_idx_size
		_kn_ev_ords = ords


## Clears the seasonal NPC lookup cache at the end of run_npc_season.
func end_npc_season_cache() -> void:
	_season_cache_active = false
	_season_by_sect_built = false
	_season_known_built = false
	_season_known_frozen = false
	_season_by_sect = {}
	_season_sect_lazy = {}
	_season_ord_map = {}
	_season_ord_next = 0
	_season_met_att_recs = []
	_season_known = []
	_season_known_ords = []
	_season_known_set = {}
	_season_living_snap = []
	_season_extra_ord = 0
	_season_cast_by_key = {}


## Returns all templates combined across [code]events_templates.json[/code], [code]events_hooks.json[/code], and [code]events_stories.json[/code].
func all_templates() -> Array:
	var out: Array = []
	out.append_array(Array(_gd.event_templates().get("templates", [])))
	var hooks_doc: Dictionary = _gd.file("events_hooks")
	if not hooks_doc.is_empty():
		out.append_array(Array(hooks_doc.get("templates", [])))
	var stories_doc: Dictionary = _gd.file("events_stories")
	if not stories_doc.is_empty():
		out.append_array(Array(stories_doc.get("events", [])))
	return out


func _ensure_template_by_id() -> void:
	var t_arr: Array = Array(_gd.event_templates().get("templates", []))
	var h_arr: Array = Array(_gd.file("events_hooks").get("templates", []))
	var s_arr: Array = Array(_gd.file("events_stories").get("events", []))
	if (
		_template_by_id_built
		and is_same(_tpl_id_t_ref, t_arr)
		and _tpl_id_t_size == t_arr.size()
		and is_same(_tpl_id_h_ref, h_arr)
		and _tpl_id_h_size == h_arr.size()
		and is_same(_tpl_id_s_ref, s_arr)
		and _tpl_id_s_size == s_arr.size()
	):
		return
	_template_by_id = {}
	_template_domain_by_id = {}
	for pair in [
		["events_templates", t_arr],
		["events_hooks", h_arr],
		["events_stories", s_arr],
	]:
		var dom: String = str(pair[0])
		for t in pair[1] as Array:
			if t is Dictionary:
				var tid: String = str((t as Dictionary).get("id", ""))
				if tid != "" and not _template_by_id.has(tid):
					_template_by_id[tid] = t
					_template_domain_by_id[tid] = dom
	_tpl_id_t_ref = t_arr
	_tpl_id_t_size = t_arr.size()
	_tpl_id_h_ref = h_arr
	_tpl_id_h_size = h_arr.size()
	_tpl_id_s_ref = s_arr
	_tpl_id_s_size = s_arr.size()
	_template_by_id_built = true


## Finds one template or story event record by [param template_id] across all three event files, or {}.
func get_template(template_id: String) -> Dictionary:
	if template_id == "":
		return {}
	_ensure_template_by_id()
	var hit: Variant = _template_by_id.get(template_id)
	return hit as Dictionary if hit is Dictionary else {}


## Returns the Tier-2 L10n overlay domain name ([code]"events_templates"[/code], [code]"events_hooks"[/code],
## or [code]"events_stories"[/code]) owning [param template_id], or [code]""[/code] when unknown.
func get_template_domain(template_id: String) -> String:
	if template_id == "":
		return ""
	_ensure_template_by_id()
	return str(_template_domain_by_id.get(template_id, ""))


## Returns the hook registry config entry for [param hook_id] from [code]events_hooks.json[/code], or {}.
func hook_config(hook_id: String) -> Dictionary:
	var hooks_doc: Dictionary = _gd.file("events_hooks")
	return Dictionary(Dictionary(hooks_doc.get("hooks", {})).get(hook_id, {}))


## Returns all authored story definitions from [code]events_stories.json[/code].
func all_stories() -> Array:
	var stories_doc: Dictionary = _gd.file("events_stories")
	return Array(stories_doc.get("stories", []))


## Finds one story definition by [param story_id] from [code]events_stories.json[/code], or {}.
func get_story(story_id: String) -> Dictionary:
	if story_id == "":
		return {}
	var s_arr: Array = all_stories()
	if not _story_by_id_built or not is_same(_story_arr_ref, s_arr) or _story_arr_size != s_arr.size():
		_story_by_id = {}
		for st in s_arr:
			if st is Dictionary:
				var sid: String = str((st as Dictionary).get("id", ""))
				if sid != "" and not _story_by_id.has(sid):
					_story_by_id[sid] = st
		_story_arr_ref = s_arr
		_story_arr_size = s_arr.size()
		_story_by_id_built = true
	var hit: Variant = _story_by_id.get(story_id)
	return hit as Dictionary if hit is Dictionary else {}


## Returns all [code]kind == "pulse"[/code] templates (excluding hooks, follow-up-only, and story events).
func pulse_templates(include_hooks_file: bool = true) -> Array:
	var out: Array = []
	for t in Array(_gd.event_templates().get("templates", [])):
		if t is Dictionary and _is_pulse_record(t as Dictionary):
			out.append(t)
	if include_hooks_file:
		var hooks_doc: Dictionary = _gd.file("events_hooks")
		for t in Array(hooks_doc.get("templates", [])):
			if t is Dictionary and _is_pulse_record(t as Dictionary):
				out.append(t)
	return out


## Returns all event records registered under [param hook_id].
func hook_templates(hook_id: String, include_templates_file: bool = true) -> Array:
	var out: Array = []
	var hooks_doc: Dictionary = _gd.file("events_hooks")
	for t in Array(hooks_doc.get("templates", [])):
		if t is Dictionary and str((t as Dictionary).get("hook", "")) == hook_id:
			out.append(t)
	if include_templates_file:
		for t in Array(_gd.event_templates().get("templates", [])):
			if t is Dictionary and str((t as Dictionary).get("hook", "")) == hook_id:
				out.append(t)
	return out


## Returns all NPC-capable pulse templates ([code]npc_capable == true[/code], [code]kind == "pulse"[/code]).
func npc_capable_templates() -> Array:
	var t_arr: Array = Array(_gd.event_templates().get("templates", []))
	var h_arr: Array = Array(_gd.file("events_hooks").get("templates", []))
	if (
		_npc_capable_built
		and is_same(_npc_tpl_arr_ref, t_arr)
		and _npc_tpl_arr_size == t_arr.size()
		and is_same(_npc_hook_arr_ref, h_arr)
		and _npc_hook_arr_size == h_arr.size()
	):
		return _npc_capable_cache
	var out: Array = []
	for t in pulse_templates(true):
		if bool(t.get("npc_capable", false)) or (typeof(t.get("npc")) == TYPE_BOOL and bool(t.get("npc"))):
			out.append(t)
	_npc_capable_cache = out
	_npc_bucket_cache = {}
	_npc_bucket_meta_cache = {}
	_npc_fill_meta_cache = {}
	_npc_tpl_arr_ref = t_arr
	_npc_tpl_arr_size = t_arr.size()
	_npc_hook_arr_ref = h_arr
	_npc_hook_arr_size = h_arr.size()
	_npc_capable_built = true
	return _npc_capable_cache


## Pre-compiled NPC-capable bucket metadata for fast zero-allocation seasonal evaluation.
func npc_capable_bucket_meta(
	pkind: String, ptype: String, has_sect: bool, realm_idx: int, skip_pool_check: bool = false
) -> Dictionary:
	if not skip_pool_check:
		var pool: Array = npc_capable_templates()
		if pool.is_empty():
			return {"items": pool, "has_co_duyen": false, "needs_env": false}
	var key: String = pkind + "|" + ptype + "|" + ("1" if has_sect else "0") + "|" + str(realm_idx)
	var hit: Variant = _npc_bucket_meta_cache.get(key)
	if hit is Dictionary:
		return hit as Dictionary
	if _min_choices_cached < 0:
		var b_cfg: Dictionary = _gd.budgets()
		_min_choices_cached = int(b_cfg.get("min_choices", 2))
		_default_cd_cached = int(Dictionary(b_cfg.get("pacing", {})).get("default_cooldown_seasons", 8))
	var bucket: Array = npc_capable_bucket(pkind, ptype, has_sect, realm_idx)
	var out: Array = []
	out.resize(bucket.size())
	var any_cd: bool = false
	var any_env: bool = false
	for bi in bucket.size():
		var t: Dictionary = bucket[bi] as Dictionary
		var tid: String = str(t.get("id", ""))
		var once_world: bool = bool(t.get("once_per_world", false))
		var once_life: bool = bool(t.get("once_per_life", false)) or bool(t.get("once", false))
		var cd: int = int(t.get("cooldown_seasons", _default_cd_cached))
		var req_tm: float = float(t.get("requires_tam_ma", 0.0)) if t.has("requires_tam_ma") else -1.0
		var cond_kind: int = 0
		var cond_want: bool = true
		var cond_d: Dictionary = {}
		if t.has("conditions"):
			var cv: Variant = t["conditions"]
			if cv is Dictionary and not (cv as Dictionary).is_empty():
				var c: Dictionary = cv as Dictionary
				var ct: String = str(c.get("type", ""))
				if ct == "has_sect" or ct == "realm_min" or ct == "realm_max":
					var cs: String = str(c.get("scope", "root"))
					if cs == "root" or cs == "player":
						cond_kind = 0  # already guaranteed true by npc_capable_bucket
					else:
						cond_kind = 3
						cond_d = c
				elif ct == "has_want":
					var cs_w: String = str(c.get("scope", "root"))
					if cs_w == "root" or cs_w == "player":
						cond_kind = 1
						cond_want = bool(c.get("value", true))
					else:
						cond_kind = 3
						cond_d = c
				elif ct == "has_secret":
					var cs_s: String = str(c.get("scope", "other"))
					if cs_s == "root" or cs_s == "player":
						cond_kind = 2
						cond_want = bool(c.get("value", true))
					else:
						cond_kind = 3
						cond_d = c
				else:
					cond_kind = 3
					cond_d = c
		var w_base: float = float(t.get("weight", 1.0))
		var has_wmods: bool = false
		if t.has("weight_mods"):
			var wmv: Variant = t["weight_mods"]
			has_wmods = wmv is Array and not (wmv as Array).is_empty()
		var is_co_duyen: bool = false
		if t.has("tags"):
			var tv: Variant = t["tags"]
			if (
				tv is Array
				and (tv as Array).has("co_duyen")
				and str(t.get("kind", "pulse")) == "pulse"
				and str(t.get("hook", "")) == ""
			):
				is_co_duyen = true
				any_cd = true
		var has_show_cond: bool = false
		for ch_v in Array(t.get("choices", [])):
			if ch_v is Dictionary and (ch_v as Dictionary).has("show_conditions"):
				var sc_v: Variant = (ch_v as Dictionary)["show_conditions"]
				if sc_v is Dictionary and not (sc_v as Dictionary).is_empty():
					has_show_cond = true
					break
		if cond_kind == 3 or has_wmods or is_co_duyen or has_show_cond:
			any_env = true
		var spec: Dictionary = {}
		var raw_scopes: Variant = t.get("scopes", null)
		if raw_scopes is Dictionary and (raw_scopes as Dictionary).get("other") is Dictionary:
			spec = (raw_scopes as Dictionary).other as Dictionary
		elif t.get("npc") is Dictionary:
			spec = t.npc as Dictionary
		var mode_s: String = str(spec.get("mode", "none")) if not spec.is_empty() else "none"
		out[bi] = {
			"rec": t,
			"id": tid,
			"once_world": once_world,
			"once_life": once_life,
			"cd": cd,
			"req_tam_ma": req_tm,
			"cond_kind": cond_kind,
			"cond_want": cond_want,
			"cond": cond_d,
			"w_base": w_base,
			"has_wmods": has_wmods,
			"is_co_duyen": is_co_duyen,
			"has_show_cond": has_show_cond,
			"npc_spec": spec,
			"npc_none": mode_s == "none" or mode_s == "",
		}
	var pack := {"items": out, "has_co_duyen": any_cd, "needs_env": any_env}
	_npc_bucket_meta_cache[key] = pack
	return pack


## Pre-bucketed NPC-capable pulse templates matching ([param pkind], [param ptype], [param has_sect], [param realm_idx]),
func npc_capable_bucket(pkind: String, ptype: String, has_sect: bool, realm_idx: int) -> Array:
	var pool: Array = npc_capable_templates()
	if pool.is_empty():
		return pool
	var key: String = "%s|%s|%d|%d" % [pkind, ptype, 1 if has_sect else 0, realm_idx]
	var hit: Variant = _npc_bucket_cache.get(key)
	if hit is Array:
		return hit as Array
	var out: Array = []
	for raw_t in pool:
		var t: Dictionary = raw_t as Dictionary
		if t.has("place_kinds") and t.place_kinds is Array and not (t.place_kinds as Array).is_empty():
			var pks: Array = t.place_kinds as Array
			if not (pks.has("any") or pks.has(pkind) or (ptype != "" and pks.has(ptype))):
				continue
		elif t.has("place_types") and t.place_types is Array and not (t.place_types as Array).is_empty():
			var pts: Array = t.place_types as Array
			if not (pts.has("any") or pts.has(ptype) or pts.has(pkind)):
				continue
		if bool(t.get("requires_sect", false)) and not has_sect:
			continue
		if int(t.get("requires_realm_min", 0)) > realm_idx:
			continue
		if (
			bool(t.get("requires_edge", false))
			or bool(t.get("requires_bottleneck", false))
			or bool(t.get("requires_past_ties", false))
		):
			continue
		if t.has("conditions") and t.conditions is Dictionary:
			var c: Dictionary = t.conditions as Dictionary
			var ctype: String = str(c.get("type", ""))
			var cscope: String = str(c.get("scope", "root"))
			if cscope == "root" or cscope == "player":
				if ctype == "has_sect" and has_sect != bool(c.get("value", true)):
					continue
				elif ctype == "realm_min" and realm_idx < _EventConditions._realm_idx(_gd, c.get("value", 0)):
					continue
				elif ctype == "realm_max" and realm_idx > _EventConditions._realm_idx(_gd, c.get("value", 99)):
					continue
		out.append(t)
	_npc_bucket_cache[key] = out
	return out


## Zero-copy read-only [EventConditions] environment for off-screen NPC evaluation (avoids [code]duplicate()[/code]).
func env_from_npc(
	npc_rec: Dictionary,
	place_rec: Dictionary,
	sect_rec: Dictionary,
	year: int,
	season: int,
	now_season: int,
	co_duyen_pct: float,
	other: Dictionary = {}
) -> Dictionary:
	var biome_v: String = str(place_rec.get("biome", ""))
	if biome_v == "" and place_rec.has("qi") and place_rec.qi is Dictionary:
		biome_v = str((place_rec.qi as Dictionary).get("part_biome", ""))
	return {
		"root": npc_rec,
		"other": other,
		"place": place_rec,
		"sect": sect_rec,
		"story": {},
		"now_season": now_season,
		"year": year,
		"season": season,
		"npc_mode": true,
		"edge": false,
		"co_duyen_left": 0,
		"co_duyen_pct": co_duyen_pct,
		"biome": biome_v,
		"travel_mode": "",
		"extra":
		{
			"at_bottleneck": false,
			"talisman_used": bool(npc_rec.get("talisman_used", false)),
			"has_insight": bool(npc_rec.get("has_insight", false))
		},
	}


## Fast eligibility + effective weight check for a template already filtered by [method npc_capable_bucket].
func eligible_weight_npc(t: Dictionary, env: Dictionary, npc_rec: Dictionary) -> float:
	if t.has("requires_tam_ma") and float(t["requires_tam_ma"]) > float(npc_rec.get("tam_ma", 0.0)):
		return 0.0
	if t.has("conditions"):
		var cond_v: Variant = t["conditions"]
		if cond_v is Dictionary and not (cond_v as Dictionary).is_empty():
			if not _EventConditions.evaluate(cond_v as Dictionary, env, _gd, _db):
				return 0.0
	var w: float = _EventConditions.effective_weight(t, env, _gd, _db)
	if w <= 0.0:
		return 0.0
	if _is_pulse_record(t):
		w *= realm_relevance_mult(template_realm_min(t, _gd), int(npc_rec.get("realm_index", 0)))
	return w if w > 0.0 else 0.0


## Extracts the effective minimum realm index gated by template [param t] across both legacy
## [code]requires_realm_min[/code] and [code]conditions[/code] ([code]realm_min[/code] / [code]all[/code]).
static func template_realm_min(t: Dictionary, gd: GameData = null) -> int:
	var best: int = int(t.get("requires_realm_min", 0))
	var cond_v: Variant = t.get("conditions", null)
	if cond_v is Dictionary:
		best = maxi(best, _cond_realm_min(cond_v as Dictionary, gd))
	return best


static func _cond_realm_min(c: Dictionary, gd: GameData) -> int:
	if c.is_empty():
		return 0
	var ctype: String = str(c.get("type", ""))
	if ctype == "realm_min":
		var scope_s: String = str(c.get("scope", "root"))
		if scope_s == "root" or scope_s == "player":
			return _EventConditions._realm_idx(gd, c.get("value", 0))
		return 0
	if ctype == "all":
		var best: int = 0
		for item in Array(c.get("items", c.get("conditions", []))):
			if item is Dictionary:
				best = maxi(best, _cond_realm_min(item as Dictionary, gd))
		return best
	return 0


## Realm-relevance pulse weight multiplier (FP-60): keeps high-realm cultivators (Kết Đan,
## Nguyên Anh, Hóa Thần) strongly preferring realm-appropriate pulses instead of rolling
## Luyện Khí starter pulses constantly, while keeping lower-realm pulses reachable.
static func realm_relevance_mult(req_realm: int, actor_realm: int) -> float:
	if actor_realm <= 0:
		return 1.0
	if actor_realm == 1:
		return 1.4 if req_realm >= 1 else 1.0
	var gap: int = actor_realm - req_realm
	if gap <= 0:
		return 2.5
	if gap == 1:
		return 1.5
	if gap == 2:
		return 0.55
	return 0.25


## Builds an [EventConditions] evaluation environment dictionary from an [EventContext] [param ctx]
func env_from_ctx(
	ctx: Dictionary, other: Dictionary = {}, story: Dictionary = {}, read_only: bool = false
) -> Dictionary:
	var pid: String = str(Dictionary(ctx.get("player", {})).get("id", ""))
	var root_rec: Dictionary = _db.peek_record("people", pid) if (_db != null and pid != "") else {}
	var root_merged: Dictionary
	if read_only and not root_rec.is_empty():
		root_merged = root_rec
	else:
		root_merged = root_rec.duplicate()
		var p_ctx: Dictionary = Dictionary(ctx.get("player", {}))
		for k in p_ctx:
			if k == "linh_can":
				var lc_v: Variant = p_ctx[k]
				if lc_v is Dictionary:
					root_merged["linh_can"] = lc_v
				elif lc_v is LinhCan:
					root_merged["linh_can"] = (lc_v as LinhCan).to_dict()
				elif not root_merged.has("linh_can"):
					root_merged["linh_can"] = lc_v
			elif (
				not root_merged.has(k)
				or (
					k
					in [
						"at_bottleneck",
						"age",
						"tam_ma",
						"linh_thach",
						"realm_index",
						"origin",
						"talisman_used",
						"has_insight",
						"needs_breakthrough_herb",
						"ways_unlocked",
						"way_glimpses_used",
						"way_nodes_open",
						"avatar_way_id",
					]
				)
			):
				root_merged[k] = p_ctx[k]
		if ctx.has("ways_unlocked") and ctx["ways_unlocked"] is Array:
			root_merged["ways_unlocked"] = ctx["ways_unlocked"]
		if ctx.has("way_glimpses_used") and ctx["way_glimpses_used"] is Dictionary:
			root_merged["way_glimpses_used"] = ctx["way_glimpses_used"]
		if ctx.has("way_nodes_open") and ctx["way_nodes_open"] is Dictionary:
			root_merged["way_nodes_open"] = ctx["way_nodes_open"]
		if ctx.has("avatar_way_id") and ctx["avatar_way_id"] is String:
			root_merged["avatar_way_id"] = ctx["avatar_way_id"]
		if ctx.has("linh_can"):
			var ctx_lc: Variant = ctx["linh_can"]
			if ctx_lc is Dictionary:
				root_merged["linh_can"] = ctx_lc
			elif ctx_lc is LinhCan:
				root_merged["linh_can"] = (ctx_lc as LinhCan).to_dict()
	var place_id: String = str(Dictionary(ctx.get("place", {})).get("id", ""))
	var place_rec: Dictionary = _db.get_record("places", place_id) if (_db != null and place_id != "") else {}
	var place_merged: Dictionary
	if read_only and not place_rec.is_empty():
		place_merged = place_rec
	else:
		place_merged = place_rec.duplicate()
		for k in Dictionary(ctx.get("place", {})):
			if not place_merged.has(k):
				place_merged[k] = ctx.place[k]
	var sect_id: String = str(Dictionary(ctx.get("sect", {})).get("id", root_merged.get("sect_id", "")))
	var sect_rec: Dictionary = _db.get_record("sects", sect_id) if (_db != null and sect_id != "") else {}
	var spy: int = int(_gd.cultivation_rules().get("seasons_per_year", 4)) if _gd != null else 4
	var year: int = int(ctx.get("year", 0))
	var season: int = int(ctx.get("season", 0))
	var now_season: int = int(ctx.get("now_season", year * spy + season))
	return {
		"root": root_merged,
		"other": other,
		"place": place_merged,
		"sect": sect_rec,
		"story": story,
		"now_season": now_season,
		"year": year,
		"season": season,
		"edge": bool(ctx.get("edge", false)),
		"co_duyen_left": int(ctx.get("co_duyen_left", 0)),
		"co_duyen_pct": float(ctx.get("co_duyen_pct", 0.0)),
		"biome":
		str(ctx.get("biome", place_merged.get("biome", Dictionary(place_merged.get("qi", {})).get("part_biome", "")))),
		"travel_mode": str(ctx.get("travel_mode", "")),
		"extra":
		(
			Dictionary(ctx.get("extra", {}))
			. merged(
				{
					"at_bottleneck": bool(Dictionary(ctx.get("player", {})).get("at_bottleneck", false)),
					"talisman_used":
					bool(
						Dictionary(ctx.get("player", {})).get("talisman_used", root_merged.get("talisman_used", false))
					),
					"has_insight":
					bool(Dictionary(ctx.get("player", {})).get("has_insight", root_merged.get("has_insight", false))),
				},
				false
			)
		),
	}


## Returns an evaluation env for [param raw_ev] with [code]other[/code] bound to
## [code]raw_ev.npc.id_resolved[/code] when present (avoiding an empty [code]other[/code] that
## would mis-evaluate [code]other[/code]-scoped show_conditions or compound-hint ticks in normalize).
func env_for_filled(ctx: Dictionary, raw_ev: Dictionary, base_env: Dictionary = {}) -> Dictionary:
	var npc_v: Variant = raw_ev.get("npc")
	var nid: String = str((npc_v as Dictionary).get("id_resolved", "")) if npc_v is Dictionary else ""
	if nid != "" and _db != null:
		if not base_env.is_empty():
			var cur: Dictionary = Dictionary(base_env.get("other", {}))
			if str(cur.get("id", "")) == nid:
				return base_env
		var rec: Dictionary = _db.peek_record("people", nid)
		if not rec.is_empty():
			return env_from_ctx(ctx, rec)
	return base_env if not base_env.is_empty() else env_from_ctx(ctx)


## Pulse templates eligible in this context (excludes hooked, follow-up-only, and story templates).
func eligible(ctx: Dictionary) -> Array:
	var env: Dictionary = env_from_ctx(ctx)
	var ptype: String = str(Dictionary(ctx.get("place", {})).get("type", ""))
	var pkind: String = _EventConditions.place_kind_of(env.place, _gd)
	var pool: Array = pulse_templates(true)
	return pool.filter(func(t): return is_template_eligible(t, ctx, env, ptype, pkind))


## True when a single choice dictionary [param ch] contains a Dao Companion oath effect
## ([code]pin_dao_lu[/code], [code]add_dao_lu[/code], or [code]tie_add[/code] with [code]kind == "dao_lu"[/code]).
static func choice_offers_dao_lu(ch: Dictionary) -> bool:
	if ch.is_empty():
		return false
	for fx_v in Array(ch.get("always", [])):
		if _effect_offers_dao_lu(fx_v):
			return true
	for blk in ["success", "failure"]:
		var b_v: Variant = ch.get(blk, null)
		if b_v is Dictionary:
			for fx_v in Array((b_v as Dictionary).get("effects", [])):
				if _effect_offers_dao_lu(fx_v):
					return true
	return false


static func _effect_offers_dao_lu(fx_v: Variant) -> bool:
	if not (fx_v is Dictionary):
		return false
	var fx: Dictionary = fx_v as Dictionary
	var ftype: String = str(fx.get("type", "")).strip_edges()
	if ftype == "pin_dao_lu" or ftype == "add_dao_lu":
		return true
	if ftype == "tie_add" and str(fx.get("kind", "")).strip_edges() == "dao_lu":
		return true
	return false


## True when template or normalized event [param t] proposes a Dao Companion oath
## (via [code]requires_dao_lu_eligible[/code], a [code]"dao_lu"[/code] tag, or any choice carrying a Dao Companion oath effect).
static func template_offers_dao_lu(t: Dictionary) -> bool:
	if t.is_empty():
		return false
	if bool(t.get("requires_dao_lu_eligible", false)):
		return true
	for tag_field in ["tags", "ground_tags"]:
		var tv: Variant = t.get(tag_field, null)
		if tv is Array and (tv as Array).has("dao_lu"):
			return true
	for ch_v in Array(t.get("choices", [])):
		if ch_v is Dictionary and choice_offers_dao_lu(ch_v as Dictionary):
			return true
	return false


## Evaluates whether [param actor] and [param target_rec] are eligible for a Dao Companion oath
## template [param t] via [method InteractionRules.is_romance_eligible].
## Generic hooks/pulses/follow-ups (and any template with [code]requires_dao_lu_eligible: true[/code])
## require full eligibility (both structural blocks AND attainable gates: close attitude, realm parity,
## sect-restricted attitude). Authored adult-only story stages ([code]kind == "story"[/code] or explicit
## [code]dao_lu_skip_attainable: true[/code]) may skip attainable gates, but NEVER bypass structural
## 18+/kin/su_do/monogamy/vow/elderly/closed-rank checks.
func is_dao_lu_eligible_for_template(t: Dictionary, actor: Variant, target_rec: Dictionary) -> bool:
	if target_rec.is_empty() or not bool(target_rec.get("alive", false)):
		return false
	var elig: Dictionary = InteractionRules.is_romance_eligible(_gd, _db, actor, target_rec, "dao_lu")
	var authored_story_exception: bool = (
		(str(t.get("kind", "")) == "story" or bool(t.get("dao_lu_skip_attainable", false)))
		and not bool(t.get("requires_dao_lu_eligible", false))
	)
	if authored_story_exception:
		if not bool(elig.get("structural_block", false)):
			return true
		# Idempotent case for an authored story finale whose partners already took the oath with each other.
		if bool(elig.get("are_spouses", false)):
			var scodes: Array = Array(elig.get("structural_codes", []))
			if scodes.size() == 1 and str(scodes[0]) == "married":
				return true
		return false
	return bool(elig.get("eligible", false))


func _actor_passes_dao_lu_preflight(t: Dictionary, actor: Variant) -> bool:
	var dummy_target := {
		"id": "__dao_lu_preflight__",
		"alive": true,
		"age": InteractionRules.ROMANCE_MIN_AGE,
		"realm_index": 0,
		"marital_status": "single",
		"romance_open": true,
		"attitude": 100,
	}
	var elig: Dictionary = InteractionRules.is_romance_eligible(_gd, _db, actor, dummy_target, "dao_lu")
	var scodes: Array = Array(elig.get("structural_codes", []))
	if scodes.has("underage") or scodes.has("celibate_strict") or scodes.has("celibate_elders"):
		return false
	var authored_story_exception: bool = (
		(str(t.get("kind", "")) == "story" or bool(t.get("dao_lu_skip_attainable", false)))
		and not bool(t.get("requires_dao_lu_eligible", false))
	)
	if not authored_story_exception and scodes.has("married"):
		return false
	return true


## Checks whether one template record [param t] passes place, legacy requirement, condition AST,
func is_template_eligible(
	t: Dictionary, ctx: Dictionary, env: Dictionary, ptype: String = "", pkind: String = ""
) -> bool:
	return eligible_weight(t, ctx, env, ptype, pkind) > 0.0


## Returns the positive effective weight of [param t] if eligible, or 0.0 when ineligible.
func eligible_weight(t: Dictionary, ctx: Dictionary, env: Dictionary, ptype: String = "", pkind: String = "") -> float:
	var pk_now: String = pkind if pkind != "" else _EventConditions.place_kind_of(Dictionary(env.get("place", {})), _gd)
	var pt_now: String = ptype if ptype != "" else str(Dictionary(ctx.get("place", {})).get("type", ""))
	if t.has("place_kinds") and t.place_kinds is Array and not (t.place_kinds as Array).is_empty():
		var pks: Array = t.place_kinds as Array
		if not (pks.has("any") or pks.has(pk_now) or (pt_now != "" and pks.has(pt_now))):
			return 0.0
	elif t.has("place_types") and t.place_types is Array and not (t.place_types as Array).is_empty():
		var pts: Array = t.place_types as Array
		if not (pts.has("any") or pts.has(pt_now) or pts.has(pk_now)):
			return 0.0
	var sect_id: String = str(
		Dictionary(ctx.get("sect", {})).get("id", Dictionary(env.get("root", {})).get("sect_id", ""))
	)
	if bool(t.get("requires_sect", false)) and sect_id == "":
		return 0.0
	var realm_idx: int = int(
		Dictionary(ctx.get("player", {})).get("realm_index", Dictionary(env.get("root", {})).get("realm_index", 0))
	)
	if int(t.get("requires_realm_min", 0)) > realm_idx:
		return 0.0
	if (
		bool(t.get("requires_edge", false))
		and not (bool(ctx.get("edge", false)) and int(ctx.get("co_duyen_left", 0)) > 0)
	):
		return 0.0
	if (
		bool(t.get("requires_bottleneck", false))
		and not bool(Dictionary(ctx.get("player", {})).get("at_bottleneck", false))
	):
		return 0.0
	if bool(t.get("requires_capped", false)):
		var root_d: Dictionary = Dictionary(env.get("root", {}))
		var pl_d: Dictionary = Dictionary(ctx.get("player", {}))
		var lv_now: int = int(pl_d.get("level", root_d.get("level", 0)))
		var lv_cap: int = int(_gd.ladder().get("level_cap", 110)) if _gd != null else 110
		var pm_d: Dictionary = Dictionary(root_d.get("player_milestones", {}))
		if lv_now < lv_cap and not bool(pm_d.get(CultivationRules.PINNACLE_MILESTONE, false)):
			return 0.0
	if (
		float(t.get("requires_tam_ma", 0))
		> float(Dictionary(ctx.get("player", {})).get("tam_ma", Dictionary(env.get("root", {})).get("tam_ma", 0.0)))
	):
		return 0.0
	if bool(t.get("requires_past_ties", false)):
		if int(ctx.get("recognition_left", 0)) <= 0:
			return 0.0
		if not _has_living_past_tie(ctx):
			return 0.0
	if template_offers_dao_lu(t):
		var root_dl: Dictionary = Dictionary(env.get("root", ctx.get("player", {})))
		var other_dl: Dictionary = Dictionary(env.get("other", {}))
		if other_dl.is_empty():
			var npc_spec_dl: Dictionary = _npc_spec_of(t)
			var npc_mode_dl: String = str(npc_spec_dl.get("mode", ""))
			if npc_mode_dl == "bound":
				return 0.0
			if npc_mode_dl == "cast_key":
				var ck_dl: String = str(npc_spec_dl.get("key", npc_spec_dl.get("cast_key", "")))
				if ck_dl != "":
					other_dl = _lookup_cast_person(ck_dl)
		if not other_dl.is_empty():
			if not is_dao_lu_eligible_for_template(t, root_dl, other_dl):
				return 0.0
		elif not _actor_passes_dao_lu_preflight(t, root_dl):
			return 0.0
	if t.has("conditions") and t.conditions is Dictionary and not (t.conditions as Dictionary).is_empty():
		if not _EventConditions.evaluate(t.conditions as Dictionary, env, _gd, _db):
			return 0.0
	var w: float = _EventConditions.effective_weight(t, env, _gd, _db)
	if w > 0.0 and _is_pulse_record(t):
		w *= realm_relevance_mult(template_realm_min(t, _gd), realm_idx)
	return w if w > 0.0 else 0.0


## Returns authored [code]on_talk[/code] scene templates from [code]events_templates.json[/code]
func eligible_on_talk(ctx: Dictionary, npc: Dictionary) -> Array:
	if npc.is_empty():
		return []
	var cast_key: String = str(npc.get("cast_key", ""))
	var seen: Array = Array(npc.get("seen_scenes", []))
	var flags: Dictionary = InteractionRules.npc_flags(npc)
	var cur_band: String = InteractionRules.attitude_band(_gd, int(npc.get("attitude", 0)))
	var cur_rank: int = InteractionRules.band_rank(cur_band)
	return Array(_gd.event_templates().get("templates", [])).filter(
		func(t):
			if str(t.get("hook", "")) != "on_talk":
				return false
			if bool(t.get("once", false)) and seen.has(str(t.get("id", ""))):
				return false
			var cks: Array = Array(t.get("cast_keys", []))
			if not cks.is_empty() and not cks.has(cast_key):
				return false
			var req_flags: Array = Array(t.get("requires_npc_flags", []))
			for rf in req_flags:
				var rfs: String = str(rf)
				if not flags.has(rfs) or (typeof(flags[rfs]) == TYPE_BOOL and not bool(flags[rfs])):
					return false
			var min_b: String = str(t.get("attitude_band_min", ""))
			if min_b != "" and cur_rank < InteractionRules.band_rank(min_b):
				return false
			if bool(t.get("requires_sect", false)) and str(ctx.sect.id) == "":
				return false
			if int(t.get("requires_realm_min", 0)) > int(ctx.player.get("realm_index", 0)):
				return false
			if template_offers_dao_lu(t) and not is_dao_lu_eligible_for_template(t, ctx.get("player", {}), npc):
				return false
			return true
	)


## Generates an authored [code]on_talk[/code] scene for [param npc] by weight (Event Engine Rule 7),
func generate_on_talk(ctx: Dictionary, npc: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	return generate_for_npc(ctx, npc, rng, "")


## Generates a hooked event bound directly to [param npc] (either forced by [param template_id],
func generate_for_npc(
	ctx: Dictionary, npc: Dictionary, rng: RandomNumberGenerator, template_id: String = ""
) -> Dictionary:
	if npc.is_empty():
		return {}
	var pool: Array = eligible_on_talk(ctx, npc) if template_id == "" else _templates_with_id(template_id)
	if pool.is_empty():
		return {}
	var t: Dictionary = RngUtils.weighted_pick(rng, pool)
	return fill_template(t, ctx, str(npc.get("id", "")), rng)


## Generates a raw event, or {} if no template fits. [param template_id] forces one across all files.
func generate(ctx: Dictionary, rng: RandomNumberGenerator, template_id: String = "") -> Dictionary:
	var env: Dictionary = env_from_ctx(ctx)
	var pool: Array = eligible(ctx)
	if template_id != "":
		pool = _templates_with_id(template_id)
	for _attempt in maxi(6, mini(pool.size(), 16)):
		if pool.is_empty():
			return {}
		var t: Dictionary = _pick_weighted(pool, env, rng)
		var npc_id: String = bind_other_scope(t, ctx, rng, str(ctx.get("bound_npc_id", "")))
		if npc_id == "!":
			if template_id != "":
				npc_id = ""  # forced template lookup (e.g. Dialogue #30 tests binding raw["npc"] afterwards)
			else:
				pool.erase(t)
				continue
		var filled: Dictionary = fill_template(t, ctx, npc_id, rng)
		if filled.is_empty():
			pool.erase(t)
			continue
		return filled
	return {}


## Returns the template's stage-local NPC binding spec ([code]scopes.other[/code] or [code]npc[/code]), or [code]{}[/code].
static func _npc_spec_of(t: Dictionary) -> Dictionary:
	var raw_scopes: Variant = t.get("scopes", {})
	if raw_scopes is Dictionary and (raw_scopes as Dictionary).get("other") is Dictionary:
		return (raw_scopes as Dictionary).other as Dictionary
	if t.get("npc") is Dictionary:
		return t.npc as Dictionary
	return {}


## True when template [param t] declares an explicit non-none stage-local [code]scopes.other[/code] or [code]npc[/code] spec.
func has_explicit_npc_spec(t: Dictionary) -> bool:
	var spec: Dictionary = _npc_spec_of(t)
	if spec.is_empty():
		return false
	var mode: String = str(spec.get("mode", "none"))
	return mode != "" and mode != "none"


## Binds the [code]other[/code] / [code]npc[/code] scope for [param t] in [param ctx].
## When [code]scopes.other[/code] spawns a realm-parity sparring opponent ([code]mode == "new"[/code])
## alongside a named cast master in [code]t.npc[/code] ([code]mode == "cast_key"[/code]),
## preserves the cast master's canonical display name and gender on the projection without mutating
## the real cast record.
func bind_other_scope(t: Dictionary, ctx: Dictionary, rng: RandomNumberGenerator, bound_npc_id: String = "") -> String:
	var spec: Dictionary = _npc_spec_of(t)
	if spec.is_empty():
		spec = {"mode": "none"}
	elif str(spec.get("mode", "")) == "new" and t.get("npc") is Dictionary:
		var npc_spec: Dictionary = t.npc as Dictionary
		if str(npc_spec.get("mode", "")) == "cast_key":
			var ck: String = str(npc_spec.get("key", npc_spec.get("cast_key", "")))
			var cast_rec: Dictionary = _lookup_cast_person(ck)
			if not cast_rec.is_empty():
				var cast_name: String = str(cast_rec.get("name", ""))
				if cast_name != "" and str(spec.get("name", "")) == "":
					spec = spec.duplicate()
					spec["name"] = cast_name
					var cast_gender: String = str(cast_rec.get("gender", ""))
					if cast_gender != "" and str(spec.get("gender", "")) == "":
						spec["gender"] = cast_gender
	var bound_id: String = _bind_npc(spec, ctx, rng, bound_npc_id)
	if bound_id != "" and bound_id != "!" and template_offers_dao_lu(t) and _db != null:
		var cand_rec: Dictionary = _db.peek_record("people", bound_id)
		if not is_dao_lu_eligible_for_template(t, ctx.get("player", {}), cand_rec):
			return "!"
	return bound_id


func _lookup_cast_person(ck: String) -> Dictionary:
	if ck == "" or _db == null:
		return {}
	if _season_cache_active and not _season_cast_by_key.is_empty():
		var cp: Variant = _season_cast_by_key.get(ck)
		return cp as Dictionary if cp is Dictionary else {}
	return _EventConditions._person_by_cast_key(_db, ck)


## Fills a template record [param t] into a raw event Dictionary with all Rule 22 placeholders,
func fill_template(
	t: Dictionary,
	ctx: Dictionary,
	npc_id: String,
	rng: RandomNumberGenerator,
	extra_subs: Dictionary = {},
	story_rec: Dictionary = {},
	env_opt: Dictionary = {},
	npc_mode: bool = false
) -> Dictionary:
	var npc: Dictionary = _db.get_record("people", npc_id) if (_db != null and npc_id != "") else {}
	var tid: String = str(t.get("id", ""))
	if _min_choices_cached < 0:
		var b_cfg: Dictionary = _gd.budgets()
		_min_choices_cached = int(b_cfg.get("min_choices", 2))
		_default_cd_cached = int(Dictionary(b_cfg.get("pacing", {})).get("default_cooldown_seasons", 8))
	var title: String
	var body: String
	var log_line: String
	var subs: Dictionary = {}
	if npc_mode and extra_subs.is_empty() and story_rec.is_empty():
		var fm: Dictionary = _get_npc_fill_meta(t, tid)
		var env_f: Dictionary = env_opt
		if env_f.is_empty() and fm.static_choices == null:
			for cm_chk in fm.choices as Array:
				if bool((cm_chk as Dictionary).has_show_cond):
					env_f = env_from_ctx(ctx, npc, story_rec, true)
					break
		var root_id_f: String = str((ctx["player"] as Dictionary)["id"])
		var abs_s_f: int = int(ctx.get("now_season", env_f.get("now_season", 0)))
		if bool(fm.title_is_str):
			title = fm.title_str
			var tmask: int = int(fm.title_sub_mask)
			if tmask != 0:
				title = _render_npc_text_masked(title, tmask, ctx, npc, npc_id)
		else:
			title = _pick_raw_text(t.get("title", ""), "ev_text:%s:%s:%d:title" % [tid, root_id_f, abs_s_f])
			if title.contains("{"):
				title = _render_npc_text_fast(title, ctx, npc, npc_id)
		if bool(fm.log_is_str):
			log_line = fm.log_str
			var lmask: int = int(fm.log_sub_mask)
			if lmask != 0:
				log_line = _render_npc_text_masked(log_line, lmask, ctx, npc, npc_id)
		else:
			log_line = _pick_raw_text(t.get("log", ""), "ev_text:%s:%s:%d:log" % [tid, root_id_f, abs_s_f])
			if log_line.contains("{"):
				log_line = _render_npc_text_fast(log_line, ctx, npc, npc_id)
		var raw_choices_fast: Array
		if fm.static_choices != null:
			raw_choices_fast = fm.static_choices as Array
		else:
			raw_choices_fast = []
			var cm_list: Array = fm.choices
			for cm_v in cm_list:
				var cm: Dictionary = cm_v as Dictionary
				if bool(cm.has_show_cond):
					if not _EventConditions.evaluate(cm.show_cond as Dictionary, env_f, _gd, _db):
						continue
				if cm.static_choice != null:
					raw_choices_fast.append(cm.static_choice)
					continue
				var always_fx_f: Array = (
					_amounts(cm.always_arr as Array, ctx, rng, true)
					if bool(cm.always_has_bf)
					else (cm.always_arr as Array)
				)
				var suc_fx_f: Array = (
					_amounts(cm.suc_arr as Array, ctx, rng, true) if bool(cm.suc_has_bf) else (cm.suc_arr as Array)
				)
				var fail_fx_f: Array = (
					_amounts(cm.fail_arr as Array, ctx, rng, true) if bool(cm.fail_has_bf) else (cm.fail_arr as Array)
				)
				(
					raw_choices_fast
					. append(
						{
							"label": "",
							"tags": cm.tags,
							"trait_badge": "",
							"check": cm.check,
							"always": always_fx_f,
							"success":
							{
								"text": "",
								"empty_text": "",
								"hidden": cm.suc_hidden,
								"deadly": cm.suc_deadly,
								"effects": suc_fx_f
							},
							"failure":
							{
								"text": "",
								"empty_text": "",
								"hidden": cm.fail_hidden,
								"deadly": cm.fail_deadly,
								"effects": fail_fx_f
							},
						}
					)
				)
		if raw_choices_fast.size() < _min_choices_cached:
			return {}
		var sect_v_f: Variant = ctx.get("sect")
		var sect_id_f: String = str((sect_v_f as Dictionary).get("id", "")) if sect_v_f is Dictionary else ""
		return {
			"source": fm.source,
			"template_id": tid,
			"kind": fm.kind,
			"hook": fm.hook,
			"story_id": fm.story_id,
			"story_instance_id": "",
			"story_name": "",
			"story_stage": "",
			"chain_id": str(ctx.get("chain_id", "")),
			"followup_of": str(ctx.get("followup_of", "")),
			"once": fm.once,
			"once_per_life": fm.once_per_life,
			"once_per_world": fm.once_per_world,
			"cooldown_seasons": fm.cooldown_seasons,
			"requires_edge": fm.requires_edge,
			"npc_capable": fm.npc_capable,
			"newsworthy": fm.newsworthy,
			"situation": fm.situation,
			"ground_tags": fm.ground_tags,
			"no_heal": fm.no_heal,
			"mercy_choice": fm.mercy_choice,
			"illustration": fm.illustration,
			"title": title,
			"text": fm.body_str,
			"log": log_line,
			"npc": {"id_resolved": npc_id} if npc_id != "" else null,
			"sect_id": sect_id_f,
			"choices": raw_choices_fast,
		}
	var story_anchor_id: String = str(Dictionary(story_rec.get("scopes", {})).get("other", ""))
	var env: Dictionary = env_opt
	if env.is_empty():
		var env_other: Dictionary = npc
		if story_anchor_id != "" and story_anchor_id != npc_id and _db != null:
			var sa_rec: Dictionary = _db.peek_record("people", story_anchor_id)
			if not sa_rec.is_empty():
				env_other = sa_rec
		env = env_from_ctx(ctx, env_other, story_rec, npc_mode)
		if not npc.is_empty():
			env["npc"] = npc
	var root_id: String = str(Dictionary(ctx.get("player", {})).get("id", ""))
	if not npc_mode and template_offers_dao_lu(t):
		var actor_dl: Dictionary = Dictionary(env.get("root", ctx.get("player", {})))
		if not is_dao_lu_eligible_for_template(t, actor_dl, npc):
			return {}
	var abs_s: int = int(env.get("now_season", 0))
	var title_var_idx: int = -1
	var text_var_idx: int = -1
	var log_var_idx: int = -1
	if npc_mode:
		var raw_title_v: Variant = t.get("title", "")
		var raw_log_v: Variant = t.get("log", "")
		var chosen_title: String = (
			raw_title_v as String
			if raw_title_v is String
			else _pick_raw_text(raw_title_v, "ev_text:%s:%s:%d:title" % [tid, root_id, abs_s])
		)
		var chosen_log: String = (
			raw_log_v as String
			if raw_log_v is String
			else _pick_raw_text(raw_log_v, "ev_text:%s:%s:%d:log" % [tid, root_id, abs_s])
		)
		title = chosen_title
		log_line = chosen_log
		var title_has_sub: bool = chosen_title.contains("{")
		var log_has_sub: bool = chosen_log.contains("{")
		if title_has_sub or log_has_sub:
			if extra_subs.is_empty() and story_rec.is_empty():
				if title_has_sub:
					title = _render_npc_text_fast(chosen_title, ctx, npc, npc_id)
				if log_has_sub:
					log_line = _render_npc_text_fast(chosen_log, ctx, npc, npc_id)
			else:
				var need_hist: bool = chosen_title.contains("history}") or chosen_log.contains("history}")
				var need_realm: bool = chosen_title.contains("realm}") or chosen_log.contains("realm}")
				subs = _build_subs(ctx, npc, npc_id, story_rec, extra_subs, need_hist, need_realm)
				if title_has_sub:
					title = _EventConditions.render_text(chosen_title, subs)
				if log_has_sub:
					log_line = _EventConditions.render_text(chosen_log, subs)
		var raw_text_v: Variant = t.get("text", "")
		body = ""
		if raw_text_v is String:
			if not (raw_text_v as String).strip_edges().is_empty():
				body = "_"
		elif raw_text_v is Array:
			if not (raw_text_v as Array).is_empty():
				body = "_"
		elif raw_text_v != null and not str(raw_text_v).strip_edges().is_empty():
			body = "_"
	else:
		subs = _build_subs(ctx, npc, npc_id, story_rec, extra_subs, true, true)
		var title_seed: String = "ev_text:%s:%s:%d:title" % [tid, root_id, abs_s]
		var text_seed: String = "ev_text:%s:%s:%d:text" % [tid, root_id, abs_s]
		var log_seed: String = "ev_text:%s:%s:%d:log" % [tid, root_id, abs_s]
		title_var_idx = _pick_variant_index(t.get("title", ""), title_seed)
		text_var_idx = _pick_variant_index(t.get("text", ""), text_seed)
		log_var_idx = _pick_variant_index(t.get("log", ""), log_seed)
		title = _EventConditions.render_text(t.get("title", ""), subs, title_seed)
		body = _EventConditions.render_text(t.get("text", ""), subs, text_seed)
		log_line = _EventConditions.render_text(t.get("log", ""), subs, log_seed)
	var raw_choices: Array = []
	var ch_list: Array = Array(t.get("choices", []))
	for ci in ch_list.size():
		var c: Dictionary = ch_list[ci]
		var sc_v: Variant = c.get("show_conditions", null)
		var has_sc: bool = sc_v is Dictionary and not (sc_v as Dictionary).is_empty()
		var keep_when_locked: bool = (not npc_mode) and bool(c.get("visible_when_locked", false))
		var cond_met: bool = true
		if has_sc:
			cond_met = _EventConditions.evaluate(sc_v as Dictionary, env, _gd, _db)
			if not cond_met and not keep_when_locked:
				continue
		var suc_src: Dictionary = Dictionary(c.get("success", {}))
		var fail_src: Dictionary = Dictionary(c.get("failure", suc_src))
		var always_fx: Array = _amounts(Array(c.get("always", [])), ctx, rng, npc_mode)
		var suc_fx: Array = _amounts(Array(suc_src.get("effects", [])), ctx, rng, npc_mode)
		var fail_fx: Array = _amounts(Array(fail_src.get("effects", [])), ctx, rng, npc_mode)
		var ch_out: Dictionary
		if npc_mode:
			ch_out = {
				"label": "",
				"tags": c.get("tags", []),
				"trait_badge": "",
				"check": c.get("check", {"type": "none"}),
				"always": always_fx,
				"success":
				{
					"text": "",
					"empty_text": "",
					"hidden": bool(suc_src.get("hidden", false)),
					"deadly": bool(suc_src.get("deadly", false)),
					"effects": suc_fx
				},
				"failure":
				{
					"text": "",
					"empty_text": "",
					"hidden": bool(fail_src.get("hidden", false)),
					"deadly": bool(fail_src.get("deadly", false)),
					"effects": fail_fx
				},
			}
		else:
			ch_out = {
				"orig_idx": ci,
				"label":
				_EventConditions.render_text(
					c.get("label", ""), subs, "ev_text:%s:%s:%d:ch%d_lbl" % [tid, root_id, abs_s, ci]
				),
				"tags": Array(c.get("tags", [])).duplicate(),
				"trait_badge": str(c.get("trait_badge", "")),
				"check": Dictionary(c.get("check", {"type": "none"})).duplicate(true),
				"always": always_fx,
				"success":
				{
					"text":
					_EventConditions.render_text(
						suc_src.get("text", ""), subs, "ev_text:%s:%s:%d:ch%d_suc" % [tid, root_id, abs_s, ci]
					),
					"empty_text":
					_EventConditions.render_text(
						suc_src.get("empty_text", ""), subs, "ev_text:%s:%s:%d:ch%d_sempty" % [tid, root_id, abs_s, ci]
					),
					"hidden": bool(suc_src.get("hidden", false)),
					"deadly": bool(suc_src.get("deadly", false)),
					"effects": suc_fx,
				},
				"failure":
				{
					"text":
					_EventConditions.render_text(
						fail_src.get("text", ""), subs, "ev_text:%s:%s:%d:ch%d_fail" % [tid, root_id, abs_s, ci]
					),
					"empty_text":
					_EventConditions.render_text(
						fail_src.get("empty_text", ""), subs, "ev_text:%s:%s:%d:ch%d_fempty" % [tid, root_id, abs_s, ci]
					),
					"hidden": bool(fail_src.get("hidden", false)),
					"deadly": bool(fail_src.get("deadly", false)),
					"effects": fail_fx,
				},
			}
			if has_sc:
				ch_out["show_conditions"] = (sc_v as Dictionary).duplicate(true)
				# Authoritative stamp from EventTemplateSource (evaluated with the NPC-bound env);
				# consumed by EventValidator.normalize so pre-filtered choices stay intact without env.
				ch_out["_lock_stamped"] = true
			if bool(c.get("visible_when_locked", false)):
				ch_out["visible_when_locked"] = true
				# Authoritative lock state, evaluated with the NPC-bound env; normalize honours it.
				ch_out["locked"] = not cond_met
				ch_out["_lock_stamped"] = true  # private marker, consumed by EventValidator.normalize
			if c.has("lock_hint_vi"):
				ch_out["lock_hint_vi"] = _EventConditions.render_text(
					c.get("lock_hint_vi", ""), subs, "ev_text:%s:%s:%d:ch%d_lhvi" % [tid, root_id, abs_s, ci]
				)
			if c.has("lock_hint_en"):
				ch_out["lock_hint_en"] = _EventConditions.render_text(
					c.get("lock_hint_en", ""), subs, "ev_text:%s:%s:%d:ch%d_lhen" % [tid, root_id, abs_s, ci]
				)
		raw_choices.append(ch_out)
	if raw_choices.size() < _min_choices_cached:
		return {}
	var src_dom: String = get_template_domain(tid)
	if src_dom == "":
		if str(story_rec.get("story_id", t.get("story_id", ""))) != "":
			src_dom = "events_stories"
		elif str(t.get("hook", "")) != "":
			src_dom = "events_hooks"
		elif tid != "":
			src_dom = "events_templates"
	var raw := {
		"source": "template:%s" % tid,
		"template_id": tid,
		"source_domain": src_dom,
		"kind": str(t.get("kind", "hook" if str(t.get("hook", "")) != "" else "pulse")),
		"hook": str(t.get("hook", "")),
		"story_id": str(story_rec.get("story_id", t.get("story_id", ""))),
		"story_instance_id": str(story_rec.get("id", "")),
		"story_anchor_id": story_anchor_id,
		"story_name": str(story_rec.get("name", "")),
		"story_stage": str(story_rec.get("stage", "")),
		"chain_id": str(story_rec.get("chain_id", ctx.get("chain_id", ""))),
		"followup_of": str(ctx.get("followup_of", "")),
		"once": bool(t.get("once", false)),
		"once_per_life": bool(t.get("once_per_life", t.get("once", false))),
		"once_per_world": bool(t.get("once_per_world", false)),
		"cooldown_seasons": int(t.get("cooldown_seasons", _default_cd_cached)),
		"requires_edge": bool(t.get("requires_edge", false)),
		"npc_capable": bool(t.get("npc_capable", false)),
		"newsworthy": bool(t.get("newsworthy", false)),
		"situation": str(t.get("situation", "")),
		"ground_tags": t.get("ground_tags", []) if npc_mode else Array(t.get("ground_tags", [])).duplicate(),
		"no_heal": bool(t.get("no_heal", false)),
		"mercy_choice": bool(t.get("mercy_choice", false)),
		"illustration": str(t.get("illustration", "")),
		"title": title,
		"text": body,
		"log": log_line,
		"npc": {"id_resolved": npc_id} if npc_id != "" else null,
		"sect_id": str(Dictionary(ctx.get("sect", {})).get("id", "")),
		"choices": raw_choices,
	}
	if not npc_mode:
		raw["subs"] = subs.duplicate(true)
		if title_var_idx >= 0:
			raw["title_variant_idx"] = title_var_idx
		if text_var_idx >= 0:
			raw["text_variant_idx"] = text_var_idx
		if log_var_idx >= 0:
			raw["log_variant_idx"] = log_var_idx
	return raw


static func _npc_sub_mask(s: String) -> int:
	if not s.contains("{"):
		return 0
	var m: int = 0
	if s.contains("{root}"):
		m |= 1
	if s.contains("{player}"):
		m |= 2
	if s.contains("{other}"):
		m |= 4
	if s.contains("{npc}"):
		m |= 8
	if s.contains("{place}"):
		m |= 16
	if s.contains("{sect}"):
		m |= 32
	if s.contains("{region}") or s.contains("realm}") or s.contains("history}") or s.contains("{story_name}"):
		m |= 64
	return m


func _render_npc_text_masked(text: String, mask: int, ctx: Dictionary, npc: Dictionary, npc_id: String) -> String:
	if (mask & 64) != 0:
		return _render_npc_text_fast(text, ctx, npc, npc_id)
	var out: String = text
	if (mask & 3) != 0:
		var root_name: String = str((ctx["player"] as Dictionary).get("name", ""))
		if (mask & 1) != 0:
			out = out.replace("{root}", root_name)
		if (mask & 2) != 0:
			out = out.replace("{player}", root_name)
	if (mask & 12) != 0:
		var npc_name: String = str(npc.get("name", ""))
		if (mask & 4) != 0:
			out = out.replace("{other}", npc_name)
		if (mask & 8) != 0:
			out = out.replace("{npc}", npc_name)
	if (mask & 16) != 0:
		out = out.replace("{place}", str((ctx["place"] as Dictionary).get("name", "")))
	if (mask & 32) != 0:
		out = out.replace("{sect}", str((ctx["sect"] as Dictionary).get("name", "")))
	return out


static func _effects_have_budget_frac(arr: Array) -> bool:
	for fx in arr:
		if fx is Dictionary and (fx as Dictionary).has("budget_frac"):
			return true
	return false


func _get_npc_fill_meta(t: Dictionary, tid: String) -> Dictionary:
	var hit: Variant = _npc_fill_meta_cache.get(tid)
	if hit is Dictionary and is_same((hit as Dictionary).rec, t):
		return hit as Dictionary
	var raw_title_v: Variant = t.get("title", "")
	var title_is_str: bool = raw_title_v is String
	var title_str: String = raw_title_v as String if title_is_str else ""
	var raw_log_v: Variant = t.get("log", "")
	var log_is_str: bool = raw_log_v is String
	var log_str: String = raw_log_v as String if log_is_str else ""
	var raw_text_v: Variant = t.get("text", "")
	var body_str: String = ""
	if raw_text_v is String:
		if not (raw_text_v as String).strip_edges().is_empty():
			body_str = "_"
	elif raw_text_v is Array:
		if not (raw_text_v as Array).is_empty():
			body_str = "_"
	elif raw_text_v != null and not str(raw_text_v).strip_edges().is_empty():
		body_str = "_"
	var ch_list: Array = Array(t.get("choices", []))
	var choices_meta: Array = []
	choices_meta.resize(ch_list.size())
	var all_static: bool = true
	var static_list: Array = []
	for ci in ch_list.size():
		var c: Dictionary = ch_list[ci]
		var sc_v: Variant = c.get("show_conditions", null)
		var has_sc: bool = sc_v is Dictionary and not (sc_v as Dictionary).is_empty()
		var suc_src: Dictionary = Dictionary(c.get("success", {}))
		var fail_src: Dictionary = Dictionary(c.get("failure", suc_src))
		var alw_arr: Array = Array(c.get("always", []))
		var suc_arr: Array = Array(suc_src.get("effects", []))
		var fail_arr: Array = Array(fail_src.get("effects", []))
		var alw_bf: bool = _effects_have_budget_frac(alw_arr)
		var suc_bf: bool = _effects_have_budget_frac(suc_arr)
		var fail_bf: bool = _effects_have_budget_frac(fail_arr)
		var static_ch: Variant = null
		if not alw_bf and not suc_bf and not fail_bf:
			static_ch = {
				"label": "",
				"tags": c.get("tags", []),
				"trait_badge": "",
				"check": c.get("check", {"type": "none"}),
				"always": alw_arr,
				"success":
				{
					"text": "",
					"empty_text": "",
					"hidden": bool(suc_src.get("hidden", false)),
					"deadly": bool(suc_src.get("deadly", false)),
					"effects": suc_arr
				},
				"failure":
				{
					"text": "",
					"empty_text": "",
					"hidden": bool(fail_src.get("hidden", false)),
					"deadly": bool(fail_src.get("deadly", false)),
					"effects": fail_arr
				},
			}
		if has_sc or static_ch == null:
			all_static = false
		else:
			static_list.append(static_ch)
		choices_meta[ci] = {
			"has_show_cond": has_sc,
			"show_cond": sc_v as Dictionary if has_sc else {},
			"tags": c.get("tags", []),
			"check": c.get("check", {"type": "none"}),
			"always_arr": alw_arr,
			"always_has_bf": alw_bf,
			"suc_arr": suc_arr,
			"suc_has_bf": suc_bf,
			"suc_hidden": bool(suc_src.get("hidden", false)),
			"suc_deadly": bool(suc_src.get("deadly", false)),
			"fail_arr": fail_arr,
			"fail_has_bf": fail_bf,
			"fail_hidden": bool(fail_src.get("hidden", false)),
			"fail_deadly": bool(fail_src.get("deadly", false)),
			"static_choice": static_ch,
		}
	var hook_s: String = str(t.get("hook", ""))
	var fm := {
		"rec": t,
		"source": "template:%s" % tid,
		"kind": str(t.get("kind", "hook" if hook_s != "" else "pulse")),
		"hook": hook_s,
		"story_id": str(t.get("story_id", "")),
		"once": bool(t.get("once", false)),
		"once_per_life": bool(t.get("once_per_life", t.get("once", false))),
		"once_per_world": bool(t.get("once_per_world", false)),
		"cooldown_seasons": int(t.get("cooldown_seasons", _default_cd_cached)),
		"requires_edge": bool(t.get("requires_edge", false)),
		"npc_capable": bool(t.get("npc_capable", false)),
		"newsworthy": bool(t.get("newsworthy", false)),
		"situation": str(t.get("situation", "")),
		"ground_tags": t.get("ground_tags", []),
		"no_heal": bool(t.get("no_heal", false)),
		"mercy_choice": bool(t.get("mercy_choice", false)),
		"illustration": str(t.get("illustration", "")),
		"title_is_str": title_is_str,
		"title_str": title_str,
		"title_sub_mask": _npc_sub_mask(title_str) if title_is_str else 0,
		"log_is_str": log_is_str,
		"log_str": log_str,
		"log_sub_mask": _npc_sub_mask(log_str) if log_is_str else 0,
		"body_str": body_str,
		"choices": choices_meta,
		"static_choices": static_list if all_static else null,
	}
	if tid != "":
		_npc_fill_meta_cache[tid] = fm
	return fm


static func _pick_variant_index(raw_text: Variant, seed_key: String) -> int:
	if raw_text is Array:
		var arr: Array = raw_text as Array
		if arr.is_empty():
			return -1
		return RngUtils.keyed_index(seed_key, arr.size()) if seed_key != "" else 0
	return -1


static func _pick_raw_text(raw_text: Variant, seed_key: String) -> String:
	if raw_text is Array:
		var arr: Array = raw_text as Array
		if arr.is_empty():
			return ""
		var idx: int = RngUtils.keyed_index(seed_key, arr.size()) if seed_key != "" else 0
		return str(arr[idx])
	return str(raw_text) if raw_text != null else ""


func _render_npc_text_fast(text: String, ctx: Dictionary, npc: Dictionary, npc_id: String) -> String:
	var out: String = text
	var pl_d: Dictionary = Dictionary(ctx.get("player", {}))
	var root_name: String = str(pl_d.get("name", ""))
	if out.contains("{root}"):
		out = out.replace("{root}", root_name)
	if out.contains("{player}"):
		out = out.replace("{player}", root_name)
	if out.contains("{other}") or out.contains("{npc}"):
		var npc_name: String = str(npc.get("name", ""))
		out = out.replace("{other}", npc_name).replace("{npc}", npc_name)
	if out.contains("{place}"):
		out = out.replace("{place}", str(Dictionary(ctx.get("place", {})).get("name", "")))
	if out.contains("{sect}"):
		out = out.replace("{sect}", str(Dictionary(ctx.get("sect", {})).get("name", "")))
	if not out.contains("{"):
		return out
	if out.contains("{region}"):
		var place_d: Dictionary = Dictionary(ctx.get("place", {}))
		var reg_name: String = str(place_d.get("region", ""))
		if reg_name == "" and _db != null:
			var reg_id: String = str(place_d.get("region_id", ""))
			if reg_id != "":
				reg_name = str(_db.get_record("regions", reg_id).get("name", ""))
		out = out.replace("{region}", reg_name)
	if out.contains("realm}"):
		var root_realm: String = str(pl_d.get("realm", ""))
		if root_realm == "" and _gd != null:
			root_realm = _gd.realm_label(int(pl_d.get("realm_index", 0)), int(pl_d.get("stage", 0)))
		var npc_realm: String = (
			_gd.realm_label(int(npc.get("realm_index", 0)), int(npc.get("stage", 0))) if not npc.is_empty() else ""
		)
		out = out.replace("{root_realm}", root_realm).replace("{npc_realm}", npc_realm).replace(
			"{other_realm}", npc_realm
		)
	if out.contains("history}"):
		var hist_line: String = _history_line(npc_id)
		out = out.replace("{npc_history}", hist_line).replace("{other_history}", hist_line)
	if out.contains("{story_name}"):
		out = out.replace("{story_name}", "")
	return out


func _build_subs(
	ctx: Dictionary,
	npc: Dictionary,
	npc_id: String,
	story_rec: Dictionary,
	extra_subs: Dictionary,
	need_history: bool,
	need_realm: bool
) -> Dictionary:
	var pl_d: Dictionary = Dictionary(ctx.get("player", {}))
	var place_d: Dictionary = Dictionary(ctx.get("place", {}))
	var sect_d: Dictionary = Dictionary(ctx.get("sect", {}))
	var root_name: String = str(pl_d.get("name", ""))
	var npc_name: String = str(npc.get("name", ""))
	var other_id: String = npc_id
	var other_rec: Dictionary = npc
	# Hooks that name a subject person (on_known_death: the deceased) render {other} as that person even when the
	# template binds no NPC or spawns a new one as {npc} (FP-01).
	var subject_id: String = str(ctx.get("subject_other_id", ""))
	if story_rec.is_empty() and subject_id != "" and subject_id != npc_id and _db != null:
		var subject_rec: Dictionary = _db.peek_record("people", subject_id)
		if not subject_rec.is_empty():
			other_id = subject_id
			other_rec = subject_rec
	if not story_rec.is_empty():
		var story_other_id: String = str(Dictionary(story_rec.get("scopes", {})).get("other", ""))
		if story_other_id != "" and story_other_id != npc_id and _db != null:
			var anchor_rec: Dictionary = _db.peek_record("people", story_other_id)
			if not anchor_rec.is_empty():
				other_id = story_other_id
				other_rec = anchor_rec
	var other_name: String = str(other_rec.get("name", npc_name))
	var reg_name: String = str(place_d.get("region", ""))
	if reg_name == "" and _db != null and place_d.has("region_id"):
		var reg_id: String = str(place_d["region_id"])
		if reg_id != "":
			reg_name = str(_db.get_record("regions", reg_id).get("name", ""))
	var subs := {
		"player": root_name,
		"root": root_name,
		"place": str(place_d.get("name", "")),
		"region": reg_name,
		"sect": str(sect_d.get("name", "")),
		"npc": npc_name,
		"other": other_name,
		"story_name": str(story_rec.get("name", "")),
	}
	if need_realm:
		var root_realm: String = str(pl_d.get("realm", ""))
		if root_realm == "" and _gd != null:
			root_realm = _gd.realm_label(int(pl_d.get("realm_index", 0)), int(pl_d.get("stage", 0)))
		var npc_realm: String = (
			_gd.realm_label(int(npc.get("realm_index", 0)), int(npc.get("stage", 0))) if not npc.is_empty() else ""
		)
		var other_realm: String = (
			npc_realm
			if other_id == npc_id
			else (
				_gd.realm_label(int(other_rec.get("realm_index", 0)), int(other_rec.get("stage", 0)))
				if not other_rec.is_empty()
				else ""
			)
		)
		subs["root_realm"] = root_realm
		subs["npc_realm"] = npc_realm
		subs["other_realm"] = other_realm
	if need_history:
		var hist_line: String = _history_line(npc_id)
		var other_hist: String = hist_line if other_id == npc_id else _history_line(other_id)
		subs["npc_history"] = hist_line
		subs["other_history"] = other_hist
	if not story_rec.is_empty():
		var svars: Dictionary = Dictionary(story_rec.get("variables", {}))
		for vk in svars:
			subs["var:%s" % str(vk)] = str(svars[vk])
	for ek in extra_subs:
		subs[str(ek)] = str(extra_subs[ek])
	return subs


static func _is_pulse_record(t: Dictionary) -> bool:
	if str(t.get("hook", "")) != "":
		return false
	var k: String = str(t.get("kind", "pulse"))
	return k == "pulse"


func _templates_with_id(template_id: String) -> Array:
	var rec: Dictionary = get_template(template_id)
	return [] if rec.is_empty() else [rec]


func _pick_weighted(pool: Array, env: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var actor_realm: int = int(Dictionary(env.get("root", {})).get("realm_index", 0))
	var weighted: Array = []
	for t in pool:
		var w: float = _EventConditions.effective_weight(t, env, _gd, _db)
		if w > 0.0 and t is Dictionary and _is_pulse_record(t as Dictionary):
			w *= realm_relevance_mult(template_realm_min(t as Dictionary, _gd), actor_realm)
		if w > 0.0:
			weighted.append({"rec": t, "weight": w})
	if weighted.is_empty():
		return pool[0]
	return RngUtils.weighted_pick(rng, weighted).rec


## Marks a person an event created with the season it joined the world (Power Rankings AC-PR-48: the season's batch,
func _joined(pid: String, ctx: Dictionary) -> String:
	var rec: Dictionary = _db.get_record("people", pid)
	if not rec.is_empty():
		rec["joined_season"] = (
			int(ctx.get("year", 0)) * int(_gd.cultivation_rules().seasons_per_year) + int(ctx.get("season", 0))
		)
	return pid


## Picks a living wild authored Spirit Beast (`is_beast == true`, `owner_id == ""`, `cast_key != ""`)
## for player `"beast"` encounters before falling back to procedural creation. Prefers exact `place_id`,
## then same `region_id`, within ±1 realm of the target `realm`, sorted deterministically by id.
func _pick_wild_authored_beast(place_id: String, realm: int, root_id: String, rng: RandomNumberGenerator) -> String:
	if _db == null or _season_cache_active:
		return ""
	if root_id != "":
		var root_rec: Dictionary = _db.peek_record("people", root_id)
		if not root_rec.is_empty() and not bool(root_rec.get("is_player", false)):
			return ""
	var cur_reg: String = ""
	if place_id != "":
		var cur_place: Dictionary = _db.peek_record("places", place_id)
		cur_reg = str(cur_place.get("region_id", ""))
	var at_place: Array = []
	var in_region: Array = []
	for p_v in _db.living_raw():
		var p: Dictionary = p_v
		if not bool(p.get("alive", false)) or not bool(p.get("is_beast", false)):
			continue
		if str(p.get("owner_id", "")) != "" or str(p.get("cast_key", "")) == "":
			continue
		var pid: String = str(p.get("id", ""))
		if pid == "" or pid == root_id:
			continue
		if absi(int(p.get("realm_index", 0)) - realm) > 1:
			continue
		var bloc: String = str(p.get("location_id", ""))
		if place_id != "" and bloc == place_id:
			at_place.append(pid)
		elif cur_reg != "" and bloc != "":
			var bp: Dictionary = _db.peek_record("places", bloc)
			if str(bp.get("region_id", "")) == cur_reg:
				in_region.append(pid)
	var pool: Array = at_place if not at_place.is_empty() else in_region
	if pool.is_empty():
		return ""
	pool.sort()
	return str(RngUtils.pick(rng, pool))


func _bind_npc(spec: Dictionary, ctx: Dictionary, rng: RandomNumberGenerator, bound_npc_id: String = "") -> String:
	var mode: String = str(spec.get("mode", "none"))
	var root_id: String = str(Dictionary(ctx.get("player", {})).get("id", ""))
	var realm: int = clampi(
		int(Dictionary(ctx.get("player", {})).get("realm_index", 0)) + int(spec.get("realm_offset", 0)),
		0,
		_gd.realms().size() - 1
	)
	var place_id: String = str(Dictionary(ctx.get("place", {})).get("id", ""))
	var sect_id: String = str(Dictionary(ctx.get("sect", {})).get("id", ""))
	match mode:
		"none", "":
			return ""
		"bound":
			if bound_npc_id == "":
				return "!"
			var brec: Dictionary = _db.peek_record("people", bound_npc_id)
			# on_known_death (FP-01): the hook names its deceased subject, who may be bound although no longer alive.
			var dead_ok: bool = bound_npc_id == str(ctx.get("subject_other_id", ""))
			if (
				brec.is_empty()
				or (not dead_ok and not bool(brec.get("alive", false)))
				or str(brec.get("id", "")) == root_id
			):
				return "!"
			return bound_npc_id
		"new":
			var new_opts: Dictionary = {
				"realm_index": realm,
				"archetype": str(spec.get("archetype", "")),
				"location_id": place_id,
				"created_by": "event",
			}
			var spec_name: String = str(spec.get("name", ""))
			if spec_name != "":
				new_opts["name"] = spec_name
			var spec_gender: String = str(spec.get("gender", ""))
			if spec_gender != "":
				new_opts["gender"] = spec_gender
			return _joined(_builds.create_person(rng, new_opts), ctx)
		"beast":
			var wild_id: String = _pick_wild_authored_beast(place_id, realm, root_id, rng)
			if wild_id != "":
				return wild_id
			return _joined(
				_builds.create_person(
					rng, {"realm_index": realm, "is_beast": true, "location_id": place_id, "created_by": "event"}
				),
				ctx
			)
		"existing_sect", "sect_mate":
			if sect_id == "":
				return "!"
			if _season_cache_active:
				var slist: Array = _season_sect_members(sect_id)
				var sn: int = slist.size()
				if sn == 0:
					return "!"
				var root_idx: int = -1
				if root_id != "":
					if not _season_ord_map.is_empty() and _season_sect_lazy.has(sect_id):
						var r_ov: Variant = _season_ord_map.get(root_id)
						if r_ov != null:
							var r_ord: int = int(r_ov)
							var lo: int = 0
							var hi: int = sn - 1
							while lo <= hi:
								var mid: int = (lo + hi) >> 1
								var m_id: String = str((slist[mid] as Dictionary)["id"])
								var m_ord: int = int(_season_ord_map.get(m_id, -1))
								if m_ord == r_ord:
									if m_id == root_id:
										root_idx = mid
									break
								elif m_ord < r_ord:
									lo = mid + 1
								else:
									hi = mid - 1
					else:
						for ki in sn:
							if str((slist[ki] as Dictionary)["id"]) == root_id:
								root_idx = ki
								break
				var eff_n: int = (sn - 1) if root_idx >= 0 else sn
				if eff_n <= 0:
					return "!"
				var k_pick: int = rng.randi_range(0, eff_n - 1)
				var pick_idx: int = (k_pick + 1) if (root_idx >= 0 and k_pick >= root_idx) else k_pick
				var cand_m: Dictionary = slist[pick_idx]
				if bool(cand_m.get("alive", false)) and str(cand_m.get("id", "")) != root_id:
					return str(cand_m.id)
				var mates_f: Array = []
				for p in slist:
					if bool(p.get("alive", false)) and str(p.get("id", "")) != root_id:
						mates_f.append(p)
				return str(RngUtils.pick(rng, mates_f).id) if not mates_f.is_empty() else "!"
			var mates: Array = []
			for p in _db.living():
				if (
					bool(p.get("alive", false))
					and str(p.get("id", "")) != root_id
					and not bool(p.get("is_beast", false))
					and str(p.get("sect_id", "")) == sect_id
				):
					mates.append(p)
			return str(RngUtils.pick(rng, mates).id) if not mates.is_empty() else "!"
		"existing_any", "known":
			var pick: Dictionary = {}
			if _season_cache_active:
				_ensure_season_known()
				_season_known_frozen = true
				var kn_n: int = _season_known.size()
				if kn_n == 0:
					return "!"
				# Fast O(1) uniform pick from seasonal cache when root_id isn't hit; fallback to filtered array if needed
				var idx: int = rng.randi_range(0, kn_n - 1)
				var cand: Dictionary = _season_known[idx]
				if bool(cand.get("alive", false)) and str(cand.get("id", "")) != root_id:
					pick = cand
				else:
					var known_f: Array = []
					for p in _season_known:
						if bool(p.get("alive", false)) and str(p.get("id", "")) != root_id:
							known_f.append(p)
					if known_f.is_empty():
						return "!"
					pick = RngUtils.pick(rng, known_f)
			else:
				var known: Array = []
				for p in _db.living():
					if (
						not bool(p.get("alive", false))
						or str(p.get("id", "")) == root_id
						or bool(p.get("is_beast", false))
					):
						continue
					if bool(p.get("met_player", false)) or int(p.get("attitude", 0)) != 0 or _db.has_events(str(p.id)):
						known.append(p)
				if known.is_empty():
					return "!"
				pick = RngUtils.pick(rng, known)
			if mode == "existing_any" and place_id != "":
				var pick_id: String = str(pick.id)
				NpcTravelResolver.clear_travel(_db, pick_id)
				pick = _db.get_record("people", pick_id)
				pick["location_id"] = place_id
				_db.mark_s2_dirty(pick_id)
				_db.mark_hook_dirty(pick_id)  # NPC Relationships rule 15a: a đạo lữ may have moved
			return str(pick.id)
		"past_tie":
			var pt_cands: Array = _living_past_ties(ctx)
			if pt_cands.is_empty():
				return "!"
			var pick_pt: Dictionary = RngUtils.pick(rng, pt_cands)
			if place_id != "":
				var pt_id: String = str(pick_pt.id)
				NpcTravelResolver.clear_travel(_db, pt_id)
				pick_pt = _db.get_record("people", pt_id)
				pick_pt["location_id"] = place_id
				_db.mark_s2_dirty(pt_id)
				_db.mark_hook_dirty(pt_id)
			return str(pick_pt.id)
		"cast_key":
			var ck: String = str(spec.get("key", spec.get("cast_key", "")))
			if ck == "":
				return "!"
			if _season_cache_active and not _season_cast_by_key.is_empty():
				var cp: Variant = _season_cast_by_key.get(ck)
				if (
					cp is Dictionary
					and bool((cp as Dictionary).get("alive", false))
					and str((cp as Dictionary).get("id", "")) != root_id
				):
					return str((cp as Dictionary).id)
				return "!"
			var cp_db: Dictionary = _EventConditions._person_by_cast_key(_db, ck)
			if not cp_db.is_empty() and bool(cp_db.get("alive", false)) and str(cp_db.get("id", "")) != root_id:
				return str(cp_db.id)
			return "!"
		"flag":
			var fname: String = str(spec.get("flag", ""))
			if fname == "":
				return "!"
			var spy: int = int(_gd.cultivation_rules().get("seasons_per_year", 4))
			var now_s: int = int(ctx.get("now_season", int(ctx.get("year", 0)) * spy + int(ctx.get("season", 0))))
			var flagged: Array = []
			for p in _db.living():
				if str(p.get("id", "")) == root_id or bool(p.get("is_beast", false)):
					continue
				if _EventConditions.evaluate(
					{"type": "has_flag", "scope": str(p.id), "flag": fname}, {"now_season": now_s}, _gd, _db
				):
					flagged.append(p)
			return str(RngUtils.pick(rng, flagged).id) if not flagged.is_empty() else "!"
	return ""


func _has_living_past_tie(ctx: Dictionary) -> bool:
	return not _living_past_ties(ctx).is_empty()


func _living_past_ties(ctx: Dictionary) -> Array:
	var out: Array = []
	var seen := {}
	for entry in Array(ctx.get("past_ties", [])):
		var pid: String = str(entry.get("id", "")) if entry is Dictionary else str(entry)
		if pid == "" or seen.has(pid):
			continue
		var prec: Dictionary = _db.peek_record("people", pid)
		if (
			not prec.is_empty()
			and bool(prec.get("alive", false))
			and not bool(prec.get("is_player", false))
			and not bool(prec.get("is_beast", false))
		):
			seen[pid] = true
			out.append(prec)
	return out


## Converts budget_frac ranges into amounts using the context budget.
func _amounts(effects: Array, ctx: Dictionary, rng: RandomNumberGenerator, read_only: bool = false) -> Array:
	if effects.is_empty():
		return []
	var b: Dictionary = Dictionary(ctx.get("budget", {}))
	var out: Array = []
	for fx in effects:
		if not (fx is Dictionary):
			continue
		var fxd: Dictionary = fx as Dictionary
		if fxd.has("budget_frac"):
			var frac: float = RngUtils.range_f(rng, fxd["budget_frac"])
			var fx_type: String = str(fxd.get("type", ""))
			if read_only and fxd.size() == 2:
				if fx_type == "linh_thach":
					out.append({"type": fx_type, "amount": roundf(frac * float(b.get("linh_thach_max", 80)))})
				elif fx_type == "tu_vi":
					out.append({"type": fx_type, "amount": roundf(frac * float(b.get("tu_vi_max", 100)))})
				else:
					out.append({"type": fx_type})
			else:
				var e: Dictionary = fxd.duplicate(true)
				match fx_type:
					"linh_thach":
						e["amount"] = roundf(frac * float(b.get("linh_thach_max", 80)))
					"tu_vi":
						e["amount"] = roundf(frac * float(b.get("tu_vi_max", 100)))
				e.erase("budget_frac")
				out.append(e)
		elif read_only:
			out.append(fxd)
		else:
			out.append(fxd.duplicate(true))
	return out


func _history_line(npc_id: String) -> String:
	if npc_id == "" or _db == null:
		return ""
	if not _db.has_events(npc_id):
		return "sống ẩn dật"
	var events: Array = _db.events_of(npc_id).filter(
		func(e):
			return str(e.get("type", "")) != "hidden" and not bool(Dictionary(e.get("data", {})).get("secret", false))
	)
	if events.is_empty():
		return "sống ẩn dật"
	return str(events[-1].text).trim_suffix(".")


static func _sub(text: String, subs: Dictionary) -> String:
	var out: String = text
	for k in subs.keys():
		out = out.replace(k, str(subs[k]))
	return out
