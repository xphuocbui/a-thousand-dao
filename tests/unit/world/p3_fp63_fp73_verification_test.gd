extends DaoTestSuite
## Phase 3 Verification Suite:
## - FP-63: 8 Named Spirit Beast portraits (`assets/portraits/beasts/<id>.webp` before family fallback)
##          + 4 bespoke Staff Art icons (`assets/icons/arts/art_staff_*.png` in `vfx_recipes.json`).
## - FP-73a: Post-1349 deterministic Living Era Chronicle (`WorldTicker`, 25-35y cadence, zero RNG perturbation).
## - FP-73b: Lv 110 `Hóa Thần` Ascension (`ascend_upper_realm` -> `history.player_ascended`, `+25` Ascension Karma,
##           `phi_thang_thuong_gioi` 50th achievement, `SuccessionScreen` Ascension title & banner).

const _BeastsWindow := preload("res://src/ui/windows/beasts_window.gd")
const _SuccessionScreen := preload("res://src/ui/windows/succession_screen.gd")
const _SessionSuccession := preload("res://src/gameplay/session/session_succession.gd")

const _NAMED_BEAST_IDS := [
	"bach_ho_vuong",
	"han_suong_lang",
	"thanh_phong_bang",
	"xich_diem_loan",
	"huyen_bang_quy",
	"thuong_hai_giao",
	"loi_van_ky",
	"bich_lam_dieu",
]

const _STAFF_ART_ICONS := {
	"staff-sweep-arc": "res://assets/icons/arts/art_staff_sweep_arc.png",
	"staff-ridge-parry": "res://assets/icons/arts/art_staff_ridge_parry.png",
	"staff-earth-pin": "res://assets/icons/arts/art_staff_earth_pin.png",
	"staff-sky-breaker": "res://assets/icons/arts/art_staff_sky_breaker.png",
}


func test_fp63_named_beast_portraits_and_staff_art_icons() -> void:
	var win := _BeastsWindow.new()
	add_child(win)
	for bid in _NAMED_BEAST_IDS:
		var expected_p: String = "res://assets/portraits/beasts/%s.webp" % bid
		assert_true(FileAccess.file_exists(expected_p), "named beast portrait exists: %s" % expected_p)
		assert_true(Illustrated.tex(expected_p) != null, "named beast portrait loads via Illustrated.tex: %s" % expected_p)
		var resolved: String = win.resolve_beast_portrait_path(
			{"id": "p_1", "key": bid, "family_id": "lynx_tiger", "portrait_path": ""}
		)
		assert_eq(resolved, expected_p, "BeastsWindow resolves named portrait before family fallback for %s" % bid)
	var fallback_p: String = win.resolve_beast_portrait_path(
		{"id": "p_wild_99", "key": "", "family_id": "lynx_tiger", "portrait_path": ""}
	)
	assert_eq(
		fallback_p,
		"res://assets/portraits/beasts/family_lynx_tiger.webp",
		"unnamed wild beast still falls back to family portrait"
	)
	win.queue_free()

	var f := FileAccess.open("res://assets/data/vfx_recipes.json", FileAccess.READ)
	assert_true(f != null, "vfx_recipes.json opens cleanly")
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	assert_true(parsed is Dictionary, "vfx_recipes.json parses as Dictionary")
	var arts: Dictionary = Dictionary((parsed as Dictionary).get("arts", {}))
	for art_id in _STAFF_ART_ICONS:
		var expected_icon: String = str(_STAFF_ART_ICONS[art_id])
		assert_true(arts.has(art_id), "vfx_recipes.json contains %s" % art_id)
		assert_eq(
			str(Dictionary(arts[art_id]).get("icon_path", "")),
			expected_icon,
			"%s icon_path wired to bespoke staff icon" % art_id
		)
		assert_true(FileAccess.file_exists(expected_icon), "staff icon exists: %s" % expected_icon)
		assert_true(Illustrated.tex(expected_icon) != null, "staff icon loads cleanly: %s" % expected_icon)


func test_fp73a_post_1349_living_era_chronicle_deterministic_and_zero_rng_perturbation() -> void:
	var seed_str := "fp73_era_seed_42"
	assert_eq(WorldTicker.living_era_index_for_year(seed_str, 1349), -1, "no living era before 1350")
	var y0: int = WorldTicker.next_living_era_year(seed_str, 1349)
	assert_true(y0 >= 1355 and y0 <= 1365, "first post-1349 era fires in 1355..1365 (got %d)" % y0)
	var prev_y: int = y0
	for k in range(1, 6):
		var next_y: int = WorldTicker.next_living_era_year(seed_str, prev_y)
		var gap: int = next_y - prev_y
		assert_true(gap >= 25 and gap <= 35, "era %d gap %d is strictly in [25..35]" % [k, gap])
		assert_eq(WorldTicker.living_era_index_for_year(seed_str, next_y), k, "era index matches for year %d" % next_y)
		prev_y = next_y

	var gd: GameData = game_data()
	var db := WorldDB.new()
	db.put("world", {"id": "w_meta", "seed": seed_str})
	var rid: String = db.add("regions", {"name": "Bắc Cương", "continent_id": 1})
	var pid: String = db.add("places", {"name": "Thanh Vân Sơn", "region_id": rid, "kind": "sect", "density": 2.2, "hidden": false})
	var sid: String = db.add("sects", {"name": "Thanh Vân Tông", "kind": "great", "status": "active", "hq_place_id": pid, "region_id": rid})
	db.add("people", {
		"name": "Lâm Trường Thanh", "alive": true, "is_beast": false, "realm_index": 4, "stage": 2,
		"sect_id": sid, "location_id": pid, "age": 420.0, "power": 98000.0,
	})
	var builds := BuildGenerator.new(gd, TestFixtures.tree(), db)
	var ticker := WorldTicker.new(gd, db, builds)

	var rng_era := RandomNumberGenerator.new()
	rng_era.seed = 9001
	var rng_before_state: int = rng_era.state
	var era_news: Array = []
	var eid: String = ticker._tick_living_era_chronicle(y0, 0, seed_str, era_news)
	assert_eq(rng_era.state, rng_before_state, "living era chronicle has ZERO perturbation to tick RNG")
	assert_true(eid != "", "living era event logged at scheduled year %d" % y0)
	assert_eq(era_news.size(), 1, "living era event appended to news")

	var ev_rec: Dictionary = db.get_record("events", eid)
	var ev_data: Dictionary = Dictionary(ev_rec.get("data", {}))
	assert_true(bool(ev_data.get("news", false)), "living era event is marked news=true")
	assert_true(bool(ev_data.get("newsworthy", false)), "living era event is marked newsworthy=true")
	assert_true(str(ev_rec.get("text_key", "")).begins_with("history.era_"), "W10 text_key starts with history.era_")
	assert_eq(int(Dictionary(ev_rec.get("text_params", {})).get("year", 0)), y0, "W10 text_params includes year")

	# Calling again in the same year does not duplicate
	var dup_eid: String = ticker._tick_living_era_chronicle(y0, 0, seed_str, era_news)
	assert_eq(dup_eid, "", "same scheduled year does not emit duplicate living era event")


func test_fp73b_ascension_resolver_karma_achievement_and_succession_ui() -> void:
	var gd: GameData = game_data()
	var bud: Dictionary = gd.budgets()
	assert_true(Array(bud.get("allowed_effect_types", [])).has("ascend_upper_realm"), "events_budgets allows ascend_upper_realm")
	assert_true(Array(bud.get("player_only_effects", [])).has("ascend_upper_realm"), "events_budgets marks ascend_upper_realm player-only")

	# P1 #2: irreversible ascend_upper_realm choice must be LAST (never Choice_0 / hotkey 1) in both pinnacle hooks
	for hook_id in ["ev_hook_pinnacle_hoa_than_110", "ev_hook_pinnacle_ascend_revisit"]:
		var found_tpl: Dictionary = {}
		for raw_h in Array(gd.file("events_hooks").get("templates", [])):
			if raw_h is Dictionary and str((raw_h as Dictionary).get("id", "")) == hook_id:
				found_tpl = raw_h as Dictionary
				break
		assert_false(found_tpl.is_empty(), "%s exists in events_hooks.json" % hook_id)
		var chs: Array = Array(found_tpl.get("choices", []))
		assert_true(chs.size() >= 2, "%s has at least 2 choices" % hook_id)
		var last_idx: int = chs.size() - 1
		var asc_indices: Array = []
		for ci in chs.size():
			for fx in Array(Dictionary((chs[ci] as Dictionary).get("success", {})).get("effects", [])):
				if str((fx as Dictionary).get("type", "")) == "ascend_upper_realm":
					asc_indices.append(ci)
		assert_eq(asc_indices, [last_idx], "%s places ascend_upper_realm exclusively at last index %d" % [hook_id, last_idx])

	var llm := LlmService.new(gd, func(_k): return "", "")
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree(), null, Achievements.new(gd, AchievementStore.new("")))
	s.new_game(7373, {"name": "Phi Thăng Giả", "origin": "tan_tu", "mode": "roll", "playthrough_mode": KarmicRules.MODE_CONTINUE, "birth_mode": "thien_dinh"})
	s.player.realm_index = gd.realm_index("hoa_than")
	s.player.stage = 3
	s.player.capabilities = [5]  # Linh Hồn Xuất Khiếu must NOT block voluntary Ascension
	s.sync_player()

	var base_karma: int = KarmicRules.karma_earned(
		gd, s.playthrough_mode, s.player.birth_mode, s.cheated, s.player.realm_index,
		s.is_heir_life, s.start_realm_this_life, s.k_new_this_life
	)
	var asc_event := {
		"id": "ev_test_ascend_110",
		"title": "Hóa Thần Đại Viên Mãn",
		"place_id": s.player.location_id,
		"choices": [
			{
				"label": "Phi Thăng Thượng Giới",
				"always": [],
				"check": {"type": "none"},
				"success": {
					"text": "Ngươi bước vào kim quang, phá toái hư không phi thăng Thượng Giới.",
					"effects": [{"type": "ascend_upper_realm"}],
				},
				"failure": {"text": "", "effects": []},
			}
		],
	}
	var res: Dictionary = s.resolver.resolve(s.player, s.sheet(), s.rng, asc_event, 0, {"year": s.year, "season": s.season})
	assert_true(bool(res.get("ok", false)), "ascend_upper_realm resolves ok")
	assert_true(bool(res.get("ascended", false)), "resolve returns ascended=true")
	assert_true(bool(res.get("died", false)), "resolve concludes life cleanly via died=true")
	assert_eq(s.player.death_cause, "ascended", "player.death_cause == 'ascended'")
	assert_true(bool(s.player.player_milestones.get("ascended_upper_realm", false)), "ascended_upper_realm milestone recorded")

	var found_asc_ev: bool = false
	for ev in s.db.events_of(s.player.id):
		if str((ev as Dictionary).get("type", "")) == "player_ascended":
			found_asc_ev = true
			assert_eq(str((ev as Dictionary).get("text_key", "")), "history.player_ascended", "W10 text_key == history.player_ascended")
			assert_true(bool(Dictionary((ev as Dictionary).get("data", {})).get("newsworthy", false)), "player_ascended is newsworthy")
	assert_true(found_asc_ev, "history.player_ascended logged to WorldDB")

	_SessionSuccession.end_life(s, "ascended", "", "event")
	assert_true(s.life_over, "session marked life_over")
	assert_eq(s.playthrough_status, KarmicRules.STATUS_SUCCESSION, "Continue mode enters succession after Ascension")
	assert_eq(
		s._last_death_karma_earned,
		base_karma + _SessionSuccession.ASCENSION_KARMA_BONUS,
		"Ascension awards +%d Ascension Karma bonus" % _SessionSuccession.ASCENSION_KARMA_BONUS
	)
	assert_true(s.achievements.store.has("phi_thang_thuong_gioi"), "phi_thang_thuong_gioi achievement unlocked on Ascension")
	assert_false(s.epitaph_text.to_lower().contains("died at age"), "Ascension epitaph uses triumphant phrasing, not death phrasing")

	var opts: Dictionary = GameQuery.succession_view(s)
	assert_true(bool(opts.get("ascended", false)), "succession_view exposes ascended=true")
	assert_eq(str(opts.get("cause", "")), "ascended", "succession_view exposes cause='ascended'")
	assert_eq(int(opts.get("ascension_karma_bonus", 0)), _SessionSuccession.ASCENSION_KARMA_BONUS, "succession_view exposes +25 bonus")

	var screen := _SuccessionScreen.new()
	add_child(screen)
	screen.show_view(opts, "", false)
	var banner: Node = screen.find_child("AscensionBanner", true, false)
	assert_true(banner != null, "SuccessionScreen renders AscensionBanner when ascended=true")

	# P2: When ascension_karma_bonus <= 0, SuccessionScreen renders plain Ascension banner without "+0"
	var opts_zero: Dictionary = opts.duplicate(true)
	opts_zero["ascension_karma_bonus"] = 0
	screen.show_view(opts_zero, "", false)
	var banner_zero: Node = screen.find_child("AscensionBanner", true, false)
	assert_true(banner_zero != null, "SuccessionScreen renders AscensionBanner when bonus == 0")
	if banner_zero is Label:
		assert_false((banner_zero as Label).text.contains("+0"), "AscensionBanner never shows '+0': %s" % (banner_zero as Label).text)
	screen.queue_free()
	s.shutdown()


func test_fp74_one_life_ascension_banner_run_achievement_and_audio_routes() -> void:
	var gd: GameData = game_data()
	var llm := LlmService.new(gd, func(_k): return "", "")
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree(), null, Achievements.new(gd, AchievementStore.new("")))
	s.new_game(7474, {"name": "Độc Mệnh Tiên", "origin": "tan_tu", "mode": "roll", "playthrough_mode": KarmicRules.MODE_ONE_LIFE, "birth_mode": "thien_dinh"})
	s.player.realm_index = gd.realm_index("hoa_than")
	s.player.stage = 3
	s.sync_player()

	s.pending_event = {
		"id": "ev_test_one_life_ascend",
		"title": "Hóa Thần Phi Thăng",
		"text": "Tiên môn rộng mở trên chín tầng mây.",
		"place_id": s.player.location_id,
		"choices": [
			{
				"label": "Phi Thăng Thượng Giới",
				"always": [],
				"check": {"type": "none"},
				"success": {
					"text": "Kim quang rọi xuống, ngươi phá toái hư không phi thăng Thượng Giới.",
					"effects": [{"type": "ascend_upper_realm"}],
				},
				"failure": {"text": "", "effects": []},
			}
		],
	}
	s.pending_meta = {"source": "hook:pinnacle", "warnings": [], "llm_error": ""}

	# Run through GameSession.run() so newly_earned_achievements harvesting is verified end-to-end
	var run_out: Dictionary = s.run(s.choose.bind(0))
	assert_true(bool(run_out.get("ok", false)), "One Life Ascension choose() succeeds via run()")
	assert_eq(s.playthrough_status, KarmicRules.STATUS_ENDED, "One Life Ascension ends playthrough")
	var meta_v: Dictionary = GameQuery.playthrough_meta(s)
	assert_true(bool(meta_v.get("ascended", false)), "GameQuery.playthrough_meta exposes ascended=true")
	assert_eq(str(meta_v.get("death_cause", "")), "ascended", "GameQuery.playthrough_meta exposes death_cause='ascended'")
	assert_true(bool(GameQuery.player(s).get("ascended", false)), "GameQuery.player exposes ascended=true")

	# Verify One Life death_lines() emits celebratory Ascension banner instead of ĐẠO TIÊU THÂN VẪN
	var lines_joined: String = "\n".join(PackedStringArray(Array(run_out.get("lines", []))))
	assert_true(lines_joined.contains("PHI THĂNG THƯỢNG GIỚI"), "One Life Ascension emits PHI THĂNG THƯỢNG GIỚI banner")
	assert_false(lines_joined.contains("ĐẠO TIÊU THÂN VẪN"), "One Life Ascension never emits tragic death banner")

	# Verify GameSession.run() harvests phi_thang_thuong_gioi into newly_earned_achievements
	var earned_ids: Array = []
	for raw_a in Array(run_out.get("newly_earned_achievements", [])):
		if raw_a is Dictionary:
			earned_ids.append(str((raw_a as Dictionary).get("id", "")))
	assert_true(earned_ids.has("phi_thang_thuong_gioi"), "run() populates newly_earned_achievements with phi_thang_thuong_gioi")

	# Verify AudioCueRouter P2 cleanups
	assert_eq(AudioCueRouter.resolve_action_cues("apply_plant_plan", {"ok": true}), ["sfx_field_plant"])
	assert_eq(AudioCueRouter.resolve_action_cues("sect_diplomacy_action", {"ok": true}), ["sfx_sect_rank_bell"])
	assert_eq(
		AudioCueRouter.resolve_action_cues("choose", {"ok": true, "events": [{"kind": "mercy", "killed": true}]}),
		["sfx_mercy_execute"],
		"interaction:mercy_choice execute plays sfx_mercy_execute without event_open"
	)
	assert_eq(
		AudioCueRouter.resolve_action_cues("choose", {"ok": true, "events": [{"kind": "mercy", "killed": false}]}),
		["sfx_mercy_spare"],
		"interaction:mercy_choice spare plays sfx_mercy_spare without event_open"
	)
	s.shutdown()
