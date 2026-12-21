extends DaoTestSuite
## Phase 4 (Lane P4-A — Story S4.1): Contract & UI unit test suite for [CharacterFinderWindow]
## (`src/ui/windows/character_finder_window.gd`, `design/ux/observer-and-chronicle.md` Surface 8,
## `ADR-0006`, `ADR-0010`, `ADR-0017`).
##
## Covers:
## - Live 5,120+ living NPC Observer `GameSession` rendering & 50-row pagination
## - All 4 Quick Preset Chips (`top_titans`, `rising_prodigies`, `in_active_drama`, `free_agents`)
## - Vietnamese diacritic-insensitive search (`TextNorm.fold()`) across NPC & sect names
## - Living-only toggle, Realm filter, Sect filter, and Sort selector (`realm_power`, `age`, `memories`, `name`)
## - Compact `540 px` width mode (`<= 540 px` clamp beside `GodModeDrawer`, search `min_w >= 148 px`)
## - Zero `WorldDB` references (ADR-0006), zero raw Unicode chrome glyphs (R-2), painted portrait medallions (R-4)
## - 100% EN / VI / `en_PSEUDO` localization parity via `Loc.load_overlay_document("character_finder")` (R-12)
## - Row signal emissions (`character_selected`, `watch_toggled`, `locate_requested`, `intervene_requested`)
##   and pure Mortal (non-sandbox) `[Intervene]` hidden/disabled gating + busy-state safety lock.

const _FINDER_SRC_PATH := "res://src/ui/windows/character_finder_window.gd"
const _CharacterFinderWindow := preload("res://src/ui/windows/character_finder_window.gd")
const _L10N_EN_PATH := "res://assets/data/l10n/en/character_finder.json"
const _L10N_VI_PATH := "res://assets/data/l10n/vi/character_finder.json"
const _NpcMemories := preload("res://src/gameplay/world/npc_memories.gd")

const _BANNED_UNICODE_CHROME: PackedStringArray = [
	"◆", "◈", "✦", "●", "◇", "★", "▸", "◀", "▶",
]

const _SURNAMES := [
	"Lâm", "Nguyễn", "Trần", "Đỗ", "Hoàng", "Phạm", "Vũ", "Bùi", "Dương", "Đặng",
	"Lê", "Hàn", "Mộ", "Tô", "Cố", "Bạch", "Hứa", "Thẩm", "Tạ", "Đinh",
]
const _MIDDLES := [
	"Thanh", "Minh", "Huyền", "Bích", "Tử", "Thiên", "Ngọc", "Vân", "Hàn", "Linh",
	"Hạo", "Khánh", "Mộng", "Thái", "Cửu", "Xích",
]
const _GIVENS := [
	"Phong", "Nguyệt", "Vũ", "Ngọc", "Đan", "Kiếm", "Tuyết", "Sơn", "Hà", "Long",
	"Phượng", "Hải", "Chiêu", "Huyền", "Chân", "Đạo",
]
const _SECT_SPECS := [
	["s_tv", "Thanh Vân Tông", "pl_0"],
	["s_tx", "Thiên Xu Tông", "pl_1"],
	["s_bt", "Băng Tâm Cung", "pl_2"],
	["s_hm", "Huyết Ma Giáo", "pl_3"],
	["s_vk", "Vạn Kiếm Môn", "pl_4"],
	["s_td", "Tùng Đào Phái", "pl_5"],
	["s_lh", "Lạc Hà Các", "pl_6"],
	["s_ct", "Cửu Thiều Cung", "pl_7"],
]

var _shared_session: GameSession = null
var _living_count: int = 0
var _dead_count: int = 0


func before() -> void:
	super.before()
	var fix: Dictionary = _build_5k_observer_world()
	_shared_session = fix["session"] as GameSession
	_living_count = int(fix["living_count"])
	_dead_count = int(fix["dead_count"])


func after() -> void:
	_shared_session = null
	super.after()


func _build_5k_observer_world() -> Dictionary:
	var gd: GameData = game_data()
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	track_session(s)
	s.ratings_background = false
	s.db = WorldDB.new()
	s.player = null
	s.year = 1242
	s.season = 1
	s.playthrough_status = GameSession.STATUS_OBSERVER

	var db: WorldDB = s.db
	for ri in range(8):
		var rid: String = "r_%d" % ri
		var sid: String = str(_SECT_SPECS[ri][0])
		var r_places: Array = []
		for pi in range(8):
			var p_idx: int = ri * 8 + pi
			var pid_pl: String = "pl_%d" % p_idx
			r_places.append(pid_pl)
			db.put("places", {
				"id": pid_pl,
				"name": "Linh Địa %d" % p_idx if pi > 0 else (str(_SECT_SPECS[ri][1]) + " Sơn Môn"),
				"kind": "great_seat" if pi == 0 else "wild",
				"region_id": rid,
				"sect_id": sid if pi < 6 else "",
				"holder": sid if pi < 6 else "",
				"density": 1.5,
				"tile": [ri * 10 + pi, ri * 5],
				"status": "active",
			})
		db.put("regions", {
			"id": rid,
			"name": "Châu %d" % ri,
			"holder": sid,
			"places": r_places,
		})
		db.put("sects", {
			"id": sid,
			"name": str(_SECT_SPECS[ri][1]),
			"kind": "great" if ri < 6 else "minor",
			"status": "active",
			"hq_place_id": str(_SECT_SPECS[ri][2]),
			"treasury": 120000.0 - float(ri) * 10000.0,
			"regions": [rid],
			"members": [],
		})

	var total_living: int = 5120
	for i in range(total_living):
		var pid: String = "npc_%05d" % i
		var nm: String = "%s %s %s" % [
			_SURNAMES[i % _SURNAMES.size()],
			_MIDDLES[(i / 20) % _MIDDLES.size()],
			_GIVENS[(i / 320) % _GIVENS.size()],
		]
		if i == 0:
			nm = "Lâm Thanh Phong"
		elif i == 1:
			nm = "Đỗ Huyền Vũ"
		elif i == 2:
			nm = "Nguyễn Minh Nguyệt"
		var realm_i: int = 0
		if i < 4:
			realm_i = 4
		elif i < 40:
			realm_i = 3
		elif i < 360:
			realm_i = 2
		elif i < 1600:
			realm_i = 1
		var sid: String = "" if (i % 5 == 0) else str(_SECT_SPECS[i % _SECT_SPECS.size()][0])
		var pl_id: String = "pl_%d" % (i % 64)
		var age_v: float = 24.0 + float(i % 240)
		if i >= 100 and i < 140:
			age_v = 32.0
		var rec := {
			"id": pid,
			"name": nm,
			"alive": true,
			"is_player": false,
			"is_beast": false,
			"gender": "male" if (i % 2 == 0) else "female",
			"realm_index": realm_i,
			"stage": i % 3,
			"age": age_v,
			"born_year": 1242 - int(age_v),
			"sect_id": sid,
			"sect_rank": "tong_chu" if i < 8 else ("truong_lao" if i < 40 else "noi_mon"),
			"location_id": pl_id,
			"home_id": pl_id,
			"power": float(realm_i + 1) * 500.0 + float(total_living - i) * 0.25,
			"attitude": 0,
			"marital_status": "married" if (i % 4 == 1) else "single",
		}
		if i == 105:
			rec["evergreen_prodigy"] = true
		if i == 5:
			rec["agent"] = {
				"state": "IDLE_CULTIVATING",
				"tier": 0,
				"sticky_tier": 0,
				"milestone": {
					"kind": "forge_signature_art_or_relic",
					"stage": 1,
					"started_season": s.season_index() - 2,
					"resolve_season": s.season_index() + 2,
					"place_id": "pl_12",
					"target_id": "",
					"creation_kind": "art",
					"name_parts": {"k": "art", "p": 0, "c": 1, "s": 0},
				},
			}
		db.put("people", rec)
		if i < 120:
			db.put(RatingService.TABLE, {
				"id": pid,
				"state": RatingService.RATED,
				"base": float(realm_i + 1) * 800.0 + float(120 - i) * 5.0,
				"offset": 12.5,
			})

	var total_dead: int = 20
	for d in range(total_dead):
		db.put("people", {
			"id": "dead_%03d" % d,
			"name": "Cố Nhân %d" % d,
			"alive": false,
			"is_player": false,
			"is_beast": false,
			"gender": "male",
			"realm_index": 2,
			"stage": 1,
			"age": 240.0,
			"sect_id": "s_tv",
			"location_id": "pl_0",
		})

	db.put("world", {
		"id": GameSession.OBSERVER_STATE_RECORD_ID,
		"session_mode": GameSession.MODE_OBSERVER_READONLY,
		"detached_origin": "start",
		"sandbox_latched": false,
		"watchlist_npcs": [
			{"pid": "npc_00000", "star_level": 2},
			{"pid": "npc_00001", "star_level": 1},
		],
		"watchlist_sects": ["s_tv"],
		"watchlist_arcs": ["arc_001"],
		"memorials": [],
		"spotlight_npcs": ["npc_00000"],
		"replay_descriptors": [],
		"pinned_replays": [],
		"intervention_log": [],
		"intervention_count": 0,
		"divine_checkpoints": [],
	})

	db.put("world", {
		"id": "w_npc_arcs",
		"active": [
			{
				"arc_id": "arc_001",
				"family": "prodigy_rivalry",
				"stage": 3,
				"place_id": "pl_10",
				"roles": {"lead_a": "npc_00000", "lead_b": "npc_00001"},
				"title": "Azure Peak Rivalry",
			},
			{
				"arc_id": "arc_002",
				"family": "blood_vendetta",
				"stage": 2,
				"place_id": "pl_20",
				"roles": {"lead_a": "npc_00010", "lead_b": "npc_00011"},
			},
		],
		"actor_claims": {},
	})

	_NpcMemories.record_memory(db, "npc_00005", "duel_win", "npc_00001", "", {"place_id": "pl_0"}, 1240, 2)
	_NpcMemories.record_memory(db, "npc_00005", "tribulation_scar", "pl_5", "", {"place_id": "pl_5"}, 1238, 0)
	_NpcMemories.record_memory(db, "npc_00005", "relic_claim", "it_lure_1", "", {"item": "Thanh Long Cổ Kiếm"}, 1241, 3)

	db.living()
	gd.realm_label(0, 0)
	return {"session": s, "living_count": total_living, "dead_count": total_dead}


func _make_loc(locale_code: String = "en") -> Loc:
	var l := Loc.new()
	l.set_locale(locale_code)
	return l


func _mount_finder(locale_code: String = "en", win_size: Vector2 = Vector2(1100, 680)) -> _CharacterFinderWindow:
	var w: _CharacterFinderWindow = auto_free(_CharacterFinderWindow.new())
	w.setup(_make_loc(locale_code))
	w.size = win_size
	add_child(w)
	return w


static func _row_ids(w: _CharacterFinderWindow) -> Array[String]:
	var ids: Array[String] = []
	for rc in w._row_controls:
		if rc != null and is_instance_valid(rc):
			ids.append(str(rc.get_meta(&"person_id", "")))
	return ids


func test_renders_5k_live_session_and_paginates_50_per_page() -> void:
	var w := _mount_finder("en")
	w.refresh_view(_shared_session)

	var st: Dictionary = w.get_state_summary()
	assert_eq(w.kind(), "character_finder")
	assert_eq(int(st["total_count"]), _living_count, "default Living-only shows all 5,120 living cultivators")
	assert_eq(int(st["page_size"]), 50)
	assert_eq(int(st["total_pages"]), ceili(float(_living_count) / 50.0))
	assert_eq(w.get_visible_row_count(), 50, "page 0 renders exactly 50 rows")

	var match_lbl := w.find_child("FinderMatchCounter", true, false) as Label
	var page_lbl := w.find_child("FinderPageLabel", true, false) as Label
	var prev_btn := w.find_child("FinderPrevBtn", true, false) as Button
	var next_btn := w.find_child("FinderNextBtn", true, false) as Button
	assert_true(match_lbl != null and match_lbl.text.contains("1–50") and match_lbl.text.contains("5,120"), "match counter: %s" % (match_lbl.text if match_lbl else "null"))
	assert_true(page_lbl != null and page_lbl.text == "Page 1 / 103", "page label: %s" % (page_lbl.text if page_lbl else "null"))
	assert_true(prev_btn.disabled, "Prev disabled on page 0")
	assert_false(next_btn.disabled, "Next enabled on page 0")

	var p0_ids: Array[String] = _row_ids(w)
	assert_eq(p0_ids.size(), 50)

	# Verify painted portrait medallions exist on rendered rows (R-4)
	var first_row: Control = w._row_controls[0]
	assert_true(first_row.find_child("RowPortraitMedallion", true, false) != null, "row displays painted portrait medallion")

	# Advance to page 1 via Next button
	next_btn.pressed.emit()
	var st1: Dictionary = w.get_state_summary()
	assert_eq(int(st1["page"]), 1)
	assert_eq(w.get_visible_row_count(), 50)
	assert_false(prev_btn.disabled, "Prev enabled on page 1")
	assert_true(match_lbl.text.contains("51–100"), "page 1 range: %s" % match_lbl.text)
	assert_true(page_lbl.text == "Page 2 / 103", "page 1 label: %s" % page_lbl.text)

	var p1_ids: Array[String] = _row_ids(w)
	assert_true(p1_ids[0] != p0_ids[0] and not p0_ids.has(p1_ids[0]), "page 1 rows are disjoint from page 0")

	# Return to page 0 via Prev button
	prev_btn.pressed.emit()
	assert_eq(int(w.get_state_summary()["page"]), 0)
	assert_eq(_row_ids(w)[0], p0_ids[0])


func test_all_four_quick_preset_chips_filter_and_toggle() -> void:
	var w := _mount_finder("en")
	w.refresh_view(_shared_session)

	# 1. Top Titans
	w.apply_preset("top_titans")
	var st_t: Dictionary = w.get_state_summary()
	assert_eq(str(st_t["preset_id"]), "top_titans")
	assert_true(int(st_t["total_count"]) >= 40 and int(st_t["total_count"]) <= 60, "top_titans count: %d" % int(st_t["total_count"]))
	assert_eq(w.get_visible_row_count(), mini(50, int(st_t["total_count"])))
	var chip_t := w.find_child("PresetChip_top_titans", true, false) as Button
	assert_true(chip_t != null and chip_t.button_pressed and bool(chip_t.get_meta(&"tab_active", false)), "active preset chip highlighted")

	# 2. Rising Prodigies
	w.apply_preset("rising_prodigies")
	var st_p: Dictionary = w.get_state_summary()
	assert_eq(str(st_p["preset_id"]), "rising_prodigies")
	assert_true(int(st_p["total_count"]) > 0, "rising_prodigies returns young prodigies")
	assert_false(chip_t.button_pressed, "previous preset chip deactivated")

	# 3. In Active Drama
	w.apply_preset("in_active_drama")
	var st_d: Dictionary = w.get_state_summary()
	assert_eq(str(st_d["preset_id"]), "in_active_drama")
	assert_eq(int(st_d["total_count"]), 5, "in_active_drama returns 4 arc leads + 1 active milestone")
	assert_eq(w.get_visible_row_count(), 5)
	var drama_ids: Array[String] = _row_ids(w)
	assert_true(drama_ids.has("npc_00000") and drama_ids.has("npc_00005"), "in_active_drama includes arc & milestone leads")

	# 4. Free Agents / Unmarried
	w.apply_preset("free_agents")
	var st_f: Dictionary = w.get_state_summary()
	assert_eq(str(st_f["preset_id"]), "free_agents")
	assert_true(int(st_f["total_count"]) > 3000 and int(st_f["total_count"]) < _living_count, "free_agents matches unaffiliated/unmarried subset")
	assert_eq(w.get_visible_row_count(), 50)

	# Clicking the active chip toggles preset off back to full 5,120 directory
	var chip_f := w.find_child("PresetChip_free_agents", true, false) as Button
	chip_f.pressed.emit()
	assert_eq(str(w.get_state_summary()["preset_id"]), "")
	assert_eq(int(w.get_state_summary()["total_count"]), _living_count)


func test_vietnamese_diacritic_insensitive_search_and_filters() -> void:
	var w := _mount_finder("en")
	w.refresh_view(_shared_session)

	# Search without diacritics matches "Đỗ Huyền Vũ" (`npc_00001`)
	w.set_search_text("do huyen vu")
	var st_s: Dictionary = w.get_state_summary()
	assert_eq(str(st_s["folded_search"]), "do huyen vu")
	assert_true(int(st_s["total_count"]) > 0, "diacritic-free 'do huyen vu' matches 'Đỗ Huyền Vũ'")
	assert_true(_row_ids(w).has("npc_00001"), "npc_00001 ('Đỗ Huyền Vũ') appears in search results")

	# Diacritic-insensitive sect search matches "Băng Tâm Cung"
	w.set_search_text("bang tam cung")
	assert_true(int(w.get_state_summary()["total_count"]) > 0, "diacritic-free sect search matches 'Băng Tâm Cung'")

	# Clear search, toggle Living-only OFF -> includes 20 deceased cultivators (5,140 total)
	w.set_search_text("")
	w.set_living_only(false)
	assert_eq(int(w.get_state_summary()["total_count"]), _living_count + _dead_count, "Living-only OFF includes fallen cultivators")

	# Realm filter (Deity Transformation = realm 4 -> 4 titans)
	w.set_living_only(true)
	w.set_realm_filter(4)
	assert_eq(int(w.get_state_summary()["total_count"]), 4, "realm 4 filter matches 4 Deity Transformation titans")
	assert_eq(w.get_visible_row_count(), 4)

	# Sort by memories desc puts npc_00005 (3 memories) at top when realm filter cleared
	w.set_realm_filter(-1)
	w.set_sort("memories")
	assert_eq(_row_ids(w)[0], "npc_00005", "memories sort places cultivator with 3 memories first")

	# Sect filter works cleanly
	w.set_sort("realm_power")
	w.set_sect_filter("s_bt")
	var sect_cnt: int = int(w.get_state_summary()["total_count"])
	assert_true(sect_cnt > 0 and sect_cnt < _living_count, "sect filter narrows to s_bt members: %d" % sect_cnt)


func test_compact_540px_mode_and_search_width_floor() -> void:
	var w := _mount_finder("en", Vector2(540, 640))
	w.set_compact_mode(true)
	w.refresh_view(_shared_session)

	var st: Dictionary = w.get_state_summary()
	assert_true(bool(st["compact"]), "compact mode active")
	assert_eq(w.get_visible_row_count(), 50, "compact mode renders all 50 rows on page 0")

	var search_edit := w.find_child("FinderSearchEdit", true, false) as LineEdit
	assert_true(search_edit != null, "search LineEdit exists")
	assert_true(search_edit.custom_minimum_size.x >= 148.0, "R-6 search min_w >= 148 px (got %.1f)" % search_edit.custom_minimum_size.x)

	var min_sz: Vector2 = w.get_combined_minimum_size()
	assert_true(min_sz.x <= 540.0, "compact combined min width %.1f px <= 540 px clamp" % min_sz.x)

	# Verify compact 2-line folded subtitle renders inside rows
	var first_row: Control = w._row_controls[0]
	assert_true(first_row.find_child("CompactSubPrimary", true, false) != null, "compact primary subtitle present")
	assert_true(first_row.find_child("CompactSubSecondary", true, false) != null, "compact secondary subtitle present")
	assert_true(first_row.get_combined_minimum_size().x <= 500.0, "compact row min width %.1f <= 500 px" % first_row.get_combined_minimum_size().x)


func test_en_vi_and_en_pseudo_localization_symmetry() -> void:
	# 1. Verify exact EN/VI JSON key & placeholder token parity on disk
	var en_doc: Variant = JSON.parse_string(FileAccess.get_file_as_string(_L10N_EN_PATH))
	var vi_doc: Variant = JSON.parse_string(FileAccess.get_file_as_string(_L10N_VI_PATH))
	assert_true(en_doc is Dictionary and vi_doc is Dictionary, "both EN and VI character_finder.json parse cleanly")
	var en_recs: Dictionary = (en_doc as Dictionary).get("records", {}) as Dictionary
	var vi_recs: Dictionary = (vi_doc as Dictionary).get("records", {}) as Dictionary
	assert_eq(en_recs.size(), vi_recs.size(), "EN and VI record counts match 100%")
	var tok_re := RegEx.new()
	tok_re.compile("\\{([A-Za-z0-9_]+)\\}")
	for k in en_recs:
		assert_true(vi_recs.has(k), "VI missing key: %s" % str(k))
		var en_txt: String = str((en_recs[k] as Dictionary).get("text", ""))
		var vi_txt: String = str((vi_recs[k] as Dictionary).get("text", ""))
		assert_true(en_txt.strip_edges() != "" and vi_txt.strip_edges() != "", "non-empty EN/VI text for %s" % str(k))
		var en_toks: Array[String] = []
		for m in tok_re.search_all(en_txt):
			en_toks.append(m.get_string(1))
		var vi_toks: Array[String] = []
		for m in tok_re.search_all(vi_txt):
			vi_toks.append(m.get_string(1))
		en_toks.sort()
		vi_toks.sort()
		assert_eq(en_toks, vi_toks, "token parity mismatch for key %s" % str(k))

	# 2. Verify live switching across en -> vi -> en_PSEUDO on CharacterFinderWindow
	var loc_svc: Loc = _make_loc("en")
	var w: _CharacterFinderWindow = auto_free(_CharacterFinderWindow.new())
	w.setup(loc_svc)
	w.size = Vector2(1100, 680)
	add_child(w)
	w.refresh_view(_shared_session)

	assert_eq(w.window_title({}), "Character Finder")
	var chip_en := w.find_child("PresetChip_top_titans", true, false) as Button
	assert_eq(chip_en.text, "Top Titans")

	# Switch to VI
	loc_svc.set_locale("vi")
	w.refresh_locale()
	assert_eq(w.window_title({}), "Nhân Vật Lục")
	assert_eq(chip_en.text, "Đại Năng Đỉnh Cao")
	var page_lbl := w.find_child("FinderPageLabel", true, false) as Label
	assert_true(page_lbl.text.begins_with("Trang 1 /"), "VI page label: %s" % page_lbl.text)
	assert_false(page_lbl.text.contains("[MISSING:"), "no missing markers in VI")

	# Switch to en_PSEUDO (+40% stress test)
	loc_svc.set_locale(Loc.PSEUDO_LOCALE)
	w.refresh_locale()
	assert_true(w.window_title({}).begins_with("««") and w.window_title({}).ends_with("»»"), "en_PSEUDO wraps window title")
	assert_true(chip_en.text.begins_with("««") and chip_en.text.ends_with("»»"), "en_PSEUDO wraps preset chip")
	assert_false(page_lbl.text.contains("[MISSING:"), "no missing markers in en_PSEUDO")
	# Compact mode remains <= 540 px even under en_PSEUDO +40% expansion
	w.set_compact_mode(true)
	assert_true(w.get_combined_minimum_size().x <= 540.0, "en_PSEUDO compact width %.1f <= 540 px" % w.get_combined_minimum_size().x)


func test_row_signal_emissions_and_mortal_intervene_gating() -> void:
	var w := _mount_finder("en")
	w.refresh_view(_shared_session)

	var picked: Array[String] = []
	var watched: Array[String] = []
	var located: Array[String] = []
	var intervened: Array[String] = []
	w.character_selected.connect(func(pid: String): picked.append(pid))
	w.watch_toggled.connect(func(pid: String): watched.append(pid))
	w.locate_requested.connect(func(pid: String): located.append(pid))
	w.intervene_requested.connect(func(pid: String): intervened.append(pid))

	var first_pid: String = _row_ids(w)[0]
	var name_btn := w.find_child("NameBtn_" + first_pid, true, false) as Button
	var watch_btn := w.find_child("WatchBtn_" + first_pid, true, false) as Button
	var locate_btn := w.find_child("LocateBtn_" + first_pid, true, false) as Button
	var intervene_btn := w.find_child("InterveneBtn_" + first_pid, true, false) as Button

	assert_true(name_btn != null and watch_btn != null and locate_btn != null and intervene_btn != null, "all row controls exist")
	assert_true(intervene_btn.visible and not intervene_btn.disabled, "Intervene shown & enabled in Observer mode")

	name_btn.pressed.emit()
	watch_btn.pressed.emit()
	locate_btn.pressed.emit()
	intervene_btn.pressed.emit()

	assert_eq(picked, [first_pid], "character_selected emitted with person_id")
	assert_eq(watched, [first_pid], "watch_toggled emitted with person_id")
	assert_eq(located, [first_pid], "locate_requested emitted with person_id")
	assert_eq(intervened, [first_pid], "intervene_requested emitted with person_id")

	# Busy lock disables Watch & Intervene cleanly without blocking Locate
	w.set_busy(true)
	assert_true(watch_btn.disabled and intervene_btn.disabled, "busy state disables Watch and Intervene")
	assert_false(locate_btn.disabled, "Locate remains interactive while busy")
	watch_btn.pressed.emit()
	intervene_btn.pressed.emit()
	assert_eq(watched.size(), 1, "busy guard prevents Watch signal")
	assert_eq(intervened.size(), 1, "busy guard prevents Intervene signal")
	w.set_busy(false)

	# Pure Mortal mode (observer_mode = false, sandbox_mode = false) hides/disables Intervene
	var w_mortal := _mount_finder("en")
	w_mortal.show_view(
		{
			"observer_mode": false,
			"sandbox_mode": false,
			"total_count": 1,
			"page": 0,
			"page_size": 50,
			"total_pages": 1,
			"rows": [
				{
					"id": "npc_mortal_1",
					"person_id": "npc_mortal_1",
					"name": "Lâm Phong",
					"alive": true,
					"realm_index": 2,
					"stage": 1,
					"age": 84.0,
					"lifespan": 360.0,
					"sect_id": "s_tv",
					"sect_name": "Thanh Vân Tông",
					"place_name": "Thanh Vân Sơn",
					"memory_count": 4,
					"watched": false,
					"portrait_fields": {},
				}
			],
		},
		"",
		false
	)
	var m_int := w_mortal.find_child("InterveneBtn_npc_mortal_1", true, false) as Button
	assert_true(m_int != null and (not m_int.visible) and m_int.disabled, "Intervene hidden and disabled in pure Mortal mode")


func test_adr0006_zero_worlddb_and_r2_zero_raw_unicode_chrome() -> void:
	var src: String = FileAccess.get_file_as_string(_FINDER_SRC_PATH)
	assert_false(src.contains("WorldDB"), "ADR-0006: ZERO WorldDB references in character_finder_window.gd")
	for glyph in _BANNED_UNICODE_CHROME:
		assert_false(src.contains(glyph), "R-2: banned Unicode chrome glyph '%s' in character_finder_window.gd" % glyph)

	var en_raw: String = FileAccess.get_file_as_string(_L10N_EN_PATH)
	var vi_raw: String = FileAccess.get_file_as_string(_L10N_VI_PATH)
	for glyph in _BANNED_UNICODE_CHROME:
		assert_false(en_raw.contains(glyph), "R-2: banned Unicode chrome glyph '%s' in en/character_finder.json" % glyph)
		assert_false(vi_raw.contains(glyph), "R-2: banned Unicode chrome glyph '%s' in vi/character_finder.json" % glyph)


func test_busy_queue_defers_filter_sort_page_and_flushes_on_unbusy_plus_wide_alignment_and_debounce() -> void:
	var w := _mount_finder("en", Vector2(1180, 680))
	w.refresh_view(_shared_session)
	var before_total: int = int(w.get_state_summary()["total_count"])
	assert_eq(before_total, _living_count, "initial count shows all living cultivators")

	# 1. Wide column widths: Realm >= 164 px and 1-to-1 header/row column width alignment
	var realm_hdr := w.find_child("ColHead_realm", true, false) as Control
	var act_hdr := w.find_child("ColHead_actions", true, false) as Control
	var first_row: Control = w._row_controls[0]
	var realm_col := first_row.find_child("RealmCol", true, false) as Control
	var act_col := first_row.find_child("RowActions", true, false) as Control
	assert_true(realm_hdr != null and realm_col != null, "realm header and cell exist")
	assert_true(realm_hdr.custom_minimum_size.x >= 164.0, "Realm header min width %.1f >= 164 px" % realm_hdr.custom_minimum_size.x)
	assert_eq(realm_hdr.custom_minimum_size.x, realm_col.custom_minimum_size.x, "Realm header & cell min widths match 1-to-1")
	assert_eq(act_hdr.custom_minimum_size.x, act_col.custom_minimum_size.x, "Actions header & cell min widths match 1-to-1")

	# 2. Busy queue: filter/sort/search/page edits during busy set _pending_refresh and flush on set_busy(false)
	w.set_busy(true)
	w.set_realm_filter(4)
	w.set_sort("memories")
	assert_true(w._pending_refresh, "filter/sort during busy marks _pending_refresh = true")
	assert_eq(int(w.get_state_summary()["total_count"]), before_total, "no WorldDB query executed while busy")

	w.set_busy(false)
	assert_false(w._pending_refresh, "_pending_refresh cleared when flushed on set_busy(false)")
	assert_eq(int(w.get_state_summary()["total_count"]), 4, "queued realm 4 filter applied immediately on set_busy(false)")

	# 3. Search debounce timer coalesces text_changed and text_submitted flushes immediately
	w.set_realm_filter(-1)
	var search_edit := w.find_child("FinderSearchEdit", true, false) as LineEdit
	var deb_timer := w.find_child("FinderSearchDebounceTimer", true, false) as Timer
	assert_true(search_edit != null and deb_timer != null, "search box and debounce timer exist")
	search_edit.text_changed.emit("do huyen vu")
	assert_false(deb_timer.is_stopped(), "text_changed starts debounce timer instead of rebuilding synchronously")
	assert_eq(int(w.get_state_summary()["total_count"]), _living_count, "rows not rebuilt before debounce expires")
	search_edit.text_submitted.emit("do huyen vu")
	assert_true(deb_timer.is_stopped(), "text_submitted stops debounce timer and executes immediately")
	assert_true(_row_ids(w).has("npc_00001"), "text_submitted immediately applies diacritic-insensitive search")


func test_momentum_sort_trait_and_drama_filters_and_720p_compact_row_density() -> void:
	# Tag a couple of cultivators with canonical personality traits for deterministic trait filtering
	var p0: Dictionary = _shared_session.db.get_record("people", "npc_00000")
	p0["traits"] = ["ambitious", "martial"]
	_shared_session.db.put("people", p0)
	var p1: Dictionary = _shared_session.db.get_record("people", "npc_00001")
	p1["traits"] = ["reclusive", "scholarly"]
	_shared_session.db.put("people", p1)
	_shared_session._bump_state_revision()

	var w := _mount_finder("en", Vector2(520, 500))
	w.set_compact_mode(true)
	w.refresh_view(_shared_session)
	await get_tree().process_frame
	await get_tree().process_frame

	# 1. "Rising Fastest" (sort = "momentum") exists in Sort dropdown & wires directly to query sort contract
	var sort_opt := w.find_child("FinderSortOption", true, false) as OptionButton
	assert_true(sort_opt != null, "Sort OptionButton exists")
	var found_mom: bool = false
	for i in sort_opt.item_count:
		if str(sort_opt.get_item_metadata(i)) == "momentum":
			found_mom = true
			assert_eq(sort_opt.get_item_text(i), "Rising Fastest", "EN momentum sort label is 'Rising Fastest'")
			break
	assert_true(found_mom, "Sort dropdown exposes 'momentum' option")
	w.set_sort("momentum")
	assert_eq(str(w.get_state_summary()["sort_by"]), "momentum", "state summary tracks sort_by = momentum")
	assert_eq(str(w._build_query_sort().get("by", "")), "momentum", "query sort contract passes by = 'momentum'")

	# 2. Trait dropdown filter (9 items: Any + 8 canonical traits) filters cleanly in EN & VI
	var trait_opt := w.find_child("FinderTraitFilter", true, false) as OptionButton
	assert_true(trait_opt != null, "Trait OptionButton exists")
	assert_eq(trait_opt.item_count, 9, "Trait dropdown exposes Any + 8 canonical traits")
	w.set_trait_filter("ambitious")
	assert_eq(str(w.get_state_summary()["trait_filter"]), "ambitious")
	assert_eq(str(w._build_query_filters().get("trait", "")), "ambitious", "query filters pass trait = 'ambitious'")
	assert_true(_row_ids(w).has("npc_00000"), "Ambitious trait filter includes npc_00000")
	assert_false(_row_ids(w).has("npc_00001"), "Ambitious trait filter excludes reclusive npc_00001")
	w.set_trait_filter("")

	# 3. Active Drama toggle chip sets drama_only = true in query filters and narrows to active drama rows
	var drama_chip := w.find_child("FinderActiveDramaToggle", true, false) as Button
	assert_true(drama_chip != null, "Active Drama toggle chip exists")
	w.set_drama_only(true)
	assert_true(bool(w.get_state_summary()["drama_only"]), "state summary tracks drama_only = true")
	assert_true(bool(w._build_query_filters().get("drama_only", false)), "query filters pass drama_only = true")
	assert_eq(int(w.get_state_summary()["total_count"]), 5, "Active Drama chip shows exact 5 active arc/milestone cultivators")
	w.set_drama_only(false)

	# 4. 720p Compact Row Density: >= 4 full character rows visible inside compact 520x500 finder viewport!
	await get_tree().process_frame
	await get_tree().process_frame
	var full_vis: int = w.get_viewport_visible_row_count()
	assert_true(full_vis >= 4, "720p compact CharacterFinderWindow displays >= 4 full rows (got %d)" % full_vis)
	assert_true(w.get_combined_minimum_size().x <= 540.0, "compact min width stays <= 540 px with new filters")


func test_renders_drama_label_accent_pill_instead_of_quiet_when_has_drama() -> void:
	var w := _mount_finder("en", Vector2(1180, 680))
	w._apply_query_payload({
		"total_count": 2,
		"total_pages": 1,
		"page": 0,
		"rows": [
			{
				"person_id": "npc_drama_only",
				"name": "Lâm Kiếm Phong",
				"alive": true,
				"realm_index": 2,
				"stage": 1,
				"sect_id": "s_tx",
				"sect_name": "Thiên Xu Kiếm Tông",
				"age": 84.0,
				"lifespan": 400.0,
				"active_arc_label": "",
				"active_milestone_label": "",
				"has_drama": true,
				"drama_label": "Blood Feud",
				"memory_count": 4,
			},
			{
				"person_id": "npc_quiet_only",
				"name": "Trần Thanh Vân",
				"alive": true,
				"realm_index": 1,
				"stage": 0,
				"sect_id": "",
				"sect_name": "",
				"age": 42.0,
				"lifespan": 200.0,
				"active_arc_label": "",
				"active_milestone_label": "",
				"has_drama": false,
				"drama_label": "",
				"memory_count": 0,
			},
		],
	})
	await get_tree().process_frame
	assert_eq(w._row_controls.size(), 2)
	var row_drama: Control = w._row_controls[0]
	var row_quiet: Control = w._row_controls[1]
	var drama_pill: Control = row_drama.find_child("DramaPill", true, false) as Control
	var drama_lbl: Label = row_drama.find_child("ArcLabel", true, false) as Label
	assert_true(drama_pill != null, "row with drama_label renders subtle DramaPill accent badge")
	assert_true(drama_lbl != null and drama_lbl.text == "Blood Feud", "renders drama_label ('Blood Feud') instead of 'Quiet' (got '%s')" % (drama_lbl.text if drama_lbl else "null"))
	var quiet_lbl: Label = row_quiet.find_child("ArcLabel", true, false) as Label
	assert_true(quiet_lbl != null and quiet_lbl.text == "Quiet", "row with has_drama=false renders 'Quiet' (got '%s')" % (quiet_lbl.text if quiet_lbl else "null"))


func test_momentum_reason_sublabel_tooltip_and_widened_arc_column_fit() -> void:
	var w := _mount_finder("en", Vector2(1180, 680))
	w.set_sort("momentum")
	w._apply_query_payload({
		"total_count": 1,
		"total_pages": 1,
		"page": 0,
		"rows": [
			{
				"person_id": "npc_rising_1",
				"name": "Lâm Thanh Phong",
				"alive": true,
				"realm_index": 2,
				"stage": 2,
				"sect_id": "s_tx",
				"sect_name": "Thiên Xu Kiếm Tông",
				"age": 38.0,
				"lifespan": 400.0,
				"active_arc_label": "",
				"active_milestone_label": "",
				"has_drama": true,
				"drama_label": "Claim Sect Elder Seat",
				"momentum_score": 84.5,
				"momentum_reason": "Broke into Core Formation at age 38",
				"memory_count": 6,
			},
		],
	})
	await get_tree().process_frame
	assert_eq(w._row_controls.size(), 1)
	var row0: Control = w._row_controls[0]
	var mom_lbl: Label = row0.find_child("MomentumReasonLabel", true, false) as Label
	assert_true(mom_lbl != null, "Rising Fastest sort renders compact MomentumReasonLabel sub-label")
	assert_eq(mom_lbl.text, "Broke into Core Formation at age 38")

	var name_btn: Button = row0.find_child("NameBtn_npc_rising_1", true, false) as Button
	var name_tip: Variant = name_btn.get_meta(TooltipLayer.META, null) if name_btn != null else null
	assert_true(name_tip is Dictionary, "row name button registers TooltipLayer metadata")
	if name_tip is Dictionary:
		assert_true(
			str((name_tip as Dictionary).get("summary", "")).contains("Broke into Core Formation at age 38"),
			"row tooltip includes momentum_reason: %s" % str((name_tip as Dictionary).get("summary", ""))
		)

	# Widened COL_W_ARC >= 180 px ensures 'Claim Sect Elder Seat' fits without mid-word clipping
	var arc_hdr: Control = w.find_child("ColHead_arc", true, false) as Control
	var drama_pill: Control = row0.find_child("DramaPill", true, false) as Control
	assert_true(arc_hdr != null and arc_hdr.custom_minimum_size.x >= 180.0, "COL_W_ARC widened >= 180 px (got %.1f)" % (arc_hdr.custom_minimum_size.x if arc_hdr else 0.0))
	assert_true(drama_pill != null and drama_pill.custom_minimum_size.x >= 180.0, "DramaPill widened >= 180 px so 'Claim Sect Elder Seat' never clips")


func test_cycle9_compact_icon_tooltips_and_spelled_out_realm_stage() -> void:
	for locale_code in ["en", "vi"]:
		var w := _mount_finder(locale_code, Vector2(540, 640))
		w.set_compact_mode(true)
		w._observer_mode = true
		w._sandbox_mode = true
		w._apply_query_payload({
			"total_count": 1,
			"total_pages": 1,
			"page": 0,
			"rows": [
				{
					"person_id": "npc_ht_late",
					"name": "Hàn Tử Ngưu",
					"alive": true,
					"realm_index": 4,
					"stage": 2,
					"sect_id": "",
					"sect_name": "",
					"place_name": "Thiên Xu Sơn",
					"age": 824.0,
					"lifespan": 2000.0,
					"memory_count": 0,
					"watched": false,
				},
			],
		})
		await get_tree().process_frame
		assert_eq(w._row_controls.size(), 1)
		var row0: Control = w._row_controls[0]
		var sub1 := row0.find_child("CompactSubPrimary", true, false) as Label
		assert_true(sub1 != null, "CompactSubPrimary exists (%s)" % locale_code)
		var expected_realm: String = "Deity Transf. · Late" if locale_code == "en" else "Hóa Thần hậu kỳ"
		assert_true(sub1.text.contains(expected_realm), "compact realm spells out '%s' (got '%s')" % [expected_realm, sub1.text])
		assert_false(sub1.text.contains("HT 3"), "never displays cryptic 'HT 3' (%s)" % locale_code)
		var sub1_tip: Variant = sub1.get_meta(TooltipLayer.META, null)
		assert_true(sub1_tip is Dictionary and str((sub1_tip as Dictionary).get("summary", "")) != "", "CompactSubPrimary carries hover legend tooltip (%s)" % locale_code)

		for btn_name in ["WatchBtn_npc_ht_late", "LocateBtn_npc_ht_late", "InterveneBtn_npc_ht_late"]:
			var b := row0.find_child(btn_name, true, false) as Button
			assert_true(b != null, "%s exists in compact mode (%s)" % [btn_name, locale_code])
			assert_eq(b.text, "", "compact icon-only button has zero clipped glyph text (%s)" % btn_name)
			assert_true(b.icon != null, "compact icon-only button has painted icon (%s)" % btn_name)
			var tip_v: Variant = b.get_meta(TooltipLayer.META, null)
			assert_true(tip_v is String and str(tip_v).strip_edges() != "", "compact button %s carries localized TooltipLayer tip (%s)" % [btn_name, locale_code])
		assert_true(w.get_combined_minimum_size().x <= 540.0, "compact width <= 540 px (%s)" % locale_code)
