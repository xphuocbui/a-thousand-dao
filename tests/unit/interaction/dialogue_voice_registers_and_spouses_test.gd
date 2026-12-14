extends DaoTestSuite
## Phase B, Lane B5 regression tests:
## 1. Authentic xianxia dao_lu vocatives by gender, same-sex, and register (VI + EN) without literal "đạo lữ" / "Đạo lữ".
## 2. Pre-bond dao_lu senior register collision fix (never "lão thân" + blushing teen line) & reachable refusal buckets.
## 3. Revised Băng Tâm Các bond_lines (bl_03 / bl_04) showing austere Ice-Heart restraint (VI + EN).
## 4. Bespoke person_lines (greet + news) for all 18 Phase-A ghost-clan kinsmen + upgraded dinh_van_tac (VI + EN).
## 5. Top 50 newly wired write-only world flag payoffs across world_flag_lines (+36) and regional_rumours (+14) (VI + EN).

const _EventStore = preload("res://src/gameplay/events/event_store.gd")

const GHOST_CLAN_KEYS := [
	"vuong_thua_dien", "to_nhu_dao", "vuong_canh_vu", "vuong_tinh_hoa", "vuong_xuan_tu", "vuong_tu_he",
	"tham_hai_lan", "yen_van_tu", "tham_trieu_sinh", "tham_bich_sa", "tham_lang_bo", "tham_dao_nhu",
	"lam_loc_minh", "bui_tung_anh", "lam_bach_moc", "lam_thanh_chi", "lam_van_loc", "lam_tieu_tung",
]

const NEW_WFL_FLAGS := [
	"a3_cr_12_eclipse_lanterns_lit", "a3_cr_18_vault_decoded", "a3_cr_19_demonic_front_held",
	"a5_04_phantom_market_escaped", "ens_eclipse_shattered", "ens_southern_storm_salvaged",
	"ens_starfall_vault_shared", "ens_starfall_vault_claimed", "ens_autumn_banquet_harmony",
	"ens_century_promise_sealed", "ov_a8h_miasma_exposed", "ov_a8h_lacha_freed",
	"ov_a8h_ascend_gate_drawn", "ov_a8h_stay_as_anchor", "ov_a8o_vein_sheltered",
	"ov_a8o_sect_restituted", "ov_a8w_chan_gia_both_burned", "ov_a8w_nghi_buried_803",
	"ov_a8w_omen_borne_self", "ov_her_cross_flame_sunset_accord", "ov_her_cross_star_rain_candor",
	"arc_phoenix_ruin_harmonized", "arc_tan_tu_2_stormy", "arc_western_stele_harmonized",
	"arc_western_stele_contested", "arc_tung_dao_vein_healed", "arc_eclipse_compact_held",
	"arc_cloud_atlas_adopted", "bnl_living_rime_covenant", "bnl_pure_ice_sovereign",
	"tca_eclipse_arbiter", "phen_07_rogue_academy_endowed", "phen_08_alchemy_triumphed",
	"phen_09_night_market_smuggled", "phen_14_dao_debate_synthesized", "phen_16_century_lanterns_unified",
]

const NEW_RR_FLAGS := [
	"mid_hong_dau_trellis_probed", "mid_da_quang_cup_oath", "mid_thu_phan_slip_read",
	"mid_chuc_long_tremor_noted", "mid_cung_tinh_star_omen", "mid_continental_crisis_rumors",
	"arc_eastern_beast_sanctuary", "phen_01_beast_pilgrimage_escorted", "phen_02_star_iron_shower_shared",
	"phen_03_sword_mound_harmonized", "phen_04_crimson_lotus_tempered", "phen_06_apothecary_chartered",
	"phen_10_twin_mines_collapsed", "phen_13_mirage_island_charted",
]


func _make_person_b(id: String, name_v: String, opts: Dictionary = {}) -> Dictionary:
	return {
		"id": id,
		"name": name_v,
		"gender": str(opts.get("gender", "male")),
		"age": float(opts.get("age", 30.0)),
		"alive": true,
		"realm_index": int(opts.get("realm_index", 0)),
		"stage": int(opts.get("stage", 0)),
		"sect_id": str(opts.get("sect_id", "")),
		"sect_rank": str(opts.get("sect_rank", "")),
		"location_id": str(opts.get("location_id", "")),
		"attitude": int(opts.get("attitude", 0)),
		"cast_key": str(opts.get("cast_key", "")),
		"visual_age_band": str(opts.get("visual_age_band", "")),
		"is_player": bool(opts.get("is_player", false)),
		"npc_traits": opts.get("npc_traits", {"personality": [], "calling": "", "fate": [], "gained": []}),
	}


func _make_loc(locale_code: String) -> Loc:
	var gd := game_data()
	var l := Loc.new(gd.file("l10n_config"), TranslationDomain.new(), "res://assets/l10n/ui", "res://assets/data/l10n", gd)
	l.set_locale(locale_code)
	return l


func test_dao_lu_vocatives_authentic_across_gender_register_and_locales() -> void:
	var gd := game_data()
	var loc_vi := _make_loc("vi")
	var loc_en := _make_loc("en")
	var vi_doc: Dictionary = loc_vi.load_overlay_document("npc_dialogue_lines", "vi")
	var en_doc: Dictionary = loc_en.load_overlay_document("npc_dialogue_lines", "en")

	var db := WorldDB.new()
	var pl_m := _make_person_b("p_plm", "Hàn Minh", {"gender": "male", "realm_index": 1, "is_player": true})
	var pl_f := _make_person_b("p_plf", "Hàn Tuyết", {"gender": "female", "realm_index": 1, "is_player": true})
	var npc_f := _make_person_b("p_nf", "Tô Thanh Yên", {"gender": "female", "realm_index": 1})
	var npc_m := _make_person_b("p_nm", "Lâm Hạc", {"gender": "male", "realm_index": 1})
	for p in [pl_m, pl_f, npc_f, npc_m]:
		db.add("people", p)

	# Opposite-sex female NPC -> male player
	assert_true(bool(Ties.add_pinned(gd, db, pl_m.id, npc_f.id, "dao_lu", 1).ok))
	var fm_gentle_vi := DialogueVoice.address_forms(gd, db, npc_f, pl_m, "close", "gentle", "peer", vi_doc)
	var fm_court_vi := DialogueVoice.address_forms(gd, db, npc_f, pl_m, "close", "courteous", "peer", vi_doc)
	var fm_en := DialogueVoice.address_forms(gd, db, npc_f, pl_m, "close", "gentle", "peer", en_doc)
	assert_eq(str(fm_gentle_vi.you), "phu quân", "female -> male gentle uses phu quân")
	assert_eq(str(fm_court_vi.you), "lang quân", "female -> male courteous uses lang quân")
	assert_eq(str(fm_en.vocative), "My husband", "EN female -> male uses My husband")
	assert_true(str(fm_gentle_vi.you) != "đạo lữ", "never literal 'đạo lữ'")
	assert_true(str(fm_en.vocative) != "Đạo lữ", "never literal 'Đạo lữ'")

	# Opposite-sex male NPC -> female player (separate db + clean person copies to obey single dao_lu tie)
	var db2 := WorldDB.new()
	var pl_f2: Dictionary = _make_person_b("p_plf", "Hàn Tuyết", {"gender": "female", "realm_index": 1, "is_player": true})
	var npc_m2: Dictionary = _make_person_b("p_nm", "Lâm Hạc", {"gender": "male", "realm_index": 1})
	for p in [pl_f2, npc_m2]:
		db2.add("people", p)
	assert_true(bool(Ties.add_pinned(gd, db2, pl_f2.id, npc_m2.id, "dao_lu", 1).ok))
	var mf_gentle_vi := DialogueVoice.address_forms(gd, db2, npc_m2, pl_f2, "close", "gentle", "peer", vi_doc)
	var mf_court_vi := DialogueVoice.address_forms(gd, db2, npc_m2, pl_f2, "close", "courteous", "peer", vi_doc)
	var mf_en := DialogueVoice.address_forms(gd, db2, npc_m2, pl_f2, "close", "gentle", "peer", en_doc)
	assert_eq(str(mf_gentle_vi.you), "nương tử", "male -> female gentle uses nương tử")
	assert_eq(str(mf_court_vi.you), "hiền thê", "male -> female courteous uses hiền thê")
	assert_eq(str(mf_en.vocative), "My wife", "EN male -> female uses My wife")

	# Same-sex Dao Companions (fresh person copies so prior marital_status mutations do not leak into db3)
	var db3 := WorldDB.new()
	var pl_f3: Dictionary = _make_person_b("p_plf", "Hàn Tuyết", {"gender": "female", "realm_index": 1, "is_player": true})
	var npc_f3: Dictionary = _make_person_b("p_nf", "Tô Thanh Yên", {"gender": "female", "realm_index": 1})
	for p in [pl_f3, npc_f3]:
		db3.add("people", p)
	assert_true(bool(Ties.add_pinned(gd, db3, pl_f3.id, npc_f3.id, "dao_lu", 1).ok))
	var ff_vi := DialogueVoice.address_forms(gd, db3, npc_f3, pl_f3, "close", "gentle", "peer", vi_doc)
	var ff_en := DialogueVoice.address_forms(gd, db3, npc_f3, pl_f3, "close", "gentle", "peer", en_doc)
	assert_eq(str(ff_vi.you), "tri kỷ", "same-sex VI uses tri kỷ")
	assert_eq(str(ff_en.vocative), "Beloved", "same-sex EN uses Beloved")


func test_pre_bond_senior_register_collision_fixed_and_refusals_reachable() -> void:
	var gd := game_data()
	var loc_vi := _make_loc("vi")
	var loc_en := _make_loc("en")
	var vi_doc: Dictionary = loc_vi.load_overlay_document("npc_dialogue_lines", "vi")
	var en_doc: Dictionary = loc_en.load_overlay_document("npc_dialogue_lines", "en")

	var db := WorldDB.new()
	var pl := _make_person_b("p_pl", "Lâm Phong", {"gender": "male", "age": 45.0, "realm_index": 1, "is_player": true})
	var elder_f := _make_person_b("p_elf", "Hứa Thanh Đào", {
		"gender": "female",
		"age": 365.0,
		"realm_index": 2,
		"attitude": 80,
		"visual_age_band": "prime",
		"npc_traits": {"personality": ["compassionate"]},
	})
	var pious_npc := _make_person_b("p_pious", "Thái Sương", {
		"gender": "female",
		"age": 35.0,
		"realm_index": 1,
		"attitude": 70,
		"npc_traits": {"personality": ["devout"]},
	})
	var pious_warm := _make_person_b("p_pwarm", "Lê Tĩnh", {
		"gender": "female",
		"age": 28.0,
		"realm_index": 1,
		"attitude": 20,
		"npc_traits": {"personality": ["devout"]},
	})
	for p in [pl, elder_f, pious_npc, pious_warm]:
		db.add("people", p)

	# Pre-bond dao_lu accept on senior NPC must NOT render "lão thân" or "tiểu hữu" and must hit :senior bucket
	var pre_vi := DialogueVoice.pick_line(gd, db, elder_f, pl, "dao_lu", "accept", {}, 101, 2, vi_doc, loc_vi.dialogue_locale_opts())
	assert_eq(str(pre_vi.key), "gentle:close:senior", "senior dao_lu.accept hits gentle:close:senior")
	assert_false(str(pre_vi.text).to_lower().contains("lão thân"), "no lão thân collision: %s" % str(pre_vi.text))
	assert_false(str(pre_vi.text).to_lower().contains("tiểu hữu"), "no tiểu hữu collision: %s" % str(pre_vi.text))

	# Reachable dao_lu refusal at close band for pious NPC (formerly dead pious:cold!)
	var ref_dl_vi := DialogueVoice.pick_line(gd, db, pious_npc, pl, "dao_lu", "refuse", {}, 102, 2, vi_doc, loc_vi.dialogue_locale_opts())
	var ref_dl_en := DialogueVoice.pick_line(gd, db, pious_npc, pl, "dao_lu", "refuse", {}, 102, 2, en_doc, loc_en.dialogue_locale_opts())
	assert_eq(str(ref_dl_vi.key), "pious:close", "pious dao_lu.refuse reaches pious:close at close band")
	assert_eq(str(ref_dl_en.key), "pious:close", "EN pious dao_lu.refuse reaches pious:close")

	# Reachable propose_dual_cultivation refusal at close band for pious NPC
	var ref_dc_vi := DialogueVoice.pick_line(gd, db, pious_npc, pl, "propose_dual_cultivation", "refuse", {}, 103, 2, vi_doc, loc_vi.dialogue_locale_opts())
	assert_eq(str(ref_dc_vi.key), "pious:close", "pious dual_cultivation.refuse reaches pious:close")

	# Reachable charm refusal at warm band for pious NPC
	var ref_ch_vi := DialogueVoice.pick_line(gd, db, pious_warm, pl, "charm", "refuse", {}, 104, 2, vi_doc, loc_vi.dialogue_locale_opts())
	assert_eq(str(ref_ch_vi.key), "pious:warm", "pious charm.refuse reaches pious:warm")


func test_bang_tam_bond_lines_reflect_ice_heart_restraint() -> void:
	var gd := game_data()
	var loc_vi := _make_loc("vi")
	var loc_en := _make_loc("en")
	var vi_doc: Dictionary = loc_vi.load_overlay_document("npc_dialogue_lines", "vi")
	var en_doc: Dictionary = loc_en.load_overlay_document("npc_dialogue_lines", "en")

	for bid in ["bl_03_tan_tuyet_cam_dao_lu", "bl_04_bach_ngung_lo_dao_lu"]:
		var vi_txt := ""
		var en_txt := ""
		for b in Array(vi_doc.get("bond_lines", [])):
			if str(b.get("id", "")) == bid:
				vi_txt = str(b.get("text", ""))
		for b in Array(en_doc.get("bond_lines", [])):
			if str(b.get("id", "")) == bid:
				en_txt = str(b.get("text", ""))
		assert_true(vi_txt != "", "VI bond_line %s exists" % bid)
		assert_true(en_txt != "", "EN bond_line %s exists" % bid)
		assert_false(vi_txt.contains("mừng thầm"), "%s VI removes breezy gossip" % bid)
		assert_false(en_txt.contains("gladdens all of"), "%s EN removes breezy gossip" % bid)
		assert_true(en_txt.contains("Ice Heart"), "%s EN invokes Ice Heart restraint" % bid)


func test_18_ghost_clan_kinsmen_and_dinh_van_tac_person_lines_vi_and_en() -> void:
	var gd := game_data()
	var loc_vi := _make_loc("vi")
	var loc_en := _make_loc("en")
	var vi_doc: Dictionary = loc_vi.load_overlay_document("npc_dialogue_lines", "vi")
	var en_doc: Dictionary = loc_en.load_overlay_document("npc_dialogue_lines", "en")

	var db := WorldDB.new()
	var place_id: String = db.add("places", {"name": "Đạo Hương Trấn"})
	var pl := _make_person_b("p_pl", "Lâm Phong", {"gender": "male", "realm_index": 1, "location_id": place_id, "is_player": true})
	db.add("people", pl)

	var all_keys: Array = GHOST_CLAN_KEYS.duplicate()
	all_keys.append("dinh_van_tac")

	for ck in all_keys:
		for doc_pair in [["vi", vi_doc, loc_vi], ["en", en_doc, loc_en]]:
			var lname: String = str(doc_pair[0])
			var doc: Dictionary = doc_pair[1] as Dictionary
			var loc_obj: Loc = doc_pair[2] as Loc
			var pmap: Dictionary = Dictionary(Dictionary(doc.get("person_lines", {})).get(ck, {}))
			assert_true(pmap.has("greet") and pmap.has("news"), "%s (%s) has greet & news" % [ck, lname])
			var npc := _make_person_b("p_" + ck, ck, {"cast_key": ck, "location_id": place_id, "attitude": 20})
			db.add("people", npc)
			for pair in [["greet", "first_meeting"], ["greet", "accept"], ["news", "accept"]]:
				var reply := DialogueVoice.pick_line(
					gd, db, npc, pl, str(pair[0]), str(pair[1]),
					{"{rumour}": "tin tức ven sông" if lname == "vi" else "word from the river"},
					77, 3, doc, loc_obj.dialogue_locale_opts()
				)
				var txt := str(reply.text)
				assert_eq(int(reply.fallback_level), 0, "%s (%s) %s.%s hits person override" % [ck, lname, pair[0], pair[1]])
				assert_false(txt.contains("{") or txt.contains("}"), "%s (%s) zero leftover tokens: %s" % [ck, lname, txt])

	# Verify married elders & dinh_van_tac actually reference their spouses!
	var spouse_checks := [
		["vuong_thua_dien", "Tô Như Đạo"],
		["to_nhu_dao", "Vương Thừa Điền"],
		["tham_hai_lan", "Yên Vân Tự"],
		["yen_van_tu", "Thẩm Hải Lan"],
		["lam_loc_minh", "Bùi Tùng Anh"],
		["bui_tung_anh", "Lâm Lộc Minh"],
		["dinh_van_tac", "Liêu Tẩy Sa"],
	]
	for sc in spouse_checks:
		var ck: String = str(sc[0])
		var sp_name: String = str(sc[1])
		var vi_joined := JSON.stringify(vi_doc["person_lines"][ck])
		var en_joined := JSON.stringify(en_doc["person_lines"][ck])
		assert_true(vi_joined.contains(sp_name), "VI %s references spouse %s" % [ck, sp_name])
		assert_true(en_joined.contains(sp_name), "EN %s references spouse %s" % [ck, sp_name])


func test_50_newly_wired_world_flags_render_in_vi_and_en() -> void:
	var gd := game_data()
	var loc_vi := _make_loc("vi")
	var loc_en := _make_loc("en")
	var vi_doc: Dictionary = loc_vi.load_overlay_document("npc_dialogue_lines", "vi")
	var en_doc: Dictionary = loc_en.load_overlay_document("npc_dialogue_lines", "en")

	var wfl_flags_vi := {}
	var wfl_flags_en := {}
	for e in Array(vi_doc.get("world_flag_lines", [])):
		for fl in Array((e as Dictionary).get("requires_flags", [])):
			wfl_flags_vi[str(fl)] = e
	for e in Array(en_doc.get("world_flag_lines", [])):
		for fl in Array((e as Dictionary).get("requires_flags", [])):
			wfl_flags_en[str(fl)] = e

	for fl in NEW_WFL_FLAGS:
		assert_true(wfl_flags_vi.has(fl), "VI world_flag_lines pays off %s" % fl)
		assert_true(wfl_flags_en.has(fl), "EN world_flag_lines pays off %s" % fl)

	var rr_flags_vi := {}
	var rr_flags_en := {}
	for e in Array(vi_doc.get("regional_rumours", [])):
		for fl in Array((e as Dictionary).get("requires_flags", [])):
			rr_flags_vi[str(fl)] = e
	for e in Array(en_doc.get("regional_rumours", [])):
		for fl in Array((e as Dictionary).get("requires_flags", [])):
			rr_flags_en[str(fl)] = e

	for fl in NEW_RR_FLAGS:
		assert_true(rr_flags_vi.has(fl), "VI regional_rumours pays off %s" % fl)
		assert_true(rr_flags_en.has(fl), "EN regional_rumours pays off %s" % fl)

	# End-to-end runtime pick_world_reaction & pick_regional_rumour spot check
	var db := WorldDB.new()
	var reg_id: String = db.add("regions", {"name": "Kinh Trập Sơn", "continent_id": 19})
	var place_id: String = db.add("places", {"name": "Bắc Thần Thị", "region_id": reg_id, "region": 19})
	var sect_id: String = db.add("sects", {"key": "hong_dau", "name": "Hồng Đậu Trang"})
	var pl := _make_person_b("p_pl", "Lâm Phong", {"location_id": place_id, "is_player": true})
	var npc := _make_person_b("p_npc", "Trần Bình", {"location_id": place_id, "sect_id": sect_id, "attitude": 20})
	db.add("people", pl)
	db.add("people", npc)
	_EventStore.set_flag(db, "world", "a3_cr_12_eclipse_lanterns_lit", -1, true)
	_EventStore.set_flag(db, "world", "mid_hong_dau_trellis_probed", -1, true)

	var wr_en := DialogueVoice.pick_world_reaction(gd, db, npc, pl, "greet", "accept", {}, 12, 5, en_doc, loc_en.dialogue_locale_opts())
	assert_eq(str(wr_en.reaction_id), "wfl_299_a3_eclipse_lanterns", "pick_world_reaction surfaces a3_cr_12_eclipse_lanterns_lit")
	assert_false(str(wr_en.text).contains("{") or str(wr_en.text).contains("}"), "clean rendered EN world_flag_line")

	var rr_vi := DialogueVoice.pick_regional_rumour(gd, db, npc, 5, [], vi_doc, 12)
	assert_true(str(rr_vi.get("text", "")) != "", "pick_regional_rumour returns active regional rumour")


# === Heroine Romance Lines & Spouse-Aware Elder Greetings ===

const STORY_DL_HEROINES := [
	"to_cam_loan",
	"ve_tinh_han",
	"tan_tuyet_cam",
	"hua_thanh_dao",
	"tieu_lac_anh",
	"tham_tich_vu",
	"bach_ngung_lo",
	"tham_chieu_anh",
	"do_thanh_tieu",
	"trieu_xich_ha",
	"vuong_kim_tri",
	"ninh_da_dang",
	"to_ngan_tuyet",
	"chu_hoa_linh",
	"diep_hoang_ha",
	"nguyet_thanh_tra",
]

const MARRIED_CANON_PAIRS := [
	["doan_ngoc_hanh", "Doãn Ngọc Hành", "duong_minh_chinh", "Dương Minh Chính"],
	["duong_minh_chinh", "Dương Minh Chính", "doan_ngoc_hanh", "Doãn Ngọc Hành"],
	["to_van_chieu", "Tô Vãn Chiếu", "khau_muc_van", "Khấu Mục Vân"],
	["khau_muc_van", "Khấu Mục Vân", "to_van_chieu", "Tô Vãn Chiếu"],
	["quyen_thanh_lam", "Quyền Thanh Lam", "khong_duong_quy", "Khổng Đương Quy"],
	["kha_tinh_ba", "Kha Tĩnh Ba", "lam_tuyet_dieu", "Lam Tuyết Điêu"],
]

const WIDOWED_CANON_ELDERS := [
	["kieu_vong_hai", "Kiều Vọng Hải", "ton_vien_hang", "Tôn Viễn Hàng (captain lost at sea in 1187)", "Tôn Viễn Hàng"],
	["ngu_lam_son", "Ngu Lam Sơn", "tan_han_chu", "late wife Tân Hàn Chu (d. 904)", "Tân Hàn Chu"],
	["hoa_trieu_duong", "Hoa Triêu Dương", "", "late husband Đinh Trọng Viễn", "Đinh Trọng Viễn"],
	["phan_vat_hoa", "Phan Vật Hoa", "", "late husband La Trường Phong", "La Trường Phong"],
	["manh_da_vu", "Mạnh Dạ Vũ", "", "late wife Hứa Hải Đường", "Hứa Hải Đường"],
	["tu_nhat_minh", "Từ Nhật Minh", "lieu_hanh_van", "late wife Liễu Hành Vân (d. 1090)", "Liễu Hành Vân"],
	["du_tinh_luu", "Dụ Tĩnh Lưu", "co_hoai_son", "late husband Cố Hoài Sơn (d. 1000)", "Cố Hoài Sơn"],
	["han_tu_nguu", "Hàn Tử Ngưu", "cao_dan_ha", "late wife Cao Đan Hà (d. 920)", "Cao Đan Hà"],
]

const TONE_SAMPLE_TRAITS := [
	["courteous", "calm"],
	["blunt", "honest"],
	["haughty", "arrogant"],
	["gentle", "compassionate"],
	["sly", "greedy"],
	["pious", "devout"],
	["wild", "brave"],
	["cold", "cautious"],
]


func _make_person_d(id: String, name_v: String, opts: Dictionary = {}) -> Dictionary:
	return {
		"id": id,
		"name": name_v,
		"gender": str(opts.get("gender", "male")),
		"age": float(opts.get("age", 30.0)),
		"alive": bool(opts.get("alive", true)),
		"realm_index": int(opts.get("realm_index", 1)),
		"stage": int(opts.get("stage", 0)),
		"sect_id": str(opts.get("sect_id", "")),
		"sect_rank": str(opts.get("sect_rank", "")),
		"location_id": str(opts.get("location_id", "")),
		"attitude": int(opts.get("attitude", 20)),
		"cast_key": str(opts.get("cast_key", "")),
		"visual_age_band": str(opts.get("visual_age_band", "")),
		"marital_status": str(opts.get("marital_status", "single")),
		"late_spouse": opts.get("late_spouse", ""),
		"late_dao_lu": str(opts.get("late_dao_lu", "")),
		"is_player": bool(opts.get("is_player", false)),
		"npc_traits": opts.get("npc_traits", {"personality": [], "calling": "", "fate": [], "gained": []}),
	}




func _opts_force_spouse(loc_obj: Loc) -> Dictionary:
	var opts: Dictionary = loc_obj.dialogue_locale_opts().duplicate(false)
	opts["force_spouse_greet"] = true
	return opts


func _make_session() -> GameSession:
	var gd := TestFixtures.small_game_data()
	var s := track_session(cached_small_session(4242, {"mode": "roll", "name": "Lâm Phong", "gender": "male", "origin": "tan_tu"}))
	s.pending_event = {}
	s.player.age = 26.0
	s.player.realm_index = 1
	s.player.level = Ladder.stage_first_level(gd, 1, 0)
	s.player.linh_thach = 2000
	s.sync_player()
	return s


func _make_minimal_gd(wh_name: String) -> GameData:
	var base_gd := game_data()
	var reg := DataRegistry.new()
	reg.set_file("world_history", {"people": [{"key": "shared_late_key", "name": wh_name}]})
	reg.set_file("npc_dialogue_lines", base_gd.file("npc_dialogue_lines").duplicate(true))
	reg.set_file("npc_interactions", base_gd.file("npc_interactions").duplicate(true))
	var gd := GameData.new()
	gd.setup(reg)
	return gd


func test_all_16_story_dl_heroines_have_custom_romance_and_dual_cultivation_lines_vi_and_en() -> void:
	var gd := game_data()
	assert_eq(InteractionValidator.validate(gd), [], "shipped dialogue data validates cleanly with Phase D1 additions")

	var loc_vi := _make_loc("vi")
	var loc_en := _make_loc("en")
	var vi_doc: Dictionary = loc_vi.load_overlay_document("npc_dialogue_lines", "vi")
	var en_doc: Dictionary = loc_en.load_overlay_document("npc_dialogue_lines", "en")

	var db := WorldDB.new()
	var place_id: String = db.add("places", {"name": "Ngọc Hồ Sơn"})
	var pl := _make_person_d("p_pl", "Lâm Phong", {"gender": "male", "realm_index": 2, "location_id": place_id, "is_player": true})
	db.add("people", pl)

	assert_eq(STORY_DL_HEROINES.size(), 16, "exactly 16 story_dl_ heroines checked")

	for ck in STORY_DL_HEROINES:
		var npc := _make_person_d("p_" + ck, ck, {
			"gender": "female",
			"realm_index": 2,
			"location_id": place_id,
			"attitude": 75,
			"cast_key": ck,
		})
		db.add("people", npc)
		for verb_id in ["dao_lu", "propose_dual_cultivation"]:
			for res_key in ["accept", "refuse"]:
				var r_vi := DialogueVoice.pick_line(
					gd, db, npc, pl, verb_id, res_key, {}, 2026, 4, vi_doc, loc_vi.dialogue_locale_opts()
				)
				var r_en := DialogueVoice.pick_line(
					gd, db, npc, pl, verb_id, res_key, {}, 2026, 4, en_doc, loc_en.dialogue_locale_opts()
				)
				assert_eq(int(r_vi.fallback_level), 0, "VI %s %s.%s hits person_lines" % [ck, verb_id, res_key])
				assert_eq(int(r_en.fallback_level), 0, "EN %s %s.%s hits person_lines" % [ck, verb_id, res_key])
				assert_eq(str(r_vi.key), "person:" + ck, "VI key matches person:%s" % ck)
				assert_eq(str(r_en.key), "person:" + ck, "EN key matches person:%s" % ck)
				assert_eq(int(r_vi.variant), int(r_en.variant), "VI/EN variant parity on %s %s.%s" % [ck, verb_id, res_key])

				var vi_txt: String = str(r_vi.text)
				var en_txt: String = str(r_en.text)
				assert_true(vi_txt.strip_edges() != "", "VI %s %s.%s non-empty" % [ck, verb_id, res_key])
				assert_true(en_txt.strip_edges() != "", "EN %s %s.%s non-empty" % [ck, verb_id, res_key])
				assert_false(vi_txt.contains("{") or vi_txt.contains("}"), "VI %s %s.%s zero tokens: %s" % [ck, verb_id, res_key, vi_txt])
				assert_false(en_txt.contains("{") or en_txt.contains("}"), "EN %s %s.%s zero tokens: %s" % [ck, verb_id, res_key, en_txt])
				assert_false(en_txt.contains("[") or en_txt.contains("]"), "EN %s %s.%s zero bracket gloss: %s" % [ck, verb_id, res_key, en_txt])
				assert_false(en_txt.to_lower().contains("dantian"), "EN %s %s.%s zero Pinyin dantian" % [ck, verb_id, res_key])


func test_married_and_widowed_elders_resolve_spouse_aware_greetings_vi_and_en() -> void:
	var gd := game_data()
	var loc_vi := _make_loc("vi")
	var loc_en := _make_loc("en")
	var vi_doc: Dictionary = loc_vi.load_overlay_document("npc_dialogue_lines", "vi")
	var en_doc: Dictionary = loc_en.load_overlay_document("npc_dialogue_lines", "en")

	var db := WorldDB.new()
	var place_id: String = db.add("places", {"name": "Bắc Thần Thị"})
	var pl := _make_person_d("p_pl", "Lâm Phong", {"gender": "male", "realm_index": 2, "location_id": place_id, "is_player": true})
	db.add("people", pl)

	# 1. Bespoke married canon elders greeting a third-party player expand living {spouse}
	for row in MARRIED_CANON_PAIRS:
		var ck: String = str(row[0])
		var nm: String = str(row[1])
		var sp_ck: String = str(row[2])
		var sp_nm: String = str(row[3])
		var pair_db := WorldDB.new()
		var pid_place: String = pair_db.add("places", {"name": "Bắc Thần Thị"})
		var p_pl := _make_person_d("p_pl", "Lâm Phong", {"location_id": pid_place, "is_player": true})
		var elder := _make_person_d("p_" + ck, nm, {
			"cast_key": ck,
			"location_id": pid_place,
			"age": 180.0,
			"realm_index": 3,
			"attitude": 25,
			"marital_status": "married",
		})
		var sp := _make_person_d("p_" + sp_ck, sp_nm, {
			"cast_key": sp_ck,
			"location_id": pid_place,
			"age": 175.0,
			"realm_index": 3,
			"marital_status": "married",
		})
		pair_db.add("people", p_pl)
		pair_db.add("people", elder)
		pair_db.add("people", sp)
		assert_true(bool(Ties.add_pinned(gd, pair_db, elder.id, sp.id, "dao_lu", 1, true).ok))

		var r_vi := DialogueVoice.pick_line(gd, pair_db, elder, p_pl, "greet", "accept", {}, 51, 2, vi_doc, _opts_force_spouse(loc_vi))
		var r_en := DialogueVoice.pick_line(gd, pair_db, elder, p_pl, "greet", "accept", {}, 51, 2, en_doc, _opts_force_spouse(loc_en))
		assert_eq(str(r_vi.key), "person:%s:married" % ck, "VI %s hits married person greeting" % ck)
		assert_eq(str(r_en.key), "person:%s:married" % ck, "EN %s hits married person greeting" % ck)
		assert_true(str(r_vi.text).contains(sp_nm), "VI %s mentions living spouse %s: %s" % [ck, sp_nm, str(r_vi.text)])
		assert_true(str(r_en.text).contains(sp_nm), "EN %s mentions living spouse %s: %s" % [ck, sp_nm, str(r_en.text)])
		assert_false(str(r_vi.text).contains("{") or str(r_vi.text).contains("}"), "VI %s clean tokens" % ck)
		assert_false(str(r_en.text).contains("{") or str(r_en.text).contains("}"), "EN %s clean tokens" % ck)

		# Greeting THEIR OWN SPOUSE must NOT fire third-person accept_married even with force_spouse_greet!
		var own_vi := DialogueVoice.pick_line(gd, pair_db, elder, sp, "greet", "accept", {}, 51, 2, vi_doc, _opts_force_spouse(loc_vi))
		assert_true(str(own_vi.key) != "person:%s:married" % ck, "%s greeting own spouse does not use third-person married line" % ck)

	# 2. Bespoke widowed canon elders expand {late_spouse} from late_dao_lu or cleaned late_spouse string
	for row in WIDOWED_CANON_ELDERS:
		var ck: String = str(row[0])
		var nm: String = str(row[1])
		var ldl: String = str(row[2])
		var raw_ls: String = str(row[3])
		var expected_nm: String = str(row[4])
		var elder := _make_person_d("p_w_" + ck, nm, {
			"cast_key": ck,
			"location_id": place_id,
			"age": 160.0,
			"realm_index": 3,
			"attitude": 20,
			"marital_status": "vowed_widow",
			"late_dao_lu": ldl,
			"late_spouse": raw_ls,
		})
		db.add("people", elder)
		var r_vi := DialogueVoice.pick_line(gd, db, elder, pl, "greet", "accept", {}, 88, 3, vi_doc, _opts_force_spouse(loc_vi))
		var r_en := DialogueVoice.pick_line(gd, db, elder, pl, "greet", "accept", {}, 88, 3, en_doc, _opts_force_spouse(loc_en))
		assert_eq(str(r_vi.key), "person:%s:widowed" % ck, "VI %s hits widowed person greeting" % ck)
		assert_eq(str(r_en.key), "person:%s:widowed" % ck, "EN %s hits widowed person greeting" % ck)
		assert_true(str(r_vi.text).contains(expected_nm), "VI %s remembers %s: %s" % [ck, expected_nm, str(r_vi.text)])
		assert_true(str(r_en.text).contains(expected_nm), "EN %s remembers %s: %s" % [ck, expected_nm, str(r_en.text)])
		assert_false(str(r_vi.text).to_lower().contains("late wife"), "VI %s strips English prefix: %s" % [ck, str(r_vi.text)])
		assert_false(str(r_vi.text).to_lower().contains("late husband"), "VI %s strips English prefix: %s" % [ck, str(r_vi.text)])
		assert_false(str(r_vi.text).contains("(d."), "VI %s strips death-year tag: %s" % [ck, str(r_vi.text)])
		assert_false(str(r_vi.text).contains("{") or str(r_vi.text).contains("}"), "VI %s zero leftover tokens" % ck)
		assert_false(str(r_en.text).contains("{") or str(r_en.text).contains("}"), "EN %s zero leftover tokens" % ck)

	# 3. Generic (non-cast) married & widowed elders across all 8 tones
	for tpair in TONE_SAMPLE_TRAITS:
		var tone_name: String = str(tpair[0])
		var trait_id: String = str(tpair[1])
		var g_db := WorldDB.new()
		var p_loc: String = g_db.add("places", {"name": "Thanh Vân Trấn"})
		var g_pl := _make_person_d("p_pl", "Lâm Phong", {"location_id": p_loc, "is_player": true})
		var g_mar := _make_person_d("p_gm", "Trần Lão", {
			"location_id": p_loc,
			"age": 85.0,
			"realm_index": 2,
			"attitude": 15,
			"marital_status": "married",
			"npc_traits": {"personality": [trait_id]},
		})
		var g_sp := _make_person_d("p_gsp", "Lý Minh Nguyệt", {
			"gender": "female",
			"location_id": p_loc,
			"age": 80.0,
			"realm_index": 2,
			"marital_status": "married",
		})
		var g_dead := _make_person_d("p_gdead", "Tô Thanh Hà", {"gender": "female", "alive": false})
		var g_wid := _make_person_d("p_gw", "Chu Lão", {
			"location_id": p_loc,
			"age": 95.0,
			"realm_index": 2,
			"attitude": 15,
			"marital_status": "widowed_open",
			"late_dao_lu": g_dead.id,
			"npc_traits": {"personality": [trait_id]},
		})
		for p in [g_pl, g_mar, g_sp, g_dead, g_wid]:
			g_db.add("people", p)
		assert_true(bool(Ties.add_pinned(gd, g_db, g_mar.id, g_sp.id, "dao_lu", 1, true).ok))

		var rm_vi := DialogueVoice.pick_line(gd, g_db, g_mar, g_pl, "greet", "accept", {}, 19, 1, vi_doc, _opts_force_spouse(loc_vi))
		var rm_en := DialogueVoice.pick_line(gd, g_db, g_mar, g_pl, "greet", "accept", {}, 19, 1, en_doc, _opts_force_spouse(loc_en))
		assert_eq(str(rm_vi.key), "married:" + tone_name, "VI generic married hits married:%s" % tone_name)
		assert_eq(str(rm_en.key), "married:" + tone_name, "EN generic married hits married:%s" % tone_name)
		assert_true(str(rm_vi.text).contains("Lý Minh Nguyệt"), "VI generic married expands spouse name")
		assert_true(str(rm_en.text).contains("Lý Minh Nguyệt"), "EN generic married expands spouse name")

		var rw_vi := DialogueVoice.pick_line(gd, g_db, g_wid, g_pl, "greet", "accept", {}, 19, 1, vi_doc, _opts_force_spouse(loc_vi))
		var rw_en := DialogueVoice.pick_line(gd, g_db, g_wid, g_pl, "greet", "accept", {}, 19, 1, en_doc, _opts_force_spouse(loc_en))
		assert_eq(str(rw_vi.key), "widowed:" + tone_name, "VI generic widowed hits widowed:%s" % tone_name)
		assert_eq(str(rw_en.key), "widowed:" + tone_name, "EN generic widowed hits widowed:%s" % tone_name)
		assert_true(str(rw_vi.text).contains("Tô Thanh Hà"), "VI generic widowed expands dead late_dao_lu name")
		assert_true(str(rw_en.text).contains("Tô Thanh Hà"), "EN generic widowed expands dead late_dao_lu name")


func test_single_hostile_and_unresolved_widowed_npcs_never_receive_spouse_aware_greetings() -> void:
	var gd := game_data()
	var loc_vi := _make_loc("vi")
	var loc_en := _make_loc("en")
	var vi_doc: Dictionary = loc_vi.load_overlay_document("npc_dialogue_lines", "vi")
	var en_doc: Dictionary = loc_en.load_overlay_document("npc_dialogue_lines", "en")

	var db := WorldDB.new()
	var place_id: String = db.add("places", {"name": "Thanh Vân Trấn"})
	var pl := _make_person_d("p_pl", "Lâm Phong", {"location_id": place_id, "is_player": true})
	db.add("people", pl)

	# 1. Single NPCs across every tone must NEVER receive married/widowed greeting lines
	for tpair in TONE_SAMPLE_TRAITS:
		var trait_id: String = str(tpair[1])
		var single_npc := _make_person_d("p_s_" + trait_id, "Tần Thanh", {
			"location_id": place_id,
			"age": 75.0,
			"realm_index": 2,
			"attitude": 35,
			"marital_status": "single",
			"npc_traits": {"personality": [trait_id]},
		})
		db.add("people", single_npc)
		for doc_pair in [[vi_doc, loc_vi], [en_doc, loc_en]]:
			var r := DialogueVoice.pick_line(
				gd, db, single_npc, pl, "greet", "accept", {}, 33, 2, doc_pair[0], (doc_pair[1] as Loc).dialogue_locale_opts()
			)
			var rk: String = str(r.key)
			assert_false(rk.begins_with("married") or rk.begins_with("widowed"), "single NPC never hits %s" % rk)
			assert_false(str(r.text).contains("{") or str(r.text).contains("}"), "single NPC clean tokens: %s" % str(r.text))

	# 2. Widowed NPC with empty OR non-name descriptive late_spouse safely falls back without leaking tokens
	var empty_wid := _make_person_d("p_ew", "Lê Văn", {
		"location_id": place_id,
		"age": 90.0,
		"attitude": 20,
		"marital_status": "vowed_widow",
		"late_spouse": "",
		"late_dao_lu": "",
		"npc_traits": {"personality": ["calm"]},
	})
	var desc_wid := _make_person_d("p_dw", "Ôn Thục Hà", {
		"location_id": place_id,
		"age": 90.0,
		"attitude": 20,
		"marital_status": "vowed_widow",
		"late_spouse": "late Tưởng scion of Chân Kim Các",
		"late_dao_lu": "",
		"npc_traits": {"personality": ["calm"]},
	})
	var hostile_wid := _make_person_d("p_hw", "Kiều Vọng Hải", {
		"cast_key": "kieu_vong_hai",
		"location_id": place_id,
		"age": 110.0,
		"attitude": -70,
		"marital_status": "vowed_widow",
		"late_dao_lu": "ton_vien_hang",
		"late_spouse": "Tôn Viễn Hàng (captain lost at sea in 1187)",
	})
	for p in [empty_wid, desc_wid, hostile_wid]:
		db.add("people", p)

	var r_ew := DialogueVoice.pick_line(gd, db, empty_wid, pl, "greet", "accept", {}, 41, 2, vi_doc, loc_vi.dialogue_locale_opts())
	assert_false(str(r_ew.key).begins_with("widowed"), "widow with empty late_spouse falls back cleanly: %s" % str(r_ew.key))
	assert_false(str(r_ew.text).contains("{") or str(r_ew.text).contains("}"), "empty widow zero leftover tokens")

	var r_dw := DialogueVoice.pick_line(gd, db, desc_wid, pl, "greet", "accept", {}, 41, 2, vi_doc, loc_vi.dialogue_locale_opts())
	assert_false(str(r_dw.key).begins_with("widowed"), "widow with English descriptor falls back cleanly: %s" % str(r_dw.key))
	assert_false(str(r_dw.text).contains("late Tưởng"), "VI never leaks English descriptor")

	var r_hw := DialogueVoice.pick_line(gd, db, hostile_wid, pl, "greet", "accept", {}, 41, 2, vi_doc, _opts_force_spouse(loc_vi))
	assert_false(str(r_hw.key).ends_with(":widowed"), "hostile widow does not trigger warm widowed greeting: %s" % str(r_hw.key))


func test_world_history_name_cache_does_not_leak_across_gamedata_instances() -> void:
	var gd_a := _make_minimal_gd("Lý Tố Tâm")
	var gd_b := _make_minimal_gd("Trần Bích Ngọc")
	var db := WorldDB.new()
	var place_id: String = db.add("places", {"name": "Thanh Vân Trấn"})
	var pl := _make_person_d("p_pl", "Lâm Phong", {"location_id": place_id, "is_player": true})
	var wid := _make_person_d("p_wid", "Chu Lão", {
		"location_id": place_id,
		"age": 85.0,
		"realm_index": 2,
		"attitude": 20,
		"marital_status": "vowed_widow",
		"late_dao_lu": "shared_late_key",
		"npc_traits": {"personality": ["calm"]},
	})
	db.add("people", pl)
	db.add("people", wid)

	var r_a := DialogueVoice.pick_line(gd_a, db, wid, pl, "greet", "accept", {}, 17, 1, null, {"force_spouse_greet": true})
	var r_b := DialogueVoice.pick_line(gd_b, db, wid, pl, "greet", "accept", {}, 17, 1, null, {"force_spouse_greet": true})
	var r_a2 := DialogueVoice.pick_line(gd_a, db, wid, pl, "greet", "accept", {}, 17, 1, null, {"force_spouse_greet": true})
	assert_true(str(r_a.text).contains("Lý Tố Tâm"), "first GameData resolves its own world_history name: %s" % str(r_a.text))
	assert_true(str(r_b.text).contains("Trần Bích Ngọc"), "second GameData resolves its own world_history name without cache poisoning: %s" % str(r_b.text))
	assert_false(str(r_b.text).contains("Lý Tố Tâm"), "second GameData never leaks first GameData name")
	assert_true(str(r_a2.text).contains("Lý Tố Tâm"), "first GameData retains its own isolated cache")


func test_senior_dao_lu_softening_works_after_live_pin_and_on_refuse() -> void:
	var gd := game_data()
	var loc_vi := _make_loc("vi")
	var loc_en := _make_loc("en")
	var vi_doc: Dictionary = loc_vi.load_overlay_document("npc_dialogue_lines", "vi")
	var en_doc: Dictionary = loc_en.load_overlay_document("npc_dialogue_lines", "en")

	var db := WorldDB.new()
	var place_id: String = db.add("places", {"name": "Ngọc Hồ Sơn"})
	var pl := _make_person_d("p_pl", "Lâm Phong", {"gender": "male", "age": 35.0, "realm_index": 1, "location_id": place_id, "is_player": true})
	var senior_f := _make_person_d("p_sf", "Hứa Thanh Đào", {
		"gender": "female",
		"age": 320.0,
		"realm_index": 3,
		"attitude": 75,
		"location_id": place_id,
		"visual_age_band": "prime",
		"npc_traits": {"personality": ["compassionate"]},
	})
	var elder_untagged := _make_person_d("p_eu", "Tạ Thanh Lan", {
		"gender": "female",
		"age": 120.0,
		"realm_index": 2,
		"attitude": 70,
		"location_id": place_id,
		"npc_traits": {"personality": ["devout"]},
	})
	for p in [pl, senior_f, elder_untagged]:
		db.add("people", p)

	# 1. Dignified senior softening on dao_lu.refuse (high intimacy & youthful visage) — never "lão thân"/"bản tọa"/"tiểu hữu"
	for npc in [senior_f, elder_untagged]:
		var ref_vi := DialogueVoice.pick_line(gd, db, npc, pl, "dao_lu", "refuse", {}, 77, 2, vi_doc, loc_vi.dialogue_locale_opts())
		var ref_en := DialogueVoice.pick_line(gd, db, npc, pl, "dao_lu", "refuse", {}, 77, 2, en_doc, loc_en.dialogue_locale_opts())
		assert_true(bool(Dictionary(ref_vi.forms).get("senior_softened", false)), "VI dao_lu.refuse softens senior forms for %s" % str(npc.name))
		assert_eq(str(Dictionary(ref_vi.forms).get("self", "")), "ta", "VI refuse self softened to ta")
		assert_eq(str(Dictionary(ref_vi.forms).get("you", "")), "đạo hữu", "VI refuse you softened to đạo hữu")
		assert_eq(str(Dictionary(ref_en.forms).get("vocative", "")), "Đạo hữu", "EN refuse vocative softened to Đạo hữu")
		assert_false(str(ref_vi.text).to_lower().contains("lão thân"), "refuse never uses lão thân: %s" % str(ref_vi.text))
		assert_false(str(ref_vi.text).to_lower().contains("bản tọa"), "refuse never uses bản tọa: %s" % str(ref_vi.text))
		assert_false(str(ref_vi.text).to_lower().contains("tiểu hữu"), "refuse never uses tiểu hữu: %s" % str(ref_vi.text))

	# 2. Live Ties.add_pinned(..., "dao_lu", ...) BEFORE pick_line() (Opus P3-5) still triggers senior softening!
	assert_true(bool(Ties.add_pinned(gd, db, pl.id, senior_f.id, "dao_lu", 1).ok))
	var live_vi := DialogueVoice.pick_line(gd, db, senior_f, pl, "dao_lu", "accept", {}, 77, 2, vi_doc, loc_vi.dialogue_locale_opts())
	var live_en := DialogueVoice.pick_line(gd, db, senior_f, pl, "dao_lu", "accept", {}, 77, 2, en_doc, loc_en.dialogue_locale_opts())
	assert_true(bool(Dictionary(live_vi.forms).get("senior_softened", false)), "live post-pin dao_lu.accept still triggers senior softening")
	assert_eq(str(Dictionary(live_vi.forms).get("self", "")), "ta", "live post-pin VI self == ta")
	assert_eq(str(Dictionary(live_vi.forms).get("you", "")), "đạo hữu", "live post-pin VI you == đạo hữu")
	assert_eq(str(Dictionary(live_en.forms).get("vocative", "")), "Đạo hữu", "live post-pin EN vocative == Đạo hữu")
	assert_false(str(live_vi.text).to_lower().contains("lão thân"), "live post-pin never uses lão thân")
	assert_false(str(live_vi.text).to_lower().contains("bản tọa"), "live post-pin never uses bản tọa")
	assert_false(str(live_vi.text).to_lower().contains("tiểu hữu"), "live post-pin never uses tiểu hữu")

	# 3. End-to-end live InteractionService.execute(..., "dao_lu") passes pre_bond_row before pinning
	var s := _make_session()
	s.player.realm_index = 2
	s.player.level = Ladder.stage_first_level(gd, 2, 0)
	s.sync_player()
	var pid: String = s.builds.create_person(s.rng, {
		"realm_index": 3,
		"stage": 0,
		"location_id": s.player.location_id,
		"is_beast": false,
		"sect_id": "",
	})
	var elder: Dictionary = s.db.get_record("people", pid)
	elder["name"] = "Vệ Thanh Sương"
	elder["gender"] = "female"
	elder["age"] = 240.0
	elder["aged_old"] = false
	elder["visual_age_band"] = "prime"
	elder["attitude"] = 100
	elder["met_player"] = true
	elder["marital_status"] = "single"
	elder["romance_open"] = true
	elder["npc_traits"] = {"personality": ["compassionate"], "calling": "", "fate": [], "gained": []}
	var exec_res: Dictionary = s.interactions.execute(s, pid, "dao_lu", {
		"raw_lines": vi_doc,
		"locale_opts": loc_vi.dialogue_locale_opts(),
	})
	assert_true(bool(exec_res.get("ok", false)), "live InteractionService dao_lu ok")
	assert_true(bool(exec_res.get("accepted", false)), "live InteractionService dao_lu accepted")
	assert_true(Ties.has_pin(s.db, s.player.id, pid, "dao_lu"), "live InteractionService pinned dao_lu")
	var vm: Dictionary = Dictionary(exec_res.get("voice_meta", {}))
	assert_true(bool(Dictionary(vm.get("forms", {})).get("senior_softened", false)), "live InteractionService dao_lu softens senior forms")
	assert_false(str(exec_res.get("reply", "")).to_lower().contains("bản tọa"), "live dao_lu reply never uses bản tọa")
	assert_false(str(exec_res.get("reply", "")).to_lower().contains("tiểu hữu"), "live dao_lu reply never uses tiểu hữu")


func test_interaction_service_hostile_and_cold_greetings_never_trigger_spouse_dialogue() -> void:
	var gd := game_data()
	var loc_vi := _make_loc("vi")
	var vi_doc: Dictionary = loc_vi.load_overlay_document("npc_dialogue_lines", "vi")
	var s := _make_session()
	var pr: float = s.sheet().effective("mi_luc", s.player) - 50.0
	var expected_gain: int = InteractionRules.greet_delta(s.gd, pr, 0)
	assert_true(expected_gain >= 2, "repeat greet gain is at least +2 (got %d)" % expected_gain)

	# Test boundary attitudes: -31 (hostile -> cold), -30 (hostile -> cold), -29 (cold -> cold), -11 (cold -> neutral)
	for case_row in [[-31, "hostile"], [-30, "hostile"], [-29, "cold"], [-11, "cold"]]:
		var start_att: int = int(case_row[0])
		var exp_pre_band: String = str(case_row[1])
		var pid: String = s.builds.create_person(s.rng, {
			"realm_index": 2,
			"stage": 0,
			"location_id": s.player.location_id,
			"is_beast": false,
		})
		var npc: Dictionary = s.db.get_record("people", pid)
		npc["name"] = "Kiều Vọng Hải"
		npc["cast_key"] = "kieu_vong_hai"
		npc["age"] = 120.0
		npc["attitude"] = start_att
		npc["met_player"] = true
		npc["marital_status"] = "vowed_widow"
		npc["late_dao_lu"] = "ton_vien_hang"
		npc["late_spouse"] = "Tôn Viễn Hàng (captain lost at sea in 1187)"
		npc["talk_scene_season"] = s.season_index()

		var res: Dictionary = s.interactions.execute(s, pid, "greet", {
			"raw_lines": vi_doc,
			"locale_opts": _opts_force_spouse(loc_vi),
		})
		assert_true(bool(res.get("ok", false)), "greet at %d succeeds" % start_att)
		assert_eq(int(res.get("attitude_before", 0)), start_att, "attitude_before recorded at %d" % start_att)
		assert_eq(int(res.get("attitude_after", 0)), start_att + expected_gain, "greet still applies +%d gain at %d" % [expected_gain, start_att])
		var vm: Dictionary = Dictionary(res.get("voice_meta", {}))
		assert_eq(str(vm.get("band", "")), exp_pre_band, "voice uses pre-greeting band %s at %d" % [exp_pre_band, start_att])
		var vkey: String = str(vm.get("key", ""))
		assert_false(
			vkey.ends_with(":widowed") or vkey.ends_with(":married") or vkey.begins_with("widowed") or vkey.begins_with("married"),
			"pre-greeting %s (%d -> %d) must NEVER trigger spouse dialogue (got %s)" % [exp_pre_band, start_att, start_att + expected_gain, vkey]
		)

	# Direct band gate check: cold (-15) & close (70) excluded; neutral (0), warm (15), friendly (40) allowed
	var db := WorldDB.new()
	var place_id: String = db.add("places", {"name": "Thanh Vân Trấn"})
	var pl := _make_person_d("p_pl", "Lâm Phong", {"location_id": place_id, "is_player": true})
	var sp := _make_person_d("p_sp", "Lý Minh Nguyệt", {"gender": "female", "location_id": place_id, "marital_status": "married"})
	db.add("people", pl)
	db.add("people", sp)
	for row in [[-40, false], [-15, false], [0, true], [15, true], [40, true], [70, false]]:
		var att_v: int = int(row[0])
		var expect_sp: bool = bool(row[1])
		var m_npc := _make_person_d("p_b_%d" % att_v, "Trần Lão", {
			"location_id": place_id,
			"age": 85.0,
			"realm_index": 2,
			"attitude": att_v,
			"marital_status": "married",
			"npc_traits": {"personality": ["calm"]},
		})
		db.add("people", m_npc)
		var r := DialogueVoice.pick_line(
			gd, db, m_npc, pl, "greet", "accept", {"spouse": "Lý Minh Nguyệt"}, 23, 1, vi_doc, _opts_force_spouse(loc_vi)
		)
		var is_sp: bool = str(r.key).begins_with("married")
		assert_eq(is_sp, expect_sp, "attitude %d spouse-greet eligibility == %s (got key=%s)" % [att_v, str(expect_sp), str(r.key)])


func test_spouse_greetings_interleave_with_signature_and_generic_greetings_across_seeds() -> void:
	var gd := game_data()
	var loc_vi := _make_loc("vi")
	var vi_doc: Dictionary = loc_vi.load_overlay_document("npc_dialogue_lines", "vi")

	# 1. All 14 named elders must reach BOTH their signature greet.accept AND their spouse greeting across seeds (no force_spouse_greet!)
	for row in MARRIED_CANON_PAIRS:
		var ck: String = str(row[0])
		var nm: String = str(row[1])
		var sp_ck: String = str(row[2])
		var sp_nm: String = str(row[3])
		var pair_db := WorldDB.new()
		var pid_place: String = pair_db.add("places", {"name": "Bắc Thần Thị"})
		var p_pl := _make_person_d("p_pl", "Lâm Phong", {"location_id": pid_place, "is_player": true})
		var elder := _make_person_d("p_" + ck, nm, {
			"cast_key": ck,
			"location_id": pid_place,
			"age": 180.0,
			"realm_index": 3,
			"attitude": 25,
			"marital_status": "married",
		})
		var sp := _make_person_d("p_" + sp_ck, sp_nm, {
			"cast_key": sp_ck,
			"location_id": pid_place,
			"age": 175.0,
			"realm_index": 3,
			"marital_status": "married",
		})
		pair_db.add("people", p_pl)
		pair_db.add("people", elder)
		pair_db.add("people", sp)
		assert_true(bool(Ties.add_pinned(gd, pair_db, elder.id, sp.id, "dao_lu", 1, true).ok))
		var sp_hits: int = 0
		var sig_hits: int = 0
		for sd in 40:
			var r := DialogueVoice.pick_line(gd, pair_db, elder, p_pl, "greet", "accept", {}, sd, 1, vi_doc, loc_vi.dialogue_locale_opts())
			if str(r.key) == "person:%s:married" % ck:
				sp_hits += 1
			elif str(r.key) == "person:%s" % ck:
				sig_hits += 1
		assert_true(sp_hits > 0, "married elder %s reaches spouse greeting across seeds (hits=%d)" % [ck, sp_hits])
		assert_true(sig_hits > 0, "married elder %s preserves signature greet.accept across seeds (hits=%d)" % [ck, sig_hits])

	for row in WIDOWED_CANON_ELDERS:
		var ck: String = str(row[0])
		var nm: String = str(row[1])
		var ldl: String = str(row[2])
		var raw_ls: String = str(row[3])
		var w_db := WorldDB.new()
		var pid_place: String = w_db.add("places", {"name": "Bắc Thần Thị"})
		var p_pl := _make_person_d("p_pl", "Lâm Phong", {"location_id": pid_place, "is_player": true})
		var elder := _make_person_d("p_w_" + ck, nm, {
			"cast_key": ck,
			"location_id": pid_place,
			"age": 160.0,
			"realm_index": 3,
			"attitude": 20,
			"marital_status": "vowed_widow",
			"late_dao_lu": ldl,
			"late_spouse": raw_ls,
		})
		w_db.add("people", p_pl)
		w_db.add("people", elder)
		var sp_hits: int = 0
		var sig_hits: int = 0
		for sd in 40:
			var r := DialogueVoice.pick_line(gd, w_db, elder, p_pl, "greet", "accept", {}, sd, 1, vi_doc, loc_vi.dialogue_locale_opts())
			if str(r.key) == "person:%s:widowed" % ck:
				sp_hits += 1
			elif str(r.key) == "person:%s" % ck:
				sig_hits += 1
		assert_true(sp_hits > 0, "widowed elder %s reaches widowed greeting across seeds (hits=%d)" % [ck, sp_hits])
		assert_true(sig_hits > 0, "widowed elder %s preserves signature greet.accept across seeds (hits=%d)" % [ck, sig_hits])

	# 2. Generic married elder hits married:* at bounded ~35% rate across 40 seeds (neither 0% nor 100%)
	var g_db := WorldDB.new()
	var g_loc: String = g_db.add("places", {"name": "Thanh Vân Trấn"})
	var g_pl := _make_person_d("p_pl", "Lâm Phong", {"location_id": g_loc, "is_player": true})
	var g_mar := _make_person_d("p_gm", "Trần Lão", {
		"location_id": g_loc,
		"age": 85.0,
		"realm_index": 2,
		"attitude": 20,
		"marital_status": "married",
		"npc_traits": {"personality": ["calm"]},
	})
	var g_sp := _make_person_d("p_gsp", "Lý Minh Nguyệt", {"gender": "female", "location_id": g_loc, "marital_status": "married"})
	for p in [g_pl, g_mar, g_sp]:
		g_db.add("people", p)
	assert_true(bool(Ties.add_pinned(gd, g_db, g_mar.id, g_sp.id, "dao_lu", 1, true).ok))
	var gen_sp_hits: int = 0
	var gen_norm_hits: int = 0
	for sd in 40:
		var r := DialogueVoice.pick_line(gd, g_db, g_mar, g_pl, "greet", "accept", {}, sd, 1, vi_doc, loc_vi.dialogue_locale_opts())
		if str(r.key).begins_with("married"):
			gen_sp_hits += 1
		else:
			gen_norm_hits += 1
	assert_true(gen_sp_hits >= 5 and gen_sp_hits <= 24, "generic married greeting rate stays near ~35%% (got %d/40)" % gen_sp_hits)
	assert_true(gen_norm_hits >= 16, "generic married NPC still uses normal greetings most of the time (got %d/40)" % gen_norm_hits)
