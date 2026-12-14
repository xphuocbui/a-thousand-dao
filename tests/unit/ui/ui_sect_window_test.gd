extends DaoTestSuite
## SectWindow (design/ux/sect-window.md): the member view's ladder and gate checklist, Promote only when met and only
## on confirm, the desertion confirm's standing preview, the loose view's join checklist, look-only.


static func _member(met: bool = false) -> Dictionary:
	return {"mode": "member", "in_sect": true, "event_waiting": false,
		"sect": {"id": "s1", "name": "Thanh Vân Tông", "name_han": "青雲宗", "gloss": "", "kind": "great", "alignment_name": "chính đạo", "specialty": "sword",
			"status": "active", "founded_year": 400, "fell_year": 0, "cause": "", "seat": {"id": "pl1", "name": "Thanh Vân Sơn"}, "region": "Đông",
			"head": {"id": "p9", "name": "Trần Vân"}, "members": 64, "treasury": 12400, "levels": {}, "regions": ["Đông"], "liege": {"id": "", "name": ""}},
		"you": {"rank": "ngoai_mon", "rank_name": "outer disciple", "contribution": 85, "standing": 12.0, "hostile": false},
		"ladder": [{"rank": "ngoai_mon", "name": "outer disciple", "current": true}, {"rank": "noi_mon", "name": "inner disciple", "current": false},
			{"rank": "truong_lao", "name": "elder", "current": false}, {"rank": "tong_chu", "name": "sect head", "current": false}],
		"next": {"rank": "noi_mon", "rank_name": "inner disciple", "reachable": true, "top": false, "cost": 400,
			"missing": [] if met else ["contribution 85 of 400"],
			"gate": [{"label": "realm", "have": "Trúc Cơ", "need": "Trúc Cơ", "met": true}, {"label": "contribution", "have": 85 if not met else 400, "need": 400, "met": met},
				{"label": "standing", "have": 12, "need": 0, "met": true}]},
		"leave_preview": {"standing_now": 12.0, "desert_standing": -30.0, "desert_hostile": true, "hostile_threshold": -30.0},
		"join": {}, "others": [], "great": []}


static func _loose() -> Dictionary:
	return {"mode": "loose", "in_sect": false, "sect": {"id": "s1", "name": "Thanh Vân Tông", "name_han": "", "gloss": "", "kind": "great", "alignment_name": "",
		"specialty": "", "status": "active", "founded_year": 400, "seat": {"id": "pl1", "name": "Thanh Vân Sơn"}, "region": "", "head": {"id": "", "name": ""},
		"members": 3, "treasury": 0, "levels": {}, "regions": [], "liege": {"id": "", "name": ""}},
		"join": {"here": true, "ok": false, "reasons": ["your realm is below the sect's floor"], "standing": 0.0},
		"others": [], "great": [{"id": "s1", "name": "Thanh Vân Tông", "seat": "Thanh Vân Sơn", "region": "", "alignment": ""}]}


func _window(v: Dictionary, locked: bool = false) -> SectWindow:
	var w: SectWindow = auto_free(SectWindow.new())
	add_child(w)
	w.show_view(v, "", locked)
	return w


static func _find(root: Node, name: String) -> Node:
	return root.find_child(name, true, false)


static func _texts(n: Node) -> String:
	var out: PackedStringArray = []
	for l in n.find_children("*", "Label", true, false):
		out.append((l as Label).text)
	return "\n".join(out)


func test_the_gate_lists_each_need_with_met_or_not_in_words() -> void:
	var w := _window(_member())
	var t: String = _texts(w.body)
	assert_true(t.contains("contribution 85 of 400 — not met") and t.contains("standing 12 of 0 — met"), t)
	assert_true(t.contains("outer disciple"), "the ladder marks the current rank")


func test_promote_is_greyed_until_the_gate_is_met() -> void:
	var w := _window(_member(false))
	var b: Button = _find(w, "Promote")
	assert_true(b.disabled and b.accessibility_name.contains("contribution 85 of 400"), "greyed with the reason")


func test_promote_arms_first_and_runs_on_confirm() -> void:
	var w := _window(_member(true))
	var got: Array = []
	w.action_requested.connect(func(a: String, args: Array): got.append(a))
	(_find(w, "Promote") as Button).pressed.emit()
	assert_eq(got, [], "armed")
	assert_true(_texts(w.body).contains("Spends 400 contribution"))
	(_find(w, "Confirm") as Button).pressed.emit()
	assert_eq(got, ["promote"])


func test_the_desertion_confirm_previews_the_standing_and_hostility() -> void:
	var w := _window(_member())
	var got: Array = []
	w.action_requested.connect(func(a: String, args: Array): got.append([a, args]))
	(_find(w, "Desert") as Button).pressed.emit()
	var t: String = _texts(w.body)
	assert_true(t.contains("from 12 to -30") and t.contains("hostile"), t)
	(_find(w, "Cancel") as Button).pressed.emit()
	assert_eq(got, [], "Cancel runs nothing")
	(_find(w, "Desert") as Button).pressed.emit()
	(_find(w, "Confirm") as Button).pressed.emit()
	assert_eq(got, [["leave_sect", [true]]])


func test_the_loose_view_shows_the_join_reasons_and_greys_join() -> void:
	var w := _window(_loose())
	assert_true(_texts(w.body).contains("✗ your realm is below the sect's floor"))
	assert_true((_find(w, "Join") as Button).disabled)
	assert_true(w.section_keys().has("great"), "the great sects list")


func test_look_only_disables_the_actions() -> void:
	var w := _window(_member(true), true)
	for n in ["Promote", "Leave", "Desert"]:
		assert_true((_find(w, n) as Button).disabled, n)


func test_the_bar_pins_join_for_an_outsider_and_promote_for_a_member() -> void:
	var loose := _window(_loose())
	var j: Button = _find(loose, "BarJump_here") as Button
	assert_true(j != null and j.theme_type_variation == &"CommitButton", "Join is the gold primary in the bar")
	assert_true(j.accessibility_name.contains("not now"), "it says why the join is not open yet")
	var mem := _window(_member(false))
	assert_true(_find(mem, "BarJump_place") != null, "Promote is pinned for a member below the top rank")


func test_the_loose_view_shows_great_sect_cards_that_ask_to_travel_to_the_seat() -> void:
	var v := _loose()
	v.great = [{"id": "s1", "name": "Thanh Vân Tông", "seat": "Thanh Vân Sơn", "seat_id": "l7", "region": "Đông", "alignment": "Chính đạo",
		"seat_art": -1, "name_han": "", "specialty_name": "Kiếm tu", "members": 40, "here": false}]
	v.others = [{"id": "s2", "name": "Huyết Ma Môn", "standing": -40.0, "hostile": true}]
	var w := _window(v)
	var got: Array = []
	w.action_requested.connect(func(a: String, args: Array): got.append([a, args]))
	(_find(w, "Visit_s1") as Button).pressed.emit()
	assert_eq(got, [["travel_place", ["l7"]]], "Visit the seat asks for travel there")
	assert_true(_texts(w).contains("standing -40"), "standing is a meter with its number")


func test_loose_empty_boxes_collapse_into_compact_status_banner() -> void:
	var v: Dictionary = {"mode": "loose", "in_sect": false, "sect": {}, "join": {}, "others": [],
		"great": [{"id": "s1", "name": "Thiên Xu Tông", "seat": "Thiên Xu Tông", "seat_id": "pl1", "region": "Thiên Tuyền Nguyên",
			"alignment": "Trung lập", "seat_art": -1, "name_han": "天樞宗", "specialty_name": "Trận sư", "members": 576, "here": false}]}
	var w := _window(v)
	var banner: Control = _find(w, "LooseStatusBanner") as Control
	assert_true(banner != null, "empty SECT HERE and OTHER SECTS collapse into one compact status banner")
	assert_true(_texts(banner).contains("Sect here: none · Other sects here: none"), _texts(banner))
	assert_false(w.section_keys().has("here"), "no bulky empty SECT HERE box")
	assert_false(w.section_keys().has("others"), "no bulky empty OTHER SECTS box")
	assert_true(w.section_keys().has("great"), "Great sects section stays")


func test_outsider_detail_view_uses_header_pill_founded_yr_and_separated_join_button() -> void:
	var v := _loose()
	v["mode"] = "outsider"
	v.sect["founded_year"] = 120
	var w := _window(v)
	var pill: Control = _find(w, "StatusPill") as Control
	assert_true(pill != null and w.header.is_ancestor_of(pill), "standing folds into compact header pill")
	assert_true(_texts(pill).contains("Standing: 0"), _texts(pill))
	var body_t: String = _texts(w.body)
	assert_true(body_t.contains("Yr\u00a0120") or body_t.contains("Yr 120"), body_t)
	assert_false(body_t.contains("since 120"), "replaces ambiguous since 120")
	var spacer: Control = _find(w, "BarSpacer") as Control
	var join_btn: Button = _find(w, "BarJump_here") as Button
	assert_true(spacer != null and join_btn != null, "Join commit button separated by spacer")
	assert_eq(join_btn.get_index(), w.bar.get_child_count() - 1, "Join sits cleanly on the far right away from breadcrumbs")


func test_your_place_colors_met_jade_unmet_cinnabar_and_accents_current_rank() -> void:
	var w := _window(_member(false))
	var r0: Label = _find(w, "GateRow_0") as Label
	var r1: Label = _find(w, "GateRow_1") as Label
	var r2: Label = _find(w, "GateRow_2") as Label
	assert_true(r0 != null and r1 != null and r2 != null, "gate rows exist")
	assert_eq(r0.get_theme_color(&"font_color"), RosewoodTheme.polarity_color(true, "paper"), "met realm row uses high-contrast jade ink")
	assert_eq(r1.get_theme_color(&"font_color"), RosewoodTheme.polarity_color(false, "paper"), "unmet contribution row uses cinnabar on parchment")
	assert_eq(r2.get_theme_color(&"font_color"), RosewoodTheme.polarity_color(true, "paper"), "met standing row uses high-contrast jade ink")
	var pill: PanelContainer = _find(w, "CurrentRankPill") as PanelContainer
	var cur: Label = _find(w, "CurrentRankLabel") as Label
	assert_true(pill != null and cur != null, "current rank gets an accented ladder pill")
	assert_eq(cur.text, "outer disciple")
	assert_eq(cur.theme_type_variation, &"RowLabel", "current rank uses bold strong font variation")
	var psb: StyleBoxFlat = pill.get_theme_stylebox(&"panel") as StyleBoxFlat
	assert_true(psb != null and psb.border_color == Illustrated.BRASS, "current rank pill has antique-brass accent border")


func test_promote_button_uses_subdued_style_until_eligible_then_commit_button() -> void:
	var unmet := _window(_member(false))
	var bar_unmet: Button = _find(unmet, "BarJump_place") as Button
	var inline_unmet: Button = _find(unmet, "Promote") as Button
	assert_true(bar_unmet != null and inline_unmet != null)
	assert_eq(bar_unmet.theme_type_variation, &"", "unmet Promote jump button is NOT bright cinnabar CommitButton")
	assert_true(bar_unmet.has_theme_stylebox_override(&"normal"), "unmet Promote jump button uses subdued outline wood style")
	assert_true(bar_unmet.accessibility_name.contains("contribution 85 of 400"), "unmet Promote jump button explains missing gate")
	assert_true(inline_unmet.disabled and inline_unmet.theme_type_variation != &"CommitButton")

	var met := _window(_member(true))
	var bar_met: Button = _find(met, "BarJump_place") as Button
	var inline_met: Button = _find(met, "Promote") as Button
	assert_eq(bar_met.theme_type_variation, &"CommitButton", "eligible Promote jump button uses CommitButton")
	assert_eq(inline_met.theme_type_variation, &"CommitButton", "eligible inline Promote button uses CommitButton")
	assert_false(inline_met.disabled, "eligible inline Promote button is enabled")


func test_compact_720p_member_layout_tightens_hero_portrait_and_uses_four_across_fact_strip() -> void:
	var v := _member(false)
	v.sect["gloss"] = "Sect of the Heavenly Pivot"
	v.sect["specialty_name"] = "Trận sư"
	v.sect["lore"] = "High stone terraces overlooking a sea of cloud."
	var full_w := _window(v)
	var full_hero: Control = _find(full_w, "Hero") as Control
	var full_head: Control = _find(full_w, "HeadPortrait") as Control
	var w: SectWindow = auto_free(SectWindow.new())
	w.compact = true
	add_child(w)
	w.show_view(v, "", false)
	var hero: Control = _find(w, "Hero") as Control
	var head: Control = _find(w, "HeadPortrait") as Control
	var tiles: GridContainer = _find(w, "FactTiles") as GridContainer
	assert_true(hero != null and hero.custom_minimum_size.y <= 96.0 and hero.custom_minimum_size.y < full_hero.custom_minimum_size.y,
		"compact hero shrinks cleanly (got %.1f vs full %.1f)" % [hero.custom_minimum_size.y, full_hero.custom_minimum_size.y])
	assert_true(head != null and head.custom_minimum_size.x <= 110.0 and head.custom_minimum_size.y <= 130.0,
		"compact head portrait shrinks cleanly (got %s)" % str(head.custom_minimum_size))
	assert_true(head.custom_minimum_size.y < full_head.custom_minimum_size.y, "compact head portrait is shorter than full")
	assert_true(tiles != null and tiles.columns == 4 and tiles.get_child_count() == 4,
		"compact fact cells sit in a single 4-across strip (Path | Craft | Members | Treasury)")
	assert_true(_texts(tiles).contains("Yr\u00a0400"), "compact Founded tile preserves Yr NBSP note")
	w.size = Vector2(780.0, 505.0)
	await get_tree().process_frame
	await get_tree().process_frame
	var scroll_bottom: float = w.scroll.get_global_rect().end.y
	var rank_pill: Control = _find(w, "CurrentRankPill") as Control
	var gate0: Control = _find(w, "GateRow_0") as Control
	var gate2: Control = _find(w, "GateRow_2") as Control
	assert_true(rank_pill != null and rank_pill.get_global_rect().end.y <= scroll_bottom,
		"YOUR PLACE ladder fits above the fold at 720p (end=%.1f <= scroll=%.1f)" % [rank_pill.get_global_rect().end.y, scroll_bottom])
	assert_true(gate0 != null and gate0.get_global_rect().end.y <= scroll_bottom,
		"first rank gate row fits above the fold at 720p (end=%.1f <= scroll=%.1f)" % [gate0.get_global_rect().end.y, scroll_bottom])
	assert_true(gate2 != null and gate2.get_global_rect().end.y <= scroll_bottom,
		"all rank gate rows fit above the fold at 720p (end=%.1f <= scroll=%.1f)" % [gate2.get_global_rect().end.y, scroll_bottom])


func test_sect_founded_icon_is_wired_and_founded_year_binds_with_nbsp() -> void:
	assert_true(ResourceLoader.exists(SectWindow.SECT_FOUNDED_ICON), "sect_founded.png asset exists")
	for is_compact in [false, true]:
		var w: SectWindow = auto_free(SectWindow.new())
		w.compact = is_compact
		add_child(w)
		w.show_view(_member(false), "", false)
		var tiles: GridContainer = _find(w, "FactTiles") as GridContainer
		assert_true(tiles != null and tiles.get_child_count() == 4, "4 fact tiles preserved (compact=%s)" % str(is_compact))
		var ic: TextureRect = _find(tiles, "FoundedIcon") as TextureRect
		assert_true(ic != null and ic.texture != null, "sect_founded.png displays beside founded year (compact=%s)" % str(is_compact))
		assert_eq(ic.texture.resource_path, SectWindow.SECT_FOUNDED_ICON, "FoundedIcon uses sect_founded.png")
		var t: String = _texts(tiles)
		assert_true(t.contains("Yr\u00a0400"), "founded year uses NBSP so year never orphan-wraps: %s" % t)
		assert_false(t.contains("Yr 400"), "no breakable space between Yr and year")


func test_r1_dial_bounds_0_to_4_compact_keeper_cap_inline_copay_and_l10n() -> void:
	var v := _member(false)
	v.you["rank"] = "tong_chu"
	v.sect["key"] = "thien_xu"
	v["politics_detail"] = {
		"is_member": true,
		"is_elder_or_head": true,
		"is_compact_keeper": true,
		"compact_keeper_expansion_max": 1,
		"dials": {"tax": 2, "expansion": 1, "openness": 0, "war_readiness": 4, "recruitment": 2},
		"vassals": [{"key": "v1", "id": "v1", "name": "Hàn Sơn Phái", "loyalty": 40.0, "loyalty_state": "restless"}],
		"weariness": 5.0,
		"compact_breach": 0.0,
		"compact_intervene_threshold": 2.0,
		"works_candidates": [],
		"pending_head_succession": {},
		"levers": {
			SectPolitics.LEVER_VASSAL_DECREE: {
				"available": true,
				"contrib_cost": 120,
				"stone_cost": 200,
				"mode_details": {
					"press": {"available": true, "reason": ""},
					"soothe": {"available": true, "contrib_cost": 120, "stone_cost": 200, "reason": ""},
				},
			},
			SectPolitics.LEVER_NUDGE_DIAL: {
				"available": true,
				"contrib_cost": 75,
				"stone_cost": 150,
				"allowed_dials": ["tax", "expansion", "openness", "war_readiness", "recruitment"],
			},
			SectPolitics.LEVER_PETITION_THIEN_XU: {
				"available": true,
				"contrib_cost": 200,
				"stone_cost": 300,
				"eligible_targets": [{"id": "s_agg", "key": "thinh_vu", "name": "Thính Vũ Lâu", "compact_breach": 1.8}],
			},
		},
	}
	v["tong_chu_steering"] = {
		"is_tong_chu": true,
		"sovereign_priority": {"pinned_wonder_id": "", "pinned_work_key": ""},
		"treasury_copay": {
			"eligible": true,
			"reason": "",
			"copay_lt": 150,
			"player_lt": 150,
			"total_lt": 300,
			"treasury": 12000.0,
			"solvency_floor": 3000.0,
			"next_eligible_season": 0,
		},
		"thien_xu_readiness": {
			"outmatched": false,
			"warning_flag": true,
			"warning_reason": "keeper_strained",
			"strength_ratio": 1.3,
			"intervene_odds": 1.15,
		},
		"thien_xu_by_rival": {},
	}
	v["diplomacy"] = {
		"actions": [{
			"id": "send_pact_envoy",
			"target_sect_id": "s_ally",
			"target_sect_name": "Lạc Hà Các",
			"ok": true,
			"contribution_cost": 150,
			"stone_cost": 200,
			"extra": {"attitude_gain": 12, "attitude": 20, "pact_line": 40},
		}],
	}
	var w := _window(v)

	# 1. Engine 0..4 dial bounds: neutral 2 allows +1 and -1; 0 blocks -1; 4 blocks +1; Compact Keeper expansion caps at 1!
	assert_false((_find(w, "LeverDialUp_tax") as Button).disabled, "tax at neutral 2 enables +1 (0..4 scale)")
	assert_false((_find(w, "LeverDialDown_tax") as Button).disabled, "tax at neutral 2 enables -1")
	assert_true((_find(w, "LeverDialDown_openness") as Button).disabled, "openness at 0 disables -1")
	assert_false((_find(w, "LeverDialUp_openness") as Button).disabled, "openness at 0 enables +1")
	assert_true((_find(w, "LeverDialUp_war_readiness") as Button).disabled, "war_readiness at 4 disables +1")
	assert_true((_find(w, "LeverDialUp_expansion") as Button).disabled, "Compact Keeper expansion at 1 disables +1 (cap_hi = 1)")
	var body_t: String = _texts(w.body)
	assert_false(body_t.contains("(+2)") or body_t.contains(": +2"), "no signed %+d formatting on 0..4 dials: %s" % body_t)

	# 2. Standalone SovereignTreasuryCopayBtn deleted; inline SovereignCopayToggle passes use_treasury_copay: true!
	assert_true(_find(w, "SovereignTreasuryCopayBtn") == null, "standalone SovereignTreasuryCopayBtn removed")
	var toggle: CheckBox = _find(w, "SovereignCopayToggle") as CheckBox
	assert_true(toggle != null and not toggle.disabled, "inline SovereignCopayToggle checkbox rendered and enabled")
	var got: Array = []
	w.action_requested.connect(func(a: String, args: Array): got.append([a, args]))
	toggle.button_pressed = true
	(_find(w, "LeverDialUp_tax") as Button).pressed.emit()
	(_find(w, "LeverVassalSoothe_v1") as Button).pressed.emit()
	(_find(w, "LeverPetition_thinh_vu") as Button).pressed.emit()
	assert_eq(got[0], ["use_sect_lever_dial", ["tax", 1, {"use_treasury_copay": true}]], "dial lever forwards use_treasury_copay")
	assert_eq(got[1], ["use_sect_lever_vassal", ["v1", "soothe", {"use_treasury_copay": true}]], "vassal soothe forwards use_treasury_copay")
	assert_eq(got[2], ["use_sect_lever_petition_thien_xu", ["thinh_vu", {"use_treasury_copay": true}]], "petition lever forwards use_treasury_copay")

	# 3. Raw warning_reason ('keeper_strained') is localized; inline LT/CP abbreviations scrubbed from co-pay quote!
	var warn_lbl: Label = _find(w, "ThienXuOutmatchedLabel") as Label
	assert_true(warn_lbl != null, "Thiên Xu strained banner rendered")
	assert_false(warn_lbl.text.contains("keeper_strained"), "warning_reason localized cleanly: %s" % warn_lbl.text)
	var copay_lbl: Label = _find(w, "SovereignCopayQuoteLabel") as Label
	assert_true(copay_lbl != null and not copay_lbl.text.contains(" LT"), "no raw LT abbreviation in co-pay quote: %s" % copay_lbl.text)

	# 4. F-P1-2: SovereignCopayToggle live ON/OFF re-evaluates disabled state (ok_with_copay vs ok)
	# and displayed personal Spirit Stone cost (player_share_with_copay vs full stone_cost).
	var v_cp: Dictionary = v.duplicate(true)
	var pol_cp: Dictionary = Dictionary(v_cp["politics_detail"])
	var levs_cp: Dictionary = Dictionary(pol_cp["levers"])
	var dl_cp: Dictionary = Dictionary(levs_cp[SectPolitics.LEVER_NUDGE_DIAL])
	dl_cp["available"] = false
	dl_cp["reason"] = "insufficient_stones"
	dl_cp["stone_cost"] = 200
	dl_cp["ok_with_copay"] = true
	dl_cp["available_with_copay"] = true
	dl_cp["reason_with_copay"] = ""
	dl_cp["player_share_with_copay"] = 100
	dl_cp["treasury_share_with_copay"] = 100
	levs_cp[SectPolitics.LEVER_NUDGE_DIAL] = dl_cp
	pol_cp["levers"] = levs_cp
	v_cp["politics_detail"] = pol_cp
	var dip_cp: Dictionary = Dictionary(v_cp["diplomacy"])
	var acts_cp: Array = Array(dip_cp["actions"])
	var env_cp: Dictionary = Dictionary(acts_cp[0])
	env_cp["ok"] = false
	env_cp["reason"] = "insufficient_stones"
	env_cp["reason_params"] = {"need": 200, "have": 100}
	env_cp["stone_cost"] = 200
	env_cp["ok_with_copay"] = true
	env_cp["reason_with_copay"] = ""
	env_cp["player_share_with_copay"] = 100
	env_cp["treasury_share_with_copay"] = 100
	acts_cp[0] = env_cp
	dip_cp["actions"] = acts_cp
	v_cp["diplomacy"] = dip_cp
	var w_cp := _window(v_cp)
	# Toggle OFF: buttons disabled because player only has 50% (100 of 200 LT).
	assert_true((_find(w_cp, "LeverDialUp_tax") as Button).disabled, "Dial lever disabled when co-pay OFF at 50% stones")
	assert_true((_find(w_cp, "DiploAction_send_pact_envoy_s_ally") as Button).disabled, "Diplomacy envoy disabled when co-pay OFF at 50% stones")
	# Toggle ON: rebuilds live, enabling both buttons and showing 100 personal cost!
	var tog_cp: CheckBox = _find(w_cp, "SovereignCopayToggle") as CheckBox
	assert_true(tog_cp != null and not tog_cp.disabled, "SovereignCopayToggle rendered and enabled")
	tog_cp.button_pressed = true
	assert_false((_find(w_cp, "LeverDialUp_tax") as Button).disabled, "Dial lever ENABLED when co-pay toggled ON (ok_with_copay == true)")
	assert_false((_find(w_cp, "DiploAction_send_pact_envoy_s_ally") as Button).disabled, "Diplomacy envoy ENABLED when co-pay toggled ON")
	var dl_hdr: Label = _find(w_cp, "LeverDialHeader") as Label
	assert_true(dl_hdr != null and dl_hdr.text.contains("100"), "Dial header updates displayed personal cost to 100 when co-pay ON: %s" % (dl_hdr.text if dl_hdr != null else ""))
	# Toggle back OFF: buttons disable again cleanly!
	var tog_cp2: CheckBox = _find(w_cp, "SovereignCopayToggle") as CheckBox
	tog_cp2.button_pressed = false
	assert_true((_find(w_cp, "LeverDialUp_tax") as Button).disabled, "Dial lever re-disables when co-pay toggled OFF")

