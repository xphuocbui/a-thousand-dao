extends SceneTree
## Wave 0b Lane E: Exports exact Godot 4.7.1 primitive oracle vectors to JSON.
##
## Run headless against the frozen oracle worktree:
##   TTD_DISABLE_DATA_CACHE=1 godot --headless --path ../my-game-oracle \
##     --script <repo>/v2/tools/export_primitives_oracle.gd \
##     -- --out <repo>/v2/tests/sim-oracle-tests/fixtures/primitives_vectors.json

const DEFAULT_OUT_REL := "../tests/sim-oracle-tests/fixtures/primitives_vectors.json"
const TWO_63_DEC := "9223372036854775808"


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
		printerr("export_primitives_oracle: missing --out path (unable to resolve default relative to script)")
		quit(1)
		return

	var gd := GameData.load_from("res://assets/data")
	if gd == null or gd.registry == null or not gd.registry.errors.is_empty():
		var errs := PackedStringArray() if (gd == null or gd.registry == null) else gd.registry.errors
		printerr("export_primitives_oracle: GameData load failed: ", errs)
		quit(1)
		return

	var payload := {
		"schema_version": 1,
		"meta": {
			"generator": "v2/tools/export_primitives_oracle.gd",
			"godot_version": Engine.get_version_info().get("string", ""),
			"data_cache_disabled": OS.get_environment("TTD_DISABLE_DATA_CACHE") == "1",
		},
		"pcg32": _build_pcg32_vectors(),
		"text_norm": _build_text_norm_vectors(),
		"breakdown_and_stats": _build_breakdown_and_stat_vectors(gd),
		"sort_and_math": _build_sort_and_math_vectors(),
	}

	var dir_path := out_path.get_base_dir()
	if dir_path != "":
		var mk_err := DirAccess.make_dir_recursive_absolute(dir_path)
		if mk_err != OK and not DirAccess.dir_exists_absolute(dir_path):
			printerr("export_primitives_oracle: failed to create dir ", dir_path, " err=", mk_err)
			quit(1)
			return

	var json_text := _escape_json_ctrl(JSON.stringify(payload, "", true, true))
	var f := FileAccess.open(out_path, FileAccess.WRITE)
	if f == null:
		printerr("export_primitives_oracle: failed to open ", out_path, " err=", FileAccess.get_open_error())
		quit(1)
		return
	f.store_string(json_text + "\n")
	f.close()

	var p := payload["pcg32"] as Dictionary
	var tn := payload["text_norm"] as Dictionary
	var bs := payload["breakdown_and_stats"] as Dictionary
	var sm := payload["sort_and_math"] as Dictionary
	print(
		"export_primitives_oracle: OK -> %s (%d bytes) | pcg32_seeds=%d fnv1a_keys=%d | fold=%d slot_stem=%d | breakdown=%d stat_sheet=%d | gsort=%d ms=%d edge_math=%d"
		% [
			out_path,
			json_text.to_utf8_buffer().size() + 1,
			(p["seeds"] as Array).size(),
			(p["fnv1a_keys"] as Array).size(),
			(tn["fold_cases"] as Array).size(),
			(tn["safe_slot_stem_cases"] as Array).size(),
			(bs["breakdown_cases"] as Array).size(),
			(bs["stat_sheet_cases"] as Array).size(),
			(sm["gsort_cases"] as Array).size(),
			(sm["ms_cases"] as Array).size(),
			(sm["edge_float_cases"] as Array).size(),
		]
	)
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


static func _u64_hex(v: int) -> String:
	var hi: int = (v >> 32) & 0xFFFFFFFF
	var lo: int = v & 0xFFFFFFFF
	return "%08x%08x" % [hi, lo]


static func _u64_dec(v: int) -> String:
	if v >= 0:
		return str(v)
	var low_part: String = str(v & 0x7FFFFFFFFFFFFFFF)
	return _add_dec_strings(TWO_63_DEC, low_part)


static func _add_dec_strings(a: String, b: String) -> String:
	var i := a.length() - 1
	var j := b.length() - 1
	var carry := 0
	var digits := PackedStringArray()
	while i >= 0 or j >= 0 or carry > 0:
		var da := int(a[i]) if i >= 0 else 0
		var db := int(b[j]) if j >= 0 else 0
		var s := da + db + carry
		digits.append(str(s % 10))
		carry = int(s / 10)
		i -= 1
		j -= 1
	digits.reverse()
	return "".join(digits)


static func _f64_hex(v: float) -> String:
	var arr := PackedFloat64Array([v])
	return arr.to_byte_array().hex_encode()


static func _f32_hex(v: float) -> String:
	var arr := PackedFloat32Array([v])
	return arr.to_byte_array().hex_encode()


static func _json_num(v: float) -> Variant:
	if is_nan(v):
		return "NaN"
	if is_inf(v):
		return "Infinity" if v > 0.0 else "-Infinity"
	return 0.0 if v == 0.0 else v


static func _build_pcg32_vectors() -> Dictionary:
	var seeds: Array[int] = [0, 11, 42, 101, 999999]
	var seed_rows: Array = []
	for sd in seeds:
		var r_i := RandomNumberGenerator.new()
		r_i.seed = sd
		var init_state: int = r_i.state
		var randi_draws: Array = []
		for _n in 64:
			var val_i: int = r_i.randi()
			randi_draws.append({
				"val": val_i,
				"state_after": _u64_dec(r_i.state),
				"state_after_hex": _u64_hex(r_i.state),
			})

		var r_f := RandomNumberGenerator.new()
		r_f.seed = sd
		var randf_draws: Array = []
		for _n in 64:
			var val_f: float = r_f.randf()
			randf_draws.append({
				"val": val_f,
				"f32_hex": _f32_hex(val_f),
				"f64_hex": _f64_hex(val_f),
				"state_after": _u64_dec(r_f.state),
				"state_after_hex": _u64_hex(r_f.state),
			})

		var r_rg := RandomNumberGenerator.new()
		r_rg.seed = sd
		var randi_range_draws: Array = []
		for _n in 64:
			var val_rg: int = r_rg.randi_range(-100, 100)
			randi_range_draws.append({
				"val": val_rg,
				"state_after": _u64_dec(r_rg.state),
				"state_after_hex": _u64_hex(r_rg.state),
			})

		var r_fr := RandomNumberGenerator.new()
		r_fr.seed = sd
		var randf_range_draws: Array = []
		for _n in 16:
			var val_fr: float = r_fr.randf_range(-10.0, 10.0)
			randf_range_draws.append({
				"val": val_fr,
				"f32_hex": _f32_hex(val_fr),
				"state_after": _u64_dec(r_fr.state),
			})

		var r_fn := RandomNumberGenerator.new()
		r_fn.seed = sd
		var randfn_draws: Array = []
		for _n in 16:
			var val_fn: float = r_fn.randfn(0.0, 1.0)
			randfn_draws.append({
				"val": val_fn,
				"f64_hex": _f64_hex(val_fn),
				"state_after": _u64_dec(r_fn.state),
			})

		seed_rows.append({
			"seed": sd,
			"seed_str": _u64_dec(sd),
			"initial_state": _u64_dec(init_state),
			"initial_state_hex": _u64_hex(init_state),
			"randi_64": randi_draws,
			"randf_64": randf_draws,
			"randi_range_m100_100_64": randi_range_draws,
			"randf_range_m10_10_16": randf_range_draws,
			"randfn_0_1_16": randfn_draws,
		})

	var key_specs: Array = [
		["rankp:", "rankp:42:1:p1:0:0"],
		["rankp:", "rankp:11:10:p10:2:3"],
		["rankp:", "rankp:999999:0:p100:4:1"],
		["rankf:", "rankf:42:1:p1:p2:0"],
		["rankf:", "rankf:11:5:p2:p10:1"],
		["rankf:", "rankf:999999:20:p10:p100:4"],
		["npc_grow:", "42:npc_grow:p1:0:0"],
		["npc_grow:", "11:npc_grow:p10:2:1"],
		["npc_grow:", "999999:npc_grow:p100:4:3"],
		["npc_grow:", "npc_grow:p1:0:0"],
		["tk:", "tk:42:p1:luyen_khi_to_truc_co:1:12345"],
		["tk:", "tk:11:p2:truc_co_to_kim_dan:5:999"],
		["tk:", "tk:999999:p100:hoa_than_to_ascension:40:0"],
		["tk_wave:", "tk_wave:12345:1"],
		["tk_wave:", "tk_wave:12345:3"],
		["tk_wave:", "tk_wave:987654321:4"],
		["talisman_keep:", "talisman_keep:42:12345"],
		["talisman_keep:", "talisman_keep:11:987654321"],
		["talisman_keep:", "talisman_keep:0:0"],
		["utf8:", ""],
		["utf8:", "Đạo Đồ"],
		["utf8:", "Vạn Đạo Trường Sinh"],
		["utf8:", "万道长生"],
	]
	var fnv_rows: Array = []
	for spec in key_specs:
		var prefix: String = spec[0]
		var key_str: String = spec[1]
		var h: int = RngUtils.stable_hash(key_str)
		var kr: RandomNumberGenerator = RngUtils.keyed_rng(key_str)
		var init_s: String = _u64_dec(kr.state)
		var first_randf: Array = []
		for _j in 4:
			first_randf.append(kr.randf())
		var first_state_after: String = _u64_dec(kr.state)
		fnv_rows.append({
			"prefix": prefix,
			"key": key_str,
			"hash_u32": h,
			"hash_hex": "%08x" % h,
			"keyed_initial_state": init_s,
			"first_4_randf": first_randf,
			"state_after_4_randf": first_state_after,
		})

	return {
		"draws_per_method": 64,
		"seeds": seed_rows,
		"fnv1a_keys": fnv_rows,
	}


static func _cps(codes: Array) -> String:
	var parts := PackedStringArray()
	for cp in codes:
		parts.append(String.chr(int(cp)))
	return "".join(parts)


static func _build_text_norm_vectors() -> Dictionary:
	var fold_inputs: Array = [
		["empty", ""],
		["ascii_lower", "hello world"],
		["ascii_upper", "HELLO WORLD 0123"],
		["ascii_mixed_ws", "  \t\n  Hello\r\n  World \t "],
		["ascii_punct", "foo_bar-baz/qux:123!"],
		["vi_d_lower", "đ"],
		["vi_d_upper", "Đ"],
		["vi_d_pair", "đạo đồ ĐẠO ĐỒ"],
		["vi_a_lower_all", "aàáạảãâầấậẩẫăằắặẳẵ"],
		["vi_a_upper_all", "AÀÁẠẢÃÂẦẤẬẨẪĂẰẮẶẲẴ"],
		["vi_e_lower_all", "eèéẹẻẽêềếệểễ"],
		["vi_e_upper_all", "EÈÉẸẺẼÊỀẾỆỂỄ"],
		["vi_i_lower_all", "iìíịỉĩ"],
		["vi_i_upper_all", "IÌÍỊỈĨ"],
		["vi_o_lower_all", "oòóọỏõôồốộổỗơờớợởỡ"],
		["vi_o_upper_all", "OÒÓỌỎÕÔỒỐỘỔỖƠỜỚỢỞỠ"],
		["vi_u_lower_all", "uùúụủũưừứựửữ"],
		["vi_u_upper_all", "UÙÚỤỦŨƯỪỨỰỬỮ"],
		["vi_y_lower_all", "yỳýỵỷỹ"],
		["vi_y_upper_all", "YỲÝỴỶỸ"],
		["vi_phrase_1", "Vạn Đạo Trường Sinh"],
		["vi_phrase_2", "Huyền Thiên Kiếm Tông"],
		["vi_phrase_3", "Cửu Thiên Phi Thăng Kiếp"],
		["vi_phrase_4", "Bản Mệnh Pháp Bảo"],
		["vi_phrase_5", "Luyện Khí → Trúc Cơ → Kim Đan"],
		["vi_phrase_6", "Phù Bảo • Đan Dược • Trận Pháp"],
		["vi_phrase_7", "Hóa Thần Đại Viên Mãn"],
		["vi_phrase_8", "Thái Cực Đạo Tâm"],
		["vi_phrase_9", "Linh Thạch"],
		["vi_phrase_10", "Động Phủ"],
		["nfd_a_circ_acute", _cps([0x0061, 0x0302, 0x0301])],
		["nfd_a_acute_circ_rev", _cps([0x0061, 0x0301, 0x0302])],
		["nfd_A_breve_dot", _cps([0x0041, 0x0306, 0x0323])],
		["nfd_a_dot_breve_rev", _cps([0x0061, 0x0323, 0x0306])],
		["nfd_o_horn_dot", _cps([0x006F, 0x031B, 0x0323])],
		["nfd_o_dot_horn_rev", _cps([0x006F, 0x0323, 0x031B])],
		["nfd_u_horn_tilde", _cps([0x0075, 0x031B, 0x0303])],
		["nfd_U_horn_hook", _cps([0x0055, 0x031B, 0x0309])],
		["nfd_e_circ_grave", _cps([0x0065, 0x0302, 0x0300])],
		["nfd_e_circ_acute_upper", _cps([0x0045, 0x0302, 0x0301])],
		["nfd_partial_o_horn", _cps([0x01A1, 0x0301])],
		["nfd_partial_a_grave_circ", _cps([0x00E0, 0x0302])],
		["nfd_greek_grave_0340", _cps([0x0061, 0x0340])],
		["nfd_greek_acute_0341", _cps([0x0065, 0x0341])],
		["nfd_cgj_034F", _cps([0x0061, 0x034F, 0x0301])],
		["nfd_orphan_combining", _cps([0x0301, 0x0302, 0x0061])],
		["nfd_stacked_triple", _cps([0x0061, 0x0323, 0x0302, 0x0301])],
		["nfd_vi_full_word", "Đ" + _cps([0x0061, 0x0323]) + "o " + "Đ" + _cps([0x006F, 0x0302, 0x0300])],
		["cjk_zh_1", "万道长生"],
		["cjk_zh_2", "天劫 • Hóa Thần"],
		["cjk_ja", "日本語テスト"],
		["cjk_ko", "한국어 테스트"],
		["mixed_all_scripts", "  Đạo 道 길  \t\n  ASCII-99  "],
		["latin_cafe", "Café"],
		["latin_naive", "naïve"],
		["latin_uber", "über"],
		["latin_resume", "résumé"],
		["latin_ny", "El Niño"],
		["latin_cedilla", "façade"],
		["cjk_punct", "「道」：『火』"],
	]
	var fold_cases: Array = []
	for item in fold_inputs:
		var cid: String = item[0]
		var s: String = item[1]
		fold_cases.append({
			"id": cid,
			"input": s,
			"to_nfc": TextNorm.to_nfc(s),
			"fold": TextNorm.fold(s),
			"is_windows_reserved": TextNorm.is_windows_reserved(s),
		})

	var stem_inputs: Array = [
		["empty", "", 64],
		["ws_only", "   \t\n  ", 64],
		["dot", ".", 64],
		["dotdot", "..", 64],
		["dots", "...", 64],
		["punct_only", "///:::???***", 64],
		["res_CON", "CON", 64],
		["res_con_lower", "con", 64],
		["res_con_ext", "CON.sav", 64],
		["res_PRN", "PRN", 64],
		["res_prn_ext", "prn.txt", 64],
		["res_AUX", "AUX", 64],
		["res_aux_lower", "aux", 64],
		["res_NUL", "NUL", 64],
		["res_nul_ext", "nul.json", 64],
		["res_COM1", "COM1", 64],
		["res_COM2", "COM2", 64],
		["res_COM3", "COM3", 64],
		["res_COM4", "COM4", 64],
		["res_COM5", "COM5", 64],
		["res_COM6", "COM6", 64],
		["res_COM7", "COM7", 64],
		["res_COM8", "COM8", 64],
		["res_COM9", "COM9", 64],
		["res_LPT1", "LPT1", 64],
		["res_LPT5", "LPT5", 64],
		["res_LPT9", "LPT9", 64],
		["vi_fold_Con", "Con", 64],
		["vi_fold_Con_grave", "Còn", 64],
		["vi_fold_Con_circ", "Côn", 64],
		["vi_fold_Con_acute", "Cón", 64],
		["vi_fold_Con_dot", "Cọn", 64],
		["vi_fold_Con_circ_grave", "Cồn", 64],
		["vi_fold_Aux_fold", "Aủx", 64],
		["vi_fold_Nul_fold", "Nùl", 64],
		["vi_fold_Prn_fold", "Prn", 64],
		["vi_save_name", "Đạo Đồ — Huyền Thiên 01", 64],
		["vi_nfd_con_grave", _cps([0x0043, 0x006F, 0x0300, 0x006E]), 64],
		["cjk_only", "万道长生", 64],
		["cjk_mixed", "万道 Save 01", 64],
		["ctrl_chars", "ab" + String.chr(0x01) + "cd" + String.chr(0x1F) + "ef" + String.chr(0x7F) + "gh", 64],
		["long_default_64", "abcdefghijklmnopqrstuvwxyz_0123456789_abcdefghijklmnopqrstuvwxyz_0123456789_end", 64],
		["cap_clamp_8_to_16", "abcdefghijklmnopqrstuvwxyz", 8],
		["cap_24", "van_dao_truong_sinh_save_slot_alpha_beta", 24],
		["trailing_sep", "hello___world---", 64],
	]
	var stem_cases: Array = []
	for item in stem_inputs:
		var cid: String = item[0]
		var s: String = item[1]
		var mb: int = int(item[2])
		var stem := TextNorm.safe_slot_stem(s, mb)
		stem_cases.append({
			"id": cid,
			"input": s,
			"max_bytes": mb,
			"stem": stem,
			"is_reserved_raw": TextNorm.is_windows_reserved(s),
			"is_reserved_out": TextNorm.is_windows_reserved(stem),
		})

	return {
		"fold_cases": fold_cases,
		"safe_slot_stem_cases": stem_cases,
	}


static func _breakdown_row(cid: String, b: Breakdown) -> Dictionary:
	var steps_clean: Array = []
	for st in b.steps:
		var d := {}
		for k in st:
			var val: Variant = st[k]
			if val is float:
				d[str(k)] = _json_num(val)
			else:
				d[str(k)] = val
		steps_clean.append(d)
	return {
		"id": cid,
		"label": b.label,
		"total": _json_num(b.total),
		"total_f64_hex": _f64_hex(b.total),
		"steps": steps_clean,
		"lines": Array(b.lines()),
	}


static func _make_test_char(gd: GameData) -> Character:
	var c := Character.new()
	c.id = "p1"
	c.name = "Oracle Probe"
	c.realm_index = 1
	c.level = 20
	c.thien_phu = {
		"ngo_tinh": 50.0,
		"co_duyen": 40.0,
		"dao_tam": 60.0,
		"can_cot": 50.0,
		"than_thuc": 50.0,
		"linh_khi": 50.0,
	}
	var lc := LinhCan.new()
	lc.elements = {"fire": 60.0, "water": 40.0}
	c.linh_can = lc
	if gd != null and not gd.realms().is_empty():
		c.realm_index = mini(1, gd.realms().size() - 1)
	return c


static func _build_breakdown_and_stat_vectors(gd: GameData) -> Dictionary:
	var bd_cases: Array = []

	var b1 := Breakdown.new("attack")
	b1.base("base", 100.0).add("sword", 25.0).add("ring", -10.0)
	bd_cases.append(_breakdown_row("add_pos_neg", b1))

	var b2 := Breakdown.new("attack")
	b2.base("base", 100.0).add("ring", -10.0).add("sword", 25.0)
	bd_cases.append(_breakdown_row("add_reordered", b2))

	var b3 := Breakdown.new("damage")
	b3.base("base", 50.0).add("flat", 10.0).mul("crit", 1.75).add_pct("fire", 20.0)
	bd_cases.append(_breakdown_row("add_then_mul_then_pct", b3))

	var b4 := Breakdown.new("damage")
	b4.base("base", 50.0).mul("crit", 1.75).add_pct("fire", 20.0).add("flat", 10.0)
	bd_cases.append(_breakdown_row("mul_then_pct_then_add", b4))

	var b5 := Breakdown.new("zero_pct_skip")
	b5.base("base", 42.0).add_pct("zero", 0.0).add_pct("tiny", 1e-9).add_pct("neg", -25.0)
	bd_cases.append(_breakdown_row("add_pct_zero_skip_and_neg", b5))

	var b6 := Breakdown.new("clamp_floor")
	b6.base("base", -15.0).clamp_to(0.0, 100.0, "nonneg")
	bd_cases.append(_breakdown_row("clamp_floor", b6))

	var b7 := Breakdown.new("clamp_ceil")
	b7.base("base", 150.0).clamp_to(0.0, 100.0, "cap")
	bd_cases.append(_breakdown_row("clamp_ceil", b7))

	var b8 := Breakdown.new("clamp_floor_inf")
	b8.base("base", -5.0).clamp_to(0.0, INF, "floor_only")
	bd_cases.append(_breakdown_row("clamp_floor_inf", b8))

	var b9 := Breakdown.new("clamp_ceil_neginf")
	b9.base("base", 99.0).clamp_to(-INF, 50.0, "ceil_only")
	bd_cases.append(_breakdown_row("clamp_ceil_neginf", b9))

	var b10 := Breakdown.new("clamp_noop")
	b10.base("base", 50.0).clamp_to(0.0, 100.0, "in_range").add("eps", 5e-7).clamp_to(0.0, 50.0, "tiny_eps")
	bd_cases.append(_breakdown_row("clamp_noop_and_eps", b10))

	var b11 := Breakdown.new("clamp_nan_skip")
	b11.base("base", NAN).clamp_to(0.0, 100.0, "nan_guard")
	bd_cases.append(_breakdown_row("clamp_nan_skip", b11))

	var b12 := Breakdown.new("neg_zero_norm")
	b12.base("base", -0.0).add("neg", -0.0).mul("factor", 1.0)
	bd_cases.append(_breakdown_row("neg_zero_norm", b12))

	var b13 := Breakdown.new("compound_chain")
	b13.base("base", 200.0).add_pct("a", 15.0).add_pct("b", -10.0).add("c", 33.33).mul("d", 0.5).clamp_to(10.0, 120.0, "final")
	bd_cases.append(_breakdown_row("compound_chain", b13))

	var fmt_inputs: Array = [
		[0.0, false], [-0.0, false], [42.0, false], [-7.0, false],
		[3.14159, false], [999.994, false], [1000.0, false], [1234.56, false],
		[NAN, false], [INF, false], [-INF, false],
		[0.0, true], [-0.0, true], [0.01, true], [-0.049, true], [0.05, true], [12.34, true], [-25.0, true],
	]
	var fmt_cases: Array = []
	for fi in fmt_inputs:
		var fv: float = fi[0]
		var fp: bool = fi[1]
		fmt_cases.append({"val": _json_num(fv), "pct": fp, "fmt": Breakdown.fmt(fv, fp)})

	# Live StatSheet cases using real GameData rules (precision, curves, ceilings, breakthrough, held effects)
	var ss_cases: Array = []
	var c_base := _make_test_char(gd)

	var s_fwd := StatSheet.build(c_base, gd, null, null)
	s_fwd.add_mod("src_a", "attack_pct", 12.345, StatSheet.KIND_ITEM)
	s_fwd.add_mod("src_b", "attack_pct", 7.655, StatSheet.KIND_TREE)
	s_fwd.add_mod("src_c", "attack_pct", -3.1, StatSheet.KIND_TIE)
	ss_cases.append({
		"id": "stat_sheet_order_forward",
		"stat": "attack_pct",
		"total": s_fwd.total("attack_pct"),
		"mult": s_fwd.mult("attack_pct"),
		"positive": s_fwd.positive("attack_pct"),
		"negative": s_fwd.negative("attack_pct"),
		"except_item": s_fwd.total_except_kind("attack_pct", StatSheet.KIND_ITEM),
		"explain": _breakdown_row("explain_attack_fwd", s_fwd.explain("attack_pct", "attack_pct")),
	})

	var s_rev := StatSheet.build(c_base, gd, null, null)
	s_rev.add_mod("src_c", "attack_pct", -3.1, StatSheet.KIND_TIE)
	s_rev.add_mod("src_b", "attack_pct", 7.655, StatSheet.KIND_TREE)
	s_rev.add_mod("src_a", "attack_pct", 12.345, StatSheet.KIND_ITEM)
	ss_cases.append({
		"id": "stat_sheet_order_reverse",
		"stat": "attack_pct",
		"total": s_rev.total("attack_pct"),
		"mult": s_rev.mult("attack_pct"),
		"positive": s_rev.positive("attack_pct"),
		"negative": s_rev.negative("attack_pct"),
		"except_item": s_rev.total_except_kind("attack_pct", StatSheet.KIND_ITEM),
		"order_independent_match": absf(s_fwd.total("attack_pct") - s_rev.total("attack_pct")) == 0.0,
	})

	var s_bt := StatSheet.build(c_base, gd, null, null)
	s_bt.add_mod("tree1", "breakthrough_chance", 15.0, StatSheet.KIND_TREE)
	s_bt.add_mod("tree2", "breakthrough_chance", 25.0, StatSheet.KIND_TREE)
	s_bt.add_mod("perk1", "breakthrough_chance", 8.0, StatSheet.KIND_PERK)
	s_bt.add_mod("pill1", "breakthrough_chance", 10.0, "pill")
	s_bt.add_mod("debuff1", "breakthrough_chance", -5.0, "status")
	ss_cases.append({
		"id": "stat_sheet_breakthrough_split",
		"stat": "breakthrough_chance",
		"total": s_bt.total("breakthrough_chance"),
		"tree_raw": s_bt.tree_breakthrough_raw(),
		"tree_curved": s_bt.tree_breakthrough(),
		"perk": s_bt.perk_breakthrough(),
		"other": s_bt.other_breakthrough(),
		"tree_bt_k": float(gd.dao_do_config().get("tree_breakthrough_k", 0.0)),
	})

	var attrs: Dictionary = gd.attributes()
	var curves: Dictionary = attrs.get("bonus_curves", {}) if attrs.get("bonus_curves") is Dictionary else {}
	var ceils: Dictionary = attrs.get("bonus_ceilings", {}) if attrs.get("bonus_ceilings") is Dictionary else {}
	for ck in curves:
		var k_val: float = float(curves[ck])
		if k_val > 0.0:
			var s_cv := StatSheet.build(c_base, gd, null, null)
			var stat_k := str(ck)
			s_cv.add_mod("p1", stat_k, k_val, StatSheet.KIND_TREE)
			s_cv.add_mod("p2", stat_k, k_val * 0.5, StatSheet.KIND_ITEM)
			s_cv.add_mod("n1", stat_k, -10.0, StatSheet.KIND_TIE)
			ss_cases.append({
				"id": "stat_sheet_curve_" + stat_k,
				"stat": stat_k,
				"curve_k": k_val,
				"positive": s_cv.positive(stat_k),
				"negative": s_cv.negative(stat_k),
				"total": s_cv.total(stat_k),
				"total_f64_hex": _f64_hex(s_cv.total(stat_k)),
			})
			if ss_cases.size() >= 7:
				break
	for ck in ceils:
		var c_val: float = float(ceils[ck])
		if c_val >= 0.0:
			var s_cl := StatSheet.build(c_base, gd, null, null)
			var stat_c := str(ck)
			s_cl.add_mod("p1", stat_c, c_val + 40.0, StatSheet.KIND_TREE)
			s_cl.add_mod("n1", stat_c, -15.0, StatSheet.KIND_TIE)
			ss_cases.append({
				"id": "stat_sheet_ceiling_" + stat_c,
				"stat": stat_c,
				"ceiling": c_val,
				"positive": s_cl.positive(stat_c),
				"negative": s_cl.negative(stat_c),
				"total": s_cl.total(stat_c),
			})
			if ss_cases.size() >= 10:
				break

	var s_sun := StatSheet.build(c_base, gd, null, null)
	s_sun.add_mod("cloak", "stealth", 80.0, StatSheet.KIND_ITEM)
	var before_sun: float = s_sun.total("stealth")
	s_sun._held_effects.append(DaoDoTree.EFFECT_SUN_NEVER_SETS)
	var after_sun: float = s_sun.total("stealth")
	ss_cases.append({
		"id": "stat_sheet_sun_never_sets_stealth_clamp",
		"stat": "stealth",
		"before_held": before_sun,
		"after_held": after_sun,
		"explain": _breakdown_row("explain_stealth_sun", s_sun.explain("stealth", "stealth")),
	})

	var s_mult := StatSheet.build(c_base, gd, null, null)
	s_mult.add_mod("penalty", "cultivation_speed_pct", -150.0, StatSheet.KIND_TIE)
	ss_cases.append({
		"id": "stat_sheet_mult_floor_zero",
		"stat": "cultivation_speed_pct",
		"total": s_mult.total("cultivation_speed_pct"),
		"mult": s_mult.mult("cultivation_speed_pct"),
	})

	return {
		"breakdown_cases": bd_cases,
		"breakdown_fmt_cases": fmt_cases,
		"stat_sheet_cases": ss_cases,
	}


static func _id_num(id_str: String) -> int:
	var i := 0
	while i < id_str.length():
		var cp := id_str.unicode_at(i)
		if cp >= 0x30 and cp <= 0x39:
			break
		i += 1
	return int(id_str.substr(i)) if i < id_str.length() else 0


static func _id_prefix(id_str: String) -> String:
	var i := 0
	while i < id_str.length():
		var cp := id_str.unicode_at(i)
		if cp >= 0x30 and cp <= 0x39:
			break
		i += 1
	return id_str.substr(0, i)


static func _build_sort_and_math_vectors() -> Dictionary:
	var gsort_inputs: Array = [
		["person_ids_basic", ["p2", "p10", "p100"]],
		["person_ids_full", ["p2", "p10", "p100", "p1", "p20", "p3", "p11", "p0", "p999", "p15659"]],
		["item_ids", ["i65879", "i100", "i2", "i10", "i9", "i1000"]],
		["mixed_prefixes", ["s10", "p2", "p10", "s2", "a100", "a20", "p100"]],
		["empty", []],
		["single", ["p42"]],
		["duplicates_with_tie", ["p10", "p2", "p10", "p2", "p1"]],
	]
	var gsort_cases: Array = []
	for spec in gsort_inputs:
		var cid: String = spec[0]
		var src: Array = spec[1]
		var lex_arr := src.duplicate()
		lex_arr.sort_custom(func(a, b): return str(a) < str(b))
		var num_arr := src.duplicate()
		num_arr.sort_custom(
			func(a, b):
				var pa := _id_prefix(str(a))
				var pb := _id_prefix(str(b))
				if pa != pb:
					return pa < pb
				return _id_num(str(a)) < _id_num(str(b))
		)
		gsort_cases.append({
			"id": cid,
			"input": src,
			"lex_sorted": lex_arr,
			"numeric_sorted": num_arr,
		})

	var ms_inputs: Array[float] = [
		0.0, -0.0, 0.0004999, 0.0005, 0.0014999999, 0.0015, 0.0025,
		0.45, 0.45 * 1.0, 0.45 * 3.0, 0.45 * 1.0005,
		0.5, 0.8 * 0.45, 1.0, 1.0005, 1.2345, 1.2355, 2.5, 3.0, 7.5,
		30.0, 60.0, 120.0, 1e-9, -0.0005, -0.0015, -1.2345,
	]
	var ms_cases: Array = []
	for sec in ms_inputs:
		ms_cases.append({
			"sec": _json_num(sec),
			"sec_f64_hex": _f64_hex(sec),
			"ms": CombatConstants.ms(sec),
		})

	var edge_float_cases: Array = [
		{"op": "roundf", "x": 0.5, "result": roundf(0.5), "f64_hex": _f64_hex(roundf(0.5))},
		{"op": "roundf", "x": 1.5, "result": roundf(1.5), "f64_hex": _f64_hex(roundf(1.5))},
		{"op": "roundf", "x": 2.5, "result": roundf(2.5), "f64_hex": _f64_hex(roundf(2.5))},
		{"op": "roundf", "x": -0.5, "result": roundf(-0.5), "f64_hex": _f64_hex(roundf(-0.5))},
		{"op": "roundf", "x": -1.5, "result": roundf(-1.5), "f64_hex": _f64_hex(roundf(-1.5))},
		{"op": "floori", "x": -0.1, "result": floori(-0.1)},
		{"op": "floori", "x": 1.9999, "result": floori(1.9999)},
		{"op": "ceili", "x": -1.9, "result": ceili(-1.9)},
		{"op": "ceili", "x": 1.0001, "result": ceili(1.0001)},
		{"op": "posmod", "x": -1.0, "y": 5.0, "result": posmod(-1.0, 5.0)},
		{"op": "posmod", "x": 7.5, "y": 2.0, "result": posmod(7.5, 2.0)},
		{"op": "snappedf", "x": 1.2345, "step": 0.05, "result": snappedf(1.2345, 0.05), "f64_hex": _f64_hex(snappedf(1.2345, 0.05))},
		{"op": "pow", "x": 1.5, "y": 3.0, "result": pow(1.5, 3.0), "f64_hex": _f64_hex(pow(1.5, 3.0))},
		{"op": "exp", "x": 1.0, "result": exp(1.0), "f64_hex": _f64_hex(exp(1.0))},
		{"op": "log", "x": 2.0, "result": log(2.0), "f64_hex": _f64_hex(log(2.0))},
		{"op": "is_zero_approx", "x": 1e-6, "result": is_zero_approx(1e-6)},
		{"op": "is_zero_approx", "x": 1e-5, "result": is_zero_approx(1e-5)},
	]

	return {
		"gsort_cases": gsort_cases,
		"ms_cases": ms_cases,
		"edge_float_cases": edge_float_cases,
	}
