class_name ScriptedWorldEvents
extends RefCounted
## Authored living-world milestone events engine (`assets/data/world_scripted_events.json`).
##
## Evaluates timed character & world events deterministically during each seasonal tick,
## respects player agency via `EventStore` world-scope flags (`scope: "world"`), applies
## defensive upgrade-only mutations to living cast members (realm/stage, sect rank, home,
## techniques, traits/coping, flavor gear, Dao awakening, ties, world flags) and systemic
## world ripples (`sect_relations`, `market_shock`, `reveal_places`, `place_scar`), logs News &
## Chronicle records, and persists fired/skipped outcomes in WorldDB (`world:w_scripted_events`)
## so every save/load roundtrip and native-vs-GDScript tick remains 100% deterministic.
##
## Usage:
## [codeblock]
## var fired_ids: Array = ScriptedWorldEvents.tick_season(db, gd, rng, year, season, news, builds)
## [/codeblock]

const _EventStore = preload("res://src/gameplay/events/event_store.gd")

## DataRegistry key for the authored scripted world events file.
const DATA_FILE := "world_scripted_events"
## WorldDB `world` table record id tracking fired and skipped scripted event outcomes.
const WORLD_STATE_ID := "w_scripted_events"
## Outcome marker persisted when a required cast member is dead or absent in the world.
const OUTCOME_SKIPPED_DEAD := "skipped_dead"
## Outcome marker persisted when no branch matches the current world flags.
const OUTCOME_SKIPPED_NO_BRANCH := "skipped_no_branch"
## Soft safety ceiling on an NPC's total item count before skipping optional `grant_gear`.
const MAX_NPC_ITEMS := 64


## Advances scripted living-world events for ([param year], [param season]).
## Reads events from [param events_override] (when an Array is supplied for DI/tests) or
## [method GameData.world_scripted_events]. Appends logged WorldDB event ids to [param news]
## (when non-null) and returns all event ids logged during this call.
static func tick_season(
	db: WorldDB,
	gd: GameData,
	_rng: RandomNumberGenerator,
	year: int,
	season: int,
	news: Array = [],
	builds: BuildGenerator = null,
	events_override: Variant = null
) -> Array:
	if db == null or gd == null:
		return []
	var events: Array = _resolve_events(gd, events_override)
	if events.is_empty():
		return []

	var state_rec: Dictionary = db.get_record("world", WORLD_STATE_ID)
	var fired: Dictionary = Dictionary(state_rec.get("fired", {})) if not state_rec.is_empty() else {}

	# Fast pass: check if any event is due and unfired before building lookup indices.
	var due_indices: Array[int] = []
	for i in events.size():
		var ev_v: Variant = events[i]
		if not (ev_v is Dictionary):
			continue
		var ev: Dictionary = ev_v as Dictionary
		var ev_id: String = str(ev.get("id", "")).strip_edges()
		if ev_id == "" or fired.has(ev_id):
			continue
		var ev_year: int = int(ev.get("year", 0))
		var ev_season: int = int(ev.get("season", 0))
		if year > ev_year or (year == ev_year and season >= ev_season):
			due_indices.append(i)
	if due_indices.is_empty():
		return []

	var spy: int = maxi(1, int(gd.cultivation_rules().get("seasons_per_year", 4)))
	var abs_season: int = year * spy + season
	var seed_str: String = _world_seed(db)
	var indices: Dictionary = _build_indices(db)
	var cast_by_key: Dictionary = indices.cast_by_key as Dictionary
	var sect_by_key: Dictionary = indices.sect_by_key as Dictionary
	var place_by_cid: Dictionary = indices.place_by_cid as Dictionary
	var authored_ranks: Dictionary = Dictionary(gd.world_gen().get("continent", {}).get("authored_rank", {}))

	var logged_ids: Array = []
	var state_dirty: bool = false

	for idx in due_indices:
		var ev: Dictionary = events[idx] as Dictionary
		var ev_id: String = str(ev.get("id", "")).strip_edges()
		if ev_id == "" or fired.has(ev_id):
			continue

		if not _all_required_alive(db, cast_by_key, Array(ev.get("requires_alive", []))):
			fired[ev_id] = OUTCOME_SKIPPED_DEAD
			state_dirty = true
			continue

		var branch: Dictionary = _select_branch(db, Array(ev.get("branches", [])), abs_season)
		if branch.is_empty():
			fired[ev_id] = OUTCOME_SKIPPED_NO_BRANCH
			state_dirty = true
			continue

		var branch_id: String = str(branch.get("branch_id", "default")).strip_edges()
		if branch_id == "":
			branch_id = "default"

		var mut_res: Dictionary = _apply_mutations(
			db, gd, builds, ev, branch, ev_id, branch_id, year, season, abs_season, seed_str,
			cast_by_key, sect_by_key, place_by_cid, authored_ranks
		)
		var eid: String = _emit_chronicle_and_news(
			db, ev, branch, ev_id, branch_id, year, season,
			cast_by_key, sect_by_key, place_by_cid, mut_res
		)
		if eid != "":
			logged_ids.append(eid)
			if news != null:
				news.append(eid)

		fired[ev_id] = branch_id
		state_dirty = true

	if state_dirty:
		var out_state: Dictionary = {"id": WORLD_STATE_ID, "fired": fired}
		db.put("world", out_state)

	return logged_ids


## Returns a copy of the persisted `{event_id: outcome}` map from [param db]
## (`branch_id`, [constant OUTCOME_SKIPPED_DEAD], or [constant OUTCOME_SKIPPED_NO_BRANCH]).
static func fired_events(db: WorldDB) -> Dictionary:
	if db == null:
		return {}
	var rec: Dictionary = db.get_record("world", WORLD_STATE_ID)
	if rec.is_empty():
		return {}
	var f_v: Variant = rec.get("fired", null)
	return (f_v as Dictionary).duplicate(true) if f_v is Dictionary else {}


## Returns true if [param event_id] has already fired or been skipped in [param db].
static func is_event_fired(db: WorldDB, event_id: String) -> bool:
	if db == null or event_id == "":
		return false
	var rec: Dictionary = db.get_record("world", WORLD_STATE_ID)
	if rec.is_empty():
		return false
	var f_v: Variant = rec.get("fired", null)
	return f_v is Dictionary and (f_v as Dictionary).has(event_id)


## Returns true when world-scope flag [param flag_name] is active in [param db] at [param abs_season].
## Reads the canonical [EventStore] `"world"` scope shared with [EventConditions] (`has_flag`, `scope: "world"`).
static func has_world_flag(db: WorldDB, flag_name: String, abs_season: int = 0) -> bool:
	if db == null or flag_name == "":
		return false
	return _EventStore.has_flag(db, "world", flag_name, abs_season)


## Sets persistent world-scope flag [param flag_name] in [param db] via [EventStore] (`scope: "world"`).
static func set_world_flag(db: WorldDB, flag_name: String, value: Variant = true) -> void:
	if db == null or flag_name == "":
		return
	_EventStore.set_flag(db, "world", flag_name, -1, value)


## Clears persistent world-scope flag [param flag_name] in [param db] via [EventStore] (`scope: "world"`).
static func clear_world_flag(db: WorldDB, flag_name: String) -> void:
	if db == null or flag_name == "":
		return
	_EventStore.clear_flag(db, "world", flag_name)


# --- Internal Helpers -----------------------------------------------------------------------------

static func _resolve_events(gd: GameData, events_override: Variant) -> Array:
	if events_override is Array:
		return events_override as Array
	if gd == null:
		return []
	var doc: Dictionary = gd.world_scripted_events()
	var evs_v: Variant = doc.get("events", null)
	return evs_v as Array if evs_v is Array else []


static func _world_seed(db: WorldDB) -> String:
	if db != null and db.has_record("world", "w_meta"):
		return str(db.get_record("world", "w_meta").get("seed", ""))
	return ""


static func _build_indices(db: WorldDB) -> Dictionary:
	var cast_by_key: Dictionary = {}
	for rec in db.all("people"):
		var ck_v: Variant = (rec as Dictionary).get("cast_key", null)
		if ck_v is String and not (ck_v as String).is_empty():
			var ck: String = ck_v as String
			if not cast_by_key.has(ck):
				cast_by_key[ck] = str((rec as Dictionary).get("id", ""))
	var sect_by_key: Dictionary = {}
	for srec in db.all("sects"):
		var sk_v: Variant = (srec as Dictionary).get("key", null)
		if sk_v is String and not (sk_v as String).is_empty():
			var sk: String = sk_v as String
			if not sect_by_key.has(sk):
				sect_by_key[sk] = str((srec as Dictionary).get("id", ""))
	var place_by_cid: Dictionary = {}
	for prec in db.all("places"):
		var pd: Dictionary = prec as Dictionary
		if pd.has("continent_id") and pd["continent_id"] != null:
			var cid: int = int(pd["continent_id"])
			if not place_by_cid.has(cid):
				place_by_cid[cid] = str(pd.get("id", ""))
	return {
		"cast_by_key": cast_by_key,
		"sect_by_key": sect_by_key,
		"place_by_cid": place_by_cid,
	}


static func _all_required_alive(db: WorldDB, cast_by_key: Dictionary, req_alive: Array) -> bool:
	for ck_v in req_alive:
		var ck: String = str(ck_v).strip_edges()
		if ck == "":
			continue
		var pid: String = str(cast_by_key.get(ck, ""))
		if pid == "":
			return false
		var prec: Dictionary = db.peek_record("people", pid)
		if prec.is_empty() or not bool(prec.get("alive", false)):
			return false
	return true


static func _select_branch(db: WorldDB, branches: Array, abs_season: int) -> Dictionary:
	for br_v in branches:
		if not (br_v is Dictionary):
			continue
		var br: Dictionary = br_v as Dictionary
		var ok: bool = true
		for rf_v in Array(br.get("requires_flags", [])):
			var rf: String = str(rf_v).strip_edges()
			if rf != "" and not has_world_flag(db, rf, abs_season):
				ok = false
				break
		if not ok:
			continue
		for ff_v in Array(br.get("forbidden_flags", [])):
			var ff: String = str(ff_v).strip_edges()
			if ff != "" and has_world_flag(db, ff, abs_season):
				ok = false
				break
		if ok:
			return br
	return {}


static func _apply_mutations(
	db: WorldDB,
	gd: GameData,
	builds: BuildGenerator,
	ev: Dictionary,
	branch: Dictionary,
	ev_id: String,
	branch_id: String,
	year: int,
	season: int,
	abs_season: int,
	seed_str: String,
	cast_by_key: Dictionary,
	sect_by_key: Dictionary,
	place_by_cid: Dictionary,
	authored_ranks: Dictionary
) -> Dictionary:
	var mut_v: Variant = branch.get("mutations", null)
	var mut: Dictionary = mut_v as Dictionary if mut_v is Dictionary else {}
	var primary_ck: String = str(mut.get("person", ev.get("cast_key", ""))).strip_edges()
	var primary_pid: String = str(cast_by_key.get(primary_ck, "")) if primary_ck != "" else ""
	var granted_items: Array = []
	var ripples := {
		"sect_relations": 0,
		"market_shocks": 0,
		"revealed_places": 0,
		"scarred_places": 0,
	}

	if mut.is_empty():
		return {"primary_ck": primary_ck, "primary_pid": primary_pid, "items": granted_items, "ripples": ripples}

	# 1. Person-scoped mutations (only when resolved person exists and is alive).
	if primary_pid != "":
		var prec: Dictionary = db.get_record("people", primary_pid)
		if not prec.is_empty() and bool(prec.get("alive", false)):
			var person_dirty: bool = false
			var realm_upgraded: bool = false
			var stage_upgraded: bool = false
			var target_ri: int = int(prec.get("realm_index", 0))
			var target_st: int = int(prec.get("stage", 0))
			var new_lv: int = int(prec.get("level", 1))

			# 1a. Dao awakening (applied BEFORE builds.on_breakthrough so authored Way takes precedence).
			var aw_v: Variant = mut.get("awaken_dao", null)
			if aw_v is Dictionary and not (aw_v as Dictionary).is_empty():
				if _apply_awaken_dao(db, gd, prec, primary_pid, aw_v as Dictionary, year, season):
					person_dirty = true

			# 1b. Upgrade-only realm & stage promotion (never regresses naturally advanced NPCs).
			if mut.has("realm") and mut["realm"] != null:
				var req_ri: int = _resolve_realm_index(gd, mut["realm"])
				if req_ri >= 0:
					var max_st: int = maxi(0, gd.stage_count(req_ri) - 1)
					var req_st: int = clampi(int(mut.get("stage", 0)), 0, max_st)
					var cur_ri: int = int(prec.get("realm_index", 0))
					var cur_st: int = int(prec.get("stage", 0))
					if req_ri > cur_ri or (req_ri == cur_ri and req_st > cur_st):
						realm_upgraded = req_ri > cur_ri
						stage_upgraded = (req_ri == cur_ri and req_st > cur_st)
						target_ri = req_ri
						target_st = req_st
						prec["realm_index"] = req_ri
						prec["stage"] = req_st
						new_lv = Ladder.stage_first_level(gd, req_ri, req_st)
						if new_lv > 0:
							prec["level"] = new_lv
							prec["level_peak"] = maxi(int(prec.get("level_peak", 0)), new_lv)
						var r_def: Dictionary = gd.realm(req_ri)
						if prec.has("lifespan") and r_def.has("lifespan"):
							prec["lifespan"] = float(r_def["lifespan"])
						if prec.has("max_tu_vi") and r_def.has("bottleneck_bar"):
							prec["max_tu_vi"] = float(r_def["bottleneck_bar"])
						if realm_upgraded:
							prec.erase("bt_fate")
						person_dirty = true

			# 1c. Sect rank update (safe: only if person is still in a sect).
			if mut.has("rank") and str(mut["rank"]).strip_edges() != "":
				if str(prec.get("sect_id", "")) != "":
					var raw_rank: String = str(mut["rank"]).strip_edges()
					prec["sect_rank"] = str(authored_ranks.get(raw_rank, raw_rank))
					person_dirty = true

			# 1d. Relocation (`home`: continent place id or WorldDB place id).
			if mut.has("home") and mut["home"] != null:
				var target_place: String = _resolve_place_id(db, place_by_cid, mut["home"])
				if target_place != "":
					prec["location_id"] = target_place
					prec["home_id"] = target_place
					person_dirty = true

			# 1e. Technique addition / layer upgrade (`add_tech`).
			var tech_v: Variant = mut.get("add_tech", null)
			if tech_v is Dictionary and not (tech_v as Dictionary).is_empty():
				if _apply_add_tech(db, gd, prec, primary_pid, tech_v as Dictionary):
					person_dirty = true
			elif tech_v is Array:
				for te in tech_v as Array:
					if te is Dictionary and _apply_add_tech(db, gd, prec, primary_pid, te as Dictionary):
						person_dirty = true

			# 1f. Traits (`grant_traits` + optional `set_coping`).
			var traits_v: Variant = mut.get("grant_traits", null)
			if traits_v is Array and not (traits_v as Array).is_empty():
				if _apply_grant_traits(db, gd, prec, traits_v as Array, abs_season):
					person_dirty = true
			var coping_s: String = str(mut.get("set_coping", "")).strip_edges()
			if coping_s != "" and gd.registry != null and gd.registry.has_file(NpcTraits.FILE):
				var res_c: String = NpcTraits.grant_v2(gd, prec, coping_s, abs_season, db)
				if res_c != "refused":
					person_dirty = true

			# 1g. Flavor gear (`grant_gear`).
			var gear_v: Variant = mut.get("grant_gear", null)
			if gear_v is Dictionary and not (gear_v as Dictionary).is_empty():
				var gid: String = _apply_grant_gear(db, gd, prec, primary_pid, gear_v as Dictionary, year, seed_str, ev_id, branch_id, 0)
				if gid != "":
					granted_items.append(gid)
					person_dirty = true
			elif gear_v is Array:
				var gi: int = 0
				for ge in gear_v as Array:
					if ge is Dictionary:
						var gid: String = _apply_grant_gear(db, gd, prec, primary_pid, ge as Dictionary, year, seed_str, ev_id, branch_id, gi)
						if gid != "":
							granted_items.append(gid)
							person_dirty = true
					gi += 1

			# 1h. Sync WorldDB indices, S2 People Sim SoA, and BuildGenerator caches.
			if person_dirty:
				db.put("people", prec)
				db.mark_hook_dirty(primary_pid)
				db.mark_s2_dirty(primary_pid)
				if builds != null and not bool(prec.get("is_player", false)) and not bool(prec.get("is_beast", false)):
					if realm_upgraded:
						builds.on_breakthrough(primary_pid, seed_str, abs_season, true)
						# Restore target_st > 0 if scripted breakthrough enters above stage 0.
						if target_st > 0:
							var live_p: Dictionary = db.get_record("people", primary_pid)
							if not live_p.is_empty():
								live_p["stage"] = target_st
								if new_lv > 0:
									live_p["level"] = new_lv
									live_p["level_peak"] = maxi(int(live_p.get("level_peak", 0)), new_lv)
								db.put("people", live_p)
								db.mark_s2_dirty(primary_pid)
					elif stage_upgraded:
						builds.on_stage_up(primary_pid, seed_str, abs_season, true, NAN, prec)
					else:
						BuildGenerator.erase_db_power_cache(db, primary_pid)
				else:
					BuildGenerator.erase_db_power_cache(db, primary_pid)

	# 2. Ties between living cast members (`ties_add`).
	var ties_v: Variant = mut.get("ties_add", null)
	if ties_v is Array and not (ties_v as Array).is_empty() and Ties.enabled(gd):
		for t_raw in ties_v as Array:
			if not (t_raw is Dictionary):
				continue
			var td: Dictionary = t_raw as Dictionary
			var ck_a: String = str(td.get("a", "")).strip_edges()
			var ck_b: String = str(td.get("b", "")).strip_edges()
			var pid_a: String = str(cast_by_key.get(ck_a, ""))
			var pid_b: String = str(cast_by_key.get(ck_b, ""))
			if pid_a == "" or pid_b == "" or pid_a == pid_b:
				continue
			var pa: Dictionary = db.peek_record("people", pid_a)
			var pb: Dictionary = db.peek_record("people", pid_b)
			if pa.is_empty() or pb.is_empty() or not bool(pa.get("alive", false)) or not bool(pb.get("alive", false)):
				continue
			var tkind: String = str(td.get("kind", "friend")).strip_edges()
			var delta: int = int(td.get("delta", 20))
			var cause := {"kind": "scripted_event", "event": ev_id}
			if tkind == "debt":
				Ties.write_debt(gd, db, pid_a, pid_b, delta, abs_season, {"cause": cause})
			elif tkind in Ties.PINNED:
				Ties.add_pinned(gd, db, pid_a, pid_b, tkind, abs_season, true)
			elif tkind in Ties.SOFT:
				Ties.write_soft(gd, db, pid_a, pid_b, tkind, delta, abs_season, {"cause": cause})

	# 3. Persistent world flags (`set_world_flags` / optional `clear_world_flags`).
	for wf_v in Array(mut.get("set_world_flags", [])):
		var wf: String = str(wf_v).strip_edges()
		if wf != "":
			set_world_flag(db, wf, true)
	for cf_v in Array(mut.get("clear_world_flags", [])):
		var cf: String = str(cf_v).strip_edges()
		if cf != "":
			clear_world_flag(db, cf)

	# 4. Systemic world-ripple mutations (zero RNG draws, strict MoneyLedger Formula H conservation).
	# 4a. Bidirectional sect diplomatic attitude shifts (`sect_relations`).
	var sr_v: Variant = mut.get("sect_relations", null)
	if sr_v is Array and not (sr_v as Array).is_empty():
		ripples["sect_relations"] = _apply_sect_relations(db, sect_by_key, sr_v as Array)

	# 4b. Regional market price & event_shocks ripples (`market_shock`).
	var ms_v: Variant = mut.get("market_shock", null)
	if ms_v is Dictionary and not (ms_v as Dictionary).is_empty():
		ripples["market_shocks"] = _apply_market_shocks(db, gd, sect_by_key, [ms_v], abs_season)
	elif ms_v is Array and not (ms_v as Array).is_empty():
		ripples["market_shocks"] = _apply_market_shocks(db, gd, sect_by_key, ms_v as Array, abs_season)

	# 4c. Hidden place / secret realm discovery (`reveal_places`).
	var rp_v: Variant = mut.get("reveal_places", null)
	if rp_v is Array and not (rp_v as Array).is_empty():
		ripples["revealed_places"] = _apply_reveal_places(db, place_by_cid, rp_v as Array)

	# 4d. Qi density & element-share land scarring (`place_scar`).
	var ps_v: Variant = mut.get("place_scar", null)
	if ps_v is Dictionary and not (ps_v as Dictionary).is_empty():
		ripples["scarred_places"] = _apply_place_scars(db, gd, place_by_cid, [ps_v], year, season, ev_id)
	elif ps_v is Array and not (ps_v as Array).is_empty():
		ripples["scarred_places"] = _apply_place_scars(db, gd, place_by_cid, ps_v as Array, year, season, ev_id)

	return {"primary_ck": primary_ck, "primary_pid": primary_pid, "items": granted_items, "ripples": ripples}


static func _resolve_sect_id(db: WorldDB, sect_by_key: Dictionary, raw_val: Variant) -> String:
	var s: String = str(raw_val).strip_edges()
	if s == "":
		return ""
	if sect_by_key.has(s):
		return str(sect_by_key[s])
	return s if db.has_record("sects", s) else ""


static func _apply_sect_relations(db: WorldDB, sect_by_key: Dictionary, entries: Array) -> int:
	var count: int = 0
	for raw_e in entries:
		if not (raw_e is Dictionary):
			continue
		var entry: Dictionary = raw_e as Dictionary
		var sid_a: String = _resolve_sect_id(db, sect_by_key, entry.get("a", ""))
		var sid_b: String = _resolve_sect_id(db, sect_by_key, entry.get("b", ""))
		if sid_a == "" or sid_b == "" or sid_a == sid_b:
			continue
		var sa: Dictionary = db.get_record("sects", sid_a)
		var sb: Dictionary = db.get_record("sects", sid_b)
		if sa.is_empty() or sb.is_empty():
			continue
		var delta: float = float(entry.get("delta", 0.0))
		var att_a: Dictionary = Dictionary(sa.get("attitude", {})).duplicate(false)
		att_a[sid_b] = clampf(float(att_a.get(sid_b, 0.0)) + delta, -100.0, 100.0)
		sa["attitude"] = att_a
		db.put("sects", sa)
		var att_b: Dictionary = Dictionary(sb.get("attitude", {})).duplicate(false)
		att_b[sid_a] = clampf(float(att_b.get(sid_a, 0.0)) + delta, -100.0, 100.0)
		sb["attitude"] = att_b
		db.put("sects", sb)
		count += 1
	return count


static func _apply_market_shocks(db: WorldDB, gd: GameData, sect_by_key: Dictionary, entries: Array, abs_season: int) -> int:
	var count: int = 0
	var eco_cfg: Dictionary = gd.file(WorldEconomy.FILE).get("classes", {}) if (gd.registry != null and gd.registry.has_file(WorldEconomy.FILE)) else {}
	var p_min_map: Dictionary = Dictionary(eco_cfg.get("p_min", {}))
	var p_max_map: Dictionary = Dictionary(eco_cfg.get("p_max", {}))
	for raw_e in entries:
		if not (raw_e is Dictionary):
			continue
		var entry: Dictionary = raw_e as Dictionary
		var sid: String = _resolve_sect_id(db, sect_by_key, entry.get("sect", ""))
		if sid == "":
			continue
		var mk: Dictionary = db.get_record(WorldEconomy.TABLE, WorldEconomy.market_id(sid))
		if mk.is_empty():
			continue
		var gk: String = str(entry.get("good_kind", entry.get("class_id", "herb"))).strip_edges()
		if gk == "":
			gk = "herb"
		var delta: float = clampf(float(entry.get("delta", 0.15)), -0.6, 1.0)
		var dur: int = clampi(int(entry.get("duration_seasons", 4)), 1, 24)
		var p_min: float = float(p_min_map.get(gk, 0.5))
		var p_max: float = float(p_max_map.get(gk, 3.0))
		var classes: Dictionary = Dictionary(mk.get("classes", {}))
		for cid in classes:
			if str(cid) == gk or str(Dictionary(classes[cid]).get("kind", "")) == gk:
				var cl: Dictionary = classes[cid]
				cl["p"] = clampf(float(cl.get("p", 1.0)) * (1.0 + delta), p_min, p_max)
		if mk.has("crafted") and mk["crafted"] is Dictionary:
			var crafted: Dictionary = mk["crafted"] as Dictionary
			for ccid in crafted:
				if str(ccid) == gk or str(Dictionary(crafted[ccid]).get("kind", "")) == gk:
					var ccl: Dictionary = crafted[ccid]
					ccl["p"] = clampf(float(ccl.get("p", 1.0)) * (1.0 + delta), p_min, p_max)
		var shocks: Array = Array(mk.get("event_shocks", [])).duplicate(false)
		shocks.append({"kind": gk, "delta": delta, "expires_season": abs_season + dur})
		mk["event_shocks"] = shocks
		db.put(WorldEconomy.TABLE, mk)
		count += 1
	return count


static func _apply_reveal_places(db: WorldDB, place_by_cid: Dictionary, entries: Array) -> int:
	var count: int = 0
	for val in entries:
		var target_pl: String = _resolve_place_id(db, place_by_cid, val)
		if target_pl == "":
			continue
		var pl_rec: Dictionary = db.get_record("places", target_pl)
		if pl_rec.is_empty():
			continue
		if bool(pl_rec.get("hidden", false)):
			pl_rec["hidden"] = false
			db.put("places", pl_rec)
			MapProduction.invalidate_settle_grid(db)
			WorldSimBackend.invalidate_geo_cache(db)
			count += 1
	return count


static func _apply_place_scars(
	db: WorldDB,
	gd: GameData,
	place_by_cid: Dictionary,
	entries: Array,
	year: int,
	season: int,
	ev_id: String
) -> int:
	var count: int = 0
	for raw_e in entries:
		if not (raw_e is Dictionary):
			continue
		var entry: Dictionary = raw_e as Dictionary
		var sc_pl: String = _resolve_place_id(db, place_by_cid, entry.get("place", entry.get("place_id", null)))
		if sc_pl == "":
			continue
		var sc_rec: Dictionary = db.get_record("places", sc_pl)
		if sc_rec.is_empty() or not sc_rec.has("density"):
			continue
		var push_v: Variant = entry.get("push", {})
		var push_d: Dictionary = push_v as Dictionary if push_v is Dictionary else {}
		var cause_s: String = str(entry.get("cause", ev_id)).strip_edges()
		if cause_s == "":
			cause_s = ev_id
		if MapChange.scar(db, sc_pl, float(entry.get("d_density", -0.05)), push_d, year, season, cause_s, gd):
			count += 1
	return count


static func _resolve_realm_index(gd: GameData, val: Variant) -> int:
	if typeof(val) == TYPE_INT or typeof(val) == TYPE_FLOAT:
		var idx: int = int(val)
		return idx if (idx >= 0 and idx < gd.realms().size()) else -1
	var s: String = str(val).strip_edges()
	if s.is_valid_int():
		var idx: int = int(s)
		return idx if (idx >= 0 and idx < gd.realms().size()) else -1
	return gd.realm_index(s)


static func _resolve_place_id(db: WorldDB, place_by_cid: Dictionary, home_val: Variant) -> String:
	if typeof(home_val) == TYPE_INT or typeof(home_val) == TYPE_FLOAT:
		return str(place_by_cid.get(int(home_val), ""))
	var hs: String = str(home_val).strip_edges()
	if hs == "":
		return ""
	if hs.is_valid_int():
		var by_c: String = str(place_by_cid.get(int(hs), ""))
		if by_c != "":
			return by_c
	return hs if db.has_record("places", hs) else ""


static func _apply_add_tech(db: WorldDB, gd: GameData, prec: Dictionary, pid: String, td: Dictionary) -> bool:
	var tech_id: String = str(td.get("tech", td.get("id", ""))).strip_edges()
	if tech_id == "":
		return false
	var tpl: Dictionary = gd.tech_template(tech_id)
	if tpl.is_empty():
		return false
	var target_layer: int = maxi(1, int(td.get("layer", 1)))
	var techs_v: Variant = prec.get("techniques", null)
	var techs: Dictionary = techs_v as Dictionary if techs_v is Dictionary else {}
	var manual: Dictionary = ItemFactory.new(gd).manual_from_template(tpl)
	var key: String = str(manual.get("tech_id", tech_id))
	var max_layers: int = maxi(1, int(manual.get("layers", tpl.get("layers", 9))))
	var clamped_layer: int = clampi(target_layer, 1, max_layers)
	if techs.has(key) and techs[key] is Dictionary:
		var cur_entry: Dictionary = techs[key] as Dictionary
		var cur_l: int = int(cur_entry.get("layer", 1))
		if clamped_layer > cur_l:
			cur_entry["layer"] = clamped_layer
			prec["techniques"] = techs
			return true
		return false
	manual["owner_id"] = pid
	db.add("items", manual)
	var def: Dictionary = {}
	for k in ["tech_id", "name", "tier", "tech_kind", "names", "layers", "bonuses", "passives", "abilities", "seal_clusters", "origin"]:
		def[k] = manual.get(k)
	if manual.has("effects") and manual.get("effects") is Array and not (manual.get("effects") as Array).is_empty():
		def["effects"] = (manual.get("effects") as Array).duplicate(true)
	techs[key] = {"def": def, "layer": clamped_layer, "mastery": 0.0, "seal_seasons": 0}
	prec["techniques"] = techs
	return true


static func _apply_grant_traits(db: WorldDB, gd: GameData, prec: Dictionary, traits_arr: Array, abs_season: int) -> bool:
	if gd.registry == null or not gd.registry.has_file(NpcTraits.FILE):
		return false
	var cat: Dictionary = NpcTraits.catalogue(gd)
	var changed: bool = false
	for raw_t in traits_arr:
		var raw_s: String = str(raw_t).strip_edges()
		if raw_s == "":
			continue
		var tid: String = raw_s if cat.by_id.has(raw_s) else str(cat.by_name.get(raw_s.to_lower(), ""))
		if tid == "":
			continue
		var kind: String = str(cat.kind.get(tid, ""))
		if kind == "gained":
			var nt_v: Variant = prec.get("npc_traits", null)
			var already: bool = false
			if nt_v is Dictionary:
				for ge in Array((nt_v as Dictionary).get("gained", [])):
					if ge is Dictionary and str((ge as Dictionary).get("id", "")) == tid:
						already = true
						break
			if not already:
				var res: String = NpcTraits.grant(gd, prec, tid, abs_season, "", db)
				if res != "refused":
					changed = true
		elif kind in ["path", "lifestyle", "health", "coping"]:
			var res2: String = NpcTraits.grant_v2(gd, prec, tid, abs_season, db)
			if res2 != "refused":
				changed = true
	return changed


static func _apply_grant_gear(
	db: WorldDB,
	gd: GameData,
	prec: Dictionary,
	pid: String,
	gear_d: Dictionary,
	year: int,
	seed_str: String,
	ev_id: String,
	branch_id: String,
	gear_idx: int
) -> String:
	if db.items_of(pid).size() >= MAX_NPC_ITEMS:
		return ""
	var items := ItemFactory.new(gd)
	var ri: int = int(prec.get("realm_index", 0))
	var art: Dictionary = {}
	if gear_d.has("named") and str(gear_d["named"]).strip_edges() != "":
		art = items.named_artifact(str(gear_d["named"]).strip_edges(), ri, db, year)
	else:
		var base_id: String = str(gear_d.get("base", "")).strip_edges()
		if base_id == "" or gd.artifact_base(base_id).is_empty():
			return ""
		var item_rng := RandomNumberGenerator.new()
		item_rng.seed = RngUtils.stable_hash("swe_gear:%s:%s:%s:%d" % [seed_str, ev_id, branch_id, gear_idx])
		art = items.artifact(item_rng, ri, int(gear_d.get("grade", 1)), str(gear_d.get("element", "none")), base_id)
	if art.is_empty():
		return ""
	var name_vi: String = str(gear_d.get("name_vi", "")).strip_edges()
	var name_en: String = str(gear_d.get("name_en", "")).strip_edges()
	if name_vi != "":
		art["name"] = name_vi
		art["name_vi"] = name_vi
	if name_en != "":
		art["name_en"] = name_en
	art["owner_id"] = pid
	art["authored_scripted"] = true
	return db.add("items", art)


static func _apply_awaken_dao(
	db: WorldDB,
	gd: GameData,
	prec: Dictionary,
	pid: String,
	aw: Dictionary,
	year: int,
	season: int
) -> bool:
	var raw_way: String = str(aw.get("way_id", "")).strip_edges()
	var live_way: String = DaoWay.resolve_live_way_id(gd, raw_way, "")
	if live_way == "":
		return false
	var wu: Array = Character.normalize_ways_unlocked(prec.get("ways_unlocked", []))
	var added: bool = not wu.has(live_way)
	if added:
		wu.append(live_way)
	prec["ways_unlocked"] = wu
	if str(prec.get("canonical_dao", "")).strip_edges() == "":
		prec["canonical_dao"] = live_way
	var facet: String = str(aw.get("facet", "")).strip_edges()
	if facet != "":
		prec["dao_facet"] = facet
	if live_way == DaoWay.AVATAR_WAY_ID and str(prec.get("avatar_way_id", "")).strip_edges() == "":
		prec["avatar_way_id"] = live_way
	var sd_v: Variant = prec.get("scripted_dao", null)
	if sd_v is Dictionary and not (sd_v as Dictionary).is_empty():
		var sd: Dictionary = (sd_v as Dictionary).duplicate(true)
		sd["awakened"] = true
		prec["scripted_dao"] = sd
	if added:
		DaoWay.log_npc_way_fact(db, gd, pid, str(prec.get("name", pid)), str(prec.get("location_id", "")), int(prec.get("realm_index", 0)), live_way, year, season)
	return true


static func _emit_chronicle_and_news(
	db: WorldDB,
	ev: Dictionary,
	branch: Dictionary,
	ev_id: String,
	branch_id: String,
	year: int,
	season: int,
	cast_by_key: Dictionary,
	sect_by_key: Dictionary,
	place_by_cid: Dictionary,
	mut_res: Dictionary
) -> String:
	var chron_v: Variant = branch.get("chronicle", null)
	var chron: Dictionary = chron_v as Dictionary if chron_v is Dictionary else {}
	var text_vi: String = str(chron.get("text_vi", "")).strip_edges()
	var text_en: String = str(chron.get("text_en", "")).strip_edges()
	var headline_vi: String = str(branch.get("headline_vi", "")).strip_edges()
	var headline_en: String = str(branch.get("headline_en", "")).strip_edges()
	if headline_vi == "" and text_vi != "":
		headline_vi = _first_sentence(text_vi)
	if headline_en == "" and text_en != "":
		headline_en = _first_sentence(text_en)
	var body_text: String = text_vi if text_vi != "" else (headline_vi if headline_vi != "" else (text_en if text_en != "" else headline_en))
	if body_text == "":
		return ""

	var people_refs: Array = []
	var seen_refs: Dictionary = {}
	for ck_v in Array(chron.get("people", [])):
		var pid: String = str(cast_by_key.get(str(ck_v).strip_edges(), ""))
		if pid != "" and not seen_refs.has(pid):
			seen_refs[pid] = true
			people_refs.append(pid)
	var primary_pid: String = str(mut_res.get("primary_pid", ""))
	if primary_pid != "" and not seen_refs.has(primary_pid):
		seen_refs[primary_pid] = true
		people_refs.append(primary_pid)
	for sk_v in Array(chron.get("sects", [])):
		var sid: String = str(sect_by_key.get(str(sk_v).strip_edges(), ""))
		if sid != "" and not seen_refs.has(sid):
			seen_refs[sid] = true
			people_refs.append(sid)
	var ev_sect: String = str(ev.get("sect", "")).strip_edges()
	if ev_sect != "":
		var ev_sid: String = str(sect_by_key.get(ev_sect, ""))
		if ev_sid != "" and not seen_refs.has(ev_sid):
			seen_refs[ev_sid] = true
			people_refs.append(ev_sid)

	var place_refs: Array = []
	if chron.has("place") and chron["place"] != null:
		var pl_id: String = _resolve_place_id(db, place_by_cid, chron["place"])
		if pl_id != "":
			place_refs.append(pl_id)
	if place_refs.is_empty() and primary_pid != "":
		var p_loc: String = str(db.peek_record("people", primary_pid).get("location_id", ""))
		if p_loc != "":
			place_refs.append(p_loc)

	var chron_id: String = str(chron.get("id", "SWE-%s-%s" % [ev_id, branch_id])).strip_edges()
	var tier: String = str(chron.get("tier", "annal")).strip_edges()
	var kind: String = str(chron.get("kind", "scripted_world_event")).strip_edges()
	if kind == "":
		kind = "scripted_world_event"

	var data: Dictionary = {
		"id": chron_id,
		"tier": tier,
		"authored": true,
		"scripted": true,
		"chronicle": true,
		"newsworthy": true,
		"scripted_event_id": ev_id,
		"branch_id": branch_id,
		"cast_key": str(mut_res.get("primary_ck", "")),
		"text_vi": text_vi,
		"text_en": text_en,
		"headline_vi": headline_vi,
		"headline_en": headline_en,
	}
	var ripples_v: Variant = mut_res.get("ripples", null)
	if ripples_v is Dictionary:
		var rd: Dictionary = ripples_v as Dictionary
		var any_ripple: bool = (
			int(rd.get("sect_relations", 0)) > 0
			or int(rd.get("market_shocks", 0)) > 0
			or int(rd.get("revealed_places", 0)) > 0
			or int(rd.get("scarred_places", 0)) > 0
		)
		if any_ripple:
			data["ripples"] = rd.duplicate()
	return db.log_event(year, season, kind, body_text, people_refs, place_refs, Array(mut_res.get("items", [])), data)


static func _first_sentence(text: String) -> String:
	var s: String = text.strip_edges()
	if s == "":
		return ""
	var best: int = -1
	for sep in [". ", "! ", "? ", "。", "！", "？"]:
		var idx: int = s.find(sep)
		if idx >= 0 and (best < 0 or idx < best):
			best = idx + (1 if sep.length() > 1 else sep.length())
	if best > 0:
		return s.substr(0, best).strip_edges()
	return s
