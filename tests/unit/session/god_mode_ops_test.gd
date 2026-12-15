extends DaoTestSuite
## Phase 2 Story 2.1 — GodModeOps & ObserverJournalStore Unit Test Suite
## Covers:
## 1) Consent gate (`needs_sandbox_consent`) & zero taint / zero log / unchanged state_revision.
## 2) Stale revision (`stale_target`), invalid target/op/player-only-event rejections & zero-delta no-ops.
## 3) Deferred-purse conservation regression (`_purse_dirty[sl] == 1` flushed via `sync_purse()` before `put()`).
## 4) Spirit Stones (`grant_stones`/`drain_stones`) & Sect Treasury (`edit_sect_treasury`), clamps, fractional drain,
##    player-target `MoneyLedger.PLAYER` + `sync_player()` routing, `|gap_w| < 1e-5`.
## 5) Unique Artifact no-duplication & atomic transfer across living/equipped/auctioned/escrowed holders (`AC-OG-11`).
## 6) Land Spirit Qi (`shift_land_qi`) clamps, settled-place 5.0x cap lift above 1.8, triple cache invalidation,
##    and `[Reset to 1.0x]` erasing `qi_mult_divine` & restoring exact 1.8 cap (`AC-OG-13`).
## 7) `POSSESSED_SANDBOX` self-target rules, `pending_blocker()` guard, lethal player lifespan via
##    `SessionSuccession.end_life()` + `finalize_sandbox_death()`, and immediate `TieTick.run()` on every
##    between-tick NPC death (`adjust_lifespan`, `trigger_tribulation`, `force_duel`) (`AC-OG-24`).
## 8) Ties (`su_do`, `feud`, `dao_lu` with `override_vows`), `relocate_npc` clearing `agent.travel`,
##    `GameQuery.god_mode_preview()` / odds preview zero-mutation & zero-RNG purity, and `intervention_id` /
##    `cause_ref` / `divine_touched` audit trail & `GameQuery.intervention_log()` ripple retrieval.
## 9) `ObserverJournalStore` idempotent `record_milestone()`, temp `user://` save/load roundtrip,
##    test-run arg isolation, and zero touch to `AchievementStore` / `CodexStore`.

const _ObserverJournalStore := preload("res://src/gameplay/meta/observer_journal_store.gd")
const _GodModeOps := preload("res://src/gameplay/session/god_mode_ops.gd")

var _temp_journal_paths: Array[String] = []


class _SpyCodexStore extends CodexStore:
	var write_calls: int = 0

	func _init() -> void:
		super._init("")

	func promote(book: String, entry_id: String, target_level: String, info: Dictionary = {}) -> Dictionary:
		write_calls += 1
		return super.promote(book, entry_id, target_level, info)

	func add_life(life_rec: Dictionary) -> bool:
		write_calls += 1
		return super.add_life(life_rec)

	func record_blueprint(named_id: String, info: Dictionary = {}) -> Dictionary:
		write_calls += 1
		return super.record_blueprint(named_id, info)

	func save() -> bool:
		write_calls += 1
		return super.save()


class _SpyAchievementStore extends AchievementStore:
	var write_calls: int = 0

	func _init() -> void:
		super._init("")

	func earn(achievement_id: String, info: Dictionary = {}) -> void:
		write_calls += 1
		super.earn(achievement_id, info)

	func save() -> bool:
		write_calls += 1
		return super.save()


func after() -> void:
	for raw_p in _temp_journal_paths:
		var abs_p: String = ProjectSettings.globalize_path(raw_p)
		if FileAccess.file_exists(abs_p):
			DirAccess.remove_absolute(abs_p)
		if FileAccess.file_exists(abs_p + ".swap"):
			DirAccess.remove_absolute(abs_p + ".swap")
		if FileAccess.file_exists(abs_p + ".tmp"):
			DirAccess.remove_absolute(abs_p + ".tmp")
	_temp_journal_paths.clear()
	super.after()


func _make_session(
	seed_v: int,
	start_mode: String = "observer",
	enable_sandbox: bool = false,
	ratings_enabled: bool = false,
	codex_st: CodexStore = null,
	ach_st: AchievementStore = null
) -> GameSession:
	var gd: GameData = TestFixtures.small_game_data(ratings_enabled)
	var llm := LlmService.new(gd)
	llm.enabled = false
	var cs: CodexStore = codex_st if codex_st != null else _SpyCodexStore.new()
	var a_s: AchievementStore = ach_st if ach_st != null else _SpyAchievementStore.new()
	var s := GameSession.new(gd, llm, TestFixtures.tree(), cs, a_s)
	s.ratings_background = false
	track_session(s)
	var spec := {
		"mode": "roll",
		"name": "Thiên Đạo Thử",
		"gender": "male",
		"origin": "tan_tu",
		"playthrough_mode": KarmicRules.MODE_CONTINUE,
		"playthrough_id": "pt_gm_unit_%d_%s" % [seed_v, start_mode],
	}
	var res: Dictionary = s.new_game_with_world(seed_v, spec, TestFixtures.cached_world(seed_v, gd), start_mode)
	assert_true(bool(res.get("ok", false)), "new_game_with_world(%s) succeeded" % start_mode)
	s.pending_event = {}
	if enable_sandbox:
		var en: Dictionary = s.enable_sandbox_mode()
		assert_ok(en, "enable_sandbox_mode() succeeded")
	return s


func _collect_living_humans(s: GameSession, max_count: int = 8, exclude_ids: Array = []) -> Array[String]:
	var out: Array[String] = []
	for raw_p in s.db.living():
		if not (raw_p is Dictionary):
			continue
		var p: Dictionary = raw_p as Dictionary
		var pid: String = str(p.get("id", ""))
		if (
			pid == ""
			or exclude_ids.has(pid)
			or bool(p.get("is_player", false))
			or bool(p.get("is_beast", false))
			or bool(p.get("compacted", false))
			or bool(p.get("archived_stub", false))
		):
			continue
		out.append(pid)
		if out.size() >= max_count:
			break
	return out


func _find_first_active_sect(s: GameSession) -> String:
	for raw_sec in s.db.all("sects"):
		if raw_sec is Dictionary and str((raw_sec as Dictionary).get("status", "active")) == "active":
			return str((raw_sec as Dictionary).get("id", ""))
	return ""


func _find_first_settled_place(s: GameSession, min_density: float = 0.5) -> String:
	for raw_pl in s.db.all("places"):
		if not (raw_pl is Dictionary):
			continue
		var pl: Dictionary = raw_pl as Dictionary
		var qi: Dictionary = pl.get("qi", {}) as Dictionary if pl.get("qi") is Dictionary else {}
		if bool(qi.get("settled", false)) and float(pl.get("density", 0.0)) >= min_density:
			return str(pl.get("id", ""))
	return ""


func _find_unique_named_template(s: GameSession) -> String:
	var fac: ItemFactory = s.items if s.items != null else ItemFactory.new(s.gd)
	for raw_item in s.gd.named_items():
		if raw_item is Dictionary:
			var tid: String = str((raw_item as Dictionary).get("id", ""))
			if tid != "" and fac.is_unique(tid):
				return tid
	return ""


func _find_player_only_event_template(s: GameSession) -> String:
	for fname in ["events_templates", "events_hooks", "events_stories"]:
		if s.gd == null or s.gd.registry == null or not s.gd.registry.has_file(fname):
			continue
		var doc: Dictionary = s.gd.file(fname)
		for raw_t in Array(doc.get("templates", [])):
			if not (raw_t is Dictionary):
				continue
			var tpl: Dictionary = raw_t as Dictionary
			var tid: String = str(tpl.get("id", "")).strip_edges()
			if tid == "":
				continue
			var npc_cap: bool = bool(tpl.get("npc_capable", false)) or (typeof(tpl.get("npc")) == TYPE_BOOL and bool(tpl.get("npc")))
			if not npc_cap:
				return tid
	return ""


func _find_addable_trait_for(s: GameSession, pid: String) -> String:
	var cat: Dictionary = NpcTraits.catalogue(s.gd)
	var by_id: Dictionary = cat.get("by_id", {}) as Dictionary
	var kinds: Dictionary = cat.get("kind", {}) as Dictionary
	var rec: Dictionary = s.db.peek_record("people", pid)
	var nt: Dictionary = rec.get("npc_traits", {}) as Dictionary if rec.get("npc_traits") is Dictionary else {}
	for tid_v in by_id.keys():
		var tid: String = str(tid_v)
		var k: String = str(kinds.get(tid, ""))
		if k == "personality":
			var cur_p: Array = Array(nt.get("personality", []))
			if not cur_p.has(tid):
				return tid
	for tid_v2 in by_id.keys():
		var tid2: String = str(tid_v2)
		if str(kinds.get(tid2, "")) == "gained":
			return tid2
	return ""


func _count_divine_events(db: WorldDB) -> int:
	var n: int = 0
	for raw_ev in db.table_view("events").values():
		if raw_ev is Dictionary and str((raw_ev as Dictionary).get("type", "")) == "divine_intervention":
			n += 1
	return n


func _count_unique_items_in_db(db: WorldDB, template_id: String) -> int:
	var n: int = 0
	for raw_it in db.table_view("items").values():
		if not (raw_it is Dictionary):
			continue
		var it: Dictionary = raw_it as Dictionary
		if str(it.get("named", "")) == template_id or str(it.get("template", "")) == template_id:
			n += 1
	return n


# --- 1. Consent Gate & Zero Taint ------------------------------------------------


func test_consent_gate_rejects_unlatched_with_zero_taint() -> void:
	# Observer-born session starts with sandbox_latched == false.
	var s: GameSession = _make_session(2101, "observer", false)
	var humans: Array[String] = _collect_living_humans(s, 2)
	assert_true(humans.size() >= 1, "found living human NPC")
	var target_id: String = humans[0]
	var place_id: String = str(s.db.peek_record("people", target_id).get("location_id", ""))

	var rev_before: int = s.state_revision
	var digest_before: String = TestFixtures.state_digest(s)
	var rng_before: int = s.rng.state

	var r1: Dictionary = s.god_mode_op("grant_stones", {"target_id": target_id, "amount": 500})
	assert_false(bool(r1.get("ok", true)), "grant_stones rejected when sandbox_latched == false")
	assert_eq(str(r1.get("reason", "")), "needs_sandbox_consent", "exact needs_sandbox_consent reason")

	var r2: Dictionary = s.god_mode_op("shift_land_qi", {"place_id": place_id, "qi_mult_divine": 3.0})
	assert_false(bool(r2.get("ok", true)), "shift_land_qi rejected when sandbox_latched == false")
	assert_eq(str(r2.get("reason", "")), "needs_sandbox_consent")

	assert_false(s.is_sandbox_mode(), "zero taint: sandbox_latched stays false")
	assert_false(s.cheated, "zero taint: cheated stays false")
	assert_eq(s.state_revision, rev_before, "state_revision unchanged on rejection")
	assert_eq(s.rng.state, rng_before, "session.rng untouched on rejection")
	assert_eq(_count_divine_events(s.db), 0, "zero divine_intervention events logged")
	var ilog: Dictionary = GameQuery.intervention_log(s)
	assert_eq(int(ilog.get("intervention_count", -1)), 0, "zero intervention_count")
	assert_eq(int(ilog.get("total", -1)), 0, "zero intervention_log entries")
	assert_eq(TestFixtures.state_digest(s), digest_before, "world state bit-identical after rejected ops")

	# Mortal session also rejects before explicit sandbox consent.
	var sm: GameSession = _make_session(2102, "mortal", false)
	var m_rev: int = sm.state_revision
	var rm: Dictionary = sm.god_mode_op("grant_stones", {"target_id": sm.player.id, "amount": 100})
	assert_false(bool(rm.get("ok", true)), "mortal session rejects god_mode_op before consent")
	assert_eq(str(rm.get("reason", "")), "needs_sandbox_consent")
	assert_false(sm.is_sandbox_mode(), "mortal session remains unlatched")
	assert_false(sm.cheated, "mortal session remains uncheated")
	assert_eq(sm.state_revision, m_rev, "mortal state_revision unchanged")


# --- 2. Stale Revision, Invalid Target Rejections & Zero-Delta No-Ops ------------


func test_stale_revision_invalid_targets_and_zero_delta_noops() -> void:
	var s: GameSession = _make_session(2103, "observer", true)
	var humans: Array[String] = _collect_living_humans(s, 3)
	assert_true(humans.size() >= 2, "found at least 2 living humans")
	var npc_a: String = humans[0]
	var npc_b: String = humans[1]
	var place_id: String = str(s.db.peek_record("people", npc_a).get("location_id", ""))

	# Create a dead NPC and a Spirit Beast for rejection tests.
	var dead_id: String = s.db.add("people", {
		"name": "Cố Nhân",
		"alive": false,
		"is_player": false,
		"is_beast": false,
		"realm_index": 1,
		"stage": 0,
		"age": 90.0,
		"location_id": place_id,
		"linh_thach": 0.0,
	})
	var beast_id: String = s.db.add("people", {
		"name": "Hỏa Lân Thú",
		"alive": true,
		"is_player": false,
		"is_beast": true,
		"realm_index": 1,
		"stage": 0,
		"age": 50.0,
		"location_id": place_id,
		"linh_thach": 0.0,
	})
	var pl_only_ev: String = _find_player_only_event_template(s)
	assert_true(pl_only_ev != "", "found player-only event template in game data")

	var rev0: int = s.state_revision
	var rng0: int = s.rng.state

	# Stale revision mismatch -> stale_target.
	var r_stale: Dictionary = s.god_mode_op("grant_stones", {
		"target_id": npc_a,
		"amount": 100,
		"expected_state_revision": rev0 - 1,
	})
	assert_false(bool(r_stale.get("ok", true)), "stale expected_state_revision rejected")
	assert_eq(str(r_stale.get("reason", "")), "stale_target")

	# Unsupported op -> unsupported_op.
	var r_unsup: Dictionary = s.god_mode_op("not_a_real_op", {"target_id": npc_a})
	assert_false(bool(r_unsup.get("ok", true)), "invalid op rejected")
	assert_eq(str(r_unsup.get("reason", "")), "unsupported_op")

	# Dead target -> dead_target.
	var r_dead: Dictionary = s.god_mode_op("grant_stones", {"target_id": dead_id, "amount": 50})
	assert_false(bool(r_dead.get("ok", true)), "dead target rejected")
	assert_eq(str(r_dead.get("reason", "")), "dead_target")

	# Beast target -> beast_target.
	var r_beast: Dictionary = s.god_mode_op("grant_stones", {"target_id": beast_id, "amount": 50})
	assert_false(bool(r_beast.get("ok", true)), "beast target rejected")
	assert_eq(str(r_beast.get("reason", "")), "beast_target")

	# Duplicate pair on force_duel and edit_tie -> invalid_pair.
	var r_dup_duel: Dictionary = s.god_mode_op("force_duel", {"a_id": npc_a, "b_id": npc_a, "lethal": false})
	assert_false(bool(r_dup_duel.get("ok", true)), "duplicate duel combatants rejected")
	assert_eq(str(r_dup_duel.get("reason", "")), "invalid_pair")

	var r_dup_tie: Dictionary = s.god_mode_op("edit_tie", {"a_id": npc_a, "b_id": npc_a, "tie_kind": "feud"})
	assert_false(bool(r_dup_tie.get("ok", true)), "duplicate tie endpoints rejected")
	assert_eq(str(r_dup_tie.get("reason", "")), "invalid_pair")

	# Player-only event template on NPC -> player_only_template.
	var r_pl_ev: Dictionary = s.god_mode_op("trigger_event", {"target_id": npc_a, "event_id": pl_only_ev})
	assert_false(bool(r_pl_ev.get("ok", true)), "player-only event rejected on NPC")
	assert_eq(str(r_pl_ev.get("reason", "")), "player_only_template")

	# Zero-delta no-ops: draining from 0 purse, shifting Qi to 1.0x when already 1.0x, granting 0 stones.
	# Ensure npc_b has 0.0 purse via real drain first only if needed; or test grant 0 & qi 1.0x first before any log!
	var r_noop_grant: Dictionary = s.god_mode_op("grant_stones", {"target_id": npc_a, "amount": 0})
	assert_true(bool(r_noop_grant.get("ok", false)), "zero grant succeeds as no-op")
	assert_true(bool(r_noop_grant.get("noop", false)), "zero grant flagged noop: true")

	var r_noop_qi: Dictionary = s.god_mode_op("shift_land_qi", {"place_id": place_id, "qi_mult_divine": 1.0})
	assert_true(bool(r_noop_qi.get("ok", false)), "shift_land_qi to 1.0x when already 1.0x succeeds as no-op")
	assert_true(bool(r_noop_qi.get("noop", false)), "shift_land_qi to 1.0x flagged noop: true")

	# None of the rejections or no-ops bumped revision, intervention_count, log, or RNG!
	assert_eq(s.state_revision, rev0, "state_revision unchanged across rejections and no-ops")
	assert_eq(s.rng.state, rng0, "session.rng untouched across rejections and no-ops")
	assert_eq(_count_divine_events(s.db), 0, "zero divine events after rejections and no-ops")
	assert_eq(int(GameQuery.intervention_log(s).get("intervention_count", -1)), 0, "zero intervention_count")

	# Drain npc_b to 0, then verify draining again from empty purse is a clean no-op without bumping count.
	var bal_b: float = s.db.peek_purse(npc_b)
	if bal_b > 0.0:
		var r_empty: Dictionary = s.god_mode_op("drain_stones", {"target_id": npc_b, "amount": bal_b + 100.0})
		assert_ok(r_empty, "drained npc_b to zero")
	var cnt_before_empty_drain: int = int(GameQuery.intervention_log(s).get("intervention_count", 0))
	var rev_before_empty_drain: int = s.state_revision
	var r_noop_drain: Dictionary = s.god_mode_op("drain_stones", {"target_id": npc_b, "amount": 500.0})
	assert_true(bool(r_noop_drain.get("ok", false)), "draining empty purse returns ok: true")
	assert_true(bool(r_noop_drain.get("noop", false)), "draining empty purse returns noop: true")
	assert_eq(int(GameQuery.intervention_log(s).get("intervention_count", -1)), cnt_before_empty_drain, "empty drain does not bump intervention_count")
	assert_eq(s.state_revision, rev_before_empty_drain, "empty drain does not bump state_revision")

	# Matching expected_state_revision succeeds.
	var r_match: Dictionary = s.god_mode_op("grant_stones", {
		"target_id": npc_a,
		"amount": 25.0,
		"expected_state_revision": s.state_revision,
	})
	assert_ok(r_match, "matching expected_state_revision succeeds")


# --- 3. Deferred-Purse Conservation Regression -----------------------------------


func _dirty_person_purse_for_regression(db: WorldDB, pid: String, hidden_delta: float) -> float:
	db.ensure_person_slots()
	db.sync_purse(pid)
	var canonical_bal: float = db.peek_purse(pid)
	var sl: int = int(db.person_slots_view()[pid])
	var raw_rec: Dictionary = db.table_view("people")[pid] as Dictionary
	# Simulate WorldMoney deferred state: canonical balance lives in _purse_buf[sl],
	# while the underlying dict holds a stale balance (canonical - hidden_delta) with _purse_dirty[sl] == 1.
	# MoneyLedger.total_M() reads _purse_buf[sl], so M stays conserved before the op; if GodModeOps
	# omits sync_purse(pid) before WorldDB.put("people", rec), _note_person clears _purse_dirty[sl] = 0
	# and silently loses hidden_delta, blowing |gap_w| up to hidden_delta!
	raw_rec["linh_thach"] = canonical_bal - hidden_delta
	db._purse_buf[sl] = canonical_bal
	db._purse_dirty[sl] = 1
	db._any_purse_dirty = true
	return canonical_bal


func test_deferred_purse_conservation_regression_across_non_purse_edits() -> void:
	var s: GameSession = _make_session(2104, "observer", true)
	assert_true(s.db.count(WorldEconomy.TABLE) > 0, "market-enabled world required for conservation regression")

	# Run a real WorldMoney.season() pass via observer_step() so economy books & slots are live.
	var step0: Dictionary = s.observer_step()
	assert_ok(step0, "initial observer_step ran WorldMoney.season()")
	var pre_gap: float = absf(float(MoneyLedger.new(s.db, s.player).season_check().gap))
	assert_true(pre_gap < 1e-5, "pre-regression season_check |gap| < 1e-5 (got %.6f)" % pre_gap)

	# Pick a living realm < 4 human NPC so we can run all 4 non-purse ops on them.
	var pid: String = ""
	for cand in _collect_living_humans(s, 20):
		var crec: Dictionary = s.db.peek_record("people", cand)
		if int(crec.get("realm_index", 0)) < 4:
			pid = cand
			break
	assert_true(pid != "", "found living human NPC below max realm")

	# Ensure canonical balance >= 200 so stale dict balance stays non-negative.
	if s.db.peek_purse(pid) < 200.0:
		var r_seed: Dictionary = s.god_mode_op("grant_stones", {"target_id": pid, "amount": 250.0})
		assert_ok(r_seed, "seeded NPC purse cleanly via divine mint")

	# Find valid destination place and valid addable trait.
	var cur_loc: String = str(s.db.peek_record("people", pid).get("location_id", ""))
	var dest_loc: String = ""
	for raw_pl in s.db.all("places"):
		if raw_pl is Dictionary:
			var pl_d: Dictionary = raw_pl as Dictionary
			var pl_id: String = str(pl_d.get("id", ""))
			if pl_id != "" and pl_id != cur_loc and str(pl_d.get("type", "")).to_lower() != "sea" and not bool(pl_d.get("impassable", false)):
				dest_loc = pl_id
				break
	assert_true(dest_loc != "", "found valid destination place for relocate_npc")
	var trait_id: String = _find_addable_trait_for(s, pid)
	assert_true(trait_id != "", "found valid trait for edit_trait")

	var cur_r: int = int(s.db.peek_record("people", pid).get("realm_index", 0))
	var ops_to_test: Array = [
		{"op": "edit_trait", "params": {"target_id": pid, "add_trait": trait_id}},
		{"op": "advance_realm", "params": {"target_id": pid, "realm_index": mini(4, cur_r + 1), "stage": 0}},
		{"op": "relocate_npc", "params": {"target_id": pid, "place_id": dest_loc}},
		{"op": "adjust_lifespan", "params": {"target_id": pid, "delta_years": 25.0}},
	]

	for entry in ops_to_test:
		var op_name: String = str(entry["op"])
		var op_params: Dictionary = entry["params"] as Dictionary
		var canonical_bal: float = _dirty_person_purse_for_regression(s.db, pid, 77.25)
		var sl: int = int(s.db.person_slots_view()[pid])
		assert_eq(int(s.db.purse_dirty_view()[sl]), 1, "%s precondition: _purse_dirty[sl] == 1" % op_name)

		var ledger := MoneyLedger.new(s.db, s.player)
		var win: Dictionary = ledger.begin_intervention_window()
		var res: Dictionary = s.god_mode_op(op_name, op_params)
		assert_ok(res, "%s succeeded with dirty purse" % op_name)
		var wchk: Dictionary = ledger.check_intervention_window(win)

		assert_eq(int(s.db.purse_dirty_view()[sl]), 0, "%s flushed _purse_dirty[sl] to 0" % op_name)
		var persisted_lt: float = float((s.db.table_view("people")[pid] as Dictionary).get("linh_thach", -1.0))
		assert_near(persisted_lt, canonical_bal, 1e-5, "%s preserved canonical deferred purse on dict" % op_name)
		assert_true(bool(wchk.ok) and absf(float(wchk.gap_w)) < 1e-5, "%s conserved |gap_w| < 1e-5 (got %.6f)" % [op_name, float(wchk.gap_w)])

	# Next-tick conservation must also hold cleanly.
	var step1: Dictionary = s.observer_step()
	assert_ok(step1, "follow-up observer_step succeeded")
	var next_gap: float = absf(float(MoneyLedger.new(s.db, s.player).season_check().gap))
	assert_true(next_gap < 1e-5, "next-tick |season_check().gap| < 1e-5 (got %.6f)" % next_gap)


# --- 4. Spirit Stones & Sect Treasury --------------------------------------------


func test_spirit_stones_sect_treasury_and_player_target_routing() -> void:
	var s: GameSession = _make_session(2105, "observer", true)
	var humans: Array[String] = _collect_living_humans(s, 3)
	assert_true(humans.size() >= 2, "found 2 humans")
	var npc_a: String = humans[0]
	var host_id: String = humans[1]
	var sect_id: String = _find_first_active_sect(s)
	assert_true(sect_id != "", "found active sect")

	# 1. grant_stones clamped to 1,000,000 & conserved.
	var bal0: float = s.db.peek_purse(npc_a)
	var r_grant: Dictionary = s.god_mode_op("grant_stones", {"target_id": npc_a, "amount": 2500000.0})
	assert_ok(r_grant, "grant_stones over cap succeeds clamped")
	assert_near(float(r_grant.get("realized", 0.0)), 1000000.0, 1e-5, "grant clamped to 1,000,000")
	assert_near(s.db.peek_purse(npc_a), bal0 + 1000000.0, 1e-5, "NPC balance increased by 1,000,000")
	assert_true(absf(float(Dictionary(r_grant.get("conservation", {})).get("gap_w", 99.0))) < 1e-5, "grant |gap_w| < 1e-5")

	# 2. Fractional drain_stones (0.75) & clamp at 0.
	var r_frac: Dictionary = s.god_mode_op("drain_stones", {"target_id": npc_a, "amount": 123.75})
	assert_ok(r_frac, "fractional drain_stones succeeds")
	assert_near(float(r_frac.get("realized", 0.0)), 123.75, 1e-5, "fractional drain realized 123.75")
	assert_true(absf(float(Dictionary(r_frac.get("conservation", {})).get("gap_w", 99.0))) < 1e-5, "fractional drain |gap_w| < 1e-5")

	# 3. edit_sect_treasury grant clamp (1,000,000) and drain clamp (0..available).
	var tr0: float = float(s.db.peek_record("sects", sect_id).get("treasury", 0.0))
	var r_tr_g: Dictionary = s.god_mode_op("edit_sect_treasury", {"sect_id": sect_id, "mode": "grant", "amount": 5000000.0})
	assert_ok(r_tr_g, "sect treasury grant succeeds clamped")
	assert_near(float(r_tr_g.get("realized", 0.0)), 1000000.0, 1e-5, "sect treasury grant clamped to 1,000,000")
	assert_near(float(s.db.peek_record("sects", sect_id).get("treasury", 0.0)), tr0 + 1000000.0, 1e-5)
	assert_true(absf(float(Dictionary(r_tr_g.get("conservation", {})).get("gap_w", 99.0))) < 1e-5, "sect grant |gap_w| < 1e-5")

	var r_tr_d: Dictionary = s.god_mode_op("edit_sect_treasury", {"sect_id": sect_id, "delta_stones": -250.5})
	assert_ok(r_tr_d, "sect treasury fractional drain succeeds")
	assert_near(float(r_tr_d.get("realized", 0.0)), 250.5, 1e-5)
	assert_true(absf(float(Dictionary(r_tr_d.get("conservation", {})).get("gap_w", 99.0))) < 1e-5, "sect drain |gap_w| < 1e-5")

	# 4. Player-target routing in POSSESSED_SANDBOX via MoneyLedger.PLAYER + sync_player().
	var pos_res: Dictionary = s.possess_npc(host_id, true)
	assert_ok(pos_res, "possess_npc succeeded")
	assert_eq(s.session_mode(), GameSession.MODE_POSSESSED_SANDBOX)

	var pl_before: int = s.player.linh_thach
	var r_pl_g: Dictionary = s.god_mode_op("grant_stones", {"target_id": s.player.id, "amount": 400.9})
	assert_ok(r_pl_g, "player-target grant_stones succeeded")
	assert_near(float(r_pl_g.get("realized", 0.0)), 400.0, 1e-5, "player grant routes whole stones via MoneyLedger.PLAYER")
	assert_eq(s.player.linh_thach, pl_before + 400, "live player.linh_thach updated")
	assert_eq(int(s.db.peek_record("people", s.player.id).get("linh_thach", -1)), pl_before + 400, "sync_player() mirrored balance")
	assert_true(absf(float(Dictionary(r_pl_g.get("conservation", {})).get("gap_w", 99.0))) < 1e-5, "player grant |gap_w| < 1e-5")

	var r_pl_d: Dictionary = s.god_mode_op("drain_stones", {"target_id": s.player.id, "amount": 150.0})
	assert_ok(r_pl_d, "player-target drain_stones succeeded")
	assert_eq(s.player.linh_thach, pl_before + 250, "live player.linh_thach decremented")
	assert_true(absf(float(Dictionary(r_pl_d.get("conservation", {})).get("gap_w", 99.0))) < 1e-5, "player drain |gap_w| < 1e-5")
	assert_true(absf(float(MoneyLedger.new(s.db, s.player).season_check().gap)) < 1e-5, "cumulative season_check conserved")


# --- 5. Unique Artifact No-Duplication & Atomic Transfer (AC-OG-11) --------------


func test_unique_artifact_no_duplication_and_atomic_transfer_across_holders() -> void:
	var s: GameSession = _make_session(2106, "observer", true)
	var humans: Array[String] = _collect_living_humans(s, 3)
	assert_true(humans.size() >= 3, "found 3 living humans")
	var npc_a: String = humans[0]
	var npc_b: String = humans[1]
	var npc_c: String = humans[2]

	var uniq_tpl: String = _find_unique_named_template(s)
	assert_true(uniq_tpl != "", "found unique named artifact template")

	# Ensure the unique artifact exists and is held by npc_a.
	var r_init: Dictionary = s.god_mode_op("spawn_item", {
		"target_id": npc_a,
		"template_id": uniq_tpl,
		"confirm_transfer": true,
	})
	assert_ok(r_init, "initial spawn/transfer of unique artifact onto npc_a succeeded")
	var item_id: String = str(r_init.get("item_id", ""))
	assert_true(item_id != "", "resolved unique item_id")
	assert_eq(_count_unique_items_in_db(s.db, uniq_tpl), 1, "strictly 1 instance of unique artifact in DB")

	# Equip the unique artifact on npc_a.
	s.db.sync_purse(npc_a)
	var rec_a: Dictionary = s.db.get_record("people", npc_a)
	var eq_a: Array = Array(rec_a.get("equipped", [])).duplicate()
	if not eq_a.has(item_id):
		eq_a.append(item_id)
	rec_a["equipped"] = eq_a
	var es_a: Dictionary = (rec_a.get("equip_slots", {}) as Dictionary).duplicate() if rec_a.get("equip_slots") is Dictionary else {}
	es_a[item_id] = "weapon"
	rec_a["equip_slots"] = es_a
	s.db.put("people", rec_a)

	# 1. Spawning existing unique without confirm_transfer MUST reject with zero mutation!
	var rev_before_rej: int = s.state_revision
	var log_before_rej: int = int(GameQuery.intervention_log(s).get("intervention_count", 0))
	var r_rej: Dictionary = s.god_mode_op("spawn_item", {"target_id": npc_b, "template_id": uniq_tpl})
	assert_false(bool(r_rej.get("ok", true)), "duplicate unique spawn rejected without confirm_transfer")
	assert_eq(str(r_rej.get("reason", "")), "unique_exists_confirm_transfer")
	assert_true(bool(r_rej.get("needs_transfer_confirm", false)))
	assert_eq(str(r_rej.get("existing_item_id", "")), item_id)
	assert_eq(str(r_rej.get("current_holder_id", "")), npc_a)
	assert_eq(str(r_rej.get("location_kind", "")), "equipped")
	assert_eq(s.state_revision, rev_before_rej, "zero revision bump on unique transfer prompt")
	assert_eq(int(GameQuery.intervention_log(s).get("intervention_count", -1)), log_before_rej, "zero log entry on prompt")
	assert_eq(_count_unique_items_in_db(s.db, uniq_tpl), 1, "still strictly 1 instance")

	# 2. Re-calling with confirm_transfer: true atomically unequips npc_a, transfers to npc_b, logs once in WorldLedgers.
	var art_ledger_before: Array = Array(Dictionary(WorldLedgers.ensure(s.db).get("artifacts", {})).get(item_id, {}).get("events", []))
	var prev_prov_count: int = art_ledger_before.size()
	var r_xfer1: Dictionary = s.god_mode_op("spawn_item", {
		"target_id": npc_b,
		"template_id": uniq_tpl,
		"confirm_transfer": true,
	})
	assert_ok(r_xfer1, "confirmed unique transfer succeeded")
	assert_true(bool(r_xfer1.get("transferred", false)), "reported transferred: true")
	assert_eq(str(r_xfer1.get("item_id", "")), item_id, "same item_id preserved (no duplicate created)")
	assert_eq(_count_unique_items_in_db(s.db, uniq_tpl), 1, "still strictly 1 unique artifact after transfer")
	assert_eq(str(s.db.peek_record("items", item_id).get("owner_id", "")), npc_b, "ownership moved to npc_b")
	assert_false(Array(s.db.peek_record("people", npc_a).get("equipped", [])).has(item_id), "unequipped from npc_a.equipped")
	assert_false(Dictionary(s.db.peek_record("people", npc_a).get("equip_slots", {})).has(item_id), "removed from npc_a.equip_slots")

	var iv1: String = str(r_xfer1.get("intervention_id", ""))
	var art_events1: Array = Array(Dictionary(WorldLedgers.ensure(s.db).get("artifacts", {})).get(item_id, {}).get("events", []))
	assert_eq(art_events1.size(), prev_prov_count + 1, "WorldLedgers logged transfer strictly once")
	assert_eq(str((art_events1[art_events1.size() - 1] as Dictionary).get("cause_ref", "")), iv1, "WorldLedgers transfer carries cause_ref")
	assert_true(
		Array(r_xfer1.get("events", [])).any(
			func(e): return e is Dictionary and str(e.get("kind", "")) == "artifact_transferred" and str(e.get("cause_ref", "")) == iv1
		),
		"emitted artifact_transferred event with matching cause_ref"
	)

	# 3. Auctioned holder -> transfer_artifact cancels pending lot, clears consigned flags, and transfers to npc_c.
	var it_auc: Dictionary = s.db.get_record("items", item_id)
	it_auc["consigned"] = true
	it_auc["consigned_auction_id"] = "auc_test_unique"
	s.db.put("items", it_auc)
	s.db.put("auctions", {
		"id": "auc_test_unique",
		"status": "announced",
		"fire_season": s.season_index() + 4,
		"lots": [{
			"lot_id": "lot_u1",
			"item_id": item_id,
			"consignor_id": npc_b,
			"reserved_listing_fee": 50,
			"status": "pending",
		}],
	})
	var pv_auc: Dictionary = GameQuery.god_mode_preview(s, "transfer_artifact", {"target_id": npc_c, "item_id": item_id})
	assert_ok(pv_auc, "preview on auctioned unique succeeds")
	assert_eq(str(Dictionary(pv_auc.get("current_holder", {})).get("location_kind", "")), "auction")

	var r_xfer2: Dictionary = s.god_mode_op("transfer_artifact", {"target_id": npc_c, "item_id": item_id})
	assert_ok(r_xfer2, "transfer_artifact from auctioned lot succeeded")
	var it_post_auc: Dictionary = s.db.peek_record("items", item_id)
	assert_eq(str(it_post_auc.get("owner_id", "")), npc_c, "ownership moved to npc_c")
	assert_false(it_post_auc.has("consigned"), "consigned flag cleared")
	var lot_post: Dictionary = (Array(s.db.peek_record("auctions", "auc_test_unique").get("lots", []))[0] as Dictionary)
	assert_eq(str(lot_post.get("status", "")), "cancelled", "pending auction lot cancelled")
	assert_true(absf(float(Dictionary(r_xfer2.get("conservation", {})).get("gap_w", 99.0))) < 1e-5, "auction refund conserved |gap_w| < 1e-5")

	# 4. Escrowed holder -> transfer_artifact clears escrowed flag and transfers cleanly back to npc_a.
	var it_esc: Dictionary = s.db.get_record("items", item_id)
	it_esc["owner_id"] = "escrow:test_vault"
	it_esc["escrowed"] = true
	s.db.put("items", it_esc)
	var pv_esc: Dictionary = GameQuery.god_mode_preview(s, "transfer_artifact", {"target_id": npc_a, "item_id": item_id})
	assert_eq(str(Dictionary(pv_esc.get("current_holder", {})).get("location_kind", "")), "escrow")

	var r_xfer3: Dictionary = s.god_mode_op("transfer_artifact", {"target_id": npc_a, "item_id": item_id})
	assert_ok(r_xfer3, "transfer_artifact from escrow succeeded")
	var it_post_esc: Dictionary = s.db.peek_record("items", item_id)
	assert_eq(str(it_post_esc.get("owner_id", "")), npc_a)
	assert_false(it_post_esc.has("escrowed"), "escrowed flag cleared")
	assert_eq(_count_unique_items_in_db(s.db, uniq_tpl), 1, "still strictly 1 instance across all transfers")


# --- 6. Land Spirit Qi (AC-OG-13) ------------------------------------------------


func test_shift_land_qi_clamps_settled_cap_lift_cache_invalidation_and_reset() -> void:
	var s: GameSession = _make_session(2107, "observer", true)
	var place_id: String = _find_first_settled_place(s, 0.5)
	assert_true(place_id != "", "found settled place with density >= 0.5")

	var pl_orig: Dictionary = s.db.peek_record("places", place_id)
	var base_d: float = float(pl_orig.get("density", 1.0))
	var qi_d: Dictionary = pl_orig.get("qi", {}) as Dictionary
	var probe_person := {
		"id": "p_qi_probe",
		"location_id": place_id,
		"sect_id": "",
		"realm_index": 0,
		"stage": 0,
		"linh_can": {"elements": {"moc": 50.0}, "variants": {}},
	}

	# Populate TalentPlace, MapProduction, and WorldSimBackend caches before shifting.
	var q_base: float = TalentPlace.place_q(s.gd, s.db, probe_person, {})
	var _packed_base: PackedFloat64Array = TalentPlace.place_q_packed(s.gd, s.db, {})
	var db_id: int = s.db.get_instance_id()
	MapProduction._prod_places_cache[db_id] = [s.db.count("places"), []]
	WorldSimBackend._geo_cache[db_id] = {"sentinel": true}

	# 1. Floor clamp 0.01 -> 0.25.
	var r_lo: Dictionary = s.god_mode_op("shift_land_qi", {"place_id": place_id, "qi_mult_divine": 0.01})
	assert_ok(r_lo, "shift_land_qi low clamp succeeds")
	assert_near(float(r_lo.get("after", 0.0)), 0.25, 1e-5, "clamped to 0.25 floor")
	assert_false(MapProduction._prod_places_cache.has(db_id), "MapProduction cache invalidated")
	assert_false(WorldSimBackend._geo_cache.has(db_id), "WorldSimBackend geo bundle cache invalidated")

	# 2. Ceiling clamp 99.0 -> 5.0 lifts settled cap above 1.8 and refreshes TalentPlace cache.
	MapProduction._prod_places_cache[db_id] = [s.db.count("places"), []]
	WorldSimBackend._geo_cache[db_id] = {"sentinel": true}
	var r_hi: Dictionary = s.god_mode_op("shift_land_qi", {"place_id": place_id, "qi_mult_divine": 99.0})
	assert_ok(r_hi, "shift_land_qi high clamp succeeds")
	assert_near(float(r_hi.get("after", 0.0)), 5.0, 1e-5, "clamped to 5.0 ceiling")
	assert_false(MapProduction._prod_places_cache.has(db_id), "MapProduction cache invalidated on 5.0x")
	assert_false(WorldSimBackend._geo_cache.has(db_id), "WorldSimBackend cache invalidated on 5.0x")

	var pl_hi: Dictionary = s.db.peek_record("places", place_id)
	assert_near(float(pl_hi.get("qi_mult_divine", 0.0)), 5.0, 1e-5)
	var d4_eff: float = LandQi.effective_base_density(pl_hi)
	assert_near(d4_eff, base_d * 5.0, 1e-5)
	var stacked_hi: Dictionary = LandQi.stacked_density(
		s.gd, null, qi_d, d4_eff, 0.0, 0.0, 0.0, s.db, place_id, LandQi.divine_mult(pl_hi)
	)
	assert_true(float(stacked_hi.get("cap", 0.0)) > 1.8, "settled cap lifted above 1.8 under 5.0x (got %.3f)" % float(stacked_hi.get("cap", 0.0)))
	assert_near(float(stacked_hi.get("cap", 0.0)), maxf(1.8, d4_eff), 1e-5, "cap == maxf(1.8, d4_eff)")

	var q_hi: float = TalentPlace.place_q(s.gd, s.db, probe_person, {})
	assert_true(q_hi > q_base * 1.5, "TalentPlace.place_q reflects 5.0x blessing (%.3f -> %.3f)" % [q_base, q_hi])

	# 3. [Reset to 1.0x] erases qi_mult_divine and restores exact 1.8 cap & TalentPlace.place_q.
	var r_rst: Dictionary = s.god_mode_op("shift_land_qi", {"place_id": place_id, "qi_mult_divine": 1.0})
	assert_ok(r_rst, "shift_land_qi reset to 1.0x succeeds")
	assert_true(bool(r_rst.get("reset", false)), "reset flag set true")
	var pl_rst: Dictionary = s.db.peek_record("places", place_id)
	assert_false(pl_rst.has("qi_mult_divine"), "reset erases qi_mult_divine key")
	var stacked_rst: Dictionary = LandQi.stacked_density(
		s.gd, null, qi_d, LandQi.effective_base_density(pl_rst), 0.0, 0.0, 0.0, s.db, place_id, LandQi.divine_mult(pl_rst)
	)
	assert_near(float(stacked_rst.get("cap", 0.0)), 1.8, 1e-5, "reset restores exact 1.8 settled cap")
	assert_near(TalentPlace.place_q(s.gd, s.db, probe_person, {}), q_base, 1e-4, "TalentPlace.place_q restored on reset")


# --- 7. POSSESSED_SANDBOX Self-Target, Blocker & Between-Tick TieTick (AC-OG-24) -


func test_possessed_sandbox_self_target_blocker_and_lethal_self_lifespan() -> void:
	var spy_codex := _SpyCodexStore.new()
	var spy_ach := _SpyAchievementStore.new()
	var s: GameSession = _make_session(2108, "observer", true, false, spy_codex, spy_ach)
	var humans: Array[String] = _collect_living_humans(s, 3)
	assert_true(humans.size() >= 2, "found 2 humans")
	var host_id: String = humans[0]
	var other_id: String = humans[1]

	assert_ok(s.possess_npc(host_id, true), "possessed host into POSSESSED_SANDBOX")
	assert_eq(s.session_mode(), GameSession.MODE_POSSESSED_SANDBOX)
	spy_codex.write_calls = 0
	spy_ach.write_calls = 0

	var rev0: int = s.state_revision
	# 1. trigger_tribulation & force_duel reject s.player.id in POSSESSED_SANDBOX.
	var r_trib_self: Dictionary = s.god_mode_op("trigger_tribulation", {"target_id": s.player.id})
	assert_false(bool(r_trib_self.get("ok", true)), "trigger_tribulation rejects embodied player")
	assert_eq(str(r_trib_self.get("reason", "")), "cannot_target_embodied_player")

	var r_duel_a: Dictionary = s.god_mode_op("force_duel", {"a_id": s.player.id, "b_id": other_id, "lethal": false})
	assert_false(bool(r_duel_a.get("ok", true)), "force_duel rejects embodied player as a_id")
	assert_eq(str(r_duel_a.get("reason", "")), "cannot_target_embodied_player")

	var r_duel_b: Dictionary = s.god_mode_op("force_duel", {"a_id": other_id, "b_id": s.player.id, "lethal": true})
	assert_false(bool(r_duel_b.get("ok", true)), "force_duel rejects embodied player as b_id")
	assert_eq(str(r_duel_b.get("reason", "")), "cannot_target_embodied_player")
	assert_eq(s.state_revision, rev0, "rejected self-target ops did not bump state_revision")

	# 2. pending_blocker() guard rejects god_mode_op when a blocking prompt is active in POSSESSED_SANDBOX.
	s.pending_event = {"id": "test_blocker_ev", "title": "Pending Decision", "choices": []}
	assert_eq(str(s.pending_blocker().get("kind", "")), "event", "pending_blocker reports event")
	var r_blk: Dictionary = s.god_mode_op("grant_stones", {"target_id": other_id, "amount": 50})
	assert_false(bool(r_blk.get("ok", true)), "god_mode_op rejected while pending_blocker is active")
	assert_eq(str(r_blk.get("reason", "")), "pending_blocker")
	s.pending_event = {}

	# 3. Lethal adjust_lifespan killing s.player routes via SessionSuccession.end_life() + finalize_sandbox_death().
	# Ensure player age > 1.0 and realm base lifespan drops <= age with -500 years.
	s.player.realm_index = 0
	s.player.lifespan_bonus = 0.0
	if s.player.age < 20.0:
		s.player.age = 20.0
	s.sync_player(false)

	var r_kill_self: Dictionary = s.god_mode_op("adjust_lifespan", {"target_id": s.player.id, "delta_years": -500.0})
	assert_ok(r_kill_self, "lethal adjust_lifespan on possessed player succeeded")
	assert_true(bool(r_kill_self.get("self_target", false)), "flagged self_target: true")
	assert_true(bool(r_kill_self.get("fatal", false)), "flagged fatal: true")
	assert_true(bool(r_kill_self.get("finalized", false)), "auto-finalized sandbox death")
	assert_eq(s.session_mode(), GameSession.MODE_OBSERVER_GOD, "returned to OBSERVER_GOD")
	assert_eq(s.playthrough_status, GameSession.STATUS_OBSERVER, "playthrough_status == observer")
	assert_true(s.player == null, "s.player nulled after finalize_sandbox_death")
	assert_true(s.ticker.player == null, "s.ticker.player nulled after finalize_sandbox_death")
	assert_true(s.knowledge == null, "s.knowledge nulled after finalize_sandbox_death")
	assert_false(s.life_over, "s.life_over cleared to false")
	assert_false(bool(s.db.peek_record("people", host_id).get("alive", true)), "former possessed host marked dead")
	assert_true(bool(s.db.peek_record("people", host_id).get("prior_player", false)), "marked prior_player")
	assert_true(absf(float(Dictionary(r_kill_self.get("conservation", {})).get("gap_w", 99.0))) < 1e-5, "self-death |gap_w| < 1e-5")
	assert_true(absf(float(MoneyLedger.new(s.db, null).season_check().gap)) < 1e-5, "post-self-death season_check |gap| < 1e-5")
	assert_eq(spy_codex.write_calls, 0, "sandbox death wrote 0 CodexStore entries")
	assert_eq(spy_ach.write_calls, 0, "sandbox death wrote 0 AchievementStore entries")


func test_between_tick_npc_deaths_settle_once_and_flush_ties_synchronously() -> void:
	var s: GameSession = _make_session(2109, "observer", true)
	var humans: Array[String] = _collect_living_humans(s, 10)
	assert_true(humans.size() >= 7, "found enough living humans for 3 death paths + partners + duelist")
	var v_life: String = humans[0]
	var p_life: String = humans[1]
	var v_trib: String = humans[2]
	var p_trib: String = humans[3]
	var v_duel: String = humans[4]
	var p_duel: String = humans[5]
	var champion: String = humans[6]

	# Seed living ties on each of the 3 victims so TieTick.run() has real living ties to resolve.
	assert_ok(s.god_mode_op("edit_tie", {"a_id": v_life, "b_id": p_life, "tie_kind": "ket_nghia"}), "tied v_life")
	assert_ok(s.god_mode_op("edit_tie", {"a_id": v_trib, "b_id": p_trib, "tie_kind": "ket_nghia"}), "tied v_trib")
	assert_ok(s.god_mode_op("edit_tie", {"a_id": v_duel, "b_id": p_duel, "tie_kind": "ket_nghia"}), "tied v_duel")
	assert_false(s.db.ties_of(v_life).is_empty(), "v_life has live tie before death")
	assert_false(s.db.ties_of(v_trib).is_empty(), "v_trib has live tie before death")
	assert_false(s.db.ties_of(v_duel).is_empty(), "v_duel has live tie before death")

	# 1. Between-tick lethal adjust_lifespan on NPC.
	s.db.sync_purse(v_life)
	s.db.sync_age(v_life)
	var rl_rec: Dictionary = s.db.get_record("people", v_life)
	rl_rec["realm_index"] = 0
	rl_rec["lifespan_bonus"] = 0.0
	rl_rec["age"] = maxf(25.0, float(rl_rec.get("age", 25.0)))
	s.db.put("people", rl_rec)
	var r_d1: Dictionary = s.god_mode_op("adjust_lifespan", {"target_id": v_life, "delta_years": -500.0})
	assert_ok(r_d1, "lethal adjust_lifespan on NPC succeeded")
	assert_true(bool(r_d1.get("fatal", false)), "adjust_lifespan was fatal")
	assert_false(bool(s.db.peek_record("people", v_life).get("alive", true)), "v_life is dead")
	assert_true(s.db.ties_of(v_life).is_empty(), "TieTick.run cleared v_life living ties immediately")
	assert_true(TieTick.queued(s.db).is_empty(), "TieTick queue drained immediately after adjust_lifespan death")
	assert_true(absf(float(Dictionary(r_d1.get("conservation", {})).get("gap_w", 99.0))) < 1e-5, "lifespan death |gap_w| < 1e-5")

	# 2. Between-tick fatal trigger_tribulation on NPC (weakened realm-0 facing ascension step with use_odds_roll=true).
	s.db.sync_purse(v_trib)
	s.db.sync_age(v_trib)
	var rt_rec: Dictionary = s.db.get_record("people", v_trib)
	rt_rec["realm_index"] = 0
	rt_rec["stage"] = 0
	rt_rec["vitality"] = 0.05
	rt_rec["power"] = 1.0
	var tp_t: Dictionary = (rt_rec.get("thien_phu", {}) as Dictionary).duplicate() if rt_rec.get("thien_phu") is Dictionary else {}
	tp_t["dao_tam"] = 1.0
	tp_t["khi_van"] = 1.0
	rt_rec["thien_phu"] = tp_t
	s.db.put("people", rt_rec)
	var asc_step_id: String = str(TribulationRules.ascension_step(s.gd).get("id", ""))
	var r_d2: Dictionary = s.god_mode_op("trigger_tribulation", {
		"target_id": v_trib,
		"step_id": asc_step_id,
		"use_odds_roll": true,
	})
	assert_ok(r_d2, "trigger_tribulation on weakened NPC succeeded")
	assert_true(bool(r_d2.get("fatal", false)), "weakened realm-0 NPC died to ascension tribulation")
	assert_false(bool(s.db.peek_record("people", v_trib).get("alive", true)), "v_trib is dead")
	assert_true(s.db.ties_of(v_trib).is_empty(), "TieTick.run cleared v_trib living ties immediately")
	assert_true(TieTick.queued(s.db).is_empty(), "TieTick queue drained immediately after tribulation death")
	assert_true(absf(float(Dictionary(r_d2.get("conservation", {})).get("gap_w", 99.0))) < 1e-5, "tribulation death |gap_w| < 1e-5")

	# 3. Between-tick lethal force_duel (realm-4 champion vs weakened realm-0 v_duel).
	assert_ok(s.god_mode_op("advance_realm", {"target_id": champion, "realm_index": 4, "stage": 3}), "boosted champion to realm 4")
	s.db.sync_purse(v_duel)
	var rd_rec: Dictionary = s.db.get_record("people", v_duel)
	rd_rec["realm_index"] = 0
	rd_rec["stage"] = 0
	rd_rec["vitality"] = 0.2
	s.db.put("people", rd_rec)
	var r_d3: Dictionary = s.god_mode_op("force_duel", {"a_id": champion, "b_id": v_duel, "lethal": true})
	assert_ok(r_d3, "lethal force_duel succeeded")
	assert_eq(str(r_d3.get("loser_id", "")), v_duel, "weakened realm-0 v_duel lost to realm-4 champion")
	assert_false(bool(s.db.peek_record("people", v_duel).get("alive", true)), "v_duel is dead")
	assert_true(s.db.ties_of(v_duel).is_empty(), "TieTick.run cleared v_duel living ties immediately")
	assert_true(TieTick.queued(s.db).is_empty(), "TieTick queue drained immediately after lethal duel")
	assert_true(absf(float(Dictionary(r_d3.get("conservation", {})).get("gap_w", 99.0))) < 1e-5, "duel death |gap_w| < 1e-5")


# --- 8. Ties, Relocate, Preview Purity & Divine Ripples --------------------------


func test_ties_relocate_preview_purity_and_divine_ripples() -> void:
	var s: GameSession = _make_session(2110, "observer", true, true)
	var humans: Array[String] = _collect_living_humans(s, 6)
	assert_true(humans.size() >= 4, "found 4 living humans")
	var a_id: String = humans[0]
	var b_id: String = humans[1]
	var c_id: String = humans[2]
	var d_id: String = humans[3]

	# 1. Preview purity: god_mode_preview / preview_duel_odds / preview_tribulation_odds perform ZERO mutations & ZERO RNG draws.
	var place_id: String = str(s.db.peek_record("people", a_id).get("location_id", ""))
	var digest_pre: String = TestFixtures.state_digest(s)
	var rng_pre: int = s.rng.state
	var rev_pre: int = s.state_revision

	assert_ok(GameQuery.god_mode_preview(s, "grant_stones", {"target_id": a_id, "amount": 500}))
	assert_ok(GameQuery.god_mode_preview(s, "shift_land_qi", {"place_id": place_id, "qi_mult_divine": 3.0}))
	assert_ok(GameQuery.god_mode_preview(s, "adjust_lifespan", {"target_id": a_id, "delta_years": 50.0}))
	assert_ok(GameQuery.god_mode_preview(s, "force_duel", {"a_id": a_id, "b_id": b_id, "lethal": true}))
	assert_ok(GameQuery.preview_duel_odds(s, a_id, b_id))
	assert_ok(GameQuery.preview_tribulation_odds(s, a_id))

	assert_eq(TestFixtures.state_digest(s), digest_pre, "previews produced zero DB/state mutation")
	assert_eq(s.rng.state, rng_pre, "previews drew zero session.rng values")
	assert_eq(s.state_revision, rev_pre, "previews did not bump state_revision")

	# 2. edit_tie directional su_do (a_id = master, b_id = disciple).
	# Clear any existing master_id or su_do tie on b_id first so precondition is clean.
	s.db.sync_purse(b_id)
	var rb_pre: Dictionary = s.db.get_record("people", b_id)
	rb_pre["master_id"] = ""
	s.db.put("people", rb_pre)
	for t_old in s.db.ties_of(b_id):
		if Dictionary(t_old.get("pin", {})).has("su_do"):
			Ties.end_record(s.gd, s.db, t_old, "test_reset", s.season_index())
	var r_sd: Dictionary = s.god_mode_op("edit_tie", {"a_id": a_id, "b_id": b_id, "tie_kind": "su_do"})
	assert_ok(r_sd, "su_do edit_tie succeeded")
	assert_eq(str(s.db.peek_record("people", b_id).get("master_id", "")), a_id, "directional su_do set b.master_id == a_id")
	var t_ab: Dictionary = s.db.tie_between(a_id, b_id)
	assert_eq(str(Dictionary(t_ab.get("pin", {})).get("su_do", "")), a_id, "tie pin.su_do records master a_id")

	# 3. edit_tie feud.
	var r_feud: Dictionary = s.god_mode_op("edit_tie", {"a_id": a_id, "b_id": c_id, "tie_kind": "feud"})
	assert_ok(r_feud, "feud edit_tie succeeded")
	var t_ac: Dictionary = s.db.tie_between(a_id, c_id)
	assert_false(t_ac.is_empty(), "feud tie exists between a_id and c_id")

	# 4. edit_tie dao_lu with vow block -> rejected without override_vows, succeeds with override_vows: true.
	# Ensure c_id and d_id are adults, unmarried, unrelated, and place a celibacy vow trait on c_id.
	for pid_u in [c_id, d_id]:
		s.db.sync_purse(pid_u)
		s.db.sync_age(pid_u)
		var ru: Dictionary = s.db.get_record("people", pid_u)
		ru["age"] = maxf(25.0, float(ru.get("age", 25.0)))
		ru["parent_id"] = ""
		ru["master_id"] = ""
		for t_ex in s.db.ties_of(pid_u):
			if Dictionary(t_ex.get("pin", {})).has("dao_lu"):
				Ties.end_record(s.gd, s.db, t_ex, "test_reset", s.season_index())
		s.db.put("people", ru)
	var vow_trait: String = str(Ties.DAO_LU_VOW_BLOCKS[0])
	var rc_vow: Dictionary = s.db.get_record("people", c_id)
	var nt_c: Dictionary = (rc_vow.get("npc_traits", {}) as Dictionary).duplicate(true) if rc_vow.get("npc_traits") is Dictionary else {}
	nt_c["path"] = [vow_trait]
	rc_vow["npc_traits"] = nt_c
	s.db.put("people", rc_vow)

	var r_dl_rej: Dictionary = s.god_mode_op("edit_tie", {"a_id": c_id, "b_id": d_id, "tie_kind": "dao_lu", "override_vows": false})
	assert_false(bool(r_dl_rej.get("ok", true)), "dao_lu rejected under celibacy vow without override_vows")
	assert_eq(str(r_dl_rej.get("reason", "")), "vow_blocked")

	var r_dl_ok: Dictionary = s.god_mode_op("edit_tie", {"a_id": c_id, "b_id": d_id, "tie_kind": "dao_lu", "override_vows": true})
	assert_ok(r_dl_ok, "dao_lu succeeded with override_vows: true")
	assert_true(Dictionary(s.db.tie_between(c_id, d_id).get("pin", {})).has("dao_lu"), "dao_lu pin recorded")

	# 5. relocate_npc clears agent.travel and updates location_id.
	var dest_id: String = ""
	for raw_pl in s.db.all("places"):
		if raw_pl is Dictionary:
			var pld: Dictionary = raw_pl as Dictionary
			var pid_pl: String = str(pld.get("id", ""))
			if pid_pl != "" and pid_pl != place_id and str(pld.get("type", "")).to_lower() != "sea" and not bool(pld.get("impassable", false)):
				dest_id = pid_pl
				break
	assert_true(dest_id != "", "found destination place")
	s.db.sync_purse(a_id)
	var ra_tr: Dictionary = s.db.get_record("people", a_id)
	ra_tr["agent"] = {"tier": 1, "travel": {"dest": dest_id, "eta": 4}}
	s.db.put("people", ra_tr)

	var r_reloc: Dictionary = s.god_mode_op("relocate_npc", {"target_id": a_id, "place_id": dest_id})
	assert_ok(r_reloc, "relocate_npc succeeded")
	var ra_post: Dictionary = s.db.peek_record("people", a_id)
	assert_eq(str(ra_post.get("location_id", "")), dest_id, "location_id updated")
	assert_false(Dictionary(ra_post.get("agent", {})).has("travel"), "agent.travel cleared by relocate_npc")

	# 6. divine_touched audit flag & GameQuery.intervention_log() ripple retrieval.
	assert_true(bool(ra_post.get("divine_touched", false)), "touched NPC stamped divine_touched: true")
	assert_true(Array(s.observer_state().get("watchlist_npcs", [])).is_empty(), "divine_touched does not consume watchlist_npcs")

	var iv_sd: String = str(r_sd.get("intervention_id", ""))
	var log_tie: Dictionary = GameQuery.intervention_log(s, {"op_filter": "edit_tie", "page": 0, "page_size": 20})
	assert_ok(log_tie, "GameQuery.intervention_log succeeded")
	assert_true(int(log_tie.get("total", 0)) >= 3, "intervention_log recorded all edit_tie ops")
	var found_sd_ripple: bool = false
	for raw_it in Array(log_tie.get("items", [])):
		if raw_it is Dictionary and str((raw_it as Dictionary).get("intervention_id", "")) == iv_sd:
			var ripples: Array = Array((raw_it as Dictionary).get("ripples", []))
			for rp in ripples:
				if rp is Dictionary and str((rp as Dictionary).get("type", "")) == "tie_formed":
					found_sd_ripple = true
					break
	assert_true(found_sd_ripple, "GameQuery.intervention_log() retrieved downstream tie_formed ripple via cause_ref")


# --- 9. ObserverJournalStore Isolation & Roundtrip -------------------------------


func test_observer_journal_store_isolation_idempotency_and_roundtrip() -> void:
	var tmp_path: String = "user://test_observer_journal_%d_%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
	_temp_journal_paths.append(tmp_path)

	var spy_codex := _SpyCodexStore.new()
	var spy_ach := _SpyAchievementStore.new()

	var store = _ObserverJournalStore.load_from(tmp_path)
	assert_eq(store.unlocked_count(), 0, "fresh temp journal starts empty")
	assert_false(store.is_unlocked("first_divine_intervention"))

	# Idempotent record_milestone(): true strictly on first unlock, false on repeat.
	var first_ok: bool = store.record_milestone("first_divine_intervention", {"op": "grant_stones", "year": 1200})
	assert_true(first_ok, "first unlock returns true")
	var repeat_ok: bool = store.record_milestone("first_divine_intervention", {"op": "shift_land_qi"})
	assert_false(repeat_ok, "repeat unlock returns false (idempotent)")
	assert_true(store.record_milestone("shifted_dragon_vein", {"mult": 5.0}), "second distinct milestone returns true")
	assert_eq(store.unlocked_count(), 2, "2 milestones unlocked")

	# Save & reload roundtrip on temp user:// path.
	assert_true(store.save(), "ObserverJournalStore.save() succeeded")
	var reloaded = _ObserverJournalStore.load_from(tmp_path)
	assert_eq(reloaded.unlocked_count(), 2, "reloaded journal preserved 2 milestones")
	assert_true(reloaded.is_unlocked("first_divine_intervention"))
	assert_true(reloaded.is_unlocked("shifted_dragon_vein"))
	var e1: Dictionary = reloaded.get_entry("first_divine_intervention")
	assert_eq(str(Dictionary(e1.get("meta", {})).get("op", "")), "grant_stones", "original meta preserved without overwrite")
	assert_false(reloaded.record_milestone("first_divine_intervention"), "reloaded milestone remains idempotent")

	# CLI test-run arg isolation: automated flags resolve to pure in-memory "".
	var iso_demo: Dictionary = _ObserverJournalStore.resolve_path_from_args(PackedStringArray(["--demo"]))
	assert_true(bool(iso_demo.get("ok", false)))
	assert_eq(str(iso_demo.get("path", "BAD")), "", "--demo resolves to pure in-memory path")
	var iso_flag: Dictionary = _ObserverJournalStore.resolve_path_from_args(PackedStringArray(["--observer-journal-file=" + tmp_path]))
	assert_true(bool(iso_flag.get("ok", false)))
	assert_eq(str(iso_flag.get("path", "")), tmp_path, "explicit --observer-journal-file overrides isolation")

	# Zero touch to AchievementStore or CodexStore.
	assert_eq(spy_codex.write_calls, 0, "ObserverJournalStore never touches CodexStore")
	assert_eq(spy_ach.write_calls, 0, "ObserverJournalStore never touches AchievementStore")


# --- 10. Phase 2 Opening Gate QA Re-Verification Coverage Gaps -------------------


func _find_unlearned_technique_id(s: GameSession, existing_techs: Dictionary) -> String:
	var cfg: Dictionary = s.gd.cong_phap_file()
	for raw_t in Array(cfg.get("templates", [])):
		if raw_t is Dictionary:
			var tid: String = str((raw_t as Dictionary).get("id", "")).strip_edges()
			if tid != "" and not existing_techs.has(tid):
				return tid
	return ""


func _find_removable_health_trait(s: GameSession) -> String:
	var cat: Dictionary = NpcTraits.catalogue(s.gd)
	var kinds: Dictionary = cat.get("kind", {}) as Dictionary
	for tid_v in kinds.keys():
		var tid: String = str(tid_v)
		if str(kinds.get(tid, "")) == "health" and tid != "waning_years":
			return tid
	return ""


func _find_stat_mod_trait_not_on(s: GameSession, nt: Dictionary) -> Dictionary:
	var cat: Dictionary = NpcTraits.catalogue(s.gd)
	var by_id: Dictionary = cat.get("by_id", {}) as Dictionary
	var kinds: Dictionary = cat.get("kind", {}) as Dictionary
	var fallback: Dictionary = {}
	for tid_v in by_id.keys():
		var tid: String = str(tid_v)
		var k: String = str(kinds.get(tid, ""))
		if not (k in ["personality", "gained", "talent"]):
			continue
		if _GodModeOps._person_has_trait_pure(nt, cat, tid):
			continue
		var tdef: Dictionary = by_id[tid] as Dictionary
		if fallback.is_empty():
			fallback = {"id": tid, "kind": k, "has_mods": false}
		var mods_v: Variant = tdef.get("mods", tdef.get("stat_mods", null))
		if mods_v is Dictionary and not (mods_v as Dictionary).is_empty():
			return {"id": tid, "kind": k, "has_mods": true}
		if mods_v is Array and not (mods_v as Array).is_empty():
			return {"id": tid, "kind": k, "has_mods": true}
	return fallback


func _count_tribulation_death_events_for(db: WorldDB, pid: String) -> Array:
	var out: Array = []
	for raw_ev in db.table_view("events").values():
		if not (raw_ev is Dictionary):
			continue
		var ev: Dictionary = raw_ev as Dictionary
		if str(ev.get("type", "")) != "tribulation_death":
			continue
		var ppl: Array = Array(ev.get("people", []))
		var data: Dictionary = ev.get("data", {}) as Dictionary if ev.get("data") is Dictionary else {}
		if ppl.has(pid) or str(data.get("a", "")) == pid or str(data.get("person_id", "")) == pid:
			out.append(ev)
	return out


func test_grant_technique_happy_path_duplicate_noop_and_possessed_self_sync() -> void:
	var s: GameSession = _make_session(2111, "observer", true)
	var humans: Array[String] = _collect_living_humans(s, 3)
	assert_true(humans.size() >= 2, "found 2 living humans")
	var npc_id: String = humans[0]
	var host_id: String = humans[1]

	# 1. NPC happy path + duplicate no-op.
	var npc_techs0: Dictionary = (
		s.db.peek_record("people", npc_id).get("techniques", {}) as Dictionary
		if s.db.peek_record("people", npc_id).get("techniques") is Dictionary
		else {}
	)
	var tech_npc: String = _find_unlearned_technique_id(s, npc_techs0)
	assert_true(tech_npc != "", "found unlearned cong_phap template for NPC")

	var pv_npc: Dictionary = GameQuery.god_mode_preview(s, "grant_technique", {"target_id": npc_id, "technique_id": tech_npc})
	assert_ok(pv_npc, "grant_technique preview succeeded on NPC")
	assert_false(bool(pv_npc.get("noop", true)), "unlearned technique preview is not a no-op")
	assert_eq(int(pv_npc.get("delta", 0)), 1, "preview delta is +1 technique")

	var r_npc: Dictionary = s.god_mode_op("grant_technique", {
		"target_id": npc_id,
		"technique_id": tech_npc,
		"equip_main": true,
	})
	assert_ok(r_npc, "grant_technique succeeded on NPC")
	var rec_after: Dictionary = s.db.peek_record("people", npc_id)
	assert_true(Dictionary(rec_after.get("techniques", {})).has(tech_npc), "NPC learned granted technique")
	assert_eq(str(rec_after.get("main_tech", "")), tech_npc, "NPC equipped granted technique as main_tech")

	var rev_before_dup: int = s.state_revision
	var cnt_before_dup: int = int(GameQuery.intervention_log(s).get("intervention_count", 0))
	var r_dup: Dictionary = s.god_mode_op("grant_technique", {"target_id": npc_id, "technique_id": tech_npc})
	assert_ok(r_dup, "duplicate grant_technique returns ok: true")
	assert_true(bool(r_dup.get("noop", false)), "duplicate grant_technique returns noop: true")
	assert_eq(s.state_revision, rev_before_dup, "duplicate grant_technique does not bump state_revision")
	assert_eq(int(GameQuery.intervention_log(s).get("intervention_count", -1)), cnt_before_dup, "duplicate grant_technique does not bump intervention_count")

	# 2. POSSESSED_SANDBOX self-target sync + duplicate no-op.
	assert_ok(s.possess_npc(host_id, true), "possessed host into POSSESSED_SANDBOX")
	assert_eq(s.session_mode(), GameSession.MODE_POSSESSED_SANDBOX)
	var tech_pl: String = _find_unlearned_technique_id(s, s.player.techniques)
	assert_true(tech_pl != "", "found unlearned cong_phap template for embodied player")

	var r_pl: Dictionary = s.god_mode_op("grant_technique", {
		"target_id": s.player.id,
		"technique_id": tech_pl,
		"equip_main": true,
	})
	assert_ok(r_pl, "grant_technique on embodied player succeeded")
	assert_true(s.player.techniques.has(tech_pl), "live s.player.techniques updated")
	assert_eq(s.player.main_tech, tech_pl, "live s.player.main_tech updated")
	var pl_db_rec: Dictionary = s.db.peek_record("people", s.player.id)
	assert_true(Dictionary(pl_db_rec.get("techniques", {})).has(tech_pl), "DB people[player].techniques synced")
	assert_eq(str(pl_db_rec.get("main_tech", "")), tech_pl, "DB people[player].main_tech synced")

	var pl_rev_dup: int = s.state_revision
	var r_pl_dup: Dictionary = s.god_mode_op("grant_technique", {"target_id": s.player.id, "technique_id": tech_pl})
	assert_ok(r_pl_dup, "duplicate grant_technique on player returns ok: true")
	assert_true(bool(r_pl_dup.get("noop", false)), "duplicate grant_technique on player returns noop: true")
	assert_eq(s.state_revision, pl_rev_dup, "duplicate player grant_technique does not bump state_revision")


func test_trigger_arc_seam_zero_taint_or_phase4_seed() -> void:
	var s: GameSession = _make_session(2112, "observer", true)
	var humans: Array[String] = _collect_living_humans(s, 2)
	assert_true(humans.size() >= 1, "found living human NPC")
	var pid: String = humans[0]

	# Missing family rejects cleanly.
	var r_missing: Dictionary = s.god_mode_op("trigger_arc", {"target_id": pid})
	assert_false(bool(r_missing.get("ok", true)), "trigger_arc rejects missing family")
	assert_eq(str(r_missing.get("reason", "")), "missing_arc_family")

	var rev0: int = s.state_revision
	var rng0: int = s.rng.state
	var digest0: String = TestFixtures.state_digest(s)
	var cnt0: int = int(GameQuery.intervention_log(s).get("intervention_count", 0))

	var agency_exists: bool = ResourceLoader.exists("res://src/gameplay/world/npc_agency_engine.gd")
	var has_phase4: bool = false
	if agency_exists and ResourceLoader.exists("res://src/gameplay/world/npc_arc_engine.gd"):
		var scr: Variant = ResourceLoader.load("res://src/gameplay/world/npc_agency_engine.gd")
		has_phase4 = scr is Script and (scr as Script).has_method("seed_arc_for")

	if has_phase4:
		# 1. Invalid / unrecognized family rejects with `unknown_arc_family` and ZERO taint.
		var pv_bad: Dictionary = GameQuery.god_mode_preview(s, "trigger_arc", {"target_id": pid, "family": "nonexistent_arc_family"})
		var res_bad: Dictionary = s.god_mode_op("trigger_arc", {"target_id": pid, "family": "nonexistent_arc_family"})
		assert_false(bool(pv_bad.get("ok", true)), "Phase 4 active: unknown family preview returns ok: false")
		assert_eq(str(pv_bad.get("reason", "")), "unknown_arc_family", "unknown family preview reports unknown_arc_family")
		assert_false(bool(res_bad.get("ok", true)), "Phase 4 active: unknown family apply returns ok: false")
		assert_eq(str(res_bad.get("reason", "")), "unknown_arc_family", "unknown family apply reports unknown_arc_family")
		assert_eq(s.state_revision, rev0, "unknown_arc_family leaves state_revision unchanged")
		assert_eq(s.rng.state, rng0, "unknown_arc_family leaves session.rng untouched")
		assert_eq(int(GameQuery.intervention_log(s).get("intervention_count", -1)), cnt0, "unknown_arc_family leaves intervention_count unchanged")
		assert_eq(TestFixtures.state_digest(s), digest0, "unknown_arc_family leaves world state bit-identical")

		# Legacy UI alias ("vengeance" -> "blood_vendetta") normalizes cleanly in pure preview with zero taint.
		var pv_alias: Dictionary = GameQuery.god_mode_preview(s, "trigger_arc", {"target_id": pid, "family": "vengeance"})
		assert_ok(pv_alias, "Phase 4 active: legacy alias 'vengeance' preview normalizes cleanly")
		assert_eq(str(pv_alias.get("family", "")), "blood_vendetta", "legacy alias 'vengeance' maps to canonical 'blood_vendetta'")
		assert_eq(TestFixtures.state_digest(s), digest0, "preview of legacy alias leaves world state untouched")

		# 2. Valid canonical family "blood_vendetta" succeeds in preview & apply and records intervention_id.
		var pv: Dictionary = GameQuery.god_mode_preview(s, "trigger_arc", {"target_id": pid, "family": "blood_vendetta"})
		var res: Dictionary = s.god_mode_op("trigger_arc", {"target_id": pid, "family": "blood_vendetta"})
		assert_ok(pv, "Phase 4 active: trigger_arc preview succeeds for canonical blood_vendetta")
		assert_eq(str(pv.get("family", "")), "blood_vendetta", "preview returns canonical blood_vendetta")
		assert_ok(res, "Phase 4 active: trigger_arc apply seeds real blood_vendetta arc")
		assert_eq(str(res.get("family", "")), "blood_vendetta", "apply returns canonical blood_vendetta")
		assert_true(str(res.get("intervention_id", "")) != "", "Phase 4 trigger_arc records intervention_id")
		assert_true(str(Dictionary(res.get("result", {})).get("arc_id", "")) != "", "Phase 4 trigger_arc returns seeded arc_id")
	else:
		var pv: Dictionary = GameQuery.god_mode_preview(s, "trigger_arc", {"target_id": pid, "family": "vengeance"})
		var res: Dictionary = s.god_mode_op("trigger_arc", {"target_id": pid, "family": "vengeance"})
		assert_false(bool(pv.get("ok", true)), "Phase 4 pending: trigger_arc preview returns ok: false")
		assert_eq(str(pv.get("reason", "")), "arcs_phase4_pending", "preview reports arcs_phase4_pending")
		assert_false(bool(res.get("ok", true)), "Phase 4 pending: trigger_arc apply returns ok: false")
		assert_eq(str(res.get("reason", "")), "arcs_phase4_pending", "apply reports arcs_phase4_pending")
		assert_eq(s.state_revision, rev0, "arcs_phase4_pending leaves state_revision unchanged")
		assert_eq(s.rng.state, rng0, "arcs_phase4_pending leaves session.rng untouched")
		assert_eq(int(GameQuery.intervention_log(s).get("intervention_count", -1)), cnt0, "arcs_phase4_pending leaves intervention_count unchanged")
		assert_eq(TestFixtures.state_digest(s), digest0, "arcs_phase4_pending leaves world state bit-identical")


func test_trigger_event_happy_path_and_ineligible_rejection_zero_fallback() -> void:
	var s: GameSession = _make_session(2113, "observer", true)
	var humans: Array[String] = _collect_living_humans(s, 24)
	assert_true(humans.size() >= 1, "found living human NPCs")

	# 1. Real happy-path NPC-capable event using _GodModeOps.list_npc_eligible_events(s, pid).
	var chosen_pid: String = ""
	var eligible_list: Array = []
	for cand in humans:
		var evs: Array = _GodModeOps.list_npc_eligible_events(s, cand)
		if not evs.is_empty():
			chosen_pid = cand
			eligible_list = evs
			break
	assert_true(chosen_pid != "" and not eligible_list.is_empty(), "found living NPC with at least 1 eligible NPC-capable event")

	var chosen_tpl_id: String = str((eligible_list[0] as Dictionary).get("id", ""))
	assert_true(chosen_tpl_id != "", "resolved eligible event template id")
	var pv_ok: Dictionary = GameQuery.god_mode_preview(s, "trigger_event", {"target_id": chosen_pid, "event_id": chosen_tpl_id})
	assert_ok(pv_ok, "preview succeeded for eligible NPC-capable template '%s'" % chosen_tpl_id)
	assert_true(bool(pv_ok.get("npc_capable", false)), "preview reports npc_capable: true")

	var r_fire: Dictionary = s.god_mode_op("trigger_event", {"target_id": chosen_pid, "event_id": chosen_tpl_id})
	assert_ok(r_fire, "trigger_event fired eligible template '%s' cleanly" % chosen_tpl_id)
	assert_true(bool(r_fire.get("engine_fired", false)), "engine_fired == true (no fabricated fallback)")
	assert_eq(str(r_fire.get("event_id_template", "")), chosen_tpl_id)
	var iv_ev: String = str(r_fire.get("intervention_id", ""))
	assert_true(iv_ev != "", "trigger_event recorded intervention_id")
	var logged_eid: String = str(r_fire.get("logged_event_id", ""))
	if logged_eid != "":
		var ev_rec: Dictionary = s.db.peek_record("events", logged_eid)
		assert_eq(str(Dictionary(ev_rec.get("data", {})).get("cause_ref", "")), iv_ev, "logged NPC event carries cause_ref")

	# 2. Ineligible NPC-capable template MUST reject with event_ineligible and zero mutation / zero fallback.
	var all_npc_tpls: Array = _GodModeOps.list_npc_eligible_events(s, "")
	assert_true(all_npc_tpls.size() > 0, "global NPC-capable event catalog is non-empty")
	var inelig_pid: String = ""
	var inelig_tpl_id: String = ""
	for cand in humans:
		var cand_elig_map: Dictionary = {}
		for e_v in _GodModeOps.list_npc_eligible_events(s, cand):
			cand_elig_map[str((e_v as Dictionary).get("id", ""))] = true
		for raw_all in all_npc_tpls:
			var aid: String = str((raw_all as Dictionary).get("id", ""))
			if aid != "" and not cand_elig_map.has(aid):
				inelig_pid = cand
				inelig_tpl_id = aid
				break
		if inelig_tpl_id != "":
			break
	assert_true(inelig_pid != "" and inelig_tpl_id != "", "found an NPC-capable template ineligible for a living NPC")

	var rev_pre: int = s.state_revision
	var cnt_pre: int = int(GameQuery.intervention_log(s).get("intervention_count", 0))
	var digest_pre: String = TestFixtures.state_digest(s)

	var pv_rej: Dictionary = GameQuery.god_mode_preview(s, "trigger_event", {"target_id": inelig_pid, "event_id": inelig_tpl_id})
	assert_false(bool(pv_rej.get("ok", true)), "ineligible NPC-capable template rejected in preview")
	assert_eq(str(pv_rej.get("reason", "")), "event_ineligible", "preview rejects with event_ineligible")

	var r_rej: Dictionary = s.god_mode_op("trigger_event", {"target_id": inelig_pid, "event_id": inelig_tpl_id})
	assert_false(bool(r_rej.get("ok", true)), "ineligible NPC-capable template rejected on apply (zero fabricated fallback)")
	assert_eq(str(r_rej.get("reason", "")), "event_ineligible", "apply rejects with event_ineligible")
	assert_eq(s.state_revision, rev_pre, "event_ineligible did not bump state_revision")
	assert_eq(int(GameQuery.intervention_log(s).get("intervention_count", -1)), cnt_pre, "event_ineligible did not bump intervention_count")
	assert_eq(TestFixtures.state_digest(s), digest_pre, "event_ineligible left DB bit-identical")


func test_restore_vitality_clears_injuries_ailments_and_syncs_possessed_stat_sheet() -> void:
	var s: GameSession = _make_session(2114, "observer", true)
	var humans: Array[String] = _collect_living_humans(s, 3)
	assert_true(humans.size() >= 2, "found 2 living humans")
	var npc_id: String = humans[0]
	var host_id: String = humans[1]
	var health_tid: String = _find_removable_health_trait(s)
	assert_true(health_tid != "", "found removable health trait in NpcTraits catalogue")

	# 1. NPC injury/ailment/health-trait clearing + repeat no-op.
	s.db.sync_purse(npc_id)
	var nrec: Dictionary = s.db.get_record("people", npc_id)
	nrec["vitality"] = 0.35
	nrec["dan_doc"] = 45.0
	nrec["tam_ma"] = 30.0
	nrec["injuries"] = ["meridian_tear"]
	nrec["ailments"] = {"qi_burn": 2}
	nrec["trauma"] = 15.0
	nrec["poison"] = "blood_venom"
	NpcTraits.grant_v2(s.gd, nrec, health_tid, s.season_index(), s.db)
	s.db.put("people", nrec)

	var r_npc: Dictionary = s.god_mode_op("restore_vitality", {"target_id": npc_id})
	assert_ok(r_npc, "restore_vitality succeeded on injured NPC")
	var nrec_post: Dictionary = s.db.peek_record("people", npc_id)
	assert_near(float(nrec_post.get("vitality", 0.0)), 1.0, 1e-5, "NPC vitality restored to 1.0")
	assert_near(float(nrec_post.get("dan_doc", 9.0)), 0.0, 1e-5, "NPC dan_doc cleared to 0.0")
	assert_near(float(nrec_post.get("tam_ma", 9.0)), 0.0, 1e-5, "NPC tam_ma cleared to 0.0")
	for k_ail in ["injuries", "ailments", "trauma", "poison"]:
		assert_false(nrec_post.has(k_ail), "NPC ailment field '%s' erased" % k_ail)
	assert_true(_GodModeOps._removable_health_traits_pure(nrec_post).is_empty(), "NPC removable health traits cleared")

	var r_npc_noop: Dictionary = s.god_mode_op("restore_vitality", {"target_id": npc_id})
	assert_ok(r_npc_noop, "repeat restore_vitality succeeds as no-op")
	assert_true(bool(r_npc_noop.get("noop", false)), "repeat restore_vitality flagged noop: true")

	# 2. POSSESSED_SANDBOX self-target clearing + StatSheet sync.
	assert_ok(s.possess_npc(host_id, true), "possessed host into POSSESSED_SANDBOX")
	s.player.vitality = 0.35
	s.player.dan_doc = 40.0
	s.player.tam_ma = 85.0
	var tmp_p := {"npc_traits": s.player.npc_traits.duplicate(true)}
	NpcTraits.grant_v2(s.gd, tmp_p, health_tid, s.season_index(), s.db)
	s.player.npc_traits = (tmp_p.get("npc_traits", {}) as Dictionary).duplicate(true)
	s.sync_player(false)
	var prec_inj: Dictionary = s.db.get_record("people", s.player.id)
	prec_inj["injuries"] = ["shattered_dantian"]
	prec_inj["poison"] = "frost_toxin"
	s.db.put("people", prec_inj)

	var sheet_before: StatSheet = s.sheet()
	assert_true(sheet_before != null, "pre-restore StatSheet built")
	var r_self: Dictionary = s.god_mode_op("restore_vitality", {"target_id": s.player.id})
	assert_ok(r_self, "restore_vitality succeeded on embodied player")
	assert_near(s.player.vitality, 1.0, 1e-5, "s.player.vitality restored to 1.0")
	assert_near(s.player.dan_doc, 0.0, 1e-5, "s.player.dan_doc cleared to 0.0")
	assert_near(s.player.tam_ma, 0.0, 1e-5, "s.player.tam_ma cleared to 0.0")
	assert_true(
		_GodModeOps._removable_health_traits_pure({"npc_traits": s.player.npc_traits}).is_empty(),
		"s.player.npc_traits removable health traits cleared"
	)
	var pl_post: Dictionary = s.db.peek_record("people", s.player.id)
	assert_near(float(pl_post.get("vitality", 0.0)), 1.0, 1e-5, "DB player vitality synced to 1.0")
	assert_false(pl_post.has("injuries"), "DB player injuries cleared")
	assert_false(pl_post.has("poison"), "DB player poison cleared")

	var sheet_after: StatSheet = s.sheet()
	assert_true(sheet_after != null, "post-restore StatSheet rebuilt cleanly")
	# Compare live StatSheet against fresh StatSheet built from DB-synced record to confirm exact parity.
	var sheet_from_db: StatSheet = StatSheet.build(Character.from_dict(pl_post), s.gd, s.db, s.tree)
	assert_near(
		sheet_after.total("attack"),
		sheet_from_db.total("attack"),
		1e-4,
		"POSSESSED_SANDBOX StatSheet attack synced with DB after restore_vitality"
	)
	assert_near(
		sheet_after.total("cultivation_speed"),
		sheet_from_db.total("cultivation_speed"),
		1e-4,
		"POSSESSED_SANDBOX StatSheet cultivation_speed synced with DB after restore_vitality"
	)
	# Also verify StatSheet actually updated from injured/heart-demon state (or health trait penalties removed).
	var changed_any_stat: bool = (
		not is_equal_approx(sheet_after.total("attack"), sheet_before.total("attack"))
		or not is_equal_approx(sheet_after.total("attack_pct"), sheet_before.total("attack_pct"))
		or not is_equal_approx(sheet_after.total("health"), sheet_before.total("health"))
		or not is_equal_approx(sheet_after.total("khi_huyet_pct"), sheet_before.total("khi_huyet_pct"))
		or not is_equal_approx(sheet_after.total("cultivation_speed"), sheet_before.total("cultivation_speed"))
		or not is_equal_approx(sheet_after.total("cult_speed_pct"), sheet_before.total("cult_speed_pct"))
		or sheet_after.stat_keys().size() != sheet_before.stat_keys().size()
	)
	assert_true(changed_any_stat, "restore_vitality refreshed StatSheet away from injured/ailment state")


func test_edit_trait_add_and_remove_live_array_and_possessed_stat_sheet_refresh() -> void:
	var s: GameSession = _make_session(2115, "observer", true)
	var humans: Array[String] = _collect_living_humans(s, 3)
	assert_true(humans.size() >= 2, "found 2 living humans")
	var npc_id: String = humans[0]
	var host_id: String = humans[1]
	var cat: Dictionary = NpcTraits.catalogue(s.gd)

	# 1. NPC add_trait + remove_trait + repeat remove no-op.
	var npc_nt0: Dictionary = (
		s.db.peek_record("people", npc_id).get("npc_traits", {}) as Dictionary
		if s.db.peek_record("people", npc_id).get("npc_traits") is Dictionary
		else {}
	)
	var pick_npc: Dictionary = _find_stat_mod_trait_not_on(s, npc_nt0)
	var tid_npc: String = str(pick_npc.get("id", ""))
	assert_true(tid_npc != "", "found addable trait for NPC")

	var r_add_n: Dictionary = s.god_mode_op("edit_trait", {"target_id": npc_id, "add_trait": tid_npc})
	assert_ok(r_add_n, "edit_trait add_trait succeeded on NPC")
	var nt_n_after_add: Dictionary = Dictionary(s.db.peek_record("people", npc_id).get("npc_traits", {}))
	assert_true(_GodModeOps._person_has_trait_pure(nt_n_after_add, cat, tid_npc), "NPC live npc_traits contains added trait")

	var r_rem_n: Dictionary = s.god_mode_op("edit_trait", {"target_id": npc_id, "remove_trait": tid_npc})
	assert_ok(r_rem_n, "edit_trait remove_trait succeeded on NPC")
	assert_true(bool(r_rem_n.get("removed", false)), "remove_trait flagged removed: true")
	var nt_n_after_rem: Dictionary = Dictionary(s.db.peek_record("people", npc_id).get("npc_traits", {}))
	assert_false(_GodModeOps._person_has_trait_pure(nt_n_after_rem, cat, tid_npc), "NPC live npc_traits removed trait")

	var r_rem_noop: Dictionary = s.god_mode_op("edit_trait", {"target_id": npc_id, "remove_trait": tid_npc})
	assert_ok(r_rem_noop, "removing absent trait succeeds as no-op")
	assert_true(bool(r_rem_noop.get("noop", false)), "removing absent trait flagged noop: true")

	# 2. POSSESSED_SANDBOX self-target add_trait & remove_trait with StatSheet refresh (AC-OG-24).
	assert_ok(s.possess_npc(host_id, true), "possessed host into POSSESSED_SANDBOX")
	var pick_pl: Dictionary = _find_stat_mod_trait_not_on(s, s.player.npc_traits)
	var tid_pl: String = str(pick_pl.get("id", ""))
	assert_true(tid_pl != "", "found addable trait for embodied player")

	var r_add_pl: Dictionary = s.god_mode_op("edit_trait", {"target_id": s.player.id, "add_trait": tid_pl})
	assert_ok(r_add_pl, "edit_trait add_trait succeeded on embodied player")
	assert_true(_GodModeOps._person_has_trait_pure(s.player.npc_traits, cat, tid_pl), "s.player.npc_traits contains added trait")
	assert_true(
		_GodModeOps._person_has_trait_pure(Dictionary(s.db.peek_record("people", s.player.id).get("npc_traits", {})), cat, tid_pl),
		"DB people[player].npc_traits synced after add_trait"
	)
	var sheet_added: StatSheet = s.sheet()
	var sheet_added_db: StatSheet = StatSheet.build(
		Character.from_dict(s.db.peek_record("people", s.player.id)), s.gd, s.db, s.tree
	)
	assert_near(sheet_added.total("attack"), sheet_added_db.total("attack"), 1e-4, "StatSheet attack matches DB after add_trait")
	assert_near(sheet_added.total("cultivation_speed"), sheet_added_db.total("cultivation_speed"), 1e-4, "StatSheet cultivation_speed matches DB after add_trait")

	var r_rem_pl: Dictionary = s.god_mode_op("edit_trait", {"target_id": s.player.id, "remove_trait": tid_pl})
	assert_ok(r_rem_pl, "edit_trait remove_trait succeeded on embodied player")
	assert_true(bool(r_rem_pl.get("removed", false)), "player remove_trait flagged removed: true")
	assert_false(_GodModeOps._person_has_trait_pure(s.player.npc_traits, cat, tid_pl), "s.player.npc_traits removed trait")
	assert_false(
		_GodModeOps._person_has_trait_pure(Dictionary(s.db.peek_record("people", s.player.id).get("npc_traits", {})), cat, tid_pl),
		"DB people[player].npc_traits synced after remove_trait"
	)
	var sheet_removed: StatSheet = s.sheet()
	var sheet_removed_db: StatSheet = StatSheet.build(
		Character.from_dict(s.db.peek_record("people", s.player.id)), s.gd, s.db, s.tree
	)
	assert_near(sheet_removed.total("attack"), sheet_removed_db.total("attack"), 1e-4, "StatSheet attack matches DB after remove_trait")
	assert_near(sheet_removed.total("cultivation_speed"), sheet_removed_db.total("cultivation_speed"), 1e-4, "StatSheet cultivation_speed matches DB after remove_trait")


func test_marketless_grant_stones_and_sect_treasury_create_zero_m_books() -> void:
	# Council P1-E1: On a marketless DB (WorldEconomy.TABLE == 0), grant_stones / drain_stones /
	# edit_sect_treasury update balances cleanly AND MUST NOT create money:m_books!
	var s: GameSession = _make_session(2116, "observer", true)
	for ek in s.db.table_view(WorldEconomy.TABLE).keys().duplicate():
		s.db.remove(WorldEconomy.TABLE, str(ek))
	if s.db.has_record("money", "m_books"):
		s.db.remove("money", "m_books")
	assert_eq(s.db.count(WorldEconomy.TABLE), 0, "precondition: WorldEconomy.TABLE count == 0")
	assert_false(s.db.has_record("money", "m_books"), "precondition: no money:m_books record")

	var humans: Array[String] = _collect_living_humans(s, 3)
	assert_true(humans.size() >= 2, "found 2 living humans")
	var npc_id: String = humans[0]
	var host_id: String = humans[1]
	var sect_id: String = _find_first_active_sect(s)
	assert_true(sect_id != "", "found active sect")

	# 1. NPC grant_stones & drain_stones on marketless DB.
	var bal0: float = s.db.peek_purse(npc_id)
	var rg_n: Dictionary = s.god_mode_op("grant_stones", {"target_id": npc_id, "amount": 500.0})
	assert_ok(rg_n, "marketless NPC grant_stones succeeded")
	assert_near(s.db.peek_purse(npc_id), bal0 + 500.0, 1e-5, "marketless NPC balance increased by 500")
	assert_false(bool(Dictionary(rg_n.get("conservation", {})).get("market_enabled", true)), "market_enabled == false")
	assert_false(s.db.has_record("money", "m_books"), "marketless NPC grant_stones did NOT create m_books")

	var rd_n: Dictionary = s.god_mode_op("drain_stones", {"target_id": npc_id, "amount": 125.0})
	assert_ok(rd_n, "marketless NPC drain_stones succeeded")
	assert_near(s.db.peek_purse(npc_id), bal0 + 375.0, 1e-5, "marketless NPC balance decreased by 125")
	assert_false(s.db.has_record("money", "m_books"), "marketless NPC drain_stones did NOT create m_books")

	# 2. Sect treasury grant & drain on marketless DB.
	var tr0: float = float(s.db.peek_record("sects", sect_id).get("treasury", 0.0))
	var rg_s: Dictionary = s.god_mode_op("edit_sect_treasury", {"sect_id": sect_id, "mode": "grant", "amount": 800.0})
	assert_ok(rg_s, "marketless edit_sect_treasury grant succeeded")
	assert_near(float(s.db.peek_record("sects", sect_id).get("treasury", 0.0)), tr0 + 800.0, 1e-5, "marketless sect treasury increased by 800")
	assert_false(s.db.has_record("money", "m_books"), "marketless sect treasury grant did NOT create m_books")

	var rd_s: Dictionary = s.god_mode_op("edit_sect_treasury", {"sect_id": sect_id, "mode": "drain", "amount": 300.0})
	assert_ok(rd_s, "marketless edit_sect_treasury drain succeeded")
	assert_near(float(s.db.peek_record("sects", sect_id).get("treasury", 0.0)), tr0 + 500.0, 1e-5, "marketless sect treasury decreased by 300")
	assert_false(s.db.has_record("money", "m_books"), "marketless sect treasury drain did NOT create m_books")

	# 3. Embodied player grant_stones on marketless DB.
	assert_ok(s.possess_npc(host_id, true), "possessed host on marketless DB")
	var pl0: int = s.player.linh_thach
	var rg_p: Dictionary = s.god_mode_op("grant_stones", {"target_id": s.player.id, "amount": 250.0})
	assert_ok(rg_p, "marketless player grant_stones succeeded")
	assert_eq(s.player.linh_thach, pl0 + 250, "marketless player.linh_thach updated")
	assert_eq(int(s.db.peek_record("people", s.player.id).get("linh_thach", -1)), pl0 + 250, "marketless DB player balance synced")
	assert_false(s.db.has_record("money", "m_books"), "marketless player grant_stones did NOT create m_books")


func test_transfer_artifact_hardening_player_consigned_sealing_live_auction_and_destroyed() -> void:
	# Council P1-E2 & CL-P2:
	# 1) Embodied-player consigned-lot refund updates BOTH s.player.linh_thach & db.people[player.id]["linh_thach"]
	#    off-ledger (without inflating m_books.minted["divine"]) and erases "consignor_id".
	# 2) Sealing-job reserved item rejects with item_reserved_in_sealing_job & zero mutation.
	# 3) Active live-auction lot rejects with lot_active_in_live_auction & zero mutation.
	# 4) Destroyed unique artifact rejects with artifact_destroyed & zero mutation.
	var s: GameSession = _make_session(2117, "observer", true)
	assert_true(s.db.count(WorldEconomy.TABLE) > 0, "market-enabled DB for m_books minted check")
	var humans: Array[String] = _collect_living_humans(s, 4)
	assert_true(humans.size() >= 3, "found 3 living humans")
	var host_id: String = humans[0]
	var npc_b: String = humans[1]
	var npc_c: String = humans[2]

	assert_ok(s.possess_npc(host_id, true), "possessed host into POSSESSED_SANDBOX")
	var uniq_tpl: String = _find_unique_named_template(s)
	assert_true(uniq_tpl != "", "found unique named artifact template")

	var r_spawn: Dictionary = s.god_mode_op("spawn_item", {
		"target_id": s.player.id,
		"template_id": uniq_tpl,
		"confirm_transfer": true,
	})
	assert_ok(r_spawn, "placed unique artifact on embodied player")
	var item_id: String = str(r_spawn.get("item_id", ""))
	assert_true(item_id != "", "resolved unique item_id")

	# 1. Embodied-player consigned-lot refund off-ledger + erases "consignor_id".
	var it_c: Dictionary = s.db.get_record("items", item_id)
	it_c["consigned"] = true
	it_c["consignor_id"] = s.player.id
	it_c["consigned_auction_id"] = "auc_player_consign_qa"
	s.db.put("items", it_c)
	s.db.put("auctions", {
		"id": "auc_player_consign_qa",
		"status": "announced",
		"fire_season": s.season_index() + 3,
		"lots": [{
			"lot_id": "lot_pl_1",
			"item_id": item_id,
			"consignor_id": s.player.id,
			"reserved_listing_fee": 140,
			"status": "pending",
		}],
	})
	var pl_lt_before: int = s.player.linh_thach
	var books_before: Dictionary = s.db.peek_record("money", "m_books")
	var divine_mint_before: float = float(Dictionary(books_before.get("minted", {})).get("divine", 0.0))

	var r_pl_xfer: Dictionary = s.god_mode_op("transfer_artifact", {"target_id": npc_b, "item_id": item_id})
	assert_ok(r_pl_xfer, "transfer_artifact from embodied player consigned lot succeeded")
	assert_eq(s.player.linh_thach, pl_lt_before + 140, "s.player.linh_thach refunded 140 deposit")
	assert_eq(
		int(s.db.peek_record("people", s.player.id).get("linh_thach", -1)),
		pl_lt_before + 140,
		"db.people[player.id].linh_thach refunded 140 deposit"
	)
	var books_after: Dictionary = s.db.peek_record("money", "m_books")
	var divine_mint_after: float = float(Dictionary(books_after.get("minted", {})).get("divine", 0.0))
	assert_near(
		divine_mint_after,
		divine_mint_before,
		1e-5,
		"embodied-player consigned-lot refund MUST NOT inflate m_books.minted['divine']"
	)
	var it_after_c: Dictionary = s.db.peek_record("items", item_id)
	assert_eq(str(it_after_c.get("owner_id", "")), npc_b, "artifact transferred to npc_b")
	assert_false(it_after_c.has("consignor_id"), "transfer_artifact erased 'consignor_id'")
	assert_false(it_after_c.has("consigned"), "transfer_artifact erased 'consigned'")

	# 2. Item locked in s.player.sealing_job (reserved_reason == "talisman_sealing") -> item_reserved_in_sealing_job.
	var it_seal: Dictionary = s.db.get_record("items", item_id)
	it_seal["owner_id"] = s.player.id
	it_seal["reserved_reason"] = "talisman_sealing"
	s.db.put("items", it_seal)
	s.player.sealing_job = {"id": "seal_qa_1", "reserved_items": [item_id]}
	var rev_seal: int = s.state_revision
	var digest_seal: String = TestFixtures.state_digest(s)

	var pv_seal: Dictionary = GameQuery.god_mode_preview(s, "transfer_artifact", {"target_id": npc_c, "item_id": item_id})
	assert_false(bool(pv_seal.get("ok", true)), "sealing-reserved item rejected in preview")
	assert_eq(str(pv_seal.get("reason", "")), "item_reserved_in_sealing_job")
	var r_seal: Dictionary = s.god_mode_op("transfer_artifact", {"target_id": npc_c, "item_id": item_id})
	assert_false(bool(r_seal.get("ok", true)), "sealing-reserved item rejected on apply")
	assert_eq(str(r_seal.get("reason", "")), "item_reserved_in_sealing_job")
	assert_eq(s.state_revision, rev_seal, "sealing rejection did not bump state_revision")
	assert_eq(TestFixtures.state_digest(s), digest_seal, "sealing rejection caused zero DB mutation")

	# Clear sealing lock before next guard test.
	s.player.sealing_job = {}
	var it_unseal: Dictionary = s.db.get_record("items", item_id)
	it_unseal.erase("reserved_reason")
	s.db.put("items", it_unseal)

	# 3. Active live-auction lot (live_state.active == true) -> lot_active_in_live_auction.
	s.db.put("auctions", {
		"id": "auc_live_block_qa",
		"status": "open",
		"fire_season": s.season_index(),
		"live_state": {"active": true, "lot_idx": 0},
		"lots": [{
			"lot_id": "lot_live_0",
			"item_id": item_id,
			"consignor_id": npc_b,
			"reserved_listing_fee": 80,
			"status": "pending",
		}],
	})
	var rev_live: int = s.state_revision
	var digest_live: String = TestFixtures.state_digest(s)

	var pv_live: Dictionary = GameQuery.god_mode_preview(s, "transfer_artifact", {"target_id": npc_c, "item_id": item_id})
	assert_false(bool(pv_live.get("ok", true)), "active live-auction lot rejected in preview")
	assert_eq(str(pv_live.get("reason", "")), "lot_active_in_live_auction")
	var r_live: Dictionary = s.god_mode_op("transfer_artifact", {"target_id": npc_c, "item_id": item_id})
	assert_false(bool(r_live.get("ok", true)), "active live-auction lot rejected on apply")
	assert_eq(str(r_live.get("reason", "")), "lot_active_in_live_auction")
	assert_eq(s.state_revision, rev_live, "live-auction rejection did not bump state_revision")
	assert_eq(TestFixtures.state_digest(s), digest_live, "live-auction rejection caused zero DB mutation")
	s.db.remove("auctions", "auc_live_block_qa")

	# 4. Destroyed unique artifact -> artifact_destroyed.
	var it_dest: Dictionary = s.db.get_record("items", item_id)
	it_dest["destroyed"] = true
	it_dest["status"] = "destroyed"
	it_dest["destroyed_year"] = s.year
	s.db.put("items", it_dest)
	var rev_dest: int = s.state_revision
	var digest_dest: String = TestFixtures.state_digest(s)

	var pv_dest: Dictionary = GameQuery.god_mode_preview(s, "transfer_artifact", {"target_id": npc_c, "item_id": item_id})
	assert_false(bool(pv_dest.get("ok", true)), "destroyed unique artifact rejected in preview")
	assert_eq(str(pv_dest.get("reason", "")), "artifact_destroyed")
	var r_dest: Dictionary = s.god_mode_op("transfer_artifact", {"target_id": npc_c, "item_id": item_id})
	assert_false(bool(r_dest.get("ok", true)), "destroyed unique artifact rejected on apply")
	assert_eq(str(r_dest.get("reason", "")), "artifact_destroyed")
	assert_eq(s.state_revision, rev_dest, "destroyed rejection did not bump state_revision")
	assert_eq(TestFixtures.state_digest(s), digest_dest, "destroyed rejection caused zero DB mutation")


func test_embodied_player_edit_tie_su_do_clear_and_relocate_reveals_knowledge() -> void:
	# CL-P1-7 & CL-P2:
	# 1) edit_tie su_do sets s.player.master_id == master_id and survives sync_player();
	#    edit_tie clear clears s.player.master_id and survives sync_player().
	# 2) relocate_npc on embodied player reveals destination in s.knowledge.
	var s: GameSession = _make_session(2118, "observer", true)
	var humans: Array[String] = _collect_living_humans(s, 3)
	assert_true(humans.size() >= 2, "found 2 living humans")
	var host_id: String = humans[0]
	var master_id: String = humans[1]

	assert_ok(s.possess_npc(host_id, true), "possessed host into POSSESSED_SANDBOX")
	assert_true(s.knowledge != null, "embodied player has live MapKnowledge")

	# Clean any prior master_id / su_do tie on embodied player.
	s.player.master_id = ""
	s.sync_player(false)
	for t_old in s.db.ties_of(s.player.id):
		if Dictionary(t_old.get("pin", {})).has("su_do"):
			Ties.end_record(s.gd, s.db, t_old, "test_reset", s.season_index())

	# 1a. su_do on embodied player survives sync_player().
	var r_sd: Dictionary = s.god_mode_op("edit_tie", {"a_id": master_id, "b_id": s.player.id, "tie_kind": "su_do"})
	assert_ok(r_sd, "edit_tie su_do succeeded on embodied player")
	assert_eq(s.player.master_id, master_id, "s.player.master_id set to master_id")
	s.sync_player(false)
	assert_eq(s.player.master_id, master_id, "s.player.master_id survives sync_player()")
	assert_eq(
		str(s.db.peek_record("people", s.player.id).get("master_id", "")),
		master_id,
		"DB people[player].master_id preserved after sync_player()"
	)

	# 1b. clear removes s.player.master_id and survives sync_player().
	var r_clr: Dictionary = s.god_mode_op("edit_tie", {"a_id": master_id, "b_id": s.player.id, "tie_kind": "clear"})
	assert_ok(r_clr, "edit_tie clear succeeded on embodied player")
	assert_eq(s.player.master_id, "", "s.player.master_id cleared by edit_tie clear")
	s.sync_player(false)
	assert_eq(s.player.master_id, "", "cleared s.player.master_id survives sync_player()")
	assert_eq(
		str(s.db.peek_record("people", s.player.id).get("master_id", "")),
		"",
		"DB people[player].master_id cleared after sync_player()"
	)

	# 2. relocate_npc on embodied player reveals destination in s.knowledge.
	var cur_pl: String = s.player.location_id
	var dest_id: String = ""
	for raw_pl in s.db.all("places"):
		if raw_pl is Dictionary:
			var pld: Dictionary = raw_pl as Dictionary
			var pl_id: String = str(pld.get("id", ""))
			if pl_id != "" and pl_id != cur_pl and str(pld.get("type", "")).to_lower() != "sea" and not bool(pld.get("impassable", false)):
				dest_id = pl_id
				break
	assert_true(dest_id != "", "found passable destination place")
	s.knowledge.places.erase(dest_id)
	assert_false(bool(s.knowledge.places.get(dest_id, false)), "precondition: destination hidden in s.knowledge")

	var r_rel: Dictionary = s.god_mode_op("relocate_npc", {"target_id": s.player.id, "place_id": dest_id})
	assert_ok(r_rel, "relocate_npc succeeded on embodied player")
	assert_eq(s.player.location_id, dest_id, "s.player.location_id moved to destination")
	assert_true(s.player.visited.has(dest_id), "destination added to s.player.visited")
	assert_true(bool(s.knowledge.places.get(dest_id, false)), "relocate_npc revealed destination in s.knowledge.places")


func test_trigger_tribulation_single_death_logging_localized_text_and_cause_ref() -> void:
	# CL-P1-2: fatal tribulation logs strictly ONE tribulation_death event with localized text
	# (never raw token "tribulation_death") + cause_ref == intervention_id.
	var s: GameSession = _make_session(2119, "observer", true)
	var humans: Array[String] = _collect_living_humans(s, 3)
	assert_true(humans.size() >= 1, "found living human NPC")
	var pid: String = humans[0]

	s.db.sync_purse(pid)
	s.db.sync_age(pid)
	var rec: Dictionary = s.db.get_record("people", pid)
	rec["realm_index"] = 0
	rec["stage"] = 0
	rec["vitality"] = 0.05
	rec["power"] = 1.0
	var tp: Dictionary = (rec.get("thien_phu", {}) as Dictionary).duplicate() if rec.get("thien_phu") is Dictionary else {}
	tp["dao_tam"] = 1.0
	tp["khi_van"] = 1.0
	rec["thien_phu"] = tp
	s.db.put("people", rec)

	var pre_deaths: Array = _count_tribulation_death_events_for(s.db, pid)
	var asc_step_id: String = str(TribulationRules.ascension_step(s.gd).get("id", ""))
	var res: Dictionary = s.god_mode_op("trigger_tribulation", {
		"target_id": pid,
		"step_id": asc_step_id,
		"use_odds_roll": true,
	})
	assert_ok(res, "trigger_tribulation succeeded")
	assert_true(bool(res.get("fatal", false)), "weakened realm-0 NPC perished in ascension tribulation")
	var iv_id: String = str(res.get("intervention_id", ""))
	assert_true(iv_id != "", "recorded intervention_id")

	var post_deaths: Array = _count_tribulation_death_events_for(s.db, pid)
	assert_eq(
		post_deaths.size() - pre_deaths.size(),
		1,
		"fatal tribulation logged strictly ONE tribulation_death event (got %d)" % (post_deaths.size() - pre_deaths.size())
	)
	var dev: Dictionary = post_deaths[post_deaths.size() - 1] as Dictionary
	var dev_txt: String = str(dev.get("text", "")).strip_edges()
	var dev_data: Dictionary = dev.get("data", {}) as Dictionary if dev.get("data") is Dictionary else {}
	assert_true(dev_txt != "" and dev_txt != "tribulation_death", "tribulation_death event text is localized prose, not raw token (got '%s')" % dev_txt)
	assert_eq(str(dev_data.get("cause_ref", "")), iv_id, "tribulation_death event carries matching cause_ref")
	assert_eq(str(dev_data.get("text_key", "")), "history.tribulation_death", "tribulation_death carries canonical text_key")

	# Verify EN ripple hydration via GameQuery.intervention_log never leaks raw "tribulation_death".
	var en_loc := Loc.new()
	en_loc.set_locale("en")
	var ilog: Dictionary = GameQuery.intervention_log(s, {"loc": en_loc, "op_filter": "trigger_tribulation", "page": 0, "page_size": 10})
	assert_ok(ilog, "intervention_log(trigger_tribulation) succeeded")
	var found_ripple: bool = false
	for raw_it in Array(ilog.get("items", [])):
		if raw_it is Dictionary and str((raw_it as Dictionary).get("intervention_id", "")) == iv_id:
			for raw_rp in Array((raw_it as Dictionary).get("ripples", [])):
				if raw_rp is Dictionary and str((raw_rp as Dictionary).get("type", "")) == "tribulation_death":
					found_ripple = true
					var rtitle: String = str((raw_rp as Dictionary).get("title", "")).strip_edges()
					assert_true(rtitle != "" and rtitle != "tribulation_death", "EN ripple title is localized (got '%s')" % rtitle)
	assert_true(found_ripple, "intervention_log surfaced tribulation_death ripple via cause_ref")


func test_edit_sect_politics_close_scripted_war_and_force_rebellion_cause_ref() -> void:
	# Council P1-8: divine peacemaking stamps cause_ref on sect_war_ended / sect_treaty_signed,
	# and force_rebellion stamps cause_ref on world:w_wars.
	var s: GameSession = _make_session(2120, "observer", true)
	var active_sects: Array[String] = []
	for raw_sec in s.db.all("sects"):
		if raw_sec is Dictionary and str((raw_sec as Dictionary).get("status", "active")) == "active":
			active_sects.append(str((raw_sec as Dictionary).get("id", "")))
	assert_true(active_sects.size() >= 3, "found at least 3 active sects")
	var sa_id: String = active_sects[0]
	var sb_id: String = active_sects[1]

	# 1. Open war then close via divine truce (close_scripted_war path).
	var r_war: Dictionary = s.god_mode_op("edit_sect_politics", {
		"action": "set_relation",
		"sect_id": sa_id,
		"other_sect_id": sb_id,
		"relation": "war",
	})
	assert_ok(r_war, "declared divine sect war")

	var r_peace: Dictionary = s.god_mode_op("edit_sect_politics", {
		"action": "set_relation",
		"sect_id": sa_id,
		"other_sect_id": sb_id,
		"relation": "truce",
		"truce_seasons": 12,
	})
	assert_ok(r_peace, "divine peacemaking (truce) succeeded")
	assert_true(bool(Dictionary(r_peace.get("result", {})).get("war_closed", false)), "closed active war via close_scripted_war")
	var iv_peace: String = str(r_peace.get("intervention_id", ""))
	assert_true(iv_peace != "", "peacemaking recorded intervention_id")

	var found_war_ended: bool = false
	var found_treaty_signed: bool = false
	for raw_ev in s.db.table_view("events").values():
		if not (raw_ev is Dictionary):
			continue
		var ev: Dictionary = raw_ev as Dictionary
		var etype: String = str(ev.get("type", ""))
		var edata: Dictionary = ev.get("data", {}) as Dictionary if ev.get("data") is Dictionary else {}
		if str(edata.get("cause_ref", "")) != iv_peace:
			continue
		if etype == "sect_war_ended":
			found_war_ended = true
		elif etype == "sect_treaty_signed":
			found_treaty_signed = true
	assert_true(found_war_ended, "divine peacemaking stamped cause_ref on sect_war_ended event")
	assert_true(found_treaty_signed, "divine peacemaking stamped cause_ref on sect_treaty_signed event")

	# 2. force_rebellion stamps cause_ref on world:w_wars (and vassal_rebellion event).
	var vassal_id: String = ""
	for sid_c in active_sects:
		var sr: Dictionary = s.db.peek_record("sects", sid_c)
		var lid: String = str(sr.get("lord_id", "")).strip_edges()
		if lid != "" and not Array(sr.get("wars", [])).has(lid) and str(Dictionary(sr.get("relation", {})).get(lid, "")) != "war":
			vassal_id = sid_c
			break
	if vassal_id == "":
		# Establish a clean active vassalage between active_sects[2] and active_sects[0].
		vassal_id = active_sects[2]
		var lord_id: String = active_sects[0]
		var vrec: Dictionary = s.db.get_record("sects", vassal_id)
		var lrec: Dictionary = s.db.get_record("sects", lord_id)
		vrec["lord_id"] = lord_id
		vrec["loyalty"] = 30.0
		vrec["loyalty_state"] = "loyal"
		var lvas: Array = Array(lrec.get("vassals", [])).duplicate()
		if not lvas.has(vassal_id):
			lvas.append(vassal_id)
		lrec["vassals"] = lvas
		s.db.put("sects", vrec)
		s.db.put("sects", lrec)

	var r_reb: Dictionary = s.god_mode_op("edit_sect_politics", {
		"action": "force_rebellion",
		"sect_id": vassal_id,
	})
	assert_ok(r_reb, "force_rebellion succeeded on vassal sect")
	var iv_reb: String = str(r_reb.get("intervention_id", ""))
	var reb_war_id: String = str(Dictionary(Dictionary(r_reb.get("result", {})).get("war", {})).get("id", ""))
	assert_true(iv_reb != "" and reb_war_id != "", "force_rebellion returned intervention_id and war.id")

	var w_wars_rec: Dictionary = s.db.peek_record("world", SectPolitics.WARS)
	var stamped_war_found: bool = false
	for raw_w in Array(w_wars_rec.get("wars", [])):
		if raw_w is Dictionary and str((raw_w as Dictionary).get("id", "")) == reb_war_id:
			assert_eq(str((raw_w as Dictionary).get("cause_ref", "")), iv_reb, "world:w_wars entry stamped with force_rebellion cause_ref")
			stamped_war_found = true
			break
	assert_true(stamped_war_found, "located rebellion war in world:w_wars with matching cause_ref")


func test_game_query_intervention_log_en_hydration_and_search() -> void:
	# Council P1-1 & CL-P1-9: verify op_label, localized EN summary, target_id/target_kind/target_name,
	# and search matching across NPC, Place, and Sect interventions.
	var s: GameSession = _make_session(2121, "observer", true)
	var humans: Array[String] = _collect_living_humans(s, 2)
	assert_true(humans.size() >= 1, "found living human")
	var pid: String = humans[0]
	var pname: String = str(s.db.peek_record("people", pid).get("name", pid))
	var place_id: String = _find_first_settled_place(s, 0.5)
	assert_true(place_id != "", "found settled place")
	var pl_name: String = str(s.db.peek_record("places", place_id).get("name", place_id))
	var sect_id: String = _find_first_active_sect(s)
	assert_true(sect_id != "", "found active sect")
	var sect_name: String = str(s.db.peek_record("sects", sect_id).get("name", sect_id))

	var r1: Dictionary = s.god_mode_op("grant_stones", {"target_id": pid, "amount": 750})
	var r2: Dictionary = s.god_mode_op("shift_land_qi", {"place_id": place_id, "qi_mult_divine": 2.5})
	var r3: Dictionary = s.god_mode_op("edit_sect_treasury", {"sect_id": sect_id, "mode": "grant", "amount": 1500})
	assert_ok(r1, "grant_stones succeeded")
	assert_ok(r2, "shift_land_qi succeeded")
	assert_ok(r3, "edit_sect_treasury succeeded")

	var en_loc := Loc.new()
	en_loc.set_locale("en")
	var log_all: Dictionary = GameQuery.intervention_log(s, {"loc": en_loc, "page": 0, "page_size": 20})
	assert_ok(log_all, "GameQuery.intervention_log(en) succeeded")
	assert_eq(int(log_all.get("total", 0)), 3, "intervention_log returned all 3 decrees")

	var by_iv: Dictionary = {}
	for raw_it in Array(log_all.get("items", [])):
		assert_true(raw_it is Dictionary)
		var it: Dictionary = raw_it as Dictionary
		var op_s: String = str(it.get("op", ""))
		var op_lbl: String = str(it.get("op_label", "")).strip_edges()
		var sum_s: String = str(it.get("summary", "")).strip_edges()
		assert_true(op_lbl != "" and op_lbl != op_s and not op_lbl.begins_with("[MISSING:"), "EN op_label hydrated cleanly (got '%s')" % op_lbl)
		assert_true(sum_s != "" and sum_s != op_s and not sum_s.begins_with("[MISSING:") and not sum_s.contains("Thiên đạo ban"), "EN summary hydrated cleanly (got '%s')" % sum_s)
		assert_true(str(it.get("target_id", "")) != "", "target_id populated")
		assert_true(str(it.get("target_kind", "")) in ["npc", "place", "sect", "world"], "target_kind valid")
		assert_true(str(it.get("target_name", "")) != "", "target_name populated")
		by_iv[str(it.get("intervention_id", ""))] = it

	var it_npc: Dictionary = by_iv[str(r1.get("intervention_id", ""))] as Dictionary
	assert_eq(str(it_npc.get("target_id", "")), pid)
	assert_eq(str(it_npc.get("target_kind", "")), "npc")
	assert_eq(str(it_npc.get("target_name", "")), pname)

	var it_pl: Dictionary = by_iv[str(r2.get("intervention_id", ""))] as Dictionary
	assert_eq(str(it_pl.get("target_id", "")), place_id)
	assert_eq(str(it_pl.get("target_kind", "")), "place")
	assert_eq(str(it_pl.get("target_name", "")), pl_name)

	var it_sec: Dictionary = by_iv[str(r3.get("intervention_id", ""))] as Dictionary
	assert_eq(str(it_sec.get("target_id", "")), sect_id)
	assert_eq(str(it_sec.get("target_kind", "")), "sect")
	assert_eq(str(it_sec.get("target_name", "")), sect_name)

	# Search matching by target_name (diacritic-folded), op_label, and intervention_id.
	var q_place: Dictionary = GameQuery.intervention_log(s, {"loc": en_loc, "search": TextNorm.fold(pl_name)})
	assert_true(
		int(q_place.get("total", 0)) >= 1
		and Array(q_place.get("items", [])).any(func(x): return str((x as Dictionary).get("intervention_id", "")) == str(r2.get("intervention_id", ""))),
		"search by diacritic-folded place name matches shift_land_qi decree"
	)
	var q_iv: Dictionary = GameQuery.intervention_log(s, {"loc": en_loc, "search": str(r3.get("intervention_id", ""))})
	assert_eq(int(q_iv.get("total", 0)), 1, "search by exact intervention_id matches strictly 1 decree")
	assert_eq(str((Array(q_iv.get("items", []))[0] as Dictionary).get("op", "")), "edit_sect_treasury")
	var q_lbl: Dictionary = GameQuery.intervention_log(s, {"loc": en_loc, "search": str(it_npc.get("op_label", ""))})
	assert_true(
		int(q_lbl.get("total", 0)) >= 1
		and Array(q_lbl.get("items", [])).any(func(x): return str((x as Dictionary).get("op", "")) == "grant_stones"),
		"search by hydrated EN op_label matches grant_stones decree"
	)
