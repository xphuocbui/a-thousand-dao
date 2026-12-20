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
	assert_eq(str(lin_blood.get("name", "")), "Công Tôn", "blood lineage base name uses full compound surname 'Công Tôn'")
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
