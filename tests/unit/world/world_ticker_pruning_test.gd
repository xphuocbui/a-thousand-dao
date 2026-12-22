extends DaoTestSuite
## Unit tests for S11 dead-stranger compaction and historical auction pruning
## (`src/gameplay/world/world_ticker_pruning.gd`, ADR-0014 Rule 19).

const _Pruning := preload("res://src/gameplay/world/world_ticker_pruning.gd")
const _MarketAuctions := preload("res://src/gameplay/economy/market_auctions.gd")


static func _dead_stranger(pid: String, death_year: int, extra: Dictionary = {}) -> Dictionary:
	var rec := {
		"id": pid,
		"name": "Stranger " + pid,
		"alive": false,
		"gender": "male",
		"is_beast": false,
		"realm_index": 1,
		"stage": 2,
		"age": 60.0,
		"death_year": death_year,
		"death_cause": "old_age",
		"heavy_blob": [1, 2, 3],
		"linh_can": {"elements": {"hoa": 50.0}},
		"tree_nodes": [10, 20, 30],
		"techniques": [{"id": "tech_1"}],
	}
	for k in extra:
		rec[k] = extra[k]
	return rec


func test_compact_dead_strangers_stubs_unprotected_and_strips_non_stub_fields() -> void:
	var db := WorldDB.new()
	db.put("people", {"id": "p_player", "name": "Player", "alive": true, "is_player": true})
	db.put("people", _dead_stranger("p_old_stranger", 100))
	db.put("people", _dead_stranger("p_recent_stranger", 110))
	db.put("people", {
		"id": "p_no_death_year", "name": "NoYear", "alive": false, "heavy_blob": [9],
	})
	db.put("people", {
		"id": "p_living", "name": "Alive", "alive": true, "heavy_blob": [9],
	})
	db.put("ratings", {"id": "p_old_stranger", "base": 1000.0, "offset": 0.0, "n": 4})

	# retain_full_years <= 0 is a no-op.
	assert_eq(_Pruning.compact_dead_strangers(db, 120, "p_player", 0, {}, [], {}), 0, "retain_full_years=0 compacts nothing")
	assert_false(bool(db.get_record("people", "p_old_stranger").get("compacted", false)), "stranger uncompacted when disabled")

	# With year=120, retain_full_years=10: 120 - 100 > 10 (eligible), 120 - 110 == 10 (still retained).
	var compacted: int = _Pruning.compact_dead_strangers(db, 120, "p_player", 10, {}, [], {})
	assert_eq(compacted, 1, "exactly one eligible dead stranger compacted")

	var stub: Dictionary = db.get_record("people", "p_old_stranger")
	assert_true(bool(stub.get("compacted", false)), "eligible dead stranger marked compacted")
	assert_false(bool(stub.get("alive", true)), "compacted stub remains alive=false")
	assert_eq(str(stub.get("name", "")), "Stranger p_old_stranger", "stub preserves name")
	assert_eq(int(stub.get("realm_index", -1)), 1, "stub preserves realm_index")
	assert_eq(int(stub.get("death_year", -1)), 100, "stub preserves death_year")
	assert_eq(str(stub.get("death_cause", "")), "old_age", "stub preserves death_cause")
	assert_false(stub.has("heavy_blob"), "non-stub heavy_blob stripped")
	assert_false(stub.has("linh_can"), "non-stub linh_can stripped")
	assert_false(stub.has("tree_nodes"), "non-stub tree_nodes stripped")
	assert_false(stub.has("techniques"), "non-stub techniques stripped")
	assert_false(db.has_record("ratings", "p_old_stranger"), "compacted stranger rating record removed")

	# Non-eligible records untouched.
	assert_false(bool(db.get_record("people", "p_recent_stranger").get("compacted", false)), "boundary-year stranger retained")
	assert_true(db.get_record("people", "p_recent_stranger").has("heavy_blob"), "boundary-year stranger keeps fields")
	assert_false(bool(db.get_record("people", "p_no_death_year").get("compacted", false)), "missing death_year retained")
	assert_false(bool(db.get_record("people", "p_living").get("compacted", false)), "living NPC untouched")

	# Re-running is idempotent.
	assert_eq(_Pruning.compact_dead_strangers(db, 120, "p_player", 10, {}, [], {}), 0, "second compaction pass is idempotent")


func test_compact_dead_strangers_preserves_all_protected_person_categories() -> void:
	var db := WorldDB.new()
	db.put("people", {"id": "p_player", "name": "Current Player", "alive": true, "is_player": true})

	# Truly protected dead-person categories (never compacted regardless of age, or < 40y dead cast,
	# or watched/memorialized dead cast) plus their met_list companions.
	var protected_ids: Array[String] = [
		"p_recent_cast_key",
		"p_recent_fixed",
		"p_recent_created_cast",
		"p_recent_created_history",
		"p_watched_old_cast",
		"p_memorial_old_cast",
		"p_met_player",
		"p_att_pos",
		"p_att_neg",
		"p_ms_player",
		"p_ms_hoa_than",
		"p_prior_player",
		"p_prior_life",
		"p_was_player",
		"p_dead_is_player",
		"p_met_by_prior_player",
		"p_met_by_prior_life",
		"p_met_by_was_player",
		"p_met_by_dead_player",
		"p_last_death_player",
		"p_met_by_last_death",
		"p_wmeta_prior",
		"p_tick_met",
		"p_past_tie",
		"p_explicit_prot",
	]

	# < 40y dead cast/fixed/history stays full (year=120, death_year=81 -> 39y < DEAD_CAST_RETAIN_FULL_YEARS=40).
	db.put("people", _dead_stranger("p_recent_cast_key", 81, {"cast_key": "cast_recent"}))
	db.put("people", _dead_stranger("p_recent_fixed", 81, {"fixed": true}))
	db.put("people", _dead_stranger("p_recent_created_cast", 81, {"created_by": "cast"}))
	db.put("people", _dead_stranger("p_recent_created_history", 81, {"created_by": "history"}))
	# >= 40y dead cast that is observer_watched or in w_observer_state.memorials stays full.
	db.put("people", _dead_stranger("p_watched_old_cast", 50, {"cast_key": "cast_watched", "observer_watched": true}))
	db.put("people", _dead_stranger("p_memorial_old_cast", 50, {"cast_key": "cast_memorial"}))
	db.put("world", {
		"id": "w_observer_state",
		"watchlist_npcs": [],
		"memorials": [{"pid": "p_memorial_old_cast"}],
	})

	db.put("people", _dead_stranger("p_met_player", 50, {"met_player": true}))
	db.put("people", _dead_stranger("p_att_pos", 50, {"attitude": 12}))
	db.put("people", _dead_stranger("p_att_neg", 50, {"attitude": -8}))
	db.put("people", _dead_stranger("p_ms_player", 50, {"player_milestones": {"first_duel": true}}))
	db.put("people", _dead_stranger("p_ms_hoa_than", 50, {"hoa_than_root_tier": 2}))

	db.put("people", _dead_stranger("p_prior_player", 50, {"prior_player": true, "met_list": ["p_met_by_prior_player"]}))
	db.put("people", _dead_stranger("p_prior_life", 50, {"prior_life": true, "met_list": ["p_met_by_prior_life"]}))
	db.put("people", _dead_stranger("p_was_player", 50, {"was_player": true, "met_list": ["p_met_by_was_player"]}))
	db.put("people", _dead_stranger("p_dead_is_player", 50, {"is_player": true, "met_list": ["p_met_by_dead_player"]}))
	db.put("people", _dead_stranger("p_met_by_prior_player", 50))
	db.put("people", _dead_stranger("p_met_by_prior_life", 50))
	db.put("people", _dead_stranger("p_met_by_was_player", 50))
	db.put("people", _dead_stranger("p_met_by_dead_player", 50))

	db.put("people", _dead_stranger("p_last_death_player", 50, {"met_list": ["p_met_by_last_death"]}))
	db.put("people", _dead_stranger("p_met_by_last_death", 50))
	db.put("people", _dead_stranger("p_wmeta_prior", 50))
	db.put("world", {
		"id": "w_meta",
		"last_death_player_id": "p_last_death_player",
		"prior_player_ids": ["p_wmeta_prior"],
	})

	db.put("people", _dead_stranger("p_tick_met", 50))
	db.put("people", _dead_stranger("p_past_tie", 50))
	db.put("people", _dead_stranger("p_explicit_prot", 50))

	# Compactable under the active HEAD + native world_core compaction contract:
	# - Dead strangers (including those carrying breakthrough_ages or ever_joined_sect, now preserved
	#   in _STUB_KEEP_KEYS) compact to stubs (`compacted == true`, heavy_blob stripped).
	# - Dead cast/fixed/history > 20y are cast-slimmed (`cast_compacted == true`, `compacted == false`,
	#   heavy combat/AI keys in `_DEAD_CAST_STRIP_KEYS` stripped, identity/chronicle preserved).
	var stub_compacted_ids: Array[String] = [
		"p_ms_bt_ages",
		"p_ms_ever_sect",
		"p_unprotected_control",
	]
	var cast_slimmed_ids: Array[String] = [
		"p_cast_key",
		"p_cast_boundary_40y",
		"p_fixed",
		"p_created_cast",
		"p_created_history",
	]
	db.put("people", _dead_stranger("p_cast_key", 50, {
		"cast_key": "cast_hero",
		"born_year": 10,
		"realm": "Kim Đan",
	}))
	db.put("people", _dead_stranger("p_cast_boundary_40y", 80, {"cast_key": "cast_40y"}))
	db.put("people", _dead_stranger("p_fixed", 50, {"fixed": true}))
	db.put("people", _dead_stranger("p_created_cast", 50, {"created_by": "cast"}))
	db.put("people", _dead_stranger("p_created_history", 50, {"created_by": "history"}))
	db.put("people", _dead_stranger("p_ms_bt_ages", 50, {"breakthrough_ages": {"1": 35}}))
	db.put("people", _dead_stranger("p_ms_ever_sect", 50, {"ever_joined_sect": true}))
	db.put("people", _dead_stranger("p_unprotected_control", 50, {
		"born_year": 5,
		"realm": "Luyện Khí",
	}))

	var compacted: int = _Pruning.compact_dead_strangers(
		db,
		120,
		"p_player",
		10,
		{"p_tick_met": true},
		[{"other_id": "p_past_tie"}],
		{"p_explicit_prot": true}
	)
	assert_eq(compacted, stub_compacted_ids.size(), "all eligible milestone-stub/control strangers compacted")

	for pid in stub_compacted_ids:
		var stub: Dictionary = db.get_record("people", pid)
		assert_true(bool(stub.get("compacted", false)), "eligible record '%s' compacted to stub" % pid)
		assert_false(stub.has("heavy_blob"), "compacted stub '%s' strips heavy_blob" % pid)

	for pid in cast_slimmed_ids:
		var crec: Dictionary = db.get_record("people", pid)
		assert_false(bool(crec.get("compacted", false)), "dead cast '%s' uses cast_compacted, not stranger compacted" % pid)
		assert_true(bool(crec.get("cast_compacted", false)), "eligible dead cast '%s' cast-slimmed" % pid)
		assert_false(crec.has("linh_can"), "cast-slimmed '%s' strips linh_can" % pid)
		assert_false(crec.has("tree_nodes"), "cast-slimmed '%s' strips tree_nodes" % pid)
		assert_false(crec.has("techniques"), "cast-slimmed '%s' strips techniques" % pid)

	# Verify _STUB_KEEP_KEYS preserves chronicle/identity fields on compacted stubs & cast-slimmed records.
	var cast_stub: Dictionary = db.get_record("people", "p_cast_key")
	assert_eq(str(cast_stub.get("cast_key", "")), "cast_hero", "cast-slimmed dead cast preserves cast_key")
	assert_eq(int(cast_stub.get("born_year", -1)), 10, "cast-slimmed dead cast preserves born_year")
	assert_eq(int(cast_stub.get("death_year", -1)), 50, "cast-slimmed dead cast preserves death_year")
	assert_eq(str(cast_stub.get("name", "")), "Stranger p_cast_key", "cast-slimmed dead cast preserves name")
	assert_eq(str(cast_stub.get("realm", "")), "Kim Đan", "cast-slimmed dead cast preserves realm")
	assert_eq(
		db.get_record("people", "p_ms_bt_ages").get("breakthrough_ages", {}),
		{"1": 35},
		"compacted stub preserves breakthrough_ages"
	)
	assert_true(
		bool(db.get_record("people", "p_ms_ever_sect").get("ever_joined_sect", false)),
		"compacted stub preserves ever_joined_sect"
	)
	assert_true(
		_Pruning._STUB_KEEP_KEYS.has("hoa_than_root_tier"),
		"_STUB_KEEP_KEYS includes hoa_than_root_tier"
	)

	for pid in protected_ids:
		var rec: Dictionary = db.get_record("people", pid)
		assert_false(bool(rec.get("compacted", false)), "protected person '%s' never compacted" % pid)
		assert_true(rec.has("heavy_blob"), "protected person '%s' retains full record" % pid)


func test_compact_dead_strangers_preserves_ties_quests_stories_flags_and_chronicle_events() -> void:
	var db := WorldDB.new()
	db.put("people", {"id": "p_player", "name": "Player", "alive": true, "is_player": true})
	db.put("people", {"id": "p_other_alive", "name": "Other", "alive": true})

	var protected_ids: Array[String] = [
		"p_tied",
		"p_q_offerer",
		"p_q_target",
		"p_q_scope",
		"p_story_root",
		"p_story_scope",
		"p_flagged",
		"p_ev_chronicle",
		"p_ev_biography",
		"p_ev_hidden",
		"p_ev_authored_data",
		"p_ev_tier_data",
		"p_ev_with_player",
	]
	for pid in protected_ids:
		db.put("people", _dead_stranger(pid, 50))

	# Unprotected controls referenced only by completed quest / inactive story / mundane non-player event.
	var compactable_ids: Array[String] = ["p_q_completed", "p_story_ended", "p_ev_mundane"]
	for pid in compactable_ids:
		db.put("people", _dead_stranger(pid, 50))

	# Active tie.
	db.put("ties", {"id": "t_active", "a": "p_tied", "b": "p_other_alive", "pin": {"su_do": true}})

	# Active vs completed quest.
	db.put("quests", {
		"id": "q_active", "status": "active",
		"offerer_id": "p_q_offerer", "target_id": "p_q_target",
		"scopes": {"patron": "p_q_scope"},
	})
	db.put("quests", {
		"id": "q_done", "status": "completed", "offerer_id": "p_q_completed",
	})

	# Active vs ended event story.
	db.put("event_stories", {
		"id": "st_active", "status": "active",
		"root_id": "p_story_root", "scopes": {"rival": "p_story_scope"},
	})
	db.put("event_stories", {
		"id": "st_done", "status": "ended", "root_id": "p_story_ended",
	})

	# Event flag scoped to person.
	db.put("event_flags", {"id": "fl_1", "scope_id": "p_flagged", "flag": "remembered"})

	# Chronicle / biography / hidden / authored / tier / player-involving vs mundane events.
	db.log_event(40, 0, "chronicle", "Chronicled deed", ["p_ev_chronicle"], [], [], {})
	db.log_event(40, 0, "biography", "Life milestone", ["p_ev_biography"], [], [], {})
	db.log_event(40, 0, "hidden", "Secret deed", ["p_ev_hidden"], [], [], {})
	db.log_event(40, 0, "misc", "Authored beat", ["p_ev_authored_data"], [], [], {"authored": true})
	db.log_event(40, 0, "misc", "Tiered beat", ["p_ev_tier_data"], [], [], {"tier": 2})
	db.log_event(40, 0, "misc", "Shared with player", ["p_ev_with_player", "p_player"], [], [], {})
	db.log_event(40, 0, "mundane_chat", "Routine gossip", ["p_ev_mundane"], [], [], {})

	var compacted: int = _Pruning.compact_dead_strangers(db, 120, "p_player", 10, {}, [], {})
	assert_eq(compacted, compactable_ids.size(), "only non-protected completed/ended/mundane strangers compacted")

	for pid in compactable_ids:
		assert_true(bool(db.get_record("people", pid).get("compacted", false)), "unprotected '%s' compacted" % pid)
	for pid in protected_ids:
		var rec: Dictionary = db.get_record("people", pid)
		assert_false(bool(rec.get("compacted", false)), "cross-referenced '%s' never compacted" % pid)
		assert_true(rec.has("heavy_blob"), "cross-referenced '%s' keeps full fields" % pid)


func test_prune_old_auctions_prunes_unclaimed_and_protects_claim_box_places_and_lots() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	var ret: int = int(gd.file("economy").get("auction", {}).get("settled_retention_seasons", 8))
	var abs_s: int = 200

	# Claim-box items: one tied to venue pl_claimed, one tied to lot item it_claim_lot at another venue.
	var it_normal := {"id": "it_normal", "name": "Sold Blade", "owner_id": "p_buyer"}
	var it_claim_place := {"id": "it_claim_place", "name": "Unclaimed Place Lot", "owner_id": "claim:pl_claimed:p_player"}
	var it_claim_lot := {"id": "it_claim_lot", "name": "Unclaimed Lot Item", "owner_id": "claim:pl_elsewhere:p_player"}
	db.put("items", it_normal)
	db.put("items", it_claim_place)
	db.put("items", it_claim_lot)

	# Eligible for pruning (past retention, settled/cancelled, no pending claim-box items).
	db.put("auctions", {
		"id": "auc_old_settled", "status": "settled", "settled_season": abs_s - ret - 1,
		"place_id": "pl_clear_1", "lots": [{"item_id": "it_normal"}],
	})
	db.put("auctions", {
		"id": "auc_old_cancelled", "status": "cancelled", "fire_season": abs_s - ret - 2,
		"place_id": "pl_clear_2", "lots": [],
	})

	# Protected by retention boundary or active status.
	db.put("auctions", {
		"id": "auc_boundary_settled", "status": "settled", "settled_season": abs_s - ret,
		"place_id": "pl_clear_3", "lots": [],
	})
	db.put("auctions", {
		"id": "auc_still_open", "status": "open", "fire_season": 10,
		"place_id": "pl_clear_4", "lots": [],
	})
	db.put("auctions", {
		"id": "auc_announced", "status": "announced", "fire_season": 10,
		"place_id": "pl_clear_5", "lots": [],
	})

	# Protected by unclaimed claim-box items (place_id match and lots[].item_id match).
	db.put("auctions", {
		"id": "auc_protected_place", "status": "settled", "settled_season": 10,
		"place_id": "pl_claimed", "lots": [],
	})
	db.put("auctions", {
		"id": "auc_protected_lot", "status": "settled", "settled_season": 10,
		"place_id": "pl_other_venue", "lots": [{"item_id": "it_claim_lot"}],
	})

	var pruned1: int = _Pruning.prune_old_auctions(gd, db, abs_s)
	assert_eq(pruned1, 2, "two old unclaimed settled/cancelled auctions pruned")
	assert_false(db.has_record("auctions", "auc_old_settled"), "old settled auction pruned")
	assert_false(db.has_record("auctions", "auc_old_cancelled"), "old cancelled auction pruned")
	assert_true(db.has_record("auctions", "auc_boundary_settled"), "boundary retention auction kept")
	assert_true(db.has_record("auctions", "auc_still_open"), "open auction kept")
	assert_true(db.has_record("auctions", "auc_announced"), "announced auction kept")
	assert_true(db.has_record("auctions", "auc_protected_place"), "auction with pending place claim-box item kept")
	assert_true(db.has_record("auctions", "auc_protected_lot"), "auction with pending lot item in claim box kept")

	# Once both claim-box items are claimed by the player, those two old auctions become prunable.
	db.set_owner(db.get_record("items", "it_claim_place"), "p_player")
	db.set_owner(db.get_record("items", "it_claim_lot"), "p_player")
	var pruned2: int = _Pruning.prune_old_auctions(gd, db, abs_s)
	assert_eq(pruned2, 2, "previously claim-protected auctions pruned once claims cleared")
	assert_false(db.has_record("auctions", "auc_protected_place"), "place-claim auction pruned after claim")
	assert_false(db.has_record("auctions", "auc_protected_lot"), "lot-claim auction pruned after claim")
	_MarketAuctions.clear_caches()
