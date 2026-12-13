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


func _make_person(id: String, name_v: String, opts: Dictionary = {}) -> Dictionary:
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
	var pl_m := _make_person("p_plm", "Hàn Minh", {"gender": "male", "realm_index": 1, "is_player": true})
	var pl_f := _make_person("p_plf", "Hàn Tuyết", {"gender": "female", "realm_index": 1, "is_player": true})
	var npc_f := _make_person("p_nf", "Tô Thanh Yên", {"gender": "female", "realm_index": 1})
	var npc_m := _make_person("p_nm", "Lâm Hạc", {"gender": "male", "realm_index": 1})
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
	var pl_f2: Dictionary = _make_person("p_plf", "Hàn Tuyết", {"gender": "female", "realm_index": 1, "is_player": true})
	var npc_m2: Dictionary = _make_person("p_nm", "Lâm Hạc", {"gender": "male", "realm_index": 1})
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
	var pl_f3: Dictionary = _make_person("p_plf", "Hàn Tuyết", {"gender": "female", "realm_index": 1, "is_player": true})
	var npc_f3: Dictionary = _make_person("p_nf", "Tô Thanh Yên", {"gender": "female", "realm_index": 1})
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
	var pl := _make_person("p_pl", "Lâm Phong", {"gender": "male", "age": 45.0, "realm_index": 1, "is_player": true})
	var elder_f := _make_person("p_elf", "Hứa Thanh Đào", {
		"gender": "female",
		"age": 365.0,
		"realm_index": 2,
		"attitude": 80,
		"visual_age_band": "prime",
		"npc_traits": {"personality": ["compassionate"]},
	})
	var pious_npc := _make_person("p_pious", "Thái Sương", {
		"gender": "female",
		"age": 35.0,
		"realm_index": 1,
		"attitude": 70,
		"npc_traits": {"personality": ["devout"]},
	})
	var pious_warm := _make_person("p_pwarm", "Lê Tĩnh", {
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
	var pl := _make_person("p_pl", "Lâm Phong", {"gender": "male", "realm_index": 1, "location_id": place_id, "is_player": true})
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
			var npc := _make_person("p_" + ck, ck, {"cast_key": ck, "location_id": place_id, "attitude": 20})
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
	var pl := _make_person("p_pl", "Lâm Phong", {"location_id": place_id, "is_player": true})
	var npc := _make_person("p_npc", "Trần Bình", {"location_id": place_id, "sect_id": sect_id, "attitude": 20})
	db.add("people", pl)
	db.add("people", npc)
	_EventStore.set_flag(db, "world", "a3_cr_12_eclipse_lanterns_lit", -1, true)
	_EventStore.set_flag(db, "world", "mid_hong_dau_trellis_probed", -1, true)

	var wr_en := DialogueVoice.pick_world_reaction(gd, db, npc, pl, "greet", "accept", {}, 12, 5, en_doc, loc_en.dialogue_locale_opts())
	assert_eq(str(wr_en.reaction_id), "wfl_299_a3_eclipse_lanterns", "pick_world_reaction surfaces a3_cr_12_eclipse_lanterns_lit")
	assert_false(str(wr_en.text).contains("{") or str(wr_en.text).contains("}"), "clean rendered EN world_flag_line")

	var rr_vi := DialogueVoice.pick_regional_rumour(gd, db, npc, 5, [], vi_doc, 12)
	assert_true(str(rr_vi.get("text", "")) != "", "pick_regional_rumour returns active regional rumour")
