extends DaoTestSuite
## Unit suite for Story 2.2 — Possession Validation & `GameQuery.possession_compare()` Parity (`AC-OG-14`):
## - Dead NPC rejection (`target_dead`) with zero taint / zero state mutation.
## - Spirit Beast (`is_beast == true`) rejection (`target_is_beast`) with zero taint / zero state mutation.
## - Compacted / archived stub (`compacted == true` or `archived_stub == true`) rejection
##   (`target_compacted_stub`) with zero taint / zero state mutation.
## - Direct host-to-host possession while already embodied (`player != null`) rejection
##   (`already_embodied`) with zero taint / zero state mutation.
## - Missing consent (`confirm_sandbox == false` while `sandbox_latched == false`) rejection
##   (`needs_sandbox_consent`) with zero taint / zero state mutation.
## - `GameQuery.possession_compare(s, pid)` parity for every rejected case and
##   `can_return_to_previous_host == true` with `previous_host_id` after detaching from a living prior host.


func _make_session(gd: GameData, seed_v: int, start_mode: String = "observer") -> GameSession:
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	s.ratings_background = false
	track_session(s)
	var spec: Dictionary = {
		"mode": "roll",
		"name": "Kiểm Chứng Nhập Thể",
		"gender": "male",
		"origin": "tan_tu",
	}
	var res: Dictionary = s.new_game_with_world(seed_v, spec, TestFixtures.cached_world(seed_v, gd), start_mode)
	assert_true(bool(res.get("ok", false)), "new_game_with_world(%s) succeeds" % start_mode)
	s.pending_event = {}
	return s


func _collect_living_humans(s: GameSession, want: int, exclude_id: String = "") -> Array[String]:
	var out: Array[String] = []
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
			out.append(pid)
			if out.size() >= want:
				break
	return out


func _find_or_seed_living_beast(s: GameSession) -> String:
	for raw_p in s.db.living():
		if raw_p is Dictionary and bool((raw_p as Dictionary).get("is_beast", false)):
			return str((raw_p as Dictionary).get("id", ""))
	var place_id: String = str((s.db.all("places")[0] as Dictionary).get("id", ""))
	return s.db.add(
		"people",
		{
			"name": "Huyền Lân Linh Thú",
			"alive": true,
			"is_player": false,
			"is_beast": true,
			"species": "tiger",
			"realm_index": 1,
			"stage": 0,
			"age": 15.0,
			"location_id": place_id,
			"home_id": place_id,
			"linh_thach": 0.0,
		}
	)


func _assert_untouched(
	s: GameSession,
	expected_sandbox: bool,
	expected_cheated: bool,
	expected_mode: String,
	rev_before: int,
	rng_before: int,
	digest_before: String,
	ctx: String
) -> void:
	assert_eq(s.is_sandbox_mode(), expected_sandbox, "%s: sandbox_latched untouched" % ctx)
	assert_eq(s.cheated, expected_cheated, "%s: cheated untouched" % ctx)
	assert_eq(s.session_mode(), expected_mode, "%s: session_mode untouched" % ctx)
	assert_eq(s.state_revision, rev_before, "%s: state_revision untouched" % ctx)
	assert_eq(s.rng.state, rng_before, "%s: rng untouched" % ctx)
	assert_eq(TestFixtures.state_digest(s), digest_before, "%s: world state untouched" % ctx)


func test_possess_rejects_dead_beast_compacted_archived_and_missing_consent_with_zero_taint() -> void:
	var gd: GameData = TestFixtures.small_game_data(false)
	var s: GameSession = _make_session(gd, 8201, "observer")
	assert_eq(s.session_mode(), GameSession.MODE_OBSERVER_READONLY)
	assert_false(s.is_sandbox_mode())
	assert_false(s.cheated)

	var humans: Array[String] = _collect_living_humans(s, 4)
	assert_true(humans.size() >= 4, "world provides at least 4 living human NPCs")
	var valid_pid: String = humans[0]
	var dead_pid: String = humans[1]
	var compacted_alive_pid: String = humans[2]
	var archived_pid: String = humans[3]
	var beast_pid: String = _find_or_seed_living_beast(s)
	assert_true(beast_pid != "", "found or seeded living Spirit Beast")

	# Prepare rejection fixtures.
	var dead_rec: Dictionary = s.db.get_record("people", dead_pid)
	dead_rec["alive"] = false
	dead_rec["death_year"] = s.year
	s.db.put("people", dead_rec)

	var comp_rec: Dictionary = s.db.get_record("people", compacted_alive_pid)
	comp_rec["compacted"] = true
	s.db.put("people", comp_rec)

	var arch_rec: Dictionary = s.db.get_record("people", archived_pid)
	arch_rec["archived_stub"] = true
	s.db.put("people", arch_rec)

	var rev0: int = s.state_revision
	var rng0: int = s.rng.state
	var dig0: String = TestFixtures.state_digest(s)

	# 1. Dead NPC rejection (`target_dead`)
	var r_dead: Dictionary = s.possess_npc(dead_pid, true)
	assert_false(bool(r_dead.get("ok", true)), "dead NPC rejected")
	assert_eq(str(r_dead.get("reason", "")), "target_dead")
	_assert_untouched(s, false, false, GameSession.MODE_OBSERVER_READONLY, rev0, rng0, dig0, "dead NPC")
	var pc_dead: Dictionary = GameQuery.possession_compare(s, dead_pid)
	assert_false(bool(pc_dead.get("can_possess", true)), "possession_compare blocks dead NPC")
	assert_eq(str(pc_dead.get("blocked_reason", "")), "target_dead")

	# 2. Spirit Beast rejection (`target_is_beast`)
	var r_beast: Dictionary = s.possess_npc(beast_pid, true)
	assert_false(bool(r_beast.get("ok", true)), "Spirit Beast rejected")
	assert_eq(str(r_beast.get("reason", "")), "target_is_beast")
	_assert_untouched(s, false, false, GameSession.MODE_OBSERVER_READONLY, rev0, rng0, dig0, "Spirit Beast")
	var pc_beast: Dictionary = GameQuery.possession_compare(s, beast_pid)
	assert_false(bool(pc_beast.get("can_possess", true)), "possession_compare blocks Spirit Beast")
	assert_eq(str(pc_beast.get("blocked_reason", "")), "target_is_beast")

	# 3a. Compacted stub (`compacted == true`, alive == true) rejection (`target_compacted_stub`)
	var r_comp: Dictionary = s.possess_npc(compacted_alive_pid, true)
	assert_false(bool(r_comp.get("ok", true)), "compacted stub rejected")
	assert_eq(str(r_comp.get("reason", "")), "target_compacted_stub")
	_assert_untouched(s, false, false, GameSession.MODE_OBSERVER_READONLY, rev0, rng0, dig0, "compacted stub")
	var pc_comp: Dictionary = GameQuery.possession_compare(s, compacted_alive_pid)
	assert_false(bool(pc_comp.get("can_possess", true)), "possession_compare blocks compacted stub")
	assert_eq(str(pc_comp.get("blocked_reason", "")), "target_compacted_stub")

	# 3b. Archived stub (`archived_stub == true`, alive == true) rejection (`target_compacted_stub`)
	var r_arch: Dictionary = s.possess_npc(archived_pid, true)
	assert_false(bool(r_arch.get("ok", true)), "archived stub rejected")
	assert_eq(str(r_arch.get("reason", "")), "target_compacted_stub")
	_assert_untouched(s, false, false, GameSession.MODE_OBSERVER_READONLY, rev0, rng0, dig0, "archived stub")

	# 4. Missing consent (`confirm_sandbox == false` while `sandbox_latched == false`) -> `needs_sandbox_consent`
	var r_noconsent: Dictionary = s.possess_npc(valid_pid, false)
	assert_false(bool(r_noconsent.get("ok", true)), "possess_npc without consent rejected")
	assert_eq(str(r_noconsent.get("reason", "")), "needs_sandbox_consent")
	_assert_untouched(s, false, false, GameSession.MODE_OBSERVER_READONLY, rev0, rng0, dig0, "missing consent")

	# Default 1-arg possess_npc(pid) also defaults confirm_sandbox=false and rejects with zero taint.
	var r_default_noconsent: Dictionary = s.possess_npc(valid_pid)
	assert_false(bool(r_default_noconsent.get("ok", true)), "1-arg possess_npc without consent rejected")
	assert_eq(str(r_default_noconsent.get("reason", "")), "needs_sandbox_consent")
	_assert_untouched(s, false, false, GameSession.MODE_OBSERVER_READONLY, rev0, rng0, dig0, "default missing consent")

	# possession_compare on eligible target while unlatched flags requires_sandbox_consent == true.
	var pc_valid: Dictionary = GameQuery.possession_compare(s, valid_pid)
	assert_true(bool(pc_valid.get("ok", false)))
	assert_true(bool(pc_valid.get("can_possess", false)), "eligible target can be possessed once consented")
	assert_eq(str(pc_valid.get("blocked_reason", "")), "")
	assert_true(bool(pc_valid.get("requires_sandbox_consent", false)), "requires_sandbox_consent == true while unlatched")

	# 5. Missing / unknown target IDs rejected with zero taint.
	var r_empty: Dictionary = s.possess_npc("", true)
	assert_false(bool(r_empty.get("ok", true)), "empty pid rejected")
	assert_eq(str(r_empty.get("reason", "")), "missing_target")
	var pc_empty: Dictionary = GameQuery.possession_compare(s, "")
	assert_false(bool(pc_empty.get("can_possess", true)))

	var r_unknown: Dictionary = s.possess_npc("p_nonexistent_999999", true)
	assert_false(bool(r_unknown.get("ok", true)), "unknown pid rejected")
	assert_eq(str(r_unknown.get("reason", "")), "missing_target")
	var pc_unknown: Dictionary = GameQuery.possession_compare(s, "p_nonexistent_999999")
	assert_false(bool(pc_unknown.get("can_possess", true)))
	_assert_untouched(s, false, false, GameSession.MODE_OBSERVER_READONLY, rev0, rng0, dig0, "missing/unknown target")


func test_direct_host_to_host_possession_rejected_when_embodied_and_return_to_previous_host_reported() -> void:
	var gd: GameData = TestFixtures.small_game_data(false)

	# 1. Embodied in MORTAL_PLAY (`sandbox_latched == false`) -> `already_embodied` with zero taint.
	var s_mortal: GameSession = _make_session(gd, 8202, "mortal")
	var mortal_pid: String = s_mortal.player.id
	var other_humans: Array[String] = _collect_living_humans(s_mortal, 2, mortal_pid)
	assert_true(other_humans.size() >= 2, "found living human NPCs in mortal world")
	var other_pid: String = other_humans[0]

	var rev_m: int = s_mortal.state_revision
	var rng_m: int = s_mortal.rng.state
	var dig_m: String = TestFixtures.state_digest(s_mortal)

	var r_m: Dictionary = s_mortal.possess_npc(other_pid, true)
	assert_false(bool(r_m.get("ok", true)), "direct host-to-host possession rejected in MORTAL_PLAY")
	assert_eq(str(r_m.get("reason", "")), "already_embodied")
	assert_eq(s_mortal.player.id, mortal_pid, "original mortal host still bound")
	_assert_untouched(s_mortal, false, false, GameSession.MODE_MORTAL_PLAY, rev_m, rng_m, dig_m, "mortal already_embodied")

	var pc_m: Dictionary = GameQuery.possession_compare(s_mortal, other_pid)
	assert_true(bool(pc_m.get("ok", false)))
	assert_false(bool(pc_m.get("can_possess", true)), "possession_compare blocks when embodied in MORTAL_PLAY")
	assert_eq(str(pc_m.get("blocked_reason", "")), "already_embodied")
	assert_eq(str(Dictionary(pc_m.get("current_host", {})).get("id", "")), mortal_pid)
	assert_false(bool(pc_m.get("can_return_to_previous_host", true)), "cannot return while embodied")

	# 2. Detach from living mortal host -> GameQuery.possession_compare reports can_return_to_previous_host == true
	#    with previous_host_id == mortal_pid.
	assert_ok(s_mortal.detach_to_observer(), "detach from living mortal host succeeds")
	assert_true(s_mortal.player == null)

	var pc_after_detach: Dictionary = GameQuery.possession_compare(s_mortal, other_pid)
	assert_true(bool(pc_after_detach.get("ok", false)))
	assert_true(bool(pc_after_detach.get("can_possess", false)), "can possess other_pid after detaching")
	assert_eq(str(pc_after_detach.get("blocked_reason", "")), "")
	assert_true(
		bool(pc_after_detach.get("can_return_to_previous_host", false)),
		"can_return_to_previous_host == true after detaching from living prior host"
	)
	assert_eq(
		str(pc_after_detach.get("previous_host_id", "")),
		mortal_pid,
		"previous_host_id matches detached living prior host"
	)
	var prior_ids: Array = Array(pc_after_detach.get("prior_hosts", [])).map(
		func(e): return str((e as Dictionary).get("id", ""))
	)
	assert_true(prior_ids.has(mortal_pid), "prior_hosts includes detached living host")

	var pc_prev_self: Dictionary = GameQuery.possession_compare(s_mortal, mortal_pid)
	assert_true(bool(pc_prev_self.get("can_possess", false)), "can re-possess detached living prior host")
	assert_true(bool(Dictionary(pc_prev_self.get("target", {})).get("is_prior_player", false)))
	assert_true(bool(pc_prev_self.get("can_return_to_previous_host", false)))
	assert_eq(str(pc_prev_self.get("previous_host_id", "")), mortal_pid)

	# 3. Embodied in POSSESSED_SANDBOX (`sandbox_latched == true`) -> direct host-to-host possession rejected
	#    with `already_embodied` and zero mutation.
	assert_ok(s_mortal.possess_npc(other_pid, true), "possess other_pid into POSSESSED_SANDBOX")
	assert_eq(s_mortal.session_mode(), GameSession.MODE_POSSESSED_SANDBOX)
	var third_pid: String = other_humans[1]
	var rev_sb: int = s_mortal.state_revision
	var rng_sb: int = s_mortal.rng.state
	var dig_sb: String = TestFixtures.state_digest(s_mortal)

	var r_sb: Dictionary = s_mortal.possess_npc(third_pid, true)
	assert_false(bool(r_sb.get("ok", true)), "direct host-to-host possession rejected in POSSESSED_SANDBOX")
	assert_eq(str(r_sb.get("reason", "")), "already_embodied")
	assert_eq(s_mortal.player.id, other_pid, "current possessed host remains bound")
	_assert_untouched(
		s_mortal, true, true, GameSession.MODE_POSSESSED_SANDBOX, rev_sb, rng_sb, dig_sb, "sandbox already_embodied"
	)

	var pc_sb: Dictionary = GameQuery.possession_compare(s_mortal, third_pid)
	assert_false(bool(pc_sb.get("can_possess", true)), "possession_compare blocks when embodied in POSSESSED_SANDBOX")
	assert_eq(str(pc_sb.get("blocked_reason", "")), "already_embodied")
	assert_false(bool(pc_sb.get("requires_sandbox_consent", true)), "already sandbox latched -> requires_sandbox_consent=false")
	assert_false(bool(pc_sb.get("can_return_to_previous_host", true)), "can_return_to_previous_host=false while embodied")


func test_possession_compare_parity_for_archived_and_s11_compacted_stubs() -> void:
	var gd: GameData = TestFixtures.small_game_data(false)
	var s: GameSession = _make_session(gd, 8203, "observer")
	var humans: Array[String] = _collect_living_humans(s, 2)
	assert_eq(humans.size(), 2)
	var archived_pid: String = humans[0]
	var s11_stub_pid: String = humans[1]

	# Case A: living record with archived_stub == true (compacted == false).
	var arch_rec: Dictionary = s.db.get_record("people", archived_pid)
	arch_rec["archived_stub"] = true
	s.db.put("people", arch_rec)
	var r_arch: Dictionary = s.possess_npc(archived_pid, true)
	assert_false(bool(r_arch.get("ok", true)), "possess_npc rejects archived_stub")
	assert_eq(str(r_arch.get("reason", "")), "target_compacted_stub")
	var pc_arch: Dictionary = GameQuery.possession_compare(s, archived_pid)
	assert_false(bool(pc_arch.get("can_possess", true)), "possession_compare blocks archived_stub")
	assert_eq(
		str(pc_arch.get("blocked_reason", "")),
		"target_compacted_stub",
		"possession_compare reports target_compacted_stub for archived_stub"
	)

	# Case B: real S11 compacted dead stub (alive == false and compacted == true).
	var s11_rec: Dictionary = s.db.get_record("people", s11_stub_pid)
	s11_rec["alive"] = false
	s11_rec["compacted"] = true
	s.db.put("people", s11_rec)
	var r_s11: Dictionary = s.possess_npc(s11_stub_pid, true)
	assert_false(bool(r_s11.get("ok", true)), "possess_npc rejects S11 compacted dead stub")
	var pc_s11: Dictionary = GameQuery.possession_compare(s, s11_stub_pid)
	assert_false(bool(pc_s11.get("can_possess", true)), "possession_compare blocks S11 compacted dead stub")
	assert_eq(
		str(r_s11.get("reason", "")),
		str(pc_s11.get("blocked_reason", "")),
		"possess_npc reason matches possession_compare blocked_reason on S11 compacted dead stub"
	)
