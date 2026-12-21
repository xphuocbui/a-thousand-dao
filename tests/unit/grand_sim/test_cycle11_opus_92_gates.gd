extends DaoTestSuite
## Cycle 11 — Opus 92%+ Quality Gate Regression Test Suite.
## Covers all 5 required Cycle 11 gates plus Cycle 11 QA harness accuracy helpers:
##   (a) 720p VI GodModeDrawer Tab 6 `Rules & Forge` has zero truncated slider labels.
##   (b) Drawn-war coda never uses winner/conqueror language (EN & VI).
##   (c) Single fronted clause rule in `ProseComposer`.
##   (d) `sect_defect` is NOT emitted on peaceful vassal founding or sect shatter.
##   (e) `ht_ascensions_total` reads `data.text_params.realm_index` (matching `WorldTickerDemographics`).
##   (f) QA harness guards: post-death life-beat filter, same-season war-end+treaty paired dup lint,
##       Vietnamese Dao-name leak lint, and `crawl_ui.gd` bare vs annotated VI-in-EN classifier.

const _Soak := preload("res://tools/qa/phase4_gate2_soak.gd")
const _Prose := preload("res://src/gameplay/world/prose_composer.gd")
const _GodModeDrawer := preload("res://src/ui/windows/god_mode_drawer.gd")
const _CrawlUi := preload("res://tools/qa/crawl_ui.gd")

const _FRONTED_LEAD_PATTERNS_EN := [
	"^beaten on the field,",
	"^following\\b[^,]{1,48},",
	"^after\\b[^,]{1,48},",
	"^having\\b[^,]{1,48},",
	"^driven\\b[^,]{1,48},",
	"^forced\\b[^,]{1,48},",
	"^shattered\\b[^,]{1,48},",
]

const _DRAWN_WAR_BANNED_EN := [
	"the winner",
	"marked the winner",
	"marking the winner",
	"conqueror",
	"triumphed over",
	"clear victor",
	"achieved victory",
	"claimed the crown",
]

const _DRAWN_WAR_BANNED_VI := [
	"kẻ thắng",
	"bên thắng",
	"người chiến thắng",
	"đắc thắng",
	"kẻ chinh phục",
]


func _loc_en() -> Loc:
	return TestFixtures.test_loc("en", game_data())


func _loc_vi() -> Loc:
	return TestFixtures.test_loc("vi", game_data())


func _make_person(pid: String, name_s: String, extra: Dictionary = {}) -> Dictionary:
	var rec := {
		"id": pid,
		"name": name_s,
		"alive": true,
		"is_beast": false,
		"is_player": false,
		"cast_key": "c11_test_" + pid,
		"realm_index": 3,
		"stage": 1,
		"age": 80.0,
		"sect_id": "s1",
		"sect_rank": "truong_lao",
		"location_id": "l1",
		"linh_thach": 1000.0,
		"power": 1200.0,
		"npc_traits": {"personality": ["calm"], "gained": []},
	}
	for k in extra:
		rec[k] = extra[k]
	return rec


# ---------------------------------------------------------------------------
# (a) 720p VI GodModeDrawer — Zero Truncated Slider Labels
# ---------------------------------------------------------------------------


func test_c11_a_720p_vi_god_mode_drawer_zero_truncated_slider_labels() -> void:
	var gd: GameData = game_data()
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	track_session(s)
	var boot: Dictionary = s.new_game(11, {}, null, "observer")
	assert_true(bool(boot.get("ok", false)), "observer boot ok")
	s.enable_sandbox_mode()

	var svp: SubViewport = auto_free(SubViewport.new())
	svp.size = Vector2i(1280, 720)
	svp.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(svp)

	var drawer: _GodModeDrawer = _GodModeDrawer.new()
	svp.add_child(drawer)
	drawer.setup(s, _loc_vi())
	# Match actual GodModeDrawer fixed width (`DRAWER_WIDTH = 340.0`) inside a 1280x720 viewport.
	drawer.custom_minimum_size = Vector2(_GodModeDrawer.DRAWER_WIDTH, 720.0)
	drawer.size = Vector2(_GodModeDrawer.DRAWER_WIDTH, 720.0)
	drawer.select_tab("rules_forge")
	drawer._fold_states["rf_storyteller"] = false
	drawer.refresh_from_session(s)
	drawer._rebuild_active_tab()
	await get_tree().process_frame
	await get_tree().process_frame

	var slider_rows: Array[Node] = drawer.find_children("*", "HSlider", true, false)
	assert_true(slider_rows.size() >= 4, "Rules & Forge exposes storyteller sliders (got %d)" % slider_rows.size())

	var truncated: Array[String] = []
	for sl_node in slider_rows:
		var row_parent: Node = sl_node.get_parent()
		if row_parent == null:
			continue
		for sib in row_parent.get_children():
			if sib is Label:
				var lbl := sib as Label
				if not lbl.visible:
					continue
				if lbl.text.ends_with("...") or lbl.text.ends_with("…") or _CrawlUi.is_label_truncated(lbl):
					truncated.append("%s: '%s' (size=%.1fx%.1f overrun=%d)" % [lbl.name, lbl.text, lbl.size.x, lbl.size.y, lbl.text_overrun_behavior])
		# Also inspect parent VBox row header labels directly above each slider.
		var outer_parent: Node = row_parent.get_parent()
		if outer_parent != null:
			for child in outer_parent.get_children():
				if child is Label and (child as Label).visible:
					var hdr := child as Label
					if hdr.text.ends_with("...") or hdr.text.ends_with("…") or _CrawlUi.is_label_truncated(hdr):
						truncated.append("%s: '%s' (size=%.1fx%.1f overrun=%d)" % [hdr.name, hdr.text, hdr.size.x, hdr.size.y, hdr.text_overrun_behavior])

	assert_eq(truncated.size(), 0, "720p VI GodModeDrawer slider labels must not truncate: %s" % str(truncated))


# ---------------------------------------------------------------------------
# (b) Drawn-War Coda Never Uses Winner / Conqueror Language
# ---------------------------------------------------------------------------


func test_c11_b_drawn_war_coda_never_uses_winner_language() -> void:
	var loc_en := _loc_en()
	var loc_vi := _loc_vi()
	var bad_hits: Array[String] = []
	for i in 30:
		var slots := {
			"sect": "Thiên Xu Tông",
			"other_sect": "Băng Tâm Các",
			"sect_id": "s1",
			"other_sect_id": "s2",
			"winner_sect_id": "",
			"outcome": "draw",
			"result": "stalemate",
			"stalemate": true,
			"place": "Thanh Hà Trấn",
		}
		var eid: String = "c11_draw_war_%02d" % i
		var en_s: String = _Prose.compose_for_locale(loc_en, "sect_war_ended", slots, eid, "en")
		var vi_s: String = _Prose.compose_for_locale(loc_vi, "sect_war_ended", slots, eid, "vi")
		var en_low: String = en_s.to_lower()
		var vi_low: String = vi_s.to_lower()
		for b_en in _DRAWN_WAR_BANNED_EN:
			if en_low.contains(b_en):
				bad_hits.append("EN[%s] '%s': %s" % [eid, b_en, en_s])
		for b_vi in _DRAWN_WAR_BANNED_VI:
			if vi_low.contains(b_vi):
				bad_hits.append("VI[%s] '%s': %s" % [eid, b_vi, vi_s])
	assert_eq(bad_hits.size(), 0, "drawn war must never attach winner/conqueror codas: %s" % str(bad_hits.slice(0, 6)))


# ---------------------------------------------------------------------------
# (c) Single Fronted Clause Rule in ProseComposer
# ---------------------------------------------------------------------------


func test_c11_c_prose_composer_single_fronted_clause() -> void:
	var loc_en := _loc_en()
	var re_double_front := RegEx.new()
	re_double_front.compile("(?i)^(?:when|while|as|after|before|amid|amidst|beneath|under|through|along|across)\\b[^,.—;!?]{3,70},\\s+(?:beaten on the field|following|having|driven|forced|shattered|scarred|wounded|pressed|caught|cornered)\\b[^,.—;!?]{0,48},")

	var violations: Array[String] = []
	var ctx: Dictionary = _Prose.new_dedupe_ctx("headline")
	for cid in ["sect_war_ended", "sect_war_failed", "sect_truce", "coloc_duel", "ruin_formed"]:
		for i in 20:
			var sl := {
				"actor": "Hàn Lập",
				"target": "Lệ Phi Vũ",
				"sect": "Thiên Xu Tông",
				"other_sect": "Băng Tâm Các",
				"place": "Thanh Hà Trấn",
				"outcome": "draw" if cid == "sect_war_ended" else "lethal",
				"winner_sect_id": "",
			}
			var en_s: String = _Prose.compose_for_locale(loc_en, cid, sl, "c11_front_%s_%02d" % [cid, i], "en", ctx)
			if re_double_front.search(en_s) != null:
				violations.append("%s#%d: %s" % [cid, i, en_s])
	assert_eq(violations.size(), 0, "ProseComposer must emit at most one fronted clause per sentence: %s" % str(violations.slice(0, 6)))


# ---------------------------------------------------------------------------
# (d) `sect_defect` NOT Emitted on Peaceful Vassal Founding / Sect Shatter
# ---------------------------------------------------------------------------


func test_c11_d_sect_defect_not_emitted_on_vassal_or_shatter() -> void:
	var db := WorldDB.new()
	db.put("sects", {"id": "s1", "name": "Thiên Xu Tông", "status": "active", "kind": "great"})
	db.put("sects", {"id": "s2", "name": "Thanh Vân Phân Đường", "status": "active", "kind": "minor", "suzerain_id": "s1", "parent_sect_id": "s1"})
	db.put("sects", {"id": "s3", "name": "Xích Hỏa Cốc", "status": "shattered", "kind": "minor"})
	db._sim_abs_season = 4820

	# Scenario 1: Peaceful vassal founding transfer (s1 -> vassal s2 stamped `_sect_transfer_reason = "founded_vassal"`).
	var founder := _make_person("p_vassal", "Lâm Hiên", {"sect_id": "s1", "last_sect_id": "s1", "last_sect_rank": "truong_lao"})
	db.put("people", founder)
	var f_moved: Dictionary = db.get_record("people", "p_vassal")
	f_moved["sect_id"] = "s2"
	f_moved["sect_rank"] = "tong_chu"
	f_moved["_sect_transfer_reason"] = "founded_vassal"
	db.put("people", f_moved)

	var vassal_ll: Array = Array(db.peek_record("people", "p_vassal").get("life_ledger", []))
	var vassal_defects: int = 0
	for raw_e in vassal_ll:
		if raw_e is Dictionary and str((raw_e as Dictionary).get("kind", "")) == "sect_defect":
			vassal_defects += 1
	assert_eq(vassal_defects, 0, "peaceful vassal founding transfer must not emit sect_defect (ledger=%s)" % str(vassal_ll))

	# Scenario 2: Sect shatter release (s3 shattered -> sect_id becomes "" stamped `_sect_transfer_reason = "sect_shattered"`).
	var survivor := _make_person("p_shatter", "Tô Thanh", {"sect_id": "s3", "last_sect_id": "s3", "last_sect_rank": "truong_lao"})
	db.put("people", survivor)
	var s_released: Dictionary = db.get_record("people", "p_shatter")
	s_released["sect_id"] = ""
	s_released["sect_rank"] = ""
	s_released["_sect_transfer_reason"] = "sect_shattered"
	db.put("people", s_released)

	var shatter_ll: Array = Array(db.peek_record("people", "p_shatter").get("life_ledger", []))
	var shatter_defects: int = 0
	for raw_e2 in shatter_ll:
		if raw_e2 is Dictionary and str((raw_e2 as Dictionary).get("kind", "")) == "sect_defect":
			shatter_defects += 1
	assert_eq(shatter_defects, 0, "sect shatter departure must not emit sect_defect (ledger=%s)" % str(shatter_ll))

	# Scenario 3: Genuine voluntary defection (no peaceful/collapse reason) MUST still record sect_defect.
	var defector := _make_person("p_defect", "Cố Phi", {"sect_id": "s1", "last_sect_id": "s1", "last_sect_rank": "noi_mon"})
	db.put("people", defector)
	var d_moved: Dictionary = db.get_record("people", "p_defect")
	d_moved["sect_id"] = "s2"
	db.put("people", d_moved)

	var defect_ll: Array = Array(db.peek_record("people", "p_defect").get("life_ledger", []))
	var real_defects: int = 0
	for raw_e3 in defect_ll:
		if raw_e3 is Dictionary and str((raw_e3 as Dictionary).get("kind", "")) == "sect_defect":
			real_defects += 1
	assert_eq(real_defects, 1, "genuine defection must still emit sect_defect (ledger=%s)" % str(defect_ll))


# ---------------------------------------------------------------------------
# (e) `ht_ascensions_total` Reads `data.text_params.realm_index`
# ---------------------------------------------------------------------------


func test_c11_e_ht_ascensions_reads_text_params_realm_index() -> void:
	# Exact shape emitted by `WorldTickerDemographics.log_event` via `world_ticker_s2.gd:472`.
	var ev_ht_tp := {
		"type": "tick_breakthrough",
		"people": ["p42"],
		"data": {
			"text_key": "history.tick_breakthrough",
			"text_params": {"a": "p42", "realm": "Hóa Thần", "realm_index": 4},
		},
	}
	assert_eq(_Soak._extract_ev_realm_index(ev_ht_tp), 4, "extracts realm_index from data.text_params")
	assert_true(_Soak._is_ht_ascension_event(ev_ht_tp), "recognizes Hóa Thần breakthrough via text_params.realm_index")
	assert_eq(_Soak._extract_ht_ascension_pid(ev_ht_tp, "e999"), "p42", "extracts person id from text_params.a / people[0]")

	# Top-level realm_index still works too.
	var ev_ht_top := {
		"type": "realm_breakthrough",
		"data": {"person_id": "p77", "realm_index": 4, "from_realm_index": 3},
	}
	assert_eq(_Soak._extract_ev_realm_index(ev_ht_top), 4, "extracts top-level realm_index")
	assert_true(_Soak._is_ht_ascension_event(ev_ht_top), "recognizes top-level Hóa Thần breakthrough")
	assert_eq(_Soak._extract_ht_ascension_pid(ev_ht_top, "e888"), "p77", "extracts top-level person_id")

	# Non-HT breakthrough (realm_index 3) and already-HT breakthrough (from_realm_index 4) must be ignored.
	var ev_na := {
		"type": "tick_breakthrough",
		"people": ["p12"],
		"data": {"text_params": {"a": "p12", "realm_index": 3}},
	}
	assert_false(_Soak._is_ht_ascension_event(ev_na), "Nguyên Anh breakthrough is not a Hóa Thần ascension")
	var ev_already_ht := {
		"type": "tick_breakthrough",
		"people": ["p12"],
		"data": {"text_params": {"a": "p12", "realm_index": 4, "from_realm_index": 4}},
	}
	assert_false(_Soak._is_ht_ascension_event(ev_already_ht), "stage bump within Hóa Thần is not a new ascension")


# ---------------------------------------------------------------------------
# (f) Cycle 11 QA Harness Guards & Classifiers
# ---------------------------------------------------------------------------


func test_c11_f_qa_harness_guards_and_classifiers() -> void:
	# 1. Post-death beat filter (p1 s=5300 after death at s=5045).
	var filtered: Array = _Soak._filter_alive_turn_seasons([4900, 4980, 5045, 5300], 5045)
	assert_eq(filtered.size(), 3, "drops post-death s=5300 reference")
	assert_eq(int(filtered[2]), 5045, "keeps death season beat s=5045")

	# 2. Same-season same-sect-pair war_ended + treaty_signed paired headline detector.
	var dup_items := [
		{"id": "e1", "year": 1365, "season": 2, "type": "sect_war_ended", "sects": ["s1", "s2"], "data": {}},
		{"id": "e2", "year": 1365, "season": 2, "type": "sect_treaty_signed", "sects": ["s2", "s1"], "data": {}},
		{"id": "e3", "year": 1370, "season": 1, "type": "sect_treaty_signed", "sects": ["s1", "s2"], "data": {}},
	]
	var dup_res: Dictionary = _Soak._audit_duplicate_paired_top50(dup_items)
	assert_eq(int(dup_res.get("count", 0)), 1, "detects exact 1 same-season same-sect-pair war_ended+treaty_signed duplicate")

	# 3. Vietnamese Dao-name leak check in EN prose.
	assert_true(
		_Soak._has_vi_diacritic_leak_in_en("Doãn Thường Hi comprehended the Cân Bằng Dao.", ["Doãn Thường Hi"]),
		"catches capitalized Vietnamese Dao name 'Cân Bằng Dao' in EN"
	)
	assert_false(
		_Soak._has_vi_diacritic_leak_in_en("Doan Thuong Hi comprehended the Dao of Balance.", ["Doan Thuong Hi"]),
		"allows translated English 'Dao of Balance'"
	)

	# 4. `crawl_ui.gd` bare vs annotated VI-in-EN split.
	var c_ann: Dictionary = _CrawlUi.classify_vi_token_in_en("Foundation (Trúc Cơ)")
	assert_eq(str(c_ann.get("kind", "")), "annotated_vi_in_en", "parenthesized glossary annotation classified as annotated_vi_in_en")
	var c_bare1: Dictionary = _CrawlUi.classify_vi_token_in_en("Luyện Khí Sơ kỳ  0%")
	assert_eq(str(c_bare1.get("kind", "")), "bare_vi_in_en", "unannotated HUD realm classified as bare_vi_in_en")
	var c_bare2: Dictionary = _CrawlUi.classify_vi_token_in_en("• Toward Trúc Cơ: Trúc Cơ Đan needs (craft lesser pills)")
	assert_eq(str(c_bare2.get("kind", "")), "bare_vi_in_en", "unrelated later parens do not mask bare VI token")
	var c_clean: Dictionary = _CrawlUi.classify_vi_token_in_en("Qi Refining · Early  0%")
	assert_eq(str(c_clean.get("kind", "")), "", "clean EN realm returns empty classification")
