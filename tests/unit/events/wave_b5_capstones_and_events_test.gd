extends DaoTestSuite
## Wave B / B.5 — Lane B5 verification suite:
## - Wave B.5 Fix 1 (Opus P1-4 / WB-P0-02 / WB-P1-16): 19 out-of-fight K Way capstones restored to HEAD
##   (`not_run: true`, 100% Closes parity with dao.json); `Heaven's Rule` & `You Are the Law in This Fight`
##   preserve live `.first.`/`.second.` FightCore parity.
## - Wave B.5 Fix 2 (WB-P0-01 / Codex #01 / Opus P0-1): Lv 110 Ascension hook resolver respects
##   `opts.tribulation_enabled` when `session_ref == null` and returns `ascension_requires_tribulation = true`
##   without `_guard(true)` deadlock when a pending event is active.
## - Wave B.5 Fix 3 (WB-P1-15 / Codex #22 / Opus P1-2): `quest_boon` deduplicates by `quest_id` so repeating
##   `ev_hook_pinnacle_ascend_revisit` stay choice grants 0 extra `dao_tam`/`khi_van`/`tree_points`.
## - Wave B.5 Fix 4 (WB-P2-03 / Opus P2-4): `ev_hook_fight_end_reflection` has `cooldown_seasons >= 8`,
##   `_pick_build_piece_cong_phap` skips known/held manuals with lower-tier fallback, and variant roots bias
##   `_extract_build_piece_signals`.
## - Wave B.5 Fix 5 (Codex #21): all `build_piece` outcomes (including the 6 flagged templates/hooks) obey
##   `events_budgets.json` `max_effects_per_outcome <= 3`.
## - Wave B.5 Fix 6 (WB-P2-10): asymmetric `on_leave_sect` gating (`ev_a7h_12`/`ev_a7h_13` require
##   deserted/hostile leave; `ev_a7h_11`/`ev_b6_34` are blocked on hostile leave).
## - Preserved Wave B checks: `dao_glimpse` `_db` pass, post-seclusion emergence, 3× realm pulses,
##   and >= 25 secondary story triggers.

const _EventStore = preload("res://src/gameplay/events/event_store.gd")
const _EventEngine = preload("res://src/gameplay/events/event_engine.gd")
const _EventResolver = preload("res://src/gameplay/events/event_resolver.gd")
const _EventDataValidator = preload("res://src/gameplay/events/event_data_validator.gd")

const _RESTORED_19_OUT_OF_FIGHT_CAPSTONES: Array[String] = [
	"Every Pill Is Perfect",
	"Living Arsenal",
	"Wanderer of Heaven and Earth",
	"Rewrite Fate",
	"Heaven's Craftsmanship",
	"The Student Surpasses You",
	"Carefree Immortal",
	"Everything Carried Is Self-Made",
	"Hands Stained with Ink",
	"Ask and Be Answered",
	"Bloodline Sovereign",
	"Cultivated among Mortals",
	"Every Bond a Root",
	"Heaven's Gambler",
	"Heaven's Secret",
	"Lineage Blessing",
	"The Avatar Walks",
	"The Faith Never Fades",
	"Wondrous Hand",
]


class _MockAscensionSession extends RefCounted:
	var calls: int = 0
	var tribulation_enabled: bool = true
	var return_payload: Dictionary = {}

	func attempt_ascension() -> Dictionary:
		calls += 1
		return return_payload.duplicate(true)


class _MockPendingAscensionSession extends RefCounted:
	var calls: int = 0
	var tribulation_enabled: bool = true
	var pending: bool = true

	func has_pending_event() -> bool:
		return pending

	func attempt_ascension() -> Dictionary:
		calls += 1
		return {"ok": false, "reason": "event_waiting"}


func _mini_world(realm_idx: int = 2, seed_v: int = 2026) -> Dictionary:
	var gd: GameData = game_data()
	var db := WorldDB.new()
	var reg_id: String = db.add("regions", {"name": "Thanh Châu", "continent_id": 3, "places": []})
	var p1_id: String = db.add(
		"places",
		{
			"name": "Thanh Sơn",
			"type": "son",
			"kind": "peak",
			"region_id": reg_id,
			"danger": 3,
			"density": 1.0,
			"links": [],
			"qi": {"density": 1.0, "shares": {}},
		}
	)
	var s1_id: String = db.add(
		"sects",
		{
			"name": "Thanh Vân Tông",
			"key": "thanh_van",
			"kind": "great",
			"status": "active",
			"alignment": "chinh",
			"hq_place_id": p1_id,
			"region_id": reg_id,
			"members": [],
			"treasury": 5000,
			"loyalty": 60.0,
			"attitude": {},
		}
	)
	var builds := BuildGenerator.new(gd, TestFixtures.tree(), db)
	var items := ItemFactory.new(gd)
	var c := Character.new()
	c.id = db.add(
		"people",
		{
			"name": "Lâm Phong",
			"alive": true,
			"is_player": true,
			"realm_index": realm_idx,
			"stage": 0,
			"location_id": p1_id,
			"sect_id": s1_id,
			"sect_rank": "ngoai_mon",
			"age": 40.0,
			"linh_thach": 500,
			"origin": "tong_mon",
			"thien_phu": {
				"ngo_tinh": 65,
				"can_cot": 60,
				"than_hon": 60,
				"khi_van": 55,
				"dao_tam": 70,
				"mi_luc": 55,
			},
		}
	)
	c.name = "Lâm Phong"
	c.origin = "tong_mon"
	c.realm_index = realm_idx
	c.stage = 0
	c.level = int(Ladder.band(gd, realm_idx)[0])
	c.location_id = p1_id
	c.sect_id = s1_id
	c.sect_rank = "ngoai_mon"
	c.linh_thach = 500
	c.vitality = 1.0
	c.thien_phu = {
		"ngo_tinh": 65,
		"can_cot": 60,
		"than_hon": 60,
		"khi_van": 55,
		"dao_tam": 70,
		"mi_luc": 55,
	}
	c.linh_can = LinhCan.new()
	c.linh_can.elements = {"hoa": 80.0}
	db.put("people", c.to_dict())
	db.get_record("people", c.id)["is_player"] = true
	var sheet := StatSheet.build(c, gd, db, null)
	var eng := _EventEngine.new(gd, db, builds)
	var resolver := _EventResolver.new(gd, db, builds, items)
	return {
		"gd": gd,
		"db": db,
		"builds": builds,
		"items": items,
		"c": c,
		"sheet": sheet,
		"eng": eng,
		"resolver": resolver,
		"p1": p1_id,
		"s1": s1_id,
		"rng": rng(seed_v),
	}


# --- 1. Wave B.5 Fix 1: Restored 19 out-of-fight K capstones & live Heaven's Rule parity --------

func test_restored_19_out_of_fight_capstones_and_live_heavens_rule_parity() -> void:
	var gd: GameData = game_data()
	var effects: Dictionary = Dictionary(gd.file("combat_effects").get("effects", {}))
	var ways: Array = Array(gd.file("dao").get("ways", []))
	var total_k: int = 0
	var not_run_k: Array[String] = []
	var dao_closes_by_eff: Dictionary = {}
	for raw_w in ways:
		if not (raw_w is Dictionary):
			continue
		var dec: Dictionary = DaoWay.unpack_way(raw_w as Dictionary)
		for raw_n in Array(dec.get("nodes", [])):
			if not (raw_n is Dictionary):
				continue
			var nd: Dictionary = raw_n as Dictionary
			if str(nd.get("kind", "")) != "capstone":
				continue
			total_k += 1
			var eff_name: String = str(nd.get("effect", ""))
			assert_true(effects.has(eff_name), "K capstone '%s' exists in combat_effects.json" % eff_name)
			if str(nd.get("closes", "")) != "":
				dao_closes_by_eff[eff_name] = str(nd.get("closes", ""))
			var ed: Dictionary = Dictionary(effects.get(eff_name, {}))
			if bool(ed.get("not_run", false)):
				not_run_k.append(eff_name)
	assert_true(total_k >= 900, "dao.json has full set of K capstones (%d)" % total_k)

	# Exactly the 19 restored out-of-fight capstones remain not_run: true, with 0 Closes desync vs dao.json.
	var expected_19: Array[String] = _RESTORED_19_OUT_OF_FIGHT_CAPSTONES.duplicate()
	expected_19.sort()
	not_run_k.sort()
	assert_eq(not_run_k, expected_19, "exactly the 19 restored out-of-fight K capstones remain not_run: true")
	for cap_name in _RESTORED_19_OUT_OF_FIGHT_CAPSTONES:
		var ed: Dictionary = Dictionary(effects[cap_name])
		assert_true(bool(ed.get("not_run", false)), "'%s' is restored to not_run: true" % cap_name)
		assert_eq(Array(ed.get("records", [])), [], "'%s' has no fabricated combat records" % cap_name)
		var dao_cl: String = str(dao_closes_by_eff.get(cap_name, ""))
		assert_true(dao_cl != "", "'%s' has Closes text in dao.json" % cap_name)
		var rule_txt: String = str(ed.get("rule", ""))
		assert_true(
			rule_txt.contains(dao_cl),
			"'%s' combat_effects.json rule matches dao.json Closes ('%s')" % [cap_name, dao_cl]
		)

	# Heaven's Rule & You Are the Law in This Fight preserve live .first. / .second. parity and compile cleanly.
	var law_pairs := {
		"Heaven's Rule": "own.life.prep.thien_dao_rule.first.",
		"You Are the Law in This Fight": "own.life.prep.thien_dao_rule.second.",
	}
	var k_const: CombatConstants = CombatConstants.from_game_data(gd)
	var bfc := BuildFileCompiler.new(gd)
	for law_name in law_pairs:
		var expected_prefix: String = str(law_pairs[law_name])
		assert_true(effects.has(law_name), "'%s' exists in combat_effects.json" % law_name)
		var ed_law: Dictionary = Dictionary(effects[law_name])
		assert_false(bool(ed_law.get("not_run", false)), "'%s' is live (not not_run)" % law_name)
		var recs: Array = Array(ed_law.get("records", []))
		assert_true(not recs.is_empty(), "'%s' has live FightCore records" % law_name)
		var expected_rec_ids: Dictionary = {}
		var matched_reads: int = 0
		var ec := EffectCompiler.new(k_const)
		for r0 in recs:
			var r: Dictionary = (r0 as Dictionary).duplicate(true)
			expected_rec_ids[str(r.get("id", ""))] = true
			for cond in Array(r.get("if", [])):
				if cond is Dictionary:
					var rd: String = str((cond as Dictionary).get("read", ""))
					if rd.begins_with("own.life.prep.thien_dao_rule.") and rd != "own.life.prep.thien_dao_rule.count":
						assert_true(
							rd.begins_with(expected_prefix),
							"'%s' prep read '%s' uses '%s'" % [law_name, rd, expected_prefix]
						)
						matched_reads += 1
			r.erase("fixed")
			var compiled: EffectDef = ec.compile(r, "capstone:%s" % law_name, {})
			assert_true(compiled != null, "'%s' record compiles cleanly: %s" % [law_name, str(ec.errors)])
		assert_true(matched_reads >= 4, "'%s' checked all 4 prep reads (got %d)" % [law_name, matched_reads])
		assert_eq(Array(ec.errors), [], "'%s' has 0 EffectCompiler errors" % law_name)

		var raw_build := {
			"name": "LawTest_%s" % law_name,
			"realm": 3,
			"layers": [10.0, 10.0, 10.0, 10.0, 10.0],
			"arts": [{"lib": "blade-sword-rain"}],
			"tree_effects": [law_name],
		}
		var bres: Dictionary = bfc.compile(raw_build)
		assert_eq(Array(bfc.errors), [], "'%s' compiles via BuildFileCompiler with 0 errors" % law_name)
		var loader := FighterProfileLoader.new(k_const)
		var prof: FighterProfile = loader.from_sim_build(bres, "law")
		assert_true(prof != null, "'%s' yields a valid FighterProfile" % law_name)
		var has_eff: bool = prof.effects.any(func(e): return expected_rec_ids.has(str(e.id)))
		assert_true(has_eff, "'%s' attaches live EffectDef(s) to FighterProfile" % law_name)


# --- 2. Opus GP-07 / WB-P2-03 / Opus P2-4: build_piece pools, cong_phap dedupe & variant roots --

func test_build_piece_pools_tag_bias_determinism_and_duplicate_safety() -> void:
	var w: Dictionary = _mini_world(2, 5051)
	var gd: GameData = w.gd
	var db: WorldDB = w.db
	var c: Character = w.c
	var sheet: StatSheet = w.sheet
	var resolver: _EventResolver = w.resolver
	# Add strong scoped fire + sword build lines onto sheet
	sheet.add_mod("Test Build", "attack_pct", 45.0, StatSheet.KIND_TREE, ["hoa", "sword"])
	sheet.add_mod("Test Build", "crit_chance_pct", 20.0, StatSheet.KIND_TREE, ["fire", "sword"])

	for pool_name in ["named", "set_piece", "cong_phap", "diagram_manual"]:
		var ev := {
			"id": "ev_test_bp_%s" % pool_name,
			"template_id": "ev_test_bp_%s" % pool_name,
			"title": "Chiến lợi phẩm",
			"place_id": c.location_id,
			"choices": [
				{
					"label": "Thu lấy",
					"always": [],
					"check": {"type": "none"},
					"success": {
						"text": "Thu được bảo vật.",
						"effects": [{"type": "build_piece", "pool": pool_name, "tag_bias": true, "rarity_offset": 0}],
					},
					"failure": {"text": "", "effects": []},
				}
			],
		}
		var res: Dictionary = resolver.resolve(c, sheet, w.rng, ev, 0, {"year": 1205, "season": 1, "game_seed": "777"})
		assert_true(bool(res.ok), "build_piece pool '%s' resolves ok" % pool_name)
		assert_eq(Array(res.items).size(), 1, "build_piece pool '%s' grants 1 item" % pool_name)
		var granted_item: Dictionary = db.get_record("items", str(res.items[0]))
		assert_false(granted_item.is_empty(), "granted item stored in WorldDB for '%s'" % pool_name)
		if pool_name == "named":
			assert_eq(str(granted_item.get("kind", "")), "artifact")
			assert_true(str(granted_item.get("named", "")) != "", "named pool returns a named artifact")
		elif pool_name == "set_piece":
			assert_eq(str(granted_item.get("kind", "")), "artifact")
			var nid: String = str(granted_item.get("named", ""))
			assert_true(ItemSets.set_of(gd, nid) != "", "set_piece pool returns a piece belonging to a set (%s)" % nid)
		elif pool_name == "cong_phap":
			assert_eq(str(granted_item.get("kind", "")), "cong_phap")
		elif pool_name == "diagram_manual":
			assert_eq(str(granted_item.get("kind", "")), "diagram_manual")
			assert_true(str(granted_item.get("diagram_id", "")) != "", "diagram_manual has diagram_id")

	# Duplicate safety: calling diagram_manual a second time must never grant the already-owned diagram_id
	var first_diag_id: String = ""
	for it in db.items_of(c.id):
		if str((it as Dictionary).get("kind", "")) == "diagram_manual":
			first_diag_id = str((it as Dictionary).get("diagram_id", ""))
			break
	assert_true(first_diag_id != "", "first diagram_manual recorded")
	var ev_d2 := {
		"id": "ev_test_bp_diag_dup",
		"template_id": "ev_test_bp_diag_dup",
		"title": "Trận đồ thứ hai",
		"place_id": c.location_id,
		"choices": [
			{
				"label": "Thu lấy",
				"always": [],
				"check": {"type": "none"},
				"success": {
					"text": "Thu được.",
					"effects": [{"type": "build_piece", "pool": "diagram_manual", "tag_bias": true, "rarity_offset": 0}],
				},
				"failure": {"text": "", "effects": []},
			}
		],
	}
	var res_d2: Dictionary = resolver.resolve(c, sheet, w.rng, ev_d2, 0, {"year": 1205, "season": 1, "game_seed": "777"})
	var second_diag: Dictionary = db.get_record("items", str(res_d2.items[0]))
	assert_true(
		str(second_diag.get("diagram_id", "")) != first_diag_id,
		"duplicate-safe diagram_manual skips already-owned manual '%s'" % first_diag_id
	)


func test_cong_phap_dedupe_lower_tier_fallback_and_variant_root_signals() -> void:
	var w: Dictionary = _mini_world(2, 5060)
	var gd: GameData = w.gd
	var db: WorldDB = w.db
	var c: Character = w.c
	var resolver: _EventResolver = w.resolver

	# 1. Variant root signals: c.linh_can.variants biases _extract_build_piece_signals
	c.linh_can = LinhCan.new()
	c.linh_can.elements = {"thuy": 50.0}
	c.linh_can.variants = {"bang": 95.0}
	var fresh_sheet := StatSheet.build(c, gd, db, null)
	var sig: Dictionary = resolver._extract_build_piece_signals(c, fresh_sheet)
	var sig_elems: Dictionary = Dictionary(sig.get("elements", {}))
	var sig_tags: Dictionary = Dictionary(sig.get("tags", {}))
	assert_true(sig_elems.has("bang"), "variant root 'bang' present in _extract_build_piece_signals elements")
	assert_true(sig_tags.has("bang") and sig_tags.has("ice"), "variant root 'bang' and alias 'ice' present in tags")
	assert_eq(str(Array(sig.get("top_elements", []))[0]), "bang", "higher-purity variant root 'bang' leads top_elements")

	# 2. cong_phap picker skips already-known AND already-held manuals
	var ev_cp := {
		"id": "ev_test_cp_dedupe",
		"template_id": "ev_test_cp_dedupe",
		"title": "Công pháp",
		"place_id": c.location_id,
		"choices": [
			{
				"label": "Nhận công pháp",
				"always": [],
				"check": {"type": "none"},
				"success": {
					"text": "Thu được.",
					"effects": [{"type": "build_piece", "pool": "cong_phap", "tag_bias": true, "rarity_offset": 0}],
				},
				"failure": {"text": "", "effects": []},
			}
		],
	}
	var r1: Dictionary = resolver.resolve(c, fresh_sheet, w.rng, ev_cp, 0, {"year": 1206, "season": 0, "game_seed": "901"})
	assert_eq(Array(r1.items).size(), 1, "first cong_phap draw grants 1 item")
	var m1: Dictionary = db.get_record("items", str(r1.items[0]))
	var tid1: String = str(m1.get("tech_id", ""))
	assert_true(tid1 != "", "first cong_phap has non-empty tech_id")
	# Learn m1 and remove the manual item from inventory to test known-technique skip independently
	assert_true(CongPhap.learn(c, m1), "learn m1")
	db.remove("items", str(r1.items[0]))

	# Second draw must skip known tid1; leave m2 in inventory to test held-manual skip
	var r2: Dictionary = resolver.resolve(c, fresh_sheet, w.rng, ev_cp, 0, {"year": 1206, "season": 0, "game_seed": "901"})
	assert_eq(Array(r2.items).size(), 1, "second cong_phap draw grants 1 item")
	var m2: Dictionary = db.get_record("items", str(r2.items[0]))
	var tid2: String = str(m2.get("tech_id", ""))
	assert_true(tid2 != "" and tid2 != tid1, "skips already-known manual '%s' (got '%s')" % [tid1, tid2])

	# Third draw must skip BOTH known tid1 AND held tid2
	var r3: Dictionary = resolver.resolve(c, fresh_sheet, w.rng, ev_cp, 0, {"year": 1206, "season": 0, "game_seed": "901"})
	assert_eq(Array(r3.items).size(), 1, "third cong_phap draw grants 1 item")
	var m3: Dictionary = db.get_record("items", str(r3.items[0]))
	var tid3: String = str(m3.get("tech_id", ""))
	assert_true(
		tid3 != "" and tid3 != tid1 and tid3 != tid2,
		"skips known '%s' and held '%s' (got '%s')" % [tid1, tid2, tid3]
	)

	# 3. Exhausting all tier-cap (tier 3 for KD) manuals cleanly falls back to a lower tier (<= 2)
	var all_tpls: Array = Array(gd.cong_phap_file().get("templates", []))
	var tier_cap: int = int(gd.realm_budget(c.realm_index).get("cong_phap_tier_max", 3))
	for raw_t in all_tpls:
		if raw_t is Dictionary and int((raw_t as Dictionary).get("tier", -1)) == tier_cap:
			c.techniques[str((raw_t as Dictionary).get("id", ""))] = {"def": {"tech_id": str((raw_t as Dictionary).get("id", ""))}, "layer": 1}
	var r_low: Dictionary = resolver.resolve(c, fresh_sheet, w.rng, ev_cp, 0, {"year": 1206, "season": 1, "game_seed": "902"})
	assert_eq(Array(r_low.items).size(), 1, "falls back to lower tier when top tier is exhausted")
	var m_low: Dictionary = db.get_record("items", str(r_low.items[0]))
	assert_true(int(m_low.get("tier", 99)) < tier_cap, "fallback manual is strictly below exhausted tier %d" % tier_cap)

	# 4. Exhausting ALL templates <= tier_cap cleanly grants 0 items (no duplicates)
	for raw_t in all_tpls:
		if raw_t is Dictionary and int((raw_t as Dictionary).get("tier", 99)) <= tier_cap:
			c.techniques[str((raw_t as Dictionary).get("id", ""))] = {"def": {"tech_id": str((raw_t as Dictionary).get("id", ""))}, "layer": 1}
	var r_empty: Dictionary = resolver.resolve(c, fresh_sheet, w.rng, ev_cp, 0, {"year": 1206, "season": 2, "game_seed": "903"})
	assert_eq(Array(r_empty.items).size(), 0, "returns clean empty when all cong_phap manuals are known/held")


# --- 3. Codex #21 & Opus P2-4: budgets 3-effect limit & reflection cooldown ---------------------

func test_retrofit_counts_budgets_and_shipped_event_data_validation() -> void:
	var gd: GameData = game_data()
	var val_res: Dictionary = _EventDataValidator.validate_all(gd)
	assert_true(bool(val_res.ok), "EventDataValidator passes with 0 errors: %s" % str(val_res.errors))
	assert_eq(Array(val_res.errors), [], "0 errors on shipped event data")
	assert_eq(Array(val_res.warnings), [], "0 warnings on shipped event data: %s" % str(val_res.warnings))

	var max_fx: int = int(gd.budgets().get("max_effects_per_outcome", 3))
	assert_eq(max_fx, 3, "events_budgets.json max_effects_per_outcome == 3")

	var pulse_bp_count: int = 0
	var pulse_by_id: Dictionary = {}
	for raw_t in Array(gd.file("events_templates").get("templates", [])):
		if not (raw_t is Dictionary):
			continue
		var td: Dictionary = raw_t as Dictionary
		pulse_by_id[str(td.get("id", ""))] = td
		var counted: bool = false
		for ch in Array(td.get("choices", [])):
			if not (ch is Dictionary):
				continue
			for ok_k in ["success", "failure"]:
				var od_v: Variant = (ch as Dictionary).get(ok_k, null)
				if od_v is Dictionary and (od_v as Dictionary).has("build_piece"):
					if not counted:
						pulse_bp_count += 1
						counted = true
					var fx_total: int = Array((od_v as Dictionary).get("effects", [])).size() + 1
					assert_true(
						fx_total <= max_fx,
						"pulse '%s'.%s total effects (%d) <= %d" % [str(td.get("id", "")), ok_k, fx_total, max_fx]
					)
	assert_true(pulse_bp_count >= 20, "at least 20 combat pulse templates retrofitted with build_piece (got %d)" % pulse_bp_count)

	var hook_bp_count: int = 0
	var hook_by_id: Dictionary = {}
	for raw_h in Array(gd.file("events_hooks").get("templates", [])):
		if not (raw_h is Dictionary):
			continue
		var hd: Dictionary = raw_h as Dictionary
		hook_by_id[str(hd.get("id", ""))] = hd
		var counted_h: bool = false
		for ch in Array(hd.get("choices", [])):
			if not (ch is Dictionary):
				continue
			for ok_k in ["success", "failure"]:
				var od_v: Variant = (ch as Dictionary).get(ok_k, null)
				if od_v is Dictionary and (od_v as Dictionary).has("build_piece"):
					if str(hd.get("hook", "")) == "on_fight_end" and not counted_h:
						hook_bp_count += 1
						counted_h = true
					var fx_total_h: int = Array((od_v as Dictionary).get("effects", [])).size() + 1
					assert_true(
						fx_total_h <= max_fx,
						"hook '%s'.%s total effects (%d) <= %d" % [str(hd.get("id", "")), ok_k, fx_total_h, max_fx]
					)
	assert_true(hook_bp_count >= 12, "at least 12 on_fight_end hooks retrofitted with build_piece (got %d)" % hook_bp_count)

	# Opus P2-4: ev_hook_fight_end_reflection must have cooldown_seasons >= 8
	assert_true(hook_by_id.has("ev_hook_fight_end_reflection"), "ev_hook_fight_end_reflection present")
	assert_true(
		int(Dictionary(hook_by_id["ev_hook_fight_end_reflection"]).get("cooldown_seasons", 0)) >= 8,
		"ev_hook_fight_end_reflection has cooldown_seasons >= 8"
	)

	# Codex #21: explicitly verify all 6 flagged outcomes finalize with <= 3 effects (including build_piece)
	var flagged_checks := [
		{"src": pulse_by_id, "id": "ev_a7p_33", "ci": 1},
		{"src": pulse_by_id, "id": "ev_a7p_34", "ci": 0},
		{"src": pulse_by_id, "id": "ev_a7p_38", "ci": 0},
		{"src": pulse_by_id, "id": "ev_a7p_51", "ci": 0},
		{"src": hook_by_id, "id": "ev_a7h_83", "ci": 0},
		{"src": hook_by_id, "id": "ev_b6_13", "ci": 0},
	]
	var w_eng: Dictionary = _mini_world(4, 5052)
	var eng: _EventEngine = w_eng.eng
	for chk in flagged_checks:
		var src_map: Dictionary = chk.src
		var tid: String = str(chk.id)
		var ci: int = int(chk.ci)
		assert_true(src_map.has(tid), "flagged event '%s' present" % tid)
		var tpl_d: Dictionary = (src_map[tid] as Dictionary).duplicate(true)
		var sim_ev := {
			"template_id": tid,
			"choices": Array(tpl_d.get("choices", [])).duplicate(true),
		}
		eng._attach_build_piece_effects(sim_ev, tpl_d)
		var final_fxs: Array = Array(Dictionary(Array(sim_ev.choices)[ci].get("success", {})).get("effects", []))
		assert_true(final_fxs.size() <= max_fx, "finalized '%s' choice %d has <= %d effects (got %d)" % [tid, ci, max_fx, final_fxs.size()])
		assert_true(
			final_fxs.any(func(fx): return fx is Dictionary and str((fx as Dictionary).get("type", "")) == "build_piece"),
			"finalized '%s' choice %d retains its build_piece effect" % [tid, ci]
		)

	# Verify EventEngine budget cap guard clamps synthetic 3-effect outcomes to <= max_fx when attaching build_piece
	var synth_ev := {
		"template_id": "ev_a7h_83",
		"choices": [
			{
				"orig_idx": 0,
				"success": {
					"effects": [
						{"type": "tu_vi", "amount": 10},
						{"type": "tam_ma", "amount": -2},
						{"type": "relationship", "npc": "event_npc", "amount": 5},
					]
				},
			}
		],
	}
	eng._attach_build_piece_effects(synth_ev, synth_ev)
	var clamped_fxs: Array = Array(Dictionary(Array(synth_ev.choices)[0].success).get("effects", []))
	assert_eq(clamped_fxs.size(), max_fx, "EventEngine never silently exceeds max_effects_per_outcome when attaching build_piece")
	assert_true(
		clamped_fxs.any(func(fx): return fx is Dictionary and str((fx as Dictionary).get("type", "")) == "build_piece"),
		"clamped outcome still includes build_piece"
	)

	# Verify EventEngine attaches build_piece effect onto normalized player event
	var w: Dictionary = _mini_world(2, 5062)
	var hres: Dictionary = w.eng.raise_hook(
		"on_fight_end",
		w.c,
		w.sheet,
		w.rng,
		{"year": 1205, "season": 0, "template_id": "ev_hook_fight_end_reflection", "chance_override": 1.0}
	)
	assert_true(bool(hres.get("ok", false)), "ev_hook_fight_end_reflection fires")
	var ch0_fxs: Array = Array(Dictionary(Array(hres.event.choices)[0].success).get("effects", []))
	assert_true(ch0_fxs.size() <= max_fx, "ev_hook_fight_end_reflection choice 0 <= %d effects" % max_fx)
	var has_bp: bool = ch0_fxs.any(func(fx): return fx is Dictionary and str((fx as Dictionary).get("type", "")) == "build_piece")
	assert_true(has_bp, "EventEngine attaches build_piece effect onto normalized player event")


# --- 4. Opus P2-07 (_db pass) & WB-P2-10 (asymmetric on_leave_sect hook gating) ----------------

func test_dao_glimpse_passes_db_into_roll_glimpse_offer_opus_p2_07() -> void:
	var w: Dictionary = _mini_world(2, 5053)
	var gd: GameData = w.gd
	var db: WorldDB = w.db
	var c: Character = w.c
	var items: ItemFactory = w.items
	# Equip a sword named item in db so _db gear signals influence DaoWay.roll_glimpse_offer
	var sword: Dictionary = items.artifact(w.rng, 2, 2, "kim", "kiem", "Thanh Phong Kiếm")
	sword["owner_id"] = c.id
	var sid: String = db.add("items", sword)
	c.equipped.append(sid)
	db.put("people", c.to_dict())

	var seed_str: String = "glimpse_db_test_99"
	var slot_k: String = DaoWay.glimpse_slot_key(c, gd)
	var expected_with_db: Array = DaoWay.roll_glimpse_offer(c, gd, seed_str, 0, [], "", slot_k, db)
	var ev := {
		"id": "ev_test_glimpse_db",
		"template_id": "ev_test_glimpse_db",
		"title": "Ngộ Đạo",
		"place_id": c.location_id,
		"choices": [
			{
				"label": "Lĩnh ngộ",
				"always": [],
				"check": {"type": "none"},
				"success": {"text": "Ngộ đạo.", "effects": [{"type": "dao_glimpse"}]},
				"failure": {"text": "", "effects": []},
			}
		],
	}
	var res: Dictionary = w.resolver.resolve(c, w.sheet, w.rng, ev, 0, {"year": 1205, "season": 0, "game_seed": seed_str})
	assert_true(bool(res.ok), "dao_glimpse resolves ok")
	assert_eq(
		Array(Dictionary(res.get("dao_glimpse", {})).get("offer", [])),
		expected_with_db,
		"EventResolver dao_glimpse passes _db into DaoWay.roll_glimpse_offer"
	)


func test_on_leave_sect_asymmetric_hook_gating() -> void:
	var w: Dictionary = _mini_world(3, 5054)  # Nguyên Anh so ev_b6_34 (realm_min 3) is eligible
	var eng: _EventEngine = w.eng
	var db: WorldDB = w.db
	var gd: GameData = w.gd
	var c: Character = w.c
	var sm := SectMembers.new(gd, db)
	sm.change_standing(w.s1, c.id, 40.0)

	# 1. Honorable retirement (desert == false, standing == +40):
	#    ev_a7h_12 & ev_a7h_13 MUST NOT fire; warm farewells ev_a7h_11 & ev_b6_34 MUST fire.
	for hostile_tid in ["ev_a7h_12", "ev_a7h_13"]:
		var res_h_blk: Dictionary = eng.raise_hook(
			"on_leave_sect",
			c,
			w.sheet,
			w.rng,
			{"year": 1210, "season": 0, "sect_id": w.s1, "desert": false, "template_id": hostile_tid, "chance_override": 1.0}
		)
		assert_false(
			bool(res_h_blk.get("ok", false)),
			"honorable retiree (desert=false, standing=+40) never triggers %s" % hostile_tid
		)

	var res_warm_11: Dictionary = eng.raise_hook(
		"on_leave_sect",
		c,
		w.sheet,
		w.rng,
		{"year": 1211, "season": 0, "sect_id": w.s1, "desert": false, "template_id": "ev_a7h_11", "chance_override": 1.0}
	)
	assert_true(bool(res_warm_11.get("ok", false)), "honorable retiree triggers warm farewell ev_a7h_11")

	var res_warm_34: Dictionary = eng.raise_hook(
		"on_leave_sect",
		c,
		w.sheet,
		w.rng,
		{"year": 1212, "season": 0, "sect_id": w.s1, "desert": false, "template_id": "ev_b6_34", "chance_override": 1.0}
	)
	assert_true(bool(res_warm_34.get("ok", false)), "honorable Nguyên Anh retiree triggers warm farewell ev_b6_34")

	# 2. Desertion (desert == true): ev_a7h_12 & ev_a7h_13 fire; warm farewells ev_a7h_11 & ev_b6_34 are BLOCKED.
	var res_des_12: Dictionary = eng.raise_hook(
		"on_leave_sect",
		c,
		w.sheet,
		w.rng,
		{"year": 1220, "season": 0, "sect_id": w.s1, "desert": true, "template_id": "ev_a7h_12", "chance_override": 1.0}
	)
	assert_true(bool(res_des_12.get("ok", false)), "deserter (desert=true) triggers ev_a7h_12")

	var res_des_13: Dictionary = eng.raise_hook(
		"on_leave_sect",
		c,
		w.sheet,
		w.rng,
		{"year": 1221, "season": 0, "sect_id": w.s1, "desert": true, "template_id": "ev_a7h_13", "chance_override": 1.0}
	)
	assert_true(bool(res_des_13.get("ok", false)), "deserter (desert=true) triggers ev_a7h_13")

	for warm_tid in ["ev_a7h_11", "ev_b6_34"]:
		var res_des_warm: Dictionary = eng.raise_hook(
			"on_leave_sect",
			c,
			w.sheet,
			w.rng,
			{"year": 1230, "season": 0, "sect_id": w.s1, "desert": true, "template_id": warm_tid, "chance_override": 1.0}
		)
		assert_false(
			bool(res_des_warm.get("ok", false)),
			"deserter (desert=true) is blocked from warm farewell %s" % warm_tid
		)

	# 3. Hostile standing (desert == false, standing == -30): ev_a7h_12 & ev_a7h_13 fire; ev_a7h_11 & ev_b6_34 BLOCKED.
	sm.change_standing(w.s1, c.id, -70.0)  # +40 -> -30
	var res_neg_12: Dictionary = eng.raise_hook(
		"on_leave_sect",
		c,
		w.sheet,
		w.rng,
		{"year": 1240, "season": 0, "sect_id": w.s1, "desert": false, "template_id": "ev_a7h_12", "chance_override": 1.0}
	)
	assert_true(bool(res_neg_12.get("ok", false)), "hostile standing (< 0) departure triggers ev_a7h_12")

	var res_neg_13: Dictionary = eng.raise_hook(
		"on_leave_sect",
		c,
		w.sheet,
		w.rng,
		{"year": 1241, "season": 0, "sect_id": w.s1, "desert": false, "template_id": "ev_a7h_13", "chance_override": 1.0}
	)
	assert_true(bool(res_neg_13.get("ok", false)), "hostile standing (< 0) departure triggers ev_a7h_13")

	for warm_tid in ["ev_a7h_11", "ev_b6_34"]:
		var res_neg_warm: Dictionary = eng.raise_hook(
			"on_leave_sect",
			c,
			w.sheet,
			w.rng,
			{"year": 1250, "season": 0, "sect_id": w.s1, "desert": false, "template_id": warm_tid, "chance_override": 1.0}
		)
		assert_false(
			bool(res_neg_warm.get("ok", false)),
			"hostile standing (< 0) departure is blocked from warm farewell %s" % warm_tid
		)


# --- 5. WB-P0-01 & WB-P1-15: Lv 110 Ascension resolver parity & quest_boon deduplication --------

func test_lv110_ascension_routes_through_attempt_ascension_and_never_bypasses_tribulation() -> void:
	var w: Dictionary = _mini_world(4, 5055)
	var gd: GameData = w.gd
	var c: Character = w.c
	c.stage = 3
	c.level = int(gd.ladder().level_cap)
	var resolver: _EventResolver = w.resolver

	var asc_ev := {
		"id": "ev_hook_pinnacle_hoa_than_110",
		"template_id": "ev_hook_pinnacle_hoa_than_110",
		"title": "Hóa Thần Đại Viên Mãn",
		"place_id": c.location_id,
		"choices": [
			{
				"label": "Phi Thăng",
				"always": [],
				"check": {"type": "none"},
				"success": {"text": "Ứng kiếp.", "effects": [{"type": "ascend_upper_realm"}]},
				"failure": {"text": "", "effects": []},
			}
		],
	}

	# 1. Without session.attempt_ascension() and tribulation_enabled == true: NEVER bypass!
	var res_block: Dictionary = resolver.resolve(
		c, w.sheet, w.rng, asc_ev, 0, {"year": 1300, "season": 0, "tribulation_enabled": true}
	)
	assert_false(bool(res_block.get("ascended", false)), "Codex #05: pinnacle hook NEVER bypasses 4-wave tribulation when enabled")
	assert_true(bool(res_block.get("ascension_requires_tribulation", false)), "flags ascension_requires_tribulation")

	# 1b. Pending-event session guard: does NOT call attempt_ascension() re-entrantly (avoids _guard(true) deadlock)
	var mock_pending := _MockPendingAscensionSession.new()
	var res_pend: Dictionary = resolver.resolve(
		c, w.sheet, w.rng, asc_ev, 0, {"year": 1300, "season": 0, "session": mock_pending}
	)
	assert_eq(mock_pending.calls, 0, "skips re-entrant attempt_ascension() while session has_pending_event()")
	assert_true(bool(res_pend.get("ascension_requires_tribulation", false)), "returns ascension_requires_tribulation for post-clear launch")

	# 2. With session.attempt_ascension() returning tribulation failure: routes cleanly and does NOT ascend
	var mock_fail := _MockAscensionSession.new()
	mock_fail.return_payload = {"ok": true, "ascended": false, "survived": false, "died": false, "reason": "Failed wave 3"}
	var res_fail: Dictionary = resolver.resolve(
		c, w.sheet, w.rng, asc_ev, 0, {"year": 1300, "season": 0, "session": mock_fail}
	)
	assert_eq(mock_fail.calls, 1, "routed through session.attempt_ascension() once")
	assert_true(bool(res_fail.get("ascension_routed", false)), "ascension_routed == true")
	assert_false(bool(res_fail.get("ascended", false)), "failed tribulation does NOT ascend")

	# 3. With session.attempt_ascension() returning victory: routes cleanly and ascends
	var mock_win := _MockAscensionSession.new()
	mock_win.return_payload = {"ok": true, "ascended": true, "survived": true}
	var res_win: Dictionary = resolver.resolve(
		c, w.sheet, w.rng, asc_ev, 0, {"year": 1300, "season": 0, "session": mock_win}
	)
	assert_eq(mock_win.calls, 1, "routed through session.attempt_ascension() once")
	assert_true(bool(res_win.get("ascension_routed", false)), "ascension_routed == true")
	assert_true(bool(res_win.get("ascended", false)), "victory routes to ascended == true")

	# 4. With tribulation_enabled == false and session_ref == null: respects in-session toggle cleanly
	var w_off: Dictionary = _mini_world(4, 5056)
	w_off.c.stage = 3
	w_off.c.level = int(gd.ladder().level_cap)
	var res_off: Dictionary = w_off.resolver.resolve(
		w_off.c, w_off.sheet, w_off.rng, asc_ev, 0, {"year": 1300, "season": 0, "tribulation_enabled": false}
	)
	assert_true(bool(res_off.get("ascended", false)), "tribulation disabled falls back cleanly to direct ritual ascension")
	assert_false(bool(res_off.get("ascension_requires_tribulation", false)), "does not flag ascension_requires_tribulation when disabled")


func test_quest_boon_deduplicates_by_quest_id_on_lv110_revisit() -> void:
	var w: Dictionary = _mini_world(4, 5065)
	var gd: GameData = w.gd
	var db: WorldDB = w.db
	var c: Character = w.c
	c.stage = 3
	c.level = int(gd.ladder().level_cap)
	c.tam_ma = 20.0
	c.tree_points = 5

	var rev_tpl: Dictionary = {}
	for raw_h in Array(gd.file("events_hooks").get("templates", [])):
		if raw_h is Dictionary and str((raw_h as Dictionary).get("id", "")) == "ev_hook_pinnacle_ascend_revisit":
			rev_tpl = (raw_h as Dictionary).duplicate(true)
			break
	assert_false(rev_tpl.is_empty(), "ev_hook_pinnacle_ascend_revisit exists")
	var stay_fxs: Array = Array(Dictionary(Array(rev_tpl.choices)[0].success).get("effects", []))
	assert_false(
		stay_fxs.any(func(fx): return str((fx as Dictionary).get("type", "")) == "tu_vi"),
		"dead Lv 110 tu_vi reward removed from ev_hook_pinnacle_ascend_revisit decline"
	)
	assert_true(
		stay_fxs.any(func(fx): return str((fx as Dictionary).get("type", "")) == "quest_boon"),
		"Dao Stele quest_boon present on ev_hook_pinnacle_ascend_revisit decline"
	)
	assert_true(
		stay_fxs.any(func(fx): return str((fx as Dictionary).get("type", "")) == "var_add" and str((fx as Dictionary).get("var", "")) == "dao_stele_karma_boons"),
		"Karma continuation var_add present on ev_hook_pinnacle_ascend_revisit decline"
	)

	var sh_before: StatSheet = StatSheet.build(c, gd, db, null)
	var dt_before: float = sh_before.effective("dao_tam", c)
	var kv_before: float = sh_before.effective("khi_van", c)

	# 1st firing: grants quest_boon (+2 dao_tam, +2 khi_van), +1 tree_point, +1 dao_stele_karma_boons, -6 tam_ma
	var r1: Dictionary = w.resolver.resolve(c, sh_before, w.rng, rev_tpl, 0, {"year": 1310, "season": 0})
	assert_true(bool(r1.ok), "first stay revisit resolves ok")
	assert_eq(c.quest_boons.size(), 1, "first firing appends 1 quest_boon")
	assert_eq(c.tree_points, 6, "first firing grants +1 tree_point (5 -> 6)")
	assert_eq(_EventStore.get_var(db, c.id, "dao_stele_karma_boons", 0), 1, "dao_stele_karma_boons == 1")
	assert_near(c.tam_ma, 14.0, 1e-4, "first firing reduces tam_ma by 6 (20 -> 14)")
	var sh_after1: StatSheet = StatSheet.build(c, gd, db, null)
	assert_near(sh_after1.effective("dao_tam", c) - dt_before, 2.0, 1e-4, "first firing grants +2 dao_tam")
	assert_near(sh_after1.effective("khi_van", c) - kv_before, 2.0, 1e-4, "first firing grants +2 khi_van")

	# 2nd firing: MUST deduplicate quest_boon by quest_id -> 0 extra boon, 0 extra stats, 0 extra tree_points,
	# while still incrementing dao_stele_karma_boons and applying repeatable -6 tam_ma relief.
	var r2: Dictionary = w.resolver.resolve(c, sh_after1, w.rng, rev_tpl, 0, {"year": 1314, "season": 0})
	assert_true(bool(r2.ok), "second stay revisit resolves ok")
	assert_eq(c.quest_boons.size(), 1, "second firing does NOT append duplicate quest_boon")
	assert_eq(c.tree_points, 6, "second firing grants 0 extra tree_points (stays 6)")
	assert_eq(_EventStore.get_var(db, c.id, "dao_stele_karma_boons", 0), 2, "dao_stele_karma_boons increments to 2")
	assert_near(c.tam_ma, 8.0, 1e-4, "repeatable -6 tam_ma still applies (14 -> 8)")
	var sh_after2: StatSheet = StatSheet.build(c, gd, db, null)
	assert_near(sh_after2.effective("dao_tam", c), sh_after1.effective("dao_tam", c), 1e-4, "second firing grants 0 extra dao_tam")
	assert_near(sh_after2.effective("khi_van", c), sh_after1.effective("khi_van", c), 1e-4, "second firing grants 0 extra khi_van")


# --- 6. Council P1-9: Post-seclusion emergence, 3× realm pulses & secondary story triggers -------

func test_post_seclusion_emergence_realm_pulse_weighting_and_secondary_story_triggers() -> void:
	var w: Dictionary = _mini_world(2, 5057)
	var gd: GameData = w.gd
	var eng: _EventEngine = w.eng
	var c: Character = w.c

	# 6a. Post-seclusion emergence: < 12 seasons skips, >= 12 fires 1 beat, immediate repeat skips on cooldown
	var r_short: Dictionary = eng.trigger_post_seclusion_emergence(c, 8, {"year": 1220, "season": 0, "sheet": w.sheet, "rng": w.rng})
	assert_false(bool(r_short.get("fired", false)), "8-season seclusion is too short for emergence beat")
	assert_eq(str(r_short.get("skipped", "")), "too_short")

	var r_long: Dictionary = eng.trigger_post_seclusion_emergence(c, 12, {"year": 1220, "season": 0, "sheet": w.sheet, "rng": w.rng})
	assert_true(bool(r_long.get("ok", false)) and bool(r_long.get("fired", false)), "12-season (3y) seclusion fires 1 emergence beat")
	assert_false(Dictionary(r_long.get("event", {})).is_empty(), "emergence beat returns a concrete event")
	assert_true(bool(Dictionary(r_long.get("event", {})).get("post_seclusion_emergence", false)), "event tagged post_seclusion_emergence")

	var r_spam: Dictionary = eng.trigger_post_seclusion_emergence(c, 16, {"year": 1221, "season": 0, "sheet": w.sheet, "rng": w.rng})
	assert_false(bool(r_spam.get("fired", false)), "repeat emergence within cooldown never spams")
	assert_eq(str(r_spam.get("skipped", "")), "cooldown")

	# 6b. 3× realm-matched pulse weighting
	var generic_tpl := {"id": "t_gen", "requires_realm_min": 0, "conditions": {}}
	var tc_tpl := {"id": "t_tc", "requires_realm_min": 1, "conditions": {}}
	var kd_cond_tpl := {"id": "t_kd", "conditions": {"type": "realm_min", "scope": "root", "value": "ket_dan"}}
	assert_near(eng.pulse_realm_weight_multiplier(generic_tpl, 0), 1.0, 1e-6, "LK generic = 1×")
	assert_near(eng.pulse_realm_weight_multiplier(generic_tpl, 2), 1.0, 1e-6, "KD generic = 1×")
	assert_near(eng.pulse_realm_weight_multiplier(tc_tpl, 1), 3.0, 1e-6, "TC realm-matched = 3×")
	assert_near(eng.pulse_realm_weight_multiplier(kd_cond_tpl, 2), 3.0, 1e-6, "KD cond realm-matched = 3×")
	assert_near(eng.pulse_realm_weight_multiplier(kd_cond_tpl, 4), 3.0, 1e-6, "HT realm-specific = 3×")

	# 6c. Secondary non-travel triggers on >= 25 stories & live breakthrough story firing
	var sec_story_count: int = 0
	for raw_st in Array(gd.file("events_stories").get("stories", [])):
		if not (raw_st is Dictionary):
			continue
		var shks: Variant = Dictionary((raw_st as Dictionary).get("start", {})).get("secondary_hooks", null)
		if shks is Array and not (shks as Array).is_empty():
			sec_story_count += 1
	assert_true(sec_story_count >= 25, "at least 25 stories have non-travel secondary_hooks (got %d)" % sec_story_count)

	# Verify on_breakthrough starts story_dao_lineage_arms (region continent_id == 3, realm >= 1)
	var w2: Dictionary = _mini_world(2, 5058)
	var bt_res: Dictionary = w2.eng.raise_hook(
		"on_breakthrough", w2.c, w2.sheet, w2.rng, {"year": 1225, "season": 1}
	)
	assert_true(bool(bt_res.get("ok", false)), "on_breakthrough fires cleanly")
	assert_eq(
		str(bt_res.get("story_started", "")),
		"story_dao_lineage_arms",
		"secondary hook on_breakthrough starts story_dao_lineage_arms without requiring travel"
	)
