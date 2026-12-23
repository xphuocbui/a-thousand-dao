extends DaoTestSuite
## Cycle 15 Lane C15-2 regression tests:
## 1. Stale `last_divine_checkpoint_meta` cleared across `rollback_last_divine_checkpoint()` and
##    `load_dict()` so normal-path (`force=false`) divine checkpoints are never locked out.
## 2. Destructive world-altering story seeds in `GameSession.DESTRUCTIVE_DECREE_REASONS` bypass
##    the 4-season cooldown and set `forced_destructive == true`.
## 3. `release_transient_caches()` resets pacing cooldowns and checkpoint caches cleanly.
## 4. `observer_pacing_helper` enforces `AC-OG-30` spacing and drought relief across `0`/`4`/`16`
##    watched tiers without weakening `real_era_shifts_only` or altering `large` (`16`-watched).

const _Pacing := preload("res://src/gameplay/session/observer_pacing_helper.gd")

static var _gd_cached: GameData = null


static func _gd() -> GameData:
	if _gd_cached == null:
		var gd: GameData = TestFixtures.small_game_data()
		_gd_cached = gd
	return _gd_cached


func _make_observer_session(seed_v: int = 15201) -> GameSession:
	var s := GameSession.new(_gd(), null, TestFixtures.tree())
	track_session(s)
	s.ratings_background = false
	var r: Dictionary = s.new_game_with_world(
		seed_v, {"start_mode": "observer"}, TestFixtures.cached_small_world(seed_v, false), "observer"
	)
	assert_true(bool(r.get("ok", false)), "observer session booted cleanly")
	assert_true(bool(s.enable_sandbox_mode().get("ok", false)), "sandbox enabled")
	return s


func _first_living_npc(s: GameSession) -> String:
	var tbl: Dictionary = s.db.table_view("people")
	var pids: Array[String] = []
	for k in tbl.keys():
		var p: Dictionary = tbl[k] as Dictionary
		if bool(p.get("alive", true)) and not bool(p.get("is_beast", false)):
			pids.append(str(k))
	pids.sort()
	return pids[0] if not pids.is_empty() else ""


func _cleanup_slots(saves_dir: String, slots: Array[String]) -> void:
	var store := SaveStore.new(saves_dir)
	for sl in slots:
		if sl != "":
			store.delete(sl)


func test_c15_rollback_clears_stale_checkpoint_meta_and_re_enables_normal_checkpoint() -> void:
	var s: GameSession = _make_observer_session(15211)
	var tmp_saves := "user://saves_test_c15_rb_%d" % OS.get_process_id()
	var slots: Array[String] = []
	var pre_hash: String = s.compute_state_hash()

	var cp1: Dictionary = s.create_divine_checkpoint(tmp_saves, "Grant Stones", "grant_stones", false, 1000)
	assert_true(bool(cp1.get("ok", false)) and bool(cp1.get("created", false)), "cp1 created on normal path")
	slots.append(str(Dictionary(cp1.get("checkpoint", {})).get("slot", "")))

	var cp_skip: Dictionary = s.create_divine_checkpoint(tmp_saves, "Shift Land Qi", "shift_land_qi", false, 1001)
	assert_false(bool(cp_skip.get("created", true)), "cooldown still skips same-season non-destructive decree")
	assert_true(bool(cp_skip.get("skipped_cooldown", false)), "skipped_cooldown flagged before rollback")

	var pid: String = _first_living_npc(s)
	assert_true(bool(s.god_mode_op("grant_stones", {"target_id": pid, "amount": 5000}).get("ok", false)), "decree applied")
	assert_true(s.compute_state_hash() != pre_hash, "state mutated after decree")

	var rb: Dictionary = s.rollback_last_divine_checkpoint(tmp_saves)
	assert_true(bool(rb.get("ok", false)) and bool(rb.get("hash_matched", false)), "rollback succeeded with exact hash")
	assert_eq(str(rb.get("state_hash", "")), pre_hash, "rollback restored pre-decree hash")
	assert_true(s.last_divine_checkpoint_meta.is_empty(), "rollback cleared stale last_divine_checkpoint_meta")
	assert_true(s.get_latest_divine_checkpoint_meta().is_empty(), "get_latest_divine_checkpoint_meta empty after rolling back first cp")

	var cp2: Dictionary = s.create_divine_checkpoint(tmp_saves, "Drain Stones", "drain_stones", false, 1002)
	assert_true(bool(cp2.get("ok", false)) and bool(cp2.get("created", false)), "immediate normal-path checkpoint succeeds after rollback")
	assert_false(bool(cp2.get("skipped_cooldown", true)), "skipped_cooldown is false after rollback")
	slots.append(str(Dictionary(cp2.get("checkpoint", {})).get("slot", "")))

	_cleanup_slots(tmp_saves, slots)


func test_c15_load_dict_refreshes_checkpoint_meta_without_leaking_prior_world() -> void:
	var s_a: GameSession = _make_observer_session(15221)
	var s_b: GameSession = _make_observer_session(15222)
	var tmp_saves := "user://saves_test_c15_ld_%d" % OS.get_process_id()
	var slots: Array[String] = []

	var baseline_a: Dictionary = s_a.to_dict(true)
	var cp_a: Dictionary = s_a.create_divine_checkpoint(tmp_saves, "Grant Stones A", "grant_stones", false, 2000)
	assert_true(bool(cp_a.get("created", false)), "cp_a created")
	var slot_a: String = str(Dictionary(cp_a.get("checkpoint", {})).get("slot", ""))
	slots.append(slot_a)

	# Loading a clean baseline snapshot onto the reused session clears previous cooldown metadata.
	var ld_base: Dictionary = s_a.load_dict(baseline_a, false, true)
	assert_true(bool(ld_base.get("ok", false)), "baseline_a loaded")
	assert_true(s_a.last_divine_checkpoint_meta.is_empty(), "load_dict cleared stale checkpoint meta from baseline")
	var cp_a2: Dictionary = s_a.create_divine_checkpoint(tmp_saves, "Shift Land Qi A2", "shift_land_qi", false, 2001)
	assert_true(bool(cp_a2.get("created", false)), "normal-path checkpoint succeeds after loading baseline snapshot")
	var slot_a2: String = str(Dictionary(cp_a2.get("checkpoint", {})).get("slot", ""))
	slots.append(slot_a2)

	# Loading another world that has its own checkpoint refreshes meta to World B's checkpoint (never leaks A's).
	s_b.year += 2
	var cp_b: Dictionary = s_b.create_divine_checkpoint(tmp_saves, "Bless Bloodline B", "bless_bloodline", false, 2500)
	assert_true(bool(cp_b.get("created", false)), "cp_b created")
	var slot_b: String = str(Dictionary(cp_b.get("checkpoint", {})).get("slot", ""))
	slots.append(slot_b)
	var snap_b: Dictionary = s_b.to_dict(true)

	var ld_b: Dictionary = s_a.load_dict(snap_b, false, true)
	assert_true(bool(ld_b.get("ok", false)), "snap_b loaded onto reused s_a")
	assert_eq(str(s_a.last_divine_checkpoint_meta.get("slot", "")), slot_b, "reused session adopted World B checkpoint slot")
	assert_eq(str(s_a.last_divine_checkpoint_meta.get("decree_label", "")), "Bless Bloodline B", "reused session adopted World B decree label")
	assert_true(str(s_a.last_divine_checkpoint_meta.get("slot", "")) != slot_a2, "prior World A slot did not leak")

	# Failed load_dict MUST NOT clear valid current checkpoint metadata.
	var bad_ld: Dictionary = s_a.load_dict({"corrupt": true})
	assert_false(bool(bad_ld.get("ok", true)), "corrupt load_dict rejected")
	assert_eq(str(s_a.last_divine_checkpoint_meta.get("slot", "")), slot_b, "failed load_dict preserved checkpoint meta")

	_cleanup_slots(tmp_saves, slots)


func test_c15_destructive_story_seeds_bypass_cooldown() -> void:
	var s: GameSession = _make_observer_session(15231)
	var tmp_saves := "user://saves_test_c15_ds_%d" % OS.get_process_id()
	var slots: Array[String] = []

	var cp1: Dictionary = s.create_divine_checkpoint(tmp_saves, "Grant Stones", "grant_stones", false, 3000)
	assert_true(bool(cp1.get("created", false)), "initial checkpoint created")
	slots.append(str(Dictionary(cp1.get("checkpoint", {})).get("slot", "")))

	var benign: Dictionary = s.create_divine_checkpoint(tmp_saves, "Anoint Underdog", "anoint_underdog", false, 3001)
	assert_false(bool(benign.get("created", true)), "benign story seed still respects 4-season cooldown")
	assert_true(bool(benign.get("skipped_cooldown", false)), "benign story seed emits skipped_cooldown")

	for seed_id in [
		"shatter_the_hegemon",
		"age_of_cataclysm",
		"spark_great_war",
		"spark_coalition",
		"heavenly_tribulation_storm",
	]:
		assert_true(GameSession.DESTRUCTIVE_DECREE_REASONS.has(seed_id), "%s listed in DESTRUCTIVE_DECREE_REASONS" % seed_id)
		var cp_s: Dictionary = s.create_divine_checkpoint(tmp_saves, seed_id, seed_id, false, 3002)
		assert_true(bool(cp_s.get("ok", false)) and bool(cp_s.get("created", false)), "%s bypasses cooldown" % seed_id)
		assert_false(bool(cp_s.get("skipped_cooldown", true)), "%s does not set skipped_cooldown" % seed_id)
		assert_true(bool(cp_s.get("forced_destructive", false)), "%s sets forced_destructive == true" % seed_id)
		slots.append(str(Dictionary(cp_s.get("checkpoint", {})).get("slot", "")))

	_cleanup_slots(tmp_saves, slots)


func test_c15_release_transient_caches_clears_pacing_and_checkpoint_caches() -> void:
	var s: GameSession = _make_observer_session(15241)
	s._read_cache["k"] = 123
	s._ap_cat_cache["k"] = 456
	s._last_story_auto_pause_season = 4900
	s._last_story_trigger_pause_season = {"watched_npc_duel": 4900}
	s.last_divine_checkpoint_meta = {"slot": "divine_checkpoint_fake_1"}
	s._divine_checkpoint_uid = "deadbeef"

	s.release_transient_caches()

	assert_true(s._read_cache.is_empty(), "_read_cache cleared")
	assert_true(s._ap_cat_cache.is_empty(), "_ap_cat_cache cleared")
	assert_eq(s._last_story_auto_pause_season, -99999, "_last_story_auto_pause_season reset")
	assert_true(s._last_story_trigger_pause_season.is_empty(), "_last_story_trigger_pause_season cleared")
	assert_true(s.last_divine_checkpoint_meta.is_empty(), "last_divine_checkpoint_meta cleared")
	assert_eq(s._divine_checkpoint_uid, "", "_divine_checkpoint_uid cleared")


func test_c15_observer_pacing_helper_tiers_drought_and_real_era_shifts_only() -> void:
	var obs_cfg: Dictionary = _gd().observer_mode()
	var story_preset: Dictionary = Dictionary(Dictionary(obs_cfg.get("presets", {})).get("story", {}))
	var sf: Dictionary = Dictionary(obs_cfg.get("story_filters", {}))
	assert_false(bool(story_preset.get("world_catastrophe_or_cycle", true)), "story preset keeps world_catastrophe_or_cycle=false")
	assert_true(bool(sf.get("real_era_shifts_only", false)), "real_era_shifts_only stays true")

	# zero (0-watched): drought catastrophe unlocks at >= 68 seasons (opening & post-pause).
	assert_false(_Pacing.allows_zero_drought_catastrophe(true, {}, 0, "world_catastrophe_or_cycle", 4867, -1, sf, 4800), "0-w opening blocked at 67s")
	assert_true(_Pacing.allows_zero_drought_catastrophe(true, {}, 0, "world_catastrophe_or_cycle", 4868, -1, sf, 4800), "0-w opening unlocked at 68s")
	assert_false(_Pacing.allows_zero_drought_catastrophe(true, {"world_catastrophe_or_cycle": false}, 0, "world_catastrophe_or_cycle", 5000, 4800, sf, 4800), "0-w respects explicit user override")

	# small (4-watched): catastrophe drought unlocks only at >= 48 seasons.
	assert_false(_Pacing.allows_zero_drought_catastrophe(true, {}, 4, "world_catastrophe_or_cycle", 4847, 4800, sf, 4800), "4-w blocked at 47s")
	assert_true(_Pacing.allows_zero_drought_catastrophe(true, {}, 4, "world_catastrophe_or_cycle", 4848, 4800, sf, 4800), "4-w unlocked at 48s")
	assert_false(_Pacing.allows_zero_drought_catastrophe(true, {"world_catastrophe_or_cycle": false}, 4, "world_catastrophe_or_cycle", 5000, 4800, sf, 4800), "4-w respects explicit user override")

	# large (16-watched): NEVER unlocks drought catastrophes.
	assert_false(_Pacing.allows_zero_drought_catastrophe(true, {}, 16, "world_catastrophe_or_cycle", 5200, 4800, sf, 4800), "16-w never unlocks drought catastrophe")

	# small spacing: normal gap=14 / global=12, drought (>=16s) relaxes to gap=2 / per_trig=4; era_shift always passes.
	var duel_m := [{"trigger_key": "watched_npc_duel", "priority": 2}]
	var death_m := [{"trigger_key": "watched_npc_death", "priority": 1}]
	var era_m := [{"trigger_key": "era_shift", "priority": 14}]
	assert_true(_Pacing.filter_story_matches(duel_m, 4, 4813, 4800, {"watched_npc_duel": 4800}, sf).is_empty(), "4-w duel suppressed at 13s < 14s")
	assert_true(_Pacing.filter_story_matches(death_m, 4, 4811, 4800, {}, sf).is_empty(), "4-w death suppressed at 11s < 12s global gap")
	assert_eq(_Pacing.filter_story_matches(duel_m, 4, 4816, 4800, {"watched_npc_duel": 4800}, sf).size(), 1, "4-w duel unlocked in drought at 16s")
	assert_eq(_Pacing.filter_story_matches(era_m, 4, 4801, 4800, {}, sf).size(), 1, "era_shift always bypasses spacing")

	# large (16-watched) spacing stays unchanged (min_gap=6, global=5, death=4).
	assert_true(_Pacing.filter_story_matches(duel_m, 16, 4805, 4800, {}, sf).is_empty(), "16-w duel suppressed at 5s < 6s")
	assert_eq(_Pacing.filter_story_matches(duel_m, 16, 4806, 4800, {}, sf).size(), 1, "16-w duel allowed at 6s")
	assert_true(_Pacing.filter_story_matches(death_m, 16, 4804, 4800, {}, sf).is_empty(), "16-w death suppressed at 4s < 5s global gap")
	assert_eq(_Pacing.filter_story_matches(death_m, 16, 4805, 4800, {}, sf).size(), 1, "16-w death allowed at 5s")

	# real_era_shifts_only still suppresses periodic era_* news and allows genuine dynamic_era_shift.
	var s: GameSession = _make_observer_session(15251)
	var periodic_ev := {"id": "e_c15_p", "type": "era_dao_congress", "people": [], "data": {}}
	var real_ev := {"id": "e_c15_r", "type": "dynamic_era_shift", "people": [], "data": {"prev_era_id": "a", "era_id": "b"}}
	assert_false(bool(s._collect_observer_auto_pause([periodic_ev], {"preset": "story"}, {}, s.season_index()).get("pause_triggered", true)), "periodic era_dao_congress suppressed under story preset")
	assert_true(bool(s._collect_observer_auto_pause([real_ev], {"preset": "story"}, {}, s.season_index()).get("pause_triggered", false)), "real dynamic_era_shift triggers under story preset")
