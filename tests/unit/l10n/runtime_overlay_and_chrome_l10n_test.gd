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
const _QueryMarket := preload("res://src/gameplay/session/query_market.gd")
const _MarketAuctions := preload("res://src/gameplay/economy/market_auctions.gd")

static var _small_gd: GameData = null
var _orig_ts_locale: String = ""


func before_test() -> void:
	super.before_test()
	_orig_ts_locale = TranslationServer.get_locale()
	WikiData.clear_cache()


func after_test() -> void:
	WikiData.clear_cache()
	HudReadouts.set_active_loc(null)
	if _orig_ts_locale != "":
		TranslationServer.set_locale(_orig_ts_locale)
	super.after_test()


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
	var s: GameSession = track_session(TestFixtures.cached_session(
		8802,
		{"mode": "roll", "name": "Summary Probe", "gender": "male", "origin": "tan_tu"},
		gd
	))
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


# === Market Owned/Learned Chrome, Beta Locales & Overlay Hygiene ===

func test_w2_09_zh_cn_labeled_beta_and_shared_po_keys_present() -> void:
	var gd := _gd_small()
	var cfg: Dictionary = gd.file("l10n_config")
	var profiles: Dictionary = Dictionary(cfg.get("locale_profiles", {}))
	var zh_prof: Dictionary = Dictionary(profiles.get("zh_CN", {}))
	assert_eq(str(zh_prof.get("native_name", "")), "简体中文 (Beta)", "zh_CN native_name labeled Beta")

	var loc_en := _make_loc("en")
	var loc_vi := _make_loc("vi")
	var shared_keys := [
		"ui.dao_do.unallocate_node",
		"ui.dao_do.unallocate_hint_pill",
		"ui.dao_do.unallocate_hint_stones",
		"ui.dao_do.unallocate_not_leaf",
		"ui.dao_do.unallocate_confirm",
		"ui.dao_do.refund_pill_btn",
		"ui.dao_do.refund_stones_btn",
		"ui.dao_do.respec_footer_note",
		"ui.succession.spiritual_root",
		"ui.succession.talents",
		"ui.succession.traits_perks",
		"ui.abode.plant_all",
		"ui.fight.decisive_clash_log",
		"ui.fight.belt_pill_triggered",
		"ui.fight.belt_pill_outcome",
		"ui.fight.blood_essence",
		"ui.settings.fight_speed",
		"ui.map.quicksave_ok",
		"ui.map.quickload_blocked_ironman",
		"ui.map.quickload_none",
		"ui.market.already_learned",
		"ui.market.owned_n",
		"ui.wiki.controls_shortcuts",
	]
	for k in shared_keys:
		assert_true(loc_en.has_key(k), "en.po has key %s" % k)
		assert_true(loc_vi.has_key(k), "vi.po has key %s" % k)
	assert_eq(loc_en.t("ui.market.already_learned"), "Already Learned", "EN already_learned")
	assert_eq(loc_vi.t("ui.market.already_learned"), "Đã học", "VI already_learned")
	assert_eq(loc_en.t("ui.market.owned_n", {"p0": 3}), "Owned: 3", "EN owned_n")
	assert_eq(loc_vi.t("ui.market.owned_n", {"p0": 3}), "Đang có: 3", "VI owned_n")


func test_w2_10_query_market_exposes_owned_qty_and_already_learned() -> void:
	var gd := _gd_small()
	var db := WorldDB.new()
	var items := ItemFactory.new(gd)
	var player := Character.new()
	player.id = "p_player"
	player.name = "Test Cultivator"
	player.is_player = true
	player.location_id = "pl_city"
	player.linh_thach = 5000
	player.techniques["tech_known"] = {"layer": 1, "mastery": 0.0}
	player.known_diagrams.append({"id": "diag_known", "level": 1})
	player.learn_blueprint_id("bp_known")
	player.learn_talisman_pattern_id("pat_known")

	db.put("places", {
		"id": "pl_city",
		"name": "Test City",
		"kind": "city",
		"market": true,
		"region_id": "r1",
		"on_continent": true,
	})
	db.put("people", player.to_dict())

	# Bag items: 3 pills of tpl_pill_a + 1 known cong_phap in bag
	db.put("items", {
		"id": "bag_pill_1",
		"owner_id": player.id,
		"kind": "pill",
		"template": "truc_co_dan",
		"name": "Trúc Cơ Đan",
		"qty": 2,
		"quality": 5,
	})
	db.put("items", {
		"id": "bag_pill_2",
		"owner_id": player.id,
		"kind": "pill",
		"template": "truc_co_dan",
		"name": "Trúc Cơ Đan",
		"qty": 1,
		"quality": 7,
	})
	db.put("items", {
		"id": "bag_herb_destroyed",
		"owner_id": player.id,
		"kind": "herb",
		"template": "linh_chi",
		"name": "Linh Chi",
		"qty": 5,
		"destroyed_year": 1200,
	})

	var owned_counts: Dictionary = _QueryMarket._owned_counts(db, player)
	assert_eq(
		_QueryMarket._owned_qty_for(owned_counts, {"kind": "pill", "template": "truc_co_dan"}),
		3,
		"Aggregates multi-stack pill owned_qty across qualities"
	)
	assert_eq(
		_QueryMarket._owned_qty_for(owned_counts, {"kind": "herb", "template": "linh_chi"}),
		0,
		"Ignores destroyed bag items"
	)

	assert_true(
		_QueryMarket._is_item_already_learned(player, {"kind": "cong_phap", "tech_id": "tech_known"}),
		"Detects already-learned cong_phap manual"
	)
	assert_false(
		_QueryMarket._is_item_already_learned(player, {"kind": "cong_phap", "tech_id": "tech_new"}),
		"Unlearned cong_phap returns false"
	)
	assert_true(
		_QueryMarket._is_item_already_learned(player, {"kind": "diagram_manual", "diagram_id": "diag_known"}),
		"Detects already-learned formation diagram manual"
	)
	assert_true(
		_QueryMarket._is_item_already_learned(player, {"kind": "artifact_blueprint", "template": "bp_known"}),
		"Detects already-learned artifact blueprint"
	)
	assert_true(
		_QueryMarket._is_item_already_learned(player, {"kind": "talisman_pattern", "template_id": "pat_known"}),
		"Detects already-learned talisman pattern"
	)
	assert_false(
		_QueryMarket._is_item_already_learned(player, {"kind": "talisman_pattern", "template_id": "pat_other"}),
		"Unlearned talisman pattern returns false"
	)

	# Verify auction_view DTOs expose owned_qty & already_learned on lots
	db.put("items", {
		"id": "auc_it_manual",
		"owner_id": "auction:a1",
		"kind": "cong_phap",
		"tech_id": "tech_known",
		"name": "Known Manual",
		"tier": 2,
		"tier_name": "Huyền",
		"tech_kind": "qi",
		"layers": 3,
		"bonuses": {},
	})
	db.put("items", {
		"id": "auc_it_pill",
		"owner_id": "auction:a1",
		"kind": "pill",
		"template": "truc_co_dan",
		"name": "Trúc Cơ Đan",
		"qty": 1,
		"quality": 6,
	})
	db.put(_MarketAuctions.TABLE, {
		"id": "a1",
		"place_id": "pl_city",
		"place_name": "Test City",
		"place_kind": "city",
		"status": "open",
		"announce_season": 0,
		"fire_season": 1,
		"lots": [
			{"lot_id": "lot_1", "item_id": "auc_it_manual", "consignor_id": "house", "source": "house", "reserve": 100, "status": "pending"},
			{"lot_id": "lot_2", "item_id": "auc_it_pill", "consignor_id": "house", "source": "house", "reserve": 150, "status": "pending"},
		],
	})
	var stub := _AuctionStub.new(gd, db, player, items)
	var aview: Dictionary = _QueryMarket.auction_view(stub, "a1")
	var lots: Array = Array(aview.get("lots", []))
	assert_eq(lots.size(), 2, "auction_view returns 2 lots")
	var l0: Dictionary = lots[0] as Dictionary
	var l1: Dictionary = lots[1] as Dictionary
	assert_true(bool(l0.get("already_learned", false)), "auction lot 0 exposes already_learned=true")
	assert_eq(int(l0.get("owned_qty", -1)), 0, "auction lot 0 exposes owned_qty=0")
	assert_false(bool(l1.get("already_learned", true)), "auction lot 1 exposes already_learned=false")
	assert_eq(int(l1.get("owned_qty", 0)), 3, "auction lot 1 exposes owned_qty=3")


func test_w2_14_wiki_controls_and_stage1_4_entries_en_and_vi() -> void:
	var gd := _gd_small()
	var loc_en := _make_loc("en")
	var loc_vi := _make_loc("vi")

	var expected_guides := [
		"controls_shortcuts",
		"combat_belt_pills",
		"dao_do_respec",
		"alchemy_spirit_fields",
		"closed_door_stepper",
		"cultivator_aging",
	]
	var expected_terms := [
		"combat_belt_pills",
		"tay_mach",
		"linh_dien",
		"closed_door_stepper",
		"cultivator_aging",
	]

	for gid in expected_guides:
		var en_v: Dictionary = WikiData.view(gd, "wiki:" + gid, loc_en)
		var vi_v: Dictionary = WikiData.view(gd, "wiki:" + gid, loc_vi)
		assert_false(bool(en_v.get("unknown", false)), "EN wiki:%s exists" % gid)
		assert_false(bool(vi_v.get("unknown", false)), "VI wiki:%s exists" % gid)
		assert_false(str(en_v.get("title", "")).is_empty(), "EN wiki:%s has title" % gid)
		assert_false(str(vi_v.get("title", "")).is_empty(), "VI wiki:%s has title" % gid)
		assert_true(str(en_v.get("title", "")) != str(vi_v.get("title", "")), "wiki:%s localized between EN & VI" % gid)
		assert_false(Array(en_v.get("body", [])).is_empty(), "EN wiki:%s has body" % gid)
		assert_false(Array(vi_v.get("body", [])).is_empty(), "VI wiki:%s has body" % gid)

	for tid in expected_terms:
		var en_t: Dictionary = WikiData.view(gd, "term:" + tid, loc_en)
		var vi_t: Dictionary = WikiData.view(gd, "term:" + tid, loc_vi)
		assert_false(bool(en_t.get("unknown", false)), "EN term:%s exists" % tid)
		assert_false(bool(vi_t.get("unknown", false)), "VI term:%s exists" % tid)
		assert_true(str(en_t.get("title", "")) != str(vi_t.get("title", "")), "term:%s localized between EN & VI" % tid)

	var en_cats: Array = WikiData.categories(gd, loc_en)
	var guides_entries: Array = []
	for cat in en_cats:
		if cat is Dictionary and str((cat as Dictionary).get("id", "")) == "guides":
			guides_entries = Array((cat as Dictionary).get("entries", []))
			break
	assert_false(guides_entries.is_empty(), "Guides category present")
	assert_eq(str((guides_entries[0] as Dictionary).get("key", "")), "wiki:controls_shortcuts", "Controls guide listed first")


func test_w2_07_overlays_scrubbed_of_raw_tokens_and_english_vi_leaks() -> void:
	var loc_en := _make_loc("en")
	var loc_vi := _make_loc("vi")

	var banned_tokens := [
		"c_trig",
		"cooldown_min",
		"x_soul",
		"damage_more",
		"ward_more",
		"flee_score",
		"travel_speed_pct",
		"W4_shield",
		"W4_tal",
		"foe_pressed",
		"dampen_taken",
		"flood_sec",
	]

	for dom in ["crafting_talismans", "combat_effects", "dao"]:
		for l_obj in [loc_en, loc_vi]:
			var doc: Dictionary = l_obj.load_overlay_document(dom)
			var recs: Dictionary = Dictionary(doc.get("records", {}))
			assert_false(recs.is_empty(), "%s overlay loaded" % dom)
			var serialized: String = JSON.stringify(recs)
			for tok in banned_tokens:
				assert_false(
					serialized.contains(tok),
					"%s (%s) must not contain raw token '%s'" % [dom, l_obj.active_locale(), tok]
				)

	# All 25 vi/dao_do_capabilities descriptions must be Vietnamese (non-identical to EN)
	var en_caps: Dictionary = Dictionary(loc_en.load_overlay_document("dao_do_capabilities").get("records", {}))
	var vi_caps: Dictionary = Dictionary(loc_vi.load_overlay_document("dao_do_capabilities").get("records", {}))
	assert_eq(vi_caps.size(), 25, "vi/dao_do_capabilities has 25 records")
	for cid in vi_caps.keys():
		var vi_desc: String = str(Dictionary(vi_caps[cid]).get("desc", ""))
		var en_desc: String = str(Dictionary(en_caps.get(cid, {})).get("desc", ""))
		assert_false(vi_desc.is_empty(), "vi capability %s desc non-empty" % str(cid))
		assert_true(vi_desc != en_desc, "vi capability %s translated from EN" % str(cid))


class _AuctionStub extends RefCounted:
	var gd: GameData
	var db: WorldDB
	var player: Character
	var items: ItemFactory
	var market: Object = null
	var _read_cache: Dictionary = {}

	func _init(p_gd: GameData, p_db: WorldDB, p_player: Character, p_items: ItemFactory) -> void:
		gd = p_gd
		db = p_db
		player = p_player
		items = p_items

	func season_index() -> int:
		return 1

	func has_pending_event() -> bool:
		return false

	func has_pending_mercy() -> bool:
		return false

	func cache_get(key: String, default_value: Variant = null) -> Variant:
		return _read_cache.get(key, default_value)

	func cache_put(key: String, value: Variant) -> void:
		_read_cache[key] = value

	func state_revision() -> int:
		return 0
