extends DaoTestSuite
## ADR-0006 & ADR-0012 compliance tests for GameQuery and CharacterWindow:
## 1) GameQuery has zero reverse coupling to TerminalViews / TerminalIO / TerminalApp / src/ui.
## 2) GameQuery.pending_event() handles combat choices (live, dead, missing enemy; fight engine on/off)
##    and stat evade checks without crashing (GL-B01) and without mutating WorldDB or session RNG.
## 3) Decoupled GameQuery helpers (people_met_at, place_lines, sheet_lines, dao_do.next_points)
##    match expected output without calling TerminalViews.
## 4) GameQuery.traits_view / traits_data / talent_tier_map and CharacterWindow.trait_tier work
##    with zero direct FileAccess reads of res://assets/data/traits.json (ADR-0012).


func _mini_session(fight_engine_on: bool = true) -> Dictionary:
	var base_gd := game_data()
	var gd: GameData = base_gd
	if not fight_engine_on:
		var files_copy: Dictionary = base_gd.registry.files().duplicate()
		var cm: Dictionary = base_gd.file("combat_rules").duplicate(true)
		var fe: Dictionary = Dictionary(cm.get("fight_engine", {})).duplicate(true)
		fe["enabled"] = false
		cm["fight_engine"] = fe
		files_copy["combat_rules"] = cm
		gd = GameData.new()
		gd.setup(DataRegistry.from_files(files_copy))
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	s.ratings_background = false
	s.db = WorldDB.new()
	var loc_id: String = s.db.add("places", {
		"name": "Thanh Vân Cốc",
		"kind": "settlement",
		"type": "town",
		"region_id": "",
		"tile": [12, 18],
		"density": 1.25,
		"danger": 1,
		"temp_c": 21.5,
		"rain_mm": 1200,
		"qi": {
			"part_biome": "temperate_forest",
			"land_density": 1.25,
			"shares": {"moc": 35.0, "hoa": 15.0, "tho": 20.0, "kim": 15.0, "thuy": 15.0},
			"variants": {},
		},
	})
	var p := Character.new()
	p.id = "p_hero"
	p.name = "Lâm Thử"
	p.gender = "male"
	p.origin = "tan_tu"
	p.location_id = loc_id
	p.home_id = loc_id
	p.realm_index = 0
	p.stage = 0
	p.level = 1
	p.level_peak = 1
	p.linh_can = LinhCan.new()
	p.linh_can.elements = {"hoa": 60.0, "moc": 45.0}
	for def in gd.thien_phu_defs():
		p.thien_phu[str(def.id)] = 55
	var start_id: int = s.tree.start_of_character(p)
	if start_id >= 0:
		p.tree_nodes = [start_id]
	s.player = p
	s.db.put("people", p.to_dict())

	var foe := Character.new()
	foe.id = "p_foe"
	foe.name = "Hắc Y Nhân"
	foe.gender = "male"
	foe.origin = "tan_tu"
	foe.location_id = loc_id
	foe.home_id = loc_id
	foe.realm_index = 0
	foe.stage = 0
	foe.level = 1
	foe.linh_can = LinhCan.new()
	foe.linh_can.elements = {"kim": 55.0}
	for def in gd.thien_phu_defs():
		foe.thien_phu[str(def.id)] = 50
	var foe_rec: Dictionary = foe.to_dict()
	foe_rec["is_player"] = false
	foe_rec["met_player"] = true
	foe_rec["archetype"] = "tan_tu"
	foe_rec["attitude"] = -15
	s.db.put("people", foe_rec)

	var dead_rec: Dictionary = foe_rec.duplicate(true)
	dead_rec["id"] = "p_dead"
	dead_rec["name"] = "Cố Nhân"
	dead_rec["alive"] = false
	s.db.put("people", dead_rec)

	s._wire()
	return {"session": s, "loc_id": loc_id, "foe_id": foe.id, "dead_id": "p_dead"}


func test_game_query_has_zero_terminal_or_ui_references() -> void:
	var src: String = FileAccess.get_file_as_string("res://src/gameplay/session/game_query.gd")
	var banned := ["TerminalViews", "TerminalIO", "TerminalApp", "terminal_main", "res://src/debug_terminal", "res://src/ui"]
	var hits: Array = []
	var lines: PackedStringArray = src.split("\n")
	for i in lines.size():
		var code: String = lines[i].split("#")[0] if not lines[i].strip_edges().begins_with("##") else ""
		for tok in banned:
			if code.contains(tok):
				hits.append("line %d: %s" % [i + 1, tok])
	assert_true(hits.is_empty(), "game_query.gd must have zero terminal/UI references:\n" + "\n".join(hits))


func test_character_window_has_no_direct_traits_json_fileaccess_bypass() -> void:
	var src: String = FileAccess.get_file_as_string("res://src/ui/windows/character_window.gd")
	var hits: Array = []
	var lines: PackedStringArray = src.split("\n")
	for i in lines.size():
		var code: String = lines[i].split("#")[0] if not lines[i].strip_edges().begins_with("##") else ""
		if code.contains("assets/data/") or code.contains("traits.json"):
			hits.append("line %d: %s" % [i + 1, code.strip_edges()])
	assert_true(hits.is_empty(), "character_window.gd must never read assets/data/*.json directly (ADR-0012):\n" + "\n".join(hits))


func test_pending_event_combat_choice_does_not_crash_and_is_strictly_read_only() -> void:
	var ctx: Dictionary = _mini_session(true)
	var s: GameSession = ctx.session
	var foe_id: String = str(ctx.foe_id)
	var dead_id: String = str(ctx.dead_id)
	s.pending_event = {
		"id": "ev_combat_crash_check",
		"title": "Đụng độ trên đường",
		"text": "Một tu sĩ chặn đường.",
		"place_id": str(ctx.loc_id),
		"npc_id": foe_id,
		"choices": [
			{
				"label": "Giao chiến",
				"check": {"type": "combat", "enemy": foe_id, "situation": "foreseen"},
				"always": [],
				"success": {"text": "Thắng.", "effects": []},
				"failure": {"text": "Thua.", "effects": []},
			},
			{
				"label": "Giao chiến kẻ đã khuất",
				"check": {"type": "combat", "enemy": dead_id, "situation": "foreseen"},
				"always": [],
				"success": {"text": "Thắng.", "effects": []},
				"failure": {"text": "Thua.", "effects": []},
			},
			{
				"label": "Giao chiến kẻ không tồn tại",
				"check": {"type": "combat", "enemy": "p_missing_xyz", "situation": "ambush"},
				"always": [],
				"success": {"text": "Thắng.", "effects": []},
				"failure": {"text": "Thua.", "effects": []},
			},
			{
				"label": "Lẩn tránh",
				"check": {"type": "stat", "stat": "than_thuc", "difficulty": 50.0, "evade": true},
				"always": [],
				"success": {"text": "Thoát.", "effects": []},
				"failure": {"text": "Bị phát hiện.", "effects": []},
			},
		],
	}
	var before: String = JSON.stringify(s.to_dict(), "", false, true)
	var rng_before: int = s.rng.state
	var ev: Dictionary = GameQuery.pending_event(s)
	var after: String = JSON.stringify(s.to_dict(), "", false, true)
	assert_eq(after, before, "GameQuery.pending_event() with combat choices leaves to_dict() unchanged")
	assert_eq(s.rng.state, rng_before, "GameQuery.pending_event() leaves session RNG untouched")

	var choices: Array = Array(ev.get("choices", []))
	assert_eq(choices.size(), 4)

	# Choice 0: live enemy with fight engine enabled -> valid fight_odds without crash
	var fo0: Dictionary = Dictionary(choices[0].get("fight_odds", {}))
	assert_true(bool(fo0.get("ok", false)), "live combat choice succeeds: %s" % str(fo0))
	assert_eq(str(fo0.get("enemy_id", "")), foe_id)
	assert_eq(str(fo0.get("enemy_name", "")), "Hắc Y Nhân")
	assert_eq(str(fo0.get("mode", "")), "trial_fights")
	assert_true(int(fo0.get("samples", 0)) > 0, "trial fights ran")
	var ch0: float = float(fo0.get("chance", -1.0))
	assert_true(ch0 >= 0.0 and ch0 <= 1.0, "chance in [0, 1]: %f" % ch0)

	# Choice 1 & 2: dead or missing enemy -> unavailable guard, no crash
	var fo1: Dictionary = Dictionary(choices[1].get("fight_odds", {}))
	assert_false(bool(fo1.get("ok", true)), "dead enemy returns ok=false")
	assert_eq(str(fo1.get("mode", "")), "unavailable")
	assert_near(float(fo1.get("chance", 0.0)), -1.0, 1e-6)

	var fo2: Dictionary = Dictionary(choices[2].get("fight_odds", {}))
	assert_false(bool(fo2.get("ok", true)), "missing enemy returns ok=false")
	assert_eq(str(fo2.get("mode", "")), "unavailable")
	assert_near(float(fo2.get("chance", 0.0)), -1.0, 1e-6)

	# Choice 3: stat check with evade=true matches EventResolver.stat_check_chance(..., evade=true)
	var bd3: Dictionary = Dictionary(choices[3].get("check_breakdown", {}))
	assert_true(bool(bd3.get("evade", false)), "evade flag preserved in check_breakdown")
	var expected_evade: float = s.resolver.stat_check_chance(s.player, s.sheet(), "than_thuc", 50.0, true).total
	assert_near(float(bd3.get("chance", -1.0)), expected_evade, 1e-6, "stat check chance honors evade")
	s.shutdown()


func test_pending_event_combat_fallback_when_fight_engine_disabled() -> void:
	var ctx: Dictionary = _mini_session(false)
	var s: GameSession = ctx.session
	var foe_id: String = str(ctx.foe_id)
	s.pending_event = {
		"id": "ev_combat_no_engine",
		"title": "Phục kích",
		"text": "Địch tập kích.",
		"place_id": str(ctx.loc_id),
		"npc_id": foe_id,
		"choices": [
			{
				"label": "Ứng chiến",
				"check": {"type": "combat", "enemy": foe_id, "situation": "ambush"},
				"always": [],
				"success": {"text": "Thắng.", "effects": []},
				"failure": {"text": "Thua.", "effects": []},
			},
		],
	}
	var ev: Dictionary = GameQuery.pending_event(s)
	var fo: Dictionary = Dictionary(Array(ev.choices)[0].get("fight_odds", {}))
	assert_true(bool(fo.get("ok", false)), "qualitative fallback succeeds when fight engine disabled")
	assert_eq(str(fo.get("mode", "")), "qualitative_band")
	# AC-GL-15b / m3-guidance-004: Ambush always hides player-facing numeric chance (-1.0) and exposes qualitative band + estimated_win_hint.
	assert_near(float(fo.get("chance", 0.0)), -1.0, 1e-9, "ambush hides player-facing numeric chance (-1.0)")
	var hint: float = float(fo.get("estimated_win_hint", -1.0))
	assert_true(hint > 0.0 and hint < 1.0, "qualitative Elo hint in (0, 1): %f" % hint)
	assert_true(str(fo.get("band_key", "")) != "", "qualitative band_key present")
	s.shutdown()


func test_decoupled_query_helpers_work_without_terminal_views() -> void:
	var ctx: Dictionary = _mini_session(true)
	var s: GameSession = ctx.session
	var loc_id: String = str(ctx.loc_id)
	var before: String = JSON.stringify(s.to_dict(), "", false, true)

	# 1. people_met_at
	var met: Array = GameQuery.people_met_at(s, loc_id)
	assert_eq(met.size(), 1)
	assert_eq(str(met[0].id), str(ctx.foe_id))
	assert_true(str(met[0].line).contains("Hắc Y Nhân") and str(met[0].line).contains("attitude -15"),
		"people_met_at line formatted purely in GameQuery: %s" % str(met[0].line))

	# 2. place_lines (compatible with TextPanel._parse_place_lines prefixes)
	var plines: Array = GameQuery.place_lines(s, loc_id)
	var joined_pl: String = "\n".join(PackedStringArray(plines))
	assert_true(joined_pl.contains("Land:") and joined_pl.contains("Climate:") and joined_pl.contains("Density for you:"),
		"place_lines emits expected TextPanel prefixes: %s" % joined_pl)

	# 3. sheet_lines
	var slines: Array = GameQuery.sheet_lines(s)
	var joined_sl: String = "\n".join(PackedStringArray(slines))
	assert_true(joined_sl.contains("Lâm Thử") and joined_sl.contains("ROOT [linh căn]") and joined_sl.contains("CHIẾN LỰC"),
		"sheet_lines renders plain-text character sheet without TerminalIO")

	# 4. dao_do.next_points matches TerminalViews.next_points_line verbatim
	var dd: Dictionary = GameQuery.dao_do(s)
	assert_eq(str(dd.get("next_points", "")), GameQuery.next_points_line(s.gd, s.player))
	assert_eq(str(dd.get("next_points", "")), TerminalViews.next_points_line(s.gd, s.player),
		"GameQuery.next_points_line matches legacy TerminalViews.next_points_line verbatim")

	assert_eq(JSON.stringify(s.to_dict(), "", false, true), before, "all 4 decoupled helpers are strictly read-only")
	s.shutdown()


func test_traits_data_and_character_window_tier_resolution_without_fileaccess() -> void:
	var ctx: Dictionary = _mini_session(true)
	var s: GameSession = ctx.session

	# traits_data returns a deep copy
	var td: Dictionary = GameQuery.traits_data(s)
	assert_true(td.has("talent") and Array(td.talent).size() > 0, "traits_data contains talent definitions")
	td["talent"] = []
	assert_true(Array(s.gd.file("traits").get("talent", [])).size() > 0, "mutating traits_data copy leaves GameData intact")

	# traits_view carries explicit tier (1..3 for talents, 0 for non-talents)
	var rows: Array = GameQuery.traits_view(s.gd, {
		"personality": ["brave"],
		"talent": [{"id": "steady_heart", "tier": 3}, {"id": "keen_soul", "tier": 2}],
	})
	var by_id := {}
	for r in rows:
		by_id[str(r.id)] = r
	assert_eq(int(by_id["brave"].get("tier", -1)), 0)
	assert_eq(int(by_id["steady_heart"].get("tier", 0)), 3)
	assert_eq(int(by_id["keen_soul"].get("tier", 0)), 2)
	assert_eq(CharacterWindow.trait_tier(by_id["steady_heart"]), 3)
	assert_eq(CharacterWindow.trait_tier(by_id["keen_soul"]), 2)
	assert_eq(CharacterWindow.trait_tier(by_id["brave"]), 0)

	# Even a synthetic row omitting explicit "tier" resolves once configured from GameQuery.talent_tier_map(s)
	CharacterWindow.configure_talent_tiers({})
	var synthetic := {"group": "talent", "id": "quick_minded", "name": "Genius", "name_vi": "thiên tài"}
	assert_eq(CharacterWindow.trait_tier(synthetic), 0, "without explicit tier or injected map, no disk read happens")
	CharacterWindow.configure_talent_tiers(GameQuery.talent_tier_map(s))
	assert_eq(CharacterWindow.trait_tier(synthetic), 3, "injected GameQuery.talent_tier_map resolves tier by name")
	s.shutdown()
