extends SceneTree
## Wave 0b Lane F: Per-step season replay delta exporter using GameSession.step_hook.
##
## Captures all 32 hooks per season (S0_auctions, S0_pre_tick, and all 30 WorldTicker sub-steps
## S1..S11_prune) across:
##   - Primary matrix: seeds [11, 23] x 8 seasons (mortal) = 512 step records
##   - Observer matrix: seeds [11, 23] x 2 seasons (observer) = 128 step records
##
## Also verifies hook inertness on seed 11 mortal x 2 seasons (with vs without step_hook).
## Strictly read-only inside the hook callback.

const _WorldTicker := preload("res://src/gameplay/world/world_ticker.gd")

const EXPECTED_STEP_ORDER: Array[String] = [
	"S0_auctions",
	"S0_pre_tick",
	"S1",
	"S2_spring",
	"S2_people",
	"S3_sects",
	"S4_admission",
	"S4b_beasts",
	"S5_duels",
	"S6_map_prod",
	"S6_provinces",
	"S6_abode",
	"S6_beasts",
	"S6_map_change",
	"S7_economy",
	"S7a_money",
	"S7b_auctions",
	"S8_claims_prepass",
	"S8_interaction",
	"S8_event_engine",
	"S8_scripted",
	"S8_cast_life",
	"S8_living_era",
	"S8_evergreen",
	"S8_marriages",
	"S8_3_agency",
	"S8_natal_sync",
	"S8b_ties",
	"S9_traits",
	"S10_news",
	"S10b_dynamic_ages",
	"S11_prune",
]

var _active_steps: Array = []
var _prev_snap: Dictionary = {}
var _active_mode: String = ""
var _active_season_seq: int = 0
var _active_session: GameSession = null
var _include_hash: bool = true


func _init() -> void:
	quit(_run(OS.get_cmdline_user_args()))


static func _arg(args: PackedStringArray, key: String, fallback: String) -> String:
	for i in range(args.size() - 1):
		if args[i] == key:
			return args[i + 1]
	return fallback


static func _dict_sum(d: Dictionary) -> float:
	var t: float = 0.0
	for k in d:
		var v: Variant = d[k]
		if v is int or v is float:
			t += float(v)
	return t


static func _read_money_readonly(db: WorldDB) -> Dictionary:
	var m: float = 0.0
	var sects_v: Dictionary = db.table_view("sects")
	var active_wars: int = 0
	for sid in sects_v:
		var sv: Variant = sects_v[sid]
		if sv is Dictionary:
			var sd: Dictionary = sv as Dictionary
			var tr_v: Variant = sd.get("treasury")
			if tr_v != null:
				m += float(tr_v)
			var rels_v: Variant = sd.get("relations", null)
			if rels_v is Dictionary:
				for target_sid in rels_v as Dictionary:
					var rv: Variant = (rels_v as Dictionary)[target_sid]
					if rv is String and str(rv) == "war":
						active_wars += 1
					elif rv is Dictionary and str((rv as Dictionary).get("status", "")) == "war":
						active_wars += 1

	var people_v: Dictionary = db.table_view("people")
	var has_dirty_p: bool = db.has_dirty_purses()
	var pslot: Dictionary = db.person_slots_view() if has_dirty_p else {}
	var pbuf: PackedFloat64Array = db.purse_buf_view() if has_dirty_p else PackedFloat64Array()
	var pdirty: PackedByteArray = db.purse_dirty_view() if has_dirty_p else PackedByteArray()
	var pdirty_n: int = pdirty.size()
	var living: int = 0
	var dead: int = 0
	for pid in people_v:
		var pv: Variant = people_v[pid]
		if not (pv is Dictionary):
			continue
		var pd: Dictionary = pv as Dictionary
		var al_v: Variant = pd.get("alive")
		var is_alive: bool = (al_v == null) or bool(al_v)
		if is_alive:
			living += 1
			if not bool(pd.get("is_player", false)):
				var added: bool = false
				if has_dirty_p:
					var sl_v: Variant = pslot.get(pd.get("id", pid))
					if sl_v != null:
						var sl: int = int(sl_v)
						if sl >= 0 and sl < pdirty_n and pdirty[sl] == 1:
							m += pbuf[sl]
							added = true
				if not added:
					var lt_v: Variant = pd.get("linh_thach")
					if lt_v != null:
						m += float(lt_v)
		else:
			dead += 1

	var money_v: Dictionary = db.table_view("money")
	var m_start: float = 0.0
	var minted: float = 0.0
	var burned: float = 0.0
	var player_net: float = 0.0
	var has_books: bool = false
	for mid in money_v:
		var mv: Variant = money_v[mid]
		if not (mv is Dictionary):
			continue
		var md: Dictionary = mv as Dictionary
		if str(mid) == "m_books":
			has_books = true
			m_start = float(md.get("season_start_m", 0.0))
			if md.get("minted") is Dictionary:
				minted = _dict_sum(md["minted"] as Dictionary)
			if md.get("burned") is Dictionary:
				burned = _dict_sum(md["burned"] as Dictionary)
			player_net = float(md.get("player_net", 0.0))
		else:
			var bal_v: Variant = md.get("balance")
			if bal_v != null:
				m += float(bal_v)

	var gap: float = ((m - m_start) - (minted - burned - player_net)) if (has_books and m_start > 0.0) else 0.0
	@warning_ignore("integer_division")
	var war_pairs: int = active_wars / 2
	return {
		"m_now": snappedf(m, 0.0001),
		"minted": snappedf(minted, 0.0001),
		"burned": snappedf(burned, 0.0001),
		"player_net": snappedf(player_net, 0.0001),
		"gap": gap,
		"living": living,
		"dead": dead,
		"active_wars": war_pairs,
	}


static func _count_active_arcs_readonly(db: WorldDB) -> int:
	var wv: Dictionary = db.table_view("world")
	var arcs_v: Variant = wv.get("w_npc_arcs", null)
	if arcs_v is Dictionary:
		var active_v: Variant = (arcs_v as Dictionary).get("active", null)
		if active_v is Array:
			return (active_v as Array).size()
	return 0


static func _clear_blockers(session: GameSession) -> int:
	var cleared: int = 0
	for _i in 16:
		var blk: Dictionary = session.pending_blocker()
		var kind: String = str(blk.get("kind", "none"))
		if kind == "none" or kind == "life_over":
			return cleared
		if kind == "event" and session.has_pending_event():
			var resolved: bool = false
			for ci in 8:
				var cr: Dictionary = session.choose(ci)
				if bool(cr.get("ok", false)):
					resolved = true
					cleared += 1
					break
			if not resolved:
				printerr("WARN: unable to clear pending_event: %s" % str(session.pending_event.get("id", "")))
				return cleared
		elif kind == "mercy":
			if bool(session.choose_mercy(false).get("ok", false)):
				cleared += 1
			else:
				return cleared
		elif kind == "perk_pick":
			var offers: Array = session.pending_perk_offer
			if not offers.is_empty() and offers[0] is Dictionary:
				if bool(session.commit_perk(str((offers[0] as Dictionary).get("id", ""))).get("ok", false)):
					cleared += 1
				else:
					return cleared
			else:
				return cleared
		elif kind == "way_glimpse":
			var opts: Array = Array(session.pending_way_glimpse.get("options", []))
			if not opts.is_empty():
				var wid: String = str((opts[0] as Dictionary).get("way_id", (opts[0] as Dictionary).get("id", ""))) if opts[0] is Dictionary else str(opts[0])
				if bool(session.way_pick_glimpse(wid).get("ok", false)):
					cleared += 1
				else:
					return cleared
			else:
				return cleared
		else:
			printerr("WARN: unhandled blocker kind=%s" % kind)
			return cleared
	return cleared


func _on_step(step_name: String, db: WorldDB, rng: RandomNumberGenerator, ctx: Dictionary) -> void:
	var rng_s: String = str(rng.state)
	var yr: int = int(ctx.get("year", _active_session.year if _active_session != null else 0))
	var sn: int = int(ctx.get("season", _active_session.season if _active_session != null else 0))
	var abs_s: int = int(ctx.get("abs_season", ctx.get("season_index", yr * 4 + sn)))
	var money_info: Dictionary = _read_money_readonly(db)
	var items_c: int = db.table_view("items").size()
	var sects_c: int = db.table_view("sects").size()
	var prov_c: int = db.table_view("provinces").size()
	var ties_c: int = db.table_view("ties").size()
	var events_c: int = db.table_view("events").size()
	var auc_c: int = db.table_view("auctions").size()
	var quests_c: int = db.table_view("quests").size()
	var arcs_c: int = _count_active_arcs_readonly(db)
	var living_c: int = int(money_info["living"])
	var dead_c: int = int(money_info["dead"])
	var wars_c: int = int(money_info["active_wars"])
	var people_c: int = living_c + dead_c

	var d_births: int = 0
	var d_deaths: int = 0
	var d_events: int = 0
	var d_ties: int = 0
	var d_arcs: int = 0
	var d_wars: int = 0
	var d_auc: int = 0
	var d_items: int = 0
	var rng_changed: bool = false
	if not _prev_snap.is_empty():
		var prev_dead: int = int(_prev_snap["dead"])
		var prev_living: int = int(_prev_snap["living"])
		d_deaths = dead_c - prev_dead
		d_births = (living_c + dead_c) - (prev_living + prev_dead)
		d_events = events_c - int(_prev_snap["events"])
		d_ties = ties_c - int(_prev_snap["ties"])
		d_arcs = arcs_c - int(_prev_snap["arcs"])
		d_wars = wars_c - int(_prev_snap["wars"])
		d_auc = auc_c - int(_prev_snap["auctions"])
		d_items = items_c - int(_prev_snap["items"])
		rng_changed = (rng_s != str(_prev_snap["rng_state"]))

	# Full sim_projection_hash is ~1.4s on a 5.3k-NPC DB; hash at season end (S11_prune)
	# (plus run start/end), or on every step when --full-step-hash is passed.
	var sim_hash: String = _WorldTicker.sim_projection_hash(db) if (_include_hash or step_name == "S11_prune") else ""
	var rec: Dictionary = {
		"seq": _active_season_seq,
		"step": step_name,
		"y": yr,
		"s": sn,
		"abs": abs_s,
		"rng": rng_s,
		"h": sim_hash,
		"c": {
			"p": people_c,
			"liv": living_c,
			"dead": dead_c,
			"it": items_c,
			"sc": sects_c,
			"pr": prov_c,
			"ti": ties_c,
			"ev": events_c,
			"au": auc_c,
			"qu": quests_c,
			"ar": arcs_c,
			"wr": wars_c,
		},
		"m": {
			"now": money_info["m_now"],
			"mint": money_info["minted"],
			"burn": money_info["burned"],
			"pnet": money_info["player_net"],
			"gap": money_info["gap"],
		},
		"d": {
			"b": d_births,
			"die": d_deaths,
			"ev": d_events,
			"ti": d_ties,
			"ar": d_arcs,
			"wr": d_wars,
			"au": d_auc,
			"it": d_items,
			"rc": rng_changed,
		},
	}
	_active_steps.append(rec)
	_prev_snap = {
		"living": living_c,
		"dead": dead_c,
		"events": events_c,
		"ties": ties_c,
		"arcs": arcs_c,
		"wars": wars_c,
		"auctions": auc_c,
		"items": items_c,
		"rng_state": rng_s,
	}


func _run_one(
	gd: GameData,
	tree: DaoDoTree,
	seed_v: int,
	mode: String,
	seasons: int,
	attach_hook: bool
) -> Dictionary:
	var t0: int = Time.get_ticks_msec()
	var session := GameSession.new(gd, LlmService.new(gd), tree)
	session.ratings_background = false
	var init_res: Dictionary = (
		session.new_game(
			seed_v,
			{"name": "ReplayMortal_%d" % seed_v, "gender": "male", "origin": "tan_tu", "playthrough_mode": "continue"},
			null,
			"mortal"
		)
		if mode == "mortal"
		else session.new_game(seed_v, {}, null, "observer")
	)
	if not bool(init_res.get("ok", false)):
		return {"ok": false, "error": "new_game_failed", "detail": str(init_res)}

	_active_steps = []
	_active_mode = mode
	_active_session = session
	_prev_snap = {}
	var start_rng: String = str(session.rng.state)
	var start_hash: String = _WorldTicker.sim_projection_hash(session.db)
	var start_year: int = session.year
	var start_season: int = session.season
	var blockers_cleared: int = 0
	var per_season_counts: Array[int] = []
	var order_mismatches: Array[String] = []

	if attach_hook:
		session.step_hook = Callable(self, "_on_step")

	for s_idx in seasons:
		_active_season_seq = s_idx
		var before_len: int = _active_steps.size()
		if mode == "mortal":
			blockers_cleared += _clear_blockers(session)
			if session.is_life_over():
				return {"ok": false, "error": "player_died_early", "season": s_idx}
			session.cultivate(1)
		else:
			session.observer_step("10x")
		var got_len: int = _active_steps.size() - before_len
		per_season_counts.append(got_len)
		if attach_hook:
			if got_len != EXPECTED_STEP_ORDER.size():
				order_mismatches.append("season %d: got %d steps (expected %d)" % [s_idx, got_len, EXPECTED_STEP_ORDER.size()])
			else:
				for k in EXPECTED_STEP_ORDER.size():
					var got_name: String = str((_active_steps[before_len + k] as Dictionary)["step"])
					if got_name != EXPECTED_STEP_ORDER[k]:
						order_mismatches.append("season %d idx %d: got %s expected %s" % [s_idx, k, got_name, EXPECTED_STEP_ORDER[k]])

	session.step_hook = Callable()
	_active_session = null
	var end_rng: String = str(session.rng.state)
	var end_hash: String = _WorldTicker.sim_projection_hash(session.db)
	var max_gap: float = 0.0
	for rec_v in _active_steps:
		var rec: Dictionary = rec_v as Dictionary
		var g: float = absf(float((rec["m"] as Dictionary)["gap"]))
		if g > max_gap:
			max_gap = g

	return {
		"ok": order_mismatches.is_empty(),
		"seed": seed_v,
		"mode": mode,
		"seasons": seasons,
		"start_year": start_year,
		"start_season": start_season,
		"start_rng_state": start_rng,
		"start_sim_projection_hash": start_hash,
		"end_year": session.year,
		"end_season": session.season,
		"end_rng_state": end_rng,
		"end_sim_projection_hash": end_hash,
		"blockers_cleared": blockers_cleared,
		"step_count": _active_steps.size(),
		"per_season_step_counts": per_season_counts,
		"order_mismatches": order_mismatches,
		"max_abs_money_gap": max_gap,
		"elapsed_ms": Time.get_ticks_msec() - t0,
		"steps": _active_steps.duplicate(),
	}


func _run(args: PackedStringArray) -> int:
	var out_path: String = _arg(args, "--out", "")
	if out_path == "":
		printerr("Usage: export_step_replay.gd -- --out <path>")
		return 2
	var full_step_hash: bool = args.has("--full-step-hash")
	_include_hash = full_step_hash
	var seeds_arg: String = _arg(args, "--seeds", "")
	var seasons_arg: String = _arg(args, "--seasons", "")
	var skip_observer: bool = args.has("--skip-observer")
	var skip_inertness: bool = args.has("--skip-inertness")

	var seeds: Array[int] = []
	if seeds_arg != "":
		for tok in seeds_arg.split(",", false):
			var trimmed: String = tok.strip_edges()
			if not trimmed.is_valid_int():
				printerr("ERROR: invalid --seeds value: %s" % seeds_arg)
				return 2
			seeds.append(int(trimmed))
		if seeds.is_empty():
			printerr("ERROR: empty --seeds list")
			return 2
	else:
		seeds = [11, 23]
	var primary_seasons: int = 8
	if seasons_arg != "":
		if not seasons_arg.strip_edges().is_valid_int() or int(seasons_arg.strip_edges()) <= 0:
			printerr("ERROR: invalid --seasons value: %s" % seasons_arg)
			return 2
		primary_seasons = int(seasons_arg.strip_edges())

	var t0: int = Time.get_ticks_msec()
	var gd: GameData = GameData.load_from(GameData.DEFAULT_DIR)
	if gd == null:
		printerr("ERROR: GameData.load_from failed")
		return 1
	var tree: DaoDoTree = DaoDoTree.load_map(gd)

	var primary_runs: Array = []
	var observer_runs: Array = []
	var total_primary_steps: int = 0
	var total_observer_steps: int = 0
	var all_ok: bool = true
	var global_max_gap: float = 0.0

	for sd in seeds:
		print("Running mortal seed=%d x %d seasons..." % [sd, primary_seasons])
		var r_m: Dictionary = _run_one(gd, tree, sd, "mortal", primary_seasons, true)
		if not bool(r_m.get("ok", false)):
			all_ok = false
			printerr("ERROR mortal seed=%d: %s" % [sd, str(r_m.get("order_mismatches", r_m.get("error", "")))])
		primary_runs.append(r_m)
		total_primary_steps += int(r_m.get("step_count", 0))
		global_max_gap = maxf(global_max_gap, float(r_m.get("max_abs_money_gap", 0.0)))
		print("  done mortal seed=%d: steps=%d, elapsed_ms=%d, max_gap=%s" % [
			sd, int(r_m.get("step_count", 0)), int(r_m.get("elapsed_ms", 0)), str(float(r_m.get("max_abs_money_gap", 0.0)))
		])

	if not skip_observer:
		for sd in seeds:
			print("Running observer seed=%d x 2 seasons..." % sd)
			var r_o: Dictionary = _run_one(gd, tree, sd, "observer", 2, true)
			if not bool(r_o.get("ok", false)):
				all_ok = false
				printerr("ERROR observer seed=%d: %s" % [sd, str(r_o.get("order_mismatches", r_o.get("error", "")))])
			observer_runs.append(r_o)
			total_observer_steps += int(r_o.get("step_count", 0))
			global_max_gap = maxf(global_max_gap, float(r_o.get("max_abs_money_gap", 0.0)))
			print("  done observer seed=%d: steps=%d, elapsed_ms=%d, max_gap=%s" % [
				sd, int(r_o.get("step_count", 0)), int(r_o.get("elapsed_ms", 0)), str(float(r_o.get("max_abs_money_gap", 0.0)))
			])

	var inert_ok: bool = true
	var inertness_payload: Dictionary = {"skipped": true}
	if not skip_inertness:
		# Inertness verification: compare seed 11 mortal 2 seasons with vs without step_hook
		print("Verifying hook inertness (seed 11 mortal x 2 seasons)...")
		var r_with: Dictionary = _run_one(gd, tree, 11, "mortal", 2, true)
		var r_without: Dictionary = _run_one(gd, tree, 11, "mortal", 2, false)
		inert_ok = (
			str(r_with.get("end_sim_projection_hash", "")) == str(r_without.get("end_sim_projection_hash", "X"))
			and str(r_with.get("end_rng_state", "")) == str(r_without.get("end_rng_state", "X"))
		)
		if not inert_ok:
			all_ok = false
			printerr("ERROR: step_hook changed sim state! with=%s/%s without=%s/%s" % [
				str(r_with.get("end_sim_projection_hash", "")),
				str(r_with.get("end_rng_state", "")),
				str(r_without.get("end_sim_projection_hash", "")),
				str(r_without.get("end_rng_state", "")),
			])
		inertness_payload = {
			"seed": 11,
			"mode": "mortal",
			"seasons": 2,
			"passed": inert_ok,
			"with_hook_hash": str(r_with.get("end_sim_projection_hash", "")),
			"without_hook_hash": str(r_without.get("end_sim_projection_hash", "")),
			"with_hook_rng": str(r_with.get("end_rng_state", "")),
			"without_hook_rng": str(r_without.get("end_rng_state", "")),
		}

	var payload: Dictionary = {
		"schema_version": 1,
		"oracle_worktree": "my-game-oracle",
		"oracle_commit": "ec1fde9a9",
		"expected_hooks_per_season": EXPECTED_STEP_ORDER.size(),
		"expected_step_order": EXPECTED_STEP_ORDER,
		"sim_projection_hash_policy": "every_step" if _include_hash else "run_start_end_and_S11_prune",
		"primary_seeds": seeds,
		"primary_mode": "mortal",
		"primary_seasons_per_seed": primary_seasons,
		"primary_step_records_total": total_primary_steps,
		"observer_seasons_per_seed": 0 if skip_observer else 2,
		"observer_step_records_total": total_observer_steps,
		"total_step_records": total_primary_steps + total_observer_steps,
		"max_abs_money_gap": global_max_gap,
		"inertness_check": inertness_payload,
		"runs": primary_runs,
		"observer_runs": observer_runs,
		"elapsed_ms": Time.get_ticks_msec() - t0,
	}

	var dir_path: String = out_path.get_base_dir()
	if dir_path != "":
		DirAccess.make_dir_recursive_absolute(dir_path)
	var text: String = JSON.stringify(payload, "", false, true)
	var f: FileAccess = FileAccess.open(out_path, FileAccess.WRITE)
	if f == null:
		printerr("ERROR: failed writing %s (err=%d)" % [out_path, FileAccess.get_open_error()])
		return 1
	f.store_string(text)
	f.close()
	var byte_sz: int = text.to_utf8_buffer().size()

	print("STEP_REPLAY_OK=%s" % str(all_ok))
	print("  primary_step_records: %d (expected 512)" % total_primary_steps)
	print("  observer_step_records: %d (expected 128)" % total_observer_steps)
	print("  inertness_check: %s" % str(inert_ok))
	print("  max_abs_money_gap: %s" % str(global_max_gap))
	print("  output_bytes: %d (%.3f MiB)" % [byte_sz, float(byte_sz) / 1048576.0])
	print("  elapsed_ms: %d" % (Time.get_ticks_msec() - t0))
	return 0 if all_ok else 1
