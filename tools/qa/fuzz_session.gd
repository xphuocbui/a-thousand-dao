extends SceneTree
## Standalone randomized fuzzer & save/load invariant checker for GameSession.
##
## Usage:
##   C:/Godot/Godot_v4.7.1-stable_win64_console.exe --headless --path . -s res://tools/qa/fuzz_session.gd
##   C:/Godot/Godot_v4.7.1-stable_win64_console.exe --headless --path . -s res://tools/qa/fuzz_session.gd -- --seeds=20 --turns=130
##   Sharded mode (--seed-start is the 0-based index into the seed sequence; shards with seed-start > 0 skip the 3 global succession stress tests):
##   C:/Godot/Godot_v4.7.1-stable_win64_console.exe --headless --path . -s res://tools/qa/fuzz_session.gd -- --seed-start 0 --seed-count 5 --turns 130

const DEFAULT_SEEDS := 20
const DEFAULT_TURNS := 130
const ROUNDTRIP_INTERVAL := 25
const MONEY_GAP_TOLERANCE := 1e-3
const ORIGINS := ["tan_tu", "gia_toc", "tong_mon"]
const MODES := ["one_life", "continue"]
const FUZZ_SAVE_DIR := "user://fuzz_qa_tmp"


func _initialize() -> void:
	_run_cli.call_deferred()


func _run_cli() -> void:
	var combined := PackedStringArray()
	for a in OS.get_cmdline_user_args():
		combined.append(a)
	for a in OS.get_cmdline_args():
		combined.append(a)
	quit(run_from_args(combined))


## Static-safe entrypoint compatible with `AppBootstrap` (`-- --headless-qa=fuzz_session ...`)
## and standalone CLI (`-s res://tools/qa/fuzz_session.gd -- ...`).
static func run_from_args(args: PackedStringArray) -> int:
	var runner := FuzzRunner.new()
	runner.parse_args(args)
	return runner.run()


class FuzzRunner extends RefCounted:
	var gd: GameData
	var tree: DaoDoTree
	var store: SaveStore

	static func _load_fuzz_game_data() -> GameData:
		var loaded: GameData = GameData.load_from(GameData.DEFAULT_DIR)
		if not loaded.registry.errors.is_empty():
			for e in loaded.registry.errors:
				printerr("FUZZ DATA ERROR: " + str(e))
			return null
		var cast: int = 0
		if loaded.registry.has_file("world_history"):
			for n in Dictionary(loaded.file("world_history").get("living_cast_by_realm", {})).values():
				cast += int(n)
		loaded.world_gen().people.world_cultivators = cast + 80
		loaded.world_gen().people.world_cultivators_min = 0
		if loaded.registry.has_file("combat_rankings"):
			loaded.file("combat_rankings")["enabled"] = false
		loaded.setup(loaded.registry)
		loaded.freeze()
		return loaded

	var total_seeds: int = DEFAULT_SEEDS
	var total_turns_target: int = DEFAULT_TURNS
	var seed_start: int = 0
	var seed_count: int = -1
	var _seeds_arg_set: bool = false
	var _sharded_seed_start_set: bool = false
	var succession_count: int = -1
	var fast_money_check: bool = false
	var _save_dir: String = FUZZ_SAVE_DIR
	var _last_money_check_season: int = -1
	var _last_money_check_lt: int = -1
	var _money_checks_run: int = 0
	var _money_checks_skipped: int = 0

	var stats := {
		"seeds_run": 0,
		"turns_executed": 0,
		"roundtrips_dict": 0,
		"roundtrips_disk": 0,
		"deterministic_followups": 0,
		"successions_tested": 0,
		"deaths_observed": 0,
		"breakthroughs_attempted": 0,
		"breakthroughs_succeeded": 0,
		"action_counts": {},
		"max_money_gap": 0.0,
	}

	var anomalies: Array = []


	func parse_args(args: PackedStringArray) -> void:
		var i: int = 0
		while i < args.size():
			var a: String = str(args[i])
			if a.begins_with("--seeds="):
				total_seeds = maxi(1, int(a.substr(8)))
				_seeds_arg_set = true
			elif a == "--seeds" and i + 1 < args.size():
				i += 1
				total_seeds = maxi(1, int(str(args[i])))
				_seeds_arg_set = true
			elif a.begins_with("--turns="):
				total_turns_target = maxi(10, int(a.substr(8)))
			elif a == "--turns" and i + 1 < args.size():
				i += 1
				total_turns_target = maxi(10, int(str(args[i])))
			elif a.begins_with("--seed-start="):
				seed_start = maxi(0, int(a.substr(13)))
				_sharded_seed_start_set = true
			elif a == "--seed-start" and i + 1 < args.size():
				i += 1
				seed_start = maxi(0, int(str(args[i])))
				_sharded_seed_start_set = true
			elif a.begins_with("--seed-count="):
				seed_count = maxi(0, int(a.substr(13)))
			elif a == "--seed-count" and i + 1 < args.size():
				i += 1
				seed_count = maxi(0, int(str(args[i])))
			elif a.begins_with("--succession-count="):
				succession_count = maxi(0, int(a.substr(19)))
			elif a == "--succession-count" and i + 1 < args.size():
				i += 1
				succession_count = maxi(0, int(str(args[i])))
			elif a == "--fast-money-check":
				fast_money_check = true
			elif a == "--quick":
				total_seeds = 3
				total_turns_target = 40
				_seeds_arg_set = true
			i += 1
		if seed_count < 0:
			seed_count = total_seeds


	func run() -> int:
		var t0: int = Time.get_ticks_msec()
		gd = _load_fuzz_game_data()
		if gd == null:
			return 1
		tree = DaoDoTree.load_map(gd)
		_save_dir = "%s_%d" % [FUZZ_SAVE_DIR, OS.get_process_id()]
		store = SaveStore.new(_save_dir)

		var eff_count: int = maxi(0, seed_count)
		print("FUZZ_START seeds=%d turns=%d seed_start=%d seed_count=%d" % [eff_count, total_turns_target, seed_start, eff_count])

		for offset in eff_count:
			var si: int = seed_start + offset
			var seed_v: int = 2001 + si * 37
			var origin: String = ORIGINS[si % ORIGINS.size()]
			var mode: String = MODES[si % MODES.size()]
			var defer_perk: bool = (si % 2 == 1)
			var ts0: int = Time.get_ticks_msec()
			_fuzz_one_seed(seed_v, origin, mode, defer_perk, si)
			stats.seeds_run += 1
			print("FUZZ_SEED_DONE idx=%d/%d seed=%d origin=%s mode=%s ms=%d anomalies=%d" % [
				offset + 1, eff_count, seed_v, origin, mode, Time.get_ticks_msec() - ts0, anomalies.size()
			])

		# Dedicated elder-aging & Continue-mode succession stress pass across up to 3 origins (1 when budget <= 3).
		# In sharded parallel runs (--seed-start > 0), only shard 0 runs the global succession stress pass unless
		# --succession-count is explicitly provided, and the count respects the overall seed budget.
		var succ_count: int = 0
		if succession_count >= 0:
			succ_count = succession_count
		else:
			var run_succ: bool = (not _sharded_seed_start_set) or seed_start == 0
			if run_succ:
				var seed_budget: int = total_seeds if _seeds_arg_set else (eff_count if _sharded_seed_start_set else total_seeds)
				if seed_budget <= 0:
					succ_count = 0
				elif seed_budget <= 3:
					succ_count = 1
				else:
					succ_count = mini(3, seed_budget)
		for sj in succ_count:
			var s_seed: int = 9101 + sj * 101
			var s_origin: String = ORIGINS[sj % ORIGINS.size()]
			var tsu0: int = Time.get_ticks_msec()
			_fuzz_succession_lifecycle(s_seed, s_origin, sj == 2)
			print("FUZZ_SUCC_DONE idx=%d/%d seed=%d origin=%s ms=%d anomalies=%d" % [
				sj + 1, succ_count, s_seed, s_origin, Time.get_ticks_msec() - tsu0, anomalies.size()
			])

		_cleanup_save_dir()

		var elapsed_ms: int = Time.get_ticks_msec() - t0
		print("FUZZ_DONE elapsed_ms=%d seeds=%d turns=%d roundtrips_dict=%d roundtrips_disk=%d followups=%d successions=%d deaths=%d bt=%d/%d max_money_gap=%.6f anomalies=%d" % [
			elapsed_ms,
			int(stats.seeds_run),
			int(stats.turns_executed),
			int(stats.roundtrips_dict),
			int(stats.roundtrips_disk),
			int(stats.deterministic_followups),
			int(stats.successions_tested),
			int(stats.deaths_observed),
			int(stats.breakthroughs_succeeded),
			int(stats.breakthroughs_attempted),
			float(stats.max_money_gap),
			anomalies.size(),
		])
		print("FUZZ_DIAG seed_start=%d seed_count=%d money_checks_run=%d money_checks_skipped=%d" % [
			seed_start, eff_count, _money_checks_run, _money_checks_skipped
		])

		# Print action distribution
		var act_keys: Array = (stats.action_counts as Dictionary).keys()
		act_keys.sort()
		var parts := PackedStringArray()
		for ak in act_keys:
			parts.append("%s=%d" % [str(ak), int(stats.action_counts[ak])])
		print("FUZZ_ACTIONS %s" % ", ".join(parts))

		for i in anomalies.size():
			var a: Dictionary = anomalies[i]
			print("FUZZ_ANOMALY #%d [%s] seed=%s origin=%s mode=%s turn=%d action=%s :: %s" % [
				i + 1,
				str(a.get("category", "")),
				str(a.get("seed", "")),
				str(a.get("origin", "")),
				str(a.get("mode", "")),
				int(a.get("turn", -1)),
				str(a.get("action", "")),
				str(a.get("details", "")),
			])
			var hist: Array = Array(a.get("history", []))
			if not hist.is_empty():
				print("  REPRO_TAIL: %s" % " -> ".join(PackedStringArray(hist)))

		return 0 if anomalies.is_empty() else 1


	func _cleanup_save_dir() -> void:
		if store == null:
			return
		for slot in store.list_slots():
			store.delete(slot)
		var abs_dir: String = ProjectSettings.globalize_path(_save_dir)
		if DirAccess.dir_exists_absolute(abs_dir):
			DirAccess.remove_absolute(abs_dir)


	func _new_session(seed_v: int, origin: String, mode: String, defer_perk: bool) -> GameSession:
		var llm := LlmService.new(gd)
		llm.enabled = false
		var s := GameSession.new(gd, llm, tree)
		s.ratings_background = false
		var spec := {
			"mode": "roll",
			"name": "Fuzz_%d" % seed_v,
			"gender": "male" if (seed_v % 2 == 0) else "female",
			"origin": origin,
			"playthrough_mode": mode,
			"playthrough_id": "fuzz_%d" % seed_v,
			"defer_perk_pick": defer_perk,
		}
		var res: Dictionary = s.new_game(seed_v, spec)
		if not bool(res.get("ok", false)):
			_record_anomaly(seed_v, origin, mode, 0, "new_game", "init_fail", "new_game failed: %s" % str(res), [])
		return s


	func _fuzz_one_seed(seed_v: int, origin: String, mode: String, defer_perk: bool, seed_idx: int) -> void:
		var frng := RandomNumberGenerator.new()
		frng.seed = RngUtils.stable_hash("fuzz_driver:%d" % seed_v)

		var s: GameSession = _new_session(seed_v, origin, mode, defer_perk)
		var history: Array = []
		_last_money_check_season = -1
		_last_money_check_lt = -1
		_check_invariants(s, seed_v, origin, mode, 0, "new_game", history, true, "new_game", true)

		var prev_age: float = s.player.age
		var prev_abs_season: int = s.season_index()

		for turn in range(1, total_turns_target + 1):
			var step_info: Dictionary = _take_fuzz_step(s, frng, turn, seed_idx)
			var action_desc: String = str(step_info.get("action", "unknown"))
			history.append("T%d:%s" % [turn, action_desc])
			if history.size() > 25:
				history.pop_front()
			stats.turns_executed += 1

			var cur_act: String = str(step_info.get("family", action_desc))
			stats.action_counts[cur_act] = int(stats.action_counts.get(cur_act, 0)) + 1

			# Check return contract
			var res: Variant = step_info.get("result", null)
			var action_ok: bool = false
			if not (res is Dictionary):
				_record_anomaly(seed_v, origin, mode, turn, action_desc, "bad_return", "Action did not return Dictionary: %s" % str(res), history)
			else:
				var rd: Dictionary = res as Dictionary
				if not rd.has("ok") or not (rd["ok"] is bool):
					_record_anomaly(seed_v, origin, mode, turn, action_desc, "bad_return", "Missing bool 'ok' in return: %s" % str(rd.keys()), history)
				else:
					action_ok = bool(rd["ok"])

			# Check monotonic time & age
			if s.season_index() < prev_abs_season:
				_record_anomaly(seed_v, origin, mode, turn, action_desc, "time_regression", "season_index decreased %d -> %d" % [prev_abs_season, s.season_index()], history)
			if not s.life_over and not s.is_heir_life and s.continue_generation == 1 and s.player.age < prev_age - 1e-6:
				_record_anomaly(seed_v, origin, mode, turn, action_desc, "age_regression", "player.age decreased %.4f -> %.4f" % [prev_age, s.player.age], history)
			prev_abs_season = s.season_index()
			prev_age = s.player.age

			var is_rt_turn: bool = turn % ROUNDTRIP_INTERVAL == 0 and not s.life_over
			var is_last_turn: bool = turn == total_turns_target
			_check_invariants(
				s, seed_v, origin, mode, turn, action_desc, history,
				is_rt_turn or is_last_turn, cur_act, action_ok
			)

			if s.life_over and bool(step_info.get("just_died", false)):
				stats.deaths_observed += 1

			# Periodic Save -> Load roundtrip + deterministic follow-up verification
			if is_rt_turn:
				var use_disk: bool = ((turn / ROUNDTRIP_INTERVAL) + seed_idx) % 2 == 1
				_verify_save_load_roundtrip(s, frng, seed_v, origin, mode, turn, use_disk, history)
				prev_abs_season = s.season_index()
				prev_age = s.player.age
				_last_money_check_season = -1

			# If One Life ended, test boundary refusal for a couple turns and then stop this seed
			if s.life_over and s.playthrough_status == KarmicRules.STATUS_ENDED:
				var post_b: Dictionary = s.cultivate(1)
				if bool(post_b.get("ok", false)):
					_record_anomaly(seed_v, origin, mode, turn, "post_death_cultivate", "modal_bypass", "cultivate(1) succeeded after STATUS_ENDED", history)
				break

		s.shutdown()


	func _fuzz_succession_lifecycle(seed_v: int, origin: String, sj_end_playthrough: bool = false) -> void:
		var frng := RandomNumberGenerator.new()
		frng.seed = RngUtils.stable_hash("fuzz_succ:%d" % seed_v)
		var s: GameSession = _new_session(seed_v, origin, "continue", false)
		var history: Array = []

		# Play 15 normal turns first so estate, ties, sect, and items are populated
		for t0 in range(1, 16):
			if s.life_over:
				break
			var st0: Dictionary = _take_fuzz_step(s, frng, t0, seed_v)
			history.append("P1_T%d:%s" % [t0, str(st0.get("action", ""))])
			if history.size() > 15:
				history.pop_front()
			_check_invariants(s, seed_v, origin, "continue", t0, str(st0.get("action", "")), history)

		# Clear any blocker before aging out via closed_door
		for _c in 5:
			if s.life_over:
				break
			if not s.pending_perk_offer.is_empty():
				s.commit_perk(str(s.pending_perk_offer[0]))
			elif s.has_pending_way_glimpse():
				s.way_pick_glimpse("")
			elif s.has_pending_event():
				s.choose(0)
			elif s.has_pending_mercy():
				s.choose_mercy(false)
			elif not s.pending_tribulation_reward.is_empty():
				s.claim_tribulation_reward(0)
			else:
				break

		# Position near natural lifespan cap so closed_door triggers real old-age death in a few seasons
		if not s.life_over:
			var life_cap: float = CultivationRules.lifespan(s.player, gd, s.sheet()).total
			if s.player.age < life_cap - 1.25:
				s.player.age = maxf(s.player.age, life_cap - 1.25)
				s.sync_player()

		var died := s.life_over
		for step in 8:
			if s.life_over:
				died = true
				break
			var r: Dictionary = s.closed_door(1)
			history.append("S%d:closed_door(1)" % step)
			if history.size() > 15:
				history.pop_front()
			_check_invariants(s, seed_v, origin, "continue", 15 + step, "closed_door(1)", history)
			if s.life_over:
				died = true
				break

		if not died:
			_record_anomaly(seed_v, origin, "continue", 25, "closed_door_aging", "no_death", "Player did not die near lifespan cap", history)
			s.shutdown()
			return

		stats.deaths_observed += 1
		if s.playthrough_status != KarmicRules.STATUS_SUCCESSION:
			_record_anomaly(seed_v, origin, "continue", 120, "death_status", "succession_state", "Expected STATUS_SUCCESSION after death in continue mode, got %s" % s.playthrough_status, history)
			s.shutdown()
			return

		# Roundtrip save/load WHILE in STATUS_SUCCESSION!
		_verify_succession_save_load(s, seed_v, origin, history)

		var opts: Dictionary = s.succession_options()
		var heirs: Array = Array(opts.get("heirs", []))
		var chosen_heir: String = ""
		for h in heirs:
			if h is Dictionary and bool((h as Dictionary).get("affordable", false)):
				chosen_heir = str((h as Dictionary).get("id", ""))
				break

		# Boundary refusal check
		var bad_h: Dictionary = s.succeed_heir("nonexistent_heir_id")
		if bool(bad_h.get("ok", false)):
			_record_anomaly(seed_v, origin, "continue", 121, "succeed_heir(bad)", "boundary_accept", "succeed_heir accepted nonexistent heir", history)

		var succ_res: Dictionary
		if sj_end_playthrough:
			succ_res = s.end_playthrough()
			history.append("end_playthrough")
			if not bool(succ_res.get("ok", false)):
				_record_anomaly(seed_v, origin, "continue", 122, "end_playthrough", "succession_fail", "end_playthrough failed: %s" % str(succ_res), history)
			else:
				_check_invariants(s, seed_v, origin, "continue", 122, "end_playthrough", history)
				var after_end: Dictionary = s.succeed_rebirth({})
				if bool(after_end.get("ok", false)):
					_record_anomaly(seed_v, origin, "continue", 123, "rebirth_after_end", "modal_bypass", "succeed_rebirth succeeded after end_playthrough", history)
			s.shutdown()
			return
		elif chosen_heir != "" and frng.randf() < 0.5:
			succ_res = s.succeed_heir(chosen_heir, {"defer_perk_pick": true})
			history.append("succeed_heir(%s)" % chosen_heir)
		else:
			succ_res = s.succeed_rebirth({"origin": ORIGINS[(seed_v + 1) % ORIGINS.size()], "defer_perk_pick": true})
			history.append("succeed_rebirth")

		if not bool(succ_res.get("ok", false)):
			_record_anomaly(seed_v, origin, "continue", 122, history[-1], "succession_fail", "Succession failed: %s" % str(succ_res), history)
			s.shutdown()
			return

		stats.successions_tested += 1
		_check_invariants(s, seed_v, origin, "continue", 122, history[-1], history)

		# Run 15 turns in new generation + roundtrip
		for t2 in range(1, 16):
			var st2: Dictionary = _take_fuzz_step(s, frng, 122 + t2, seed_v)
			history.append("G2_T%d:%s" % [t2, str(st2.get("action", ""))])
			if history.size() > 20:
				history.pop_front()
			_check_invariants(s, seed_v, origin, "continue", 122 + t2, str(st2.get("action", "")), history)
			if t2 == 10 and not s.life_over:
				_verify_save_load_roundtrip(s, frng, seed_v, origin, "continue", 122 + t2, true, history)
			if s.life_over:
				break

		s.shutdown()


	func _take_fuzz_step(s: GameSession, frng: RandomNumberGenerator, turn: int, seed_idx: int) -> Dictionary:
		var was_alive: bool = not s.life_over

		# 1) Life over handling (Continue succession vs Ended)
		if s.life_over:
			if s.playthrough_status == KarmicRules.STATUS_SUCCESSION:
				if frng.randf() < 0.2:
					var blk_r: Dictionary = s.cultivate(1)
					if bool(blk_r.get("ok", false)):
						_record_anomaly(s.seed_value, s.player.origin, s.playthrough_mode, turn, "cultivate_while_succession", "modal_bypass", "cultivate succeeded during STATUS_SUCCESSION", [])
					return {"action": "boundary_cultivate_during_succession", "family": "boundary", "result": blk_r, "just_died": false}
				var opts: Dictionary = s.succession_options()
				var heirs: Array = Array(opts.get("heirs", []))
				var aff_heir: String = ""
				for h in heirs:
					if h is Dictionary and bool((h as Dictionary).get("affordable", false)):
						aff_heir = str((h as Dictionary).get("id", ""))
						break
				var sr: Dictionary
				var act_s: String
				if aff_heir != "" and frng.randf() < 0.5:
					sr = s.succeed_heir(aff_heir)
					act_s = "succeed_heir(%s)" % aff_heir
				else:
					sr = s.succeed_rebirth({"origin": ORIGINS[(seed_idx + turn) % ORIGINS.size()]})
					act_s = "succeed_rebirth"
				if bool(sr.get("ok", false)):
					stats.successions_tested += 1
				return {"action": act_s, "family": "succession", "result": sr, "just_died": false}
			var er: Dictionary = s.cultivate(1)
			return {"action": "cultivate_after_end", "family": "boundary", "result": er, "just_died": false}

		# 2) Pending Destiny Perk Offer
		if not s.pending_perk_offer.is_empty():
			if frng.randf() < 0.2:
				var br: Dictionary = s.commit_perk("invalid_perk_999")
				if bool(br.get("ok", false)):
					_record_anomaly(s.seed_value, s.player.origin, s.playthrough_mode, turn, "commit_perk(bad)", "boundary_accept", "commit_perk accepted invalid perk", [])
				var br2: Dictionary = s.cultivate(1)
				if bool(br2.get("ok", false)):
					_record_anomaly(s.seed_value, s.player.origin, s.playthrough_mode, turn, "cultivate_during_perk", "modal_bypass", "cultivate succeeded while perk offer pending", [])
			var pid: String = str(s.pending_perk_offer[frng.randi_range(0, s.pending_perk_offer.size() - 1)])
			var pr: Dictionary = s.commit_perk(pid)
			return {"action": "commit_perk(%s)" % pid, "family": "perk", "result": pr, "just_died": was_alive and s.life_over}

		# 3) Pending Way Glimpse
		if s.has_pending_way_glimpse():
			if frng.randf() < 0.2:
				var bw: Dictionary = s.way_pick_glimpse("nonexistent_way_xyz")
				if bool(bw.get("ok", false)):
					_record_anomaly(s.seed_value, s.player.origin, s.playthrough_mode, turn, "way_pick_glimpse(bad)", "boundary_accept", "way_pick_glimpse accepted invalid way", [])
			var offer: Array = Array(s.pending_way_glimpse.get("offer", []))
			var pick: String = ""
			if not offer.is_empty() and frng.randf() < 0.8:
				pick = str(offer[frng.randi_range(0, offer.size() - 1)])
			var wr: Dictionary = s.way_pick_glimpse(pick)
			return {"action": "way_pick_glimpse(%s)" % (pick if pick != "" else "decline"), "family": "dao_glimpse", "result": wr, "just_died": was_alive and s.life_over}

		# 4) Pending Event
		if s.has_pending_event():
			if frng.randf() < 0.15:
				var be1: Dictionary = s.choose(-1)
				var be2: Dictionary = s.choose(999)
				var be3: Dictionary = s.cultivate(1)
				if bool(be1.get("ok", false)) or bool(be2.get("ok", false)):
					_record_anomaly(s.seed_value, s.player.origin, s.playthrough_mode, turn, "choose(oob)", "boundary_accept", "choose accepted out-of-bounds index", [])
				if bool(be3.get("ok", false)):
					_record_anomaly(s.seed_value, s.player.origin, s.playthrough_mode, turn, "cultivate_during_event", "modal_bypass", "cultivate succeeded during pending event", [])
			var choices: Array = Array(s.pending_event.get("choices", []))
			var valid_idxs: Array = []
			for ci in choices.size():
				var chk: Dictionary = s.resolver.can_choose(s.player, s.pending_event, ci)
				if bool(chk.get("ok", false)):
					valid_idxs.append(ci)
			var pick_idx: int = valid_idxs[frng.randi_range(0, valid_idxs.size() - 1)] if not valid_idxs.is_empty() else 0
			var cr: Dictionary = s.choose(pick_idx)
			return {"action": "choose(%d)" % pick_idx, "family": "event_choice", "result": cr, "just_died": was_alive and s.life_over}

		# 5) Pending Mercy
		if s.has_pending_mercy():
			if frng.randf() < 0.15:
				var bm: Dictionary = s.cultivate(1)
				if bool(bm.get("ok", false)):
					_record_anomaly(s.seed_value, s.player.origin, s.playthrough_mode, turn, "cultivate_during_mercy", "modal_bypass", "cultivate succeeded during pending mercy", [])
			var kill_flag: bool = frng.randf() < 0.4
			var mr: Dictionary = s.choose_mercy(kill_flag)
			return {"action": "choose_mercy(%s)" % str(kill_flag), "family": "mercy", "result": mr, "just_died": was_alive and s.life_over}

		# 6) Pending Tribulation Reward
		if not s.pending_tribulation_reward.is_empty():
			var tchoices: Array = Array(s.pending_tribulation_reward.get("choices", []))
			var tidx: int = frng.randi_range(0, maxi(0, tchoices.size() - 1))
			var tr: Dictionary = s.claim_tribulation_reward(tidx)
			return {"action": "claim_tribulation_reward(%d)" % tidx, "family": "tribulation_reward", "result": tr, "just_died": was_alive and s.life_over}

		# 7) Normal turn: if at bottleneck, prioritize breakthrough (or bare attempt sometimes)
		if CultivationRules.at_bottleneck(s.player, gd) and frng.randf() < 0.6:
			var _pv: Dictionary = s.breakthrough_preview()
			var _tpv: Dictionary = s.tribulation_preview()
			stats.breakthroughs_attempted += 1
			var confirm_bare: bool = frng.randf() < 0.35
			var bt: Dictionary = s.breakthrough(confirm_bare, null, false)
			if bool(bt.get("ok", false)) and bool(bt.get("success", false)):
				stats.breakthroughs_succeeded += 1
			return {"action": "breakthrough(%s)" % str(confirm_bare), "family": "breakthrough", "result": bt, "just_died": was_alive and s.life_over}

		# 8) Boundary/edge-case probes (~15% of normal turns)
		if frng.randf() < 0.15:
			var out_b: Dictionary = _run_boundary_probe(s, frng)
			out_b["just_died"] = was_alive and s.life_over
			return out_b

		# 9) Randomized valid/state-aware gameplay actions
		var roll: float = frng.randf()
		var out: Dictionary
		if roll < 0.22:
			var seasons_n: int = frng.randi_range(1, 3)
			out = {"action": "cultivate(%d)" % seasons_n, "family": "cultivate", "result": s.cultivate(seasons_n)}
		elif roll < 0.30:
			var years_n: int = frng.randi_range(1, 2)
			out = {"action": "closed_door(%d)" % years_n, "family": "closed_door", "result": s.closed_door(years_n)}
		elif roll < 0.35:
			out = _do_retreat(s, frng)
		elif roll < 0.45:
			out = {"action": "explore()", "family": "explore", "result": s.explore()}
		elif roll < 0.55:
			out = _do_travel(s, frng)
		elif roll < 0.62:
			out = _do_sect(s, frng)
		elif roll < 0.72:
			out = _do_craft_or_item(s, frng)
		elif roll < 0.84:
			out = _do_market(s, frng)
		elif roll < 0.92:
			out = _do_dao_or_mastery(s, frng)
		else:
			out = _do_formations_projects_or_npc(s, frng)

		out["just_died"] = was_alive and s.life_over
		return out


	func _run_boundary_probe(s: GameSession, frng: RandomNumberGenerator) -> Dictionary:
		var kind: int = frng.randi_range(0, 14)
		match kind:
			0:
				return {"action": "boundary:cultivate(-3)", "family": "boundary", "result": s.cultivate(-3)}
			1:
				return {"action": "boundary:closed_door(0)", "family": "boundary", "result": s.closed_door(0)}
			2:
				return {"action": "boundary:travel(bad)", "family": "boundary", "result": s.travel("no_such_place_xyz", "ground")}
			3:
				return {"action": "boundary:travel(self)", "family": "boundary", "result": s.travel(s.player.location_id, "flight")}
			4:
				return {"action": "boundary:teleport(bad)", "family": "boundary", "result": s.teleport("bad_city_99")}
			5:
				return {"action": "boundary:buy_bulk(bad,-1)", "family": "boundary", "result": s.buy_bulk("nonexistent_item", -1)}
			6:
				return {"action": "boundary:sell(bad)", "family": "boundary", "result": s.sell("nonexistent_item")}
			7:
				return {"action": "boundary:pawn_item(bad)", "family": "boundary", "result": s.pawn_item("nonexistent_item")}
			8:
				return {"action": "boundary:craft(bad)", "family": "boundary", "result": s.craft("nonexistent_recipe")}
			9:
				return {"action": "boundary:join_sect(bad)", "family": "boundary", "result": s.join_sect("nonexistent_sect")}
			10:
				return {"action": "boundary:tree_allocate(-99)", "family": "boundary", "result": s.tree_allocate(-99, false)}
			11:
				return {"action": "boundary:tree_mastery_apply(bad)", "family": "boundary", "result": s.tree_mastery_apply({"999999": "bad_mastery"})}
			12:
				return {"action": "boundary:way_apply(bad)", "family": "boundary", "result": s.way_apply("bad_way", [1, 2])}
			13:
				return {"action": "boundary:formation_build(bad)", "family": "boundary", "result": s.formation_build("bad_formation")}
			_:
				return {"action": "boundary:pledge_gp(bad,-10)", "family": "boundary", "result": s.pledge_great_project("bad_place", -10)}


	func _do_retreat(s: GameSession, frng: RandomNumberGenerator) -> Dictionary:
		var recipes: Array = gd.recipes()
		var rid: String = ""
		if not recipes.is_empty() and frng.randf() < 0.5:
			var rec: Dictionary = recipes[frng.randi_range(0, recipes.size() - 1)]
			rid = str(rec.get("id", ""))
		var _pv: Dictionary = s.preview_retreat_until_ripe(rid)
		var r: Dictionary = s.retreat_until_ripe(rid)
		if not bool(r.get("ok", false)):
			# Fallback to cultivate(1) if no herbs planted yet so turns keep progressing
			return {"action": "retreat_until_ripe(%s)->cultivate(1)" % rid, "family": "retreat", "result": r}
		return {"action": "retreat_until_ripe(%s)" % rid, "family": "retreat", "result": r}


	func _do_travel(s: GameSession, frng: RandomNumberGenerator) -> Dictionary:
		var sub: float = frng.randf()
		if sub < 0.15:
			return {"action": "search()", "family": "search", "result": s.search()}
		var kp: Array = GameQuery.known_places(s)
		var dest_id: String = ""
		if not kp.is_empty():
			var candidates: Array = []
			for p in kp:
				if p is Dictionary and str((p as Dictionary).get("id", "")) != s.player.location_id:
					candidates.append(str((p as Dictionary).get("id", "")))
			if not candidates.is_empty():
				dest_id = str(candidates[frng.randi_range(0, candidates.size() - 1)])
		if dest_id == "":
			var all_p: Array = s.db.all("places")
			if not all_p.is_empty():
				dest_id = str(all_p[frng.randi_range(0, all_p.size() - 1)].id)
		if sub < 0.30 and dest_id != "":
			var _tf: Dictionary = s.teleport_fee(dest_id)
			return {"action": "teleport(%s)" % dest_id, "family": "teleport", "result": s.teleport(dest_id)}
		var how: String = "flight" if (s.player.realm_index >= 1 and frng.randf() < 0.5) else "ground"
		var _pv: Dictionary = s.preview_travel(dest_id, how)
		return {"action": "travel(%s,%s)" % [dest_id, how], "family": "travel", "result": s.travel(dest_id, how)}


	func _do_sect(s: GameSession, frng: RandomNumberGenerator) -> Dictionary:
		var sub: float = frng.randf()
		if sub < 0.35:
			return {"action": "mission()", "family": "mission", "result": s.mission()}
		elif sub < 0.55:
			return {"action": "sect_status()", "family": "sect", "result": s.sect_status()}
		elif sub < 0.75:
			if s.player.sect_id == "":
				return {"action": "join_sect()", "family": "sect", "result": s.join_sect("")}
			return {"action": "promote()", "family": "sect", "result": s.promote()}
		elif sub < 0.90:
			var sid: String = ""
			var sects: Array = s.db.all("sects")
			if not sects.is_empty():
				sid = str(sects[frng.randi_range(0, sects.size() - 1)].id)
			if s.player.sect_id != "" and frng.randf() < 0.35:
				var provs: Array = s.db.all("provinces")
				var vid: String = str(provs[frng.randi_range(0, provs.size() - 1)].id) if not provs.is_empty() else "v1"
				return {"action": "fund_building(%s,road)" % vid, "family": "sect", "result": s.fund_building(vid, "road")}
			return {"action": "join_sect(%s)" % sid, "family": "sect", "result": s.join_sect(sid)}
		else:
			var desert: bool = frng.randf() < 0.25
			return {"action": "leave_sect(%s)" % str(desert), "family": "sect", "result": s.leave_sect(desert)}


	func _do_craft_or_item(s: GameSession, frng: RandomNumberGenerator) -> Dictionary:
		var sub: float = frng.randf()
		if sub < 0.15:
			var herbs: Array = gd.herbs()
			var hid: String = str(herbs[frng.randi_range(0, herbs.size() - 1)].get("id", "")) if not herbs.is_empty() else ""
			return {"action": "plant(%s)" % hid, "family": "field", "result": s.plant(hid)}
		elif sub < 0.25:
			return {"action": "harvest(-1)", "family": "field", "result": s.harvest(-1)}
		elif sub < 0.35:
			return {"action": "apply_plant_plan()", "family": "field", "result": s.apply_plant_plan("")}
		elif sub < 0.50:
			var recs: Array = gd.recipes()
			var rid: String = str(recs[frng.randi_range(0, recs.size() - 1)].get("id", "")) if not recs.is_empty() else ""
			return {"action": "craft(%s)" % rid, "family": "craft", "result": s.craft(rid)}
		elif sub < 0.65:
			var bases_v: Variant = gd.artifacts_file().get("bases", [])
			var designs: Array = bases_v if bases_v is Array else []
			var did: String = str(designs[frng.randi_range(0, designs.size() - 1)].get("id", "")) if not designs.is_empty() else "phi_kiem"
			return {"action": "refine(%s)" % did, "family": "refine", "result": s.refine(did, -1)}
		elif sub < 0.75:
			var tal_view: Dictionary = GameQuery.talismans(s)
			var templates_v: Variant = tal_view.get("templates", [])
			var templates: Array = templates_v if templates_v is Array else []
			var tid: String = str(templates[0].get("id", "pha_canh")) if not templates.is_empty() and templates[0] is Dictionary else "pha_canh"
			return {"action": "draw_talisman(%s)" % tid, "family": "talisman", "result": s.draw_talisman(tid)}
		else:
			# Use, equip, unequip, or learn from owned items
			var inv: Array = s.db.items_of(s.player.id)
			if not inv.is_empty():
				var it: Dictionary = inv[frng.randi_range(0, inv.size() - 1)]
				var iid: String = str(it.get("id", ""))
				var kind: String = str(it.get("kind", ""))
				if kind in ["pill", "treasure"]:
					return {"action": "use_item(%s)" % iid, "family": "item", "result": s.use_item(iid)}
				elif kind == "artifact":
					if s.player.equipped.has(iid):
						if frng.randf() < 0.5:
							return {"action": "nurture(%s)" % iid, "family": "item", "result": s.nurture(iid)}
						return {"action": "unequip(%s)" % iid, "family": "item", "result": s.unequip(iid)}
					return {"action": "equip(%s)" % iid, "family": "item", "result": s.equip(iid)}
				elif kind == "cong_phap":
					return {"action": "learn(%s)" % iid, "family": "item", "result": s.learn(iid)}
			return {"action": "cultivate(1)", "family": "cultivate", "result": s.cultivate(1)}


	func _do_market(s: GameSession, frng: RandomNumberGenerator) -> Dictionary:
		var mv: Dictionary = GameQuery.market_view(s)
		var sub: float = frng.randf()
		if sub < 0.25:
			var buy_rows: Array = Array(mv.get("buy", mv.get("items", [])))
			if not buy_rows.is_empty() and buy_rows[0] is Dictionary:
				var pick: Dictionary = buy_rows[frng.randi_range(0, buy_rows.size() - 1)]
				var iid: String = str(pick.get("id", pick.get("item_id", "")))
				if iid != "":
					if frng.randf() < 0.3:
						return {"action": "buy_bulk(%s,2)" % iid, "family": "market", "result": s.buy_bulk(iid, 2)}
					return {"action": "buy(%s)" % iid, "family": "market", "result": s.buy(iid)}
		elif sub < 0.45:
			var inv: Array = s.db.items_of(s.player.id)
			if not inv.is_empty():
				var it: Dictionary = inv[frng.randi_range(0, inv.size() - 1)]
				var iid: String = str(it.get("id", ""))
				if str(it.get("kind", "")) == "talisman" and frng.randf() < 0.5:
					return {"action": "sell_phu_bao(%s)" % iid, "family": "market", "result": s.sell_phu_bao_collector(iid)}
				if frng.randf() < 0.35:
					return {"action": "pawn_item(%s)" % iid, "family": "market_pawn", "result": s.pawn_item(iid)}
				if frng.randf() < 0.3:
					return {"action": "sell_bulk(%s,1)" % iid, "family": "market", "result": s.sell_bulk(iid, 1)}
				return {"action": "sell(%s)" % iid, "family": "market", "result": s.sell(iid)}
		elif sub < 0.60:
			var pav_v: Variant = mv.get("pavilion", {})
			var pav: Dictionary = pav_v if pav_v is Dictionary else {}
			var sc_v: Variant = pav.get("showcase", [])
			var showcase: Array = sc_v if sc_v is Array else []
			if not showcase.is_empty() and showcase[0] is Dictionary:
				var sc: Dictionary = showcase[frng.randi_range(0, showcase.size() - 1)]
				var sid: String = str(sc.get("id", sc.get("item_id", "")))
				if sid != "":
					return {"action": "buy_showcase(%s)" % sid, "family": "market_pavilion", "result": s.buy_showcase(sid, true)}
			return {"action": "collect_claim_box()", "family": "market_auction", "result": s.collect_claim_box()}
		elif sub < 0.78:
			# Barter attempt with an NPC at location
			var people: Array = GameQuery.people_at(s, s.player.location_id)
			if not people.is_empty() and people[0] is Dictionary:
				var npc_id: String = str((people[0] as Dictionary).get("id", ""))
				var bv: Dictionary = GameQuery.barter_view(s, npc_id)
				var p_inv: Array = Array(bv.get("player_items", []))
				var n_inv: Array = Array(bv.get("npc_items", []))
				var p_ids: Array = [str(p_inv[0].get("id", ""))] if not p_inv.is_empty() and p_inv[0] is Dictionary else []
				var n_ids: Array = [str(n_inv[0].get("id", ""))] if not n_inv.is_empty() and n_inv[0] is Dictionary else []
				return {"action": "commit_barter(%s)" % npc_id, "family": "market_barter", "result": s.commit_barter(npc_id, p_ids, n_ids, "player", 0, true)}
		else:
			# Auctions: find any announced/open auction in db
			var aucs: Array = s.db.all("auctions")
			for raw_a in aucs:
				if raw_a is Dictionary:
					var a: Dictionary = raw_a as Dictionary
					var aid: String = str(a.get("id", ""))
					var st: String = str(a.get("status", ""))
					if st == "open" and str(a.get("place_id", "")) == s.player.location_id:
						var enter_r: Dictionary = s.auction_enter(aid)
						if bool(enter_r.get("ok", false)):
							var av: Dictionary = GameQuery.auction_view(s, aid)
							var min_bid: int = int(av.get("min_next_bid", av.get("current_bid", 10)))
							if s.player.linh_thach >= min_bid and frng.randf() < 0.5:
								var br: Dictionary = s.auction_bid(aid, min_bid)
								s.auction_leave(aid)
								return {"action": "auction_bid(%s,%d)+leave" % [aid, min_bid], "family": "market_auction", "result": br}
							var pr: Dictionary = s.auction_pass(aid)
							s.auction_leave(aid)
							return {"action": "auction_pass(%s)+leave" % aid, "family": "market_auction", "result": pr}
						return {"action": "auction_enter(%s)" % aid, "family": "market_auction", "result": enter_r}
					elif st == "announced":
						var inv2: Array = s.db.items_of(s.player.id)
						if not inv2.is_empty():
							var cid: String = str(inv2[0].get("id", ""))
							return {"action": "consign_auction(%s,%s)" % [aid, cid], "family": "market_auction", "result": s.consign_auction_item(aid, cid, 50)}
		return {"action": "collect_claim_box()", "family": "market", "result": s.collect_claim_box()}


	func _do_dao_or_mastery(s: GameSession, frng: RandomNumberGenerator) -> Dictionary:
		var sub: float = frng.randf()
		if sub < 0.15 and s.player.tree_nodes.size() == 1:
			var starts: Array = s.tree_starts()
			if not starts.is_empty():
				var sk: String = str(starts[frng.randi_range(0, starts.size() - 1)].get("key", ""))
				return {"action": "tree_choose_start(%s)" % sk, "family": "dao_do", "result": s.tree_choose_start(sk)}
		if sub < 0.65:
			if s.player.tree_points > 0:
				var open_set: Dictionary = {}
				for nid in s.player.tree_nodes:
					open_set[int(nid)] = true
				var adj: Array = []
				for nid in s.player.tree_nodes:
					for nb in tree.neighbors(int(nid)):
						if not open_set.has(int(nb)):
							var ck: Dictionary = tree.can_allocate(s.player, int(nb), gd)
							if bool(ck.get("ok", false)):
								adj.append(int(nb))
				if not adj.is_empty():
					var pick_n: int = int(adj[frng.randi_range(0, adj.size() - 1)])
					return {"action": "tree_allocate(%d)" % pick_n, "family": "dao_do", "result": s.tree_allocate(pick_n, false)}
			return {"action": "tree_allocate(0)", "family": "dao_do", "result": s.tree_allocate(0, false)}
		elif sub < 0.85:
			if not s.player.ways_unlocked.is_empty():
				var wid: String = str(s.player.ways_unlocked[frng.randi_range(0, s.player.ways_unlocked.size() - 1)])
				var opened: Array = Array(s.player.way_nodes_open.get(wid, [0]))
				var open_w: Dictionary = {}
				for wn in opened:
					open_w[int(wn)] = true
				var cands: Array = []
				for wn in opened:
					for nb in DaoWay.neighbors(gd, wid, int(wn)):
						if not open_w.has(int(nb)):
							cands.append(int(nb))
				if not cands.is_empty():
					var w_pick: int = int(cands[frng.randi_range(0, cands.size() - 1)])
					return {"action": "way_apply(%s,[%d])" % [wid, w_pick], "family": "dao", "result": s.way_apply(wid, [w_pick])}
			return {"action": "way_apply(none)", "family": "dao", "result": s.way_apply("", [])}
		else:
			# Attempt mastery apply if points available (or probe with empty picks)
			var rem: int = DaoDoMastery.points_unspent(s.player, gd)
			if rem > 0:
				var unlocked: Array = DaoDoMastery.unlocked_clusters(s.player, tree)
				var cands: Array = unlocked if not unlocked.is_empty() else DaoDoMastery.non_keystone_clusters(tree)
				if not cands.is_empty():
					var cid: int = int(cands[frng.randi_range(0, cands.size() - 1)])
					var grp: String = DaoDoMastery.cluster_group(tree, cid)
					var opts_m: Array = DaoDoMastery.group_options(gd, grp)
					if not opts_m.is_empty() and opts_m[0] is Dictionary:
						var mid: String = str((opts_m[0] as Dictionary).get("id", ""))
						return {"action": "tree_mastery_apply(%d:%s)" % [cid, mid], "family": "dao_do_mastery", "result": s.tree_mastery_apply({str(cid): mid})}
			return {"action": "tree_mastery_apply({})", "family": "dao_do_mastery", "result": s.tree_mastery_apply({})}


	func _do_formations_projects_or_npc(s: GameSession, frng: RandomNumberGenerator) -> Dictionary:
		var sub: float = frng.randf()
		if sub < 0.25:
			var forms: Array = Array(gd.file("crafting_formations").get("formations", []))
			var fid: String = str(forms[frng.randi_range(0, forms.size() - 1)].get("id", "tu_linh")) if not forms.is_empty() else "tu_linh"
			return {"action": "formation_build(%s)" % fid, "family": "formation", "result": s.formation_build(fid)}
		elif sub < 0.40:
			var slot_n: String = "foreseen" if frng.randf() < 0.5 else "ambush"
			var diag_id: String = ""
			if not s.player.known_diagrams.is_empty() and frng.randf() < 0.7:
				diag_id = str(s.player.known_diagrams[0].get("id", ""))
			return {"action": "set_diagram_preset(%s,%s)" % [slot_n, diag_id], "family": "formation", "result": s.set_diagram_preset(slot_n, diag_id)}
		elif sub < 0.60:
			# Great projects
			var gps: Array = GameQuery.map_great_projects(s)
			if not gps.is_empty():
				var gp: Dictionary = gps[frng.randi_range(0, gps.size() - 1)]
				var gpid: String = str(gp.get("place_id", ""))
				var roll_gp: float = frng.randf()
				if roll_gp < 0.4:
					return {"action": "pledge_gp(%s,10)" % gpid, "family": "great_project", "result": s.pledge_great_project(gpid, 10)}
				elif roll_gp < 0.7:
					return {"action": "toggle_gp(%s)" % gpid, "family": "great_project", "result": s.toggle_great_project_access(gpid, frng.randf() < 0.5)}
				else:
					return {"action": "start_gp_work(%s)" % gpid, "family": "great_project", "result": s.start_great_project_work(gpid, "stage", "")}
			return {"action": "raise_abode()", "family": "abode", "result": s.raise_abode()}
		elif sub < 0.78:
			var roll_ab: float = frng.randf()
			if roll_ab < 0.35:
				return {"action": "raise_abode()", "family": "abode", "result": s.raise_abode()}
			elif roll_ab < 0.70:
				return {"action": "take_residence(1)", "family": "abode", "result": s.take_residence(1, false)}
			else:
				return {"action": "claim_abode()", "family": "abode", "result": s.claim_abode()}
		else:
			var people: Array = GameQuery.people_at(s, s.player.location_id)
			if not people.is_empty() and people[0] is Dictionary:
				var pid: String = str((people[0] as Dictionary).get("id", ""))
				if frng.randf() < 0.5:
					return {"action": "greet(%s)" % pid, "family": "npc_interact", "result": s.greet(pid)}
				return {"action": "talk(%s)" % pid, "family": "npc_interact", "result": s.talk(pid, "Đạo hữu khỏe chứ?")}
			return {"action": "cultivate(1)", "family": "cultivate", "result": s.cultivate(1)}


	func _check_invariants(
		s: GameSession,
		seed_v: int,
		origin: String,
		mode: String,
		turn: int,
		action_desc: String,
		history: Array,
		force_money_check: bool = true,
		action_family: String = "",
		action_ok: bool = true
	) -> void:
		if s == null or s.player == null or s.db == null:
			_record_anomaly(seed_v, origin, mode, turn, action_desc, "null_core", "session/player/db is null", history)
			return
		var p: Character = s.player

		# 1. Finite numeric checks on player
		var floats := {
			"age": p.age,
			"tu_vi": p.tu_vi,
			"lifespan_bonus": p.lifespan_bonus,
			"vitality": p.vitality,
			"dan_doc": p.dan_doc,
			"tam_ma": p.tam_ma,
			"season_time_used": s.season_time_used,
		}
		for k in floats.keys():
			var v: float = float(floats[k])
			if is_nan(v) or is_inf(v):
				_record_anomaly(seed_v, origin, mode, turn, action_desc, "nan_or_inf", "player.%s is %s" % [str(k), str(v)], history)

		# 2. Bounds checks
		if p.linh_thach < 0:
			_record_anomaly(seed_v, origin, mode, turn, action_desc, "negative_money", "player.linh_thach = %d" % p.linh_thach, history)
		if p.age < 0.0:
			_record_anomaly(seed_v, origin, mode, turn, action_desc, "negative_age", "player.age = %.4f" % p.age, history)
		if p.tu_vi < -1e-6:
			_record_anomaly(seed_v, origin, mode, turn, action_desc, "negative_tu_vi", "player.tu_vi = %.4f" % p.tu_vi, history)
		if p.vitality < -1e-6 or p.vitality > 1.0 + 1e-6:
			_record_anomaly(seed_v, origin, mode, turn, action_desc, "vitality_bounds", "player.vitality = %.6f" % p.vitality, history)
		if p.dan_doc < -1e-6 or p.dan_doc > 100.0 + 1e-6:
			_record_anomaly(seed_v, origin, mode, turn, action_desc, "dan_doc_bounds", "player.dan_doc = %.6f" % p.dan_doc, history)
		if p.tam_ma < -1e-6 or p.tam_ma > 100.0 + 1e-6:
			_record_anomaly(seed_v, origin, mode, turn, action_desc, "tam_ma_bounds", "player.tam_ma = %.6f" % p.tam_ma, history)
		if p.realm_index < 0 or p.realm_index >= gd.realms().size():
			_record_anomaly(seed_v, origin, mode, turn, action_desc, "realm_bounds", "player.realm_index = %d" % p.realm_index, history)
		if p.stage < 0 or p.stage > 3:
			_record_anomaly(seed_v, origin, mode, turn, action_desc, "stage_bounds", "player.stage = %d" % p.stage, history)
		if p.level < 1 or p.level > p.level_peak:
			_record_anomaly(seed_v, origin, mode, turn, action_desc, "level_bounds", "level=%d level_peak=%d" % [p.level, p.level_peak], history)
		if p.tree_points < 0:
			_record_anomaly(seed_v, origin, mode, turn, action_desc, "negative_tree_points", "tree_points = %d" % p.tree_points, history)
		if s.karma < 0:
			_record_anomaly(seed_v, origin, mode, turn, action_desc, "negative_karma", "karma = %d" % s.karma, history)
		var spy: int = maxi(1, int(gd.cultivation_rules().seasons_per_year))
		if s.season < 0 or s.season >= spy:
			_record_anomaly(seed_v, origin, mode, turn, action_desc, "season_bounds", "season = %d (spy=%d)" % [s.season, spy], history)

		# 3. Playthrough state-tuple invariants
		if s.playthrough_status == KarmicRules.STATUS_ACTIVE:
			if s.life_over or not p.alive:
				_record_anomaly(seed_v, origin, mode, turn, action_desc, "state_tuple", "ACTIVE with life_over=%s alive=%s" % [str(s.life_over), str(p.alive)], history)
		elif s.playthrough_status == KarmicRules.STATUS_SUCCESSION:
			if not s.life_over or p.alive or s.playthrough_mode != KarmicRules.MODE_CONTINUE:
				_record_anomaly(seed_v, origin, mode, turn, action_desc, "state_tuple", "SUCCESSION invalid: mode=%s life_over=%s alive=%s" % [s.playthrough_mode, str(s.life_over), str(p.alive)], history)
		elif s.playthrough_status == KarmicRules.STATUS_ENDED:
			if not s.life_over or p.alive:
				_record_anomaly(seed_v, origin, mode, turn, action_desc, "state_tuple", "ENDED with life_over=%s alive=%s" % [str(s.life_over), str(p.alive)], history)
		else:
			_record_anomaly(seed_v, origin, mode, turn, action_desc, "state_tuple", "Unknown playthrough_status=%s" % s.playthrough_status, history)

		# 4. WorldDB referential integrity
		if not s.db.has_record("people", p.id):
			_record_anomaly(seed_v, origin, mode, turn, action_desc, "missing_player_rec", "db missing player %s" % p.id, history)
		if p.location_id == "" or not s.db.has_record("places", p.location_id):
			_record_anomaly(seed_v, origin, mode, turn, action_desc, "bad_location_ref", "invalid player.location_id='%s'" % p.location_id, history)
		if p.home_id != "" and not s.db.has_record("places", p.home_id):
			_record_anomaly(seed_v, origin, mode, turn, action_desc, "bad_home_ref", "invalid player.home_id='%s'" % p.home_id, history)
		if p.sect_id != "" and not s.db.has_record("sects", p.sect_id):
			_record_anomaly(seed_v, origin, mode, turn, action_desc, "bad_sect_ref", "invalid player.sect_id='%s'" % p.sect_id, history)
		for eq_id in p.equipped:
			var eq_s: String = str(eq_id)
			var it: Dictionary = s.db.get_record("items", eq_s)
			if it.is_empty():
				_record_anomaly(seed_v, origin, mode, turn, action_desc, "dangling_equipped", "equipped item missing: %s" % eq_s, history)
			elif str(it.get("owner_id", "")) != p.id:
				_record_anomaly(seed_v, origin, mode, turn, action_desc, "equipped_owner", "equipped item %s owned by %s != %s" % [eq_s, str(it.get("owner_id", "")), p.id], history)
		for b_id in p.beasts:
			if not s.db.has_record("people", str(b_id)):
				_record_anomaly(seed_v, origin, mode, turn, action_desc, "dangling_beast", "beast missing: %s" % str(b_id), history)

		# 5. World-wide money bounds & MoneyLedger conservation
		for sr in s.db.all("sects"):
			var tr: float = float(sr.get("treasury", 0.0))
			if is_nan(tr) or is_inf(tr) or tr < -1e-3:
				_record_anomaly(seed_v, origin, mode, turn, action_desc, "sect_treasury_invalid", "sect %s treasury=%s" % [str(sr.get("id", "")), str(tr)], history)
		for mr in s.db.all(MoneyLedger.TABLE):
			if str(mr.get("id", "")) == MoneyLedger.BOOKS:
				continue
			var bal: float = float(mr.get("balance", 0.0))
			if is_nan(bal) or is_inf(bal) or bal < -1e-3:
				_record_anomaly(seed_v, origin, mode, turn, action_desc, "pool_balance_invalid", "money %s balance=%s" % [str(mr.get("id", "")), str(bal)], history)

		if s.db.count(WorldEconomy.TABLE) > 0 and s.db.has_record(MoneyLedger.TABLE, MoneyLedger.BOOKS):
			var cur_s: int = s.season_index()
			var skip_money_check: bool = (
				fast_money_check
				and not force_money_check
				and cur_s == _last_money_check_season
				and p.linh_thach == _last_money_check_lt
				and (not action_ok or action_family in ["boundary", "dao_do", "dao", "dao_do_mastery"])
			)
			if skip_money_check:
				_money_checks_skipped += 1
			else:
				_money_checks_run += 1
				var ledger := MoneyLedger.new(s.db, s.player)
				var chk: Dictionary = ledger.season_check()
				var gap: float = absf(float(chk.get("gap", 0.0)))
				if is_nan(gap) or is_inf(gap):
					_record_anomaly(seed_v, origin, mode, turn, action_desc, "money_gap_nan", "MoneyLedger gap is NaN/INF", history)
				else:
					if gap > float(stats.max_money_gap):
						stats.max_money_gap = gap
					if gap > MONEY_GAP_TOLERANCE:
						_record_anomaly(seed_v, origin, mode, turn, action_desc, "money_conservation", "MoneyLedger gap=%.6f (m_start=%.2f, m_now=%.2f, minted=%.2f, burned=%.2f, pnet=%.2f)" % [
							float(chk.gap), float(chk.m_start), float(chk.m_now), float(chk.minted), float(chk.burned), float(chk.player_net)
						], history)
				_last_money_check_season = cur_s
				_last_money_check_lt = p.linh_thach

		# 6. StatSheet & GameQuery smoke sanity (must not produce NaN/INF)
		var sh: StatSheet = s.sheet()
		if sh == null:
			_record_anomaly(seed_v, origin, mode, turn, action_desc, "null_sheet", "sheet() returned null", history)
		else:
			var life_total: float = CultivationRules.lifespan(p, gd, sh).total
			if is_nan(life_total) or is_inf(life_total) or life_total <= 0.0:
				_record_anomaly(seed_v, origin, mode, turn, action_desc, "invalid_lifespan", "lifespan=%s" % str(life_total), history)


	func _verify_save_load_roundtrip(s: GameSession, frng: RandomNumberGenerator, seed_v: int, origin: String, mode: String, turn: int, use_disk: bool, history: Array) -> bool:
		var llm2 := LlmService.new(gd)
		llm2.enabled = false
		var s2 := GameSession.new(gd, llm2, tree)
		s2.ratings_background = false

		var lr: Dictionary
		if use_disk:
			var slot: String = "fuzz_slot_%d_%d" % [seed_v, turn]
			var w_err: int = s.save_to_store(store, slot)
			if w_err != OK:
				_record_anomaly(seed_v, origin, mode, turn, "save_to_store", "save_error", "save_to_store returned err=%d" % w_err, history)
				s2.shutdown()
				return false
			lr = s2.load_from_store(store, slot)
			store.delete(slot)
			stats.roundtrips_disk += 1
		else:
			var snap: Dictionary = s.to_dict(true)
			lr = s2.load_dict(snap, false)
			stats.roundtrips_dict += 1

		if not bool(lr.get("ok", false)):
			_record_anomaly(seed_v, origin, mode, turn, "load_roundtrip", "load_fail", "load failed: %s" % str(lr), history)
			s2.shutdown()
			return false

		var diff: String = _compare_sessions(s, s2)
		if diff != "":
			_record_anomaly(seed_v, origin, mode, turn, "roundtrip_compare(disk=%s)" % str(use_disk), "save_load_divergence", diff, history)
			s2.shutdown()
			return false

		# Run 3 deterministic follow-up turns on both sessions and verify identical trajectories!
		for f_step in 3:
			var act_code: String = _apply_deterministic_pair_step(s, s2, frng, f_step)
			stats.deterministic_followups += 1
			var f_diff: String = _compare_sessions(s, s2)
			if f_diff != "":
				_record_anomaly(seed_v, origin, mode, turn, "followup_%d:%s(disk=%s)" % [f_step, act_code, str(use_disk)], "post_load_divergence", f_diff, history)
				s2.shutdown()
				return false
			if s.life_over:
				break

		s2.shutdown()
		return true


	func _verify_succession_save_load(s: GameSession, seed_v: int, origin: String, history: Array) -> void:
		var llm2 := LlmService.new(gd)
		llm2.enabled = false
		var s2 := GameSession.new(gd, llm2, tree)
		s2.ratings_background = false
		var slot: String = "fuzz_succ_%d" % seed_v
		var w_err: int = s.save_to_store(store, slot)
		if w_err != OK:
			_record_anomaly(seed_v, origin, "continue", 120, "save_succession", "save_error", "save_to_store failed err=%d" % w_err, history)
			s2.shutdown()
			return
		var lr: Dictionary = s2.load_from_store(store, slot)
		store.delete(slot)
		stats.roundtrips_disk += 1
		if not bool(lr.get("ok", false)):
			_record_anomaly(seed_v, origin, "continue", 120, "load_succession", "load_fail", "load_from_store during succession failed: %s" % str(lr), history)
			s2.shutdown()
			return
		var diff: String = _compare_sessions(s, s2)
		if diff != "":
			_record_anomaly(seed_v, origin, "continue", 120, "succession_roundtrip_compare", "save_load_divergence", diff, history)
		var o1: Dictionary = s.succession_options()
		var o2: Dictionary = s2.succession_options()
		if int(o1.get("karma", -1)) != int(o2.get("karma", -2)) or Array(o1.get("heirs", [])).size() != Array(o2.get("heirs", [])).size():
			_record_anomaly(seed_v, origin, "continue", 120, "succession_options_compare", "save_load_divergence", "succession_options diverged across save/load", history)
		s2.shutdown()


	func _apply_deterministic_pair_step(s1: GameSession, s2: GameSession, frng: RandomNumberGenerator, f_step: int) -> String:
		if s1.life_over:
			return "skip_life_over"
		if not s1.pending_perk_offer.is_empty():
			var pid: String = str(s1.pending_perk_offer[0])
			s1.commit_perk(pid)
			s2.commit_perk(pid)
			return "commit_perk(%s)" % pid
		if s1.has_pending_way_glimpse():
			var offer: Array = Array(s1.pending_way_glimpse.get("offer", []))
			var wpick: String = str(offer[0]) if not offer.is_empty() else ""
			s1.way_pick_glimpse(wpick)
			s2.way_pick_glimpse(wpick)
			return "way_pick_glimpse(%s)" % wpick
		if s1.has_pending_event():
			var choices: Array = Array(s1.pending_event.get("choices", []))
			var idx: int = 0
			for ci in choices.size():
				if bool(s1.resolver.can_choose(s1.player, s1.pending_event, ci).get("ok", false)):
					idx = ci
					break
			s1.choose(idx)
			s2.choose(idx)
			return "choose(%d)" % idx
		if s1.has_pending_mercy():
			s1.choose_mercy(false)
			s2.choose_mercy(false)
			return "choose_mercy(false)"
		if not s1.pending_tribulation_reward.is_empty():
			s1.claim_tribulation_reward(0)
			s2.claim_tribulation_reward(0)
			return "claim_tribulation_reward(0)"

		if f_step == 1 and frng.randf() < 0.5:
			s1.explore()
			s2.explore()
			return "explore()"
		s1.cultivate(1)
		s2.cultivate(1)
		return "cultivate(1)"


	func _compare_sessions(a: GameSession, b: GameSession) -> String:
		if a.seed_value != b.seed_value:
			return "seed_value %d != %d" % [a.seed_value, b.seed_value]
		if a.rng.seed != b.rng.seed or a.rng.state != b.rng.state:
			return "rng (%d,%d) != (%d,%d)" % [a.rng.seed, a.rng.state, b.rng.seed, b.rng.state]
		if a.year != b.year or a.season != b.season:
			return "clock (%d,%d) != (%d,%d)" % [a.year, a.season, b.year, b.season]
		if a.life_over != b.life_over or a.playthrough_status != b.playthrough_status or a.playthrough_mode != b.playthrough_mode:
			return "status (%s,%s,%s) != (%s,%s,%s)" % [str(a.life_over), a.playthrough_status, a.playthrough_mode, str(b.life_over), b.playthrough_status, b.playthrough_mode]
		if a.karma != b.karma or a.death_reloaded != b.death_reloaded:
			return "karma/reloaded (%d,%s) != (%d,%s)" % [a.karma, str(a.death_reloaded), b.karma, str(b.death_reloaded)]
		if absf(a.season_time_used - b.season_time_used) > 1e-6:
			return "season_time_used %.6f != %.6f" % [a.season_time_used, b.season_time_used]

		var pa: Character = a.player
		var pb: Character = b.player
		if pa.id != pb.id or pa.name != pb.name or pa.alive != pb.alive:
			return "player id/name/alive mismatch"
		if pa.realm_index != pb.realm_index or pa.stage != pb.stage or pa.level != pb.level or pa.level_peak != pb.level_peak:
			return "player cultivation rank mismatch (%d,%d,%d) vs (%d,%d,%d)" % [pa.realm_index, pa.stage, pa.level, pb.realm_index, pb.stage, pb.level]
		if absf(pa.age - pb.age) > 1e-5 or absf(pa.tu_vi - pb.tu_vi) > 1e-3 or pa.linh_thach != pb.linh_thach:
			return "player age/tu_vi/lt (%.5f,%.4f,%d) != (%.5f,%.4f,%d)" % [pa.age, pa.tu_vi, pa.linh_thach, pb.age, pb.tu_vi, pb.linh_thach]
		if absf(pa.vitality - pb.vitality) > 1e-5 or absf(pa.dan_doc - pb.dan_doc) > 1e-5 or absf(pa.tam_ma - pb.tam_ma) > 1e-5:
			return "player vit/dan_doc/tam_ma mismatch"
		if pa.location_id != pb.location_id or pa.home_id != pb.home_id or pa.sect_id != pb.sect_id or pa.sect_rank != pb.sect_rank:
			return "player location/home/sect mismatch (%s,%s,%s) vs (%s,%s,%s)" % [pa.location_id, pa.home_id, pa.sect_id, pb.location_id, pb.home_id, pb.sect_id]
		if pa.tree_points != pb.tree_points or pa.tree_nodes != pb.tree_nodes:
			return "player dao_do mismatch"
		if pa.ways_unlocked != pb.ways_unlocked or not _deep_same(pa.way_nodes_open, pb.way_nodes_open):
			return "player dao mismatch"
		if not _deep_same(pa.dao_do_masteries, pb.dao_do_masteries):
			return "player dao_do_masteries mismatch"
		if pa.equipped != pb.equipped or pa.beasts != pb.beasts:
			return "player equipped/beasts mismatch"
		if a.has_pending_event() != b.has_pending_event() or str(a.pending_event.get("title", "")) != str(b.pending_event.get("title", "")):
			return "pending_event mismatch"
		if a.has_pending_mercy() != b.has_pending_mercy() or str(a.pending_mercy.get("target_id", "")) != str(b.pending_mercy.get("target_id", "")):
			return "pending_mercy mismatch"
		if a.pending_perk_offer != b.pending_perk_offer or not _deep_same(a.pending_way_glimpse, b.pending_way_glimpse):
			return "pending perk/way_glimpse mismatch"

		for tbl in WorldDB.TABLES.keys():
			if a.db.count(tbl) != b.db.count(tbl):
				return "WorldDB table '%s' count %d != %d" % [tbl, a.db.count(tbl), b.db.count(tbl)]

		var ma: float = MoneyLedger.new(a.db, a.player).money_in_world()
		var mb: float = MoneyLedger.new(b.db, b.player).money_in_world()
		if absf(ma - mb) > 1e-2:
			var detail: String = "money_in_world %.4f != %.4f" % [ma, mb]
			for sr in a.db.all("sects"):
				var sid: String = str(sr.get("id", ""))
				var sb: Dictionary = b.db.get_record("sects", sid)
				var ta: float = float(sr.get("treasury", 0.0))
				var tb: float = float(sb.get("treasury", 0.0))
				if absf(ta - tb) > 1e-4:
					detail += " | sect %s: %.4f vs %.4f" % [sid, ta, tb]
					break
			for mr in a.db.all(MoneyLedger.TABLE):
				var mid: String = str(mr.get("id", ""))
				if mid == MoneyLedger.BOOKS:
					continue
				var mb_rec: Dictionary = b.db.get_record(MoneyLedger.TABLE, mid)
				var ba: float = float(mr.get("balance", 0.0))
				var bb: float = float(mb_rec.get("balance", 0.0))
				if absf(ba - bb) > 1e-4:
					detail += " | money %s: %.4f vs %.4f" % [mid, ba, bb]
					break
			a.db.flush_all_purses()
			b.db.flush_all_purses()
			for pr in a.db.living_raw():
				var pid2: String = str(pr.get("id", ""))
				var pb2: Dictionary = b.db.get_record("people", pid2)
				var lta: float = float(pr.get("linh_thach", 0.0))
				var ltb: float = float(pb2.get("linh_thach", 0.0))
				if absf(lta - ltb) > 1e-4:
					detail += " | person %s (alive=%s/%s,is_player=%s/%s): %.4f vs %.4f" % [
						pid2, str(pr.get("alive", "")), str(pb2.get("alive", "")),
						str(pr.get("is_player", "")), str(pb2.get("is_player", "")), lta, ltb
					]
					break
			return detail
		return ""


	static func _first_db_diff(a: GameSession, b: GameSession) -> String:
		var da: Dictionary = a.db.to_dict(true).get("tables", {})
		var db_t: Dictionary = b.db.to_dict(true).get("tables", {})
		for tbl in WorldDB.TABLES.keys():
			var ta: Dictionary = Dictionary(da.get(tbl, {}))
			var tb: Dictionary = Dictionary(db_t.get(tbl, {}))
			if ta.size() != tb.size():
				return "tbl=%s size %d vs %d" % [tbl, ta.size(), tb.size()]
			for k in ta.keys():
				if not tb.has(k):
					return "tbl=%s missing key %s" % [tbl, str(k)]
				if not _deep_same(ta[k], tb[k]):
					var ra: Dictionary = Dictionary(ta[k])
					var rb: Dictionary = Dictionary(tb[k])
					for rk in ra.keys():
						if not rb.has(rk) or not _deep_same(ra[rk], rb[rk]):
							return "tbl=%s rec=%s field=%s: %s vs %s" % [tbl, str(k), str(rk), str(ra[rk]).substr(0, 120), str(rb.get(rk, "<missing>")).substr(0, 120)]
					for rk in rb.keys():
						if not ra.has(rk):
							return "tbl=%s rec=%s extra_b_field=%s: %s" % [tbl, str(k), str(rk), str(rb[rk]).substr(0, 120)]
		return ""


	static func _deep_same(a: Variant, b: Variant) -> bool:
		if a is Dictionary and b is Dictionary:
			if a.size() != b.size():
				return false
			for k in a:
				if not b.has(k) or not _deep_same(a[k], b[k]):
					return false
			return true
		if a is Array and b is Array:
			if a.size() != b.size():
				return false
			for i in a.size():
				if not _deep_same(a[i], b[i]):
					return false
			return true
		if (a is int or a is float) and (b is int or b is float):
			return float(a) == float(b)
		return a == b


	func _record_anomaly(seed_v: int, origin: String, mode: String, turn: int, action_desc: String, category: String, details: String, history: Array) -> void:
		anomalies.append({
			"seed": seed_v,
			"origin": origin,
			"mode": mode,
			"turn": turn,
			"action": action_desc,
			"category": category,
			"details": details,
			"history": history.duplicate(),
		})
