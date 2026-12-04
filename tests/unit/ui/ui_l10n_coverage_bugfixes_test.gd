extends DaoTestSuite
## Regression & L10N coverage tests for BUG-0009 and BUG-0030 across UI screens/windows:
## verifies en vs vi catalog coverage, parameterized formatting, and elimination of
## hardcoded English tables/enums across TalismanScreen, ItemCardView, CodexWindow,
## CharacterWindow, ProvinceWindow, RefiningWindow, AbodeScreen, MarketWindow, and MapScreen.

const _ItemCardView := preload("res://src/ui/windows/item_card_view.gd")
const _TalismanScreen := preload("res://src/ui/windows/talisman_screen.gd")
const _CodexWindow := preload("res://src/ui/windows/codex_window.gd")
const _CharacterWindow := preload("res://src/ui/windows/character_window.gd")
const _ProvinceWindow := preload("res://src/ui/windows/province_window.gd")
const _RefiningWindow := preload("res://src/ui/windows/refining_window.gd")


func _make_loc() -> Loc:
	var gd: GameData = game_data()
	return Loc.new(gd.file("l10n_config"), TranslationDomain.new(), Loc.DEFAULT_CATALOG_DIR, Loc.DEFAULT_OVERLAY_ROOT, gd)


func _assert_clean_text(txt: String, label: String) -> void:
	assert_false(txt.strip_edges().is_empty(), "%s must not be empty" % label)
	assert_false(txt.contains("[MISSING:"), "%s must not contain [MISSING:]: %s" % [label, txt])
	assert_false(txt.contains("{"), "%s must not have unsubstituted placeholder: %s" % [label, txt])


func test_bug0009_and_bug0030_catalog_keys_en_vs_vi() -> void:
	var loc: Loc = _make_loc()
	var sample_cases: Array[Dictionary] = [
		# BUG-0009 sample keys
		{"key": "ui.economy.title_world", "params": {}},
		{"key": "ui.economy.tab.goods", "params": {}},
		{"key": "ui.economy.tooltip.local_price", "params": {"mult": "1.2x", "price": "120", "scarcity": "Cao"}},
		{"key": "ui.economy.summary.markets_tip_fact", "params": {"markets": "5", "links": "8"}},
		# BUG-0030 shared/screen keys
		{"key": "ui.common.retry", "params": {}},
		{"key": "ui.common.yes", "params": {}},
		{"key": "ui.common.no", "params": {}},
		{"key": "ui.common.unknown", "params": {}},
		{"key": "ui.map.economy", "params": {}},
		{"key": "ui.map.mode_tip.terrain", "params": {}},
		{"key": "ui.map.not_in_greybox", "params": {}},
		{"key": "ui.map.not_in_game_screens", "params": {}},
		{"key": "ui.market.world_economy_summary", "params": {}},
		{"key": "ui.talisman.screen_title", "params": {}},
		{"key": "ui.talisman.tab_draw", "params": {}},
		{"key": "ui.talisman.tab_seal", "params": {}},
		{"key": "ui.talisman.seal.gate_realm", "params": {"mark": "✓", "realm": "Kết Đan"}},
		{"key": "ui.item_card.unique_effects", "params": {}},
		{"key": "ui.item_card.vs_equipped_slot", "params": {"slot": "Binh Khí", "name": "Thanh Kiếm"}},
		{"key": "ui.achievements.elig_line.normal", "params": {"status": "OK"}},
		{"key": "ui.achievements.root_tier.title", "params": {"n": 5}},
		{"key": "ui.codex.achievements_count", "params": {"earned": 4, "total": 20}},
		{"key": "ui.refining.window_title", "params": {}},
		{"key": "ui.refining.blocker.blueprint_unknown", "params": {}},
		{"key": "ui.refining.commit.btn_raise_tier", "params": {"fuel": "120"}},
	]
	for rec in sample_cases:
		var k: String = str(rec["key"])
		var p: Dictionary = Dictionary(rec["params"])
		loc.set_locale("en")
		var en_txt: String = loc.t(k, p)
		loc.set_locale("vi")
		var vi_txt: String = loc.t(k, p)
		_assert_clean_text(en_txt, "en:%s" % k)
		_assert_clean_text(vi_txt, "vi:%s" % k)
		assert_str(vi_txt).is_not_equal(en_txt)


func test_item_card_and_talisman_screen_en_vs_vi() -> void:
	var loc: Loc = _make_loc()

	# ItemCardView static helpers accept loc_override cleanly
	loc.set_locale("en")
	var en_role: String = _ItemCardView.talisman_role_badge({"talisman_category": "slotted_combat", "slotted_in_combat": true}, {}, loc)
	var en_slot: String = _ItemCardView._slot_label("weapon", loc)
	var en_plate: PanelContainer = auto_free(_ItemCardView.make_natal_tile_badge(true, false, loc))

	loc.set_locale("vi")
	var vi_role: String = _ItemCardView.talisman_role_badge({"talisman_category": "slotted_combat", "slotted_in_combat": true}, {}, loc)
	var vi_slot: String = _ItemCardView._slot_label("weapon", loc)
	var vi_plate: PanelContainer = auto_free(_ItemCardView.make_natal_tile_badge(true, false, loc))

	_assert_clean_text(en_role, "en role")
	_assert_clean_text(vi_role, "vi role")
	assert_str(vi_role).is_not_equal(en_role)
	_assert_clean_text(en_slot, "en slot")
	_assert_clean_text(vi_slot, "vi slot")
	assert_str(vi_slot).is_not_equal(en_slot)
	assert_str(vi_plate.accessibility_name).is_not_equal(en_plate.accessibility_name)

	# TalismanScreen instance localization in vi vs en
	var ts = auto_free(_TalismanScreen.new())
	loc.set_locale("en")
	ts.loc = loc
	var en_chip: String = ts._category_chip_label("fight_prep")
	var en_pat: String = ts._pattern_chip_label("codex_only")
	var en_bd: Dictionary = _TalismanScreen.format_breakdown_steps({"steps": [{"op": "clamp", "after": 0.95}], "total": 0.95}, "", loc)

	loc.set_locale("vi")
	ts.loc = loc
	var vi_chip: String = ts._category_chip_label("fight_prep")
	var vi_pat: String = ts._pattern_chip_label("codex_only")
	var vi_bd: Dictionary = _TalismanScreen.format_breakdown_steps({"steps": [{"op": "clamp", "after": 0.95}], "total": 0.95}, "", loc)

	_assert_clean_text(en_chip, "en talisman chip")
	_assert_clean_text(vi_chip, "vi talisman chip")
	assert_str(vi_chip).is_not_equal(en_chip)
	assert_str(vi_pat).is_not_equal(en_pat)
	var en_joined: String = str(en_bd.get("title", "")) + "\n" + "\n".join(Array(en_bd.get("lines", [])))
	var vi_joined: String = str(vi_bd.get("title", "")) + "\n" + "\n".join(Array(vi_bd.get("lines", [])))
	assert_str(vi_joined).is_not_equal(en_joined)
	assert_false(vi_joined.contains("Breakdown"))


func test_codex_character_province_and_refining_localization() -> void:
	var loc: Loc = _make_loc()

	# CodexWindow
	var codex = auto_free(_CodexWindow.new())
	loc.set_locale("en")
	codex.loc = loc
	var en_elig: String = codex._ui_text("ui.achievements.elig.eligible")
	loc.set_locale("vi")
	codex.loc = loc
	var vi_elig: String = codex._ui_text("ui.achievements.elig.eligible")
	_assert_clean_text(en_elig, "en codex")
	_assert_clean_text(vi_elig, "vi codex")
	assert_str(vi_elig).is_not_equal(en_elig)

	# CharacterWindow: archetypes, tie_kinds, guard reads & guard spec
	var cw = auto_free(_CharacterWindow.new())
	var raw_archetypes: Array[String] = ["kiem_tu", "dan_su", "the_tu", "tran_su", "linh_thuc_su", "phap_tu", "tan_tu"]
	var raw_ties: Array[String] = ["kin", "master", "disciple", "ket_nghia", "dao_lu", "companion", "friend", "rival", "debt", "enmity", "feud"]
	var spec: Array = [
		{"read": "own.hp_share", "op": "<=", "value": 0.50},
		{"read": "fight.time", "op": ">=", "value": 4.0},
	]
	for arch in raw_archetypes:
		loc.set_locale("en")
		cw.loc = loc
		var en_a: String = cw._localize_archetype(arch)
		loc.set_locale("vi")
		cw.loc = loc
		var vi_a: String = cw._localize_archetype(arch)
		assert_false(en_a == arch or vi_a == arch, "archetype %s must not stay raw token" % arch)
		assert_str(vi_a).is_not_equal(en_a)
	for tk in raw_ties:
		loc.set_locale("en")
		cw.loc = loc
		var en_t: String = cw._localize_tie_kind(tk)
		loc.set_locale("vi")
		cw.loc = loc
		var vi_t: String = cw._localize_tie_kind(tk)
		assert_false(en_t == tk or vi_t == tk, "tie_kind %s must not stay raw token" % tk)
		assert_str(vi_t).is_not_equal(en_t)

	loc.set_locale("en")
	cw.loc = loc
	var en_guard_lbl: String = cw._guard_read_label("fight.time", "Fight Time (s)")
	var en_spec: String = _CharacterWindow.format_guard_spec(spec, "AND", loc)
	loc.set_locale("vi")
	cw.loc = loc
	var vi_guard_lbl: String = cw._guard_read_label("fight.time", "Fight Time (s)")
	var vi_spec: String = _CharacterWindow.format_guard_spec(spec, "AND", loc)
	assert_str(vi_guard_lbl).is_not_equal(en_guard_lbl)
	assert_str(vi_spec).is_not_equal(en_spec)
	assert_false(vi_spec.contains(" AND "))
	assert_true(vi_spec.contains("VÀ"))

	# ProvinceWindow static helpers
	loc.set_locale("en")
	var en_sec: String = _ProvinceWindow._section_label("works", loc)
	var en_kind: String = _ProvinceWindow._kind_label("great_seat", loc)
	var en_good: String = _ProvinceWindow.good_name("herb2", loc)
	loc.set_locale("vi")
	var vi_sec: String = _ProvinceWindow._section_label("works", loc)
	var vi_kind: String = _ProvinceWindow._kind_label("great_seat", loc)
	var vi_good: String = _ProvinceWindow.good_name("herb2", loc)
	assert_str(vi_sec).is_not_equal(en_sec)
	assert_str(vi_kind).is_not_equal(en_kind)
	assert_str(vi_good).is_not_equal(en_good)

	# RefiningWindow natal tenure & grade/rarity
	var rw = auto_free(_RefiningWindow.new())
	loc.set_locale("en")
	rw.loc = loc
	var en_ten: String = _RefiningWindow.format_natal_tenure(14, loc)
	var en_rar: String = rw._rarity_word(2)
	loc.set_locale("vi")
	rw.loc = loc
	var vi_ten: String = _RefiningWindow.format_natal_tenure(14, loc)
	var vi_rar: String = rw._rarity_word(2)
	assert_str(en_ten).is_equal("3 years, 2 seasons")
	assert_str(vi_ten).is_equal("3 năm, 2 mùa")
	assert_str(vi_rar).is_not_equal(en_rar)


func test_cr3_fight_screen_rules_non_fire_blind_badge_natal_tn_and_succession_en_vs_vi() -> void:
	var loc: Loc = _make_loc()

	# 1. FightScreen rule tooltips, blind badge, non-fire reasons, and filter tooltips in EN vs VI
	var fs: FightScreen = auto_free(FightScreen.new())
	var ce_rules: Dictionary = GameQuery.combat_engine_rules(game_data())
	fs.configure({"engine_rules": ce_rules})

	loc.set_locale("en")
	fs.loc = loc
	fs.refresh_locale()
	var en_blind: String = fs._blind_badge_text()
	var en_fire_b: Dictionary = fs._stack_chip("A", "fire", {"n": 3.0, "until": 5000.0}, true)
	var en_fire_d: Dictionary = fs._stack_chip("B", "fire", {"n": 2.0, "until": 5000.0}, false)
	var en_bleed: Dictionary = fs._status_chip("bleed", {"stacks": 2.0, "until": 4000.0})
	var en_silence: Dictionary = fs._status_chip("silence", {"stacks": 1.0, "until": 3000.0})
	var en_sundered: Dictionary = fs._status_chip("sundered", {"stacks": 2.0, "until": 4000.0})
	var en_filter_tip: String = str((fs._filter_buttons["damage"] as Control).get_meta(TooltipLayer.META, ""))

	loc.set_locale("vi")
	fs.loc = loc
	fs.refresh_locale()
	var vi_blind: String = fs._blind_badge_text()
	var vi_fire_b: Dictionary = fs._stack_chip("A", "fire", {"n": 3.0, "until": 5000.0}, true)
	var vi_fire_d: Dictionary = fs._stack_chip("B", "fire", {"n": 2.0, "until": 5000.0}, false)
	var vi_bleed: Dictionary = fs._status_chip("bleed", {"stacks": 2.0, "until": 4000.0})
	var vi_silence: Dictionary = fs._status_chip("silence", {"stacks": 1.0, "until": 3000.0})
	var vi_sundered: Dictionary = fs._status_chip("sundered", {"stacks": 2.0, "until": 4000.0})
	var vi_filter_tip: String = str((fs._filter_buttons["damage"] as Control).get_meta(TooltipLayer.META, ""))

	assert_str(en_blind).is_equal("Blind · Prep OFF")
	assert_int(vi_blind.length()).is_less_equal(24)
	_assert_clean_text(vi_blind, "vi blind badge")
	assert_str(vi_blind).is_not_equal(en_blind)
	_assert_clean_text(en_filter_tip, "en filter tip")
	_assert_clean_text(vi_filter_tip, "vi filter tip")
	assert_false(en_filter_tip.contains("{kind}"))
	assert_false(vi_filter_tip.contains("{kind}"))

	for pair in [
		[str(en_fire_b["tip"]["summary"]), str(vi_fire_b["tip"]["summary"]), "fire buff summary"],
		[str(en_fire_b["tip"]["lines"][0]), str(vi_fire_b["tip"]["lines"][0]), "fire buff total"],
		[str(en_fire_d["tip"]["summary"]), str(vi_fire_d["tip"]["summary"]), "fire debuff summary"],
		[str(en_bleed["tip"]["summary"]), str(vi_bleed["tip"]["summary"]), "bleed summary"],
		[str(en_silence["tip"]["summary"]), str(vi_silence["tip"]["summary"]), "silence summary"],
		[str(en_sundered["tip"]["summary"]), str(vi_sundered["tip"]["summary"]), "sundered summary"],
		[str(en_bleed["tip"]["lines"][0]), str(vi_bleed["tip"]["lines"][0]), "bleed rule lines"],
	]:
		_assert_clean_text(str(pair[0]), "en " + str(pair[2]))
		_assert_clean_text(str(pair[1]), "vi " + str(pair[2]))
		assert_str(str(pair[1])).is_not_equal(str(pair[0]))

	for code in FightScreen.NON_FIRE_REASON_LABELS.keys():
		loc.set_locale("en")
		var en_r: String = fs._non_fire_reason_label(str(code))
		loc.set_locale("vi")
		var vi_r: String = fs._non_fire_reason_label(str(code))
		assert_str(en_r).is_equal(str(FightScreen.NON_FIRE_REASON_LABELS[code]))
		_assert_clean_text(vi_r, "vi non_fire " + str(code))
		assert_str(vi_r).is_not_equal(en_r)

	# 2. RefiningWindow.format_natal_tenure singular vs plural via Loc.tn
	loc.set_locale("en")
	assert_str(_RefiningWindow.format_natal_tenure(5, loc)).is_equal("1 year, 1 season")
	assert_str(_RefiningWindow.format_natal_tenure(14, loc)).is_equal("3 years, 2 seasons")
	loc.set_locale("vi")
	assert_str(_RefiningWindow.format_natal_tenure(5, loc)).is_equal("1 năm, 1 mùa")
	assert_str(_RefiningWindow.format_natal_tenure(14, loc)).is_equal("3 năm, 2 mùa")

	# 3. TalismanScreen.format_breakdown_steps supports Breakdown.to_dict() ops (=, +, x with pct, clamp)
	var bd := Breakdown.new("Draw chance")
	bd.base("Base", 0.50)
	bd.add("Workshop", 0.15)
	bd.add_pct("Skill", 20.0)
	bd.clamp_to(0.0, 0.70)
	loc.set_locale("en")
	var bd_en: Dictionary = _TalismanScreen.format_breakdown_steps(bd.to_dict(), "", loc)
	var bd_en_joined: String = str(bd_en.get("title", "")) + "\n" + "\n".join(Array(bd_en.get("lines", [])))
	assert_true(bd_en_joined.contains("Base: 0.5"))
	assert_true(bd_en_joined.contains("Workshop: +0.15"))
	assert_true(bd_en_joined.contains("+20.0%"))
	loc.set_locale("vi")
	var bd_vi: Dictionary = _TalismanScreen.format_breakdown_steps(bd.to_dict(), "", loc)
	var bd_vi_joined: String = str(bd_vi.get("title", "")) + "\n" + "\n".join(Array(bd_vi.get("lines", [])))
	assert_true(bd_vi_joined.contains("Base: 0,5"))
	assert_true(bd_vi_joined.contains("Workshop: +0,15"))
	assert_true(bd_vi_joined.contains("+20,0%"))

	# 4. SuccessionScreen free origin badge & accessibility_name EN vs VI
	var succ: SuccessionScreen = auto_free(SuccessionScreen.new())
	var succ_view := {
		"dead_name": "Elder",
		"playthrough_mode": "continue",
		"origins": [{"id": "tan_tu", "name": "Loose Cultivator", "desc": "Wandering path."}],
		"heirs": [],
		"can_confirm": true,
		"can_end": true,
	}
	loc.set_locale("en")
	succ.loc = loc
	succ.show_view(succ_view, "", false)
	var en_ob := succ.find_child("Origin_tan_tu", true, false) as Button
	assert_object(en_ob).is_not_null()
	assert_true(en_ob.text.contains("[Free]"))
	assert_true(en_ob.accessibility_name.contains("free origin"))

	loc.set_locale("vi")
	succ.loc = loc
	succ.show_view(succ_view, "", false)
	var vi_ob := succ.find_child("Origin_tan_tu", true, false) as Button
	assert_object(vi_ob).is_not_null()
	assert_true(vi_ob.text.contains("[Miễn phí]"))
	assert_true(vi_ob.accessibility_name.contains("xuất thân miễn phí"))
