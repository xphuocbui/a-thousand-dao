extends SceneTree
## Deep subsystem fuzzer & native/GDScript repro suite.
##
## Covers:
##   A) TerminalApp REPL command fuzzing (220+ valid/malformed/boundary commands + succession + SaveStore)
##      and GameSession economy (MarketAuctions / MarketPavilion / MarketBarter) boundary & live checks
##   B) Native fight_core boundary checks, S1/S2/S4 repro checks, and GDScript vs Native compilation
##      + execution parity across 25 randomized builds/loadouts
##   C) NativeWorldGeo / WorldSimCore / NativeDaoDoTree boundary safety checks, S2/S3 repros,
##      and standalone minimal repros for GameSession.search() + ProvinceBuildings._proj_sig
##
## Usage:
##   C:/Godot/Godot_v4.7.1-stable_win64_console.exe --headless --path . -s res://tools/qa/fuzz_deep_subsystems.gd

const TMP_SAVE_DIR := "user://deep_fuzz_tmp_saves"
const PARITY_COUNT := 25
const REPL_FUZZ_COUNT := 220
const DEFAULTS_PATH := "res://tests/parity/sim_defaults.json"

var gd: GameData
var tree: DaoDoTree
var findings: Array = []
var counters := {
	"repl_commands": 0,
	"repl_exceptions_or_nulls": 0,
	"economy_checks": 0,
	"fight_parity_pairs": 0,
	"fight_parity_mismatches": 0,
	"fight_repro_checks": 0,
	"world_boundary_checks": 0,
	"standalone_repros_confirmed": 0,
}


func _initialize() -> void:
	_run.call_deferred()


func _record(section: String, severity: String, title: String, detail: String) -> void:
	findings.append({
		"section": section,
		"severity": severity,
		"title": title,
		"detail": detail,
	})
	print("DEEP_FINDING [%s][%s] %s :: %s" % [section, severity, title, detail])


func _run() -> void:
	var t0: int = Time.get_ticks_msec()
	gd = TestFixtures.game_data()
	tree = TestFixtures.tree()
	print("DEEP_FUZZ_START")

	_part_a_terminal_and_economy()
	_part_b_fight_core()
	_part_c_world_native_and_repros()

	_cleanup_dir(TMP_SAVE_DIR)
	var elapsed_ms: int = Time.get_ticks_msec() - t0
	print("DEEP_FUZZ_SUMMARY elapsed_ms=%d repl_commands=%d repl_nulls=%d economy_checks=%d fight_parity=%d/%d fight_repros=%d world_checks=%d standalone_repros=%d total_findings=%d" % [
		elapsed_ms,
		int(counters.repl_commands),
		int(counters.repl_exceptions_or_nulls),
		int(counters.economy_checks),
		int(counters.fight_parity_pairs) - int(counters.fight_parity_mismatches),
		int(counters.fight_parity_pairs),
		int(counters.fight_repro_checks),
		int(counters.world_boundary_checks),
		int(counters.standalone_repros_confirmed),
		findings.size(),
	])
	quit(0)


# ==============================================================================
# PART A: TerminalApp REPL Fuzzing + Succession + Economy Boundary/Live Checks
# ==============================================================================

func _part_a_terminal_and_economy() -> void:
	print("PART_A_START")
	var io := TerminalIO.new()
	io.color = false
	io.scripted_only = true
	io.capture = true
	var llm := LlmService.new(gd)
	var app := TerminalApp.new(gd, llm, io)
	app.store = SaveStore.new(TMP_SAVE_DIR)
	app.show_menu = false

	# Boot seeded world via TerminalApp
	app.execute("new quick LâmFuzz 3101 continue")
	if app.session == null or app.session.player == null:
		_record("A-REPL", "S1", "TerminalApp failed to boot seeded world", "session or player is null")
		return
	counters.repl_commands += 1

	# SaveStore non-ASCII slot delete bug verification (S3 from static audit)
	var non_ascii_slot := "修仙"
	var w_err: int = app.store.write(non_ascii_slot, {"ok": 1})
	var r_val: Variant = app.store.read(non_ascii_slot)
	var d_err: int = app.store.delete(non_ascii_slot)
	if w_err == OK and r_val is Dictionary and d_err != OK:
		_record("A-SaveStore", "S3", "SaveStore.delete rejects non-ASCII slot accepted by write/read",
			"write(%s)=%d read_ok=%s delete(%s)=%d (ERR_INVALID_PARAMETER)" % [
				non_ascii_slot, w_err, str(r_val is Dictionary), non_ascii_slot, d_err
			])
	# Clean it up via normalized stem
	app.store.delete(SaveStore.normalize_slot(non_ascii_slot))

	# Deterministic valid/malformed/boundary command pool
	var explain_valid := ["rate", "power", "life", "than_thuc", "khi_huyet", "linh_luc",
		"herb", "plots", "dan_doc", "mission", "breakthrough", "backlash", "refine", "upkeep", "formation"]
	var rng := RandomNumberGenerator.new()
	rng.seed = 424242

	# Mandatory targeted command coverage first (valid + malformed + boundary + unimplemented aliases)
	var fixed_cmds: Array[String] = [
		"",
		"   ",
		"# comment line should be ignored",
		"0",
		"-1",
		"999999",
		"help",
		"help nonexistent_cmd",
		"menu",
		"menu bad_arg",
		"color",
		"color bad_arg",
		"status",
		"sheet",
		"explain",
		"explain bad_stat_xyz",
		"explain -1",
		"auction",
		"auction enter bad_auc",
		"auction bid bad_auc -100",
		"pawn",
		"pawn bad_item_999",
		"barter",
		"barter bad_npc_999",
		"dao",
		"dao_do",
		"dao_do alloc -1",
		"formation",
		"formation build",
		"formation build nonexistent_form",
		"formation build -1",
		"talisman",
		"talisman nonexistent_tal",
		"talisman -99",
		"phu bad_tal",
		"work",
		"works",
		"work build",
		"work build nonexistent_work",
		"work build linh_mach invalid_el",
		"abode",
		"abode -1 -1",
		"abode abc def",
		"abode 0 0 -99",
		"abode raise",
		"abode claim",
		"abode sleep",
		"abode sleep bad_work",
		"residence",
		"residence buy -1",
		"residence rent 0",
		"residence steal 1",
		"cul 0",
		"cul -3",
		"cul abc",
		"bequan 0",
		"bequan -2",
		"bequan abc",
		"retreat",
		"retreat bad_recipe",
		"retreat preview",
		"retreat preview bad_recipe",
		"plant_plan",
		"plant_plan bad_recipe",
		"apply_plan bad_recipe",
		"harvest -1",
		"harvest abc",
		"harvest 9999",
		"plant bad_seed",
		"use bad_item",
		"equip bad_item",
		"equip bad_item bad_slot",
		"unequip bad_item",
		"nurture bad_item",
		"learn bad_item",
		"blink bad_item",
		"tech",
		"slot",
		"slot clear",
		"slot clear bad_slot",
		"slot main -1",
		"slot main 999",
		"slot aux0 1",
		"slot aux99 1",
		"slot main abc",
		"refine",
		"refine bad_design",
		"refine kiem -99",
		"refine kiem abc",
		"beasts",
		"release bad_beast",
		"fightlog",
		"fightlog 0",
		"fightlog -5",
		"fightlog abc",
		"market",
		"buy bad_item",
		"sell bad_item",
		"talk bad_person hello",
		"event",
		"choose",
		"choose 0",
		"choose -1",
		"choose 999",
		"choose abc",
		"mercy",
		"mercy bad_choice",
		"look",
		"map",
		"continent",
		"continent bad_region",
		"continent place bad_place",
		"rankings",
		"rankings 99",
		"rankings bad",
		"sect",
		"join bad_sect",
		"promote",
		"leave",
		"leave desert",
		"teleport",
		"teleport bad_city",
		"go bad_place",
		"travel bad_place fly",
		"craft bad_recipe",
		"search",
		"clues",
		"news -1",
		"news abc",
		"news 0",
		"legends -1",
		"legends abc",
		"legends 0",
		"db",
		"db stats",
		"db people bad_filter",
		"db sects",
		"db places",
		"db items",
		"db events",
		"db show",
		"db show bad_id",
		"db unknown_sub",
		"person",
		"person bad_id",
		"tree",
		"tree map",
		"tree map all",
		"tree targets",
		"tree start bad_el",
		"tree start kim",
		"tree node",
		"tree node -1",
		"tree node 999999",
		"tree node abc",
		"tree alloc -5",
		"tree alloc abc",
		"tree go -1",
		"tree go 999999",
		"tree bad_sub",
		"buildgen bad_arch",
		"buildgen kiem_tu -1",
		"buildgen kiem_tu 99",
		"buildgen kiem_tu abc",
		"debug",
		"debug bad_sub",
		"debug templates",
		"debug tuvi nan",
		"debug lt abc",
		"debug herb bad_herb abc",
		"debug material bad_mat 0",
		"debug tp abc",
		"debug heal",
		"debug item bad_kind",
		"debug item artifact abc",
		"debug item named nonexistent_unique",
		"codex",
		"codex bad_book",
		"achievements",
		"tribulation",
		"tribulation preview",
		"tribulation result",
		"tribulation reward 0",
		"tribulation reward -1",
		"tribulation reward abc",
		"tribulation bad_sub",
		"succession",
		"heir",
		"heir bad_heir",
		"rebirth bad_opt",
		"end_playthrough",
		"llm",
		"llm bad_opt",
		"save fuzz_slot_a",
		"saves",
		"load nonexistent_slot_999",
		"save .",
		"save ..",
		"load .",
		"load fuzz_slot_a",
	]

	for ek in explain_valid:
		fixed_cmds.append("explain " + ek)

	for cmd in fixed_cmds:
		_exec_terminal_checked(app, cmd)

	# Randomized REPL fuzz loop up to REPL_FUZZ_COUNT+
	while counters.repl_commands < REPL_FUZZ_COUNT:
		var s: GameSession = app.session
		if s == null or s.player == null:
			_record("A-REPL", "S1", "Session/player became null during REPL fuzz", "cmd_count=%d" % counters.repl_commands)
			break
		if s.has_pending_event():
			var n_ch: int = maxi(1, Array(s.pending_event.get("choices", [])).size())
			var ch_pick: int = rng.randi_range(0, n_ch + 2)
			_exec_terminal_checked(app, "choose %d" % ch_pick)
			continue
		if s.has_pending_mercy():
			_exec_terminal_checked(app, ["mercy spare", "mercy kill", "mercy bad"][rng.randi_range(0, 2)])
			continue

		var roll: int = rng.randi_range(0, 19)
		var cmd: String = ""
		match roll:
			0:
				cmd = "cul %d" % [1, 2, -1, 0][rng.randi_range(0, 3)]
			1:
				cmd = "explore"
			2:
				var here: Dictionary = s.db.get_record("places", s.player.location_id)
				var links: Array = Array(here.get("links", []))
				if not links.is_empty() and rng.randf() < 0.7:
					var to_id: String = str((links[rng.randi_range(0, links.size() - 1)] as Dictionary).get("to", ""))
					cmd = "go %s" % to_id
				else:
					cmd = "go bad_dest_%d" % rng.randi_range(1, 99)
			3:
				cmd = "explain %s" % (explain_valid[rng.randi_range(0, explain_valid.size() - 1)] if rng.randf() < 0.7 else "bad_%d" % rng.randi_range(1, 9))
			4:
				var fids: Array = s.formations.config().get("formations", []).map(func(f): return str(f.id))
				cmd = "formation build %s" % (fids[rng.randi_range(0, fids.size() - 1)] if not fids.is_empty() and rng.randf() < 0.6 else "bad_form")
			5:
				var tids: Array = s.talismans.config().get("talismans", []).map(func(t): return str(t.id))
				cmd = "talisman %s" % (tids[rng.randi_range(0, tids.size() - 1)] if not tids.is_empty() and rng.randf() < 0.6 else "bad_tal")
			6:
				var fr: Array = s.tree.frontier(s.player, gd)
				if not fr.is_empty() and rng.randf() < 0.6:
					cmd = "tree alloc %s" % str(fr[rng.randi_range(0, fr.size() - 1)])
				else:
					cmd = ["tree node -9", "tree alloc 999999", "tree go -1", "tree", "dao", "dao_do"][rng.randi_range(0, 5)]
			7:
				cmd = ["work", "work build linh_mach", "work build bad", "abode", "abode claim", "abode raise"][rng.randi_range(0, 5)]
			8:
				cmd = ["auction", "pawn", "barter", "market", "buy bad", "sell bad"][rng.randi_range(0, 5)]
			9:
				cmd = ["save fuzz_slot_b", "load fuzz_slot_b", "load bad_slot", "saves"][rng.randi_range(0, 3)]
			10:
				cmd = ["debug lt 200", "debug tp 2", "debug heal", "debug tuvi 10", "debug bad"][rng.randi_range(0, 4)]
			11:
				cmd = "mission"
			12:
				cmd = "search"
			13:
				cmd = ["sect", "join bad", "promote", "rankings", "rankings 0"][rng.randi_range(0, 4)]
			14:
				cmd = ["inv", "field", "recipes", "tech", "beasts", "chronicle"][rng.randi_range(0, 5)]
			15:
				cmd = ["db stats", "db items", "db events", "db show %s" % s.player.id][rng.randi_range(0, 3)]
			16:
				cmd = ["slot main 1", "slot aux1 1", "slot clear aux1", "slot bad"][rng.randi_range(0, 3)]
			17:
				cmd = ["refine bad", "craft bad", "harvest all", "harvest -2"][rng.randi_range(0, 3)]
			18:
				cmd = ["succession", "heir bad", "rebirth bad", "tribulation"][rng.randi_range(0, 3)]
			_:
				cmd = str(rng.randi_range(-3, 50))
		_exec_terminal_checked(app, cmd)

	# Verify save/load state consistency via TerminalApp
	app.execute("save fuzz_verify_slot")
	counters.repl_commands += 1
	var snap_before: Dictionary = app.session.to_dict(true)
	var lt_before: int = app.session.player.linh_thach
	app.execute("load fuzz_verify_slot")
	counters.repl_commands += 1
	var snap_after: Dictionary = app.session.to_dict(true)
	var lt_after: int = app.session.player.linh_thach
	if int(snap_before.get("year", -1)) != int(snap_after.get("year", -2)) \
			or int(snap_before.get("season", -1)) != int(snap_after.get("season", -2)) \
			or str(snap_before.get("player_id", "")) != str(snap_after.get("player_id", "")) \
			or lt_before != lt_after:
		_record("A-REPL", "S2", "TerminalApp save/load mismatch",
			"year=(%s,%s) season=(%s,%s) lt=(%d,%d)" % [
				str(snap_before.get("year", -1)), str(snap_after.get("year", -2)),
				str(snap_before.get("season", -1)), str(snap_after.get("season", -2)),
				lt_before, lt_after,
			])

	# Succession lifecycle test via TerminalApp
	var app2 := TerminalApp.new(gd, LlmService.new(gd), io)
	app2.store = app.store
	app2.show_menu = false
	app2.execute("new quick KếThừa 3102 continue")
	counters.repl_commands += 1
	var guard_iters: int = 0
	while app2.session != null and app2.session.player != null \
			and app2.session.playthrough_status == KarmicRules.STATUS_ACTIVE and guard_iters < 30:
		if app2.session.has_pending_event():
			app2.execute("choose 1")
		elif app2.session.has_pending_mercy():
			app2.execute("mercy spare")
		else:
			app2.execute("bequan 10")
		counters.repl_commands += 1
		guard_iters += 1
	if app2.session != null and app2.session.playthrough_status == KarmicRules.STATUS_SUCCESSION:
		_exec_terminal_checked(app2, "succession")
		_exec_terminal_checked(app2, "cul 1") # blocked in succession
		_exec_terminal_checked(app2, "heir nonexistent_heir")
		_exec_terminal_checked(app2, "rebirth invalid_opt")
		_exec_terminal_checked(app2, "rebirth tan_tu")
		if app2.session.playthrough_status != KarmicRules.STATUS_ACTIVE or not app2.session.player.alive:
			_record("A-Succession", "S2", "TerminalApp rebirth did not restore active playthrough",
				"status=%s alive=%s" % [app2.session.playthrough_status, str(app2.session.player.alive)])
	else:
		print("PART_A_SUCCESSION_NOTE status=%s after %d iters" % [
			str(app2.session.playthrough_status if app2.session != null else "null"), guard_iters
		])

	if app2.session != null:
		app2.session.shutdown()

	# Economy (MarketAuctions / MarketPavilion / MarketBarter) boundary + live flow checks
	_test_economy_boundaries_and_flow(app.session)

	if app.session != null:
		app.session.shutdown()
	print("PART_A_DONE repl_commands=%d economy_checks=%d" % [counters.repl_commands, counters.economy_checks])


func _exec_terminal_checked(app: TerminalApp, cmd: String) -> void:
	app.execute(cmd)
	counters.repl_commands += 1
	if app.session == null or app.session.player == null:
		counters.repl_exceptions_or_nulls += 1
		_record("A-REPL", "S1", "Null session/player after command", "cmd='%s'" % cmd)
		return
	var p: Character = app.session.player
	if is_nan(p.tu_vi) or is_inf(p.tu_vi) or is_nan(p.age) or is_inf(p.age) or is_nan(p.vitality) or is_inf(p.vitality):
		counters.repl_exceptions_or_nulls += 1
		_record("A-REPL", "S1", "NaN/Inf character stat after command", "cmd='%s' tu_vi=%s age=%s" % [cmd, str(p.tu_vi), str(p.age)])
	if p.linh_thach < 0:
		counters.repl_exceptions_or_nulls += 1
		_record("A-REPL", "S2", "Negative player linh_thach after command", "cmd='%s' lt=%d" % [cmd, p.linh_thach])


func _test_economy_boundaries_and_flow(s: GameSession) -> void:
	if s == null or s.player == null:
		return
	# Clear any pending event/mercy so economy guards test real method logic
	while s.has_pending_event():
		s.choose(0)
	while s.has_pending_mercy():
		s.choose_mercy(false)

	var boundary_calls: Array = [
		["pawn_empty", s.pawn_item("")],
		["pawn_bad", s.pawn_item("no_such_item_xyz")],
		["showcase_empty", s.buy_showcase("")],
		["showcase_bad", s.buy_showcase("no_such_showcase_xyz")],
		["barter_bad_npc", s.commit_barter("no_such_npc", [], [])],
		["barter_neg_boot", s.commit_barter("no_such_npc", [], [], "player", -500)],
		["consign_bad_auc", s.consign_auction_item("no_such_auc", "no_such_item", -10)],
		["cancel_consign_bad", s.cancel_auction_consignment("no_such_auc", "no_such_item")],
		["auc_enter_bad", s.auction_enter("no_such_auc")],
		["auc_bid_bad", s.auction_bid("no_such_auc", -100)],
		["auc_pass_bad", s.auction_pass("no_such_auc")],
		["auc_leave_bad", s.auction_leave("no_such_auc")],
		["claim_bad_place", s.collect_claim_box("no_such_place", ["bad_item"])],
	]
	for bc in boundary_calls:
		counters.economy_checks += 1
		var res: Dictionary = bc[1]
		if bool(res.get("ok", false)):
			_record("A-Economy", "S2", "Boundary economy call unexpectedly succeeded", "%s -> %s" % [bc[0], str(res)])

	# Direct static boundary calls on MarketPavilion / MarketAuctions
	counters.economy_checks += 1
	var q_bad: Dictionary = MarketPavilion.pawn_quote(gd, s.db, s.player, "", "")
	if bool(q_bad.get("ok", false)):
		_record("A-Economy", "S2", "MarketPavilion.pawn_quote accepted empty place/item", str(q_bad))

	counters.economy_checks += 1
	var c_null: Dictionary = MarketAuctions.consign_item(null, null, null, "", "", "", -1, 0, 0)
	if bool(c_null.get("ok", false)):
		_record("A-Economy", "S2", "MarketAuctions.consign_item accepted null args", str(c_null))

	counters.economy_checks += 1
	var bid_null: Dictionary = MarketAuctions.auction_bid(null, null, null, null, "", -1, 0)
	if bool(bid_null.get("ok", false)):
		_record("A-Economy", "S2", "MarketAuctions.auction_bid accepted null args", str(bid_null))

	# Live auction lifecycle check: find an announced auction, travel/move to its place, test invalid reserve + enter/bid/pass/leave
	var auc_rec: Dictionary = {}
	for a in s.db.all(MarketAuctions.TABLE):
		if str(a.get("status", "")) == "announced":
			auc_rec = a
			break
	if auc_rec.is_empty():
		for _i in 8:
			if s.has_pending_event():
				s.choose(0)
			if s.has_pending_mercy():
				s.choose_mercy(false)
			s.closed_door(1)
			for a2 in s.db.all(MarketAuctions.TABLE):
				if str(a2.get("status", "")) == "announced":
					auc_rec = a2
					break
			if not auc_rec.is_empty():
				break

	if not auc_rec.is_empty():
		var auc_id: String = str(auc_rec.id)
		var auc_pid: String = str(auc_rec.place_id)
		s.player.location_id = auc_pid
		s.player.linh_thach += 10000
		s.sync_player()

		# Give player a T2 artifact for pawn + consign boundary checks
		var art_t2: Dictionary = s.items.artifact(s.rng, 2, 2)
		art_t2["owner_id"] = s.player.id
		var art_id: String = s.db.add("items", art_t2)

		counters.economy_checks += 1
		var neg_res: Dictionary = s.consign_auction_item(auc_id, art_id, -1)
		if bool(neg_res.get("ok", false)):
			_record("A-Economy", "S2", "consign_auction_item accepted negative reserve", str(neg_res))

		counters.economy_checks += 1
		var v_app: int = MarketAppraisal.v_appraised(gd, s.db.get_record("items", art_id))
		var min_fee: int = MarketAuctions.listing_fee_of(gd, v_app)
		var consign_ok: Dictionary = s.consign_auction_item(auc_id, art_id, maxi(min_fee, v_app))
		if bool(consign_ok.get("ok", false)):
			var cancel_ok: Dictionary = s.cancel_auction_consignment(auc_id, str(consign_ok.get("item_id", art_id)))
			if not bool(cancel_ok.get("ok", false)):
				_record("A-Economy", "S2", "cancel_auction_consignment failed for valid lot", str(cancel_ok))

		# Advance until auction opens
		var fire_s: int = int(auc_rec.get("fire_season", s.season_index() + 4))
		while s.season_index() < fire_s and s.player.alive:
			if s.has_pending_event():
				s.choose(0)
			if s.has_pending_mercy():
				s.choose_mercy(false)
			s.cultivate(1)
		var auc_now: Dictionary = s.db.get_record(MarketAuctions.TABLE, auc_id)
		if str(auc_now.get("status", "")) == "open" and s.player.alive:
			s.player.location_id = auc_pid
			s.sync_player()
			counters.economy_checks += 1
			var ent: Dictionary = s.auction_enter(auc_id)
			if bool(ent.get("ok", false)):
				counters.economy_checks += 1
				var bad_bid: Dictionary = s.auction_bid(auc_id, 0)
				if bool(bad_bid.get("ok", false)):
					_record("A-Economy", "S2", "auction_bid accepted 0 bid", str(bad_bid))
				counters.economy_checks += 1
				var _pass_r: Dictionary = s.auction_pass(auc_id)
				counters.economy_checks += 1
				var _leave_r: Dictionary = s.auction_leave(auc_id)
		# Verify MoneyLedger conservation
		var ml := MoneyLedger.new(s.db, s.player)
		var gap: float = absf(ml.money_in_world() - ml.expected_total()) if ml.has_method("expected_total") else 0.0
		if gap > 1e-2:
			_record("A-Economy", "S2", "MoneyLedger conservation drift after economy fuzz", "gap=%.4f" % gap)


# ==============================================================================
# PART B: Native fight_core Boundary, S1/S2/S4 Repros, & 25-Build Parity
# ==============================================================================

func _defaults() -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DEFAULTS_PATH))
	return parsed if parsed is Dictionary else {}


func _dummy(fields: Dictionary = {}, arts: Array = []) -> Dictionary:
	var d: Dictionary = _defaults()
	var build: Dictionary = (d.build as Dictionary).duplicate(true)
	build.crit = 0.0
	build.merge(fields, true)
	var list: Array = []
	for a in arts:
		var art: Dictionary = (d.art as Dictionary).duplicate(true)
		art.merge(a, true)
		list.append(art)
	build.arts = list
	return build


func _part_b_fight_core() -> void:
	print("PART_B_START")
	var k := CombatConstants.from_game_data(gd)
	var core: Object = FightBackend.get_core()
	var nk: RefCounted = NativeFightPack.pack_constants_cached(core, k)
	var has_probe: bool = FightProbeAdapter.is_available()
	print("PART_B_INFO native_available=%s probe_available=%s" % [str(FightBackend.is_native_available()), str(has_probe)])

	# 1. FightBackend / FightCore boundary checks
	var fb_null := FightBackend.run(null, null, k, 1)
	if fb_null != null:
		_record("B-FightBoundary", "S2", "FightBackend.run accepted null profiles", "non-null returned")
	var cb_errs: Array = []
	var cb_empty := FightBackend.compile_build_file(gd, {}, cb_errs)
	if cb_empty != null or cb_errs.is_empty():
		_record("B-FightBoundary", "S3", "compile_build_file accepted empty build", "errs=%s" % str(cb_errs))
	var cb_bad_realm_errs: Array = []
	var _cb_bad_r := FightBackend.compile_build_file(gd, {"name": "bad", "realm": -1, "layers": [100, 100, 100, 100, 100], "n_body": 1.0, "n_qi": 1.0}, cb_bad_realm_errs)
	if cb_bad_realm_errs.is_empty():
		_record("B-FightBoundary", "S3", "compile_build_file did not reject realm=-1", "no error returned")
	var pb_mismatch := FightBackend.run_pairs_batch([null], [], PackedInt64Array([1]), PackedByteArray([1]), k)
	if not pb_mismatch.is_empty():
		_record("B-FightBoundary", "S2", "run_pairs_batch did not reject length mismatch", str(pb_mismatch))
	var mb_mismatch := FightBackend.run_mirrors_batch([null], [], PackedInt64Array([1]), PackedByteArray([0]), k)
	if not mb_mismatch.is_empty():
		_record("B-FightBoundary", "S2", "run_mirrors_batch did not reject length mismatch", str(mb_mismatch))

	# 2. S4 #9 Repro: compile_build_file no_ward subtracts xres after clamping reserved to file_reserved_cap
	var lib: Dictionary = gd.file("combat_library")
	var art_ids: Array = (lib.get("arts", {}) as Dictionary).keys()
	art_ids.sort()
	var item_ids: Array = (lib.get("items", {}) as Dictionary).keys()
	item_ids.sort()
	# Find an item with extra ward (WM_RESERVED)
	var xres_item: String = ""
	for iid in item_ids:
		var it_rec: Dictionary = lib.items[iid]
		for w in Array(it_rec.get("wards", [])):
			if w is Dictionary and str((w as Dictionary).get("model", "")) == "reserved":
				xres_item = str(iid)
				break
		if xres_item != "":
			break
	if xres_item != "":
		var bf_noward := {
			"name": "no_ward_xres_test",
			"realm": 2,
			"layers": [100.0, 100.0, 0.0, 100.0, 100.0],
			"n_body": 1.0,
			"n_qi": 1.0,
			"ward": {"ws_base": 1.0, "we": 1.0, "layers": [100.0, 100.0, 100.0, 100.0, 100.0], "block": 0.0, "payload": 0.5, "drain_base": 0.1},
			"arts": [],
			"items": [xres_item],
			"modifiers": [],
			"purity": {"fire": 30.0},
			"reserved": 0.80,
			"no_ward": true,
		}
		var bfc := BuildFileCompiler.new(gd)
		var gd_compiled: Dictionary = bfc.compile(bf_noward)
		var xres_val: float = bfc._xres
		var gd_reserved: float = float(gd_compiled.get("reserved", -1.0))
		var file_cap: float = float(lib.get("constants", {}).get("file_reserved_cap", 0.90))
		var expected_reserved: float = minf(file_cap, 0.80)
		counters.fight_repro_checks += 1
		if xres_val > 0.0 and gd_reserved < expected_reserved - 1e-6:
			_record("B-FightS4", "S4", "compile_build_file no_ward under-counts reserved when st.reserved + xres > file_reserved_cap",
				"item=%s xres=%.3f cap=%.3f expected=%.3f got=%.3f" % [xres_item, xres_val, file_cap, expected_reserved, gd_reserved])

	# 3. S2 #3 Repro via FightProbeAdapter: move_own_debuffs drops by_dtype and each on merge
	if has_probe:
		var SA := FightProbeAdapter.SIDE_A
		var SB := FightProbeAdapter.SIDE_B

		# 3a) by_dtype on sundered
		var pr_s := _load_pair_raw(_dummy(), _dummy(), k, "repro_move_sundered")
		if pr_s.size() == 2:
			var fp_s := FightProbeAdapter.create(pr_s[0], pr_s[1], k, 3, Fight.Order.FIXED, {}, false)
			var spec_a := StatusSpec.new()
			spec_a.id = "sundered"
			spec_a.stacks = 2.0
			spec_a.chance = 1.0
			spec_a.extra = {"dtype": "fire", "dur": 6.0}
			var spec_b := StatusSpec.new()
			spec_b.id = "sundered"
			spec_b.stacks = 1.0
			spec_b.chance = 1.0
			spec_b.extra = {"dtype": "phys", "dur": 6.0}
			fp_s.apply_status_spec(SB, SA, spec_a)
			fp_s.apply_status_spec(SA, SB, spec_b)
			fp_s.set_qi(SA, fp_s.get_qi_max(SA))
			fp_s.move_own_debuffs(SA, 0.001)
			var st_after_move: float = fp_s.get_status_stacks(SB, "sundered")
			fp_s.set_t(1000)
			fp_s.pulse(SB)
			var st_after_pulse: float = fp_s.get_status_stacks(SB, "sundered")
			counters.fight_repro_checks += 1
			if absf(st_after_move - 3.0) < 1e-6 and st_after_pulse < 2.9:
				_record("B-FightS2", "S2", "Fight::move_own_debuffs drops by_dtype on merge (sundered)",
					"after_move=%.2f -> after_pulse(t=1000)=%.2f (expected 3.00)" % [st_after_move, st_after_pulse])

		# 3b) each (stack_timers) on drunk
		var pr_d := _load_pair_raw(_dummy(), _dummy(), k, "repro_move_drunk")
		if pr_d.size() == 2:
			var fp_d := FightProbeAdapter.create(pr_d[0], pr_d[1], k, 3, Fight.Order.FIXED, {}, false)
			var spec_da := StatusSpec.new()
			spec_da.id = "drunk"
			spec_da.stacks = 2.0
			spec_da.chance = 1.0
			spec_da.extra = {"dur": 6.0}
			var spec_db := StatusSpec.new()
			spec_db.id = "drunk"
			spec_db.stacks = 1.0
			spec_db.chance = 1.0
			spec_db.extra = {"dur": 6.0}
			fp_d.apply_status_spec(SB, SA, spec_da)
			fp_d.apply_status_spec(SA, SB, spec_db)
			fp_d.set_qi(SA, fp_d.get_qi_max(SA))
			fp_d.move_own_debuffs(SA, 0.001)
			var dr_after_move: float = fp_d.get_status_stacks(SB, "drunk")
			fp_d.set_t(1000)
			fp_d.pulse(SB)
			var dr_after_pulse: float = fp_d.get_status_stacks(SB, "drunk")
			counters.fight_repro_checks += 1
			if absf(dr_after_move - 3.0) < 1e-6 and dr_after_pulse < 2.9:
				_record("B-FightS2", "S2", "Fight::move_own_debuffs drops each (stack_timers) on merge (drunk)",
					"after_move=%.2f -> after_pulse(t=1000)=%.2f (expected 3.00)" % [dr_after_move, dr_after_pulse])

		# 4. S1 #2 safe slot-loop repro: V_SWAP_LOADOUT on art_fired when alt_arts has more slots than main
		var swap_loop_fx := [{"id": "sw_af", "on": "art_fired", "limit": {"per_fight": 1}, "do": [
			{"swap_loadout": {"min_cd": 1.0}},
		]}]
		var alt0: Dictionary = _dummy({}, [{"name": "alt0", "c": 1.0, "cost": 0.02, "cd": 2.0}]).arts[0] as Dictionary
		var alt1: Dictionary = _dummy({}, [{"name": "alt1", "c": 1.0, "cost": 0.02, "cd": 2.0}]).arts[0] as Dictionary
		var a_sw := _dummy({"effects": swap_loop_fx, "alt_arts": [alt0, alt1]}, [{"name": "main0", "c": 1.0, "cost": 0.02, "cd": 2.0}])
		var pr_sw := _load_pair_raw(a_sw, _dummy(), k, "repro_swap_loop")
		if pr_sw.size() == 2:
			var fp_sw := FightProbeAdapter.create(pr_sw[0], pr_sw[1], k, 3, Fight.Order.FIXED, {}, true)
			fp_sw.set_art_ready(SA, 0, 1000)
			fp_sw.set_basic_ready(SA, 99999)
			fp_sw.set_t(1000)
			fp_sw.act(SA)
			counters.fight_repro_checks += 1
			var using_alt: bool = bool(fp_sw.get_side_field(SA, "using_alt_loadout"))
			var art_ids_now: PackedStringArray = fp_sw.get_side_field(SA, "art_ids")
			print("PART_B_SWAP_CHECK using_alt=%s art_ids=%s fired=%s" % [
				str(using_alt), str(art_ids_now), str(fp_sw.get_side_field(SA, "fired"))
			])

		# 5. Safe EV_SHIELD_BROKEN + talisman_ward_s check (non-reentrant counter to verify event fires mid-break)
		var tal_art := {"name": "tal_ward", "c": 0.0, "cost": 0.01, "cd": 2.0,
			"is_talisman": true, "talisman_ward_s": 50.0, "talisman_ward_dur": 10.0}
		var sb_fx := [{"id": "sb_cnt", "on": "shield_broken", "do": [{"counter": {"id": "brk_cnt", "add": 1}}]}]
		var b_tal := _dummy({"ward_pts": 0.0, "block": 0.0, "effects": sb_fx, "counters": [{"id": "brk_cnt"}]}, [tal_art])
		var pr_sb := _load_pair_raw(_dummy(), b_tal, k, "repro_shield_broken")
		if pr_sb.size() == 2:
			var fp_sb := FightProbeAdapter.create(pr_sb[0], pr_sb[1], k, 3, Fight.Order.FIXED, {}, false)
			fp_sb.set_art_ready(SB, 0, 1000)
			fp_sb.set_basic_ready(SB, 99999)
			fp_sb.set_t(1000)
			fp_sb.act(SB)
			fp_sb.defend(SA, SB, 200.0, "phys", -1, false)
			counters.fight_repro_checks += 1
			var brk_val: float = fp_sb.get_counter(SB, "brk_cnt")
			if absf(brk_val - 1.0) > 1e-6:
				_record("B-FightS1", "S2", "EV_SHIELD_BROKEN did not fire on talisman shield break", "brk_cnt=%.2f" % brk_val)

	# 6. Randomized 25-build GDScript (BuildFileCompiler+FighterProfileLoader) vs Native (FightCore.compile_build_file) parity
	var typ_list: Array = gd.file("combat_library").get("typical", [])
	var lib_arts_d: Dictionary = lib.get("arts", {})
	var pure_art_ids: Array = []
	for aid in art_ids:
		var ar: Dictionary = lib_arts_d[aid]
		var req: Dictionary = ar.get("requires", {})
		if req.is_empty():
			pure_art_ids.append(str(aid))
	var pure_item_ids: Array = []
	for iid in item_ids:
		var it_d: Dictionary = lib.items[iid]
		if it_d.get("requires", {}).is_empty():
			pure_item_ids.append(str(iid))

	var rng_b := RandomNumberGenerator.new()
	rng_b.seed = 778899
	var build_files: Array = []
	var els := ["fire", "water", "earth", "metal", "wood"]
	for i in PARITY_COUNT:
		var realm: int = i % 5
		var base_bf: Dictionary = (typ_list[realm] as Dictionary).duplicate(true) if realm < typ_list.size() else {}
		base_bf["name"] = "rand_bf_%02d" % i
		base_bf["realm"] = realm
		base_bf["n_body"] = snappedf(rng_b.randf_range(0.7, 1.8), 0.01)
		base_bf["n_qi"] = snappedf(rng_b.randf_range(0.7, 1.8), 0.01)
		base_bf["purity"] = {
			els[i % 5]: snappedf(rng_b.randf_range(20.0, 90.0), 1.0),
			els[(i + 2) % 5]: snappedf(rng_b.randf_range(10.0, 60.0), 1.0),
		}
		var n_arts: int = rng_b.randi_range(1, 3)
		var picked_arts: Array = []
		var seen_a: Dictionary = {}
		for _a in n_arts:
			if pure_art_ids.is_empty():
				break
			var aid2: String = str(pure_art_ids[rng_b.randi_range(0, pure_art_ids.size() - 1)])
			if not seen_a.has(aid2):
				seen_a[aid2] = true
				picked_arts.append({"lib": aid2})
		if not picked_arts.is_empty():
			base_bf["arts"] = picked_arts
		var picked_items: Array = []
		if not pure_item_ids.is_empty() and rng_b.randf() < 0.7:
			picked_items.append(str(pure_item_ids[rng_b.randi_range(0, pure_item_ids.size() - 1)]))
		base_bf["items"] = picked_items
		base_bf["modifiers"] = [
			{"key": "attack_pct", "value": snappedf(rng_b.randf_range(-10.0, 40.0), 1.0)},
			{"key": "defense_pct", "value": snappedf(rng_b.randf_range(0.0, 35.0), 1.0)},
			{"key": "crit_chance_pct", "value": snappedf(rng_b.randf_range(0.0, 20.0), 1.0)},
		]
		build_files.append(base_bf)

	for i in PARITY_COUNT:
		var bf_a: Dictionary = build_files[i]
		var bf_b: Dictionary = build_files[(i + 1) % PARITY_COUNT]
		var rep_a: Array = []
		var err_a: Array = []
		var rep_b: Array = []
		var err_b: Array = []
		var fp_a: FighterProfile = FighterCompiler.from_build_file(bf_a, gd, rep_a, err_a)
		var fp_b: FighterProfile = FighterCompiler.from_build_file(bf_b, gd, rep_b, err_b)

		var nat_err_a: Array = []
		var nat_err_b: Array = []
		var np_a: RefCounted = FightBackend.compile_build_file(gd, bf_a, nat_err_a)
		var np_b: RefCounted = FightBackend.compile_build_file(gd, bf_b, nat_err_b)

		counters.fight_parity_pairs += 1
		if fp_a == null or fp_b == null or np_a == null or np_b == null:
			counters.fight_parity_mismatches += 1
			_record("B-FightParity", "S2", "Compile path divergence on randomized build #%d" % i,
				"gd_err=%s nat_err=%s" % [str(err_a + err_b), str(nat_err_a + nat_err_b)])
			continue

		var f_seed: int = 9001 + i * 17
		var res_gd: FightResult = FightBackend.run(fp_a, fp_b, k, f_seed, Fight.Order.FIXED, {}, true)
		var raw_nat: Dictionary = FightBackend.run_native_handles(np_a, np_b, nk, f_seed, Fight.Order.FIXED, {}, true)
		var res_nat: FightResult = NativeFightUnpack.to_fight_result(raw_nat, null, null)

		if res_gd == null or res_nat == null:
			counters.fight_parity_mismatches += 1
			_record("B-FightParity", "S1", "Fight execution returned null on pair #%d" % i, str(raw_nat.get("error", "")))
			continue

		if res_gd.win_code() != res_nat.win_code() or res_gd.t_ms != res_nat.t_ms \
				or absf(res_gd.a_end.health - res_nat.a_end.health) > 1e-4 \
				or absf(res_gd.b_end.health - res_nat.b_end.health) > 1e-4 \
				or absf(res_gd.a_end.linh_luc - res_nat.a_end.linh_luc) > 1e-4 \
				or absf(res_gd.b_end.linh_luc - res_nat.b_end.linh_luc) > 1e-4 \
				or res_gd.log_rows.size() != res_nat.log_rows.size():
			counters.fight_parity_mismatches += 1
			_record("B-FightParity", "S2", "GDScript vs Native build-compiler fight divergence on pair #%d" % i,
				"win=(%s vs %s) t=(%d vs %d) hpA=(%.4f vs %.4f) hpB=(%.4f vs %.4f) llA=(%.4f vs %.4f) logs=(%d vs %d)" % [
					res_gd.win_code(), res_nat.win_code(), res_gd.t_ms, res_nat.t_ms,
					res_gd.a_end.health, res_nat.a_end.health,
					res_gd.b_end.health, res_nat.b_end.health,
					res_gd.a_end.linh_luc, res_nat.a_end.linh_luc,
					res_gd.log_rows.size(), res_nat.log_rows.size(),
				])

		# Determinism check (repeat run on native handles)
		var raw_nat2: Dictionary = FightBackend.run_native_handles(np_a, np_b, nk, f_seed, Fight.Order.FIXED, {}, false)
		var res_nat2: FightResult = NativeFightUnpack.to_fight_result(raw_nat2, null, null)
		if res_nat2 == null or res_nat2.t_ms != res_nat.t_ms or res_nat2.win_code() != res_nat.win_code():
			_record("B-FightParity", "S1", "Non-deterministic repeat run on pair #%d" % i, "t1=%d t2=%s" % [res_nat.t_ms, str(res_nat2.t_ms if res_nat2 != null else -1)])

	print("PART_B_DONE parity=%d/%d repros=%d" % [
		int(counters.fight_parity_pairs) - int(counters.fight_parity_mismatches),
		int(counters.fight_parity_pairs),
		int(counters.fight_repro_checks),
	])


func _load_pair_raw(a_build: Dictionary, b_build: Dictionary, k: CombatConstants, label: String) -> Array:
	var loader := FighterProfileLoader.new(k)
	var pa: FighterProfile = loader.from_sim_build(a_build, label + ".a")
	var pb: FighterProfile = loader.from_sim_build(b_build, label + ".b")
	if not loader.errors.is_empty() or pa == null or pb == null:
		return []
	return [pa, pb]


# ==============================================================================
# PART C: NativeWorldGeo / WorldSimCore / NativeDaoDoTree Boundary + Repros
# ==============================================================================

func _part_c_world_native_and_repros() -> void:
	print("PART_C_START")
	var geo: RefCounted = WorldSimBackend.new_geo()
	var wcore: RefCounted = WorldSimBackend.get_core()
	var nddt: RefCounted = WorldSimBackend.new_dao_do_tree()
	print("PART_C_INFO world_native=%s ddt_native=%s" % [str(WorldSimBackend.is_native_available()), str(WorldSimBackend.is_native_dao_do_tree_available())])

	if geo != null:
		# 1. Safe negative & mismatch boundary checks on NativeWorldGeo
		var b_empty: bool = bool(geo.call(&"bake", {}))
		counters.world_boundary_checks += 1
		if not b_empty:
			var _e1: String = str(geo.call(&"get_error"))

		# Note: n_provs=-1 triggers an unhandled std::length_error at world_sim_core.cpp:223
		# (prov_hash_prefix.assign(size_t(n_provs)) runs before line 307's n_provs < 0 check);
		# test safe negative dimensions (n_settled/n_wild/n_regs/n_goods/n_cls) that reach line 307.
		for neg_key in ["n_settled", "n_wild", "n_regs", "n_goods", "n_cls"]:
			var b_neg: bool = bool(geo.call(&"bake", {"n_provs": 0, neg_key: -1}))
			counters.world_boundary_checks += 1
			if b_neg:
				_record("C-WorldGeo", "S2", "NativeWorldGeo.bake accepted %s=-1" % neg_key, "returned true")

		var b_mismatch_set: bool = bool(geo.call(&"bake", {
			"n_provs": 1, "n_settled": 1, "n_wild": 0, "n_regs": 1, "n_goods": 1, "n_cls": 1,
			"prov_is_settled": PackedByteArray([1]),
			"gi_to_ci": PackedInt32Array([0]),
			"cls_kind": PackedInt32Array([0]),
			"set_pidx": PackedInt32Array([]), # mismatched size 0 vs 1
		}))
		counters.world_boundary_checks += 1
		if b_mismatch_set:
			_record("C-WorldGeo", "S2", "NativeWorldGeo.bake accepted mismatched set_pidx", "returned true")

		# S3 #6 Repro: negative n_terrs / n_res accepted without error
		var b_neg_tr: bool = bool(geo.call(&"bake", {
			"n_provs": 1, "n_settled": 1, "n_wild": 0, "n_regs": 1, "n_terrs": -1, "n_goods": 1, "n_cls": 1, "n_res": -1,
			"prov_is_settled": PackedByteArray([1]),
			"gi_to_ci": PackedInt32Array([0]),
			"cls_kind": PackedInt32Array([0]),
			"set_pidx": PackedInt32Array([0]), "set_ridx": PackedInt32Array([0]),
			"set_base_slots": PackedInt32Array([1]), "set_land_infra": PackedFloat64Array([1.0]),
			"wd_offsets": PackedInt32Array([0]),
		}))
		counters.world_boundary_checks += 1
		if b_neg_tr:
			_record("C-WorldGeo", "S3", "NativeWorldGeo.bake accepts negative n_terrs=-1 and n_res=-1", "bake() returned true instead of rejecting")

		# S3 #6 Repro: mismatched loc_ridx accepted without error (only call bake, do not step_map_production on corrupt loc)
		var b_loc_mis: bool = bool(geo.call(&"bake", {
			"n_provs": 1, "n_settled": 1, "n_wild": 0, "n_regs": 1, "n_terrs": 0, "n_goods": 1, "n_cls": 1, "n_res": 0,
			"prov_is_settled": PackedByteArray([1]),
			"gi_to_ci": PackedInt32Array([0]),
			"cls_kind": PackedInt32Array([0]),
			"set_pidx": PackedInt32Array([0]), "set_ridx": PackedInt32Array([0]),
			"set_base_slots": PackedInt32Array([1]), "set_land_infra": PackedFloat64Array([1.0]),
			"loc_pidx": PackedInt32Array([0]), "loc_ridx": PackedInt32Array([]),
		}))
		counters.world_boundary_checks += 1
		if b_loc_mis:
			_record("C-WorldGeo", "S3", "NativeWorldGeo.bake accepts mismatched loc_ridx (size 0 vs loc_pidx size 1)", "bake() returned true")

		# roll_province_events boundary check
		var ev_bad: PackedInt32Array = geo.call(&"roll_province_events", 0, PackedByteArray(), PackedByteArray(), PackedInt32Array(), PackedFloat64Array([0.5]), PackedByteArray())
		counters.world_boundary_checks += 1
		if not ev_bad.is_empty():
			_record("C-WorldGeo", "S2", "roll_province_events accepted mismatched ev_offsets/ev_wild_mask", str(ev_bad))

		# S2 #5 Repro: step_provinces stale cached_own_nz_gi fallback when caller passes own_flat + own_nz_offsets + empty own_nz_gi
		var geo2: RefCounted = WorldSimBackend.new_geo()
		var ok_bake2: bool = bool(geo2.call(&"bake", {
			"n_provs": 1, "n_settled": 1, "n_wild": 0, "n_regs": 1, "n_terrs": 0, "n_goods": 2, "n_cls": 2, "n_res": 0,
			"prov_is_settled": PackedByteArray([1]),
			"gi_to_ci": PackedInt32Array([0, 1]),
			"cls_kind": PackedInt32Array([0, 0]),
			"set_pidx": PackedInt32Array([0]), "set_ridx": PackedInt32Array([0]),
			"set_base_slots": PackedInt32Array([1]), "set_land_infra": PackedFloat64Array([1.0]),
			"loc_pidx": PackedInt32Array([0]), "loc_ridx": PackedInt32Array([0]),
			"o_s_val": 1.0,
			"loc_land_d": PackedFloat64Array([1.0]), "loc_s_top": PackedFloat64Array([1000.0]),
			"loc_wsum": PackedFloat64Array([1.0]), "loc_ore_gi": PackedInt32Array([0]), # produces good 0 -> cached_own_nz_gi=[0]
			"loc_split_total": PackedInt64Array([0]),
			"loc_split_offsets": PackedInt32Array([0, 0]),
			"loc_split_weights": PackedInt64Array(), "loc_split_gi": PackedInt32Array(), "loc_split_ranks": PackedInt32Array(),
		}))
		counters.world_boundary_checks += 1
		if ok_bake2:
			var mp_out: Dictionary = geo2.call(&"step_map_production", {
				"advance": false,
				"reg_pi_herb": PackedFloat64Array([1.0]),
				"reg_pi_ore": PackedFloat64Array([1.0]),
				"reg_pi_beast": PackedFloat64Array([1.0]),
				"reg_pi_spec": PackedFloat64Array([1.0]),
				"loc_pop": PackedFloat64Array([1.0]),
			})
			var base_p_params := {
				"own_flat": PackedFloat64Array([0.0, 50.0]), # good 1 has 50.0, good 0 has 0.0
				"own_nz_offsets": PackedInt32Array([0, 1]),
				"set_pop": PackedFloat64Array([1.0]),
				"set_inf_old": PackedFloat64Array([1.0]),
				"b_standing": PackedInt32Array([0]),
				"b_infra": PackedFloat64Array([0.0]),
			}
			var p_explicit := base_p_params.duplicate()
			p_explicit["own_nz_gi"] = PackedInt32Array([1])
			var out_explicit: Dictionary = geo2.call(&"step_provinces", p_explicit)

			var p_empty_gi := base_p_params.duplicate()
			p_empty_gi["own_nz_gi"] = PackedInt32Array() # empty! triggers stale cached_own_nz_gi=[0]
			var out_stale: Dictionary = geo2.call(&"step_provinces", p_empty_gi)
			var reg_exp: PackedFloat64Array = out_explicit.get("reg_acc_goods", PackedFloat64Array())
			var reg_stale: PackedFloat64Array = out_stale.get("reg_acc_goods", PackedFloat64Array())
			var nz_exp: PackedInt32Array = out_explicit.get("reg_nz_gi", PackedInt32Array())
			var nz_stale: PackedInt32Array = out_stale.get("reg_nz_gi", PackedInt32Array())
			if reg_exp.size() == 2 and reg_stale.size() == 2 and (absf(reg_exp[1] - reg_stale[1]) > 1e-3 or nz_exp != nz_stale):
				_record("C-WorldGeo", "S2", "NativeWorldGeo::step_provinces falls back to stale cached_own_nz_gi when own_nz_gi is empty",
					"cached_nz_gi=%s explicit=(reg_acc=%s nz=%s) stale=(reg_acc=%s nz=%s)" % [
						str(mp_out.get("own_nz_gi", [])), str(reg_exp), str(nz_exp), str(reg_stale), str(nz_stale)
					])

	if wcore != null:
		# Safe WorldSimCore boundary checks (avoiding R=-1 / null-CSR cases that hard-abort C++)
		var mn_bad: Dictionary = wcore.call(&"step_money_npcs", {"n_sects": -1})
		counters.world_boundary_checks += 1
		if not mn_bad.is_empty():
			_record("C-WorldSim", "S2", "step_money_npcs accepted n_sects=-1", str(mn_bad))

		var sa_zero: Dictionary = wcore.call(&"step_sect_attitudes", {"n": 0})
		counters.world_boundary_checks += 1
		if not sa_zero.is_empty():
			_record("C-WorldSim", "S2", "step_sect_attitudes accepted n=0", str(sa_zero))

		var ca_bad: Dictionary = wcore.call(&"step_cave_abode", {})
		counters.world_boundary_checks += 1
		if not ca_bad.is_empty():
			_record("C-WorldSim", "S2", "step_cave_abode accepted empty dict", str(ca_bad))

		var s2_bad: Dictionary = wcore.call(&"step_s2_people_batch", {
			"realm_lifespans": PackedFloat64Array([100.0]),
			"beast_lifespans": PackedFloat64Array(), # mismatched
			"realm_max_stages": PackedInt32Array([3]),
		})
		counters.world_boundary_checks += 1
		if not s2_bad.is_empty():
			_record("C-WorldSim", "S2", "step_s2_people_batch accepted mismatched beast_lifespans", str(s2_bad))

		var tp_bad: Dictionary = wcore.call(&"recompute_talent_place", {"r_count": -1})
		counters.world_boundary_checks += 1
		if not tp_bad.is_empty():
			_record("C-WorldSim", "S2", "recompute_talent_place accepted r_count=-1", str(tp_bad))

		var em_bad: Dictionary = wcore.call(&"step_economy_markets", {"n_markets": -1, "n_classes": 1, "n_kinds": 1, "n_goods": 1})
		counters.world_boundary_checks += 1
		if not em_bad.is_empty():
			_record("C-WorldSim", "S2", "step_economy_markets accepted n_markets=-1", str(em_bad))

		# S2 #4 safe repro: step_economy_markets silently skips crafted markets when CC>0, CK>0 and crafted arrays are missing
		var em_craft_skip: Dictionary = wcore.call(&"step_economy_markets", {
			"n_markets": 1, "n_regions": 1, "n_classes": 1, "n_kinds": 1, "n_goods": 1,
			"cls_kind": PackedInt32Array([0]),
			"good_cls": PackedInt32Array([0]),
			"good_uval": PackedFloat64Array([1.0]),
			"reg_market": PackedInt32Array([0]),
			"k_dk": PackedFloat64Array([0.1]), "k_s_cap": PackedFloat64Array([10.0]),
			"k_bmix": PackedFloat64Array([0.5]), "k_p_max": PackedFloat64Array([5.0]),
			"k_p_maxeff": PackedFloat64Array([5.0]), "k_p_min": PackedFloat64Array([0.2]),
			"k_c_ref": PackedFloat64Array([1.0]), "k_eps": PackedFloat64Array([0.5]),
			"k_delta": PackedFloat64Array([0.1]),
			"mc_p_old": PackedFloat64Array([1.0]), "mc_cover_old": PackedFloat64Array([1.0]),
			"mc_stock_sh_old": PackedFloat64Array([0.5]), "mc_d_min": PackedFloat64Array([0.1]),
			"mc_bs": PackedFloat64Array([1.0]), "mc_d_scale": PackedFloat64Array([1.0]),
			"mc_s_pre": PackedFloat64Array([1.0]), "mc_s_sh": PackedFloat64Array([1.0]),
			"mc_d": PackedFloat64Array([1.0]), "mc_craft_in": PackedFloat64Array([0.0]),
			"mc_imp": PackedFloat64Array([0.0]), "mc_exp": PackedFloat64Array([0.0]),
			"mc_x_tot": PackedFloat64Array([1.0]),
			"mg_pool_old": PackedFloat64Array([1.0]), "mg_own": PackedFloat64Array([1.0]),
			"reg_acc": PackedFloat64Array([1.0]), "reg_val_rc": PackedFloat64Array([1.0]),
			"reg_need_rk": PackedFloat64Array([1.0]),
			"n_craft_classes": 1, "n_craft_kinds": 1, # crafted arrays omitted!
		})
		counters.world_boundary_checks += 1
		if not em_craft_skip.is_empty() and not em_craft_skip.has("mcc_p_new"):
			_record("C-WorldSim", "S2", "WorldSimCore::step_economy_markets silently skips crafted simulation on truncated crafted inputs",
				"returned non-empty base dict without error and omitted mcc_p_new despite n_craft_classes=1")

	if nddt != null:
		counters.world_boundary_checks += 1
		var dt_empty: bool = bool(nddt.call(&"bake", {}))
		if dt_empty:
			_record("C-DaoDoTree", "S2", "NativeDaoDoTree.bake accepted empty dict", "returned true")
		counters.world_boundary_checks += 1
		var dt_neg: bool = bool(nddt.call(&"bake", {"node_count": -1}))
		if dt_neg:
			_record("C-DaoDoTree", "S2", "NativeDaoDoTree.bake accepted node_count=-1", "returned true")
		counters.world_boundary_checks += 1
		var dt_oob: bool = bool(nddt.call(&"bake", {
			"node_count": 1,
			"idx_to_id": PackedInt32Array([10]),
			"adj_off": PackedInt32Array([0, 1]),
			"adj_dst": PackedInt32Array([99]), # out of range
			"node_flags": PackedByteArray([0]),
			"node_mod_w": PackedFloat64Array([1.0]),
			"node_area_idx": PackedInt32Array([0]),
		}))
		if dt_oob:
			_record("C-DaoDoTree", "S2", "NativeDaoDoTree.bake accepted OOB adj_dst=99", "returned true")

	# Standalone Minimal Repro 1: GameSession.search() -> _road_encounter() Array vs Vector2i
	_repro_game_session_search()

	# Standalone Minimal Repro 2: ProvinceBuildings._proj_sig post-load trajectory divergence
	_repro_province_buildings_proj_sig()

	print("PART_C_DONE world_checks=%d standalone_repros=%d" % [counters.world_boundary_checks, counters.standalone_repros_confirmed])


func _repro_game_session_search() -> void:
	var s := GameSession.new(gd, LlmService.new(gd), tree)
	s.new_game(2149, {
		"mode": "roll", "name": "SearchRepro", "gender": "male",
		"origin": "tan_tu", "playthrough_mode": "one_life", "tribulation_enabled": false,
	})
	# Pick a high-danger place with an Array tile so chance is high and tile is Array
	var target_pid: String = s.player.location_id
	for p in s.db.all("places"):
		if p.get("tile", null) is Array and int(p.get("danger", 0)) >= 3:
			target_pid = str(p.id)
			break
	s.player.location_id = target_pid
	s.sync_player()

	var place_rec: Dictionary = s.db.get_record("places", target_pid)
	var tile_val: Variant = place_rec.get("tile", [0, 0])
	var tile_is_array: bool = tile_val is Array

	var search_calls: int = 0
	var encounter_lines_seen: bool = false
	for _i in 6:
		if not s.player.alive:
			break
		while s.has_pending_event():
			s.choose(0)
		while s.has_pending_mercy():
			s.choose_mercy(false)
		var res: Dictionary = s.search()
		search_calls += 1
		for ln in Array(res.get("lines", [])):
			if str(ln).contains("ON THE ROAD"):
				encounter_lines_seen = true
	if tile_is_array and not encounter_lines_seen:
		counters.standalone_repros_confirmed += 1
		_record("C-Repro-Search", "S2", "GameSession.search() passes Array tile to TravelGrid.biome_at(Vector2i)",
			"place=%s danger=%d tile=%s (Array) search_calls=%d -> _road_encounter aborts with SCRIPT ERROR (0 road encounter banners)" % [
				target_pid, int(place_rec.get("danger", 0)), str(tile_val), search_calls
			])
	s.shutdown()


func _repro_province_buildings_proj_sig() -> void:
	var s1 := GameSession.new(gd, LlmService.new(gd), tree)
	s1.new_game(2038, {
		"mode": "roll", "name": "ProjSigRepro", "gender": "male",
		"origin": "gia_toc", "playthrough_mode": "continue", "tribulation_enabled": false,
	})
	# Advance 24 seasons via closed_door(6) so unpaid province buildings reach ruined state
	for _y in 6:
		if not s1.player.alive:
			break
		if s1.has_pending_event():
			s1.choose(0)
		if s1.has_pending_mercy():
			s1.choose_mercy(false)
		s1.closed_door(1)

	# Snapshot and reload into s2 (pure in-memory roundtrip)
	var snap: Dictionary = s1.to_dict(true)
	var s2 := GameSession.new(gd, LlmService.new(gd), tree)
	var load_r: Dictionary = s2.load_dict(snap, false)
	if not bool(load_r.get("ok", false)):
		_record("C-Repro-ProjSig", "S1", "load_dict failed in _proj_sig repro", str(load_r))
		s1.shutdown()
		s2.shutdown()
		return

	var immediate_gap: float = absf(
		MoneyLedger.new(s1.db, s1.player).money_in_world() -
		MoneyLedger.new(s2.db, s2.player).money_in_world()
	)
	var sig_count_live: int = ProvinceBuildings.proj_done_map(s1.db).size()
	var sig_count_loaded: int = ProvinceBuildings.proj_done_map(s2.db).size()

	# Advance 3 deterministic cultivate(1) turns on both sessions
	for _k in 3:
		if s1.has_pending_event():
			s1.choose(0)
		if s2.has_pending_event():
			s2.choose(0)
		s1.cultivate(1)
		s2.cultivate(1)

	var m1: float = MoneyLedger.new(s1.db, s1.player).money_in_world()
	var m2: float = MoneyLedger.new(s2.db, s2.player).money_in_world()
	var post_gap: float = absf(m1 - m2)

	# Also inspect any place where layer2 diverged
	var layer2_diff_place: String = ""
	for p1 in s1.db.all("places"):
		var pid: String = str(p1.id)
		var p2: Dictionary = s2.db.get_record("places", pid)
		var l1: Dictionary = p1.get("qi", {}).get("layer2", {})
		var l2: Dictionary = p2.get("qi", {}).get("layer2", {})
		if l1 != l2:
			layer2_diff_place = "%s (%s vs %s)" % [pid, str(l1), str(l2)]
			break

	if immediate_gap < 1e-6 and (post_gap > 1e-2 or layer2_diff_place != ""):
		counters.standalone_repros_confirmed += 1
		_record("C-Repro-ProjSig", "S2", "ProvinceBuildings._proj_sig static cache causes post-load divergence",
			"sig_entries(live=%d, loaded=%d) immediate_gap=%.6f post_3_turns_gap=%.4f (%.4f vs %.4f) layer2_diff=%s" % [
				sig_count_live, sig_count_loaded, immediate_gap, post_gap, m1, m2, layer2_diff_place
			])
	else:
		print("PART_C_PROJSIG_INFO sig=(%d,%d) imm_gap=%.6f post_gap=%.6f layer2_diff=%s" % [
			sig_count_live, sig_count_loaded, immediate_gap, post_gap, layer2_diff_place
		])

	s1.shutdown()
	s2.shutdown()


func _cleanup_dir(user_dir: String) -> void:
	if not DirAccess.dir_exists_absolute(user_dir):
		return
	var meta_dir := user_dir.path_join("meta")
	if DirAccess.dir_exists_absolute(meta_dir):
		for f in DirAccess.get_files_at(meta_dir):
			DirAccess.remove_absolute(meta_dir.path_join(f))
		DirAccess.remove_absolute(meta_dir)
	for f in DirAccess.get_files_at(user_dir):
		DirAccess.remove_absolute(user_dir.path_join(f))
	DirAccess.remove_absolute(user_dir)
