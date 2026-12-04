extends DaoTestSuite
## Story 007 integration tests covering AC-1 through AC-4:
## - AC-1: Pure-peek RatingService (world_fight, ranking) & removal of GameQuery FileAccess l10n bypass.
## - AC-2: Cached structured Breakdown.steps, STALE "?", GameSession.is_life_over(), method markers,
##         fund_building/sync_player revision integrity, and failed run() cache preservation.
## - AC-3: Advisor bounds/deepcopy, StateSnapshot null/missing-key/zero-spy safety, GameQuery rankings/provinces.
## - AC-4: LlmClient trickling timeout / byte cap / disconnect / DI seams & LlmService loopback / atomic config.

const _AtomicFileStore := preload("res://src/core/save/atomic_file_store.gd")

var _tmp_dirs: Array[String] = []
var _seq: int = 0


class MockHttpTransport extends RefCounted:
	var connect_err: int = OK
	var status_sequence: Array = []
	var chunks: Array = []
	var response_code: int = 200
	var has_resp: bool = true
	var body_length: int = -1
	var chunked: bool = false
	var poll_err: int = OK
	var closed: bool = false
	var step_idx: int = -1
	var status: int = HTTPClient.STATUS_DISCONNECTED
	var on_poll: Callable = Callable()

	func connect_to_host(_host: String, _port: int, _tls: TLSOptions = null) -> int:
		if connect_err != OK:
			return connect_err
		status = HTTPClient.STATUS_CONNECTING
		return OK

	func request(_method: int, _path: String, _headers: PackedStringArray, _body: String) -> int:
		status = HTTPClient.STATUS_REQUESTING
		return OK

	func poll() -> int:
		if on_poll.is_valid():
			on_poll.call()
		if poll_err != OK:
			return poll_err
		step_idx += 1
		if step_idx < status_sequence.size():
			status = int(status_sequence[step_idx])
		return OK

	func get_status() -> int:
		return status

	func has_response() -> bool:
		return has_resp

	func get_response_code() -> int:
		return response_code

	func is_response_chunked() -> bool:
		return chunked

	func get_response_body_length() -> int:
		return body_length

	func read_response_body_chunk() -> PackedByteArray:
		if chunks.is_empty():
			return PackedByteArray()
		var v: Variant = chunks.pop_front()
		return v as PackedByteArray if v is PackedByteArray else PackedByteArray()

	func close() -> void:
		closed = true


class FailingRenameFileOps extends _AtomicFileStore.DefaultFileOps:
	var fail_rename_to_dst: bool = true
	var write_attempts: int = 0

	func rename(abs_from: String, abs_to: String) -> int:
		if fail_rename_to_dst and abs_from.ends_with(".tmp") and not abs_to.ends_with(".swap"):
			write_attempts += 1
			return ERR_CANT_CREATE
		return super.rename(abs_from, abs_to)


func after_test() -> void:
	for dir_path in _tmp_dirs:
		_rm_tree(dir_path)
	_tmp_dirs.clear()


func _make_tmp_dir(tag: String) -> String:
	_seq += 1
	var rel: String = "user://test_s007_%d_%d_%d_%s" % [OS.get_process_id(), get_instance_id(), _seq, tag]
	var abs_p: String = ProjectSettings.globalize_path(rel)
	DirAccess.make_dir_recursive_absolute(abs_p)
	_tmp_dirs.append(abs_p)
	return rel


static func _rm_tree(dir_path: String) -> void:
	if not DirAccess.dir_exists_absolute(dir_path):
		return
	for sub in DirAccess.get_directories_at(dir_path):
		_rm_tree(dir_path.path_join(sub))
	for f in DirAccess.get_files_at(dir_path):
		DirAccess.remove_absolute(dir_path.path_join(f))
	DirAccess.remove_absolute(dir_path)


static func _gd_ratings_on() -> GameData:
	var base := game_data()
	var files_copy: Dictionary = base.registry.files().duplicate()
	var wg: Dictionary = base.file("world_generation").duplicate(true)
	wg["people"]["world_cultivators"] = 40
	wg["people"]["world_cultivators_min"] = 0
	files_copy["world_generation"] = wg
	var rk: Dictionary = base.file("combat_rankings").duplicate(true)
	rk["enabled"] = true
	rk["worldgen_fight_budget"] = 0
	rk["season_fight_budget"] = 0
	files_copy["combat_rankings"] = rk
	var gd := GameData.new()
	gd.setup(DataRegistry.from_files(files_copy))
	return gd


func _session(gd_override: GameData = null) -> GameSession:
	var gd_use: GameData = gd_override if gd_override != null else _gd_ratings_on()
	var s := cached_session(7070, {"mode": "roll", "name": "Kiểm Thử", "gender": "male", "origin": "tan_tu"}, gd_use)
	s.ratings_background = false
	return s


func test_ac1_rating_service_world_fight_and_ranking_are_pure_peek() -> void:
	var s := _session()
	var npcs: Array = []
	for p in s.db.living_raw():
		if not bool(p.get("is_player", false)) and not bool(p.get("is_beast", false)):
			npcs.append(p)
	assert_true(npcs.size() >= 2, "world has at least 2 living NPCs")
	var npc_a: Dictionary = npcs[0]
	var npc_b: Dictionary = npcs[1]

	# Put npc_a in STALE state (with mismatched sig) and ensure npc_b has NO rating row.
	var sig_a: String = s.ratings.build_sig(npc_a)
	s.db.put(RatingService.TABLE, {
		"id": str(npc_a.id), "base": 1500.0, "offset": 0.0, "n": 2,
		"state": RatingService.RATED, "realm": int(npc_a.get("realm_index", 0)),
		"version": str(s.ratings.knob("data_version")), "sig": sig_a + "_old",
		"seeds": {"season": -1, "counts": {}},
	})
	s.db.remove(RatingService.TABLE, str(npc_b.id))

	var db_before: String = JSON.stringify(s.db.to_dict(), "", false, true)
	var count_before: int = s.db.count(RatingService.TABLE)
	var comp_before: int = s.ratings._compiled.size()
	var tv_before: int = s.ratings.table_version

	var r1: Dictionary = s.ratings.world_fight(npc_a, npc_b, rng(99))
	var r2: Dictionary = s.ratings.world_fight(npc_a, npc_b, rng(99))
	assert_eq(r1, r2, "world_fight is deterministic without mutating WorldDB")
	assert_true(r1.has("win") and r1.has("chance") and r1.has("roll"))

	var rows: Array = s.ratings.ranking([int(npc_a.get("realm_index", 0)), int(npc_b.get("realm_index", 0))], s.player.id)
	assert_false(rows.is_empty(), "ranking returns rows")
	assert_true(s.db.get_record(RatingService.TABLE, str(npc_b.id)).is_empty(), "unrated npc_b never inserted into WorldDB")
	assert_eq(str(s.db.get_record(RatingService.TABLE, str(npc_a.id)).get("sig", "")), sig_a + "_old", "npc_a sig untouched")
	assert_eq(str(s.db.get_record(RatingService.TABLE, str(npc_a.id)).get("state", "")), RatingService.RATED, "stored state untouched")
	assert_eq(s.db.count(RatingService.TABLE), count_before, "table count untouched")
	assert_eq(s.ratings._compiled.size(), comp_before, "_compiled untouched")
	assert_eq(s.ratings.table_version, tv_before, "table_version untouched")
	assert_eq(JSON.stringify(s.db.to_dict(), "", false, true), db_before, "WorldDB.to_dict() byte-identical")
	s.shutdown()


func test_ac1_game_query_mastery_has_no_fileaccess_l10n_bypass() -> void:
	var src: String = FileAccess.get_file_as_string("res://src/gameplay/session/game_query.gd")
	assert_false(src.contains("assets/data/l10n/"), "game_query.gd has zero FileAccess reads of assets/data/l10n/")
	assert_false(src.contains("s.llm.language"), "game_query.gd never falls back to s.llm.language")

	var s := _session()
	var cid_fire: int = -1
	for raw_cid in DaoDoMastery.non_keystone_clusters(s.tree):
		var cid: int = int(raw_cid)
		if DaoDoMastery.cluster_group(s.tree, cid) == "fire_offense":
			cid_fire = cid
			break
	assert_true(cid_fire >= 0, "found fire_offense cluster")

	# With loc == null, s.llm.language changes must NOT read disk or change output.
	s.llm.language = "vi"
	var dto_null_vi: Dictionary = GameQuery.dao_do_cluster_mastery(s, cid_fire, [], {}, null)
	s.llm.language = "en"
	var dto_null_en: Dictionary = GameQuery.dao_do_cluster_mastery(s, cid_fire, [], {}, null)
	assert_eq(str(dto_null_vi.group_name), str(dto_null_en.group_name), "loc=null ignores s.llm.language")
	assert_eq(str(dto_null_vi.group_name), str(DaoDoMastery.group(s.gd, "fire_offense").get("name", "")), "loc=null uses GameData base fallback")

	# With injected Loc, resolves VI and EN overlays cleanly.
	var loc := Loc.new(s.gd.file("l10n_config"), TranslationDomain.new(), Loc.DEFAULT_CATALOG_DIR, Loc.DEFAULT_OVERLAY_ROOT, s.gd)
	loc.set_locale("vi")
	var dto_vi: Dictionary = GameQuery.dao_do_cluster_mastery(s, cid_fire, [], {}, loc)
	assert_eq(str(dto_vi.group_name), "Hỏa Đạo Tinh Thông", "injected Loc resolves VI overlay")
	loc.set_locale("en")
	var dto_en: Dictionary = GameQuery.dao_do_cluster_mastery(s, cid_fire, [], {}, loc)
	assert_eq(str(dto_en.group_name), "Fire Mastery (Hỏa Đạo Tinh Thông)", "injected Loc resolves EN overlay")
	s.shutdown()


func test_ac2_cached_structured_breakdown_and_steps_across_query_and_advisor() -> void:
	var s := _session()
	s.player.sealing_exhaustion_seasons = 3
	var rev_before: int = s.state_revision
	s.sync_player()
	assert_true(s.state_revision > rev_before, "sync_player() bumps state_revision")

	var b1: Dictionary = GameQuery.breakdown(s, "rate")
	assert_true(b1.has("steps") and not Array(b1["steps"]).is_empty(), "breakdown returns structured steps")
	var found_exh: bool = false
	for raw_st in Array(b1["steps"]):
		var st: Dictionary = raw_st as Dictionary
		if str(st.get("step_kind", "")) == "sealing_exhaustion":
			found_exh = true
			assert_eq(int(st.get("seasons_left", 0)), 3, "structured seasons_left")
			assert_false(str(st.get("label", "")).contains("seasons left"), "steps carry no hardcoded English prose")
	assert_true(found_exh, "rate breakdown includes structured sealing_exhaustion step")
	assert_eq(int(Dictionary(b1.get("sealing_exhaustion", {})).get("seasons_left", 0)), 3)

	# Second call at same state_revision hits _read_cache and returns deep copy.
	b1["total"] = -999.0
	Array(b1["steps"]).clear()
	var b2: Dictionary = GameQuery.breakdown(s, "rate")
	assert_true(float(b2.get("total", -1.0)) >= 0.0, "cached breakdown returns deep copy")
	assert_true(Array(b2.get("steps", [])).size() > 0, "cached breakdown steps intact")

	# GameQuery.character() breakdowns also carry steps.
	var ch_dto: Dictionary = GameQuery.character(s)
	assert_true(Dictionary(ch_dto.breakdowns.get("health", {})).has("steps"), "character health breakdown has steps")
	assert_true(Dictionary(ch_dto.breakdowns.get("lifespan", {})).has("steps"), "character lifespan breakdown has steps")

	# Advisor.event_choice_preview() stat check exposes steps.
	var ev := {
		"id": "ev_stat_steps",
		"place_id": s.player.location_id,
		"choices": [{"label": "Sense", "always": [], "check": {"type": "stat", "stat": "than_thuc", "difficulty": 40.0}}],
	}
	var pv: Dictionary = Advisor.event_choice_preview(s, ev, 0)
	assert_true(Dictionary(pv.get("check_breakdown", {})).has("steps"), "event_choice_preview exposes structured steps")
	s.shutdown()


func test_ac2_stale_marker_is_life_over_fund_building_and_failed_run_cache() -> void:
	var s := _session()
	assert_false(s.is_life_over(), "is_life_over() starts false")

	# Make player STALE: set stored record RATED with mismatched sig.
	s.db.put(RatingService.TABLE, {
		"id": s.player.id, "base": 1500.0, "offset": 0.0, "n": 3,
		"state": RatingService.RATED, "realm": s.player.realm_index,
		"version": str(s.ratings.knob("data_version")), "sig": "stale_mismatch_sig",
		"seeds": {"season": -1, "counts": {}},
	})
	var pw: Dictionary = s.power_of_person(s.player.id)
	assert_true(bool(pw.get("stale", false)), "power_of_person flags stale=true")
	assert_true(str(pw.get("text", "")).ends_with("?"), "STALE power_of_person appends '?'")
	var res: Dictionary = GameQuery.resources(s)
	assert_true(bool(res.get("stale", false)), "GameQuery.resources flags stale=true")
	assert_true(str(res.get("power_text", "")).ends_with("?"), "GameQuery.resources exposes '?' text for STALE")

	# fund_building() enforces _guard_mutating() while pending_event is active.
	s.pending_event = {"id": "ev_block", "title": "Block", "choices": [{"label": "Ok", "check": {"type": "none"}}]}
	var fb_blocked: Dictionary = s.fund_building("v0", "market_hall")
	assert_false(bool(fb_blocked.get("ok", true)), "fund_building blocked while pending_event active")
	assert_eq(str(fb_blocked.get("reason", "")), "event_waiting")

	# Failed s.run() preserves _read_cache and state_revision without recomputing previews.
	s._read_cache["sentinel_preview_odds"] = {"chance": 0.75}
	var rev_before: int = s.state_revision
	var fail_res: Dictionary = s.run(func(): return {"ok": false, "lines": ["rejected"]})
	assert_false(bool(fail_res.get("ok", true)))
	assert_eq(s.state_revision, rev_before, "failed run() does not bump state_revision")
	assert_true(s._read_cache.has("sentinel_preview_odds"), "failed run() preserves _read_cache")

	# Fallback when s.ratings == null in GameQuery.resources() never crashes.
	var saved_ratings: RatingService = s.ratings
	s.ratings = null
	var res_no_r: Dictionary = GameQuery.resources(s)
	assert_eq(int(res_no_r.get("power", 0)), -1, "resources() with null ratings returns -1 safely")
	s.ratings = saved_ratings

	# is_life_over() turns true after _end_life().
	s.pending_event = {}
	s._end_life("remediation test")
	assert_true(s.is_life_over(), "is_life_over() becomes true after _end_life()")
	s.shutdown()


func test_ac3_advisor_bounds_state_snapshot_and_query_perf_safety() -> void:
	# 1. StateSnapshot null db/gd guard, diff missing keys, and seasons_per_year=0 _duration guard.
	var base_gd := game_data()
	var s := _session()
	var saved_db: WorldDB = s.db
	s.db = null
	assert_eq(StateSnapshot.take(s), {}, "StateSnapshot.take(null_db) returns {} safely")
	s.db = saved_db

	var files_zero: Dictionary = base_gd.registry.files().duplicate()
	var cr_zero: Dictionary = base_gd.file("cultivation_rules").duplicate(true)
	cr_zero["seasons_per_year"] = 0
	files_zero["cultivation_rules"] = cr_zero
	var gd_zero := GameData.new()
	gd_zero.setup(DataRegistry.from_files(files_zero))
	var d_out: Array = StateSnapshot.diff({"year": 1, "season": 0}, {"year": 2, "season": 1}, gd_zero)
	assert_true(d_out.size() > 0, "StateSnapshot.diff handles missing keys and seasons_per_year=0 without crashing")

	# 2. Advisor recipe_for_tag deep copy + empty seed_rarity_by_realm / base_ink_by_tier guards.
	var r_copy: Dictionary = Advisor.recipe_for_tag(base_gd, "truc_co")
	if not r_copy.is_empty():
		var orig_name: String = str(base_gd.recipes()[0].get("name", ""))
		r_copy["name"] = "MUTATED_RECIPE"
		assert_eq(str(base_gd.recipes()[0].get("name", "")), orig_name, "recipe_for_tag returns deep copy")

	var files_short: Dictionary = base_gd.registry.files().duplicate()
	var sa: Dictionary = base_gd.file("session_actions").duplicate(true)
	sa["field"]["seed_rarity_by_realm"] = []
	files_short["session_actions"] = sa
	var tal_cfg: Dictionary = base_gd.file("talismans").duplicate(true)
	tal_cfg["base_ink_by_tier"] = []
	files_short["talismans"] = tal_cfg
	var gd_short := GameData.new()
	gd_short.setup(DataRegistry.from_files(files_short))
	var s_short := _session(gd_short)
	s_short.player.realm_index = 4
	s_short.player.linh_thach = 1000
	s_short.player.known_talisman_patterns = ["hoa_cau"]
	var sh_short: StatSheet = s_short.sheet()
	var ing_st: Dictionary = Advisor.ingredient_status(s_short, s_short.player, sh_short, {"herb": "hoang_tinh_sam", "qty": 1, "min_age": 10.0}, {}, {})
	assert_true(ing_st is Dictionary, "ingredient_status handles empty seed_rarity_by_realm")
	var alerts_short: Array = Advisor.alerts(s_short)
	assert_true(alerts_short is Array, "alerts handles empty base_ink_by_tier")
	s_short.shutdown()

	# 3. GameQuery.rankings() cache hit & GameQuery.provinces() deep copy.
	var rk1: Dictionary = GameQuery.rankings(s, s.player.realm_index)
	var rk2: Dictionary = GameQuery.rankings(s, s.player.realm_index)
	assert_eq(rk1, rk2, "rankings() cache hit returns identical data")

	var provs: Array = GameQuery.provinces(s)
	assert_true(provs.size() > 0, "provinces() returns records")
	var p0: Dictionary = provs[0]
	var p0_stats: Dictionary = p0["stats"]
	p0_stats["population"] = -999999
	var provs2: Array = GameQuery.provinces(s)
	assert_true(int(provs2[0]["stats"]["population"]) != -999999, "provinces() returns deep-copied stats")
	s.shutdown()


func test_ac4_llm_client_transport_hardening_and_di_seams() -> void:
	# 1. Trickling 1-byte response past timeout_sec aborts deterministically.
	var tick_ms: Array[int] = [1000]
	var t_trickle := MockHttpTransport.new()
	t_trickle.status_sequence = [
		HTTPClient.STATUS_CONNECTED,
		HTTPClient.STATUS_BODY,
		HTTPClient.STATUS_BODY,
		HTTPClient.STATUS_BODY,
	]
	t_trickle.chunks = [PackedByteArray([123]), PackedByteArray([34]), PackedByteArray([97])]
	t_trickle.on_poll = func() -> void:
		tick_ms[0] += 600
	var c1 := LlmClient.new()
	c1.timeout_sec = 1.0
	c1.clock_fn = func() -> int: return tick_ms[0]
	c1.sleep_fn = func(_ms: int) -> void: pass
	c1.http_factory = func() -> Variant: return t_trickle
	var res_trickle: Dictionary = c1.chat([{"role": "user", "content": "hi"}], false)
	assert_false(bool(res_trickle.ok), "trickling response times out")
	assert_true(str(res_trickle.error).contains("timeout"), "error reports timeout: %s" % str(res_trickle.error))
	assert_true(t_trickle.closed, "transport closed on timeout")

	# 2. Oversized body aborts at max_response_bytes.
	var t_big := MockHttpTransport.new()
	t_big.status_sequence = [HTTPClient.STATUS_CONNECTED, HTTPClient.STATUS_BODY, HTTPClient.STATUS_BODY]
	var big_chunk := PackedByteArray()
	big_chunk.resize(64)
	t_big.chunks = [big_chunk, big_chunk]
	var c2 := LlmClient.new()
	c2.max_response_bytes = 80
	c2.clock_fn = func() -> int: return 1000
	c2.sleep_fn = func(_ms: int) -> void: pass
	c2.http_factory = func() -> Variant: return t_big
	var res_big: Dictionary = c2.chat([{"role": "user", "content": "hi"}], false)
	assert_false(bool(res_big.ok), "oversized response aborts")
	assert_true(str(res_big.error).contains("maximum size"), "error reports size cap: %s" % str(res_big.error))
	assert_true(t_big.closed)

	# 3. Mid-body STATUS_CONNECTION_ERROR fails cleanly before JSON parse.
	var t_err := MockHttpTransport.new()
	t_err.status_sequence = [HTTPClient.STATUS_CONNECTED, HTTPClient.STATUS_BODY, HTTPClient.STATUS_CONNECTION_ERROR]
	t_err.chunks = ["{\"choices\":".to_utf8_buffer()]
	var c3 := LlmClient.new()
	c3.clock_fn = func() -> int: return 1000
	c3.sleep_fn = func(_ms: int) -> void: pass
	c3.http_factory = func() -> Variant: return t_err
	var res_err: Dictionary = c3.chat([{"role": "user", "content": "hi"}], false)
	assert_false(bool(res_err.ok), "mid-body connection error fails")
	assert_true(str(res_err.error).contains("connection error"), "reports connection error: %s" % str(res_err.error))

	# 4. Complete 200 OK body succeeds.
	var t_ok := MockHttpTransport.new()
	t_ok.status_sequence = [HTTPClient.STATUS_CONNECTED, HTTPClient.STATUS_BODY, HTTPClient.STATUS_CONNECTED]
	t_ok.chunks = ["{\"choices\":[{\"message\":{\"content\":\"hello\"}}]}".to_utf8_buffer()]
	var c4 := LlmClient.new()
	c4.clock_fn = func() -> int: return 1000
	c4.sleep_fn = func(_ms: int) -> void: pass
	c4.http_factory = func() -> Variant: return t_ok
	var res_ok: Dictionary = c4.chat([{"role": "user", "content": "hi"}], false)
	assert_true(bool(res_ok.ok), "valid mocked response succeeds")
	assert_eq(str(res_ok.content), "hello")


func test_ac4_llm_service_local_host_di_and_atomic_persistence() -> void:
	var gd := game_data()
	var tmp_dir: String = _make_tmp_dir("llm")
	var cfg_path: String = tmp_dir.path_join("llm_config.json")
	var svc := LlmService.new(gd, func(k: String) -> String: return "test-env-key" if k == "DEEPSEEK_API_KEY" else "", cfg_path)
	assert_eq(svc.client.api_key, "test-env-key", "injected env_getter populates api_key")

	svc.client.api_key = ""
	for local_url in ["http://localhost:11434", "http://127.0.0.1:8080", "http://[::1]:8080/v1/chat", "HTTP://LOCALHOST:11434"]:
		svc.client.base_url = local_url
		assert_true(svc._is_local(), "%s must classify as local" % local_url)
	for remote_url in ["https://evil-localhost.com", "https://attacker.com/localhost", "https://api.deepseek.com", "not-a-url"]:
		svc.client.base_url = remote_url
		assert_false(svc._is_local(), "%s must NOT classify as local" % remote_url)

	# Atomic write via AtomicFileStore succeeds cleanly, and fault injection preserves prior file intact.
	svc.set_endpoint("http://127.0.0.1:11434", "llama3")
	assert_true(FileAccess.file_exists(cfg_path), "config written to injected config_path")
	var original_text: String = FileAccess.get_file_as_string(cfg_path)

	var fault_ops := FailingRenameFileOps.new()
	var svc_fault := LlmService.new(gd, Callable(), cfg_path, fault_ops)
	svc_fault.set_endpoint("http://localhost:9999", "broken_model")
	assert_true(fault_ops.write_attempts >= 1, "fault-injection rename attempted")
	assert_eq(FileAccess.get_file_as_string(cfg_path), original_text, "failed atomic write preserves original config untouched")
