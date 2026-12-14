extends DaoTestSuite
## World tile secrets compatibility, evergreen UI & secrets localization, minor-sect regional
## market shocks, prodigy scoring, winter auction persistence, and evergreen chronicles.

const _EvergreenWorldCycles := preload("res://src/gameplay/world/evergreen_world_cycles.gd")


func _make_live_loc() -> Loc:
	var gd := game_data()
	var cfg: Dictionary = gd.file("l10n_config").duplicate(true)
	return Loc.new(cfg, TranslationDomain.new(), Loc.DEFAULT_CATALOG_DIR, Loc.DEFAULT_OVERLAY_ROOT, gd)


func _make_loc(gd: GameData, locale_code: String) -> Loc:
	var l := Loc.new({}, TranslationDomain.new(), Loc.DEFAULT_CATALOG_DIR, Loc.DEFAULT_OVERLAY_ROOT, gd)
	l.set_locale(locale_code)
	return l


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


func _find_node(root: Node, target_name: String) -> Node:
	if root == null:
		return null
	if root.name == target_name:
		return root
	for child in root.get_children():
		var hit: Node = _find_node(child, target_name)
		if hit != null:
			return hit
	return null


func _first_cycle_year_with_mod(seed_str: String, cycle_id: String, mod_base: int, want_rem: int, gd: GameData) -> int:
	var y: int = _EvergreenWorldCycles.next_cycle_year(seed_str, cycle_id, 1249, gd)
	for _i in 40:
		if posmod(y, mod_base) == want_rem:
			return y
		y = _EvergreenWorldCycles.next_cycle_year(seed_str, cycle_id, y, gd)
	return y


# --- Tile secrets compatibility, legacy fallback, kin ties, glossary & quotes --------------------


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


# --- Minor sect market_shock & trade_partnership regional market resolution ----------------------


func test_scripted_market_shock_and_trade_partnership_resolve_minor_sect_regional_markets() -> void:
	var gd := game_data()
	var s := track_session(TestFixtures.cached_session(4242, {"mode": "roll", "gender": "male", "origin": "tan_tu"}))
	var db: WorldDB = s.db

	var van_hac_id: String = ""
	var tung_dao_id: String = ""
	var thai_chi_id: String = ""
	for sec in db.all("sects"):
		var k: String = str(sec.get("key", ""))
		if k == "van_hac":
			van_hac_id = str(sec.id)
		elif k == "tung_dao":
			tung_dao_id = str(sec.id)
		elif k == "thai_chi":
			thai_chi_id = str(sec.id)
	assert_true(van_hac_id != "" and tung_dao_id != "" and thai_chi_id != "", "canonical sects present in cached world")

	var td_mk_id: String = WorldEconomy.market_id(tung_dao_id)
	var td_mk_before: Dictionary = db.get_record(WorldEconomy.TABLE, td_mk_id)
	assert_false(td_mk_before.is_empty(), "Tùng Đào Cung Great Sect market exists")
	var tal_before: Dictionary = {}
	for bkey in ["classes", "crafted"]:
		var bkt: Dictionary = Dictionary(td_mk_before.get(bkey, {}))
		for cid in bkt:
			if bkt[cid] is Dictionary:
				var cl: Dictionary = bkt[cid] as Dictionary
				if str(cid) == "talisman" or str(cl.get("kind", "")) == "talisman":
					tal_before["%s:%s" % [bkey, str(cid)]] = float(cl.get("p", 1.0))
	var shocks_before: int = Array(td_mk_before.get("event_shocks", [])).size()

	# Find canonical swe_c2_01 and force branch forged_thirteenth_leaf (market_shock on minor sect van_hac).
	var swe_c2_01: Dictionary = {}
	for raw_ev in Array(gd.file("world_scripted_events").get("events", [])):
		if raw_ev is Dictionary and str((raw_ev as Dictionary).get("id", "")) == "swe_c2_01":
			swe_c2_01 = (raw_ev as Dictionary).duplicate(true)
			break
	assert_false(swe_c2_01.is_empty(), "swe_c2_01 exists in world_scripted_events.json")
	ScriptedWorldEvents.set_world_flag(db, "geo_06_star_pine_strained", true)
	var logged: Array = ScriptedWorldEvents.tick_season(db, gd, rng(101), 1216, 2, [], null, [swe_c2_01])
	assert_false(logged.is_empty(), "swe_c2_01 fired in autumn 1216")

	var td_mk_after: Dictionary = db.get_record(WorldEconomy.TABLE, td_mk_id)
	var shocks_after: Array = Array(td_mk_after.get("event_shocks", []))
	assert_eq(shocks_after.size(), shocks_before + 1, "minor-sect van_hac market_shock landed on Tùng Đào regional market")
	var last_shock: Dictionary = shocks_after[shocks_after.size() - 1] as Dictionary
	assert_eq(str(last_shock.get("kind", "")), "talisman")
	assert_near(float(last_shock.get("delta", 0.0)), 0.12, 1e-6)
	var any_price_changed: bool = false
	for bkey in ["classes", "crafted"]:
		var bkt: Dictionary = Dictionary(td_mk_after.get(bkey, {}))
		for cid in bkt:
			var ck: String = "%s:%s" % [bkey, str(cid)]
			if tal_before.has(ck) and not is_equal_approx(float((bkt[cid] as Dictionary).get("p", 1.0)), float(tal_before[ck])):
				any_price_changed = true
	assert_true(any_price_changed or tal_before.is_empty(), "talisman price updated on Tùng Đào market")

	# Two minor sects under the SAME Great Sect (van_hac & thai_chi both under tung_dao) in trade_partnership:
	# diplomacy applies between van_hac and thai_chi, while their shared tung_dao market receives the shock ONCE!
	var shocks_pre_tp: int = Array(db.get_record(WorldEconomy.TABLE, td_mk_id).get("event_shocks", [])).size()
	var att_pre: float = float(Dictionary(db.get_record("sects", van_hac_id).get("attitude", {})).get(thai_chi_id, 0.0))
	var tp_ev := {
		"id": "test_two_minor_shared_market_tp",
		"year": 1217,
		"season": 0,
		"branches": [
			{
				"branch_id": "shared_pact",
				"mutations": {
					"trade_partnership": [
						{
							"a": "van_hac",
							"b": "thai_chi",
							"good_kind": "herb",
							"delta": -0.10,
							"duration_seasons": 5,
							"attitude_delta": 14.0,
							"set_pact": true,
						}
					]
				},
				"chronicle": {"id": "TEST-TP-SHARED", "text_vi": "Minh ước thương mại.", "text_en": "Trade pact."}
			}
		],
	}
	var tp_logged: Array = ScriptedWorldEvents.tick_season(db, gd, rng(102), 1217, 0, [], null, [tp_ev])
	assert_false(tp_logged.is_empty(), "two-minor trade_partnership fired")
	var att_post: float = float(Dictionary(db.get_record("sects", van_hac_id).get("attitude", {})).get(thai_chi_id, 0.0))
	assert_true(att_post > att_pre, "diplomatic attitude updated between original minor participants van_hac and thai_chi")
	var shocks_post_tp: Array = Array(db.get_record(WorldEconomy.TABLE, td_mk_id).get("event_shocks", []))
	assert_eq(
		shocks_post_tp.size(),
		shocks_pre_tp + 1,
		"shared Great Sect market shocked exactly ONCE when both minor partners map to the same market"
	)


# --- PlacesPanel & MarketWindow black market + features + live locale switch ---------------------


func test_places_panel_and_market_window_black_market_compact_features_and_live_locale_switch() -> void:
	var gd := game_data()
	var s := track_session(TestFixtures.cached_session(4242, {"mode": "roll", "gender": "male", "origin": "tan_tu"}))
	var loc := _make_loc(gd, "en")
	GameQuery.register_l10n_provider(loc)

	var p42_id: String = ""
	var p1_id: String = ""
	for p in s.db.all("places"):
		var cid: int = int(p.get("continent_id", -1))
		if cid == 42:
			p42_id = str(p.id)
		elif cid == 1:
			p1_id = str(p.id)
	assert_true(p42_id != "" and p1_id != "", "hub #42 and place #1 exist in cached world")

	# Ensure both places are known and query them through GameQuery.known_places (same pipeline as MapScreen).
	s.knowledge.places[p42_id] = true
	s.knowledge.places[p1_id] = true
	s.state_revision += 1
	var known: Array = GameQuery.known_places(s)
	var rows: Array = []
	for p_v in known:
		var p: Dictionary = p_v as Dictionary
		var pid: String = str(p.id)
		if pid != p42_id and pid != p1_id:
			continue
		var row_d := {
			"id": pid,
			"continent_id": int(p.get("continent_id", -1)),
			"name": str(p.name),
			"region": str(p.region_name),
			"kind": str(p.get("kind", "")),
			"danger": int(p.get("danger", 0)),
			"development": int(p.get("development", 0)),
			"match": float(p.land_match),
			"holder": str(p.holder_name),
			"people": -1,
			"actions": ["market"],
			"here": false,
			"seasons": 1.0,
			"seasons_known": true,
			"fee": -1,
			"can_blink": false,
		}
		if p.get("black_market") is Dictionary and not (p.get("black_market") as Dictionary).is_empty():
			row_d["black_market"] = (p.get("black_market") as Dictionary).duplicate(true)
			row_d["black_market_name"] = str(p.get("black_market_name", ""))
			row_d["black_market_lore"] = str(p.get("black_market_lore", ""))
			row_d["black_market_opening"] = str(p.get("black_market_opening", ""))
		if p.get("features") is Array and not (p.get("features") as Array).is_empty():
			row_d["features"] = (p.get("features") as Array).duplicate(true)
		rows.append(row_d)
	assert_eq(rows.size(), 2, "both hub #42 and feature place #1 built for PlacesPanel")

	# Add a synthetic region-scoped feature with long lore onto hub #42 row to assert Opus P3-8 compact behavior.
	var reg_lore_marker: String = "LONG_REGIONAL_LORE_MUST_BE_OMITTED_ON_PLACE_ROWS"
	for r_v in rows:
		var rd: Dictionary = r_v as Dictionary
		if str(rd.id) == p42_id:
			var f_arr: Array = Array(rd.get("features", [])).duplicate(true)
			f_arr.append({
				"id": "synthetic_region_feat",
				"name": "Thu Phong Lâm",
				"gloss": "Autumn Wind Woods",
				"lore": reg_lore_marker,
				"scope": "region",
				"place_id": null,
			})
			rd["features"] = f_arr

	var panel: PlacesPanel = auto_free(PlacesPanel.new())
	panel.loc = loc
	add_child(panel)
	panel.open_panel("Test Start", [], false, rows, [], null)

	# Hub #42 displays EN Black Market pill ("Black Market", not raw "Hắc Thị") and full BM tooltip,
	# while region-scoped feature is compact (name + gloss only, NO regional lore).
	var row42_card: Control = panel._row_nodes[p42_id].card as Control
	var bm_pill: Control = _find_node(row42_card, "BlackMarketPill") as Control
	assert_true(bm_pill != null, "hub #42 row displays BlackMarketPill")
	var pill_lbl: Label = null
	for ch in bm_pill.get_children():
		if ch is Label:
			pill_lbl = ch as Label
	assert_true(pill_lbl != null and pill_lbl.text == "Black Market", "EN PlacesPanel BlackMarketPill reads 'Black Market' (Opus P3-3)")

	var tip42_en: Dictionary = Dictionary(row42_card.get_meta(TooltipLayer.META, {}))
	var tip42_en_txt: String = "\n".join(PackedStringArray(Array(tip42_en.get("lines", []))))
	assert_true(tip42_en_txt.contains("Night Rain Black Market"), "hub #42 tooltip contains EN black market name")
	assert_true(tip42_en_txt.contains("Thu Phong Lâm (Autumn Wind Woods)"), "region-scoped feature shows compact name + gloss")
	assert_false(tip42_en_txt.contains(reg_lore_marker), "region-scoped feature omits long lore on place row (Opus P3-8)")

	# Place #1 direct place-specific feature (#1 Thanh Lam Mạch) keeps its full lore in tooltip!
	var row1_card: Control = panel._row_nodes[p1_id].card as Control
	var tip1_en: Dictionary = Dictionary(row1_card.get_meta(TooltipLayer.META, {}))
	var tip1_en_txt: String = "\n".join(PackedStringArray(Array(tip1_en.get("lines", []))))
	assert_true(tip1_en_txt.contains("Thanh Lam Mạch"), "place #1 tooltip displays feature #1 Thanh Lam Mạch")
	assert_true(tip1_en_txt.length() > 140, "place-specific feature retains full lore in place tooltip")

	# MarketWindow for hub #42: EN banner does NOT double "Black Market", and live EN <-> VI switch updates both!
	var mv: Dictionary = GameQuery.market_view(s, p42_id)
	var mwin: MarketWindow = auto_free(MarketWindow.new())
	mwin.loc = loc
	add_child(mwin)
	mwin.show_view(mv, "", false)
	var bm_lbl_en: Label = _find_node(mwin, "BlackMarketLabel") as Label
	assert_true(bm_lbl_en != null, "MarketWindow renders BlackMarketLabel for hub #42")
	assert_true(bm_lbl_en.text.contains("Night Rain Black Market"), "EN MarketWindow banner shows Night Rain Black Market")
	assert_eq(bm_lbl_en.text.count("Black Market"), 1, "EN MarketWindow banner never repeats 'Black Market' (Opus P3-3)")

	# Live locale switch EN -> VI without re-opening panels:
	loc.set_locale("vi")
	panel.refresh_locale()
	mwin.refresh_locale()

	var row42_card_vi: Control = panel._row_nodes[p42_id].card as Control
	var bm_pill_vi: Control = _find_node(row42_card_vi, "BlackMarketPill") as Control
	var pill_lbl_vi: Label = null
	for ch in bm_pill_vi.get_children():
		if ch is Label:
			pill_lbl_vi = ch as Label
	assert_true(pill_lbl_vi != null and pill_lbl_vi.text == "Hắc Thị", "VI PlacesPanel BlackMarketPill updates live to 'Hắc Thị'")
	var tip42_vi: Dictionary = Dictionary(row42_card_vi.get_meta(TooltipLayer.META, {}))
	var tip42_vi_txt: String = "\n".join(PackedStringArray(Array(tip42_vi.get("lines", []))))
	assert_true(tip42_vi_txt.contains("Dạ Vũ Hắc Thị"), "VI PlacesPanel tooltip updates live to Dạ Vũ Hắc Thị")
	assert_false(tip42_vi_txt.contains("Night Rain Black Market"), "VI PlacesPanel tooltip drops EN name after live switch")

	var bm_lbl_vi: Label = _find_node(mwin, "BlackMarketLabel") as Label
	assert_true(bm_lbl_vi != null and bm_lbl_vi.text.contains("Dạ Vũ Hắc Thị"), "VI MarketWindow banner updates live to Dạ Vũ Hắc Thị (Opus P3-5)")
	assert_true(bm_lbl_vi.text.contains("Chỉ mở sau khi trời tối"), "VI MarketWindow banner updates live opening condition")
	assert_false(bm_lbl_vi.text.contains("After dusk only"), "VI MarketWindow banner drops EN opening condition")

	# Switch back VI -> EN live:
	loc.set_locale("en")
	mwin.refresh_locale()
	var bm_lbl_en2: Label = _find_node(mwin, "BlackMarketLabel") as Label
	assert_true(bm_lbl_en2 != null and bm_lbl_en2.text.contains("Night Rain Black Market"), "EN MarketWindow banner switches back cleanly")
	GameQuery.register_l10n_provider(null)


# --- Authored names & lore for 108 secrets + legacy S1-1 fallback --------------------------------


func test_authored_secret_names_lore_and_legacy_save_fallback() -> void:
	var gd := game_data()
	var loc_en := _make_loc(gd, "en")
	var loc_vi := _make_loc(gd, "vi")

	# 1. WorldBuilder places hidden_slot R-1 with authored name "Tinh Vẫn Thiết Cảnh" & slot_id metadata.
	var db: WorldDB = TestFixtures.cached_world(4242)
	var led: Dictionary = Discovery.ledger(db)
	assert_true(led.has("R-1"), "ledger contains R-1")
	var r1_pid: String = str(Dictionary(led["R-1"]).get("place_id", ""))
	assert_true(r1_pid != "", "R-1 has generated hidden place")
	var r1_place: Dictionary = db.get_record("places", r1_pid)
	assert_eq(str(r1_place.get("name", "")), "Tinh Vẫn Thiết Cảnh", "WorldBuilder uses authored name for hidden_slot R-1")
	assert_eq(str(r1_place.get("slot", "")), "R-1", "hidden place preserves slot id")
	assert_eq(str(r1_place.get("hidden_slot_id", "")), "R-1", "hidden place stores hidden_slot_id")

	# 2. Discovery resolves localized name & lore for R-1, active tile_secrets S1-2 & S1-4, and retired
	#    pre-C legacy_tile_secrets S1-1 in both EN & VI.
	var r1_en: Dictionary = Discovery.secret_info(gd, "R-1", Dictionary(led["R-1"]), loc_en)
	var r1_vi: Dictionary = Discovery.secret_info(gd, "R-1", Dictionary(led["R-1"]), loc_vi)
	assert_eq(str(r1_en.name), "Tinh Vẫn Thiết Cảnh")
	assert_true(str(r1_en.lore).contains("star-iron"), "R-1 resolves EN overlay lore")
	assert_true(str(r1_vi.lore).contains("tinh thiết"), "R-1 resolves VI overlay lore")

	var s1_2_en: Dictionary = Discovery.secret_info(gd, "S1-2", Dictionary(led.get("S1-2", {})), loc_en)
	var s1_2_vi: Dictionary = Discovery.secret_info(gd, "S1-2", Dictionary(led.get("S1-2", {})), loc_vi)
	assert_eq(str(s1_2_en.get("family", "")), "tile_secret", "Discovery.secret_info resolves active S1-2 as tile_secret")
	assert_eq(str(s1_2_en.name), "Hàn Nguyệt Chi Phố")
	assert_eq(str(s1_2_vi.name), "Hàn Nguyệt Chi Phố")
	assert_true(str(s1_2_en.lore).contains("birch roots"), "active S1-2 resolves EN overlay lore")
	assert_true(str(s1_2_vi.lore).contains("bạch dương"), "active S1-2 resolves VI overlay lore")

	var s1_4_en: Dictionary = Discovery.secret_info(gd, "S1-4", Dictionary(led.get("S1-4", {})), loc_en)
	assert_eq(str(s1_4_en.get("family", "")), "tile_secret", "Discovery.secret_info resolves active S1-4 as tile_secret")
	assert_eq(str(s1_4_en.name), "Tuyết Kính Linh Tuyền")

	var s1_1_en: Dictionary = Discovery.secret_info(gd, "S1-1", {}, loc_en)
	var s1_1_vi: Dictionary = Discovery.secret_info(gd, "S1-1", {}, loc_vi)
	assert_eq(str(s1_1_en.get("family", "")), "tile_secret", "Discovery.secret_info resolves retired legacy S1-1 as tile_secret")
	assert_eq(str(s1_1_en.name), "Băng Lâm Thạch Mạch")
	assert_eq(str(s1_1_vi.name), "Băng Lâm Thạch Mạch")
	assert_true(str(s1_1_en.lore).contains("frost-cracked boulders"), "legacy S1-1 resolves EN overlay lore")
	assert_true(str(s1_1_vi.lore).contains("đá nứt giá"), "legacy S1-1 resolves VI overlay lore")

	# 3. Codex: LEVEL_SEEN stays generic kind/region, LEVEL_KNOWN reveals authored name & lore in EN & VI
	#    for hidden_slot R-1, active tile_secret S1-2, and retired pre-C legacy_tile_secrets S1-1.
	var store := CodexStore.new()
	var codex := Codex.new(gd, store)
	var ch := TestFixtures.character({"kim": 70.0}, 60, 1, 0)
	ch.birth_mode = "thien_dinh"
	codex.record(Codex.BOOK_SECRETS, "R-1", CodexStore.LEVEL_SEEN, ch, false, 1201)
	var seen_entries: Array = codex.visible_entries(Codex.BOOK_SECRETS)
	assert_eq(seen_entries.size(), 1)
	assert_true(str((seen_entries[0] as Dictionary).title) != "Tinh Vẫn Thiết Cảnh", "undiscovered LEVEL_SEEN secret keeps generic title")

	codex.record(Codex.BOOK_SECRETS, "R-1", CodexStore.LEVEL_KNOWN, ch, false, 1202)
	codex.record(Codex.BOOK_SECRETS, "S1-2", CodexStore.LEVEL_KNOWN, ch, false, 1202)
	codex.record(Codex.BOOK_SECRETS, "S1-1", CodexStore.LEVEL_KNOWN, ch, false, 1200)
	var known_entries: Array = codex.visible_entries(Codex.BOOK_SECRETS)
	var by_id := {}
	for raw_e in known_entries:
		by_id[str((raw_e as Dictionary).id)] = raw_e
	assert_eq(str(Dictionary(by_id["R-1"]).title), "Tinh Vẫn Thiết Cảnh", "known R-1 Codex entry uses authored name")
	assert_true(str(Dictionary(by_id["R-1"]).desc).contains("star-iron"), "known R-1 Codex entry uses authored lore")
	assert_true(by_id.has("S1-2"), "active S1-2 resolves cleanly in Codex visible_entries")
	assert_eq(str(Dictionary(by_id["S1-2"]).title), "Hàn Nguyệt Chi Phố", "known active S1-2 Codex entry uses authored name")
	assert_true(str(Dictionary(by_id["S1-2"]).desc).contains("birch roots"), "known active S1-2 Codex entry uses authored lore")
	assert_true(by_id.has("S1-1"), "retired legacy S1-1 resolves cleanly in Codex visible_entries")
	assert_eq(str(Dictionary(by_id["S1-1"]).title), "Băng Lâm Thạch Mạch", "known legacy S1-1 Codex entry uses authored name")
	assert_true(str(Dictionary(by_id["S1-1"]).desc).contains("frost-cracked boulders"), "known legacy S1-1 Codex entry uses authored lore")

	# CodexWindow localization in VI & EN switches R-1, active S1-2, and legacy S1-1 lore cleanly.
	var cw: CodexWindow = auto_free(CodexWindow.new())
	cw.loc = loc_vi
	add_child(cw)
	var loc_r1_vi: Dictionary = cw._localize_knowledge_entry(Codex.BOOK_SECRETS, Dictionary(by_id["R-1"]))
	assert_eq(str(loc_r1_vi.title), "Tinh Vẫn Thiết Cảnh")
	assert_true(str(loc_r1_vi.desc).contains("tinh thiết"), "CodexWindow renders VI overlay lore for known R-1")
	var loc_s12_vi: Dictionary = cw._localize_knowledge_entry(Codex.BOOK_SECRETS, Dictionary(by_id["S1-2"]))
	assert_eq(str(loc_s12_vi.title), "Hàn Nguyệt Chi Phố")
	assert_true(str(loc_s12_vi.desc).contains("bạch dương"), "CodexWindow renders VI overlay lore for active S1-2")
	var loc_s11_vi: Dictionary = cw._localize_knowledge_entry(Codex.BOOK_SECRETS, Dictionary(by_id["S1-1"]))
	assert_eq(str(loc_s11_vi.title), "Băng Lâm Thạch Mạch")
	assert_true(str(loc_s11_vi.desc).contains("đá nứt giá"), "CodexWindow renders VI overlay lore for legacy S1-1")
	cw.loc = loc_en
	var loc_r1_en: Dictionary = cw._localize_knowledge_entry(Codex.BOOK_SECRETS, Dictionary(by_id["R-1"]))
	assert_true(str(loc_r1_en.desc).contains("star-iron"), "CodexWindow renders EN overlay lore for known R-1")
	var loc_s12_en: Dictionary = cw._localize_knowledge_entry(Codex.BOOK_SECRETS, Dictionary(by_id["S1-2"]))
	assert_true(str(loc_s12_en.desc).contains("birch roots"), "CodexWindow renders EN overlay lore for active S1-2")
	var loc_s11_en: Dictionary = cw._localize_knowledge_entry(Codex.BOOK_SECRETS, Dictionary(by_id["S1-1"]))
	assert_true(str(loc_s11_en.desc).contains("frost-cracked boulders"), "CodexWindow renders EN overlay lore for legacy S1-1")

	# 4. Confirm world_history.json ships retired S1-1 in legacy_tile_secrets (not active tile_secrets).
	var wh: Dictionary = gd.file("world_history")
	var legacy_map: Dictionary = Dictionary(wh.get("legacy_tile_secrets", {}))
	assert_true(legacy_map.has("S1-1"), "world_history.json ships retired HEAD slot S1-1 in legacy_tile_secrets")
	assert_eq(str(Dictionary(legacy_map["S1-1"]).get("kind", "")), "pocket vein")


# --- Prodigy can_cot scorer & capped candidate exclusion -----------------------------------------


func test_prodigy_scorer_uses_can_cot_and_excludes_realm_stage_capped_candidates() -> void:
	var gd := game_data()
	var seed_s := "prodigy_can_cot_seed"
	var fire_y: int = _EvergreenWorldCycles.next_cycle_year(seed_s, _EvergreenWorldCycles.CYCLE_PRODIGY_WAVE, 1295, gd)

	# Part A: 3 young candidates identical except can_cot -> top 2 by can_cot win (not ngoc_cot!).
	var db_a := WorldDB.new()
	db_a.put("world", {"id": "w_meta", "seed": seed_s})
	var pl_a: String = db_a.add("places", {"name": "Thanh Phong Thành", "kind": "city", "hidden": false})
	var p_lo: String = db_a.add("people", {
		"name": "Ứng Viên Thấp", "alive": true, "is_beast": false, "is_player": false,
		"age": 22.0, "realm_index": 0, "stage": 1, "location_id": pl_a,
		"thien_phu": {"khi_van": 50, "can_cot": 20, "ngoc_cot": 99},
	})
	var p_mid: String = db_a.add("people", {
		"name": "Ứng Viên Trung", "alive": true, "is_beast": false, "is_player": false,
		"age": 22.0, "realm_index": 0, "stage": 1, "location_id": pl_a,
		"thien_phu": {"khi_van": 50, "can_cot": 75, "ngoc_cot": 10},
	})
	var p_hi: String = db_a.add("people", {
		"name": "Ứng Viên Cao", "alive": true, "is_beast": false, "is_player": false,
		"age": 22.0, "realm_index": 0, "stage": 1, "location_id": pl_a,
		"thien_phu": {"khi_van": 50, "can_cot": 95, "ngoc_cot": 5},
	})
	var logged_a: Array = _EvergreenWorldCycles.tick_season(db_a, gd, fire_y, 0, seed_s)
	assert_eq(logged_a.size(), 1, "prodigy wave fired")
	assert_true(bool(db_a.get_record("people", p_hi).get("evergreen_prodigy", false)), "highest can_cot candidate promoted")
	assert_true(bool(db_a.get_record("people", p_mid).get("evergreen_prodigy", false)), "second can_cot candidate promoted")
	assert_false(bool(db_a.get_record("people", p_lo).get("evergreen_prodigy", false)), "low can_cot (high ngoc_cot) candidate NOT promoted")

	# Part B: Capped candidate (realm 2, max stage = stage_count(2) - 1) yields slot to eligible lower scorer!
	var db_b := WorldDB.new()
	db_b.put("world", {"id": "w_meta", "seed": seed_s})
	var pl_b: String = db_b.add("places", {"name": "Vân Sơn Thành", "kind": "city", "hidden": false})
	var max_st_r2: int = maxi(0, gd.stage_count(2) - 1)
	var p_capped: String = db_b.add("people", {
		"name": "Đỉnh Phong Giả", "alive": true, "is_beast": false, "is_player": false,
		"age": 28.0, "realm_index": 2, "stage": max_st_r2, "location_id": pl_b,
		"reputation": 10.0,
		"thien_phu": {"khi_van": 100, "can_cot": 100},
	})
	var p_elig1: String = db_b.add("people", {
		"name": "Hậu Bối Giáp", "alive": true, "is_beast": false, "is_player": false,
		"age": 21.0, "realm_index": 0, "stage": 0, "location_id": pl_b,
		"thien_phu": {"khi_van": 45, "can_cot": 45},
	})
	var p_elig2: String = db_b.add("people", {
		"name": "Hậu Bối Ất", "alive": true, "is_beast": false, "is_player": false,
		"age": 23.0, "realm_index": 0, "stage": 0, "location_id": pl_b,
		"thien_phu": {"khi_van": 40, "can_cot": 40},
	})
	var logged_b: Array = _EvergreenWorldCycles.tick_season(db_b, gd, fire_y, 0, seed_s)
	assert_eq(logged_b.size(), 1, "prodigy wave fired for eligible candidates")
	var cap_after: Dictionary = db_b.get_record("people", p_capped)
	assert_false(bool(cap_after.get("evergreen_prodigy", false)), "capped realm-2 max-stage candidate gets NO promotion marker")
	assert_near(float(cap_after.get("reputation", 0.0)), 10.0, 1e-6, "capped candidate reputation untouched")
	assert_true(bool(db_b.get_record("people", p_elig1).get("evergreen_prodigy", false)), "eligible lower scorer #1 receives yielded slot")
	assert_true(bool(db_b.get_record("people", p_elig2).get("evergreen_prodigy", false)), "eligible lower scorer #2 receives yielded slot")


# --- Winter auctions & evergreen chronicles ------------------------------------------------------


func test_winter_auction_persists_across_midyear_save_active_cohost_validation_and_chronicles() -> void:
	var gd := game_data()
	var loc_en := _make_loc(gd, "en")
	var loc_vi := _make_loc(gd, "vi")

	# 1. Winter auction at venue #48 (Tống Khách Thị, year_offset=2, season="winter"):
	#    Must defer in Spring, survive JSON save/reload midyear, stay silent in Summer/Autumn, and fire in Winter!
	var seed_w := "winter_venue48_seed"
	var gg_y: int = _first_cycle_year_with_mod(seed_w, _EvergreenWorldCycles.CYCLE_GRAND_GATHERING, 4, 2, gd)
	var db := WorldDB.new()
	db.put("world", {"id": "w_meta", "seed": seed_w})
	db.put("world", {"id": SectPolitics.WARS, "wars": [], "next": 1})
	var r9: String = db.add("regions", {"name": "Băng Hàn", "continent_id": 9, "holder": ""})
	var p48: String = db.add("places", {
		"name": "Tống Khách Thị", "continent_id": 48, "region_id": r9, "kind": "market", "hidden": false,
	})
	var s_bt: String = db.add("sects", {
		"name": "Băng Tâm Các", "key": "bang_tam", "kind": "great", "status": "active",
		"hq_place_id": p48, "region_id": r9,
	})
	# Make BOTH venue co-host (trac_anh) AND signature fallback (thien_bao) FALLEN -> solo auction!
	db.add("sects", {
		"name": "Trác Ảnh Tông", "key": "trac_anh", "kind": "minor", "status": "fallen",
		"hq_place_id": p48, "region_id": r9,
	})
	db.add("sects", {
		"name": "Thiên Bảo Trai", "key": "thien_bao", "kind": "minor", "status": "fallen",
		"hq_place_id": p48, "region_id": r9,
	})
	db.get_record("regions", r9)["holder"] = s_bt
	var relic_id: String = db.add("items", {
		"name": "Hàn Sương Cổ Kiếm", "named_id": "han_suong_co_kiem", "legendary": true,
		"owner_id": p48, "lost": true, "tier": 4,
	})
	db.mark_lost(db.get_record("items", relic_id), true)

	# Spring (season 0): defers Winter venue #48 into world:w_evergreen_cycles.pending_auction!
	var sp_ids: Array = _EvergreenWorldCycles.tick_season(db, gd, gg_y, 0, seed_w)
	var sp_auc: Array = sp_ids.filter(func(eid): return str(db.get_record("events", str(eid)).get("type", "")) == "evergreen_grand_auction")
	assert_true(sp_auc.is_empty(), "Winter venue #48 does NOT fire in Spring")
	var st_mid: Dictionary = _EvergreenWorldCycles.state(db)
	var pa_mid: Dictionary = Dictionary(Dictionary(st_mid.cycles.get(_EvergreenWorldCycles.CYCLE_GRAND_GATHERING, {})).get("pending_auction", {}))
	assert_eq(int(pa_mid.get("season", -1)), 3, "pending_auction persisted for Winter (season 3)")
	assert_eq(int(pa_mid.get("place_continent_id", -1)), 48, "pending_auction persisted venue #48")

	# Simulate midyear JSON save/reload!
	var reloaded: WorldDB = WorldDB.from_dict(JSON.parse_string(JSON.stringify(db.to_dict())))
	assert_true(_EvergreenWorldCycles.tick_season(reloaded, gd, gg_y, 1, seed_w).is_empty(), "Summer does not fire Winter auction")
	assert_true(_EvergreenWorldCycles.tick_season(reloaded, gd, gg_y, 2, seed_w).is_empty(), "Autumn does not fire Winter auction")

	var win_ids: Array = _EvergreenWorldCycles.tick_season(reloaded, gd, gg_y, 3, seed_w)
	assert_eq(win_ids.size(), 1, "Winter fires persisted venue #48 auction after midyear save/reload")
	assert_true(_EvergreenWorldCycles.tick_season(reloaded, gd, gg_y, 3, seed_w).is_empty(), "re-ticking Winter is idempotent")

	var auc_ev: Dictionary = reloaded.get_record("events", str(win_ids[0]))
	assert_false(auc_ev.has("text_key"), "Opus P3-10: no redundant top-level text_key copy outside data")
	var auc_data: Dictionary = Dictionary(auc_ev.get("data", {}))
	assert_eq(str(auc_data.get("text_key", "")), "history.evergreen_grand_auction_solo", "fallen co-host + fallen thien_bao emit solo template")
	var auc_en: String = loc_en.render_chronicle(auc_ev)
	var auc_vi: String = loc_vi.render_chronicle(auc_ev)
	assert_true(auc_en.contains("Cold Frost Sword & Pelt Grand Auction"), "EN auction uses English venue name")
	assert_eq(auc_en.count("Đấu Giá Hội"), 1, "EN auction has zero 'Đấu Giá Hội' doubling (Opus P3-4)")
	assert_false(auc_en.contains("Trác Ảnh"), "fallen co-host never named in EN auction")
	assert_false(auc_en.contains("Thiên Bảo"), "fallen thien_bao never named in EN auction")
	assert_false(auc_en.contains("alongside"), "solo EN auction has no 'alongside'")
	assert_true(auc_en.contains("Hàn Sương Cổ Kiếm"), "EN auction renders relic rumour suffix")
	assert_true(auc_vi.contains("Hàn Sương Băng Kiếm Đấu Giá Hội"), "VI auction uses VI venue name")
	assert_false(auc_vi.contains("Cold Frost"), "VI auction has zero English venue leakage")
	assert_true(auc_vi.contains("Hàn Sương Cổ Kiếm"), "VI auction renders relic rumour suffix")
	assert_false(auc_en.contains("{") or auc_vi.contains("{"), "zero unresolved tokens in auction chronicles")

	# 2. Demonic Incursion vs Beast Tide render distinct templates in EN & VI, plus previous_region callback.
	var bt_ev := {
		"data": {
			"text_key": "history.evergreen_beast_tide",
			"text_params": {"year": 1360, "region": "Bắc Lãnh", "place": "Lam Yên Thị", "ruling_sect": "Thiên Xu Tông"},
			"text_suffixes": [{"key": "history.evergreen_previous_region", "params": {"previous_region": "Nam Viêm"}}],
		}
	}
	var di_ev := {
		"data": {
			"text_key": "history.evergreen_demonic_incursion",
			"text_params": {"year": 1410, "region": "Nam Viêm", "place": "Tùng Hạ Thị", "ruling_sect": "Thính Vũ Lâu"},
			"text_suffixes": [{"key": "history.evergreen_previous_region", "params": {"previous_region": "Bắc Lãnh"}}],
		}
	}
	var bt_en: String = loc_en.render_chronicle(bt_ev)
	var di_en: String = loc_en.render_chronicle(di_ev)
	var bt_vi: String = loc_vi.render_chronicle(bt_ev)
	var di_vi: String = loc_vi.render_chronicle(di_ev)
	assert_true(bt_en.contains("Beast Tide") and not bt_en.contains("Demonic Incursion"), "EN beast_tide distinct")
	assert_true(di_en.contains("Demonic Incursion") and not di_en.contains("Beast Tide"), "EN demonic_incursion distinct")
	assert_true(bt_vi.contains("Thú Triều") and not bt_vi.contains("Ma Kiếp"), "VI beast_tide distinct")
	assert_true(di_vi.contains("Ma Kiếp") and not di_vi.contains("Thú Triều"), "VI demonic_incursion distinct")
	assert_true(di_en.contains("Bắc Lãnh") and di_vi.contains("Bắc Lãnh"), "previous_region callback renders in EN & VI")

	# 3. Prodigy Wave uses "Thiên Nguyên" (zero "Cửu Châu") and renders previous_prodigy callback in EN & VI;
	#    Secret Realm renders previous_winner + relic callbacks cleanly.
	var pw_ev := {
		"data": {
			"text_key": "history.evergreen_prodigy_wave",
			"text_params": {"year": 1380, "prodigy_names": "Lâm Phong, Tô Thanh"},
			"text_suffixes": [{"key": "history.evergreen_previous_prodigy", "params": {"previous_prodigy": "Hàn Lập"}}],
		}
	}
	var pw_en: String = loc_en.render_chronicle(pw_ev)
	var pw_vi: String = loc_vi.render_chronicle(pw_ev)
	assert_true(pw_en.contains("Thiên Nguyên") and not pw_en.contains("Cửu Châu"), "EN prodigy wave uses Thiên Nguyên (zero Cửu Châu)")
	assert_true(pw_vi.contains("Thiên Nguyên") and not pw_vi.contains("Cửu Châu"), "VI prodigy wave uses Thiên Nguyên (zero Cửu Châu)")
	assert_true(pw_en.contains("Hàn Lập") and pw_vi.contains("Hàn Lập"), "previous_prodigy callback renders in EN & VI")

	var sr_ev := {
		"data": {
			"text_key": "history.evergreen_secret_realm",
			"text_params": {"year": 1420, "site": "Thiết Mã Cảnh", "region": "Bắc Lãnh", "ruling_sect": "Thiên Xu Tông", "winner": "Lâm Phong"},
			"text_suffixes": [
				{"key": "history.evergreen_relic_rumour", "params": {"relic": "Phá Quân Thương"}},
				{"key": "history.evergreen_previous_winner", "params": {"previous_winner": "Tô Thanh"}},
			],
		}
	}
	var sr_en: String = loc_en.render_chronicle(sr_ev)
	var sr_vi: String = loc_vi.render_chronicle(sr_ev)
	assert_true(sr_en.contains("Phá Quân Thương") and sr_en.contains("Tô Thanh"), "EN secret realm renders relic + previous_winner suffixes")
	assert_true(sr_vi.contains("Phá Quân Thương") and sr_vi.contains("Tô Thanh"), "VI secret realm renders relic + previous_winner suffixes")
