extends RefCounted
## S11 Spring-only dead-stranger compaction, historical auction pruning,
## and non-news event pruning (`ADR-0014` Rule 19) for [WorldTicker].

const _MarketAuctions = preload("res://src/gameplay/economy/market_auctions.gd")

const _STUB_KEEP_KEYS: PackedStringArray = [
	"id", "name", "alive", "gender", "is_beast", "nickname", "species", "family_id",
	"realm_index", "stage", "sect_id", "sect_rank", "age", "born_year", "birthplace",
	"death_year", "died_year", "death_season", "died_season", "death_cause",
	"killer_id", "killer", "heir_id", "heir", "location_id", "death_place_id",
	"created_by", "parent_id", "master_id",
	"breakthrough_ages", "hoa_than_root_tier", "ever_joined_sect", "player_milestones",
]

## Returns or lazily computes the S11 protected-entity ID set.
static func _get_s11_protected_entities(db: WorldDB, player_id: String, tick_met_set: Dictionary, past_ties: Array, protected_person_ids: Dictionary, s11_ctx: Dictionary) -> Dictionary:
	if s11_ctx.has("protected_entities"):
		return s11_ctx["protected_entities"] as Dictionary
	var pe: Dictionary = _collect_protected_entities(db, player_id, tick_met_set, past_ties, protected_person_ids)
	s11_ctx["protected_entities"] = pe
	return pe

static func _has_durable_milestones(p: Dictionary) -> bool:
	var pm: Variant = p.get("player_milestones", null)
	if pm is Dictionary and not (pm as Dictionary).is_empty():
		return true
	var ba: Variant = p.get("breakthrough_ages", null)
	if ba is Dictionary and not (ba as Dictionary).is_empty():
		return true
	if int(p.get("hoa_than_root_tier", 0)) > 0:
		return true
	if bool(p.get("ever_joined_sect", false)):
		return true
	return false

static func _has_chronicle_or_biography_event(db: WorldDB, pid: String, player_id: String) -> bool:
	if not db.has_events(pid):
		return false
	for ev in db.events_of(pid):
		var ev_type: String = str(ev.get("type", ""))
		if ev_type == "chronicle" or ev_type == "hidden" or ev_type == "biography":
			return true
		var data_v: Variant = ev.get("data", null)
		var data: Dictionary = data_v as Dictionary if data_v is Dictionary else {}
		if _is_truthy(data.get("chronicle", false)) or _is_truthy(data.get("authored", false)) \
				or _is_truthy(data.get("secret", false)) or _is_truthy(data.get("biography", false)) \
				or data.has("tier") or data.has("id"):
			return true
		if player_id != "":
			var ev_people: Variant = ev.get("people", null)
			if ev_people is Array and (ev_people as Array).has(player_id):
				return true
	return false

## S11 Spring-only dead-stranger compaction (ADR-0014 / living-world-tick.md Rule 19, AC-LW-37 & AC-LW-39):
## reduces non-protected people dead strictly more than [param retain_full_years] (`year - death_year > retain_full_years`)
## to minimal stubs (`compacted: true`), stripping heavy build payloads (`tree_nodes`, `techniques`, `skills`, `diagram`,
## `equipped`, `equip_slots`, `aux_tech`, `npc_traits`, `linh_can`, etc.) and dropping ratings.
## Strictly honors every Rule 19 exemption: fixed cast (`cast_key`/`fixed`), player/prior lives, `met_list`/known people,
## `past_ties`, chronicle/biography event refs, open quests/stories, held flags, active `ties` endpoints, and `#32` milestones.
## S11 Spring-only dead-stranger compaction: reduces eligible dead strangers to minimal stubs.
static func compact_dead_strangers(db: WorldDB, year: int, player_id: String, retain_full_years: int, tick_met_set: Dictionary, past_ties: Array, protected_person_ids: Dictionary, s11_ctx: Dictionary = {}) -> int:
	if retain_full_years <= 0:
		return 0
	db.ensure_dead_index()
	var dead_uncompacted: Dictionary = db.dead_uncompacted_view()
	if dead_uncompacted.is_empty():
		return 0
	var people_tbl: Dictionary = db.table_view("people")
	var candidates: Array = []
	var stale_dead: Array = []
	var prior_player_recs: Array = []
	for raw_pid in dead_uncompacted:
		var rec_v: Variant = people_tbl.get(raw_pid, null)
		if not (rec_v is Dictionary):
			stale_dead.append(raw_pid)
			continue
		var p: Dictionary = rec_v as Dictionary
		if bool(p.get("alive", true)) or bool(p.get("compacted", false)) or bool(p.get("is_player", false)):
			stale_dead.append(raw_pid)
			continue
		if bool(p.get("prior_player", false)) or bool(p.get("prior_life", false)) or bool(p.get("was_player", false)):
			prior_player_recs.append(p)
			continue
		var dy_v: Variant = p.get("death_year", p.get("died_year", null))
		if dy_v == null or not (dy_v is int or dy_v is float):
			continue
		if year - int(dy_v) <= retain_full_years:
			continue
		# Fast header exemptions (Rule 19): fixed cast, prior life, known by player, #32 milestones.
		if str(p.get("cast_key", "")) != "" or bool(p.get("fixed", false)) \
				or str(p.get("created_by", "")) in ["cast", "history"]:
			continue
		if bool(p.get("met_player", false)) or int(p.get("attitude", 0)) != 0:
			continue
		if _has_durable_milestones(p):
			continue
		candidates.append(p)
	for sp in stale_dead:
		db.erase_dead_uncompacted(str(sp))
	if candidates.is_empty():
		return 0

	var protected_entities: Dictionary = _get_s11_protected_entities(db, player_id, tick_met_set, past_ties, protected_person_ids, s11_ctx)
	for pl_id in db.dead_players_view():
		var spl: String = str(pl_id)
		protected_entities[spl] = true
		var prec_v: Variant = people_tbl.get(spl, null)
		if prec_v is Dictionary:
			var ml_v: Variant = (prec_v as Dictionary).get("met_list", null)
			if ml_v is Array:
				for mid in ml_v as Array:
					var sm: String = str(mid)
					if sm != "":
						protected_entities[sm] = true
	for pp in prior_player_recs:
		var ppid: String = str((pp as Dictionary).get("id", ""))
		if ppid != "":
			protected_entities[ppid] = true
		var pml_v: Variant = (pp as Dictionary).get("met_list", null)
		if pml_v is Array:
			for mid in pml_v as Array:
				var sm: String = str(mid)
				if sm != "":
					protected_entities[sm] = true
	var db_id_c: int = db.get_instance_id()
	var compacted_ids: Array = []
	for p in candidates:
		var pid: String = str(p.get("id", ""))
		if pid == "" or protected_entities.has(pid):
			continue
		if not db.ties_of_any(pid).is_empty():
			continue
		if _has_chronicle_or_biography_event(db, pid, player_id):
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
	return compacted_ids.size()

## S11 Spring-only settled/cancelled auction pruning: removes historical `"settled"` / `"cancelled"`
## auction records strictly past the 8-season retention window (`abs_season > settled_season + 8`)
## unless any pending Claim Box bucket references the auction's venue or any of its lots' items.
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
			for owner_k_v in (buckets_v as Dictionary):
				var owner_k: String = str(owner_k_v)
				var last_col: int = owner_k.rfind(":")
				if last_col > prefix_len:
					var c_place: String = owner_k.substr(prefix_len, last_col - prefix_len)
					if c_place != "":
						claim_places[c_place] = true
				var owned_map: Variant = owner_ix.get(owner_k)
				if owned_map is Dictionary:
					for ci_id in (owned_map as Dictionary):
						claim_items[str(ci_id)] = true
	var to_remove: Array[String] = []
	for raw_auc in db.all("auctions"):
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
		if aid == "":
			continue
		var pid_v: String = str(auc.get("place_id", ""))
		if pid_v != "" and claim_places.has(pid_v):
			continue
		var has_claimed_lot: bool = false
		if not claim_items.is_empty():
			var lots_v: Variant = auc.get("lots", null)
			if lots_v is Array:
				for raw_l in lots_v as Array:
					if raw_l is Dictionary:
						var lid: String = str((raw_l as Dictionary).get("item_id", ""))
						if lid != "" and claim_items.has(lid):
							has_claimed_lot = true
							break
		if has_claimed_lot:
			continue
		to_remove.append(aid)
	for aid in to_remove:
		db.remove("auctions", aid)
	if not to_remove.is_empty():
		_MarketAuctions.evict_db_cache(db.get_instance_id())
	return to_remove.size()

## S11 Spring-only log pruning (ADR-0014 / living-world-tick.md Rule 19):
## deletes non-news events strictly older than [param keep_years] (`event.year < year - keep_years`) via
## [method WorldDB.prune_events], preserving all Rule 19 exemptions: `news: true`, chronicles/hidden annals,
## player-referencing events, durable milestones, active tie-cause events, open quest/story/flag references,
## and events naming fixed-cast or player-known people.
## S11 Spring-only log pruning for non-news events older than [param keep_years].
static func prune_old_events(db: WorldDB, year: int, player_id: String, keep_years: int, tick_met_set: Dictionary, past_ties: Array, protected_person_ids: Dictionary, s11_ctx: Dictionary = {}) -> int:
	if keep_years <= 0:
		return 0
	var cutoff_year: int = year - keep_years
	var all_events: Array = db.all("events")
	if all_events.is_empty():
		return 0

	# Fast-path: check if ANY event is even eligible by age & non-news before building exemption sets.
	var candidates: Array = []
	for raw_ev in all_events:
		if not (raw_ev is Dictionary):
			continue
		var ev: Dictionary = raw_ev
		if int(ev.get("year", year)) >= cutoff_year:
			continue
		var data_v: Variant = ev.get("data", null)
		var data: Dictionary = data_v if data_v is Dictionary else {}
		if _is_truthy(data.get("news", false)):
			continue
		if _is_protected_event_header(ev, data, player_id):
			continue
		candidates.append(ev)
	if candidates.is_empty():
		return 0

	# Build Rule 19 exemption sets only when there is actually something old to prune.
	var protected_events: Dictionary = _collect_tie_cause_events(db)
	var protected_entities: Dictionary = _get_s11_protected_entities(db, player_id, tick_met_set, past_ties, protected_person_ids, s11_ctx)
	var to_prune: Array = []
	for ev in candidates:
		var eid: String = str(ev.get("id", ""))
		if eid == "" or protected_events.has(eid):
			continue
		var exempt: bool = false
		var ev_people: Variant = ev.get("people", null)
		if ev_people is Array:
			for raw_pid in (ev_people as Array):
				var spid: String = str(raw_pid)
				if spid == "":
					continue
				if protected_entities.has(spid):
					exempt = true
					break
				var prec: Dictionary = db.peek_record("people", spid)
				if not prec.is_empty():
					if bool(prec.get("is_player", false)) or bool(prec.get("prior_player", false)) \
							or bool(prec.get("prior_life", false)) or bool(prec.get("was_player", false)) \
							or str(prec.get("cast_key", "")) != "" \
							or bool(prec.get("fixed", false)) \
							or bool(prec.get("met_player", false)) or int(prec.get("attitude", 0)) != 0:
						exempt = true
						break
		if not exempt:
			to_prune.append(eid)
	if to_prune.is_empty():
		return 0
	return db.prune_events(to_prune)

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

static func _is_protected_event_header(ev: Dictionary, data: Dictionary, player_id: String) -> bool:
	var ev_type: String = str(ev.get("type", ""))
	# Chronicles, hidden annals, and authored history entries (Rule 13 & Rule 19).
	if ev_type == "chronicle" or ev_type == "hidden" or _is_truthy(data.get("chronicle", false)) \
			or _is_truthy(data.get("secret", false)) or data.has("tier") or data.has("id"):
		return true
	# Durable milestones (#32 / Rule 19) & The Way (#39) WorldDB facts/events (AC-DAO-14, AC-DAO-25).
	if _is_truthy(data.get("milestone", false)) or data.has("milestone_id") or _is_truthy(data.get("fact", false)) \
			or ev_type in ["realm_breakthrough", "tribulation", "codex_milestone", "sect_founded", "sect_fallen",
				"npc_dao_way", "dao_glimpse", "dao_capstone"]:
		return true
	# Any event referencing the player directly.
	if player_id != "":
		var ev_people: Variant = ev.get("people", null)
		if ev_people is Array and (ev_people as Array).has(player_id):
			return true
	return false

static func _collect_tie_cause_events(db: WorldDB) -> Dictionary:
	var out: Dictionary = {}
	for raw_t in db.all("ties"):
		if not (raw_t is Dictionary):
			continue
		var t: Dictionary = raw_t
		_mark_cause_event(out, t.get("soft", null))
		_mark_cause_event(out, t.get("debt", null))
		var feud_v: Variant = t.get("feud", null)
		if feud_v is Dictionary:
			for fk in (feud_v as Dictionary):
				_mark_cause_event(out, (feud_v as Dictionary)[fk])
		var hist_v: Variant = t.get("history", null)
		if hist_v is Array:
			for h in (hist_v as Array):
				_mark_cause_event(out, h)
	return out

static func _mark_cause_event(out: Dictionary, node: Variant) -> void:
	if not (node is Dictionary):
		return
	var d: Dictionary = node
	if d.has("event"):
		var ev_id: String = str(d.event)
		if ev_id != "":
			out[ev_id] = true
	if d.has("cause"):
		_mark_cause_event(out, d.cause)
	if d.has("death"):
		_mark_cause_event(out, d.death)
	if d.has("origin"):
		_mark_cause_event(out, d.origin)
	var dir_v: Variant = d.get("dir", null)
	if dir_v is Dictionary:
		for dk in (dir_v as Dictionary):
			_mark_cause_event(out, (dir_v as Dictionary)[dk])

static func _collect_protected_entities(db: WorldDB, player_id: String, tick_met_set: Dictionary, past_ties: Array, protected_person_ids: Dictionary) -> Dictionary:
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
	# World-table persisted prior lives / past_ties (Codex & Karmic Carryover #12 / Rule 19).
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
			var pl_v: Variant = wrec.get(pk, null)
			if pl_v is Array:
				for entry in pl_v as Array:
					_mark_past_tie_entity(out, entry)
					_mark_past_tie_entity(prior_ids_for_met, entry)
		var pt_v: Variant = wrec.get("past_ties", null)
		if pt_v is Array:
			for entry in pt_v as Array:
				_mark_past_tie_entity(out, entry)
	if not prior_ids_for_met.is_empty():
		var ptbl: Dictionary = db.table_view("people")
		for ppid in prior_ids_for_met:
			var prec_v: Variant = ptbl.get(ppid, null)
			if prec_v is Dictionary:
				var ml_v: Variant = (prec_v as Dictionary).get("met_list", null)
				if ml_v is Array:
					for mid in ml_v as Array:
						var sm: String = str(mid)
						if sm != "":
							out[sm] = true
	# Open quests (offerer, target, scopes).
	for raw_q in db.all("quests"):
		if not (raw_q is Dictionary):
			continue
		var q: Dictionary = raw_q
		var st: String = str(q.get("status", ""))
		if st in ["completed", "failed", "expired", "abandoned", "cancelled"]:
			continue
		for fk in ["offerer_id", "target_id", "npc_id", "root_id"]:
			var fv: String = str(q.get(fk, ""))
			if fv != "":
				out[fv] = true
		var sc: Variant = q.get("scopes", null)
		if sc is Dictionary:
			for sk in (sc as Dictionary):
				var sv: String = str((sc as Dictionary)[sk])
				if sv != "":
					out[sv] = true
	# Active stories.
	for raw_st in db.all("event_stories"):
		if not (raw_st is Dictionary):
			continue
		var srec: Dictionary = raw_st
		if str(srec.get("status", "")) != "active":
			continue
		var rid: String = str(srec.get("root_id", ""))
		if rid != "":
			out[rid] = true
		var sc: Variant = srec.get("scopes", null)
		if sc is Dictionary:
			for sk in (sc as Dictionary):
				var sv: String = str((sc as Dictionary)[sk])
				if sv != "":
					out[sv] = true
	# Held flags.
	for raw_fl in db.all("event_flags"):
		if not (raw_fl is Dictionary):
			continue
		var sc_id: String = str((raw_fl as Dictionary).get("scope_id", ""))
		if sc_id != "" and sc_id != "world":
			out[sc_id] = true
	return out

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
