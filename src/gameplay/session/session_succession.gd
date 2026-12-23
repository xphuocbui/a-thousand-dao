class_name SessionSuccession
extends RefCounted
## Death settlement, Continue-mode heir/rebirth succession, and estate/companion inheritance
## (Codex & Karmic Carryover #12, ADR-0006, ADR-0011).
##
## Extracted collaborator behind [GameSession]. Zero back-references to [GameSession].

const _MarketAuctions := preload("res://src/gameplay/economy/market_auctions.gd")
const _EventStore := preload("res://src/gameplay/events/event_store.gd")
## Celebratory Ascension Karma bonus awarded in uncheated Fated Continue-mode lives on `Phi Thăng`.
const ASCENSION_KARMA_BONUS := 25
## WorldDB `"world"` table record id holding Continue-mode succession escrow & lineage state
## (abode_escrow, ascension_heirlooms, pre_death_map, fresh_karma_credited, start_stage_this_life).
## Absent on older saves (safe empty defaults).
const ESCROW_RECORD_ID := "w_succession_escrow"
## Default maximum lineage NPC ties carried forward into an heir's `past_ties` (Council P1-6).
const DEFAULT_HEIR_LINEAGE_TIES_MAX := 2


static func _escrow_rec(db: WorldDB, create: bool = false) -> Dictionary:
	if db == null:
		return {}
	var rec: Dictionary = db.get_record("world", ESCROW_RECORD_ID)
	if rec.is_empty():
		if not create:
			return {}
		rec = {
			"id": ESCROW_RECORD_ID,
			"abode_escrow": {},
			"ascension_heirlooms": [],
			"pre_death_map": {},
			"fresh_karma_credited": {},
			"start_stage_this_life": 0,
		}
		db.put("world", rec)
	return rec


## Conservatively baselines `start_stage_this_life` once on first load of an active legacy Gen 2+ heir
## whose save predates `w_succession_escrow.start_stage_this_life` (Codex #18).
static func baseline_legacy_heir_start_stage(db: WorldDB, current_stage: int) -> void:
	if db == null:
		return
	var existing: Dictionary = db.peek_record("world", ESCROW_RECORD_ID)
	if not existing.is_empty() and existing.has("start_stage_this_life"):
		return
	var rec: Dictionary = _escrow_rec(db, true)
	rec["start_stage_this_life"] = maxi(0, current_stage)
	db.put("world", rec)


## Read-only. Returns a deep copy of the escrowed Cave Abode snapshot during `STATUS_SUCCESSION`,
## or `{}` when absent (including old saves without escrow records).
static func get_abode_escrow(s: Object) -> Dictionary:
	if s == null or s.db == null:
		return {}
	var rec: Dictionary = _escrow_rec(s.db, false)
	var raw: Variant = rec.get("abode_escrow", {})
	return (raw as Dictionary).duplicate(true) if raw is Dictionary else {}


## Read-only. Returns a copy of escrowed Ascension heirloom item IDs waiting in the Continue-mode
## lineage heirloom pool (`WA-P2-08`), or `[]` when absent.
static func get_ascension_heirlooms(s: Object) -> Array:
	if s == null or s.db == null:
		return []
	var rec: Dictionary = _escrow_rec(s.db, false)
	var raw: Variant = rec.get("ascension_heirlooms", [])
	return (raw as Array).duplicate(true) if raw is Array else []


## Pure helper computing the 1-season array re-attunement fee (linh thạch) for an heir to preserve
## an escrowed Cave Abode's full grade instead of stepping down to `max(1, prev_grade - 1)` (Council P1-6).
static func abode_reattune_fee(
	gd: GameData, prev_grade: int, heir_realm: int, heir_tho: float = 0.0, formations: Dictionary = {}
) -> int:
	if gd == null:
		return 1
	var seasons_n: int = maxi(1, int(KarmicRules.config(gd).get("abode_reattune_seasons", 1)))
	var g_clamped: int = clampi(prev_grade, 1, 5)
	var abode_upkeep: int = CaveAbode.grade_upkeep(gd, g_clamped, heir_realm, heir_tho)
	var arr_upkeep: float = 0.0
	if not formations.is_empty():
		var fcfg: Dictionary = gd.file("crafting_formations")
		var cut: float = clampf(heir_tho * float(fcfg.get("tho_upkeep_cut_per_purity", 0.004)), 0.0, 0.9)
		var by_id: Dictionary = {}
		for raw_f in Array(fcfg.get("formations", [])):
			if raw_f is Dictionary:
				by_id[str((raw_f as Dictionary).get("id", ""))] = raw_f
		for raw_fid in formations.keys():
			var fid: String = str(raw_fid)
			var lv: int = maxi(0, int(formations[raw_fid]))
			if lv <= 0 or not by_id.has(fid):
				continue
			var per_lv: float = float((by_id[fid] as Dictionary).get("upkeep_lt_per_level", 0.0))
			arr_upkeep += per_lv * float(lv) * (1.0 - cut)
	return maxi(1, (abode_upkeep + int(ceil(arr_upkeep))) * seasons_n)


## Routes Ascension victory treasure item IDs cleanly into the Continue-mode lineage heirloom pool
## (`WA-P2-08`). Refused in One-Life mode; enforces bound and breakthrough exclusions.
## Returns `{ok, reason, escrowed_ids, rejected}`.
static func escrow_ascension_heirlooms(s: Object, reward_item_ids: Array) -> Dictionary:
	if s == null or s.db == null:
		return {"ok": false, "reason": "no_session", "escrowed_ids": [], "rejected": []}
	if s.playthrough_mode != KarmicRules.MODE_CONTINUE:
		return {"ok": false, "reason": "not_continue_mode", "escrowed_ids": [], "rejected": []}
	var rec: Dictionary = _escrow_rec(s.db, true)
	var pool: Array = Array(rec.get("ascension_heirlooms", [])).duplicate(true)
	var seen: Dictionary = {}
	for existing in pool:
		seen[str(existing)] = true
	var escrowed: Array = []
	var rejected: Array = []
	var bt_herbs: Array = Market.breakthrough_main_herbs(s.gd) if s.gd != null else []
	for raw_id in reward_item_ids:
		var iid: String = str(raw_id).strip_edges()
		if iid == "":
			continue
		var it: Dictionary = s.db.get_record("items", iid)
		if it.is_empty():
			rejected.append({"id": iid, "reason": "missing_item"})
			continue
		if bool(it.get("bound", false)):
			rejected.append({"id": iid, "reason": "bound"})
			continue
		if (
			_is_breakthrough_pill(s, it)
			or _is_breakthrough_talisman(s, it)
			or (str(it.get("kind", "")) == "herb" and bt_herbs.has(str(it.get("template", ""))))
		):
			rejected.append({"id": iid, "reason": "breakthrough_item"})
			continue
		s.db.mark_lost(it, false)
		it["ascension_heirloom"] = true
		if not seen.has(iid):
			seen[iid] = true
			pool.append(iid)
		escrowed.append(iid)
	rec["ascension_heirlooms"] = pool
	s.db.put("world", rec)
	return {"ok": true, "reason": "", "escrowed_ids": escrowed, "rejected": rejected}


static func _format_ascended_epitaph(name_s: String, realm_s: String, age_n: int, clock_s: String) -> String:
	var key := &"ui.succession.ascended_epitaph"
	var dom: TranslationDomain = TranslationServer.get_or_add_domain(&"game_ui")
	if dom != null:
		var tr_s: String = String(dom.translate(key))
		if tr_s != "" and tr_s != String(key):
			return (
				tr_s.replace("{p0}", name_s)
				.replace("{p1}", realm_s)
				.replace("{p2}", str(age_n))
				.replace("{p3}", clock_s)
			)
	var want_vi: bool = TranslationServer.get_locale().to_lower().replace("-", "_").begins_with("vi")
	if want_vi:
		return (
			"%s, bậc %s, ở tuổi %d vào %s đã phá toái hư không phi thăng Thượng Giới, để lại truyền thuyết bất hủ khắp đại lục."
			% [name_s, realm_s, age_n, clock_s]
		)
	return (
		"%s, %s, shattered the mortal firmament at age %d in %s and ascended to the Upper Realm, leaving an undying legend across the continent."
		% [name_s, realm_s, age_n, clock_s]
	)


## Ends the active life, settles estate/companions/ties, records Codex life, and emits `life_ended`.
static func end_life(s: Object, cause: String, killer_id: String = "", cause_key: String = "") -> void:
	if s.life_over:
		return
	var is_sandbox: bool = s.has_method("is_sandbox_mode") and bool(s.call("is_sandbox_mode"))
	var is_obs: bool = s.has_method("is_observer_mode") and bool(s.call("is_observer_mode"))
	var is_tainted: bool = bool(s.cheated) or is_sandbox or is_obs
	var is_ascended: bool = cause == "ascended"
	if is_ascended and s.player != null:
		s.player.player_milestones["ascended_upper_realm"] = true
	s.life_over = true
	if not is_sandbox:
		s._finish_ratings(false)
	else:
		# Join any running background rating worker threads while preserving in-flight batch objects
		# across split possessed-host death (`end_life()` -> `finalize_sandbox_death()`, CL-P2-1).
		for b in [s._rating_prev, s._rating_batch, s._rating_mirror_prev, s._rating_mirror_batch]:
			if b != null:
				(b as SeasonBatch).finish()
	s._last_death_player_id = s.player.id
	s._last_death_killer = killer_id
	s._last_death_sect_id = s.player.sect_id
	s._last_death_region_id = str(s.db.get_record("places", s.player.location_id).get("region_id", ""))
	s._last_death_surname = Families.surname_of(s.gd, s.player.name)
	_snapshot_pre_death_ties(s)
	var pre_db_rec: Dictionary = (
		s.db.peek_record("people", s.player.id).duplicate(true)
		if s.db != null and s.player != null and s.player.id != ""
		else {}
	)

	s.sync_player()
	if is_ascended and not is_tainted and s.has_method("_check_achievements"):
		s._check_achievements()
	var p_rec: Dictionary = s.db.get_record("people", s.player.id)
	# Cancel sealing escrow & pending auction lots strictly BEFORE purse settlement and death loot.
	s._cancel_sealing_job_on_death(p_rec)
	_MarketAuctions.on_person_death(s.db, s.player.id, s.player)

	var estate_heir: String = _resolve_player_estate_heir(s, p_rec, killer_id)
	s._last_death_default_heir = estate_heir
	var is_continue: bool = (s.playthrough_mode == KarmicRules.MODE_CONTINUE) and not is_sandbox

	if is_continue:
		s._last_death_natal_beast_id = _snapshot_and_clear_natal_beast(s, s.player.id)
		s._last_death_estate_held = killer_id == ""
		if killer_id != "":
			_settle_player_purse(s, estate_heir)
	else:
		s._last_death_natal_beast_id = ""
		s._last_death_estate_held = false
		_settle_player_purse(s, estate_heir)

	s.player.alive = false
	s.player.death_cause = cause
	p_rec["alive"] = false
	p_rec["death_cause"] = cause
	p_rec["death_year"] = s.year
	s.db.mark_dead(s.player.id)
	var home_d: Dictionary = s.db.get_record("places", s.player.home_id)
	if is_continue:
		_snapshot_pre_death_map(s)
		if str(home_d.get("qi", {}).get("abode", {}).get("owner", "")) == s.player.id:
			var living_heirs: Array = KarmicRules.heir_candidates(
				s.gd, s.db, s.player.id, killer_id, 0, s._last_death_disciples
			)
			if living_heirs.is_empty():
				CaveAbode.ruin(home_d)
				_clear_abode_escrow(s.db)
			else:
				_snapshot_abode_escrow(s, home_d)
		else:
			_clear_abode_escrow(s.db)
	else:
		if str(home_d.get("qi", {}).get("abode", {}).get("owner", "")) == s.player.id:
			CaveAbode.ruin(home_d)
	GreatProjects.on_player_death(s.gd, s.db, s.player.id, s.player.home_id)
	if s.ticker != null and not is_ascended:
		s.ticker.bereave_close_ties(p_rec, s.year, s.season)
	var death_eid: String = ""
	if is_ascended:
		var has_asc_log: bool = false
		for ev in s.db.events_of(s.player.id):
			if (
				ev is Dictionary
				and str((ev as Dictionary).get("type", "")) == "player_ascended"
				and int((ev as Dictionary).get("year", -1)) == s.year
			):
				has_asc_log = true
				death_eid = str((ev as Dictionary).get("id", ""))
				break
		if not has_asc_log:
			var pl_rec_a: Dictionary = s.db.get_record("places", s.player.location_id)
			var pl_name_a: String = str(pl_rec_a.get("name", s.player.location_id)) if not pl_rec_a.is_empty() else s.player.location_id
			var asc_p := {
				"actor": s.player.name,
				"actor_id": s.player.id,
				"place": pl_name_a,
				"place_id": s.player.location_id,
				"year": s.year,
				"season": s.season,
			}
			death_eid = s.db.log_event(
				s.year,
				s.season,
				"player_ascended",
				"Năm %d, %s phá toái hư không phía trên %s, phi thăng Thượng Giới trong ánh hào quang vạn trượng." % [s.year, s.player.name, pl_name_a],
				[s.player.id],
				[s.player.location_id] if s.player.location_id != "" else [],
				[],
				{
					"news": true,
					"newsworthy": true,
					"ascended": true,
					"text_key": "history.player_ascended",
					"text_params": asc_p,
				}
			)
			var asc_ev_r: Dictionary = s.db.get_record("events", death_eid)
			if not asc_ev_r.is_empty():
				asc_ev_r["text_key"] = "history.player_ascended"
				asc_ev_r["text_params"] = asc_p.duplicate(true)
	else:
		death_eid = s._log("player_death", {"a": s.player.id, "cause": cause})
	InteractionService.on_player_death(s.db, s.player.id, s.year, s.season)
	if s.quests != null:
		s.quests.on_player_death(s.player, s.year, s.season, {"season_idx": s.season_index()})
	if s.event_engine != null:
		s.event_engine.on_root_death(s.player.id, s.year, s.season)
	s.pending_event = {}
	s.pending_meta = {}
	s.pending_mercy = {}
	s.pending_perk_offer = []
	s.pending_perk_context = ""
	s.pending_way_glimpse = {}
	if not is_continue or killer_id != "":
		s.db.items_on_death(s.player.id, s.player.location_id, killer_id, estate_heir)
		s.player.equipped = []
		s.player.equip_slots = {}
	if not is_continue:
		_release_dead_player_companions(s, s.player.id)
	if s.ticker != null:
		var succ_leader: String = s.ticker.settle_sect_leader(p_rec)
		if succ_leader != "":
			s._log("tick_succession", {"a": succ_leader, "b": s.player.id})
	(
		TieTick
		. enqueue(
			s.db,
			{
				"kind": "death",
				"dead": s.player.id,
				"killer": killer_id,
				"known": killer_id != "",
				"cause": "ascended" if is_ascended else (cause_key if cause_key != "" else "death"),
				"place": s.player.location_id,
				"event": death_eid,
			}
		)
	)
	TieTick.run(s.gd, s.db, s.season_index())

	var realm_lbl_end: String = s.gd.realm_label(s.player.realm_index, s.player.stage)
	if is_ascended:
		s.epitaph_text = _format_ascended_epitaph(s.player.name, realm_lbl_end, int(s.player.age), s.clock_label())
	else:
		var facts: String = (
			"%s, %s, died at age %d in %s. Linh căn: %s. Cause: %s. Notable events: %s"
			% [
				s.player.name,
				realm_lbl_end,
				int(s.player.age),
				s.clock_label(),
				s.player.linh_can.describe(s.gd),
				cause,
				"; ".join(s.db.events_of(s.player.id).slice(-8).map(func(e): return str(e.text)))
			]
		)
		s.epitaph_text = s.narrator.epitaph(facts).text
	s.sync_player()
	if s.codex != null and not is_sandbox and not is_obs:
		s.codex.record_life(s, cause, s.playthrough_mode, s.playthrough_id)

	var asc_karma_bonus: int = 0
	var fresh_karma_bonus: int = 0
	var fresh_karma_breakdown: Dictionary = {}
	if is_continue:
		var base_karma: int = KarmicRules.karma_earned(
			s.gd,
			s.playthrough_mode,
			s.player.birth_mode,
			is_tainted,
			s.player.realm_index,
			s.is_heir_life,
			s.start_realm_this_life,
			s.k_new_this_life
		)
		if is_ascended and s.player.birth_mode == "thien_dinh" and not is_tainted:
			asc_karma_bonus = ASCENSION_KARMA_BONUS
		var fa_cfg: Dictionary = KarmicRules.fresh_achievement_config(s.gd)
		var min_gen: int = maxi(2, int(fa_cfg.get("min_generation", 2)))
		var cap_per_life: int = int(fa_cfg.get("cap_per_life", 6))
		var esc_rec: Dictionary = _escrow_rec(s.db, false)
		var credited_v: Variant = esc_rec.get("fresh_karma_credited", {})
		var credited_map: Dictionary = credited_v as Dictionary if credited_v is Dictionary else {}
		var newly_cred: Array = []
		if s.continue_generation >= min_gen or s.is_heir_life:
			var fresh_ms: Dictionary = _collect_fresh_life_milestones(s, is_ascended, esc_rec)
			var fresh_res: Dictionary = KarmicRules.fresh_achievement_karma(
				s.gd,
				s.playthrough_mode,
				s.player.birth_mode,
				is_tainted,
				s.continue_generation,
				s.is_heir_life,
				fresh_ms,
				credited_map
			)
			fresh_karma_bonus = int(fresh_res.get("karma", 0))
			fresh_karma_breakdown = Dictionary(fresh_res.get("breakdown", {})).duplicate(true)
			newly_cred = Array(fresh_res.get("newly_credited", [])).duplicate()
		# WB-P1-15 / Codex #22: award +1 capped Karma once per life when `dao_stele_karma_boons >= 1`.
		if s.player.birth_mode == "thien_dinh" and not is_tainted:
			var stele_boons: int = maxi(
				int(_EventStore.get_var(s.db, s.player.id, "dao_stele_karma_boons", 0)),
				int(s.player.player_milestones.get("dao_stele_karma_boons", 0))
			)
			var stele_key: String = "dao_stele_karma:%s" % s.player.id
			if stele_boons >= 1 and not bool(credited_map.get(stele_key, false)):
				if cap_per_life <= 0 or fresh_karma_bonus < cap_per_life:
					fresh_karma_bonus += 1
					fresh_karma_breakdown["dao_stele_karma_boon"] = 1
					newly_cred.append(stele_key)
		if not newly_cred.is_empty():
			var esc_w: Dictionary = _escrow_rec(s.db, true)
			var cred_w: Dictionary = Dictionary(esc_w.get("fresh_karma_credited", {})).duplicate(true)
			for ck in newly_cred:
				cred_w[str(ck)] = true
			esc_w["fresh_karma_credited"] = cred_w
			s.db.put("world", esc_w)
		s._last_death_karma_earned = base_karma + asc_karma_bonus + fresh_karma_bonus
		s.karma += s._last_death_karma_earned
		s.playthrough_status = KarmicRules.STATUS_SUCCESSION
	else:
		s._last_death_karma_earned = 0
		s.playthrough_status = KarmicRules.STATUS_ENDED
	if is_sandbox:
		s._pending_sandbox_death = true

	var memorial_portrait_inputs: Dictionary = {
		"id": s.player.id,
		"cast_key": str(pre_db_rec.get("cast_key", p_rec.get("cast_key", ""))),
		"gender": s.player.gender,
		"age": s.player.age,
		"aged_old": s.player.aged_old,
		"alive": false,
		"realm_index": int(s.player.realm_index),
		"sect_id": s._last_death_sect_id,
	}
	if pre_db_rec.has("born_year"):
		memorial_portrait_inputs["born_year"] = pre_db_rec["born_year"]
	if pre_db_rec.has("visual_age_band"):
		memorial_portrait_inputs["visual_age_band"] = pre_db_rec["visual_age_band"]
	var memorial_snapshot: Dictionary = {
		"deceased_id": s.player.id,
		"deceased_name": s.player.name,
		"deceased_realm_index": int(s.player.realm_index),
		"deceased_realm_label": realm_lbl_end,
		"deceased_age": int(s.player.age),
		"deceased_portrait_inputs": memorial_portrait_inputs,
	}
	s.set_meta(&"_last_death_memorial", memorial_snapshot)

	var summary := {
		"name": s.player.name,
		"realm": realm_lbl_end,
		"realm_index": int(s.player.realm_index),
		"age": s.player.age,
		"deceased_id": s.player.id,
		"deceased_name": s.player.name,
		"deceased_realm_index": int(s.player.realm_index),
		"deceased_realm_label": realm_lbl_end,
		"deceased_age": int(s.player.age),
		"cause": cause,
		"ascended": is_ascended,
		"ascension_karma_bonus": asc_karma_bonus,
		"fresh_karma_bonus": fresh_karma_bonus,
		"fresh_karma_breakdown": fresh_karma_breakdown,
		"mode": s.playthrough_mode,
		"status": s.playthrough_status,
		"karma": s.karma,
		"karma_earned": s._last_death_karma_earned,
		"sandbox_death": is_sandbox,
	}
	s.life_ended.emit(summary)
	s._events.append({"kind": "life_ended", "summary": summary})


## Pure read-only helper resolving authoritative deceased memorial identity for succession views.
## Uses the settled death snapshot when present, falling back to the persisted WorldDB people record
## (or matching dead player) after save/reload. Never guesses missing fields from epitaph prose.
static func _deceased_memorial(s: Object, dead_id: String) -> Dictionary:
	var is_dead_state: bool = (
		s.life_over
		or s.playthrough_status == KarmicRules.STATUS_SUCCESSION
		or s.playthrough_status == KarmicRules.STATUS_ENDED
		or (s.player != null and not s.player.alive)
	)
	if not is_dead_state:
		return {}
	if s.has_meta(&"_last_death_memorial"):
		var raw_mem: Variant = s.get_meta(&"_last_death_memorial", null)
		if raw_mem is Dictionary and not (raw_mem as Dictionary).is_empty():
			var mem_d: Dictionary = raw_mem as Dictionary
			var mem_id: String = str(mem_d.get("deceased_id", ""))
			if dead_id == "" or mem_id == dead_id:
				return mem_d.duplicate(true)
	var dead_rec: Dictionary = s.db.peek_record("people", dead_id) if (s.db != null and dead_id != "") else {}
	var use_player: bool = s.player != null and (dead_id == "" or s.player.id == dead_id)
	if dead_rec.is_empty() and not use_player:
		return {}
	var d_id: String = dead_id if dead_id != "" else (s.player.id if use_player else "")
	var d_name: String = (
		s.player.name if (use_player and s.player.name != "") else str(dead_rec.get("name", ""))
	)
	var has_ri: bool = use_player or dead_rec.has("realm_index")
	var d_ri: int = (
		int(s.player.realm_index)
		if use_player
		else (int(dead_rec["realm_index"]) if dead_rec.has("realm_index") else -1)
	)
	var d_stage: int = int(s.player.stage) if use_player else int(dead_rec.get("stage", 0))
	var d_realm_label: String = (
		s.gd.realm_label(d_ri, d_stage) if (s.gd != null and has_ri and d_ri >= 0) else ""
	)
	var has_age: bool = use_player or dead_rec.has("age")
	var d_age: int = (
		int(s.player.age) if use_player else (int(dead_rec["age"]) if dead_rec.has("age") else -1)
	)
	var d_sect_id: String = (
		s._last_death_sect_id
		if s._last_death_sect_id != ""
		else (s.player.sect_id if use_player else str(dead_rec.get("sect_id", "")))
	)
	var p_inputs: Dictionary = {}
	if d_id != "" or d_name != "" or has_ri:
		p_inputs = {
			"id": d_id,
			"cast_key": str(dead_rec.get("cast_key", "")),
			"gender": s.player.gender if use_player else str(dead_rec.get("gender", "male")),
			"age": s.player.age if use_player else float(dead_rec.get("age", 16.0)),
			"aged_old": s.player.aged_old if use_player else bool(dead_rec.get("aged_old", false)),
			"alive": false,
			"realm_index": d_ri if (has_ri and d_ri >= 0) else 0,
			"sect_id": d_sect_id,
		}
		if dead_rec.has("born_year"):
			p_inputs["born_year"] = dead_rec["born_year"]
		if dead_rec.has("visual_age_band"):
			p_inputs["visual_age_band"] = dead_rec["visual_age_band"]
	return {
		"deceased_id": d_id,
		"deceased_name": d_name,
		"deceased_realm_index": d_ri if (has_ri and d_ri >= 0) else -1,
		"deceased_realm_label": d_realm_label,
		"deceased_age": d_age if (has_age and d_age >= 0) else -1,
		"deceased_portrait_inputs": p_inputs,
	}


## Read-only. Returns the succession choices available after death in Continue mode
## (heirs with karma costs, lineage rebirth status, free origins, epitaph, karma).
static func succession_options(s: Object) -> Dictionary:
	var dead_id: String = (
		s._last_death_player_id if s._last_death_player_id != "" else (s.player.id if s.player != null else "")
	)
	var memorial: Dictionary = _deceased_memorial(s, dead_id)
	var sect_rec: Dictionary = (
		s.db.get_record("sects", s._last_death_sect_id) if s.db != null and s._last_death_sect_id != "" else {}
	)
	var l_cost: int = KarmicRules.lineage_cost(s.gd)
	var total_perks: int = ProgressionEdges.perks(s.gd).size()
	var end_cause: String = str(s.player.death_cause) if s.player != null else ""
	var is_asc: bool = end_cause == "ascended"
	var asc_bonus: int = (
		ASCENSION_KARMA_BONUS
		if (
			is_asc
			and s.player != null
			and s.player.birth_mode == "thien_dinh"
			and not s.cheated
			and not (s.has_method("is_sandbox_mode") and bool(s.call("is_sandbox_mode")))
			and not (s.has_method("is_observer_mode") and bool(s.call("is_observer_mode")))
		)
		else 0
	)
	var p_inputs_raw: Variant = memorial.get("deceased_portrait_inputs", {})
	var p_inputs_copy: Dictionary = (p_inputs_raw as Dictionary).duplicate(true) if p_inputs_raw is Dictionary else {}
	var heirs_list: Array = (
		KarmicRules.heir_candidates(s.gd, s.db, dead_id, s._last_death_killer, s.karma, s._last_death_disciples)
		if s.db != null
		else []
	)
	var abode_esc_opt: Dictionary = get_abode_escrow(s)
	var abode_reattune_fee_opt: int = 0
	if not abode_esc_opt.is_empty():
		var ref_realm: int = int(s.player.realm_index) if s.player != null else 0
		var ref_tho: float = (
			s.player.linh_can.purity("tho") if (s.player != null and s.player.linh_can != null) else 0.0
		)
		if not heirs_list.is_empty() and s.db != null:
			var h0_id: String = str((heirs_list[0] as Dictionary).get("id", ""))
			var h0_rec: Dictionary = s.db.peek_record("people", h0_id) if h0_id != "" else {}
			if not h0_rec.is_empty():
				var h0_char := Character.from_dict(h0_rec.duplicate(true))
				ref_realm = int(h0_rec.get("realm_index", ref_realm))
				ref_tho = h0_char.linh_can.purity("tho") if h0_char.linh_can != null else 0.0
		var esc_grade_o: int = clampi(int(abode_esc_opt.get("grade", 1)), 1, 5)
		var esc_forms_o: Dictionary = (
			Dictionary(abode_esc_opt.get("formations", {}))
			if abode_esc_opt.get("formations", null) is Dictionary
			else {}
		)
		abode_reattune_fee_opt = abode_reattune_fee(s.gd, esc_grade_o, ref_realm, ref_tho, esc_forms_o)
		abode_esc_opt["reattune_fee_lt"] = abode_reattune_fee_opt
	return {
		"status": s.playthrough_status,
		"mode": s.playthrough_mode,
		"cause": end_cause,
		"ascended": is_asc,
		"ascension_karma_bonus": asc_bonus,
		"epitaph": s.epitaph_text,
		"deceased_id": str(memorial.get("deceased_id", "")),
		"deceased_name": str(memorial.get("deceased_name", "")),
		"deceased_realm_index": int(memorial.get("deceased_realm_index", -1)),
		"deceased_realm_label": str(memorial.get("deceased_realm_label", "")),
		"deceased_age": int(memorial.get("deceased_age", -1)),
		"deceased_portrait_inputs": p_inputs_copy,
		"karma": s.karma,
		"karma_earned": s._last_death_karma_earned,
		"birth_mode": s.player.birth_mode if s.player != null else "thien_dinh",
		"heirs": heirs_list,
		"lineage":
		{
			"sect_id": s._last_death_sect_id,
			"sect_name": str(sect_rec.get("name", "")),
			"sect_alive": not sect_rec.is_empty() and str(sect_rec.get("status", "active")) == "active",
			"clan_region_id": s._last_death_region_id,
			"clan_surname": s._last_death_surname,
			"clan_available": s._last_death_region_id != "",
			"cost": l_cost,
			"affordable": s.karma >= l_cost,
		},
		"origins": Array(s.gd.attributes().get("origins", [])).duplicate(true),
		"rebirth_years": KarmicRules.rebirth_years(s.gd),
		"rebirth_seasons": KarmicRules.rebirth_seasons(s.gd),
		"perk_extra_max": KarmicRules.perk_extra_max(s.gd),
		"total_perks": total_perks,
		"unheld_perks": total_perks,
		"pending_perk_offer": s.pending_perk_offer.duplicate(true),
		"abode_escrow": abode_esc_opt,
		"abode_reattune_fee_lt": abode_reattune_fee_opt,
		"ascension_heirlooms": get_ascension_heirlooms(s),
	}


static func _apply_successor_perk(
	s: Object, target: Character, opts: Dictionary, perk_extra: int, birth_mode: String, context_tag: String
) -> Dictionary:
	var offered: Array = KarmicRules.roll_successor_perks(s.gd, s.rng, target.perks, perk_extra, birth_mode)
	var chosen: String = str(opts.get("perk", opts.get("chosen_perk_id", "")))
	var valid_explicit: bool = (
		chosen != "" and not ProgressionEdges.perk(s.gd, chosen).is_empty() and not target.perks.has(chosen)
	)
	var next_offer: Array = []
	var next_ctx: String = ""
	if valid_explicit:
		ProgressionEdges.apply_birth(target, s.gd, chosen)
	elif bool(opts.get("defer_perk_pick", false)):
		if not offered.is_empty():
			next_offer = offered.duplicate(true)
			next_ctx = context_tag
	elif not offered.is_empty():
		ProgressionEdges.apply_birth(target, s.gd, str(offered[0]))
	return {"offered": offered, "next_offer": next_offer, "next_ctx": next_ctx}


static func _reset_successor_session(
	s: Object, is_heir: bool, start_realm: int, next_offer: Array, next_ctx: String
) -> void:
	s.is_heir_life = is_heir
	s.start_realm_this_life = start_realm
	s.continue_generation += 1
	if s.player.birth_mode == "thien_dinh":
		s.fated_continue_generation += 1
	s.k_new_this_life = 0
	s.recognition_used = 0
	s.co_duyen_used = {}
	s.pending_event = {}
	s.pending_meta = {}
	s.pending_mercy = {}
	s.pending_perk_offer = next_offer
	s.pending_perk_context = next_ctx
	s.pending_way_glimpse = {}
	s.pending_tribulation_reward = {}
	s.last_tribulation = {}
	s.tribulation_prep = {}
	s.epitaph_text = ""
	if s.has_meta(&"_last_death_memorial"):
		s.remove_meta(&"_last_death_memorial")
	s.life_over = false
	s.playthrough_status = KarmicRules.STATUS_ACTIVE
	s.season_time_used = 0.0


static func _clear_last_death_hold(s: Object) -> void:
	s._last_death_natal_beast_id = ""
	s._last_death_default_heir = ""
	s._last_death_estate_held = false


static func _mark_prior_player(s: Object, dead_id: String, clear_containers: bool = false, zero_purse: bool = false) -> void:
	var old_rec: Dictionary = s.db.get_record("people", dead_id)
	if not old_rec.is_empty():
		s.db.sync_purse(dead_id)
		old_rec["is_player"] = false
		old_rec["prior_player"] = true
		if clear_containers:
			old_rec["beasts"] = []
			old_rec["insect_colonies"] = []
		if zero_purse:
			old_rec["linh_thach"] = 0.0
			if clear_containers and s.player != null and s.player.id == dead_id:
				old_rec["equipped"] = []
				old_rec["equip_slots"] = {}
		elif s.player != null and s.player.id == dead_id:
			old_rec["linh_thach"] = s.player.linh_thach
			if clear_containers:
				old_rec["equipped"] = []
				old_rec["equip_slots"] = {}
		s.db.put("people", old_rec)
		NpcMilestones.evict_db_cache(s.db.get_instance_id())
		if s != null and s.event_engine != null and s.event_engine.has_method("invalidate_npc_people_index"): s.event_engine.invalidate_npc_people_index()
	_record_prior_player(s, dead_id)


## Hydrates a living [Character] from WorldDB record [param pid] for possession or succession
## without karma, perk, generation, or estate side effects (ADR-0017 Decision 1.4).
## Converts lazy NPC Natal Treasure anchor counters (`natal_base_seasons` / `natal_anchor_season`)
## into live player `natal_seasons` and applies `home_id` fallback.
static func hydrate_player_from_record(s: Object, pid: String) -> Character:
	if s == null or s.db == null or pid == "":
		return null
	s.db.sync_purse(pid)
	s.db.sync_age(pid)
	var rec: Dictionary = s.db.get_record("people", pid)
	if rec.is_empty():
		return null
	var new_p := Character.from_dict(rec.duplicate(true))
	new_p.is_player = true
	new_p.alive = true
	if s.event_engine != null and s.event_engine.has_method("invalidate_npc_people_index"): s.event_engine.invalidate_npc_people_index()
	if new_p.natal_item_id != "":
		var base_s: int = maxi(0, int(rec.get("natal_base_seasons", 0)))
		var anchor_s: int = int(rec.get("natal_anchor_season", -1))
		if base_s > 0 or anchor_s >= 0:
			new_p.natal_seasons = (
				base_s if new_p.natal_paused else BuildGenerator.natal_seasons_eff(rec, s.season_index())
			)
		var nat_it: Dictionary = s.db.get_record("items", new_p.natal_item_id)
		if (
			nat_it.is_empty()
			or str(nat_it.get("owner_id", "")) != new_p.id
			or str(nat_it.get("kind", "")) != "artifact"
			or not new_p.equipped.has(new_p.natal_item_id)
		):
			new_p.natal_item_id = ""
			new_p.natal_seasons = 0
			new_p.natal_paused = false
	else:
		new_p.natal_seasons = 0
	new_p.natal_base_seasons = 0
	new_p.natal_anchor_season = -1
	new_p.natal_attuned_this_season = false
	if rec.has("natal_base_seasons") or rec.has("natal_anchor_season"):
		s.db.sync_purse(pid)
		s.db.sync_age(pid)
		rec["natal_base_seasons"] = 0
		rec["natal_anchor_season"] = -1
		s.db.put("people", rec)
	if new_p.home_id == "":
		new_p.home_id = new_p.location_id
	return new_p


## Action. Continues a dead Continue-mode playthrough as eligible heir [param heir_id]
## (Rule 4-6, AC-CK-04, 05, 07, 20). [param opts]: perk_extra (int), perk / chosen_perk_id (String).
## Returns {ok, lines, karma_spent, karma_left, offered_perks}; a frontend calls it through run() (ADR-0006).
static func succeed_heir(s: Object, heir_id: String, opts: Dictionary = {}) -> Dictionary:
	if s.db == null or s.player == null:
		return {"ok": false, "lines": ["No playthrough in progress."]}
	if s.playthrough_mode != KarmicRules.MODE_CONTINUE or s.playthrough_status != KarmicRules.STATUS_SUCCESSION:
		return {"ok": false, "lines": ["Succession is only available after death in Continue mode."]}
	var dead_id: String = s._last_death_player_id if s._last_death_player_id != "" else s.player.id
	var found: bool = false
	for cand in KarmicRules.heir_candidates(
		s.gd, s.db, dead_id, s._last_death_killer, s.karma, s._last_death_disciples
	):
		if str(cand.get("id", "")) == heir_id:
			found = true
			break
	if not found:
		return {"ok": false, "lines": ["'%s' is not an eligible living heir." % heir_id]}
	var heir_rec: Dictionary = s.db.get_record("people", heir_id)
	var birth_mode: String = KarmicRules.successor_birth_mode(s.player.birth_mode, true)
	var perk_extra: int = int(opts.get("perk_extra", 0))
	var unheld_count: int = KarmicRules.unheld_perks(s.gd, Array(heir_rec.get("perks", []))).size()
	var spend: Dictionary = KarmicRules.validate_spend(
		s.gd, s.karma, true, int(heir_rec.get("realm_index", 0)), false, perk_extra, unheld_count, birth_mode
	)
	if not bool(spend.ok):
		return {
			"ok": false,
			"reason": str(spend.reason),
			"lines": ["Cannot succeed as %s: %s." % [str(heir_rec.get("name", heir_id)), str(spend.reason)]]
		}
	s.karma = int(spend.karma_left)

	var pre_death_ties_snap: Array = s.past_ties.duplicate(true)
	var held_natal_beast_id: String = s._last_death_natal_beast_id
	var held_beast_ids: Array = _collect_owned_beast_ids(s, dead_id, true)
	var old_rec: Dictionary = s.db.get_record("people", dead_id)
	var dead_colonies: Array = (
		s.player.insect_colonies.duplicate(true)
		if s.player.id == dead_id
		else Array(old_rec.get("insect_colonies", [])).duplicate(true)
	)
	var priority_item_ids: Array = Array(opts.get("priority_item_ids", []))
	var inherit_abode_opt: bool = bool(opts.get("inherit_abode_escrow", true))
	var reattune_abode_opt: bool = bool(opts.get("reattune_abode_escrow", false))
	var abode_escrow_snap: Dictionary = get_abode_escrow(s)
	var estate_plan: Dictionary = _plan_continue_heir_estate(
		s, dead_id, heir_id, priority_item_ids, {"inherit_abode_escrow": inherit_abode_opt}
	)
	var protected_herb_ids: Dictionary = _apply_planned_escrowed_herbs(
		s, heir_id, Array(estate_plan.get("protected_planted_herbs", []))
	)
	if s._last_death_estate_held or not get_ascension_heirlooms(s).is_empty():
		settle_continue_heir_estate(s, dead_id, heir_id, priority_item_ids, protected_herb_ids, estate_plan)
		s._last_death_estate_held = false

	if s.player.id == dead_id:
		s.player.beasts = []
		s.player.insect_colonies = []
	_mark_prior_player(s, dead_id, true)

	var new_p: Character = hydrate_player_from_record(s, heir_id)
	if new_p == null:
		return {"ok": false, "lines": ["Failed to hydrate heir '%s'." % heir_id]}
	_promote_heir_purse(s, new_p, heir_id)
	new_p.birth_mode = birth_mode
	new_p.ever_joined_sect = new_p.sect_id != ""
	new_p.breakthrough_ages = {}
	new_p.hoa_than_root_tier = 0
	new_p.player_milestones = {}
	var abode_transfer: Dictionary = _apply_abode_escrow_to_heir(
		s, new_p, dead_id, abode_escrow_snap, inherit_abode_opt, reattune_abode_opt, protected_herb_ids.size()
	)
	var pk: Dictionary = _apply_successor_perk(s, new_p, opts, perk_extra, birth_mode, "heir")

	s.player = new_p
	if s.ticker != null:
		s.ticker.player = s.player
	s.edge = KarmicRules.successor_gets_edge()
	s.player.has_edge = s.edge
	if s.player.known_diagrams.is_empty():
		s._teach_starter_diagram()
	if s.player.tree_nodes.is_empty():
		s._choose_start("")
	s.past_ties = _build_heir_lineage_ties(s, pre_death_ties_snap, dead_id, heir_id)
	var lineage_patron_projects: Array = _inherit_lineage_great_project_patronage(s, dead_id, heir_id)
	if s.ticker != null:
		s.ticker.past_ties = s.past_ties
	_reset_successor_session(s, true, s.player.realm_index, pk.next_offer, pk.next_ctx)
	_set_start_stage_this_life(s.db, int(s.player.stage))
	s.knowledge = MapKnowledge.start(s.gd, s.db, s.player) if s.db.has_record("world", "w_meta") else null
	if s.knowledge != null:
		_seed_heir_lineage_map_knowledge(s, s.knowledge, dead_id, old_rec)
	_clear_pre_death_map(s.db)
	s.start_residence()
	_inherit_held_companions_to_heir(s, held_beast_ids, dead_colonies, held_natal_beast_id)
	_clear_last_death_hold(s)
	if s.market != null:
		s._ensure_market_and_pavilion(s.player.location_id)
	s._log("player_heir_succeeded", {"a": s.player.id, "b": dead_id})
	s._sync_and_rate()
	s._codex_note_player_variants()
	s._start_ratings()
	s.heir_baselines = s._capture_heir_baselines()
	s._bump_state_revision()
	var succ_lines: Array = [
		(
			"You continue as %s (%s), carrying on the legacy."
			% [s.player.name, s.gd.realm_label(s.player.realm_index, s.player.stage)]
		)
	]
	if bool(abode_transfer.get("inherited", false)):
		if bool(abode_transfer.get("reattuned", false)):
			succ_lines.append(
				"Re-attuned the lineage cave abode (%d linh thạch) at full grade %d."
				% [int(abode_transfer.get("fee_paid", 0)), int(abode_transfer.get("grade", 1))]
			)
		else:
			succ_lines.append(
				"Inherited the lineage cave abode at grade %d (was grade %d)."
				% [int(abode_transfer.get("grade", 1)), int(abode_transfer.get("prev_grade", 1))]
			)
	return {
		"ok": true,
		"lines": succ_lines,
		"karma_spent": int(spend.total_cost),
		"karma_left": s.karma,
		"offered_perks": (pk.offered as Array).duplicate(true),
		"abode_escrow_transfer": abode_transfer,
		"lineage_ties": s.past_ties.duplicate(true),
		"lineage_patron_projects": lineage_patron_projects,
		"newly_earned_achievements": s._check_achievements(),
	}


## Action. Advances the same world by 64 seasons (16 years) and enters as a newly born age-16 cultivator
## (Rules 4-6, AC-CK-06, 07, 11, 22). [param opts]: name, gender, origin, mode ("roll"|"custom"),
## birth_mode, lineage_kind (""|"sect"|"clan"), perk_extra (int), perk (String), thien_phu, purities, variants, start,
## optional on_mid_gap (Callable for tests).
## Returns {ok, lines, seasons_passed, news, lineage_refunded, refund_amount, karma_left, offered_perks}.
static func succeed_rebirth(s: Object, opts: Dictionary = {}) -> Dictionary:
	if s.db == null or s.player == null:
		return {"ok": false, "lines": ["No playthrough in progress."]}
	if s.playthrough_mode != KarmicRules.MODE_CONTINUE or s.playthrough_status != KarmicRules.STATUS_SUCCESSION:
		return {"ok": false, "lines": ["Rebirth is only available after death in Continue mode."]}
	var lineage_kind: String = str(opts.get("lineage_kind", opts.get("lineage", "")))
	var origin: String = str(opts.get("origin", "tan_tu"))
	var req_mode: String = str(opts.get("mode", "roll"))
	var birth_mode: String = KarmicRules.successor_birth_mode(
		s.player.birth_mode, false, "tu_dinh" if req_mode == "custom" else str(opts.get("birth_mode", "thien_dinh"))
	)
	var perk_extra: int = int(opts.get("perk_extra", 0))
	var spend: Dictionary = KarmicRules.validate_spend(
		s.gd,
		s.karma,
		false,
		0,
		lineage_kind == "sect" or lineage_kind == "clan",
		perk_extra,
		KarmicRules.unheld_perks(s.gd, []).size(),
		birth_mode
	)
	if not bool(spend.ok):
		return {
			"ok": false,
			"reason": str(spend.reason),
			"lines": ["Cannot afford rebirth options: %s." % str(spend.reason)]
		}
	s.karma = int(spend.karma_left)

	var dead_id: String = s._last_death_player_id if s._last_death_player_id != "" else s.player.id
	_ruin_escrowed_abode(s, dead_id)
	_clear_ascension_heirlooms(s.db)
	_clear_pre_death_map(s.db)
	_set_start_stage_this_life(s.db, 0)
	_settle_held_estate_standard(s, dead_id)
	_release_dead_player_companions(s, dead_id)
	_clear_last_death_hold(s)
	_mark_prior_player(s, dead_id, false)

	var seasons_n: int = KarmicRules.rebirth_seasons(s.gd, origin)
	var mid_cb: Variant = opts.get("on_mid_gap", Callable())
	var gap_news: Array = advance_world_only(s, seasons_n, mid_cb if mid_cb is Callable else Callable())

	var lineage_alive: bool = true
	if lineage_kind == "sect":
		var srec: Dictionary = s.db.get_record("sects", s._last_death_sect_id)
		lineage_alive = not srec.is_empty() and str(srec.get("status", "active")) == "active"
	elif lineage_kind == "clan":
		lineage_alive = _is_clan_lineage_alive(s)
	var lin_res: Dictionary = KarmicRules.resolve_lineage_survival(
		s.gd, s.karma, lineage_kind, lineage_alive, s._last_death_region_id
	)
	s.karma = int(lin_res.karma)
	var refunded: bool = bool(lin_res.refunded)
	if refunded:
		origin = str(lin_res.fallback_origin)
		lineage_kind = ""

	var new_name: String = str(opts.get("name", "Tái Sinh"))
	var new_gender: String = str(opts.get("gender", "male"))
	s._start_home = str(opts.get("home", ""))
	if birth_mode == "tu_dinh" or req_mode == "custom":
		s.player = CharacterFactory.custom_player(
			s.gd,
			s.rng,
			new_name,
			new_gender,
			origin,
			opts.get("thien_phu", {}),
			opts.get("purities", {}),
			opts.get("variants", [])
		)
	else:
		s.player = CharacterFactory.roll_player(s.gd, s.rng, new_name, new_gender, origin)
	if s.ticker != null:
		s.ticker.player = s.player
	s.edge = KarmicRules.successor_gets_edge()
	s.player.has_edge = s.edge
	var pk: Dictionary = _apply_successor_perk(s, s.player, opts, perk_extra, birth_mode, "rebirth")
	s._choose_start(str(opts.get("start", "")))
	s.player.id = s.db.add("people", s.player.to_dict())

	if lineage_kind == "sect" and lineage_alive:
		_place_reborn_in_sect(s, s._last_death_sect_id)
	elif lineage_kind == "clan" and lineage_alive:
		s.player.origin = "gia_toc"
		_place_reborn_in_region(s, s._last_death_region_id, true)
	elif refunded and s._last_death_region_id != "":
		_place_reborn_in_region(s, s._last_death_region_id, false)
	else:
		s._place_player()
	s._teach_starter_diagram()
	if s.market != null:
		s._ensure_market_and_pavilion(s.player.location_id)
	s.knowledge = MapKnowledge.start(s.gd, s.db, s.player) if s.db.has_record("world", "w_meta") else null
	for si in KarmicRules.successor_starting_talismans(s.gd, false):
		if si.has("talisman"):
			var tal: Dictionary = s.items.talisman(str(si.talisman), int(si.qty))
			tal["owner_id"] = s.player.id
			s.db.add("items", tal)

	s.heir_baselines = {}
	_reset_successor_session(s, false, 0, pk.next_offer, pk.next_ctx)
	s._log("player_reborn", {"a": s.player.id, "place": s.player.location_id})
	s._sync_and_rate()
	s._codex_note_player_variants()
	s._start_ratings()
	s._bump_state_revision()

	var lines: Array = [
		(
			"%d seasons pass (%s). %s enters the world anew at age %d."
			% [seasons_n, s.clock_label(), s.player.name, int(s.player.age)]
		)
	]
	if refunded:
		(
			lines
			. append(
				(
					"Your old lineage fell during the passing years; %d karma was refunded and you begin as a loose cultivator in that region."
					% int(lin_res.refund_amount)
				)
			)
		)
	return {
		"ok": true,
		"lines": lines,
		"seasons_passed": seasons_n,
		"news": gap_news,
		"lineage_refunded": refunded,
		"refund_amount": int(lin_res.refund_amount),
		"karma_left": s.karma,
		"offered_perks": (pk.offered as Array).duplicate(true),
		"newly_earned_achievements": s._check_achievements(),
	}


## Settles any held Continue-mode escrow/estate/abode/companions and archives the deceased player
## for `enter_observer_mode("post_death")` without writing any new Codex, karma, or achievement records
## (ADR-0017 Decision 1.4). Returns the archived deceased player id.
static func settle_post_death_for_observer(s: Object) -> String:
	var dead_id: String = (
		s._last_death_player_id if s._last_death_player_id != "" else (s.player.id if s.player != null else "")
	)
	if s.db != null and dead_id != "":
		var needs_continue_settle: bool = (
			s.playthrough_status == KarmicRules.STATUS_SUCCESSION
			or s._last_death_estate_held
			or not get_abode_escrow(s).is_empty()
			or not get_ascension_heirlooms(s).is_empty()
		)
		if needs_continue_settle:
			_ruin_escrowed_abode(s, dead_id)
			_clear_ascension_heirlooms(s.db)
			_clear_pre_death_map(s.db)
			_settle_held_estate_standard(s, dead_id)
			_release_dead_player_companions(s, dead_id)
			s.sync_player(false)
		else:
			_clear_pre_death_map(s.db)
		_mark_prior_player(s, dead_id, false, false)
	_clear_last_death_hold(s)
	return dead_id


## Action. Ends a Continue-mode playthrough from the succession screen (Rule 3).
## Returns {ok, lines, status}; a frontend calls it through run() (ADR-0006).
static func end_playthrough(s: Object) -> Dictionary:
	if s.playthrough_status != KarmicRules.STATUS_SUCCESSION:
		return {"ok": false, "lines": ["No succession is waiting to end."]}
	var dead_id: String = (
		s._last_death_player_id if s._last_death_player_id != "" else (s.player.id if s.player != null else "")
	)
	if s.db != null and dead_id != "":
		_ruin_escrowed_abode(s, dead_id)
		_clear_ascension_heirlooms(s.db)
		_clear_pre_death_map(s.db)
		_settle_held_estate_standard(s, dead_id)
		_release_dead_player_companions(s, dead_id)
		s.sync_player()
	_clear_last_death_hold(s)
	s.playthrough_status = KarmicRules.STATUS_ENDED
	s._bump_state_revision()
	return {"ok": true, "lines": ["This playthrough has ended."], "status": s.playthrough_status}


static func _snapshot_pre_death_ties(s: Object) -> void:
	s.past_ties = []
	s._last_death_disciples = []
	if s.db == null or s.player == null:
		return
	var seen_pt := {}
	var seen_disc := {}
	for rec in s.db.ties_of(s.player.id):
		var other: String = str(rec.b) if str(rec.a) == s.player.id else str(rec.a)
		var orec: Dictionary = s.db.get_record("people", other)
		if orec.is_empty() or not bool(orec.get("alive", false)) or bool(orec.get("is_beast", false)):
			continue
		var kinds: Array = []
		var pin: Dictionary = rec.get("pin", {})
		for pk in pin.keys():
			if str(pk) == "su_do":
				if str(pin.su_do) == s.player.id:
					kinds.append("disciple")
					if not seen_disc.has(other):
						seen_disc[other] = true
						s._last_death_disciples.append(other)
				else:
					kinds.append("master")
			else:
				kinds.append(str(pk))
		if not Dictionary(rec.get("feud", {})).is_empty():
			kinds.append("feud")
		var soft: Dictionary = rec.get("soft", {})
		if not soft.is_empty() and str(soft.get("kind", "")) != "":
			kinds.append(str(soft.kind))
		if not Dictionary(rec.get("debt", {})).is_empty():
			kinds.append("debt")
		if not seen_pt.has(other):
			seen_pt[other] = true
			s.past_ties.append({"id": other, "name": str(orec.get("name", other)), "kinds": kinds})
	for p in s.db.living():
		if str(p.get("master_id", "")) == s.player.id and not bool(p.get("is_beast", false)):
			var did: String = str(p.id)
			if not seen_disc.has(did):
				seen_disc[did] = true
				s._last_death_disciples.append(did)
			if not seen_pt.has(did):
				seen_pt[did] = true
				s.past_ties.append({"id": did, "name": str(p.get("name", did)), "kinds": ["disciple"]})
	for cid in s.db.children_of(s.player.id):
		var cs: String = str(cid)
		var crec: Dictionary = s.db.get_record("people", cs)
		if not crec.is_empty() and bool(crec.get("alive", false)) and not seen_pt.has(cs):
			seen_pt[cs] = true
			s.past_ties.append({"id": cs, "name": str(crec.get("name", cs)), "kinds": ["child"]})


static func _resolve_player_estate_heir(s: Object, p_rec: Dictionary, killer_id: String) -> String:
	if killer_id != "":
		return killer_id
	var h: String = Inheritance.heir_of(s.db, s.gd, p_rec)
	if h != "":
		return h
	var living_kids: Array = []
	for cid in s.db.children_of(s.player.id):
		var crec: Dictionary = s.db.get_record("people", str(cid))
		if not crec.is_empty() and bool(crec.get("alive", false)):
			living_kids.append(crec)
	if not living_kids.is_empty():
		living_kids.sort_custom(func(a, b): return int(a.get("realm_index", 0)) > int(b.get("realm_index", 0)))
		return str(living_kids[0].id)
	return ""


static func _settle_player_purse(s: Object, estate_heir: String) -> void:
	var amt: int = maxi(0, s.player.linh_thach)
	if amt <= 0:
		return
	var has_econ: bool = s.db.count(WorldEconomy.TABLE) > 0
	if has_econ and not s.db.has_record(MoneyLedger.TABLE, MoneyLedger.BOOKS):
		MoneyLedger.new(s.db, s.player).open_season()
	if (
		estate_heir != ""
		and s.db.has_record("people", estate_heir)
		and bool(s.db.get_record("people", estate_heir).get("alive", false))
	):
		if has_econ:
			MoneyLedger.player_pay(s.db, s.player, "npc:%s" % estate_heir, amt, "inheritance")
		else:
			s.db.sync_purse(estate_heir)
			var hr: Dictionary = s.db.get_record("people", estate_heir)
			hr["linh_thach"] = int(hr.get("linh_thach", 0)) + amt
			s.db.put("people", hr)
			s.player.linh_thach = 0
		return
	if s.player.sect_id != "" and s.db.has_record("sects", s.player.sect_id):
		if has_econ:
			MoneyLedger.player_pay(s.db, s.player, "sect:%s" % s.player.sect_id, amt, "inheritance")
		else:
			var sr: Dictionary = s.db.get_record("sects", s.player.sect_id)
			sr["treasury"] = int(sr.get("treasury", 0)) + amt
			s.player.linh_thach = 0
		return
	if has_econ:
		var burned: int = int(
			roundf(float(amt) * float(s.gd.file(WorldEconomy.FILE).get("money", {}).get("lost_frac", 0.5)))
		)
		if burned > 0:
			MoneyLedger.player_pay(s.db, s.player, "", burned, "heirless")
		var left_amt: int = maxi(0, s.player.linh_thach)
		var ms: String = MoneyLedger.market_sect_of(s.db, s.player.location_id)
		if left_amt > 0:
			MoneyLedger.player_pay(s.db, s.player, ("stash:%s" % ms) if ms != "" else "", left_amt, "heirless")
	else:
		s.player.linh_thach = 0


## Transfers an NPC heir's WorldDB linh thạch balance out of the world money supply M into the promoted
## player's whole-stone purse through [MoneyLedger], routing any sub-stone fractional dust to the local
## market commons pool (or burning it when no market exists) so Formula H conservation (`gap == 0`) holds
## when `is_player` flips to `true`.
static func _promote_heir_purse(
	s: Object,
	new_p: Character,
	heir_id: String,
	cause_transfer: String = "succession",
	cause_round: String = "succession_rounding"
) -> void:
	if s == null or s.db == null or new_p == null or heir_id == "":
		return
	if s.db.count(WorldEconomy.TABLE) <= 0:
		s.db.sync_purse(heir_id)
		var hrec: Dictionary = s.db.get_record("people", heir_id)
		if not hrec.is_empty():
			new_p.linh_thach = int(floor(maxf(0.0, float(hrec.get("linh_thach", 0.0)))))
			hrec["linh_thach"] = 0.0
			s.db.put("people", hrec)
		return
	s.db.sync_purse(heir_id)
	new_p.linh_thach = 0
	var ledger := MoneyLedger.new(s.db, new_p)
	var npc_holder: String = "npc:%s" % heir_id
	var npc_bal: float = ledger.balance(npc_holder)
	if not is_finite(npc_bal) or npc_bal <= 0.0:
		return
	ledger.transfer(npc_holder, MoneyLedger.PLAYER, npc_bal, cause_transfer)
	var frac_rem: float = ledger.balance(npc_holder)
	if is_finite(frac_rem) and frac_rem > 0.0:
		var ms: String = MoneyLedger.market_sect_of(s.db, new_p.location_id)
		if ms != "":
			ledger.transfer(npc_holder, "pool:%s" % ms, frac_rem, cause_round)
		var still_rem: float = ledger.balance(npc_holder)
		if is_finite(still_rem) and still_rem > 0.0:
			ledger.burn(npc_holder, still_rem, cause_round)


static func _snapshot_and_clear_natal_beast(s: Object, owner_id: String) -> String:
	var natal_id: String = ""
	if s.db == null or owner_id == "":
		return ""
	for bid in _collect_owned_beast_ids(s, owner_id, true):
		var rec: Dictionary = s.db.get_record("people", str(bid))
		if bool(rec.get("is_natal", false)):
			if natal_id == "":
				natal_id = str(bid)
			s.db.sync_purse(str(bid))
			rec["is_natal"] = false
			s.db.put("people", rec)
	return natal_id


static func _collect_owned_beast_ids(s: Object, owner_id: String, living_only: bool) -> Array:
	var out: Array = []
	var seen: Dictionary = {}
	if s.db == null or owner_id == "":
		return out
	var cand_ids: Array = []
	if s.player != null and s.player.id == owner_id:
		cand_ids.append_array(s.player.beasts)
	cand_ids.append_array(Array(s.db.get_record("people", owner_id).get("beasts", [])))
	for p in s.db.living():
		if bool(p.get("is_beast", false)) and str(p.get("owner_id", "")) == owner_id:
			cand_ids.append(p.get("id", ""))
	for raw_id in cand_ids:
		var bid: String = str(raw_id)
		if bid == "" or seen.has(bid):
			continue
		seen[bid] = true
		if living_only:
			var rec: Dictionary = s.db.get_record("people", bid)
			if (
				rec.is_empty()
				or not bool(rec.get("is_beast", false))
				or not bool(rec.get("alive", false))
				or str(rec.get("owner_id", "")) != owner_id
			):
				continue
		out.append(bid)
	return out


static func _release_dead_player_companions(s: Object, dead_id: String) -> void:
	if s.db == null or dead_id == "":
		return
	for bid in _collect_owned_beast_ids(s, dead_id, false):
		var rec: Dictionary = s.db.get_record("people", str(bid))
		if rec.is_empty() or not bool(rec.get("is_beast", false)):
			continue
		var alive: bool = bool(rec.get("alive", false))
		var owns: bool = str(rec.get("owner_id", "")) == dead_id
		if (alive and owns) or (not alive and (owns or bool(rec.get("is_natal", false)))):
			s.db.sync_purse(str(bid))
			rec["owner_id"] = ""
			rec["is_natal"] = false
			if alive:
				rec["bond_years"] = 0.0
			s.db.put("people", rec)
	if s.player != null and s.player.id == dead_id:
		s.player.beasts = []
		s.player.insect_colonies = []
	var dead_rec: Dictionary = s.db.get_record("people", dead_id)
	if not dead_rec.is_empty():
		s.db.sync_purse(dead_id)
		dead_rec["beasts"] = []
		dead_rec["insect_colonies"] = []
		s.db.put("people", dead_rec)


static func _settle_held_estate_standard(s: Object, dead_id: String) -> void:
	if not s._last_death_estate_held or s.db == null or dead_id == "":
		return
	var dead_rec: Dictionary = s.db.get_record("people", dead_id)
	var estate_heir: String = s._last_death_default_heir
	if estate_heir != "":
		var hr: Dictionary = s.db.get_record("people", estate_heir)
		if hr.is_empty() or not bool(hr.get("alive", false)):
			estate_heir = ""
	if estate_heir == "" and not dead_rec.is_empty():
		estate_heir = _resolve_player_estate_heir(s, dead_rec, s._last_death_killer)
	if s.player != null and s.player.id == dead_id:
		_settle_player_purse(s, estate_heir)
		s.db.items_on_death(
			dead_id, str(dead_rec.get("location_id", s.player.location_id)), s._last_death_killer, estate_heir
		)
		s.player.equipped = []
		s.player.equip_slots = {}
	s._last_death_estate_held = false


## Read-only preview of heir estate transfer under Formula D, comparing default 3-heirloom
## Pure read-only preview of a Continue-mode heir estate plan (Codex GP19, #19, WA-P2-08).
## Validates [param heir_id] against eligible living heir candidates, computes protected escrowed
## planted herbs FIRST (honoring `opts.inherit_abode_escrow`), reports them separately, and shares
## ONE pure [_plan_continue_heir_estate] with [method succeed_heir] with ZERO mutations.
static func preview_heir_estate(
	s: Object, heir_id: String, priority_item_ids: Array = [], opts: Dictionary = {}
) -> Dictionary:
	if s == null or s.db == null or heir_id == "":
		return {"ok": false, "reason": "invalid_args"}
	var dead_id: String = (
		s._last_death_player_id
		if s._last_death_player_id != ""
		else (s.player.id if s.player != null else "")
	)
	if dead_id == "":
		return {"ok": false, "reason": "no_predecessor"}
	var heir_rec: Dictionary = s.db.peek_record("people", heir_id)
	if heir_rec.is_empty() or not bool(heir_rec.get("alive", false)):
		return {"ok": false, "reason": "ineligible_heir"}
	var found_cand: bool = false
	for cand in KarmicRules.heir_candidates(
		s.gd, s.db, dead_id, s._last_death_killer, s.karma, s._last_death_disciples
	):
		if str(cand.get("id", "")) == heir_id:
			found_cand = true
			break
	if not found_cand:
		return {"ok": false, "reason": "ineligible_heir"}
	var plan: Dictionary = _plan_continue_heir_estate(s, dead_id, heir_id, priority_item_ids, opts)
	var abode_esc: Dictionary = get_abode_escrow(s)
	var heir_own_lt: int = maxi(
		0,
		int(floor(s.db.peek_purse(heir_id)))
		if s.db.count(WorldEconomy.TABLE) > 0
		else int(heir_rec.get("linh_thach", 0))
	)
	var inherited_lt: int = int(plan.heir_purse) if bool(s._last_death_estate_held) else 0
	var heir_total_lt: int = heir_own_lt + inherited_lt
	var reattune_fee_lt: int = 0
	var reattune_affordable: bool = false
	if not abode_esc.is_empty():
		var heir_char := Character.from_dict(heir_rec.duplicate(true))
		var heir_tho: float = heir_char.linh_can.purity("tho") if heir_char.linh_can != null else 0.0
		var heir_realm: int = int(heir_rec.get("realm_index", 0))
		var prev_grade: int = clampi(int(abode_esc.get("grade", 1)), 1, 5)
		var forms_snap: Dictionary = (
			Dictionary(abode_esc.get("formations", {}))
			if abode_esc.get("formations", null) is Dictionary
			else {}
		)
		reattune_fee_lt = abode_reattune_fee(s.gd, prev_grade, heir_realm, heir_tho, forms_snap)
		reattune_affordable = heir_total_lt >= reattune_fee_lt
		abode_esc["reattune_fee_lt"] = reattune_fee_lt
		abode_esc["reattune_affordable"] = reattune_affordable
		abode_esc["heir_total_lt"] = heir_total_lt
	return {
		"ok": true,
		"dead_id": dead_id,
		"heir_id": heir_id,
		"heirloom_cap": int(plan.heirloom_max),
		"misc_cap": int(plan.misc_cap),
		"purse_inherited": int(plan.heir_purse),
		"heir_own_lt": heir_own_lt,
		"heir_total_lt": heir_total_lt,
		"reattune_fee_lt": reattune_fee_lt,
		"reattune_affordable": reattune_affordable,
		"default_heirlooms": (plan.default_heirlooms as Array).duplicate(true),
		"default_heirloom_ids": (plan.default_heirloom_ids as Array).duplicate(true),
		"selected_heirlooms": (plan.selected_heirlooms as Array).duplicate(true),
		"selected_heirloom_ids": (plan.selected_heirloom_ids as Array).duplicate(true),
		"displaced_heirlooms": (plan.displaced_heirlooms as Array).duplicate(true),
		"displaced_heirloom_ids": (plan.displaced_heirloom_ids as Array).duplicate(true),
		"promoted_heirloom_ids": (plan.promoted_heirloom_ids as Array).duplicate(true),
		"eligible_heirloom_pool": (plan.eligible_pool as Array).duplicate(true),
		"misc_items": (plan.selected_misc as Array).duplicate(true),
		"misc_item_ids": (plan.selected_misc_ids as Array).duplicate(true),
		"rejected_priorities": (plan.rejected_priorities as Array).duplicate(true),
		"ascension_heirloom_ids": (plan.ascension_ids as Array).duplicate(true),
		"protected_planted_herbs": (plan.protected_planted_herbs as Array).duplicate(true),
		"protected_planted_herb_ids": (plan.protected_planted_herb_ids as Array).duplicate(true),
		"inherit_abode_escrow": bool(plan.inherit_abode_escrow),
		"abode_escrow": abode_esc,
	}


static func _plan_continue_heir_estate(
	s: Object, dead_id: String, heir_id: String, priority_item_ids: Array = [], opts_or_skip: Dictionary = {}
) -> Dictionary:
	var inherit_abode_opt: bool = true
	var skip_item_ids: Dictionary = {}
	if opts_or_skip.has("inherit_abode_escrow") or opts_or_skip.has("skip_item_ids"):
		inherit_abode_opt = bool(opts_or_skip.get("inherit_abode_escrow", true))
		var raw_skip: Variant = opts_or_skip.get("skip_item_ids", {})
		if raw_skip is Dictionary:
			skip_item_ids = (raw_skip as Dictionary).duplicate()
	else:
		skip_item_ids = opts_or_skip.duplicate()
	var abode_escrow_snap: Dictionary = get_abode_escrow(s)
	var planned_planted: Array = _plan_escrowed_planted_herbs(
		s, dead_id, heir_id, abode_escrow_snap, inherit_abode_opt
	)
	var protected_planted_ids: Array = []
	var protected_planted_set: Dictionary = {}
	for pe in planned_planted:
		var peid: String = str((pe as Dictionary).get("id", ""))
		if peid != "":
			protected_planted_ids.append(peid)
			protected_planted_set[peid] = true
			skip_item_ids[peid] = true

	var dead_rec: Dictionary = s.db.peek_record("people", dead_id)
	var heir_rec: Dictionary = s.db.peek_record("people", heir_id)
	var meta_cfg: Dictionary = KarmicRules.config(s.gd)
	var tax_rate: float = clampf(float(meta_cfg.get("estate_tax_rate", 0.50)), 0.0, 1.0)
	var cap_arr: Array = Array(meta_cfg.get("heir_purse_cap_by_realm", [200, 1200, 10000, 80000, 300000]))
	var heirloom_max: int = maxi(0, int(meta_cfg.get("heir_heirloom_max", 3)))
	var misc_cap: int = maxi(0, int(meta_cfg.get("heir_misc_item_cap", 5)))
	var r_heir: int = int(heir_rec.get("realm_index", 0))
	var heir_cap: int = int(cap_arr[clampi(r_heir, 0, maxi(0, cap_arr.size() - 1))]) if not cap_arr.is_empty() else 0

	var purse_dead: int = (
		maxi(0, s.player.linh_thach)
		if (s.player != null and s.player.id == dead_id)
		else maxi(0, int(dead_rec.get("linh_thach", 0)))
	)
	var heir_purse: int = (
		clampi(mini(int(floor(float(purse_dead) * (1.0 - tax_rate))), heir_cap), 0, purse_dead)
		if purse_dead > 0
		else 0
	)

	var dead_equipped: Array = (
		s.player.equipped.duplicate()
		if (s.player != null and s.player.id == dead_id)
		else Array(dead_rec.get("equipped", [])).duplicate()
	)
	var bt_herbs: Array = Market.breakthrough_main_herbs(s.gd) if s.gd != null else []

	var asc_ids_arr: Array = get_ascension_heirlooms(s)
	var asc_set: Dictionary = {}
	for raw_aid in asc_ids_arr:
		var aids: String = str(raw_aid).strip_edges()
		if aids != "":
			asc_set[aids] = true

	var raw_pool: Array = []
	var seen_pool: Dictionary = {}
	for it in s.db.items_of(dead_id):
		var iid: String = str(it.get("id", ""))
		if iid == "" or skip_item_ids.has(iid) or seen_pool.has(iid):
			continue
		seen_pool[iid] = true
		raw_pool.append(it)
	for raw_aid in asc_ids_arr:
		var aid: String = str(raw_aid).strip_edges()
		if aid == "" or skip_item_ids.has(aid) or seen_pool.has(aid):
			continue
		var ait: Dictionary = s.db.peek_record("items", aid)
		if not ait.is_empty():
			seen_pool[aid] = true
			raw_pool.append(ait)

	var heirloom_cands: Array = []
	var misc_cands: Array = []
	var eligible_by_id: Dictionary = {}
	var excluded_reasons: Dictionary = {}
	for it in raw_pool:
		var iid: String = str(it.get("id", ""))
		var kind: String = str(it.get("kind", ""))
		if bool(it.get("bound", false)):
			excluded_reasons[iid] = "bound"
			continue
		if _is_breakthrough_pill(s, it) or _is_breakthrough_talisman(s, it):
			excluded_reasons[iid] = "breakthrough_item"
			continue
		if kind == "herb" and bt_herbs.has(str(it.get("template", ""))):
			excluded_reasons[iid] = "breakthrough_item"
			continue
		if kind == "herb" and int(it.get("plot", -1)) >= 0:
			excluded_reasons[iid] = "planted_herb_overflow"
			continue
		if kind in ["cong_phap", "manual"] and int(it.get("tier", 0)) > r_heir + 1:
			excluded_reasons[iid] = "tier_above_heir"
			continue
		var is_eq: bool = dead_equipped.has(iid)
		var is_named: bool = (
			kind == "artifact" and (str(it.get("named", it.get("named_id", ""))) != "" or bool(it.get("unique", false)))
		)
		var is_pb: bool = (
			kind == "phu_bao" or bool(it.get("is_phu_bao", false)) or Array(it.get("tags", [])).has("phu_bao")
		)
		var is_asc: bool = asc_set.has(iid) or bool(it.get("ascension_heirloom", false))
		var entry := {
			"id": iid,
			"name": str(it.get("name", iid)),
			"kind": kind,
			"is_named": is_named,
			"is_pb": is_pb,
			"is_eq": is_eq,
			"is_ascension": is_asc,
			"tier": int(it.get("tier", 0)),
			"rarity": ItemRarity.of(s.gd, it),
			"value": s.items.value_of(it) if s.items != null else int(it.get("value", 0)),
		}
		eligible_by_id[iid] = entry
		(heirloom_cands if (is_eq or is_named or is_pb or is_asc) else misc_cands).append(entry)

	heirloom_cands.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			if bool(a.is_ascension) != bool(b.is_ascension):
				return bool(a.is_ascension)
			if bool(a.is_named) != bool(b.is_named):
				return bool(a.is_named)
			if bool(a.is_pb) != bool(b.is_pb):
				return bool(a.is_pb)
			if bool(a.is_eq) != bool(b.is_eq):
				return bool(a.is_eq)
			if int(a.tier) != int(b.tier):
				return int(a.tier) > int(b.tier)
			if int(a.rarity) != int(b.rarity):
				return int(a.rarity) > int(b.rarity)
			return str(a.id) < str(b.id)
	)
	var default_heirlooms: Array = heirloom_cands.slice(0, mini(heirloom_max, heirloom_cands.size()))
	var default_ids: Array = []
	var default_id_set: Dictionary = {}
	for de in default_heirlooms:
		var did: String = str(de.id)
		default_ids.append(did)
		default_id_set[did] = true

	var selected_heirlooms: Array = []
	var selected_id_set: Dictionary = {}
	var rejected_priorities: Array = []
	var seen_req: Dictionary = {}
	for raw_pid in priority_item_ids:
		var pid: String = str(raw_pid).strip_edges()
		if pid == "" or seen_req.has(pid):
			continue
		seen_req[pid] = true
		if protected_planted_set.has(pid):
			rejected_priorities.append({"id": pid, "reason": "escrowed_planted_herb"})
			continue
		if excluded_reasons.has(pid):
			rejected_priorities.append({"id": pid, "reason": str(excluded_reasons[pid])})
			continue
		if not eligible_by_id.has(pid):
			var raw_it: Dictionary = s.db.peek_record("items", pid)
			var rsn: String = "bound" if (not raw_it.is_empty() and bool(raw_it.get("bound", false))) else "not_owned"
			rejected_priorities.append({"id": pid, "reason": rsn})
			continue
		if selected_heirlooms.size() >= heirloom_max:
			rejected_priorities.append({"id": pid, "reason": "cap_reached"})
			continue
		selected_heirlooms.append(eligible_by_id[pid])
		selected_id_set[pid] = true

	for cand in heirloom_cands:
		if selected_heirlooms.size() >= heirloom_max:
			break
		var cid: String = str(cand.id)
		if not selected_id_set.has(cid):
			selected_heirlooms.append(cand)
			selected_id_set[cid] = true

	var selected_ids: Array = []
	var promoted_ids: Array = []
	for se in selected_heirlooms:
		var sid: String = str(se.id)
		selected_ids.append(sid)
		if not default_id_set.has(sid):
			promoted_ids.append(sid)

	var displaced_heirlooms: Array = []
	var displaced_ids: Array = []
	for de in default_heirlooms:
		var did: String = str(de.id)
		if not selected_id_set.has(did):
			displaced_heirlooms.append(de)
			displaced_ids.append(did)

	var filtered_misc: Array = []
	for me in misc_cands:
		if not selected_id_set.has(str(me.id)):
			filtered_misc.append(me)
	filtered_misc.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			if int(a.rarity) != int(b.rarity):
				return int(a.rarity) > int(b.rarity)
			if int(a.value) != int(b.value):
				return int(a.value) > int(b.value)
			return str(a.id) < str(b.id)
	)
	var selected_misc: Array = filtered_misc.slice(0, mini(misc_cap, filtered_misc.size()))
	var selected_misc_ids: Array = []
	for sm in selected_misc:
		selected_misc_ids.append(str(sm.id))

	var eligible_pool: Array = []
	for hc in heirloom_cands:
		eligible_pool.append(hc)
	for mc in filtered_misc:
		eligible_pool.append(mc)

	return {
		"heirloom_max": heirloom_max,
		"misc_cap": misc_cap,
		"purse_dead": purse_dead,
		"heir_purse": heir_purse,
		"default_heirlooms": default_heirlooms,
		"default_heirloom_ids": default_ids,
		"selected_heirlooms": selected_heirlooms,
		"selected_heirloom_ids": selected_ids,
		"displaced_heirlooms": displaced_heirlooms,
		"displaced_heirloom_ids": displaced_ids,
		"promoted_heirloom_ids": promoted_ids,
		"selected_misc": selected_misc,
		"selected_misc_ids": selected_misc_ids,
		"rejected_priorities": rejected_priorities,
		"eligible_pool": eligible_pool,
		"ascension_ids": asc_ids_arr,
		"protected_planted_herbs": planned_planted,
		"protected_planted_herb_ids": protected_planted_ids,
		"inherit_abode_escrow": inherit_abode_opt,
	}


## Settles a dead Continue-mode predecessor's purse and heirlooms onto [param heir_id] under Formula D.
## Optional [param priority_item_ids] protects defining build enablers inside the existing 3-heirloom cap (Codex GP19).
## Accepts optional pre-computed [param precomputed_plan] from [_plan_continue_heir_estate] so preview and commit match 1:1.
static func settle_continue_heir_estate(
	s: Object,
	dead_id: String,
	heir_id: String,
	priority_item_ids: Array = [],
	skip_item_ids: Dictionary = {},
	precomputed_plan: Dictionary = {}
) -> void:
	if s.db == null or dead_id == "" or heir_id == "":
		return
	var dead_rec: Dictionary = s.db.get_record("people", dead_id)
	var heir_rec: Dictionary = s.db.get_record("people", heir_id)
	if heir_rec.is_empty() or not bool(heir_rec.get("alive", false)):
		_settle_held_estate_standard(s, dead_id)
		return
	var plan: Dictionary = (
		precomputed_plan
		if not precomputed_plan.is_empty()
		else _plan_continue_heir_estate(s, dead_id, heir_id, priority_item_ids, {"skip_item_ids": skip_item_ids})
	)
	var purse_dead: int = int(plan.purse_dead)
	if purse_dead > 0:
		var heir_purse: int = int(plan.heir_purse)
		if heir_purse > 0:
			if s.db.count(WorldEconomy.TABLE) > 0:
				MoneyLedger.player_pay(s.db, s.player, "npc:%s" % heir_id, heir_purse, "inheritance")
			else:
				s.db.sync_purse(heir_id)
				heir_rec = s.db.get_record("people", heir_id)
				heir_rec["linh_thach"] = int(heir_rec.get("linh_thach", 0)) + heir_purse
				s.db.put("people", heir_rec)
				if s.player != null and s.player.id == dead_id:
					s.player.linh_thach = maxi(0, s.player.linh_thach - heir_purse)
		if s.player != null and s.player.id == dead_id and s.player.linh_thach > 0:
			_settle_player_purse(s, "")

	for iid in plan.selected_heirloom_ids as Array:
		s.db.give_item(str(iid), heir_id)
	for iid in plan.selected_misc_ids as Array:
		s.db.give_item(str(iid), heir_id)

	_clear_ascension_heirlooms(s.db)
	s.db.items_on_death(
		dead_id, str(dead_rec.get("location_id", s.player.location_id if s.player != null else "")), "", ""
	)
	if s.player != null and s.player.id == dead_id:
		s.player.equipped = []
		s.player.equip_slots = {}


static func _is_breakthrough_pill(s: Object, it: Dictionary) -> bool:
	if str(it.get("kind", "")) != "pill":
		return false
	if str(Dictionary(it.get("effect", {})).get("type", "")) == "breakthrough":
		return true
	var tpl: String = str(it.get("template", ""))
	return (
		tpl != ""
		and s.gd != null
		and str(Dictionary(s.gd.recipe(tpl).get("effect", {})).get("type", "")) == "breakthrough"
	)


static func _is_breakthrough_talisman(s: Object, it: Dictionary) -> bool:
	if str(it.get("kind", "")) != "talisman" or s.gd == null:
		return false
	var tpl: String = str(it.get("template", ""))
	return tpl != "" and str(Talismans.def_of(s.gd, tpl).get("use", "")) == "breakthrough"


static func _inherit_held_companions_to_heir(
	s: Object, held_beast_ids: Array, dead_colonies: Array, held_natal_beast_id: String
) -> void:
	if s.db == null or s.player == null or s.beasts == null:
		return
	var max_inherit_realm: int = mini(maxi(0, s.gd.realms().size() - 1), s.player.realm_index + 1)
	var clean_existing: Array = []
	for raw_id in s.player.beasts:
		var bid: String = str(raw_id)
		var rec: Dictionary = s.db.get_record("people", bid)
		if (
			not rec.is_empty()
			and bool(rec.get("alive", false))
			and str(rec.get("owner_id", "")) == s.player.id
			and not clean_existing.has(bid)
		):
			clean_existing.append(bid)
	s.player.beasts = clean_existing

	var free_beast_slots: int = maxi(
		0, s.beasts.beast_slots_total(s.player, s.sheet(), s.tree) - s.player.beasts.size()
	)
	var heir_loy: int = int(s.gd.file("creatures_linh_thu").get("loyalty", {}).get("heir_start", 60))
	var eligible_beasts: Array = []
	var release_beasts: Array = []
	for raw_bid in held_beast_ids:
		var rec: Dictionary = s.db.get_record("people", str(raw_bid))
		if rec.is_empty() or not bool(rec.get("alive", false)) or not bool(rec.get("is_beast", false)):
			continue
		(eligible_beasts if int(rec.get("realm_index", 0)) <= max_inherit_realm else release_beasts).append(rec)

	eligible_beasts.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			var na: bool = held_natal_beast_id != "" and str(a.get("id", "")) == held_natal_beast_id
			var nb: bool = held_natal_beast_id != "" and str(b.get("id", "")) == held_natal_beast_id
			if na != nb:
				return na
			if int(a.get("realm_index", 0)) != int(b.get("realm_index", 0)):
				return int(a.get("realm_index", 0)) > int(b.get("realm_index", 0))
			if int(a.get("stage", 0)) != int(b.get("stage", 0)):
				return int(a.get("stage", 0)) > int(b.get("stage", 0))
			var ba: float = float(a.get("bond_years", 0.0))
			var bb: float = float(b.get("bond_years", 0.0))
			return ba > bb if not is_equal_approx(ba, bb) else str(a.get("id", "")) < str(b.get("id", ""))
	)

	var take_n: int = mini(free_beast_slots, eligible_beasts.size())
	for i in eligible_beasts.size():
		var rec: Dictionary = eligible_beasts[i]
		var bid: String = str(rec.get("id", ""))
		if i < take_n:
			s.db.sync_purse(bid)
			rec["owner_id"] = s.player.id
			rec["is_natal"] = false
			rec["bond_years"] = 0.0
			rec["loyalty"] = heir_loy
			rec["active_in_combat"] = true
			rec["location_id"] = s.player.location_id
			s.db.put("people", rec)
			if not s.player.beasts.has(bid):
				s.player.beasts.append(bid)
		else:
			release_beasts.append(rec)
	for rec in release_beasts:
		var bid: String = str(rec.get("id", ""))
		s.db.sync_purse(bid)
		rec["owner_id"] = ""
		rec["is_natal"] = false
		rec["bond_years"] = 0.0
		s.db.put("people", rec)

	if s.colonies != null and not dead_colonies.is_empty():
		var col_cap: int = s.colonies.colony_slots_total(s.player)
		var owned_species: Dictionary = {}
		var owned_ids: Dictionary = {}
		for raw_existing in s.player.insect_colonies:
			if raw_existing is Dictionary:
				owned_species[str((raw_existing as Dictionary).get("species_id", ""))] = true
				owned_ids[str((raw_existing as Dictionary).get("id", ""))] = true
		var eligible_cols: Array = []
		var heirloom_cols: Array = []
		for raw_col in dead_colonies:
			if not (raw_col is Dictionary):
				continue
			var cd: Dictionary = Character.normalize_insect_colony(raw_col as Dictionary)
			var sp_id: String = str(cd.get("species_id", ""))
			if sp_id == "" or owned_species.has(sp_id):
				continue
			(eligible_cols if int(cd.get("tier", 0)) <= max_inherit_realm else heirloom_cols).append(cd)
		_inherit_colony_batch(s, eligible_cols, col_cap, owned_species, owned_ids, false)
		_inherit_colony_batch(s, heirloom_cols, col_cap, owned_species, owned_ids, true)
	BeastKeeper.enforce_combined_roster_guard(s.player, s.gd, s.db)


static func _inherit_colony_batch(
	s: Object, batch: Array, col_cap: int, owned_species: Dictionary, owned_ids: Dictionary, heirloom_locked: bool
) -> void:
	for cd in batch:
		if s.player.insect_colonies.size() >= col_cap:
			break
		var sp_id: String = str(cd.get("species_id", ""))
		if owned_species.has(sp_id):
			continue
		var cid: String = str(cd.get("id", ""))
		if cid == "" or owned_ids.has(cid):
			var suffix: int = 2
			var base_cid: String = cid if cid != "" else ("col_%s" % sp_id)
			while owned_ids.has("%s_h%d" % [base_cid, suffix]):
				suffix += 1
			cid = "%s_h%d" % [base_cid, suffix]
			cd["id"] = cid
		cd["mode"] = "dormant" if heirloom_locked else "maintain"
		cd["heirloom_locked"] = heirloom_locked
		cd["dormant_seasons"] = 0
		cd["prepaid_feed_lt"] = 0
		cd["deploy_count"] = (
			0
			if heirloom_locked
			else clampi(int(cd.get("deploy_count", cd.get("count", 1))), 0, maxi(1, int(cd.get("count", 1))))
		)
		s.player.insect_colonies.append(cd)
		owned_species[sp_id] = true
		owned_ids[cid] = true


static func _record_prior_player(s: Object, pid: String) -> void:
	if pid == "" or s.db == null:
		return
	if s.ticker != null:
		s.ticker.protected_person_ids[pid] = true
	var w_meta: Dictionary = s.db.get_record("world", "w_meta")
	if not w_meta.is_empty():
		var ids: Array = w_meta["prior_player_ids"] as Array if w_meta.get("prior_player_ids", null) is Array else []
		if not ids.has(pid):
			ids.append(pid)
			w_meta["prior_player_ids"] = ids


## Advances the world clock by [param seasons_n] seasons without an active player (used during rebirth gaps).
static func advance_world_only(s: Object, seasons_n: int, on_mid_gap: Callable = Callable()) -> Array:
	var spy: int = maxi(1, int(s.gd.cultivation_rules().seasons_per_year))
	var news: Array = []
	var mid: int = int(seasons_n / 2)
	if s.ticker != null:
		s.ticker.past_ties = s.past_ties
	for i in maxi(0, seasons_n):
		s.season += 1
		if s.season >= spy:
			s.season = 0
			s.year += 1
		news.append_array(s.ticker.tick(s.rng, s.year, s.season))
		if i == mid and on_mid_gap.is_valid():
			on_mid_gap.call()
	return news


static func _is_clan_lineage_alive(s: Object) -> bool:
	if s._last_death_region_id == "" or s.db == null or not s.db.has_record("regions", s._last_death_region_id):
		return false
	for p in s.db.living():
		if bool(p.get("is_beast", false)) or bool(p.get("is_player", false)):
			continue
		if (
			str(s.db.get_record("places", str(p.get("location_id", ""))).get("region_id", ""))
			== s._last_death_region_id
		):
			if (
				s._last_death_surname == ""
				or Families.surname_of(s.gd, str(p.get("name", ""))) == s._last_death_surname
			):
				return true
	return false


static func _place_reborn_in_sect(s: Object, sect_id: String) -> void:
	var srec: Dictionary = s.db.get_record("sects", sect_id)
	var hq: Dictionary = s.db.get_record("places", str(srec.get("hq_place_id", ""))) if not srec.is_empty() else {}
	if hq.is_empty():
		s._place_player()
		return
	s.player.origin = "tong_mon"
	s.player.sect_id = str(srec.id)
	s.player.sect_rank = str(s.gd.session().sect.join_rank)
	s.player.ever_joined_sect = true
	srec.members.append(s.player.id)
	s.sect_members.record(str(srec.id), s.player.id)
	s.player.home_id = str(hq.id)
	s.player.location_id = str(hq.id)
	s.start_residence()
	_grant_starting_kit(s, hq)
	s._log("player_born", {"a": s.player.id, "place": str(hq.id)})
	s._log("player_joined_sect", {"a": s.player.id, "s1": s.player.sect_id})


static func _place_reborn_in_region(s: Object, region_id: String, with_clan: bool) -> void:
	var types: Array = s.gd.session().home_place_types
	var reg_places: Array = s.db.find(
		"places", func(p): return str(p.get("region_id", "")) == region_id and types.has(p.get("type", ""))
	)
	if reg_places.is_empty():
		reg_places = s.db.find("places", func(p): return str(p.get("region_id", "")) == region_id)
	var home: Dictionary = (
		RngUtils.pick(s.rng, reg_places) if not reg_places.is_empty() else RngUtils.pick(s.rng, s.db.all("places"))
	)
	s.player.home_id = str(home.id)
	s.player.location_id = str(home.id)
	s.start_residence()
	if with_clan:
		s._clan_family(home)
	_grant_starting_kit(s, home)
	s._log("player_born", {"a": s.player.id, "place": str(home.id)})


static func _grant_starting_kit(s: Object, home: Dictionary) -> void:
	var o: Dictionary = s.gd.origin(s.player.origin)
	var cp: Dictionary = s.items.cong_phap(
		s.rng, maxi(0, s.gd.cong_phap_tier_rank(str(o.get("cong_phap_tier", "hoang")))), [s._starting_element()]
	)
	cp["owner_id"] = s.player.id
	s.db.add("items", cp)
	CongPhap.learn(s.player, cp)
	s.player.main_tech = str(cp.tech_id)
	var province: Array = s.db.find(
		"places", func(p): return bool(p.get("market", false)) and p.get("region_id", "") == home.get("region_id", "")
	)
	if province.is_empty():
		province = s.db.find("places", func(p): return bool(p.get("market", false)))
	if not province.is_empty():
		s.market.stock_guaranteed(province[0].id)
	var plot: int = 0
	for h in o.get("starting_herbs", []):
		for _k in int(h.qty):
			var herb: Dictionary = s.items.herb(str(h.herb), float(h.age))
			herb["owner_id"] = s.player.id
			herb["plot"] = plot
			plot += 1
			s.db.add("items", herb)


# --- Wave B4: Cave Abode Escrow, Partial Lineage Map/Ties & Gen 2+ Fresh Karma Floor ---


static func _clear_abode_escrow(db: WorldDB) -> void:
	if db == null:
		return
	var rec: Dictionary = _escrow_rec(db, false)
	if not rec.is_empty():
		rec["abode_escrow"] = {}
		db.put("world", rec)


static func _clear_ascension_heirlooms(db: WorldDB) -> void:
	if db == null:
		return
	var rec: Dictionary = _escrow_rec(db, false)
	if not rec.is_empty():
		rec["ascension_heirlooms"] = []
		db.put("world", rec)


static func _clear_pre_death_map(db: WorldDB) -> void:
	if db == null:
		return
	var rec: Dictionary = _escrow_rec(db, false)
	if not rec.is_empty():
		rec["pre_death_map"] = {}
		db.put("world", rec)


static func _set_start_stage_this_life(db: WorldDB, stg: int) -> void:
	if db == null:
		return
	var rec: Dictionary = _escrow_rec(db, true)
	rec["start_stage_this_life"] = maxi(0, stg)
	db.put("world", rec)


static func _snapshot_abode_escrow(s: Object, home_d: Dictionary) -> void:
	if s == null or s.db == null or s.player == null or home_d.is_empty():
		return
	var qi: Dictionary = Dictionary(home_d.get("qi", {}))
	var ab: Dictionary = Dictionary(qi.get("abode", {}))
	if ab.is_empty():
		return
	var planted_ids: Array = []
	for it in s.db.items_of(s.player.id):
		if str(it.get("kind", "")) == "herb" and int(it.get("plot", -1)) >= 0 and not bool(it.get("bound", false)):
			planted_ids.append(str(it.get("id", "")))
	var layer1_snap: Dictionary = Dictionary(qi.get("layer1", {}).get(s.player.id, {})).duplicate(true)
	var formations_snap: Dictionary = s.player.formations.duplicate(true)
	var esc: Dictionary = _escrow_rec(s.db, true)
	esc["abode_escrow"] = {
		"place_id": str(home_d.get("id", s.player.home_id)),
		"place_name": str(home_d.get("name", "")),
		"region_id": str(home_d.get("region_id", "")),
		"owner_id": s.player.id,
		"grade": CaveAbode.grade_of(ab),
		"state": str(ab.get("state", "open")),
		"order": Array(ab.get("order", [])).duplicate(true),
		"dormant": Array(ab.get("dormant", [])).duplicate(true),
		"layer1": layer1_snap,
		"formations": formations_snap,
		"planted_herb_ids": planted_ids,
	}
	s.db.put("world", esc)


static func _ruin_escrowed_abode(s: Object, dead_id: String) -> void:
	if s == null or s.db == null:
		return
	var esc_abode: Dictionary = get_abode_escrow(s)
	var ruined_any: bool = false
	if not esc_abode.is_empty():
		var pid: String = str(esc_abode.get("place_id", ""))
		var owner_id: String = str(esc_abode.get("owner_id", dead_id))
		if pid != "":
			var home_d: Dictionary = s.db.get_record("places", pid)
			if not home_d.is_empty():
				var ab_owner: String = str(home_d.get("qi", {}).get("abode", {}).get("owner", ""))
				if ab_owner == owner_id or ab_owner == dead_id:
					CaveAbode.ruin(home_d)
					ruined_any = true
	if not ruined_any and dead_id != "":
		var dead_rec: Dictionary = s.db.peek_record("people", dead_id)
		var hid: String = str(dead_rec.get("home_id", ""))
		if hid != "":
			var home_d2: Dictionary = s.db.get_record("places", hid)
			if str(home_d2.get("qi", {}).get("abode", {}).get("owner", "")) == dead_id:
				CaveAbode.ruin(home_d2)
	_clear_abode_escrow(s.db)


static func _heir_plot_cap(s: Object, heir_id: String) -> int:
	if s == null or s.db == null or s.gd == null or heir_id == "":
		return 0
	var hrec: Dictionary = s.db.peek_record("people", heir_id)
	if hrec.is_empty():
		return 0
	var hc := Character.from_dict(hrec.duplicate(true))
	var hsh: StatSheet = StatSheet.build(hc, s.gd, s.db, null)
	if s.field != null:
		return maxi(0, s.field.plot_count(hc, hsh))
	return maxi(0, int(CharacterRules.field_plots(hc, s.gd, hsh).total))


## Pure read-only planner for surviving planted field herbs transferred with an escrowed Cave Abode
## (WB-P1-13, Codex #19, Opus P2-8). Strictly excludes bound herbs AND `Market.breakthrough_main_herbs`
## and clamps transferred plots to `HerbField.plot_count(heir, gd)` (`0 .. max_plots - 1`).
static func _plan_escrowed_planted_herbs(
	s: Object, dead_id: String, heir_id: String, abode_escrow: Dictionary, inherit_abode: bool = true
) -> Array:
	var planned: Array = []
	if (
		not inherit_abode
		or s == null
		or s.db == null
		or dead_id == ""
		or heir_id == ""
		or abode_escrow.is_empty()
		or str(abode_escrow.get("owner_id", "")) != dead_id
	):
		return planned
	var max_plots: int = _heir_plot_cap(s, heir_id)
	if max_plots <= 0:
		return planned
	var bt_herbs: Array = Market.breakthrough_main_herbs(s.gd) if s.gd != null else []
	var heir_used_plots: Dictionary = {}
	for hit in s.db.items_of(heir_id):
		if str(hit.get("kind", "")) == "herb":
			var hp: int = int(hit.get("plot", -1))
			if hp >= 0 and hp < max_plots:
				heir_used_plots[hp] = true
	var cand_ids: Array = []
	var seen: Dictionary = {}
	for raw_id in Array(abode_escrow.get("planted_herb_ids", [])):
		var iid: String = str(raw_id)
		if iid != "" and not seen.has(iid):
			seen[iid] = true
			cand_ids.append(iid)
	for it in s.db.items_of(dead_id):
		if str(it.get("kind", "")) == "herb" and int(it.get("plot", -1)) >= 0 and not bool(it.get("bound", false)):
			var iid: String = str(it.get("id", ""))
			if iid != "" and not seen.has(iid):
				seen[iid] = true
				cand_ids.append(iid)
	var valid_herbs: Array = []
	for iid in cand_ids:
		var it: Dictionary = s.db.peek_record("items", str(iid))
		if (
			it.is_empty()
			or str(it.get("owner_id", "")) != dead_id
			or str(it.get("kind", "")) != "herb"
			or int(it.get("plot", -1)) < 0
			or bool(it.get("bound", false))
		):
			continue
		var tpl: String = str(it.get("template", ""))
		if bt_herbs.has(tpl):
			continue
		valid_herbs.append(
			{
				"id": str(iid),
				"name": str(it.get("name", tpl)),
				"template": tpl,
				"age": float(it.get("age", 0.0)),
				"from_plot": int(it.get("plot", 0)),
			}
		)
	# Deterministic order: preserve original in-range plot indices first (ascending by plot, then older age first).
	valid_herbs.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			var pa: int = int(a.from_plot)
			var pb: int = int(b.from_plot)
			var a_in: bool = pa >= 0 and pa < max_plots
			var b_in: bool = pb >= 0 and pb < max_plots
			if a_in != b_in:
				return a_in
			if pa != pb:
				return pa < pb
			if not is_equal_approx(float(a.age), float(b.age)):
				return float(a.age) > float(b.age)
			return str(a.id) < str(b.id)
	)
	for vh in valid_herbs:
		var p_idx: int = int(vh.from_plot)
		var target_plot: int = -1
		if p_idx >= 0 and p_idx < max_plots and not heir_used_plots.has(p_idx):
			target_plot = p_idx
		else:
			for slot_i in range(max_plots):
				if not heir_used_plots.has(slot_i):
					target_plot = slot_i
					break
		if target_plot < 0:
			continue
		heir_used_plots[target_plot] = true
		planned.append(
			{
				"id": str(vh.id),
				"name": str(vh.name),
				"template": str(vh.template),
				"age": float(vh.age),
				"from_plot": p_idx,
				"target_plot": target_plot,
			}
		)
	return planned


static func _apply_planned_escrowed_herbs(s: Object, heir_id: String, planned_herbs: Array) -> Dictionary:
	var transferred: Dictionary = {}
	if s == null or s.db == null or heir_id == "":
		return transferred
	for raw_e in planned_herbs:
		if not (raw_e is Dictionary):
			continue
		var e: Dictionary = raw_e as Dictionary
		var iid: String = str(e.get("id", ""))
		if iid == "":
			continue
		var it: Dictionary = s.db.get_record("items", iid)
		if it.is_empty():
			continue
		it["plot"] = int(e.get("target_plot", int(it.get("plot", 0))))
		s.db.give_item(iid, heir_id)
		transferred[iid] = true
	return transferred


static func _transfer_escrowed_planted_herbs(
	s: Object, dead_id: String, heir_id: String, abode_escrow: Dictionary
) -> Dictionary:
	var planned: Array = _plan_escrowed_planted_herbs(s, dead_id, heir_id, abode_escrow, true)
	return _apply_planned_escrowed_herbs(s, heir_id, planned)


static func _apply_abode_escrow_to_heir(
	s: Object,
	new_p: Character,
	dead_id: String,
	abode_escrow: Dictionary,
	inherit_abode: bool,
	reattune: bool,
	herbs_transferred: int
) -> Dictionary:
	if abode_escrow.is_empty():
		return {"inherited": false, "reason": "none"}
	if not inherit_abode:
		_ruin_escrowed_abode(s, dead_id)
		return {"inherited": false, "reason": "declined"}
	var place_id: String = str(abode_escrow.get("place_id", ""))
	if place_id == "" or s.db == null:
		_clear_abode_escrow(s.db)
		return {"inherited": false, "reason": "missing_place"}
	var home_d: Dictionary = s.db.get_record("places", place_id)
	if home_d.is_empty() or not (home_d.get("qi", null) is Dictionary):
		_clear_abode_escrow(s.db)
		return {"inherited": false, "reason": "missing_place"}
	var qi: Dictionary = home_d["qi"] as Dictionary
	var ab_v: Variant = qi.get("abode", null)
	if not (ab_v is Dictionary) or (ab_v as Dictionary).is_empty():
		_clear_abode_escrow(s.db)
		return {"inherited": false, "reason": "missing_abode"}
	var ab: Dictionary = ab_v as Dictionary
	var prev_grade: int = clampi(int(abode_escrow.get("grade", CaveAbode.grade_of(ab))), 1, 5)
	var formations_snap: Dictionary = (
		Dictionary(abode_escrow.get("formations", {})).duplicate(true)
		if abode_escrow.get("formations", null) is Dictionary
		else {}
	)
	var fee_req: int = abode_reattune_fee(
		s.gd, prev_grade, new_p.realm_index, new_p.linh_can.purity("tho"), formations_snap
	)
	var target_grade: int = maxi(1, prev_grade - 1)
	var reattuned: bool = false
	var fee_paid: int = 0
	if reattune and new_p.linh_thach >= fee_req:
		if s.db.count(WorldEconomy.TABLE) > 0:
			MoneyLedger.player_pay(s.db, new_p, "", fee_req, "abode")
		else:
			new_p.linh_thach = maxi(0, new_p.linh_thach - fee_req)
		target_grade = prev_grade
		reattuned = true
		fee_paid = fee_req

	if not qi.has("layer1") or not (qi["layer1"] is Dictionary):
		qi["layer1"] = {}
	var layer1: Dictionary = qi["layer1"] as Dictionary
	var old_works: Dictionary = {}
	if layer1.has(dead_id) and layer1[dead_id] is Dictionary:
		old_works = (layer1[dead_id] as Dictionary).duplicate(true)
		layer1.erase(dead_id)
	elif abode_escrow.get("layer1", null) is Dictionary:
		old_works = (abode_escrow["layer1"] as Dictionary).duplicate(true)
	if not old_works.is_empty():
		var dst_works: Dictionary = Dictionary(layer1.get(new_p.id, {})).duplicate(true)
		for wk in old_works.keys():
			var wrec: Dictionary = Dictionary(old_works[wk]).duplicate(true)
			wrec.erase("left")
			dst_works[str(wk)] = wrec
		layer1[new_p.id] = dst_works
	if qi.has("arrays_left") and qi["arrays_left"] is Dictionary:
		(qi["arrays_left"] as Dictionary).erase(dead_id)

	for raw_fid in formations_snap.keys():
		var fid: String = str(raw_fid)
		var flv: int = maxi(0, int(formations_snap[raw_fid]))
		if flv > 0:
			new_p.formations[fid] = maxi(int(new_p.formations.get(fid, 0)), flv)

	ab["owner"] = new_p.id
	ab["grade"] = target_grade
	ab["state"] = "claimed"
	ab["unpaid"] = 0
	ab["pending"] = 0
	ab["claim_season"] = true
	ab["order"] = Array(abode_escrow.get("order", [])).duplicate(true)
	ab["dormant"] = Array(abode_escrow.get("dormant", [])).duplicate(true)
	home_d["owner_id"] = new_p.id
	new_p.home_id = place_id
	CaveAbode.reconcile(s.gd, qi, new_p)
	_clear_abode_escrow(s.db)
	return {
		"inherited": true,
		"place_id": place_id,
		"prev_grade": prev_grade,
		"grade": target_grade,
		"reattuned": reattuned,
		"fee_paid": fee_paid,
		"fee_required": fee_req,
		"herbs_transferred": herbs_transferred,
	}


static func _snapshot_pre_death_map(s: Object) -> void:
	if s == null or s.db == null or s.player == null:
		return
	var home_d: Dictionary = s.db.get_record("places", s.player.home_id)
	var home_rid: String = str(home_d.get("region_id", s._last_death_region_id))
	var major_kinds: Array = ["city", "great_seat", "minor_seat", "ruin", "peak", "sect", "market", "abode"]
	var major_ids: Array = []
	var seen: Dictionary = {}
	if s.knowledge != null:
		for raw_pid in s.knowledge.places.keys():
			var pid: String = str(raw_pid)
			if pid == "" or seen.has(pid):
				continue
			var pl: Dictionary = s.db.peek_record("places", pid)
			if pl.is_empty() or bool(pl.get("hidden", false)):
				continue
			var is_major: bool = (
				pid == s.player.home_id
				or str(pl.get("region_id", "")) == home_rid
				or bool(pl.get("famous", false))
				or major_kinds.has(str(pl.get("kind", "")))
				or not GreatProjects.place_record(s.db, pid).is_empty()
			)
			if is_major:
				seen[pid] = true
				major_ids.append(pid)
	if s.player.home_id != "" and not seen.has(s.player.home_id):
		var hp: Dictionary = s.db.peek_record("places", s.player.home_id)
		if not hp.is_empty() and not bool(hp.get("hidden", false)):
			seen[s.player.home_id] = true
			major_ids.append(s.player.home_id)
	var esc: Dictionary = _escrow_rec(s.db, true)
	esc["pre_death_map"] = {
		"home_id": s.player.home_id,
		"home_region_id": home_rid,
		"known_major_place_ids": major_ids,
	}
	s.db.put("world", esc)


static func _seed_heir_lineage_map_knowledge(
	s: Object, k: MapKnowledge, dead_id: String, old_rec: Dictionary
) -> void:
	if s == null or s.db == null or k == null:
		return
	var esc: Dictionary = _escrow_rec(s.db, false)
	var snap_v: Variant = esc.get("pre_death_map", {})
	var snap: Dictionary = snap_v as Dictionary if snap_v is Dictionary else {}
	var pred_home_id: String = str(snap.get("home_id", old_rec.get("home_id", "")))
	var pred_home_rid: String = str(snap.get("home_region_id", s._last_death_region_id))
	if pred_home_rid == "" and pred_home_id != "":
		pred_home_rid = str(s.db.peek_record("places", pred_home_id).get("region_id", ""))

	# Reveal predecessor's home region tiles (if distinct from heir's home region).
	var heir_home_rid: String = (
		str(s.db.peek_record("places", s.player.home_id).get("region_id", ""))
		if s.player != null and s.player.home_id != ""
		else ""
	)
	if pred_home_rid != "" and pred_home_rid != heir_home_rid and k.width > 0 and k.height > 0:
		var region_cid: int = int(s.db.peek_record("regions", pred_home_rid).get("continent_id", -1))
		if region_cid > 0 and s.gd != null:
			var grid := ContinentGrid.from_continent(s.gd)
			if grid.errors.is_empty() and grid.width == k.width and grid.height == k.height:
				for y in k.height:
					for x in k.width:
						if grid.region(x, y) == region_cid:
							k._bit_set(k._known, x, y)

	# Reveal all non-hidden places in predecessor's home region.
	if pred_home_rid != "":
		for p in s.db.all("places"):
			if not bool(p.get("hidden", false)) and str(p.get("region_id", "")) == pred_home_rid:
				k.places[str(p.id)] = true

	# Reveal predecessor's home & known non-hidden major landmarks.
	if pred_home_id != "":
		var ph: Dictionary = s.db.peek_record("places", pred_home_id)
		if not ph.is_empty() and not bool(ph.get("hidden", false)):
			k.places[pred_home_id] = true
			k.signposts(s.db, pred_home_id)
	for raw_pid in Array(snap.get("known_major_place_ids", [])):
		var pid: String = str(raw_pid)
		if pid == "":
			continue
		var pl: Dictionary = s.db.peek_record("places", pid)
		if not pl.is_empty() and not bool(pl.get("hidden", false)):
			k.places[pid] = true

	# Also ensure any Great Project landmark patronized by predecessor is known to the heir.
	if dead_id != "":
		for raw_gp in s.db.all(GreatProjects.TABLE):
			if not (raw_gp is Dictionary):
				continue
			var gp: Dictionary = raw_gp as Dictionary
			if bool(Dictionary(gp.get("patron_ids", {})).get(dead_id, false)):
				var gp_pid: String = str(gp.get("place_id", ""))
				if gp_pid != "":
					var gp_pl: Dictionary = s.db.peek_record("places", gp_pid)
					if not gp_pl.is_empty() and not bool(gp_pl.get("hidden", false)):
						k.places[gp_pid] = true


static func _build_heir_lineage_ties(
	s: Object, pre_death_ties: Array, dead_id: String, heir_id: String
) -> Array:
	if s == null or s.db == null or pre_death_ties.is_empty():
		return []
	var max_ties: int = maxi(
		0,
		int(KarmicRules.config(s.gd).get("heir_lineage_ties_max", DEFAULT_HEIR_LINEAGE_TIES_MAX))
		if s.gd != null
		else DEFAULT_HEIR_LINEAGE_TIES_MAX
	)
	if max_ties <= 0:
		return []
	var cands: Array = []
	var seen: Dictionary = {}
	for raw_pt in pre_death_ties:
		if not (raw_pt is Dictionary):
			continue
		var pt: Dictionary = raw_pt as Dictionary
		var oid: String = str(pt.get("id", "")).strip_edges()
		if oid == "" or oid == heir_id or oid == dead_id or seen.has(oid):
			continue
		var orec: Dictionary = s.db.peek_record("people", oid)
		if orec.is_empty() or not bool(orec.get("alive", false)) or bool(orec.get("is_beast", false)):
			continue
		seen[oid] = true
		var kinds: Array = Array(pt.get("kinds", [])).duplicate(true)
		var prio: int = 3
		if kinds.has("feud") or kinds.has("rival"):
			prio = 0
		elif kinds.has("disciple") or kinds.has("child") or kinds.has("dao_lu") or kinds.has("ket_nghia") or kinds.has("master"):
			prio = 1
		elif kinds.has("debt") or kinds.has("kin"):
			prio = 2
		cands.append({
			"id": oid,
			"name": str(pt.get("name", orec.get("name", oid))),
			"kinds": kinds,
			"lineage_source": dead_id,
			"_prio": prio,
			"_realm": int(orec.get("realm_index", 0)),
		})
	cands.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			if int(a._prio) != int(b._prio):
				return int(a._prio) < int(b._prio)
			if int(a._realm) != int(b._realm):
				return int(a._realm) > int(b._realm)
			return str(a.id) < str(b.id)
	)
	var out: Array = []
	for i in mini(max_ties, cands.size()):
		var c: Dictionary = cands[i] as Dictionary
		out.append({
			"id": str(c.id),
			"name": str(c.name),
			"kinds": (c.kinds as Array).duplicate(true),
			"lineage_source": dead_id,
		})
	return out


static func _inherit_lineage_great_project_patronage(s: Object, dead_id: String, heir_id: String) -> Array:
	var carried: Array = []
	if s == null or s.db == null or dead_id == "" or heir_id == "":
		return carried
	for raw_gp in s.db.all(GreatProjects.TABLE):
		if not (raw_gp is Dictionary):
			continue
		var gp: Dictionary = raw_gp as Dictionary
		var patrons: Dictionary = Dictionary(gp.get("patron_ids", {}))
		if not bool(patrons.get(dead_id, false)):
			continue
		if not bool(patrons.get(heir_id, false)):
			patrons[heir_id] = true
			gp["patron_ids"] = patrons
			var lin_p: Dictionary = Dictionary(gp.get("lineage_patron_ids", {}))
			lin_p[heir_id] = dead_id
			gp["lineage_patron_ids"] = lin_p
		carried.append(str(gp.get("id", gp.get("place_id", ""))))
	return carried


static func _collect_fresh_life_milestones(s: Object, is_ascended: bool, esc_rec: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	if s == null or s.player == null:
		return out
	var pid: String = s.player.id

	# 1. Completed Great Project patronage (freshly earned this life, excluding inherited lineage patronage).
	var gp_keys: Array = []
	if s.db != null:
		for raw_gp in s.db.all(GreatProjects.TABLE):
			if not (raw_gp is Dictionary):
				continue
			var gp: Dictionary = raw_gp as Dictionary
			var patrons: Dictionary = Dictionary(gp.get("patron_ids", {}))
			var lin_patrons: Dictionary = Dictionary(gp.get("lineage_patron_ids", {}))
			if not bool(patrons.get(pid, false)) or lin_patrons.has(pid):
				continue
			var complete: bool = (
				GreatProjects.is_complete_active(s.gd, gp)
				if s.gd != null
				else (str(gp.get("standing_state", "")) == GreatProjects.STANDING_INTACT and int(gp.get("stage", 0)) > 0)
			)
			if complete:
				var gpid: String = str(gp.get("id", gp.get("place_id", "")))
				if gpid != "":
					gp_keys.append("gp:%s" % gpid)
	if gp_keys.is_empty() and bool(s.player.player_milestones.get("great_project_completed", false)):
		gp_keys.append("gp_milestone:%s" % pid)
	if not gp_keys.is_empty():
		out["great_project_patronage"] = gp_keys

	# 2. Completed Major / Legendary quests by this life.
	var major_keys: Array = []
	var leg_keys: Array = []
	if s.quests != null:
		for raw_q in s.quests.all_quests(pid):
			if not (raw_q is Dictionary):
				continue
			var q: Dictionary = raw_q as Dictionary
			var st: String = str(q.get("state", ""))
			if st != "completed" and st != "orphaned_completed":
				continue
			var qid: String = str(q.get("id", ""))
			var tier: String = str(q.get("tier", ""))
			if tier == "major" and qid != "":
				major_keys.append("quest_major:%s" % qid)
			elif tier == "legendary" and qid != "":
				leg_keys.append("quest_legendary:%s" % qid)
	if major_keys.is_empty() and bool(s.player.player_milestones.get("major_quest_completed", false)):
		major_keys.append("quest_major_milestone:%s" % pid)
	if leg_keys.is_empty() and bool(s.player.player_milestones.get("legendary_quest_completed", false)):
		leg_keys.append("quest_legendary_milestone:%s" % pid)
	if not major_keys.is_empty():
		out["major_quest_clear"] = major_keys
	if not leg_keys.is_empty():
		out["legendary_quest_clear"] = leg_keys

	# 3. Fresh NA (realm 3) / HT (realm 4) small-stage climbs without double-paying inherited realms/stages.
	var r_now: int = int(s.player.realm_index)
	if r_now >= 3:
		var stg_now: int = maxi(0, int(s.player.stage))
		var start_stg: int = maxi(0, int(esc_rec.get("start_stage_this_life", 0)))
		var fresh_stages: int = 0
		if s.is_heir_life:
			if r_now == int(s.start_realm_this_life):
				fresh_stages = maxi(0, stg_now - start_stg)
			elif r_now > int(s.start_realm_this_life):
				fresh_stages = stg_now
		else:
			fresh_stages = stg_now
		if fresh_stages > 0:
			var stg_keys: Array = []
			for delta in range(1, fresh_stages + 1):
				stg_keys.append("stage:%s:%d:%d" % [pid, r_now, stg_now - fresh_stages + delta])
			out["na_ht_stage_climb"] = stg_keys

	# 4. Fresh Ascension clear.
	if is_ascended:
		out["ascension_clear"] = "ascended:%s" % pid

	return out
