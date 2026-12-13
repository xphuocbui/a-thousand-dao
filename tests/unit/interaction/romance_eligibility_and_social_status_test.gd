extends DaoTestSuite
## Phase A, Lane A1 tests for unified romance & dual-cultivation eligibility gating,
## UI verb visibility split (hide on permanent structural block vs greyed-out on attainable gate),
## Ties.add_pinned defensive kin/su_do guard, and 1-line character-sheet social-status badges (EN & VI).

const _QCommon := preload("res://src/gameplay/session/query_common.gd")


func _make_session() -> GameSession:
	var gd := game_data()
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	s.ratings_background = false
	s.new_game(4141, {"mode": "roll", "name": "Hàn Minh", "gender": "male", "origin": "tan_tu"})
	s.pending_event = {}
	s.player.age = 24.0
	s.player.realm_index = 1
	s.player.level = Ladder.stage_first_level(gd, 1, 0)
	s.player.linh_thach = 2000
	s.sync_player()
	return s


func _add_player_trait(s: GameSession, kind: String, trait_id: String, tier: int = 1) -> void:
	if s.player.npc_traits.is_empty():
		s.player.npc_traits = {"personality": [], "calling": "", "fate": [], "gained": []}
	match kind:
		"personality", "fate", "path", "health":
			var arr: Array = Array(s.player.npc_traits.get(kind, []))
			if not arr.has(trait_id):
				arr.append(trait_id)
			s.player.npc_traits[kind] = arr
		"upbringing", "lifestyle", "calling":
			s.player.npc_traits[kind] = trait_id
		"talent":
			var tarr: Array = Array(s.player.npc_traits.get("talent", []))
			tarr.append({"id": trait_id, "tier": tier})
			s.player.npc_traits["talent"] = tarr
	s.sync_player()


func _spawn_npc(s: GameSession, opts: Dictionary = {}) -> Dictionary:
	var spec := {
		"realm_index": int(opts.get("realm_index", s.player.realm_index)),
		"stage": int(opts.get("stage", 0)),
		"location_id": s.player.location_id,
		"is_beast": false,
		"sect_id": str(opts.get("sect_id", "")),
		"sect_rank": str(opts.get("sect_rank", "")),
	}
	var pid: String = s.builds.create_person(s.rng, spec)
	var rec: Dictionary = s.db.get_record("people", pid)
	rec["name"] = str(opts.get("name", "Tô Thanh Yên"))
	rec["gender"] = str(opts.get("gender", "female"))
	rec["age"] = float(opts.get("age", 22.0))
	rec["aged_old"] = bool(opts.get("aged_old", false))
	rec["attitude"] = int(opts.get("attitude", 75))
	rec["met_player"] = bool(opts.get("met_player", true))
	rec["cast_key"] = str(opts.get("cast_key", ""))
	rec["npc_traits"] = Dictionary(
		opts.get("npc_traits", {"personality": [], "calling": "", "fate": [], "gained": []})
	).duplicate(true)
	if opts.has("visual_age_band"):
		rec["visual_age_band"] = str(opts.visual_age_band)
	if opts.has("marital_status"):
		rec["marital_status"] = str(opts.marital_status)
	if opts.has("romance_open"):
		rec["romance_open"] = bool(opts.romance_open)
	if opts.has("late_spouse"):
		rec["late_spouse"] = str(opts.late_spouse)
	if opts.has("rank"):
		rec["rank"] = str(opts.rank)
	return rec


func _find_verb(menu: Array, vid: String) -> Dictionary:
	for raw_v in menu:
		if raw_v is Dictionary and str((raw_v as Dictionary).get("id", "")) == vid:
			return raw_v as Dictionary
	return {}


func _menu_for(s: GameSession, npc_id: String) -> Array:
	return s.interactions.list_verbs(
		s.player, s.sheet(), npc_id, s.season_index(), s.year, s.season_time_used, false, s.knowledge
	)


func _grant_charm_and_dual(s: GameSession) -> void:
	_add_player_trait(s, "talent", "comely", 2)
	_add_player_trait(s, "path", "dual_cultivator")


# --- 1. Structural Blocks Hide dao_lu, charm, and propose_dual_cultivation Completely ---------------------------------


func test_elderly_visage_hides_all_romance_verbs() -> void:
	var s := _make_session()
	_grant_charm_and_dual(s)
	var cases := [
		{"name": "Bà Visual Elderly", "visual_age_band": "elderly", "age": 70.0},
		{"name": "Bà Aged Old", "aged_old": true, "age": 95.0},
		{"name": "Thôi Khinh Hồng", "cast_key": "thoi_khinh_hong", "age": 30.0},
		{"name": "Bà Lifespan 95pct", "age": 190.0, "realm_index": 1},
	]
	for cfg in cases:
		var npc: Dictionary = _spawn_npc(s, cfg)
		for mode in ["dao_lu", "charm", "propose_dual_cultivation"]:
			var elig: Dictionary = InteractionRules.is_romance_eligible(s.gd, s.db, s.player, npc, mode)
			assert_true(bool(elig.structural_block), "%s (%s): elderly must be structurally blocked" % [cfg.name, mode])
			assert_true(Array(elig.structural_codes).has("elderly"), "%s (%s): elderly code recorded" % [cfg.name, mode])
		var menu: Array = _menu_for(s, str(npc.id))
		assert_true(_find_verb(menu, "dao_lu").is_empty(), "%s: dao_lu must be hidden, never greyed" % cfg.name)
		assert_true(_find_verb(menu, "charm").is_empty(), "%s: charm must be hidden, never greyed" % cfg.name)
		assert_true(
			_find_verb(menu, "propose_dual_cultivation").is_empty(),
			"%s: propose_dual_cultivation must be hidden, never greyed" % cfg.name
		)
		var exec_r: Dictionary = s.interact(str(npc.id), "dao_lu")
		assert_false(bool(exec_r.ok), "%s: direct dao_lu execute rejected" % cfg.name)
		assert_true(bool(exec_r.get("structural_block", false)), "%s: structural_block flagged on execute" % cfg.name)
	s.shutdown()


func test_underage_either_side_hides_all_romance_verbs() -> void:
	var s := _make_session()
	_grant_charm_and_dual(s)

	# Target under 18
	var minor_npc: Dictionary = _spawn_npc(s, {"age": 16.0, "attitude": 85})
	var menu_minor: Array = _menu_for(s, str(minor_npc.id))
	assert_true(_find_verb(menu_minor, "dao_lu").is_empty(), "target <18 hides dao_lu")
	assert_true(_find_verb(menu_minor, "charm").is_empty(), "target <18 hides charm")
	assert_true(_find_verb(menu_minor, "propose_dual_cultivation").is_empty(), "target <18 hides song tu")
	assert_false(bool(s.interact(str(minor_npc.id), "dao_lu").ok), "target <18 rejects dao_lu execute")

	# Player under 18 with adult target
	s.player.age = 16.0
	s.sync_player()
	var adult_npc: Dictionary = _spawn_npc(s, {"age": 22.0, "attitude": 85})
	var menu_p16: Array = _menu_for(s, str(adult_npc.id))
	assert_true(_find_verb(menu_p16, "dao_lu").is_empty(), "player <18 hides dao_lu")
	assert_true(_find_verb(menu_p16, "charm").is_empty(), "player <18 hides charm")
	assert_true(_find_verb(menu_p16, "propose_dual_cultivation").is_empty(), "player <18 hides song tu")
	assert_false(bool(s.interact(str(adult_npc.id), "charm").ok), "player <18 rejects charm execute")

	# Turning 18 unlocks both
	s.player.age = 18.0
	s.sync_player()
	var menu_p18: Array = _menu_for(s, str(adult_npc.id))
	assert_false(_find_verb(menu_p18, "dao_lu").is_empty(), "adult player + adult target shows dao_lu")
	assert_false(_find_verb(menu_p18, "charm").is_empty(), "adult player + adult target shows charm")
	s.shutdown()


func test_kin_and_su_do_blocked_in_eligibility_ui_and_ties_add_pinned() -> void:
	var s := _make_session()
	_grant_charm_and_dual(s)
	var season_now: int = s.season_index()

	# Kin pair
	var cousin: Dictionary = _spawn_npc(s, {"age": 22.0, "attitude": 90})
	assert_true(bool(Ties.add_pinned(s.gd, s.db, s.player.id, str(cousin.id), "kin", season_now, true).ok))
	var menu_kin: Array = _menu_for(s, str(cousin.id))
	assert_true(_find_verb(menu_kin, "dao_lu").is_empty(), "kin hides dao_lu")
	assert_true(_find_verb(menu_kin, "charm").is_empty(), "kin hides charm")
	assert_true(_find_verb(menu_kin, "propose_dual_cultivation").is_empty(), "kin hides song tu")
	var tie_kin_dl: Dictionary = Ties.add_pinned(s.gd, s.db, s.player.id, str(cousin.id), "dao_lu", season_now)
	assert_false(bool(tie_kin_dl.ok), "Ties.add_pinned refuses dao_lu on kin pair")

	# Master-disciple pair (player is master)
	var disc: Dictionary = _spawn_npc(s, {"age": 20.0, "attitude": 90})
	assert_true(bool(Ties.set_master(s.gd, s.db, str(disc.id), s.player.id, season_now).ok))
	var menu_disc: Array = _menu_for(s, str(disc.id))
	assert_true(_find_verb(menu_disc, "dao_lu").is_empty(), "su_do (disciple) hides dao_lu")
	assert_true(_find_verb(menu_disc, "charm").is_empty(), "su_do (disciple) hides charm")
	assert_true(_find_verb(menu_disc, "propose_dual_cultivation").is_empty(), "su_do (disciple) hides song tu")
	var tie_sd_dl: Dictionary = Ties.add_pinned(s.gd, s.db, s.player.id, str(disc.id), "dao_lu", season_now)
	assert_false(bool(tie_sd_dl.ok), "Ties.add_pinned refuses dao_lu on su_do pair")

	# Master-disciple pair (NPC is master via master_id)
	var master: Dictionary = _spawn_npc(s, {"age": 35.0, "realm_index": 2, "attitude": 90})
	assert_true(bool(Ties.set_master(s.gd, s.db, s.player.id, str(master.id), season_now).ok))
	var menu_m: Array = _menu_for(s, str(master.id))
	assert_true(_find_verb(menu_m, "dao_lu").is_empty(), "su_do (master) hides dao_lu")
	assert_false(
		bool(Ties.add_pinned(s.gd, s.db, s.player.id, str(master.id), "dao_lu", season_now).ok),
		"Ties.add_pinned refuses dao_lu with own master"
	)

	# Explicit allow_taboo bypass remains available for authored/test fixtures if explicitly passed.
	var bypass_r: Dictionary = Ties.add_pinned(s.gd, s.db, s.player.id, str(cousin.id), "dao_lu", season_now, true, true)
	assert_true(bool(bypass_r.ok), "explicit allow_taboo=true bypass works when intentionally requested")
	s.shutdown()


func test_marital_statuses_celibate_strict_and_high_rank_closed_gates() -> void:
	var s := _make_session()
	_grant_charm_and_dual(s)

	# Blocked marital statuses
	for st in ["married", "vowed", "vowed_widow", "solitary"]:
		var npc: Dictionary = _spawn_npc(s, {"marital_status": st, "age": 28.0, "attitude": 90})
		var menu: Array = _menu_for(s, str(npc.id))
		assert_true(_find_verb(menu, "dao_lu").is_empty(), "marital_status=%s hides dao_lu" % st)
		assert_true(_find_verb(menu, "charm").is_empty(), "marital_status=%s hides charm" % st)
		assert_true(_find_verb(menu, "propose_dual_cultivation").is_empty(), "marital_status=%s hides song tu" % st)

	# widowed_open on youthful adult IS allowed
	var w_open: Dictionary = _spawn_npc(s, {"marital_status": "widowed_open", "age": 28.0, "attitude": 80})
	var menu_wo: Array = _menu_for(s, str(w_open.id))
	var dl_wo: Dictionary = _find_verb(menu_wo, "dao_lu")
	assert_false(dl_wo.is_empty(), "widowed_open youthful adult shows dao_lu")
	assert_false(bool(dl_wo.greyed), "widowed_open at close attitude is not greyed")

	# celibate_strict sect
	var cel_sect_id: String = s.db.add("sects", {"name": "Lê Hoa Am", "alignment": "chinh", "marriage_policy": "celibate_strict"})
	var nun: Dictionary = _spawn_npc(s, {"sect_id": cel_sect_id, "age": 24.0, "attitude": 90})
	var menu_nun: Array = _menu_for(s, str(nun.id))
	assert_true(_find_verb(menu_nun, "dao_lu").is_empty(), "celibate_strict hides dao_lu")
	assert_true(_find_verb(menu_nun, "charm").is_empty(), "celibate_strict hides charm")
	assert_true(_find_verb(menu_nun, "propose_dual_cultivation").is_empty(), "celibate_strict hides song tu")

	# High-rank closed elders (thai_thuong, retired_head, tong_chu) without romance_open
	for rk in ["thai_thuong", "retired_head", "tong_chu"]:
		var elder: Dictionary = _spawn_npc(s, {"sect_rank": rk, "age": 80.0, "realm_index": 1, "attitude": 90})
		var menu_e: Array = _menu_for(s, str(elder.id))
		assert_true(_find_verb(menu_e, "dao_lu").is_empty(), "rank=%s without romance_open hides dao_lu" % rk)
		assert_true(_find_verb(menu_e, "charm").is_empty(), "rank=%s without romance_open hides charm" % rk)
	s.shutdown()


# --- 2. Attainable Gates (Realm Parity + Attitude Band) Show Greyed-Out with Tooltip ----------------------------------


func test_youthful_romance_open_high_realm_elder_gated_by_realm_parity_as_attainable() -> void:
	var s := _make_session()
	_grant_charm_and_dual(s)
	s.player.realm_index = 0   # Luyện Khí
	s.player.level = 5
	s.sync_player()

	# Iconic youthful-visage Nguyên Anh elder (e.g., ve_tinh_han: age 340, realm 3, tong_chu, romance_open=true)
	var elder: Dictionary = _spawn_npc(s, {
		"name": "Vệ Tinh Hãn",
		"age": 340.0,
		"visual_age_band": "prime",
		"realm_index": 3,
		"sect_rank": "tong_chu",
		"romance_open": true,
		"attitude": 80,
	})

	# At Luyện Khí (0) vs Nguyên Anh (3): NOT structurally blocked, greyed-out due to realm parity!
	var elig_lk: Dictionary = InteractionRules.is_romance_eligible(s.gd, s.db, s.player, elder, "dao_lu")
	assert_false(bool(elig_lk.structural_block), "romance_open youthful elder is not structurally blocked")
	assert_false(bool(elig_lk.eligible), "Luyện Khí fails realm parity against Nguyên Anh")
	assert_true(Array(elig_lk.attainable_codes).has("realm_parity"), "realm_parity recorded as attainable gate")

	var menu_lk: Array = _menu_for(s, str(elder.id))
	var dl_lk: Dictionary = _find_verb(menu_lk, "dao_lu")
	assert_false(dl_lk.is_empty(), "attainable realm_parity fail keeps dao_lu visible (greyed)")
	assert_true(bool(dl_lk.greyed), "dao_lu is greyed-out when realm parity fails")
	assert_true(str(dl_lk.grey_reason).to_lower().contains("realm"), "grey tooltip explains realm parity")

	# At Kết Đan (2) vs Nguyên Anh (3): |2 - 3| <= 1 -> passes realm parity!
	s.player.realm_index = 2
	s.player.level = Ladder.stage_first_level(s.gd, 2, 0)
	s.sync_player()
	var menu_kd: Array = _menu_for(s, str(elder.id))
	var dl_kd: Dictionary = _find_verb(menu_kd, "dao_lu")
	assert_false(dl_kd.is_empty(), "dao_lu shown at Kết Đan")
	assert_false(bool(dl_kd.greyed), "dao_lu unlocked at Kết Đan (±1 realm parity)")

	# Attitude below close on eligible peer -> greyed-out with attitude tooltip (not hidden!)
	var peer_warm: Dictionary = _spawn_npc(s, {"age": 24.0, "realm_index": 2, "attitude": 20})
	var menu_pw: Array = _menu_for(s, str(peer_warm.id))
	var dl_pw: Dictionary = _find_verb(menu_pw, "dao_lu")
	assert_false(dl_pw.is_empty(), "attitude < close keeps dao_lu visible (greyed)")
	assert_true(bool(dl_pw.greyed), "dao_lu greyed at warm attitude")
	assert_true(str(dl_pw.grey_reason).to_lower().contains("close"), "grey tooltip names close attitude")
	s.shutdown()


# --- 3. propose_dual_cultivation (Decision D4 Path A) -----------------------------------------------------------------


func test_propose_dual_cultivation_d4_path_a_spouse_sect_mutual_and_chinh_scandal() -> void:
	var s := _make_session()
	_grant_charm_and_dual(s)
	var season_now: int = s.season_index()

	# Create a righteous (chinh) sect for the player and a dual_cultivation (ma) sect
	var chinh_id: String = s.db.add("sects", {"name": "Thiên Xu Môn", "alignment": "chinh", "marriage_policy": "open"})
	var dual_sect_id: String = s.db.add("sects", {"name": "Hồng Đậu Trang", "alignment": "ma", "marriage_policy": "dual_cultivation"})
	s.player.sect_id = chinh_id
	s.sync_player()
	s.sect_members.change_standing(chinh_id, s.player.id, 30.0)

	# Case 1: Orthodox non-spouse without dual_cultivator -> STRUCTURALLY BLOCKED & HIDDEN
	var ortho_npc: Dictionary = _spawn_npc(s, {"sect_id": chinh_id, "age": 23.0, "attitude": 90})
	assert_true(
		_find_verb(_menu_for(s, str(ortho_npc.id)), "propose_dual_cultivation").is_empty(),
		"orthodox non-spouse hides propose_dual_cultivation"
	)
	assert_false(bool(s.interact(str(ortho_npc.id), "propose_dual_cultivation").ok), "orthodox non-spouse rejects song tu")

	# Case 2: Non-spouse in dual_cultivation sect -> greyed at friendly, allowed at close with chinh scandal penalty!
	var hd_npc: Dictionary = _spawn_npc(s, {"sect_id": dual_sect_id, "age": 24.0, "attitude": 40})
	var dc_friendly: Dictionary = _find_verb(_menu_for(s, str(hd_npc.id)), "propose_dual_cultivation")
	assert_false(dc_friendly.is_empty(), "dual_cultivation sect member shows greyed song tu at friendly")
	assert_true(bool(dc_friendly.greyed), "non-spouse song tu requires close (greyed at friendly)")

	hd_npc["attitude"] = 85
	var dc_close: Dictionary = _find_verb(_menu_for(s, str(hd_npc.id)), "propose_dual_cultivation")
	assert_false(dc_close.is_empty() or bool(dc_close.greyed), "dual_cultivation sect member unlocks song tu at close")
	var st_before: float = s.sect_members.standing(chinh_id, s.player.id)
	var r_hd: Dictionary = s.interact(str(hd_npc.id), "propose_dual_cultivation")
	assert_true(bool(r_hd.ok) and bool(r_hd.accepted), "dual_cultivation sect song tu executes at close")
	assert_true(
		s.sect_members.standing(chinh_id, s.player.id) < st_before,
		"chinh sect player suffers standing scandal penalty on non-spouse song tu"
	)

	# Case 3: Mutual dual_cultivator trait in open sect -> allowed at close (with chinh scandal penalty)
	s.season_time_used = 0.0
	s.player.season_time_used = 0.0
	var mutual_npc: Dictionary = _spawn_npc(s, {
		"sect_id": chinh_id,
		"age": 24.0,
		"attitude": 85,
		"npc_traits": {"personality": [], "calling": "", "fate": [], "path": ["dual_cultivator"], "gained": []},
	})
	var st_before_m: float = s.sect_members.standing(chinh_id, s.player.id)
	var r_mut: Dictionary = s.interact(str(mutual_npc.id), "propose_dual_cultivation")
	assert_true(bool(r_mut.ok) and bool(r_mut.accepted), "mutual dual_cultivator song tu succeeds at close")
	assert_true(s.sect_members.standing(chinh_id, s.player.id) < st_before_m, "chinh scandal penalty applied on mutual non-spouse song tu")

	# Case 4: Own dao_lu spouse -> ALLOWED at friendly (attitude=45) with ZERO scandal penalty!
	s.season_time_used = 0.0
	s.player.season_time_used = 0.0
	var spouse: Dictionary = _spawn_npc(s, {"sect_id": chinh_id, "age": 24.0, "attitude": 45})
	assert_true(bool(Ties.add_pinned(s.gd, s.db, s.player.id, str(spouse.id), "dao_lu", season_now).ok))
	var sp_menu: Array = _menu_for(s, str(spouse.id))
	assert_true(_find_verb(sp_menu, "dao_lu").is_empty(), "already-married spouse hides dao_lu")
	assert_true(_find_verb(sp_menu, "charm").is_empty(), "already-married spouse hides charm")
	var sp_dc: Dictionary = _find_verb(sp_menu, "propose_dual_cultivation")
	assert_false(sp_dc.is_empty(), "own dao_lu spouse shows propose_dual_cultivation")
	assert_false(bool(sp_dc.greyed), "own dao_lu spouse unlocks song tu at friendly")
	var st_before_sp: float = s.sect_members.standing(chinh_id, s.player.id)
	var r_sp: Dictionary = s.interact(str(spouse.id), "propose_dual_cultivation")
	assert_true(bool(r_sp.ok) and bool(r_sp.accepted), "own dao_lu spouse song tu executes at friendly")
	assert_near(
		s.sect_members.standing(chinh_id, s.player.id), st_before_sp, 1e-6, "no scandal penalty for song tu with own dao_lu"
	)

	# Case 5: Married to someone else -> even in dual_cultivation sect, structurally blocked & hidden!
	var other_person: Dictionary = _spawn_npc(s, {"sect_id": dual_sect_id, "age": 24.0, "attitude": 90})
	assert_true(
		_find_verb(_menu_for(s, str(other_person.id)), "propose_dual_cultivation").is_empty(),
		"player married to someone else hides non-spouse song tu even in dual_cultivation sect"
	)
	s.shutdown()


# --- 4. 1-Line Social-Status Badge Labels (EN & VI) & CharacterWindow Rendering ---------------------------------------


func test_social_status_labels_en_vi_and_character_window_badge() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	var p_single: String = db.add("people", {"name": "Lâm An", "alive": true, "marital_status": "single"})
	var p_h: String = db.add("people", {"name": "Đinh Văn Tắc", "alive": true})
	var p_w: String = db.add("people", {"name": "Liễu Tây Sa", "alive": true})
	Ties.add_pinned(gd, db, p_h, p_w, "dao_lu", 1, true)
	var p_vw: String = db.add("people", {"name": "Kiều Vọng Hải", "alive": true, "marital_status": "vowed_widow", "late_spouse": "Cố phu quân"})
	var p_v: String = db.add("people", {"name": "Thái Lê Tuyết", "alive": true, "marital_status": "vowed"})
	var p_sol: String = db.add("people", {"name": "Mạc Quy Khư", "alive": true, "marital_status": "solitary"})
	var p_wo: String = db.add("people", {"name": "Bạch Sương", "alive": true, "marital_status": "widowed_open"})

	var l10n_cfg: Dictionary = gd.file("l10n_config") if gd.registry.has_file("l10n_config") else {}
	var loc_en := Loc.new(l10n_cfg, TranslationDomain.new())
	loc_en.set_locale("en")
	var loc_vi := Loc.new(l10n_cfg, TranslationDomain.new())
	loc_vi.set_locale("vi")

	assert_eq(_QCommon.social_status_label(db, p_single, loc_en), "", "single has empty badge")
	assert_eq(_QCommon.social_status_label(db, p_h, loc_en), "Dao Companion of Liễu Tây Sa", "EN married badge")
	assert_eq(_QCommon.social_status_label(db, p_h, loc_vi), "Đạo lữ của Liễu Tây Sa", "VI married badge")
	assert_eq(_QCommon.social_status_label(db, p_vw, loc_en), "Vowed Widow", "EN vowed_widow badge")
	assert_eq(_QCommon.social_status_label(db, p_vw, loc_vi), "Thủ tiết", "VI vowed_widow badge")
	assert_eq(_QCommon.social_status_label(db, p_v, loc_en), "Vowed Celibate", "EN vowed badge")
	assert_eq(_QCommon.social_status_label(db, p_v, loc_vi), "Thanh tu", "VI vowed badge")
	assert_eq(_QCommon.social_status_label(db, p_sol, loc_en), "Solitary Dao-Seeker", "EN solitary badge")
	assert_eq(_QCommon.social_status_label(db, p_sol, loc_vi), "Độc hành", "VI solitary badge")
	assert_eq(_QCommon.social_status_label(db, p_wo, loc_en), "Widowed", "EN widowed_open badge")
	assert_eq(_QCommon.social_status_label(db, p_wo, loc_vi), "Góa", "VI widowed_open badge")

	# Verify CharacterWindow renders the 1-line SocialStatusBadge in HeaderMeta and switches locale cleanly.
	var s := _make_session()
	var npc_vowed: Dictionary = _spawn_npc(s, {"name": "Thái Lê Tuyết", "marital_status": "vowed", "age": 440.0, "visual_age_band": "elderly"})
	var char_view: Dictionary = GameQuery.character(s, str(npc_vowed.id))
	var win := CharacterWindow.new()
	win.loc = loc_en
	add_child(win)
	win.show_view(char_view, "", false)
	var badge_lbl_en: Label = win.header.find_child("SocialStatusLabel", true, false) as Label
	assert_true(badge_lbl_en != null, "CharacterWindow header renders SocialStatusLabel for vowed NPC")
	assert_eq(badge_lbl_en.text, "Vowed Celibate", "CharacterWindow renders EN badge")

	win.loc = loc_vi
	win.refresh_locale()
	var badge_lbl_vi: Label = win.header.find_child("SocialStatusLabel", true, false) as Label
	assert_true(badge_lbl_vi != null, "CharacterWindow keeps SocialStatusLabel after locale switch")
	assert_eq(badge_lbl_vi.text, "Thanh tu", "CharacterWindow switches badge cleanly to VI")

	# Single NPC renders no SocialStatusBadge clutter
	var npc_single: Dictionary = _spawn_npc(s, {"name": "Lâm An", "marital_status": "single", "age": 22.0})
	win.show_view(GameQuery.character(s, str(npc_single.id)), "", false)
	assert_true(win.header.find_child("SocialStatusBadge", true, false) == null, "single NPC shows no social status badge")

	remove_child(win)
	win.free()
	s.shutdown()
