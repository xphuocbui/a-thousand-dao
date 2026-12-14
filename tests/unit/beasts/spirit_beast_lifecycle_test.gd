extends DaoTestSuite
## Unit tests for M1 Spirit Beasts Story 003 (m1-sb-003):
## Spirit Beast v2 Lifecycle, Capacity, Wild Taming, Egg Hatching, `craft:beasts`,
## Deterministic Beast Advancement, Natal Blood-Soul Contract, Peaceful Unbinding
## Anti-Exploit, Violent/Lethal Severance, `tend_beast`, Mount Travel Speed,
## Juvenile Maturation, Capability #17 `bonus_slots: -1`, & StatSheet Phase 8.
## Spec: design/gdd/spirit-beasts.md (AC-SB-01, AC-SB-02, AC-SB-04, AC-SB-05, AC-SB-06,
## AC-SB-11b, AC-SB-16, AC-SB-18, AC-SB-23).

const _QueryCompanions := preload("res://src/gameplay/session/query_companions.gd")


func _make_owner(gd: GameData, db: WorldDB, realm_idx: int = 1, than_hon: int = 60, purities: Dictionary = {"hoa": 50.0}) -> Character:
	var c := TestFixtures.character(purities, 50, realm_idx, 1)
	c.name = "Lâm Ngự"
	c.birth_mode = "thien_dinh"
	c.thien_phu["than_hon"] = than_hon
	c.level = Ladder.stage_first_level(gd, realm_idx, c.stage)
	c.location_id = "l_home"
	c.home_id = "l_home"
	c.id = db.add("people", c.to_dict())
	return c


func _add_wild_beast(
	db: WorldDB,
	name_hv: String,
	realm_idx: int,
	family_id: String,
	tags: Array,
	strikes: String,
	root_dict: Dictionary = {},
	stage: int = 0,
	cast_key: String = ""
) -> String:
	var rec := {
		"name": name_hv,
		"alive": true,
		"is_beast": true,
		"owner_id": "",
		"location_id": "l_home",
		"realm_index": realm_idx,
		"stage": stage,
		"loyalty": 0,
		"family_id": family_id,
		"tags": tags.duplicate(),
		"combat": {"strikes": strikes, "power_share": 0.35},
		"root": root_dict if not root_dict.is_empty() else {"elements": {}, "variants": {strikes: 58.0}},
	}
	if cast_key != "":
		rec["cast_key"] = cast_key
	return db.add("people", rec)


func _setup_abode_pen(db: WorldDB, owner_id: String, place_id: String, pen_level: int) -> void:
	db.put("places", {
		"id": place_id,
		"name": "Thanh Phong Động",
		"qi": {
			"grade": 2,
			"abode": {
				"owner": owner_id,
				"grade": 2,
				"state": "open",
				"dormant": [],
			},
			"layer1": {
				owner_id: {
					"beast_pen": {"level": pen_level, "left": false},
				},
			},
		},
	})


func _setup_continent_ledger(db: WorldDB, c: Character) -> MoneyLedger:
	db.put("markets", {"id": "k1", "sect_id": "s1", "cash": 10000.0})
	db.put("sects", {"id": "s1", "name": "Thanh Lam Tông", "treasury": 5000.0})
	var ledger := MoneyLedger.new(db, c)
	ledger.open_season()
	return ledger


# --- AC-1: Capacity, Wild Taming, hatch_beast, & craft:beasts ------------------------------

func test_ac1_capacity_spirit_garden_and_minimum_floor() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	var keeper := BeastKeeper.new(gd, db)
	var tree := TestFixtures.tree()

	# FE cultivator: eff(than_hon)=60, has_cap16=true, Spirit Garden=false -> 1 + floor(60/40) + 2 = 4.
	var c := _make_owner(gd, db, 1, 60)
	c.grant_capability(16)
	var sh := StatSheet.build(c, gd, db, tree)
	var cap_b: Breakdown = keeper.capacity_breakdown(c, sh, tree)
	assert_eq(keeper.beast_slots_total(c, sh, tree), 4, "FE eff(than_hon)=60 + Cap #16 -> 4 slots")
	assert_near(cap_b.total, 4.0, 1e-6, "capacity_breakdown total == 4")

	# Own 2 beasts, then open Spirit Garden keystone (node 6496) -> drops to 1 without deleting existing beasts.
	var b1: String = _add_wild_beast(db, "Thanh Hạc", 1, "crane_raptor", ["crane", "bird"], "phong")
	var b2: String = _add_wild_beast(db, "Thiết Lang", 1, "wolf_hound", ["wolf"], "kim")
	assert_true(keeper.tame(c, b1).ok, "tame b1")
	assert_true(keeper.tame(c, b2).ok, "tame b2")
	assert_eq(c.beasts.size(), 2, "owns 2 beasts before Spirit Garden")

	c.tree_nodes.append(6496)
	var sh_sg := StatSheet.build(c, gd, db, tree)
	assert_true(sh_sg.has_held_effect("Spirit Garden"), "StatSheet detects held Spirit Garden keystone")
	assert_eq(keeper.beast_slots_total(c, sh_sg, tree), 1, "Spirit Garden clamps beast_slots_total to 1")
	assert_eq(c.beasts.size(), 2, "Spirit Garden does NOT delete existing 2 beasts")

	# New acquisitions refuse cleanly in 0 draws / 0 seasons while Spirit Garden is active.
	var b3: String = _add_wild_beast(db, "Hỏa Điểu", 1, "spirit_bird", ["bird"], "hoa")
	var tame_ref := keeper.try_tame(c, sh_sg, null, b3, {"game_seed": 77, "season_index": 2, "event_id": "ev_sg", "roll_override": 0.0, "tree": tree})
	assert_false(bool(tame_ref.ok), "try_tame refused when over Spirit Garden cap")
	assert_eq(str(tame_ref.reason), "slots_full", "refusal reason is slots_full")
	assert_eq(int(tame_ref.draws), 0, "0 RNG draws on slot refusal")

	var items := ItemFactory.new(gd)
	var egg: Dictionary = items.beast_egg("crane_raptor", 1, {"owner_id": c.id})
	var egg_id: String = db.add("items", egg)
	var hatch_ref := keeper.hatch_beast(c, sh_sg, egg_id, {"tree": tree})
	assert_false(bool(hatch_ref.ok), "hatch_beast refused under Spirit Garden when already owning 2 beasts")
	assert_eq(int(hatch_ref.seasons_spent), 0, "0 seasons spent on hatch refusal")
	assert_false(db.get_record("items", egg_id).is_empty(), "egg not consumed on refusal")

	# Minimum domain floor: eff(than_hon)=1, no cap16, no bonus -> 1 slot.
	var low_c := _make_owner(gd, db, 0, 1)
	var low_sh := StatSheet.build(low_c, gd, db, null)
	assert_eq(keeper.beast_slots_total(low_c, low_sh), 1, "minimum beast_slots_total == 1")

	# beast_slots stat modifier adds flat slots.
	low_sh.add_mod("Test", "beast_slots", 2.0)
	assert_eq(keeper.beast_slots_total(low_c, low_sh), 3, "beast_slots +2 adds 2 slots")


func test_ac1_wild_tame_op_d_negative_guard_keyed_stream_and_codex() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	var keeper := BeastKeeper.new(gd, db)
	var codex := Codex.new(gd, CodexStore.new())

	# Cultivator: eff(than_hon)=70, L=2, craft:beasts=true, taming_chance=20
	var c := _make_owner(gd, db, 1, 70)
	c.skills["ngu_thu"] = {"level": 2, "xp": 0.0}
	c.npc_traits = {"calling": "beast_tamer"}
	var sh := StatSheet.build(c, gd, db, null)
	sh.add_mod("Test Tame", "taming_chance", 20.0)

	var b_eq: String = _add_wild_beast(db, "Hàn Vũ", 1, "crane_raptor", ["crane", "bird"], "phong", {"elements": {}, "variants": {"phong": 58.0}}, 1, "han_vu")
	var p_raw: float = keeper.tame_raw_chance(c, sh)
	var tb: Breakdown = keeper.tame_chance(c, sh, b_eq)
	assert_near(p_raw, 0.38, 1e-4, "AC-SB-02: p_raw,tame == 0.38")
	assert_near(tb.total, 0.4833, 1e-4, "AC-SB-02: tame_chance == 0.4833")

	# Higher-realm wild beast refuses with 0 draws on session RNG.
	var b_high: String = _add_wild_beast(db, "Kim Điêu", 2, "crane_raptor", ["eagle", "bird"], "phong")
	var sess_rng := RandomNumberGenerator.new()
	sess_rng.seed = 12345
	var state_before: int = sess_rng.state
	var ref_hi := keeper.try_tame(c, sh, sess_rng, b_high, {"game_seed": 42, "season_index": 5, "fight_seed": 777})
	assert_false(bool(ref_hi.ok), "higher-realm wild beast refused")
	assert_eq(str(ref_hi.reason), "realm_too_high", "refusal reason realm_too_high")
	assert_eq(int(ref_hi.draws), 0, "0 draws on higher-realm refusal")
	assert_eq(sess_rng.state, state_before, "session RNG untouched on refusal")

	# Keyed stream formatting with BOTH integer fight_seed and String event_id, zero session RNG contamination.
	assert_eq(BeastKeeper.tame_stream_key(42, 5, 777, b_eq), "42:beast_tame:5:777:%s" % b_eq, "int fight_seed stream key")
	assert_eq(BeastKeeper.tame_stream_key(42, 5, "ev_wild_01", b_eq), "42:beast_tame:5:ev_wild_01:%s" % b_eq, "String event_id stream key")

	var res_ok := keeper.try_tame(c, sh, sess_rng, b_eq, {
		"game_seed": 42,
		"season_index": 5,
		"fight_seed": 777,
		"roll_override": 0.0,
		"codex": codex,
		"year": 1205,
	})
	assert_true(bool(res_ok.ok) and bool(res_ok.tamed), "try_tame succeeds on roll 0.0")
	assert_eq(sess_rng.state, state_before, "keyed tame consumes 0 draws from session RNG")
	assert_eq(str(res_ok.stream_key), "42:beast_tame:5:777:%s" % b_eq, "stream_key matches int fight_seed")
	var rec: Dictionary = db.get_record("people", b_eq)
	assert_eq(str(rec.owner_id), c.id, "owner_id assigned")
	assert_eq(int(rec.loyalty), 80, "tamed loyalty == 80")
	assert_near(float(rec.tu_vi), 0.0, 1e-9, "tamed tu_vi == 0.0")
	assert_true(bool(rec.active_in_combat), "active_in_combat == true without Cap #17")
	assert_near(float(c.skills["ngu_thu"].xp), 60.0, 1e-6, "awarded 60.0 ngu_thu XP")
	assert_true(codex.is_known(Codex.BOOK_BEASTS, "han_vu"), "authored beast recorded in Codex.BOOK_BEASTS")

	# Non-authored wild beast with String event_id records "family:<family_id>" in Codex.BOOK_BEASTS.
	var b_gen: String = _add_wild_beast(db, "Thanh Lang", 1, "wolf_hound", ["wolf"], "kim")
	var res_str := keeper.try_tame(c, sh, null, b_gen, {
		"game_seed": 42,
		"season_index": 6,
		"event_id": "ev_wolf_pack",
		"roll_override": 0.0,
		"codex": codex,
		"year": 1205,
	})
	assert_true(bool(res_str.tamed), "String event_id tame succeeds")
	assert_eq(str(res_str.stream_key), "42:beast_tame:6:ev_wolf_pack:%s" % b_gen, "stream_key formats String event_id cleanly")
	assert_true(codex.is_known(Codex.BOOK_BEASTS, "family:wolf_hound"), "family:wolf_hound recorded in Codex.BOOK_BEASTS")

	# Verify Codex._authored_catalogue(BOOK_BEASTS) exposes all 3 groups (authored + family + insect).
	codex.record(Codex.BOOK_BEASTS, "insect:thiet_khai", CodexStore.LEVEL_KNOWN, c, false, 1205)
	var vis_ids: Array = codex.visible_entries(Codex.BOOK_BEASTS).map(func(e): return str(e.id))
	assert_true(vis_ids.has("han_vu"), "BOOK_BEASTS visible includes authored beast")
	assert_true(vis_ids.has("family:wolf_hound"), "BOOK_BEASTS visible includes beast family")
	assert_true(vis_ids.has("insect:thiet_khai"), "BOOK_BEASTS visible includes insect species")

	# Negative taming_chance = -10 with pen_eff_here = 3 on p_raw,adv = 0.70 -> 0.6321 ± 1e-4.
	assert_near(BeastKeeper.apply_taming_divider(0.70, -10.0, 3, 4.0, 0.10, 0.95), 0.6321, 1e-4, "apply_taming_divider negative guard == 0.6321")
	var c_adv := _make_owner(gd, db, 2, 60, {"moc": 60.0})
	c_adv.skills["ngu_thu"] = {"level": 4, "xp": 0.0}
	_setup_abode_pen(db, c_adv.id, "l_home", 3)
	assert_eq(BeastKeeper.pen_eff_here(gd, db, c_adv), 3, "pen_eff_here == 3 at home")
	var b_fe: String = _add_wild_beast(db, "Mộc Điểu", 1, "spirit_bird", ["bird"], "moc", {"elements": {"moc": 60.0}, "variants": {}}, 3)
	keeper.tame(c_adv, b_fe)
	var sh_neg := StatSheet.build(c_adv, gd, db, null)
	sh_neg.add_mod("Curse", "taming_chance", -10.0)
	# adv_base[2]=0.45 + 4*0.04 (0.16) + 60*0.0015 (0.09) = 0.70; pen=3 -> denom 1.12; -10/100 -> 0.63214
	assert_near(keeper.advance_raw_chance(c_adv, b_fe), 0.70, 1e-6, "p_raw,adv == 0.70")
	assert_near(keeper.advance_chance(c_adv, sh_neg, b_fe).total, 0.6321, 1e-4, "live advance_chance with S_tame=-10 & pen=3 == 0.6321")


func test_ac1_hatch_beast_and_craft_beasts_non_stacking() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	var keeper := BeastKeeper.new(gd, db)
	var items := ItemFactory.new(gd)
	var codex := Codex.new(gd, CodexStore.new())

	# QR owner (realm_index=0) holding both beast_tamer and beast_bonded.
	var c := _make_owner(gd, db, 0, 50)
	c.npc_traits = {"calling": "beast_tamer", "path": ["beast_bonded"]}
	var sh := StatSheet.build(c, gd, db, null)

	# companion_health_pct stacks (+3 + +12 = +15), while has_craft_beasts applies once (+0.20 feed raw, +0.05 F2 odds).
	assert_near(sh.total("companion_health_pct"), 15.0, 1e-6, "beast_tamer (+3) + beast_bonded (+12) stack to +15 companion_health_pct")
	assert_true(keeper.has_craft_beasts(c), "has_craft_beasts == true")
	assert_near(keeper.feed_cut_raw(c), 0.20, 1e-6, "craft:beasts adds +0.20 raw feed discount strictly once")
	# Base 0.15 + (50-50)*0.004 + 0 + 0.05 (once) = 0.20.
	assert_near(keeper.tame_raw_chance(c, sh), 0.20, 1e-6, "craft:beasts adds +5 pp F2 odds strictly once")

	# T1 egg (rarity=3, realm_index=1) refuses for QR owner in 0 seasons.
	var egg_t1_id: String = db.add("items", items.beast_egg("crane_raptor", 3, {"owner_id": c.id}))
	var ref_t1 := keeper.hatch_beast(c, sh, egg_t1_id, {"codex": codex, "year": 1205})
	assert_false(bool(ref_t1.ok), "T1 egg refused for QR owner")
	assert_eq(int(ref_t1.seasons_spent), 0, "0 seasons spent on T1 egg refusal")
	assert_eq(str(ref_t1.reason), "realm_too_high", "refusal reason realm_too_high")
	assert_false(db.get_record("items", egg_t1_id).is_empty(), "T1 egg preserved on refusal")

	# T0 egg (rarity=1, realm_index=0) hatches cleanly.
	var egg_t0_id: String = db.add("items", items.beast_egg("crane_raptor", 1, {"owner_id": c.id}))
	var res_t0 := keeper.hatch_beast(c, sh, egg_t0_id, {"codex": codex, "year": 1205})
	assert_true(bool(res_t0.ok), "T0 egg hatches for QR owner")
	assert_eq(int(res_t0.seasons_spent), 1, "hatch spends 1 season")
	assert_true(db.get_record("items", egg_t0_id).is_empty(), "T0 egg consumed")
	var bid: String = str(res_t0.beast_id)
	var b: Dictionary = db.get_record("people", bid)
	assert_eq(int(b.realm_index), 0, "hatched beast realm_index == 0")
	assert_eq(int(b.stage), 0, "hatched beast stage == 0")
	assert_eq(int(b.loyalty), 85, "hatched beast loyalty == 85")
	assert_true(bool(b.hatched_this_season), "hatched_this_season == true")
	assert_near(float(c.skills["ngu_thu"].xp), 60.0, 1e-6, "hatch awards 60.0 ngu_thu XP")
	assert_true(codex.is_known(Codex.BOOK_BEASTS, "family:crane_raptor"), "Codex records family:crane_raptor")


# --- AC-2: Deterministic Beast Advancement --------------------------------------------------

func test_ac2_deterministic_beast_advancement_success_failure_and_pity_cap() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	var keeper := BeastKeeper.new(gd, db)
	var items := ItemFactory.new(gd)

	# FE owner with moc=60 (variant phong constituent -> Elem_match == 60), QR phong beast at stage 3.
	var c := _make_owner(gd, db, 1, 60, {"moc": 60.0})
	c.linh_thach = 5000
	var ledger := _setup_continent_ledger(db, c)
	var bid: String = _add_wild_beast(db, "Hàn Vũ", 0, "crane_raptor", ["crane", "bird"], "phong", {"elements": {}, "variants": {"phong": 58.0}}, 3)
	keeper.tame(c, bid)
	db.get_record("people", bid)["stage"] = 3
	var sh := StatSheet.build(c, gd, db, null)

	# Verify Elem_match resolves variant phong -> constituent moc (60.0).
	assert_near(BeastKeeper.elem_match_purity(gd, c, "phong"), 60.0, 1e-6, "Elem_match for phong reads constituent moc purity")

	# 4 consecutive failures with roll_override = 0.999: alive stays true, injured_seasons=2, injured_this_season=true,
	# advance_insight_pp clamps at 15, 30, 45, 45.
	var expected_pity := [15.0, 30.0, 45.0, 45.0]
	for i in 4:
		var rec_b: Dictionary = db.get_record("people", bid)
		rec_b["injured_seasons"] = 0
		rec_b["injured_this_season"] = false
		var cat_id: String = db.add("items", items.material("yeu_dan", 1))
		db.get_record("items", cat_id)["owner_id"] = c.id
		var mat_id: String = db.add("items", items.material("linh_moc_tam", 1))
		db.get_record("items", mat_id)["owner_id"] = c.id

		var fail_r := keeper.advance_beast(c, sh, bid, [cat_id, mat_id], {
			"game_seed": 9001,
			"season_index": 10 + i,
			"roll_override": 0.999,
		})
		assert_true(bool(fail_r.ok) and not bool(fail_r.success), "failure #%d recorded cleanly" % (i + 1))
		assert_eq(int(fail_r.seasons_spent), 1, "failure consumes 1 season")
		assert_true(bool(rec_b.alive), "beast never dies on failed advancement")
		assert_eq(int(rec_b.realm_index), 0, "realm unchanged on failure")
		assert_eq(int(rec_b.injured_seasons), 2, "failure sets injured_seasons == 2")
		assert_true(bool(rec_b.injured_this_season), "failure sets injured_this_season == true")
		assert_near(float(rec_b.advance_insight_pp), expected_pity[i], 1e-6, "pity insight #%d == %.0f" % [i + 1, expected_pity[i]])
		assert_true(db.get_record("items", cat_id).is_empty() and db.get_record("items", mat_id).is_empty(), "materials consumed on failure")

	# Verify MoneyLedger Formula H conservation on craft_fuel burns.
	var check_h: Dictionary = ledger.season_check()
	assert_near(float(check_h.gap), 0.0, 1e-6, "MoneyLedger Formula H gap == 0 after advancement fuel burns")
	assert_true(float(ledger.books().burned.get("craft_fuel", 0.0)) > 0.0, "fuel booked under craft_fuel")

	# Now succeed on roll_override = 0.0: realm_index -> 1, stage -> 0, advance_insight_pp -> 0, xp += 80.
	db.get_record("people", bid)["injured_seasons"] = 0
	var cat_ok: String = db.add("items", items.material("yeu_dan", 1))
	db.get_record("items", cat_ok)["owner_id"] = c.id
	var mat_ok: String = db.add("items", items.material("huyen_thiet", 2))
	db.get_record("items", mat_ok)["owner_id"] = c.id
	var xp_before: float = float(c.skills.get("ngu_thu", {}).get("xp", 0.0))
	var lv_before: int = c.skill_level("ngu_thu")

	var ok_r := keeper.advance_beast(c, sh, bid, [{"id": cat_ok, "qty": 1}, {"id": mat_ok, "qty": 2}], {
		"game_seed": 9001,
		"season_index": 20,
		"roll_override": 0.0,
	})
	assert_true(bool(ok_r.ok) and bool(ok_r.success), "advancement succeeds on roll 0.0")
	assert_eq(str(ok_r.stream_key), "9001:beast_advance:20:%s:1" % bid, "canonical advance stream key")
	var rec_after: Dictionary = db.get_record("people", bid)
	assert_eq(int(rec_after.realm_index), 1, "realm_index promoted to 1 (FE)")
	assert_eq(int(rec_after.stage), 0, "stage reset to 0")
	assert_near(float(rec_after.tu_vi), 0.0, 1e-9, "tu_vi reset to 0.0")
	assert_near(float(rec_after.advance_insight_pp), 0.0, 1e-9, "advance_insight_pp reset to 0.0")
	assert_near(float(ok_r.xp_gained), 80.0, 1e-6, "xp_per_advance[1] == 80.0")
	# Check total ngu_thu XP advanced by 80 (accounting for potential level-up at 100 XP).
	var total_before: float = xp_before + float(lv_before * (lv_before + 1)) * 50.0
	var lv_after: int = c.skill_level("ngu_thu")
	var total_after: float = float(c.skills["ngu_thu"].xp) + float(lv_after * (lv_after + 1)) * 50.0
	assert_near(total_after - total_before, 80.0, 1e-6, "ngu_thu gained exact +80 XP")


func test_ac2_advancement_exclusions_and_immature_herb_valuation() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	var keeper := BeastKeeper.new(gd, db)
	var items := ItemFactory.new(gd)

	var c := _make_owner(gd, db, 1, 60, {"hoa": 50.0})
	c.linh_thach = 1000
	var bid: String = _add_wild_beast(db, "Phong Hạc", 0, "crane_raptor", ["crane", "bird"], "phong", {"elements": {}, "variants": {"phong": 55.0}}, 3)
	keeper.tame(c, bid)
	db.get_record("people", bid)["stage"] = 3
	var sh := StatSheet.build(c, gd, db, null)

	# Helper material: valid beast catalyst (yeu_dan, base_value=40, rarity=2 -> ItemRarity 3 >= 2).
	var cat_id: String = db.add("items", items.material("yeu_dan", 2))
	db.get_record("items", cat_id)["owner_id"] = c.id
	var moc_id: String = db.add("items", items.material("linh_moc_tam", 2))
	db.get_record("items", moc_id)["owner_id"] = c.id

	# 1. Injured beast refuses in 0 seasons with 0 cost.
	db.get_record("people", bid)["injured_seasons"] = 1
	var r_inj := keeper.advance_beast(c, sh, bid, [cat_id, moc_id])
	assert_false(bool(r_inj.ok), "injured beast refused")
	assert_eq(str(r_inj.reason), "injured", "reason == injured")
	assert_eq(int(r_inj.seasons_spent), 0, "0 seasons")
	assert_eq(c.linh_thach, 1000, "0 stones spent")
	db.get_record("people", bid)["injured_seasons"] = 0

	# 2. Artifact and Pill refused.
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var art_d: Dictionary = items.artifact(rng, 1, 2, "kim", "phi_kiem")
	art_d["owner_id"] = c.id
	var art_id: String = db.add("items", art_d)
	var r_art := keeper.advance_beast(c, sh, bid, [cat_id, art_id])
	assert_false(bool(r_art.ok), "artifact refused")
	assert_eq(str(r_art.reason), "invalid_kind", "artifact rejected as invalid_kind")

	var pill_d: Dictionary = items.pill("tu_khi_dan", 1, 1)
	pill_d["owner_id"] = c.id
	var pill_id: String = db.add("items", pill_d)
	var r_pill := keeper.advance_beast(c, sh, bid, [cat_id, pill_id])
	assert_false(bool(r_pill.ok), "pill refused")
	assert_eq(str(r_pill.reason), "invalid_kind", "pill rejected as invalid_kind")

	# 3. linh_thach_khoang refused.
	var ltk_d: Dictionary = items.material("linh_thach_khoang", 10)
	ltk_d["owner_id"] = c.id
	var ltk_id: String = db.add("items", ltk_d)
	var r_ltk := keeper.advance_beast(c, sh, bid, [cat_id, ltk_id])
	assert_false(bool(r_ltk.ok), "linh_thach_khoang refused")
	assert_eq(str(r_ltk.reason), "forbidden_material", "reason == forbidden_material")

	# 4. bound and reserved items refused.
	var bnd_d: Dictionary = items.material("linh_moc_tam", 1)
	bnd_d["owner_id"] = c.id
	bnd_d["bound"] = true
	var bnd_id: String = db.add("items", bnd_d)
	var r_bnd := keeper.advance_beast(c, sh, bid, [cat_id, bnd_id])
	assert_false(bool(r_bnd.ok), "bound material refused")
	assert_eq(str(r_bnd.reason), "bound_item", "reason == bound_item")

	var rsv_d: Dictionary = items.material("linh_moc_tam", 1)
	rsv_d["owner_id"] = c.id
	rsv_d["reserved"] = true
	var rsv_id: String = db.add("items", rsv_d)
	var r_rsv := keeper.advance_beast(c, sh, bid, [cat_id, rsv_id])
	assert_false(bool(r_rsv.ok), "reserved material refused")
	assert_eq(str(r_rsv.reason), "reserved_item", "reason == reserved_item")

	# 5. Planted herb and breakthrough main herb refused.
	var plt_d: Dictionary = items.herb("xich_huyet_dang", 20.0)
	plt_d["owner_id"] = c.id
	plt_d["plot"] = 0
	var plt_id: String = db.add("items", plt_d)
	var r_plt := keeper.advance_beast(c, sh, bid, [cat_id, plt_id])
	assert_false(bool(r_plt.ok), "planted herb refused")
	assert_eq(str(r_plt.reason), "planted_herb", "reason == planted_herb")

	var bt_d: Dictionary = items.herb("hoang_tinh_sam", 40.0)
	bt_d["owner_id"] = c.id
	var bt_id: String = db.add("items", bt_d)
	var r_bt := keeper.advance_beast(c, sh, bid, [cat_id, bt_id])
	assert_false(bool(r_bt.ok), "breakthrough main herb refused")
	assert_eq(str(r_bt.reason), "breakthrough_herb", "reason == breakthrough_herb")

	# 6. Immature 10-yr xich_huyet_dang credits exact 22 (not 45!); 60-yr mature credits 45 (never > base_value).
	var h10_a: Dictionary = items.herb("xich_huyet_dang", 10.0)
	h10_a["owner_id"] = c.id
	assert_eq(BeastKeeper.herb_credit(gd, h10_a), 22, "10-yr xich_huyet_dang credits exact 22")
	var h60: Dictionary = items.herb("xich_huyet_dang", 60.0)
	assert_eq(BeastKeeper.herb_credit(gd, h60), 45, "60-yr xich_huyet_dang caps credit at 45 (min(1, E))")

	var h10_id1: String = db.add("items", h10_a)
	var r_short := keeper.advance_beast(c, sh, bid, [cat_id, h10_id1])
	assert_false(bool(r_short.ok), "yeu_dan(40) + 10-yr xich_huyet_dang(22) = 62 < 80 refused")
	assert_eq(str(r_short.reason), "insufficient_value", "reason == insufficient_value")
	assert_eq(int(r_short.v_total), 62, "v_total == 62 (proving 22 credit, not 45)")
	assert_eq(c.linh_thach, 1000, "0 stones spent across all refusals")
	assert_eq(int(db.get_record("items", cat_id).qty), 2, "0 catalyst units spent across all refusals")

	# Adding a 2nd 10-yr xich_huyet_dang brings total to 40 + 22 + 22 = 84 >= 80 -> succeeds!
	var h10_b: Dictionary = items.herb("xich_huyet_dang", 10.0)
	h10_b["owner_id"] = c.id
	var h10_id2: String = db.add("items", h10_b)
	var r_ok := keeper.advance_beast(c, sh, bid, [cat_id, h10_id1, h10_id2], {"game_seed": 7, "season_index": 1, "roll_override": 0.0})
	assert_true(bool(r_ok.ok) and bool(r_ok.success), "40 + 22 + 22 = 84 >= 80 advances cleanly")
	assert_eq(int(r_ok.v_total), 84, "v_total == 84")


# --- AC-3: Natal Blood-Soul Contract, Peaceful Unbinding Anti-Exploit, Severance, & tend_beast ---

func test_ac3_natal_contract_peaceful_unbinding_anti_exploit_severance_and_tend() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	var keeper := BeastKeeper.new(gd, db)
	var items := ItemFactory.new(gd)

	# FE owner (realm_index=1, tam_ma_resist_pct=0, Moc=0, no pen, no craft:beasts).
	var c := _make_owner(gd, db, 1, 80, {"hoa": 50.0})
	c.tu_vi = 500.0
	c.tam_ma = 0.0
	c.linh_thach = 5000
	var ledger := _setup_continent_ledger(db, c)
	var sh := StatSheet.build(c, gd, db, null)
	assert_near(sh.total("tam_ma_resist_pct"), 0.0, 1e-6, "tam_ma_resist_pct == 0")

	var b_low: String = _add_wild_beast(db, "Hỏa Miêu", 1, "lynx_tiger", ["lynx"], "hoa", {"elements": {"hoa": 50.0}, "variants": {}}, 3)
	var b1: String = _add_wild_beast(db, "Thanh Hạc", 1, "crane_raptor", ["crane", "bird"], "phong", {"elements": {}, "variants": {"phong": 60.0}}, 3)
	var b2: String = _add_wild_beast(db, "Kim Lang", 1, "wolf_hound", ["wolf"], "kim", {"elements": {"kim": 60.0}, "variants": {}}, 3)
	keeper.tame(c, b_low)
	keeper.tame(c, b1)
	keeper.tame(c, b2)
	db.get_record("people", b_low)["loyalty"] = 65
	db.get_record("people", b1)["loyalty"] = 75
	db.get_record("people", b1)["stage"] = 3
	db.get_record("people", b2)["loyalty"] = 80
	db.get_record("people", b2)["stage"] = 3

	# 1. loyalty=65 refuses bind_natal_beast in 0 seasons.
	var bind_low := keeper.bind_natal_beast(c, b_low)
	assert_false(bool(bind_low.ok), "loyalty 65 refuses bind_natal_beast")
	assert_eq(int(bind_low.seasons_spent), 0, "0 seasons on low-loyalty bind refusal")
	assert_eq(str(bind_low.reason), "loyalty_too_low", "reason == loyalty_too_low")

	# 2. loyalty=75 binds cleanly; 2nd active Natal bind refused; bond_years=16.0 -> 20.0% natal_bond_pct.
	var bind_ok := keeper.bind_natal_beast(c, b1)
	assert_true(bool(bind_ok.ok) and int(bind_ok.seasons_spent) == 1, "loyalty 75 binds Natal in 1 season")
	var rec1: Dictionary = db.get_record("people", b1)
	assert_true(bool(rec1.is_natal), "is_natal == true")
	assert_eq(keeper.loyalty_floor(c, rec1), 50, "Natal loyalty floor == 50")

	var bind_dup := keeper.bind_natal_beast(c, b2)
	assert_false(bool(bind_dup.ok) and int(bind_dup.seasons_spent) == 0, "2nd active Natal bind refused in 0 seasons")
	assert_eq(str(bind_dup.reason), "natal_slot_occupied", "reason == natal_slot_occupied")

	rec1["bond_years"] = 16.0
	assert_near(BeastKeeper.natal_bond_pct(gd, rec1), 20.0, 1e-4, "bond_years=16.0 -> natal_bond_pct == 20.0")

	# 3. Advance b1 to +1 CF (realm_index=2), then Peaceful Unbind -> +5 Heart Demon, 0 tu_vi loss.
	var cat_cf: String = db.add("items", items.material("yeu_dan", 4))
	db.get_record("items", cat_cf)["owner_id"] = c.id
	var mat_cf: String = db.add("items", items.material("linh_moc_tam", 2))
	db.get_record("items", mat_cf)["owner_id"] = c.id
	var adv_cf := keeper.advance_beast(c, sh, b1, [{"id": cat_cf, "qty": 4}, {"id": mat_cf, "qty": 2}], {"game_seed": 55, "season_index": 3, "roll_override": 0.0})
	assert_true(bool(adv_cf.ok) and bool(adv_cf.success), "Natal beast advances to +1 CF")
	assert_eq(int(rec1.realm_index), 2, "b1 is now +1 CF (realm_index == 2)")

	var unbind_r := keeper.unbind_natal_beast(c, sh, b1)
	assert_true(bool(unbind_r.ok) and int(unbind_r.seasons_spent) == 1, "Peaceful Unbinding succeeds in 1 season")
	assert_false(bool(rec1.is_natal), "is_natal cleared")
	assert_near(float(rec1.bond_years), 0.0, 1e-9, "bond_years reset to 0")
	assert_eq(str(rec1.owner_id), c.id, "beast stays owned after Peaceful Unbinding")
	assert_near(c.tam_ma, 5.0, 1e-6, "Peaceful Unbinding adds exact +5 Heart Demon")
	assert_near(c.tu_vi, 500.0, 1e-6, "Peaceful Unbinding causes 0 tu_vi loss")

	# 4. Anti-exploit: bind 2nd FE beast as Natal and attempt +1 CF advancement -> REFUSED while 1st living +1 beast remains owned!
	assert_true(bool(keeper.bind_natal_beast(c, b2).ok), "b2 binds as new Natal beast")
	var cat2: String = db.add("items", items.material("yeu_dan", 6))
	db.get_record("items", cat2)["owner_id"] = c.id
	var stones_before_block: int = c.linh_thach
	var adv_blocked := keeper.advance_beast(c, sh, b2, [{"id": cat2, "qty": 6}], {"game_seed": 55, "season_index": 4, "roll_override": 0.0})
	assert_false(bool(adv_blocked.ok), "anti-exploit blocks 2nd beast's +1 advancement")
	assert_eq(str(adv_blocked.reason), "cross_realm_beast_cap", "reason == cross_realm_beast_cap")
	assert_eq(int(adv_blocked.seasons_spent), 0, "0 seasons on anti-exploit refusal")
	assert_eq(c.linh_thach, stones_before_block, "0 stones spent on anti-exploit refusal")
	assert_eq(int(db.get_record("items", cat2).qty), 6, "0 materials consumed on anti-exploit refusal")

	# 5. Violent Release on Natal beast b2 -> +15 Heart Demon, -10% current tu_vi bar (500 -> 450), level/stage untouched.
	var lv_before: int = c.level
	var st_before: int = c.stage
	var rel_nat := keeper.release_beast(c, sh, b2)
	assert_true(bool(rel_nat.ok) and bool(rel_nat.was_natal), "Violent Release executed")
	assert_eq(int(rel_nat.seasons_spent), 0, "Violent Release costs 0 seasons")
	assert_false(c.beasts.has(b2), "b2 removed from c.beasts")
	assert_eq(str(db.get_record("people", b2).owner_id), "", "b2 owner_id cleared")
	assert_false(bool(db.get_record("people", b2).is_natal), "b2 is_natal cleared")
	assert_near(c.tam_ma, 20.0, 1e-6, "Violent Release adds exact +15 Heart Demon (5 + 15 = 20)")
	assert_near(c.tu_vi, 450.0, 1e-6, "Violent Release removes 10% current tu_vi bar (500 -> 450)")
	assert_eq(c.level, lv_before, "Violent Release never drops level")
	assert_eq(c.stage, st_before, "Violent Release never drops stage")

	# 6. Non-Natal release on b1 -> 0 Heart Demon, 0 tu_vi loss.
	var rel_non := keeper.release_beast(c, sh, b1)
	assert_true(bool(rel_non.ok) and not bool(rel_non.was_natal), "Non-Natal release executed")
	assert_near(c.tam_ma, 20.0, 1e-6, "Non-Natal release adds 0 Heart Demon")
	assert_near(c.tu_vi, 450.0, 1e-6, "Non-Natal release causes 0 tu_vi loss")

	# 7. Lethal Death on a Natal beast at tu_vi=0.0 -> +15 Heart Demon, tu_vi stays 0.0, level/stage untouched.
	db.get_record("people", b_low)["loyalty"] = 80
	assert_true(bool(keeper.bind_natal_beast(c, b_low).ok), "bind b_low for lethal death check")
	c.tu_vi = 0.0
	var death_r := keeper.on_beast_death(c, sh, b_low, "old_age")
	assert_true(bool(death_r.ok) and bool(death_r.was_natal), "Lethal Severance triggered")
	assert_false(bool(db.get_record("people", b_low).alive), "beast marked dead")
	assert_near(c.tam_ma, 35.0, 1e-6, "Lethal Death adds exact +15 Heart Demon (20 + 15 = 35)")
	assert_near(c.tu_vi, 0.0, 1e-9, "tu_vi clamped at 0.0")
	assert_eq(c.level, lv_before, "Lethal Death never drops level")
	assert_eq(c.stage, st_before, "Lethal Death never drops stage")

	# 8. tend_beast: FE beast (beast_feed_season=10 -> tend_cost=5), injured_seasons=4, loyalty=55.
	var b_inj: String = _add_wild_beast(db, "Thương Lang", 1, "wolf_hound", ["wolf"], "kim")
	keeper.tame(c, b_inj)
	var rec_i: Dictionary = db.get_record("people", b_inj)
	rec_i["injured_seasons"] = 4
	rec_i["loyalty"] = 55
	assert_eq(keeper.beast_feed_season(c, rec_i), 10, "FE same-realm beast_feed_season == 10")
	assert_eq(keeper.tend_cost(c, rec_i), 5, "tend_cost == 5 LT")

	# Insufficient purse refuses in 0 seasons.
	c.linh_thach = 4
	var tend_short := keeper.tend_beast(c, b_inj)
	assert_false(bool(tend_short.ok) and int(tend_short.seasons_spent) == 0, "short purse refuses tend_beast")
	assert_eq(c.linh_thach, 4, "0 stones spent on short purse")

	# Sufficient purse burns 5 LT (craft_fuel), heals injured_seasons=0, raises loyalty 55 -> 70.
	c.linh_thach = 20
	var tend_ok := keeper.tend_beast(c, b_inj)
	assert_true(bool(tend_ok.ok) and int(tend_ok.seasons_spent) == 1, "tend_beast succeeds in 1 season")
	assert_eq(int(tend_ok.cost), 5, "tend_beast burned 5 LT")
	assert_eq(c.linh_thach, 15, "purse deducted 20 -> 15")
	assert_eq(int(rec_i.injured_seasons), 0, "injured_seasons cleared to 0")
	assert_eq(int(rec_i.loyalty), 70, "loyalty raised 55 -> 70")

	# Calling tend_beast again once healthy and loyalty >= 70 refuses in 0 seasons.
	var tend_again := keeper.tend_beast(c, b_inj)
	assert_false(bool(tend_again.ok) and int(tend_again.seasons_spent) == 0, "already healthy/loyal refuses tend_beast")
	assert_eq(str(tend_again.reason), "already_healthy", "reason == already_healthy")
	assert_eq(c.linh_thach, 15, "0 stones spent on already_healthy refusal")
	assert_near(float(ledger.season_check().gap), 0.0, 1e-6, "Formula H conservation intact after tend_beast")


# --- AC-4: Mount Travel Speed, StatSheet Phase 8, Juvenile Maturation, Cap #17, & Perf ------

func test_ac4_mount_travel_speed_stat_sheet_phase8_cap17_maturation_and_perf() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	var keeper := BeastKeeper.new(gd, db)
	var items := ItemFactory.new(gd)

	# CF owner with QR horse ("mount", +15%) and CF crane ("mount", +35%), both Benched for combat.
	var c := _make_owner(gd, db, 2, 70, {"hoa": 50.0})
	var horse_id: String = _add_wild_beast(db, "Hồng Tông", 0, "spirit_steed", ["horse", "mount"], "tho")
	var crane_id: String = _add_wild_beast(db, "Thanh Hạc", 2, "crane_raptor", ["crane", "bird", "mount"], "phong")
	keeper.tame(c, horse_id)
	keeper.tame(c, crane_id)
	var horse: Dictionary = db.get_record("people", horse_id)
	var crane: Dictionary = db.get_record("people", crane_id)
	horse["active_in_combat"] = false
	crane["active_in_combat"] = false

	# Healthy & loyal: non-stacking +35% from CF crane (even when Benched).
	var sh1 := StatSheet.build(c, gd, db, null)
	assert_near(sh1.total("travel_speed_pct"), 35.0, 1e-6, "AC-SB-06: highest loyal uninjured Benched mount grants +35% non-stacking")
	var mb1: Breakdown = BeastKeeper.mount_bonus_breakdown(c, gd, db)
	assert_near(mb1.total, 35.0, 1e-6, "mount_bonus_breakdown == 35.0")
	assert_true(str(sh1.sources("travel_speed_pct")).contains("Thanh Hạc"), "StatSheet source names active mount")

	# Injured crane -> falls back cleanly to QR horse (+15%).
	crane["injured_seasons"] = 1
	var sh2 := StatSheet.build(c, gd, db, null)
	assert_near(sh2.total("travel_speed_pct"), 15.0, 1e-6, "injured primary mount falls back to +15%")

	# Healed crane, disobedient (loyalty 20 < 30) -> falls back cleanly to +15%.
	crane["injured_seasons"] = 0
	crane["loyalty"] = 20
	var sh3 := StatSheet.build(c, gd, db, null)
	assert_near(sh3.total("travel_speed_pct"), 15.0, 1e-6, "disobedient primary mount falls back to +15%")

	# Capability #17 adds bonus_slots = -1.0 (while preserving Cap #13 talisman_keep_pct = 30.0).
	c.grant_capability(17)
	c.grant_capability(13)
	var sh_cap := StatSheet.build(c, gd, db, null)
	assert_near(sh_cap.total("bonus_slots"), -1.0, 1e-6, "Cap #17 emits bonus_slots == -1.0")
	assert_near(sh_cap.total("talisman_keep_pct"), 30.0, 1e-6, "Cap #13 talisman_keep_pct preserved")
	var sh_num := StatSheet.build_numeric(c, gd, db, null)
	assert_near(sh_num.total("bonus_slots"), -1.0, 1e-6, "build_numeric preserves Cap #17 bonus_slots == -1.0")

	# Juvenile mount maturation: hatched crane_raptor lacks "mount" at stage 0, gains "mount" ONCE at stage 1.
	var j_owner := _make_owner(gd, db, 1, 80, {"moc": 50.0})
	j_owner.linh_thach = 5000
	var sh_j := StatSheet.build(j_owner, gd, db, null)
	var crane_egg_id: String = db.add("items", items.beast_egg("crane_raptor", 1, {"owner_id": j_owner.id}))
	var hatch_c := keeper.hatch_beast(j_owner, sh_j, crane_egg_id)
	assert_true(bool(hatch_c.ok), "hatched juvenile crane_raptor")
	var j_crane: Dictionary = db.get_record("people", str(hatch_c.beast_id))
	assert_false(Array(j_crane.tags).has("mount"), "juvenile crane_raptor lacks 'mount' at stage 0")
	assert_near(StatSheet.build(j_owner, gd, db, null).total("travel_speed_pct"), 0.0, 1e-6, "no mount speed at stage 0")

	var prom1: Dictionary = BeastKeeper.apply_beast_tu_vi(gd, j_crane, 100.0)
	assert_eq(int(prom1.curr_stage), 1, "promoted to stage 1")
	assert_true(bool(prom1.mount_unlocked), "crane_raptor unlocked 'mount' at stage 1")
	assert_eq(Array(j_crane.tags).count("mount"), 1, "'mount' added exactly once")
	assert_near(StatSheet.build(j_owner, gd, db, null).total("travel_speed_pct"), 15.0, 1e-6, "mature QR crane grants +15% travel_speed_pct")

	var prom2: Dictionary = BeastKeeper.apply_beast_tu_vi(gd, j_crane, 100.0)
	assert_false(bool(prom2.mount_unlocked), "stage 2 does not re-unlock 'mount'")
	assert_eq(Array(j_crane.tags).count("mount"), 1, "'mount' never duplicated")

	# Hatched QR wolf_hound lacks "mount" at realm 0, gains "mount" ONCE on advancing to realm 1.
	var wolf_egg_id: String = db.add("items", items.beast_egg("wolf_hound", 1, {"owner_id": j_owner.id}))
	var hatch_w := keeper.hatch_beast(j_owner, sh_j, wolf_egg_id)
	assert_true(bool(hatch_w.ok), "hatched juvenile QR wolf_hound")
	var w_id: String = str(hatch_w.beast_id)
	var j_wolf: Dictionary = db.get_record("people", w_id)
	assert_false(Array(j_wolf.tags).has("mount"), "QR wolf_hound lacks 'mount'")
	j_wolf["stage"] = 3
	var cat_w: String = db.add("items", items.material("yeu_dan", 2))
	db.get_record("items", cat_w)["owner_id"] = j_owner.id
	var adv_w := keeper.advance_beast(j_owner, sh_j, w_id, [{"id": cat_w, "qty": 2}], {"game_seed": 33, "season_index": 2, "roll_override": 0.0})
	assert_true(bool(adv_w.ok) and bool(adv_w.success), "QR wolf_hound advances to FE")
	assert_true(bool(adv_w.mount_unlocked), "FE wolf_hound unlocks 'mount' on realm 1")
	assert_eq(Array(j_wolf.tags).count("mount"), 1, "wolf_hound has 'mount' exactly once")
	assert_near(StatSheet.build(j_owner, gd, db, null).total("travel_speed_pct"), 25.0, 1e-6, "FE wolf_hound (+25%) supersedes QR crane (+15%)")

	# Hatched spirit_steed carries "mount" immediately at hatch.
	var steed_egg_id: String = db.add("items", items.beast_egg("spirit_steed", 1, {"owner_id": j_owner.id}))
	var hatch_s := keeper.hatch_beast(j_owner, sh_j, steed_egg_id)
	assert_true(bool(hatch_s.ok), "hatched spirit_steed")
	assert_true(Array(db.get_record("people", str(hatch_s.beast_id)).tags).has("mount"), "spirit_steed has 'mount' from hatch")

	# Performance guardrail: StatSheet.build() average < 0.5 ms per character (ADR-0013).
	var tree := TestFixtures.tree()
	# Warm up caches once.
	StatSheet.build(c, gd, db, tree)
	var iters: int = 200
	var t0: int = Time.get_ticks_usec()
	for _i in iters:
		StatSheet.build(c, gd, db, tree)
	var avg_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0 / float(iters)
	if OS.get_environment("DAO_PERF_GATES") == "1":
		assert_true(avg_ms < 0.5, "StatSheet.build() average %.4f ms < 0.5 ms guardrail" % avg_ms)


func test_ac1_ac2_ac4_keyed_rng_cap17_autobench_cross_realm_mount_and_breakdowns() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	var keeper := BeastKeeper.new(gd, db)
	var items := ItemFactory.new(gd)

	# 1. Keyed RNG determinism on try_tame (no roll_override): identical keys yield identical roll.
	var c := _make_owner(gd, db, 1, 70, {"moc": 60.0})
	c.grant_capability(17)
	var sh := StatSheet.build(c, gd, db, null)
	var b1: String = _add_wild_beast(db, "Thanh Hạc", 1, "crane_raptor", ["crane", "bird"], "phong")
	var b2: String = _add_wild_beast(db, "Bạch Lang", 1, "wolf_hound", ["wolf"], "kim")
	var k1: String = BeastKeeper.tame_stream_key(777, 4, 1234, b1)
	var expected_roll: float = RngUtils.keyed_rng(k1).randf()
	var r_det := keeper.try_tame(c, sh, null, b1, {"game_seed": 777, "season_index": 4, "fight_seed": 1234})
	assert_near(float(r_det.roll), expected_roll, 1e-12, "try_tame uses exact RngUtils.keyed_rng stream")

	# 2. Cap #17 Blind-ambush auto-bench: 1st companion active, 2nd tamed & 3rd hatched auto-benched.
	if not bool(r_det.tamed):
		keeper.tame(c, b1)
	assert_true(bool(db.get_record("people", b1).active_in_combat), "1st beast active under Cap #17")
	var r_b2 := keeper.try_tame(c, sh, null, b2, {"game_seed": 777, "season_index": 4, "event_id": "ev_2", "roll_override": 0.0})
	assert_true(bool(r_b2.tamed) and bool(r_b2.auto_benched), "2nd tamed beast auto-benched under Cap #17")
	assert_false(bool(db.get_record("people", b2).active_in_combat), "2nd beast active_in_combat == false")

	# 3. Cross-realm (+1) mount requires loyalty >= 60 (falls back at 55, activates at 60).
	var mount_c := _make_owner(gd, db, 1, 80, {"hoa": 50.0})
	var qr_horse: String = _add_wild_beast(db, "Linh Mã", 0, "spirit_steed", ["horse", "mount"], "tho")
	var cf_crane: String = _add_wild_beast(db, "Đạp Vân Hạc", 2, "crane_raptor", ["crane", "bird", "mount"], "phong")
	keeper.tame(mount_c, qr_horse)
	keeper.tame(mount_c, cf_crane)
	db.get_record("people", cf_crane)["loyalty"] = 55
	assert_near(StatSheet.build(mount_c, gd, db, null).total("travel_speed_pct"), 15.0, 1e-6, "+1 mount at loyalty 55 (< 60) falls back to +15%")
	db.get_record("people", cf_crane)["loyalty"] = 60
	assert_near(StatSheet.build(mount_c, gd, db, null).total("travel_speed_pct"), 35.0, 1e-6, "+1 mount at loyalty 60 activates +35%")

	# 4. feed_cost_breakdown & feed_cut F4 example check: CF (+1) on FE owner, Moc=60, pen=4, craft:beasts=true -> 116 LT.
	var f4_c := _make_owner(gd, db, 1, 60, {"moc": 60.0})
	f4_c.npc_traits = {"calling": "beast_tamer"}
	_setup_abode_pen(db, f4_c.id, "l_home", 4)
	var cf_b: Dictionary = {"realm_index": 2}
	assert_near(keeper.feed_cut_raw(f4_c), 0.47, 1e-6, "F4 example: feed_cut_raw == 0.47")
	assert_near(keeper.feed_cut(f4_c), 0.45 * 0.47 / 0.92, 1e-6, "F4 example: feed_cut == 0.2299")
	var fb: Breakdown = keeper.feed_cost_breakdown(f4_c, cf_b)
	assert_eq(keeper.beast_feed_season(f4_c, cf_b), 116, "F4 example: CF (+1) beast_feed_season == 116 LT")
	assert_near(fb.total, 116.0, 1e-6, "feed_cost_breakdown total matches beast_feed_season (116)")
	assert_eq(keeper.tend_cost(f4_c, cf_b), 58, "F4 example: tend_cost == 58 LT")

	# 5. Hatched lynx_tiger & cattle_turtle gain "mount" once on reaching realm_index 1.
	var mat_owner := _make_owner(gd, db, 1, 120, {"tho": 50.0, "kim": 50.0})
	mat_owner.linh_thach = 5000
	var sh_m := StatSheet.build(mat_owner, gd, db, null)
	for fam_id in ["lynx_tiger", "cattle_turtle"]:
		var eid: String = db.add("items", items.beast_egg(fam_id, 1, {"owner_id": mat_owner.id}))
		var hr := keeper.hatch_beast(mat_owner, sh_m, eid)
		assert_true(bool(hr.ok), "hatched %s" % fam_id)
		var bid_m: String = str(hr.beast_id)
		var b_rec: Dictionary = db.get_record("people", bid_m)
		assert_false(Array(b_rec.tags).has("mount"), "QR %s lacks mount" % fam_id)
		b_rec["stage"] = 3
		var c_mat: String = db.add("items", items.material("yeu_dan", 2))
		db.get_record("items", c_mat)["owner_id"] = mat_owner.id
		var ar := keeper.advance_beast(mat_owner, sh_m, bid_m, [{"id": c_mat, "qty": 2}], {"game_seed": 99, "season_index": 1, "roll_override": 0.0})
		assert_true(bool(ar.ok) and bool(ar.success) and bool(ar.mount_unlocked), "FE %s unlocks mount on realm 1" % fam_id)
		assert_eq(Array(b_rec.tags).count("mount"), 1, "%s has mount exactly once" % fam_id)


# --- QueryCompanions Edge Cases (beasts_mount_view, _beasts_pen_view, _beasts_cache_key) ---

func test_query_companions_beasts_mount_view_priority_tie_breaking_and_exclusions() -> void:
	var gd: GameData = game_data()
	var db := WorldDB.new()
	var keeper := BeastKeeper.new(gd, db)
	var c: Character = _make_owner(gd, db, 2, 120, {"hoa": 50.0})
	c.grant_capability(16)

	# Empty mounts -> zeroed DTO.
	var mv_empty: Dictionary = _QueryCompanions.beasts_mount_view(gd, db, c)
	assert_eq(str(mv_empty.active_id), "", "no mounts -> empty active_id")
	assert_eq(int(mv_empty.bonus_pct), 0, "no mounts -> bonus_pct == 0")
	assert_eq(str(mv_empty.fallback_id), "", "no mounts -> empty fallback_id")

	# Seed eligible & excluded beasts on owner (realm 2).
	var b_high_inj: String = _add_wild_beast(db, "Thương Hạc", 3, "crane_raptor", ["crane", "mount"], "phong", {}, 2)
	var b_high_dis: String = _add_wild_beast(db, "Ngạo Hạc", 3, "crane_raptor", ["crane", "mount"], "phong", {}, 2)
	var b_no_tag: String = _add_wild_beast(db, "Thiết Hổ", 2, "lynx_tiger", ["tiger"], "kim", {}, 3)
	var b_dead: String = _add_wild_beast(db, "Vong Mã", 2, "spirit_steed", ["horse", "mount"], "tho", {}, 3)
	var b_stage2: String = _add_wild_beast(db, "Thanh Mã", 1, "spirit_steed", ["horse", "mount"], "tho", {}, 2)
	var b_stage1_a: String = _add_wild_beast(db, "Bạch Mã Giáp", 1, "spirit_steed", ["horse", "mount"], "tho", {}, 1)
	var b_stage1_b: String = _add_wild_beast(db, "Bạch Mã Ất", 1, "spirit_steed", ["horse", "mount"], "tho", {}, 1)

	for bid in [b_high_inj, b_high_dis, b_no_tag, b_dead, b_stage2, b_stage1_a, b_stage1_b]:
		var rec: Dictionary = db.get_record("people", bid)
		rec["owner_id"] = c.id
		rec["loyalty"] = 80
		c.beasts.append(bid)

	db.get_record("people", b_high_inj)["injured_seasons"] = 1
	db.get_record("people", b_high_dis)["loyalty"] = 55   # +1 cross-realm requires loyalty >= 60
	db.get_record("people", b_dead)["alive"] = false
	db.get_record("people", b_stage2)["nickname"] = "Phong Tốc"

	var id_lo: String = b_stage1_a if b_stage1_a < b_stage1_b else b_stage1_b
	var id_hi: String = b_stage1_b if b_stage1_a < b_stage1_b else b_stage1_a

	# Stage-2 realm-1 mount beats stage-1 ties; injured, disloyal (+1 < 60), dead, and non-mount all excluded.
	var mv1: Dictionary = _QueryCompanions.beasts_mount_view(gd, db, c)
	assert_eq(str(mv1.active_id), b_stage2, "stage 2 wins realm-1 tiebreak over stage 1")
	assert_eq(str(mv1.active_name), "Phong Tốc", "active_name prefers nickname")
	assert_eq(int(mv1.bonus_pct), 25, "realm 1 mount grants +25%")
	assert_eq(str(mv1.fallback_id), id_lo, "same realm & stage tiebreak picks ascending id")
	assert_eq(int(mv1.fallback_pct), 25, "fallback grants +25%")

	# Raising +1 cross-realm mount loyalty 55 -> 60 promotes it to active (+45%), pushing b_stage2 to fallback.
	db.get_record("people", b_high_dis)["loyalty"] = 60
	var mv2: Dictionary = _QueryCompanions.beasts_mount_view(gd, db, c)
	assert_eq(str(mv2.active_id), b_high_dis, "+1 mount at loyalty 60 takes active priority")
	assert_eq(int(mv2.bonus_pct), 45, "realm 3 mount grants +45%")
	assert_eq(str(mv2.fallback_id), b_stage2, "previous active becomes fallback")
	assert_eq(int(mv2.fallback_pct), 25)

	# Disloyal same-realm (< 30) excluded; remaining identical realm/stage mounts tie-break strictly by ascending id.
	db.get_record("people", b_high_dis)["injured_seasons"] = 2
	db.get_record("people", b_stage2)["loyalty"] = 29
	var mv3: Dictionary = _QueryCompanions.beasts_mount_view(gd, db, c)
	assert_eq(str(mv3.active_id), id_lo, "pure id-ascending tiebreak picks lower id as active")
	assert_eq(str(mv3.fallback_id), id_hi, "pure id-ascending tiebreak picks higher id as fallback")
	assert_eq(int(mv3.bonus_pct), 25)
	assert_true(keeper != null, "keeper reference valid")


func test_query_companions_beasts_pen_view_dormant_fading_home_and_away_active_states() -> void:
	var gd: GameData = game_data()
	var db := WorldDB.new()
	var c: Character = _make_owner(gd, db, 1, 60, {"moc": 50.0})

	# 1. No home / no pen -> "none".
	c.home_id = ""
	var pv_none: Dictionary = _QueryCompanions._beasts_pen_view(gd, db, c)
	assert_eq(str(pv_none.state), "none", "no home -> state == 'none'")
	assert_eq(int(pv_none.level), 0)
	assert_false(bool(pv_none.has_active_pen))

	# 2. Active grade-2 abode & pen at home -> "home".
	c.home_id = "l_home"
	c.location_id = "l_home"
	_setup_abode_pen(db, c.id, "l_home", 3)
	var pv_home: Dictionary = _QueryCompanions._beasts_pen_view(gd, db, c)
	assert_eq(str(pv_home.state), "home", "at home with paid pen -> state == 'home'")
	assert_eq(int(pv_home.level), 3)
	assert_eq(int(pv_home.pen_eff_here), 3)
	assert_true(bool(pv_home.has_active_pen))
	assert_eq(int(pv_home.unpaid), 0)

	# 3. Travel away from home -> "away_active" (pen_eff_here == 0, has_active_pen == true).
	c.location_id = "l_away"
	var pv_away: Dictionary = _QueryCompanions._beasts_pen_view(gd, db, c)
	assert_eq(str(pv_away.state), "away_active", "away from home with active pen -> state == 'away_active'")
	assert_eq(int(pv_away.pen_eff_here), 0, "away pen_eff_here == 0")
	assert_true(bool(pv_away.has_active_pen), "away has_active_pen stays true")

	# 4. Pen unpaid > 0 -> "fading".
	c.location_id = "l_home"
	var home_rec: Dictionary = db.get_record("places", "l_home")
	var pen_entry: Dictionary = home_rec.qi.layer1[c.id][BeastKeeper.PEN_WORK_ID]
	pen_entry["unpaid"] = 2
	var pv_fade_pen: Dictionary = _QueryCompanions._beasts_pen_view(gd, db, c)
	assert_eq(str(pv_fade_pen.state), "fading", "pen unpaid > 0 -> state == 'fading'")
	assert_eq(int(pv_fade_pen.unpaid), 2)

	# 5. Pen paid (unpaid == 0) but grade-2 abode unpaid > 0 -> "fading"; grade-1 abode unpaid > 0 stays "home".
	pen_entry["unpaid"] = 0
	home_rec.qi.abode["unpaid"] = 1
	home_rec.qi.abode["grade"] = 2
	var pv_fade_abode: Dictionary = _QueryCompanions._beasts_pen_view(gd, db, c)
	assert_eq(str(pv_fade_abode.state), "fading", "grade-2 abode unpaid > 0 -> state == 'fading'")
	home_rec.qi.abode["grade"] = 1
	var pv_g1_ok: Dictionary = _QueryCompanions._beasts_pen_view(gd, db, c)
	assert_eq(str(pv_g1_ok.state), "home", "grade-1 abode unpaid does not mark pen fading")

	# 6. Pen key listed in abode.dormant -> "dormant".
	home_rec.qi.abode["grade"] = 2
	home_rec.qi.abode["unpaid"] = 0
	home_rec.qi.abode["dormant"] = [BeastKeeper.PEN_KEY]
	var pv_dorm_key: Dictionary = _QueryCompanions._beasts_pen_view(gd, db, c)
	assert_eq(str(pv_dorm_key.state), "dormant", "PEN_KEY in dormant -> state == 'dormant'")
	assert_eq(int(pv_dorm_key.pen_eff_here), 0)
	assert_false(bool(pv_dorm_key.has_active_pen))

	# 7. Missing/abandoned home_rec with intact layer1 pen -> "dormant"; left == true -> "none".
	home_rec.qi.erase("abode")
	var pv_dorm_nohome: Dictionary = _QueryCompanions._beasts_pen_view(gd, db, c)
	assert_eq(str(pv_dorm_nohome.state), "dormant", "empty home_rec with layer1 pen -> state == 'dormant'")
	pen_entry["left"] = true
	var pv_left: Dictionary = _QueryCompanions._beasts_pen_view(gd, db, c)
	assert_eq(str(pv_left.state), "none", "left pen -> state == 'none'")


func test_query_companions_beasts_cache_key_invalidation_on_beast_state_changes() -> void:
	var s: GameSession = TestFixtures.minimal_session(7401)
	var c: Character = s.player
	c.realm_index = 1
	c.thien_phu["than_hon"] = 60
	var bid: String = _add_wild_beast(s.db, "Huyền Ưng", 1, "crane_raptor", ["crane", "bird", "mount"], "phong")
	assert_true(bool(s.beasts.tame(c, bid).ok), "tamed beast on minimal_session")
	s.sync_player()

	var before_digest: String = TestFixtures.state_digest(s)
	var before_rng: int = s.rng.state
	var snap0: Dictionary = GameQuery.beasts(s)
	assert_eq(TestFixtures.state_digest(s), before_digest, "GameQuery.beasts leaves state bit-identical")
	assert_eq(s.rng.state, before_rng, "GameQuery.beasts draws 0 RNG")
	var k0: Array = _QueryCompanions._beasts_cache_key(s)
	assert_eq(_QueryCompanions._beasts_cache_key(s), k0, "cache key is deterministic when unchanged")

	var rec: Dictionary = s.db.get_record("people", bid)
	var rev_fixed: int = s.state_revision

	# Mutate beast fields WITHOUT bumping s.state_revision and assert cache key + live query invalidate.
	rec["loyalty"] = 62
	var k_loy: Array = _QueryCompanions._beasts_cache_key(s)
	assert_true(k_loy != k0, "loyalty mutation invalidates _beasts_cache_key")
	assert_eq(int((Array(GameQuery.beasts(s).beasts)[0] as Dictionary).loyalty), 62, "beasts cache refreshes on loyalty change")

	rec["injured_seasons"] = 2
	var k_inj: Array = _QueryCompanions._beasts_cache_key(s)
	assert_true(k_inj != k_loy, "injured_seasons mutation invalidates _beasts_cache_key")
	assert_eq(int((Array(GameQuery.beasts(s).beasts)[0] as Dictionary).injured_seasons), 2, "beasts cache refreshes on injury")

	rec["active_in_combat"] = false
	var k_act: Array = _QueryCompanions._beasts_cache_key(s)
	assert_true(k_act != k_inj, "active_in_combat toggle invalidates _beasts_cache_key")
	assert_false(bool((Array(GameQuery.beasts(s).beasts)[0] as Dictionary).active_in_combat), "beasts cache refreshes on active_in_combat toggle")

	rec["nickname"] = "Lôi Ưng"
	var k_nick: Array = _QueryCompanions._beasts_cache_key(s)
	assert_true(k_nick != k_act, "nickname edit invalidates _beasts_cache_key")
	assert_eq(str((Array(GameQuery.beasts(s).beasts)[0] as Dictionary).nickname), "Lôi Ưng", "beasts cache refreshes on nickname change")

	rec["tu_vi"] = 42.5
	var k_tv: Array = _QueryCompanions._beasts_cache_key(s)
	assert_true(k_tv != k_nick, "tu_vi change invalidates _beasts_cache_key")

	rec["advance_insight_pp"] = 15.0
	var k_ins: Array = _QueryCompanions._beasts_cache_key(s)
	assert_true(k_ins != k_tv, "advance_insight_pp change invalidates _beasts_cache_key")

	rec["is_natal"] = true
	rec["bond_years"] = 4.0
	var k_nat: Array = _QueryCompanions._beasts_cache_key(s)
	assert_true(k_nat != k_ins, "is_natal / bond_years change invalidates _beasts_cache_key")

	# Colony state mutations also invalidate _beasts_cache_key.
	c.insect_colonies.append({
		"id": "col_test_1",
		"species_id": "thiet_khai",
		"tier": 1,
		"count": 10,
		"mode": "maintain",
		"deploy_count": 5,
		"breed_target": 10,
		"diet_credit": 0.0,
		"stone_substitute": false,
		"sovereign": false,
		"dormant_seasons": 0,
		"prepaid_feed_lt": 0,
		"hatched_this_season": false,
		"evolved_this_season": false,
		"heirloom_locked": false,
		"evolve_insight_pp": 0.0,
	})
	var k_col1: Array = _QueryCompanions._beasts_cache_key(s)
	assert_true(k_col1 != k_nat, "adding insect colony invalidates _beasts_cache_key")
	(c.insect_colonies[0] as Dictionary)["mode"] = "breed"
	var k_col2: Array = _QueryCompanions._beasts_cache_key(s)
	assert_true(k_col2 != k_col1, "colony mode change invalidates _beasts_cache_key")
	(c.insect_colonies[0] as Dictionary)["dormant_seasons"] = 3
	var k_col3: Array = _QueryCompanions._beasts_cache_key(s)
	assert_true(k_col3 != k_col2, "colony dormant_seasons change invalidates _beasts_cache_key")

	assert_eq(s.state_revision, rev_fixed, "invalidation worked without bumping state_revision")
	assert_true(snap0.has("beasts"), "initial snapshot populated")
	s.shutdown()

