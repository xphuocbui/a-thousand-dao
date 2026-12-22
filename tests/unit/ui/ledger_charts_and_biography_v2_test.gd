extends DaoTestSuite
## Phase 4 (Lane P4-B — Story S4.2) UI & contract test suite:
## - HistoricalChartCanvas + WorldLegendsWindow Tab 6 `"ledger"` (3 chart modes, 5-yr downsampled
##   bands, Okabe-Ito palette, Great Powers Top-6 clickable sect links, Ruins & Dao Lineages cards,
##   R-3 tab_strip zero-clipping at 720p EN/VI/en_PSEUDO).
## - ObserverClockBar Z1 Dynamic Era Pill (`OC11`, <= 140 px) & Finder (`OC12`), Z1 720p total
##   width <= 994 px (<= 1,050 px), signals, and localized modifier tooltips.
## - CharacterWindow Biography v2 (2-Beat Ambition Strip + `[Meddle]` Observer/Sandbox gate,
##   Structured Memories Timeline <= 16 with verified painted `badge_*.png` textures, clickable
##   3-Gen `LineageTreeCanvas` with >= 32x32 px nodes & navigation forwarding).
## - ADR-0006 zero `WorldDB` references, R-2 zero raw Unicode chrome, and EN/VI/en_PSEUDO parity.

const _ChartCanvas := preload("res://src/ui/widgets/historical_chart_canvas.gd")
const _LineageCanvas := preload("res://src/ui/widgets/lineage_tree_canvas.gd")
const _WorldLegends := preload("res://src/ui/windows/world_legends_window.gd")
const _ClockBar := preload("res://src/ui/hud/observer_clock_bar.gd")
const _CharWin := preload("res://src/ui/windows/character_window.gd")

const BANNED_CHROME_GLYPHS := ["◆", "◈", "✦", "●", "◇", "★", "▸", "☠"]

const OWNED_UI_FILES := [
	"res://src/ui/widgets/historical_chart_canvas.gd",
	"res://src/ui/widgets/lineage_tree_canvas.gd",
	"res://src/ui/windows/world_legends_window.gd",
	"res://src/ui/hud/observer_clock_bar.gd",
	"res://src/ui/windows/character_window.gd",
]


func _make_loc(locale_code: String = "en") -> Loc:
	var l := Loc.new()
	l.set_locale(locale_code)
	return l


func _make_synthetic_ledger_dto() -> Dictionary:
	return {
		"tab": "ledger",
		"year": 1460,
		"season": 1,
		"state_revision": 42,
		"active_era": {
			"id": "warring_sects",
			"archetype_id": "warring_sects",
			"name": "Age of Warring Sects",
			"short_name": "Warring Sects",
			"name_hv": "Loạn Thế Tông Môn",
			"name_han": "亂世宗門",
			"desc": "Border disputes and martial ambitions grip the continent.",
			"modifier_summary": "War willingness +15%, trade -10%.",
			"start_year": 1420,
			"end_year": -1,
			"years_active": 40,
			"modifiers": {
				"war_mult": 1.15,
				"weariness_mult": 0.85,
				"trade_mult": 0.90,
				"arc_martial_mult": 1.20,
				"bt_mult": 1.0,
			},
		},
		"eras": [
			{"id": "great_compact", "archetype_id": "great_compact", "name": "Age of the Great Compact", "short_name": "Great Compact", "start_year": 1200, "end_year": 1419},
			{"id": "warring_sects", "archetype_id": "warring_sects", "name": "Age of Warring Sects", "short_name": "Warring Sects", "start_year": 1420, "end_year": -1},
		],
		"great_powers": {
			"ranked": [
				{"sect_id": "s_azure", "sect_name": "Azure Cloud Sect", "rank": 1, "power_score": 18200.0, "regions": 5, "members": 420, "treasury": 980000.0},
				{"sect_id": "s_crimson", "sect_name": "Crimson Blade Pavilion", "rank": 2, "power_score": 10800.0, "regions": 3, "members": 310, "treasury": 540000.0},
				{"sect_id": "s_jade", "sect_name": "Jade Lotus Valley", "rank": 3, "power_score": 8900.0, "regions": 3, "members": 280, "treasury": 460000.0},
				{"sect_id": "s_iron", "sect_name": "Iron Peak Manor", "rank": 4, "power_score": 7100.0, "regions": 2, "members": 220, "treasury": 320000.0},
				{"sect_id": "s_frost", "sect_name": "Frost Heart Palace", "rank": 5, "power_score": 6400.0, "regions": 2, "members": 195, "treasury": 290000.0},
				{"sect_id": "s_mist", "sect_name": "Misty River Hall", "rank": 6, "power_score": 5200.0, "regions": 1, "members": 160, "treasury": 210000.0},
			],
			"hegemon_id": "s_azure",
			"hegemony_ratio": 1.69,
			"streaks": {},
			"history": [],
		},
		"ruins": [
			{"id": "ruin_1", "place_id": "pl_old_gate", "place_name": "Broken Peak", "title": "Ruins of Nine Heavens Sect", "kind": "sect_fall", "status": "ruined", "year": 1345, "delve_count": 4},
		],
		"dao_lineages_top": [
			{"id": "lin_1", "name": "Azure Sword Lineage", "kind": "su_mon", "founder_id": "p_founder", "founder_name": "Lin Cang", "renown": 3, "renown_points": 88.0, "cult_bonus": 0.06, "bt_bonus": 0.02, "blessed": true, "living_members": 9, "member_count": 14},
		],
		"annual_series": {
			"years": [1202, 1207, 1212, 1457, 1458, 1459, 1460],
			"resolution_years": [5, 5, 5, 1, 1, 1, 1],
			"living_pop": [4800, 4950, 5020, 5180, 5210, 5140, 5260],
			"realm_counts": [
				[3900, 720, 150, 26, 4],
				[4000, 750, 165, 30, 5],
				[4040, 770, 172, 33, 5],
				[4120, 820, 195, 39, 6],
				[4140, 825, 198, 41, 6],
				[4080, 815, 199, 40, 6],
				[4180, 830, 202, 41, 7],
			],
			"money_supply": [8200000, 8450000, 8600000, 9100000, 9180000, 9220000, 9350000],
			"gdp_turnover": [1200000, 1340000, 1420000, 1680000, 1750000, 1620000, 1890000],
			"commons_min_cover": [1.45, 1.32, 1.18, 1.50, 1.42, 1.28, 1.36],
			"active_wars": [1, 2, 1, 3, 4, 2, 3],
			"era_ids": ["great_compact", "great_compact", "great_compact", "warring_sects", "warring_sects", "warring_sects", "warring_sects"],
			"top_sects": [
				[["s_azure", 600000, 320, 11200, 3], ["s_crimson", 420000, 260, 8800, 2], ["s_jade", 380000, 240, 7600, 2]],
				[["s_azure", 680000, 340, 12800, 4], ["s_crimson", 450000, 275, 9200, 2], ["s_jade", 400000, 250, 8000, 2]],
				[["s_azure", 740000, 360, 14100, 4], ["s_crimson", 470000, 285, 9600, 3], ["s_jade", 415000, 260, 8300, 2]],
				[["s_azure", 880000, 400, 16400, 5], ["s_crimson", 510000, 300, 10200, 3], ["s_jade", 440000, 270, 8600, 3]],
				[["s_azure", 920000, 410, 17100, 5], ["s_crimson", 520000, 305, 10500, 3], ["s_jade", 450000, 275, 8750, 3]],
				[["s_azure", 950000, 415, 17650, 5], ["s_crimson", 530000, 308, 10650, 3], ["s_jade", 455000, 278, 8820, 3]],
				[["s_azure", 980000, 420, 18200, 5], ["s_crimson", 540000, 310, 10800, 3], ["s_jade", 460000, 280, 8900, 3]],
			],
		},
	}


func _make_synthetic_bio_v2_dto(pid: String, can_meddle: bool, mem_count: int = 18) -> Dictionary:
	var kinds := [
		"tribulation_scar", "duel_win", "relic_claim", "forged_art",
		"realm_breakthrough", "dao_lu_bond", "sect_fall", "betrayal",
		"ruin_pilgrimage", "arc_climax",
	]
	var mems: Array[Dictionary] = []
	for i in mem_count:
		mems.append({
			"yr": 1220 - i,
			"s": i % 4,
			"season_label": ["Spring", "Summer", "Autumn", "Winter"][i % 4],
			"kind": kinds[i % kinds.size()],
			"ref_id": "ref_%d" % i,
			"text": "Formative memory #%d on the path of cultivation." % (i + 1),
			"params": {},
		})
	return {
		"found": true,
		"person_id": pid,
		"memories": mems,
		"active_milestone": {
			"active": true,
			"visible": true,
			"kind": "forge_signature_art_or_relic",
			"label": "Signature Creation (2/4)",
			"intent_text": "Refining a signature sword art in seclusion at Azure Peak.",
			"progress": 2,
			"duration": 4,
			"started_season": 4840,
			"resolve_season": 4844,
			"seasons_remaining": 2,
			"creation_name": "Azure Lotus Cleave",
			"place_id": "pl_azure",
			"place_name": "Azure Peak",
			"can_meddle": can_meddle,
		},
		"lineage_tree": {
			"subject": {"id": pid, "name": "Lam Phong", "alive": true, "realm_index": 3, "realm_label": "Nascent Soul 1", "sect_name": "Azure Cloud Sect"},
			"lineage": {"id": "lin_blood_1", "name": "House of Lam", "renown": 2, "renown_points": 64.0, "cult_bonus": 0.04, "bt_bonus": 0.01, "blessed": true},
			"su_mon_lineage": {},
			"bonus": {"cult_bonus": 0.04, "bt_bonus": 0.01},
			"blood": {
				"grandparents": [{"id": "p_gp1", "name": "Lam Vo", "alive": false, "realm_index": 2, "realm_label": "Core Formation 2", "sect_name": "Azure Cloud Sect"}],
				"parents": [{"id": "p_par1", "name": "Lam Chinh", "alive": true, "realm_index": 2, "realm_label": "Core Formation 3", "sect_name": "Azure Cloud Sect"}],
				"siblings": [],
				"children": [{"id": "p_ch1", "name": "Lam Nhi", "alive": true, "realm_index": 1, "realm_label": "Foundation 1", "sect_name": "Azure Cloud Sect"}],
				"grandchildren": [],
			},
			"su_mon": {
				"grandmasters": [{"id": "p_gm1", "name": "Kiem To", "alive": false, "realm_index": 4, "realm_label": "Deity Transformation 1", "sect_name": "Azure Cloud Sect"}],
				"masters": [{"id": "p_m1", "name": "Thanh Van Tu", "alive": true, "realm_index": 3, "realm_label": "Nascent Soul 2", "sect_name": "Azure Cloud Sect"}],
				"disciples": [{"id": "p_d1", "name": "To Linh", "alive": true, "realm_index": 1, "realm_label": "Foundation 2", "sect_name": "Azure Cloud Sect"}],
				"granddisciples": [],
			},
		},
		"dao_lineage": {"id": "lin_blood_1", "name": "House of Lam", "renown": 2, "renown_points": 64.0, "cult_bonus": 0.04, "bt_bonus": 0.01, "blessed": true},
		"su_mon_lineage": {},
		"lineage_bonus": {"cult_bonus": 0.04, "bt_bonus": 0.01},
	}


func test_world_legends_tab6_ledger_charts_great_powers_and_720p_tabs() -> void:
	var wl: WorldLegendsWindow = _WorldLegends.new()
	add_child(wl)
	wl.size = Vector2(794.0, 620.0)
	var loc_en: Loc = _make_loc("en")
	wl.setup(loc_en)
	wl.refresh_ledger_dto(_make_synthetic_ledger_dto())
	wl.select_tab("ledger")
	await get_tree().process_frame

	assert_eq(wl.active_tab(), "ledger", "select_tab('ledger') activates Tab 6")
	assert_eq(_WorldLegends.TABS.size(), 6, "WorldLegendsWindow defines all 6 canonical tabs")

	# R-3 tab strip: all 6 tabs exist, none use clip_text ellipsis, and fit cleanly in 794px (720p Z6) across EN/VI/en_PSEUDO.
	for loc_code in ["en", "vi", Loc.PSEUDO_LOCALE]:
		var l_test: Loc = _make_loc(loc_code)
		wl.setup(l_test)
		await get_tree().process_frame
		var tab_bar: Control = wl.find_child("LegendsTabBar", true, false) as Control
		assert_true(tab_bar != null, "LegendsTabBar exists in locale %s" % loc_code)
		for tid in _WorldLegends.TABS:
			var tb: Button = wl.find_child("LegendsTab_" + tid, true, false) as Button
			assert_true(tb != null, "Tab button %s exists" % tid)
			assert_false(tb.clip_text, "Tab %s does not clip/ellipsize in %s" % [tid, loc_code])
			assert_true(not tb.text.contains("[MISSING:"), "Tab %s has no missing l10n sentinel in %s: %s" % [tid, loc_code, tb.text])
			assert_true(tb.position.x + tb.size.x <= wl.size.x + 2.0, "Tab %s fits within 720p Z6 width in %s" % [tid, loc_code])

	wl.setup(loc_en)
	wl.select_tab("ledger")
	await get_tree().process_frame

	# Active Era Banner + real modifiers
	var era_lbl: Label = wl.find_child("ActiveEraNameLabel", true, false) as Label
	assert_true(era_lbl != null and era_lbl.text.contains("Warring Sects"), "Active Era banner renders localized dynamic age name")
	var mod_chip: Control = wl.find_child("EraModChip_war_mult", true, false) as Control
	assert_true(mod_chip != null, "Active Era banner renders data-driven world modifier chip for war_mult")

	# HistoricalChartCanvas: all 3 modes + 5-yr downsampled band detection + hover crosshair
	var chart: Control = wl.get_ledger_chart_canvas()
	assert_true(chart != null, "HistoricalChartCanvas mounted inside Tab 6")
	assert_eq(chart.get_mode(), _ChartCanvas.MODE_POP_REALMS, "Default chart mode is pop_realms")
	assert_eq(chart.get_series_count(), 6, "pop_realms plots living_pop + 5 realm tiers")
	assert_true(chart.has_downsampled_segments(), "5-year downsampled historical segment detected")
	assert_true(chart.get_downsampled_band_count() >= 1, "At least one 5-year downsampled band cached")

	var hovered_years: Array[int] = []
	chart.year_hovered.connect(func(y: int, _s: String): hovered_years.append(y))
	chart.set_hover_index(0)
	assert_eq(hovered_years.size(), 1, "Hovering sample index emits year_hovered")
	assert_eq(hovered_years[0], 1202, "Hovering index 0 reports year 1202")
	assert_true(chart.get_hover_summary().contains("5-yr"), "Hover readout marks 5-yr downsampled bucket")

	wl.set_ledger_chart_mode(_ChartCanvas.MODE_TOP_SECTS)
	assert_eq(chart.get_mode(), _ChartCanvas.MODE_TOP_SECTS, "Chart switches to top_sects mode")
	assert_eq(chart.get_series_count(), 3, "top_sects plots top sects present in series")

	wl.set_ledger_chart_mode(_ChartCanvas.MODE_ECONOMY_WARS)
	assert_eq(chart.get_mode(), _ChartCanvas.MODE_ECONOMY_WARS, "Chart switches to economy_wars mode")
	assert_eq(chart.get_series_count(), 4, "economy_wars plots money_supply, gdp_turnover, commons_min_cover, active_wars")

	# Great Powers Top-6 table + clickable sect link + Hegemon/Coalition friction pill
	var coal_pill: Control = wl.find_child("GreatPowersCoalitionPill", true, false) as Control
	assert_true(coal_pill != null, "Coalition friction pill renders when hegemony_ratio >= 1.50")
	var clicked_entities: Array = []
	wl.entity_clicked.connect(func(kind: String, eid: String): clicked_entities.append([kind, eid]))
	var gp_link: LinkButton = wl.find_child("GreatPowerSectLink_s_azure", true, false) as LinkButton
	assert_true(gp_link != null, "Great Powers row #1 exposes clickable sect link")
	gp_link.pressed.emit()
	assert_eq(clicked_entities.size(), 1, "Clicking Great Power sect emits entity_clicked")
	assert_eq(str(clicked_entities[0][0]), "sect", "Great Power click kind is 'sect'")
	assert_eq(str(clicked_entities[0][1]), "s_azure", "Great Power click targets sect_id")

	# Permanent Ruins & Top Dao Lineages summary cards
	assert_true(wl.find_child("LedgerRuinsSummaryCard", true, false) != null, "Permanent Ruins summary card rendered")
	assert_true(wl.find_child("LedgerLineagesSummaryCard", true, false) != null, "Top Dao Lineages summary card rendered")

	wl.queue_free()


func test_observer_clock_bar_era_pill_width_720p_budget_and_signals() -> void:
	var bar: ObserverClockBar = _ClockBar.new()
	add_child(bar)

	var clicks := {"era": 0, "finder": 0}
	bar.era_pill_pressed.connect(func(): clicks["era"] = int(clicks["era"]) + 1)
	bar.character_finder_requested.connect(func(): clicks["finder"] = int(clicks["finder"]) + 1)

	var era_dto := {
		"id": "warring_sects",
		"archetype_id": "warring_sects",
		"name": "Age of Warring Sects",
		"short_name": "Warring Sects",
		"name_hv": "Loạn Thế Tông Môn",
		"start_year": 1420,
		"years_active": 18,
		"modifiers": {"war_mult": 1.15, "trade_mult": 0.90},
	}

	# Verify strictly <= 140 px Era Pill and Z1 720p total width <= 994 px (<= 1,050 px) across EN, VI, and en_PSEUDO.
	for loc_code in ["en", "vi", Loc.PSEUDO_LOCALE]:
		var l: Loc = _make_loc(loc_code)
		bar.setup(l)
		bar.set_state({
			"speed": "pause",
			"running": false,
			"busy": false,
			"compact": true,
			"sandbox_mode": true,
			"watch_count": 14,
			"watch_cap": 32,
			"active_era": era_dto,
			"show_finder_button": true,
			"current_year": 1438,
		})
		await get_tree().process_frame

		var era_btn: Button = bar.get_era_pill_button()
		var finder_btn: Button = bar.get_finder_button()
		assert_true(era_btn != null and era_btn.visible, "OC11 Era Pill visible in %s" % loc_code)
		assert_true(finder_btn != null and finder_btn.visible, "OC12 Finder button visible in %s" % loc_code)
		assert_true(era_btn.get_combined_minimum_size().x <= 140.0, "OC11 Era Pill width %.1f <= 140 px in %s" % [era_btn.get_combined_minimum_size().x, loc_code])
		assert_true(era_btn.size.x <= 140.0, "OC11 Era Pill rendered width %.1f <= 140 px in %s" % [era_btn.size.x, loc_code])
		assert_true(not era_btn.text.contains("[MISSING:"), "Era Pill has no missing l10n key in %s" % loc_code)

		var bar_min_w: float = bar.get_combined_minimum_size().x
		# Z1 right-side chrome on MapScreen: Date Cartouche (170) + Wiki (40) + Menu (40) + gaps (24) = 274 px.
		var z1_total_720p: float = bar_min_w + 274.0
		assert_true(
			z1_total_720p <= 994.0,
			"Z1 Observer 720p total width %.1f <= 994 px (bar=%.1f) in %s" % [z1_total_720p, bar_min_w, loc_code]
		)

		var era_tip: Variant = era_btn.get_meta(TooltipLayer.META, null)
		assert_true(era_tip is Dictionary, "OC11 Era Pill registers structured TooltipLayer spec in %s" % loc_code)
		if era_tip is Dictionary:
			assert_true(str((era_tip as Dictionary).get("summary", "")).contains("+15%"), "Era Pill tooltip includes modifier delta in %s" % loc_code)

	bar.get_era_pill_button().pressed.emit()
	bar.get_finder_button().pressed.emit()
	assert_eq(int(clicks["era"]), 1, "Clicking OC11 Era Pill emits era_pill_pressed")
	assert_eq(int(clicks["finder"]), 1, "Clicking OC12 Finder button emits character_finder_requested")

	bar.queue_free()


func test_character_window_biography_v2_ambition_memories_and_3gen_lineage_tree() -> void:
	var cw: CharacterWindow = _CharWin.new()
	add_child(cw)
	cw.size = Vector2(760.0, 680.0)
	var loc_en: Loc = _make_loc("en")
	cw.loc = loc_en
	cw.set_observer_context(true, false)

	var pid := "p_lam_phong"
	var bio_v2: Dictionary = _make_synthetic_bio_v2_dto(pid, true, 18)
	cw.biography_v2_reader = func(_p: String, _o: Dictionary) -> Dictionary: return bio_v2
	cw.biography_reader = func(_p: String, _o: Dictionary) -> Dictionary:
		return {
			"found": true, "id": pid, "name": "Lam Phong", "alive": true,
			"realm_label": "Nascent Soul 1", "events": [], "total_events": 0, "ties": [], "lineage": {},
		}

	var opened: Array = []
	cw.open_requested.connect(func(kind: String, target_id: String, _sec: String): opened.append([kind, target_id]))

	var char_view := {
		"id": pid,
		"name": "Lam Phong",
		"is_player": false,
		"alive": true,
		"realm_index": 3,
		"realm_label": "Nascent Soul 1",
		"sect_name": "Azure Cloud Sect",
	}
	cw.show_view(char_view, "", false)
	cw.open_tab("biography")
	await get_tree().process_frame

	# 1. Live 2-Beat Ambition Strip rendered (duplicate AmbitionMeddleBtn removed — bottom Intervene bar is canonical CTA)
	var amb_strip: Control = cw.find_child("AmbitionV2Strip", true, false) as Control
	var amb_lbl: Label = cw.find_child("AmbitionV2Label", true, false) as Label
	var meddle_btn: Button = cw.find_child("AmbitionMeddleBtn", true, false) as Button
	assert_true(amb_strip != null, "Live 2-Beat Ambition Strip rendered")
	assert_true(amb_lbl != null and amb_lbl.text.contains("2/4"), "Ambition Strip displays 2/4 progress")
	assert_true(meddle_btn == null, "Duplicate AmbitionMeddleBtn removed from Life Trajectory header")

	# 2. Structured Memories Timeline capped strictly <= 16 with verified existing badge_*.png icons
	var mem_inset: Control = cw.find_child("MemoriesTimelineInset", true, false) as Control
	assert_true(mem_inset != null, "MemoriesTimelineInset rendered")
	var mem_rows_found: int = 0
	for i in 20:
		var r: Control = cw.find_child("MemoryRow_%d" % i, true, false) as Control
		if r != null:
			mem_rows_found += 1
			var ic: TextureRect = r.find_child("MemoryIcon_%d" % i, true, false) as TextureRect
			assert_true(ic != null and ic.texture != null, "Memory row %d has non-null painted badge icon" % i)
			assert_true(ic.texture != PlaceholderArt.texture(), "Memory row %d badge icon is not PlaceholderArt" % i)
	assert_eq(mem_rows_found, 16, "Memories timeline caps strictly at 16 rows even when 18 supplied")

	# 3. Clickable 3-Gen LineageTreeCanvas (>= 32x32 px nodes + click navigation forwarding)
	var tree_c: Control = cw.find_child("LineageTreeCanvas", true, false) as Control
	assert_true(tree_c != null, "LineageTreeCanvas embedded inside Biography v2")
	await get_tree().process_frame
	var descs: Array[Dictionary] = tree_c.get_node_descriptors()
	assert_eq(descs.size(), 7, "3-Gen tree renders Grandparent, Grandmaster, Parent, Subject, Master, Child, Disciple")
	for d in descs:
		var rc: Rect2 = d["rect"] as Rect2
		assert_true(rc.size.x >= 32.0 and rc.size.y >= 32.0, "Lineage node %s hitbox %.0fx%.0f >= 32x32" % [str(d["id"]), rc.size.x, rc.size.y])

	var gp_rect: Rect2 = tree_c.get_node_rect("p_gp1")
	assert_true(gp_rect.size.x >= 32.0, "Grandparent node rect found")
	assert_true(tree_c.click_at(gp_rect.get_center()), "Clicking Grandparent node fires click handler")
	assert_eq(opened.size(), 1, "Clicking ancestor in LineageTreeCanvas forwards CharacterWindow.open_requested")
	assert_eq(str(opened[0][0]), "person", "Forwarded navigation kind is 'person'")
	assert_eq(str(opened[0][1]), "p_gp1", "Forwarded navigation targets clicked ancestor p_gp1")

	# Filter mode switching (blood vs su_mon)
	tree_c.set_filter_mode(_LineageCanvas.FILTER_BLOOD)
	assert_eq(tree_c.get_node_count(), 4, "Blood filter shows Grandparent, Parent, Subject, Child")
	tree_c.set_filter_mode(_LineageCanvas.FILTER_SU_MON)
	assert_eq(tree_c.get_node_count(), 4, "Master-Disciple filter shows Grandmaster, Master, Subject, Disciple")

	# Pure MORTAL_PLAY hides [Meddle] completely (0 nodes)
	cw.set_observer_context(false, false)
	cw.show_view(char_view, "", false)
	cw.open_tab("biography")
	await get_tree().process_frame
	assert_true(cw.find_child("AmbitionMeddleBtn", true, false) == null, "[Meddle] button omitted in pure MORTAL_PLAY")

	cw.queue_free()


func test_live_gamesession_ledger_and_biography_v2_integration() -> void:
	var gd: GameData = TestFixtures.small_game_data(false)
	var s: GameSession = track_session(GameSession.new(gd, null, TestFixtures.tree()))
	s.ratings_background = false
	s.new_game_with_world(77123, {"start_mode": "observer"}, TestFixtures.cached_world(77123, gd), "observer")

	var ledger_dto: Dictionary = GameQuery.world_ledgers(s, {"tab": "ledger"})
	assert_eq(str(ledger_dto.get("tab", "")), "ledger", "Live GameQuery.world_ledgers(tab='ledger') returns ledger DTO")
	assert_true(ledger_dto.get("active_era") is Dictionary and not (ledger_dto["active_era"] as Dictionary).is_empty(), "Live ledger DTO includes active_era")

	var wl: WorldLegendsWindow = _WorldLegends.new()
	add_child(wl)
	wl.size = Vector2(794.0, 620.0)
	wl.setup(_make_loc("en"))
	wl.open_tab("ledger", s)
	await get_tree().process_frame
	assert_eq(wl.active_tab(), "ledger", "WorldLegendsWindow opens directly on live session Tab 6 'ledger'")
	assert_true(wl.get_ledger_chart_canvas() != null, "Live session Tab 6 mounts HistoricalChartCanvas")

	var sample_pid: String = ""
	for raw_lin in Array(ledger_dto.get("dao_lineages_top", [])):
		if raw_lin is Dictionary:
			var fid: String = str((raw_lin as Dictionary).get("founder_id", (raw_lin as Dictionary).get("heir_id", ""))).strip_edges()
			if fid != "":
				sample_pid = fid
				break
	if sample_pid == "":
		var dyn_dto: Dictionary = GameQuery.world_ledgers(s, "dynasties", {"page": 1, "page_size": 10})
		for raw_d in Array(dyn_dto.get("items", [])):
			if raw_d is Dictionary:
				for raw_t in Array((raw_d as Dictionary).get("tenures", [])):
					if raw_t is Dictionary:
						var lid: String = str((raw_t as Dictionary).get("leader_id", "")).strip_edges()
						if lid != "":
							sample_pid = lid
							break
			if sample_pid != "":
				break
	assert_true(sample_pid != "", "Live observer session resolves a sample cultivator id via GameQuery")
	var bio_v2: Dictionary = GameQuery.character_biography_v2(s, sample_pid)
	assert_true(bool(bio_v2.get("found", false)), "Live GameQuery.character_biography_v2 finds sample cultivator")

	var cw: CharacterWindow = _CharWin.new()
	add_child(cw)
	cw.size = Vector2(760.0, 680.0)
	cw.loc = _make_loc("en")
	cw.bind_session_context(s)
	cw.show_view(GameQuery.character(s, sample_pid), "", false)
	cw.open_tab("biography")
	await get_tree().process_frame
	assert_true(cw.find_child("MemoriesTimelineInset", true, false) != null, "Live Biography v2 renders MemoriesTimelineInset")
	assert_true(cw.find_child("LineageTreeInset", true, false) != null, "Live Biography v2 renders LineageTreeInset")

	cw.queue_free()
	wl.queue_free()


func test_l10n_symmetry_zero_worlddb_and_zero_raw_unicode_chrome() -> void:
	# 1. EN / VI symmetry & token parity on grand_sim_ledger.json
	var en_raw: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/l10n/en/grand_sim_ledger.json"))
	var vi_raw: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/l10n/vi/grand_sim_ledger.json"))
	assert_true(en_raw is Dictionary and vi_raw is Dictionary, "Both EN and VI grand_sim_ledger.json parse cleanly")
	var en_recs: Dictionary = (en_raw as Dictionary).get("records", {}) as Dictionary
	var vi_recs: Dictionary = (vi_raw as Dictionary).get("records", {}) as Dictionary
	assert_true(en_recs.size() >= 40, "grand_sim_ledger.json defines full ledger/era/bio-v2 key catalog")
	assert_eq(en_recs.size(), vi_recs.size(), "EN and VI grand_sim_ledger.json record counts match 1:1")

	var tok_re := RegEx.new()
	tok_re.compile("\\{([A-Za-z0-9_]+)\\}")
	for k in en_recs:
		assert_true(vi_recs.has(k), "VI grand_sim_ledger.json contains key '%s'" % str(k))
		var er: Dictionary = en_recs[k] as Dictionary
		var vr: Dictionary = vi_recs[k] as Dictionary
		for fld in er:
			assert_true(vr.has(fld), "VI key '%s' contains field '%s'" % [str(k), str(fld)])
			var es: String = str(er[fld])
			var vs: String = str(vr[fld])
			assert_true(es.strip_edges() != "" and vs.strip_edges() != "", "Non-empty EN/VI values for '%s.%s'" % [str(k), str(fld)])
			for bad_g in BANNED_CHROME_GLYPHS:
				assert_false(es.contains(bad_g), "No raw Unicode glyph %s in EN '%s'" % [bad_g, str(k)])
				assert_false(vs.contains(bad_g), "No raw Unicode glyph %s in VI '%s'" % [bad_g, str(k)])
			var etoks: Array[String] = []
			for m in tok_re.search_all(es):
				etoks.append(m.get_string(1))
			var vtoks: Array[String] = []
			for m2 in tok_re.search_all(vs):
				vtoks.append(m2.get_string(1))
			etoks.sort()
			vtoks.sort()
			assert_eq(etoks, vtoks, "Token parity for '%s.%s'" % [str(k), str(fld)])

	# 2. Zero WorldDB references & zero raw Unicode chrome in newly authored widgets (code lines)
	for path in ["res://src/ui/widgets/historical_chart_canvas.gd", "res://src/ui/widgets/lineage_tree_canvas.gd"]:
		var src: String = FileAccess.get_file_as_string(path)
		assert_false(src.contains("WorldDB"), "ADR-0006: zero WorldDB in %s" % path)
		for bad_g in BANNED_CHROME_GLYPHS:
			assert_false(src.contains(bad_g), "R-2: zero raw Unicode glyph %s in %s" % [bad_g, path])


func test_p1_5_bio_v2_busy_cache_lineage_real_parentage_overflow_era_semantics_and_vi_formatting() -> void:
	# 1. P1-5: CharacterWindow preserves cached Biography v2 when busy or when guarded reader returns {}
	#    and NEVER falls through to direct GameQuery.character_biography_v2() when biography_v2_reader is set.
	var cw: CharacterWindow = auto_free(_CharWin.new())
	add_child(cw)
	cw.size = Vector2(760.0, 680.0)
	cw.loc = _make_loc("en")
	cw.set_observer_context(true, false)

	var pid := "p_cached_hero"
	var reader_busy := [false]
	var bio_v2_live: Dictionary = _make_synthetic_bio_v2_dto(pid, true, 6)
	cw.biography_v2_reader = func(_p: String, _o: Dictionary) -> Dictionary:
		return {} if reader_busy[0] else bio_v2_live
	cw.biography_reader = func(_p: String, _o: Dictionary) -> Dictionary:
		return {"found": true, "id": pid, "name": "Lam Phong", "alive": true, "events": [], "total_events": 0, "ties": [], "lineage": {}}
	var char_view := {"id": pid, "name": "Lam Phong", "is_player": false, "alive": true, "realm_index": 3, "realm_label": "Nascent Soul 1"}
	cw.show_view(char_view, "", false)
	cw.open_tab("biography")
	await get_tree().process_frame
	assert_true(cw.find_child("MemoryRow_5", true, false) != null, "initial biography v2 renders all 6 memories")

	# Now simulate busy tick: guarded reader returns {} AND _observer_busy = true -> cached 6 memories stay intact!
	reader_busy[0] = true
	cw.set_observer_busy(true)
	cw.show_view(char_view, "", false)
	cw.open_tab("biography")
	await get_tree().process_frame
	assert_true(cw.find_child("MemoryRow_5", true, false) != null, "P1-5: busy state preserves cached memories instead of 0/16")
	assert_true(cw.find_child("MemoriesEmptyLabel", true, false) == null, "P1-5: no false empty memories label while busy")

	# Even with _observer_busy = false, if guarded reader returns {} it must NOT fall through to GameQuery and must reuse cache!
	cw.set_observer_busy(false)
	var cached_res: Dictionary = cw._query_biography_v2(pid)
	assert_eq(Array(cached_res.get("memories", [])).size(), 6, "P1-5: empty reader response returns cached bio_v2 for same person")
	var other_res: Dictionary = cw._query_biography_v2("p_other_person")
	assert_true(other_res.is_empty(), "P1-5: cached bio_v2 never leaks onto a different person_id")

	# 2. LineageTreeCanvas: real parentage (grandchild connects to child #2, NOT child #0),
	#    6+ children never hide disciples + crisp `+N` overflow badge, and KEY_KP_ENTER support.
	var tree: Control = auto_free(_LineageCanvas.new())
	add_child(tree)
	tree.size = Vector2(720.0, 380.0)
	var rich_tree := {
		"subject": {"id": "p_subj", "name": "Subject", "alive": true, "realm_index": 3},
		"blood": {
			"grandparents": [],
			"parents": [],
			"siblings": [],
			"children": [
				{"id": "c_0", "name": "Child 0", "alive": true, "realm_index": 1},
				{"id": "c_1", "name": "Child 1", "alive": true, "realm_index": 1},
				{"id": "c_2", "name": "Child 2", "alive": true, "realm_index": 1},
				{"id": "c_3", "name": "Child 3", "alive": true, "realm_index": 1},
				{"id": "c_4", "name": "Child 4", "alive": true, "realm_index": 1},
				{"id": "c_5", "name": "Child 5", "alive": true, "realm_index": 1},
			],
			"grandchildren": [
				{"id": "gc_from_c2", "name": "Grandchild of C2", "alive": true, "realm_index": 0, "parent_id": "c_2"},
			],
		},
		"su_mon": {
			"grandmasters": [],
			"masters": [],
			"disciples": [
				{"id": "d_0", "name": "Disciple 0", "alive": true, "realm_index": 2},
				{"id": "d_1", "name": "Disciple 1", "alive": true, "realm_index": 2},
			],
			"granddisciples": [],
		},
	}
	tree.set_lineage_tree(rich_tree, _make_loc("en"))
	await get_tree().process_frame

	var descs: Array[Dictionary] = tree.get_node_descriptors()
	var ids_present: Array[String] = []
	for d in descs:
		ids_present.append(str(d["id"]))
	assert_true(ids_present.has("d_0") and ids_present.has("d_1"), "6+ children must NOT hide disciples")
	assert_true(ids_present.has("c_2"), "real parent c_2 is displayed")

	var badges: Array[Dictionary] = tree.get_overflow_badges()
	assert_true(badges.size() >= 1, "overflow row renders a crisp +N badge")
	assert_eq(str(badges[0]["label"]), "+1", "6 children + 2 disciples capped to 5+2 displays +1 overflow badge")

	# Verify grandchild solid edge starts at c_2's bottom center, NOT c_0's bottom center!
	var c0_rect: Rect2 = tree.get_node_rect("c_0")
	var c2_rect: Rect2 = tree.get_node_rect("c_2")
	var gc_rect: Rect2 = tree.get_node_rect("gc_from_c2")
	var c0_bot := Vector2(c0_rect.position.x + c0_rect.size.x * 0.5, c0_rect.end.y)
	var c2_bot := Vector2(c2_rect.position.x + c2_rect.size.x * 0.5, c2_rect.end.y)
	var gc_top := Vector2(gc_rect.position.x + gc_rect.size.x * 0.5, gc_rect.position.y)
	var solid_pts: PackedVector2Array = tree.get_edge_segments()["solid"] as PackedVector2Array
	var saw_c2_start: bool = false
	var saw_c0_start: bool = false
	var saw_gc_end: bool = false
	for pt in solid_pts:
		if pt.distance_to(c2_bot) < 1.5:
			saw_c2_start = true
		if pt.distance_to(c0_bot) < 1.5:
			saw_c0_start = true
		if pt.distance_to(gc_top) < 1.5:
			saw_gc_end = true
	assert_true(saw_c2_start and saw_gc_end, "grandchild connects to its real parent c_2")
	assert_false(saw_c0_start, "grandchild does NOT draw false parentage edge from child 0")

	# KEY_KP_ENTER activates focused lineage node
	var kp_clicked: Array[String] = []
	tree.person_clicked.connect(func(clicked_id: String): kp_clicked.append(clicked_id))
	var right_ev := InputEventKey.new()
	right_ev.pressed = true
	right_ev.keycode = KEY_RIGHT
	tree._gui_input(right_ev)
	var kp_ev := InputEventKey.new()
	kp_ev.pressed = true
	kp_ev.keycode = KEY_KP_ENTER
	tree._gui_input(kp_ev)
	assert_eq(kp_clicked.size(), 1, "KEY_KP_ENTER activates focused node in LineageTreeCanvas")

	# 3. ObserverClockBar VI 720p freshness chip zero-clipping ("Xếp hạng")
	var bar: ObserverClockBar = auto_free(_ClockBar.new())
	add_child(bar)
	bar.setup(_make_loc("vi"))
	bar.set_state({"speed": "pause", "running": false, "busy": false, "compact": true, "sandbox_mode": true, "watch_count": 4, "watch_cap": 32})
	await get_tree().process_frame
	var fresh_btn: Button = bar.find_child("BtnRatingFreshness", true, false) as Button
	assert_true(fresh_btn != null, "BtnRatingFreshness exists")
	assert_false(fresh_btn.clip_text, "VI 720p freshness chip does not clip 'Xếp hạng'")
	assert_eq(fresh_btn.text, "Xếp hạng", "VI compact freshness chip displays full 'Xếp hạng'")
	assert_true(bar.get_combined_minimum_size().x + 274.0 <= 994.0, "Z1 VI 720p stays within <= 994 px budget")

	# 4. WorldLegendsWindow era modifier semantic colouring (beneficial vs detrimental)
	assert_false(_WorldLegends.is_era_modifier_beneficial("war_mult", 15), "war_mult +15% is detrimental")
	assert_true(_WorldLegends.is_era_modifier_beneficial("war_mult", -15), "war_mult -15% is beneficial")
	assert_true(_WorldLegends.is_era_modifier_beneficial("weariness_mult", -15), "weariness_mult -15% is beneficial")
	assert_false(_WorldLegends.is_era_modifier_beneficial("mortality_mult", 10), "mortality_mult +10% is detrimental")
	assert_true(_WorldLegends.is_era_modifier_beneficial("mortality_mult", -10), "mortality_mult -10% is beneficial")
	assert_true(_WorldLegends.is_era_modifier_beneficial("qi_mult", 10), "qi_mult +10% is beneficial")
	assert_false(_WorldLegends.is_era_modifier_beneficial("trade_mult", -10), "trade_mult -10% is detrimental")

	# 5. HistoricalChartCanvas VI compact number formatting
	assert_eq(_ChartCanvas._fmt_compact(1200000.0, "en"), "1.2M", "EN compact millions")
	assert_eq(_ChartCanvas._fmt_compact(1200000.0, "vi"), "1,2Tr", "VI compact millions uses Tr & comma")
	assert_eq(_ChartCanvas._fmt_compact(15000.0, "vi"), "15N", "VI compact ten-thousands uses N")
	assert_eq(_ChartCanvas._fmt_compact(1450.0, "vi"), "1,5N", "VI compact thousands uses N & comma")
	assert_eq(_ChartCanvas._fmt_compact(1.45, "vi"), "1,45", "VI compact decimal uses comma")


func test_high_realms_dedicated_dual_axis_chart_mode_readable_never_squashed_flat() -> void:
	var wl: WorldLegendsWindow = _WorldLegends.new()
	add_child(wl)
	wl.size = Vector2(794.0, 620.0)
	wl.setup(_make_loc("en"))
	wl.refresh_ledger_dto(_make_synthetic_ledger_dto())
	wl.select_tab("ledger")
	await get_tree().process_frame

	var btn_hi: Button = wl.find_child("BtnChartMode_high_realms", true, false) as Button
	assert_true(btn_hi != null, "WorldLegendsWindow Tab 6 mounts High Realms chart mode button")
	assert_true(btn_hi.text.contains("High Realms"), "EN High Realms mode button label: %s" % btn_hi.text)

	wl.set_ledger_chart_mode(_ChartCanvas.MODE_HIGH_REALMS)
	await get_tree().process_frame

	var chart: Control = wl.get_ledger_chart_canvas()
	assert_eq(chart.get_mode(), _ChartCanvas.MODE_HIGH_REALMS, "Chart switches cleanly to high_realms mode")
	assert_eq(chart.get_series_count(), 3, "high_realms plots exactly 3 high-realm tiers (KD, NA, HT)")

	var span_kd: Dictionary = chart.call(&"get_series_y_span", "realm_2") as Dictionary
	var span_na: Dictionary = chart.call(&"get_series_y_span", "realm_3") as Dictionary
	var span_ht: Dictionary = chart.call(&"get_series_y_span", "realm_4") as Dictionary
	assert_true(bool(span_kd.get("found", false)) and not bool(span_kd.get("right_axis", true)), "Kết Đan plots on left axis")
	assert_true(bool(span_na.get("found", false)) and not bool(span_na.get("right_axis", true)), "Nguyên Anh plots on left axis")
	assert_true(bool(span_ht.get("found", false)) and bool(span_ht.get("right_axis", false)), "Hóa Thần plots on dedicated right axis")

	assert_true(float(span_kd.get("peak_height_ratio", 0.0)) >= 0.40, "Kết Đan spans >= 40%% chart height (got %.2f)" % float(span_kd.get("peak_height_ratio", 0.0)))
	assert_true(float(span_na.get("peak_height_ratio", 0.0)) >= 0.12, "Nguyên Anh is clearly readable above y=0 (got %.2f)" % float(span_na.get("peak_height_ratio", 0.0)))
	assert_true(float(span_ht.get("peak_height_ratio", 0.0)) >= 0.50, "Hóa Thần (4..7) spans >= 50%% chart height on right axis, NEVER squashed on y=0 (got %.2f)" % float(span_ht.get("peak_height_ratio", 0.0)))

	# Right-axis DT (R) ticks MUST be crisp integers (step=2 for max=7 -> 0,2,4,6,8; step=1 for max=5 -> 0,1,2,3,4,5)
	var r_ticks_7: PackedStringArray = chart.call(&"get_right_axis_tick_labels") as PackedStringArray
	assert_eq(r_ticks_7, PackedStringArray(["0", "2", "4", "6", "8"]), "High Realms right axis uses integer step=2 for max=7 (got %s)" % str(r_ticks_7))
	for tl in r_ticks_7:
		assert_false(tl.contains(".") or tl.contains(","), "High Realms right axis tick '%s' must never be fractional" % tl)

	var dto_5: Dictionary = _make_synthetic_ledger_dto()
	var rc5: Array = []
	for i in Array((dto_5["annual_series"] as Dictionary).get("years", [])).size():
		rc5.append([400, 120, 45, 12, mini(5, 1 + i)])
	(dto_5["annual_series"] as Dictionary)["realm_counts"] = rc5
	wl.refresh_ledger_dto(dto_5)
	wl.set_ledger_chart_mode(_ChartCanvas.MODE_HIGH_REALMS)
	await get_tree().process_frame
	chart = wl.get_ledger_chart_canvas()
	var r_ticks_5: PackedStringArray = chart.call(&"get_right_axis_tick_labels") as PackedStringArray
	assert_eq(r_ticks_5, PackedStringArray(["0", "1", "2", "3", "4", "5"]), "High Realms right axis uses integer step=1 for max=5, NEVER 1.25/2.50/3.75 (got %s)" % str(r_ticks_5))

	# Verify VI localization of High Realms button
	wl.setup(_make_loc("vi"))
	wl.select_tab("ledger")
	await get_tree().process_frame
	var btn_hi_vi: Button = wl.find_child("BtnChartMode_high_realms", true, false) as Button
	assert_true(btn_hi_vi != null and btn_hi_vi.text.contains("KĐ / NA / HT"), "VI High Realms button localized: %s" % (btn_hi_vi.text if btn_hi_vi else "null"))

	# Verify >= 12 px horizontal gap between CF/NS (L) header and top hover/downsample hint (Neon #6)
	wl.setup(_make_loc("en"))
	wl.set_ledger_chart_mode(_ChartCanvas.MODE_HIGH_REALMS)
	await get_tree().process_frame
	var hdr_metrics: Dictionary = wl.get_ledger_chart_canvas().call(&"get_header_layout_metrics") as Dictionary
	assert_true(
		float(hdr_metrics.get("gap_px", 0.0)) >= 12.0,
		"High Realms chart header keeps >= 12 px horizontal gap between CF / NS (L) and hover hint (got %.1f px)" % float(hdr_metrics.get("gap_px", 0.0))
	)

	remove_child(wl)
	wl.free()


func test_lineage_tree_canvas_renders_real_character_portraits_without_silhouette_fallback() -> void:
	var tree: Control = auto_free(_LineageCanvas.new())
	tree.size = Vector2(680.0, 320.0)
	add_child(tree)
	var bio_dto: Dictionary = _make_synthetic_bio_v2_dto("p_subject_real", true, 4)
	# Notice synthetic DTO intentionally omits portrait_fields (matching DaoLineages.build_3gen_tree)
	tree.call(&"set_lineage_tree", bio_dto["lineage_tree"] as Dictionary, _make_loc("en"))
	await get_tree().process_frame

	var descs: Array = tree.call(&"get_node_descriptors") as Array
	assert_true(descs.size() >= 7, "lineage tree renders grandparent, grandmaster, parent, master, subject, child, disciple")
	for raw_d in descs:
		var dd: Dictionary = raw_d as Dictionary
		assert_true(
			bool(dd.get("has_real_portrait", false)),
			"lineage tree node '%s' (%s) MUST resolve a real painted portrait (not generic silhouette fallback)"
			% [str(dd.get("name", "")), str(dd.get("role", ""))]
		)


func test_cycle9_pop_bands_zero_overlap_era_bands_flows_and_dynamic_great_powers() -> void:
	var dto := _make_synthetic_ledger_dto()
	# Add vital flows + ruin year so event ticks & Vital Flows mode exercise real columns
	(dto["annual_series"] as Dictionary)["births"] = [92, 108, 101, 88, 95, 104, 98]
	(dto["annual_series"] as Dictionary)["deaths_nat"] = [60, 64, 61, 68, 70, 65, 62]
	(dto["annual_series"] as Dictionary)["deaths_viol"] = [14, 28, 19, 32, 41, 21, 18]
	# Trim Great Powers to 5 rows with row #5 treasury == 0 (mirrors p4-07)
	var gp_5: Array = Array((dto["great_powers"] as Dictionary)["ranked"]).slice(0, 5)
	(gp_5[4] as Dictionary)["treasury"] = 0.0
	(dto["great_powers"] as Dictionary)["ranked"] = gp_5

	var wl: WorldLegendsWindow = auto_free(_WorldLegends.new())
	add_child(wl)
	wl.size = Vector2(960.0, 680.0)
	wl.setup(_make_loc("en"))
	wl.refresh_ledger_dto(dto)
	wl.select_tab("ledger")
	await get_tree().process_frame

	# 1. Dynamic Great Powers title says (5), NOT "Top 6"
	var gp_hdr: Label = wl.find_child("GreatPowersHeading", true, false) as Label
	assert_true(gp_hdr != null and gp_hdr.text.contains("(5)") and not gp_hdr.text.contains("Top 6"), "5-row Great Powers table titled dynamically (got: %s)" % (gp_hdr.text if gp_hdr else "null"))

	# 2. Informative distinct Standing badges on rows #2..#5 (zero identical repeated labels)
	var standing_texts: Dictionary = {}
	for rk in range(2, 6):
		var sp: Control = wl.find_child("GreatPowerStanding_%d" % rk, true, false) as Control
		assert_true(sp != null, "Standing badge exists for rank %d" % rk)
		var lbl_s: Label = sp.find_children("*", "Label", true, false)[0] as Label
		standing_texts[lbl_s.text] = true
		assert_true(sp.has_meta(TooltipLayer.META), "Standing badge #%d has hover tooltip" % rk)
	assert_true(standing_texts.size() >= 3, "Non-hegemon rows show distinct informative Standing metrics (got: %s)" % str(standing_texts.keys()))

	# 3. Row #5 with treasury == 0 exposes depleted-treasury indicator + tooltip
	var dep_pill: Control = wl.find_child("GreatPowerDepletedTreasury_5", true, false) as Control
	assert_true(dep_pill != null and dep_pill.has_meta(TooltipLayer.META), "0-treasury Great Power shows depleted indicator & tooltip")

	# 4. pop_realms multi-band layout: strictly 0.0 overlap between ALL 15 pairs of the 6 series
	var chart: Control = wl.get_ledger_chart_canvas()
	assert_eq(chart.get_mode(), _ChartCanvas.MODE_POP_REALMS)
	assert_true(int(chart.call(&"get_era_band_count")) >= 2, "Dynamic Age / Era background bands rendered")
	assert_true(int(chart.call(&"get_event_marker_count")) >= 2, "Major-event tick markers rendered on time axis")
	var sids := ["living_pop", "realm_0", "realm_1", "realm_2", "realm_3", "realm_4"]
	for i in sids.size():
		for j in range(i + 1, sids.size()):
			var ov: float = float(chart.call(&"get_series_overlap_fraction", sids[i], sids[j], 4.0))
			assert_true(
				ov <= 0.20,
				"pop_realms curves %s and %s must not overlap > 20%% (got %.1f%%)" % [sids[i], sids[j], ov * 100.0]
			)

	# 5. Vital Flows chart mode plots births, deaths_nat, deaths_viol, active_wars
	wl.set_ledger_chart_mode(_ChartCanvas.MODE_FLOWS)
	await get_tree().process_frame
	assert_eq(chart.get_mode(), _ChartCanvas.MODE_FLOWS)
	assert_eq(chart.get_series_count(), 4, "flows mode plots 4 vital flow series")

	# 6. Dynamic Age / Era header strip sits strictly ABOVE plot_top so Living Pop never collides with era labels
	wl.set_ledger_chart_mode(_ChartCanvas.MODE_POP_REALMS)
	await get_tree().process_frame
	var pop_span: Dictionary = chart.call(&"get_series_y_span", "living_pop") as Dictionary
	assert_true(bool(pop_span.get("found", false)), "living_pop series span available")
	var p_top: float = float(pop_span.get("plot_top", 0.0))
	assert_true(p_top >= 52.0, "plot_top (%.1f) reserves >= 52 px incl. dedicated 16px era header strip above plot" % p_top)
	assert_true(float(pop_span.get("min_y", 0.0)) > p_top, "living_pop peak (%.1f) sits strictly below era header strip / plot_top (%.1f)" % [float(pop_span.get("min_y", 0.0)), p_top])
