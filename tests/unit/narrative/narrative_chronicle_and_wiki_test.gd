extends DaoTestSuite
## Stage 3B (`MP-35`) Narrative Craft & Codex Hygiene unit tests:
## - MP-35a: 0 missing `visible_when_locked` bilingual lock hints (<= 120 chars, EventDataValidator
##   clean, mirrored to l10n/{vi,en}) and 0 non-address `{token}` mismatches in stories & hooks.
## - MP-35b: 44/44 named Spirit Beast overlays in `assets/data/l10n/{vi,en}/world_history.json`
##   and readable `Codex` `BOOK_BEASTS`, `BOOK_SECRETS`, and `BOOK_CAST` entries (no raw species
##   or snake_case IDs / empty tile_secret descriptions).
## - MP-35c: Gender-aware Vietnamese pronoun addressing in `Narrator._talk_template()`.
## - MP-35d: 8 new Act X / Act XI / Great Project / Spirit Beast / Insect Colony achievements
##   with bilingual VI/EN overlays and verified `Achievements.met()` / `tribulation_eligible()`.

const _EventDataValidator = preload("res://src/gameplay/events/event_data_validator.gd")
const _ADDRESS_TOKENS := {"you": true, "self": true, "vocative": true, "vocative_lead": true}
const _NEW_ACHIEVEMENT_IDS := [
	"linh_thuc_tong_su",
	"dao_gian_cam_ung",
	"van_thu_chi_chu",
	"linh_thu_dot_pha",
	"trung_vuong_thuc_tinh",
	"do_kiep_nguyen_anh",
	"do_kiep_hoa_than",
	"ky_quan_hoan_thanh",
]


static func _load_json(path: String) -> Dictionary:
	var txt: String = FileAccess.get_file_as_string(path)
	if txt == "":
		return {}
	var parsed: Variant = JSON.parse_string(txt)
	return parsed as Dictionary if parsed is Dictionary else {}


static func _collect_strings(val: Variant, prefix: String, out: Dictionary) -> void:
	if val is String:
		out[prefix] = val
	elif val is Dictionary:
		for k in (val as Dictionary).keys():
			var next_p: String = ("%s.%s" % [prefix, str(k)]) if prefix != "" else str(k)
			_collect_strings((val as Dictionary)[k], next_p, out)
	elif val is Array:
		var arr: Array = val as Array
		for i in arr.size():
			_collect_strings(arr[i], "%s[%d]" % [prefix, i], out)


static func _non_address_tokens(text: String, rx: RegEx) -> Array[String]:
	var seen: Dictionary = {}
	for m in rx.search_all(text):
		var tok: String = m.get_string(1)
		if not _ADDRESS_TOKENS.has(tok):
			seen[tok] = true
	var out: Array[String] = []
	for k in seen.keys():
		out.append(str(k))
	out.sort()
	return out


func _mock_session_for_achievements(gd: GameData, db: WorldDB, c: Character, trib_on: bool = true) -> GameSession:
	var llm := LlmService.new(gd, func(_k): return "", "")
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	s.db = db
	s.player = c
	s.year = 1260
	s.season = 1
	s.cheated = false
	s.tribulation_enabled = trib_on
	s.is_heir_life = false
	return s


# --- MP-35a: Lock hints & non-address {token} parity ---------------------------------------------

func test_mp35a_zero_missing_visible_when_locked_hints_and_valid_contract() -> void:
	var gd: GameData = game_data()
	var missing: Array[String] = []
	var too_long: Array[String] = []
	var val_errs: Array[String] = []
	var val_warns: Array[String] = []
	var total_vwl: int = 0

	var specs := [
		["events_stories", "events", "res://assets/data/l10n/vi/events_stories.json", "res://assets/data/l10n/en/events_stories.json"],
		["events_hooks", "templates", "res://assets/data/l10n/vi/events_hooks.json", "res://assets/data/l10n/en/events_hooks.json"],
	]
	for spec in specs:
		var dom: String = str(spec[0])
		var list_k: String = str(spec[1])
		var doc: Dictionary = gd.file(dom)
		var vi_recs: Dictionary = Dictionary(_load_json(str(spec[2])).get("records", {}))
		var en_recs: Dictionary = Dictionary(_load_json(str(spec[3])).get("records", {}))
		for raw_ev in Array(doc.get(list_k, [])):
			if not (raw_ev is Dictionary):
				continue
			var ev: Dictionary = raw_ev
			var eid: String = str(ev.get("id", ""))
			var has_vwl: bool = false
			var choices: Array = Array(ev.get("choices", []))
			for ci in choices.size():
				if not (choices[ci] is Dictionary):
					continue
				var ch: Dictionary = choices[ci]
				if not bool(ch.get("visible_when_locked", false)):
					continue
				has_vwl = true
				total_vwl += 1
				var h_vi: String = str(ch.get("lock_hint_vi", "")).strip_edges()
				var h_en: String = str(ch.get("lock_hint_en", "")).strip_edges()
				if h_vi == "" or h_en == "":
					missing.append("%s:%s[%d]" % [dom, eid, ci])
				if h_vi.length() > _EventDataValidator.MAX_LOCK_HINT_CHARS or h_en.length() > _EventDataValidator.MAX_LOCK_HINT_CHARS:
					too_long.append("%s:%s[%d]" % [dom, eid, ci])
				# Verify mirrored lock_hint in Tier-2 VI/EN overlays
				var vi_ch_arr: Array = Array(Dictionary(vi_recs.get(eid, {})).get("choices", []))
				var en_ch_arr: Array = Array(Dictionary(en_recs.get(eid, {})).get("choices", []))
				if ci < vi_ch_arr.size():
					assert_eq(str(Dictionary(vi_ch_arr[ci]).get("lock_hint", "")), h_vi, "VI overlay lock_hint matches for %s[%d]" % [eid, ci])
				if ci < en_ch_arr.size():
					assert_eq(str(Dictionary(en_ch_arr[ci]).get("lock_hint", "")), h_en, "EN overlay lock_hint matches for %s[%d]" % [eid, ci])
			if has_vwl:
				_EventDataValidator.validate_event_record(ev, dom, gd, val_errs, val_warns)

	assert_true(total_vwl >= 640, "audited all %d visible_when_locked choices across stories & hooks" % total_vwl)
	assert_eq(missing, [], "0 missing visible_when_locked bilingual hints")
	assert_eq(too_long, [], "0 lock hints exceed %d chars" % _EventDataValidator.MAX_LOCK_HINT_CHARS)
	assert_eq(val_errs, [], "EventDataValidator reports 0 errors on visible_when_locked events")


func test_mp35a_zero_non_address_token_mismatches_in_stories_and_hooks() -> void:
	var rx := RegEx.new()
	rx.compile("\\{([A-Za-z0-9_]+)\\}")
	var mismatches: Array[String] = []

	for dom in ["events_stories", "events_hooks", "quest_templates"]:
		var vi_recs: Dictionary = Dictionary(_load_json("res://assets/data/l10n/vi/%s.json" % dom).get("records", {}))
		var en_recs: Dictionary = Dictionary(_load_json("res://assets/data/l10n/en/%s.json" % dom).get("records", {}))
		for rec_id in vi_recs.keys():
			if not en_recs.has(rec_id):
				continue
			var vmap: Dictionary = {}
			var emap: Dictionary = {}
			_collect_strings(vi_recs[rec_id], "", vmap)
			_collect_strings(en_recs[rec_id], "", emap)
			for p in vmap.keys():
				if not emap.has(p):
					continue
				var vt: Array[String] = _non_address_tokens(str(vmap[p]), rx)
				var et: Array[String] = _non_address_tokens(str(emap[p]), rx)
				if vt != et:
					mismatches.append("%s:%s:%s vi=%s en=%s" % [dom, str(rec_id), str(p), str(vt), str(et)])

	assert_eq(mismatches, [], "0 non-address {token} mismatches across events_stories, events_hooks & quest_templates")


# --- MP-35b: 44/44 Spirit Beast overlays & readable Codex catalogues -----------------------------

func test_mp35b_all_44_spirit_beast_overlays_and_readable_codex_entries() -> void:
	var gd: GameData = game_data()
	var wh: Dictionary = gd.file("world_history")
	var beasts: Array = Array(wh.get("beasts", []))
	assert_eq(beasts.size(), 44, "world_history contains 44 named Spirit Beasts (36 bonded + 8 wild)")

	var wh_vi: Dictionary = Dictionary(_load_json("res://assets/data/l10n/vi/world_history.json").get("records", {}))
	var wh_en: Dictionary = Dictionary(_load_json("res://assets/data/l10n/en/world_history.json").get("records", {}))
	for raw_b in beasts:
		var b: Dictionary = raw_b
		var bk: String = str(b.get("key", ""))
		var okey: String = "beast." + bk
		assert_true(wh_vi.has(okey), "VI world_history overlay has %s" % okey)
		assert_true(wh_en.has(okey), "EN world_history overlay has %s" % okey)
		for fld in ["name", "title", "backstory", "appearance", "bond"]:
			assert_true(str(Dictionary(wh_vi.get(okey, {})).get(fld, "")).strip_edges() != "", "VI %s.%s non-empty" % [okey, fld])
			assert_true(str(Dictionary(wh_en.get(okey, {})).get(fld, "")).strip_edges() != "", "EN %s.%s non-empty" % [okey, fld])
		assert_false(str(Dictionary(wh_en.get(okey, {})).get("bond", "")).contains(".md"), "EN %s.bond has no .md jargon" % okey)

	var codex := Codex.new(gd, CodexStore.new())

	# BOOK_BEASTS: readable backstories instead of raw species
	var beast_cat: Dictionary = codex._authored_catalogue(Codex.BOOK_BEASTS)
	for raw_b in beasts:
		var b: Dictionary = raw_b
		var bk: String = str(b.get("key", ""))
		assert_true(beast_cat.has(bk), "Codex BOOK_BEASTS has %s" % bk)
		var entry: Dictionary = Dictionary(beast_cat[bk])
		var desc: String = str(entry.get("desc", ""))
		assert_true(desc.length() >= 30, "BOOK_BEASTS[%s] has readable backstory (len=%d)" % [bk, desc.length()])
		assert_true(desc != str(b.get("species", "")), "BOOK_BEASTS[%s] desc is not raw species" % bk)
		assert_false(desc.contains(".md"), "BOOK_BEASTS[%s] desc has no .md ref" % bk)

	# BOOK_SECRETS: human-readable titles and non-empty descriptions (no raw secret_realm / empty tile_secrets)
	var secret_cat: Dictionary = codex._authored_catalogue(Codex.BOOK_SECRETS)
	for raw_s in Array(wh.get("hidden_slots", [])):
		var sid: String = str(Dictionary(raw_s).get("slot", ""))
		var se: Dictionary = Dictionary(secret_cat.get(sid, {}))
		assert_false(str(se.get("title", "")).contains("secret_realm"), "hidden slot %s title hides snake_case kind" % sid)
		assert_true(str(se.get("desc", "")).length() >= 20, "hidden slot %s resolves readable origin desc" % sid)
	for raw_ts in Array(wh.get("tile_secrets", [])):
		var tsid: String = str(Dictionary(raw_ts).get("slot", ""))
		var te: Dictionary = Dictionary(secret_cat.get(tsid, {}))
		assert_false(str(te.get("title", "")).begins_with(tsid), "tile secret %s title does not start with raw slot ID" % tsid)
		assert_true(str(te.get("desc", "")).length() >= 20, "tile secret %s has non-empty readable desc" % tsid)

	# BOOK_CAST: readable name & bio
	var cast_cat: Dictionary = codex._authored_catalogue(Codex.BOOK_CAST)
	var doan: Dictionary = Dictionary(cast_cat.get("doan_ngoc_hanh", {}))
	assert_eq(str(doan.get("title", "")), "Doãn Ngọc Hành", "BOOK_CAST title is character name")
	assert_true(str(doan.get("desc", "")).contains("Thiên Xu Tông"), "BOOK_CAST desc carries role/bio")


# --- MP-35c: Narrator._talk_template gender-aware addressing -------------------------------------

func test_mp35c_narrator_talk_template_uses_gender_aware_pronoun() -> void:
	assert_eq(Narrator.third_person_pronoun_vi({"gender": "female"}), "Nàng", "female -> Nàng")
	assert_eq(Narrator.third_person_pronoun_vi({"sex": "F"}), "Nàng", "sex=F -> Nàng")
	assert_eq(Narrator.third_person_pronoun_vi({"gender": "male"}), "Hắn", "male -> Hắn")
	assert_eq(Narrator.third_person_pronoun_vi({"sex": "M"}), "Hắn", "sex=M -> Hắn")
	assert_eq(Narrator.third_person_pronoun_vi({}), "Người ấy", "missing gender -> neutral Người ấy")
	assert_eq(Narrator.third_person_pronoun_en({"gender": "female"}), "She", "female -> She")
	assert_eq(Narrator.third_person_pronoun_en({"gender": "male"}), "He", "male -> He")
	assert_eq(Narrator.third_person_pronoun_en({}), "They", "missing gender -> neutral They")

	var gd: GameData = game_data()
	var db := WorldDB.new()
	var place_id: String = db.add("places", {"name": "Thanh Phong Cốc", "type": "valley", "danger": 1, "region_id": "rg_1"})
	db.put("regions", {"id": "rg_1", "name": "Đông Châu"})
	var sect_id: String = db.add("sects", {"name": "Thanh Vân Tông", "alignment_name": "Chính Đạo", "members": []})
	var c := TestFixtures.character({"moc": 65.0}, 55, 1, 0)
	c.name = "Lâm Thanh"
	c.location_id = place_id
	c.sect_id = sect_id
	c.id = db.add("people", c.to_dict())

	var f_id: String = db.add("people", {
		"name": "Bạch Ngưng Lộ", "gender": "female", "alive": true, "is_player": false,
		"realm_index": 1, "stage": 0, "archetype": "kiem_tu", "sect_id": sect_id,
		"location_id": place_id, "traits": ["calm"], "attitude": 20, "age": 24,
	})
	var m_id: String = db.add("people", {
		"name": "Trần Mặc", "gender": "male", "alive": true, "is_player": false,
		"realm_index": 1, "stage": 0, "archetype": "kiem_tu", "sect_id": sect_id,
		"location_id": place_id, "traits": ["calm"], "attitude": 20, "age": 35,
	})
	var u_id: String = db.add("people", {
		"name": "Vô Danh Khách", "alive": true, "is_player": false,
		"realm_index": 1, "stage": 0, "archetype": "kiem_tu", "sect_id": sect_id,
		"location_id": place_id, "traits": ["calm"], "attitude": 20, "age": 40,
	})
	db.log_event(1204, 1, "rumour", "Một bí cảnh mới mở ở Bắc Cương.", [f_id, m_id, u_id], [place_id], [])

	var sheet := StatSheet.build(c, gd, db, TestFixtures.tree())
	var builds := BuildGenerator.new(gd, TestFixtures.tree(), db)
	var templates := EventTemplateSource.new(gd, db, builds)
	var validator := EventValidator.new(gd, db, builds)
	var llm := LlmService.new(gd, func(_k): return "", "")
	llm.enabled = false
	var narrator := Narrator.new(gd, db, llm, templates, validator)

	with_locale("vi", func() -> void:
		var ctx_vi: Dictionary = EventContext.build(c, gd, db, sheet, 1205, 1, "vi")
		ctx_vi["locale"] = "vi"

		var f_res: Dictionary = narrator.talk(db.get_record("people", f_id), ctx_vi, "Chào đạo hữu", rng(3501))
		assert_true(str(f_res.get("reply", "")).contains('Nàng kể: "'), "female NPC uses 'Nàng kể:' (got: %s)" % str(f_res.get("reply", "")))
		assert_false(str(f_res.get("reply", "")).contains('Hắn kể:'), "female NPC never uses 'Hắn kể:'")

		var m_res: Dictionary = narrator.talk(db.get_record("people", m_id), ctx_vi, "Chào đạo hữu", rng(3502))
		assert_true(str(m_res.get("reply", "")).contains('Hắn kể: "'), "male NPC uses 'Hắn kể:'")

		var u_res: Dictionary = narrator.talk(db.get_record("people", u_id), ctx_vi, "Chào đạo hữu", rng(3503))
		assert_true(str(u_res.get("reply", "")).contains('Người ấy kể: "'), "unspecified gender NPC uses neutral 'Người ấy kể:'")
	)

	with_locale("en", func() -> void:
		var ctx_en: Dictionary = EventContext.build(c, gd, db, sheet, 1205, 1, "en")
		ctx_en["locale"] = "en"

		var f_en: Dictionary = narrator.talk(db.get_record("people", f_id), ctx_en, "Greetings", rng(3501))
		assert_true(str(f_en.get("reply", "")).contains('She shares: "'), "female NPC uses 'She shares:' (got: %s)" % str(f_en.get("reply", "")))
		assert_false(str(f_en.get("reply", "")).contains('He shares:'), "female NPC never uses 'He shares:'")

		var m_en: Dictionary = narrator.talk(db.get_record("people", m_id), ctx_en, "Greetings", rng(3502))
		assert_true(str(m_en.get("reply", "")).contains('He shares: "'), "male NPC uses 'He shares:'")

		var u_en: Dictionary = narrator.talk(db.get_record("people", u_id), ctx_en, "Greetings", rng(3503))
		assert_true(str(u_en.get("reply", "")).contains('They share: "'), "unspecified gender NPC uses neutral 'They share:'")
	)


# --- MP-35d: 8 Act X / Act XI / Great Project / Companion achievements ---------------------------

func test_mp35d_eight_new_achievements_bilingual_and_triggerable() -> void:
	var gd: GameData = game_data()
	var cat: Dictionary = gd.file("meta_achievements")
	var entries: Array = Array(cat.get("achievements", []))
	assert_eq(entries.size(), 50, "50 total achievements (40 baseline + 8 Act X/XI/GP/companion + 1 FP-61 Hóa Thần pinnacle + 1 FP-73 Phi Thăng)")

	var by_id: Dictionary = {}
	for raw_a in entries:
		var a: Dictionary = raw_a
		by_id[str(a.get("id", ""))] = a

	var vi_recs: Dictionary = Dictionary(_load_json("res://assets/data/l10n/vi/meta_achievements.json").get("records", {}))
	var en_recs: Dictionary = Dictionary(_load_json("res://assets/data/l10n/en/meta_achievements.json").get("records", {}))
	for aid in _NEW_ACHIEVEMENT_IDS:
		assert_true(by_id.has(aid), "meta_achievements.json contains %s" % aid)
		assert_true(vi_recs.has(aid), "vi/meta_achievements.json contains %s" % aid)
		assert_true(en_recs.has(aid), "en/meta_achievements.json contains %s" % aid)
		assert_true(str(Dictionary(vi_recs[aid]).get("name", "")).strip_edges() != "", "VI %s has name" % aid)
		assert_true(str(Dictionary(vi_recs[aid]).get("desc", "")).strip_edges() != "", "VI %s has desc" % aid)
		assert_true(str(Dictionary(en_recs[aid]).get("name", "")).strip_edges() != "", "EN %s has name" % aid)
		assert_true(str(Dictionary(en_recs[aid]).get("desc", "")).strip_edges() != "", "EN %s has desc" % aid)

	# Verify runtime evaluation for all 8 new badges
	var db := WorldDB.new()
	var c := TestFixtures.character({"moc": 60.0}, 60, 0, 0)
	c.name = "Lâm Đạo"
	c.is_player = true
	c.birth_mode = "thien_dinh"
	c.id = db.add("people", c.to_dict())
	var s: GameSession = _mock_session_for_achievements(gd, db, c, true)
	var ach := Achievements.new(gd, AchievementStore.new(""))

	for aid in _NEW_ACHIEVEMENT_IDS:
		assert_false(ach.met(s, Dictionary(by_id[aid]["condition"])), "new badge %s starts unmet" % aid)

	# 1. Spirit Gardening L5
	c.skills["linh_thuc"] = {"level": 5}
	assert_true(ach.met(s, Dictionary(by_id["linh_thuc_tong_su"]["condition"])), "linh_thuc_tong_su met at skill level 5")

	# 2. Dao Slip Resonance
	db.log_event(1250, 1, "dao_slip_resonance", "Resonated with slip", [c.id], [], [])
	assert_true(ach.met(s, Dictionary(by_id["dao_gian_cam_ung"]["condition"])), "dao_gian_cam_ung met after dao_slip_resonance event")

	# 3. Pack Sovereign (3 Spirit Beasts)
	c.beasts = ["b1", "b2", "b3"]
	assert_true(ach.met(s, Dictionary(by_id["van_thu_chi_chu"]["condition"])), "van_thu_chi_chu met with 3 beasts")

	# 4. Beast Breakthrough
	db.log_event(1252, 2, "player_beast_advance", "Beast advanced", [c.id], [], [])
	assert_true(ach.met(s, Dictionary(by_id["linh_thu_dot_pha"]["condition"])), "linh_thu_dot_pha met after player_beast_advance")

	# 5. Swarm Sovereign
	db.log_event(1254, 1, "player_swarm_sovereign", "Swarm Sovereign awakened", [c.id], [], [])
	assert_true(ach.met(s, Dictionary(by_id["trung_vuong_thuc_tinh"]["condition"])), "trung_vuong_thuc_tinh met after player_swarm_sovereign")

	# 6 & 7. Step-1 & Step-2 Heavenly Tribulation (gated by requires_tribulation)
	c.realm_index = gd.realm_index("nguyen_anh")
	assert_true(ach.met(s, Dictionary(by_id["do_kiep_nguyen_anh"]["condition"])), "do_kiep_nguyen_anh met at Nguyên Anh")
	assert_true(Achievements.tribulation_eligible(s, Dictionary(by_id["do_kiep_nguyen_anh"])), "do_kiep_nguyen_anh eligible with tribulation ON")
	s.tribulation_enabled = false
	assert_false(Achievements.tribulation_eligible(s, Dictionary(by_id["do_kiep_nguyen_anh"])), "do_kiep_nguyen_anh gated when tribulation OFF")
	s.tribulation_enabled = true
	c.realm_index = gd.realm_index("hoa_than")
	assert_true(ach.met(s, Dictionary(by_id["do_kiep_hoa_than"]["condition"])), "do_kiep_hoa_than met at Hóa Thần")
	assert_true(Achievements.tribulation_eligible(s, Dictionary(by_id["do_kiep_hoa_than"])), "do_kiep_hoa_than eligible with tribulation ON")

	# 8. Great Project Completed
	db.log_event(1258, 3, "great_project_completed", "Monument completed", [c.id], [], [])
	assert_true(ach.met(s, Dictionary(by_id["ky_quan_hoan_thanh"]["condition"])), "ky_quan_hoan_thanh met after great_project_completed")

	# Heir-life (Continue mode, is_heir_life == true) regression check for all 4 new milestone badges:
	# legacy WorldDB events alone must NOT count on an heir life, whereas _record_milestone() must.
	s.is_heir_life = true
	c.player_milestones.clear()
	var heir_milestone_pairs := [
		["dao_gian_cam_ung", "dao_slip_resonance"],
		["linh_thu_dot_pha", "player_beast_advance"],
		["trung_vuong_thuc_tinh", "player_swarm_sovereign"],
		["ky_quan_hoan_thanh", "great_project_completed"],
	]
	for pair in heir_milestone_pairs:
		var aid: String = str(pair[0])
		var mid: String = str(pair[1])
		assert_false(ach.met(s, Dictionary(by_id[aid]["condition"])), "heir life ignores legacy event alone for %s" % aid)
		s._record_milestone(mid)
		assert_true(ach.met(s, Dictionary(by_id[aid]["condition"])), "heir life earns %s after _record_milestone('%s')" % [aid, mid])
	s.shutdown()


# === Event News, NewsWindow, Dialogue Voice & Wiki Guides ===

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


func test_c10_chronicle_renders_literary_great_project_and_war_outcomes() -> void:
	var gd: GameData = game_data()
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	track_session(s)
	s.db = WorldDB.new()
	s.year = 1400
	s.season = 3
	s.db.put("sects", {"id": "s_w1", "name": "Huyền Hạc Tông", "kind": "great"})
	s.db.put("sects", {"id": "s_w2", "name": "Tử Phượng Môn", "kind": "great"})
	s.db.log_event(1375, 1, "great_project_completed", "", [], [], [], {"text_key": "history.great_project_completed", "text_params": {"project_name": "Kim Sa Quán", "place_name": "Đào Sa Thị", "stage": 4, "max_stages": 4}})
	s.db.log_event(1381, 0, "sect_war_ended", "", ["s_w1", "s_w2"], [], [], {"sects": ["s_w1", "s_w2"], "outcome": "victory"})
	var loc_en := _make_loc("en")
	var loc_vi := _make_loc("vi")
	var hl_en: Dictionary = QueryChronicle.world_headlines(s, {"limit": 20, "year_min": 1350, "year_max": 1400, "loc": loc_en, "locale": "en"})
	var hl_vi: Dictionary = QueryChronicle.world_headlines(s, {"limit": 20, "year_min": 1350, "year_max": 1400, "loc": loc_vi, "locale": "vi"})
	var saw_gp: bool = false
	var saw_we: bool = false
	for it_v in Array(hl_en.get("items", [])):
		var it: Dictionary = it_v as Dictionary
		var t: String = str(it.get("type", ""))
		var txt: String = str(it.get("text", ""))
		if t == "great_project_completed":
			saw_gp = true
			assert_false(txt.contains("Stage 4/4") or txt.contains("Signature Landmark Perk"), "EN great_project_completed literary prose: %s" % txt)
		elif t == "sect_war_ended":
			saw_we = true
			assert_eq(int(it.get("importance_tier", 0)), 4, "sect_war_ended is Tier 4")
	assert_true(saw_gp and saw_we, "great_project_completed and sect_war_ended appear in Top-20 headlines")
	for it_vv in Array(hl_vi.get("items", [])):
		var itv: Dictionary = it_vv as Dictionary
		if str(itv.get("type", "")) == "great_project_completed":
			var txtv: String = str(itv.get("text", ""))
			assert_false(txtv.contains("Giai đoạn 4/4") or txtv.contains("Đặc Hiệu Địa Tiêu"), "VI great_project_completed literary prose: %s" % txtv)
