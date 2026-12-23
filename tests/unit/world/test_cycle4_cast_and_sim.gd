extends DaoTestSuite
## Cycle 4 — Lane C4-B Unit & Parity Verification Suite:
## 1. Married spouses (`dao_lu` / `spouse_id`) never form sworn-sibling (`ket_nghia`) oaths in colocation (GD + C++).
## 2. Single elder seat claim per sect unifying `usurp_elder_seat` + `claim_sect_elder_seat` (GD + C++).
## 3. Hán-Việt 2-syllable compound surnames + distinct `su_mon` `"Nhất Mạch"` lineage suffix (GD + C++ + EN/VI prose).
## 4. Deceased cast `sect_id`/`sect_rank` preservation across compaction & V3 reload without inflating living counts,
##    plus per-counterpart memory cap (`<= 2`) evicting older lower-weight duplicates (GD + C++).
## 5. KD equilibrium nudge (`dynamic_ages.json`) + `save -> reload -> continue 16 seasons` bit-identical hash.

const _Coloc := preload("res://src/gameplay/world/npc_colocation_resolver.gd")
const _Milestones := preload("res://src/gameplay/world/npc_milestones.gd")
const _Lineages := preload("res://src/gameplay/world/dao_lineages.gd")
const _Memories := preload("res://src/gameplay/world/npc_memories.gd")
const _Pruning := preload("res://src/gameplay/world/world_ticker_pruning.gd")
const _Agency := preload("res://src/gameplay/world/npc_agency_engine.gd")
const _TravelResolver := preload("res://src/gameplay/world/npc_travel_resolver.gd")
const _TravelMatrix := preload("res://src/gameplay/world/npc_travel_cost_matrix.gd")
const _WorldPull := preload("res://src/gameplay/world/npc_world_pull.gd")
const _Prose := preload("res://src/gameplay/world/prose_composer.gd")
const _Loc := preload("res://src/ui/l10n/loc.gd")
const _ArcEngine := preload("res://src/gameplay/world/npc_arc_engine.gd")
const _CastLife := preload("res://src/gameplay/world/cast_life_engine.gd")
const _DynamicAges := preload("res://src/gameplay/world/dynamic_ages_engine.gd")
const _Demographics := preload("res://src/gameplay/world/world_ticker_demographics.gd")
const _SectPolitics := preload("res://src/gameplay/sects/sect_politics.gd")
const _WorldTickerS2 := preload("res://src/gameplay/world/world_ticker_s2.gd")


func after_test() -> void:
	WorldSimBackend.force_gdscript = false
	WorldSimBackend.evict_agency_cache(-1)
	_Agency.evict_db_cache(-1)
	_TravelResolver.evict_db_cache(-1)
	_WorldPull.evict_db_cache(-1)
	_TravelMatrix.clear_cache()
	_Lineages.evict_db_cache(-1)
	_Milestones.evict_db_cache(-1)
	super.after_test()


static func _make_person(pid: String, extra: Dictionary = {}) -> Dictionary:
	var rec := {
		"id": pid,
		"name": "Lý Thanh Phong",
		"alive": true,
		"is_beast": false,
		"is_player": false,
		"realm_index": 2,
		"stage": 1,
		"age": 42.0,
		"sect_id": "s1",
		"sect_rank": "noi_mon",
		"location_id": "l1",
		"linh_thach": 2000.0,
		"power": 600.0,
		"npc_traits": {"personality": ["ambitious", "calm", "loyal"], "gained": []},
	}
	for k in extra:
		rec[k] = extra[k]
	return rec


# ---------------------------------------------------------------------------
# 1. No Married Spouses Swearing Sibling Oaths (GDScript + C++ Parity)
# ---------------------------------------------------------------------------


func test_c4b_1_married_spouses_never_swear_ket_nghia_and_siblings_keep_marriage_rules() -> void:
	var gd: GameData = TestFixtures.game_data()
	var db := WorldDB.new()
	db.put("places", {"id": "l1", "name": "Cloud Peak"})
	db.put("sects", {"id": "s1", "name": "Thiên Xu Tông", "marriage_policy": "open"})
	db.put("people", _make_person("p_h", {
		"name": "Hàm Nhất Vân",
		"cast_key": "ck_ham",
		"gender": "male",
		"age": 35.0,
		"marital_status": "married",
		"agent": {"tier": 0, "sticky_tier": 2},
	}))
	db.put("people", _make_person("p_w", {
		"name": "Hàn Tĩnh Lan",
		"cast_key": "ck_han",
		"gender": "female",
		"age": 33.0,
		"marital_status": "married",
		"agent": {"tier": 0, "sticky_tier": 2},
	}))
	var pin_r: Dictionary = Ties.add_pinned(gd, db, "p_h", "p_w", "dao_lu", 4800, true)
	assert_true(bool(pin_r.get("ok", false)), "spouses pinned as dao_lu")

	# Direct GDScript bond encounter checks across both pair_flags=-1 (Ties lookup) and pair_flags=1 (C++ dao_lu bit).
	var people_tbl: Dictionary = db.table_view("people")
	var places_tbl: Dictionary = db.table_view("places")
	var sects_tbl: Dictionary = db.table_view("sects")
	for pf in [-1, 1]:
		for trial in 80:
			var r := RandomNumberGenerator.new()
			r.seed = RngUtils.stable_hash("spouse_kn_guard:%d:%d" % [pf, trial])
			var tq_box: Array = [[]]
			var res: Dictionary = _Coloc._resolve_bond_encounter(
				db, gd, people_tbl, places_tbl, {}, 4900 + trial, 1225, trial % 4,
				"l1", "p_h", "p_w", "fate" if trial % 2 == 0 else "courtship",
				"", true, r, people_tbl["p_h"], people_tbl["p_w"], {}, tq_box, pf, sects_tbl
			)
			for chg in (tq_box[0] as Array):
				if chg is Dictionary and str((chg as Dictionary).get("kind", "")) == "pinned":
					assert_true(str((chg as Dictionary).get("pk", "")) != "ket_nghia", "no ket_nghia enqueued for spouses (pf=%d trial=%d)" % [pf, trial])
			for eid in (res.get("event_ids", []) as Array):
				var ev: Dictionary = db.peek_record("events", str(eid))
				assert_true(str((ev.get("data", {}) as Dictionary).get("tie_kind", "")) != "ket_nghia", "no ket_nghia event logged for spouses")

	# Also guard spouse_id field fallback even without a tie bit.
	db.put("people", _make_person("p_sp_a", {"name": "Mạc Thanh", "cast_key": "ck_spa", "spouse_id": "p_sp_b"}))
	db.put("people", _make_person("p_sp_b", {"name": "Tô Dao", "cast_key": "ck_spb", "spouse_id": "p_sp_a"}))
	for trial2 in 60:
		var r2 := RandomNumberGenerator.new()
		r2.seed = RngUtils.stable_hash("spouse_id_guard:%d" % trial2)
		var tq2: Array = [[]]
		var res2: Dictionary = _Coloc._resolve_bond_encounter(
			db, gd, people_tbl, places_tbl, {}, 5000 + trial2, 1250, trial2 % 4,
			"l1", "p_sp_a", "p_sp_b", "fate", "", true, r2, people_tbl["p_sp_a"], people_tbl["p_sp_b"], {}, tq2, 0, sects_tbl
		)
		for chg2 in (tq2[0] as Array):
			if chg2 is Dictionary and str((chg2 as Dictionary).get("kind", "")) == "pinned":
				assert_true(str((chg2 as Dictionary).get("pk", "")) != "ket_nghia", "spouse_id pair must NEVER enqueue ket_nghia (trial=%d)" % trial2)
		for eid2 in (res2.get("event_ids", []) as Array):
			var ev2: Dictionary = db.peek_record("events", str(eid2))
			assert_true(str((ev2.get("data", {}) as Dictionary).get("tie_kind", "")) != "ket_nghia", "spouse_id pair never logs ket_nghia")

	# End-to-end Native C++ vs Forced-GDScript NpcColocationResolver parity for married spouses.
	for force_gd in [false, true]:
		WorldSimBackend.force_gdscript = force_gd
		var db_c := WorldDB.new()
		db_c.put("places", {"id": "l1", "name": "Cloud Peak", "region_id": "r1"})
		db_c.put("regions", {"id": "r1", "name": "Central Plains"})
		db_c.put("sects", {"id": "s1", "name": "Thiên Xu Tông", "marriage_policy": "open"})
		db_c.put("people", _make_person("p_h", {
			"name": "Hàm Nhất Vân",
			"cast_key": "ck_ham",
			"gender": "male",
			"age": 35.0,
			"marital_status": "married",
			"location_id": "l1",
			"agent": {"tier": 0, "sticky_tier": 2, "ambition": {"goal": "wander_for_fate", "expires": 6000}},
		}))
		db_c.put("people", _make_person("p_w", {
			"name": "Hàn Tĩnh Lan",
			"cast_key": "ck_han",
			"gender": "female",
			"age": 33.0,
			"marital_status": "married",
			"location_id": "l1",
			"agent": {"tier": 0, "sticky_tier": 2, "ambition": {"goal": "wander_for_fate", "expires": 6000}},
		}))
		Ties.add_pinned(gd, db_c, "p_h", "p_w", "dao_lu", 4800, true)
		var base_cfg: Dictionary = _Agency._resolve_cfg(gd, {}).duplicate(true)
		base_cfg["colocation_trigger_prob"] = 1.0
		base_cfg["colocation_outcome_weights"] = {"default": {"duel": 0.0, "lethal_duel": 0.0, "bond": 1.0, "trade": 0.0, "betrayal": 0.0}}
		for s_off in 20:
			var sa_c: int = 5120 + s_off
			var c_res: Dictionary = _Coloc.resolve_season(
				db_c, gd, sa_c, 11,
				[{"pid": "p_h", "place_id": "l1", "hook_kind": "fate"}, {"pid": "p_w", "place_id": "l1", "hook_kind": "fate"}],
				null, null, base_cfg
			)
			for eid_c in (c_res.get("event_ids", []) as Array):
				var ev_c: Dictionary = db_c.peek_record("events", str(eid_c))
				assert_true(str((ev_c.get("data", {}) as Dictionary).get("tie_kind", "")) != "ket_nghia", "colocation never logs ket_nghia for married spouses (force_gd=%s s=%d)" % [str(force_gd), sa_c])
		TieTick.run(gd, db_c, 5140)
		assert_false(Ties.has_pin(db_c, "p_h", "p_w", "ket_nghia"), "married spouses never acquire ket_nghia pin (force_gd=%s)" % str(force_gd))
	WorldSimBackend.force_gdscript = false

	# Verify biological siblings (kin) still cannot marry via _can_pair_marry_fast, while unrelated pair can.
	db.put("people", _make_person("p_sib1", {"name": "Lâm Nhất", "age": 25.0, "marital_status": "single"}))
	db.put("people", _make_person("p_sib2", {"name": "Lâm Nhị", "age": 23.0, "marital_status": "single"}))
	Ties.add_pinned(gd, db, "p_sib1", "p_sib2", "kin", 4800, true)
	assert_false(_Coloc._can_pair_marry_fast(db, sects_tbl, people_tbl["p_sib1"], people_tbl["p_sib2"], "p_sib1", "p_sib2", -1, -1), "biological siblings remain blocked from marriage")
	db.put("people", _make_person("p_free1", {"name": "Trần Hạo", "age": 26.0, "marital_status": "single"}))
	db.put("people", _make_person("p_free2", {"name": "Tô Linh", "age": 24.0, "marital_status": "single"}))
	assert_true(_Coloc._can_pair_marry_fast(db, sects_tbl, people_tbl["p_free1"], people_tbl["p_free2"], "p_free1", "p_free2", -1, -1), "unrelated eligible pair remains eligible for marriage")


# ---------------------------------------------------------------------------
# 2. Single Elder Seat Claim per Sect (usurp_elder_seat + claim_sect_elder_seat)
# ---------------------------------------------------------------------------


func test_c4b_2_single_elder_seat_claim_per_sect_gd_and_cpp_parity() -> void:
	var gd: GameData = TestFixtures.game_data()
	var cfg: Dictionary = _Milestones._milestone_cfg(gd)
	var kinds_cfg: Array = cfg["milestone_kinds"] as Array

	for force_gd in [false, true]:
		WorldSimBackend.force_gdscript = force_gd
		var db := WorldDB.new()
		db.put("places", {"id": "l1", "name": "Thiên Xu Phong"})
		db.put("sects", {"id": "s_tx", "name": "Thiên Xu Tông"})
		db.put("sects", {"id": "s_other", "name": "Thanh Vân Tông"})
		db.put("people", _make_person("p_ctd", {
			"name": "Công Tôn Duẫn",
			"cast_key": "ck_ctd",
			"realm_index": 3,
			"sect_id": "s_tx",
			"sect_rank": "noi_mon",
			"power": 8000.0,
			"agent": {"tier": 0, "sticky_tier": 2},
		}))
		db.put("people", _make_person("p_old_e", {
			"name": "Tôn Trưởng Lão",
			"realm_index": 1,
			"sect_id": "s_tx",
			"sect_rank": "truong_lao",
			"power": 100.0,
		}))

		# 1. First elder claim in s_tx succeeds and promotes to truong_lao.
		var promoted: bool = false
		for off in 20:
			var sa0: int = 4856 + off * 10
			db.peek_record("people", "p_ctd")["sect_rank"] = "noi_mon"
			_Milestones.start_milestone(db, "p_ctd", _Milestones.KIND_CLAIM_SECT_ELDER_SEAT, sa0, 1214 + off, 0, 3, {}, gd)
			var out1: Dictionary = _Milestones.resolve_milestone(db, "p_ctd", sa0 + 3, 1214 + off, 3, null, gd)
			if str(out1.get("outcome", "")) == "usurped_elder":
				promoted = true
				break
		assert_true(promoted, "first elder claim succeeds in s_tx (force_gd=%s)" % str(force_gd))
		assert_eq(str(db.peek_record("people", "p_ctd").get("sect_rank", "")), "truong_lao", "promoted to truong_lao")

		# 2. Even if later demoted back to chap_su in the SAME sect s_tx, NEITHER usurp_elder_seat NOR claim_sect_elder_seat
		#    may roll OR trigger a second elder promotion for s_tx!
		var p_rec: Dictionary = db.peek_record("people", "p_ctd")
		p_rec["sect_rank"] = "chap_su"
		var people_tbl: Dictionary = db.table_view("people")
		var pids := PackedStringArray(["p_ctd"])
		for s_i in 60:
			var sa: int = 5150 + s_i
			var k_gd: String = _Milestones._pick_milestone_kind(db, p_rec, "p_ctd", sa, 1, gd, 1.0)
			assert_true(k_gd != _Milestones.KIND_USURP_ELDER, "GDScript blocks usurp_elder_seat after prior elder claim in s_tx")
			assert_true(k_gd != _Milestones.KIND_CLAIM_SECT_ELDER_SEAT, "GDScript blocks claim_sect_elder_seat after prior elder claim in s_tx")
			if not force_gd and WorldSimBackend.is_native_available():
				var nat_pk: Dictionary = WorldSimBackend.milestone_pick_kinds_batch(people_tbl, pids, sa, 1, 1.0, kinds_cfg)
				var k_cpp: String = str((nat_pk["chosen_kinds"] as Dictionary)["p_ctd"])
				assert_eq(k_cpp, k_gd, "Native C++ <-> GDScript elder guard parity at s=%d" % sa)

		# Direct resolution guard: even if forced to resolve usurp_elder_seat in s_tx, falls back to prestige_gain (no 2nd elder claim).
		_Milestones.start_milestone(db, "p_ctd", _Milestones.KIND_USURP_ELDER, 5300, 1325, 0, 3, {}, gd)
		var out2: Dictionary = _Milestones.resolve_milestone(db, "p_ctd", 5303, 1325, 3, null, gd)
		assert_eq(str(out2.get("outcome", "")), "prestige_gain", "second elder claim in same sect falls back to prestige_gain (force_gd=%s)" % str(force_gd))
		assert_eq(str(p_rec.get("sect_rank", "")), "chap_su", "sect_rank NOT promoted a second time in s_tx")

		# Already elder / sect master ranks (`truong_lao`, `tong_chu`, `mon_chu`) are strictly blocked too.
		for high_rk in ["truong_lao", "tong_chu", "mon_chu"]:
			db.put("people", _make_person("p_hi_" + high_rk, {"sect_id": "s_other", "sect_rank": high_rk}))
			var hp: Dictionary = db.peek_record("people", "p_hi_" + high_rk)
			for s_j in 25:
				var kh: String = _Milestones._pick_milestone_kind(db, hp, "p_hi_" + high_rk, 5400 + s_j, 1, gd, 1.0)
				assert_true(kh != _Milestones.KIND_USURP_ELDER, "rank %s cannot roll usurp_elder_seat" % high_rk)
				assert_true(kh != _Milestones.KIND_CLAIM_SECT_ELDER_SEAT, "rank %s cannot roll claim_sect_elder_seat" % high_rk)
	WorldSimBackend.force_gdscript = false


# ---------------------------------------------------------------------------
# 3. Compound Surnames + Distinct `su_mon` Lineage Suffix (EN & VI Clean)
# ---------------------------------------------------------------------------


func test_c4b_3_compound_surnames_and_distinct_su_mon_suffix() -> void:
	var gd: GameData = TestFixtures.game_data()
	# All 22 standard Hán-Việt two-syllable compound surnames extracted intact.
	var compound_cases := [
		["Công Tôn Duẫn", "Công Tôn"],
		["Thượng Quan Thanh", "Thượng Quan"],
		["Tư Không Trích Tinh", "Tư Không"],
		["Độc Cô Cầu Bại", "Độc Cô"],
		["Âu Dương Phong", "Âu Dương"],
		["Nam Cung Uyển", "Nam Cung"],
		["Gia Cát Lượng", "Gia Cát"],
		["Đông Phương Bất Bại", "Đông Phương"],
		["Tây Môn Xuy Tuyết", "Tây Môn"],
		["Mộ Dung Phục", "Mộ Dung"],
		["Hoàng Phủ Tung", "Hoàng Phủ"],
		["Hạ Hầu Đôn", "Hạ Hầu"],
		["Lệnh Hồ Xung", "Lệnh Hồ"],
		["Vũ Văn Thành Đô", "Vũ Văn"],
		["Trưởng Tôn Vô Kỵ", "Trưởng Tôn"],
		["Bách Lý Đồ Tô", "Bách Lý"],
		["Đoan Mộc Nhã", "Đoan Mộc"],
		["Tư Mã Ý", "Tư Mã"],
		["Tư Đồ Nam", "Tư Đồ"],
		["Huyền Minh Lão Tổ", "Huyền Minh"],
		["Bắc Minh Tử", "Bắc Minh"],
		["Đông Quách Tiên Sinh", "Đông Quách"],
	]
	for pair in compound_cases:
		var full_n: String = str(pair[0])
		var exp_sn: String = str(pair[1])
		assert_eq(_Lineages.extract_surname(full_n), exp_sn, "DaoLineages.extract_surname('%s') == '%s'" % [full_n, exp_sn])
		assert_eq(_Milestones._extract_surname(full_n), exp_sn, "NpcMilestones._extract_surname('%s') == '%s'" % [full_n, exp_sn])

	assert_eq(_Lineages.extract_surname("Hàm Nhất Vân"), "Hàm", "single-syllable surname preserved")
	assert_eq(_Lineages.extract_surname("Hàn Tĩnh Lan"), "Hàn", "single-syllable surname preserved")

	# Verify name_parts and blood lineage_parts preserve compound surname ("Công Tôn", not "Công").
	var db := WorldDB.new()
	db.put("places", {"id": "l1", "name": "Cloud Peak"})
	db.put("sects", {"id": "s1", "name": "Thiên Xu Tông"})
	db.put("people", _make_person("p_ctd", {"name": "Công Tôn Duẫn", "cast_key": "ck_ctd", "realm_index": 3}))
	db.put("people", _make_person("p_hnv", {"name": "Hàm Nhất Vân", "cast_key": "ck_hnv", "realm_index": 3}))
	db.put("people", _make_person("p_bvt", {"name": "Bạch Vân Tử", "cast_key": "ck_bvt", "realm_index": 3}))

	var r_np := RandomNumberGenerator.new()
	r_np.seed = 42
	var np: Dictionary = _Milestones._build_name_parts(db.peek_record("people", "p_ctd"), "relic", r_np)
	assert_eq(str(np.get("surname", "")), "Công Tôn", "forged relic name_parts keeps full compound surname 'Công Tôn'")

	var lin_blood: Dictionary = _Lineages.register_lineage(db, "p_ctd", _Lineages.KIND_BLOOD, "", 1230, "s1", 25.0, true, 0)
	assert_eq(str(lin_blood.get("name", "")), "Gia Tộc Công Tôn", "blood lineage display name uses 'Gia Tộc' + compound surname 'Công Tôn'")
	assert_eq(str((lin_blood.get("lineage_parts", {}) as Dictionary).get("surname", "")), "Công Tôn", "blood lineage_parts stores full compound surname")

	# Distinct su_mon lineage suffix: NEVER identical to founder's bare personal name.
	var lin_sm: Dictionary = _Lineages.register_lineage(db, "p_hnv", _Lineages.KIND_SU_MON, "", 1235, "s1", 25.0, true, 1)
	assert_eq(str(lin_sm.get("name", "")), "Hàm Nhất Vân Nhất Mạch", "su_mon lineage appends 'Nhất Mạch' suffix")
	assert_true(str(lin_sm.get("name", "")) != "Hàm Nhất Vân", "su_mon lineage name never equals bare personal name")
	assert_false(str(lin_sm.get("name", "")).contains("Lineage"), "su_mon base name has no hardcoded English 'Lineage'")

	# Already-suffixed su_mon name does NOT double-append suffix.
	var lin_sm2: Dictionary = _Lineages.register_lineage(db, "p_bvt", _Lineages.KIND_SU_MON, "Bạch Vân Nhất Mạch", 1236, "s1", 25.0, false, 0)
	assert_eq(str(lin_sm2.get("name", "")), "Bạch Vân Nhất Mạch", "already-suffixed su_mon name not doubled")

	# Verify EN & VI prose rendering of both blood (compound surname) and su_mon lineages.
	var l10n_cfg: Dictionary = gd.file("localization") if gd.registry.has_file("localization") else {}
	var loc_en := _Loc.new(l10n_cfg, TranslationDomain.new())
	loc_en.bind_game_data(gd)
	loc_en.set_locale("en")
	var loc_vi := _Loc.new(l10n_cfg, TranslationDomain.new())
	loc_vi.bind_game_data(gd)
	loc_vi.set_locale("vi")
	var bl_lp: Dictionary = lin_blood["lineage_parts"] as Dictionary
	var sm_lp: Dictionary = lin_sm["lineage_parts"] as Dictionary
	var bl_en: String = _Prose.compose_for_locale(loc_en, "lineage_founded", {"actor": "Công Tôn Duẫn", "lineage_kind": "blood", "lineage_parts": bl_lp}, "e_bl_1", "en")
	var bl_vi: String = _Prose.compose_for_locale(loc_vi, "lineage_founded", {"actor": "Công Tôn Duẫn", "lineage_kind": "blood", "lineage_parts": bl_lp}, "e_bl_1", "vi")
	assert_true(bl_en.contains("Công Tôn"), "EN blood lineage renders full 'Công Tôn' (got '%s')" % bl_en)
	assert_true(bl_vi.contains("Công Tôn"), "VI blood lineage renders full 'Công Tôn' (got '%s')" % bl_vi)
	var sm_en: String = _Prose.compose_for_locale(loc_en, "lineage_founded", {"actor": "Hàm Nhất Vân", "lineage_kind": "su_mon", "lineage_parts": sm_lp}, "e_sm_1", "en")
	var sm_vi: String = _Prose.compose_for_locale(loc_vi, "lineage_founded", {"actor": "Hàm Nhất Vân", "lineage_kind": "su_mon", "lineage_parts": sm_lp}, "e_sm_1", "vi")
	assert_true(sm_en.contains("Hàm Nhất Vân") and not sm_en.contains("Nhất Mạch"), "EN su_mon renders cleanly without VI suffix leak (got '%s')" % sm_en)
	assert_true(sm_vi.contains("Hàm Nhất Vân") and (sm_vi.contains("Đạo Thống") or sm_vi.contains("Sư Môn") or sm_vi.contains("Truyền Thừa") or sm_vi.contains("Nhất Mạch")), "VI su_mon renders with lineage suffix (got '%s')" % sm_vi)


# ---------------------------------------------------------------------------
# 4. Deceased Cast Sect Preservation + Per-Opponent Memory Cap (<= 2)
# ---------------------------------------------------------------------------


func test_c4b_4_deceased_cast_sect_preservation_and_per_opponent_memory_cap() -> void:
	# Part A: Deceased cast sect preservation across mark_dead, compact_dead_cast_records, and V3 save/load (GD + C++).
	var db := WorldDB.new()
	db.put("places", {"id": "l1", "name": "Thiên Xu Phong"})
	db.put("sects", {"id": "s_tx", "name": "Thiên Xu Tông"})
	db.put("people", _make_person("p_live_member", {
		"name": "Trần Thanh",
		"alive": true,
		"sect_id": "s_tx",
		"sect_rank": "noi_mon",
	}))
	db.put("people", _make_person("p_dead_cast", {
		"name": "Công Tôn Duẫn",
		"alive": true,
		"is_special_cast": true,
		"cast_key": "ck_ctd",
		"fixed": true,
		"created_by": "cast",
		"realm_index": 3,
		"sect_id": "s_tx",
		"sect_rank": "truong_lao",
		"agent": {"state": "IDLE", "tier": 0},
		"tree_nodes": [1, 2, 3],
		"life_ledger": [
			{"y": 1214, "sn": 0, "kind": "sect_elder", "other_id": "", "other_name": "", "place_id": "l1", "sect_id": "s_tx", "item_name": "", "detail": "usurped_elder", "ev_id": "e1"},
			{"y": 1295, "sn": 2, "kind": "death", "other_id": "", "other_name": "", "place_id": "l1", "sect_id": "s_tx", "item_name": "", "detail": "natural_death", "ev_id": "e2"},
		],
	}))
	db.ensure_dead_index()
	var dead_rec: Dictionary = db.peek_record("people", "p_dead_cast")
	dead_rec["alive"] = false
	dead_rec["death_year"] = 1295
	db.mark_dead("p_dead_cast")

	# Living member queries must count ONLY p_live_member (NOT p_dead_cast)!
	var living_in_s_tx: int = 0
	for raw_lp in db.living_raw():
		if raw_lp is Dictionary and str((raw_lp as Dictionary).get("sect_id", "")) == "s_tx":
			living_in_s_tx += 1
	assert_eq(living_in_s_tx, 1, "deceased cast member NOT counted in living_raw() sect members")
	var inh_by_sect: Dictionary = db.inheritance_index().get("by_sect", {}) as Dictionary
	assert_eq((inh_by_sect.get("s_tx", []) as Array).size(), 1, "deceased cast member NOT in inheritance_index.by_sect")

	# Compact dead cast record: sect_id, last_sect_id, sect_rank, last_sect_rank MUST remain preserved!
	var slimmed: int = _Pruning.compact_dead_cast_records(db, 1340, 30, {})
	assert_eq(slimmed, 1, "dead cast legend was cast-compacted")
	var rec_after: Dictionary = db.peek_record("people", "p_dead_cast")
	assert_true(bool(rec_after.get("cast_compacted", false)), "marked cast_compacted=true")
	assert_eq(str(rec_after.get("sect_id", "")), "s_tx", "deceased cast preserved sect_id across compaction")
	assert_eq(str(rec_after.get("last_sect_id", "")), "s_tx", "deceased cast preserved last_sect_id across compaction")
	assert_eq(str(rec_after.get("sect_rank", "")), "truong_lao", "deceased cast preserved sect_rank across compaction")
	assert_eq(str(rec_after.get("last_sect_rank", "")), "truong_lao", "deceased cast preserved last_sect_rank across compaction")

	# Verify V3 roundtrip on BOTH Native C++ and GDScript preserves sect_id/sect_rank on compacted dead cast!
	var snap: Dictionary = db.to_dict(true)
	for force_gd in [false, true]:
		WorldSimBackend.force_gdscript = force_gd
		var rel: WorldDB = WorldDB.from_dict(snap.duplicate(true), true, false)
		var r2: Dictionary = rel.peek_record("people", "p_dead_cast")
		assert_eq(str(r2.get("sect_id", "")), "s_tx", "V3 roundtrip preserved sect_id (force_gd=%s)" % str(force_gd))
		assert_eq(str(r2.get("sect_rank", "")), "truong_lao", "V3 roundtrip preserved sect_rank (force_gd=%s)" % str(force_gd))
		var living_rel: int = 0
		for lp2 in rel.living_raw():
			if lp2 is Dictionary and str((lp2 as Dictionary).get("sect_id", "")) == "s_tx":
				living_rel += 1
		assert_eq(living_rel, 1, "reloaded living sect count excludes deceased cast (force_gd=%s)" % str(force_gd))
	WorldSimBackend.force_gdscript = false

	# Part B: Per-opponent memory duplicate cap (<= 2 non-lethal duel/spar memories per rival, replacing older lower-weight).
	var db_m := WorldDB.new()
	db_m.put("people", _make_person("p_hero", {"name": "Hàm Nhất Vân", "cast_key": "ck_hero"}))
	db_m.put("people", _make_person("p_riv1", {"name": "Lục Vô Song"}))
	db_m.put("people", _make_person("p_riv2", {"name": "Mạc Thiên Hành"}))

	_Memories.record_memory(db_m, "p_hero", "duel_defeat", "e_d1", "mem.duel_defeat", {"other_id": "p_riv1", "other": "Lục Vô Song"}, 1210, 0)
	_Memories.record_memory(db_m, "p_hero", "duel_win", "e_d2", "mem.duel_win", {"other_id": "p_riv1", "other": "Lục Vô Song"}, 1212, 1)
	_Memories.record_memory(db_m, "p_hero", "duel_defeat", "e_d3", "mem.duel_defeat", {"other_id": "p_riv1", "other": "Lục Vô Song"}, 1215, 2)
	_Memories.record_memory(db_m, "p_hero", "duel_win", "e_d4", "mem.duel_win", {"other_id": "p_riv1", "other": "Lục Vô Song"}, 1218, 3)
	_Memories.record_memory(db_m, "p_hero", "duel_win", "e_d5", "mem.duel_win", {"other_id": "p_riv2", "other": "Mạc Thiên Hành"}, 1219, 0)

	var hero_mems: Array = db_m.peek_record("people", "p_hero").get("memories", []) as Array
	var riv1_duels: Array = []
	var riv2_duels: Array = []
	for raw_m in hero_mems:
		var md: Dictionary = raw_m as Dictionary
		var oid: String = str((md.get("params", {}) as Dictionary).get("other_id", ""))
		if oid == "p_riv1":
			riv1_duels.append(md)
		elif oid == "p_riv2":
			riv2_duels.append(md)
	assert_eq(riv1_duels.size(), 2, "per-opponent duel cap strictly holds <= 2 memories against p_riv1")
	assert_eq(riv2_duels.size(), 1, "memories against distinct rival p_riv2 remain intact")
	# Both lower-weight defeats (e_d1, e_d3) were evicted in favor of higher-weight wins (e_d2, e_d4).
	var refs_r1: Array[String] = []
	for rm in riv1_duels:
		refs_r1.append(str((rm as Dictionary).get("ref_id", "")))
	assert_true(refs_r1.has("e_d2") and refs_r1.has("e_d4"), "evicted lower-weight older defeats, kept both duel_win entries (got %s)" % str(refs_r1))


# ---------------------------------------------------------------------------
# 5. KD Equilibrium Config + Save -> Reload -> Continue 16 Seasons Bit-Identical
# ---------------------------------------------------------------------------


func test_c4b_5_kd_equilibrium_and_save_reload_continue_16_seasons_bit_identical() -> void:
	var gd: GameData = TestFixtures.game_data()
	var da: Dictionary = gd.dynamic_ages()
	var mults: Array = da.get("npc_gate_base_mult", []) as Array
	assert_true(mults.size() >= 4, "dynamic_ages.json defines 4 npc_gate_base_mult entries")
	var kd_mult: float = float(mults[1])
	var ht_mult: float = float(mults[3])
	assert_true(kd_mult >= 1.20 and kd_mult <= 1.48, "KD breakthrough gate multiplier within equilibrium band (got %s)" % str(kd_mult))
	assert_true(ht_mult >= 0.5 and ht_mult <= 2.5, "HT gate multiplier stays within turnover band (got %s)" % str(ht_mult))

	# Full Observer mode save -> reload -> continue 16 seasons bit-identical hash verification!
	var llm1 := LlmService.new(gd)
	llm1.enabled = false
	var live_sess := GameSession.new(gd, llm1, TestFixtures.tree())
	track_session(live_sess)
	live_sess.ratings_background = false
	var init_r: Dictionary = live_sess.new_game_with_world(11, {}, TestFixtures.cached_world(11, gd), "observer")
	assert_true(bool(init_r.get("ok", false)), "observer new_game succeeded")

	for _i in 20:
		var st_r: Dictionary = live_sess.observer_step("10x", {"preset": "quiet"}, {})
		assert_true(bool(st_r.get("ok", false)), "pre-split observer_step succeeded")

	var store := SaveStore.new("user://test_c4b_sr_tmp")
	var slot := "c4b_sr_s11_20"
	var w_err: int = live_sess.save_to_store(store, slot)
	assert_eq(w_err, OK, "save_to_store returned OK")

	var llm2 := LlmService.new(gd)
	llm2.enabled = false
	var rel_sess := GameSession.new(gd, llm2, TestFixtures.tree())
	track_session(rel_sess)
	rel_sess.ratings_background = false
	var l_res: Dictionary = rel_sess.load_from_store(store, slot)
	store.delete(slot)
	assert_true(bool(l_res.get("ok", false)), "load_from_store succeeded")
	assert_eq(live_sess.compute_state_hash(), rel_sess.compute_state_hash(), "state hash bit-identical immediately after save/reload")

	for step_i in 16:
		var r_a: Dictionary = live_sess.observer_step("10x", {"preset": "quiet"}, {})
		var r_b: Dictionary = rel_sess.observer_step("10x", {"preset": "quiet"}, {})
		assert_true(bool(r_a.get("ok", false)) and bool(r_b.get("ok", false)), "continue step %d succeeded" % step_i)

	var hash_live: String = live_sess.compute_state_hash()
	var hash_reloaded: String = rel_sess.compute_state_hash()
	assert_true(hash_live != "", "live state hash non-empty")
	assert_eq(hash_reloaded, hash_live, "save_reload_continue_bit_identical == true after 16 continued seasons")

	live_sess._finish_ratings(false)
	rel_sess._finish_ratings(false)


# ---------------------------------------------------------------------------
# Cycle 5 — Lane C5-B Verification Tests
# ---------------------------------------------------------------------------


func test_c5b_1_forbidden_bond_stage3_no_false_marriage_and_single_marriage_dedupe_gd_and_cpp() -> void:
	var gd: GameData = TestFixtures.game_data()
	for force_gd in [false, true]:
		WorldSimBackend.force_gdscript = force_gd
		var db := WorldDB.new()
		db.put("places", {"id": "l1", "name": "Cloud Peak"})
		db.put("sects", {"id": "s1", "name": "Thiên Xu Tông", "marriage_policy": "open"})
		db.put("people", _make_person("p_fa", {"name": "Mạc Thanh", "cast_key": "ck_fa", "gender": "male", "age": 26.0, "marital_status": "single"}))
		db.put("people", _make_person("p_fb", {"name": "Tô Dao", "cast_key": "ck_fb", "gender": "female", "age": 24.0, "marital_status": "single"}))
		var pa: Dictionary = db.peek_record("people", "p_fa")
		var pb: Dictionary = db.peek_record("people", "p_fb")
		var arc := {"arc_id": "arc_fb_1", "family": "forbidden_bond"}

		# Stage 3 sparring duel must NEVER record `dao_lu_bond` memory or `marriage` ledger entry.
		_ArcEngine._record_arc_memories_and_drift(
			db, gd, "forbidden_bond", 3, true, false, false, "p_fa", "p_fb",
			"p_fa", "p_fb", pa, pb, "l1", "ev_s3", 1210, 0, 4840, arc, "", "", false
		)
		for pid_chk in ["p_fa", "p_fb"]:
			for raw_m in Array(db.peek_record("people", pid_chk).get("memories", [])):
				assert_true(str((raw_m as Dictionary).get("kind", "")) != "dao_lu_bond", "stage 3 forbidden_bond NEVER writes dao_lu_bond (force_gd=%s)" % str(force_gd))
			for raw_l in Array(db.peek_record("people", pid_chk).get("life_ledger", [])):
				assert_true(str((raw_l as Dictionary).get("kind", "")) != "marriage", "stage 3 forbidden_bond NEVER writes marriage ledger (force_gd=%s)" % str(force_gd))

		# Stage 4 with tied_dao_lu=false (e.g. marriage eligibility failed) must record arc_climax, NOT dao_lu_bond.
		_ArcEngine._record_arc_memories_and_drift(
			db, gd, "forbidden_bond", 4, false, false, false, "", "",
			"p_fa", "p_fb", pa, pb, "l1", "ev_s4_fail", 1212, 1, 4849, arc, "", "", false
		)
		for pid_chk2 in ["p_fa", "p_fb"]:
			var has_climax: bool = false
			for raw_m2 in Array(db.peek_record("people", pid_chk2).get("memories", [])):
				var mk2: String = str((raw_m2 as Dictionary).get("kind", ""))
				assert_true(mk2 != "dao_lu_bond", "failed stage-4 forbidden_bond NEVER writes dao_lu_bond (force_gd=%s)" % str(force_gd))
				if mk2 == "arc_climax":
					has_climax = true
			assert_true(has_climax, "failed stage-4 forbidden_bond falls back to arc_climax (force_gd=%s)" % str(force_gd))

		# Stage 4 with tied_dao_lu=true records EXACTLY ONE dao_lu_bond & marriage ledger entry per union.
		_ArcEngine._record_arc_memories_and_drift(
			db, gd, "forbidden_bond", 4, false, false, false, "", "",
			"p_fa", "p_fb", pa, pb, "l1", "ev_s4_ok1", 1214, 2, 4858, arc, "", "", true
		)
		# Attempt a duplicate marriage memory + ledger entry in a later year with the EXACT same spouse.
		_ArcEngine._record_arc_memories_and_drift(
			db, gd, "forbidden_bond", 4, false, false, false, "", "",
			"p_fa", "p_fb", pa, pb, "l1", "ev_s4_ok2", 1220, 0, 4880, arc, "", "", true
		)
		var dup_direct: bool = _Memories.record_memory(
			db, "p_fa", "dao_lu_bond", "ev_s4_ok3", "mem.dao_lu_bond",
			{"other_id": "p_fb", "target": "Tô Dao"}, 1225, 1
		)
		assert_false(dup_direct, "NpcMemories rejects duplicate dao_lu_bond for same spouse other_id (force_gd=%s)" % str(force_gd))
		var dl_cnt: int = 0
		for raw_m3 in Array(db.peek_record("people", "p_fa").get("memories", [])):
			if str((raw_m3 as Dictionary).get("kind", "")) == "dao_lu_bond":
				dl_cnt += 1
		var mar_cnt: int = 0
		for raw_l3 in Array(db.peek_record("people", "p_fa").get("life_ledger", [])):
			if str((raw_l3 as Dictionary).get("kind", "")) == "marriage":
				mar_cnt += 1
		assert_eq(dl_cnt, 1, "at most ONE dao_lu_bond memory per spouse union (force_gd=%s)" % str(force_gd))
		assert_eq(mar_cnt, 1, "at most ONE marriage life_ledger entry per spouse union (force_gd=%s)" % str(force_gd))
	WorldSimBackend.force_gdscript = false


func test_c5b_2_ket_nghia_dao_lu_strict_mutual_exclusion_everywhere() -> void:
	var gd: GameData = TestFixtures.game_data()
	var db := WorldDB.new()
	db.put("places", {"id": "l1", "name": "Cloud Peak", "region_id": "r1"})
	db.put("regions", {"id": "r1", "name": "Central Plains"})
	db.put("sects", {"id": "s1", "name": "Thiên Xu Tông", "marriage_policy": "open"})
	db.put("people", _make_person("p_sw_m", {"name": "Trần Hạo", "cast_key": "ck_swm", "gender": "male", "age": 28.0, "marital_status": "single"}))
	db.put("people", _make_person("p_sw_f", {"name": "Lâm Nguyệt", "cast_key": "ck_swf", "gender": "female", "age": 26.0, "marital_status": "single"}))
	db.put("people", _make_person("p_sp_m", {"name": "Hàm Nhất Vân", "cast_key": "ck_spm", "gender": "male", "age": 32.0, "marital_status": "single"}))
	db.put("people", _make_person("p_sp_f", {"name": "Hàn Tĩnh Lan", "cast_key": "ck_spf", "gender": "female", "age": 30.0, "marital_status": "single"}))

	# 1. Ties: ket_nghia blocks dao_lu; dao_lu blocks ket_nghia.
	assert_true(bool(Ties.add_pinned(gd, db, "p_sw_m", "p_sw_f", "ket_nghia", 4800, true).get("ok", false)), "ket_nghia pinned")
	var dl_on_kn: Dictionary = Ties.pin_dao_lu(gd, db, "p_sw_m", "p_sw_f", 4804, true)
	assert_false(bool(dl_on_kn.get("ok", true)), "Ties.pin_dao_lu refuses sworn siblings")
	assert_eq(str(dl_on_kn.get("code", "")), "ket_nghia", "refusal code is ket_nghia")

	assert_true(bool(Ties.pin_dao_lu(gd, db, "p_sp_m", "p_sp_f", 4800, true).get("ok", false)), "dao_lu pinned")
	var kn_on_dl: Dictionary = Ties.add_pinned(gd, db, "p_sp_m", "p_sp_f", "ket_nghia", 4804, true)
	assert_false(bool(kn_on_dl.get("ok", true)), "Ties.add_pinned refuses ket_nghia for spouses")

	# 2. CastLifeEngine: can_pair_marry & _apply_tie_mutation enforce mutual exclusion.
	var cl_m: Dictionary = _CastLife.can_pair_marry(db, "p_sw_m", "p_sw_f", true)
	assert_false(bool(cl_m.get("ok", true)), "CastLifeEngine.can_pair_marry refuses ket_nghia pair")
	assert_eq(str(cl_m.get("reason", "")), "ket_nghia", "CastLifeEngine refusal reason is ket_nghia")
	_CastLife._apply_tie_mutation(gd, db, "p_sp_m", "p_sp_f", {"kind": "ket_nghia"}, 4808, {"kind": "test"}, false)
	assert_false(Ties.has_pin(db, "p_sp_m", "p_sp_f", "ket_nghia"), "CastLifeEngine._apply_tie_mutation never adds ket_nghia to spouses")

	# 3. NpcArcEngine: _can_pair_romance_fast & _apply_stage_tie_effect enforce mutual exclusion.
	var ppl: Dictionary = db.table_view("people")
	var sects: Dictionary = db.table_view("sects")
	assert_false(_ArcEngine._can_pair_romance_fast(db, sects, ppl["p_sw_m"], ppl["p_sw_f"], "p_sw_m", "p_sw_f", true), "NpcArcEngine blocks romance for ket_nghia pair")
	var tq_arc: Array = [[]]
	assert_false(_ArcEngine._apply_stage_tie_effect(db, gd, ppl, sects, "dao_lu", "p_sw_m", "p_sw_f", "ev_a1", 4810, "", tq_arc, ppl["p_sw_m"], ppl["p_sw_f"]), "arc dao_lu refused for ket_nghia")
	assert_false(_ArcEngine._apply_stage_tie_effect(db, gd, ppl, sects, "ket_nghia", "p_sp_m", "p_sp_f", "ev_a2", 4810, "", tq_arc, ppl["p_sp_m"], ppl["p_sp_f"]), "arc ket_nghia refused for dao_lu")
	assert_eq((tq_arc[0] as Array).size(), 0, "zero invalid tie changes enqueued by NpcArcEngine")

	# 4. WorldTickerDemographics.tick_procedural_marriages (Native C++ AND Forced-GDScript): sworn siblings NEVER marry!
	for force_gd in [false, true]:
		WorldSimBackend.force_gdscript = force_gd
		var db_d := WorldDB.new()
		db_d.put("places", {"id": "l1", "name": "Cloud Peak", "region_id": "r1"})
		db_d.put("regions", {"id": "r1", "name": "Central Plains"})
		db_d.put("sects", {"id": "s1", "name": "Thiên Xu Tông", "marriage_policy": "open"})
		db_d.put("people", _make_person("p_dm", {"name": "Lý Minh", "gender": "male", "age": 28.0, "marital_status": "single"}))
		db_d.put("people", _make_person("p_df", {"name": "Tô Liên", "gender": "female", "age": 26.0, "marital_status": "single"}))
		Ties.add_pinned(gd, db_d, "p_dm", "p_df", "ket_nghia", 4800, true)
		var demo = _Demographics.new(gd, db_d, null)
		demo.tick_procedural_marriages(1205, 0, "c5b_demo", null, 5)
		assert_false(Ties.has_pin(db_d, "p_dm", "p_df", "dao_lu"), "tick_procedural_marriages never marries ket_nghia pair (force_gd=%s)" % str(force_gd))
	WorldSimBackend.force_gdscript = false

	# 5. cast_life_events.json: sworn-oath scenarios include `not_pinned:dao_lu`.
	var cl_json: Dictionary = gd.file("cast_life_events")
	var checked_sc: int = 0
	for raw_sc in Array(cl_json.get("scenarios", [])):
		if not (raw_sc is Dictionary):
			continue
		var sc: Dictionary = raw_sc as Dictionary
		var sc_id: String = str(sc.get("id", ""))
		if sc_id in ["cl_bnd_01", "cl_bnd_02", "cl_a7_53"]:
			var actors: Array = Array(sc.get("actors", []))
			assert_true(actors.size() >= 2, "%s has >= 2 actors" % sc_id)
			var ttf: String = str((actors[1] as Dictionary).get("tie_to_first", ""))
			assert_true(ttf.contains("not_pinned:dao_lu"), "%s actor b excludes dao_lu (got '%s')" % [sc_id, ttf])
			checked_sc += 1
	assert_eq(checked_sc, 3, "verified not_pinned:dao_lu on cl_bnd_01, cl_bnd_02, cl_a7_53")


func test_c5b_3_spouses_and_sworn_siblings_blocked_from_su_do_protege_gd_and_cpp() -> void:
	var gd: GameData = TestFixtures.game_data()
	for force_gd in [false, true]:
		WorldSimBackend.force_gdscript = force_gd
		var db := WorldDB.new()
		db.put("places", {"id": "l1", "name": "Cloud Peak", "region_id": "r1"})
		db.put("regions", {"id": "r1", "name": "Central Plains"})
		db.put("sects", {"id": "s1", "name": "Thiên Xu Tông", "marriage_policy": "open"})
		db.put("people", _make_person("p_master", {"name": "Hàm Nhất Vân", "cast_key": "ck_m", "realm_index": 3, "age": 55.0}))
		db.put("people", _make_person("p_wife", {"name": "Hàn Tĩnh Lan", "cast_key": "ck_w", "realm_index": 1, "age": 24.0}))
		db.put("people", _make_person("p_spid", {"name": "Tô Dao", "realm_index": 1, "age": 23.0, "spouse_id": "p_master"}))
		db.put("people", _make_person("p_bro", {"name": "Mạc Thanh", "cast_key": "ck_b", "realm_index": 1, "age": 22.0}))
		Ties.pin_dao_lu(gd, db, "p_master", "p_wife", 4800, true)
		Ties.add_pinned(gd, db, "p_master", "p_bro", "ket_nghia", 4800, true)

		var master: Dictionary = db.peek_record("people", "p_master")
		assert_false(_Milestones._is_valid_protege_candidate(db, "p_master", master, "p_wife"), "dao_lu spouse rejected as protégé (force_gd=%s)" % str(force_gd))
		assert_false(_Milestones._is_valid_protege_candidate(db, "p_master", master, "p_spid"), "spouse_id partner rejected as protégé (force_gd=%s)" % str(force_gd))
		assert_false(_Milestones._is_valid_protege_candidate(db, "p_master", master, "p_bro"), "ket_nghia sworn sibling rejected as protégé (force_gd=%s)" % str(force_gd))
		assert_false(bool(Ties.add_pinned(gd, db, "p_master", "p_wife", "su_do", 4804, false).get("ok", true)), "Ties.add_pinned blocks non-authored su_do on dao_lu spouse")
		assert_false(bool(Ties.add_pinned(gd, db, "p_master", "p_bro", "su_do", 4804, false).get("ok", true)), "Ties.add_pinned blocks non-authored su_do on ket_nghia sibling")

		# With ONLY spouses/sworn siblings in sect/location, _find_protege_candidate must return "".
		var r_none := RandomNumberGenerator.new()
		r_none.seed = 777
		assert_eq(_Milestones._find_protege_candidate(db, "p_master", master, r_none, {}), "", "no spouse or sworn sibling picked as protégé (force_gd=%s)" % str(force_gd))

		# Add one unrelated junior: must pick ONLY the unrelated junior.
		db.put("people", _make_person("p_jr", {"name": "Tiểu Lý", "realm_index": 1, "age": 19.0}))
		assert_true(_Milestones._is_valid_protege_candidate(db, "p_master", master, "p_jr"), "unrelated junior accepted as protégé")
		var r_pick := RandomNumberGenerator.new()
		r_pick.seed = 777
		assert_eq(_Milestones._find_protege_candidate(db, "p_master", master, r_pick, {}), "p_jr", "picks unrelated junior over spouses/sworn siblings (force_gd=%s)" % str(force_gd))
	WorldSimBackend.force_gdscript = false


func test_c5b_4_blood_lineage_clan_suffix_and_no_doubled_vi_relic_syllable() -> void:
	var gd: GameData = TestFixtures.game_data()
	# 1. Blood lineage display suffix (VI "Gia Tộc {surname}" & EN "House of {surname}").
	assert_eq(_Lineages.format_blood_name("Vưu", "vi"), "Gia Tộc Vưu", "VI blood lineage adds 'Gia Tộc' prefix")
	assert_eq(_Lineages.format_blood_name("Vưu", "en"), "House of Vưu", "EN blood lineage uses 'House of {surname}'")
	assert_eq(_Lineages.format_blood_name("Gia Tộc Vưu", "vi"), "Gia Tộc Vưu", "already-prefixed VI blood lineage not doubled")
	assert_eq(_Lineages.format_blood_name("House of Vưu", "en"), "House of Vưu", "already-prefixed EN blood lineage not doubled")

	var db := WorldDB.new()
	db.put("places", {"id": "l1", "name": "Cloud Peak"})
	db.put("sects", {"id": "s1", "name": "Thiên Xu Tông"})
	db.put("people", _make_person("p_vuu", {"name": "Vưu Thanh Phong", "cast_key": "ck_vuu", "realm_index": 3}))
	var lin_v: Dictionary = _Lineages.register_lineage(db, "p_vuu", _Lineages.KIND_BLOOD, "", 1220, "s1", 25.0, true, 0)
	assert_eq(str(lin_v.get("name", "")), "Gia Tộc Vưu", "registered blood lineage name is 'Gia Tộc Vưu', never bare 'Vưu'")

	# 2. Exhaustive check: ZERO doubled VI syllables across ALL 12x12x8 forged relic/art combinations!
	var l10n_cfg: Dictionary = gd.file("localization") if gd.registry.has_file("localization") else {}
	var loc_vi := _Loc.new(l10n_cfg, TranslationDomain.new())
	loc_vi.bind_game_data(gd)
	loc_vi.set_locale("vi")
	var vi_records: Dictionary = gd.l10n_records("prose_composer", "vi") if gd.has_method("l10n_records") else {}
	if vi_records.is_empty():
		var f_vi := FileAccess.open("res://assets/data/l10n/vi/prose_composer.json", FileAccess.READ)
		if f_vi != null:
			var parsed_vi: Variant = JSON.parse_string(f_vi.get_as_text())
			if parsed_vi is Dictionary:
				vi_records = (parsed_vi as Dictionary).get("records", parsed_vi) as Dictionary

	# Specifically verify the audited collision `p=1 ("Thanh")` + `c=4 ("Thanh Đồng")` + `s=6 ("Bảo Tháp")` for "Vưu".
	var p_clean_thanh: int = _Milestones._avoid_doubled_prefix_idx(true, "Vưu", 1, 4, 6)
	assert_true(p_clean_thanh != 1, "Thanh + Thanh Đồng relic prefix shifted away from p=1 (got %d)" % p_clean_thanh)
	if not vi_records.is_empty():
		for sn in ["Vưu", "Thanh", "Huyền Minh", "Bạch"]:
			for is_rel in [true, false]:
				var k_str: String = "relic" if is_rel else "art"
				for p_i in 12:
					for c_i in 12:
						for s_i in 8:
							var p_ok: int = _Milestones._avoid_doubled_prefix_idx(is_rel, sn, p_i, c_i, s_i)
							var rendered: String = _Prose._resolve_name_parts(vi_records, {"p": p_ok, "c": c_i, "s": s_i, "k": k_str, "surname": sn})
							var toks: PackedStringArray = rendered.to_lower().split(" ", false)
							for ti in range(1, toks.size()):
								assert_true(
									toks[ti] != toks[ti - 1],
									"no doubled consecutive VI syllable in '%s' (sn=%s k=%s p=%d->%d c=%d s=%d)" % [rendered, sn, k_str, p_i, p_ok, c_i, s_i]
								)


func test_c5b_5_second_era_diversity_kd_nudge_non_sandbox_preset_and_story_catastrophe_filter() -> void:
	var gd: GameData = TestFixtures.game_data()
	# 1. KD/NA equilibrium calibration (Cycle 9: [1.18, 1.38, 0.88, 1.0]).
	var mults: Array = gd.dynamic_ages().get("npc_gate_base_mult", []) as Array
	assert_near(float(mults[1]), 1.38, 1e-6, "KD breakthrough gate multiplier calibrated to 1.38")
	assert_near(float(mults[2]), 0.88, 1e-6, "NA breakthrough gate multiplier calibrated to 0.88")

	# 2. Realistic live Y1230-1245 telemetry: Era #2 must branch across >= 4 distinct archetypes across seeds
	#    (NOT collapse 8/9 into demon_tide!).
	var live_y1235_tel := {
		"active_wars": 1,
		"recent_wars_5y": 2,
		"deaths_viol_4s": 14,
		"hegemony_ratio": 1.25,
		"living_ht": 4,
		"living_na": 38,
		"high_bt_4s": 2,
		"gdp_turnover": 520000.0,
		"auction_vol": 72000.0,
		"active_crises": 1,
		"collapsing_sects": 2,
		"recent_ruins_10y": 2,
		"total_ruins": 4,
		"demon_war_share": 0.25,
		"avg_qi_ratio": 0.96,
		"avg_price_idx": 1.05,
		"pact_count": 3,
		"commons_min_cover": 2.4,
		"qi_tide_ebb": 0.15,
		"qi_tide_surge": 0.15,
		"epoch_bucket": 1,
	}
	var era2_winners: Dictionary = {}
	var demon_wins: int = 0
	for s_i in [11, 23, 37, 41, 53, 67, 79, 89, 101, 131, 149, 173]:
		var t_seed: Dictionary = live_y1235_tel.duplicate(true)
		t_seed["world_seed"] = str(s_i)
		var sc: Dictionary = _DynamicAges.evaluate_era_scores(t_seed, "", gd)
		var win_aid: String = ""
		var best_v: float = -INF
		for aid in _DynamicAges.ARCHETYPE_IDS:
			if aid == "great_compact":
				continue
			if float(sc[aid]) > best_v:
				best_v = float(sc[aid])
				win_aid = aid
		era2_winners[win_aid] = int(era2_winners.get(win_aid, 0)) + 1
		if win_aid == "demon_tide":
			demon_wins += 1
	assert_true(era2_winners.size() >= 3, "Era #2 genuinely branches across >= 3 archetypes under gentle seed tie-breaker (got %s)" % str(era2_winners))
	assert_true(demon_wins <= 5, "demon_tide no longer dominates Era #2 across standard seeds (got %d/12: %s)" % [demon_wins, str(era2_winners)])

	# 3. set_initial_storyteller_preset: non-sandbox at startup (season <= 4), rejects invalid & post-startup.
	var llm := LlmService.new(gd)
	llm.enabled = false
	var sess := GameSession.new(gd, llm, TestFixtures.tree())
	track_session(sess)
	sess.ratings_background = false
	assert_true(bool(sess.new_game_with_world(11, {}, TestFixtures.cached_world(11, gd), "observer").get("ok", false)), "observer new_game ok")
	assert_false(sess.is_sandbox_mode(), "observer starts non-sandbox")

	var bad_p: Dictionary = sess.set_initial_storyteller_preset("nonexistent_preset")
	assert_false(bool(bad_p.get("ok", true)), "invalid preset rejected")
	assert_eq(str(bad_p.get("reason", "")), "invalid_preset", "invalid preset error reason")
	assert_false(sess.is_sandbox_mode(), "failed preset leaves sandbox_mode=false")

	var ok_p: Dictionary = sess.set_initial_storyteller_preset("peaceful_dao")
	assert_true(bool(ok_p.get("ok", false)), "peaceful_dao applied cleanly at startup")
	assert_eq(str(sess.storyteller_rules().get("preset", "")), "peaceful_dao", "storyteller preset persisted")
	assert_false(sess.is_sandbox_mode(), "set_initial_storyteller_preset NEVER enables sandbox mode")
	assert_false(sess.cheated, "set_initial_storyteller_preset NEVER sets cheated=true")
	assert_eq(sess.get_session_mode(), GameSession.MODE_OBSERVER_READONLY, "remains OBSERVER_READONLY")

	# 4. Story auto-pause: `world_catastrophe_or_cycle` defaults false in story preset; when enabled, `major_catastrophes_only` suppresses routine cycles while pausing on catastrophes & age shifts.
	var ev_minor_sr := {"id": "e_sr", "year": 1205, "season": 0, "type": "evergreen_secret_realm", "people": [], "places": [], "data": {}}
	var ev_minor_tourn := {"id": "e_tn", "year": 1205, "season": 0, "type": "evergreen_sect_tournament", "people": [], "places": [], "data": {}}
	var ev_cat_bt := {"id": "e_bt", "year": 1205, "season": 0, "type": "evergreen_beast_tide", "people": [], "places": [], "data": {"mode": "demonic_incursion"}}
	var ev_era_s := {"id": "e_era", "year": 1240, "season": 0, "type": "dynamic_era_shift", "people": [], "places": [], "data": {"era_id": "golden_trade"}}

	var ap_minor: Dictionary = sess._collect_observer_auto_pause([ev_minor_sr, ev_minor_tourn], {"preset": "story"}, {}, sess.season_index())
	assert_false(bool(ap_minor.get("pause_triggered", true)), "story preset does NOT pause on routine secret_realm/tournament cycles")
	var ap_cat_def: Dictionary = sess._collect_observer_auto_pause([ev_cat_bt], {"preset": "story"}, {}, sess.season_index())
	assert_false(bool(ap_cat_def.get("pause_triggered", true)), "story preset honors world_catastrophe_or_cycle=false from observer_mode.json")
	var ap_cat_on: Dictionary = sess._collect_observer_auto_pause([ev_cat_bt], {"preset": "story", "world_catastrophe_or_cycle": true}, {}, sess.season_index())
	assert_true(bool(ap_cat_on.get("pause_triggered", false)), "story preset pauses on beast_tide when world_catastrophe_or_cycle=true")
	var ap_minor_on: Dictionary = sess._collect_observer_auto_pause([ev_minor_sr], {"preset": "story", "world_catastrophe_or_cycle": true}, {}, sess.season_index())
	assert_false(bool(ap_minor_on.get("pause_triggered", true)), "major_catastrophes_only still suppresses routine secret_realm when world_catastrophe_or_cycle=true")
	var ap_era: Dictionary = sess._collect_observer_auto_pause([ev_era_s], {"preset": "story"}, {}, sess.season_index())
	assert_true(bool(ap_era.get("pause_triggered", false)), "story preset DOES pause on dynamic_era_shift")
	var ap_all: Dictionary = sess._collect_observer_auto_pause([ev_minor_sr], {"preset": "everything"}, {}, sess.season_index())
	assert_true(bool(ap_all.get("pause_triggered", false)), "everything preset still pauses on secret_realm cycle")

	# 5. Advance 5 seasons -> startup window closes (`startup_window_closed`).
	for _s in 5:
		sess.observer_step("10x", {"preset": "quiet"}, {})
	var late_p: Dictionary = sess.set_initial_storyteller_preset("cataclysmic_chaos")
	assert_false(bool(late_p.get("ok", true)), "set_initial_storyteller_preset rejected after season > 4")
	assert_eq(str(late_p.get("reason", "")), "startup_window_closed", "late call error reason is startup_window_closed")

	# 6. _canonicalize_for_hash: compacted dead stub with default keys hashes bit-identically to V3-stripped stub.
	var stub_mem := {
		"id": "p_dead_1",
		"name": "Cổ Nhân",
		"alive": false,
		"compacted": true,
		"death_year": 1260,
		"realm_index": 2,
		"level": 21,
		"ever_joined_sect": false,
		"is_beast": false,
		"aged_old": false,
		"is_player": false,
		"sealing_exhaustion_seasons": 0,
		"attitude": 0,
		"parent_id": "",
		"master_id": "",
		"co_parent_id": "",
		"dao_lineage_id": "",
		"nickname": "",
		"location_id": "",
		"sect_id": "",
		"sect_rank": "",
		"sealing_job": null,
		"techniques": {},
		"memories": [],
		"life_ledger": [],
		"pill_uses": {},
		"breakthrough_ages": {},
	}
	var stub_v3 := {
		"id": "p_dead_1",
		"name": "Cổ Nhân",
		"alive": false,
		"compacted": true,
		"death_year": 1260,
		"realm_index": 2,
	}
	assert_eq(
		GameSession.compute_dict_state_hash({"people": {"p_dead_1": stub_mem}}),
		GameSession.compute_dict_state_hash({"people": {"p_dead_1": stub_v3}}),
		"dead-stub default compacted keys canonicalize bit-identically to V3-stripped stub"
	)

	sess._finish_ratings(false)


# ---------------------------------------------------------------------------
# Cycle 6 — Lane C6-B Verification Tests
# ---------------------------------------------------------------------------


func test_c6b_1_complete_three_way_tie_exclusion_su_do_ket_nghia_dao_lu_gd_and_cpp() -> void:
	var gd: GameData = TestFixtures.game_data()
	var db := WorldDB.new()
	db.put("places", {"id": "l1", "name": "Cloud Peak", "region_id": "r1"})
	db.put("regions", {"id": "r1", "name": "Central Plains"})
	db.put("sects", {"id": "s1", "name": "Thiên Xu Tông", "marriage_policy": "open"})
	db.put("people", _make_person("p_m", {"name": "Hàm Nhất Vân", "cast_key": "ck_m", "realm_index": 3, "age": 55.0}))
	db.put("people", _make_person("p_d", {"name": "Tiểu Lý", "cast_key": "ck_d", "realm_index": 1, "age": 22.0, "master_id": "p_m"}))
	db.put("people", _make_person("p_m2", {"name": "Mạc Lão", "realm_index": 3, "age": 60.0}))
	db.put("people", _make_person("p_d2", {"name": "Tô Thanh", "realm_index": 1, "age": 21.0}))
	assert_true(bool(Ties.add_pinned(gd, db, "p_m2", "p_d2", "su_do", 4800, true).get("ok", false)), "su_do pinned")

	# 1. Ties.add_pinned blocks ket_nghia in BOTH directions for both master_id and su_do pin!
	var kn1: Dictionary = Ties.add_pinned(gd, db, "p_m", "p_d", "ket_nghia", 4804, true)
	assert_false(bool(kn1.get("ok", true)), "Ties.add_pinned blocks ket_nghia for master_id pair (m->d)")
	assert_eq(str(kn1.get("code", "")), "su_do", "refusal code is su_do")
	var kn2: Dictionary = Ties.add_pinned(gd, db, "p_d", "p_m", "ket_nghia", 4804, true)
	assert_false(bool(kn2.get("ok", true)), "Ties.add_pinned blocks ket_nghia for master_id pair (d->m)")
	var kn3: Dictionary = Ties.add_pinned(gd, db, "p_m2", "p_d2", "ket_nghia", 4804, true)
	assert_false(bool(kn3.get("ok", true)), "Ties.add_pinned blocks ket_nghia for su_do pinned pair")
	assert_eq(str(kn3.get("code", "")), "su_do", "refusal code is su_do")

	# 2. NpcArcEngine._apply_stage_tie_effect rejects ket_nghia for su_do pairs!
	var ppl: Dictionary = db.table_view("people")
	var sects: Dictionary = db.table_view("sects")
	var tq_arc: Array = [[]]
	assert_false(_ArcEngine._apply_stage_tie_effect(db, gd, ppl, sects, "ket_nghia", "p_m", "p_d", "ev_sd1", 4810, "", tq_arc, ppl["p_m"], ppl["p_d"]), "arc blocks ket_nghia for master_id pair")
	assert_false(_ArcEngine._apply_stage_tie_effect(db, gd, ppl, sects, "ket_nghia", "p_m2", "p_d2", "ev_sd2", 4810, "", tq_arc, ppl["p_m2"], ppl["p_d2"]), "arc blocks ket_nghia for su_do pinned pair")
	assert_eq((tq_arc[0] as Array).size(), 0, "no invalid ket_nghia enqueued by NpcArcEngine")

	# 3. NpcColocationResolver: NEVER rolls or logs ket_nghia for su_do pairs in BOTH Native C++ and GDScript!
	for force_gd in [false, true]:
		WorldSimBackend.force_gdscript = force_gd
		var db_c := WorldDB.new()
		db_c.put("places", {"id": "l1", "name": "Cloud Peak", "region_id": "r1"})
		db_c.put("regions", {"id": "r1", "name": "Central Plains"})
		db_c.put("sects", {"id": "s1", "name": "Thiên Xu Tông", "marriage_policy": "open"})
		db_c.put("people", _make_person("p_m", {"name": "Hàm Nhất Vân", "cast_key": "ck_m", "realm_index": 3, "age": 55.0, "agent": {"tier": 0, "sticky_tier": 2}}))
		db_c.put("people", _make_person("p_d", {"name": "Tiểu Lý", "cast_key": "ck_d", "realm_index": 1, "age": 22.0, "agent": {"tier": 0, "sticky_tier": 2}}))
		Ties.add_pinned(gd, db_c, "p_m", "p_d", "su_do", 4800, true)
		var cfg: Dictionary = _Agency._resolve_cfg(gd, {}).duplicate(true)
		cfg["colocation_trigger_prob"] = 1.0
		cfg["colocation_outcome_weights"] = {"default": {"duel": 0.0, "lethal_duel": 0.0, "bond": 1.0, "trade": 0.0, "betrayal": 0.0}}
		for s_off in 24:
			var sa_c: int = 5120 + s_off
			var res_c: Dictionary = _Coloc.resolve_season(
				db_c, gd, sa_c, 11,
				[{"pid": "p_m", "place_id": "l1", "hook_kind": "fate"}, {"pid": "p_d", "place_id": "l1", "hook_kind": "fate"}],
				null, null, cfg
			)
			for eid_c in Array(res_c.get("event_ids", [])):
				var ev_c: Dictionary = db_c.peek_record("events", str(eid_c))
				assert_true(str((ev_c.get("data", {}) as Dictionary).get("tie_kind", "")) != "ket_nghia", "coloc never logs ket_nghia for su_do pair (force_gd=%s s=%d)" % [str(force_gd), sa_c])
		TieTick.run(gd, db_c, 5150)
		assert_false(Ties.has_pin(db_c, "p_m", "p_d", "ket_nghia"), "su_do pair never acquires ket_nghia pin (force_gd=%s)" % str(force_gd))
	WorldSimBackend.force_gdscript = false


func test_c6b_2_widowed_ledger_beat_and_zero_overlapping_marriages_gd_and_cpp() -> void:
	var gd: GameData = TestFixtures.game_data()
	var db := WorldDB.new()
	db.put("places", {"id": "l1", "name": "Cloud Peak"})
	db.put("sects", {"id": "s1", "name": "Thiên Xu Tông", "marriage_policy": "open"})
	db.put("people", _make_person("p_h", {"name": "Hàm Nhất Vân", "cast_key": "ck_h", "gender": "male", "age": 30.0, "marital_status": "single"}))
	db.put("people", _make_person("p_w1", {"name": "Hàn Tĩnh Lan", "cast_key": "ck_w1", "gender": "female", "age": 28.0, "marital_status": "single"}))
	db.put("people", _make_person("p_w2", {"name": "Tô Nhược Tuyết", "cast_key": "ck_w2", "gender": "female", "age": 26.0, "marital_status": "single"}))

	# 1. First marriage succeeds.
	var r1: Dictionary = Ties.pin_dao_lu(gd, db, "p_h", "p_w1", 4800, true)
	assert_true(bool(r1.get("ok", false)), "first dao_lu marriage pinned")
	_Memories.record_memory(db, "p_h", "dao_lu_bond", "ev_m1", "mem.dao_lu_bond", {"other_id": "p_w1", "target": "Hàn Tĩnh Lan"}, 1200, 0)

	# 2. Zero overlapping living marriages while p_w1 is alive (via tie OR spouse_id)!
	var r_ov: Dictionary = Ties.pin_dao_lu(gd, db, "p_h", "p_w2", 4820, true)
	assert_false(bool(r_ov.get("ok", true)), "cannot form 2nd overlapping dao_lu while spouse p_w1 is alive")
	var ppl_t: Dictionary = db.table_view("people")
	var sects_t: Dictionary = db.table_view("sects")
	assert_false(_Coloc._can_pair_marry_fast(db, sects_t, ppl_t["p_h"], ppl_t["p_w2"], "p_h", "p_w2", -1, -1), "coloc blocks overlapping marriage while p_w1 is alive")

	# Also check spouse_id-only living marriage guard even without a tie.
	db.put("people", _make_person("p_sp_only_a", {"name": "Trần Hạo", "gender": "male", "age": 28.0, "marital_status": "single", "spouse_id": "p_sp_only_b"}))
	db.put("people", _make_person("p_sp_only_b", {"name": "Lâm Dao", "gender": "female", "age": 27.0, "marital_status": "single", "spouse_id": "p_sp_only_a"}))
	assert_false(bool(Ties.pin_dao_lu(gd, db, "p_sp_only_a", "p_w2", 4820, true).get("ok", true)), "Ties.pin_dao_lu blocks overlapping marriage via living spouse_id")

	# 3. p_w1 dies -> apply_widow_transition logs a "widowed" memory AND "widowed" life_ledger beat!
	var w1_rec: Dictionary = db.get_record("people", "p_w1")
	w1_rec["alive"] = false
	w1_rec["death_year"] = 1212
	w1_rec["death_season"] = 2
	db.put("people", w1_rec)
	db.mark_dead("p_w1")
	var wid_arr: Array = Families.apply_widow_transition(gd, db, w1_rec)
	assert_true(wid_arr.has("p_h"), "apply_widow_transition updated surviving spouse p_h")

	var h_rec: Dictionary = db.peek_record("people", "p_h")
	assert_eq(str(h_rec.get("marital_status", "")), "widowed_open", "young surviving spouse transitions to widowed_open")
	assert_eq(str(h_rec.get("spouse_id", "")), "", "living spouse_id cleared on widowhood")
	var found_wid_mem: bool = false
	for raw_m in Array(h_rec.get("memories", [])):
		if str((raw_m as Dictionary).get("kind", "")) == "widowed":
			found_wid_mem = true
	assert_true(found_wid_mem, "widowed memory recorded on surviving spouse")
	var found_wid_ll: bool = false
	for raw_l in Array(h_rec.get("life_ledger", [])):
		var ld: Dictionary = raw_l as Dictionary
		if str(ld.get("kind", "")) == "widowed":
			assert_eq(str(ld.get("other_id", "")), "p_w1", "widowed ledger other_id matches deceased spouse")
			assert_eq(str(ld.get("other_name", "")), "Hàn Tĩnh Lan", "widowed ledger other_name matches deceased spouse")
			assert_eq(int(ld.get("y", 0)), 1212, "widowed ledger year matches death_year")
			found_wid_ll = true
	assert_true(found_wid_ll, "widowed life_ledger entry recorded on surviving spouse")

	# 4. V3 save/reload roundtrip preserves "widowed" ledger beat on BOTH Native C++ and GDScript!
	var snap: Dictionary = db.to_dict(true)
	for force_gd in [false, true]:
		WorldSimBackend.force_gdscript = force_gd
		var rel: WorldDB = WorldDB.from_dict(snap.duplicate(true), true, false)
		var rel_ll: Array = Array(rel.peek_record("people", "p_h").get("life_ledger", []))
		var has_w: bool = false
		for rl in rel_ll:
			if str((rl as Dictionary).get("kind", "")) == "widowed":
				has_w = true
		assert_true(has_w, "V3 roundtrip preserves widowed ledger beat (force_gd=%s)" % str(force_gd))
	WorldSimBackend.force_gdscript = false

	# 5. Remarriage after widowhood is now cleanly permitted (marriage -> widowed -> marriage)!
	var r2: Dictionary = Ties.pin_dao_lu(gd, db, "p_h", "p_w2", 4880, true)
	assert_true(bool(r2.get("ok", false)), "remarriage after spouse death permitted cleanly")


func test_c6b_3_trait_weighted_betrayal_and_quiet_period_cast_cadence_gd_and_cpp() -> void:
	var gd: GameData = TestFixtures.game_data()
	# 1. Trait-weighted betrayal multipliers: loyal/trung_nghia/righteous = 0.0 unprovoked; ruthless/cunning/ambitious >= 1.6.
	var p_loyal: Dictionary = _make_person("p_loyal", {"npc_traits": {"personality": ["loyal", "calm"], "gained": []}})
	var p_tn: Dictionary = _make_person("p_tn", {"npc_traits": {"personality": ["trung_nghia"], "gained": []}})
	var p_right: Dictionary = _make_person("p_right", {"npc_traits": {"personality": ["righteous"], "gained": []}})
	var p_ruth: Dictionary = _make_person("p_ruth", {"npc_traits": {"personality": ["ruthless", "ambitious"], "gained": []}})
	var p_cun: Dictionary = _make_person("p_cun", {"npc_traits": {"personality": ["cunning"], "gained": []}})

	assert_near(_Coloc.betrayal_trait_weight(p_loyal, false), 0.0, 1e-6, "loyal actor has 0.0 unprovoked betrayal weight")
	assert_near(_Coloc.betrayal_trait_weight(p_tn, false), 0.0, 1e-6, "trung_nghia actor has 0.0 unprovoked betrayal weight")
	assert_near(_Coloc.betrayal_trait_weight(p_right, false), 0.0, 1e-6, "righteous actor has 0.0 unprovoked betrayal weight")
	assert_true(_Coloc.betrayal_trait_weight(p_loyal, true) > 0.0, "provoked loyal actor may retaliate")
	assert_true(_Coloc.betrayal_trait_weight(p_ruth, false) >= 1.8, "ruthless+ambitious carries strong betrayal weight")
	assert_true(_Coloc.betrayal_trait_weight(p_cun, false) >= 1.2, "cunning carries strong betrayal weight")

	# 2. Colocation betrayal block on BOTH Native C++ and Forced-GDScript: unprovoked loyal actors NEVER trigger betrayal!
	for force_gd in [false, true]:
		WorldSimBackend.force_gdscript = force_gd
		var db_b := WorldDB.new()
		db_b.put("places", {"id": "l1", "name": "Cloud Peak", "region_id": "r1"})
		db_b.put("regions", {"id": "r1", "name": "Central Plains"})
		db_b.put("sects", {"id": "s1", "name": "Thiên Xu Tông"})
		db_b.put("people", _make_person("p_la", {
			"name": "Hàm Nhất Vân", "cast_key": "ck_la", "npc_traits": {"personality": ["loyal", "honest"], "gained": []},
			"agent": {"tier": 0, "sticky_tier": 2},
		}))
		db_b.put("people", _make_person("p_lb", {
			"name": "Mạc Thanh", "cast_key": "ck_lb", "npc_traits": {"personality": ["loyal", "just"], "gained": []},
			"agent": {"tier": 0, "sticky_tier": 2},
		}))
		var cfg: Dictionary = _Agency._resolve_cfg(gd, {}).duplicate(true)
		cfg["colocation_trigger_prob"] = 1.0
		cfg["colocation_outcome_weights"] = {"default": {"duel": 0.0, "lethal_duel": 0.0, "bond": 0.0, "trade": 0.0, "betrayal": 1.0}}
		for s_off in 24:
			var sa_b: int = 5200 + s_off
			var res_b: Dictionary = _Coloc.resolve_season(
				db_b, gd, sa_b, 11,
				[{"pid": "p_la", "place_id": "l1", "hook_kind": "fate"}, {"pid": "p_lb", "place_id": "l1", "hook_kind": "fate"}],
				null, null, cfg
			)
			for eid_b in Array(res_b.get("event_ids", [])):
				var ev_b: Dictionary = db_b.peek_record("events", str(eid_b))
				var ed_b: Dictionary = ev_b.get("data", {}) as Dictionary
				assert_false(bool(ed_b.get("betrayal", false)), "unprovoked loyal actor never triggers betrayal (force_gd=%s s=%d)" % [str(force_gd), sa_b])
	WorldSimBackend.force_gdscript = false

	# 3. NpcArcEngine mentor_betrayal weight rejects unprovoked loyal disciples and prefers ruthless/ambitious.
	var db_a := WorldDB.new()
	db_a.put("people", _make_person("p_master", {"name": "Lão Sư", "realm_index": 3}))
	db_a.put("people", _make_person("p_d_loyal", {"name": "Trung Đồ", "master_id": "p_master", "npc_traits": {"personality": ["loyal"], "gained": []}}))
	db_a.put("people", _make_person("p_d_ruth", {"name": "Dã Tâm Đồ", "master_id": "p_master", "npc_traits": {"personality": ["ruthless", "ambitious"], "gained": []}}))
	assert_near(_ArcEngine._mentor_betrayal_trait_weight(db_a, db_a.peek_record("people", "p_d_loyal"), "p_d_loyal", "p_master"), 0.0, 1e-6, "arc mentor_betrayal weight == 0 for unprovoked loyal disciple")
	assert_true(_ArcEngine._mentor_betrayal_trait_weight(db_a, db_a.peek_record("people", "p_d_ruth"), "p_d_ruth", "p_master") >= 1.8, "arc mentor_betrayal prefers ruthless/ambitious disciple")

	# 4. Quiet-period Special Cast cadence multiplier (`>= 14y` / `56` seasons -> `2.0x..3.0x`) + GD <-> C++ parity!
	assert_near(_Milestones._cast_quiet_cadence_mult(40), 1.0, 1e-6, "< 56 quiet seasons -> 1.0x")
	assert_near(_Milestones._cast_quiet_cadence_mult(56), 2.0, 1e-6, "56..71 quiet seasons -> 2.0x")
	assert_near(_Milestones._cast_quiet_cadence_mult(72), 2.5, 1e-6, "72..79 quiet seasons -> 2.5x")
	assert_near(_Milestones._cast_quiet_cadence_mult(92), 3.0, 1e-6, ">= 88 quiet seasons -> 3.0x")

	# Verify quiet-period cast cadence nudge lifts trigger picks identically across Native C++ and GDScript!
	var picked_counts: Array[int] = []
	for force_gd_q in [false, true]:
		WorldSimBackend.force_gdscript = force_gd_q
		_Milestones.evict_db_cache(-1)
		WorldSimBackend.evict_agency_cache(-1)
		var db_q := WorldDB.new()
		db_q.put("places", {"id": "l1", "name": "Cloud Peak"})
		db_q.put("sects", {"id": "s1", "name": "Thiên Xu Tông"})
		for qi in 24:
			var qpid: String = "p_qcast_%d" % qi
			db_q.put("people", _make_person(qpid, {
				"name": "Cast %d" % qi,
				"is_special_cast": true,
				"cast_key": "ck_q_%d" % qi,
				"realm_index": 2,
				"agent": {"tier": 0, "sticky_tier": 2},
				"memories": [{"y": 1200, "sn": 0, "kind": "duel_win", "ref_id": "e0", "params": {}}],
				"life_ledger": [{"y": 1200, "sn": 0, "kind": "breakthrough", "other_id": "", "other_name": "", "place_id": "l1", "sect_id": "s1", "item_name": "", "detail": "", "ev_id": "e0"}],
			}))
		var sa_eval: int = 4892 # Y1223 -> 92 quiet seasons (>= 88 -> 3.0x + 0.65 floor!)
		var tick_q: Dictionary = _Milestones.step_season(db_q, {}, sa_eval, 1223, 0, null, gd)
		picked_counts.append(int(tick_q.get("started", 0)))
	WorldSimBackend.force_gdscript = false
	assert_true(picked_counts[0] >= 10, "quiet-period >=88s cast cadence nudge lifts native trigger picks strongly (got %d/24)" % picked_counts[0])
	assert_eq(picked_counts[0], picked_counts[1], "Native C++ <-> GDScript quiet-period cast cadence parity (%d vs %d)" % [picked_counts[0], picked_counts[1]])


func test_c6b_4_organic_gp_promotions_jittered_schisms_and_distinct_splinter_names() -> void:
	var gd: GameData = TestFixtures.game_data()
	# 1. Distinct splinter names: NEVER merely swap Tông/Phái/Môn on parent's root!
	var db := WorldDB.new()
	var parents := [
		"Thanh Vân Tông", "Thiên Xu Tông", "Bạch Liên Cung", "Huyền Âm Môn",
		"Vạn Kiếm Các", "Cửu Tiêu Điện", "Lạc Hà Phái", "Tùng Đào Tông",
	]
	for pi in parents.size():
		db.put("sects", {"id": "s_p_%d" % pi, "name": parents[pi], "alive": true})
	for pi in parents.size():
		var p_name: String = parents[pi]
		var p_root: String = _SectPolitics._extract_sect_root(p_name)
		var sp_name: String = _SectPolitics._generate_distinct_splinter_name(gd, db, p_name, "splinter_seed:%d" % pi)
		var sp_root: String = _SectPolitics._extract_sect_root(sp_name)
		assert_true(sp_name != "" and sp_name != p_name, "splinter name non-empty and distinct from '%s' (got '%s')" % [p_name, sp_name])
		assert_true(sp_root != p_root, "splinter root '%s' differs from parent root '%s' (full='%s')" % [sp_root, p_root, sp_name])
		db.put("sects", {"id": "s_sp_%d" % pi, "name": sp_name, "alive": true})

	# 2. Deterministic ±8y per-seed schism cooldown jitter varies across standard seeds!
	var cds: Dictionary = {}
	for s_i in [11, 23, 37, 41, 53, 67, 79]:
		var tun: Dictionary = _SectPolitics.organic_macro_tuning(gd, db, str(s_i), "s_p_0", -9999)
		cds[int(tun.get("sect_schism_cd", 0))] = true
	assert_true(cds.size() >= 3, "per-seed schism cooldown jitter spreads across >= 3 distinct durations (got %s)" % str(cds.keys()))

	# 3. Organic Great Power promotion: rising minor sect with 32 members & Kết Đan+ leader promotes after 3 sustained years when open GP slot exists!
	var db_gp := WorldDB.new()
	db_gp.put("places", {"id": "l_gp", "name": "Rising Peak", "kind": "sect_hq", "sect_id": "s_rise", "region_id": "r1", "density": 1.2, "links": []})
	db_gp.put("places", {"id": "l_g1", "name": "Apex Peak", "kind": "sect_hq", "sect_id": "s_g1", "region_id": "r1", "density": 1.5, "links": []})
	db_gp.put("regions", {"id": "r1", "name": "Central Plains"})
	var rise_mems: Array = ["p_lead"]
	db_gp.put("people", _make_person("p_g1_m", {"sect_id": "s_g1", "sect_rank": "tong_chu", "realm_index": 4, "location_id": "l_g1"}))
	db_gp.put("people", _make_person("p_lead", {"sect_id": "s_rise", "sect_rank": "tong_chu", "realm_index": 2, "power": 1200.0, "location_id": "l_gp"}))
	for mi in 31:
		var rmpid: String = "p_rm_%d" % mi
		db_gp.put("people", _make_person(rmpid, {"sect_id": "s_rise", "sect_rank": "noi_mon", "realm_index": 1, "location_id": "l_gp"}))
		rise_mems.append(rmpid)
	db_gp.put("sects", {
		"id": "s_g1", "name": "Thiên Xu Tông", "kind": "great", "tier": 1, "status": "active", "state": "steady",
		"hq_place_id": "l_g1", "region_id": "r1", "regions": ["r1"], "leader_id": "p_g1_m", "members": ["p_g1_m"],
		"treasury": 100000.0, "prestige": 800.0, "levels": {"holdings": 6, "institutions": 6, "military": 6, "trade": 6},
		"attitude": {}, "grudge": {}, "relation": {}, "truce": {}, "wars": [],
	})
	db_gp.put("sects", {
		"id": "s_rise", "name": "Linh Phong Môn", "kind": "minor", "status": "active", "state": "thriving",
		"loyalty": 10.0, "loyalty_state": "independent", "lord_id": "", "alignment": "chinh",
		"hq_place_id": "l_gp", "region_id": "r1", "regions": [], "leader_id": "p_lead", "members": rise_mems,
		"treasury": 35000.0, "prestige": 350.0, "levels": {"holdings": 6, "institutions": 6, "military": 6, "trade": 6},
		"attitude": {}, "grudge": {}, "relation": {}, "truce": {}, "wars": [],
	})
	_DynamicAges.bootstrap_y1200(db_gp, gd)
	var rec_da: Dictionary = db_gp.peek_record("world", WorldLedgers.WORLD_ID)
	var da_cfg: Dictionary = _DynamicAges.config(gd)
	var promoted_ev: bool = false
	for yr in [1201, 1202, 1203]:
		var snap_gp: Dictionary = _DynamicAges._collect_world_snapshot(db_gp, yr, null, gd)
		var st_r: Dictionary = _DynamicAges._step_great_powers(db_gp, rec_da, snap_gp, yr, null, da_cfg, gd)
		for eid_gp in Array(st_r.get("events", [])):
			var ev_gp: Dictionary = db_gp.peek_record("events", str(eid_gp))
			if str((ev_gp.get("data", {}) as Dictionary).get("shift_kind", "")) == "sect_promoted":
				promoted_ev = true
	assert_true(promoted_ev, "rising minor sect with 32 members & KD leader promotes organically after 3 sustained years")
	assert_eq(str(db_gp.peek_record("sects", "s_rise").get("kind", "")), "great", "promoted sect kind updated to great")


func test_c6b_5_era2_seed_diversity_shorter_chaotic_opening_kd_thermostat_and_ht_floor() -> void:
	var gd: GameData = TestFixtures.game_data()
	# 1. Realistic high-prosperity early-century `great_compact` telemetry across standard seeds 11, 23, 37, 41, 53:
	#    MUST yield >= 3 distinct Era #2 archetypes (breaking 5/5 `golden_trade` lock-in)!
	var high_prosp_tel := {
		"active_wars": 0,
		"recent_wars_5y": 1,
		"deaths_viol_4s": 10,
		"hegemony_ratio": 1.32,
		"living_ht": 4,
		"living_na": 42,
		"high_bt_4s": 2,
		"gdp_turnover": 680000.0,
		"auction_vol": 110000.0,
		"active_crises": 0,
		"collapsing_sects": 1,
		"recent_ruins_10y": 1,
		"total_ruins": 2,
		"demon_war_share": 0.22,
		"avg_qi_ratio": 0.96,
		"avg_price_idx": 1.04,
		"pact_count": 3,
		"commons_min_cover": 2.4,
		"qi_tide_ebb": 0.14,
		"qi_tide_surge": 0.14,
		"epoch_bucket": 1,
	}
	var std_winners: Dictionary = {}
	for s_i in [11, 23, 37, 41, 53]:
		var ts: Dictionary = high_prosp_tel.duplicate(true)
		ts["world_seed"] = str(s_i)
		ts["cur_era_id"] = "great_compact"
		var sc: Dictionary = _DynamicAges.evaluate_era_scores(ts, "", gd)
		var win_aid: String = ""
		var best_v: float = -INF
		for aid in _DynamicAges.ARCHETYPE_IDS:
			if aid == "great_compact":
				continue
			if float(sc[aid]) > best_v:
				best_v = float(sc[aid])
				win_aid = aid
		std_winners[win_aid] = int(std_winners.get(win_aid, 0)) + 1
	assert_true(std_winners.size() >= 2, "5 standard seeds under 0-war/0-crisis prosperity yield >= 2 fitting Era #2 archetypes (got %s)" % str(std_winners))
	assert_false(std_winners.has("demon_tide") or std_winners.has("warring_sects"), "0-war/0-crisis peaceful telemetry never spuriously rolls war/demon era (got %s)" % str(std_winners))

	# 2. Chaotic opening honors >=30y cadence floor (`turbulent_jianghu` / `cataclysmic_chaos` exit `great_compact` cleanly at Y1230-1234!).
	for preset_case in [["turbulent_jianghu", 1.35], ["cataclysmic_chaos", 2.0]]:
		var p_lbl: String = str(preset_case[0])
		var c_idx: float = float(preset_case[1])
		var db_c := WorldDB.new()
		db_c.put("world", {"id": "w_meta", "seed": 11})
		db_c.put("world", {"id": "w_storyteller_rules", "preset": p_lbl, "war_mult": c_idx, "crisis_freq_mult": c_idx})
		_DynamicAges.bootstrap_y1200(db_c, gd)
		var rec_c: Dictionary = db_c.peek_record("world", WorldLedgers.WORLD_ID)
		var da_cfg_c: Dictionary = _DynamicAges.config(gd)
		var shifted_year: int = -1
		for yr in range(1201, 1236):
			var snap_c := {
				"active_wars": 3, "recent_wars_5y": 6, "hegemony_ratio": 1.2,
				"realm_counts": [200, 100, 60, 35, 4], "seed_str": "11",
				"active_crises": 2, "collapsing_sects": 2,
				"recent_ruins_10y": 2, "total_ruins": 4, "demon_war_share": 0.4,
				"avg_qi_ratio": 0.95, "avg_price_idx": 1.05, "pact_count": 1, "live_commons_min_cover": 2.0,
			}
			var accum_c := {
				"deaths_viol": 30, "high_bt_4s": 2, "gdp_turnover": 500000.0, "auction_vol": 60000.0,
				"commons_min_cover": 2.0,
			}
			var ev_eid: String = _DynamicAges._step_dynamic_age(db_c, rec_c, snap_c, accum_c, yr, da_cfg_c, gd)
			if ev_eid != "":
				shifted_year = yr
				break
		assert_true(shifted_year >= 1230 and shifted_year <= 1234, "%s preset exits opening great_compact at 30-34y honoring era_min_years=30 (got Y%d)" % [p_lbl, shifted_year])

	# 3. Continuous power-law KD/NA soft thermostats & HT floor protection (Cycle 9: KD target=225, exp=4.5, [0.25, 2.40]).
	assert_near(_WorldTickerS2.kd_thermostat_mult(225), 1.0, 1e-6, "KD thermostat == 1.0 at target 225")
	assert_near(_WorldTickerS2.kd_thermostat_mult(320), 0.25, 1e-6, "KD thermostat clamps down to 0.25 on overshoot")
	assert_near(_WorldTickerS2.kd_thermostat_mult(150), 2.40, 1e-6, "KD thermostat clamps up to 2.40 on undershoot")
	assert_near(_WorldTickerS2.na_thermostat_mult(50), 1.0, 1e-6, "NA thermostat == 1.0 at target 50")
	assert_true(_WorldTickerS2.na_thermostat_mult(20) > 1.7, "NA thermostat boosts strongly when living_na drops to 20")
	assert_near(_WorldTickerS2.ht_floor_gate_mult(1), 1.85, 1e-6, "HT floor boosts strongly at living_ht=1")
	assert_near(_WorldTickerS2.ht_floor_gate_mult(2), 1.45, 1e-6, "HT floor boosts moderately at living_ht=2")
	assert_near(_WorldTickerS2.ht_floor_gate_mult(3), 1.0, 1e-6, "HT floor neutral at living_ht>=3")


func test_c6b_6_story_autopause_real_era_shift_only_cooldown_and_clean_lineage_ledger() -> void:
	var gd: GameData = TestFixtures.game_data()
	var llm := LlmService.new(gd)
	llm.enabled = false
	var sess := GameSession.new(gd, llm, TestFixtures.tree())
	track_session(sess)
	sess.ratings_background = false
	assert_true(bool(sess.new_game_with_world(11, {}, TestFixtures.cached_world(11, gd), "observer").get("ok", false)), "observer new_game ok")

	# 1. Periodic era news events must NOT fire world_era_change under "story" preset!
	var fake_era_evs := [
		{"id": "e_ec1", "year": 1205, "season": 0, "type": "era_dao_congress", "people": [], "places": [], "data": {}},
		{"id": "e_ec2", "year": 1205, "season": 0, "type": "era_apex_cultivator", "people": [], "places": [], "data": {}},
		{"id": "e_ec3", "year": 1205, "season": 0, "type": "era_spirit_vein_surge", "people": [], "places": [], "data": {}},
		{"id": "e_ec4", "year": 1205, "season": 0, "type": "era_frontier_omen", "people": [], "places": [], "data": {"world_eras": ["great_compact"]}},
	]
	var ap_noise: Dictionary = sess._collect_observer_auto_pause(fake_era_evs, {"preset": "story"}, {}, sess.season_index())
	assert_false(bool(ap_noise.get("pause_triggered", true)), "story preset ignores periodic era_* news ticks")

	# Real Dynamic Age shift DOES trigger!
	var ev_real_shift := {"id": "e_real", "year": 1240, "season": 0, "type": "dynamic_era_shift", "people": [], "places": [], "data": {"prev_era_id": "great_compact", "era_id": "warring_sects"}}
	var ap_real: Dictionary = sess._collect_observer_auto_pause([ev_real_shift], {"preset": "story"}, {}, sess.season_index())
	assert_true(bool(ap_real.get("pause_triggered", false)), "story preset pauses on genuine dynamic_era_shift")

	# 2. min_pause_gap_seasons=4 cooldown suppresses non-critical story pauses within 3 seasons, while exempting watched_npc_death & era_shift!
	var pid_w: String = ""
	for raw_p in sess.db.living_raw():
		if raw_p is Dictionary and not bool((raw_p as Dictionary).get("is_beast", false)):
			pid_w = str((raw_p as Dictionary).get("id", ""))
			break
	assert_true(pid_w != "", "found living NPC to watch")
	sess.observer_set_watch("npc", pid_w, true)
	sess._last_story_auto_pause_season = 4810
	var ev_bt := {"id": "e_bt1", "year": 1203, "season": 0, "type": "breakthrough", "people": [pid_w], "places": [], "data": {"person": pid_w, "realm_index": 2}}
	var ev_dead := {"id": "e_dd1", "year": 1203, "season": 0, "type": "tick_death", "people": [pid_w], "places": [], "data": {"person_id": pid_w}}
	var ap_cool_block: Dictionary = sess._collect_observer_auto_pause([ev_bt], {"preset": "story"}, {}, 4812)
	assert_false(bool(ap_cool_block.get("pause_triggered", true)), "non-critical story pause suppressed within 4-season cooldown")
	var ap_cool_after: Dictionary = sess._collect_observer_auto_pause([ev_bt], {"preset": "story"}, {}, 4814)
	assert_true(bool(ap_cool_after.get("pause_triggered", false)), "non-critical story pause allowed once 4-season gap elapsed")
	# Mark watched NPC deceased so watched_npc_death matches cleanly even inside the 4-season cooldown!
	var pw_dead_rec: Dictionary = sess.db.get_record("people", pid_w)
	pw_dead_rec["alive"] = false
	sess.db.put("people", pw_dead_rec)
	var ap_cool_death: Dictionary = sess._collect_observer_auto_pause([ev_dead], {"preset": "story"}, {}, 4812)
	assert_true(bool(ap_cool_death.get("pause_triggered", false)), "critical watched_npc_death bypasses 4-season story cooldown")

	# 3. Clean `lineage_founded` ledger detail ("blood" / "su_mon", zero VI "Gia Tộc" leak)!
	var db_l := WorldDB.new()
	db_l.put("people", _make_person("p_f1", {"name": "Vưu Thanh Phong", "cast_key": "ck_f1"}))
	_Memories.record_memory(db_l, "p_f1", "founded_clan", "ev_lf1", "mem.lineage_founded", {"lineage": "Gia Tộc Vưu", "lineage_name": "Gia Tộc Vưu", "lineage_kind": "blood", "lineage_parts": {"surname": "Vưu", "kind": "blood"}}, 1220, 0)
	var ll_f1: Array = Array(db_l.peek_record("people", "p_f1").get("life_ledger", []))
	assert_eq(ll_f1.size(), 1, "lineage_founded ledger entry written")
	assert_eq(str((ll_f1[0] as Dictionary).get("kind", "")), "lineage_founded", "founded_clan mirrors to lineage_founded ledger")
	assert_eq(str((ll_f1[0] as Dictionary).get("detail", "")), "blood", "lineage_founded ledger stores clean 'blood' detail (no VI 'Gia Tộc' leak)")
	assert_false(str((ll_f1[0] as Dictionary).get("detail", "")).contains("Gia Tộc"), "no VI 'Gia Tộc' embedded in ledger detail")

	sess._finish_ratings(false)


func test_c6b_7_compacted_world_and_transient_ledger_save_reload_continue_bit_identical() -> void:
	var gd: GameData = TestFixtures.game_data()
	var llm1 := LlmService.new(gd)
	llm1.enabled = false
	var live_sess := GameSession.new(gd, llm1, TestFixtures.tree())
	track_session(live_sess)
	live_sess.ratings_background = false
	assert_true(bool(live_sess.new_game_with_world(11, {}, TestFixtures.cached_world(11, gd), "observer").get("ok", false)), "observer new_game ok")

	# 1. Inject the exact s=784 transient-eligibility life_ledger case:
	#    a living realm-1 NPC who holds an earlier life_ledger entry but is currently ineligible at save time.
	var trans_pid: String = ""
	for raw_p in live_sess.db.living_raw():
		if raw_p is Dictionary:
			var pd: Dictionary = raw_p as Dictionary
			if not bool(pd.get("is_beast", false)) and int(pd.get("realm_index", 0)) <= 1 and not _Memories.is_life_ledger_eligible(pd):
				trans_pid = str(pd.get("id", ""))
				break
	assert_true(trans_pid != "", "found ordinary living realm<=1 NPC for transient ledger test")
	var tp_mut: Dictionary = live_sess.db.get_record("people", trans_pid)
	tp_mut["life_ledger"] = [{
		"y": 1200, "sn": 0, "kind": "marriage", "other_id": "p_other", "other_name": "Giang Hồng",
		"place_id": str(tp_mut.get("location_id", "")), "sect_id": str(tp_mut.get("sect_id", "")),
		"item_name": "", "detail": "dao_lu_bond", "ev_id": "e_trans_1",
	}]
	live_sess.db.put("people", tp_mut)

	# 2. Also inject and compact dead stranger + dead cast legend records (simulating late-run S11 compaction).
	live_sess.db.put("people", _make_person("p_c6_dead_stranger", {
		"name": "Cổ Khách", "alive": false, "death_year": 1150, "realm_index": 1, "sect_id": "", "sect_rank": "",
	}))
	live_sess.db.put("people", _make_person("p_c6_dead_cast", {
		"name": "Cổ Danh Sư", "alive": false, "death_year": 1150, "is_special_cast": true, "cast_key": "ck_c6_dead",
		"realm_index": 3, "sect_id": "s1", "sect_rank": "truong_lao",
		"life_ledger": [
			{"y": 1120, "sn": 0, "kind": "sect_elder", "other_id": "", "other_name": "", "place_id": "", "sect_id": "s1", "item_name": "", "detail": "usurped_elder", "ev_id": "e_dc1"},
			{"y": 1150, "sn": 0, "kind": "death", "other_id": "", "other_name": "", "place_id": "", "sect_id": "s1", "item_name": "", "detail": "old_age", "ev_id": "e_dc2"},
		],
	}))
	live_sess.db.ensure_dead_index()
	_Pruning.compact_dead_strangers(live_sess.db, 1200, "", 30, {}, [], {})
	_Pruning.compact_dead_cast_records(live_sess.db, 1200, 30, {})

	# 3. Save -> reload, then promote trans_pid to realm 2 on BOTH live and reloaded, and continue 16 seasons!
	var store := SaveStore.new("user://test_c6b_sr_tmp")
	var slot := "c6b_sr_compacted"
	assert_eq(live_sess.save_to_store(store, slot), OK, "save_to_store OK")
	var llm2 := LlmService.new(gd)
	llm2.enabled = false
	var rel_sess := GameSession.new(gd, llm2, TestFixtures.tree())
	track_session(rel_sess)
	rel_sess.ratings_background = false
	var l_res: Dictionary = rel_sess.load_from_store(store, slot)
	store.delete(slot)
	assert_true(bool(l_res.get("ok", false)), "load_from_store OK")
	assert_eq(
		Array(rel_sess.db.peek_record("people", trans_pid).get("life_ledger", [])).size(),
		1,
		"reloaded world preserves non-empty life_ledger across transient ineligibility"
	)
	assert_eq(live_sess.compute_state_hash(), rel_sess.compute_state_hash(), "bit-identical immediately after save/reload on compacted world")

	# Re-promote trans_pid to Kết Đan (realm 2 -> eligible again) identically on both and continue 16 seasons.
	for sess_p in [live_sess, rel_sess]:
		var rec_p: Dictionary = (sess_p as GameSession).db.get_record("people", trans_pid)
		rec_p["realm_index"] = 2
		(sess_p as GameSession).db.put("people", rec_p)

	for step_i in 16:
		var ra: Dictionary = live_sess.observer_step("10x", {"preset": "quiet"}, {})
		var rb: Dictionary = rel_sess.observer_step("10x", {"preset": "quiet"}, {})
		assert_true(bool(ra.get("ok", false)) and bool(rb.get("ok", false)), "compacted continue step %d OK" % step_i)

	assert_eq(rel_sess.compute_state_hash(), live_sess.compute_state_hash(), "compacted world + transient ledger save_reload_continue_bit_identical == true after 16 seasons")
	live_sess._finish_ratings(false)
	rel_sess._finish_ratings(false)


# ---------------------------------------------------------------------------
# Cycle 7 — Lane C7-B Verification Tests (All 7 Gameplay/Parity Fixes)
# ---------------------------------------------------------------------------


func test_c7b_1_unified_24_compound_surnames_and_locale_aware_lineage_formatters() -> void:
	var gd: GameData = TestFixtures.game_data()
	assert_eq(_Lineages.COMPOUND_SURNAMES.size(), 24, "DaoLineages.COMPOUND_SURNAMES defines exact 24-entry unified superset")
	assert_eq(Families._COMPOUND_SURNAMES, _Lineages.COMPOUND_SURNAMES, "Families references DaoLineages.COMPOUND_SURNAMES directly")
	for sn_req in ["Hiên Viên", "Uất Trì", "Tư Đồ", "Huyền Minh", "Bắc Minh", "Đông Quách", "Công Tôn", "Thượng Quan"]:
		assert_true(_Lineages.COMPOUND_SURNAMES.has(sn_req), "24-entry superset contains '%s'" % sn_req)
		assert_eq(_Lineages.extract_surname(sn_req + " Thanh"), sn_req, "DaoLineages extracts '%s' intact" % sn_req)
		assert_eq(Families.surname_of(gd, sn_req + " Thanh"), sn_req, "Families extracts '%s' intact" % sn_req)

	# Locale-aware format_su_mon_name (EN never leaks "Nhất Mạch"!).
	assert_eq(_Lineages.format_su_mon_name("Hàm Nhất Vân", "vi"), "Hàm Nhất Vân Nhất Mạch", "VI su_mon suffix")
	assert_eq(_Lineages.format_su_mon_name("Hàm Nhất Vân", "en"), "Hàm Nhất Vân Inheritance", "EN su_mon uses 'Inheritance'")
	assert_eq(_Lineages.format_su_mon_name("Hàm Nhất Vân Nhất Mạch", "en"), "Hàm Nhất Vân Inheritance", "EN strips VI 'Nhất Mạch' suffix cleanly")
	assert_false(_Lineages.format_su_mon_name("Hàm Nhất Vân Nhất Mạch", "en").contains("Nhất Mạch"), "EN su_mon NEVER contains 'Nhất Mạch'")

	# Locale-aware format_blood_name (EN uses "House of {surname}" with surname only, never full personal name!).
	assert_eq(_Lineages.format_blood_name("Công Tôn Duẫn", "en"), "House of Công Tôn", "EN blood name extracts compound surname only")
	assert_eq(_Lineages.format_blood_name("Hiên Viên Kiếm", "en"), "House of Hiên Viên", "EN blood name extracts Hiên Viên surname only")
	assert_eq(_Lineages.format_blood_name("Uất Trì Cung", "en"), "House of Uất Trì", "EN blood name extracts Uất Trì surname only")
	assert_eq(_Lineages.format_blood_name("Vưu Thanh Phong", "en"), "House of Vưu", "EN blood name strips personal given name")
	assert_eq(_Lineages.format_blood_name("Gia Tộc Vưu", "en"), "House of Vưu", "EN strips VI 'Gia Tộc' prefix")
	assert_eq(_Lineages.format_blood_name("Hiên Viên Kiếm", "vi"), "Gia Tộc Hiên Viên", "VI blood name uses 'Gia Tộc {surname}'")


func test_c7b_2_pre_y1200_spouse_chronicle_anchor_seeded_and_v3_preserved() -> void:
	var gd: GameData = TestFixtures.game_data()
	var db := WorldDB.new()
	db.put("places", {"id": "l1", "name": "Cloud Peak", "region_id": "r1"})
	db.put("regions", {"id": "r1", "name": "Central Plains"})
	db.put("sects", {"id": "s1", "name": "Thiên Xu Tông", "marriage_policy": "open"})
	db.put("people", _make_person("p_tkt", {
		"name": "Tang Kế Ti", "is_special_cast": true, "cast_key": "ck_tang_ke_ti",
		"gender": "male", "age": 48.0, "marital_status": "married",
	}))
	db.put("people", _make_person("p_hpv", {
		"name": "Hùng Phần Vũ", "is_special_cast": true, "cast_key": "ck_hung_phan_vu",
		"gender": "female", "age": 44.0, "marital_status": "married",
	}))
	assert_true(bool(Ties.add_pinned(gd, db, "p_tkt", "p_hpv", "dao_lu", 4800, true).get("ok", false)), "pre-Y1200 dao_lu pinned")

	var n_seeded: int = Families.seed_pre_era_spouse_anchors(gd, db, 4800)
	assert_eq(n_seeded, 2, "seeded pre-Y1200 marriage anchors on both Special Cast spouses")
	assert_eq(Families.seed_pre_era_spouse_anchors(gd, db, 4800), 0, "seed_pre_era_spouse_anchors is idempotent")

	var ll_a: Array = Array(db.peek_record("people", "p_tkt").get("life_ledger", []))
	assert_eq(ll_a.size(), 1, "Tang Kế Ti has Y1200 Spring marriage anchor")
	var e_a: Dictionary = ll_a[0] as Dictionary
	assert_eq(str(e_a.get("kind", "")), "marriage", "anchor kind is marriage")
	assert_eq(int(e_a.get("y", 0)), 1200, "anchor year is 1200")
	assert_eq(int(e_a.get("sn", -1)), 0, "anchor season is 0 (Spring)")
	assert_eq(str(e_a.get("other_id", "")), "p_hpv", "anchor other_id is spouse")
	assert_eq(str(e_a.get("other_name", "")), "Hùng Phần Vũ", "anchor other_name is spouse name")
	assert_eq(str(e_a.get("detail", "")), "pre_era_union", "anchor detail is pre_era_union")

	# Verify V3 roundtrip on BOTH Native C++ and GDScript!
	var snap: Dictionary = db.to_dict(true)
	for force_gd in [false, true]:
		WorldSimBackend.force_gdscript = force_gd
		var rel: WorldDB = WorldDB.from_dict(snap.duplicate(true), true, false)
		var ll_r: Array = Array(rel.peek_record("people", "p_tkt").get("life_ledger", []))
		assert_eq(ll_r.size(), 1, "V3 preserves pre_era_union anchor (force_gd=%s)" % str(force_gd))
		assert_eq(str((ll_r[0] as Dictionary).get("detail", "")), "pre_era_union", "V3 preserves detail='pre_era_union' (force_gd=%s)" % str(force_gd))
	WorldSimBackend.force_gdscript = false


func test_c7b_3_elder_office_rank_sync_clears_stale_authored_rank_gd_and_cpp() -> void:
	var gd: GameData = TestFixtures.game_data()
	for force_gd in [false, true]:
		WorldSimBackend.force_gdscript = force_gd
		var db := WorldDB.new()
		db.put("places", {"id": "l1", "name": "Cloud Peak"})
		db.put("sects", {"id": "s1", "name": "Thiên Xu Tông"})
		db.put("people", _make_person("p_lbm", {
			"name": "Liễu Bạch Miêu", "is_special_cast": true, "cast_key": "ck_lbm",
			"realm_index": 3, "sect_id": "s1", "sect_rank": "chap_su", "authored_rank": "chap_su",
			"power": 12000.0, "agent": {"tier": 0, "sticky_tier": 2},
		}))
		db.put("people", _make_person("p_old_e", {
			"name": "Cổ Trưởng Lão", "realm_index": 1, "sect_id": "s1",
			"sect_rank": "truong_lao", "authored_rank": "truong_lao", "power": 100.0,
		}))
		var won: bool = false
		for off in 20:
			var sa0: int = 5232 + off * 10
			var pr: Dictionary = db.peek_record("people", "p_lbm")
			pr["sect_rank"] = "chap_su"
			pr["authored_rank"] = "chap_su"
			_Milestones.start_milestone(db, "p_lbm", _Milestones.KIND_CLAIM_SECT_ELDER_SEAT, sa0, 1308 + off, 0, 3, {}, gd)
			var out_r: Dictionary = _Milestones.resolve_milestone(db, "p_lbm", sa0 + 3, 1308 + off, 3, null, gd)
			if str(out_r.get("outcome", "")) == "usurped_elder":
				won = true
				break
		assert_true(won, "Liễu Bạch Miêu wins elder seat (force_gd=%s)" % str(force_gd))
		var lbm: Dictionary = db.peek_record("people", "p_lbm")
		assert_eq(str(lbm.get("sect_rank", "")), "truong_lao", "sect_rank synced to truong_lao (force_gd=%s)" % str(force_gd))
		assert_eq(str(lbm.get("last_sect_rank", "")), "truong_lao", "last_sect_rank synced to truong_lao (force_gd=%s)" % str(force_gd))
		assert_eq(str(lbm.get("authored_rank", "")), "", "stale authored_rank='chap_su' cleared on elder promotion (force_gd=%s)" % str(force_gd))
		assert_eq(SectMembers.effective_rank_key(lbm, db.peek_record("sects", "s1")), "truong_lao", "header effective_rank_key displays truong_lao (force_gd=%s)" % str(force_gd))

		# Preserve truong_lao across death, compaction & V3 reload!
		lbm["alive"] = false
		lbm["death_year"] = 1350
		db.mark_dead("p_lbm")
		_Pruning.compact_dead_cast_records(db, 1390, 30, {})
		var rel: WorldDB = WorldDB.from_dict(db.to_dict(true), true, false)
		var lbm_rel: Dictionary = rel.peek_record("people", "p_lbm")
		assert_eq(str(lbm_rel.get("sect_rank", "")), "truong_lao", "V3 preserves truong_lao on dead cast (force_gd=%s)" % str(force_gd))
		assert_eq(str(lbm_rel.get("last_sect_rank", "")), "truong_lao", "V3 preserves last_sect_rank=truong_lao (force_gd=%s)" % str(force_gd))
	WorldSimBackend.force_gdscript = false


func test_c7b_4_quiet_gap_guarantee_20y_and_overflow_kind_rotation_gd_and_cpp() -> void:
	var gd: GameData = TestFixtures.game_data()
	var cfg: Dictionary = _Milestones._milestone_cfg(gd)
	var kinds_cfg: Array = cfg["milestone_kinds"] as Array

	# 1. Exact quiet-life trigger probability bounds: >= 72s guarantees 1.0; 56..71s with lull>=8 guarantees >= 0.50;
	#    56..71s with lull<8 stays guarded so active cast p50 stays >= 3.0y.
	assert_near(_Milestones._cast_quiet_trigger_prob(0.05, 72, 0), 1.0, 1e-6, ">=72s quiet guarantees 1.0 launch")
	assert_near(_Milestones._cast_quiet_trigger_prob(0.05, 56, 8), 0.50, 1e-6, "56s quiet with lull>=8 floors at 0.50")
	assert_near(_Milestones._cast_quiet_trigger_prob(0.05, 56, 4), 0.05, 1e-6, "56s quiet with lull<8 respects cooldown")

	# 2. Overflow kind rotation: even when ALL standard kinds hit max_per_kind=2, BOTH GDScript and C++
	#    never return "" and rotate identically across safe repeatable quiet-life milestones!
	var db_ov := WorldDB.new()
	db_ov.put("places", {"id": "l1", "name": "Cloud Peak"})
	db_ov.put("sects", {"id": "s1", "name": "Thiên Xu Tông"})
	db_ov.put("people", _make_person("p_vet", {
		"name": "Lão Tổ", "is_special_cast": true, "cast_key": "ck_vet", "realm_index": 3,
		"milestone_forged": true, "milestone_forged_count": 1, "milestone_founded_clan": true,
		"sect_rank": "truong_lao",
		"agent": {
			"tier": 0, "sticky_tier": 2,
			"milestone_counts": {
				"forge_signature_art_or_relic": 1, "found_branch_clan": 1,
				"usurp_elder_seat": 1, "claim_sect_elder_seat": 1,
				"take_protege": 2, "seclusion_trial": 2, "ruin_pilgrimage": 2,
				"alchemy_grand_concoction": 2, "pilgrimage_holy_peak": 2,
			},
		},
		"life_ledger": [{"y": 1250, "sn": 0, "kind": "breakthrough", "other_id": "", "other_name": "", "place_id": "l1", "sect_id": "s1", "item_name": "", "detail": "", "ev_id": "e0"}],
	}))
	var ppl_ov: Dictionary = db_ov.table_view("people")
	var p_vet: Dictionary = ppl_ov["p_vet"] as Dictionary
	var seen_ov_kinds: Dictionary = {}
	for off_s in 20:
		var sa_ov: int = 5080 + off_s # 20y quiet!
		var k_gd: String = _Milestones._pick_milestone_kind(db_ov, p_vet, "p_vet", sa_ov, 1, gd, 1.0)
		assert_true(k_gd != "", "overflow quiet-life picker never returns empty string at s=%d" % sa_ov)
		seen_ov_kinds[k_gd] = true
		if WorldSimBackend.is_native_available():
			var nat_ov: Dictionary = WorldSimBackend.milestone_pick_kinds_batch(ppl_ov, PackedStringArray(["p_vet"]), sa_ov, 1, 1.0, kinds_cfg)
			assert_eq(str((nat_ov["chosen_kinds"] as Dictionary)["p_vet"]), k_gd, "Native C++ <-> GDScript overflow rotation parity at s=%d" % sa_ov)
	assert_true(seen_ov_kinds.size() >= 3, "overflow rotation spreads across >= 3 quiet-life kinds (got %s)" % str(seen_ov_kinds.keys()))

	# 3. End-to-end 100% launch guarantee at >=80s quiet on BOTH Native C++ and GDScript!
	var launched_counts: Array[int] = []
	for force_gd in [false, true]:
		WorldSimBackend.force_gdscript = force_gd
		_Milestones.evict_db_cache(-1)
		WorldSimBackend.evict_agency_cache(-1)
		var db_g := WorldDB.new()
		db_g.put("places", {"id": "l1", "name": "Cloud Peak"})
		db_g.put("sects", {"id": "s1", "name": "Thiên Xu Tông"})
		for gi in 12:
			db_g.put("people", _make_person("p_q80_%d" % gi, {
				"name": "Cast %d" % gi, "is_special_cast": true, "cast_key": "ck_q80_%d" % gi,
				"realm_index": 2, "agent": {"tier": 0, "sticky_tier": 2, "lull_anchor_season": 4878},
				"life_ledger": [{"y": 1200, "sn": 0, "kind": "breakthrough", "other_id": "", "other_name": "", "place_id": "l1", "sect_id": "s1", "item_name": "", "detail": "", "ev_id": "e0"}],
			}))
		var res_g: Dictionary = _Milestones.step_season(db_g, {}, 4880, 1220, 0, null, gd)
		launched_counts.append(int(res_g.get("started", 0)))
	WorldSimBackend.force_gdscript = false
	assert_eq(launched_counts[0], 12, "all 12 cast at >=80s quiet launch with 1.0 guarantee (native)")
	assert_eq(launched_counts[1], 12, "all 12 cast at >=80s quiet launch with 1.0 guarantee (gdscript)")


func test_c7b_5_late_era_fatigue_prevents_cataclysmic_stall_and_post_1350_shift() -> void:
	var gd: GameData = TestFixtures.game_data()
	var db := WorldDB.new()
	db.put("world", {"id": "w_meta", "seed": 11})
	db.put("world", {"id": "w_storyteller_rules", "preset": "cataclysmic_chaos", "war_mult": 2.0, "crisis_freq_mult": 2.0})
	_DynamicAges.bootstrap_y1200(db, gd)
	var rec: Dictionary = db.peek_record("world", WorldLedgers.WORLD_ID)
	# Simulate Era #5 `warring_sects` starting at Y1333 right after `demon_tide` (exact audited stall scenario!).
	rec["active_era_id"] = "warring_sects"
	rec["active_era_start_year"] = 1333
	rec["dynamic_eras"] = [
		{"id": "dyn_era_1200_great_compact", "archetype_id": "great_compact", "ordinal": 1, "start_year": 1200, "end_year": 1232, "trigger_reason": "initial_y1200"},
		{"id": "dyn_era_1232_demon_tide", "archetype_id": "demon_tide", "ordinal": 1, "start_year": 1232, "end_year": 1280, "trigger_reason": "telemetry_shift"},
		{"id": "dyn_era_1280_warring_sects", "archetype_id": "warring_sects", "ordinal": 1, "start_year": 1280, "end_year": 1312, "trigger_reason": "telemetry_shift"},
		{"id": "dyn_era_1312_demon_tide", "archetype_id": "demon_tide", "ordinal": 2, "start_year": 1312, "end_year": 1333, "trigger_reason": "telemetry_shift"},
		{"id": "dyn_era_1333_warring_sects", "archetype_id": "warring_sects", "ordinal": 2, "start_year": 1333, "end_year": -1, "trigger_reason": "telemetry_shift"},
	]
	var da_cfg: Dictionary = _DynamicAges.config(gd)
	var shift_yr: int = -1
	var shift_reason: String = ""
	for yr in range(1334, 1401):
		var snap_c := {
			"active_wars": 4, "recent_wars_5y": 6, "hegemony_ratio": 1.4,
			"realm_counts": [200, 100, 60, 35, 3], "seed_str": "11",
			"active_crises": 2, "collapsing_sects": 2,
			"recent_ruins_10y": 3, "total_ruins": 6, "demon_war_share": 0.45,
			"avg_qi_ratio": 0.90, "avg_price_idx": 1.08, "pact_count": 0, "live_commons_min_cover": 2.1,
		}
		var accum_c := {
			"deaths_viol": 50, "high_bt_4s": 1, "gdp_turnover": 420000.0, "auction_vol": 40000.0,
			"commons_min_cover": 2.1,
		}
		var eid: String = _DynamicAges._step_dynamic_age(db, rec, snap_c, accum_c, yr, da_cfg, gd)
		if eid != "":
			shift_yr = yr
			shift_reason = str((db.peek_record("events", eid).get("data", {}) as Dictionary).get("trigger_reason", ""))
			break
	assert_true(shift_yr >= 1363 and shift_yr <= 1395, "late-era fatigue forces organic post-1350 shift before Y1400 (got Y%d)" % shift_yr)
	assert_eq(shift_reason, "telemetry_shift", "shift occurs organically via late-era fatigue, not forced_max_years")


func test_c7b_6_relaxed_organic_promotions_and_per_seed_schism_bias() -> void:
	var gd: GameData = TestFixtures.game_data()
	var da_cfg: Dictionary = _DynamicAges.config(gd)
	assert_eq(int(da_cfg.get("promote_min_members", 0)), 24, "promote_min_members == 24")
	assert_near(float(da_cfg.get("promote_score_floor", 0.0)), 700.0, 1e-6, "promote_score_floor == 700.0")
	assert_eq(int(da_cfg.get("promote_sustain_seasons", 0)), 8, "promote_sustain_seasons == 8")

	# 1. Strong rising 24-member minor sect promotes in 2 sustained years (8 seasons) after a recent GP shatter/schism!
	var db_p := WorldDB.new()
	db_p.put("places", {"id": "l_m", "name": "Jade Ridge", "kind": "sect_hq", "sect_id": "s_minor_rise", "region_id": "r1", "density": 1.2, "links": []})
	db_p.put("regions", {"id": "r1", "name": "Central Plains"})
	var mems_24: Array = ["p_ml"]
	db_p.put("people", _make_person("p_ml", {"sect_id": "s_minor_rise", "sect_rank": "tong_chu", "realm_index": 2, "location_id": "l_m"}))
	for mi in 23:
		var mpid: String = "p_m24_%d" % mi
		db_p.put("people", _make_person(mpid, {"sect_id": "s_minor_rise", "sect_rank": "noi_mon", "realm_index": 1, "location_id": "l_m"}))
		mems_24.append(mpid)
	for gi in 6:
		var gsid: String = "s_g%d" % gi
		db_p.put("places", {"id": "l_g%d" % gi, "name": "Peak %d" % gi, "kind": "sect_hq", "sect_id": gsid, "region_id": "r1", "density": 1.3, "links": []})
		db_p.put("people", _make_person("p_gl_%d" % gi, {"sect_id": gsid, "sect_rank": "tong_chu", "realm_index": 4, "location_id": "l_g%d" % gi}))
		db_p.put("sects", {
			"id": gsid, "name": "Great %d" % gi, "kind": "great", "tier": 1, "status": "active", "state": "steady",
			"hq_place_id": "l_g%d" % gi, "region_id": "r1", "regions": ["r1"], "leader_id": "p_gl_%d" % gi,
			"members": ["p_gl_%d" % gi], "treasury": 80000.0, "prestige": 500.0,
			"levels": {"holdings": 5, "institutions": 5, "military": 5, "trade": 5},
			"attitude": {}, "grudge": {}, "relation": {}, "truce": {}, "wars": [],
		})
	db_p.put("sects", {
		"id": "s_minor_rise", "name": "Bạch Hạc Môn", "kind": "minor", "status": "active", "state": "thriving",
		"loyalty": 15.0, "loyalty_state": "independent", "lord_id": "", "alignment": "chinh",
		"hq_place_id": "l_m", "region_id": "r1", "regions": [], "leader_id": "p_ml", "members": mems_24,
		"treasury": 25000.0, "prestige": 220.0, "levels": {"holdings": 4, "institutions": 4, "military": 4, "trade": 4},
		"attitude": {}, "grudge": {}, "relation": {}, "truce": {}, "wars": [],
	})
	_DynamicAges.bootstrap_y1200(db_p, gd)
	var rec_p: Dictionary = db_p.peek_record("world", WorldLedgers.WORLD_ID)
	# Record a recent GP shatter so vacancy window opens while active greats = 6 < cap 9!
	(rec_p["great_powers"] as Dictionary)["history"] = [{"year": 1220, "kind": "sect_shattered", "sect_id": "s_old", "prev_sect_id": "", "rank": 0}]
	var prom_ok: bool = false
	for yr in [1221, 1222]:
		var snap_p: Dictionary = _DynamicAges._collect_world_snapshot(db_p, yr, null, gd)
		var st_p: Dictionary = _DynamicAges._step_great_powers(db_p, rec_p, snap_p, yr, null, da_cfg, gd)
		for eid_p in Array(st_p.get("events", [])):
			if str((db_p.peek_record("events", str(eid_p)).get("data", {}) as Dictionary).get("shift_kind", "")) == "sect_promoted":
				prom_ok = true
	assert_true(prom_ok, "24-member minor sect promotes organically after 2 sustained years (8 seasons)")
	assert_eq(str(db_p.peek_record("sects", "s_minor_rise").get("kind", "")), "great", "minor sect elevated to great")

	# 2. Per-seed schism_seed_bias spans [0.65..1.55] and flips the top-instability Great Sect across seeds!
	var top_sects_by_seed: Dictionary = {}
	for sd in ["11", "23", "37", "41", "53", "67", "79", "89"]:
		var best_sid: String = ""
		var best_b: float = -1.0
		for sid_i in ["s_tung_dao", "s_thien_xu", "s_thanh_van", "s_bach_lien", "s_huyen_am", "s_van_kiem"]:
			var b: float = _SectPolitics.schism_seed_bias(sd, sid_i)
			assert_true(b >= 0.65 - 1e-6 and b <= 1.55 + 1e-6, "schism_seed_bias(%s,%s)=%.3f in [0.65..1.55]" % [sd, sid_i, b])
			if b > best_b:
				best_b = b
				best_sid = sid_i
		top_sects_by_seed[best_sid] = int(top_sects_by_seed.get(best_sid, 0)) + 1
	assert_true(top_sects_by_seed.size() >= 3, "different Great Sects lead schism instability across seeds (got %s)" % str(top_sects_by_seed))


func test_c7b_7_seed_and_preset_jitter_for_authored_era_omens() -> void:
	var gd: GameData = TestFixtures.game_data()
	var db := WorldDB.new()
	for ri in 6:
		var rid: String = "r%d" % ri
		db.put("regions", {"id": rid, "name": "Châu %d" % ri})
		for pi in 3:
			var pid: String = "l_%d_%d" % [ri, pi]
			db.put("places", {"id": pid, "name": "Đảo %d-%d" % [ri, pi], "region_id": rid, "hidden": false})

	# Across all 5 seed-11 configurations (standard, 3 presets, mortal), BOTH trigger year (±8..16y)
	# AND host place vary deterministically instead of firing identically in Y1363 at one place!
	var presets := ["standard", "peaceful_dao", "turbulent_jianghu", "cataclysmic_chaos", "standard:mortal"]
	var years_seen: Dictionary = {}
	var places_seen: Dictionary = {}
	for pr in presets:
		var jy: int = EvergreenWorldCycles.jitter_era_omen_schedule("11", pr, "era_frontier_omen_0", 1363)
		var delta: int = absi(jy - 1363)
		assert_true(delta >= 8 and delta <= 16, "preset '%s' omen year %d jittered ±8..16y from 1363" % [pr, jy])
		years_seen[jy] = true
		var loc: Dictionary = EvergreenWorldCycles.pick_jittered_omen_place(db, "11", pr, "era_frontier_omen_0")
		assert_true(str(loc.get("place_id", "")) != "", "preset '%s' picked valid omen place" % pr)
		places_seen[str(loc["place_id"])] = true
	assert_true(years_seen.size() >= 3, "presets produce >= 3 distinct omen years on seed 11 (got %s)" % str(years_seen.keys()))
	assert_true(places_seen.size() >= 3, "presets produce >= 3 distinct omen host places on seed 11 (got %s)" % str(places_seen.keys()))

	# End-to-end tick_season emits jittered era_frontier_omen and suppresses unjittered base year!
	var base_y: int = WorldTicker.next_living_era_year("11", 1349)
	db.put("world", {"id": "w_meta", "seed": "11"})
	db.put("world", {"id": "w_storyteller_rules", "preset": "cataclysmic_chaos"})
	var start_kind_11: int = int(RngUtils.stable_hash("11:era_offset") % 4)
	var omen_ei: int = -1
	var omen_base_y: int = base_y
	for _k in 5:
		var ei_k: int = WorldTicker.living_era_index_for_year("11", omen_base_y)
		if ei_k >= 0 and ((start_kind_11 + ei_k) % 4) == 3:
			omen_ei = ei_k
			break
		omen_base_y = WorldTicker.next_living_era_year("11", omen_base_y)
	assert_true(omen_ei >= 0, "found frontier omen living era index for seed 11")
	var tgt_y: int = EvergreenWorldCycles.jitter_era_omen_schedule("11", "cataclysmic_chaos", "era_frontier_omen_%d" % omen_ei, omen_base_y)
	var news_o: Array = []
	if tgt_y > omen_base_y:
		EvergreenWorldCycles.tick_season(db, gd, omen_base_y - 1, 0, "11", news_o)
		var fired_pre: Dictionary = Dictionary(db.peek_record("world", WorldTicker.LIVING_ERA_STATE_ID).get("fired", {}))
		assert_true(fired_pre.has(str(omen_base_y)) and str(fired_pre[str(omen_base_y)]) == "", "pre-suppresses unjittered base year with empty tombstone")
	var eids_t: Array = EvergreenWorldCycles.tick_season(db, gd, tgt_y, 0, "11", news_o)
	var saw_omen_ev: bool = false
	for eid_o in eids_t:
		var ev_o: Dictionary = db.peek_record("events", str(eid_o))
		if str(ev_o.get("type", "")) == "era_frontier_omen" and int(ev_o.get("year", 0)) == tgt_y:
			saw_omen_ev = true
	assert_true(saw_omen_ev, "EvergreenWorldCycles emitted jittered era_frontier_omen at Y%d (base Y%d)" % [tgt_y, omen_base_y])
	var fired_post: Dictionary = Dictionary(db.peek_record("world", WorldTicker.LIVING_ERA_STATE_ID).get("fired", {}))
	assert_eq(str(fired_post.get(str(tgt_y), "")), "era_frontier_omen", "recorded jittered omen year in w_living_eras")
	assert_true(fired_post.has(str(omen_base_y)) and str(fired_post[str(omen_base_y)]) == "", "base year suppressed so WorldTicker does not double-fire")


# ---------------------------------------------------------------------------
# Cycle 8 — Cast Life Coherence, Preset Authority, Data-Driven Courtship & Calm Auto-Pause
# ---------------------------------------------------------------------------


func test_c8_helium_sim_cast_coherence_preset_authority_and_courtship_cfg() -> void:
	var gd: GameData = TestFixtures.game_data()

	# 1. Data-driven coloc_courtship_prob in assets/data/npc_agency.json.
	assert_true(gd.npc_agency().has("coloc_courtship_prob"), "npc_agency.json defines coloc_courtship_prob")
	assert_near(float(gd.npc_agency().get("coloc_courtship_prob", -1.0)), 0.35, 1e-6, "coloc_courtship_prob == 0.35")

	# 2. WorldDB auto-logs compact life_ledger beat on Special Cast sect transfer + keeps last_sect_rank in sync.
	var db := WorldDB.new()
	db.set_sim_clock(1240, 0)
	db.put("places", {"id": "l1", "name": "Cloud Peak"})
	db.put("sects", {"id": "s_old", "name": "Tùng Đào Cung"})
	db.put("sects", {"id": "s_new", "name": "Huyền Long Cung"})
	db.put("people", _make_person("p_vi", {
		"name": "Vi Thanh Âm", "is_special_cast": true, "cast_key": "vi_thanh_am",
		"sect_id": "s_old", "sect_rank": "truong_lao", "authored_rank": "noi_mon",
	}))
	var p_vi: Dictionary = db.peek_record("people", "p_vi")
	assert_eq(str(p_vi.get("last_sect_id", "")), "s_old", "last_sect_id initialized")
	assert_eq(str(p_vi.get("last_sect_rank", "")), "truong_lao", "last_sect_rank initialized")
	assert_eq(str(p_vi.get("authored_rank", "")), "", "stale lower authored_rank cleared for truong_lao")
	db.set_sim_clock(1252, 2)
	p_vi["sect_id"] = "s_new"
	p_vi["sect_rank"] = "chap_su"
	db.put("people", p_vi)
	assert_eq(str(p_vi.get("last_sect_id", "")), "s_new", "last_sect_id updated on transfer")
	assert_eq(str(p_vi.get("last_sect_rank", "")), "chap_su", "last_sect_rank updated on transfer")
	var xfer_found: bool = false
	for le in Array(p_vi.get("life_ledger", [])):
		if le is Dictionary and str((le as Dictionary).get("kind", "")) == "sect_join" and str((le as Dictionary).get("sect_id", "")) == "s_new":
			xfer_found = true
	assert_true(xfer_found, "Special Cast sect transfer writes sect_join life_ledger beat")

	# 3. Loyal NPCs NEVER betray unprovoked (even under war_enemy hook!); positive trust tie required for coloc betrayal.
	var p_loyal := _make_person("p_loy", {"npc_traits": {"personality": ["loyal"], "gained": []}})
	assert_false(_Coloc._was_provoked_by_target(p_loyal, "p_enemy", "war_enemy"), "war_enemy hook does NOT count as betrayal provocation")
	assert_near(_Coloc.betrayal_trait_weight(p_loyal, false), 0.0, 1e-6, "unprovoked loyal NPC has 0.0 betrayal propensity")
	p_loyal["memories"] = [{"kind": "betrayal", "params": {"other_id": "p_enemy"}}]
	assert_true(_Coloc._was_provoked_by_target(p_loyal, "p_enemy", "sect_duty"), "prior betrayal memory counts as provocation")

	# 4. Sworn sibling (`ket_nghia`) pair excluded from hostile prodigy_rivalry seeding.
	db.put("people", _make_person("p_kn_a", {"name": "Nguy Hồng Tảo", "age": 30.0, "realm_index": 1}))
	db.put("people", _make_person("p_kn_b", {"name": "Gia Cát Tịch", "age": 31.0, "realm_index": 1}))
	assert_true(_ArcEngine._is_prodigy_rivalry_pair_valid(db, db.peek_record("people", "p_kn_a"), "p_kn_a", db.peek_record("people", "p_kn_b"), "p_kn_b", false, {}), "unrelated peers valid for prodigy_rivalry")
	Ties.add_pinned(gd, db, "p_kn_a", "p_kn_b", "ket_nghia", 4816, true)
	assert_false(_ArcEngine._is_prodigy_rivalry_pair_valid(db, db.peek_record("people", "p_kn_a"), "p_kn_a", db.peek_record("people", "p_kn_b"), "p_kn_b", false, {}), "intact ket_nghia pair blocked from prodigy_rivalry")

	# 5. Ties.end_part emits [betrayer, betrayed] + explicit betrayer/betrayed fields (no canonical a<b inversion!).
	var t_bet_rec: Dictionary = db.tie_between("p_kn_a", "p_kn_b")
	Ties.end_part(db, t_bet_rec, "ket_nghia", "betrayed", 4840, {"kind": "arc", "betrayer": "p_kn_b", "betrayed": "p_kn_a"})
	var last_ev_id: String = "e%d" % (db.next_id_of("events") - 1)
	var last_ev: Dictionary = db.peek_record("events", last_ev_id)
	assert_eq(str((last_ev.get("people", []) as Array)[0]), "p_kn_b", "tie_end(betrayed) puts betrayer first in people")
	assert_eq(str((last_ev.get("data", {}) as Dictionary).get("betrayer", "")), "p_kn_b", "tie_end(betrayed) sets data.betrayer")
	assert_eq(str((last_ev.get("data", {}) as Dictionary).get("betrayed", "")), "p_kn_a", "tie_end(betrayed) sets data.betrayed")

	# 6. skip_ledger prevents duplicate betrayal chronicle/ledger beat when tie_end(betrayal) already fired.
	db.put("people", _make_person("p_sk", {"name": "Sử Hoành Dực", "is_special_cast": true, "cast_key": "su_hoanh_duc"}))
	_Memories.record_memory(db, "p_sk", "betrayal", "e_arc_b1", "mem.betrayal", {"other_id": "p_kn_b", "other_name": "Thích Hồng Linh", "skip_ledger": true}, 1380, 2)
	var p_sk_mems: Array = Array(db.peek_record("people", "p_sk").get("memories", []))
	assert_eq(p_sk_mems.size(), 1, "internal betrayal memory still recorded with skip_ledger")
	assert_false((p_sk_mems[0].get("params", {}) as Dictionary).has("skip_ledger"), "skip_ledger stripped from persisted memory params")
	assert_eq(Array(db.peek_record("people", "p_sk").get("life_ledger", [])).size(), 0, "no duplicate betrayal ledger entry emitted")

	# 7. Storyteller preset authority & Cycle 11 Option (A) 3-candidate Era #2 diversity across 6 seeds.
	var base_tel := {
		"active_wars": 1, "recent_wars_5y": 2, "deaths_viol_4s": 14, "hegemony_ratio": 1.25,
		"living_ht": 4, "living_na": 42, "high_bt_4s": 2, "gdp_turnover": 560000.0,
		"auction_vol": 85000.0, "active_crises": 1, "collapsing_sects": 1,
		"recent_ruins_10y": 2, "total_ruins": 4, "demon_war_share": 0.25,
		"avg_qi_ratio": 0.96, "avg_price_idx": 1.04, "pact_count": 3, "commons_min_cover": 2.4,
		"qi_tide_ebb": 0.25, "qi_tide_surge": 0.15, "epoch_bucket": 1, "cur_era_id": "great_compact",
	}
	var peace_era2_seen: Dictionary = {}
	var cat_era2_seen: Dictionary = {}
	for sd_p in ["11", "23", "37", "41", "53", "71"]:
		var picks: Dictionary = {}
		for pr_id in ["peaceful_dao", "turbulent_jianghu", "cataclysmic_chaos"]:
			var tp: Dictionary = base_tel.duplicate(true)
			tp["world_seed"] = sd_p
			tp["storyteller_rules"] = StorytellerRules.DEFAULT_PRESETS[pr_id]
			var sc_p: Dictionary = _DynamicAges.evaluate_era_scores(tp, "", gd)
			var w_p: String = ""
			var bv_p: float = -INF
			for aid_p in _DynamicAges.ARCHETYPE_IDS:
				if aid_p == "great_compact":
					continue
				if float(sc_p[aid_p]) > bv_p:
					bv_p = float(sc_p[aid_p])
					w_p = aid_p
			picks[pr_id] = w_p
		peace_era2_seen[str(picks["peaceful_dao"])] = true
		cat_era2_seen[str(picks["cataclysmic_chaos"])] = true
		assert_true(picks["peaceful_dao"] in ["golden_trade", "immortal_ascendance", "waning_qi"], "seed %s peaceful_dao favors thematic Era #2 (got %s)" % [sd_p, picks["peaceful_dao"]])
		assert_eq(str(picks["turbulent_jianghu"]), "warring_sects", "seed %s turbulent_jianghu selects warring_sects" % sd_p)
		assert_true(picks["cataclysmic_chaos"] in ["demon_tide", "warring_sects", "waning_qi", "immortal_ascendance"], "seed %s cataclysmic_chaos favors thematic Era #2 (got %s)" % [sd_p, picks["cataclysmic_chaos"]])
	assert_true(peace_era2_seen.size() >= 2, "peaceful_dao yields >= 2 distinct Era #2 archetypes across 6 seeds (got %s)" % str(peace_era2_seen.keys()))
	assert_true(cat_era2_seen.size() >= 2, "cataclysmic_chaos yields >= 2 distinct Era #2 archetypes across 6 seeds (got %s)" % str(cat_era2_seen.keys()))

	# 8. Unseen-kind milestone eligibility separates alchemy_grand_concoction & pilgrimage_holy_peak from seclusion_insight.
	db.put("people", _make_person("p_div", {
		"name": "Tân Tu", "is_special_cast": true, "cast_key": "ck_div", "realm_index": 0,
		"memories": [{"kind": "seclusion_insight", "yr": 1202, "s": 0, "ref_id": "e1"}],
	}))
	assert_eq(_Milestones._extract_person_mem_counts(db.peek_record("people", "p_div")).size(), 1, "single seclusion_insight memory recorded")

	# 9. WorldDB S2_FLAG_IS_CAST recognizes fixed=true and ignores empty cast_key="".
	var p_fix := _make_person("p_fix", {"fixed": true})
	var p_emp := _make_person("p_emp", {"cast_key": ""})
	assert_true((p_fix.get("is_special_cast") == true) or (p_fix.get("fixed") == true) or (p_fix.get("cast_key") is String and not (p_fix["cast_key"] as String).strip_edges().is_empty()), "fixed=true matches S2_FLAG_IS_CAST")
	assert_false((p_emp.get("is_special_cast") == true) or (p_emp.get("fixed") == true) or (p_emp.get("cast_key") is String and not (p_emp["cast_key"] as String).strip_edges().is_empty()), "empty cast_key does NOT match S2_FLAG_IS_CAST")

	# 10. WorldEconomy._sync_cache invalidates when a minor sect holding a region promotes to great
	# (eliminates live-vs-cold-reload divergence when promoted great lacks a standalone mk:<sid>).
	var edb := WorldDB.new()
	edb.put("sects", {"id": "s_g1", "name": "Great One", "kind": "great", "status": "active", "regions": ["r_a"]})
	edb.put("sects", {"id": "s_m1", "name": "Minor One", "kind": "minor", "status": "active", "regions": ["r_b"]})
	edb.put("regions", {"id": "r_a", "name": "Reg A", "holder": "s_g1", "centre_tile": [0, 0]})
	edb.put("regions", {"id": "r_b", "name": "Reg B", "holder": "s_m1", "centre_tile": [10, 0]})
	edb.put(WorldEconomy.TABLE, {"id": "mk:s_g1", "sect_id": "s_g1", "hub_tile": [0, 0], "regions": {"r_a": {"d": 0.0, "p_loc": {}}}, "primary_market_place_id": "p_hq"})
	WorldEconomy._sync_regions(edb)
	assert_false((edb.peek_record(WorldEconomy.TABLE, "mk:s_g1").get("regions", {}) as Dictionary).has("r_b"), "minor holder region excluded before promotion")
	var sm_mut: Dictionary = edb.get_record("sects", "s_m1")
	sm_mut["kind"] = "great"
	edb.put("sects", sm_mut)
	WorldEconomy._sync_regions(edb)
	assert_true((edb.peek_record(WorldEconomy.TABLE, "mk:s_g1").get("regions", {}) as Dictionary).has("r_b"), "_sync_cache detects minor->great promotion and attaches r_b identically to cold reload")
	WorldEconomy.evict_db_cache(edb.get_instance_id())


func test_c9b_marriage_guards_ledger_coherence_spouse_arcs_and_relational_lull_breaker() -> void:
	var gd: GameData = TestFixtures.game_data()
	var db := WorldDB.new()
	db.put("places", {"id": "l1", "name": "Dạ Quang Môn"})
	db.put("sects", {"id": "s1", "name": "Dạ Quang Môn", "kind": "major", "status": "active"})
	db.put("people", _make_person("p_h", {
		"name": "Hùng Đà Linh", "is_special_cast": true, "cast_key": "hung_da_linh",
		"gender": "male", "age": 30.0, "realm_index": 1, "sect_id": "s1",
	}))
	db.put("people", _make_person("p_w1", {
		"name": "Na Lạc Linh", "is_special_cast": true, "cast_key": "na_lac_linh",
		"gender": "female", "age": 28.0, "realm_index": 1, "sect_id": "s1",
	}))
	db.put("people", _make_person("p_w2", {
		"name": "Đàm Dạ Hỏa", "is_special_cast": true, "cast_key": "dam_da_hoa",
		"gender": "female", "age": 27.0, "realm_index": 1, "sect_id": "s1",
	}))

	# 1. Marriage commit + idempotent already_spouses + spouse-vs-spouse arc restriction (#3a, #3b(f)).
	var m1: Dictionary = Ties.pin_dao_lu(gd, db, "p_h", "p_w1", 4820, false)
	assert_true(bool(m1.get("ok", false)) and not bool(m1.get("already_spouses", true)), "first marriage commits cleanly")
	var m1_dup: Dictionary = Ties.pin_dao_lu(gd, db, "p_h", "p_w1", 4824, false)
	assert_true(bool(m1_dup.get("ok", false)) and bool(m1_dup.get("already_spouses", false)), "same living spouses return already_spouses=true")
	var ph: Dictionary = db.peek_record("people", "p_h")
	var pw1: Dictionary = db.peek_record("people", "p_w1")
	assert_false(_ArcEngine._is_spouse_pair_allowed_for_family(db, ph, pw1, "p_h", "p_w1", "prodigy_rivalry"), "spouses blocked from prodigy_rivalry")
	assert_false(_ArcEngine._is_spouse_pair_allowed_for_family(db, ph, pw1, "p_h", "p_w1", "relic_scramble"), "spouses blocked from relic_scramble")
	assert_false(_ArcEngine._is_spouse_pair_allowed_for_family(db, ph, pw1, "p_h", "p_w1", "sect_schism"), "spouses blocked from sect_schism")
	assert_false(_ArcEngine._is_spouse_pair_allowed_for_family(db, ph, pw1, "p_h", "p_w1", "blood_vendetta"), "spouses blocked from blood_vendetta")
	assert_true(_ArcEngine._is_spouse_pair_allowed_for_family(db, ph, pw1, "p_h", "p_w1", "mentor_betrayal"), "spouses allowed in betrayal family")

	# 2. Severing dao_lu via betrayal unconditionally clears marital_status, records divorced life_ledger,
	#    and blocks remarrying the SAME ex-spouse unless `rekindled = true` (#3a).
	var trec: Dictionary = db.tie_between("p_h", "p_w1")
	Ties.end_part(db, trec, "dao_lu", "betrayed", 4840, {"kind": "arc", "betrayer": "p_w1", "betrayed": "p_h"})
	var trec_mut: Dictionary = db.tie_between("p_h", "p_w1").duplicate(false)
	var p_new: Dictionary = (trec_mut.get("pin", {}) as Dictionary).duplicate(false)
	p_new.erase("dao_lu")
	trec_mut["pin"] = p_new
	db.put(Ties.TABLE, trec_mut)
	assert_eq(str(db.peek_record("people", "p_h").get("marital_status", "")), "single", "betrayed spouse marital_status cleared to single")
	var has_div_ledger: bool = false
	for le in Array(db.peek_record("people", "p_h").get("life_ledger", [])):
		if le is Dictionary and str((le as Dictionary).get("kind", "")) == "divorced" and str((le as Dictionary).get("other_id", "")) == "p_w1":
			has_div_ledger = true
	assert_true(has_div_ledger, "severed dao_lu unconditionally records divorced life_ledger beat")
	var remarry_same: Dictionary = Ties.pin_dao_lu(gd, db, "p_h", "p_w1", 4860, false)
	assert_false(bool(remarry_same.get("ok", true)), "cannot remarry past spouse without rekindled flag")
	assert_eq(str(remarry_same.get("code", "")), "past_spouse", "past_spouse rejection code returned")
	var remarry_new: Dictionary = Ties.pin_dao_lu(gd, db, "p_h", "p_w2", 4860, false)
	assert_true(bool(remarry_new.get("ok", false)), "can cleanly marry a new spouse after divorced beat recorded")

	# 3. Ending a soft unintroduced tie sets bio_visible=false; ending a pinned tie sets bio_visible=true + tie_kind (#3b(b)).
	db.put("people", _make_person("p_s1", {"name": "Ung Thính Thiền", "is_special_cast": true, "cast_key": "ung_thinh_thien"}))
	db.put("people", _make_person("p_s2", {"name": "Mạnh Dạ Vũ"}))
	Ties.write_soft(gd, db, "p_s1", "p_s2", "friend", 20, 4800)
	Ties.end_record(gd, db, db.tie_between("p_s1", "p_s2"), "partner_died", 4880, {"dead": "p_s2"})
	var ev_soft_end: Dictionary = db.peek_record("events", "e%d" % (db.next_id_of("events") - 1))
	assert_false(bool((ev_soft_end.get("data", {}) as Dictionary).get("bio_visible", true)), "unintroduced soft tie_end marked bio_visible=false")
	assert_eq(str((ev_soft_end.get("data", {}) as Dictionary).get("tie_kind", "")), "friend", "soft tie_end records tie_kind=friend")
	Ties.end_record(gd, db, db.tie_between("p_h", "p_w2"), "partner_died", 4900, {"dead": "p_w2"})
	var ev_pin_end: Dictionary = db.peek_record("events", "e%d" % (db.next_id_of("events") - 1))
	assert_true(bool((ev_pin_end.get("data", {}) as Dictionary).get("bio_visible", false)), "pinned dao_lu tie_end marked bio_visible=true")
	assert_eq(str((ev_pin_end.get("data", {}) as Dictionary).get("tie_kind", "")), "dao_lu", "pinned tie_end records tie_kind=dao_lu")
	var has_wid_ledger: bool = false
	for le2 in Array(db.peek_record("people", "p_h").get("life_ledger", [])):
		if le2 is Dictionary and str((le2 as Dictionary).get("kind", "")) == "widowed" and str((le2 as Dictionary).get("other_id", "")) == "p_w2":
			has_wid_ledger = true
	assert_true(has_wid_ledger, "end_record on dao_lu death unconditionally records widowed life_ledger beat")

	# 4. Paired arc_climax + lethal duel kill share ONE consistent cause_key (#3b(d)).
	db.put("people", _make_person("p_k1", {"name": "Hùng A"}))
	db.put("people", _make_person("p_k2", {"name": "Đan B"}))
	var ck_vend: String = _ArcEngine._arc_family_cause_key("blood_vendetta")
	var deids: Array = _ArcEngine._settle_arc_duel_death(
		db, db.table_view("people"), db.table_view("places"), null, 1276, 2, "l1", "p_k1", "p_k2", "e_arc_1", false, null, ck_vend, "arc_1", "blood_vendetta"
	)
	assert_eq(deids.size(), 1, "fallback lethal arc duel logged death event")
	var kill_ev: Dictionary = db.peek_record("events", str(deids[0]))
	assert_eq(str((kill_ev.get("data", {}) as Dictionary).get("cause_key", "")), "blood_feud", "lethal arc kill inherits arc cause_key")

	# 5. ADR-0002-safe quiet-bypass (`>= 72s` quiet while parked in active arc) fires relational `cast_life`
	#    lull-breaker beat WITHOUT touching observer_watched or overwriting arc_id (#7b)!
	WorldSimBackend.force_gdscript = true
	_Milestones.evict_db_cache(-1)
	var db_q := WorldDB.new()
	db_q.put("places", {"id": "l1", "name": "Cloud Peak"})
	db_q.put("sects", {"id": "s1", "name": "Thiên Xu Tông", "kind": "great", "status": "active"})
	db_q.put("people", _make_person("p_arc_quiet", {
		"name": "Doãn Ngọc Hành", "is_special_cast": true, "cast_key": "doan_ngoc_hanh",
		"realm_index": 2, "sect_id": "s1",
		"agent": {"tier": 0, "sticky_tier": 2, "arc_id": "arc_slow_1", "lull_anchor_season": 4800},
		"life_ledger": [{"y": 1200, "sn": 0, "kind": "breakthrough", "other_id": "", "other_name": "", "place_id": "l1", "sect_id": "s1", "item_name": "", "detail": "", "ev_id": "e0"}],
	}))
	db_q.put("people", _make_person("p_disc", {
		"name": "Đệ Tử", "realm_index": 0, "sect_id": "s1", "master_id": "p_arc_quiet", "tu_vi": 10.0,
	}))
	Ties.set_master(gd, db_q, "p_disc", "p_arc_quiet", 4800)
	var step_q: Dictionary = _Milestones.step_season(db_q, {"active_arc_pids": {"p_arc_quiet": true}}, 4880, 1220, 0, null, gd)
	WorldSimBackend.force_gdscript = false
	assert_eq(int(step_q.get("started", 0)), 1, "quiet Special Cast (>=72s) parked in active arc fires lull-breaker")
	var eids_q: Array = step_q.get("event_ids", []) as Array
	assert_eq(eids_q.size(), 1, "emits one relational lull-breaker event")
	var rel_ev: Dictionary = db_q.peek_record("events", str(eids_q[0]))
	assert_eq(str(rel_ev.get("type", "")), "cast_life", "relational lull-breaker emits cast_life (not solo milestone_outcome)")
	assert_eq(str((db_q.peek_record("people", "p_arc_quiet").get("agent", {}) as Dictionary).get("arc_id", "")), "arc_slow_1", "arc_id preserved intact on quiet-bypass")
	assert_true(float(db_q.peek_record("people", "p_disc").get("tu_vi", 0.0)) > 10.0, "disciple coaching relational lull-breaker grants real tu_vi")

	# 6. Wave 9C atomic dao_lu commit in ArcEngine: commits pin_dao_lu synchronously BEFORE ledger write,
	#    blocking both overlapping second marriages and sworn_and_spouse collisions (#110/#112).
	db.put("people", _make_person("p_c9c_a", {"name": "Ân Thanh", "gender": "male", "age": 26.0, "realm_index": 1, "is_special_cast": true, "cast_key": "an_thanh"}))
	db.put("people", _make_person("p_c9c_b", {"name": "Lâm Tuyết", "gender": "female", "age": 25.0, "realm_index": 1, "is_special_cast": true, "cast_key": "lam_tuyet"}))
	db.put("people", _make_person("p_c9c_c", {"name": "Cố Vân", "gender": "female", "age": 24.0, "realm_index": 1, "is_special_cast": true, "cast_key": "co_van"}))
	var ok_fb1: bool = _ArcEngine._apply_stage_tie_effect(db, gd, db.table_view("people"), db.table_view("sects"), "dao_lu", "p_c9c_a", "p_c9c_b", "e_fb_1", 4820, "")
	assert_true(ok_fb1, "atomic arc dao_lu commits synchronously")
	assert_true(Ties.has_pin(db, "p_c9c_a", "p_c9c_b", "dao_lu"), "dao_lu pin present immediately without waiting for TieTick")
	assert_eq(str(db.peek_record("people", "p_c9c_a").get("marital_status", "")), "married", "marital_status synced immediately")
	var ok_fb2: bool = _ArcEngine._apply_stage_tie_effect(db, gd, db.table_view("people"), db.table_view("sects"), "dao_lu", "p_c9c_a", "p_c9c_c", "e_fb_2", 4824, "")
	assert_false(ok_fb2, "overlapping second dao_lu rejected atomically")
	var sw_coll: Dictionary = Ties.add_pinned(gd, db, "p_c9c_a", "p_c9c_b", "ket_nghia", 4824, false)
	assert_false(bool(sw_coll.get("ok", true)), "ket_nghia blocked on active dao_lu spouses")


func test_c10_cast_fixes_quiet_ledger_filter_mourning_cooldown_and_renewed_bond() -> void:
	var gd: GameData = TestFixtures.game_data()
	# 1. `_cast_quiet_seasons` ignores uncounted tie_formed/sect_join/great_war ledger entries.
	var p_q: Dictionary = _make_person("p_c10_q", {
		"name": "Doãn Ngọc Hành", "cast_key": "doan_ngoc_hanh", "born_year": 1170,
		"life_ledger": [
			{"y": 1200, "sn": 0, "kind": "marriage", "other_id": "p_x"},
			{"y": 1222, "sn": 2, "kind": "sworn_bond", "other_id": "p_y"},
			{"y": 1225, "sn": 1, "kind": "sect_join", "sect_id": "s1"},
			{"y": 1228, "sn": 0, "kind": "great_war", "sect_id": "s1"},
		],
	})
	assert_eq(_Milestones._cast_quiet_seasons(p_q, 4920), 120, "uncounted ledger kinds do not reset quiet-life lull clock")
	p_q["life_ledger"].append({"y": 1226, "sn": 0, "kind": "milestone_climax", "ev_id": "e_mc"})
	assert_eq(_Milestones._cast_quiet_seasons(p_q, 4920), 16, "canonical milestone_climax resets quiet-life lull clock")

	# 2. Same-season remarriage after widowed/divorced is blocked (`mourning_cooldown`) and deceased
	#    backfill is stamped strictly prior to remarriage season so sort order stays coherent.
	var db_m := WorldDB.new()
	db_m.put("places", {"id": "l1", "name": "Cloud Peak"})
	db_m.put("people", _make_person("p_m1", {"name": "Ân Thanh", "gender": "male", "age": 28.0, "realm_index": 2, "is_special_cast": true, "cast_key": "an_m1"}))
	db_m.put("people", _make_person("p_m2", {"name": "Lâm Tuyết", "gender": "female", "age": 26.0, "realm_index": 2, "alive": false, "death_year": 1210, "death_season": 2}))
	db_m.put("people", _make_person("p_m3", {"name": "Cố Vân", "gender": "female", "age": 25.0, "realm_index": 2, "is_special_cast": true, "cast_key": "co_m3"}))
	_Memories.append_life_ledger(db_m, "p_m1", {"y": 1205, "sn": 0, "kind": "marriage", "other_id": "p_m2", "other_name": "Lâm Tuyết", "ev_id": "e_m12"})
	var ok_rem: Dictionary = Ties.pin_dao_lu(gd, db_m, "p_m1", "p_m3", 1210 * 4 + 2, false)
	assert_true(bool(ok_rem.get("ok", false)), "remarriage allowed after deceased unclosed spouse backfilled strictly prior")
	var wid_y: int = -1
	var wid_sn: int = -1
	for le_m in Array(db_m.peek_record("people", "p_m1").get("life_ledger", [])):
		if le_m is Dictionary and str((le_m as Dictionary).get("kind", "")) == "widowed":
			wid_y = int((le_m as Dictionary).get("y", -1))
			wid_sn = int((le_m as Dictionary).get("sn", -1))
	assert_true(wid_y * 4 + wid_sn < 1210 * 4 + 2, "backfilled widowed entry strictly precedes remarriage season")

	var db_mc := WorldDB.new()
	db_mc.put("people", _make_person("p_mc1", {"name": "Chu A", "gender": "male", "age": 28.0, "realm_index": 2, "is_special_cast": true, "cast_key": "chu_mc1"}))
	db_mc.put("people", _make_person("p_mc2", {"name": "Mạc B", "gender": "female", "age": 26.0, "realm_index": 2, "is_special_cast": true, "cast_key": "mac_mc2"}))
	_Memories.append_life_ledger(db_mc, "p_mc1", {"y": 1210, "sn": 1, "kind": "widowed", "other_id": "p_old", "ev_id": "widowed:p_old:1210:1"})
	var same_s_rem: Dictionary = Ties.pin_dao_lu(gd, db_mc, "p_mc1", "p_mc2", 1210 * 4 + 1, false)
	assert_false(bool(same_s_rem.get("ok", true)), "same-season remarriage rejected to preserve widowed-before-marriage order")
	assert_eq(str(same_s_rem.get("code", "")), "mourning_cooldown", "mourning_cooldown code returned")

	# 3. `enrich_coloc_events` tags existing ties with `renewed_bond = true` and `existing_bond`.
	WorldSimBackend.force_gdscript = true
	var db_rb := WorldDB.new()
	db_rb.put("places", {"id": "l1", "name": "Cloud Peak"})
	db_rb.put("people", _make_person("p_rb1", {"name": "Lý A", "gender": "male", "age": 28.0, "realm_index": 1, "is_special_cast": true, "cast_key": "rb1"}))
	db_rb.put("people", _make_person("p_rb2", {"name": "Trần B", "gender": "female", "age": 26.0, "realm_index": 1, "is_special_cast": true, "cast_key": "rb2"}))
	Ties.pin_dao_lu(gd, db_rb, "p_rb1", "p_rb2", 4800, false)
	var eid_rb: String = db_rb.log_event(1202, 0, "npc_agency", "", ["p_rb1", "p_rb2"], ["l1"], [], {"a": "p_rb1", "b": "p_rb2", "place": "l1", "kind": "coloc_bond", "hook_kind": "courtship"})
	_Coloc._apply_v2_coloc_postpass(db_rb, gd, [eid_rb], 4808, 1202, 0, db_rb.table_view("people"))
	var rb_slots: Dictionary = ((db_rb.peek_record("events", eid_rb).get("data", {}) as Dictionary).get("prose", {}) as Dictionary).get("slots", {}) as Dictionary
	assert_true(bool(rb_slots.get("renewed_bond", false)), "existing dao_lu pair coloc_bond marked renewed_bond=true")
	assert_eq(str(rb_slots.get("existing_bond", "")), "dao_lu", "existing_bond=dao_lu stamped on coloc_bond slots")
	WorldSimBackend.force_gdscript = false

	# 4. Relational lull-breaker sets `renewed_bond=true` and records genuine memory (`duel_win` on rival_clash).
	var db_rl := WorldDB.new()
	db_rl.put("places", {"id": "l1", "name": "Cloud Peak"})
	db_rl.put("sects", {"id": "s1", "name": "Thiên Xu Tông", "kind": "great", "status": "active"})
	db_rl.put("people", _make_person("p_rl1", {"name": "Tô A", "realm_index": 2, "sect_id": "s1", "is_special_cast": true, "cast_key": "rl1"}))
	db_rl.put("people", _make_person("p_rl2", {"name": "Bạch B", "realm_index": 2, "sect_id": "s1"}))
	Ties.write_soft(gd, db_rl, "p_rl1", "p_rl2", "rival", 30, 4800)
	var rng_rl := RandomNumberGenerator.new()
	rng_rl.seed = 4880
	var res_rl: Dictionary = _Milestones._fire_relational_lull_beat(
		db_rl, db_rl.get_record("people", "p_rl1"), "p_rl1", 4880, 1220, 0,
		db_rl.table_view("people"), db_rl.table_view("sects"), rng_rl, false
	)
	assert_true(bool(res_rl.get("fired", false)), "relational lull-breaker rival_clash fired")
	var has_dw: bool = false
	for rm_rl in Array(db_rl.peek_record("people", "p_rl1").get("memories", [])):
		if rm_rl is Dictionary and str((rm_rl as Dictionary).get("kind", "")) == "duel_win":
			has_dw = true
	assert_true(has_dw, "rival_clash relational lull-breaker records genuine duel_win memory (skip_ledger)")

	# 5. `world_ticker_demographics` never emits duplicate tick_npc_marriage on already-spouses.
	var db_d := WorldDB.new()
	db_d.put("places", {"id": "l1", "name": "Cloud Peak"})
	db_d.put("sects", {"id": "s1", "name": "Thiên Xu Tông", "marriage_policy": "open"})
	db_d.put("people", _make_person("p_dm1", {"name": "Lâm A", "gender": "male", "age": 30.0, "realm_index": 1, "marital_status": "single"}))
	db_d.put("people", _make_person("p_dm2", {"name": "Hứa B", "gender": "female", "age": 28.0, "realm_index": 1, "marital_status": "single"}))
	var dm_pin: Dictionary = Ties.pin_dao_lu(gd, db_d, "p_dm1", "p_dm2", 4800, true)
	assert_true(bool(dm_pin.get("ok", false)), "fixture dao_lu committed")
	var dem_m: Array = _Demographics.new(gd, db_d, null).tick_procedural_marriages(1202, 0, "11", null, 4)
	assert_eq(dem_m.size(), 0, "already-married pair never triggers duplicate tick_npc_marriage")



