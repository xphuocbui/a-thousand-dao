extends DaoTestSuite
## Phase 2 Story 2.1 — GodModeOps Integration Suite (Forced Duels, Sect Geopolitics,
## Pre-1250 Forced World Cycles & Rolling Divine Checkpoints)
## Covers: AC-OG-19, AC-OG-21, AC-OG-22, AC-OG-26.


func _make_god_session(seed_v: int, ratings_enabled: bool = false) -> GameSession:
	var gd: GameData = TestFixtures.small_game_data(ratings_enabled)
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree(), CodexStore.new(""), AchievementStore.new(""))
	s.ratings_background = false
	track_session(s)
	var spec := {
		"mode": "roll",
		"name": "Thiên Đạo Quan",
		"gender": "male",
		"origin": "tan_tu",
		"playthrough_mode": KarmicRules.MODE_ONE_LIFE,
		"playthrough_id": "pt_gm_int_%d" % seed_v,
	}
	var res: Dictionary = s.new_game_with_world(seed_v, spec, TestFixtures.cached_world(seed_v, gd), "observer")
	assert_true(bool(res.get("ok", false)), "new_game_with_world('observer') succeeded")
	assert_ok(s.enable_sandbox_mode(), "enable_sandbox_mode() succeeded")
	return s


func _living_sect_members(db: WorldDB, sect_id: String, exclude_pid: String = "") -> Array[String]:
	var out: Array[String] = []
	for raw_p in db.living():
		if not (raw_p is Dictionary):
			continue
		var p: Dictionary = raw_p as Dictionary
		var pid: String = str(p.get("id", ""))
		if (
			pid != ""
			and pid != exclude_pid
			and str(p.get("sect_id", "")) == sect_id
			and not bool(p.get("is_player", false))
			and not bool(p.get("is_beast", false))
		):
			out.append(pid)
	return out


func _find_sect_with_leader_and_heir(db: WorldDB) -> Dictionary:
	for raw_s in db.all("sects"):
		if not (raw_s is Dictionary):
			continue
		var sec: Dictionary = raw_s as Dictionary
		if str(sec.get("status", "active")) != "active":
			continue
		var sid: String = str(sec.get("id", ""))
		var lid: String = str(sec.get("leader_id", ""))
		if sid == "" or lid == "":
			continue
		var lrec: Dictionary = db.peek_record("people", lid)
		if lrec.is_empty() or not bool(lrec.get("alive", false)) or bool(lrec.get("is_beast", false)):
			continue
		var heirs: Array[String] = _living_sect_members(db, sid, lid)
		if not heirs.is_empty():
			return {"sect_id": sid, "leader_id": lid, "heirs": heirs}
	return {}


func _find_external_living_human(db: WorldDB, exclude_sect_ids: Array, exclude_pids: Array = []) -> String:
	for raw_p in db.living():
		if not (raw_p is Dictionary):
			continue
		var p: Dictionary = raw_p as Dictionary
		var pid: String = str(p.get("id", ""))
		var sid: String = str(p.get("sect_id", ""))
		if (
			pid != ""
			and not exclude_pids.has(pid)
			and not exclude_sect_ids.has(sid)
			and not bool(p.get("is_player", false))
			and not bool(p.get("is_beast", false))
			and not bool(p.get("compacted", false))
		):
			return pid
	return ""


# --- 1. Forced Lethal Duel Killing a Sect Master (AC-OG-19) ----------------------


func test_forced_lethal_duel_kills_sect_master_with_heir_and_no_heir_minor_sect() -> void:
	var s: GameSession = _make_god_session(2201, false)
	assert_true(s.db.count(WorldEconomy.TABLE) > 0, "market-enabled world")
	WorldLedgers.ensure(s.db)

	# --- Part A: Active Sect Master WITH eligible heir ---
	var picked: Dictionary = _find_sect_with_leader_and_heir(s.db)
	assert_false(picked.is_empty(), "found active sect with living leader and eligible heir")
	var sid_a: String = str(picked["sect_id"])
	var master_a: String = str(picked["leader_id"])
	var champion_id: String = _find_external_living_human(s.db, [sid_a], [master_a])
	assert_true(champion_id != "", "found external champion opponent")

	# Boost champion to realm 4 stage 3 and weaken master_a to realm 0 so champion wins decisively.
	assert_ok(s.god_mode_op("advance_realm", {"target_id": champion_id, "realm_index": 4, "stage": 3}), "boosted champion")
	s.god_mode_op("restore_vitality", {"target_id": champion_id})

	# Ensure master_a has an equipped artifact (so loser gear stripping is exercised) and a purse.
	var spawn_gear: Dictionary = s.god_mode_op("spawn_item", {
		"target_id": master_a,
		"template_id": "phi_kiem",
		"kind": "artifact",
		"realm_tier": 1,
		"grade": 2,
	})
	assert_ok(spawn_gear, "spawned phi_kiem onto sect master")
	var master_gear_id: String = str(spawn_gear.get("item_id", ""))
	if s.db.peek_purse(master_a) < 100.0:
		assert_ok(s.god_mode_op("grant_stones", {"target_id": master_a, "amount": 200.0}), "funded sect master purse")

	s.db.sync_purse(master_a)
	var mrec_a: Dictionary = s.db.get_record("people", master_a)
	mrec_a["realm_index"] = 0
	mrec_a["stage"] = 0
	mrec_a["vitality"] = 0.15
	var eq_m: Array = Array(mrec_a.get("equipped", [])).duplicate()
	if not eq_m.has(master_gear_id):
		eq_m.append(master_gear_id)
	mrec_a["equipped"] = eq_m
	s.db.put("people", mrec_a)
	s.builds.refresh_power(master_a)

	# Ensure baseline dynasty entry exists for sid_a before death.
	var dyn_before_a: Array = Array(Dictionary(WorldLedgers.ensure(s.db).get("dynasties", {})).get(sid_a, [])).duplicate(true)
	var dyn_count_before_a: int = dyn_before_a.size()

	# Execute forced lethal duel!
	var duel_a: Dictionary = s.god_mode_op("force_duel", {
		"a_id": champion_id,
		"b_id": master_a,
		"lethal": true,
	})
	assert_ok(duel_a, "forced lethal duel against sect master succeeded")
	assert_eq(str(duel_a.get("winner_id", "")), champion_id, "champion won lethal duel")
	assert_eq(str(duel_a.get("loser_id", "")), master_a, "sect master lost lethal duel")

	# 1. Single npc_death() settlement & conservation |gap_w| < 1e-5.
	assert_false(bool(s.db.peek_record("people", master_a).get("alive", true)), "sect master is dead")
	var kill_evs_a: Array = s.db.find(
		"events",
		func(e):
			return (
				str(e.get("type", "")) == "tick_duel_kill"
				and Array(e.get("people", [])).has(master_a)
			)
	)
	assert_eq(kill_evs_a.size(), 1, "strictly single npc_death settlement logged for sect master")
	assert_true(absf(float(Dictionary(duel_a.get("conservation", {})).get("gap_w", 99.0))) < 1e-5, "duel |gap_w| < 1e-5")
	assert_true(absf(float(MoneyLedger.new(s.db, null).season_check().gap)) < 1e-5, "season_check |gap| < 1e-5")

	# Loser's gear was stripped from dead master_a during death settlement.
	assert_true(str(s.db.peek_record("items", master_gear_id).get("owner_id", "")) != master_a, "loser gear stripped on death")

	# 2. Single Sect Master succession recorded in sect record & WorldLedgers.dynasties.
	var sec_after_a: Dictionary = s.db.peek_record("sects", sid_a)
	var new_leader_a: String = str(sec_after_a.get("leader_id", ""))
	assert_true(new_leader_a != "" and new_leader_a != master_a, "eligible heir succeeded dead sect master")
	assert_true(bool(s.db.peek_record("people", new_leader_a).get("alive", false)), "new sect leader is alive")
	var dyn_after_a: Array = Array(Dictionary(WorldLedgers.ensure(s.db).get("dynasties", {})).get(sid_a, []))
	assert_true(dyn_after_a.size() >= dyn_count_before_a + 1, "WorldLedgers.dynasties recorded succession")
	var last_dyn_a: Dictionary = dyn_after_a[dyn_after_a.size() - 1] as Dictionary
	assert_eq(str(last_dyn_a.get("leader_id", "")), new_leader_a, "latest dynasty tenure belongs to new sect leader")

	# 3. Authoritative replay descriptor recorded & replay_spectator_fight matches winner identically after gear strip!
	var replay_id_a: String = str(duel_a.get("replay_id", ""))
	assert_true(replay_id_a != "", "force_duel returned replay_id")
	var obs_st: Dictionary = s.observer_state()
	var found_desc: Dictionary = {}
	for raw_d in Array(obs_st.get("replay_descriptors", [])):
		if raw_d is Dictionary and str((raw_d as Dictionary).get("replay_id", "")) == replay_id_a:
			found_desc = raw_d as Dictionary
			break
	assert_false(found_desc.is_empty(), "replay descriptor persisted in w_observer_state.replay_descriptors")
	assert_eq(str(found_desc.get("replay_kind", "")), "authoritative")
	assert_eq(str(found_desc.get("winner_id", "")), champion_id)
	assert_eq(str(found_desc.get("cause_ref", "")), str(duel_a.get("intervention_id", "")))

	var digest_before_rep: String = TestFixtures.state_digest(s)
	var rng_before_rep: int = s.rng.state
	var rep_res: Dictionary = s.replay_spectator_fight(replay_id_a)
	assert_ok(rep_res, "replay_spectator_fight succeeded after loser gear was stripped")
	assert_eq(str(rep_res.get("replay_kind", "")), "authoritative")
	assert_true(bool(rep_res.get("matched", false)), "authoritative replay matched recorded winner")
	assert_eq(str(rep_res.get("winner_id", "")), champion_id, "replay winner_id matches identically")
	assert_true(int(rep_res.get("log_count", 0)) > 0, "replay produced combat log rows")
	assert_eq(TestFixtures.state_digest(s), digest_before_rep, "replay_spectator_fight performed zero WorldDB mutation")
	assert_eq(s.rng.state, rng_before_rep, "replay_spectator_fight drew zero session.rng values")

	# 4. divine_intervention chronicle + cause_ref ripple link in GameQuery.intervention_log().
	var iv_a: String = str(duel_a.get("intervention_id", ""))
	var div_evs: Array = s.db.find(
		"events",
		func(e):
			return (
				str(e.get("type", "")) == "divine_intervention"
				and str(Dictionary(e.get("data", {})).get("intervention_id", "")) == iv_a
			)
	)
	assert_eq(div_evs.size(), 1, "single divine_intervention chronicle recorded")
	var ilog: Dictionary = GameQuery.intervention_log(s, {"op_filter": "force_duel"})
	assert_ok(ilog)
	var duel_entry: Dictionary = {}
	for raw_it in Array(ilog.get("items", [])):
		if raw_it is Dictionary and str((raw_it as Dictionary).get("intervention_id", "")) == iv_a:
			duel_entry = raw_it as Dictionary
			break
	assert_false(duel_entry.is_empty(), "force_duel present in GameQuery.intervention_log")
	var ripple_types: Array = []
	for rp in Array(duel_entry.get("ripples", [])):
		if rp is Dictionary:
			ripple_types.append(str((rp as Dictionary).get("type", "")))
	assert_true(ripple_types.has("forced_duel"), "intervention_log ripples include forced_duel via cause_ref")
	assert_true(ripple_types.has("tick_duel_kill"), "intervention_log ripples include tick_duel_kill via cause_ref")

	# --- Part B: Minor Sect Master with NO eligible heir (regency / dissolution) ---
	var hq_place: String = str(s.db.all("places")[0].get("id", ""))
	var solo_leader: String = _find_external_living_human(s.db, [sid_a], [champion_id, master_a, new_leader_a])
	assert_true(solo_leader != "", "found candidate solo leader for minor sect")
	var minor_sid: String = s.db.add("sects", {
		"name": "Cô Độc Tiểu Phái",
		"kind": "minor",
		"status": "active",
		"alignment": "chinh",
		"hq_place_id": hq_place,
		"leader_id": solo_leader,
		"members": [solo_leader],
		"treasury": 500.0,
		"levels": {"military": 1},
		"dials": {"tax": 2, "expansion": 2, "openness": 2, "war_readiness": 2, "recruitment": 2},
		"attitude": {},
		"grudge": {},
		"relation": {},
		"truce": {},
		"wars": [],
	})
	# Rebalance MoneyLedger books for the newly added minor sect's 500.0 treasury via mint so M stays exact.
	var minor_srec_init: Dictionary = s.db.get_record("sects", minor_sid)
	minor_srec_init["treasury"] = 0.0
	s.db.put("sects", minor_srec_init)
	assert_ok(s.god_mode_op("edit_sect_treasury", {"sect_id": minor_sid, "mode": "grant", "amount": 500.0}), "funded minor sect cleanly")

	s.db.sync_purse(solo_leader)
	var sl_rec: Dictionary = s.db.get_record("people", solo_leader)
	sl_rec["sect_id"] = minor_sid
	sl_rec["sect_rank"] = "tong_chu"
	sl_rec["realm_index"] = 0
	sl_rec["stage"] = 0
	sl_rec["vitality"] = 0.15
	s.db.put("people", sl_rec)
	s.builds.refresh_power(solo_leader)
	WorldLedgers.record_succession(s.db, minor_sid, {
		"leader_id": solo_leader,
		"leader_name": str(sl_rec.get("name", solo_leader)),
		"start_year": s.year,
		"start_season": s.season,
		"cause": "founded",
	})

	var duel_b: Dictionary = s.god_mode_op("force_duel", {
		"a_id": champion_id,
		"b_id": solo_leader,
		"lethal": true,
	})
	assert_ok(duel_b, "forced lethal duel killing solo minor sect master succeeded")
	assert_eq(str(duel_b.get("winner_id", "")), champion_id)
	assert_false(bool(s.db.peek_record("people", solo_leader).get("alive", true)), "solo minor sect master is dead")
	assert_true(absf(float(Dictionary(duel_b.get("conservation", {})).get("gap_w", 99.0))) < 1e-5, "minor sect duel |gap_w| < 1e-5")

	var minor_after: Dictionary = s.db.peek_record("sects", minor_sid)
	assert_eq(str(minor_after.get("leader_id", "")), "", "minor sect with no eligible heir clears leader_id cleanly")
	var dyn_minor: Array = Array(Dictionary(WorldLedgers.ensure(s.db).get("dynasties", {})).get(minor_sid, []))
	assert_true(dyn_minor.size() >= 1, "minor sect dynasty ledger exists")
	var last_minor_reign: Dictionary = dyn_minor[dyn_minor.size() - 1] as Dictionary
	assert_true(int(last_minor_reign.get("end_year", -1)) >= 0, "solo minor sect leader's reign closed cleanly in WorldLedgers.dynasties")

	var rep_b: Dictionary = s.replay_spectator_fight(str(duel_b.get("replay_id", "")))
	assert_ok(rep_b, "minor sect authoritative replay succeeded")
	assert_eq(str(rep_b.get("winner_id", "")), champion_id)


# --- 2. Sect Geopolitics & Pre-1250 Forced World Cycles (AC-OG-21, AC-OG-22) -----


func test_sect_geopolitics_and_pre_1250_forced_world_cycles() -> void:
	var s: GameSession = _make_god_session(2202, false)
	assert_eq(s.year, 1200, "starts at Year 1200 (strictly before Year 1250 natural cycle gate)")
	WorldLedgers.ensure(s.db)

	# Collect two distinct active sects (and a vassal sect, configuring a vassal relationship if needed).
	var active_sects: Array[Dictionary] = []
	for raw_sec in s.db.all("sects"):
		if raw_sec is Dictionary and str((raw_sec as Dictionary).get("status", "active")) == "active":
			active_sects.append(raw_sec as Dictionary)
	assert_true(active_sects.size() >= 3, "world has at least 3 active sects")

	var sid_a: String = str(active_sects[0].get("id", ""))
	var sid_b: String = str(active_sects[1].get("id", ""))
	var vassal_sid: String = ""
	var lord_sid: String = ""
	for sec_d in active_sects:
		var cand_l: String = str(sec_d.get("lord_id", "")).strip_edges()
		var cand_s: String = str(sec_d.get("id", ""))
		if cand_l != "" and cand_s != sid_a and cand_s != sid_b:
			var lrec: Dictionary = s.db.peek_record("sects", cand_l)
			if not lrec.is_empty() and str(lrec.get("status", "active")) == "active":
				vassal_sid = cand_s
				lord_sid = cand_l
				break
	if vassal_sid == "":
		vassal_sid = str(active_sects[2].get("id", ""))
		lord_sid = sid_a
		var vrec: Dictionary = s.db.get_record("sects", vassal_sid)
		vrec["lord_id"] = lord_sid
		vrec["loyalty"] = 60.0
		vrec["loyalty_state"] = "loyal"
		s.db.put("sects", vrec)

	# 1. set_relation -> "war": syncs w_wars, sect.wars, sect.relation, and WorldLedgers.wars.
	var r_war: Dictionary = s.god_mode_op("edit_sect_politics", {
		"action": "set_relation",
		"sect_id": sid_a,
		"other_sect_id": sid_b,
		"relation": "war",
	})
	assert_ok(r_war, "edit_sect_politics set_relation('war') succeeded")
	var sa: Dictionary = s.db.peek_record("sects", sid_a)
	var sb: Dictionary = s.db.peek_record("sects", sid_b)
	assert_true(Array(sa.get("wars", [])).has(sid_b), "sect_a.wars includes sect_b")
	assert_true(Array(sb.get("wars", [])).has(sid_a), "sect_b.wars includes sect_a")
	assert_eq(str(Dictionary(sa.get("relation", {})).get(sid_b, "")), "war")
	assert_eq(str(Dictionary(sb.get("relation", {})).get(sid_a, "")), "war")
	var w_wars_open: Array = Array(s.db.peek_record("world", SectPolitics.WARS).get("wars", []))
	var has_ab_war: bool = w_wars_open.any(
		func(w):
			return (
				w is Dictionary
				and (
					(str(w.get("a", "")) == sid_a and str(w.get("d", "")) == sid_b)
					or (str(w.get("a", "")) == sid_b and str(w.get("d", "")) == sid_a)
				)
			)
	)
	assert_true(has_ab_war, "world:w_wars tracks active war between sid_a and sid_b")
	var ledger_wars_open: Array = Array(WorldLedgers.ensure(s.db).get("wars", []))
	assert_true(ledger_wars_open.size() >= 1, "WorldLedgers.wars recorded opened war")

	# 2. set_relation -> "truce" and then "peace": closes war cleanly across all 4 stores.
	var r_truce: Dictionary = s.god_mode_op("edit_sect_politics", {
		"action": "set_relation",
		"sect_id": sid_a,
		"other_sect_id": sid_b,
		"relation": "truce",
		"truce_seasons": 16,
	})
	assert_ok(r_truce, "edit_sect_politics set_relation('truce') closed war cleanly")
	sa = s.db.peek_record("sects", sid_a)
	sb = s.db.peek_record("sects", sid_b)
	assert_false(Array(sa.get("wars", [])).has(sid_b), "sect_a.wars cleared after truce")
	assert_false(Array(sb.get("wars", [])).has(sid_a), "sect_b.wars cleared after truce")
	assert_eq(str(Dictionary(sa.get("relation", {})).get(sid_b, "")), "truce")
	assert_eq(str(Dictionary(sb.get("relation", {})).get(sid_a, "")), "truce")
	var w_wars_after_truce: Array = Array(s.db.peek_record("world", SectPolitics.WARS).get("wars", []))
	var still_ab_war: bool = w_wars_after_truce.any(
		func(w):
			return (
				w is Dictionary
				and (
					(str(w.get("a", "")) == sid_a and str(w.get("d", "")) == sid_b)
					or (str(w.get("a", "")) == sid_b and str(w.get("d", "")) == sid_a)
				)
			)
	)
	assert_false(still_ab_war, "world:w_wars cleared war between sid_a and sid_b")

	var r_peace: Dictionary = s.god_mode_op("edit_sect_politics", {
		"action": "set_relation",
		"sect_id": sid_a,
		"other_sect_id": sid_b,
		"relation": "peace",
	})
	assert_ok(r_peace, "edit_sect_politics set_relation('peace') succeeded")
	assert_eq(str(Dictionary(s.db.peek_record("sects", sid_a).get("relation", {})).get(sid_b, "")), "peace")

	# 3. set_vassal_loyalty (clamped 0..100) & force_rebellion.
	var r_loy: Dictionary = s.god_mode_op("edit_sect_politics", {
		"action": "set_vassal_loyalty",
		"sect_id": vassal_sid,
		"loyalty": -50.0,
	})
	assert_ok(r_loy, "set_vassal_loyalty(-50) succeeded clamped")
	assert_near(float(s.db.peek_record("sects", vassal_sid).get("loyalty", -1.0)), 0.0, 1e-5, "loyalty clamped to 0.0")

	var r_reb: Dictionary = s.god_mode_op("edit_sect_politics", {
		"action": "force_rebellion",
		"sect_id": vassal_sid,
	})
	assert_ok(r_reb, "force_rebellion succeeded")
	assert_true(Array(s.db.peek_record("sects", vassal_sid).get("wars", [])).has(lord_sid), "rebelling vassal at war with suzerain")
	assert_true(Array(s.db.peek_record("sects", lord_sid).get("wars", [])).has(vassal_sid), "suzerain at war with rebelling vassal")
	var iv_reb: String = str(r_reb.get("intervention_id", ""))
	var reb_evs: Array = s.db.find(
		"events",
		func(e):
			return (
				str(e.get("type", "")) == "vassal_rebellion"
				and str(Dictionary(e.get("data", {})).get("cause_ref", "")) == iv_reb
			)
	)
	assert_true(reb_evs.size() >= 1, "vassal_rebellion event stamped with cause_ref")

	# 4. force_succession via edit_sect_politics.
	var succ_pick: Dictionary = _find_sect_with_leader_and_heir(s.db)
	assert_false(succ_pick.is_empty(), "found sect with heir for force_succession")
	var succ_sid: String = str(succ_pick["sect_id"])
	var chosen_heir: String = str((succ_pick["heirs"] as Array)[0])
	var r_succ: Dictionary = s.god_mode_op("edit_sect_politics", {
		"action": "force_succession",
		"sect_id": succ_sid,
		"successor_id": chosen_heir,
	})
	assert_ok(r_succ, "edit_sect_politics force_succession succeeded")
	assert_eq(str(s.db.peek_record("sects", succ_sid).get("leader_id", "")), chosen_heir, "sect leader updated to chosen_heir")
	assert_eq(str(s.db.peek_record("people", chosen_heir).get("sect_rank", "")), "tong_chu", "chosen_heir promoted to tong_chu")

	# 5. trigger_world_cycle at Year 1200 (pre-1250!) -> advances via observer_step(), ticks, settles, expires cleanly!
	var rid: String = str(s.db.all("regions")[0].get("id", ""))
	assert_true(rid != "", "found region for forced world cycle")
	var r_cyc: Dictionary = s.god_mode_op("trigger_world_cycle", {
		"cycle_id": "beast_tide",
		"region_id": rid,
		"duration_seasons": 4,
	})
	assert_ok(r_cyc, "trigger_world_cycle('beast_tide') succeeded at Year 1200")
	var st_cyc0: Dictionary = s.db.peek_record("world", EvergreenWorldCycles.WORLD_STATE_ID)
	assert_true(Array(st_cyc0.get("active_cycles", [])).size() >= 1, "forced cycle active at Year 1200")

	# Step 8 seasons (Year 1200 -> Year 1202, strictly pre-1250) and confirm cycle ticks, settles, and expires cleanly.
	for _i in range(8):
		var step_r: Dictionary = s.observer_step()
		assert_ok(step_r, "observer_step during forced pre-1250 cycle succeeded")
	assert_true(s.year < 1250, "still strictly before Year 1250 (year=%d)" % s.year)
	var st_cyc1: Dictionary = s.db.peek_record("world", EvergreenWorldCycles.WORLD_STATE_ID)
	assert_true(Array(st_cyc1.get("active_cycles", [])).is_empty(), "pre-1250 forced cycle settled and expired cleanly")
	var final_gap: float = absf(float(MoneyLedger.new(s.db, null).season_check().gap))
	assert_true(final_gap < 1e-5, "conservation held after sect wars and pre-1250 cycle (|gap|=%.6f)" % final_gap)


# --- 3. Rolling Divine Checkpoints Metadata (AC-OG-26) ---------------------------


func test_rolling_divine_checkpoints_rotation_and_persistence() -> void:
	var s: GameSession = _make_god_session(2203, false)

	s.record_divine_checkpoint_meta("divine_checkpoint_1", {"year": 1200, "season": 0, "unix": 1001, "reason": "pre_first_op"})
	s.record_divine_checkpoint_meta("divine_checkpoint_2", {"year": 1200, "season": 1, "unix": 1002, "reason": "pre_lethal_duel"})
	s.record_divine_checkpoint_meta("divine_checkpoint_3", {"year": 1200, "season": 2, "unix": 1003, "reason": "pre_war"})

	var cps1: Array = Array(s.observer_state().get("divine_checkpoints", []))
	assert_eq(cps1.size(), 3, "3 rolling checkpoints recorded")
	assert_eq(str((cps1[0] as Dictionary).get("slot", "")), "divine_checkpoint_1")
	assert_eq(str((cps1[2] as Dictionary).get("slot", "")), "divine_checkpoint_3")

	# Updating an existing slot rotates it to newest without exceeding cap=3 or duplicating.
	s.record_divine_checkpoint_meta("divine_checkpoint_1", {"year": 1201, "season": 0, "unix": 1004, "reason": "overwrite_slot_1"})
	var cps2: Array = Array(s.observer_state().get("divine_checkpoints", []))
	assert_eq(cps2.size(), 3, "re-recording slot 1 keeps exact cap=3")
	assert_eq(str((cps2[0] as Dictionary).get("slot", "")), "divine_checkpoint_2")
	assert_eq(str((cps2[1] as Dictionary).get("slot", "")), "divine_checkpoint_3")
	assert_eq(str((cps2[2] as Dictionary).get("slot", "")), "divine_checkpoint_1")
	assert_eq(str((cps2[2] as Dictionary).get("reason", "")), "overwrite_slot_1")

	# Adding a 4th distinct slot evicts oldest (divine_checkpoint_2) FIFO without unbounded growth.
	s.record_divine_checkpoint_meta("divine_checkpoint_4", {"year": 1201, "season": 1, "unix": 1005, "reason": "fifo_roll"})
	var cps3: Array = Array(s.observer_state().get("divine_checkpoints", []))
	assert_eq(cps3.size(), 3, "cap=3 strictly enforced against unbounded growth")
	assert_eq(str((cps3[0] as Dictionary).get("slot", "")), "divine_checkpoint_3")
	assert_eq(str((cps3[1] as Dictionary).get("slot", "")), "divine_checkpoint_1")
	assert_eq(str((cps3[2] as Dictionary).get("slot", "")), "divine_checkpoint_4")

	# Save/load roundtrip preserves rolling checkpoints metadata intact.
	var snap: Dictionary = JSON.parse_string(JSON.stringify(s.to_dict()))
	var gd: GameData = s.gd
	var s_reloaded := GameSession.new(gd, null, TestFixtures.tree(), CodexStore.new(""), AchievementStore.new(""))
	s_reloaded.ratings_background = false
	track_session(s_reloaded)
	assert_ok(s_reloaded.load_dict(snap), "reloaded session with divine checkpoints")
	var cps_reloaded: Array = Array(s_reloaded.observer_state().get("divine_checkpoints", []))
	assert_eq(cps_reloaded.size(), 3, "3 checkpoints persisted across save/load")
	assert_eq(str((cps_reloaded[2] as Dictionary).get("slot", "")), "divine_checkpoint_4")
