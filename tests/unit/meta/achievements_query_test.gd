extends DaoTestSuite
## M2 Achievements Story 004 (`m2-ach-004`) — `GameQuery.achievements_view()` & Synthetic 11th Codex Book:
## - AC-1: `GameQuery.achievements_view(s, book)` pure-peek invariance (`to_dict()`, `rng.state`,
##   `AchievementStore.load_notice`), deep-copy isolation, eligibility gates & reasons, start-menu
##   `s == null` inspection, `s == null, book == null` empty snapshot, and `<= 10 ms` latency.
## - AC-2: Formula F5 orphan-ID clamping (`0 <= earned_count <= total`), category rollup invariants
##   (`11 + 11 + 4 + 6 + 4 + 4 = 40`), `ngu_can_hoa_than` structured tier progress, empty catalogue
##   zero-division safety, and preservation of unknown IDs on save/reload.
## - AC-3: Synthetic 11th `"achievements"` book in `GameQuery.codex_view(s)` (`counts_for_karma: false`,
##   `has_known_tier: false`), `codex_overview` 10-book purity, and `CodexStore` / `KarmicRules`
##   zero-Karma isolation.

const _Achievements := preload("res://src/gameplay/meta/achievements.gd")
const _AchievementStore := preload("res://src/gameplay/meta/achievement_store.gd")

var _tmp_dir: String = ""
var _seq: int = 0
var _cached_world_dump: Dictionary = {}
var _sessions_to_shutdown: Array[GameSession] = []


func before_test() -> void:
	_seq += 1
	_tmp_dir = "user://m2_ach004_query_%d_%d" % [OS.get_process_id(), _seq]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_tmp_dir))
	_sessions_to_shutdown = []


func after_test() -> void:
	for s in _sessions_to_shutdown:
		if s != null:
			s.shutdown()
	_sessions_to_shutdown = []
	if _tmp_dir != "":
		_remove_tree(ProjectSettings.globalize_path(_tmp_dir))
	_tmp_dir = ""


static func _remove_tree(abs_dir: String) -> void:
	if not DirAccess.dir_exists_absolute(abs_dir):
		return
	for sub in DirAccess.get_directories_at(abs_dir):
		_remove_tree(abs_dir.path_join(sub))
	for f in DirAccess.get_files_at(abs_dir):
		DirAccess.remove_absolute(abs_dir.path_join(f))
	DirAccess.remove_absolute(abs_dir)


func _tmp_file(name: String) -> String:
	return _tmp_dir.path_join(name)


func _track(s: GameSession) -> GameSession:
	_sessions_to_shutdown.append(s)
	return s


func _make_llm(gd: GameData) -> LlmService:
	var llm := LlmService.new(gd)
	llm.enabled = false
	return llm


func _base_world_dump() -> Dictionary:
	if _cached_world_dump.is_empty():
		var gd: GameData = game_data()
		var s := GameSession.new(gd, _make_llm(gd), TestFixtures.tree())
		s.ratings_background = false
		s.new_game(6262, {"mode": "roll", "name": "Truy Vấn", "gender": "male", "origin": "tan_tu", "playthrough_mode": "one_life"})
		_cached_world_dump = s.to_dict()
		s.shutdown()
	return _cached_world_dump.duplicate(true)


func _load_session(ach_inst: Variant = null, codex_inst: Variant = null) -> GameSession:
	var gd: GameData = game_data()
	var s := _track(GameSession.new(gd, _make_llm(gd), TestFixtures.tree(), codex_inst, ach_inst))
	s.ratings_background = false
	var res: Dictionary = s.load_dict(_base_world_dump())
	assert_bool(bool(res.get("ok", false))).is_true()
	return s


static func _find_entry(view: Dictionary, ach_id: String) -> Dictionary:
	for cat in Array(view.get("categories", [])):
		for e in Array(Dictionary(cat).get("entries", [])):
			if str(Dictionary(e).get("id", "")) == ach_id:
				return Dictionary(e)
	return {}


static func _reason_keys(elig: Dictionary) -> Array:
	return Array(elig.get("reason_entries", [])).map(func(r): return str(Dictionary(r).get("reason_key", "")))


# --- AC-1: Pure-peek invariance, deep copy, start-menu s == null, & latency ---

func test_ac1_pure_peek_invariance_deep_copy_start_menu_and_latency() -> void:
	var gd: GameData = game_data()
	var store := _AchievementStore.new("")
	store.earn("truc_co", {"life": "Lâm", "year": 1220, "age": 38})
	store.earn("dan_su", {"life": "Lâm", "year": 1240, "age": 58})
	store.earn("one_life_truc_co", {"life": "Lâm", "year": 1220, "age": 38})
	store.meta["hoa_than_root_tiers"] = [1, 3]
	store.load_notice = "sample notice"

	var s := _load_session(store)
	var before_dict: String = JSON.stringify(s.to_dict(), "", false, true)
	var before_rng_seed: int = s.rng.seed
	var before_rng_state: int = s.rng.state

	var t0: int = Time.get_ticks_usec()
	var v: Dictionary = GameQuery.achievements_view(s)
	var elapsed_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	print("m2-ach-004 achievements_view latency: %.3f ms" % elapsed_ms)

	# Latency guardrail <= 10 ms headless
	assert_float(elapsed_ms).is_less_equal(10.0)

	# Pure-peek invariance: to_dict(), rng, and load_notice untouched
	assert_str(JSON.stringify(s.to_dict(), "", false, true)).is_equal(before_dict)
	assert_int(s.rng.seed).is_equal(before_rng_seed)
	assert_int(s.rng.state).is_equal(before_rng_state)
	assert_str(store.load_notice).is_equal("sample notice")
	assert_str(str(v.get("notice", ""))).is_equal("sample notice")
	assert_str(str(v.get("notice_key", ""))).is_equal("ui.achievements.notice.store")
	assert_str(str(Dictionary(v.get("notice_params", {})).get("message", ""))).is_equal("sample notice")

	# Core snapshot shape
	assert_int(int(v.get("total", -1))).is_equal(40)
	assert_int(int(v.get("earned_count", -1))).is_equal(3)
	assert_float(float(v.get("pct", -1.0))).is_equal_approx(7.5, 0.001)
	assert_int(Array(v.get("categories", [])).size()).is_equal(6)
	assert_that(Array(v.get("hoa_than_root_tiers", []))).is_equal([1, 3])

	var e_truc: Dictionary = _find_entry(v, "truc_co")
	assert_bool(bool(e_truc.get("earned", false))).is_true()
	assert_str(str(e_truc.get("life", ""))).is_equal("Lâm")
	assert_int(int(e_truc.get("year", 0))).is_equal(1220)
	assert_int(int(e_truc.get("age", 0))).is_equal(38)
	assert_bool(bool(e_truc.get("one_life", true))).is_false()
	assert_bool(bool(e_truc.get("requires_tribulation", true))).is_false()

	var e_ol: Dictionary = _find_entry(v, "one_life_hoa_than")
	assert_bool(bool(e_ol.get("earned", true))).is_false()
	assert_bool(bool(e_ol.get("one_life", false))).is_true()
	assert_bool(bool(e_ol.get("requires_tribulation", false))).is_true()
	assert_str(str(e_ol.get("life", "x"))).is_equal("")
	assert_int(int(e_ol.get("year", -1))).is_equal(0)
	assert_int(int(e_ol.get("age", -1))).is_equal(0)

	# Deep-copy isolation: mutating every nested structure leaves subsequent reads intact
	var orig_name: String = str(Dictionary(Array(Dictionary(v.categories[0]).entries)[0]).name)
	Dictionary(Array(Dictionary(v.categories[0]).entries)[0])["name"] = "MUTATED"
	Array(v.hoa_than_root_tiers).append(99)
	Dictionary(v.eligibility)["can_earn_normal"] = false
	Array(Dictionary(v.eligibility).reasons).append("INJECTED")

	var v2: Dictionary = GameQuery.achievements_view(s)
	assert_str(str(Dictionary(Array(Dictionary(v2.categories[0]).entries)[0]).name)).is_equal(orig_name)
	assert_that(Array(v2.hoa_than_root_tiers)).is_equal([1, 3])
	assert_that(Array(store.meta.get("hoa_than_root_tiers", []))).is_equal([1, 3])
	assert_bool(bool(Dictionary(v2.eligibility).can_earn_normal)).is_true()
	assert_int(Array(Dictionary(v2.eligibility).reasons).size()).is_equal(0)

	# Start-menu support: s == null with explicit standalone book
	var standalone := _Achievements.new(gd, store)
	var v_menu: Dictionary = GameQuery.achievements_view(null, standalone)
	assert_int(int(v_menu.get("total", -1))).is_equal(40)
	assert_int(int(v_menu.get("earned_count", -1))).is_equal(3)
	assert_int(Array(v_menu.get("categories", [])).size()).is_equal(6)
	assert_str(str(v_menu.get("notice", ""))).is_equal("sample notice")
	assert_str(store.load_notice).is_equal("sample notice")
	var menu_elig: Dictionary = Dictionary(v_menu.get("eligibility", {}))
	assert_bool(bool(menu_elig.get("can_earn_normal", true))).is_false()
	assert_bool(bool(menu_elig.get("can_earn_one_life", true))).is_false()
	assert_bool(bool(menu_elig.get("can_earn_tribulation", true))).is_false()
	assert_bool(_reason_keys(menu_elig).has("ui.achievements.eligibility.no_active_life")).is_true()

	# Edge case: s == null, book == null -> clean empty well-formed dict, zero crash
	var v_empty: Dictionary = GameQuery.achievements_view(null, null)
	assert_int(int(v_empty.get("total", -1))).is_equal(0)
	assert_int(int(v_empty.get("earned_count", -1))).is_equal(0)
	assert_float(float(v_empty.get("pct", -1.0))).is_equal_approx(0.0, 0.0001)
	assert_int(Array(v_empty.get("categories", [])).size()).is_equal(0)
	assert_int(Array(v_empty.get("hoa_than_root_tiers", [])).size()).is_equal(0)
	assert_str(str(v_empty.get("notice", "x"))).is_equal("")


func test_ac1_eligibility_gates_and_semantic_reason_entries() -> void:
	var s := _load_session()
	# 1. Full eligible (Fated, uncheated, One Life, valid playthrough_id, Tribulation ON)
	var e_ok: Dictionary = Dictionary(GameQuery.achievements_view(s).get("eligibility", {}))
	assert_bool(bool(e_ok.can_earn_normal)).is_true()
	assert_bool(bool(e_ok.can_earn_one_life)).is_true()
	assert_bool(bool(e_ok.can_earn_tribulation)).is_true()
	assert_str(str(e_ok.birth_mode)).is_equal("thien_dinh")
	assert_str(str(e_ok.playthrough_mode)).is_equal(KarmicRules.MODE_ONE_LIFE)
	assert_bool(bool(e_ok.cheated)).is_false()
	assert_bool(bool(e_ok.death_reloaded)).is_false()
	assert_bool(bool(e_ok.tribulation_enabled)).is_true()
	assert_int(Array(e_ok.reason_entries).size()).is_equal(0)
	assert_int(Array(e_ok.reasons).size()).is_equal(0)

	# 2. Tribulation OFF blocks tribulation only; normal & lower one_life stay eligible
	s.tribulation_enabled = false
	var e_trib: Dictionary = Dictionary(GameQuery.achievements_view(s).get("eligibility", {}))
	assert_bool(bool(e_trib.can_earn_normal)).is_true()
	assert_bool(bool(e_trib.can_earn_one_life)).is_true()
	assert_bool(bool(e_trib.can_earn_tribulation)).is_false()
	assert_bool(_reason_keys(e_trib).has("ui.achievements.eligibility.tribulation_off")).is_true()
	assert_int(Array(e_trib.reasons).size()).is_equal(Array(e_trib.reason_entries).size())
	s.tribulation_enabled = true

	# 3. One Life death_reloaded blocks one_life only
	s.death_reloaded = true
	var e_dr: Dictionary = Dictionary(GameQuery.achievements_view(s).get("eligibility", {}))
	assert_bool(bool(e_dr.can_earn_normal)).is_true()
	assert_bool(bool(e_dr.can_earn_one_life)).is_false()
	assert_bool(bool(e_dr.can_earn_tribulation)).is_true()
	assert_bool(_reason_keys(e_dr).has("ui.achievements.eligibility.death_reloaded")).is_true()
	s.death_reloaded = false

	# 4. One Life empty playthrough_id blocks one_life
	var orig_pt: String = s.playthrough_id
	s.playthrough_id = ""
	var e_pt: Dictionary = Dictionary(GameQuery.achievements_view(s).get("eligibility", {}))
	assert_bool(bool(e_pt.can_earn_normal)).is_true()
	assert_bool(bool(e_pt.can_earn_one_life)).is_false()
	assert_bool(_reason_keys(e_pt).has("ui.achievements.eligibility.missing_playthrough_id")).is_true()
	s.playthrough_id = orig_pt

	# 5. Continue mode blocks one_life only
	s.playthrough_mode = KarmicRules.MODE_CONTINUE
	var e_ct: Dictionary = Dictionary(GameQuery.achievements_view(s).get("eligibility", {}))
	assert_bool(bool(e_ct.can_earn_normal)).is_true()
	assert_bool(bool(e_ct.can_earn_one_life)).is_false()
	assert_bool(bool(e_ct.can_earn_tribulation)).is_true()
	assert_bool(_reason_keys(e_ct).has("ui.achievements.eligibility.continue_mode")).is_true()

	# 6. Cheated blocks all
	s.cheated = true
	var e_ch: Dictionary = Dictionary(GameQuery.achievements_view(s).get("eligibility", {}))
	assert_bool(bool(e_ch.can_earn_normal)).is_false()
	assert_bool(bool(e_ch.can_earn_one_life)).is_false()
	assert_bool(bool(e_ch.can_earn_tribulation)).is_false()
	assert_bool(_reason_keys(e_ch).has("ui.achievements.eligibility.cheated")).is_true()
	s.cheated = false

	# 7. Self-made (tu_dinh) blocks all
	s.player.birth_mode = "tu_dinh"
	var e_sm: Dictionary = Dictionary(GameQuery.achievements_view(s).get("eligibility", {}))
	assert_bool(bool(e_sm.can_earn_normal)).is_false()
	assert_bool(bool(e_sm.can_earn_one_life)).is_false()
	assert_bool(bool(e_sm.can_earn_tribulation)).is_false()
	assert_bool(_reason_keys(e_sm).has("ui.achievements.eligibility.self_made")).is_true()


# --- AC-2: Formula F5 orphan-ID clamping, category rollups, & tier progress ---

func test_ac2_formula_f5_orphan_id_clamping_category_rollups_and_tier_progress() -> void:
	var store_path: String = _tmp_file("f5_orphans.json")
	var store := _AchievementStore.new(store_path)
	# 3 valid catalogue IDs + 2 unknown legacy/modded IDs
	store.earn("truc_co", {"life": "Lâm", "year": 1220, "age": 35})
	store.earn("dan_su", {"life": "Lâm", "year": 1250, "age": 65})
	store.earn("tan_tu_ket_dan", {"life": "Lâm", "year": 1270, "age": 85})
	store.earn("mod_custom_1", {"life": "Mod", "year": 1300, "age": 40})
	store.earn("mod_custom_2", {"life": "Mod", "year": 1301, "age": 41})
	store.meta["hoa_than_root_tiers"] = [3, 1]

	var s := _load_session(store)
	var v: Dictionary = GameQuery.achievements_view(s)

	assert_int(int(v.get("total", -1))).is_equal(40)
	assert_int(int(v.get("earned_count", -1))).is_equal(3)
	assert_float(float(v.get("pct", -1.0))).is_equal_approx(7.5, 0.001)

	# Category totals [11, 11, 4, 6, 4, 4] (sum 40) and category earned_counts sum to 3
	var cats: Array = Array(v.get("categories", []))
	assert_int(cats.size()).is_equal(6)
	var cat_totals: Array = []
	var sum_total: int = 0
	var sum_earned: int = 0
	for raw_c in cats:
		var cd: Dictionary = Dictionary(raw_c)
		assert_str(str(cd.get("name_key", ""))).is_equal("ui.achievements.cat." + str(cd.get("id", "")))
		assert_str(str(cd.get("name", ""))).is_not_empty()
		var ct: int = int(cd.get("total", -1))
		var ce: int = int(cd.get("earned_count", -1))
		assert_int(ct).is_equal(Array(cd.get("entries", [])).size())
		cat_totals.append(ct)
		sum_total += ct
		sum_earned += ce
	assert_that(cat_totals).is_equal([11, 11, 4, 6, 4, 4])
	assert_int(sum_total).is_equal(40)
	assert_int(sum_earned).is_equal(3)

	# ngu_can_hoa_than structured tier progress (2 / 5, completed [1, 3], remaining [2, 4, 5])
	assert_that(Array(v.get("hoa_than_root_tiers", []))).is_equal([1, 3])
	var ngu: Dictionary = _find_entry(v, "ngu_can_hoa_than")
	assert_str(str(ngu.get("progress_key", ""))).is_equal("ui.achievements.progress.root_tier_mastery")
	var pp: Dictionary = Dictionary(ngu.get("progress_params", {}))
	assert_int(int(pp.get("earned", -1))).is_equal(2)
	assert_int(int(pp.get("total", -1))).is_equal(5)
	assert_that(Array(pp.get("earned_tiers", []))).is_equal([1, 3])
	assert_that(Array(pp.get("remaining_tiers", []))).is_equal([2, 4, 5])
	assert_that(Array(pp.get("required_tiers", []))).is_equal([1, 2, 3, 4, 5])
	assert_bool(str(ngu.get("progress_text", "")).contains("2 / 5")).is_true()

	# Save and reload: unknown modded IDs remain preserved untouched in store.earned
	assert_bool(store.save()).is_true()
	var reloaded := _AchievementStore.new(store_path)
	assert_bool(reloaded.has("mod_custom_1")).is_true()
	assert_bool(reloaded.has("mod_custom_2")).is_true()
	assert_int(reloaded.earned.size()).is_equal(5)

	# Edge case: all 40 valid + 2 unknown -> earned_count == 40, pct == 100.0 (never 105.0)
	for raw_a in s.achievements.all():
		var aid: String = str(Dictionary(raw_a).get("id", ""))
		store.earn(aid, {"life": "Full", "year": 1400, "age": 120})
	assert_int(store.earned.size()).is_equal(42)
	var v_full: Dictionary = GameQuery.achievements_view(s)
	assert_int(int(v_full.get("total", -1))).is_equal(40)
	assert_int(int(v_full.get("earned_count", -1))).is_equal(40)
	assert_float(float(v_full.get("pct", -1.0))).is_equal_approx(100.0, 0.0001)

	# Edge case: empty catalogue (total == 0) -> pct == 0.0 (no divide-by-zero)
	var empty_files: Dictionary = game_data().registry.files().duplicate()
	empty_files["meta_achievements"] = {"schema_version": 1, "categories": [], "achievements": []}
	var gd_empty := GameData.new()
	gd_empty.setup(DataRegistry.from_files(empty_files))
	var empty_book := _Achievements.new(gd_empty, store)
	var v_zero: Dictionary = GameQuery.achievements_view(null, empty_book)
	assert_int(int(v_zero.get("total", -1))).is_equal(0)
	assert_int(int(v_zero.get("earned_count", -1))).is_equal(0)
	assert_float(float(v_zero.get("pct", -1.0))).is_equal_approx(0.0, 0.0001)


# --- AC-3: Synthetic 11th book in GameQuery.codex_view(s) & zero-Karma isolation ---

func test_ac3_synthetic_11th_codex_book_and_zero_karma_isolation() -> void:
	var codex_store := CodexStore.new("")
	var ach_store := _AchievementStore.new("")
	var s := _load_session(ach_store, codex_store)
	s.playthrough_mode = KarmicRules.MODE_CONTINUE
	s.player.birth_mode = "thien_dinh"
	s.player.realm_index = 0
	s.cheated = false
	s.k_new_this_life = 0

	# Earn 5 achievements through real GameSession.run() with 0 Codex entries
	s.player.skills["dan_dao"] = {"level": 6, "xp": 0.0}
	s.player.skills["luyen_khi"] = {"level": 5, "xp": 0.0}
	s.player.skills["phu_luc"] = {"level": 5, "xp": 0.0}
	s.player.formations["tu_linh"] = 5
	s.player.age = 305.0
	var run_out: Dictionary = s.run(func() -> Dictionary:
		return {"ok": true, "lines": []}
	)
	assert_int(Array(run_out.get("newly_earned_achievements", [])).size()).is_equal(5)
	assert_int(ach_store.earned.size()).is_equal(5)

	# codex_overview stays strictly scoped to the 10 Codex books
	var ov: Dictionary = GameQuery.codex_overview(s)
	assert_int(Array(ov.get("books", [])).size()).is_equal(10)

	# codex_view pure-peek check + synthetic 11th "achievements" book
	var before_dict: String = JSON.stringify(s.to_dict(), "", false, true)
	var before_rng_state: int = s.rng.state
	var cv: Dictionary = GameQuery.codex_view(s)
	assert_str(JSON.stringify(s.to_dict(), "", false, true)).is_equal(before_dict)
	assert_int(s.rng.state).is_equal(before_rng_state)

	var books: Array = Array(cv.get("books", []))
	assert_int(books.size()).is_equal(11)
	for i in Codex.ALL_BOOKS.size():
		assert_str(str(Dictionary(books[i]).get("id", ""))).is_equal(Codex.ALL_BOOKS[i])

	var book11: Dictionary = Dictionary(books[10])
	assert_str(str(book11.get("id", ""))).is_equal("achievements")
	assert_str(str(book11.get("name_key", ""))).is_equal("ui.codex.book.achievements")
	assert_str(str(book11.get("name", ""))).is_equal("Achievements (Thành Tựu)")
	assert_str(str(book11.get("effect", "x"))).is_equal("")
	assert_bool(bool(book11.get("counts_for_karma", true))).is_false()
	assert_bool(bool(book11.get("has_known_tier", true))).is_false()
	assert_int(int(book11.get("earned", -1))).is_equal(5)
	assert_int(int(book11.get("total", -1))).is_equal(40)

	var embedded_av: Dictionary = Dictionary(cv.get("achievements", {}))
	assert_int(int(embedded_av.get("earned_count", -1))).is_equal(5)
	assert_int(int(embedded_av.get("total", -1))).is_equal(40)
	assert_bool(Dictionary(cv.get("by_book", {})).has("achievements")).is_false()

	# Zero-Karma & CodexStore / meta_codex.json isolation
	assert_int(s.codex.books_meta().size()).is_equal(10)
	for bm in s.codex.books_meta():
		assert_str(str(Dictionary(bm).get("id", ""))).is_not_equal("achievements")
	assert_int(codex_store.total_entries()).is_equal(0)
	assert_int(codex_store.entries_in("achievements").size()).is_equal(0)
	assert_int(s.k_new_this_life).is_equal(0)

	var karma_before_death: int = KarmicRules.karma_earned(
		s.gd, KarmicRules.MODE_CONTINUE, s.player.birth_mode, s.cheated,
		s.player.realm_index, s.is_heir_life, s.start_realm_this_life, s.k_new_this_life
	)
	assert_int(karma_before_death).is_equal(0)

	# Dying in Continue mode with 5 achievements and 0 Codex entries awards 0 Karma from achievements
	var lives_before: int = codex_store.lives.size()
	var karma_before_total: int = s.karma
	s._end_life("Old age", "", "old_age")
	var succ_opts: Dictionary = s.succession_options()
	assert_int(int(succ_opts.get("karma_earned", -1))).is_equal(0)
	assert_int(s.karma).is_equal(karma_before_total)
	assert_int(codex_store.total_entries()).is_equal(0)
	assert_int(codex_store.lives.size()).is_equal(lives_before + 1)

	# Deep-copy check on codex_view synthetic book & embedded achievements
	book11["earned"] = 999
	embedded_av["earned_count"] = 999
	var cv2: Dictionary = GameQuery.codex_view(s)
	assert_int(int(Dictionary(Array(cv2.books)[10]).earned)).is_equal(5)
	assert_int(int(Dictionary(cv2.achievements).earned_count)).is_equal(5)
	assert_int(codex_store.total_entries()).is_equal(0)
	assert_int(codex_store.lives.size()).is_equal(lives_before + 1)
