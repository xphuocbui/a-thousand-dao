extends DaoTestSuite
## FP-11 & FP-27: Living-world NewsWindow visibility (`newsworthy`), GameQuery.sect().diplomacy DTO,
## SectWindow "Diplomacy & Wars" parchment inset, and W10 `text_key` / `text_params` chronicle migration.

const _GpSim := preload("res://src/gameplay/world/great_projects_sim.gd")

static var _cached_gd: GameData = null


static func _small_gd() -> GameData:
	if _cached_gd != null:
		return _cached_gd
	var base: GameData = GameData.load_from("res://assets/data")
	var files_copy: Dictionary = base.registry.files().duplicate()
	var wg: Dictionary = base.file("world_generation").duplicate(true)
	var cast: int = 0
	for n in Dictionary(base.file("world_history").get("living_cast_by_realm", {})).values():
		cast += int(n)
	wg["people"]["world_cultivators"] = cast + 20
	wg["people"]["world_cultivators_min"] = 0
	files_copy["world_generation"] = wg
	var rk: Dictionary = base.file("combat_rankings").duplicate(true)
	rk["enabled"] = false
	files_copy["combat_rankings"] = rk
	var gd := GameData.new()
	gd.setup(DataRegistry.from_files(files_copy))
	_cached_gd = gd
	return _cached_gd


func _session(seed_val: int = 7211) -> GameSession:
	return TestFixtures.cached_session(
		seed_val,
		{"mode": "roll", "name": "Lý Thanh Thử", "gender": "male", "origin": "tan_tu"},
		_small_gd()
	)


static func _texts(n: Node) -> String:
	var out: PackedStringArray = []
	for l in n.find_children("*", "Label", true, false):
		out.append((l as Label).text)
	for r in n.find_children("*", "RichTextLabel", true, false):
		out.append((r as RichTextLabel).get_parsed_text())
	for b in n.find_children("*", "Button", true, false):
		out.append((b as Button).text)
	for lb in n.find_children("*", "LinkButton", true, false):
		out.append((lb as LinkButton).text)
	return "\n".join(out)


func test_great_project_completion_surfaces_in_event_news_and_localizes() -> void:
	var s: GameSession = _session(7211)
	var gd: GameData = s.gd
	var db: WorldDB = s.db
	var pl_id: String = db.add("places", {"name": "Tử Điện Thành", "continent_id": 39, "holder": ""})
	var n_k: int = GreatProjects.stage_count(gd, "tu_linh_dai_tran")
	var gp_rec := {
		"id": pl_id,
		"place_id": pl_id,
		"province_id": "",
		"continent_id": 39,
		"kind": "tu_linh_dai_tran",
		"stage": n_k - 1,
		"refinement": 0,
		"standing_state": GreatProjects.STANDING_INTACT,
		"work_mode": GreatProjects.MODE_STAGE,
		"patron_ids": {},
	}
	_GpSim._complete_work(gd, db, gp_rec, s.year, s.season)

	var evs: Array = db.find("events", func(e): return str(e.get("type", "")) == "great_project_completed")
	assert_false(evs.is_empty(), "great_project_completed event was logged")
	var ev: Dictionary = evs[evs.size() - 1]
	var data: Dictionary = Dictionary(ev.get("data", {}))
	assert_true(bool(data.get("newsworthy", false)), "Great Project completion sets newsworthy=true")
	assert_eq(str(data.get("text_key", "")), "history.great_project_completed")
	assert_eq(str(Dictionary(data.get("text_params", {})).get("project_name_key", "")), "gp.kind.tu_linh_dai_tran.name")

	var news_res: Dictionary = GameQuery.event_news(s, 250, 0, "world")
	var news_ids: Array = Array(news_res.get("news", [])).map(func(x): return str((x as Dictionary).get("id", "")))
	assert_true(news_ids.has(str(ev.get("id", ""))), "GameQuery.event_news surfaces non-patron Great Project completion")

	var loc := Loc.new(
		gd.file("l10n_config"), TranslationDomain.new(), Loc.DEFAULT_CATALOG_DIR, Loc.DEFAULT_OVERLAY_ROOT, gd
	)
	loc.set_locale("en")
	var en_txt: String = loc.render_chronicle(ev)
	assert_true(
		en_txt.contains("Violet-Lightning Gathering Array"),
		"EN chronicle renders custom starting Wonder name for Tử Điện Thành: %s" % en_txt
	)
	loc.set_locale("vi")
	var vi_txt: String = loc.render_chronicle(ev)
	assert_true(
		vi_txt.contains("Tử Điện Tụ Linh Trận"),
		"VI chronicle renders custom starting Wonder name for Tử Điện Thành: %s" % vi_txt
	)

	# Generic non-Wonder place without a starting override still renders the localized generic kind name.
	var gen_pl_id: String = db.add("places", {"name": "Thanh Khê Trấn", "continent_id": 9999, "holder": ""})
	var gen_gp_rec := {
		"id": gen_pl_id,
		"place_id": gen_pl_id,
		"province_id": "",
		"continent_id": 9999,
		"kind": "tu_linh_dai_tran",
		"stage": n_k - 1,
		"refinement": 0,
		"standing_state": GreatProjects.STANDING_INTACT,
		"work_mode": GreatProjects.MODE_STAGE,
		"patron_ids": {},
	}
	_GpSim._complete_work(gd, db, gen_gp_rec, s.year, s.season)
	var gen_evs: Array = db.find("events", func(e): return str(e.get("type", "")) == "great_project_completed")
	var gen_ev: Dictionary = gen_evs[gen_evs.size() - 1]
	assert_true(str(gen_ev.get("id", "")) != str(ev.get("id", "")), "generic completion logged a distinct event")
	loc.set_locale("en")
	var gen_en_txt: String = loc.render_chronicle(gen_ev)
	assert_true(
		gen_en_txt.contains("Great Gathering Array"),
		"EN chronicle renders generic localized project kind name: %s" % gen_en_txt
	)
	loc.set_locale("vi")
	var gen_vi_txt: String = loc.render_chronicle(gen_ev)
	assert_true(
		gen_vi_txt.contains("Tụ Linh Đại Trận"),
		"VI chronicle renders generic localized project kind name: %s" % gen_vi_txt
	)


func test_sect_wars_truces_and_map_changes_surface_in_event_news() -> void:
	var s: GameSession = _session(7212)
	var gd: GameData = s.gd
	var db: WorldDB = s.db

	var sa_id: String = db.add(
		"sects",
		{
			"name": "Thanh Vân Tông",
			"kind": "great",
			"status": "active",
			"alignment": "righteous",
			"treasury": 5000.0,
			"s0": 100.0,
			"dials": {"war_readiness": 5, "expansion": 3},
			"relation": {},
			"attitude": {},
			"truce": {},
			"wars": [],
			"levels": {"military": 2},
			"members": [],
		}
	)
	var sb_id: String = db.add(
		"sects",
		{
			"name": "Huyết Ma Môn",
			"kind": "great",
			"status": "active",
			"alignment": "demonic",
			"treasury": 5000.0,
			"s0": 80.0,
			"dials": {"war_readiness": 5, "expansion": 3},
			"relation": {},
			"attitude": {},
			"truce": {},
			"wars": [],
			"levels": {"military": 2},
			"members": [],
		}
	)
	var sa: Dictionary = db.get_record("sects", sa_id)
	var sb: Dictionary = db.get_record("sects", sb_id)
	if not db.has_record("world", SectPolitics.WARS):
		db.put("world", {"id": SectPolitics.WARS, "wars": [], "next": 1})
	var wrec: Dictionary = db.get_record("world", SectPolitics.WARS)
	var goal := {"kind": "border_clash", "id": sb_id, "name": "Huyết Ma Môn", "threshold": 20}
	var war: Dictionary = SectPolitics._open_war(wrec, sa, sb, goal, s.year, s.season)
	war["ws"] = 0
	war["w_a"] = 999.0
	war["w_d"] = 999.0

	# Declare-style and resolve-style sect events: resolve into a truce via _resolve_wars
	var money := MoneyLedger.new(db)
	var strength := {sa_id: 100.0, sb_id: 100.0}
	var truce_eids: Array = SectPolitics._resolve_wars(gd, db, money, strength, s.year, s.season, "news_seed", {})
	assert_false(truce_eids.is_empty(), "Settled war logs a sect_truce event")
	var truce_ev: Dictionary = db.get_record("events", str(truce_eids[0]))
	var truce_data: Dictionary = Dictionary(truce_ev.get("data", {}))
	assert_true(bool(truce_data.get("newsworthy", false)), "sect_truce is marked newsworthy")
	assert_eq(str(truce_data.get("text_key", "")), "history.sect_truce")

	var sect_news: Dictionary = GameQuery.event_news(s, 250, 0, "sects")
	var sect_news_ids: Array = Array(sect_news.get("news", [])).map(func(x): return str((x as Dictionary).get("id", "")))
	assert_true(sect_news_ids.has(str(truce_eids[0])), "sect_truce surfaces under NewsWindow 'sects' tab")

	# Territory conquest transfer (MapChange) surfaces under 'world' and resolves conquest slug cleanly
	var p_id: String = db.add("places", {"name": "Bắc Lĩnh Quan", "holder": sb_id, "territory": sb_id})
	assert_true(MapChange.transfer(db, p_id, sa_id, s.year, s.season, MapChange.CAUSE_CONQUEST, gd))
	var tc_evs: Array = db.find("events", func(e): return str(e.get("type", "")) == "territory_change")
	assert_false(tc_evs.is_empty(), "territory_change event logged")
	var tc_ev: Dictionary = tc_evs[tc_evs.size() - 1]
	var tc_data: Dictionary = Dictionary(tc_ev.get("data", {}))
	assert_true(bool(tc_data.get("newsworthy", false)), "territory_change is marked newsworthy")
	assert_eq(str(tc_data.get("text_key", "")), "history.territory_change_conquest")
	assert_false(Dictionary(tc_data.get("text_params", {})).has("cause"), "conquest uses dedicated key, no raw slug")

	var world_news: Dictionary = GameQuery.event_news(s, 250, 0, "world")
	var world_news_ids: Array = Array(world_news.get("news", [])).map(func(x): return str((x as Dictionary).get("id", "")))
	assert_true(world_news_ids.has(str(tc_ev.get("id", ""))), "territory_change surfaces in GameQuery.event_news")


func test_game_query_sect_diplomacy_and_sect_window_inset() -> void:
	var s: GameSession = _session(7213)
	var db: WorldDB = s.db

	var s_main: String = db.add(
		"sects",
		{
			"name": "Thái Thanh Kiếm Tông",
			"kind": "great",
			"status": "active",
			"alignment_name": "Chính đạo",
			"specialty": "sword",
			"founded_year": 400,
			"hq_place_id": "",
			"region_id": "",
			"leader_id": "",
			"lord_id": "",
			"members": [],
			"treasury": 2000,
			"levels": {},
			"relation": {},
			"attitude": {},
			"truce": {},
			"wars": [],
		}
	)
	var s_foe: String = db.add("sects", {"name": "U Minh Giáo", "kind": "great", "status": "active", "wars": [], "relation": {}, "truce": {}})
	var s_ally: String = db.add("sects", {"name": "Ngọc Hư Cung", "kind": "great", "status": "active", "wars": [], "relation": {}, "truce": {}})
	var s_truce: String = db.add("sects", {"name": "Thiết Kiếm Môn", "kind": "great", "status": "active", "wars": [], "relation": {}, "truce": {}})
	var s_rival: String = db.add("sects", {"name": "Vạn Độc Cốc", "kind": "great", "status": "active", "wars": [], "relation": {}, "truce": {}})

	var r_main: Dictionary = db.get_record("sects", s_main)
	var r_foe: Dictionary = db.get_record("sects", s_foe)
	r_main["relation"][s_ally] = "pact"
	r_main["attitude"][s_ally] = 42.0
	r_main["relation"][s_truce] = "truce"
	r_main["truce"][s_truce] = 6
	r_main["relation"][s_rival] = "feud"
	r_main["attitude"][s_rival] = -38.0
	if not db.has_record("world", SectPolitics.WARS):
		db.put("world", {"id": SectPolitics.WARS, "wars": [], "next": 1})
	var wrec: Dictionary = db.get_record("world", SectPolitics.WARS)
	var war: Dictionary = SectPolitics._open_war(
		wrec, r_main, r_foe, {"kind": "region", "id": "r1", "name": "Hắc Phong Lĩnh", "threshold": 40}, 1255, 1
	)
	war["ws"] = 14
	war["seasons"] = 5

	var before_rng: int = s.rng.state
	var view: Dictionary = GameQuery.sect(s, s_main)
	assert_eq(s.rng.state, before_rng, "GameQuery.sect() is pure-peek (0 RNG draws)")
	assert_true(bool(view.get("at_war", false)), "view.at_war is true during active war")
	var dip: Dictionary = Dictionary(view.get("diplomacy", {}))
	assert_eq(Array(dip.get("wars", [])).size(), 1, "1 active war exposed")
	var w0: Dictionary = Array(dip.get("wars", []))[0]
	assert_eq(str(w0.get("opponent_id", "")), s_foe)
	assert_eq(str(w0.get("opponent_name", "")), "U Minh Giáo")
	assert_eq(str(w0.get("role", "")), "attacker")
	assert_eq(int(w0.get("warscore", 0)), 14)
	assert_eq(int(w0.get("threshold", 0)), 40)
	assert_eq(int(w0.get("began_year", 0)), 1255)
	assert_eq(Array(dip.get("allies", [])).size(), 1, "1 pact ally exposed")
	assert_eq(Array(dip.get("truces", [])).size(), 1, "1 truce exposed")
	assert_eq(int(Array(dip.get("truces", []))[0].get("seasons_left", 0)), 6)
	assert_eq(Array(dip.get("rivals", [])).size(), 1, "1 feud rival exposed")

	# Render in SectWindow and verify active war + diplomacy rows appear
	var win: SectWindow = auto_free(SectWindow.new())
	add_child(win)
	win.show_view(view, "", false)
	assert_true(win.section_keys().has("diplomacy"), "SectWindow renders Diplomacy & Wars inset")
	assert_true(win.find_child("AtWarBadge", true, false) != null, "AtWarBadge shown when at war")
	var txt: String = _texts(win.body)
	assert_true(txt.contains("U Minh Giáo"), "Enemy sect name rendered in Diplomacy inset")
	assert_true(txt.contains("Ngọc Hư Cung"), "Ally sect name rendered in Diplomacy inset")
	assert_true(txt.contains("Thiết Kiếm Môn"), "Truce sect name rendered in Diplomacy inset")
	assert_true(txt.contains("Vạn Độc Cốc"), "Rival sect name rendered in Diplomacy inset")

	# Clean empty state when a sect is at peace
	var peace_view: Dictionary = view.duplicate(true)
	peace_view["at_war"] = false
	peace_view["diplomacy"] = {"wars": [], "allies": [], "truces": [], "rivals": []}
	peace_view["sect"]["diplomacy"] = {"wars": [], "allies": [], "truces": [], "rivals": []}
	win.show_view(peace_view, "", false)
	assert_true(win.find_child("DiplomacyAtPeace", true, false) != null, "Clean empty peace state renders")


func test_dao_way_permanent_note_key_honors_adr0016() -> void:
	assert_eq(DaoWay.permanent_node_note_key(), "ui.dao_do.way_nodes_permanent_note")


func test_wild_beast_replenishment_uses_real_wild_place_kinds_never_settled() -> void:
	const _Demographics = preload("res://src/gameplay/world/world_ticker_demographics.gd")
	var settled_kinds := ["city", "market", "sect_hall", "village", "town", "minor_seat", "great_seat"]
	for sk in settled_kinds:
		assert_false(_Demographics.WILD_PLACE_KINDS.has(sk), "WILD_PLACE_KINDS excludes settled kind '%s'" % sk)
	for wk in ["beast_lair", "forest", "volcano", "ruin"]:
		assert_true(_Demographics.WILD_PLACE_KINDS.has(wk), "WILD_PLACE_KINDS includes '%s'" % wk)
		assert_true(_Demographics.WILD_PLACE_PREFERRED.has(wk), "WILD_PLACE_PREFERRED includes '%s'" % wk)

	var s: GameSession = _session(7211)
	var gd: GameData = s.gd
	var db := WorldDB.new()
	var builds := BuildGenerator.new(gd, s.tree, db)
	var demo = _Demographics.new(gd, db, builds)

	for i in 12:
		db.add("places", {"name": "City %d" % i, "kind": "city"})
		db.add("places", {"name": "Market %d" % i, "kind": "market"})
		db.add("places", {"name": "Hall %d" % i, "kind": "sect_hall"})
	var wild_ids := {}
	for wk in ["beast_lair", "forest", "volcano", "ruin"]:
		var pid: String = db.add("places", {"name": "Wild %s" % wk, "kind": wk})
		wild_ids[pid] = wk

	var spawned: Array = demo.replenish_wild_beasts(true, 12)
	assert_true(spawned.size() > 0, "replenish_wild_beasts spawns wild beasts when below target")
	for raw_b in spawned:
		var b: Dictionary = raw_b as Dictionary
		var loc_id: String = str(b.get("location_id", ""))
		assert_true(wild_ids.has(loc_id), "wild beast spawned in wild place (got %s)" % loc_id)
