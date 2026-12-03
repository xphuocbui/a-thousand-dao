extends DaoTestSuite
## Unit and integration tests for #33 Balance Simulation Harness (Option B P0 fixes, AC-BH-18..28).
## Covers CLI parsing (--json, --tsv, --tribulation, --ratings, --policy, --out parent dir),
## autoplay Gate-3 don_ngo.place_kinds, has_pending_mercy resolution, unknown-place livelock guard,
## structured breakthrough odds (no %.0f%% zeroing), world_sim MoneyLedger .gap/.burned &
## seasons_per_year & event_engine wiring & prune-safe event IDs, world_census db passing
## (PE-B04) & event_engine wiring, and npc_cohort shutdown & freeze hygiene.

const Autoplay := preload("res://tools/balance/autoplay.gd")
const NpcCohort := preload("res://tools/balance/npc_cohort.gd")
const WorldSim := preload("res://tools/balance/world_sim.gd")
const WorldCensus := preload("res://tools/balance/world_census.gd")

var _tmp_dirs: Array[String] = []
static var _base_frozen_gd: GameData = null
static var _cohort_frozen_gd: GameData = null
static var _shared_tree_cache: DaoDoTree = null
static var _autoplay_snap: Dictionary = {}


func after_test() -> void:
	for dir_path in _tmp_dirs:
		_rm_tree_abs(dir_path)
	_tmp_dirs.clear()


func _rm_tree_abs(abs_dir: String) -> void:
	if not DirAccess.dir_exists_absolute(abs_dir):
		return
	var da := DirAccess.open(abs_dir)
	if da == null:
		return
	da.list_dir_begin()
	var name: String = da.get_next()
	while name != "":
		if name != "." and name != "..":
			var child: String = abs_dir.path_join(name)
			if da.current_is_dir():
				_rm_tree_abs(child)
			else:
				DirAccess.remove_absolute(child)
		name = da.get_next()
	da.list_dir_end()
	DirAccess.remove_absolute(abs_dir)


func _fresh_frozen_gd(world_size: int = 30, ratings_on: bool = false) -> GameData:
	if _base_frozen_gd == null:
		var gd := GameData.load_from(GameData.DEFAULT_DIR)
		assert_eq(gd.registry.errors.size(), 0, "GameData loads cleanly without registry errors")
		gd.file("combat_rankings")["enabled"] = ratings_on
		gd.world_gen().people.world_cultivators = 20
		gd.world_gen().people.world_cultivators_min = 20
		# Keep the real Continent 11 geography, sects, history events and sites while trimming
		# the 1,769-person authored cast so small-world harness tests build in ~0.2s instead of ~2.5s.
		if gd.registry.has_file(WorldBuilder.HISTORY_FILE):
			var hist: Dictionary = gd.file(WorldBuilder.HISTORY_FILE)
			hist["people"] = []
			hist["beasts"] = []
			hist["ties"] = []
			hist["cast_builds"] = {}
		gd.freeze()
		_base_frozen_gd = gd
	if world_size == 0 and not ratings_on:
		if _cohort_frozen_gd == null:
			# Safe: _base_frozen_gd is private to this suite (never TestFixtures.game_data()) and already frozen.
			var files: Dictionary = _base_frozen_gd.registry.files().duplicate()
			files.erase(WorldBuilder.HISTORY_FILE)
			var wg: Dictionary = _base_frozen_gd.world_gen().duplicate(true)
			wg["people"]["world_cultivators"] = 0
			wg["people"]["world_cultivators_min"] = 0
			files["world_generation"] = wg
			var reg := DataRegistry.from_files(files)
			var gd_c := GameData.new()
			gd_c.setup(reg)
			gd_c.freeze()
			_cohort_frozen_gd = gd_c
		return _cohort_frozen_gd
	return _base_frozen_gd


func _tree_for(gd: GameData) -> DaoDoTree:
	if _shared_tree_cache == null:
		_shared_tree_cache = TestFixtures._tree if TestFixtures._tree != null else DaoDoTree.load_map(gd)
	return _shared_tree_cache


func _autoplay_session(gd: GameData, tree: DaoDoTree) -> GameSession:
	if _autoplay_snap.is_empty():
		var llm0 := LlmService.new(gd)
		llm0.enabled = false
		var s0 := GameSession.new(gd, llm0, tree)
		s0.ratings_background = false
		s0.new_game(101, {"mode": "roll", "name": "AutoplayTest", "origin": "tan_tu", "edge": false, "tribulation_enabled": false})
		_autoplay_snap = s0.to_dict()
		return s0
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, tree)
	s.ratings_background = false
	s.load_dict(_autoplay_snap)
	return s


# --- 1. CLI Flag Parsing & --out Parent Directory Creation --------------------------------

func test_cli_flag_parsing_all_probes() -> void:
	var nc: Dictionary = NpcCohort.parse_args(PackedStringArray(["--size", "25", "--seed", "19", "--ratings", "off", "--json"]))
	assert_eq(nc.size, 25, "npc_cohort --size")
	assert_eq(nc.seed, 19, "npc_cohort --seed")
	assert_false(nc.ratings_on, "npc_cohort --ratings off")
	assert_true(nc.json, "npc_cohort --json")
	assert_false(nc.tsv, "npc_cohort --tsv false")
	var nc_zero: Dictionary = NpcCohort.parse_args(PackedStringArray(["--size", "0", "--ratings", "on", "--tsv"]))
	assert_eq(nc_zero.size, 1, "npc_cohort --size 0 clamped to 1")
	assert_true(nc_zero.ratings_on, "npc_cohort --ratings on")
	assert_true(nc_zero.tsv, "npc_cohort --tsv")

	var ap: Dictionary = Autoplay.parse_args(PackedStringArray([
		"--seeds", "11,22", "--origins", "tan_tu", "--tribulation", "off",
		"--policy", "bare", "--ratings", "off", "--perk", "any", "--json", "--world", "120"
	]))
	assert_eq(ap.seeds, [11, 22], "autoplay --seeds")
	assert_eq(ap.origins, ["tan_tu"], "autoplay --origins")
	assert_false(ap.tribulation_on, "autoplay --tribulation off")
	assert_eq(ap.policy, "bare", "autoplay --policy bare")
	assert_false(ap.ratings_on, "autoplay --ratings off")
	assert_eq(ap.perk_id, "", "autoplay --perk any maps to empty string")
	assert_eq(ap.dao_id, "", "autoplay --dao omitted defaults to empty string")
	assert_true(ap.json, "autoplay --json")
	assert_eq(ap.world_size, 120, "autoplay --world")

	var ap_dao: Dictionary = Autoplay.parse_args(PackedStringArray(["--dao", "kiem"]))
	assert_eq(ap_dao.dao_id, "kiem", "autoplay --dao kiem parses exact Way id")
	var ap_dao_alias: Dictionary = Autoplay.parse_args(PackedStringArray(["--seed", "101", "--origin", "gia_toc", "--dao", "kiem"]))
	assert_eq(ap_dao_alias.seeds, [101], "autoplay --seed singular alias parses cleanly")
	assert_eq(ap_dao_alias.origins, ["gia_toc"], "autoplay --origin singular alias parses cleanly")
	assert_eq(ap_dao_alias.dao_id, "kiem", "autoplay --dao works alongside --seed/--origin")
	var ap_dao_empty: Dictionary = Autoplay.parse_args(PackedStringArray(["--dao", ""]))
	assert_eq(ap_dao_empty.dao_id, "", "autoplay empty --dao falls back to empty string")
	var ap_dao_any: Dictionary = Autoplay.parse_args(PackedStringArray(["--dao", "any"]))
	assert_eq(ap_dao_any.dao_id, "", "autoplay --dao any maps to empty string")

	var ap_perk: Dictionary = Autoplay.parse_args(PackedStringArray(["--perk", "company_perk", "--tribulation", "on", "--policy", "ceiling", "--tsv"]))
	assert_eq(ap_perk.perk_id, "company_perk", "autoplay --perk uses exact match, not substring replace")
	assert_true(ap_perk.tribulation_on, "autoplay --tribulation on")
	assert_eq(ap_perk.policy, "ceiling", "autoplay --policy ceiling")
	assert_true(ap_perk.tsv, "autoplay --tsv")

	var ap_empty: Dictionary = Autoplay.parse_args(PackedStringArray(["--seeds", "", "--elements", ""]))
	assert_true(ap_empty.seeds.size() > 0, "autoplay empty --seeds falls back safely")
	assert_eq(ap_empty.elements, 0, "autoplay empty --elements falls back to 0")

	var ws: Dictionary = WorldSim.parse_args(PackedStringArray(["--years", "15", "--seed", "alpha", "--out", "user://x/y.md", "--ratings", "off", "--json"]))
	assert_eq(ws.years, 15, "world_sim --years")
	assert_eq(ws.seed_s, "alpha", "world_sim raw seed_s")
	assert_true(int(ws.seed_int) != 0, "world_sim non-integer seed hashes instead of coercing to 0")
	assert_eq(ws.out_path, "user://x/y.md", "world_sim --out")
	assert_false(ws.ratings_on, "world_sim --ratings off")
	assert_true(ws.json, "world_sim --json")

	var wc: Dictionary = WorldCensus.parse_args(PackedStringArray(["--every", "0", "--years", "10", "--burn", "5", "--ratings", "on", "--tsv", "--out", "user://c/out.tsv"]))
	assert_eq(wc.every, 1, "world_census --every 0 clamped to 1 (no modulo-by-zero)")
	assert_true(wc.ratings_on, "world_census --ratings on")
	assert_true(wc.tsv, "world_census --tsv")
	assert_eq(wc.out_path, "user://c/out.tsv", "world_census --out")


func test_out_parent_dir_creation() -> void:
	var base_rel: String = "user://_test_bh_out_%d" % Time.get_ticks_usec()
	_tmp_dirs.append(ProjectSettings.globalize_path(base_rel))
	var nested_sim: String = base_rel + "/deep/nested/sim.md"
	var wr1: Dictionary = WorldSim.write_chronicle(nested_sim, "# test chronicle\n")
	assert_true(bool(wr1.ok), "WorldSim.write_chronicle creates missing parent directories")
	assert_true(FileAccess.file_exists(nested_sim), "chronicle file created at nested path")
	assert_eq(FileAccess.get_file_as_string(nested_sim), "# test chronicle\n", "chronicle contents match")

	var nested_census: String = base_rel + "/census/sub/out.json"
	var wr2: Dictionary = WorldCensus.write_output(nested_census, "{\"ok\":true}\n")
	assert_true(bool(wr2.ok), "WorldCensus.write_output creates missing parent directories")
	assert_true(FileAccess.file_exists(nested_census), "census output created at nested path")


# --- 2. Autoplay P0 Fixes: Gate-3 don_ngo, Mercy, Unknown-Place Livelock, Odds ------------

func test_autoplay_don_ngo_gate3_insight_chase_no_crash() -> void:
	var gd: GameData = _fresh_frozen_gd(20, false)
	var kinds: Array = Autoplay.Runner.don_ngo_place_kinds(gd)
	assert_true(not kinds.is_empty(), "don_ngo_place_kinds reads canonical place_kinds")
	assert_true(kinds.has("peak"), "don_ngo place_kinds contains 'peak'")

	var tree := _tree_for(gd)
	var s := _autoplay_session(gd, tree)
	var c: Character = s.player
	# Place player at Nascent Soul (realm 3) bottleneck with insight unmet.
	c.realm_index = 3
	c.stage = gd.stage_count(3) - 1
	c.tu_vi = CultivationRules.level_requirement(c, gd)
	c.has_insight = false
	# Ensure at least one known place has kind "peak" and player starts at a non-matching "town".
	var town_id: String = ""
	var peak_id: String = ""
	for p in s.db.all("places"):
		var pk: String = EventConditions.place_kind_of(p, gd)
		if town_id == "" and not kinds.has(pk) and not bool(p.get("sealed", false)):
			town_id = str(p.id)
		if peak_id == "" and kinds.has(pk) and not bool(p.get("sealed", false)):
			peak_id = str(p.id)
	assert_true(town_id != "" and peak_id != "", "continent has both non-insight and insight places")
	if s.knowledge != null:
		s.knowledge.places[town_id] = true
		s.knowledge.places[peak_id] = true
	c.location_id = town_id
	var runner := Autoplay.Runner.new(gd, tree, {"tribulation_on": false})
	var st: Dictionary = Autoplay.Runner.make_state(101, "tan_tu")
	var acted: bool = runner.chase_condition(s, st)
	assert_true(acted, "chase_condition sets target toward a known matching insight place")
	assert_true(str(st.target) != "", "st.target populated with a matching place")
	var target_rec: Dictionary = s.db.get_record("places", str(st.target))
	assert_true(kinds.has(EventConditions.place_kind_of(target_rec, gd)), "target place matches don_ngo place_kinds")
	# Now move to peak_id and verify chase_condition explores instead of crashing.
	st.target = ""
	c.location_id = peak_id
	var acted_here: bool = runner.chase_condition(s, st)
	assert_true(acted_here, "chase_condition acts when already at a matching insight place")
	assert_true(int(st.use.get("seek_insight", 0)) >= 1, "seek_insight action recorded")
	s.shutdown()


func test_autoplay_pending_mercy_resolves_without_deadlock() -> void:
	var gd: GameData = _fresh_frozen_gd(20, false)
	var tree := _tree_for(gd)
	var s := _autoplay_session(gd, tree)
	var foe_id: String = ""
	for p in s.db.living():
		if not bool(p.get("is_player", false)) and not bool(p.get("is_beast", false)):
			foe_id = str(p.id)
			break
	assert_true(foe_id != "", "found living NPC for mercy fixture")
	s.pending_mercy = {"target_id": foe_id, "title": "Duel Mercy Fixture"}
	assert_true(s.has_pending_mercy(), "session enters pending_mercy state")
	var runner := Autoplay.Runner.new(gd, tree, {})
	var st: Dictionary = Autoplay.Runner.make_state(202, "tan_tu")
	runner.step(s, st)
	assert_false(s.has_pending_mercy(), "autoplay step clears pending_mercy cleanly")
	assert_eq(int(st.mercy_events), 1, "mercy_events counter incremented")
	s.shutdown()


func test_autoplay_unknown_place_livelock_prevented_and_gather_preserves_target() -> void:
	var gd: GameData = _fresh_frozen_gd(20, false)
	var tree := _tree_for(gd)
	var s := _autoplay_session(gd, tree)
	var runner := Autoplay.Runner.new(gd, tree, {})
	var st: Dictionary = Autoplay.Runner.make_state(303, "tan_tu")
	# Force travel_step against an unknown place: must fail cleanly, clear target, and mark unreachable.
	var unknown_place: String = ""
	if s.knowledge != null:
		for p in s.db.all("places"):
			var pid: String = str(p.id)
			if not s.knowledge.knows_place(pid):
				unknown_place = pid
				break
	assert_true(unknown_place != "", "continent has unknown places")
	st.target = unknown_place
	runner.travel_step(s, st)
	assert_eq(str(st.target), "", "failed travel clears st.target")
	assert_true(st.unreachable.has(unknown_place), "failed destination marked unreachable for current year")
	# _gather with an unknown gather_at skips it; with a known gather_at sets st.target and returns true.
	var pl_unknown := {"statuses": [{"gather_at": unknown_place, "ready": false}]}
	assert_false(runner.gather(s, st, pl_unknown), "gather skips unknown site rather than livelocking")
	var known_other: String = ""
	if s.knowledge != null:
		for pid in s.knowledge.places:
			var sid: String = str(pid)
			var prec: Dictionary = s.db.get_record("places", sid)
			if sid != s.player.location_id and not prec.is_empty() and not bool(prec.get("sealed", false)):
				known_other = sid
				break
	if known_other != "":
		var pl_known := {"statuses": [{"gather_at": known_other, "ready": false}]}
		var g_ret: bool = runner.gather(s, st, pl_known)
		assert_true(g_ret, "gather returns true when setting st.target so later steps cannot clobber it")
		assert_eq(str(st.target), known_other, "gather sets st.target to known site")
	s.shutdown()


func test_autoplay_odds_no_zeroing_and_json_tsv_formatting() -> void:
	var gd: GameData = _fresh_frozen_gd(20, false)
	var tree := _tree_for(gd)
	var s := _autoplay_session(gd, tree)
	assert_false(s.tribulation_enabled, "tribulation_enabled=false propagates to GameSession")
	var c: Character = s.player
	c.realm_index = 2
	c.stage = gd.stage_count(2) - 1
	c.tu_vi = CultivationRules.level_requirement(c, gd)
	# Ensure player holds no breakthrough pill -> bare attempt (sub-1% odds).
	for it in s.db.items_of(c.id):
		if it.kind == "pill":
			s.db.remove("items", it.id)
	var bare_odds: float = Autoplay.Runner.compute_breakthrough_odds(s, c, gd, s.sheet())
	assert_true(bare_odds > 0.0 and bare_odds < 0.01, "bare Gate-2 odds are positive and sub-1%% (got %.5f)" % bare_odds)
	# Even when GameSession prose rounds to "Roll 42 vs 0%.", resolve_breakthrough_odds preserves exact float!
	var resolved_fallback: float = Autoplay.Runner.resolve_breakthrough_odds({"ok": true, "lines": ["Roll 42 vs 0%."]}, bare_odds)
	assert_near(resolved_fallback, bare_odds, 1e-9, "fallback preserves exact sub-1%% float instead of zeroing")
	var resolved_struct: float = Autoplay.Runner.resolve_breakthrough_odds({"ok": true, "chance": 0.0037, "lines": ["Roll 42 vs 0%."]}, bare_odds)
	assert_near(resolved_struct, 0.0037, 1e-9, "structured chance field takes precedence over prose")

	var runner := Autoplay.Runner.new(gd, tree, {"tribulation_on": false, "edge_on": false, "policy": "bare"})
	var fake_row: Dictionary = Autoplay.Runner.make_state(404, "tan_tu", "Kim", 1.0)
	fake_row["arrived"] = {2: 80.0}
	fake_row["odds"] = {2: [0.0037]}
	fake_row["death_age"] = 95.0
	fake_row["final"] = "Kết Đan"
	fake_row["final_realm"] = 2
	fake_row["lt"] = 10
	fake_row["dan_dao"] = 1
	fake_row["cause"] = "old_age"
	var summary: Dictionary = runner.build_summary([fake_row], ["tan_tu"], 0.1)
	var lines: PackedStringArray = runner.format_summary_lines([fake_row], ["tan_tu"], summary)
	var joined: String = "\n".join(lines)
	assert_true(joined.contains("0.37%"), "summary prints exact 0.37%% instead of 0%%")
	var parsed: Variant = JSON.parse_string(runner.format_json([fake_row], summary))
	assert_true(parsed is Dictionary and (parsed as Dictionary).has("summary") and (parsed as Dictionary).has("lives"), "autoplay --json output parses cleanly")
	var tsv_lines: PackedStringArray = runner.format_tsv([fake_row]).split("\n", false)
	assert_eq(tsv_lines.size(), 2, "autoplay --tsv emits header + 1 life row")
	s.shutdown()


# --- 3. World Sim & World Census Fixes ----------------------------------------------------

func test_world_sim_wiring_growth_prune_safe_events_and_ledger() -> void:
	var gd: GameData = _fresh_frozen_gd(50, false)
	var tree := _tree_for(gd)
	var db := WorldDB.new()
	var ticker_off: WorldTicker = WorldSim.wire_ticker(gd, db, tree, false)
	assert_true(ticker_off.event_engine != null, "world_sim wires ticker.event_engine")
	assert_true(ticker_off.ratings == null, "world_sim ratings off leaves ticker.ratings null")
	var ticker_on: WorldTicker = WorldSim.wire_ticker(gd, db, tree, true)
	assert_true(ticker_on.ratings != null, "world_sim ratings on wires ticker.ratings")

	# Partial-decade growth & negative-base guard (AC-BH-19).
	var g5: float = WorldSim.compute_annualized_growth(1000.0, 1000.0 * pow(1.03, 5.0), 5)
	assert_near(g5, 0.03, 1e-6, "5-year partial window uses exponent 1/5, not 1/10")
	var g_neg: float = WorldSim.compute_annualized_growth(1000.0, -50.0, 10)
	assert_false(is_nan(g_neg), "negative m_now never produces NaN")
	assert_near(g_neg, -1.0, 1e-9, "negative m_now clamps safely to -1.0")

	# Stable event IDs survive WorldDB.prune_events() compaction (AC-BH-24).
	var eid1: String = db.log_event(1, 0, "sect_war", "War 1", [], [], [])
	var seen_ids := {}
	var ev1: Dictionary = WorldSim.events_since(db, seen_ids)
	assert_eq(ev1.get("sect_war", []).size(), 1, "first event observed")
	db.prune_events([eid1])
	var eid2: String = db.log_event(2, 0, "sect_war", "War 2", [], [], [])
	var ev2: Dictionary = WorldSim.events_since(db, seen_ids)
	assert_eq(ev2.get("sect_war", []).size(), 1, "new event after prune_events is not skipped")
	assert_eq(str(ev2.sect_war[0]), "War 2", "exact post-prune event returned")
	assert_true(seen_ids.has(eid2), "seen_ids tracks stable event IDs")

	# 1-year continent run verifies MoneyLedger .gap/.burned, seasons_per_year, JSON & TSV.
	var sim_cfg := {"years": 1, "seed_s": "11", "seed_int": 11, "ratings_on": false}
	var sim_res: Dictionary = WorldSim.run_sim(gd, tree, sim_cfg, false)
	assert_true(bool(sim_res.event_engine_wired), "world_sim run wires event_engine")
	assert_eq(int(sim_res.seasons_per_year), int(gd.cultivation_rules().seasons_per_year), "world_sim uses data-driven seasons_per_year")
	assert_eq(sim_res.snapshots.size(), 2, "year 0 + final year snapshots collected")
	var snap_end: Dictionary = sim_res.snapshots[1]
	assert_true(snap_end.has("gap_max_abs") and snap_end.has("burned_per_season") and snap_end.has("burned_by_cause"), "MoneyLedger gap & burned fields surfaced")
	assert_true(str(sim_res.markdown).contains("ledger gap max |Δ|="), "Markdown reports MoneyLedger conservation gap")
	assert_true(str(sim_res.markdown).contains("sinks burned"), "Markdown reports burned sinks")
	var parsed_sim: Variant = JSON.parse_string(WorldSim.format_json(sim_res))
	assert_true(parsed_sim is Dictionary and (parsed_sim as Dictionary).get("probe", "") == "world_sim", "world_sim --json valid")
	var tsv_sim: PackedStringArray = WorldSim.format_tsv(sim_res).split("\n", false)
	assert_eq(tsv_sim.size(), 3, "world_sim --tsv has header + 2 snapshot rows")


func test_world_census_event_engine_and_db_in_npc_step_chance() -> void:
	var gd: GameData = _fresh_frozen_gd(50, false)
	var tree := _tree_for(gd)
	var db := WorldDB.new()
	var ticker: WorldTicker = WorldCensus.wire_ticker(gd, db, tree, false)
	assert_true(ticker.event_engine != null, "world_census wires ticker.event_engine")

	# Verify PE-B04: note_fates passes db to ProgressionEdges.npc_step_chance so meditation_chamber bonus applies!
	db.put("places", {"id": "p_seat", "name": "Seat"})
	db.put("sects", {"id": "s_test", "name": "Test Sect", "seat": "p_seat", "halls": {"meditation_chamber": 4}, "status": "active"})
	var npc := {
		"id": "n_1", "alive": true, "is_beast": false, "is_player": false,
		"realm_index": 0, "stage": 0, "sect_id": "s_test", "sect_rank": "ngoai_mon",
		"linh_can": {"elements": {"kim": 50.0}, "variants": {}},
		"background": "", "perks": [], "capabilities": [],
		"bt_fate": {"realm": 0, "ok": true},
	}
	db.put("people", npc)
	var p_no_db: float = ProgressionEdges.npc_step_chance(npc, gd, null).total
	var p_with_db: float = ProgressionEdges.npc_step_chance(npc, gd, db).total
	assert_true(p_with_db > p_no_db, "meditation_chamber raises npc_step_chance when db is passed")
	var seen := {}
	var stats := {"arrivals": [0.0, 0.0, 0.0, 0.0], "fated": [0.0, 0.0, 0.0, 0.0], "p": [0.0, 0.0, 0.0, 0.0]}
	WorldCensus.note_fates(gd, db, seen, stats, true)
	assert_eq(int(stats.arrivals[0]), 1, "note_fates counts gate-0 arrival")
	assert_near(float(stats.p[0]), p_with_db, 1e-9, "world_census.note_fates passes db to npc_step_chance (PE-B04)")


# --- 4. NPC Cohort Shutdown, Freeze & Per-Gate mean_p Hygiene -----------------------------

func test_npc_cohort_shutdown_freeze_and_per_gate_output() -> void:
	var gd: GameData = _fresh_frozen_gd(0, false)
	var tree := _tree_for(gd)
	var shutdowns: Array = []
	var res: Dictionary = NpcCohort.run_cohorts(gd, tree, {"size": 2, "seed": 7, "max_seasons": 4, "ratings_on": false}, shutdowns)
	assert_eq(shutdowns, ["no edge", "all edges"], "npc_cohort calls s.shutdown() on every cohort session")
	assert_false(bool(res.ratings), "npc_cohort runs with ratings off")
	assert_eq(int(res.seasons_per_year), int(gd.cultivation_rules().seasons_per_year), "npc_cohort uses data-driven seasons_per_year")
	assert_eq(res.cohorts.size(), 2, "both cohort arms executed")
	var expected_gates: int = gd.realms().size() - 1
	assert_eq(res.cohorts[0].mean_p_by_gate.size(), expected_gates, "per-gate mean_p computed for all gates")
	assert_true(float(res.cohorts[1].mean_p_by_gate[0]) > float(res.cohorts[0].mean_p_by_gate[0]), "all edges has higher gate-0 mean_p than no edge")
	var parsed: Variant = JSON.parse_string(NpcCohort.format_json(res))
	assert_true(parsed is Dictionary and (parsed as Dictionary).get("probe", "") == "npc_cohort", "npc_cohort --json valid")
	var tsv_lines: PackedStringArray = NpcCohort.format_tsv(res).split("\n", false)
	assert_eq(tsv_lines.size(), 1 + 2 * expected_gates, "npc_cohort --tsv has header + 2 cohorts x 4 gates rows")


# --- 5. Autoplay Blocking Modals, HerbFit Relocation, Mastery/Way & Telemetry -------------

func test_autoplay_blocking_modals_perk_and_way_glimpse_resolve() -> void:
	var gd: GameData = _fresh_frozen_gd(20, false)
	var tree := _tree_for(gd)
	var s := _autoplay_session(gd, tree)
	var runner := Autoplay.Runner.new(gd, tree, {})
	var st: Dictionary = Autoplay.Runner.make_state(505, "tan_tu")

	# Pending Destiny Perk offer resolves before any other action and picks top-priority perk.
	s.pending_perk_offer = ["tho_nguyen", "dao_cot"]
	s.pending_perk_context = "birth"
	runner.step(s, st)
	assert_true(s.pending_perk_offer.is_empty(), "step clears pending_perk_offer cleanly")
	assert_eq(int(st.perk_picks), 1, "perk_picks counter incremented")
	assert_true(s.player.perks.has("dao_cot"), "autoplay chooses highest-priority offered perk")

	# Pending Way Glimpse resolves cleanly by picking an offered eligible Way.
	s.player.realm_index = 1
	var elig: Array = DaoWay.eligible_ways(s.player, gd)
	assert_false(elig.is_empty(), "R1 player has at least one eligible Way")
	var offered_way: String = str(elig[0])
	s.pending_way_glimpse = {"realm": 1, "slot_key": "1", "offer": [offered_way], "source_event": "test"}
	assert_true(s.has_pending_way_glimpse(), "session enters pending_way_glimpse state")
	runner.step(s, st)
	assert_false(s.has_pending_way_glimpse(), "step clears pending_way_glimpse cleanly")
	assert_eq(int(st.way_glimpses), 1, "way_glimpses counter incremented")
	assert_true(s.player.ways_unlocked.has(offered_way), "autoplay unlocks the offered Way")
	s.shutdown()


func test_autoplay_herbfit_relocate_and_tend_field_skip_unplantable() -> void:
	var gd: GameData = _fresh_frozen_gd(20, false)
	var tree := _tree_for(gd)
	var s := _autoplay_session(gd, tree)
	var runner := Autoplay.Runner.new(gd, tree, {})
	var st: Dictionary = Autoplay.Runner.make_state(606, "tan_tu")
	var c: Character = s.player
	c.linh_thach = 500
	var pl: Dictionary = runner.plan(s)
	var want_herbs: Array[String] = runner._plan_fit_herbs(s, pl)
	assert_true(want_herbs.has("ngung_khi_thao"), "Dan Dao 0 plan_fit_herbs includes ngung_khi_thao")

	# Find a known settled place with poor/unplantable fit and another with good fit for testing.
	var bad_pid: String = ""
	var good_pid: String = ""
	for p in s.db.all("places"):
		var pid: String = str(p.id)
		if p.get("qi", {}).is_empty() or not MapWorks.settled(gd, p) or bool(p.get("sealed", false)):
			continue
		if CaveAbode.effective_max_grade(gd, s.db, p) < 1:
			continue
		var ev: Dictionary = runner._place_herb_fit_summary(s, p, want_herbs)
		if bad_pid == "" and bool(ev.needs_relocate):
			bad_pid = pid
		if good_pid == "" and not bool(ev.needs_relocate):
			good_pid = pid
		if bad_pid != "" and good_pid != "":
			break
	if bad_pid != "" and good_pid != "":
		if s.knowledge != null:
			s.knowledge.places[bad_pid] = true
			s.knowledge.places[good_pid] = true
		c.home_id = bad_pid
		c.location_id = bad_pid
		var reloc_started: bool = runner.maybe_relocate_home(s, st, pl)
		assert_true(reloc_started, "maybe_relocate_home initiates travel from low-HerbFit home")
		var target_pid: String = str(st.relocate_target)
		assert_true(target_pid != "" and target_pid != bad_pid, "relocate_target points to a better settled place")
		# Arrive at destination and take residence.
		st.target = ""
		c.location_id = target_pid
		var took: bool = runner.maybe_relocate_home(s, st, pl)
		assert_true(took, "maybe_relocate_home calls take_residence(1, false) on arrival")
		assert_eq(c.home_id, target_pid, "home_id updated to relocated place")
		assert_eq(int(st.relocations), 1, "relocations counter incremented")

	# Verify tend_field skips an unplantable herb instead of breaking out of the plot loop.
	var skip_pid: String = ""
	for p in s.db.all("places"):
		var pid: String = str(p.id)
		if p.get("qi", {}).is_empty() or bool(p.get("sealed", false)):
			continue
		var ng_ok: bool = bool(HerbFit.fit(gd, gd.herb("ngung_khi_thao"), p, s.db).get("plantable", false))
		var hlc_ok: bool = bool(HerbFit.fit(gd, gd.herb("hoa_linh_chi"), p, s.db).get("plantable", false))
		if ng_ok and not hlc_ok:
			skip_pid = pid
			break
	if skip_pid != "":
		c.home_id = skip_pid
		c.location_id = skip_pid
		# Clear existing planted herbs so free plots are available.
		for plot_i in s.field.planted(c).keys():
			s.harvest(int(plot_i))
		var synthetic_pl := {
			"recipe": {
				"id": "truc_co_dan",
				"min_level": 2,
				"ingredients": [
					{"herb": "hoa_linh_chi", "min_age": 5, "qty": 1},
				],
			},
			"tag": "truc_co_dan",
			"pill": {},
			"statuses": [{"herb": "hoa_linh_chi", "ready": false, "command": "", "text": "unplantable"}],
		}
		var tended: bool = runner.tend_field(s, synthetic_pl)
		assert_true(tended, "tend_field skips unplantable hoa_linh_chi and plants fallback training herb")
		assert_true(s.field.planted(c).values().any(func(h): return h.template == "ngung_khi_thao"), "ngung_khi_thao planted despite unplantable plan herb")
	s.shutdown()


func test_autoplay_mastery_way_and_additive_json_telemetry() -> void:
	var gd: GameData = _fresh_frozen_gd(20, false)
	var tree := _tree_for(gd)
	var s := _autoplay_session(gd, tree)
	var runner := Autoplay.Runner.new(gd, tree, {})
	var st: Dictionary = Autoplay.Runner.make_state(707, "tan_tu")
	var c: Character = s.player

	# Unlock a non-keystone cluster notable and grant R1 peak level (11..40) for 1 Mastery Point.
	c.realm_index = 1
	c.level = 15
	c.level_peak = 15
	var nk_clusters: Array[int] = DaoDoMastery.non_keystone_clusters(tree)
	assert_false(nk_clusters.is_empty(), "tree has non-keystone mastery clusters")
	var notables: Array[int] = DaoDoMastery.cluster_notables(tree, nk_clusters[0])
	assert_false(notables.is_empty(), "mastery cluster has a notable node")
	if not c.tree_nodes.has(notables[0]):
		c.tree_nodes.append(notables[0])

	# Unlock an eligible Way and grant tree_points for Way + tree allocation.
	var elig: Array = DaoWay.eligible_ways(c, gd)
	assert_false(elig.is_empty(), "R1 player has eligible Ways")
	var wid: String = str(elig[0])
	c.ways_unlocked.append(wid)
	c.way_nodes_open[wid] = [int(DaoWay.way(gd, wid).get("start_id", 0))]
	c.tree_points = DaoWay.node_cost(gd) + 1

	runner.spend_points(s, st)
	assert_true(int(st.mastery_picks) >= 1, "spend_points allocates available Cluster Mastery")
	assert_true(int(st.way_nodes) >= 1, "spend_points allocates unlocked Way nodes when affordable")

	# Verify additive JSON telemetry preserves all legacy fields and adds new counters.
	st["death_age"] = 90.0
	st["final"] = "Trúc Cơ"
	st["final_realm"] = 1
	st["lt"] = 100
	st["dan_dao"] = 2
	st["cause"] = "old_age"
	var summary: Dictionary = runner.build_summary([st], ["tan_tu"], 0.1)
	var parsed: Variant = JSON.parse_string(runner.format_json([st], summary))
	assert_true(parsed is Dictionary, "JSON parses cleanly")
	var pd: Dictionary = parsed as Dictionary
	assert_true(pd.summary.has("loop_totals"), "summary exposes additive loop_totals")
	var life0: Dictionary = pd.lives[0]
	for k in [
		"perk_picks", "way_glimpses", "relocations", "mastery_picks", "way_nodes",
		"talismans_drawn", "gp_pledges", "gp_pledged_lt", "gp_accesses",
		"auctions_entered", "auction_bids", "auction_wins", "companions_bought", "beasts_hatched",
	]:
		assert_true(life0.has(k), "life JSON exposes additive counter '%s'" % k)
		assert_true(pd.summary.loop_totals.has(k), "summary.loop_totals exposes '%s'" % k)
	s.shutdown()


func test_autoplay_dao_cli_validation_steering_and_json() -> void:
	var gd: GameData = _fresh_frozen_gd(20, false)
	var tree := _tree_for(gd)

	# 1. Validation against assets/data/dao.json
	var v_empty: Dictionary = Autoplay.validate_dao_id(gd, "")
	assert_true(bool(v_empty.ok), "empty --dao passes validation")
	var v_kiem: Dictionary = Autoplay.validate_dao_id(gd, "kiem")
	assert_true(bool(v_kiem.ok), "known Way 'kiem' passes validation")
	var v_bad: Dictionary = Autoplay.validate_dao_id(gd, "nonexistent_way_xyz")
	assert_false(bool(v_bad.ok), "unknown Way id fails validation")
	assert_true(str(v_bad.error).contains("nonexistent_way_xyz"), "validation error names offending Way id")

	# 2. Way Glimpse preference: --dao kiem beats higher-weight life-category Way ('co', weight 15 vs arms 5)
	var s_pref := _autoplay_session(gd, tree)
	s_pref.player.realm_index = 1
	assert_false(DaoWay.way(gd, "co").is_empty(), "'co' life-category Way exists in dao.json")
	assert_false(DaoWay.way(gd, "kiem").is_empty(), "'kiem' arms-category Way exists in dao.json")
	s_pref.pending_way_glimpse = {"realm": 1, "slot_key": "1", "offer": ["co", "kiem"], "source_event": "test"}
	var default_runner := Autoplay.Runner.new(gd, tree, {})
	assert_eq(default_runner._pick_best_way(s_pref), "co", "without --dao, higher-weight 'co' is preferred over 'kiem'")
	var kiem_runner := Autoplay.Runner.new(gd, tree, {"dao_id": "kiem"})
	assert_eq(kiem_runner._pick_best_way(s_pref), "kiem", "with --dao kiem, 'kiem' overrides category weights")
	var st_pref: Dictionary = Autoplay.Runner.make_state(808, "tan_tu")
	kiem_runner.step(s_pref, st_pref)
	assert_false(s_pref.has_pending_way_glimpse(), "step resolves pending Way Glimpse cleanly")
	assert_true(s_pref.player.ways_unlocked.has("kiem"), "step unlocks requested 'kiem' Way from glimpse")
	s_pref.shutdown()

	# 3. Direct R1+ steering via _ensure_requested_dao respects R0 floor (AC-DAO-05), unlocks at R1+,
	#    and prioritizes requested Way in _spend_way_points + JSON output.
	var s := _autoplay_session(gd, tree)
	var st: Dictionary = Autoplay.Runner.make_state(909, "gia_toc")
	var c: Character = s.player
	c.realm_index = 0
	assert_false(kiem_runner._ensure_requested_dao(s, st), "R0 character does not unlock Way early (AC-DAO-05)")
	assert_false(c.ways_unlocked.has("kiem"), "R0 ways_unlocked stays empty")

	c.realm_index = 1
	c.tree_points = DaoWay.node_cost(gd) + 1
	var unlocked: bool = kiem_runner._ensure_requested_dao(s, st)
	assert_true(unlocked, "R1 character with open glimpse slot unlocks requested 'kiem' Way")
	assert_true(c.ways_unlocked.has("kiem"), "'kiem' added to player.ways_unlocked")
	assert_true(bool(c.way_glimpses_used.get("1", false)), "R1 glimpse allowance legitimately marked spent")
	assert_eq(int(st.way_glimpses), 1, "way_glimpses counter incremented on steered unlock")

	# Add a second unlocked Way ('co') and confirm _spend_way_points prioritizes 'kiem'.
	c.ways_unlocked.append("co")
	c.way_nodes_open["co"] = [int(DaoWay.way(gd, "co").get("start_id", 0))]
	kiem_runner._spend_way_points(s, st)
	assert_true(Array(c.way_nodes_open.get("kiem", [])).size() > 1, "_spend_way_points prioritizes requested 'kiem' Way")
	assert_eq(Array(c.way_nodes_open.get("co", [])).size(), 1, "non-requested Way does not steal first allocation from 'kiem'")

	# 4. JSON output cleanly records requested/held Ways and node count.
	st["death_age"] = 95.0
	st["final"] = "Trúc Cơ"
	st["final_realm"] = 1
	st["lt"] = 120
	st["dan_dao"] = 2
	st["cause"] = "old_age"
	st["dao_requested"] = "kiem"
	st["ways_unlocked"] = c.ways_unlocked.duplicate()
	st["dao_unlocked"] = c.ways_unlocked.has("kiem")
	st["dao_nodes"] = maxi(0, Array(c.way_nodes_open.get("kiem", [])).size() - 1)
	var summary: Dictionary = kiem_runner.build_summary([st], ["gia_toc"], 0.1)
	assert_eq(str(summary.get("dao", "")), "kiem", "summary records requested --dao id")
	var parsed: Variant = JSON.parse_string(kiem_runner.format_json([st], summary))
	assert_true(parsed is Dictionary, "JSON parses cleanly with --dao telemetry")
	var pd: Dictionary = parsed as Dictionary
	assert_eq(str(pd.summary.get("dao", "")), "kiem", "JSON summary.dao == 'kiem'")
	var life0: Dictionary = pd.lives[0]
	assert_eq(str(life0.get("dao_requested", "")), "kiem", "JSON life.dao_requested == 'kiem'")
	assert_true(bool(life0.get("dao_unlocked", false)), "JSON life.dao_unlocked == true")
	assert_true(Array(life0.get("ways_unlocked", [])).has("kiem"), "JSON life.ways_unlocked contains 'kiem'")
	assert_true(int(life0.get("dao_nodes", 0)) >= 1, "JSON life.dao_nodes tracks allocated nodes")
	s.shutdown()

