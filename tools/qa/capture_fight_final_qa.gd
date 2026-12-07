extends SceneTree
## Phase 5B Final Live Evidence Capture (Option 1 Ink & Physical Choreography + HD Domain Backgrounds).
##
## Loads 100% real installed assets/data/vfx_recipes.json, assets/data/sfx_recipes.json,
## and assets/vfx/masks/domains/*.webp via GameData.load_from("res://assets/data")
## with ZERO staging overrides from build/.
##
## Usage (run from worktree root):
##   "C:/Godot/Godot_v4.7.1-stable_win64_console.exe" --windowed --resolution 1920x1080 --path . -s tools/qa/capture_fight_final_qa.gd -- --res=1080
##   "C:/Godot/Godot_v4.7.1-stable_win64_console.exe" --windowed --resolution 1280x720  --path . -s tools/qa/capture_fight_final_qa.gd -- --res=720

const OUT_DIR := "res://production/qa/evidence/fight-rework"
const WARD_TORTOISE := "Black Tortoise Shell (Huyền Quy Giáp)"
const WARD_GOLDEN_BELL := "Golden Bell (Kim Chung Tráo)"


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
	await _frames(4)
	await RenderingServer.frame_post_draw
	var abs_out: String = ProjectSettings.globalize_path(OUT_DIR.path_join(filename))
	DirAccess.make_dir_recursive_absolute(abs_out.get_base_dir())
	var img: Image = root.get_viewport().get_texture().get_image()
	var err: Error = img.save_png(abs_out)
	print("FINAL_QA_SHOT %s -> %s (%dx%d, err=%d)" % [filename, abs_out, img.get_width(), img.get_height(), int(err)])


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


func _build_sample_fight(gd: GameData) -> Dictionary:
	var lib_arts: Dictionary = Dictionary(gd.file("combat_library").get("arts", {}))
	var arts_a: Array = [
		_art_entry(lib_arts, "ash-feather-gale", "Ash-Feather Gale", "fire", "fire", 4.0, 28.0),
		_art_entry(lib_arts, "blade-thousand-cut-return", "Thousand-Cut Return", "metal", "phys", 4.5, 32.0),
		_art_entry(lib_arts, "eclipse-heaven-light-slash", "Eclipse Heaven-Light Slash", "dark", "dark", 5.5, 36.0),
		_art_entry(lib_arts, "body-flesh-seal-slam", "Flesh-Seal Slam", "phys", "phys", 3.5, 24.0),
		_art_entry(lib_arts, "a-branch-in-spring", "A Branch in Spring", "wood", "wood", 5.0, 26.0),
	]
	var arts_b: Array = [
		_art_entry(lib_arts, "black-frost-seal", "Black Frost Seal", "ice", "ice", 4.5, 26.0),
		_art_entry(lib_arts, "aftershock-slam", "Aftershock Slam", "earth", "earth", 6.0, 34.0),
		_art_entry(lib_arts, "ambush-talisman", "Ambush Talisman", "metal", "phys", 4.0, 20.0),
		_art_entry(lib_arts, "anchor-drop", "Anchor Drop", "water", "water", 5.0, 28.0),
	]

	var diag_a: Dictionary = _build_diagram_view(gd, "ngu_hanh", 1.0, true, arts_a)
	var diag_b: Dictionary = _build_diagram_view(gd, "tu_tuong", 0.75, false, arts_b)

	var comps_a: Array = [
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
	]
	var comps_b: Array = [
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
	]

	var wards_a: Array = [
		{"id": WARD_TORTOISE, "model": "shield", "cost": 35.0, "drain": 4.0, "cooldown": 10.0, "up": 6.0, "shield": 320.0, "block": 18.0},
	]
	var wards_b: Array = [
		{"id": WARD_GOLDEN_BELL, "model": "shield", "cost": 30.0, "drain": 3.0, "cooldown": 9.0, "up": 5.0, "shield": 260.0, "block": 16.0},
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
		"charges": 3,
		"start_charges": 3,
		"run_pb_charges": 3,
		"max_charges": 3,
		"gap": 1,
		"armed": true,
	}

	var rows: Array = []
	var hp_a: float = 1650.0
	var qi_a: float = 520.0
	var hp_b: float = 1580.0
	var qi_b: float = 480.0
	rows.append(_row("pulse", 0, "A", "", [hp_a, qi_a]))
	rows.append(_row("pulse", 0, "B", "", [hp_b, qi_b]))

	rows.append(_row("stacks", 2000, "A", "fire", [4.0, 18500.0, 1.0], "A"))
	rows.append(_row("stacks", 3000, "A", "metal", [3.0, 19000.0, 1.0], "A"))
	rows.append(_row("stacks", 3500, "B", "ice", [3.0, 18000.0, 0.0], "A"))
	rows.append(_row("stacks", 2500, "B", "water", [3.0, 18500.0, 1.0], "B"))
	rows.append(_row("status", 4500, "B", "bleed", [2.0, 18500.0], "A"))
	rows.append(_row("status", 5000, "A", "exposed", [2.0, 19000.0], "B"))

	for sec in range(1, 21):
		var t_ms: int = sec * 1000
		if sec % 4 == 0:
			qi_a = maxf(90.0, qi_a - 28.0)
			var dealt_a: float = 165.0
			hp_b = maxf(140.0, hp_b - dealt_a)
			rows.append(_row("art", t_ms, "A", "ash-feather-gale", [28.0, hp_a, qi_a]))
			rows.append(_row("hit", t_ms, "A", "ash-feather-gale", [210.0, dealt_a, hp_b, qi_b, hp_a, qi_a]))
		if sec % 5 == 0:
			qi_b = maxf(80.0, qi_b - 26.0)
			var dealt_b: float = 110.0
			hp_a = maxf(280.0, hp_a - dealt_b)
			rows.append(_row("art", t_ms + 250, "B", "black-frost-seal", [26.0, hp_b, qi_b]))
			rows.append(_row("hit", t_ms + 250, "B", "black-frost-seal", [148.0, dealt_b, hp_a, qi_a, hp_b, qi_b]))
		if sec == 11:
			# Fresh hits right before t=11860ms so lifted floating damage numbers sit crisply above UnitInfoScrim.
			hp_b = maxf(220.0, hp_b - 248.0)
			rows.append(_row("art", 11650, "A", "ash-feather-gale", [28.0, hp_a, qi_a]))
			rows.append(_row("hit", 11650, "A", "ash-feather-gale", [310.0, 248.0, hp_b, qi_b, hp_a, qi_a]))
			rows.append(_row("tick", 11720, "A", "burn", [74.0, 62.0, hp_b, qi_b], "B"))
			hp_a = maxf(320.0, hp_a - 118.0)
			rows.append(_row("hit", 11700, "B", "black-frost-seal", [156.0, 118.0, hp_a, qi_a, hp_b, qi_b]))
		qi_a = minf(520.0, qi_a + 18.0)
		qi_b = minf(480.0, qi_b + 16.0)
		rows.append(_row("pulse", t_ms + 800, "A", "", [hp_a, qi_a]))
		rows.append(_row("pulse", t_ms + 800, "B", "", [hp_b, qi_b]))

	rows.append(_row("down", 20000, "B", "", []))

	return {
		"ok": true,
		"winner": "A",
		"ending": "knockout",
		"seconds": 20.0,
		"blind": false,
		"is_tribulation": false,
		"tribulation_wave": 0,
		"tribulation_wave_count": 0,
		"place_continent_id": 1,
		"region_id": "east_jade",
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
			"name": "An Chiêu Nguyệt",
			"realm": "Kết Đan · Hậu Kỳ",
			"roots": "Băng · Thổ",
			"roots_grade": "Dual Root",
			"sect_name": "Băng Tâm Cốc",
			"portrait": {"cast": "an_chieu_nguyet", "realm": 2, "age": 38, "sex": "f"},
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


func _slot_global_center(fs: FightScreen, side: String, idx: int = 0) -> Vector2:
	if fs._cols.has(side):
		var slots: Array = Array(fs._cols[side].get("slots", []))
		if idx < slots.size() and slots[idx] is Control:
			var ctl: Control = slots[idx] as Control
			if is_instance_valid(ctl) and ctl.is_inside_tree():
				var r: Rect2 = ctl.get_global_rect()
				if r.size.x > 1.0 and r.size.y > 1.0:
					return r.get_center()
	return Vector2(220.0, 560.0)


func _verify_real_domains(vfx: FightVfxLayer, tag: String) -> void:
	var real_count: int = 0
	var staging_count: int = 0
	var fallback_count: int = 0
	for k in vfx._domain_cache.keys():
		var ks: String = str(k)
		var tex: Texture2D = vfx._domain_cache[k] as Texture2D
		var sz: Vector2 = tex.get_size() if tex != null else Vector2.ZERO
		if ks.contains("build/"):
			staging_count += 1
			print("FINAL_QA_DOMAIN_STAGING_VIOLATION [%s] %s (%dx%d)" % [tag, ks, int(sz.x), int(sz.y)])
		elif ks.begins_with("res://assets/vfx/masks/domains/"):
			if sz.x >= 512.0:
				real_count += 1
				print("FINAL_QA_DOMAIN_OK [%s] %s (%dx%d)" % [tag, ks, int(sz.x), int(sz.y)])
			else:
				fallback_count += 1
				print("FINAL_QA_DOMAIN_FALLBACK [%s] %s (%dx%d)" % [tag, ks, int(sz.x), int(sz.y)])
		else:
			print("FINAL_QA_DOMAIN_OTHER [%s] %s (%dx%d)" % [tag, ks, int(sz.x), int(sz.y)])
	print("FINAL_QA_DOMAIN_SUMMARY [%s] real=%d staging=%d fallback=%d" % [tag, real_count, staging_count, fallback_count])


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
	# ZERO staging overrides: FightScreen.configure(fcfg, gd) loads 100% real installed
	# assets/data/vfx_recipes.json and assets/data/sfx_recipes.json from GameData.
	var fcfg: Dictionary = Dictionary(hud.get("fight_screen", {})).duplicate(true)
	fcfg["engine_rules"] = GameQuery.combat_engine_rules(gd)
	fs.configure(fcfg, gd)

	root.add_child(fs)
	root.add_child(tips)
	await _frames(4)

	var vfx: FightVfxLayer = fs.vfx_layer()
	vfx.set_process(false)

	var loaded_vfx_arts: int = Dictionary(vfx._recipes.get("arts", {})).size()
	var loaded_vfx_wards: int = Dictionary(vfx._recipes.get("wards", {})).size()
	var loaded_sfx_arts: int = Dictionary(fs._sfx_recipes.get("arts", {})).size()
	var loaded_sfx_wards: int = Dictionary(fs._sfx_recipes.get("wards", {})).size()
	print("FINAL_QA_DATA res=%s vfx_arts=%d vfx_wards=%d sfx_arts=%d sfx_wards=%d vp=%s" % [
		res_arg, loaded_vfx_arts, loaded_vfx_wards, loaded_sfx_arts, loaded_sfx_wards, str(root.get_viewport().get_visible_rect().size)
	])

	var fight_normal: Dictionary = _build_sample_fight(gd)
	fs.set_show_formation_diagram(true)
	fs.open_fight(fight_normal, "Foreseen Spar")
	fs.set_log_open(false)
	await _frames(4)

	if res_arg == "1080":
		# -----------------------------------------------------------------------
		# 1. final_1080p_en_t3_domain.png
		# EN live installed Tier-3 ultimate (`ash-feather-gale`) with real installed
		# domains/ash-feather-gale.webp + calligraphic phoenix_sweep ribbon + Option B rectangular
		# Ward frames + lifted floating damage numbers above UnitInfoScrim.
		# -----------------------------------------------------------------------
		loc.set_locale("en")
		fs.refresh_locale()
		fs._situation.text = "Foreseen Spar"
		fs.set_reduced_motion(false)
		fs._seek(11860.0)
		vfx.clear_transient()
		vfx.sync_ward_state("A", WARD_TORTOISE, 0.86, true)
		vfx.sync_ward_state("B", WARD_GOLDEN_BELL, 0.72, true)
		var res1: Dictionary = vfx.play_art("ash-feather-gale", "A", "B", {
			"art_name": "Ash-Feather Gale",
			"caster_name": "An Lãnh Phong · Core Formation",
			"element": "fire",
		})
		# Peak frame: domain_wash p=0.48 (env=1.0), strike phoenix_sweep p=0.42 right across Clash Stage.
		vfx.step_visuals(0.42)
		fs._float_overlay.queue_redraw()
		var floats1: Array[Dictionary] = fs.compute_float_numbers()
		var scrim_b: Control = fs._cols["B"].get("unit_scrim", null) as Control
		var scrim_b_top: float = scrim_b.get_global_rect().position.y if scrim_b != null else -1.0
		var float_y_b: float = fs.float_number_origin_y("B", 22.0) + fs._float_overlay.global_position.y
		print("SHOT_1 tier=%d domain=%s beats=%d active=%d floats=%d scrim_b_top=%.1f float_y_b=%.1f" % [
			int(res1.get("tier", -1)), str(vfx.is_domain_active()), int(res1.get("beats_scheduled", 0)),
			vfx.active_beat_count(), floats1.size(), scrim_b_top, float_y_b
		])
		await _save_shot("final_1080p_en_t3_domain.png")

		# -----------------------------------------------------------------------
		# 2. final_1080p_vi_t2_and_ward_crack.png
		# VI live installed Tier-2 Grand art (`black-frost-seal` / Hắc Sương Ấn) with
		# Calligraphy Art Name Ribbon + crisp new low-shield amber/charred Ward crack (ratio=0.24)
		# clearly visible on Side A's rectangular Ward frame.
		# -----------------------------------------------------------------------
		loc.set_locale("vi")
		fs.refresh_locale()
		fs._situation.text = "Tỷ thí · Tiên liệu"
		fs.set_reduced_motion(false)
		fs._seek(12600.0)
		vfx.clear_transient()
		vfx.sync_ward_state("A", WARD_TORTOISE, 0.24, true)
		vfx.sync_ward_state("B", WARD_GOLDEN_BELL, 0.80, true)
		var slot_pt_a: Vector2 = _slot_global_center(fs, "A", 0)
		var res2: Dictionary = vfx.play_art("black-frost-seal", "A", "B", {
			"art_name": "Hắc Sương Ấn",
			"element": "ice",
			"slot_global_center": slot_pt_a,
		})
		# Peak frame: ribbon p=0.51 (100% alpha), all 3 ice_lance_shatter calligraphic strokes in flight.
		vfx.step_visuals(0.30)
		var ws_a2: Dictionary = vfx.ward_state("A")
		var crack_a2: float = lerpf(0.55, 1.0, clampf((0.30 - float(ws_a2.get("ratio", 1.0))) / 0.30, 0.0, 1.0))
		print("SHOT_2 tier=%d ribbon=%d beats=%d active=%d ward_a_ratio=%.2f crack_amount=%.2f" % [
			int(res2.get("tier", -1)), vfx._active_ribbons.size(), int(res2.get("beats_scheduled", 0)),
			vfx.active_beat_count(), float(ws_a2.get("ratio", 0.0)), crack_a2
		])
		await _save_shot("final_1080p_vi_t2_and_ward_crack.png")

		# -----------------------------------------------------------------------
		# 3. final_1080p_en_reduced_motion.png
		# EN live installed Tier-3 ultimate (`blade-thousand-cut-return`) with
		# set_reduced_motion(true): calm static gilded Cut-In Banner, gentle backdrop wash,
		# zero shake (shake == Vector2.ZERO), zero hit-stop, and steady Ward frame.
		# -----------------------------------------------------------------------
		loc.set_locale("en")
		fs.refresh_locale()
		fs._situation.text = "Foreseen Spar · Reduced Motion"
		fs.set_reduced_motion(true)
		fs._seek(12600.0)
		vfx.clear_transient()
		vfx.sync_ward_state("A", WARD_TORTOISE, 0.84, true)
		vfx.sync_ward_state("B", WARD_GOLDEN_BELL, 0.68, true)
		var res3: Dictionary = vfx.play_art("blade-thousand-cut-return", "A", "B", {
			"art_name": "Thousand-Cut Return",
			"caster_name": "An Lãnh Phong · Heavenly Pivot Sword Sect",
			"element": "metal",
		})
		# Peak calm frame: cutin p=0.72 (100% alpha, centered static slide=0), domain_wash p=0.28 (env=1.0, static).
		vfx.step_visuals(0.25)
		var shake3: Vector2 = vfx.current_shake_offset()
		var hs3: float = vfx.current_hit_stop_remaining()
		var ws_a3: Dictionary = vfx.ward_state("A")
		print("SHOT_3 tier=%d domain=%s cutins=%d shake=%s hit_stop=%.3f ward_a_angle=%.3f reduced=%s" % [
			int(res3.get("tier", -1)), str(vfx.is_domain_active()), vfx._active_cutins.size(),
			str(shake3), hs3, float(ws_a3.get("angle_rad", -1.0)), str(vfx._reduced_motion)
		])
		await _save_shot("final_1080p_en_reduced_motion.png")
		_verify_real_domains(vfx, "1080p")
	else:
		# -----------------------------------------------------------------------
		# 4. final_720p_en_t3_domain.png
		# EN 1280x720 compact floor with live installed Tier-3 Domain Takeover
		# (`eclipse-heaven-light-slash`) + Option B rectangular Ward frames + 2-col Build Engine
		# with zero clipping/overlap.
		# -----------------------------------------------------------------------
		loc.set_locale("en")
		fs.refresh_locale()
		fs._situation.text = "Foreseen Spar"
		fs.set_reduced_motion(false)
		fs.set_show_formation_diagram(true)
		fs._seek(12600.0)
		vfx.clear_transient()
		vfx.sync_ward_state("A", WARD_TORTOISE, 0.82, true)
		vfx.sync_ward_state("B", WARD_GOLDEN_BELL, 0.65, true)
		var res4: Dictionary = vfx.play_art("eclipse-heaven-light-slash", "A", "B", {
			"art_name": "Eclipse Heaven-Light Slash",
			"caster_name": "An Lãnh Phong · Core Formation",
			"element": "chaos",
		})
		# Peak frame: domain_wash p=0.35 (env=1.0), giant_descending_blade calligraphic plunge across Clash Stage.
		vfx.step_visuals(0.49)
		print("SHOT_4 tier=%d domain=%s beats=%d active=%d" % [
			int(res4.get("tier", -1)), str(vfx.is_domain_active()), int(res4.get("beats_scheduled", 0)),
			vfx.active_beat_count()
		])
		await _save_shot("final_720p_en_t3_domain.png")

		# -----------------------------------------------------------------------
		# 5. final_720p_vi_ward_shatter.png
		# VI 1280x720 showing Option B rectangular Ward barrier outward shatter + porcelain/amber shards!
		# -----------------------------------------------------------------------
		loc.set_locale("vi")
		fs.refresh_locale()
		fs._situation.text = "Tỷ thí · Tiên liệu"
		fs.set_reduced_motion(false)
		fs.set_show_formation_diagram(true)
		fs._seek(11880.0)
		vfx.clear_transient()
		vfx.sync_ward_state("A", WARD_TORTOISE, 0.78, true)
		vfx.sync_ward_state("B", WARD_GOLDEN_BELL, 0.18, true)
		var res5: Dictionary = vfx.play_art("body-flesh-seal-slam", "A", "B", {
			"art_name": "Nhục Ấn Áp",
			"element": "phys",
			"absorbed_by_ward": true,
		})
		vfx.step_visuals(0.15)
		vfx.trigger_ward_shatter("B", WARD_GOLDEN_BELL)
		vfx.step_visuals(0.18)
		var ws_b5: Dictionary = vfx.ward_state("B")
		print("SHOT_5 tier=%d shatter_active=%s ward_style_b=%s active=%d" % [
			int(res5.get("tier", -1)), str(ws_b5.get("shatter_active", false)),
			str(ws_b5.get("style", "")), vfx.active_beat_count()
		])
		await _save_shot("final_720p_vi_ward_shatter.png")
		_verify_real_domains(vfx, "720p")

	quit(0)
