extends DaoTestSuite
## M1 Artifact Refining Story 004 (m1-ar-004):
## AC-1: Personal Tier Raising (bt-fisher-sword T1->T2), permanent bound: true across owner death,
##       safe failure, rho_fuel_k == 0.0, and refusals (0/0 jewellery, Tier 4, base == null).
## AC-2: Option A Master Refiner Commission, player-excluded seat_holder_realm_index, T3->T4 L_master=7/8/9,
##       and W4 Closed / Embargoed / Hostile-Sect refusal gates (vs. unaffected Personal Tier Raising).
## AC-3: Affix Tempering Modes A & B on rolled weapons & jewellery, Tier-0 grade_cap refusal,
##       live-capped eff(khi_van)=150 control-verified crit-disabled proof, and exhausted custom pool.
## Spec: design/gdd/artifact-refining.md (Rules 7, 8, 10, Formulas F5, F6, AC-AR-10, AC-AR-12, W4).


func _make_char(opts: Dictionary = {}) -> Character:
	var c := Character.new()
	c.id = str(opts.get("id", "p1"))
	c.name = str(opts.get("name", "Refiner"))
	c.birth_mode = str(opts.get("birth_mode", "thien_dinh"))
	c.realm_index = int(opts.get("realm_index", 2))
	c.linh_thach = int(opts.get("linh_thach", 500000))
	c.thien_phu = {
		"ngo_tinh": int(opts.get("ngo_tinh", 50)),
		"khi_van": int(opts.get("khi_van", 50)),
	}
	c.linh_can = LinhCan.new()
	var elems: Dictionary = opts.get("elements", {})
	for e in elems:
		c.linh_can.elements[str(e)] = float(elems[e])
	var skill_lv: int = int(opts.get("luyen_khi", 4))
	c.skills = {"luyen_khi": {"level": skill_lv, "xp": float(opts.get("luyen_khi_xp", 0.0))}}
	c.home_id = str(opts.get("home_id", ""))
	c.location_id = str(opts.get("location_id", c.home_id))
	c.sect_id = str(opts.get("sect_id", ""))
	c.season_time_used = float(opts.get("season_time_used", 0.0))
	if opts.has("npc_traits"):
		c.npc_traits = (opts["npc_traits"] as Dictionary).duplicate(true)
	return c


func _add_mat(
	db: WorldDB,
	items: ItemFactory,
	owner_id: String,
	tpl: String,
	qty: int,
	id_override: String = "",
	origin_market: String = ""
) -> String:
	var rec: Dictionary = items.material(tpl, qty)
	rec["owner_id"] = owner_id
	if origin_market != "":
		rec["origin_market"] = origin_market
	if id_override != "":
		rec["id"] = id_override
		db.put("items", rec)
		return id_override
	return db.add("items", rec)


func _abode_place(place_id: String, owner_id: String, grade: int, furnace_lv: int) -> Dictionary:
	return {
		"id": place_id,
		"name": "Home Abode",
		"kind": "abode",
		"owner_id": owner_id,
		"market": true,
		"qi": {
			"shares": {},
			"layer1": {
				owner_id: {
					"earth_fire_furnace": {"level": furnace_lv, "unpaid": 0, "element": ""},
				},
			},
			"abode": {
				"owner": owner_id,
				"grade": grade,
				"unpaid": 0,
				"pending": 0,
				"state": "open",
				"order": ["w:earth_fire_furnace"],
				"dormant": [],
			},
		},
	}


func _seat_with_forge(
	db: WorldDB,
	place_id: String,
	prov_id: String,
	forge_lv: int,
	opts: Dictionary = {}
) -> Dictionary:
	var place := {
		"id": place_id,
		"name": str(opts.get("name", "Forge Seat")),
		"kind": str(opts.get("kind", "great_seat")),
		"province_id": prov_id,
		"market": bool(opts.get("market", true)),
	}
	if opts.has("holder"):
		place["holder"] = str(opts["holder"])
	if opts.has("sect_id"):
		place["sect_id"] = str(opts["sect_id"])
	if opts.has("region_id"):
		place["region_id"] = str(opts["region_id"])
	if opts.has("closed"):
		place["closed"] = bool(opts["closed"])
	if opts.has("embargoed"):
		place["embargoed"] = bool(opts["embargoed"])
	db.put("places", place)

	var buildings: Array = []
	if forge_lv > 0:
		buildings.append({
			"id": 1,
			"kind": "artifact_forge",
			"level": forge_lv,
			"target": forge_lv,
			"state": str(opts.get("building_state", "active")),
			"left": 0,
			"unpaid": 0,
			"element": "",
		})
	db.put(Provinces.TABLE, {
		"id": prov_id,
		"kind": "settlement",
		"seat_place": place_id,
		"places": [place_id],
		"buildings": buildings,
		"region_id": str(opts.get("region_id", "")),
	})
	return place


func _find_roll_seed(chance_pp: float, want_success: bool) -> int:
	for seed_v in range(1, 5000):
		var r := RandomNumberGenerator.new()
		r.seed = seed_v
		var roll: float = r.randf() * 100.0
		if want_success and roll < chance_pp:
			return seed_v
		if (not want_success) and roll >= chance_pp:
			return seed_v
	return -1


# --- AC-1: Personal Tier Raising, permanent bound across death, safe failure, & refusals -------

func test_ac1_personal_tier_raise_permanent_bound_death_safe_failure_and_refusals() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	var items := ItemFactory.new(gd)
	var ref := Refinery.new(gd, db, items)
	var market := Market.new(gd, db, items)

	# Core Formation refiner (L=4, Hoa=60, home furnace L2 -> fuel_cut = 17.78%)
	db.put("places", _abode_place("home_ac1", "p_ac1", 3, 2))
	var c := _make_char({
		"id": "p_ac1",
		"realm_index": 2,
		"luyen_khi": 4,
		"ngo_tinh": 50,
		"elements": {"kim": 40.0, "hoa": 60.0},
		"home_id": "home_ac1",
		"location_id": "home_ac1",
		"linh_thach": 50000,
	})
	var sh := StatSheet.build(c, gd, db, null)

	# Equipped Tier 1 unique sword bt-fisher-sword (base=phi_kiem, base_value=20, grade=2, power_mult=1.7, element=thuy)
	var sword: Dictionary = items.named_artifact("bt-fisher-sword", 1, db)
	assert_false(sword.is_empty(), "bt-fisher-sword constructed")
	sword["owner_id"] = c.id
	sword["origin_market"] = "mkt_west"
	sword["maker_id"] = "ancestor_smith"
	sword["effects"] = ["Tidal Echo"]
	sword["arts"] = ["water_slash"]
	sword["set_id"] = "fisher_lineage"
	sword["natal_seasons"] = 40
	var sword_id: String = db.add("items", sword)
	c.equipped.append(sword_id)
	c.equip_slots[sword_id] = "weapon"
	c.nurtured_id = sword_id
	c.nurture_years = 10

	# Tier 2 structural mass V_struct = 675 (5 x han_thiet [325] + 7 x linh_moc_tam [350], rho = 1.50) + R2 Water catalyst
	var m_ht := _add_mat(db, items, c.id, "han_thiet", 20, "m_ht_ac1", "mkt_iron")
	var m_lmt := _add_mat(db, items, c.id, "linh_moc_tam", 20, "m_lmt_ac1", "mkt_wood")
	var m_hn := _add_mat(db, items, c.id, "han_ngoc", 10, "m_hn_ac1", "mkt_water")
	var mats_rho15 := [
		{"id": m_ht, "take": 5},
		{"id": m_lmt, "take": 7},
		{"id": m_hn, "take": 1},
	]
	# Also verify rho=1.0 exact (9 x linh_moc_tam = 450) charges the exact same fuel (rho_fuel_k == 0.0)
	var mats_rho10 := [
		{"id": m_lmt, "take": 9},
		{"id": m_hn, "take": 1},
	]

	var ck_10: Dictionary = ref.check_tier_raise(c, sword_id, sh, {"materials": mats_rho10})
	var ck_15: Dictionary = ref.check_tier_raise(c, sword_id, sh, {"materials": mats_rho15})
	assert_true(bool(ck_10.ok) and bool(ck_15.ok), "both rho=1.0 and rho=1.5 checks ok: %s" % str(ck_15))
	assert_eq(int(ck_15.v_struct), 675, "V_struct == 675 (excludes R2 Water catalyst)")
	assert_eq(int(ck_15.v_cat), 35, "V_cat == 35 tracked separately")
	assert_near(float(ck_15.rho), 1.5, 1e-9, "rho == 1.5")
	assert_eq(int(ck_15.fuel_base), 2387, "fuel_raise_base == 2,387 LT")
	assert_eq(int(ck_15.fuel), 1963, "Personal fuel_raise == 1,963 LT")
	assert_eq(int(ck_10.fuel), 1963, "rho_fuel_k == 0.0 -> rho=1.5 adds 0 extra stone fuel")
	assert_near(ref.rho_bonus_pp(Refinery.OP_TIER_RAISE, 1.5), 3.2437, 0.01, "rho=1.5 adds +3.24 pp success")
	assert_true(float(ck_15.chance) > float(ck_10.chance), "rho=1.5 raises success chance above rho=1.0")

	# 1) Failure seed: consumes mats & 1,963 LT, awards 70 XP (0.5 * 140), leaves T1 sword unbound & intact
	var fail_seed: int = _find_roll_seed(float(ck_15.chance), false)
	assert_true(fail_seed > 0, "found failure seed")
	var lt_before_fail: int = c.linh_thach
	var atk_t1: float = float(db.get_record("items", sword_id).attack)
	var val_t1: int = int(db.get_record("items", sword_id).value)
	var rng_fail := RandomNumberGenerator.new()
	rng_fail.seed = fail_seed
	var shadow_fail := RandomNumberGenerator.new()
	shadow_fail.seed = fail_seed
	shadow_fail.randf()   # strictly 1 draw

	var r_fail: Dictionary = ref.tier_raise(c, sh, rng_fail, sword_id, {"materials": mats_rho15})
	assert_true(bool(r_fail.ok) and not bool(r_fail.success), "tier_raise failed cleanly on failure seed")
	assert_eq(rng_fail.state, shadow_fail.state, "tier_raise failure consumes strictly 1 RNG draw")
	assert_eq(c.linh_thach, lt_before_fail - 1963, "failure still consumes 1,963 LT fuel")
	assert_near(float(r_fail.xp_gained), 70.0, 1e-6, "failure grants 70 XP")
	assert_near(float(c.skills["luyen_khi"].xp), 70.0, 1e-6, "70 XP recorded on character")
	var sw_after_fail: Dictionary = db.get_record("items", sword_id)
	assert_eq(int(sw_after_fail.tier), 1, "failed raise keeps tier == 1")
	assert_false(bool(sw_after_fail.get("bound", false)), "failed raise keeps sword unbound")
	assert_near(float(sw_after_fail.attack), atk_t1, 1e-6, "failed raise keeps T1 attack")
	assert_eq(int(sw_after_fail.value), val_t1, "failed raise keeps T1 value")
	assert_eq(int(sw_after_fail.natal_seasons), 40, "failed raise preserves natal_seasons == 40")
	assert_true(c.equipped.has(sword_id) and str(c.equip_slots.get(sword_id, "")) == "weapon", "failed raise keeps equip slot")
	assert_eq(int(db.get_record("items", m_ht).qty), 15, "failure consumed 5 han_thiet")
	assert_eq(int(db.get_record("items", m_lmt).qty), 13, "failure consumed 7 linh_moc_tam")
	assert_eq(int(db.get_record("items", m_hn).qty), 9, "failure consumed 1 han_ngoc catalyst")

	# 2) Success seed: consumes 1,963 LT, awards 140 XP, sets tier=2 & permanent bound=true, preserves metadata
	var ok_seed: int = _find_roll_seed(float(ck_15.chance), true)
	assert_true(ok_seed > 0, "found success seed")
	var lt_before_ok: int = c.linh_thach
	var xp_before_ok: float = float(c.skills["luyen_khi"].xp)
	var rng_ok := RandomNumberGenerator.new()
	rng_ok.seed = ok_seed
	var shadow_ok := RandomNumberGenerator.new()
	shadow_ok.seed = ok_seed
	shadow_ok.randf()   # strictly 1 draw

	var r_ok: Dictionary = ref.tier_raise(c, sh, rng_ok, sword_id, {"materials": mats_rho15})
	assert_true(bool(r_ok.ok) and bool(r_ok.success), "tier_raise succeeded on success seed")
	assert_eq(rng_ok.state, shadow_ok.state, "tier_raise success consumes strictly 1 RNG draw")
	assert_eq(c.linh_thach, lt_before_ok - 1963, "success consumes 1,963 LT")
	assert_near(float(r_ok.xp_gained), 140.0, 1e-6, "success awards 140 XP")
	assert_near(float(c.skills["luyen_khi"].xp) - xp_before_ok, 140.0, 1e-6, "140 XP added on character")
	var sw_t2: Dictionary = db.get_record("items", sword_id)
	assert_eq(int(sw_t2.tier), 2, "tier raised to 2")
	assert_true(bool(sw_t2.get("bound", false)), "permanent bound == true set on success")
	var exp_scale_t2: float = float(gd.artifact_grade(2).power_mult) * float(gd.artifact_tier(2).power_scale)
	var exp_val_t2: int = int(20.0 * float(gd.artifact_grade(2).value_mult) * float(gd.artifact_tier(2).value_scale))
	assert_near(float(sw_t2.attack), 30.0 * exp_scale_t2, 1e-6, "attack recomputed at Tier 2")
	assert_near(float(sw_t2.defense), 0.0, 1e-6, "defense recomputed at Tier 2")
	assert_eq(int(sw_t2.value), exp_val_t2, "value recomputed at Tier 2")
	assert_eq(str(sw_t2.origin_market), "mkt_west", "origin_market preserved verbatim")
	assert_eq(str(sw_t2.maker_id), "ancestor_smith", "maker_id preserved verbatim")
	assert_true(bool(sw_t2.unique), "unique flag preserved")
	assert_eq(str(sw_t2.named), "bt-fisher-sword", "named id preserved")
	assert_eq(Array(sw_t2.effects), ["Tidal Echo"], "effects preserved")
	assert_eq(Array(sw_t2.arts), ["water_slash"], "arts preserved")
	assert_eq(str(sw_t2.set_id), "fisher_lineage", "set_id preserved")
	assert_eq(Array(sw_t2.modifiers).size(), 3, "authored modifiers preserved")
	assert_eq(int(sw_t2.natal_seasons), 40, "natal_seasons preserved")
	assert_true(c.equipped.has(sword_id) and str(c.equip_slots.get(sword_id, "")) == "weapon", "equip slot preserved")
	assert_eq(c.nurtured_id, sword_id, "nurtured_id preserved")
	assert_eq(c.nurture_years, 10, "nurture_years preserved")

	# 3) Refusals with zero mutation & zero RNG draws: 0/0 jewellery, Tier 4, base == null
	var c_max := _make_char({"id": "p_ref", "realm_index": 4, "luyen_khi": 9, "linh_thach": 500000})
	var sh_max := StatSheet.build(c_max, gd, db, null)
	var m_ref := _add_mat(db, items, c_max.id, "tu_kim_sa", 30, "m_ref_tks")
	var ring_rec: Dictionary = items.artifact(rng_ok, 1, 2, "kim", "nhan")
	ring_rec["owner_id"] = c_max.id
	var ring_id: String = db.add("items", ring_rec)
	var t4_rec: Dictionary = items.artifact(rng_ok, 4, 2, "kim", "phi_kiem")
	t4_rec["owner_id"] = c_max.id
	var t4_id: String = db.add("items", t4_rec)
	var null_base_id: String = db.add("items", {
		"kind": "artifact",
		"name": "Mystery Relic",
		"base": null,
		"tier": 1,
		"grade": 2,
		"element": "kim",
		"attack": 100.0,
		"defense": 0.0,
		"value": 100,
		"owner_id": c_max.id,
	})

	var db_snap: String = JSON.stringify(db.to_dict())
	var rng_zero := RandomNumberGenerator.new()
	rng_zero.seed = 999
	var rng_zero_state: int = rng_zero.state

	var ref_ring: Dictionary = ref.tier_raise(c_max, sh_max, rng_zero, ring_id, {"materials": [{"id": m_ref, "take": 3}]})
	assert_false(bool(ref_ring.ok), "0/0 jewellery nhan refused for Tier Raise")
	assert_eq(str(ref_ring.code), "zero_stat_jewellery", "refusal code == zero_stat_jewellery")

	var neck_rec: Dictionary = items.artifact(rng_ok, 1, 2, "kim", "ngoc_boi")
	neck_rec["owner_id"] = c_max.id
	var neck_id: String = db.add("items", neck_rec)
	var db_snap2: String = JSON.stringify(db.to_dict())
	var ref_neck: Dictionary = ref.tier_raise(c_max, sh_max, rng_zero, neck_id, {"materials": [{"id": m_ref, "take": 3}]})
	assert_false(bool(ref_neck.ok), "0/0 jewellery ngoc_boi refused for Tier Raise")
	assert_eq(str(ref_neck.code), "zero_stat_jewellery", "ngoc_boi refusal code == zero_stat_jewellery")

	var ref_t4: Dictionary = ref.tier_raise(c_max, sh_max, rng_zero, t4_id, {"materials": [{"id": m_ref, "take": 20}]})
	assert_false(bool(ref_t4.ok), "Tier 4 artifact refused for Tier Raise")
	assert_eq(str(ref_t4.code), "max_tier", "Tier 4 refusal code == max_tier")

	var ref_null: Dictionary = ref.tier_raise(c_max, sh_max, rng_zero, null_base_id, {"materials": [{"id": m_ref, "take": 3}]})
	assert_false(bool(ref_null.ok), "base == null artifact refused for Tier Raise")
	assert_eq(str(ref_null.code), "invalid_base", "null base refusal code == invalid_base")

	assert_eq(rng_zero.state, rng_zero_state, "all refused tier_raise calls draw 0 RNG values")
	assert_eq(JSON.stringify(db.to_dict()), db_snap2, "refused tier_raise calls mutate zero WorldDB records")
	assert_true(db_snap != "", "snapshot captured")

	# 4) Permanent bound: true across owner death -> Lost at place of death, can_decay == false,
	#    lootable & wieldable by finder, selling & giving refused
	db.put("people", {"id": c.id, "name": c.name, "alive": true, "equipped": c.equipped.duplicate(), "equip_slots": c.equip_slots.duplicate()})
	var killer_id: String = db.add("people", {"name": "Killer", "alive": true})
	var moved: Array = db.items_on_death(c.id, "home_ac1", killer_id, "")
	assert_true(moved.has(sword_id), "sword moved on owner death")
	var lost_sw: Dictionary = db.get_record("items", sword_id)
	assert_eq(str(lost_sw.owner_id), "home_ac1", "bound sword drops Lost at place of death (never stolen by killer)")
	assert_true(bool(lost_sw.get("lost", false)), "bound sword is marked Lost")
	assert_true(bool(lost_sw.get("bound", false)), "bound == true persists across owner death")
	assert_false(ItemRarity.can_decay(gd, lost_sw), "bound Lost artifact never decays (ItemRarity.can_decay == false)")

	# Decay sweep leaves it untouched
	ItemRarity.decay_lost(gd, db, 100)
	ItemRarity.decay_lost(gd, db, 500)
	assert_true(db.has_record("items", sword_id), "bound Lost artifact survives 400 years of decay sweeps")

	# Future finder loots & wields it; selling and gifting remain refused
	var finder := _make_char({"id": "finder_1", "realm_index": 2, "location_id": "home_ac1"})
	db.put("people", {"id": finder.id, "name": finder.name, "alive": true, "location_id": "home_ac1"})
	assert_true(db.give_item(sword_id, finder.id), "finder loots Lost bound sword")
	var looted_sw: Dictionary = db.get_record("items", sword_id)
	assert_eq(str(looted_sw.owner_id), finder.id, "finder owns looted sword")
	assert_false(bool(looted_sw.get("lost", false)), "no longer Lost once looted")
	assert_true(bool(looted_sw.get("bound", false)), "bound == true stays permanent on finder")

	var sh_finder := StatSheet.build(finder, gd, db, null)
	var slot_choice: String = EquipSlots.slot_for(finder, gd, db, sh_finder, looted_sw)
	assert_eq(slot_choice, "weapon", "finder can wield looted bound sword in weapon slot")

	# Selling refused via Market.sell
	var sell_res: Dictionary = market.sell(finder, sh_finder, "home_ac1", sword_id)
	assert_false(bool(sell_res.ok), "Market.sell refuses bound artifact")
	assert_eq(str(sell_res.get("code", "")), "bound_item", "Market.sell refusal code == bound_item")
	assert_eq(str(db.get_record("items", sword_id).owner_id), finder.id, "finder still owns unsellable bound sword")

	# Gifting refused via InteractionService._exec_gift and NPC trade sell via _exec_trade
	var npc_id: String = db.add("people", {"name": "Merchant", "alive": true, "location_id": "home_ac1", "attitude": 40, "linh_thach": 500000.0})
	var npc_rec: Dictionary = db.get_record("people", npc_id)
	var isvc := InteractionService.new(gd, db, null, items, market, SectMembers.new(gd, db), null, null, null)
	var dummy_session := track_session(GameSession.new(gd, null))
	dummy_session.db = db
	dummy_session.player = finder
	var gift_res: Dictionary = isvc._exec_gift(dummy_session, npc_rec, {}, sh_finder, 1.0, 1, 1, {"item_id": sword_id}, [])
	assert_false(bool(gift_res.ok), "InteractionService._exec_gift refuses bound artifact")
	assert_eq(str(gift_res.get("code", "")), "bound_item", "gift refusal code == bound_item")
	assert_eq(str(db.get_record("items", sword_id).owner_id), finder.id, "finder still owns ungiftable bound sword")

	var trade_res: Dictionary = isvc._exec_trade(dummy_session, npc_rec, {"id": "trade", "acceptance": {"base": 100}}, sh_finder, 1, 1, {"trade_action": "sell", "item_id": sword_id}, [])
	assert_false(bool(trade_res.ok), "InteractionService._exec_trade sell refuses bound artifact")
	assert_eq(str(trade_res.get("code", "")), "bound_item", "NPC trade sell refusal code == bound_item")
	assert_eq(str(db.get_record("items", sword_id).owner_id), finder.id, "finder still owns untradeable bound sword")


# --- AC-2: Option A Master Refiner Commission, seat_holder_realm_index, & W4 gates -------------

func test_ac2_master_commission_player_excluded_holder_realm_and_w4_gates() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	var items := ItemFactory.new(gd)
	var ref := Refinery.new(gd, db, items)
	var sm := SectMembers.new(gd, db)

	# Verify Option A L_master formula on T1->T2 (L2 -> 4) and T3->T4 (L1..3 -> 7/8/9)
	assert_eq(ref.master_level(2, 2), 4, "T1->T2 L2 -> L_master == 4")
	assert_eq(ref.master_level(4, 1), 7, "T3->T4 L1 -> L_master == 7")
	assert_eq(ref.master_level(4, 2), 8, "T3->T4 L2 -> L_master == 8")
	assert_eq(ref.master_level(4, 3), 9, "T3->T4 L3 -> L_master == 9")
	assert_eq(ref.master_level(4, 4), 9, "T3->T4 L4 clamps at L_master == 9")

	# 1) Valid L2 artifact_forge seat held by an active sect with Core Formation elder
	db.put("sects", {
		"id": "sect_forge",
		"name": "Iron Gate",
		"status": "active",
		"hq_place_id": "seat_l2",
		"dials": {"openness": 2},
	})
	_seat_with_forge(db, "seat_l2", "prov_l2", 2, {"holder": "sect_forge"})
	db.add("people", {"name": "Elder Smith", "alive": true, "is_player": false, "sect_id": "sect_forge", "realm_index": 2, "location_id": "seat_l2"})

	# L=0 Core Formation cultivator with bt-fisher-sword
	var c0 := _make_char({
		"id": "p_comm",
		"realm_index": 2,
		"luyen_khi": 0,
		"location_id": "seat_l2",
		"linh_thach": 50000,
	})
	var sh0 := StatSheet.build(c0, gd, db, null)
	var sw: Dictionary = items.named_artifact("bt-fisher-sword", 1, db)
	sw["owner_id"] = c0.id
	sw["origin_market"] = "mkt_west"
	sw["maker_id"] = "old_smith"
	sw["natal_seasons"] = 40
	var sw_id: String = db.add("items", sw)

	var m_lmt := _add_mat(db, items, c0.id, "linh_moc_tam", 30, "m_comm_lmt")
	var m_hn := _add_mat(db, items, c0.id, "han_ngoc", 10, "m_comm_hn")
	var mats := [{"id": m_lmt, "take": 9}, {"id": m_hn, "take": 1}]

	var st_ok: Dictionary = ref.seat_commission_status(c0, "seat_l2")
	assert_true(bool(st_ok.allowed), "valid L2 seat allows commission")
	assert_eq(int(st_ok.forge_level), 2, "forge_level == 2")
	assert_eq(int(st_ok.seat_holder_realm_index), 2, "seat_holder_realm_index == 2")
	assert_eq(int(st_ok.seat_max_tier), 2, "seat_max_tier == 2")

	var ck_comm: Dictionary = ref.check_commission(c0, sw_id, sh0, {"materials": mats})
	assert_true(bool(ck_comm.ok), "L=0 player check_commission ok: %s" % str(ck_comm))
	assert_eq(int(ck_comm.l_master), 4, "L_master == 4")
	assert_eq(int(ck_comm.fuel_base), 2387, "commission fuel_base == 2,387 LT")
	assert_eq(int(ck_comm.commission_fee), 1194, "commission fee == 1,194 LT")
	assert_eq(int(ck_comm.fuel), 3581, "commission total == 3,581 LT")

	# Verify exact Master Option A F1 stats: diff=75, L=4 (+24), comp=40 (+4), Kim=30 (+7.5), Hoa=20 (+1.6) => p_base=62.1, rs=6 => 1 - 0.379/1.06 = 64.2453%
	var exp_master_pp: float = (1.0 - (1.0 - 0.621) / 1.06) * 100.0
	assert_near(float(ck_comm.chance), exp_master_pp, 1e-4, "Option A Master F1 chance == 64.25%")

	# Commission failure preserves T1 unbound item and grants 0 XP
	var fail_s: int = _find_roll_seed(float(ck_comm.chance), false)
	var lt_before: int = c0.linh_thach
	var r_cf: Dictionary = ref.commission_tier_raise(c0, sh0, _rng(fail_s), sw_id, {"materials": mats})
	assert_true(bool(r_cf.ok) and not bool(r_cf.success), "commission safe failure")
	assert_eq(c0.linh_thach, lt_before - 3581, "commission fail charges 3,581 LT")
	assert_near(float(r_cf.xp_gained), 0.0, 1e-9, "commission grants 0 XP on failure")
	assert_near(float(c0.skills["luyen_khi"].xp), 0.0, 1e-9, "character XP remains 0")
	assert_eq(int(db.get_record("items", sw_id).tier), 1, "failed commission keeps T1")
	assert_false(bool(db.get_record("items", sw_id).get("bound", false)), "failed commission keeps unbound")

	# Commission success sets tier=2, bound=true, grants 0 XP, preserves metadata
	var ok_s: int = _find_roll_seed(float(ck_comm.chance), true)
	var rng_cs := _rng(ok_s)
	var shadow_cs := _rng(ok_s)
	shadow_cs.randf()
	var r_cs: Dictionary = ref.commission_tier_raise(c0, sh0, rng_cs, sw_id, {"materials": mats})
	assert_true(bool(r_cs.ok) and bool(r_cs.success), "commission succeeded")
	assert_eq(rng_cs.state, shadow_cs.state, "commission consumes strictly 1 RNG draw")
	assert_near(float(r_cs.xp_gained), 0.0, 1e-9, "commission grants 0 XP on success")
	assert_near(float(c0.skills["luyen_khi"].xp), 0.0, 1e-9, "character XP stays 0")
	var sw_comm: Dictionary = db.get_record("items", sw_id)
	assert_eq(int(sw_comm.tier), 2, "commission raised tier to 2")
	assert_true(bool(sw_comm.get("bound", false)), "commission set bound == true")
	assert_eq(str(sw_comm.origin_market), "mkt_west", "origin_market preserved")
	assert_eq(str(sw_comm.maker_id), "old_smith", "maker_id preserved")
	assert_eq(int(sw_comm.natal_seasons), 40, "natal_seasons preserved")

	# 2) Player-excluded seat_holder_realm_index & location_id == place.id enforcement
	_seat_with_forge(db, "seat_unheld", "prov_unheld", 1)
	db.put("places", {"id": "other_place", "name": "Distant City", "kind": "city"})
	var c_dt := _make_char({"id": "p_dt", "realm_index": 4, "luyen_khi": 0, "location_id": "seat_unheld", "linh_thach": 500000})
	db.put("people", {"id": "p_dt", "name": "DT Player", "alive": true, "is_player": true, "realm_index": 4, "location_id": "seat_unheld"})
	# High-realm R3 NPC at a DIFFERENT place must NOT count for Clause (2)!
	db.add("people", {"name": "Distant Nascent", "alive": true, "is_player": false, "realm_index": 3, "location_id": "other_place"})
	# Empty unheld seat (only player is present) -> seat_holder_realm_index == 0, seat_max_tier == 1 (from forge L1)
	var st_empty: Dictionary = ref.seat_commission_status(c_dt, "seat_unheld")
	assert_eq(int(st_empty.seat_holder_realm_index), 0, "empty unheld seat excludes player & distant NPC -> 0")
	assert_eq(int(st_empty.seat_max_tier), 1, "empty unheld L1 seat caps at seat_max_tier == 1")

	# Add a resident R1 NPC at seat_unheld -> seat_holder_realm_index == 1, seat_max_tier == 1
	db.add("people", {"name": "Resident R1", "alive": true, "is_player": false, "realm_index": 1, "location_id": "seat_unheld"})
	var st_r1: Dictionary = ref.seat_commission_status(c_dt, "seat_unheld")
	assert_eq(int(st_r1.seat_holder_realm_index), 1, "resident R1 NPC -> seat_holder_realm_index == 1")
	assert_eq(int(st_r1.seat_max_tier), 1, "L1 forge + R1 resident -> seat_max_tier == 1")

	# Commissioning Tier 2+ on c_dt's T1 sword is REFUSED (seat_tier_too_low)
	var dt_sw: Dictionary = items.artifact(_rng(11), 1, 2, "kim", "phi_kiem")
	dt_sw["owner_id"] = c_dt.id
	var dt_sw_id: String = db.add("items", dt_sw)
	var m_dt := _add_mat(db, items, c_dt.id, "han_thiet", 20, "m_dt_ht")
	var ck_cap_refuse: Dictionary = ref.check_commission(c_dt, dt_sw_id, null, {"materials": [{"id": m_dt, "take": 8}]})
	assert_false(bool(ck_cap_refuse.ok), "Hoa Than player cannot self-bootstrap seat_max_tier for T2 commission")
	assert_eq(str(ck_cap_refuse.code), "seat_tier_too_low", "refusal code == seat_tier_too_low")

	# Also test Clause (1): low-realm sect where player is an R4 member must STILL exclude player!
	db.put("sects", {"id": "sect_weak", "name": "Small Sect", "status": "active", "hq_place_id": "seat_weak", "dials": {"openness": 2}})
	_seat_with_forge(db, "seat_weak", "prov_weak", 1, {"holder": "sect_weak"})
	db.add("people", {"name": "Weak Elder", "alive": true, "is_player": false, "sect_id": "sect_weak", "realm_index": 1, "location_id": "seat_weak"})
	c_dt.sect_id = "sect_weak"
	db.get_record("people", "p_dt")["sect_id"] = "sect_weak"
	var st_weak: Dictionary = ref.seat_commission_status(c_dt, "seat_weak")
	assert_eq(int(st_weak.seat_holder_realm_index), 1, "Clause (1) excludes is_player == true even if member of holding sect")
	assert_eq(int(st_weak.seat_max_tier), 1, "Clause (1) keeps seat_max_tier == 1")
	c_dt.sect_id = ""
	db.get_record("people", "p_dt")["sect_id"] = ""

	# Add resident R2 NPC at seat_unheld -> seat_holder_realm_index resolves to 2, seat_max_tier == 2
	db.add("people", {"name": "Resident R2", "alive": true, "is_player": false, "realm_index": 2, "location_id": "seat_unheld"})
	var st_r2: Dictionary = ref.seat_commission_status(c_dt, "seat_unheld")
	assert_eq(int(st_r2.seat_holder_realm_index), 2, "resident R2 NPC at place.id resolves seat_holder_realm_index == 2")
	assert_eq(int(st_r2.seat_max_tier), 2, "seat_max_tier == 2 allows T1->T2 commission")
	var ck_r2_ok: Dictionary = ref.check_commission(c_dt, dt_sw_id, null, {"materials": [{"id": m_dt, "take": 8}]})
	assert_true(bool(ck_r2_ok.ok), "T1->T2 commission now allowed with resident R2 NPC")

	# No artifact_forge at place -> refused (no_artifact_forge)
	db.put("places", {"id": "no_forge_town", "name": "Quiet Village", "kind": "village"})
	var st_noforge: Dictionary = ref.seat_commission_status(c_dt, "no_forge_town")
	assert_false(bool(st_noforge.allowed), "no_artifact_forge refuses commission")
	assert_eq(str(st_noforge.refusal_reason), "no_artifact_forge", "refusal_reason == no_artifact_forge")

	# 3) W4 Gates: Closed / Embargoed (openness == 0) / Hostile (st <= -30 vs st == -29)
	#    + Personal Tier Raising unaffected on embargoed/hostile seats
	db.put("sects", {"id": "sect_w4", "name": "Northern Bastion", "status": "active", "hq_place_id": "seat_w4", "dials": {"openness": 2}})
	_seat_with_forge(db, "seat_w4", "prov_w4", 2, {"holder": "sect_w4"})
	db.add("people", {"name": "Bastion Master", "alive": true, "is_player": false, "sect_id": "sect_w4", "realm_index": 3, "location_id": "seat_w4"})

	var p_out := _make_char({"id": "p_out", "realm_index": 2, "luyen_khi": 4, "location_id": "seat_w4", "sect_id": "", "linh_thach": 50000})
	var p_mem := _make_char({"id": "p_mem", "realm_index": 2, "luyen_khi": 4, "location_id": "seat_w4", "sect_id": "sect_w4", "linh_thach": 50000})
	var out_sw: Dictionary = items.artifact(_rng(21), 1, 2, "kim", "phi_kiem")
	out_sw["owner_id"] = p_out.id
	var out_sw_id: String = db.add("items", out_sw)
	var m_out := _add_mat(db, items, p_out.id, "han_thiet", 10, "m_w4_out")

	# (a) Closed seat refuses ALL (non-member AND controlling-sect member)
	db.get_record("places", "seat_w4")["closed"] = true
	var st_closed_out: Dictionary = ref.seat_commission_status(p_out, "seat_w4")
	var st_closed_mem: Dictionary = ref.seat_commission_status(p_mem, "seat_w4")
	assert_false(bool(st_closed_out.allowed), "Closed seat refuses non-member")
	assert_eq(str(st_closed_out.refusal_reason), "seat_closed", "Closed non-member reason == seat_closed")
	assert_eq(str(st_closed_out.embargo_state), "closed", "embargo_state == closed")
	assert_false(bool(st_closed_mem.allowed), "Closed seat refuses controlling-sect member too")
	assert_eq(str(st_closed_mem.refusal_reason), "seat_closed", "Closed member reason == seat_closed")
	db.get_record("places", "seat_w4")["closed"] = false

	# (b) Embargoed (openness == 0) refuses non-member, ALLOWS controlling-sect member
	db.get_record("sects", "sect_w4")["dials"] = {"openness": 0}
	var st_emb_out: Dictionary = ref.seat_commission_status(p_out, "seat_w4")
	var st_emb_mem: Dictionary = ref.seat_commission_status(p_mem, "seat_w4")
	assert_false(bool(st_emb_out.allowed), "Embargoed seat refuses non-member")
	assert_eq(str(st_emb_out.refusal_reason), "seat_embargoed", "Embargoed non-member reason == seat_embargoed")
	assert_eq(str(st_emb_out.embargo_state), "embargoed", "embargo_state == embargoed")
	assert_true(bool(st_emb_mem.allowed), "Embargoed seat ALLOWS controlling-sect member")
	assert_eq(str(st_emb_mem.refusal_reason), "", "allowed member has empty refusal_reason")
	var ck_emb_comm: Dictionary = ref.check_commission(p_out, out_sw_id, null, {"materials": [{"id": m_out, "take": 8}]})
	assert_false(bool(ck_emb_comm.ok) and str(ck_emb_comm.code) != "seat_embargoed", "check_commission refuses embargoed non-member")
	assert_eq(str(ck_emb_comm.code), "seat_embargoed", "check_commission refusal code == seat_embargoed")

	# Personal Tier Raising remains ALLOWED for non-member on embargoed seat!
	var ck_pers_emb: Dictionary = ref.check_tier_raise(p_out, out_sw_id, StatSheet.build(p_out, gd, db, null), {"materials": [{"id": m_out, "take": 8}]})
	assert_true(bool(ck_pers_emb.ok), "Personal Tier Raising remains allowed on embargoed seat")

	# (c) Hostile (st <= -30) refuses BOTH non-member AND controlling-sect member; st == -29 is NOT hostile
	db.get_record("sects", "sect_w4")["dials"] = {"openness": 2}
	sm.record("sect_w4", p_out.id)["standing"] = -29.0
	sm.record("sect_w4", p_mem.id)["standing"] = -29.0
	assert_true(bool(ref.seat_commission_status(p_out, "seat_w4").allowed), "standing == -29 is NOT hostile (non-member allowed)")
	assert_true(bool(ref.seat_commission_status(p_mem, "seat_w4").allowed), "standing == -29 is NOT hostile (member allowed)")

	sm.record("sect_w4", p_out.id)["standing"] = -30.0
	sm.record("sect_w4", p_mem.id)["standing"] = -30.0
	var st_hos_out: Dictionary = ref.seat_commission_status(p_out, "seat_w4")
	var st_hos_mem: Dictionary = ref.seat_commission_status(p_mem, "seat_w4")
	assert_false(bool(st_hos_out.allowed), "standing == -30 refuses non-member")
	assert_eq(str(st_hos_out.refusal_reason), "sect_hostile", "hostile non-member reason == sect_hostile")
	assert_false(bool(st_hos_mem.allowed), "standing == -30 refuses controlling-sect member too")
	assert_eq(str(st_hos_mem.refusal_reason), "sect_hostile", "hostile member reason == sect_hostile")

	# Personal Tier Raising remains ALLOWED on hostile seat!
	var ck_pers_hos: Dictionary = ref.check_tier_raise(p_out, out_sw_id, StatSheet.build(p_out, gd, db, null), {"materials": [{"id": m_out, "take": 8}]})
	assert_true(bool(ck_pers_hos.ok), "Personal Tier Raising remains allowed on hostile seat")


# --- AC-3: Affix Tempering Modes A & B, jewellery, Tier-0 grade_cap, & crit-disabled proof -----

func test_ac3_affix_tempering_modes_a_b_tier0_cap_and_non_vacuous_crit_disabled() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	var items := ItemFactory.new(gd)
	var ref := Refinery.new(gd, db, items)

	var c := _make_char({
		"id": "p_tmp",
		"realm_index": 2,
		"luyen_khi": 6,
		"ngo_tinh": 80,
		"khi_van": 100,
		"elements": {"kim": 60.0},
		"linh_thach": 500000,
	})
	var sh := StatSheet.build(c, gd, db, null)
	sh.add_mod("Fortune", "khi_van", 100.0)   # effective khi_van clamps at 150 -> p_crit == 0.225
	assert_near(sh.effective("khi_van", c), 150.0, 1e-6, "live eff(khi_van) == 150")
	assert_near(ref.crit_chance(c, sh), 0.225, 1e-9, "live p_crit == 0.225")

	# Materials: R3 han_thiet (V=65, Metal) and R1 tinh_thiet (catalyst test -> must be REFUSED on A & B)
	var m_ht := _add_mat(db, items, c.id, "han_thiet", 60, "m_tmp_ht", "mkt_a")
	var m_tt := _add_mat(db, items, c.id, "tinh_thiet", 10, "m_tmp_tt", "mkt_low")

	# Ineligible targets: named item, 0-affix item, 1-affix item
	var named_sw: Dictionary = items.named_artifact("blade-whetted-ring", 1, db)
	named_sw["owner_id"] = c.id
	var named_id: String = db.add("items", named_sw)

	var zero_af: Dictionary = items.artifact(_rng(1), 2, 0, "kim", "phi_kiem")
	zero_af["owner_id"] = c.id
	var zero_af_id: String = db.add("items", zero_af)

	var one_af: Dictionary = items.artifact(_rng(2), 2, 1, "kim", "phi_kiem")
	one_af["owner_id"] = c.id
	var one_af_id: String = db.add("items", one_af)

	# 1) Refusals: Named refuses A & B; 0-affix refuses A; 1-affix refuses lock; low-rarity catalyst refused
	assert_eq(str(ref.check_temper(c, named_id, Refinery.OP_TEMPER_A, sh, {"materials": [{"id": m_ht, "take": 4}]}).code), "named_item", "Named refuses Mode A")
	assert_eq(str(ref.check_temper(c, named_id, Refinery.OP_TEMPER_B, sh, {"materials": [{"id": m_ht, "take": 8}]}).code), "named_item", "Named refuses Mode B")
	assert_eq(str(ref.check_temper(c, zero_af_id, Refinery.OP_TEMPER_A, sh, {"materials": [{"id": m_ht, "take": 4}]}).code), "no_affixes", "0-affix refuses Mode A")
	assert_eq(str(ref.check_temper(c, one_af_id, Refinery.OP_TEMPER_A, sh, {"materials": [{"id": m_ht, "take": 4}], "lock_index": 0}).code), "cannot_lock_only_affix", "1-affix refuses lock")

	# 2) Rolled Tier 2 Trung ring (nhan, 2 affixes) with 1 affix locked
	var ring := {
		"kind": "artifact",
		"name": "Kim Linh Nhẫn",
		"base": "nhan",
		"grade": 2,
		"tier": 2,
		"element": "kim",
		"attack": 0.0,
		"defense": 0.0,
		"affixes": [
			{"id": "linh", "word": "Linh", "stat": "than_thuc_pct", "value": 14.2},
			{"id": "ho_than", "word": "Hộ Thân", "stat": "khi_huyet_pct", "value": 10.5},
		],
		"owner_id": c.id,
		"origin_market": "mkt_ring_orig",
		"maker_id": "ring_smith",
		"value": int(15.0 * float(gd.artifact_grade(2).value_mult) * float(gd.artifact_tier(2).value_scale)),
	}
	var ring_id: String = db.add("items", ring)
	var orig_val: int = int(ring.value)

	# Low-rarity material refused (V_cat = 0)
	var ck_low_a: Dictionary = ref.check_temper(c, ring_id, Refinery.OP_TEMPER_A, sh, {"materials": [{"id": m_ht, "take": 4}, {"id": m_tt, "take": 1}]})
	assert_false(bool(ck_low_a.ok), "Mode A refuses low-rarity catalyst (V_cat == 0)")
	assert_eq(str(ck_low_a.code), "low_rarity_material", "Mode A low-rarity code == low_rarity_material")

	# Mode A fuel check: unlocked vs locked (2.0x) vs locked with forge_scarred (1.0x)
	var ck_a_unl: Dictionary = ref.check_temper(c, ring_id, Refinery.OP_TEMPER_A, sh, {"materials": [{"id": m_ht, "take": 4}]})
	var ck_a_lck: Dictionary = ref.check_temper(c, ring_id, Refinery.OP_TEMPER_A, sh, {"materials": [{"id": m_ht, "take": 4}], "lock_affix_id": "linh"})
	var ck_a_scr: Dictionary = ref.check_temper(c, ring_id, Refinery.OP_TEMPER_A, sh, {"materials": [{"id": m_ht, "take": 4}], "lock_affix_id": "linh", "forge_scarred": true})
	assert_true(bool(ck_a_unl.ok) and bool(ck_a_lck.ok) and bool(ck_a_scr.ok), "Mode A checks ok")
	var exp_a_unl: int = Refinery.ceil_pos(0.5 * 15.0 * 60.0 * 1.7 * 1.0)   # 765 LT
	var exp_a_lck: int = Refinery.ceil_pos(0.5 * 15.0 * 60.0 * 1.7 * 2.0)   # 1530 LT
	assert_eq(int(ck_a_unl.fuel), exp_a_unl, "Mode A unlocked fuel == 765 LT")
	assert_eq(int(ck_a_lck.fuel), exp_a_lck, "Mode A locked fuel == 2.0x (1,530 LT)")
	assert_eq(int(ck_a_scr.fuel), exp_a_unl, "Mode A locked with forge_scarred == 1.0x (765 LT)")
	assert_near(float(ck_a_lck.affix_weights["linh"]), 0.0, 1e-9, "locked affix excluded from roll pool")
	assert_near(float(ck_a_lck.affix_weights["liet"]), 0.0, 1e-9, "ring excludes liet")
	assert_near(float(ck_a_lck.affix_weights["kien"]), 0.0, 1e-9, "ring excludes kien")

	# Mode A safe failure leaves ring completely intact
	var fail_a_seed: int = _find_roll_seed(float(ck_a_lck.chance), false)
	var before_a_fail: String = JSON.stringify(db.get_record("items", ring_id))
	var r_af: Dictionary = ref.temper_reroll(c, sh, _rng(fail_a_seed), ring_id, {"materials": [{"id": m_ht, "take": 4}], "lock_affix_id": "linh"})
	assert_true(bool(r_af.ok) and not bool(r_af.success), "Mode A failed safely")
	assert_eq(JSON.stringify(db.get_record("items", ring_id)), before_a_fail, "Mode A failure leaves ring byte-identical")

	# Mode A success over multiple seeds: locked affix verbatim, no locked ID duplicate, no liet/kien, Delta value == 0, unbound
	var ok_a_seeds: Array[int] = []
	for sv in range(1, 300):
		var pr := _rng(sv)
		if pr.randf() * 100.0 < float(ck_a_lck.chance):
			ok_a_seeds.append(sv)
			if ok_a_seeds.size() >= 10:
				break
	for sv in ok_a_seeds:
		var rng_a := _rng(sv)
		var shadow_a := _rng(sv)
		shadow_a.randf()   # roll_success
		shadow_a.randf()   # roll_affix_id (1 unlocked slot)
		shadow_a.randf()   # roll_affix_val
		var r_as: Dictionary = ref.temper_reroll(c, sh, rng_a, ring_id, {"materials": [{"id": m_ht, "take": 4}], "lock_affix_id": "linh"})
		assert_true(bool(r_as.ok) and bool(r_as.success), "Mode A succeeded on seed %d" % sv)
		assert_eq(rng_a.state, shadow_a.state, "Mode A consumes exact ADR-0002 draws (1 + 2*unlocked)")
		var cur_r: Dictionary = db.get_record("items", ring_id)
		var afs: Array = cur_r.affixes
		assert_eq(afs.size(), 2, "ring retains 2 affixes")
		assert_eq(str(afs[0].id), "linh", "locked affix id verbatim")
		assert_near(float(afs[0].value), 14.2, 1e-6, "locked affix value verbatim")
		assert_true(str(afs[1].id) != "linh", "unlocked slot never rolls locked affix id")
		assert_false(str(afs[1].id) in ["liet", "kien"], "ring never rolls liet or kien")
		assert_eq(int(cur_r.value), orig_val, "Mode A keeps Delta value == 0")
		assert_false(bool(cur_r.get("bound", false)), "Mode A does not bind artifact")
		assert_eq(str(cur_r.origin_market), "mkt_ring_orig", "Mode A preserves origin_market")
		assert_eq(str(cur_r.maker_id), "ring_smith", "Mode A preserves maker_id")

	# 3) Mode B: Tier 0 grade == 2 REFUSED even at L=9, avg_r=4.0, rgc=20 (grade_cap == min(4, 0+2) == 2)
	var c_t0 := _make_char({"id": "p_t0b", "realm_index": 4, "luyen_khi": 9, "linh_thach": 500000})
	var sh_t0 := StatSheet.build(c_t0, gd, db, null)
	sh_t0.add_mod("Mastery", "refine_grade_chance", 20.0)
	var m_t0_r4 := _add_mat(db, items, c_t0.id, "tu_kim_sa", 10, "m_t0_r4")
	var t0_art: Dictionary = items.artifact(_rng(7), 0, 2, "kim", "phi_kiem")
	t0_art["owner_id"] = c_t0.id
	var t0_art_id: String = db.add("items", t0_art)
	var ck_t0_b: Dictionary = ref.check_temper(c_t0, t0_art_id, Refinery.OP_TEMPER_B, sh_t0, {"materials": [{"id": m_t0_r4, "take": 1}]})
	assert_false(bool(ck_t0_b.ok), "Tier 0 grade == 2 refused by Mode B (grade_cap == 2)")
	assert_eq(str(ck_t0_b.code), "grade_cap_reached", "refusal code == grade_cap_reached")

	# 4) Mode B on Tier 2 ring (grade 2 -> 3): non-vacuous crit-disabled proof with control-verified crit seed!
	#    Find a seed where Custom Forging at eff(khi_van)=150 (p_crit=0.225) succeeds AND triggers roll_crit < 0.225
	#    AND where Mode B ALSO succeeds (draw 1 < mode_b_chance).
	var mats_b := [{"id": m_ht, "take": 7}]   # 7 * 65 = 455 >= 450 (rho = 455/450 > 1.0)
	var mats_b_surplus := [{"id": m_ht, "take": 14}]   # 14 * 65 = 910 (rho > 2.0)
	var ck_b1: Dictionary = ref.check_temper(c, ring_id, Refinery.OP_TEMPER_B, sh, {"materials": mats_b})
	var ck_b2: Dictionary = ref.check_temper(c, ring_id, Refinery.OP_TEMPER_B, sh, {"materials": mats_b_surplus})
	assert_true(bool(ck_b1.ok) and bool(ck_b2.ok), "Mode B checks ok: %s" % str(ck_b1))
	assert_eq(int(ck_b1.fuel), int(ck_b2.fuel), "Mode B rho_fuel_k == 0.0 -> surplus rho adds 0 extra stone fuel")
	assert_true(float(ck_b2.chance) > float(ck_b1.chance), "Mode B surplus rho applies rho_bonus_pp")

	# Mode B safe failure leaves ring at grade == 2, unbound
	var fail_b_seed: int = _find_roll_seed(float(ck_b1.chance), false)
	var before_b_fail: String = JSON.stringify(db.get_record("items", ring_id))
	var r_bf: Dictionary = ref.temper_elevate(c, sh, _rng(fail_b_seed), ring_id, {"materials": mats_b})
	assert_true(bool(r_bf.ok) and not bool(r_bf.success), "Mode B safe failure")
	assert_eq(JSON.stringify(db.get_record("items", ring_id)), before_b_fail, "Mode B failure keeps grade == 2, unbound, byte-identical")

	# Find control-verified crit seed: proven to crit in Custom Forge control run AND succeed in Mode B
	var crit_seed: int = -1
	var mode_b_chance: float = float(ck_b1.chance)
	for sv in range(1, 5000):
		var pr := _rng(sv)
		var d1: float = pr.randf() * 100.0
		if d1 >= mode_b_chance:
			continue
		var _d2: float = pr.randf()   # roll_grade in Custom Forge
		var d3: float = pr.randf()    # roll_crit in Custom Forge
		if d3 < 0.225:
			crit_seed = sv
			break
	assert_true(crit_seed > 0, "found control-verified crit seed")

	# Prove the seed ACTUALLY triggers a crit in an equivalent Custom Forge control run!
	var db_ctrl := WorldDB.new()
	var ref_ctrl := Refinery.new(gd, db_ctrl, items)
	var c_ctrl := _make_char({
		"id": "p_ctrl",
		"realm_index": 2,
		"luyen_khi": 6,
		"ngo_tinh": 80,
		"khi_van": 100,
		"elements": {"kim": 60.0},
		"linh_thach": 500000,
	})
	var sh_ctrl := StatSheet.build(c_ctrl, gd, db_ctrl, null)
	sh_ctrl.add_mod("Fortune", "khi_van", 100.0)
	var m_ctrl := _add_mat(db_ctrl, items, c_ctrl.id, "han_thiet", 10, "m_ctrl_ht")
	var ctrl_res: Dictionary = ref_ctrl.custom_forge(c_ctrl, sh_ctrl, _rng(crit_seed), "nhan", 2, {"materials": [{"id": m_ctrl, "take": 7}]})
	assert_true(bool(ctrl_res.ok) and bool(ctrl_res.success), "control Custom Forge succeeded on crit seed")
	assert_true(bool(ctrl_res.crit), "control Custom Forge PROVED roll_crit < 0.225 triggers crit on seed %d" % crit_seed)

	# Now run Mode B on the exact same crit_seed: must elevate strictly to grade == 3 (NEVER 4) and consume 3 draws (1 success + 2 affix, 0 crit)
	var pre_af_ids: Array = []
	for a in db.get_record("items", ring_id).affixes:
		pre_af_ids.append(str(a.id))
	var rng_mb := _rng(crit_seed)
	var shadow_mb := _rng(crit_seed)
	shadow_mb.randf()   # roll_success
	shadow_mb.randf()   # roll_affix_id
	shadow_mb.randf()   # roll_affix_val (no roll_crit!)

	var r_mb: Dictionary = ref.temper_elevate(c, sh, rng_mb, ring_id, {"materials": mats_b})
	assert_true(bool(r_mb.ok) and bool(r_mb.success), "Mode B succeeded on crit seed")
	assert_eq(rng_mb.state, shadow_mb.state, "Mode B consumes 0 roll_crit draws (1 success + 2 affix draws)")
	var ring_g3: Dictionary = db.get_record("items", ring_id)
	assert_eq(int(ring_g3.grade), 3, "Mode B elevates strictly to grade == 3 (never 4 on crit-proven seed)")
	assert_true(bool(ring_g3.get("bound", false)), "Mode B sets permanent bound == true")
	assert_eq(str(ring_g3.origin_market), "mkt_ring_orig", "Mode B preserves origin_market")
	assert_eq(Array(ring_g3.affixes).size(), 3, "Mode B keeps 2 existing affixes + adds 1 distinct 3rd affix")
	assert_eq(str(ring_g3.affixes[0].id), pre_af_ids[0], "1st existing affix kept")
	assert_eq(str(ring_g3.affixes[1].id), pre_af_ids[1], "2nd existing affix kept")
	var third_id: String = str(ring_g3.affixes[2].id)
	assert_false(pre_af_ids.has(third_id), "3rd affix is distinct from existing 2 affixes")
	assert_false(third_id in ["liet", "kien"], "3rd affix on ring never rolls liet or kien")

	# 5) Edge case: custom modded exhausted affix pool elevates grade with bound=true and 0 duplicates without crashing
	var custom_reg := DataRegistry.new()
	for k in gd.registry.files():
		custom_reg.set_file(str(k), gd.registry.get_file(str(k)).duplicate(true))
	var af_mod: Dictionary = custom_reg.get_file("items_artifacts")
	af_mod["affixes"] = [
		{"id": "linh", "word": "Linh", "stat": "than_thuc_pct", "min": 7.0, "max": 18.0, "weight": 12},
		{"id": "ho_than", "word": "Hộ Thân", "stat": "khi_huyet_pct", "min": 5.0, "max": 15.0, "weight": 12},
	]
	custom_reg.set_file("items_artifacts", af_mod)
	var gd_ex := GameData.new()
	gd_ex.setup(custom_reg)
	gd_ex.freeze()

	var db_ex := WorldDB.new()
	var items_ex := ItemFactory.new(gd_ex)
	var ref_ex := Refinery.new(gd_ex, db_ex, items_ex)
	var c_ex := _make_char({"id": "p_ex", "realm_index": 2, "luyen_khi": 6, "elements": {"kim": 60.0}, "linh_thach": 500000})
	var sh_ex := StatSheet.build(c_ex, gd_ex, db_ex, null)
	var m_ex := _add_mat(db_ex, items_ex, c_ex.id, "han_thiet", 10, "m_ex_ht")
	var ring_ex_id: String = db_ex.add("items", {
		"kind": "artifact",
		"name": "Exhausted Ring",
		"base": "nhan",
		"grade": 2,
		"tier": 2,
		"element": "kim",
		"attack": 0.0,
		"defense": 0.0,
		"affixes": [
			{"id": "linh", "word": "Linh", "stat": "than_thuc_pct", "value": 10.0},
			{"id": "ho_than", "word": "Hộ Thân", "stat": "khi_huyet_pct", "value": 8.0},
		],
		"owner_id": c_ex.id,
		"value": 3600,
	})
	var ck_ex: Dictionary = ref_ex.check_temper(c_ex, ring_ex_id, Refinery.OP_TEMPER_B, sh_ex, {"materials": [{"id": m_ex, "take": 7}]})
	assert_true(bool(ck_ex.ok), "exhausted-pool Mode B check ok")
	var ex_seed: int = _find_roll_seed(float(ck_ex.chance), true)
	var rng_ex := _rng(ex_seed)
	var shadow_ex := _rng(ex_seed)
	shadow_ex.randf()   # only roll_success; 0 affix draws since pool is empty
	var r_ex: Dictionary = ref_ex.temper_elevate(c_ex, sh_ex, rng_ex, ring_ex_id, {"materials": [{"id": m_ex, "take": 7}]})
	assert_true(bool(r_ex.ok) and bool(r_ex.success), "exhausted-pool Mode B succeeded without crashing")
	assert_eq(rng_ex.state, shadow_ex.state, "exhausted-pool Mode B draws 0 affix rolls")
	var ex_rec: Dictionary = db_ex.get_record("items", ring_ex_id)
	assert_eq(int(ex_rec.grade), 3, "grade elevated to 3 even when affix pool exhausted")
	assert_true(bool(ex_rec.get("bound", false)), "bound == true set on exhausted-pool elevation")
	assert_eq(Array(ex_rec.affixes).size(), 2, "0 duplicate affixes added when pool exhausted")


func _rng(seed_val: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = seed_val
	return r
