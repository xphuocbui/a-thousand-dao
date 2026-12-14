extends DaoTestSuite
## Wave 3 Lane W3-C unit test suite (`auction_house.gd`, `barter_window.gd`,
## `economy_window.gd`, `market_window.gd`):
## 1. BarterWindow canonical `wtp_mult` fix (replacing 1.00x bug) + 2-tier progressive
##    ItemCardView disclosure (2 inline pills on rows, full build_compare in inspector & tooltip).
## 2. AuctionHouse revival & drama UI: +15%/+30% Jump Bids, Proxy Max Auto-Bid, venue
##    specialty_categories pills, Vật Hoa Thị sealed_screen masking (preserving Your own & feud
##    indicators), returning_unsold badge, spite_bid highlights, and 2-tier ItemCardView.
## 3. MarketWindow Hắc Thị Shadow Desk (Ám Quầy) tab (hubs 42/35/1064, embargo bypass,
##    buy_shadow_lot / fence_shadow_item) + chronic_shortage & war_severed_links banners/badges.
## 4. EconomyWindow Goods Dossier realized_net_margin + "Needed for My Crafts" filter chip,
##    class_details rich tooltips, Codex P3-03 market_initialized Season 0 link reset fix,
##    Codex P2-09 3-indicator feasibility split on Auctions & Tournaments, and Great Wonders
##    Locate on Map / Inspect, funding_eta_seasons, and golden Pinned Priority badge.


static func _assert_no_builtin_tips(suite: DaoTestSuite, root: Node) -> void:
	for c in root.find_children("*", "Control", true, false):
		var ctrl: Control = c as Control
		suite.assert_eq(ctrl.tooltip_text, "", "ADR-0005: Control %s must not use tooltip_text" % ctrl.name)


static func _collect_label_text(root: Node) -> String:
	var parts: PackedStringArray = PackedStringArray()
	for c in root.find_children("*", "Label", true, false):
		parts.append((c as Label).text)
	for r in root.find_children("*", "RichTextLabel", true, false):
		parts.append((r as RichTextLabel).get_parsed_text())
	return "\n".join(parts)


static func _make_sample_compare_card(item_name: String, delta_pwr: float = 42.0, before_pwr: float = 200.0) -> Dictionary:
	return {
		"header": {
			"name": item_name,
			"subtitle": "Thượng phẩm · Pháp bảo",
			"rarity": 4,
			"slot": "Extra",
		},
		"hero": {"label": "Phòng thủ", "value": "180"},
		"compare": {
			"against_slot": "extra",
			"against_name": "Cũ Hộ Ấn",
			"has_build_context": true,
			"matched_art_count": 2,
			"equipped_matched_art_count": 1,
			"delta_power": delta_pwr,
			"before_power": before_pwr,
			"deltas": [{"label": "Phòng thủ", "delta": "+170", "better": true}],
		},
		"mods": ["+15% Phòng thủ"],
		"set": {"name": "Huyền Vũ Ấn Bộ", "worn": 1, "total": 3, "pieces": [], "bonuses": []},
		"notes": [],
	}


func test_barter_wtp_mult_fix_and_two_tier_progressive_item_card() -> void:
	var v: Dictionary = BarterWindow.sample_view("plain", false, 18)
	var p_items: Array = Array(v.get("player_items", []))
	var p0: Dictionary = p_items[0] as Dictionary
	p0["delta_power_pct"] = 18.5
	p0["set_progress"] = "1/3"
	p0["matched_arts_count"] = 2
	p0["stage1_fit"] = "usable_fit"
	p0["wtp_mult"] = 1.24
	p0["card"] = _make_sample_compare_card(str(p0.get("name", "")), 37.0, 200.0)

	var p1: Dictionary = p_items[1] as Dictionary
	p1["stage1_fit"] = "collector"
	p1["wtp_mult"] = 0.80

	var n_items: Array = Array(v.get("npc_items", []))
	var n0: Dictionary = n_items[0] as Dictionary
	n0["delta_power_pct"] = 21.0
	n0["set_progress"] = "1/3"
	n0["matched_arts_count"] = 2
	n0["stage1_fit"] = "usable_fit"
	n0["wtp_mult"] = 1.25
	n0["card"] = _make_sample_compare_card(str(n0.get("name", "")), 42.0, 200.0)

	var bw: BarterWindow = auto_free(BarterWindow.new())
	bw.cfg = game_data().file("ui_windows")
	add_child(bw)
	bw.show_view(v, "tier2", false)

	# Tier-1 compact row pills: Power/Set pill + Stage-1 Fit & wtp_mult pill
	var pwr_pill: Control = bw.find_child("BarterPowerPill_n_mirror_1", true, false) as Control
	var fit_pill: Control = bw.find_child("BarterFitPill_n_mirror_1", true, false) as Control
	assert_true(pwr_pill != null, "Tier-2 row renders Power/Set inline pill")
	assert_true(fit_pill != null, "Tier-2 row renders Stage-1 fit + wtp_mult inline pill")
	var pwr_txt: String = _collect_label_text(pwr_pill)
	assert_true(pwr_txt.contains("21.0%") and pwr_txt.contains("1/3"), "Power/Set pill shows delta_power_pct and set_progress: %s" % pwr_txt)
	var fit_txt: String = _collect_label_text(fit_pill)
	assert_true(fit_txt.contains("1.25"), "Fit pill shows canonical wtp_mult: %s" % fit_txt)

	var col_pill: Control = bw.find_child("BarterFitPill_p_elixir_1", true, false) as Control
	assert_true(col_pill != null and _collect_label_text(col_pill).contains("0.80"), "Collector item shows 0.80x wtp_mult pill")

	# Canonical wtp_mult fix on appraisal (replaces 1.00x bug when mult_total absent)
	bw.toggle_player_item("p_sword_1")
	bw.toggle_npc_item("n_mirror_1")
	var ap: Dictionary = Dictionary(v.get("sample_appraisal", {})).duplicate(true)
	var ap_p0: Dictionary = (Array(ap["player_items"])[0] as Dictionary)
	ap_p0.erase("mult_total")
	ap_p0["wtp_mult"] = 1.28
	bw.apply_appraisal(ap)

	var p_card_btn: Control = bw.find_child("BarterPlayerCard_p_sword_1", true, false) as Control
	assert_true(p_card_btn != null, "player card rendered")
	var p_card_txt: String = _collect_label_text(p_card_btn)
	assert_true(p_card_txt.contains("1.28"), "appraised player row reads canonical wtp_mult (1.28x, NOT 1.00x): %s" % p_card_txt)
	assert_false(p_card_txt.contains("1.00×"), "1.00x mult_total bug is eliminated")

	# Legacy fallback: mult_total still works when wtp_mult is absent
	ap_p0.erase("wtp_mult")
	ap_p0["mult_total"] = 1.14
	bw.apply_appraisal(ap)
	assert_true(_collect_label_text(bw.find_child("BarterPlayerCard_p_sword_1", true, false)).contains("1.14"), "legacy mult_total fallback works safely")

	# Tier-2 Progressive Disclosure: Selected-Item Inspector + TooltipLayer item_card
	var insp: Control = bw.find_child("BarterSelectedInspector", true, false) as Control
	assert_true(insp != null, "Selected-Item Inspector renders when item with card is selected")
	assert_true(insp.find_child("CompareSection", true, false) != null, "Selected-Item Inspector renders ItemCardView.build_compare()")
	var npc_card_btn: Control = bw.find_child("BarterNpcCard_n_mirror_1", true, false) as Control
	var tip_d: Dictionary = Dictionary(npc_card_btn.get_meta(TooltipLayer.META, {}))
	assert_true(tip_d.get("item_card") is Dictionary and not (tip_d["item_card"] as Dictionary).is_empty(), "Hover TooltipLayer attaches full item_card with compare")
	_assert_no_builtin_tips(self, bw)


func test_auction_house_revival_jump_proxy_sealed_screen_returning_spite_and_two_tier_cards() -> void:
	var v: Dictionary = AuctionHouse.sample_view("live", "plain")
	v["specialty_categories"] = ["artifact", "phu_bao"]
	v["sealed_screen"] = true
	v["spite_bid"] = true
	v["bid_quotes"] = {
		"min_next_bid": 6615,
		"jump_bid_15": 7245,
		"jump_bid_30": 8190,
		"can_jump_15": true,
		"can_jump_30": true,
		"proxy_max_bid": 9000,
		"proxy_min_bid": 6615,
		"proxy_max_affordable": 12261,
		"proxy_active": false,
		"can_set_proxy": true,
	}
	var lots: Array = Array(v.get("lots", []))
	var lot0: Dictionary = lots[0] as Dictionary
	lot0["returning_unsold"] = true
	lot0["returning_reserve_note"] = "Returning unsold lot (reduced 80% reserve)"
	lot0["delta_power_pct"] = 24.5
	lot0["set_progress"] = "2/3"
	lot0["stage1_fit"] = "usable_fit"
	lot0["wtp_mult"] = 1.18
	lot0["card"] = _make_sample_compare_card(str(lot0.get("name", "")), 49.0, 200.0)

	var ls: Dictionary = v["live_state"] as Dictionary
	ls["sealed_screen"] = true
	ls["spite_bid"] = true
	ls["last_bid_is_spite"] = true
	ls["spite_bid_count"] = 1
	ls["has_feud_rival"] = true
	var b0: Dictionary = (Array(ls["bidders"])[0] as Dictionary)
	b0["name"] = "Huyết Thù Địch"
	b0["has_player_feud"] = true
	b0["spite_bid"] = true
	ls["log"] = [
		{"bidder_id": "player", "amount": 6000, "spite_bid": false},
		{"bidder_id": str(b0["npc_id"]), "amount": 6300, "spite_bid": true},
	]

	var ah: AuctionHouse = auto_free(AuctionHouse.new())
	ah.cfg = game_data().file("ui_windows")
	ah.reduced_motion = true
	add_child(ah)
	var actions: Array = []
	ah.action_requested.connect(func(act: String, args: Array): actions.append([act, args]))
	ah.show_view(v, "", false)

	# 1. Header specialty pills & Sealed Screen badge
	assert_true(ah.find_child("SpecialtyPill_artifact", true, false) != null, "artifact specialty pill in header")
	assert_true(ah.find_child("SpecialtyPill_phu_bao", true, false) != null, "phu_bao specialty pill in header")
	assert_true(ah.find_child("SealedScreenHeaderBadge", true, false) != null, "sealed_screen badge in header")

	# 2. Returning lot badge & 2-tier ItemCardView (inline pills + CompareSection + tooltip item_card)
	assert_true(ah.find_child("LotReturningBadge", true, false) != null, "Returning Lower Reserve badge on current lot")
	assert_true(ah.find_child("ManifestReturningBadge_1", true, false) != null, "Returning badge on manifest lot row")
	assert_true(ah.find_child("CurrentLotPowerPill", true, false) != null, "Current lot inline Power/Set pill")
	assert_true(ah.find_child("CurrentLotFitPill", true, false) != null, "Current lot inline Stage-1 Fit pill")
	assert_true(ah.find_child("CurrentLotItemCardScroll", true, false) != null, "Current lot PoE2 ItemCardView inspector")
	assert_true(ah.find_child("CompareSection", true, false) != null, "Current lot inspector renders ItemCardView.build_compare()")
	var lot_stop: Control = ah.find_child("LotCardTipStop", true, false) as Control
	var lot_tip: Dictionary = Dictionary(lot_stop.get_meta(TooltipLayer.META, {}))
	assert_true(lot_tip.get("item_card") is Dictionary and not (lot_tip["item_card"] as Dictionary).is_empty(), "Lot tooltip carries item_card")

	# 3. Sealed Screen masking: real rival name masked, feud & spite badges legible, player unmasked
	var rival_row: Control = ah.find_child("RivalBidder_" + str(b0["npc_id"]), true, false) as Control
	assert_true(rival_row != null, "rival bidder row rendered")
	var rival_txt: String = _collect_label_text(rival_row)
	assert_false(rival_txt.contains("Huyết Thù Địch"), "sealed_screen masks real rival name behind silk screen: %s" % rival_txt)
	assert_true(rival_txt.contains("Silk Screen #1") or rival_txt.contains("Màn Lụa #1"), "sealed_screen displays silk-screen moniker: %s" % rival_txt)
	assert_true(ah.find_child("FeudRivalBadge_" + str(b0["npc_id"]), true, false) != null, "revealed feud badge stays legible under sealed_screen")
	assert_true(ah.find_child("RivalSpiteBidBadge_" + str(b0["npc_id"]), true, false) != null, "Rival Spite Bid! badge rendered on rival row")
	assert_true(ah.find_child("SpiteBidAlertBanner", true, false) != null, "Rival Spite Bid! alert banner rendered in bidding console")
	assert_true(ah.find_child("SpiteLogRow_1", true, false) != null, "Rival Spite Bid! log row highlighted")

	# 4. Jump Bid +15%, Jump Bid +30%, and Proxy Max Auto-Bid controls & action emissions
	var j15_btn: Button = ah.find_child("JumpBid15Btn", true, false) as Button
	var j30_btn: Button = ah.find_child("JumpBid30Btn", true, false) as Button
	var pxy_btn: Button = ah.find_child("ProxyBidBtn", true, false) as Button
	var pxy_spin: SpinBox = ah.find_child("ProxyBidSpin", true, false) as SpinBox
	assert_true(j15_btn != null and not j15_btn.disabled, "+15% Jump Bid button enabled")
	assert_true(j30_btn != null and not j30_btn.disabled, "+30% Jump Bid button enabled")
	assert_true(pxy_btn != null and not pxy_btn.disabled and pxy_spin != null, "Proxy Max Auto-Bid controls enabled")
	# Codex NEW-P3-01: when proxy_active == false and proxy_max_bid > 0 (exhausted/outbid ceiling),
	# never show ProxyActiveBadge; render ProxyOutbidBadge instead.
	assert_true(ah.find_child("ProxyActiveBadge", true, false) == null, "ProxyActiveBadge hidden when proxy_active == false")
	assert_true(ah.find_child("ProxyOutbidBadge", true, false) != null, "ProxyOutbidBadge shown for exhausted/outbid proxy ceiling")

	j15_btn.pressed.emit()
	j30_btn.pressed.emit()
	pxy_spin.value = 9500
	pxy_btn.pressed.emit()
	assert_eq(actions[0], ["auction_jump_bid", [str(v["id"]), 0.15]], "+15% Jump Bid emits auction_jump_bid(id, 0.15)")
	assert_eq(actions[1], ["auction_jump_bid", [str(v["id"]), 0.30]], "+30% Jump Bid emits auction_jump_bid(id, 0.30)")
	assert_eq(actions[2], ["auction_proxy_bid", [str(v["id"]), 9500]], "Proxy Max emits auction_proxy_bid(id, 9500)")

	# When proxy_active == true, ProxyActiveBadge renders and ProxyOutbidBadge hides.
	var v_active: Dictionary = v.duplicate(true)
	(v_active["bid_quotes"] as Dictionary)["proxy_active"] = true
	ah.show_view(v_active, "", false)
	assert_true(ah.find_child("ProxyActiveBadge", true, false) != null, "ProxyActiveBadge shown when proxy_active == true")
	assert_true(ah.find_child("ProxyOutbidBadge", true, false) == null, "ProxyOutbidBadge hidden when proxy_active == true")

	# Strictly <= 1 primary gold CommitButton
	var commit_cnt: int = 0
	for b in ah.find_children("*", "Button", true, false):
		if (b as Button).visible and (b as Button).theme_type_variation == &"CommitButton":
			commit_cnt += 1
	assert_true(commit_cnt <= 1, "AuctionHouse stays strictly <= 1 CommitButton (found %d)" % commit_cnt)
	_assert_no_builtin_tips(self, ah)


func test_market_window_shadow_desk_embargo_bypass_and_disruption_badges() -> void:
	# Hub 42 under Sect Embargo with active Shadow Desk + chronic shortage + war-severed links
	var v: Dictionary = MarketWindow.sample_view("plain", true)
	v["chronic_shortages"] = ["herb1"]
	v["chronic_shortage"] = true
	v["war_severed_links"] = [{"other_market_id": "mk:war", "other_region_name": "Chiến Vực"}]
	if not Array(v["buy"]).is_empty():
		(Array(v["buy"])[0] as Dictionary)["chronic_shortage"] = true
	v["shadow_desk"] = {
		"ok": true,
		"has_shadow_desk": true,
		"access_ok": true,
		"embargo_bypassed": true,
		"hub_id": "da_vu_hac_thi",
		"hub_name": "Dạ Vũ Hắc Thị",
		"hub_lore": "Chợ đêm ẩn mình dưới màn mưa Thu Trì Thành, bất chấp phong tỏa của tông môn.",
		"opening_condition": "Mở cửa mỗi đêm mưa không cần thông hành.",
		"markup_mult": 1.35,
		"fence_buyback_mult": 0.72,
		"scandal_risk": 0.18,
		"player_thien_xu_heat": 2,
		"player_stones": 12000,
		"contraband_tags": ["forbidden_manual", "stolen_relic"],
		"showcase_lots": [
			{
				"lot_id": "shadow_lot_1",
				"id": "it_shadow_1",
				"item_id": "it_shadow_1",
				"name": "Huyết Sát Tàn Quyển",
				"kind": "cong_phap",
				"rarity": 4,
				"tier": 3,
				"qty": 1,
				"v_appraised": 4000,
				"markup_mult": 1.35,
				"price": 5400,
				"scandal_risk": 0.18,
				"contraband_tag": "forbidden_manual",
				"can_afford": true,
				"fits_cargo": true,
				"weight_unit": 2,
				"card": _make_sample_compare_card("Huyết Sát Tàn Quyển"),
			}
		],
		"fence_candidates": [
			{
				"id": "it_hot_1",
				"name": "Trộm Ấn Pháp Bảo",
				"kind": "artifact",
				"rarity": 3,
				"tier": 2,
				"qty": 1,
				"ok": true,
				"v_appraised": 2000,
				"fence_buyback_mult": 0.72,
				"offer_raw": 1440,
				"capped_offer": 1440,
				"is_capped": false,
				"shortfall": 0,
				"scandal_risk": 0.18,
				"is_natal": false,
				"is_forbidden": true,
				"weight_unit": 3,
			}
		],
	}

	var mw: MarketWindow = auto_free(MarketWindow.new())
	mw.cfg = game_data().file("ui_windows")
	add_child(mw)
	var actions: Array = []
	mw.action_requested.connect(func(act: String, args: Array): actions.append([act, args]))
	mw.show_view(v, "buy", false)

	# Chronic shortage & War-severed banners + Shadow tab present
	assert_true(mw.find_child("ChronicShortageBanner", true, false) != null, "ChronicShortageBanner displayed")
	assert_true(mw.find_child("WarSeveredLinksBanner", true, false) != null, "WarSeveredLinksBanner displayed")
	assert_true(mw.find_child("Tab_shadow", true, false) != null, "Shadow Desk tab visible when has_shadow_desk == true")

	# Switch to Shadow Desk tab under regular market embargo
	mw.set_tab("shadow")
	assert_eq(mw.active_tab(), "shadow", "switched to Shadow Desk tab")
	assert_true(mw.find_child("ShadowDeskHeader", true, false) != null, "ShadowDeskHeader rendered")
	assert_true(mw.find_child("ShadowDeskLore", true, false) != null, "ShadowDeskLore rendered")
	assert_true(mw.find_child("ShadowMarkupPill", true, false) != null, "markup_mult pill rendered")
	assert_true(mw.find_child("ShadowFenceRatePill", true, false) != null, "fence_buyback_mult pill rendered")
	assert_true(mw.find_child("ShadowScandalPill", true, false) != null, "scandal_risk pill rendered")
	assert_true(mw.find_child("ShadowHeatPill", true, false) != null, "player_thien_xu_heat pill rendered")
	assert_true(mw.find_child("ShadowEmbargoBypassPill", true, false) != null, "embargo bypass pill rendered")
	assert_true(mw.find_child("ShadowTag_forbidden_manual", true, false) != null, "contraband_tags pill rendered")

	# Buy illicit shadow lot works even though regular market is embargoed!
	var buy_btn: Button = mw.find_child("BuyShadowLotBtn", true, false) as Button
	assert_true(buy_btn != null and not buy_btn.disabled, "BuyShadowLotBtn enabled under regular embargo")
	buy_btn.pressed.emit()
	assert_eq(actions[-1], ["buy_shadow_lot", ["shadow_lot_1"]], "BuyShadowLotBtn emits buy_shadow_lot(lot_id)")

	# Select fence candidate & emit fence_shadow_item
	mw.select_item("it_hot_1", "shadow_fence")
	var fence_btn: Button = mw.find_child("FenceShadowItemBtn", true, false) as Button
	assert_true(fence_btn != null and not fence_btn.disabled, "FenceShadowItemBtn enabled under regular embargo")
	fence_btn.pressed.emit()
	assert_eq(actions[-1], ["fence_shadow_item", ["it_hot_1"]], "FenceShadowItemBtn emits fence_shadow_item(item_id)")

	# Compact mode sticky chrome still <= 110 px with 5th tab
	var mw_cmp: MarketWindow = auto_free(MarketWindow.new())
	mw_cmp.cfg = game_data().file("ui_windows")
	mw_cmp.compact = true
	add_child(mw_cmp)
	mw_cmp.show_view(v, "shadow", false)
	assert_true(mw_cmp.sticky_chrome_height() <= 110.0, "compact MarketWindow with Shadow tab keeps sticky chrome <= 110 px")

	# Non-hub hides Shadow Desk tab cleanly
	var v_plain: Dictionary = MarketWindow.sample_view("plain", false)
	v_plain["shadow_desk"] = {"ok": false, "has_shadow_desk": false}
	var mw_plain: MarketWindow = auto_free(MarketWindow.new())
	mw_plain.cfg = game_data().file("ui_windows")
	add_child(mw_plain)
	mw_plain.show_view(v_plain, "buy", false)
	assert_true(mw_plain.find_child("Tab_shadow", true, false) == null, "Shadow Desk tab hidden when has_shadow_desk == false")
	_assert_no_builtin_tips(self, mw)


func test_economy_window_net_margin_crafts_filter_class_tooltips_link_reset_feasibility_and_wonders() -> void:
	var sv: Dictionary = EconomyWindow.sample_view()
	sv["season"] = 0
	sv["market_initialized"] = true
	# Configure goods with Wave 2 realized_net_margin + needed_for_player_crafts
	var goods: Array = Array(sv["goods"])
	var g0: Dictionary = goods[0] as Dictionary  # ngung_khi_thao
	g0["realized_net_margin"] = 24.5
	g0["realized_net_margin_pct"] = 24.5
	g0["realized_net_profitable"] = true
	g0["realized_executable"] = true
	g0["realized_net_profit"] = 340
	g0["needed_for_player_crafts"] = true
	var g1: Dictionary = goods[1] as Dictionary  # xich_dong (fake gross spread eaten by tariffs -> 0 net)
	g1["realized_net_margin"] = 0.0
	g1["realized_net_margin_pct"] = 0.0
	g1["realized_net_profitable"] = false
	g1["realized_executable"] = false
	g1["realized_net_profit"] = 0
	g1["needed_for_player_crafts"] = false

	# Configure market 0 with rich class_details, chronic_shortages, war_severed_links, and zero-flow link
	var mk0: Dictionary = Array(sv["markets"])[0] as Dictionary
	mk0["chronic_shortages"] = ["herb1"]
	mk0["war_severed_links"] = [{"other_market_id": "mk:war", "other_region_name": "Chiến Vực"}]
	mk0["war_severed_count"] = 1
	mk0["class_details"] = {
		"herb1": {
			"price_mult": 2.0,
			"cover": 0.45,
			"demand": 120.0,
			"supply": 60.0,
			"shortage": 30.0,
			"net_trade": 13.0,
			"p_min": 0.5,
			"p_max": 2.0,
			"shortage_streak": 4,
			"chronic_shortage": true,
			"war_severed_links": 1,
		}
	}
	((mk0["links"] as Array)[0] as Dictionary)["flow_lt"] = 0.0

	# Enrich with Continental Auctions (embargoed + late), Evergreen Tournament (expelled), and Great Wonders (pinned + funding ETA)
	sv = EconomyWindow.enrich_from_wave_b(
		sv,
		{},
		{
			"open_count": 0,
			"announced_count": 2,
			"auctions": [
				{
					"id": "auc_emb",
					"place_id": "p_emb",
					"venue": "Bế Thành",
					"region_name": "Trung Vực",
					"status": "announced",
					"seasons_until_open": 2,
					"seasons_remaining": 2,
					"travel_seasons": 0.4,
					"arrival_seasons": 1,
					"travel_feasible": true,
					"travel_reachable": true,
					"admission_ok": false,
					"admission_blocker": "market_embargoed",
					"window_ok": true,
					"is_here": false,
					"watched": false,
					"lot_count": 3,
					"featured_lot_names": ["Linh Bảo A"],
					"can_attend": false,
				},
				{
					"id": "auc_late",
					"place_id": "p_far",
					"venue": "Viễn Thành",
					"region_name": "Nam Vực",
					"status": "announced",
					"seasons_until_open": 1,
					"seasons_remaining": 1,
					"travel_seasons": 1.8,
					"arrival_seasons": 3,
					"travel_feasible": true,
					"travel_reachable": true,
					"admission_ok": true,
					"admission_blocker": "",
					"window_ok": false,
					"is_here": false,
					"watched": false,
					"lot_count": 2,
					"featured_lot_names": ["Linh Bảo B"],
					"can_attend": false,
				},
			],
			"evergreen_tournament": {
				"ok": true,
				"has_tournament": true,
				"place_id": "p_host",
				"place_name": "Thù Thành",
				"host_sect_name": "Địch Ý Tông",
				"incumbent_name": "Đương Kim Quán Quân",
				"is_here": false,
				"travel_feasible": true,
				"travel_seasons": 0.4,
				"arrival_seasons": 1,
				"admission_ok": false,
				"admission_blocker": "expelled",
				"window_ok": true,
				"seasons_remaining": 2,
				"can_enter": false,
				"tournament": {"status": "announced", "player_challenged": false},
			},
		},
		{
			"ok": true,
			"total": 2,
			"completed_count": 0,
			"active_work_count": 2,
			"patron_count": 1,
			"pinned_wonder_id": "p_pin",
			"wonders": [
				{
					"place_id": "p_pin",
					"name": "Linh Mạch Cứ",
					"place_name": "Kỳ Thành",
					"region_name": "Kỳ Vực",
					"holder_name": "Kỳ Quan Tông",
					"stage": 1,
					"max_stages": 3,
					"refinement": 0,
					"work_phase": "funding",
					"progress_pct": 37.5,
					"rem_lt": 12500,
					"projected_annual_investment": 8000,
					"funding_eta_seasons": 7,
					"is_pinned_priority": true,
					"is_patron": true,
					"perk_active": false,
					"perk_name": "",
					"travel_seasons": 0.0,
				},
				{
					"place_id": "p_bld",
					"name": "Tụ Linh Đại Trận",
					"place_name": "Kiến Thành",
					"region_name": "Kỳ Vực",
					"holder_name": "Kỳ Quan Tông",
					"stage": 1,
					"max_stages": 3,
					"refinement": 0,
					"work_phase": "building",
					"seasons_left": 3,
					"progress_pct": 100.0,
					"funding_eta_seasons": 0,
					"is_pinned_priority": false,
					"is_patron": false,
					"perk_active": false,
					"perk_name": "",
					"travel_seasons": 1.2,
				},
			],
		},
		[]
	)

	var ew: EconomyWindow = auto_free(EconomyWindow.new())
	add_child(ew)
	var opens: Array = []
	var actions: Array = []
	ew.open_requested.connect(func(k: String, sub: String, sec: String): opens.append([k, sub, sec]))
	ew.action_requested.connect(func(act: String, args: Array): actions.append([act, args]))
	ew.show_view(sv, "goods", false)

	# 1. Needed for My Crafts filter chip
	assert_true(ew.find_child("NeededCraftsToggle", true, false) != null, "Needed for My Crafts filter chip rendered")
	ew.set_needed_for_crafts_only(true)
	assert_eq(ew.visible_good_ids(), [str(g0["id"])], "NeededCraftsToggle filters strictly on needed_for_player_crafts")
	ew.set_needed_for_crafts_only(false)

	# 2. Goods Dossier Realized Net Margin (profitable vs fake gross spread)
	ew.select_good(str(g0["id"]))
	var well_prof: Control = ew.find_child("DossierNetArbitrageWell", true, false) as Control
	assert_true(well_prof != null and _collect_label_text(well_prof).contains("24.5%"), "Profitable good displays realized_net_margin_pct (+24.5%)")
	ew.select_good(str(g1["id"]))
	var well_zero: Control = ew.find_child("DossierNetArbitrageWell", true, false) as Control
	assert_true(well_zero != null and _collect_label_text(well_zero).contains("0%"), "Fake gross spread eaten by tariffs displays 0% Net (never fake gross %)")

	# 3. Class-price pill rich tooltip & Codex P3-03 Season 0 market_initialized link fix
	ew.set_tab("markets")
	var cls_pill: Control = ew.find_child("ClassPrice_herb1", true, false) as Control
	assert_true(cls_pill != null, "ClassPrice_herb1 rendered")
	var cls_tip: Dictionary = Dictionary(cls_pill.get_meta(TooltipLayer.META, {}))
	var cls_lines: String = "\n".join(Array(cls_tip.get("lines", [])))
	assert_true(cls_lines.contains("0.45"), "class tooltip exposes cover")
	assert_true(cls_lines.contains("120") and cls_lines.contains("60"), "class tooltip exposes demand & supply")
	assert_true(cls_lines.contains("30"), "class tooltip exposes shortage")
	assert_true(cls_lines.contains("13"), "class tooltip exposes net_trade")
	assert_true(cls_lines.contains("0.50") and cls_lines.contains("2.00"), "class tooltip exposes p_min..p_max")
	assert_true(cls_lines.to_lower().contains("chronic") or cls_lines.to_lower().contains("kéo dài"), "class tooltip exposes chronic_shortage")
	assert_true(cls_lines.to_lower().contains("war") or cls_lines.to_lower().contains("chiến tranh"), "class tooltip exposes war_severed_links")

	var lk_btn: Button = ew.find_child("TradeLink_mk_1_mk_2", true, false) as Button
	assert_true(lk_btn != null, "TradeLink button rendered")
	assert_true(lk_btn.text.contains("No trade this season") or lk_btn.text.contains("Không có giao thương mùa này"),
		"Codex P3-03: Year 2+ Season 0 with market_initialized=true shows 'No trade this season': %s" % lk_btn.text)

	# Verify turn-0 (market_initialized == false) still shows turn-0 awaiting message
	var sv_t0: Dictionary = sv.duplicate(true)
	sv_t0["market_initialized"] = false
	ew.show_view(sv_t0, "markets", false)
	var lk_t0: Button = ew.find_child("TradeLink_mk_1_mk_2", true, false) as Button
	assert_false(lk_t0.text.contains("No trade this season"), "Turn 0 market_initialized=false keeps turn-0 awaiting state")

	# 4. Codex P2-09: 3 independent indicators on Continental Auctions + clickable Travel despite embargo/expiry
	ew.show_view(sv, "auctions", false)
	var emb_tr: Control = ew.find_child("AuctionEtaPill_auc_emb", true, false) as Control
	var emb_adm: Control = ew.find_child("AuctionAdmissionPill_auc_emb", true, false) as Control
	var emb_win: Control = ew.find_child("AuctionWindowPill_auc_emb", true, false) as Control
	assert_true(emb_tr != null and emb_adm != null and emb_win != null, "3 independent feasibility pills rendered on embargoed auction")
	assert_true(_collect_label_text(emb_adm).contains("Embargo") or _collect_label_text(emb_adm).contains("cấm vận"), "embargo blocker surfaced independently")
	var tr_emb_btn: Button = ew.find_child("TravelAuction_auc_emb", true, false) as Button
	assert_true(tr_emb_btn != null and not tr_emb_btn.disabled, "Travel remains clickable even when admission is embargoed")
	tr_emb_btn.pressed.emit()
	assert_eq(actions[-1], ["travel_place", ["p_emb"]], "Travel button emits travel_place")

	var late_win: Control = ew.find_child("AuctionWindowPill_auc_late", true, false) as Control
	assert_true(late_win != null and (_collect_label_text(late_win).contains("Expires") or _collect_label_text(late_win).contains("Trễ")), "window expiry surfaced independently")
	var tr_late_btn: Button = ew.find_child("TravelAuction_auc_late", true, false) as Button
	assert_true(tr_late_btn != null and not tr_late_btn.disabled, "Travel remains clickable even when window expires")

	# 5. Codex P2-09 3 independent indicators on Evergreen Tournament + Great Wonders Ledger
	ew.set_tab("wonders")
	var t_tr: Control = ew.find_child("TournamentTravelPill_0", true, false) as Control
	var t_adm: Control = ew.find_child("TournamentAdmissionPill_0", true, false) as Control
	var t_win: Control = ew.find_child("TournamentWindowPill_0", true, false) as Control
	assert_true(t_tr != null and t_adm != null and t_win != null, "3 independent feasibility pills rendered on Evergreen Tournament")
	assert_true(_collect_label_text(t_adm).contains("Expelled") or _collect_label_text(t_adm).contains("trục xuất"), "expelled blocker surfaced on tournament")
	var t_tr_btn: Button = ew.find_child("TravelCycleVenue_0", true, false) as Button
	assert_true(t_tr_btn != null and not t_tr_btn.disabled, "Tournament Travel remains clickable despite admission blocker")

	# Great Wonders: Locate on Map / Inspect, funding_eta_seasons, and golden Pinned Priority badge
	assert_true(ew.find_child("WonderPinnedBadge_p_pin", true, false) != null, "Golden Pinned Priority badge rendered for pinned wonder")
	assert_true(ew.find_child("WonderPinnedBadge_p_bld", true, false) == null, "Non-pinned wonder omits Pinned Priority badge")
	var eta_pin: Control = ew.find_child("WonderFundingEta_p_pin", true, false) as Control
	assert_true(eta_pin != null and _collect_label_text(eta_pin).contains("7"), "funding_eta_seasons (~7s) rendered for funding wonder")
	var loc_pin: Button = ew.find_child("LocateWonder_p_pin", true, false) as Button
	assert_true(loc_pin != null and not loc_pin.disabled, "Locate on Map / Inspect button rendered even when travel_seasons == 0")
	loc_pin.pressed.emit()
	assert_eq(opens[-1], ["place", "p_pin", ""], "Locate on Map / Inspect emits open_requested('place', place_id, '')")
	_assert_no_builtin_tips(self, ew)


func test_w3c_owned_windows_strict_adr0006_and_adr0005_compliance() -> void:
	const OWNED := [
		"res://src/ui/windows/auction_house.gd",
		"res://src/ui/windows/barter_window.gd",
		"res://src/ui/windows/economy_window.gd",
		"res://src/ui/windows/market_window.gd",
	]
	const _FrontendRule := preload("res://tests/unit/ui/ui_frontend_rule_test.gd")
	const _NoTips := preload("res://tests/unit/ui/ui_no_builtin_tooltips_test.gd")
	var allowed: Dictionary = _FrontendRule._allowlist()
	for p in OWNED:
		var src: String = FileAccess.get_file_as_string(p)
		var f_hits: Array = _FrontendRule.scan_ui_source(src, allowed, p)
		assert_true(f_hits.is_empty(), "ADR-0006 clean for %s: %s" % [p, "\n".join(f_hits)])
		var t_hits: Array = _NoTips.scan_source(src, p)
		assert_true(t_hits.is_empty(), "ADR-0005 clean for %s: %s" % [p, "\n".join(t_hits)])

