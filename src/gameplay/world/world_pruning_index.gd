extends RefCounted
## Transient per-WorldDB / per-GameData performance indexes for Spring S11 pruning,
## wild beast tracking, S4 intake claim filling, and S8 marriage caches.
## Strictly non-persistent and evicted cleanly via [method WorldDB.evict_all_caches].

const _PruningFast = preload("res://src/gameplay/world/world_pruning_fast.gd")
const _TRANSIENT_INTENT_TYPES := {"milestone_intent": true}
const _TRANSIENT_INTENT_KEEP_YEARS := 1
const _SHORT_RETENTION_LIFE_TYPES := {
	"milestone_outcome": true, "trait_shift": true, "lineage_founded": true,
}
const _SHORT_RETENTION_LIFE_KEEP_YEARS := 2
const _ROUTINE_COLOC_DUEL_KEEP_YEARS := 2
const _FAST_PRUNE_AGENCY_TYPES := {
	"npc_agency": true, "arc_seeded": true, "arc_stage": true, "arc_stage_advance": true,
	"arc_duel": true, "arc_climax": true, "arc_resolved": true, "arc_aborted": true,
	"arc_fallback": true, "arc_fallback_resolved": true, "coloc_duel": true,
	"npc_agency_death": true, "tie_formed": true, "tie_end": true, "npc_event": true,
	"province_blight": true, "province_raid": true, "province_beast_tide": true,
	"sect_works": true, "tick_item_decay": true, "milestone_intent": true,
	"milestone_outcome": true, "trait_shift": true, "lineage_founded": true,
}
const _EXPIRING_NEWS_TYPES := {
	"npc_event": true, "auction_announced": true, "auction_settled": true,
	"tie_end": true, "sect_feud": true, "sect_pact": true,
	"sect_treaty_signed": true, "sect_war_battle": true,
}
const _EXPIRED_NON_NEWS_TICK_TYPES := {
	"tick_death": true, "tick_duel_kill": true, "tick_duel": true,
	"tick_npc_marriage": true, "tick_item_decay": true,
}
const _PERMANENT_MILESTONE_EVENT_TYPES := {
	"realm_breakthrough": true, "tribulation": true, "codex_milestone": true,
	"sect_founded": true, "sect_fallen": true, "sect_shattered": true,
	"npc_dao_way": true, "dao_glimpse": true, "dao_capstone": true,
	"dynamic_era_shift": true, "great_power_shift": true, "ruin_formed": true,
	"era_dao_congress": true, "era_apex_cultivator": true,
	"era_spirit_vein_surge": true, "era_frontier_omen": true,
	"cast_life": true, "cast_arrival": true,
}

const _MAX_DB_ENTRIES := 16
const _MAX_GD_ENTRIES := 8

const _LEDGER_PERSON_SCALAR_KEYS := {
	"person_id": true, "pid": true, "npc_id": true, "leader_id": true, "founder_id": true,
	"successor_id": true, "predecessor_id": true, "commander_id": true,
	"attacker_leader_id": true, "defender_leader_id": true, "winner_leader_id": true,
	"loser_leader_id": true, "holder_id": true, "owner_id": true, "forger_id": true,
	"creator_id": true, "origin_holder_id": true, "actor_id": true, "from_id": true,
	"to_id": true, "killer_id": true, "victim_id": true, "apex_id": true, "id": true,
}
const _LEDGER_PERSON_ARRAY_KEYS := {
	"people": true, "commanders": true, "leaders": true, "participants": true,
}

static var _evictor_registered: bool = false
static var _event_idx_by_db: Dictionary = {}
static var _wild_beast_idx_by_db: Dictionary = {}
static var _wild_places_by_db: Dictionary = {}
static var _courtship_keys_by_gd: Dictionary = {}
static var _lineage_lookup_by_gd: Dictionary = {}
static var _ledger_idx_by_db: Dictionary = {}
static var _dead_idx_by_db: Dictionary = {}
static var _tie_causes_by_db: Dictionary = {}


static func _prune_weak_map(cache: Dictionary, cap: int = _MAX_DB_ENTRIES) -> void:
	if cache.size() < cap:
		return
	var dead: Array = []
	for k in cache:
		var ev: Variant = cache[k]
		if not (ev is Dictionary):
			dead.append(k)
		else:
			var wr_v: Variant = (ev as Dictionary).get("ref", null)
			if not (wr_v is WeakRef) or (wr_v as WeakRef).get_ref() == null:
				dead.append(k)
	for k in dead:
		cache.erase(k)
	if cache.size() >= cap:
		cache.clear()


## Returns cached per-GameData normalized element/variant lookup table (cached when frozen).
static func get_lineage_lookup(gd: GameData) -> Dictionary:
	if gd == null:
		return {"names": {}, "map": {}}
	var gid: int = gd.get_instance_id()
	if gd.is_frozen():
		var hit_v: Variant = _lineage_lookup_by_gd.get(gid, null)
		if hit_v is Dictionary:
			var hd: Dictionary = hit_v as Dictionary
			var wr_v: Variant = hd.get("ref", null)
			if wr_v is WeakRef and is_same((wr_v as WeakRef).get_ref(), gd):
				return hd["data"] as Dictionary
	var names: Dictionary = gd.world_gen().get("continent", {}).get("element_names", {})
	var data := {"names": names, "map": {}}
	if gd.is_frozen():
		_prune_weak_map(_lineage_lookup_by_gd, _MAX_GD_ENTRIES)
		_lineage_lookup_by_gd[gid] = {"ref": weakref(gd), "data": data}
	return data


static func normalize_elem_id(gd: GameData, raw: String, names: Dictionary) -> String:
	if raw == "":
		return ""
	if names.has(raw):
		return str(names[raw])
	if not gd.element(raw).is_empty() or not gd.variant(raw).is_empty():
		return raw
	var low: String = raw.to_lower()
	if not gd.element(low).is_empty() or not gd.variant(low).is_empty():
		return low
	for k in names.keys():
		if str(k).to_lower() == low:
			return str(names[k])
	if low == "chaos" or low == "primordial chaos":
		return "hon_don"
	for def in gd.variant_defs():
		if str(def.get("name_en", "")).to_lower() == low:
			return str(def.id)
	return raw


static func _resolve_elem_info(gd: GameData, key: String, names: Dictionary, lmap: Dictionary) -> Array:
	var info_v: Variant = lmap.get(key, null)
	if info_v != null:
		return info_v as Array
	var cid: String = normalize_elem_id(gd, key, names)
	var info: Array = [cid, cid != "" and not gd.element(cid).is_empty(), cid != "" and not gd.variant(cid).is_empty()]
	lmap[key] = info
	return info


## Returns normalized admission metadata (`no_lean`, `bases`, `vars`, `talent`, `rec_kin`) for [param sect].
static func sect_admission_meta(gd: GameData, sect: Dictionary, lookup: Dictionary) -> Dictionary:
	var names: Dictionary = lookup["names"] as Dictionary
	var lmap: Dictionary = lookup["map"] as Dictionary
	var raw_list: Array = []
	if sect.has("lineage_elements"):
		raw_list = Array(sect["lineage_elements"])
	elif sect.get("lineage") is Dictionary and Dictionary(sect["lineage"]).has("elements"):
		raw_list = Array(Dictionary(sect["lineage"])["elements"])
	elif sect.has("leans"):
		raw_list = Array(sect["leans"])
	var bases := PackedStringArray()
	var vars := PackedStringArray()
	var seen: Dictionary = {}
	for item in raw_list:
		var info: Array = _resolve_elem_info(gd, item if item is String else str(item), names, lmap)
		var es: String = info[0] as String
		if es == "" or seen.has(es):
			continue
		seen[es] = true
		if bool(info[1]):
			bases.append(es)
		elif bool(info[2]):
			vars.append(es)
	var no_lean: bool = seen.is_empty()
	if not no_lean and sect.get("accepted_variants", null) is Array:
		for av_item in sect["accepted_variants"] as Array:
			var ainfo: Array = _resolve_elem_info(gd, av_item if av_item is String else str(av_item), names, lmap)
			var avs: String = ainfo[0] as String
			if avs != "" and bool(ainfo[2]) and not vars.has(avs):
				vars.append(avs)
	var rb_v: Variant = sect.get("recruit_by", {})
	var rb: Dictionary = rb_v as Dictionary if rb_v is Dictionary else {}
	return {
		"no_lean": no_lean,
		"bases": bases,
		"vars": vars,
		"talent": str(rb.get("talent", "")) if no_lean else "",
		"rec_kin": bool(rb.get("kin", false)),
	}


## Finds monotone positions of [param sparse] slots inside [param living_slots] starting at [param start_from].
static func find_positions_monotone(
	living_slots: PackedInt32Array, sparse: PackedInt32Array, start_from: int
) -> PackedInt32Array:
	var n: int = sparse.size()
	var out := PackedInt32Array()
	if n == 0:
		return out
	out.resize(n)
	var cur: int = start_from
	for i in n:
		var pos: int = living_slots.find(sparse[i], cur)
		out[i] = pos
		cur = pos + 1
	return out


## Gathers [param slot_recs] entries at the indices in [param slots].
static func gather_slots(slot_recs: Array, slots: PackedInt32Array) -> Array:
	var n: int = slots.size()
	var out: Array = []
	if n > 0:
		out.resize(n)
		for k in n:
			out[k] = slot_recs[slots[k]]
	return out


## Adds [param src] element-wise into [param dst].
static func add_i32(dst: PackedInt32Array, src: PackedInt32Array) -> void:
	for k in src.size():
		dst[k] += src[k]


## Registers [method evict_db_cache] once with [WorldDB] (accepts an optional preloaded script reference).
static func register_evictor(self_script: Script = null) -> void:
	if _evictor_registered:
		return
	var sc: Script = self_script if self_script != null else load("res://src/gameplay/world/world_pruning_index.gd") as Script
	if sc == null:
		return
	_evictor_registered = true
	WorldDB.register_cache_evictor(&"WorldPruningIndex", Callable(sc, "evict_db_cache"))


## Evicts all transient per-WorldDB caches keyed by [param db_id].
static func evict_db_cache(db_id: int) -> void:
	_event_idx_by_db.erase(db_id)
	_wild_beast_idx_by_db.erase(db_id)
	_wild_places_by_db.erase(db_id)
	_ledger_idx_by_db.erase(db_id)
	_dead_idx_by_db.erase(db_id)
	_tie_causes_by_db.erase(db_id)
	_PruningFast.evict_db_cache(db_id)


## Clears cached courtship-arc keys for [param gd_id] (optional teardown helper).
static func evict_gd_cache(gd_id: int) -> void:
	_courtship_keys_by_gd.erase(gd_id)


static func _is_truthy(v: Variant) -> bool:
	if v == null:
		return false
	if v is bool:
		return v as bool
	if v is int:
		return (v as int) != 0
	if v is float:
		return (v as float) != 0.0
	if v is String:
		return not (v as String).is_empty()
	if v is Array:
		return not (v as Array).is_empty()
	if v is Dictionary:
		return not (v as Dictionary).is_empty()
	return true


static func _is_expiring_rel_lull_cast_life(ev_type: String, data: Dictionary) -> bool:
	if ev_type != "cast_life" or data.is_empty() or not _is_truthy(data.get("rel_lull_kind", "")):
		return false
	return not (
		_is_truthy(data.get("tier", null)) or _is_truthy(data.get("authored", false))
		or _is_truthy(data.get("scripted", false)) or _is_truthy(data.get("chronicle", false))
		or _is_truthy(data.get("secret", false)) or _is_truthy(data.get("divine", false))
		or _is_truthy(data.get("id", null)) or _is_truthy(data.get("milestone", false))
		or _is_truthy(data.get("milestone_id", null)) or _is_truthy(data.get("fact", false))
	)


## Returns true if an event can never be pruned based solely on intrinsic event fields
## (ignoring `player_id`, retention cutoffs, ties, active arcs, and watch state).
static func is_intrinsically_protected_event(ev: Dictionary) -> bool:
	var ev_type_v: Variant = ev.get("type", "")
	var ev_type: String = ev_type_v as String if ev_type_v is String else str(ev_type_v)
	var data_v: Variant = ev.get("data", null)
	var data: Dictionary = data_v as Dictionary if data_v is Dictionary else {}
	var news_v: Variant = data.get("news", null)
	if news_v != null and (typeof(news_v) != TYPE_BOOL or (news_v as bool)) and _is_truthy(news_v):
		if ev_type == "tie_end":
			if bool(data.get("has_pin", false)) and str(data.get("tie_kind", "")) == "dao_lu":
				return true
		elif not _EXPIRING_NEWS_TYPES.has(ev_type):
			return true
	if _FAST_PRUNE_AGENCY_TYPES.has(ev_type) or _is_expiring_rel_lull_cast_life(ev_type, data):
		return (
			_is_truthy(data.get("chronicle", false)) or _is_truthy(data.get("secret", false))
			or _is_truthy(data.get("divine", false)) or _is_truthy(data.get("tier", null))
			or _is_truthy(data.get("id", null)) or _is_truthy(data.get("milestone", false))
			or _is_truthy(data.get("milestone_id", null)) or _is_truthy(data.get("fact", false))
		)
	return (
		ev_type == "chronicle" or ev_type == "hidden" or ev_type == "divine_intervention"
		or _PERMANENT_MILESTONE_EVENT_TYPES.has(ev_type)
		or _is_truthy(data.get("chronicle", false)) or _is_truthy(data.get("secret", false))
		or _is_truthy(data.get("divine", false)) or data.has("tier") or data.has("id")
		or _is_truthy(data.get("milestone", false)) or data.has("milestone_id")
		or _is_truthy(data.get("fact", false))
	)


static func _classify_event_bucket(ev: Dictionary) -> int:
	# 0=permanent, 1=agency_buckets, 2=normal_buckets, 3=short_buckets, 4=intent_buckets.
	if is_intrinsically_protected_event(ev):
		return 0
	var ev_type_v: Variant = ev.get("type", "")
	var ev_type: String = ev_type_v as String if ev_type_v is String else str(ev_type_v)
	if _TRANSIENT_INTENT_TYPES.has(ev_type):
		return 4
	if _SHORT_RETENTION_LIFE_TYPES.has(ev_type):
		return 3
	var data_v: Variant = ev.get("data", null)
	var data: Dictionary = data_v as Dictionary if data_v is Dictionary else {}
	if ev_type == "coloc_duel":
		return 1 if (data.get("lethal") == true or data.get("upset") == true) else 3
	if ev_type == "npc_agency":
		var ag_k: String = str(data.get("kind", "")).strip_edges().to_lower()
		return 3 if (ag_k == "coloc_trade" or ag_k == "coloc_bond" or ag_k == "coloc_duel") else 1
	if ev_type == "tie_end":
		var news_v: Variant = data.get("news", null)
		if news_v != null and (typeof(news_v) != TYPE_BOOL or (news_v as bool)) and _is_truthy(news_v):
			if typeof(news_v) == TYPE_STRING:
				var ns_low: String = (news_v as String).strip_edges().to_lower()
				if ns_low == "" or ns_low == "evicted" or ns_low == "faded" or ns_low.begins_with("feud_end_"):
					return 1
			return 2
		return 1
	if _FAST_PRUNE_AGENCY_TYPES.has(ev_type):
		return 1
	return 2


static func _bucket_for_cls(idx_entry: Dictionary, b_cls: int) -> Dictionary:
	if b_cls == 1:
		return idx_entry["agency_buckets"] as Dictionary
	if b_cls == 3:
		return idx_entry["short_buckets"] as Dictionary
	if b_cls == 4:
		return idx_entry["intent_buckets"] as Dictionary
	return idx_entry["normal_buckets"] as Dictionary


static func _append_to_bucket(buckets: Dictionary, ev_year: int, eid: String) -> void:
	var arr_v: Variant = buckets.get(ev_year, null)
	if arr_v == null:
		buckets[ev_year] = [eid]
	else:
		(arr_v as Array).append(eid)


static func _is_protected_event_header(ev: Dictionary, data: Dictionary, player_id: String) -> bool:
	var ev_type_v: Variant = ev.get("type", "")
	var ev_type: String = ev_type_v as String if ev_type_v is String else str(ev_type_v)
	if _FAST_PRUNE_AGENCY_TYPES.has(ev_type) or _is_expiring_rel_lull_cast_life(ev_type, data):
		if (
			_is_truthy(data.get("chronicle", false)) or _is_truthy(data.get("secret", false))
			or _is_truthy(data.get("divine", false)) or _is_truthy(data.get("tier", null))
			or _is_truthy(data.get("id", null)) or _is_truthy(data.get("milestone", false))
			or _is_truthy(data.get("milestone_id", null)) or _is_truthy(data.get("fact", false))
		):
			return true
	elif (
		ev_type == "chronicle" or ev_type == "hidden" or ev_type == "divine_intervention"
		or _PERMANENT_MILESTONE_EVENT_TYPES.has(ev_type)
		or _is_truthy(data.get("chronicle", false)) or _is_truthy(data.get("secret", false))
		or _is_truthy(data.get("divine", false)) or data.has("tier") or data.has("id")
		or _is_truthy(data.get("milestone", false)) or data.has("milestone_id")
		or _is_truthy(data.get("fact", false))
	):
		return true
	if player_id != "":
		var ev_people: Variant = ev.get("people", null)
		if ev_people is Array and (ev_people as Array).has(player_id):
			return true
	return false


## Inlined S11 header/age eligibility predicate (100% parity with Grand-Sim v2 retention rules).
static func is_event_past_retention_and_unprotected_header(
	ev: Dictionary, cur_year: int, keep_years: int, npc_agency_keep_years: int, player_id: String
) -> bool:
	var ev_year: int = int(ev.get("year", cur_year))
	var ev_type_v: Variant = ev.get("type", "")
	var ev_type: String = ev_type_v as String if ev_type_v is String else str(ev_type_v)
	var eff_ag: int = maxi(1, npc_agency_keep_years)
	var cutoff_year: int = cur_year - keep_years
	var agency_cutoff_year: int = cur_year - eff_ag
	var data_v: Variant = ev.get("data", null)
	var data: Dictionary = data_v as Dictionary if data_v is Dictionary else {}
	if _TRANSIENT_INTENT_TYPES.has(ev_type):
		if ev_year >= cur_year - _TRANSIENT_INTENT_KEEP_YEARS:
			return false
	elif _SHORT_RETENTION_LIFE_TYPES.has(ev_type):
		if ev_year >= cur_year - mini(eff_ag, _SHORT_RETENTION_LIFE_KEEP_YEARS):
			return false
	elif ev_type == "coloc_duel":
		if ev_year >= cur_year - mini(eff_ag, _ROUTINE_COLOC_DUEL_KEEP_YEARS):
			return false
		if (data.get("lethal") == true or data.get("upset") == true) and ev_year >= agency_cutoff_year:
			return false
	elif ev_type == "npc_agency":
		if ev_year >= cur_year - mini(eff_ag, _ROUTINE_COLOC_DUEL_KEEP_YEARS):
			return false
		var ag_kind: String = str(data.get("kind", "")).strip_edges().to_lower()
		var is_routine_ag: bool = ag_kind == "coloc_trade" or ag_kind == "coloc_bond" or ag_kind == "coloc_duel"
		if not is_routine_ag and ev_year >= agency_cutoff_year:
			return false
	elif _FAST_PRUNE_AGENCY_TYPES.has(ev_type):
		if ev_year >= agency_cutoff_year:
			return false
	elif ev_type == "cast_life":
		if keep_years <= 0 or ev_year >= cutoff_year or not _is_expiring_rel_lull_cast_life(ev_type, data):
			return false
	elif keep_years <= 0 or ev_year >= cutoff_year:
		return false
	var news_v: Variant = data.get("news", null)
	if news_v != null and (typeof(news_v) != TYPE_BOOL or (news_v as bool)):
		var is_immortal_news: bool = _is_truthy(news_v)
		if is_immortal_news:
			if ev_type == "tie_end":
				if bool(data.get("has_pin", false)) and str(data.get("tie_kind", "")) == "dao_lu":
					return false
				if keep_years > 0 and ev_year < cutoff_year:
					is_immortal_news = false
				elif typeof(news_v) == TYPE_STRING:
					var ns_low: String = (news_v as String).strip_edges().to_lower()
					if ns_low == "" or ns_low == "evicted" or ns_low == "faded":
						is_immortal_news = false
					elif ns_low.begins_with("feud_end_") and ev_year < agency_cutoff_year:
						is_immortal_news = false
			elif ev_type == "npc_event":
				var npc_ev_cutoff: int = cur_year - mini(keep_years, eff_ag) if keep_years > 0 else agency_cutoff_year
				if ev_year < npc_ev_cutoff:
					is_immortal_news = false
			elif _EXPIRING_NEWS_TYPES.has(ev_type) and keep_years > 0 and ev_year < cutoff_year:
				is_immortal_news = false
		if is_immortal_news:
			return false
	return not _is_protected_event_header(ev, data, player_id)


static func _rebuild_event_index(db: WorldDB, events_tbl: Dictionary, cur_next_id: int, cur_year: int, player_id: String) -> Dictionary:
	var prev_v: Variant = _event_idx_by_db.get(db.get_instance_id(), null)
	var prev_pver: int = int((prev_v as Dictionary).get("ev_pruned_ver", 0)) + 1 if prev_v is Dictionary else 1
	var entry := {
		"ref": weakref(db),
		"last_next_id": cur_next_id,
		"last_count": events_tbl.size(),
		"last_player_id": player_id,
		"agency_buckets": {},
		"normal_buckets": {},
		"short_buckets": {},
		"intent_buckets": {},
		"player_held": {},
		"tie_held": {},
		"last_ties_ver": -2,
		"ev_pruned_ver": prev_pver,
	}
	var player_held: Dictionary = entry["player_held"] as Dictionary
	var nat_rb: int = WorldSimBackend.sync_event_index_inc({
		"events_tbl": events_tbl,
		"agency_buckets": entry["agency_buckets"],
		"normal_buckets": entry["normal_buckets"],
		"short_buckets": entry["short_buckets"],
		"intent_buckets": entry["intent_buckets"],
		"player_held": player_held,
		"cur_year": cur_year,
		"player_id": player_id,
		"full_rebuild": true,
	})
	if nat_rb != 1:
		for raw_eid in events_tbl:
			var ev_v: Variant = events_tbl[raw_eid]
			if not (ev_v is Dictionary):
				continue
			var ev: Dictionary = ev_v as Dictionary
			var cls: int = _classify_event_bucket(ev)
			if cls == 0:
				continue
			var eid: String = raw_eid as String if raw_eid is String else str(raw_eid)
			var ev_year: int = int(ev.get("year", cur_year))
			if player_id != "":
				var ev_ppl_v: Variant = ev.get("people", null)
				if ev_ppl_v is Array and (ev_ppl_v as Array).has(player_id):
					player_held[eid] = [cls, ev_year]
					continue
			_append_to_bucket(_bucket_for_cls(entry, cls), ev_year, eid)
	register_evictor()
	_prune_weak_map(_event_idx_by_db, _MAX_DB_ENTRIES)
	_event_idx_by_db[db.get_instance_id()] = entry
	return entry


## Returns the synchronized per-WorldDB year-bucketed event pruning index entry,
## performing an O(newly_added_events) incremental update on normal ticks and a full
## rebuild on first call, DB reload/clear, external removals, or non-sequential writes.
static func sync_event_index(db: WorldDB, events_tbl: Dictionary, cur_year: int, player_id: String) -> Dictionary:
	register_evictor()
	var db_id: int = db.get_instance_id()
	var cur_next_id: int = db.next_id_of("events")
	var cur_count: int = events_tbl.size()
	var hit_v: Variant = _event_idx_by_db.get(db_id, null)
	if not (hit_v is Dictionary):
		return _rebuild_event_index(db, events_tbl, cur_next_id, cur_year, player_id)
	var entry: Dictionary = hit_v as Dictionary
	var wr_v: Variant = entry.get("ref", null)
	var last_next_id: int = int(entry.get("last_next_id", -1))
	var last_count: int = int(entry.get("last_count", -1))
	if (
		not (wr_v is WeakRef)
		or not is_same((wr_v as WeakRef).get_ref(), db)
		or cur_next_id < last_next_id
		or cur_count != last_count + (cur_next_id - last_next_id)
	):
		return _rebuild_event_index(db, events_tbl, cur_next_id, cur_year, player_id)

	var player_held: Dictionary = entry["player_held"] as Dictionary
	if str(entry.get("last_player_id", "")) != player_id:
		restore_tie_held_if_changed(entry, -1)
		if not player_held.is_empty():
			for ph_eid in player_held:
				var info: Array = player_held[ph_eid] as Array
				_append_to_bucket(_bucket_for_cls(entry, int(info[0])), int(info[1]), str(ph_eid))
			player_held.clear()
		if player_id != "":
			for b_cls in [1, 2, 3, 4]:
				var b_dict: Dictionary = _bucket_for_cls(entry, b_cls)
				var empty_ys: Array = []
				for y_key in b_dict:
					var arr: Array = b_dict[y_key] as Array
					var w: int = 0
					for i in arr.size():
						var eid_p: String = arr[i] as String
						var ev_pv: Variant = events_tbl.get(eid_p, null)
						if not (ev_pv is Dictionary):
							continue
						var ev_ppl_pv: Variant = (ev_pv as Dictionary).get("people", null)
						if ev_ppl_pv is Array and (ev_ppl_pv as Array).has(player_id):
							player_held[eid_p] = [b_cls, int(y_key)]
						else:
							arr[w] = eid_p
							w += 1
					if w == 0:
						empty_ys.append(y_key)
					elif w < arr.size():
						arr.resize(w)
				for ey in empty_ys:
					b_dict.erase(ey)
		entry["last_player_id"] = player_id

	if cur_next_id > last_next_id:
		var nat_inc: int = WorldSimBackend.sync_event_index_inc({
			"events_tbl": events_tbl,
			"agency_buckets": entry["agency_buckets"],
			"normal_buckets": entry["normal_buckets"],
			"short_buckets": entry["short_buckets"],
			"intent_buckets": entry["intent_buckets"],
			"player_held": player_held,
			"last_next_id": last_next_id,
			"cur_next_id": cur_next_id,
			"cur_year": cur_year,
			"player_id": player_id,
			"full_rebuild": false,
		})
		if nat_inc == 0:
			return _rebuild_event_index(db, events_tbl, cur_next_id, cur_year, player_id)
		elif nat_inc < 0:
			for n_id in range(last_next_id, cur_next_id):
				var eid: String = "e" + str(n_id)
				var ev_v: Variant = events_tbl.get(eid, null)
				if not (ev_v is Dictionary):
					return _rebuild_event_index(db, events_tbl, cur_next_id, cur_year, player_id)
				var ev: Dictionary = ev_v as Dictionary
				var cls: int = _classify_event_bucket(ev)
				if cls == 0:
					continue
				var ev_year: int = int(ev.get("year", cur_year))
				if player_id != "":
					var ev_ppl_v: Variant = ev.get("people", null)
					if ev_ppl_v is Array and (ev_ppl_v as Array).has(player_id):
						player_held[eid] = [cls, ev_year]
						continue
				_append_to_bucket(_bucket_for_cls(entry, cls), ev_year, eid)
		entry["last_next_id"] = cur_next_id
		entry["last_count"] = cur_count
	return entry


## Adjusts the cached event count after [method WorldDB.prune_events] removes [param pruned_n] rows.
static func record_events_pruned(entry: Dictionary, pruned_n: int) -> void:
	if pruned_n > 0:
		entry["last_count"] = int(entry.get("last_count", 0)) - pruned_n
		entry["ev_pruned_ver"] = int(entry.get("ev_pruned_ver", 0)) + 1


## Moves `tie_held` entries back into age buckets when `ties_ver` changes and returns live `ev_pruned_ver`.
static func restore_tie_held_if_changed(idx_entry: Dictionary, ties_ver: int) -> void:
	if int(idx_entry.get("last_ties_ver", -2)) == ties_ver:
		return
	var tie_held: Dictionary = idx_entry["tie_held"] as Dictionary
	if not tie_held.is_empty():
		for th_eid in tie_held:
			var info: Array = tie_held[th_eid] as Array
			_append_to_bucket(_bucket_for_cls(idx_entry, int(info[0])), int(info[1]), th_eid as String)
		tie_held.clear()
	idx_entry["last_ties_ver"] = ties_ver


## Collects aged candidate events from [param idx_entry] buckets past retention cutoffs,
## calling the inlined header check directly when [param header_fn] is invalid.
static func collect_aged_event_candidates(
	idx_entry: Dictionary,
	events_tbl: Dictionary,
	year: int,
	keep_years: int,
	npc_agency_keep_years: int,
	player_id: String,
	header_fn: Callable = Callable()
) -> Dictionary:
	var use_fn: bool = header_fn.is_valid()
	var eff_ag: int = maxi(1, npc_agency_keep_years)
	var agency_cutoff_year: int = year - eff_ag
	var cutoff_year: int = year - keep_years
	var ag_scan_cutoff: int = maxi(agency_cutoff_year, cutoff_year) if keep_years > 0 else agency_cutoff_year
	var scan_specs: Array = [
		[4, idx_entry["intent_buckets"] as Dictionary, year - _TRANSIENT_INTENT_KEEP_YEARS],
		[3, idx_entry["short_buckets"] as Dictionary, year - mini(eff_ag, _SHORT_RETENTION_LIFE_KEEP_YEARS)],
		[1, idx_entry["agency_buckets"] as Dictionary, ag_scan_cutoff],
	]
	if keep_years > 0:
		scan_specs.append([2, idx_entry["normal_buckets"] as Dictionary, cutoff_year])
	if not use_fn:
		var nat_ag: Dictionary = WorldSimBackend.collect_aged_event_candidates({
			"events_tbl": events_tbl,
			"agency_buckets": idx_entry["agency_buckets"],
			"normal_buckets": idx_entry["normal_buckets"],
			"short_buckets": idx_entry["short_buckets"],
			"intent_buckets": idx_entry["intent_buckets"],
			"player_held": idx_entry["player_held"],
			"year": year,
			"keep_years": keep_years,
			"eff_ag": eff_ag,
			"player_id": player_id,
		})
		if not nat_ag.is_empty():
			nat_ag["scan_specs"] = scan_specs
			nat_ag["native_packed"] = true
			return nat_ag
	var player_held: Dictionary = idx_entry["player_held"] as Dictionary
	var candidates: Array = []
	var has_agency: bool = false
	var has_non_agency: bool = false
	for spec in scan_specs:
		var b_cls: int = int(spec[0])
		var b_dict: Dictionary = spec[1] as Dictionary
		var b_cutoff: int = int(spec[2])
		var empty_years: Array = []
		for y_key in b_dict:
			var y_int: int = int(y_key)
			if y_int >= b_cutoff:
				continue
			var arr: Array = b_dict[y_key] as Array
			var w: int = 0
			for i in arr.size():
				var eid_c: String = arr[i] as String
				var ev_v: Variant = events_tbl.get(eid_c, null)
				if not (ev_v is Dictionary):
					continue
				var ev: Dictionary = ev_v as Dictionary
				var pass_hdr: bool = (
					bool(header_fn.call(ev, year, keep_years, eff_ag, player_id))
					if use_fn
					else is_event_past_retention_and_unprotected_header(ev, year, keep_years, eff_ag, player_id)
				)
				if not pass_hdr:
					if not is_intrinsically_protected_event(ev):
						var held_by_pl: bool = false
						if player_id != "":
							var ev_ppl_v: Variant = ev.get("people", null)
							if ev_ppl_v is Array and (ev_ppl_v as Array).has(player_id):
								player_held[eid_c] = [b_cls, y_int]
								held_by_pl = true
						if not held_by_pl:
							arr[w] = eid_c
							w += 1
					continue
				var ev_type_v: Variant = ev.get("type", "")
				var ev_type: String = ev_type_v as String if ev_type_v is String else str(ev_type_v)
				var data_v: Variant = ev.get("data", null)
				var data: Dictionary = data_v as Dictionary if data_v is Dictionary else {}
				var is_fe: bool = (
					_FAST_PRUNE_AGENCY_TYPES.has(ev_type)
					or _EXPIRING_NEWS_TYPES.has(ev_type)
					or _EXPIRED_NON_NEWS_TICK_TYPES.has(ev_type)
					or _is_expiring_rel_lull_cast_life(ev_type, data)
				)
				if is_fe:
					has_agency = true
				else:
					has_non_agency = true
				candidates.append([eid_c, ev, ev_type, data, is_fe, b_cls, y_int])
				arr[w] = eid_c
				w += 1
			if w == 0:
				empty_years.append(y_key)
			elif w < arr.size():
				arr.resize(w)
		for ey in empty_years:
			b_dict.erase(ey)
	return {
		"candidates": candidates,
		"has_agency": has_agency,
		"has_non_agency": has_non_agency,
		"scan_specs": scan_specs,
	}


## Removes pruned and permanently exempt event ids from scanned age buckets.
static func drop_event_bucket_eids(scan_specs: Array, drop_set: Dictionary) -> void:
	if drop_set.is_empty():
		return
	if WorldSimBackend.is_native_available() and WorldSimBackend.sync_event_index_inc({"drop_specs": scan_specs, "drop_set": drop_set}) > 0:
		return
	for spec in scan_specs:
		var b_dict: Dictionary = spec[1] as Dictionary
		var b_cutoff: int = int(spec[2])
		var empty_ys: Array = []
		for y_key in b_dict:
			if int(y_key) >= b_cutoff:
				continue
			var arr: Array = b_dict[y_key] as Array
			var w: int = 0
			for i in arr.size():
				var eid: String = arr[i] as String
				if not drop_set.has(eid):
					arr[w] = eid
					w += 1
			if w == 0:
				empty_ys.append(y_key)
			elif w < arr.size():
				arr.resize(w)
		for ey in empty_ys:
			b_dict.erase(ey)


## Returns true if [param pid] has an event-intrinsic permanent chronicle/hidden/bio/divine
## event that will never be pruned by S11 (safe for permanent eviction from `_dead_uncompacted`).
static func has_permanent_chronicle_event(db: WorldDB, pid: String) -> bool:
	var ev_ix: Dictionary = db.event_index_view()
	var bucket_v: Variant = ev_ix.get(pid, null)
	if not (bucket_v is Array) or (bucket_v as Array).is_empty():
		return false
	var ev_tbl: Dictionary = db.table_view("events")
	for raw_eid in bucket_v as Array:
		var ev_v: Variant = ev_tbl.get(raw_eid, null)
		if not (ev_v is Dictionary):
			continue
		var ev: Dictionary = ev_v as Dictionary
		var ev_type_v: Variant = ev.get("type", "")
		var ev_type: String = ev_type_v as String if ev_type_v is String else str(ev_type_v)
		if (
			ev_type == "chronicle"
			or ev_type == "hidden"
			or ev_type == "divine_intervention"
		):
			return true
		var data_v: Variant = ev.get("data", null)
		if data_v is Dictionary:
			var data: Dictionary = data_v as Dictionary
			if (
				_is_truthy(data.get("chronicle", false))
				or _is_truthy(data.get("secret", false))
				or _is_truthy(data.get("divine", false))
				or _is_truthy(data.get("tier", null))
				or _is_truthy(data.get("id", null))
			):
				return true
	return false


## Zero-allocation check for whether [param pid] currently has any chronicle/bio/player event.
static func has_chronicle_or_bio_event_fast(db: WorldDB, pid: String, player_id: String) -> bool:
	var ev_ix: Dictionary = db.event_index_view()
	var bucket_v: Variant = ev_ix.get(pid, null)
	if not (bucket_v is Array) or (bucket_v as Array).is_empty():
		return false
	var ev_tbl: Dictionary = db.table_view("events")
	for raw_eid in bucket_v as Array:
		var ev_v: Variant = ev_tbl.get(raw_eid, null)
		if not (ev_v is Dictionary):
			continue
		var ev: Dictionary = ev_v as Dictionary
		var ev_type_v: Variant = ev.get("type", "")
		var ev_type: String = ev_type_v as String if ev_type_v is String else str(ev_type_v)
		if (
			ev_type == "chronicle"
			or ev_type == "hidden"
			or ev_type == "biography"
			or ev_type == "divine_intervention"
		):
			return true
		var data_v: Variant = ev.get("data", null)
		var data: Dictionary = data_v as Dictionary if data_v is Dictionary else {}
		if _FAST_PRUNE_AGENCY_TYPES.has(ev_type) or _EXPIRING_NEWS_TYPES.has(ev_type):
			if (
				_is_truthy(data.get("chronicle", false))
				or _is_truthy(data.get("authored", false))
				or _is_truthy(data.get("secret", false))
				or _is_truthy(data.get("biography", false))
				or _is_truthy(data.get("divine", false))
				or _is_truthy(data.get("tier", null))
				or _is_truthy(data.get("id", null))
			):
				return true
			if player_id != "":
				var ev_people_ag: Variant = ev.get("people", null)
				if ev_people_ag is Array and (ev_people_ag as Array).has(player_id):
					return true
			continue
		if (
			_is_truthy(data.get("chronicle", false))
			or _is_truthy(data.get("authored", false))
			or _is_truthy(data.get("secret", false))
			or _is_truthy(data.get("biography", false))
			or _is_truthy(data.get("divine", false))
			or data.has("tier")
			or data.has("id")
		):
			return true
		if player_id != "":
			var ev_people: Variant = ev.get("people", null)
			if ev_people is Array and (ev_people as Array).has(player_id):
				return true
	return false


## Zero-allocation check for whether [param pid] has any existing tie record in [param db].
static func has_any_tie_fast(db: WorldDB, pid: String) -> bool:
	if not db.is_tie_index_ready():
		return not db.ties_of_any(pid).is_empty()
	var bucket_v: Variant = db.tie_index_view().get(pid, null)
	if not (bucket_v is Dictionary) or (bucket_v as Dictionary).is_empty():
		return false
	var ties_tbl: Dictionary = db.table_view("ties")
	for rid in bucket_v as Dictionary:
		if ties_tbl.get(rid, null) is Dictionary:
			return true
	return false


## Returns true if a non-agency event is permanently exempt solely from immutable person flags
## (`is_player`, `prior_player`, `prior_life`, `was_player`, `divine_touched`,
## `has_ledger_or_biography_milestone`, `met_player`, `cast_key`, `fixed`).
static func is_event_permanently_exempt_by_person(
	ev: Dictionary, is_fast_or_exp: bool, people_tbl: Dictionary
) -> bool:
	var ev_ppl_v: Variant = ev.get("people", null)
	if not (ev_ppl_v is Array):
		return false
	for raw_pid in ev_ppl_v as Array:
		var spid: String = raw_pid as String if raw_pid is String else str(raw_pid)
		if spid == "":
			continue
		var prec_v: Variant = people_tbl.get(spid, null)
		if not (prec_v is Dictionary):
			continue
		var prec: Dictionary = prec_v as Dictionary
		if (
			bool(prec.get("is_player", false))
			or bool(prec.get("prior_player", false))
			or bool(prec.get("prior_life", false))
			or bool(prec.get("was_player", false))
		):
			return true
		if not is_fast_or_exp and (
			bool(prec.get("divine_touched", false))
			or bool(prec.get("has_ledger_or_biography_milestone", false))
			or str(prec.get("cast_key", "")) != ""
			or bool(prec.get("fixed", false))
			or bool(prec.get("met_player", false))
		):
			return true
	return false


## Returns the exact living wild Spirit Beast count for [param db] in O(|beasts| + |new_people|)
## after initial scan, falling back to a full [method WorldDB.living_raw] scan when [param force_rescan]
## is true or if non-sequential writes/removals occurred.
static func count_living_wild_beasts(db: WorldDB, force_rescan: bool = false) -> int:
	register_evictor()
	var db_id: int = db.get_instance_id()
	var people_tbl: Dictionary = db.table_view("people")
	var cur_next_id: int = db.next_id_of("people")
	var cur_count: int = people_tbl.size()
	var entry: Dictionary
	var need_rebuild: bool = force_rescan
	if not need_rebuild:
		var hit_v: Variant = _wild_beast_idx_by_db.get(db_id, null)
		if not (hit_v is Dictionary):
			need_rebuild = true
		else:
			entry = hit_v as Dictionary
			var wr_v: Variant = entry.get("ref", null)
			var last_next: int = int(entry.get("last_next_id", -1))
			var last_cnt: int = int(entry.get("last_count", -1))
			if (
				not (wr_v is WeakRef)
				or not is_same((wr_v as WeakRef).get_ref(), db)
				or cur_next_id < last_next
				or cur_count != last_cnt + (cur_next_id - last_next)
			):
				need_rebuild = true
	if not need_rebuild:
		var beast_ids: Dictionary = entry["beast_ids"] as Dictionary
		var last_next_id: int = int(entry["last_next_id"])
		var ok_inc: bool = true
		for n_id in range(last_next_id, cur_next_id):
			var pid: String = "p" + str(n_id)
			var pv: Variant = people_tbl.get(pid, null)
			if not (pv is Dictionary):
				ok_inc = false
				break
			var pd: Dictionary = pv as Dictionary
			if bool(pd.get("is_beast", false)) and bool(pd.get("alive", false)):
				beast_ids[pid] = true
		if ok_inc:
			var stale: Array = []
			var wild_count: int = 0
			for bid in beast_ids:
				var bv: Variant = people_tbl.get(bid, null)
				if not (bv is Dictionary):
					stale.append(bid)
					continue
				var bd: Dictionary = bv as Dictionary
				if not bool(bd.get("alive", false)) or not bool(bd.get("is_beast", false)):
					stale.append(bid)
					continue
				var ow_v: Variant = bd.get("owner_id", null)
				if ow_v == null or (ow_v is String and (ow_v as String).is_empty()) or (not (ow_v is String) and str(ow_v).is_empty()):
					wild_count += 1
			for sbid in stale:
				beast_ids.erase(sbid)
			entry["last_next_id"] = cur_next_id
			entry["last_count"] = cur_count
			return wild_count
	var new_beast_ids: Dictionary = {}
	var total_wild: int = 0
	for p_v in db.living_raw():
		if not (p_v is Dictionary):
			continue
		var p: Dictionary = p_v as Dictionary
		if bool(p.get("alive", false)) and bool(p.get("is_beast", false)):
			var pid_s: String = str(p.get("id", ""))
			if pid_s != "":
				new_beast_ids[pid_s] = true
			var ow_v2: Variant = p.get("owner_id", null)
			if ow_v2 == null or (ow_v2 is String and (ow_v2 as String).is_empty()) or (not (ow_v2 is String) and str(ow_v2).is_empty()):
				total_wild += 1
	_prune_weak_map(_wild_beast_idx_by_db, _MAX_DB_ENTRIES)
	_wild_beast_idx_by_db[db_id] = {
		"ref": weakref(db),
		"last_next_id": cur_next_id,
		"last_count": cur_count,
		"beast_ids": new_beast_ids,
	}
	return total_wild


## Registers a newly spawned living beast id in the incremental beast tracker if active.
static func note_spawned_beast(db: WorldDB, pid: String) -> void:
	if db == null or pid == "":
		return
	var hit_v: Variant = _wild_beast_idx_by_db.get(db.get_instance_id(), null)
	if hit_v is Dictionary:
		var entry: Dictionary = hit_v as Dictionary
		var wr_v: Variant = entry.get("ref", null)
		if wr_v is WeakRef and is_same((wr_v as WeakRef).get_ref(), db):
			(entry["beast_ids"] as Dictionary)[pid] = true


## Returns cached sorted `{places, weights}` for [method replenish_wild_beasts] without
## rescanning or re-sorting all places every pass.
static func cached_wild_places(
	db: WorldDB, wild_kinds: Array, preferred_kinds: Array
) -> Dictionary:
	register_evictor()
	var db_id: int = db.get_instance_id()
	var places_tbl: Dictionary = db.table_view("places")
	var p_ver: int = db.places_version()
	var n_pl: int = places_tbl.size()
	var hit_v: Variant = _wild_places_by_db.get(db_id, null)
	if hit_v is Dictionary:
		var hd: Dictionary = hit_v as Dictionary
		var wr_v: Variant = hd.get("ref", null)
		if (
			wr_v is WeakRef
			and is_same((wr_v as WeakRef).get_ref(), db)
			and int(hd.get("p_ver", -1)) == p_ver
			and int(hd.get("n_pl", -1)) == n_pl
			and hd.get("wk") == wild_kinds
			and hd.get("pk") == preferred_kinds
		):
			return hd["out"] as Dictionary
	var h_cnt: int = 0
	var h_sig: int = 0
	var idx_p: int = 0
	for pk in places_tbl:
		idx_p += 1
		var p_v: Variant = places_tbl[pk]
		if p_v is Dictionary and bool((p_v as Dictionary).get("hidden", false)):
			h_cnt += 1
			h_sig = (h_sig * 31 + idx_p) & 0x3fffffff
	if hit_v is Dictionary:
		var hd2: Dictionary = hit_v as Dictionary
		var wr_v2: Variant = hd2.get("ref", null)
		if (
			wr_v2 is WeakRef
			and is_same((wr_v2 as WeakRef).get_ref(), db)
			and int(hd2.get("n_pl", -1)) == n_pl
			and int(hd2.get("h_cnt", -1)) == h_cnt
			and int(hd2.get("h_sig", -1)) == h_sig
			and hd2.get("wk") == wild_kinds
			and hd2.get("pk") == preferred_kinds
		):
			hd2["p_ver"] = p_ver
			return hd2["out"] as Dictionary
	var wild_places: Array = []
	for pk in places_tbl:
		var pl_v: Variant = places_tbl[pk]
		if not (pl_v is Dictionary):
			continue
		var pl: Dictionary = pl_v as Dictionary
		if bool(pl.get("hidden", false)):
			continue
		var pk_s: String = str(pl.get("kind", pl.get("type", "")))
		if pk_s in wild_kinds:
			wild_places.append(pl)
	if wild_places.is_empty():
		for pk in places_tbl:
			var pl_v2: Variant = places_tbl[pk]
			if pl_v2 is Dictionary and not bool((pl_v2 as Dictionary).get("hidden", false)):
				wild_places.append(pl_v2)
	wild_places.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool: return str(a.get("id", "")) < str(b.get("id", ""))
	)
	var wild_weights: Array = []
	wild_weights.resize(wild_places.size())
	for wi in wild_places.size():
		var wpk: String = str(
			(wild_places[wi] as Dictionary).get("kind", (wild_places[wi] as Dictionary).get("type", ""))
		)
		wild_weights[wi] = 2.0 if wpk in preferred_kinds else 1.0
	var out := {"places": wild_places, "weights": wild_weights}
	_prune_weak_map(_wild_places_by_db, _MAX_DB_ENTRIES)
	_wild_places_by_db[db_id] = {
		"ref": weakref(db),
		"p_ver": p_ver,
		"n_pl": n_pl,
		"h_cnt": h_cnt,
		"h_sig": h_sig,
		"wk": wild_kinds,
		"pk": preferred_kinds,
		"out": out,
	}
	return out


## Returns cached courtship-arc protected cast keys for [param gd].
static func courtship_arc_keys(gd: GameData, base_keys: Dictionary) -> Dictionary:
	if gd == null:
		return base_keys.duplicate()
	var gid: int = gd.get_instance_id()
	if gd.is_frozen():
		var hit_v: Variant = _courtship_keys_by_gd.get(gid, null)
		if hit_v is Dictionary:
			var hd: Dictionary = hit_v as Dictionary
			var wr_v: Variant = hd.get("ref", null)
			if wr_v is WeakRef and is_same((wr_v as WeakRef).get_ref(), gd):
				return hd["keys"] as Dictionary
	var out: Dictionary = base_keys.duplicate()
	var cle: Dictionary = gd.file("cast_life_events")
	for raw_arc in Array(cle.get("courtship_arcs", [])):
		if not (raw_arc is Dictionary):
			continue
		var arc: Dictionary = raw_arc as Dictionary
		for ak in ["actor_a", "actor_b"]:
			var ck: String = str(arc.get(ak, "")).strip_edges()
			if ck != "":
				out[ck] = true
	if gd.is_frozen():
		_prune_weak_map(_courtship_keys_by_gd, _MAX_GD_ENTRIES)
		_courtship_keys_by_gd[gid] = {"ref": weakref(gd), "keys": out}
	return out


## Sorts person dictionaries by ascending `str(p.get("id", ""))` using native C++ String sort.
static func sort_people_by_id(people: Array) -> Array:
	var n: int = people.size()
	if n <= 1:
		return people
	var pids := PackedStringArray()
	pids.resize(n)
	var by_id: Dictionary = {}
	for i in n:
		var p: Dictionary = people[i] as Dictionary
		var pid: String = str(p.get("id", ""))
		pids[i] = pid
		by_id[pid] = p
	pids.sort()
	var out: Array = []
	out.resize(n)
	for i in n:
		out[i] = by_id[pids[i]]
	return out


## Zero-closure fast intake claim filler equivalent to [method SectAdmission.fill_claims]
## for [method WorldTickerDemographics.intake], preserving identical admission tests,
## scoring formula, and ascending `id` tie-breaking.
static func fill_intake_claims(
	gd: GameData,
	db: WorldDB,
	active_sects: Array,
	claims: Dictionary,
	pool: Array
) -> Dictionary:
	var n: int = pool.size()
	var pids := PackedStringArray()
	pids.resize(n)
	var lcs: Array[LinhCan] = []
	lcs.resize(n)
	var tps: Array[Dictionary] = []
	tps.resize(n)
	var bp_terr := PackedStringArray()
	var bp_holder := PackedStringArray()
	var bp_sect := PackedStringArray()
	var bp_prov := PackedStringArray()
	var bp_reg := PackedStringArray()
	var has_bp := PackedByteArray()
	bp_terr.resize(n)
	bp_holder.resize(n)
	bp_sect.resize(n)
	bp_prov.resize(n)
	bp_reg.resize(n)
	has_bp.resize(n)
	var kin_s1 := PackedStringArray()
	var kin_s2 := PackedStringArray()
	kin_s1.resize(n)
	kin_s2.resize(n)
	var any_kin: bool = false
	for i in n:
		var cp: Dictionary = pool[i] as Dictionary
		pids[i] = str(cp.get("id", ""))
		var lc_raw: Variant = cp.get("linh_can", null)
		lcs[i] = lc_raw as LinhCan if lc_raw is LinhCan else (LinhCan.from_dict(lc_raw) if lc_raw is Dictionary else LinhCan.new())
		var tp_raw: Variant = cp.get("thien_phu", {})
		tps[i] = tp_raw as Dictionary if tp_raw is Dictionary else {}
		var bp_id_c: String = str(cp.get("birthplace", cp.get("location_id", "")))
		if bp_id_c != "":
			var bp_r: Dictionary = db.peek_record("places", bp_id_c)
			if not bp_r.is_empty():
				has_bp[i] = 1
				bp_terr[i] = str(bp_r.get("territory", ""))
				bp_holder[i] = str(bp_r.get("holder", ""))
				bp_sect[i] = str(bp_r.get("sect_id", ""))
				bp_prov[i] = str(bp_r.get("province_id", ""))
				bp_reg[i] = str(bp_r.get("region_id", ""))
		var par_id_c: String = str(cp.get("parent_id", ""))
		if par_id_c != "":
			var par_r: Dictionary = db.peek_record("people", par_id_c)
			if not par_r.is_empty():
				var ps1: String = str(par_r.get("sect_id", "")) if bool(par_r.get("alive", false)) else ""
				var ps2: String = ""
				var gp_id_c: String = str(par_r.get("parent_id", ""))
				if gp_id_c != "":
					var gp_r: Dictionary = db.peek_record("people", gp_id_c)
					if not gp_r.is_empty() and bool(gp_r.get("alive", false)):
						ps2 = str(gp_r.get("sect_id", ""))
				if ps1 != "" or ps2 != "":
					kin_s1[i] = ps1
					kin_s2[i] = ps2
					any_kin = true

	var c: Dictionary = gd.file("sects_members").get("admission", {})
	var min_p: float = float(c.get("admit_min", 30))
	var var_bonus: float = float(c.get("variant_bonus", 100))
	var kin_bonus: float = float(c.get("kin_bonus", 1000))
	var home_bonus: float = float(c.get("home_bonus", 500))
	var lineage_cache: Dictionary = get_lineage_lookup(gd)
	var admitted: Dictionary = {}
	var taken := PackedByteArray()
	taken.resize(n)
	var remaining: int = n

	for s_v in active_sects:
		var sect: Dictionary = s_v as Dictionary
		var sid: String = str(sect.id)
		var picked: Array = []
		admitted[sid] = picked
		var want: int = int(claims.get(sid, 0))
		if want <= 0 or remaining <= 0:
			continue
		var meta: Dictionary = sect_admission_meta(gd, sect, lineage_cache)
		var no_lean: bool = bool(meta["no_lean"])
		var bases: PackedStringArray = meta["bases"]
		var vars: PackedStringArray = meta["vars"]
		var talent: String = str(meta["talent"])
		var rec_kin: bool = bool(meta["rec_kin"]) and any_kin
		var is_great: bool = str(sect.get("kind", "")) == "great"
		var reg_set: Dictionary = {}
		var hq_prov: String = ""
		var lord_id: String = ""
		var s_reg: String = ""
		if is_great:
			for r_id in Array(sect.get("regions", [])):
				reg_set[str(r_id)] = true
		else:
			var hq_id_s: String = str(sect.get("hq_place_id", ""))
			if hq_id_s != "":
				var hq_r: Dictionary = db.peek_record("places", hq_id_s)
				if not hq_r.is_empty():
					hq_prov = str(hq_r.get("province_id", ""))
			lord_id = str(sect.get("lord_id", ""))
			s_reg = str(sect.get("region_id", ""))

		var top_idx := PackedInt32Array()
		var top_sc := PackedFloat64Array()
		var top_pid := PackedStringArray()
		var top_cap: int = mini(want, remaining)
		top_idx.resize(top_cap)
		top_sc.resize(top_cap)
		top_pid.resize(top_cap)
		var top_len: int = 0
		for i in n:
			if taken[i] == 1:
				continue
			var q: float = 0.0
			if no_lean:
				q = float(tps[i].get(talent, 0.0)) if talent != "" else 0.0
			else:
				var lc_i: LinhCan = lcs[i]
				if lc_i == null:
					continue
				var els: Dictionary = lc_i.elements
				var vmap: Dictionary = lc_i.variants
				var rmap: Dictionary = lc_i.road
				var has_road: bool = not rmap.is_empty()
				var passed: bool = false
				var has_v: bool = false
				var best_v: float = 0.0
				for vs in vars:
					var vp: float = 0.0
					var owns_v: bool = false
					if vmap.has(vs):
						owns_v = true
						vp = float(vmap[vs]) + (float(rmap.get(vs, 0.0)) if has_road else 0.0)
					elif els.has(vs):
						owns_v = true
						vp = float(els[vs]) + (float(rmap.get(vs, 0.0)) if has_road else 0.0)
					if owns_v:
						if vp > 0.0:
							passed = true
						if not has_v or vp > best_v:
							best_v = vp
							has_v = true
				var best_b: float = 0.0
				for bs in bases:
					if els.has(bs):
						var bp: float = float(els[bs]) + (float(rmap.get(bs, 0.0)) if has_road else 0.0)
						if bp >= min_p:
							passed = true
						if bp > best_b:
							best_b = bp
					elif vmap.has(bs):
						var bp2: float = float(vmap[bs]) + (float(rmap.get(bs, 0.0)) if has_road else 0.0)
						if bp2 >= min_p:
							passed = true
						if bp2 > best_b:
							best_b = bp2
				if not passed:
					continue
				q = (var_bonus + best_v) if has_v else best_b
			var sc: float = q
			if rec_kin and (kin_s1[i] == sid or kin_s2[i] == sid):
				sc += kin_bonus
			if has_bp[i] == 1:
				var is_home: bool = false
				if is_great:
					is_home = bp_terr[i] == sid or reg_set.has(bp_reg[i])
				elif bp_holder[i] == sid or bp_sect[i] == sid or bp_terr[i] == sid:
					is_home = true
				elif hq_prov != "":
					is_home = bp_prov[i] == hq_prov
				elif lord_id != "" and bp_terr[i] == lord_id and bp_reg[i] == s_reg:
					is_home = true
				else:
					is_home = s_reg != "" and bp_reg[i] == s_reg
				if is_home:
					sc += home_bonus
			var pid_i: String = pids[i]
			if top_len == top_cap:
				var last_sc: float = top_sc[top_len - 1]
				if sc < last_sc or (sc == last_sc and pid_i >= top_pid[top_len - 1]):
					continue
			else:
				top_len += 1
			var pos: int = top_len - 1
			while pos > 0:
				var prev_sc: float = top_sc[pos - 1]
				if sc > prev_sc or (sc == prev_sc and pid_i < top_pid[pos - 1]):
					top_idx[pos] = top_idx[pos - 1]
					top_sc[pos] = prev_sc
					top_pid[pos] = top_pid[pos - 1]
					pos -= 1
				else:
					break
			top_idx[pos] = i
			top_sc[pos] = sc
			top_pid[pos] = pid_i
		for k in top_len:
			var idx: int = top_idx[k]
			taken[idx] = 1
			remaining -= 1
			picked.append(pool[idx])

	var loose: Array = []
	for i in n:
		if taken[i] == 0:
			loose.append(pool[i])
	return {"admitted": admitted, "loose": loose}


# --- S11 Incremental w_world_ledgers, Tie-Cause Cache & Year-Bucketed Dead Index ----


static func _mark_ledger_person_raw(out: Dictionary, node: Variant) -> int:
	if not (node is Dictionary): return 0
	var added: int = 0
	var d: Dictionary = node as Dictionary
	for k in d:
		if _LEDGER_PERSON_SCALAR_KEYS.has(k):
			var v: Variant = d[k]
			if v != null:
				var sv: String = v as String if v is String else str(v)
				if sv != "" and not out.has(sv): out[sv] = true; added += 1
		elif _LEDGER_PERSON_ARRAY_KEYS.has(k):
			var av: Variant = d[k]
			if av is Array:
				for raw_id in av as Array:
					if raw_id != null:
						var sv: String = raw_id as String if raw_id is String else str(raw_id)
						if sv != "" and not out.has(sv): out[sv] = true; added += 1
	return added


## Returns a WeakRef-guarded incremental index over `world:w_world_ledgers` (`raw_person_ids`,
## `artifact_ids`, `ver`, `shrunk`), delegating to `_PruningFast`.
static func sync_ledger_index(db: WorldDB) -> Dictionary:
	register_evictor()
	return _PruningFast.sync_ledger_index_fast(db, _ledger_idx_by_db)


## Populates [param out] with live `people` IDs referenced by `w_world_ledgers` via the incremental index.
static func collect_world_ledger_person_ids(db: WorldDB, out: Dictionary, ledger_st_opt: Dictionary = {}) -> int:
	var st: Dictionary = ledger_st_opt if not ledger_st_opt.is_empty() else sync_ledger_index(db)
	var raw_pids: Dictionary = st["raw_person_ids"] as Dictionary
	if not raw_pids.is_empty():
		var people_tbl: Dictionary = db.table_view("people")
		if not people_tbl.is_empty():
			for sv in raw_pids:
				if people_tbl.has(sv):
					out[sv] = true
	return int(st["ver"])


## Fast equivalent of `WorldDB.collect_active_arc_item_refs()` reusing the cached ledger artifact index.
static func collect_active_arc_item_refs_fast(db: WorldDB) -> Dictionary:
	var out: Dictionary = (sync_ledger_index(db)["artifact_ids"] as Dictionary).duplicate()
	var arc_only: Dictionary = _PruningFast.collect_active_arc_only_item_refs(db)
	for ak in arc_only:
		out[ak] = true
	return out


static func _mark_cause_event(out: Dictionary, node: Variant) -> void:
	if node is Dictionary and not (node as Dictionary).is_empty():
		_PruningFast._mark_cause_node_iter(out, node as Dictionary)


## Returns cached tie-cause event IDs keyed by `(db WeakRef, db.ties_version(), ties_tbl.size())`.
static func get_tie_cause_events(db: WorldDB) -> Dictionary:
	register_evictor()
	return _PruningFast.get_tie_cause_events_fast(db, _tie_causes_by_db)


## Selectively restores only `tie_held` events whose tie cause disappeared.
static func sync_tie_held_selective(db: WorldDB, idx_entry: Dictionary) -> Dictionary:
	register_evictor()
	return _PruningFast.sync_tie_held_selective(db, idx_entry, _tie_causes_by_db)


## Synchronizes and returns the per-WorldDB year-bucketed `_dead_uncompacted` index state.
static func sync_dead_index(
	db: WorldDB, dead_uncompacted: Dictionary, year: int, retain_full_years: int, dead_cast_retain: int, player_id: String
) -> Dictionary:
	register_evictor()
	return _PruningFast.sync_dead_index_pinned(
		db, _dead_idx_by_db, _event_idx_by_db, dead_uncompacted, year, retain_full_years, dead_cast_retain, player_id, sync_ledger_index(db), {}
	)


## Synchronizes the pinned per-WorldDB dead index reusing a precomputed `ledger_st` and `obs_watched_ids`.
static func sync_dead_index_pinned(
	db: WorldDB, dead_uncompacted: Dictionary, year: int, retain_full_years: int, dead_cast_retain: int, player_id: String, ledger_st: Dictionary, obs_watched_ids: Dictionary
) -> Dictionary:
	register_evictor()
	return _PruningFast.sync_dead_index_pinned(
		db, _dead_idx_by_db, _event_idx_by_db, dead_uncompacted, year, retain_full_years, dead_cast_retain, player_id, ledger_st, obs_watched_ids
	)
