extends SceneTree
## Sprint 5 — Lane B Live Combat HUD Telegraphs QA Screenshot Capture (`E12, E14, E15, E16`).
##
## Renders FightScreen at 1920x1080 and 1280x720 showcasing all 4 Tier 4 live telegraphs:
##   - E12: Calibrated HP/Qi threshold notches + Armed (Side A) & Shattered (Side B) 1-HP Death-Refusal pips
##   - E14: 7-Star Dipper constellation (5/7), Empower Ready reticle, pulsing gold pre-cashout pips (3/4 Ice, 8/9 Fold, 6/8 Tolls)
##   - E15: Jade Composed Stillness Halo around portrait, Coexisting Dual-Stance banner, [FUSE]/[WALL] & [HELD REST +35% DR] pills
##   - E16: Parallel Indigo Soul Integrity bar with min(HP%, Soul%) parity notches & Ward-Intent icons (Canopy/Reflect/Drain/Reserved)
##
## Usage:
##   "C:/Godot/Godot_v4.7.1-stable_win64_console.exe" --windowed --resolution 1920x1080 --path . -s tools/qa/capture_sprint5_combat_hud.gd -- --res=1080
##   "C:/Godot/Godot_v4.7.1-stable_win64_console.exe" --windowed --resolution 1280x720  --path . -s tools/qa/capture_sprint5_combat_hud.gd -- --res=720

const OUT_DIR := "res://production/qa/evidence/sprint5"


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
	await _frames(5)
	await RenderingServer.frame_post_draw
	var abs_out: String = ProjectSettings.globalize_path(OUT_DIR.path_join(filename))
	DirAccess.make_dir_recursive_absolute(abs_out.get_base_dir())
	var img: Image = root.get_viewport().get_texture().get_image()
	var err: Error = img.save_png(abs_out)
	print("SPRINT5_HUD_SHOT %s -> %s (%dx%d, err=%d)" % [filename, abs_out, img.get_width(), img.get_height(), int(err)])


static func _row(kind: String, t_ms: int, side: String, art: String = "", values: Array = [], other: String = "", hit_kind: String = "") -> Dictionary:
	return {"kind": kind, "t_ms": t_ms, "side": side, "other": other, "art": art, "hit_kind": hit_kind, "values": values}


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
			"words": "+14% Damage" if str(nd.get("polarity", "+")) == "+" else "-12% Linh Lực cost",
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
		if l_v is Dictionary:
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


func _art_entry(lib_arts: Dictionary, art_id: String, fallback_name: String, el: String, dtype: String, cd: float, cost: float, soul_pct: float = 0.0) -> Dictionary:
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
		"soul_pct": soul_pct,
	}


func _build_telegraph_showcase_fight(gd: GameData) -> Dictionary:
	var lib_arts: Dictionary = Dictionary(gd.file("combat_library").get("arts", {}))
	var arts_a: Array = [
		_art_entry(lib_arts, "the-handle-points-east", "The Handle Points East", "metal", "phys", 4.0, 26.0),
		_art_entry(lib_arts, "third-price", "Third Price", "soul", "soul", 4.5, 30.0, 0.16),
		_art_entry(lib_arts, "rooted-form", "Rooted Form", "wood", "wood", 6.0, 18.0),
		_art_entry(lib_arts, "bark-closes", "Bark Closes", "wood", "wood", 6.0, 18.0),
		_art_entry(lib_arts, "bind-the-flame", "Bind the Flame", "fire", "fire", 5.0, 22.0),
		_art_entry(lib_arts, "brimming-cup", "Brimming Cup", "water", "water", 4.5, 24.0),
	]
	var arts_b: Array = [
		_art_entry(lib_arts, "black-frost-seal", "Black Frost Seal", "ice", "ice", 4.5, 26.0),
		_art_entry(lib_arts, "the-held-rest", "The Held Rest", "metal", "phys", 5.0, 16.0),
		_art_entry(lib_arts, "assay", "Assay", "metal", "phys", 4.0, 20.0),
		_art_entry(lib_arts, "bind-the-flame", "Bind the Flame", "fire", "fire", 5.0, 22.0),
	]

	var diag_a: Dictionary = _build_diagram_view(gd, "ngu_hanh", 1.0, true, arts_a)
	var diag_b: Dictionary = _build_diagram_view(gd, "tu_tuong", 0.75, false, arts_b)

	var wards_a: Array = [
		{"id": "s2a-a6-spirit-parasol-canopy", "name": "Spirit-Parasol Canopy", "model": "cast", "cost": 32.0, "drain": 0.0, "cooldown": 4.0, "up": 3.0, "shield": 220.0, "block": 0.0},
		{"id": "s2a-a3-counter-thorns-shell", "name": "Counter-Thorns Barrier", "model": "per_hit", "cost": 10.0, "drain": 0.0, "cooldown": 0.0, "up": 0.0, "shield": 140.0, "block": 12.0},
		{"id": "s2a-a11-blood-ward", "name": "Blood-Debt Ward", "model": "cast", "cost": 34.0, "drain": 0.0, "cooldown": 4.0, "up": 3.0, "shield": 160.0, "block": 0.0},
	]
	var wards_b: Array = [
		{"id": "s2a-a1-pear-blossom-ward", "name": "Pear-Blossom Frost Veil", "model": "drain", "cost": 0.0, "drain": 4.2, "cooldown": 0.0, "up": 0.0, "shield": 260.0, "block": 0.0},
		{"id": "s2a-a4-cornerstone-reserved-ward", "name": "Cornerstone Formation Ward", "model": "reserved", "cost": 0.0, "drain": 0.0, "cooldown": 0.0, "up": 0.0, "shield": 280.0, "block": 24.0},
	]

	var rows: Array = [
		_row("pulse", 0, "A", "", [1650.0, 520.0]),
		_row("pulse", 0, "B", "", [1580.0, 480.0]),
		_row("art", 1500, "A", "rooted-form", [18.0, 1650.0, 502.0]),
		_row("effect", 2400, "A", "bind-the-flame-fuse", []),
		_row("effect", 2500, "B", "bind-the-flame-wall", []),
		_row("meter", 3500, "A", "handle", [5.0]),
		_row("meter", 3600, "A", "ice", [3.0]),
		_row("meter", 3700, "A", "fold", [8.0]),
		_row("meter", 3800, "B", "tolls", [7.0]),
		_row("empower", 4000, "A", "third-price", []),
		_row("effect", 4200, "B", "assay-none-crit", []),
		_row("stacks", 4500, "A", "wood", [3.0, 14000.0, 1.0], "A"),
		_row("stacks", 4600, "B", "ice", [3.0, 14000.0, 0.0], "A"),
		_row("soul", 5000, "A", "third-price", [560.0, 45.0, 1180.0, 420.0], "B"),
		_row("hit", 5200, "B", "black-frost-seal", [240.0, 195.0, 1320.0, 440.0, 1180.0, 420.0]),
		_row("art", 5400, "A", "bark-closes", [18.0, 1320.0, 422.0]),
		_row("effect", 6000, "B", "eff:Grave-Silk Shroud", []),
		_row("art", 6400, "B", "the-held-rest", [16.0, 1160.0, 392.0]),
		_row("pulse", 6800, "A", "", [1320.0, 448.0]),
		_row("pulse", 6800, "B", "", [1160.0, 398.0]),
		_row("down", 14000, "B", "", []),
	]

	return {
		"ok": true,
		"winner": "A",
		"ending": "knockout",
		"seconds": 14.0,
		"blind": false,
		"is_tribulation": false,
		"place_continent_id": 1,
		"region_id": "east_jade",
		"a": {
			"name": "An Lãnh Phong",
			"realm": "Kết Đan · Trung Kỳ",
			"roots": "Kim · Mộc · Hỏa",
			"roots_grade": "Triple Root",
			"sect_name": "Thiên Xu Kiếm Tông",
			"portrait": {"cast": "an_lanh_phong", "realm": 2, "age": 42, "sex": "m"},
			"has_soul_art": true,
			"arts": arts_a,
			"diagram": diag_a,
			"wards": wards_a,
			"shields": [{"size": 520.0, "body": false}],
			"body_shield": 0.16,
			"block": 0.24,
			"evade": 0.16,
			"crit": 0.28,
			"reserved": 48.0,
			"companions": [],
			"slotted_combat": [],
			"slotted_phu_bao": {},
			"effect_info": {
				"Blood-Debt Last Breath": {"name": "Blood-Debt Last Breath", "rule": "Refuse down once at 1 HP."},
			},
			"sheet": {"ward_pts": 520.0, "ward_layer": 2, "drain": 4.0, "crit_mult": 1.75, "hregen": 12.0},
		},
		"b": {
			"name": "An Chiêu Nguyệt",
			"realm": "Kết Đan · Hậu Kỳ",
			"roots": "Băng · Thổ",
			"roots_grade": "Dual Root",
			"sect_name": "Băng Tâm Cốc",
			"portrait": {"cast": "an_chieu_nguyet", "realm": 2, "age": 38, "sex": "f"},
			"arts": arts_b,
			"diagram": diag_b,
			"wards": wards_b,
			"shields": [{"size": 540.0, "body": false}],
			"body_shield": 0.12,
			"block": 0.20,
			"evade": 0.14,
			"crit": 0.22,
			"reserved": 44.0,
			"companions": [],
			"slotted_combat": [],
			"slotted_phu_bao": {},
			"effect_info": {
				"eff:Grave-Silk Shroud": {"name": "Grave-Silk Shroud", "rule": "Refuse down once at 1 HP."},
				"hanging-bells-array": {"name": "Hanging Bells Array", "rule": "Bell thresholds at 75%, 50%, 25% HP."},
			},
			"sheet": {"ward_pts": 540.0, "ward_layer": 2, "drain": 4.2, "crit_mult": 1.65, "hregen": 8.0},
		},
		"rows": rows,
	}


func _run() -> void:
	var res_arg: String = _arg_value("--res=", "1080")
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
	fs.configure(fcfg, gd)

	root.add_child(fs)
	root.add_child(tips)
	await _frames(4)

	var vfx: FightVfxLayer = fs.vfx_layer()
	vfx.set_process(false)

	var fight_data: Dictionary = _build_telegraph_showcase_fight(gd)
	fs.set_show_formation_diagram(true)
	fs.open_fight(fight_data, "Foreseen Spar · Live Telegraphs")
	fs.set_log_open(false)
	fs.set_reduced_motion(false)
	# Seek to t=7000ms: Side A has Composed Halo + Coexisting Stances + [FUSE] + Dipper 5/7 + Empower Ready + 3/4 Ice + 8/9 Fold + Armed 1-HP pip + Canopy/Reflect Wards;
	# Side B has Bells HP notches + Shattered 1-HP pip + Soul Integrity parity drop + [WALL] + [HELD REST +35% DR] + 6/8 Tolls + Drain/Reserved Wards!
	fs._seek(7000.0)
	vfx.clear_transient()
	vfx.sync_ward_state("A", "s2a-a6-spirit-parasol-canopy", 0.78, true)
	vfx.sync_ward_state("B", "s2a-a1-pear-blossom-ward", 0.64, true)
	await _frames(4)

	var fname: String = "combat_hud_1080p.png" if res_arg == "1080" else "combat_hud_720p.png"
	print("TELEGRAPH_SUMMARY_A:", JSON.stringify(fs.hud_telegraph_state("A")))
	print("TELEGRAPH_SUMMARY_B:", JSON.stringify(fs.hud_telegraph_state("B")))
	await _save_shot(fname)
	quit(0)
