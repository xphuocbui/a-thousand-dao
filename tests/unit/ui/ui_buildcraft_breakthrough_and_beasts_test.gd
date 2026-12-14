extends DaoTestSuite
## Wave 3 Lane W3-B — Gameplay & Game Feel Polish Campaign R2 UI verification:
## 1. Unified Breakthrough Confirmation (`Tĩnh Thất`, `Hộ Pháp`, post-failure `tam_ma`/backlash,
##    lethal warning, Cap #23 default-off `burn_life` checkbox, live quote refresh, `[confirm_bare, use_talisman, burn_life]`)
##    and `dan_doc` immunity + cleanse potency floor in CharacterWindow & TribulationScreen.
## 2. 1-Click "Watch Sample Spar (Typical / Top-End)" + Zero-Consume Prep Sandbox toggle,
##    `focus_art_guard(art_id)` Autopsy jump, and partial-fill diagram validity in CharacterWindow.
## 3. Ascension Wave 4 Heavenly Gate (`realm_barrier` / `tk_asc_*`) Celestial/Void-Gold climax styling in TribulationScreen.
## 4. `focus_category` Way Attunement picker in WayGlimpseModal, Way/SideTree `build_delta` 1-line
##    preview ribbons (`Δ Power · matched arts · Δ Qi OOM`), and atomic `allocate_dao_do_plan` apply
##    with uncommitted-plan preservation + inline error notice on failure in DaoDoScreen.
## 5. Multi-beast share penalties (`100% / 75% / 55%`), art-stack synergy match badges, prepaid feed
##    readout, and "Feed Monster Core" (`feed_beast_core`) action in BeastsWindow.

static var _gd_cache: GameData = null


static func _gd() -> GameData:
	if _gd_cache == null:
		_gd_cache = GameData.load_from("res://assets/data")
	return _gd_cache


static func _loc_en() -> Loc:
	var gd: GameData = _gd()
	var cfg: Dictionary = gd.file("l10n_config") if gd.registry.has_file("l10n_config") else {}
	var l := Loc.new(cfg, TranslationDomain.new(), Loc.DEFAULT_CATALOG_DIR, Loc.DEFAULT_OVERLAY_ROOT, gd)
	l.set_locale("en")
	return l


static func _collect_texts(root: Node) -> String:
	var parts: PackedStringArray = PackedStringArray()
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is Label:
			var lt: String = (cur as Label).text
			if lt != "":
				parts.append(lt)
		elif cur is RichTextLabel:
			var rt: String = (cur as RichTextLabel).get_parsed_text()
			if rt != "":
				parts.append(rt)
		elif cur is Button:
			var bt: String = (cur as Button).text
			if bt != "":
				parts.append(bt)
		for ch in cur.get_children():
			stack.append(ch)
	return "\n".join(parts)


static func _assert_zero_builtin_tooltips(suite: DaoTestSuite, root: Node) -> void:
	for ctl in root.find_children("*", "Control", true, false):
		suite.assert_eq((ctl as Control).tooltip_text, "", "ADR-0005 zero built-in tooltip_text on %s" % ctl.name)


static func _sample_quote(opts: Dictionary) -> Dictionary:
	var use_tal: bool = bool(opts.get("use_talisman", true))
	var burn: bool = bool(opts.get("burn_life", false))
	var base_ch: float = 0.58 if use_tal else 0.43
	var retry_ch: float = 0.35
	var burn_comb: float = clampf(base_ch + (1.0 - base_ch) * retry_ch, 0.0, 1.0)
	return {
		"ok": true,
		"at_bottleneck": true,
		"is_pill": true,
		"is_bare": false,
		"chance": base_ch,
		"pill": {"id": "p_1", "name": "Trúc Cơ Đan", "quality": 3},
		"pill_id": "p_1",
		"use_talisman": use_tal,
		"talisman_available": true,
		"talisman_applied": use_tal,
		"talisman_tau": 0.15 if use_tal else 0.0,
		"gp_pavilion_active": true,
		"gp_pavilion_available": true,
		"gp_pavilion_affordable": true,
		"gp_pavilion_label": "Tĩnh Thất Lv.2",
		"gp_fee": 120,
		"gp_backlash_mult": 0.80,
		"protector": {
			"active": true,
			"protector_id": "npc_master",
			"protector_name": "Huyền Cơ Trưởng Lão",
			"bond_kind": "su_do",
			"tu_vi_loss_mult": 0.75,
			"tam_ma_gain_mult": 0.70,
			"breakthrough_chance_delta": 0.0,
		},
		"backlash_pre_fail": 5.0,
		"backlash_after_fail": 28.0,
		"backlash_after_fail_breakdown": {"total": 28.0, "steps": []},
		"projected_fail_tam_ma": 94.0,
		"projected_fail_tam_ma_gain": 18.0,
		"projected_fail_tu_vi_loss": 320.0,
		"backlash_death_threshold": 90.0,
		"failure_is_lethal": true,
		"lethal_chance": (1.0 - base_ch) * 0.28,
		"burn_life": burn,
		"burn_life_available": true,
		"burn_life_age_cost": 15.0,
		"age_cost_years": 15.0,
		"lifespan_remaining_before": 62.0,
		"lifespan_remaining_after": 47.0,
		"retry_chance": retry_ch,
		"burn_life_combined_chance": burn_comb,
		"combined_chance": burn_comb if burn else base_ch,
		"breakdown_dict": {"total": base_ch, "steps": []},
	}


static func _base_char_view(dan_doc_immune: bool = false) -> Dictionary:
	return {
		"id": "p_1",
		"is_player": true,
		"alive": true,
		"name": "Lâm Phong",
		"realm_index": 1,
		"realm_label": "Trúc Cơ Đại viên mãn",
		"age": 38.0,
		"lifespan": 100.0,
		"linh_thach": 500,
		"talents": [],
		"roots": {"tier": "Song linh căn", "speed": 1.2, "elements": [], "variants": []},
		"traits": [],
		"slots": [],
		"known": [],
		"speed_label": "fire = x1.00",
		"gear": [],
		"crafts": [],
		"dao_do": {"open": 4, "unspent": 1},
		"fate": {"origin": "Tán tu", "background": "", "birth_mode": "thien_dinh", "perks": []},
		"combat": [],
		"breakdowns": {},
		"vitals": [
			{
				"key": "dan_doc",
				"label": "Pill toxicity (đan độc)",
				"value": 65.0,
				"note": "immune (0% pill penalty)" if dan_doc_immune else "pills −65%",
				"dan_doc_immune": dan_doc_immune,
				"pill_penalty_pct": 0 if dan_doc_immune else 65,
				"pill_potency_mult": 1.0 if dan_doc_immune else 0.35,
				"cleanse_potency_floor": 0.30,
				"cleanse_potency_mult": 1.0 if dan_doc_immune else 0.35,
				"recovery_seasons": 4,
			}
		],
		"cultivation": {
			"tu_vi": 1000.0,
			"requirement": 1000.0,
			"rate": 18.0,
			"seasons_to_next": 0,
			"held": false,
			"top": false,
			"bottleneck": {
				"tu_vi": 1000.0,
				"bar_cost": 1000.0,
				"full": true,
				"condition": "",
				"pill": "Trúc Cơ Đan",
				"pill_quality": 3,
				"condition_met": true,
				"talisman": "held",
				"chance": 0.58,
				"backlash": 28.0,
				"bare_attempts": 0,
				"bare_cap": 3,
			},
		},
		"formations": {
			"slots": 4,
			"set": "ngu_hanh_tran",
			"reserve_cap": 0.45,
			"stones": 500,
			"lay": true,
			"fuel": 40,
			"reserved": 0.25,
			"shares": {"laid": 1.0, "carried": 0.7, "blind": 0.5},
			"event_waiting": false,
			"current": {
				"id": "ngu_hanh_tran",
				"name": "Five Elements Diagram",
				"name_vi": "Ngũ Hành Trận",
				"grade": 1,
				"open_nodes": 5,
				"total_nodes": 5,
				"placed_arts_count": 4,
				"level": 2,
				"level_eff": 2,
				"max_level": 5,
				"strength": 1.15,
				"reserve_share": 0.25,
				"idea": "",
				"taught_by": "",
				"nodes": [
					{"n": 1, "polarity": "+", "words": "+10% atk", "pos": [0, 0], "open": true, "unlock": 1, "art": "iron-spark", "art_name": "Iron Spark", "icon": "", "slot": 0},
					{"n": 2, "polarity": "+", "words": "+10% spd", "pos": [1, 0], "open": true, "unlock": 1, "art": "forked-light", "art_name": "Forked Light", "icon": "", "slot": 1},
					{"n": 3, "polarity": "+", "words": "+8% crit", "pos": [2, 0], "open": true, "unlock": 1, "art": "wind-slash", "art_name": "Wind Slash", "icon": "", "slot": 2},
					{"n": 4, "polarity": "+", "words": "+8% def", "pos": [1, 1], "open": true, "unlock": 1, "art": "stone-guard", "art_name": "Stone Guard", "icon": "", "slot": 3},
					{"n": 5, "polarity": "-", "words": "+6% cost", "pos": [1, -1], "open": true, "unlock": 2, "art": "", "art_name": "", "icon": "", "slot": -1},
				],
				"links": [],
				"figure": [],
			},
			"ambush_current": {},
			"known": [
				{
					"id": "ngu_hanh_tran",
					"name": "Five Elements Diagram",
					"name_vi": "Ngũ Hành Trận",
					"set": true,
					"ambush_set": false,
					"can": true,
					"reason": "",
					"placed_arts_count": 4,
					"saved_placement": ["iron-spark", "forked-light", "wind-slash", "stone-guard", ""],
					"view": {
						"id": "ngu_hanh_tran",
						"name": "Five Elements Diagram",
						"open_nodes": 5,
						"placed_arts_count": 4,
						"level_eff": 2,
						"nodes": [],
						"links": [],
						"figure": [],
					},
				}
			],
			"pool": [
				{"id": "iron-spark", "name": "Iron Spark", "icon": "", "tags": [], "node": 1},
				{"id": "forked-light", "name": "Forked Light", "icon": "", "tags": [], "node": 2},
			],
			"art_guards": {},
			"plain_order": ["iron-spark", "forked-light"],
		},
		"talisman_pouch": {
			"slotted_combat": [{"template": "loi_phu", "name": "Lôi Phù", "tier": 1, "per_fight_cap": 2, "unit_lt": 15}],
			"slotted_phu_bao": {"item_id": "pb_1", "name": "Lôi Đỉnh Phù Bảo", "charges": 3, "max_charges": 3, "tier": 2},
			"owned_combat": [],
			"owned_phu_baos": [],
		},
	}


# =============================================================================
# 1. Unified Breakthrough Quote, burn_life Toggle & dan_doc Immunity
# =============================================================================
func test_character_window_breakthrough_quote_burn_life_and_dan_doc_immunity() -> void:
	var cw: CharacterWindow = auto_free(CharacterWindow.new())
	cw.loc = _loc_en()
	cw.breakthrough_quote_reader = func(opts: Dictionary) -> Dictionary: return _sample_quote(opts)
	add_child(cw)
	cw.show_view(_base_char_view(true), "overview", false)

	var all_txt: String = _collect_texts(cw)
	assert_true(cw.find_child("BreakthroughPavilionRow", true, false) != null, "Tĩnh Thất pavilion row rendered")
	assert_true(cw.find_child("BreakthroughProtectorRow", true, false) != null, "Hộ Pháp protector row rendered")
	assert_true(cw.find_child("BreakthroughPostFailRow", true, false) != null, "Post-failure Qi deviation row rendered")
	assert_true(cw.find_child("BreakthroughLethalWarning", true, false) != null, "Lethal-threshold warning rendered")
	assert_true(all_txt.contains("Tĩnh Thất Lv.2"), "Pavilion label & fee shown")
	assert_true(all_txt.contains("Huyền Cơ Trưởng Lão"), "Protector shield shown")
	assert_true(all_txt.contains("28%") and all_txt.contains("94"), "Post-failure tam_ma & Qi deviation shown")
	assert_true(all_txt.contains("LETHAL THRESHOLD"), "Lethal threshold warning text shown")

	# Cap #23 burn_life defaults OFF and updates quote live when toggled ON
	var burn_cb: CheckBox = cw.find_child("BreakthroughBurnLifeToggle", true, false) as CheckBox
	assert_true(burn_cb != null, "Cap #23 burn_life checkbox rendered")
	assert_false(burn_cb.button_pressed, "burn_life defaults OFF")
	assert_false(cw.breakthrough_burn_life_enabled())
	var burn_detail: Label = cw.find_child("BreakthroughBurnLifeDetail", true, false) as Label
	var burn_txt: String = burn_detail.text if burn_detail != null else ""
	assert_true(
		burn_detail != null
		and (burn_txt.contains("15.0 yr") or burn_txt.contains("15.0y"))
		and (burn_txt.contains("47.0 yr") or burn_txt.contains("47.0y")),
		"burn_life detail displays age cost & remaining lifespan: %s" % burn_txt
	)

	# Toggle burn_life ON -> live combined chance updates and confirm emits [false, true, true]
	burn_cb.button_pressed = true
	assert_true(cw.breakthrough_burn_life_enabled(), "burn_life toggled ON")
	var updated_txt: String = _collect_texts(cw)
	assert_true(updated_txt.contains("72.7%"), "combined chance updated live on burn_life toggle: %s" % updated_txt)

	var got: Array = []
	cw.action_requested.connect(func(a: String, args: Array): got.append([a, args]))
	(cw.find_child("AttemptBreakthrough", true, false) as Button).pressed.emit()
	(cw.find_child("ConfirmBreakthrough", true, false) as Button).pressed.emit()
	assert_eq(got, [["breakthrough", [false, true, true]]], "Confirm emits [confirm_bare, use_talisman, burn_life]")

	# dan_doc immunity: explicit immunity text, zero fake penalty, cleanse floor in tooltip
	var dd_tile: PanelContainer = cw.find_child("Vital_dan_doc", true, false) as PanelContainer
	assert_true(dd_tile != null, "Vital_dan_doc tile rendered")
	var dd_txt: String = _collect_texts(dd_tile)
	assert_true(dd_txt.contains("Immune (0% pill penalty)"), "dan_doc immunity shown explicitly: %s" % dd_txt)
	assert_false(dd_txt.contains("−65%"), "no fake penalty when dan_doc_immune is true")
	var dd_tip: Variant = dd_tile.get_meta(TooltipLayer.META, {})
	assert_true(dd_tip is Dictionary and str((dd_tip as Dictionary).get("summary", "")).contains("30%"),
		"dan_doc tooltip surfaces cleanse potency floor")
	_assert_zero_builtin_tooltips(self, cw)


func test_tribulation_screen_breakthrough_quote_and_wave4_ascension_climax() -> void:
	var ts: TribulationScreen = auto_free(TribulationScreen.new())
	ts.loc = _loc_en()
	ts.breakthrough_quote_reader = func(opts: Dictionary) -> Dictionary: return _sample_quote(opts)
	add_child(ts)
	var confirm_v := {
		"mode": "confirm",
		"preview": {
			"enabled": true,
			"active": true,
			"step_id": "nguyen_anh_to_hoa_than",
			"from_realm": "nguyen_anh",
			"to_realm": "hoa_than",
			"wave_count": 3,
			"pool": [],
			"setup": {"realm_index": 3, "realm_label": "Nguyên Anh", "vitality": 1.0},
		},
		"chance": 0.58,
		"backlash": 28.0,
		"pill": "Hóa Thần Đan",
		"pill_quality": 3,
		"talisman": "held",
		"confirm_bare": false,
		"use_talisman": true,
		"burn_life": false,
	}
	ts.show_view(confirm_v, "", false)
	assert_true(ts.find_child("TribPavilionRow", true, false) != null, "TribulationScreen shows Tĩnh Thất pavilion row")
	assert_true(ts.find_child("TribProtectorRow", true, false) != null, "TribulationScreen shows Hộ Pháp protector row")
	assert_true(ts.find_child("TribPostFailRow", true, false) != null, "TribulationScreen shows post-failure Qi deviation")
	assert_true(ts.find_child("TribLethalWarning", true, false) != null, "TribulationScreen shows lethal threshold warning")
	var burn_cb: CheckBox = ts.find_child("TribBurnLifeToggle", true, false) as CheckBox
	assert_true(burn_cb != null and not burn_cb.button_pressed, "TribulationScreen burn_life defaults OFF")
	var tal_cb: CheckBox = ts.find_child("TribTalismanToggle", true, false) as CheckBox
	assert_true(tal_cb != null and tal_cb.button_pressed, "TribulationScreen talisman toggle rendered")

	# Toggle talisman OFF and burn_life ON -> live quote updates and ConfirmAttempt emits [false, false, true]
	tal_cb.button_pressed = false
	var burn_cb2: CheckBox = ts.find_child("TribBurnLifeToggle", true, false) as CheckBox
	burn_cb2.button_pressed = true
	var got: Array = []
	ts.action_requested.connect(func(a: String, args: Array): got.append([a, args]))
	(ts.find_child("ConfirmAttempt", true, false) as Button).pressed.emit()
	assert_eq(got, [["breakthrough", [false, false, true]]], "TribulationScreen emits [confirm_bare, use_talisman, burn_life]")

	# Ascension Wave 4 Heavenly Gate Climax styling
	var wave4 := {
		"wave": 4,
		"boss_id": "tk_asc_heavenly_gate",
		"boss_name": "Cửu Thiên Giới Bích",
		"main_kind": "realm_barrier",
		"cleared": true,
		"ending": "knockout",
		"seconds": 44.0,
		"start_h": 0.72,
		"start_q": 0.85,
		"health_end": 3200.0,
		"health_max": 10000.0,
		"qi_end": 1800.0,
		"qi_max": 4000.0,
		"deciding_layer": 1,
		"m_eff": 2.4,
	}
	assert_true(TribulationScreen.is_ascension_climax_wave(wave4), "Wave 4 realm_barrier / tk_asc_* detected as climax")
	var accent: Color = TribulationScreen._tribulation_accent_for_wave(wave4)
	assert_true(accent.r > 0.90 and accent.g > 0.75 and accent.b < 0.45,
		"Wave 4 accent uses Celestial Gold instead of default purple: %s" % str(accent))
	ts.show_view(
		{
			"mode": "result",
			"step_id": TribulationRules.ASCENSION_STEP_ID,
			"is_ascension": true,
			"survived": true,
			"wave_count": 4,
			"waves_cleared": 4,
			"waves": [wave4],
		},
		"",
		false
	)
	assert_true(ts.find_child("HeavenlyGateBanner_4", true, false) != null, "Wave 4 renders bespoke Heavenly Gate banner")
	_assert_zero_builtin_tooltips(self, ts)


# =============================================================================
# 2. Watch Sample Spar, Zero-Consume Prep Sandbox, focus_art_guard & Partial-Fill Diagrams
# =============================================================================
func test_character_window_sample_spar_partial_fill_and_focus_art_guard() -> void:
	var cw: CharacterWindow = auto_free(CharacterWindow.new())
	cw.loc = _loc_en()
	add_child(cw)
	cw.show_view(_base_char_view(false), "combat", false)

	# Partial-fill diagram (4 placed arts <= 4 slots_cap despite 5 open_nodes) produces ZERO invalid preset notices!
	assert_true(cw.find_child("PresetNotice_0", true, false) == null,
		"Valid partial-fill diagram (4 placed <= 4 slots) must NOT show false invalid preset banner")
	var fcard: Button = cw.find_child("Formation_ngu_hanh_tran", true, false) as Button
	assert_true(fcard != null and _collect_texts(fcard).contains("4/5 arts"),
		"Formation card displays partial-fill placement ratio")

	# Watch Sample Spar buttons + Zero-Consume Prep Sandbox toggle
	var got: Array = []
	cw.action_requested.connect(func(a: String, args: Array): got.append([a, args]))
	var typ_btn: Button = cw.find_child("WatchSampleSparTypicalBtn", true, false) as Button
	var top_btn: Button = cw.find_child("WatchSampleSparTopEndBtn", true, false) as Button
	var sb_tog: CheckButton = cw.find_child("SampleSparSandboxToggle", true, false) as CheckButton
	assert_true(typ_btn != null and top_btn != null and sb_tog != null, "Sample Spar controls rendered on Combat tab")
	assert_false(sb_tog.button_pressed, "Sample Spar defaults to Pure-Arena (include_consumables = false)")

	typ_btn.pressed.emit()
	assert_eq(got[-1], ["watch_sample_spar", ["typical", {"include_consumables": false}]])

	sb_tog.button_pressed = true
	assert_true(cw.sample_spar_include_consumables(), "Zero-Consume Prep Sandbox toggled ON")
	var sb_tog2: CheckButton = cw.find_child("SampleSparSandboxToggle", true, false) as CheckButton
	assert_true(sb_tog2 != null and sb_tog2.text.contains("70"), "Projected LT burn (40 fuel + 2×15 talisman = 70) shown: %s" % sb_tog2.text)
	var top_btn2: Button = cw.find_child("WatchSampleSparTopEndBtn", true, false) as Button
	top_btn2.pressed.emit()
	assert_eq(got[-1], ["watch_sample_spar", ["top_end", {"include_consumables": true}]])

	# Autopsy Jump: focus_art_guard opens Combat tab, highlights art slot, or opens Guard Inspector for talisman/phu_bao
	cw.open_tab("overview")
	cw.focus_art_guard("iron-spark")
	assert_eq(cw.tab(), "combat", "focus_art_guard switches to Combat tab")
	assert_eq(cw.focused_art_guard_id(), "iron-spark")
	assert_true(cw.find_child("FocusedArtGuardHighlight_iron-spark", true, false) != null, "Focused art slot highlighted")

	cw.focus_art_guard("phu_bao")
	assert_true(cw.find_child("GuardInspectorPanel", true, false) != null, "focus_art_guard('phu_bao') opens Guard Inspector")
	_assert_zero_builtin_tooltips(self, cw)


# =============================================================================
# 4. WayGlimpseModal focus_category, Way/SideTree build_delta & Atomic DaoDo Plan Apply
# =============================================================================
func test_way_glimpse_focus_category_picker_and_signals() -> void:
	var gd: GameData = _gd()
	var modal: WayGlimpseModal = auto_free(WayGlimpseModal.new())
	modal.loc = _loc_en()
	add_child(modal)
	var v: Dictionary = WayGlimpseModal.sample_view(gd, ["kiem", "hoa", "thoi"])
	modal.open_modal(v)

	var picker: OptionButton = modal.focus_category_picker()
	assert_true(picker != null and picker.item_count == WayGlimpseModal.FOCUS_CATEGORIES.size(),
		"FocusCategoryPicker lists Balanced + all dao.json categories")
	assert_eq(modal.selected_focus_category(), "", "Defaults to Balanced ('')")
	for cat in DaoWay.VALID_CATEGORIES.keys():
		assert_true(WayGlimpseModal.FOCUS_CATEGORIES.has(str(cat)), "Modal includes dao.json category '%s'" % str(cat))

	var reroll_cats: Array[String] = []
	var reroll_legacy: Array[int] = [0]
	var glimpse_cats: Array[String] = []
	modal.reroll_with_focus_requested.connect(func(c: String): reroll_cats.append(c))
	modal.reroll_requested.connect(func(): reroll_legacy[0] += 1)
	modal.glimpse_requested.connect(func(c: String): glimpse_cats.append(c))

	assert_true(modal.set_focus_category("arms"), "Select 'arms' focus category")
	assert_eq(modal.selected_focus_category(), "arms")
	modal.request_glimpse()
	assert_eq(glimpse_cats, ["arms"], "glimpse_requested carries focus_category")
	modal.reroll_button().pressed.emit()
	assert_eq(reroll_cats, ["arms"], "reroll_with_focus_requested carries focus_category")
	assert_eq(reroll_legacy[0], 1, "legacy reroll_requested still fires for compatibility")
	_assert_zero_builtin_tooltips(self, modal)


func test_dao_do_atomic_plan_apply_preservation_and_way_sidetree_build_delta() -> void:
	var loc: Loc = _loc_en()
	var seen_changes: Array = []
	var mock_delta := func(change: Dictionary) -> Dictionary:
		seen_changes.append(change.duplicate(true))
		return {
			"ok": true,
			"before_power": 1000.0,
			"after_power": 1064.0,
			"delta_power": 64.0,
			"matched_art_count": 3,
			"inactive_mod_count": 0,
			"sustain_delta": {"est_oom_s_before": 22.0, "est_oom_s_after": 31.0, "net_qi_per_s": 1.4},
		}

	# DaoDoScreen: atomic plan apply + plan preservation on failure + Way/SideTree build_delta forwarding
	var dds: DaoDoScreen = auto_free(DaoDoScreen.new())
	dds.loc = loc
	dds.build_delta_change_reader = mock_delta
	dds.ways_reader = func() -> Dictionary:
		return {
			"points": 10,
			"node_cost": 2,
			"realm": 2,
			"ways": [
				{
					"id": "kiem",
					"name": "Kiếm Đạo",
					"title": "Kiếm Tâm",
					"gloss": "The Sword",
					"summary": "Precision blades.",
					"category": "arms",
					"accent": "#C8D6E5",
					"start_id": 0,
					"state": "glimpsed",
					"points_spent": 0,
					"open_nodes": [0],
					"facets": [{"id": "heart", "name": "Kiếm Tâm", "gloss": "Sword Heart"}],
					"nodes": [
						{"id": 0, "name": "Origin", "kind": "start", "facet": "root", "x": 0.0, "y": 0.0, "open": true, "cost": 0, "mod_lines": []},
						{"id": 1, "name": "Keen Edge", "kind": "small", "facet": "heart", "x": 2.0, "y": 0.0, "open": false, "cost": 2, "mod_lines": ["+8% sword attack"]},
					],
					"edges": [[0, 1]],
				}
			],
		}
	dds.side_trees_reader = func() -> Dictionary:
		return {
			"points": 6,
			"trees": [
				{
					"tree_id": "tech:sword_manual",
					"name": "Azure Sword Manual",
					"kind": "technique",
					"element": "kim",
					"active": true,
					"points_spent": 1,
					"max_points": 5,
					"nodes": [
						{"id": "n0", "name": "Root", "kind": "root", "rank": 1, "max_rank": 1, "parents": [], "x": 0.0, "y": 0.0, "mod_lines_per_rank": ["+5% atk"]},
						{"id": "n1", "name": "Sharp Qi", "kind": "minor", "rank": 0, "max_rank": 3, "parents": ["n0"], "x": 1.0, "y": 0.0, "mod_lines_per_rank": ["+6% sword damage"]},
					],
				}
			],
		}
	add_child(dds)
	dds.show_view({"points": 6, "open": [0], "frontier": [10]}, DaoDoScreen.TAB_DAO_DO, false)

	# Stage plan + mastery pick and confirm Apply -> emits atomic ["allocate_dao_do_plan", [ids, picks]]
	dds._plan = [10, 11]
	dds._mastery_plan = {"5": "m_sword_crit"}
	var emitted: Array = []
	dds.action_requested.connect(func(a: String, args: Array): emitted.append([a, args]))
	dds._apply_plan()
	assert_eq(emitted, [["allocate_dao_do_plan", [[10, 11], {"5": "m_sword_crit"}]]],
		"DaoDoScreen emits atomic allocate_dao_do_plan with [node_ids, mastery_picks]")

	# Validation failure preserves uncommitted plan & shows inline error notice
	dds.show_plan_apply_result({"ok": false, "reason": "Insufficient Dao points for mastery pick."})
	assert_eq(dds.plan(), [10, 11], "Uncommitted node plan preserved on validation failure")
	assert_eq(dds.mastery_plan(), {"5": "m_sword_crit"}, "Uncommitted mastery plan preserved on validation failure")
	assert_true(dds.plan_error_text().contains("Insufficient Dao points"), "Error text recorded")
	assert_true(dds.find_child("PlanApplyErrorBanner", true, false) != null, "Inline error notice banner rendered")

	# WayGraphView hover/plan build_delta ribbon
	dds.switch_tab(DaoDoScreen.TAB_THE_WAY, true)
	var wg: WayGraphView = dds.way_graph_view()
	wg._show_card(1, Vector2(200, 200))
	var way_ribbon: Control = wg.find_child("WayBuildDeltaRibbon", true, false) as Control
	assert_true(way_ribbon != null, "WayGraphView renders WayBuildDeltaRibbon on unallocated 2-pt node")
	var way_ribbon_txt: String = _collect_texts(way_ribbon)
	assert_true(way_ribbon_txt.contains("+64") and way_ribbon_txt.contains("3 matched arts") and way_ribbon_txt.contains("+9s"),
		"Way ribbon shows Δ Power · matched arts · Δ Qi OOM: %s" % way_ribbon_txt)

	# SideTreeView hover/plan build_delta ribbon
	dds.switch_tab(DaoDoScreen.TAB_SIDE_TREES, true)
	var stv: SideTreeView = dds.side_tree_view()
	stv._on_graph_hover("n1")
	var st_ribbon: Label = stv.find_child("SideTreeBuildDeltaRibbon", true, false) as Label
	assert_true(st_ribbon != null and st_ribbon.visible, "SideTreeView renders SideTreeBuildDeltaRibbon on upgradeable node")
	assert_true(st_ribbon.text.contains("+64") and st_ribbon.text.contains("3 matched arts") and st_ribbon.text.contains("+9s"),
		"SideTree ribbon shows Δ Power · matched arts · Δ Qi OOM: %s" % st_ribbon.text)
	var saw_way: bool = false
	var saw_side: bool = false
	for ch in seen_changes:
		if (ch as Dictionary).has("pending_way_nodes"):
			saw_way = true
		if (ch as Dictionary).has("pending_side_ranks"):
			saw_side = true
	assert_true(saw_way and saw_side, "build_delta_reader called with both pending_way_nodes and pending_side_ranks")
	_assert_zero_builtin_tooltips(self, dds)


# =============================================================================
# 5. BeastsWindow Multi-Beast Share Penalties, Synergy Matches & Monster-Core Feeding
# =============================================================================
func test_beasts_window_multi_beast_share_synergy_and_feed_monster_core() -> void:
	var bw: BeastsWindow = auto_free(BeastsWindow.new())
	bw.loc = _loc_en()
	bw.synergy_feed_reader = func() -> Dictionary:
		return {
			"ok": true,
			"share_mults": [1.0, 0.75, 0.55],
			"share_floor": 0.45,
			"multi_beast_penalty_active": true,
			"beasts": [
				{
					"id": "b_1",
					"name": "Hỏa Phượng",
					"rank_slot": 1,
					"share_mult": 1.0,
					"penalty_pct": 0,
					"loyalty": 82,
					"prepaid_feed_seasons": 3,
					"matched_art_ids": ["fire-lance", "flame-step"],
					"matched_art_names": ["Fire Lance", "Flame Step"],
					"synergy_count": 2,
					"synergy_reasons": ["element:hoa", "companion_art"],
				},
				{
					"id": "b_2",
					"name": "Hàn Lang",
					"rank_slot": 2,
					"share_mult": 0.75,
					"penalty_pct": 25,
					"loyalty": 64,
					"prepaid_feed_seasons": 0,
					"matched_art_ids": [],
					"matched_art_names": [],
					"synergy_count": 0,
					"synergy_reasons": [],
				},
			],
			"feedable_items": [
				{
					"item_id": "core_hoa_1",
					"name": "Hỏa Yêu Đan",
					"kind": "material",
					"template": "yeu_dan_hoa",
					"qty": 2,
					"value": 80,
					"element": "hoa",
					"is_monster_core": true,
					"matching_beast_ids": ["b_1", "b_2"],
					"estimated_seasons_by_beast": {"b_1": 2, "b_2": 3},
				}
			],
		}
	add_child(bw)
	var bview := {
		"capacity": {"beast_used": 2, "beast_total": 3, "colony_used": 0, "colony_total": 1},
		"mastery": {"level": 2, "xp": 40.0, "xp_req": 100.0, "max_level": 9},
		"vitality": {"pct": 10.0, "v_mit": 0.90},
		"pen": {"state": "home", "level": 1},
		"mount": {"bonus_pct": 0},
		"swarm_budget": {"total_load": 0, "budget": 100, "overloaded": false},
		"breakdowns": {},
		"total_seasonal_feed_lt": 30,
		"beasts": [
			{
				"id": "b_1",
				"name": "Hỏa Phượng",
				"display_name": "Hỏa Phượng",
				"species": "fire_phoenix",
				"family_name": "Avian",
				"element": "hoa",
				"realm_index": 1,
				"stage": 1,
				"stage_label": "Trúc Cơ",
				"is_natal": true,
				"active_in_combat": true,
				"loyalty": 82,
				"loyalty_min": 30,
				"loyalty_floor": 50,
				"feed_bill": 20,
				"prepaid_feed_seasons": 3,
				"combat_preview": {"c_comp": 0.42, "cd": 4.0, "hook_scale": 1.0},
				"breakdowns": {},
			},
			{
				"id": "b_2",
				"name": "Hàn Lang",
				"display_name": "Hàn Lang",
				"species": "frost_wolf",
				"family_name": "Wolf",
				"element": "bang",
				"realm_index": 1,
				"stage": 0,
				"stage_label": "Trúc Cơ",
				"is_natal": false,
				"active_in_combat": true,
				"loyalty": 64,
				"loyalty_min": 30,
				"loyalty_floor": 0,
				"feed_bill": 10,
				"prepaid_feed_seasons": 0,
				"combat_preview": {"c_comp": 0.25, "cd": 5.0, "hook_scale": 1.0},
				"breakdowns": {},
			},
		],
		"colonies": [],
	}
	bw.show_view(bview, "beasts", false)

	var txt: String = _collect_texts(bw)
	assert_true(bw.find_child("MultiBeastShareBanner", true, false) != null, "Multi-beast share banner rendered")
	assert_true(txt.contains("100% / 75% / 55%"), "Share ladder 100% / 75% / 55% displayed")
	assert_true(bw.find_child("BeastSharePill_b_1", true, false) != null and bw.find_child("BeastSharePill_b_2", true, false) != null,
		"Per-beast share pills rendered")
	assert_true(txt.contains("75%") and txt.contains("−25%"), "Slot #2 75% (−25%) share penalty displayed")
	assert_true(bw.find_child("BeastSynergyPill_b_1", true, false) != null, "Art synergy pill rendered for matched beast")
	assert_true(txt.contains("Fire Lance") and txt.contains("Flame Step"), "Matched art names shown in beast detail")
	assert_true(bw.find_child("BeastPrepaidFeedPill", true, false) != null and txt.contains("3 season"),
		"Prepaid feed seasons displayed")

	var got: Array = []
	bw.action_requested.connect(func(a: String, args: Array): got.append([a, args]))
	var feed_btn: Button = bw.find_child("FeedMonsterCoreBtn", true, false) as Button
	assert_true(feed_btn != null and not feed_btn.disabled, "Feed Monster Core button enabled when core is in bag")
	assert_true(feed_btn.text.contains("Hỏa Yêu Đan") and feed_btn.text.contains("+5 Loyalty"),
		"Feed button shows core name & +5 Loyalty: %s" % feed_btn.text)
	feed_btn.pressed.emit()
	assert_eq(got, [["feed_beast_core", ["b_1", "core_hoa_1", 1]]],
		"Feed Monster Core emits ['feed_beast_core', [beast_id, item_id, 1]]")
	_assert_zero_builtin_tooltips(self, bw)


# =============================================================================
# 6. Lane R3: CharacterWindow.open_tab("fight") & R-12 Fallback / Raw-Glyph Scrub
# =============================================================================
func test_lane_r3_open_tab_fight_normalization_and_r12_fallback_scrub() -> void:
	# Swarm P1-15 + Opus P3-1: open_tab("fight") normalizes to "combat" and never renders a blank tab
	var cw: CharacterWindow = auto_free(CharacterWindow.new())
	cw.loc = _loc_en()
	cw.breakthrough_quote_reader = func(opts: Dictionary) -> Dictionary: return _sample_quote(opts)
	add_child(cw)
	cw.show_view(_base_char_view(false), "overview", false)
	assert_eq(cw.tab(), "overview")
	cw.open_tab("fight")
	assert_eq(cw.tab(), "combat", "open_tab('fight') resolves cleanly to 'combat'")
	assert_true(cw.find_child("WatchSampleSparTypicalBtn", true, false) != null, "Combat tab content renders (never blank)")
	cw.open_tab("nonexistent_bogus_tab")
	assert_eq(cw.tab(), "combat", "Unknown tab key is ignored instead of rendering a blank tab")

	# Swarm P2-2 + Opus P3-3: BreakthroughPavilionRow tooltip uses Spirit Stones (zero hardcoded 'LT')
	# and Watch Sample Spar tooltip uses player-facing wording (zero 'FightScreen' class name)
	var typ_btn: Button = cw.find_child("WatchSampleSparTypicalBtn", true, false) as Button
	var typ_tip: Dictionary = Dictionary(typ_btn.get_meta(TooltipLayer.META, {}))
	assert_false(str(typ_tip.get("summary", "")).contains("FightScreen"), "Sample Spar tooltip avoids internal FightScreen identifier")
	cw.open_tab("overview")
	var gp_row: Control = cw.find_child("BreakthroughPavilionRow", true, false) as Control
	assert_true(gp_row != null)
	var gp_tip: Dictionary = Dictionary(gp_row.get_meta(TooltipLayer.META, {}))
	assert_false(str(gp_tip.get("fact", "")).contains("LT"), "Pavilion tooltip fact avoids hardcoded LT: %s" % str(gp_tip.get("fact", "")))
	assert_true(str(gp_tip.get("fact", "")).contains("Spirit Stones"), "Pavilion tooltip fact uses localized Spirit Stones: %s" % str(gp_tip.get("fact", "")))

	# Opus P3-6: TribulationScreen inline fallback strings contain zero raw ✦ glyph and zero 'LT'
	var empty_loc := Loc.new({}, TranslationDomain.new(), "", "", null)
	empty_loc.set_locale("en")
	var ts_noloc: TribulationScreen = auto_free(TribulationScreen.new())
	ts_noloc.loc = empty_loc
	ts_noloc.breakthrough_quote_reader = func(opts: Dictionary) -> Dictionary: return _sample_quote(opts)
	add_child(ts_noloc)
	ts_noloc.show_view(
		{
			"mode": "confirm",
			"preview": {"enabled": true, "active": true, "step_id": "nguyen_anh_to_hoa_than", "from_realm": "nguyen_anh", "to_realm": "hoa_than", "wave_count": 3, "pool": [], "setup": {"realm_index": 3, "realm_label": "Nguyên Anh", "vitality": 1.0}},
			"chance": 0.58, "backlash": 28.0, "pill": "Hóa Thần Đan", "pill_quality": 3, "talisman": "held",
		},
		"",
		false
	)
	var pav_row_t: Control = ts_noloc.find_child("TribPavilionRow", true, false) as Control
	assert_true(pav_row_t != null)
	assert_false(_collect_texts(pav_row_t).contains(" LT"), "TribulationScreen pavilion fallback contains zero 'LT'")
	var wave4 := {
		"wave": 4, "boss_id": "tk_asc_heavenly_gate", "boss_name": "Cửu Thiên Giới Bích",
		"main_kind": "realm_barrier", "cleared": true, "ending": "knockout", "seconds": 44.0,
		"start_h": 0.72, "start_q": 0.85, "health_end": 3200.0, "health_max": 10000.0,
		"qi_end": 1800.0, "qi_max": 4000.0, "deciding_layer": 1, "m_eff": 2.4,
	}
	ts_noloc.show_view(
		{"mode": "result", "step_id": TribulationRules.ASCENSION_STEP_ID, "is_ascension": true, "survived": true, "wave_count": 4, "waves_cleared": 4, "waves": [wave4]},
		"",
		false
	)
	var gate_lbl: Label = ts_noloc.find_child("HeavenlyGateLabel_4", true, false) as Label
	var asc_lbl: Label = ts_noloc.find_child("AscensionVictoryHeadline", true, false) as Label
	assert_true(gate_lbl != null and not gate_lbl.text.contains("✦"), "HeavenlyGate fallback contains zero raw ✦ glyph")
	assert_true(asc_lbl != null and not asc_lbl.text.contains("✦"), "AscensionVictoryHeadline fallback contains zero raw ✦ glyph")
