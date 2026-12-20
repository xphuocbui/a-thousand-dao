extends DaoTestSuite
## Integration coverage for the multi-season sect lifecycle:
## - SectPolitics dials & war declaration/resolution
## - War deaths + estate settlement (db.sync_purse flushing deferred balances + clearing equipped/equip_slots)
## - SectAdmission.fill_claims() seasonal intake
## - SectMembers.recruit_line(sect) reading live recruitment dial
## - SectWorks.candidates() / build_best() / place_order() / upkeep() with MoneyLedger conservation


func test_multi_season_sect_lifecycle_dials_wars_deaths_admission_and_works() -> void:
	var gd: GameData = game_data()
	var db: WorldDB = TestFixtures.cached_world(7)
	var money := MoneyLedger.new(db)
	var sm := SectMembers.new(gd, db)

	# 1. Pick two bordering great sects and verify SectMembers.recruit_line() responds live to dials
	var greats: Array = db.find("sects", func(s): return str(s.get("kind", "")) == "great" and str(s.get("status", "")) == "active")
	assert_true(greats.size() >= 2, "world has at least 2 active great sects")
	var s1: Dictionary = greats[0]
	var s1_id: String = str(s1.id)

	var c_join := TestFixtures.character({"kim": 70.0, "moc": 70.0, "thuy": 70.0, "hoa": 70.0, "tho": 70.0}, 50, 1, 0)
	c_join.id = "recruit_probe"
	c_join.location_id = str(s1.hq_place_id)
	sm.record(s1_id, c_join.id)["standing"] = 10.0

	s1["dials"]["recruitment"] = 0
	assert_near(sm.recruit_line(s1), 20.0, 1e-6, "recruitment dial 0 sets recruit_line to 20")
	assert_false(bool(sm.can_join(c_join, s1).ok), "standing 10 fails recruit_line 20")

	s1["dials"]["recruitment"] = 3
	assert_near(sm.recruit_line(s1), -10.0, 1e-6, "recruitment dial 3 lowers recruit_line to -10")
	assert_true(bool(sm.can_join(c_join, s1).ok), "standing 10 passes recruit_line -10")

	# 2. Seed deferred purses (dirty _purse_buf) + equipped gear on non-cast living members of great sects,
	#    then push great sects into war across multiple seasons.
	var eq_seeded: int = 0
	for p in db.living_raw():
		if not bool(p.get("alive", false)) or bool(p.get("is_player", false)) or bool(p.get("is_beast", false)) or p.has("cast_key"):
			continue
		var sid: String = str(p.get("sect_id", ""))
		if sid == "":
			continue
		var srec: Dictionary = db.peek_record("sects", sid)
		if str(srec.get("kind", "")) != "great":
			continue
		var pid: String = str(p.id)
		var item_id: String = db.add("items", {
			"kind": "artifact", "name": "Sect Blade", "base": "phi_kiem", "element": "",
			"attack": 5.0, "defense": 1.0, "affixes": [], "owner_id": pid, "value": 25,
		})
		p["equipped"] = [item_id]
		p["equip_slots"] = {item_id: "base"}
		# Transfer 20 LT from sect treasury into NPC purse via deferred _purse_buf (uncached in p["linh_thach"] until sync_purse)
		if float(srec.get("treasury", 0.0)) >= 50.0:
			money.transfer("sect:%s" % sid, "npc:%s" % pid, 20.0, "stipend")
		eq_seeded += 1
	assert_true(eq_seeded > 0, "seeded equipped gear and deferred purses on sect members")

	for s in greats:
		s["dials"]["war_readiness"] = 4
		s["dials"]["expansion"] = 4
		s["dials"]["tax"] = 0
		for o in s.attitude.keys():
			s["attitude"][o] = -80.0
	# Clear the initial Y1200 Great Compact peace dampener so belligerent great sects declare war within 10 seasons.
	var w_led_lc: Dictionary = db.get_record("world", WorldLedgers.WORLD_ID)
	if not w_led_lc.is_empty():
		w_led_lc["active_era_id"] = ""
		db.put("world", w_led_lc)

	var ticker := WorldTicker.new(gd, db, BuildGenerator.new(gd, TestFixtures.tree(), db))
	var total_war_deaths: int = 0
	var verified_estate_settlement: bool = false
	var saw_works_order: bool = false
	var saw_works_upkeep: bool = false
	var saw_dial_shift: bool = false

	for step in 10:
		var yr: int = 1200 + step / 4
		var sn: int = step % 4
		ticker.tick(rng(700 + step), yr, sn)
		assert_near(money.season_check().gap, 0.0, 0.5, "money conserved at season %d" % step)

		if int(s1["dials"].get("tax", 0)) != 0 or int(s1["dials"].get("openness", 2)) != 2:
			saw_dial_shift = true

		if SectPolitics.last_war_deaths > 0:
			total_war_deaths += SectPolitics.last_war_deaths
			for dead_p in SectPolitics.last_war_dead_recs:
				assert_false(bool(dead_p.get("alive", true)), "war casualty marked dead")
				assert_eq(str(dead_p.get("death_cause", "")), "Tử trận", "death_cause set to Tử trận")
				assert_eq(Array(dead_p.get("equipped", ["x"])), [], "equipped cleared on war death")
				assert_eq(Dictionary(dead_p.get("equip_slots", {"x": 1})), {}, "equip_slots cleared on war death")
				assert_true(float(dead_p.get("estate_at_death", 0.0)) > 0.0, "sync_purse flushed deferred purse before estate_at_death")
				assert_near(money.balance("npc:%s" % str(dead_p.id)), 0.0, 1e-6, "NPC purse settled to sect treasury on war death")
				verified_estate_settlement = true

		for v in db.all(Provinces.TABLE):
			if not Array(v.get("buildings", [])).is_empty():
				saw_works_order = true
				break
		if float(s1.get("works_due", 0.0)) > 0.0:
			saw_works_upkeep = true

	assert_true(saw_dial_shift, "SectPolitics moved sect dials across seasons")
	assert_true(total_war_deaths > 0 and verified_estate_settlement, "war deaths occurred with sync_purse estate settlement & cleared equipped")
	assert_true(saw_works_order, "SectWorks placed province building orders")

	# 3. Verify SectWorks.build_best + SectWorks.upkeep explicitly on payer province & MoneyLedger
	var s1_provs: Array = db.find(Provinces.TABLE, func(v): return ProvinceBuildings.payer(db, v) == s1_id)
	if not s1_provs.is_empty():
		var cands: Array = SectWorks.candidates(gd, db, s1, -1, s1_provs)
		assert_true(not cands.is_empty(), "SectWorks finds candidate building orders for payer provinces")
		var before_tr: float = float(s1.get("treasury", 0.0))
		if before_tr < float(cands[0].cost):
			s1["treasury"] = float(cands[0].cost) + 500.0
		var spent_w: float = SectWorks.build_best(gd, db, s1, float(cands[0].cost) + 10.0, 1203, 0, -1, s1_provs)
		assert_true(spent_w > 0.0, "SectWorks.build_best places and funds an order")
		var due: float = SectWorks.upkeep_due(gd, db, s1)
		assert_true(due > 0.0, "SectWorks.upkeep_due reports nonzero upkeep after building")
		var burned: float = SectWorks.upkeep(gd, db, money)
		assert_true(burned >= 0.0 and (saw_works_upkeep or float(s1.get("works_due", 0.0)) > 0.0), "SectWorks.upkeep runs and tracks works_due")

	# 4. Verify SectAdmission.fill_claims partitions a candidate pool cleanly by root admission & score
	var pool: Array = []
	for idx in 6:
		var el: String = ["kim", "moc", "thuy", "hoa", "tho", "hoa"][idx]
		var cand_c := TestFixtures.character({el: 60.0}, 60, 0, 0)
		cand_c.id = "cand_%d" % idx
		pool.append(cand_c)
	var sect_order: Array = greats.slice(0, 2)
	var claims := {str(sect_order[0].id): 2, str(sect_order[1].id): 2}
	var adm: Dictionary = SectAdmission.fill_claims(gd, sect_order, claims, pool)
	var admitted_total: int = 0
	for k in (adm.admitted as Dictionary).keys():
		var arr: Array = adm.admitted[k]
		assert_true(arr.size() <= int(claims.get(k, 0)), "admitted count respects claims cap for %s" % k)
		for picked in arr:
			assert_true(SectAdmission.admits_outer(gd, db.get_record("sects", str(k)), (picked as Character).linh_can),
				"every admitted candidate satisfies admits_outer")
		admitted_total += arr.size()
	assert_eq(admitted_total + (adm.loose as Array).size(), pool.size(), "fill_claims partitions pool into admitted + loose")
