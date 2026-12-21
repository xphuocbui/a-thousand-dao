class_name ScriptedWorldEvents
extends RefCounted
## Authored living-world milestone events engine (`assets/data/world_scripted_events.json`).
##
## Evaluates timed character & world events deterministically during each seasonal tick,
## respects player agency via `EventStore` world-scope flags (`scope: "world"`), applies
## defensive upgrade-only mutations to living cast members (realm/stage, sect rank, home,
## techniques, traits/coping, flavor gear, Dao awakening, ties, world flags), systemic world
## ripples (`sect_relations`, `market_shock`, `reveal_places`, `place_scar`), geopolitical
## mutations (`sect_diplomacy`, `sect_war_start`, `sect_war_end`, `trade_partnership`,
## `royal_marriage`, `vassal_loyalty`), and macro world-era mutations (`region_qi_shift`,
## `great_project_start`, `technique_dissemination`), logs News & Chronicle records, and persists
## fired/skipped outcomes in WorldDB (`world:w_scripted_events`) so every save/load roundtrip and
## native-vs-GDScript tick remains 100% deterministic.
##
## Usage:
## [codeblock]
## var fired_ids: Array = ScriptedWorldEvents.tick_season(db, gd, rng, year, season, news, builds)
## [/codeblock]

const _EventStore = preload("res://src/gameplay/events/event_store.gd")
const _GreatProjectsSim = preload("res://src/gameplay/world/great_projects_sim.gd")

## DataRegistry key for the authored scripted world events file.
const DATA_FILE := "world_scripted_events"
## WorldDB `world` table record id tracking fired and skipped scripted event outcomes.
const WORLD_STATE_ID := "w_scripted_events"
## Canonical `world:w_npc_arcs.actor_claims` reservation owner for `ScriptedWorldEvents` (`ADR-0017` D5.1).
const CLAIM_OWNER := "scripted"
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
	var due_indices: Array[int] = []
	for i in events.size():
		if not (events[i] is Dictionary):
			continue
		var ev: Dictionary = events[i] as Dictionary
		var ev_id: String = str(ev.get("id", "")).strip_edges()
		if ev_id == "" or fired.has(ev_id):
			continue
		var ev_year: int = int(ev.get("year", 0))
		if year > ev_year or (year == ev_year and season >= int(ev.get("season", 0))):
			due_indices.append(i)
	if due_indices.is_empty():
		return []

	var spy: int = maxi(1, int(gd.cultivation_rules().get("seasons_per_year", 4)))
	var abs_season: int = year * spy + season
	var indices: Dictionary = _build_indices(db)
	var ctx := {
		"db": db,
		"gd": gd,
		"builds": builds,
		"year": year,
		"season": season,
		"abs_season": abs_season,
		"seed_str": str(db.get_record("world", "w_meta").get("seed", "")) if db.has_record("world", "w_meta") else "",
		"cast_by_key": indices.cast_by_key,
		"sect_by_key": indices.sect_by_key,
		"place_by_cid": indices.place_by_cid,
		"region_by_cid": indices.region_by_cid,
		"authored_ranks": Dictionary(gd.world_gen().get("continent", {}).get("authored_rank", {})),
	}
	var logged_ids: Array = []
	var state_dirty: bool = false

	for idx in due_indices:
		var ev: Dictionary = events[idx] as Dictionary
		var ev_id: String = _str(ev, "id")
		if ev_id == "" or fired.has(ev_id):
			continue
		var claim_ref: String = "scripted:" + ev_id
		var actor_res: Dictionary = _resolve_actors_or_fallback(
			db, ctx.cast_by_key as Dictionary, ctx.sect_by_key as Dictionary, ev, abs_season, claim_ref
		)
		if not bool(actor_res.get("ok", false)):
			WorldTicker.release_actor_claims(db, CLAIM_OWNER, claim_ref)
			fired[ev_id] = OUTCOME_SKIPPED_DEAD
			state_dirty = true
			continue
		var branch: Dictionary = _select_branch(ctx, ev, _arr(ev, "branches"), abs_season, actor_res, claim_ref)
		if branch.is_empty():
			WorldTicker.release_actor_claims(db, CLAIM_OWNER, claim_ref)
			fired[ev_id] = OUTCOME_SKIPPED_NO_BRANCH
			state_dirty = true
			continue
		var branch_id: String = _str(branch, "branch_id", "default")
		if branch_id == "":
			branch_id = "default"
		var is_legacy: bool = bool(actor_res.get("is_legacy", false))
		var mut_res: Dictionary = _apply_mutations(ctx, ev, branch, ev_id, branch_id, actor_res)
		var eid: String = _emit_chronicle_and_news(ctx, ev, branch, ev_id, branch_id, mut_res, actor_res)
		if eid != "":
			logged_ids.append(eid)
			if news != null:
				news.append(eid)
		var rel_id: String = _str(branch, "release_claim_id")
		if rel_id == "":
			rel_id = _str(ev, "release_claim_id")
		if rel_id != "":
			release_scripted_claim(db, rel_id)
		_record_scripted_claims(db, ev, branch, ctx.cast_by_key as Dictionary, actor_res, mut_res, claim_ref, abs_season)
		var outcome_id: String = branch_id
		if bool(mut_res.get("wedding_attempted", false)) and not bool(mut_res.get("wedding_performed", false)):
			outcome_id = "%s:pact_only" % branch_id if int(mut_res.get("diplomatic_pacts", 0)) > 0 else "%s:marriage_blocked" % branch_id
		fired[ev_id] = ("%s:legacy" % outcome_id) if is_legacy else outcome_id
		state_dirty = true

	if state_dirty:
		db.put("world", {"id": WORLD_STATE_ID, "fired": fired})
	return logged_ids


## Returns a copy of the persisted `{event_id: outcome}` map from [param db]
## (`branch_id`, [constant OUTCOME_SKIPPED_DEAD], or [constant OUTCOME_SKIPPED_NO_BRANCH]).
static func fired_events(db: WorldDB) -> Dictionary:
	return _dict(db.get_record("world", WORLD_STATE_ID), "fired").duplicate(true) if db != null else {}


## Returns true if [param event_id] has already fired or been skipped in [param db].
static func is_event_fired(db: WorldDB, event_id: String) -> bool:
	return db != null and event_id != "" and _dict(db.get_record("world", WORLD_STATE_ID), "fired").has(event_id)


## Returns true when world-scope flag [param flag_name] is active in [param db] at [param abs_season].
## Reads the canonical [EventStore] `"world"` scope shared with [EventConditions] (`has_flag`, `scope: "world"`).
static func has_world_flag(db: WorldDB, flag_name: String, abs_season: int = 0) -> bool:
	return db != null and flag_name != "" and _EventStore.has_flag(db, "world", flag_name, abs_season)


## Sets persistent world-scope flag [param flag_name] in [param db] via [EventStore] (`scope: "world"`).
static func set_world_flag(db: WorldDB, flag_name: String, value: Variant = true) -> void:
	if db != null and flag_name != "":
		_EventStore.set_flag(db, "world", flag_name, -1, value)


## Clears persistent world-scope flag [param flag_name] in [param db] via [EventStore] (`scope: "world"`).
static func clear_world_flag(db: WorldDB, flag_name: String) -> void:
	if db != null and flag_name != "":
		_EventStore.clear_flag(db, "world", flag_name)


## Releases any active `world:w_npc_arcs.actor_claims` held by `ScriptedWorldEvents` for [param ev_id].
static func release_scripted_claim(db: WorldDB, ev_id: String) -> int:
	if db == null:
		return 0
	var clean_id: String = ev_id.strip_edges()
	if clean_id == "":
		return 0
	var ref_id: String = clean_id if clean_id.begins_with("scripted:") else ("scripted:" + clean_id)
	return WorldTicker.release_actor_claims(db, CLAIM_OWNER, ref_id)


static func _record_scripted_claims(
	db: WorldDB,
	ev: Dictionary,
	branch: Dictionary,
	cast_by_key: Dictionary,
	actor_res: Dictionary,
	mut_res: Dictionary,
	claim_ref: String,
	abs_season: int
) -> void:
	if db == null or claim_ref == "" or abs_season < 0:
		return
	var claim_span: int = maxi(0, int(branch.get("claim_seasons", ev.get("claim_seasons", 0))))
	if claim_span <= 0 and not db.has_record("world", WorldDB.NPC_ARCS_RECORD_ID):
		return
	var pids: Array[String] = []
	var seen: Dictionary = {}
	var primary_pid: String = str(mut_res.get("primary_pid", "")).strip_edges()
	if primary_pid != "" and not seen.has(primary_pid):
		seen[primary_pid] = true
		pids.append(primary_pid)
	var remapped: Dictionary = _dict(actor_res, "remapped")
	for raw_pid in remapped.values():
		var rpid: String = str(raw_pid).strip_edges()
		if rpid != "" and not seen.has(rpid):
			seen[rpid] = true
			pids.append(rpid)
	var explicit_claims: Array = _arr(branch, "claim_actors")
	if explicit_claims.is_empty():
		explicit_claims = _arr(ev, "claim_actors")
	for raw_a in explicit_claims:
		var apid: String = _resolve_person_id(db, cast_by_key, raw_a)
		if apid != "" and not seen.has(apid):
			seen[apid] = true
			pids.append(apid)
	var until_s: int = abs_season + claim_span
	for pid in pids:
		WorldTicker.try_claim_actors(db, [pid], CLAIM_OWNER, claim_ref, until_s, abs_season)


# --- Internal Helpers -----------------------------------------------------------------------------


static func _dict(d: Dictionary, key: String) -> Dictionary:
	var v: Variant = d.get(key, null)
	return v as Dictionary if v is Dictionary else {}


static func _arr(d: Dictionary, key: String) -> Array:
	var v: Variant = d.get(key, null)
	return v as Array if v is Array else []


static func _str(d: Dictionary, key: String, fallback: String = "") -> String:
	return str(d.get(key, fallback)).strip_edges()


static func _str_only(d: Dictionary, key: String) -> String:
	var v: Variant = d.get(key, null)
	return (v as String).strip_edges() if v is String else ""


static func _resolve_events(gd: GameData, events_override: Variant) -> Array:
	if events_override is Array:
		return events_override as Array
	return _arr(gd.world_scripted_events(), "events") if gd != null else []


static func _index_str(db: WorldDB, table: String, field: String) -> Dictionary:
	var out := {}
	for rec in db.all(table):
		var kv: Variant = (rec as Dictionary).get(field, null)
		if kv is String and not (kv as String).is_empty() and not out.has(kv):
			out[kv] = str((rec as Dictionary).get("id", ""))
	return out


static func _build_indices(db: WorldDB) -> Dictionary:
	var cast_by_key := {}
	for rec_v in db.table_view("people").values():
		if rec_v is Dictionary:
			var rec: Dictionary = rec_v as Dictionary
			var kv: Variant = rec.get("cast_key", null)
			if kv is String and not (kv as String).is_empty() and not cast_by_key.has(kv):
				cast_by_key[kv] = str(rec.get("id", ""))
	var place_by_cid := {}
	for prec in db.all("places"):
		var pd: Dictionary = prec as Dictionary
		if pd.has("continent_id") and pd["continent_id"] != null:
			var cid: int = int(pd["continent_id"])
			if not place_by_cid.has(cid):
				place_by_cid[cid] = str(pd.get("id", ""))
	var region_by_cid := {}
	for rrec in db.all("regions"):
		var rd: Dictionary = rrec as Dictionary
		if rd.has("continent_id") and rd["continent_id"] != null:
			var rcid: int = int(rd["continent_id"])
			if not region_by_cid.has(rcid):
				region_by_cid[rcid] = str(rd.get("id", ""))
	return {
		"cast_by_key": cast_by_key,
		"sect_by_key": _index_str(db, "sects", "key"),
		"place_by_cid": place_by_cid,
		"region_by_cid": region_by_cid,
	}


static func _all_required_alive(db: WorldDB, cast_by_key: Dictionary, req_alive: Array) -> bool:
	for ck_v in req_alive:
		var ck: String = str(ck_v).strip_edges()
		if ck == "":
			continue
		var pid: String = str(cast_by_key.get(ck, ""))
		if pid == "" or not bool(db.peek_record("people", pid).get("alive", false)):
			return false
	return true


static func _fallback_roles(ev: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var raw: Variant = ev.get("fallback_actor", null)
	if raw is String:
		var s: String = (raw as String).strip_edges().to_lower()
		if s != "":
			out.append(s)
	elif raw is Array:
		for item in raw as Array:
			var s: String = str(item).strip_edges().to_lower()
			if s != "" and not out.has(s):
				out.append(s)
	return out


static func _effective_fallback_rank(rec: Dictionary) -> String:
	var sr: String = str(rec.get("sect_rank", "")).strip_edges().to_lower()
	if sr == "tong_chu":
		return "tong_chu"
	var ar: String = str(rec.get("authored_rank", "")).strip_edges().to_lower()
	if ar != "":
		return ar
	return sr


static func _fallback_rank_weight(rank_s: String) -> int:
	match rank_s.strip_edges().to_lower():
		"tong_chu":
			return 10
		"thai_thuong":
			return 9
		"retired_head":
			return 8
		"truong_lao":
			return 7
		"khach_khanh":
			return 6
		"chan_truyen":
			return 5
		"chap_su":
			return 4
		"noi_mon":
			return 3
		"ngoai_mon":
			return 2
		"tap_dich":
			return 1
		_:
			return 0


static func _is_better_fallback(a: Dictionary, b: Dictionary, compare_rank: bool = false) -> bool:
	if compare_rank:
		var wa: int = _fallback_rank_weight(_effective_fallback_rank(a))
		var wb: int = _fallback_rank_weight(_effective_fallback_rank(b))
		if wa != wb:
			return wa > wb
	var ra: int = int(a.get("realm_index", 0))
	var rb: int = int(b.get("realm_index", 0))
	if ra != rb:
		return ra > rb
	var sa: int = int(a.get("stage", 0))
	var sb: int = int(b.get("stage", 0))
	if sa != sb:
		return sa > sb
	return str(a.get("id", "")) < str(b.get("id", ""))


static func _is_eligible_fallback_npc(
	rec: Dictionary,
	dead_pid: String,
	used_pids: Dictionary,
	db: WorldDB = null,
	abs_season: int = -1,
	claim_ref: String = ""
) -> bool:
	if rec.is_empty():
		return false
	var pid: String = str(rec.get("id", ""))
	if pid == "" or pid == dead_pid or used_pids.has(pid):
		return false
	if not bool(rec.get("alive", false)):
		return false
	if bool(rec.get("is_player", false)) or bool(rec.get("is_beast", false)):
		return false
	if db != null and abs_season >= 0 and WorldTicker.is_actor_claimed(db, pid, abs_season, CLAIM_OWNER, claim_ref):
		return false
	return true


static func _find_fallback_for_role(
	db: WorldDB,
	dead_pid: String,
	sect_id: String,
	role: String,
	has_later_elder: bool,
	used_pids: Dictionary,
	abs_season: int = -1,
	claim_ref: String = ""
) -> Dictionary:
	var best: Dictionary = {}
	match role:
		"disciple":
			if dead_pid == "":
				return {}
			for rec_v in db.table_view("people").values():
				if not (rec_v is Dictionary):
					continue
				var prec: Dictionary = rec_v as Dictionary
				if not _is_eligible_fallback_npc(prec, dead_pid, used_pids, db, abs_season, claim_ref):
					continue
				if str(prec.get("master_id", "")) != dead_pid:
					continue
				if best.is_empty() or _is_better_fallback(prec, best, false):
					best = prec
			return best
		"widow", "spouse", "dao_lu":
			if dead_pid == "":
				return {}
			for tie_v in db.ties_of(dead_pid):
				if not (tie_v is Dictionary):
					continue
				var td: Dictionary = tie_v as Dictionary
				if not _dict(td, "pin").has("dao_lu"):
					continue
				var a_id: String = str(td.get("a", ""))
				var other_id: String = str(td.get("b", "")) if a_id == dead_pid else a_id
				if other_id == "":
					continue
				var orec: Dictionary = db.peek_record("people", other_id)
				if not _is_eligible_fallback_npc(orec, dead_pid, used_pids, db, abs_season, claim_ref):
					continue
				if best.is_empty() or _is_better_fallback(orec, best, false):
					best = orec
			return best
		"sect_successor":
			if sect_id == "":
				return {}
			var srec: Dictionary = db.peek_record("sects", sect_id)
			var lid: String = str(srec.get("leader_id", "")).strip_edges()
			if lid != "":
				var lrec: Dictionary = db.peek_record("people", lid)
				if _is_eligible_fallback_npc(lrec, dead_pid, used_pids, db, abs_season, claim_ref):
					return lrec
			var best_head: Dictionary = {}
			var best_any: Dictionary = {}
			for rec_v in db.table_view("people").values():
				if not (rec_v is Dictionary):
					continue
				var prec: Dictionary = rec_v as Dictionary
				if not _is_eligible_fallback_npc(prec, dead_pid, used_pids, db, abs_season, claim_ref):
					continue
				if str(prec.get("sect_id", "")) != sect_id:
					continue
				if _effective_fallback_rank(prec) == "tong_chu":
					if best_head.is_empty() or _is_better_fallback(prec, best_head, false):
						best_head = prec
				if best_any.is_empty() or _is_better_fallback(prec, best_any, true):
					best_any = prec
			if not best_head.is_empty():
				return best_head
			return {} if has_later_elder else best_any
		"elder":
			if sect_id == "":
				return {}
			var best_elder: Dictionary = {}
			var best_member: Dictionary = {}
			for rec_v in db.table_view("people").values():
				if not (rec_v is Dictionary):
					continue
				var prec: Dictionary = rec_v as Dictionary
				if not _is_eligible_fallback_npc(prec, dead_pid, used_pids, db, abs_season, claim_ref):
					continue
				if str(prec.get("sect_id", "")) != sect_id:
					continue
				var rk: String = _effective_fallback_rank(prec)
				if rk in ["thai_thuong", "retired_head", "truong_lao", "khach_khanh", "chan_truyen", "chap_su"]:
					if best_elder.is_empty() or _is_better_fallback(prec, best_elder, true):
						best_elder = prec
				if best_member.is_empty() or _is_better_fallback(prec, best_member, true):
					best_member = prec
			return best_elder if not best_elder.is_empty() else best_member
		_:
			return {}


static func _find_fallback_actor(
	db: WorldDB,
	dead_pid: String,
	sect_id: String,
	roles: Array[String],
	used_pids: Dictionary,
	abs_season: int = -1,
	claim_ref: String = ""
) -> Dictionary:
	for i in roles.size():
		var role: String = roles[i]
		var has_later_elder: bool = false
		if role == "sect_successor":
			for j in range(i + 1, roles.size()):
				if roles[j] == "elder":
					has_later_elder = true
					break
		var cand: Dictionary = _find_fallback_for_role(
			db, dead_pid, sect_id, role, has_later_elder, used_pids, abs_season, claim_ref
		)
		if not cand.is_empty():
			return {
				"pid": str(cand.get("id", "")),
				"name": str(cand.get("name", "")).strip_edges(),
				"role": role,
			}
	return {"pid": "", "name": "", "role": ""}


static func _resolve_actors_or_fallback(
	db: WorldDB,
	cast_by_key: Dictionary,
	sect_by_key: Dictionary,
	ev: Dictionary,
	abs_season: int = -1,
	claim_ref: String = ""
) -> Dictionary:
	var req_alive: Array = _arr(ev, "requires_alive")
	var roles: Array[String] = _fallback_roles(ev)
	var ev_ck: String = _str(ev, "cast_key")
	var dead_keys: Array[String] = []
	var has_req_dead: bool = false

	for ck_v in req_alive:
		var ck: String = str(ck_v).strip_edges()
		if ck == "":
			continue
		var pid: String = str(cast_by_key.get(ck, ""))
		if pid == "" or not bool(db.peek_record("people", pid).get("alive", false)):
			if not dead_keys.has(ck):
				dead_keys.append(ck)
			has_req_dead = true

	if dead_keys.is_empty() and not roles.is_empty() and ev_ck != "":
		var cpid: String = str(cast_by_key.get(ev_ck, ""))
		if cpid != "" and not bool(db.peek_record("people", cpid).get("alive", false)):
			dead_keys.append(ev_ck)

	if dead_keys.is_empty():
		return {
			"ok": true,
			"is_legacy": false,
			"remapped": {},
			"primary_fallback_pid": "",
			"primary_fallback_name": "",
			"primary_fallback_role": "",
			"original_actor_key": "",
			"original_actor_name": "",
		}

	if roles.is_empty():
		return {"ok": false, "is_legacy": false, "remapped": {}}

	var remapped := {}
	var used_pids := {}
	var primary_pid: String = ""
	var primary_name: String = ""
	var primary_role: String = ""
	var orig_key: String = ""
	var orig_name: String = ""
	var ev_sect_id: String = _resolve_sect_id(db, sect_by_key, ev.get("sect", ""))

	for dck in dead_keys:
		var dead_pid: String = str(cast_by_key.get(dck, ""))
		var dead_rec: Dictionary = db.peek_record("people", dead_pid) if dead_pid != "" else {}
		var sect_id: String = str(dead_rec.get("sect_id", "")).strip_edges()
		if sect_id == "":
			sect_id = ev_sect_id
		var fb: Dictionary = _find_fallback_actor(db, dead_pid, sect_id, roles, used_pids, abs_season, claim_ref)
		var fb_pid: String = str(fb.get("pid", ""))
		if fb_pid == "":
			if has_req_dead:
				return {"ok": false, "is_legacy": false, "remapped": {}}
			continue
		remapped[dck] = fb_pid
		used_pids[fb_pid] = true
		if primary_pid == "" or dck == ev_ck:
			primary_pid = fb_pid
			primary_name = str(fb.get("name", ""))
			primary_role = str(fb.get("role", ""))
			orig_key = dck
			orig_name = str(dead_rec.get("name", dck)).strip_edges()

	if primary_pid == "":
		return {
			"ok": not has_req_dead,
			"is_legacy": false,
			"remapped": {},
			"primary_fallback_pid": "",
			"primary_fallback_name": "",
			"primary_fallback_role": "",
			"original_actor_key": "",
			"original_actor_name": "",
		}

	return {
		"ok": true,
		"is_legacy": true,
		"remapped": remapped,
		"primary_fallback_pid": primary_pid,
		"primary_fallback_name": primary_name,
		"primary_fallback_role": primary_role,
		"original_actor_key": orig_key,
		"original_actor_name": orig_name,
	}


static func _bind_legacy_tokens(text: String, fallback_name: String, original_name: String) -> String:
	if text == "":
		return ""
	var out: String = text.replace("{fallback_actor}", fallback_name)
	if original_name != "":
		out = out.replace("{original_actor}", original_name)
	return out


static func _branch_flags_match(db: WorldDB, br: Dictionary, abs_season: int) -> bool:
	for spec in [[_arr(br, "requires_flags"), false], [_arr(br, "forbidden_flags"), true]]:
		for f_v in spec[0] as Array:
			var f: String = str(f_v).strip_edges()
			if f != "" and has_world_flag(db, f, abs_season) == bool(spec[1]):
				return false
	return true


static func _branch_has_marriage_mutation(br: Dictionary) -> bool:
	var mut: Dictionary = _dict(br, "mutations")
	if mut.is_empty():
		return false
	if not _as_dict_list(mut.get("royal_marriage", null)).is_empty():
		return true
	for t_raw in _arr(mut, "ties_add"):
		if t_raw is Dictionary and _str(t_raw as Dictionary, "kind") == "dao_lu":
			return true
	return false


static func _is_royal_marriage_pair_eligible(
	db: WorldDB,
	gd: GameData,
	cast_by_key: Dictionary,
	entry: Dictionary,
	player_id: String,
	abs_season: int,
	claim_ref: String = ""
) -> bool:
	if not Ties.enabled(gd):
		return false
	var pid_a: String = _resolve_person_id(db, cast_by_key, entry.get("spouse_a", ""))
	var pid_b: String = _resolve_person_id(db, cast_by_key, entry.get("spouse_b", ""))
	if pid_a == "" or pid_b == "" or pid_a == pid_b:
		return false
	var allow_vow: bool = bool(entry.get("allow_vow_break", false))
	if not bool(CastLifeEngine.can_pair_marry(db, pid_a, pid_b, allow_vow).get("ok", false)):
		return false
	var respect_guardrail: bool = bool(entry.get("respect_player_guardrail", true))
	if respect_guardrail and (
		CastLifeEngine.is_player_courting(db, gd, pid_a, player_id, [], abs_season)
		or CastLifeEngine.is_player_courting(db, gd, pid_b, player_id, [], abs_season)
		or WorldTicker.is_actor_claimed(db, pid_a, abs_season, CLAIM_OWNER, claim_ref)
		or WorldTicker.is_actor_claimed(db, pid_b, abs_season, CLAIM_OWNER, claim_ref)
	):
		return false
	return true


static func _branch_marriages_eligible(
	ctx: Dictionary, br: Dictionary, actor_res: Dictionary, claim_ref: String = ""
) -> bool:
	var db: WorldDB = ctx.db as WorldDB
	var gd: GameData = ctx.gd as GameData
	var cast_by_key: Dictionary = ctx.cast_by_key as Dictionary
	var abs_season: int = int(ctx.abs_season)
	var remapped: Dictionary = _dict(actor_res, "remapped")
	var mut: Dictionary = _dict(br, "mutations")
	var player_id: String = _find_active_player_id(db)
	for raw_e in _as_dict_list(mut.get("royal_marriage", null)):
		if raw_e is Dictionary:
			if not _is_royal_marriage_pair_eligible(
				db, gd, cast_by_key, raw_e as Dictionary, player_id, abs_season, claim_ref
			):
				return false
	for t_raw in _arr(mut, "ties_add"):
		if not (t_raw is Dictionary):
			continue
		var td: Dictionary = t_raw as Dictionary
		if _str(td, "kind") != "dao_lu":
			continue
		if not Ties.enabled(gd):
			return false
		var ck_a: String = _str(td, "a")
		var ck_b: String = _str(td, "b")
		var pid_a: String = str(remapped.get(ck_a, cast_by_key.get(ck_a, "")))
		var pid_b: String = str(remapped.get(ck_b, cast_by_key.get(ck_b, "")))
		var allow_vow: bool = bool(td.get("allow_vow_break", false))
		if not bool(CastLifeEngine.can_pair_marry(db, pid_a, pid_b, allow_vow).get("ok", false)):
			return false
	return true


static func _select_branch(
	ctx: Dictionary,
	_ev: Dictionary,
	branches: Array,
	abs_season: int,
	actor_res: Dictionary = {},
	claim_ref: String = ""
) -> Dictionary:
	var db: WorldDB = ctx.db as WorldDB
	var deferred_blocked_marriage: Dictionary = {}
	for br_v in branches:
		if not (br_v is Dictionary):
			continue
		var br: Dictionary = br_v as Dictionary
		if not _branch_flags_match(db, br, abs_season):
			continue
		if _branch_has_marriage_mutation(br):
			if _branch_marriages_eligible(ctx, br, actor_res, claim_ref):
				return br
			if deferred_blocked_marriage.is_empty():
				deferred_blocked_marriage = br
			continue
		return br
	return deferred_blocked_marriage


static func _as_dict_list(v: Variant) -> Array:
	if v is Array:
		return v as Array
	if v is Dictionary and not (v as Dictionary).is_empty():
		return [v]
	return []


static func _apply_mutations(
	ctx: Dictionary,
	ev: Dictionary,
	branch: Dictionary,
	ev_id: String,
	branch_id: String,
	actor_res: Dictionary = {}
) -> Dictionary:
	var db: WorldDB = ctx.db as WorldDB
	var gd: GameData = ctx.gd as GameData
	var builds: BuildGenerator = ctx.builds as BuildGenerator
	var year: int = int(ctx.year)
	var season: int = int(ctx.season)
	var abs_season: int = int(ctx.abs_season)
	var seed_str: String = str(ctx.seed_str)
	var cast_by_key: Dictionary = ctx.cast_by_key as Dictionary
	var sect_by_key: Dictionary = ctx.sect_by_key as Dictionary
	var place_by_cid: Dictionary = ctx.place_by_cid as Dictionary
	var region_by_cid: Dictionary = ctx.region_by_cid as Dictionary
	var authored_ranks: Dictionary = ctx.authored_ranks as Dictionary
	var remapped: Dictionary = _dict(actor_res, "remapped")
	var mut: Dictionary = _dict(branch, "mutations")
	var primary_ck: String = str(mut.get("person", ev.get("cast_key", ""))).strip_edges()
	var primary_pid: String = ""
	if primary_ck != "" and remapped.has(primary_ck):
		primary_pid = str(remapped[primary_ck])
	elif primary_ck != "":
		primary_pid = str(cast_by_key.get(primary_ck, ""))
	if primary_pid == "" and bool(actor_res.get("is_legacy", false)):
		primary_pid = str(actor_res.get("primary_fallback_pid", ""))
	var granted_items: Array = []
	var ripples := {
		"sect_relations": 0,
		"market_shocks": 0,
		"revealed_places": 0,
		"scarred_places": 0,
	}
	var geopolitics := {
		"diplomacy": 0,
		"wars_started": 0,
		"wars_ended": 0,
		"trade_partnerships": 0,
		"royal_marriages": 0,
		"vassal_loyalty": 0,
	}
	var world_eras := {
		"qi_shifted_places": 0,
		"projects_started": 0,
		"tech_disseminations": 0,
		"tech_recipients": 0,
	}
	if mut.is_empty():
		return {
			"primary_ck": primary_ck,
			"primary_pid": primary_pid,
			"items": granted_items,
			"ripples": ripples,
			"geopolitics": geopolitics,
			"world_eras": world_eras,
		}

	# 1. Person-scoped mutations (only when resolved person exists and is alive).
	if primary_pid != "":
		var prec: Dictionary = db.get_record("people", primary_pid)
		if not prec.is_empty() and bool(prec.get("alive", false)):
			var person_dirty: bool = false
			var realm_upgraded: bool = false
			var stage_upgraded: bool = false
			var target_st: int = int(prec.get("stage", 0))
			var new_lv: int = int(prec.get("level", 1))

			var aw: Dictionary = _dict(mut, "awaken_dao")
			if not aw.is_empty() and _apply_awaken_dao(db, gd, prec, primary_pid, aw, year, season):
				person_dirty = true

			if mut.has("realm") and mut["realm"] != null:
				var req_ri: int = _resolve_realm_index(gd, mut["realm"])
				if req_ri >= 0:
					var req_st: int = clampi(int(mut.get("stage", 0)), 0, maxi(0, gd.stage_count(req_ri) - 1))
					var cur_ri: int = int(prec.get("realm_index", 0))
					var cur_st: int = int(prec.get("stage", 0))
					if req_ri > cur_ri or (req_ri == cur_ri and req_st > cur_st):
						realm_upgraded = req_ri > cur_ri
						stage_upgraded = req_ri == cur_ri and req_st > cur_st
						target_st = req_st
						if realm_upgraded and not bool(prec.get("is_beast", false)):
							var cur_r_life: float = maxf(1.0, float(gd.realm(cur_ri).get("lifespan", 120.0)))
							if float(prec.get("age", 0.0)) >= 0.92 * cur_r_life:
								prec["aged_old"] = true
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

			var raw_rank: String = _str(mut, "rank")
			if raw_rank != "" and str(prec.get("sect_id", "")) != "":
				prec["sect_rank"] = str(authored_ranks.get(raw_rank, raw_rank))
				prec["authored_rank"] = raw_rank
				person_dirty = true

			if mut.has("home") and mut["home"] != null:
				var target_place: String = _resolve_place_id(db, place_by_cid, mut["home"])
				if target_place != "":
					NpcTravelResolver.clear_travel(db, primary_pid)
					var live_raw: Variant = db.table_view("people").get(primary_pid, null)
					if live_raw is Dictionary:
						var cleared_ag: Variant = (live_raw as Dictionary).get("agent", null)
						if cleared_ag == null:
							prec.erase("agent")
						else:
							prec["agent"] = cleared_ag
					prec["location_id"] = target_place
					prec["home_id"] = target_place
					person_dirty = true

			for te in _as_dict_list(mut.get("add_tech", null)):
				if te is Dictionary and _apply_add_tech(db, gd, prec, primary_pid, te as Dictionary):
					person_dirty = true

			var traits_arr: Array = _arr(mut, "grant_traits")
			if not traits_arr.is_empty() and _apply_grant_traits(db, gd, prec, traits_arr, abs_season):
				person_dirty = true
			var coping_s: String = _str(mut, "set_coping")
			if (
				coping_s != ""
				and gd.registry != null
				and gd.registry.has_file(NpcTraits.FILE)
				and NpcTraits.grant_v2(gd, prec, coping_s, abs_season, db) != "refused"
			):
				person_dirty = true

			var gi: int = 0
			for ge in _as_dict_list(mut.get("grant_gear", null)):
				if ge is Dictionary:
					var gid: String = _apply_grant_gear(
						db, gd, prec, primary_pid, ge as Dictionary, year, seed_str, ev_id, branch_id, gi
					)
					if gid != "":
						granted_items.append(gid)
						person_dirty = true
				gi += 1

			if person_dirty:
				db.put("people", prec)
				db.mark_hook_dirty(primary_pid)
				db.mark_s2_dirty(primary_pid)
				if builds != null and not bool(prec.get("is_player", false)) and not bool(prec.get("is_beast", false)):
					if realm_upgraded:
						builds.on_breakthrough(primary_pid, seed_str, abs_season, true)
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

	var wedding_attempted: bool = false
	var wedding_performed_count: int = 0
	var wedding_expected_count: int = 0
	var diplomatic_pacts_count: int = 0

	# 2. Ties between living cast members (`ties_add`).
	if Ties.enabled(gd):
		for t_raw in _arr(mut, "ties_add"):
			if not (t_raw is Dictionary):
				continue
			var td: Dictionary = t_raw as Dictionary
			var ck_a: String = _str(td, "a")
			var ck_b: String = _str(td, "b")
			var pid_a: String = str(remapped.get(ck_a, cast_by_key.get(ck_a, "")))
			var pid_b: String = str(remapped.get(ck_b, cast_by_key.get(ck_b, "")))
			var tkind: String = _str(td, "kind", "friend")
			if tkind == "dao_lu":
				wedding_attempted = true
				wedding_expected_count += 1
				var allow_vow: bool = bool(td.get("allow_vow_break", false))
				if bool(CastLifeEngine.can_pair_marry(db, pid_a, pid_b, allow_vow).get("ok", false)):
					var dl_res: Dictionary = Ties.add_pinned(gd, db, pid_a, pid_b, "dao_lu", abs_season, true)
					if bool(dl_res.get("ok", false)):
						_mark_pair_married(db, pid_a, pid_b)
						wedding_performed_count += 1
				continue
			if (
				pid_a == ""
				or pid_b == ""
				or pid_a == pid_b
				or not bool(db.peek_record("people", pid_a).get("alive", false))
				or not bool(db.peek_record("people", pid_b).get("alive", false))
			):
				continue
			var delta: int = int(td.get("delta", 20))
			var cause := {"cause": {"kind": "scripted_event", "event": ev_id}}
			if tkind == "debt":
				Ties.write_debt(gd, db, pid_a, pid_b, delta, abs_season, cause)
			elif tkind in Ties.PINNED:
				Ties.add_pinned(gd, db, pid_a, pid_b, tkind, abs_season, true)
			elif tkind in Ties.SOFT:
				Ties.write_soft(gd, db, pid_a, pid_b, tkind, delta, abs_season, cause)

	# 4. Systemic world-ripple mutations (zero RNG draws, strict MoneyLedger Formula H conservation).
	ripples["sect_relations"] = _apply_sect_relations(db, sect_by_key, _arr(mut, "sect_relations"))
	ripples["market_shocks"] = _apply_market_shocks(
		db, gd, sect_by_key, _as_dict_list(mut.get("market_shock", null)), abs_season
	)
	ripples["revealed_places"] = _apply_reveal_places(db, place_by_cid, _arr(mut, "reveal_places"))
	ripples["scarred_places"] = _apply_place_scars(
		db, gd, place_by_cid, _as_dict_list(mut.get("place_scar", null)), year, season, ev_id
	)

	# 5. Geopolitical mutations (zero RNG draws, strict MoneyLedger Formula H conservation).
	# Close active wars before applying pact/peace diplomacy so pact-only branches cleanly transition war -> pact.
	geopolitics["wars_ended"] = _apply_sect_war_end(db, sect_by_key, _as_dict_list(mut.get("sect_war_end", null)))
	geopolitics["diplomacy"] = _apply_sect_diplomacy(db, sect_by_key, _as_dict_list(mut.get("sect_diplomacy", null)))
	geopolitics["wars_started"] = _apply_sect_war_start(
		db, sect_by_key, _as_dict_list(mut.get("sect_war_start", null)), year, season
	)
	geopolitics["trade_partnerships"] = _apply_trade_partnerships(
		db, gd, sect_by_key, _as_dict_list(mut.get("trade_partnership", null)), abs_season
	)
	var rm_entries: Array = _as_dict_list(mut.get("royal_marriage", null))
	if not rm_entries.is_empty():
		wedding_attempted = true
		wedding_expected_count += rm_entries.size()
	var claim_ref: String = "scripted:" + ev_id
	var rm_res: Dictionary = _apply_royal_marriages(
		db, gd, cast_by_key, sect_by_key, rm_entries, abs_season, claim_ref
	)
	wedding_performed_count += int(rm_res.get("marriages", 0))
	diplomatic_pacts_count += int(rm_res.get("diplomatic_pacts", 0))
	geopolitics["royal_marriages"] = int(rm_res.get("marriages", 0))
	if diplomatic_pacts_count > 0 and int(rm_res.get("marriages", 0)) == 0:
		geopolitics["diplomacy"] = int(geopolitics["diplomacy"]) + diplomatic_pacts_count
	geopolitics["vassal_loyalty"] = _apply_vassal_loyalty(
		db, gd, sect_by_key, _as_dict_list(mut.get("vassal_loyalty", null))
	)

	var wedding_performed: bool = (not wedding_attempted) or (
		wedding_expected_count > 0 and wedding_performed_count == wedding_expected_count
	)

	# 3. Persistent world flags (`set_world_flags` / optional `clear_world_flags`).
	# Never publish wedding branch flags when an attempted marriage was blocked.
	if not wedding_attempted or wedding_performed:
		for wf_v in _arr(mut, "set_world_flags"):
			set_world_flag(db, str(wf_v).strip_edges(), true)
		for cf_v in _arr(mut, "clear_world_flags"):
			clear_world_flag(db, str(cf_v).strip_edges())

	# 6. Macro world-era mutations (zero RNG draws, strict MoneyLedger Formula H conservation).
	world_eras["qi_shifted_places"] = _apply_region_qi_shifts(
		db, gd, region_by_cid, _as_dict_list(mut.get("region_qi_shift", null)), year, season, ev_id
	)
	world_eras["projects_started"] = _apply_great_project_starts(
		db, gd, sect_by_key, place_by_cid, _as_dict_list(mut.get("great_project_start", null)), year, season
	)
	var dissem_res: Dictionary = _apply_technique_dissemination(
		db,
		gd,
		cast_by_key,
		sect_by_key,
		_as_dict_list(mut.get("technique_dissemination", null)),
		remapped,
		abs_season,
		claim_ref
	)
	world_eras["tech_disseminations"] = int(dissem_res.get("disseminations", 0))
	world_eras["tech_recipients"] = int(dissem_res.get("recipients", 0))

	return {
		"primary_ck": primary_ck,
		"primary_pid": primary_pid,
		"items": granted_items,
		"ripples": ripples,
		"geopolitics": geopolitics,
		"world_eras": world_eras,
		"wedding_attempted": wedding_attempted,
		"wedding_performed": wedding_performed,
		"diplomatic_pacts": diplomatic_pacts_count,
	}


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
		for pair in [[sa, sid_b], [sb, sid_a]]:
			var srec: Dictionary = pair[0]
			var other_id: String = pair[1]
			var att: Dictionary = _dict(srec, "attitude").duplicate(false)
			att[other_id] = clampf(float(att.get(other_id, 0.0)) + delta, -100.0, 100.0)
			srec["attitude"] = att
			db.put("sects", srec)
		count += 1
	return count


static func _market_price_bounds(gd: GameData) -> Dictionary:
	var eco_cfg: Dictionary = (
		_dict(gd.file(WorldEconomy.FILE), "classes")
		if (gd != null and gd.registry != null and gd.registry.has_file(WorldEconomy.FILE))
		else {}
	)
	return {"p_min": _dict(eco_cfg, "p_min"), "p_max": _dict(eco_cfg, "p_max")}


static func _resolve_market_id_for_sect(db: WorldDB, sid: String) -> String:
	if sid == "":
		return ""
	var direct_mid: String = WorldEconomy.market_id(sid)
	if not db.get_record(WorldEconomy.TABLE, direct_mid).is_empty():
		return direct_mid
	var srec: Dictionary = db.get_record("sects", sid)
	if srec.is_empty():
		return ""
	var reg_id: String = str(srec.get("region_id", "")).strip_edges()
	if reg_id == "":
		var hq_id: String = str(srec.get("hq_place_id", "")).strip_edges()
		if hq_id != "":
			reg_id = str(db.get_record("places", hq_id).get("region_id", "")).strip_edges()
	if reg_id != "":
		var reg_rec: Dictionary = db.get_record("regions", reg_id)
		if not reg_rec.is_empty():
			var reg_mid: String = WorldEconomy.market_of_region(db, reg_rec)
			if reg_mid != "" and not db.get_record(WorldEconomy.TABLE, reg_mid).is_empty():
				return reg_mid
	var lord_id: String = str(srec.get("lord_id", "")).strip_edges()
	if lord_id != "" and lord_id != sid:
		var lord_mid: String = WorldEconomy.market_id(lord_id)
		if not db.get_record(WorldEconomy.TABLE, lord_mid).is_empty():
			return lord_mid
	return ""


static func _apply_single_market_shock_by_market_id(
	db: WorldDB,
	p_min_map: Dictionary,
	p_max_map: Dictionary,
	mk_id: String,
	good_kind: String,
	delta: float,
	dur: int,
	abs_season: int
) -> bool:
	if mk_id == "":
		return false
	var mk: Dictionary = db.get_record(WorldEconomy.TABLE, mk_id)
	if mk.is_empty():
		return false
	var gk: String = good_kind if good_kind != "" else "herb"
	var p_min: float = float(p_min_map.get(gk, 0.5))
	var p_max: float = float(p_max_map.get(gk, 3.0))
	for bucket_key in ["classes", "crafted"]:
		var bucket: Dictionary = _dict(mk, bucket_key)
		for cid in bucket:
			if bucket[cid] is Dictionary:
				var cl: Dictionary = bucket[cid] as Dictionary
				if str(cid) == gk or str(cl.get("kind", "")) == gk:
					cl["p"] = clampf(float(cl.get("p", 1.0)) * (1.0 + delta), p_min, p_max)
	var shocks: Array = _arr(mk, "event_shocks").duplicate(false)
	shocks.append({"kind": gk, "delta": delta, "expires_season": abs_season + dur})
	mk["event_shocks"] = shocks
	db.put(WorldEconomy.TABLE, mk)
	return true


static func _apply_single_market_shock(
	db: WorldDB,
	p_min_map: Dictionary,
	p_max_map: Dictionary,
	sid: String,
	good_kind: String,
	delta: float,
	dur: int,
	abs_season: int
) -> bool:
	var mk_id: String = _resolve_market_id_for_sect(db, sid)
	return _apply_single_market_shock_by_market_id(db, p_min_map, p_max_map, mk_id, good_kind, delta, dur, abs_season)


static func _apply_market_shocks(
	db: WorldDB, gd: GameData, sect_by_key: Dictionary, entries: Array, abs_season: int
) -> int:
	if entries.is_empty():
		return 0
	var count: int = 0
	var bounds: Dictionary = _market_price_bounds(gd)
	var p_min_map: Dictionary = bounds.p_min as Dictionary
	var p_max_map: Dictionary = bounds.p_max as Dictionary
	for raw_e in entries:
		if not (raw_e is Dictionary):
			continue
		var entry: Dictionary = raw_e as Dictionary
		var sid: String = _resolve_sect_id(db, sect_by_key, entry.get("sect", ""))
		if sid == "":
			continue
		var gk: String = str(entry.get("good_kind", entry.get("class_id", "herb"))).strip_edges()
		var delta: float = clampf(float(entry.get("delta", 0.15)), -0.6, 1.0)
		var dur: int = clampi(int(entry.get("duration_seasons", 4)), 1, 24)
		if _apply_single_market_shock(db, p_min_map, p_max_map, sid, gk, delta, dur, abs_season):
			count += 1
	return count


static func _resolve_person_id(db: WorldDB, cast_by_key: Dictionary, raw_val: Variant) -> String:
	var s: String = str(raw_val).strip_edges()
	if s == "":
		return ""
	if cast_by_key.has(s):
		return str(cast_by_key[s])
	return s if db.has_record("people", s) else ""


static func _find_active_player_id(db: WorldDB) -> String:
	for rec_v in db.table_view("people").values():
		if rec_v is Dictionary:
			var rec: Dictionary = rec_v as Dictionary
			if bool(rec.get("is_player", false)) and bool(rec.get("alive", true)):
				return str(rec.get("id", ""))
	return ""


static func _has_living_dao_lu(db: WorldDB, pid: String) -> bool:
	if pid == "":
		return false
	for rec in db.ties_of(pid):
		var rd: Dictionary = rec as Dictionary
		if not _dict(rd, "pin").has("dao_lu"):
			continue
		var a: String = str(rd.get("a", ""))
		var other: String = str(rd.get("b", "")) if a == pid else a
		if other != "" and bool(db.peek_record("people", other).get("alive", false)):
			return true
	return false


static func _apply_sect_diplomacy(db: WorldDB, sect_by_key: Dictionary, entries: Array) -> int:
	var count: int = 0
	for raw_e in entries:
		if not (raw_e is Dictionary):
			continue
		var entry: Dictionary = raw_e as Dictionary
		var sid_a: String = _resolve_sect_id(db, sect_by_key, entry.get("a", ""))
		var sid_b: String = _resolve_sect_id(db, sect_by_key, entry.get("b", ""))
		if sid_a == "" or sid_b == "" or sid_a == sid_b:
			continue
		if SectPolitics.set_diplomatic_state(
			db,
			sid_a,
			sid_b,
			_str(entry, "relation"),
			float(entry.get("attitude_delta", 0.0)),
			float(entry.get("grudge_delta", 0.0)),
			int(entry.get("truce_seasons", 0))
		):
			count += 1
	return count


static func _apply_sect_war_start(
	db: WorldDB, sect_by_key: Dictionary, entries: Array, year: int, season: int
) -> int:
	var count: int = 0
	for raw_e in entries:
		if not (raw_e is Dictionary):
			continue
		var entry: Dictionary = raw_e as Dictionary
		var attacker_sid: String = _resolve_sect_id(db, sect_by_key, entry.get("attacker", ""))
		var defender_sid: String = _resolve_sect_id(db, sect_by_key, entry.get("defender", ""))
		if attacker_sid == "" or defender_sid == "" or attacker_sid == defender_sid:
			continue
		var gkind: String = _str(entry, "goal_kind", "border_clash")
		if gkind == "":
			gkind = "border_clash"
		var goal := {"kind": gkind, "id": defender_sid}
		var gname: String = _str(entry, "goal_name")
		if gname != "":
			goal["name"] = gname
		if entry.has("threshold") and int(entry.get("threshold", 0)) > 0:
			goal["threshold"] = int(entry["threshold"])
		if not SectPolitics.open_scripted_war(db, attacker_sid, defender_sid, goal, year, season).is_empty():
			count += 1
	return count


static func _apply_sect_war_end(db: WorldDB, sect_by_key: Dictionary, entries: Array) -> int:
	var count: int = 0
	for raw_e in entries:
		if not (raw_e is Dictionary):
			continue
		var entry: Dictionary = raw_e as Dictionary
		var sid_a: String = _resolve_sect_id(db, sect_by_key, entry.get("a", ""))
		var sid_b: String = _resolve_sect_id(db, sect_by_key, entry.get("b", ""))
		if sid_a == "" or sid_b == "" or sid_a == sid_b:
			continue
		var rel: String = _str(entry, "relation", "truce")
		if rel == "":
			rel = "truce"
		var truce_s: int = int(entry.get("truce_seasons", 16))
		if SectPolitics.close_scripted_war(db, sid_a, sid_b, rel, truce_s):
			count += 1
	return count


static func _apply_trade_partnerships(
	db: WorldDB, gd: GameData, sect_by_key: Dictionary, entries: Array, abs_season: int
) -> int:
	if entries.is_empty():
		return 0
	var count: int = 0
	var bounds: Dictionary = _market_price_bounds(gd)
	var p_min_map: Dictionary = bounds.p_min as Dictionary
	var p_max_map: Dictionary = bounds.p_max as Dictionary
	for raw_e in entries:
		if not (raw_e is Dictionary):
			continue
		var entry: Dictionary = raw_e as Dictionary
		var sid_a: String = _resolve_sect_id(db, sect_by_key, entry.get("a", ""))
		var sid_b: String = _resolve_sect_id(db, sect_by_key, entry.get("b", ""))
		if sid_a == "" or sid_b == "" or sid_a == sid_b:
			continue
		var att_delta: float = float(entry.get("attitude_delta", 18.0))
		var set_pact: bool = bool(entry.get("set_pact", false))
		if not SectPolitics.set_diplomatic_state(db, sid_a, sid_b, "pact" if set_pact else "", att_delta, 0.0, 0):
			continue
		var gk: String = str(entry.get("good_kind", entry.get("class_id", "herb"))).strip_edges()
		var delta: float = clampf(float(entry.get("delta", -0.12)), -0.35, 0.35)
		var dur: int = clampi(int(entry.get("duration_seasons", 6)), 1, 12)
		var mk_a: String = _resolve_market_id_for_sect(db, sid_a)
		var mk_b: String = _resolve_market_id_for_sect(db, sid_b)
		if mk_a != "":
			_apply_single_market_shock_by_market_id(db, p_min_map, p_max_map, mk_a, gk, delta, dur, abs_season)
		if mk_b != "" and mk_b != mk_a:
			_apply_single_market_shock_by_market_id(db, p_min_map, p_max_map, mk_b, gk, delta, dur, abs_season)
		count += 1
	return count


static func _mark_pair_married(db: WorldDB, pid_a: String, pid_b: String) -> void:
	for married_pid in [pid_a, pid_b]:
		if married_pid == "":
			continue
		db.sync_purse(married_pid)
		var mrec: Dictionary = db.get_record("people", married_pid)
		if not mrec.is_empty():
			mrec["marital_status"] = "married"
			db.put("people", mrec)
		db.mark_s2_dirty(married_pid)
		db.mark_hook_dirty(married_pid)


static func _apply_royal_marriages(
	db: WorldDB,
	gd: GameData,
	cast_by_key: Dictionary,
	sect_by_key: Dictionary,
	entries: Array,
	abs_season: int,
	claim_ref: String = ""
) -> Dictionary:
	if entries.is_empty():
		return {"marriages": 0, "diplomatic_pacts": 0}
	var marriages: int = 0
	var diplomatic_pacts: int = 0
	var player_id: String = _find_active_player_id(db)
	for raw_e in entries:
		if not (raw_e is Dictionary):
			continue
		var entry: Dictionary = raw_e as Dictionary
		var pid_a: String = _resolve_person_id(db, cast_by_key, entry.get("spouse_a", ""))
		var pid_b: String = _resolve_person_id(db, cast_by_key, entry.get("spouse_b", ""))
		var sid_a: String = _resolve_sect_id(db, sect_by_key, entry.get("sect_a", ""))
		var sid_b: String = _resolve_sect_id(db, sect_by_key, entry.get("sect_b", ""))
		if sid_a == "" and pid_a != "":
			sid_a = str(db.peek_record("people", pid_a).get("sect_id", "")).strip_edges()
		if sid_b == "" and pid_b != "":
			sid_b = str(db.peek_record("people", pid_b).get("sect_id", "")).strip_edges()

		if (
			_is_royal_marriage_pair_eligible(db, gd, cast_by_key, entry, player_id, abs_season, claim_ref)
			and not Ties.is_past_or_current_spouse(db, pid_a, pid_b)
		):
			var pin_res: Dictionary = Ties.add_pinned(gd, db, pid_a, pid_b, "dao_lu", abs_season, true)
			if bool(pin_res.get("ok", false)) and not bool(pin_res.get("already_spouses", false)):
				_mark_pair_married(db, pid_a, pid_b)
				marriages += 1

		if sid_a != "" and sid_b != "" and sid_a != sid_b:
			var set_pact: bool = bool(entry.get("set_pact", true))
			var end_war: bool = bool(entry.get("end_war", true))
			var att_delta: float = float(entry.get("attitude_delta", 25.0))
			var truce_s: int = maxi(0, int(entry.get("truce_seasons", 16)))
			var war_ended: bool = false
			if end_war:
				war_ended = SectPolitics.close_scripted_war(
					db, sid_a, sid_b, "pact" if set_pact else "truce", truce_s
				)
			var target_rel: String = "pact" if set_pact else ("truce" if (war_ended and truce_s > 0) else "peace")
			var target_truce: int = truce_s if target_rel == "truce" else 0
			if SectPolitics.set_diplomatic_state(
				db, sid_a, sid_b, target_rel, att_delta, -25.0, target_truce
			):
				diplomatic_pacts += 1
	return {"marriages": marriages, "diplomatic_pacts": diplomatic_pacts}


static func _apply_vassal_loyalty(
	db: WorldDB, gd: GameData, sect_by_key: Dictionary, entries: Array
) -> int:
	var count: int = 0
	for raw_e in entries:
		if not (raw_e is Dictionary):
			continue
		var entry: Dictionary = raw_e as Dictionary
		var sid: String = _resolve_sect_id(db, sect_by_key, entry.get("vassal", entry.get("sect", "")))
		if sid == "":
			continue
		var s: Dictionary = db.get_record("sects", sid)
		if s.is_empty() or str(s.get("status", "active")) == "fallen":
			continue
		var loy: float = clampf(float(s.get("loyalty", 60.0)) + float(entry.get("delta", 0.0)), 0.0, 100.0)
		s["loyalty"] = loy
		s["loyalty_state"] = SectPolitics.loyalty_state(gd, loy)
		db.put("sects", s)
		count += 1
	return count


static func _apply_reveal_places(db: WorldDB, place_by_cid: Dictionary, entries: Array) -> int:
	var count: int = 0
	for val in entries:
		var target_pl: String = _resolve_place_id(db, place_by_cid, val)
		if target_pl == "":
			continue
		var pl_rec: Dictionary = db.get_record("places", target_pl)
		if not pl_rec.is_empty() and bool(pl_rec.get("hidden", false)):
			pl_rec["hidden"] = false
			db.put("places", pl_rec)
			MapProduction.invalidate_settle_grid(db)
			WorldSimBackend.invalidate_geo_cache(db)
			count += 1
	return count


static func _apply_place_scars(
	db: WorldDB, gd: GameData, place_by_cid: Dictionary, entries: Array, year: int, season: int, ev_id: String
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
		var cause_s: String = _str(entry, "cause", ev_id)
		if cause_s == "":
			cause_s = ev_id
		if MapChange.scar(
			db, sc_pl, float(entry.get("d_density", -0.05)), _dict(entry, "push"), year, season, cause_s, gd
		):
			count += 1
	return count


static func _place_major_tier(place: Dictionary) -> int:
	var pk: String = str(place.get("kind", ""))
	if pk == "great_seat" or pk == "sect_hq":
		return 4
	if pk == "minor_seat":
		return 3
	if pk == "city":
		return 2
	if pk == "town" or str(place.get("name", "")).strip_edges() != "":
		return 1
	return 0


static func _region_match_set(db: WorldDB, region_by_cid: Dictionary, raw_val: Variant) -> Dictionary:
	var match_ids := {}
	if raw_val == null:
		return match_ids
	if typeof(raw_val) == TYPE_INT or typeof(raw_val) == TYPE_FLOAT:
		var n: int = int(raw_val)
		if region_by_cid.has(n):
			match_ids[str(region_by_cid[n])] = true
			return match_ids
		var rn: String = "r%d" % n
		if db.has_record("regions", rn):
			match_ids[rn] = true
			return match_ids
		match_ids[str(n)] = true
		match_ids[rn] = true
		match_ids[Provinces.rid(n)] = true
		return match_ids
	var rs: String = str(raw_val).strip_edges()
	if rs == "":
		return match_ids
	if db.has_record("regions", rs):
		match_ids[rs] = true
		return match_ids
	if rs.is_valid_int():
		var n: int = rs.to_int()
		if region_by_cid.has(n):
			match_ids[str(region_by_cid[n])] = true
			return match_ids
		var rn: String = "r%d" % n
		if db.has_record("regions", rn):
			match_ids[rn] = true
			return match_ids
		match_ids[rs] = true
		match_ids[rn] = true
		match_ids[Provinces.rid(n)] = true
		return match_ids
	match_ids[rs] = true
	return match_ids


static func _apply_region_qi_shifts(
	db: WorldDB,
	gd: GameData,
	region_by_cid: Dictionary,
	entries: Array,
	year: int,
	season: int,
	ev_id: String
) -> int:
	if entries.is_empty():
		return 0
	var count: int = 0
	for raw_e in entries:
		if not (raw_e is Dictionary):
			continue
		var entry: Dictionary = raw_e as Dictionary
		var raw_rid: Variant = entry.get("region_id", entry.get("region", null))
		var match_ids: Dictionary = _region_match_set(db, region_by_cid, raw_rid)
		if match_ids.is_empty():
			continue
		var d_density: float = clampf(float(entry.get("d_density", 0.0)), -0.15, 0.20)
		var push: Dictionary = _dict(entry, "push")
		if absf(d_density) < 1e-9 and push.is_empty():
			continue
		var max_places: int = clampi(int(entry.get("max_places", 5)), 1, 12)
		var cause_s: String = _str(entry, "cause", ev_id)
		if cause_s == "":
			cause_s = ev_id
		var candidates: Array = []
		for p_v in db.all("places"):
			if not (p_v is Dictionary):
				continue
			var p: Dictionary = p_v as Dictionary
			var pid: String = str(p.get("id", ""))
			if pid == "" or not p.has("density") or not (p.get("qi", null) is Dictionary):
				continue
			if not match_ids.has(str(p.get("region_id", ""))):
				continue
			candidates.append([LandQi.effective_base_density(p), _place_major_tier(p), pid])
		candidates.sort_custom(
			func(a: Array, b: Array) -> bool:
				var da: float = float(a[0])
				var db_d: float = float(b[0])
				if absf(da - db_d) > 1e-6:
					return da > db_d
				var ta: int = int(a[1])
				var tb: int = int(b[1])
				if ta != tb:
					return ta > tb
				return str(a[2]) < str(b[2])
		)
		var limit: int = mini(max_places, candidates.size())
		for i in limit:
			var target_pid: String = str((candidates[i] as Array)[2])
			if MapChange.scar(db, target_pid, d_density, push.duplicate(true), year, season, cause_s, gd):
				count += 1
	return count


static func _apply_great_project_starts(
	db: WorldDB,
	gd: GameData,
	sect_by_key: Dictionary,
	place_by_cid: Dictionary,
	entries: Array,
	year: int,
	season: int
) -> int:
	if entries.is_empty():
		return 0
	var count: int = 0
	for raw_e in entries:
		if not (raw_e is Dictionary):
			continue
		var entry: Dictionary = raw_e as Dictionary
		var sid: String = _resolve_sect_id(db, sect_by_key, entry.get("sect", ""))
		var pid: String = _resolve_place_id(db, place_by_cid, entry.get("place", entry.get("place_id", null)))
		var gp_kind: String = _str(entry, "kind")
		if pid == "" or gp_kind == "":
			continue
		var res: Dictionary = _GreatProjectsSim.open_scripted_project(gd, db, sid, pid, gp_kind, year, season)
		if bool(res.get("ok", false)):
			count += 1
	return count


static func _apply_technique_dissemination(
	db: WorldDB,
	gd: GameData,
	cast_by_key: Dictionary,
	sect_by_key: Dictionary,
	entries: Array,
	remapped: Dictionary = {},
	abs_season: int = -1,
	claim_ref: String = ""
) -> Dictionary:
	var disseminations: int = 0
	var total_recipients: int = 0
	if entries.is_empty():
		return {"disseminations": 0, "recipients": 0}
	for raw_e in entries:
		if not (raw_e is Dictionary):
			continue
		var entry: Dictionary = raw_e as Dictionary
		var tech_id: String = _str(entry, "tech_id")
		if tech_id == "":
			tech_id = _str(entry, "tech")
		if tech_id == "":
			continue
		var tpl: Dictionary = gd.tech_template(tech_id)
		if tpl.is_empty():
			continue
		var canonical_key: String = str(tpl.get("id", tech_id))
		var layer: int = maxi(1, int(entry.get("layer", 2)))
		var inv_raw: String = _str(entry, "inventor")
		var inventor_pid: String = (
			str(remapped[inv_raw])
			if (inv_raw != "" and remapped.has(inv_raw))
			else _resolve_person_id(db, cast_by_key, entry.get("inventor", ""))
		)
		var sid: String = _resolve_sect_id(db, sect_by_key, entry.get("sect", ""))

		var inventor_granted: bool = false
		if inventor_pid != "":
			var inv_rec: Dictionary = db.get_record("people", inventor_pid)
			if not inv_rec.is_empty() and bool(inv_rec.get("alive", false)):
				if sid == "":
					sid = str(inv_rec.get("sect_id", "")).strip_edges()
				if _apply_add_tech(db, gd, inv_rec, inventor_pid, {"tech": tech_id, "layer": layer}):
					db.put("people", inv_rec)
					db.mark_s2_dirty(inventor_pid)
					db.mark_hook_dirty(inventor_pid)
					BuildGenerator.erase_db_power_cache(db, inventor_pid)
					inventor_granted = true

		var max_recips: int = clampi(int(entry.get("recipients", 4)), 0, 8)
		var recip_granted: int = 0
		if sid != "" and max_recips > 0:
			var candidates: Array = []
			for rec_v in db.table_view("people").values():
				if not (rec_v is Dictionary):
					continue
				var prec: Dictionary = rec_v as Dictionary
				var pid: String = str(prec.get("id", ""))
				if pid == "" or pid == inventor_pid:
					continue
				if (
					not bool(prec.get("alive", false))
					or bool(prec.get("is_player", false))
					or bool(prec.get("is_beast", false))
				):
					continue
				if str(prec.get("sect_id", "")) != sid:
					continue
				if abs_season >= 0 and WorldTicker.is_actor_claimed(db, pid, abs_season, CLAIM_OWNER, claim_ref):
					continue
				var techs: Dictionary = _dict(prec, "techniques")
				if techs.has(tech_id) or techs.has(canonical_key):
					continue
				candidates.append([int(prec.get("realm_index", 0)), pid])
			candidates.sort_custom(
				func(a: Array, b: Array) -> bool:
					var ra: int = int(a[0])
					var rb: int = int(b[0])
					if ra != rb:
						return ra > rb
					return str(a[1]) < str(b[1])
			)
			var disciple_layer: int = maxi(1, layer - 1)
			var limit: int = mini(max_recips, candidates.size())
			for i in limit:
				var rpid: String = str((candidates[i] as Array)[1])
				var rrec: Dictionary = db.get_record("people", rpid)
				if rrec.is_empty() or not bool(rrec.get("alive", false)):
					continue
				if _apply_add_tech(db, gd, rrec, rpid, {"tech": tech_id, "layer": disciple_layer}):
					db.put("people", rrec)
					db.mark_s2_dirty(rpid)
					BuildGenerator.erase_db_power_cache(db, rpid)
					recip_granted += 1

		if inventor_granted or recip_granted > 0:
			disseminations += 1
			total_recipients += recip_granted
	return {"disseminations": disseminations, "recipients": total_recipients}


static func _resolve_realm_index(gd: GameData, val: Variant) -> int:
	var n_realms: int = gd.realms().size()
	var s: String = str(val).strip_edges()
	var is_num: bool = typeof(val) == TYPE_INT or typeof(val) == TYPE_FLOAT
	if is_num or s.is_valid_int():
		var idx: int = int(val) if is_num else int(s)
		return idx if (idx >= 0 and idx < n_realms) else -1
	return gd.realm_index(s)


static func _resolve_place_id(db: WorldDB, place_by_cid: Dictionary, home_val: Variant) -> String:
	if typeof(home_val) == TYPE_INT or typeof(home_val) == TYPE_FLOAT:
		return str(place_by_cid.get(int(home_val), ""))
	var hs: String = str(home_val).strip_edges()
	if hs == "":
		return ""
	if hs.is_valid_int() and place_by_cid.has(int(hs)):
		return str(place_by_cid[int(hs)])
	return hs if db.has_record("places", hs) else ""


static func _apply_add_tech(db: WorldDB, gd: GameData, prec: Dictionary, pid: String, td: Dictionary) -> bool:
	var tech_id: String = str(td.get("tech", td.get("id", ""))).strip_edges()
	if tech_id == "":
		return false
	var tpl: Dictionary = gd.tech_template(tech_id)
	if tpl.is_empty():
		return false
	var techs: Dictionary = _dict(prec, "techniques")
	var manual: Dictionary = ItemFactory.new(gd).manual_from_template(tpl)
	var key: String = str(manual.get("tech_id", tech_id))
	var clamped_layer: int = clampi(
		maxi(1, int(td.get("layer", 1))), 1, maxi(1, int(manual.get("layers", tpl.get("layers", 9))))
	)
	if techs.has(key) and techs[key] is Dictionary:
		var cur_entry: Dictionary = techs[key] as Dictionary
		if clamped_layer > int(cur_entry.get("layer", 1)):
			cur_entry["layer"] = clamped_layer
			prec["techniques"] = techs
			return true
		return false
	manual["owner_id"] = pid
	db.add("items", manual)
	var def := {}
	for k in [
		"tech_id",
		"name",
		"tier",
		"tech_kind",
		"names",
		"layers",
		"bonuses",
		"passives",
		"abilities",
		"seal_clusters",
		"origin"
	]:
		def[k] = manual.get(k)
	var effects_arr: Array = _arr(manual, "effects")
	if not effects_arr.is_empty():
		def["effects"] = effects_arr.duplicate(true)
	techs[key] = {"def": def, "layer": clamped_layer, "mastery": 0.0, "seal_seasons": 0}
	prec["techniques"] = techs
	return true


static func _apply_grant_traits(
	db: WorldDB, gd: GameData, prec: Dictionary, traits_arr: Array, abs_season: int
) -> bool:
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
			var already: bool = false
			for ge in _arr(_dict(prec, "npc_traits"), "gained"):
				if ge is Dictionary and str((ge as Dictionary).get("id", "")) == tid:
					already = true
					break
			if not already and NpcTraits.grant(gd, prec, tid, abs_season, "", db) != "refused":
				changed = true
		elif (
			kind in ["path", "lifestyle", "health", "coping"]
			and NpcTraits.grant_v2(gd, prec, tid, abs_season, db) != "refused"
		):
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
	var named_s: String = _str(gear_d, "named")
	if named_s != "":
		art = items.named_artifact(named_s, ri, db, year)
	else:
		var base_id: String = _str(gear_d, "base")
		if base_id == "" or gd.artifact_base(base_id).is_empty():
			return ""
		var item_rng := RandomNumberGenerator.new()
		item_rng.seed = RngUtils.stable_hash("swe_gear:%s:%s:%s:%d" % [seed_str, ev_id, branch_id, gear_idx])
		art = items.artifact(item_rng, ri, int(gear_d.get("grade", 1)), str(gear_d.get("element", "none")), base_id)
	if art.is_empty():
		return ""
	var name_vi: String = _str(gear_d, "name_vi")
	var name_en: String = _str(gear_d, "name_en")
	if name_vi != "":
		art["name"] = name_vi
		art["name_vi"] = name_vi
	if name_en != "":
		art["name_en"] = name_en
	art["owner_id"] = pid
	art["authored_scripted"] = true
	return db.add("items", art)


static func _apply_awaken_dao(
	db: WorldDB, gd: GameData, prec: Dictionary, pid: String, aw: Dictionary, year: int, season: int
) -> bool:
	var live_way: String = DaoWay.resolve_live_way_id(gd, _str(aw, "way_id"), "")
	if live_way == "":
		return false
	var wu: Array = Character.normalize_ways_unlocked(prec.get("ways_unlocked", []))
	var added: bool = not wu.has(live_way)
	if added:
		wu.append(live_way)
	prec["ways_unlocked"] = wu
	if _str(prec, "canonical_dao") == "":
		prec["canonical_dao"] = live_way
	var facet: String = _str(aw, "facet")
	if facet != "":
		prec["dao_facet"] = facet
	if live_way == DaoWay.AVATAR_WAY_ID and _str(prec, "avatar_way_id") == "":
		prec["avatar_way_id"] = live_way
	var sd_raw: Dictionary = _dict(prec, "scripted_dao")
	if not sd_raw.is_empty():
		var sd: Dictionary = sd_raw.duplicate(true)
		sd["awakened"] = true
		prec["scripted_dao"] = sd
	if added:
		DaoWay.log_npc_way_fact(
			db,
			gd,
			pid,
			str(prec.get("name", pid)),
			str(prec.get("location_id", "")),
			int(prec.get("realm_index", 0)),
			live_way,
			year,
			season
		)
	return true


static func _add_unique_ref(refs: Array, seen: Dictionary, id: String) -> void:
	if id != "" and not seen.has(id):
		seen[id] = true
		refs.append(id)


static func _pick_legacy_headline(ev: Dictionary, branch: Dictionary, lang: String, fallback_val: String) -> String:
	var keys: PackedStringArray = (
		PackedStringArray(["legacy_title_vi", "legacy_headline_vi"])
		if lang == "vi"
		else PackedStringArray(["legacy_title_en", "legacy_headline_en"])
	)
	for k in keys:
		var bv: String = _str_only(branch, k)
		if bv != "":
			return bv
	for k in keys:
		var ev_v: String = _str_only(ev, k)
		if ev_v != "":
			return ev_v
	var b_gen: String = _str_only(branch, "legacy_title")
	if b_gen != "":
		return b_gen
	var e_gen: String = _str_only(ev, "legacy_title")
	if e_gen != "":
		return e_gen
	return fallback_val


static func _pick_legacy_text(ev: Dictionary, branch: Dictionary, lang: String, fallback_val: String) -> String:
	var chron_key: String = "text_vi" if lang == "vi" else "text_en"
	var b_lchron: String = _str_only(_dict(branch, "legacy_chronicle"), chron_key)
	if b_lchron != "":
		return b_lchron
	var lang_keys: PackedStringArray = (
		PackedStringArray(["legacy_chronicle_vi", "legacy_summary_vi"])
		if lang == "vi"
		else PackedStringArray(["legacy_chronicle_en", "legacy_summary_en"])
	)
	for k in lang_keys:
		var bv: String = _str_only(branch, k)
		if bv != "":
			return bv
	var e_lchron: String = _str_only(_dict(ev, "legacy_chronicle"), chron_key)
	if e_lchron != "":
		return e_lchron
	for k in lang_keys:
		var ev_v: String = _str_only(ev, k)
		if ev_v != "":
			return ev_v
	for k in ["legacy_chronicle", "legacy_summary"]:
		var bv: String = _str_only(branch, k)
		if bv != "":
			return bv
	for k in ["legacy_chronicle", "legacy_summary"]:
		var ev_v: String = _str_only(ev, k)
		if ev_v != "":
			return ev_v
	return fallback_val


static func _emit_chronicle_and_news(
	ctx: Dictionary,
	ev: Dictionary,
	branch: Dictionary,
	ev_id: String,
	branch_id: String,
	mut_res: Dictionary,
	actor_res: Dictionary = {}
) -> String:
	var db: WorldDB = ctx.db as WorldDB
	var cast_by_key: Dictionary = ctx.cast_by_key as Dictionary
	var sect_by_key: Dictionary = ctx.sect_by_key as Dictionary
	var place_by_cid: Dictionary = ctx.place_by_cid as Dictionary
	var wedding_blocked: bool = (
		bool(mut_res.get("wedding_attempted", false)) and not bool(mut_res.get("wedding_performed", false))
	)
	var pact_fallback_only: bool = wedding_blocked and int(mut_res.get("diplomatic_pacts", 0)) > 0
	if wedding_blocked and not pact_fallback_only:
		return ""
	var is_legacy: bool = bool(actor_res.get("is_legacy", false))
	var remapped: Dictionary = _dict(actor_res, "remapped")
	var chron: Dictionary = _dict(branch, "chronicle")
	var text_vi: String = _str(chron, "text_vi")
	var text_en: String = _str(chron, "text_en")
	var headline_vi: String = _str(branch, "headline_vi")
	var headline_en: String = _str(branch, "headline_en")
	if pact_fallback_only:
		headline_vi = "Minh Ước Ngoại Giao Thay Cho Hôn Lễ"
		headline_en = "Diplomatic Alliance Pact Signed Without Dynastic Wedding"
		text_vi = "Hai tông môn ký kết minh ước đình chiến và hòa hảo trực tiếp sau khi hôn ước dự định không thể cử hành."
		text_en = "The two sects concluded a formal diplomatic pact and truce directly after the proposed dynastic marriage could not proceed."
	elif is_legacy:
		var fb_name: String = str(actor_res.get("primary_fallback_name", "")).strip_edges()
		var orig_name: String = str(actor_res.get("original_actor_name", "")).strip_edges()
		text_vi = _bind_legacy_tokens(_pick_legacy_text(ev, branch, "vi", text_vi), fb_name, orig_name)
		text_en = _bind_legacy_tokens(_pick_legacy_text(ev, branch, "en", text_en), fb_name, orig_name)
		headline_vi = _bind_legacy_tokens(_pick_legacy_headline(ev, branch, "vi", headline_vi), fb_name, orig_name)
		headline_en = _bind_legacy_tokens(_pick_legacy_headline(ev, branch, "en", headline_en), fb_name, orig_name)
	if headline_vi == "" and text_vi != "":
		headline_vi = _first_sentence(text_vi)
	if headline_en == "" and text_en != "":
		headline_en = _first_sentence(text_en)
	var body_text: String = (
		text_vi
		if text_vi != ""
		else (headline_vi if headline_vi != "" else (text_en if text_en != "" else headline_en))
	)
	if body_text == "":
		return ""
	var people_refs: Array = []
	var seen_refs := {}
	var named_primary: bool = false
	if not pact_fallback_only:
		var prose_chk_en: String = text_en
		var prose_chk_vi: String = text_vi
		var primary_pid: String = str(mut_res.get("primary_pid", ""))
		for ck_v in _arr(chron, "people"):
			var ck_s: String = str(ck_v).strip_edges()
			var resolved_pid: String = str(remapped.get(ck_s, cast_by_key.get(ck_s, "")))
			if resolved_pid != "" and _person_named_in_chronicle(db, resolved_pid, prose_chk_en, prose_chk_vi):
				_add_unique_ref(people_refs, seen_refs, resolved_pid)
				if resolved_pid == primary_pid:
					named_primary = true
		if primary_pid != "" and _person_named_in_chronicle(db, primary_pid, prose_chk_en, prose_chk_vi):
			_add_unique_ref(people_refs, seen_refs, primary_pid)
			named_primary = true
	for sk_v in _arr(chron, "sects"):
		_add_unique_ref(people_refs, seen_refs, str(sect_by_key.get(str(sk_v).strip_edges(), "")))
	var ev_sect: String = _str(ev, "sect")
	if ev_sect != "":
		_add_unique_ref(people_refs, seen_refs, str(sect_by_key.get(ev_sect, "")))
	var place_refs: Array = []
	if chron.has("place") and chron["place"] != null:
		var pl_id: String = _resolve_place_id(db, place_by_cid, chron["place"])
		if pl_id != "":
			place_refs.append(pl_id)
	var fallback_loc_pid: String = str(mut_res.get("primary_pid", ""))
	if place_refs.is_empty() and not pact_fallback_only and fallback_loc_pid != "":
		var p_loc: String = str(db.peek_record("people", fallback_loc_pid).get("location_id", ""))
		if p_loc != "":
			place_refs.append(p_loc)
	var kind: String = _str(chron, "kind", "scripted_world_event")
	if kind == "":
		kind = "scripted_world_event"
	var base_cid: String = _str(chron, "id", "SWE-%s-%s" % [ev_id, branch_id])
	var final_cid: String = ("%s-pact" % base_cid) if pact_fallback_only else (("%s-legacy" % base_cid) if is_legacy else base_cid)
	var data := {
		"id": final_cid,
		"tier": _str(chron, "tier", "annal"),
		"authored": true,
		"scripted": true,
		"chronicle": true,
		"newsworthy": true,
		"scripted_event_id": ev_id,
		"branch_id": ("%s:pact_only" % branch_id) if pact_fallback_only else branch_id,
		"cast_key": "" if (pact_fallback_only or not named_primary) else str(mut_res.get("primary_ck", "")),
		"text_vi": text_vi,
		"text_en": text_en,
		"headline_vi": headline_vi,
		"headline_en": headline_en,
	}
	if bool(mut_res.get("wedding_attempted", false)):
		data["wedding_performed"] = bool(mut_res.get("wedding_performed", false))
	if is_legacy:
		data["legacy"] = true
		data["fallback_actor_id"] = str(actor_res.get("primary_fallback_pid", ""))
		data["fallback_actor_name"] = str(actor_res.get("primary_fallback_name", ""))
		data["fallback_role"] = str(actor_res.get("primary_fallback_role", ""))
		data["original_actor_key"] = str(actor_res.get("original_actor_key", ""))
	var rd: Dictionary = _dict(mut_res, "ripples")
	for rv in rd.values():
		if int(rv) > 0:
			data["ripples"] = rd.duplicate()
			break
	var gd_counts: Dictionary = _dict(mut_res, "geopolitics")
	for gv in gd_counts.values():
		if int(gv) > 0:
			data["geopolitics"] = gd_counts.duplicate()
			break
	var era_counts: Dictionary = _dict(mut_res, "world_eras")
	for ev_c in era_counts.values():
		if int(ev_c) > 0:
			data["world_eras"] = era_counts.duplicate()
			break
	return db.log_event(
		int(ctx.year), int(ctx.season), kind, body_text, people_refs, place_refs, Array(mut_res.get("items", [])), data
	)


static func _person_named_in_chronicle(db: WorldDB, pid: String, text_en: String, text_vi: String) -> bool:
	if db == null or pid == "":
		return false
	var prec: Dictionary = db.peek_record("people", pid)
	var pname: String = str(prec.get("name", "")).strip_edges()
	if pname.length() < 2:
		return false
	# Require the subject's name to appear in every non-empty rendered chronicle text so
	# sect-only scripted announcements never leak onto personal NPC biographies.
	var ok_en: bool = text_en == "" or text_en.contains(pname)
	var ok_vi: bool = text_vi == "" or text_vi.contains(pname)
	return ok_en and ok_vi


static func _first_sentence(text: String) -> String:
	var s: String = text.strip_edges()
	if s == "":
		return ""
	var best: int = -1
	for sep in [". ", "! ", "? ", "。", "！", "？"]:
		var idx: int = s.find(sep)
		if idx >= 0 and (best < 0 or idx < best):
			best = idx + (1 if sep.length() > 1 else sep.length())
	return s.substr(0, best).strip_edges() if best > 0 else s
