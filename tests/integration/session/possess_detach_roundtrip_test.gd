extends DaoTestSuite
## Integration suite for Story 2.2 — Possession & Detach Roundtrip (`AC-OG-02`, `AC-OG-03`, `AC-OG-14`, `AC-OG-15`):
## 1) Observer-born (`new_game(start_mode="observer")`) -> `possess_npc()` verifying all 5 `succeed_heir()`
##    lifecycle init steps + `s.knowledge == null` after detach.
## 2) Unclaimed `pending_tribulation_reward` cross-host isolation across detach, `finalize_sandbox_death()`,
##    and `possess_npc()`.
## 3) Active Phù Bảo `sealing_job` detach regression (`reserved_ink` refunded, `sealing_job == null`,
##    material `reserved == false`, `|gap_w| < 1e-5`).
## 4) Active consignment (`"announced"` AND `"open"`) & Claim Box detach regression through `fire_season`
##    with `|season_check().gap| < 1e-5`.
## 5) Natal Treasure (`Possess -> Tick -> Detach -> Observer Tick`) preservation (`AC-OG-15`).
## 6) Market-enabled AND Marketless (`WorldEconomy.TABLE <= 0`) Possess -> Action -> Detach -> Re-Possess
##    roundtrip verifying `observer_rating_anchor`, fractional purse dust, zero `"m_books"` in marketless,
##    `db.player_id()`, `ticker.player`, `|gap_w| < 1e-5`, single living `is_player`, `created_by` preservation,
##    and closed-set `Character.OWNED_OPTIONAL_KEYS` clear-stays-cleared vs world-owned metadata preservation.
## 7) Watchlist-32 pre-validation (rejects empty/invalid `replace_pid`, accepts valid `replace_pid`,
##    and allows empty `replace_pid` when host is ALREADY in `watchlist_npcs` at 32/32).
## 8) Heir-succession 3-arg `_promote_heir_purse(s, new_p, heir_id)` regression in market & marketless worlds.

const _SessionSuccession := preload("res://src/gameplay/session/session_succession.gd")
const _MarketAuctions := preload("res://src/gameplay/economy/market_auctions.gd")


func _make_observer_session(gd: GameData, seed_v: int, use_cached_world: bool = true) -> GameSession:
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	s.ratings_background = false
	track_session(s)
	var res: Dictionary
	if use_cached_world:
		res = s.new_game_with_world(seed_v, {}, TestFixtures.cached_world(seed_v, gd), "observer")
	else:
		res = s.new_game(seed_v, {}, null, "observer")
	assert_ok(res, "observer session initialized (seed=%d)" % seed_v)
	return s


func _make_loader_session(gd: GameData) -> GameSession:
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	s.ratings_background = false
	track_session(s)
	return s


func _collect_living_humans(s: GameSession, want: int, exclude_ids: Array = []) -> Array[String]:
	var out: Array[String] = []
	for raw_p in s.db.living():
		if not (raw_p is Dictionary):
			continue
		var p: Dictionary = raw_p as Dictionary
		var pid: String = str(p.get("id", ""))
		if (
			pid != ""
			and not exclude_ids.has(pid)
			and not bool(p.get("is_beast", false))
			and not bool(p.get("is_player", false))
			and not bool(p.get("compacted", false))
			and not bool(p.get("archived_stub", false))
		):
			out.append(pid)
			if out.size() >= want:
				break
	return out


func _count_living_players(db: WorldDB) -> int:
	var n: int = 0
	for raw_p in db.living():
		if raw_p is Dictionary and bool((raw_p as Dictionary).get("is_player", false)):
			n += 1
	return n


func _strip_markets(db: WorldDB) -> void:
	for e_rec in db.all(WorldEconomy.TABLE).duplicate():
		db.remove(WorldEconomy.TABLE, str((e_rec as Dictionary).id))
	if db.has_record(MoneyLedger.TABLE, MoneyLedger.BOOKS):
		db.remove(MoneyLedger.TABLE, MoneyLedger.BOOKS)


func _clear_random_tick_blockers(s: GameSession) -> void:
	# Random season-start hooks or way-glimpse rolls during a 1-season cultivate() are orthogonal
	# to Natal / roundtrip assertions; clear them so detach_to_observer() sees a clean turn boundary.
	s.pending_event = {}
	s.pending_meta = {}
	s.pending_mercy = {}
	s.pending_perk_offer = []
	s.pending_perk_context = ""
	s.pending_way_glimpse = {}


func test_observer_born_possess_runs_all_five_lifecycle_steps_and_detach_nulls_knowledge() -> void:
	var gd: GameData = TestFixtures.small_game_data(false)
	# Explicitly exercise `new_game(..., "observer")` (Observer-born session).
	var s: GameSession = _make_observer_session(gd, 8301, false)
	assert_true(s.player == null, "observer-born starts with null player")
	assert_true(s.knowledge == null, "observer-born starts with null knowledge")
	assert_true(s.db.has_record("world", "w_meta"), "precondition: world has w_meta")

	var humans: Array[String] = _collect_living_humans(s, 1)
	assert_eq(humans.size(), 1)
	var pid: String = humans[0]

	# Clear home_id, known_diagrams, and tree_nodes on target NPC so all 5 init steps are actively exercised.
	s.db.sync_purse(pid)
	s.db.sync_age(pid)
	var npc_rec: Dictionary = s.db.get_record("people", pid)
	var loc_id: String = str(npc_rec.get("location_id", ""))
	if loc_id == "":
		loc_id = str((s.db.all("places")[0] as Dictionary).get("id", ""))
		npc_rec["location_id"] = loc_id
	npc_rec["home_id"] = ""
	npc_rec["known_diagrams"] = []
	npc_rec["tree_nodes"] = []
	s.db.put("people", npc_rec)

	# Seed dirty transient state before possession to prove Step 5 cleans it unconditionally.
	s.season_time_used = 0.75
	s.pending_event = {"id": "stale_ev"}
	s.pending_tribulation_reward = {"step_id": "stale_trib", "reward_kind": "artifact"}

	var res: Dictionary = s.possess_npc(pid, true)
	assert_ok(res, "observer-born possess_npc succeeds")
	assert_eq(s.session_mode(), GameSession.MODE_POSSESSED_SANDBOX)
	assert_eq(s.playthrough_status, KarmicRules.STATUS_ACTIVE)
	assert_eq(s.db.player_id(), pid)
	assert_true(s.ticker.player == s.player)

	# Step 1: home_id fallback populated.
	assert_true(s.player.home_id != "", "Step 1: s.player.home_id != ''")
	assert_eq(s.player.home_id, s.player.location_id, "Step 1: empty home_id fell back to location_id")

	# Step 2: MapKnowledge initialized.
	assert_true(s.knowledge != null, "Step 2: s.knowledge != null after possessing in observer-born world")

	# Step 3: Active residence & market queries working.
	var abode_dto: Dictionary = GameQuery.abode(s)
	assert_false(abode_dto.is_empty(), "Step 3: GameQuery.abode(s) returns non-empty residence DTO")
	assert_true(bool(abode_dto.get("has_home", false)), "Step 3: start_residence() initialized player residence")
	var mkt_dto: Dictionary = GameQuery.market_view(s, s.player.location_id)
	assert_true(mkt_dto is Dictionary and not mkt_dto.is_empty(), "Step 3: GameQuery.market_view() works")

	# Step 4: Starter diagram & Đạo Đồ origin guards ran.
	assert_false(s.player.known_diagrams.is_empty(), "Step 4: known_diagrams populated by starter diagram guard")
	assert_false(s.player.tree_nodes.is_empty(), "Step 4: tree_nodes populated by Đạo Đồ start guard")

	# Step 5: Transient session state cleanly reset.
	assert_eq(s.season_time_used, 0.0, "Step 5: season_time_used reset to 0.0")
	assert_true(s.pending_event.is_empty(), "Step 5: pending_event cleared")
	assert_true(s.pending_tribulation_reward.is_empty(), "Step 5: pending_tribulation_reward cleared")
	assert_false(s.life_over, "Step 5: life_over == false")

	# Detach back to OBSERVER_GOD and verify knowledge is nulled cleanly.
	assert_ok(s.detach_to_observer(), "detach_to_observer succeeds after observer-born possess")
	assert_true(s.player == null, "s.player == null after detach")
	assert_true(s.ticker.player == null, "s.ticker.player == null after detach")
	assert_true(s.knowledge == null, "s.knowledge == null after detach")
	assert_eq(s.session_mode(), GameSession.MODE_OBSERVER_GOD)


func test_pending_tribulation_reward_cross_host_isolation() -> void:
	var gd: GameData = TestFixtures.small_game_data(false)
	var s: GameSession = _make_observer_session(gd, 8302)
	var humans: Array[String] = _collect_living_humans(s, 2)
	assert_eq(humans.size(), 2)
	var host_a: String = humans[0]
	var host_b: String = humans[1]

	# Possess Host A and seed an unclaimed pending_tribulation_reward.
	assert_ok(s.possess_npc(host_a, true))
	s.pending_tribulation_reward = {"step_id": "host_a_trib", "realm_index": 3, "choices": [{"id": "boon_a"}]}

	# 1. detach_to_observer() MUST block pre-mutation with zero state change.
	var dig_before: String = TestFixtures.state_digest(s)
	var rev_before: int = s.state_revision
	var r_blk: Dictionary = s.detach_to_observer()
	assert_false(bool(r_blk.get("ok", true)), "detach_to_observer blocked by unclaimed pending_tribulation_reward")
	assert_eq(str(r_blk.get("reason", "")), "pending_tribulation_reward")
	assert_eq(s.player.id, host_a, "Host A remains bound")
	assert_false(s.pending_tribulation_reward.is_empty(), "pending_tribulation_reward untouched on blocked detach")
	assert_eq(s.state_revision, rev_before, "state_revision unchanged on blocked detach")
	assert_eq(TestFixtures.state_digest(s), dig_before, "world state unchanged on blocked detach")

	# 2. finalize_sandbox_death() unconditionally clears pending_tribulation_reward.
	_SessionSuccession.end_life(s, "Thọ nguyên đã tận", "", "lifespan")
	assert_true(s._pending_sandbox_death)
	assert_ok(s.finalize_sandbox_death(), "finalize_sandbox_death succeeds")
	assert_true(s.pending_tribulation_reward.is_empty(), "finalize_sandbox_death cleared pending_tribulation_reward")
	assert_eq(s.session_mode(), GameSession.MODE_OBSERVER_GOD)

	# 3. possess_npc() unconditionally clears any residual pending_tribulation_reward so Host B cannot claim it.
	s.pending_tribulation_reward = {"step_id": "leaked_host_a", "realm_index": 3, "choices": [{"id": "boon_leak"}]}
	assert_ok(s.possess_npc(host_b, true), "possess Host B succeeds")
	assert_eq(s.player.id, host_b)
	assert_true(
		s.pending_tribulation_reward.is_empty(),
		"possess_npc unconditionally cleared pending_tribulation_reward so Host B cannot claim Host A's reward"
	)


func test_active_sealing_job_detach_refunds_ink_unflags_materials_and_conserves_money() -> void:
	var gd: GameData = TestFixtures.small_game_data(false)
	var s: GameSession = _make_observer_session(gd, 8303)
	assert_true(s.db.count(WorldEconomy.TABLE) > 0, "precondition: market-enabled world")
	var host_id: String = _collect_living_humans(s, 1)[0]
	assert_ok(s.possess_npc(host_id, true))

	var base_lt: int = 1000
	s.player.linh_thach = base_lt
	s.sync_player()

	var irng := RandomNumberGenerator.new()
	irng.seed = 8303
	var mat: Dictionary = s.items.artifact(irng, 0, 1)
	mat["owner_id"] = host_id
	mat["reserved"] = true
	mat["reserved_reason"] = "talisman_sealing"
	var mat_id: String = s.db.add("items", mat)
	var reserved_ink: int = 275
	s.player.sealing_job = {
		"tier": 1,
		"sealed_art_id": "sword_slash",
		"sealed_element": "kim",
		"pattern_id": "",
		"seasons_remaining": 2,
		"reserved_ink": reserved_ink,
		"reserved_items": [mat_id],
		"pending_resolution": false,
	}
	s.sync_player()

	var win: Dictionary = MoneyLedger.new(s.db, s.player).begin_intervention_window()
	var res: Dictionary = s.detach_to_observer()
	assert_ok(res, "detach_to_observer with active sealing_job succeeds")

	var old_rec: Dictionary = s.db.get_record("people", host_id)
	assert_true(old_rec.get("sealing_job", null) == null, "sealing_job cleared on detached NPC")
	var mat_after: Dictionary = s.db.get_record("items", mat_id)
	assert_false(bool(mat_after.get("reserved", false)), "reserved flag cleared on material")
	assert_eq(str(mat_after.get("reserved_reason", "")), "", "reserved_reason cleared on material")
	assert_eq(
		float(old_rec.get("linh_thach", -1.0)),
		float(base_lt + reserved_ink),
		"reserved_ink refunded into detached NPC purse"
	)

	var wcheck: Dictionary = MoneyLedger.new(s.db, null).check_intervention_window(win)
	assert_true(
		absf(float(wcheck.get("gap_w", 99.0))) < 1e-5,
		"sealing_job detach |gap_w| < 1e-5 (got %f)" % float(wcheck.get("gap_w", 99.0))
	)
	var res_cons: Dictionary = Dictionary(res.get("conservation", {}))
	assert_true(absf(float(res_cons.get("gap_w", 99.0))) < 1e-5, "result conservation |gap_w| < 1e-5")


func test_active_announced_and_open_consignments_and_claim_box_detach_through_fire_season() -> void:
	var gd: GameData = TestFixtures.small_game_data(false)
	var s: GameSession = _make_observer_session(gd, 8304)
	assert_true(s.db.count(WorldEconomy.TABLE) > 0, "precondition: market-enabled world")
	var host_id: String = _collect_living_humans(s, 1)[0]
	assert_ok(s.possess_npc(host_id, true))

	var here_id: String = s.player.location_id
	var base_lt: int = 900
	s.player.linh_thach = base_lt
	s.sync_player()

	var irng := RandomNumberGenerator.new()
	irng.seed = 8304
	var fire_s: int = s.season_index() + 2

	# Consigned item in "announced" auction.
	var ann_item: Dictionary = s.items.artifact(irng, 0, 1)
	ann_item["owner_id"] = _MarketAuctions.auction_owner("auc_rt_ann")
	ann_item["consigned_auction_id"] = "auc_rt_ann"
	var ann_item_id: String = s.db.add("items", ann_item)
	var ann_fee: int = 75
	s.db.put(_MarketAuctions.TABLE, {
		"id": "auc_rt_ann",
		"place_id": here_id,
		"status": "announced",
		"announced_season": s.season_index(),
		"fire_season": fire_s,
		"is_grand": false,
		"lots": [{
			"id": "lot_rt_ann",
			"item_id": ann_item_id,
			"consignor_id": host_id,
			"reserve": 200,
			"status": "pending",
			"reserved_listing_fee": ann_fee,
		}],
	})

	# Consigned item in "open" auction.
	var open_item: Dictionary = s.items.artifact(irng, 0, 1)
	open_item["owner_id"] = _MarketAuctions.auction_owner("auc_rt_open")
	open_item["consigned_auction_id"] = "auc_rt_open"
	var open_item_id: String = s.db.add("items", open_item)
	var open_fee: int = 115
	s.db.put(_MarketAuctions.TABLE, {
		"id": "auc_rt_open",
		"place_id": here_id,
		"status": "open",
		"announced_season": s.season_index() - 2,
		"fire_season": s.season_index(),
		"is_grand": false,
		"lots": [{
			"id": "lot_rt_open",
			"item_id": open_item_id,
			"consignor_id": host_id,
			"reserve": 300,
			"status": "pending",
			"reserved_listing_fee": open_fee,
		}],
		"live_state": {"active": false},
	})

	# Claim Box item.
	var claim_item: Dictionary = s.items.artifact(irng, 0, 1)
	claim_item["owner_id"] = _MarketAuctions.claim_owner(here_id, host_id)
	var claim_item_id: String = s.db.add("items", claim_item)

	var ledger_pre := MoneyLedger.new(s.db, s.player)
	ledger_pre.open_season()
	var win: Dictionary = ledger_pre.begin_intervention_window()

	var res: Dictionary = s.detach_to_observer()
	assert_ok(res, "detach_to_observer with announced + open consignments & Claim Box succeeds")

	# Verify lots cancelled, items & Claim Box swept back to host_id, listing fees refunded into purse.
	var ann_after: Dictionary = s.db.get_record(_MarketAuctions.TABLE, "auc_rt_ann")
	var open_after: Dictionary = s.db.get_record(_MarketAuctions.TABLE, "auc_rt_open")
	assert_eq(str((Array(ann_after.get("lots", []))[0] as Dictionary).get("status", "")), "cancelled")
	assert_eq(int((Array(ann_after.get("lots", []))[0] as Dictionary).get("reserved_listing_fee", -1)), 0)
	assert_eq(str((Array(open_after.get("lots", []))[0] as Dictionary).get("status", "")), "cancelled")
	assert_eq(int((Array(open_after.get("lots", []))[0] as Dictionary).get("reserved_listing_fee", -1)), 0)
	assert_eq(str(s.db.get_record("items", ann_item_id).get("owner_id", "")), host_id, "announced item swept back")
	assert_eq(str(s.db.get_record("items", open_item_id).get("owner_id", "")), host_id, "open item swept back")
	assert_eq(str(s.db.get_record("items", claim_item_id).get("owner_id", "")), host_id, "Claim Box item swept back")
	assert_true(_MarketAuctions.all_claim_boxes_for(s.db, host_id).is_empty(), "zero claim box orphans")

	var old_rec: Dictionary = s.db.get_record("people", host_id)
	assert_eq(
		float(old_rec.get("linh_thach", -1.0)),
		float(base_lt + ann_fee + open_fee),
		"both announced & open listing fees refunded into detached NPC purse"
	)

	var wcheck: Dictionary = MoneyLedger.new(s.db, null).check_intervention_window(win)
	assert_true(absf(float(wcheck.get("gap_w", 99.0))) < 1e-5, "pre-step |gap_w| < 1e-5")

	# Advance to and past fire_season; verify |season_check().gap| < 1e-5 at every step.
	while s.season_index() <= fire_s:
		assert_ok(s.observer_step("1x"), "observer_step through fire_season succeeds")
		var sc: Dictionary = MoneyLedger.new(s.db, null).season_check()
		assert_true(
			absf(float(sc.get("gap", 99.0))) < 1e-5,
			"|season_check().gap| < 1e-5 at season %d (got %f)" % [s.season_index(), float(sc.get("gap", 99.0))]
		)


func test_natal_treasure_possess_tick_detach_preserves_accrual_and_sig_bucket() -> void:
	var gd: GameData = TestFixtures.small_game_data(false)
	var s: GameSession = _make_observer_session(gd, 8305)
	var host_id: String = _collect_living_humans(s, 1)[0]

	# Configure a Core Formation+ (realm_index = 2) NPC with an owned & equipped Natal Treasure
	# carrying accumulated lazy natal_base_seasons + natal_anchor_season.
	var irng := RandomNumberGenerator.new()
	irng.seed = 8305
	var nat_item: Dictionary = s.items.artifact(irng, 2, 2)
	nat_item["owner_id"] = host_id
	var nat_id: String = s.db.add("items", nat_item)

	var start_s: int = s.season_index()
	s.db.sync_purse(host_id)
	s.db.sync_age(host_id)
	var npc_rec: Dictionary = s.db.get_record("people", host_id)
	npc_rec["realm_index"] = 2
	npc_rec["stage"] = 1
	npc_rec["level"] = Ladder.stage_first_level(gd, 2, 1)
	npc_rec["level_peak"] = int(npc_rec["level"])
	npc_rec["age"] = 45.0
	npc_rec["equipped"] = [nat_id]
	npc_rec["natal_item_id"] = nat_id
	npc_rec["natal_base_seasons"] = 12
	npc_rec["natal_anchor_season"] = start_s - 8
	npc_rec["natal_seasons"] = 0
	npc_rec["natal_paused"] = false
	s.db.put("people", npc_rec)

	var eff_before: int = BuildGenerator.natal_seasons_eff(npc_rec, start_s)
	assert_true(eff_before >= 20, "precondition: lazy natal_seasons_eff >= 20 (got %d)" % eff_before)
	var bucket_before: int = BuildGenerator.natal_sig_bucket(gd, npc_rec, start_s)

	# Possess: lazy anchor -> live player.natal_seasons conversion.
	assert_ok(s.possess_npc(host_id, true), "possess Core Formation NPC with Natal Treasure")
	assert_eq(s.player.natal_item_id, nat_id, "natal_item_id preserved on possess")
	assert_eq(s.player.natal_seasons, eff_before, "player.natal_seasons matches lazy natal_seasons_eff")
	assert_eq(s.player.natal_base_seasons, 0, "player.natal_base_seasons zeroed on possess")
	assert_eq(s.player.natal_anchor_season, -1, "player.natal_anchor_season set to -1 on possess")
	assert_false(s.player.natal_attuned_this_season, "natal_attuned_this_season reset on possess")
	assert_eq(BuildGenerator.natal_sig_bucket(gd, s.player, start_s), bucket_before, "natal_sig_bucket bit-consistent on possess")

	# Tick 1 season as embodied player -> player.natal_seasons increments cleanly.
	var cult_r: Dictionary = s.cultivate(1)
	assert_ok(cult_r, "cultivate(1) succeeds on possessed host")
	_clear_random_tick_blockers(s)
	assert_true(s.player != null and s.player.alive, "possessed host survives 1-season cultivate")
	var seasons_after_tick: int = s.player.natal_seasons
	assert_true(
		seasons_after_tick > eff_before,
		"1-season player tick accrued Natal Treasure seasons (%d -> %d)" % [eff_before, seasons_after_tick]
	)
	var detach_s: int = s.season_index()
	var bucket_at_detach: int = BuildGenerator.natal_sig_bucket(gd, s.player, detach_s)

	# Detach: reverse re-anchoring writes natal_base_seasons & natal_anchor_season with natal_seasons == 0.
	assert_ok(s.detach_to_observer(), "detach_to_observer succeeds after player tick")
	var rec_after: Dictionary = s.db.get_record("people", host_id)
	assert_eq(str(rec_after.get("natal_item_id", "")), nat_id, "natal_item_id preserved on detach")
	assert_eq(int(rec_after.get("natal_base_seasons", -1)), seasons_after_tick, "natal_base_seasons re-anchored")
	assert_eq(int(rec_after.get("natal_anchor_season", -2)), detach_s, "natal_anchor_season set to detach season")
	assert_eq(int(rec_after.get("natal_seasons", -1)), 0, "natal_seasons reset to 0 on detached NPC")
	assert_eq(
		BuildGenerator.natal_seasons_eff(rec_after, detach_s),
		seasons_after_tick,
		"zero Natal season loss across detach"
	)
	assert_eq(
		BuildGenerator.natal_sig_bucket(gd, rec_after, detach_s),
		bucket_at_detach,
		"natal_sig_bucket bit-consistent across detach"
	)

	# Advance 2 Observer seasons and verify lazy accrual resumes seamlessly.
	assert_ok(s.observer_step("1x"))
	assert_ok(s.observer_step("1x"))
	var rec_later: Dictionary = s.db.peek_record("people", host_id)
	if bool(rec_later.get("alive", false)) and str(rec_later.get("natal_item_id", "")) == nat_id:
		var eff_later: int = BuildGenerator.natal_seasons_eff(rec_later, s.season_index())
		assert_true(
			eff_later > seasons_after_tick,
			"lazy Natal accrual resumed seamlessly after detach (%d -> %d)" % [seasons_after_tick, eff_later]
		)


func test_market_enabled_possess_action_detach_repossess_roundtrip_and_sync_player_contract() -> void:
	var gd: GameData = TestFixtures.small_game_data(false)
	var s: GameSession = _make_observer_session(gd, 8306)
	assert_true(s.db.count(WorldEconomy.TABLE) > 0, "precondition: market-enabled world")

	# Establish a non-negative observer_rating_anchor before possession so we verify it never shifts.
	var st0: Dictionary = s.observer_state()
	var rc0: Dictionary = Dictionary(st0.get("rating_cursor", {})).duplicate(true)
	var expected_anchor: int = int(rc0.get("observer_rating_anchor", -1))
	if expected_anchor < 0:
		expected_anchor = s.season_index()
		rc0["observer_rating_anchor"] = expected_anchor
		st0["rating_cursor"] = rc0
		s.db.put("world", st0)

	var host_id: String = _collect_living_humans(s, 1)[0]
	s.db.sync_purse(host_id)
	s.db.sync_age(host_id)
	var rec0: Dictionary = s.db.get_record("people", host_id)
	var orig_created_by: String = str(rec0.get("created_by", ""))
	if orig_created_by == "" or orig_created_by == "player":
		orig_created_by = "cast"
		rec0["created_by"] = orig_created_by
	# Seed fractional purse (432.75), world-owned metadata, and Character.OWNED_OPTIONAL_KEYS fields.
	rec0["linh_thach"] = 432.75
	rec0["evergreen_prodigy"] = true
	rec0["thien_xu_heat"] = 4
	rec0["co_parent_id"] = "p_coparent_fixture"
	rec0["tournament_champion_title"] = "Kiếm Hội Quán Quân"
	rec0["expelled_from_sect"] = "sect_expelled_fixture"
	rec0["divine_touched"] = true
	rec0["has_ledger_or_biography_milestone"] = true
	rec0["agent"] = {"tier": 1, "goal": "roam", "travel": {"dest": "p1", "eta": 2}}
	rec0["canonical_dao"] = "sword_way"
	rec0["dao_facet"] = "edge_facet"
	rec0["stored_jade_art"] = "jade_art_1"
	rec0["si_chosen_tag"] = "tag_alpha"
	rec0["bonus_mastery_points"] = 3
	s.db.put("people", rec0)

	# Open clean money books after seeding fixture purse.
	MoneyLedger.new(s.db, null).open_season()
	var win_poss: Dictionary = MoneyLedger.new(s.db, null).begin_intervention_window()

	# 1. Possess NPC with fractional purse 432.75.
	var r_poss: Dictionary = s.possess_npc(host_id, true)
	assert_ok(r_poss, "possess_npc succeeds in market-enabled world")
	assert_eq(s.player.linh_thach, 432, "fractional purse floored cleanly to 432")
	assert_eq(s.db.player_id(), host_id, "db.player_id() == host_id")
	assert_true(s.ticker.player == s.player, "ticker.player bound to possessed host")
	assert_eq(_count_living_players(s.db), 1, "exactly 1 living is_player after possess")

	var wchk_poss: Dictionary = MoneyLedger.new(s.db, s.player).check_intervention_window(win_poss)
	assert_true(
		absf(float(wchk_poss.get("gap_w", 99.0))) < 1e-5,
		"possess fractional purse |gap_w| < 1e-5 (got %f)" % float(wchk_poss.get("gap_w", 99.0))
	)
	assert_true(absf(float(Dictionary(r_poss.get("conservation", {})).get("gap_w", 99.0))) < 1e-5)

	# Verify created_by & world-owned metadata survived possess + sync_player; agent.travel cleared.
	var rec_poss: Dictionary = s.db.get_record("people", host_id)
	assert_eq(str(rec_poss.get("created_by", "")), orig_created_by, "created_by preserved on possessed NPC")
	assert_true(bool(rec_poss.get("evergreen_prodigy", false)), "evergreen_prodigy preserved")
	assert_eq(int(rec_poss.get("thien_xu_heat", -1)), 4, "thien_xu_heat preserved")
	assert_eq(str(rec_poss.get("co_parent_id", "")), "p_coparent_fixture", "co_parent_id preserved")
	assert_eq(str(rec_poss.get("tournament_champion_title", "")), "Kiếm Hội Quán Quân", "tournament title preserved")
	assert_eq(str(rec_poss.get("expelled_from_sect", "")), "sect_expelled_fixture", "expelled_from_sect preserved")
	assert_true(bool(rec_poss.get("divine_touched", false)), "divine_touched preserved")
	assert_true(bool(rec_poss.get("has_ledger_or_biography_milestone", false)), "milestone flag preserved")
	assert_false(Dictionary(rec_poss.get("agent", {})).has("travel"), "agent.travel cleared on possess")

	# Verify Character.OWNED_OPTIONAL_KEYS clear-stays-cleared vs tick-written DB pull in sync_player().
	s.player.canonical_dao = ""
	s.player.dao_facet = ""
	s.player.stored_jade_art = ""
	s.player.si_chosen_tag = ""
	s.player.bonus_mastery_points = 0
	# Simulate tick-written widowhood on DB record before sync_player().
	rec_poss["marital_status"] = "widowed"
	rec_poss["late_spouse"] = "p_late_spouse_fixture"
	s.db.put("people", rec_poss)
	s.sync_player()

	var rec_synced: Dictionary = s.db.get_record("people", host_id)
	for cleared_k in ["canonical_dao", "dao_facet", "stored_jade_art", "si_chosen_tag", "bonus_mastery_points"]:
		assert_false(rec_synced.has(cleared_k), "cleared OWNED_OPTIONAL_KEY '%s' stayed cleared across sync_player()" % cleared_k)
	assert_eq(s.player.marital_status, "widowed", "tick-written marital_status pulled onto live player")
	assert_eq(str(rec_synced.get("marital_status", "")), "widowed", "tick-written marital_status preserved")
	assert_eq(str(rec_synced.get("late_spouse", "")), "p_late_spouse_fixture", "tick-written late_spouse preserved")
	assert_eq(str(rec_synced.get("created_by", "")), orig_created_by, "created_by preserved after sync_player()")
	assert_true(bool(rec_synced.get("evergreen_prodigy", false)), "world-owned metadata preserved after sync_player()")

	# 2. Action + Save/Load roundtrip while possessed.
	assert_ok(s.cultivate(1), "action cultivate(1) succeeds on possessed host")
	_clear_random_tick_blockers(s)
	var saved_poss: Dictionary = JSON.parse_string(JSON.stringify(s.to_dict()))
	var s_reloaded: GameSession = _make_loader_session(gd)
	assert_ok(s_reloaded.load_dict(saved_poss), "possessed session save/load succeeds")
	assert_eq(s_reloaded.session_mode(), GameSession.MODE_POSSESSED_SANDBOX)
	assert_eq(s_reloaded.player.id, host_id)
	assert_eq(
		int(Dictionary(s_reloaded.observer_state().get("rating_cursor", {})).get("observer_rating_anchor", -1)),
		expected_anchor,
		"observer_rating_anchor preserved across possessed save/load"
	)

	# 3. Detach back to OBSERVER_GOD and verify purse handoff, |gap_w| < 1e-5, anchor & metadata.
	var player_lt_before_detach: int = s_reloaded.player.linh_thach
	var win_det: Dictionary = MoneyLedger.new(s_reloaded.db, s_reloaded.player).begin_intervention_window()
	var r_det: Dictionary = s_reloaded.detach_to_observer()
	assert_ok(r_det, "detach_to_observer succeeds after possessed action + save/load")
	assert_true(s_reloaded.player == null, "s.player nulled on detach")
	assert_true(s_reloaded.ticker.player == null, "s.ticker.player nulled on detach")
	assert_true(s_reloaded.knowledge == null, "s.knowledge nulled on detach")
	assert_eq(s_reloaded.db.player_id(), "", "db.player_id() cleared on detach")
	assert_eq(_count_living_players(s_reloaded.db), 0, "0 living is_player after detach")

	var old_rec: Dictionary = s_reloaded.db.get_record("people", host_id)
	assert_eq(float(old_rec.get("linh_thach", -1.0)), float(player_lt_before_detach), "old_rec.linh_thach == player_lt")
	assert_eq(str(old_rec.get("created_by", "")), orig_created_by, "created_by preserved across detach")
	assert_true(bool(old_rec.get("evergreen_prodigy", false)), "world-owned metadata preserved across detach")
	assert_false(old_rec.has("canonical_dao"), "cleared OWNED_OPTIONAL_KEY stayed cleared across detach")
	assert_eq(
		int(Dictionary(s_reloaded.observer_state().get("rating_cursor", {})).get("observer_rating_anchor", -1)),
		expected_anchor,
		"observer_rating_anchor preserved unchanged across Possess -> Detach"
	)
	var wchk_det: Dictionary = MoneyLedger.new(s_reloaded.db, null).check_intervention_window(win_det)
	assert_true(
		absf(float(wchk_det.get("gap_w", 99.0))) < 1e-5,
		"detach |gap_w| < 1e-5 (got %f)" % float(wchk_det.get("gap_w", 99.0))
	)

	# 4. Re-Possess the same host and verify purse, player index, single is_player, and anchor.
	var win_reposs: Dictionary = MoneyLedger.new(s_reloaded.db, null).begin_intervention_window()
	var r_reposs: Dictionary = s_reloaded.possess_npc(host_id, true)
	assert_ok(r_reposs, "re-possess same host succeeds")
	assert_eq(s_reloaded.db.player_id(), host_id, "db.player_id() == host_id on re-possess")
	assert_true(s_reloaded.ticker.player == s_reloaded.player, "ticker.player bound on re-possess")
	assert_eq(s_reloaded.player.linh_thach, player_lt_before_detach, "re-possessed purse exact match")
	assert_eq(_count_living_players(s_reloaded.db), 1, "single living is_player on re-possess")
	assert_eq(
		int(Dictionary(s_reloaded.observer_state().get("rating_cursor", {})).get("observer_rating_anchor", -1)),
		expected_anchor,
		"observer_rating_anchor preserved unchanged on re-possess"
	)
	var wchk_reposs: Dictionary = MoneyLedger.new(s_reloaded.db, s_reloaded.player).check_intervention_window(win_reposs)
	assert_true(absf(float(wchk_reposs.get("gap_w", 99.0))) < 1e-5, "re-possess |gap_w| < 1e-5")


func test_marketless_possess_detach_repossess_roundtrip_creates_zero_m_books() -> void:
	var gd: GameData = TestFixtures.small_game_data(false)
	var s: GameSession = _make_observer_session(gd, 8307)
	_strip_markets(s.db)
	assert_eq(s.db.count(WorldEconomy.TABLE), 0, "precondition: marketless world")
	assert_false(s.db.has_record(MoneyLedger.TABLE, MoneyLedger.BOOKS), "precondition: no m_books")

	var host_id: String = _collect_living_humans(s, 1)[0]
	var rec0: Dictionary = s.db.get_record("people", host_id)
	rec0["linh_thach"] = 255.85
	rec0["created_by"] = "worldgen"
	s.db.put("people", rec0)

	# 1. Possess in marketless world: player.linh_thach == floor(255.85) == 255, zero m_books created.
	assert_ok(s.possess_npc(host_id, true), "marketless possess_npc succeeds")
	assert_eq(s.player.linh_thach, 255, "marketless possess floors fractional purse to 255")
	assert_eq(s.db.player_id(), host_id)
	assert_true(s.ticker.player == s.player)
	assert_eq(_count_living_players(s.db), 1)
	assert_false(s.db.has_record(MoneyLedger.TABLE, MoneyLedger.BOOKS), "marketless possess creates ZERO m_books")

	# 2. Detach in marketless world: old_rec.linh_thach == 255.0, zero m_books created.
	assert_ok(s.detach_to_observer(), "marketless detach_to_observer succeeds")
	assert_true(s.player == null)
	assert_true(s.ticker.player == null)
	assert_true(s.knowledge == null)
	assert_eq(_count_living_players(s.db), 0)
	var rec_det: Dictionary = s.db.get_record("people", host_id)
	assert_eq(float(rec_det.get("linh_thach", -1.0)), 255.0, "marketless detach restores exact 255.0 LT")
	assert_eq(str(rec_det.get("created_by", "")), "worldgen", "created_by preserved in marketless roundtrip")
	assert_false(s.db.has_record(MoneyLedger.TABLE, MoneyLedger.BOOKS), "marketless detach creates ZERO m_books")

	# 3. Re-Possess in marketless world.
	assert_ok(s.possess_npc(host_id, true), "marketless re-possess succeeds")
	assert_eq(s.player.linh_thach, 255, "marketless re-possess preserves exact 255 LT")
	assert_false(s.db.has_record(MoneyLedger.TABLE, MoneyLedger.BOOKS), "marketless re-possess creates ZERO m_books")


func test_watchlist_32_prevalidation_and_already_watched_bypass() -> void:
	var gd: GameData = TestFixtures.small_game_data(false)
	var s: GameSession = _make_observer_session(gd, 8308)
	var humans: Array[String] = _collect_living_humans(s, 33)
	assert_eq(humans.size(), 33, "precondition: 33 living human NPCs available")
	var host_id: String = humans[0]
	var watched_32: Array[String] = humans.slice(1, 33)
	assert_eq(watched_32.size(), 32)

	assert_ok(s.possess_npc(host_id, true), "possess host_id")

	# Fill watchlist_npcs to 32/32 WITHOUT host_id.
	var st: Dictionary = s.observer_state()
	var wl: Array = []
	for wpid in watched_32:
		wl.append({"pid": wpid, "star": 1, "star_level": 1})
		s.db.set_person_flag_raw(wpid, "observer_watched", true)
	st["watchlist_npcs"] = wl
	s.db.put("world", st)

	# 1. detach_to_observer("") rejects with watchlist_full and ZERO mutation.
	var dig_before: String = TestFixtures.state_digest(s)
	var rev_before: int = s.state_revision
	var r_empty: Dictionary = s.detach_to_observer("")
	assert_false(bool(r_empty.get("ok", true)), "detach at 32/32 without replace_pid rejected")
	assert_eq(str(r_empty.get("reason", "")), "watchlist_full")
	assert_eq(s.player.id, host_id)
	assert_eq(s.state_revision, rev_before)
	assert_eq(TestFixtures.state_digest(s), dig_before, "watchlist_full empty replace_pid caused zero mutation")

	# 2. Invalid replace_pid also rejects with watchlist_full and ZERO mutation.
	var r_bad: Dictionary = s.detach_to_observer("p_invalid_not_watched")
	assert_false(bool(r_bad.get("ok", true)), "detach at 32/32 with invalid replace_pid rejected")
	assert_eq(str(r_bad.get("reason", "")), "watchlist_full")
	assert_eq(TestFixtures.state_digest(s), dig_before, "watchlist_full invalid replace_pid caused zero mutation")

	# 3. Valid replace_pid succeeds and swaps host_id into watchlist_npcs at 32/32.
	var replace_pid: String = watched_32[0]
	var r_ok: Dictionary = s.detach_to_observer(replace_pid)
	assert_ok(r_ok, "detach with valid replace_pid succeeds")
	var wl_after: Array = Array(s.observer_state().get("watchlist_npcs", []))
	assert_eq(wl_after.size(), 32, "watchlist remains at 32/32 after replacement")
	var wl_pids: Array = wl_after.map(func(e): return str((e as Dictionary).get("pid", "")))
	assert_false(wl_pids.has(replace_pid), "replaced NPC evicted")
	assert_true(wl_pids.has(host_id), "detached host added to watchlist")
	assert_false(bool(s.db.peek_record("people", replace_pid).get("observer_watched", false)))
	assert_true(bool(s.db.peek_record("people", host_id).get("observer_watched", false)))

	# 4. Re-possess host_id (already in watchlist_npcs at 32/32) -> detach_to_observer("") succeeds without replace_pid!
	assert_ok(s.possess_npc(host_id, true), "re-possess already-watched host")
	assert_eq(Array(s.observer_state().get("watchlist_npcs", [])).size(), 32)
	var r_already: Dictionary = s.detach_to_observer("")
	assert_ok(r_already, "detach_to_observer('') succeeds when host is already in watchlist_npcs at 32/32")
	var wl_final: Array = Array(s.observer_state().get("watchlist_npcs", []))
	assert_eq(wl_final.size(), 32, "watchlist stays at 32/32 with no duplicate entry")
	assert_true(bool(s.db.peek_record("people", host_id).get("observer_watched", false)))


func test_heir_succession_three_arg_promote_heir_purse_market_and_marketless() -> void:
	var gd: GameData = TestFixtures.small_game_data(false)

	# 1. Market-enabled world: 3-arg _promote_heir_purse(s, new_p, heir_id) uses shipped defaults
	#    "succession" / "succession_rounding" and preserves gap == 0.
	var s_mkt: GameSession = _make_observer_session(gd, 8309)
	assert_true(s_mkt.db.count(WorldEconomy.TABLE) > 0, "precondition: market-enabled world")
	var heir_id: String = _collect_living_humans(s_mkt, 1)[0]
	var heir_rec: Dictionary = s_mkt.db.get_record("people", heir_id)
	# Pick a place that has a local market sect so fractional dust routes via "succession_rounding".
	var mkt_place: String = ""
	for pl_v in s_mkt.db.all("places"):
		if pl_v is Dictionary:
			var pl_id: String = str((pl_v as Dictionary).get("id", ""))
			if pl_id != "" and MoneyLedger.market_sect_of(s_mkt.db, pl_id) != "":
				mkt_place = pl_id
				break
	assert_true(mkt_place != "", "found place with local market sect")
	heir_rec["location_id"] = mkt_place
	heir_rec["home_id"] = mkt_place
	heir_rec["linh_thach"] = 314.65
	s_mkt.db.put("people", heir_rec)

	MoneyLedger.new(s_mkt.db, null).open_season()
	var new_p_mkt: Character = _SessionSuccession.hydrate_player_from_record(s_mkt, heir_id)
	assert_true(new_p_mkt != null)
	_SessionSuccession._promote_heir_purse(s_mkt, new_p_mkt, heir_id)

	assert_eq(new_p_mkt.linh_thach, 314, "3-arg market _promote_heir_purse promotes floor(314.65) == 314")
	assert_eq(
		float(s_mkt.db.get_record("people", heir_id).get("linh_thach", -1.0)),
		0.0,
		"NPC DB purse zeroed after promotion (dust routed)"
	)
	var sc_mkt: Dictionary = MoneyLedger.new(s_mkt.db, new_p_mkt).season_check()
	assert_true(
		absf(float(sc_mkt.get("gap", 99.0))) < 1e-5,
		"3-arg market _promote_heir_purse preserves gap == 0 (got %f)" % float(sc_mkt.get("gap", 99.0))
	)
	var books: Dictionary = s_mkt.db.get_record(MoneyLedger.TABLE, MoneyLedger.BOOKS)
	var moved: Dictionary = Dictionary(books.get("moved", {}))
	assert_true(
		float(moved.get("succession", 0.0)) >= 314.0 - 1e-5,
		"shipped default cause 'succession' recorded in m_books.moved (%s)" % str(moved)
	)
	assert_true(
		absf(float(moved.get("succession_rounding", 0.0)) - 0.65) < 1e-4,
		"shipped default cause 'succession_rounding' routed 0.65 dust (%s)" % str(moved)
	)

	# 2. Marketless world: 3-arg _promote_heir_purse(s, new_p, heir_id) preserves floor(P) with zero double-count
	#    and does NOT create m_books.
	var s_nomkt: GameSession = _make_observer_session(gd, 8310)
	_strip_markets(s_nomkt.db)
	assert_eq(s_nomkt.db.count(WorldEconomy.TABLE), 0)
	assert_false(s_nomkt.db.has_record(MoneyLedger.TABLE, MoneyLedger.BOOKS))
	var heir_id2: String = _collect_living_humans(s_nomkt, 1)[0]
	var heir_rec2: Dictionary = s_nomkt.db.get_record("people", heir_id2)
	heir_rec2["linh_thach"] = 189.9
	s_nomkt.db.put("people", heir_rec2)

	var new_p_nomkt: Character = _SessionSuccession.hydrate_player_from_record(s_nomkt, heir_id2)
	assert_true(new_p_nomkt != null)
	_SessionSuccession._promote_heir_purse(s_nomkt, new_p_nomkt, heir_id2)

	assert_eq(new_p_nomkt.linh_thach, 189, "3-arg marketless _promote_heir_purse promotes floor(189.9) == 189")
	assert_eq(
		float(s_nomkt.db.get_record("people", heir_id2).get("linh_thach", -1.0)),
		0.0,
		"3-arg marketless _promote_heir_purse zeroes DB purse (zero double-count)"
	)
	assert_false(
		s_nomkt.db.has_record(MoneyLedger.TABLE, MoneyLedger.BOOKS),
		"3-arg marketless _promote_heir_purse creates zero m_books"
	)
