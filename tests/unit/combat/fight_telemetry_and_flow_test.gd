extends DaoTestSuite
## Combat telemetry, parity truth, art guards, opening CD, FightScreen auto-play,
## EventResolver snapshots, and Combat Belt Pills regression suite:
##   1. Autopsy telemetry (dry_at_ms, LK_FATIGUE, LK_EVADE, LK_HIT extended fields, LK_RHYTHM, LK_MISS + art_miss_summary)
##      and strict log_enabled == true vs false outcome determinism.
##   2. Pre-committed regular art guards & Plain-Row ordering (GDScript + C++ parity).
##   3. 2nd Heaven's Rule asymmetric foe-only ordering in both GDScript and C++ compilers + live fights.
##   4. Combat & diagram truth fixes: partial-fill diagram occupancy, BuildPreflightAnalyzer root gate & companions,
##      nguyen_to jewelry exclusion, fire-undying-ember-lantern reserve_art grants, and no_heal odds propagation.
##   5. MP-15: 0.45x initial CD on fastest active non-escape art (with cooldown_min floor & escape exclusion).
##   6. MP-01: FightScreen auto_play flag, FightPrepOverlay cancel/hotkey/odds-busy safety, EventResolver live snapshot.
##   7. MP-30: Combat Belt Pills data config, FighterCompiler compilation, FightPrepOverlay UI, C++ V_BURN_PILL, settlement,
##      and Grade-3+ masterwork artifact art compilation.

const _PreflightAnalyzer = preload("res://src/gameplay/combat/fight/build_preflight_analyzer.gd")
const DEFAULTS_PATH := "res://tests/parity/sim_defaults.json"
const SIDE_A := FightProbeAdapter.SIDE_A
const SIDE_B := FightProbeAdapter.SIDE_B


func _k() -> CombatConstants:
	return CombatConstants.from_game_data(game_data())


func _make_basic_profile(realm: int = 0) -> FighterProfile:
	var p := FighterProfile.new()
	p.realm = realm
	p.m = 2.0
	p.n_body = 1.0
	p.n_qi = 1.0
	p.ward_pts = 200.0
	p.drain = 1.0
	p.block = 0.0
	p.crit = 0.0
	p.crit_mult = 1.7
	p.evade = 0.0
	p.acc = 0.0
	p.body_shield = 0.0
	return p


func _make_art(
	id: String, c_val: float, cost_val: float, cd_val: float, dtype_s: String = "phys", tags_in: Array = []
) -> ArtDef:
	var a := ArtDef.new()
	a.id = StringName(id)
	a.c = c_val
	a.cost = cost_val
	a.cd = cd_val
	a.dtype = StringName(dtype_s)
	a.element = &""
	for tg in tags_in:
		a.tags.append(StringName(str(tg)))
		a.tags_s.append(str(tg))
	return a


static func _dummy(fields: Dictionary = {}, arts: Array = []) -> Dictionary:
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DEFAULTS_PATH))
	var build: Dictionary = (d.build as Dictionary).duplicate(true)
	build.crit = 0.0
	build.merge(fields, true)
	var list: Array = []
	for a in arts:
		var art: Dictionary = (d.art as Dictionary).duplicate(true)
		art.merge(a, true)
		list.append(art)
	build.arts = list
	return build


func _probe(a: Dictionary, b: Dictionary, fight_seed: int = 11) -> FightProbeAdapter:
	var k := _k()
	var loader := FighterProfileLoader.new(k)
	var pa: FighterProfile = loader.from_sim_build(a, "a")
	var pb: FighterProfile = loader.from_sim_build(b, "b")
	assert_true(loader.errors.is_empty(), "; ".join(loader.errors))
	var p: FightProbeAdapter = FightProbeAdapter.create(pa, pb, k, fight_seed, Fight.Order.FIXED)
	assert_true(p != null, "FightProbeAdapter.create returned null")
	return p


static func _row(kind: String, t_ms: int, side: String, art: String, vals: Array) -> Dictionary:
	return {"kind": kind, "t_ms": t_ms, "side": side, "other": "", "art": art, "hit_kind": "", "values": vals}


static func _sample_fight(extra: Dictionary = {}) -> Dictionary:
	var f := {
		"ok": true,
		"winner": "A",
		"ending": "knockout",
		"seconds": 2.0,
		"a": {"name": "Lâm Phong", "realm": "Luyện Khí", "roots": "Kim", "arts": [], "effect_info": {}},
		"b": {"name": "Sơn Tặc", "realm": "Luyện Khí", "roots": "Thổ", "arts": [], "effect_info": {}},
		"rows": [
			_row("pulse", 0, "A", "", [100.0, 50.0]),
			_row("pulse", 0, "B", "", [100.0, 50.0]),
			_row("hit", 1000, "A", "basic", [50.0, 50.0, 50.0, 50.0, 100.0, 50.0]),
			_row("down", 2000, "B", "", []),
		],
	}
	f.merge(extra, true)
	return f


func _make_combat_world() -> Dictionary:
	var gd: GameData = TestFixtures.game_data()
	var db := WorldDB.new()
	var reg_id: String = db.add("regions", {"name": "Thanh Châu", "continent_id": 1, "places": []})
	var p1_id: String = db.add("places", {"name": "Thanh Sơn", "type": "son", "kind": "peak", "region_id": reg_id, "danger": 2, "density": 1.0, "links": [], "qi": {"density": 1.0, "shares": {}}})
	var builds := BuildGenerator.new(gd, TestFixtures.tree(), db)
	var items := ItemFactory.new(gd)

	var c := Character.new()
	c.id = db.add("people", {"name": "Lâm Phong", "alive": true, "is_player": true, "realm_index": 0, "stage": 0, "location_id": p1_id, "age": 18.0, "linh_thach": 200})
	c.name = "Lâm Phong"
	c.is_player = true
	c.realm_index = 0
	c.stage = 0
	c.level = int(Ladder.band(gd, 0)[0])
	c.location_id = p1_id
	c.vitality = 1.0
	c.thien_phu = {"ngo_tinh": 55, "can_cot": 50, "than_hon": 50, "khi_van": 50, "dao_tam": 50, "mi_luc": 50}
	c.linh_can = LinhCan.new()
	c.linh_can.elements = {"kim": 60.0}
	db.put("people", c.to_dict())
	db.get_record("people", c.id)["is_player"] = true

	var foe := Character.new()
	foe.id = db.add("people", {"name": "Hắc Y Nhân", "alive": true, "is_player": false, "realm_index": 0, "stage": 2, "location_id": p1_id, "age": 24.0, "linh_thach": 100})
	foe.name = "Hắc Y Nhân"
	foe.realm_index = 0
	foe.stage = 2
	foe.level = int(Ladder.band(gd, 0)[1])
	foe.location_id = p1_id
	foe.vitality = 1.0
	foe.thien_phu = {"ngo_tinh": 55, "can_cot": 55, "than_hon": 55, "khi_van": 50, "dao_tam": 50, "mi_luc": 50}
	foe.linh_can = LinhCan.new()
	foe.linh_can.elements = {"hoa": 65.0}
	db.put("people", foe.to_dict())

	var sheet := StatSheet.build(c, gd, db, null)
	var resolver := EventResolver.new(gd, db, builds, items)
	return {"gd": gd, "db": db, "builds": builds, "items": items, "c": c, "foe": foe, "sheet": sheet, "resolver": resolver, "place_id": p1_id}


# ==============================================================================
# 1. Autopsy Telemetry & Log-Only Determinism (Council P0-1, Codex GP05, GP08)
# ==============================================================================


func test_log_enabled_vs_disabled_produces_byte_identical_outcomes() -> void:
	var gd := game_data()
	var k := _k()
	var pa: FighterProfile = FighterCompiler.from_data("typical", 1, gd)
	var pb: FighterProfile = FighterCompiler.from_data("typical", 1, gd)
	pa.crit = 0.25
	pa.evade = 0.20
	pb.crit = 0.20
	pb.evade = 0.15
	for seed_v in [7, 42, 1337, 9999]:
		var r_off: FightResult = FightBackend.run(pa, pb, k, seed_v, Fight.Order.COIN, {}, false)
		var r_on: FightResult = FightBackend.run(pa, pb, k, seed_v, Fight.Order.COIN, {}, true)
		assert_true(r_off != null and r_on != null, "seed %d ran both modes" % seed_v)
		assert_eq(r_on.winner, r_off.winner, "seed %d winner identical" % seed_v)
		assert_eq(r_on.ending, r_off.ending, "seed %d ending identical" % seed_v)
		assert_eq(r_on.timed_out, r_off.timed_out, "seed %d timed_out identical" % seed_v)
		assert_eq(r_on.t_ms, r_off.t_ms, "seed %d t_ms identical" % seed_v)
		assert_eq(r_on.deciding_layer, r_off.deciding_layer, "seed %d deciding_layer identical" % seed_v)
		assert_eq(r_off.log_rows.size(), 0, "seed %d log_off emits 0 rows" % seed_v)
		assert_true(r_on.log_rows.size() > 0, "seed %d log_on emits rows" % seed_v)
		assert_true((r_off.art_miss_summary.A as Dictionary).is_empty(), "log_off has empty miss summary A")
		assert_true((r_off.art_miss_summary.B as Dictionary).is_empty(), "log_off has empty miss summary B")
		for pair in [[r_on.a_end, r_off.a_end, "A"], [r_on.b_end, r_off.b_end, "B"]]:
			var e1: FighterEnd = pair[0]
			var e0: FighterEnd = pair[1]
			var lbl: String = pair[2]
			assert_eq(e1.health, e0.health, "seed %d %s health exact" % [seed_v, lbl])
			assert_eq(e1.linh_luc, e0.linh_luc, "seed %d %s qi exact" % [seed_v, lbl])
			assert_eq(e1.dealt, e0.dealt, "seed %d %s dealt exact" % [seed_v, lbl])
			assert_eq(e1.spent, e0.spent, "seed %d %s spent exact" % [seed_v, lbl])
			assert_eq(e1.fatigue, e0.fatigue, "seed %d %s fatigue exact" % [seed_v, lbl])
			assert_eq(e1.healed, e0.healed, "seed %d %s healed exact" % [seed_v, lbl])
			assert_eq(e1.ward_paid, e0.ward_paid, "seed %d %s ward_paid exact" % [seed_v, lbl])
			assert_eq(e1.dry_at_ms, e0.dry_at_ms, "seed %d %s dry_at_ms exact" % [seed_v, lbl])
			assert_eq(Array(e1.fired), Array(e0.fired), "seed %d %s fired exact" % [seed_v, lbl])


func test_autopsy_telemetry_hit_fields_evade_fatigue_dry_rhythm_and_misses() -> void:
	var k := _k()
	# 1. Extended HIT telemetry ({is_crit, ward_sh, body_sh, ward_drain}) + EVADE + dry_at_ms + MISS (oom/guard)
	var pa := _make_basic_profile(0)
	pa.crit = 1.0
	pa.evade = 0.0
	pa.regen_bonus = -0.5
	var spender := _make_art("big-spend", 1.5, 0.9, 1.0, "phys", ["sword"])
	var guarded := _make_art("guarded-art", 1.0, 0.1, 1.0, "phys", ["sword"])
	var ec := EffectCompiler.new(k)
	guarded.guards = ec.compile_conds([{"read": "own.hp_share", "op": "<=", "value": 0.01}], "test", {})
	pa.arts = [spender, guarded]

	var pb := _make_basic_profile(0)
	pb.n_body = 5.0
	pb.ward_pts = 400.0
	pb.drain = 1.0
	pb.body_shield = 0.25
	pb.evade = 0.35
	var ws := WardShieldDef.new()
	ws.size = 0.25
	ws.standing = true
	pb.shields = [ws]

	var res: FightResult = FightBackend.run(pa, pb, k, 123, Fight.Order.FIXED, {}, true)
	assert_true(res != null, "autopsy fight ran")
	assert_true(res.a_end.dry_at_ms >= 0, "high-cost spender records non-negative dry_at_ms (got %d)" % res.a_end.dry_at_ms)

	var saw_hit := false
	var saw_crit := false
	var saw_ward_sh := false
	var saw_body_sh := false
	var saw_ward_drain := false
	var saw_evade := false
	var saw_rhythm_composed := false
	var miss_rows_by_key := {}
	for row: FightLogRow in res.log_rows:
		match row.kind:
			FightLogRow.Kind.HIT:
				if row.side == "A":
					saw_hit = true
					assert_eq(row.values.size(), 6, "LK_HIT preserves 6 canonical parity values in values[]")
					if row.is_crit:
						saw_crit = true
					if row.ward_sh > 0.0:
						saw_ward_sh = true
					if row.body_sh > 0.0:
						saw_body_sh = true
					if row.ward_drain > 0.0:
						saw_ward_drain = true
			FightLogRow.Kind.EVADE:
				if row.side == "B":
					saw_evade = true
					assert_eq(str(row.hit_kind), "evade", "LK_EVADE hit_kind is evade")
					var unpacked_ev: FightLogRow = NativeFightUnpack.to_log_row(row.to_array())
					assert_eq(unpacked_ev.to_array(), row.to_array(), "LK_EVADE round-trips cleanly")
			FightLogRow.Kind.RHYTHM:
				if str(row.art_id) == "composed":
					saw_rhythm_composed = true
					var unpacked_rh: FightLogRow = NativeFightUnpack.to_log_row(row.to_array())
					assert_eq(unpacked_rh.to_array(), row.to_array(), "LK_RHYTHM round-trips cleanly")
			FightLogRow.Kind.MISS:
				var mk: String = "%s:%s:%s" % [row.side, str(row.art_id), str(row.hit_kind)]
				miss_rows_by_key[mk] = int(miss_rows_by_key.get(mk, 0)) + 1
				var unpacked_ms: FightLogRow = NativeFightUnpack.to_log_row(row.to_array())
				assert_eq(unpacked_ms.to_array(), row.to_array(), "LK_MISS round-trips cleanly")

	assert_true(saw_hit, "A landed hits")
	assert_true(saw_crit, "100% crit sets LK_HIT.is_crit")
	assert_true(saw_ward_sh, "defender ward shield populates LK_HIT.ward_sh")
	assert_true(saw_body_sh, "defender body shield populates LK_HIT.body_sh")
	assert_true(saw_ward_drain, "defender drain ward populates LK_HIT.ward_drain")
	assert_true(saw_evade, "defender evade emits LK_EVADE")
	assert_true(saw_rhythm_composed, "rhythm transition emits LK_RHYTHM composed")
	# Bounded recurring LK_MISS rows per (side, art_id, reason) without per-tick spam
	for mk in miss_rows_by_key:
		var miss_n: int = int(miss_rows_by_key[mk])
		assert_true(miss_n >= 1 and miss_n <= 6, "bounded LK_MISS log rows (1..6) for %s (got %d)" % [str(mk), miss_n])
	var ams_a: Dictionary = res.art_miss_summary.A as Dictionary
	assert_true(ams_a.has("guarded-art"), "art_miss_summary records guarded-art")
	assert_eq(str((ams_a["guarded-art"] as Dictionary).get("first_reason", "")), "guard")
	assert_true(int(((ams_a["guarded-art"] as Dictionary).get("by_reason", {}) as Dictionary).get("guard", 0)) >= 1)
	assert_true(ams_a.has("big-spend"), "art_miss_summary records OOM on big-spend")
	assert_true(int(((ams_a["big-spend"] as Dictionary).get("by_reason", {}) as Dictionary).get("oom", 0)) >= 1)

	# 2. Basic attacks must NOT break Composed once entered (Codex GP05)
	var p_basic_a := _make_basic_profile(0)
	p_basic_a.n_body = 4.0
	var p_basic_b := _make_basic_profile(0)
	p_basic_b.n_body = 4.0
	var r_basic: FightResult = FightBackend.run(p_basic_a, p_basic_b, k, 5, Fight.Order.FIXED, {}, true)
	var a_rhythm_states: Array[String] = []
	for row: FightLogRow in r_basic.log_rows:
		if row.kind == FightLogRow.Kind.RHYTHM and row.side == "A":
			a_rhythm_states.append(str(row.art_id))
	assert_eq(a_rhythm_states, ["composed"], "basic-only fighter enters Composed once and basic attacks never break it")

	# 3. Quadratic fatigue emits LK_FATIGUE rows in long stall fights
	var p_stall_a := _make_basic_profile(0)
	p_stall_a.n_body = 8.0
	p_stall_a.hregen = 0.05
	p_stall_a.ward_pts = 1500.0
	var p_stall_b := _make_basic_profile(0)
	p_stall_b.n_body = 8.0
	p_stall_b.hregen = 0.05
	p_stall_b.ward_pts = 1500.0
	var r_stall: FightResult = FightBackend.run(p_stall_a, p_stall_b, k, 11, Fight.Order.FIXED, {}, true)
	var fat_rows: Array = r_stall.log_rows.filter(func(rw: FightLogRow) -> bool: return rw.kind == FightLogRow.Kind.FATIGUE)
	assert_true(fat_rows.size() > 0, "stall fight past fatigue_start emits LK_FATIGUE rows")
	var first_fat: FightLogRow = fat_rows[0]
	assert_true(first_fat.t_ms >= k.fatigue_start_ms, "LK_FATIGUE starts at or after fatigue_start_ms")
	assert_eq(first_fat.values.size(), 3, "LK_FATIGUE carries [dmg, hp_after, total_fat]")
	assert_true(first_fat.values[0] > 0.0, "LK_FATIGUE damage > 0")
	assert_eq(NativeFightUnpack.to_log_row(first_fat.to_array()).to_array(), first_fat.to_array(), "LK_FATIGUE round-trips")


# ==============================================================================
# 2. Pre-Committed Regular Art Guards (Council P1-2, Q1)
# ==============================================================================


func test_explicit_user_guard_bypasses_hardcoded_ai_guard_while_default_preserves_it() -> void:
	var k := _k()
	var ec := EffectCompiler.new(k)

	# coin-shot has hardcoded 0.4 AI Guard: holds when qi < 35% of qi_max.
	# Start at 25% qi so default (no user guard) MUST NOT cast coin-shot at t=0,
	# while explicit user guard (own.qi_share >= 0.10 + has_user_guard=true) MUST cast it!
	var build_pair := func(with_user_guard: bool) -> FightResult:
		var pa := _make_basic_profile(0)
		pa.regen_bonus = -0.5
		var coin := _make_art("coin-shot", 1.0, 0.05, 1.0, "phys", ["hit"])
		if with_user_guard:
			coin.guards = ec.compile_conds([{"read": "own.qi_share", "op": ">=", "value": 0.10}], "user_guard", {})
			coin.has_user_guard = true
		pa.arts = [coin]
		var pb := _make_basic_profile(0)
		pb.n_body = 3.0
		return FightBackend.run(pa, pb, k, 17, Fight.Order.FIXED, {"start_qi_share": 0.25}, true)

	var r_default: FightResult = build_pair.call(false)
	var r_user: FightResult = build_pair.call(true)

	# At t=0..1000ms with start_qi_share=0.25, default AI guard holds coin-shot (records ai_guard miss at t=0).
	var default_ams: Dictionary = r_default.art_miss_summary.A as Dictionary
	assert_true(default_ams.has("coin-shot"), "default coin-shot held by 0.4 AI guard at 25% qi")
	assert_eq(str((default_ams["coin-shot"] as Dictionary).get("first_reason", "")), "ai_guard")
	var default_early_casts: int = 0
	for rw: FightLogRow in r_default.log_rows:
		if rw.kind == FightLogRow.Kind.ART and rw.side == "A" and str(rw.art_id) == "coin-shot" and rw.t_ms <= 1000:
			default_early_casts += 1
	assert_eq(default_early_casts, 0, "default coin-shot does not cast below 35% qi")

	# With explicit user guard (qi >= 10%), 0.4 AI guard is bypassed and coin-shot fires immediately at <= 1000ms!
	var user_early_casts: int = 0
	for rw: FightLogRow in r_user.log_rows:
		if rw.kind == FightLogRow.Kind.ART and rw.side == "A" and str(rw.art_id) == "coin-shot" and rw.t_ms <= 1000:
			user_early_casts += 1
	assert_true(user_early_casts >= 1, "explicit user guard bypasses 0.4 AI guard and fires coin-shot at 25% qi")
	var user_ams: Dictionary = r_user.art_miss_summary.A as Dictionary
	var user_ai_misses: int = int(((user_ams.get("coin-shot", {}) as Dictionary).get("by_reason", {}) as Dictionary).get("ai_guard", 0))
	assert_eq(user_ai_misses, 0, "user-guarded coin-shot never triggers hardcoded ai_guard")


# ==============================================================================
# 3. 2nd Heaven's Rule Asymmetric Foe-Only Ordering (Codex GP04)
# ==============================================================================


func test_second_heavens_rule_asymmetric_ordering_in_both_compilers() -> void:
	var gd := game_data()
	var k := _k()
	var bfc := BuildFileCompiler.new(gd)

	var make_bf := func(rules: Array) -> Dictionary:
		return {
			"name": "law_order_test",
			"realm": 2,
			"layers": [1.0, 0.0, 0.0, 0.0, 0.0],
			"arts": [{"lib": "a-branch-in-spring"}],
			"tree_effects": ["Heaven's Rule", "You Are the Law in This Fight"],
			"prep_choices": {
				"_situation": "foreseen",
				"thien_dao_rule": rules,
			},
		}

	var bf_nm_mh: Dictionary = make_bf.call(["no_mending", "measured_haste"])
	var bf_mh_nm: Dictionary = make_bf.call(["measured_haste", "no_mending"])
	var opp_bf := {
		"name": "law_opp",
		"realm": 2,
		"layers": [1.0, 0.0, 0.0, 0.0, 0.0],
		"arts": [{"lib": "a-branch-in-spring"}],
	}

	# Check GDScript BuildFileCompiler emits exact .first / .second life keys
	var rec_nm_mh: Dictionary = bfc.compile(bf_nm_mh)
	assert_true(bfc.errors.is_empty(), "nm+mh compiles in GDScript: %s" % "; ".join(bfc.errors))
	var life_1: Dictionary = Dictionary(rec_nm_mh.get("life", {}))
	assert_near(float(life_1.get("prep.thien_dao_rule.first.no_mending", 0.0)), 1.0, 1e-9, "1st=no_mending")
	assert_near(float(life_1.get("prep.thien_dao_rule.second.measured_haste", 0.0)), 1.0, 1e-9, "2nd=measured_haste")
	assert_false(life_1.has("prep.thien_dao_rule.first.measured_haste"), "measured_haste is not 1st")
	assert_false(life_1.has("prep.thien_dao_rule.second.no_mending"), "no_mending is not 2nd")

	var rec_mh_nm: Dictionary = bfc.compile(bf_mh_nm)
	assert_true(bfc.errors.is_empty(), "mh+nm compiles in GDScript: %s" % "; ".join(bfc.errors))
	var life_2: Dictionary = Dictionary(rec_mh_nm.get("life", {}))
	assert_near(float(life_2.get("prep.thien_dao_rule.first.measured_haste", 0.0)), 1.0, 1e-9, "1st=measured_haste")
	assert_near(float(life_2.get("prep.thien_dao_rule.second.no_mending", 0.0)), 1.0, 1e-9, "2nd=no_mending")

	# Run live fights via BOTH GDScript FighterCompiler AND C++ NativeFightPack.compile_build_file_strict!
	var check_order_behavior := func(raw: Dictionary, own_expected: String, own_forbidden: String, label: String) -> void:
		var rows: Array[FightLogRow] = NativeFightUnpack.to_log_rows(Array(raw.get("log", [])))
		var own_statuses := {}
		var foe_statuses := {}
		var foe_counts := {}
		for rw: FightLogRow in rows:
			if rw.kind == FightLogRow.Kind.STATUS and rw.t_ms == 1000:
				var sid: String = str(rw.art_id)
				if rw.other == "A":
					own_statuses[sid] = true
				elif rw.other == "B":
					foe_statuses[sid] = true
					foe_counts[sid] = int(foe_counts.get(sid, 0)) + 1
		assert_true(own_statuses.has(own_expected), "%s: own suffers 1st rule (%s)" % [label, own_expected])
		assert_false(own_statuses.has(own_forbidden), "%s: own does NOT suffer 2nd rule (%s)" % [label, own_forbidden])
		assert_true(foe_statuses.has("withering"), "%s: foe suffers withering" % label)
		assert_true(foe_statuses.has("slowed_time"), "%s: foe suffers slowed_time" % label)
		assert_eq(int(foe_counts.get("withering", 0)), 1, "%s: foe gets withering once at t=1000" % label)
		assert_eq(int(foe_counts.get("slowed_time", 0)), 1, "%s: foe gets slowed_time once at t=1000" % label)

	var core: Object = FightBackend.get_core()
	var nk: RefCounted = NativeFightPack.pack_constants_cached(core, k)
	var opp_nat: Dictionary = NativeFightPack.compile_build_file_strict(core, nk, gd, opp_bf)
	assert_true(bool(opp_nat.get("ok", false)), "C++ opponent compiles")
	var h_opp: RefCounted = opp_nat["handle"] as RefCounted

	for pair_spec in [
		[bf_nm_mh, "withering", "slowed_time", "nm+mh"],
		[bf_mh_nm, "slowed_time", "withering", "mh+nm"],
	]:
		var bf_cur: Dictionary = pair_spec[0]
		var own_exp: String = pair_spec[1]
		var own_forb: String = pair_spec[2]
		var lbl: String = pair_spec[3]
		var errs_gd: Array = []
		var rep_gd: Array = []
		var prof_gd: FighterProfile = FighterCompiler.from_build_file(bf_cur, gd, rep_gd, errs_gd)
		assert_true(prof_gd != null and errs_gd.is_empty(), "GDScript compile %s ok" % lbl)
		var pk_gd: Dictionary = NativeFightPack.pack_profile_cached(core, nk, k, prof_gd)
		var nat_c: Dictionary = NativeFightPack.compile_build_file_strict(core, nk, gd, bf_cur)
		assert_true(bool(pk_gd.get("ok", false)) and bool(nat_c.get("ok", false)), "both handles packed for %s" % lbl)
		var raw_gd: Dictionary = FightBackend.run_native_handles(pk_gd["handle"] as RefCounted, h_opp, nk, 77, Fight.Order.FIXED, {}, true)
		var raw_nat: Dictionary = FightBackend.run_native_handles(nat_c["handle"] as RefCounted, h_opp, nk, 77, Fight.Order.FIXED, {}, true)
		check_order_behavior.call(raw_gd, own_exp, own_forb, "GDScript " + lbl)
		check_order_behavior.call(raw_nat, own_exp, own_forb, "C++ " + lbl)
		assert_eq(raw_nat.get("t_ms"), raw_gd.get("t_ms"), "GDScript vs C++ t_ms parity on %s" % lbl)
		assert_eq(raw_nat.get("a_end"), raw_gd.get("a_end"), "GDScript vs C++ a_end parity on %s" % lbl)
		assert_eq(raw_nat.get("b_end"), raw_gd.get("b_end"), "GDScript vs C++ b_end parity on %s" % lbl)

	# Verify duplicate Heaven's Rule picks dedupe cleanly (count == 1, no .second) in GDScript & C++
	var bf_dup: Dictionary = make_bf.call(["no_mending", "no_mending"])
	var rec_dup: Dictionary = bfc.compile(bf_dup)
	assert_true(bfc.errors.is_empty(), "dup picks compile cleanly in GDScript")
	var life_dup: Dictionary = Dictionary(rec_dup.get("life", {}))
	assert_near(float(life_dup.get("prep.thien_dao_rule.count", 0.0)), 1.0, 1e-9, "duplicate pick dedupes count to 1")
	assert_near(float(life_dup.get("prep.thien_dao_rule.first.no_mending", 0.0)), 1.0, 1e-9, "duplicate pick sets .first")
	assert_false(life_dup.has("prep.thien_dao_rule.second.no_mending"), "duplicate pick emits no .second")
	var nat_dup: Dictionary = NativeFightPack.compile_build_file_strict(core, nk, gd, bf_dup)
	assert_true(bool(nat_dup.get("ok", false)), "dup picks compile cleanly in C++")
	if FightProbeAdapter.is_available():
		var probe_dup: Object = ClassDB.instantiate(&"FightProbe")
		assert_true(bool(probe_dup.call(&"create", nat_dup["handle"] as RefCounted, h_opp, nk, 77, true, {}, false)))
		var rd_cnt: Dictionary = {"side": 0, "key": "life", "param": "prep.thien_dao_rule.count", "window_ms": 0, "what": ""}
		var rd_sec: Dictionary = {"side": 0, "key": "life", "param": "prep.thien_dao_rule.second.no_mending", "window_ms": 0, "what": ""}
		assert_near(float(probe_dup.call(&"eval_read", FightProbeAdapter.SIDE_A, rd_cnt)), 1.0, 1e-9, "C++ duplicate pick dedupes count to 1")
		assert_near(float(probe_dup.call(&"eval_read", FightProbeAdapter.SIDE_A, rd_sec)), 0.0, 1e-9, "C++ duplicate pick emits no .second")

	# Verify reversing the pair actually changes the fight (and L2 -20 closes trade still holds)
	if FightProbeAdapter.is_available():
		var nat_nm: Dictionary = NativeFightPack.compile_build_file_strict(core, nk, gd, bf_nm_mh)
		var probe: Object = ClassDB.instantiate(&"FightProbe")
		assert_true(bool(probe.call(&"create", nat_nm["handle"] as RefCounted, h_opp, nk, 77, true, {}, false)))
		assert_near(float(probe.call(&"m", FightProbeAdapter.SIDE_A, "L2", {})), -20.0, 1e-9, "You Are the Law keeps L2 -20 trade")


# ==============================================================================
# 4. Combat & Diagram Truth Fixes (Council P1-1, Codex GP09, Council P0-4)
# ==============================================================================


func test_diagram_partial_fill_occupancy_prevents_upgrade_self_brick() -> void:
	var gd := game_data()
	var serpent: Dictionary = Diagrams.record_of(gd, "truong_xa")
	assert_false(serpent.is_empty(), "truong_xa exists in catalogue")
	# At level 3, truong_xa opens 4 nodes, while realm 0 only has 3 art slots!
	assert_eq(Diagrams.open_count(serpent, 3), 4, "truong_xa opens 4 nodes at level 3")
	# Partial-fill occupancy (3 placed arts <= 3 slots) MUST succeed!
	var ok_partial: Dictionary = Diagrams.can_set(serpent, 3, 0.0, 0.0, 0.9, 3, 3)
	assert_true(bool(ok_partial.ok), "4 open nodes with 3 placed arts in 3 slots succeeds (no upgrade self-brick)")
	# Over-placement (4 placed arts > 3 slots) MUST fail!
	var bad_over: Dictionary = Diagrams.can_set(serpent, 3, 0.0, 0.0, 0.9, 3, 4)
	assert_false(bool(bad_over.ok), "4 placed arts in 3 slots is rejected")

	# End-to-end compile_for_info on a realm-0 player with level-3 truong_xa & 3 placed arts
	var db := WorldDB.new()
	var c := Character.from_dict({"id": "p_diag", "realm_index": 0, "linh_thach": 500})
	c.is_player = true
	c.known_diagrams = [{"id": "truong_xa", "level": 3}]
	c.skills["tran_phap"] = {"level": 4, "xp": 0.0}
	var p: FighterProfile = FighterCompiler.from_data("typical", 0, gd)
	var a0: String = str(p.arts[0].id)
	var a1: String = str(p.arts[1].id) if p.arts.size() > 1 else ""
	c.diagram_preset_foreseen = {"id": "truong_xa", "level": 3, "lay": false, "placement": [a0, a1, "", ""]}
	var info: Dictionary = Diagrams.compile_for_info(gd, db, c, p, null, FightRequest.Situation.FORESEEN, 3, [])
	assert_true(bool(info.applied), "upgraded 4-node diagram with 2 placed arts compiles in 3 slots instead of bricking")


func test_preflight_root_gate_threshold_and_effective_companions() -> void:
	var gd := game_data()
	# 1. Root gate threshold aligned to > 0.0 (matching BuildFileCompiler._root_gate)
	var low_root := {
		"roots": {"loi": 12.0, "kim": 60.0},
		"arts": ["the-chain-carries-it-down"],
	}
	var res_low: Dictionary = _PreflightAnalyzer.analyze(low_root, gd)
	assert_eq((res_low.root_locked_arts as Array).size(), 0, "loi=12.0 > 0.0 unlocks thunder art (matches compiler)")

	var zero_root := {
		"roots": {"loi": 0.0, "kim": 60.0},
		"arts": ["the-chain-carries-it-down"],
	}
	var res_zero: Dictionary = _PreflightAnalyzer.analyze(zero_root, gd)
	assert_eq((res_zero.root_locked_arts as Array).size(), 1, "loi=0.0 locks thunder art")

	# 2. Effective combat companions (Codex GP09): benched/disloyal beasts stay phantom; deployed insect swarms clear it
	var comp_base := {
		"arts": [{"id": "flame-sword", "element": "fire", "tags": ["sword", "fire"], "c_art": 1.0, "cooldown": 3.0}],
		"scoped_mods": [
			{"source_kind": "notable", "source_id": "n_comp", "source_name": "Beast Bond", "stat": "companion_power_pct", "value": 18.0, "scope": []},
		],
	}
	# Benched beast -> still phantom!
	var f_benched: Dictionary = comp_base.duplicate(true)
	f_benched["beasts"] = [{"id": "b1", "alive": true, "active_in_combat": false, "loyalty": 80}]
	var r_benched: Dictionary = _PreflightAnalyzer.analyze(f_benched, gd)
	assert_true(bool(r_benched.phantom_companions.detected), "benched beast does not clear phantom_companions")
	assert_eq(int(r_benched.phantom_companions.effective_beasts), 0)

	# Disloyal beast -> still phantom!
	var f_disloyal: Dictionary = comp_base.duplicate(true)
	f_disloyal["beasts"] = [{"id": "b2", "alive": true, "active_in_combat": true, "loyalty": 5}]
	var r_disloyal: Dictionary = _PreflightAnalyzer.analyze(f_disloyal, gd)
	assert_true(bool(r_disloyal.phantom_companions.detected), "disloyal beast does not clear phantom_companions")

	# Deployed spirit insect swarm (with 0 beasts) -> clears phantom!
	var f_swarm: Dictionary = comp_base.duplicate(true)
	f_swarm["beasts"] = []
	f_swarm["insect_colonies"] = [{"id": "col_1", "species_id": "thiet_khai", "mode": "maintain", "count": 20, "deploy_count": 10}]
	var r_swarm: Dictionary = _PreflightAnalyzer.analyze(f_swarm, gd)
	assert_false(bool(r_swarm.phantom_companions.detected), "deployed spirit insect swarm clears phantom_companions")
	assert_eq(int(r_swarm.phantom_companions.deployed_swarms), 1)

	# Dormant insect colony -> still phantom!
	var f_dormant: Dictionary = comp_base.duplicate(true)
	f_dormant["beasts"] = []
	f_dormant["insect_colonies"] = [{"id": "col_2", "species_id": "thiet_khai", "mode": "dormant", "count": 20, "deploy_count": 10}]
	var r_dormant: Dictionary = _PreflightAnalyzer.analyze(f_dormant, gd)
	assert_true(bool(r_dormant.phantom_companions.detected), "dormant insect colony does not clear phantom_companions")

	# 3. Live Character: real creatures_linh_trung trim path with an active beast trimming an overloaded swarm to n_eff == 0
	var db_live := WorldDB.new()
	var c_live := Character.from_dict({
		"id": "p_swarm_trim",
		"realm_index": 0,
		"attributes": {"than_hon": 5},
		"npc_traits": {"path": ["beast_bonded"]},
	})
	var beast_rec := {
		"id": "b_active_1",
		"owner_id": c_live.id,
		"alive": true,
		"is_beast": true,
		"active_in_combat": true,
		"loyalty": 90,
		"realm_index": 0,
		"element": "kim",
	}
	db_live.put("people", c_live.to_dict())
	db_live.put("people", beast_rec)
	c_live.beasts = ["b_active_1"]
	# Tier 4 cross-realm colony (eff_unit_load >= 10.8) vs realm-0 B_swarm=5 -> evaluate_swarm_combat_metrics trims n_eff to 0!
	c_live.insect_colonies = [{
		"id": "col_overloaded",
		"species_id": "thiet_khai",
		"tier": 4,
		"mode": "maintain",
		"count": 20,
		"deploy_count": 10,
	}]
	var sh_live: StatSheet = StatSheet.build(c_live, gd, db_live, null)
	var r_live_active: Dictionary = _PreflightAnalyzer.analyze(c_live, gd, db_live, sh_live)
	assert_eq(int(r_live_active.phantom_companions.effective_beasts), 1, "active loyal beast counted")
	assert_eq(int(r_live_active.phantom_companions.deployed_swarms), 0, "overloaded swarm trimmed to n_eff==0 via creatures_linh_trung")
	assert_false(bool(r_live_active.phantom_companions.detected), "active beast alone still clears phantom_companions")

	# Bench the beast: with trimmed swarm n_eff==0 and 0 effective beasts, phantom_companions MUST be detected!
	var beast_benched: Dictionary = beast_rec.duplicate()
	beast_benched["active_in_combat"] = false
	db_live.put("people", beast_benched)
	var r_live_trimmed_only: Dictionary = _PreflightAnalyzer.analyze(c_live, gd, db_live, sh_live)
	assert_eq(int(r_live_trimmed_only.phantom_companions.effective_beasts), 0, "benched beast excluded")
	assert_eq(int(r_live_trimmed_only.phantom_companions.deployed_swarms), 0, "trimmed swarm n_eff==0 does not fake deployed_swarms")
	assert_true(bool(r_live_trimmed_only.phantom_companions.detected), "trimmed n_eff==0 swarm + 0 active beasts flags phantom_companions")


func test_pay_refusal_reasons_and_exact_rhythm_threshold_timestamp() -> void:
	var k := _k()
	# 1. Distinguish pay() refusal reasons: low_hp, pool_empty (tam_ma), and sealed_qi
	var pa_hp := _make_basic_profile(0)
	var hp_art := _make_art("blood-toll", 1.0, 0.0, 1.0, "phys", ["hit"])
	hp_art.hp_cost = 0.99
	pa_hp.arts = [hp_art]
	var pb_hp := _make_basic_profile(0)
	pb_hp.n_body = 3.0
	var r_hp: FightResult = FightBackend.run(pa_hp, pb_hp, k, 21, Fight.Order.FIXED, {"start_health_share": 0.50}, true)
	var ams_hp: Dictionary = r_hp.art_miss_summary.A as Dictionary
	assert_true(ams_hp.has("blood-toll"), "low_hp art recorded in art_miss_summary")
	assert_eq(str((ams_hp["blood-toll"] as Dictionary).get("first_reason", "")), "low_hp", "hp_cost refusal reports low_hp (not oom)")

	var pa_pool := _make_basic_profile(0)
	pa_pool.tam_ma = 0.0
	var tm_art := _make_art("demon-art", 1.0, 0.2, 1.0, "phys", ["hit"])
	tm_art.pool = &"tam_ma"
	pa_pool.arts = [tm_art]
	var r_pool: FightResult = FightBackend.run(pa_pool, pb_hp, k, 22, Fight.Order.FIXED, {}, true)
	var ams_pool: Dictionary = r_pool.art_miss_summary.A as Dictionary
	assert_true(ams_pool.has("demon-art"), "pool_empty art recorded in art_miss_summary")
	assert_eq(str((ams_pool["demon-art"] as Dictionary).get("first_reason", "")), "pool_empty", "empty tam_ma pool reports pool_empty (not oom)")

	var pa_sq := _make_basic_profile(0)
	var sq_art := _make_art("big-qi-art", 1.0, 0.25, 1.0, "phys", ["hit"])
	pa_sq.arts = [sq_art]
	var pb_sq := _make_basic_profile(0)
	pb_sq.n_body = 3.0
	var ec := EffectCompiler.new(k)
	var seal_eff: EffectDef = ec.compile({
		"id": "apply_sealed_qi",
		"on": "fight_start",
		"do": [{"status": {"id": "sealed_qi", "stacks": 1, "for": 10.0}}],
	}, "test_sealed_qi", {})
	pb_sq.effects = [seal_eff]
	var r_sq: FightResult = FightBackend.run(pa_sq, pb_sq, k, 23, Fight.Order.FIXED, {}, true)
	var ams_sq: Dictionary = r_sq.art_miss_summary.A as Dictionary
	assert_true(ams_sq.has("big-qi-art"), "sealed_qi art recorded in art_miss_summary")
	assert_eq(str((ams_sq["big-qi-art"] as Dictionary).get("first_reason", "")), "sealed_qi", "sealed_qi cap refusal reports sealed_qi (not oom)")

	# 2. Exact threshold timestamp in maybe_log_rhythm: cast at non-pulse-aligned time -> composed logs at t_act + composed_after_ms
	var pa_rh := _make_basic_profile(0)
	pa_rh.n_body = 6.0
	var slow_art := _make_art("slow-cast", 0.5, 0.05, 8.0, "phys", ["hit"])
	pa_rh.arts = [slow_art]
	var pb_rh := _make_basic_profile(0)
	pb_rh.n_body = 6.0
	var r_rh_on: FightResult = FightBackend.run(pa_rh, pb_rh, k, 29, Fight.Order.FIXED, {}, true)
	var r_rh_off: FightResult = FightBackend.run(pa_rh, pb_rh, k, 29, Fight.Order.FIXED, {}, false)
	assert_eq(r_rh_on.t_ms, r_rh_off.t_ms, "rhythm timestamp logging does not alter simulation t_ms")
	assert_eq(r_rh_on.a_end.health, r_rh_off.a_end.health, "rhythm timestamp logging does not alter health")
	var first_art_t: int = -1
	var composed_after_art_t: int = -1
	for rw: FightLogRow in r_rh_on.log_rows:
		if rw.side != "A":
			continue
		if rw.kind == FightLogRow.Kind.ART and first_art_t < 0:
			first_art_t = rw.t_ms
		elif rw.kind == FightLogRow.Kind.RHYTHM and str(rw.art_id) == "composed" and first_art_t >= 0 and composed_after_art_t < 0:
			composed_after_art_t = rw.t_ms
	assert_true(first_art_t > 0, "slow-cast fired at t > 0 (got %d)" % first_art_t)
	assert_eq(composed_after_art_t, first_art_t + k.composed_after_ms, "composed transition logs exact threshold t_act + composed_after_ms")


func test_nguyen_to_excluded_from_zero_stat_jewelry() -> void:
	var gd := game_data()
	var factory := ItemFactory.new(gd)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261213
	for base_id in ["nhan", "ngoc_boi"]:
		for _i in 40:
			var it: Dictionary = factory.artifact(rng, 2, 4, "hoa", base_id)
			for raw_af in Array(it.get("affixes", [])):
				var af: Dictionary = raw_af as Dictionary
				assert_true(
					str(af.get("id", "")) != "nguyen_to" and str(af.get("stat", "")) != "element_affinity_pct",
					"%s must never roll dead nguyen_to / element_affinity_pct affix" % base_id
				)


func test_fire_undying_ember_lantern_reserve_art_has_active_grants() -> void:
	var gd := game_data()
	var lib_items: Dictionary = Dictionary(gd.file("combat_library").get("items", {}))
	var lantern: Dictionary = Dictionary(lib_items.get("fire-undying-ember-lantern", {}))
	assert_false(lantern.is_empty(), "fire-undying-ember-lantern present")
	var ras: Array = Array(lantern.get("reserve_arts", []))
	assert_eq(ras.size(), 1, "one reserve art on lantern")
	var grants: Array = Array((ras[0] as Dictionary).get("grants", []))
	assert_true(grants.size() >= 2, "long-burn-light carries non-empty grants")

	# Compile with BuildFileCompiler and confirm zero unmodelled warning for long-burn-light + bonuses applied
	var bfc := BuildFileCompiler.new(gd)
	var bf := {
		"name": "lantern_holder",
		"realm": 2,
		"layers": [1.0, 0.0, 0.0, 0.0, 0.0],
		"arts": [{"lib": "a-branch-in-spring"}],
		"items": ["fire-undying-ember-lantern"],
	}
	var compiled: Dictionary = bfc.compile(bf)
	assert_true(bfc.errors.is_empty(), "lantern build compiles cleanly: %s" % "; ".join(bfc.errors))
	for um in bfc.unmodelled:
		assert_false(str(um).contains("long-burn-light"), "no unmodelled warning for long-burn-light: %s" % str(um))
	var sdur: Dictionary = Dictionary(compiled.get("stack_dur", {}))
	assert_true(float(sdur.get("fire|debuff", 0.0)) >= 45.0, "lantern reserve art grants >= 45% fire debuff duration")
	var found_res_eff := false
	for raw_ef in Array(compiled.get("effects", [])):
		if raw_ef is Dictionary and str((raw_ef as Dictionary).get("id", "")) == "reserve:fire-undying-ember-lantern:long-burn-light":
			found_res_eff = true
			var acts: Array = Array((raw_ef as Dictionary).get("do", []))
			var has_fire_res := false
			var has_hregen := false
			for raw_act in acts:
				if raw_act is Dictionary and (raw_act as Dictionary).get("mod") is Dictionary:
					var md: Dictionary = (raw_act as Dictionary)["mod"] as Dictionary
					if float(md.get("resist", 0.0)) >= 100.0 and str(md.get("dtype", "")) == "fire":
						has_fire_res = true
					if float(md.get("hregen_inc", 0.0)) >= 25.0:
						has_hregen = true
			assert_true(has_fire_res, "lantern reserve art passive grants >= 100 fire resist")
			assert_true(has_hregen, "lantern reserve art passive grants >= 25% health regen")
	assert_true(found_res_eff, "lantern reserve art compiles active passive effect")

	# Verify C++ build_compiler.hpp compiles the exact same build cleanly
	var core: Object = FightBackend.get_core()
	var nk: RefCounted = NativeFightPack.pack_constants_cached(core, _k())
	var nat: Dictionary = NativeFightPack.compile_build_file_strict(core, nk, gd, bf)
	assert_true(bool(nat.get("ok", false)), "C++ compiles lantern build cleanly: %s" % str(nat.get("reason", "")))


func test_art_guards_and_plain_order_compile_into_live_combat_and_item_swap() -> void:
	var gd := game_data()
	var k := _k()
	var db := WorldDB.new()
	var c := TestFixtures.character({"hoa": 60.0, "kim": 60.0}, 55, 1, 0)
	c.is_player = true
	c.id = db.add("people", c.to_dict())

	# Give the character two clean same-cooldown regular damage arts from combat_library
	# so Plain-Row order deterministically controls opening CD tie-break and cast priority.
	var lib_arts: Dictionary = Dictionary(gd.file("combat_library").get("arts", {}))
	var picked_ids: Array[String] = []
	for raw_aid in lib_arts.keys():
		var aid: String = str(raw_aid)
		var ad: Dictionary = lib_arts[aid] as Dictionary
		var cd_val: float = float(ad.get("cooldown", 0.0))
		var cart_val: float = float(ad.get("c_art", 0.0))
		if (
			absf(cd_val - 3.0) < 0.01
			and cart_val >= 1.2
			and cart_val <= 2.0
			and Array(ad.get("guards", [])).is_empty()
			and Dictionary(ad.get("requires", {})).is_empty()
			and Array(ad.get("movements", [])).is_empty()
			and float(ad.get("escape", 0.0)) <= 0.0
		):
			picked_ids.append(aid)
			if picked_ids.size() >= 2:
				break
	assert_eq(picked_ids.size(), 2, "found two same-cooldown unguarded damage library arts")
	var art_a: String = picked_ids[0]
	var art_b: String = picked_ids[1]

	c.techniques["test_guard_tech"] = {
		"def": {
			"tech_id": "test_guard_tech",
			"name": "Test Guard Tech",
			"tier": 1,
			"tech_kind": "main",
			"names": ["hoa"],
			"layers": 6,
			"bonuses": [],
			"abilities": [
				{"ability_id": art_a, "unlock_layer": 1},
				{"ability_id": art_b, "unlock_layer": 1},
			],
			"origin": "authored",
		},
		"layer": 3,
		"mastery": 0.0,
		"seal_seasons": 0,
	}
	c.main_tech = "test_guard_tech"
	var sh: StatSheet = StatSheet.build(c, gd, db, null)

	# 1. Baseline unguarded compilation & seeded live fight
	var errs_base: Array = []
	var prof_base: FighterProfile = FighterCompiler.compile(c, gd, db, sh, [], errs_base)
	assert_true(prof_base != null and errs_base.is_empty(), "baseline compiled cleanly: %s" % "; ".join(errs_base))
	assert_eq(str(prof_base.arts[0].id), art_a, "baseline opener is art_a")
	assert_false(prof_base.arts[0].has_user_guard, "baseline art_a has has_user_guard == false")

	var foe: FighterProfile = FighterCompiler.from_data("typical", 0, gd)
	foe.arts = [] as Array[ArtDef]
	foe.shields = [] as Array[WardShieldDef]
	foe.wards = [] as Array[ExtraWardDef]
	foe.ward_pts = 0.0
	foe.n_body = 4.0
	foe.m = 0.2
	var r_base: FightResult = FightBackend.run(prof_base, foe, k, 20261213, Fight.Order.FIXED, {}, true)
	var first_cast_of := func(fr: FightResult, target_art: String) -> int:
		for rw: FightLogRow in fr.log_rows:
			if rw.kind == FightLogRow.Kind.ART and rw.side == "A" and str(rw.art_id) == target_art:
				return rw.t_ms
		return -1
	var first_any_art := func(fr: FightResult) -> String:
		for rw: FightLogRow in fr.log_rows:
			if rw.kind == FightLogRow.Kind.ART and rw.side == "A":
				return str(rw.art_id)
		return ""
	var t_base: int = first_cast_of.call(r_base, art_a)
	assert_true(t_base >= 0, "baseline art_a casts in live fight (t=%d)" % t_base)
	assert_eq(first_any_art.call(r_base), art_a, "baseline first cast is art_a")

	# 2. Wire foe_hp_le_35 guard onto art_a via interaction_flags["art_guards"]
	var fin_guard := [{"read": "foe.hp_share", "op": "<=", "value": 0.35}]
	c.interaction_flags["art_guards"] = {art_a: fin_guard}
	var errs_g: Array = []
	var prof_g: FighterProfile = FighterCompiler.compile(c, gd, db, sh, [], errs_g)
	assert_true(prof_g != null and errs_g.is_empty(), "guarded profile compiled cleanly: %s" % "; ".join(errs_g))
	assert_true(prof_g.arts[0].has_user_guard, "guarded art_a has has_user_guard == true")
	assert_true(prof_g.arts[0].guards.size() >= 1, "guarded art_a carries compiled CondDef guard")

	var r_g1: FightResult = FightBackend.run(prof_g, foe, k, 20261213, Fight.Order.FIXED, {}, true)
	var r_g2: FightResult = FightBackend.run(prof_g, foe, k, 20261213, Fight.Order.FIXED, {}, true)
	var ams_g: Dictionary = r_g1.art_miss_summary.A as Dictionary
	assert_true(ams_g.has(art_a), "guarded art_a records early guard hold in art_miss_summary")
	assert_eq(str((ams_g[art_a] as Dictionary).get("first_reason", "")), "guard", "miss reason is 'guard'")
	var t_g1: int = first_cast_of.call(r_g1, art_a)
	var t_g2: int = first_cast_of.call(r_g2, art_a)
	assert_true(t_g1 > t_base, "guarded art_a casts strictly later than unguarded baseline (%d > %d)" % [t_g1, t_base])
	assert_eq(t_g1, t_g2, "guarded fight first cast t_ms is deterministic across 2 seeded runs")
	assert_eq(r_g1.t_ms, r_g2.t_ms, "guarded fight total t_ms is identical across 2 seeded runs")

	# 3. Validate after_6s ("fight.time" alias) and guard validation rejections (>2 conds, bad readable)
	var chk_after6: Dictionary = FighterCompiler.validate_art_guard_spec(
		gd, [{"read": "fight.time", "op": ">=", "value": 6.0}]
	)
	assert_true(bool(chk_after6.get("ok", false)), "after_6s fight.time alias validates cleanly")
	assert_eq(str(((chk_after6.compiled_spec as Array)[0] as Dictionary).get("read", "")), "time", "fight.time normalizes to time for FightCore")
	var chk_too_many: Dictionary = FighterCompiler.validate_art_guard_spec(
		gd,
		[
			{"read": "own.hp_share", "op": "<=", "value": 0.5},
			{"read": "own.qi_share", "op": ">=", "value": 0.4},
			{"read": "foe.hp_share", "op": "<=", "value": 0.35},
		]
	)
	assert_false(bool(chk_too_many.get("ok", true)), "more than 2 guard conditions rejected")
	var chk_bad_read: Dictionary = FighterCompiler.validate_art_guard_spec(
		gd, [{"read": "bogus.metric", "op": ">=", "value": 1.0}]
	)
	assert_false(bool(chk_bad_read.get("ok", true)), "invalid readable rejected by EffectCompiler")

	# 4. Plain-Row reorder via interaction_flags["plain_order"] + item-swap baseline parity + BuildFileCompiler parity
	c.interaction_flags.erase("art_guards")
	c.interaction_flags["plain_order"] = [art_b, art_a]
	var prof_ord: FighterProfile = FighterCompiler.compile(c, gd, db, sh)
	assert_eq(str(prof_ord.arts[0].id), art_b, "plain_order moves art_b to slot 0")
	assert_eq(str(prof_ord.arts[1].id), art_a, "plain_order moves art_a to slot 1")
	var r_ord: FightResult = FightBackend.run(prof_ord, foe, k, 20261213, Fight.Order.FIXED, {}, true)
	assert_eq(first_any_art.call(r_ord), art_b, "reordered Plain-Row changes first cast art deterministically to art_b")

	# Item-swap compiler also sees interaction_flags (art_guards & plain_order)
	c.interaction_flags["art_guards"] = {art_b: fin_guard}
	db.put("people", c.to_dict())
	var swap_base: Dictionary = FighterCompiler.build_swap_baseline(c.to_dict(), gd, db, null)
	var swap_prof: FighterProfile = FighterCompiler.from_build_file(swap_base.build_a as Dictionary, gd)
	assert_eq(str(swap_prof.arts[0].id), art_b, "swap baseline preserves plain_order")
	assert_true(swap_prof.arts[0].has_user_guard, "swap baseline compiles art_guards")

	# Direct BuildFileCompiler pass supports top-level art_guards + plain_order
	var bfc := BuildFileCompiler.new(gd)
	var direct_bf := {
		"name": "direct_guard_order",
		"realm": 1,
		"layers": [1.0, 0.0, 0.0, 0.0, 0.0],
		"arts": [{"lib": art_a}, {"lib": art_b}],
		"art_guards": {art_b: fin_guard},
		"plain_order": [art_b, art_a],
	}
	var direct_rec: Dictionary = bfc.compile(direct_bf)
	assert_true(bfc.errors.is_empty(), "BuildFileCompiler compiles direct art_guards + plain_order: %s" % "; ".join(bfc.errors))
	assert_eq(str((direct_rec.arts[0] as Dictionary).get("name", "")), art_b, "BuildFileCompiler reorders plain_order")
	assert_true(bool((direct_rec.arts[0] as Dictionary).get("has_user_guard", false)), "BuildFileCompiler sets has_user_guard")


func test_r2_native_cpp_raw_build_file_art_guards_and_plain_order_parity() -> void:
	var gd := game_data()
	var k := _k()
	var lib_arts: Dictionary = Dictionary(gd.file("combat_library").get("arts", {}))
	var art_a: String = ""
	var art_b: String = ""
	for aid_v in lib_arts.keys():
		var aid: String = str(aid_v)
		var ad: Dictionary = lib_arts[aid_v] as Dictionary
		if not Dictionary(ad.get("requires", {})).is_empty():
			continue
		if not Array(ad.get("guards", [])).is_empty():
			continue
		if float(ad.get("c_art", 0.0)) <= 0.0:
			continue
		if art_a == "":
			art_a = aid
		elif art_b == "" and aid != art_a:
			art_b = aid
			break
	assert_true(art_a != "" and art_b != "", "found two unguarded attack library arts")

	var raw_bf := {
		"name": "r2_guard_order_parity",
		"realm": 1,
		"layers": [10.0, 20.0, 10.0, 0.0, 0.0],
		"arts": [{"lib": art_a}, {"lib": art_b}],
		"art_guards": {
			art_b: [
				{"read": "foe.hp_share", "op": "<=", "value": 0.55},
				{"read": "fight.time", "op": ">=", "value": 1.0},
			],
		},
		"plain_order": [art_b, art_a],
	}
	var opp_bf := {
		"name": "r2_guard_order_opp",
		"realm": 1,
		"layers": [5.0, 10.0, 0.0, 0.0, 0.0],
		"n_body": 3.0,
		"arts": [{"lib": art_a}],
	}

	var core: Object = FightBackend.get_core()
	var nk: RefCounted = NativeFightPack.pack_constants_cached(core, k)
	var errs_gd: Array = []
	var prof_gd: FighterProfile = FighterCompiler.from_build_file(raw_bf, gd, [], errs_gd)
	assert_true(prof_gd != null and errs_gd.is_empty(), "GDScript compiles raw art_guards + plain_order: %s" % "; ".join(errs_gd))
	assert_eq(str(prof_gd.arts[0].id), art_b, "GDScript plain_order puts art_b first")
	assert_true(prof_gd.arts[0].has_user_guard, "GDScript art_b has_user_guard == true")
	assert_eq(prof_gd.arts[0].guards.size(), 2, "GDScript art_b compiled 2 user guards")

	var pk_gd: Dictionary = NativeFightPack.pack_profile_cached(core, nk, k, prof_gd)
	var nat_c: Dictionary = NativeFightPack.compile_build_file_strict(core, nk, gd, raw_bf)
	var opp_c: Dictionary = NativeFightPack.compile_build_file_strict(core, nk, gd, opp_bf)
	assert_true(bool(pk_gd.get("ok", false)), "packed GDScript profile")
	assert_true(bool(nat_c.get("ok", false)), "C++ FightCore compiles raw art_guards + plain_order: %s" % str(nat_c.get("error", "")))
	assert_true(bool(opp_c.get("ok", false)), "C++ FightCore compiles opp")

	var raw_gd: Dictionary = FightBackend.run_native_handles(
		pk_gd["handle"] as RefCounted, opp_c["handle"] as RefCounted, nk, 20261214, Fight.Order.FIXED, {}, true
	)
	var raw_nat: Dictionary = FightBackend.run_native_handles(
		nat_c["handle"] as RefCounted, opp_c["handle"] as RefCounted, nk, 20261214, Fight.Order.FIXED, {}, true
	)
	assert_eq(raw_nat.get("winner"), raw_gd.get("winner"), "GDScript vs C++ winner parity")
	assert_eq(raw_nat.get("t_ms"), raw_gd.get("t_ms"), "GDScript vs C++ t_ms parity")
	assert_eq(raw_nat.get("a_end"), raw_gd.get("a_end"), "GDScript vs C++ a_end parity")
	assert_eq(raw_nat.get("b_end"), raw_gd.get("b_end"), "GDScript vs C++ b_end parity")
	assert_eq(raw_nat.get("art_miss_summary"), raw_gd.get("art_miss_summary"), "GDScript vs C++ art_miss_summary parity")
	var ams_a: Dictionary = Dictionary(Dictionary(raw_nat.get("art_miss_summary", {})).get("A", {}))
	assert_true(ams_a.has(art_b), "C++ compiled art_b records guard hold early in fight")
	assert_eq(str(Dictionary(ams_a.get(art_b, {})).get("first_reason", "")), "guard", "C++ guard hold reason is guard")

	# Bad types are rejected symmetrically by C++ FightCore
	var bad_ag := raw_bf.duplicate(true)
	bad_ag["art_guards"] = ["not_a_dict"]
	assert_false(bool(NativeFightPack.compile_build_file_strict(core, nk, gd, bad_ag).get("ok", true)), "C++ rejects non-dict art_guards")
	var bad_po := raw_bf.duplicate(true)
	bad_po["plain_order"] = {"not": "an_array"}
	assert_false(bool(NativeFightPack.compile_build_file_strict(core, nk, gd, bad_po).get("ok", true)), "C++ rejects non-array plain_order")


func test_r2_fight_odds_propagates_no_heal_into_trial_previews() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	var tree: DaoDoTree = TestFixtures.tree()
	var builds := BuildGenerator.new(gd, tree, db)
	var items := ItemFactory.new(gd)
	var resolver := EventResolver.new(gd, db, builds, items)

	var a := Character.new()
	a.id = "p_noheal_a"
	a.name = "NoHealTester"
	a.is_player = true
	a.realm_index = 1
	a.stage = 1
	a.thien_phu = {"can_cot": 50, "ngo_tinh": 40, "than_thuc": 40, "khi_van": 30, "dao_tam": 40}
	a.linh_can = LinhCan.new()
	a.linh_can.elements = {"moc": 80.0}
	a.techniques["test_heal_tech"] = {
		"def": {
			"id": "test_heal_tech",
			"name": "Test Heal Tech",
			"tech_kind": "main",
			"element": "moc",
			"tier": 1,
			"layers": 6,
			"bonuses": [{"stat": "healing_pct", "value": 80.0}],
			"abilities": [{"ability_id": "a-branch-in-spring", "unlock_layer": 1}],
			"origin": "authored",
		},
		"layer": 5,
		"mastery": 0.0,
		"seal_seasons": 0,
	}
	a.main_tech = "test_heal_tech"
	db.put("people", a.to_dict())

	var b := Character.new()
	b.id = "npc_noheal_b"
	b.name = "NoHealFoe"
	b.realm_index = 1
	b.stage = 1
	b.thien_phu = {"can_cot": 40, "ngo_tinh": 40, "than_thuc": 40, "khi_van": 30, "dao_tam": 40}
	b.linh_can = LinhCan.new()
	b.linh_can.elements = {"hoa": 60.0}
	db.put("people", b.to_dict())

	var sh_a: StatSheet = StatSheet.build(a, gd, db, null)
	var odds_default: Dictionary = resolver.fight_odds(a, sh_a, b, FightRequest.Situation.FORESEEN, [], {"samples": 8, "world_seed": 7, "season_idx": 1})
	var odds_noheal: Dictionary = resolver.fight_odds(a, sh_a, b, FightRequest.Situation.FORESEEN, [], {"samples": 8, "world_seed": 7, "season_idx": 1, "no_heal": true})
	var odds_choice_noheal: Dictionary = resolver.fight_odds(
		a, sh_a, b, FightRequest.Situation.FORESEEN, [],
		{"samples": 8, "world_seed": 7, "season_idx": 1, "choice": {"check": {"type": "combat", "no_heal": true}}}
	)
	assert_true(bool(odds_default.get("ran", false)), "default odds ran")
	assert_false(bool(odds_default.get("no_heal", true)), "default odds report no_heal == false")
	assert_true(bool(odds_noheal.get("no_heal", false)), "explicit no_heal=true propagated to fight_odds")
	assert_true(bool(odds_choice_noheal.get("no_heal", false)), "choice.check.no_heal=true propagated to fight_odds")
	assert_eq(int(odds_noheal.get("wins", -1)), int(odds_choice_noheal.get("wins", -2)), "choice no_heal matches explicit no_heal wins")
	assert_true(
		float(odds_noheal.get("chance", 1.0)) <= float(odds_default.get("chance", 0.0)),
		"no_heal=true does not inflate healing fighter win odds"
	)


# ==============================================================================
# 5. MP-15: 0.45x Fastest-Art Opening CD Parity
# ==============================================================================


func test_mp15_opening_fastest_art_cd_is_045x_with_escape_exclusion_and_min_floor() -> void:
	assert_near(Fight.FIRST_ART_OPENING_CD_MULT, 0.45, 1e-9, "Fight facade documents 0.45x opening CD constant")
	var p := _probe(
		_dummy({}, [
			{"name": "slow_slash", "c": 1.2, "cost": 0.05, "cd": 4.0},
			{"name": "quick_slash", "c": 0.8, "cost": 0.04, "cd": 2.0},
			{"name": "step_out", "c": 0.0, "cost": 0.03, "cd": 1.5, "escape": 0.5},
		]),
		_dummy({}, [{"name": "jab", "c": 0.6, "cost": 0.03, "cd": 1.0}])
	)
	var ready_a: Array = Array(p.get_side_field(SIDE_A, "ready"))
	assert_eq(ready_a, [4000, 900, 1500], "fastest non-escape art (2.0s) opens at 900ms; slower (4.0s) & escape (1.5s) unchanged")
	var ready_b: Array = Array(p.get_side_field(SIDE_B, "ready"))
	assert_eq(ready_b, [500], "1.0s * 0.45 = 0.45s clamps at cooldown_min (500 ms)")


# ==============================================================================
# 6. MP-01: FightScreen Auto-Play Flag & Backward Compatibility
# ==============================================================================


func test_mp01_fight_screen_auto_play_live_fights_and_backward_compat() -> void:
	var fs: FightScreen = auto_free(FightScreen.new())
	add_child(fs)

	# Default (practice/test/showcase) remains paused on open
	fs.open_fight(_sample_fight(), "Practice fight")
	assert_false(fs.is_playing(), "practice fight defaults to paused")
	assert_eq(fs._playback_state.text, "Paused", "header shows Paused for non-live default")

	# Explicit auto_play = true starts playing immediately
	fs.open_fight(_sample_fight(), "Foreseen", true)
	assert_true(fs.is_playing(), "explicit auto_play=true starts playback")
	assert_eq(fs._playback_state.text, "Playing", "header shows Playing when auto-started")

	# Pause toggle & instant Skip still work cleanly
	fs._toggle()
	assert_false(fs.is_playing(), "Space/toggle pauses auto-started playback")
	fs._skip()
	assert_false(fs.is_playing(), "Skip stops playback")
	assert_eq(fs._playback_state.text, "Ended", "Skip jumps straight to Ended")

	# Live fight DTO flag (`is_live_fight: true`) auto-plays when auto_play_live_fights == true
	fs.open_fight(_sample_fight({"is_live_fight": true}), "Foreseen")
	assert_true(fs.is_playing(), "is_live_fight DTO auto-plays by default")

	# Disabling auto_play_live_fights pauses live fights unless explicitly overridden
	fs.set_auto_play_live_fights(false)
	fs.open_fight(_sample_fight({"is_live_fight": true}), "Foreseen")
	assert_false(fs.is_playing(), "set_auto_play_live_fights(false) keeps live fight paused")


# ==============================================================================
# 7. MP-01: EventResolver Live Fight Snapshot & inspect_combat_choice
# ==============================================================================


func test_mp01_event_resolver_fight_snapshot_and_inspect_combat_choice() -> void:
	var w := _make_combat_world()
	var resolver: EventResolver = w.resolver
	var c: Character = w.c
	var foe: Character = w.foe
	var sheet: StatSheet = w.sheet

	var ev := {
		"title": "Mountain Ambush",
		"place_id": w.place_id,
		"npc_id": foe.id,
		"choices": [
			{"label": "Stand and fight", "check": {"type": "combat", "enemy": foe.id, "situation": "foreseen"}},
			{"label": "Sudden strike", "check": {"type": "combat", "enemy": foe.id, "situation": "blind"}},
			{"label": "Parley", "check": {"type": "none"}},
		],
	}
	var ic0: Dictionary = resolver.inspect_combat_choice(c, ev, 0)
	assert_true(bool(ic0.is_combat), "choice 0 is combat")
	assert_eq(str(ic0.enemy_id), foe.id, "enemy_id resolved")
	assert_eq(str(ic0.situation), "foreseen", "foreseen situation parsed")
	assert_false(bool(ic0.skip_prep), "foreseen does not skip FightPrepOverlay")

	var ic1: Dictionary = resolver.inspect_combat_choice(c, ev, 1)
	assert_true(bool(ic1.is_combat), "choice 1 is combat")
	assert_true(bool(ic1.skip_prep), "blind encounter skips FightPrepOverlay")

	var ic2: Dictionary = resolver.inspect_combat_choice(c, ev, 2)
	assert_false(bool(ic2.is_combat), "non-combat choice reports is_combat=false")

	var seq_before: int = resolver.last_fight_seq
	assert_false(resolver.has_last_fight_since(seq_before), "no fight before fight_check")
	var fought: Dictionary = resolver.fight_check(c, sheet, foe, rng(77), FightRequest.Situation.FORESEEN)
	assert_true(bool(fought.ran), "fight_check ran real fight")
	assert_true(resolver.has_last_fight_since(seq_before), "has_last_fight_since detects new fight")
	var snap: Dictionary = resolver.last_fight_snapshot()
	assert_eq(int(snap.get("seq", 0)), resolver.last_fight_seq, "snapshot seq matches resolver")
	assert_true(snap.get("result") is FightResult, "snapshot holds FightResult")
	assert_true(snap.get("a_profile") is FighterProfile and snap.get("b_profile") is FighterProfile, "snapshot holds compiled profiles")
	assert_eq(str(snap.get("situation", "")), "foreseen", "snapshot records effective situation")
	assert_eq(Array(snap.get("names", [])), [c.name, foe.name], "snapshot records fighter names")


# ==============================================================================
# 8. MP-30: Combat Belt Pills (Data, Compile, Prep UI, C++ Trigger, Settlement)
# ==============================================================================


func test_mp30_combat_belt_pills_data_compile_ui_and_engine_trigger() -> void:
	var w := _make_combat_world()
	var gd: GameData = w.gd
	var db: WorldDB = w.db
	var items: ItemFactory = w.items
	var c: Character = w.c
	var sheet: StatSheet = w.sheet

	# 4a. Data-driven combat_belt specs on all 6 brewed elixirs
	for rid in ["hoi_xuan_dan", "sinh_co_tao_hoa_dan", "tu_khi_dan", "hoang_long_dan", "thanh_doc_dan", "tinh_tam_dan"]:
		var cb: Dictionary = FighterCompiler.combat_belt_recipe_spec(gd, rid)
		assert_false(cb.is_empty(), "recipe %s defines combat_belt config" % rid)
		assert_true(str(cb.get("trigger", "")) != "" and str(cb.get("effect", "")) != "", "%s has trigger & effect" % rid)

	# 4b. Owned pill discovery & compilation (with ranking & blind guards)
	var pill_rec: Dictionary = items.pill("hoi_xuan_dan", 1, 2)
	pill_rec["owner_id"] = c.id
	var pill_id: String = db.add("items", pill_rec)
	var held: Array = FighterCompiler.held_combat_belt_pills(c, gd, db)
	assert_eq(held.size(), 1, "held_combat_belt_pills finds owned hoi_xuan_dan")
	assert_eq(str(held[0].recipe_id), "hoi_xuan_dan")

	var fp := {"situation": "foreseen", "combat_belt_pill": {"item_id": pill_id, "recipe_id": "hoi_xuan_dan", "quality": 1}}
	var comp: Dictionary = FighterCompiler.compile_combat_belt_pill(c, gd, db, sheet, fp)
	assert_true(bool(comp.get("ok", false)), "compile_combat_belt_pill succeeds in foreseen")
	assert_eq(str(Dictionary(comp.effect).get("id", "")), "combat_belt:hoi_xuan_dan")
	assert_true(FighterCompiler.compile_combat_belt_pill(c, gd, db, sheet, {"situation": "blind", "combat_belt_pill": fp.combat_belt_pill}).is_empty(), "skipped in blind")
	assert_true(FighterCompiler.compile_combat_belt_pill(c, gd, db, sheet, {"situation": "foreseen", "for_ranking": true, "combat_belt_pill": fp.combat_belt_pill}).is_empty(), "skipped in ranking")

	# 4c. FightPrepOverlay 1-slot Combat Belt selector UI
	var fs: FightScreen = auto_free(FightScreen.new())
	add_child(fs)
	var emitted: Array = []
	fs.fight_prep_changed.connect(func(act: String, params: Variant): emitted.append([act, params]))
	fs.open_fight_prep({"situation": "foreseen", "fight_prep": {}, "held_prep": [], "held_belt_pills": held})
	var btn: Button = fs._prep_overlay.find_child("BeltPill_hoi_xuan_dan", true, false) as Button
	assert_true(btn != null, "FightPrepOverlay renders BeltPill_hoi_xuan_dan toggle")
	assert_false(btn.button_pressed, "Combat Belt Pill defaults OFF")
	btn.button_pressed = true
	assert_eq(str(fs.combat_belt_pill_state().get("recipe_id", "")), "hoi_xuan_dan", "toggling arms combat belt pill")
	assert_true(emitted.size() >= 1 and str(emitted[0][0]) == "set_combat_belt_pill", "emits set_combat_belt_pill signal")

	# 4d. C++ FightCore V_BURN_PILL active belt modes + single-use + legacy burn_pill smoke preservation
	var p := _probe(_dummy({"pill": {"element": "fire", "grade": 2}}), _dummy())
	var hp_max: float = p.get_hp_max(SIDE_A)
	p.set_hp(SIDE_A, hp_max * 0.30)
	var hp0: float = p.get_hp(SIDE_A)
	p.run_actions(SIDE_A, [{"burn_pill": {"belt_effect": "heal_hp_pct", "value": 0.20}}], {})
	assert_near(p.get_hp(SIDE_A), hp0 + hp_max * 0.20, 1e-4, "heal_hp_pct belt pill restores 20% max HP")
	var hp1: float = p.get_hp(SIDE_A)
	p.run_actions(SIDE_A, [{"burn_pill": {"belt_effect": "heal_hp_pct", "value": 0.20}}], {})
	assert_near(p.get_hp(SIDE_A), hp1, 1e-4, "belt pill triggers at most once per fight")
	# Legacy burn_pill smoke still fires independently!
	p.run_actions(SIDE_A, [{"burn_pill": {}}], {})
	assert_true(p.eval_read(SIDE_B, "own.debuff.fire") >= 8.0 - 1e-6, "legacy burn_pill smoke remains intact alongside belt pill")

	# 4e. EventResolver settlement consumes 1 pill & applies minor dan_doc when belt pill fires
	var res_fake := FightResult.new()
	var log_r := FightLogRow.new()
	log_r.kind = FightLogRow.Kind.EFFECT
	log_r.t_ms = 3000
	log_r.side = "A"
	log_r.art_id = &"combat_belt:hoi_xuan_dan"
	res_fake.log_rows = [log_r]
	var dd_before: float = c.dan_doc
	var settled: Dictionary = (w.resolver as EventResolver)._settle_combat_belt_pill(c, sheet, res_fake, fp)
	assert_true(bool(settled.get("used", false)), "settlement detects combat_belt:hoi_xuan_dan trigger")
	assert_eq(int(db.get_record("items", pill_id).get("qty", -1)), 1, "pill stack decremented 2 -> 1")
	assert_true(c.dan_doc > dd_before, "minor post-fight dan_doc applied on trigger")

	# 4f. Settlement skips reserved item_id and picks highest-quality unreserved fallback stack (Review P1 #6)
	db.get_record("items", pill_id)["reserved"] = true
	var q0_rec: Dictionary = items.pill("hoi_xuan_dan", 0, 1)
	q0_rec["owner_id"] = c.id
	var q0_id: String = db.add("items", q0_rec)
	var q3_rec: Dictionary = items.pill("hoi_xuan_dan", 3, 2)
	q3_rec["owner_id"] = c.id
	var q3_id: String = db.add("items", q3_rec)
	var settled_fb: Dictionary = (w.resolver as EventResolver)._settle_combat_belt_pill(c, sheet, res_fake, fp)
	assert_eq(str(settled_fb.get("item_id", "")), q3_id, "fallback skips reserved stack and picks highest quality (Q3)")
	assert_eq(int(db.get_record("items", pill_id).get("qty", -1)), 1, "reserved stack untouched")
	assert_eq(int(db.get_record("items", q0_id).get("qty", -1)), 1, "lower-quality Q0 stack untouched")
	assert_eq(int(db.get_record("items", q3_id).get("qty", -1)), 1, "Q3 stack decremented 2 -> 1")


# ==============================================================================
# 9. Review P0 #1 & #2: FightPrepOverlay Cancel, Esc/Hotkey Safety, Odds-Busy Guard
# ==============================================================================


func test_review_fight_prep_cancel_hotkeys_with_null_pb_and_odds_busy_guard() -> void:
	var fs: FightScreen = auto_free(FightScreen.new())
	add_child(fs)
	var closed_count: Array = [0]
	var settings_count: Array = [0]
	fs.closed.connect(func(): closed_count[0] += 1)
	fs.settings_requested.connect(func(): settings_count[0] += 1)

	# Open prep on a fresh FightScreen (_pb == null — first fight of session)
	fs.open_fight_prep({"situation": "foreseen", "fight_prep": {}, "held_prep": [], "held_belt_pills": []})
	assert_true(fs.is_fight_prep_open(), "prep overlay is open")
	var cancel_btn: Button = fs._prep_overlay.find_child("CancelFightPrepBtn", true, false) as Button
	var begin_btn: Button = fs._prep_overlay.find_child("BeginFightBtn", true, false) as Button
	assert_true(cancel_btn != null and begin_btn != null, "footer renders both Cancel and Begin Fight buttons")
	assert_false(begin_btn.disabled, "BeginFightBtn enabled when odds preview is idle")

	# P0 #2: odds busy disables BeginFightBtn
	fs.set_fight_prep_odds({}, true)
	assert_true(fs.is_fight_prep_odds_busy(), "odds busy flag set")
	begin_btn = fs._prep_overlay.find_child("BeginFightBtn", true, false) as Button
	assert_true(begin_btn.disabled, "BeginFightBtn disabled while odds recompute is in flight")
	fs.set_fight_prep_odds({}, false)

	# P0 #1: playback hotkeys (S, ., ,, Space) must not crash when _pb == null during _prep_open
	for kc in [KEY_S, KEY_PERIOD, KEY_COMMA, KEY_SPACE]:
		var ev_k := InputEventKey.new()
		ev_k.pressed = true
		ev_k.physical_keycode = kc
		fs._input(ev_k)
	assert_true(fs.is_fight_prep_open(), "playback hotkeys swallowed while prep is open")

	# P0 #1: Esc closes prep & FightScreen cleanly without emitting settings_requested or leaking _prep_open
	var ev_esc := InputEventKey.new()
	ev_esc.pressed = true
	ev_esc.physical_keycode = KEY_ESCAPE
	fs._input(ev_esc)
	assert_false(fs.is_fight_prep_open(), "Esc closes prep overlay without leaking _prep_open")
	assert_false(fs.visible, "Esc hides FightScreen to return to Event Card")
	assert_eq(int(closed_count[0]), 1, "closed signal emitted once on prep cancel")
	assert_eq(int(settings_count[0]), 0, "Esc during prep does not open settings")

	# Cancel button also cleanly closes prep & emits closed
	fs.open_fight_prep({"situation": "foreseen", "fight_prep": {}, "held_prep": [], "held_belt_pills": []})
	cancel_btn = fs._prep_overlay.find_child("CancelFightPrepBtn", true, false) as Button
	cancel_btn.pressed.emit()
	assert_false(fs.is_fight_prep_open(), "Cancel button clears _prep_open")
	assert_eq(int(closed_count[0]), 2, "Cancel button emits closed")


# ==============================================================================
# 10. Review P0 #1 (Systems): Grade-3+ Masterwork Artifact `item["arts"]` Compiles
# ==============================================================================


func test_review_masterwork_non_named_artifact_arts_compile_into_profile() -> void:
	var w := _make_combat_world()
	var gd: GameData = w.gd
	var db: WorldDB = w.db
	var items: ItemFactory = w.items
	var c: Character = w.c
	c.realm_index = 2
	c.level = int(Ladder.band(gd, 2)[0])
	var mw_item: Dictionary = items.artifact(rng(404), 2, 3, "tho", "con")
	var mw_arts: Array = Array(mw_item.get("arts", []))
	assert_true(not mw_arts.is_empty(), "Grade-3 Staff rolls a masterwork authored art")
	var mw_art_id: String = str(mw_arts[0])
	mw_item["owner_id"] = c.id
	var mw_id: String = db.add("items", mw_item)
	c.equipped = [mw_id]
	var sheet := StatSheet.build(c, gd, db, null)
	var errs: Array = []
	var prof: FighterProfile = FighterCompiler.compile(c, gd, db, sheet, [], errs)
	assert_true(prof != null and errs.is_empty(), "FighterCompiler compiles masterwork Staff: %s" % "; ".join(errs))
	var compiled_ids: Array = []
	for a in prof.arts:
		compiled_ids.append(str(a.id))
	assert_true(compiled_ids.has(mw_art_id), "masterwork artifact art '%s' compiled into FighterProfile.arts (%s)" % [mw_art_id, str(compiled_ids)])
