extends RefCounted
## Death settlement, Continue-mode heir/rebirth succession, and estate/companion inheritance
## (Codex & Karmic Carryover #12, ADR-0006, ADR-0011).
##
## Extracted collaborator behind [GameSession]. Zero back-references to [GameSession].

const _MarketAuctions := preload("res://src/gameplay/economy/market_auctions.gd")
## Celebratory Ascension Karma bonus awarded in uncheated Fated Continue-mode lives on `Phi Thăng`.
const ASCENSION_KARMA_BONUS := 25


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
	var is_ascended: bool = cause == "ascended"
	if is_ascended and s.player != null:
		s.player.player_milestones["ascended_upper_realm"] = true
	s.life_over = true
	s._finish_ratings(false)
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
	if is_ascended and s.has_method("_check_achievements"):
		s._check_achievements()
	var p_rec: Dictionary = s.db.get_record("people", s.player.id)
	# Cancel sealing escrow & pending auction lots strictly BEFORE purse settlement and death loot.
	s._cancel_sealing_job_on_death(p_rec)
	_MarketAuctions.on_person_death(s.db, s.player.id, s.player)

	var estate_heir: String = _resolve_player_estate_heir(s, p_rec, killer_id)
	s._last_death_default_heir = estate_heir
	var is_continue: bool = s.playthrough_mode == KarmicRules.MODE_CONTINUE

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
	if s.codex != null:
		s.codex.record_life(s, cause, s.playthrough_mode, s.playthrough_id)

	var asc_karma_bonus: int = 0
	if is_continue:
		var base_karma: int = KarmicRules.karma_earned(
			s.gd,
			s.playthrough_mode,
			s.player.birth_mode,
			s.cheated,
			s.player.realm_index,
			s.is_heir_life,
			s.start_realm_this_life,
			s.k_new_this_life
		)
		if is_ascended and s.player.birth_mode == "thien_dinh" and not s.cheated:
			asc_karma_bonus = ASCENSION_KARMA_BONUS
		s._last_death_karma_earned = base_karma + asc_karma_bonus
		s.karma += s._last_death_karma_earned
		s.playthrough_status = KarmicRules.STATUS_SUCCESSION
	else:
		s._last_death_karma_earned = 0
		s.playthrough_status = KarmicRules.STATUS_ENDED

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
		"mode": s.playthrough_mode,
		"status": s.playthrough_status,
		"karma": s.karma,
		"karma_earned": s._last_death_karma_earned,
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
		if (is_asc and s.player != null and s.player.birth_mode == "thien_dinh" and not s.cheated)
		else 0
	)
	var p_inputs_raw: Variant = memorial.get("deceased_portrait_inputs", {})
	var p_inputs_copy: Dictionary = (p_inputs_raw as Dictionary).duplicate(true) if p_inputs_raw is Dictionary else {}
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
		"heirs":
		(
			KarmicRules.heir_candidates(s.gd, s.db, dead_id, s._last_death_killer, s.karma, s._last_death_disciples)
			if s.db != null
			else []
		),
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


static func _mark_prior_player(s: Object, dead_id: String, clear_containers: bool) -> void:
	var old_rec: Dictionary = s.db.get_record("people", dead_id)
	if not old_rec.is_empty():
		s.db.sync_purse(dead_id)
		old_rec["is_player"] = false
		old_rec["prior_player"] = true
		if clear_containers:
			old_rec["beasts"] = []
			old_rec["insect_colonies"] = []
		if s.player.id == dead_id:
			old_rec["linh_thach"] = s.player.linh_thach
			if clear_containers:
				old_rec["equipped"] = []
				old_rec["equip_slots"] = {}
		s.db.put("people", old_rec)
	_record_prior_player(s, dead_id)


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

	var held_natal_beast_id: String = s._last_death_natal_beast_id
	var held_beast_ids: Array = _collect_owned_beast_ids(s, dead_id, true)
	var old_rec: Dictionary = s.db.get_record("people", dead_id)
	var dead_colonies: Array = (
		s.player.insect_colonies.duplicate(true)
		if s.player.id == dead_id
		else Array(old_rec.get("insect_colonies", [])).duplicate(true)
	)
	if s._last_death_estate_held:
		settle_continue_heir_estate(s, dead_id, heir_id)
		s._last_death_estate_held = false

	if s.player.id == dead_id:
		s.player.beasts = []
		s.player.insect_colonies = []
	_mark_prior_player(s, dead_id, true)

	s.db.sync_purse(heir_id)
	heir_rec = s.db.get_record("people", heir_id)
	var new_p := Character.from_dict(heir_rec.duplicate(true))
	new_p.is_player = true
	new_p.birth_mode = birth_mode
	new_p.ever_joined_sect = new_p.sect_id != ""
	new_p.breakthrough_ages = {}
	new_p.hoa_than_root_tier = 0
	new_p.player_milestones = {}
	if new_p.natal_item_id != "":
		var base_s: int = maxi(0, int(heir_rec.get("natal_base_seasons", 0)))
		var anchor_s: int = int(heir_rec.get("natal_anchor_season", -1))
		if base_s > 0 or anchor_s >= 0:
			new_p.natal_seasons = (
				base_s if new_p.natal_paused else BuildGenerator.natal_seasons_eff(heir_rec, s.season_index())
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
	if heir_rec.has("natal_base_seasons") or heir_rec.has("natal_anchor_season"):
		s.db.sync_purse(heir_id)
		heir_rec["natal_base_seasons"] = 0
		heir_rec["natal_anchor_season"] = -1
		s.db.put("people", heir_rec)
	if new_p.home_id == "":
		new_p.home_id = new_p.location_id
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
	s.past_ties = []
	_reset_successor_session(s, true, s.player.realm_index, pk.next_offer, pk.next_ctx)
	s.knowledge = MapKnowledge.start(s.gd, s.db, s.player) if s.db.has_record("world", "w_meta") else null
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
	return {
		"ok": true,
		"lines":
		[
			(
				"You continue as %s (%s), carrying on the legacy."
				% [s.player.name, s.gd.realm_label(s.player.realm_index, s.player.stage)]
			)
		],
		"karma_spent": int(spend.total_cost),
		"karma_left": s.karma,
		"offered_perks": (pk.offered as Array).duplicate(true),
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


## Action. Ends a Continue-mode playthrough from the succession screen (Rule 3).
## Returns {ok, lines, status}; a frontend calls it through run() (ADR-0006).
static func end_playthrough(s: Object) -> Dictionary:
	if s.playthrough_status != KarmicRules.STATUS_SUCCESSION:
		return {"ok": false, "lines": ["No succession is waiting to end."]}
	var dead_id: String = (
		s._last_death_player_id if s._last_death_player_id != "" else (s.player.id if s.player != null else "")
	)
	if s.db != null and dead_id != "":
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


## Settles a dead Continue-mode predecessor's purse and heirlooms onto [param heir_id] under Formula D.
static func settle_continue_heir_estate(s: Object, dead_id: String, heir_id: String) -> void:
	if s.db == null or dead_id == "" or heir_id == "":
		return
	var dead_rec: Dictionary = s.db.get_record("people", dead_id)
	var heir_rec: Dictionary = s.db.get_record("people", heir_id)
	if heir_rec.is_empty() or not bool(heir_rec.get("alive", false)):
		_settle_held_estate_standard(s, dead_id)
		return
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
	if purse_dead > 0:
		var heir_purse: int = clampi(mini(int(floor(float(purse_dead) * (1.0 - tax_rate))), heir_cap), 0, purse_dead)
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

	var dead_equipped: Array = (
		s.player.equipped.duplicate()
		if (s.player != null and s.player.id == dead_id)
		else Array(dead_rec.get("equipped", [])).duplicate()
	)
	var bt_herbs: Array = Market.breakthrough_main_herbs(s.gd)
	var heirloom_cands: Array = []
	var misc_cands: Array = []
	for it in s.db.items_of(dead_id):
		if bool(it.get("bound", false)) or _is_breakthrough_pill(s, it) or _is_breakthrough_talisman(s, it):
			continue
		var kind: String = str(it.get("kind", ""))
		if (
			(kind == "herb" and bt_herbs.has(str(it.get("template", ""))))
			or (kind in ["cong_phap", "manual"] and int(it.get("tier", 0)) > r_heir + 1)
		):
			continue
		var iid: String = str(it.get("id", ""))
		var is_eq: bool = dead_equipped.has(iid)
		var is_named: bool = (
			kind == "artifact" and (str(it.get("named", it.get("named_id", ""))) != "" or bool(it.get("unique", false)))
		)
		var is_pb: bool = (
			kind == "phu_bao" or bool(it.get("is_phu_bao", false)) or Array(it.get("tags", [])).has("phu_bao")
		)
		var entry := {
			"id": iid,
			"is_named": is_named,
			"is_pb": is_pb,
			"is_eq": is_eq,
			"tier": int(it.get("tier", 0)),
			"rarity": ItemRarity.of(s.gd, it),
			"value": s.items.value_of(it) if s.items != null else int(it.get("value", 0))
		}
		(heirloom_cands if (is_eq or is_named or is_pb) else misc_cands).append(entry)

	heirloom_cands.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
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
	for i in mini(heirloom_max, heirloom_cands.size()):
		s.db.give_item(str(heirloom_cands[i].id), heir_id)

	misc_cands.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			if int(a.rarity) != int(b.rarity):
				return int(a.rarity) > int(b.rarity)
			if int(a.value) != int(b.value):
				return int(a.value) > int(b.value)
			return str(a.id) < str(b.id)
	)
	for i in mini(misc_cap, misc_cands.size()):
		s.db.give_item(str(misc_cands[i].id), heir_id)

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
