extends DaoTestSuite
## Deterministic UI tests for Milestone 2 Achievements Story 005 (`m2-ach-005`):
## - AC-1: CodexWindow synthetic 11th Achievements (Thành Tựu) tab (desktop & compact 720p),
##   completion header, eligibility warnings (Self-made, cheated, death_reloaded, Continue,
##   Tribulation OFF), 6 category sections, full-ink earned rows (dark-tile icon / PlaceholderArt,
##   zero literal `★`, life/year/age), faint-ink locked rows ([One Life]/[Tribulation] ribbons,
##   5-tier ngu_can_hoa_than pips), TooltipLayer.set_tip() tooltips, and TextNorm.fold() Ctrl+F search.
## - AC-2: Bottom-centre HUD ToastStack (max 3 newest on top, 4th evicts oldest, 3.0s deterministic
##   tick(dt), reduced-motion instant cut, LIVE_POLITE, zero literal `★`, fight/tribulation deferral
##   FIFO flush), Season Summary "This season" echo preserving all >3 simultaneous unlocks, and
##   ADR-0006 MapScreen payload wiring (zero main-thread Achievements.check() calls, _achievement_store
##   injected into every GameSession.new()).
## - AC-3: Startup quarantine banner (ProfileNoticeAlert) draining CodexStore + AchievementStore
##   notices, LIVE_ASSERTIVE, non-auto-dismissing after >= 5 s, Dismiss button & EscRouter Esc unwind.

const _MapScreenScript := preload("res://src/ui/greybox/map_screen.gd")

var _tmp_dirs: Array[String] = []


func after_test() -> void:
	for d in _tmp_dirs:
		_rm_tree(d)
	_tmp_dirs.clear()
	super()


func _make_tmp_dir(tag: String) -> String:
	var base: String = ProjectSettings.globalize_path("user://test_ui_ach_%s_%d" % [tag, Time.get_ticks_usec()])
	DirAccess.make_dir_recursive_absolute(base)
	_tmp_dirs.append(base)
	return base


static func _rm_tree(abs_dir: String) -> void:
	if not DirAccess.dir_exists_absolute(abs_dir):
		return
	var da := DirAccess.open(abs_dir)
	if da == null:
		return
	for f in da.get_files():
		DirAccess.remove_absolute(abs_dir.path_join(f))
	for sd in da.get_directories():
		_rm_tree(abs_dir.path_join(sd))
	DirAccess.remove_absolute(abs_dir)


static func _write_raw(abs_path: String, text: String) -> void:
	var f := FileAccess.open(abs_path, FileAccess.WRITE)
	if f != null:
		f.store_string(text)
		f.flush()
		f.close()


static func _find(root: Node, node_name: String) -> Node:
	return root.find_child(node_name, true, false)


static func _assert_no_builtin_tooltips_and_no_star_tofu(suite: DaoTestSuite, root: Node, label: String) -> void:
	var stack: Array = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is Control:
			suite.assert_eq((cur as Control).tooltip_text, "", "%s: %s must have empty tooltip_text (ADR-0005)" % [label, cur.name])
		if cur is Label:
			suite.assert_false((cur as Label).text.contains("★"), "%s: Label %s must not contain literal star tofu" % [label, cur.name])
		elif cur is RichTextLabel:
			suite.assert_false((cur as RichTextLabel).text.contains("★"), "%s: RichTextLabel %s must not contain literal star tofu" % [label, cur.name])
		for ch in cur.get_children():
			stack.append(ch)


func _build_real_codex_with_achievements(
	earned_map: Dictionary = {},
	tiers: Array = [1, 3],
	elig_override: Dictionary = {}
) -> Dictionary:
	var gd: GameData = game_data()
	var store := AchievementStore.new("")
	for aid in earned_map.keys():
		store.earn(str(aid), Dictionary(earned_map[aid]))
	store.meta["hoa_than_root_tiers"] = tiers.duplicate()
	var book := Achievements.new(gd, store)
	var av: Dictionary = GameQuery.achievements_view(null, book)
	if not elig_override.is_empty():
		av["eligibility"] = elig_override.duplicate(true)
	var books: Array = [
		{"id": "recipes", "name": "Đan & Khí Phương (Recipes)", "effect": "Known recipes appear in the craft list.", "seen": 1, "known": 2, "total": 3},
		{"id": "lives", "name": "Ký Lục Kiếp Trước (Lives)", "effect": "Past lives.", "seen": 0, "known": 1, "total": 1},
		{
			"id": "achievements",
			"name_key": "ui.codex.book.achievements",
			"name": "Achievements (Thành Tựu)",
			"effect": "",
			"counts_for_karma": false,
			"has_known_tier": false,
			"earned": int(av.get("earned_count", 0)),
			"total": int(av.get("total", 0)),
		},
	]
	return {
		"books": books,
		"by_book": {
			"recipes": {"id": "recipes", "name": "Đan & Khí Phương (Recipes)", "effect": "Known recipes.", "seen": 1, "known": 2, "total": 3, "entries": []},
			"lives": {"id": "lives", "name": "Ký Lục Kiếp Trước (Lives)", "effect": "Past lives.", "seen": 0, "known": 1, "total": 1, "entries": []},
		},
		"achievements": av,
		"total_entries": 3,
		"lives_count": 1,
		"notice": "",
	}


# --- AC-1: CodexWindow Synthetic 11th Achievements Tab -------------------------------------------

func test_ac1_codex_window_11th_achievements_tab_desktop_and_compact() -> void:
	var view: Dictionary = _build_real_codex_with_achievements(
		{
			"truc_co": {"life": "Lâm Phong", "year": 1218, "age": 34},
			"ket_dan": {"life": "Trần Hạo", "year": 1345, "age": 92},
			"dan_su": {"life": "Lâm Phong", "year": 1264, "age": 80},
			"khai_mo_dao_an": {"life": "Trần Hạo", "year": 1360, "age": 107},
		},
		[1, 3],
		{
			"can_earn_normal": true,
			"can_earn_one_life": false,
			"can_earn_tribulation": false,
			"birth_mode": "thien_dinh",
			"cheated": false,
			"playthrough_mode": "one_life",
			"death_reloaded": true,
			"tribulation_enabled": false,
			"reason_entries": [
				{"reason_key": "ui.achievements.eligibility.death_reloaded", "params": {}},
				{"reason_key": "ui.achievements.eligibility.tribulation_off", "params": {}},
			],
			"reasons": [
				"One Life save was reloaded after a prior death (death_reloaded): [One Life] prestige achievements are blocked.",
				"Heavenly Tribulation is OFF: [Tribulation] and One Life Deity Transformation achievements are blocked.",
			],
		}
	)

	# Desktop two-pane mode
	var w: CodexWindow = auto_free(CodexWindow.new())
	w.compact = false
	add_child(w)
	w.show_view(view, "achievements", false)
	assert_eq(w.selected_book(), "achievements", "opens directly on synthetic 11th achievements tab")

	var ach_view: Dictionary = Dictionary(view.get("achievements", {}))
	var total_ach: int = int(ach_view.get("total", 0))
	assert_true(total_ach >= 48, "achievements catalog loaded (%d)" % total_ach)
	var pct_f: float = float(ach_view.get("pct", 0.0 if total_ach == 0 else (400.0 / float(total_ach))))
	var pct_str: String = ("%.0f" % pct_f) if absf(pct_f - roundf(pct_f)) < 0.05 else ("%.1f" % pct_f)
	var expected_ratio: String = "4/%d" % total_ach
	var expected_earned: String = "4 / %d earned" % total_ach
	var expected_pct: String = "%s%%" % pct_str

	var book_list: Node = _find(w, "BookList")
	assert_true(book_list != null, "desktop BookList nav rail rendered")
	var ach_btn: Button = _find(w, "Book_achievements") as Button
	assert_true(ach_btn != null and ach_btn.text.contains(expected_ratio), "11th rail button shows earned/total (%s)" % expected_ratio)

	# Profile completion header
	var comp: Label = _find(w, "AchievementsCompletion") as Label
	assert_true(comp != null and comp.text.contains(expected_earned) and comp.text.contains(expected_pct),
		"completion header shows '%s · %s'" % [expected_earned, expected_pct])

	# Eligibility warnings (death_reloaded + tribulation OFF)
	var elig_banner: PanelContainer = _find(w, "AchievementsEligibilityBanner") as PanelContainer
	assert_true(elig_banner != null, "active-life eligibility banner rendered")
	assert_true(elig_banner.has_meta(TooltipLayer.META), "eligibility banner registers TooltipLayer tip")
	var r0: Label = _find(elig_banner, "EligibilityReason_0") as Label
	var r1: Label = _find(elig_banner, "EligibilityReason_1") as Label
	assert_true(r0 != null and (r0.text.contains("death_reloaded") or r0.text.contains("reloaded after a prior death")), "death_reloaded warning displayed: %s" % (r0.text if r0 != null else "null"))
	assert_true(r1 != null and r1.text.contains("Tribulation"), "tribulation OFF warning displayed")

	# All 6 category sections present
	for cid in ["realms_roots", "crafts_abode", "combat_rankings", "world_ties", "dao_do_builds", "one_life_prestige"]:
		assert_true(_find(w, "AchCategory_" + cid) != null, "category section %s rendered" % cid)

	# Earned badge row: full ink, dark-tile icon (texture or PlaceholderArt), life/year/age metadata
	var earned_card: PanelContainer = _find(w, "Achievement_truc_co") as PanelContainer
	assert_true(earned_card != null, "earned truc_co card rendered")
	assert_near(earned_card.modulate.a, 1.0, 0.01, "earned badge renders in full ink (alpha 1.0)")
	var icon_frame: PanelContainer = _find(earned_card, "EarnedBadgeIcon") as PanelContainer
	assert_true(icon_frame != null, "earned badge renders dark-tile icon frame")
	var meta_lbl: Label = _find(earned_card, "AchievementEarnedMeta") as Label
	assert_true(meta_lbl != null and meta_lbl.text.contains("Lâm Phong") and meta_lbl.text.contains("1218") and meta_lbl.text.contains("34"),
		"earned badge shows cultivator name, year, and age")
	assert_true(earned_card.has_meta(TooltipLayer.META), "earned card tooltip registered via TooltipLayer")

	# Locked badge rows: faint ink, [One Life] / [Tribulation] ribbons, 2/5 tier pips on ngu_can_hoa_than
	var ol_ht: PanelContainer = _find(w, "Achievement_one_life_hoa_than") as PanelContainer
	assert_true(ol_ht != null, "locked one_life_hoa_than card rendered")
	assert_near(ol_ht.self_modulate.a, 0.65, 0.01, "locked badge panel renders in faint ink (alpha 0.65)")
	assert_near(ol_ht.modulate.a, 1.0, 0.01, "locked badge children stay opaque (modulate alpha 1.0)")
	assert_true(_find(ol_ht, "LockedMarker") != null, "locked badge displays middle-dot marker")
	assert_true(_find(ol_ht, "RibbonOneLife") != null, "one_life_hoa_than displays [One Life] ribbon")
	assert_true(_find(ol_ht, "RibbonTribulation") != null, "one_life_hoa_than displays [Tribulation] ribbon")

	var mastery_card: PanelContainer = _find(w, "Achievement_ngu_can_hoa_than") as PanelContainer
	assert_true(mastery_card != null, "ngu_can_hoa_than rendered")
	var pips: Node = _find(mastery_card, "RootTierPips_ngu_can_hoa_than")
	assert_true(pips != null, "ngu_can_hoa_than renders 5 visual tier pips")
	assert_true(bool((_find(pips, "TierPip_1") as Control).get_meta(&"completed", false)), "tier 1 pip completed")
	assert_false(bool((_find(pips, "TierPip_2") as Control).get_meta(&"completed", true)), "tier 2 pip remaining")
	assert_true(bool((_find(pips, "TierPip_3") as Control).get_meta(&"completed", false)), "tier 3 pip completed")
	assert_false(bool((_find(pips, "TierPip_4") as Control).get_meta(&"completed", true)), "tier 4 pip remaining")
	assert_false(bool((_find(pips, "TierPip_5") as Control).get_meta(&"completed", true)), "tier 5 pip remaining")
	var prog_lbl: Label = _find(pips, "TierProgressLabel") as Label
	assert_true(prog_lbl != null and prog_lbl.text.contains("2 / 5"), "tier progress label shows 2 / 5")

	# TextNorm.fold() search filtering across diacritics
	w._search.text = "truc co"
	w._on_search("truc co")
	assert_true(w._count.visible and w._count.text.contains("matches"), "search live match count visible")
	assert_eq(w._count.accessibility_live, AccessibilityServer.LIVE_POLITE, "search match count uses LIVE_POLITE")
	assert_near(earned_card.modulate.a, 1.0, 0.01, "matching 'truc co' badge stays full ink")
	var non_match: PanelContainer = _find(w, "Achievement_dan_su") as PanelContainer
	assert_true(non_match.modulate.a < 0.5, "non-matching earned badge dims during search")

	_assert_no_builtin_tooltips_and_no_star_tofu(self, w, "CodexWindow(desktop achievements)")

	# Compact 1280x720 mode
	var wc: CodexWindow = auto_free(CodexWindow.new())
	wc.compact = true
	add_child(wc)
	wc.show_view(view, "achievements", false)
	assert_true(_find(wc, "CompactBookTabs") != null, "compact layout uses CompactBookTabs")
	var c_ach_btn: Button = _find(wc, "Book_achievements") as Button
	assert_true(c_ach_btn != null and c_ach_btn.text.contains(expected_ratio), "compact tab shows earned/total (%s)" % expected_ratio)
	_assert_no_builtin_tooltips_and_no_star_tofu(self, wc, "CodexWindow(compact achievements)")


func test_ac1_eligibility_banner_renders_self_made_and_cheated_warnings() -> void:
	var view: Dictionary = _build_real_codex_with_achievements(
		{},
		[],
		{
			"can_earn_normal": false,
			"can_earn_one_life": false,
			"can_earn_tribulation": false,
			"birth_mode": "tu_dinh",
			"cheated": true,
			"playthrough_mode": "continue",
			"death_reloaded": false,
			"tribulation_enabled": true,
			"reason_entries": [
				{"reason_key": "ui.achievements.eligibility.self_made", "params": {}},
				{"reason_key": "ui.achievements.eligibility.cheated", "params": {}},
				{"reason_key": "ui.achievements.eligibility.continue_mode", "params": {}},
			],
			"reasons": [],
		}
	)
	var w: CodexWindow = auto_free(CodexWindow.new())
	add_child(w)
	w.show_view(view, "achievements", false)
	assert_true(_find(w, "PillCheated") != null, "cheated warning pill shown")
	var elig_banner: Node = _find(w, "AchievementsEligibilityBanner")
	assert_true((_find(elig_banner, "EligibilityReason_0") as Label).text.contains("Self-made"), "Self-made reason rendered")
	assert_true((_find(elig_banner, "EligibilityReason_1") as Label).text.contains("Debug"), "Cheated reason rendered")
	assert_true((_find(elig_banner, "EligibilityReason_2") as Label).text.contains("Continue"), "Continue mode reason rendered")
	_assert_no_builtin_tooltips_and_no_star_tofu(self, w, "CodexWindow(self_made+cheated)")


# --- AC-2: Bottom-centre HUD ToastStack, Deferral, Season Summary Echo & ADR-0006 Wiring ----------

func test_ac2_toast_stack_cap_ordering_timers_reduced_motion_and_deferral() -> void:
	var stack: ToastStack = auto_free(ToastStack.new())
	add_child(stack)
	assert_eq(stack.mouse_filter, Control.MOUSE_FILTER_IGNORE, "ToastStack passes map clicks through")

	# 1. Single unlock toast
	stack.push_achievement({"id": "truc_co", "name": "Trúc Cơ Thành Công", "desc": "Reach Trúc Cơ."})
	assert_eq(stack.visible_count(), 1, "1 toast visible")
	assert_true(stack.visible, "stack visible when non-empty")
	var first_msg: Label = _find(stack, "ToastMessage") as Label
	assert_true(first_msg != null and first_msg.accessibility_live == AccessibilityServer.LIVE_POLITE,
		"toast announces with AccessibilityServer.LIVE_POLITE")
	assert_true(_find(stack, "ToastBadgeIcon") != null, "achievement toast shows dark-tile icon")
	_assert_no_builtin_tooltips_and_no_star_tofu(self, stack, "ToastStack(1)")

	# 2. 4 simultaneous unlocks -> capped at 3, newest on top, oldest evicted
	stack.clear_all()
	for i in range(1, 5):
		stack.push_achievement({"id": "ach_%d" % i, "name": "Badge %d" % i, "desc": "Desc %d" % i})
	assert_eq(stack.visible_count(), 3, "MAX_TOASTS = 3 cap enforced")
	var recs: Array[Dictionary] = stack.visible_records()
	assert_eq(str(recs[0].params.id), "ach_4", "newest toast (#4) sits on top (index 0)")
	assert_eq(str(recs[1].params.id), "ach_3", "second toast (#3) at index 1")
	assert_eq(str(recs[2].params.id), "ach_2", "oldest surviving toast (#2) at index 2 (#1 evicted)")

	# 3. Deterministic timer tick(dt) auto-dismissal after 3.0 s
	stack.tick(0.25)
	assert_eq(stack.visible_count(), 3, "still visible at 0.25 s")
	assert_near((stack.get_child(0) as Control).modulate.a, 1.0, 0.01, "full opacity after fade-in")
	stack.tick(2.60)   # elapsed = 2.85 s (inside fade-out window)
	assert_eq(stack.visible_count(), 3, "still visible at 2.85 s")
	assert_true((stack.get_child(0) as Control).modulate.a < 1.0, "fades out in normal motion mode")
	stack.tick(0.20)   # elapsed = 3.05 s -> expired
	assert_eq(stack.visible_count(), 0, "all toasts auto-dismissed after 3.0 s")
	assert_false(stack.visible, "stack hidden when empty")

	# 4. Reduced motion: instant appear and instant cut (no alpha ramp)
	stack.reduced_motion_override = true
	stack.push_achievement({"id": "rm_1", "name": "Instant Cut", "desc": "Reduced motion test."})
	assert_near((stack.get_child(0) as Control).modulate.a, 1.0, 0.001, "reduced motion opens at alpha 1.0 immediately")
	stack.tick(2.95)
	assert_near((stack.get_child(0) as Control).modulate.a, 1.0, 0.001, "reduced motion stays alpha 1.0 until expiry")
	stack.tick(0.10)
	assert_eq(stack.visible_count(), 0, "reduced motion cuts cleanly at >= 3.0 s")
	stack.reduced_motion_override = false

	# 5. Fight / Tribulation deferral (hud.md:747): holds structured {key, params, badge} records FIFO
	stack.set_deferred_mode(true)
	assert_true(stack.is_deferred_mode(), "deferred mode active")
	stack.push_achievement({"id": "def_1", "name": "Deferred One", "desc": "During fight."})
	stack.push_achievement({"id": "def_2", "name": "Deferred Two", "desc": "During tribulation."})
	assert_eq(stack.visible_count(), 0, "zero toasts shown while deferred mode active")
	assert_eq(stack.deferred_count(), 2, "both structured records held in FIFO queue")
	var qrecs: Array[Dictionary] = stack.deferred_records()
	assert_eq(str(qrecs[0].key), "toast.achievement.unlocked", "deferred record preserves semantic key")
	assert_eq(str(qrecs[0].params.id), "def_1", "FIFO order preserved in queue")
	stack.set_deferred_mode(false)
	assert_eq(stack.deferred_count(), 0, "deferred queue flushed on close")
	assert_eq(stack.visible_count(), 2, "flushed toasts now visible")
	var flushed: Array[Dictionary] = stack.visible_records()
	assert_eq(str(flushed[0].params.id), "def_2", "last flushed toast sits newest on top")
	assert_eq(str(flushed[1].params.id), "def_1", "earlier flushed toast sits below it")


func test_ac2_map_screen_season_summary_echo_and_zero_main_thread_check() -> void:
	var ms: Control = auto_free(_MapScreenScript.new())
	var payload := {
		"newly_earned_achievements": [
			{"id": "a1", "name": "Trúc Cơ Thành Công", "desc": "Reach Trúc Cơ."},
			{"id": "a2", "name": "Thiếu Niên Trúc Cơ", "desc": "Reach Trúc Cơ by age 45."},
			{"id": "a3", "name": "Tán Tu Thành Đan", "desc": "Reach Kết Đan sectless."},
			{"id": "a4", "name": "Ngũ Hành Viên Mãn", "desc": "Reach Kết Đan with 5 elements."},
		],
	}
	var added: Array[Dictionary] = ms.consume_newly_earned_achievements(payload)
	assert_eq(added.size(), 4, "all 4 newly earned achievements consumed")
	assert_eq(ms._toast_stack.visible_count(), 3, "HUD ToastStack caps visible cards at 3")

	var summary_lines: Array = ms._append_season_achievement_echo(["Cultivated peacefully."])
	var joined: String = "\n".join(summary_lines.map(func(x): return str(x)))
	assert_true(joined.contains("This season"), "Season Summary includes 'This season' header")
	for expected_name in ["Trúc Cơ Thành Công", "Thiếu Niên Trúc Cơ", "Tán Tu Thành Đan", "Ngũ Hành Viên Mãn"]:
		assert_true(joined.contains(expected_name), "Season Summary echoes '%s' even when >3 popped" % expected_name)
	# Subsequent season summary starts clean
	var next_lines: Array = ms._append_season_achievement_echo(["Next season."])
	assert_eq(next_lines.size(), 1, "echo buffer drained after rendering into Season Summary")

	# Static ADR-0006 boundary verification on map_screen.gd (code lines only, ignoring comments)
	var src: String = FileAccess.get_file_as_string("res://src/ui/greybox/map_screen.gd")
	var code_lines: PackedStringArray = PackedStringArray()
	for raw_ln in src.split("\n"):
		if not raw_ln.strip_edges().begins_with("#"):
			code_lines.append(raw_ln.split("#")[0])
	var code_only: String = "\n".join(code_lines)
	assert_false(code_only.contains("func _check_achievements"), "main-thread MapScreen._check_achievements() retired")
	assert_false(code_only.contains("_achievements.check("), "zero direct _achievements.check() calls on MapScreen")
	assert_false(code_only.contains("Achievements.check("), "zero direct Achievements.check() calls on MapScreen")
	var re := RegEx.new()
	re.compile("GameSession\\.new\\([^\\)]*\\)")
	var matches: Array[RegExMatch] = re.search_all(code_only)
	assert_true(matches.size() >= 3, "found all MapScreen GameSession.new() sites (%d)" % matches.size())
	for m in matches:
		assert_true(m.get_string(0).contains("_achievement_store"),
			"every GameSession.new() in MapScreen injects _achievement_store: %s" % m.get_string(0))


# --- AC-3: Startup Quarantine Banner (AC-SL-25b) & EscRouter Unwind ------------------------------

func test_ac3_quarantine_banner_persistent_assertive_and_esc_unwind() -> void:
	var dir: String = _make_tmp_dir("quarantine_ach")
	var ach_path: String = dir.path_join("achievements.json")
	var codex_path: String = dir.path_join("codex.json")
	_write_raw(ach_path, "{corrupt json")
	_write_raw(codex_path, "[not a dict]")

	var ms: Control = auto_free(_MapScreenScript.new())
	ms._codex_store = CodexStore.new(codex_path)
	ms._achievement_store = AchievementStore.new(ach_path)
	var drained: Array[String] = ms._drain_profile_notices()
	assert_eq(drained.size(), 2, "both Codex and Achievements quarantine notices drained once at startup")
	assert_eq(ms._codex_store.take_notice(), "", "Codex notice cleared after single drain")
	assert_eq(ms._achievement_store.take_notice(), "", "Achievement notice cleared after single drain")

	var panel: PanelContainer = _find(ms, "ProfileNoticeAlert") as PanelContainer
	assert_true(panel != null and panel.visible, "ProfileNoticeAlert displayed")
	var body_lbl: Label = _find(panel, "ProfileNoticeBody") as Label
	assert_true(body_lbl != null and body_lbl.accessibility_live == AccessibilityServer.LIVE_ASSERTIVE,
		"ProfileNoticeBody announces with AccessibilityServer.LIVE_ASSERTIVE")
	assert_true(body_lbl.text.contains("Achievements") and body_lbl.text.contains(".corrupt."),
		"banner includes Achievements quarantine notice and backup path")
	_assert_no_builtin_tooltips_and_no_star_tofu(self, panel, "ProfileNoticeAlert")

	# Non-auto-dismissing: remains visible after >= 5 seconds of simulated frame ticks
	for _i in 60:
		ms._toast_stack.tick(0.1)
	await get_tree().process_frame
	assert_true(ms._profile_notice_panel != null and is_instance_valid(ms._profile_notice_panel) and ms._profile_notice_panel.visible,
		"AC-SL-25b: ProfileNoticeAlert does NOT auto-dismiss after >= 5 s")

	# Esc routes through EscRouter.pick() and dismisses ProfileNoticeAlert
	ms._on_escape(null)
	await get_tree().process_frame
	assert_true(ms._profile_notice_panel == null, "Esc dismisses ProfileNoticeAlert cleanly via EscRouter")

	# Explicit Dismiss button also closes it cleanly
	var manual_notices: Array[String] = ["Achievements file was unreadable; backup saved."]
	ms._show_profile_notice_alert(manual_notices)
	assert_true(ms._profile_notice_panel != null and ms._profile_notice_panel.visible, "re-shown alert visible")
	(_find(ms, "DismissProfileNotice") as Button).pressed.emit()
	await get_tree().process_frame
	assert_true(ms._profile_notice_panel == null, "Dismiss button closes ProfileNoticeAlert cleanly")
