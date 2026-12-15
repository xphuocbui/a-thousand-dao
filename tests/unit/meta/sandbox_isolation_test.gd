extends DaoTestSuite
## Unit suite for Story 2.2 — Sandbox Isolation (`AC-OG-05`):
## 1) `sandbox_latched` & `cheated` persistence and irreversibility across `to_dict()` -> `load_dict()`.
## 2) `god_mode_op()` rejects with `{ok: false, reason: "needs_sandbox_consent"}` when `sandbox_latched == false`
##    with ZERO taint (`is_sandbox_mode() == false`, `cheated == false`, `state_revision` unchanged).
## 3) `KarmicRules.karma_earned(...) == 0` and `int(KarmicRules.fresh_achievement_karma(...).get("karma", 0)) == 0`
##    when `cheated or is_sandbox_mode() or is_observer_mode()` (verifying `session_succession.gd` caller gates
##    and `ASCENSION_KARMA_BONUS` / `dao_stele_karma_boons`).
## 4) Zero `AchievementStore`, `CodexStore` (`Codex.can_write(c, cheated, observer_or_sandbox)` including
##    `learn_blueprint()`), or `Codex.record_life()` / `Codex.record_life_data()` writes across all sandbox
##    entry paths (`enable_sandbox_mode`, `possess_npc(..., true)`, `detach_to_observer`, and sandbox death via
##    `end_life` + `finalize_sandbox_death`), without stripping previously earned profile entries.

const _SessionSuccession := preload("res://src/gameplay/session/session_succession.gd")


class SpyCodexStore extends CodexStore:
	var promote_calls: int = 0
	var add_cast_fate_calls: int = 0
	var add_life_calls: int = 0
	var record_blueprint_calls: int = 0
	var save_calls: int = 0

	func _init() -> void:
		super._init("")

	func reset_counts() -> void:
		promote_calls = 0
		add_cast_fate_calls = 0
		add_life_calls = 0
		record_blueprint_calls = 0
		save_calls = 0

	func total_writes() -> int:
		return promote_calls + add_cast_fate_calls + add_life_calls + record_blueprint_calls + save_calls

	func promote(book: String, entry_id: String, target_level: String, info: Dictionary = {}) -> Dictionary:
		promote_calls += 1
		return super.promote(book, entry_id, target_level, info)

	func add_cast_fate(cast_key: String, fate_entry: Dictionary) -> bool:
		add_cast_fate_calls += 1
		return super.add_cast_fate(cast_key, fate_entry)

	func add_life(life_rec: Dictionary) -> bool:
		add_life_calls += 1
		return super.add_life(life_rec)

	func record_blueprint(named_id: String, info: Dictionary = {}) -> Dictionary:
		record_blueprint_calls += 1
		return super.record_blueprint(named_id, info)

	func save() -> bool:
		save_calls += 1
		return super.save()


class SpyAchievementStore extends AchievementStore:
	var earn_calls: int = 0
	var save_calls: int = 0

	func _init() -> void:
		super._init("")

	func reset_counts() -> void:
		earn_calls = 0
		save_calls = 0

	func total_writes() -> int:
		return earn_calls + save_calls

	func earn(achievement_id: String, info: Dictionary = {}) -> void:
		earn_calls += 1
		super.earn(achievement_id, info)

	func save() -> bool:
		save_calls += 1
		return super.save()


func _make_session(
	gd: GameData,
	seed_v: int,
	start_mode: String = "observer",
	playthrough_mode: String = KarmicRules.MODE_CONTINUE,
	codex_store: CodexStore = null,
	ach_store: AchievementStore = null
) -> GameSession:
	var llm := LlmService.new(gd)
	llm.enabled = false
	var cs: CodexStore = codex_store if codex_store != null else SpyCodexStore.new()
	var a_s: AchievementStore = ach_store if ach_store != null else SpyAchievementStore.new()
	var s := GameSession.new(gd, llm, TestFixtures.tree(), cs, a_s)
	s.ratings_background = false
	track_session(s)
	var spec: Dictionary = {
		"mode": "roll",
		"name": "Lâm Tĩnh Tâm",
		"gender": "male",
		"origin": "tan_tu",
		"playthrough_mode": playthrough_mode,
		"playthrough_id": "pt_sb_%s_%d" % [start_mode, seed_v],
	}
	var res: Dictionary = s.new_game_with_world(seed_v, spec, TestFixtures.cached_world(seed_v, gd), start_mode)
	assert_true(bool(res.get("ok", false)), "new_game_with_world(%s) succeeds" % start_mode)
	s.pending_event = {}
	return s


func _make_loader_session(gd: GameData, codex_store: CodexStore = null, ach_store: AchievementStore = null) -> GameSession:
	var llm := LlmService.new(gd)
	llm.enabled = false
	var cs: CodexStore = codex_store if codex_store != null else SpyCodexStore.new()
	var a_s: AchievementStore = ach_store if ach_store != null else SpyAchievementStore.new()
	var s := GameSession.new(gd, llm, TestFixtures.tree(), cs, a_s)
	s.ratings_background = false
	track_session(s)
	return s


func _first_living_human_id(s: GameSession, exclude_id: String = "") -> String:
	for raw_p in s.db.living():
		if not (raw_p is Dictionary):
			continue
		var p: Dictionary = raw_p as Dictionary
		var pid: String = str(p.get("id", ""))
		if (
			pid != ""
			and pid != exclude_id
			and not bool(p.get("is_beast", false))
			and not bool(p.get("is_player", false))
			and not bool(p.get("compacted", false))
			and not bool(p.get("archived_stub", false))
		):
			return pid
	return ""


func test_sandbox_latched_and_cheated_persist_and_are_irreversible_across_save_load() -> void:
	var gd: GameData = TestFixtures.small_game_data(false)
	var s: GameSession = _make_session(gd, 8101, "observer", KarmicRules.MODE_ONE_LIFE)
	assert_eq(s.session_mode(), GameSession.MODE_OBSERVER_READONLY)
	assert_false(s.is_sandbox_mode(), "observer-born starts unlatched")
	assert_false(s.cheated, "observer-born starts uncheated")

	# Explicit consent latches both sandbox_latched and cheated permanently.
	var en1: Dictionary = s.enable_sandbox_mode()
	assert_ok(en1, "enable_sandbox_mode succeeds")
	assert_false(bool(en1.get("already_enabled", true)), "first enable reports already_enabled=false")
	assert_true(s.is_sandbox_mode(), "sandbox_latched == true after enable")
	assert_true(s.cheated, "cheated == true after enable")
	assert_eq(s.session_mode(), GameSession.MODE_OBSERVER_GOD)

	# Second call is idempotent and keeps both latched.
	var en2: Dictionary = s.enable_sandbox_mode()
	assert_ok(en2, "second enable_sandbox_mode is idempotent")
	assert_true(bool(en2.get("already_enabled", false)), "second enable reports already_enabled=true")
	assert_true(s.is_sandbox_mode())
	assert_true(s.cheated)

	# Round-trip save -> load preserves sandbox_latched & cheated.
	var saved_raw: Dictionary = JSON.parse_string(JSON.stringify(s.to_dict()))
	assert_true(bool(saved_raw.get("cheated", false)), "serialized envelope records cheated=true")
	var obs_in_save: Dictionary = Dictionary(Dictionary(saved_raw["db"])["tables"])["world"][GameSession.OBSERVER_STATE_RECORD_ID]
	assert_true(bool(obs_in_save.get("sandbox_latched", false)), "serialized w_observer_state records sandbox_latched=true")

	var loaded: GameSession = _make_loader_session(gd)
	var lr: Dictionary = loaded.load_dict(saved_raw)
	assert_ok(lr, "load_dict succeeds on OBSERVER_GOD save")
	assert_true(loaded.is_sandbox_mode(), "sandbox_latched persists across save/load")
	assert_true(loaded.cheated, "cheated persists across save/load")
	assert_eq(loaded.session_mode(), GameSession.MODE_OBSERVER_GOD)

	# Irreversibility 1: tampering envelope cheated=false while sandbox_latched=true still restores cheated=true.
	var tampered_cheat: Dictionary = saved_raw.duplicate(true)
	tampered_cheat["cheated"] = false
	var loaded_tc: GameSession = _make_loader_session(gd)
	assert_ok(loaded_tc.load_dict(tampered_cheat), "load_dict enforces cheated |= sandbox_latched")
	assert_true(loaded_tc.is_sandbox_mode(), "sandbox_latched remains true")
	assert_true(loaded_tc.cheated, "cheated cannot be cleared while sandbox_latched=true")

	# Irreversibility 2: tampering sandbox_latched=false on OBSERVER_GOD is rejected by load_dict().
	var tampered_latch: Dictionary = saved_raw.duplicate(true)
	var obs_tl: Dictionary = Dictionary(Dictionary(tampered_latch["db"])["tables"])["world"][GameSession.OBSERVER_STATE_RECORD_ID]
	obs_tl["sandbox_latched"] = false
	var live_rev_before: int = loaded.state_revision
	var rej_tl: Dictionary = loaded.load_dict(tampered_latch)
	assert_false(bool(rej_tl.get("ok", true)), "tampered sandbox_latched=false on OBSERVER_GOD rejected")
	assert_true(loaded.is_sandbox_mode(), "live session stays latched after rejected load")
	assert_eq(loaded.state_revision, live_rev_before, "rejected load leaves live state_revision untouched")

	# Irreversibility 3: tampering session_mode back to OBSERVER_READONLY while sandbox_latched=true is rejected.
	var tampered_downgrade: Dictionary = saved_raw.duplicate(true)
	var obs_td: Dictionary = Dictionary(Dictionary(tampered_downgrade["db"])["tables"])["world"][GameSession.OBSERVER_STATE_RECORD_ID]
	obs_td["session_mode"] = GameSession.MODE_OBSERVER_READONLY
	var rej_td: Dictionary = loaded.load_dict(tampered_downgrade)
	assert_false(bool(rej_td.get("ok", true)), "downgrading OBSERVER_GOD to OBSERVER_READONLY with latch=true rejected")

	# Irreversibility 4: Possess -> Detach stays OBSERVER_GOD with sandbox_latched=true & cheated=true across save/load.
	var pid: String = _first_living_human_id(loaded)
	assert_true(pid != "", "found living human for possess/detach irreversibility check")
	assert_ok(loaded.possess_npc(pid, true), "possess_npc succeeds in OBSERVER_GOD")
	assert_eq(loaded.session_mode(), GameSession.MODE_POSSESSED_SANDBOX)
	assert_true(loaded.is_sandbox_mode())
	assert_true(loaded.cheated)
	assert_ok(loaded.detach_to_observer(), "detach_to_observer returns to OBSERVER_GOD")
	assert_eq(loaded.session_mode(), GameSession.MODE_OBSERVER_GOD, "detach never reverts to OBSERVER_READONLY")
	assert_true(loaded.is_sandbox_mode(), "sandbox_latched never reverts on detach")
	assert_true(loaded.cheated, "cheated never reverts on detach")

	var post_detach_loaded: GameSession = _make_loader_session(gd)
	assert_ok(post_detach_loaded.load_dict(JSON.parse_string(JSON.stringify(loaded.to_dict()))))
	assert_eq(post_detach_loaded.session_mode(), GameSession.MODE_OBSERVER_GOD)
	assert_true(post_detach_loaded.is_sandbox_mode())
	assert_true(post_detach_loaded.cheated)


func test_god_mode_op_rejects_without_sandbox_consent_with_zero_taint() -> void:
	var gd: GameData = TestFixtures.small_game_data(false)

	# 1. OBSERVER_READONLY (unlatched)
	var s_obs: GameSession = _make_session(gd, 8102, "observer", KarmicRules.MODE_ONE_LIFE)
	var target_pid: String = _first_living_human_id(s_obs)
	assert_true(target_pid != "", "found target NPC")
	var rev_obs: int = s_obs.state_revision
	var rng_obs: int = s_obs.rng.state
	var dig_obs: String = TestFixtures.state_digest(s_obs)

	var r_obs: Dictionary = s_obs.god_mode_op("grant_stones", {"target_id": target_pid, "amount": 500})
	assert_false(bool(r_obs.get("ok", true)), "god_mode_op rejected in OBSERVER_READONLY")
	assert_eq(str(r_obs.get("reason", "")), "needs_sandbox_consent")
	assert_false(s_obs.is_sandbox_mode(), "zero sandbox taint on rejection")
	assert_false(s_obs.cheated, "zero cheated taint on rejection")
	assert_eq(s_obs.session_mode(), GameSession.MODE_OBSERVER_READONLY)
	assert_eq(s_obs.state_revision, rev_obs, "state_revision unchanged on rejection")
	assert_eq(s_obs.rng.state, rng_obs, "rng unchanged on rejection")
	assert_eq(TestFixtures.state_digest(s_obs), dig_obs, "world state unchanged on rejection")

	# 2. MORTAL_PLAY (unlatched)
	var s_mortal: GameSession = _make_session(gd, 8103, "mortal", KarmicRules.MODE_CONTINUE)
	var rev_m: int = s_mortal.state_revision
	var rng_m: int = s_mortal.rng.state
	var dig_m: String = TestFixtures.state_digest(s_mortal)

	var r_m: Dictionary = s_mortal.god_mode_op("grant_stones", {"target_id": s_mortal.player.id, "amount": 1000})
	assert_false(bool(r_m.get("ok", true)), "god_mode_op rejected in MORTAL_PLAY")
	assert_eq(str(r_m.get("reason", "")), "needs_sandbox_consent")
	assert_false(s_mortal.is_sandbox_mode(), "zero sandbox taint in MORTAL_PLAY")
	assert_false(s_mortal.cheated, "zero cheated taint in MORTAL_PLAY")
	assert_eq(s_mortal.session_mode(), GameSession.MODE_MORTAL_PLAY)
	assert_eq(s_mortal.state_revision, rev_m, "state_revision unchanged in MORTAL_PLAY")
	assert_eq(s_mortal.rng.state, rng_m, "rng unchanged in MORTAL_PLAY")
	assert_eq(TestFixtures.state_digest(s_mortal), dig_m, "world state unchanged in MORTAL_PLAY")

	# 3. POST_DEATH_OBSERVER (unlatched)
	var s_post: GameSession = _make_session(gd, 8104, "mortal", KarmicRules.MODE_ONE_LIFE)
	_SessionSuccession.end_life(s_post, "Thọ nguyên đã tận", "", "lifespan")
	assert_ok(s_post.enter_observer_mode("post_death"))
	assert_eq(s_post.session_mode(), GameSession.MODE_POST_DEATH_OBSERVER)
	var rev_p: int = s_post.state_revision
	var dig_p: String = TestFixtures.state_digest(s_post)

	var r_p: Dictionary = s_post.god_mode_op("shift_land_qi", {"place_id": "p1", "qi_mult_divine": 3.0})
	assert_false(bool(r_p.get("ok", true)), "god_mode_op rejected in POST_DEATH_OBSERVER")
	assert_eq(str(r_p.get("reason", "")), "needs_sandbox_consent")
	assert_false(s_post.is_sandbox_mode(), "zero sandbox taint in POST_DEATH_OBSERVER")
	assert_false(s_post.cheated, "zero cheated taint in POST_DEATH_OBSERVER")
	assert_eq(s_post.state_revision, rev_p, "state_revision unchanged in POST_DEATH_OBSERVER")
	assert_eq(TestFixtures.state_digest(s_post), dig_p, "world state unchanged in POST_DEATH_OBSERVER")


func test_karmic_rules_and_session_succession_caller_gates_award_zero_karma_when_tainted() -> void:
	var gd: GameData = TestFixtures.small_game_data(false)
	var fresh_ms: Dictionary = {
		"great_project_patronage": ["gp:p1"],
		"major_quest_clear": ["mq:1"],
		"na_ht_stage_climb": 2,
		"ascension_clear": true,
	}

	# 1. Direct KarmicRules positive control vs tainted (cheated || is_sandbox_mode || is_observer_mode).
	var clean_karma: int = KarmicRules.karma_earned(
		gd, KarmicRules.MODE_CONTINUE, "thien_dinh", false, 4, true, 2, 30, fresh_ms, 2, {}
	)
	var clean_fresh: Dictionary = KarmicRules.fresh_achievement_karma(
		gd, KarmicRules.MODE_CONTINUE, "thien_dinh", false, 2, true, fresh_ms, {}
	)
	assert_true(clean_karma > 0, "positive control: clean Fated Continue life earns > 0 karma (%d)" % clean_karma)
	assert_true(int(clean_fresh.get("karma", 0)) > 0, "positive control: clean Gen-2 fresh_achievement_karma > 0")

	for tainted_case in [
		{"label": "cheated", "cheated": true, "sandbox": false, "observer": false},
		{"label": "sandbox_mode", "cheated": false, "sandbox": true, "observer": false},
		{"label": "observer_mode", "cheated": false, "sandbox": false, "observer": true},
		{"label": "all_tainted", "cheated": true, "sandbox": true, "observer": true},
	]:
		var tc: Dictionary = tainted_case as Dictionary
		var tainted_flag: bool = bool(tc["cheated"]) or bool(tc["sandbox"]) or bool(tc["observer"])
		var k_val: int = KarmicRules.karma_earned(
			gd, KarmicRules.MODE_CONTINUE, "thien_dinh", tainted_flag, 4, true, 2, 30, fresh_ms, 2, {}
		)
		var f_res: Dictionary = KarmicRules.fresh_achievement_karma(
			gd, KarmicRules.MODE_CONTINUE, "thien_dinh", tainted_flag, 2, true, fresh_ms, {}
		)
		assert_eq(k_val, 0, "karma_earned == 0 when %s" % str(tc["label"]))
		assert_eq(int(f_res.get("karma", -1)), 0, "fresh_achievement_karma == 0 when %s" % str(tc["label"]))
		assert_true(Dictionary(f_res.get("breakdown", {})).is_empty(), "breakdown empty when %s" % str(tc["label"]))
		assert_true(Array(f_res.get("newly_credited", [])).is_empty(), "newly_credited empty when %s" % str(tc["label"]))

	# 2. SessionSuccession.end_life() caller gates: positive control earns base + ASCENSION_KARMA_BONUS + stele boon.
	var cs_ok := SpyCodexStore.new()
	var as_ok := SpyAchievementStore.new()
	var s_clean: GameSession = _make_session(gd, 8105, "mortal", KarmicRules.MODE_CONTINUE, cs_ok, as_ok)
	s_clean.continue_generation = 2
	s_clean.is_heir_life = true
	s_clean.start_realm_this_life = 2
	s_clean.k_new_this_life = 20
	s_clean.player.birth_mode = "thien_dinh"
	s_clean.player.realm_index = 4
	s_clean.player.stage = 3
	s_clean.player.player_milestones["dao_stele_karma_boons"] = 1
	s_clean.sync_player()
	_SessionSuccession.end_life(s_clean, "ascended", "", "ascended")
	assert_true(
		s_clean._last_death_karma_earned >= _SessionSuccession.ASCENSION_KARMA_BONUS + 1,
		"positive control: clean Gen-2 ascension awards base + ASCENSION_KARMA_BONUS + stele boon (got %d)"
		% s_clean._last_death_karma_earned
	)
	assert_eq(s_clean.karma, s_clean._last_death_karma_earned)
	assert_eq(cs_ok.lives.size(), 1, "positive control: clean mortal death records 1 Lives entry")

	# 3. SessionSuccession.end_life() caller gate under sandbox_mode (even with cheated forced false):
	#    MUST skip karma_earned, fresh_achievement_karma, ASCENSION_KARMA_BONUS, dao_stele_karma_boons, and Lives!
	var cs_sb := SpyCodexStore.new()
	var as_sb := SpyAchievementStore.new()
	var s_sb: GameSession = _make_session(gd, 8106, "mortal", KarmicRules.MODE_CONTINUE, cs_sb, as_sb)
	assert_ok(s_sb.enable_sandbox_mode())
	# Force cheated=false to verify is_sandbox_mode() alone gates every karma/Codex/achievement award.
	s_sb.cheated = false
	s_sb.continue_generation = 2
	s_sb.is_heir_life = true
	s_sb.start_realm_this_life = 2
	s_sb.k_new_this_life = 20
	s_sb.player.birth_mode = "thien_dinh"
	s_sb.player.realm_index = 4
	s_sb.player.stage = 3
	s_sb.player.player_milestones["dao_stele_karma_boons"] = 1
	s_sb.sync_player()
	cs_sb.reset_counts()
	as_sb.reset_counts()

	_SessionSuccession.end_life(s_sb, "ascended", "", "ascended")
	assert_eq(s_sb._last_death_karma_earned, 0, "sandbox ascension earns 0 karma (base + ascension bonus + stele gated)")
	assert_eq(s_sb.karma, 0, "sandbox session karma remains 0")
	assert_eq(cs_sb.total_writes(), 0, "sandbox ascension performs 0 CodexStore writes")
	assert_eq(cs_sb.lives.size(), 0, "sandbox ascension writes 0 Lives entries")
	assert_eq(as_sb.total_writes(), 0, "sandbox ascension performs 0 AchievementStore writes")
	assert_ok(s_sb.finalize_sandbox_death(), "finalize_sandbox_death transitions cleanly to OBSERVER_GOD")
	assert_eq(cs_sb.total_writes(), 0, "finalize_sandbox_death performs 0 CodexStore writes")
	assert_eq(as_sb.total_writes(), 0, "finalize_sandbox_death performs 0 AchievementStore writes")


func test_zero_codex_and_achievement_writes_across_all_sandbox_entry_paths() -> void:
	var gd: GameData = TestFixtures.small_game_data(false)
	var bp_tpl_id: String = "blade-whetted-ring"

	# Pre-populate profile stores with a previously earned achievement & Codex entry to verify
	# entering sandbox mode NEVER strips or rolls back existing profile progress.
	var cstore := SpyCodexStore.new()
	var astore := SpyAchievementStore.new()
	cstore.promote(Codex.BOOK_HERBS, "pre_existing_herb", CodexStore.LEVEL_KNOWN, {"year": 1200, "life": "Prior"})
	astore.earn("pre_existing_badge", {"life": "Prior", "year": 1200, "age": 30})
	var pre_codex_entries: int = cstore.total_entries()
	var pre_ach_count: int = astore.earned.size()

	# --- Path 1: enable_sandbox_mode() from MORTAL_PLAY ---
	var s_m: GameSession = _make_session(gd, 8110, "mortal", KarmicRules.MODE_CONTINUE, cstore, astore)
	assert_true(s_m.items.is_craftable_named(bp_tpl_id), "precondition: blade-whetted-ring craftable named artifact")
	cstore.reset_counts()
	astore.reset_counts()

	assert_ok(s_m.enable_sandbox_mode())
	assert_eq(s_m.session_mode(), GameSession.MODE_POSSESSED_SANDBOX)
	# Force cheated=false so sandbox_tainted alone is exercised across learn_blueprint & Codex.can_write.
	s_m.cheated = false
	assert_false(Codex.can_write(s_m.player, false, true), "Codex.can_write blocks observer_or_sandbox=true")
	assert_false(Codex.can_write(s_m.player, true, false), "Codex.can_write blocks cheated=true")

	var bp_rec1: Dictionary = s_m.items.artifact_blueprint(bp_tpl_id)
	bp_rec1["owner_id"] = s_m.player.id
	var bp_id1: String = s_m.db.add("items", bp_rec1)
	var lb1: Dictionary = s_m.learn_blueprint(bp_id1)
	assert_ok(lb1, "learn_blueprint succeeds in POSSESSED_SANDBOX")
	assert_true(s_m.player.has_blueprint(bp_tpl_id), "character learns blueprint locally for this run")
	assert_false(cstore.has_blueprint(bp_tpl_id), "blueprint NOT written to CodexStore in sandbox")

	s_m.player.realm_index = 4
	s_m.player.stage = 3
	s_m.sync_player()
	s_m._codex_note(Codex.BOOK_HERBS, "sb_herb_1", CodexStore.LEVEL_KNOWN)
	assert_false(s_m.codex.record(Codex.BOOK_HERBS, "sb_herb_2", CodexStore.LEVEL_KNOWN, s_m.player, false, s_m.year, true))
	assert_false(s_m.codex.record_cast_fate("cast_sb_1", {"year": s_m.year}, s_m.player, false, true))
	assert_false(s_m.codex.record_talisman_pattern("pat_sb_1", s_m.player, false, s_m.year, true))
	assert_true(s_m.codex.record_life(s_m, "sandbox", s_m.playthrough_mode, s_m.playthrough_id).is_empty())
	assert_true(s_m.codex.record_life_data({"name": "SB", "mode": "continue", "sandbox_mode": true}).is_empty())
	assert_true(s_m.codex.record_life_data({"name": "Obs", "mode": "observer"}).is_empty())
	assert_true(s_m.codex.record_life_data({"name": "Obs2", "mode": "one_life", "playthrough_status": "observer"}).is_empty())
	assert_eq(s_m.achievements.check(s_m).size(), 0, "Achievements.check blocked after enable_sandbox_mode")
	assert_eq(cstore.total_writes(), 0, "Path 1 (enable_sandbox_mode): 0 CodexStore writes")
	assert_eq(astore.total_writes(), 0, "Path 1 (enable_sandbox_mode): 0 AchievementStore writes")

	# --- Path 2: possess_npc(..., true) from OBSERVER_READONLY ---
	var s_obs: GameSession = _make_session(gd, 8111, "observer", KarmicRules.MODE_ONE_LIFE, cstore, astore)
	var npc_pid: String = _first_living_human_id(s_obs)
	assert_true(npc_pid != "", "found living NPC to possess")
	cstore.reset_counts()
	astore.reset_counts()

	assert_ok(s_obs.possess_npc(npc_pid, true), "possess_npc(..., true) enters POSSESSED_SANDBOX")
	assert_eq(s_obs.session_mode(), GameSession.MODE_POSSESSED_SANDBOX)
	# Ensure Fated birth_mode & high realm so achievements/codex WOULD trigger if unguarded.
	s_obs.player.birth_mode = "thien_dinh"
	s_obs.player.realm_index = 4
	s_obs.player.stage = 3
	s_obs.sync_player()

	var bp_rec2: Dictionary = s_obs.items.artifact_blueprint(bp_tpl_id)
	bp_rec2["owner_id"] = s_obs.player.id
	var bp_id2: String = s_obs.db.add("items", bp_rec2)
	assert_ok(s_obs.learn_blueprint(bp_id2), "learn_blueprint succeeds on possessed NPC")
	s_obs._codex_note(Codex.BOOK_SECRETS, "secret_sb_poss", CodexStore.LEVEL_KNOWN)
	s_obs._check_achievements()
	assert_eq(s_obs.achievements.check(s_obs).size(), 0, "Achievements.check blocked after possess_npc")
	assert_true(s_obs.codex.record_life(s_obs, "possessed_test", s_obs.playthrough_mode, s_obs.playthrough_id).is_empty())
	assert_eq(cstore.total_writes(), 0, "Path 2 (possess_npc): 0 CodexStore writes")
	assert_eq(astore.total_writes(), 0, "Path 2 (possess_npc): 0 AchievementStore writes")

	# --- Path 3: detach_to_observer() from POSSESSED_SANDBOX -> OBSERVER_GOD ---
	assert_ok(s_obs.detach_to_observer(), "detach_to_observer enters OBSERVER_GOD")
	assert_eq(s_obs.session_mode(), GameSession.MODE_OBSERVER_GOD)
	assert_ok(s_obs.observer_step("1x"), "observer_step succeeds in OBSERVER_GOD")
	s_obs._codex_note(Codex.BOOK_HERBS, "herb_obs_god", CodexStore.LEVEL_KNOWN)
	s_obs._check_achievements()
	assert_eq(s_obs.achievements.check(s_obs).size(), 0, "Achievements.check blocked in OBSERVER_GOD")
	assert_true(s_obs.codex.record_life(s_obs, "obs_god", s_obs.playthrough_mode, s_obs.playthrough_id).is_empty())
	assert_eq(cstore.total_writes(), 0, "Path 3 (detach_to_observer): 0 CodexStore writes")
	assert_eq(astore.total_writes(), 0, "Path 3 (detach_to_observer): 0 AchievementStore writes")

	# --- Path 4: Sandbox death via end_life() + finalize_sandbox_death() ---
	var npc_pid2: String = _first_living_human_id(s_obs)
	assert_true(npc_pid2 != "", "found living NPC for sandbox death path")
	assert_ok(s_obs.possess_npc(npc_pid2, true), "re-possess living NPC for sandbox death")
	s_obs.player.birth_mode = "thien_dinh"
	s_obs.player.realm_index = 3
	s_obs.sync_player()
	_SessionSuccession.end_life(s_obs, "Tử chiến", "", "duel")
	assert_true(s_obs._pending_sandbox_death, "sandbox death sets _pending_sandbox_death")
	assert_ok(s_obs.finalize_sandbox_death(), "finalize_sandbox_death succeeds")
	assert_eq(s_obs.session_mode(), GameSession.MODE_OBSERVER_GOD)
	assert_eq(cstore.total_writes(), 0, "Path 4 (end_life + finalize_sandbox_death): 0 CodexStore writes")
	assert_eq(cstore.lives.size(), 0, "Path 4: 0 Lives recorded across all sandbox paths")
	assert_eq(astore.total_writes(), 0, "Path 4 (end_life + finalize_sandbox_death): 0 AchievementStore writes")

	# Verify pre-existing profile entries were never stripped or rolled back.
	assert_eq(cstore.total_entries(), pre_codex_entries, "pre-existing Codex entries preserved untouched")
	assert_true(cstore.level_of(Codex.BOOK_HERBS, "pre_existing_herb") == CodexStore.LEVEL_KNOWN)
	assert_eq(astore.earned.size(), pre_ach_count, "pre-existing earned achievements preserved untouched")
	assert_true(astore.has("pre_existing_badge"))
