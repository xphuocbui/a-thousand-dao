extends DaoTestSuite
## Regression tests for BL-1 balance & autoplay follow-ups:
## 1. CraftEconomy.settle() zero-demand equilibrium drift (no pill5 ceiling-lock at p_hi).
## 2. Advisor.ingredient_status() plots-full partial-growing status (never misleading plant a seed).
## 3. Autoplay Runner guards: >25% breakthrough herb relocation guard, obsolete plot reclamation,
##    and tech_blacklist / market access filtering in maybe_technique().

const Autoplay := preload("res://tools/balance/autoplay.gd")


func _make_minimal_market_db(pill5_p: float, pill5_cover: float) -> Dictionary:
	var db := WorldDB.new()
	var m := {
		"id": "mk:s1",
		"sect_id": "s1",
		"regions": ["r1"],
		"fill": [1.0, 1.0, 1.0, 1.0, 1.0],
		"classes": {},
		"crafted": {
			"pill5": {
				"kind": "pill",
				"tier": 5,
				"p": pill5_p,
				"cover": pill5_cover,
				"stock": 0.0,
				"out": 0.0,
				"d_min": 60.0,
				"plan": 0.0,
				"plan_ref": 0.0,
				"fill_now": 1.0,
			},
		},
		"player": {},
	}
	db.put(WorldEconomy.TABLE, m)
	return {"db": db, "market": m}


func test_craft_economy_settle_zero_demand_drifts_to_equilibrium_not_ceiling() -> void:
	var gd := game_data()
	var fx_hi: Dictionary = _make_minimal_market_db(2.5, 0.0)
	var db_hi: WorldDB = fx_hi.db
	var m_hi: Dictionary = fx_hi.market
	var heads_zero := {"mk:s1": [100, 20, 5, 1, 0]}

	var prev_p: float = float(m_hi.crafted.pill5.p)
	for _s in 12:
		CraftEconomy.settle(gd, db_hi, heads_zero, [m_hi], {})
		var cur_p: float = float(m_hi.crafted.pill5.p)
		assert_eq(float(m_hi.crafted.pill5.d), 0.0, "zero R4 heads -> zero pill5 demand")
		assert_true(cur_p < prev_p, "pinned pill5 price drifts down toward 1.0 on zero demand (%.4f -> %.4f)" % [prev_p, cur_p])
		assert_true(cur_p >= 1.0 - 1e-6, "drifts monotonically toward 1.0 without overshooting below 1.0")
		prev_p = cur_p
	assert_true(float(m_hi.crafted.pill5.p) < 1.3, "after 12 zero-demand seasons pill5 has clearly decayed from 2.5 ceiling (got %.4f)" % float(m_hi.crafted.pill5.p))

	# Starting at equilibrium 1.0 with zero demand stays at 1.0 (never ratchets to ceiling).
	var fx_eq: Dictionary = _make_minimal_market_db(1.0, 0.0)
	var db_eq: WorldDB = fx_eq.db
	var m_eq: Dictionary = fx_eq.market
	for _s in 8:
		CraftEconomy.settle(gd, db_eq, heads_zero, [m_eq], {})
	assert_near(float(m_eq.crafted.pill5.p), 1.0, 1e-6, "zero-demand pill5 starting at 1.0 remains at 1.0")


func test_craft_economy_settle_positive_demand_still_responds_to_scarcity() -> void:
	var gd := game_data()
	var fx: Dictionary = _make_minimal_market_db(1.0, 0.0)
	var db: WorldDB = fx.db
	var m: Dictionary = fx.market
	var heads_r4 := {"mk:s1": [100, 20, 5, 1, 2]}
	CraftEconomy.settle(gd, db, heads_r4, [m], {})
	assert_true(float(m.crafted.pill5.d) > 0.0, "R4 elders generate positive pill5 demand")
	assert_true(float(m.crafted.pill5.p) > 1.0, "positive demand with zero stock still raises price toward scarcity ceiling")


func test_advisor_partial_growing_when_plots_full_avoids_plant_seed() -> void:
	var s := TestFixtures.cached_session(4242, {"mode": "roll", "name": "BL1Advisor", "gender": "male", "origin": "gia_toc"})
	s.pending_event = {}
	var c: Character = s.player
	c.realm_index = 2
	c.location_id = c.home_id
	for it in s.db.items_of(c.id).duplicate():
		if str(it.get("kind", "")) == "herb":
			s.db.remove("items", str(it.id))
	var sh: StatSheet = s.sheet()
	var n_plots: int = s.field.plot_count(c, sh)
	assert_true(n_plots >= 1, "player has at least 1 active plot")
	for pi in n_plots:
		var h: Dictionary = s.items.herb("anh_tam_lien", 10.0)
		h["owner_id"] = c.id
		h["plot"] = pi
		s.db.add("items", h)
	assert_eq(s.field.free_plot(c, sh), -1, "precondition: all active plots are occupied")

	var ing := {"herb": "anh_tam_lien", "min_age": 60.0, "qty": n_plots + 2}
	var st: Dictionary = Advisor.ingredient_status(s, c, sh, ing)
	assert_false(bool(st.get("ready", true)), "partial growing herb is not ready")
	assert_eq(str(st.get("command", "")), "", "plots-full partial growing emits empty command")
	assert_true(str(st.get("text", "")).contains("growing"), "reports growing status: %s" % str(st.text))
	assert_true(str(st.get("text", "")).contains("plots full"), "reports plots full: %s" % str(st.text))
	assert_false(str(st.get("text", "")).contains("plant a seed"), "never falls through to misleading plant a seed: %s" % str(st.text))
	s.shutdown()


func test_autoplay_relocate_guard_plot_reclaim_and_tech_blacklist() -> void:
	var s := TestFixtures.cached_session(4242, {"mode": "roll", "name": "BL1Bot", "gender": "male", "origin": "gia_toc"})
	s.pending_event = {}
	var gd: GameData = s.gd
	var c: Character = s.player
	var runner := Autoplay.Runner.new(gd, TestFixtures.tree(), {})
	var st: Dictionary = Autoplay.Runner.make_state(4242, "gia_toc")

	# 1. Relocation guard: planted breakthrough main herb > 25% grown blocks maybe_relocate_home().
	c.realm_index = 0
	c.location_id = c.home_id
	for it in s.db.items_of(c.id).duplicate():
		if str(it.get("kind", "")) == "herb":
			s.db.remove("items", str(it.id))
	var h_prog: Dictionary = s.items.herb("hoang_tinh_sam", 15.0)   # 15 / 40 = 37.5% > 25%
	h_prog["owner_id"] = c.id
	h_prog["plot"] = 0
	s.db.add("items", h_prog)
	var pl_r0: Dictionary = runner.plan(s)
	assert_true(runner._has_progressed_breakthrough_herb(s, pl_r0, 0.25), "hoang_tinh_sam at 15y/40y exceeds 25% threshold")
	st["relocate_target"] = "some_other_place"
	assert_false(runner.maybe_relocate_home(s, st, pl_r0), "maybe_relocate_home refuses to relocate while breakthrough herb > 25% grown")
	assert_eq(str(st.get("relocate_target", "")), "", "clears pending relocate_target when breakthrough herb is > 25% grown")

	# 2. Plot reclamation: R2 player with full plots of obsolete hoang_tinh_sam uproots lowest-progress
	#    plot to plant needed anh_tam_lien.
	var plantable_home: String = ""
	for p in s.db.all("places"):
		if not bool(p.get("sealed", false)) and bool(HerbFit.fit(gd, gd.herb("anh_tam_lien"), p, s.db).get("plantable", false)):
			plantable_home = str(p.id)
			break
	assert_true(plantable_home != "", "continent has a place where anh_tam_lien is plantable")
	c.realm_index = 2
	c.home_id = plantable_home
	c.location_id = plantable_home
	c.linh_thach = 5000
	for it in s.db.items_of(c.id).duplicate():
		if str(it.get("kind", "")) == "herb":
			s.db.remove("items", str(it.id))
	var sh: StatSheet = s.sheet()
	var n_plots: int = s.field.plot_count(c, sh)
	for pi in n_plots:
		var obs: Dictionary = s.items.herb("hoang_tinh_sam", 1.0 + float(pi))
		obs["owner_id"] = c.id
		obs["plot"] = pi
		s.db.add("items", obs)
	var pl_r2: Dictionary = runner.plan(s)
	var tended: bool = runner.tend_field(s, pl_r2)
	assert_true(tended, "tend_field reclaims obsolete plots for R2 anh_tam_lien")
	var planted_atl: int = s.field.planted(c).values().filter(func(h): return str(h.template) == "anh_tam_lien").size()
	assert_true(planted_atl >= 1, "at least one anh_tam_lien planted after reclaiming obsolete plots (got %d)" % planted_atl)

	# 3. Blacklist guard: a failed buy() blacklists manual for 10 years, clears tech_price,
	#    and subsequent maybe_technique() calls respect the tech_blacklist cooldown.
	assert_true(st.has("tech_blacklist"), "make_state initializes tech_blacklist")
	var mkt_pid: String = ""
	for p in s.db.all("places"):
		if bool(p.get("market", false)) and bool(s.market.market_access_check(str(p.id), c.sect_id).get("ok", false)):
			mkt_pid = str(p.id)
			break
	assert_true(mkt_pid != "", "session has an accessible market place")
	c.realm_index = 0
	c.location_id = mkt_pid
	c.techniques.clear()
	c.main_tech = ""
	c.linh_thach = 1000000
	st["target"] = ""
	s.pending_perk_offer.clear()
	s.pending_way_glimpse = {}
	s.pending_mercy = {}
	for it in s.db.items_of(c.id).duplicate():
		if not c.equipped.has(str(it.id)):
			s.db.remove("items", str(it.id))
	if s.knowledge != null:
		s.knowledge.places = {mkt_pid: true}
	else:
		for p in s.db.all("places"):
			if bool(p.get("market", false)) and str(p.id) != mkt_pid:
				for it in s.market.stock(str(p.id)).duplicate():
					if str(it.get("kind", "")) == "cong_phap":
						s.db.remove("items", str(it.id))
	for it in s.market.stock(mkt_pid).duplicate():
		if str(it.get("kind", "")) == "cong_phap":
			s.db.remove("items", str(it.id))
	var want_tier: int = CongPhap.par_tier(gd, c.realm_index)
	var strong_el: String = c.linh_can.strongest_element()
	var rng_bl := RandomNumberGenerator.new()
	rng_bl.seed = 9001
	var manual: Dictionary = s.items.cong_phap(rng_bl, want_tier, [strong_el], "", {"kind": "main"})
	manual["owner_id"] = Market.owner_of(mkt_pid)
	var manual_id: String = s.db.add("items", manual)
	var tech_id: String = str(manual.get("tech_id", ""))
	var bl_key: String = "%s|%s" % [mkt_pid, tech_id]
	# Block s.buy() deterministically via pending_event so maybe_technique hits the failed-buy branch.
	s.pending_event = {"id": "test_block_buy", "title": "Block Buy"}
	st["tech_price"] = 999
	var y_before: int = s.year
	assert_false(runner.maybe_technique(s, st), "failed buy in maybe_technique returns false")
	assert_eq(int(st.get("tech_price", -1)), 0, "failed buy clears tech_price")
	var bl: Dictionary = st.get("tech_blacklist", {})
	assert_eq(int(bl.get(manual_id, -1)), y_before + 10, "failed buy blacklists manual id for 10 years")
	assert_eq(int(bl.get(bl_key, -1)), y_before + 10, "failed buy blacklists place|tech_id key for 10 years")
	# Once the block is cleared, maybe_technique must still skip the manual during the 10-year cooldown.
	s.pending_event = {}
	assert_false(runner.maybe_technique(s, st), "blacklisted manual is skipped during cooldown")
	assert_eq(int(st.get("tech_price", -1)), 0, "blacklisted manual leaves tech_price at 0 during cooldown")
	assert_eq(str(s.db.get_record("items", manual_id).get("owner_id", "")), Market.owner_of(mkt_pid), "blacklisted manual stays on shelf during cooldown")
	# Once the cooldown expires, maybe_technique buys and learns the manual.
	s.year = y_before + 10
	assert_false(runner.maybe_technique(s, st), "post-cooldown purchase completes locally without setting travel target")
	assert_eq(int(st.get("tech_price", -1)), 0, "successful purchase clears tech_price")
	assert_true(c.techniques.has(tech_id), "post-cooldown maybe_technique buys and learns the manual")
	s.shutdown()
