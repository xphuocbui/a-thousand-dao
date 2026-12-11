extends DaoTestSuite
## Stage-1 Polish Suite (MP-01, MP-15, MP-30):
##   1. MP-15: 0.45x initial CD on fastest active non-escape art (with cooldown_min floor & escape exclusion).
##   2. MP-01: FightScreen auto_play flag (explicit true, fight.auto_play, fight.is_live_fight, backward-compat default false, Skip/Pause).
##   3. MP-01: EventResolver live fight snapshot (last_fight_seq, has_last_fight_since, last_fight_snapshot, inspect_combat_choice).
##   4. MP-30: Combat Belt Pills data config (6 recipes), FighterCompiler compilation & guards, FightPrepOverlay 1-slot selector,
##             C++ FightCore V_BURN_PILL belt modes (heal/qi/cleanse/soul_shield) + single-use + legacy smoke preservation,
##             and EventResolver post-fight consumption + dan_doc settlement.

const DEFAULTS_PATH := "res://tests/parity/sim_defaults.json"
const SIDE_A := FightProbeAdapter.SIDE_A
const SIDE_B := FightProbeAdapter.SIDE_B


static func _k() -> CombatConstants:
	return CombatConstants.from_game_data(TestFixtures.game_data())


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


static func _probe(a: Dictionary, b: Dictionary, fight_seed: int = 11) -> FightProbeAdapter:
	var k := _k()
	var loader := FighterProfileLoader.new(k)
	var pa: FighterProfile = loader.from_sim_build(a, "a")
	var pb: FighterProfile = loader.from_sim_build(b, "b")
	assert(loader.errors.is_empty(), "; ".join(loader.errors))
	var p: FightProbeAdapter = FightProbeAdapter.create(pa, pb, k, fight_seed, Fight.Order.FIXED)
	assert(p != null, "FightProbeAdapter.create returned null")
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
# 1. MP-15: 0.45x Fastest-Art Opening CD Parity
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
# 2. MP-01: FightScreen Auto-Play Flag & Backward Compatibility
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
# 3. MP-01: EventResolver Live Fight Snapshot & inspect_combat_choice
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
# 4. MP-30: Combat Belt Pills (Data, Compile, Prep UI, C++ Trigger, Settlement)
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
# 5. Review P0 #1 & #2: FightPrepOverlay Cancel, Esc/Hotkey Safety, Odds-Busy Guard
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
# 6. Review P0 #1 (Systems): Grade-3+ Masterwork Artifact `item["arts"]` Compiles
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
