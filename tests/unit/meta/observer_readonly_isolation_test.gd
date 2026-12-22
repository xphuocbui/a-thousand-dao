extends DaoTestSuite
## Unit suite for Story 1.1b — Non-Perturbing Read-Only Observer Isolation:
## 1) Instrumented CodexStore & AchievementStore record 0 writes during omniscient OBSERVER_READONLY
##    inspection and across Codex.can_write / record / record_cast_fate / record_talisman_pattern /
##    learn_blueprint / record_life / defensive Codex.record_life_data() guards (AC-OG-05).
## 2) Repo-wide static grep gate scanning `src/gameplay/` for `Codex.can_write` / `codex.record` /
##    `CodexStore` write sites asserting all enforce or forward `observer_or_sandbox` / `sandbox_tainted`.
## 3) `WorldDB.set_person_flag_raw(pid, "observer_watched", ...)` triggers ZERO `sync_age_slot`,
##    `mark_s2_dirty_slot`, colony dirty, `mark_hook_dirty`, or `put` mutations (AC-OG-08, AC-NA-01).
## 4) Dead watched NPCs moving into `memorials` retain `observer_watched = true` through Spring S11
##    compaction while FIFO-64 eviction clears `observer_watched = false` and releases S11 retention.
## 5) Two identical-seed observers with different watchlists/memorials (including watched NPCs fighting
##    and triggering in-tick spectator `replay_descriptors` capture and dead watched NPCs with shared
##    events across multi-year ticks) produce bit-identical `WorldTicker.sim_projection_hash(db)`.

const _WorldTickerPruning := preload("res://src/gameplay/world/world_ticker_pruning.gd")


class InstrumentedCodexStore extends CodexStore:
	var promote_calls: int = 0
	var add_cast_fate_calls: int = 0
	var add_life_calls: int = 0
	var record_blueprint_calls: int = 0
	var save_calls: int = 0

	func _init() -> void:
		super._init("")

	func reset_counts() -> void:
		promote_calls = 0
		add_cast_fate_calls = 0
		add_life_calls = 0
		record_blueprint_calls = 0
		save_calls = 0

	func total_writes() -> int:
		return promote_calls + add_cast_fate_calls + add_life_calls + record_blueprint_calls + save_calls

	func promote(book: String, entry_id: String, target_level: String, info: Dictionary = {}) -> Dictionary:
		promote_calls += 1
		return super.promote(book, entry_id, target_level, info)

	func add_cast_fate(cast_key: String, fate_entry: Dictionary) -> bool:
		add_cast_fate_calls += 1
		return super.add_cast_fate(cast_key, fate_entry)

	func add_life(life_rec: Dictionary) -> bool:
		add_life_calls += 1
		return super.add_life(life_rec)

	func record_blueprint(named_id: String, info: Dictionary = {}) -> Dictionary:
		record_blueprint_calls += 1
		return super.record_blueprint(named_id, info)

	func save() -> bool:
		save_calls += 1
		return super.save()


class InstrumentedAchievementStore extends AchievementStore:
	var earn_calls: int = 0
	var save_calls: int = 0

	func _init() -> void:
		super._init("")

	func reset_counts() -> void:
		earn_calls = 0
		save_calls = 0

	func total_writes() -> int:
		return earn_calls + save_calls

	func earn(achievement_id: String, info: Dictionary = {}) -> void:
		earn_calls += 1
		super.earn(achievement_id, info)

	func save() -> bool:
		save_calls += 1
		return super.save()


func _new_observer_session(
	gd: GameData,
	seed_v: int,
	codex_store: CodexStore = null,
	ach_store: AchievementStore = null
) -> GameSession:
	var llm := LlmService.new(gd)
	llm.enabled = false
	var cs: CodexStore = codex_store if codex_store != null else InstrumentedCodexStore.new()
	var a_s: AchievementStore = ach_store if ach_store != null else InstrumentedAchievementStore.new()
	var s := GameSession.new(gd, llm, TestFixtures.tree(), cs, a_s)
	s.ratings_background = false
	track_session(s)
	var res: Dictionary = s.new_game(seed_v, {"playthrough_id": "pt_obs_%d" % seed_v}, null, "observer")
	assert_true(bool(res.get("ok", false)), "observer new_game succeeds")
	return s


func _new_mortal_session(
	gd: GameData,
	seed_v: int,
	codex_store: CodexStore,
	ach_store: AchievementStore
) -> GameSession:
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree(), codex_store, ach_store)
	s.ratings_background = false
	track_session(s)
	var res: Dictionary = s.new_game(
		seed_v,
		{
			"mode": "roll",
			"name": "Thiên Định Giả",
			"gender": "male",
			"origin": "tan_tu",
			"playthrough_mode": KarmicRules.MODE_CONTINUE,
			"playthrough_id": "pt_mortal_%d" % seed_v,
		},
		null,
		"mortal"
	)
	assert_true(bool(res.get("ok", false)), "mortal new_game succeeds")
	s.pending_event = {}
	return s


func test_instrumented_codex_and_achievement_stores_zero_writes_in_observer_and_sandbox() -> void:
	var gd: GameData = TestFixtures.small_game_data(false, 40, 20, 20)
	var cstore := InstrumentedCodexStore.new()
	var astore := InstrumentedAchievementStore.new()
	var codex := Codex.new(gd, cstore)

	# 1. Direct Codex.can_write / record / record_cast_fate / record_talisman_pattern / record_life_data checks.
	var s_mortal: GameSession = _new_mortal_session(gd, 9201, cstore, astore)
	var fated: Character = s_mortal.player
	assert_eq(fated.birth_mode, "thien_dinh", "rolled player is Fated (thien_dinh)")
	var custom_c := Character.from_dict(fated.to_dict())
	custom_c.birth_mode = "tu_dinh"

	assert_true(Codex.can_write(fated, false, false), "Fated mortal not cheated/tainted can write")
	assert_false(Codex.can_write(fated, false, true), "observer_or_sandbox == true blocks Codex.can_write")
	assert_false(Codex.can_write(fated, true, false), "cheated == true blocks Codex.can_write")
	assert_false(Codex.can_write(custom_c, false, false), "tu_dinh blocks Codex.can_write")
	assert_false(Codex.can_write(null, false, false), "null character blocks Codex.can_write")

	cstore.reset_counts()
	astore.reset_counts()

	assert_false(
		codex.record(Codex.BOOK_HERBS, "h_test_herb", CodexStore.LEVEL_KNOWN, fated, false, 1200, true),
		"codex.record blocked when observer_or_sandbox == true"
	)
	assert_false(
		codex.record_cast_fate("cast_test_1", {"year": 1200, "life": fated.name}, fated, false, true),
		"codex.record_cast_fate blocked when observer_or_sandbox == true"
	)
	assert_false(
		codex.record_talisman_pattern("pat_test_1", fated, false, 1200, true),
		"codex.record_talisman_pattern blocked when observer_or_sandbox == true"
	)

	# Defensive guard on Codex.record_life_data().
	assert_true(
		codex.record_life_data({"name": "A", "mode": "continue", "sandbox_mode": true}).is_empty(),
		"record_life_data blocks sandbox_mode == true"
	)
	assert_true(
		codex.record_life_data({"name": "B", "mode": "observer", "sandbox_mode": false}).is_empty(),
		"record_life_data blocks mode == 'observer'"
	)
	assert_true(
		codex.record_life_data({"name": "C", "mode": "one_life", "playthrough_status": "observer"}).is_empty(),
		"record_life_data blocks playthrough_status == 'observer'"
	)
	assert_eq(cstore.total_writes(), 0, "0 CodexStore writes across blocked direct Codex calls")
	assert_eq(cstore.lives.size(), 0, "0 Lives written across blocked record_life_data calls")

	# 2. GameSession.learn_blueprint() & Refinery.learn_blueprint() under sandbox_tainted == true.
	var bp_tpl_id: String = "blade-whetted-ring"
	assert_true(s_mortal.items.is_craftable_named(bp_tpl_id), "blade-whetted-ring is a craftable named artifact")

	assert_true(bool(s_mortal.enable_sandbox_mode().get("ok", false)), "enable_sandbox_mode on mortal session")
	# Force cheated=false artificially after enabling sandbox to prove sandbox_tainted alone blocks writes.
	s_mortal.cheated = false
	var bp_rec: Dictionary = s_mortal.items.artifact_blueprint(bp_tpl_id)
	bp_rec["owner_id"] = s_mortal.player.id
	var bp_item_id: String = s_mortal.db.add("items", bp_rec)
	cstore.reset_counts()
	astore.reset_counts()
	var lb_res: Dictionary = s_mortal.learn_blueprint(bp_item_id)
	assert_true(bool(lb_res.get("ok", false)), "learn_blueprint succeeds on possessed host: %s" % str(lb_res))
	assert_eq(cstore.total_writes(), 0, "learn_blueprint writes 0 CodexStore entries in sandbox mode")
	assert_false(cstore.has_blueprint(bp_tpl_id), "blueprint NOT persisted to profile CodexStore in sandbox mode")

	# Also verify codex.record_life() and Achievements.check() return empty with 0 store writes in sandbox.
	s_mortal.player.realm_index = 2
	assert_true(
		s_mortal.codex.record_life(s_mortal, "Thọ nguyên đã tận", s_mortal.playthrough_mode, s_mortal.playthrough_id).is_empty(),
		"codex.record_life blocked in sandbox mode"
	)
	assert_eq(s_mortal.achievements.check(s_mortal).size(), 0, "Achievements.check blocked in sandbox mode")
	assert_eq(cstore.total_writes(), 0, "0 CodexStore writes in sandbox")
	assert_eq(astore.total_writes(), 0, "0 AchievementStore writes in sandbox")

	# 3. Omniscient OBSERVER_READONLY inspection + stepping records 0 CodexStore & AchievementStore writes.
	var s_obs: GameSession = _new_observer_session(gd, 9202, cstore, astore)
	cstore.reset_counts()
	astore.reset_counts()

	var places_dto: Variant = GameQuery.known_places(s_obs)
	assert_true(places_dto is Array and not (places_dto as Array).is_empty(), "omniscient known_places returns places")
	var sample_pid: String = ""
	for p in s_obs.db.living():
		if not bool(p.get("is_beast", false)):
			sample_pid = str(p.get("id", ""))
			break
	assert_true(sample_pid != "", "found living cultivator to inspect in OBSERVER_READONLY")
	var bio: Dictionary = GameQuery.biography(s_obs, sample_pid, {"page": 1, "page_size": 10})
	assert_true(bool(bio.get("found", false)), "omniscient biography succeeds")
	var ledgers: Dictionary = GameQuery.world_ledgers(s_obs, "dynasties", {"page": 1, "page_size": 10})
	assert_true(bool(ledgers.get("ok", false)) and ledgers.has("items"), "omniscient world_ledgers succeeds")
	for _i in 3:
		var sr: Dictionary = s_obs.observer_step("1x")
		assert_true(bool(sr.get("ok", false)), "observer_step succeeds")
	# Attempt internal/direct note & achievement/life checks while in OBSERVER_READONLY.
	s_obs._codex_note(Codex.BOOK_SECRETS, "slot_test", CodexStore.LEVEL_KNOWN)
	s_obs._check_achievements()
	assert_eq(s_obs.achievements.check(s_obs).size(), 0, "Achievements.check returns [] in OBSERVER_READONLY")
	assert_true(s_obs.codex.record_life(s_obs, "observer", "one_life", s_obs.playthrough_id).is_empty(), "record_life returns {} in OBSERVER_READONLY")
	assert_eq(cstore.total_writes(), 0, "0 CodexStore writes during omniscient OBSERVER_READONLY inspection & stepping")
	assert_eq(astore.total_writes(), 0, "0 AchievementStore writes during omniscient OBSERVER_READONLY inspection & stepping")

	# 4. Positive control: non-tainted record_life_data still writes 1 entry.
	var ok_life: Dictionary = codex.record_life_data({"name": "Mortal", "mode": "one_life", "playthrough_status": "ended"})
	assert_false(ok_life.is_empty(), "non-observer non-sandbox record_life_data writes cleanly")
	assert_eq(cstore.lives.size(), 1, "positive control wrote exactly 1 Lives entry")


func test_repo_wide_static_grep_codex_write_sites_enforce_sandbox_taint() -> void:
	var root_abs: String = ProjectSettings.globalize_path("res://src/gameplay")
	var gd_files: Array[String] = []
	_collect_gd_files(root_abs, gd_files)
	assert_true(gd_files.size() > 50, "scanned src/gameplay/ GDScript files (%d found)" % gd_files.size())

	var allowlisted_rel := {
		"meta/codex.gd": true,
		"meta/codex_store.gd": true,
	}
	var violations: Array[String] = []
	var checked_sites: int = 0

	for abs_path in gd_files:
		var rel: String = abs_path.replace("\\", "/")
		var marker: String = "/src/gameplay/"
		var idx: int = rel.find(marker)
		if idx >= 0:
			rel = rel.substr(idx + marker.length())
		if allowlisted_rel.has(rel):
			continue
		var txt: String = FileAccess.get_file_as_string(abs_path)
		var lines: PackedStringArray = txt.split("\n")
		for li in lines.size():
			var raw_line: String = lines[li]
			var stripped: String = raw_line.strip_edges()
			if stripped == "" or stripped.begins_with("#"):
				continue
			# Build a multi-line call window (up to 10 lines) so wrapped calls are inspected cleanly.
			var end_li: int = mini(lines.size(), li + 10)
			var window_parts: PackedStringArray = PackedStringArray()
			for wi in range(li, end_li):
				var wl: String = lines[wi].strip_edges()
				if not wl.begins_with("#"):
					window_parts.append(wl)
			var window_txt: String = " ".join(window_parts)

			var ctx_start: int = maxi(0, li - 6)
			var ctx_parts: PackedStringArray = PackedStringArray()
			for ci in range(ctx_start, end_li):
				var cl: String = lines[ci].strip_edges()
				if not cl.begins_with("#"):
					ctx_parts.append(cl)
			var ctx_txt: String = " ".join(ctx_parts)

			# Check 1: Codex.can_write(...) MUST pass 3 arguments (enforcing observer_or_sandbox / tainted).
			if stripped.contains("Codex.can_write("):
				checked_sites += 1
				var args_n: int = _count_call_args(window_txt, "Codex.can_write(")
				if args_n < 3:
					violations.append("%s:%d Codex.can_write() passes only %d args (must pass observer_or_sandbox)" % [rel, li + 1, args_n])

			# Check 2: codex.record( / (codex... as Codex).record( MUST pass 7 arguments.
			if (
				stripped.contains("codex.record(")
				or stripped.contains("as Codex).record(")
			):
				checked_sites += 1
				var tok: String = "codex.record(" if stripped.contains("codex.record(") else "as Codex).record("
				var args_n: int = _count_call_args(window_txt, tok)
				if args_n < 7:
					violations.append("%s:%d Codex.record() passes only %d args (must forward observer_or_sandbox)" % [rel, li + 1, args_n])

			# Check 3: record_cast_fate( / record_talisman_pattern( MUST pass 5 arguments.
			for fn_tok in [".record_cast_fate(", ".record_talisman_pattern("]:
				if stripped.contains(fn_tok):
					checked_sites += 1
					var args_n: int = _count_call_args(window_txt, fn_tok)
					if args_n < 5:
						violations.append("%s:%d %s passes only %d args (must forward observer_or_sandbox)" % [rel, li + 1, fn_tok, args_n])

			# Check 4: record_life( / record_life_data( MUST be guarded by sandbox/observer check in context.
			if stripped.contains(".record_life(") or stripped.contains(".record_life_data("):
				checked_sites += 1
				var has_guard: bool = (
					ctx_txt.contains("is_sandbox")
					or ctx_txt.contains("is_observer")
					or ctx_txt.contains("sandbox_tainted")
					or ctx_txt.contains("observer_or_sandbox")
				)
				if not has_guard:
					violations.append("%s:%d unguarded record_life/record_life_data call" % [rel, li + 1])

			# Check 5: Direct CodexStore mutator calls (.record_blueprint(, .add_life(, .add_cast_fate(, codex_store...promote().
			var is_direct_store_write: bool = (
				stripped.contains(".record_blueprint(")
				or stripped.contains(".add_life(")
				or stripped.contains(".add_cast_fate(")
				or (stripped.contains("codex_store") and stripped.contains(".promote("))
				or (stripped.contains("as CodexStore).promote("))
			)
			if is_direct_store_write:
				checked_sites += 1
				var guarded: bool = (
					ctx_txt.contains("Codex.can_write(")
					and (
						ctx_txt.contains("tainted")
						or ctx_txt.contains("sandbox_tainted")
						or ctx_txt.contains("observer_or_sandbox")
					)
				)
				if not guarded:
					violations.append("%s:%d direct CodexStore write missing Codex.can_write(..., tainted) guard" % [rel, li + 1])

	assert_true(checked_sites >= 8, "static grep verified all known Codex write sites (%d checked)" % checked_sites)
	assert_eq(violations.size(), 0, "repo-wide Codex write-site grep violations:\n%s" % "\n".join(violations))


static func _collect_gd_files(abs_dir: String, out: Array[String]) -> void:
	if not DirAccess.dir_exists_absolute(abs_dir):
		return
	for sub in DirAccess.get_directories_at(abs_dir):
		_collect_gd_files(abs_dir.path_join(sub), out)
	for fname in DirAccess.get_files_at(abs_dir):
		if fname.ends_with(".gd"):
			out.append(abs_dir.path_join(fname))


static func _count_call_args(src: String, token: String) -> int:
	var start: int = src.find(token)
	if start < 0:
		return 0
	var i: int = start + token.length()
	var depth: int = 1
	var args: int = 0
	var has_content: bool = false
	var in_str: String = ""
	while i < src.length() and depth > 0:
		var ch: String = src.substr(i, 1)
		if in_str != "":
			if ch == "\\" and i + 1 < src.length():
				i += 2
				continue
			if ch == in_str:
				in_str = ""
			i += 1
			continue
		if ch == "\"" or ch == "'":
			in_str = ch
			has_content = true
			i += 1
			continue
		if ch == "(" or ch == "[" or ch == "{":
			depth += 1
			has_content = true
		elif ch == ")" or ch == "]" or ch == "}":
			depth -= 1
			if depth == 0 and has_content:
				args += 1
		elif ch == "," and depth == 1:
			args += 1
			has_content = false
		elif ch != " " and ch != "\t" and ch != "\r" and ch != "\n":
			has_content = true
		i += 1
	return args


func test_set_person_flag_raw_triggers_zero_dirty_age_flush_or_put_mutations() -> void:
	var gd: GameData = TestFixtures.small_game_data(false, 40, 20, 25)
	var s: GameSession = _new_observer_session(gd, 9203)

	# Step 1 season so WorldTicker S2 populates SoA.
	# WorldTicker.tick() calls flush_all_ages() unconditionally at end of S2, so explicitly seed
	# a deferred dirty _s2_age_dirty[sl] == 1 entry on a living non-beast NPC after the tick.
	assert_true(bool(s.observer_step("1x").get("ok", false)), "step 1 season to populate People Sim SoA")
	var db: WorldDB = s.db
	assert_true(db.is_people_soa_ready(), "People Sim SoA is ready after tick")
	assert_true(db.are_person_slots_ready(), "person_slots_view is ready after tick")

	# Pick a living non-beast NPC slot and seed a genuinely dirty deferred age (_s2_age_dirty[sl] == 1).
	var pslots: Dictionary = db.person_slots_view()
	var people_tbl: Dictionary = db.table_view("people")
	var target_pid: String = ""
	var target_sl: int = -1
	for raw_pid in pslots:
		var sl: int = int(pslots[raw_pid])
		var rec_v: Variant = people_tbl.get(raw_pid, null)
		if not (rec_v is Dictionary):
			continue
		var rec: Dictionary = rec_v as Dictionary
		if (
			bool(rec.get("alive", false))
			and not bool(rec.get("is_beast", false))
			and sl >= 0
			and sl < db._s2_age_dirty.size()
			and sl < db._s2_age.size()
		):
			target_pid = str(raw_pid)
			target_sl = sl
			break
	assert_true(target_pid != "", "found a living non-beast NPC slot for deferred _s2_age_dirty test")
	if target_pid == "":
		return
	db._s2_age[target_sl] += 0.25
	db._s2_age_dirty[target_sl] = 1
	db._any_age_dirty = true

	var raw_rec: Dictionary = people_tbl[target_pid] as Dictionary
	var dict_age_before: float = float(raw_rec.get("age", 0.0))
	var had_aged_old_before: bool = raw_rec.has("aged_old")
	var s2_age_dirty_before: int = int(db._s2_age_dirty[target_sl])
	var any_age_dirty_before: bool = db.has_dirty_ages()
	var s2_dirty_before: int = int(db._s2_dirty[target_sl])
	var s2_dirty_q_before: int = db._s2_dirty_queue.size()
	var colony_dirty_before: Dictionary = db._colony_dirty_ids.duplicate(true)
	var hook_dirty_before: Dictionary = db._hook_dirty.duplicate(true)
	var hash_before: String = WorldTicker.sim_projection_hash(db)

	# Toggle observer_watched = true via set_person_flag_raw.
	assert_true(db.set_person_flag_raw(target_pid, "observer_watched", true), "set_person_flag_raw(..., true) returns true")
	assert_true(bool(raw_rec.get("observer_watched", false)), "observer_watched set in place")
	assert_eq(int(db._s2_age_dirty[target_sl]), s2_age_dirty_before, "zero sync_age_slot flush")
	assert_eq(db.has_dirty_ages(), any_age_dirty_before, "_any_age_dirty unchanged")
	assert_eq(float(raw_rec.get("age", 0.0)), dict_age_before, "raw dictionary age not flushed")
	assert_eq(raw_rec.has("aged_old"), had_aged_old_before, "lazy aged_old untouched")
	assert_eq(int(db._s2_dirty[target_sl]), s2_dirty_before, "zero mark_s2_dirty_slot mutation")
	assert_eq(db._s2_dirty_queue.size(), s2_dirty_q_before, "_s2_dirty_queue unchanged")
	assert_eq(db._colony_dirty_ids, colony_dirty_before, "zero colony dirty mutation")
	assert_eq(db._hook_dirty, hook_dirty_before, "zero mark_hook_dirty mutation")
	assert_eq(WorldTicker.sim_projection_hash(db), hash_before, "sim_projection_hash bit-identical after flag set")

	# Toggle back to false -> erases key cleanly with zero dirty/flush mutations.
	assert_true(db.set_person_flag_raw(target_pid, "observer_watched", false), "set_person_flag_raw(..., false) returns true")
	assert_false(raw_rec.has("observer_watched"), "observer_watched erased when set to false")
	assert_eq(int(db._s2_age_dirty[target_sl]), s2_age_dirty_before, "zero sync_age_slot flush on clear")
	assert_eq(int(db._s2_dirty[target_sl]), s2_dirty_before, "zero mark_s2_dirty_slot on clear")
	assert_eq(db._s2_dirty_queue.size(), s2_dirty_q_before, "_s2_dirty_queue unchanged on clear")
	assert_eq(db._colony_dirty_ids, colony_dirty_before, "zero colony dirty on clear")
	assert_eq(db._hook_dirty, hook_dirty_before, "zero hook dirty on clear")
	assert_eq(WorldTicker.sim_projection_hash(db), hash_before, "sim_projection_hash bit-identical after flag clear")

	# Reject non-allowlisted simulation keys.
	assert_false(db.set_person_flag_raw(target_pid, "linh_thach", 999999), "non-allowlisted key rejected")
	assert_false(db.set_person_flag_raw("nonexistent_pid", "observer_watched", true), "missing pid rejected")


func test_dead_watched_npc_memorial_retains_s11_and_fifo64_eviction_releases_retention() -> void:
	var gd: GameData = TestFixtures.small_game_data(false, 40, 20, 10)
	var s: GameSession = _new_observer_session(gd, 9204)
	var db: WorldDB = s.db

	# Insert an ordinary non-cast stranger NPC (no ties, no durable milestones, no cast_key).
	var pid_first: String = "p_stranger_mem_0"
	db.put(
		"people",
		{
			"id": pid_first,
			"name": "Tán Tu Ký Ức",
			"alive": true,
			"is_player": false,
			"is_beast": false,
			"realm_index": 0,
			"stage": 1,
			"age": 40.0,
			"born_year": s.year - 40,
			"location_id": "l_hub",
			"home_id": "l_hub",
			"sect_id": "",
			"attitude": 0,
			"met_player": false,
			"extra_bio_payload": "preserved_while_in_memorial",
		}
	)
	var w_res: Dictionary = s.observer_set_watch("npc", pid_first, true, 2)
	assert_true(bool(w_res.get("ok", false)), "watched stranger NPC")
	assert_true(bool((db.table_view("people")[pid_first] as Dictionary).get("observer_watched", false)), "flag set")

	# Kill pid_first silently (like war loss) and log ordinary non-news + npc_agency events.
	var p_rec: Dictionary = db.get_record("people", pid_first)
	var d_year: int = s.year
	p_rec["alive"] = false
	p_rec["death_year"] = d_year
	p_rec["death_cause"] = "Tử trận"
	db.put("people", p_rec)
	db.mark_dead(pid_first)

	var ev_ord: String = db.log_event(d_year, 0, "tick_duel", "Tán Tu Ký Ức tỷ thí.", [pid_first], [], [])
	var ev_ag: String = db.log_event(d_year, 1, "npc_agency", "Tán Tu Ký Ức du hành.", [pid_first], [], [])

	# Step once so post-tick watchlist liveness sweep migrates pid_first into memorials retaining observer_watched.
	var step_res: Dictionary = s.observer_step("1x")
	assert_true(bool(step_res.get("ok", false)), "observer_step runs liveness sweep")
	var obs_after_death: Dictionary = s.observer_state()
	assert_false(s._is_in_watchlist_npcs(obs_after_death, pid_first), "dead NPC removed from active watchlist_npcs")
	assert_true(s._is_in_memorials(obs_after_death, pid_first), "dead watched NPC migrated into memorials")
	assert_true(
		bool((db.table_view("people")[pid_first] as Dictionary).get("observer_watched", false)),
		"memorialized NPC retains observer_watched == true"
	)

	# Spring S11 compaction protects pid_first while in memorials; event pruning prunes expired
	# events from live `events` identically to unwatched worlds (P0 isolation) and archives
	# compact snapshots into `w_observer_state.archived_events`.
	var future_year: int = d_year + 60
	var s11_ctx: Dictionary = {}
	_WorldTickerPruning.compact_dead_strangers(db, future_year, "", 5, {}, [], {}, s11_ctx)
	var pruned_mem_n: int = _WorldTickerPruning.prune_old_events(db, future_year, "", 50, {}, [], {}, s11_ctx, 10)

	var rec_retained: Dictionary = db.table_view("people")[pid_first] as Dictionary
	assert_false(bool(rec_retained.get("compacted", false)), "memorialized dead NPC survives Spring S11 uncompacted")
	assert_eq(str(rec_retained.get("extra_bio_payload", "")), "preserved_while_in_memorial", "full record preserved")
	assert_true(pruned_mem_n >= 2, "expired memorial events pruned from live events table (P0 isolation)")
	assert_false(db.has_record("events", ev_ord), "ordinary event pruned from live events (archived in observer state)")
	assert_false(db.has_record("events", ev_ag), "npc_agency event pruned from live events (archived in observer state)")
	var obs_archived: Array = Array(db.peek_record("world", "w_observer_state").get("archived_events", []))
	var archived_id_set: Dictionary = {}
	for raw_ae in obs_archived:
		if raw_ae is Dictionary:
			archived_id_set[str((raw_ae as Dictionary).get("id", ""))] = true
	assert_true(archived_id_set.has(ev_ord), "ordinary event archived into w_observer_state.archived_events")
	assert_true(archived_id_set.has(ev_ag), "npc_agency event archived into w_observer_state.archived_events")

	# Add 64 more dead strangers into memorials -> FIFO-64 eviction pushes out pid_first and clears observer_watched!
	for i in range(1, 65):
		var other_pid: String = "p_stranger_mem_%d" % i
		db.put(
			"people",
			{
				"id": other_pid,
				"name": "Cố Nhân %d" % i,
				"alive": false,
				"death_year": d_year,
				"is_player": false,
				"is_beast": false,
				"realm_index": 0,
				"stage": 0,
				"age": 35.0,
				"born_year": d_year - 35,
				"attitude": 0,
				"met_player": false,
			}
		)
		db.mark_dead(other_pid)
		var m_res: Dictionary = s.observer_set_watch("memorial", other_pid, true)
		assert_true(bool(m_res.get("ok", false)), "added memorial %d" % i)

	var obs_evicted: Dictionary = s.observer_state()
	assert_eq(Array(obs_evicted.get("memorials", [])).size(), 64, "memorials capped at FIFO-64")
	assert_false(s._is_in_memorials(obs_evicted, pid_first), "oldest memorial pid_first evicted past FIFO-64")
	assert_false(
		bool((db.table_view("people")[pid_first] as Dictionary).get("observer_watched", false)),
		"FIFO-64 eviction clears observer_watched == false"
	)

	# Re-run Spring S11 compaction -> pid_first is now compacted!
	var s11_ctx2: Dictionary = {}
	var compacted_n: int = _WorldTickerPruning.compact_dead_strangers(db, future_year, "", 5, {}, [], {}, s11_ctx2)
	_WorldTickerPruning.prune_old_events(db, future_year, "", 50, {}, [], {}, s11_ctx2, 10)
	assert_true(compacted_n >= 1, "S11 compacted evicted memorial record")
	var rec_evicted: Dictionary = db.table_view("people")[pid_first] as Dictionary
	assert_true(bool(rec_evicted.get("compacted", false)), "evicted memorial is compacted after S11 release")
	assert_false(rec_evicted.has("extra_bio_payload"), "compacted stub drops non-stub fields")
	assert_false(db.has_record("events", ev_ord), "evicted memorial ordinary event absent from live events")
	assert_false(db.has_record("events", ev_ag), "evicted memorial npc_agency event absent from live events")


func test_identical_seed_observers_with_different_watchlists_replays_and_memorials_match_sim_hash() -> void:
	var gd: GameData = TestFixtures.small_game_data(false, 40, 20, 40)
	var seed_v: int = 9205
	var s_plain: GameSession = _new_observer_session(gd, seed_v)
	var s_watched: GameSession = _new_observer_session(gd, seed_v)

	assert_eq(
		s_watched.rng.state,
		s_plain.rng.state,
		"initial session.rng.state matches on identical seed"
	)
	assert_eq(
		WorldTicker.sim_projection_hash(s_watched.db),
		WorldTicker.sim_projection_hash(s_plain.db),
		"initial sim_projection_hash matches on identical seed"
	)

	# Pick up to 32 living non-beast cultivators (sorted deterministically) to watch on s_watched ONLY.
	var living_ids: Array[String] = []
	for p in s_watched.db.living():
		if not bool(p.get("is_beast", false)):
			living_ids.append(str(p.get("id", "")))
	living_ids.sort()
	var watch_count: int = mini(32, living_ids.size())
	assert_true(watch_count >= 20, "sufficient living NPCs to watch (%d)" % watch_count)
	for i in watch_count:
		var wr: Dictionary = s_watched.observer_set_watch("npc", living_ids[i], true, 2)
		assert_true(bool(wr.get("ok", false)), "watch NPC %d" % i)

	assert_eq(
		WorldTicker.sim_projection_hash(s_watched.db),
		WorldTicker.sim_projection_hash(s_plain.db),
		"sim_projection_hash remains bit-identical immediately after watching 32 living NPCs"
	)

	# Also seed a pair of dead strangers with a shared non-news event on BOTH worlds,
	# watching only w_dead on s_watched so Spring S11 retains the shared event on s_watched while pruning it on s_plain.
	# Use dead_y = year - 60 so the first Spring S11 (season 4, Y1201) prunes it on s_plain and retains it on s_watched.
	var dead_y: int = s_plain.year - 60
	for s_pair in [s_plain, s_watched]:
		var db_p: WorldDB = (s_pair as GameSession).db
		db_p.put(
			"people",
			{
				"id": "p_shared_watched_dead",
				"name": "Cố Nhân A",
				"alive": false,
				"death_year": dead_y,
				"is_player": false,
				"is_beast": false,
				"realm_index": 0,
				"stage": 0,
				"age": 42.0,
				"born_year": dead_y - 42,
				"attitude": 0,
				"met_player": false,
				"bio_extra": "alpha",
			}
		)
		db_p.mark_dead("p_shared_watched_dead")
		db_p.put(
			"people",
			{
				"id": "p_shared_unrelated_dead",
				"name": "Cố Nhân B",
				"alive": false,
				"death_year": dead_y,
				"is_player": false,
				"is_beast": false,
				"realm_index": 0,
				"stage": 0,
				"age": 45.0,
				"born_year": dead_y - 45,
				"attitude": 0,
				"met_player": false,
				"bio_extra": "beta",
			}
		)
		db_p.mark_dead("p_shared_unrelated_dead")
		db_p.log_event(
			dead_y,
			0,
			"tick_duel",
			"Cố Nhân A tỷ thí cùng Cố Nhân B.",
			["p_shared_watched_dead", "p_shared_unrelated_dead"],
			[],
			[]
		)
	# Put p_shared_watched_dead into memorials on s_watched ONLY.
	assert_true(
		bool(s_watched.observer_set_watch("memorial", "p_shared_watched_dead", true).get("ok", false)),
		"memorialized dead NPC with shared event on s_watched only"
	)

	# Run s_plain for 48 seasons first, then s_watched for 48 seasons (avoiding interleaved static-cache aliasing
	# if any, while still verifying bit-identical RNG and sim_projection_hash at every checkpoint).
	var total_seasons: int = 48
	var plain_rng_by_step: Dictionary = {}
	var plain_hash_by_step: Dictionary = {}
	for step_i in total_seasons:
		var r_p: Dictionary = s_plain.observer_step("1x")
		assert_true(bool(r_p.get("ok", false)), "plain observer_step %d ok" % step_i)
		if step_i < 4 or (step_i + 1) % 4 == 0:
			plain_rng_by_step[step_i] = s_plain.rng.state
		if (step_i + 1) % 4 == 0:
			plain_hash_by_step[step_i] = WorldTicker.sim_projection_hash(s_plain.db)

	for step_i in total_seasons:
		var r_w: Dictionary = s_watched.observer_step("1x")
		assert_true(bool(r_w.get("ok", false)), "watched observer_step %d ok" % step_i)

		# Mid-run watchlist churn on s_watched: rotate out an unwatched slot and watch another living NPC.
		if step_i == 12 or step_i == 28:
			var cur_wl: Array = Array(s_watched.observer_state().get("watchlist_npcs", []))
			if not cur_wl.is_empty():
				var first_e: Variant = cur_wl[0]
				var drop_id: String = str((first_e as Dictionary).get("pid", "")) if first_e is Dictionary else str(first_e)
				if drop_id != "":
					s_watched.observer_set_watch("npc", drop_id, false)
			for cand in s_watched.db.living():
				var cid: String = str(cand.get("id", ""))
				if not bool(cand.get("is_beast", false)) and cid != "" and not s_watched._is_in_watchlist_npcs(s_watched.observer_state(), cid):
					s_watched.observer_set_watch("npc", cid, true, 1)
					break

		# Assert RNG parity on every early season and every year (and sim_projection_hash after Spring S11).
		if step_i < 4 or (step_i + 1) % 4 == 0:
			assert_eq(
				s_watched.rng.state,
				int(plain_rng_by_step[step_i]),
				"session.rng.state bit-identical at season %d (replays=%d)"
				% [step_i + 1, Array(s_watched.observer_state().get("replay_descriptors", [])).size()]
			)
		if (step_i + 1) % 4 == 0:
			assert_eq(
				WorldTicker.sim_projection_hash(s_watched.db),
				str(plain_hash_by_step[step_i]),
				"sim_projection_hash bit-identical at season %d" % (step_i + 1)
			)

	# Verify S11 diverged ONLY on watched dead retention (unrelated dead stranger compacted on BOTH worlds!).
	var u_plain: Dictionary = s_plain.db.table_view("people")["p_shared_unrelated_dead"] as Dictionary
	var u_watched: Dictionary = s_watched.db.table_view("people")["p_shared_unrelated_dead"] as Dictionary
	assert_true(bool(u_plain.get("compacted", false)), "unrelated dead stranger compacted on plain observer")
	assert_true(
		bool(u_watched.get("compacted", false)),
		"shared event with dead memorial NEVER exempts unrelated dead stranger from S11 compaction"
	)
	var w_plain: Dictionary = s_plain.db.table_view("people")["p_shared_watched_dead"] as Dictionary
	var w_watched: Dictionary = s_watched.db.table_view("people")["p_shared_watched_dead"] as Dictionary
	assert_true(bool(w_plain.get("compacted", false)), "unwatched dead NPC compacted on plain observer")
	assert_false(bool(w_watched.get("compacted", false)), "memorialized dead NPC stayed uncompacted on watched observer")

	# Verify watched NPCs fought and triggered in-tick spectator replay_descriptors capture on s_watched ONLY.
	# (If small-world RNG didn't roll a watched S5 duel naturally within 48 seasons, also trigger a deterministic
	# in-tick replay capture on a living watched pair so capture_spectator_replay non-perturbation is always exercised.)
	var obs_w_final: Dictionary = s_watched.observer_state()
	var obs_p_final: Dictionary = s_plain.observer_state()
	assert_eq(Array(obs_p_final.get("replay_descriptors", [])).size(), 0, "plain observer captured 0 replay descriptors")
	if Array(obs_w_final.get("replay_descriptors", [])).is_empty():
		var w_list: Array = Array(obs_w_final.get("watchlist_npcs", []))
		var pair: Array[Dictionary] = []
		for raw_e in w_list:
			var epid: String = str((raw_e as Dictionary).get("pid", "")) if raw_e is Dictionary else str(raw_e)
			var er: Dictionary = s_watched.db.table_view("people").get(epid, {}) as Dictionary
			if not er.is_empty() and bool(er.get("alive", false)):
				pair.append(er)
				if pair.size() == 2:
					break
		assert_eq(pair.size(), 2, "found 2 living watched NPCs for replay capture check")
		var desc: Dictionary = WorldTicker.capture_spectator_replay(
			s_watched.gd,
			s_watched.db,
			s_watched.builds,
			pair[0],
			pair[1],
			str(pair[0].get("location_id", "")),
			s_watched.year,
			s_watched.season,
			str(pair[0].get("id", "")),
			false,
			0.55,
			0.20,
			"world_duel",
			"reenactment",
			str(seed_v),
			""
		)
		assert_false(desc.is_empty(), "capture_spectator_replay recorded descriptor")
		obs_w_final = s_watched.observer_state()
	assert_true(
		Array(obs_w_final.get("replay_descriptors", [])).size() > 0,
		"watched observer captured >= 1 spectator replay_descriptor"
	)

	# Final tick after replay capture confirms zero perturbation to RNG or canonical sim_projection_hash.
	assert_true(bool(s_plain.observer_step("1x").get("ok", false)), "post-replay plain step ok")
	assert_true(bool(s_watched.observer_step("1x").get("ok", false)), "post-replay watched step ok")
	assert_eq(s_watched.rng.state, s_plain.rng.state, "final rng.state bit-identical")
	assert_eq(
		WorldTicker.sim_projection_hash(s_watched.db),
		WorldTicker.sim_projection_hash(s_plain.db),
		"final sim_projection_hash bit-identical after multi-year ticks, replays, and S11 memorials"
	)


func test_sim_projection_hash_negative_control_unwatched_dead_npc_mutation_changes_hash() -> void:
	var gd: GameData = TestFixtures.small_game_data(false, 40, 20, 20)
	var s: GameSession = _new_observer_session(gd, 9206)
	var db: WorldDB = s.db

	# Seed BOTH a watched memorial dead NPC (exercising watch-narrowing codepath) and an unwatched dead NPC
	# past dead_retain_full_years so we prove narrowing ONLY exempts watch-only retained dead records.
	var old_dead_y: int = s.year - 60
	db.put("people", {
		"id": "p_neg_watched_mem",
		"name": "Cố Nhân Được Gắn Sao",
		"alive": false,
		"death_year": old_dead_y,
		"death_cause": "old_age",
		"is_player": false,
		"is_beast": false,
		"realm_index": 0,
		"stage": 0,
		"age": 40.0,
		"born_year": old_dead_y - 40,
		"attitude": 0,
		"met_player": false,
		"bio_extra": "watch_retained",
	})
	db.mark_dead("p_neg_watched_mem")
	assert_ok(s.observer_set_watch("memorial", "p_neg_watched_mem", true), "watched memorial seeded")

	db.put("people", {
		"id": "p_neg_unwatched_dead",
		"name": "Người Chết Không Gắn Sao",
		"alive": false,
		"death_year": old_dead_y,
		"death_cause": "illness",
		"is_player": false,
		"is_beast": false,
		"realm_index": 0,
		"stage": 0,
		"age": 42.0,
		"born_year": old_dead_y - 42,
		"attitude": 0,
		"met_player": false,
		"bio_extra": "unwatched_orig",
	})
	db.mark_dead("p_neg_unwatched_dead")

	var hash_before: String = WorldTicker.sim_projection_hash(db)

	# Negative control 1: mutating a non-stub field on an unwatched dead NPC MUST change sim_projection_hash.
	var unwatched_rec: Dictionary = db.table_view("people")["p_neg_unwatched_dead"] as Dictionary
	unwatched_rec["bio_extra"] = "unwatched_mutated"
	var hash_after_bio: String = WorldTicker.sim_projection_hash(db)
	assert_true(
		hash_after_bio != hash_before,
		"negative control: mutating bio_extra on an unwatched dead NPC MUST change sim_projection_hash"
	)

	# Negative control 2: mutating death_cause on an unwatched compacted dead NPC MUST also change sim_projection_hash.
	unwatched_rec["compacted"] = true
	var hash_compacted: String = WorldTicker.sim_projection_hash(db)
	unwatched_rec["death_cause"] = "thunder_strike"
	var hash_after_cause: String = WorldTicker.sim_projection_hash(db)
	assert_true(
		hash_after_cause != hash_compacted,
		"negative control: mutating death_cause on an unwatched compacted dead NPC MUST change sim_projection_hash"
	)


func test_sim_projection_hash_parity_past_y1215_with_watched_arc_coloc_and_agency_events() -> void:
	var gd: GameData = TestFixtures.small_game_data(false, 40, 20, 24)
	var seed_v: int = 9207
	var s_plain: GameSession = _new_observer_session(gd, seed_v)
	var s_watched: GameSession = _new_observer_session(gd, seed_v)

	# Deterministically pick 2 living non-beast cultivators to watch ONLY on s_watched.
	var living_ids: Array[String] = []
	for p in s_plain.db.living():
		if not bool(p.get("is_beast", false)):
			living_ids.append(str(p.get("id", "")))
	living_ids.sort()
	assert_true(living_ids.size() >= 2, "at least 2 living cultivators available")
	var pid_a: String = living_ids[0]
	var pid_b: String = living_ids[1]

	assert_ok(s_watched.observer_set_watch("npc", pid_a, true, 2), "watched pid_a on s_watched")
	assert_ok(s_watched.observer_set_watch("npc", pid_b, true, 2), "watched pid_b on s_watched")

	# Seed identical early-era (Y1200..Y1202) fast-prune events on BOTH worlds.
	# Past Y1215 (> 10y npc_agency_keep_years), Spring S11 prunes them on s_plain but retains them on s_watched.
	var seeded_types: Array[String] = [
		"arc_climax",
		"coloc_duel",
		"npc_agency",
		"arc_resolved",
		"npc_agency_death",
	]
	var plain_eids: Array[String] = []
	var watched_eids: Array[String] = []
	for i in seeded_types.size():
		var etype: String = seeded_types[i]
		var ev_year: int = 1200 + (i % 3)
		var eid_p: String = s_plain.db.log_event(
			ev_year, i % 4, etype, "Early %s." % etype, [pid_a, pid_b], [], [], {}
		)
		var eid_w: String = s_watched.db.log_event(
			ev_year, i % 4, etype, "Early %s." % etype, [pid_a, pid_b], [], [], {}
		)
		assert_eq(eid_w, eid_p, "identical seeded event id for %s" % etype)
		plain_eids.append(eid_p)
		watched_eids.append(eid_w)

	assert_eq(
		WorldTicker.sim_projection_hash(s_watched.db),
		WorldTicker.sim_projection_hash(s_plain.db),
		"initial sim_projection_hash matches before multi-decade stepping"
	)

	# Advance 64 seasons (16 full years: Y1200 -> Y1216, strictly past Y1215 & > 10y S11 pruning window).
	const TOTAL_SEASONS: int = 64
	var checkpoints: Array[int] = [47, 59, 63]  # Y1212, Y1215, Y1216
	var plain_rng_at: Dictionary = {}
	var plain_hash_at: Dictionary = {}
	for step_i in TOTAL_SEASONS:
		assert_ok(s_plain.observer_step("1x"), "plain step %d ok" % step_i)
		if checkpoints.has(step_i):
			plain_rng_at[step_i] = s_plain.rng.state
			plain_hash_at[step_i] = WorldTicker.sim_projection_hash(s_plain.db)

	for step_i in TOTAL_SEASONS:
		assert_ok(s_watched.observer_step("1x"), "watched step %d ok" % step_i)
		if checkpoints.has(step_i):
			assert_eq(
				s_watched.rng.state,
				int(plain_rng_at[step_i]),
				"rng.state bit-identical at step %d (year=%d)" % [step_i, s_watched.year]
			)
			assert_eq(
				WorldTicker.sim_projection_hash(s_watched.db),
				str(plain_hash_at[step_i]),
				"ADR-0002 sim_projection_hash bit-identical at step %d (year=%d)" % [step_i, s_watched.year]
			)

	assert_true(s_plain.year >= 1216 and s_watched.year >= 1216, "both worlds crossed past Y1215 (got Y%d)" % s_watched.year)

	# Prove zero S11 live-events divergence (P0 isolation): BOTH worlds pruned old agency/arc/coloc
	# events past Y1215, while the watched world archived compact snapshots into w_observer_state.archived_events.
	var watched_arch_ids: Dictionary = {}
	for raw_ae in Array(s_watched.db.peek_record("world", "w_observer_state").get("archived_events", [])):
		if raw_ae is Dictionary:
			watched_arch_ids[str((raw_ae as Dictionary).get("id", ""))] = true
	for i in seeded_types.size():
		var etype: String = seeded_types[i]
		assert_false(
			s_plain.db.has_record("events", plain_eids[i]),
			"unwatched world pruned old %s event past Y1215" % etype
		)
		assert_false(
			s_watched.db.has_record("events", watched_eids[i]),
			"watched world pruned old %s event from live events past Y1215 (P0 isolation)" % etype
		)
		assert_true(
			watched_arch_ids.has(watched_eids[i]),
			"watched world archived old %s event snapshot into w_observer_state.archived_events" % etype
		)

	# Verify BOTH the cached post-S11 hash path AND the uncached read-only fallback path on fresh clones!
	assert_eq(
		WorldTicker.sim_projection_hash(s_watched.db),
		WorldTicker.sim_projection_hash(s_plain.db),
		"post-Y1215 sim_projection_hash bit-identical despite retained watched arc_climax/coloc_duel/npc_agency events"
	)
	var clone_plain: WorldDB = WorldDB.from_dict(s_plain.db.to_dict(true), true, false)
	var clone_watched: WorldDB = WorldDB.from_dict(s_watched.db.to_dict(true), true, false)
	assert_eq(
		WorldTicker.sim_projection_hash(clone_watched),
		WorldTicker.sim_projection_hash(clone_plain),
		"uncached read-only fallback sim_projection_hash also bit-identical past Y1215"
	)
