extends DaoTestSuite
## Phase C cross-provider review regression suite (Lane C-XP-3):
## - Pre-C save compatibility for world_history.json tile_secrets (66 restored HEAD slots,
##   14 fresh wilderness slots with zero collision, 14 retired HEAD slots in legacy_tile_secrets).
## - EN + VI Tier-2 l10n parity across all 80 active + 14 legacy tile_secret.* records and Codex fallback.
## - Unique tile_secret names, valid hidden_slots origins, valid 540x360 coordinates.
## - khuc_lao_dieu -> khuc_tich_ba kin tie direction (grandparent_of).
## - Canon Bắc Thần Ước / Thiên Nguyên glossary terms, swe_c2_06/swe_c2_14 lifespan reachability,
##   and dao.json quote polish.


func _make_live_loc() -> Loc:
	var gd := game_data()
	var cfg: Dictionary = gd.file("l10n_config").duplicate(true)
	return Loc.new(cfg, TranslationDomain.new(), Loc.DEFAULT_CATALOG_DIR, Loc.DEFAULT_OVERLAY_ROOT, gd)


func _fated_char() -> Character:
	var c := Character.new()
	c.name = "Thẩm Thanh"
	c.birth_mode = "thien_dinh"
	c.origin = "tan_tu"
	c.realm_index = 1
	c.stage = 0
	c.age = 42.0
	return c


func _find_tile_secret(wh: Dictionary, slot_id: String) -> Dictionary:
	for raw_ts in Array(wh.get("tile_secrets", [])):
		if raw_ts is Dictionary and str((raw_ts as Dictionary).get("slot", "")) == slot_id:
			return raw_ts as Dictionary
	return {}


func test_retained_tile_secrets_preserve_head_slot_ids_kinds_and_candidates() -> void:
	var gd := game_data()
	var wh: Dictionary = gd.file("world_history")
	var active: Array = Array(wh.get("tile_secrets", []))
	var legacy: Dictionary = Dictionary(wh.get("legacy_tile_secrets", {}))

	assert_eq(active.size(), 80, "world_history.json maintains exactly 80 active tile_secrets")
	assert_eq(legacy.size(), 14, "world_history.json preserves all 14 retired HEAD slots in legacy_tile_secrets")

	# Region 1 retained HEAD slots keep exact HEAD slot ID, kind, region, and candidate coordinates.
	var s1_2: Dictionary = _find_tile_secret(wh, "S1-2")
	assert_false(s1_2.is_empty(), "S1-2 exists in active tile_secrets")
	assert_eq(str(s1_2.get("kind", "")), "rare herb patch", "S1-2 keeps HEAD kind rare herb patch")
	assert_eq(int(s1_2.get("region", -1)), 1, "S1-2 stays in region 1")
	var s1_2_cands: Array = Array(s1_2.get("candidates", []))
	assert_eq(s1_2_cands.size(), 3, "S1-2 has 3 candidates")
	assert_eq([int(s1_2_cands[0][0]), int(s1_2_cands[0][1])], [300, 124], "S1-2 preserves HEAD candidate [300, 124]")

	var s1_4: Dictionary = _find_tile_secret(wh, "S1-4")
	assert_false(s1_4.is_empty(), "S1-4 exists in active tile_secrets")
	assert_eq(str(s1_4.get("kind", "")), "hidden spring", "S1-4 keeps HEAD kind hidden spring")
	assert_eq(int(s1_4.get("region", -1)), 1, "S1-4 stays in region 1")
	var s1_4_cands: Array = Array(s1_4.get("candidates", []))
	assert_eq([int(s1_4_cands[0][0]), int(s1_4_cands[0][1])], [301, 97], "S1-4 preserves HEAD candidate [301, 97]")

	# Region 2 retained pocket vein keeps exact HEAD slot ID S2-4.
	var s2_4: Dictionary = _find_tile_secret(wh, "S2-4")
	assert_false(s2_4.is_empty(), "S2-4 exists in active tile_secrets")
	assert_eq(str(s2_4.get("kind", "")), "pocket vein", "S2-4 keeps HEAD kind pocket vein")
	var s2_4_cands: Array = Array(s2_4.get("candidates", []))
	assert_eq([int(s2_4_cands[0][0]), int(s2_4_cands[0][1])], [112, 72], "S2-4 preserves HEAD candidate [112, 72]")

	# Zero slot ID overlap between active tile_secrets and legacy_tile_secrets.
	var active_ids: Dictionary = {}
	for raw_ts in active:
		var ts: Dictionary = Dictionary(raw_ts)
		var sid: String = str(ts.get("slot", ""))
		assert_false(sid.is_empty(), "active tile_secret has non-empty slot")
		assert_false(active_ids.has(sid), "duplicate active slot ID: %s" % sid)
		assert_false(legacy.has(sid), "active slot %s must never collide with legacy_tile_secrets" % sid)
		active_ids[sid] = true


func test_legacy_tile_secrets_resolve_in_l10n_and_codex() -> void:
	var gd := game_data()
	var wh: Dictionary = gd.file("world_history")
	var legacy: Dictionary = Dictionary(wh.get("legacy_tile_secrets", {}))

	# Retired HEAD S1-1 (pocket vein at [296, 126]) lives in legacy_tile_secrets for pre-C saves.
	assert_true(legacy.has("S1-1"), "retired HEAD slot S1-1 preserved in legacy_tile_secrets")
	var s1_1: Dictionary = Dictionary(legacy["S1-1"])
	assert_eq(str(s1_1.get("slot", "")), "S1-1", "legacy S1-1 slot field matches key")
	assert_eq(int(s1_1.get("region", -1)), 1, "legacy S1-1 stays in region 1")
	assert_eq(str(s1_1.get("kind", "")), "pocket vein", "legacy S1-1 keeps HEAD kind pocket vein")
	var s1_1_cands: Array = Array(s1_1.get("candidates", []))
	assert_eq(s1_1_cands.size(), 3, "legacy S1-1 keeps all 3 HEAD candidates")
	assert_eq([int(s1_1_cands[0][0]), int(s1_1_cands[0][1])], [296, 126], "legacy S1-1 keeps HEAD candidate [296, 126]")

	# EN and VI l10n resolution via Loc.resolve_optional_data for S1-1 and all 14 legacy slots.
	var loc_en: Loc = _make_live_loc()
	loc_en.set_locale("en")
	var loc_vi: Loc = _make_live_loc()
	loc_vi.set_locale("vi")

	for raw_key in legacy.keys():
		var lid: String = str(raw_key)
		var rec_key: String = "tile_secret." + lid
		var name_en: String = loc_en.resolve_optional_data("world_history", rec_key, "name")
		var name_vi: String = loc_vi.resolve_optional_data("world_history", rec_key, "name")
		var lore_en: String = loc_en.resolve_optional_data("world_history", rec_key, "lore")
		var lore_vi: String = loc_vi.resolve_optional_data("world_history", rec_key, "lore")
		assert_false(name_en.is_empty(), "%s resolves EN name" % rec_key)
		assert_false(name_vi.is_empty(), "%s resolves VI name" % rec_key)
		assert_false(lore_en.is_empty(), "%s resolves EN lore" % rec_key)
		assert_false(lore_vi.is_empty(), "%s resolves VI lore" % rec_key)
		assert_true(lore_en != lore_vi, "%s has distinct EN and VI lore" % rec_key)

	# Codex fallback resolves legacy S1-1 cleanly for pre-C saves that already discovered it.
	var codex := Codex.new(gd, CodexStore.new())
	var fated := _fated_char()
	codex.record(Codex.BOOK_SECRETS, "S1-1", CodexStore.LEVEL_KNOWN, fated, false, 1205)
	var visible: Array = codex.visible_entries(Codex.BOOK_SECRETS)
	var found_s1_1: Dictionary = {}
	for raw_item in visible:
		var item: Dictionary = Dictionary(raw_item)
		if str(item.get("id", "")) == "S1-1":
			found_s1_1 = item
			break
	assert_false(found_s1_1.is_empty(), "Codex BOOK_SECRETS resolves retired legacy slot S1-1")
	assert_eq(str(found_s1_1.get("secret_kind", "")), "pocket vein", "Codex legacy S1-1 keeps pocket vein kind")
	assert_true(str(found_s1_1.get("desc", "")).length() >= 20, "Codex legacy S1-1 has readable lore/desc")

	var cands: Array = codex.hidden_place_candidates("S1-1")
	assert_eq(cands.size(), 3, "Codex hidden_place_candidates resolves all 3 legacy S1-1 candidates")
	assert_eq(Array(Dictionary(cands[0]).get("tile", [])), [296, 126], "Codex legacy S1-1 first candidate is [296, 126]")


func test_all_tile_secrets_have_unique_names_valid_origins_and_l10n_parity() -> void:
	var gd := game_data()
	var wh: Dictionary = gd.file("world_history")
	var active: Array = Array(wh.get("tile_secrets", []))
	var legacy: Dictionary = Dictionary(wh.get("legacy_tile_secrets", {}))

	var event_ids: Dictionary = {}
	for raw_ev in Array(wh.get("events", [])):
		if raw_ev is Dictionary:
			event_ids[str((raw_ev as Dictionary).get("id", ""))] = true

	var loc_en: Loc = _make_live_loc()
	loc_en.set_locale("en")
	var loc_vi: Loc = _make_live_loc()
	loc_vi.set_locale("vi")

	var seen_names: Dictionary = {}
	for raw_ts in active:
		var ts: Dictionary = Dictionary(raw_ts)
		var sid: String = str(ts.get("slot", ""))
		var nm: String = str(ts.get("name", "")).strip_edges()
		assert_false(nm.is_empty(), "active tile_secret %s has non-empty name" % sid)
		assert_false(seen_names.has(nm), "duplicate tile_secret name '%s' on %s" % [nm, sid])
		seen_names[nm] = sid

		var origin_id: String = str(ts.get("origin", "")).strip_edges()
		if not origin_id.is_empty():
			assert_true(event_ids.has(origin_id), "tile_secret %s origin '%s' exists in events" % [sid, origin_id])

		var reg: int = int(ts.get("region", -1))
		assert_true(reg >= 1 and reg <= 20, "tile_secret %s region %d in 1..20" % [sid, reg])
		for raw_c in Array(ts.get("candidates", [])):
			var pt: Array = Array(raw_c)
			assert_eq(pt.size(), 2, "tile_secret %s candidate has [x, y]" % sid)
			var cx: int = int(pt[0])
			var cy: int = int(pt[1])
			assert_true(cx >= 0 and cx < 540 and cy >= 0 and cy < 360, "tile_secret %s coord [%d,%d] in 540x360" % [sid, cx, cy])

		var rec_key: String = "tile_secret." + sid
		assert_false(loc_en.resolve_optional_data("world_history", rec_key, "name").is_empty(), "%s EN name present" % rec_key)
		assert_false(loc_vi.resolve_optional_data("world_history", rec_key, "name").is_empty(), "%s VI name present" % rec_key)
		assert_false(loc_en.resolve_optional_data("world_history", rec_key, "lore").is_empty(), "%s EN lore present" % rec_key)
		assert_false(loc_vi.resolve_optional_data("world_history", rec_key, "lore").is_empty(), "%s VI lore present" % rec_key)

	for raw_key in legacy.keys():
		var lid: String = str(raw_key)
		var lts: Dictionary = Dictionary(legacy[lid])
		var lnm: String = str(lts.get("name", "")).strip_edges()
		assert_false(lnm.is_empty(), "legacy tile_secret %s has non-empty name" % lid)
		assert_false(seen_names.has(lnm), "legacy tile_secret %s duplicates name '%s'" % [lid, lnm])
		seen_names[lnm] = lid

	# Verify hidden_slots origins also point to valid events.
	for raw_hs in Array(wh.get("hidden_slots", [])):
		var hs: Dictionary = Dictionary(raw_hs)
		var oid: String = str(hs.get("origin", "")).strip_edges()
		assert_true(event_ids.has(oid), "hidden_slot %s origin '%s' exists in events" % [str(hs.get("slot", "")), oid])


func test_khuc_lao_dieu_kin_tie_is_grandparent_of() -> void:
	var gd := game_data()
	var wh: Dictionary = gd.file("world_history")
	var found: Dictionary = {}
	for raw_tie in Array(wh.get("ties", [])):
		if not (raw_tie is Dictionary):
			continue
		var tie: Dictionary = raw_tie as Dictionary
		if str(tie.get("a", "")) == "khuc_lao_dieu" and str(tie.get("b", "")) == "khuc_tich_ba" and str(tie.get("kind", "")) == "kin":
			found = tie
			break
	assert_false(found.is_empty(), "kin tie khuc_lao_dieu -> khuc_tich_ba exists")
	assert_eq(str(found.get("relation", "")), "grandparent_of", "khuc_lao_dieu is grandparent_of khuc_tich_ba")


func test_phase_c_glossary_lifespan_and_dao_quote_fixes() -> void:
	var gd := game_data()

	# Glossary records canon Bắc Thần Ước and Thiên Nguyên.
	var glossary: Dictionary = gd.file("glossary")
	var term_ids: Dictionary = {}
	for raw_t in Array(glossary.get("terms", [])):
		if raw_t is Dictionary:
			term_ids[str((raw_t as Dictionary).get("id", ""))] = raw_t
	assert_true(term_ids.has("bac_than_uoc"), "glossary records bac_than_uoc")
	assert_true(term_ids.has("thien_nguyen"), "glossary records thien_nguyen")
	assert_eq(str(Dictionary(term_ids["bac_than_uoc"]).get("vi", "")), "Bắc Thần Ước")
	assert_eq(str(Dictionary(term_ids["thien_nguyen"]).get("vi", "")), "Thiên Nguyên")

	# Primary-branch lifespan reachability for swe_c2_06 and swe_c2_14.
	var wse: Dictionary = gd.file("world_scripted_events")
	var ev06: Dictionary = {}
	var ev14: Dictionary = {}
	for raw_e in Array(wse.get("events", [])):
		if not (raw_e is Dictionary):
			continue
		var e: Dictionary = raw_e as Dictionary
		if str(e.get("id", "")) == "swe_c2_06":
			ev06 = e
		elif str(e.get("id", "")) == "swe_c2_14":
			ev14 = e
	assert_eq(int(ev06.get("year", 0)), 1272, "swe_c2_06 fires in Year 1272 while tao_mo_tu (born 1080) is within Trúc Cơ lifespan")
	assert_eq(int(ev14.get("year", 0)), 1294, "swe_c2_14 fires in Year 1294 while bach_ngung_lo (born 1182) is within Luyện Khí lifespan")

	# Dao quote polish for thai_hu and van_co.
	var loc_en: Loc = _make_live_loc()
	loc_en.set_locale("en")
	var thai_hu_q: String = loc_en.resolve_optional_data("dao", "thai_hu", "dao_quote")
	var van_co_q: String = loc_en.resolve_optional_data("dao", "van_co", "dao_quote")
	assert_true(thai_hu_q.contains("Great Void"), "thai_hu EN quote uses Great Void")
	assert_false(thai_hu_q.contains("Great Vacuum"), "thai_hu EN quote no longer uses Great Vacuum")
	assert_false(van_co_q.contains("drink calmly and stay"), "van_co EN quote replaced awkward phrasing")
