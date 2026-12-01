extends DaoTestSuite
## M1 Artifact Refining Story 006 (m1-ar-006) Integration Tests:
## AC-1: GameSession refining actions (1-season + 0-season learn_blueprint + 0-LT discard_bound_artifact),
##       ADR-0006 pure-peek GameQuery.refining_view / refining_preview / refining_autofill deep-copy & perf.
## AC-2: Formula I origin_market (V_struct only & tie-breaks), MoneyLedger Formula H conservation (|gap| < 1e-6)
##       across player fuel, Master Commissions (held / in-market / unheld off-market / off-continent),
##       earth_fire_furnace build/raise/upkeep, WorldMoney.season step 4b pool burn + AC-RE-29 clamp,
##       CraftEconomy v_mat[t] migration, and WorldEconomy._calibrate() (AC-RE-51).
## AC-3: Multi-season Step 9b (closed_door, cultivate, travel, _advance_world_only), Continue-mode succeed_heir()
##       lazy-to-ticked Natal materialization (active & paused), SAVE_VERSION = 3 round-trip (both natal_paused
##       states), idempotent legacy nurtured_id/nurture_years migration (incl. negative & orphan sanitization),
##       and RatingService.build_sig() canonical Natal fields.
## Spec: design/gdd/artifact-refining.md (Rules 2, 5-11, AC-AR-13b, AC-AR-15, AC-AR-16).


var _base_save: String = ""


func before() -> void:
	var gd := game_data()
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	s.ratings_background = false
	s.new_game(6061, {"mode": "roll", "name": "LuyệnKhíSư", "gender": "male", "origin": "tan_tu"})
	_base_save = JSON.stringify(s.to_dict(), "", false, true)
	s.shutdown()


func _make_session(seed_val: int = 6061) -> GameSession:
	var gd := game_data()
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	s.ratings_background = false
	s.load_dict(JSON.parse_string(_base_save))
	s.rng.seed = seed_val
	s.pending_event = {}
	s.pending_mercy = {}
	s.player.equipped.clear()
	s.player.equip_slots.clear()
	s.player.natal_item_id = ""
	s.player.natal_seasons = 0
	s.player.natal_paused = false
	s.player.natal_attuned_this_season = false
	s.player.tam_ma = 0.0
	s.player.linh_thach = 500000
	s.player.realm_index = 2
	s.player.stage = 0
	s.player.skills["luyen_khi"] = {"level": 6, "xp": 0.0}
	s.player.linh_can.elements["kim"] = 60.0
	s.player.linh_can.elements["hoa"] = 60.0
	s.player.linh_can.elements["thuy"] = 40.0
	s.sync_player()
	return s


func _add_mat(s: GameSession, tpl: String, qty: int, origin_mkt: String = "") -> String:
	var m: Dictionary = s.items.material(tpl, qty)
	m["owner_id"] = s.player.id
	if origin_mkt != "":
		m["origin_market"] = origin_mkt
	return s.db.add("items", m)


func _add_artifact(s: GameSession, base_id: String, tier: int, grade: int, extra: Dictionary = {}) -> String:
	var rec: Dictionary = {
		"kind": "artifact",
		"name": str(extra.get("name", "Test %s" % base_id)),
		"base": base_id,
		"element": str(extra.get("element", "kim")),
		"tier": tier,
		"grade": grade,
		"attack": float(extra.get("attack", 80.0)),
		"defense": float(extra.get("defense", 20.0)),
		"affixes": extra.get("affixes", []).duplicate(true),
		"owner_id": str(extra.get("owner_id", s.player.id)),
		"value": int(extra.get("value", 200)),
		"bound": bool(extra.get("bound", false)),
	}
	for k in extra:
		if not rec.has(k):
			rec[k] = extra[k]
	s.items.recompute_artifact_stats(rec)
	return s.db.add("items", rec)


static func _session_json(s: GameSession) -> String:
	return JSON.stringify(s.to_dict(), "", false, true)


# --- AC-1: GameSession actions, discard_bound_artifact, & ADR-0006 pure-peek GameQuery ---


func test_ac1_gamequery_pure_peek_deep_copy_isolation_and_perf() -> void:
	var s := _make_session(6101)
	var c: Character = s.player

	# Populate a 200-item inventory (materials, artifacts, blueprints)
	for i in 160:
		var tpl: String = "tinh_thiet" if (i % 3 == 0) else ("xich_dong" if (i % 3 == 1) else "huyen_thiet")
		_add_mat(s, tpl, 2, "mk:s_%d" % (i % 4))
	for j in 35:
		_add_artifact(s, "phi_kiem", j % 3, j % 3, {"name": "Spare Blade %d" % j, "bound": j % 2 == 0})
	var bp1: Dictionary = s.items.artifact_blueprint("blade-whetted-ring")
	bp1["owner_id"] = c.id
	s.db.add("items", bp1)
	c.learn_blueprint_id("blade-whetted-ring")
	var sword_id: String = _add_artifact(s, "phi_kiem", 1, 2, {"name": "Natal Edge", "element": "kim"})
	c.equipped = [sword_id]
	c.equip_slots = {sword_id: "weapon"}
	c.grant_capability(3)
	s.sync_player()

	# Verify cap_3_slot_active strictly keyed on natal_item_id != ""
	var view_unattuned: Dictionary = GameQuery.refining_view(s)
	assert_true(bool(view_unattuned.natal.has_cap_3), "has_cap_3 is true")
	assert_false(bool(view_unattuned.natal.cap_3_slot_active), "cap_3_slot_active is false when unattuned")

	# Attune directly in state for pure-peek check
	c.natal_item_id = sword_id
	c.natal_seasons = 16
	s.sync_player()

	var before_json: String = _session_json(s)
	var before_rng: int = s.rng.state
	var items_n: int = s.db.items_of(c.id).size()
	assert_true(items_n >= 195, "inventory has ~200 items (%d)" % items_n)

	# Cold refining_view timing (<= 50 ms guardrail)
	s._read_cache.clear()
	var t0_view: int = Time.get_ticks_usec()
	var view1: Dictionary = GameQuery.refining_view(s)
	var view_ms: float = float(Time.get_ticks_usec() - t0_view) / 1000.0
	assert_true(view_ms <= 50.0, "GameQuery.refining_view completed in %.2f ms (<= 50 ms on %d items)" % [view_ms, items_n])
	assert_true(bool(view1.natal.cap_3_slot_active), "cap_3_slot_active is true when attuned with Cap #3")
	var found_natal: bool = false
	for art in Array(view1.artifacts):
		if str(art.item_id) == sword_id:
			assert_true(bool(art.is_natal), "is_natal true strictly for c.natal_item_id")
			found_natal = true
		else:
			assert_false(bool(art.is_natal), "is_natal false for non-natal artifacts")
	assert_true(found_natal, "natal sword present in refining_view.artifacts")

	# Pure autofill + preview timing (<= 16 ms guardrail)
	var fill1: Dictionary = GameQuery.refining_autofill(s, {"op": Refinery.OP_CUSTOM, "tier": 1})
	assert_true(bool(fill1.ok), "refining_autofill succeeds for T1 custom forge")
	var preview_cfg := {
		"op": Refinery.OP_CUSTOM,
		"base_id": "phi_kiem",
		"tier": 1,
		"bound_mode": "personal",
		"mats": fill1.mats,
	}
	var t0_prev: int = Time.get_ticks_usec()
	var prev1: Dictionary = GameQuery.refining_preview(s, preview_cfg)
	var prev_ms: float = float(Time.get_ticks_usec() - t0_prev) / 1000.0
	print("[PERF] GameQuery 200-item (%d items): refining_view=%.2f ms, refining_preview=%.2f ms" % [items_n, view_ms, prev_ms])
	assert_true(prev_ms <= 16.0, "GameQuery.refining_preview completed in %.2f ms (<= 16 ms)" % prev_ms)
	assert_true(bool(prev1.ok), "refining_preview ok for valid T1 config")
	assert_true(prev1.p_breakdown is Dictionary and (prev1.p_breakdown as Dictionary).has("steps"), "p_breakdown is Breakdown.to_dict()")
	assert_true(int(prev1.personal_fuel) > 0 and int(prev1.unbound_fuel) > 0, "side-by-side personal & unbound fuel returned")
	assert_eq(int(prev1.fuel_total), int(prev1.personal_fuel), "personal mode selects personal_fuel")
	assert_true(Array(prev1.confirm_reasons).has("bind_on_forge"), "personal forge flags bind_on_forge confirm reason")

	# Deep-copy isolation: mutating returned dictionaries must NOT contaminate subsequent calls
	view1["context"]["place_name"] = "CORRUPTED"
	(view1["materials"] as Array).clear()
	(view1["artifacts"] as Array).clear()
	prev1["p_breakdown"]["total"] = -999.0
	(prev1["advisories"] as Array).append("POISON")
	(fill1["mats"] as Array).clear()

	var view2: Dictionary = GameQuery.refining_view(s)
	var prev2: Dictionary = GameQuery.refining_preview(s, preview_cfg)
	var fill2: Dictionary = GameQuery.refining_autofill(s, {"op": Refinery.OP_CUSTOM, "tier": 1})
	assert_true(str(view2.context.place_name) != "CORRUPTED", "mutating view1 did not corrupt cached view")
	assert_true(Array(view2.materials).size() >= 160, "materials list intact after mutating view1")
	assert_true(float(prev2.p_breakdown.total) > 0.0, "preview breakdown intact after mutating prev1")
	assert_false(Array(prev2.advisories).has("POISON"), "advisories intact after mutating prev1")
	assert_false(Array(fill2.mats).is_empty(), "autofill mats intact after mutating fill1")

	# ADR-0006 byte-identical world & RNG after all GameQuery calls
	assert_eq(s.rng.state, before_rng, "GameQuery reads consume 0 RNG draws")
	assert_eq(_session_json(s), before_json, "session.to_dict() is byte-identical before and after GameQuery reads")
	s.shutdown()


func test_ac1_discard_bound_artifact_guards_unique_timer_and_natal_reset() -> void:
	var s := _make_session(6102)
	var c: Character = s.player

	# Create bound non-quest Natal artifact, bound unique artifact, bound quest token, unbound artifact, active-quest artifact
	var bound_natal_id: String = _add_artifact(s, "phi_kiem", 1, 2, {"name": "Soul Blade", "bound": true})
	var unbound_id: String = _add_artifact(s, "phi_kiem", 1, 1, {"name": "Free Blade", "bound": false})
	var quest_art_id: String = _add_artifact(s, "phi_kiem", 1, 2, {"name": "Quest Blade", "bound": true})
	for existing_uniq in s.db.find("items", func(it): return str(it.get("named", "")) == "bt-fisher-sword"):
		s.db.remove("items", str(existing_uniq.id))
	var uniq_art: Dictionary = s.items.named_artifact("bt-fisher-sword", 1, s.db)
	assert_false(uniq_art.is_empty(), "named_artifact created bt-fisher-sword")
	uniq_art["owner_id"] = c.id
	uniq_art["bound"] = true
	var bound_unique_id: String = s.db.add("items", uniq_art)
	var quest_token_id: String = s.db.add("items", {
		"kind": "quest_token",
		"name": "Sect Seal Token",
		"owner_id": c.id,
		"bound": true,
		"value": 0,
	})
	var active_q_id: String = s.quests.put_quest({
		"player_id": c.id,
		"state": "active",
		"stages_done": 0,
		"stages": [{"kind": "deliver", "item_id": quest_art_id}],
	})
	assert_true(active_q_id != "", "active quest created")

	c.equipped = [bound_natal_id]
	c.equip_slots = {bound_natal_id: "weapon"}
	c.natal_item_id = bound_natal_id
	c.natal_seasons = 24
	c.tam_ma = 5.0
	s.sync_player()

	var lt_before: int = c.linh_thach
	var season_before: int = s.season_index()
	var rng_before: int = s.rng.state

	# Refused under event_waiting
	s.pending_event = {"id": "ev_block", "title": "Blocking"}
	var r_ev: Dictionary = s.discard_bound_artifact(bound_natal_id)
	assert_false(bool(r_ev.ok), "discard refused under event_waiting")
	assert_eq(str(r_ev.get("reason", "")), "event_waiting", "event_waiting reason")
	s.pending_event = {}

	# Refused on bound quest token (non-artifact)
	var r_tok: Dictionary = s.discard_bound_artifact(quest_token_id)
	assert_false(bool(r_tok.ok), "quest token cannot be discarded")
	assert_true(s.db.has_record("items", quest_token_id), "quest token remains intact")

	# Refused on unbound artifact
	var r_unb: Dictionary = s.discard_bound_artifact(unbound_id)
	assert_false(bool(r_unb.ok), "unbound artifact refused by discard_bound_artifact")
	assert_eq(str(r_unb.get("code", "")), "not_bound", "not_bound code")

	# Refused on active-quest-referenced bound artifact
	var r_q: Dictionary = s.discard_bound_artifact(quest_art_id)
	assert_false(bool(r_q.ok), "active-quest bound artifact refused")
	assert_eq(str(r_q.get("reason", "")), "Required by active quest", "exact active quest refusal reason")
	assert_true(s.db.has_record("items", quest_art_id), "active quest artifact remains intact")

	# Succeeds on bound attuned Natal artifact: 0 LT, 0 seasons, 0 RNG, resets Natal with +0 heart_demon
	var r_ok: Dictionary = s.discard_bound_artifact(bound_natal_id)
	assert_true(bool(r_ok.ok), "bound non-quest artifact discarded cleanly")
	assert_eq(int(r_ok.lt_gained), 0, "0 LT received on discard")
	assert_eq(c.linh_thach, lt_before, "purse unchanged")
	assert_eq(s.season_index(), season_before, "0 seasons elapsed")
	assert_eq(s.rng.state, rng_before, "0 RNG draws")
	assert_false(s.db.has_record("items", bound_natal_id), "non-unique bound artifact removed from WorldDB")
	assert_eq(c.natal_item_id, "", "Natal bond reset on discard")
	assert_eq(c.natal_seasons, 0, "natal_seasons reset to 0")
	assert_near(c.tam_ma, 5.0, 1e-6, "+0 heart_demon on voluntary discard")
	assert_true(bool(r_ok.natal_reset), "result reports natal_reset")

	# Succeeds on bound unique artifact: starts unique_return_years = 50 cooldown
	var r_uniq: Dictionary = s.discard_bound_artifact(bound_unique_id)
	assert_true(bool(r_uniq.ok), "bound unique artifact discarded cleanly")
	assert_true(bool(r_uniq.unique), "result marks unique")
	assert_eq(int(r_uniq.unique_return_years), 50, "unique_return_years == 50")
	assert_false(s.db.items_of(c.id).any(func(it): return str(it.id) == bound_unique_id), "unique artifact no longer owned by player")
	assert_false(s.items.named_available(s.db, "bt-fisher-sword", s.year), "unique unavailable immediately after discard")
	assert_false(s.items.named_available(s.db, "bt-fisher-sword", s.year + 49), "unique unavailable after 49 years")
	assert_true(s.items.named_available(s.db, "bt-fisher-sword", s.year + 50), "unique returns after 50 years")
	s.shutdown()


func test_ac1_session_refining_actions_learn_blueprint_and_1_season_flow() -> void:
	var s := _make_session(6103)
	var c: Character = s.player
	var bp: Dictionary = s.items.artifact_blueprint("blade-whetted-ring")
	bp["owner_id"] = c.id
	var bp_id: String = s.db.add("items", bp)

	# learn_blueprint refused on event_waiting
	s.pending_event = {"id": "ev_bp", "title": "Blocking"}
	var r_ev: Dictionary = s.learn_blueprint(bp_id)
	assert_false(bool(r_ev.ok), "learn_blueprint refused on event_waiting")
	assert_eq(str(r_ev.get("reason", "")), "event_waiting", "event_waiting reason")
	s.pending_event = {}

	# learn_blueprint allowed at < 50% focus (0 seasons, 0 RNG)
	s.season_time_used = 0.75
	c.season_time_used = 0.75
	var s0: int = s.season_index()
	var rng0: int = s.rng.state
	var r_bp: Dictionary = s.learn_blueprint(bp_id)
	assert_true(bool(r_bp.ok), "learn_blueprint succeeds at < 50% focus")
	assert_eq(s.season_index(), s0, "learn_blueprint consumes 0 seasons")
	assert_eq(s.rng.state, rng0, "learn_blueprint consumes 0 RNG draws")
	assert_true(c.has_blueprint("blade-whetted-ring"), "blueprint added to known_blueprints")

	# 1-season custom_forge refused at > 0.50 focus, accepted at 0.50 focus
	_add_mat(s, "tinh_thiet", 10)
	var r_low_f: Dictionary = s.custom_forge("phi_kiem", 0)
	assert_false(bool(r_low_f.ok), "custom_forge refused at < 50% focus")
	assert_eq(str(r_low_f.get("code", "")), "insufficient_focus_time", "focus refusal code")

	s.season_time_used = 0.50
	c.season_time_used = 0.50
	var r_cf: Dictionary = s.custom_forge("phi_kiem", 0, {"bound_mode": "personal"})
	assert_true(bool(r_cf.ok), "custom_forge succeeds at 50% focus")
	assert_eq(s.season_index(), s0 + 1, "custom_forge passes 1 season")
	s.shutdown()


# --- AC-2: Formula I origin_market, MoneyLedger Formula H, WorldMoney step 4b, AC-RE-51 ---


func test_ac2_formula_i_origin_market_structural_only_and_ties() -> void:
	var s := _make_session(6201)
	var c: Character = s.player
	var rf: Refinery = s.refinery
	c.learn_blueprint_id("blade-whetted-ring")

	# Tier 1 Named Forge (min_rarity = 2, v_req = ceil(120 * 1.2) = 144):
	# Structural R2 xich_dong from mkt_a (5 * 30 = 150) + higher-value R1 catalyst tinh_thiet from mkt_bad (14 * 15 = 210)
	var m_struct: String = _add_mat(s, "xich_dong", 5, "mkt_a")
	var m_cat: String = _add_mat(s, "tinh_thiet", 14, "mkt_bad")
	var om1: String = rf.origin_market_of_structural(c, [
		{"id": m_struct, "take": 5},
		{"id": m_cat, "take": 14},
	], 2, "mkt_c")
	assert_eq(om1, "mkt_a", "Formula I ignores higher-value low-rarity catalyst mkt_bad and picks structural mkt_a")

	# Tied max-value structural stacks from mkt_a and mkt_b:
	var s_a: String = _add_mat(s, "xich_dong", 5, "mkt_a")
	var s_b: String = _add_mat(s, "xich_dong", 5, "mkt_b")
	var s_a2: String = _add_mat(s, "xich_dong", 5, "mkt_a")
	assert_eq(rf.origin_market_of_structural(c, [{"id": s_a, "take": 5}, {"id": s_b, "take": 5}], 2, "mkt_c"), "mkt_c",
		"tied distinct origins resolve to current market mkt_c")
	assert_eq(rf.origin_market_of_structural(c, [{"id": s_a, "take": 5}, {"id": s_a2, "take": 5}], 2, "mkt_c"), "mkt_a",
		"tied shared origin resolves to mkt_a")

	# No local market: lexicographical lowest origin wins ("mkt_a" < "mkt_b")
	c.location_id = ""
	assert_eq(rf.origin_market_of_structural(c, [{"id": s_b, "take": 5}, {"id": s_a, "take": 5}], 2, ""), "mkt_a",
		"tied distinct origins with no local market break lexicographically to mkt_a")
	s.shutdown()


func test_ac2_money_ledger_conservation_player_fuel_commissions_furnace_and_off_continent() -> void:
	var gd := game_data()
	var s := _make_session(6202)
	var c: Character = s.player
	var db: WorldDB = s.db
	var money := MoneyLedger.new(db, c)
	assert_true(db.count(WorldEconomy.TABLE) > 0, "continent session has markets")

	# 1. Player custom forge fuel routes via MoneyLedger.player_pay -> burned["burn_craft"] with |gap| == 0
	money.open_season()
	var m_t0: String = _add_mat(s, "tinh_thiet", 10, "mkt_a")
	var r_cf: Dictionary = s.refinery.custom_forge(c, s.sheet(), s.rng, "phi_kiem", 0, {
		"materials": [{"id": m_t0, "take": 2}],
		"bound": true,
	})
	assert_true(bool(r_cf.ok), "on-continent custom forge executed")
	var books1: Dictionary = money.books()
	assert_near(float(books1.burned.get("burn_craft", 0.0)), float(r_cf.fuel), 1e-6, "custom forge fuel booked under burn_craft")
	assert_near(float(money.season_check().gap), 0.0, 1e-6, "Formula H gap == 0 after custom forge")

	# 2. Master Refiner Commission — all 3 on-continent seat variants:
	var markets: Array = WorldEconomy._sorted_markets(db)
	var m0: Dictionary = markets[0]
	var sect_id: String = str(m0.sect_id)
	var reg_in_mkt: String = str(m0.regions.keys()[0])

	# (a) Held seat ("sect:<holder_id>")
	var held_pid: String = db.add("places", {
		"name": "Held Forge Seat",
		"kind": "sect_seat",
		"region_id": reg_in_mkt,
		"holder": sect_id,
		"halls": {"artifact_forge": 2},
	})
	# (b) Unheld in-market seat ("pool:<sect_id>")
	var unheld_mkt_pid: String = db.add("places", {
		"name": "Unheld Market Forge Seat",
		"kind": "town",
		"region_id": reg_in_mkt,
		"holder": "",
		"halls": {"artifact_forge": 2},
	})
	# (c) On-continent unheld off-market seat (region has no great-sect holder -> market_sect_of == "")
	var wild_rid: String = db.add("regions", {"name": "Wild Off-Market", "holder": "", "centre_tile": [0, 0]})
	var unheld_off_pid: String = db.add("places", {
		"name": "Unheld Off-Market Forge Seat",
		"kind": "town",
		"region_id": wild_rid,
		"holder": "",
		"halls": {"artifact_forge": 2},
	})
	assert_eq(MoneyLedger.market_sect_of(db, unheld_off_pid), "", "precondition: unheld_off_pid has market_sect_of == ''")

	# Add a CF resident NPC at each unheld seat so seat_max_tier >= 2
	db.add("people", {"name": "Master A", "alive": true, "is_player": false, "is_beast": false, "realm_index": 2, "location_id": unheld_mkt_pid, "linh_thach": 0.0})
	db.add("people", {"name": "Master B", "alive": true, "is_player": false, "is_beast": false, "realm_index": 2, "location_id": unheld_off_pid, "linh_thach": 0.0})

	for case_d in [
		{"pid": held_pid, "want_payee": "sect:" + sect_id, "want_cause": "refining_commission", "label": "held seat"},
		{"pid": unheld_mkt_pid, "want_payee": "pool:" + sect_id, "want_cause": "refining_commission", "label": "unheld in-market seat"},
		{"pid": unheld_off_pid, "want_payee": "", "want_cause": "burn_craft", "label": "unheld off-market seat"},
	]:
		c.location_id = str(case_d.pid)
		var sw: String = _add_artifact(s, "phi_kiem", 0, 1, {"element": "kim"})
		var mm: String = _add_mat(s, "huyen_thiet", 10)
		money.open_season()
		var payee_before: float = money.balance(str(case_d.want_payee)) if str(case_d.want_payee) != "" else 0.0
		var r_cm: Dictionary = s.refinery.commission_tier_raise(c, s.sheet(), s.rng, sw, {
			"materials": [{"id": mm, "take": 4}],
		})
		assert_true(bool(r_cm.ok), "%s commission executed: %s" % [case_d.label, str(r_cm.get("reason", ""))])
		assert_eq(str(r_cm.fee_payee), str(case_d.want_payee), "%s payee matches" % case_d.label)
		assert_eq(str(r_cm.fee_cause), str(case_d.want_cause), "%s cause matches" % case_d.label)
		var b_cm: Dictionary = money.books()
		assert_false(b_cm.burned.has("refining_commission"), "%s never burns under refining_commission" % case_d.label)
		if str(case_d.want_payee) != "":
			assert_near(money.balance(str(case_d.want_payee)) - payee_before, float(r_cm.commission_fee), 1e-6, "%s received exact fee" % case_d.label)
			assert_near(float(b_cm.burned.get("burn_craft", 0.0)), float(r_cm.fuel_base), 1e-6, "%s 1.0x fuel under burn_craft" % case_d.label)
		else:
			assert_near(float(b_cm.burned.get("burn_craft", 0.0)), float(r_cm.fuel_base + r_cm.commission_fee), 1e-6, "%s both 1.0x fuel and 0.5x fee under burn_craft" % case_d.label)
		assert_near(float(money.season_check().gap), 0.0, 1e-6, "%s Formula H gap == 0" % case_d.label)

	# 3. earth_fire_furnace build, raise, and seasonal upkeep route via burn_craft with |gap| == 0
	var home_p: Dictionary = db.get_record("places", c.home_id)
	c.location_id = c.home_id
	_add_mat(s, "xich_dong", 10)
	_add_mat(s, "huyen_thiet", 10)
	money.open_season()
	var r_f1: Dictionary = MapWorks.build(gd, db, c, home_p, Refinery.FURNACE_WORK_ID)
	assert_true(bool(r_f1.ok), "earth_fire_furnace L1 built: %s" % str(r_f1.lines))
	var r_f2: Dictionary = MapWorks.build(gd, db, c, home_p, Refinery.FURNACE_WORK_ID)
	assert_true(bool(r_f2.ok), "earth_fire_furnace L2 raised: %s" % str(r_f2.lines))
	MapWorks.upkeep(gd, db, c)
	assert_true(float(money.books().burned.get("burn_craft", 0.0)) > 0.0, "furnace build/raise/upkeep booked under burn_craft")
	assert_near(float(money.season_check().gap), 0.0, 1e-6, "Formula H gap == 0 after furnace build/raise/upkeep")

	# 4. Market.sell refuses bound: true and breaks Natal bond with +0 heart_demon on unbound Natal item
	var mkt_place: Dictionary = {}
	for pl in db.all("places"):
		if bool(pl.get("market", false)):
			mkt_place = pl
			break
	assert_false(mkt_place.is_empty(), "found a market place")
	var bound_sw: String = _add_artifact(s, "phi_kiem", 0, 1, {"bound": true})
	var r_sell_b: Dictionary = s.market.sell(c, s.sheet(), str(mkt_place.id), bound_sw)
	assert_false(bool(r_sell_b.ok), "Market.sell refuses bound: true artifact")
	assert_eq(str(r_sell_b.get("code", "")), "bound_item", "bound_item code on sell refusal")

	var unbound_nat: String = _add_artifact(s, "phi_kiem", 0, 1, {"bound": false})
	c.natal_item_id = unbound_nat
	c.natal_seasons = 20
	c.tam_ma = 3.0
	var r_sell_u: Dictionary = s.market.sell(c, s.sheet(), str(mkt_place.id), unbound_nat)
	assert_true(bool(r_sell_u.ok), "Market.sell succeeds on unbound unequipped Natal item")
	assert_eq(c.natal_item_id, "", "selling Natal item breaks Natal bond")
	assert_eq(c.natal_seasons, 0, "selling Natal item resets natal_seasons")
	assert_near(c.tam_ma, 3.0, 1e-6, "selling Natal item adds +0 heart_demon")

	# 5. Off-continent (db.count(WorldEconomy.TABLE) == 0): deducts c.linh_thach cleanly without pool burns
	var off_db := WorldDB.new()
	var off_c := Character.new()
	off_c.id = "p_off"
	off_c.realm_index = 1
	off_c.linh_thach = 5000
	off_c.skills["luyen_khi"] = {"level": 4, "xp": 0.0}
	off_c.linh_can.elements["kim"] = 50.0
	var off_m: Dictionary = s.items.material("tinh_thiet", 4)
	off_m["owner_id"] = off_c.id
	var off_mid: String = off_db.add("items", off_m)
	var off_rf := Refinery.new(gd, off_db, s.items)
	var r_off: Dictionary = off_rf.custom_forge(off_c, StatSheet.build(off_c, gd, off_db, null), rng(6202), "phi_kiem", 0, {
		"materials": [{"id": off_mid, "take": 2}],
	})
	assert_true(bool(r_off.ok), "off-continent custom forge succeeds")
	assert_eq(off_c.linh_thach, 5000 - int(r_off.fuel), "off-continent fuel deducted directly from linh_thach")
	assert_eq(off_db.count(MoneyLedger.TABLE), 0, "off-continent never creates continent pools")
	s.shutdown()


func test_ac2_world_money_step4b_workshop_fuel_pool_clamp_and_ac_re_51_calibration() -> void:
	var gd := game_data()
	var r := rng(7)
	var db: WorldDB = WorldBuilder.new(gd, TestFixtures.tree()).generate(r, "7")

	# Verify CraftEconomy._build_specs() reads v_mat[ti] and min_rarity[ti] from crafting_refining.json v2
	var specs: Dictionary = CraftEconomy.specs(gd)
	var rf_cfg: Dictionary = gd.file("crafting_refining")
	for ti in 5:
		var expected_cid: String = "artifact%d" % (ti + 2)
		assert_true(specs.has(expected_cid), "CraftEconomy bridges refine_%d -> %s" % [ti, expected_cid])
		var found_rec: Dictionary = {}
		for rr in Array(specs[expected_cid].recipes):
			if str(rr.id) == "refine_%d" % ti:
				found_rec = rr
				break
		assert_false(found_rec.is_empty(), "recipe refine_%d exists in %s" % [ti, expected_cid])
		assert_near(float(found_rec["in"]), float(rf_cfg.v_mat[ti]), 1e-6, "refine_%d uses v_mat[%d]" % [ti, ti])

	# Verify AC-RE-51 calibration with beast2 and 9 raw classes
	var cids: Array = WorldEconomy.class_ids(gd)
	assert_true(cids.has("beast2"), "WorldEconomy.class_ids includes 9th raw class beast2")
	var markets: Array = WorldEconomy._sorted_markets(db)
	var eco_cfg: Dictionary = gd.file(WorldEconomy.FILE)
	for m in markets:
		for cid in m.classes:
			assert_eq(float(m.classes[cid].p), 1.0, "AC-RE-51 %s %s calibrated at P = 1.0" % [m.id, cid])
			assert_true(float(m.classes[cid].cover) >= float(eco_cfg.classes.c_ref[m.classes[cid].kind]) - 1e-6,
				"AC-RE-51 %s %s cover >= c_ref" % [m.id, cid])

	# Advance production + economy so m.crafted[cid]["out"] is populated
	MapProduction.season(gd, db, true)
	Provinces.season(gd, db)
	WorldEconomy.season(gd, db)

	# Force market 0's pool below its workshop fuel requirement to test AC-RE-29 clamp
	var m0: Dictionary = markets[0]
	var pool0_id: String = "pool:%s" % str(m0.sect_id)
	var money := MoneyLedger.new(db)
	var ps: float = float(eco_cfg.crafted.ps)
	var art_out0: float = 0.0
	for cid in m0.crafted:
		if str(m0.crafted[cid].kind) == "artifact":
			art_out0 += maxf(0.0, float(m0.crafted[cid].get("out", 0.0)))
	assert_true(art_out0 > 0.0, "market 0 produced positive artifact output %.2f" % art_out0)
	var expected_fuel0: float = (art_out0 / maxf(0.1, CraftEconomy.ps_at(gd, db, m0, "artifact", ps))) * float(rf_cfg.base_fuel_rate)
	assert_true(expected_fuel0 > 1.0, "expected workshop fuel > 1.0 (%.2f)" % expected_fuel0)

	# Drain pool 0 down to 1.0 LT (strictly < expected_fuel0) BEFORE opening season books
	var cur_p0: float = money.balance(pool0_id)
	if cur_p0 > 1.0:
		money.burn(pool0_id, cur_p0 - 1.0, "test_drain")

	money.open_season()
	var wm_out: Dictionary = WorldMoney.season(gd, db, money, 1200, 0)
	var wf: Dictionary = wm_out.get("workshop_fuel", {})
	assert_true(float(wf.get("total", 0.0)) > 0.0, "WorldMoney step 4b burned workshop fuel")
	assert_true(float(wf.get("artifact", 0.0)) > 0.0, "WorldMoney step 4b burned artifact workshop fuel")
	assert_true(float(money.books().burned.get("burn_craft", 0.0)) >= float(wf.get("total", 0.0)) - 1e-6,
		"workshop fuel booked under burned['burn_craft']")
	assert_near(float(money.season_check().gap), 0.0, 1e-6, "Formula H |gap| < 1e-6 after WorldMoney step 4b + clamp")

	# Also directly verify _workshop_fuel pool-clamp in isolation when pool < workshop_fuel
	var low_bal: float = minf(5.0, expected_fuel0 * 0.25)
	var pool_rec: Dictionary = db.get_record(MoneyLedger.TABLE, pool0_id)
	pool_rec["balance"] = low_bal
	money.open_season()
	var burned_iso: Dictionary = WorldMoney._workshop_fuel(gd, db, money, [m0])
	assert_near(float(burned_iso.get("total", 0.0)), low_bal, 1e-6, "AC-RE-29: _workshop_fuel clamps cleanly to pool balance")
	assert_near(money.balance(pool0_id), 0.0, 1e-6, "pool balance floors at 0.0 (never negative)")
	assert_near(float(money.season_check().gap), 0.0, 1e-6, "Formula H |gap| == 0 on clamped workshop burn")
	for rec in db.all(MoneyLedger.TABLE):
		if rec.has("balance"):
			assert_true(float(rec.balance) >= -1e-6, "no negative pool balance (%s)" % str(rec.id))


# --- AC-3: Multi-season Step 9b, succeed_heir() materialization, SAVE_VERSION = 3 & legacy migration ---


func test_ac3_multi_season_step9b_and_advance_world_only() -> void:
	var s := _make_session(6301)
	var c: Character = s.player
	var sword_id: String = _add_artifact(s, "phi_kiem", 1, 2, {"name": "Step9b Blade"})
	c.equipped = [sword_id]
	c.equip_slots = {sword_id: "weapon"}
	c.natal_item_id = sword_id
	c.natal_seasons = 10
	c.natal_paused = false
	c.natal_attuned_this_season = false
	s.sync_player()

	# 1. cultivate(3) ticks Step 9b for every elapsed season
	var before_cult_s: int = s.season_index()
	var before_cult_nat: int = c.natal_seasons
	s.cultivate(3)
	var cult_elapsed: int = s.season_index() - before_cult_s
	assert_true(cult_elapsed > 0, "cultivate elapsed seasons (%d)" % cult_elapsed)
	assert_eq(c.natal_seasons, before_cult_nat + cult_elapsed, "cultivate(3) ticks Step 9b every elapsed season")
	s.pending_event = {}
	s.pending_mercy = {}

	# 2. closed_door(1) ticks Step 9b for every elapsed season
	var before_cd_s: int = s.season_index()
	var before_cd_nat: int = c.natal_seasons
	s.closed_door(1)
	var cd_elapsed: int = s.season_index() - before_cd_s
	assert_true(cd_elapsed > 0, "closed_door elapsed seasons (%d)" % cd_elapsed)
	assert_eq(c.natal_seasons, before_cd_nat + cd_elapsed, "closed_door ticks Step 9b every elapsed season")
	s.pending_event = {}
	s.pending_mercy = {}

	# 3. travel to a multi-season destination ticks Step 9b for every elapsed season
	var dest_id: String = ""
	var best_dist: float = 0.0
	for p in s.db.all("places"):
		var pid: String = str(p.id)
		if pid == c.location_id or not p.has("tile"):
			continue
		if s.knowledge != null and not s.knowledge.knows_place(pid):
			continue
		var rs: float = GameQuery.route_seasons(s, pid)
		if rs >= 1.5 and rs <= 6.0 and rs > best_dist:
			best_dist = rs
			dest_id = pid
	assert_true(dest_id != "", "found a known multi-season destination")
	var before_tr_s: int = s.season_index()
	var before_tr_nat: int = c.natal_seasons
	var tr_res: Dictionary = s.travel(dest_id, "ground")
	assert_true(bool(tr_res.ok), "travel succeeded: %s" % str(tr_res.get("lines", [])))
	var tr_elapsed: int = s.season_index() - before_tr_s
	assert_true(tr_elapsed >= 1, "travel elapsed %d seasons" % tr_elapsed)
	assert_eq(c.natal_seasons, before_tr_nat + tr_elapsed, "travel ticks Step 9b every elapsed season")

	# 4. Rebirth _advance_world_only adds 0 to natal_seasons
	var nat_before_world: int = c.natal_seasons
	s._advance_world_only(6)
	assert_eq(c.natal_seasons, nat_before_world, "_advance_world_only adds 0 to natal_seasons")
	s.shutdown()


func test_ac3_succeed_heir_lazy_natal_materialization_active_and_paused() -> void:
	for paused_case in [false, true]:
		var s := _make_session(6302 if not paused_case else 6303)
		s.playthrough_mode = KarmicRules.MODE_CONTINUE
		s.karma = 10000
		# Pin absolute clock to 4840 (year 1210, season 0)
		s.year = 1210
		s.season = 0
		assert_eq(s.season_index(), 4840, "season_index pinned to 4840")

		# Create a living Core Formation+ child heir with lazy NPC Natal fields
		var heir_c := Character.new()
		heir_c.name = "Heir CF"
		heir_c.age = 280.0
		heir_c.alive = true
		heir_c.is_player = false
		heir_c.realm_index = 2
		heir_c.stage = 1
		heir_c.level = 50
		heir_c.parent_id = s.player.id
		heir_c.location_id = s.player.location_id
		heir_c.home_id = s.player.location_id
		heir_c.linh_can.elements["kim"] = 60.0
		heir_c.thien_phu = {"can_cot": 50, "ngo_tinh": 50, "than_hon": 60, "khi_van": 50, "mi_luc": 50}
		var heir_id: String = s.db.add("people", heir_c.to_dict())
		var heir_sw: String = _add_artifact(s, "phi_kiem", 2, 2, {"name": "Heir Natal Sword", "owner_id": heir_id})
		var heir_rec: Dictionary = s.db.get_record("people", heir_id)
		heir_rec["equipped"] = [heir_sw]
		heir_rec["equip_slots"] = {heir_sw: "weapon"}
		heir_rec["natal_item_id"] = heir_sw
		heir_rec["natal_seasons"] = 0
		heir_rec["natal_base_seasons"] = 400
		heir_rec["natal_anchor_season"] = 4800
		heir_rec["natal_paused"] = paused_case
		s.db.put("people", heir_rec)

		# Transition to Continue-mode succession
		s.player.alive = false
		s.life_over = true
		s.playthrough_status = KarmicRules.STATUS_SUCCESSION
		s._last_death_player_id = s.player.id
		s.sync_player()

		var r_succ: Dictionary = s.succeed_heir(heir_id)
		assert_true(bool(r_succ.ok), "succeed_heir ok (paused=%s): %s" % [str(paused_case), str(r_succ.lines)])
		var expected_s: int = 400 if paused_case else 440
		assert_eq(s.player.natal_item_id, heir_sw, "heir retains natal_item_id")
		assert_eq(s.player.natal_seasons, expected_s, "succeed_heir materializes %d (paused=%s)" % [expected_s, str(paused_case)])
		assert_eq(s.player.natal_paused, paused_case, "succeed_heir preserves natal_paused=%s" % str(paused_case))

		var stored_rec: Dictionary = s.db.get_record("people", heir_id)
		assert_eq(int(stored_rec.get("natal_base_seasons", -99)), 0, "lazy natal_base_seasons reset to 0")
		assert_eq(int(stored_rec.get("natal_anchor_season", -99)), -1, "lazy natal_anchor_season reset to -1")

		if not paused_case:
			# Next Step 9b ticks 440 -> 441 cleanly with zero double-count
			s._pass_season("")
			assert_eq(s.player.natal_seasons, 441, "next Step 9b ticks materialized heir 440 -> 441")
		s.shutdown()


func test_ac3_save_version_3_roundtrip_both_paused_states_and_legacy_migration() -> void:
	var gd := game_data()

	# 1. SAVE_VERSION = 3 round-trip in BOTH natal_paused = false and natal_paused = true
	for paused_state in [false, true]:
		var s := _make_session(6310 if not paused_state else 6311)
		var c: Character = s.player
		c.learn_blueprint_id("blade-whetted-ring")
		var sw_id: String = _add_artifact(s, "phi_kiem", 2, 2, {"name": "Raised Bound Sword", "bound": true})
		c.equipped = [sw_id]
		c.equip_slots = {sw_id: "weapon"}
		c.natal_item_id = sw_id
		c.natal_seasons = 12
		c.natal_paused = paused_state

		# Build Level 2 earth_fire_furnace
		var home_p: Dictionary = s.db.get_record("places", c.home_id)
		_add_mat(s, "xich_dong", 10)
		assert_true(bool(MapWorks.build(gd, s.db, c, home_p, Refinery.FURNACE_WORK_ID).ok), "furnace L1")
		assert_true(bool(MapWorks.build(gd, s.db, c, home_p, Refinery.FURNACE_WORK_ID).ok), "furnace L2")
		s.sync_player()

		var saved: Dictionary = s.to_dict()
		assert_eq(int(saved.version), GameSession.SAVE_VERSION, "SAVE_VERSION == 3")
		var json_str: String = JSON.stringify(saved, "", false, true)
		var parsed: Dictionary = JSON.parse_string(json_str)

		var llm2 := LlmService.new(gd)
		llm2.enabled = false
		var s2 := GameSession.new(gd, llm2, TestFixtures.tree())
		s2.ratings_background = false
		var lres: Dictionary = s2.load_dict(parsed)
		assert_true(bool(lres.ok), "reload succeeded (paused=%s)" % str(paused_state))
		assert_true(s2.player.has_blueprint("blade-whetted-ring"), "known_blueprints restored")
		var sw_reloaded: Dictionary = s2.db.get_record("items", sw_id)
		assert_true(bool(sw_reloaded.get("bound", false)), "bound: true restored")
		assert_eq(int(sw_reloaded.get("tier", 0)), 2, "Tier-Raised tier restored")
		assert_eq(Refinery.furnace_level_eff(gd, s2.db, s2.player), 2, "Level 2 earth_fire_furnace restored")
		assert_eq(s2.player.natal_item_id, sw_id, "natal_item_id restored")
		assert_eq(s2.player.natal_seasons, 12, "natal_seasons == 12 restored")
		assert_eq(s2.player.natal_paused, paused_state, "natal_paused == %s restored" % str(paused_state))
		s.shutdown()
		s2.shutdown()

	# 2. Legacy save migration: valid nurtured_id + nurture_years = 10 + idempotent 2nd reload
	var s_leg := _make_session(6312)
	var leg_sw: String = _add_artifact(s_leg, "phi_kiem", 1, 2, {"name": "Legacy Sword"})
	s_leg.player.equipped = [leg_sw]
	s_leg.player.equip_slots = {leg_sw: "weapon"}
	s_leg.sync_player()
	var d_leg: Dictionary = s_leg.to_dict()
	var p_leg: Dictionary = d_leg.db.tables.people[s_leg.player.id]
	p_leg.erase("natal_item_id")
	p_leg.erase("natal_seasons")
	p_leg.erase("natal_paused")
	p_leg["nurtured_id"] = leg_sw
	p_leg["nurture_years"] = 10

	var s_mig := GameSession.new(gd, LlmService.new(gd), TestFixtures.tree())
	s_mig.ratings_background = false
	var lr1: Dictionary = s_mig.load_dict(d_leg)
	assert_true(bool(lr1.ok), "legacy save loads cleanly")
	assert_eq(s_mig.player.natal_item_id, leg_sw, "nurtured_id migrated to natal_item_id")
	assert_eq(s_mig.player.natal_seasons, 40, "nurture_years 10 -> 40 seasons")
	assert_false(s_mig.player.natal_paused, "migrated natal_paused == false")
	var stored_mig: Dictionary = s_mig.db.get_record("people", s_mig.player.id)
	assert_false(stored_mig.has("nurtured_id"), "legacy nurtured_id cleared")
	assert_false(stored_mig.has("nurture_years"), "legacy nurture_years cleared")

	# Second save + load is idempotent (stays 40, NOT 160)
	var s_mig2 := GameSession.new(gd, LlmService.new(gd), TestFixtures.tree())
	s_mig2.ratings_background = false
	assert_true(bool(s_mig2.load_dict(s_mig.to_dict()).ok), "second reload succeeds")
	assert_eq(s_mig2.player.natal_seasons, 40, "second reload is idempotent (still 40)")

	# 3. Corrupted negative nurture_years = -3 clamps safely to 0
	var d_neg: Dictionary = d_leg.duplicate(true)
	d_neg.db.tables.people[s_leg.player.id]["nurture_years"] = -3
	var s_neg := GameSession.new(gd, LlmService.new(gd), TestFixtures.tree())
	s_neg.ratings_background = false
	assert_true(bool(s_neg.load_dict(d_neg).ok), "negative nurture_years loads cleanly")
	assert_eq(s_neg.player.natal_seasons, 0, "negative nurture_years clamps to 0")

	# 4. Orphaned nurtured_id AND orphaned natal_item_id sanitize cleanly with +0 heart_demon and load warning
	for orphan_mode in ["legacy_missing", "canon_unequipped", "canon_missing"]:
		var d_or: Dictionary = s_leg.to_dict()
		var por: Dictionary = d_or.db.tables.people[s_leg.player.id]
		por["tam_ma"] = 7.0
		if orphan_mode == "legacy_missing":
			por.erase("natal_item_id")
			por.erase("natal_seasons")
			por.erase("natal_paused")
			por["nurtured_id"] = "it_ghost_999"
			por["nurture_years"] = 8
		elif orphan_mode == "canon_unequipped":
			por["equipped"] = []
			por["natal_item_id"] = leg_sw
			por["natal_seasons"] = 32
			por["natal_paused"] = true
		else:
			por["natal_item_id"] = "it_missing_404"
			por["natal_seasons"] = 28
			por["natal_paused"] = false
		var s_or := GameSession.new(gd, LlmService.new(gd), TestFixtures.tree())
		s_or.ratings_background = false
		var lor: Dictionary = s_or.load_dict(d_or)
		assert_true(bool(lor.ok), "orphan mode %s loads cleanly" % orphan_mode)
		assert_eq(s_or.player.natal_item_id, "", "%s sanitized natal_item_id == ''" % orphan_mode)
		assert_eq(s_or.player.natal_seasons, 0, "%s sanitized natal_seasons == 0" % orphan_mode)
		assert_false(s_or.player.natal_paused, "%s sanitized natal_paused == false" % orphan_mode)
		assert_near(s_or.player.tam_ma, 7.0, 1e-6, "%s adds +0 heart_demon" % orphan_mode)
		assert_false(Array(lor.get("warnings", [])).is_empty(), "%s emitted load warning" % orphan_mode)
		s_or.shutdown()

	# 5. RatingService.build_sig responds to canonical natal_item_id, natal_paused, and natal_seasons bucket
	var p_sig: Dictionary = s_mig.db.get_record("people", s_mig.player.id).duplicate(true)
	var sig_active: String = s_mig.ratings.build_sig(p_sig)
	p_sig["natal_paused"] = true
	var sig_paused: String = s_mig.ratings.build_sig(p_sig)
	assert_true(sig_active != sig_paused, "RatingService.build_sig reflects natal_paused")
	p_sig["natal_paused"] = false
	p_sig["natal_seasons"] = 400
	var sig_high: String = s_mig.ratings.build_sig(p_sig)
	assert_true(sig_active != sig_high, "RatingService.build_sig reflects quantized natal_seasons bucket")

	s_leg.shutdown()
	s_mig.shutdown()
	s_mig2.shutdown()
	s_neg.shutdown()
