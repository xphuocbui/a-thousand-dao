extends SceneTree
## Single-window-per-resolution visual QA screenshot capture for Gate 1 (D3) FightScreen Rework.
##
## Usage (run from worktree root):
##   "C:/Godot/Godot_v4.7.1-stable_win64_console.exe" --windowed --resolution 1920x1080 --path . -s tools/qa/capture_fight_rework_qa.gd -- --res=1080
##   "C:/Godot/Godot_v4.7.1-stable_win64_console.exe" --windowed --resolution 1280x720  --path . -s tools/qa/capture_fight_rework_qa.gd -- --res=720

const OUT_DIR := "res://production/qa/evidence/fight-rework"


func _arg_value(prefix: String, fallback: String) -> String:
	for arr in [OS.get_cmdline_user_args(), OS.get_cmdline_args()]:
		for a in arr:
			if a.begins_with(prefix):
				return a.substr(prefix.length())
	return fallback


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for _i in n:
		await process_frame


func _save_shot(filename: String) -> void:
	await _frames(6)
	await RenderingServer.frame_post_draw
	var abs_out: String = ProjectSettings.globalize_path(OUT_DIR.path_join(filename))
	DirAccess.make_dir_recursive_absolute(abs_out.get_base_dir())
	var img: Image = root.get_viewport().get_texture().get_image()
	var err: Error = img.save_png(abs_out)
	print("QA_SHOT %s -> %s (%dx%d, err=%d)" % [filename, abs_out, img.get_width(), img.get_height(), int(err)])


static func _row(kind: String, t_ms: int, side: String, art: String = "", values: Array = [], other: String = "", hit_kind: String = "") -> Dictionary:
	return {
		"kind": kind,
		"t_ms": t_ms,
		"side": side,
		"other": other,
		"art": art,
		"hit_kind": hit_kind,
		"values": values,
	}


func _build_diagram_view(gd: GameData, diag_id: String, share: float, laid: bool, art_list: Array) -> Dictionary:
	var rec: Dictionary = {}
	var raw_diags: Array = Array(gd.file("crafting_diagrams").get("diagrams", []))
	for d_v in raw_diags:
		if d_v is Dictionary and str((d_v as Dictionary).get("id", "")) == diag_id:
			rec = d_v as Dictionary
			break
	if rec.is_empty() and not raw_diags.is_empty():
		rec = raw_diags[0] as Dictionary
	var nodes: Array = []
	var raw_nodes: Array = Array(rec.get("nodes", []))
	for i in raw_nodes.size():
		var nd: Dictionary = raw_nodes[i] as Dictionary
		var has_art: bool = i < art_list.size()
		var art_d: Dictionary = art_list[i] as Dictionary if has_art else {}
		var aid: String = str(art_d.get("id", ""))
		nodes.append({
			"n": i + 1,
			"polarity": str(nd.get("polarity", "+")),
			"words": "+14% Damage" if str(nd.get("polarity", "+")) == "+" else ("-12% Linh Lực cost" if str(nd.get("polarity", "+")) == "-" else "Conditional trigger"),
			"pos": Array(nd.get("pos", [float(i), 0.0])),
			"open": true,
			"unlock": int(nd.get("unlock", 1)),
			"art": aid,
			"art_name": str(art_d.get("name", "")),
			"icon": ("res://assets/icons/arts/art_%s.png" % aid.replace("-", "_")) if aid != "" else "",
			"slot": i if has_art else -1,
		})
	var links: Array = []
	for l_v in Array(rec.get("links", [])):
		if not (l_v is Dictionary):
			continue
		var l: Dictionary = l_v as Dictionary
		links.append({
			"kind": str(l.get("kind", "feed")),
			"a": int(l.get("from", l.get("a", 1))),
			"b": int(l.get("to", l.get("b", 2))),
			"seconds": float(l.get("seconds", 0.6)),
			"bend": float(l.get("bend", 0.0)),
			"open": true,
			"unlock": int(l.get("unlock", 1)),
		})
	return {
		"id": str(rec.get("id", diag_id)),
		"name": str(rec.get("name", diag_id)),
		"name_vi": str(rec.get("name_vi", rec.get("name", diag_id))),
		"idea": str(rec.get("idea", "")),
		"share": share,
		"laid": laid,
		"level_eff": int(rec.get("max_level", 3)),
		"max_level": int(rec.get("max_level", 3)),
		"strength": 1.25,
		"nodes": nodes,
		"links": links,
		"figure": Array(rec.get("figure", [])).duplicate(true),
	}


func _art_entry(lib_arts: Dictionary, art_id: String, fallback_name: String, el: String, dtype: String, cd: float, cost: float) -> Dictionary:
	var rec: Dictionary = lib_arts.get(art_id, {}) as Dictionary
	var nm: String = str(rec.get("name", fallback_name))
	var paren: int = nm.find(" (")
	if paren > 0:
		nm = nm.left(paren)
	return {
		"id": art_id,
		"name": nm,
		"cd": float(rec.get("cooldown", cd)),
		"cost": cost,
		"pool": "qi",
		"element": str(rec.get("element", el)),
		"dtype": dtype,
	}


func _build_sample_fight(gd: GameData, mode: String = "normal") -> Dictionary:
	var lib_arts: Dictionary = Dictionary(gd.file("combat_library").get("arts", {}))
	var arts_a: Array = [
		_art_entry(lib_arts, "ash-feather-gale", "Ash-Feather Gale", "fire", "fire", 4.0, 28.0),
		_art_entry(lib_arts, "answering-cut", "Answering Cut", "metal", "phys", 3.5, 22.0),
		_art_entry(lib_arts, "answering-peal", "Answering Peal", "thunder", "thunder", 3.0, 24.0),
		_art_entry(lib_arts, "a-thousand-washings", "A Thousand Washings", "water", "water", 5.0, 30.0),
		_art_entry(lib_arts, "a-branch-in-spring", "A Branch in Spring", "wood", "wood", 5.0, 26.0),
	]
	var arts_b: Array = [
		_art_entry(lib_arts, "black-frost-seal", "Black Frost Seal", "ice", "ice", 4.5, 26.0),
		_art_entry(lib_arts, "aftershock-slam", "Aftershock Slam", "earth", "earth", 6.0, 34.0),
		_art_entry(lib_arts, "ambush-talisman", "Ambush Talisman", "metal", "phys", 4.0, 20.0),
		_art_entry(lib_arts, "anchor-drop", "Anchor Drop", "water", "water", 5.0, 28.0),
	]

	var is_blind: bool = mode == "blind"
	var is_trib: bool = mode == "tribulation"

	var diag_a: Dictionary = _build_diagram_view(gd, "ngu_hanh", 0.5 if is_blind else 1.0, not is_blind, arts_a)
	# Use quy_giap (has "?" conditional polarity node!) in blind mode and tu_tuong in normal mode
	var diag_b_id: String = "quy_giap" if is_blind else "tu_tuong"
	var diag_b: Dictionary = _build_diagram_view(gd, diag_b_id, 0.5 if is_blind else 0.7, false, arts_b)
	if is_blind:
		# Ensure Foe B clearly displays "?" nodes in Blind mode
		for nd in Array(diag_b.nodes):
			if int(nd.n) in [2, 4]:
				nd["polarity"] = "?"

	var comps_a: Array = [] if is_blind else [
		{
			"id": "comp_crane",
			"name": "Thanh Hạc",
			"kind": "beast",
			"role": "Spirit Beast · Striker",
			"dtype": "wind",
			"interval": 2.4,
			"cd": 2.4,
			"dmg": 62.0,
			"count": 1,
			"icon": "res://assets/portraits/beasts/family_crane_raptor.webp",
		},
		{
			"id": "comp_tiger",
			"name": "Bạch Hổ",
			"kind": "beast",
			"role": "Spirit Beast · Vanguard",
			"dtype": "metal",
			"interval": 3.0,
			"cd": 3.0,
			"dmg": 78.0,
			"count": 1,
			"icon": "res://assets/portraits/beasts/family_lynx_tiger.webp",
		},
		{
			"id": "comp_thiet_khai",
			"name": "Thiết Khải Trùng",
			"kind": "swarm",
			"role": "Insect Swarm",
			"dtype": "phys",
			"interval": 1.8,
			"cd": 1.8,
			"dmg": 34.0,
			"count": 120,
			"icon": "res://assets/icons/insects/thiet_khai.png",
		},
		{
			"id": "comp_bich_doc",
			"name": "Bích Độc Trùng",
			"kind": "swarm",
			"role": "Insect Swarm",
			"dtype": "wood",
			"interval": 2.2,
			"cd": 2.2,
			"dmg": 28.0,
			"count": 85,
			"icon": "res://assets/icons/insects/bich_doc.png",
		},
	]
	var comps_b: Array = [] if is_blind else [
		{
			"id": "comp_wolf",
			"name": "Huyền Lang",
			"kind": "beast",
			"role": "Spirit Beast",
			"dtype": "dark",
			"interval": 2.6,
			"cd": 2.6,
			"dmg": 58.0,
			"count": 1,
			"icon": "res://assets/portraits/beasts/family_wolf_hound.webp",
		},
		{
			"id": "comp_han_tam",
			"name": "Hàn Tàm",
			"kind": "swarm",
			"role": "Insect Swarm",
			"dtype": "ice",
			"interval": 2.0,
			"cd": 2.0,
			"dmg": 30.0,
			"count": 90,
			"icon": "res://assets/icons/insects/han_tam.png",
		},
	]

	var wards_a: Array = [
		{"id": "black_tortoise_shell", "model": "shield", "cost": 35.0, "drain": 4.0, "cooldown": 10.0, "up": 6.0, "shield": 320.0, "block": 18.0},
		{"id": "clear_heart_ward", "model": "resist", "cost": 22.0, "drain": 2.5, "cooldown": 8.0, "up": 5.0, "shield": 140.0, "block": 12.0},
	]
	var wards_b: Array = [
		{"id": "fire_shunning_veil", "model": "resist", "cost": 30.0, "drain": 3.0, "cooldown": 9.0, "up": 5.0, "shield": 260.0, "block": 14.0},
	]

	var talismans_a: Array = [
		{"template": "kim_cuong", "name": "Kim Cương Phù", "tier": 2, "remaining": 2, "uses": 2, "element": "metal", "icon": "items/talisman_canh_kim_phu.png"},
		{"template": "hoa_cau", "name": "Hỏa Cầu Phù", "tier": 2, "remaining": 3, "uses": 3, "element": "fire", "icon": "items/talisman_hoa_cau.png"},
	]
	var talismans_b: Array = [
		{"template": "doc_sat_phu", "name": "Độc Sát Phù", "tier": 2, "remaining": 2, "uses": 2, "element": "wood", "icon": "items/talisman_doc_sat_phu.png"},
	]

	var pb_a: Dictionary = {
		"item_id": "pb_cuu_tieu",
		"name": "Cửu Tiêu Lôi Phù Bảo",
		"tier": 3,
		"owner_realm": 2,
		"charges": 2 if is_trib else 3,
		"start_charges": 2 if is_trib else 3,
		"run_pb_charges": 2 if is_trib else 3,
		"max_charges": 3,
		"gap": 1,
		"armed": not is_blind,
	}

	var rows: Array = []
	var hp_a: float = 1650.0
	var qi_a: float = 520.0
	var hp_b: float = 1580.0
	var qi_b: float = 480.0
	rows.append(_row("pulse", 0, "A", "", [hp_a, qi_a]))
	rows.append(_row("pulse", 0, "B", "", [hp_b, qi_b]))

	# Active buffs / debuffs / statuses lasting across t=12000ms
	rows.append(_row("stacks", 2000, "A", "fire", [4.0, 18500.0, 1.0], "A"))
	rows.append(_row("stacks", 3000, "A", "metal", [3.0, 19000.0, 1.0], "A"))
	rows.append(_row("stacks", 4000, "A", "thunder", [2.0, 18500.0, 1.0], "A"))
	rows.append(_row("stacks", 3500, "B", "ice", [3.0, 18000.0, 0.0], "A"))
	rows.append(_row("stacks", 5000, "B", "wood", [2.0, 17500.0, 0.0], "A"))
	rows.append(_row("stacks", 2500, "B", "water", [3.0, 18500.0, 1.0], "B"))
	rows.append(_row("stacks", 4500, "B", "earth", [2.0, 18000.0, 1.0], "B"))
	rows.append(_row("stacks", 3000, "A", "fire", [5.0, 19500.0, 0.0], "B"))
	rows.append(_row("stacks", 5500, "A", "thunder", [3.0, 19000.0, 0.0], "B"))

	rows.append(_row("status", 4500, "B", "bleed", [2.0, 18500.0], "A"))
	rows.append(_row("status", 6000, "B", "qi_disruption", [1.0, 17000.0], "A"))
	rows.append(_row("status", 5000, "A", "exposed", [2.0, 19000.0], "B"))
	rows.append(_row("status", 7000, "A", "leaking_ward", [1.0, 18500.0], "B"))

	for sec in range(1, 21):
		var t_ms: int = sec * 1000
		if sec % 4 == 0:
			qi_a = maxf(60.0, qi_a - 28.0)
			var dealt_a: float = 165.0
			hp_b = maxf(0.0, hp_b - dealt_a)
			rows.append(_row("art", t_ms, "A", "ash-feather-gale", [28.0, hp_a, qi_a]))
			rows.append(_row("hit", t_ms, "A", "ash-feather-gale", [210.0, dealt_a, hp_b, qi_b, hp_a, qi_a]))
			rows.append(_row("feed", t_ms + 50, "A", "", [0, 1, 600]))
		if sec % 3 == 0:
			qi_a = maxf(50.0, qi_a - 24.0)
			var dealt_th: float = 115.0
			hp_b = maxf(0.0, hp_b - dealt_th)
			rows.append(_row("art", t_ms + 120, "A", "answering-peal", [24.0, hp_a, qi_a]))
			rows.append(_row("hit", t_ms + 120, "A", "answering-peal", [145.0, dealt_th, hp_b, qi_b, hp_a, qi_a]))
		if sec >= 6:
			qi_b = 14.0
		if sec % 5 == 0:
			if sec < 6:
				qi_b = maxf(40.0, qi_b - 26.0)
			var dealt_b: float = 110.0
			hp_a = maxf(180.0, hp_a - dealt_b)
			rows.append(_row("art", t_ms + 250, "B", "black-frost-seal", [26.0, hp_b, qi_b]))
			rows.append(_row("hit", t_ms + 250, "B", "black-frost-seal", [148.0, dealt_b, hp_a, qi_a, hp_b, qi_b]))
		if sec == 7 or sec == 14:
			var dealt_t: float = 95.0
			hp_b = maxf(0.0, hp_b - dealt_t)
			rows.append(_row("talisman", t_ms + 300, "A", "hoa_cau", [dealt_t]))
			rows.append(_row("tick", t_ms + 400, "A", "burn", [68.0, 56.0, hp_b, qi_b], "B"))
		if sec == 5 or sec == 13:
			# Second Fire-aligned art strike so top_source != whole Fire share (ensures all 3 Result reasons render)
			var dealt_f2: float = 125.0
			hp_b = maxf(0.0, hp_b - dealt_f2)
			rows.append(_row("hit", t_ms + 360, "A", "a-branch-in-spring", [155.0, dealt_f2, hp_b, qi_b, hp_a, qi_a]))
		if not is_blind and (sec == 6 or sec == 11 or sec == 16):
			var cdmg: float = 54.0
			hp_b = maxf(0.0, hp_b - cdmg)
			rows.append(_row("hit", t_ms + 450, "A", "comp_crane", [66.0, cdmg, hp_b, qi_b, hp_a, qi_a], "B", "companion"))
		if sec == 11:
			rows.append(_row("empower", 11400, "A", "answering-cut", []))
			rows.append(_row("step", 11500, "A", "answering-cut", [2]))
			# Recent hit & feed right before 12000ms so mid-fight visuals pop cleanly
			hp_b = maxf(40.0, hp_b - 138.0)
			rows.append(_row("art", 11650, "A", "answering-cut", [22.0, hp_a, qi_a]))
			rows.append(_row("hit", 11650, "A", "answering-cut", [175.0, 138.0, hp_b, qi_b, hp_a, qi_a]))
			rows.append(_row("feed", 11750, "A", "", [1, 2, 700]))
		qi_a = minf(520.0, qi_a + 18.0)
		qi_b = 14.0 if sec >= 6 else minf(480.0, qi_b + 14.0)
		rows.append(_row("pulse", t_ms + 800, "A", "", [hp_a, qi_a]))
		rows.append(_row("pulse", t_ms + 800, "B", "", [hp_b, qi_b]))

	# Finishing strike at 20000ms
	hp_b = 0.0
	rows.append(_row("art", 20000, "A", "ash-feather-gale", [28.0, hp_a, qi_a]))
	rows.append(_row("hit", 20000, "A", "ash-feather-gale", [240.0, 195.0, 0.0, qi_b, hp_a, qi_a]))
	rows.append(_row("down", 20000, "B", "", []))

	var fight := {
		"ok": true,
		"winner": "A",
		"ending": "knockout",
		"seconds": 20.0,
		"blind": is_blind,
		"is_tribulation": is_trib,
		"tribulation_wave": 2 if is_trib else 0,
		"tribulation_wave_count": 3 if is_trib else 0,
		"place_continent_id": 1,
		"region_id": "east_jade",
		"talisman_usages": [
			{"template": "hoa_cau", "name": "Hỏa Cầu Phù", "fired": 2, "preserved": 1},
			{"template": "kim_cuong", "name": "Kim Cương Phù", "fired": 1, "preserved": 0},
		],
		"phu_bao_charges_used": 1,
		"blood_essence_hp_paid": 85.0,
		"talisman_non_fire_reasons": {
			"than_hanh": "guard_false",
		},
		"a": {
			"name": "An Lãnh Phong",
			"realm": "Kết Đan · Trung Kỳ",
			"roots": "Hỏa · Kim · Lôi",
			"roots_grade": "Triple Root",
			"sect_name": "Thiên Xu Kiếm Tông",
			"portrait": {"cast": "an_lanh_phong", "realm": 2, "age": 42, "sex": "m"},
			"arts": arts_a,
			"diagram": diag_a,
			"wards": wards_a,
			"shields": [{"size": 460.0, "body": false}],
			"body_shield": 0.18,
			"block": 0.24,
			"evade": 0.16,
			"crit": 0.28,
			"reserved": 64.0,
			"companions": comps_a,
			"slotted_combat": talismans_a,
			"slotted_phu_bao": pb_a,
			"effect_info": {},
			"sheet": {"ward_pts": 460.0, "ward_layer": 2, "drain": 6.5, "crit_mult": 1.75, "hregen": 12.0},
		},
		"b": {
			"name": "Thiên Kiếp Lôi Sứ" if is_trib else "An Chiêu Nguyệt",
			"realm": "Nguyên Anh · Sơ Kỳ" if is_trib else "Kết Đan · Hậu Kỳ",
			"roots": "Lôi · Âm" if is_trib else "Băng · Thổ",
			"roots_grade": "Dual Root",
			"sect_name": "Cửu Tiêu Kiếp Vân" if is_trib else "Băng Tâm Cốc",
			"portrait": {"cast": "an_thinh_tuyet" if is_trib else "an_chieu_nguyet", "realm": 2, "age": 38, "sex": "f"},
			"arts": arts_b,
			"diagram": diag_b,
			"wards": wards_b,
			"shields": [{"size": 260.0, "body": false}],
			"body_shield": 0.12,
			"block": 0.18,
			"evade": 0.14,
			"crit": 0.20,
			"reserved": 42.0,
			"companions": comps_b,
			"slotted_combat": talismans_b,
			"slotted_phu_bao": {},
			"effect_info": {},
			"sheet": {"ward_pts": 260.0, "ward_layer": 1, "drain": 3.0, "crit_mult": 1.60, "hregen": 8.0},
		},
		"rows": rows,
	}
	return fight


func _run() -> void:
	var res_arg: String = _arg_value("--res=", "1080")
	var vp: Vector2 = Vector2(1280, 720) if res_arg == "720" else Vector2(1920, 1080)

	var gd: GameData = GameData.load_from("res://assets/data")
	var hud: Dictionary = gd.file("ui_hud")
	var l10n_cfg: Dictionary = gd.file("l10n_config")
	var loc := Loc.new(l10n_cfg, null, Loc.DEFAULT_CATALOG_DIR, Loc.DEFAULT_OVERLAY_ROOT, gd)
	loc.set_locale("en")
	HudReadouts.set_active_loc(loc)

	var tcfg: Dictionary = hud.get("theme", {})
	var paper: Dictionary = RosewoodTheme.build(tcfg, {}, "paper")
	LinkStyle.set_fonts(paper.fonts.strong, paper.fonts.italics)
	LinkStyle.configure(hud.get("link_styles", {}))

	var tips := TooltipLayer.new()
	tips.theme = paper.theme
	tips.configure(hud.get("tooltips", {}))

	var fs := FightScreen.new()
	fs.loc = loc
	fs.set_anchors_preset(Control.PRESET_FULL_RECT)
	fs.apply_theme(
		paper.theme,
		str(tcfg.get("wood_texture", "")),
		str(hud.get("topbar", {}).get("strip", ""))
	)
	var fcfg: Dictionary = Dictionary(hud.get("fight_screen", {})).duplicate(true)
	fcfg["engine_rules"] = GameQuery.combat_engine_rules(gd)
	fs.configure(fcfg)

	root.add_child(fs)
	root.add_child(tips)
	await _frames(4)

	var fight_normal: Dictionary = _build_sample_fight(gd, "normal")

	if res_arg == "1080":
		# 1. fight_1080p_en_normal.png
		loc.set_locale("en")
		fs.set_show_formation_diagram(true)
		fs.open_fight(fight_normal, "Foreseen Spar")
		fs._seek(12000.0)
		fs.set_log_open(false)
		await _save_shot("fight_1080p_en_normal.png")

		# 2. fight_1080p_vi_normal.png
		loc.set_locale("vi")
		fs.refresh_locale()
		fs._situation.text = "Tỷ thí · Tiên liệu"
		fs._seek(12000.0)
		fs.set_log_open(false)
		await _save_shot("fight_1080p_vi_normal.png")

		# 3. fight_1080p_en_diagram_off.png
		loc.set_locale("en")
		fs.refresh_locale()
		fs._situation.text = "Foreseen Spar"
		fs.set_show_formation_diagram(false)
		fs._seek(12000.0)
		fs.set_log_open(false)
		await _save_shot("fight_1080p_en_diagram_off.png")

		# 4. fight_1080p_en_log_drawer.png (ended so Post-Fight Talismans Used is visible!)
		fs.set_show_formation_diagram(true)
		fs._skip()
		fs.set_log_open(true)
		await _save_shot("fight_1080p_en_log_drawer.png")

		# 5. fight_1080p_en_tribulation.png
		var fight_trib: Dictionary = _build_sample_fight(gd, "tribulation")
		fs.open_fight(fight_trib, "Heavenly Tribulation")
		fs.set_show_formation_diagram(true)
		fs._seek(12000.0)
		fs.set_log_open(false)
		await _save_shot("fight_1080p_en_tribulation.png")

		# 6. fight_1080p_en_result_banner.png
		fs.open_fight(fight_normal, "Foreseen Spar")
		fs.set_show_formation_diagram(true)
		fs._skip()
		fs.set_log_open(false)
		await _save_shot("fight_1080p_en_result_banner.png")
	else:
		# 7. fight_720p_en_normal.png
		loc.set_locale("en")
		fs.set_show_formation_diagram(true)
		fs.open_fight(fight_normal, "Foreseen Spar")
		fs._seek(12000.0)
		fs.set_log_open(false)
		await _save_shot("fight_720p_en_normal.png")

		# 8. fight_720p_vi_blind.png
		loc.set_locale("vi")
		fs.refresh_locale()
		var fight_blind: Dictionary = _build_sample_fight(gd, "blind")
		fs.open_fight(fight_blind, "Bất ngờ · Gặp địch")
		fs.set_show_formation_diagram(true)
		fs._seek(12000.0)
		fs.set_log_open(false)
		await _save_shot("fight_720p_vi_blind.png")

		# 9. fight_720p_en_log_drawer.png (LogDrawer open + HitBreakdownPanel open!)
		loc.set_locale("en")
		fs.refresh_locale()
		fs.open_fight(fight_normal, "Foreseen Spar")
		fs.set_show_formation_diagram(true)
		fs._skip()
		fs.set_log_open(true)
		fs.open_hit_breakdown({
			"kind": "hit",
			"from": "A",
			"side": "B",
			"art_id": "ash-feather-gale",
			"art": "ash-feather-gale",
			"t_ms": 12000,
			"raw": 240.0,
			"ward_sh": 45.0,
			"body": 28.0,
			"hp": 142.0,
			"drain": 14.0,
			"values": [240.0, 142.0, 412.0, 290.0, 1410.0, 380.0],
		})
		await _save_shot("fight_720p_en_log_drawer.png")

		# 10. fight_720p_en_diagram_off.png
		fs.close_hit_breakdown()
		fs.set_log_open(false)
		fs.set_show_formation_diagram(false)
		fs._seek(12000.0)
		await _save_shot("fight_720p_en_diagram_off.png")

	quit(0)
