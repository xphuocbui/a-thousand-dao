extends RefCounted
## S11 Spring-only dead-stranger compaction, historical auction pruning,
## and non-news event pruning (`ADR-0014` Rule 19) for [WorldTicker].

const _MarketAuctions = preload("res://src/gameplay/economy/market_auctions.gd")
const _PruningIndex = preload("res://src/gameplay/world/world_pruning_index.gd")
const _PruningFast = preload("res://src/gameplay/world/world_pruning_fast.gd")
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
}
const _EXPIRING_NEWS_EVENT_TYPES := {
	"npc_event": true,
	"auction_announced": true,
	"auction_settled": true,
}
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
	"breakthrough_ages",
	"hoa_than_root_tier",
	"ever_joined_sect",
	"player_milestones",
	"has_ledger_or_biography_milestone",
]


static func _get_s11_ledger_idx(db: WorldDB, s11_ctx: Dictionary) -> Dictionary:
	if s11_ctx.has("ledger_idx"):
		return s11_ctx["ledger_idx"] as Dictionary
	var lidx: Dictionary = _PruningIndex.sync_ledger_index(db)
	if not s11_ctx.is_empty():
		s11_ctx["ledger_idx"] = lidx
	return lidx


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
		db, player_id, tick_met_set, past_ties, protected_person_ids, ledger_pids, lidx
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


static func _get_obs_watched_ids(db: WorldDB, s11_ctx: Dictionary) -> Dictionary:
	if s11_ctx.has("obs_watched_ids"):
		return s11_ctx["obs_watched_ids"] as Dictionary
	var obs_ids: Dictionary = collect_observer_state_watched_ids(db.table_view("world"))
	if not s11_ctx.is_empty():
		s11_ctx["obs_watched_ids"] = obs_ids
	return obs_ids


static func _has_chronicle_or_biography_event(db: WorldDB, pid: String, player_id: String) -> bool:
	return _PruningIndex.has_chronicle_or_bio_event_fast(db, pid, player_id)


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


## S11 Spring-only dead-stranger compaction: reduces eligible dead strangers (and unwatched dead cast
## past [constant DEAD_CAST_RETAIN_FULL_YEARS]) to minimal stubs, plus S11 item clutter compaction.
static func compact_dead_strangers(
	db: WorldDB,
	year: int,
	player_id: String,
	retain_full_years: int,
	tick_met_set: Dictionary,
	past_ties: Array,
	protected_person_ids: Dictionary,
	s11_ctx: Dictionary = {}
) -> int:
	if retain_full_years <= 0:
		return 0
	if not s11_ctx.has("_items_compacted"):
		s11_ctx["_items_compacted"] = true
		s11_ctx["compacted_items"] = compact_lost_and_hoarded_items(
			db, year, player_id, S11_LOST_CLUTTER_KEEP_YEARS, S11_MAX_LIVING_NPC_ITEMS, s11_ctx
		)
	db.ensure_dead_index()
	var dead_uncompacted: Dictionary = db.dead_uncompacted_view()
	if dead_uncompacted.is_empty():
		return 0
	var people_tbl: Dictionary = db.table_view("people")
	var obs_watched_ids: Dictionary = _get_obs_watched_ids(db, s11_ctx)
	var dead_cast_retain: int = maxi(retain_full_years, DEAD_CAST_RETAIN_FULL_YEARS)
	var lidx: Dictionary = _get_s11_ledger_idx(db, s11_ctx)
	var ledger_raw_pids: Dictionary = lidx["raw_person_ids"] as Dictionary
	var dead_sync: Dictionary = _PruningIndex.sync_dead_index_pinned(
		db, dead_uncompacted, year, retain_full_years, dead_cast_retain, player_id, lidx, obs_watched_ids
	)
	var dst: Dictionary = dead_sync["st"] as Dictionary
	var d_seen: Dictionary = dst["seen"] as Dictionary
	var d_ledger: Array = dst["ledger_blocked"] as Array
	var d_tie_pin: Dictionary = dst["tie_pinned"] as Dictionary
	var d_ev_pin: Dictionary = dst["ev_pinned"] as Dictionary
	var d_dy_miss: Dictionary = dst["dy_missing"] as Dictionary
	var d_att_obs: Dictionary = dst["att_obs"] as Dictionary
	var d_prot: Dictionary = dst["prot_blocked"] as Dictionary
	var d_buckets: Dictionary = dst["year_buckets"] as Dictionary
	var candidates: Array = []
	var stale_dead: Array = []
	for raw_pid in dead_sync["due"] as Array:
		if not dead_uncompacted.has(raw_pid):
			d_seen.erase(raw_pid)
			continue
		var rec_v: Variant = people_tbl.get(raw_pid, null)
		if not (rec_v is Dictionary):
			stale_dead.append(raw_pid)
			continue
		var p: Dictionary = rec_v as Dictionary
		if bool(p.get("alive", true)) or bool(p.get("compacted", false)) or bool(p.get("is_player", false)):
			stale_dead.append(raw_pid)
			continue
		if bool(p.get("prior_player", false)) or bool(p.get("prior_life", false)) or bool(p.get("was_player", false)):
			var pps: Array = dst["prior_players"] as Array
			if not pps.has(raw_pid):
				pps.append(raw_pid)
			continue
		var dy_v: Variant = p.get("death_year", p.get("died_year", null))
		if dy_v == null or not (dy_v is int or dy_v is float):
			d_dy_miss[raw_pid] = rec_v
			continue
		var years_dead: int = year - int(dy_v)
		var is_cast_or_hist: bool = (
			str(p.get("cast_key", "")) != ""
			or str(p.get("cast_id", "")) != ""
			or bool(p.get("fixed", false))
			or str(p.get("created_by", "")) in ["cast", "history"]
		)
		var elig_y: int = int(dy_v) + (dead_cast_retain if is_cast_or_hist else retain_full_years + 1)
		if (years_dead < dead_cast_retain) if is_cast_or_hist else (years_dead <= retain_full_years):
			var yb_arr: Variant = d_buckets.get(elig_y, null)
			if yb_arr == null:
				d_buckets[elig_y] = [str(raw_pid)]
			else:
				(yb_arr as Array).append(str(raw_pid))
			continue
		if (
			bool(p.get("met_player", false))
			or bool(p.get("divine_touched", false))
			or _has_durable_milestones(p)
		):
			stale_dead.append(raw_pid)
			continue
		if (
			int(p.get("attitude", 0)) != 0
			or bool(p.get("observer_watched", false))
			or obs_watched_ids.has(str(raw_pid))
		):
			d_att_obs[raw_pid] = rec_v
			continue
		candidates.append(p)
	for sp in stale_dead:
		db.erase_dead_uncompacted(str(sp))
		d_seen.erase(sp)
	if candidates.is_empty() and d_prot.is_empty():
		return 0
	var protected_entities: Dictionary = _get_s11_protected_entities(
		db, player_id, tick_met_set, past_ties, protected_person_ids, s11_ctx
	)
	for pl_id in db.dead_players_view():
		var spl: String = str(pl_id)
		protected_entities[spl] = true
		_add_met_list(protected_entities, people_tbl.get(spl, null))
	for raw_pp_id in dst["prior_players"] as Array:
		var pp_v: Variant = people_tbl.get(raw_pp_id, null)
		if pp_v is Dictionary:
			var pp: Dictionary = pp_v as Dictionary
			var ppid: String = str(pp.get("id", ""))
			if ppid != "":
				protected_entities[ppid] = true
			_add_met_list(protected_entities, pp)
	if not d_prot.is_empty():
		var freed_p: Array = []
		for pid_k in d_prot:
			if not protected_entities.has(pid_k):
				freed_p.append(pid_k)
		for pf in freed_p:
			d_prot.erase(pf)
			if not dead_uncompacted.has(pf):
				d_seen.erase(pf)
				continue
			var pr_v: Variant = people_tbl.get(pf, null)
			if pr_v is Dictionary:
				var pd: Dictionary = pr_v as Dictionary
				if bool(pd.get("alive", true)) or bool(pd.get("compacted", false)) or bool(pd.get("is_player", false)) or bool(pd.get("met_player", false)) or bool(pd.get("divine_touched", false)) or _has_durable_milestones(pd):
					db.erase_dead_uncompacted(str(pf))
					d_seen.erase(pf)
				elif int(pd.get("attitude", 0)) != 0 or bool(pd.get("observer_watched", false)) or obs_watched_ids.has(str(pf)):
					d_att_obs[pf] = pr_v
				else:
					candidates.append(pd)
			else:
				db.erase_dead_uncompacted(str(pf))
				d_seen.erase(pf)
	if candidates.is_empty():
		return 0
	var db_id_c: int = db.get_instance_id()
	var compacted_ids: Array = []
	var perm_skip_ids: Array = []
	for p in candidates:
		var pid: String = str(p.get("id", ""))
		if pid == "":
			continue
		if ledger_raw_pids.has(pid):
			d_ledger.append(pid)
			continue
		if protected_entities.has(pid):
			d_prot[pid] = true
			continue
		var tie_rid: String = _PruningFast.first_live_tie_rid(db, pid)
		if tie_rid != "":
			d_tie_pin[pid] = tie_rid
			continue
		var ev_pin: String = _PruningFast.classify_event_blocker(db, pid, player_id)
		if ev_pin == "PERM":
			perm_skip_ids.append(pid)
			d_seen.erase(pid)
			continue
		if ev_pin != "":
			d_ev_pin[pid] = ev_pin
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
		d_seen.erase(pid)
		compacted_ids.append(pid)
	for ps_id in perm_skip_ids:
		db.erase_dead_uncompacted(str(ps_id))
	if not compacted_ids.is_empty():
		BuildGenerator.evict_people_from_power_cache(db_id_c, compacted_ids)
		TalentPlace.evict_people_from_n_eff_cache(db_id_c, compacted_ids)
		MarketEval.evict_people_from_npc_caches(db_id_c, compacted_ids)
	return compacted_ids.size()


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
	return _PruningIndex.is_event_past_retention_and_unprotected_header(
		ev, cur_year, keep_years, npc_agency_keep_years, player_id
	)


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
	if _FAST_PRUNE_AGENCY_EVENT_TYPES.has(ev_type) or _EXPIRING_NEWS_EVENT_TYPES.has(ev_type):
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
## Used by `WorldTicker.sim_projection_hash` to guarantee `ADR-0002` watchlist hash invariance.
static func is_watch_only_retained_event(
	ev: Dictionary,
	eid: String,
	cur_year: int,
	news_keep_years: int,
	npc_agency_keep_years: int,
	player_id: String,
	watched_ids: Dictionary,
	people_view: Dictionary,
	tie_cause_events: Dictionary = {},
	non_watch_protected: Dictionary = {},
	active_arc_ids: Dictionary = {},
	active_arc_event_ids: Dictionary = {}
) -> bool:
	if watched_ids.is_empty() or eid == "":
		return false
	if not is_event_past_retention_and_unprotected_header(
		ev, cur_year, news_keep_years, npc_agency_keep_years, player_id
	):
		return false
	if tie_cause_events.has(eid):
		return false
	var data_v: Variant = ev.get("data", null)
	var data: Dictionary = data_v as Dictionary if data_v is Dictionary else {}
	if not _event_has_watched_participant(ev, data, people_view, watched_ids):
		return false
	var ev_type_v: Variant = ev.get("type", "")
	var ev_type: String = ev_type_v as String if ev_type_v is String else str(ev_type_v)
	return not _is_event_exempt_without_watch(
		ev, eid, ev_type, data, people_view, non_watch_protected, active_arc_ids, active_arc_event_ids
	)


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
	var idx_entry: Dictionary = _PruningIndex.sync_event_index(db, events_tbl, year, player_id)
	var pre_prot_ev: Dictionary = _PruningIndex.sync_tie_held_selective(db, idx_entry)
	var scan: Dictionary = _PruningIndex.collect_aged_event_candidates(
		idx_entry, events_tbl, year, keep_years, npc_agency_keep_years, player_id
	)
	var candidates: Array = scan["candidates"] as Array
	if candidates.is_empty():
		return 0
	var protected_events: Dictionary = pre_prot_ev if not pre_prot_ev.is_empty() else _PruningIndex.get_tie_cause_events(db)
	var tie_held: Dictionary = idx_entry["tie_held"] as Dictionary
	var protected_entities: Dictionary = (
		_get_s11_protected_entities(db, player_id, tick_met_set, past_ties, protected_person_ids, s11_ctx)
		if bool(scan["has_non_agency"])
		else {}
	)
	var active_arc_refs: Dictionary = _collect_active_arc_refs(db) if bool(scan["has_agency"]) else {}
	var active_arc_ids: Dictionary = active_arc_refs.get("arc_ids", {}) as Dictionary
	var active_arc_event_ids: Dictionary = active_arc_refs.get("event_ids", {}) as Dictionary
	var people_tbl: Dictionary = db.table_view("people")
	var obs_watched_ids: Dictionary = _get_obs_watched_ids(db, s11_ctx)
	var to_prune: Array = []
	var drop_from_bucket: Dictionary = {}
	for cand in candidates:
		var eid: String = cand[0] as String
		var ev: Dictionary = cand[1] as Dictionary
		var ev_type: String = cand[2] as String
		var is_fe: bool = bool(cand[3])
		if eid == "":
			drop_from_bucket[eid] = true
			continue
		if protected_events.has(eid):
			tie_held[eid] = [cand[4], cand[5]]
			drop_from_bucket[eid] = true
			continue
		var data_v: Variant = ev.get("data", null)
		var data: Dictionary = data_v as Dictionary if data_v is Dictionary else {}
		var exempt: bool = (
			_is_event_exempt_without_watch(
				ev, eid, ev_type, data, people_tbl, protected_entities, active_arc_ids, active_arc_event_ids
			)
			or _event_has_watched_participant(ev, data, people_tbl, obs_watched_ids)
		)
		if not exempt:
			to_prune.append(eid)
			drop_from_bucket[eid] = true
		elif _PruningIndex.is_event_permanently_exempt_by_person(ev, is_fe, people_tbl):
			drop_from_bucket[eid] = true
	_PruningIndex.drop_event_bucket_eids(scan["scan_specs"] as Array, drop_from_bucket)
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


static func _collect_protected_entities(
	db: WorldDB,
	player_id: String,
	tick_met_set: Dictionary,
	past_ties: Array,
	protected_person_ids: Dictionary,
	ledger_out: Dictionary = {},
	ledger_st_opt: Dictionary = {}
) -> Dictionary:
	var out: Dictionary = {}
	if player_id != "":
		out[player_id] = true
	for mid in tick_met_set:
		out[str(mid)] = true
	for pid in protected_person_ids:
		var spid: String = str(pid)
		if spid != "":
			out[spid] = true
	for pt in past_ties:
		_mark_past_tie_entity(out, pt)
	var prior_ids_for_met: Dictionary = {}
	for wk in ["w_meta", "w_codex", "w_lives", "codex"]:
		var wrec: Dictionary = db.get_record("world", wk)
		if wrec.is_empty():
			continue
		var ld_id: String = str(wrec.get("last_death_player_id", ""))
		if ld_id != "":
			out[ld_id] = true
			prior_ids_for_met[ld_id] = true
		for pk in ["prior_player_ids", "prior_lives", "lives"]:
			if wrec.get(pk, null) is Array:
				for entry in wrec[pk] as Array:
					_mark_past_tie_entity(out, entry)
					_mark_past_tie_entity(prior_ids_for_met, entry)
		if wrec.get("past_ties", null) is Array:
			for entry in wrec["past_ties"] as Array:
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
		if str(q.get("status", "")) in ["completed", "failed", "expired", "abandoned", "cancelled"]:
			continue
		for fk in ["offerer_id", "target_id", "npc_id", "root_id"]:
			var fv: String = str(q.get(fk, ""))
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
	_PruningIndex.collect_world_ledger_person_ids(db, ledger_out, ledger_st_opt)
	for lpid in ledger_out:
		out[lpid] = true
	return out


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
				var aid: String = str(arc.get("arc_id", arc.get("id", "")))
				if aid != "":
					arc_ids[aid] = true
				var cref: String = str(arc.get("cause_ref", ""))
				if cref != "":
					event_ids[cref] = true
				var leid: String = str(arc.get("last_event_id", ""))
				if leid != "":
					event_ids[leid] = true
				for ek in ["event_ids", "events", "stage_events"]:
					var earr_v: Variant = arc.get(ek, null)
					if earr_v is Array:
						for raw_eid in earr_v as Array:
							var seid: String = str(raw_eid)
							if seid != "":
								event_ids[seid] = true
	return {"arc_ids": arc_ids, "event_ids": event_ids}


static func _collect_active_arc_refs(db: WorldDB) -> Dictionary:
	return collect_active_arc_refs_from_world(db.table_view("world"))


static func _mark_past_tie_entity(out: Dictionary, entry: Variant) -> void:
	if entry == null:
		return
	if entry is String or entry is StringName:
		var s: String = str(entry)
		if s != "":
			out[s] = true
	elif entry is Dictionary:
		var d: Dictionary = entry as Dictionary
		for fk in ["id", "person_id", "npc_id", "other", "player_id", "other_id"]:
			var fv: String = str(d.get(fk, ""))
			if fv != "":
				out[fv] = true


static func _mark_ledger_person_refs(out: Dictionary, people_tbl: Dictionary, node: Variant) -> void:
	if people_tbl.is_empty():
		return
	var raw: Dictionary = {}
	_PruningIndex._mark_ledger_person_raw(raw, node)
	for sv in raw:
		if people_tbl.has(sv):
			out[sv] = true


static func _mark_cause_event(out: Dictionary, node: Variant) -> void:
	_PruningIndex._mark_cause_event(out, node)
