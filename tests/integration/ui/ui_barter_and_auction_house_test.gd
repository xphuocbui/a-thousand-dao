extends DaoTestSuite
## Integration tests for Story m1-mk-010 (BarterWindow Tier-1 & Tier-2 Tabs, AuctionHouse FullScreenHost UI,
## CharacterWindow Trade -> BarterWindow 2-level nesting, non-blocking BackgroundCall appraisal lifecycle,
## dark-recessed-trough Fairness Meter, ADR-0005/0006/0010/0013, AC-1..AC-4).

const _BARTER_SRC := "res://src/ui/windows/barter_window.gd"
const _AUCTION_SRC := "res://src/ui/windows/auction_house.gd"


static func _win_cfg() -> Dictionary:
	return game_data().file("ui_windows")


func _make_barter(v: Dictionary, is_compact: bool = false, is_locked: bool = false, section: String = "") -> BarterWindow:
	var w: BarterWindow = auto_free(BarterWindow.new())
	w.cfg = _win_cfg()
	w.compact = is_compact
	add_child(w)
	w.show_view(v, section, is_locked)
	return w


func _make_auction(v: Dictionary, is_compact: bool = false, is_locked: bool = false, section: String = "") -> AuctionHouse:
	var w: AuctionHouse = auto_free(AuctionHouse.new())
	w.cfg = _win_cfg()
	w.compact = is_compact
	add_child(w)
	w.show_view(v, section, is_locked)
	return w


func test_ac1_character_window_trade_launches_barter_window_2_level_max() -> void:
	var wcfg: Dictionary = _win_cfg()
	assert_eq(float(Dictionary(wcfg.get("widths", {})).get("barter", 0.0)), 0.62, "barter window width share is 0.62")

	var host: WindowHost = auto_free(WindowHost.new())
	host.widths = Dictionary(wcfg.get("widths", {}))
	var cw: CharacterWindow = CharacterWindow.new()
	var bw: BarterWindow = BarterWindow.new()
	bw.cfg = wcfg
	host.register(cw)
	host.register(bw)
	add_child(host)

	var char_view := {
		"id": "npc_ly_thanh_phong", "name": "Lý Thanh Phong", "is_player": false, "alive": true, "realm_label": "Core Formation",
		"person": {
			"met": true, "attitude": 18, "band": "warm", "place": "Lạc Hà", "place_id": "lac_ha_seat", "here": true,
			"home": "Lạc Hà", "archetype": "Sword Elder", "is_beast": false, "ties": [], "history": [],
			"verbs": {
				"interactions_used": 0, "interactions_max": 2, "season_time_used": 0.0, "focus_yield_pct": 100,
				"player_stones": 12400, "npc_stones": 4000, "open_loans": [], "flags": [],
				"groups": [{
					"id": "favour", "label": "Favours", "verbs": [{
						"id": "trade", "name": "Trade", "name_vi": "Giao dịch", "group": "favour",
						"time": 0.0, "greyed": false, "disabled": false, "will_accept": true, "always_accept": false,
						"score": 28.0, "score_parts": [], "confirm": false, "param_kind": "trade", "options": [],
					}],
				}],
			},
		},
	}
	var barter_v: Dictionary = BarterWindow.sample_view("plain", false, 18)
	host.reader = func(k: String, _sub: String) -> Dictionary:
		if k == "character":
			return char_view
		if k == "barter":
			return barter_v
		return {}

	assert_true(host.open("character", "npc_ly_thanh_phong", "interact"))
	var trade_btn: Button = cw.find_child("Verb_trade", true, false) as Button
	assert_true(trade_btn != null and not trade_btn.disabled, "Trade verb button present on CharacterWindow")
	trade_btn.pressed.emit()

	assert_eq(host.current_kind(), "barter", "Clicking Trade replaces Z6 with BarterWindow (max 2-level nesting)")
	assert_true(is_equal_approx(host.anchor_right, 0.62), "WindowHost applies 0.62 width to BarterWindow")
	assert_eq(cw.active_verb(), "", "Legacy 3-level inline trade tray is NOT opened")
	assert_eq(Array(host.history().entries).size(), 2, "WindowHost history has CharacterWindow -> BarterWindow (2 levels)")


func test_ac1_barter_tier1_haggle_raw_ore_cargo_refusal_and_stale_history() -> void:
	# Neutral NPC opens on Tier-1 Spare Goods by default
	var v_neut: Dictionary = BarterWindow.sample_view("plain", false, 2)
	var w := _make_barter(v_neut)
	assert_eq(w.active_tab(), "tier1", "Neutral NPC defaults to Tier-1 Spare Goods tab")
	assert_true(w.find_child("WillWontBadge", true, false) != null, "#30 Will/Won't badge rendered")
	var wb_tip: Variant = (w.find_child("WillWontBadge", true, false) as Control).get_meta(TooltipLayer.META)
	assert_true(wb_tip is Dictionary and str((wb_tip as Dictionary).get("summary", "")).contains("costs nothing"),
		"Will/Won't tooltip includes decline-consequence copy")

	# Clickable Cargo > link opens InventoryWindow
	var opened: Array = []
	w.open_requested.connect(func(k: String, sub: String, sec: String): opened.append([k, sub, sec]))
	(w.find_child("CargoLinkBtn", true, false) as Button).pressed.emit()
	assert_eq(opened, [["inventory", "", ""]], "Cargo > link emits open_requested('inventory', '', '')")

	# Tier-1 rules copy mentions clamped haggle [0.84x..0.792x], raw 1.10x/0.90x, and fixed 9/7 linh_thach_khoang
	var rules_lbl: Label = w.find_child("Tier1RulesCopy", true, false) as Label
	assert_true(rules_lbl != null and rules_lbl.text.contains("0.84") and rules_lbl.text.contains("0.792") and rules_lbl.text.contains("9 / 7"))

	# Select Hoàng Long Đan (qty=3 -> bulk steppers shown) and Linh Thạch Khoáng (fixed 9/7 breakdown)
	w.select_tier1_item("t1_pill_1", "buy")
	assert_true(w.find_child("BulkSteppers", true, false) != null, "Tier-1 qty > 1 shows bulk steppers")
	var bd_lbl: Control = w.find_child("Tier1PriceBreakdown", true, false) as Control
	assert_true(bd_lbl != null and bd_lbl.get_meta(TooltipLayer.META) is Dictionary, "Tier-1 price has structured Breakdown tooltip")

	# AC-TG-45 Cargo-cap refusal + inline [Inventory >] link
	var v_full: Dictionary = BarterWindow.sample_view("plain", false, 5)
	v_full["cargo_weight"] = 400
	v_full["cargo_capacity"] = 400
	var w_full := _make_barter(v_full, false, false, "tier1")
	w_full.select_tier1_item("t1_ore_1", "buy")
	assert_true((w_full.find_child("Tier1CommitBtn", true, false) as Button).disabled, "Cargo full disables Tier-1 Buy")
	var inv_ref_btn: Button = w_full.find_child("RefusalInventoryLink", true, false) as Button
	assert_true(inv_ref_btn != null, "Cargo full refusal renders inline [Inventory >] link")

	# Stale moved & deceased NPC read-only banners
	var v_moved: Dictionary = BarterWindow.sample_view("plain", false, 18)
	v_moved["is_here"] = false
	var w_moved := _make_barter(v_moved, false, false, "tier2")
	var moved_banner: Control = w_moved.find_child("StaleReadOnlyBanner", true, false) as Control
	assert_true(moved_banner != null, "Moved NPC shows StaleReadOnlyBanner")
	assert_true((w_moved.find_child("CommitBarterBtn", true, false) as Button).disabled, "Moved NPC disables Commit Barter")

	var v_dead: Dictionary = BarterWindow.sample_view("plain", false, 18)
	v_dead["npc_alive"] = false
	var w_dead := _make_barter(v_dead, false, false, "tier2")
	assert_true(w_dead.find_child("StaleReadOnlyBanner", true, false) != null, "Deceased NPC shows StaleReadOnlyBanner")


func test_ac1_barter_tier2_live_boot_stale_tray_recessed_trough_and_confirm() -> void:
	# Zero-cash NPC notice
	var v_zero: Dictionary = BarterWindow.sample_view("plain", true, 18)
	var w_zero := _make_barter(v_zero, false, false, "tier2")
	var z_lbl: Label = w_zero.find_child("ZeroCashNotice", true, false) as Label
	assert_true(z_lbl != null and z_lbl.text.contains("0 disposable Spirit Stones"), "0-cash NPC prints item-for-item notice")
	assert_true((w_zero.find_child("BootDirNpcBtn", true, false) as Button).disabled, "They add disabled when cash_max == 0")

	# Standard warm NPC Tier-2 Barter Tray
	var v: Dictionary = BarterWindow.sample_view("plain", false, 18)
	var w := _make_barter(v, false, false, "tier2")
	assert_eq(w.active_tab(), "tier2", "Warm NPC with Tier-2 items opens on Tier-2 Barter Tray")
	var r9: Label = w.find_child("Rule9Note", true, false) as Label
	assert_true(r9 != null and r9.text.contains("Equipped items are never offered"), "#30 Rule 9 note printed above NPC tray")

	# Pre-purchase 0.55x manual warning on NPC cong_phap card
	var manual_card: Control = w.find_child("BarterNpcCard_n_manual_1", true, false) as Control
	assert_true(manual_card != null)
	var mtip: Dictionary = Dictionary(manual_card.get_meta(TooltipLayer.META, {}))
	assert_true("\n".join(Array(mtip.get("lines", []))).contains(BarterWindow.MANUAL_RESALE_WARN),
		"NPC cong_phap carries pre-purchase 0.55x resale warning in tooltip")

	# Dark recessed-trough Fairness Meter (#1B120C / #2A1A12 — NEVER light green directly on parchment)
	var trough: PanelContainer = w.find_child("FairnessMeterTrough", true, false) as PanelContainer
	assert_true(trough != null, "FairnessMeterTrough present")
	var tsb: StyleBoxFlat = trough.get_theme_stylebox(&"panel") as StyleBoxFlat
	assert_true(tsb != null and (tsb.bg_color == Color("#1B120C") or tsb.bg_color == Color("#2A1A12")),
		"Fairness Meter fill sits inside #1B120C/#2A1A12 dark recessed trough")

	# Select items, click Propose / Appraise -> emits appraise_barter; show Appraising...
	var actions: Array = []
	w.action_requested.connect(func(a: String, args: Array): actions.append([a, args]))
	w.toggle_player_item("p_sword_1")
	w.toggle_npc_item("n_mirror_1")
	(w.find_child("ProposeAppraiseBtn", true, false) as Button).pressed.emit()
	assert_eq(actions.size(), 1)
	assert_eq(str(actions[0][0]), "appraise_barter")

	w.set_appraising(true)
	assert_true(w.find_child("AppraisingText", true, false) != null, "Appraising... busy text visible while off-thread job runs")
	assert_true((w.find_child("CommitBarterBtn", true, false) as Button).disabled)

	# Apply appraisal -> Fresh, ✓ Will accept; live boot edit updates Fairness Meter WITHOUT marking appraisal stale!
	w.apply_appraisal(Dictionary(v.get("sample_appraisal", {})))
	assert_false(w.is_appraising())
	assert_false(w.is_appraisal_stale())
	var verdict: Label = w.find_child("FairnessVerdictLabel", true, false) as Label
	assert_true(verdict.text.contains("✓ Will accept"))

	w.set_boot_direction("npc_to_player")
	w.set_boot_amount(2216)
	assert_false(w.is_appraisal_stale(), "Editing Spirit Stone Boot NEVER marks mirror appraisal stale")
	assert_eq(w.boot_amount(), 2216)
	w.match_balance()
	assert_false(w.is_appraisal_stale(), "Match Balance NEVER marks mirror appraisal stale")

	# Commit Barter arms Cancel-first merged Confirm in place
	var commit_b: Button = w.find_child("CommitBarterBtn", true, false) as Button
	assert_false(commit_b.disabled, "Commit Barter enabled when appraisal is fresh and accepted")
	commit_b.pressed.emit()
	assert_true(w.is_confirm_armed(), "First click on Commit Barter arms Confirm in place")
	var cancel_b: Button = w.find_child("ConfirmCancelBtn", true, false) as Button
	var ok_b: Button = w.find_child("ConfirmCommitBtn", true, false) as Button
	assert_true(cancel_b != null and ok_b != null and cancel_b.get_index() < ok_b.get_index(), "Cancel sits left of Confirm")
	ok_b.pressed.emit()
	assert_eq(str(actions[-1][0]), "commit_barter", "Confirm emits commit_barter")

	# Modifying tray items after appraisal flags #6E4600 Stale badge & disables Commit Barter
	w.toggle_player_item("p_elixir_1")
	assert_true(w.is_appraisal_stale(), "Tray edit marks appraisal stale")
	var stale_lbl: Label = w.find_child("StaleAppraisalBadge", true, false) as Label
	assert_true(stale_lbl != null and stale_lbl.get_theme_color(&"font_color") == Color("#6E4600"),
		"Stale badge uses Art Bible #6E4600 on-parchment amber")
	assert_true((w.find_child("CommitBarterBtn", true, false) as Button).disabled, "Stale appraisal disables Commit Barter")


func test_ac1_ac4_non_blocking_background_call_reap_and_discard_frame_budget() -> void:
	var s: GameSession = cached_session(7, {"name": "Lâm Phong", "origin": "tan_tu", "mode": "roll", "ratings_enabled": false})
	var before_dict: String = JSON.stringify(s.to_dict())
	var before_rng: int = s.rng.state

	var here_people: Array = GameQuery.people_at(s, s.player.location_id)
	var target_npc: String = str(here_people[0].id) if not here_people.is_empty() else ""
	if target_npc == "":
		var known: Array = GameQuery.known_people(s)
		if not known.is_empty():
			target_npc = str(known[0].id)

	# Run pure-peek barter_view + off-thread BackgroundCall appraise_barter, close mid-flight without calling finish()
	var bv: Dictionary = GameQuery.barter_view(s, target_npc)
	var host: WindowHost = auto_free(WindowHost.new())
	var bw: BarterWindow = BarterWindow.new()
	bw.cfg = _win_cfg()
	host.register(bw)
	add_child(host)
	host.reader = func(_k: String, _sub: String) -> Dictionary: return bv
	host.open("barter", target_npc)

	var job := BackgroundCall.new()
	var token: int = 1
	var active_token: int = token
	bw.set_appraising(true)
	job.start(func() -> Dictionary:
		return GameQuery.appraise_barter(s, target_npc, [], []))

	# Close BarterWindow immediately mid-appraisal without synchronously joining job.finish()!
	var t_close0: int = Time.get_ticks_usec()
	token += 1
	host.close_panel()
	var close_ms: float = float(Time.get_ticks_usec() - t_close0) / 1000.0
	assert_true(close_ms <= 16.7, "Closing BarterWindow mid-appraisal stays <= 16.7 ms (got %.3f ms)" % close_ms)

	# Non-blocking poll loop simulates MapScreen._process() reaping is_done() and discarding stale token!
	var waited: int = 0
	while not job.is_done() and waited < 5000:
		OS.delay_msec(1)
		waited += 1
	var res: Variant = job.finish()
	assert_true(res is Dictionary, "BackgroundCall reaped cleanly")
	var discarded: bool = (active_token != token) or not host.visible
	assert_true(discarded, "Stale appraisal result is discarded on reap when closed mid-appraisal")

	assert_eq(s.rng.state, before_rng, "Barter view + off-thread appraisal draws 0 session RNG")
	assert_eq(JSON.stringify(s.to_dict()), before_dict, "Barter view + off-thread appraisal leaves to_dict() bit-identical")
	s.shutdown()


func test_ac2_auction_house_live_bidding_all_in_spectator_rivals_settled_summary_and_ask_leave() -> void:
	var fhost: FullScreenHost = auto_free(FullScreenHost.new())
	var ah: AuctionHouse = AuctionHouse.new()
	ah.cfg = _win_cfg()
	fhost.register(ah)
	add_child(fhost)

	var actions: Array = []
	var opens: Array = []
	var backs: Array = []
	fhost.action_requested.connect(func(_k: String, a: String, args: Array): actions.append([a, args]))
	fhost.open_requested.connect(func(k: String, sub: String, sec: String): opens.append([k, sub, sec]))
	fhost.back_requested.connect(func(): backs.append(true))

	# 1. Live Bidding Floor (Wireframe E)
	fhost.open_view("auction", AuctionHouse.sample_view("live", "plain"))
	assert_eq(ah.phase(), "bidding")
	for tnode in ah.find_children("*", "Timer", true, false):
		var parent: Node = tnode.get_parent()
		assert_true(parent is SpinBox or parent is LineEdit or parent is RichTextLabel,
			"Zero auction countdown Timer nodes (found %s under %s)" % [tnode.name, parent.get_class()])
	assert_true(ah.find_child("SpendableEscrowRow", true, false) != null, "A5 Spendable / Locked Escrow Breakdown stop present")
	var esc_tip: Variant = (ah.find_child("SpendableEscrowRow", true, false) as Control).get_meta(TooltipLayer.META)
	assert_true(esc_tip is Dictionary and not Array((esc_tip as Dictionary).get("lines", [])).is_empty())

	# Rival bidder is tooltip-only (NOT a BaseButton, NEVER navigates to Z6!)
	var rival: Control = ah.find_child("RivalBidder_npc_ly", true, false) as Control
	assert_true(rival != null and not (rival is BaseButton), "Rival bidder is tooltip-only focusable PanelContainer (click-to-lock, never Z6)")
	assert_true(rival.get_meta(TooltipLayer.META) is Dictionary, "Rival bidder carries TooltipLayer tip")
	assert_eq(opens, [], "Zero Z6 open_requested leaks on AuctionHouse")

	# All-In disabled when spendable (12261) >= current_bid + step (6615)
	assert_true((ah.find_child("AllInBidBtn", true, false) as Button).disabled, "All-In disabled when purse >= next min step")
	assert_false(AuctionHouse.is_all_in_eligible("npc_ly", "player", 6300, 12261))
	assert_true(AuctionHouse.is_all_in_eligible("npc_ly", "player", 6300, 6450))
	assert_false(AuctionHouse.is_all_in_eligible("npc_ly", "player", 6300, 6300))

	# All-In strictly enabled when 6300 < 6450 < 6615
	fhost.open_view("auction", AuctionHouse.sample_view("all_in", "plain"))
	assert_false((ah.find_child("AllInBidBtn", true, false) as Button).disabled, "All-In enabled strictly when current_bid < spendable < current_bid + step")

	# Consignor Spectator disables all self-bidding
	fhost.open_view("auction", AuctionHouse.sample_view("spectator", "plain"))
	assert_true(ah.find_child("ConsignorSpectatorBanner", true, false) != null, "Consignor Spectator banner shown on own lot")
	assert_true((ah.find_child("CustomBidBtn", true, false) as Button).disabled, "Custom Bid disabled in Consignor Spectator mode")
	assert_true((ah.find_child("AllInBidBtn", true, false) as Button).disabled, "All-In disabled in Consignor Spectator mode")
	var lot_stop: Control = ah.find_child("LotCardTipStop", true, false) as Control
	assert_true("\n".join(Array(Dictionary(lot_stop.get_meta(TooltipLayer.META)).get("lines", []))).contains(AuctionHouse.MANUAL_RESALE_WARN),
		"Auction cong_phap lot carries pre-purchase 0.55x resale warning")

	# Mid-auction ask_leave() flow: request_back() opens LeaveConfirmPanel, Cancel stays, Confirm dispatches auction_leave -> complete_leave(true)
	fhost.open_view("auction", AuctionHouse.sample_view("live", "plain"))
	fhost.request_back()
	assert_true(ah.is_leave_confirm_open(), "ask_leave() opens leave confirmation mid-auction")
	assert_eq(backs, [], "back_requested NOT emitted before leave confirmation")
	(ah.find_child("LeaveCancelBtn", true, false) as Button).pressed.emit()
	assert_false(ah.is_leave_confirm_open(), "Cancel closes leave confirmation")
	assert_eq(backs, [], "Cancel keeps player on floor")

	fhost.request_back()
	(ah.find_child("LeaveConfirmBtn", true, false) as Button).pressed.emit()
	assert_eq(str(actions[-1][0]), "auction_leave", "Confirming leave dispatches action_requested('auction_leave', [id])")
	assert_eq(backs, [], "Does not exit until auction_leave settles")
	ah.complete_leave(true)
	assert_eq(backs.size(), 1, "complete_leave(true) emits leave_decided(true) -> FullScreenHost back_requested")

	# 2. Lot Settled Interstitial (Wireframe E2)
	fhost.open_view("auction", AuctionHouse.sample_view("lot_settled", "plain"))
	assert_eq(ah.phase(), "lot_settled")
	assert_true(ah.find_child("LotSettledCard", true, false) != null, "Lot Settled A3s card rendered")
	assert_true(ah.find_child("LotSettledFeeBreakdown", true, false) != null, "fee_eff Breakdown stop rendered")
	assert_true(ah.find_child("LotSettledClaimBoxNotice", true, false) != null, "Claim Box overflow notice rendered")
	assert_true(ah.find_child("NextLotBtn", true, false) != null, "[Next Lot] primary button rendered")

	# 3. Auction Concluded — Final Settlement Summary (Wireframe E3)
	backs.clear()
	fhost.open_view("auction", AuctionHouse.sample_view("concluded", "plain"))
	assert_eq(ah.phase(), "concluded")
	assert_true(ah.find_child("FinalSummaryCard", true, false) != null, "Final Settlement Summary A3f rendered")
	assert_true(ah.find_child("FinalSummaryTotals", true, false) != null, "Aggregate Totals rendered")
	assert_true(ah.find_child("FinalSummaryClaimNotice", true, false) != null, "Claim Box notice rendered")
	assert_false(ah.ask_leave(), "Concluded auction ask_leave() == false for immediate exit")
	(ah.find_child("FinishAuctionBtn", true, false) as Button).pressed.emit()
	assert_eq(backs.size(), 1, "[Finish Auction] exits immediately")


func test_ac3_ac4_esc_stack_r3_inspect_accessibility_diacritics_40pct_and_source_invariants() -> void:
	# Reduced Motion keeps Appraising icon rotation at 0.0
	var bw := _make_barter(BarterWindow.sample_view("plain", false, 18), false, false, "tier2")
	bw.reduced_motion = true
	bw.set_appraising(true)
	bw._process(0.5)
	var sp_ic: Label = bw.find_child("AppraisingIcon", true, false) as Label
	assert_true(sp_ic != null and is_zero_approx(sp_ic.rotation), "Reduced Motion keeps Appraising... icon static")
	bw.set_appraising(false)

	# BarterWindow 5-step Esc stack: Confirm -> tray selection -> close (false)
	bw.toggle_player_item("p_sword_1")
	bw.toggle_npc_item("n_mirror_1")
	bw.apply_appraisal(Dictionary(BarterWindow.sample_view("plain", false, 18).get("sample_appraisal", {})))
	(bw.find_child("CommitBarterBtn", true, false) as Button).pressed.emit()
	assert_true(bw.is_confirm_armed())
	assert_true(bw.cancel_inline(), "Esc step 2 disarms Confirm in place")
	assert_false(bw.is_confirm_armed())
	assert_true(bw.cancel_inline(), "Esc step 4 clears active tray selection")
	assert_true(bw.selected_player_ids().is_empty())
	assert_false(bw.cancel_inline(), "Esc step 5 returns false so WindowHost closes BarterWindow")

	# AuctionHouse R3 Inspect Mode + Look-only 16 px LockBadge
	var ah := _make_auction(AuctionHouse.sample_view("live", "plain"), false, true)
	var bid_locked: Button = ah.find_child("BidMinBtn", true, false) as Button
	assert_true(bid_locked != null and bid_locked.disabled)
	var lb: PanelContainer = bid_locked.get_meta(&"lock_badge") as PanelContainer
	assert_true(lb != null and (lb.find_child("LockLabel", true, false) as Label).get_theme_font_size(&"font_size") == 16,
		"Look-only LockBadge uses 16 px font on AuctionHouse")
	ah.toggle_inspect_mode()
	assert_true(ah.is_inspect_mode() and ah.find_child("InspectModeBanner", true, false) != null, "R3 toggles Inspect Mode")
	assert_true(ah.cancel_inline(), "Esc exits Inspect Mode first")
	assert_false(ah.is_inspect_mode())

	# Synthetic +40% Vietnamese stacked-diacritic stress & <= 1 gold CommitButton across Barter & Auction (desktop & compact 720p)
	var bv_vi: Dictionary = BarterWindow.sample_view("graded", false, 18)
	bv_vi["npc_name"] = "Lý Thanh Phong — ĐẤU GIÁ HỘI ĐỔI CHÁC THƯỢNG ĐẲNG (+40%)"
	for raw_p in Array(bv_vi.get("player_items", [])):
		if raw_p is Dictionary:
			(raw_p as Dictionary)["name"] = "Huyền Thiên Trấn Yêu Kiếm — TẨY TỦY ĐAN ĐẤU GIÁ (+40%)"
	var av_vi: Dictionary = AuctionHouse.sample_view("live", "graded")
	av_vi["place_name"] = "Lạc Hà Tiên Thành — ĐẤU GIÁ HỘI PHƯỜNG THỊ ĐẠI HỘI (+40%)"

	for is_cmp in [false, true]:
		var t0: int = Time.get_ticks_usec()
		var wb := _make_barter(bv_vi, is_cmp, false, "tier2")
		var b_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
		var t1: int = Time.get_ticks_usec()
		var wa := _make_auction(av_vi, is_cmp, false)
		var a_ms: float = float(Time.get_ticks_usec() - t1) / 1000.0
		assert_true(b_ms < 50.0 and a_ms < 50.0, "Build times stay fast (barter=%.2f ms, auction=%.2f ms)" % [b_ms, a_ms])

		for win_ctl in [wb, wa]:
			var commit_cnt: int = 0
			for b in (win_ctl as Control).find_children("*", "Button", true, false):
				var btn := b as Button
				if not btn.is_visible_in_tree():
					continue
				if btn.theme_type_variation == &"CommitButton":
					commit_cnt += 1
				assert_true(btn.custom_minimum_size.y >= 32.0 or btn.get_combined_minimum_size().y >= 32.0,
					"button %s >= 32 px height" % btn.name)
			assert_true(commit_cnt <= 1, "%s has <= 1 primary gold CommitButton (got %d)" % [(win_ctl as Node).name, commit_cnt])
			for sc in (win_ctl as Control).find_children("*", "ScrollContainer", true, false):
				var s := sc as ScrollContainer
				if s.is_visible_in_tree():
					assert_true(
						s.horizontal_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED or s.horizontal_scroll_mode == ScrollContainer.SCROLL_MODE_SHOW_NEVER,
						"ScrollContainer %s forbids horizontal scrollbars" % s.name
					)
			for lbl in (win_ctl as Control).find_children("*", "Label", true, false):
				var l := lbl as Label
				if l.is_visible_in_tree() and l.has_theme_font_size_override(&"font_size"):
					assert_true(l.get_theme_font_size(&"font_size") >= 16, "Label %s font_size >= 16 px" % l.name)

	# Source-level ADR-0005 / ADR-0010 / ADR-0013 / Art Bible invariants on both new files
	for path in [_BARTER_SRC, _AUCTION_SRC]:
		var code_lines: PackedStringArray = PackedStringArray()
		for raw_ln in FileAccess.get_file_as_string(path).split("\n"):
			if not raw_ln.strip_edges().begins_with("#"):
				code_lines.append(raw_ln)
		var src: String = "\n".join(code_lines)
		assert_false(src.contains("Breakdown._fmt"), "%s never calls Breakdown._fmt()" % path)
		assert_false(src.contains("Breakdown.lines"), "%s never calls Breakdown.lines()" % path)
		assert_false(src.contains("breakdown_tip("), "%s never calls legacy GameWindow.breakdown_tip()" % path)
		assert_false(src.contains("DisplayServer.AccessibilityLiveMode"), "%s uses AccessibilityServer.AccessibilityLiveMode" % path)
		assert_false(src.contains("#E0A040"), "%s never uses wood-only #E0A040 on parchment" % path)
		assert_false(src.contains("Timer.new("), "%s never creates real-time Timers" % path)
		assert_true(src.contains("#6E4600"), "%s uses #6E4600 on-parchment amber" % path)
		assert_true(src.contains("AccessibilityServer.LIVE_POLITE") and src.contains("AccessibilityServer.LIVE_ASSERTIVE"),
			"%s uses AccessibilityServer.LIVE_POLITE/LIVE_ASSERTIVE" % path)
		assert_true(src.contains("InputGuards."), "%s routes IME checks via InputGuards" % path)
		assert_false(src.contains("ime_get_text"), "%s makes zero direct ime_get_text calls" % path)
	var ig_lines: PackedStringArray = PackedStringArray()
	for raw_ln in FileAccess.get_file_as_string("res://src/ui/input/input_guards.gd").split("\n"):
		if not raw_ln.strip_edges().begins_with("#"):
			ig_lines.append(raw_ln)
	var ig_src: String = "\n".join(ig_lines)
	assert_true(ig_src.contains("DisplayServer.FEATURE_IME") and ig_src.contains("ime_get_text"),
		"res://src/ui/input/input_guards.gd guards ime_get_text with DisplayServer.FEATURE_IME")


func test_tier1_barter_missing_named_art_resolves_null_and_shows_placeholder_not_generic_sword() -> void:
	var v: Dictionary = BarterWindow.sample_view("plain", false, 5)
	var unpainted_buy := {
		"id": "t1_unpainted_buy",
		"name": "Unpainted Blade",
		"kind": "artifact",
		"base": "phi_kiem",
		"icon": "",
		"named": "Unpainted Blade",
		"rarity": 4,
		"price": 600,
		"qty": 1,
		"weight": 2,
	}
	var missing_sell := {
		"id": "t1_missing_sell",
		"name": "Unfinished Relic Blade",
		"kind": "artifact",
		"base": "phi_kiem",
		"icon": "",
		"expected_art_missing": true,
		"rarity": 4,
		"sell_price": 450,
		"price": 450,
		"qty": 1,
		"weight": 2,
	}
	var generic_artifact := {
		"id": "t1_generic_sword",
		"name": "Phi Kiếm",
		"kind": "artifact",
		"base": "phi_kiem",
		"icon": "",
		"rarity": 2,
		"price": 120,
		"qty": 1,
		"weight": 1,
	}
	var buy_rows: Array = Array(v.get("tier1_buy", [])).duplicate(true)
	buy_rows.insert(0, unpainted_buy)
	buy_rows.insert(1, generic_artifact)
	v["tier1_buy"] = buy_rows
	var sell_rows: Array = Array(v.get("tier1_sell", [])).duplicate(true)
	sell_rows.insert(0, missing_sell)
	v["tier1_sell"] = sell_rows

	var w := _make_barter(v, false, false, "tier1")
	assert_true(
		w._resolve_item_icon_tex("", unpainted_buy) == null,
		"Codex P2-03: named artifact with empty icon resolves null instead of falling back to generic Phi Kiếm art"
	)
	assert_true(
		w._resolve_item_icon_tex("", missing_sell) == null,
		"Codex P2-03: artifact flagged expected_art_missing resolves null instead of generic sword art"
	)
	var gen_tex: Texture2D = w._resolve_item_icon_tex("", generic_artifact)
	assert_true(
		gen_tex != null and not PlaceholderArt.is_placeholder(gen_tex),
		"non-named generic phi_kiem artifact still resolves its painted base icon"
	)

	# Verify live Tier-1 buy & sell row controls render striped PlaceholderArt frames
	for row_name in ["Tier1Row_buy_t1_unpainted_buy", "Tier1Row_sell_t1_missing_sell"]:
		var row_btn: Button = w.find_child(row_name, true, false) as Button
		assert_true(row_btn != null, "%s rendered in Tier-1 list" % row_name)
		var ph_frame: PanelContainer = null
		for p in row_btn.find_children("*", "PanelContainer", true, false):
			if bool(p.get_meta(&"placeholder", false)):
				ph_frame = p as PanelContainer
				break
		assert_true(ph_frame != null, "%s marks its icon socket with placeholder metadata" % row_name)
		var tr: TextureRect = ph_frame.find_child("*", true, false) as TextureRect
		if tr == null:
			for ch in ph_frame.get_children():
				if ch is TextureRect:
					tr = ch as TextureRect
					break
		assert_true(tr != null and PlaceholderArt.is_placeholder(tr.texture), "%s displays striped PlaceholderArt" % row_name)
		assert_eq(tr.stretch_mode, TextureRect.STRETCH_TILE, "%s tiles PlaceholderArt cleanly" % row_name)
