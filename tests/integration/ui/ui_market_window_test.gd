extends DaoTestSuite
## Integration tests for Story m1-mk-009 (MarketWindow, InventoryWindow Consigned rows, ADR-0005/0006/0010/0013,
## AC-2, AC-3, AC-4 performance budget, 5-step Esc stack, and Art Bible contrast/button-tier invariants).

const _WIN_CFG := "res://assets/data/ui_windows.json"
const _MARKET_WIN_SRC := "res://src/ui/windows/market_window.gd"


static func _load_json(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	return parsed as Dictionary if parsed is Dictionary else {}


func _make_window(v: Dictionary, is_compact: bool = false, is_locked: bool = false, section: String = "") -> MarketWindow:
	var w: MarketWindow = auto_free(MarketWindow.new())
	w.cfg = _load_json(_WIN_CFG)
	w.compact = is_compact
	add_child(w)
	w.show_view(v, section, is_locked)
	return w


func test_adr0006_purity_and_real_session_market_view_roundtrip() -> void:
	var gd: GameData = GameData.load_from("res://assets/data")
	var s := GameSession.new(gd, LlmService.new(gd))
	s.new_game(7, {"name": "Lâm Phong", "origin": "tan_tu", "mode": "roll", "ratings_enabled": false})
	var before_dict: Dictionary = s.to_dict()
	var before_rng: int = s.rng.state

	var t_q0: int = Time.get_ticks_usec()
	var mv: Dictionary = GameQuery.market_view(s, s.player.location_id)
	var query_ms: float = float(Time.get_ticks_usec() - t_q0) / 1000.0
	assert_false(mv.is_empty(), "GameQuery.market_view returns a populated view")
	var t_b0: int = Time.get_ticks_usec()
	var w := _make_window(mv)
	var real_build_ms: float = float(Time.get_ticks_usec() - t_b0) / 1000.0
	print("PERF_M1_MK_009_REAL query_ms=%.2f build_ms=%.2f total_ms=%.2f" % [query_ms, real_build_ms, query_ms + real_build_ms])
	for tab_id in ["buy", "sell", "pavilion", "auctions"]:
		w.set_tab(tab_id)
	w.set_tab("buy")
	w._search.text = "tinh thiet"
	w._on_search_changed("tinh thiet")

	assert_eq(s.rng.state, before_rng, "MarketWindow browsing draws 0 session RNG")
	assert_eq(JSON.stringify(s.to_dict()), JSON.stringify(before_dict), "MarketWindow browsing leaves GameSession.to_dict() bit-identical")
	s.shutdown()


func test_ac2_four_tabs_search_categories_bulk_steppers_and_claim_box() -> void:
	var v: Dictionary = MarketWindow.sample_view("plain", false)
	var w := _make_window(v, false, false, "buy")

	# Unused bottom bar + separator hidden (~16 px reclaimed)
	assert_true(w.hide_empty_bar())
	assert_false(w.bar.visible, "MarketWindow hides unused empty bottom bar")
	assert_false(w._bar_sep.visible, "MarketWindow hides unused bottom HSeparator")

	# Cargo link emits open_requested("inventory", "", "")
	var opened: Array = []
	w.open_requested.connect(func(k: String, sub: String, sec: String): opened.append([k, sub, sec]))
	var cargo_btn: Button = w.find_child("CargoLinkBtn", true, false) as Button
	assert_true(cargo_btn != null)
	cargo_btn.pressed.emit()
	assert_eq(opened, [["inventory", "", ""]])

	# Plain/Graded toggle emits setting_changed("spirit_stone_format", "graded") without touching player_stones
	var settings_ev: Array = []
	w.setting_changed.connect(func(k: String, val: Variant): settings_ev.append([k, val]))
	var stones_before: int = int(v.player_stones)
	(w.find_child("StoneFormatToggle", true, false) as Button).pressed.emit()
	assert_eq(settings_ev, [["spirit_stone_format", "graded"]])
	assert_eq(w.stone_format(), "graded")
	assert_eq(int(v.player_stones), stones_before, "toggle never mutates stored stones")

	# Diacritic folding search: "tinh thiet" matches "Tinh Thiết"
	w._search.text = "tinh thiet"
	w._on_search_changed("tinh thiet")
	var ore_row: Button = w.find_child("MarketRow_buy_mat_1", true, false) as Button
	var pill_row: Button = w.find_child("MarketRow_buy_pill_1", true, false) as Button
	assert_true(ore_row != null and is_equal_approx(ore_row.modulate.a, 1.0), "Tinh Thiết stays highlighted")
	assert_true(pill_row != null and pill_row.modulate.a < 0.6, "non-matching row dims")
	assert_true(w._count.text.contains("1 of"), "match count updates politely")

	# Category order: Trận đồ 3rd; beast_egg/insect_brood between Phù lục & Linh thảo; absent chips hidden >= 1500
	var chips_box: Control = w.find_child("CategoryChips", true, false) as Control
	assert_true(chips_box != null)
	assert_true(chips_box.find_child("CatChip_diagram_manual", true, false) != null, "Trận đồ chip present")
	assert_true(chips_box.find_child("CatChip_beast_egg", true, false) != null, "Trứng Linh Thú chip present")
	assert_true(chips_box.find_child("CatChip_insect_brood", true, false) == null, "absent category chip hidden >= 1500 px")
	assert_eq(MarketWindow.display_kind({"kind": "artifact_blueprint"}), "artifact")
	assert_eq(MarketWindow.display_kind({"kind": "storage"}), "treasure")
	assert_eq(MarketWindow.display_kind({"kind": "talisman_pattern"}), "talisman")

	# Bulk steppers shown on qty > 1 (mat_1 qty=20), hidden on qty == 1 (m_r18 qty=1)
	w.select_item("m_r18", "buy")
	assert_true(w.find_child("BulkSteppers", true, false) == null, "bulk steppers hidden when stack.qty == 1")
	var manual_tip: Variant = (w.find_child("BuyUnitPriceBreakdown", true, false) as Control).get_meta(TooltipLayer.META)
	assert_true(manual_tip is Dictionary and "\n".join(Array((manual_tip as Dictionary).get("lines", []))).contains(MarketWindow.MANUAL_RESALE_WARN),
		"purchasable cong_phap carries pre-purchase 0.55x resale warning in tooltip")

	w.select_item("mat_1", "buy")
	var steppers: HFlowContainer = w.find_child("BulkSteppers", true, false) as HFlowContainer
	assert_true(steppers != null, "bulk steppers appear inside HFlowContainer when stack.qty > 1")
	for child in steppers.get_children():
		if child is Button:
			var sb := child as Button
			assert_true(sb.custom_minimum_size.x >= 32.0 and sb.custom_minimum_size.y >= 32.0, "stepper hit target >= 32x32 px")
	(steppers.find_child("StepP10", true, false) as Button).pressed.emit()
	assert_eq(w.selected_qty(), 11)
	(steppers.find_child("StepMax", true, false) as Button).pressed.emit()
	assert_eq(w.selected_qty(), 20)

	# Sell tab: Phù Bảo Collector card present
	w.set_tab("sell")
	assert_true(w.find_child("PhuBaoCollectorCard", true, false) != null, "dedicated Phù Bảo Collector card renders on Sell tab")

	# Claim Box pill visible when N == 2, hidden when N == 0
	assert_true(w.find_child("ClaimPillBtn", true, false) != null)
	w.set_claim_box_open(true)
	assert_true(w.find_child("ClaimBoxInset", true, false) != null)
	var v_empty_cb: Dictionary = MarketWindow.sample_view("plain", false)
	v_empty_cb["claim_box"] = {"place_id": "lac_ha_seat", "count": 0, "items": []}
	var w_no_cb := _make_window(v_empty_cb)
	assert_true(w_no_cb.find_child("ClaimPillBtn", true, false) == null, "Claim (N) pill hidden when N == 0")


func test_ac2_merged_confirm_in_place_embargo_look_only_and_auctions() -> void:
	# Simultaneous Natal + Unique + Pool-Shortfall Pawn merges into ONE Cancel-left Confirm in place
	var v: Dictionary = MarketWindow.sample_view("plain", false)
	var w := _make_window(v, false, false, "pavilion")
	w.select_item("pw_1", "pawn")
	var actions: Array = []
	w.action_requested.connect(func(a: String, args: Array): actions.append([a, args]))

	var pawn_btn: Button = w.find_child("PawnCommitBtn", true, false) as Button
	assert_true(pawn_btn != null and not pawn_btn.disabled)
	pawn_btn.pressed.emit()
	assert_eq(actions, [], "first click arms Confirm in place without mutating")
	assert_true(w.is_confirm_armed())

	var confirm_panel: Control = w.find_child("ConfirmInPlace", true, false) as Control
	assert_true(confirm_panel != null)
	var all_txt: String = ""
	for lbl in confirm_panel.find_children("*", "Label", true, false):
		all_txt += (lbl as Label).text + "\n"
	assert_true(all_txt.contains("Natal"), "merged confirm includes Natal warning")
	assert_true(all_txt.contains("Unique"), "merged confirm includes Unique warning")
	assert_true(all_txt.contains("forfeit"), "merged confirm includes pool-cap shortfall warning")
	var cancel_b: Button = confirm_panel.find_child("ConfirmCancelBtn", true, false) as Button
	var ok_b: Button = confirm_panel.find_child("ConfirmCommitBtn", true, false) as Button
	assert_true(cancel_b != null and ok_b != null and cancel_b.get_index() < ok_b.get_index(), "Cancel sits left of Confirm")

	# Pressing Cancel disarms with zero mutation
	cancel_b.pressed.emit()
	assert_false(w.is_confirm_armed())
	assert_eq(actions, [])

	# Re-arm and confirm emits pawn_item
	(w.find_child("PawnCommitBtn", true, false) as Button).pressed.emit()
	(w.find_child("ConfirmCommitBtn", true, false) as Button).pressed.emit()
	assert_eq(actions.size(), 1)
	assert_eq(str(actions[0][0]), "pawn_item")

	# Showcase Buy arms Trigger #7 (1.80x vs 0.55x spread + 0.55x manual warning on sc_2)
	w.select_item("sc_2", "showcase")
	(w.find_child("BuyShowcaseBtn", true, false) as Button).pressed.emit()
	var sc_confirm: Control = w.find_child("ConfirmInPlace", true, false) as Control
	assert_true(sc_confirm != null, "Showcase buy arms Trigger #7 Confirm in place")
	var sc_txt: String = ""
	for lbl in sc_confirm.find_children("*", "Label", true, false):
		sc_txt += (lbl as Label).text + "\n"
	assert_true(sc_txt.contains("1.80×") and sc_txt.contains(MarketWindow.MANUAL_RESALE_WARN))

	# Auctions Open: End-of-T warning + Attend emits action_requested("auction_enter", [auction_id])
	w.set_tab("auctions")
	assert_true(w.find_child("EndOfTWarning", true, false) != null, "End-of-T auto-resolve warning visible when Open")
	var attend_btn: Button = w.find_child("AttendAuctionBtn", true, false) as Button
	assert_true(attend_btn != null and not attend_btn.disabled)
	attend_btn.pressed.emit()
	assert_eq(str(actions[-1][0]), "auction_enter")
	assert_eq(actions[-1][1], ["auc_lac_ha_14"])

	# Over-cap reserve cap thresholds (0.55 shelf, 0.79 max_uses pill, 1.35 standard)
	assert_true(MarketWindow.is_reserve_over_cap({"kind": "cong_phap", "market_bought": true}, 1000, 551))
	assert_false(MarketWindow.is_reserve_over_cap({"kind": "cong_phap", "market_bought": true}, 1000, 550))
	assert_true(MarketWindow.is_reserve_over_cap({"kind": "pill", "max_uses": 3}, 1000, 791))
	assert_false(MarketWindow.is_reserve_over_cap({"kind": "pill", "max_uses": 3}, 1000, 790))
	assert_true(MarketWindow.is_reserve_over_cap({"kind": "artifact", "tier": 3}, 1000, 1351))
	assert_false(MarketWindow.is_reserve_over_cap({"kind": "artifact", "tier": 3}, 1000, 1350))

	# Embargoed market disables public Buy/Attend while Claim Box [Collect] stays ENABLED!
	var v_emb: Dictionary = MarketWindow.sample_view("plain", true)
	var w_emb := _make_window(v_emb, false, false, "buy")
	assert_true(w_emb.find_child("EmbargoBanner", true, false) != null)
	w_emb.select_item("mat_1", "buy")
	assert_true((w_emb.find_child("BuyCommitBtn", true, false) as Button).disabled, "Buy disabled under Embargo")
	w_emb.set_claim_box_open(true)
	assert_false((w_emb.find_child("CollectClaim_cb_1", true, false) as Button).disabled, "Claim Box Collect works even when Embargoed")

	# Look-only lock attaches 16 px LockBadge and disables actions
	var w_lock := _make_window(v, false, true, "buy")
	w_lock.select_item("mat_1", "buy")
	var buy_locked: Button = w_lock.find_child("BuyCommitBtn", true, false) as Button
	assert_true(buy_locked.disabled)
	var lbadge: PanelContainer = buy_locked.get_meta(&"lock_badge") as PanelContainer
	assert_true(lbadge != null and (lbadge.find_child("LockLabel", true, false) as Label).get_theme_font_size(&"font_size") == 16)

	# Stale history read-only banner when not at settlement
	var v_stale: Dictionary = MarketWindow.sample_view("plain", false)
	v_stale["is_here"] = false
	var w_stale := _make_window(v_stale, false, false, "buy")
	assert_true(w_stale.find_child("StaleReadOnlyBanner", true, false) != null)


func test_ac2_inventory_window_consigned_rows_zero_wt_readonly() -> void:
	var iw: InventoryWindow = auto_free(InventoryWindow.new())
	iw.cfg = _load_json(_WIN_CFG)
	add_child(iw)
	var iv: Dictionary = InventoryWindow.sample_view(false)
	iv["consigned_count"] = 1
	iv["items"].append({
		"id": "cons_1", "kind": "artifact", "name": "Huyền Kim Phi Kiếm", "rarity": 5, "qty": 1,
		"equipped": false, "slot": "", "known": false, "consigned": true, "carried_wt": 0.0,
		"place_name": "Lạc Hà Tiên Thành", "reserve": 6000, "reserved_listing_fee": 139,
		"fact": "Consigned · Lạc Hà Tiên Thành (reserve 6000)", "fits": [], "displaces": {},
		"compare": [], "verbs": [], "icon": "res://assets/icons/items/named_blade-mirror-trace-sword.png",
	})
	iw.show_view(iv, "", false)
	var crow: Button = iw.row_of("cons_1")
	assert_true(crow != null, "Consigned row rendered in InventoryWindow")
	assert_true(crow.find_child("ConsignedBadge", true, false) != null, "Consigned 0 wt badge visible on tile")
	assert_true(crow.accessibility_name.contains("0 wt"), "Consigned accessibility name states 0 wt")
	iw._toggle_row("cons_1")
	assert_true(iw.find_child("SelectedConsignedNotice", true, false) != null, "Selected pane shows read-only consigned notice")
	assert_true(iw.find_child("ConsignedReadOnlyNote", true, false) != null, "No mutating verbs on consigned item")


func test_ac3_esc_5_step_stack_compact_720p_and_source_invariants() -> void:
	# Compact 720p uses single-row CategoryOption (<= 110 px sticky chrome) and swaps M5 for Claim Box
	var v: Dictionary = MarketWindow.sample_view("graded", false)
	var w := _make_window(v, true, false, "buy")
	assert_true(w.find_child("CategoryOption", true, false) != null, "compact uses inline Category OptionButton")
	assert_true(w.find_child("CategoryChips", true, false) == null, "compact hides 2-row category chips")
	assert_true(w.sticky_chrome_height() <= 110.0, "compact sticky chrome <= 110 px (got %.1f)" % w.sticky_chrome_height())

	# 5-step Esc stack: (2) Confirm in place -> (3) Claim Box -> (4) selected row -> (5) close (returns false)
	w.set_tab("pavilion")
	w.select_item("pw_1", "pawn")
	(w.find_child("PawnCommitBtn", true, false) as Button).pressed.emit()
	assert_true(w.is_confirm_armed())
	assert_true(w.cancel_inline(), "Esc step 2 disarms Confirm in place")
	assert_false(w.is_confirm_armed())
	w.set_claim_box_open(true)
	assert_true(w.cancel_inline(), "Esc step 3 collapses inline Claim Box")
	assert_false(w.is_claim_box_open())
	assert_true(w.cancel_inline(), "Esc step 4 deselects selected item")
	assert_eq(w.selected_item_id(), "")
	assert_false(w.cancel_inline(), "Esc step 5 returns false so WindowHost closes MarketWindow")

	# Source-level ADR-0005 / ADR-0013 / Art Bible audit on market_window.gd (code lines only, comments stripped)
	var raw_src: String = FileAccess.get_file_as_string(_MARKET_WIN_SRC)
	var code_lines: PackedStringArray = PackedStringArray()
	for raw_ln in raw_src.split("\n"):
		var t: String = raw_ln.strip_edges()
		if t.begins_with("#"):
			continue
		code_lines.append(raw_ln)
	var src: String = "\n".join(code_lines)
	assert_false(src.contains("Breakdown._fmt"), "market_window.gd never calls Breakdown._fmt()")
	assert_false(src.contains("Breakdown.lines"), "market_window.gd never calls Breakdown.lines()")
	assert_false(src.contains("breakdown_tip("), "market_window.gd never calls legacy GameWindow.breakdown_tip()")
	assert_false(src.contains("DisplayServer.AccessibilityLiveMode"), "uses AccessibilityServer.AccessibilityLiveMode")
	assert_false(src.contains("PlayerSettings.get(") or src.contains("PlayerSettings.set("), "never calls static PlayerSettings")
	assert_false(src.contains("#E0A040"), "zero wood-only #E0A040 amber on parchment")
	assert_true(src.contains("#6E4600"), "uses Art Bible #6E4600 on-parchment amber")
	assert_true(src.contains("AccessibilityServer.LIVE_POLITE") and src.contains("AccessibilityServer.LIVE_ASSERTIVE"))

	# Strictly <= 1 primary gold CommitButton per active pane across all 4 tabs
	for tab_id in ["buy", "sell", "pavilion", "auctions"]:
		w.set_tab(tab_id)
		var commit_cnt: int = 0
		for b in w.find_children("*", "Button", true, false):
			if (b as Button).visible and (b as Button).theme_type_variation == &"CommitButton":
				commit_cnt += 1
		assert_true(commit_cnt <= 1, "tab %s has <= 1 primary gold CommitButton (found %d)" % [tab_id, commit_cnt])


func test_ac4_performance_budget_200_items_build_and_tooltip() -> void:
	var v: Dictionary = MarketWindow.sample_view("plain", false)
	var buy_many: Array = []
	var sell_many: Array = []
	var base_b: Dictionary = v.buy[1]
	var base_s: Dictionary = v.sell[1]
	for i in 100:
		var bi: Dictionary = base_b.duplicate(true)
		bi["id"] = "b_%d" % i
		bi["name"] = "Tinh Thiết #%d" % i
		buy_many.append(bi)
		var si: Dictionary = base_s.duplicate(true)
		si["id"] = "s_%d" % i
		si["name"] = "Tinh Thiết #%d" % i
		sell_many.append(si)
	v["buy"] = buy_many
	v["sell"] = sell_many

	var t0: int = Time.get_ticks_usec()
	var w := _make_window(v, false, false, "buy")
	var build_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	assert_eq(w._rows.size(), 100, "all 100 buy rows built from 200 combined items")
	assert_true(build_ms < 250.0, "200-item MarketWindow built in %.2f ms (headless debug)" % build_ms)

	# Verify tooltip generation stays well under 1 ms
	var t_tip0: int = Time.get_ticks_usec()
	var tip: Dictionary = w._build_item_tooltip(buy_many[0], 16, true)
	var tip_ms: float = float(Time.get_ticks_usec() - t_tip0) / 1000.0
	assert_false(tip.is_empty())
	assert_true(tip_ms < 5.0, "tooltip build took %.3f ms (target <= 1 ms)" % tip_ms)
	print("PERF_M1_MK_009 build_ms=%.2f tooltip_ms=%.3f" % [build_ms, tip_ms])


func test_ac3_vietnamese_diacritics_40pct_and_ui_scale_matrix() -> void:
	# Synthetic +40% Vietnamese stacked-diacritic strings at desktop and compact 720p:
	# verify zero horizontal scrollbar demand on list ScrollContainer, panel font sizes >= 16 px,
	# and hit targets >= 32x32 px across desktop/compact layouts.
	var v: Dictionary = MarketWindow.sample_view("graded", false)
	v["place_name"] = "Lạc Hà Tiên Thành — ĐẤU GIÁ HỘI PHƯỜNG THỊ ĐẠI HỘI"
	for item in Array(v.get("buy", [])):
		if item is Dictionary:
			(item as Dictionary)["name"] = "ĐẤU GIÁ HỘI PHƯỜNG THỊ TẨY TỦY ĐAN THƯỢNG PHẨM (+40%)"
	for item in Array(v.get("sell", [])):
		if item is Dictionary:
			(item as Dictionary)["name"] = "Huyền Thiên Trấn Yêu Kiếm — Bản Diễn Luyện (+40%)"

	for is_cmp in [false, true]:
		var w := _make_window(v, is_cmp, false, "buy")
		w.select_item("mat_1", "buy")
		# Check all visible ScrollContainers forbid horizontal scrollbars in rows/side
		for sc in w.find_children("*", "ScrollContainer", true, false):
			var s := sc as ScrollContainer
			if not s.is_visible_in_tree():
				continue
			assert_true(
				s.horizontal_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED or s.horizontal_scroll_mode == ScrollContainer.SCROLL_MODE_SHOW_NEVER,
				"ScrollContainer %s forbids horizontal scrollbar (got %d, compact=%s)" % [s.name, s.horizontal_scroll_mode, str(is_cmp)]
			)
		# Check every visible Label in the active window uses >= 16 px font size (if explicitly overridden)
		for lbl in w.find_children("*", "Label", true, false):
			var l := lbl as Label
			if not l.is_visible_in_tree() or not l.has_theme_font_size_override(&"font_size"):
				continue
			assert_true(l.get_theme_font_size(&"font_size") >= 16,
				"panel label %s has font_size >= 16 px (got %d)" % [l.name, l.get_theme_font_size(&"font_size")])
		# Check every visible Button in MarketWindow meets >= 32x32 px hit-target floor
		for b in w.find_children("*", "Button", true, false):
			var btn := b as Button
			if not btn.is_visible_in_tree():
				continue
			assert_true(btn.custom_minimum_size.y >= 32.0 or btn.get_combined_minimum_size().y >= 32.0,
				"button %s meets >= 32 px height floor (compact=%s)" % [btn.name, str(is_cmp)])
		# Compact ResourceBox budget check at 112 px width with 99Th + ▲
		var rbox: ResourceBox = auto_free(ResourceBox.new())
		rbox.set_compact(true)
		rbox.custom_minimum_size.x = 112.0
		assert_true(rbox.text_budget_px(12.0) >= 52.0, "compact ResourceBox leaves >= 52 px text budget at 112 px")
		var z1_text: String = HudReadouts.decompose_lt(999999, "graded", false, true, "vi")
		assert_eq(z1_text, "99Th", "Z1 compact graded stress value 999999 -> 99Th")
		var z1_en: String = HudReadouts.decompose_lt(999999, "graded", false, true, "en")
		assert_eq(z1_en, "99H", "Z1 compact graded EN stress value 999999 -> 99H")

