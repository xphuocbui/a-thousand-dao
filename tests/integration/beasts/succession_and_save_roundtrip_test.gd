extends DaoTestSuite
## Integration tests for M1 Spirit Beasts Story 007 (m1-sb-007):
## Continue-mode "succession" holding window & mid-succession save/load, unified chosen-heir
## Formula D + companion transfer, heirloom_locked dormancy pause & breakthrough unlock,
## combined heir Cap #17 & +1 beast roster guard, failed/survived Tribulation F6 handoff,
## succeed_rebirth / end_playthrough / One-Life release, 3-group Codex.BOOK_BEASTS,
## travel/teleport/blink owned-beast relocation, and SAVE_VERSION = 3 deep-equal round-trip
## + legacy v3 additive migration defaults.
## Spec: design/gdd/spirit-beasts.md (Rules 6, 8, 10; Edge Cases; AC-SB-14b, AC-SB-14c, AC-SB-22).

static var _small_gd: GameData
static var _small_world_dump: Dictionary = {}
static var _small_world_year: int = 0


static func _gd_small() -> GameData:
	if _small_gd != null:
		return _small_gd
	var base := GameData.load_from("res://assets/data")
	var files_copy: Dictionary = base.registry.files().duplicate()
	var wg: Dictionary = base.file("world_generation").duplicate(true)
	var cast: int = 0
	for n in Dictionary(base.file("world_history").get("living_cast_by_realm", {})).values():
		cast += int(n)
	wg["people"]["world_cultivators"] = cast + 25
	wg["people"]["world_cultivators_min"] = 0
	files_copy["world_generation"] = wg
	var rk: Dictionary = base.file("combat_rankings").duplicate(true)
	rk["enabled"] = false
	files_copy["combat_rankings"] = rk
	var gd := GameData.new()
	gd.setup(DataRegistry.from_files(files_copy))
	gd.freeze()
	_small_gd = gd
	return gd


func _make_session(seed_v: int = 7001, mode: String = "continue", store: CodexStore = null) -> GameSession:
	var gd: GameData = _gd_small()
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree(), store)
	s.ratings_background = false
	if _small_world_dump.is_empty():
		var wr := rng(7001)
		var wb := WorldBuilder.new(gd, TestFixtures.tree())
		var wdb: WorldDB = wb.generate(wr, "7001")
		_small_world_dump = wdb.to_dict()
		_small_world_year = wb.current_year
	s.db = WorldDB.from_dict(_small_world_dump, true)
	s.year = _small_world_year
	s.season = 0
	s.seed_value = seed_v
	s.rng.seed = seed_v
	s.playthrough_mode = mode
	s.playthrough_id = "pt_sb007_%d" % seed_v
	s.playthrough_status = KarmicRules.STATUS_ACTIVE
	s._wire()
	var first_place: Dictionary = s.db.all("places")[0]
	var p := TestFixtures.character({"moc": 50.0, "hoa": 40.0}, 50, 2, 0)
	p.name = "Lâm Tổ Sư"
	p.is_player = true
	p.birth_mode = "thien_dinh"
	p.thien_phu["than_hon"] = 80
	p.location_id = str(first_place.id)
	p.home_id = str(first_place.id)
	p.visited = [str(first_place.id)]
	p.linh_thach = 5000
	p.id = s.db.add("people", p.to_dict())
	s.player = p
	s.sync_player()
	s.pending_event = {}
	s.pending_mercy = {}
	s._notices.clear()
	return s


func _make_npc(s: GameSession, name_v: String, realm_idx: int, age_v: float, extra: Dictionary = {}) -> String:
	var pid: String = s.builds.create_person(s.rng, {
		"realm_index": realm_idx,
		"stage": 0,
		"age": age_v,
		"location_id": s.player.location_id,
		"sect_id": s.player.sect_id,
	})
	var rec: Dictionary = s.db.get_record("people", pid)
	rec["name"] = name_v
	for k in extra.keys():
		rec[k] = extra[k]
	s.db.sync_purse(pid)
	s.db.put("people", rec)
	return pid


func _add_beast(
	s: GameSession,
	owner_id: String,
	bname: String,
	realm_idx: int,
	stage: int = 0,
	loyalty: int = 85,
	is_natal: bool = false,
	bond_years: float = 0.0,
	extra: Dictionary = {}
) -> String:
	var owner_rec: Dictionary = s.db.get_record("people", owner_id)
	var loc_id: String = str(owner_rec.get("location_id", s.player.location_id))
	var lc := LinhCan.new()
	lc.variants["phong"] = 55.0
	var rec := {
		"name": bname,
		"alive": true,
		"is_player": false,
		"is_beast": true,
		"archetype": "yeu_thu",
		"sect_id": "",
		"traits": [],
		"attitude": 0,
		"owner_id": owner_id,
		"location_id": loc_id,
		"realm_index": realm_idx,
		"stage": stage,
		"level": Ladder.stage_first_level(s.gd, realm_idx, stage),
		"tu_vi": 0.0,
		"loyalty": loyalty,
		"age": 20.0,
		"is_natal": is_natal,
		"bond_years": bond_years,
		"injured_seasons": 0,
		"injured_this_season": false,
		"hatched_this_season": false,
		"advance_insight_pp": 0.0,
		"active_in_combat": true,
		"nickname": "",
		"tree_baseline": DaoDoTree.BASELINE,
		"family_id": "crane_raptor",
		"tags": ["crane", "bird", "companion"],
		"combat": {"strikes": "phong", "power_share": 0.35},
		"linh_can": lc.to_dict(),
		"root": {"elements": {}, "variants": {"phong": 55.0}},
		"thien_phu": {"khi_van": 50},
	}
	for k in extra.keys():
		rec[k] = extra[k]
	var bid: String = s.db.add("people", rec)
	if owner_id == s.player.id:
		s.player.beasts.append(bid)
		s.sync_player()
	elif not owner_rec.is_empty():
		var arr: Array = Array(owner_rec.get("beasts", []))
		arr.append(bid)
		owner_rec["beasts"] = arr
		s.db.sync_purse(owner_id)
		s.db.put("people", owner_rec)
	return bid


func _make_colony(cid: String, species_id: String, tier: int, count: int, mode: String = "breed", extra: Dictionary = {}) -> Dictionary:
	var col := {
		"id": cid,
		"species_id": species_id,
		"tier": tier,
		"count": count,
		"mode": mode,
		"deploy_count": count,
		"breed_target": 0,
		"diet_credit": 0.0,
		"stone_substitute": false,
		"sovereign": false,
		"evolve_insight_pp": 0.0,
		"dormant_seasons": 0,
		"prepaid_feed_lt": 0,
		"hatched_this_season": false,
		"evolved_this_season": false,
		"heirloom_locked": false,
	}
	for k in extra.keys():
		col[k] = extra[k]
	return col


func _json_roundtrip(s: GameSession) -> GameSession:
	var raw: Dictionary = s.to_dict()
	var payload: String = JSON.stringify(raw, "", false, true)
	var parsed: Dictionary = JSON.parse_string(payload)
	var gd: GameData = _gd_small()
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s2 := GameSession.new(gd, llm, TestFixtures.tree(), s.codex_store)
	s2.ratings_background = false
	var lr: Dictionary = s2.load_dict(parsed)
	assert_true(bool(lr.ok), "JSON round-trip load_dict succeeded: %s" % str(lr.lines))
	return s2


func _json_normalized_equal(a: Variant, b: Variant) -> bool:
	var ta: int = typeof(a)
	var tb: int = typeof(b)
	if (ta == TYPE_INT or ta == TYPE_FLOAT) and (tb == TYPE_INT or tb == TYPE_FLOAT):
		var fa: float = float(a)
		var fb: float = float(b)
		return absf(fa - fb) <= 1e-12 * maxf(1.0, absf(fa))
	if ta != tb:
		return false
	if ta == TYPE_DICTIONARY:
		var da: Dictionary = a
		var db_d: Dictionary = b
		if da.size() != db_d.size():
			return false
		for k in da.keys():
			if not db_d.has(k):
				return false
			if not _json_normalized_equal(da[k], db_d[k]):
				return false
		return true
	if ta == TYPE_ARRAY:
		var aa: Array = a
		var ab: Array = b
		if aa.size() != ab.size():
			return false
		for i in aa.size():
			if not _json_normalized_equal(aa[i], ab[i]):
				return false
		return true
	return a == b


# --- AC-1: Continue-Mode "succession" Holding, Save/Load, succeed_heir & Heirloom Unlock ---

func test_ac1_continue_succession_holding_save_reload_heir_transfer_and_heirloom_unlock() -> void:
	var s: GameSession = _make_session(7001, "continue")
	var dead_id: String = s.player.id
	s.player.realm_index = 2
	s.player.linh_thach = 5000
	s.sync_player()
	var p_rec: Dictionary = s.db.get_record("people", dead_id)

	# Create a default Inheritance.heir_of NPC (higher-realm senior disciple) DIFFERENT from our chosen QR heir.
	var default_npc_id: String = _make_npc(s, "Đại Đệ Tử Mặc Định", 2, 80.0, {"linh_thach": 100})
	Ties.set_master(s.gd, s.db, default_npc_id, dead_id, s.season_index())
	assert_eq(Inheritance.heir_of(s.db, s.gd, p_rec), default_npc_id, "precondition: Inheritance.heir_of picks stronger senior disciple")

	# Create chosen QR heir: beast_slots_total = 2 (than_hon=45 -> 1 + floor(45/40)=2),
	# 1 pre-existing QR beast (1 free beast slot), colony_slots_total = 2 (ngu_thu lv 3 -> 1 + 1 = 2).
	var heir_id: String = _make_npc(s, "Lâm Đệ Tử", 0, 20.0, {
		"linh_thach": 50,
		"thien_phu": {"than_hon": 45, "ngo_tinh": 50, "can_cot": 50, "co_duyen": 50, "khi_van": 50, "dao_tam": 50},
		"skills": {"ngu_thu": {"level": 3, "xp": 0.0}},
		"beasts": [],
		"insect_colonies": [],
	})
	Ties.set_master(s.gd, s.db, heir_id, dead_id, s.season_index())
	var heir_pre_beast: String = _add_beast(s, heir_id, "Ấu Lang Sẵn Có", 0, 0, 80, false, 0.0)

	# Dying owner's material estate: 5000 LT + unbound artifact + breakthrough pill + breakthrough main herb.
	var dead_art: Dictionary = s.items.artifact(s.rng, 1, 2, "kim", "phi_kiem", "Tổ Sư Phi Kiếm")
	dead_art["owner_id"] = dead_id
	var dead_art_id: String = s.db.add("items", dead_art)
	s.player.equipped.append(dead_art_id)
	var bt_pill_id: String = s.db.add("items", {
		"kind": "pill", "template": "truc_co_dan", "name": "Trúc Cơ Đan",
		"owner_id": dead_id, "bound": false, "effect": {"type": "breakthrough"}, "value": 400,
	})
	var bt_herbs: Array = Market.breakthrough_main_herbs(s.gd)
	assert_false(bt_herbs.is_empty(), "precondition: breakthrough_main_herbs non-empty")
	var bt_herb_id: String = s.db.add("items", {
		"kind": "herb", "template": str(bt_herbs[0]), "name": str(bt_herbs[0]),
		"owner_id": dead_id, "bound": false, "age": 100.0, "plot": -1, "value": 300,
	})

	# Dying owner's companions:
	# - CF beast (+2 above QR heir)
	# - 2 FE beasts (+1 above QR heir): one Natal (stage 1, bond_years 12.0), one non-Natal (stage 2)
	# - T2 colony (+2 above QR heir) & T1 colony (+1 above QR heir)
	var b_cf: String = _add_beast(s, dead_id, "Kim Đan Hạc", 2, 2, 90, false, 0.0)
	var b_fe_other: String = _add_beast(s, dead_id, "Trúc Cơ Hạc Thường", 1, 2, 90, false, 0.0)
	var b_fe_natal: String = _add_beast(s, dead_id, "Bản Mệnh Thanh Hạc", 1, 1, 95, true, 12.0)
	s.player.insect_colonies.append(_make_colony("col_t2", "thiet_khai", 2, 100, "breed"))
	s.player.insect_colonies.append(_make_colony("col_t1", "han_tam", 1, 80, "breed"))
	s.sync_player()

	# 1. Die in Continue mode -> enters "succession" holding window.
	s._end_life("Tọa hóa", "", "old_age")
	assert_eq(s.playthrough_status, "succession", "Continue death enters succession")
	assert_false(bool(s.db.get_record("people", b_fe_natal).get("is_natal", true)), "is_natal cleared to false on _end_life()")
	assert_eq(str(s.db.get_record("people", b_cf).get("owner_id", "")), dead_id, "CF beast held on dead_id during succession")
	assert_eq(str(s.db.get_record("people", b_fe_natal).get("owner_id", "")), dead_id, "Natal FE beast held on dead_id during succession")
	assert_eq(str(s.db.get_record("people", b_fe_other).get("owner_id", "")), dead_id, "2nd FE beast held on dead_id during succession")
	assert_eq(s.player.insect_colonies.size(), 2, "insect_colonies held intact during succession")
	assert_eq(s.player.linh_thach, 5000, "material estate purse held intact during succession")
	assert_eq(str(s.db.get_record("items", dead_art_id).get("owner_id", "")), dead_id, "unbound artifact held intact during succession")
	assert_eq(int(s.db.get_record("people", default_npc_id).get("linh_thach", 0)), 100, "default Inheritance.heir_of NPC did NOT prematurely receive purse")

	# 2. Save & reload mid-"succession" -> holding state & was_natal priority survive intact!
	var s2: GameSession = _json_roundtrip(s)
	assert_eq(s2.playthrough_status, "succession", "reloaded status stays succession")
	assert_false(bool(s2.db.get_record("people", b_fe_natal).get("is_natal", true)), "reloaded is_natal stays false")
	assert_eq(str(s2.db.get_record("people", b_cf).get("owner_id", "")), dead_id, "reloaded CF beast still held")
	assert_eq(str(s2.db.get_record("people", b_fe_natal).get("owner_id", "")), dead_id, "reloaded Natal FE beast still held")
	assert_eq(s2.player.insect_colonies.size(), 2, "reloaded insect_colonies still held")
	assert_eq(s2.player.linh_thach, 5000, "reloaded purse still held")

	# 3. Call succeed_heir(heir_id) -> settles BOTH estate & companions to chosen heir_id!
	var res: Dictionary = s2.succeed_heir(heir_id, {})
	assert_true(bool(res.ok), "succeed_heir succeeded: %s" % str(res.lines))
	assert_eq(s2.player.id, heir_id, "active player is chosen QR heir")
	assert_eq(s2.player.realm_index, 0, "chosen heir is QR (realm 0)")

	# Unified chosen-heir material estate settlement (Formula D: QR cap = 200 LT, breakthrough items excluded).
	assert_eq(s2.player.linh_thach, 250, "chosen QR heir received Formula D capped 200 LT on top of 50 LT (not default Dao Lu)")
	assert_eq(int(s2.db.get_record("people", default_npc_id).get("linh_thach", 0)), 100, "default Inheritance.heir_of NPC untouched")
	assert_eq(str(s2.db.get_record("items", dead_art_id).get("owner_id", "")), heir_id, "chosen heir inherited unbound signature artifact")
	assert_true(str(s2.db.get_record("items", bt_pill_id).get("owner_id", "")) != heir_id, "breakthrough pill excluded from heir transfer")
	assert_true(str(s2.db.get_record("items", bt_herb_id).get("owner_id", "")) != heir_id, "breakthrough main herb excluded from heir transfer")

	# Beast transfer: CF (+2) released, 2nd FE released, former Natal FE transferred into the 1 free slot!
	var r_cf: Dictionary = s2.db.get_record("people", b_cf)
	var r_fe_other: Dictionary = s2.db.get_record("people", b_fe_other)
	var r_fe_natal: Dictionary = s2.db.get_record("people", b_fe_natal)
	assert_eq(str(r_cf.get("owner_id", "")), "", "CF beast (+2) released to wilds")
	assert_false(bool(r_cf.get("is_natal", true)), "CF beast is_natal == false")
	assert_eq(str(r_fe_other.get("owner_id", "")), "", "over-slot 2nd FE beast released to wilds")
	assert_eq(str(r_fe_natal.get("owner_id", "")), heir_id, "former Natal FE beast won sort tie-break and transferred to heir")
	assert_eq(int(r_fe_natal.get("loyalty", 0)), 60, "inherited beast loyalty == 60")
	assert_false(bool(r_fe_natal.get("is_natal", true)), "inherited former Natal beast has is_natal == false")
	assert_near(float(r_fe_natal.get("bond_years", -1.0)), 0.0, 1e-6, "inherited beast bond_years reset to 0")
	assert_true(s2.player.beasts.has(heir_pre_beast) and s2.player.beasts.has(b_fe_natal), "heir owns pre-existing + inherited Natal FE beast")
	assert_eq(s2.player.beasts.size(), 2, "heir beast count equals beast_slots_total = 2")

	# Dead player record cleared.
	var dead_after: Dictionary = s2.db.get_record("people", dead_id)
	assert_eq(Array(dead_after.get("insect_colonies", ["stale"])).size(), 0, "dead player insect_colonies cleared to []")
	assert_eq(Array(dead_after.get("beasts", ["stale"])).size(), 0, "dead player beasts cleared to []")

	# Colony transfer: T1 in maintain, T2 in dormant with heirloom_locked = true, deploy_count = 0, dormant_seasons = 0.
	assert_eq(s2.player.insect_colonies.size(), 2, "heir inherited both T1 and T2 colonies into 2 slots")
	var col_t1: Dictionary = s2.colonies.find_by_species(s2.player, "han_tam")
	var col_t2: Dictionary = s2.colonies.find_by_species(s2.player, "thiet_khai")
	assert_eq(str(col_t1.get("mode", "")), "maintain", "T1 (+1) colony transferred in maintain")
	assert_false(bool(col_t1.get("heirloom_locked", true)), "T1 colony not heirloom_locked")
	assert_eq(str(col_t2.get("mode", "")), "dormant", "T2 (+2) colony transferred in dormant")
	assert_true(bool(col_t2.get("heirloom_locked", false)), "T2 (+2) colony has heirloom_locked == true")
	assert_eq(int(col_t2.get("deploy_count", -1)), 0, "T2 heirloom colony deploy_count == 0")
	assert_eq(int(col_t2.get("dormant_seasons", -1)), 0, "T2 heirloom colony dormant_seasons == 0")

	# Verify waking heirloom_locked T2 colony is refused while QR.
	var wake_refused: Dictionary = s2.set_colony_mode(str(col_t2.id), "maintain")
	assert_false(bool(wake_refused.ok), "waking heirloom_locked T2 colony refused at QR")
	assert_eq(str(wake_refused.get("reason", "")), "heirloom_locked", "refusal reason is heirloom_locked")

	# 4. Advance 10 seasons (> 8 grace) with has_active_pen == false -> T2 dormant_seasons stays 0 and 0 decay!
	assert_false(BeastKeeper.has_active_pen(s2.gd, s2.db, s2.player), "precondition: has_active_pen == false")
	s2.player.linh_thach = 50000
	for _i in 10:
		s2._pass_season("")
	col_t2 = s2.colonies.find_by_species(s2.player, "thiet_khai")
	assert_true(bool(col_t2.get("heirloom_locked", false)), "T2 stays heirloom_locked across 10 QR seasons")
	assert_eq(int(col_t2.get("dormant_seasons", -1)), 0, "heirloom_locked paused dormant_seasons at 0 across 10 seasons")
	assert_eq(int(col_t2.get("count", 0)), 100, "heirloom_locked T2 colony suffered 0 decay across 10 seasons")

	# 5. Break through to FE (realm 1) -> unlocks T2 heirloom with 0 immediate decay on breakthrough turn!
	s2.player.realm_index = 1
	s2._on_breakthrough_succeeded()
	col_t2 = s2.colonies.find_by_species(s2.player, "thiet_khai")
	assert_false(bool(col_t2.get("heirloom_locked", true)), "FE breakthrough unlocked T2 heirloom colony")
	assert_eq(int(col_t2.get("dormant_seasons", -1)), 0, "dormant_seasons still 0 immediately upon unlock")
	s2._pass_season("")
	col_t2 = s2.colonies.find_by_species(s2.player, "thiet_khai")
	assert_eq(int(col_t2.get("count", 0)), 100, "0 immediate decay on FE breakthrough turn")
	assert_eq(int(col_t2.get("dormant_seasons", -1)), 1, "dormant_seasons cleanly started at 1 after unlock")
	var wake_ok: Dictionary = s2.set_colony_mode(str(col_t2.id), "maintain")
	assert_true(bool(wake_ok.ok), "unlocked T2 colony wakes cleanly at FE: %s" % str(wake_ok.lines))

	s.shutdown()
	s2.shutdown()


func test_ac1_cap17_combined_roster_guard_plus1_beast_cap_and_duplicate_species() -> void:
	# Part A: Cap #17 heir with pre-existing beast + inherited beast + inherited colony + duplicate species skip.
	var s: GameSession = _make_session(7002, "continue")
	var dead_id: String = s.player.id
	s.player.realm_index = 2
	s.sync_player()

	var heir_id: String = _make_npc(s, "Hợp Thể Đệ Tử", 0, 22.0, {
		"thien_phu": {"than_hon": 80, "ngo_tinh": 50, "can_cot": 50, "co_duyen": 50, "khi_van": 50, "dao_tam": 50},
		"skills": {"ngu_thu": {"level": 6, "xp": 0.0}},
		"capabilities": [17],
		"beasts": [],
		"insect_colonies": [_make_colony("heir_dup", "bich_doc", 0, 50, "maintain")],
	})
	Ties.set_master(s.gd, s.db, heir_id, dead_id, s.season_index())
	var heir_pre_b: String = _add_beast(s, heir_id, "Ấu Hạc Của Đệ Tử", 0, 0, 80, false, 0.0)

	# Dying parent has 1 FE beast, 1 duplicate bich_doc colony, and 1 new han_tam colony.
	var parent_fe: String = _add_beast(s, dead_id, "Trúc Cơ Hạc", 1, 1, 90, true, 8.0)
	s.player.insect_colonies.append(_make_colony("parent_dup", "bich_doc", 1, 120, "breed"))
	s.player.insect_colonies.append(_make_colony("parent_new", "han_tam", 1, 90, "breed"))
	s.sync_player()

	s._end_life("Tọa hóa", "", "old_age")
	var succ: Dictionary = s.succeed_heir(heir_id, {})
	assert_true(bool(succ.ok), "Cap #17 heir succession succeeded: %s" % str(succ.lines))

	# Duplicate bich_doc skipped (heir keeps original heir_dup); han_tam transferred.
	assert_eq(s.player.insect_colonies.size(), 2, "duplicate species skipped; heir has 2 distinct colonies")
	assert_eq(str(s.colonies.find_by_species(s.player, "bich_doc").get("id", "")), "heir_dup", "heir kept pre-existing bich_doc (parent duplicate skipped)")
	assert_false(s.colonies.find_by_species(s.player, "han_tam").is_empty(), "non-duplicate han_tam inherited")

	# Cap #17 combined roster guard: max 1 active companion total (extra beasts active_in_combat=false AND ALL colonies deploy_count=0)!
	var active_beasts: int = 0
	for bid in s.player.beasts:
		if bool(s.db.get_record("people", str(bid)).get("active_in_combat", false)):
			active_beasts += 1
	assert_eq(active_beasts, 1, "Cap #17 combined roster guard leaves exactly 1 active beast")
	assert_true(bool(s.db.get_record("people", parent_fe).get("active_in_combat", false)), "higher-realm inherited FE beast selected as sole active companion")
	assert_false(bool(s.db.get_record("people", heir_pre_b).get("active_in_combat", true)), "lower-realm pre-existing QR beast auto-benched")
	for col in s.player.insect_colonies:
		assert_eq(int(col.get("deploy_count", -1)), 0, "Cap #17 combined roster guard zeroed deploy_count on colony %s" % str(col.id))

	# Part B: Non-Cap-#17 heir already owning 1 active +1 beast + inheriting a 2nd +1 beast -> max 1 active +1 beast!
	var s2: GameSession = _make_session(7003, "continue")
	var dead2: String = s2.player.id
	s2.player.realm_index = 2
	s2.sync_player()
	var heir2: String = _make_npc(s2, "Đệ Tử Song Thú", 0, 22.0, {
		"thien_phu": {"than_hon": 80, "ngo_tinh": 50, "can_cot": 50, "co_duyen": 50, "khi_van": 50, "dao_tam": 50},
		"beasts": [],
		"insect_colonies": [],
	})
	Ties.set_master(s2.gd, s2.db, heir2, dead2, s2.season_index())
	_add_beast(s2, heir2, "Trúc Cơ Thú Sẵn Có", 1, 0, 80, false, 0.0)
	_add_beast(s2, dead2, "Trúc Cơ Thú Kế Thừa", 1, 2, 90, false, 0.0)
	s2._end_life("Tọa hóa", "", "old_age")
	var succ2: Dictionary = s2.succeed_heir(heir2, {})
	assert_true(bool(succ2.ok), "non-Cap-#17 heir succession succeeded")
	var active_cross: int = 0
	for bid in s2.player.beasts:
		var br: Dictionary = s2.db.get_record("people", str(bid))
		if bool(br.get("active_in_combat", false)) and int(br.get("realm_index", 0)) > s2.player.realm_index:
			active_cross += 1
	assert_eq(active_cross, 1, "Rule 5 combined roster guard leaves at most 1 active +1 Spirit Beast")

	s.shutdown()
	s2.shutdown()


func test_ac1_failed_continue_tribulation_runs_f6_loss_before_succession_holding() -> void:
	# Helper stub producing a deterministic knockout loss or win without touching session.rng.
	var loss_fight := func(_req: FightRequest) -> FightResult:
		var res := FightResult.new()
		res.winner = FightResult.Winner.B
		res.ending = FightResult.Ending.KNOCKOUT
		res.fled_side = "none"
		res.seconds = 12.0
		res.a_end = FighterEnd.new()
		res.a_end.health = 0.0
		res.a_end.health_max = 100.0
		res.a_end.linh_luc = 10.0
		res.a_end.linh_luc_base = 100.0
		res.a_end.down = true
		res.a_end.crossed = true
		res.b_end = FighterEnd.new()
		res.b_end.health = 60.0
		res.b_end.health_max = 100.0
		res.b_end.linh_luc = 60.0
		res.b_end.linh_luc_base = 100.0
		return res

	var win_fight := func(_req: FightRequest) -> FightResult:
		var res := FightResult.new()
		res.winner = FightResult.Winner.A
		res.ending = FightResult.Ending.KNOCKOUT
		res.fled_side = "none"
		res.seconds = 10.0
		res.a_end = FighterEnd.new()
		res.a_end.health = 80.0
		res.a_end.health_max = 100.0
		res.a_end.linh_luc = 80.0
		res.a_end.linh_luc_base = 100.0
		res.a_end.down = false
		res.a_end.crossed = false
		res.b_end = FighterEnd.new()
		res.b_end.health = 0.0
		res.b_end.health_max = 100.0
		res.b_end.linh_luc = 0.0
		res.b_end.linh_luc_base = 100.0
		res.b_end.down = true
		return res

	# Part A: Failed Continue-mode Tribulation runs F6 "loss" strictly BEFORE _end_life() enters "succession".
	var s: GameSession = _make_session(7004, "continue")
	var steps: Array = Array(TribulationRules.config(s.gd).get("tribulation_steps", []))
	assert_false(steps.is_empty(), "precondition: tribulation steps configured")
	var tk_step: Dictionary = steps[0]
	var from_r: int = s.gd.realm_index(str(tk_step.get("from_realm", "nguyen_anh")))
	var to_r: int = s.gd.realm_index(str(tk_step.get("to_realm", "hoa_than")))
	s.player.realm_index = from_r
	s.player.stage = 3
	s.player.level = Ladder.band(s.gd, from_r)[1]
	s.player.npc_traits.clear()
	s.player.linh_thach = 1000
	var b_trib: String = _add_beast(s, s.player.id, "Hộ Kiếp Hạc", from_r, 1, 95, true, 5.0)
	s.player.insect_colonies.append(_make_colony("col_trib", "thiet_khai", from_r, 200, "maintain", {"deploy_count": 200}))
	s.sync_player()

	var heir_id: String = _make_npc(s, "Kế Kiếp Đệ Tử", from_r, 80.0, {
		"thien_phu": {"than_hon": 80, "ngo_tinh": 50, "can_cot": 50, "co_duyen": 50, "khi_van": 50, "dao_tam": 50},
		"skills": {"ngu_thu": {"level": 6, "xp": 0.0}},
		"beasts": [],
		"insect_colonies": [],
	})
	Ties.set_master(s.gd, s.db, heir_id, s.player.id, s.season_index())

	s.tribulation_fight_fn = loss_fight
	s._run_tribulation(tk_step, s.gd.realm(to_r), s.sheet())

	assert_eq(s.playthrough_status, "succession", "failed Continue tribulation entered succession")
	var comp_out: Dictionary = Dictionary(s.last_tribulation.get("companion_outcomes", {}))
	assert_eq(str(comp_out.get("outcome", "")), "loss", "failed Continue tribulation ran F6 with outcome='loss'")
	# F6 loss base_loss = 0.30 on 200 deployed insects -> count reduced to 140 BEFORE entering succession!
	var held_col: Dictionary = s.colonies.find_colony(s.player, "col_trib")
	assert_eq(int(held_col.get("count", 0)), 140, "F6 loss attrition (200 -> 140) ran strictly before _end_life() entered succession")
	assert_false(bool(s.db.get_record("people", b_trib).get("is_natal", true)), "Natal flag cleared on tribulation death")

	# Succeeding heir receives the post-loss 140-count colony!
	s.karma = 100
	var succ: Dictionary = s.succeed_heir(heir_id, {})
	assert_true(bool(succ.ok), "heir succeeded after tribulation death: %s" % str(succ.lines))
	var inh_col: Dictionary = s.colonies.find_by_species(s.player, "thiet_khai")
	assert_eq(int(inh_col.get("count", 0)), 140, "heir inherited post-loss 140-count colony cleanly")

	# Part B: 3-wave knockout survival runs F6 "narrow_win" once post-run (0 inter-wave attrition, outer rng byte-identical vs no-companion twin).
	var s2: GameSession = _make_session(7005, "continue")
	var s2_ref: GameSession = _make_session(7005, "continue")
	for sx in [s2, s2_ref]:
		sx.player.realm_index = from_r
		sx.player.stage = 3
		sx.player.level = Ladder.band(sx.gd, from_r)[1]
		sx.player.npc_traits.clear()
		sx.tribulation_fight_fn = win_fight
	_add_beast(s2, s2.player.id, "Hộ Kiếp Thanh Hạc", from_r, 1, 95, true, 5.0)
	s2.player.insect_colonies.append(_make_colony("col_surv", "thiet_khai", from_r, 200, "maintain", {"deploy_count": 200}))
	s2.sync_player()
	s2_ref.sync_player()
	# Pin identical rng.seed & rng.state before running tribulation on both twins.
	s2.rng.seed = 700599
	s2_ref.rng.seed = 700599
	s2._run_tribulation(tk_step, s2.gd.realm(to_r), s2.sheet())
	s2_ref._run_tribulation(tk_step, s2_ref.gd.realm(to_r), s2_ref.sheet())
	assert_true(bool(s2.last_tribulation.get("survived", false)), "tribulation survived all waves")
	assert_eq(str(Dictionary(s2.last_tribulation.get("companion_outcomes", {})).get("outcome", "")), "narrow_win", "survived tribulation ran F6 narrow_win once")
	# 200 * 0.08 = 16 lost once (NOT 3x across waves!) -> 184 survivors.
	assert_eq(int(s2.colonies.find_colony(s2.player, "col_surv").get("count", 0)), 184, "single post-run narrow_win attrition (200 -> 184, 0 inter-wave attrition)")
	assert_eq(s2.rng.state, s2_ref.rng.state, "tribulation F6 pass left outer world rng.state byte-identical vs companion-free twin")

	s.shutdown()
	s2.shutdown()
	s2_ref.shutdown()


# --- AC-2: succeed_rebirth(), end_playthrough() & One-Life Wild Release ---------------------

func test_ac2_succeed_rebirth_end_playthrough_and_one_life_companion_release() -> void:
	# Case A: succeed_rebirth() from "succession".
	var s_reb: GameSession = _make_session(7010, "continue")
	var dead_reb: String = s_reb.player.id
	s_reb.player.linh_thach = 800
	var reb_default_heir: String = _make_npc(s_reb, "Thừa Kế Mặc Định", 1, 35.0, {"linh_thach": 20})
	Ties.set_master(s_reb.gd, s_reb.db, reb_default_heir, dead_reb, s_reb.season_index())
	var reb_item: Dictionary = s_reb.items.artifact(s_reb.rng, 1, 1, "hoa", "phi_kiem", "Di Kiếm Tái Sinh")
	reb_item["owner_id"] = dead_reb
	var reb_item_id: String = s_reb.db.add("items", reb_item)
	var b_reb_alive: String = _add_beast(s_reb, dead_reb, "Hạc Sống", 1, 1, 90, true, 5.0)
	var b_reb_dead: String = _add_beast(s_reb, dead_reb, "Hạc Đã Chết", 0, 0, 50, false, 0.0, {"alive": false, "death_cause": "old_age"})
	s_reb.db.mark_dead(b_reb_dead)
	s_reb.player.insect_colonies.append(_make_colony("col_reb", "bich_doc", 0, 60, "maintain"))
	s_reb.sync_player()

	s_reb._end_life("Tọa hóa", "", "old_age")
	assert_eq(s_reb.playthrough_status, "succession", "rebirth fixture entered succession")
	var reb_res: Dictionary = s_reb.succeed_rebirth({"name": "Tái Sinh Giả", "origin": "tan_tu"})
	assert_true(bool(reb_res.ok), "succeed_rebirth succeeded: %s" % str(reb_res.lines))
	assert_eq(str(s_reb.db.get_record("people", b_reb_alive).get("owner_id", "")), "", "succeed_rebirth released surviving beast to wilds")
	assert_false(bool(s_reb.db.get_record("people", b_reb_alive).get("is_natal", true)), "succeed_rebirth cleared is_natal")
	assert_true(bool(s_reb.db.get_record("people", b_reb_alive).get("alive", false)), "surviving beast stayed alive")
	assert_false(bool(s_reb.db.get_record("people", b_reb_dead).get("alive", true)), "already-dead beast NOT resurrected on rebirth release")
	assert_eq(Array(s_reb.db.get_record("people", dead_reb).get("insect_colonies", ["stale"])).size(), 0, "dead_player.insect_colonies cleared to [] on rebirth")
	assert_eq(int(s_reb.db.get_record("people", dead_reb).get("linh_thach", -1)), 0, "dead_player purse settled on rebirth")
	assert_true(str(s_reb.db.get_record("items", reb_item_id).get("owner_id", "")) != dead_reb, "dead_player unbound item settled on rebirth")

	# Case B: end_playthrough() from "succession".
	var s_end: GameSession = _make_session(7011, "continue")
	var dead_end: String = s_end.player.id
	s_end.player.linh_thach = 600
	var end_item: Dictionary = s_end.items.artifact(s_end.rng, 1, 1, "kim", "phi_kiem", "Di Kiếm Chung Cuộc")
	end_item["owner_id"] = dead_end
	var end_item_id: String = s_end.db.add("items", end_item)
	var b_end_alive: String = _add_beast(s_end, dead_end, "Linh Lang Sống", 1, 0, 85, true, 3.0)
	var b_end_dead: String = _add_beast(s_end, dead_end, "Linh Lang Chết", 0, 0, 40, false, 0.0, {"alive": false, "death_cause": "old_age"})
	s_end.db.mark_dead(b_end_dead)
	s_end.player.insect_colonies.append(_make_colony("col_end", "han_tam", 0, 50, "maintain"))
	s_end.sync_player()

	s_end._end_life("Tọa hóa", "", "old_age")
	var end_res: Dictionary = s_end.end_playthrough()
	assert_true(bool(end_res.ok), "end_playthrough succeeded")
	assert_eq(s_end.playthrough_status, "ended", "status is ended")
	assert_eq(str(s_end.db.get_record("people", b_end_alive).get("owner_id", "")), "", "end_playthrough released surviving beast to wilds")
	assert_false(bool(s_end.db.get_record("people", b_end_alive).get("is_natal", true)), "end_playthrough cleared is_natal")
	assert_false(bool(s_end.db.get_record("people", b_end_dead).get("alive", true)), "already-dead beast NOT resurrected on end_playthrough")
	assert_eq(s_end.player.insect_colonies.size(), 0, "dead_player.insect_colonies cleared to [] on end_playthrough")
	assert_eq(s_end.player.linh_thach, 0, "held purse settled via Rule 9 / Formula F on end_playthrough")
	assert_true(str(s_end.db.get_record("items", end_item_id).get("owner_id", "")) != dead_end, "held item moved by items_on_death on end_playthrough")

	# Case C: One-Life _end_life() immediately releases beasts & clears colonies.
	var s_ol: GameSession = _make_session(7012, "one_life")
	var dead_ol: String = s_ol.player.id
	s_ol.player.linh_thach = 400
	var b_ol_alive: String = _add_beast(s_ol, dead_ol, "Nhất Sinh Hạc", 1, 0, 88, true, 4.0)
	var b_ol_dead: String = _add_beast(s_ol, dead_ol, "Nhất Sinh Hạc Chết", 0, 0, 40, false, 0.0, {"alive": false, "death_cause": "old_age"})
	s_ol.db.mark_dead(b_ol_dead)
	s_ol.player.insect_colonies.append(_make_colony("col_ol", "xich_diem", 0, 40, "breed"))
	s_ol.sync_player()

	s_ol._end_life("Tọa hóa", "", "old_age")
	assert_eq(s_ol.playthrough_status, "ended", "One-Life death sets status ended")
	assert_eq(s_ol.player.linh_thach, 0, "One-Life purse settled immediately")
	assert_eq(str(s_ol.db.get_record("people", b_ol_alive).get("owner_id", "")), "", "One-Life immediately released surviving beast to wilds")
	assert_false(bool(s_ol.db.get_record("people", b_ol_alive).get("is_natal", true)), "One-Life cleared is_natal")
	assert_false(bool(s_ol.db.get_record("people", b_ol_dead).get("alive", true)), "One-Life did NOT resurrect already-dead beast")
	assert_eq(s_ol.player.insect_colonies.size(), 0, "One-Life cleared dead_player.insect_colonies to []")

	s_reb.shutdown()
	s_end.shutdown()
	s_ol.shutdown()


# --- AC-3: 3-Group Codex.BOOK_BEASTS & travel/teleport/blink Owned-Beast Relocation ---------

func test_ac3_codex_book_beasts_3_groups_and_travel_teleport_blink_relocation() -> void:
	var store := CodexStore.new("")
	var s: GameSession = _make_session(7020, "continue", store)
	var cat: Dictionary = s.codex._authored_catalogue(Codex.BOOK_BEASTS)
	assert_eq(cat.size(), 37, "Codex.BOOK_BEASTS catalogue loads all 37 entries (21 authored + 8 families + 8 insects)")

	var authored_count: int = 0
	var family_count: int = 0
	var insect_count: int = 0
	for k in cat.keys():
		var ks: String = str(k)
		if ks.begins_with("family:"):
			family_count += 1
		elif ks.begins_with("insect:"):
			insect_count += 1
		else:
			authored_count += 1
	assert_eq(authored_count, 21, "21 authored beasts in BOOK_BEASTS")
	assert_eq(family_count, 8, "8 Spirit Beast Families in BOOK_BEASTS")
	assert_eq(insect_count, 8, "8 Spirit Insect species in BOOK_BEASTS")

	# Record one from each group and verify resolution.
	assert_true(s.codex.record(Codex.BOOK_BEASTS, "tieu_loan", CodexStore.LEVEL_KNOWN, s.player, false, s.year), "recorded authored beast tieu_loan")
	assert_true(s.codex.record(Codex.BOOK_BEASTS, "family:crane_raptor", CodexStore.LEVEL_KNOWN, s.player, false, s.year), "recorded family:crane_raptor")
	assert_true(s.codex.record(Codex.BOOK_BEASTS, "insect:thiet_khai", CodexStore.LEVEL_KNOWN, s.player, false, s.year), "recorded insect:thiet_khai")
	var vis: Array = s.codex.visible_entries(Codex.BOOK_BEASTS)
	var vis_ids: Array = vis.map(func(e): return str(e.id))
	assert_eq(vis.size(), 3, "all 3 recorded BOOK_BEASTS groups appear in visible_entries")
	assert_true(vis_ids.has("tieu_loan") and vis_ids.has("family:crane_raptor") and vis_ids.has("insect:thiet_khai"), "all 3 group IDs resolved cleanly")

	# Relocation across travel, teleport(), and blink() — living owned beasts move; dead beast stays put!
	var places: Array = s.db.all("places")
	assert_true(places.size() >= 4, "world has at least 4 places")
	var p0: String = str(places[0].id)
	var p1: String = str(places[1].id)
	var p2: String = str(places[2].id)
	var p3: String = str(places[3].id)

	# Ensure teleport arrays on p1 & p2 and direct links p0 -> p1.
	var r0: Dictionary = s.db.get_record("places", p0)
	var r1: Dictionary = s.db.get_record("places", p1)
	var r2: Dictionary = s.db.get_record("places", p2)
	r0["links"] = [{"to": p1, "seasons": 0.25}]
	r1["array"] = true
	r2["array"] = true
	s.db.put("places", r0)
	s.db.put("places", r1)
	s.db.put("places", r2)

	s.player.location_id = p0
	s.player.linh_thach = 50000
	s.player.visited = [p0, p3]
	s.player.grant_capability(21)
	s.knowledge = null
	var b1: String = _add_beast(s, s.player.id, "Linh Hạc Một", 0, 0, 90)
	var b2: String = _add_beast(s, s.player.id, "Linh Hạc Hai", 0, 0, 90)
	var b_dead: String = _add_beast(s, s.player.id, "Hạc Đã Mất", 0, 0, 50, false, 0.0, {"alive": false, "death_cause": "old_age"})
	s.db.mark_dead(b_dead)
	s.sync_player()

	# 1. travel -> p1
	var tr: Dictionary = s.travel(p1)
	assert_true(bool(tr.ok), "travel to p1 succeeded: %s" % str(tr.lines))
	assert_eq(s.player.location_id, p1, "player arrived at p1")
	assert_eq(str(s.db.get_record("people", b1).get("location_id", "")), p1, "living beast 1 relocated on travel")
	assert_eq(str(s.db.get_record("people", b2).get("location_id", "")), p1, "living beast 2 relocated on travel")
	assert_eq(str(s.db.get_record("people", b_dead).get("location_id", "")), p0, "dead beast NOT relocated on travel")

	# 2. teleport -> p2
	s.pending_event = {}
	var tp: Dictionary = s.teleport(p2)
	assert_true(bool(tp.ok), "teleport to p2 succeeded: %s" % str(tp.lines))
	assert_eq(s.player.location_id, p2, "player teleported to p2")
	assert_eq(str(s.db.get_record("people", b1).get("location_id", "")), p2, "living beast 1 relocated on teleport")
	assert_eq(str(s.db.get_record("people", b2).get("location_id", "")), p2, "living beast 2 relocated on teleport")
	assert_eq(str(s.db.get_record("people", b_dead).get("location_id", "")), p0, "dead beast NOT relocated on teleport")

	# 3. blink -> p3
	s.pending_event = {}
	var bl: Dictionary = s.blink(p3)
	assert_true(bool(bl.ok), "blink to p3 succeeded: %s" % str(bl.lines))
	assert_eq(s.player.location_id, p3, "player blinked to p3")
	assert_eq(str(s.db.get_record("people", b1).get("location_id", "")), p3, "living beast 1 relocated on blink")
	assert_eq(str(s.db.get_record("people", b2).get("location_id", "")), p3, "living beast 2 relocated on blink")
	assert_eq(str(s.db.get_record("people", b_dead).get("location_id", "")), p0, "dead beast NOT relocated on blink")

	s.shutdown()


# --- AC-4: SAVE_VERSION = 3 Deep-Equal Round-Trip & Legacy v3 Additive Migration Defaults ---

func test_ac4_save_version_3_deep_equal_roundtrip_and_legacy_v3_defaults() -> void:
	var s: GameSession = _make_session(7030, "continue")
	assert_eq(GameSession.SAVE_VERSION, 3, "SAVE_VERSION stays 3 (no bump)")

	# Confirm all 21 authored beasts exist in WorldDB.
	var authored_ids: Array = []
	for p in s.db.all("people"):
		if bool(p.get("is_beast", false)) and str(p.get("cast_key", "")) != "":
			authored_ids.append(str(p.id))
	assert_eq(authored_ids.size(), 21, "live session holds all 21 authored beasts")

	# Add extended player beasts with all v2 fields & same-turn flags set BEFORE Step 13b.
	var b_ext1: String = _add_beast(s, s.player.id, "Linh Hạc Mộc", 1, 2, 92, true, 4.25, {
		"nickname": "Tiểu Bạch",
		"tu_vi": 47.5,
		"injured_seasons": 2,
		"injured_this_season": true,
		"hatched_this_season": true,
		"advance_insight_pp": 15.0,
		"active_in_combat": true,
	})
	var b_ext2: String = _add_beast(s, s.player.id, "Băng Lang", 0, 1, 75, false, 0.0, {
		"nickname": "Hàn Nha",
		"family_id": "wolf_hound",
		"tags": ["wolf", "companion"],
		"active_in_combat": false,
		"injured_seasons": 0,
	})
	# Add 2 Insect Colonies covering every single colony field including same-turn & heirloom flags.
	var col1: Dictionary = _make_colony("col_rt1", "thiet_khai", 2, 180, "breed", {
		"deploy_count": 120,
		"breed_target": 250,
		"diet_credit": 18.5,
		"stone_substitute": true,
		"sovereign": true,
		"evolve_insight_pp": 10.0,
		"dormant_seasons": 0,
		"prepaid_feed_lt": 7,
		"hatched_this_season": true,
		"evolved_this_season": true,
		"heirloom_locked": false,
	})
	var col2: Dictionary = _make_colony("col_rt2", "u_anh", 3, 95, "dormant", {
		"deploy_count": 0,
		"breed_target": 0,
		"diet_credit": 0.0,
		"stone_substitute": false,
		"sovereign": false,
		"evolve_insight_pp": 20.0,
		"dormant_seasons": 4,
		"prepaid_feed_lt": 0,
		"hatched_this_season": false,
		"evolved_this_season": false,
		"heirloom_locked": true,
	})
	s.player.insect_colonies = [col1, col2]
	s.sync_player()

	# Snapshot pre-save records for comparison.
	var before_authored: Dictionary = {}
	for aid in authored_ids:
		before_authored[aid] = s.db.get_record("people", str(aid)).duplicate(true)
	var before_ext1: Dictionary = s.db.get_record("people", b_ext1).duplicate(true)
	var before_ext2: Dictionary = s.db.get_record("people", b_ext2).duplicate(true)
	var before_cols: Array = s.player.insect_colonies.duplicate(true)

	# Write & read through real SaveStore (full_precision JSON + crash-safe swap) into a temp test folder.
	var test_dir: String = "user://test_sb007_roundtrip_%d" % Time.get_ticks_usec()
	var store := SaveStore.new(test_dir)
	var dump: Dictionary = s.to_dict()
	assert_eq(int(dump.version), 3, "serialized save version == 3")
	var w_err: int = store.write("sb007_slot", dump)
	assert_eq(w_err, OK, "SaveStore.write succeeded")
	var loaded_raw: Variant = store.read("sb007_slot")
	assert_true(loaded_raw is Dictionary, "SaveStore.read returned Dictionary")

	var s2 := GameSession.new(_gd_small(), LlmService.new(_gd_small()), TestFixtures.tree(), s.codex_store)
	s2.ratings_background = false
	var lr: Dictionary = s2.load_dict(loaded_raw)
	assert_true(bool(lr.ok), "SaveStore round-trip load_dict succeeded: %s" % str(lr.lines))

	# Verify all 21 authored beasts round-tripped deep-equal with exact int types.
	for aid in authored_ids:
		var after_b: Dictionary = s2.db.get_record("people", str(aid))
		assert_true(_json_normalized_equal(before_authored[aid], after_b), "authored beast %s round-tripped deep-equal" % str(aid))
		assert_eq(typeof(after_b["realm_index"]), TYPE_INT, "authored beast %s realm_index is TYPE_INT" % str(aid))
		assert_eq(typeof(after_b["stage"]), TYPE_INT, "authored beast %s stage is TYPE_INT" % str(aid))
		assert_eq(typeof(after_b["loyalty"]), TYPE_INT, "authored beast %s loyalty is TYPE_INT" % str(aid))
		assert_eq(typeof(after_b["injured_seasons"]), TYPE_INT, "authored beast %s injured_seasons is TYPE_INT" % str(aid))

	# Verify extended player beasts round-tripped deep-equal with exact types & same-turn flags intact!
	var after_ext1: Dictionary = s2.db.get_record("people", b_ext1)
	var after_ext2: Dictionary = s2.db.get_record("people", b_ext2)
	assert_true(_json_normalized_equal(before_ext1, after_ext1), "extended beast 1 round-tripped deep-equal")
	assert_true(_json_normalized_equal(before_ext2, after_ext2), "extended beast 2 round-tripped deep-equal")
	assert_eq(str(after_ext1.get("nickname", "")), "Tiểu Bạch", "nickname round-tripped")
	assert_true(bool(after_ext1.get("injured_this_season", false)), "injured_this_season round-tripped true before Step 13b")
	assert_true(bool(after_ext1.get("hatched_this_season", false)), "hatched_this_season round-tripped true before Step 13b")
	assert_false(bool(after_ext2.get("active_in_combat", true)), "active_in_combat=false round-tripped")
	for int_k in ["realm_index", "stage", "loyalty", "injured_seasons"]:
		assert_eq(typeof(after_ext1[int_k]), TYPE_INT, "beast field %s is TYPE_INT after JSON load" % int_k)

	# Verify both insect colonies round-tripped deep-equal with exact TYPE_INT on ALL int fields!
	assert_true(_json_normalized_equal(before_cols, s2.player.insect_colonies), "insect_colonies round-tripped deep-equal")
	assert_eq(s2.player.insect_colonies.size(), 2, "2 insect colonies restored")
	var ac1: Dictionary = s2.player.insect_colonies[0]
	var ac2: Dictionary = s2.player.insect_colonies[1]
	for int_ck in ["tier", "count", "deploy_count", "breed_target", "dormant_seasons", "prepaid_feed_lt"]:
		assert_eq(typeof(ac1[int_ck]), TYPE_INT, "colony 1 field %s is TYPE_INT" % int_ck)
		assert_eq(typeof(ac2[int_ck]), TYPE_INT, "colony 2 field %s is TYPE_INT" % int_ck)
	assert_true(bool(ac1["hatched_this_season"]) and bool(ac1["evolved_this_season"]), "colony same-turn flags round-tripped true before Step 13b")
	assert_true(bool(ac2["heirloom_locked"]), "heirloom_locked round-tripped true")
	assert_near(float(ac1["diet_credit"]), 18.5, 1e-6, "diet_credit round-tripped")
	assert_eq(int(ac1["prepaid_feed_lt"]), 7, "prepaid_feed_lt round-tripped")

	# Verify legacy pre-v2-beasts SAVE_VERSION = 3 fixture applies additive idempotent defaults!
	var legacy_d: Dictionary = JSON.parse_string(JSON.stringify(dump, "", false, true))
	var leg_people: Dictionary = legacy_d["db"]["tables"]["people"]
	var leg_player: Dictionary = leg_people[s.player.id]
	leg_player.erase("insect_colonies")
	var leg_beast: Dictionary = leg_people[b_ext2]
	for drop_k in ["active_in_combat", "injured_seasons", "tu_vi", "injured_this_season", "hatched_this_season", "nickname", "family_id", "tags", "is_natal", "bond_years", "advance_insight_pp"]:
		leg_beast.erase(drop_k)
	leg_beast["beast_tags"] = ["crane", "bird"]

	var s_leg := GameSession.new(_gd_small(), LlmService.new(_gd_small()), TestFixtures.tree(), s.codex_store)
	s_leg.ratings_background = false
	var lr_leg: Dictionary = s_leg.load_dict(legacy_d)
	assert_true(bool(lr_leg.ok), "legacy pre-v2-beasts v3 save loaded cleanly: %s" % str(lr_leg.lines))
	assert_eq(s_leg.player.insect_colonies, [], "legacy v3 player defaults insect_colonies = []")
	var mig_b: Dictionary = s_leg.db.get_record("people", b_ext2)
	assert_true(bool(mig_b.get("active_in_combat", false)), "legacy v3 beast defaults active_in_combat = true")
	assert_eq(int(mig_b.get("injured_seasons", -1)), 0, "legacy v3 beast defaults injured_seasons = 0")
	assert_eq(typeof(mig_b["injured_seasons"]), TYPE_INT, "legacy v3 injured_seasons is TYPE_INT")
	assert_near(float(mig_b.get("tu_vi", -1.0)), 0.0, 1e-6, "legacy v3 beast defaults tu_vi = 0.0")
	assert_false(bool(mig_b.get("injured_this_season", true)), "legacy v3 beast defaults injured_this_season = false")
	assert_false(bool(mig_b.get("hatched_this_season", true)), "legacy v3 beast defaults hatched_this_season = false")
	assert_eq(str(mig_b.get("family_id", "")), "crane_raptor", "legacy v3 beast_tags migrated to canonical tags + inferred family_id")
	assert_eq(Array(mig_b.get("tags", [])), ["crane", "bird"], "legacy beast_tags migrated to tags")
	assert_false(mig_b.has("beast_tags"), "legacy beast_tags cleaned up")

	# Clean up temp SaveStore test directory.
	store.delete("sb007_slot")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(test_dir))

	s.shutdown()
	s2.shutdown()
	s_leg.shutdown()
