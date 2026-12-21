extends DaoTestSuite
## Wave 3 Lane W3-E unit tests for Gameplay & Game Feel Polish Campaign (2026-12-14):
## - SectWindow: tong_chu Sovereign Steering, dial boundaries/tooltips, outmatched Thiên Xu warning, Rule-28 rival preview (`T2-05`)
## - PlacesPanel: local-probabilistic corroborate_clue picker & Set Rumor Tracking strip (`T1-08`, `T2-06`, `Codex P1-03`)
## - RankingsWindow: Sect Hegemony tab with deltas/war/champion counts & cultivator Tournament Champion badge (`T2-05`)
## - NewsWindow: Strategic Action CTAs (`T2-05`)
## - RelationshipsWindow: Giang Hồ Social Controls & badges (`T2-07`)
## - TooltipLayer: CK3-style Lock-Progress Ring with `reduced_motion` support (`P2-4`)


static func _find(root: Node, node_name: String) -> Node:
	return root.find_child(node_name, true, false)


static func _texts(root: Node) -> String:
	var out: PackedStringArray = PackedStringArray()
	for l in root.find_children("*", "Label", true, false):
		out.append((l as Label).text)
	return "\n".join(out)


static func _base_sect_view(rank_key: String = "tong_chu", is_elder_or_head: bool = true) -> Dictionary:
	return {
		"mode": "member",
		"in_sect": true,
		"event_waiting": false,
		"sect": {
			"id": "s1",
			"name": "Thanh Vân Tông",
			"name_han": "青雲宗",
			"gloss": "",
			"kind": "great",
			"alignment_name": "chính đạo",
			"specialty": "sword",
			"status": "active",
			"founded_year": 400,
			"fell_year": 0,
			"cause": "",
			"seat": {"id": "pl1", "name": "Thanh Vân Sơn"},
			"region": "Đông",
			"head": {
				"id": "p_head",
				"name": "Trần Vân",
				"realm_index": 3,
				"realm_label": "Nguyên Anh · Hậu Kỳ",
				"power": 4820.0,
			},
			"notables": [],
			"members": 64,
			"treasury": 12400,
			"levels": {},
			"regions": ["Đông"],
			"liege": {"id": "", "name": ""},
			"wonders": [
				{"id": "w_spire", "name": "Thanh Vân Linh Tháp", "kind": "spirit_spire", "stage": 1}
			],
		},
		"you": {
			"rank": rank_key,
			"rank_name": "Tông Chủ" if rank_key == "tong_chu" else "Trưởng Lão",
			"contribution": 900,
			"standing": 55.0,
			"power": 4200.0,
			"hostile": false,
		},
		"ladder": [
			{"rank": "ngoai_mon", "name": "Ngoại Môn", "current": false},
			{"rank": "noi_mon", "name": "Nội Môn", "current": false},
			{"rank": "truong_lao", "name": "Trưởng Lão", "current": rank_key == "truong_lao"},
			{"rank": "tong_chu", "name": "Tông Chủ", "current": rank_key == "tong_chu"},
		],
		"next": {"top": rank_key == "tong_chu", "reachable": false, "gate": []},
		"leave_preview": {"standing_now": 55.0, "desert_standing": -30.0, "desert_hostile": true, "hostile_threshold": -30.0},
		"join": {},
		"others": [],
		"great": [],
		"politics_detail": {
			"ok": true,
			"sect_id": "s1",
			"is_member": true,
			"is_elder_or_head": is_elder_or_head,
			"dials": {"tax": -2, "expansion": 2, "openness": 0, "war_readiness": 1, "recruitment": -1},
			"vassals": [],
			"weariness": 18.0,
			"compact_breach": 0.4,
			"compact_intervene_threshold": 2.0,
			"works_candidates": [
				{"work": "spirit_vein_array", "name": "Tụ Linh Đại Trận", "province_name": "Thanh Châu", "score": 8.4}
			],
			"pending_head_succession": {
				"mode": "contested",
				"contender_id": "p_head",
				"contender_name": "Trần Vân",
				"rival_realm_label": "Nguyên Anh · Hậu Kỳ",
				"rival_realm_index": 3,
				"rival_power": 4820.0,
				"can_challenge": true,
			},
			"can_challenge_head": true,
			"levers": {
				SectPolitics.LEVER_NUDGE_DIAL: {
					"available": true,
					"contrib_cost": 120,
					"stone_cost": 200,
					"allowed_dials": ["tax", "expansion", "openness"],
				},
				SectPolitics.LEVER_PETITION_THIEN_XU: {
					"available": true,
					"contrib_cost": 150,
					"stone_cost": 300,
					"eligible_targets": [
						{"id": "s_rival", "key": "huyet_sat", "name": "Huyết Sát Ma Tông", "compact_breach": 2.4}
					],
				},
			},
		},
	}


func test_sect_window_tong_chu_sovereign_steering_pin_and_copay() -> void:
	var w: SectWindow = auto_free(SectWindow.new())
	add_child(w)
	var actions: Array = []
	w.action_requested.connect(func(a: String, args: Array): actions.append([a, args]))
	var steering := {
		"ok": true,
		"has_sect": true,
		"sect_id": "s1",
		"is_tong_chu": true,
		"treasury": 12400.0,
		"sovereign_priority": {"pinned_wonder_id": "", "pinned_work_key": "spirit_vein_array"},
		"treasury_copay": {
			"eligible": true,
			"reason": "",
			"copay_lt": 200,
			"player_lt": 200,
			"total_lt": 400,
			"treasury": 12400.0,
			"solvency_floor": 3100.0,
			"next_eligible_season": -1,
		},
		"thien_xu_readiness": {},
		"thien_xu_by_rival": {},
	}
	w.tong_chu_steering_reader = func() -> Dictionary: return steering
	w.show_view(_base_sect_view("tong_chu"), "", false)

	assert_true(_find(w, "SectSovereignSteeringPanel") != null, "renders Sovereign Steering panel for tong_chu")
	var pin_w_btn := _find(w, "PinWonderBtn_w_spire") as Button
	var pin_wk_btn := _find(w, "PinWorkBtn_spirit_vein_array") as Button
	var clear_btn := _find(w, "ClearSovereignPinBtn") as Button
	var copay_toggle := _find(w, "SovereignCopayToggle") as CheckBox
	assert_true(pin_w_btn != null and not pin_w_btn.disabled, "unpinned Wonder button is clickable")
	assert_true(pin_wk_btn != null and pin_wk_btn.disabled, "currently pinned SectWorks button is marked disabled")
	assert_true(clear_btn != null and not clear_btn.disabled, "Clear Priority button shown when pinned")
	assert_true(copay_toggle != null and not copay_toggle.disabled, "eligible Conserved Treasury Co-Pay toggle enabled")

	pin_w_btn.pressed.emit()
	clear_btn.pressed.emit()
	copay_toggle.button_pressed = true
	var dial_up := _find(w, "LeverDialUp_openness") as Button
	assert_true(dial_up != null and not dial_up.disabled, "nudge dial button enabled with copay toggle")
	dial_up.pressed.emit()
	assert_eq(actions.size(), 3, "all three sovereign actions emitted")
	assert_eq(actions[0], ["pin_sovereign_priority", ["w_spire", ""]])
	assert_eq(actions[1], ["pin_sovereign_priority", ["", ""]])
	assert_eq(actions[2], ["use_sect_lever_dial", ["openness", 1, {"use_treasury_copay": true}]])

	# Non-head elder sees read-only status without head-only pin/copay controls
	var elder_v: Dictionary = SectWindow.enrich_from_wave_b(
		_base_sect_view("truong_lao", true),
		{},
		Dictionary(_base_sect_view("truong_lao", true)["politics_detail"]),
		{},
		{
			"ok": true,
			"is_tong_chu": false,
			"sovereign_priority": {"pinned_wonder_id": "w_spire", "pinned_wonder_name": "Thanh Vân Linh Tháp", "pinned_work_key": ""},
			"treasury_copay": {"eligible": false, "reason": "requires_tong_chu", "copay_lt": 0, "player_lt": 400, "total_lt": 400},
		}
	)
	w.tong_chu_steering_reader = Callable()
	w.show_view(elder_v, "", false)
	assert_true(_find(w, "PinWonderBtn_w_spire") == null, "non-head elder cannot see Head-Only pin button")
	assert_true(_find(w, "SovereignCopayToggle") == null, "non-head elder cannot see Head-Only co-pay toggle")


func test_sect_window_dial_boundaries_tooltips_and_thien_xu_outmatched_warning() -> void:
	var w: SectWindow = auto_free(SectWindow.new())
	add_child(w)
	var v: Dictionary = _base_sect_view("tong_chu")
	(v["politics_detail"] as Dictionary)["dials"] = {"tax": 0, "expansion": 4, "openness": 2, "war_readiness": 2, "recruitment": 2}
	v["tong_chu_steering"] = {
		"ok": true,
		"is_tong_chu": true,
		"sovereign_priority": {"pinned_wonder_id": "", "pinned_work_key": ""},
		"treasury_copay": {"eligible": false, "reason": "copay_on_cooldown", "copay_lt": 0, "player_lt": 400, "total_lt": 400, "next_eligible_season": 28},
		"thien_xu_readiness": {
			"ok": true,
			"target_sect_id": "s_rival",
			"strength_ratio": 0.92,
			"intervene_odds": 1.15,
			"outmatched": true,
			"warning_flag": true,
			"warning_reason": "keeper_outmatched",
		},
		"thien_xu_by_rival": {
			"s_rival": {
				"ok": true,
				"target_sect_id": "s_rival",
				"strength_ratio": 0.92,
				"intervene_odds": 1.15,
				"outmatched": true,
				"warning_flag": true,
				"warning_reason": "keeper_outmatched",
			}
		},
	}
	w.show_view(v, "", false)

	var tax_dn := _find(w, "LeverDialDown_tax") as Button
	var tax_up := _find(w, "LeverDialUp_tax") as Button
	var exp_dn := _find(w, "LeverDialDown_expansion") as Button
	var exp_up := _find(w, "LeverDialUp_expansion") as Button
	assert_true(tax_dn.disabled and not tax_up.disabled, "dial at 0 disables -1 and enables +1")
	assert_true(not exp_dn.disabled and exp_up.disabled, "dial at 4 disables +1 and enables -1")
	assert_true(tax_dn.has_meta(TooltipLayer.META), "dial button carries TooltipLayer tooltip")
	var tax_tip: Dictionary = Dictionary(tax_dn.get_meta(TooltipLayer.META))
	var tax_sum: String = str(tax_tip.get("summary", ""))
	assert_true(tax_sum.contains("0") or tax_sum.contains("minimum"), "boundary tooltip explains minimum bound (0): %s" % tax_sum)

	var copay_toggle := _find(w, "SovereignCopayToggle") as CheckBox
	assert_true(copay_toggle != null and copay_toggle.disabled, "cooldown co-pay toggle is disabled")
	assert_true(_find(w, "SovereignCopayReason") != null, "cooldown co-pay renders disabled reason")

	var warn_banner := _find(w, "ThienXuOutmatchedBanner") as Control
	assert_true(warn_banner != null, "explicit pre-flight warning banner shown when Thiên Xu is outmatched")
	assert_true(_texts(warn_banner).contains("0.92") and _texts(warn_banner).contains("1.15"), "warning banner displays sk/so ratio vs 1.15")
	var pet_btn := _find(w, "LeverPetition_huyet_sat") as Button
	assert_true(pet_btn != null and pet_btn.text.contains("[!]"), "outmatched target petition button displays warning cue")


func test_sect_window_rule28_head_succession_rival_preview() -> void:
	var w: SectWindow = auto_free(SectWindow.new())
	add_child(w)
	w.show_view(_base_sect_view("truong_lao", true), "", false)
	var prev_box := _find(w, "SectHeadRivalPreview") as Control
	assert_true(prev_box != null, "renders Rule-28 Head Succession rival preview before War Room")
	var txt: String = _texts(prev_box)
	assert_true(txt.contains("Trần Vân") and txt.contains("Nascent Soul"), "rival preview shows rival name and localized EN realm")
	assert_true(txt.contains("4,820") or txt.contains("4820"), "rival preview displays combat strength")
	assert_true(_find(prev_box, "RivalRealmCrest") != null, "rival preview displays realm crest")


func test_places_panel_local_probabilistic_corroborate_picker_and_set_rumors() -> void:
	var p: PlacesPanel = auto_free(PlacesPanel.new())
	add_child(p)
	p.open_panel("Thanh Vân Trấn", ["people"], false, [{"id": "pl1", "name": "Thanh Vân Trấn", "region": "Đông", "kind": "town", "here": true}], [], null)

	var corrob_calls: Array = []
	var rumor_calls: Array = []
	var sess_calls: Array = []
	p.clue_corroborate_requested.connect(func(cid: String, nid: String): corrob_calls.append([cid, nid]))
	p.set_rumor_requested.connect(func(sid: String): rumor_calls.append(sid))
	p.session_action_requested.connect(func(act: String, args: Array): sess_calls.append([act, args]))

	var clues := [
		{
			"id": "slot_a|r1",
			"slot": "slot_a",
			"kind": "rumour",
			"region_id": "r1",
			"region_name": "Đông Châu",
			"target_words": "ancient vault",
			"quality": 0.65,
			"debunked": false,
			"found": false,
			"corroborated": "",
			"corroborated_certain": false,
			"in_current_region": true,
			"can_corroborate": true,
			"eligible_contact_ids": ["n_friend", "n_neutral"],
			"best_contact_id": "n_friend",
			"season_cost": 0.15,
			"accuracy_pct": 100.0,
			"certainty_reason": "trusted_tie:ket_nghia",
			"unavailable_reason": "",
			"contact_quotes": [
				{
					"id": "n_friend",
					"name": "Lâm Phong",
					"attitude": 55,
					"favor_free": true,
					"quoted_cost_lt": 0,
					"season_cost": 0.15,
					"accuracy_pct": 100.0,
					"is_certain_tie": true,
					"certainty_reason": "trusted_tie:ket_nghia",
					"eligible": true,
					"unavailable_reason": "",
				},
				{
					"id": "n_neutral",
					"name": "Tống Tam",
					"attitude": 12,
					"favor_free": false,
					"quoted_cost_lt": 5,
					"season_cost": 0.15,
					"accuracy_pct": 68.0,
					"is_certain_tie": false,
					"certainty_reason": "",
					"eligible": true,
					"unavailable_reason": "",
				},
			],
		},
		{
			"id": "slot_b|r2",
			"slot": "slot_b",
			"kind": "rumour",
			"region_id": "r2",
			"region_name": "Bắc Mạc",
			"target_words": "frozen cavern",
			"quality": 0.40,
			"debunked": false,
			"found": false,
			"corroborated": "",
			"corroborated_certain": false,
			"in_current_region": false,
			"can_corroborate": false,
			"eligible_contact_ids": [],
			"contact_quotes": [],
			"unavailable_reason": "not_in_clue_region",
		},
	]
	var held_sets := [
		{
			"set_id": "set_azure_sword",
			"set_name": "Thanh Liên Kiếm Bộ",
			"held_pieces": ["azure_blade"],
			"missing_pieces": ["azure_sheath", "azure_seal"],
			"missing_piece_names": ["Thanh Liên Kiếm Vỏ", "Thanh Liên Ấn"],
			"total_pieces": 3,
			"inquire_cost_lt": 15,
			"inquire_season_cost": 0.15,
			"affordable": true,
		},
		{
			"set_id": "set_jade_bell",
			"set_name": "Ngọc Chung Bộ",
			"held_pieces": ["bell_1"],
			"missing_pieces": ["bell_2"],
			"missing_piece_names": ["Ngọc Chung Chùy"],
			"total_pieces": 2,
			"inquire_cost_lt": 500,
			"inquire_season_cost": 0.15,
			"affordable": false,
		},
	]
	p.set_discovery_clues(clues, true, [], held_sets)

	var meta_lbl := _find(p, "ClueWitnessMeta_slot_a_r1") as Label
	assert_true(meta_lbl != null, "witness metadata label rendered")
	assert_true(meta_lbl.text.contains("+55") and meta_lbl.text.contains("0.15") and meta_lbl.text.contains("100%"), meta_lbl.text)
	var picker := _find(p, "CorroborateContactPick_slot_a_r1") as OptionButton
	assert_true(picker != null and picker.item_count == 2, "multi-witness OptionButton populated from contact_quotes")
	picker.select(1)
	picker.item_selected.emit(1)
	var corr_btn := _find(p, "CorroborateClueBtn_slot_a_r1") as Button
	assert_true(corr_btn != null and not corr_btn.disabled, "corroborate button enabled for eligible witness")
	corr_btn.pressed.emit()
	assert_eq(corrob_calls, [["slot_a|r1", "n_neutral"]], "switching witness emits newly selected witness id")

	var unavail_lbl := _find(p, "ClueUnavailableReason_slot_b_r2") as Label
	var corr_b := _find(p, "CorroborateClueBtn_slot_b_r2") as Button
	assert_true(unavail_lbl != null and unavail_lbl.text.contains("Bắc Mạc"), "out-of-region clue explains region travel requirement")
	assert_true(corr_b != null and corr_b.disabled, "out-of-region corroborate button is disabled")

	var set_btn_ok := _find(p, "TrackSetRumorBtn_set_azure_sword") as Button
	var set_btn_no := _find(p, "TrackSetRumorBtn_set_jade_bell") as Button
	assert_true(set_btn_ok != null and not set_btn_ok.disabled, "affordable set rumor button enabled")
	assert_true(set_btn_no != null and set_btn_no.disabled, "unaffordable set rumor button disabled")
	set_btn_ok.pressed.emit()
	assert_eq(rumor_calls, ["set_azure_sword"], "set_rumor_requested emitted")
	assert_eq(sess_calls, [["track_set_rumor", ["set_azure_sword"]]], "session_action_requested emits track_set_rumor")


func test_rankings_window_sect_hegemony_tab_and_tournament_champion_badges() -> void:
	var w: RankingsWindow = auto_free(RankingsWindow.new())
	w.realm_names = ["Luyện Khí", "Trúc Cơ"]
	add_child(w)
	var opened: Array = []
	w.open_requested.connect(func(k: String, subj: String, sec: String): opened.append([k, subj, sec]))

	var base_v := {
		"on": true,
		"which": "0",
		"title": "Luyện Khí",
		"total": 2,
		"player_rank": 2,
		"player_realm": 0,
		"rows": [
			{
				"rank": 1,
				"id": "p_champ",
				"name": "Lý Bạch",
				"sect": "Thanh Vân Tông",
				"stage": "Đỉnh Phong",
				"power": 320.0,
				"rating": 320.0,
				"base": 300.0,
				"offset": 20.0,
				"state": "rated",
				"n": 6,
				"you": false,
				"move": 2,
				"new": false,
				"portrait": {},
				"tournament_champion": {"is_champion": true, "wins": 2, "renown": 140, "title": "Đông Châu Quán Quân", "last_year": 412},
			},
			{
				"rank": 2,
				"id": "p_me",
				"name": "Hàn Lập",
				"sect": "Thất Huyền Môn",
				"stage": "Hậu Kỳ",
				"power": 280.0,
				"rating": 280.0,
				"base": 280.0,
				"offset": 0.0,
				"state": "rated",
				"n": 4,
				"you": true,
				"move": 0,
				"new": false,
				"portrait": {},
				"tournament_champion": {"is_champion": false, "wins": 0, "renown": 0},
			},
		],
	}
	var heg := {
		"ok": true,
		"season": 16,
		"player_sect_id": "s_me",
		"player_sect_rank": 2,
		"rows": [
			{
				"rank": 1,
				"rank_delta": 2,
				"id": "s_great",
				"name": "Thanh Vân Tông",
				"kind": "great",
				"tier": 2,
				"provinces": 4,
				"power": 9800.0,
				"treasury": 24500.0,
				"at_war": true,
				"war_count": 1,
				"active_wars": [{"opponent_name": "Huyết Sát Tông"}],
				"champion_count": 2,
				"champions": [{"name": "Lý Bạch"}],
				"is_player_sect": false,
			},
			{
				"rank": 2,
				"rank_delta": -1,
				"id": "s_me",
				"name": "Thất Huyền Môn",
				"kind": "minor",
				"tier": 1,
				"provinces": 1,
				"power": 2400.0,
				"treasury": 4200.0,
				"at_war": false,
				"war_count": 0,
				"active_wars": [],
				"champion_count": 0,
				"champions": [],
				"is_player_sect": true,
			},
		],
	}
	w.show_view(RankingsWindow.enrich_with_sect_hegemony(base_v, heg), "", false)

	var r1: Control = w.row_of_rank(1)
	var r2: Control = w.row_of_rank(2)
	assert_true(r1 != null and r1.get_child(2) is Button, "champion row preserves NameLink Button at child index 2")
	assert_true(r1.find_child("TournamentChampionBadge", true, false) != null, "golden TournamentChampionBadge shown on champion row")
	assert_true(r2.find_child("TournamentChampionBadge", true, false) == null, "non-champion row omits TournamentChampionBadge")

	var heg_tab := _find(w, "Tab_sects") as Button
	assert_true(heg_tab != null, "Sect Hegemony tab button rendered")
	heg_tab.pressed.emit()

	assert_true(_find(w, "SectHegemonyColumnHead") != null, "Sect Hegemony table renders on tab click")
	var s1_row := _find(w, "SectHegemonyRow_s_great") as Control
	var s2_row := _find(w, "SectHegemonyRow_s_me") as Control
	assert_true(s1_row != null and s2_row != null, "renders both sect hegemony rows")
	assert_true(_texts(s1_row).contains("▲2"), "positive season rank delta rendered with ▲")
	assert_true(_texts(s2_row).contains("▼1"), "negative season rank delta rendered with ▼")
	assert_true(_find(s1_row, "SectWarBadge_s_great") != null, "active war badge rendered for warring sect")
	assert_true(_find(s1_row, "SectChampionCountBadge_s_great") != null, "champion count badge rendered")
	var slink := s1_row.find_child("SectNameLink", true, false) as Button
	slink.pressed.emit()
	assert_eq(opened, [["sect", "s_great", ""]], "clicking sect link opens sect window")


func test_news_window_strategic_action_ctas() -> void:
	var w: NewsWindow = auto_free(NewsWindow.new())
	add_child(w)
	var ctas_emitted: Array = []
	var acts_emitted: Array = []
	var opens_emitted: Array = []
	w.strategic_cta_requested.connect(func(k: String, p: Dictionary): ctas_emitted.append([k, p]))
	w.action_requested.connect(func(a: String, args: Array): acts_emitted.append([a, args]))
	w.open_requested.connect(func(k: String, subj: String, sec: String): opens_emitted.append([k, subj, sec]))

	w.show_view({
		"news": [
			{"id": "ev_war", "year": 405, "season": 0, "type": "sect_war", "data": {"war_id": "w1", "sect_id": "s1", "newsworthy": true}, "text": "Thanh Vân Tông declares war!"},
			{"id": "ev_tour", "year": 405, "season": 0, "type": "evergreen_tournament", "data": {"cycle_kind": "grand_tournament", "place_id": "pl_arena", "newsworthy": true}, "text": "Grand Tournament opens!"},
			{"id": "ev_gp", "year": 405, "season": 0, "type": "great_project_completed", "data": {"wonder_id": "w_spire", "place_id": "pl_spire", "newsworthy": true}, "text": "Great Wonder completed!"},
			{"id": "ev_mkt", "year": 405, "season": 0, "type": "market_shortage", "data": {"place_id": "pl_mkt", "auction_id": "auc_1", "newsworthy": true}, "text": "Herb shortage and grand auction!"},
		],
		"annals": [],
	}, "", false)

	var b_war := _find(_find(w, "News_ev_war"), "NewsCta_open_war_lens") as Button
	var b_tour := _find(_find(w, "News_ev_tour"), "NewsCta_enter_tournament") as Button
	var b_gp := _find(_find(w, "News_ev_gp"), "NewsCta_locate_wonder") as Button
	var b_mkt := _find(_find(w, "News_ev_mkt"), "NewsCta_open_market") as Button
	assert_true(b_war != null, "War row renders Open War Lens CTA")
	assert_true(b_tour != null, "Tournament row renders Enter Tournament CTA")
	assert_true(b_gp != null, "Great Project row renders Locate Wonder CTA")
	assert_true(b_mkt != null, "Shortage/Auction row renders Open Market CTA")

	b_war.pressed.emit()
	b_tour.pressed.emit()
	b_gp.pressed.emit()
	b_mkt.pressed.emit()
	assert_eq(ctas_emitted.size(), 4, "all 4 strategic CTAs emit strategic_cta_requested")
	assert_eq(acts_emitted[0], ["open_war_lens", ["w1"]])
	assert_eq(acts_emitted[1], ["enter_evergreen_tournament", []])
	assert_eq(acts_emitted[2], ["locate_wonder", ["pl_spire"]])
	assert_eq(opens_emitted[0], ["market", "pl_mkt", ""])


func test_relationships_window_giang_ho_social_controls_and_badges() -> void:
	var w: RelationshipsWindow = auto_free(RelationshipsWindow.new())
	add_child(w)
	var actions: Array = []
	w.action_requested.connect(func(a: String, args: Array): actions.append([a, args]))

	var rel_v := {
		"held": 5,
		"cap": 10,
		"soft_used": 0,
		"soft_limit": 5,
		"room": 5,
		"ties": [
			{"partner_id": "p_spouse", "partner": "Nam Cung Uyển", "group": "pinned", "alive": true, "attitude": 85, "band_word": "devoted", "realm": "Kết Đan", "kinds": [{"kind": "dao_lu", "band": "deep", "direction": ""}]},
			{"partner_id": "p_disc", "partner": "Thạch Mục", "group": "pinned", "alive": true, "attitude": 60, "band_word": "warm", "realm": "Trúc Cơ", "kinds": [{"kind": "disciple", "band": "firm", "direction": ""}]},
			{"partner_id": "p_sib", "partner": "Lệ Phi Vũ", "group": "pinned", "alive": true, "attitude": 72, "band_word": "close", "realm": "Trúc Cơ", "kinds": [{"kind": "ket_nghia", "band": "deep", "direction": ""}]},
			{"partner_id": "p_comp", "partner": "Tử Linh", "group": "pinned", "alive": true, "attitude": 68, "band_word": "close", "realm": "Kết Đan", "kinds": [{"kind": "companion", "band": "firm", "direction": ""}]},
			{"partner_id": "p_feud", "partner": "Mặc Cư Nhân", "group": "feud", "alive": true, "attitude": -90, "band_word": "hostile", "realm": "Kết Đan", "kinds": [{"kind": "feud", "direction": "toward_you"}]},
		],
		"met": [],
	}
	var social_v := {
		"ok": true,
		"dao_lu": {
			"spouses": [{"id": "p_spouse", "name": "Nam Cung Uyển", "player_home_id": "pl_home", "co_residing": false, "can_co_reside": true, "daolu_cult_pct": 8.0}],
		},
		"su_do": {
			"protector": {"active": true, "protector_id": "p_disc", "bonus_pct": 10.0},
			"disciples": [{"id": "p_disc", "name": "Thạch Mục", "co_located": true, "can_protect": true, "errand_eligible": true, "errand_cost_lt": 30, "errand_budget_lt": 50, "errand_cooldown_left": 0}],
			"masters": [],
		},
		"companions": {
			"guard": {"active": true, "hazard_mult": 0.8},
			"active": [{"id": "p_comp", "name": "Tử Linh", "co_located": true}],
		},
		"sworn_siblings": [{"id": "p_sib", "name": "Lệ Phi Vũ", "favour_owed": false, "p_help": 0.82, "can_call_help": true}],
		"feuds": {
			"feud_count": 1,
			"local_feud_count": 1,
			"cooldown_left": 0,
			"alarm_protected": true,
			"estimated_ambush_chance": 0.125,
			"rivals": [{"id": "p_feud", "name": "Mặc Cư Nhân", "in_player_region": true}],
		},
	}
	w.show_view(RelationshipsWindow.enrich_with_giang_ho_social(rel_v, social_v), "", false)

	var cr_btn := _find(w, "CoResideBtn_p_spouse") as Button
	var hp_badge := _find(w, "BreakthroughProtectorBadge_p_disc") as Control
	var err_btn := _find(w, "DispatchErrandBtn_p_disc") as Button
	var help_btn := _find(w, "CallSwornHelpBtn_p_sib") as Button
	var guard_badge := _find(w, "CompanionTravelGuardBadge_p_comp") as Control
	var feud_heat := _find(w, "FeudHeatBadge_p_feud") as Control
	var feud_alarm := _find(w, "FeudAlarmBadge_p_feud") as Control

	assert_true(cr_btn != null and not cr_btn.disabled, "Co-Reside button shown on dao_lu card")
	assert_true(hp_badge != null, "Hộ Pháp breakthrough protector active badge shown on su_do card")
	assert_true(err_btn != null and not err_btn.disabled, "Dispatch Errand button shown on disciple card")
	assert_true(help_btn != null and not help_btn.disabled, "Call for Help button shown on ket_nghia card")
	assert_true(guard_badge != null, "Travel Guard badge shown on traveling companion card")
	assert_true(feud_heat != null and feud_alarm != null, "Vendetta Heat and Alarm Array badges shown on feud card")

	cr_btn.pressed.emit()
	err_btn.pressed.emit()
	help_btn.pressed.emit()
	assert_eq(actions, [
		["co_reside_dao_lu", ["p_spouse"]],
		["dispatch_disciple_errand", ["p_disc", ""]],
		["call_sworn_sibling_help", ["p_sib", {}]],
	])


func test_tooltip_layer_ck3_lock_progress_ring_and_reduced_motion() -> void:
	var tl: TooltipLayer = auto_free(TooltipLayer.new())
	tl.chain.delay = 0.0
	tl.chain.lock_delay = 1.0
	tl.chain.lock_timer = true
	add_child(tl)

	var content := {"id": "tip_ring", "title": "Spiritual Vein", "summary": "Dense Qi gathers here."}
	tl.chain.advance(0.05, {"level": -1, "source": "src_1", "content": content})
	tl._sync()
	assert_true(tl.is_open(), "tooltip opens")
	var card: Control = tl.view(0)
	var ring := card.find_child("LockProgressRing", true, false) as Control
	assert_true(ring != null and not ring.visible, "LockProgressRing starts hidden before pointer rests in tooltip")

	# Rest 0.5s inside tooltip -> progress = 0.5, ring visible
	tl.chain.advance(0.5, {"level": 0, "word": ""})
	tl.update_lock_progress()
	assert_true(ring.visible, "LockProgressRing visible while hovering toward lock")
	assert_true(absf(float(ring.get_meta(&"progress", 0.0)) - 0.5) <= 0.02, "progress advances to ~0.5")

	# Reduced motion snaps progress to discrete static indicator (0.5) without smooth sweep
	tl.reduced_motion = true
	tl.chain.advance(0.25, {"level": 0, "word": ""})
	tl.update_lock_progress()
	assert_true(bool(ring.get_meta(&"reduced_motion", false)), "reduced_motion propagated to LockProgressRing")
	assert_true(absf(float(ring.get_meta(&"progress", 0.0)) - 0.5) <= 0.001, "reduced_motion holds discrete static progress 0.5")
	assert_true(absf(float(ring.get_meta(&"raw_progress", 0.0)) - 0.75) <= 0.02, "raw_progress tracks underlying 0.75")

	# Complete lock timer -> tooltip locks, LockBadge shown, LockProgressRing hidden
	tl.chain.advance(0.3, {"level": 0, "word": ""})
	tl._sync()
	var badge := card.find_child("LockBadge", true, false) as Control
	assert_true(tl.chain.is_locked(), "tooltip locked after lock_delay")
	assert_true(badge != null and badge.visible, "LockBadge shown once locked")
	assert_true(not ring.visible, "LockProgressRing hides once tooltip locks")


func test_rankings_delta_unavailable_dash_and_places_season_time_reason() -> void:
	# Codex NEW-P3-02: RankingsWindow renders "—" when rank_delta_available is false.
	assert_eq(RankingsWindow._hegemony_delta_text(0, false), "—", "rank_delta_available=false renders em-dash")
	assert_eq(RankingsWindow._hegemony_delta_text(0, true), "=", "rank_delta_available=true with 0 delta renders '='")
	assert_eq(RankingsWindow._hegemony_delta_text(2, true), "▲2", "positive rank delta renders up arrow")

	# Codex NEW-P2-10: PlacesPanel explains insufficient_season_time clearly without hardcoded LT.
	var pp: PlacesPanel = auto_free(PlacesPanel.new())
	add_child(pp)
	var msg_time: String = pp._clue_unavailable_text("insufficient_season_time", "Trung Vực", 5)
	assert_true(msg_time.to_lower().contains("season") or msg_time.to_lower().contains("mùa"), "insufficient_season_time message mentions season time: %s" % msg_time)
	var msg_lt: String = pp._clue_unavailable_text("insufficient_stones", "Trung Vực", 5)
	assert_false(msg_lt.contains(" LT"), "insufficient_stones scrubbed hardcoded ' LT': %s" % msg_lt)


func test_f1_discovery_params_quests_l10n_places_locale_format_and_ambush_gates() -> void:
	var gd: GameData = game_data()
	var db := WorldDB.new()
	var s: GameSession = TestFixtures.minimal_session(8512, db, gd)
	var c: Character = s.player
	c.linh_thach = 500
	var loc_vi := Loc.new(gd.file("l10n_config"), TranslationDomain.new(), Loc.DEFAULT_CATALOG_DIR, Loc.DEFAULT_OVERLAY_ROOT, gd)
	loc_vi.set_locale("vi")
	if s.knowledge == null:
		s.knowledge = MapKnowledge.new()

	# 1. F-P1-5: Discovery.inquire_set_rumor returns BOTH params and text_params.
	var sets_raw: Variant = gd.file("items_sets").get("sets", [])
	var first_sid: String = ""
	var pieces: Array = []
	if sets_raw is Array and not (sets_raw as Array).is_empty():
		var sdef0: Dictionary = (sets_raw as Array)[0] as Dictionary
		first_sid = str(sdef0.get("id", ""))
		pieces = Array(sdef0.get("pieces", []))
	elif sets_raw is Dictionary and not (sets_raw as Dictionary).is_empty():
		first_sid = str((sets_raw as Dictionary).keys()[0])
		pieces = Array(((sets_raw as Dictionary)[first_sid] as Dictionary).get("pieces", []))
	if first_sid != "" and pieces.size() >= 2:
		var p0_id: String = str(pieces[0])
		var held_it: Dictionary = {"id": "it_set_0", "kind": "artifact", "named": p0_id, "owner_id": c.id, "name": p0_id}
		db.put("items", held_it)
		var inq: Dictionary = Discovery.inquire_set_rumor(gd, db, s, first_sid)
		assert_true(bool(inq.get("ok", false)), "inquire_set_rumor succeeds: %s" % str(inq))
		assert_true(inq.has("params") and inq.has("text_params"), "inquire_set_rumor returns both params and text_params")
		assert_eq(Dictionary(inq.get("params", {})), Dictionary(inq.get("text_params", {})), "params matches text_params")

	# 2. Codex R5-P2-03: non-certain corroboration emits distinct tentative L10n keys with accuracy_pct & witnesses_needed.
	db.put("regions", {"id": "r_tent", "name": "Đông Hoang"})
	db.put("places", {"id": "p_tent", "name": "Thanh Phong Thành", "region_id": "r_tent"})
	c.location_id = "p_tent"
	var reg_id: String = "r_tent"
	var wit_id: String = db.add("people", {"name": "Lão Lý", "alive": true, "location_id": "p_tent", "realm_index": 1, "attitude": 10})
	s.knowledge.clues.append({"id": "cl_tent", "slot": "sl_tent", "kind": "rumour", "region": reg_id, "quality": 0.6, "false": false})
	var corr_res: Dictionary = Discovery.corroborate_clue(db, s, "cl_tent", wit_id, null, {"roll_override": 0.01})
	assert_true(bool(corr_res.get("ok", false)), "corroborate_clue succeeds: %s" % str(corr_res))
	assert_false(bool(corr_res.get("certain", true)), "single non-pinned witness is tentative (certain == false)")
	assert_eq(str(corr_res.get("text_key", "")), "ui.discovery.corroborate_tentative_true", "tentative true corroboration uses tentative L10n key")
	var cp: Dictionary = Dictionary(corr_res.get("params", {}))
	assert_true(cp.has("accuracy_pct") and cp.has("witnesses_needed"), "tentative corroboration params carry accuracy_pct & witnesses_needed")

	# 3. Swarm P2-2: QuestsWindow localizes Beast Tide defense bounty via name_key/stake_text_key/offer_text_key.
	var qw: QuestsWindow = auto_free(QuestsWindow.new())
	qw.loc = loc_vi
	add_child(qw)
	var raw_bt_q := {
		"id": "q_bt_vi",
		"name": "English Fallback Name",
		"name_key": "ui.quest.evergreen_defense.name_beast_tide",
		"name_params": {"region": "Đông Hoang"},
		"stake_text": "English Stake",
		"stake_text_key": "ui.quest.evergreen_defense.stake_beast_tide",
		"stake_text_params": {"region": "Đông Hoang"},
		"offer_text": ["English Offer"],
		"offer_text_key": "ui.quest.evergreen_defense.offer_beast_tide",
		"offer_text_params": {"region": "Đông Hoang", "place": "Thanh Phong Thành", "seasons": 3},
	}
	var loc_q: Dictionary = qw._localize_quest_fields(raw_bt_q)
	if loc_vi.has_key("ui.quest.evergreen_defense.name_beast_tide"):
		assert_eq(str(loc_q.get("name", "")), loc_vi.t("ui.quest.evergreen_defense.name_beast_tide", {"region": "Đông Hoang"}))
	if loc_vi.has_key("ui.quest.evergreen_defense.stake_beast_tide"):
		assert_eq(str(loc_q.get("stake_text", "")), loc_vi.t("ui.quest.evergreen_defense.stake_beast_tide", {"region": "Đông Hoang"}))

	# 4. Swarm P2-3: PlacesPanel formats decimal seasons via LocaleFormat (comma in VI) and has no "Att"/"LT".
	var pp: PlacesPanel = auto_free(PlacesPanel.new())
	pp.loc = loc_vi
	add_child(pp)
	assert_eq(pp._fmt_dec(0.15, 2), loc_vi.fmt.format_decimal(0.15, 2), "PlacesPanel formats decimal season cost via LocaleFormat")
	assert_true(pp._fmt_dec(0.15, 2).contains(","), "VI locale formats 0.15 with comma decimal separator")

	# 5. Codex P2-04: formations query builds independent diagram_guard_by_preset / node_gate_by_preset maps.
	var fview: Dictionary = GameQuery.formations(s)
	var fpool: Array = Array(fview.get("pool", []))
	if not fpool.is_empty():
		var fp0: Dictionary = fpool[0] as Dictionary
		assert_true(fp0.has("diagram_guard_by_preset") and fp0.has("node_gate_by_preset"), "formation pool exposes independent per-preset gate maps")
		var dgm: Dictionary = Dictionary(fp0.get("diagram_guard_by_preset", {}))
		assert_true(dgm.has("foreseen") and dgm.has("ambush"), "diagram_guard_by_preset contains both foreseen and ambush keys")
	s.shutdown()
