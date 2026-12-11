extends DaoTestSuite
## Stage 3B Runtime L10n Regression Suite (`MP-06` P0 & `MP-35` P2):
## 1. EN legacy pulses (`co_duyen_*`, `tien_kiep_*`, core pulses) & `ev_dao_glimpse_insight` render crisp EN.
## 2. `en.po` Mercy prompt, Quests/News strings, spec-jargon scrubs (`en.po` & `vi.po`), compact EN short labels,
##    `TribulationScreen` site-tag copy (`UV-09`), and `CentreWindow._situation_label` (`UV-10`).
## 3. Zero `_is_en()` / `.begins_with("en")` switches across all 8 UI windows.
## 4. `Loc.render_chronicle()` localizes `world_scripted_events` and `cast_life_events` (`arrival.*`, `courtship.*`,
##    and tokenized `scenario.*`) across EN, VI, and `en_PSEUDO`.
## 5. `GameSession._news_lines()` / `_news_line_meta()` & `CentreWindow.format_summary_line()` eliminate raw
##    `"[tin đồn] "` and raw VI `ev.text` leaks in Season Summary.

const _CentreWindow := preload("res://src/ui/windows/centre_window.gd")

static var _small_gd: GameData = null
var _orig_ts_locale: String = ""


func before_test() -> void:
	_orig_ts_locale = TranslationServer.get_locale()


func after_test() -> void:
	HudReadouts.set_active_loc(null)
	if _orig_ts_locale != "":
		TranslationServer.set_locale(_orig_ts_locale)


static func _gd_small() -> GameData:
	if _small_gd != null:
		return _small_gd
	var base: GameData = TestFixtures.game_data()
	var files_copy: Dictionary = base.registry.files().duplicate()
	var wg: Dictionary = base.file("world_generation").duplicate(true)
	wg["people"]["world_cultivators"] = 12
	wg["people"]["world_cultivators_min"] = 0
	files_copy["world_generation"] = wg
	var rk: Dictionary = base.file("combat_rankings").duplicate(true)
	rk["enabled"] = false
	files_copy["combat_rankings"] = rk
	var gd := GameData.new()
	gd.setup(DataRegistry.from_files(files_copy))
	_small_gd = gd
	return gd


func _make_loc(locale_code: String) -> Loc:
	var gd := _gd_small()
	var l := Loc.new(
		gd.file("l10n_config"),
		TranslationDomain.new(),
		"res://assets/l10n/ui",
		"res://assets/data/l10n",
		gd
	)
	l.set_locale(locale_code)
	return l


func test_en_pulses_and_dao_glimpse_are_clean_english() -> void:
	var loc_en := _make_loc("en")
	var loc_vi := _make_loc("vi")

	var en_doc: Dictionary = loc_en.load_overlay_document("events_templates")
	var vi_doc: Dictionary = loc_vi.load_overlay_document("events_templates")
	var en_recs: Dictionary = Dictionary(en_doc.get("records", {}))
	var vi_recs: Dictionary = Dictionary(vi_doc.get("records", {}))

	var legacy_ids := [
		"lao_gia_ban_thao",
		"cuop_tu_chan_duong",
		"linh_thao_hoang_da",
		"dong_phu_co",
		"yeu_thu",
		"don_ngo",
		"co_duyen_chi_diem",
		"co_duyen_linh_duoc",
		"co_duyen_di_dan",
		"co_duyen_ngo_dao",
		"tien_kiep_co_nhan",
		"tien_kiep_cuu_thu",
		"tien_kiep_di_vat",
		"loan_collection",
		"provoke_duel",
		"threat_ambush",
		"on_talk_spared_rival",
	]
	for tid in legacy_ids:
		assert_true(en_recs.has(tid), "en events_templates contains %s" % tid)
		var rec_en: Dictionary = Dictionary(en_recs.get(tid, {}))
		var rec_vi: Dictionary = Dictionary(vi_recs.get(tid, {}))
		var t_en: String = str(rec_en.get("title", ""))
		var b_en: String = str(rec_en.get("text", ""))
		var t_vi: String = str(rec_vi.get("title", ""))
		var b_vi: String = str(rec_vi.get("text", ""))
		assert_false(t_en.is_empty(), "%s EN title non-empty" % tid)
		assert_false(b_en.is_empty(), "%s EN text non-empty" % tid)
		assert_true(t_en != t_vi, "%s EN title differs from VI (%s)" % [tid, t_en])
		assert_true(b_en != b_vi, "%s EN text differs from VI" % tid)
		assert_false(b_en.begins_with("['"), "%s EN text is clean prose, not stringified list" % tid)
		assert_true(
			rec_en.get("choices") is Array and not (rec_en["choices"] as Array).is_empty(),
			"%s EN record includes translated choices" % tid
		)

	var cult_en_doc: Dictionary = loc_en.load_overlay_document("events_cultivation")
	var cult_en: Dictionary = Dictionary(Dictionary(cult_en_doc.get("records", {})).get("ev_dao_glimpse_insight", {}))
	assert_false(cult_en.is_empty(), "en events_cultivation contains ev_dao_glimpse_insight")
	assert_eq(str(cult_en.get("title", "")), "Glimpse of The Way", "ev_dao_glimpse_insight EN title")
	assert_false(str(cult_en.get("text", "")).contains("tĩnh tọa"), "ev_dao_glimpse_insight EN text has no raw VI")
	assert_true(
		cult_en.get("choices") is Array and (cult_en["choices"] as Array).size() == 2,
		"ev_dao_glimpse_insight EN has 2 translated choices"
	)


func test_en_po_mercy_prompt_jargon_scrub_short_labels_and_situations() -> void:
	var loc_en := _make_loc("en")
	var loc_vi := _make_loc("vi")

	# Post-duel Mercy prompt & tooltips in EN
	var mercy_q: String = loc_en.t("ui.centre.a_bai_tran_nguoi_chon_tha_mang_hay_ket_lieu", {"p0": "Triệu Vũ"})
	assert_true(mercy_q.contains("defeated") and mercy_q.contains("spare"), "EN Mercy prompt localized: %s" % mercy_q)
	assert_false(mercy_q.contains("đã bại trận"), "EN Mercy prompt has no raw VI")
	var spare_tip: String = loc_en.t("ui.centre.giu_lai_tinh_mang_oi_thu_ghi_dau_an_oan_spar")
	assert_false(spare_tip.contains("spared_by") or spare_tip.contains("Giữ lại"), "EN Mercy spare tip clean")
	var kill_tip: String = loc_en.t("ui.centre.oan_tuyet_sinh_co_cua_oi_thu_ghi_vao_su_ky_t")
	assert_false(kill_tip.contains("Đoạn tuyệt"), "EN Mercy execute tip clean")
	assert_eq(loc_en.t("ui.centre.khong_the_chon", {"p0": "Low qi"}), "Cannot choose: Low qi")
	assert_eq(loc_en.t("ui.centre.tha_mang_spare"), "Spare")
	assert_eq(loc_en.t("ui.centre.ket_lieu_kill"), "Execute")
	assert_eq(loc_en.t("ui.quests.tai", {"p0": "Jade Peak"}), "At: Jade Peak")
	assert_false(loc_en.t("ui.achievements.header.tip").contains("user://"), "achievements tip scrubbed of user://")
	assert_false(loc_en.t("ui.refining.advisory.personal_bound").contains("bound: true"), "EN refining tip scrubbed")
	assert_false(loc_vi.t("ui.refining.advisory.personal_bound").contains("bound: true"), "VI refining tip scrubbed")

	# CentreWindow situation labels (UV-10)
	assert_eq(_CentreWindow._situation_label("foreseen", loc_en), "Foreseen")
	assert_eq(_CentreWindow._situation_label("ambush", loc_en), "Ambush")
	assert_eq(_CentreWindow._situation_label("blind", loc_en), "Caught Off Guard")
	assert_eq(_CentreWindow._situation_label("foreseen", loc_vi), "Chủ động")
	assert_eq(_CentreWindow._situation_label("ambush", loc_vi), "Phục kích")
	assert_eq(_CentreWindow._situation_label("blind", loc_vi), "Bất ngờ")

	# Spec-jargon scrub across EN and VI
	var jargon_checks := [
		["ui.abode.from_cave_abode_md", {"p0": "upkeep"}],
		["ui.abode.b_remaining_p_none_active_plots", {"p0": 2, "p1": 10, "p2": 3}],
		["ui.barter.direct_trade_eligibility_30", {}],
		["ui.barter.formula_g_raw_no_haggle", {}],
		["ui.news.ghi_nhan_bien_co_cua_nhan_vat_a_quen_biet_su", {}],
		["ui.quests.ngan_sach_bi_khoa_co_inh_ngay_khi_nhan_uy_th", {}],
		["ui.inv.ac_tg_26_resale_preview_charges_capped_offer", {"p0": 2, "p1": 3, "p2": 66}],
	]
	var banned_substrings := ["cave-abode.md", "AC-EV-36", "AC-TG-26", "Formula A", "Formula G", "B_remaining", "P_none", "(#30)"]
	for pair in jargon_checks:
		var k: String = str(pair[0])
		var params: Dictionary = pair[1] as Dictionary
		for loc_inst in [loc_en, loc_vi]:
			var rendered: String = loc_inst.t(k, params)
			for bad in banned_substrings:
				assert_false(rendered.contains(bad), "%s (%s) scrubbed of %s -> %s" % [k, loc_inst.active_locale(), bad, rendered])

	# Compact EN short labels (MP-35)
	assert_eq(loc_en.t("ui.char.craft.khi_dao"), "Artifact Refining")
	assert_eq(loc_en.t("ui.char.craft.phu_dao"), "Talisman Art")
	assert_eq(loc_en.t("ui.char.heavenly_tribulation_thien_kiep"), "Heavenly Tribulation")
	assert_eq(loc_en.t("odds.band.overwhelming"), "Overwhelming")
	assert_eq(loc_en.t("ui.achievements.title"), "Achievements")
	assert_eq(loc_en.t("ui.map.spirit_stones_linh_thach"), "Spirit Stones")

	# Tribulation Vein copy (UV-09)
	assert_true(loc_en.t("ui.trib.ground_tags") != "Ground tags", "Tribulation ground_tags copy polished")
	assert_true(loc_en.t("ui.trib.site_tag.vein").contains("Spirit Vein"), "Tribulation vein tag localized cleanly")


func test_zero_is_en_switches_in_ui_windows() -> void:
	var windows := [
		"res://src/ui/windows/quests_window.gd",
		"res://src/ui/windows/succession_screen.gd",
		"res://src/ui/windows/codex_window.gd",
		"res://src/ui/windows/companion_material_picker.gd",
		"res://src/ui/windows/centre_window.gd",
		"res://src/ui/windows/beasts_window.gd",
		"res://src/ui/windows/tribulation_screen.gd",
		"res://src/ui/windows/news_window.gd",
	]
	for wpath in windows:
		var src: String = FileAccess.get_file_as_string(wpath)
		assert_false(src.is_empty(), "read %s" % wpath)
		assert_false(src.contains("func _is_en("), "%s has no func _is_en(" % wpath)
		assert_false(src.contains("_is_en("), "%s has no _is_en() calls" % wpath)
		assert_false(src.contains(".begins_with(\"en\")"), "%s has no .begins_with(\"en\") checks" % wpath)


func test_render_chronicle_localizes_swe_and_cast_life_overlays() -> void:
	var loc := _make_loc("en")

	# 1. Scripted World Event (world_scripted_events)
	var swe_ev := {
		"id": "ev_swe_test",
		"year": 1204,
		"season": 3,
		"type": "scripted_world_event",
		"text": "Đông năm 1204, hầm đá sâu dưới Trận Thạch Khoáng bất ngờ sập dầm giữa ca khai thác.",
		"data": {
			"id": "SWE-free-1204-dps-a",
			"scripted_event_id": "free-1204-dps",
			"branch_id": "a",
			"text_vi": "Đông năm 1204, hầm đá sâu dưới Trận Thạch Khoáng bất ngờ sập dầm giữa ca khai thác.",
			"text_en": "In winter 1204, fallback inline EN.",
		},
	}
	var swe_en: String = loc.render_chronicle(swe_ev)
	assert_true(swe_en.contains("Array-Stone Mine"), "SWE renders EN overlay: %s" % swe_en)
	assert_false(swe_en.contains("fallback inline"), "SWE prefers world_scripted_events overlay over inline")

	loc.set_locale("vi")
	var swe_vi: String = loc.render_chronicle(swe_ev)
	assert_true(swe_vi.contains("Trận Thạch Khoáng"), "SWE renders VI overlay: %s" % swe_vi)

	loc.set_locale(Loc.PSEUDO_LOCALE)
	var swe_ps: String = loc.render_chronicle(swe_ev)
	assert_true(swe_ps.begins_with("««") and swe_ps.ends_with("»»"), "SWE pseudo-localizes cleanly")

	# 2. CastLife Arrival (cast_life_events -> arrival.<cast_key>)
	loc.set_locale("en")
	var arr_ev := {
		"id": "ev_cl_arr",
		"year": 1213,
		"season": 0,
		"type": "cast_arrival",
		"text": "Sau cơn Hàn Triều năm 1213...",
		"data": {
			"id": "CL-ARR-to_ngan_tuyet-1213-0",
			"cast_life": true,
			"arrival": true,
			"cast_key": "to_ngan_tuyet",
		},
	}
	var arr_en: String = loc.render_chronicle(arr_ev)
	assert_true(arr_en.contains("Glacier Cold-Tide"), "CastLife arrival renders EN overlay: %s" % arr_en)
	loc.set_locale("vi")
	var arr_vi: String = loc.render_chronicle(arr_ev)
	assert_true(arr_vi.contains("Hàn Triều"), "CastLife arrival renders VI overlay: %s" % arr_vi)

	# 3. CastLife Courtship (cast_life_events -> courtship.<id>.s<stage>.<branch>)
	loc.set_locale("en")
	var crt_ev := {
		"id": "ev_cl_crt",
		"year": 1215,
		"season": 1,
		"type": "cast_courtship",
		"text": "Người qua đò Cửu Khúc...",
		"data": {
			"id": "CL-CRT-court_01_dusk_and_storm-S1-spark_default",
			"cast_life": true,
			"courtship": true,
			"courtship_id": "court_01_dusk_and_storm",
			"stage": 1,
			"branch_id": "spark_default",
		},
	}
	assert_true(loc.render_chronicle(crt_ev).contains("River ferrymen"), "CastLife courtship renders EN overlay")

	# 4. CastLife Scenario with tokens extracted automatically from interpolated text_en
	var sc_ev := {
		"id": "ev_cl_sc",
		"year": 1220,
		"season": 2,
		"type": "cast_life",
		"text": "Raw VI fallback",
		"data": {
			"id": "CL-cl_exp_01-1220-2",
			"cast_life": true,
			"scenario_id": "cl_exp_01",
			"outcome_id": "triumph",
			"text_en": "Following fallen-star veins into ancient ruins near Starfall Ridge, Lâm Thanh, Hàn Vũ, and Chu Kỳ harmonized a seven-star locking array. Lâm Thanh claimed an intact star-iron astrolabe mirror while the trio split the remaining Spirit Stones as fast allies.",
		},
	}
	loc.set_locale("en")
	var sc_en: String = loc.render_chronicle(sc_ev)
	assert_true(sc_en.contains("Starfall Ridge") and sc_en.contains("Lâm Thanh"), "CastLife scenario EN preserves actors/place")
	assert_false(sc_en.contains("{a}") or sc_en.contains("{place}"), "CastLife scenario EN has 0 unresolved tokens")
	loc.set_locale("vi")
	var sc_vi: String = loc.render_chronicle(sc_ev)
	assert_true(sc_vi.contains("Lâm Thanh") and sc_vi.contains("Starfall Ridge"), "CastLife scenario VI substitutes extracted tokens: %s" % sc_vi)
	assert_true(sc_vi.contains("mạch sao rơi"), "CastLife scenario VI uses cast_life_events VI template")
	assert_false(sc_vi.contains("{a}") or sc_vi.contains("{place}"), "CastLife scenario VI has 0 unresolved tokens")


func test_season_summary_news_lines_localize_without_tin_don_leak() -> void:
	var gd := _gd_small()
	var s: GameSession = TestFixtures.cached_session(
		8802,
		{"mode": "roll", "name": "Summary Probe", "gender": "male", "origin": "tan_tu"},
		gd
	)
	var eid: String = s.db.log_event(
		1204,
		3,
		"scripted_world_event",
		"Đông năm 1204, hầm đá sâu dưới Trận Thạch Khoáng bất ngờ sập dầm.",
		[],
		[],
		[],
		{
			"id": "SWE-free-1204-dps-a",
			"scripted_event_id": "free-1204-dps",
			"branch_id": "a",
		}
	)

	var loc := _make_loc("en")
	HudReadouts.set_active_loc(loc)
	var en_lines: Array = s._news_lines([eid])
	assert_eq(en_lines.size(), 1, "one EN summary rumour line")
	var en_line: String = str(en_lines[0])
	assert_true(en_line.begins_with("  [Rumour] "), "EN Season Summary uses [Rumour] prefix: %s" % en_line)
	assert_false(en_line.contains("[tin đồn]"), "EN Season Summary never leaks [tin đồn]")
	assert_true(en_line.contains("Array-Stone Mine"), "EN Season Summary renders localized SWE chronicle")

	var en_meta: Array = s._news_line_meta([eid], 3, [])
	assert_eq(en_meta.size(), 1)
	assert_eq(str((en_meta[0] as Dictionary).get("kind", "")), "rumor")
	assert_false(str((en_meta[0] as Dictionary).get("text", "")).contains("[tin đồn]"))

	loc.set_locale("vi")
	var vi_lines: Array = s._news_lines([eid])
	var vi_line: String = str(vi_lines[0])
	assert_true(vi_line.begins_with("  [Tin đồn] "), "VI Season Summary uses [Tin đồn] prefix: %s" % vi_line)
	assert_true(vi_line.contains("Trận Thạch Khoáng"), "VI Season Summary renders localized VI SWE chronicle")

	# Legacy [tin đồn] lines (e.g. from MapChange) also rewrite cleanly in CentreWindow.format_summary_line
	loc.set_locale("en")
	var rewritten: String = _CentreWindow.format_summary_line("  [tin đồn] Rumour about a portal.", loc)
	assert_eq(rewritten, "  [Rumour] Rumour about a portal.", "format_summary_line rewrites legacy [tin đồn] prefix")


func test_codex_window_book_beasts_resolves_world_history_overlays() -> void:
	var cw: CodexWindow = auto_free(CodexWindow.new())
	var loc_vi := _make_loc("vi")
	cw.loc = loc_vi
	add_child(cw)
	var view := {
		"total_entries": 1,
		"lives_count": 0,
		"books": [
			{
				"id": Codex.BOOK_BEASTS,
				"name": "Spirit Beasts",
				"seen": 0,
				"known": 1,
				"total": 1,
				"entries": [
					{
						"id": "tieu_loan",
						"title": "Tiểu Loan",
						"desc": "Raw EN fallback backstory",
						"level": CodexStore.LEVEL_KNOWN,
					}
				],
			}
		],
	}
	cw.show_view(view, Codex.BOOK_BEASTS, false)
	var vi_texts: PackedStringArray = PackedStringArray()
	for l in cw.find_children("*", "Label", true, false):
		vi_texts.append((l as Label).text)
	var joined_vi: String = "\n".join(vi_texts)
	assert_true(joined_vi.contains("Thanh Loan"), "CodexWindow BOOK_BEASTS renders VI beast title overlay: %s" % joined_vi)
	assert_false(joined_vi.contains("Raw EN fallback backstory"), "CodexWindow BOOK_BEASTS replaces raw EN fallback with VI backstory overlay")
