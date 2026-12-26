extends SceneTree
## Wave 0b Lane E: Exports exact combat oracle vectors to compact JSON (<= 5 MB).
##
## Run headless against the frozen oracle worktree:
##   TTD_DISABLE_DATA_CACHE=1 godot --headless --path ../my-game-oracle \
##     --script <repo>/v2/tools/export_combat_oracle.gd \
##     -- --out <repo>/v2/tests/sim-oracle-tests/fixtures/combat_vectors.json

const DEFAULT_OUT_REL := "../tests/sim-oracle-tests/fixtures/combat_vectors.json"
const EXPECTED_DIR := "res://tests/parity/expected/"
const TOL := 1e-6
const MAX_JSON_BYTES := 5 * 1024 * 1024


func _resolve_default_out() -> String:
	var script_res: Script = get_script() as Script
	if script_res != null and script_res.resource_path != "":
		return script_res.resource_path.get_base_dir().path_join(DEFAULT_OUT_REL).simplify_path()
	return ""


func _initialize() -> void:
	var out_path := _resolve_default_out()
	var args := OS.get_cmdline_user_args()
	for i in args.size():
		if args[i] == "--out" and i + 1 < args.size():
			out_path = args[i + 1]
	if out_path == "":
		printerr("export_combat_oracle: missing --out path (unable to resolve default relative to script)")
		quit(1)
		return

	if not FightBackend.is_native_available():
		printerr("export_combat_oracle: FightCore native GDExtension is not available!")
		quit(1)
		return

	var gd := GameData.load_from("res://assets/data")
	if gd == null or gd.registry == null or not gd.registry.errors.is_empty():
		var errs := PackedStringArray() if (gd == null or gd.registry == null) else gd.registry.errors
		printerr("export_combat_oracle: GameData load failed: ", errs)
		quit(1)
		return

	var k := CombatConstants.from_game_data(gd)
	if not k.errors.is_empty():
		printerr("export_combat_oracle: CombatConstants errors: ", k.errors)
		quit(1)
		return

	var bfc := BuildFileCompiler.new(gd)
	if not bfc.errors.is_empty():
		printerr("export_combat_oracle: BuildFileCompiler errors: ", bfc.errors)
		quit(1)
		return

	var parity := _export_parity_fixtures(k)
	if parity.is_empty():
		quit(1)
		return

	var probes := _make_probe_builds()
	var dao_do := _export_dao_do_effects(gd, k, bfc, probes)
	var pairs := _export_trigger_action_pairs(gd, k, bfc, probes)
	if pairs.is_empty():
		quit(1)
		return
	var not_run := _export_not_run_skips(gd, k, bfc, probes)
	var mechanics := _export_mechanics(gd, k)

	var payload := {
		"schema_version": 1,
		"meta": {
			"generator": "v2/tools/export_combat_oracle.gd",
			"godot_version": Engine.get_version_info().get("string", ""),
			"backend": FightBackend.effective_name(),
			"data_cache_disabled": OS.get_environment("TTD_DISABLE_DATA_CACHE") == "1",
			"counts": {
				"parity_total": int(parity["total"]),
				"parity_chance_free": int(parity["chance_free_count"]),
				"parity_chancy": int(parity["chancy_count"]),
				"parity_verified_live_exact": int(parity["verified_live_exact"]),
				"dao_do_total": int(dao_do["total"]),
				"dao_do_changed": int(dao_do["changed_count"]),
				"dao_do_compile_ok": int(dao_do["compile_ok_count"]),
				"runnable_effects_total": int(pairs["runnable_total"]),
				"trigger_action_pairs_total": int(pairs["pairs_total"]),
				"trigger_action_pairs_covered": int(pairs["pairs_covered"]),
				"trigger_action_pairs_changed": int(pairs["pairs_changed_count"]),
				"trigger_action_pairs_compile_ok": int(pairs["compile_ok_count"]),
				"not_run_total": int(not_run["total"]),
				"not_run_verified_skipped": int(not_run["verified_skipped"]),
				"not_run_all_attached_identical": bool(not_run["all_attached_fight_identical"]),
			},
		},
		"probe_builds": probes,
		"parity_fixtures": parity,
		"dao_do_effects": dao_do,
		"trigger_action_pairs": pairs,
		"not_run_skips": not_run,
		"mechanics": mechanics,
	}

	var dir_path := out_path.get_base_dir()
	if dir_path != "":
		var mk_err := DirAccess.make_dir_recursive_absolute(dir_path)
		if mk_err != OK and not DirAccess.dir_exists_absolute(dir_path):
			printerr("export_combat_oracle: failed to create dir ", dir_path)
			quit(1)
			return

	# Minified JSON for compactness (<= 5 MB target).
	var json_text := _escape_json_ctrl(JSON.stringify(payload, "", true, false))
	var byte_size := json_text.to_utf8_buffer().size() + 1
	if byte_size > MAX_JSON_BYTES:
		printerr("export_combat_oracle: WARNING/ERROR json size %d exceeds %d bytes!" % [byte_size, MAX_JSON_BYTES])
		quit(1)
		return

	var f := FileAccess.open(out_path, FileAccess.WRITE)
	if f == null:
		printerr("export_combat_oracle: failed to open ", out_path, " err=", FileAccess.get_open_error())
		quit(1)
		return
	f.store_string(json_text + "\n")
	f.close()

	print(
		"export_combat_oracle: OK -> %s (%d bytes / %.2f MB)"
		% [out_path, byte_size, float(byte_size) / (1024.0 * 1024.0)]
	)
	print("  parity: total=%d chance_free=%d chancy=%d verified_live_exact=%d" % [
		parity["total"], parity["chance_free_count"], parity["chancy_count"], parity["verified_live_exact"],
	])
	print("  dao_do: total=%d compile_ok=%d causal_changed=%d (non_record=%d)" % [
		dao_do["total"], dao_do["compile_ok_count"], dao_do["changed_count"], dao_do["non_record_count"],
	])
	print("  trigger_action_pairs: runnable=%d total=%d covered=%d compile_ok=%d causal_changed=%d" % [
		pairs["runnable_total"], pairs["pairs_total"], pairs["pairs_covered"], pairs["compile_ok_count"], pairs["pairs_changed_count"],
	])
	print("  not_run_skips: total=%d verified_skipped=%d all_attached_identical=%s" % [
		not_run["total"], not_run["verified_skipped"], str(not_run["all_attached_fight_identical"]),
	])
	print("  mechanics: extra_elements=%d defeat_check=%d opening_cd=%d trib_settle=%d" % [
		(mechanics["extra_elements_mask"] as Array).size(),
		(mechanics["defeat_check_phases"] as Array).size(),
		(mechanics["opening_cd_mult"] as Array).size(),
		(mechanics["tribulation_settle_talismans"] as Array).size(),
	])
	quit(0)


static func _escape_json_ctrl(s: String) -> String:
	var out := PackedStringArray()
	var n := s.length()
	var start := 0
	for i in n:
		var cp := s.unicode_at(i)
		if cp < 0x20:
			if i > start:
				out.append(s.substr(start, i - start))
			out.append("\\u%04x" % cp)
			start = i + 1
	if start == 0:
		return s
	if start < n:
		out.append(s.substr(start, n - start))
	return "".join(out)


static func _fixture_setup(doc: Dictionary) -> Dictionary:
	var setup: Dictionary = {}
	var raw_setup: Variant = doc.get("setup", {})
	if raw_setup is Dictionary:
		setup = (raw_setup as Dictionary).duplicate()
	if doc.has("no_heal") and not setup.has("no_heal"):
		setup["no_heal"] = bool(doc["no_heal"])
	if doc.has("tags") and not setup.has("tags"):
		setup["tags"] = doc["tags"]
	if doc.has("start_health_share") and not setup.has("start_health_share"):
		setup["start_health_share"] = float(doc["start_health_share"])
	if doc.has("start_qi_share") and not setup.has("start_qi_share"):
		setup["start_qi_share"] = float(doc["start_qi_share"])
	return setup


static func _row_diff(got: Array, want: Array) -> String:
	if got.size() != want.size():
		return "len %d vs %d" % [got.size(), want.size()]
	for j in want.size():
		var w: Variant = want[j]
		var g: Variant = got[j]
		if w is String:
			if str(g) != w:
				return "field %d: %s vs %s" % [j, str(g), w]
		elif absf(float(g) - float(w)) > TOL:
			return "field %d: %.9f vs %.9f" % [j, float(g), float(w)]
	return ""


static func _compare_parity(doc: Dictionary, r: FightResult) -> String:
	var rows: Array = doc.get("rows", [])
	var n: int = mini(rows.size(), r.log_rows.size())
	for i in n:
		var d := _row_diff(r.log_rows[i].to_array(), rows[i])
		if d != "":
			return "row %d: %s" % [i, d]
	if r.log_rows.size() != rows.size():
		return "rows %d vs %d" % [r.log_rows.size(), rows.size()]
	var res: Dictionary = doc.get("result", {})
	if r.t_ms != int(res.get("t_ms", -1)):
		return "t_ms %d vs %d" % [r.t_ms, int(res.get("t_ms", -1))]
	if r.win_code() != str(res.get("win", "")):
		return "win %s vs %s" % [r.win_code(), str(res.get("win", ""))]
	for pair in [["A", r.a_end], ["B", r.b_end]]:
		var want: Dictionary = res[pair[0]]
		var e: FighterEnd = pair[1]
		for kv in [
			["hp", e.health], ["qi", e.linh_luc], ["hp_max", e.health_max],
			["qi_base", e.linh_luc_base], ["dealt", e.dealt], ["spent", e.spent],
			["fat", e.fatigue], ["healed", e.healed], ["ward_paid", e.ward_paid],
		]:
			if absf(float(kv[1]) - float(want[kv[0]])) > TOL:
				return "%s %s: %.9f vs %.9f" % [pair[0], kv[0], float(kv[1]), float(want[kv[0]])]
		if e.down != bool(want["down"]):
			return "%s down: %s vs %s" % [pair[0], str(e.down), str(want["down"])]
	return ""


static func _export_parity_fixtures(k: CombatConstants) -> Dictionary:
	var files: Array = []
	for fname in DirAccess.get_files_at(EXPECTED_DIR):
		if fname.ends_with(".json"):
			files.append(fname)
	files.sort()

	var entries: Array = []
	var cf_count := 0
	var ch_count := 0
	var verified_exact := 0

	for fname in files:
		var doc: Variant = JSON.parse_string(FileAccess.get_file_as_string(EXPECTED_DIR + fname))
		if not (doc is Dictionary):
			printerr("export_combat_oracle: failed to parse ", fname)
			return {}
		var d: Dictionary = doc as Dictionary
		var cf := bool(d.get("chance_free", false))
		var setup := _fixture_setup(d)
		var entry := {
			"name": str(d.get("fixture", fname.trim_suffix(".json"))),
			"slice": d.get("slice", 0),
			"chance_free": cf,
			"a": d.get("a", {}),
			"b": d.get("b", {}),
		}
		if not setup.is_empty():
			entry["setup"] = setup
		if cf:
			cf_count += 1
			var seed_val := int(d.get("seed", 0))
			var loader := FighterProfileLoader.new(k)
			var pa := loader.from_sim_build(d["a"], fname + ".a")
			var pb := loader.from_sim_build(d["b"], fname + ".b")
			if not loader.errors.is_empty():
				printerr("export_combat_oracle: parity load error in ", fname, ": ", loader.errors)
				return {}
			var r: FightResult = FightBackend.run(pa, pb, k, seed_val, Fight.Order.FIXED, setup, true)
			if r == null:
				printerr("export_combat_oracle: parity FightBackend.run null for ", fname)
				return {}
			var diff := _compare_parity(d, r)
			if diff != "":
				printerr("export_combat_oracle: PARITY MISMATCH in ", fname, ": ", diff)
				return {}
			verified_exact += 1
			entry["seed"] = seed_val
			entry["order"] = "fixed"
			entry["expected_result"] = _summarize_result_full(r)
			entry["expected_rows"] = d.get("rows", [])
		else:
			ch_count += 1
			entry["seeds"] = d.get("seeds", 0)
			entry["ref_seeds"] = d.get("ref_seeds", 0)
			entry["expected_stats"] = d.get("stats", {})
		entries.append(entry)

	return {
		"total": files.size(),
		"chance_free_count": cf_count,
		"chancy_count": ch_count,
		"verified_live_exact": verified_exact,
		"fixtures": entries,
	}


static func _summarize_result_full(r: FightResult) -> Dictionary:
	return {
		"t_ms": r.t_ms,
		"win": r.win_code(),
		"winner": r.winner,
		"ending": r.ending,
		"timed_out": r.timed_out,
		"fled_side": r.fled_side,
		"deciding_layer": r.deciding_layer,
		"A": {
			"hp": r.a_end.health,
			"hp_max": r.a_end.health_max,
			"qi": r.a_end.linh_luc,
			"qi_base": r.a_end.linh_luc_base,
			"dealt": r.a_end.dealt,
			"spent": r.a_end.spent,
			"fat": r.a_end.fatigue,
			"healed": r.a_end.healed,
			"ward_paid": r.a_end.ward_paid,
			"fired": Array(r.a_end.fired),
			"down": r.a_end.down,
			"crossed": r.a_end.crossed,
		},
		"B": {
			"hp": r.b_end.health,
			"hp_max": r.b_end.health_max,
			"qi": r.b_end.linh_luc,
			"qi_base": r.b_end.linh_luc_base,
			"dealt": r.b_end.dealt,
			"spent": r.b_end.spent,
			"fat": r.b_end.fatigue,
			"healed": r.b_end.healed,
			"ward_paid": r.b_end.ward_paid,
			"fired": Array(r.b_end.fired),
			"down": r.b_end.down,
			"crossed": r.b_end.crossed,
		},
	}


static func _compact_summary(r: FightResult) -> Dictionary:
	return {
		"t_ms": r.t_ms,
		"win": r.win_code(),
		"winner": r.winner,
		"ending": r.ending,
		"a_hp": r.a_end.health,
		"b_hp": r.b_end.health,
		"a_dealt": r.a_end.dealt,
		"b_dealt": r.b_end.dealt,
		"a_spent": r.a_end.spent,
		"a_healed": r.a_end.healed,
		"a_ward_paid": r.a_end.ward_paid,
		"a_down": r.a_end.down,
		"b_down": r.b_end.down,
		"rows": r.log_rows.size(),
	}


static func _causal_delta(ctrl: Dictionary, eff: Dictionary) -> Dictionary:
	var dt: int = int(eff["t_ms"]) - int(ctrl["t_ms"])
	var d_a_hp: float = float(eff["a_hp"]) - float(ctrl["a_hp"])
	var d_b_hp: float = float(eff["b_hp"]) - float(ctrl["b_hp"])
	var d_a_dealt: float = float(eff["a_dealt"]) - float(ctrl["a_dealt"])
	var d_b_dealt: float = float(eff["b_dealt"]) - float(ctrl["b_dealt"])
	var d_a_spent: float = float(eff["a_spent"]) - float(ctrl["a_spent"])
	var d_a_healed: float = float(eff["a_healed"]) - float(ctrl["a_healed"])
	var d_a_ward: float = float(eff["a_ward_paid"]) - float(ctrl["a_ward_paid"])
	var win_ch: bool = str(eff["win"]) != str(ctrl["win"])
	var d_rows: int = int(eff["rows"]) - int(ctrl["rows"])
	var changed: bool = (
		dt != 0 or win_ch or d_rows != 0
		or absf(d_a_hp) > 1e-6 or absf(d_b_hp) > 1e-6
		or absf(d_a_dealt) > 1e-6 or absf(d_b_dealt) > 1e-6
		or absf(d_a_spent) > 1e-6 or absf(d_a_healed) > 1e-6
		or absf(d_a_ward) > 1e-6
	)
	return {
		"changed": changed,
		"dt_ms": dt,
		"d_a_hp": d_a_hp,
		"d_b_hp": d_b_hp,
		"d_a_dealt": d_a_dealt,
		"d_b_dealt": d_b_dealt,
		"d_a_spent": d_a_spent,
		"d_a_healed": d_a_healed,
		"d_a_ward_paid": d_a_ward,
		"d_rows": d_rows,
		"win_changed": win_ch,
	}


static func _make_probe_builds() -> Dictionary:
	var rich_a := {
		"name": "probe_a",
		"realm": 2,
		"layers": [20.0, 20.0, 15.0, 10.0, 5.0],
		"n_body": 1.35,
		"n_qi": 1.35,
		"ward": {"model": "drain", "payload": 450.0, "drain_base": 0.85, "ws_base": 450.0, "we": 0.9, "layers": [10.0, 10.0, 10.0, 10.0], "block": 18.0},
		"body": {"block": 10.0, "resistance": 0.0, "shield": 120.0, "layers": [10.0, 10.0, 10.0, 10.0]},
		"purity": {"fire": 0.35, "water": 0.30, "wood": 0.30, "metal": 0.25, "earth": 0.25, "ice": 0.20, "thunder": 0.25, "wind": 0.20, "light": 0.20, "dark": 0.20},
		"divine_sense": 2.0,
		"modifiers": [
			{"key": "crit_chance_pct", "value": 30.0},
			{"key": "evade_pct", "value": 10.0},
			{"key": "accuracy_pct", "value": 15.0},
			{"key": "health_regen_pct", "value": 0.5},
			{"key": "qi_regen_pct", "value": 4.0},
			{"key": "soul_resist_pct", "value": 15.0},
			{"key": "healing_pct", "value": 10.0},
		],
		"arts": [
			{"id": "p_fire_sword", "c_art": 1.6, "cost_share": 0.05, "cooldown": 2.0, "element": "fire", "kind": "elem", "tags": ["hit", "sword", "fire", "hoa", "burn"], "buff": [2, 8.0], "debuff": [2, 6.0], "statuses": [{"id": "ghost_fire", "stacks": 2, "dur": 6.0}]},
			{"id": "p_water_heal", "c_art": 0.9, "cost_share": 0.06, "cooldown": 3.5, "element": "water", "kind": "elem", "tags": ["hit", "water", "thuy", "heal", "cleanse"], "c_heal": 0.6, "cleanse": 1, "buff": [2, 8.0], "debuff": [1, 5.0]},
			{"id": "p_wood_poison", "c_art": 1.2, "cost_share": 0.05, "cooldown": 2.8, "element": "wood", "kind": "elem", "tags": ["hit", "wood", "moc", "poison", "over_time"], "buff": [2, 10.0], "statuses": [{"id": "corpse_rot", "stacks": 2, "dur": 6.0}]},
			{"id": "p_phys_soul", "c_art": 1.4, "cost_share": 0.05, "cooldown": 3.2, "element": "metal", "kind": "phys", "soul_part": 0.2, "tags": ["hit", "sword", "metal", "kim", "pierce", "bleed"], "statuses": [{"id": "sundered", "stacks": 1, "dur": 6.0}]},
			{"id": "p_thunder_light", "c_art": 1.3, "cost_share": 0.06, "cooldown": 4.0, "element": "thunder", "kind": "elem", "tags": ["hit", "thunder", "loi", "light", "quang", "dark", "am", "curse"], "statuses": [{"id": "withering", "stacks": 1, "dur": 6.0}], "convert": {"to": "light", "share": 0.25}},
		],
		"companions": [{"c": 0.4, "dtype": "phys", "cd": 2.5, "comp_id": "probe_beast"}],
		"tree_effects": [],
		"counts": {"empty_art_slots": 0, "empty_extra_slots": 0, "root_elements": 5, "art_elements": 5, "carried_sword": 1},
	}
	var rich_b := {
		"name": "probe_b",
		"realm": 2,
		"layers": [18.0, 18.0, 12.0, 8.0, 4.0],
		"n_body": 1.45,
		"n_qi": 1.40,
		"ward": {"model": "drain", "payload": 460.0, "drain_base": 0.85, "ws_base": 460.0, "we": 0.9, "layers": [10.0, 10.0, 10.0, 10.0], "block": 16.0},
		"body": {"block": 10.0, "resistance": 0.0, "shield": 100.0, "layers": [10.0, 10.0, 10.0, 10.0]},
		"purity": {"fire": 0.25, "water": 0.25, "earth": 0.25},
		"divine_sense": 1.5,
		"modifiers": [
			{"key": "crit_chance_pct", "value": 20.0},
			{"key": "evade_pct", "value": 15.0},
			{"key": "accuracy_pct", "value": 10.0},
			{"key": "qi_regen_pct", "value": 3.0},
		],
		"arts": [
			{"id": "f_strike", "c_art": 1.5, "cost_share": 0.05, "cooldown": 2.2, "element": "fire", "kind": "elem", "tags": ["hit", "fire", "hoa", "burn"], "debuff": [1, 5.0], "statuses": [{"id": "ghost_fire", "stacks": 1, "dur": 5.0}]},
			{"id": "f_curse", "c_art": 1.1, "cost_share": 0.05, "cooldown": 3.0, "element": "dark", "kind": "elem", "tags": ["hit", "curse", "dark", "am"], "statuses": [{"id": "exposed", "stacks": 1, "dur": 6.0}, {"id": "heavy_breath", "stacks": 1, "dur": 6.0}]},
			{"id": "f_phys", "c_art": 1.7, "cost_share": 0.06, "cooldown": 2.7, "element": "metal", "kind": "phys", "soul_part": 0.15, "tags": ["hit", "sword", "metal", "bleed"], "statuses": [{"id": "bleed", "stacks": 1, "dur": 5.0}]},
		],
		"tree_effects": [],
	}
	var spare_a := rich_a.duplicate(true)
	spare_a["name"] = "probe_a_spare"
	spare_a["arts"] = [rich_a["arts"][0], rich_a["arts"][3]]
	spare_a["counts"] = {"empty_art_slots": 3, "empty_extra_slots": 2, "root_elements": 3, "art_elements": 2, "carried_sword": 1}
	return {"rich_a": rich_a, "rich_b": rich_b, "spare_a": spare_a}


static func _strip_vn_paren(s: String) -> String:
	var idx := s.rfind(" (")
	if idx > 0 and s.ends_with(")"):
		return s.substr(0, idx)
	return s


static func _run_compiled_build(
	build_dict: Dictionary, foe_profile: FighterProfile, k: CombatConstants, bfc: BuildFileCompiler, fight_seed: int
) -> Dictionary:
	var rec := bfc.compile(build_dict)
	if not bfc.errors.is_empty():
		return {"ok": false, "errors": Array(bfc.errors), "unmodelled": Array(bfc.unmodelled)}
	var loader := FighterProfileLoader.new(k)
	var prof := loader.from_sim_build(rec, str(build_dict.get("name", "probe")))
	if not loader.errors.is_empty():
		return {"ok": false, "errors": Array(loader.errors), "unmodelled": Array(bfc.unmodelled)}
	var res := FightBackend.run(prof, foe_profile, k, fight_seed, Fight.Order.FIXED, {}, true)
	if res == null:
		return {"ok": false, "errors": ["FightBackend.run returned null"], "unmodelled": Array(bfc.unmodelled)}
	return {
		"ok": true,
		"errors": [],
		"unmodelled": Array(bfc.unmodelled),
		"summary": _compact_summary(res),
		"profile": prof,
		"result": res,
	}


static func _export_dao_do_effects(
	gd: GameData, k: CombatConstants, bfc: BuildFileCompiler, probes: Dictionary
) -> Dictionary:
	var dd_map: Dictionary = gd.file("dao_do_map")
	var ce: Dictionary = gd.file("combat_effects").get("effects", {})
	var nodes: Array = []
	for n in dd_map.get("nodes", []):
		if n is Dictionary and str((n as Dictionary).get("effect", "")) != "":
			nodes.append(n)
	nodes.sort_custom(func(a, b): return int(a["id"]) < int(b["id"]))

	var foe_rec := bfc.compile(probes["rich_b"])
	if not bfc.errors.is_empty():
		printerr("export_combat_oracle: rich_b compile errors: ", bfc.errors)
	var foe_loader := FighterProfileLoader.new(k)
	var foe_prof := foe_loader.from_sim_build(foe_rec, "probe_b")
	if not foe_loader.errors.is_empty():
		printerr("export_combat_oracle: rich_b loader errors: ", foe_loader.errors)
	var ctrl_rich := _run_compiled_build(probes["rich_a"], foe_prof, k, bfc, 42)
	if not bool(ctrl_rich["ok"]):
		printerr("export_combat_oracle: ctrl_rich errors: ", ctrl_rich["errors"])
	var ctrl_spare := _run_compiled_build(probes["spare_a"], foe_prof, k, bfc, 42)
	if not bool(ctrl_spare["ok"]):
		printerr("export_combat_oracle: ctrl_spare errors: ", ctrl_spare["errors"])

	var entries: Array = []
	var changed_count := 0
	var compile_ok_count := 0
	var non_record_count := 0

	for n in nodes:
		var node_id := int(n["id"])
		var eff_label := str(n["effect"])
		var eff_key := _strip_vn_paren(eff_label)
		var def: Dictionary = ce.get(eff_key, {}) if ce.has(eff_key) else {}
		var recs: Array = def.get("records", []) if def.get("records") is Array else []
		var has_recs := not recs.is_empty()
		var use_spare := eff_key in ["Bare Rack", "Open Sky", "One Sword Only"]
		var base_key := "spare_a" if use_spare else "rich_a"
		var ctrl_run: Dictionary = ctrl_spare if use_spare else ctrl_rich

		if not has_recs:
			non_record_count += 1
			var sheet_info := {}
			if eff_key == "Hundred Refinements":
				var c := Character.new()
				c.id = "dd_hr"
				c.linh_can = LinhCan.new()
				var s_off := StatSheet.build(c, gd, null, null)
				s_off.add_mod("art", "artifact_power_pct", 100.0, StatSheet.KIND_ITEM)
				var s_on := StatSheet.build(c, gd, null, null)
				s_on.add_mod("art", "artifact_power_pct", 100.0, StatSheet.KIND_ITEM)
				s_on.add_mod("dd", "attack_pct", 100.0 * 0.5, StatSheet.KIND_TREE)
				s_on.add_mod("dd", "art_speed_pct", -20.0, StatSheet.KIND_TREE)
				sheet_info = {
					"kind": "sheet_from",
					"sheet_from": def.get("sheet_from", []),
					"lines": def.get("lines", []),
					"control_attack_pct": s_off.total("attack_pct"),
					"with_effect_attack_pct": s_on.total("attack_pct"),
					"with_effect_art_speed_pct": s_on.total("art_speed_pct"),
				}
				changed_count += 1
				compile_ok_count += 1
			elif eff_key == "Sun That Never Sets":
				var c2 := Character.new()
				c2.id = "dd_sn"
				c2.linh_can = LinhCan.new()
				var s_off2 := StatSheet.build(c2, gd, null, null)
				s_off2.add_mod("cloak", "stealth", 80.0, StatSheet.KIND_ITEM)
				var s_on2 := StatSheet.build(c2, gd, null, null)
				s_on2.add_mod("cloak", "stealth", 80.0, StatSheet.KIND_ITEM)
				s_on2._held_effects.append(DaoDoTree.EFFECT_SUN_NEVER_SETS)
				s_on2.add_mod("dd", "tam_ma_resist_pct", -30.0, StatSheet.KIND_TREE)
				sheet_info = {
					"kind": "held_host_effect",
					"host": str(def.get("host", "")),
					"lines": def.get("lines", []),
					"control_stealth": s_off2.total("stealth"),
					"with_effect_stealth": s_on2.total("stealth"),
					"with_effect_tam_ma_resist_pct": s_on2.total("tam_ma_resist_pct"),
				}
				changed_count += 1
				compile_ok_count += 1
			else:
				sheet_info = {"kind": "non_combat_host", "host": str(def.get("host", "")), "note": "herb_field host; zero fight delta"}
				compile_ok_count += 1
			entries.append({
				"node_id": node_id,
				"effect_key": eff_key,
				"effect_label": eff_label,
				"has_records": false,
				"compile_ok": true,
				"non_combat": sheet_info,
			})
			continue

		var b_on: Dictionary = (probes[base_key] as Dictionary).duplicate(true)
		b_on["tree_effects"] = [eff_key]
		var on_run := _run_compiled_build(b_on, foe_prof, k, bfc, 42)
		var ok := bool(on_run["ok"])
		if ok:
			compile_ok_count += 1
		var row := {
			"node_id": node_id,
			"effect_key": eff_key,
			"effect_label": eff_label,
			"probe": base_key,
			"has_records": true,
			"record_count": recs.size(),
			"compile_ok": ok,
		}
		if ok:
			var delta := _causal_delta(ctrl_run["summary"], on_run["summary"])
			if bool(delta["changed"]):
				changed_count += 1
			row["control"] = ctrl_run["summary"]
			row["with_effect"] = on_run["summary"]
			row["causal_delta"] = delta
		else:
			row["compile_errors"] = on_run["errors"]
		entries.append(row)

	return {
		"total": nodes.size(),
		"non_record_count": non_record_count,
		"compile_ok_count": compile_ok_count,
		"changed_count": changed_count,
		"effects": entries,
	}


static func _export_trigger_action_pairs(
	gd: GameData, k: CombatConstants, bfc: BuildFileCompiler, probes: Dictionary
) -> Dictionary:
	var ce: Dictionary = gd.file("combat_effects").get("effects", {})
	var keys: Array = ce.keys()
	keys.sort()

	var runnable_total := 0
	var pair_counts: Dictionary = {}
	var pair_best: Dictionary = {}
	var pair_score: Dictionary = {}

	for ek in keys:
		var def: Dictionary = ce[ek] as Dictionary
		if def.get("not_run"):
			continue
		runnable_total += 1
		var recs: Array = def.get("records", []) if def.get("records") is Array else []
		for rec in recs:
			if not (rec is Dictionary):
				continue
			var on_ev := str((rec as Dictionary).get("on", ""))
			var acts: Array = (rec as Dictionary).get("do", []) if (rec as Dictionary).get("do") is Array else []
			for act in acts:
				if not (act is Dictionary) or (act as Dictionary).is_empty():
					continue
				var verb := str((act as Dictionary).keys()[0])
				var pkey := "%s|%s" % [on_ev, verb]
				pair_counts[pkey] = int(pair_counts.get(pkey, 0)) + 1
				var cond_cnt: int = ((rec as Dictionary).get("if", []) as Array).size() if (rec as Dictionary).get("if") is Array else 0
				var score: int = recs.size() * 100 + cond_cnt * 10 + (50 if def.has("approx") else 0) + (50 if def.has("count") else 0)
				if not pair_best.has(pkey) or score < int(pair_score[pkey]):
					pair_best[pkey] = str(ek)
					pair_score[pkey] = score

	var pair_keys: Array = pair_best.keys()
	pair_keys.sort()

	var foe_rec := bfc.compile(probes["rich_b"])
	var foe_loader := FighterProfileLoader.new(k)
	var foe_prof := foe_loader.from_sim_build(foe_rec, "probe_b")
	var ctrl_run := _run_compiled_build(probes["rich_a"], foe_prof, k, bfc, 77)
	if not bool(ctrl_run["ok"]):
		printerr("export_combat_oracle: pair ctrl_run errors: ", ctrl_run["errors"])
		return {}

	var entries: Array = []
	var compile_ok_count := 0
	var changed_count := 0

	for pkey in pair_keys:
		var parts := str(pkey).split("|")
		var on_ev := parts[0]
		var verb := parts[1]
		var eid := str(pair_best[pkey])
		var b_on: Dictionary = (probes["rich_a"] as Dictionary).duplicate(true)
		b_on["tree_effects"] = [eid]
		var on_run := _run_compiled_build(b_on, foe_prof, k, bfc, 77)
		var ok := bool(on_run["ok"])
		if ok:
			compile_ok_count += 1
		var row := {
			"pair": pkey,
			"on": on_ev,
			"verb": verb,
			"example_effect_id": eid,
			"entries_with_pair": int(pair_counts[pkey]),
			"compile_ok": ok,
		}
		if ok:
			var delta := _causal_delta(ctrl_run["summary"], on_run["summary"])
			if bool(delta["changed"]):
				changed_count += 1
			row["with_effect"] = on_run["summary"]
			row["causal_delta"] = delta
		else:
			row["compile_errors"] = on_run["errors"]
		entries.append(row)

	return {
		"runnable_total": runnable_total,
		"pairs_total": pair_keys.size(),
		"pairs_covered": entries.size(),
		"compile_ok_count": compile_ok_count,
		"pairs_changed_count": changed_count,
		"control_probe": "rich_a",
		"control_seed": 77,
		"control_summary": ctrl_run["summary"],
		"pairs": entries,
	}


static func _export_not_run_skips(
	gd: GameData, k: CombatConstants, bfc: BuildFileCompiler, probes: Dictionary
) -> Dictionary:
	var ce: Dictionary = gd.file("combat_effects").get("effects", {})
	var keys: Array = ce.keys()
	keys.sort()

	var base_rec := bfc.compile(probes["rich_a"])
	var base_eff_n: int = (base_rec.get("effects", []) as Array).size()
	var base_cnt_n: int = (base_rec.get("counters", []) as Array).size()
	var base_st_n: int = (base_rec.get("states", []) as Array).size()

	var nr_keys: Array = []
	var entries: Array = []
	var verified := 0
	for ek in keys:
		var def: Dictionary = ce[ek] as Dictionary
		if not def.get("not_run"):
			continue
		nr_keys.append(str(ek))
		var b_single: Dictionary = (probes["rich_a"] as Dictionary).duplicate(true)
		b_single["tree_effects"] = [str(ek)]
		var rec := bfc.compile(b_single)
		var recs_empty: bool = (def.get("records", []) as Array).is_empty() if def.get("records") is Array else true
		var sf_empty: bool = not def.has("sheet_from")
		var lines_empty: bool = not def.has("lines")
		var has_unmod := false
		for um in bfc.unmodelled:
			if str(um).contains(str(ek)) and str(um).contains("not run"):
				has_unmod = true
				break
		var skipped_ok: bool = (
			bfc.errors.is_empty()
			and (rec.get("effects", []) as Array).size() == base_eff_n
			and (rec.get("counters", []) as Array).size() == base_cnt_n
			and (rec.get("states", []) as Array).size() == base_st_n
			and recs_empty and sf_empty and lines_empty and has_unmod
		)
		if skipped_ok:
			verified += 1
		entries.append({
			"id": str(ek),
			"host": str(def.get("host", "")),
			"skipped_ok": skipped_ok,
		})

	# Combined fight check: attaching all 633 not_run effects produces 100% identical fight vs control
	var foe_rec := bfc.compile(probes["rich_b"])
	var foe_loader := FighterProfileLoader.new(k)
	var foe_prof := foe_loader.from_sim_build(foe_rec, "probe_b")
	var ctrl := _run_compiled_build(probes["rich_a"], foe_prof, k, bfc, 42)
	var b_all: Dictionary = (probes["rich_a"] as Dictionary).duplicate(true)
	b_all["tree_effects"] = nr_keys
	var with_all := _run_compiled_build(b_all, foe_prof, k, bfc, 42)

	var identical := false
	if bool(ctrl["ok"]) and bool(with_all["ok"]):
		var delta := _causal_delta(ctrl["summary"], with_all["summary"])
		var r1: FightResult = ctrl["result"]
		var r2: FightResult = with_all["result"]
		identical = not bool(delta["changed"]) and r1.log_rows.size() == r2.log_rows.size()
		if identical:
			for i in r1.log_rows.size():
				if _row_diff(r1.log_rows[i].to_array(), r2.log_rows[i].to_array()) != "":
					identical = false
					break

	return {
		"total": nr_keys.size(),
		"verified_skipped": verified,
		"all_attached_fight_identical": identical,
		"entries": entries,
	}


static func _minimal_build(name: String, arts: Array, effects: Array = [], extra: Dictionary = {}) -> Dictionary:
	var b := {
		"name": name,
		"realm": 1,
		"M": 3.0,
		"layers": null,
		"n_body": 1.0,
		"n_qi": 1.0,
		"crit": 0.0,
		"crit_mult": 1.7,
		"evade": 0.0,
		"acc": 0.0,
		"ward_pts": 0.0,
		"ward_layer": 1.0,
		"ward_bill_pct": 0.0,
		"drain": 0.0,
		"block": 0.0,
		"body_pts": 0.0,
		"body_block": 0.0,
		"bs_mult": 1.0,
		"body_shield": 0.0,
		"regen_bonus": 0.05,
		"hregen": 0.0,
		"cost_red": 0.0,
		"gain_on_hit": 0.0,
		"leech_qi": 0.0,
		"leech_hp": 0.0,
		"hp_pay": 0.0,
		"healing": 0.0,
		"cleanse_pulse": 0,
		"cleanse_cost": 0.0,
		"cleanse_share": 0.0,
		"art_speed_pct": 0.0,
		"basic_speed_pct": 0.0,
		"opening_haste_pct": 0.0,
		"basic_coef_add": 0.0,
		"reserved": 0.0,
		"divine_sense": 1.0,
		"soul_res": 0.0,
		"x_soul": 0.0,
		"tam_ma": 0.0,
		"timer_resist": 0.0,
		"stage_mult": 1.0,
		"boss": false,
		"refusals": 1,
		"resist": {},
		"shields": [],
		"arts": arts,
		"effects": effects,
		"counters": [],
		"states": [],
		"wards": [],
		"purity": {},
		"companions": [],
		"tags": [],
		"stack_alias": {},
		"stack_dur": {},
		"stack_eff": {},
	}
	for ek in extra:
		b[ek] = extra[ek]
	return b


static func _minimal_art(
	name: String, c: float, cd: float, dtype: String = "phys", element: String = "", extra: Dictionary = {}
) -> Dictionary:
	var a := {
		"name": name,
		"c": c,
		"cost": 0.01,
		"cd": cd,
		"element": element,
		"dtype": dtype,
		"buff": [],
		"debuff": [],
		"heal": 0.0,
		"qi_restore": 0.0,
		"cleanse": 0,
		"m_mult": 1.0,
		"tags": [],
		"guards": [],
		"statuses": [],
		"split": [],
		"soul_pct": 0.0,
		"soul_part": 0.0,
		"bypass": 0.0,
		"pool": "qi",
		"convert": {},
		"hp_cost": 0.0,
		"charges": 1,
		"group": "",
		"steps": [],
		"empower": [],
	}
	for ek in extra:
		a[ek] = extra[ek]
	return a


static func _run_sim_pair(
	a_dict: Dictionary, b_dict: Dictionary, k: CombatConstants, fight_seed: int, setup: Dictionary = {}
) -> Dictionary:
	var loader := FighterProfileLoader.new(k)
	var pa := loader.from_sim_build(a_dict, str(a_dict.get("name", "a")))
	var pb := loader.from_sim_build(b_dict, str(b_dict.get("name", "b")))
	if not loader.errors.is_empty():
		printerr("export_combat_oracle: _run_sim_pair loader errors for ", a_dict.get("name"), " vs ", b_dict.get("name"), ": ", loader.errors)
		return {"ok": false, "errors": Array(loader.errors)}
	var r := FightBackend.run(pa, pb, k, fight_seed, Fight.Order.FIXED, setup, true)
	if r == null:
		return {"ok": false, "errors": ["null result"]}
	var rows_out: Array = []
	for lr in r.log_rows:
		rows_out.append(lr.to_array())
	return {"ok": true, "result": _summarize_result_full(r), "rows": rows_out}


static func _export_mechanics(gd: GameData, k: CombatConstants) -> Dictionary:
	# 1. extra_elements_mask (convert_share >= 0.15 propagates target element into ctx/extra_elements_mask)
	var extra_el_cases: Array = []
	var conv_specs := [
		["fire_014_below", "fire", 0.14, "fire"],
		["fire_015_at", "fire", 0.15, "fire"],
		["cold_020_water_ice", "cold", 0.20, "ice"],
		["lightning_025_thunder", "lightning", 0.25, "thunder"],
		["force_025_wind", "force", 0.25, "wind"],
		["chaos_025_wood", "chaos", 0.25, "wood"],
		["light_025_light", "light", 0.25, "light"],
	]
	for spec in conv_specs:
		var cid: String = spec[0]
		var conv_to: String = spec[1]
		var share: float = spec[2]
		var scoped_el: String = spec[3]
		var mod_eff := [{"id": "el_boost", "on": "always", "do": [{"mod": {"element": scoped_el, "dmg_more": 0.50}}]}]
		var art_a := _minimal_art("conv_slash", 2.0, 2.0, "phys", "", {"convert": {"to": conv_to, "share": share}})
		var art_b := _minimal_art("dummy", 0.1, 10.0, "phys", "")
		var a_off := _minimal_build("a_off", [art_a], [])
		var a_on := _minimal_build("a_on", [art_a], mod_eff)
		var b_dummy := _minimal_build("b_dummy", [art_b], [])
		var r_off := _run_sim_pair(a_off, b_dummy, k, 1)
		var r_on := _run_sim_pair(a_on, b_dummy, k, 1)
		extra_el_cases.append({
			"id": cid,
			"convert_to": conv_to,
			"convert_share": share,
			"scoped_element": scoped_el,
			"threshold": 0.15,
			"expect_propagated": share >= 0.15 - 1e-9,
			"off_result": r_off.get("result", {}),
			"on_result": r_on.get("result", {}),
			"ok": bool(r_off["ok"]) and bool(r_on["ok"]),
			"off_rows_head": (r_off.get("rows", []) as Array).slice(0, 8),
			"on_rows_head": (r_on.get("rows", []) as Array).slice(0, 8),
		})

	# 2. defeat_check 4 phases: cull, refuse_down (+ foe_no_refusal), last_act_window + last_act, fled && foe.hp <= 0 KO rule
	var defeat_cases: Array = []
	# Phase 1: cull
	var cull_a := _minimal_build("cull_a", [_minimal_art("strike", 3.0, 1.5)], [{"id": "cull_35", "on": "always", "do": [{"cull": 0.35}]}])
	var cull_b := _minimal_build("cull_b", [_minimal_art("tap", 0.2, 5.0)])
	var cull_off := _run_sim_pair(_minimal_build("cull_off", [_minimal_art("strike", 3.0, 1.5)]), cull_b, k, 1)
	var cull_on := _run_sim_pair(cull_a, cull_b, k, 1)
	defeat_cases.append({
		"id": "phase1_cull_35pct",
		"phase": 1,
		"off_result": cull_off.get("result", {}),
		"on_result": cull_on.get("result", {}),
		"on_tail_rows": (cull_on.get("rows", []) as Array).slice(maxi(0, (cull_on.get("rows", []) as Array).size() - 6)),
	})

	# Phase 2: refuse_down allowed vs foe_no_refusal
	var ref_eff := [{"id": "undying", "on": "down", "do": [{"refuse_down": {"hp_share": 0.25}}]}]
	var ref_a := _minimal_build("ref_a", [_minimal_art("tap", 0.3, 4.0)], ref_eff, {"refusals": 1})
	var killer_b := _minimal_build("killer_b", [_minimal_art("nuke", 12.0, 1.5)])
	var killer_block := _minimal_build("killer_block", [_minimal_art("nuke", 12.0, 1.5)], [{"id": "no_ref", "on": "always", "do": [{"mod": {"foe_no_refusal": 1.0}}]}])
	var ref_ok := _run_sim_pair(ref_a, killer_b, k, 1)
	var ref_blocked := _run_sim_pair(ref_a, killer_block, k, 1)
	defeat_cases.append({
		"id": "phase2_refuse_down_vs_foe_no_refusal",
		"phase": 2,
		"allowed_result": ref_ok.get("result", {}),
		"allowed_down_rows": _filter_row_kinds(ref_ok.get("rows", []), ["down"]),
		"blocked_result": ref_blocked.get("result", {}),
		"blocked_down_rows": _filter_row_kinds(ref_blocked.get("rows", []), ["down"]),
	})

	# Phase 3: last_act_window + last_act
	var win_eff := [
		{"id": "last_stand", "on": "down", "do": [{"last_act_window": {"seconds": 3.0, "every": 1.0, "c": 0.5, "dtype": "phys"}}]},
		{"id": "parting_shot", "on": "down", "do": [{"last_act": {"c": 4.0, "dtype": "phys"}}]},
	]
	var win_a := _minimal_build("win_a", [_minimal_art("tap", 0.3, 4.0)], win_eff, {"refusals": 0})
	var win_res := _run_sim_pair(win_a, killer_b, k, 1)
	defeat_cases.append({
		"id": "phase3_last_act_window_and_last_act",
		"phase": 3,
		"result": win_res.get("result", {}),
		"down_rows": _filter_row_kinds(win_res.get("rows", []), ["down", "hit"]),
		"ok": bool(win_res["ok"]),
	})

	# Phase 4: fled && foe.hp <= 0 -> KO win for escaping side (NOT flight!) vs normal flight
	var flee_a := _minimal_build(
		"flee_a",
		[_minimal_art("escape_step", 0.0, 1.0, "phys", "", {"escape": 1.0, "tags": ["escape"]})],
		[{"id": "sure_esc", "on": "always", "do": [{"mod": {"escape_sure": 1.0, "escape_instant": 1.0}}]}],
		{"refusals": 0}
	)
	var alive_b := _minimal_build("alive_b", [_minimal_art("tap", 0.1, 10.0)])
	var normal_flight := _run_sim_pair(flee_a, alive_b, k, 1)
	# Deterministic fled && foe.hp <= 0 via start_health_share=0.0? No, use low hp + self_hit/tick on foe
	var self_ko_b := _minimal_build(
		"self_ko_b",
		[_minimal_art("burn_out", 0.0, 0.5, "phys", "", {"hp_cost": 0.0})],
		[{"id": "ko_on_pulse", "on": "pulse", "do": [{"self_hit": {"c": 500.0, "dtype": "phys"}}]}],
		{"refusals": 0}
	)
	var fled_ko := _run_sim_pair(flee_a, self_ko_b, k, 1)
	defeat_cases.append({
		"id": "phase4_fled_vs_foe_hp_zero_ko_rule",
		"phase": 4,
		"normal_flight": normal_flight.get("result", {}),
		"normal_flight_rows": (normal_flight.get("rows", []) as Array).slice(0, 10),
		"fled_with_foe_ko": fled_ko.get("result", {}),
		"fled_with_foe_ko_rows": (fled_ko.get("rows", []) as Array).slice(0, 15),
	})

	# 3. Opening 0.45x CD multiplier (fastest active NON-ESCAPE art only; clamped to cooldown_min)
	var opening_cases: Array = []
	var open_a := _minimal_build("open_a", [
		_minimal_art("esc_fast", 0.0, 1.0, "phys", "", {"escape": 0.5, "tags": ["escape"]}),
		_minimal_art("atk_3s", 1.0, 3.0),
		_minimal_art("atk_5s", 1.0, 5.0),
	])
	var open_b := _minimal_build("open_b", [_minimal_art("atk_08s", 0.5, 0.8), _minimal_art("atk_4s", 0.5, 4.0)])
	var open_r := _run_sim_pair(open_a, open_b, k, 1)
	var first_art_ms := {}
	for row in open_r.get("rows", []):
		if row.size() >= 4 and str(row[0]) == "art":
			var key := "%s:%s" % [str(row[2]), str(row[3])]
			if not first_art_ms.has(key):
				first_art_ms[key] = int(row[1])
	opening_cases.append({
		"id": "fastest_non_escape_045x_and_cd_min_clamp",
		"opening_cd_mult": Fight.FIRST_ART_OPENING_CD_MULT,
		"cooldown_min_ms": k.cooldown_min_ms,
		"expected_first_art_ms": {
			"A:atk_3s": CombatConstants.ms(maxf(k.cooldown_min, 3.0 * 0.45)),
			"A:atk_5s": CombatConstants.ms(5.0),
			"B:atk_08s": CombatConstants.ms(maxf(k.cooldown_min, 0.8 * 0.45)),
			"B:atk_4s": CombatConstants.ms(4.0),
		},
		"observed_first_art_ms": first_art_ms,
	})

	# 4. Tribulation settle_talismans p_keep draw order
	var trib_cases: Array = []
	for keep_pct in [0.0, 30.0, 100.0, 300.0]:
		var db := WorldDB.new()
		var c := Character.new()
		c.id = "p_tk"
		c.name = "Trib Tester"
		c.linh_can = LinhCan.new()
		db.put("people", c.to_dict())
		# Seed talisman stacks + Phù Bảo
		var items_to_add := [
			{"id": "it_off", "owner_id": c.id, "kind": "talisman", "template": "pha_giap_phu", "tier": 1, "qty": 5, "bound": true, "origin_market": "a"},
			{"id": "it_def", "owner_id": c.id, "kind": "talisman", "template": "kim_cuong_phu", "tier": 1, "qty": 5, "bound": true, "origin_market": "a"},
			{"id": "it_c1", "owner_id": c.id, "kind": "talisman", "template": "hoa_cau_phu", "tier": 1, "qty": 5, "bound": false, "origin_market": "b"},
			{"id": "it_c2", "owner_id": c.id, "kind": "talisman", "template": "loi_dinh_phu", "tier": 1, "qty": 5, "bound": false, "origin_market": "b"},
			{"id": "it_free", "owner_id": c.id, "kind": "talisman", "template": "thanh_tam_phu", "tier": 1, "qty": 5, "bound": false, "origin_market": "b"},
			{"id": "it_pb", "owner_id": c.id, "kind": "talisman", "is_phu_bao": true, "template": "pb_test", "tier": 1, "charges": 2},
		]
		for it in items_to_add:
			db.put("items", it)
		c.slotted_phu_bao = {"item_id": "it_pb", "template": "pb_test"}
		var sheet := StatSheet.build(c, gd, db, null)
		if keep_pct > 0.0:
			sheet.add_mod("test", "talisman_keep_pct", keep_pct, StatSheet.KIND_TREE)
		var tk_result := {
			"world_seed": 42,
			"tribulation_id": 123456,
			"phu_bao_charges_used": 2,
			"offense_prep": {"template": "pha_giap_phu", "tier": 1},
			"defense_prep": {"template": "kim_cuong_phu", "tier": 1},
			# Intentionally unsorted: free_slot before non-free, slot 3 before slot 1
			"slotted_talisman_usages": [
				{"art_id": "t_free", "template": "thanh_tam_phu", "tier": 1, "slot": 0, "free_slot": true, "fired": 1},
				{"art_id": "t_s3", "template": "loi_dinh_phu", "tier": 1, "slot": 3, "free_slot": false, "fired": 2},
				{"art_id": "t_s1", "template": "hoa_cau_phu", "tier": 1, "slot": 1, "free_slot": false, "fired": 2},
			],
		}
		var settled := TribulationRunner.settle_talismans(db, c, gd, sheet, tk_result, 42)
		trib_cases.append({
			"talisman_keep_pct": keep_pct,
			"p_keep": Talismans.keep_chance(sheet, gd),
			"world_seed": 42,
			"tribulation_id": 123456,
			"keep_seed": int(settled["keep_seed"]),
			"kept_count": int(settled["kept_count"]),
			"consumed_count": int(settled["consumed_count"]),
			"phu_bao_charges_used": int(settled["phu_bao_charges_used"]),
			"phu_bao_charges_left": int(settled["phu_bao_charges_left"]),
			"phu_bao_burned": bool(settled["phu_bao_burned"]),
			"draw_order": settled["draw_order"],
			"deductions": settled["deductions"],
		})

	return {
		"extra_elements_mask": extra_el_cases,
		"defeat_check_phases": defeat_cases,
		"opening_cd_mult": opening_cases,
		"tribulation_settle_talismans": trib_cases,
	}


static func _filter_row_kinds(rows: Array, kinds: Array) -> Array:
	var out: Array = []
	for r in rows:
		if r is Array and not (r as Array).is_empty() and str(r[0]) in kinds:
			out.append(r)
	return out.slice(0, 20)
