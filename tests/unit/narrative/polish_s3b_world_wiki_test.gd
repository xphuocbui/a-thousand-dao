extends DaoTestSuite
## Stage 3B (`MP-22` / `MP-06` NewsWindow) regression tests:
## 1. GameQuery.event_news() lifts 50-item cap, supports pagination/category filtering & structured metadata.
## 2. NewsWindow has zero `_is_en()`/`begins_with("en")`, category tabs, pagination, unread badge, entity chips,
##    and MapScreen._find_news_card_body_col() resolves the Rosewood card body column for GP links.
## 3. DialogueVoice unblocks named NPCs (`person_lines.news`) to speak `world_flag_lines` deterministically.
## 4. events_templates.json rebalances legacy vs Act-VII pulse weight ratio to <= 2.0x while preserving guardrails.
## 5. WikiData resolves Tier-2 ui_terms overlays in EN & VI and loads all 8 new shipped-system guides.

const _NewsWindow := preload("res://src/ui/windows/news_window.gd")
const _MapScreen := preload("res://src/ui/greybox/map_screen.gd")
const _EventStore := preload("res://src/gameplay/events/event_store.gd")

const NEW_WIKI_GUIDES := [
	"heavenly_tribulation",
	"talismans_phu_bao",
	"spirit_beasts_insects",
	"artifact_refining",
	"combat_stances_wards",
	"great_projects",
	"ties_mercy_duels",
	"succession_karma_codex",
]


func _make_loc(locale_code: String) -> Loc:
	var gd := game_data()
	var l := Loc.new(
		gd.file("l10n_config"),
		TranslationDomain.new(),
		"res://assets/l10n/ui",
		"res://assets/data/l10n",
		gd
	)
	l.set_locale(locale_code)
	return l


func _make_news_session() -> Dictionary:
	var gd := game_data()
	var s := GameSession.new(gd, null)
	var db := WorldDB.new()
	var pl_id: String = db.add("places", {"id": "pl_seat", "name": "Thanh Vân Thành", "region_id": "r1"})
	var sect_id: String = db.add("sects", {"id": "sect_tx", "key": "thien_xu", "name": "Thiên Xu Tông"})
	var c := TestFixtures.character({"moc": 60.0}, 50, 1, 0)
	c.name = "Lâm Thanh"
	c.location_id = pl_id
	c.sect_id = sect_id
	c.id = db.add("people", c.to_dict())
	var cast_pid: String = db.add(
		"people",
		{
			"id": "p_cast_1",
			"name": "Sở Ngọc Hồ",
			"alive": true,
			"cast_key": "so_ngoc_ho",
			"met_player": false,
			"location_id": pl_id,
		}
	)
	var acq_pid: String = db.add(
		"people",
		{
			"id": "p_acq_1",
			"name": "Trần Hạc Niên",
			"alive": true,
			"met_player": true,
			"attitude": 15,
			"location_id": pl_id,
		}
	)
	s.db = db
	s.player = c
	return {"session": s, "db": db, "place_id": pl_id, "sect_id": sect_id, "cast_pid": cast_pid, "acq_pid": acq_pid}


func test_event_news_lifts_50_cap_supports_pagination_categories_and_metadata() -> void:
	var fix := _make_news_session()
	var s: GameSession = fix.session
	var db: WorldDB = fix.db
	var pl_id: String = fix.place_id
	var cast_pid: String = fix.cast_pid
	var acq_pid: String = fix.acq_pid

	# Seed 72 visible player-relevant events across all 4 categories (18 each) + 2 uncovered chronicles + 1 hidden
	for i in 18:
		db.log_event(
			1200 + i,
			0,
			"scripted_world_event" if i > 0 else "great_project_completed",
			"World event %d" % i,
			[cast_pid],
			[pl_id],
			[],
			{
				"newsworthy": true,
				"scripted_event_id": "swe_%d" % i if i > 0 else "",
				"gp_id": "gp_beacon" if i == 0 else "",
			}
		)
	for i in 18:
		db.log_event(
			1220 + i,
			1,
			"sect_war",
			"Sect war event %d" % i,
			[],
			[pl_id],
			[],
			{"newsworthy": true, "sect_id": fix.sect_id}
		)
	for i in 18:
		db.log_event(
			1240 + i,
			2,
			"cast_life",
			"Cast life event %d" % i,
			[cast_pid],
			[pl_id],
			[],
			{"newsworthy": true, "cast_life": true, "cast_key": "so_ngoc_ho"}
		)
	for i in 18:
		db.log_event(
			1260 + i,
			3,
			"npc_event",
			"Acquaintance news %d" % i,
			[acq_pid],
			[pl_id],
			[],
			{"newsworthy": false}
		)
	db.log_event(900, 0, "tale", "Uncovered chronicle A", [], [pl_id], [], {"id": "C-1", "uncovered": true})
	db.log_event(905, 1, "tale", "Uncovered chronicle B", [], [pl_id], [], {"id": "C-2", "uncovered": true})
	db.log_event(910, 2, "hidden", "SECRET_SHOULD_STAY_HIDDEN", [], [pl_id], [], {"id": "C-sec", "secret": true})

	# Default backward-compatible call lifts 50 cap and returns all 72 items
	var full_v: Dictionary = GameQuery.event_news(s)
	assert_eq(Array(full_v.get("news", [])).size(), 72, "default event_news lifts old 50-item cap")
	assert_eq(int(full_v.get("total_count", 0)), 72, "total_count reports full 72 matching news")
	assert_eq(Array(full_v.get("annals_uncovered", [])).size(), 2, "uncovered chronicles returned")
	var counts: Dictionary = Dictionary(full_v.get("category_counts", {}))
	assert_eq(int(counts.get("world", 0)), 18, "world count == 18")
	assert_eq(int(counts.get("sects", 0)), 18, "sects count == 18")
	assert_eq(int(counts.get("cast", 0)), 18, "cast count == 18")
	assert_eq(int(counts.get("personal", 0)), 18, "personal count == 18")

	# Structured metadata on enriched entries
	var world_v: Dictionary = GameQuery.event_news(s, 50, 0, "world")
	var world_items: Array = Array(world_v.get("news", []))
	assert_eq(world_items.size(), 18, "category='world' filters strictly to 18 world items")
	var has_gp: bool = false
	for raw_w in world_items:
		var wd: Dictionary = raw_w as Dictionary
		assert_eq(str(wd.get("category", "")), "world", "enriched category == 'world'")
		assert_true(Array(wd.get("person_ids", [])).has(cast_pid), "person_ids populated")
		assert_true(Array(wd.get("place_ids", [])).has(pl_id), "place_ids populated")
		assert_false(Array(wd.get("person_chips", [])).is_empty(), "person_chips resolved")
		assert_false(Array(wd.get("place_chips", [])).is_empty(), "place_chips resolved")
		if str(wd.get("gp_id", "")) == "gp_beacon":
			has_gp = true
	assert_true(has_gp, "gp_id metadata populated for great project event")

	# Server-side pagination beyond 50 items
	var p0: Dictionary = GameQuery.event_news(s, 20, 0, "all")
	var p3: Dictionary = GameQuery.event_news(s, 20, 3, "all")
	assert_eq(Array(p0.get("news", [])).size(), 20, "page 0 returns 20 items")
	assert_eq(int(p0.get("total_pages", 0)), 4, "72 items / 20 per page == 4 pages")
	assert_eq(Array(p3.get("news", [])).size(), 12, "page 3 returns remaining 12 items beyond 50")
	assert_true(str(Array(p0.news)[0].get("id", "")) != str(Array(p3.news)[0].get("id", "")), "pages do not overlap")
	s.shutdown()


func test_news_window_zero_is_en_category_tabs_pagination_unread_chips_and_gp_col() -> void:
	# 1. Source hygiene: zero _is_en() or begins_with("en") switches in news_window.gd
	var src_txt: String = FileAccess.get_file_as_string("res://src/ui/windows/news_window.gd")
	assert_false(src_txt.contains("_is_en"), "news_window.gd must not contain _is_en()")
	assert_false(src_txt.contains('begins_with("en")'), 'news_window.gd must not contain begins_with("en")')

	# 2. Live NewsWindow filter tabs, pagination, unread badge, person/place chips, and GP card column
	var nw: NewsWindow = auto_free(_NewsWindow.new())
	nw.loc = _make_loc("en")
	add_child(nw)

	var items: Array = []
	for i in 45:
		var cat: String = ["world", "sects", "cast", "personal"][i % 4]
		items.append(
			{
				"id": "ev_%d" % i,
				"year": 1200 + i,
				"season": i % 4,
				"type": "great_project_completed" if i == 0 else "story",
				"text": "News headline %d" % i,
				"category": cat,
				"person_ids": ["p_cast_1"] if i == 0 else [],
				"person_chips": [{"id": "p_cast_1", "name": "Sở Ngọc Hồ"}] if i == 0 else [],
				"place_ids": ["pl_seat"] if i == 0 else [],
				"place_chips": [{"id": "pl_seat", "name": "Thanh Vân Thành"}] if i == 0 else [],
				"gp_id": "gp_beacon" if i == 0 else "",
				"data": {"newsworthy": cat != "personal"},
			}
		)
	var seen := {}
	for i in range(2, 45):
		seen["ev_%d" % i] = true
	var unread: Dictionary = _NewsWindow.compute_unread_ids(items, seen)
	assert_eq(unread.size(), 2, "compute_unread_ids finds 2 unseen items")
	assert_true(unread.has("ev_0") and unread.has("ev_1"), "ev_0 and ev_1 marked unread")

	nw.set_unread_ids(unread)
	nw.show_view({"news": items, "annals_uncovered": []}, "all", false)

	# All 6 filter tabs mounted (All / World / Sects / Cast / Personal / Chronicles)
	for fid in ["all", "world", "sects", "cast", "personal", "chronicles"]:
		assert_true(nw.find_child("Filter_" + fid, true, false) != null, "Filter tab exists: " + fid)

	# Unread NEW pill on ev_0
	var card0: Control = nw.find_child("News_ev_0", true, false) as Control
	assert_true(card0 != null, "first news card rendered")
	assert_true(card0.find_child("NewsUnreadPill", true, false) != null, "unread pill shown on unseen item")

	# Broken GP link cast fix: MapScreen._find_news_card_body_col resolves Rosewood CardBodyCol
	var body_col: VBoxContainer = _MapScreen._find_news_card_body_col(card0)
	assert_true(body_col != null, "_find_news_card_body_col locates VBoxContainer inside Rosewood HBoxContainer card")

	# Clickable person & place chips emit open_requested
	var opened: Array = []
	nw.open_requested.connect(func(k: String, sub: String, _sec: String): opened.append([k, sub]))
	var pchip: Button = card0.find_child("PersonChip_p_cast_1", true, false) as Button
	var plchip: Button = card0.find_child("PlaceChip_pl_seat", true, false) as Button
	assert_true(pchip != null and plchip != null, "person & place chips rendered on card")
	pchip.pressed.emit()
	plchip.pressed.emit()
	assert_eq(opened, [["person", "p_cast_1"], ["place", "pl_seat"]], "person & place chips emit open_requested")

	# Pagination (< Prev / Next >) across 45 items at 20/page -> 3 pages
	assert_eq(nw.total_pages(), 3, "45 items at 20/page == 3 pages")
	assert_eq(nw.active_page(), 0, "starts on page 0")
	var pages_emitted: Array = []
	nw.page_changed.connect(func(p: int): pages_emitted.append(p))
	var next_btn: Button = nw.find_child("NewsNextPageBtn", true, false) as Button
	assert_true(next_btn != null and not next_btn.disabled, "Next page button enabled on page 0")
	next_btn.pressed.emit()
	assert_eq(nw.active_page(), 1, "Next page button advances to page 1")
	assert_eq(pages_emitted, [1], "page_changed emitted")
	assert_true(nw.find_child("News_ev_20", true, false) != null, "page 1 renders item 20")

	# Category filter resets to page 0 and filters strictly
	nw.select_filter("sects")
	assert_eq(nw.active_filter(), "sects", "sects tab selected")
	assert_eq(nw.active_page(), 0, "switching tab resets page to 0")
	assert_true(nw.find_child("News_ev_1", true, false) != null, "sects item ev_1 visible")
	assert_true(nw.find_child("News_ev_0", true, false) == null, "world item ev_0 filtered out")

	# cards_rebuilt fires on search & refresh_locale so GP jump links re-attach reliably (P2 #4)
	var rebuilds: Array = []
	nw.cards_rebuilt.connect(func(): rebuilds.append(1))
	nw._on_search("headline")
	nw.refresh_locale()
	assert_true(rebuilds.size() >= 2, "cards_rebuilt fires on both _on_search and refresh_locale")

	# ADR-0005: zero built-in tooltip_text
	for c in nw.find_children("*", "Control", true, false):
		assert_eq((c as Control).tooltip_text, "", "ADR-0005: %s must not use tooltip_text" % (c as Control).name)


func test_dialogue_voice_unblocks_named_npcs_on_world_flag_lines_deterministically() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	var pl_id: String = db.add("places", {"id": "pl_1", "name": "Thanh Phong Cốc", "region_id": "r1"})
	var player := {"id": "p_player", "name": "Lâm Thanh", "gender": "male", "age": 25.0, "realm_index": 1, "is_player": true}
	var npc := {
		"id": "p_tham",
		"name": "Thẩm Chiêu Anh",
		"gender": "female",
		"age": 80.0,
		"alive": true,
		"realm_index": 2,
		"cast_key": "tham_chieu_anh",
		"location_id": pl_id,
		"attitude": 10,
	}
	db.add("people", player)
	db.add("people", npc)
	_EventStore.set_flag(db, "world", "ov_tca_early_resolved", -1, true)

	var wf_hits: int = 0
	var person_hits: int = 0
	for s_idx in 24:
		var r1: Dictionary = DialogueVoice.pick_line(gd, db, npc, player, "news", "accept", {}, 77, s_idx)
		var r2: Dictionary = DialogueVoice.pick_line(gd, db, npc, player, "news", "accept", {}, 77, s_idx)
		assert_eq(str(r1.get("text", "")), str(r2.get("text", "")), "deterministic across identical calls (0 RNG draws)")
		assert_eq(str(r1.get("key", "")), str(r2.get("key", "")), "deterministic key across identical calls")
		if str(r1.get("source", "")) == "world_flag":
			wf_hits += 1
		elif str(r1.get("key", "")) == "person:tham_chieu_anh":
			person_hits += 1
	assert_true(wf_hits >= 4, "voiced named NPC speaks world_flag_lines on news (got %d/24)" % wf_hits)
	assert_true(person_hits >= 4, "voiced named NPC still speaks bespoke person_lines on news (got %d/24)" % person_hits)

	# Explicit rumour sub still bypasses world_flag_lines
	for s_idx in 8:
		var r_rum: Dictionary = DialogueVoice.pick_line(
			gd, db, npc, player, "news", "accept", {"rumour": "Tông môn mở đại hội."}, 77, s_idx
		)
		assert_true(str(r_rum.get("source", "")) != "world_flag", "explicit rumour is not overridden by world_flag_lines")


func test_events_templates_rebalanced_legacy_to_act7_ratio_and_guardrails() -> void:
	var gd := game_data()
	var tpls: Array = Array(gd.file("events_templates").get("templates", []))
	var a7_sum: float = 0.0
	var a7_n: int = 0
	var legacy_sum: float = 0.0
	var legacy_n: int = 0
	var non_bn_sum: float = 0.0
	var non_bn_n: int = 0
	for raw in tpls:
		var t: Dictionary = raw as Dictionary
		var tid: String = str(t.get("id", ""))
		var w: float = float(t.get("weight", 0))
		if tid.begins_with("ev_a7p_"):
			a7_sum += w
			a7_n += 1
		elif not tid.begins_with("ev_a8p_") and not tid.begins_with("ev_insect_swarm_") and not tid.begins_with("ev_p3_high_realm_"):
			legacy_sum += w
			legacy_n += 1
			if not bool(t.get("requires_bottleneck", false)):
				non_bn_sum += w
				non_bn_n += 1
				assert_true(w >= 3.0 and w <= 8.0, "non-bottleneck legacy pulse '%s' weight %.1f in [3..8]" % [tid, w])
	assert_true(a7_n == 138 and legacy_n == 32, "expected 138 Act-VII and 32 legacy templates")
	var a7_avg: float = a7_sum / float(a7_n)
	var legacy_avg: float = legacy_sum / float(legacy_n)
	var non_bn_avg: float = non_bn_sum / float(non_bn_n)
	assert_true(legacy_avg / a7_avg <= 2.0, "legacy/Act-VII ratio %.2fx must be <= 2.0x" % (legacy_avg / a7_avg))
	assert_true(non_bn_avg / a7_avg <= 2.0, "non-bottleneck legacy/Act-VII ratio %.2fx must be <= 2.0x" % (non_bn_avg / a7_avg))


func test_wiki_data_loads_localized_ui_terms_and_8_new_guides_in_en_and_vi() -> void:
	var gd := game_data()
	var loc_en := _make_loc("en")
	var loc_vi := _make_loc("vi")

	WikiData.clear_cache()
	var cats_en: Array = WikiData.categories(gd, loc_en)
	var guides_en: Dictionary = {}
	for c in cats_en:
		if str((c as Dictionary).get("id", "")) == "guides":
			for e in Array((c as Dictionary).get("entries", [])):
				guides_en[str((e as Dictionary).get("key", ""))] = e

	WikiData.clear_cache()
	var cats_vi: Array = WikiData.categories(gd, loc_vi)
	var guides_vi: Dictionary = {}
	for c in cats_vi:
		if str((c as Dictionary).get("id", "")) == "guides":
			for e in Array((c as Dictionary).get("entries", [])):
				guides_vi[str((e as Dictionary).get("key", ""))] = e

	assert_true(guides_en.size() >= 16 and guides_vi.size() >= 16, "at least 16 guides present (8 existing + 8 new)")

	for gid in NEW_WIKI_GUIDES:
		var wkey: String = "wiki:" + gid
		assert_true(guides_en.has(wkey), "EN Wiki index includes " + wkey)
		assert_true(guides_vi.has(wkey), "VI Wiki index includes " + wkey)

		WikiData.clear_cache()
		var ven: Dictionary = WikiData.view(gd, wkey, loc_en)
		WikiData.clear_cache()
		var vvi: Dictionary = WikiData.view(gd, wkey, loc_vi)

		assert_false(bool(ven.get("unknown", false)), "EN view resolves " + wkey)
		assert_false(bool(vvi.get("unknown", false)), "VI view resolves " + wkey)
		assert_false(str(ven.get("title", "")).is_empty(), "EN title non-empty for " + wkey)
		assert_false(str(vvi.get("title", "")).is_empty(), "VI title non-empty for " + wkey)
		assert_false(str(ven.get("summary", "")).begins_with("[MISSING:"), "EN summary clean for " + wkey)
		assert_false(str(vvi.get("summary", "")).begins_with("[MISSING:"), "VI summary clean for " + wkey)
		assert_true(str(ven.get("title", "")) != str(vvi.get("title", "")), "VI title localized separately from EN for " + wkey)
		assert_true(str(ven.get("summary", "")) != str(vvi.get("summary", "")), "VI summary localized separately from EN for " + wkey)
		assert_false(Array(ven.get("body", [])).is_empty(), "EN body non-empty for " + wkey)
		assert_false(Array(vvi.get("body", [])).is_empty(), "VI body non-empty for " + wkey)

	# Existing guide + term also resolve Tier-2 VI overlays cleanly
	WikiData.clear_cache()
	var abode_en: Dictionary = WikiData.view(gd, "wiki:cave_abode", loc_en)
	WikiData.clear_cache()
	var abode_vi: Dictionary = WikiData.view(gd, "wiki:cave_abode", loc_vi)
	assert_true(str(abode_en.get("title", "")) != str(abode_vi.get("title", "")), "existing wiki:cave_abode localizes in VI")
	WikiData.clear_cache()
	var mua_en: Dictionary = WikiData.view(gd, "term:mua", loc_en)
	WikiData.clear_cache()
	var mua_vi: Dictionary = WikiData.view(gd, "term:mua", loc_vi)
	assert_true(str(mua_en.get("summary", "")) != str(mua_vi.get("summary", "")), "term:mua localizes in VI via ui_terms overlay")
	WikiData.clear_cache()
