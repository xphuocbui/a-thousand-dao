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
	assert_true(kd_mult >= 1.38 and kd_mult <= 1.42, "KD breakthrough gate multiplier nudged +3%..+4% (got %s)" % str(kd_mult))
	assert_true(ht_mult <= 1.0, "HT gate multiplier stays <= 1.0 (got %s)" % str(ht_mult))

	# Full Observer mode save -> reload -> continue 16 seasons bit-identical hash verification!
	var tree: DaoDoTree = DaoDoTree.load_map(gd)
	var llm1 := LlmService.new(gd)
	llm1.enabled = false
	var live_sess := GameSession.new(gd, llm1, tree)
	live_sess.ratings_background = false
	var init_r: Dictionary = live_sess.new_game(11, {}, null, "observer")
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
	var rel_sess := GameSession.new(gd, llm2, tree)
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
	# 1. Blood lineage display suffix (VI "Gia Tộc {surname}" & EN "{surname} Clan").
	assert_eq(_Lineages.format_blood_name("Vưu", "vi"), "Gia Tộc Vưu", "VI blood lineage adds 'Gia Tộc' prefix")
	assert_eq(_Lineages.format_blood_name("Vưu", "en"), "Vưu Clan", "EN blood lineage adds 'Clan' suffix")
	assert_eq(_Lineages.format_blood_name("Gia Tộc Vưu", "vi"), "Gia Tộc Vưu", "already-prefixed VI blood lineage not doubled")
	assert_eq(_Lineages.format_blood_name("Vưu Clan", "en"), "Vưu Clan", "already-suffixed EN blood lineage not doubled")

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
	# 1. KD equilibrium nudge verified (`1.39 -> 1.42`).
	var mults: Array = gd.dynamic_ages().get("npc_gate_base_mult", []) as Array
	assert_near(float(mults[1]), 1.42, 1e-6, "KD breakthrough gate multiplier nudged to 1.42")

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
	assert_true(era2_winners.size() >= 4, "Era #2 genuinely branches across >= 4 archetypes under live Y1235 telemetry (got %s)" % str(era2_winners))
	assert_true(demon_wins <= 5, "demon_tide no longer dominates Era #2 across standard seeds (got %d/12: %s)" % [demon_wins, str(era2_winners)])

	# 3. set_initial_storyteller_preset: non-sandbox at startup (season <= 4), rejects invalid & post-startup.
	var tree: DaoDoTree = DaoDoTree.load_map(gd)
	var llm := LlmService.new(gd)
	llm.enabled = false
	var sess := GameSession.new(gd, llm, tree)
	sess.ratings_background = false
	assert_true(bool(sess.new_game(11, {}, null, "observer").get("ok", false)), "observer new_game ok")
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

	# 4. Story auto-pause `major_catastrophes_only`: suppresses minor cycles, pauses on catastrophes & age shifts.
	var ev_minor_sr := {"id": "e_sr", "year": 1205, "season": 0, "type": "evergreen_secret_realm", "people": [], "places": [], "data": {}}
	var ev_minor_tourn := {"id": "e_tn", "year": 1205, "season": 0, "type": "evergreen_sect_tournament", "people": [], "places": [], "data": {}}
	var ev_cat_bt := {"id": "e_bt", "year": 1205, "season": 0, "type": "evergreen_beast_tide", "people": [], "places": [], "data": {"mode": "demonic_incursion"}}
	var ev_era_s := {"id": "e_era", "year": 1240, "season": 0, "type": "dynamic_era_shift", "people": [], "places": [], "data": {"era_id": "golden_trade"}}

	var ap_minor: Dictionary = sess._collect_observer_auto_pause([ev_minor_sr, ev_minor_tourn], {"preset": "story"}, {}, sess.season_index())
	assert_false(bool(ap_minor.get("pause_triggered", true)), "story preset does NOT pause on routine secret_realm/tournament cycles")
	var ap_cat: Dictionary = sess._collect_observer_auto_pause([ev_cat_bt], {"preset": "story"}, {}, sess.season_index())
	assert_true(bool(ap_cat.get("pause_triggered", false)), "story preset DOES pause on beast_tide / demonic_incursion catastrophe")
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
