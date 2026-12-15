extends DaoTestSuite
## Integration suite for Story 1.1 — Mid-Run Detach Full Lifecycle, Pre-Validation, Pre-Detach
## Sealing & Auction/Claim-Box Cleanup, Zero-Before-Transfer, Natal Reverse Re-Anchoring,
## Symmetric Market/Marketless Purse Handoff, Karma/Lives Forfeit, and 20+ Year S11 Survival (AC-OG-03).

const _SessionSuccession := preload("res://src/gameplay/session/session_succession.gd")
const _MarketAuctions := preload("res://src/gameplay/economy/market_auctions.gd")
const _Pruning := preload("res://src/gameplay/world/world_ticker_pruning.gd")


func test_mark_prior_player_zero_purse_and_null_player_guard() -> void:
	var gd: GameData = TestFixtures.small_game_data(false)
	var s: GameSession = TestFixtures.cached_session(
		7301, {"mode": "roll", "name": "Cựu Tu", "gender": "male", "origin": "tan_tu"}, gd
	)
	var pid: String = s.player.id
	s.player.linh_thach = 1234
	s.sync_player()
	assert_eq(float(s.db.get_record("people", pid).get("linh_thach", 0.0)), 1234.0, "precondition: DB holds 1234 LT")

	# Calling _mark_prior_player(..., false, true) with live s.player MUST zero DB purse (never a no-op).
	_SessionSuccession._mark_prior_player(s, pid, false, true)
	var rec: Dictionary = s.db.get_record("people", pid)
	assert_eq(float(rec.get("linh_thach", -1.0)), 0.0, "zero_purse=true MUST zero old_rec.linh_thach")
	assert_false(bool(rec.get("is_player", true)), "is_player flipped to false")
	assert_true(bool(rec.get("prior_player", false)), "prior_player marked true")
	var w_meta: Dictionary = s.db.get_record("world", "w_meta")
	assert_true(Array(w_meta.get("prior_player_ids", [])).has(pid), "w_meta.prior_player_ids recorded internally")
	assert_true(s.ticker.protected_person_ids.has(pid), "ticker.protected_person_ids recorded internally")

	# Defensive null-player guard: calling again when s.player == null must not crash.
	s.player = null
	_SessionSuccession._mark_prior_player(s, pid, false, true)
	assert_eq(float(s.db.get_record("people", pid).get("linh_thach", -1.0)), 0.0)
	s.shutdown()


func test_mid_run_detach_full_pipeline_market_world_and_s11_survival() -> void:
	var gd: GameData = TestFixtures.small_game_data(false)
	var llm := LlmService.new(gd)
	llm.enabled = false
	var codex_store := CodexStore.new()
	var s := GameSession.new(gd, llm, TestFixtures.tree(), codex_store)
	s.ratings_background = false
	assert_true(bool(s.new_game_with_world(7302, {
		"mode": "roll", "name": "Rời Xác Tích Hợp", "gender": "male", "origin": "tan_tu",
	}, TestFixtures.cached_world(7302, gd)).get("ok", false)))
	assert_true(s.db.count(WorldEconomy.TABLE) > 0, "precondition: market-enabled world")

	var prev_id: String = s.player.id
	var here_id: String = s.player.location_id
	var base_lt: int = 1000
	s.player.linh_thach = base_lt
	s.sync_player()

	# 1. Fill watchlist_npcs to cap 32 with living NPCs (excluding prev_id).
	var watch_pids: Array[String] = []
	for p in s.db.all("people"):
		var pd: Dictionary = p as Dictionary
		var pid_c: String = str(pd.get("id", ""))
		if pid_c != "" and pid_c != prev_id and bool(pd.get("alive", true)) and not bool(pd.get("is_beast", false)):
			watch_pids.append(pid_c)
			if watch_pids.size() >= 32:
				break
	assert_eq(watch_pids.size(), 32, "precondition: 32 living NPCs available for watchlist capacity test")
	var obs_seed: Dictionary = s.db.get_record("world", GameSession.OBSERVER_STATE_RECORD_ID)
	if obs_seed.is_empty():
		obs_seed = {"id": GameSession.OBSERVER_STATE_RECORD_ID, "session_mode": GameSession.MODE_MORTAL_PLAY}
	var wl_arr: Array = []
	for wpid in watch_pids:
		wl_arr.append({"pid": wpid, "star": 2, "star_level": 2})
		s.db.set_person_flag_raw(wpid, "observer_watched", true)
	obs_seed["watchlist_npcs"] = wl_arr
	s.db.put("world", obs_seed)

	# Pre-validation at watchlist-32: missing or invalid replace_pid aborts before Step 1 with zero state change.
	var digest_wl: String = TestFixtures.state_digest(s)
	var r_missing: Dictionary = s.detach_to_observer("")
	assert_false(bool(r_missing.get("ok", true)), "detach at 32 without replace_pid rejected")
	assert_eq(str(r_missing.get("reason", "")), "watchlist_full")
	assert_eq(TestFixtures.state_digest(s), digest_wl, "missing replace_pid caused zero state change")

	var r_invalid: Dictionary = s.detach_to_observer("p_not_watched_9999")
	assert_false(bool(r_invalid.get("ok", true)), "detach at 32 with invalid replace_pid rejected")
	assert_eq(str(r_invalid.get("reason", "")), "watchlist_full")
	assert_eq(TestFixtures.state_digest(s), digest_wl, "invalid replace_pid caused zero state change")

	var replace_pid: String = watch_pids[0]

	# 2. Unclaimed pending_tribulation_reward blocks pre-mutation; once cleared, detach clears & leaves it empty.
	s.pending_tribulation_reward = {"step_id": "trib_step_1", "reward_kind": "artifact"}
	var digest_tr: String = TestFixtures.state_digest(s)
	var r_trib: Dictionary = s.detach_to_observer(replace_pid)
	assert_false(bool(r_trib.get("ok", true)), "unclaimed pending_tribulation_reward blocks detach pre-mutation")
	assert_eq(str(r_trib.get("reason", "")), "pending_tribulation_reward")
	assert_eq(TestFixtures.state_digest(s), digest_tr, "tribulation blocker caused zero state change")
	s.pending_tribulation_reward = {}

	# 3. Active Phù Bảo sealing_job with reserved_ink and reserved material item.
	var irng := RandomNumberGenerator.new()
	irng.seed = 7302
	var sealed_mat: Dictionary = s.items.artifact(irng, 0, 1)
	sealed_mat["owner_id"] = prev_id
	sealed_mat["reserved"] = true
	sealed_mat["reserved_reason"] = "talisman_sealing"
	var mat_id: String = s.db.add("items", sealed_mat)
	var reserved_ink: int = 250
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

	# 4. Pre-Detach Auction & Claim Box fixtures: BOTH "announced" and "open" consignments + Claim Box item.
	var fire_s: int = s.season_index() + 2
	var ann_item: Dictionary = s.items.artifact(irng, 0, 1)
	ann_item["owner_id"] = _MarketAuctions.auction_owner("auc_detach_ann")
	ann_item["consigned_auction_id"] = "auc_detach_ann"
	var ann_item_id: String = s.db.add("items", ann_item)
	var ann_fee: int = 80
	s.db.put(_MarketAuctions.TABLE, {
		"id": "auc_detach_ann",
		"place_id": here_id,
		"status": "announced",
		"announced_season": s.season_index(),
		"fire_season": fire_s,
		"is_grand": false,
		"lots": [{
			"id": "lot_ann_1",
			"item_id": ann_item_id,
			"consignor_id": prev_id,
			"reserve": 200,
			"status": "pending",
			"reserved_listing_fee": ann_fee,
		}],
	})

	var open_item: Dictionary = s.items.artifact(irng, 0, 1)
	open_item["owner_id"] = _MarketAuctions.auction_owner("auc_detach_open")
	open_item["consigned_auction_id"] = "auc_detach_open"
	var open_item_id: String = s.db.add("items", open_item)
	var open_fee: int = 120
	s.db.put(_MarketAuctions.TABLE, {
		"id": "auc_detach_open",
		"place_id": here_id,
		"status": "open",
		"announced_season": s.season_index() - 2,
		"fire_season": s.season_index(),
		"is_grand": false,
		"lots": [{
			"id": "lot_open_1",
			"item_id": open_item_id,
			"consignor_id": prev_id,
			"reserve": 300,
			"status": "pending",
			"reserved_listing_fee": open_fee,
		}],
		"live_state": {"active": false},
	})

	var claim_item: Dictionary = s.items.artifact(irng, 0, 1)
	claim_item["owner_id"] = _MarketAuctions.claim_owner(here_id, prev_id)
	var claim_item_id: String = s.db.add("items", claim_item)

	# 5. Bind Natal Treasure on player to verify reverse re-anchoring on detach.
	var nat_item: Dictionary = s.items.artifact(irng, 1, 1)
	nat_item["owner_id"] = prev_id
	var nat_id: String = s.db.add("items", nat_item)
	s.player.natal_item_id = nat_id
	s.player.natal_seasons = 14
	s.player.natal_paused = false
	s.sync_player()

	# Snapshot MoneyLedger & Codex/Karma baseline right before detach.
	var ledger_before := MoneyLedger.new(s.db, s.player)
	ledger_before.open_season()
	var sc_before: Dictionary = ledger_before.season_check()
	var lives_before: int = codex_store.lives.size()
	var karma_before: int = s.karma
	var detach_s_idx: int = s.season_index()

	# Execute Mid-Run Detach with valid replace_pid!
	var res: Dictionary = s.detach_to_observer(replace_pid)
	assert_true(bool(res.get("ok", false)), "mid-run detach_to_observer(replace_pid) succeeds: %s" % str(res))
	assert_eq(s.session_mode(), GameSession.MODE_OBSERVER_READONLY)
	assert_eq(s.playthrough_status, GameSession.STATUS_OBSERVER)
	assert_true(s.player == null, "s.player nulled")
	assert_true(s.ticker.player == null, "s.ticker.player nulled")
	assert_true(s.knowledge == null, "s.knowledge nulled")
	assert_true(s.pending_tribulation_reward.is_empty(), "pending_tribulation_reward empty")

	# Verify watchlist eviction & auto-watch of former host.
	var obs_after: Dictionary = s.observer_state()
	var wl_after: Array = Array(obs_after.get("watchlist_npcs", []))
	assert_eq(wl_after.size(), 32, "watchlist remains at cap 32 after replacement")
	var wl_pids_after: Array = wl_after.map(func(e): return str((e as Dictionary).get("pid", "")))
	assert_false(wl_pids_after.has(replace_pid), "replaced NPC evicted from watchlist")
	assert_true(wl_pids_after.has(prev_id), "former host auto-watched")
	assert_false(bool(s.db.peek_record("people", replace_pid).get("observer_watched", false)), "evicted NPC observer_watched cleared")
	assert_true(bool(s.db.peek_record("people", prev_id).get("observer_watched", false)), "former host observer_watched set")

	# Verify Phù Bảo sealing_job cancelled & reserved material unflagged.
	var old_rec: Dictionary = s.db.get_record("people", prev_id)
	assert_true(old_rec.get("sealing_job", null) == null, "sealing_job cleared on released host")
	var mat_after: Dictionary = s.db.get_record("items", mat_id)
	assert_false(bool(mat_after.get("reserved", false)), "reserved material unflagged")
	assert_eq(str(mat_after.get("reserved_reason", "")), "", "reserved_reason cleared")

	# Verify BOTH "announced" and "open" consignments cancelled + Claim Box swept.
	var ann_after: Dictionary = s.db.get_record(_MarketAuctions.TABLE, "auc_detach_ann")
	var open_after: Dictionary = s.db.get_record(_MarketAuctions.TABLE, "auc_detach_open")
	assert_eq(str((Array(ann_after.get("lots", []))[0] as Dictionary).get("status", "")), "cancelled", "announced lot cancelled")
	assert_eq(int((Array(ann_after.get("lots", []))[0] as Dictionary).get("reserved_listing_fee", -1)), 0)
	assert_eq(str((Array(open_after.get("lots", []))[0] as Dictionary).get("status", "")), "cancelled", "open lot cancelled")
	assert_eq(int((Array(open_after.get("lots", []))[0] as Dictionary).get("reserved_listing_fee", -1)), 0)
	assert_eq(str(s.db.get_record("items", ann_item_id).get("owner_id", "")), prev_id, "announced consigned item returned")
	assert_eq(str(s.db.get_record("items", open_item_id).get("owner_id", "")), prev_id, "open consigned item returned")
	assert_eq(str(s.db.get_record("items", claim_item_id).get("owner_id", "")), prev_id, "Claim Box item swept to host")
	assert_true(_MarketAuctions.all_claim_boxes_for(s.db, prev_id).is_empty(), "zero claim box orphans remain")

	# Verify purse handoff includes base_lt + refunded reserved_ink + both refunded auction listing fees.
	var expected_lt: int = base_lt + reserved_ink + ann_fee + open_fee
	assert_eq(float(old_rec.get("linh_thach", -1.0)), float(expected_lt), "released host received full purse + refunds")
	assert_false(bool(old_rec.get("is_player", true)), "is_player == false")
	assert_true(bool(old_rec.get("prior_player", false)), "prior_player == true")

	# Verify Natal Treasure reverse re-anchoring.
	assert_eq(int(old_rec.get("natal_base_seasons", -1)), 14, "natal_base_seasons anchored from player.natal_seasons")
	assert_eq(int(old_rec.get("natal_anchor_season", -2)), detach_s_idx, "natal_anchor_season set to detach season_index")
	assert_eq(int(old_rec.get("natal_seasons", -1)), 0, "natal_seasons reset to 0 on returned NPC")

	# Verify MoneyLedger conservation |gap_w| < 1e-5 & |season_check().gap| < 1e-5.
	var ledger_after := MoneyLedger.new(s.db, null)
	var sc_after: Dictionary = ledger_after.season_check()
	var dm: float = float(sc_after.m_now) - float(sc_before.m_now)
	var dmint: float = float(sc_after.minted) - float(sc_before.minted)
	var dburn: float = float(sc_after.burned) - float(sc_before.burned)
	var dpnet: float = float(sc_after.player_net) - float(sc_before.player_net)
	var gap_w: float = dm - (dmint - dburn - dpnet)
	assert_true(absf(gap_w) < 1e-5, "detach MoneyLedger delta gap_w == 0 (got %f)" % gap_w)
	assert_true(absf(float(sc_after.gap)) < 1e-5, "detach season_check().gap == 0 (got %f)" % float(sc_after.gap))

	# Verify abandoned life Karma & Lives forfeited.
	assert_eq(codex_store.lives.size(), lives_before, "detach forfeits Lives entry (zero CodexStore lives recorded)")
	assert_eq(s.karma, karma_before, "detach forfeits Karma")
	assert_eq(s._last_death_karma_earned, 0, "no death karma awarded on detach")

	# Advance through auction fire_season and verify season_check().gap stays < 1e-5.
	while s.season_index() <= fire_s:
		var step_r: Dictionary = s.observer_step("1x")
		assert_true(bool(step_r.get("ok", false)), "observer_step through fire_season succeeds")
		var sc_step: Dictionary = MoneyLedger.new(s.db, null).season_check()
		assert_true(absf(float(sc_step.gap)) < 1e-5, "post-detach season_check().gap < 1e-5 at s=%d (got %f)" % [s.season_index(), float(sc_step.gap)])

	# 6. S11 Survival over 20+ years after releasing & killing the former host.
	# Clear observer_watched so we specifically prove prior_player / w_meta.prior_player_ids / protected_person_ids.
	s.db.set_person_flag_raw(prev_id, "observer_watched", false)
	var bio_ev_id: String = s.db.log_event(
		s.year, s.season, "biography", "Kỷ lục của cựu nhân vật.", [prev_id], [here_id], []
	)
	var host_kill: Dictionary = s.db.get_record("people", prev_id)
	host_kill["alive"] = false
	host_kill["death_year"] = s.year
	host_kill["death_cause"] = "Slain in fixture test"
	s.db.put("people", host_kill)

	# Add an ordinary dead stranger control NPC to prove S11 compaction is actively running.
	var ctrl_id: String = s.db.add("people", {
		"name": "Người Qua Đường",
		"alive": false,
		"death_year": s.year,
		"is_player": false,
		"is_beast": false,
		"realm_index": 0,
		"stage": 1,
		"age": 40.0,
		"attitude": 0,
		"techniques": [{"id": "t_dummy", "stage": 1}],
		"linh_can": {"elements": {"kim": 0.5}},
	})

	var future_year: int = s.year + 25
	var compacted_n: int = _Pruning.compact_dead_strangers(
		s.db, future_year, "", 10, {}, s.past_ties, s.ticker.protected_person_ids
	)
	assert_true(compacted_n >= 1, "S11 compaction actively compacted eligible dead strangers")
	assert_true(bool(s.db.get_record("people", ctrl_id).get("compacted", false)), "control dead stranger compacted")

	var host_after_s11: Dictionary = s.db.get_record("people", prev_id)
	assert_false(bool(host_after_s11.get("compacted", false)), "killed released host survives 25 years of S11 untouched")
	assert_true(host_after_s11.has("techniques") and host_after_s11.has("linh_can"), "released host retains full non-stub record")
	assert_true(bool(host_after_s11.get("prior_player", false)), "prior_player flag preserved")

	# Also verify non-news event pruning over 25 years preserves host biography event.
	_Pruning.prune_old_events(
		s.db, future_year, "", 10, {}, s.past_ties, s.ticker.protected_person_ids
	)
	var bio: Dictionary = GameQuery.biography(s, prev_id, {"page": 1, "page_size": 50})
	assert_true(bool(bio.get("found", false)), "released host biography intact after 25 years of S11")
	var bio_ids: Array = Array(bio.get("events", [])).map(func(e): return str((e as Dictionary).get("id", "")))
	assert_true(bio_ids.has(bio_ev_id), "released host biography event survived S11 pruning")
	s.shutdown()


func test_mid_run_detach_marketless_purse_handoff_and_paused_natal_treasure() -> void:
	var gd: GameData = TestFixtures.small_game_data(false)
	var s: GameSession = TestFixtures.cached_session(
		7303, {"mode": "roll", "name": "Vô Thị Rời Xác", "gender": "female", "origin": "tan_tu"}, gd
	)
	# Make world marketless (0 WorldEconomy records and no m_books).
	for e_rec in s.db.all(WorldEconomy.TABLE).duplicate():
		s.db.remove(WorldEconomy.TABLE, str((e_rec as Dictionary).id))
	if s.db.has_record(MoneyLedger.TABLE, MoneyLedger.BOOKS):
		s.db.remove(MoneyLedger.TABLE, MoneyLedger.BOOKS)
	assert_eq(s.db.count(WorldEconomy.TABLE), 0, "precondition: marketless world")
	assert_false(s.db.has_record(MoneyLedger.TABLE, MoneyLedger.BOOKS), "precondition: no m_books")

	var prev_id: String = s.player.id
	var irng3 := RandomNumberGenerator.new()
	irng3.seed = 7303
	var nat_item: Dictionary = s.items.artifact(irng3, 0, 1)
	nat_item["owner_id"] = prev_id
	var nat_id: String = s.db.add("items", nat_item)
	s.player.linh_thach = 777
	s.player.natal_item_id = nat_id
	s.player.natal_seasons = 9
	s.player.natal_paused = true
	s.sync_player()

	var res: Dictionary = s.detach_to_observer()
	assert_true(bool(res.get("ok", false)), "marketless detach_to_observer succeeds")
	assert_true(s.player == null)
	assert_true(s.ticker.player == null)
	assert_true(s.knowledge == null)
	assert_false(s.db.has_record(MoneyLedger.TABLE, MoneyLedger.BOOKS), "marketless detach does NOT create m_books")

	var old_rec: Dictionary = s.db.get_record("people", prev_id)
	assert_eq(float(old_rec.get("linh_thach", -1.0)), 777.0, "marketless purse handoff credits exact player_lt")
	assert_eq(int(old_rec.get("natal_base_seasons", -1)), 9, "paused Natal base seasons preserved")
	assert_eq(int(old_rec.get("natal_anchor_season", 0)), -1, "paused Natal anchor set to -1")
	assert_eq(int(old_rec.get("natal_seasons", -1)), 0, "NPC natal_seasons reset to 0")
	s.shutdown()


func test_entered_auction_detach_auto_leaves_conserves_money_pre_s1_and_records_legendary_provenance() -> void:
	# Regression for CL-P2-10 & AC-NA-11:
	# Entering an open auction (live_state.active == true), placing a bid countered by NPCs,
	# then detaching MUST auto-leave cleanly, settle/refund lots, preserve |gap_w| < 1e-5
	# measured STRICTLY BEFORE the next season's S1 open_season() reset, and record
	# "transferred" provenance in w_world_ledgers.artifacts on legendary/unique NPC auction sale.
	var gd: GameData = TestFixtures.small_game_data(false)
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	track_session(s)
	s.ratings_background = false
	assert_true(bool(s.new_game_with_world(7308, {
		"mode": "roll", "name": "Đấu Giá Rời Xác", "gender": "male", "origin": "tan_tu",
	}, TestFixtures.cached_world(7308, gd)).get("ok", false)))
	assert_true(s.db.count(WorldEconomy.TABLE) > 0, "precondition: market-enabled world")

	var prev_id: String = s.player.id
	var mkt := Market.new(gd, s.db, s.items)
	var place_id: String = ""
	var region_id: String = ""
	var holder_sect_id: String = ""
	for pl_v in s.db.all("places"):
		if not (pl_v is Dictionary):
			continue
		var pl: Dictionary = pl_v as Dictionary
		var pid_c: String = str(pl.get("id", ""))
		var sid_c: String = str(pl.get("holder", pl.get("sect_id", "")))
		var rid_c: String = str(pl.get("region_id", ""))
		if pid_c == "" or sid_c == "" or rid_c == "":
			continue
		if not s.db.has_record(WorldEconomy.TABLE, WorldEconomy.market_id(sid_c)):
			continue
		var acc: Dictionary = mkt.market_access_check(pid_c, s.player.sect_id)
		if bool(acc.get("ok", false)):
			place_id = pid_c
			region_id = rid_c
			holder_sect_id = sid_c
			break
	assert_true(place_id != "", "precondition: found accessible market place")

	s.player.location_id = place_id
	s.player.linh_thach = 50000
	s.sync_player()

	# Seed two wealthy realm-2+ sword NPC bidders at place_id so English bidding counter-bids
	# and clears the unique legendary lot cleanly to an NPC winner on auto-leave.
	var irng := RandomNumberGenerator.new()
	irng.seed = 7308
	for b_idx in range(2):
		var bid_id: String = "p_live_detach_bid_%d" % b_idx
		var c := TestFixtures.character({"kim": 88}, 68, 2, 1)
		c.id = bid_id
		c.name = "Kiếm Khách Đấu Giá %d" % b_idx
		c.is_player = false
		c.archetype = "kiem_tu"
		c.location_id = place_id
		c.sect_id = holder_sect_id
		c.sect_rank = "truong_lao"
		c.linh_thach = 40000
		var cp_rng := RandomNumberGenerator.new()
		cp_rng.seed = RngUtils.stable_hash("detach_auc_cp:" + bid_id)
		var main_m: Dictionary = s.items.cong_phap(cp_rng, 2, ["kim"], "", {"kind": "main"})
		CongPhap.learn(c, main_m)
		c.main_tech = str(main_m.tech_id)
		var prec: Dictionary = c.to_dict()
		prec["linh_thach"] = 40000.0
		prec["npc_traits"] = {"gained": [], "innate": ["collector"]}
		prec["pill_uses"] = {}
		s.db.put("people", prec)

	var auc_id: String = "auc_live_detach_test"
	var leg_item_id: String = s.db.add("items", {
		"kind": "artifact",
		"name": "Thanh Long Cổ Kiếm",
		"base": "phi_kiem",
		"tier": 2,
		"grade": 4,
		"element": "kim",
		"unique": true,
		"named": "",
		"attack": 122.0,
		"defense": 28.0,
		"affixes": [{"stat": "artifact_attack_pct", "value": 22.0}],
		"qty": 1,
		"owner_id": _MarketAuctions.auction_owner(auc_id),
	})
	assert_true(
		ItemFactory.is_legendary_or_unique(s.db.get_record("items", leg_item_id)),
		"precondition: Lot 0 item qualifies as legendary/unique"
	)

	var cons_item: Dictionary = s.items.artifact(irng, 0, 1)
	cons_item["owner_id"] = _MarketAuctions.auction_owner(auc_id)
	cons_item["consigned_auction_id"] = auc_id
	var cons_item_id: String = s.db.add("items", cons_item)
	var cons_fee: int = 150

	s.db.put(_MarketAuctions.TABLE, {
		"id": auc_id,
		"place_id": place_id,
		"region_id": region_id,
		"holder_sect_id": holder_sect_id,
		"market_sect_id": holder_sect_id,
		"is_great_seat": true,
		"status": "open",
		"announced_season": s.season_index() - 2,
		"fire_season": s.season_index(),
		"lots": [
			{
				"lot_id": "lot_leg_0",
				"item_id": leg_item_id,
				"consignor_id": "",
				"reserve": 1500,
				"appraised": 6500,
				"status": "pending",
			},
			{
				"lot_id": "lot_cons_1",
				"item_id": cons_item_id,
				"consignor_id": prev_id,
				"reserve": 999999,
				"appraised": 1200,
				"status": "pending",
				"reserved_listing_fee": cons_fee,
			},
		],
		"live_state": {"active": false},
		"eval_cache": {},
	})

	# Enter the live auction so live_state.active == true, then place an opening bid countered by NPCs.
	var enter_r: Dictionary = s.auction_enter(auc_id)
	assert_ok(enter_r, "auction_enter succeeds on open auction")
	var auc_entered: Dictionary = s.db.get_record(_MarketAuctions.TABLE, auc_id)
	assert_true(
		bool(Dictionary(auc_entered.get("live_state", {})).get("active", false)),
		"precondition: entered auction has live_state.active == true"
	)

	var bid_r: Dictionary = s.auction_bid(auc_id, 1500)
	assert_ok(bid_r, "opening player bid succeeds")
	assert_false(bool(bid_r.get("lot_settled", true)), "NPC counter-bid keeps live auction active mid-lot")
	var auc_mid: Dictionary = s.db.get_record(_MarketAuctions.TABLE, auc_id)
	assert_true(
		bool(Dictionary(auc_mid.get("live_state", {})).get("active", false)),
		"live_state.active remains true right before detach"
	)

	# Open MoneyLedger season baseline right before detach (before any next-season S1 open_season reset!).
	var ledger_before := MoneyLedger.new(s.db, s.player)
	ledger_before.open_season()
	var sc_before: Dictionary = ledger_before.season_check()
	assert_true(absf(float(sc_before.gap)) < 1e-5, "precondition: baseline season_check gap == 0")

	# Detach directly while entered in the live auction.
	var detach_r: Dictionary = s.detach_to_observer()
	assert_ok(detach_r, "detach_to_observer succeeds while entered in active live auction")
	assert_true(s.player == null, "s.player nulled after detach")

	# STRICTLY BEFORE any observer_step() / next-season S1 open_season() reset:
	# assert |gap_w| < 1e-5 and |season_check().gap| < 1e-5 (closing CL-P2-10!).
	var sc_after: Dictionary = MoneyLedger.new(s.db, null).season_check()
	var dm: float = float(sc_after.m_now) - float(sc_before.m_now)
	var dmint: float = float(sc_after.minted) - float(sc_before.minted)
	var dburn: float = float(sc_after.burned) - float(sc_before.burned)
	var dpnet: float = float(sc_after.player_net) - float(sc_before.player_net)
	var gap_w: float = dm - (dmint - dburn - dpnet)
	assert_true(absf(gap_w) < 1e-5, "entered-auction detach pre-S1 |gap_w| < 1e-5 (got %f)" % gap_w)
	assert_true(absf(float(sc_after.gap)) < 1e-5, "entered-auction detach pre-S1 |season_check.gap| < 1e-5 (got %f)" % float(sc_after.gap))

	# Verify cleanup_for_detach auto-left cleanly, settled Lot 0, and refunded/returned Lot 1.
	var auc_after: Dictionary = s.db.get_record(_MarketAuctions.TABLE, auc_id)
	assert_true(str(auc_after.get("status", "open")) != "open", "entered auction closed/settled on detach")
	assert_false(
		bool(Dictionary(auc_after.get("live_state", {})).get("active", false)),
		"live_state.active cleared on detach auto-leave"
	)
	var lots_after: Array = Array(auc_after.get("lots", []))
	var lot0: Dictionary = lots_after[0] as Dictionary
	var lot1: Dictionary = lots_after[1] as Dictionary
	assert_eq(str(lot0.get("status", "")), "sold", "legendary Lot 0 sold cleanly on auto-leave")
	var winner_id: String = str(lot0.get("winner_id", ""))
	assert_true(winner_id != "" and winner_id != prev_id, "legendary Lot 0 won by an NPC bidder (%s)" % winner_id)
	assert_eq(str(s.db.get_record("items", leg_item_id).get("owner_id", "")), winner_id, "legendary item transferred to NPC winner")

	assert_true(str(lot1.get("status", "pending")) != "pending", "player-consigned Lot 1 resolved/refunded on detach")
	assert_eq(int(lot1.get("reserved_listing_fee", -1)), 0, "consigned Lot 1 reserved_listing_fee refunded to 0")
	assert_eq(str(s.db.get_record("items", cons_item_id).get("owner_id", "")), prev_id, "unsold consigned Lot 1 returned to former host")
	assert_true(_MarketAuctions.all_claim_boxes_for(s.db, prev_id).is_empty(), "zero claim-box orphans after entered-auction detach")

	# Verify AC-NA-11: legendary/unique NPC auction sale recorded "transferred" provenance in w_world_ledgers.artifacts.
	var led: Dictionary = s.db.peek_record("world", "w_world_ledgers")
	var artifacts_map: Dictionary = led.get("artifacts", {}) as Dictionary
	assert_true(artifacts_map.has(leg_item_id), "w_world_ledgers.artifacts recorded sold legendary item %s" % leg_item_id)
	var art_entry: Dictionary = artifacts_map.get(leg_item_id, {}) as Dictionary
	var art_evs: Array = Array(art_entry.get("events", []))
	var found_transferred: bool = false
	for raw_ae in art_evs:
		if raw_ae is Dictionary:
			var ae: Dictionary = raw_ae as Dictionary
			if (
				str(ae.get("kind", "")) == "transferred"
				and str(ae.get("person_id", "")) == winner_id
				and str(ae.get("cause_ref", "")) == "auction:" + auc_id
			):
				found_transferred = true
				break
	assert_true(
		found_transferred,
		"AC-NA-11: legendary NPC auction sale recorded 'transferred' provenance for winner=%s (events=%s)"
		% [winner_id, str(art_evs)]
	)
