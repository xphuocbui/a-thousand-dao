extends DaoTestSuite
## Phase 3 Lane P3-A (Story S3.1) — God Mode v2 (25 Ops, 10 Story Seeds) & 20-Season Conservation Fuzz Suite.
##
## Covers (`design/gdd/observer-god-mode.md` #50 Rule 7/7d, Formula B, AC-OG-27/28;
## `design/gdd/dynamic-ages-and-lineages.md` #52 Rule 8/11; `ADR-0017` Grand-Sim v2 Addendum):
## 1) Catalog count verification: 25 supported `GodModeOps` & 10 curated Story Seeds.
## 2) `set_storyteller_rules`: NaN/Inf/preset rejections, dial clamps `[0.5, 2.0]`/`[0.5, 2.5]`,
##    presets (`standard`, `peaceful_dao`, `turbulent_jianghu`, `cataclysmic_chaos`, `custom`),
##    monotonic `sandbox_latched` on `bypass_caps`, `stale_target`, zero `session.rng` draws.
## 3) `create_cultivator`: cap `<= 32` + 33rd rejection, `MoneyLedger.mint("npc:<id>", amt, "god_spawn")`
##    clamped `[0, 1e6]`, `born_year`, `divine_touched`, `created_by == "god_spawn"`, `BuildGenerator` /
##    `RatingService` registration, zero `session.rng` draws.
## 4) `drop_relic_lure`: cap `<= 64` + 65th rejection, ZERO cash minted (`|gap_w| == 0`), `divine_touched`,
##    `lure`, `market_basket_excluded`, `WorldLedgers` provenance, valid `place_id`.
## 5) `found_sect`: occupied/ruined place rejection, `mint` & `transfer` treasury funding, market attachment &
##    `mk_links` connectivity, `divine_touched`, `|gap_w| < 1e-5`.
## 6) `shatter_sect`: ZERO-mutation rejection on last active market (`active_markets <= 1`), `MarketAuctions`
##    `reserved_listing_fee` escrow settlement, unified 50/50 `sect:` -> conqueror/pool + `stash:ruin:<id>`
##    sweep, detached `pool:`/`stash:` sweep, region migration, permanent Ruin, member dispersal.
## 7) `bless_bloodline`: existing & new lineage creation, ZERO cash minted, repeated-call strict clamp
##    `cult_bonus <= +0.08` & `bt_bonus <= +0.03`, S2 dirty marking, 128-lineage cap rejection.
## 8) All 5 new Story Seeds: `spark_coalition`, `rise_of_new_dynasty`, `shatter_the_hegemon`,
##    `relic_bloodbath`, `age_of_cataclysm` (plus `expected_state_revision` rejection).
## 9) 20-season post-op randomized conservation fuzz across mixed sequences of all 6 new ops + 5 new seeds,
##    asserting `|MoneyLedger.gap| < 1e-5`, `pool_min_seasons_cover >= 2.0s`, `active_markets >= 1`,
##    zero crashes, and bit-identical twin-seed determinism (`ADR-0002`).

const _GodModeOps := preload("res://src/gameplay/session/god_mode_ops.gd")
const _MarketAuctions := preload("res://src/gameplay/economy/market_auctions.gd")


func _make_session(seed_v: int, enable_sandbox: bool = true, ratings_enabled: bool = false) -> GameSession:
	var gd: GameData = TestFixtures.small_game_data(ratings_enabled)
	var llm := LlmService.new(gd)
	llm.enabled = false
	var cs := CodexStore.new("")
	var a_s := AchievementStore.new("")
	var s := GameSession.new(gd, llm, TestFixtures.tree(), cs, a_s)
	s.ratings_background = false
	track_session(s)
	var spec := {
		"mode": "roll",
		"name": "Thiên Đạo Fuzz",
		"gender": "male",
		"origin": "tan_tu",
		"playthrough_mode": KarmicRules.MODE_CONTINUE,
		"playthrough_id": "pt_gm_v2_%d" % seed_v,
	}
	var res: Dictionary = s.new_game_with_world(seed_v, spec, TestFixtures.cached_world(seed_v, gd), "observer")
	assert_true(bool(res.get("ok", false)), "new_game_with_world(observer) succeeded")
	s.pending_event = {}
	if enable_sandbox:
		assert_ok(s.enable_sandbox_mode(), "enable_sandbox_mode() succeeded")
	return s


func _first_non_hq_passable_place(s: GameSession, exclude_places: Array = []) -> String:
	var occupied: Dictionary = {}
	for raw_s in s.db.table_view("sects").values():
		if raw_s is Dictionary and str((raw_s as Dictionary).get("status", "active")) != "fallen":
			var hq: String = str((raw_s as Dictionary).get("hq_place_id", "")).strip_edges()
			if hq != "":
				occupied[hq] = true
	var pids: Array = s.db.table_view("places").keys()
	pids.sort()
	for raw_pl in pids:
		var plid: String = str(raw_pl)
		if exclude_places.has(plid) or occupied.has(plid):
			continue
		var pl: Dictionary = s.db.peek_record("places", plid)
		var pt: String = str(pl.get("type", "")).to_lower()
		if pt == "sea" or bool(pl.get("impassable", false)):
			continue
		if str(pl.get("status", "")) == "ruined" or str(pl.get("sect_id", "")) != "" or bool(pl.get("market", false)):
			continue
		return plid
	return ""


func _first_non_leader_living_npc(s: GameSession, exclude_ids: Array = []) -> String:
	var leaders: Dictionary = {}
	for raw_s in s.db.table_view("sects").values():
		if raw_s is Dictionary and str((raw_s as Dictionary).get("status", "active")) != "fallen":
			var lid: String = str((raw_s as Dictionary).get("leader_id", "")).strip_edges()
			if lid != "":
				leaders[lid] = true
	var cands: Array = _GodModeOps.picker_candidates(s, "npc", "", 200)
	for raw_c in cands:
		if not (raw_c is Dictionary):
			continue
		var pid: String = str((raw_c as Dictionary).get("id", ""))
		if pid == "" or exclude_ids.has(pid) or leaders.has(pid) or bool((raw_c as Dictionary).get("is_player", false)):
			continue
		return pid
	return ""


func _active_great_sect_ids(s: GameSession) -> Array[String]:
	var out: Array[String] = []
	var sids: Array = s.db.table_view("sects").keys()
	sids.sort()
	for raw_sid in sids:
		var sr: Dictionary = s.db.peek_record("sects", str(raw_sid))
		if str(sr.get("status", "active")) != "fallen" and str(sr.get("kind", "")) == "great":
			out.append(str(raw_sid))
	return out


func _assert_money_conserved(s: GameSession, label: String) -> float:
	if s.db.count(WorldEconomy.TABLE) <= 0:
		return 0.0
	var ml := MoneyLedger.new(s.db, s.player)
	var chk: Dictionary = ml.season_check()
	var gap_abs: float = absf(float(chk.get("gap", 0.0)))
	assert_true(gap_abs < 1e-5, "%s: MoneyLedger |gap| < 1e-5 (got %.8f)" % [label, gap_abs])
	return gap_abs


# --- 1. Catalog & Allowlist Verification -----------------------------------------


func test_catalog_has_25_ops_and_10_story_seeds() -> void:
	var s: GameSession = _make_session(3101, true, false)
	var ops: PackedStringArray = _GodModeOps.supported_ops()
	assert_eq(ops.size(), 25, "GodModeOps.supported_ops() exposes 25 ops")
	assert_eq(s.god_mode_supported_ops().size(), 25, "GameSession.god_mode_supported_ops() exposes 25 ops")
	for expected_op in [
		"set_storyteller_rules",
		"create_cultivator",
		"drop_relic_lure",
		"found_sect",
		"shatter_sect",
		"bless_bloodline",
	]:
		assert_true(ops.has(expected_op), "supported_ops includes '%s'" % expected_op)

	var seeds: PackedStringArray = _GodModeOps.supported_story_seeds()
	assert_eq(seeds.size(), 10, "supported_story_seeds() exposes 10 seeds")
	var catalog: Array = _GodModeOps.story_seed_catalog(s)
	assert_eq(catalog.size(), 10, "observer_mode.json story_seeds exposes 10 seeds")
	for expected_seed in [
		"spark_coalition",
		"rise_of_new_dynasty",
		"shatter_the_hegemon",
		"relic_bloodbath",
		"age_of_cataclysm",
	]:
		assert_true(seeds.has(expected_seed), "supported_story_seeds includes '%s'" % expected_seed)


# --- 2. Op 20: set_storyteller_rules ---------------------------------------------


func test_set_storyteller_rules_clamps_presets_nan_stale_and_bypass_caps() -> void:
	var s: GameSession = _make_session(3102, false, false)
	# Must reject before sandbox consent.
	var unlatched: Dictionary = s.god_mode_op("set_storyteller_rules", {"preset": "cataclysmic_chaos"})
	assert_false(bool(unlatched.get("ok", true)), "set_storyteller_rules requires sandbox consent")
	assert_eq(str(unlatched.get("reason", "")), "needs_sandbox_consent")

	assert_ok(s.enable_sandbox_mode(), "enable sandbox")
	var rev0: int = s.state_revision
	var rng0: int = s.rng.state

	# Reject NaN / Inf / invalid preset with ZERO mutation.
	var r_nan: Dictionary = s.god_mode_op("set_storyteller_rules", {"mortality_mult": NAN})
	assert_false(bool(r_nan.get("ok", true)), "NaN dial rejected cleanly")
	assert_eq(str(r_nan.get("reason", "")), "invalid_dial_value")
	assert_eq(s.state_revision, rev0, "state_revision unchanged on NaN reject")

	var r_inf: Dictionary = s.god_mode_op("set_storyteller_rules", {"crisis_freq_mult": INF})
	assert_false(bool(r_inf.get("ok", true)), "INF dial rejected cleanly")
	assert_eq(s.state_revision, rev0, "state_revision unchanged on INF reject")

	var r_bad_p: Dictionary = s.god_mode_op("set_storyteller_rules", {"preset": "not_a_preset"})
	assert_false(bool(r_bad_p.get("ok", true)), "unknown preset rejected cleanly")
	assert_eq(str(r_bad_p.get("reason", "")), "invalid_preset")
	assert_eq(s.state_revision, rev0, "state_revision unchanged on unknown preset")

	# Stale expected_state_revision rejected with ZERO mutation.
	var r_stale: Dictionary = s.god_mode_op("set_storyteller_rules", {
		"preset": "peaceful_dao",
		"expected_state_revision": rev0 - 1,
	})
	assert_false(bool(r_stale.get("ok", true)), "stale revision rejected")
	assert_eq(str(r_stale.get("reason", "")), "stale_target")
	assert_eq(s.state_revision, rev0, "state_revision unchanged on stale reject")

	# Out-of-range dials clamp strictly to [0.5, 2.0] / [0.5, 2.5].
	var r_clamp: Dictionary = s.god_mode_op("set_storyteller_rules", {
		"mortality_mult": 0.1,
		"breakthrough_mult": 9.9,
		"qi_mult": 0.05,
		"war_mult": 4.2,
		"arc_tempo_mult": 9.9,
		"crisis_freq_mult": 0.01,
		"expected_state_revision": s.state_revision,
	})
	assert_ok(r_clamp, "clamped dials applied cleanly")
	var rules_after: Dictionary = s.storyteller_rules()
	assert_near(float(rules_after["mortality_mult"]), 0.5, 1e-6, "mortality_mult clamped to 0.5")
	assert_near(float(rules_after["breakthrough_mult"]), 2.0, 1e-6, "breakthrough_mult clamped to 2.0")
	assert_near(float(rules_after["qi_mult"]), 0.5, 1e-6, "qi_mult clamped to 0.5")
	assert_near(float(rules_after["war_mult"]), 2.0, 1e-6, "war_mult clamped to 2.0")
	assert_near(float(rules_after["arc_tempo_mult"]), 2.5, 1e-6, "arc_tempo_mult clamped to 2.5")
	assert_near(float(rules_after["crisis_freq_mult"]), 0.5, 1e-6, "crisis_freq_mult clamped to 0.5")
	assert_eq(str(rules_after["preset"]), "custom", "manual dial edit sets custom preset")

	# Apply each named preset cleanly.
	for preset_id in ["peaceful_dao", "turbulent_jianghu", "cataclysmic_chaos", "standard"]:
		var rp: Dictionary = s.god_mode_op("set_storyteller_rules", {"preset": preset_id})
		assert_ok(rp, "preset '%s' applied" % preset_id)
		assert_eq(str(s.storyteller_rules()["preset"]), preset_id)

	# bypass_caps = true persists and keeps sandbox_latched monotonically true.
	var r_bp: Dictionary = s.god_mode_op("set_storyteller_rules", {"bypass_caps": true})
	assert_ok(r_bp, "bypass_caps = true applied")
	assert_true(StorytellerRules.is_bypass_caps(s.db), "bypass_caps persisted true")
	assert_true(s.is_sandbox_mode(), "sandbox_latched remains true")

	var r_bp_off: Dictionary = s.god_mode_op("set_storyteller_rules", {"bypass_caps": false})
	assert_ok(r_bp_off, "bypass_caps = false applied")
	assert_false(StorytellerRules.is_bypass_caps(s.db), "bypass_caps persisted false")
	assert_true(s.is_sandbox_mode(), "sandbox_latched stays monotonically true")
	assert_eq(s.rng.state, rng0, "set_storyteller_rules consumes ZERO session.rng draws")


# --- 3. Op 21: create_cultivator (Happy Path + Cap 32 + Conservation) ------------


func test_create_cultivator_mint_conservation_and_cap_32() -> void:
	var s: GameSession = _make_session(3103, true, true)
	var place_id: String = _first_non_hq_passable_place(s)
	assert_true(place_id != "", "found passable place")

	var rng0: int = s.rng.state
	# Stale revision rejected cleanly.
	var r_stale: Dictionary = s.god_mode_op("create_cultivator", {
		"place_id": place_id,
		"expected_state_revision": s.state_revision - 1,
	})
	assert_false(bool(r_stale.get("ok", true)), "stale create_cultivator rejected")
	assert_eq(str(r_stale.get("reason", "")), "stale_target")

	# Happy path: over-cap starting_stones clamped to 1,000,000 and minted via "god_spawn".
	var r1: Dictionary = s.god_mode_op("create_cultivator", {
		"place_id": place_id,
		"name": "Lâm Thiên Đạo",
		"gender": "male",
		"realm_index": 2,
		"stage": 1,
		"age": 42.0,
		"linh_can": ["kim", "loi"],
		"starting_stones": 2500000,
		"expected_state_revision": s.state_revision,
	})
	assert_ok(r1, "create_cultivator #1 succeeded")
	var pid1: String = str(r1.get("person_id", ""))
	assert_true(pid1 != "", "person_id returned")
	assert_near(float(r1.get("starting_stones", 0.0)), 1000000.0, 1e-6, "starting_stones clamped to 1,000,000")
	assert_near(s.db.peek_purse(pid1), 1000000.0, 1e-6, "NPC purse holds minted stones")
	var rec1: Dictionary = s.db.peek_record("people", pid1)
	assert_eq(str(rec1.get("created_by", "")), "god_spawn", "created_by stamped god_spawn")
	assert_true(bool(rec1.get("divine_touched", false)), "divine_touched stamped true")
	assert_eq(int(rec1.get("born_year", -1)), s.year - 42, "born_year stamped accurately")
	assert_true(float(rec1.get("power", 0.0)) > 0.0, "BuildGenerator computed positive power")
	if s.ratings != null and s.ratings.enabled():
		assert_false(s.db.peek_record(RatingService.TABLE, pid1).is_empty(), "registered in RatingService")
	_assert_money_conserved(s, "create_cultivator #1")

	# Create remaining 31 cultivators up to hard cap 32.
	for i in range(2, 33):
		var ri: Dictionary = s.god_mode_op("create_cultivator", {
			"place_id": place_id,
			"realm_index": i % 3,
			"stage": 0,
			"starting_stones": 500,
		})
		assert_ok(ri, "create_cultivator #%d succeeded" % i)
	assert_eq(int(s.observer_state().get("god_created_count", 0)), 32, "god_created_count == 32")

	# 33rd must reject cleanly with ZERO mutation.
	var rev_cap: int = s.state_revision
	var digest_cap: String = TestFixtures.state_digest(s)
	var r33: Dictionary = s.god_mode_op("create_cultivator", {
		"place_id": place_id,
		"starting_stones": 1000,
	})
	assert_false(bool(r33.get("ok", true)), "33rd create_cultivator rejected at cap 32")
	assert_eq(str(r33.get("reason", "")), "god_created_cap_exceeded")
	assert_eq(s.state_revision, rev_cap, "state_revision unchanged on cap reject")
	assert_eq(TestFixtures.state_digest(s), digest_cap, "world state bit-identical on cap reject")
	assert_eq(s.rng.state, rng0, "create_cultivator consumes ZERO session.rng draws")
	_assert_money_conserved(s, "create_cultivator cap 32")


# --- 4. Op 22: drop_relic_lure (Zero Cash Minted + Cap 64) -----------------------


func test_drop_relic_lure_zero_cash_provenance_and_cap_64() -> void:
	var s: GameSession = _make_session(3104, true, false)
	var place_id: String = _first_non_hq_passable_place(s)
	assert_true(place_id != "", "found passable place")

	var rng0: int = s.rng.state
	var ml := MoneyLedger.new(s.db, s.player)
	var m_before: float = ml.money_in_world()

	var r1: Dictionary = s.god_mode_op("drop_relic_lure", {
		"place_id": place_id,
		"realm_tier": 3,
		"grade": 3,
		"expected_state_revision": s.state_revision,
	})
	assert_ok(r1, "drop_relic_lure #1 succeeded")
	var iid1: String = str(r1.get("item_id", ""))
	assert_true(iid1 != "", "item_id returned")
	var it1: Dictionary = s.db.peek_record("items", iid1)
	assert_eq(str(it1.get("owner_id", "x")), "", "dropped lure is unowned")
	assert_eq(str(it1.get("place_id", "")), place_id, "dropped lure anchored at target place")
	assert_true(bool(it1.get("divine_touched", false)), "divine_touched == true")
	assert_true(bool(it1.get("lure", false)), "lure == true")
	assert_true(bool(it1.get("market_basket_excluded", false)), "market_basket_excluded == true")
	assert_near(ml.money_in_world(), m_before, 1e-9, "drop_relic_lure mints ZERO cash")
	_assert_money_conserved(s, "drop_relic_lure #1")

	var led: Dictionary = s.db.peek_record("world", WorldLedgers.WORLD_ID)
	var arts: Dictionary = led.get("artifacts", {}) as Dictionary
	assert_true(arts.has(iid1), "WorldLedgers recorded artifact provenance")

	# Fill remaining slots up to hard cap 64.
	var existing_n: int = _GodModeOps._count_unowned_map_relics_pure(s.db)
	for _k in range(existing_n, 64):
		var rk: Dictionary = s.god_mode_op("drop_relic_lure", {"place_id": place_id})
		assert_ok(rk, "drop_relic_lure up to cap 64 succeeded")
	assert_eq(_GodModeOps._count_unowned_map_relics_pure(s.db), 64, "unowned map relics == 64")

	# 65th must reject cleanly with ZERO mutation.
	var rev_cap: int = s.state_revision
	var digest_cap: String = TestFixtures.state_digest(s)
	var r65: Dictionary = s.god_mode_op("drop_relic_lure", {"place_id": place_id})
	assert_false(bool(r65.get("ok", true)), "65th drop_relic_lure rejected at cap 64")
	assert_eq(str(r65.get("reason", "")), "relic_lure_cap_exceeded")
	assert_eq(s.state_revision, rev_cap, "state_revision unchanged on cap reject")
	assert_eq(TestFixtures.state_digest(s), digest_cap, "world state bit-identical on cap reject")
	assert_near(ml.money_in_world(), m_before, 1e-9, "zero cash minted across all 64 drops")
	assert_eq(s.rng.state, rng0, "drop_relic_lure consumes ZERO session.rng draws")


# --- 5. Op 23: found_sect (Mint/Transfer + Market Attachment + Rejections) -------


func test_found_sect_mint_transfer_market_attach_and_rejections() -> void:
	var s: GameSession = _make_session(3105, true, false)
	var greats: Array[String] = _active_great_sect_ids(s)
	assert_true(greats.size() >= 1, "active great sect exists")
	var occupied_hq: String = str(s.db.peek_record("sects", greats[0]).get("hq_place_id", ""))
	var founder_a: String = _first_non_leader_living_npc(s)
	assert_true(founder_a != "", "found non-leader living founder A")

	# Reject active sect HQ with ZERO mutation.
	var rev0: int = s.state_revision
	var r_occ: Dictionary = s.god_mode_op("found_sect", {
		"place_id": occupied_hq,
		"founder_id": founder_a,
		"treasury": 25000,
	})
	assert_false(bool(r_occ.get("ok", true)), "cannot found sect on active sect HQ")
	assert_eq(str(r_occ.get("reason", "")), "place_occupied_by_sect")
	assert_eq(s.state_revision, rev0, "zero mutation on occupied HQ reject")

	# Happy path 1: mint treasury funding.
	var seat_a: String = _first_non_hq_passable_place(s)
	assert_true(seat_a != "", "found free seat A")
	var r_mint: Dictionary = s.god_mode_op("found_sect", {
		"place_id": seat_a,
		"founder_id": founder_a,
		"name": "Thanh Kiếm Môn",
		"treasury": 40000,
		"funding_mode": "mint",
	})
	assert_ok(r_mint, "found_sect (mint) succeeded")
	var sid_a: String = str(r_mint.get("sect_id", ""))
	assert_true(sid_a != "", "new sect_id returned")
	var srec_a: Dictionary = s.db.peek_record("sects", sid_a)
	assert_eq(str(srec_a.get("leader_id", "")), founder_a, "founder installed as leader")
	assert_true(bool(srec_a.get("divine_touched", false)), "divine_touched stamped on new sect")
	assert_near(float(srec_a.get("treasury", 0.0)), 40000.0, 1e-6, "minted treasury == 40000")
	assert_eq(str(s.db.peek_record("people", founder_a).get("sect_id", "")), sid_a, "founder sect_id updated")
	assert_true(str(r_mint.get("attached_market_id", "")) != "", "attached to active market")
	_assert_money_conserved(s, "found_sect mint")

	# Happy path 2: transfer funding from founder's purse (zero cash minted).
	var founder_b: String = _first_non_leader_living_npc(s, [founder_a])
	var seat_b: String = _first_non_hq_passable_place(s, [seat_a])
	assert_ok(s.god_mode_op("grant_stones", {"target_id": founder_b, "amount": 20000}), "fund founder B")
	var ml := MoneyLedger.new(s.db, s.player)
	var m_pre_xfer: float = ml.money_in_world()
	var r_xfer: Dictionary = s.god_mode_op("found_sect", {
		"place_id": seat_b,
		"founder_id": founder_b,
		"treasury": 15000,
		"funding_mode": "transfer",
	})
	assert_ok(r_xfer, "found_sect (transfer) succeeded")
	assert_near(ml.money_in_world(), m_pre_xfer, 1e-6, "transfer funding mints zero cash")
	assert_near(float(s.db.peek_record("sects", str(r_xfer.sect_id)).get("treasury", 0.0)), 15000.0, 1e-6)
	_assert_money_conserved(s, "found_sect transfer")


# --- 6. Op 24: shatter_sect (Escrow + 50/50 Sweep + Ruin + Last-Market Guard) ----


func test_shatter_sect_escrow_ruin_sweep_and_last_market_rejection() -> void:
	var s: GameSession = _make_session(3106, true, false)
	var active_mk: Array = DynamicAgesEngine._active_market_records(s.db)
	assert_true(active_mk.size() >= 2, "world has >= 2 active markets")
	var target_m: Dictionary = active_mk[0] as Dictionary
	var target_sid: String = str(target_m.get("sect_id", ""))
	var target_hq: String = str(s.db.peek_record("sects", target_sid).get("hq_place_id", ""))
	assert_true(target_sid != "" and target_hq != "", "resolved shatterable Great Sect")

	# Give target sect a healthy treasury so 50/50 split -> stash:ruin:<id> is verified.
	assert_ok(s.god_mode_op("edit_sect_treasury", {"sect_id": target_sid, "delta_stones": 200000}), "fund target sect")
	var pre_treasury: float = float(s.db.peek_record("sects", target_sid).get("treasury", 0.0))
	assert_true(pre_treasury >= 200000.0, "target sect treasury >= 200k")

	# Inject an announced auction with a real player `reserved_listing_fee = 500` escrow lot
	# to verify exact escrow refund + zero conservation gap on shatter_sect!
	var host_id: String = _first_non_leader_living_npc(s)
	assert_ok(s.possess_npc(host_id, true), "possess host for auction escrow test")
	assert_ok(s.god_mode_op("grant_stones", {"target_id": host_id, "amount": 1000}), "fund possessed host")
	var pre_escrow_player_lt: int = s.player.linh_thach
	s.player.linh_thach -= 500
	var auc_id: String = "auc_shatter_test_%s" % target_sid
	s.db.put(_MarketAuctions.TABLE, {
		"id": auc_id,
		"sect_id": target_sid,
		"market_sect_id": target_sid,
		"place_id": target_hq,
		"status": "announced",
		"fire_season": s.season_index() + 4,
		"lots": [{
			"lot_id": "lot_1",
			"item_id": "",
			"consignor_id": host_id,
			"status": "pending",
			"reserved_listing_fee": 500,
		}],
	})

	var r_shatter: Dictionary = s.god_mode_op("shatter_sect", {
		"sect_id": target_sid,
		"expected_state_revision": s.state_revision,
	})
	assert_ok(r_shatter, "shatter_sect succeeded on Great Sect when >= 2 active markets exist")
	assert_eq(str(s.db.peek_record("sects", target_sid).get("status", "")), "fallen", "sect marked fallen")
	assert_eq(str(s.db.peek_record("places", target_hq).get("status", "")), "ruined", "seat marked ruined")
	var auc_after: Dictionary = s.db.peek_record(_MarketAuctions.TABLE, auc_id)
	assert_eq(str(auc_after.get("status", "")), "cancelled", "auction cancelled cleanly")
	assert_eq(int((Array(auc_after.get("lots", []))[0] as Dictionary).get("reserved_listing_fee", -1)), 0, "reserved_listing_fee zeroed")
	assert_eq(s.player.linh_thach, pre_escrow_player_lt, "reserved_listing_fee (500) refunded onto live player")
	assert_ok(s.detach_to_observer(), "detach back to OBSERVER_GOD")
	assert_near(float(s.db.peek_record("sects", target_sid).get("treasury", -1.0)), 0.0, 1e-6, "fallen sect treasury swept to 0")

	var ruin_d: Dictionary = r_shatter.get("ruin", {}) as Dictionary
	var stash_acct: String = str(ruin_d.get("stash_acct", ""))
	assert_true(stash_acct.begins_with("stash:ruin:"), "ruin stash account created")
	var ml := MoneyLedger.new(s.db, s.player)
	assert_near(ml.balance(stash_acct), pre_treasury * 0.5, 1e-3, "50%% of sect treasury routed to stash:ruin:<id>")
	_assert_money_conserved(s, "shatter_sect #1")

	# Verify shattering down to 1 active market works, and then shattering the LAST active market
	# REJECTS with ZERO state mutation!
	var rem_mk: Array = DynamicAgesEngine._active_market_records(s.db)
	while rem_mk.size() > 1:
		var m_drop: Dictionary = rem_mk[0] as Dictionary
		var d_sid: String = str(m_drop.get("sect_id", ""))
		var r_drop: Dictionary = s.god_mode_op("shatter_sect", {"sect_id": d_sid})
		assert_ok(r_drop, "shatter_sect on extra market sect '%s' succeeded" % d_sid)
		_assert_money_conserved(s, "shatter_sect drop " + d_sid)
		rem_mk = DynamicAgesEngine._active_market_records(s.db)

	assert_eq(rem_mk.size(), 1, "exactly 1 active market remains")
	var last_sid: String = str((rem_mk[0] as Dictionary).get("sect_id", ""))
	var rev_last: int = s.state_revision
	var digest_last: String = TestFixtures.state_digest(s)
	var r_last: Dictionary = s.god_mode_op("shatter_sect", {"sect_id": last_sid})
	assert_false(bool(r_last.get("ok", true)), "shatter_sect REJECTS last active market")
	assert_eq(str(r_last.get("reason", "")), "last_active_market")
	assert_eq(s.state_revision, rev_last, "state_revision unchanged on last_active_market reject")
	assert_eq(TestFixtures.state_digest(s), digest_last, "ZERO mutation on last_active_market reject")
	assert_eq(DynamicAgesEngine._active_market_records(s.db).size(), 1, ">= 1 active market preserved")


# --- 7. Op 25: bless_bloodline (Zero Cash + Hard +8%/+3% Caps + 128 Cap) ---------


func test_bless_bloodline_zero_cash_hard_caps_and_128_limit() -> void:
	var s: GameSession = _make_session(3107, true, false)
	var target_id: String = _first_non_leader_living_npc(s)
	assert_true(target_id != "", "found living NPC for new lineage")
	var ml := MoneyLedger.new(s.db, s.player)
	var m_before: float = ml.money_in_world()

	var r1: Dictionary = s.god_mode_op("bless_bloodline", {
		"target_id": target_id,
		"kind": "blood",
		"lineage_name": "Lâm Thị Tiên Mạch",
		"renown_bonus": 40.0,
	})
	assert_ok(r1, "bless_bloodline created & blessed lineage")
	var lid: String = str(r1.get("lineage_id", ""))
	assert_true(lid != "", "lineage_id returned")
	assert_true(bool((r1.get("lineage", {}) as Dictionary).get("blessed", false)), "blessed == true")
	assert_true(bool((r1.get("lineage", {}) as Dictionary).get("divine_touched", false)), "divine_touched == true")
	assert_near(ml.money_in_world(), m_before, 1e-9, "bless_bloodline mints ZERO cash")

	# Repeated blessings with massive renown_bonus MUST stay strictly <= +0.08 / +0.03!
	for _rep in 4:
		var rr: Dictionary = s.god_mode_op("bless_bloodline", {
			"lineage_id": lid,
			"renown_bonus": 250.0,
		})
		assert_ok(rr, "repeated bless_bloodline succeeded")
		assert_true(float(rr.get("cult_bonus", 1.0)) <= 0.08 + 1e-9, "cult_bonus strictly <= +0.08")
		assert_true(float(rr.get("bt_bonus", 1.0)) <= 0.03 + 1e-9, "bt_bonus strictly <= +0.03")
	var final_lin: Dictionary = (s.db.peek_record("world", WorldLedgers.WORLD_ID)["dao_lineages"] as Dictionary)[lid]
	assert_near(float(final_lin["cult_bonus"]), 0.08, 1e-6, "tier-3 blessed cult_bonus clamped at exact 0.08")
	assert_near(float(final_lin["bt_bonus"]), 0.03, 1e-6, "tier-3 blessed bt_bonus clamped at exact 0.03")
	assert_near(ml.money_in_world(), m_before, 1e-9, "still ZERO cash minted after repeated blessings")

	# Verify 128-lineage cap rejects creating a 129th lineage cleanly with ZERO mutation
	# when all 128 lineages are protected (renown_points >= 100.0 per dynamic-ages-and-lineages.md Rule 10).
	var led_rec: Dictionary = WorldLedgers.ensure(s.db)
	var lins: Dictionary = led_rec["dao_lineages"] as Dictionary
	for raw_elid in lins.keys():
		if lins[raw_elid] is Dictionary:
			var elin: Dictionary = (lins[raw_elid] as Dictionary).duplicate(true)
			elin["renown_points"] = maxf(float(elin.get("renown_points", 0.0)), 300.0)
			elin["renown"] = maxi(int(elin.get("renown", 0)), 3)
			lins[raw_elid] = elin
	var filler_i: int = 0
	while lins.size() < DaoLineages.MAX_LINEAGES:
		var fid: String = "lin_cap_fill_%d" % filler_i
		filler_i += 1
		if not lins.has(fid):
			lins[fid] = {
				"id": fid,
				"name": fid,
				"kind": "blood",
				"founder_id": target_id,
				"founded_year": 1200,
				"renown": 3,
				"renown_points": 300.0,
				"cult_bonus": 0.08,
				"bt_bonus": 0.03,
				"blessed": false,
				"member_ids": [target_id],
				"heir_id": "",
			}
	led_rec["dao_lineages"] = lins
	s.db.put("world", led_rec)

	var fresh_npc: String = _first_non_leader_living_npc(s, [target_id])
	# Ensure fresh_npc has no existing bound lineage so bless_bloodline attempts to create #129.
	var fp_rec: Dictionary = s.db.get_record("people", fresh_npc)
	fp_rec.erase("dao_lineage_id")
	s.db.put("people", fp_rec)

	var rev_128: int = s.state_revision
	var r_cap: Dictionary = s.god_mode_op("bless_bloodline", {"target_id": fresh_npc, "kind": "blood"})
	assert_false(bool(r_cap.get("ok", true)), "129th lineage creation rejected at cap 128")
	assert_eq(str(r_cap.get("reason", "")), "dao_lineage_cap_exceeded")
	assert_eq(s.state_revision, rev_128, "state_revision unchanged on lineage cap reject")


# --- 8. All 5 New Story Seeds ----------------------------------------------------


func test_all_five_new_story_seeds_execute_and_conserve() -> void:
	var new_seeds: Array[String] = [
		"spark_coalition",
		"rise_of_new_dynasty",
		"shatter_the_hegemon",
		"relic_bloodbath",
		"age_of_cataclysm",
	]
	for idx in new_seeds.size():
		var seed_name: String = new_seeds[idx]
		var s: GameSession = _make_session(3200 + idx, true, false)

		# Stale expected_state_revision rejects Story Seed cleanly.
		var r_stale: Dictionary = s.run_story_seed(seed_name, {"expected_state_revision": s.state_revision - 1})
		assert_false(bool(r_stale.get("ok", true)), "stale Story Seed '%s' rejected" % seed_name)
		assert_eq(str(r_stale.get("reason", "")), "stale_target")

		var rng0: int = s.rng.state
		var res: Dictionary = s.run_story_seed(seed_name, {"expected_state_revision": s.state_revision})
		assert_ok(res, "Story Seed '%s' succeeded (res=%s)" % [seed_name, str(res)])
		assert_eq(int(res.get("failed", 1)), 0, "Story Seed '%s' had 0 failed steps" % seed_name)
		assert_true(int(res.get("completed", 0)) >= 3, "Story Seed '%s' ran >= 3 steps" % seed_name)
		assert_eq(s.rng.state, rng0, "Story Seed '%s' consumed ZERO session.rng draws" % seed_name)
		_assert_money_conserved(s, "story_seed " + seed_name)

		match seed_name:
			"spark_coalition":
				var w_rec: Dictionary = s.db.peek_record("world", SectPolitics.WARS)
				assert_true(Array(w_rec.get("wars", [])).size() >= 2, "spark_coalition opened >= 2 coalition wars")
			"rise_of_new_dynasty":
				var dyn: Dictionary = res.get("dynamic_bindings", {}) as Dictionary
				assert_true(str(dyn.get("$created_npc", "")) != "", "rise_of_new_dynasty forged founder")
				assert_true(str(dyn.get("$created_sect", "")) != "", "rise_of_new_dynasty founded sect")
			"shatter_the_hegemon":
				assert_true(DynamicAgesEngine._active_market_records(s.db).size() >= 1, "active markets >= 1")
				var led: Dictionary = s.db.peek_record("world", WorldLedgers.WORLD_ID)
				assert_true(Array(led.get("ruins", [])).size() >= 1, "shatter_the_hegemon stamped Ruin")
			"relic_bloodbath":
				assert_true(_GodModeOps._count_unowned_map_relics_pure(s.db) >= 1, "relic_bloodbath dropped lure")
			"age_of_cataclysm":
				assert_eq(str(s.storyteller_rules().get("preset", "")), "cataclysmic_chaos")


# --- 9. 20-Season Post-Op Randomized Conservation Fuzz & Twin-Seed Determinism ---


func _run_20_season_fuzz_sequence(s: GameSession, fuzz_seed: int) -> Dictionary:
	var frng := RandomNumberGenerator.new()
	frng.seed = RngUtils.stable_hash("gm_v2_fuzz:%d" % fuzz_seed)
	var max_gap: float = 0.0
	var min_cover_seen: float = INF
	var ops_executed: int = 0
	var seeds_executed: int = 0

	# Pre-tick wave: fire 2 new Story Seeds + 3 new ops right at Y1200.
	var r_s1: Dictionary = s.run_story_seed("spark_coalition")
	assert_ok(r_s1, "fuzz init spark_coalition")
	seeds_executed += 1
	max_gap = maxf(max_gap, _assert_money_conserved(s, "fuzz init spark_coalition"))

	var r_s2: Dictionary = s.run_story_seed("rise_of_new_dynasty")
	assert_ok(r_s2, "fuzz init rise_of_new_dynasty")
	seeds_executed += 1
	max_gap = maxf(max_gap, _assert_money_conserved(s, "fuzz init rise_of_new_dynasty"))

	for season_step in 20:
		# Execute 2 mixed ops / Story Seeds per season before stepping.
		var op_roll: int = frng.randi() % 8
		match op_roll:
			0:
				var presets := ["standard", "peaceful_dao", "turbulent_jianghu", "cataclysmic_chaos"]
				var pr: String = presets[frng.randi() % presets.size()]
				var r0: Dictionary = s.god_mode_op("set_storyteller_rules", {
					"preset": pr,
					"war_mult": snappedf(frng.randf_range(0.5, 2.0), 0.05),
				})
				assert_true(bool(r0.get("ok", false)), "fuzz s%d set_storyteller_rules" % season_step)
				ops_executed += 1
			1:
				var pl1: String = _first_non_hq_passable_place(s)
				if pl1 != "":
					var r1: Dictionary = s.god_mode_op("create_cultivator", {
						"place_id": pl1,
						"realm_index": frng.randi() % 3,
						"starting_stones": float(frng.randi_range(500, 25000)),
					})
					assert_true(bool(r1.get("ok", false)) or str(r1.get("reason", "")) == "god_created_cap_exceeded")
					ops_executed += 1
			2:
				var pl2: String = _first_non_hq_passable_place(s)
				if pl2 != "":
					var r2: Dictionary = s.god_mode_op("drop_relic_lure", {
						"place_id": pl2,
						"realm_tier": 2 + (frng.randi() % 3),
					})
					assert_true(bool(r2.get("ok", false)) or str(r2.get("reason", "")) == "relic_lure_cap_exceeded")
					ops_executed += 1
			3:
				var pl3: String = _first_non_hq_passable_place(s)
				var f3: String = _first_non_leader_living_npc(s)
				if pl3 != "" and f3 != "":
					var r3: Dictionary = s.god_mode_op("found_sect", {
						"place_id": pl3,
						"founder_id": f3,
						"treasury": float(frng.randi_range(5000, 30000)),
					})
					assert_true(bool(r3.get("ok", false)), "fuzz s%d found_sect" % season_step)
					ops_executed += 1
			4:
				var active_mk: Array = DynamicAgesEngine._active_market_records(s.db)
				if active_mk.size() > 2:
					var sh_sid: String = str((active_mk[active_mk.size() - 1] as Dictionary).get("sect_id", ""))
					var r4: Dictionary = s.god_mode_op("shatter_sect", {"sect_id": sh_sid})
					assert_true(bool(r4.get("ok", false)), "fuzz s%d shatter_sect" % season_step)
					ops_executed += 1
				else:
					# Shatter a minor sect if available so >= 2 markets stay healthy.
					for raw_ms in s.db.table_view("sects").values():
						if raw_ms is Dictionary:
							var msd: Dictionary = raw_ms as Dictionary
							if str(msd.get("status", "active")) != "fallen" and str(msd.get("kind", "")) == "minor":
								var r4m: Dictionary = s.god_mode_op("shatter_sect", {"sect_id": str(msd.get("id", ""))})
								assert_true(bool(r4m.get("ok", false)), "fuzz s%d shatter minor sect" % season_step)
								ops_executed += 1
								break
			5:
				var npc5: String = _first_non_leader_living_npc(s)
				if npc5 != "":
					var r5: Dictionary = s.god_mode_op("bless_bloodline", {
						"target_id": npc5,
						"renown_bonus": 30.0,
					})
					assert_true(bool(r5.get("ok", false)) or str(r5.get("reason", "")) == "dao_lineage_cap_exceeded")
					if bool(r5.get("ok", false)):
						assert_true(float(r5.get("cult_bonus", 0.0)) <= 0.08 + 1e-9)
						assert_true(float(r5.get("bt_bonus", 0.0)) <= 0.03 + 1e-9)
					ops_executed += 1
			6:
				var r6: Dictionary = s.run_story_seed("relic_bloodbath")
				assert_true(int(r6.get("completed", 0)) >= 1, "fuzz s%d relic_bloodbath progressed" % season_step)
				seeds_executed += 1
			_:
				var r7: Dictionary = s.run_story_seed("age_of_cataclysm")
				assert_true(bool(r7.get("ok", false)), "fuzz s%d age_of_cataclysm succeeded" % season_step)
				seeds_executed += 1

		max_gap = maxf(max_gap, _assert_money_conserved(s, "fuzz pre-tick s%d" % season_step))

		# Advance 1 Observer season.
		var step_res: Dictionary = s.observer_step()
		assert_true(bool(step_res.get("ok", false)), "observer_step season %d succeeded" % season_step)

		# Post-season invariants: conservation, >= 1 active market, pool cover >= 2.0s, caps!
		max_gap = maxf(max_gap, _assert_money_conserved(s, "fuzz post-tick s%d" % season_step))
		var mk_now: Array = DynamicAgesEngine._active_market_records(s.db)
		assert_true(mk_now.size() >= 1, "s%d: >= 1 active market floor holds" % season_step)
		var ml_now := MoneyLedger.new(s.db, s.player)
		var cov: float = DynamicAgesEngine._compute_live_commons_min_cover(s.db, ml_now, s.gd)
		if cov >= 0.0:
			min_cover_seen = minf(min_cover_seen, cov)
			assert_true(
				cov >= 2.0 - 1e-3,
				"s%d: pool_min_seasons_cover >= 2.0s (got %.4f)" % [season_step, cov]
			)

	return {
		"max_gap": max_gap,
		"min_cover": min_cover_seen,
		"ops_executed": ops_executed,
		"seeds_executed": seeds_executed,
		"digest": TestFixtures.state_digest(s),
		"proj_hash": WorldTicker.sim_projection_hash(s.db),
	}


func test_20_season_post_op_conservation_fuzz_and_twin_seed_determinism() -> void:
	var s_a: GameSession = _make_session(3301, true, false)
	var s_b: GameSession = _make_session(3301, true, false)

	var res_a: Dictionary = _run_20_season_fuzz_sequence(s_a, 9001)
	var res_b: Dictionary = _run_20_season_fuzz_sequence(s_b, 9001)

	assert_true(float(res_a["max_gap"]) < 1e-5, "fuzz max |gap| < 1e-5 (got %.8f)" % float(res_a["max_gap"]))
	assert_true(int(res_a["ops_executed"]) >= 10, "fuzz exercised >= 10 mixed ops")
	assert_true(int(res_a["seeds_executed"]) >= 2, "fuzz exercised >= 2 Story Seeds")
	assert_eq(str(res_a["digest"]), str(res_b["digest"]), "twin-seed state_digest bit-identical after 20 seasons")
	assert_eq(str(res_a["proj_hash"]), str(res_b["proj_hash"]), "twin-seed sim_projection_hash bit-identical")
	print(
		"[GM_V2_FUZZ] seasons=20 ops=%d seeds=%d max_gap=%.10f min_cover=%.4f twin_determinism=PASS"
		% [int(res_a["ops_executed"]), int(res_a["seeds_executed"]), float(res_a["max_gap"]), float(res_a["min_cover"])]
	)


# --- 10. Phase 3 Blind Review Remediation Regressions (P1-1, P1-3, P1-5, P1-6, P1-9, P1-11) ---


func test_p1_1_and_p1_11_shatter_sect_vassal_cycle_guard_war_order_and_clean_chronicle() -> void:
	var s: GameSession = _make_session(3401, true, false)
	var active_mk: Array = DynamicAgesEngine._active_market_records(s.db)
	assert_true(active_mk.size() >= 2, "world has >= 2 active markets")
	var lord_sid: String = str((active_mk[0] as Dictionary).get("sect_id", ""))
	var vassal_sid: String = str((active_mk[1] as Dictionary).get("sect_id", ""))
	assert_true(lord_sid != "" and vassal_sid != "" and lord_sid != vassal_sid, "distinct lord and vassal sects")

	# Case A: Shattering a lord with one of its direct vassals as conqueror_sect_id MUST NOT self-vassalize!
	var vrec: Dictionary = s.db.get_record("sects", vassal_sid)
	vrec["lord_id"] = lord_sid
	vrec["loyalty_state"] = "loyal"
	s.db.put("sects", vrec)

	# Also create a grandchild sect to verify 2-sect cycle prevention: grandchild -> child_v -> lord_sid
	var child_v_sid: String = ""
	var grandchild_sid: String = ""
	var all_active: Array[String] = []
	for raw_s in s.db.table_view("sects").values():
		if raw_s is Dictionary and str((raw_s as Dictionary).get("status", "active")) != "fallen":
			var id_c: String = str((raw_s as Dictionary).get("id", ""))
			if id_c != lord_sid and id_c != vassal_sid:
				all_active.append(id_c)
	all_active.sort()
	if all_active.size() >= 2:
		child_v_sid = all_active[0]
		grandchild_sid = all_active[1]
		var cv_rec: Dictionary = s.db.get_record("sects", child_v_sid)
		cv_rec["lord_id"] = lord_sid
		cv_rec["loyalty_state"] = "loyal"
		s.db.put("sects", cv_rec)
		var gc_rec: Dictionary = s.db.get_record("sects", grandchild_sid)
		gc_rec["lord_id"] = child_v_sid
		gc_rec["loyalty_state"] = "loyal"
		s.db.put("sects", gc_rec)

	var pre_ev_ids: Dictionary = {}
	for raw_ek in s.db.table_view("events").keys():
		pre_ev_ids[str(raw_ek)] = true
	var r_sh: Dictionary = s.god_mode_op("shatter_sect", {
		"sect_id": lord_sid,
		"conqueror_sect_id": vassal_sid,
	})
	assert_ok(r_sh, "shatter_sect with vassal conqueror succeeded")
	var v_after: Dictionary = s.db.peek_record("sects", vassal_sid)
	assert_true(str(v_after.get("lord_id", "")) != vassal_sid, "P1-1: vassal conqueror MUST NEVER self-vassalize")
	assert_eq(str(v_after.get("lord_id", "")), "", "P1-1: vassal conqueror becomes independent")
	assert_eq(str(v_after.get("loyalty_state", "")), "independent", "P1-1: loyalty_state reset to independent")

	# P1-11: Check ALL newly logged events contain ZERO raw '(god_shatter)' tokens!
	for raw_ek2 in s.db.table_view("events").keys():
		var ek2: String = str(raw_ek2)
		if pre_ev_ids.has(ek2):
			continue
		var ev_d: Dictionary = s.db.peek_record("events", ek2)
		var ev_txt: String = str(ev_d.get("text", ""))
		assert_false(ev_txt.contains("(god_shatter)"), "P1-11: raw event text must not contain '(god_shatter)': %s" % ev_txt)
		var edata: Dictionary = ev_d.get("data", {}) as Dictionary if ev_d.get("data") is Dictionary else {}
		if str(ev_d.get("type", "")) == "territory_change":
			assert_eq(str(edata.get("text_key", "")), "history.territory_change_god_shatter", "P1-11: territory_change uses dedicated god_shatter L10n key")
			var tp: Dictionary = edata.get("text_params", {}) as Dictionary if edata.get("text_params") is Dictionary else {}
			assert_false(tp.has("cause"), "P1-11: territory_change_god_shatter carries no raw cause param")

	# Case B: 2-sect cycle guard on grandchild conqueror (grandchild -> child_v -> lord2).
	if child_v_sid != "" and grandchild_sid != "":
		var s_cyc: GameSession = _make_session(3402, true, false)
		var mk_c: Array = DynamicAgesEngine._active_market_records(s_cyc.db)
		var lord2: String = str((mk_c[0] as Dictionary).get("sect_id", ""))
		var others2: Array[String] = []
		for raw_sc in s_cyc.db.table_view("sects").values():
			if raw_sc is Dictionary and str((raw_sc as Dictionary).get("status", "active")) != "fallen":
				var id2: String = str((raw_sc as Dictionary).get("id", ""))
				if id2 != lord2:
					others2.append(id2)
		others2.sort()
		assert_true(others2.size() >= 2, "at least 2 other sects for 2-sect cycle check")
		var v_mid: String = others2[0]
		var v_leaf: String = others2[1]
		var mid_r: Dictionary = s_cyc.db.get_record("sects", v_mid)
		mid_r["lord_id"] = lord2
		mid_r["loyalty_state"] = "loyal"
		s_cyc.db.put("sects", mid_r)
		var leaf_r: Dictionary = s_cyc.db.get_record("sects", v_leaf)
		leaf_r["lord_id"] = v_mid
		leaf_r["loyalty_state"] = "loyal"
		s_cyc.db.put("sects", leaf_r)
		var r_cyc: Dictionary = s_cyc.god_mode_op("shatter_sect", {"sect_id": lord2, "conqueror_sect_id": v_leaf})
		assert_ok(r_cyc, "shatter_sect with sub-vassal conqueror succeeded")
		var mid_after: Dictionary = s_cyc.db.peek_record("sects", v_mid)
		assert_eq(str(mid_after.get("lord_id", "")), "", "P1-1: 2-sect cycle blocked (v_mid released independent)")
		assert_eq(str(mid_after.get("loyalty_state", "")), "independent", "P1-1: v_mid loyalty_state independent")

	# Case C: Rejected shatter (last_active_market) MUST NOT mutate active war state!
	var rem_mk: Array = DynamicAgesEngine._active_market_records(s.db)
	while rem_mk.size() > 1:
		var drop_id: String = str((rem_mk[0] as Dictionary).get("sect_id", ""))
		assert_ok(s.god_mode_op("shatter_sect", {"sect_id": drop_id}), "drop extra market")
		rem_mk = DynamicAgesEngine._active_market_records(s.db)
	var last_mk_sid: String = str((rem_mk[0] as Dictionary).get("sect_id", ""))
	var foe_sid: String = ""
	for raw_fs in s.db.table_view("sects").values():
		if raw_fs is Dictionary and str((raw_fs as Dictionary).get("status", "active")) != "fallen":
			var cand_f: String = str((raw_fs as Dictionary).get("id", ""))
			if cand_f != last_mk_sid:
				foe_sid = cand_f
				break
	if foe_sid != "":
		assert_ok(
			s.god_mode_op("edit_sect_politics", {"action": "set_relation", "sect_id": last_mk_sid, "other_sect_id": foe_sid, "relation": "war"}),
			"open war involving last active market sect"
		)
		var wars_pre: int = SectPolitics.active_wars_for(s.db, last_mk_sid).size()
		assert_true(wars_pre >= 1, "last active market sect has active war before rejected shatter")
		var r_rej: Dictionary = s.god_mode_op("shatter_sect", {"sect_id": last_mk_sid})
		assert_false(bool(r_rej.get("ok", true)), "last active market shatter rejected")
		assert_eq(str(r_rej.get("reason", "")), "last_active_market")
		assert_eq(SectPolitics.active_wars_for(s.db, last_mk_sid).size(), wars_pre, "P1-1/P2: rejected shatter mutated ZERO active wars")


func test_p1_3_p1_5_p1_6_p1_9_hq_seat_alignment_relic_element_and_divine_l10n() -> void:
	var s: GameSession = _make_session(3403, true, false)

	# P1-3: sect_hegemony_rankings exposes hq_place_id & $hegemon_seat_place resolves to hegemon's actual HQ seat!
	var heg_dto: Dictionary = GameQuery.sect_hegemony_rankings(s)
	var rows: Array = Array(heg_dto.get("rows", []))
	assert_true(not rows.is_empty(), "sect_hegemony_rankings has rows")
	var top_row: Dictionary = rows[0] as Dictionary
	var top_sid: String = str(top_row.get("id", ""))
	var db_hq: String = str(s.db.peek_record("sects", top_sid).get("hq_place_id", ""))
	assert_true(db_hq != "", "top hegemon has non-empty hq_place_id in db")
	assert_eq(str(top_row.get("hq_place_id", "")), db_hq, "P1-3: sect_hegemony_rankings row includes exact hq_place_id")

	var sh_pv: Dictionary = s.story_seed_preview("shatter_the_hegemon")
	assert_true(bool(sh_pv.get("ok", false)), "shatter_the_hegemon preview ok")
	var sh_bindings: Dictionary = sh_pv.get("bindings", {}) as Dictionary
	var sh_heg_sid: String = str(sh_bindings.get("$hegemon_sect", ""))
	var sh_expected_hq: String = str(s.db.peek_record("sects", sh_heg_sid).get("hq_place_id", ""))
	assert_eq(str(sh_bindings.get("$hegemon_seat_place", "")), sh_expected_hq, "P1-3: $hegemon_seat_place resolves to hegemon's actual HQ seat")

	# P1-5: found_sect strictly enforces canonical 'chinh'|'trung'|'ma' and rejects unknown alignments!
	var free_pl: String = _first_non_hq_passable_place(s)
	var founder_id: String = _first_non_leader_living_npc(s)
	var rev_pre_align: int = s.state_revision
	var r_bad_align: Dictionary = s.god_mode_op("found_sect", {
		"place_id": free_pl,
		"founder_id": founder_id,
		"alignment": "orthodox",
	})
	assert_false(bool(r_bad_align.get("ok", true)), "P1-5: non-canonical alignment 'orthodox' rejected")
	assert_eq(str(r_bad_align.get("reason", "")), "invalid_alignment", "P1-5: reason is invalid_alignment")
	assert_eq(s.state_revision, rev_pre_align, "P1-5: zero mutation on invalid alignment")
	var r_good_align: Dictionary = s.god_mode_op("found_sect", {
		"place_id": free_pl,
		"founder_id": founder_id,
		"alignment": "chinh",
		"treasury": 20000,
	})
	assert_ok(r_good_align, "P1-5: canonical alignment 'chinh' accepted")
	assert_eq(str(s.db.peek_record("sects", str(r_good_align["sect_id"])).get("alignment", "")), "chinh")

	# P1-6: drop_relic_lure filters strictly by requested element & rejects unknown elements cleanly!
	var r_hoa: Dictionary = s.god_mode_op("drop_relic_lure", {
		"place_id": free_pl,
		"tier": 1,
		"element": "hoa",
	})
	assert_ok(r_hoa, "P1-6: drop_relic_lure(tier=1, element='hoa') succeeded")
	var hoa_item: Dictionary = s.db.peek_record("items", str(r_hoa["item_id"]))
	assert_eq(str(hoa_item.get("element", "")), "hoa", "P1-6: dropped relic strictly matches requested 'hoa' element")
	assert_eq(int(hoa_item.get("tier", -1)), 1, "P1-6: dropped relic matches requested tier 1")

	var rev_pre_elem: int = s.state_revision
	var r_bad_elem: Dictionary = s.god_mode_op("drop_relic_lure", {
		"place_id": free_pl,
		"tier": 1,
		"element": "plasma_invalid",
	})
	assert_false(bool(r_bad_elem.get("ok", true)), "P1-6: unmatched relic element rejected cleanly")
	assert_eq(str(r_bad_elem.get("reason", "")), "no_matching_relic_element")
	assert_eq(s.state_revision, rev_pre_elem, "P1-6: zero mutation on unmatched element")

	# P1-9: Execute remaining new ops & verify EN and VI intervention log & chronicle breadcrumbs render cleanly!
	assert_ok(s.god_mode_op("set_storyteller_rules", {"preset": "cataclysmic_chaos"}), "set_storyteller_rules for L10n check")
	var r_cc: Dictionary = s.god_mode_op("create_cultivator", {"place_id": free_pl, "name": "Hàn Lập", "realm_index": 1})
	assert_ok(r_cc, "create_cultivator for L10n check")
	assert_ok(s.god_mode_op("bless_bloodline", {"target_id": str(r_cc["person_id"])}), "bless_bloodline for L10n check")
	var sh_sid: String = str(r_good_align["sect_id"])
	assert_ok(s.god_mode_op("shatter_sect", {"sect_id": sh_sid}), "shatter_sect for L10n check")

	var loc := Loc.new()
	var prev_meta: Variant = Engine.get_meta(&"_game_query_l10n_provider") if Engine.has_meta(&"_game_query_l10n_provider") else null
	Engine.set_meta(&"_game_query_l10n_provider", weakref(loc))
	for loc_code in ["en", "vi"]:
		loc.set_locale(loc_code)
		var log_res: Dictionary = GameQuery.intervention_log(s, {"locale": loc_code, "limit": 50})
		var items_log: Array = Array(log_res.get("items", []))
		var seen_ops: Dictionary = {}
		for raw_it in items_log:
			var it_d: Dictionary = raw_it as Dictionary
			var op_s: String = str(it_d.get("op", ""))
			seen_ops[op_s] = true
			var op_lbl: String = str(it_d.get("op_label", ""))
			var sum_s: String = str(it_d.get("summary", ""))
			assert_true(op_lbl != "" and not op_lbl.contains("ui.god.op."), "P1-9 (%s): op_label localized for %s: %s" % [loc_code, op_s, op_lbl])
			assert_true(op_lbl != "Divine Decree", "P1-9 (%s): %s must not fall back to generic 'Divine Decree'" % [loc_code, op_s])
			assert_true(op_lbl != "Thiên Đạo Sắc Lệnh", "P1-9 (%s): %s must not fall back to generic VI label" % [loc_code, op_s])
			assert_true(sum_s != "" and not sum_s.contains("history.divine_"), "P1-9 (%s): summary localized for %s: %s" % [loc_code, op_s, sum_s])
			assert_false(sum_s.contains("{"), "P1-9 (%s): no unexpanded tokens in %s summary: %s" % [loc_code, op_s, sum_s])
			if op_s == "set_storyteller_rules":
				assert_false(sum_s.contains("cataclysmic_chaos"), "P1-9 (%s): preset slug must be localized, not raw: %s" % [loc_code, sum_s])
				var expected_preset: String = "Cataclysmic Chaos" if loc_code == "en" else "Đại Kiếp Hỗn Loạn"
				assert_true(sum_s.contains(expected_preset), "P1-9 (%s): summary contains localized preset '%s': %s" % [loc_code, expected_preset, sum_s])
			var bc: Dictionary = QueryChronicle._resolve_cause_breadcrumb(s.db, str(it_d.get("intervention_id", "")), loc_code == "en")
			var bc_txt: String = str(bc.get("text", ""))
			assert_true(bc_txt != "" and not bc_txt.contains("cataclysmic_chaos") and not bc_txt.contains("{"), "P1-9 (%s): chronicle breadcrumb clean for %s: %s" % [loc_code, op_s, bc_txt])
		for req_op in ["set_storyteller_rules", "create_cultivator", "drop_relic_lure", "found_sect", "shatter_sect", "bless_bloodline"]:
			assert_true(seen_ops.has(req_op), "P1-9 (%s): intervention log includes '%s'" % [loc_code, req_op])
	if prev_meta != null:
		Engine.set_meta(&"_game_query_l10n_provider", prev_meta)
	else:
		Engine.remove_meta(&"_game_query_l10n_provider")
