extends RefCounted
## S11 Spring-only dead-stranger compaction, historical auction pruning,
## and non-news event pruning (`ADR-0014` Rule 19) for [WorldTicker].

const _MarketAuctions = preload("res://src/gameplay/economy/market_auctions.gd")
const _PruningIndex = preload("res://src/gameplay/world/world_pruning_index.gd")
const _PruningFast = preload("res://src/gameplay/world/world_pruning_fast.gd")
const _TRANSIENT_INTENT_EVENT_TYPES := {
	"milestone_intent": true,
}
const _NON_TIE_CAUSE_EVENT_TYPES := {
	"milestone_intent": true,
	"milestone_outcome": true,
	"trait_shift": true,
	"lineage_founded": true,
	"tick_item_decay": true,
	"sect_works": true,
	"province_blight": true,
	"province_raid": true,
	"province_beast_tide": true,
}
const _TRANSIENT_INTENT_KEEP_YEARS := 1
const _LETHAL_OR_GLOBAL_TIE_CAUSE_TYPES := {
	"tick_duel_kill": true,
	"tick_death": true,
	"npc_agency_death": true,
	"arc_duel": true,
	"arc_climax": true,
	"arc_resolved": true,
}
const _SHORT_RETENTION_LIFE_EVENT_TYPES := {
	"milestone_outcome": true,
	"trait_shift": true,
	"lineage_founded": true,
}
const _SHORT_RETENTION_LIFE_KEEP_YEARS := 2
const _ROUTINE_COLOC_DUEL_KEEP_YEARS := 2
const _FAST_PRUNE_AGENCY_EVENT_TYPES := {
	"npc_agency": true,
	"arc_seeded": true,
	"arc_stage": true,
	"arc_stage_advance": true,
	"arc_duel": true,
	"arc_climax": true,
	"arc_resolved": true,
	"arc_aborted": true,
	"arc_fallback": true,
	"arc_fallback_resolved": true,
	"coloc_duel": true,
	"npc_agency_death": true,
	"tie_formed": true,
	"tie_end": true,
	"npc_event": true,
	"province_blight": true,
	"province_raid": true,
	"province_beast_tide": true,
	"sect_works": true,
	"tick_item_decay": true,
	"milestone_intent": true,
	"milestone_outcome": true,
	"trait_shift": true,
	"lineage_founded": true,
}
const _EXPIRING_NEWS_EVENT_TYPES := {
	"npc_event": true,
	"auction_announced": true,
	"auction_settled": true,
	"tie_end": true,
	"sect_feud": true,
	"sect_pact": true,
	"sect_treaty_signed": true,
	"sect_war_battle": true,
}
const _EXPIRED_NON_NEWS_TICK_EVENT_TYPES := {
	"tick_death": true,
	"tick_duel_kill": true,
	"tick_duel": true,
	"tick_npc_marriage": true,
	"tick_item_decay": true,
}
const _DEAD_CAST_RETAIN_YEARS := 20
const _DEAD_CAST_MAX_MEMORIES := 8
const _EXPIRED_FOLLOWUP_GRACE_SEASONS := 40
const _EXPIRED_PACING_KEEP_SEASONS := 200
const _EXPIRED_SEASON_COUNTS_KEEP := 8
const _OBSERVER_ARCHIVED_EVENTS_CAP := 256
const _LIVING_NPC_UNEQUIPPED_CAP := 1
const _LIVING_CAST_UNEQUIPPED_CAP := 3
const _S11_SHARD_BUCKETS := 4
const _S11_SHARD_MIN_SIZE := 64
const _DEAD_CAST_STRIP_KEYS: PackedStringArray = [
	"techniques",
	"main_tech",
	"aux_tech",
	"second_tech",
	"tree_nodes",
	"tree_points",
	"tree_baseline",
	"side_tree_ranks",
	"capabilities",
	"way_nodes_open",
	"diagram",
	"diagram_preset_foreseen",
	"diagram_preset_ambush",
	"known_diagrams",
	"known_blueprints",
	"known_talisman_patterns",
	"linh_can",
	"thien_phu",
	"npc_traits",
	"traits",
	"tie_rows",
	"agent",
	"skills",
	"formations",
	"beasts",
	"insect_colonies",
	"equipped",
	"equip_slots",
	"talisman_pouch",
	"slotted_talismans",
	"slotted_phu_bao",
	"sealing_job",
	"sealing_exhaustion_seasons",
	"pill_uses",
	"visited",
	"bt_fate",
	"stone_boost",
	"estate_at_death",
	"power",
	"tu_vi",
	"max_tu_vi",
	"bare_attempts",
	"failed_pills",
	"talisman_used",
	"attempt_log",
	"has_insight",
	"cap_used",
	"fight_meters",
	"interaction_buffs",
	"tribulation_buffs",
	"quest_boons",
	"active_visits",
	"interaction_flags",
	"heart_demon_used",
	"season_time_used",
	"last_talk_season",
	"blink_year",
	"quest_gain_total_w",
	"milestone_cult_bonus",
	"milestone_forged",
	"milestone_founded_clan",
	"last_trait_shift_season",
	"quest_tree_points_used",
	"met_list",
	"gp_st_season",
	"gp_st_raw_used",
	"gp_access_toggles",
	"natal_item_id",
	"natal_paused",
	"natal_base_seasons",
	"natal_anchor_season",
	"natal_seasons",
	"vitality",
	"linh_thach",
	"level_peak",
	"dao_do_masteries",
	"dan_doc",
	"tam_ma",
	"lifespan_bonus",
	"home_id",
	"secret",
	"secrets",
	"wants",
]
const _CLOSED_QUEST_STATUSES := {
	"completed": true,
	"failed": true,
	"expired": true,
	"abandoned": true,
	"cancelled": true,
}
const _PRIOR_PLAYER_LIST_KEYS: PackedStringArray = ["prior_player_ids", "prior_lives", "lives"]
const _PROTECTED_WORLD_KEYS: PackedStringArray = ["w_meta", "w_codex", "w_lives", "codex"]
const _QUEST_PERSON_KEYS: PackedStringArray = ["offerer_id", "target_id", "npc_id", "root_id"]
const _EQUIP_SLOT_KEYS: PackedStringArray = ["talisman_pouch", "slotted_talismans", "slotted_phu_bao"]
const _ITEM_PLAYER_OWNER_KEYS: PackedStringArray = [
	"maker_id", "creator_id", "crafter_id", "forger_id", "origin_holder_id", "prev_owner_id", "last_player_owner_id"
]
const _PAST_TIE_ID_KEYS: PackedStringArray = ["id", "person_id", "npc_id", "other", "player_id", "other_id"]
const _EVENT_ACTOR_DATA_KEYS: PackedStringArray = [
	"actor_id",
	"subject_id",
	"target_id",
	"lead_a",
	"lead_b",
	"person_id",
]


## Returns true if [param ev_type] belongs to the S11 fast-prune agency/arc/colocation/tie set.
static func is_fast_prune_agency_event(ev_type: String) -> bool:
	return _FAST_PRUNE_AGENCY_EVENT_TYPES.has(ev_type)


## Returns true if [param ev_type] has expiring `news` semantics past `keep_years`.
static func is_expiring_news_event(ev_type: String) -> bool:
	return _EXPIRING_NEWS_EVENT_TYPES.has(ev_type)


## Returns true if [param ev_type] uses the S11 fast-prune or expiring-news pruning branch.
static func is_fast_or_expiring_event(ev_type: String) -> bool:
	return _FAST_PRUNE_AGENCY_EVENT_TYPES.has(ev_type) or _EXPIRING_NEWS_EVENT_TYPES.has(ev_type)


## Extracts a person id string from a `w_observer_state` watchlist or memorial entry.
static func extract_observer_person_id(entry: Variant) -> String:
	if entry is Dictionary:
		var ed: Dictionary = entry as Dictionary
		return str(ed.get("pid", ed.get("person_id", ed.get("id", "")))).strip_edges()
	return str(entry).strip_edges()


## Collects person ids listed in `world:w_observer_state` (`watchlist_npcs` and `memorials`).
static func collect_observer_state_watched_ids(world_view: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	var obs_v: Variant = world_view.get("w_observer_state", null)
	if obs_v is Dictionary:
		var obs: Dictionary = obs_v as Dictionary
		for list_key in ["watchlist_npcs", "memorials"]:
			var entries_v: Variant = obs.get(list_key, null)
			if entries_v is Array:
				for raw_entry in entries_v as Array:
					var eid: String = extract_observer_person_id(raw_entry)
					if eid != "":
						out[eid] = true
			elif entries_v is Dictionary:
				for k in entries_v as Dictionary:
					var eid: String = str(k).strip_edges()
					if eid != "":
						out[eid] = true
	return out
const DEAD_CAST_RETAIN_FULL_YEARS: int = 40
const S11_LOST_CLUTTER_KEEP_YEARS: int = 10
const S11_MAX_LIVING_NPC_ITEMS: int = 20
const _STUB_KEEP_KEYS: PackedStringArray = [
	"id",
	"name",
	"alive",
	"gender",
	"is_beast",
	"nickname",
	"species",
	"family_id",
	"clan_id",
	"cast_key",
	"cast_id",
	"fixed",
	"realm",
	"realm_index",
	"peak_realm_index",
	"stage",
	"sect_id",
	"sect_rank",
	"authored_rank",
	"age",
	"born_year",
	"birthplace",
	"death_year",
	"died_year",
	"death_season",
	"died_season",
	"death_cause",
	"killer_id",
	"killer",
	"heir_id",
	"heir",
	"location_id",
	"home_id",
	"death_place_id",
	"created_by",
	"parent_id",
	"co_parent_id",
	"master_id",
	"dao_lineage_id",
	"breakthrough_ages",
	"hoa_than_root_tier",
	"ever_joined_sect",
	"player_milestones",
	"has_ledger_or_biography_milestone",
]


## O(1) allocation-free deterministic shard bucket in `[0, shard_count - 1]` for a person id
## (identical across Native, GDScript, and save/reload; NEVER reads `observer_watched`).
static func _pid_shard_bucket(pid: String, shard_count: int = _S11_SHARD_BUCKETS) -> int:
	if shard_count <= 1 or pid.is_empty():
		return 0
	var n_len: int = pid.length()
	if n_len >= 2 and pid.unicode_at(0) == 112:  # 'p' + integer suffix (standard "p1234" IDs)
		var val: int = 0
		var all_digits: bool = true
		for i in range(1, n_len):
			var c: int = pid.unicode_at(i)
			if c >= 48 and c <= 57:
				val = val * 10 + (c - 48)
			else:
				all_digits = false
				break
		if all_digits:
			return posmod(val, shard_count)
	var acc: int = 2166136261
	for i in n_len:
		acc = ((acc ^ pid.unicode_at(i)) * 16777619) & 0x7FFFFFFF
	return posmod(acc, shard_count)


static func _get_s11_ledger_idx(db: WorldDB, s11_ctx: Dictionary) -> Dictionary:
	if s11_ctx.has("ledger_idx"):
		return s11_ctx["ledger_idx"] as Dictionary
	var lidx: Dictionary = _PruningIndex.sync_ledger_index(db)
	if not s11_ctx.is_empty():
		s11_ctx["ledger_idx"] = lidx
	return lidx


static func _get_obs_watched_ids(db: WorldDB, s11_ctx: Dictionary) -> Dictionary:
	if s11_ctx.has("obs_watched_ids"):
		return s11_ctx["obs_watched_ids"] as Dictionary
	var obs_ids: Dictionary = collect_observer_state_watched_ids(db.table_view("world"))
	if not s11_ctx.is_empty():
		s11_ctx["obs_watched_ids"] = obs_ids
	return obs_ids


static func _get_s11_protected_entities(
	db: WorldDB,
	player_id: String,
	tick_met_set: Dictionary,
	past_ties: Array,
	protected_person_ids: Dictionary,
	s11_ctx: Dictionary
) -> Dictionary:
	if s11_ctx.has("protected_entities"):
		return s11_ctx["protected_entities"] as Dictionary
	var lidx: Dictionary = _get_s11_ledger_idx(db, s11_ctx)
	var ledger_pids: Dictionary = {}
	var pe: Dictionary = _collect_protected_entities(
		db, player_id, tick_met_set, past_ties, protected_person_ids, true, ledger_pids, lidx
	)
	s11_ctx["protected_entities"] = pe
	s11_ctx["ledger_person_ids"] = ledger_pids
	return pe


static func _has_durable_milestones(p: Dictionary) -> bool:
	var pm: Variant = p.get("player_milestones", null)
	return (
		(pm is Dictionary and not (pm as Dictionary).is_empty())
		or int(p.get("hoa_than_root_tier", 0)) > 0
		or bool(p.get("has_ledger_or_biography_milestone", false))
	)


static func _add_met_list(out: Dictionary, rec_v: Variant) -> void:
	if not (rec_v is Dictionary):
		return
	var ml_v: Variant = (rec_v as Dictionary).get("met_list", null)
	if ml_v is Array:
		for mid in ml_v as Array:
			var sm: String = str(mid)
			if sm != "":
				out[sm] = true


static func _add_scopes(out: Dictionary, rec: Dictionary) -> void:
	var sc: Variant = rec.get("scopes", null)
	if sc is Dictionary:
		for sk in sc as Dictionary:
			var sv: String = str((sc as Dictionary)[sk])
			if sv != "":
				out[sv] = true


static func _is_event_chronicle_or_bio(ev: Dictionary, player_id: String) -> bool:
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
	if (
		_FAST_PRUNE_AGENCY_EVENT_TYPES.has(ev_type)
		or _EXPIRING_NEWS_EVENT_TYPES.has(ev_type)
		or _EXPIRED_NON_NEWS_TICK_EVENT_TYPES.has(ev_type)
		or _is_expiring_rel_lull_cast_life(ev_type, data)
	):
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
		return false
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


static func _collect_chronicle_or_bio_people_fast(db: WorldDB, player_id: String) -> Dictionary:
	var out: Dictionary = {}
	var events_tbl: Dictionary = db.table_view("events")
	for ek in events_tbl:
		var ev_v: Variant = events_tbl[ek]
		if not (ev_v is Dictionary):
			continue
		var ev: Dictionary = ev_v as Dictionary
		var ev_ppl_v: Variant = ev.get("people", null)
		if not (ev_ppl_v is Array) or (ev_ppl_v as Array).is_empty():
			continue
		if not _is_event_chronicle_or_bio(ev, player_id):
			continue
		for raw_p in ev_ppl_v as Array:
			var sp: String = raw_p as String if raw_p is String else str(raw_p)
			if sp != "":
				out[sp] = true
	return out


static func _has_chronicle_or_biography_event(db: WorldDB, pid: String, player_id: String) -> bool:
	if not db.has_events(pid):
		return false
	for ev in db.events_of(pid):
		if _is_event_chronicle_or_bio(ev, player_id):
			return true
	return false


static func _is_discoverable_treasure_item(db: WorldDB, item: Dictionary, iid: String) -> bool:
	if bool(item.get("discoverable", false)):
		return true
	var cb: String = str(item.get("created_by", "")).strip_edges().to_lower()
	if cb == "worldgen" or cb == "history" or cb == "treasure_lost":
		return true
	var src: String = str(item.get("source", "")).strip_edges().to_lower()
	if src == "worldgen" or src == "history" or src == "treasure_lost":
		return true
	if _PruningFast.has_discoverable_event_fast(db, iid):
		return true
	return false


## S11 Spring-only lost map-place clutter purge (> [param lost_keep_years]) and over-cap living NPC
## inventory trimming (> [param max_npc_items]), strictly respecting all economic/design exemptions
## (#103 P0-1, #104 P0-3, #106, #107, #108) with zero MoneyLedger impact.
static func compact_lost_and_hoarded_items(
	db: WorldDB,
	year: int,
	player_id: String = "",
	lost_keep_years: int = S11_LOST_CLUTTER_KEEP_YEARS,
	max_npc_items: int = S11_MAX_LIVING_NPC_ITEMS,
	s11_ctx: Dictionary = {}
) -> int:
	if db == null or db.count("items") == 0:
		return 0
	var lidx: Dictionary = _get_s11_ledger_idx(db, s11_ctx)
	var ledger_art_ids: Dictionary = lidx["artifact_ids"] as Dictionary
	var active_arc_only: Dictionary = _PruningFast.collect_active_arc_only_item_refs(db)
	var perm_exempt: Dictionary = _PruningFast.lost_perm_exempt_map(db)
	var removed_count: int = 0

	# 1. Purge `lost == true` bare map-place (`l*`) non-exempted tier <= 1 clutter older than `lost_keep_years`.
	var lost_to_remove: Array[String] = []
	for item_v in db.lost_items():
		if not (item_v is Dictionary):
			continue
		var item: Dictionary = item_v as Dictionary
		if not bool(item.get("lost", false)):
			continue
		if not item.has("lost_since"):
			var ow0: String = str(item.get("owner_id", ""))
			if ow0 == "" or ow0.contains(":") or db.table_of(ow0) != "places":
				continue
			item["lost_since"] = year
			continue
		var iid: String = str(item.get("id", ""))
		if iid != "" and perm_exempt.has(iid) and is_same(perm_exempt[iid], item_v):
			continue
		var owner_id: String = str(item.get("owner_id", ""))
		if owner_id == "" or owner_id.contains(":") or db.table_of(owner_id) != "places":
			continue
		if year - int(item.get("lost_since", year)) <= lost_keep_years:
			continue
		if (iid != "" and ledger_art_ids.has(iid)) or WorldDB.is_item_sink_exempt(item, active_arc_only):
			if iid != "" and _PruningFast.is_item_intrinsically_perm_exempt(item):
				perm_exempt[iid] = item_v
			continue
		if _is_discoverable_treasure_item(db, item, iid):
			if iid != "":
				perm_exempt[iid] = item_v
			continue
		var kind: String = str(item.get("kind", ""))
		var eligible_lost: bool = false
		if kind == "artifact" or kind == "cong_phap":
			eligible_lost = int(item.get("tier", 0)) <= 1
		elif kind == "herb" or kind == "material":
			eligible_lost = int(item.get("rarity", 1)) <= 1
		elif kind == "diagram_manual" or kind == "artifact_blueprint":
			eligible_lost = int(item.get("grade", 0)) <= 1
		if not eligible_lost:
			if iid != "":
				perm_exempt[iid] = item_v
			continue
		if iid != "":
			lost_to_remove.append(iid)
	if lost_to_remove.size() > 1:
		lost_to_remove.sort()
	for lid in lost_to_remove:
		if db.has_record("items", lid):
			db.remove("items", lid)
			removed_count += 1

	# 2. Trim over-cap living non-player/non-watched NPCs (> `max_npc_items`) by scrapping ONLY surplus
	# unequipped, non-exempted tier <= 1 starter artifacts / bound == true starter manuals.
	if max_npc_items > 0 and db.count("items") > max_npc_items:
		if not db.is_owner_index_ready():
			db.items_of("__s11_trim_probe__")
		var owner_ix: Dictionary = db.owner_index_view()
		var people_tbl: Dictionary = db.table_view("people")
		var obs_watched_ids: Dictionary = _get_obs_watched_ids(db, s11_ctx)
		var readonly_obs: bool = db.is_readonly_observer_mode()
		var over_cap_pids: Array[String] = []
		for raw_oid in owner_ix:
			var oid: String = str(raw_oid)
			if oid == "" or oid.contains(":"):
				continue
			var omap_v: Variant = owner_ix[raw_oid]
			if not (omap_v is Dictionary) or (omap_v as Dictionary).size() <= max_npc_items:
				continue
			var prec_v: Variant = people_tbl.get(oid, null)
			if not (prec_v is Dictionary):
				continue
			var prec: Dictionary = prec_v as Dictionary
			if not bool(prec.get("alive", false)):
				continue
			if (
				oid == player_id
				or bool(prec.get("is_player", false))
				or bool(prec.get("prior_player", false))
				or bool(prec.get("prior_life", false))
				or bool(prec.get("was_player", false))
			):
				continue
			if not readonly_obs and (bool(prec.get("observer_watched", false)) or obs_watched_ids.has(oid)):
				continue
			over_cap_pids.append(oid)
		if over_cap_pids.size() > 1:
			over_cap_pids.sort()
		for pid in over_cap_pids:
			var p: Dictionary = people_tbl[pid] as Dictionary
			var owned: Array = db.items_of(pid)
			var excess: int = owned.size() - max_npc_items
			if excess <= 0:
				continue
			var equipped_set: Dictionary = {}
			var raw_eq: Variant = p.get("equipped", null)
			if raw_eq is Array:
				for raw_eid in raw_eq as Array:
					var seid: String = str(raw_eid)
					if seid != "":
						equipped_set[seid] = true
			var raw_es: Variant = p.get("equip_slots", null)
			if raw_es is Dictionary:
				for raw_sk in raw_es as Dictionary:
					var ssk: String = str(raw_sk)
					if ssk != "":
						equipped_set[ssk] = true
			var natal_id: String = str(p.get("natal_item_id", ""))
			if natal_id != "":
				equipped_set[natal_id] = true
			var candidates: Array[Dictionary] = []
			for it_v in owned:
				if not (it_v is Dictionary):
					continue
				var it: Dictionary = it_v as Dictionary
				var iid: String = str(it.get("id", ""))
				if iid == "" or equipped_set.has(iid):
					continue
				if (iid != "" and ledger_art_ids.has(iid)) or WorldDB.is_item_sink_exempt(it, active_arc_only):
					continue
				var kind: String = str(it.get("kind", ""))
				if kind == "artifact":
					candidates.append(it)
				elif kind == "cong_phap" and bool(it.get("bound", false)):
					candidates.append(it)
			if candidates.is_empty():
				continue
			if candidates.size() > 1:
				candidates.sort_custom(
					func(a: Dictionary, b: Dictionary) -> bool:
						var ba: int = 0 if bool(a.get("bound", false)) else 1
						var bb: int = 0 if bool(b.get("bound", false)) else 1
						if ba != bb:
							return ba < bb
						var va: float = float(a.get("value", 0.0))
						var vb: float = float(b.get("value", 0.0))
						if va != vb:
							return va < vb
						return str(a.get("id", "")) < str(b.get("id", ""))
				)
			var to_drop: int = mini(excess, candidates.size())
			for i in to_drop:
				var did: String = str(candidates[i].get("id", ""))
				if did != "" and db.has_record("items", did):
					db.remove("items", did)
					removed_count += 1
	return removed_count


## S11 Spring-only dead-stranger compaction: reduces eligible dead strangers to minimal stubs,
## slims eligible long-dead cast/history records, and sweeps mundane dead/unowned/decayed items.
static func compact_dead_strangers(
	db: WorldDB,
	year: int,
	player_id: String,
	retain_full_years: int,
	tick_met_set: Dictionary,
	past_ties: Array,
	protected_person_ids: Dictionary,
	s11_ctx: Dictionary = {},
	lost_decay_years: int = 30,
	run_subpasses: bool = true
) -> int:
	if retain_full_years <= 0:
		return 0
	s11_ctx["player_id"] = player_id
	s11_ctx["tick_met_set"] = tick_met_set
	s11_ctx["past_ties"] = past_ties
	s11_ctx["protected_person_ids"] = protected_person_ids
	db.ensure_dead_index()
	var dead_uncompacted: Dictionary = db.dead_uncompacted_view()
	var compacted_ids: Array = []
	if not dead_uncompacted.is_empty():
		var people_tbl: Dictionary = db.table_view("people")
		var obs_watched_ids: Dictionary = _get_obs_watched_ids(db, s11_ctx)
		var lidx: Dictionary = _get_s11_ledger_idx(db, s11_ctx)
		var ledger_raw_pids: Dictionary = lidx["raw_person_ids"] as Dictionary
		var d_sync: Dictionary = _PruningIndex.sync_dead_index_pinned(
			db, dead_uncompacted, year, retain_full_years, maxi(retain_full_years, _DEAD_CAST_RETAIN_YEARS), player_id, lidx, obs_watched_ids
		)
		var d_st: Dictionary = d_sync["st"] as Dictionary
		var due: Array = d_sync["due"] as Array
		var tie_pinned: Dictionary = d_st["tie_pinned"] as Dictionary
		var ev_pinned: Dictionary = d_st["ev_pinned"] as Dictionary
		var att_obs: Dictionary = d_st["att_obs"] as Dictionary
		var ledger_blocked: Array = d_st["ledger_blocked"] as Array
		var other_blocked: Array = d_st["other_blocked"] as Array
		var candidates: Array = []
		var cand_pids: Array[String] = []
		for raw_pid in due:
			var pid_d: String = raw_pid as String if raw_pid is String else str(raw_pid)
			var rec_v: Variant = people_tbl.get(pid_d, null)
			if not (rec_v is Dictionary):
				db.erase_dead_uncompacted(pid_d)
				continue
			var p: Dictionary = rec_v as Dictionary
			if (
				bool(p.get("alive", true))
				or bool(p.get("compacted", false))
				or bool(p.get("cast_compacted", false))
				or bool(p.get("is_player", false))
			):
				db.erase_dead_uncompacted(pid_d)
				continue
			if bool(p.get("prior_player", false)) or bool(p.get("prior_life", false)) or bool(p.get("was_player", false)):
				continue
			var dy_v: Variant = p.get("death_year", p.get("died_year", null))
			if dy_v == null or not (dy_v is int or dy_v is float):
				(d_st["dy_missing"] as Dictionary)[pid_d] = rec_v
				continue
			if year - int(dy_v) <= retain_full_years:
				continue
			if (
				str(p.get("cast_key", "")) != ""
				or bool(p.get("fixed", false))
				or bool(p.get("history", false))
				or str(p.get("created_by", "")) in ["cast", "history"]
				or bool(p.get("met_player", false))
				or bool(p.get("divine_touched", false))
				or _has_durable_milestones(p)
			):
				continue
			if int(p.get("attitude", 0)) != 0 or bool(p.get("observer_watched", false)) or obs_watched_ids.has(pid_d):
				att_obs[pid_d] = rec_v
				continue
			if ledger_raw_pids.has(pid_d):
				ledger_blocked.append(pid_d)
				continue
			candidates.append(p)
			cand_pids.append(pid_d)
		if not candidates.is_empty():
			var protected_entities: Dictionary = _get_s11_protected_entities(
				db, player_id, tick_met_set, past_ties, protected_person_ids, s11_ctx
			)
			for pl_id in db.dead_players_view():
				var spl: String = str(pl_id)
				protected_entities[spl] = true
				_add_met_list(protected_entities, people_tbl.get(spl, null))
			for pp_pid in d_st["prior_players"] as Array:
				var ppid: String = str(pp_pid)
				if ppid != "":
					protected_entities[ppid] = true
					_add_met_list(protected_entities, people_tbl.get(ppid, null))
			var db_id_c: int = db.get_instance_id()
			for ci in candidates.size():
				var p: Dictionary = candidates[ci] as Dictionary
				var pid: String = cand_pids[ci]
				if pid == "":
					continue
				if protected_entities.has(pid):
					other_blocked.append(pid)
					continue
				var tie_rid: String = _PruningFast.first_live_tie_rid(db, pid)
				if tie_rid != "":
					tie_pinned[pid] = tie_rid
					continue
				var ev_blk: String = _PruningFast.classify_event_blocker(db, pid, player_id)
				if ev_blk == "PERM":
					continue
				if ev_blk != "":
					ev_pinned[pid] = ev_blk
					continue
				var stub: Dictionary = {"id": pid, "alive": false, "compacted": true}
				for k in _STUB_KEEP_KEYS:
					if p.has(k):
						stub[k] = p[k]
				stub["alive"] = false
				stub["compacted"] = true
				db.put("people", stub)
				if db.has_record("ratings", pid):
					db.remove("ratings", pid)
				compacted_ids.append(pid)
			if not compacted_ids.is_empty():
				BuildGenerator.evict_people_from_power_cache(db_id_c, compacted_ids)
				TalentPlace.evict_people_from_n_eff_cache(db_id_c, compacted_ids)
				MarketEval.evict_people_from_npc_caches(db_id_c, compacted_ids)
	# Amortize dead cast/history slimming and living-NPC item clutter compaction cleanly across
	# 4 deterministic annual shard buckets (`posmod(year, 4)`) once tables exceed `_S11_SHARD_MIN_SIZE`,
	# eliminating late-game Y1380 even-year Spring spikes while preserving 100% Native <-> GDScript parity
	# and keeping Y1400 saves comfortably below 39 MiB.
	if run_subpasses:
		var cast_shard: int = posmod(year, _S11_SHARD_BUCKETS) if dead_uncompacted.size() >= _S11_SHARD_MIN_SIZE else -1
		compact_dead_cast_records(
			db,
			year,
			maxi(retain_full_years, _DEAD_CAST_RETAIN_YEARS),
			s11_ctx,
			cast_shard,
			_S11_SHARD_BUCKETS if cast_shard >= 0 else 1
		)
		db.gc_mundane_dead_and_unowned_items(year, lost_decay_years)
		var clutter_shard: int = posmod(year, _S11_SHARD_BUCKETS)
		compact_living_npc_item_clutter(
			db,
			player_id,
			_LIVING_NPC_UNEQUIPPED_CAP,
			_LIVING_CAST_UNEQUIPPED_CAP,
			clutter_shard,
			_S11_SHARD_BUCKETS
		)
	return compacted_ids.size()


## S11 conservation-safe living-NPC item clutter compaction (`Backlog #12`, Rule 14):
## Amortizes across 4 deterministic shard buckets (`shard_idx in [0, shard_count - 1]`) in Spring S11
## (or scans all owners when `shard_idx < 0` or `owner_ix.size() < _S11_SHARD_MIN_SIZE`) to recycle
## excess low-tier unequipped mundane clutter inherited/hoarded above per-NPC caps (`<= 1` ordinary NPCs /
## `0` for Qi Refining & Foundation Establishment, `<= 3` cast/history NPCs), keeping the highest-tier /
## highest-value items.
## Strictly preserves: player/prior-player items, equipped/natal/slotted items, `bound`, `consigned`,
## `reserved`, `shelf_protected`, `divine_touched`, `player_origin`/`player_crafted`, open-quest items,
## unique/legendary/named/relic/provenance/ledger/active-arc items, and tier >= 3 / grade >= 4 / Thiên giai.
## Pure item-record compaction (zero spirit stones minted/burned, `|gap| == 0`) and NEVER reads
## `observer_watched` or `memorials` (strict ADR-0002 / ADR-0017 watchlist invariance).
static func _clean_str(v: Variant) -> String:
	if v == null:
		return ""
	var s: String = v as String if v is String else str(v)
	return "" if s.is_empty() else s.strip_edges()


static func _build_clutter_protection_sets(
	db: WorldDB, world_view: Dictionary, items_tbl: Dictionary, eff_player_id: String
) -> Dictionary:
	var player_ids: Dictionary = {}
	if eff_player_id != "":
		player_ids[eff_player_id] = true
	for pl_id in db.dead_players_view():
		var spl: String = pl_id as String if pl_id is String else str(pl_id)
		if spl != "":
			player_ids[spl] = true
	var wm_v: Variant = world_view.get("w_meta", null)
	if wm_v is Dictionary:
		var wm: Dictionary = wm_v as Dictionary
		var ld_id: String = _clean_str(wm.get("last_death_player_id", null))
		if ld_id != "":
			player_ids[ld_id] = true
		for pk in _PRIOR_PLAYER_LIST_KEYS:
			var arr_v: Variant = wm.get(pk, null)
			if arr_v is Array:
				for entry in arr_v as Array:
					_mark_past_tie_entity(player_ids, entry)
	var open_q: Dictionary = {}
	var closed_q: Dictionary = {}
	var quests_tbl: Dictionary = db.table_view("quests")
	if not quests_tbl.is_empty():
		for qk in quests_tbl:
			var raw_q: Variant = quests_tbl[qk]
			if not (raw_q is Dictionary):
				continue
			var q: Dictionary = raw_q as Dictionary
			var qst_v: Variant = q["status"] if q.has("status") else q.get("state", "")
			var qst: String = qst_v as String if qst_v is String else str(qst_v)
			if _CLOSED_QUEST_STATUSES.has(qst):
				var qid: String = _clean_str(q.get("id", null))
				if qid != "":
					closed_q[qid] = true
				continue
			var fi: String = _clean_str(q.get("item_id", null))
			if fi != "":
				open_q[fi] = true
			var ft: String = _clean_str(q.get("target_item_id", null))
			if ft != "":
				open_q[ft] = true
			var fr: String = _clean_str(q.get("reward_item_id", null))
			if fr != "":
				open_q[fr] = true
	var wl_v: Variant = world_view.get(WorldLedgers.WORLD_ID, null)
	var led_art: Dictionary = (
		(wl_v as Dictionary)["artifacts"] as Dictionary
		if (wl_v is Dictionary and (wl_v as Dictionary).get("artifacts", null) is Dictionary)
		else {}
	)
	var arc_it: Dictionary = {}
	var wa_v: Variant = world_view.get(WorldDB.NPC_ARCS_RECORD_ID, null)
	if wa_v is Dictionary:
		var act_v: Variant = (wa_v as Dictionary).get("active", null)
		if act_v is Array:
			for raw_arc in act_v as Array:
				if not (raw_arc is Dictionary):
					continue
				var ad: Dictionary = raw_arc as Dictionary
				var ai: String = _clean_str(ad.get("item_id", null))
				if ai != "":
					arc_it[ai] = true
				var ar: String = _clean_str(ad.get("relic_id", null))
				if ar != "":
					arc_it[ar] = true
				var at: String = _clean_str(ad.get("target_item_id", null))
				if at != "":
					arc_it[at] = true
				var roles_v: Variant = ad.get("roles", null)
				if roles_v is Dictionary:
					var rd: Dictionary = roles_v as Dictionary
					for rk in rd:
						var rs: String = _clean_str(rd[rk])
						if rs != "" and items_tbl.has(rs):
							arc_it[rs] = true
	return {
		"player_ids": player_ids,
		"open_q": open_q,
		"closed_q": closed_q,
		"led_art": led_art,
		"arc_it": arc_it,
	}


static func compact_living_npc_item_clutter(
	db: WorldDB,
	player_id: String = "",
	npc_cap: int = _LIVING_NPC_UNEQUIPPED_CAP,
	cast_cap: int = _LIVING_CAST_UNEQUIPPED_CAP,
	shard_idx: int = -1,
	shard_count: int = 1
) -> int:
	if db == null or npc_cap < 0:
		return 0
	var items_tbl: Dictionary = db.table_view("items")
	if items_tbl.is_empty():
		return 0
	if not db.is_owner_index_ready():
		db.items_of("__clutter_probe__")
	var owner_ix: Dictionary = db.owner_index_view()
	if owner_ix.is_empty():
		return 0

	var use_shard: bool = shard_idx >= 0 and shard_count > 1 and owner_ix.size() >= _S11_SHARD_MIN_SIZE
	var people_tbl: Dictionary = db.table_view("people")
	if not db.is_living_index_ready():
		db.living_raw()
	var living_tbl: Dictionary = db.living_table_view()
	var world_view: Dictionary = db.table_view("world")
	var eff_player_id: String = player_id if player_id != "" else db.player_id()

	if WorldSimBackend.is_native_available():
		var prot_n: Dictionary = _build_clutter_protection_sets(db, world_view, items_tbl, eff_player_id)
		var nat_rm: Variant = WorldSimBackend.scan_living_item_clutter({
			"owner_ix": owner_ix,
			"items_tbl": items_tbl,
			"people_tbl": people_tbl,
			"living_tbl": living_tbl,
			"eff_player_id": eff_player_id,
			"npc_cap": npc_cap,
			"cast_cap": cast_cap,
			"shard_idx": shard_idx,
			"shard_count": shard_count,
			"shard_min_size": _S11_SHARD_MIN_SIZE,
			"player_ids": prot_n["player_ids"],
			"open_quest_items": prot_n["open_q"],
			"closed_qids": prot_n["closed_q"],
			"ledger_art_ids": prot_n["led_art"],
			"active_arc_item_ids": prot_n["arc_it"],
		})
		if nat_rm is PackedStringArray:
			var rm_arr: PackedStringArray = nat_rm as PackedStringArray
			for iid_n in rm_arr:
				db.remove("items", iid_n)
			return rm_arr.size()

	# Fast scan: iterate smaller table (`living_tbl` skips dead/place/claim buckets in `owner_ix`).
	var hoarder_ids: Array[String] = []
	var iter_living: bool = not living_tbl.is_empty() and living_tbl.size() <= owner_ix.size()
	var scan_tbl: Dictionary = living_tbl if iter_living else owner_ix
	for raw_oid in scan_tbl:
		var oid: String = raw_oid as String if raw_oid is String else str(raw_oid)
		if oid == "" or oid == eff_player_id or (not iter_living and oid.contains(":")):
			continue
		if use_shard and _pid_shard_bucket(oid, shard_count) != shard_idx:
			continue
		if not iter_living and not living_tbl.has(oid):
			continue
		var bucket_v: Variant = owner_ix.get(raw_oid, null) if iter_living else owner_ix[raw_oid]
		if not (bucket_v is Dictionary):
			continue
		var bsz: int = (bucket_v as Dictionary).size()
		if bsz == 0 or (npc_cap > 1 and bsz <= npc_cap):
			continue
		var pv: Variant = living_tbl[raw_oid] if iter_living else people_tbl.get(oid, null)
		if not (pv is Dictionary):
			pv = people_tbl.get(oid, null)
			if not (pv is Dictionary):
				continue
		var p: Dictionary = pv as Dictionary
		if (
			bool(p.get("is_player", false))
			or bool(p.get("prior_player", false))
			or bool(p.get("prior_life", false))
			or bool(p.get("was_player", false))
		):
			continue
		var is_cast: bool = (
			_clean_str(p.get("cast_key", null)) != ""
			or bool(p.get("fixed", false))
			or bool(p.get("history", false))
		)
		var eff_cap: int = maxi(npc_cap, cast_cap) if is_cast else (0 if (npc_cap <= 1 and int(p.get("realm_index", 0)) <= 1) else npc_cap)
		if bsz > eff_cap:
			hoarder_ids.append(oid)
	if hoarder_ids.is_empty():
		return 0
	hoarder_ids.sort()

	var prot: Dictionary = _build_clutter_protection_sets(db, world_view, items_tbl, eff_player_id)
	var player_ids: Dictionary = prot["player_ids"] as Dictionary
	var open_quest_items: Dictionary = prot["open_q"] as Dictionary
	var closed_qids: Dictionary = prot["closed_q"] as Dictionary
	var ledger_art_ids: Dictionary = prot["led_art"] as Dictionary
	var active_arc_item_ids: Dictionary = prot["arc_it"] as Dictionary

	var to_remove: Array[String] = []
	for oid in hoarder_ids:
		var p: Dictionary = people_tbl[oid] as Dictionary
		var is_cast: bool = (
			_clean_str(p.get("cast_key", null)) != ""
			or bool(p.get("fixed", false))
			or bool(p.get("history", false))
		)
		var eff_cap: int = maxi(npc_cap, cast_cap) if is_cast else (0 if (npc_cap <= 1 and int(p.get("realm_index", 0)) <= 1) else npc_cap)
		var protected_eq: Dictionary = {}
		var eq_v: Variant = p.get("equipped", null)
		if eq_v is Array:
			for eid in eq_v as Array:
				protected_eq[eid as String if eid is String else str(eid)] = true
		var eqs_v: Variant = p.get("equip_slots", null)
		if eqs_v is Dictionary:
			for ek in eqs_v as Dictionary:
				protected_eq[ek as String if ek is String else str(ek)] = true
		var nid: String = _clean_str(p.get("natal_item_id", null))
		if nid != "":
			protected_eq[nid] = true
		for slot_k in _EQUIP_SLOT_KEYS:
			var sv: Variant = p.get(slot_k, null)
			if sv is Array:
				for sid_it in sv as Array:
					protected_eq[sid_it as String if sid_it is String else str(sid_it)] = true
			elif sv is Dictionary:
				var sd: Dictionary = sv as Dictionary
				for sk in sd:
					protected_eq[sk as String if sk is String else str(sk)] = true
					var sv_val: String = _clean_str(sd[sk])
					if sv_val != "":
						protected_eq[sv_val] = true

		var bucket: Dictionary = owner_ix[oid] as Dictionary
		var prunable: Array[Dictionary] = []
		for raw_iid in bucket:
			var iid: String = raw_iid as String if raw_iid is String else str(raw_iid)
			if iid == "" or protected_eq.has(iid):
				continue
			var it_v: Variant = items_tbl.get(iid, null)
			if not (it_v is Dictionary):
				continue
			var it: Dictionary = it_v as Dictionary
			if _is_living_item_clutter_exempt(
				it, iid, player_ids, open_quest_items, closed_qids, ledger_art_ids, active_arc_item_ids
			):
				continue
			var t_rank: int = maxi(int(it.get("tier", 0)), int(it.get("grade", 0)))
			var val_f: float = float(it.get("value", 0.0))
			prunable.append({"id": iid, "rank": t_rank, "value": val_f})

		if prunable.size() <= eff_cap:
			continue
		# Keep highest-tier / highest-value unequipped items; deterministically remove excess tail.
		prunable.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var ra: int = int(a["rank"])
			var rb: int = int(b["rank"])
			if ra != rb:
				return ra > rb
			var va: float = float(a["value"])
			var vb: float = float(b["value"])
			if absf(va - vb) > 1e-6:
				return va > vb
			return str(a["id"]) < str(b["id"])
		)
		for idx in range(eff_cap, prunable.size()):
			to_remove.append(str((prunable[idx] as Dictionary)["id"]))

	for iid in to_remove:
		db.remove("items", iid)
	return to_remove.size()


static func _is_living_item_clutter_exempt(
	it: Dictionary,
	iid: String,
	player_ids: Dictionary,
	open_quest_items: Dictionary,
	closed_qids: Dictionary,
	ledger_art_ids: Dictionary,
	active_arc_item_ids: Dictionary
) -> bool:
	if (
		bool(it.get("bound", false))
		or bool(it.get("consigned", false))
		or bool(it.get("reserved", false))
		or bool(it.get("shelf_protected", false))
		or bool(it.get("divine_touched", false))
		or bool(it.get("player_origin", false))
		or bool(it.get("player_crafted", false))
		or bool(it.get("unique", false))
		or bool(it.get("legendary", false))
		or bool(it.get("relic", false))
		or str(it.get("origin", "")) == "player"
		or str(it.get("named", "")).strip_edges() != ""
		or str(it.get("arc_id", "")).strip_edges() != ""
	):
		return true
	if not open_quest_items.is_empty() and open_quest_items.has(iid):
		return true
	var qid_on_it: String = str(it.get("quest_id", "")).strip_edges()
	if qid_on_it != "" and not closed_qids.has(qid_on_it):
		return true
	if not ledger_art_ids.is_empty() and ledger_art_ids.has(iid):
		return true
	if not active_arc_item_ids.is_empty() and active_arc_item_ids.has(iid):
		return true
	if not player_ids.is_empty():
		for pk in _ITEM_PLAYER_OWNER_KEYS:
			var pv: String = _clean_str(it.get(pk, null))
			if pv != "" and player_ids.has(pv):
				return true
	if it.has("provenance"):
		var pv_pr: Variant = it["provenance"]
		if (
			(pv_pr is Array and not (pv_pr as Array).is_empty())
			or (pv_pr is Dictionary and not (pv_pr as Dictionary).is_empty())
			or (pv_pr is String and (pv_pr as String).strip_edges() != "")
		):
			return true
	var has_t: bool = it.has("tier") and (it["tier"] is int or it["tier"] is float)
	var has_g: bool = it.has("grade") and (it["grade"] is int or it["grade"] is float)
	if (has_t and int(it["tier"]) >= 3) or (has_g and int(it["grade"]) >= 4):
		return true
	if str(it.get("tier_name", "")) == "Thiên giai":
		return true
	return false


static func _collect_active_arc_person_ids(world_view: Dictionary) -> Dictionary:
	var pids: Dictionary = {}
	var arcs_v: Variant = world_view.get("w_npc_arcs", null)
	if not (arcs_v is Dictionary):
		return pids
	var arcs: Dictionary = arcs_v as Dictionary
	var claims_v: Variant = arcs.get("actor_claims", null)
	if claims_v is Dictionary:
		for raw_pid in claims_v as Dictionary:
			var spid: String = str(raw_pid).strip_edges()
			if spid != "":
				pids[spid] = true
	var active_v: Variant = arcs.get("active", null)
	if active_v is Array:
		for raw_arc in active_v as Array:
			if not (raw_arc is Dictionary):
				continue
			var roles_v: Variant = (raw_arc as Dictionary).get("roles", null)
			if roles_v is Dictionary:
				for rk in roles_v as Dictionary:
					var rpid: String = str((roles_v as Dictionary)[rk]).strip_edges()
					if rpid != "":
						pids[rpid] = true
	return pids


## Slims dead cast / historic legend records past [param retain_cast_years] by stripping heavy
## transient combat/build/inventory/AI blobs while preserving identity, portrait/name/lineage,
## realm/sect/death metadata, chronicle refs, durable milestones, and up to 16 memories.
## Strictly gated on an explicit cast/history allow-list (`cast_key != ""` or `fixed == true` or
## `history == true` or `created_by in ["cast", "history"]`) and honors Rule 19 exemptions:
## NEVER slims living, player, prior-player, `divine_touched`, met-by-player, tied-to-living,
## open-quest/story/flag, or active-arc records, and never sets `compacted = true`.
static func compact_dead_cast_records(
	db: WorldDB,
	year: int,
	retain_cast_years: int = _DEAD_CAST_RETAIN_YEARS,
	s11_ctx: Dictionary = {},
	shard_idx: int = -1,
	shard_count: int = 1
) -> int:
	if db == null or retain_cast_years <= 0:
		return 0
	db.ensure_dead_index()
	var dead_uncompacted: Dictionary = db.dead_uncompacted_view()
	if dead_uncompacted.is_empty():
		return 0
	var people_tbl: Dictionary = db.table_view("people")
	var living_tbl: Dictionary = db.living_table_view()
	var world_view: Dictionary = db.table_view("world")
	var player_id: String = str(s11_ctx.get("player_id", ""))
	if player_id == "":
		player_id = db.player_id()

	var c_sync: Dictionary = _PruningFast.sync_cast_dead_index(
		db, dead_uncompacted, year, retain_cast_years, shard_idx, shard_count
	)
	var c_st: Dictionary = c_sync["st"] as Dictionary
	var c_pending: Array = c_st["pending"] as Array
	var c_tie_pin: Dictionary = c_st["tie_pinned"] as Dictionary
	var pre_candidates: Array = []
	for raw_pid in c_sync["due"] as Array:
		var pid: String = raw_pid as String if raw_pid is String else str(raw_pid)
		if pid == "":
			continue
		var rec_v: Variant = people_tbl.get(pid, null)
		if not (rec_v is Dictionary):
			continue
		var p: Dictionary = rec_v as Dictionary
		if (
			bool(p.get("alive", true))
			or bool(p.get("compacted", false))
			or bool(p.get("cast_compacted", false))
			or bool(p.get("is_player", false))
			or bool(p.get("prior_player", false))
			or bool(p.get("prior_life", false))
			or bool(p.get("was_player", false))
			or bool(p.get("divine_touched", false))
			or bool(p.get("met_player", false))
		):
			continue
		if int(p.get("attitude", 0)) != 0:
			(c_pending[_pid_shard_bucket(pid, 4)] as Array).append(pid)
			continue
		var pm_v: Variant = p.get("player_milestones", null)
		var has_pl_ms: bool = pm_v is Dictionary and not (pm_v as Dictionary).is_empty()
		var is_biography_ms_only: bool = (
			bool(p.get("has_ledger_or_biography_milestone", false))
			and int(p.get("hoa_than_root_tier", 0)) <= 0
			and not has_pl_ms
		)
		var is_true_cast_or_history: bool = (
			str(p.get("cast_key", "")).strip_edges() != ""
			or bool(p.get("fixed", false))
			or bool(p.get("history", false))
			or str(p.get("created_by", "")) in ["cast", "history"]
		)
		var is_long_dead_noncast: bool = (
			not is_true_cast_or_history
			and not is_biography_ms_only
			and int(p.get("hoa_than_root_tier", 0)) <= 0
			and not has_pl_ms
		)
		if not (is_true_cast_or_history or is_biography_ms_only or is_long_dead_noncast):
			continue
		var dy_v: Variant = p.get("death_year", p.get("died_year", null))
		var eff_retain_yrs: int = mini(retain_cast_years, 10) if is_biography_ms_only else retain_cast_years
		if dy_v == null or not (dy_v is int or dy_v is float) or year - int(dy_v) <= eff_retain_yrs:
			continue
		var ag_v: Variant = p.get("agent", null)
		if ag_v is Dictionary and str((ag_v as Dictionary).get("arc_id", "")).strip_edges() != "":
			(c_pending[_pid_shard_bucket(pid, 4)] as Array).append(pid)
			continue
		pre_candidates.append([pid, p, is_true_cast_or_history, is_long_dead_noncast])
	if pre_candidates.is_empty():
		return 0

	var tick_met_v: Variant = s11_ctx.get("tick_met_set", null)
	var tick_met_d: Dictionary = tick_met_v as Dictionary if tick_met_v is Dictionary else {}
	var prot_v: Variant = s11_ctx.get("protected_person_ids", null)
	var prot_d: Dictionary = prot_v as Dictionary if prot_v is Dictionary else {}
	var pt_v: Variant = s11_ctx.get("past_ties", null)
	var pt_a: Array = pt_v as Array if pt_v is Array else []
	var exempt_ids: Dictionary = _collect_protected_entities(db, player_id, tick_met_d, pt_a, prot_d, false)
	var dead_player_exempt: Dictionary = {}
	for pl_id in db.dead_players_view():
		var spl: String = str(pl_id)
		if spl != "":
			dead_player_exempt[spl] = true
			_add_met_list(dead_player_exempt, people_tbl.get(spl, null))
	var active_arc_pids: Dictionary = _collect_active_arc_person_ids(world_view)
	var ledger_loaded: bool = false
	var ledger_raw_pids: Dictionary = {}

	var slimmed_ids: Array = []
	for cand_row in pre_candidates:
		var row: Array = cand_row as Array
		var pid: String = row[0] as String
		if exempt_ids.has(pid) or dead_player_exempt.has(pid) or active_arc_pids.has(pid):
			(c_pending[_pid_shard_bucket(pid, 4)] as Array).append(pid)
			continue
		var p: Dictionary = row[1] as Dictionary
		var is_true_cast_or_history: bool = bool(row[2])
		var is_long_dead_noncast: bool = bool(row[3])
		# Defer any unblocked non-cast dead stranger to Spring `compact_dead_strangers`
		# regardless of `observer_watched` so Winter never stamps `cast_compacted=true`
		# before Spring can stub it to `compacted=true` (preserving watchlist invariance
		# when staggered Winter runs before the first Spring, and keeping `watch_only_retained_dead`
		# aligned with unwatched worlds).
		if is_long_dead_noncast:
			var has_ev_blk: bool = (
				(_PruningFast.classify_event_blocker(db, pid, player_id) != "")
				if db.is_event_index_ready()
				else _has_chronicle_or_biography_event(db, pid, player_id)
			)
			if not has_ev_blk:
				if not ledger_loaded:
					ledger_raw_pids = _get_s11_ledger_idx(db, s11_ctx)["raw_person_ids"] as Dictionary
					ledger_loaded = true
				if not ledger_raw_pids.has(pid) and _PruningFast.first_live_tie_rid(db, pid) == "":
					(c_pending[_pid_shard_bucket(pid, 4)] as Array).append(pid)
					continue
		var ltie_pin: Array = _PruningFast.first_living_tie_pin(db, pid, living_tbl)
		if not ltie_pin.is_empty():
			c_tie_pin[pid] = ltie_pin
			continue
		for strip_k in _DEAD_CAST_STRIP_KEYS:
			if p.has(strip_k):
				p.erase(strip_k)
		if not is_true_cast_or_history:
			p.erase("memories")
			if is_long_dead_noncast:
				p.erase("life_ledger")
		else:
			var mem_v: Variant = p.get("memories", null)
			if mem_v is Array:
				var mem_arr: Array = mem_v as Array
				if mem_arr.is_empty():
					p.erase("memories")
				else:
					if mem_arr.size() > _DEAD_CAST_MAX_MEMORIES:
						mem_arr = mem_arr.slice(mem_arr.size() - _DEAD_CAST_MAX_MEMORIES)
					var slim_mems: Array = []
					for raw_m in mem_arr:
						if not (raw_m is Dictionary):
							continue
						var md: Dictionary = raw_m as Dictionary
						var sm := {
							"yr": int(md.get("yr", 0)),
							"s": int(md.get("s", 0)),
							"kind": str(md.get("kind", "")),
						}
						var rid_s: String = str(md.get("ref_id", ""))
						if rid_s != "":
							sm["ref_id"] = rid_s
						var pv_m: Variant = md.get("params", null)
						if pv_m is Dictionary:
							var pd_m: Dictionary = pv_m as Dictionary
							var kept_p: Dictionary = {}
							var cn_v: Variant = pd_m.get("created_name", null)
							if cn_v is String and (cn_v as String) != "":
								kept_p["created_name"] = cn_v as String
							var np_v: Variant = pd_m.get("name_parts", null)
							if np_v is Dictionary and not (np_v as Dictionary).is_empty():
								kept_p["name_parts"] = (np_v as Dictionary).duplicate(true)
							var lp_v: Variant = pd_m.get("lineage_parts", null)
							if lp_v is Dictionary and not (lp_v as Dictionary).is_empty():
								kept_p["lineage_parts"] = (lp_v as Dictionary).duplicate(true)
							if not kept_p.is_empty():
								sm["params"] = kept_p
						slim_mems.append(sm)
					p["memories"] = slim_mems
		p["cast_compacted"] = true
		db.erase_dead_uncompacted(pid)
		if db.has_record("ratings", pid):
			db.remove("ratings", pid)
		slimmed_ids.append(pid)
	if not slimmed_ids.is_empty():
		var db_id_c: int = db.get_instance_id()
		BuildGenerator.evict_people_from_power_cache(db_id_c, slimmed_ids)
		TalentPlace.evict_people_from_n_eff_cache(db_id_c, slimmed_ids)
		MarketEval.evict_people_from_npc_caches(db_id_c, slimmed_ids)
	return slimmed_ids.size()


## S11 Spring-only settled/cancelled auction pruning past the retention window.
static func prune_old_auctions(gd: GameData, db: WorldDB, abs_season: int) -> int:
	if db.count("auctions") == 0:
		return 0
	var retention: int = 8
	if gd != null and gd.registry != null:
		if gd.registry.has_file("economy"):
			var auc_cfg: Variant = gd.file("economy").get("auction", {})
			if auc_cfg is Dictionary and (auc_cfg as Dictionary).has("settled_retention_seasons"):
				retention = maxi(0, int((auc_cfg as Dictionary)["settled_retention_seasons"]))
		elif gd.registry.has_file("world_generation"):
			var t_cfg: Variant = gd.file("world_generation").get("tick", {})
			if t_cfg is Dictionary and (t_cfg as Dictionary).has("settled_auction_retention_seasons"):
				retention = maxi(0, int((t_cfg as Dictionary)["settled_auction_retention_seasons"]))
	var claim_places: Dictionary = {}
	var claim_items: Dictionary = {}
	if not db.is_owner_index_ready() and db.count("items") > 0:
		db.has_claim_items("__prune_probe__")
	var claim_by_person: Dictionary = db.claim_by_person_view()
	if not claim_by_person.is_empty():
		var owner_ix: Dictionary = db.owner_index_view()
		var prefix_len: int = _MarketAuctions.CLAIM_OWNER_PREFIX.length()
		for cpid_v in claim_by_person:
			var buckets_v: Variant = claim_by_person[cpid_v]
			if not (buckets_v is Dictionary):
				continue
			for owner_k_v in buckets_v as Dictionary:
				var owner_k: String = str(owner_k_v)
				var last_col: int = owner_k.rfind(":")
				if last_col > prefix_len:
					var c_place: String = owner_k.substr(prefix_len, last_col - prefix_len)
					if c_place != "":
						claim_places[c_place] = true
				var owned_map: Variant = owner_ix.get(owner_k)
				if owned_map is Dictionary:
					for ci_id in owned_map as Dictionary:
						claim_items[str(ci_id)] = true
	var to_remove: Array[String] = []
	var auc_tbl: Dictionary = db.table_view("auctions")
	for raw_aid in auc_tbl:
		var raw_auc: Variant = auc_tbl[raw_aid]
		if not (raw_auc is Dictionary):
			continue
		var auc: Dictionary = raw_auc as Dictionary
		var st: String = str(auc.get("status", ""))
		if st != "settled" and st != "cancelled":
			continue
		var ref_s: int = int(auc.get("settled_season", auc.get("fire_season", -1)))
		if ref_s < 0 or abs_season <= ref_s + retention:
			continue
		var aid: String = str(auc.get("id", ""))
		var pid_v: String = str(auc.get("place_id", ""))
		if aid == "" or (pid_v != "" and claim_places.has(pid_v)):
			continue
		var has_claimed_lot: bool = false
		if not claim_items.is_empty() and auc.get("lots", null) is Array:
			for raw_l in auc["lots"] as Array:
				if raw_l is Dictionary and claim_items.has(str((raw_l as Dictionary).get("item_id", ""))):
					has_claimed_lot = true
					break
		if not has_claimed_lot:
			to_remove.append(aid)
	for aid in to_remove:
		db.remove("auctions", aid)
	if not to_remove.is_empty():
		_MarketAuctions.evict_db_cache(db.get_instance_id())
	return to_remove.size()


## Shared S11 header/age eligibility predicate used by both [method prune_old_events]
## and [method is_watch_only_retained_event] (`ADR-0002` / `ADR-0017` hash invariance).
static func is_event_past_retention_and_unprotected_header(
	ev: Dictionary, cur_year: int, keep_years: int, npc_agency_keep_years: int, player_id: String
) -> bool:
	var ev_year: int = int(ev.get("year", cur_year))
	var ev_type_v: Variant = ev.get("type", "")
	var ev_type: String = ev_type_v as String if ev_type_v is String else str(ev_type_v)
	var data_v: Variant = ev.get("data", null)
	var data: Dictionary = data_v as Dictionary if data_v is Dictionary else {}
	var cutoff_year: int = cur_year - keep_years
	var agency_cutoff_year: int = cur_year - maxi(1, npc_agency_keep_years)
	if _TRANSIENT_INTENT_EVENT_TYPES.has(ev_type):
		if ev_year >= cur_year - _TRANSIENT_INTENT_KEEP_YEARS:
			return false
	elif _SHORT_RETENTION_LIFE_EVENT_TYPES.has(ev_type):
		if ev_year >= cur_year - mini(maxi(1, npc_agency_keep_years), _SHORT_RETENTION_LIFE_KEEP_YEARS):
			return false
	elif ev_type == "coloc_duel" and not bool(data.get("lethal", false)) and not bool(data.get("upset", false)):
		if ev_year >= cur_year - mini(maxi(1, npc_agency_keep_years), _ROUTINE_COLOC_DUEL_KEEP_YEARS):
			return false
	elif _FAST_PRUNE_AGENCY_EVENT_TYPES.has(ev_type):
		if ev_year >= agency_cutoff_year:
			return false
	elif _is_expiring_rel_lull_cast_life(ev_type, data):
		if keep_years <= 0 or ev_year >= cutoff_year:
			return false
	else:
		if keep_years <= 0 or ev_year >= cutoff_year:
			return false
	var news_v: Variant = data.get("news", false)
	var is_immortal_news: bool = _is_truthy(news_v)
	if is_immortal_news:
		if ev_type == "tie_end":
			if bool(data.get("has_pin", false)) and str(data.get("tie_kind", "")) == "dao_lu":
				return false
			if keep_years > 0 and ev_year < cutoff_year:
				is_immortal_news = false
			elif news_v is String:
				var ns_low: String = (news_v as String).strip_edges().to_lower()
				if ns_low == "" or ns_low == "evicted" or ns_low == "faded":
					is_immortal_news = false
		elif ev_type == "npc_event":
			var npc_ev_cutoff: int = cur_year - mini(keep_years, 20) if keep_years > 0 else agency_cutoff_year
			if ev_year < npc_ev_cutoff:
				is_immortal_news = false
		elif _EXPIRING_NEWS_EVENT_TYPES.has(ev_type) and keep_years > 0 and ev_year < cutoff_year:
			is_immortal_news = false
	if is_immortal_news or _is_protected_event_header(ev, data, player_id):
		return false
	return true


static func _is_person_watched(spid: String, people_tbl: Dictionary, watched_ids: Dictionary) -> bool:
	if spid == "":
		return false
	if not watched_ids.is_empty() and watched_ids.has(spid):
		return true
	var prec_v: Variant = people_tbl.get(spid, null)
	return prec_v is Dictionary and bool((prec_v as Dictionary).get("observer_watched", false))


static func _event_has_watched_participant(
	ev: Dictionary, data: Dictionary, people_tbl: Dictionary, watched_ids: Dictionary
) -> bool:
	var ev_people_v: Variant = ev.get("people", null)
	if ev_people_v is Array:
		for raw_pid in ev_people_v as Array:
			var spid: String = raw_pid as String if raw_pid is String else str(raw_pid)
			if _is_person_watched(spid, people_tbl, watched_ids):
				return true
	if not data.is_empty():
		for dk in _EVENT_ACTOR_DATA_KEYS:
			if data.has(dk):
				var dv: Variant = data[dk]
				if dv != null:
					var spid_d: String = dv as String if dv is String else str(dv)
					if _is_person_watched(spid_d, people_tbl, watched_ids):
						return true
	return false


static func _is_event_exempt_without_watch(
	ev: Dictionary,
	eid: String,
	ev_type: String,
	data: Dictionary,
	people_tbl: Dictionary,
	protected_entities: Dictionary,
	active_arc_ids: Dictionary,
	active_arc_event_ids: Dictionary
) -> bool:
	if (
		_FAST_PRUNE_AGENCY_EVENT_TYPES.has(ev_type)
		or _EXPIRING_NEWS_EVENT_TYPES.has(ev_type)
		or _EXPIRED_NON_NEWS_TICK_EVENT_TYPES.has(ev_type)
		or _is_expiring_rel_lull_cast_life(ev_type, data)
	):
		var arc_id_v: Variant = data.get("arc_id", "")
		var arc_id_s: String = arc_id_v as String if arc_id_v is String else str(arc_id_v)
		if (
			active_arc_event_ids.has(eid)
			or _is_truthy(data.get("divine", false))
			or (arc_id_s != "" and active_arc_ids.has(arc_id_s))
		):
			return true
		var ev_people_a: Variant = ev.get("people", null)
		if ev_people_a is Array:
			for raw_pid in ev_people_a as Array:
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
		return false
	var ev_people: Variant = ev.get("people", null)
	if ev_people is Array:
		for raw_pid in ev_people as Array:
			var spid: String = raw_pid as String if raw_pid is String else str(raw_pid)
			if spid == "":
				continue
			if protected_entities.has(spid):
				return true
			var prec_v: Variant = people_tbl.get(spid, null)
			if not (prec_v is Dictionary):
				continue
			var prec: Dictionary = prec_v as Dictionary
			if (
				bool(prec.get("is_player", false))
				or bool(prec.get("prior_player", false))
				or bool(prec.get("prior_life", false))
				or bool(prec.get("was_player", false))
				or bool(prec.get("divine_touched", false))
				or bool(prec.get("has_ledger_or_biography_milestone", false))
				or str(prec.get("cast_key", "")) != ""
				or bool(prec.get("fixed", false))
				or bool(prec.get("met_player", false))
				or int(prec.get("attitude", 0)) != 0
			):
				return true
	return false


## Returns true iff [param ev] would be pruned on an unwatched world under [method prune_old_events]
## and is retained *solely* because a participant is in [param watched_ids] / `observer_watched`.
## Always returns `false`: expired events involving watched NPCs are archived into
## `world:w_observer_state["archived_events"]` and pruned from `events` identically to unwatched worlds,
## guaranteeing zero simulation-table perturbation (`ADR-0002` / `ADR-0017`).
static func is_watch_only_retained_event(
	_ev: Dictionary,
	_eid: String,
	_cur_year: int,
	_news_keep_years: int,
	_npc_agency_keep_years: int,
	_player_id: String,
	_watched_ids: Dictionary,
	_people_view: Dictionary,
	_tie_cause_events: Dictionary = {},
	_non_watch_protected: Dictionary = {},
	_active_arc_ids: Dictionary = {},
	_active_arc_event_ids: Dictionary = {}
) -> bool:
	return false


static func _make_archived_event_snapshot(ev: Dictionary, eid: String) -> Dictionary:
	var snap := {
		"id": eid,
		"year": int(ev.get("year", 0)),
		"season": int(ev.get("season", 0)),
		"type": str(ev.get("type", "")),
	}
	var txt_v: Variant = ev.get("text", "")
	if txt_v is String and not (txt_v as String).is_empty():
		snap["text"] = txt_v as String
	for arr_k in ["people", "places", "sects", "items"]:
		var av: Variant = ev.get(arr_k, null)
		if av is Array and not (av as Array).is_empty():
			snap[arr_k] = (av as Array).duplicate()
	var data_v: Variant = ev.get("data", null)
	if data_v is Dictionary and not (data_v as Dictionary).is_empty():
		var src_d: Dictionary = data_v as Dictionary
		var snap_d: Dictionary = {}
		for dk in [
			"prose", "kind", "outcome", "arc_id", "family", "stage", "lineage_id",
			"text_key", "text_params", "a", "b", "winner", "loser", "lead_a", "lead_b",
			"person_id", "place", "place_id", "sect_id", "lethal", "upset", "tie_kind",
			"fallback_reason", "lineage_parts", "name_parts",
		]:
			if src_d.has(dk):
				var dv: Variant = src_d[dk]
				snap_d[dk] = (
					(dv as Dictionary).duplicate(true)
					if dv is Dictionary
					else ((dv as Array).duplicate(true) if dv is Array else dv)
				)
		if not snap_d.is_empty():
			snap["data"] = snap_d
	return snap


static func _archive_watched_events(db: WorldDB, to_archive: Array) -> void:
	if db == null or to_archive.is_empty():
		return
	to_archive.sort_custom(func(a: Variant, b: Variant) -> bool:
		var da: Dictionary = a as Dictionary
		var db_d: Dictionary = b as Dictionary
		var ya: int = int(da.get("year", 0))
		var yb: int = int(db_d.get("year", 0))
		if ya != yb:
			return ya < yb
		var sa: int = int(da.get("season", 0))
		var sb: int = int(db_d.get("season", 0))
		if sa != sb:
			return sa < sb
		return str(da.get("id", "")) < str(db_d.get("id", ""))
	)
	var existing_obs_v: Variant = db.table_view("world").get("w_observer_state", null)
	var obs: Dictionary = (
		(existing_obs_v as Dictionary).duplicate()
		if existing_obs_v is Dictionary
		else {"id": "w_observer_state"}
	)
	obs["id"] = "w_observer_state"
	var archived: Array = Array(obs.get("archived_events", [])).duplicate()
	var seen_ids: Dictionary = {}
	for raw_ex in archived:
		if raw_ex is Dictionary:
			var ex_id: String = str((raw_ex as Dictionary).get("id", ""))
			if ex_id != "":
				seen_ids[ex_id] = true
	for raw_snap in to_archive:
		var snap: Dictionary = raw_snap as Dictionary
		var sid: String = str(snap.get("id", ""))
		if sid == "" or seen_ids.has(sid):
			continue
		seen_ids[sid] = true
		archived.append(snap)
	if archived.size() > _OBSERVER_ARCHIVED_EVENTS_CAP:
		archived = archived.slice(archived.size() - _OBSERVER_ARCHIVED_EVENTS_CAP)
	obs["archived_events"] = archived
	db.put("world", obs)


## S11 Spring-only log pruning for non-news events older than [param keep_years]
## (or [param npc_agency_keep_years] for routine agency/arc/colocation/tie events, ADR-0017).
static func prune_old_events(
	db: WorldDB,
	year: int,
	player_id: String,
	keep_years: int,
	tick_met_set: Dictionary,
	past_ties: Array,
	protected_person_ids: Dictionary,
	s11_ctx: Dictionary = {},
	npc_agency_keep_years: int = 10
) -> int:
	_PruningIndex.register_evictor(_PruningIndex)
	var events_tbl: Dictionary = db.table_view("events")
	if events_tbl.is_empty():
		_PruningIndex.evict_db_cache(db.get_instance_id())
		return 0
	var eff_agency_keep: int = maxi(1, npc_agency_keep_years)
	var idx_entry: Dictionary = _PruningIndex.sync_event_index(db, events_tbl, year, player_id)
	var synced_tie_causes: Dictionary = _PruningIndex.sync_tie_held_selective(db, idx_entry)
	var aged: Dictionary = _PruningIndex.collect_aged_event_candidates(
		idx_entry, events_tbl, year, keep_years, eff_agency_keep, player_id
	)
	var is_packed: bool = bool(aged.get("native_packed", false))
	var aged_rows: Array = aged["candidates"] as Array
	if aged_rows.is_empty():
		return 0
	var has_agency_candidate: bool = bool(aged["has_agency"])
	var has_non_agency_candidate: bool = bool(aged["has_non_agency"])
	var scan_specs: Array = aged["scan_specs"] as Array
	var n_cand: int = aged_rows.size()
	var candidates: Array
	var cand_eids: PackedStringArray
	var cand_types: PackedStringArray
	var cand_datas: Array
	var cand_bcls: PackedInt32Array
	var cand_years: PackedInt32Array
	var need_tie_causes: bool = false
	if is_packed:
		candidates = aged_rows
		cand_eids = aged["cand_eids"] as PackedStringArray
		cand_types = aged["cand_types"] as PackedStringArray
		cand_datas = aged["cand_datas"] as Array
		cand_bcls = aged["cand_bcls"] as PackedInt32Array
		cand_years = aged["cand_years"] as PackedInt32Array
		need_tie_causes = bool(aged["need_tie_causes"])
	else:
		candidates = []
		candidates.resize(n_cand)
		cand_types = PackedStringArray()
		cand_types.resize(n_cand)
		cand_datas = []
		cand_datas.resize(n_cand)
		for ci in n_cand:
			var row: Array = aged_rows[ci] as Array
			var ev_c: Dictionary = row[1] as Dictionary
			var et_c: String = row[2] as String
			candidates[ci] = ev_c
			cand_types[ci] = et_c
			cand_datas[ci] = row[3] as Dictionary
			if not need_tie_causes and not _NON_TIE_CAUSE_EVENT_TYPES.has(et_c):
				need_tie_causes = true
	var protected_events: Dictionary = {}
	if need_tie_causes:
		protected_events = synced_tie_causes if not synced_tie_causes.is_empty() else _PruningIndex.get_tie_cause_events(db)
	var protected_entities: Dictionary = (
		_get_s11_protected_entities(db, player_id, tick_met_set, past_ties, protected_person_ids, s11_ctx)
		if has_non_agency_candidate
		else {}
	)
	var active_arc_refs: Dictionary = _collect_active_arc_refs(db) if has_agency_candidate else {}
	var active_arc_ids: Dictionary = active_arc_refs.get("arc_ids", {}) as Dictionary
	var active_arc_event_ids: Dictionary = active_arc_refs.get("event_ids", {}) as Dictionary
	var people_tbl: Dictionary = db.table_view("people")
	var obs_watched_ids: Dictionary = _get_obs_watched_ids(db, s11_ctx)
	var to_prune: Array = []
	var to_archive: Array = []
	var nat_flt: Dictionary = WorldSimBackend.filter_prune_event_candidates(
		candidates,
		cand_types,
		cand_datas,
		people_tbl,
		protected_events,
		protected_entities,
		active_arc_ids,
		active_arc_event_ids,
		obs_watched_ids
	)
	var drop_set: Dictionary = {}
	var tie_held: Dictionary = idx_entry["tie_held"] as Dictionary
	if not nat_flt.is_empty():
		to_prune = nat_flt["to_prune"] as Array
		var arch_idxs: PackedInt32Array = nat_flt["to_archive_idx"] as PackedInt32Array
		for aci in arch_idxs:
			var aev: Dictionary = candidates[aci] as Dictionary
			var aeid_s: String = cand_eids[aci] if is_packed else (aged_rows[aci] as Array)[0] as String
			to_archive.append(_make_archived_event_snapshot(aev, aeid_s))
		for peid in to_prune:
			drop_set[peid] = true
		if nat_flt.has("perm_exempt_idx") and nat_flt.has("tie_held_idx"):
			for pxi in nat_flt["perm_exempt_idx"] as PackedInt32Array:
				drop_set[cand_eids[pxi] if is_packed else (aged_rows[pxi] as Array)[0] as String] = true
			for txi in nat_flt["tie_held_idx"] as PackedInt32Array:
				var teid: String = cand_eids[txi] if is_packed else (aged_rows[txi] as Array)[0] as String
				if is_packed:
					tie_held[teid] = [cand_bcls[txi], cand_years[txi]]
				else:
					var trow: Array = aged_rows[txi] as Array
					tie_held[teid] = [int(trow[5]), int(trow[6])]
				drop_set[teid] = true
		else:
			var has_prot_ev_f: bool = not protected_events.is_empty()
			var cand_is_fe_f: PackedByteArray = aged["cand_is_fe"] as PackedByteArray if is_packed else PackedByteArray()
			for ci in n_cand:
				var eid_f: String = cand_eids[ci] if is_packed else (aged_rows[ci] as Array)[0] as String
				if drop_set.has(eid_f):
					continue
				var is_fe_f: bool = (cand_is_fe_f[ci] != 0) if is_packed else bool((aged_rows[ci] as Array)[4])
				if _PruningIndex.is_event_permanently_exempt_by_person(candidates[ci] as Dictionary, is_fe_f, people_tbl):
					drop_set[eid_f] = true
				elif has_prot_ev_f and protected_events.has(eid_f):
					tie_held[eid_f] = [cand_bcls[ci], cand_years[ci]] if is_packed else [int((aged_rows[ci] as Array)[5]), int((aged_rows[ci] as Array)[6])]
					drop_set[eid_f] = true
	else:
		var has_prot_ev: bool = not protected_events.is_empty()
		for ci in n_cand:
			var eid: String = cand_eids[ci] if is_packed else (aged_rows[ci] as Array)[0] as String
			if eid == "" or (has_prot_ev and protected_events.has(eid)):
				continue
			var ev: Dictionary = candidates[ci] as Dictionary
			var data: Dictionary = cand_datas[ci] as Dictionary
			if not _is_event_exempt_without_watch(
				ev, eid, cand_types[ci], data, people_tbl, protected_entities, active_arc_ids, active_arc_event_ids
			):
				if _event_has_watched_participant(ev, data, people_tbl, obs_watched_ids):
					to_archive.append(_make_archived_event_snapshot(ev, eid))
				to_prune.append(eid)
		for peid in to_prune:
			drop_set[peid] = true
		var cand_is_fe_g: PackedByteArray = aged["cand_is_fe"] as PackedByteArray if is_packed else PackedByteArray()
		for ci in n_cand:
			var eid2: String = cand_eids[ci] if is_packed else (aged_rows[ci] as Array)[0] as String
			if drop_set.has(eid2):
				continue
			var is_fe_g: bool = (cand_is_fe_g[ci] != 0) if is_packed else bool((aged_rows[ci] as Array)[4])
			if _PruningIndex.is_event_permanently_exempt_by_person(candidates[ci] as Dictionary, is_fe_g, people_tbl):
				drop_set[eid2] = true
			elif has_prot_ev and protected_events.has(eid2):
				tie_held[eid2] = [cand_bcls[ci], cand_years[ci]] if is_packed else [int((aged_rows[ci] as Array)[5]), int((aged_rows[ci] as Array)[6])]
				drop_set[eid2] = true
	if not drop_set.is_empty():
		_PruningIndex.drop_event_bucket_eids(scan_specs, drop_set)
	if not to_archive.is_empty():
		_archive_watched_events(db, to_archive)
	if to_prune.is_empty():
		return 0
	var pruned_n: int = db.prune_events(to_prune)
	_PruningIndex.record_events_pruned(idx_entry, pruned_n)
	return pruned_n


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


const _PROTECTED_EVENT_TYPES := {
	"realm_breakthrough": true,
	"tribulation": true,
	"codex_milestone": true,
	"sect_founded": true,
	"sect_fallen": true,
	"sect_shattered": true,
	"npc_dao_way": true,
	"dao_glimpse": true,
	"dao_capstone": true,
	"dynamic_era_shift": true,
	"great_power_shift": true,
	"ruin_formed": true,
	"era_dao_congress": true,
	"era_apex_cultivator": true,
	"era_spirit_vein_surge": true,
	"era_frontier_omen": true,
	"cast_life": true,
	"cast_arrival": true,
}


static func _is_expiring_rel_lull_cast_life(ev_type: String, data: Dictionary) -> bool:
	if ev_type != "cast_life" or data.is_empty():
		return false
	if not _is_truthy(data.get("rel_lull_kind", "")):
		return false
	return not (
		_is_truthy(data.get("tier", null))
		or _is_truthy(data.get("authored", false))
		or _is_truthy(data.get("scripted", false))
		or _is_truthy(data.get("chronicle", false))
		or _is_truthy(data.get("secret", false))
		or _is_truthy(data.get("divine", false))
		or _is_truthy(data.get("id", null))
		or _is_truthy(data.get("milestone", false))
		or _is_truthy(data.get("milestone_id", null))
		or _is_truthy(data.get("fact", false))
	)


static func _is_protected_event_header(ev: Dictionary, data: Dictionary, player_id: String) -> bool:
	var ev_type_v: Variant = ev.get("type", "")
	var ev_type: String = ev_type_v as String if ev_type_v is String else str(ev_type_v)
	if _FAST_PRUNE_AGENCY_EVENT_TYPES.has(ev_type) or _is_expiring_rel_lull_cast_life(ev_type, data):
		if (
			_is_truthy(data.get("chronicle", false))
			or _is_truthy(data.get("secret", false))
			or _is_truthy(data.get("divine", false))
			or _is_truthy(data.get("tier", null))
			or _is_truthy(data.get("id", null))
			or _is_truthy(data.get("milestone", false))
			or _is_truthy(data.get("milestone_id", null))
			or _is_truthy(data.get("fact", false))
		):
			return true
		if player_id != "":
			var ev_people_ag: Variant = ev.get("people", null)
			if ev_people_ag is Array and (ev_people_ag as Array).has(player_id):
				return true
		return false
	if (
		ev_type == "chronicle"
		or ev_type == "hidden"
		or ev_type == "divine_intervention"
		or _is_truthy(data.get("chronicle", false))
		or _is_truthy(data.get("secret", false))
		or _is_truthy(data.get("divine", false))
		or data.has("tier")
		or data.has("id")
	):
		return true
	if (
		_is_truthy(data.get("milestone", false))
		or data.has("milestone_id")
		or _is_truthy(data.get("fact", false))
		or _PROTECTED_EVENT_TYPES.has(ev_type)
	):
		return true
	if player_id != "":
		var ev_people: Variant = ev.get("people", null)
		if ev_people is Array and (ev_people as Array).has(player_id):
			return true
	return false


static func _collect_tie_cause_events_for_events(db: WorldDB, evs: Array) -> Dictionary:
	var out: Dictionary = {}
	var seen_pids: Dictionary = {}
	var seen_ties: Dictionary = {}
	for raw_ev in evs:
		var ev: Dictionary = raw_ev as Dictionary
		var p_v: Variant = ev.get("people", null)
		if typeof(p_v) != TYPE_ARRAY:
			continue
		for raw_pid in p_v as Array:
			var pid: String = raw_pid as String if typeof(raw_pid) == TYPE_STRING else str(raw_pid)
			if pid == "" or seen_pids.has(pid):
				continue
			seen_pids[pid] = true
			for raw_t in db.ties_of_any(pid):
				if typeof(raw_t) != TYPE_DICTIONARY:
					continue
				var t: Dictionary = raw_t as Dictionary
				var tid: Variant = t.get("id", null)
				if tid != null:
					if seen_ties.has(tid):
						continue
					seen_ties[tid] = true
				_collect_single_tie_causes(out, t)
	return out


static func _collect_single_tie_causes(out: Dictionary, t: Dictionary) -> void:
	var soft_v: Variant = t.get("soft", null)
	if typeof(soft_v) == TYPE_DICTIONARY and not (soft_v as Dictionary).is_empty():
		_mark_cause_event(out, soft_v)
	var debt_v: Variant = t.get("debt", null)
	if typeof(debt_v) == TYPE_DICTIONARY and not (debt_v as Dictionary).is_empty():
		_mark_cause_event(out, debt_v)
	var feud_v: Variant = t.get("feud", null)
	if typeof(feud_v) == TYPE_DICTIONARY and not (feud_v as Dictionary).is_empty():
		var fd: Dictionary = feud_v as Dictionary
		for fk in fd:
			var fv: Variant = fd[fk]
			if typeof(fv) == TYPE_DICTIONARY and not (fv as Dictionary).is_empty():
				_mark_cause_event(out, fv)
	var hist_v: Variant = t.get("history", null)
	if typeof(hist_v) == TYPE_ARRAY and not (hist_v as Array).is_empty():
		for h in hist_v as Array:
			if typeof(h) == TYPE_DICTIONARY and not (h as Dictionary).is_empty():
				_mark_cause_event(out, h)


static func _collect_tie_cause_events(db: WorldDB) -> Dictionary:
	return _PruningIndex.get_tie_cause_events(db)


static func _mark_cause_event(out: Dictionary, node: Variant) -> void:
	if node is Dictionary and not (node as Dictionary).is_empty():
		_PruningFast._mark_cause_node_iter(out, node as Dictionary)


static func _collect_protected_entities(
	db: WorldDB,
	player_id: String,
	tick_met_set: Dictionary,
	past_ties: Array,
	protected_person_ids: Dictionary,
	include_world_ledgers: bool = true,
	ledger_out: Dictionary = {},
	_ledger_st_opt: Dictionary = {}
) -> Dictionary:
	var out: Dictionary = {}
	if player_id != "":
		out[player_id] = true
	for mid in tick_met_set:
		out[mid as String if mid is String else str(mid)] = true
	for pid in protected_person_ids:
		var spid: String = pid as String if pid is String else str(pid)
		if spid != "":
			out[spid] = true
	for pt in past_ties:
		_mark_past_tie_entity(out, pt)
	var prior_ids_for_met: Dictionary = {}
	var world_view: Dictionary = db.table_view("world")
	for wk in _PROTECTED_WORLD_KEYS:
		var wrec_v: Variant = world_view.get(wk, null)
		if not (wrec_v is Dictionary):
			continue
		var wrec: Dictionary = wrec_v as Dictionary
		if wrec.is_empty():
			continue
		var ld_id_v: Variant = wrec.get("last_death_player_id", null)
		if ld_id_v != null:
			var ld_id: String = ld_id_v as String if ld_id_v is String else str(ld_id_v)
			if ld_id != "":
				out[ld_id] = true
				prior_ids_for_met[ld_id] = true
		for pk in _PRIOR_PLAYER_LIST_KEYS:
			var pav: Variant = wrec.get(pk, null)
			if pav is Array:
				for entry in pav as Array:
					_mark_past_tie_entity(out, entry)
					_mark_past_tie_entity(prior_ids_for_met, entry)
		var ptv: Variant = wrec.get("past_ties", null)
		if ptv is Array:
			for entry in ptv as Array:
				_mark_past_tie_entity(out, entry)
	if not prior_ids_for_met.is_empty():
		var ptbl: Dictionary = db.table_view("people")
		for ppid in prior_ids_for_met:
			_add_met_list(out, ptbl.get(ppid, null))
	var quests_tbl: Dictionary = db.table_view("quests")
	for qk in quests_tbl:
		var raw_q: Variant = quests_tbl[qk]
		if not (raw_q is Dictionary):
			continue
		var q: Dictionary = raw_q as Dictionary
		var qst_v: Variant = q.get("status", "")
		if _CLOSED_QUEST_STATUSES.has(qst_v as String if qst_v is String else str(qst_v)):
			continue
		for fk in _QUEST_PERSON_KEYS:
			var fk_v: Variant = q.get(fk, null)
			if fk_v != null:
				var fv: String = fk_v as String if fk_v is String else str(fk_v)
				if fv != "":
					out[fv] = true
		_add_scopes(out, q)
	var stories_tbl: Dictionary = db.table_view("event_stories")
	for stk in stories_tbl:
		var raw_st: Variant = stories_tbl[stk]
		if not (raw_st is Dictionary) or str((raw_st as Dictionary).get("status", "")) != "active":
			continue
		var srec: Dictionary = raw_st as Dictionary
		var rid: String = str(srec.get("root_id", ""))
		if rid != "":
			out[rid] = true
		_add_scopes(out, srec)
	var flags_tbl: Dictionary = db.table_view("event_flags")
	for flk in flags_tbl:
		var raw_fl: Variant = flags_tbl[flk]
		if not (raw_fl is Dictionary):
			continue
		var sc_id: String = str((raw_fl as Dictionary).get("scope_id", ""))
		if sc_id != "" and sc_id != "world":
			out[sc_id] = true
	if include_world_ledgers:
		_PruningIndex.collect_world_ledger_person_ids(db, ledger_out, _ledger_st_opt)
		for lpid in ledger_out:
			out[lpid] = true
	return out


## S11 Spring-only cleanup for expired/dead-root `event_followups`, stale `event_meta["pacing"]`
## entries, expired/dead-NPC `event_flags`, and dead-NPC `standing` rows (`ADR-0002` watchlist-invariant).
static func prune_expired_event_state(db: WorldDB, abs_season: int, player_id: String = "") -> int:
	if db == null or abs_season < 0:
		return 0
	var eff_player: String = player_id if player_id != "" else db.player_id()
	var nat_pruned: int = _PruningFast.try_prune_expired_event_state_native(
		db, abs_season, eff_player,
		_EXPIRED_FOLLOWUP_GRACE_SEASONS, _EXPIRED_PACING_KEEP_SEASONS, _EXPIRED_SEASON_COUNTS_KEEP
	)
	if nat_pruned >= 0:
		return nat_pruned
	var people_tbl: Dictionary = db.table_view("people")
	var protected_pids: Dictionary = {}
	if eff_player != "":
		protected_pids[eff_player] = true
	for pl_id in db.dead_players_view():
		var spl: String = str(pl_id)
		if spl != "":
			protected_pids[spl] = true
	var pruned_total: int = 0

	# 1. Expired / dead-root NPC follow-ups (skip live player & prior-player roots).
	var fu_tbl: Dictionary = db.table_view("event_followups")
	if not fu_tbl.is_empty():
		var fu_drop: Array[String] = []
		for raw_fid in fu_tbl:
			var rec_v: Variant = fu_tbl[raw_fid]
			if not (rec_v is Dictionary):
				continue
			var fu: Dictionary = rec_v as Dictionary
			var root_id: String = str(fu.get("root_id", "")).strip_edges()
			if root_id != "" and protected_pids.has(root_id):
				continue
			var dead_root: bool = false
			if root_id != "":
				var rp_v: Variant = people_tbl.get(root_id, null)
				if not (rp_v is Dictionary):
					dead_root = db.table_of(root_id) == "people"
				else:
					var rp: Dictionary = rp_v as Dictionary
					dead_root = (
						rp.get("alive") != true
						and not bool(rp.get("is_player", false))
						and not bool(rp.get("prior_player", false))
						and not bool(rp.get("prior_life", false))
					)
			var due_s: int = int(fu.get("due_season", -1))
			var overdue: bool = due_s >= 0 and abs_season > due_s + _EXPIRED_FOLLOWUP_GRACE_SEASONS
			if dead_root or overdue:
				fu_drop.append(str(raw_fid))
		for fid in fu_drop:
			db.remove("event_followups", fid)
		pruned_total += fu_drop.size()

	# 2. Dead-NPC / stale `event_meta["pacing"]` entries.
	var pacing_v: Variant = db.table_view("event_meta").get("pacing", null)
	if pacing_v is Dictionary:
		var pacing: Dictionary = pacing_v as Dictionary
		var pacing_dirty: bool = false
		var lf_v: Variant = pacing.get("last_fired", null)
		if lf_v is Dictionary:
			var lf: Dictionary = lf_v as Dictionary
			var lf_drop: Array = []
			for raw_k in lf:
				var ks: String = raw_k as String if raw_k is String else str(raw_k)
				var bar_i: int = ks.find("|")
				var pp: String = ks.substr(0, bar_i) if bar_i > 0 else ""
				if pp != "" and protected_pids.has(pp):
					continue
				var last_s: int = int(lf[raw_k])
				var stale_age: bool = abs_season - last_s > _EXPIRED_PACING_KEEP_SEASONS
				var dead_pref: bool = false
				if not stale_age and pp != "":
					var pv: Variant = people_tbl.get(pp, null)
					if pv is Dictionary:
						if (pv as Dictionary).get("alive") != true and db.table_of(pp) == "people":
							dead_pref = true
					elif db.table_of(pp) == "people":
						dead_pref = true
				if stale_age or dead_pref:
					lf_drop.append(raw_k)
			if not lf_drop.is_empty():
				for dk in lf_drop:
					lf.erase(dk)
				pruned_total += lf_drop.size()
				pacing_dirty = true
		var fl_v: Variant = pacing.get("fired_life", null)
		if fl_v is Dictionary:
			var fl: Dictionary = fl_v as Dictionary
			var fl_drop: Array = []
			for raw_k in fl:
				var ks2: String = raw_k as String if raw_k is String else str(raw_k)
				var bar_i2: int = ks2.find("|")
				if bar_i2 > 0:
					var pp2: String = ks2.substr(0, bar_i2)
					if not protected_pids.has(pp2):
						var pv2: Variant = people_tbl.get(pp2, null)
						if pv2 is Dictionary:
							if (pv2 as Dictionary).get("alive") != true and db.table_of(pp2) == "people":
								fl_drop.append(raw_k)
						elif db.table_of(pp2) == "people":
							fl_drop.append(raw_k)
			if not fl_drop.is_empty():
				for dk2 in fl_drop:
					fl.erase(dk2)
				pruned_total += fl_drop.size()
				pacing_dirty = true
		var sc_v: Variant = pacing.get("season_counts", null)
		if sc_v is Dictionary:
			var sc: Dictionary = sc_v as Dictionary
			var sc_drop: Array = []
			for raw_sk in sc:
				var sk_s: String = str(raw_sk)
				if sk_s.is_valid_int() and int(sk_s) < abs_season - _EXPIRED_SEASON_COUNTS_KEEP:
					sc_drop.append(raw_sk)
			if not sc_drop.is_empty():
				for sk_d in sc_drop:
					sc.erase(sk_d)
				pruned_total += sc_drop.size()
				pacing_dirty = true
		if pacing_dirty:
			db.put("event_meta", pacing)

	# 3. Expired `event_flags` and dead-NPC-scoped flags.
	var flags_tbl: Dictionary = db.table_view("event_flags")
	if not flags_tbl.is_empty():
		var fl_rm: Array[String] = []
		for raw_flid in flags_tbl:
			var fv: Variant = flags_tbl[raw_flid]
			if not (fv is Dictionary):
				continue
			var fd: Dictionary = fv as Dictionary
			var exp_s: int = int(fd.get("expires_season", -1))
			var expired: bool = str(fd.get("kind", "")) == "flag" and exp_s >= 0 and abs_season >= exp_s
			var dead_sc: bool = false
			if not expired:
				var sc_id: String = str(fd.get("scope_id", "")).strip_edges()
				if sc_id != "" and sc_id != "world" and not protected_pids.has(sc_id):
					var spv: Variant = people_tbl.get(sc_id, null)
					if not (spv is Dictionary):
						dead_sc = db.table_of(sc_id) == "people"
					else:
						var spd: Dictionary = spv as Dictionary
						dead_sc = (
							spd.get("alive") != true
							and not bool(spd.get("is_player", false))
							and not bool(spd.get("prior_player", false))
							and not bool(spd.get("prior_life", false))
							and not bool(spd.get("divine_touched", false))
							and db.table_of(sc_id) == "people"
						)
			if expired or dead_sc:
				fl_rm.append(str(raw_flid))
		for flid in fl_rm:
			db.remove("event_flags", flid)
		pruned_total += fl_rm.size()

	# 4. Dead-NPC `standing` rows (skip player / prior-player).
	var st_tbl: Dictionary = db.table_view("standing")
	if not st_tbl.is_empty():
		var st_rm: Array[String] = []
		for raw_stid in st_tbl:
			var sv: Variant = st_tbl[raw_stid]
			if not (sv is Dictionary):
				continue
			var pid_s: String = str((sv as Dictionary).get("person", "")).strip_edges()
			if pid_s == "" or protected_pids.has(pid_s):
				continue
			var ppv: Variant = people_tbl.get(pid_s, null)
			if not (ppv is Dictionary) or (
				(ppv as Dictionary).get("alive") != true
				and not bool((ppv as Dictionary).get("is_player", false))
				and not bool((ppv as Dictionary).get("prior_player", false))
				and not bool((ppv as Dictionary).get("prior_life", false))
			):
				st_rm.append(str(raw_stid))
		for stid in st_rm:
			db.remove("standing", stid)
		pruned_total += st_rm.size()
	return pruned_total


static func _collect_world_ledger_person_ids(db: WorldDB, out: Dictionary, ledger_st_opt: Dictionary = {}) -> void:
	_PruningIndex.collect_world_ledger_person_ids(db, out, ledger_st_opt)
## Collects active arc ids and referenced event ids from a read-only `world` table view.
static func collect_active_arc_refs_from_world(world_view: Dictionary) -> Dictionary:
	var arc_ids: Dictionary = {}
	var event_ids: Dictionary = {}
	var arcs_v: Variant = world_view.get("w_npc_arcs", null)
	if arcs_v is Dictionary:
		var active_v: Variant = (arcs_v as Dictionary).get("active", null)
		if active_v is Array:
			for raw_arc in active_v as Array:
				if not (raw_arc is Dictionary):
					continue
				var arc: Dictionary = raw_arc as Dictionary
				var aid_v: Variant = arc["arc_id"] if arc.has("arc_id") else arc.get("id", "")
				var aid: String = aid_v as String if aid_v is String else str(aid_v)
				if aid != "":
					arc_ids[aid] = true
				var cref_v: Variant = arc.get("cause_ref", null)
				if cref_v != null:
					var cref: String = cref_v as String if cref_v is String else str(cref_v)
					if cref != "":
						event_ids[cref] = true
				var leid_v: Variant = arc.get("last_event_id", null)
				if leid_v != null:
					var leid: String = leid_v as String if leid_v is String else str(leid_v)
					if leid != "":
						event_ids[leid] = true
				var e_ids_v: Variant = arc.get("event_ids", null)
				if e_ids_v is Array:
					for raw_eid in e_ids_v as Array:
						var seid: String = raw_eid as String if raw_eid is String else str(raw_eid)
						if seid != "":
							event_ids[seid] = true
				var evs_v: Variant = arc.get("events", null)
				if evs_v is Array:
					for raw_eid in evs_v as Array:
						var seid: String = raw_eid as String if raw_eid is String else str(raw_eid)
						if seid != "":
							event_ids[seid] = true
				var sevs_v: Variant = arc.get("stage_events", null)
				if sevs_v is Array:
					for raw_eid in sevs_v as Array:
						var seid: String = raw_eid as String if raw_eid is String else str(raw_eid)
						if seid != "":
							event_ids[seid] = true
	return {"arc_ids": arc_ids, "event_ids": event_ids}


static func _collect_active_arc_refs(db: WorldDB) -> Dictionary:
	return collect_active_arc_refs_from_world(db.table_view("world"))


static func _mark_past_tie_entity(out: Dictionary, entry: Variant) -> void:
	if entry == null:
		return
	if entry is String:
		var ss: String = entry as String
		if ss != "":
			out[ss] = true
	elif entry is StringName:
		var s: String = str(entry)
		if s != "":
			out[s] = true
	elif entry is Dictionary:
		var d: Dictionary = entry as Dictionary
		for fk in _PAST_TIE_ID_KEYS:
			var fvv: Variant = d.get(fk, null)
			if fvv != null:
				var fv: String = fvv as String if fvv is String else str(fvv)
				if fv != "":
					out[fv] = true
