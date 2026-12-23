extends SceneTree
## Wave 0b Lane F: Export direct GameSession / MapWindowRouter / TurnController / GodModeOps
## action transition vectors (success + refusal/guard per major action family) against the
## frozen oracle worktree (TTD_DISABLE_DATA_CACHE=1). Does NOT invoke terminal_app.gd.

const _MapWindowRouter := preload("res://src/ui/greybox/map_window_router.gd")
const _GodModeOps := preload("res://src/gameplay/session/god_mode_ops.gd")
const _TurnController := preload("res://src/ui/turn/turn_controller.gd")

const TURN_VERBS: Array[String] = [
	"cultivate",
	"travel",
	"explore",
	"mission",
	"draw_talisman",
	"closed_door",
	"retreat_until_ripe",
]

var _vectors: Array = []
var _covered_actions: Dictionary = {}
var _gap_failures: Array[String] = []
var _gd: GameData = null
var _tree: DaoDoTree = null


func _init() -> void:
	quit(_run(OS.get_cmdline_user_args()))


static func _arg(args: PackedStringArray, key: String, fallback: String) -> String:
	for i in range(args.size() - 1):
		if args[i] == key:
			return args[i + 1]
	return fallback


static func _clear_blockers(session: GameSession) -> void:
	for _i in 12:
		var blk: Dictionary = session.pending_blocker()
		var kind: String = str(blk.get("kind", "none"))
		if kind == "none" or kind == "life_over":
			return
		if kind == "event" and session.has_pending_event():
			var ok_c: bool = false
			for ci in 8:
				if bool(session.choose(ci).get("ok", false)):
					ok_c = true
					break
			if not ok_c:
				return
		elif kind == "mercy":
			if not bool(session.choose_mercy(false).get("ok", false)):
				return
		elif kind == "perk_pick":
			var offers: Array = session.pending_perk_offer
			if not offers.is_empty() and offers[0] is Dictionary:
				if not bool(session.commit_perk(str((offers[0] as Dictionary).get("id", ""))).get("ok", false)):
					return
			else:
				return
		elif kind == "way_glimpse":
			var opts: Array = Array(session.pending_way_glimpse.get("options", []))
			if not opts.is_empty():
				var wid: String = str((opts[0] as Dictionary).get("way_id", (opts[0] as Dictionary).get("id", ""))) if opts[0] is Dictionary else str(opts[0])
				if not bool(session.way_pick_glimpse(wid).get("ok", false)):
					return
			else:
				return
		else:
			return


static func _player_snap(s: GameSession) -> Dictionary:
	var p: Character = s.player
	if p == null:
		return {
			"year": s.year,
			"season": s.season,
			"obs": s.is_observer_mode(),
			"sandbox": s.is_sandbox_mode(),
			"people_n": s.db.table_view("people").size(),
			"items_n": s.db.table_view("items").size(),
			"sects_n": s.db.table_view("sects").size(),
			"ties_n": s.db.table_view("ties").size(),
			"events_n": s.db.table_view("events").size(),
			"auctions_n": s.db.table_view("auctions").size(),
		}
	return {
		"year": s.year,
		"season": s.season,
		"lt": p.linh_thach,
		"tu_vi": snappedf(p.tu_vi, 0.0001),
		"realm": p.realm_index,
		"stage": p.stage,
		"loc": p.location_id,
		"sect": p.sect_id,
		"home": p.home_id,
		"age": snappedf(p.age, 0.0001),
		"vit": snappedf(p.vitality, 0.0001),
		"life_over": s.is_life_over(),
		"obs": s.is_observer_mode(),
		"sandbox": s.is_sandbox_mode(),
		"people_n": s.db.table_view("people").size(),
		"items_n": s.db.table_view("items").size(),
		"sects_n": s.db.table_view("sects").size(),
		"ties_n": s.db.table_view("ties").size(),
		"events_n": s.db.table_view("events").size(),
		"auctions_n": s.db.table_view("auctions").size(),
		"quests_n": s.db.table_view("quests").size(),
		"inv_n": s.db.items_of(p.id).size(),
		"tree_pts": p.tree_points,
	}


static func _diff_snap(before: Dictionary, after: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for k in after.keys():
		if not before.has(k) or before[k] != after[k]:
			var bv: Variant = before.get(k, null)
			var av: Variant = after[k]
			if (bv is int or bv is float) and (av is int or av is float):
				out[str(k)] = {"from": bv, "to": av, "delta": snappedf(float(av) - float(bv), 0.0001)}
			else:
				out[str(k)] = {"from": bv, "to": av}
	return out


static func _extract_error(res: Dictionary) -> String:
	if bool(res.get("ok", false)):
		return ""
	for k in ["reason", "error", "code"]:
		var v: Variant = res.get(k, "")
		if str(v) != "":
			return str(v)
	var lines: Array = Array(res.get("lines", []))
	if not lines.is_empty():
		return str(lines[0]).substr(0, 180)
	return "refused"


static func _extract_router_actions() -> Array[String]:
	var f: FileAccess = FileAccess.open("res://src/ui/greybox/map_window_router.gd", FileAccess.READ)
	if f == null:
		return []
	var txt: String = f.get_as_text()
	f.close()
	var seen: Dictionary = {}
	var re_arr := RegEx.new()
	re_arr.compile("const _ACT_[A-Z0-9_]+\\s*:=\\s*\\[([\\s\\S]*?)\\]")
	var re_str := RegEx.new()
	re_str.compile("\"([^\"]+)\"")
	for m in re_arr.search_all(txt):
		for sm in re_str.search_all(m.get_string(1)):
			seen[sm.get_string(1)] = true
	var start_i: int = txt.find("func resolve_session_action")
	var end_i: int = txt.find("func run_barter_tier1_batch")
	if start_i >= 0 and end_i > start_i:
		var mfn: String = txt.substr(start_i, end_i - start_i)
		var re_case := RegEx.new()
		re_case.compile("(?m)^\\t\\t((?:\"[^\"]+\"(?:,\\s*)?)+):")
		for cm in re_case.search_all(mfn):
			for sm in re_str.search_all(cm.get_string(1)):
				seen[sm.get_string(1)] = true
	var out: Array[String] = []
	for k in seen.keys():
		out.append(str(k))
	out.sort()
	return out


func _clone_session(pre_dict: Dictionary) -> GameSession:
	var s := GameSession.new(_gd, LlmService.new(_gd), _tree)
	s.ratings_background = false
	var res: Dictionary = s.load_dict(pre_dict, false, true)
	if not bool(res.get("ok", false)):
		printerr("ERROR: clone load_dict failed: %s" % str(res))
	return s


func _record_vector(
	family: String,
	entry_point: String,
	pre_state_id: String,
	pre_dict: Dictionary,
	action: String,
	args: Array,
	expect_ok: bool,
	exec_fn: Callable,
	is_turn_advance: bool = false
) -> void:
	var s: GameSession = _clone_session(pre_dict)
	var before_rng: String = str(s.rng.state)
	var before_snap: Dictionary = _player_snap(s)
	var season_before: int = s.season_index()
	var ml := MoneyLedger.new(s.db, s.player)
	var win: Dictionary = ml.begin_intervention_window()
	var raw_res: Variant = exec_fn.call(s)
	var res: Dictionary = raw_res as Dictionary if raw_res is Dictionary else {"ok": bool(raw_res)}
	var after_rng: String = str(s.rng.state)
	var after_snap: Dictionary = _player_snap(s)

	var gap: float = 0.0
	var m_delta: float = 0.0
	if is_turn_advance or s.season_index() != season_before:
		var ml_after := MoneyLedger.new(s.db, s.player)
		if s.db.has_record("money", "m_books"):
			var sc: Dictionary = ml_after.season_check()
			gap = float(sc.get("gap", 0.0))
			m_delta = float(sc.get("m_now", 0.0)) - float(sc.get("m_start", 0.0))
	else:
		var chk: Dictionary = ml.check_intervention_window(win)
		gap = float(chk.get("gap_w", 0.0))
		m_delta = float(chk.get("dm", 0.0))

	var ok_val: bool = bool(res.get("ok", false))
	var vid: String = "v%03d_%s_%s" % [_vectors.size() + 1, action, "ok" if expect_ok else "ref"]
	if absf(gap) >= 1e-5:
		var msg: String = "%s: gap=%s (season_changed=%s, m_delta=%s, ok=%s, err=%s)" % [
			vid, str(gap), str(s.season_index() != season_before), str(m_delta), str(ok_val), _extract_error(res)
		]
		_gap_failures.append(msg)
		printerr("GAP_FAIL: %s" % msg)
	if (_vectors.size() + 1) % 40 == 0:
		print("  progress: %d vectors" % (_vectors.size() + 1))

	_covered_actions[action] = true
	_vectors.append({
		"vector_id": vid,
		"family": family,
		"entry_point": entry_point,
		"pre_state_id": pre_state_id,
		"action": action,
		"args": args,
		"expect_ok": expect_ok,
		"ok": ok_val,
		"matched_expectation": (ok_val == expect_ok),
		"error_or_reason": _extract_error(res),
		"money_ledger_delta": snappedf(m_delta, 0.0001),
		"money_ledger_gap": gap,
		"rng_state_before": before_rng,
		"rng_state_after": after_rng,
		"key_state_delta": _diff_snap(before_snap, after_snap),
	})


func _run_router(
	family: String,
	pre_state_id: String,
	pre_dict: Dictionary,
	action: String,
	args: Array,
	expect_ok: bool
) -> void:
	_record_vector(
		family,
		"MapWindowRouter",
		pre_state_id,
		pre_dict,
		action,
		args,
		expect_ok,
		func(s: GameSession) -> Dictionary:
			var barter_cb := func(npc_id: String, side: String, item_id: String, qty: int, flags: Dictionary) -> Dictionary:
				return _MapWindowRouter.run_barter_tier1_batch(s, null, npc_id, side, item_id, qty, flags)
			var r: Dictionary = _MapWindowRouter.resolve_session_action(s, action, args, barter_cb)
			if not bool(r.get("ok", false)):
				return {"ok": false, "reason": "router_unrecognized"}
			return s.run(r["callable"] as Callable)
	)


func _run_god(
	pre_state_id: String,
	pre_dict: Dictionary,
	op: String,
	params: Dictionary,
	expect_ok: bool
) -> void:
	_record_vector(
		"observer_god_mode",
		"GodModeOps",
		pre_state_id,
		pre_dict,
		op,
		[params],
		expect_ok,
		func(s: GameSession) -> Dictionary:
			return s.god_mode_op(op, params)
	)


static func _first_id(db: WorldDB, table: String, filter_fn: Callable = Callable()) -> String:
	var tv: Dictionary = db.table_view(table)
	var keys: Array = tv.keys()
	keys.sort()
	for rk in keys:
		var rec_v: Variant = tv[rk]
		if not (rec_v is Dictionary):
			continue
		if not filter_fn.is_valid() or bool(filter_fn.call(str(rk), rec_v as Dictionary)):
			return str(rk)
	return ""


func _run(args: PackedStringArray) -> int:
	var out_path: String = _arg(args, "--out", "")
	if out_path == "":
		printerr("Usage: export_action_vectors.gd -- --out <path> [--family <name>]")
		return 2
	var family_filter: String = _arg(args, "--family", "").strip_edges()

	var t0: int = Time.get_ticks_msec()
	_gd = GameData.load_from(GameData.DEFAULT_DIR)
	if _gd == null:
		printerr("ERROR: GameData.load_from failed")
		return 1
	_tree = DaoDoTree.load_map(_gd)

	# Build shared pre-state 1: mortal_base (seed 11, 2 seasons elapsed, blockers cleared).
	var s_base := GameSession.new(_gd, LlmService.new(_gd), _tree)
	s_base.ratings_background = false
	var init_m: Dictionary = s_base.new_game(
		11,
		{"name": "VecMortal_11", "gender": "male", "origin": "tan_tu", "playthrough_mode": "continue"},
		null,
		"mortal"
	)
	if not bool(init_m.get("ok", false)):
		printerr("ERROR: mortal new_game failed")
		return 1
	for _i in 2:
		_clear_blockers(s_base)
		s_base.cultivate(1)
	_clear_blockers(s_base)
	var pre_mortal_base: Dictionary = s_base.to_dict(true)

	# Discover real IDs from mortal_base for live vectors.
	var sect_id: String = _first_id(s_base.db, "sects", func(_id: String, r: Dictionary) -> bool:
		return str(r.get("status", "active")) == "active" and str(r.get("hq_place_id", "")) != ""
	)
	var sect_hq: String = str(s_base.db.peek_record("sects", sect_id).get("hq_place_id", "")) if sect_id != "" else ""
	var sect_id_2: String = _first_id(s_base.db, "sects", func(id: String, r: Dictionary) -> bool:
		return id != sect_id and str(r.get("status", "active")) == "active"
	)
	var npc_1: String = _first_id(s_base.db, "people", func(_id: String, r: Dictionary) -> bool:
		return bool(r.get("alive", false)) and not bool(r.get("is_player", false)) and not bool(r.get("is_beast", false))
	)
	var npc_2: String = _first_id(s_base.db, "people", func(id: String, r: Dictionary) -> bool:
		return id != npc_1 and bool(r.get("alive", false)) and not bool(r.get("is_player", false)) and not bool(r.get("is_beast", false))
	)
	var npc_non_leader: String = _first_id(s_base.db, "people", func(_id: String, r: Dictionary) -> bool:
		return bool(r.get("alive", false)) and not bool(r.get("is_player", false)) and not bool(r.get("is_beast", false)) and str(r.get("sect_rank", "")) != "leader" and str(r.get("sect_rank", "")) != "sect_head"
	)
	var first_world_item: String = _first_id(s_base.db, "items", func(_id: String, r: Dictionary) -> bool:
		return str(r.get("owner_id", "")) != npc_2 and str(r.get("owner_id", "")) != ""
	)
	var player_loc: String = s_base.player.location_id
	var other_place: String = _first_id(s_base.db, "places", func(id: String, r: Dictionary) -> bool:
		return id != player_loc and not bool(r.get("is_ruin", false))
	)
	var market_id: String = _first_id(s_base.db, "markets")
	var auction_id: String = _first_id(s_base.db, "auctions", func(_id: String, r: Dictionary) -> bool:
		return str(r.get("status", "")) in ["announced", "open"]
	)
	var gp_place_id: String = _first_id(s_base.db, "great_projects")
	var start_key: String = "tho"
	if _tree != null and _tree.starts is Dictionary and not (_tree.starts as Dictionary).has("tho") and not (_tree.starts as Dictionary).is_empty():
		var sks: Array = (_tree.starts as Dictionary).keys()
		sks.sort()
		start_key = str(sks[0])

	var need_rich: bool = family_filter == "" or family_filter in [
		"turn_verbs", "cultivation_breakthrough", "sect_politics", "dao_do_way", "loadout_items", "abode_herbs_beasts"
	]
	var need_obs: bool = family_filter == "" or family_filter == "observer_god_mode"
	var pre_mortal_hq: Dictionary = {}
	var pre_mortal_rich: Dictionary = {}
	var eq_item_id: String = ""
	if need_rich:
		# Build shared pre-state 2: mortal_rich_sect (wealthy player positioned at sect HQ with Dao points).
		var s_rich: GameSession = _clone_session(pre_mortal_base)
		s_rich.player.linh_thach += 200000
		s_rich.player.tree_points += 10
		s_rich.player.realm_index = maxi(s_rich.player.realm_index, 1)
		s_rich.player.tu_vi = maxf(s_rich.player.tu_vi, 100.0)
		s_rich.player.tam_ma = 15.0
		if sect_hq != "":
			s_rich.player.location_id = sect_hq
		if sect_id != "":
			s_rich.join_sect(sect_id)
		# Also keep an un-joined copy seated at sect HQ so join_sect succeeds!
		var s_at_hq: GameSession = _clone_session(pre_mortal_base)
		if sect_hq != "":
			s_at_hq.player.location_id = sect_hq
		s_at_hq.sync_player()
		pre_mortal_hq = s_at_hq.to_dict(true)
		# Ensure player holds a few real inventory items by spawning via WorldDB only for fixture setup
		var inv_items: Array = s_rich.db.items_of(s_rich.player.id)
		var first_item_id: String = str((inv_items[0] as Dictionary).get("id", "")) if not inv_items.is_empty() else ""
		var consumable_item_id: String = ""
		for raw_it in inv_items:
			if raw_it is Dictionary:
				var it: Dictionary = raw_it as Dictionary
				var ikind: String = str(it.get("kind", ""))
				if eq_item_id == "" and ikind in ["artifact", "weapon", "armor", "robe", "gear"]:
					eq_item_id = str(it.get("id", ""))
				if consumable_item_id == "" and ikind in ["pill", "herb", "material"]:
					consumable_item_id = str(it.get("id", ""))
		if s_rich.player.home_id == "" and other_place != "":
			s_rich.player.home_id = player_loc
		s_rich.sync_player()
		pre_mortal_rich = s_rich.to_dict(true)

	var pre_obs_sandbox: Dictionary = {}
	var pre_obs_plain: Dictionary = {}
	if need_obs:
		# Build shared pre-state 3: observer_sandbox (observer seed 11, 1 season, sandbox enabled).
		var s_obs := GameSession.new(_gd, LlmService.new(_gd), _tree)
		s_obs.ratings_background = false
		var init_o: Dictionary = s_obs.new_game(11, {}, null, "observer")
		if not bool(init_o.get("ok", false)):
			printerr("ERROR: observer new_game failed")
			return 1
		s_obs.observer_step("10x")
		s_obs.enable_sandbox_mode()
		pre_obs_sandbox = s_obs.to_dict(true)

		# Build shared pre-state 4: observer_plain (NOT sandbox enabled, to test consent refusal).
		var s_obs_plain := GameSession.new(_gd, LlmService.new(_gd), _tree)
		s_obs_plain.ratings_background = false
		s_obs_plain.new_game(11, {}, null, "observer")
		pre_obs_plain = s_obs_plain.to_dict(true)

	# ------------------------------------------------------------------
	# 1. Core Turn Verbs (TurnController — all 7 verbs + refusals!)
	# ------------------------------------------------------------------
	if family_filter == "" or family_filter == "turn_verbs":
		_record_vector("turn_verbs", "TurnController", "mortal_base", pre_mortal_base, "cultivate", [], true, func(s: GameSession) -> Dictionary:
			var tc := _TurnController.new(s)
			tc.choose_cultivate()
			return tc.end_turn()
		, true)
		_record_vector("turn_verbs", "TurnController", "mortal_base", pre_mortal_base, "cultivate", ["gate_blocked_menu"], false, func(s: GameSession) -> Dictionary:
			var tc := _TurnController.new(s)
			tc.choose_cultivate()
			tc.menu_open = true
			return tc.gate()
		)
		_record_vector("turn_verbs", "TurnController", "mortal_base", pre_mortal_base, "explore", [], true, func(s: GameSession) -> Dictionary:
			var tc := _TurnController.new(s)
			tc.choose_explore()
			return tc.end_turn()
		, true)
		_record_vector("turn_verbs", "TurnController", "mortal_base", pre_mortal_base, "explore", ["gate_blocked_window"], false, func(s: GameSession) -> Dictionary:
			var tc := _TurnController.new(s)
			tc.choose_explore()
			tc.window_open = true
			return tc.gate()
		)
		_record_vector("turn_verbs", "TurnController", "mortal_rich", pre_mortal_rich, "mission", [], true, func(s: GameSession) -> Dictionary:
			var tc := _TurnController.new(s)
			tc.choose_mission()
			return tc.end_turn()
		, true)
		_record_vector("turn_verbs", "TurnController", "mortal_base", pre_mortal_base, "mission", ["no_sect"], false, func(s: GameSession) -> Dictionary:
			var tc := _TurnController.new(s)
			tc.choose_mission()
			return tc.end_turn()
		, true)
		_record_vector("turn_verbs", "TurnController", "mortal_base", pre_mortal_base, "travel", [other_place], true, func(s: GameSession) -> Dictionary:
			var tc := _TurnController.new(s)
			tc.choose_travel(other_place, "Dest")
			return tc.end_turn()
		, true)
		_record_vector("turn_verbs", "TurnController", "mortal_base", pre_mortal_base, "travel", ["l_nonexistent"], false, func(s: GameSession) -> Dictionary:
			var tc := _TurnController.new(s)
			tc.choose_travel("l_nonexistent", "Nowhere")
			return tc.end_turn()
		, true)
		_record_vector("turn_verbs", "TurnController", "mortal_base", pre_mortal_base, "closed_door", [1], true, func(s: GameSession) -> Dictionary:
			var tc := _TurnController.new(s)
			tc.choose_closed_door(1)
			return tc.end_turn()
		, true)
		_record_vector("turn_verbs", "TurnController", "mortal_base", pre_mortal_base, "draw_talisman", [{"template_id": "invalid_tpl"}], false, func(s: GameSession) -> Dictionary:
			var tc := _TurnController.new(s)
			tc.choose_draw_talisman({"template_id": "invalid_tpl"})
			return tc.end_turn()
		)
		_record_vector("turn_verbs", "TurnController", "mortal_base", pre_mortal_base, "retreat_until_ripe", ["invalid_recipe"], false, func(s: GameSession) -> Dictionary:
			var tc := _TurnController.new(s)
			tc.choose_retreat_until_ripe("invalid_recipe", "Bad")
			return tc.end_turn()
		)

	# ------------------------------------------------------------------
	# 2. Cultivation & Breakthrough
	# ------------------------------------------------------------------
	if family_filter == "" or family_filter == "cultivation_breakthrough":
		_run_router("cultivation_breakthrough", "mortal_rich", pre_mortal_rich, "meditate_heart_demon", [], true)
		_run_router("cultivation_breakthrough", "mortal_base", pre_mortal_base, "meditate_heart_demon", [], false)
		_run_router("cultivation_breakthrough", "mortal_base", pre_mortal_base, "breakthrough", [false, null, false], false)
		_run_router("cultivation_breakthrough", "mortal_base", pre_mortal_base, "attempt_breakthrough", [false, null, false], false)
		_run_router("cultivation_breakthrough", "mortal_base", pre_mortal_base, "attempt_ascension", [{}], false)
		_run_router("cultivation_breakthrough", "mortal_base", pre_mortal_base, "choose_tribulation_reward", [0], false)
		_run_router("cultivation_breakthrough", "mortal_base", pre_mortal_base, "set_retreat_wake_prefs", [{"low_vitality": true}], true)

	# ------------------------------------------------------------------
	# 3. Crafting / Alchemy / Refining / Talismans
	# ------------------------------------------------------------------
	if family_filter == "" or family_filter == "crafting_refining_talismans":
		_run_router("crafting_refining_talismans", "mortal_base", pre_mortal_base, "craft", ["__no_such_recipe__", ""], false)
		_run_router("crafting_refining_talismans", "mortal_base", pre_mortal_base, "custom_forge", ["__bad_base__", 1, {}], false)
		_run_router("crafting_refining_talismans", "mortal_base", pre_mortal_base, "named_forge", ["__bad_named__", 1, {}], false)
		_run_router("crafting_refining_talismans", "mortal_base", pre_mortal_base, "tier_raise", ["i_missing", {}], false)
		_run_router("crafting_refining_talismans", "mortal_base", pre_mortal_base, "commission_tier_raise", ["i_missing", {}], false)
		_run_router("crafting_refining_talismans", "mortal_base", pre_mortal_base, "temper_affixes", ["i_missing", {}], false)
		_run_router("crafting_refining_talismans", "mortal_base", pre_mortal_base, "elevate_grade", ["i_missing", {}], false)
		_run_router("crafting_refining_talismans", "mortal_base", pre_mortal_base, "reattune_masterwork_art", ["i_missing", {}], false)
		_run_router("crafting_refining_talismans", "mortal_base", pre_mortal_base, "attune_natal", ["i_missing"], false)
		_run_router("crafting_refining_talismans", "mortal_base", pre_mortal_base, "nurture", ["i_missing"], false)
		_run_router("crafting_refining_talismans", "mortal_base", pre_mortal_base, "learn_blueprint", ["i_missing"], false)
		_run_router("crafting_refining_talismans", "mortal_base", pre_mortal_base, "learn_talisman_pattern", ["i_missing"], false)
		_run_router("crafting_refining_talismans", "mortal_base", pre_mortal_base, "slot_talisman", [{"slot": 0, "item_id": "i_missing"}], false)
		_run_router("crafting_refining_talismans", "mortal_base", pre_mortal_base, "set_talisman_guard", [{}], false)
		_run_router("crafting_refining_talismans", "mortal_base", pre_mortal_base, "toggle_utility_talisman", [{"item_id": "i_missing"}], false)
		_run_router("crafting_refining_talismans", "mortal_base", pre_mortal_base, "set_phu_bao_safety_latch", [true], true)
		_run_router("crafting_refining_talismans", "mortal_base", pre_mortal_base, "set_phu_bao_blind_auto_arm", [false], true)
		_run_router("crafting_refining_talismans", "mortal_base", pre_mortal_base, "cancel_sealing_job", [{}], false)
		_run_router("crafting_refining_talismans", "mortal_base", pre_mortal_base, "multi_begin", ["seal_phu_bao", {}], false)
		_run_router("crafting_refining_talismans", "mortal_base", pre_mortal_base, "multi_step", [], false)
		_run_router("crafting_refining_talismans", "mortal_base", pre_mortal_base, "multi_continue", [], false)
		_run_router("crafting_refining_talismans", "mortal_base", pre_mortal_base, "multi_end", [{}], true)

	# ------------------------------------------------------------------
	# 4. Economy / Market / Barter / Auctions / Pawn
	# ------------------------------------------------------------------
	if family_filter == "" or family_filter == "economy_market_auction":
		_run_router("economy_market_auction", "mortal_base", pre_mortal_base, "buy_bulk", [market_id, "__bad_item__", 1], false)
		_run_router("economy_market_auction", "mortal_base", pre_mortal_base, "sell_bulk", [market_id, "i_missing", 1, {}], false)
		_run_router("economy_market_auction", "mortal_base", pre_mortal_base, "pawn_item", [market_id, "i_missing", {}], false)
		_run_router("economy_market_auction", "mortal_base", pre_mortal_base, "sell_phu_bao_collector", [market_id, "i_missing", {}], false)
		_run_router("economy_market_auction", "mortal_base", pre_mortal_base, "buy_showcase", [market_id, "i_missing", true], false)
		_run_router("economy_market_auction", "mortal_base", pre_mortal_base, "consign_auction_item", ["c_missing", "i_missing", 100, {}], false)
		_run_router("economy_market_auction", "mortal_base", pre_mortal_base, "cancel_auction_consignment", ["c_missing", "lot_0"], false)
		if auction_id != "":
			_run_router("economy_market_auction", "mortal_base", pre_mortal_base, "watch_auction", [auction_id, true], true)
			_run_router("economy_market_auction", "mortal_base", pre_mortal_base, "auction_enter", [auction_id], false)
		_run_router("economy_market_auction", "mortal_base", pre_mortal_base, "watch_auction", ["c_missing", true], false)
		_run_router("economy_market_auction", "mortal_base", pre_mortal_base, "auction_bid", ["c_missing", 100], false)
		_run_router("economy_market_auction", "mortal_base", pre_mortal_base, "auction_proxy_bid", ["c_missing", 100], false)
		_run_router("economy_market_auction", "mortal_base", pre_mortal_base, "auction_jump_bid", ["c_missing", 0.15], false)
		_run_router("economy_market_auction", "mortal_base", pre_mortal_base, "auction_pass", ["c_missing"], false)
		_run_router("economy_market_auction", "mortal_base", pre_mortal_base, "auction_leave", ["c_missing"], false)
		_run_router("economy_market_auction", "mortal_base", pre_mortal_base, "collect_claim_box", [market_id, []], false)
		_run_router("economy_market_auction", "mortal_base", pre_mortal_base, "barter_tier1", [npc_1, "buy", "i_missing", 1, {}], false)
		_run_router("economy_market_auction", "mortal_base", pre_mortal_base, "commit_barter", [npc_1, [], [], "", 0, true], false)
		_run_router("economy_market_auction", "mortal_base", pre_mortal_base, "fence_shadow_item", ["i_missing", {}], false)
		_run_router("economy_market_auction", "mortal_base", pre_mortal_base, "buy_shadow_lot", ["lot_missing", {}], false)

	# ------------------------------------------------------------------
	# 5. Sect Admission / Missions / Politics
	# ------------------------------------------------------------------
	if family_filter == "" or family_filter == "sect_politics":
		if sect_id != "":
			_run_router("sect_politics", "mortal_hq", pre_mortal_hq, "join_sect", [sect_id], true)
		_run_router("sect_politics", "mortal_base", pre_mortal_base, "join_sect", ["s_nonexistent"], false)
		_run_router("sect_politics", "mortal_rich", pre_mortal_rich, "leave_sect", [false], true)
		_run_router("sect_politics", "mortal_base", pre_mortal_base, "leave_sect", [false], false)
		_run_router("sect_politics", "mortal_base", pre_mortal_base, "promote", [], false)
		_run_router("sect_politics", "mortal_base", pre_mortal_base, "atone_sect_expulsion", ["s_nonexistent"], false)
		_run_router("sect_politics", "mortal_base", pre_mortal_base, "learn_sect_diagram", ["d_missing"], false)
		_run_router("sect_politics", "mortal_base", pre_mortal_base, "learn_sect_cong_phap", ["t_missing"], false)
		_run_router("sect_politics", "mortal_base", pre_mortal_base, "buy_sect_treasury_item", [0], false)
		_run_router("sect_politics", "mortal_base", pre_mortal_base, "buy_sect_starter_companion", ["s_nonexistent", "beast_egg", {}], false)
		_run_router("sect_politics", "mortal_base", pre_mortal_base, "sect_diplomacy_action", [{"action": "invalid"}], false)
		_run_router("sect_politics", "mortal_base", pre_mortal_base, "claim_sect_head_succession", [], false)
		_run_router("sect_politics", "mortal_base", pre_mortal_base, "challenge_for_sect_head", [], false)
		_run_router("sect_politics", "mortal_base", pre_mortal_base, "dispatch_disciple_errand", [npc_1, "scout"], false)
		_run_router("sect_politics", "mortal_base", pre_mortal_base, "adopt_disciple_as_child", [npc_1, true], false)
		_run_router("sect_politics", "mortal_base", pre_mortal_base, "pin_sovereign_priority", ["s_nonexistent", "defense"], false)
		_run_router("sect_politics", "mortal_base", pre_mortal_base, "use_sect_lever_vassal", ["s_nonexistent", "demand_tribute", false], false)
		_run_router("sect_politics", "mortal_base", pre_mortal_base, "use_sect_lever_dial", ["s_nonexistent", 1, false], false)
		_run_router("sect_politics", "mortal_base", pre_mortal_base, "use_sect_lever_petition_thien_xu", ["s_nonexistent", false], false)
		_run_router("sect_politics", "mortal_base", pre_mortal_base, "use_sovereign_treasury_copay", ["s_nonexistent", 100, "war"], false)

	# ------------------------------------------------------------------
	# 6. Dao Do / Mastery / Side-tree / Way
	# ------------------------------------------------------------------
	if family_filter == "" or family_filter == "dao_do_way":
		if start_key != "":
			_run_router("dao_do_way", "mortal_rich", pre_mortal_rich, "tree_choose_start", [start_key], true)
		_run_router("dao_do_way", "mortal_base", pre_mortal_base, "tree_choose_start", ["__bad_start__"], false)
		_run_router("dao_do_way", "mortal_base", pre_mortal_base, "tree_step", [-999], false)
		_run_router("dao_do_way", "mortal_base", pre_mortal_base, "tree_unallocate", [-999, false], false)
		_run_router("dao_do_way", "mortal_base", pre_mortal_base, "allocate_dao_do_plan", [[-999], []], false)
		_run_router("dao_do_way", "mortal_base", pre_mortal_base, "respec_subtree", [-999, false], false)
		_run_router("dao_do_way", "mortal_base", pre_mortal_base, "tree_mastery_apply", [{}], false)
		_run_router("dao_do_way", "mortal_base", pre_mortal_base, "unallocate_mastery", [-999, false], false)
		_run_router("dao_do_way", "mortal_base", pre_mortal_base, "side_tree_apply", ["__bad_tree__", []], false)
		_run_router("dao_do_way", "mortal_base", pre_mortal_base, "side_tree_unallocate", ["__bad_tree__", "__bad_node__", false], false)
		_run_router("dao_do_way", "mortal_base", pre_mortal_base, "glimpse_dao_way", ["", ""], false)
		_run_router("dao_do_way", "mortal_base", pre_mortal_base, "way_apply", ["__bad_way__", []], false)
		_run_router("dao_do_way", "mortal_base", pre_mortal_base, "unallocate_way_node", ["__bad_way__", -1, false], false)
		_run_router("dao_do_way", "mortal_base", pre_mortal_base, "way_reroll_glimpse", [""], false)
		_run_router("dao_do_way", "mortal_base", pre_mortal_base, "reroll_dao_way", [""], false)

	# ------------------------------------------------------------------
	# 7. Loadout / Combat Prep / Equipment / Items
	# ------------------------------------------------------------------
	if family_filter == "" or family_filter == "loadout_items":
		var first_item_id_lo: String = ""
		var s_lo_tmp: GameSession = _clone_session(pre_mortal_rich)
		var inv_lo: Array = s_lo_tmp.db.items_of(s_lo_tmp.player.id)
		if not inv_lo.is_empty():
			first_item_id_lo = str((inv_lo[0] as Dictionary).get("id", ""))
		if eq_item_id != "":
			_run_router("loadout_items", "mortal_rich", pre_mortal_rich, "equip", [eq_item_id, ""], true)
		elif first_item_id_lo != "":
			_run_router("loadout_items", "mortal_rich", pre_mortal_rich, "equip", [first_item_id_lo, ""], false)
		_run_router("loadout_items", "mortal_base", pre_mortal_base, "equip", ["i_missing", ""], false)
		_run_router("loadout_items", "mortal_base", pre_mortal_base, "unequip", ["i_missing"], false)
		_run_router("loadout_items", "mortal_base", pre_mortal_base, "use_item", ["i_missing", ""], false)
		_run_router("loadout_items", "mortal_base", pre_mortal_base, "learn", ["i_missing"], false)
		_run_router("loadout_items", "mortal_base", pre_mortal_base, "discard_bound_artifact", ["i_missing"], false)
		_run_router("loadout_items", "mortal_base", pre_mortal_base, "set_slot", ["attack", 0, "__bad_art__", false], false)
		_run_router("loadout_items", "mortal_base", pre_mortal_base, "set_diagram", ["__bad_diag__"], false)
		_run_router("loadout_items", "mortal_base", pre_mortal_base, "raise_diagram", ["__bad_diag__"], false)
		_run_router("loadout_items", "mortal_base", pre_mortal_base, "place_diagram_art", [1, "__bad_art__"], false)
		_run_router("loadout_items", "mortal_base", pre_mortal_base, "set_diagram_lay", [false], true)
		_run_router("loadout_items", "mortal_base", pre_mortal_base, "set_diagram_preset", ["foreseen", "__bad_diag__", null], false)
		_run_router("loadout_items", "mortal_base", pre_mortal_base, "place_diagram_preset_art", ["foreseen", 1, "__bad_art__"], false)
		_run_router("loadout_items", "mortal_base", pre_mortal_base, "set_diagram_preset_lay", ["foreseen", false], true)
		_run_router("loadout_items", "mortal_base", pre_mortal_base, "set_art_guard", ["__bad_art__", []], false)
		_run_router("loadout_items", "mortal_base", pre_mortal_base, "reorder_plain_art", ["__bad_art__", 0], false)
		_run_router("loadout_items", "mortal_base", pre_mortal_base, "set_fight_prep_choice", [{}], true)
		_run_router("loadout_items", "mortal_base", pre_mortal_base, "set_fight_prep_talisman", [{}], true)
		_run_router("loadout_items", "mortal_base", pre_mortal_base, "set_combat_belt_pill", [{}], true)
		_run_router("loadout_items", "mortal_base", pre_mortal_base, "set_prep_choice_preset", ["foreseen", null], true)
		_run_router("loadout_items", "mortal_base", pre_mortal_base, "apply_advisor_prep_preset", ["foreseen"], true)
		_run_router("loadout_items", "mortal_base", pre_mortal_base, "set_si_chosen_tag", [""], true)

	# ------------------------------------------------------------------
	# 8. Quests / Events / Interactions / Great Projects / Lifecycle
	# ------------------------------------------------------------------
	if family_filter == "" or family_filter == "quests_events_interactions":
		_run_router("quests_events_interactions", "mortal_base", pre_mortal_base, "quest_accept", ["q_missing"], false)
		_run_router("quests_events_interactions", "mortal_base", pre_mortal_base, "quest_decline", ["q_missing"], false)
		_run_router("quests_events_interactions", "mortal_base", pre_mortal_base, "quest_abandon", ["q_missing"], false)
		_run_router("quests_events_interactions", "mortal_base", pre_mortal_base, "quest_drop", ["q_missing"], false)
		_run_router("quests_events_interactions", "mortal_base", pre_mortal_base, "quest_mission", ["q_missing"], false)
		_run_router("quests_events_interactions", "mortal_base", pre_mortal_base, "quest_start_stage", ["q_missing"], false)
		_run_router("quests_events_interactions", "mortal_base", pre_mortal_base, "quest_deliver", ["q_missing", ""], false)
		_run_router("quests_events_interactions", "mortal_base", pre_mortal_base, "quest_ask_work", [npc_1], false)
		_run_router("quests_events_interactions", "mortal_base", pre_mortal_base, "call_sworn_sibling_help", [npc_1, {}], false)
		_run_router("quests_events_interactions", "mortal_base", pre_mortal_base, "co_reside_dao_lu", [npc_1], false)
		_run_router("quests_events_interactions", "mortal_base", pre_mortal_base, "scavenge_ruin", ["l_missing"], false)
		_run_router("quests_events_interactions", "mortal_base", pre_mortal_base, "track_set_rumor", ["r_missing", {}], false)
		_run_router("quests_events_interactions", "mortal_base", pre_mortal_base, "corroborate_discovery_clue", ["c_missing", ""], false)
		_run_router("quests_events_interactions", "mortal_base", pre_mortal_base, "discard_discovery_clue", ["c_missing"], false)
		_run_router("quests_events_interactions", "mortal_base", pre_mortal_base, "pledge_great_project", ["l_missing", 100], false)
		if gp_place_id != "":
			_run_router("quests_events_interactions", "mortal_base", pre_mortal_base, "toggle_great_project_access", [gp_place_id, false], true)
		_run_router("quests_events_interactions", "mortal_base", pre_mortal_base, "start_great_project_work", ["l_missing", "labor", ""], false)
		_run_router("quests_events_interactions", "mortal_base", pre_mortal_base, "commission_own_great_project", ["l_missing"], false)
		_run_router("quests_events_interactions", "mortal_base", pre_mortal_base, "choose_mercy", [false], false)
		_run_router("quests_events_interactions", "mortal_base", pre_mortal_base, "enter_evergreen_tournament", [], false)
		_run_router("quests_events_interactions", "mortal_base", pre_mortal_base, "search", [], true)
		_run_router("quests_events_interactions", "mortal_base", pre_mortal_base, "retire_peacefully", [], false)
		_run_router("quests_events_interactions", "mortal_base", pre_mortal_base, "end_playthrough", [], false)
		_run_router("quests_events_interactions", "mortal_base", pre_mortal_base, "succeed_heir", [npc_1, {}], false)
		_run_router("quests_events_interactions", "mortal_base", pre_mortal_base, "succeed_rebirth", [{}], false)
		_run_router("quests_events_interactions", "mortal_base", pre_mortal_base, "teleport", ["l_missing"], false)
		_run_router("quests_events_interactions", "mortal_base", pre_mortal_base, "blink", ["l_missing"], false)

	# ------------------------------------------------------------------
	# 9. Cave Abode / Herbs / Beasts / Insects
	# ------------------------------------------------------------------
	if family_filter == "" or family_filter == "abode_herbs_beasts":
		_run_router("abode_herbs_beasts", "mortal_rich", pre_mortal_rich, "claim_abode", [], true)
		_run_router("abode_herbs_beasts", "mortal_base", pre_mortal_base, "raise_abode", [], false)
		_run_router("abode_herbs_beasts", "mortal_base", pre_mortal_base, "open_abode", [0, 0, -1], false)
		_run_router("abode_herbs_beasts", "mortal_base", pre_mortal_base, "build_work", ["__bad_work__", ""], false)
		_run_router("abode_herbs_beasts", "mortal_base", pre_mortal_base, "fund_building", ["__bad_b__", ""], false)
		_run_router("abode_herbs_beasts", "mortal_base", pre_mortal_base, "formation_build", ["__bad_form__"], false)
		_run_router("abode_herbs_beasts", "mortal_base", pre_mortal_base, "take_residence", [0, false], false)
		_run_router("abode_herbs_beasts", "mortal_base", pre_mortal_base, "abode_sleep", ["", ""], false)
		_run_router("abode_herbs_beasts", "mortal_base", pre_mortal_base, "plant", ["__bad_herb__"], false)
		_run_router("abode_herbs_beasts", "mortal_base", pre_mortal_base, "apply_plant_plan", ["__bad_plan__"], false)
		_run_router("abode_herbs_beasts", "mortal_base", pre_mortal_base, "harvest", [-1], false)
		_run_router("abode_herbs_beasts", "mortal_base", pre_mortal_base, "harvest_and_replant", [0], false)
		_run_router("abode_herbs_beasts", "mortal_base", pre_mortal_base, "hatch_beast", ["i_missing"], false)
		_run_router("abode_herbs_beasts", "mortal_base", pre_mortal_base, "bind_natal_beast", ["b_missing"], false)
		_run_router("abode_herbs_beasts", "mortal_base", pre_mortal_base, "unbind_natal_beast", ["b_missing"], false)
		_run_router("abode_herbs_beasts", "mortal_base", pre_mortal_base, "tend_beast", ["b_missing"], false)
		_run_router("abode_herbs_beasts", "mortal_base", pre_mortal_base, "rename_beast", ["b_missing", "New"], false)
		_run_router("abode_herbs_beasts", "mortal_base", pre_mortal_base, "toggle_beast_active", ["b_missing", true], false)
		_run_router("abode_herbs_beasts", "mortal_base", pre_mortal_base, "set_beast_active", ["b_missing", true], false)
		_run_router("abode_herbs_beasts", "mortal_base", pre_mortal_base, "advance_beast", ["b_missing", []], false)
		_run_router("abode_herbs_beasts", "mortal_base", pre_mortal_base, "feed_beast_core", ["b_missing", "i_missing", 1], false)
		_run_router("abode_herbs_beasts", "mortal_base", pre_mortal_base, "release_beast", ["b_missing", true], false)
		_run_router("abode_herbs_beasts", "mortal_base", pre_mortal_base, "hatch_insect", ["i_missing"], false)
		_run_router("abode_herbs_beasts", "mortal_base", pre_mortal_base, "reorder_colony", ["col_missing", 0], false)
		_run_router("abode_herbs_beasts", "mortal_base", pre_mortal_base, "set_colony_deploy", ["col_missing", 0], false)
		_run_router("abode_herbs_beasts", "mortal_base", pre_mortal_base, "set_colony_breed_target", ["col_missing", 10], false)
		_run_router("abode_herbs_beasts", "mortal_base", pre_mortal_base, "set_colony_mode", ["col_missing", "idle", true], false)
		_run_router("abode_herbs_beasts", "mortal_base", pre_mortal_base, "set_colony_stone_substitute", ["col_missing", false], false)
		_run_router("abode_herbs_beasts", "mortal_base", pre_mortal_base, "evolve_swarm", ["col_missing", []], false)
		_run_router("abode_herbs_beasts", "mortal_base", pre_mortal_base, "cull_colony", ["col_missing", 1], false)
		_run_router("abode_herbs_beasts", "mortal_base", pre_mortal_base, "disband_colony", ["col_missing"], false)

	# ------------------------------------------------------------------
	# 10. Observer & God Mode Ops (router observer actions + ALL 25 GodModeOps!)
	# ------------------------------------------------------------------
	if family_filter == "" or family_filter == "observer_god_mode":
		_run_router("observer_god_mode", "mortal_base", pre_mortal_base, "enable_sandbox_mode", [], true)
		_run_router("observer_god_mode", "mortal_base", pre_mortal_base, "finalize_sandbox_death", [], false)
		_run_router("observer_god_mode", "mortal_base", pre_mortal_base, "detach_to_observer", [""], true)
		_run_router("observer_god_mode", "mortal_base", pre_mortal_base, "enter_observer_mode", ["detach", ""], true)
		_run_router("observer_god_mode", "observer_sandbox", pre_obs_sandbox, "observer_set_watch", ["npc", npc_1, true, 2], true)
		_run_router("observer_god_mode", "observer_sandbox", pre_obs_sandbox, "observer_set_watch", ["npc", "p_nonexistent", true, 2], false)
		_run_router("observer_god_mode", "observer_sandbox", pre_obs_sandbox, "observer_pin_replay", ["replay_missing", true], false)

		# Refusal without sandbox consent (covers guard path)
		_run_god("observer_plain", pre_obs_plain, "grant_stones", {"target_id": npc_1, "amount": 500}, false)
		# Refusal on stale state revision
		_run_god("observer_sandbox", pre_obs_sandbox, "grant_stones", {"target_id": npc_1, "amount": 500, "expected_state_revision": -1}, false)

		# All 25 GodModeOps (success + domain refusal or guard check!)
		var god_cases: Array = [
			["grant_stones", {"target_id": npc_1, "amount": 500}, {"target_id": "p_missing", "amount": 500}],
			["drain_stones", {"target_id": npc_1, "amount": 10}, {"target_id": "p_missing", "amount": 10}],
			["spawn_item", {"target_id": npc_1, "qty": 1}, {"target_id": "p_missing", "qty": 1}],
			["transfer_artifact", {"item_id": first_world_item, "target_id": npc_2}, {"item_id": "i_missing", "target_id": "p_missing"}],
			["advance_realm", {"target_id": npc_1, "realm_index": 3}, {"target_id": "p_missing", "realm_index": 3}],
			["grant_technique", {"target_id": npc_1}, {"target_id": "p_missing"}],
			["restore_vitality", {"target_id": npc_1}, {"target_id": "p_missing"}],
			["adjust_lifespan", {"target_id": npc_1, "delta_years": 20}, {"target_id": "p_missing", "delta_years": 20}],
			["edit_trait", {"target_id": npc_1, "add_trait": "__bad__"}, {"target_id": "p_missing", "add_trait": "x"}],
			["trigger_tribulation", {"target_id": npc_1}, {"target_id": "p_missing"}],
			["trigger_event", {"target_id": npc_1}, {"target_id": "p_missing"}],
			["trigger_arc", {"target_id": npc_1}, {"target_id": "p_missing"}],
			["edit_tie", {"a_id": npc_1, "b_id": npc_2, "tie_kind": "friend"}, {"a_id": "p_missing", "b_id": npc_2, "tie_kind": "invalid"}],
			["relocate_npc", {"target_id": npc_1, "place_id": other_place}, {"target_id": "p_missing", "place_id": "l_missing"}],
			["force_duel", {"a_id": npc_1, "b_id": npc_2}, {"a_id": "p_missing", "b_id": npc_2}],
			["trigger_world_cycle", {"cycle_id": "secret_realm"}, {"cycle_id": "invalid_cycle"}],
			["shift_land_qi", {"place_id": other_place, "qi_mult": 1.5}, {"place_id": "l_missing", "qi_mult": 1.5}],
			["edit_sect_politics", {"sect_id": sect_id, "other_sect_id": sect_id_2, "action": "set_relation", "relation": "pact"}, {"sect_id": "s_missing", "action": "bad"}],
			["edit_sect_treasury", {"sect_id": sect_id, "delta_stones": 1000}, {"sect_id": "s_missing", "delta_stones": 1000}],
			["set_storyteller_rules", {"preset": "turbulent_jianghu"}, {"preset": "not_a_preset"}],
			["create_cultivator", {"name": "GodBorn_Test", "place_id": other_place}, {"place_id": "l_missing"}],
			["drop_relic_lure", {"place_id": other_place}, {"place_id": "l_missing"}],
			["found_sect", {"founder_id": (npc_non_leader if npc_non_leader != "" else npc_1), "place_id": other_place, "name": "OracleTestSect"}, {"founder_id": "p_missing", "place_id": "l_missing"}],
			["shatter_sect", {"sect_id": sect_id}, {"sect_id": "s_missing"}],
			["bless_bloodline", {"target_id": npc_1, "lineage_name": "OracleLine"}, {"target_id": "p_missing"}],
		]
		for gc in god_cases:
			var op_id: String = str(gc[0])
			_run_god("observer_sandbox", pre_obs_sandbox, op_id, gc[1] as Dictionary, true)
			_run_god("observer_sandbox", pre_obs_sandbox, op_id, gc[2] as Dictionary, false)

	# ------------------------------------------------------------------
	# Coverage calculation against 164 router + 7 turn + 25 god = 196
	# ------------------------------------------------------------------
	var router_universe: Array[String] = _extract_router_actions()
	var god_universe: Array[String] = []
	for gop in _GodModeOps.supported_ops():
		god_universe.append(str(gop))
	god_universe.sort()

	var cov_router: int = 0
	var uncov_router: Array[String] = []
	for a in router_universe:
		if _covered_actions.has(a):
			cov_router += 1
		else:
			uncov_router.append(a)
	var cov_turn: int = 0
	var uncov_turn: Array[String] = []
	for a in TURN_VERBS:
		if _covered_actions.has(a):
			cov_turn += 1
		else:
			uncov_turn.append(a)
	var cov_god: int = 0
	var uncov_god: Array[String] = []
	for a in god_universe:
		if _covered_actions.has(a):
			cov_god += 1
		else:
			uncov_god.append(a)

	var ok_vectors: int = 0
	var refusal_vectors: int = 0
	var matched_expect: int = 0
	var by_family: Dictionary = {}
	var max_abs_gap: float = 0.0
	for v_any in _vectors:
		var v: Dictionary = v_any as Dictionary
		var fam: String = str(v["family"])
		if not by_family.has(fam):
			by_family[fam] = {"total": 0, "ok_true": 0, "ok_false": 0, "matched_expectation": 0}
		var fd: Dictionary = by_family[fam] as Dictionary
		fd["total"] = int(fd["total"]) + 1
		if bool(v["ok"]):
			ok_vectors += 1
			fd["ok_true"] = int(fd["ok_true"]) + 1
		else:
			refusal_vectors += 1
			fd["ok_false"] = int(fd["ok_false"]) + 1
		if bool(v["matched_expectation"]):
			matched_expect += 1
			fd["matched_expectation"] = int(fd["matched_expectation"]) + 1
		max_abs_gap = maxf(max_abs_gap, absf(float(v["money_ledger_gap"])))

	var payload: Dictionary = {
		"schema_version": 1,
		"oracle_worktree": "my-game-oracle",
		"oracle_commit": "ec1fde9a9",
		"pre_states": ["mortal_base", "mortal_hq", "mortal_rich", "observer_sandbox", "observer_plain"],
		"discovered_ids": {
			"sect_id": sect_id,
			"sect_id_2": sect_id_2,
			"npc_1": npc_1,
			"npc_2": npc_2,
			"player_loc": player_loc,
			"other_place": other_place,
			"market_id": market_id,
			"auction_id": auction_id,
			"gp_place_id": gp_place_id,
			"start_key": start_key,
			"eq_item_id": eq_item_id,
		},
		"coverage": {
			"router_covered": cov_router,
			"router_total": router_universe.size(),
			"router_uncovered": uncov_router,
			"turn_covered": cov_turn,
			"turn_total": TURN_VERBS.size(),
			"turn_uncovered": uncov_turn,
			"god_covered": cov_god,
			"god_total": god_universe.size(),
			"god_uncovered": uncov_god,
			"universe_covered": cov_router + cov_turn + cov_god,
			"universe_total": router_universe.size() + TURN_VERBS.size() + god_universe.size(),
		},
		"summary": {
			"total_vectors": _vectors.size(),
			"ok_true_count": ok_vectors,
			"ok_false_count": refusal_vectors,
			"matched_expectation_count": matched_expect,
			"max_abs_money_ledger_gap": max_abs_gap,
			"gap_failure_count": _gap_failures.size(),
			"gap_failures": _gap_failures,
			"by_family": by_family,
		},
		"vectors": _vectors,
		"elapsed_ms": Time.get_ticks_msec() - t0,
	}

	var dir_path: String = out_path.get_base_dir()
	if dir_path != "":
		DirAccess.make_dir_recursive_absolute(dir_path)
	var text: String = JSON.stringify(payload, "  ", false, true) + "\n"
	var f_out: FileAccess = FileAccess.open(out_path, FileAccess.WRITE)
	if f_out == null:
		printerr("ERROR: failed writing %s (err=%d)" % [out_path, FileAccess.get_open_error()])
		return 1
	f_out.store_string(text)
	f_out.close()

	print("ACTION_VECTORS_OK=%s" % str(_gap_failures.is_empty()))
	print("  total_vectors: %d (ok_true=%d, ok_false=%d, matched_expect=%d)" % [
		_vectors.size(), ok_vectors, refusal_vectors, matched_expect
	])
	print("  coverage: router=%d/%d, turn=%d/%d, god=%d/%d (total=%d/%d)" % [
		cov_router, router_universe.size(),
		cov_turn, TURN_VERBS.size(),
		cov_god, god_universe.size(),
		cov_router + cov_turn + cov_god,
		router_universe.size() + TURN_VERBS.size() + god_universe.size(),
	])
	print("  max_abs_money_ledger_gap: %s (failures=%d)" % [str(max_abs_gap), _gap_failures.size()])
	if not _gap_failures.is_empty():
		print("  gap_failures: %s" % str(_gap_failures))
	print("  elapsed_ms: %d" % (Time.get_ticks_msec() - t0))
	return 0 if _gap_failures.is_empty() else 1
