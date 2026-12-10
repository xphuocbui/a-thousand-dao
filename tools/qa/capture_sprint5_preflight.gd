extends SceneTree
## Sprint 5 Lane A Evidence Capture (Tier 4 Build Sheet Pre-Flight UI: E7, E8, E9, E10).
##
## Usage:
##   "C:/Godot/Godot_v4.7.1-stable_win64_console.exe" --windowed --resolution 1920x1080 --path . -s tools/qa/capture_sprint5_preflight.gd -- --locale=en --out=preflight_sheet_en_1080p.png
##   "C:/Godot/Godot_v4.7.1-stable_win64_console.exe" --windowed --resolution 1280x720  --path . -s tools/qa/capture_sprint5_preflight.gd -- --locale=vi --compact=1 --zero=1 --out=preflight_sheet_vi_720p.png

const OUT_DIR := "res://production/qa/evidence/sprint5"
const _PreflightAnalyzer = preload("res://src/gameplay/combat/fight/build_preflight_analyzer.gd")


func _arg_val(prefix: String, fallback: String) -> String:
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


func _build_diagram_view(gd: GameData, diag_id: String, art_pool: Array) -> Dictionary:
	var rec: Dictionary = {}
	for raw_d in Array(gd.file("crafting_diagrams").get("diagrams", [])):
		if raw_d is Dictionary and str((raw_d as Dictionary).get("id", "")) == diag_id:
			rec = raw_d as Dictionary
			break
	var nodes: Array = []
	var raw_nodes: Array = Array(rec.get("nodes", []))
	for i in raw_nodes.size():
		var nd: Dictionary = raw_nodes[i] as Dictionary
		var has_a: bool = i < 3 and i < art_pool.size()
		var a: Dictionary = art_pool[i] as Dictionary if has_a else {}
		nodes.append({
			"n": i + 1,
			"polarity": str(nd.get("polarity", "+")),
			"words": "+14% Damage" if str(nd.get("polarity", "+")) == "+" else "-12% Cost",
			"pos": Array(nd.get("pos", [float(i), 0.0])),
			"open": true,
			"unlock": int(nd.get("unlock", 1)),
			"art": str(a.get("id", "")),
			"art_name": str(a.get("name", "")),
			"icon": str(a.get("icon", "")),
			"slot": i if has_a else -1,
		})
	var links: Array = []
	for raw_l in Array(rec.get("links", [])):
		if raw_l is Dictionary:
			var l: Dictionary = raw_l as Dictionary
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
		"open_nodes": nodes.size(),
		"level_eff": 3,
		"max_level": int(rec.get("max_level", 3)),
		"taught_by": "",
		"nodes": nodes,
		"links": links,
		"figure": Array(rec.get("figure", [])).duplicate(true),
	}


func _run() -> void:
	var locale_code: String = _arg_val("--locale=", "en")
	var out_name: String = _arg_val("--out=", "preflight_sheet_en_1080p.png")
	var is_compact: bool = _arg_val("--compact=", "0") == "1"
	var show_zero: bool = _arg_val("--zero=", "0") == "1"

	var gd: GameData = GameData.load_from("res://assets/data")
	var l10n_cfg: Dictionary = gd.file("l10n_config") if gd.registry.has_file("l10n_config") else {}
	var loc := Loc.new(l10n_cfg, TranslationDomain.new(), Loc.DEFAULT_CATALOG_DIR, Loc.DEFAULT_OVERLAY_ROOT, gd)
	loc.set_locale(locale_code)

	var win_cfg: Dictionary = gd.file("ui_windows") if gd.registry.has_file("ui_windows") else {}
	var illus_style: Dictionary = Dictionary(win_cfg.get("illustrated", {}))

	var bg := ColorRect.new()
	bg.color = Color("#120B08")
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var tcfg: Dictionary = Dictionary(gd.file("ui_hud").get("theme", {})) if gd.registry.has_file("ui_hud") else {}
	var built_theme: Dictionary = RosewoodTheme.build(tcfg, {}, "paper")
	if built_theme.get("theme") is Theme:
		bg.theme = built_theme.theme as Theme
	root.add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var pad: int = 12 if is_compact else 24
	margin.add_theme_constant_override("margin_left", pad)
	margin.add_theme_constant_override("margin_right", pad)
	margin.add_theme_constant_override("margin_top", pad)
	margin.add_theme_constant_override("margin_bottom", pad)
	bg.add_child(margin)

	var frame := PanelContainer.new()
	frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	frame.add_theme_stylebox_override("panel", Illustrated.box(Color("#1A110C"), Illustrated.BRASS, 2, 10.0, 4))
	margin.add_child(frame)

	var art_pool: Array = [
		{
			"id": "blade-thousand-cut-return",
			"name": "Thousand-Cut Return" if locale_code == "en" else "Thiên Trảm Quy Tông",
			"icon": "res://assets/icons/arts/art_blade_thousand_cut_return.png",
			"node": 1,
		},
		{
			"id": "the-chain-carries-it-down",
			"name": "The Chain Carries It Down" if locale_code == "en" else "Lôi Tỏa Thiên Giáng",
			"icon": "res://assets/icons/arts/art_the_chain_carries_it_down.png",
			"node": 2,
		},
		{
			"id": "body-flesh-seal-slam",
			"name": "Flesh-Seal Slam" if locale_code == "en" else "Nhục Ấn Trấn Kích",
			"icon": "res://assets/icons/arts/art_body_flesh_seal_slam.png",
			"node": 0,
		},
		{
			"id": "deep-winter-form",
			"name": "Deep Winter Form" if locale_code == "en" else "Hàn Đông Thế",
			"icon": "res://assets/icons/arts/art_deep_winter_form.png",
			"node": 3,
		},
		{
			"id": "heart-in-the-jade-vessel",
			"name": "Heart in the Jade Vessel" if locale_code == "en" else "Ngọc Hồ Tĩnh Tâm",
			"icon": "res://assets/icons/arts/art_heart_in_the_jade_vessel.png",
			"node": 0,
		},
		{
			"id": "crucible-guard",
			"name": "Crucible Guard" if locale_code == "en" else "Lô Đỉnh Thủ Thế",
			"icon": "res://assets/icons/arts/art_crucible_guard.png",
			"node": 0,
		},
	]

	var fixture := {
		"keystones": ["Keen Edge", "Heaven's Eye", "Ten Thousand Swords Return"],
		"base_stats": {"block_rating": 107, "block": 107, "ward_strength": "100%"},
		"roots": {"loi": 26.0, "kim": 72.0},
		"arts": [
			{"id": "blade-thousand-cut-return", "name": art_pool[0].name, "element": "metal", "tags": ["sword", "metal"], "c_art": 0.0 if show_zero else 1.2, "soul_pct": 0.0, "soul_part": 0.0, "steps": [] if show_zero else [{"c_art": 1.2}], "empower": [], "statuses": [], "effects": [], "cooldown": 4.0},
			{"id": "the-chain-carries-it-down", "name": art_pool[1].name, "element": "thunder", "tags": ["sword", "thunder"], "c_art": 1.4, "cooldown": 5.0, "requires": {"root_has": ["thunder"]}},
			{"id": "body-flesh-seal-slam", "name": art_pool[2].name, "element": "physical", "tags": ["palm"], "c_art": 1.0, "cooldown": 3.5},
			{"id": "deep-winter-form", "name": art_pool[3].name, "tags": ["sword", "stance", "ice"], "c_art": 0.0, "soul_pct": 0.0, "soul_part": 0.0, "steps": [], "empower": [], "statuses": [], "effects": [], "debuff": false, "cooldown": 6.0, "states": [{"id": "deep-winter", "stance_group": "breath", "coexists_with": ["jade-vessel"]}]},
			{"id": "heart-in-the-jade-vessel", "name": art_pool[4].name, "tags": ["sword", "stance", "water"], "c_art": 0.0, "soul_pct": 0.0, "soul_part": 0.0, "steps": [], "empower": [], "statuses": [], "effects": [], "debuff": false, "cooldown": 6.0, "states": [{"id": "jade-vessel", "stance_group": "guard", "coexists_with": ["deep-winter"]}]},
			{"id": "crucible-guard", "name": art_pool[5].name, "tags": ["sword", "stance", "fire"], "c_art": 0.0, "soul_pct": 0.0, "soul_part": 0.0, "steps": [], "empower": [], "statuses": [], "effects": [], "debuff": false, "cooldown": 6.0, "states": [{"id": "crucible-guard", "stance_group": "guard"}]},
		],
		"scoped_mods": [
			{"source_kind": "notable", "source_id": "n_sword", "source_name": "Sword Heart" if locale_code == "en" else "Kiếm Tâm Thông Minh", "stat": "attack_pct", "value": 16.0, "scope": ["sword"]},
			{"source_kind": "notable", "source_id": "n_needle", "source_name": "Silver Needle" if locale_code == "en" else "Ngân Châm Tế Pháp", "stat": "attack_pct", "value": 14.0, "scope": ["needle"]},
			{"source_kind": "notable", "source_id": "n_beast", "source_name": "Beast Bond" if locale_code == "en" else "Ngự Thú Đồng Tâm", "stat": "companion_power_pct", "value": 15.0, "scope": []},
		],
		"unscoped_stats": {"healing_pct": 18.0},
		"beasts": [],
	}

	var diag_view: Dictionary = _build_diagram_view(gd, "tu_tuong", art_pool)
	var v := {
		"id": "p_showcase",
		"name": "Lâm Thanh Kiếm",
		"alive": true,
		"is_player": true,
		"realm_label": "Foundation Establishment · Mid" if locale_code == "en" else "Trúc Cơ Trung kỳ",
		"level": 15,
		"layer": 5,
		"sect": "Thanh Vân Kiếm Tông",
		"rank": "Inner Disciple" if locale_code == "en" else "Nội môn đệ tử",
		"age": 38.0,
		"lifespan": 240.0,
		"power": 2140,
		"provisional": false,
		"cultivation": {"tu_vi": 180.0, "requirement": 400.0, "rate": 26.0, "seasons_to_next": 9, "held": false, "top": false, "bottleneck": {}},
		"roots": {
			"tier": "Variant Spiritual Root" if locale_code == "en" else "Dị linh căn",
			"speed": 1.35,
			"elements": [{"id": "kim", "name": "Metal" if locale_code == "en" else "Kim", "purity": 72.0, "grade": "High", "role": "attack"}],
			"variants": [{"id": "loi", "name": "Thunder" if locale_code == "en" else "Lôi", "purity": 26.0, "origin": "mutant", "lines": []}],
		},
		"talents": [{"id": "can_cot", "name": "Constitution" if locale_code == "en" else "Căn cốt", "value": 68.0, "grade": "High", "bonus": 4}],
		"vitals": [{"key": "health", "label": "Health", "value": 340.0, "max": 340.0}],
		"combat": [
			{"key": "ward_pts", "label": "Ward points", "value": 420.0},
			{"key": "ward_layer", "label": "Ward layer", "value": 180.0},
			{"key": "block", "label": "Block", "value": 107.0},
			{"key": "evade", "label": "Evade", "value": 0.16},
			{"key": "crit", "label": "Critical chance", "value": 0.24},
			{"key": "crit_mult", "label": "Critical multiplier", "value": 1.75},
			{"key": "soul_res", "label": "Soul resistance", "value": 0.22},
			{"key": "hregen", "label": "Health regeneration", "value": 6.4},
		],
		"formations": {
			"set": "tu_tuong",
			"lay": true,
			"stones": 320,
			"fuel": 12,
			"reserved": 0.15,
			"cap": 0.60,
			"current": diag_view,
			"known": [
				{
					"id": "tu_tuong",
					"name": diag_view.name,
					"name_vi": diag_view.name_vi,
					"level": 3,
					"max_level": 3,
					"set": true,
					"can": true,
					"reason": "",
					"cost": 12,
					"reserved": 0.15,
					"view": diag_view,
				},
			],
			"raise": {},
			"shares": {"laid": 1.0, "carried": 0.7, "blind": 0.5},
			"pool": art_pool,
		},
		"slots": [{"slot": "main", "index": 0, "tech": {}}],
		"known": [],
		"speed_label": "metal = x1.24",
		"gear": [],
		"crafts": [],
		"dao_do": {"open": 28, "unspent": 2},
		"fate": {"origin": "Sect Disciple", "background": "", "birth_mode": "thien_dinh", "perks": []},
		"breakdowns": {},
	}
	v["preflight"] = _PreflightAnalyzer.analyze(fixture, gd)

	var cw := CharacterWindow.new()
	cw.compact = is_compact
	cw.loc = loc
	cw.style = illus_style
	cw.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cw.size_flags_vertical = Control.SIZE_EXPAND_FILL
	frame.add_child(cw)
	cw.show_view(v, "formation", false)

	await _frames(4)
	cw.scroll.scroll_vertical = 0
	await _frames(3)
	await RenderingServer.frame_post_draw
	var abs_out: String = ProjectSettings.globalize_path(OUT_DIR.path_join(out_name))
	DirAccess.make_dir_recursive_absolute(abs_out.get_base_dir())
	var img: Image = root.get_viewport().get_texture().get_image()
	var err: Error = img.save_png(abs_out)
	print("PREFLIGHT_SHOT %s -> %s (%dx%d, err=%d)" % [out_name, abs_out, img.get_width(), img.get_height(), int(err)])
	quit(0 if err == OK else 1)
