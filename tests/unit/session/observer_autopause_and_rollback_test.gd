extends DaoTestSuite
## Cycle 2 Lane C2-D: Smart Auto-Pause Overhaul (Backlog #8) & God Mode One-Click Rollback +
## Dead Config Key Fix (Backlog #10) unit & UI integration tests.
##
## Covers:
## 1. `watched_betrayal` and `watched_milestone` auto-pause triggers fire cleanly for watched
##    cultivators (enabled by default in `story`/`everything`, off in `quiet`, exposed in
##    `ObserverWatchlistPopover` with symmetric EN/VI L10n keys).
## 2. Noisy rank-6 flapping (`great_power_shift` with `is_major = false` or routine `top6_enter` /
##    `top6_exit` / `sect_promoted`) and passive faded ties (`tie_end` with `reason = "faded"` or
##    `reason = "timeout"`) NEVER auto-pause, while major shifts (`is_major = true` or `kind` in
##    `{"hegemon_changed", "sect_shattered", "sect_schism"}`) DO auto-pause.
## 3. Divine checkpoint cooldown reads `caps.divine_checkpoint_min_interval_sec` from
##    `assets/data/observer_mode.json` (with fallback to `god_mode.checkpoint_min_interval_sec`),
##    emits explicit cooldown warning when skipped within interval, and One-Click Rollback
##    restores an exact bit-identical `state_hash` cleanly.

const _MapScreen := preload("res://src/ui/greybox/map_screen.gd")
const _GodModeDrawer := preload("res://src/ui/windows/god_mode_drawer.gd")
const _WatchlistPopover := preload("res://src/ui/hud/observer_watchlist_popover.gd")

static var _headless_gd_cached: GameData = null


static func _make_gd() -> GameData:
	if _headless_gd_cached == null:
		var gd: GameData = TestFixtures.clone_game_data(["ui_hud"], TestFixtures.small_game_data())
		var hud_cfg: Dictionary = gd.file("ui_hud")
		var gb: Dictionary = Dictionary(hud_cfg.get("greybox", {})).duplicate(true)
		for k in ["far_layer", "near_layer", "place_sprites", "near_hi", "provinces_file", "province_ids_file"]:
			gb[k] = ""
		gb["terrain_shader"] = {}
		gb["alive"] = {}
		hud_cfg["greybox"] = gb
		gd.freeze()
		_headless_gd_cached = gd
	return _headless_gd_cached


func _make_observer_session(seed_v: int = 5201) -> GameSession:
	var gd: GameData = _make_gd()
	var s := GameSession.new(gd, null, TestFixtures.tree())
	track_session(s)
	s.ratings_background = false
	var r: Dictionary = s.new_game_with_world(
		seed_v, {"start_mode": "observer"}, TestFixtures.cached_small_world(seed_v, false), "observer"
	)
	assert_true(bool(r.get("ok", false)), "observer session booted cleanly")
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


func test_watched_betrayal_and_milestone_autopause_fire_cleanly_and_expose_ui_toggles() -> void:
	var s: GameSession = _make_observer_session(5201)
	var pid: String = _first_living_npc(s)
	assert_true(pid != "", "found living cultivator")
	var wr: Dictionary = s.observer_set_watch("npc", pid, true, 2)
	assert_true(bool(wr.get("ok", false)), "watched cultivator pinned at 2 stars")

	# 1. Watched betrayal (direct betrayal event, betrayed tie_end, mentor_betrayal climax)
	var ev_betrayal := {
		"id": "ev_betray_1",
		"type": "betrayal",
		"year": s.year,
		"season": s.season,
		"people": [pid],
		"places": [],
		"sects": [],
		"data": {"betrayed": pid, "betrayer": "npc_other"},
	}
	var ap_b_on: Dictionary = s._collect_observer_auto_pause([ev_betrayal], {"preset": "story"}, {}, s.season_index())
	assert_true(bool(ap_b_on.get("pause_triggered", false)), "watched_betrayal pauses by default under story preset")
	var b_rows: Array = Array(Dictionary(ap_b_on.get("pause_banner", {})).get("rows", []))
	assert_eq(b_rows.size(), 1)
	assert_eq(str((b_rows[0] as Dictionary).get("trigger_key", "")), "watched_betrayal")

	var ev_tie_betray := {
		"id": "ev_tie_betray_1",
		"type": "tie_end",
		"year": s.year,
		"season": s.season,
		"people": [pid],
		"places": [],
		"sects": [],
		"data": {"reason": "betrayed", "betrayed": true},
	}
	var ap_tb: Dictionary = s._collect_observer_auto_pause([ev_tie_betray], {"preset": "story"}, {}, s.season_index())
	assert_true(bool(ap_tb.get("pause_triggered", false)), "tie_end(reason=betrayed) triggers watched_betrayal auto-pause")
	assert_eq(
		str((Array(Dictionary(ap_tb.get("pause_banner", {})).get("rows", []))[0] as Dictionary).get("trigger_key", "")),
		"watched_betrayal"
	)

	var ap_b_off: Dictionary = s._collect_observer_auto_pause(
		[ev_betrayal], {"preset": "story", "watched_betrayal": false}, {}, s.season_index()
	)
	assert_false(bool(ap_b_off.get("pause_triggered", true)), "watched_betrayal respects toggle off")

	var ap_b_quiet: Dictionary = s._collect_observer_auto_pause([ev_betrayal], {"preset": "quiet"}, {}, s.season_index())
	assert_false(bool(ap_b_quiet.get("pause_triggered", true)), "watched_betrayal defaults off in quiet preset")

	# 2. Watched milestone completion / climax
	var ev_milestone := {
		"id": "ev_ms_done_1",
		"type": "milestone_outcome",
		"year": s.year,
		"season": s.season,
		"people": [pid],
		"places": [],
		"sects": [],
		"data": {"kind": "forge_signature_art_or_relic", "outcome": "succeeded"},
	}
	var ap_m_on: Dictionary = s._collect_observer_auto_pause([ev_milestone], {"preset": "story"}, {}, s.season_index())
	assert_true(bool(ap_m_on.get("pause_triggered", false)), "watched_milestone pauses by default under story preset")
	var m_rows: Array = Array(Dictionary(ap_m_on.get("pause_banner", {})).get("rows", []))
	assert_eq(m_rows.size(), 1)
	assert_eq(str((m_rows[0] as Dictionary).get("trigger_key", "")), "watched_milestone")

	var ap_m_off: Dictionary = s._collect_observer_auto_pause(
		[ev_milestone], {"preset": "story", "watched_milestone": false}, {}, s.season_index()
	)
	assert_false(bool(ap_m_off.get("pause_triggered", true)), "watched_milestone respects toggle off")

	# 3. ObserverWatchlistPopover exposes the new toggles cleanly in EN and VI
	var pop: PopupPanel = auto_free(_WatchlistPopover.new())
	add_child(pop)
	var loc_en := Loc.new()
	loc_en.set_locale("en")
	pop.call(&"setup", loc_en)
	pop.call(&"select_tab", _WatchlistPopover.TAB_AUTO_PAUSE)
	var cb_b: CheckBox = pop.find_child("Trig_watched_betrayal", true, false) as CheckBox
	var cb_m: CheckBox = pop.find_child("Trig_watched_milestone", true, false) as CheckBox
	assert_true(cb_b != null and cb_m != null, "Observer Auto-Pause UI exposes watched_betrayal & watched_milestone toggles")
	assert_true(cb_b.button_pressed and cb_m.button_pressed, "both triggers default enabled in Story preset")
	assert_eq(cb_b.text, "Watched cultivator betrayal")
	assert_eq(cb_m.text, "Watched personal milestone climax")

	var loc_vi := Loc.new()
	loc_vi.set_locale("vi")
	pop.call(&"setup", loc_vi)
	pop.call(&"select_tab", _WatchlistPopover.TAB_AUTO_PAUSE)
	cb_b = pop.find_child("Trig_watched_betrayal", true, false) as CheckBox
	cb_m = pop.find_child("Trig_watched_milestone", true, false) as CheckBox
	assert_true(cb_b != null and cb_b.text.contains("phản bội"), "VI betrayal toggle localized cleanly: %s" % (cb_b.text if cb_b else "null"))
	assert_true(cb_m != null and cb_m.text.contains("Hoài bão"), "VI milestone toggle localized cleanly: %s" % (cb_m.text if cb_m else "null"))


func test_rank6_flap_and_faded_ties_never_autopause_while_major_shifts_do() -> void:
	var s: GameSession = _make_observer_session(5203)
	var pid: String = _first_living_npc(s)
	s.observer_set_watch("npc", pid, true, 2)

	# 1. Minor rank-6 swaps (is_major = false or absent on top6_enter/top6_exit/sect_promoted) NEVER pause
	var noisy_shifts := [
		{"id": "ev_r6_enter", "type": "great_power_shift", "year": s.year, "season": s.season, "people": [], "places": [], "sects": ["s_a"], "data": {"sect_id": "s_a", "kind": "top6_enter", "rank": 6, "is_top6": true, "is_major": false}},
		{"id": "ev_r6_exit", "type": "great_power_shift", "year": s.year, "season": s.season, "people": [], "places": [], "sects": ["s_b"], "data": {"sect_id": "s_b", "shift_kind": "top6_exit", "rank": 7, "was_top6": true}},
		{"id": "ev_r6_prom", "type": "great_power_shift", "year": s.year, "season": s.season, "people": [], "places": [], "sects": ["s_c"], "data": {"sect_id": "s_c", "kind": "sect_promoted", "rank": 6, "is_major": false}},
	]
	for ev_noise in noisy_shifts:
		var ap_n: Dictionary = s._collect_observer_auto_pause([ev_noise], {"preset": "everything"}, {}, s.season_index())
		assert_false(
			bool(ap_n.get("pause_triggered", true)),
			"noisy rank-6 shift '%s' must NOT auto-pause" % str(ev_noise["id"])
		)

	# 2. Major great_power_shift (is_major=true OR kind in hegemon_changed / sect_shattered / sect_schism) DOES pause
	var major_shifts := [
		{"id": "ev_maj_flag", "type": "great_power_shift", "year": s.year, "season": s.season, "people": [], "places": [], "sects": ["s_a"], "data": {"sect_id": "s_a", "kind": "rank_shift", "is_major": true}},
		{"id": "ev_maj_heg", "type": "great_power_shift", "year": s.year, "season": s.season, "people": [], "places": [], "sects": ["s_a"], "data": {"sect_id": "s_a", "kind": "hegemon_changed"}},
		{"id": "ev_maj_shat", "type": "great_power_shift", "year": s.year, "season": s.season, "people": [], "places": [], "sects": ["s_a"], "data": {"sect_id": "s_a", "kind": "sect_shattered"}},
		{"id": "ev_maj_sch", "type": "great_power_shift", "year": s.year, "season": s.season, "people": [], "places": [], "sects": ["s_a"], "data": {"sect_id": "s_a", "kind": "sect_schism"}},
	]
	for ev_maj in major_shifts:
		var ap_m: Dictionary = s._collect_observer_auto_pause([ev_maj], {"preset": "story"}, {}, s.season_index())
		assert_true(
			bool(ap_m.get("pause_triggered", false)),
			"major great_power_shift '%s' MUST auto-pause" % str(ev_maj["id"])
		)

	# 3. Passive faded / timeout ties NEVER auto-pause even under everything preset
	var faded_ties := [
		{"id": "ev_tie_fade", "type": "tie_end", "year": s.year, "season": s.season, "people": [pid], "places": [], "sects": [], "data": {"reason": "faded"}},
		{"id": "ev_tie_timeout", "type": "tie_end", "year": s.year, "season": s.season, "people": [pid], "places": [], "sects": [], "data": {"reason": "timeout"}},
		{"id": "ev_tie_tkey_fade", "type": "tie_end", "year": s.year, "season": s.season, "people": [pid], "places": [], "sects": [], "data": {"text_key": "history.tie_end.faded"}},
	]
	for ev_ft in faded_ties:
		var ap_ft: Dictionary = s._collect_observer_auto_pause([ev_ft], {"preset": "everything"}, {}, s.season_index())
		assert_false(
			bool(ap_ft.get("pause_triggered", true)),
			"passive faded/timeout tie '%s' must NEVER auto-pause" % str(ev_ft["id"])
		)


func test_divine_checkpoint_config_cooldown_warning_and_bit_identical_rollback() -> void:
	var s: GameSession = _make_observer_session(5209)
	assert_true(bool(s.enable_sandbox_mode().get("ok", false)), "sandbox mode enabled")

	# 1. Config key fix: reads caps.divine_checkpoint_min_interval_sec (with fallback to god_mode.checkpoint_min_interval_sec)
	var real_cfg: Dictionary = s.gd.observer_mode()
	assert_eq(
		GameSession.resolve_divine_checkpoint_min_interval_sec(real_cfg),
		120,
		"reads real observer_mode.json caps.divine_checkpoint_min_interval_sec = 120"
	)
	assert_eq(
		GameSession.resolve_divine_checkpoint_min_interval_sec({"caps": {"divine_checkpoint_min_interval_sec": 75}, "god_mode": {"checkpoint_min_interval_sec": 999}}),
		75,
		"caps.divine_checkpoint_min_interval_sec takes precedence over legacy god_mode key"
	)
	assert_eq(
		GameSession.resolve_divine_checkpoint_min_interval_sec({"god_mode": {"checkpoint_min_interval_sec": 45}}),
		45,
		"falls back to god_mode.checkpoint_min_interval_sec when caps key absent"
	)

	# 2. Session-level checkpoint creation, cooldown skip detection, mutation, and bit-identical state_hash rollback
	var tmp_saves := "user://saves_test_c2d_rollback"
	var pre_hash: String = s.compute_state_hash()
	assert_true(pre_hash.length() == 64, "compute_state_hash returns 64-char SHA-256 hex digest")

	var cp1: Dictionary = s.create_divine_checkpoint(tmp_saves, "Grant Stones", "grant_stones", true, 10000)
	assert_true(bool(cp1.get("ok", false)) and bool(cp1.get("created", false)), "first divine checkpoint created")
	var cp1_meta: Dictionary = Dictionary(cp1.get("checkpoint", {}))
	var cp1_slot: String = str(cp1_meta.get("slot", ""))
	var cp1_path: String = str(cp1_meta.get("path", ""))
	assert_eq(str(cp1_meta.get("state_hash", "")), pre_hash, "checkpoint metadata records exact pre-decree state_hash")
	assert_true(
		cp1_slot.begins_with("divine_checkpoint_5209_") and cp1_slot.ends_with("_1"),
		"checkpoint slot is world-scoped: %s" % cp1_slot
	)
	assert_true(
		cp1_path.begins_with("user://") and not cp1_path.substr(7).contains(":/") and not cp1_path.contains("\\"),
		"checkpoint metadata stores ONLY portable user:// path (no OS username leak): %s" % cp1_path
	)
	assert_eq(str(cp1_meta.get("decree_label", "")), "Grant Stones", "checkpoint metadata records decree_label")

	# Second non-destructive decree within game-season cooldown (0 < 4 seasons elapsed) skips checkpoint cleanly
	# and emits explicit multi-decree rollback warning metadata.
	var cp2: Dictionary = s.create_divine_checkpoint(tmp_saves, "Shift Land Qi", "shift_land_qi", false, 10045)
	assert_true(bool(cp2.get("ok", false)), "cooldown check returns ok")
	assert_false(bool(cp2.get("created", true)), "second non-destructive decree within 4-season cooldown skips new checkpoint")
	assert_true(bool(cp2.get("skipped_cooldown", false)), "explicit skipped_cooldown flag emitted")
	assert_eq(int(cp2.get("cooldown_seasons", 0)), 4, "cooldown_seasons reports 4 from caps.divine_checkpoint_min_interval_seasons")
	assert_eq(str(cp2.get("will_also_undo_decree", "")), "Grant Stones", "will_also_undo_decree names prior decree")
	assert_eq(int(cp2.get("earliest_undone_year", -1)), s.year, "earliest_undone_year reports checkpoint year")
	assert_eq(int(cp2.get("cooldown_sec", 0)), 120, "legacy cooldown_sec still reports 120")
	assert_eq(
		str(Dictionary(cp2.get("active_checkpoint", {})).get("decree_label", "")),
		"Grant Stones",
		"active_checkpoint names the active rollback point"
	)

	# Destructive decrees (`shatter_sect`, `force_era_shift`) ALWAYS force a fresh checkpoint even inside cooldown!
	var cp_dest: Dictionary = s.create_divine_checkpoint(tmp_saves, "Shatter Sect", "shatter_sect", false, 10046)
	assert_true(bool(cp_dest.get("ok", false)) and bool(cp_dest.get("created", false)), "shatter_sect ALWAYS forces fresh checkpoint")
	assert_true(bool(cp_dest.get("forced_destructive", false)), "forced_destructive == true for shatter_sect")
	var cp_dest_slot: String = str(Dictionary(cp_dest.get("checkpoint", {})).get("slot", ""))
	if cp_dest_slot != "" and cp_dest_slot != cp1_slot:
		SaveStore.new(tmp_saves).delete(cp_dest_slot)
	# Re-restore cp1 as latest for the rollback hash assertion below.
	s.record_divine_checkpoint_meta(cp1_slot, cp1_meta)

	# Mutate the world via a real divine decree
	var pid: String = _first_living_npc(s)
	var op_res: Dictionary = s.god_mode_op("grant_stones", {"target_id": pid, "amount": 25000})
	assert_true(bool(op_res.get("ok", false)), "god_mode_op grant_stones succeeded")
	var mutated_hash: String = s.compute_state_hash()
	assert_true(mutated_hash != pre_hash, "state_hash changes after divine decree mutation")

	# Roll back and verify EXACT BIT-IDENTICAL state_hash restoration!
	var rb_res: Dictionary = s.rollback_last_divine_checkpoint(tmp_saves)
	assert_true(bool(rb_res.get("ok", false)), "rollback_last_divine_checkpoint succeeded")
	assert_true(bool(rb_res.get("hash_matched", false)), "hash_matched == true after rollback")
	assert_eq(str(rb_res.get("state_hash", "")), pre_hash, "rolled-back state_hash is bit-identical to pre-decree hash")
	assert_eq(s.compute_state_hash(), pre_hash, "live session compute_state_hash() matches pre-decree hash bit-for-bit")

	# Cleanup temporary save file
	SaveStore.new(tmp_saves).delete(cp1_slot)


func test_rollback_rejects_hash_mismatch_and_empty_hash_without_mutating_session() -> void:
	var s_a: GameSession = _make_observer_session(5221)
	var s_b: GameSession = _make_observer_session(5222)
	assert_true(bool(s_a.enable_sandbox_mode().get("ok", false)), "Game A sandbox enabled")
	assert_true(bool(s_b.enable_sandbox_mode().get("ok", false)), "Game B sandbox enabled")

	var tmp_saves := "user://saves_test_c2d_hash_guard"
	var cp_a: Dictionary = s_a.create_divine_checkpoint(tmp_saves, "Grant Stones", "grant_stones", true, 20000)
	assert_true(bool(cp_a.get("ok", false)) and bool(cp_a.get("created", false)), "Game A checkpoint created")
	var slot_a: String = str(Dictionary(cp_a.get("checkpoint", {})).get("slot", ""))
	assert_true(slot_a != "", "Game A slot recorded")

	# Mutate Game A so live state differs from checkpoint
	var pid_a: String = _first_living_npc(s_a)
	assert_true(bool(s_a.god_mode_op("grant_stones", {"target_id": pid_a, "amount": 50000}).get("ok", false)))
	var live_hash_before: String = s_a.compute_state_hash()

	# Simulate foreign timeline / overwritten slot by writing Game B's state into Game A's slot file
	var store := SaveStore.new(tmp_saves)
	assert_eq(store.write(slot_a, s_b.to_dict(false)), OK, "overwrote slot file with foreign world state")

	# 1. Rollback MUST reject hash mismatch BEFORE calling load_dict() — zero mutation to Game A!
	var bad_rb: Dictionary = s_a.rollback_last_divine_checkpoint(tmp_saves)
	assert_false(bool(bad_rb.get("ok", true)), "rollback rejected tampered/foreign checkpoint file")
	assert_false(bool(bad_rb.get("hash_matched", true)), "hash_matched == false on mismatch")
	assert_eq(str(bad_rb.get("reason", "")), "checkpoint_hash_mismatch", "returns explicit checkpoint_hash_mismatch reason")
	assert_eq(s_a.compute_state_hash(), live_hash_before, "live session state_hash is 100% unmutated after rejected rollback")

	# 2. Empty expected_state_hash MUST also be rejected cleanly with zero mutation!
	var cp_empty := Dictionary(cp_a.get("checkpoint", {})).duplicate(true)
	cp_empty["state_hash"] = ""
	s_a.record_divine_checkpoint_meta(slot_a, cp_empty)
	var live_hash_empty: String = s_a.compute_state_hash()
	var empty_rb: Dictionary = s_a.rollback_last_divine_checkpoint(tmp_saves)
	assert_false(bool(empty_rb.get("ok", true)), "rollback rejected missing/empty expected_state_hash")
	assert_false(bool(empty_rb.get("hash_matched", true)), "hash_matched == false when expected_state_hash is empty")
	assert_eq(str(empty_rb.get("reason", "")), "checkpoint_hash_missing", "returns explicit checkpoint_hash_missing reason")
	assert_eq(s_a.compute_state_hash(), live_hash_empty, "live session state_hash is 100% unmutated on empty hash rejection")

	store.delete(slot_a)


func test_per_world_checkpoint_slot_isolation_and_no_os_path_leak() -> void:
	# Even two worlds sharing the exact same seed MUST receive isolated checkpoint slots!
	var s_a: GameSession = _make_observer_session(5230)
	var s_b: GameSession = _make_observer_session(5230)
	assert_true(bool(s_a.enable_sandbox_mode().get("ok", false)))
	assert_true(bool(s_b.enable_sandbox_mode().get("ok", false)))

	var tmp_saves := "user://saves_test_c2d_isolation"
	var pre_hash_a: String = s_a.compute_state_hash()
	var cp_a: Dictionary = s_a.create_divine_checkpoint(tmp_saves, "Grant Stones", "grant_stones", true, 30000)
	assert_true(bool(cp_a.get("ok", false)) and bool(cp_a.get("created", false)))
	var meta_a: Dictionary = Dictionary(cp_a.get("checkpoint", {}))
	var slot_a: String = str(meta_a.get("slot", ""))
	var path_a: String = str(meta_a.get("path", ""))

	# Mutate Game B before its checkpoint so Game B writes distinct state
	var pid_b: String = _first_living_npc(s_b)
	assert_true(bool(s_b.god_mode_op("grant_stones", {"target_id": pid_b, "amount": 99999}).get("ok", false)))
	var cp_b: Dictionary = s_b.create_divine_checkpoint(tmp_saves, "Shatter Sect", "shatter_sect", true, 30001)
	assert_true(bool(cp_b.get("ok", false)) and bool(cp_b.get("created", false)))
	var meta_b: Dictionary = Dictionary(cp_b.get("checkpoint", {}))
	var slot_b: String = str(meta_b.get("slot", ""))
	var path_b: String = str(meta_b.get("path", ""))

	assert_true(slot_a != slot_b, "Game B MUST NOT share Game A's checkpoint slot (%s vs %s)" % [slot_a, slot_b])
	assert_true(path_a.begins_with("user://") and not path_a.substr(7).contains(":/") and not path_a.contains("\\"), "Game A stores portable user:// path: %s" % path_a)
	assert_true(path_b.begins_with("user://") and not path_b.substr(7).contains(":/") and not path_b.contains("\\"), "Game B stores portable user:// path: %s" % path_b)

	# Mutate Game A and verify Game A still rolls back bit-identically despite Game B saving in the same dir!
	var pid_a: String = _first_living_npc(s_a)
	assert_true(bool(s_a.god_mode_op("grant_stones", {"target_id": pid_a, "amount": 12345}).get("ok", false)))
	var rb_a: Dictionary = s_a.rollback_last_divine_checkpoint(tmp_saves)
	assert_true(bool(rb_a.get("ok", false)) and bool(rb_a.get("hash_matched", false)), "Game A rollback succeeds cleanly after Game B checkpoint")
	assert_eq(s_a.compute_state_hash(), pre_hash_a, "Game A restores exact pre-decree state_hash untouched by Game B")

	# Verify sanitize_divine_checkpoint_path never allows OS paths with usernames into persisted metadata
	s_a.record_divine_checkpoint_meta(slot_a, {"path": "C:/Users/secret_user/AppData/Roaming/Godot/saves/foo.json", "state_hash": pre_hash_a})
	var stored_p: String = str(s_a.get_latest_divine_checkpoint_meta().get("path", ""))
	assert_true(stored_p.begins_with("user://"), "persisted checkpoint path sanitized to user:// (got %s)" % stored_p)
	assert_false(stored_p.contains("secret_user"), "persisted checkpoint path never leaks OS username")

	var store := SaveStore.new(tmp_saves)
	store.delete(slot_a)
	store.delete(slot_b)


func test_watched_betrayal_catches_coloc_betrayal_and_ignores_coloc_duel() -> void:
	var s: GameSession = _make_observer_session(5235)
	var pid: String = _first_living_npc(s)
	assert_true(pid != "", "found living cultivator")
	assert_true(bool(s.observer_set_watch("npc", pid, true, 2).get("ok", false)), "watched cultivator pinned")

	# 1. Real co-located betrayal emitted by NpcColocationResolver (`type=npc_agency`, `prose.comp_id=coloc_betrayal`, `outcome=betrayal`)
	var ev_coloc_betrayal := {
		"id": "ev_coloc_bet_1",
		"type": "npc_agency",
		"year": s.year,
		"season": s.season,
		"people": [pid, "npc_other"],
		"places": [],
		"sects": [],
		"data": {
			"kind": "coloc_rivalry_spark",
			"a": pid,
			"b": "npc_other",
			"prose": {
				"comp_id": "coloc_betrayal",
				"slots": {"actor": "Actor", "target": "Target", "outcome": "betrayal"},
			},
		},
	}
	var ap_cb: Dictionary = s._collect_observer_auto_pause([ev_coloc_betrayal], {"preset": "story"}, {}, s.season_index())
	assert_true(bool(ap_cb.get("pause_triggered", false)), "watched coloc_betrayal (outcome=betrayal) triggers auto-pause")
	var cb_rows: Array = Array(Dictionary(ap_cb.get("pause_banner", {})).get("rows", []))
	assert_eq(cb_rows.size(), 1)
	assert_eq(str((cb_rows[0] as Dictionary).get("trigger_key", "")), "watched_betrayal")

	# 2. Direct data.kind == "coloc_betrayal" also triggers watched_betrayal
	var ev_coloc_kind := {
		"id": "ev_coloc_bet_2",
		"type": "npc_agency",
		"year": s.year,
		"season": s.season,
		"people": [pid],
		"places": [],
		"sects": [],
		"data": {"kind": "coloc_betrayal"},
	}
	var ap_ck: Dictionary = s._collect_observer_auto_pause([ev_coloc_kind], {"preset": "story"}, {}, s.season_index())
	assert_true(bool(ap_ck.get("pause_triggered", false)), "npc_agency with data.kind=coloc_betrayal triggers watched_betrayal")
	assert_eq(
		str((Array(Dictionary(ap_ck.get("pause_banner", {})).get("rows", []))[0] as Dictionary).get("trigger_key", "")),
		"watched_betrayal"
	)

	# 3. Routine coloc_duel and non-betrayal coloc_betrayal (grudge) MUST NOT fire watched_betrayal!
	var ev_coloc_duel := {
		"id": "ev_coloc_duel_1",
		"type": "npc_agency",
		"year": s.year,
		"season": s.season,
		"people": [pid, "npc_other"],
		"places": [],
		"sects": [],
		"data": {
			"kind": "coloc_duel",
			"prose": {"comp_id": "coloc_duel", "slots": {"outcome": "spar"}},
		},
	}
	var ap_duel: Dictionary = s._collect_observer_auto_pause([ev_coloc_duel], {"preset": "story"}, {}, s.season_index())
	assert_false(bool(ap_duel.get("pause_triggered", true)), "routine npc_agency coloc_duel must NOT fire watched_betrayal")

	var ev_coloc_grudge := {
		"id": "ev_coloc_grudge_1",
		"type": "npc_agency",
		"year": s.year,
		"season": s.season,
		"people": [pid, "npc_other"],
		"places": [],
		"sects": [],
		"data": {
			"kind": "coloc_rivalry_spark",
			"prose": {"comp_id": "coloc_betrayal", "slots": {"outcome": "grudge"}},
		},
	}
	var ap_grudge: Dictionary = s._collect_observer_auto_pause([ev_coloc_grudge], {"preset": "story"}, {}, s.season_index())
	assert_false(bool(ap_grudge.get("pause_triggered", true)), "coloc_betrayal with outcome=grudge must NOT fire watched_betrayal")


func test_map_screen_rollback_rejects_hash_mismatch_before_session_swap_and_notifies_busy() -> void:
	var s_orig: GameSession = _make_observer_session(5241)
	var s_fake: GameSession = _make_observer_session(5242)
	assert_true(bool(s_orig.enable_sandbox_mode().get("ok", false)))

	var ms: Control = _MapScreen.new()
	ms._args = PackedStringArray(["--ratings-off", "--windowed-run"])
	ms.gd = _make_gd()
	ms.session = s_orig
	ms.open_title_on_boot = false
	ms.size = Vector2(1280, 720)
	add_child(ms)
	ms._map.size = Vector2(1280, 720)
	for _i in 3:
		await get_tree().process_frame

	ms.open_god_drawer_tab("sculpt")
	await get_tree().process_frame
	var drawer: _GodModeDrawer = ms._god_drawer as _GodModeDrawer
	var orig_hash: String = s_orig.compute_state_hash()

	# 1. _on_rollback_checkpoint_done MUST reject hash_matched == false BEFORE _swap_session()!
	ms._on_rollback_checkpoint_done({
		"ok": true,
		"slot": "divine_checkpoint_5241_deadbeef_1",
		"checkpoint": {"slot": "divine_checkpoint_5241_deadbeef_1", "state_hash": orig_hash},
		"expected_state_hash": orig_hash,
		"state_hash": "0000000000000000000000000000000000000000000000000000000000000000",
		"hash_matched": false,
		"session": s_fake,
	})
	assert_true(ms.session == s_orig, "MapScreen MUST NOT swap session when hash_matched == false")
	assert_eq(ms.session.compute_state_hash(), orig_hash, "original session untouched after rejected rollback")
	assert_true(drawer._reply_is_error, "GodModeDrawer displays error state on hash mismatch")
	assert_true(
		drawer._reply_lbl.text.contains("different timeline") or drawer._reply_lbl.text.contains("overwritten"),
		"clear abort toast shown on hash mismatch: %s" % drawer._reply_lbl.text
	)

	# 2. _on_rollback_checkpoint_done MUST reject empty expected_state_hash BEFORE _swap_session()!
	var s_fake2: GameSession = _make_observer_session(5243)
	ms._on_rollback_checkpoint_done({
		"ok": true,
		"slot": "divine_checkpoint_5241_deadbeef_1",
		"checkpoint": {"slot": "divine_checkpoint_5241_deadbeef_1", "state_hash": ""},
		"expected_state_hash": "",
		"state_hash": orig_hash,
		"hash_matched": true,
		"session": s_fake2,
	})
	assert_true(ms.session == s_orig, "MapScreen MUST NOT swap session when expected_state_hash is empty")

	# 3. _load_divine_checkpoint_job rejects tampered checkpoint on disk before returning a session
	var tmp_slot: String = "divine_checkpoint_5241_tamper_1"
	var ms_store := SaveStore.new(ms._saves_dir())
	assert_eq(ms_store.write(tmp_slot, s_orig.to_dict(false)), OK)
	var job_bad: Dictionary = ms._load_divine_checkpoint_job(
		{"slot": tmp_slot, "path": "user://saves/%s.json" % tmp_slot, "state_hash": "ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff"},
		"en",
		true
	)
	assert_false(bool(job_bad.get("ok", true)), "_load_divine_checkpoint_job rejects hash mismatch")
	assert_false(bool(job_bad.get("hash_matched", true)), "_load_divine_checkpoint_job reports hash_matched == false")
	assert_true(job_bad.get("session") == null, "_load_divine_checkpoint_job returns null session on mismatch")
	ms_store.delete(tmp_slot)

	# 4. Clicking rollback while busy shows a brief localized notice instead of failing silently
	ms.turn.resolving = true
	var busy_ok: bool = ms.rollback_last_divine_checkpoint()
	assert_false(busy_ok, "rollback returns false while job is busy")
	assert_true(drawer._reply_is_error and drawer._reply_lbl.text.to_lower().contains("wait"), "busy rollback surfaces localized notice: %s" % drawer._reply_lbl.text)
	ms.turn.resolving = false

	# Teardown
	if ms.turn != null:
		ms.turn.cancel_and_join()
	ms._reap_shutdown_jobs(true)
	remove_child(ms)
	ms.free()


func test_god_mode_drawer_rollback_button_and_map_screen_cooldown_warning_ui() -> void:
	var s: GameSession = _make_observer_session(5213)
	assert_true(bool(s.enable_sandbox_mode().get("ok", false)), "sandbox mode enabled")

	var ms: Control = _MapScreen.new()
	ms._args = PackedStringArray(["--ratings-off", "--windowed-run"])
	ms.gd = _make_gd()
	ms.session = s
	ms.open_title_on_boot = false
	ms.size = Vector2(1280, 720)
	add_child(ms)
	ms._map.size = Vector2(1280, 720)
	for _i in 3:
		await get_tree().process_frame

	ms.open_god_drawer_tab("sculpt")
	await get_tree().process_frame
	var drawer: _GodModeDrawer = ms._god_drawer as _GodModeDrawer
	var rb_btn: Button = drawer.get_rollback_button()
	assert_true(rb_btn != null, "GodModeDrawer mounts one-click BtnRollbackDecree")
	assert_true(rb_btn.disabled, "BtnRollbackDecree starts disabled when no divine checkpoint exists")

	# Record a fresh divine checkpoint (simulating a just-saved checkpoint within cooldown)
	var now_u: int = int(Time.get_unix_time_from_system())
	var fake_cp := {
		"slot": "divine_checkpoint_1",
		"path": SaveStore.new(ms._saves_dir()).describe_path("divine_checkpoint_1"),
		"year": s.year,
		"season": s.season,
		"unix": now_u,
		"created_at_ms": Time.get_ticks_msec(),
		"reason": "shatter_sect",
		"decree_label": "Shatter Sect",
		"state_hash": s.compute_state_hash(),
	}
	s.record_divine_checkpoint_meta("divine_checkpoint_1", fake_cp)
	ms._last_divine_checkpoint_meta = fake_cp.duplicate(true)
	drawer.set_latest_checkpoint(fake_cp)
	assert_false(rb_btn.disabled, "BtnRollbackDecree enables once a divine checkpoint exists")
	assert_true(rb_btn.text.contains("Shatter Sect") and rb_btn.text.contains(str(s.year)), "BtnRollbackDecree displays year & decree label: %s" % rb_btn.text)

	# Busy lock disables rollback button cleanly
	drawer.set_busy(true)
	assert_true(rb_btn.disabled, "BtnRollbackDecree disables while busy")
	drawer.set_busy(false)
	assert_false(rb_btn.disabled, "BtnRollbackDecree re-enables when idle")

	# Second major decree within 120 s triggers explicit localized cooldown warning in MapScreen & GodModeDrawer
	var followup_ran := [false]
	ms._run_with_optional_divine_checkpoint(true, false, "force_duel", func() -> void: followup_ran[0] = true)
	assert_true(followup_ran[0], "decree followup executes cleanly even when checkpoint skipped by cooldown")
	var warn_info: Dictionary = ms.get_last_checkpoint_cooldown_warning()
	assert_eq(int(warn_info.get("cooldown_sec", 0)), 120, "MapScreen warning reads 120s from caps.divine_checkpoint_min_interval_sec")
	assert_true(str(warn_info.get("message", "")).contains("Shatter Sect"), "cooldown warning names active rollback point")
	var warn_banner: Control = drawer.find_child("CheckpointCooldownWarnBanner", true, false) as Control
	assert_true(warn_banner != null and warn_banner.visible, "GodModeDrawer displays visible cooldown warning banner")

	# Teardown
	if ms.turn != null:
		ms.turn.cancel_and_join()
	ms._reap_shutdown_jobs(true)
	remove_child(ms)
	ms.free()


func test_list_divine_checkpoints_3_rotating_slots_and_rollback_by_slot() -> void:
	var s: GameSession = _make_observer_session(5251)
	assert_true(bool(s.enable_sandbox_mode().get("ok", false)), "sandbox mode enabled")
	var pid: String = _first_living_npc(s)
	assert_true(pid != "", "found living cultivator")

	var tmp_saves := "user://saves_test_c3d_3slots"
	var store := SaveStore.new(tmp_saves)

	# 1. Create 3 distinct world-scoped rotating checkpoints past cooldown, mutating world between each
	var h1: String = s.compute_state_hash()
	var cp1: Dictionary = s.create_divine_checkpoint(tmp_saves, "Grant Stones", "grant_stones", true, 40000)
	assert_true(bool(cp1.get("ok", false)) and bool(cp1.get("created", false)), "slot 1 checkpoint created")
	var slot1_name: String = str(Dictionary(cp1.get("checkpoint", {})).get("slot", ""))
	assert_true(bool(s.god_mode_op("grant_stones", {"target_id": pid, "amount": 11000}).get("ok", false)))
	s.year += 3

	var h2: String = s.compute_state_hash()
	assert_true(h2 != h1, "state changed between slot 1 and slot 2")
	var cp2: Dictionary = s.create_divine_checkpoint(tmp_saves, "Shift Land Qi", "shift_land_qi", false, 40200)
	assert_true(bool(cp2.get("ok", false)) and bool(cp2.get("created", false)), "slot 2 checkpoint created")
	var slot2_name: String = str(Dictionary(cp2.get("checkpoint", {})).get("slot", ""))
	assert_true(bool(s.god_mode_op("grant_stones", {"target_id": pid, "amount": 22000}).get("ok", false)))
	s.year += 4

	var h3: String = s.compute_state_hash()
	assert_true(h3 != h2 and h3 != h1, "state changed between slot 2 and slot 3")
	var cp3: Dictionary = s.create_divine_checkpoint(tmp_saves, "Drop Relic Lure", "drop_relic_lure", false, 40400)
	assert_true(bool(cp3.get("ok", false)) and bool(cp3.get("created", false)), "slot 3 checkpoint created")
	var slot3_name: String = str(Dictionary(cp3.get("checkpoint", {})).get("slot", ""))
	assert_true(bool(s.god_mode_op("grant_stones", {"target_id": pid, "amount": 33000}).get("ok", false)))
	s.year += 5
	var h4: String = s.compute_state_hash()

	# 2. list_divine_checkpoints() returns all 3 valid world-scoped checkpoints newest-first
	var listed: Array = s.list_divine_checkpoints()
	assert_eq(listed.size(), 3, "list_divine_checkpoints returns all 3 rotating slots")
	assert_eq(int((listed[0] as Dictionary).get("slot", 0)), 3, "newest checkpoint is slot 3")
	assert_eq(int((listed[1] as Dictionary).get("slot", 0)), 2, "second checkpoint is slot 2")
	assert_eq(int((listed[2] as Dictionary).get("slot", 0)), 1, "oldest checkpoint is slot 1")
	assert_eq(str((listed[0] as Dictionary).get("decree_label", "")), "Drop Relic Lure")
	assert_eq(str((listed[1] as Dictionary).get("decree_label", "")), "Shift Land Qi")
	assert_eq(str((listed[2] as Dictionary).get("decree_label", "")), "Grant Stones")
	assert_eq(str((listed[0] as Dictionary).get("state_hash", "")), h3)
	assert_eq(str((listed[1] as Dictionary).get("state_hash", "")), h2)
	assert_eq(str((listed[2] as Dictionary).get("state_hash", "")), h1)

	# 3. Pre-load SHA-256 tamper rejection on slot 2 MUST leave live state 100% unmutated!
	var s_foreign: GameSession = _make_observer_session(5259)
	assert_eq(store.write(slot2_name, s_foreign.to_dict(false)), OK, "tampered slot 2 file on disk")
	var bad_slot2: Dictionary = s.rollback_divine_checkpoint_by_slot(2, tmp_saves)
	assert_false(bool(bad_slot2.get("ok", true)), "tampered slot 2 rejected before load_dict")
	assert_false(bool(bad_slot2.get("hash_matched", true)), "hash_matched == false on tampered slot 2")
	assert_eq(str(bad_slot2.get("reason", "")), "checkpoint_hash_mismatch")
	assert_eq(s.compute_state_hash(), h4, "live state untouched after rejected slot 2 rollback")

	# 4. Roll back cleanly to slot 1 by slot index and verify bit-identical hash h1!
	var rb1: Dictionary = s.rollback_divine_checkpoint_by_slot(1, tmp_saves)
	assert_true(bool(rb1.get("ok", false)) and bool(rb1.get("hash_matched", false)), "rollback_divine_checkpoint_by_slot(1) succeeded")
	assert_eq(int(rb1.get("slot_index", 0)), 1)
	assert_eq(str(rb1.get("state_hash", "")), h1, "slot 1 rollback restores exact bit-identical h1")
	assert_eq(s.compute_state_hash(), h1, "live session hash matches h1 bit-for-bit")

	# Invalid slot returns clean failure
	var bad_idx: Dictionary = s.rollback_divine_checkpoint_by_slot(9, tmp_saves)
	assert_false(bool(bad_idx.get("ok", true)), "out-of-range slot 9 fails cleanly")

	store.delete(slot1_name)
	store.delete(slot2_name)
	store.delete(slot3_name)
