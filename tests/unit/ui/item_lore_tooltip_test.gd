extends DaoTestSuite
## Unit tests for Act IX Provenance Lore UI tooltip wiring:
## - Loc.resolve_optional_data() in VI, EN, en_PSEUDO, fallback, and silent empty-state on absent IDs
## - ItemCard.build() pure-data header exposure of named, tech_id, and blueprint_id (ADR-0006)
## - ItemCardView & TooltipLayer provenance lore rendering in VI/EN (named artifacts, cong_phap
##   manuals, artifact blueprints, granted combat arts, and standard dict tooltips) plus graceful
##   empty-state omission on procedural items and plain tooltips.

var _tmp_dirs: Array[String] = []
var _seq: int = 0


func after_test() -> void:
	for d in _tmp_dirs:
		_rm_tree(d)
	_tmp_dirs.clear()
	super()


func _make_tmp_dir(tag: String) -> String:
	_seq += 1
	var rel: String = "user://test_act9_lore_%d_%d_%d_%s" % [OS.get_process_id(), get_instance_id(), _seq, tag]
	var abs_p: String = ProjectSettings.globalize_path(rel)
	DirAccess.make_dir_recursive_absolute(abs_p)
	_tmp_dirs.append(abs_p)
	return abs_p


static func _rm_tree(dir_path: String) -> void:
	if not DirAccess.dir_exists_absolute(dir_path):
		return
	for sub in DirAccess.get_directories_at(dir_path):
		_rm_tree(dir_path.path_join(sub))
	for fname in DirAccess.get_files_at(dir_path):
		DirAccess.remove_absolute(dir_path.path_join(fname))
	DirAccess.remove_absolute(dir_path)


func _write_json(abs_path: String, doc: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute(abs_path.get_base_dir())
	var f := FileAccess.open(abs_path, FileAccess.WRITE)
	assert_true(f != null, "failed to open %s for writing" % abs_path)
	if f != null:
		f.store_string(JSON.stringify(doc, "  ") + "\n")
		f.flush()
		f.close()


func _make_isolated_loc(tag: String) -> Loc:
	var ov_root: String = _make_tmp_dir(tag)
	_write_json(ov_root.path_join("vi/items_named.json"), {
		"schema_version": 1,
		"locale": "vi",
		"domain": "items_named",
		"records": {
			"blade-edge-hiding-robe": {
				"name": "Tàng Nhận Đạo Bào",
				"lore": "Thợ may phường áo xám ở Bạch Lộ khâu lót gấu bằng sợi gai dầu đun nước chát."
			},
			"en-only-relic": {
				"name": "Cổ Khí Không Lời"
			}
		}
	})
	_write_json(ov_root.path_join("en/items_named.json"), {
		"schema_version": 1,
		"locale": "en",
		"domain": "items_named",
		"records": {
			"blade-edge-hiding-robe": {
				"name": "Edge-Hiding Robe (Tàng Nhận Đạo Bào)",
				"lore": "A grey-cloth tailor in White Dew lined the hem with persimmon-boiled hemp thread."
			},
			"en-only-relic": {
				"name": "Unwritten Relic",
				"lore": "Only the southern archive kept a single margin line about this iron clasp."
			}
		}
	})
	_write_json(ov_root.path_join("vi/items_cong_phap.json"), {
		"schema_version": 1,
		"locale": "vi",
		"domain": "items_cong_phap",
		"records": {
			"tier.dia": {"name": "Địa Giai"},
			"dia_kim": {
				"name": "Canh Kim Địa Quyết",
				"lore": "Chép lại từ bản khắc đồng sứt góc ở sườn núi phía bắc sau trận tuyết lớn."
			}
		}
	})
	_write_json(ov_root.path_join("en/items_cong_phap.json"), {
		"schema_version": 1,
		"locale": "en",
		"domain": "items_cong_phap",
		"records": {
			"tier.dia": {"name": "Earth Tier"},
			"dia_kim": {
				"name": "Geng Metal Earth Formula",
				"lore": "Copied from a chipped bronze rubbing kept on the northern ridge after the heavy snow."
			}
		}
	})
	_write_json(ov_root.path_join("vi/combat_library.json"), {
		"schema_version": 1,
		"locale": "vi",
		"domain": "combat_library",
		"records": {
			"a-branch-in-spring": {
				"name": "Xuân Phát Chi",
				"lore": "Cổ tay giữ thấp nửa tấc rồi mới bật mũi kiếm như cành liễu gãy sương."
			}
		}
	})
	_write_json(ov_root.path_join("en/combat_library.json"), {
		"schema_version": 1,
		"locale": "en",
		"domain": "combat_library",
		"records": {
			"a-branch-in-spring": {
				"name": "A Branch in Spring (Xuân Phát Chi)",
				"lore": "Hold the wrist half a thumb low before flicking the point like a willow shedding frost."
			}
		}
	})
	var cfg: Dictionary = game_data().file("l10n_config").duplicate(true)
	return Loc.new(cfg, TranslationDomain.new(), "", ov_root, game_data())


func test_loc_resolve_optional_data_vi_en_pseudo_fallback_and_silent_absent() -> void:
	var loc: Loc = _make_isolated_loc("loc_opt")

	loc.set_locale("vi")
	assert_eq(
		loc.resolve_optional_data("items_named", "blade-edge-hiding-robe", "lore"),
		"Thợ may phường áo xám ở Bạch Lộ khâu lót gấu bằng sợi gai dầu đun nước chát.",
		"VI overlay lore resolved"
	)
	assert_eq(
		loc.resolve_optional_data("items_named", "en-only-relic", "lore"),
		"Only the southern archive kept a single margin line about this iron clasp.",
		"falls back to default_fallback_locale (en) when active locale lacks lore"
	)
	assert_eq(
		loc.resolve_optional_data("items_cong_phap", "tier.dia", "lore"),
		"",
		"tier.* record without lore returns empty string cleanly (no [MISSING:] sentinel)"
	)
	assert_eq(
		loc.resolve_optional_data("items_named", "procedural-unlisted-id", "lore"),
		"",
		"unknown/procedural ID returns empty string silently"
	)
	assert_eq(
		loc.resolve_optional_data("combat_library", "basic", "lore"),
		"",
		"basic attack without overlay entry returns empty string silently"
	)
	assert_eq(
		loc.resolve_optional_data("items_named", "", "lore"),
		"",
		"empty record_id returns empty string silently"
	)

	loc.set_locale("en")
	assert_eq(
		loc.resolve_optional_data("items_cong_phap", "dia_kim", "lore"),
		"Copied from a chipped bronze rubbing kept on the northern ridge after the heavy snow.",
		"EN overlay lore resolved"
	)
	assert_eq(
		loc.resolve_optional_data("combat_library", "a-branch-in-spring", "lore"),
		"Hold the wrist half a thumb low before flicking the point like a willow shedding frost.",
		"EN combat art lore resolved"
	)

	loc.set_locale(Loc.PSEUDO_LOCALE)
	var pseudo_lore: String = loc.resolve_optional_data("items_named", "blade-edge-hiding-robe", "lore")
	assert_true(
		pseudo_lore.begins_with("««") and pseudo_lore.ends_with("»»"),
		"en_PSEUDO wraps provenance lore in ««...»»: %s" % pseudo_lore
	)


func test_item_card_exposes_named_tech_id_and_blueprint_id_in_header() -> void:
	var gd := game_data()
	var rng := RandomNumberGenerator.new()
	rng.seed = 19
	var factory := ItemFactory.new(gd)

	var proc_sword: Dictionary = factory.artifact(rng, 0, 0, "kim", "phi_kiem")
	var proc_card: Dictionary = ItemCard.build(gd, proc_sword)
	assert_eq(str(proc_card.header.get("named", "")), "", "procedural artifact has empty named")
	assert_eq(str(proc_card.header.get("tech_id", "")), "", "procedural artifact has empty tech_id")
	assert_eq(str(proc_card.header.get("blueprint_id", "")), "", "procedural artifact has empty blueprint_id")

	var named_robe: Dictionary = proc_sword.duplicate(true)
	named_robe["named"] = "blade-edge-hiding-robe"
	var named_card: Dictionary = ItemCard.build(gd, named_robe)
	assert_eq(str(named_card.header.get("named", "")), "blade-edge-hiding-robe", "named artifact exposes header.named")

	var manual_item := {
		"kind": "cong_phap",
		"name": "Canh Kim Địa Quyết",
		"tech_id": "dia_kim",
		"tech_kind": "main",
		"tier": 2,
		"layers": 12,
		"names": ["kim"],
	}
	var manual_card: Dictionary = ItemCard.build(gd, manual_item)
	assert_eq(str(manual_card.header.get("tech_id", "")), "dia_kim", "cong_phap manual exposes header.tech_id")

	var bp_item := {
		"kind": "artifact_blueprint",
		"name": "Blueprint: Edge-Hiding Robe",
		"template": "blade-edge-hiding-robe",
		"grade": 2,
	}
	var bp_card: Dictionary = ItemCard.build(gd, bp_item)
	assert_eq(
		str(bp_card.header.get("blueprint_id", "")),
		"blade-edge-hiding-robe",
		"artifact_blueprint exposes header.blueprint_id"
	)


func test_item_card_view_renders_lore_vi_en_and_omits_on_procedural() -> void:
	var gd := game_data()
	LinkStyle.configure(Dictionary(gd.file("ui_hud").get("link_styles", {})))
	var loc: Loc = _make_isolated_loc("card_view")

	# 1. Named artifact in VI then EN
	var named_card: Dictionary = ItemCard.build(gd, {
		"kind": "artifact",
		"name": "Edge-Hiding Robe",
		"base": "dao_bao",
		"grade": 2,
		"tier": 1,
		"named": "blade-edge-hiding-robe",
		"defense": 42.0,
	})
	loc.set_locale("vi")
	var box_vi: VBoxContainer = auto_free(VBoxContainer.new())
	add_child(box_vi)
	ItemCardView.populate_body(box_vi, named_card, 360.0, false, true, false, loc)
	var lore_vi_ctl: RichTextLabel = box_vi.find_child("ItemCardLore", true, false) as RichTextLabel
	assert_true(lore_vi_ctl != null, "named artifact renders ItemCardLore in VI")
	assert_true(lore_vi_ctl.get_parsed_text().contains("Bạch Lộ"), "VI lore text displayed")
	assert_true(lore_vi_ctl.text.contains("[i]"), "ItemCardLore uses italic BBCode")
	assert_eq(lore_vi_ctl.mouse_filter, Control.MOUSE_FILTER_IGNORE, "ItemCardLore ignores mouse hits")

	loc.set_locale("en")
	var box_en: VBoxContainer = auto_free(VBoxContainer.new())
	add_child(box_en)
	ItemCardView.populate_body(box_en, named_card, 360.0, false, true, false, loc)
	var lore_en_ctl: RichTextLabel = box_en.find_child("ItemCardLore", true, false) as RichTextLabel
	assert_true(lore_en_ctl != null, "named artifact renders ItemCardLore in EN")
	assert_true(lore_en_ctl.get_parsed_text().contains("White Dew"), "EN lore text displayed")

	# 2. Technique manual + granted combat art lore
	var manual_card: Dictionary = ItemCard.build(gd, {
		"kind": "cong_phap",
		"name": "Canh Kim Địa Quyết",
		"tech_id": "dia_kim",
		"tech_kind": "main",
		"tier": 2,
		"layers": 12,
		"names": ["kim"],
		"abilities": [{"ability_id": "a-branch-in-spring", "unlock_layer": 3}],
	})
	var box_cp: VBoxContainer = auto_free(VBoxContainer.new())
	add_child(box_cp)
	ItemCardView.populate_body(box_cp, manual_card, 360.0, false, true, false, loc)
	var cp_lore: RichTextLabel = box_cp.find_child("ItemCardLore", true, false) as RichTextLabel
	assert_true(cp_lore != null and cp_lore.get_parsed_text().contains("bronze rubbing"), "cong_phap ItemCardLore rendered")
	var grant_lore: RichTextLabel = box_cp.find_child("GrantArtLore", true, false) as RichTextLabel
	assert_true(grant_lore != null and grant_lore.get_parsed_text().contains("willow shedding frost"), "granted combat art lore rendered")

	# 3. Blueprint resolves items_named lore via blueprint_id
	var bp_card: Dictionary = ItemCard.build(gd, {
		"kind": "artifact_blueprint",
		"name": "Blueprint: Edge-Hiding Robe",
		"template": "blade-edge-hiding-robe",
		"grade": 2,
	})
	var box_bp: VBoxContainer = auto_free(VBoxContainer.new())
	add_child(box_bp)
	ItemCardView.populate_body(box_bp, bp_card, 360.0, false, true, false, loc)
	var bp_lore: RichTextLabel = box_bp.find_child("ItemCardLore", true, false) as RichTextLabel
	assert_true(bp_lore != null and bp_lore.get_parsed_text().contains("White Dew"), "artifact_blueprint resolves items_named lore")

	# 4. Procedural artifact omits LoreSection gracefully
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var proc_art: Dictionary = ItemFactory.new(gd).artifact(rng, 0, 0, "kim", "phi_kiem")
	var proc_card: Dictionary = ItemCard.build(gd, proc_art)
	var box_proc: VBoxContainer = auto_free(VBoxContainer.new())
	add_child(box_proc)
	ItemCardView.populate_body(box_proc, proc_card, 360.0, false, true, false, loc)
	assert_true(box_proc.find_child("LoreSection", true, false) == null, "procedural artifact omits LoreSection")
	assert_true(box_proc.find_child("ItemCardLore", true, false) == null, "procedural artifact omits ItemCardLore")

	# 5. Raw Market/Barter view helper resolve_item_lore()
	assert_true(
		ItemCardView.resolve_item_lore({"kind": "cong_phap", "item": {"kind": "cong_phap", "tech_id": "dia_kim"}}, loc).contains("bronze rubbing"),
		"resolve_item_lore resolves nested cong_phap tech_id"
	)
	assert_eq(
		ItemCardView.resolve_item_lore({"kind": "material", "name": "Iron Ore"}, loc),
		"",
		"resolve_item_lore returns empty string for non-lore material"
	)


func test_tooltip_layer_renders_standard_and_item_card_lore_and_omits_when_absent() -> void:
	var gd := game_data()
	LinkStyle.configure(Dictionary(gd.file("ui_hud").get("link_styles", {})))
	var loc: Loc = _make_isolated_loc("tip_layer")
	loc.set_locale("vi")

	var layer: TooltipLayer = auto_free(TooltipLayer.new())
	layer.loc = loc
	add_child(layer)

	# 1. Standard dictionary tooltip WITH lore (FightScreen / CharacterWindow / RefiningWindow / Market / Barter)
	var art_lore: String = loc.resolve_optional_data("combat_library", "a-branch-in-spring", "lore")
	layer.chain.open_keyboard("art_1", {
		"title": "Xuân Phát Chi",
		"fact": "Cooldown 4.0 s",
		"summary": "Wood · Spiritual",
		"lines": ["Deals wood damage."],
		"lore": art_lore,
	})
	layer._sync()
	var card_with: Control = layer.view(0)
	assert_true(card_with != null, "standard tooltip with lore built")
	var tip_lore: RichTextLabel = card_with.find_child("TooltipLore", true, false) as RichTextLabel
	assert_true(tip_lore != null, "TooltipLore RichTextLabel rendered")
	assert_true(tip_lore.get_parsed_text().contains("cành liễu gãy sương"), "TooltipLore renders VI art lore")
	assert_true(card_with.find_child("LoreDivider", true, false) != null, "LoreDivider separates mechanics from lore")
	assert_eq(tip_lore.mouse_filter, Control.MOUSE_FILTER_IGNORE, "TooltipLore does not intercept pointer hits")

	# 2. Standard dictionary tooltip WITHOUT lore omits TooltipLore and LoreDivider
	layer.chain.close_all()
	layer.chain.open_keyboard("plain_1", {
		"title": "Plain Tip",
		"summary": "Just mechanics.",
	})
	layer._sync()
	var card_plain: Control = layer.view(0)
	assert_true(card_plain != null, "plain tooltip built")
	assert_true(card_plain.find_child("TooltipLore", true, false) == null, "plain tooltip omits TooltipLore")
	assert_true(card_plain.find_child("LoreDivider", true, false) == null, "plain tooltip omits LoreDivider")

	# 3. ItemCard branch on TooltipLayer threads layer.loc into ItemCardView
	layer.chain.close_all()
	var named_card: Dictionary = ItemCard.build(gd, {
		"kind": "artifact",
		"name": "Tàng Nhận Đạo Bào",
		"base": "dao_bao",
		"grade": 2,
		"tier": 1,
		"named": "blade-edge-hiding-robe",
		"defense": 42.0,
	})
	layer.chain.open_keyboard("item_1", {
		"title": "Tàng Nhận Đạo Bào",
		"item_card": named_card,
	})
	layer._sync()
	var card_ic: Control = layer.view(0)
	var ic_lore: RichTextLabel = card_ic.find_child("ItemCardLore", true, false) as RichTextLabel
	assert_true(ic_lore != null and ic_lore.get_parsed_text().contains("Bạch Lộ"), "TooltipLayer item_card passes layer.loc to ItemCardView")


func test_auction_lot_view_shape_resolves_lore() -> void:
	var loc: Loc = _make_isolated_loc("auction_lot")
	var named_lot := {
		"lot_id": "lot_1",
		"item_id": "it_robe_1",
		"name": "Edge-Hiding Robe",
		"kind": "artifact",
		"named": "blade-edge-hiding-robe",
		"tech_id": "",
		"template": "",
	}
	var manual_lot := {
		"lot_id": "lot_2",
		"item_id": "it_cp_2",
		"name": "Canh Kim Địa Quyết",
		"kind": "cong_phap",
		"named": "",
		"tech_id": "dia_kim",
		"template": "",
	}
	var bp_lot := {
		"lot_id": "lot_3",
		"item_id": "it_bp_3",
		"name": "Blueprint: Edge-Hiding Robe",
		"kind": "artifact_blueprint",
		"named": "",
		"tech_id": "",
		"template": "blade-edge-hiding-robe",
	}
	var proc_lot := {
		"lot_id": "lot_4",
		"item_id": "it_proc_4",
		"name": "Iron Sword",
		"kind": "artifact",
		"named": "",
		"tech_id": "",
		"template": "",
	}

	loc.set_locale("vi")
	assert_true(
		ItemCardView.resolve_item_lore(named_lot, loc).contains("Bạch Lộ"),
		"auction lot with named resolves VI items_named lore"
	)
	assert_true(
		ItemCardView.resolve_item_lore(manual_lot, loc).contains("bản khắc đồng"),
		"auction lot with tech_id resolves VI items_cong_phap lore"
	)
	assert_true(
		ItemCardView.resolve_item_lore(bp_lot, loc).contains("Bạch Lộ"),
		"auction lot with blueprint template resolves VI items_named lore"
	)
	assert_eq(
		ItemCardView.resolve_item_lore(proc_lot, loc),
		"",
		"procedural auction lot returns empty string cleanly"
	)

	loc.set_locale("en")
	assert_true(
		ItemCardView.resolve_item_lore(named_lot, loc).contains("White Dew"),
		"auction lot with named resolves EN items_named lore"
	)
	assert_true(
		ItemCardView.resolve_item_lore(manual_lot, loc).contains("bronze rubbing"),
		"auction lot with tech_id resolves EN items_cong_phap lore"
	)
	assert_true(
		ItemCardView.resolve_item_lore(bp_lot, loc).contains("White Dew"),
		"auction lot with blueprint template resolves EN items_named lore"
	)


func test_bbcode_brackets_escaped_in_item_card_view_and_tooltip_layer_lore() -> void:
	var gd := game_data()
	LinkStyle.configure(Dictionary(gd.file("ui_hud").get("link_styles", {})))
	var loc: Loc = _make_isolated_loc("bbcode_esc")
	loc.set_locale("en")
	var raw_bracket_lore: String = "Stamped [Seal-IV] beside [b]unparsed[/b] kiln tally."

	# 1. ItemCardView explicit lore escaping
	var card: Dictionary = {
		"header": {"name": "Kiln Tally Seal", "rarity": 2},
		"lore": raw_bracket_lore,
	}
	var box: VBoxContainer = auto_free(VBoxContainer.new())
	add_child(box)
	ItemCardView.populate_body(box, card, 360.0, false, true, false, loc)
	var ic_lore: RichTextLabel = box.find_child("ItemCardLore", true, false) as RichTextLabel
	assert_true(ic_lore != null, "ItemCardLore built for bracketed lore")
	assert_true(ic_lore.text.contains("[lb]Seal-IV]"), "ItemCardView escapes '[' as '[lb]'")
	assert_true(ic_lore.text.contains("[lb]b]unparsed[lb]/b]"), "ItemCardView escapes BBCode tags in lore")
	assert_eq(
		ic_lore.get_parsed_text(),
		raw_bracket_lore,
		"ItemCardView parsed text preserves literal brackets verbatim"
	)

	# 2. TooltipLayer standard dict lore escaping
	var layer: TooltipLayer = auto_free(TooltipLayer.new())
	layer.loc = loc
	add_child(layer)
	layer.chain.open_keyboard("bb_tip", {
		"title": "Kiln Tally Seal",
		"summary": "A marked iron tally.",
		"lore": raw_bracket_lore,
	})
	layer._sync()
	var tip_card: Control = layer.view(0)
	assert_true(tip_card != null, "TooltipLayer card built for bracketed lore")
	var tip_lore: RichTextLabel = tip_card.find_child("TooltipLore", true, false) as RichTextLabel
	assert_true(tip_lore != null, "TooltipLore built for bracketed lore")
	assert_true(tip_lore.text.contains("[lb]Seal-IV]"), "TooltipLayer escapes '[' as '[lb]'")
	assert_true(tip_lore.text.contains("[lb]b]unparsed[lb]/b]"), "TooltipLayer escapes BBCode tags in lore")
	assert_eq(
		tip_lore.get_parsed_text(),
		raw_bracket_lore,
		"TooltipLayer parsed text preserves literal brackets verbatim"
	)


func test_item_card_view_loc_override_forwards_en_vs_vi_independently() -> void:
	var gd := game_data()
	LinkStyle.configure(Dictionary(gd.file("ui_hud").get("link_styles", {})))
	var ov_root: String = _make_tmp_dir("loc_fwd")
	_write_json(ov_root.path_join("vi/items_named.json"), {
		"schema_version": 1,
		"locale": "vi",
		"domain": "items_named",
		"records": {
			"blade-edge-hiding-robe": {
				"name": "Tàng Nhận Đạo Bào",
				"lore": "Thợ may phường áo xám ở Bạch Lộ khâu lót gấu bằng sợi gai dầu."
			}
		}
	})
	_write_json(ov_root.path_join("en/items_named.json"), {
		"schema_version": 1,
		"locale": "en",
		"domain": "items_named",
		"records": {
			"blade-edge-hiding-robe": {
				"name": "Edge-Hiding Robe",
				"lore": "A grey-cloth tailor in White Dew lined the hem with hemp thread."
			}
		}
	})
	var cfg: Dictionary = gd.file("l10n_config").duplicate(true)
	var loc_en := Loc.new(cfg, TranslationDomain.new(), Loc.DEFAULT_CATALOG_DIR, ov_root, gd)
	loc_en.set_locale("en")
	var loc_vi := Loc.new(cfg, TranslationDomain.new(), Loc.DEFAULT_CATALOG_DIR, ov_root, gd)
	loc_vi.set_locale("vi")

	var card: Dictionary = {
		"header": {
			"name": "Edge-Hiding Robe",
			"rarity": 3,
			"named": "blade-edge-hiding-robe",
		},
		"compare": {
			"against_slot": "weapon",
			"against_name": "Iron Blade",
			"rows": [{"label": "ATK", "mine": 42.0, "delta": 12.0}],
		},
		"effects": [
			{"name": "Silent Draw", "rule": "Strikes first.", "closes": "Cannot parry."}
		],
		"set": {
			"name": "Grey Loom",
			"worn": 1,
			"total": 2,
			"bonuses": [
				{
					"pieces": 2,
					"active": false,
					"lines": [],
					"effect_name": "Loom Hum",
					"effect_rule": "Steadies breathing."
				}
			],
		},
	}

	var box_en: VBoxContainer = auto_free(VBoxContainer.new())
	var box_vi: VBoxContainer = auto_free(VBoxContainer.new())
	add_child(box_en)
	add_child(box_vi)
	ItemCardView.populate_body(box_en, card, 360.0, false, true, false, loc_en)
	ItemCardView.populate_body(box_vi, card, 360.0, false, true, false, loc_vi)

	# Compare header + slot label forwarded via loc_override (both via populate_body and standalone build_compare)
	var cmp_en: Label = box_en.find_child("CompareHeader", true, false) as Label
	var cmp_vi: Label = box_vi.find_child("CompareHeader", true, false) as Label
	assert_true(cmp_en != null and cmp_vi != null, "CompareHeader built in both locales")
	assert_true(cmp_en.text.contains("Weapon"), "EN build_compare forwards loc_override to slot label: %s" % cmp_en.text)
	assert_true(cmp_vi.text.contains("Binh khí"), "VI build_compare forwards loc_override to slot label: %s" % cmp_vi.text)
	assert_true(cmp_en.text != cmp_vi.text, "EN and VI CompareHeader differ via loc_override")

	var standalone_vi: VBoxContainer = auto_free(ItemCardView.build_compare(card.compare, 360.0, false, false, loc_vi))
	add_child(standalone_vi)
	var standalone_vi_hdr: Label = standalone_vi.find_child("CompareHeader", true, false) as Label
	assert_true(
		standalone_vi_hdr != null and standalone_vi_hdr.text.contains("Binh khí"),
		"standalone build_compare forwards loc_override"
	)

	# Effect card trade-off label forwarded via loc_override
	var eff_en: Control = box_en.find_child("EffectCard", true, false) as Control
	var eff_vi: Control = box_vi.find_child("EffectCard", true, false) as Control
	var eff_rtl_en: Array[Node] = eff_en.find_children("*", "RichTextLabel", true, false)
	var eff_rtl_vi: Array[Node] = eff_vi.find_children("*", "RichTextLabel", true, false)
	assert_true(not eff_rtl_en.is_empty() and not eff_rtl_vi.is_empty(), "EffectCard trade-off RichTextLabel present")
	assert_true(
		(eff_rtl_en[0] as RichTextLabel).get_parsed_text().contains("Trade-off:"),
		"EN _make_effect_card forwards loc_override"
	)
	assert_true(
		(eff_rtl_vi[0] as RichTextLabel).get_parsed_text().contains("Đánh đổi:"),
		"VI _make_effect_card forwards loc_override"
	)

	# Set section pieces/effect prefix forwarded via loc_override
	var set_en: Control = box_en.find_child("SetBonuses", true, false) as Control
	var set_vi: Control = box_vi.find_child("SetBonuses", true, false) as Control
	var set_rtl_en: Array[Node] = set_en.find_children("*", "RichTextLabel", true, false)
	var set_rtl_vi: Array[Node] = set_vi.find_children("*", "RichTextLabel", true, false)
	assert_true(not set_rtl_en.is_empty() and not set_rtl_vi.is_empty(), "SetBonuses RichTextLabel present")
	var set_txt_en: String = (set_rtl_en[0] as RichTextLabel).get_parsed_text()
	var set_txt_vi: String = (set_rtl_vi[0] as RichTextLabel).get_parsed_text()
	assert_true(set_txt_en.contains("2 pieces") and set_txt_en.contains("Effect:"), "EN _make_set_section forwards loc_override: %s" % set_txt_en)
	assert_true(set_txt_vi.contains("2 món") and set_txt_vi.contains("Hiệu ứng:"), "VI _make_set_section forwards loc_override: %s" % set_txt_vi)

	# Provenance lore forwarded via loc_override
	var lore_en: RichTextLabel = box_en.find_child("ItemCardLore", true, false) as RichTextLabel
	var lore_vi: RichTextLabel = box_vi.find_child("ItemCardLore", true, false) as RichTextLabel
	assert_true(lore_en != null and lore_en.get_parsed_text().contains("White Dew"), "EN lore resolved via loc_override")
	assert_true(lore_vi != null and lore_vi.get_parsed_text().contains("Bạch Lộ"), "VI lore resolved via loc_override")
