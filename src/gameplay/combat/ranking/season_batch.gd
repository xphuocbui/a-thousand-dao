class_name SeasonBatch
extends RefCounted
## One season's rating work (design/gdd/power-rankings.md Core Rules rules 7, 8, 13, 14, 16; ADR-0003 decisions 4, 6,
## 12): the panel queue in rule 14's order and the pair fights (the Nguyên Anh and Hóa Thần round robin, matchmaking,
## the season's Kết Đan slice), planned on the main thread by [method RatingService.plan_season], run by [method run]
## (on WorkerThreadPool, or inline) and applied by [method RatingService.apply_batch] in rule 13's fixed order.
##
## Running reads only this object's own data, the compiled profiles in it and the prebuilt ladder rungs, never the
## World DB, so it can run on a background thread while the game goes on. Every task writes only its own slot.
##
## Usage:
## [codeblock]
## var batch: SeasonBatch = rs.plan_season(game_seed, season_key, year, season_in_year, player, player_sheet)
## batch.run(true)        # blocking; or batch.start() then batch.finish() around the season
## rs.apply_batch(batch)
## [/codeblock]

## The ADR-0002 keyed-stream prefix of a pair fight (rule 13): "rankf:<game seed>:<season>:<lo id>:<hi id>:<index>".
const PAIR_KEY := "rankf:%d:%d:%s:%s:%d"

## A queued panel: the fighter's id, compiled profile and the panel's settings, filled in at planning.
class PanelJob extends RefCounted:
	var id: String = ""
	var realm: int = 0
	var profile: RefCounted
	var coarse: bool = false
	var warm: bool = false
	var start_k: int = 0
	## The fighter's build signature when it was compiled (stored on the record when the panel applies).
	var sig: String = ""
	## The fighter's panel count when planned; a panel that ran for it since (the player's on-open one) wins.
	var panels_before: int = 0
	## This fighter's panel fight counts per rung this season (rule 13), carried in and continued by the run.
	var counts: Dictionary = {}
	## The most fights this panel can take (PanelSearch.max_fights), for the budget share.
	var max_fights: int = 0
	## Set by the run: {base, probes, fights}; empty when it did not run.
	var result: Dictionary = {}

## A planned pair fight: [member a] sorts before [member b] (rule 13), [member index] counts this pair's fights this
## season in plan order, [member kind] is "rr" (top round robin), "match" or "kd" (Kết Đan round robin).
class PairFight extends RefCounted:
	var a: String = ""
	var b: String = ""
	var index: int = 0
	var kind: String = ""
	var seed: int = 0
	## a's score, set by the run: 1, 0.5 or 0; -1 when it did not run.
	var score: float = -1.0

## A planned `T-2` Market Auction mirror duel (`"m"` wave, market.md Rule 11 & AC-MK-13a): runs strictly outside
## `budget`/`panel_budget` after pair fights and before `pool.end()`, storing `[win_code, a_hp_frac, b_hp_frac]`.
class MirrorEval extends RefCounted:
	var auction_id: String = ""
	var npc_id: String = ""
	var item_id: String = ""
	var id_a: String = ""
	var id_b: String = ""
	var duel_idx: int = 0
	var seed: int = 0
	var swap_sides: bool = false
	## Result set by run(): `[win_code ("A"/"B"/"D"), a_hp_frac, b_hp_frac]`; empty when not run.
	var result: Array = []

var game_seed: int = 0
## The season key every seed uses (GameSession.season_index(); 0 at world generation).
var season: int = 0
## Fights this batch may run, and the share of them panels may use (rule 14).
var budget: int = 0
var panel_budget: int = 0
## Panels in rule 14's order; the run admits them while their worst case fits the panel share.
var panels: Array[PanelJob] = []
## Fighters waiting for a panel this season (Stale or Provisional, the player included); [member panels] holds only
## the first of them a season could admit.
var waiting: int = 0
## PairFight fights in rule 14's order (round robin, matchmaking, Kết Đan slice); the run plays a prefix.
var pairs: Array[PairFight] = []
## `T-2` Market Auction mirror duels (`"m"` wave); executed strictly outside `budget`/`panel_budget`.
var mirrors: Array[MirrorEval] = []
## Compiled fighters of the pair fights and mirror evals, by id.
var profiles: Dictionary = {}
## Set by the run.
var panel_fights: int = 0
var pair_fights: int = 0
var mirror_fights: int = 0
var ran: bool = false
## Each fighter's build file (id -> build file), kept by the planner beside its compiled profile, so worker processes
## can rebuild the fighters exactly (ADR-0003 decision 13).
var builds: Dictionary = {}
## Worker processes for this batch's fights (ADR-0003 decision 13); null runs everything on threads. Set by the planner.
var pool: RatingWorkerPool = null
## Tasks that ran in worker processes, and those that fell back to threads (for measurements and tests).
var worker_tasks: int = 0
var _use_pool := false
var fallback_tasks: int = 0

var _service: RatingService
var _admitted: Array[PanelJob] = []
var _todo: Array[PairFight] = []
var _todo_mirrors: Array[MirrorEval] = []
var _thread: Thread
var _cancelled := false
var _cancel_token: RefCounted = null


func _init(service: RatingService) -> void:
	_service = service


## Appends a `T-2` Market Auction mirror duel (`"m"` wave) to [member mirrors].
func add_mirror(auction_id: String, npc_id: String, item_id: String, duel_idx: int, fight_seed: int, swap_sides: bool) -> MirrorEval:
	var m := MirrorEval.new()
	m.auction_id = auction_id
	m.npc_id = npc_id
	m.item_id = item_id
	m.id_a = npc_id
	m.id_b = "%s|m|%s" % [npc_id, item_id]
	m.duel_idx = duel_idx
	m.seed = fight_seed
	m.swap_sides = swap_sides
	mirrors.append(m)
	return m


## Runs the batch now, blocking: panels in waves (each wave admits the queue's next panels while their worst cases
## fit the panel share left, so the share is never exceeded), then as many pair fights as the budget leaves, in plan
## order, then the `"m"` mirror wave strictly outside `budget`/`panel_budget` and before `pool.end()`.
## [param threaded] spreads each wave over WorkerThreadPool; results are identical either way.
func run(threaded: bool) -> void:
	if _cancel_token == null:
		_cancel_token = FightBackend.make_batch_cancel()
	if _cancelled and _cancel_token != null:
		_cancel_token.call(&"cancel")
	if pool != null and _cancel_token != null:
		pool.set_cancel_token(_cancel_token)
	_use_pool = pool != null and not _cancelled and pool.begin(builds)
	var left: int = panel_budget
	var next := 0
	while next < panels.size() and not _cancelled:
		_admitted = []
		var reserve := 0
		while next < panels.size() and reserve + panels[next].max_fights <= left:
			reserve += panels[next].max_fights
			_admitted.append(panels[next])
			next += 1
		if _admitted.is_empty() or _cancelled:
			break
		_run_panels(threaded)
		if _cancelled:
			break
		for p in _admitted:
			left -= int(p.result.get("fights", 0))
			panel_fights += int(p.result.get("fights", 0))
	_admitted = []
	if not _cancelled:
		var room: int = maxi(0, budget - panel_fights)
		_todo = pairs.slice(0, mini(room, pairs.size()))
		_run_pairs(threaded)
		pair_fights = _todo.size() if not _cancelled else 0
		_todo = []
	if not _cancelled and not mirrors.is_empty():
		_todo_mirrors = mirrors.duplicate()
		_run_mirrors(threaded)
		mirror_fights = 0
		for m in mirrors:
			if not m.result.is_empty():
				mirror_fights += 1
		_todo_mirrors = []
	if _use_pool:
		pool.end()
	_use_pool = false
	ran = true


## Parses a 64-bit integer from a strict signed decimal String, int, or exact IEEE-754 whole-number float
## (ADR-0011 Section 4, ADR-0012). Returns {ok: bool, value: int}.
static func _parse_int64(v: Variant) -> Dictionary:
	var t: int = typeof(v)
	if t == TYPE_INT:
		return {"ok": true, "value": int(v)}
	if t == TYPE_FLOAT:
		if DataRegistry.is_json_int(v):
			return {"ok": true, "value": int(v)}
		return {"ok": false, "value": 0}
	if t == TYPE_STRING:
		var s: String = v
		if s.is_empty() or not s.is_valid_int():
			return {"ok": false, "value": 0}
		var start: int = 1 if (s.unicode_at(0) == 45 or s.unicode_at(0) == 43) else 0
		if start >= s.length():
			return {"ok": false, "value": 0}
		for i in range(start, s.length()):
			var c: int = s.unicode_at(i)
			if c < 48 or c > 57:
				return {"ok": false, "value": 0}
		var norm: String = s.substr(1) if s.unicode_at(0) == 43 else s
		var neg: bool = norm.begins_with("-")
		var digits: String = norm.substr(1) if neg else norm
		while digits.length() > 1 and digits.unicode_at(0) == 48:
			digits = digits.substr(1)
		if digits.length() > 19:
			return {"ok": false, "value": 0}
		if digits.length() == 19:
			var max_digits: String = "9223372036854775808" if neg else "9223372036854775807"
			if digits > max_digits:
				return {"ok": false, "value": 0}
		var n: int = s.to_int()
		var canonical: String = ("-" + digits) if (neg and digits != "0") else digits
		if str(n) != canonical:
			return {"ok": false, "value": 0}
		return {"ok": true, "value": n}
	return {"ok": false, "value": 0}


## The run's results only, for a save (power-rankings.md rule 13; ADR-0011 Section 4: persists both
## rating_pending and mid-season rating_current with 64-bit string seeds, holding no FighterProfiles).
## Call only on a batch that has run. Inverse: [method from_results].
func results_to_dict() -> Dictionary:
	var ps: Array = []
	for p in panels:
		ps.append({"id": p.id, "realm": p.realm, "coarse": p.coarse, "warm": p.warm, "start_k": p.start_k,
			"sig": p.sig, "panels_before": p.panels_before,
			"counts": p.counts.duplicate(true), "result": p.result.duplicate(true)})
	var fs: Array = []
	for f in pairs:
		fs.append([f.a, f.b, f.index, f.kind, f.score, str(f.seed)])
	var ms: Array = []
	for m in mirrors:
		ms.append([m.auction_id, m.npc_id, m.item_id, m.duel_idx, str(m.seed), m.swap_sides, m.result.duplicate()])
	return {"game_seed": str(game_seed), "season": season, "budget": budget, "panel_budget": panel_budget, "waiting": waiting,
		"panel_fights": panel_fights, "pair_fights": pair_fights, "mirror_fights": mirror_fights, "panels": ps, "pairs": fs, "mirrors": ms}


## Validates a serialized SeasonBatch results dictionary before deserializing (ADR-0011 Section 3).
## Returns "" when valid, or an error description when malformed.
static func validate_results(d: Variant) -> String:
	if not (d is Dictionary):
		return "SeasonBatch results must be a Dictionary."
	var data: Dictionary = d
	if data.has("game_seed") and not bool(_parse_int64(data["game_seed"]).ok):
		return "SeasonBatch 'game_seed' must be a 64-bit integer string or exact JSON integer."
	for k in ["season", "budget", "panel_budget", "waiting", "panel_fights", "pair_fights", "mirror_fights"]:
		if data.has(k) and not DataRegistry.is_json_int(data[k]):
			return "SeasonBatch '%s' must be an exact integer." % k
	if data.has("panels"):
		if not (data["panels"] is Array):
			return "SeasonBatch 'panels' must be an Array."
		for pd_v in (data["panels"] as Array):
			if not (pd_v is Dictionary):
				return "SeasonBatch panel entry must be a Dictionary."
			var pd: Dictionary = pd_v
			if not (pd.get("id", null) is String) or not (pd.get("sig", null) is String):
				return "SeasonBatch panel entry requires string 'id' and 'sig'."
			if not DataRegistry.is_json_int(pd.get("realm", null)) or not DataRegistry.is_json_int(pd.get("panels_before", null)):
				return "SeasonBatch panel entry requires exact integer 'realm' and 'panels_before'."
			if not (pd.get("coarse", null) is bool):
				return "SeasonBatch panel entry requires bool 'coarse'."
			if pd.has("warm") and not (pd["warm"] is bool):
				return "SeasonBatch panel entry 'warm' must be a bool."
			if pd.has("start_k") and not DataRegistry.is_json_int(pd["start_k"]):
				return "SeasonBatch panel entry 'start_k' must be an exact integer."
			if not (pd.get("counts", null) is Dictionary) or not (pd.get("result", null) is Dictionary):
				return "SeasonBatch panel entry requires Dictionary 'counts' and 'result'."
	if data.has("pairs"):
		if not (data["pairs"] is Array):
			return "SeasonBatch 'pairs' must be an Array."
		for fd_v in (data["pairs"] as Array):
			if not (fd_v is Array):
				return "SeasonBatch pair entry must be an Array."
			var fd: Array = fd_v
			if fd.size() < 5 or fd.size() > 6:
				return "SeasonBatch pair entry must have 5 or 6 elements."
			if not (fd[0] is String) or not (fd[1] is String) or not (fd[3] is String):
				return "SeasonBatch pair entry requires string fighter ids and kind."
			if not DataRegistry.is_json_int(fd[2]):
				return "SeasonBatch pair entry index must be an exact integer."
			var st: int = typeof(fd[4])
			if (st != TYPE_INT and st != TYPE_FLOAT) or is_nan(float(fd[4])) or is_inf(float(fd[4])):
				return "SeasonBatch pair entry score must be a finite number."
			if fd.size() >= 6 and not bool(_parse_int64(fd[5]).ok):
				return "SeasonBatch pair entry seed must be a 64-bit integer string or exact JSON integer."
	if data.has("mirrors"):
		if not (data["mirrors"] is Array):
			return "SeasonBatch 'mirrors' must be an Array."
		for md_v in (data["mirrors"] as Array):
			if not (md_v is Array):
				return "SeasonBatch mirror entry must be an Array."
			var md: Array = md_v as Array
			if md.size() != 7:
				return "SeasonBatch mirror entry must have 7 elements."
			if not (md[0] is String) or not (md[1] is String) or not (md[2] is String):
				return "SeasonBatch mirror entry requires string auction/npc/item ids."
			if not DataRegistry.is_json_int(md[3]):
				return "SeasonBatch mirror entry duel_idx must be an exact integer."
			if not bool(_parse_int64(md[4]).ok):
				return "SeasonBatch mirror entry seed must be a 64-bit integer string or exact JSON integer."
			if not (md[5] is bool):
				return "SeasonBatch mirror entry swap_sides must be a bool."
			if not (md[6] is Array):
				return "SeasonBatch mirror entry result must be an Array."
			var mr: Array = md[6] as Array
			if not mr.is_empty():
				if mr.size() != 3 or not (mr[0] is String):
					return "SeasonBatch mirror result must be [win_code, a_hp_frac, b_hp_frac]."
				for ri in [1, 2]:
					var rt: int = typeof(mr[ri])
					if (rt != TYPE_INT and rt != TYPE_FLOAT) or is_nan(float(mr[ri])) or is_inf(float(mr[ri])):
						return "SeasonBatch mirror HP fraction must be a finite number."
	return ""


## A batch rebuilt from [method results_to_dict] for [param service]: it has run (so it is never run again) and can only
## be applied. Returns null if [param d] fails structural validation (ADR-0011 Section 3).
static func from_results(service: RatingService, d: Dictionary) -> SeasonBatch:
	if validate_results(d) != "":
		return null
	var b := SeasonBatch.new(service)
	b.game_seed = int(_parse_int64(d.get("game_seed", 0)).value)
	b.season = int(d.get("season", 0))
	b.budget = int(d.get("budget", 0))
	b.panel_budget = int(d.get("panel_budget", 0))
	b.waiting = int(d.get("waiting", 0))
	b.panel_fights = int(d.get("panel_fights", 0))
	b.pair_fights = int(d.get("pair_fights", 0))
	b.mirror_fights = int(d.get("mirror_fights", 0))
	for pd_v in Array(d.get("panels", [])):
		var pd: Dictionary = pd_v
		var p := PanelJob.new()
		p.id = str(pd.id)
		p.realm = int(pd.realm)
		p.coarse = bool(pd.coarse)
		p.warm = bool(pd.get("warm", false))
		p.start_k = int(pd.get("start_k", 0))
		p.sig = str(pd.sig)
		p.panels_before = int(pd.panels_before)
		p.counts = Dictionary(pd.counts).duplicate(true)
		p.result = Dictionary(pd.result).duplicate(true)
		b.panels.append(p)
	for fd_v in Array(d.get("pairs", [])):
		var fd: Array = fd_v
		var f := PairFight.new()
		f.a = str(fd[0])
		f.b = str(fd[1])
		f.index = int(fd[2])
		f.kind = str(fd[3])
		f.score = float(fd[4])
		f.seed = int(_parse_int64(fd[5]).value) if fd.size() >= 6 else 0
		b.pairs.append(f)
	for md_v in Array(d.get("mirrors", [])):
		var md: Array = md_v as Array
		var m: MirrorEval = b.add_mirror(str(md[0]), str(md[1]), str(md[2]), int(md[3]), int(_parse_int64(md[4]).value), bool(md[5]))
		var mr: Array = md[6] as Array
		if mr.size() == 3:
			m.result = [str(mr[0]), float(mr[1]), float(mr[2])]
	b.ran = true
	return b


## Starts [method run] on a background thread (threaded inside); [method finish] waits for it.
func start() -> void:
	if _thread != null:
		return
	if _cancel_token == null:
		_cancel_token = FightBackend.make_batch_cancel()
	elif not _cancelled:
		_cancel_token.call(&"reset")
	if _cancelled and _cancel_token != null:
		_cancel_token.call(&"cancel")
	if pool != null:
		if _cancel_token != null:
			pool.set_cancel_token(_cancel_token)
		if _cancelled:
			pool.cancel()
	_thread = Thread.new()
	_thread.start(run.bind(true))


## Stops a running batch at its next fight; its results are then incomplete and must not be applied (quitting).
func cancel() -> void:
	_cancelled = true
	if _cancel_token != null:
		_cancel_token.call(&"cancel")
	if pool != null:
		pool.cancel()


## Waits for a [method start]ed run to end (returns at once when none is running).
func finish() -> void:
	if _thread != null:
		var t: Thread = _thread
		_thread = null
		if t.is_started():
			t.wait_to_finish()


## Defense-in-depth teardown if a [SeasonBatch] is ever dropped directly without [method finish].
## Inline (no method calls or lambdas on a RefCounted with refcount 0).
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_cancelled = true
		if _cancel_token != null:
			_cancel_token.call(&"cancel")
		if pool != null:
			pool.cancel()
		if _thread != null:
			var t: Thread = _thread
			_thread = null
			if t.is_started():
				t.wait_to_finish()


## Runs the admitted panels: in worker processes when [member pool] is set, otherwise in one native std::thread batch.
func _run_panels(threaded: bool) -> void:
	if _cancelled or _admitted.is_empty():
		return
	if not _use_pool:
		_run_panels_native(_admitted, threaded)
		return
	var tasks: Array = []
	for p in _admitted:
		tasks.append(["p", p.id, p.realm, p.warm, p.start_k, p.coarse, p.counts, game_seed, season])
	var got: Array = pool.run(tasks)
	var left: Array[PanelJob] = []
	for i in _admitted.size():
		var r: Variant = got[i]
		if r is Array and (r as Array).size() == 2:
			_admitted[i].result = r[0]
			_admitted[i].counts = r[1]
			worker_tasks += 1
		else:
			left.append(_admitted[i])
	if not left.is_empty() and not _cancelled:
		fallback_tasks += left.size()
		_run_panels_native(left, threaded)


## Runs the pair fights in [member _todo]: in worker processes when [member pool] is set, otherwise in one native batch.
func _run_pairs(threaded: bool) -> void:
	if _cancelled or _todo.is_empty():
		return
	if not _use_pool:
		_run_pairs_native(_todo, threaded)
		return
	var tasks: Array = []
	for f in _todo:
		tasks.append(["f", f.a, f.b, f.seed])
	var got: Array = pool.run(tasks)
	var left: Array[PairFight] = []
	for i in _todo.size():
		if got[i] != null:
			_todo[i].score = float(got[i])
			worker_tasks += 1
		else:
			left.append(_todo[i])
	if not left.is_empty() and not _cancelled:
		fallback_tasks += left.size()
		_run_pairs_native(left, threaded)


## Runs the `T-2` Market Auction `"m"` mirror eval wave in [member _todo_mirrors] strictly outside
## `budget`/`panel_budget` and before `pool.end()`, honoring `_cancelled` (market.md Rule 11, AC-MK-13a).
func _run_mirrors(threaded: bool) -> void:
	if _cancelled or _todo_mirrors.is_empty():
		return
	if not _use_pool:
		_run_mirrors_native(_todo_mirrors, threaded)
		return
	var tasks: Array = []
	for m in _todo_mirrors:
		tasks.append(["m", m.id_a, m.id_b, m.seed, m.swap_sides])
	var got: Array = pool.run(tasks)
	var left: Array[MirrorEval] = []
	for i in _todo_mirrors.size():
		if _cancelled:
			return
		var r: Variant = got[i]
		if r is Array and (r as Array).size() == 3:
			_todo_mirrors[i].result = r as Array
			worker_tasks += 1
		else:
			left.append(_todo_mirrors[i])
	if not left.is_empty() and not _cancelled:
		fallback_tasks += left.size()
		_run_mirrors_native(left, threaded)


func _run_panels_native(jobs: Array[PanelJob], threaded: bool) -> void:
	if _cancelled or jobs.is_empty():
		return
	var n: int = jobs.size()
	var job_dicts: Array = []
	job_dicts.resize(n)
	for i in n:
		var p: PanelJob = jobs[i]
		job_dicts[i] = {
			"profile": p.profile,
			"id": p.id,
			"realm": p.realm,
			"warm": p.warm,
			"start_k": p.start_k,
			"coarse": p.coarse,
			"counts": p.counts,
		}
	var n_threads: int = 0 if threaded else 1
	var out: Array = FightBackend.run_panels_batch(job_dicts, _service.ladder, _service._knobs, game_seed, season,
			_service._k, n_threads, _cancel_token)
	if out.size() == n:
		for i in n:
			var item_v: Variant = out[i]
			if item_v is Dictionary and not (item_v as Dictionary).is_empty():
				var item: Dictionary = item_v as Dictionary
				jobs[i].result = item["result"]
				jobs[i].counts = item["counts"]
		return
	if _cancelled:
		return
	# Safe fallback if native batch failed (e.g. synthetic ladder without typical fighters).
	var keep: Array[PanelJob] = _admitted
	_admitted = jobs
	_each(_admitted.size(), _panel_task, threaded)
	_admitted = keep


func _run_pairs_native(todo: Array[PairFight], threaded: bool) -> void:
	if _cancelled or todo.is_empty():
		return
	var n: int = todo.size()
	var a_profs: Array = []
	var b_profs: Array = []
	var seeds := PackedInt64Array()
	var as_a := PackedByteArray()
	a_profs.resize(n)
	b_profs.resize(n)
	seeds.resize(n)
	as_a.resize(n)
	for i in n:
		var f: PairFight = todo[i]
		a_profs[i] = profiles.get(f.a, null)
		b_profs[i] = profiles.get(f.b, null)
		seeds[i] = f.seed
		as_a[i] = 1
	var n_threads: int = 0 if threaded else 1
	var scores: PackedFloat64Array = FightBackend.run_pairs_batch(a_profs, b_profs, seeds, as_a, _service._k,
			n_threads, _cancel_token)
	if scores.size() == n:
		for i in n:
			if scores[i] >= 0.0:
				todo[i].score = scores[i]
		return
	if _cancelled:
		return
	var keep: Array[PairFight] = _todo
	_todo = todo
	_each(_todo.size(), _pair_task, threaded)
	_todo = keep


func _run_mirrors_native(todo: Array[MirrorEval], threaded: bool) -> void:
	if _cancelled or todo.is_empty():
		return
	var a_profs: Array = []
	var b_profs: Array = []
	var seeds := PackedInt64Array()
	var swaps := PackedByteArray()
	var valid_indices: Array[int] = []
	for i in todo.size():
		var m: MirrorEval = todo[i]
		var pa: RefCounted = profiles.get(m.id_a, null)
		var pb: RefCounted = profiles.get(m.id_b, null)
		if pa == null or pb == null:
			continue
		a_profs.append(pa)
		b_profs.append(pb)
		seeds.append(m.seed)
		swaps.append(1 if m.swap_sides else 0)
		valid_indices.append(i)
	var m_count: int = valid_indices.size()
	if m_count == 0:
		return
	var n_threads: int = 0 if threaded else 1
	var res: Dictionary = FightBackend.run_mirrors_batch(a_profs, b_profs, seeds, swaps, _service._k,
			n_threads, _cancel_token)
	if res.has("win_codes") and res.has("a_hp_frac") and res.has("b_hp_frac"):
		var win_codes: PackedByteArray = res["win_codes"]
		var a_hp: PackedFloat64Array = res["a_hp_frac"]
		var b_hp: PackedFloat64Array = res["b_hp_frac"]
		if win_codes.size() == m_count and a_hp.size() == m_count and b_hp.size() == m_count:
			for k in m_count:
				var wc_b: int = win_codes[k]
				if wc_b == 255:
					continue
				var wc: String = "A" if wc_b == 0 else ("B" if wc_b == 1 else "D")
				todo[valid_indices[k]].result = [wc, a_hp[k], b_hp[k]]
			return
	if _cancelled:
		return
	var keep: Array[MirrorEval] = _todo_mirrors
	_todo_mirrors = todo
	_each(_todo_mirrors.size(), _mirror_task, threaded)
	_todo_mirrors = keep


func _each(n: int, task: Callable, threaded: bool) -> void:
	if n == 0:
		return
	if threaded:
		var gid: int = WorkerThreadPool.add_group_task(task, n, -1, false, "power rankings season")
		WorkerThreadPool.wait_for_group_task_completion(gid)
	else:
		for i in n:
			task.call(i)


func _panel_task(i: int) -> void:
	if _cancelled:
		return
	var p: PanelJob = _admitted[i]
	p.result = _service.panel_core(p.profile, p.realm, p.id, p.warm, p.start_k, p.coarse, p.counts, game_seed, season)


func _pair_task(i: int) -> void:
	if _cancelled:
		return
	var f: PairFight = _todo[i]
	f.score = _service.fight_score(profiles[f.a], profiles[f.b], f.seed, true)


func _mirror_task(i: int) -> void:
	if _cancelled:
		return
	var m: MirrorEval = _todo_mirrors[i]
	var pa: RefCounted = profiles.get(m.id_a, null)
	var pb: RefCounted = profiles.get(m.id_b, null)
	if pa == null or pb == null:
		return
	m.result = _service.mirror_duel(pa, pb, m.seed, m.swap_sides)
