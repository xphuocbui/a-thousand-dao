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
	var ctx: Dictionary = EventContext.build(c, gd, db, sheet, 1205, 1, "vi")

	var f_res: Dictionary = narrator.talk(db.get_record("people", f_id), ctx, "Chào đạo hữu", rng(3501))
	assert_true(str(f_res.get("reply", "")).contains('Nàng kể: "'), "female NPC uses 'Nàng kể:' (got: %s)" % str(f_res.get("reply", "")))
	assert_false(str(f_res.get("reply", "")).contains('Hắn kể:'), "female NPC never uses 'Hắn kể:'")

	var m_res: Dictionary = narrator.talk(db.get_record("people", m_id), ctx, "Chào đạo hữu", rng(3502))
	assert_true(str(m_res.get("reply", "")).contains('Hắn kể: "'), "male NPC uses 'Hắn kể:'")

	var u_res: Dictionary = narrator.talk(db.get_record("people", u_id), ctx, "Chào đạo hữu", rng(3503))
	assert_true(str(u_res.get("reply", "")).contains('Người ấy kể: "'), "unspecified gender NPC uses neutral 'Người ấy kể:'")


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
