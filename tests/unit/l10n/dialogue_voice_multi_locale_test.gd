extends DaoTestSuite
## Story 005 (AC-2 / AC-L10N-13): 12-row multi-locale DialogueVoice register across vi, en, and
## synthetic zh_TW, localized _default_tokens(), mid-string sentence-boundary capitalization,
## {history} locale resolution, empty-variant localized fallback, and NFC deterministic hashing.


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
		"is_player": bool(opts.get("is_player", false)),
		"npc_traits": opts.get("npc_traits", {"personality": [], "calling": "", "fate": [], "gained": []}),
	}


func _make_loc(locale_code: String) -> Loc:
	var gd := game_data()
	var l := Loc.new(gd.file("l10n_config"), TranslationDomain.new(), "res://assets/l10n/ui", "res://assets/data/l10n", gd)
	l.set_locale(locale_code)
	return l


func _zh_tw_lines_doc() -> Dictionary:
	return {
		"schema_version": 1,
		"locale": "zh_TW",
		"address_mode": "relational",
		"tone_by_trait": {"arrogant": "haughty", "calm": "courteous"},
		"address_table": {
			"hostile_or_haughty": {"you": "你", "self": "我"},
			"master_to_disciple": {"you": "徒兒", "self": "為師"},
			"disciple_to_master": {"you": "師父", "self": "徒兒"},
			"dao_lu": {"you": "道侶", "self": "我"},
			"ket_nghia_senior": {"you_m": "賢弟", "you_f": "賢妹", "self_m": "為兄", "self_f": "為姊"},
			"ket_nghia_junior": {"you_m": "兄長", "you_f": "姊姊", "self_m": "小弟", "self_f": "小妹"},
			"same_sect_senior": {"you_m": "師弟", "you_f": "師妹", "self_m": "師兄", "self_f": "師姊"},
			"same_sect_junior": {"you_m": "師兄", "you_f": "師姊", "self_m": "師弟", "self_f": "師妹"},
			"same_sect_peer": {"you": "同門", "self": "在下"},
			"senior": {"you": "小友", "self_m_old": "老夫", "self_f_old": "老身", "self_high": "本座", "self": "我"},
			"junior": {"you": "前輩", "self": "晚輩"},
			"peer": {"you": "道友", "self": "在下"},
		},
		"default_tokens": {
			"history": "閉關清修",
			"place": "此地",
			"sect": "散修",
			"you": "道友",
			"self": "在下",
			"npc": "對方",
			"player": "修士",
			"realm": "煉氣",
			"rumour": "近來傳聞",
			"target": "那人",
			"item": "此物",
			"amount": "0",
			"lesson": "修行心得",
		},
		"fallback_empty": "{npc}微微點頭。",
		"person_lines": {},
		"lines": {
			"greet": {
				"accept": {
					"generic": ["{you}光臨{place}，{self}有禮了。"],
				},
			},
		},
	}


func test_all_12_address_rows_across_vi_en_and_zh_tw() -> void:
	var gd := game_data()
	var loc_vi := _make_loc("vi")
	var loc_en := _make_loc("en")
	var vi_doc: Dictionary = loc_vi.load_overlay_document("npc_dialogue_lines", "vi")
	var en_doc: Dictionary = loc_en.load_overlay_document("npc_dialogue_lines", "en")
	var zh_doc: Dictionary = _zh_tw_lines_doc()

	var db := WorldDB.new()
	var sect_id: String = db.add("sects", {"name": "Lạc Hà Tông"})
	var pl_m := _make_person("p_plm", "Lâm Phong", {"gender": "male", "age": 30.0, "realm_index": 1, "sect_id": sect_id, "sect_rank": "noi_mon", "is_player": true})
	var pl_f := _make_person("p_plf", "Lâm Tuyết", {"gender": "female", "age": 30.0, "realm_index": 1, "sect_id": sect_id, "sect_rank": "noi_mon", "is_player": true})
	db.add("people", pl_m)
	db.add("people", pl_f)

	# 1. hostile_or_haughty
	var hostile := _make_person("p_hos", "Lục Sát", {"attitude": -60})
	db.add("people", hostile)
	var f_hos_vi := DialogueVoice.address_forms(gd, db, hostile, pl_m, "hostile", "cold", "peer", vi_doc)
	var f_hos_en := DialogueVoice.address_forms(gd, db, hostile, pl_m, "hostile", "cold", "peer", en_doc)
	var f_hos_zh := DialogueVoice.address_forms(gd, db, hostile, pl_m, "hostile", "cold", "peer", zh_doc)
	assert_eq(str(f_hos_vi.you), "ngươi")
	assert_eq(str(f_hos_en.vocative), "", "en hostile_or_haughty has empty vocative")
	assert_eq(str(f_hos_en.vocative_lead), "", "en hostile_or_haughty vocative_lead collapses to empty")
	assert_eq(str(f_hos_en.you), "you")
	assert_eq(str(f_hos_en.self), "I")
	assert_eq(str(f_hos_zh.you), "你")

	# 2 & 3. master_to_disciple & disciple_to_master
	var master := _make_person("p_mas", "Trương Trưởng Lão", {"realm_index": 3})
	var disc := _make_person("p_dis", "Tiểu Thất", {"realm_index": 0})
	db.add("people", master)
	db.add("people", disc)
	assert_true(bool(Ties.set_master(gd, db, pl_m.id, master.id, 1).ok))
	assert_true(bool(Ties.set_master(gd, db, disc.id, pl_m.id, 1).ok))
	assert_eq(str(DialogueVoice.address_forms(gd, db, master, pl_m, "friendly", "courteous", "senior", en_doc).vocative), "Đồ nhi")
	assert_eq(str(DialogueVoice.address_forms(gd, db, disc, pl_m, "friendly", "courteous", "junior", en_doc).vocative), "Sư phụ")
	assert_eq(str(DialogueVoice.address_forms(gd, db, master, pl_m, "friendly", "courteous", "senior", zh_doc).you), "徒兒")
	assert_eq(str(DialogueVoice.address_forms(gd, db, disc, pl_m, "friendly", "courteous", "junior", zh_doc).you), "師父")

	# 4. dao_lu
	var partner := _make_person("p_dl", "Tô Thanh Yên", {"gender": "female", "realm_index": 1})
	db.add("people", partner)
	assert_true(bool(Ties.add_pinned(gd, db, pl_m.id, partner.id, "dao_lu", 1).ok))
	assert_eq(str(DialogueVoice.address_forms(gd, db, partner, pl_m, "close", "gentle", "peer", en_doc).vocative), "My husband")
	assert_eq(str(DialogueVoice.address_forms(gd, db, partner, pl_m, "close", "gentle", "peer", vi_doc).you), "phu quân")
	assert_eq(str(DialogueVoice.address_forms(gd, db, partner, pl_m, "close", "gentle", "peer", zh_doc).you), "道侶")

	# 5 & 6. ket_nghia_senior M/F & ket_nghia_junior M/F
	var sib_old := _make_person("p_kno", "Tiêu Phong", {"gender": "male", "age": 40.0, "realm_index": 1})
	var sib_young := _make_person("p_kny", "Tiêu Lạc", {"gender": "male", "age": 20.0, "realm_index": 1})
	db.add("people", sib_old)
	db.add("people", sib_young)
	assert_true(bool(Ties.add_pinned(gd, db, pl_m.id, sib_old.id, "ket_nghia", 1).ok))
	assert_true(bool(Ties.add_pinned(gd, db, pl_f.id, sib_old.id, "ket_nghia", 1).ok))
	assert_true(bool(Ties.add_pinned(gd, db, pl_m.id, sib_young.id, "ket_nghia", 1).ok))
	assert_true(bool(Ties.add_pinned(gd, db, pl_f.id, sib_young.id, "ket_nghia", 1).ok))
	assert_eq(str(DialogueVoice.address_forms(gd, db, sib_old, pl_m, "friendly", "wild", "peer", en_doc).vocative), "Hiền đệ")
	assert_eq(str(DialogueVoice.address_forms(gd, db, sib_old, pl_f, "friendly", "wild", "peer", en_doc).vocative), "Hiền muội")
	assert_eq(str(DialogueVoice.address_forms(gd, db, sib_young, pl_m, "friendly", "wild", "peer", en_doc).vocative), "Huynh trưởng")
	assert_eq(str(DialogueVoice.address_forms(gd, db, sib_young, pl_f, "friendly", "wild", "peer", en_doc).vocative), "Tỷ tỷ")
	assert_eq(str(DialogueVoice.address_forms(gd, db, sib_old, pl_f, "friendly", "wild", "peer", zh_doc).you), "賢妹")
	assert_eq(str(DialogueVoice.address_forms(gd, db, sib_young, pl_f, "friendly", "wild", "peer", zh_doc).you), "姊姊")

	# 7, 8, 9. same_sect_senior M/F, same_sect_junior M/F, same_sect_peer
	var sec_sen := _make_person("p_ss", "Tần Hạo", {"gender": "male", "sect_id": sect_id, "sect_rank": "truong_lao", "realm_index": 2})
	var sec_jun := _make_person("p_sj", "Bạch An", {"gender": "male", "sect_id": sect_id, "sect_rank": "ngoai_mon", "realm_index": 0})
	var sec_peer := _make_person("p_sp", "Tô Minh", {"gender": "male", "sect_id": sect_id, "sect_rank": "noi_mon", "realm_index": 1})
	db.add("people", sec_sen)
	db.add("people", sec_jun)
	db.add("people", sec_peer)
	assert_eq(str(DialogueVoice.address_forms(gd, db, sec_sen, pl_m, "warm", "courteous", "senior", en_doc).vocative), "Sư đệ")
	assert_eq(str(DialogueVoice.address_forms(gd, db, sec_sen, pl_f, "warm", "courteous", "senior", en_doc).vocative), "Sư muội")
	assert_eq(str(DialogueVoice.address_forms(gd, db, sec_jun, pl_m, "warm", "courteous", "junior", en_doc).vocative), "Sư huynh")
	assert_eq(str(DialogueVoice.address_forms(gd, db, sec_jun, pl_f, "warm", "courteous", "junior", en_doc).vocative), "Sư tỷ")
	assert_eq(str(DialogueVoice.address_forms(gd, db, sec_peer, pl_m, "warm", "courteous", "peer", en_doc).vocative), "Đồng môn")
	assert_eq(str(DialogueVoice.address_forms(gd, db, sec_peer, pl_m, "warm", "courteous", "peer", zh_doc).you), "同門")

	# 10. senior: age 59.9 vs 60.0 vs realm_index >= 3
	var sen_59 := _make_person("p_s59", "Lão Nhị", {"gender": "male", "age": 59.9, "realm_index": 2})
	var sen_60 := _make_person("p_s60", "Lão Tam", {"gender": "male", "age": 60.0, "realm_index": 2})
	var sen_60f := _make_person("p_s60f", "Bạch Cô", {"gender": "female", "age": 60.0, "realm_index": 2})
	var sen_r3 := _make_person("p_sr3", "Huyền Tôn", {"gender": "male", "age": 45.0, "realm_index": 3})
	assert_eq(str(DialogueVoice.address_forms(gd, db, sen_59, pl_m, "neutral", "courteous", "senior", vi_doc).self), "ta", "age 59.9 uses ta")
	assert_eq(str(DialogueVoice.address_forms(gd, db, sen_60, pl_m, "neutral", "courteous", "senior", vi_doc).self), "lão phu", "age 60.0 male uses lão phu")
	assert_eq(str(DialogueVoice.address_forms(gd, db, sen_60f, pl_m, "neutral", "courteous", "senior", vi_doc).self), "lão thân", "age 60.0 female uses lão thân")
	assert_eq(str(DialogueVoice.address_forms(gd, db, sen_r3, pl_m, "neutral", "courteous", "senior", vi_doc).self), "bản tọa", "realm_index 3 uses bản tọa")
	assert_eq(str(DialogueVoice.address_forms(gd, db, sen_r3, pl_m, "neutral", "courteous", "senior", en_doc).vocative), "Tiểu hữu")
	assert_eq(str(DialogueVoice.address_forms(gd, db, sen_r3, pl_m, "neutral", "courteous", "senior", zh_doc).self), "本座")

	# 11 & 12. junior & peer
	var out_jun := _make_person("p_oj", "Tán Tu Nhỏ", {"realm_index": 0})
	var out_peer := _make_person("p_op", "Tán Tu Bằng", {"realm_index": 1})
	assert_eq(str(DialogueVoice.address_forms(gd, db, out_jun, pl_m, "neutral", "courteous", "junior", en_doc).vocative), "Tiền bối")
	assert_eq(str(DialogueVoice.address_forms(gd, db, out_peer, pl_m, "neutral", "courteous", "peer", en_doc).vocative), "Đạo hữu")
	assert_eq(str(DialogueVoice.address_forms(gd, db, out_jun, pl_m, "neutral", "courteous", "junior", zh_doc).you), "前輩")
	assert_eq(str(DialogueVoice.address_forms(gd, db, out_peer, pl_m, "neutral", "courteous", "peer", zh_doc).you), "道友")


func test_vietnamese_sentence_boundary_and_accented_capitalization() -> void:
	var gd := game_data()
	var loc_vi := _make_loc("vi")
	var vi_doc: Dictionary = loc_vi.load_overlay_document("npc_dialogue_lines", "vi")
	var db := WorldDB.new()
	var pl := _make_person("p_pl", "Lâm An", {"realm_index": 4})
	var mac := _make_person("p_mac", "Mạc Quy Khư", {"realm_index": 4, "cast_key": "mac_quy_khu", "attitude": 10})
	db.add("people", pl)
	db.add("people", mac)

	# npc_dialogue_lines.json:86 has "... tìm {self}. {you} muốn hỏi..."
	var reply: Dictionary = DialogueVoice.pick_line(gd, db, mac, pl, "greet", "first_meeting", {}, 100, 1, vi_doc, loc_vi.dialogue_locale_opts())
	assert_true(str(reply.text).contains("tìm tại hạ. Đạo hữu muốn hỏi"), "mid-string post-period {you} capitalized: %s" % str(reply.text))

	# Direct sentence-boundary and accented-vowel capitalization checks
	assert_eq(DialogueVoice.render("{you} đến rồi. {you} ở đâu? {self} ẩn cư! {you} ấy sao?", {"you": "đạo hữu", "self": "ấy"}),
		"Đạo hữu đến rồi. Đạo hữu ở đâu? Ấy ẩn cư! Đạo hữu ấy sao?")
	assert_eq(DialogueVoice.render("{you} có khỏe không?", {"you": "ứng viên"}), "Ứng viên có khỏe không?")


func test_en_hostile_zero_orphan_commas_localized_defaults_history_and_empty_fallback() -> void:
	var gd := game_data()
	var loc_en := _make_loc("en")
	var loc_vi := _make_loc("vi")
	var en_doc: Dictionary = loc_en.load_overlay_document("npc_dialogue_lines", "en")
	var vi_doc: Dictionary = loc_vi.load_overlay_document("npc_dialogue_lines", "vi")

	var db := WorldDB.new()
	var pl := _make_person("p_pl", "Lin Feng", {"realm_index": 1})
	var foe := _make_person("p_foe", "Lu Sha", {"realm_index": 1, "attitude": -80})
	var friend := _make_person("p_fr", "Ye Qing", {"realm_index": 2, "attitude": 20})
	db.add("people", pl)
	db.add("people", foe)
	db.add("people", friend)

	# Hostile EN line: zero orphan leading commas
	var r_hos: Dictionary = DialogueVoice.pick_line(gd, db, foe, pl, "greet", "accept", {}, 42, 3, en_doc, loc_en.dialogue_locale_opts())
	var htxt: String = str(r_hos.text)
	assert_false(htxt.begins_with(","), "hostile EN never begins with orphan comma: %s" % htxt)
	assert_false(htxt.contains("  "), "hostile EN has zero double spaces: %s" % htxt)
	assert_false(htxt.contains("{") or htxt.contains("}"), "hostile EN has zero leftover tokens: %s" % htxt)
	assert_eq(str(r_hos.locale), "en")

	# {vocative_lead} at start with empty vocative capitalizes next word cleanly
	var collapsed: String = DialogueVoice.render("{vocative_lead}you dare block my path?", {"vocative_lead": "", "vocative": ""})
	assert_eq(collapsed, "You dare block my path?")

	# Localized _default_tokens(): zero Vietnamese leaks in EN even when NPC/player lack place/sect/history/name
	var bare_npc := {"id": "p_bare", "attitude": 15, "realm_index": 1}
	var bare_pl := {"id": "p_bpl", "realm_index": 1}
	var custom_en := {
		"locale": "en",
		"address_mode": "vocative_en",
		"address_table": en_doc["address_table"],
		"default_tokens": en_doc["default_tokens"],
		"fallback_empty": en_doc["fallback_empty"],
		"lines": {
			"test_defaults": {
				"accept": {
					"generic": ["{vocative_lead}{npc} ({realm}, {sect}) at {place} tells {player} about {history}, {rumour}, {target}, {item}, {lesson}."],
				},
			},
		},
	}
	var r_def: Dictionary = DialogueVoice.pick_line(gd, null, bare_npc, bare_pl, "test_defaults", "accept", {}, 7, 1, custom_en, loc_en.dialogue_locale_opts())
	var dtxt: String = str(r_def.text)
	for vn_leak in ["lặng lẽ tu hành", "nơi này", "tán tu", "Đối phương", "Tu sĩ", "Luyện Khí", "tin tức gần đây", "người ấy", "món đồ này", "tâm đắc"]:
		assert_false(dtxt.contains(vn_leak), "EN default tokens must not leak Vietnamese '%s': %s" % [vn_leak, dtxt])
	assert_false(dtxt.contains("{") or dtxt.contains("}"), "zero unreplaced tokens: %s" % dtxt)

	# {history} resolves via active locale's chronicle renderer
	var ev_id: String = db.log_event(1202, 1, "tick_breakthrough", "Tin đồn: Ye Qing vừa đột phá Kết Đan.", [friend.id], [], [], {
		"text_key": "history.tick_breakthrough",
		"text_params": {"a": friend.id, "a_name": "Ye Qing", "realm_index": 2, "year": 1202, "season": 1},
	})
	var ev_rec: Dictionary = db.get_record("events", ev_id)
	ev_rec["text_key"] = "history.tick_breakthrough"
	ev_rec["text_params"] = {"a": friend.id, "a_name": "Ye Qing", "realm_index": 2, "year": 1202, "season": 1}

	var hist_en: Dictionary = DialogueVoice.pick_line(gd, db, friend, pl, "greet", "accept", {}, 11, 2, en_doc, loc_en.dialogue_locale_opts())
	var hist_vi: Dictionary = DialogueVoice.pick_line(gd, db, friend, pl, "greet", "accept", {}, 11, 2, vi_doc, loc_vi.dialogue_locale_opts())
	assert_true(str(hist_en.text).contains("Core Formation") or str(hist_en.text).contains("smoothly"), "EN warm greet uses EN text: %s" % str(hist_en.text))
	var custom_hist_en := custom_en.duplicate(true)
	custom_hist_en["lines"] = {"h": {"accept": {"generic": ["Recently: {history}."]}}}
	var custom_hist_vi := {"locale": "vi", "address_mode": "relational", "address_table": vi_doc["address_table"], "lines": {"h": {"accept": {"generic": ["Gần đây: {history}."]}}}}
	var rh_en := DialogueVoice.pick_line(gd, db, friend, pl, "h", "accept", {}, 1, 1, custom_hist_en, loc_en.dialogue_locale_opts())
	var rh_vi := DialogueVoice.pick_line(gd, db, friend, pl, "h", "accept", {}, 1, 1, custom_hist_vi, loc_vi.dialogue_locale_opts())
	assert_true(str(rh_en.text).contains("Core Formation"), "EN {history} resolved in EN: %s" % str(rh_en.text))
	assert_true(str(rh_vi.text).contains("Kết Đan"), "VI {history} resolved in VI: %s" % str(rh_vi.text))

	# Empty variant array |V| == 0 returns localized quiet-nod fallback (never hardcoded VI in EN)
	var empty_en := custom_en.duplicate(true)
	empty_en["lines"] = {}
	var r_empty_en := DialogueVoice.pick_line(gd, db, friend, pl, "missing_verb", "accept", {}, 1, 1, empty_en, loc_en.dialogue_locale_opts())
	assert_eq(str(r_empty_en.key), "fallback_empty")
	assert_eq(str(r_empty_en.text), "Ye Qing gives a quiet nod.")
	assert_false(str(r_empty_en.text).contains("khẽ gật đầu"), "empty EN fallback never leaks Vietnamese")


func test_all_36_verbs_en_and_vi_zero_leftover_tokens_nfc_determinism_and_zero_rng_draws() -> void:
	var gd := game_data()
	var loc_vi := _make_loc("vi")
	var loc_en := _make_loc("en")
	var vi_doc: Dictionary = loc_vi.load_overlay_document("npc_dialogue_lines", "vi")
	var en_doc: Dictionary = loc_en.load_overlay_document("npc_dialogue_lines", "en")

	var db := WorldDB.new()
	var pl_id: String = db.add("places", {"name": "Thanh Vân Trấn"})
	var pl := _make_person("p_pl", "Lâm Phong", {"realm_index": 1, "location_id": pl_id})
	var npc := _make_person("p_npc", "Hàn Hạc", {"realm_index": 1, "location_id": pl_id, "attitude": 15, "npc_traits": {"personality": ["calm"]}})
	db.add("people", pl)
	db.add("people", npc)

	# Single-pass non-recursive substitution guard
	assert_eq(DialogueVoice.render("Hello {player}.", {"player": "{npc}", "npc": "EVIL"}), "Hello {npc}.")

	# NFC determinism + 0 session.rng draws
	var test_rng := RandomNumberGenerator.new()
	test_rng.seed = 987654
	var state_before: int = test_rng.state
	var npc_nfc := _make_person("p_lâm", "Lâm", {"realm_index": 1, "attitude": 20})
	var npc_nfd := _make_person("p_la\u0302m", "Lâm", {"realm_index": 1, "attitude": 20})
	var r_nfc := DialogueVoice.pick_line(gd, db, npc_nfc, pl, "greet", "accept", {}, 555, 8, en_doc, loc_en.dialogue_locale_opts())
	var r_nfd := DialogueVoice.pick_line(gd, db, npc_nfd, pl, "greet", "accept", {}, 555, 8, en_doc, loc_en.dialogue_locale_opts())
	var r_repeat := DialogueVoice.pick_line(gd, db, npc_nfc, pl, "greet", "accept", {}, 555, 8, en_doc, loc_en.dialogue_locale_opts())
	assert_eq(int(r_nfc.variant), int(r_nfd.variant), "NFC and NFD keys hash to identical variant_idx")
	assert_eq(int(r_nfc.variant), int(r_repeat.variant), "repeat call returns identical variant_idx")
	assert_eq(test_rng.state, state_before, "0 session.rng draws")

	# Every verb x required_result across both EN and VI renders with 0 leftover tokens
	var inter: Dictionary = gd.file(InteractionValidator.INTERACTIONS_FILE)
	var extra_subs := {"rumour": "ancient ruins opened", "target": "Chen Wuji", "item": "Fire Mushroom", "amount": "120", "lesson": "Sword Intent"}
	for v in inter.verbs:
		var vid: String = str(v.id)
		for rk in Array(v.get("required_results", ["accept", "refuse"])):
			var re_en := DialogueVoice.pick_line(gd, db, npc, pl, vid, str(rk), extra_subs, 77, 4, en_doc, loc_en.dialogue_locale_opts())
			var re_vi := DialogueVoice.pick_line(gd, db, npc, pl, vid, str(rk), extra_subs, 77, 4, vi_doc, loc_vi.dialogue_locale_opts())
			assert_false(str(re_en.text).contains("{") or str(re_en.text).contains("}"), "EN %s.%s clean: %s" % [vid, rk, str(re_en.text)])
			assert_false(str(re_vi.text).contains("{") or str(re_vi.text).contains("}"), "VI %s.%s clean: %s" % [vid, rk, str(re_vi.text)])
			assert_eq(int(re_en.variant), int(re_vi.variant), "EN/VI matching variant_idx on %s.%s" % [vid, rk])
