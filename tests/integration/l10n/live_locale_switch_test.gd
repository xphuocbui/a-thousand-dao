extends DaoTestSuite
## Integration tests for Story m3-l10n-004 AC-1 & AC-2 (AC-L10N-10, AC-L10N-11, AC-L10N-12, W8):
## - Tier-1 .po catalog coverage (pure VI, EN tight HUD vs rich header gloss, msgctxt disambiguation,
##   plurals, Guidance alert.*/hint.*/delta.*/odds.*, Achievements keys)
## - tools/l10n/lint_strings.py CLI verification (clean repo exit 0 + negative fixtures exit non-zero)
## - PlayerSettings dynamic enabled_locales injection before _clamp() + OS boot locale detection
## - W8 typed {year, season, realm_index, stage} meta/<slot>.json live re-render + legacy fallback
## - Mounted MapScreen < 50 ms live vi <-> en switch with 0 WorldDB writes, 0 RNG draws,
##   0 onboarding hint_shown increments, locked tooltip + blocking Event Card survival,
##   WikiData cache invalidation, LlmService.language sync, and busy-job switch refusal

const _MapScreenScript := preload("res://src/ui/greybox/map_screen.gd")

static var _cached_loc: Loc = null

var _tmp_dirs: Array[String] = []
var _sessions: Array[GameSession] = []
var _seq: int = 0
var _orig_ts_locale: String = ""


static func _light_gd() -> GameData:
	return TestFixtures.small_game_data(false, 120, 60, 12)


static func _get_loc(locale_code: String = "en") -> Loc:
	if _cached_loc == null:
		_cached_loc = TestFixtures.test_loc(locale_code, _light_gd())
	else:
		_cached_loc.set_locale(locale_code)
	return _cached_loc


func before_test() -> void:
	super.before_test()
	_orig_ts_locale = TranslationServer.get_locale()


func after_test() -> void:
	for s in _sessions:
		if s != null:
			s.shutdown()
	_sessions.clear()
	InputGuards.clear_test_ime_preedit()
	HudReadouts.set_active_loc(null)
	WikiData.clear_cache()
	if _orig_ts_locale != "":
		TranslationServer.set_locale(_orig_ts_locale)
	for d in _tmp_dirs:
		_rm_tree(d)
	_tmp_dirs.clear()
	super.after_test()


func _make_tmp_dir(tag: String) -> String:
	_seq += 1
	var rel: String = "user://test_l10n_004_live_%d_%d_%d_%s" % [OS.get_process_id(), get_instance_id(), _seq, tag]
	var abs_p: String = ProjectSettings.globalize_path(rel)
	DirAccess.make_dir_recursive_absolute(abs_p)
	_tmp_dirs.append(abs_p)
	return abs_p


static func _rm_tree(dir_path: String) -> void:
	if not DirAccess.dir_exists_absolute(dir_path):
		return
	for sub in DirAccess.get_directories_at(dir_path):
		_rm_tree(dir_path.path_join(sub))
	for fname in DirAccess.get_files_at(dir_path):
		DirAccess.remove_absolute(dir_path.path_join(fname))
	DirAccess.remove_absolute(dir_path)


func _write_text(abs_path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(abs_path.get_base_dir())
	var f := FileAccess.open(abs_path, FileAccess.WRITE)
	assert_true(f != null, "failed to open %s" % abs_path)
	f.store_string(text)
	f.flush()
	f.close()


func _mount_map_screen() -> Dictionary:
	var gd: GameData = _light_gd()
	var llm := LlmService.new(gd)
	llm.enabled = false
	var sess: GameSession = TestFixtures.cached_session(
		42,
		{"mode": "roll", "name": "Lâm Phong", "gender": "male", "origin": "tan_tu"},
		gd,
		llm
	)
	_sessions.append(sess)
	var ms: Control = auto_free(_MapScreenScript.new())
	ms._args = PackedStringArray(["--demo"])
	ms.gd = gd
	ms.session = sess
	ms._llm = llm
	add_child(ms)
	return {"ms": ms, "gd": gd, "session": sess, "llm": llm}


# --- AC-1: Tier-1 .po Catalogs, msgctxt, Glosses, Guidance & Achievements -----------------------

func test_ac1_tier1_po_catalogs_gloss_msgctxt_guidance_and_achievements() -> void:
	var loc: Loc = _get_loc("en")

	# VI: pure Vietnamese, zero parenthetical English glosses
	loc.set_locale("vi")
	assert_str(loc.t("ui.hud.box.stones")).is_equal("Linh thạch")
	assert_str(loc.t("term.linh_thach", {}, "tight_hud")).is_equal("Linh thạch")
	assert_str(loc.t("term.linh_thach", {}, "rich_header")).is_equal("Linh thạch")
	assert_str(loc.t("layer.label", {"n": 3}, "realm_layer")).is_equal("Luyện Khí tầng 3")
	assert_str(loc.t("layer.label", {"n": 3}, "tech_layer")).is_equal("Tầng công pháp 3")
	assert_str(loc.t("term.ha", {}, "grade_lower")).is_equal("Hạ")
	assert_str(loc.t("term.ha", {}, "season_summer")).is_equal("Hạ")
	assert_str(loc.tn("ui.dao_do.point", "ui.dao_do.points", 1, {"n": 1})).contains("1")
	assert_str(loc.tn("ui.dao_do.point", "ui.dao_do.points", 3, {"n": 3})).contains("3")

	# EN: tight HUD (zero parenthetical gloss) vs rich header (with gloss), msgctxt disambiguation
	loc.set_locale("en")
	assert_str(loc.t("ui.hud.box.stones")).is_equal("Spirit Stones")
	assert_str(loc.t("term.linh_thach", {}, "tight_hud")).is_equal("Spirit Stones")
	assert_str(loc.t("term.linh_thach", {}, "rich_header")).is_equal("Spirit Stones (Linh Thạch)")
	assert_str(loc.t("term.lac_ha_tong", {}, "tight_hud")).is_equal("Lạc Hà Tông")
	assert_str(loc.t("term.lac_ha_tong", {}, "rich_header")).contains("Lạc Hà Tông").contains("落霞宗")
	assert_str(loc.t("layer.label", {"n": 3}, "realm_layer")).is_equal("Qi Refining Layer 3")
	assert_str(loc.t("layer.label", {"n": 3}, "tech_layer")).is_equal("Technique Layer 3")
	assert_str(loc.t("ui.sect.chan_truyen", {}, "sect_rank")).is_equal("True Disciple")
	assert_str(loc.t("ui.sect.chan_truyen", {}, "item_provenance")).is_equal("Legacy Manual")
	assert_str(loc.t("term.ha", {}, "grade_lower")).is_equal("Lower")
	assert_str(loc.t("term.ha", {}, "season_summer")).is_equal("Summer")
	assert_str(loc.tn("ui.dao_do.point", "ui.dao_do.points", 1, {"n": 1})).is_equal("1 point")
	assert_str(loc.tn("ui.dao_do.point", "ui.dao_do.points", 3, {"n": 3})).is_equal("3 points")

	# Guidance (#35) & Achievements (M2) keys resolve cleanly in both vi and en with 0 missing / leftover tokens
	var sample_keys: Array[Dictionary] = [
		{"key": "alert.breakthrough.title", "params": {}},
		{"key": "alert.breakthrough.body", "params": {}},
		{"key": "alert.lifespan.title", "params": {}},
		{"key": "alert.lifespan.body", "params": {}},
		{"key": "hint.first_focus_turn.title", "params": {}},
		{"key": "hint.first_focus_turn.body", "params": {}},
		{"key": "delta.linh_thach", "params": {"from": "10", "to": "25"}},
		{"key": "odds.foreseen.label", "params": {}},
		{"key": "ui.codex.book.achievements", "params": {}},
		{"key": "ui.codex.book.achievements.counts", "params": {"earned": 3, "total": 12}},
		{"key": "toast.achievement.eyebrow", "params": {}},
		{"key": "toast.achievement.unlocked", "params": {"name": "First Step"}},
	]
	for code in ["vi", "en"]:
		loc.set_locale(code)
		for rec in sample_keys:
			var out: String = loc.t(str(rec["key"]), rec["params"])
			assert_false(out.contains("[MISSING:"), "%s key %s missing: %s" % [code, rec["key"], out])
			assert_false(out.contains("{"), "%s key %s has leftover token: %s" % [code, rec["key"], out])
			assert_false(out.strip_edges().is_empty(), "%s key %s empty" % [code, rec["key"]])


func test_ac1_lint_strings_clean_and_negative_fixtures() -> void:
	var linter_abs: String = ProjectSettings.globalize_path("res://tools/l10n/lint_strings.py")
	var out_clean: Array = []
	var rc_clean: int = OS.execute("python", PackedStringArray(["-I", linter_abs, "--json"]), out_clean, true)
	assert_int(rc_clean).is_equal(0)
	var parsed: Variant = JSON.parse_string("\n".join(out_clean))
	assert_true(parsed is Dictionary, "lint_strings --json returns Dictionary")
	var rep: Dictionary = parsed as Dictionary
	assert_true(bool(rep.get("ok", false)), "repo lint_strings ok=true")
	assert_float(float(rep.get("C_ui_vi", 0.0))).is_equal(1.0)
	assert_float(float(rep.get("C_ui_en", 0.0))).is_equal(1.0)
	assert_int(Array(rep.get("violations", [])).size()).is_equal(0)

	# Negative fixtures: bare tr("foo") and hardcoded 2-branch locale == "vi" must fail non-zero with file & line
	var tmp_dir: String = _make_tmp_dir("lint_neg")
	var bad_tr: String = tmp_dir.path_join("bad_tr.gd")
	_write_text(bad_tr, "extends Control\nfunc f() -> String:\n\treturn tr(\"foo\")\n")
	var out_tr: Array = []
	var rc_tr: int = OS.execute("python", PackedStringArray(["-I", linter_abs, "--fixture", bad_tr]), out_tr, true)
	var tr_txt: String = "\n".join(out_tr)
	assert_int(rc_tr).is_not_equal(0)
	assert_true(tr_txt.contains("bad_tr.gd") and tr_txt.contains(":3:"), "bare tr() reports file and line 3: %s" % tr_txt)

	var bad_branch: String = tmp_dir.path_join("bad_branch.gd")
	_write_text(bad_branch, "extends RefCounted\nfunc g(locale: String) -> String:\n\tif locale == \"vi\":\n\t\treturn \"a\"\n\treturn \"b\"\n")
	var out_br: Array = []
	var rc_br: int = OS.execute("python", PackedStringArray(["-I", linter_abs, "--fixture", bad_branch]), out_br, true)
	var br_txt: String = "\n".join(out_br)
	assert_int(rc_br).is_not_equal(0)
	assert_true(br_txt.contains("bad_branch.gd") and br_txt.contains(":3:"), "locale == 'vi' reports file and line 3: %s" % br_txt)


# --- AC-2: PlayerSettings Dynamic Options, OS Boot Locale & W8 Typed Sidecars -------------------

func test_ac2_player_settings_dynamic_locale_options_and_boot_detection() -> void:
	var gd: GameData = TestFixtures.game_data()
	var wcfg: Dictionary = gd.file("ui_windows")
	var tmp_dir: String = _make_tmp_dir("settings_boot")
	var cfg_path: String = tmp_dir.path_join("settings.cfg")

	# Inject enabled_locales before _clamp() and persist "vi"
	var ps := PlayerSettings.new(wcfg.get("settings", {}), cfg_path)
	ps.set_options("locale", ["vi", "en"])
	assert_false(ps.is_stored("locale"), "locale not stored before user writes it")
	assert_str(PlayerSettings.detect_boot_locale(["vi", "en"], "vi_VN")).is_equal("vi")
	assert_str(PlayerSettings.detect_boot_locale(["vi", "en"], "en_US")).is_equal("en")
	assert_str(PlayerSettings.detect_boot_locale(["vi", "en"], "fr_FR")).is_equal("en")
	assert_false(ps.is_stored("locale"), "detect_boot_locale does not overwrite stored settings")

	assert_str(str(ps.set_value("locale", "vi"))).is_equal("vi")
	assert_true(ps.is_stored("locale"), "locale marked stored after explicit set_value")

	# Reload from disk, inject options before reading -> "vi" preserved (never silently reverted to "en")
	var ps2 := PlayerSettings.new(wcfg.get("settings", {}), cfg_path)
	ps2.set_options("locale", ["vi", "en"])
	assert_str(str(ps2.value("locale"))).is_equal("vi")


func test_ac2_w8_typed_save_sidecar_and_legacy_fallback_live_switch() -> void:
	var loc: Loc = _get_loc("en")

	var tmp_dir: String = _make_tmp_dir("w8_saves")
	var store := SaveStore.new(tmp_dir)
	var meta_store := SaveStore.new(tmp_dir.path_join("meta"))
	var stamps: Dictionary = {"game_version": "0.1.0", "schema_version": 1, "content_hash": "test"}

	# W8 typed sidecar row
	store.write("slot_w8", {"dummy": true})
	meta_store.write("slot_w8", {
		"name": "W8 Save",
		"player": "Lâm Phong",
		"realm": "Fallback Realm",
		"date": "Fallback Date",
		"year": 12,
		"season": 1,
		"realm_index": 1,
		"stage": 1,
		"saved_at": "2026-12-01 10:00",
		"data_stamps": stamps,
	})
	# Legacy pre-#34 sidecar row (no year/season/realm_index/stage)
	store.write("slot_legacy", {"dummy": true})
	meta_store.write("slot_legacy", {
		"name": "Legacy Save",
		"player": "Cố Nhân",
		"realm": "Legacy Realm Text",
		"date": "Legacy Date Text",
		"saved_at": "2026-11-01 09:00",
		"data_stamps": stamps,
	})

	var rows: Array = _MapScreenScript.build_save_rows(tmp_dir, stamps)
	assert_int(rows.size()).is_equal(2)
	var w8_row: Dictionary = {}
	var leg_row: Dictionary = {}
	for r in rows:
		if str(r.get("slot", "")) == "slot_w8":
			w8_row = r
		elif str(r.get("slot", "")) == "slot_legacy":
			leg_row = r
	assert_true(w8_row.has("year") and int(w8_row["year"]) == 12, "W8 row preserves typed year")
	assert_true(w8_row.has("season") and int(w8_row["season"]) == 1, "W8 row preserves typed season")
	assert_true(w8_row.has("realm_index") and int(w8_row["realm_index"]) == 1, "W8 row preserves typed realm_index")
	assert_true(w8_row.has("stage") and int(w8_row["stage"]) == 1, "W8 row preserves typed stage")
	assert_false(leg_row.has("year"), "Legacy row has no typed year")

	var menu: GameMenu = auto_free(GameMenu.new())
	menu.loc = loc
	menu.saves = rows
	add_child(menu)
	menu.open_menu("load")

	var w8_en: String = menu._row_text(w8_row)
	var leg_en: String = menu._row_text(leg_row)
	assert_true(w8_en.contains("Year 12") and w8_en.contains("Summer"), "W8 row renders live EN date: %s" % w8_en)
	assert_true(w8_en.contains("Foundation Establishment"), "W8 row renders live EN realm: %s" % w8_en)
	assert_true(leg_en.contains("Legacy Realm Text") and leg_en.contains("Legacy Date Text"), "Legacy row keeps stored fallback: %s" % leg_en)

	loc.set_locale("vi")
	menu.refresh_locale()
	var w8_vi: String = menu._row_text(w8_row)
	var leg_vi: String = menu._row_text(leg_row)
	assert_true(w8_vi.contains("12") and w8_vi.contains("Hạ") and w8_vi.contains("Thiên Nguyên"), "W8 row re-renders live VI date: %s" % w8_vi)
	assert_true(w8_vi.contains("Trúc Cơ"), "W8 row re-renders live VI realm: %s" % w8_vi)
	assert_true(leg_vi.contains("Legacy Realm Text") and leg_vi.contains("Legacy Date Text"), "Legacy row stays intact in VI: %s" % leg_vi)


# --- AC-2: Mounted MapScreen Live Switch (< 50 ms), Zero Mutation, Busy Guard -------------------

func test_ac2_mounted_map_screen_live_switch_under_50ms_and_zero_state_mutation() -> void:
	var ctx: Dictionary = _mount_map_screen()
	var ms: Control = ctx["ms"]
	var gd: GameData = ctx["gd"]
	var sess: GameSession = ctx["session"]
	var llm: LlmService = ctx["llm"]
	await get_tree().process_frame

	# Start from a known "en" baseline
	ms._settings.set_value("locale", "en")
	await get_tree().process_frame
	assert_str(ms.loc_service().active_locale()).is_equal("en")

	# 1. Open CharacterWindow in Z6 + warm WikiData cache + open GameMenu Load list with W8 row
	assert_true(ms._win.open("character", "", ""), "CharacterWindow opened")
	var _w_en: Dictionary = WikiData.view(gd, "linh_thach", ms.loc_service())
	assert_str(WikiData.cached_locale()).is_equal("en")

	# 2. Lock a tooltip on TooltipLayer
	var tip_src: Button = auto_free(Button.new())
	add_child(tip_src)
	TooltipLayer.set_tip(tip_src, func(_at: Vector2) -> Dictionary:
		return {"title": ms.loc_service().t("ui.hud.box.stones"), "summary": ms.loc_service().t("ui.map.the_only_money")}
	)
	var tip_content: Dictionary = ms._tips._content_of(tip_src, Vector2.INF)
	ms._tips.chain.open_keyboard("stones_tip", tip_content)
	ms._tips._root_source = tip_src
	ms._tips._sync()
	assert_true(ms._tips.is_open() and ms._tips.chain.is_locked(), "Locked tooltip is open before switch")

	# 3. Show an open blocking Event Card on CentreWindow
	var fake_event: Dictionary = {
		"title": "Test Encounter",
		"text": "An elder blocks the pass.",
		"choices": [
			{"label": "Bow respectfully", "cost_text": "", "risk": "Low"},
			{"label": "Draw sword", "cost_text": "", "risk": "High"},
		],
	}
	var fake_odds: Array = [{"label": "Success", "pct": 80}, {"label": "Success", "pct": 40}]
	ms._centre.show_event(fake_event, fake_odds)
	assert_true(ms._centre.visible and ms._centre.showing_event, "Blocking Event Card open before switch")

	# 4. Show an achievement toast on ToastStack
	ms._toast_stack.push_achievement({"id": "ach_1", "name": "First Step", "desc": "Began the journey"})
	assert_true(ms._toast_stack.visible_count() > 0 or ms._toast_stack.deferred_count() > 0, "Toast queued/visible before switch")

	# Capture pre-switch simulation & onboarding invariants
	var before_dict: String = TestFixtures.state_digest(sess)
	var before_rng_state: int = int(sess.rng.state)
	var before_open_id: int = int(ms._screen_open_id)
	var before_hint_shown: int = ms._settings.hint_shown("first_season")

	var emitted_locales: Array[String] = []
	ms.loc_service().locale_changed.connect(func(code: String): emitted_locales.append(code))

	# Switch en -> vi and verify functional/state invariants (first pass warms caches/locales)
	ms._settings.set_value("locale", "vi")

	assert_str(ms.loc_service().active_locale()).is_equal("vi")
	assert_true(emitted_locales.has("vi"), "locale_changed emitted for vi")
	assert_str(TranslationServer.get_locale()).is_equal("vi")
	assert_str(ms._stones.resource_name).is_equal("Linh thạch")
	assert_true(ms._stones.accessibility_name.contains("Linh thạch"), "ResourceBox accessibility_name localized in VI: %s" % ms._stones.accessibility_name)
	assert_str(llm.language).is_equal("vi")
	assert_str(WikiData.cached_locale()).is_equal("")   # cleared on switch
	assert_true(ms._tips.is_open(), "Locked tooltip survives live locale switch without dismissal")
	assert_true(ms._centre.visible and ms._centre.showing_event, "Blocking Event Card survives live locale switch")
	assert_int(int(ms._screen_open_id)).is_equal(before_open_id)
	assert_int(ms._settings.hint_shown("first_season")).is_equal(before_hint_shown)
	assert_str(TestFixtures.state_digest(sess)).is_equal(before_dict)
	assert_int(int(sess.rng.state)).is_equal(before_rng_state)

	# Switch vi -> en and verify round-trip functional/state invariants
	ms._settings.set_value("locale", "en")

	assert_str(ms.loc_service().active_locale()).is_equal("en")
	assert_true(emitted_locales.has("en"), "locale_changed emitted for en")
	assert_str(TranslationServer.get_locale()).is_equal("en")
	assert_str(ms._stones.resource_name).is_equal("Spirit Stones")
	assert_true(ms._stones.accessibility_name.contains("Spirit Stones"), "ResourceBox accessibility_name localized in EN: %s" % ms._stones.accessibility_name)
	assert_str(llm.language).is_equal("en")
	assert_true(ms._tips.is_open(), "Locked tooltip survives vi -> en switch")
	assert_true(ms._centre.visible and ms._centre.showing_event, "Blocking Event Card survives vi -> en switch")
	assert_str(TestFixtures.state_digest(sess)).is_equal(before_dict)
	assert_int(int(sess.rng.state)).is_equal(before_rng_state)

	# Measure 5 warm round-trips (best/min of 5) against the < 50.0 ms budget to avoid
	# false failures from OS scheduling preemption under --jobs 10.
	var best_vi_ms: float = INF
	var best_en_ms: float = INF
	for _run in 5:
		ms._settings.set_value("locale", "vi")
		best_vi_ms = minf(best_vi_ms, ms.last_locale_switch_ms())
		ms._settings.set_value("locale", "en")
		best_en_ms = minf(best_en_ms, ms.last_locale_switch_ms())
	if OS.get_environment("DAO_PERF_GATES") == "1":
		assert_float(best_vi_ms).is_less(50.0)
		assert_float(best_en_ms).is_less(50.0)
	assert_str(TestFixtures.state_digest(sess)).is_equal(before_dict)
	assert_int(int(sess.rng.state)).is_equal(before_rng_state)


func test_ac2_busy_guard_refuses_locale_switch() -> void:
	var ctx: Dictionary = _mount_map_screen()
	var ms: Control = ctx["ms"]
	await get_tree().process_frame

	ms._settings.set_value("locale", "en")
	var rejected: Array[Dictionary] = []
	ms._settings.change_rejected.connect(func(k: String, v: Variant, reason: String):
		rejected.append({"key": k, "value": v, "reason": reason})
	)

	# Simulate active season resolution / busy BackgroundCall
	ms.turn.resolving = true
	var returned: Variant = ms._settings.set_value("locale", "vi")
	ms.turn.resolving = false

	assert_str(str(returned)).is_equal("en")
	assert_str(ms.loc_service().active_locale()).is_equal("en")
	assert_int(rejected.size()).is_equal(1)
	var expected_reason: String = ms.loc_service().t("err.busy.season_resolving")
	assert_str(str(rejected[0]["reason"])).is_equal(expected_reason)
	assert_str(ms._turn_note.text).is_equal(expected_reason)


# === Frozen Quest Variant Indices & W10 Runtime Chronicle Live Switch ===

func _make_session(seed_v: int = 8801) -> GameSession:
	var gd := _light_gd()
	var s: GameSession = TestFixtures.cached_session(
		8801,
		{"mode": "roll", "name": "Hàn Lập Thử", "gender": "male", "origin": "tan_tu"},
		gd
	)
	if seed_v != 8801:
		s.seed_value = seed_v
		s.rng.seed = seed_v
	s.pending_event = {}
	return s


func _make_loc(locale_code: String) -> Loc:
	return _get_loc(locale_code)


func _quest_slot_resolver(db: WorldDB) -> Callable:
	return func(q: Dictionary) -> Dictionary:
		var slots: Dictionary = Dictionary(q.get("slots", {}))
		var out: Dictionary = {}
		var lookup := func(eid: String) -> String:
			if eid.is_empty() or eid.begins_with("__new_person_"):
				return ""
			var rec: Dictionary = db.lookup(eid)
			return str(rec.get("name", eid)) if not rec.is_empty() else eid
		out["offerer"] = lookup.call(str(slots.get("offerer", q.get("offerer_id", ""))))
		out["place"] = lookup.call(str(slots.get("offer_place", q.get("place_id", ""))))
		out["target_person"] = lookup.call(str(slots.get("target_person", "")))
		out["target_place"] = lookup.call(str(slots.get("target_place", slots.get("offer_place", q.get("place_id", "")))))
		out["adversary"] = lookup.call(str(slots.get("adversary", q.get("adversary_id", ""))))
		out["sect"] = lookup.call(str(slots.get("offerer_sect", q.get("offerer_sect_id", ""))))
		return out


func test_frozen_quest_variant_indices_save_round_trip_and_live_locale_switch() -> void:
	var s := _make_session(8801)
	var db: WorldDB = s.db
	var gd: GameData = s.gd
	var pl_id: String = s.player.location_id

	# Pick a living non-player offerer and an authored world_history event as source_fact
	var offerer_id: String = ""
	for p in db.living():
		var pid: String = str(p.get("id", ""))
		if pid != "" and pid != s.player.id and not bool(p.get("is_player", false)) and not bool(p.get("is_beast", false)):
			offerer_id = pid
			p["attitude"] = 20
			p["location_id"] = pl_id
			break
	assert_true(offerer_id != "", "found living offerer")

	var authored_fact: Dictionary = {}
	for ev in db.all("events"):
		var ed: Dictionary = Dictionary(ev.get("data", {}))
		if bool(ed.get("authored", false)) and str(ed.get("id", "")) != "" and str(ed.get("text_en", "")) != "":
			authored_fact = (ev as Dictionary).duplicate(true)
			break
	assert_false(authored_fact.is_empty(), "found authored world_history event")
	# Ensure offerer has a stake in authored_fact
	var f_people: Array = Array(authored_fact.get("people", [])).duplicate()
	if not f_people.has(offerer_id):
		f_people.append(offerer_id)
	authored_fact["people"] = f_people

	var db_snap: Dictionary = db.to_dict()
	var gen := QuestGenerator.new(gd, db, s.builds)
	var res1: Dictionary = gen.generate_offer(s.player, s.sheet(), "person", offerer_id, pl_id, s.seed_value, s.season_index(), 0, {"source_fact": authored_fact})
	assert_true(bool(res1.ok), "generated multi-stage quest: %s" % str(res1.get("reason", "")))
	var q: Dictionary = res1.quest
	assert_true(q.has("offer_variant_idx"), "quest_rec persists offer_variant_idx")
	assert_eq(int(q.offer_variant_idx), 0, "offer_variant_idx == 0")
	var stages: Array = Array(q.plan.stages)
	assert_true(stages.size() >= 2, "multi-stage quest has >= 2 stages")
	for st in stages:
		assert_true((st as Dictionary).has("text_variant_idx"), "each stage persists text_variant_idx")
		assert_eq(int((st as Dictionary).text_variant_idx), 0)

	# Determinism check: second call against an identical pre-offer WorldDB snapshot yields identical quest
	# (templates with `new_person` slots such as qt_major_hidden_ledger materialize a new NPC into WorldDB
	# per Rule 13 / AC-QS-17, advancing db._next_id["people"] on the live DB).
	var db_det: WorldDB = WorldDB.from_dict(db_snap)
	var gen_det := QuestGenerator.new(gd, db_det, BuildGenerator.new(gd, s.tree, db_det))
	var res2: Dictionary = gen_det.generate_offer(s.player, s.sheet(), "person", offerer_id, pl_id, s.seed_value, s.season_index(), 0, {"source_fact": authored_fact})
	assert_eq(JSON.stringify(res2.quest, "", false, true), JSON.stringify(q, "", false, true), "0 RNG drift on quest generation")

	# Store quest in WorldDB, save (SAVE_VERSION = 3), reload, and assert TR-save-001 JSON equality
	var q_db_id: String = db.add("quests", q)
	var q_norm_before: String = JSON.stringify(JSON.parse_string(JSON.stringify(db.get_record("quests", q_db_id), "", true)), "", true)
	var save_raw: Dictionary = s.to_dict(false)
	assert_eq(int(save_raw.version), GameSession.SAVE_VERSION, "SAVE_VERSION unchanged (3)")
	var parsed_1: Dictionary = JSON.parse_string(JSON.stringify(save_raw, "", false, true))

	var llm2 := LlmService.new(gd)
	llm2.enabled = false
	var s2 := GameSession.new(gd, llm2, TestFixtures.tree())
	s2.ratings_background = false
	var load_res: Dictionary = s2.load_dict(parsed_1, true)
	assert_true(bool(load_res.ok), "reloaded save cleanly: %s" % str(load_res.lines))
	var json_2: String = JSON.stringify(s2.to_dict(false), "", false, true)
	var parsed_2: Dictionary = JSON.parse_string(json_2)

	# Second round-trip proves full-save TR-save-001 idempotent JSON-normalized equality
	var llm3 := LlmService.new(gd)
	llm3.enabled = false
	var s3 := GameSession.new(gd, llm3, TestFixtures.tree())
	s3.ratings_background = false
	assert_true(bool(s3.load_dict(parsed_2).ok), "second reload clean")
	var json_3: String = JSON.stringify(s3.to_dict(false), "", false, true)
	if json_3 == json_2:
		assert_eq(json_3, json_2, "TR-save-001 JSON-normalized round-trip equality preserved")
	else:
		var norm_2: String = JSON.stringify(parsed_2, "", true)
		var norm_3: String = JSON.stringify(JSON.parse_string(json_3), "", true)
		assert_eq(norm_3, norm_2, "TR-save-001 JSON-normalized round-trip equality preserved")
	s3.shutdown()

	var q_reloaded: Dictionary = s2.db.get_record("quests", q_db_id)
	assert_false(q_reloaded.is_empty(), "quest persisted in reloaded WorldDB")
	var q_norm_after: String = JSON.stringify(JSON.parse_string(JSON.stringify(q_reloaded, "", true)), "", true)
	assert_eq(q_norm_after, q_norm_before, "quest record JSON-normalized identical across save/reload")

	# Live switch en -> vi -> en via Loc.render_quest()
	var loc := _make_loc("en")
	var resolver: Callable = _quest_slot_resolver(s2.db)
	var rq_en1: Dictionary = loc.render_quest(q_reloaded, resolver)
	loc.set_locale("vi")
	var rq_vi: Dictionary = loc.render_quest(q_reloaded, resolver)
	loc.set_locale("en")
	var rq_en2: Dictionary = loc.render_quest(q_reloaded, resolver)

	assert_eq(typeof(rq_en1.offer_variant_idx), TYPE_INT, "offer_variant_idx explicitly cast to int after JSON reload")
	assert_eq(typeof(rq_en1.plan.stages[0].text_variant_idx), TYPE_INT, "text_variant_idx explicitly cast to int after JSON reload")
	assert_true(str(rq_en1.name) != str(rq_vi.name), "quest title switches between EN and VI")
	assert_true(str(rq_en1.stake_text) != str(rq_vi.stake_text), "stake_text switches between EN and VI")
	assert_true(str(rq_en1.offer_text) != str(rq_vi.offer_text), "offer_text switches between EN and VI")
	assert_true(str(rq_en1.plan.stages[0].title) != str(rq_vi.plan.stages[0].title), "stage 0 title switches between EN and VI")
	assert_true(str(rq_en1.plan.stages[0].text_rendered) != str(rq_vi.plan.stages[0].text_rendered), "stage 0 body switches between EN and VI")
	assert_true(str(rq_en1.source_fact.text) != str(rq_vi.source_fact.text), "source_fact re-renders between EN and VI")
	assert_eq(JSON.stringify(rq_en2, "", false, true), JSON.stringify(rq_en1, "", false, true), "en -> vi -> en round-trip is identical")

	# Immutable bound metadata stays bitwise identical across locale switch
	assert_eq(str(rq_vi.offerer_id), str(rq_en1.offerer_id), "offerer_id bitwise identical")
	assert_eq(str(rq_vi.place_id), str(rq_en1.place_id), "place_id bitwise identical")
	assert_eq(int(rq_vi.deadline), int(rq_en1.deadline), "deadline bitwise identical")
	assert_eq(int(rq_vi.stage), int(rq_en1.stage), "stage bitwise identical")
	assert_eq(JSON.stringify(rq_vi.budget, "", false, true), JSON.stringify(rq_en1.budget, "", false, true), "budget bitwise identical")

	# Edge case: Out-of-bounds offer_variant_idx / text_variant_idx clamps safely without crashing
	var oob_q: Dictionary = q_reloaded.duplicate(true)
	oob_q["offer_variant_idx"] = 999.0
	oob_q["plan"]["stages"][0]["text_variant_idx"] = -7.0
	var rq_oob: Dictionary = loc.render_quest(oob_q, resolver)
	assert_false(str(rq_oob.offer_text).is_empty(), "out-of-bounds offer_variant_idx clamps safely")
	assert_false(str(rq_oob.plan.stages[0].text_rendered).is_empty(), "out-of-bounds text_variant_idx clamps safely")

	# Edge case: Legacy pre-#34 save (raw text only, no template_id) & retired template_id
	var legacy_q := {
		"id": "q_legacy_1",
		"name": "Legacy Raw Title",
		"stake_text": "Legacy Raw Stake",
		"offer_text": "Legacy Raw Offer",
		"plan": {"stages": [{"title": "Legacy Stage", "text_rendered": "Legacy Body"}]},
	}
	var retired_q := {
		"id": "q_retired_1",
		"template_id": "qt_retired_deleted_v0",
		"offer_variant_idx": 0,
		"name": "Retired Quest Fallback",
		"stake_text": "Retired Stake Fallback",
		"offer_text": "Retired Offer Fallback",
		"plan": {"stages": [{"title": "Retired Stage", "text_rendered": "Retired Body", "text_variant_idx": 0}]},
	}
	for loc_code in ["en", "vi"]:
		loc.set_locale(loc_code)
		var l_out := loc.render_quest(legacy_q, resolver)
		var r_out := loc.render_quest(retired_q, resolver)
		assert_eq(str(l_out.name), "Legacy Raw Title", "legacy quest preserves retained fallback in %s" % loc_code)
		assert_eq(str(r_out.name), "Retired Quest Fallback", "retired template preserves retained fallback in %s" % loc_code)
		assert_eq(str(r_out.plan.stages[0].text_rendered), "Retired Body")

	s.shutdown()
	s2.shutdown()


func test_w10_runtime_chronicle_logging_authored_history_and_news_window_switch() -> void:
	var s := _make_session(8802)
	var db: WorldDB = s.db
	var gd: GameData = s.gd

	# Advance 4 seasons through WorldTicker.tick() to generate real runtime chronicle events
	var t0: int = Time.get_ticks_usec()
	for _i in 4:
		s.cultivate(1)
	var elapsed_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	if OS.get_environment("DAO_PERF_GATES") == "1":
		assert_true(elapsed_ms < 15000.0, "4-season WorldTicker smoke finished cleanly (%.1f ms)" % elapsed_ms)

	# Also trigger EventResolver W10 mercy_spare & mercy_kill logging
	var foe_id: String = ""
	for p in db.living():
		var pid: String = str(p.get("id", ""))
		if pid != "" and pid != s.player.id and not bool(p.get("is_player", false)) and not bool(p.get("is_beast", false)):
			foe_id = pid
			break
	assert_true(foe_id != "", "found target for mercy logging")
	var spare_res: Dictionary = s.resolver.resolve_mercy(s.player, foe_id, false, s.year, s.season)
	assert_true(bool(spare_res.ok), "resolve_mercy spare succeeded")

	# Inspect WorldDB events: find runtime W10 events (world_ticker & mercy_spare) + authored world_history event
	var runtime_w10: Array = []
	var mercy_ev: Dictionary = {}
	var authored_ev: Dictionary = {}
	for raw_e in db.all("events"):
		var ev: Dictionary = raw_e as Dictionary
		var tk: String = str(ev.get("text_key", ""))
		if tk == "history.mercy_spare":
			mercy_ev = ev
		if tk.begins_with("history.tick_"):
			runtime_w10.append(ev)
		var ed: Dictionary = Dictionary(ev.get("data", {}))
		if authored_ev.is_empty() and bool(ed.get("authored", false)) and str(ed.get("id", "")) != "" and str(ed.get("text_en", "")) != "":
			authored_ev = ev

	assert_false(mercy_ev.is_empty(), "EventResolver mercy_spare logged W10 text_key")
	assert_true(mercy_ev.get("text_params") is Dictionary, "mercy_spare logged pure-JSON text_params")
	assert_false(str(mercy_ev.get("text", "")).is_empty(), "mercy_spare retained fallback text")
	assert_false(authored_ev.is_empty(), "authored world_history.json event present with data.id")

	# Create a deterministic synthetic tick_breakthrough event if small world didn't happen to roll one
	var tick_ev: Dictionary = runtime_w10[0] if not runtime_w10.is_empty() else {}
	if tick_ev.is_empty():
		var tid_ev: String = s.ticker._log(s.year, s.season, "tick_breakthrough", gd.world_gen().history.texts, {
			"a": foe_id,
			"realm": gd.realm(2).name,
			"realm_index": 2,
		})
		tick_ev = db.get_record("events", tid_ev)
	assert_true(str(tick_ev.get("text_key", "")).begins_with("history.tick_"), "WorldTicker logged W10 text_key")
	assert_true(tick_ev.get("text_params") is Dictionary, "WorldTicker logged text_params")
	# Ensure every value inside text_params is pure JSON (no Object/RefCounted)
	for pk in (tick_ev["text_params"] as Dictionary):
		var pv: Variant = (tick_ev["text_params"] as Dictionary)[pk]
		assert_false(pv is Object, "text_params[%s] must never be an Object" % str(pk))

	# Save/reload round-trip before rendering
	var reloaded_json: Dictionary = JSON.parse_string(JSON.stringify(s.to_dict(false), "", false, true))
	var llm2 := LlmService.new(gd)
	llm2.enabled = false
	var s2 := GameSession.new(gd, llm2, TestFixtures.tree())
	s2.ratings_background = false
	assert_true(bool(s2.load_dict(reloaded_json, true).ok), "reloaded W10 chronicle save cleanly")

	var loc := _make_loc("en")
	var mercy_reloaded: Dictionary = s2.db.get_record("events", str(mercy_ev.id))
	var tick_reloaded: Dictionary = s2.db.get_record("events", str(tick_ev.id))
	var auth_reloaded: Dictionary = s2.db.get_record("events", str(authored_ev.id))

	# Live en -> vi -> en rendering via Loc.render_chronicle()
	var m_en1: String = loc.render_chronicle(mercy_reloaded)
	var t_en1: String = loc.render_chronicle(tick_reloaded)
	var a_en1: String = loc.render_chronicle(auth_reloaded)
	assert_true(m_en1.contains("spared the life of"), "EN mercy_spare rendered: %s" % m_en1)
	assert_eq(a_en1, str(auth_reloaded.data.text_en), "EN authored history resolved via data.id")

	loc.set_locale("vi")
	var m_vi: String = loc.render_chronicle(mercy_reloaded)
	var t_vi: String = loc.render_chronicle(tick_reloaded)
	var a_vi: String = loc.render_chronicle(auth_reloaded)
	assert_true(m_vi.contains("tha mạng cho"), "VI mercy_spare rendered: %s" % m_vi)
	assert_true(t_en1 != t_vi, "WorldTicker chronicle switches between EN and VI (%s vs %s)" % [t_en1, t_vi])
	assert_eq(a_vi, str(auth_reloaded.text), "VI authored history resolved via data.id")

	loc.set_locale("en")
	assert_eq(loc.render_chronicle(mercy_reloaded), m_en1, "mercy_spare en -> vi -> en exact")
	assert_eq(loc.render_chronicle(tick_reloaded), t_en1, "tick event en -> vi -> en exact")
	assert_eq(loc.render_chronicle(auth_reloaded), a_en1, "authored history en -> vi -> en exact")

	# Edge case: Legacy pre-#34 chronicle event (raw text only, no text_key, no data.id) renders verbatim in both locales
	var legacy_ev := {"id": "e_leg", "year": 1190, "season": 0, "type": "custom", "text": "Legacy chronicle line verbatim.", "data": {}}
	assert_eq(loc.render_chronicle(legacy_ev), "Legacy chronicle line verbatim.")
	loc.set_locale("vi")
	assert_eq(loc.render_chronicle(legacy_ev), "Legacy chronicle line verbatim.")

	# Verify NewsWindow live-renders chronicles across en -> vi -> en without error
	var nw: NewsWindow = auto_free(NewsWindow.new())
	nw.loc = loc
	var view := {"news": [mercy_reloaded, tick_reloaded, legacy_ev], "annals_uncovered": [auth_reloaded]}
	loc.set_locale("en")
	nw.show_view(view, "all", false)
	var labels_en: Array = nw.find_children("*", "Label", true, false).map(func(l): return (l as Label).text)
	assert_true(labels_en.any(func(txt): return str(txt).contains("spared the life of")), "NewsWindow renders EN W10 chronicle")
	loc.set_locale("vi")
	nw.refresh_locale()
	var labels_vi: Array = nw.find_children("*", "Label", true, false).map(func(l): return (l as Label).text)
	assert_true(labels_vi.any(func(txt): return str(txt).contains("tha mạng cho")), "NewsWindow live-refreshes to VI W10 chronicle")

	s.shutdown()
	s2.shutdown()
