extends SceneTree
## Single-window 1920x1080 live VFX Showcase capture for Phase 3B (gemini-nano-banana-2.1 A/B masks).
##
## Usage (run from worktree root):
##   "C:/Godot/Godot_v4.7.1-stable_win64_console.exe" --windowed --resolution 1920x1080 --path . -s tools/qa/capture_vfx_showcase_qa.gd

const OUT_DIR := "res://build/vfx-sfx-staging/ab-test/showcase"
const MASK_ROOT := "res://build/vfx-sfx-staging/ab-test/gemini/post"


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for _i in n:
		await process_frame


func _save_shot(filename: String) -> void:
	await _frames(3)
	await RenderingServer.frame_post_draw
	var abs_out: String = ProjectSettings.globalize_path(OUT_DIR.path_join(filename))
	DirAccess.make_dir_recursive_absolute(abs_out.get_base_dir())
	var img: Image = root.get_viewport().get_texture().get_image()
	var err: Error = img.save_png(abs_out)
	print("SHOWCASE_SHOT %s -> %s (%dx%d, err=%d)" % [filename, abs_out, img.get_width(), img.get_height(), int(err)])


static func _mask(filename: String) -> String:
	return MASK_ROOT.path_join(filename)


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

	var is_trib: bool = mode == "tribulation"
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
		{"id": "black_tortoise_shell", "model": "shield", "cost": 35.0, "drain": 4.0, "cooldown": 10.0, "up": 6.0, "shield": 320.0, "block": 18.0},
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
			# Fresh hits right before t=11850ms so lifted floating numbers appear crisply above UnitInfoScrim!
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
		"is_tribulation": is_trib,
		"tribulation_wave": 2 if is_trib else 0,
		"tribulation_wave_count": 3 if is_trib else 0,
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


func _build_staged_vfx_recipes() -> Dictionary:
	return {
		"schema_version": 1,
		"wards": {
			"ward_bagua_azure": {
				"mask": _mask("11_ward_bagua.webp"),
				"element": "ward",
				"color_hex": "#7AB8D8",
				"rotation_deg_per_sec": 14.0,
			},
			"ward_bagua_gold": {
				"mask": _mask("11_ward_bagua.webp"),
				"element": "earth",
				"color_hex": "#D8A85A",
				"rotation_deg_per_sec": 12.0,
			},
			"ward_lotus_jade": {
				"mask": _mask("12_ward_lotus.webp"),
				"element": "ice",
				"color_hex": "#8EE6F0",
				"rotation_deg_per_sec": -11.0,
			},
			"black_tortoise_shell": {
				"mask": _mask("11_ward_bagua.webp"),
				"element": "ward",
				"color_hex": "#7AB8D8",
				"rotation_deg_per_sec": 12.0,
			},
			"fire_shunning_veil": {
				"mask": _mask("12_ward_lotus.webp"),
				"element": "ice",
				"color_hex": "#8EE6F0",
				"rotation_deg_per_sec": -10.0,
			},
		},
		"arts": {
			"showcase_01_t1_slash": {
				"tier": 1,
				"group": "showcase",
				"element": "fire",
				"archetype": "crescent_wave",
				"duration_ms": 480,
				"accent_hue_shift": 4.0,
				"scale": 1.32,
				"ribbon": false,
				"domain_mask": "",
				"hit_stop_ms": 0,
				"shake_px": 0.0,
				"beats": [
					{
						"delay_ms": 0,
						"duration_ms": 200,
						"kind": "cast_sigil",
						"shader": "ink_dissolve",
						"mask": _mask("04_calligraphy_seal.webp"),
						"scale": 0.92,
						"rotation_deg": 0.0,
						"intensity": 1.22,
					},
					{
						"delay_ms": 40,
						"duration_ms": 400,
						"kind": "strike",
						"shader": "uv_sweep",
						"mask": _mask("01_slash.webp"),
						"scale": 1.48,
						"rotation_deg": -8.0,
						"intensity": 1.55,
					},
				],
			},
			"showcase_02_t2_frost": {
				"tier": 2,
				"group": "showcase",
				"element": "water",
				"archetype": "calligraphy_talisman_stamp",
				"duration_ms": 680,
				"accent_hue_shift": -30.0,
				"scale": 1.15,
				"ribbon": true,
				"domain_mask": "",
				"hit_stop_ms": 0,
				"shake_px": 0.0,
				"beats": [
					{
						"delay_ms": 0,
						"duration_ms": 380,
						"kind": "cast_sigil",
						"shader": "ink_dissolve",
						"mask": _mask("04_calligraphy_seal.webp"),
						"scale": 1.12,
						"rotation_deg": 0.0,
						"intensity": 1.35,
					},
					{
						"delay_ms": 20,
						"duration_ms": 380,
						"kind": "strike",
						"shader": "ink_dissolve",
						"mask": _mask("03_frost_bloom.webp"),
						"scale": 1.28,
						"rotation_deg": 0.0,
						"intensity": 1.45,
					},
				],
			},
			"showcase_03_palm_shatter": {
				"tier": 1,
				"group": "showcase",
				"element": "earth",
				"archetype": "palm_imprint_slam",
				"duration_ms": 540,
				"accent_hue_shift": 6.0,
				"scale": 1.22,
				"ribbon": false,
				"domain_mask": "",
				"hit_stop_ms": 0,
				"shake_px": 0.0,
				"beats": [
					{
						"delay_ms": 0,
						"duration_ms": 440,
						"kind": "strike",
						"shader": "uv_sweep",
						"mask": _mask("07_palm_imprint.webp"),
						"scale": 1.28,
						"rotation_deg": 0.0,
						"intensity": 1.58,
					},
					{
						"delay_ms": 80,
						"duration_ms": 380,
						"kind": "impact",
						"shader": "ink_dissolve",
						"mask": _mask("08_acoustic_ripple.webp"),
						"scale": 1.30,
						"rotation_deg": 0.0,
						"intensity": 1.32,
					},
				],
			},
			"showcase_04_t3_eclipsed_sun": {
				"tier": 3,
				"group": "showcase",
				"element": "fire",
				"archetype": "blood_lotus_burst",
				"duration_ms": 1000,
				"accent_hue_shift": -16.0,
				"scale": 1.18,
				"ribbon": false,
				"domain_mask": _mask("13_domain_eclipsed_sun.webp"),
				"hit_stop_ms": 0,
				"shake_px": 0.0,
				"beats": [
					{
						"delay_ms": 0,
						"duration_ms": 1000,
						"kind": "domain_wash",
						"shader": "domain_wash",
						"mask": _mask("13_domain_eclipsed_sun.webp"),
						"scale": 1.0,
						"rotation_deg": 0.0,
						"intensity": 1.45,
					},
					{
						"delay_ms": 0,
						"duration_ms": 860,
						"kind": "cutin",
						"shader": "ink_dissolve",
						"mask": "",
						"scale": 1.0,
						"rotation_deg": 0.0,
						"intensity": 1.0,
					},
					{
						"delay_ms": 50,
						"duration_ms": 540,
						"kind": "strike",
						"shader": "ink_dissolve",
						"mask": _mask("09_blood_lotus.webp"),
						"scale": 1.24,
						"rotation_deg": 0.0,
						"intensity": 1.38,
					},
				],
			},
			"showcase_05_t3_sea_of_blades": {
				"tier": 3,
				"group": "showcase",
				"element": "metal",
				"archetype": "sword_rain_barrage",
				"duration_ms": 1000,
				"accent_hue_shift": 0.0,
				"scale": 1.24,
				"ribbon": false,
				"domain_mask": _mask("14_domain_sea_of_blades.webp"),
				"hit_stop_ms": 0,
				"shake_px": 0.0,
				"beats": [
					{
						"delay_ms": 0,
						"duration_ms": 1000,
						"kind": "domain_wash",
						"shader": "domain_wash",
						"mask": _mask("14_domain_sea_of_blades.webp"),
						"scale": 1.0,
						"rotation_deg": 0.0,
						"intensity": 1.45,
					},
					{
						"delay_ms": 0,
						"duration_ms": 860,
						"kind": "cutin",
						"shader": "ink_dissolve",
						"mask": "",
						"scale": 1.0,
						"rotation_deg": 0.0,
						"intensity": 1.0,
					},
					{
						"delay_ms": 40,
						"duration_ms": 520,
						"kind": "strike",
						"shader": "uv_sweep",
						"mask": _mask("10_blade_flurry.webp"),
						"scale": 1.38,
						"rotation_deg": 0.0,
						"intensity": 1.60,
					},
				],
			},
		},
		"special": {
			"tribulation_strike": {
				"tier": 3,
				"group": "tribulation",
				"element": "lightning",
				"archetype": "lightning_pillar",
				"duration_ms": 1000,
				"accent_hue_shift": 0.0,
				"scale": 1.25,
				"ribbon": false,
				"domain_mask": _mask("16_domain_tribulation_storm.webp"),
				"hit_stop_ms": 0,
				"shake_px": 0.0,
				"beats": [
					{
						"delay_ms": 0,
						"duration_ms": 1000,
						"kind": "domain_wash",
						"shader": "domain_wash",
						"mask": _mask("16_domain_tribulation_storm.webp"),
						"scale": 1.0,
						"rotation_deg": 0.0,
						"intensity": 1.50,
					},
					{
						"delay_ms": 0,
						"duration_ms": 860,
						"kind": "cutin",
						"shader": "ink_dissolve",
						"mask": "",
						"scale": 1.0,
						"rotation_deg": 0.0,
						"intensity": 1.0,
					},
					{
						"delay_ms": 20,
						"duration_ms": 460,
						"kind": "cast_sigil",
						"shader": "ink_dissolve",
						"mask": _mask("04_calligraphy_seal.webp"),
						"scale": 1.15,
						"rotation_deg": 0.0,
						"intensity": 1.38,
					},
					{
						"delay_ms": 50,
						"duration_ms": 500,
						"kind": "strike",
						"shader": "uv_sweep",
						"mask": _mask("02_lightning.webp"),
						"scale": 1.36,
						"rotation_deg": 0.0,
						"intensity": 1.68,
					},
				],
			},
		},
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
	return Vector2(220.0, 740.0)


func _verify_loaded_masks(vfx: FightVfxLayer) -> void:
	var loaded_count: int = 0
	var fallback_count: int = 0
	for k in vfx._mask_cache.keys():
		var ks: String = str(k)
		if ks.begins_with(MASK_ROOT):
			var tex: Texture2D = vfx._mask_cache[k] as Texture2D
			var sz: Vector2 = tex.get_size() if tex != null else Vector2.ZERO
			if sz.x >= 256.0:
				loaded_count += 1
				print("SHOWCASE_MASK_OK %s (%dx%d)" % [ks.get_file(), int(sz.x), int(sz.y)])
			else:
				fallback_count += 1
				print("SHOWCASE_MASK_FALLBACK %s (%dx%d)" % [ks.get_file(), int(sz.x), int(sz.y)])
	print("SHOWCASE_MASK_SUMMARY real_staged=%d fallback=%d" % [loaded_count, fallback_count])


func _run() -> void:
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

	var staged_recipes: Dictionary = _build_staged_vfx_recipes()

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
	fcfg["vfx_recipes"] = staged_recipes
	fs.configure(fcfg, gd)

	root.add_child(fs)
	root.add_child(tips)
	await _frames(4)

	var vfx: FightVfxLayer = fs.vfx_layer()
	# Freeze wall-clock _process stepping so every showcase capture lands on the exact deterministic peak frame.
	vfx.set_process(false)

	var fight_normal: Dictionary = _build_sample_fight(gd, "normal")
	fs.set_show_formation_diagram(true)
	fs.open_fight(fight_normal, "Foreseen Spar · VFX Showcase")
	fs.set_log_open(false)
	await _frames(4)

	# -----------------------------------------------------------------------
	# 1. showcase_01_t1_slash_and_ward.png
	# Tier-1 Sword-Qi Slash (01_slash tinted Fire/Gold via vfx_uv_sweep) arcing across a 100% clean Clash Stage
	# + sleek Option B rectangular portrait Ward Barrier frames around both portraits
	# + lifted floating damage numbers verified ABOVE UnitInfoScrim!
	# -----------------------------------------------------------------------
	fs._seek(11860.0)
	vfx.clear_transient()
	vfx.sync_ward_state("A", "ward_bagua_azure", 0.86, true)
	vfx.sync_ward_state("B", "ward_lotus_jade", 0.74, true)
	var res1: Dictionary = vfx.play_art("showcase_01_t1_slash", "A", "B", {
		"art_name": "Liệt Hỏa Kiếm Khí · Blazing Sword Qi",
		"element": "fire",
	})
	vfx.step_visuals(0.24)
	fs._float_overlay.queue_redraw()
	var floats1: Array[Dictionary] = fs.compute_float_numbers()
	var scrim_b: Control = fs._cols["B"].get("unit_scrim", null) as Control
	var scrim_b_top: float = scrim_b.get_global_rect().position.y if scrim_b != null else -1.0
	var float_y_b: float = fs.float_number_origin_y("B", 22.0) + fs._float_overlay.global_position.y
	print("SHOWCASE_01 beats=%d floats=%d scrim_b_top=%.1f float_y_b=%.1f" % [
		int(res1.get("beats_scheduled", 0)), floats1.size(), scrim_b_top, float_y_b
	])
	await _save_shot("showcase_01_t1_slash_and_ward.png")

	# -----------------------------------------------------------------------
	# 2. showcase_02_t2_frost_ribbon.png
	# Tier-2 Grand technique (03_frost_bloom + 04_calligraphy_seal tinted Ice/Azure)
	# + Calligraphy Art Name Ribbon across upper Clash Stage
	# + Formation-slot qi spark + active cracked Ward Mandala (ratio=0.22)
	# -----------------------------------------------------------------------
	fs._seek(12600.0)
	vfx.clear_transient()
	vfx.sync_ward_state("A", "ward_bagua_azure", 0.82, true)
	vfx.sync_ward_state("B", "ward_lotus_jade", 0.22, true)
	var slot_pt_a: Vector2 = _slot_global_center(fs, "A", 0)
	var res2: Dictionary = vfx.play_art("showcase_02_t2_frost", "A", "B", {
		"art_name": "Huyền Băng Ấn · Black Frost Seal",
		"element": "water",
		"slot_global_center": slot_pt_a,
	})
	vfx.step_visuals(0.13)
	print("SHOWCASE_02 beats=%d slot_pt=%s active=%d" % [
		int(res2.get("beats_scheduled", 0)), str(slot_pt_a), vfx.active_beat_count()
	])
	await _save_shot("showcase_02_t2_frost_ribbon.png")

	# -----------------------------------------------------------------------
	# 3. showcase_03_ward_shatter_palm.png
	# Monumental 07_palm_imprint (Earth/Amber) visibly shattering the reactive 11_ward_bagua
	# Ward Mandala right at Side B's portrait edge while Side A displays the sleek rectangular
	# Frost-Lotus barrier frame and a 100% clean Clash Stage!
	# -----------------------------------------------------------------------
	fs._seek(11880.0)
	vfx.clear_transient()
	vfx.sync_ward_state("A", "ward_lotus_jade", 0.78, true)
	vfx.sync_ward_state("B", "ward_bagua_gold", 0.18, true)
	var res3: Dictionary = vfx.play_art("showcase_03_palm_shatter", "A", "B", {
		"art_name": "Trấn Sơn Chưởng · Mountain-Quelling Palm",
		"element": "earth",
		"absorbed_by_ward": true,
	})
	vfx.step_visuals(0.08)
	vfx.trigger_ward_shatter("B", "ward_bagua_gold")
	vfx.step_visuals(0.18)
	print("SHOWCASE_03 beats=%d ward_b=%s active=%d" % [
		int(res3.get("beats_scheduled", 0)), str(vfx.ward_state("B").get("shatter_active", false)), vfx.active_beat_count()
	])
	await _save_shot("showcase_03_ward_shatter_palm.png")

	# -----------------------------------------------------------------------
	# 4. showcase_04_t3_domain_eclipsed_sun.png
	# Tier-3 Full Duel-Scroll Domain Takeover: 13_domain_eclipsed_sun (Fire/Crimson)
	# + caster hero-glow (vfx_portrait_juice) + gilded Cut-In Banner + 09_blood_lotus climax burst!
	# -----------------------------------------------------------------------
	fs._seek(12600.0)
	vfx.clear_transient()
	vfx.sync_ward_state("A", "ward_bagua_gold", 0.90, true)
	vfx.sync_ward_state("B", "ward_lotus_jade", 0.54, true)
	var res4: Dictionary = vfx.play_art("showcase_04_t3_eclipsed_sun", "A", "B", {
		"art_name": "Cửu Dương Phệ Nhật · Nine Suns Eclipse",
		"caster_name": "An Lãnh Phong · Kết Đan Trung Kỳ",
		"element": "fire",
	})
	vfx.step_visuals(0.32)
	print("SHOWCASE_04 beats=%d domain=%s active=%d" % [
		int(res4.get("beats_scheduled", 0)), str(vfx.is_domain_active()), vfx.active_beat_count()
	])
	await _save_shot("showcase_04_t3_domain_eclipsed_sun.png")

	# -----------------------------------------------------------------------
	# 5. showcase_05_t3_domain_sea_of_blades.png
	# Tier-3 Domain Takeover: 14_domain_sea_of_blades (Metal/Silver-Gold)
	# + 10_blade_flurry barrage across Clash Stage + gilded Cut-In Banner!
	# -----------------------------------------------------------------------
	fs._seek(12600.0)
	vfx.clear_transient()
	vfx.sync_ward_state("A", "ward_bagua_azure", 0.85, true)
	vfx.sync_ward_state("B", "ward_lotus_jade", 0.44, true)
	var res5: Dictionary = vfx.play_art("showcase_05_t3_sea_of_blades", "A", "B", {
		"art_name": "Vạn Kiếm Quy Tông · Myriad Swords Return",
		"caster_name": "An Lãnh Phong · Thiên Xu Kiếm Tông",
		"element": "metal",
	})
	vfx.step_visuals(0.32)
	print("SHOWCASE_05 beats=%d domain=%s active=%d" % [
		int(res5.get("beats_scheduled", 0)), str(vfx.is_domain_active()), vfx.active_beat_count()
	])
	await _save_shot("showcase_05_t3_domain_sea_of_blades.png")

	# -----------------------------------------------------------------------
	# 6. showcase_06_t3_domain_tribulation.png
	# Heavenly Tribulation Tier-3: 16_domain_tribulation_storm (Lightning/Violet, 100% unobstructed)
	# + 02_lightning pillar strike + gilded Cut-In Banner + Side A low-shield amber-cracked rectangular Ward frame!
	# -----------------------------------------------------------------------
	var fight_trib: Dictionary = _build_sample_fight(gd, "tribulation")
	fs.open_fight(fight_trib, "Heavenly Tribulation · Thiên Kiếp")
	fs.set_show_formation_diagram(true)
	fs.set_log_open(false)
	await _frames(4)
	fs._seek(12600.0)
	vfx.clear_transient()
	vfx.sync_ward_state("A", "ward_bagua_azure", 0.26, true)
	vfx.sync_ward_state("B", "ward_lotus_jade", 0.0, false)
	var res6: Dictionary = vfx.play_tribulation_strike("A", {
		"art_name": "Cửu Tiêu Thiên Kiếp · Nine Heavens Tribulation",
		"caster_name": "Thiên Kiếp Lôi Sứ · Wave 2 / 3",
		"element": "lightning",
	})
	vfx.step_visuals(0.30)
	print("SHOWCASE_06 beats=%d domain=%s active=%d" % [
		int(res6.get("beats_scheduled", 0)), str(vfx.is_domain_active()), vfx.active_beat_count()
	])
	await _save_shot("showcase_06_t3_domain_tribulation.png")

	_verify_loaded_masks(vfx)
	quit(0)
