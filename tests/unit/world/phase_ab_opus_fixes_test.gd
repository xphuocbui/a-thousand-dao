extends DaoTestSuite
## Regression tests for Retroactive Phase A & B Opus Review Fixes (Lane AB-OPUS-1):
## - P2-1: SectPolitics.setup honors authored `kind` ("pact" / "counter_coalition") as starting `"pact"` relations
## - P2-2: WorldBuilder._step_sects copies `archetype` onto runtime sect records so all 12 Phase B sects resolve it
## - P3-1: WorldBuilder._apply_social_fields enforces `visual_age_band = "elderly"` whenever `aged_old == true`
## - P3-4: Gender-aware leader titles (`Quán` -> Abbess, `Trang` -> Manor Lady) in SectMembers, SectWindow, CharacterWindow
## - P3-11: Externalized `hereditary_clan_kin_realm_bonus` in sects_members.json read by Inheritance
## - P3-12: GreatProjectsCatalog keys custom Wonder names & lore by `(continent_id, kind)`
## - P3-13 / P3-14 / P3-15: `celibate_elders` rank-scoped block, `sect_restricted` +10 attitude gate, actor celibacy mirror
## - P3-16: EventResolver `tie_add` `dao_lu` enforces structural romance blocks & syncs `marital_status = "married"`
## - P3-19: Loc._render_swe_chronicle substitutes `{fallback_actor}` / `{original_actor}` cleanly with zero raw braces
## - Bonus: CharacterWindow RECENT HISTORY resolves authored `world_history` entries via Loc.render_chronicle in EN


static func _collect_texts(root: Node) -> String:
	var out: PackedStringArray = []
	for l in root.find_children("*", "Label", true, false):
		out.append((l as Label).text)
	for b in root.find_children("*", "Button", true, false):
		out.append((b as Button).text)
	for lb in root.find_children("*", "LinkButton", true, false):
		out.append((lb as LinkButton).text)
	return "\n".join(out)


func _make_session(seed_val: int = 6262) -> GameSession:
	var gd: GameData = game_data()
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	s.ratings_background = false
	s.new_game(seed_val, {"mode": "roll", "name": "Hàn Minh", "gender": "male", "origin": "tan_tu"})
	s.pending_event = {}
	s.player.age = 24.0
	s.player.realm_index = 1
	s.player.level = Ladder.stage_first_level(gd, 1, 0)
	s.sync_player()
	return s


func _add_person(db: WorldDB, spec: Dictionary) -> Dictionary:
	var rec := {
		"name": str(spec.get("name", "Vô Danh")),
		"gender": str(spec.get("gender", "female")),
		"alive": bool(spec.get("alive", true)),
		"is_beast": bool(spec.get("is_beast", false)),
		"is_player": bool(spec.get("is_player", false)),
		"age": float(spec.get("age", 24.0)),
		"realm_index": int(spec.get("realm_index", 1)),
		"stage": int(spec.get("stage", 0)),
		"sect_id": str(spec.get("sect_id", "")),
		"sect_rank": str(spec.get("sect_rank", "")),
		"marital_status": str(spec.get("marital_status", "single")),
		"romance_open": bool(spec.get("romance_open", false)),
		"aged_old": bool(spec.get("aged_old", false)),
		"visual_age_band": str(spec.get("visual_age_band", "")),
		"attitude": int(spec.get("attitude", 75)),
		"met_player": bool(spec.get("met_player", true)),
		"npc_traits": {"personality": [], "calling": "", "fate": [], "gained": []},
	}
	var pid: String = db.add("people", rec)
	return db.get_record("people", pid)


# --- P2-1: SectPolitics.setup honors authored `pact` / `counter_coalition` kinds ------------------------------------


func test_p2_1_sect_politics_setup_honors_pact_and_counter_coalition_kinds() -> void:
	var gd: GameData = game_data()
	var db := WorldDB.new()
	var s_a: String = db.add("sects", {"key": "bang_tam", "name": "Băng Tâm Các", "kind": "great", "alignment": "chinh", "status": "active", "members": [], "levels": {"holdings": 4, "institutions": 4, "military": 4, "trade": 4}})
	var s_b: String = db.add("sects", {"key": "thuy_vi", "name": "Thủy Vị Cốc", "kind": "great", "alignment": "chinh", "status": "active", "members": [], "levels": {"holdings": 4, "institutions": 4, "military": 4, "trade": 4}})
	var s_c: String = db.add("sects", {"key": "lac_ha", "name": "Lạc Hà Tông", "kind": "great", "alignment": "trung", "status": "active", "members": [], "levels": {"holdings": 4, "institutions": 4, "military": 4, "trade": 4}})
	var s_d: String = db.add("sects", {"key": "phuong_minh", "name": "Phượng Minh Cung", "kind": "great", "alignment": "chinh", "status": "active", "members": [], "levels": {"holdings": 4, "institutions": 4, "military": 4, "trade": 4}})
	var s_e: String = db.add("sects", {"key": "thinh_vu", "name": "Thính Vũ Lâu", "kind": "great", "alignment": "ma", "status": "active", "members": [], "levels": {"holdings": 4, "institutions": 4, "military": 4, "trade": 4}})

	var grudges: Array = [
		{"pair": ["bang_tam", "thuy_vi"], "g": 12, "kind": "pact"},
		{"pair": ["lac_ha", "phuong_minh"], "g": 14, "kind": "counter_coalition"},
		{"pair": ["bang_tam", "thinh_vu"], "g": -15, "kind": "border_dispute"},
		{"pair": ["phuong_minh", "thinh_vu"], "g": -12, "kind": "grudge"},
	]
	SectPolitics.setup(gd, db, grudges)

	var r_bt: Dictionary = db.get_record("sects", s_a)
	var r_tv: Dictionary = db.get_record("sects", s_b)
	var r_lh: Dictionary = db.get_record("sects", s_c)
	var r_pm: Dictionary = db.get_record("sects", s_d)
	var r_thv: Dictionary = db.get_record("sects", s_e)

	assert_eq(str(r_bt.relation.get(s_b, "")), "pact", "pact kind sets starting relation to pact (a->b)")
	assert_eq(str(r_tv.relation.get(s_a, "")), "pact", "pact kind sets starting relation to pact (b->a)")
	assert_eq(float(r_bt.grudge.get(s_b, 0.0)), 0.0, "pact entry does not store grudge value")

	assert_eq(str(r_lh.relation.get(s_d, "")), "pact", "counter_coalition kind sets starting relation to pact (a->b)")
	assert_eq(str(r_pm.relation.get(s_c, "")), "pact", "counter_coalition kind sets starting relation to pact (b->a)")
	assert_eq(float(r_lh.grudge.get(s_d, 0.0)), 0.0, "counter_coalition entry does not store grudge value")

	var p_k: float = float(gd.file("sects_members").politics.p_k)
	assert_eq(
		float(r_lh.attitude.get(s_d, 0.0)),
		p_k,
		"starting attitude for pact pair includes p_k bonus"
	)

	assert_eq(float(r_bt.grudge.get(s_e, 0.0)), -15.0, "border_dispute still writes negative grudge")
	assert_eq(float(r_pm.grudge.get(s_e, 0.0)), -12.0, "grudge kind still writes negative grudge")
	assert_true(str(r_bt.relation.get(s_e, "")) != "pact", "hostile border_dispute is never a pact")


# --- P2-2: WorldBuilder._step_sects copies `archetype` onto runtime sect records ------------------------------------


func test_p2_2_world_builder_copies_archetype_for_all_12_phase_b_sects() -> void:
	var s: GameSession = _make_session(6263)
	var authored_by_key: Dictionary = {}
	for raw_s in Array(s.gd.file("world_history").get("sects", [])):
		if raw_s is Dictionary:
			authored_by_key[str((raw_s as Dictionary).get("key", ""))] = str((raw_s as Dictionary).get("archetype", ""))

	var runtime_by_key: Dictionary = {}
	for rec in s.db.all("sects"):
		runtime_by_key[str(rec.get("key", ""))] = rec

	var affected: Array[String] = [
		"tung_dao",
		"phuong_minh",
		"thoi_tinh",
		"ham_nguyet",
		"van_hac",
		"xuyen_lam",
		"vong_trieu",
		"nhan_tran",
		"tuan_tung",
		"tam_kiem",
		"suong_tung",
		"chuc_ha",
	]
	for skey in affected:
		var want_arch: String = str(authored_by_key.get(skey, ""))
		assert_false(want_arch.is_empty(), "%s has authored archetype in world_history.json" % skey)
		assert_true(runtime_by_key.has(skey), "%s exists in WorldDB" % skey)
		var rec: Dictionary = runtime_by_key[skey] as Dictionary
		assert_eq(str(rec.get("archetype", "")), want_arch, "%s runtime record preserves authored archetype" % skey)
		assert_eq(
			SectMembers.archetype_for_sect(s.gd, rec),
			want_arch,
			"SectMembers.archetype_for_sect resolves authored archetype for %s" % skey
		)
	s.shutdown()


# --- P3-1: aged_old == true forces visual_age_band = "elderly" ------------------------------------------------------


func test_p3_1_aged_old_forces_elderly_visual_age_band() -> void:
	var rec_mature := {}
	WorldBuilder._apply_social_fields(rec_mature, {"aged_old": true, "visual_age_band": "mature"})
	assert_true(bool(rec_mature.get("aged_old", false)), "aged_old preserved")
	assert_eq(
		str(rec_mature.get("visual_age_band", "")),
		"elderly",
		"aged_old=true overrides mature visual_age_band to elderly"
	)

	var rec_elderly := {}
	WorldBuilder._apply_social_fields(rec_elderly, {"visual_age_band": "elderly"})
	assert_true(bool(rec_elderly.get("aged_old", false)), "visual_age_band=elderly still implies aged_old=true")
	assert_eq(str(rec_elderly.get("visual_age_band", "")), "elderly")


# --- P3-4: Gender-aware leader titles (Quán -> Abbess, Trang -> Manor Lady) -----------------------------------------


func test_p3_4_gender_aware_leader_titles_in_sect_members_and_windows() -> void:
	var gd: GameData = game_data()
	assert_eq(SectMembers.leader_title_for_sect(gd, "Nhàn Vân Quán", "en", "F"), "Abbess")
	assert_eq(SectMembers.leader_title_for_sect(gd, "Nhàn Vân Quán", "en", "female"), "Abbess")
	assert_eq(SectMembers.leader_title_for_sect(gd, "Nhàn Vân Quán", "en", "M"), "Abbot")
	assert_eq(SectMembers.leader_title_for_sect(gd, "Nhàn Vân Quán", "en"), "Abbot")
	assert_eq(SectMembers.leader_title_for_sect(gd, "Nhàn Vân Quán", "vi", "F"), "Quán Chủ")

	assert_eq(SectMembers.leader_title_for_sect(gd, "Hồng Đậu Trang", "en", "F"), "Manor Lady")
	assert_eq(SectMembers.leader_title_for_sect(gd, "Hồng Đậu Trang", "en", "female"), "Manor Lady")
	assert_eq(SectMembers.leader_title_for_sect(gd, "Hồng Đậu Trang", "en", "M"), "Manor Lord")
	assert_eq(SectMembers.leader_title_for_sect(gd, "Hồng Đậu Trang", "en"), "Manor Lord")
	assert_eq(SectMembers.leader_title_for_sect(gd, "Hồng Đậu Trang", "vi", "F"), "Trang Chủ")

	var loc := Loc.new(
		gd.file("l10n_config"), TranslationDomain.new(), Loc.DEFAULT_CATALOG_DIR, Loc.DEFAULT_OVERLAY_ROOT, gd
	)
	loc.set_locale("en")

	var sw: SectWindow = auto_free(SectWindow.new())
	sw.loc = loc
	add_child(sw)
	sw.show_view(
		{
			"mode": "outsider",
			"in_sect": false,
			"sect": {
				"id": "s_nv",
				"key": "nhan_van",
				"name": "Nhàn Vân Quán",
				"kind": "minor",
				"alignment_name": "Chính đạo",
				"specialty": "phap_tu",
				"specialty_name": "Pháp tu",
				"status": "active",
				"founded_year": 800,
				"seat": {"id": "pl_nv", "name": "Nhàn Vân Quán"},
				"seat_art": -1,
				"region": "Test",
				"head": {
					"id": "p_dtq",
					"name": "Diệp Tố Quyên",
					"realm_label": "Kết Đan",
					"portrait": {"sex": "f"}
				},
				"members": 12,
				"treasury": 2000,
				"levels": {},
				"regions": [],
				"liege": {"id": "", "name": ""},
			},
			"join": {"here": true, "ok": false, "reasons": [], "standing": 0.0},
			"others": [],
			"great": [],
		},
		"",
		false
	)
	var sw_txt: String = _collect_texts(sw.body)
	assert_true(sw_txt.contains("Abbess: Diệp Tố Quyên"), "SectWindow displays Abbess for female Quán head: %s" % sw_txt)

	var cw: CharacterWindow = auto_free(CharacterWindow.new())
	cw.loc = loc
	cw.gd = gd
	add_child(cw)
	assert_eq(
		cw._sect_rank_label({"sect": "Nhàn Vân Quán", "rank": "sect head (tông chủ)", "gender": "female"}),
		"Abbess (Quán Chủ)",
		"CharacterWindow resolves Abbess for female Quán head"
	)
	assert_eq(
		cw._sect_rank_label({"sect": "Hồng Đậu Trang", "rank": "tong_chu", "gender": "female"}),
		"Manor Lady (Trang Chủ)",
		"CharacterWindow resolves Manor Lady for female Trang head"
	)


# --- P3-11: Externalized hereditary_clan_kin_realm_bonus ------------------------------------------------------------


func test_p3_11_hereditary_clan_kin_realm_bonus_externalized() -> void:
	var gd: GameData = game_data()
	var pol: Dictionary = Dictionary(gd.file("sects_members").get("politics", {}))
	assert_true(pol.has("hereditary_clan_kin_realm_bonus"), "sects_members.json defines hereditary_clan_kin_realm_bonus")
	assert_eq(int(pol.get("hereditary_clan_kin_realm_bonus", -1)), 1)
	assert_eq(Inheritance._hereditary_clan_kin_realm_bonus(gd), 1)


# --- P3-12: Wonder custom names/lore keyed by (continent_id, kind) --------------------------------------------------


func test_p3_12_wonder_lookup_keyed_by_continent_id_and_kind() -> void:
	var gd: GameData = game_data()
	var matching := {"continent_id": 214, "kind": "tu_linh_dai_tran"}
	var different_kind := {"continent_id": 214, "kind": "dan_lo"}

	assert_eq(
		GreatProjects.project_display_name(gd, matching, "en"),
		"Jade Vessel Grand Array",
		"matching (continent_id, kind) resolves custom Wonder name"
	)
	var diff_name: String = GreatProjects.project_display_name(gd, different_kind, "en")
	assert_true(
		diff_name != "Jade Vessel Grand Array" and not diff_name.is_empty(),
		"different project kind at same continent_id does not inherit unrelated Wonder name (got '%s')" % diff_name
	)
	var diff_lore: String = GreatProjects.project_lore(gd, different_kind, "en")
	assert_false(
		diff_lore.contains("Tần Ngưng Sương"),
		"different project kind at same continent_id does not inherit unrelated Wonder lore"
	)


# --- P3-13, P3-14, P3-15: celibate_elders, sect_restricted, and actor celibacy mirror -------------------------------


func test_p3_13_14_15_celibate_elders_sect_restricted_and_actor_celibacy() -> void:
	var gd: GameData = game_data()
	var db := WorldDB.new()
	Ties.set_now(db, 4800)

	var s_quan: String = db.add("sects", {"name": "Nhàn Vân Quán", "alignment": "chinh", "marriage_policy": "celibate_elders"})
	var s_strict: String = db.add("sects", {"name": "Lê Hoa Am", "alignment": "chinh", "marriage_policy": "celibate_strict"})
	var s_restr: String = db.add("sects", {"name": "Băng Tâm Các", "alignment": "chinh", "marriage_policy": "sect_restricted"})
	var s_open: String = db.add("sects", {"name": "Thiên Xu Tông", "alignment": "chinh", "marriage_policy": "open"})

	var actor_open: Dictionary = _add_person(db, {"name": "Hàn Minh", "gender": "male", "age": 24.0, "realm_index": 1, "sect_id": s_open, "sect_rank": "noi_mon"})
	var quan_junior: Dictionary = _add_person(db, {"name": "Lâm Sư Muội", "age": 22.0, "realm_index": 1, "sect_id": s_quan, "sect_rank": "noi_mon", "attitude": 70})
	var quan_elder: Dictionary = _add_person(db, {"name": "Trần Trưởng Lão", "age": 60.0, "realm_index": 1, "sect_id": s_quan, "sect_rank": "truong_lao", "attitude": 80})

	# P3-13: celibate_elders allows junior disciples, structurally blocks senior ranks
	var r_jun: Dictionary = InteractionRules.is_romance_eligible(gd, db, actor_open, quan_junior, "dao_lu")
	assert_false(bool(r_jun.structural_block), "celibate_elders allows single junior disciple")
	assert_true(bool(r_jun.eligible), "celibate_elders junior disciple is eligible at close attitude")

	var r_eld: Dictionary = InteractionRules.is_romance_eligible(gd, db, actor_open, quan_elder, "dao_lu")
	assert_true(bool(r_eld.structural_block), "celibate_elders structurally blocks truong_lao")
	assert_true(Array(r_eld.structural_codes).has("celibate_elders"), "celibate_elders code recorded for elder")

	# P3-14: sect_restricted raises dao_lu attitude threshold by +10 (attainable, NOT structural block)
	var bt_disc: Dictionary = _add_person(db, {"name": "Bạch Sư Tỷ", "age": 24.0, "realm_index": 1, "sect_id": s_restr, "sect_rank": "noi_mon", "attitude": 65})
	var r_bt_65: Dictionary = InteractionRules.is_romance_eligible(gd, db, actor_open, bt_disc, "dao_lu")
	assert_false(bool(r_bt_65.structural_block), "sect_restricted is an attainable gate, not a structural block")
	assert_false(bool(r_bt_65.eligible), "sect_restricted blocks dao_lu at attitude 65 (below 70)")
	assert_true(
		Array(r_bt_65.attainable_codes).has("sect_restricted_attitude"),
		"sect_restricted_attitude code recorded at attitude 65"
	)

	bt_disc["attitude"] = 70
	var r_bt_70: Dictionary = InteractionRules.is_romance_eligible(gd, db, actor_open, bt_disc, "dao_lu")
	assert_true(bool(r_bt_70.eligible), "sect_restricted allows dao_lu once attitude reaches 70+")

	# P3-15: actor's own celibate_strict / celibate_elders vow blocks courting even open targets
	var open_target: Dictionary = _add_person(db, {"name": "Tô Thanh Yên", "age": 22.0, "realm_index": 1, "sect_id": s_open, "sect_rank": "noi_mon", "attitude": 80})
	var actor_nun: Dictionary = _add_person(db, {"name": "Lê Hoa Đệ Tử", "gender": "female", "age": 22.0, "realm_index": 1, "sect_id": s_strict, "sect_rank": "ngoai_mon"})
	var r_anun: Dictionary = InteractionRules.is_romance_eligible(gd, db, actor_nun, open_target, "dao_lu")
	assert_true(bool(r_anun.structural_block), "actor inside celibate_strict sect is structurally blocked")
	assert_true(Array(r_anun.structural_codes).has("celibate_strict"), "actor celibate_strict code recorded")

	var actor_q_eld: Dictionary = _add_person(db, {"name": "Quán Trưởng Lão", "gender": "male", "age": 60.0, "realm_index": 1, "sect_id": s_quan, "sect_rank": "truong_lao"})
	var r_aqe: Dictionary = InteractionRules.is_romance_eligible(gd, db, actor_q_eld, open_target, "dao_lu")
	assert_true(bool(r_aqe.structural_block), "elder actor in celibate_elders sect is structurally blocked")
	assert_true(Array(r_aqe.structural_codes).has("celibate_elders"))

	var actor_q_jun: Dictionary = _add_person(db, {"name": "Quán Đệ Tử", "gender": "male", "age": 22.0, "realm_index": 1, "sect_id": s_quan, "sect_rank": "noi_mon"})
	var r_aqj: Dictionary = InteractionRules.is_romance_eligible(gd, db, actor_q_jun, open_target, "dao_lu")
	assert_false(bool(r_aqj.structural_block), "junior actor in celibate_elders sect is not blocked")


# --- P3-16: EventResolver `tie_add` dao_lu enforces structural blocks & syncs marital_status ------------------------


func test_p3_16_event_tie_add_dao_lu_respects_structural_blocks_and_syncs_marital_status() -> void:
	var s: GameSession = _make_session(6264)
	var resolver := EventResolver.new(s.gd, s.db, s.builds, s.items)
	var rng := RandomNumberGenerator.new()
	rng.seed = 99

	# 1. Structurally blocked target (vowed celibate) -> tie_add dao_lu MUST NOT commit, enqueue, or set married
	var blocked_npc: Dictionary = _add_person(s.db, {"name": "Bà Giữ Giới", "age": 30.0, "marital_status": "vowed", "attitude": 90})
	var ev_blocked := {
		"id": "test_dl_blocked",
		"kind": "story",
		"npc_id": str(blocked_npc.id),
		"choices": [
			{
				"label": "Bind Dao Companion",
				"always": [{"type": "tie_add", "npc": "event_npc", "kind": "dao_lu"}],
				"check": {"type": "none"},
				"success": {"effects": [], "text": ""},
				"failure": {"effects": [], "text": ""},
			}
		],
	}
	var q_before: int = TieTick.queued(s.db).size()
	var blk_res: Dictionary = resolver.resolve(s.player, s.sheet(), rng, ev_blocked, 0)
	assert_false(bool(blk_res.get("ok", true)), "structurally blocked NPC dao_lu choice is rejected")
	assert_true(bool(blk_res.get("blocked", false)), "structurally blocked NPC returns blocked outcome")
	assert_false(Ties.has_pin(s.db, s.player.id, str(blocked_npc.id), "dao_lu"), "structurally blocked NPC does not pin dao_lu tie")
	assert_eq(TieTick.queued(s.db).size(), q_before, "structurally blocked NPC does not enqueue dao_lu tie")
	assert_eq(str(blocked_npc.get("marital_status", "")), "vowed", "blocked NPC marital_status unchanged")

	# 2. Eligible adult single target in an authored story even at low attitude (20) -> commits atomically & syncs married
	var ok_npc: Dictionary = _add_person(s.db, {"name": "Lâm Thanh Tuyết", "age": 22.0, "marital_status": "single", "attitude": 20})
	var ev_ok := {
		"id": "test_dl_ok",
		"kind": "story",
		"npc_id": str(ok_npc.id),
		"choices": [
			{
				"label": "Bind Dao Companion",
				"always": [{"type": "tie_add", "npc": "event_npc", "kind": "dao_lu"}],
				"check": {"type": "none"},
				"success": {"effects": [], "text": ""},
				"failure": {"effects": [], "text": ""},
			}
		],
	}
	var ok_res: Dictionary = resolver.resolve(s.player, s.sheet(), rng, ev_ok, 0)
	assert_true(bool(ok_res.get("ok", false)), "authored story dao_lu resolves cleanly below close attitude")
	assert_true(
		Ties.has_pin(s.db, s.player.id, str(ok_npc.id), "dao_lu"),
		"eligible NPC commits dao_lu tie atomically in authored story even below close attitude"
	)
	assert_eq(str(ok_npc.get("marital_status", "")), "married", "event dao_lu syncs target marital_status = married")
	assert_eq(
		str(s.db.get_record("people", s.player.id).get("marital_status", "")),
		"married",
		"event dao_lu syncs player marital_status = married"
	)
	assert_eq(s.player.marital_status, "married", "event dao_lu syncs live player marital_status = married")
	s.shutdown()


# --- P3-19: Loc._render_swe_chronicle substitutes {fallback_actor} / {original_actor} -------------------------------


func test_p3_19_loc_render_swe_chronicle_substitutes_legacy_tokens() -> void:
	var gd: GameData = game_data()
	var loc := Loc.new(
		gd.file("l10n_config"), TranslationDomain.new(), Loc.DEFAULT_CATALOG_DIR, Loc.DEFAULT_OVERLAY_ROOT, gd
	)
	loc.set_locale("en")

	# Real overlay record containing `{fallback_actor}` (`SWE-c2-01-legacy`)
	var ev_overlay := {
		"text": "VI fallback",
		"data": {
			"id": "SWE-c2-01-legacy",
			"scripted_event_id": "swe_c2_01",
			"legacy": true,
			"fallback_actor_name": "Lâm Tố Tâm",
		},
	}
	var rendered_ov: String = loc.render_chronicle(ev_overlay)
	assert_true(rendered_ov.contains("Lâm Tố Tâm"), "overlay legacy text substitutes fallback_actor_name")
	assert_false(rendered_ov.contains("{fallback_actor}"), "no raw {fallback_actor} token leaks: %s" % rendered_ov)

	# Inline fallback with both `{fallback_actor}` and `{original_actor}` tokens
	var ev_inline := {
		"text": "Fallback VI",
		"data": {
			"id": "SWE-synthetic-nonexistent-legacy",
			"scripted_event_id": "swe_synthetic_nonexistent",
			"legacy": true,
			"fallback_actor_name": "Bạch Dạ Hành",
			"original_actor_name": "Hà Thính Tùng",
			"text_en": "{fallback_actor} fulfills the dying wish of {original_actor}.",
		},
	}
	var rendered_in: String = loc.render_chronicle(ev_inline)
	assert_eq(rendered_in, "Bạch Dạ Hành fulfills the dying wish of Hà Thính Tùng.")


# --- Bonus: CharacterWindow RECENT HISTORY renders authored world_history in EN -------------------------------------


func test_bonus_character_window_recent_history_localizes_world_history_in_en() -> void:
	var gd: GameData = game_data()
	var loc := Loc.new(
		gd.file("l10n_config"), TranslationDomain.new(), Loc.DEFAULT_CATALOG_DIR, Loc.DEFAULT_OVERLAY_ROOT, gd
	)
	loc.set_locale("en")
	var cw: CharacterWindow = auto_free(CharacterWindow.new())
	cw.loc = loc
	cw.gd = gd
	add_child(cw)

	var rendered_str: String = cw._format_recent_history_line("Thái Lê Tuyết trở thành trụ trì Lê Hoa Am.")
	assert_eq(
		rendered_str,
		"Thái Lê Tuyết becomes abbess of Lê Hoa Am.",
		"raw VI world_history string A109 resolves to EN overlay via Loc.render_chronicle"
	)

	var rendered_dict: String = cw._format_recent_history_line(
		{"data": {"id": "A109"}, "text": "Thái Lê Tuyết trở thành trụ trì Lê Hoa Am."}
	)
	assert_eq(
		rendered_dict,
		"Thái Lê Tuyết becomes abbess of Lê Hoa Am.",
		"event Dictionary entry resolves to EN overlay via Loc.render_chronicle"
	)
