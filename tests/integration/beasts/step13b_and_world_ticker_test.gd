extends DaoTestSuite
## Integration tests for M1 Spirit Beasts Story 004 (m1-sb-004):
## Step 13b Player Companion Tick, Legacy `_yearly()` Removal, Off-Continent & Same-Turn Flag Guards,
## Rising-Edge `closed_door` Auto-Stops & Companion Action Guards, `WorldBuilder._step_beasts()` (21
## Authored Beasts), `WorldTicker` Pre-L67 Skip + S2 Death Hooks + S6 Conserved `BeastKeeper.npc_season()`,
## and S6 Performance Budget at >= 5,000 Cultivators.
## Spec: design/gdd/spirit-beasts.md (Rules 2, 5, 6; Formulas F3-F4; Appendix A.2;
## AC-SB-03, AC-SB-09, AC-SB-14a, AC-SB-14c, AC-SB-23).

static var _small_gd: GameData
static var _small_world_dump: Dictionary = {}
static var _small_world_year: int = 0
static var _small_world_rng_state: int = 0


static func _gd_small() -> GameData:
	if _small_gd != null:
		return _small_gd
	var base := GameData.load_from("res://assets/data")
	var files_copy: Dictionary = base.registry.files().duplicate()
	var wg: Dictionary = base.file("world_generation").duplicate(true)
	var cast: int = 0
	for n in Dictionary(base.file("world_history").get("living_cast_by_realm", {})).values():
		cast += int(n)
	wg["people"]["world_cultivators"] = cast + 25
	wg["people"]["world_cultivators_min"] = 0
	files_copy["world_generation"] = wg
	var rk: Dictionary = base.file("combat_rankings").duplicate(true)
	rk["enabled"] = false
	files_copy["combat_rankings"] = rk
	var gd := GameData.new()
	gd.setup(DataRegistry.from_files(files_copy))
	gd.freeze()
	_small_gd = gd
	return gd


func _make_session(seed_v: int = 4041, off_continent: bool = false) -> GameSession:
	var gd: GameData = _gd_small()
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	s.ratings_background = false
	if off_continent:
		s.db = WorldDB.new()
		s.year = 1200
		s.season = 0
		s.seed_value = seed_v
		s.rng.seed = seed_v
		s.db.put("places", {"id": "l1", "name": "Thanh Phong Trấn", "type": "tran", "density": 1.0, "danger": 1, "links": []})
		s._wire()
		var p := TestFixtures.character({"hoa": 50.0}, 50, 1, 0)
		p.name = "Lâm Ngự"
		p.is_player = true
		p.location_id = "l1"
		p.home_id = "l1"
		p.linh_thach = 500
		p.id = s.db.add("people", p.to_dict())
		s.player = p
		s.sync_player()
	else:
		if _small_world_dump.is_empty():
			var wr := rng(4041)
			var wb := WorldBuilder.new(gd, TestFixtures.tree())
			var wdb: WorldDB = wb.generate(wr, "4041")
			_small_world_dump = wdb.to_dict()
			_small_world_year = wb.current_year
			_small_world_rng_state = wr.state
		s.db = WorldDB.from_dict(_small_world_dump, true)
		s.year = _small_world_year
		s.season = 0
		s.seed_value = seed_v
		s.rng.seed = seed_v
		s._wire()
		var first_place: Dictionary = s.db.all("places")[0]
		var p := TestFixtures.character({"hoa": 50.0}, 50, 1, 0)
		p.name = "Lâm Ngự"
		p.is_player = true
		p.birth_mode = "thien_dinh"
		p.thien_phu["than_hon"] = 80
		p.location_id = str(first_place.id)
		p.home_id = str(first_place.id)
		p.linh_thach = 500
		p.id = s.db.add("people", p.to_dict())
		s.player = p
		s.sync_player()
	s.pending_event = {}
	s.pending_mercy = {}
	s._notices.clear()
	return s


func _add_owned_beast(
	s: GameSession,
	bname: String,
	realm_idx: int,
	stage: int = 0,
	tu_vi: float = 0.0,
	loyalty: int = 80,
	age: float = 20.0,
	is_natal: bool = false,
	extra: Dictionary = {}
) -> String:
	var rec := {
		"name": bname,
		"alive": true,
		"is_player": false,
		"is_beast": true,
		"archetype": "yeu_thu",
		"sect_id": "",
		"traits": [],
		"attitude": 0,
		"owner_id": s.player.id,
		"location_id": s.player.location_id,
		"realm_index": realm_idx,
		"stage": stage,
		"level": Ladder.stage_first_level(s.gd, realm_idx, stage),
		"tu_vi": tu_vi,
		"loyalty": loyalty,
		"age": age,
		"is_natal": is_natal,
		"bond_years": 0.0,
		"injured_seasons": 0,
		"injured_this_season": false,
		"hatched_this_season": false,
		"advance_insight_pp": 0.0,
		"active_in_combat": true,
		"family_id": "crane_raptor",
		"tags": ["crane", "bird", "companion"],
		"combat": {"strikes": "phong", "power_share": 0.35},
		"linh_can": {"elements": {}, "variants": {"phong": 55.0}},
		"root": {"elements": {}, "variants": {"phong": 55.0}},
		"thien_phu": {"khi_van": 50},
	}
	for k in extra.keys():
		rec[k] = extra[k]
	var bid: String = s.db.add("people", rec)
	s.player.beasts.append(bid)
	s.sync_player()
	return bid


func _add_colony(s: GameSession, cid: String, species_id: String, tier: int, count: int, mode: String, extra: Dictionary = {}) -> Dictionary:
	var col := {
		"id": cid,
		"species_id": species_id,
		"tier": tier,
		"count": count,
		"mode": mode,
		"deploy_count": count,
		"breed_target": 0,
		"diet_credit": 0.0,
		"stone_substitute": false,
		"sovereign": false,
		"evolve_insight_pp": 0.0,
		"dormant_seasons": 0,
		"prepaid_feed_lt": 0,
		"hatched_this_season": false,
		"evolved_this_season": false,
		"heirloom_locked": false,
	}
	for k in extra.keys():
		col[k] = extra[k]
	s.player.insect_colonies.append(col)
	s.sync_player()
	return col


# --- AC-1: Step 13b Ordering, `_yearly()` Removal, Priority, Off-Continent & Same-Turn Flags ---

func test_ac1_step13b_spring_rollover_billing_promotion_aging_and_notices() -> void:
	var s: GameSession = _make_session(4041, false)
	s.player.realm_index = 0
	s.player.linh_thach = 100
	s.player.linh_can.elements = {"hoa": 50.0}
	s.player.linh_can.variants = {}
	s.player.skills.clear()
	s.player.npc_traits.clear()
	s.season = 3   # Next _pass_season triggers Spring rollover (year += 1, season = 0, _yearly() runs)

	var bid: String = _add_owned_beast(s, "Thanh Hạc", 0, 0, 95.0, 80, 20.0, false)
	var start_lt: int = s.player.linh_thach
	s._notices.clear()

	var out: Dictionary = s._pass_season("")
	assert_eq(s.season, 0, "rolled over into Spring")
	assert_eq(s.player.linh_thach, start_lt - 2, "Spring rollover bills QR beast 2 LT strictly once (legacy _yearly() feed removed)")

	var brec: Dictionary = s.db.get_record("people", bid)
	assert_eq(int(brec.stage), 1, "stage promoted 0 -> 1 on 95 + 10 = 105 tu_vi")
	assert_near(float(brec.tu_vi), 5.0, 1e-4, "tu_vi carries over 5.0 after stage promotion")
	assert_eq(int(brec.loyalty), 82, "fed loyalty rose 80 -> 82")
	assert_near(float(brec.age), 20.25, 1e-6, "aged strictly +0.25 yr (WorldTicker skipped player beast pre-L67)")

	# Formula H conservation check: |gap| < 1e-6 and craft_fuel booked.
	var ledger := MoneyLedger.new(s.db, s.player)
	var chk: Dictionary = ledger.season_check()
	assert_near(float(chk.gap), 0.0, 1e-6, "Formula H conservation |gap| < 1e-6 after Step 13b + WorldTicker")
	assert_true(float(ledger.books().burned.get("craft_fuel", 0.0)) >= 2.0, "craft_fuel burn booked in MoneyLedger")

	# Personal notices go to _notices; out.news holds strictly WorldDB event IDs (never raw strings).
	assert_false(s._notices.is_empty(), "stage promotion wrote personal notice to _notices")
	for eid in Array(out.news):
		assert_true(s.db.has_record("events", str(eid)), "out.news entry '%s' is a valid WorldDB event ID" % str(eid))


func test_ac1_priority_order_cross_realm_natal_short_purse_abandonment_and_old_age() -> void:
	var s: GameSession = _make_session(4042, false)
	s.player.realm_index = 1   # FE
	s.player.linh_can.elements = {"hoa": 50.0}
	s.player.linh_can.variants = {}
	s.player.skills.clear()
	s.player.npc_traits.clear()

	# Acquisition order: regular QR beast FIRST, +1 CF Natal beast SECOND, maintain colony THIRD.
	var b_reg: String = _add_owned_beast(s, "Bình Thường", 0, 0, 10.0, 80, 15.0, false)
	var b_nat: String = _add_owned_beast(s, "Bản Mệnh", 2, 0, 0.0, 55, 30.0, true)
	var col: Dictionary = _add_colony(s, "col_prio", "bich_doc", 0, 50, "maintain")
	# Exact purse = 150 LT: enough for +1 CF Natal beast (75 * 2 = 150), leaving 0 for regular beast and colony.
	s.player.linh_thach = 150
	s._notices.clear()

	s._pass_season("")
	var nat_rec: Dictionary = s.db.get_record("people", b_nat)
	var reg_rec: Dictionary = s.db.get_record("people", b_reg)
	assert_eq(s.player.linh_thach, 0, "Natal beast billed 150 LT first")
	assert_eq(int(nat_rec.loyalty), 57, "+1 Natal beast fed loyalty rises 55 -> 57 (no soft-lock)")
	assert_near(float(nat_rec.bond_years), 0.25, 1e-6, "Natal beast bond_years incremented +0.25")
	assert_eq(int(reg_rec.loyalty), 72, "regular beast unfed after Natal took priority (80 -> 72)")
	assert_near(float(reg_rec.tu_vi), 10.0, 1e-4, "unfed regular beast gained 0 tu_vi")
	assert_eq(str(col.mode), "dormant", "colony processed third went unpaid -> dormant")

	# Short purse (1 LT < 2 LT and < 150 LT): deducts 0 stones, drops +1 Natal 55 -> 50 (floored), abandons loyalty-8 regular beast.
	nat_rec["loyalty"] = 55
	reg_rec["loyalty"] = 8
	s.player.linh_thach = 1
	s._pass_season("")
	assert_eq(s.player.linh_thach, 1, "short purse (1 LT) deducts 0 stones (upfront pre-check)")
	assert_eq(int(nat_rec.loyalty), 50, "unfed +1 Natal beast loses 8 + 5 = 13, floored at 50")
	assert_eq(str(reg_rec.get("owner_id", "")), "", "non-Natal beast at loyalty 0 returns to wilds")
	assert_false(s.player.beasts.has(b_reg), "abandoned beast erased from player.beasts")

	# Cap #16 loyalty floor = 30 for non-Natal beast.
	s.player.grant_capability(16)
	var b_cap16: String = _add_owned_beast(s, "Vạn Thú", 0, 0, 0.0, 32, 10.0, false)
	s.player.linh_thach = 0
	s._pass_season("")
	var cap_rec: Dictionary = s.db.get_record("people", b_cap16)
	assert_eq(int(cap_rec.loyalty), 30, "Cap #16 non-Natal beast floored at 30 loyalty")
	assert_eq(str(cap_rec.owner_id), s.player.id, "Cap #16 beast does not abandon at floor 30")

	# Natal beast old-age death in Step 13b triggers Lethal Severance (+15 Heart Demon, -10% tu_vi) & logs milestone event ID in out.news.
	nat_rec["age"] = BeastKeeper.beast_lifespan_for(s.gd, 2) - 0.25
	s.player.linh_thach = 500
	s.player.tam_ma = 0.0
	s.player.tu_vi = 100.0
	var out_death: Dictionary = s._pass_season("")
	assert_false(bool(nat_rec.alive), "Natal beast died of old age at beast_lifespan[2]")
	assert_false(s.player.beasts.has(b_nat), "dead Natal beast removed from player.beasts")
	assert_near(s.player.tam_ma, 15.0, 0.5, "Natal old-age death applied +15 Heart Demon Lethal Severance")
	assert_near(s.player.tu_vi, 90.0, 1e-4, "Natal old-age death reduced current tu_vi bar by 10%")
	var found_natal_milestone: bool = false
	for eid in Array(out_death.news):
		assert_true(s.db.has_record("events", str(eid)), "out.news entry is valid event ID")
		if str(s.db.get_record("events", str(eid)).get("type", "")) == "player_natal_beast_death":
			found_natal_milestone = true
	assert_true(found_natal_milestone, "Natal beast death logged world milestone event ID into out.news")


func test_ac1_off_continent_same_turn_flags_and_feed_cut_edge_cases() -> void:
	# Off-continent direct deduction (db.count(WorldEconomy.TABLE) == 0).
	var s: GameSession = _make_session(4043, true)
	assert_eq(s.db.count(WorldEconomy.TABLE), 0, "off-continent fixture has 0 markets")
	s.player.realm_index = 0
	s.player.linh_thach = 20
	s.player.linh_can.elements = {"hoa": 50.0}
	s.player.linh_can.variants = {}
	var b_std: String = _add_owned_beast(s, "Hạc Thường", 0, 0, 0.0, 80, 10.0, false)
	var b_hatch: String = _add_owned_beast(s, "Ấu Hạc", 0, 0, 0.0, 85, 0.0, false, {"hatched_this_season": true})
	var b_inj: String = _add_owned_beast(s, "Thương Hạc", 0, 0, 0.0, 80, 12.0, false, {"injured_seasons": 2, "injured_this_season": true})
	var col_evo: Dictionary = _add_colony(s, "col_evo", "bich_doc", 0, 50, "breed", {"evolved_this_season": true})

	s._pass_season("")
	# Only b_std (2 LT) and b_inj (2 LT) bill = 4 LT; b_hatch skipped; col_evo skipped (no Hunger Shock!).
	assert_eq(s.player.linh_thach, 16, "off-continent deducted 4 LT directly (b_hatch and col_evo skipped)")
	var h_rec: Dictionary = s.db.get_record("people", b_hatch)
	assert_near(float(h_rec.age), 0.0, 1e-6, "hatched_this_season beast skipped aging")
	assert_false(bool(h_rec.hatched_this_season), "hatched_this_season cleared after Step 13b")
	var i_rec: Dictionary = s.db.get_record("people", b_inj)
	assert_eq(int(i_rec.injured_seasons), 2, "injured_this_season prevented same-turn decrement 2 -> 1")
	assert_false(bool(i_rec.injured_this_season), "injured_this_season cleared after Step 13b")
	assert_eq(str(col_evo.mode), "breed", "evolved_this_season colony skipped upkeep billing (no Hunger Shock)")
	assert_false(bool(col_evo.evolved_this_season), "evolved_this_season cleared after Step 13b")

	# Next fed season: previously injured beast decrements 2 -> 1, hatched beast now ages +0.25 and bills.
	s._pass_season("")
	assert_eq(int(i_rec.injured_seasons), 1, "subsequent fed season decrements injured_seasons 2 -> 1")
	assert_near(float(h_rec.age), 0.25, 1e-6, "subsequent season ages previously hatched beast +0.25")

	# Edge cases: asymptotic feed_cut < 0.45 and QR half-up rounding at feed_cut == 0.30.
	s.player.linh_can.elements["moc"] = 10000.0
	s.db.put("places", {
		"id": s.player.home_id,
		"name": "Linh Thú Động",
		"density": 1.0,
		"qi": {
			"abode": {"owner": s.player.id, "grade": 5, "state": "open", "dormant": []},
			"layer1": {s.player.id: {"beast_pen": {"level": 100, "left": false}}},
		},
	})
	var cut_extreme: float = s.beasts.feed_cut(s.player)
	assert_true(cut_extreme < 0.45, "asymptotic feed_cut stays strictly < 0.45 even at Moc=10000, pen=100 (got %.6f)" % cut_extreme)
	assert_true(s.beasts.beast_feed_season(s.player, s.db.get_record("people", b_std)) >= 1, "beast_feed_season >= 1")

	# Exact feed_cut = 0.30 -> feed_cut_raw = 0.90 (Moc = 360, pen = 0, no craft:beasts) => 2 * 0.70 = 1.4 -> half-up 1 LT.
	s.db.put("places", {"id": s.player.home_id, "name": "Thanh Phong Trấn", "density": 1.0})
	s.player.linh_can.elements["moc"] = 360.0
	s.player.npc_traits.clear()
	assert_near(s.beasts.feed_cut(s.player), 0.30, 1e-6, "Moc=360 yields exact feed_cut=0.30")
	assert_eq(s.beasts.beast_feed_season(s.player, s.db.get_record("people", b_std)), 1, "QR beast at feed_cut=0.30 rounds 2*0.70=1.4 -> 1 LT")


# --- AC-2: Rising-Edge `closed_door` Auto-Stops & Companion Action Guards ---------------------

func test_ac2_rising_edge_closed_door_auto_stops() -> void:
	var s: GameSession = _make_session(4044, false)
	s.player.realm_index = 1
	s.player.linh_thach = 5000
	s.player.linh_can.elements = {"hoa": 50.0}
	s.player.linh_can.variants = {}
	s.player.skills.clear()
	s.player.npc_traits.clear()

	# Already-ready stage-3 beast + already-ready count=110 (>= 100) maintain colony + growing stage-2 beast (tu_vi=85 -> 95 -> 105).
	_add_owned_beast(s, "Đã Đỉnh", 0, 3, 0.0, 90, 20.0, false)
	_add_colony(s, "col_ready", "bich_doc", 0, 110, "maintain")
	var b_grow: String = _add_owned_beast(s, "Sắp Đỉnh", 0, 2, 85.0, 90, 20.0, false)

	var cd_res: Dictionary = s.closed_door(1)   # 4 seasons requested
	assert_true(bool(cd_res.ok), "closed_door succeeded")
	assert_eq(int(cd_res.seasons_done), 2, "season 1 did NOT abort for already-ready companions; season 2 auto-stopped when stage crossed 2 -> 3")
	assert_true(bool(cd_res.auto_stopped), "auto_stopped flag true on rising-edge stage 2 -> 3")
	assert_eq(int(s.db.get_record("people", b_grow).stage), 3, "growing beast reached stage 3")

	# Rising-edge colony breed_target & evolve_min_count auto-stop.
	var s2: GameSession = _make_session(4045, false)
	s2.player.realm_index = 1
	s2.player.linh_thach = 5000
	s2.player.linh_can.elements = {"hoa": 50.0}
	s2.player.linh_can.variants = {}
	s2.player.skills.clear()
	_add_colony(s2, "col_cross", "bich_doc", 0, 95, "breed", {"breed_target": 100, "diet_credit": 200.0})
	var cd2: Dictionary = s2.closed_door(1)
	assert_eq(int(cd2.seasons_done), 1, "rising-edge colony crossing 95 -> 110 (>= 100) auto-stopped seclusion on season 1")
	assert_true(bool(cd2.auto_stopped), "auto_stopped flag true on colony rising edge")
	var stop_kinds: Array = Array(cd2.auto_stops).map(func(x): return str(x.kind))
	assert_true(stop_kinds.has("colony_breed_target"), "recorded colony_breed_target stop")
	assert_true(stop_kinds.has("colony_evolve_ready"), "recorded colony_evolve_ready stop")

	# Entering seclusion with 0 stones and an owned beast auto-stops on the unpaid tick (season 1).
	var s3: GameSession = _make_session(4046, false)
	s3.player.linh_thach = 0
	_add_owned_beast(s3, "Đói Bụng", 0, 0, 0.0, 80, 10.0, false)
	var cd3: Dictionary = s3.closed_door(1)
	assert_eq(int(cd3.seasons_done), 1, "unpaid beast triggers closed_door auto-stop on season 1")
	assert_true(bool(cd3.auto_stopped), "auto_stopped true on unpaid tick")
	assert_eq(str(cd3.auto_stops[0].kind), "beast_unpaid", "stop kind is beast_unpaid")


func test_ac2_blocking_modal_and_low_focus_companion_action_guards() -> void:
	var s: GameSession = _make_session(4047, true)
	var bid: String = _add_owned_beast(s, "Hạc Test", 0, 3, 0.0, 60, 10.0, false, {"injured_seasons": 2})
	var col: Dictionary = _add_colony(s, "col_g", "bich_doc", 0, 100, "maintain")
	var egg_id: String = s.db.add("items", {
		"kind": "beast_egg", "owner_id": s.player.id, "family_id": "crane_raptor",
		"element": "phong", "realm_index": 0, "rarity": 1, "value": 120,
	})
	var brood_id: String = s.db.add("items", {
		"kind": "insect_brood", "owner_id": s.player.id, "species_id": "thiet_khai",
		"element": "kim", "tier": 0, "start_count": 20, "rarity": 1, "value": 100,
	})
	var start_sidx: int = s.season_index()

	# Blocking modal event refuses ALL 0-season and 1-season companion actions with reason == "event_waiting".
	s.pending_event = {"title": "Biến Cố Chặn", "choices": []}
	for r in [
		s.release_beast(bid),
		s.set_colony_mode(str(col.id), "dormant"),
		s.hatch_beast(egg_id),
		s.advance_beast(bid, []),
		s.bind_natal_beast(bid),
		s.unbind_natal_beast(bid),
		s.tend_beast(bid),
		s.hatch_insect(brood_id),
		s.evolve_swarm(str(col.id), []),
	]:
		assert_false(bool(r.ok), "blocking event refuses companion action")
		assert_eq(str(r.get("reason", "")), "event_waiting", "blocking event returns reason=event_waiting")
	assert_eq(s.season_index(), start_sidx, "0 seasons spent under blocking event")

	# Pending Mercy decision also refuses with reason == "event_waiting".
	s.pending_event = {}
	s.pending_mercy = {"title": "Quyết Định Sinh Tử"}
	var r_mercy: Dictionary = s.tend_beast(bid)
	assert_false(bool(r_mercy.ok), "pending_mercy refuses companion action")
	assert_eq(str(r_mercy.get("reason", "")), "event_waiting", "pending_mercy returns reason=event_waiting")
	s.pending_mercy = {}

	# Low focus (focus_yield_share = 0.25 => season_time_used = 0.75) refuses ALL 1-season companion actions in 0 seasons with "focus_low".
	s.season_time_used = 0.75
	assert_near(InteractionRules.focus_yield_share(s.season_time_used), 0.25, 1e-6, "focus_yield_share == 0.25")
	for r1 in [
		s.hatch_beast(egg_id),
		s.advance_beast(bid, []),
		s.bind_natal_beast(bid),
		s.unbind_natal_beast(bid),
		s.tend_beast(bid),
		s.hatch_insect(brood_id),
		s.evolve_swarm(str(col.id), []),
	]:
		assert_false(bool(r1.ok), "low focus refuses 1-season companion action")
		assert_eq(str(r1.get("reason", "")), "focus_low", "low focus returns reason=focus_low")
		assert_eq(int(r1.get("seasons_spent", -1)), 0, "low focus spends 0 seasons")
	assert_eq(s.season_index(), start_sidx, "season clock unchanged under low focus")

	# 0-season companion management remains allowed under low focus when no blocking event is waiting.
	var r0: Dictionary = s.set_colony_mode(str(col.id), "dormant")
	assert_true(bool(r0.ok), "0-season set_colony_mode allowed at focus_yield_share=0.25")
	assert_eq(s.season_index(), start_sidx, "0-season action spent 0 seasons")


# --- AC-3: `WorldBuilder._step_beasts()`, `WorldTicker` S2/S6 & Conserved `BeastKeeper.npc_season()` ---

func test_ac3_world_builder_preserves_all_21_authored_beasts() -> void:
	var gd: GameData = _gd_small()
	var hist: Dictionary = gd.file(WorldBuilder.HISTORY_FILE)
	var authored_beasts: Array = Array(hist.get("beasts", []))
	assert_eq(authored_beasts.size(), 21, "world_history.json holds all 21 authored beasts")

	var wb := WorldBuilder.new(gd, TestFixtures.tree())
	var db: WorldDB = wb.generate(rng(505), "505")
	var beast_cfg: Dictionary = gd.file("creatures_linh_thu")

	var verified: int = 0
	for raw_b in authored_beasts:
		var b: Dictionary = raw_b as Dictionary
		var key: String = str(b.key)
		assert_true(wb.person_ids.has(key), "authored beast '%s' created by _step_beasts()" % key)
		var bid: String = str(wb.person_ids[key])
		var rec: Dictionary = db.get_record("people", bid)
		assert_false(rec.is_empty(), "authored beast '%s' exists in WorldDB" % key)
		assert_true(bool(rec.get("is_beast", false)), "%s has is_beast=true" % key)
		assert_false(rec.has("beast_tags"), "%s does not carry legacy beast_tags" % key)
		assert_eq(Array(rec.get("tags", [])), Array(b.get("tags", [])), "%s preserves exact canonical tags" % key)
		assert_eq(int(rec.get("stage", -1)), int(b.get("stage", -2)), "%s preserves exact authored stage" % key)
		assert_eq(str(rec.get("species", "")), str(b.get("species", "")), "%s preserves species" % key)
		var expected_fid: String = BeastKeeper.infer_family(beast_cfg, Array(b.get("tags", [])))
		assert_eq(str(rec.get("family_id", "")), expected_fid, "%s inferred exact canonical family_id" % key)
		assert_eq(Dictionary(rec.get("combat", {})), Dictionary(b.get("combat", {})), "%s preserves combat dict" % key)
		assert_eq(Dictionary(rec.get("bond", {})), Dictionary(b.get("bond", {})), "%s preserves bond dict" % key)
		# Verify authored linh_can preserves elements & variants from root verbatim.
		var lc: Dictionary = Dictionary(rec.get("linh_can", {}))
		var a_els: Dictionary = Dictionary(b.get("root", {}).get("elements", {}))
		var a_vars: Dictionary = Dictionary(b.get("root", {}).get("variants", {}))
		assert_eq(Dictionary(lc.get("elements", {})).size(), a_els.size(), "%s linh_can elements count matches authored root" % key)
		for ek in a_els:
			assert_near(float(lc.elements.get(ek, -1.0)), float(a_els[ek]), 1e-6, "%s element %s matches" % [key, ek])
		assert_eq(Dictionary(lc.get("variants", {})).size(), a_vars.size(), "%s linh_can variants count matches authored root" % key)
		for vk in a_vars:
			assert_near(float(lc.variants.get(vk, -1.0)), float(a_vars[vk]), 1e-6, "%s variant %s matches" % [key, vk])
		verified += 1
	assert_eq(verified, 21, "all 21 authored beasts verified verbatim")


func test_ac3_world_ticker_s2_deaths_lifespan_cap_and_s6_conserved_npc_upkeep() -> void:
	var gd: GameData = _gd_small()
	var wb := WorldBuilder.new(gd, TestFixtures.tree())
	var db: WorldDB = wb.generate(rng(606), "606")
	var builds := BuildGenerator.new(gd, TestFixtures.tree(), db)
	var ticker := WorldTicker.new(gd, db, builds)
	var place_id: String = str(db.all("places")[0].id)

	# 1. Add a player & player-owned beast to verify pre-L67 skip in WorldTicker.
	var p_id: String = db.add("people", {
		"name": "Player", "alive": true, "is_player": true, "is_beast": false,
		"location_id": place_id, "realm_index": 0, "stage": 0, "age": 20.0,
		"thien_phu": {"khi_van": 50}, "linh_can": {"elements": {"kim": 50.0}, "variants": {}},
	})
	var pb_id: String = db.add("people", {
		"name": "PlayerBeast", "alive": true, "is_player": false, "is_beast": true,
		"owner_id": p_id, "location_id": place_id, "realm_index": 0, "stage": 0, "age": 10.0,
		"thien_phu": {"khi_van": 50}, "linh_can": {"elements": {"kim": 50.0}, "variants": {}},
	})

	# 2. NPC beast lifespan check (150 yr at QR vs cultivator 120 yr): survives 130 yr, dies at 149.85 -> 150.10.
	var owner_alive_id: String = db.add("people", {
		"name": "OwnerRich", "alive": true, "is_player": false, "is_beast": false,
		"location_id": place_id, "realm_index": 1, "stage": 1, "age": 30.0, "linh_thach": 500.0,
		"beasts": [], "thien_phu": {"khi_van": 50}, "linh_can": {"elements": {"moc": 50.0}, "variants": {}},
	})
	var b_survive_id: String = db.add("people", {
		"name": "LongLivedBeast", "alive": true, "is_player": false, "is_beast": true,
		"owner_id": owner_alive_id, "location_id": place_id, "realm_index": 0, "stage": 0, "age": 130.0,
		"thien_phu": {"khi_van": 50}, "linh_can": {"elements": {"moc": 50.0}, "variants": {}},
	})
	var b_old_id: String = db.add("people", {
		"name": "DyingBeast", "alive": true, "is_player": false, "is_beast": true,
		"owner_id": owner_alive_id, "location_id": place_id, "realm_index": 0, "stage": 0, "age": 149.85,
		"thien_phu": {"khi_van": 50}, "linh_can": {"elements": {"moc": 50.0}, "variants": {}},
	})
	# Cap check: FE owner (realm 1) with +1 CF beast (realm 2, stage 3, bt_fate.ok=true) must NOT advance to realm 3.
	var b_capped_id: String = db.add("people", {
		"name": "CappedBeast", "alive": true, "is_player": false, "is_beast": true,
		"owner_id": owner_alive_id, "location_id": place_id, "realm_index": 2, "stage": 3, "age": 40.0,
		"bt_fate": {"realm": 2, "ok": true},
		"thien_phu": {"khi_van": 50}, "linh_can": {"elements": {"moc": 50.0}, "variants": {}},
	})
	db.get_record("people", owner_alive_id)["beasts"] = [b_survive_id, b_old_id, b_capped_id]

	# 3. Dying NPC owner (S2 old-age death) whose surviving beast must be released (owner_id="", is_natal=false) and NOT billed in S6.
	var owner_dying_id: String = db.add("people", {
		"name": "OwnerDying", "alive": true, "is_player": false, "is_beast": false,
		"location_id": place_id, "realm_index": 0, "stage": 0, "age": float(gd.realm(0).lifespan) + 1.0,
		"linh_thach": 500.0, "beasts": [],
		"thien_phu": {"khi_van": 50}, "linh_can": {"elements": {"kim": 50.0}, "variants": {}},
	})
	var b_released_id: String = db.add("people", {
		"name": "ReleasedBeast", "alive": true, "is_player": false, "is_beast": true,
		"owner_id": owner_dying_id, "is_natal": true, "location_id": place_id, "realm_index": 0, "stage": 0, "age": 15.0,
		"thien_phu": {"khi_van": 50}, "linh_can": {"elements": {"kim": 50.0}, "variants": {}},
	})
	db.get_record("people", owner_dying_id)["beasts"] = [b_released_id]

	# 4. Below-reserve NPC owner (realm 1 reserve = 160, purse = 100) must be skipped gracefully without abandonment.
	var owner_poor_id: String = db.add("people", {
		"name": "OwnerPoor", "alive": true, "is_player": false, "is_beast": false,
		"location_id": place_id, "realm_index": 1, "stage": 0, "age": 25.0, "linh_thach": 100.0,
		"beasts": [], "thien_phu": {"khi_van": 50}, "linh_can": {"elements": {"thuy": 50.0}, "variants": {}},
	})
	var b_poor_id: String = db.add("people", {
		"name": "PoorOwnersBeast", "alive": true, "is_player": false, "is_beast": true,
		"owner_id": owner_poor_id, "location_id": place_id, "realm_index": 1, "stage": 0, "age": 20.0,
		"thien_phu": {"khi_van": 50}, "linh_can": {"elements": {"thuy": 50.0}, "variants": {}},
	})
	db.get_record("people", owner_poor_id)["beasts"] = [b_poor_id]

	var trace: Array = []
	ticker.trace_steps = trace
	ticker.tick(rng(607), wb.current_year, 1)

	# Verify S6_beasts ran strictly after S2_people and S6_abode.
	assert_true(trace.find("S2_people") < trace.find("S6_abode"), "S2_people precedes S6_abode")
	assert_true(trace.find("S6_abode") < trace.find("S6_beasts"), "S6_beasts runs immediately after S6_abode")
	assert_true(trace.find("S6_beasts") < trace.find("S6_map_change"), "S6_beasts precedes S6_map_change")

	# Verify pre-L67 player-beast skip.
	assert_near(float(db.get_record("people", pb_id).age), 10.0, 1e-6, "WorldTicker skipped player beast pre-L67 (0 aging)")

	# Verify beast_lifespan & S2 dead owned-beast erasure.
	assert_true(bool(db.get_record("people", b_survive_id).alive), "QR beast at age 130.25 survives against beast_lifespan[0]=150")
	assert_false(bool(db.get_record("people", b_old_id).alive), "QR beast reaching age >= 150 dies of old age")
	assert_false(Array(db.get_record("people", owner_alive_id).get("beasts", [])).has(b_old_id), "dead owned beast ID erased from owner.beasts")
	assert_eq(str(db.get_record("people", b_old_id).get("owner_id", "")), "", "dead owned beast owner_id cleared")

	# Verify +1 realm cap on NPC beast.
	assert_eq(int(db.get_record("people", b_capped_id).realm_index), 2, "NPC beast capped at min(4, owner.realm_index + 1) = 2")

	# Verify S2 dead NPC owner released surviving beast.
	assert_false(bool(db.get_record("people", owner_dying_id).alive), "dying NPC owner died in S2")
	var rel_b: Dictionary = db.get_record("people", b_released_id)
	assert_true(bool(rel_b.alive), "surviving beast of dead NPC remains alive")
	assert_eq(str(rel_b.get("owner_id", "")), "", "surviving beast of dead NPC released (owner_id == '')")
	assert_false(bool(rel_b.get("is_natal", false)), "surviving beast of dead NPC cleared is_natal")

	# Verify below-reserve NPC kept its beast without abandonment.
	assert_eq(str(db.get_record("people", b_poor_id).get("owner_id", "")), owner_poor_id, "below-reserve NPC keeps beast without abandonment")

	# Verify Formula H conservation (|gap| == 0) and craft_fuel burned in S6!
	var ledger := MoneyLedger.new(db)
	var chk: Dictionary = ledger.season_check()
	assert_near(float(chk.gap), 0.0, 1e-6, "Formula H conservation |gap| == 0 after S6 BeastKeeper.npc_season()")
	assert_true(float(ledger.books().burned.get("craft_fuel", 0.0)) > 0.0, "S6 BeastKeeper.npc_season burned surplus via craft_fuel")

	# Direct unit check on BeastKeeper.npc_season() surplus cap & money == null guard.
	var iso_db := WorldDB.new()
	iso_db.put("markets", {"id": "k1", "sect_id": "s1", "cash": 1000.0})
	iso_db.put("people", {"id": "npc_above", "alive": true, "is_player": false, "is_beast": false, "realm_index": 1, "linh_thach": 165.0})
	iso_db.put("people", {"id": "npc_below", "alive": true, "is_player": false, "is_beast": false, "realm_index": 1, "linh_thach": 155.0})
	iso_db.put("people", {"id": "b_above", "alive": true, "is_player": false, "is_beast": true, "owner_id": "npc_above", "realm_index": 1})
	iso_db.put("people", {"id": "b_below", "alive": true, "is_player": false, "is_beast": true, "owner_id": "npc_below", "realm_index": 1})
	var iso_money := MoneyLedger.new(iso_db)
	iso_money.open_season()
	var burned_iso: float = BeastKeeper.npc_season(gd, iso_db, iso_money)
	assert_near(burned_iso, 5.0, 1e-6, "above-reserve NPC (165 vs reserve 160, bill 10) burns exact surplus 5.0")
	assert_near(float(iso_db.get_record("people", "npc_above").linh_thach), 160.0, 1e-6, "above-reserve NPC purse stops at reserve 160")
	assert_near(float(iso_db.get_record("people", "npc_below").linh_thach), 155.0, 1e-6, "below-reserve NPC purse untouched")
	assert_near(float(iso_money.season_check().gap), 0.0, 1e-6, "direct npc_season Formula H |gap| == 0")
	assert_near(BeastKeeper.npc_season(gd, iso_db, null), 0.0, 1e-6, "money == null guard skips cleanly with 0 errors")


# --- AC-4: S6 & `WorldTicker` Performance Budget at >= 5,000 Cultivators ----------------------

func test_ac4_s6_and_npc_season_performance_budget_at_5000_cultivators() -> void:
	var gd: GameData = _gd_small()
	var wb := WorldBuilder.new(gd, TestFixtures.tree())
	var db: WorldDB = wb.generate(rng(707), "707")
	var places: Array = db.all("places")
	var n_places: int = places.size()
	var living_now: int = db.living_raw().size()

	# Scale living population up to >= 5,000 cultivators (~80% sect members, ~20% loose, matching Continent-11)
	# plus 80+ living NPC-owned beasts for a realistic ADR-0014 S6 benchmark.
	var active_sects: Array = db.find("sects", func(s): return str(s.get("status", "")) == "active")
	var n_sects: int = active_sects.size()
	var to_add: int = maxi(0, 5020 - living_now)
	var extra_owners: Array = []
	for i in to_add:
		var pl: Dictionary = places[i % n_places]
		var rl: int = 0 if (i % 5 != 0) else 1
		var sid: String = str(active_sects[i % n_sects].id) if (n_sects > 0 and (i % 5 != 0)) else ""
		var pid: String = db.add("people", {
			"name": "NPC_%d" % i,
			"alive": true,
			"is_player": false,
			"is_beast": false,
			"archetype": "tan_tu",
			"sect_id": sid,
			"location_id": str(pl.id),
			"realm_index": rl,
			"stage": 0,
			"age": 25.0,
			"linh_thach": 400.0,
			"beasts": [],
			"thien_phu": {"khi_van": 50},
			"linh_can": {"elements": {"kim": 40.0}, "variants": {}},
		})
		if extra_owners.size() < 60:
			extra_owners.append(pid)
	for bi in extra_owners.size():
		var oid: String = str(extra_owners[bi])
		var orec: Dictionary = db.get_record("people", oid)
		var bid: String = db.add("people", {
			"name": "NPCBeast_%d" % bi,
			"alive": true,
			"is_player": false,
			"is_beast": true,
			"owner_id": oid,
			"location_id": str(orec.location_id),
			"realm_index": int(orec.realm_index),
			"stage": 0,
			"age": 15.0,
			"thien_phu": {"khi_van": 50},
			"linh_can": {"elements": {"moc": 40.0}, "variants": {}},
		})
		orec["beasts"] = [bid]
	assert_true(db.living_raw().size() >= 5000, "benchmark fixture has >= 5,000 living records (got %d)" % db.living_raw().size())

	var builds := BuildGenerator.new(gd, TestFixtures.tree(), db)
	var ticker := WorldTicker.new(gd, db, builds)
	var r := rng(708)
	var s6_total_ms: Array[float] = []
	var s6_beasts_ms: Array[float] = []
	var direct_scan_ms: Array[float] = []

	for step in 8:
		var prof: Dictionary = {}
		ticker.profile_us = prof
		ticker.tick(r, wb.current_year + int(step / 4), step % 4)
		var s6_us: int = int(prof.get("S6_map_prod", 0)) + int(prof.get("S6_provinces", 0)) + int(prof.get("S6_abode", 0)) + int(prof.get("S6_beasts", 0)) + int(prof.get("S6_map_change", 0))
		s6_total_ms.append(float(s6_us) / 1000.0)
		s6_beasts_ms.append(float(int(prof.get("S6_beasts", 0))) / 1000.0)
		# Also time direct full-living scan BeastKeeper.npc_season(gd, db, money) without pre-filtered list.
		var money := MoneyLedger.new(db)
		var t0: int = Time.get_ticks_usec()
		BeastKeeper.npc_season(gd, db, money)
		direct_scan_ms.append(float(Time.get_ticks_usec() - t0) / 1000.0)
		assert_near(float(money.season_check().gap), 0.0, 1e-5, "5,000-NPC tick %d conserves money" % step)

	s6_total_ms.sort()
	s6_beasts_ms.sort()
	direct_scan_ms.sort()
	var mean_s6: float = 0.0
	var mean_beasts: float = 0.0
	var mean_direct: float = 0.0
	for i in 8:
		mean_s6 += s6_total_ms[i]
		mean_beasts += s6_beasts_ms[i]
		mean_direct += direct_scan_ms[i]
	mean_s6 /= 8.0
	mean_beasts /= 8.0
	mean_direct /= 8.0
	var p95_s6: float = s6_total_ms[7]
	var p95_beasts: float = s6_beasts_ms[7]
	print("[m1-sb-004 perf 5000+ NPCs, 8 ticks] S6_beasts mean=%.3f ms p95=%.3f ms | direct_scan mean=%.3f ms | S6_TOTAL mean=%.2f ms p95=%.2f ms" % [
		mean_beasts, p95_beasts, mean_direct, mean_s6, p95_s6
	])
	assert_true(mean_beasts < 1.0, "S6_beasts mean < 1.0 ms (got %.3f ms)" % mean_beasts)
	assert_true(mean_s6 <= 20.0, "S6_TOTAL mean <= 20.0 ms (got %.2f ms)" % mean_s6)
	assert_true(p95_s6 <= 50.0, "S6_TOTAL p95 <= 50.0 ms (got %.2f ms)" % p95_s6)
