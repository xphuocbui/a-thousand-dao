extends DaoTestSuite
## Wave C — Lane C2 Buildcraft, Đạo Đồ, Ways, Formation & Character UI verification:
## (a) `not_run` out-of-fight badge, leaf-respec copy & unallocate action in WayGraphView + slot source badges in WayGlimpseModal
## (b) C¹ soft-knee (6.0 pp) & uncapped >10 pp backlash mitigation in PerkPickerOverlay, BuildPreflightStrip & CharacterWindow
## (c) Distinct `matched_art_count` & live `Δ Chiến lực` in ItemCardView
## (d) Combat Sustain & Cap Telemetry (incl. signed negative cost_red, L1..L5, Benchmark) in CharacterWindow,
##     plus DaoDoScreen pre-commit Δ Chiến lực, Benchmark, Build Seeds, Subtree Respec, Mastery Unallocate & SideTreeView dormant state
## (e) Real `formation_power_pct`, node warnings, pre-committed Guard/Gambit selector & Plain-Row priority Up/Down in FormationBoard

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


static func _has_forbidden_emoji(txt: String) -> bool:
	var re := RegEx.new()
	re.compile("[\\x{1F300}-\\x{1FAFF}\\x{26A0}\\x{2705}\\x{274C}\\x{2B50}]")
	return re.search(txt) != null


# =============================================================================
# (a) WayGraphView `not_run` badge, leaf respec & WayGlimpseModal slot badges
# =============================================================================
func test_way_graph_not_run_badge_and_leaf_respec() -> void:
	var gd: GameData = _gd()
	var loc: Loc = _loc_en()
	# Locate a real genuinely unimplemented `not_run` effect in combat_effects.json (excluding live GDScript out-of-fight rules)
	var not_run_eff: String = ""
	var ef_map: Dictionary = Dictionary(gd.file("combat_effects").get("effects", {}))
	for ek in ef_map:
		var eks: String = str(ek)
		if WayGraphView.OUT_OF_FIGHT_LIVE_EFFECTS.has(eks):
			continue
		var ev: Variant = ef_map[ek]
		if ev is Dictionary:
			var nr: Variant = (ev as Dictionary).get("not_run", false)
			if (nr is bool and (nr as bool)) or (nr is String and (nr as String).strip_edges() != ""):
				not_run_eff = eks
				break
	assert_true(not_run_eff != "", "combat_effects.json must contain at least one genuinely unimplemented not_run effect")

	var wg: WayGraphView = auto_free(WayGraphView.new())
	wg.loc = loc
	wg.effect_not_run = {
		not_run_eff: {"not_run": true, "out_of_fight_live": false},
		"Innate Understanding": {"not_run": false, "out_of_fight_live": true},
		"The Avatar Walks": {"not_run": false, "out_of_fight_live": true},
	}
	wg.size = Vector2(1080, 620)
	add_child(wg)

	var ways_data := {
		"points": 10,
		"node_cost": 2,
		"realm": 2,
		"respec_pills": 1,
		"ways": [
			{
				"id": "kiem",
				"name": "Kiếm Đạo",
				"title": "Kiếm Tâm Thông Minh",
				"gloss": "The Sword",
				"summary": "Precision blades.",
				"category": "arms",
				"accent": "#C8D6E5",
				"start_id": 0,
				"state": "keystoned",
				"points_spent": 4,
				"open_nodes": [0, 1, 2, 3],
				"facets": [{"id": "heart", "name": "Kiếm Tâm", "gloss": "Sword Heart"}],
				"nodes": [
					{"id": 0, "name": "Sword Origin", "kind": "start", "facet": "root", "x": 0.0, "y": 0.0, "open": true, "cost": 0, "mod_lines": []},
					{"id": 1, "name": "Keen Mid", "kind": "small", "facet": "heart", "x": 2.0, "y": 0.0, "open": true, "cost": 2, "mod_lines": ["+5% attack"]},
					{"id": 2, "name": "Out-of-Fight Capstone", "kind": "capstone", "effect_tier": "keystone", "facet": "heart", "x": 4.0, "y": 0.0, "open": true, "cost": 2, "effect": not_run_eff, "mod_lines": []},
					{"id": 3, "name": "Live Out-of-Fight Rule", "kind": "capstone", "effect_tier": "enabler", "facet": "heart", "x": 2.0, "y": 2.0, "open": true, "cost": 2, "effect": "Innate Understanding", "mod_lines": []},
				],
				"edges": [[0, 1], [1, 2], [1, 3]],
			}
		],
	}
	wg.set_view(ways_data, false)
	assert_true(wg.is_node_not_run(ways_data["ways"][0]["nodes"][2]), "genuinely unimplemented not_run effect flagged")
	assert_false(wg.is_node_not_run(ways_data["ways"][0]["nodes"][1]), "regular node is not flagged not_run")
	assert_true(wg.is_node_out_of_fight_live(ways_data["ways"][0]["nodes"][3]), "Innate Understanding flagged out_of_fight_live")
	assert_false(wg.is_node_not_run(ways_data["ways"][0]["nodes"][3]), "live out-of-fight rule is NOT flagged not_run")

	# Clicking live out-of-fight capstone shows active badge, NOT not-yet-active warning
	wg.click_node(3)
	var live_card_txt: String = wg.card_text()
	assert_true(live_card_txt.contains("Out-of-fight rule — active"), "active out-of-fight badge shown: %s" % live_card_txt)
	assert_false(live_card_txt.contains("not yet active"), "live out-of-fight rule must never say not yet active")

	# Clicking open leaf node 2 pins its card, shows the not_run badge, accurate respec copy, and Unallocate Leaf Node button
	wg.click_node(2)
	var card_txt: String = wg.card_text()
	assert_true(card_txt.contains("Out-of-fight rule — not yet active"), "not_run badge displayed on card: %s" % card_txt)
	assert_true(card_txt.contains("Way slots are permanent; leaf nodes within a Way can be unallocated"), "updated leaf-respec policy note shown: %s" % card_txt)
	assert_false(card_txt.to_lower().contains("way nodes are permanent"), "stale permanent-nodes copy removed")
	assert_false(_has_forbidden_emoji(card_txt), "no raw emojis in WayGraphView card")

	# Tooltip also includes not_run badge and accurate respec policy
	var tip: Dictionary = wg.node_tooltip_content(2)
	var tip_joined: String = "\n".join(PackedStringArray(Array(tip.get("lines", []))))
	assert_true(tip_joined.contains("Out-of-fight rule — not yet active"), "node tooltip shows not_run warning")
	assert_true(tip_joined.contains("leaf nodes within a Way can be unallocated"), "node tooltip shows leaf respec note")

	# Interior node 1 cannot be unallocated (would disconnect 2); leaf node 2 can be unallocated
	var chk_mid: Dictionary = wg.can_unallocate_node(1)
	assert_false(bool(chk_mid.get("ok", true)), "interior node blocked by connectivity check")
	assert_eq(str(chk_mid.get("reason_code", "")), "would_disconnect")
	var chk_leaf: Dictionary = wg.can_unallocate_node(2)
	assert_true(bool(chk_leaf.get("ok", false)), "leaf node eligible for within-Way unallocate")
	assert_int(int(chk_leaf.get("cost_lt", 0))).is_greater(0)

	# Trigger Unallocate Leaf Node -> confirm -> emits action_requested("unallocate_way_node", ["kiem", 2, false])
	var emitted: Array = []
	wg.action_requested.connect(func(act: String, args: Array): emitted.append([act, args]))
	var ref_btn: Button = wg.find_child("WayRefundNodeBtn", true, false) as Button
	assert_true(ref_btn != null and ref_btn.visible, "WayRefundNodeBtn shown on pinned open leaf node")
	ref_btn.pressed.emit()
	var stones_btn: Button = wg.find_child("WayRefundStonesBtn", true, false) as Button
	assert_true(stones_btn != null and stones_btn.visible, "WayRefundStonesBtn shown after arming")
	stones_btn.pressed.emit()
	assert_eq(emitted.size(), 1, "unallocate_way_node action emitted")
	assert_eq(str(emitted[0][0]), "unallocate_way_node")
	assert_eq(emitted[0][1], ["kiem", 2, false])


func test_way_glimpse_modal_slot_source_badges() -> void:
	var gd: GameData = _gd()
	var loc: Loc = _loc_en()
	var modal: WayGlimpseModal = auto_free(WayGlimpseModal.new())
	modal.loc = loc
	add_child(modal)
	var view_d: Dictionary = WayGlimpseModal.sample_view(gd, ["kiem", "hoa", "thoi"])
	modal.open_modal(view_d)
	var all_txt: String = _collect_texts(modal)
	assert_true(all_txt.contains("Live Build Match"), "Slot 1 shows Live Build Match badge")
	assert_true(all_txt.contains("Root & Manual Affinity"), "Slot 2 shows Root & Manual Affinity badge")
	assert_true(all_txt.contains("Sect Signature"), "Slot 3 shows Sect Signature badge")
	assert_false(_has_forbidden_emoji(all_txt), "no raw emojis in WayGlimpseModal")

	# WC-P1-10: WayGlimpseModal shows compact not_run pill on permanent offer cards with genuinely inactive capstone
	var nr_ways := {
		"points": 10,
		"node_cost": 2,
		"realm": 2,
		"pending_way_glimpse": {
			"realm": 2,
			"offer_cards": [
				{
					"id": "inactive_way",
					"name": "Test Inactive Way",
					"title": "Tĩnh Tâm",
					"gloss": "Inactive Test",
					"summary": "Test summary",
					"category": "arms",
					"accent": "#C8D6E5",
					"req": {},
					"facets": [],
					"capstones": ["Test Cap (Unimplemented Cap)"],
					"capstone_effects": ["Unimplemented Cap"],
				},
				{
					"id": "live_way",
					"name": "Test Live Way",
					"title": "Ngộ Đạo",
					"gloss": "Live Test",
					"summary": "Live summary",
					"category": "arms",
					"accent": "#C8D6E5",
					"req": {},
					"facets": [],
					"capstones": ["Ngộ Tính (Innate Understanding)"],
					"capstone_effects": ["Innate Understanding"],
				},
			],
		},
	}
	var nr_map := {
		"Unimplemented Cap": {"not_run": true, "out_of_fight_live": false},
		"Innate Understanding": {"not_run": false, "out_of_fight_live": true},
	}
	var nr_view: Dictionary = WayGlimpseModal.build_view(nr_ways, {}, {}, nr_map)
	modal.effect_not_run = nr_map
	modal.open_modal(nr_view)
	var card_inactive: Control = modal._cards.get("inactive_way") as Control
	var card_live: Control = modal._cards.get("live_way") as Control
	assert_true(card_inactive != null and card_inactive.find_child("CardNotRunBadge", true, false) != null, "Inactive capstone offer card shows CardNotRunBadge")
	assert_true(card_live != null and card_live.find_child("CardNotRunBadge", true, false) == null, "Live out-of-fight offer card does NOT show CardNotRunBadge")


# =============================================================================
# (b) PerkPickerOverlay & BuildPreflightStrip C¹ soft-knee breakdown
# =============================================================================
func test_soft_knee_breakdown_in_perk_picker_and_preflight() -> void:
	var gd: GameData = _gd()
	var loc: Loc = _loc_en()
	var ov: Dictionary = PerkPickerOverlay.build_offer_view(gd, ["dao_cot", "co_ngoc_tan_hon"], "birth", "tu_dinh", false, {}, loc)
	var perks: Array = Array(ov.get("perks", []))
	assert_eq(perks.size(), 2)
	for raw_p in perks:
		var pd: Dictionary = raw_p as Dictionary
		var joined: String = "\n".join(PackedStringArray(Array(pd.get("notes", []))))
		assert_true(joined.contains("6.0%") and joined.contains("diminishing returns"), "perk note cites 6.0%% diminishing returns: %s" % joined)
		assert_true(joined.contains("reduces backlash"), "perk note cites >10%% backlash reduction: %s" % joined)
		assert_false(joined.contains("soft-knee") or joined.contains("logarithmic") or joined.contains(" pp"), "no designer math jargon in perk note: %s" % joined)
		assert_false(joined.contains("10 pp extras ceiling"), "no stale flat 10 pp extras ceiling copy: %s" % joined)
		assert_false(joined.contains("q_extras_ceiling_pp"), "no stale internal ceiling key in copy: %s" % joined)

	# BuildPreflightStrip diminishing-returns lines & badge
	var extras := {
		"is_pill": true,
		"ceiling_pp": 10.0,
		"soft_knee_pp": 6.0,
		"raw_extras_pp": 14.0,
		"effective_extras_pp": 11.1,
		"overflow_pp": 4.0,
		"backlash_mitigation_frac": 0.2857,
	}
	var lines: Array[String] = BuildPreflightStrip.format_breakthrough_soft_knee_lines(extras, loc)
	var l_joined: String = "\n".join(PackedStringArray(lines))
	assert_true(l_joined.contains("6.0%") and l_joined.contains("diminishing returns"), "breakthrough extras lines explain 6.0% -> diminishing returns")
	assert_false(l_joined.contains("soft-knee") or l_joined.contains("logarithmic") or l_joined.contains(" pp") or l_joined.contains("(uncapped)"), "no designer math jargon in preflight lines")
	assert_true(l_joined.contains("28.6%") and l_joined.contains("backlash"), "overflow backlash mitigation shown cleanly")

	var host: VBoxContainer = auto_free(VBoxContainer.new())
	add_child(host)
	var strip: PanelContainer = BuildPreflightStrip.build_summary_strip(
		{"is_clean": true, "error_count": 0, "warning_count": 0, "active_art_ratio": "3 / 3", "breakthrough_extras": extras},
		host,
		loc,
		false
	)
	var stxt: String = _collect_texts(strip)
	assert_true(stxt.contains("diminishing returns above 6.0%") and stxt.contains("backlash"), "summary strip renders breakthrough diminishing-returns pill: %s" % stxt)
	assert_false(stxt.contains("soft-knee"), "no soft-knee jargon in summary strip pill")
	assert_false(_has_forbidden_emoji(stxt), "no raw emojis in BuildPreflightStrip")

	# CharacterWindow.breakthrough_breakdown_tip appends soft-knee explanation
	var bt_tip: Dictionary = CharacterWindow.breakthrough_breakdown_tip(
		"Breakthrough chance", {"total": 0.65, "steps": [], "extras": extras}, "", loc
	)
	var bt_joined: String = "\n".join(PackedStringArray(Array(bt_tip.get("lines", []))))
	assert_true(bt_joined.contains("6.0%") and bt_joined.contains("28.6%"), "breakthrough_breakdown_tip includes soft-knee & backlash mitigation")


# =============================================================================
# (c) ItemCardView distinct `matched_art_count` & live `Δ Chiến lực`
# =============================================================================
func test_item_card_view_matched_arts_and_delta_power() -> void:
	var loc: Loc = _loc_en()
	var cmp := {
		"against_name": "Bronze Sword",
		"against_slot": "weapon",
		"has_build_context": true,
		"matched_art_count": 3,
		"equipped_matched_art_count": 1,
		"matching_mods_mine": 2,
		"matching_mods_equipped": 1,
		"raw_modifiers_mine": 2,
		"before_power": 1200.0,
		"after_power": 1345.0,
		"delta_power": 145.0,
		"rows": [
			{"label": "ATK", "mine": 42.0, "equipped": 30.0, "delta": 12.0, "unit": "flat"},
			{"label": "Matching mods", "mine": 2.0, "equipped": 1.0, "delta": 1.0, "unit": "count", "matched_art_count": 3},
			{"label": "Δ Power", "mine": 1345.0, "equipped": 1200.0, "delta": 145.0, "unit": "flat"},
		],
	}
	var sec: VBoxContainer = auto_free(ItemCardView.build_compare(cmp, 360.0, false, false, loc))
	add_child(sec)
	var txt: String = _collect_texts(sec)
	assert_true(sec.find_child("CompareMatchedArtsBadge", true, false) != null, "CompareMatchedArtsBadge rendered")
	assert_true(sec.find_child("CompareDeltaPowerBadge", true, false) != null, "CompareDeltaPowerBadge rendered")
	assert_true(txt.contains("Matches 3 active arts"), "distinct matched_art_count displayed: %s" % txt)
	assert_true(txt.contains("Δ Combat Power +145"), "live Δ Combat Power displayed: %s" % txt)
	assert_false(txt.contains("Δ Chiến lực"), "zero Vietnamese bleed in EN ItemCardView: %s" % txt)
	assert_false(_has_forbidden_emoji(txt), "no raw emojis in ItemCardView compare")

	# Zero matched arts warning state
	var cmp_zero: Dictionary = cmp.duplicate(true)
	cmp_zero["matched_art_count"] = 0
	cmp_zero["delta_power"] = -25.0
	var sec_z: VBoxContainer = auto_free(ItemCardView.build_compare(cmp_zero, 360.0, false, false, loc))
	add_child(sec_z)
	var txt_z: String = _collect_texts(sec_z)
	assert_true(txt_z.contains("0 active arts matched"), "zero matched arts state displayed: %s" % txt_z)
	assert_true(txt_z.contains("Δ Combat Power -25"), "negative Δ Combat Power displayed: %s" % txt_z)


# =============================================================================
# (d) CharacterWindow Sustain Telemetry & Benchmark + DaoDoScreen / SideTreeView
# =============================================================================
func test_character_window_sustain_telemetry_and_benchmark() -> void:
	var loc: Loc = _loc_en()
	var cw: CharacterWindow = auto_free(CharacterWindow.new())
	cw.loc = loc
	cw.size = Vector2(1280, 720)
	add_child(cw)

	var sustain := {
		"ok": true,
		"qi_regen_per_s": 12.40,
		"qi_burn_per_s": 18.90,
		"net_qi_per_s": -6.50,
		"est_oom_s": 14.5,
		"sustainable": false,
		"no_regen": false,
		"art_speed_eff_pct": 18.5,
		"caps": {
			"evade": {"value_pct": 60.0, "cap_pct": 60.0, "capped": true},
			"crit": {"value_pct": 32.5, "cap_pct": 85.0, "capped": false},
			"pierce": {"value_pct": 15.0, "cap_pct": 75.0, "capped": false},
			"cost_red": {"value_pct": -12.0, "cap_pct": 50.0, "capped": false},
			"reserved": {"value_pct": 20.0, "cap_pct": 90.0, "capped": false},
		},
		"layers": [
			{"layer": "L1", "value": 225.0, "cap": 300.0, "capped": false, "soft_cap": 200.0, "past_soft_cap": true},
			{"layer": "L2", "value": 45.0, "cap": 100.0, "capped": false},
			{"layer": "L3", "value": 100.0, "cap": 100.0, "capped": true},
			{"layer": "L4", "value": 10.0, "cap": 100.0, "capped": false},
			{"layer": "L5", "value": 0.0, "cap": 100.0, "capped": false},
		],
	}
	var bench_payload := {
		"ok": true,
		"samples": 24,
		"realm_label": "Trúc Cơ Sơ Kỳ",
		"exclude_consumables": true,
		"typical": {"win_pct": 75.0, "draw_pct": 8.3, "score_pct": 79.2, "ci_half": 15.1, "median_s": 18.4, "oom_pct": 12.5, "wins": 18, "draws": 2, "losses": 4},
		"top_end": {"win_pct": 37.5, "draw_pct": 4.2, "score_pct": 39.6, "ci_half": 18.2, "median_s": 22.1, "oom_pct": 33.3, "wins": 9, "draws": 1, "losses": 14},
	}
	cw.benchmark_reader = func(_samples: int) -> Dictionary: return bench_payload

	var char_view := {
		"id": "p1",
		"name": "Lâm Phong",
		"is_player": true,
		"alive": true,
		"realm_index": 1,
		"realm_label": "Trúc Cơ Sơ Kỳ",
		"combat": [{"key": "crit", "label": "Critical chance", "value": 0.325}],
	}
	char_view = CharacterWindow.enrich_from_sustain(char_view, sustain)
	cw.show_view(char_view, "combat", false)
	var txt: String = _collect_texts(cw)
	assert_true(cw.find_child("SustainTelemetrySection", true, false) != null, "SustainTelemetrySection rendered")
	assert_true(txt.contains("Dry at ~14.5s"), "estimated dry_at_s shown: %s" % txt)
	assert_true(txt.contains("12.40/s") and txt.contains("18.90/s"), "Qi regen vs burn/s shown")
	assert_true(txt.contains("-12.0%"), "signed negative cost_red_eff preserved: %s" % txt)
	assert_true(txt.contains("+18.5%"), "art_speed_eff_pct shown")
	assert_true(txt.contains("L1: 225.0 / 300") and txt.contains("L3: 100.0 / 100"), "L1..L5 layer caps shown")
	assert_false(_has_forbidden_emoji(txt), "no raw emojis in CharacterWindow sustain telemetry")

	# Click Benchmark (24 Fights) button -> renders inline benchmark result with Wilson CI & exclude_consumables note
	var bbtn: Button = cw.find_child("CharBenchmarkBtn", true, false) as Button
	assert_true(bbtn != null, "CharBenchmarkBtn present on Combat tab")
	bbtn.pressed.emit()
	var btxt: String = _collect_texts(cw)
	assert_true(btxt.contains("75.0%") and btxt.contains("79.2%") and btxt.contains("95% Wilson CI"), "benchmark win/score/CI rendered")
	assert_true(btxt.contains("consumables & talismans excluded"), "pure-arena consumables & talismans excluded note rendered")


func test_side_tree_dormant_and_dao_do_buildcraft_tools() -> void:
	var loc: Loc = _loc_en()
	# 1. SideTreeView dormant active=false + inactive_reason + preserved ranks
	var stv: SideTreeView = auto_free(SideTreeView.new())
	stv.loc = loc
	add_child(stv)
	stv.set_view(
		{
			"points": 5,
			"trees": [
				{
					"tree_id": "tech:sword_art",
					"kind": "technique",
					"name": "Thanh Liên Kiếm Quyết",
					"badge": "Known Technique",
					"template_title": "Sword Side-Tree",
					"subtitle": "Precision path",
					"element": "kim",
					"active": false,
					"inactive_reason": "Slot this technique to activate its Side-Tree bonuses.",
					"points_spent": 3,
					"max_points": 8,
					"nodes": [
						{"id": "n1", "name": "Lotus Root", "kind": "root", "rank": 2, "max_rank": 3, "x": 0.5, "y": 0.2, "parents": [], "mod_lines_per_rank": ["+4% sword damage"], "mod_lines_active": ["+8% sword damage"]},
					],
				}
			],
		},
		false
	)
	var st_txt: String = _collect_texts(stv)
	assert_true(st_txt.contains("Dormant (3 rank(s) preserved)"), "dormant banner shows preserved ranks: %s" % st_txt)
	assert_true(st_txt.contains("Slot this technique to activate its Side-Tree bonuses."), "inactive_reason displayed")
	assert_true(st_txt.contains("Preserved (R2, dormant)"), "inspector marks ranks as preserved/dormant")

	# 2. DaoDoScreen Build Seeds, Benchmark & Pre-commit Δ Chiến lực
	var dds: DaoDoScreen = auto_free(DaoDoScreen.new())
	dds.loc = loc
	dds.tree = DaoDoTree.load_map(_gd())
	dds.size = Vector2(1280, 720)
	add_child(dds)
	dds.build_delta_reader = func(_pn: Array, _pm: Dictionary) -> Dictionary:
		return {
			"ok": true,
			"before_power": 500.0,
			"after_power": 585.0,
			"delta_power": 85.0,
			"matched_mods": [{"matched_art_count": 2}],
			"inactive_mod_count": 0,
		}
	dds.benchmark_reader = func(_n: int) -> Dictionary:
		return {
			"ok": true,
			"samples": 24,
			"realm_label": "Luyện Khí",
			"exclude_consumables": true,
			"typical": {"win_pct": 62.5, "draw_pct": 4.2, "score_pct": 64.6, "ci_half": 17.8, "median_s": 15.0, "oom_pct": 0.0, "wins": 15, "draws": 1, "losses": 8},
			"top_end": {"win_pct": 25.0, "draw_pct": 0.0, "score_pct": 25.0, "ci_half": 16.0, "median_s": 19.0, "oom_pct": 20.0, "wins": 6, "draws": 0, "losses": 18},
		}
	var start_id: int = int(dds.tree.start_of.get("kim", 0))
	# Pick one neighbor of start_id to plan for pre-commit Δ Chiến lực & subtree respec checks
	var nbrs: Array = dds.tree.neighbors(start_id)
	var first_nbr: int = int(nbrs[0]) if not nbrs.is_empty() else start_id
	dds.show_view(
		{
			"has_start": true,
			"start": start_id,
			"open": [start_id],
			"open_marks_count": 0,
			"points": 5,
			"purities": {"kim": 78.0, "hoa": 45.0, "hon_don": 0.0},
			"realm": 0,
			"respec_pills": 2,
			"bt_tree_summary": {"raw_sum": 4.0, "curved_bt_tree": 2.7, "k": 8.0},
		},
		"dao_do",
		false
	)
	dds.toggle_build_seeds()
	var seed_txt: String = _collect_texts(dds.find_child("BuildSeedsPanel", true, false))
	assert_true(seed_txt.contains("Edge & Precision"), "Build Seeds shows Metal root archetype: %s" % seed_txt)
	dds.run_benchmark(24)
	var bm_txt: String = _collect_texts(dds.find_child("BenchmarkPanel", true, false))
	assert_true(bm_txt.contains("62.5%") and bm_txt.contains("95% Wilson CI") and bm_txt.contains("consumables & talismans excluded"), "DaoDoScreen BenchmarkPanel renders full metrics")
	assert_false(_has_forbidden_emoji(seed_txt + bm_txt), "no raw emojis in DaoDoScreen overlays")

	# Plan a reachable node -> PlanDeltaBadge shows pre-commit Δ Chiến lực & matching arts
	if first_nbr != start_id:
		dds.node_reader = func(nid: int, _pl: Array) -> Dictionary:
			return {"ok": true, "id": nid, "name": "Node %d" % nid, "kind": "minor", "route": [nid], "cost": 1}
		dds.select_node(first_nbr)
		var pd_badge: Control = dds.find_child("PlanDeltaBadge", true, false) as Control
		assert_true(pd_badge != null and pd_badge.visible, "PlanDeltaBadge visible when nodes planned")
		var pd_txt: String = _collect_texts(pd_badge)
		assert_true(pd_txt.contains("Δ Combat Power: +85") and pd_txt.contains("2 active art(s) matched"), "PlanDeltaBadge displays delta & matched arts: %s" % pd_txt)
		assert_false(pd_txt.contains("Δ Chiến lực"), "zero Vietnamese bleed in EN PlanDeltaBadge: %s" % pd_txt)

	# Subtree respec button emits action_requested("respec_subtree", [id, false])
	if first_nbr != start_id:
		var nbr2_arr: Array = dds.tree.neighbors(first_nbr)
		var leaf_id: int = -1
		for cand in nbr2_arr:
			if int(cand) != start_id:
				leaf_id = int(cand)
				break
		if leaf_id >= 0:
			dds.node_reader = func(nid: int, _pl: Array) -> Dictionary:
				return {"ok": true, "id": nid, "name": "Node %d" % nid, "kind": "minor", "open": nid in [start_id, first_nbr, leaf_id]}
			dds.subtree_respec_reader = func(_nid: int) -> Dictionary:
				return {
					"ok": true,
					"nodes_to_remove": [first_nbr, leaf_id],
					"orphaned_mastery_clusters": [],
					"refunded_points": 2,
					"cost_lt": 400,
					"pill_cost": 1,
				}
			var dd_emitted: Array = []
			dds.action_requested.connect(func(act: String, args: Array): dd_emitted.append([act, args]))
			dds.show_view(
				{
					"has_start": true,
					"start": start_id,
					"open": [start_id, first_nbr, leaf_id],
					"open_marks_count": 2,
					"points": 3,
					"purities": {"kim": 78.0, "hoa": 45.0, "hon_don": 0.0},
					"realm": 0,
					"respec_pills": 1,
				},
				"dao_do",
				false
			)
			dds.select_node(first_nbr)
			var sub_btn: Button = dds.find_child("RespecSubtreeBtn", true, false) as Button
			assert_true(sub_btn != null and sub_btn.visible, "RespecSubtreeBtn shown on interior node")
			sub_btn.pressed.emit()
			var sub_lt: Button = dds.find_child("RespecSubtreeStonesBtn", true, false) as Button
			assert_true(sub_lt != null and sub_lt.visible, "RespecSubtreeStonesBtn shown after arming")
			sub_lt.pressed.emit()
			assert_eq(dd_emitted.size(), 1, "respec_subtree action emitted")
			assert_eq(str(dd_emitted[0][0]), "respec_subtree")
			assert_eq(dd_emitted[0][1], [first_nbr, false])


# =============================================================================
# (e) FormationBoard real `formation_power_pct`, warnings, guards & Plain-Row priority
# =============================================================================
func test_formation_board_power_pct_warnings_and_art_controls() -> void:
	var loc: Loc = _loc_en()
	var fb: FormationBoard = auto_free(FormationBoard.new())
	fb.loc = loc
	fb.size = Vector2(560, 320)
	add_child(fb)

	var diag_v := {
		"id": "tam_tai",
		"name": "Three Powers Array",
		"name_vi": "Tam Tài Trận",
		"level": 2,
		"level_eff": 2,
		"max_level": 5,
		"strength": 1.35,
		"formation_power_pct": 25.0,
		"open_nodes": 3,
		"total_nodes": 3,
		"node_warnings": [
			{"node": 1, "art": "palm_strike", "code": "scope_mismatch", "message": "Node 1: 'Palm Strike' lacks required tag(s) [sword]; node modifier will not apply."}
		],
		"nodes": [
			{"n": 1, "polarity": "+", "words": "+20% sword damage", "pos": [0.0, -1.0], "open": true, "unlock": 1, "art": "palm_strike", "art_name": "Palm Strike", "warnings": [{"node": 1, "code": "scope_mismatch", "message": "Node 1: 'Palm Strike' lacks required tag(s) [sword]; node modifier will not apply."}]},
			{"n": 2, "polarity": "-", "words": "+10% cost", "pos": [-1.0, 1.0], "open": true, "unlock": 1, "art": "sword_slash", "art_name": "Sword Slash", "warnings": []},
			{"n": 3, "polarity": "?", "words": "Foe HP <= 50%", "pos": [1.0, 1.0], "open": true, "unlock": 1, "art": "", "art_name": "", "warnings": []},
		],
		"links": [],
		"figure": [],
	}
	fb.show_view(diag_v)
	assert_float(fb.formation_power_pct()).is_equal_approx(25.0, 0.01)
	assert_eq(fb.placed_art_count(), 2, "counts 2 unique placed regular arts")
	var fp_txt: String = fb.formation_power_badge_text()
	assert_true(fp_txt.contains("+25%") and fp_txt.contains("1.35"), "formation_power_badge_text displays real FP & strength: %s" % fp_txt)
	assert_eq(fb.node_warnings().size(), 1, "node_warnings surfaced on FormationBoard")
	assert_false(_has_forbidden_emoji(fp_txt), "no raw emojis in FormationBoard badge")

	# Per-art Pre-Committed Guard/Gambit selector & Plain-Row Priority Up/Down controls
	var guard_events: Array = []
	var move_events: Array = []
	var ctrl_row: HBoxContainer = auto_free(
		FormationBoard.build_art_controls_row(
			{"id": "sword_slash", "name": "Sword Slash"},
			1,
			3,
			true,
			true,
			loc,
			func(aid: String, pid: String, gspec: Array): guard_events.append([aid, pid, gspec]),
			func(aid: String, delta: int): move_events.append([aid, delta])
		)
	)
	add_child(ctrl_row)
	var opt: OptionButton = ctrl_row.find_child("ArtGuardSelect_sword_slash", true, false) as OptionButton
	assert_true(opt != null, "ArtGuardSelect OptionButton created")
	assert_eq(str(opt.get_item_metadata(opt.selected)), "always", "guard defaults to Automatic (empty guard_spec)")
	var expected_guard_order: Array[String] = [
		"always", "hp_le_50", "hp_le_30", "qi_ge_25", "qi_ge_40", "qi_ge_65", "foe_hp_le_35", "cleanse_any", "after_6s"
	]
	assert_eq(opt.item_count, expected_guard_order.size(), "OptionButton exposes all expanded REGULAR_ART_GUARDS")
	for gi in expected_guard_order.size():
		assert_eq(str(opt.get_item_metadata(gi)), expected_guard_order[gi], "guard preset order at index %d" % gi)
	var finisher_idx: int = expected_guard_order.find("foe_hp_le_35")
	opt.select(finisher_idx)
	opt.item_selected.emit(finisher_idx)
	assert_eq(guard_events.size(), 1)
	assert_eq(str(guard_events[0][0]), "sword_slash")
	assert_eq(str(guard_events[0][1]), "foe_hp_le_35")
	assert_eq(str((guard_events[0][2][0] as Dictionary)["read"]), "foe.hp_share")

	var up_btn: Button = ctrl_row.find_child("ArtMoveUp_sword_slash", true, false) as Button
	var dn_btn: Button = ctrl_row.find_child("ArtMoveDown_sword_slash", true, false) as Button
	assert_true(up_btn != null and dn_btn != null, "Plain-Row priority Up/Down buttons created")
	up_btn.pressed.emit()
	dn_btn.pressed.emit()
	assert_eq(move_events, [["sword_slash", -1], ["sword_slash", 1]])

	# Opus P2-3: FormationBoard.format_node_warning localizes structured code/missing_tags/required_tag cleanly
	var w_scope: String = FormationBoard.format_node_warning(
		{"node": 1, "art": "palm_strike", "code": "scope_mismatch", "missing_tags": ["hoa", "sword"]},
		"Palm Strike",
		loc
	)
	assert_true(w_scope.contains("Fire") and w_scope.contains("Sword"), "scope_mismatch resolves element & tag labels: %s" % w_scope)
	assert_false(w_scope.contains("[hoa]"), "zero raw tag IDs in formatted warning")
	var w_adj: String = FormationBoard.format_node_warning(
		{"node": 2, "art": "sword_slash", "code": "adj_tag_unmet", "required_tag": "kim"},
		"Sword Slash",
		loc
	)
	assert_true(w_adj.contains("Metal"), "adj_tag_unmet resolves localized element tag: %s" % w_adj)


func test_character_window_formation_dto_derivation_and_perk_fallback_loc() -> void:
	var loc: Loc = _loc_en()
	var cw: CharacterWindow = auto_free(CharacterWindow.new())
	cw.loc = loc
	cw.size = Vector2(1280, 720)
	add_child(cw)

	# Show Formation tab with 2 regular arts + 1 talisman + persisted order/guards
	var v1 := {
		"id": "p1",
		"name": "Lâm Phong",
		"is_player": true,
		"alive": true,
		"realm_index": 1,
		"formations": {
			"active": {},
			"diagrams": [],
			"plain_order": ["art_b", "art_a"],
			"art_guards": {"art_a": [{"read": "own.hp_share", "op": "<=", "value": 0.50}]},
			"pool": [
				{"id": "art_a", "name": "Art A", "node": 0},
				{"id": "art_b", "name": "Art B", "node": 0},
				{"id": "tal_fire", "name": "Fire Talisman", "is_talisman": true, "node": 0},
				{"id": "phu_bao", "name": "Phù Bảo", "node": 0},
			],
		},
	}
	cw.show_view(v1, "formation", false)
	assert_eq(cw._plain_row_order, ["art_b", "art_a"], "_plain_row_order follows DTO and excludes talismans & phu_bao")
	assert_true(cw._art_guard_presets.has("art_a") and not cw._art_guard_presets.has("tal_fire"))

	# Refresh with art_b removed and art_c added -> stale art_b pruned, new art_c added cleanly
	var v2 := {
		"id": "p1",
		"name": "Lâm Phong",
		"is_player": true,
		"alive": true,
		"realm_index": 1,
		"formations": {
			"active": {},
			"diagrams": [],
			"plain_order": ["art_c", "art_a"],
			"art_guards": {},
			"pool": [
				{"id": "art_a", "name": "Art A", "node": 0},
				{"id": "art_c", "name": "Art C", "node": 0},
			],
		},
	}
	cw.show_view(v2, "formation", false)
	assert_eq(cw._plain_row_order, ["art_c", "art_a"], "refreshed DTO prunes removed art_b and tracks art_c")
	assert_true(cw._art_guard_presets.is_empty(), "refreshed DTO clears removed/reset guards")

	cw.reset_session()
	assert_true(cw._plain_row_order.is_empty(), "reset_session clears _plain_row_order")
	assert_true(cw._art_guard_presets.is_empty(), "reset_session clears _art_guard_presets")

	# WC-P2-10: PerkPickerOverlay.sample_view without GameData routes notes through Loc
	var sv_fb: Dictionary = PerkPickerOverlay.sample_view("birth_self_made", null, loc)
	var p0: Dictionary = Array(sv_fb.get("perks", []))[0] as Dictionary
	var n_joined: String = "\n".join(PackedStringArray(Array(p0.get("notes", []))))
	assert_true(n_joined.contains("6.0%"), "sample_view fallback notes routed through Loc cleanly")


func test_f_round2_talisman_filter_concave_subtree_fallback_and_busy_benchmark_guard() -> void:
	var loc: Loc = _loc_en()

	# 1. Codex R13: CharacterWindow filters out is_talisman, is_free_slot, and talisman_free_slot arts cleanly
	var cw: CharacterWindow = auto_free(CharacterWindow.new())
	cw.loc = loc
	cw.size = Vector2(1280, 720)
	add_child(cw)
	var v_form := {
		"id": "p1",
		"name": "Lâm Phong",
		"is_player": true,
		"alive": true,
		"realm_index": 2,
		"formations": {
			"active": {},
			"diagrams": [],
			"plain_order": ["art_a", "tal_free", "art_b"],
			"art_guards": {"art_a": [], "tal_free": [{"read": "own.hp_share", "op": "<=", "value": 0.50}]},
			"pool": [
				{"id": "art_a", "name": "Art A", "node": 0, "is_talisman": false, "is_free_slot": false},
				{"id": "art_b", "name": "Art B", "node": 0, "is_talisman": false, "is_free_slot": false},
				{"id": "tal_flag", "name": "Talisman Flag", "node": 0, "is_talisman": true, "is_free_slot": false},
				{"id": "tal_free", "name": "Free-Slot Talisman", "node": 0, "is_talisman": false, "is_free_slot": true},
				{"id": "tal_legacy_free", "name": "Legacy Free Slot", "node": 0, "talisman_free_slot": true},
				{"id": "phu_bao", "name": "Phù Bảo", "node": 0},
			],
		},
	}
	cw.show_view(v_form, "formation", false)
	assert_eq(cw._plain_row_order, ["art_a", "art_b"], "Plain-Row order excludes is_talisman, is_free_slot, talisman_free_slot, phu_bao")
	assert_true(cw.find_child("ArtGuardSelect_art_a", true, false) != null, "Regular art has guard selector")
	assert_true(cw.find_child("ArtGuardSelect_tal_flag", true, false) == null, "is_talisman art has NO guard selector")
	assert_true(cw.find_child("ArtGuardSelect_tal_free", true, false) == null, "is_free_slot art has NO guard selector")
	assert_true(cw.find_child("ArtGuardSelect_tal_legacy_free", true, false) == null, "talisman_free_slot art has NO guard selector")
	assert_true(cw.find_child("ArtMoveUp_tal_free", true, false) == null, "is_free_slot art has NO Plain-Row reorder button")

	# 2. Opus P2-5 residual: busy benchmark_reader returning {} does NOT open an empty benchmark panel
	cw.benchmark_reader = func(_samples: int) -> Dictionary: return {}
	cw.show_view({"id": "p1", "name": "Lâm Phong", "is_player": true, "alive": true, "realm_index": 1, "combat": []}, "combat", false)
	var cw_bm_out: Dictionary = cw.run_benchmark(24)
	assert_true(cw_bm_out.is_empty(), "CharacterWindow.run_benchmark returns {} when busy reader returns {}")
	assert_true(cw._benchmark_result.is_empty(), "CharacterWindow skips show_benchmark_result({}) when busy")

	var dds: DaoDoScreen = auto_free(DaoDoScreen.new())
	dds.loc = loc
	dds.tree = DaoDoTree.load_map(_gd())
	dds.size = Vector2(1280, 720)
	add_child(dds)
	dds.benchmark_reader = func(_samples: int) -> Dictionary: return {}
	var start_id: int = int(dds.tree.start_of.get("kim", 0))
	dds.show_view(
		{"has_start": true, "start": start_id, "open": [start_id], "open_marks_count": 0, "points": 5, "realm": 2},
		"dao_do",
		false
	)
	var dds_bm_out: Dictionary = dds.run_benchmark(24)
	assert_true(dds_bm_out.is_empty(), "DaoDoScreen.run_benchmark returns {} when busy reader returns {}")
	var bm_panel: Control = dds.find_child("BenchmarkPanel", true, false) as Control
	assert_true(bm_panel == null or not bm_panel.visible, "DaoDoScreen does NOT open empty BenchmarkPanel when busy")

	# 3. Council FR2-P3-01: DaoDoScreen.preview_respec_subtree standalone fallback uses DaoDoTree concave curve (>10 nodes)
	# Build a connected chain of 14 nodes from start_id so pruning node #1 removes 13 nodes (> knee=10)
	var open_chain: Array[int] = [start_id]
	var visited_c := {start_id: true}
	var queue_c: Array[int] = []
	for nb0 in dds.tree.neighbors(start_id):
		var nid0: int = int(nb0)
		if not visited_c.has(nid0):
			visited_c[nid0] = true
			open_chain.append(nid0)
			queue_c.append(nid0)
			break
	var root_prune: int = open_chain[1] if open_chain.size() > 1 else start_id
	var qh_c: int = 0
	while qh_c < queue_c.size() and open_chain.size() < 15:
		var cur_c: int = queue_c[qh_c]
		qh_c += 1
		for nb in dds.tree.neighbors(cur_c):
			var nid: int = int(nb)
			if not visited_c.has(nid) and nid != start_id:
				var connects_to_start: bool = dds.tree.neighbors(nid).has(start_id)
				if connects_to_start:
					continue
				visited_c[nid] = true
				open_chain.append(nid)
				queue_c.append(nid)
				if open_chain.size() >= 15:
					break
	dds.subtree_respec_reader = Callable()
	dds.show_view(
		{"has_start": true, "start": start_id, "open": open_chain, "open_marks_count": open_chain.size() - 1, "points": 2, "realm": 2},
		"dao_do",
		false
	)
	var prev_sub: Dictionary = dds.preview_respec_subtree(root_prune)
	assert_true(bool(prev_sub.get("ok", false)), "Standalone subtree respec preview succeeds")
	var removed_n: int = Array(prev_sub.get("nodes_to_remove", [])).size()
	assert_int(removed_n).is_greater(10)
	var ref_c := Character.new()
	ref_c.realm_index = 2
	var expected_lt: int = DaoDoTree.subtree_respec_cost_lt(ref_c, removed_n, null)
	var expected_pills: int = DaoDoTree.subtree_respec_pill_cost(removed_n)
	assert_eq(int(prev_sub.get("node_cost_lt", -1)), expected_lt, "Standalone fallback matches DaoDoTree.subtree_respec_cost_lt concave curve")
	assert_eq(int(prev_sub.get("pill_cost", -1)), expected_pills, "Standalone fallback matches DaoDoTree.subtree_respec_pill_cost")
	assert_int(int(prev_sub.get("node_cost_lt", 0))).is_greater(10 * DaoDoTree.respec_cost_lt(ref_c, null))
