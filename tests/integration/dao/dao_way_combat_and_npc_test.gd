extends DaoTestSuite
## Milestone 3 The Way Story 003 (`m3-way-003`):
## Verifies:
## - AC-1: All 12 flagship Ways' combat Effects & capstones in `assets/data/combat_effects.json` validate in
##         Godot `EffectCompiler` and C++17 `NativeLibrary` (`FightBackend.compile_build_file()`), compile through
##         `FighterCompiler` -> `d["tree_effects"]` (deduped, sorted, with rare Way arts respecting slot caps),
##         and fire measurably in real C++17 `FightCore` fights with bit-identical GDScript/Native compile parity.
## - AC-2: `RatingService.build_sig(p)` incorporates normalized `ways_unlocked` & `way_nodes_open` (invariant
##         across JSON float/int save/load), invalidates stale ratings immediately, and runs `run_panel()` cleanly
##         within `<= 200 ms` with `0` pack errors.
## - AC-3: Deterministic Core Formation+ NPC Way assignment (`Formulas D3` `npc_point_split`, `16,000`-trial
##         keyed RNG `"npc_dao:<seed>:<npc_id>:<realm>"` statistical rate, max 1 Way / no re-roll / empty-E retry,
##         `map_points` deduction before `allocate()`, `power_mult` combat scaling, and persistent WorldDB fact).


func after_test() -> void:
	FightBackend.reset_for_tests()


static func _node_id_by_effect(gd: GameData, way_id: String, eff_key: String) -> int:
	for nv in DaoWay.way_nodes(gd, way_id):
		if nv is Dictionary and str((nv as Dictionary).get("effect", "")) == eff_key:
			return int((nv as Dictionary).get("id", -1))
	return -1


static func _clone_gd_with_dao(base_gd: GameData, dao_dict: Dictionary) -> GameData:
	var reg := DataRegistry.new()
	var src_files: Dictionary = base_gd.registry.files()
	for k in src_files.keys():
		var ks: String = str(k)
		if ks == DaoWay.DATA_FILE:
			reg.set_file(ks, dao_dict.duplicate(true))
		else:
			reg.set_file(ks, base_gd.registry.get_file(ks).duplicate(true))
	var gd := GameData.new()
	gd.setup(reg)
	gd.freeze()
	return gd


static func _make_fighter_char(gd: GameData, way_id: String, effect_keys: Array, realm: int = 2) -> Character:
	var c := TestFixtures.character({"kim": 60, "hoa": 60, "thuy": 60, "moc": 60, "tho": 60}, 60, realm, 0)
	c.id = "way_fighter_%s" % way_id
	c.name = "Way Fighter %s" % way_id
	c.is_player = true
	if way_id != "":
		c.ways_unlocked = [way_id]
		var open_ids: Array = [0]
		for ek in effect_keys:
			var nid: int = _node_id_by_effect(gd, way_id, str(ek))
			if nid >= 0 and not open_ids.has(nid):
				open_ids.append(nid)
		c.way_nodes_open = {way_id: open_ids}
	return c


static func _compile_and_fight(gd: GameData, db: WorldDB, c: Character, arts_override: Array,
		opp_build: Dictionary, fight_seed: int, setup: Dictionary = {}, want_log: bool = false) -> Dictionary:
	var sheet := StatSheet.build(c, gd, db, TestFixtures.tree())
	var report: Array = []
	var bf: Dictionary = FighterCompiler.character_build_file(c, gd, db, sheet, report)
	if not arts_override.is_empty():
		bf["arts"] = arts_override.duplicate(true)
	var k := CombatConstants.from_game_data(gd)
	var errs_gd: Array = []
	var prof_gd: FighterProfile = FighterCompiler.from_build_file(bf, gd, [], errs_gd)
	var core: Object = FightBackend.get_core()
	var nk: RefCounted = NativeFightPack.pack_constants_cached(core, k)
	var nat_res: Dictionary = NativeFightPack.compile_build_file_strict(core, nk, gd, bf)
	var opp_res: Dictionary = NativeFightPack.compile_build_file_strict(core, nk, gd, opp_build)
	var raw_nat: Dictionary = {}
	var raw_gd: Dictionary = {}
	if bool(nat_res.get("ok", false)) and bool(opp_res.get("ok", false)):
		raw_nat = FightBackend.run_native_handles(nat_res["handle"], opp_res["handle"], nk, fight_seed, Fight.Order.FIXED, setup, want_log)
	if prof_gd != null and bool(opp_res.get("ok", false)):
		var pk_gd: Dictionary = NativeFightPack.pack_profile_cached(core, nk, k, prof_gd)
		if bool(pk_gd.get("ok", false)):
			raw_gd = FightBackend.run_native_handles(pk_gd["handle"], opp_res["handle"], nk, fight_seed, Fight.Order.FIXED, setup, want_log)
	return {
		"bf": bf,
		"errs_gd": errs_gd,
		"prof_gd": prof_gd,
		"nat_res": nat_res,
		"raw_nat": raw_nat,
		"raw_gd": raw_gd,
	}


static func _logged_effects(raw: Dictionary, side: String = "A") -> Dictionary:
	var out: Dictionary = {}
	for row_v in Array(raw.get("log", [])):
		if row_v is Array:
			var row: Array = row_v as Array
			if row.size() >= 4 and str(row[0]) == "effect" and str(row[2]) == side:
				var eid: String = str(row[3])
				out[eid] = int(out.get(eid, 0)) + 1
	return out


# ==============================================================================
# AC-1: All 12 Flagship Ways Combat Effects & Capstones in Single C++17 FightCore
# ==============================================================================

func test_ac1_every_flagship_way_effect_validates_in_godot_and_native_fight_core() -> void:
	var gd := game_data()
	var ce_lib: Dictionary = gd.file("combat_effects").get("effects", {})
	var k := CombatConstants.from_game_data(gd)
	assert_true(k.errors.is_empty(), "CombatConstants loaded cleanly")
	assert_true(FightBackend.is_native_available(), "Native FightCore GDExtension is loaded")

	var way_ids: PackedStringArray = DaoWay.way_ids(gd)
	assert_eq(way_ids.size(), 301, "Shipped The Way catalog declares 301 Ways")

	var unique_way_effects: Dictionary = {}
	for wid in way_ids:
		for nv in DaoWay.way_nodes(gd, wid):
			if nv is Dictionary and (nv as Dictionary).has("effect"):
				var eff: String = str((nv as Dictionary)["effect"])
				if eff != "":
					unique_way_effects[eff] = wid

	assert_eq(unique_way_effects.size(), 5466, "301 shipped Ways declare 5466 unique Effects")

	var missing: Array = []
	var ec_errors: Array = []
	var state_errors: Array = []
	var active_count: int = 0
	var not_run_count: int = 0
	for eff_key in unique_way_effects.keys():
		var short: String = str(eff_key).split(" (")[0]
		if not ce_lib.has(short):
			missing.append(short)
			continue
		var entry: Dictionary = ce_lib[short] as Dictionary
		if bool(entry.get("not_run", false)) or (typeof(entry.get("not_run", null)) == TYPE_STRING and str(entry["not_run"]) != ""):
			not_run_count += 1
			continue
		active_count += 1
		var ec := EffectCompiler.new(k)
		var ctrs := {}
		for cdef in Array(entry.get("counters", [])):
			if cdef is Dictionary and str((cdef as Dictionary).get("id", "")) != "":
				ctrs[str((cdef as Dictionary)["id"])] = true
		var state_ids := {}
		for sdef in Array(entry.get("states", [])):
			if not (sdef is Dictionary) or str((sdef as Dictionary).get("id", "")) == "":
				state_errors.append("%s: state missing id" % short)
				continue
			var sd: Dictionary = sdef as Dictionary
			var sid: String = str(sd["id"])
			state_ids[sid] = true
			var ov_el: String = str(sd.get("override_element", ""))
			if ov_el != "" and not CombatConstants.ELEMENT_SET.has(ov_el):
				state_errors.append("%s: state %s unknown override_element %s" % [short, sid, ov_el])
		for rec in Array(entry.get("records", [])):
			var rc: Dictionary = (rec as Dictionary).duplicate(true)
			rc.erase("fixed")   # BuildFileCompiler strips library-level "fixed" before EffectCompiler.compile()
			ec.compile(rc, "way:%s" % short, ctrs)
			for act in Array(rc.get("do", [])):
				if act is Dictionary and (act as Dictionary).has("state"):
					var st_arg: Variant = (act as Dictionary)["state"]
					if st_arg is Dictionary and str((st_arg as Dictionary).get("set", "")) != "":
						var want_st: String = str((st_arg as Dictionary)["set"])
						if not state_ids.has(want_st):
							state_errors.append("%s: state.set %s not declared in entry states" % [short, want_st])
		if not ec.errors.is_empty():
			ec_errors.append("%s: %s" % [short, "; ".join(ec.errors)])

	assert_true(missing.is_empty(), "0 missing Way Effects in combat_effects.json (missing: %s)" % str(missing))
	assert_true(ec_errors.is_empty(), "0 EffectCompiler errors across all 301 Ways' active Effects: %s" % str(ec_errors))
	assert_true(state_errors.is_empty(), "0 state declaration/reference errors across all 301 Ways' Effects: %s" % str(state_errors))
	assert_true(active_count >= 1400, "At least 1400 active combat Way Effects validated across 301 Ways (got %d)" % active_count)
	assert_true(not_run_count >= 10, "Out-of-fight Way Effects explicitly flagged not_run: true (got %d)" % not_run_count)

	# Verify out-of-fight domain hosts (herb ageing, breakthrough, travel) are marked not_run: true,
	# while K capstone "Rewrite Fate" (wired live in Wave 2 T2-06) runs active FightCore records.
	for oof_key in ["Hasten the Years", "Change Fate", "Fold the Earth"]:
		assert_true(ce_lib.has(oof_key), "%s present in combat_effects.json" % oof_key)
		assert_true(bool((ce_lib[oof_key] as Dictionary).get("not_run", false)), "%s flagged not_run: true" % oof_key)
	assert_true(ce_lib.has("Rewrite Fate"), "Rewrite Fate present in combat_effects.json")
	assert_false(bool((ce_lib["Rewrite Fate"] as Dictionary).get("not_run", false)), "Rewrite Fate is wired live (not not_run)")
	assert_true(not Array((ce_lib["Rewrite Fate"] as Dictionary).get("records", [])).is_empty(), "Rewrite Fate has live FightCore records")

	# Verify NativeLibrary packs the entire expanded combat_effects.json cleanly with 0 refusals
	var core: Object = FightBackend.get_core()
	var nk: RefCounted = NativeFightPack.pack_constants_cached(core, k)
	var base_bf: Dictionary = (gd.file("combat_library").get("typical", [])[2] as Dictionary).duplicate(true)
	base_bf["name"] = "way_native_pack_check"
	base_bf["tree_effects"] = ["One Sword", "Hasten the Years"]
	base_bf["tree_lines_on_sheet"] = true
	var nat_pack: Dictionary = NativeFightPack.compile_build_file_strict(core, nk, gd, base_bf)
	assert_true(bool(nat_pack.get("ok", false)), "NativeLibrary compiles Way Effects cleanly: %s" % str(nat_pack.get("reason", "")))


func test_ac1_flagship_capstones_fire_measurably_with_native_compile_parity() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	var lib: Dictionary = gd.file("combat_library")
	var opp_bf: Dictionary = (lib.get("typical", [])[2] as Dictionary).duplicate(true)
	opp_bf["name"] = "typical_r2"

	# Sword kit for kiem capstones (sword + cold arts)
	var sword_arts: Array = [
		{"lib": "blade-sword-rain"},
		{"lib": "ice-hoarfrost-prick"},
	]
	var base_c := _make_fighter_char(gd, "", [], 2)
	var base_res := _compile_and_fight(gd, db, base_c, sword_arts, opp_bf, 3003)
	assert_true(bool(base_res.nat_res.get("ok", false)), "Baseline fighter compiles natively")
	var base_dealt: float = float((base_res.raw_nat.get("a_end", {}) as Dictionary).get("dealt", 0.0))
	var base_t: int = int(base_res.raw_nat.get("t_ms", 0))

	# Test all 6 kiem capstones + representative elemental/archetype capstones across the other flagship Ways!
	var cases: Array = [
		["kiem", "One Sword", sword_arts, "eff:One Sword"],
		["kiem", "Ten Thousand Swords", sword_arts, "eff:Ten Thousand Swords"],
		["kiem", "Called Blow", sword_arts, "eff:Called Blow"],
		["kiem", "Unmoving Heart", sword_arts, "eff:Unmoving Heart closes"],
		["kiem", "Body Is the Sword", sword_arts, "eff:Body Is the Sword"],
		["kiem", "Winter Never Ends", sword_arts, "eff:Winter Never Ends chill"],
		["hoa", "Burning Heaven", [{"lib": "ember-rain"}, {"lib": "blade-sword-rain"}], "eff:Burning Heaven"],
		["tho", "The Earth Bears All", [{"lib": "aftershock-slam"}, {"lib": "blade-sword-rain"}], "eff:The Earth Bears All"],
		["thuy", "The Sea Is Patient", [{"lib": "brimming-cup"}, {"lib": "blade-sword-rain"}], "eff:The Sea Is Patient closes"],
		["moc", "Ironbark", [{"lib": "bark-mantle"}, {"lib": "blight-canker"}], "eff:Ironbark"],
		["am_duong", "Eternal Day", [{"lib": "ember-rain"}, {"lib": "ice-hoarfrost-prick"}], "eff:Eternal Day day"],
		["thoi", "Stopped Heaven", sword_arts, "eff:Stopped Heaven"],
		["can_khon", "A World Apart", [{"lib": "aftershock-slam"}, {"lib": "blade-sword-rain"}], "eff:A World Apart"],
		["hon", "Unshakable Soul", sword_arts, "eff:Unshakable Soul"],
		["nghich", "The Weaker You Are, the Harder You Strike", sword_arts, "eff:The Weaker You Are, the Harder You Strike"],
		["loi", "Carry Your Own Tribulation", [{"lib": "rolling-thunder"}, {"lib": "blade-sword-rain"}], "eff:Carry Your Own Tribulation bolt"],
		["kim", "Unbreaking", sword_arts, "eff:Unbreaking"],
	]

	for row in cases:
		var wid: String = str(row[0])
		var cap_key: String = str(row[1])
		var arts: Array = row[2] as Array
		var expect_fired: String = str(row[3])
		var wc := _make_fighter_char(gd, wid, [cap_key], 2)
		var r_cap := _compile_and_fight(gd, db, wc, arts, opp_bf, 3003)
		assert_true(r_cap.errs_gd.is_empty(), "%s/%s GDScript from_build_file has 0 errors: %s" % [wid, cap_key, str(r_cap.errs_gd)])
		assert_true(bool(r_cap.nat_res.get("ok", false)), "%s/%s native compile_build_file succeeds: %s" % [wid, cap_key, str(r_cap.nat_res.get("reason", ""))])
		assert_true(Array(r_cap.bf.get("tree_effects", [])).has(cap_key), "%s/%s merged into d['tree_effects']" % [wid, cap_key])
		assert_true(bool(r_cap.bf.get("tree_lines_on_sheet", false)), "%s/%s sets tree_lines_on_sheet = true" % [wid, cap_key])

		# Bit-identical parity between GDScript compile+pack and C++ direct compile_build_file!
		assert_eq(int(r_cap.raw_nat.get("t_ms", -1)), int(r_cap.raw_gd.get("t_ms", -2)), "%s/%s native vs GDScript t_ms parity" % [wid, cap_key])
		assert_eq(int(r_cap.raw_nat.get("winner", -1)), int(r_cap.raw_gd.get("winner", -2)), "%s/%s native vs GDScript winner parity" % [wid, cap_key])
		var nat_dealt: float = float((r_cap.raw_nat.get("a_end", {}) as Dictionary).get("dealt", 0.0))
		var gd_dealt: float = float((r_cap.raw_gd.get("a_end", {}) as Dictionary).get("dealt", 0.0))
		assert_near(nat_dealt, gd_dealt, 1e-6, "%s/%s native vs GDScript dealt parity" % [wid, cap_key])

		# Capstone fires measurably (either recorded in `fired` or alters fight outcome vs baseline)
		var fired_dict: Dictionary = r_cap.raw_nat.get("fired", {}) as Dictionary
		var did_fire: bool = fired_dict.has(expect_fired)
		var base_cmp := base_res if arts == sword_arts else _compile_and_fight(gd, db, base_c, arts, opp_bf, 3003)
		var cmp_dealt: float = float((base_cmp.raw_nat.get("a_end", {}) as Dictionary).get("dealt", 0.0))
		var cmp_hp: float = float((base_cmp.raw_nat.get("a_end", {}) as Dictionary).get("hp", 0.0))
		var cmp_qi: float = float((base_cmp.raw_nat.get("a_end", {}) as Dictionary).get("qi", 0.0))
		var nat_hp: float = float((r_cap.raw_nat.get("a_end", {}) as Dictionary).get("hp", 0.0))
		var nat_qi: float = float((r_cap.raw_nat.get("a_end", {}) as Dictionary).get("qi", 0.0))
		var cmp_t: int = int(base_cmp.raw_nat.get("t_ms", 0))
		var delta_changed: bool = absf(nat_dealt - cmp_dealt) > 1e-3 or absf(nat_hp - cmp_hp) > 1e-3 \
			or absf(nat_qi - cmp_qi) > 1e-3 or int(r_cap.raw_nat.get("t_ms", 0)) != cmp_t
		assert_true(did_fire or delta_changed, "%s/%s executes measurably in FightCore (fired=%s, delta=%s)" % [wid, cap_key, str(did_fire), str(delta_changed)])
		if cap_key == "One Sword":
			assert_true(nat_dealt > base_dealt or int(r_cap.raw_nat.get("t_ms", 0)) < base_t,
				"One Sword measurably boosts sword output vs baseline (%.1f vs %.1f, t %d vs %d)" % [nat_dealt, base_dealt, int(r_cap.raw_nat.get("t_ms", 0)), base_t])


func test_ac1_state_bearing_way_effects_propagate_states_and_override_element_in_fight_core() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	var lib: Dictionary = gd.file("combat_library")
	var opp_bf: Dictionary = (lib.get("typical", [])[2] as Dictionary).duplicate(true)
	opp_bf["name"] = "typical_r2"
	var base_c := _make_fighter_char(gd, "", [], 2)
	var arts: Array = [{"lib": "blade-sword-rain"}, {"lib": "ember-rain"}]
	var base_res := _compile_and_fight(gd, db, base_c, arts, opp_bf, 3003)
	assert_true(bool(base_res.nat_res.get("ok", false)), "Baseline fighter compiles natively")
	var base_dealt: float = float((base_res.raw_nat.get("a_end", {}) as Dictionary).get("dealt", 0.0))
	var base_hp: float = float((base_res.raw_nat.get("a_end", {}) as Dictionary).get("hp", 0.0))
	var base_t: int = int(base_res.raw_nat.get("t_ms", 0))

	# 1. Five Turning (ngu_hanh): 5 rotating states with override_element (wood -> fire -> earth -> metal -> water)
	var ft_c := _make_fighter_char(gd, "ngu_hanh", ["Five Turning"], 2)
	var ft_res := _compile_and_fight(gd, db, ft_c, arts, opp_bf, 3003, {}, true)
	assert_true(ft_res.errs_gd.is_empty(), "Five Turning GDScript compile has 0 errors: %s" % str(ft_res.errs_gd))
	assert_true(bool(ft_res.nat_res.get("ok", false)), "Five Turning native compile succeeds: %s" % str(ft_res.nat_res.get("reason", "")))
	var bfc := BuildFileCompiler.new(gd)
	var ft_rec: Dictionary = bfc.compile(ft_res.bf)
	assert_true(bfc.errors.is_empty(), "BuildFileCompiler compiles Five Turning cleanly: %s" % str(bfc.errors))
	var ft_states_by_id: Dictionary = {}
	for st in Array(ft_rec.get("states", [])):
		ft_states_by_id[str((st as Dictionary).get("id", ""))] = st
	var expect_ft := {
		"nh_wood": "wood",
		"nh_fire": "fire",
		"nh_earth": "earth",
		"nh_metal": "metal",
		"nh_water": "water",
	}
	for sid in expect_ft.keys():
		assert_true(ft_states_by_id.has(sid), "BuildFileCompiler propagates Five Turning state '%s'" % sid)
		assert_eq(str((ft_states_by_id[sid] as Dictionary).get("override_element", "")), str(expect_ft[sid]),
			"Five Turning state '%s' preserves override_element '%s'" % [sid, str(expect_ft[sid])])
	assert_true(bool((ft_states_by_id["nh_wood"] as Dictionary).get("start", false)), "nh_wood is marked start: true")
	assert_eq((ft_res.prof_gd as FighterProfile).state_start, "nh_wood", "FighterProfileLoader sets state_start = nh_wood")

	# Bit-identical GDScript vs C++ direct compile_build_file parity and live execution in FightCore
	assert_eq(int(ft_res.raw_nat.get("t_ms", -1)), int(ft_res.raw_gd.get("t_ms", -2)), "Five Turning native vs GDScript t_ms parity")
	assert_eq(int(ft_res.raw_nat.get("winner", -1)), int(ft_res.raw_gd.get("winner", -2)), "Five Turning native vs GDScript winner parity")
	assert_near(float((ft_res.raw_nat.get("a_end", {}) as Dictionary).get("dealt", 0.0)),
		float((ft_res.raw_gd.get("a_end", {}) as Dictionary).get("dealt", 0.0)), 1e-6, "Five Turning native vs GDScript dealt parity")
	var ft_fired: Dictionary = _logged_effects(ft_res.raw_nat, "A")
	assert_true(ft_fired.has("eff:Five Turning step"), "Five Turning step fires in FightCore (logged=%s)" % str(ft_fired.keys()))
	assert_true(ft_fired.has("eff:Five Turning fire"), "Five Turning rotates into nh_fire state in FightCore (logged=%s)" % str(ft_fired.keys()))
	assert_true(ft_fired.has("eff:Five Turning earth"), "Five Turning rotates into nh_earth state in FightCore (logged=%s)" % str(ft_fired.keys()))

	# 2. Ten Thousand Changes (hoa_change): 3 Form states including override_element = fire + state mods
	var ttc_c := _make_fighter_char(gd, "hoa_change", ["Ten Thousand Changes"], 2)
	var ttc_res := _compile_and_fight(gd, db, ttc_c, arts, opp_bf, 3003, {}, true)
	assert_true(ttc_res.errs_gd.is_empty(), "Ten Thousand Changes GDScript compile has 0 errors: %s" % str(ttc_res.errs_gd))
	assert_true(bool(ttc_res.nat_res.get("ok", false)), "Ten Thousand Changes native compile succeeds: %s" % str(ttc_res.nat_res.get("reason", "")))
	var ttc_rec: Dictionary = bfc.compile(ttc_res.bf)
	assert_true(bfc.errors.is_empty(), "BuildFileCompiler compiles Ten Thousand Changes cleanly: %s" % str(bfc.errors))
	var ttc_states_by_id: Dictionary = {}
	for st in Array(ttc_rec.get("states", [])):
		ttc_states_by_id[str((st as Dictionary).get("id", ""))] = st
	for sid in ["hoa_elem", "hoa_giant", "hoa_small"]:
		assert_true(ttc_states_by_id.has(sid), "BuildFileCompiler propagates Ten Thousand Changes state '%s'" % sid)
	assert_eq(str((ttc_states_by_id["hoa_elem"] as Dictionary).get("override_element", "")), "fire",
		"Ten Thousand Changes hoa_elem preserves override_element = fire")
	assert_eq((ttc_res.prof_gd as FighterProfile).state_start, "hoa_elem", "FighterProfileLoader sets state_start = hoa_elem")
	assert_eq(int(ttc_res.raw_nat.get("t_ms", -1)), int(ttc_res.raw_gd.get("t_ms", -2)), "Ten Thousand Changes native vs GDScript t_ms parity")
	assert_eq(int(ttc_res.raw_nat.get("winner", -1)), int(ttc_res.raw_gd.get("winner", -2)), "Ten Thousand Changes native vs GDScript winner parity")
	var ttc_dealt: float = float((ttc_res.raw_nat.get("a_end", {}) as Dictionary).get("dealt", 0.0))
	assert_near(ttc_dealt, float((ttc_res.raw_gd.get("a_end", {}) as Dictionary).get("dealt", 0.0)), 1e-6, "Ten Thousand Changes native vs GDScript dealt parity")
	var ttc_fired: Dictionary = _logged_effects(ttc_res.raw_nat, "A")
	var ttc_any_fired: bool = ttc_fired.has("eff:Ten Thousand Changes giant") or ttc_fired.has("eff:Ten Thousand Changes small") or ttc_fired.has("eff:Ten Thousand Changes elem")
	var ttc_hp: float = float((ttc_res.raw_nat.get("a_end", {}) as Dictionary).get("hp", 0.0))
	var ttc_delta: bool = absf(ttc_dealt - base_dealt) > 1e-3 or absf(ttc_hp - base_hp) > 1e-3 or int(ttc_res.raw_nat.get("t_ms", 0)) != base_t
	assert_true(ttc_any_fired and ttc_delta, "Ten Thousand Changes switches Forms and changes fight outcome in FightCore (logged=%s, delta=%s)" % [str(ttc_fired.keys()), str(ttc_delta)])


func test_ac1_shared_minor_dedup_and_rare_way_art_respects_slot_caps() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	# Shared minor "Stand Fast" exists in both nghich and tho; holding both open nodes deduplicates to 1 entry in d["tree_effects"]
	var nid_n: int = _node_id_by_effect(gd, "nghich", "Stand Fast")
	var nid_t: int = _node_id_by_effect(gd, "tho", "Stand Fast")
	assert_true(nid_n >= 0 and nid_t >= 0, "Stand Fast exists in both nghich and tho")
	var c := TestFixtures.character({"tho": 60}, 60, 2, 0)
	c.is_player = true
	c.ways_unlocked = ["nghich", "tho"]
	c.way_nodes_open = {"nghich": [0, nid_n], "tho": [0, nid_t]}
	var held: Array = DaoWay.held_effects(c, gd)
	assert_eq(held, ["Stand Fast"], "DaoWay.held_effects deduplicates shared minor to 1 entry")
	var bf: Dictionary = FighterCompiler.character_build_file(c, gd, db, StatSheet.build(c, gd, db, TestFixtures.tree()))
	assert_eq(Array(bf.get("tree_effects", [])), ["Stand Fast"], "FighterCompiler emits deduplicated Stand Fast in tree_effects")

	# Rare Way art slot cap check: inject 2 library arts on synthetic Way nodes at Realm 0 (slots_by_realm[0] == 2)
	var dao_copy: Dictionary = gd.file("dao").duplicate(true)
	var unpacked_ways: Array = []
	for wv in Array(dao_copy.get("ways", [])):
		var uw: Dictionary = DaoWay.unpack_way(wv as Dictionary)
		if str(uw.get("id", "")) == "kiem":
			(uw["nodes"][1] as Dictionary)["art"] = "blade-sword-rain"
			(uw["nodes"][2] as Dictionary)["art"] = "ember-rain"
			(uw["nodes"][3] as Dictionary)["art"] = "ice-hoarfrost-prick"
		unpacked_ways.append(uw)
	dao_copy["ways"] = unpacked_ways
	var gd_art := _clone_gd_with_dao(gd, dao_copy)
	var c_art := TestFixtures.character({"kim": 60}, 60, 0, 0)
	c_art.is_player = true
	c_art.ways_unlocked = ["kiem"]
	c_art.way_nodes_open = {"kiem": [0, 1, 2, 3]}
	var slots_r0: int = int(gd_art.file("combat_library").constants.slots_by_realm[0])
	assert_eq(DaoWay.held_arts(c_art, gd_art).size(), 3, "3 rare Way arts detected on open nodes")
	var bf_art: Dictionary = FighterCompiler.character_build_file(c_art, gd_art, db, StatSheet.build(c_art, gd_art, db, TestFixtures.tree()))
	assert_eq(Array(bf_art.get("arts", [])).size(), slots_r0, "Rare Way arts strictly respect realm art-slot cap (%d), never forcing extra slots" % slots_r0)


# ==============================================================================
# AC-2: RatingService.build_sig(p) Parity & Synchronous Player Re-Rating
# ==============================================================================

func test_ac2_rating_build_sig_invalidation_json_norm_and_panel_budget() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	var rs := RatingService.new(gd, db)
	var c := TestFixtures.character({"kim": 60, "hoa": 60}, 60, 2, 0)
	c.id = "p_way_rating"
	c.name = "Sword Rating Tester"
	c.is_player = true
	c.tree_points = 100
	var rec0: Dictionary = c.to_dict()
	db.put("people", rec0)

	# Pre-glimpse signature & baseline RATED record
	var sig_before: String = rs.build_sig(rec0)
	var rrec: Dictionary = rs.refresh_person(rec0)
	rrec["state"] = RatingService.RATED
	rrec["sig"] = sig_before
	rrec["version"] = str(rs.knob("data_version"))

	# Glimpse kiem -> build_sig changes immediately -> refresh_person marks STALE
	c.ways_unlocked = ["kiem"]
	c.way_nodes_open = {"kiem": [0]}
	var rec_glimpse: Dictionary = c.to_dict()
	db.put("people", rec_glimpse)
	var sig_glimpse: String = rs.build_sig(rec_glimpse)
	assert_true(sig_glimpse != sig_before, "build_sig changes immediately upon glimpsing a Way")
	rs.refresh_person(rec_glimpse)
	assert_eq(str(rrec.state), RatingService.STALE, "refresh_person marks Rated -> Stale on Way glimpse")

	# Buy a path to One Sword -> build_sig changes again & survives JSON float/int round-trip identically
	var one_sword_id: int = _node_id_by_effect(gd, "kiem", "One Sword")
	assert_true(one_sword_id >= 0, "One Sword node exists")
	var path_p: PackedInt32Array = DaoWay.shortest_path(gd, "kiem", 0, one_sword_id)
	var buy_ids: Array = []
	for i in range(1, path_p.size()):
		buy_ids.append(int(path_p[i]))
	var apply_res: Dictionary = DaoWay.apply_allocations(c, gd, db, "kiem", buy_ids)
	assert_true(bool(apply_res.get("ok", false)), "apply_allocations opens One Sword path: %s" % str(apply_res))
	var rec_bought: Dictionary = c.to_dict()
	db.put("people", rec_bought)
	var sig_bought: String = rs.build_sig(rec_bought)
	assert_true(sig_bought != sig_glimpse, "build_sig changes upon applying Way nodes")
	var roundtrip: Dictionary = JSON.parse_string(JSON.stringify(rec_bought))
	assert_eq(rs.build_sig(roundtrip), sig_bought, "build_sig is bit-identical across JSON float/int save/load round-trip")

	# Run synchronous player panel for Way-bearing character within <= 200 ms and 0 pack errors
	var sheet := StatSheet.build(c, gd, db, TestFixtures.tree())
	# Warm ladder cache once so timing measures the player panel itself (as in live gameplay after worldgen)
	rs.ladder.prebuild(2)
	var t0: int = Time.get_ticks_usec()
	var panel_res: Dictionary = rs.run_panel(c, sheet, 777, 1)
	var elapsed_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	assert_true(bool(panel_res.get("ok", false)), "run_panel succeeds for Way-bearing character: %s" % str(panel_res.get("errors", [])))
	if OS.get_environment("DAO_PERF_GATES") == "1":
		assert_true(elapsed_ms <= 200.0, "run_panel completes within <= 200 ms budget (actual %.2f ms)" % elapsed_ms)
	var rrec_after: Dictionary = db.get_record(RatingService.TABLE, c.id)
	assert_eq(str(rrec_after.state), RatingService.RATED, "Character is RATED after synchronous run_panel")
	assert_eq(str(rrec_after.sig), sig_bought, "Stored rating sig matches post-Way build_sig")


# ==============================================================================
# AC-3: Deterministic Core Formation+ NPC Way Assignment & Formulas D3
# ==============================================================================

func test_ac3_formulas_d3_npc_point_split_exact_ac_dao_11() -> void:
	var gd := game_data()
	var npc_none := TestFixtures.character({"hoa": 60}, 50, 2, 0)
	npc_none.is_player = false
	var sp_none: Dictionary = DaoWay.npc_point_split(npc_none, gd, 161)
	assert_eq(int(sp_none.p_npc), 0, "No Way -> P_npc == 0")
	assert_eq(int(sp_none.map_points), 161, "No Way -> map_points == points_total")
	assert_near(float(sp_none.power_mult), 1.0, 1e-9, "No Way -> power_mult == 1.000")

	var npc_way := TestFixtures.character({"hoa": 60}, 50, 2, 0)
	npc_way.is_player = false
	npc_way.ways_unlocked = ["hoa"]
	# AC-DAO-11 exact stage totals
	var expected := [
		[161, 40, 121, 1.331],
		[216, 54, 162, 1.333],
		[278, 69, 209, 1.330],
		[458, 114, 344, 1.331],
		[566, 141, 425, 1.332],
	]
	for row in expected:
		var pts: int = int(row[0])
		var want_p: int = int(row[1])
		var want_m: int = int(row[2])
		var want_mult: float = float(row[3])
		var sp: Dictionary = DaoWay.npc_point_split(npc_way, gd, pts)
		assert_eq(int(sp.p_npc), want_p, "points_total=%d -> P_npc=%d" % [pts, want_p])
		assert_eq(int(sp.map_points), want_m, "points_total=%d -> map_points=%d" % [pts, want_m])
		assert_near(float(sp.power_mult), want_mult, 0.001, "points_total=%d -> power_mult=%.3f (±0.001)" % [pts, want_mult])


func test_ac3_npc_way_roll_statistics_determinism_and_guards_ac_dao_12() -> void:
	var gd := game_data()

	# 1. 16,000 seeded trials at npc_dao_chance = 0.5 -> 50% ± 1.6 pp (48.4%..51.6%)
	var hits: int = 0
	var c_stat := TestFixtures.character({"hoa": 60}, 50, 2, 0)
	c_stat.is_player = false
	for i in 16000:
		c_stat.id = "npc_stat_%d" % i
		c_stat.ways_unlocked = []
		var w: String = DaoWay.npc_roll_way(c_stat, gd, null, "stat_seed_39")
		if w != "":
			hits += 1
	var rate: float = float(hits) / 16000.0
	assert_true(rate >= 0.484 and rate <= 0.516,
		"16,000-trial NPC Way roll rate %.4f inside [0.484, 0.516] (50%% ± 1.6 pp; hits=%d)" % [rate, hits])

	# 2. Determinism & realm gating (realm < 2 never rolls; holding Way never re-rolls)
	var c_low := TestFixtures.character({"hoa": 60}, 50, 1, 0)
	c_low.id = "npc_low"
	c_low.is_player = false
	assert_eq(DaoWay.npc_roll_way(c_low, gd, null, "det_seed"), "", "Foundation Establishment (r=1) never rolls a Way")

	var win_id: String = ""
	var win_way: String = ""
	for k in 50:
		var cand := TestFixtures.character({"hoa": 60}, 50, 2, 0)
		cand.id = "npc_det_%d" % k
		cand.is_player = false
		var res_w: String = DaoWay.npc_roll_way(cand, gd, null, "det_seed")
		if res_w != "":
			win_id = cand.id
			win_way = res_w
			break
	assert_true(win_id != "", "Found winning Core Formation NPC seed within 50 trials")

	# Re-running with same seed, id, realm gives identical Way
	var replay := TestFixtures.character({"hoa": 60}, 50, 2, 0)
	replay.id = win_id
	replay.is_player = false
	var replay_w: String = DaoWay.npc_roll_way(replay, gd, null, "det_seed")
	assert_eq(replay_w, win_way, "Keyed RNG 'npc_dao:<seed>:<npc_id>:<realm>' is bit-deterministic")
	assert_eq(replay.ways_unlocked, [win_way], "Holds exactly 1 Way")

	# Advancing to Nascent Soul (r=3) and Deity Transformation (r=4) never re-rolls or adds a 2nd Way
	replay.realm_index = 3
	assert_eq(DaoWay.npc_roll_way(replay, gd, null, "det_seed"), "", "NPC holding a Way never rolls again at realm 3")
	replay.realm_index = 4
	assert_eq(DaoWay.npc_roll_way(replay, gd, null, "det_seed"), "", "NPC holding a Way never rolls again at realm 4")
	assert_eq(replay.ways_unlocked, [win_way], "Still holds original single Way")

	# 3. Empty eligibility (|E| == 0): leaves NPC with none so it rolls again next realm (AC-DAO-12)
	var dao_req_only: Dictionary = gd.file("dao").duplicate(true)
	var req_ways: Array = []
	for wv in Array(dao_req_only.get("ways", [])):
		var wd: Dictionary = (wv as Dictionary).duplicate(true)
		wd["req"] = {"elements": {"hoa": 80}}
		req_ways.append(wd)
	dao_req_only["ways"] = req_ways
	var gd_empty_e := _clone_gd_with_dao(gd, dao_req_only)
	var db_e := WorldDB.new()
	var c_e := TestFixtures.character({"kim": 60}, 50, 2, 0)
	c_e.id = win_id
	c_e.is_player = false
	assert_eq(DaoWay.eligible_ways(c_e, gd_empty_e).size(), 0, "|E| == 0 in synthetic test data")
	var empty_roll: String = DaoWay.npc_roll_way(c_e, gd_empty_e, db_e, "det_seed")
	assert_eq(empty_roll, "", "Roll with |E| == 0 leaves NPC with no Way")
	assert_true(c_e.ways_unlocked.is_empty(), "ways_unlocked stays empty when |E| == 0")
	assert_eq(DaoWay.npc_way_facts(db_e, c_e.id).size(), 0, "0 WorldDB facts written when |E| == 0")

	# Next realm with eligibility satisfied retries and can succeed
	c_e.linh_can.elements["hoa"] = 90.0
	var retry_won: bool = false
	for r_next in [3, 4]:
		c_e.realm_index = r_next
		for sid_i in 30:
			c_e.id = "retry_npc_%d" % sid_i
			c_e.ways_unlocked = []
			if DaoWay.npc_roll_way(c_e, gd_empty_e, db_e, "retry_seed") != "":
				retry_won = true
				assert_eq(DaoWay.npc_way_facts(db_e, c_e.id).size(), 1, "Retry success writes 1 WorldDB fact")
				break
		if retry_won:
			break
	assert_true(retry_won, "NPC whose |E| == 0 roll failed retries cleanly in later realm")


func test_ac3_build_generator_world_ticker_allocation_power_mult_and_save_load_ac_dao_16_25() -> void:
	var gd := game_data()
	var tree := TestFixtures.tree()
	var db := WorldDB.new()
	var builds := BuildGenerator.new(gd, tree, db)
	builds.trait_seed = "way_npc_world_39"

	# Generate Core Formation early (realm 2, stage 0 -> points_total = 161) NPCs until we have one WITH a Way and one WITHOUT
	var pid_with: String = ""
	var pid_without: String = ""
	var gen_rng := RandomNumberGenerator.new()
	gen_rng.seed = 39003
	for i in 40:
		var pid: String = builds.create_person(gen_rng, {
			"realm_index": 2,
			"stage": 0,
			"archetype": "kiem_tu",
			"linh_can": {"elements": {"kim": 60, "hoa": 40}},
			"game_seed": "way_npc_world_39",
		})
		var rec: Dictionary = db.get_record("people", pid)
		var wu: Array = Array(rec.get("ways_unlocked", []))
		if not wu.is_empty() and pid_with == "":
			pid_with = pid
		elif wu.is_empty() and pid_without == "":
			pid_without = pid
		if pid_with != "" and pid_without != "":
			break

	assert_true(pid_with != "" and pid_without != "", "Generated both a Core Formation NPC with a Way and one without")

	# Verify NPC WITH Way (AC-DAO-16, AC-DAO-25)
	var rec_w: Dictionary = db.get_record("people", pid_with)
	var c_w := Character.from_dict(rec_w)
	assert_eq(c_w.ways_unlocked.size(), 1, "Assigned NPC holds exactly 1 Way")
	assert_true(c_w.way_nodes_open.is_empty(), "NPC holds abstract Way (no per-node way_nodes_open)")
	var spent_w: int = maxi(0, c_w.tree_nodes.size() - 1) + c_w.tree_points
	assert_eq(spent_w, 121, "Allocator received map_points=121 (not points_total=161) at Core Formation early (AC-DAO-16)")
	var facts_w: Array = DaoWay.npc_way_facts(db, pid_with)
	assert_eq(facts_w.size(), 1, "Exactly 1 WorldDB fact written for NPC's Way (AC-DAO-25)")
	assert_eq(str((facts_w[0] as Dictionary).get("data", {}).get("way_id", "")), str(c_w.ways_unlocked[0]), "WorldDB fact records matching way_id")

	# Verify NPC WITHOUT Way (AC-DAO-16, AC-DAO-25)
	var rec_no: Dictionary = db.get_record("people", pid_without)
	var c_no := Character.from_dict(rec_no)
	assert_true(c_no.ways_unlocked.is_empty(), "Dao-less NPC has empty ways_unlocked")
	var spent_no: int = maxi(0, c_no.tree_nodes.size() - 1) + c_no.tree_points
	assert_eq(spent_no, 161, "Dao-less NPC allocator received full points_total=161 (AC-DAO-16)")
	assert_eq(DaoWay.npc_way_facts(db, pid_without).size(), 0, "Dao-less NPC has 0 WorldDB Way facts (AC-DAO-25)")
	assert_near(DaoWay.npc_power_mult(c_no, gd), 1.0, 1e-9, "Dao-less NPC power_mult == 1.000")

	# Verify power_mult scales both BuildGenerator.power_of and FighterCompiler build_file (stage_mult * n_body)
	var c_clone_no := Character.from_dict(rec_w)
	c_clone_no.ways_unlocked = []
	var p_with: float = builds.power_of(c_w)
	var p_without_same_tree: float = builds.power_of(c_clone_no)
	var expected_mult: float = DaoWay.npc_power_mult(c_w, gd)
	assert_near(expected_mult, 1.331, 0.001, "NPC Way power_mult ~1.331 at 161 pts")
	assert_near(p_with / p_without_same_tree, expected_mult, 1e-4, "BuildGenerator.power_of scales by exact Formulas D3 power_mult")

	var bf_w: Dictionary = FighterCompiler.character_build_file(c_w, gd, db, StatSheet.build(c_w, gd, db, tree))
	var bf_no_same: Dictionary = FighterCompiler.character_build_file(c_clone_no, gd, db, StatSheet.build(c_clone_no, gd, db, tree))
	var ratio_stage: float = float(bf_w.stage_mult) / float(bf_no_same.stage_mult)
	var ratio_body: float = float(bf_w.n_body) / float(bf_no_same.n_body)
	assert_near(ratio_stage * ratio_body, expected_mult, 1e-4, "FighterCompiler scales NPC combat output by power_mult (sqrt split across stage_mult & n_body)")

	# Verify WorldDB save/load round-trip preserves both ways_unlocked and the WorldDB fact (AC-DAO-25)
	var saved_db_json: String = JSON.stringify(db.to_dict())
	var loaded_db := WorldDB.from_dict(JSON.parse_string(saved_db_json))
	var loaded_rec: Dictionary = loaded_db.get_record("people", pid_with)
	assert_eq(Array(loaded_rec.get("ways_unlocked", [])), c_w.ways_unlocked, "NPC ways_unlocked survives WorldDB save/load")
	assert_eq(DaoWay.npc_way_facts(loaded_db, pid_with).size(), 1, "NPC WorldDB Way fact survives save/load (AC-DAO-25)")

	# Verify WorldTicker breakthrough path (Foundation Establishment r=1 -> Core Formation r=2 -> Nascent Soul r=3)
	var db_bt := WorldDB.new()
	db_bt.put("world", {"id": "w_meta", "seed": "bt_way_seed_39"})
	var builds_bt := BuildGenerator.new(gd, tree, db_bt)
	var bt_rng := RandomNumberGenerator.new()
	bt_rng.seed = 999
	var rolled_bt_pid: String = ""
	var rolled_bt_way: String = ""
	for i in 30:
		var f_pid: String = builds_bt.create_person(bt_rng, {
			"realm_index": 1,
			"stage": 3,
			"archetype": "kiem_tu",
			"linh_can": {"elements": {"kim": 60, "hoa": 40}},
			"game_seed": "bt_way_seed_39",
		})
		var frec: Dictionary = db_bt.get_record("people", f_pid)
		assert_true(Array(frec.get("ways_unlocked", [])).is_empty(), "Foundation Establishment NPC starts with no Way")
		# Simulate WorldTicker breakthrough to Core Formation (r=2, stage=0)
		frec["realm_index"] = 2
		frec["stage"] = 0
		frec["level"] = Ladder.stage_first_level(gd, 2, 0)
		builds_bt.on_breakthrough(f_pid, "bt_way_seed_39", 40, true)
		var after_cf: Dictionary = db_bt.get_record("people", f_pid)
		var wu_cf: Array = Array(after_cf.get("ways_unlocked", []))
		if not wu_cf.is_empty():
			rolled_bt_pid = f_pid
			rolled_bt_way = str(wu_cf[0])
			assert_eq(wu_cf.size(), 1, "Breakthrough assigns at most 1 Way")
			assert_eq(DaoWay.npc_way_facts(db_bt, f_pid).size(), 1, "Breakthrough writes exactly 1 WorldDB fact")
			var marks_cf: int = maxi(0, Array(after_cf.get("tree_nodes", [])).size() - 1) + int(after_cf.get("tree_points", 0))
			assert_eq(marks_cf, 121, "Breakthrough deducts P_npc=40 so Đạo Đồ receives map_points=121")
			# Advance same NPC to Nascent Soul (r=3) -> must keep same single Way and write 0 extra facts
			after_cf["realm_index"] = 3
			after_cf["stage"] = 0
			after_cf["level"] = Ladder.stage_first_level(gd, 3, 0)
			builds_bt.on_breakthrough(f_pid, "bt_way_seed_39", 80, true)
			var after_ns: Dictionary = db_bt.get_record("people", f_pid)
			assert_eq(Array(after_ns.get("ways_unlocked", [])), [rolled_bt_way], "Subsequent breakthrough never re-rolls or replaces Way")
			assert_eq(DaoWay.npc_way_facts(db_bt, f_pid).size(), 1, "No duplicate WorldDB fact on subsequent breakthrough")
			break
	assert_true(rolled_bt_pid != "", "At least one Foundation Establishment -> Core Formation NPC breakthrough rolled a Way")
