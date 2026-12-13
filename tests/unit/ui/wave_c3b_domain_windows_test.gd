extends DaoTestSuite
## Wave C — Lane C3b unit tests covering all 8 updated Domain Windows:
## (a) SectWindow: Scripture Pavilion, Sect Treasury, Rule 28 tong_chu succession, 3 Strategic Levers,
##     Enforcement Hall + atone, Geopolitics + Top 5 SectWorks, yearly rank-scaled stipend.
## (b) TribulationScreen: pre-flight no_heal loadout warnings + Omen Checklist (Codex GP01),
##     Lv 110 Ascension Ritual (Phi Thang Nghi Thuc) + Peaceful Retirement (An nhien toa hoa).
## (c) SuccessionScreen & RelationshipsWindow: Cave Abode Escrow (free -1 vs reattune 1-season fee),
##     Heir Estate Priority Picker (protected_planted_herbs, Ascension heirlooms, 3-heirloom cap),
##     and Adopt as Child button for eligible NPCs.
## (d) EconomyWindow, MarketWindow & AuctionHouse: Realized Net Arbitrage (executable vs hypothetical
##     wallet_blocked/cargo_blocked), Continental Auctions + Watch Auction toggles + arrival ETA,
##     Great Wonders Ledger & Active Evergreen Cycles (Enter Tournament).
## (e) QuestsWindow: Travel-aware Quest Deadline Slack (slack_seasons + unreachable stop warnings)
##     and Regional Major Rumor Leads panel (including empty local board).
## (f) QA & ADR-0005/UI hygiene: zero raw Unicode emojis in all 8 edited files and zero built-in tooltip_text.

const _QuestsWindow := preload("res://src/ui/windows/quests_window.gd")

static var _cached_gd: GameData = null


static func _small_gd() -> GameData:
	if _cached_gd != null:
		return _cached_gd
	var base: GameData = GameData.load_from("res://assets/data")
	var files_copy: Dictionary = base.registry.files().duplicate()
	var wg: Dictionary = base.file("world_generation").duplicate(true)
	var cast: int = 0
	for n in Dictionary(base.file("world_history").get("living_cast_by_realm", {})).values():
		cast += int(n)
	wg["people"]["world_cultivators"] = cast + 20
	wg["people"]["world_cultivators_min"] = 0
	files_copy["world_generation"] = wg
	var rk: Dictionary = base.file("combat_rankings").duplicate(true)
	rk["enabled"] = false
	files_copy["combat_rankings"] = rk
	var gd := GameData.new()
	gd.setup(DataRegistry.from_files(files_copy))
	_cached_gd = gd
	return _cached_gd


func _session(seed_val: int = 7301) -> GameSession:
	return TestFixtures.cached_session(
		seed_val,
		{"mode": "roll", "name": "C3b Thử Nghiệm", "gender": "male", "origin": "tan_tu"},
		_small_gd()
	)


static func _all_texts(root: Node) -> String:
	var out: PackedStringArray = PackedStringArray()
	for l in root.find_children("*", "Label", true, false):
		out.append((l as Label).text)
	for b in root.find_children("*", "Button", true, false):
		out.append((b as Button).text)
	for r in root.find_children("*", "RichTextLabel", true, false):
		out.append((r as RichTextLabel).text)
	return "\n".join(out)


static func _assert_no_builtin_tips(suite: DaoTestSuite, root: Node) -> void:
	for c in root.find_children("*", "Control", true, false):
		var ctrl: Control = c as Control
		suite.assert_eq(ctrl.tooltip_text, "", "ADR-0005: Control %s must not use built-in tooltip_text" % ctrl.name)


# ==============================================================================
# (a) SectWindow — Pavilion, Treasury, Rule 28 Succession, 3 Levers, Stipend
# ==============================================================================


func test_sect_window_pavilion_treasury_levers_succession_enforcement_and_stipend() -> void:
	var w: SectWindow = auto_free(SectWindow.new())
	add_child(w)
	var base_view := {
		"mode": "member",
		"in_sect": true,
		"event_waiting": false,
		"sect": {
			"id": "sect_thanh_van",
			"name": "Thanh Vân Tông",
			"name_han": "青雲宗",
			"kind": "great",
			"alignment_name": "chính đạo",
			"specialty": "sword",
			"status": "active",
			"founded_year": 400,
			"seat": {"id": "pl_tv", "name": "Thanh Vân Sơn"},
			"region": "Đông",
			"head": {"id": "npc_head", "name": "Trần Vân"},
			"members": 64,
			"treasury": 12400,
			"levels": {},
			"regions": ["Đông"],
			"liege": {"id": "", "name": ""},
		},
		"you": {
			"rank": "truong_lao",
			"rank_name": "Elder",
			"contribution": 520,
			"standing": 45.0,
			"hostile": false,
		},
		"ladder": [
			{"rank": "ngoai_mon", "name": "Outer", "current": false},
			{"rank": "noi_mon", "name": "Inner", "current": false},
			{"rank": "truong_lao", "name": "Elder", "current": true},
			{"rank": "tong_chu", "name": "Sect Head", "current": false},
		],
		"next": {"rank": "tong_chu", "rank_name": "Sect Head", "reachable": true, "top": false, "cost": 1500, "missing": [], "gate": []},
		"leave_preview": {"standing_now": 45.0, "desert_standing": -30.0, "desert_hostile": true, "hostile_threshold": -30.0},
		"join": {},
		"others": [],
		"great": [],
	}
	var pavilion_treasury := {
		"ok": true,
		"sect_id": "sect_thanh_van",
		"is_member": true,
		"at_sect_location": true,
		"hostile_or_expelled": false,
		"contribution": 520,
		"player_stones": 1800,
		"yearly_stipend_lt": 360,
		"yearly_stipend_cp": 90,
		"stipend_rank_mult": 3.0,
		"pavilion_manuals": [
			{
				"tech_id": "tv_thanh_van_kiem_quyet",
				"name": "Thanh Vân Kiếm Quyết",
				"tier_name": "Earth",
				"required_rank": "noi_mon",
				"required_rank_name": "Inner Disciple",
				"contribution_cost": 300,
				"rank_ok": true,
				"standing_ok": true,
				"affordable": true,
				"already_known": false,
				"can_acquire": true,
				"reasons": [],
			},
			{
				"tech_id": "tv_thai_huyen_kiem_kinh",
				"name": "Thái Huyền Kiếm Kinh",
				"tier_name": "Heaven",
				"required_rank": "tong_chu",
				"required_rank_name": "Sect Head",
				"contribution_cost": 900,
				"rank_ok": false,
				"standing_ok": true,
				"affordable": false,
				"already_known": false,
				"can_acquire": false,
				"reasons": ["rank_too_low", "insufficient_contribution"],
			},
		],
		"treasury_stock": [
			{
				"slot_idx": 0,
				"slot_id": "slot_pill",
				"category": "pill",
				"name": "Trúc Cơ Đan",
				"kind": "pill",
				"qty": 1,
				"min_rank": "ngoai_mon",
				"contribution_cost": 120,
				"stone_cost": 200,
				"rank_ok": true,
				"already_purchased": false,
				"hostile_or_expelled": false,
				"at_sect_location": true,
				"affordable": true,
				"can_purchase": true,
				"reason": "",
			},
			{
				"slot_idx": 1,
				"slot_id": "slot_ore",
				"category": "material",
				"name": "Huyền Thiết Tinh",
				"kind": "ore",
				"qty": 2,
				"min_rank": "tong_chu",
				"contribution_cost": 400,
				"stone_cost": 500,
				"rank_ok": false,
				"already_purchased": false,
				"hostile_or_expelled": false,
				"at_sect_location": true,
				"affordable": true,
				"can_purchase": false,
				"reason": "rank_too_low",
			},
			{
				"slot_idx": 2,
				"slot_id": "slot_bought",
				"category": "talisman",
				"name": "Kiếm Khí Phù",
				"kind": "talisman",
				"qty": 1,
				"min_rank": "ngoai_mon",
				"contribution_cost": 50,
				"stone_cost": 80,
				"rank_ok": true,
				"already_purchased": true,
				"hostile_or_expelled": false,
				"at_sect_location": true,
				"affordable": true,
				"can_purchase": false,
				"reason": "already_purchased",
			},
		],
	}
	var politics_detail := {
		"ok": true,
		"is_member": true,
		"is_elder_or_head": true,
		"dials": {"aggression": 62, "orthodoxy": 78, "expansion": 44},
		"vassals": [{"key": "sect_luc_truc", "name": "Lục Trúc Môn", "loyalty": 68, "tribute_lt": 240}],
		"lord": {},
		"weariness": 22.5,
		"compact_breach": 18.0,
		"compact_intervene_threshold": 60.0,
		"works_candidates": [
			{"id": "w1", "name": "Hộ Sơn Đại Trận", "score": 92.0, "status": "active"},
			{"id": "w2", "name": "Tàng Kinh Các Mở Rộng", "score": 78.0, "status": "proposed"},
		],
		"has_pending_head_succession": true,
		"pending_head_succession": {
			"mode": "uncontested",
			"can_claim": true,
			"can_challenge": false,
			"rival_name": "",
			"reason": "",
		},
		"levers": {
			"lever_vassal_decree": {
				"available": true,
				"mode_details": {
					"press": {"available": true, "contrib_cost": 0, "stone_cost": 0, "reason": ""},
					"soothe": {"available": false, "contrib_cost": 800, "stone_cost": 1500, "reason": "insufficient_contribution"},
				},
			},
			"lever_nudge_dial": {
				"available": true,
				"contrib_cost": 150,
				"stone_cost": 200,
				"allowed_dials": ["aggression", "orthodoxy"],
			},
			"lever_petition_thien_xu": {
				"available": true,
				"contrib_cost": 200,
				"stone_cost": 400,
				"eligible_targets": [
					{"id": "sect_huyet_ma", "key": "sect_huyet_ma", "name": "Huyết Ma Điện", "compact_breach": 74.0},
				],
			},
		},
	}
	var enforcement := {
		"status": "expelled",
		"warning_count": 2,
		"can_atone": true,
		"atone_cost_lt": 900,
		"reason": "Breach of sect decree",
	}

	var enriched: Dictionary = SectWindow.enrich_from_wave_b(base_view, pavilion_treasury, politics_detail, enforcement)
	var actions: Array = []
	w.action_requested.connect(func(act: String, args: Array): actions.append([act, args]))
	w.show_view(enriched, "", false)

	var txt: String = _all_texts(w)
	# Yearly stipend
	assert_true(w.find_child("YearlyStipendRow", true, false) != null, "YearlyStipendRow rendered")
	assert_true(txt.contains("360") and txt.contains("90"), "yearly stipend LT & CP shown")

	# Enforcement Hall + Atone button
	assert_true(w.find_child("SectEnforcementPanel", true, false) != null, "Enforcement panel rendered")
	var atone_btn: Button = w.find_child("AtoneExpulsionBtn", true, false) as Button
	assert_true(atone_btn != null and not atone_btn.disabled, "AtoneExpulsionBtn enabled")
	atone_btn.pressed.emit()

	# Scripture Pavilion manuals
	var learn_ok: Button = w.find_child("LearnPavilionManual_tv_thanh_van_kiem_quyet", true, false) as Button
	var learn_bad: Button = w.find_child("LearnPavilionManual_tv_thai_huyen_kiem_kinh", true, false) as Button
	assert_true(learn_ok != null and not learn_ok.disabled, "eligible pavilion manual enabled")
	assert_true(learn_bad != null and learn_bad.disabled, "ineligible pavilion manual disabled")
	learn_ok.pressed.emit()

	# Sect Treasury slots
	var buy_0: Button = w.find_child("BuyTreasurySlot_0", true, false) as Button
	var buy_1: Button = w.find_child("BuyTreasurySlot_1", true, false) as Button
	var buy_2: Node = w.find_child("BuyTreasurySlot_2", true, false)
	var claimed_2: Node = w.find_child("TreasuryClaimed_2", true, false)
	assert_true(buy_0 != null and not buy_0.disabled, "treasury slot 0 purchasable")
	assert_true(buy_1 != null and buy_1.disabled, "treasury slot 1 rank-locked")
	assert_true(buy_2 == null and claimed_2 != null, "treasury slot 2 shows claimed pill")
	buy_0.pressed.emit()

	# Rule 28 uncontested succession
	var claim_btn: Button = w.find_child("ClaimSectHeadBtn", true, false) as Button
	assert_true(claim_btn != null and not claim_btn.disabled, "uncontested ClaimSectHeadBtn enabled")
	claim_btn.pressed.emit()

	# Geopolitics & Top 5 SectWorks
	assert_true(w.find_child("SectGeopoliticsPanel", true, false) != null, "Geopolitics panel rendered")
	assert_true(txt.contains("Hộ Sơn Đại Trận") and txt.contains("Lục Trúc Môn"), "Top 5 SectWorks and vassal rendered")

	# Strategic Levers: independent press (free 0 LT/0 CP) vs soothe (priced, disabled), dial, petition
	var press_btn: Button = w.find_child("LeverVassalPress_sect_luc_truc", true, false) as Button
	var soothe_btn: Button = w.find_child("LeverVassalSoothe_sect_luc_truc", true, false) as Button
	assert_true(press_btn != null and not press_btn.disabled, "free press lever independently enabled")
	assert_true(soothe_btn != null and soothe_btn.disabled, "unaffordable soothe lever disabled")
	press_btn.pressed.emit()

	var dial_up: Button = w.find_child("LeverDialUp_aggression", true, false) as Button
	assert_true(dial_up != null and not dial_up.disabled, "dial nudge button enabled")
	dial_up.pressed.emit()

	var pet_btn: Button = w.find_child("LeverPetition_sect_huyet_ma", true, false) as Button
	assert_true(pet_btn != null and not pet_btn.disabled, "Thien Xu petition target button enabled")
	pet_btn.pressed.emit()

	assert_eq(
		actions,
		[
			["atone_sect_expulsion", ["sect_thanh_van"]],
			["learn_sect_cong_phap", ["tv_thanh_van_kiem_quyet"]],
			["buy_sect_treasury_item", [0]],
			["claim_sect_head_succession", []],
			["use_sect_lever_vassal", ["sect_luc_truc", "press"]],
			["use_sect_lever_dial", ["aggression", 1]],
			["use_sect_lever_petition_thien_xu", ["sect_huyet_ma"]],
		],
		"all SectWindow Wave B actions emit exact live session method names and args"
	)

	# Contested Rule 28 succession path
	actions.clear()
	politics_detail["pending_head_succession"] = {
		"mode": "contested",
		"can_claim": false,
		"can_challenge": true,
		"rival_name": "Lý Bạch Hạc",
		"reason": "",
	}
	w.show_view(SectWindow.enrich_from_wave_b(base_view, pavilion_treasury, politics_detail, {}), "", false)
	var chall_btn: Button = w.find_child("ChallengeSectHeadBtn", true, false) as Button
	assert_true(chall_btn != null and not chall_btn.disabled, "contested ChallengeSectHeadBtn enabled")
	chall_btn.pressed.emit()
	assert_eq(actions, [["challenge_for_sect_head", []]], "contested succession emits challenge_for_sect_head")
	_assert_no_builtin_tips(self, w)

	# Smoke-check live GameQuery signatures against a real GameSession
	var s: GameSession = _session(7301)
	var live_pt: Dictionary = GameQuery.sect_pavilion_and_treasury(s)
	var live_pol: Dictionary = GameQuery.sect_politics_detail(s)
	assert_true(live_pt is Dictionary and live_pol is Dictionary, "live GameQuery sect Wave B queries execute cleanly")


# ==============================================================================
# (b) TribulationScreen — no_heal Pre-Flight Warning + Omen + Lv 110 Ascension
# ==============================================================================


func test_tribulation_screen_no_heal_warnings_omens_and_ascension_retirement() -> void:
	var ts: TribulationScreen = auto_free(TribulationScreen.new())
	add_child(ts)
	var s: GameSession = _session(7302)

	# 1. Live TribulationRules.inspect_loadout_warnings + pre-flight no_heal warning in confirm mode
	var live_warn: Dictionary = TribulationRules.inspect_loadout_warnings(s.player, s.db, s.gd)
	assert_true(
		live_warn.has("suppressed_heal_sources") and live_warn.has("omen_checklist"),
		"live inspect_loadout_warnings returns suppressed_heal_sources and omen_checklist"
	)

	var prep_view := {
		"mode": "confirm",
		"can_break": true,
		"needs_tribulation": true,
		"step_id": "kim_dan_to_nguyen_anh",
		"preview": {
			"ok": true,
			"step_id": "kim_dan_to_nguyen_anh",
			"from_realm": "kim_dan",
			"to_realm": "nguyen_anh",
			"wave_count": 3,
			"rest_pulses": 2,
			"loadout_warnings": {
				"has_suppressed_heals": true,
				"no_heal_active": true,
				"suppressed_heal_sources": [
					{"category": "regen", "label": "Trường Sinh Tâm Pháp", "detail": "Passive HP regen suppressed inside waves"},
					{"category": "leech", "label": "Huyết Sát Kiếm", "detail": "Lifesteal suppressed inside waves"},
				],
				"rest_pulses": 2,
			},
			"omen_checklist": {
				"dao_tam_readiness": {"band": "steady", "summary": "Dao Heart 62 — steady"},
				"wave_domains": [{"domain": "lightning", "label": "Lightning"}, {"domain": "soul", "label": "Soul"}],
				"checks": [
					{"id": "dao_tam", "label": "Dao Heart stability", "status": "ok", "detail": "62 (steady)"},
					{"id": "no_heal", "label": "No-Heal crucible rule", "status": "warn", "detail": "2 heal sources suppressed"},
				],
			},
		},
	}
	ts.show_view(prep_view, "", false)
	var ptxt: String = _all_texts(ts)
	assert_true(ts.find_child("NoHealLoadoutWarningPanel", true, false) != null, "NoHealLoadoutWarningPanel rendered")
	assert_true(ts.find_child("SuppressedHealSource_0", true, false) != null, "suppressed source 0 listed")
	assert_true(ts.find_child("SuppressedHealSource_1", true, false) != null, "suppressed source 1 listed")
	assert_true(ts.find_child("HpCarryQiClarificationBox", true, false) != null, "Qi/HP carry clarification shown")
	assert_true(ptxt.contains("Trường Sinh Tâm Pháp") and ptxt.contains("Huyết Sát Kiếm"), "suppressed heal source names visible")
	assert_true(ts.find_child("OmenChecklistPanel", true, false) != null, "OmenChecklistPanel rendered")
	assert_true(ts.find_child("OmenCheck_dao_tam", true, false) != null, "omen checklist item rendered")
	_assert_no_builtin_tips(self, ts)

	# 2. Lv 110 Ascension Ritual (Phi Thang Nghi Thuc) + Peaceful Retirement (An nhien toa hoa)
	var live_asc: Dictionary = GameQuery.ascension_preview(s)
	assert_true(live_asc is Dictionary and live_asc.has("eligible"), "live GameQuery.ascension_preview returns eligible")

	var asc_view := {
		"mode": "ascension",
		"ascension_preview": {
			"ok": true,
			"eligible": true,
			"required_level": 110,
			"current_level": 110,
			"step_id": "hoa_than_to_ascension",
			"step_name": "Cửu Thiên Phi Thăng Kiếp",
			"wave_count": 4,
			"rest_pulses": 3,
			"base_rest_pulses": 2,
			"bonus_rest_pulses": 1,
			"sanctuary_quote": {"eligible": true, "mult": 1.35, "fee_lt": 5000.0, "affordable": true},
			"sanctuary_fee_lt": 5000.0,
			"sanctuary_affordable": true,
			"tribulation_enabled": false,
			"disabled_note": "Tribulation crucible disabled in campaign settings; ritual resolves directly.",
			"loadout_warnings": {
				"has_suppressed_heals": true,
				"no_heal_active": true,
				"suppressed_heal_sources": [
					{"category": "art_heal", "label": "Hồi Xuân Quyết", "detail": "Art heal suppressed"},
				],
			},
			"omen_checklist": {
				"dao_tam_readiness": {"band": "steady", "summary": "Dao Heart steady"},
				"checks": [
					{"id": "asc_sanctuary", "label": "Sanctuary formation", "status": "ok", "detail": "5,000 LT ready"},
				],
			},
		},
	}
	var actions: Array = []
	var asc_signals: Array = []
	var retire_count: Array = [0]
	ts.action_requested.connect(func(act: String, args: Array): actions.append([act, args]))
	ts.ascension_requested.connect(func(prep: Dictionary): asc_signals.append(prep))
	ts.retire_peacefully_requested.connect(func(): retire_count[0] = int(retire_count[0]) + 1)

	ts.show_view(asc_view, "", false)
	var atxt: String = _all_texts(ts)
	assert_true(ts.find_child("AscensionHeroBanner", true, false) != null, "AscensionHeroBanner rendered")
	assert_true(ts.find_child("AscensionSanctuaryCard", true, false) != null, "AscensionSanctuaryCard rendered")
	assert_true(ts.find_child("AscensionDisabledNote", true, false) != null, "tribulation_enabled=false note shown")
	assert_true(atxt.contains("5,000") or atxt.contains("5000"), "sanctuary fee shown")

	var asc_btn: Button = ts.find_child("AttemptAscensionBtn", true, false) as Button
	var ret_btn: Button = ts.find_child("RetirePeacefullyBtn", true, false) as Button
	assert_true(asc_btn != null and not asc_btn.disabled, "AttemptAscensionBtn enabled")
	assert_true(ret_btn != null and not ret_btn.disabled, "RetirePeacefullyBtn enabled")
	asc_btn.pressed.emit()
	# First press on Peaceful Retirement arms confirmation without emitting retire_peacefully!
	ret_btn.pressed.emit()
	assert_eq(actions.size(), 1, "first press on Peaceful Retirement does NOT emit retire_peacefully")
	assert_eq(retire_count[0], 0, "first press does NOT emit retire_peacefully_requested")
	var prompt_lbl: Label = ts.find_child("RetireConfirmPrompt", true, false) as Label
	var cancel_ret_btn: Button = ts.find_child("CancelRetirePeacefullyBtn", true, false) as Button
	assert_true(prompt_lbl != null and prompt_lbl.text.contains("permanently ends this life"), "armed retirement prompt shown")
	assert_true(cancel_ret_btn != null, "armed retirement Cancel button shown")
	# Cancel disarms cleanly
	cancel_ret_btn.pressed.emit()
	assert_true(ts.find_child("RetireConfirmPrompt", true, false) == null, "cancel disarms retirement confirmation")
	# Re-arm and confirm on second press
	var ret_btn_2: Button = ts.find_child("RetirePeacefullyBtn", true, false) as Button
	ret_btn_2.pressed.emit()
	var ret_confirm_btn: Button = ts.find_child("RetirePeacefullyBtn", true, false) as Button
	assert_true(ret_confirm_btn != null, "armed RetirePeacefullyBtn confirmation button present")
	ret_confirm_btn.pressed.emit()

	assert_eq(actions.size(), 2, "both Ascension and Peaceful Retirement actions emitted after 2-step confirm")
	assert_eq(actions[0][0], "attempt_ascension", "AttemptAscensionBtn emits attempt_ascension")
	assert_eq(actions[1][0], "retire_peacefully", "second press emits retire_peacefully")
	assert_eq(asc_signals.size(), 1, "ascension_requested emitted")
	assert_eq(retire_count[0], 1, "retire_peacefully_requested emitted")
	_assert_no_builtin_tips(self, ts)


# ==============================================================================
# (c) SuccessionScreen (Abode Escrow + Heir Estate Picker) & RelationshipsWindow
# ==============================================================================


func test_succession_screen_abode_escrow_and_heir_estate_priority_picker() -> void:
	var ss: SuccessionScreen = auto_free(SuccessionScreen.new())
	add_child(ss)
	var preview_calls: Array = []
	ss.estate_preview_fn = func(heir_id: String, priority_ids: Array, opts: Dictionary) -> Dictionary:
		preview_calls.append({"heir_id": heir_id, "priority_ids": priority_ids.duplicate(), "opts": opts.duplicate(true)})
		var inherit_ab: bool = bool(opts.get("inherit_abode_escrow", true))
		var reattune_ab: bool = bool(opts.get("reattune_abode_escrow", false))
		var selected: Array = ["item_sword"]
		for pid in priority_ids:
			if not (pid in selected) and selected.size() < 3:
				selected.append(pid)
		return {
			"ok": true,
			"heirloom_cap": 3,
			"misc_cap": 8,
			"purse_inherited": 4200,
			"default_heirloom_ids": ["item_sword", "item_robe", "item_ring"],
			"selected_heirloom_ids": selected,
			"displaced_heirloom_ids": ["item_ring"] if "item_manual" in priority_ids else [],
			"promoted_heirloom_ids": ["item_manual"] if "item_manual" in priority_ids else [],
			"eligible_heirloom_pool": [
				{"id": "item_sword", "name": "Thanh Phong Kiếm", "grade": "earth"},
				{"id": "item_robe", "name": "Vân Cẩm Đạo Bào", "grade": "spirit"},
				{"id": "item_ring", "name": "Huyền Ngọc Giới Chỉ", "grade": "spirit"},
				{"id": "item_manual", "name": "Cửu Tiêu Bí Điển", "grade": "heaven"},
			],
			"rejected_priorities": [],
			"ascension_heirloom_ids": ["item_asc_seal"],
			"protected_planted_herbs": [
				{"id": "herb_1", "name": "Thiên Niên Linh Chi", "age_seasons": 40},
			],
			"protected_planted_herb_ids": ["herb_1"],
			"inherit_abode_escrow": inherit_ab,
			"abode_escrow": {
				"available": true,
				"has_abode": true,
				"place_name": "Bích Vân Động Phủ",
				"grade": 4,
				"inherited_grade_free": 3,
				"reattune_fee_lt": 1200,
				"reattune_affordable": true,
				"reattune_seasons": 1,
				"will_reattune": inherit_ab and reattune_ab,
			},
		}

	var v := {
		"outcome": "death",
		"can_continue": true,
		"ended": {
			"name": "Lâm Thanh Hà",
			"realm": "Hóa Thần",
			"age": 480,
			"cause": "lifespan",
			"sect": "Thanh Vân Tông",
			"place": "Thanh Vân Sơn",
		},
		"heirs": [
			{
				"id": "npc_heir_1",
				"name": "Lâm Vân Nhi",
				"relation": "child",
				"realm": "Kim Đan",
				"age": 64,
				"loyalty": 88,
				"eligible": true,
				"affordable": true,
				"cost": 0,
			},
		],
	}
	var actions: Array = []
	ss.action_requested.connect(func(act: String, args: Array): actions.append([act, args]))
	ss.show_view(v, "", false)
	assert_true(ss.select_heir("npc_heir_1"), "selecting eligible heir succeeds")

	assert_true(ss.find_child("CaveAbodeEscrowPanel", true, false) != null, "CaveAbodeEscrowPanel rendered")
	assert_true(ss.find_child("HeirEstatePriorityPanel", true, false) != null, "HeirEstatePriorityPanel rendered")
	assert_true(ss.find_child("ProtectedPlantedHerbsBox", true, false) != null, "protected_planted_herbs box shown separately")
	assert_true(ss.find_child("AscensionHeirloomsNotice", true, false) != null, "escrowed Ascension heirlooms notice shown")

	var txt: String = _all_texts(ss)
	assert_true(txt.contains("Thiên Niên Linh Chi"), "protected planted herb listed")
	assert_true(txt.contains("Bích Vân Động Phủ"), "cave abode escrow name shown")

	# Toggle priority item and switch abode escrow to reattune (1-season fee)
	ss.toggle_priority_item("item_manual")
	ss.set_reattune_abode_escrow(true)
	assert_eq(ss.priority_item_ids(), ["item_manual"], "priority item recorded")
	assert_true(ss.inherit_abode_escrow() and ss.reattune_abode_escrow(), "abode escrow flags set")

	ss.confirm_selection()
	assert_eq(actions.size(), 1, "confirm_selection emits succeed_heir")
	assert_eq(actions[0][0], "succeed_heir", "action is succeed_heir")
	var emitted_args: Array = actions[0][1]
	assert_eq(str(emitted_args[0]), "npc_heir_1", "selected heir id passed")
	var opts: Dictionary = Dictionary(emitted_args[1])
	assert_eq(Array(opts.get("priority_item_ids", [])), ["item_manual"], "priority_item_ids passed to succeed_heir")
	assert_true(bool(opts.get("inherit_abode_escrow", false)), "inherit_abode_escrow passed")
	assert_true(bool(opts.get("reattune_abode_escrow", false)), "reattune_abode_escrow passed")
	_assert_no_builtin_tips(self, ss)


func test_relationships_window_adopt_as_child_button() -> void:
	var rw: RelationshipsWindow = auto_free(RelationshipsWindow.new())
	add_child(rw)
	var base_rel := {
		"cap": 16,
		"held": 2,
		"outside_cap": 0,
		"soft_used": 0,
		"soft_limit": 12,
		"room": 12,
		"next_evict": {},
		"ties": [
			{
				"partner_id": "npc_disc_ok",
				"partner": "Tô Mộc",
				"realm": "Trúc Cơ",
				"place": "Thanh Vân Sơn",
				"attitude": 82,
				"band_word": "devoted",
				"alive": true,
				"group": "pinned",
				"strength": 0,
				"kinds": [{"kind": "disciple", "strength": -1, "band": "", "direction": "", "inherited": false, "cause": ""}],
				"favour": "",
			},
			{
				"partner_id": "npc_disc_no",
				"partner": "Hàn Phong",
				"realm": "Luyện Khí",
				"place": "Thanh Vân Sơn",
				"attitude": 30,
				"band_word": "warm",
				"alive": true,
				"group": "pinned",
				"strength": 0,
				"kinds": [{"kind": "disciple", "strength": -1, "band": "", "direction": "", "inherited": false, "cause": ""}],
				"favour": "",
			},
		],
		"met": [],
	}
	var candidates := [
		{"id": "npc_disc_ok", "name": "Tô Mộc", "reason": "eligible"},
	]
	var actions: Array = []
	rw.action_requested.connect(func(act: String, args: Array): actions.append([act, args]))
	rw.show_view(RelationshipsWindow.enrich_with_adoptable_candidates(base_rel, candidates), "", false)

	var adopt_ok: Button = rw.find_child("AdoptChild_npc_disc_ok", true, false) as Button
	var adopt_no: Node = rw.find_child("AdoptChild_npc_disc_no", true, false)
	assert_true(adopt_ok != null and not adopt_ok.disabled, "Adopt as Child button rendered for eligible NPC")
	assert_true(adopt_no == null, "Adopt as Child button omitted for ineligible NPC")
	adopt_ok.pressed.emit()
	assert_eq(actions, [["adopt_disciple_as_child", ["npc_disc_ok"]]], "clicking Adopt emits adopt_disciple_as_child")
	_assert_no_builtin_tips(self, rw)

	# Smoke-check live GameSession.adoptable_child_candidates()
	var s: GameSession = _session(7303)
	assert_true(s.adoptable_child_candidates() is Array, "live adoptable_child_candidates returns Array")


# ==============================================================================
# (d) EconomyWindow, MarketWindow & AuctionHouse — Arbitrage, Auctions, Wonders
# ==============================================================================


func test_economy_market_and_auction_house_wave_b_views() -> void:
	var s: GameSession = _session(7304)
	# Verify live GameQuery signatures return expected types
	assert_true(GameQuery.net_arbitrage_view(s) is Dictionary, "live net_arbitrage_view works")
	assert_true(GameQuery.continental_auctions_view(s) is Dictionary, "live continental_auctions_view works")
	assert_true(GameQuery.great_wonders_ledger(s) is Dictionary, "live great_wonders_ledger works")
	assert_true(GameQuery.active_evergreen_cycles(s) is Array, "live active_evergreen_cycles works")

	var net_arb := {
		"ok": true,
		"profitable_count": 1,
		"hypothetical_count": 1,
		"routes": [
			{
				"good_id": "ngung_khi_thao",
				"good_name": "Ngưng Khí Thảo",
				"buy_place_id": "pl_a",
				"buy_place_name": "Tùng Hạ Thị",
				"sell_place_id": "pl_b",
				"sell_place_name": "Thanh Vân Thành",
				"qty": 10,
				"buy_price": 40,
				"sell_price": 68,
				"net_profit": 240,
				"profit_per_season": 120.0,
				"travel_seasons": 2.0,
				"executable": true,
				"wallet_blocked": false,
				"cargo_blocked": false,
			},
		],
		"hypothetical_routes": [
			{
				"good_id": "huyen_thiet",
				"good_name": "Huyền Thiết",
				"buy_place_id": "pl_a",
				"buy_place_name": "Tùng Hạ Thị",
				"sell_place_id": "pl_c",
				"sell_place_name": "Bắc Minh Đảo",
				"qty": 5,
				"buy_price": 500,
				"sell_price": 760,
				"net_profit": 950,
				"travel_seasons": 4.0,
				"executable": false,
				"wallet_blocked": true,
				"cargo_blocked": true,
			},
		],
	}
	var cont_auctions := {
		"ok": true,
		"season": 24,
		"total": 2,
		"open_count": 1,
		"announced_count": 1,
		"auctions": [
			{
				"id": "auc_east_1",
				"place_id": "pl_b",
				"place_name": "Thanh Vân Thành",
				"venue": "Vạn Bảo Lâu",
				"region_name": "Đông Châu",
				"status": "announced",
				"seasons_until_open": 3,
				"arrival_seasons": 1.5,
				"travel_reachable": true,
				"can_arrive_in_time": true,
				"is_here": false,
				"watched": false,
				"lot_count": 6,
				"featured_lot_names": ["Thiên Lôi Kiếm Phôi"],
				"can_attend": false,
			},
			{
				"id": "auc_far_2",
				"place_id": "pl_c",
				"place_name": "Bắc Minh Đảo",
				"venue": "Hải Thần Các",
				"region_name": "Bắc Hải",
				"status": "open",
				"seasons_until_open": 0,
				"arrival_seasons": 5.0,
				"travel_reachable": true,
				"can_arrive_in_time": false,
				"is_here": false,
				"watched": true,
				"lot_count": 4,
				"featured_lot_names": ["Băng Tâm Ngọc"],
				"can_attend": false,
			},
		],
	}
	var wonders_ledger := {
		"ok": true,
		"total": 1,
		"completed_count": 1,
		"active_work_count": 0,
		"patron_count": 1,
		"wonders": [
			{
				"place_id": "pl_tv",
				"place_name": "Thanh Vân Sơn",
				"name": "Cửu Tiêu Kiếm Tháp",
				"stage": 3,
				"max_stages": 3,
				"progress_pct": 100.0,
				"is_patron": true,
				"holder_name": "Thanh Vân Tông",
				"perk_active": true,
				"perk_name": "+15% Sword Qi resonance",
				"travel_seasons": 1.5,
			},
		],
	}
	var evergreen_cycles := [
		{
			"id": "cyc_tour_1",
			"kind": "sect_tournament",
			"name": "Đông Châu Đại Bỉ",
			"status": "announced",
			"player_challenged": false,
			"host_sect_name": "Thanh Vân Tông",
			"place_id": "pl_tv",
			"place_name": "Thanh Vân Sơn",
			"incumbent_name": "Tống Kiếm Thanh",
			"seasons_left": 2,
			"travel_seasons": 1.0,
			"can_enter": true,
		},
	]

	# 1. EconomyWindow — Arbitrage, Auctions, Wonders & Cycles tabs
	var ew: EconomyWindow = auto_free(EconomyWindow.new())
	add_child(ew)
	var econ_v: Dictionary = EconomyWindow.enrich_from_wave_b(
		EconomyWindow.sample_view(), net_arb, cont_auctions, wonders_ledger, evergreen_cycles
	)
	var ew_actions: Array = []
	ew.action_requested.connect(func(act: String, args: Array): ew_actions.append([act, args]))

	ew.show_view(econ_v, "arbitrage", false)
	assert_true(ew.find_child("ExecutableArbitrageSection", true, false) != null, "ExecutableArbitrageSection rendered")
	assert_true(ew.find_child("HypotheticalRoutesSection", true, false) != null, "HypotheticalRoutesSection separated")
	assert_true(ew.find_child("WalletBlockedBadge_0", true, false) != null, "wallet_blocked badge rendered")
	assert_true(ew.find_child("CargoBlockedBadge_0", true, false) != null, "cargo_blocked badge rendered")
	_assert_no_builtin_tips(self, ew)

	ew.show_view(econ_v, "auctions", false)
	assert_true(ew.find_child("ContinentalAuctionsSection", true, false) != null, "ContinentalAuctionsSection rendered")
	assert_true(ew.find_child("AuctionEtaPill_auc_east_1", true, false) != null, "arrival ETA pill rendered")
	var watch_btn: Button = ew.find_child("WatchAuction_auc_east_1", true, false) as Button
	assert_true(watch_btn != null, "WatchAuction toggle rendered")
	watch_btn.pressed.emit()
	assert_eq(ew_actions, [["watch_auction", ["auc_east_1", true]]], "WatchAuction emits watch_auction(id, true)")
	_assert_no_builtin_tips(self, ew)

	ew_actions.clear()
	ew.show_view(econ_v, "wonders", false)
	assert_true(ew.find_child("EvergreenCyclesSection", true, false) != null, "EvergreenCyclesSection rendered")
	assert_true(ew.find_child("GreatWondersSection", true, false) != null, "GreatWondersSection rendered")
	assert_true(ew.find_child("WonderRow_pl_tv", true, false) != null, "Great Wonder row rendered")
	assert_true(ew.find_child("WonderPatronBadge_pl_tv", true, false) != null, "Great Wonder patron badge rendered")
	var w_travel_btn: Button = ew.find_child("TravelWonder_pl_tv", true, false) as Button
	assert_true(w_travel_btn != null and not w_travel_btn.disabled, "WonderRow quick Travel button rendered")
	w_travel_btn.pressed.emit()
	assert_eq(ew_actions, [["travel_place", ["pl_tv"]]], "TravelWonder emits travel_place")
	# When travel_seasons > 0.0 (not yet at venue), Enter Tournament must be disabled with travel-first tooltip
	var enter_btn_far: Button = ew.find_child("EnterEvergreenTournamentBtn", true, false) as Button
	assert_true(enter_btn_far != null and enter_btn_far.disabled, "EnterEvergreenTournamentBtn disabled when travel_seasons > 0")
	assert_true(enter_btn_far.has_meta(&"tip"), "disabled EnterEvergreenTournamentBtn has ADR-0005 tooltip")
	# When at venue (travel_seasons == 0.0), Enter Tournament is enabled and emits enter_evergreen_tournament
	ew_actions.clear()
	var at_venue_cycles: Array = evergreen_cycles.duplicate(true)
	at_venue_cycles[0]["travel_seasons"] = 0.0
	var econ_v_here: Dictionary = EconomyWindow.enrich_from_wave_b(
		EconomyWindow.sample_view(), net_arb, cont_auctions, wonders_ledger, at_venue_cycles
	)
	ew.show_view(econ_v_here, "wonders", false)
	var enter_btn: Button = ew.find_child("EnterEvergreenTournamentBtn", true, false) as Button
	assert_true(enter_btn != null and not enter_btn.disabled, "EnterEvergreenTournamentBtn enabled at venue")
	enter_btn.pressed.emit()
	assert_eq(ew_actions, [["enter_evergreen_tournament", []]], "Enter Tournament emits enter_evergreen_tournament")
	_assert_no_builtin_tips(self, ew)

	# 2. MarketWindow — Arbitrage strip + Continental Auctions Watch toggle
	var mw: MarketWindow = auto_free(MarketWindow.new())
	add_child(mw)
	var mkt_base := {
		"has_market": true,
		"place_id": "pl_a",
		"place_name": "Tùng Hạ Thị",
		"purse": 1200,
		"cargo_used": 2,
		"cargo_cap": 20,
		"buy": [],
		"sell": [],
		"auctions": [],
	}
	var mw_actions: Array = []
	var mw_opens: Array = []
	mw.action_requested.connect(func(act: String, args: Array): mw_actions.append([act, args]))
	mw.open_requested.connect(func(k: String, sec: String, tid: String): mw_opens.append([k, sec, tid]))
	var mkt_enriched: Dictionary = MarketWindow.enrich_from_wave_b(mkt_base, cont_auctions, net_arb)
	mw.show_view(mkt_enriched, "", false)
	assert_true(mw.find_child("MarketArbitrageStrip", true, false) != null, "MarketArbitrageStrip rendered on buy tab")
	var arb_jump: Button = mw.find_child("OpenArbitrageLedgerBtn", true, false) as Button
	assert_true(arb_jump != null, "OpenArbitrageLedgerBtn rendered")
	arb_jump.pressed.emit()
	assert_eq(mw_opens, [["economy", "arbitrage", ""]], "Arbitrage strip deep-links to EconomyWindow arbitrage tab")

	mw.show_view(mkt_enriched, "auctions", false)
	assert_true(mw.find_child("MarketContinentalAuctionsSection", true, false) != null, "MarketContinentalAuctionsSection rendered")
	var m_watch: Button = mw.find_child("MarketWatchAuction_auc_far_2", true, false) as Button
	assert_true(m_watch != null, "MarketWatchAuction toggle rendered")
	m_watch.pressed.emit()
	assert_eq(mw_actions, [["watch_auction", ["auc_far_2", false]]], "watched auction toggle emits watch_auction(id, false)")
	_assert_no_builtin_tips(self, mw)

	# 3. AuctionHouse — Watch toggle on active auction & continental calendar
	var ah: AuctionHouse = auto_free(AuctionHouse.new())
	add_child(ah)
	var ah_actions: Array = []
	ah.action_requested.connect(func(act: String, args: Array): ah_actions.append([act, args]))
	ah.show_view(
		{
			"id": "auc_east_1",
			"place_name": "Thanh Vân Thành",
			"venue": "Vạn Bảo Lâu",
			"watched": false,
			"purse": 3000,
			"can_arrive_in_time": true,
			"arrival_seasons": 1.5,
			"done": true,
			"lots": [],
			"won": [],
			"continental_auctions": cont_auctions,
		},
		"",
		false
	)
	var ah_watch: Button = ah.find_child("AuctionWatchToggle", true, false) as Button
	assert_true(ah_watch != null, "AuctionWatchToggle rendered in AuctionHouse header")
	ah_watch.pressed.emit()
	assert_true(ah.find_child("AuctionHouseContinentalCalendar", true, false) != null, "Continental calendar rendered in AuctionHouse")
	var cal_watch: Button = ah.find_child("AuctionCalWatch_auc_far_2", true, false) as Button
	assert_true(cal_watch != null, "AuctionCalWatch toggle rendered")
	cal_watch.pressed.emit()
	assert_eq(
		ah_actions,
		[["watch_auction", ["auc_east_1", true]], ["watch_auction", ["auc_far_2", false]]],
		"AuctionHouse watch toggles emit watch_auction"
	)
	_assert_no_builtin_tips(self, ah)


# ==============================================================================
# (e) QuestsWindow — Travel-Aware Deadline Slack & Regional Major Rumor Leads
# ==============================================================================


func test_quests_window_travel_slack_unreachable_and_regional_rumor_leads() -> void:
	var qw: GameWindow = auto_free(_QuestsWindow.new())
	add_child(qw)
	var s: GameSession = _session(7305)
	assert_true(GameQuery.board_rumor_leads(s) is Array, "live GameQuery.board_rumor_leads returns Array")

	var q_view := {
		"active_cap": 3,
		"gain_total_w": 12.0,
		"gain_cap_w": 48.0,
		"can_gain_boon": true,
		"active": [
			{
				"id": "q_ok_slack",
				"name": "Áp Tiêu Đông Châu",
				"tier": "ordinary",
				"state": "active",
				"stage": 1,
				"stage_count": 2,
				"offerer_name": "Sở Ngọc Hồ",
				"seasons_left": 8,
				"remaining_s_i": 2,
				"tight_deadline_warn": false,
				"travel_seasons": 1.5,
				"travel_seasons_ceil": 2,
				"total_seasons": 4,
				"slack_seasons": 4,
				"can_meet_deadline": true,
				"has_inaccessible": false,
				"inaccessible_stops": [],
				"budget": {"B": 240},
				"paid_total": 40,
				"current_stage": {"kind": "mission", "title": "Hộ tống", "place_id": "p1", "place_name": "Tùng Hạ Thị", "description": "Áp tiêu."},
				"later_stages": [],
			},
			{
				"id": "q_blocked",
				"name": "Thám Bí Cảnh Đóng",
				"tier": "major",
				"state": "active",
				"stage": 1,
				"stage_count": 2,
				"offerer_name": "Lục Vô Tâm",
				"seasons_left": 3,
				"remaining_s_i": 2,
				"tight_deadline_warn": false,
				"travel_seasons": 4.0,
				"travel_seasons_ceil": 4,
				"total_seasons": 6,
				"slack_seasons": -3,
				"can_meet_deadline": false,
				"has_inaccessible": true,
				"inaccessible_stops": [{"place_id": "p_secret", "place_name": "Cửu U Bí Cảnh", "reason": "place_closed"}],
				"budget": {"B": 520},
				"paid_total": 0,
				"current_stage": {"kind": "event", "title": "Tiến nhập", "place_id": "p_secret", "place_name": "Cửu U Bí Cảnh", "description": "Bí cảnh."},
				"later_stages": [],
			},
		],
		"offers": [
			{
				"id": "q_short_offer",
				"name": "Giao Tín Khẩn Cấp",
				"tier": "errand",
				"offer_kind": "person",
				"offerer_name": "Trần Hạc Niên",
				"place_name": "Thanh Vân Thành",
				"deadline": 3,
				"travel_seasons": 3.0,
				"travel_seasons_ceil": 3,
				"total_seasons": 5,
				"slack_seasons": -2,
				"can_meet_deadline": false,
				"has_inaccessible": false,
				"budget": {"B": 150, "S_plan": 2, "stage_pays": [50, 100], "final_pay": 100, "cash_max": 30, "deliver_max": 75},
				"stage_1": {"kind": "deliver", "title": "Giao mật thư", "place_name": "Bắc Minh Đảo", "window": 2, "description": "Đưa thư."},
				"later_stages": [],
				"outcomes": [],
			},
		],
		"board": [],
		"stories": [],
		"completed": [],
	}
	var rumor_leads := [
		{
			"id": "lead_tv_1",
			"tier": "major",
			"kind": "major_rumor_lead",
			"board_place_id": "pl_a",
			"board_place_name": "Tùng Hạ Thị",
			"region_id": "reg_east",
			"contact_npc_id": "npc_elder_ly",
			"contact_npc_name": "Lý Trưởng Lão",
			"contact_place_id": "pl_tv",
			"contact_place_name": "Thanh Vân Sơn",
			"template_id": "tpl_ancient_sword",
			"template_name": "Truy Tìm Cổ Kiếm Trận",
			"posted_season": 20,
			"expires_season": 32,
		},
	]
	var enriched: Dictionary = _QuestsWindow.enrich_with_rumor_leads(q_view, rumor_leads)
	var actions: Array = []
	var opens: Array = []
	qw.action_requested.connect(func(act: String, args: Array): actions.append([act, args]))
	qw.open_requested.connect(func(k: String, tid: String, sec: String): opens.append([k, tid, sec]))

	# 1. Journal tab: positive slack pill + unreachable pill/warning banner + rumor hint
	qw.show_view(enriched, "journal", false)
	assert_true(qw.find_child("QuestSlackPill_q_ok_slack", true, false) != null, "positive slack pill rendered")
	assert_true(qw.find_child("QuestSlackPill_q_blocked", true, false) != null, "unreachable slack pill rendered")
	assert_true(qw.find_child("QuestUnreachableWarn_q_blocked", true, false) != null, "unreachable stop banner rendered")
	assert_true(_all_texts(qw).contains("Cửu U Bí Cảnh"), "unreachable stop name displayed")
	assert_true(qw.find_child("JournalRumorLeadsHint", true, false) != null, "Journal rumor hint shown")
	_assert_no_builtin_tips(self, qw)

	# 2. Offers tab: travel-inclusive short-deadline pill & warning banner
	qw.show_view(enriched, "offers", false)
	assert_true(qw.find_child("QuestSlackPill_q_short_offer", true, false) != null, "offer slack pill rendered")
	assert_true(qw.find_child("QuestUnreachableWarn_q_short_offer", true, false) != null, "offer travel-short banner rendered")
	_assert_no_builtin_tips(self, qw)

	# 3. Board tab (with EMPTY local board): Regional Major Rumor Leads panel still renders & wires actions!
	qw.show_view(enriched, "board", false)
	assert_true(qw.find_child("EmptyBoard", true, false) != null, "empty local board message shown")
	assert_true(qw.find_child("RegionalRumorLeadsPanel", true, false) != null, "RegionalRumorLeadsPanel rendered even when local board empty")
	assert_true(qw.find_child("RumorLeadCard_lead_tv_1", true, false) != null, "rumor lead card rendered")
	var btxt: String = _all_texts(qw)
	assert_true(btxt.contains("Truy Tìm Cổ Kiếm Trận") and btxt.contains("Lý Trưởng Lão"), "rumor title and contact shown")

	var contact_btn: Button = qw.find_child("RumorContact_lead_tv_1", true, false) as Button
	var travel_btn: Button = qw.find_child("RumorTravel_lead_tv_1", true, false) as Button
	assert_true(contact_btn != null and travel_btn != null, "rumor contact and travel buttons rendered")
	contact_btn.pressed.emit()
	travel_btn.pressed.emit()
	assert_eq(opens, [["person", "npc_elder_ly", ""]], "RumorContact opens person sheet")
	assert_eq(actions, [["travel_place", ["pl_tv"]]], "RumorTravel emits travel_place")
	_assert_no_builtin_tips(self, qw)


# ==============================================================================
# (f) QA Hygiene — Zero Raw Unicode Emojis across all 8 Owned Domain Windows
# ==============================================================================


func test_no_raw_unicode_emojis_in_wave_c3b_windows() -> void:
	var rx := RegEx.new()
	rx.compile("[\\x{1F300}-\\x{1FAFF}\\x{26A0}\\x{2705}\\x{274C}\\x{2B50}\\x{23F3}]")
	var files: Array[String] = [
		"res://src/ui/windows/sect_window.gd",
		"res://src/ui/windows/tribulation_screen.gd",
		"res://src/ui/windows/succession_screen.gd",
		"res://src/ui/windows/economy_window.gd",
		"res://src/ui/windows/market_window.gd",
		"res://src/ui/windows/auction_house.gd",
		"res://src/ui/windows/quests_window.gd",
		"res://src/ui/windows/relationships_window.gd",
	]
	for p in files:
		var f: FileAccess = FileAccess.open(p, FileAccess.READ)
		assert_true(f != null, "readable: %s" % p)
		var content: String = f.get_as_text()
		var m: RegExMatch = rx.search(content)
		assert_true(m == null, "Forbidden raw Unicode emoji found in %s: %s" % [p, m.get_string() if m != null else ""])


# ==============================================================================
# (g) Wave C.5 Lane 4 — P1/P2 Polish & Regression Verification
# ==============================================================================


func test_wave_c5_tribulation_embedded_retire_tooltip_vi_preflight_and_ascension_realms() -> void:
	var ts: TribulationScreen = auto_free(TribulationScreen.new())
	add_child(ts)
	var l10n_cfg: Dictionary = _small_gd().file("l10n_config")
	var loc_vi := Loc.new(l10n_cfg, TranslationDomain.new(), "res://assets/l10n/ui", "", _small_gd())
	loc_vi.set_locale("vi")
	ts.loc = loc_vi

	# 1. _infer_step_realms maps hoa_than_to_ascension to Vector2i(4, 4)
	var realms: Vector2i = TribulationScreen._infer_step_realms(
		{"step_id": "hoa_than_to_ascension", "from_realm": "hoa_than", "to_realm": "ascension"}, {}
	)
	assert_eq(realms, Vector2i(4, 4), "hoa_than_to_ascension infers Vector2i(4, 4)")

	# 2. VI Pre-Flight localization with real TribulationRules keys (health_regen, life_leech, pill_heal, healing_bonus)
	var vi_view := {
		"mode": "confirm",
		"can_break": true,
		"needs_tribulation": true,
		"step_id": "nguyen_anh_to_hoa_than",
		"preview": {
			"ok": true,
			"step_id": "nguyen_anh_to_hoa_than",
			"from_realm": "nguyen_anh",
			"to_realm": "hoa_than",
			"wave_count": 3,
			"rest_pulses": 8,
			"loadout_warnings": {
				"has_suppressed_heals": true,
				"no_heal_active": true,
				"rest_pulses": 8,
				"suppressed_heal_sources": [
					{"category": "health_regen", "label": "Trường Sinh Quyết", "detail": "Health regeneration passive is suppressed by no_heal."},
					{"category": "life_leech", "label": "Huyết Sát Kiếm", "detail": "Life leech passive is suppressed by no_heal."},
					{"category": "pill_heal", "label": "Hồi Xuân Đan", "detail": "Armed Combat Belt healing pill is suppressed by no_heal."},
					{"category": "healing_bonus", "label": "Từ Bi Ấn", "detail": "Healing bonus passive provides no benefit under no_heal."},
				],
				"hp_carry_note": {"in_wave_heal_suppressed": true, "text": "RAW ENGLISH HP CARRY PROSE"},
				"qi_recovery_note": {"rest_pulses": 8, "base_rest_pulses": 6, "bonus_rest_pulses": 2, "text": "RAW ENGLISH QI PROSE"},
			},
			"omen_checklist": {
				"wave_count": 3,
				"dao_tam_readiness": {
					"band": "steady",
					"dao_tam": 78.0,
					"tam_ma": 10.0,
					"dao_tam_target": 70.0,
					"dao_tam_danger": 45.0,
					"tam_ma_warn": 25.0,
					"summary": "RAW ENGLISH DAO TAM SUMMARY",
				},
				"wave_domains": [
					{"wave": 1, "domain": "body", "label": "Body / Physical Crucible"},
					{"wave": 2, "domain": "qi", "label": "Qi / Elemental Tempest"},
					{"wave": 3, "domain": "soul", "label": "Soul / Heart-Demon Trial"},
				],
				"checks": [
					{"id": "no_heal_loadout", "status": "warn", "label": "RAW EN LABEL", "detail": "RAW EN DETAIL"},
					{"id": "hp_carry_and_qi_rest", "status": "info", "label": "RAW EN HPQI", "detail": "RAW EN HPQI DETAIL"},
					{"id": "dao_tam_vs_tam_ma", "status": "ok", "label": "RAW EN DT", "detail": "RAW EN DT DETAIL"},
					{"id": "escape_art", "status": "ok", "label": "RAW EN ESC", "detail": "RAW EN ESC DETAIL"},
					{"id": "wave_domains", "status": "info", "label": "RAW EN DOM", "detail": "RAW EN DOM DETAIL"},
				],
			},
		},
		"ascension_preview": {
			"eligible": true,
			"required_level": 115,
			"current_level": 115,
			"wave_count": 4,
			"tribulation_enabled": true,
		},
	}
	var actions: Array = []
	ts.action_requested.connect(func(act: String, args: Array): actions.append([act, args]))
	ts.show_view(vi_view, "", false)
	var vtxt: String = _all_texts(ts)
	assert_true(vtxt.contains("Hồi huyết tự nhiên"), "VI category health_regen localized")
	assert_true(vtxt.contains("Hút máu"), "VI category life_leech localized")
	assert_true(vtxt.contains("Đan dược hồi huyết"), "VI category pill_heal localized")
	assert_true(vtxt.contains("Tăng hiệu quả hồi huyết"), "VI category healing_bonus localized")
	assert_true(vtxt.contains("Đạo tâm: Vững vàng"), "VI dao_tam_readiness band localized")
	assert_true(vtxt.contains("Nhục Thân / Vật Lý") and vtxt.contains("Thần Hồn / Tâm Ma"), "VI wave_domains localized")
	assert_true(vtxt.contains("Cấm hồi huyết trong đợt kiếp"), "VI omen check localized")
	assert_false(vtxt.contains("RAW ENGLISH") or vtxt.contains("RAW EN "), "VI pre-flight never renders raw English prose")

	# 3. Embedded Peaceful Retirement button has ADR-0005 tooltip with data-driven {req}=115 AND 2-step confirm
	var emb_ret: Button = ts.find_child("RetirePeacefullyBtn", true, false) as Button
	assert_true(emb_ret != null, "embedded RetirePeacefullyBtn rendered")
	assert_true(emb_ret.has_meta(&"tip"), "embedded RetirePeacefullyBtn has ADR-0005 tooltip")
	var ret_tip: Dictionary = Dictionary(emb_ret.get_meta(&"tip", {}))
	assert_true(str(ret_tip.get("summary", "")).contains("115"), "retirement tooltip uses data-driven required_level 115")
	emb_ret.pressed.emit()
	assert_eq(actions.size(), 0, "embedded RetirePeacefullyBtn first press arms without emitting")
	assert_true(ts.find_child("RetireConfirmPrompt", true, false) != null, "embedded confirm prompt shown")
	var emb_ret_confirm: Button = ts.find_child("RetirePeacefullyBtn", true, false) as Button
	emb_ret_confirm.pressed.emit()
	assert_eq(actions, [["retire_peacefully", []]], "embedded second press emits retire_peacefully")

	# 4. Ascension survival ContinueAfterTribulation tooltip directs to Ascension chronicle & succession
	ts.show_view(
		{
			"mode": "result",
			"step_id": "hoa_than_to_ascension",
			"is_ascension": true,
			"survived": true,
			"wave_count": 4,
			"waves_cleared": 4,
			"waves": [],
		},
		"",
		false
	)
	var cont_btn: Button = ts.find_child("ContinueAfterTribulation", true, false) as Button
	assert_true(cont_btn != null and cont_btn.has_meta(&"tip"), "ContinueAfterTribulation has tooltip")
	assert_true(str(cont_btn.get_meta(&"tip", "")).contains("Phi Thăng"), "Ascension survival Continue tooltip mentions Ascension")
	_assert_no_builtin_tips(self, ts)


func test_wave_c5_succession_unaffordable_reattune_plot_l10n_and_fresh_karma() -> void:
	var ss: SuccessionScreen = auto_free(SuccessionScreen.new())
	add_child(ss)
	var l10n_cfg: Dictionary = _small_gd().file("l10n_config")
	var loc_vi := Loc.new(l10n_cfg, TranslationDomain.new(), "res://assets/l10n/ui", "", _small_gd())
	loc_vi.set_locale("vi")
	ss.loc = loc_vi
	ss.estate_preview_fn = func(_heir_id: String, _priority_ids: Array, _opts: Dictionary) -> Dictionary:
		return {
			"ok": true,
			"heirloom_cap": 3,
			"misc_cap": 5,
			"purse_inherited": 500,
			"selected_heirloom_ids": [],
			"eligible_heirloom_pool": [],
			"protected_planted_herbs": [
				{"id": "herb_p1", "name": "Huyết Linh Thảo", "plot": 0},
			],
			"abode_escrow": {
				"available": true,
				"place_name": "Thanh Vân Động",
				"grade": 4,
				"reattune_fee_lt": 2400,
				"reattune_affordable": false,
			},
		}
	var v := {
		"karma": 6,
		"karma_earned": 4,
		"fresh_karma_breakdown": {
			"great_project_patronage": 2,
			"major_quest_clear": 1,
		},
		"heirs": [
			{
				"id": "npc_h2",
				"name": "Lâm Tĩnh",
				"relation": "child",
				"realm": "Trúc Cơ",
				"age": 28,
				"affordable": true,
				"cost": 0,
			}
		],
	}
	ss.show_view(v, "", false)
	assert_true(ss.select_heir("npc_h2"), "select heir succeeds")
	var reattune_btn: Button = ss.find_child("AbodeEscrowModeReattune", true, false) as Button
	assert_true(reattune_btn != null and reattune_btn.disabled, "unaffordable reattune button is disabled")
	assert_true(reattune_btn.has_meta(&"tip"), "disabled reattune button has localized ADR-0005 tooltip")
	var txt: String = _all_texts(ss)
	assert_true(txt.contains("Ô đất 1"), "planted herb plot index localized in VI")
	assert_false(txt.contains("(Plot "), "no raw English '(Plot ' in VI")
	assert_false(txt.contains(" LT"), "no raw ' LT' token in SuccessionScreen")
	assert_true(ss.find_child("FreshKarmaBreakdownRow", true, false) != null, "FreshKarmaBreakdownRow rendered")
	assert_true(txt.contains("Bảo trợ Kỳ Quan") and txt.contains("Hoàn thành Đại Ủy Thác"), "fresh_karma_breakdown surfaced")
	_assert_no_builtin_tips(self, ss)


func test_wave_c5_market_and_auction_house_unreachable_eta() -> void:
	var unreachable_cont := {
		"ok": true,
		"open_count": 0,
		"announced_count": 1,
		"auctions": [
			{
				"id": "auc_unreach",
				"place_id": "pl_closed",
				"place_name": "Hư Không Đảo",
				"venue": "Vô Giới Các",
				"status": "announced",
				"seasons_until_open": 2,
				"arrival_seasons": -1,
				"travel_reachable": false,
				"can_arrive_in_time": false,
				"is_here": false,
				"watched": false,
				"lot_count": 3,
			},
		],
	}
	var mw: MarketWindow = auto_free(MarketWindow.new())
	add_child(mw)
	mw.show_view(
		MarketWindow.enrich_from_wave_b(
			{"has_market": true, "place_id": "pl_a", "place_name": "Tùng Hạ Thị", "purse": 500, "buy": [], "sell": [], "auctions": []},
			unreachable_cont,
			{}
		),
		"auctions",
		false
	)
	var mtxt: String = _all_texts(mw)
	assert_true(mtxt.contains("Unreachable"), "MarketWindow renders Unreachable for arrival_seasons = -1")
	assert_false(mtxt.contains("-1s") or mtxt.contains("Arrival: -1"), "MarketWindow never renders '-1' arrival")

	var ah: AuctionHouse = auto_free(AuctionHouse.new())
	add_child(ah)
	ah.show_view(
		{"id": "auc_1", "venue": "Vạn Bảo Lâu", "purse": 500, "done": true, "lots": [], "won": [], "continental_auctions": unreachable_cont},
		"",
		false
	)
	var atxt: String = _all_texts(ah)
	assert_true(atxt.contains("Unreachable"), "AuctionHouse renders Unreachable for arrival_seasons = -1")
	assert_false(atxt.contains("-1s") or atxt.contains("Arrival: -1"), "AuctionHouse never renders '-1' arrival")
	_assert_no_builtin_tips(self, mw)
	_assert_no_builtin_tips(self, ah)


func test_wave_c5_sect_window_single_commit_r3_rule28_gating_and_vassal_l10n() -> void:
	var w: SectWindow = auto_free(SectWindow.new())
	add_child(w)
	var l10n_cfg: Dictionary = _small_gd().file("l10n_config")
	var loc_vi := Loc.new(l10n_cfg, TranslationDomain.new(), "res://assets/l10n/ui", "", _small_gd())
	loc_vi.set_locale("vi")
	w.loc = loc_vi
	var base_v := {
		"mode": "member",
		"in_sect": true,
		"sect": {
			"id": "sect_tv",
			"name": "Thanh Vân Tông",
			"kind": "great",
			"status": "active",
			"seat": {"id": "pl_tv", "name": "Thanh Vân Sơn"},
			"head": {"id": "npc_h", "name": "Trần Vân"},
			"members": 50,
			"treasury": 5000,
			"levels": {},
		},
		"you": {"rank": "truong_lao", "rank_name": "Trưởng lão", "contribution": 500, "standing": 50.0, "hostile": false},
		"ladder": [{"rank": "truong_lao", "name": "Trưởng lão", "current": true}],
		"next": {"rank": "tong_chu", "rank_name": "Tông Chủ", "reachable": false, "top": false, "missing": ["need trial"], "gate": []},
		"leave_preview": {"standing_now": 50.0, "desert_standing": -30.0, "desert_hostile": true},
	}
	var pt := {
		"is_member": true,
		"at_sect_location": true,
		"hostile_or_expelled": false,
		"contribution": 500,
		"player_stones": 1200,
		"yearly_stipend_lt": 300,
		"yearly_stipend_cp": 60,
		"stipend_rank_mult": 2.0,
		"pavilion_manuals": [
			{"tech_id": "m1", "name": "Kiếm Pháp", "contribution_cost": 100, "rank_ok": true, "can_acquire": true},
		],
		"treasury_stock": [
			{"slot_idx": 0, "name": "Linh Đan", "contribution_cost": 50, "stone_cost": 100, "rank_ok": true, "can_purchase": true},
		],
	}
	var pol := {
		"is_member": true,
		"is_elder_or_head": true,
		"vassals": [
			{"key": "v1", "name": "Lục Trúc Môn", "loyalty": 75.0, "loyalty_state": "loyal"},
			{"key": "v2", "name": "Hắc Phong Trại", "loyalty": 20.0, "loyalty_state": "defiant"},
		],
		"pending_head_succession": {
			"mode": "uncontested",
			"can_claim": false,
			"reason": "insufficient_contribution",
		},
		"levers": {},
	}
	var enf := {"status": "expelled", "can_atone": true, "atone_cost_lt": 500}
	w.show_view(SectWindow.enrich_from_wave_b(base_v, pt, pol, enf), "", false)

	var commit_btns: Array = []
	for b in w.find_children("*", "Button", true, false):
		var btn := b as Button
		if btn.theme_type_variation == &"CommitButton":
			commit_btns.append(btn.name)
	assert_true(commit_btns.size() <= 1, "SectWindow has <= 1 CommitButton outside armed confirm (got %s)" % str(commit_btns))

	var claim_btn: Button = w.find_child("ClaimSectHeadBtn", true, false) as Button
	assert_true(claim_btn != null and claim_btn.disabled, "Rule 28 ClaimSectHeadBtn disabled when can_claim == false")
	assert_true(w.find_child("ClaimSectHeadReason", true, false) != null, "Rule 28 localized refusal reason rendered")

	var txt: String = _all_texts(w)
	assert_true(txt.contains("Trung thành") and txt.contains("Phản trắc"), "vassal status localized in VI")
	assert_false(txt.contains(" LT") or txt.contains(" CP"), "SectWindow uses no raw LT/CP tokens")
	_assert_no_builtin_tips(self, w)


func test_wave_c5_quests_zero_season_deliver_presence_and_unreachable_l10n() -> void:
	var qw: GameWindow = auto_free(_QuestsWindow.new())
	add_child(qw)
	var qv := {
		"active_cap": 3,
		"player_place_id": "pl_here",
		"active": [
			{
				"id": "q_del",
				"name": "Giao Dược",
				"tier": "errand",
				"state": "active",
				"stage": 1,
				"stage_count": 1,
				"seasons_left": 4,
				"budget": {"B": 100},
				"current_stage": {"kind": "deliver", "title": "Giao thuốc", "place_id": "pl_here", "place_name": "Tùng Hạ Thị"},
			},
			{
				"id": "q_field_off",
				"name": "Tuần Tra Thực Địa",
				"tier": "ordinary",
				"state": "active",
				"stage": 1,
				"stage_count": 1,
				"seasons_left": 5,
				"has_inaccessible": true,
				"inaccessible_stops": [{"place_id": "pl_sec", "place_name": "U Minh Cốc", "reason": "place_closed"}],
				"budget": {"B": 200},
				"current_stage": {"kind": "mission", "presence": "field", "title": "Tuần tra", "place_id": "pl_other", "place_name": "Thanh Vân Sơn"},
			},
			{
				"id": "q_remote",
				"name": "Truyền Âm Từ Xa",
				"tier": "ordinary",
				"state": "active",
				"stage": 1,
				"stage_count": 1,
				"seasons_left": 5,
				"budget": {"B": 150},
				"current_stage": {"kind": "mission", "presence": "remote", "title": "Truyền tin", "place_id": "pl_other", "place_name": "Thanh Vân Sơn"},
			},
		],
		"offers": [],
		"board": [],
		"stories": [],
		"completed": [],
	}
	qw.show_view(qv, "journal", false)
	var del_btn: Button = qw.find_child("Deliver_q_del", true, false) as Button
	assert_true(del_btn != null and del_btn.text.contains("0"), "quest_deliver button reflects 0 seasons")
	var field_btn: Button = qw.find_child("Mission_q_field_off", true, false) as Button
	var remote_btn: Button = qw.find_child("Mission_q_remote", true, false) as Button
	assert_true(field_btn != null and field_btn.disabled, "off-site field mission button is disabled")
	assert_true(field_btn.has_meta(&"tip"), "disabled field mission button has localized location tooltip")
	assert_true(remote_btn != null and not remote_btn.disabled, "remote mission button remains enabled off-site")
	assert_true(qw.find_child("MissionPresenceBadge_q_field_off", true, false) != null, "field presence badge rendered")
	assert_true(qw.find_child("MissionPresenceBadge_q_remote", true, false) != null, "remote presence badge rendered")
	var qtxt: String = _all_texts(qw)
	assert_false(qtxt.contains("place_closed"), "unreachable reason code 'place_closed' is localized")
	_assert_no_builtin_tips(self, qw)


func test_wave_c5_relationships_adoptable_candidates_strip_zero_prior_ties() -> void:
	var rw: RelationshipsWindow = auto_free(RelationshipsWindow.new())
	add_child(rw)
	var actions: Array = []
	rw.action_requested.connect(func(act: String, args: Array): actions.append([act, args]))
	var rel_zero_ties := {
		"cap": 16,
		"held": 0,
		"outside_cap": 0,
		"soft_used": 0,
		"soft_limit": 12,
		"room": 12,
		"next_evict": {},
		"ties": [],
		"met": [],
		"adoptable_candidates": [
			{
				"id": "npc_orphan_01",
				"name": "Tiểu Thanh",
				"age": 12.0,
				"realm_label": "Luyện Khí Tầng 1",
				"is_disciple": false,
				"is_orphan": true,
				"attitude": 10,
			}
		],
	}
	rw.show_view(rel_zero_ties, "", false)
	assert_true(rw.find_child("AdoptableCandidatesStrip", true, false) != null, "AdoptableCandidatesStrip rendered with zero prior ties")
	assert_true(rw.find_child("AdoptableCandidate_npc_orphan_01", true, false) != null, "orphan card rendered in strip")
	var adopt_btn: Button = rw.find_child("AdoptCandidateBtn_npc_orphan_01", true, false) as Button
	assert_true(adopt_btn != null and not adopt_btn.disabled, "orphan Adopt button enabled even with zero prior ties")
	adopt_btn.pressed.emit()
	assert_eq(actions, [["adopt_disciple_as_child", ["npc_orphan_01"]]], "strip Adopt button emits adopt_disciple_as_child")
	_assert_no_builtin_tips(self, rw)


# ==============================================================================
# (h) Round 2 Final Fix — Lane 4 Regression Coverage
# ==============================================================================


func test_r2_tribulation_ascension_victory_copy_and_armed_retire_r3_focus() -> void:
	var ts: TribulationScreen = auto_free(TribulationScreen.new())
	add_child(ts)

	# 1. FR2-P2-01: Ascension survival outcome renders Upper-Realm Ascension copy + Continue escrow note
	var asc_result := {
		"mode": "result",
		"step_id": TribulationRules.ASCENSION_STEP_ID,
		"is_ascension": true,
		"survived": true,
		"wave_count": 4,
		"waves_cleared": 4,
		"waves": [],
		"playthrough_mode": "continue",
		"ascension_heirlooms_escrowed": ["hl_asc_1", "hl_asc_2"],
	}
	ts.show_view(asc_result, "", false)
	var en_txt: String = _all_texts(ts)
	assert_true(ts.find_child("AscensionVictoryHeadline", true, false) != null, "AscensionVictoryHeadline rendered")
	assert_true(ts.find_child("AscensionVictoryPanel", true, false) != null, "AscensionVictoryPanel rendered")
	assert_true(ts.find_child("AscensionEscrowNote", true, false) != null, "Continue-mode AscensionEscrowNote rendered")
	assert_true(ts.find_child("TemperedBuffPanel", true, false) == null, "mortal TemperedBuffPanel omitted on Ascension")
	assert_true(ts.find_child("RewardPicker", true, false) == null, "mortal RewardPicker omitted on Ascension")
	assert_true(en_txt.contains("Upper Realm"), "EN Ascension victory copy celebrates Upper Realm")
	assert_true(en_txt.contains("2") and en_txt.contains("heirloom"), "EN escrow count note displayed")
	assert_false(en_txt.contains("cross into the next realm"), "no mortal next-realm copy on Ascension")
	assert_false(en_txt.contains("active for the rest of this life"), "no mortal rest-of-life buff copy on Ascension")

	# Verify VI Ascension victory copy too
	var l10n_cfg: Dictionary = _small_gd().file("l10n_config")
	var loc_vi := Loc.new(l10n_cfg, TranslationDomain.new(), "res://assets/l10n/ui", "", _small_gd())
	loc_vi.set_locale("vi")
	ts.loc = loc_vi
	ts.show_view(asc_result, "", false)
	var vi_txt: String = _all_texts(ts)
	assert_true(vi_txt.contains("Phi Thăng Thượng Giới"), "VI Ascension victory headline localized")
	assert_true(vi_txt.contains("bảo vật Phi Thăng"), "VI escrow count note localized")

	# 2. Opus P3-3: Armed Peaceful Retirement maintains strict R-3 (<= 1 CommitButton) and focuses Cancel
	ts.loc = null
	var asc_mode_view := {
		"mode": "ascension",
		"ascension_preview": {
			"ok": true,
			"eligible": true,
			"required_level": 110,
			"current_level": 110,
			"step_id": TribulationRules.ASCENSION_STEP_ID,
			"wave_count": 4,
			"tribulation_enabled": true,
		},
	}
	ts.show_view(asc_mode_view, "", false)
	var ret_btn: Button = ts.find_child("RetirePeacefullyBtn", true, false) as Button
	assert_true(ret_btn != null, "unarmed RetirePeacefullyBtn rendered")
	ret_btn.pressed.emit()

	var asc_btn_armed: Button = ts.find_child("AttemptAscensionBtn", true, false) as Button
	var cancel_btn_armed: Button = ts.find_child("CancelRetirePeacefullyBtn", true, false) as Button
	assert_true(asc_btn_armed != null and asc_btn_armed.disabled, "AttemptAscensionBtn disabled while retire armed")
	assert_eq(asc_btn_armed.theme_type_variation, &"", "AttemptAscensionBtn demoted from CommitButton while retire armed")
	assert_true(cancel_btn_armed != null, "CancelRetirePeacefullyBtn rendered while retire armed")
	assert_eq(ts.first_focus(), cancel_btn_armed, "primary focus target lands on Cancel while retire armed")

	var commit_btns: Array = []
	for b in ts.find_children("*", "Button", true, false):
		var btn := b as Button
		if btn.visible and btn.theme_type_variation == &"CommitButton":
			commit_btns.append(btn.name)
	assert_eq(commit_btns, ["RetirePeacefullyBtn"], "R-3: exactly one CommitButton when retire armed")
	_assert_no_builtin_tips(self, ts)


func test_r2_economy_unreachable_tournament_and_wonders() -> void:
	var ew: EconomyWindow = auto_free(EconomyWindow.new())
	add_child(ew)
	var wonders_ledger := {
		"ok": true,
		"total": 2,
		"completed_count": 2,
		"active_work_count": 0,
		"patron_count": 0,
		"wonders": [
			{
				"place_id": "pl_reach",
				"place_name": "Thanh Vân Sơn",
				"name": "Kiếm Tháp",
				"stage": 2,
				"max_stages": 3,
				"travel_seasons": 1.0,
			},
			{
				"place_id": "pl_unreach",
				"place_name": "Hư Không Đảo",
				"name": "Vô Giới Đài",
				"stage": 3,
				"max_stages": 3,
				"travel_seasons": -1.0,
			},
		],
	}
	var unreach_cycles := [
		{
			"id": "cyc_unreach",
			"kind": "sect_tournament",
			"status": "announced",
			"player_challenged": false,
			"host_sect_name": "Hư Không Tông",
			"place_id": "pl_unreach",
			"place_name": "Hư Không Đảo",
			"seasons_left": 2,
			"travel_seasons": -1.0,
		},
	]
	var econ_v: Dictionary = EconomyWindow.enrich_from_wave_b(
		EconomyWindow.sample_view(), {}, {}, wonders_ledger, unreach_cycles
	)
	ew.show_view(econ_v, "wonders", false)
	var enter_btn: Button = ew.find_child("EnterEvergreenTournamentBtn", true, false) as Button
	assert_true(enter_btn != null and enter_btn.disabled, "unreachable (-1.0) tournament Enter button disabled")
	assert_eq(enter_btn.theme_type_variation, &"", "unreachable tournament Enter button is not CommitButton")
	var tip: Dictionary = Dictionary(enter_btn.get_meta(&"tip", {}))
	assert_true(str(tip.get("fact", "")).contains("Unreachable"), "unreachable tournament tooltip states Unreachable")
	assert_true(ew.find_child("TravelWonder_pl_reach", true, false) != null, "reachable wonder shows Travel button")
	assert_true(ew.find_child("TravelWonder_pl_unreach", true, false) == null, "unreachable (-1.0) wonder omits Travel button")
	_assert_no_builtin_tips(self, ew)


func test_r2_succession_localized_tier_short_and_no_raw_no_heal_fallbacks() -> void:
	var ss: SuccessionScreen = auto_free(SuccessionScreen.new())
	add_child(ss)
	ss.estate_preview_fn = func(_heir_id: String, _priority_ids: Array, _opts: Dictionary) -> Dictionary:
		return {
			"ok": true,
			"heirloom_cap": 3,
			"misc_cap": 5,
			"purse_inherited": 500,
			"selected_heirloom_ids": ["it_1"],
			"eligible_heirloom_pool": [
				{"id": "it_1", "name": "Thanh Phong Kiếm", "tier": 3},
			],
		}
	var v := {
		"outcome": "death",
		"can_continue": true,
		"heirs": [
			{"id": "h1", "name": "Lâm Tĩnh", "relation": "child", "realm": "Trúc Cơ", "age": 24, "affordable": true, "cost": 0},
		],
	}
	ss.show_view(v, "", false)
	assert_true(ss.select_heir("h1"), "heir selected")
	var en_txt: String = _all_texts(ss)
	assert_true(en_txt.contains("Tier 3"), "EN localized tier_short renders 'Tier 3'")
	assert_false(en_txt.contains("(T3)"), "no hardcoded '(T3)' token in EN")

	var l10n_cfg: Dictionary = _small_gd().file("l10n_config")
	var loc_vi := Loc.new(l10n_cfg, TranslationDomain.new(), "res://assets/l10n/ui", "", _small_gd())
	loc_vi.set_locale("vi")
	ss.loc = loc_vi
	ss.show_view(v, "", false)
	assert_true(ss.select_heir("h1"), "heir selected in VI")
	var vi_txt: String = _all_texts(ss)
	assert_true(vi_txt.contains("Bậc 3"), "VI localized tier_short renders 'Bậc 3'")
	assert_false(vi_txt.contains("(T3)"), "no hardcoded '(T3)' token in VI")

	# Verify no user-facing raw "no_heal" fallback prose remains in tribulation_screen.gd
	var f_ts: FileAccess = FileAccess.open("res://src/ui/windows/tribulation_screen.gd", FileAccess.READ)
	assert_true(f_ts != null, "tribulation_screen.gd readable")
	var ts_src: String = f_ts.get_as_text()
	assert_false(ts_src.contains("by no_heal") or ts_src.contains("(no_heal)") or ts_src.contains("while no_heal"), "no raw 'no_heal' user-facing fallback prose remains")
	_assert_no_builtin_tips(self, ss)
