extends DaoTestSuite
## Integration tests for M1 Spirit Beasts Story 008 (m1-sb-008):
## AC-1: Complete GameSession companion command facade (11 0-season Actions + 7 1-season Jobs),
##       exact refusal reason codes, Cap #17 1-click radio swap emitting `companion_auto_benched`,
##       `rename_beast` NFC normalization / 24-char trim / whitespace reset / authored refusal,
##       and guards (`event_waiting`, `focus_low`, `succession`, `ended`).
## AC-2: Pure-peek `GameQuery.beasts(session)` & `GameQuery.companion_materials(session, kind, id)`,
##       memoization in `_read_cache`, deep-copy isolation, byte-identical `to_dict()` & `rng.state`,
##       all 7 structured `Breakdown.to_dict()` payloads, `< 50 ms` budget on 4 beasts + 4 colonies,
##       and dead / S11-compacted beast `{dead: true, name, codex_key}` fallback.
## AC-3: Legacy `Advisor` & `StateSnapshot.of(session)` v2 migration with zero `feed_lt_by_realm` /
##       `feed_cost` errors and safe zero defaults on empty rosters.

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
	wg["people"]["world_cultivators"] = cast + 20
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


func _make_session(seed_v: int = 8001) -> GameSession:
	var gd: GameData = _gd_small()
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	s.ratings_background = false
	if _small_world_dump.is_empty():
		var wr := rng(8001)
		var wb := WorldBuilder.new(gd, TestFixtures.tree())
		var wdb: WorldDB = wb.generate(wr, "8001")
		_small_world_dump = wdb.to_dict()
		_small_world_year = wb.current_year
	s.db = WorldDB.from_dict(_small_world_dump, true)
	s.year = _small_world_year
	s.season = 0
	s.seed_value = seed_v
	s.rng.seed = seed_v
	s.playthrough_mode = "continue"
	s.playthrough_id = "pt_sb008_%d" % seed_v
	s.playthrough_status = KarmicRules.STATUS_ACTIVE
	s._wire()
	var first_place: Dictionary = s.db.all("places")[0]
	var p := TestFixtures.character({"moc": 60.0, "hoa": 50.0, "kim": 55.0}, 50, 1, 0)
	p.name = "Hàn Ngự Thú"
	p.is_player = true
	p.birth_mode = "thien_dinh"
	p.thien_phu["than_hon"] = 120
	p.thien_phu["than_thuc"] = 100
	p.location_id = str(first_place.id)
	p.home_id = str(first_place.id)
	p.visited = [str(first_place.id)]
	p.linh_thach = 10000
	p.skills["ngu_thu"] = {"level": 6, "xp": 35.0}
	p.id = s.db.add("people", p.to_dict())
	s.player = p
	s.sync_player()
	s.pending_event = {}
	s.pending_mercy = {}
	s._notices.clear()
	s._bump_state_revision()
	return s


func _add_beast(
	s: GameSession,
	bname: String,
	realm_idx: int,
	stage: int = 0,
	loyalty: int = 85,
	is_natal: bool = false,
	extra: Dictionary = {}
) -> String:
	var elem: String = str(extra.get("element", "kim"))
	var lc := LinhCan.new()
	if s.gd.element_cycle().has(elem):
		lc.elements[elem] = 65.0
	else:
		lc.variants[elem] = 65.0
	var rec := {
		"name": bname,
		"alive": true,
		"is_player": false,
		"is_beast": true,
		"archetype": "yeu_thu",
		"sect_id": "",
		"traits": [],
		"attitude": 0,
		"owner_id": s.player.id,
		"location_id": s.player.location_id,
		"realm_index": realm_idx,
		"stage": stage,
		"level": Ladder.stage_first_level(s.gd, realm_idx, stage),
		"tu_vi": 25.0,
		"loyalty": loyalty,
		"age": 20.0,
		"is_natal": is_natal,
		"bond_years": 9.0 if is_natal else 0.0,
		"injured_seasons": 0,
		"injured_this_season": false,
		"hatched_this_season": false,
		"advance_insight_pp": 0.0,
		"active_in_combat": true,
		"nickname": "",
		"tree_baseline": DaoDoTree.BASELINE,
		"family_id": str(extra.get("family_id", "crane_raptor")),
		"tags": Array(extra.get("tags", ["crane", "bird", "companion"])).duplicate(),
		"combat": {"strikes": elem, "power_share": 0.35},
		"linh_can": lc.to_dict(),
		"root": {"elements": lc.elements.duplicate(), "variants": lc.variants.duplicate()},
		"thien_phu": {"khi_van": 50},
	}
	for k in extra.keys():
		if k != "element":
			rec[k] = extra[k]
	var bid: String = s.db.add("people", rec)
	s.player.beasts.append(bid)
	s.sync_player()
	s._bump_state_revision()
	return bid


func _add_colony(
	s: GameSession,
	cid: String,
	species_id: String,
	tier: int = 0,
	count: int = 120,
	mode: String = "breed",
	deploy_count: int = 100,
	extra: Dictionary = {}
) -> String:
	var col := {
		"id": cid,
		"species_id": species_id,
		"tier": tier,
		"count": count,
		"mode": mode,
		"deploy_count": deploy_count,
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
	s.player.insect_colonies.append(col)
	s.sync_player()
	s._bump_state_revision()
	return cid


func _add_material(s: GameSession, tpl: String, qty: int = 1, extra: Dictionary = {}) -> String:
	var it: Dictionary = s.items.material(tpl, qty)
	it["owner_id"] = s.player.id
	for k in extra.keys():
		it[k] = extra[k]
	return s.db.add("items", it)


func _add_herb(s: GameSession, tpl: String, age_v: float, extra: Dictionary = {}) -> String:
	var it: Dictionary = s.items.herb(tpl, age_v)
	it["owner_id"] = s.player.id
	for k in extra.keys():
		it[k] = extra[k]
	return s.db.add("items", it)


func _event_kinds(res: Dictionary) -> Array:
	return Array(res.get("events", [])).map(func(e): return str((e as Dictionary).get("kind", "")))


static func _snapshot_json(s: GameSession) -> String:
	return JSON.stringify(s.to_dict(), "", false, true)


# --- AC-1: 0-Season Beast Commands, Rename Rules, & Release ---------------------------------

func test_ac1_zero_season_beast_commands_rename_and_release() -> void:
	var s := _make_session(8101)
	var b_gen: String = _add_beast(s, "Thanh Hạc", 1, 1, 80, false)
	var b_auth: String = _add_beast(s, "Hàn Vũ", 1, 1, 90, false, {"is_authored": true, "key": "han_vu"})
	var b_plus1_a: String = _add_beast(s, "Kim Điêu A", 2, 0, 85, true, {"active_in_combat": true})
	var b_plus1_b: String = _add_beast(s, "Kim Điêu B", 2, 0, 85, false, {"active_in_combat": false})

	# 1. toggle_beast_active & set_beast_active alias via run() and direct
	var rev0: int = s.state_revision
	var r_off: Dictionary = s.run(s.toggle_beast_active.bind(b_gen, false))
	assert_true(bool(r_off.ok), "toggle_beast_active false succeeds")
	assert_eq(int(r_off.seasons_spent), 0, "0 seasons spent")
	assert_false(bool(s.db.get_record("people", b_gen).active_in_combat), "benched in WorldDB")
	assert_true(_event_kinds(r_off).has("companion_toggled"), "emits companion_toggled")
	assert_true(s.state_revision > rev0, "state_revision bumped")

	var r_on: Dictionary = s.set_beast_active(b_gen, true)
	assert_true(bool(r_on.ok), "set_beast_active alias succeeds")
	assert_true(bool(s.db.get_record("people", b_gen).active_in_combat), "active restored")

	# 2. Non-Cap17 rule: second active +1 realm beast refused with cross_realm_beast_cap_reached
	var r_cap: Dictionary = s.toggle_beast_active(b_plus1_b, true)
	assert_false(bool(r_cap.ok), "second active +1 beast refused")
	assert_eq(str(r_cap.reason), "cross_realm_beast_cap_reached", "exact cross_realm_beast_cap_reached reason")
	assert_false(bool(s.db.get_record("people", b_plus1_b).active_in_combat), "zero partial mutation")

	# 3. rename_beast: NFC normalization, 24-char trim, whitespace reset, authored refusal
	var nfd_raw: String = "  L\u0061\u0302m H\u0061\u0323c  "
	var r_ren: Dictionary = s.rename_beast(b_gen, nfd_raw)
	assert_true(bool(r_ren.ok), "rename_beast succeeds on non-authored beast")
	assert_eq(str(s.db.get_record("people", b_gen).nickname), "Lâm Hạc", "NFC-normalized and trimmed")
	assert_true(_event_kinds(r_ren).has("beast_renamed"), "emits beast_renamed")

	var long_raw: String = "123456789012345678901234567890"
	var r_trim: Dictionary = s.rename_beast(b_gen, long_raw)
	assert_true(bool(r_trim.ok), "overlong nickname trimmed")
	assert_eq(str(s.db.get_record("people", b_gen).nickname).length(), 24, "trimmed to <= 24 Unicode chars")

	var r_reset: Dictionary = s.rename_beast(b_gen, "   \t  ")
	assert_true(bool(r_reset.ok), "whitespace resets nickname")
	assert_eq(str(s.db.get_record("people", b_gen).nickname), "", "nickname reset to empty string")

	var r_auth: Dictionary = s.rename_beast(b_auth, "Biệt Danh")
	assert_false(bool(r_auth.ok), "authored beast rename refused")
	assert_eq(str(r_auth.reason), "authored_beast", "exact authored_beast reason")
	assert_eq(str(s.db.get_record("people", b_auth).nickname), "", "authored beast unchanged")

	# 4. release_beast: Natal requires confirm_violent=true, non-Natal releases cleanly
	var r_nat_no: Dictionary = s.release_beast(b_plus1_a, false)
	assert_false(bool(r_nat_no.ok), "Natal release refuses confirm_violent=false")
	assert_eq(str(r_nat_no.reason), "confirm_violent_required", "exact confirm_violent_required reason")
	assert_true(s.player.beasts.has(b_plus1_a), "Natal beast still owned")

	var r_nat_yes: Dictionary = s.release_beast(b_plus1_a, true)
	assert_true(bool(r_nat_yes.ok), "Natal release succeeds with confirm_violent=true")
	assert_true(_event_kinds(r_nat_yes).has("beast_released"), "emits beast_released")
	assert_true(_event_kinds(r_nat_yes).has("natal_severed"), "emits natal_severed")
	assert_false(s.player.beasts.has(b_plus1_a), "Natal beast removed from roster")

	var r_rel_gen: Dictionary = s.release_beast(b_gen, false)
	assert_true(bool(r_rel_gen.ok), "non-Natal release succeeds without violent confirm")
	assert_true(_event_kinds(r_rel_gen).has("beast_released"), "emits beast_released")
	assert_false(_event_kinds(r_rel_gen).has("natal_severed"), "non-Natal does not emit natal_severed")
	s.shutdown()


# --- AC-1: 0-Season Colony Commands, Sect Beast Hall, & Cap #17 Radio Swap ------------------

func test_ac1_zero_season_colony_commands_sect_hall_and_cap17_radio_swap() -> void:
	var s := _make_session(8102)
	var c1: String = _add_colony(s, "col_1", "thiet_khai", 1, 150, "breed", 100)
	var c2: String = _add_colony(s, "col_2", "han_tam", 1, 80, "dormant", 0)
	var c3: String = _add_colony(s, "col_3", "xich_diem", 3, 200, "dormant", 0, {"heirloom_locked": true})

	# 1. reorder_colony
	var r_re: Dictionary = s.reorder_colony(c2, -1)
	assert_true(bool(r_re.ok), "reorder_colony succeeds")
	assert_eq(str(s.player.insect_colonies[0].id), c2, "c2 moved to priority #1")
	assert_true(_event_kinds(r_re).has("colony_reordered"), "emits colony_reordered")

	# 2. set_colony_deploy refusals (`colony_dormant`, `heirloom_locked`) & valid update
	var r_dep_dorm: Dictionary = s.set_colony_deploy(c2, 20)
	assert_false(bool(r_dep_dorm.ok), "deploy on dormant colony refused")
	assert_eq(str(r_dep_dorm.reason), "colony_dormant", "exact colony_dormant reason")

	var r_dep_hl: Dictionary = s.set_colony_deploy(c3, 20)
	assert_false(bool(r_dep_hl.ok), "deploy on heirloom_locked colony refused")
	assert_eq(str(r_dep_hl.reason), "heirloom_locked", "exact heirloom_locked reason")

	var r_dep_ok: Dictionary = s.set_colony_deploy(c1, 90)
	assert_true(bool(r_dep_ok.ok), "set_colony_deploy on awake colony succeeds")
	assert_eq(int(s.colonies.find_colony(s.player, c1).deploy_count), 90, "deploy_count updated")
	assert_true(_event_kinds(r_dep_ok).has("colony_deploy_changed"), "emits colony_deploy_changed")

	# 3. set_colony_mode: heirloom_locked, confirm_wake_required, insufficient_stones, wake + prepaid_rehibernate_locked
	var r_wake_hl: Dictionary = s.set_colony_mode(c3, "maintain", true)
	assert_false(bool(r_wake_hl.ok), "waking heirloom_locked colony refused")
	assert_eq(str(r_wake_hl.reason), "heirloom_locked", "exact heirloom_locked reason")

	var r_wake_noconf: Dictionary = s.set_colony_mode(c2, "maintain", false)
	assert_false(bool(r_wake_noconf.ok), "waking without confirm_wake refused")
	assert_eq(str(r_wake_noconf.reason), "confirm_wake_required", "exact confirm_wake_required reason")

	s.player.linh_thach = 0
	var r_wake_poor: Dictionary = s.set_colony_mode(c2, "maintain", true)
	assert_false(bool(r_wake_poor.ok), "waking with 0 LT refused")
	assert_eq(str(r_wake_poor.reason), "insufficient_stones", "exact insufficient_stones reason")

	s.player.linh_thach = 5000
	var r_wake_ok: Dictionary = s.set_colony_mode(c2, "maintain", true)
	assert_true(bool(r_wake_ok.ok), "waking dormant colony succeeds")
	assert_true(int(r_wake_ok.wake_fee_paid) > 0, "wake_fee_paid > 0")
	assert_true(_event_kinds(r_wake_ok).has("colony_mode_changed"), "emits colony_mode_changed")
	assert_true(_event_kinds(r_wake_ok).has("colony_woken"), "emits colony_woken")

	var r_rehib: Dictionary = s.set_colony_mode(c2, "dormant", true)
	assert_false(bool(r_rehib.ok), "re-entering dormant while prepaid_feed_lt > 0 refused")
	assert_eq(str(r_rehib.reason), "prepaid_rehibernate_locked", "exact prepaid_rehibernate_locked reason")

	# 4. set_colony_breed_target, set_colony_stone_substitute, cull_colony, disband_colony
	var r_bt: Dictionary = s.set_colony_breed_target(c1, 300)
	assert_true(bool(r_bt.ok) and int(s.colonies.find_colony(s.player, c1).breed_target) == 300, "breed_target updated")
	assert_true(_event_kinds(r_bt).has("colony_breed_target_changed"), "emits colony_breed_target_changed")

	var r_sub: Dictionary = s.set_colony_stone_substitute(c1, true)
	assert_true(bool(r_sub.ok) and bool(s.colonies.find_colony(s.player, c1).stone_substitute), "stone_substitute enabled")
	assert_true(_event_kinds(r_sub).has("colony_substitute_changed"), "emits colony_substitute_changed")

	var r_cull_bad: Dictionary = s.cull_colony(c1, 0)
	assert_false(bool(r_cull_bad.ok), "cull to 0 refused")
	assert_eq(str(r_cull_bad.reason), "invalid_cull_count", "exact invalid_cull_count reason")
	var r_cull_bad2: Dictionary = s.cull_colony(c1, 150)
	assert_false(bool(r_cull_bad2.ok), "cull to >= count refused")
	assert_eq(str(r_cull_bad2.reason), "invalid_cull_count", "exact invalid_cull_count reason")

	var lt_before_cull: int = s.player.linh_thach
	var r_cull_ok: Dictionary = s.cull_colony(c1, 60)
	assert_true(bool(r_cull_ok.ok), "cull_colony succeeds")
	assert_eq(int(s.colonies.find_colony(s.player, c1).count), 60, "count culled to 60")
	assert_eq(int(s.colonies.find_colony(s.player, c1).deploy_count), 60, "deploy_count clamped to 60")
	assert_eq(s.player.linh_thach, lt_before_cull, "0 LT refund")
	assert_true(_event_kinds(r_cull_ok).has("colony_culled"), "emits colony_culled")

	var r_dis: Dictionary = s.disband_colony(c3)
	assert_true(bool(r_dis.ok), "disband_colony succeeds")
	assert_true(s.colonies.find_colony(s.player, c3).is_empty(), "colony removed")
	assert_true(_event_kinds(r_dis).has("colony_disbanded"), "emits colony_disbanded")

	# 5. Cap #17 1-click radio swap (beast <-> colony) emits companion_auto_benched
	s.player.capabilities.append(17)
	var b_a: String = _add_beast(s, "Hạc A", 1, 0, 85, false, {"active_in_combat": false})
	var b_b: String = _add_beast(s, "Hạc B", 1, 0, 85, false, {"active_in_combat": false})
	# Currently c1 is deployed (60); toggling b_a active must auto-bench c1.
	var r_swap1: Dictionary = s.toggle_beast_active(b_a, true)
	assert_true(bool(r_swap1.ok), "Cap #17 beast activate succeeds")
	assert_true(bool(s.db.get_record("people", b_a).active_in_combat), "b_a active")
	assert_eq(int(s.colonies.find_colony(s.player, c1).deploy_count), 0, "c1 auto-benched to 0")
	assert_true(_event_kinds(r_swap1).has("companion_auto_benched"), "emits companion_auto_benched")

	# Toggling b_b active auto-benches b_a
	var r_swap2: Dictionary = s.toggle_beast_active(b_b, true)
	assert_true(bool(r_swap2.ok), "Cap #17 beast->beast swap succeeds")
	assert_false(bool(s.db.get_record("people", b_a).active_in_combat), "b_a auto-benched")
	assert_true(bool(s.db.get_record("people", b_b).active_in_combat), "b_b active")
	assert_true(_event_kinds(r_swap2).has("companion_auto_benched"), "emits companion_auto_benched")

	# Deploying c1 auto-benches b_b
	var r_swap3: Dictionary = s.set_colony_deploy(c1, 40)
	assert_true(bool(r_swap3.ok), "Cap #17 beast->colony swap succeeds")
	assert_false(bool(s.db.get_record("people", b_b).active_in_combat), "b_b auto-benched")
	assert_eq(int(s.colonies.find_colony(s.player, c1).deploy_count), 40, "c1 deployed")
	assert_true(_event_kinds(r_swap3).has("companion_auto_benched"), "emits companion_auto_benched")

	# 6. buy_sect_starter_companion (0 seasons)
	var active_sect_id: String = ""
	for sec in s.db.all("sects"):
		if str(sec.get("status", "active")) == "active":
			active_sect_id = str(sec.id)
			break
	assert_true(active_sect_id != "", "precondition: active sect exists")
	var sm := SectMembers.new(s.gd, s.db)
	sm.record(active_sect_id, s.player.id)["standing"] = 25.0
	var r_buy: Dictionary = s.buy_sect_starter_companion(active_sect_id, "beast_egg")
	assert_true(bool(r_buy.ok), "buy_sect_starter_companion succeeds: %s" % str(r_buy))
	assert_true(_event_kinds(r_buy).has("sect_starter_companion_bought"), "emits sect_starter_companion_bought")
	assert_false(s.db.get_record("items", str(r_buy.item_id)).is_empty(), "starter egg added to inventory")
	var r_buy_dup: Dictionary = s.buy_sect_starter_companion(active_sect_id, "insect_brood")
	assert_false(bool(r_buy_dup.ok), "second claim at same sect refused")
	assert_eq(str(r_buy_dup.reason), "already_claimed", "exact already_claimed reason")
	s.shutdown()


# --- AC-1: All 7 1-Season Jobs & Refusal Codes ----------------------------------------------

func test_ac1_one_season_companion_jobs_and_refusal_codes() -> void:
	var s := _make_session(8103)
	# 1. hatch_beast: realm_too_high, slots_full, then success
	var egg_hi: Dictionary = s.items.beast_egg("crane_raptor", 4) # realm 2 > player realm 1
	egg_hi["owner_id"] = s.player.id
	var egg_hi_id: String = s.db.add("items", egg_hi)
	var r_hb_hi: Dictionary = s.hatch_beast(egg_hi_id)
	assert_false(bool(r_hb_hi.ok), "higher-realm egg refused")
	assert_eq(str(r_hb_hi.reason), "realm_too_high", "exact realm_too_high reason")
	assert_eq(int(r_hb_hi.seasons_spent), 0, "0 seasons spent")

	var cap_b: int = s.beasts.beast_slots_total(s.player, s.sheet(), s.tree)
	for i in cap_b:
		_add_beast(s, "Full %d" % i, 1, 0, 85, false)
	var egg_ok: Dictionary = s.items.beast_egg("crane_raptor", 1)
	egg_ok["owner_id"] = s.player.id
	var egg_ok_id: String = s.db.add("items", egg_ok)
	var r_hb_full: Dictionary = s.hatch_beast(egg_ok_id)
	assert_false(bool(r_hb_full.ok), "slots_full refuses hatch_beast")
	assert_eq(str(r_hb_full.reason), "slots_full", "exact slots_full reason")

	# Release one beast to free a slot, then hatch_beast succeeds (1 season)
	s.release_beast(str(s.player.beasts[0]), true)
	var s_idx0: int = s.season_index()
	var r_hb_ok: Dictionary = s.hatch_beast(egg_ok_id)
	assert_true(bool(r_hb_ok.ok), "hatch_beast succeeds: %s" % str(r_hb_ok))
	assert_eq(int(r_hb_ok.seasons_spent), 1, "1 season spent")
	assert_eq(s.season_index(), s_idx0 + 1, "clock advanced 1 season")
	assert_true(_event_kinds(r_hb_ok).has("beast_hatched"), "emits beast_hatched")
	assert_true(_event_kinds(r_hb_ok).has("season_passed"), "emits season_passed")

	# 2. hatch_insect: realm_too_high, duplicate_species, slots_full, then success
	var brood_hi: Dictionary = s.items.insect_brood("thiet_khai", 3)
	brood_hi["owner_id"] = s.player.id
	var brood_hi_id: String = s.db.add("items", brood_hi)
	var r_hi_hi: Dictionary = s.hatch_insect(brood_hi_id)
	assert_false(bool(r_hi_hi.ok) and true, "higher-tier brood refused")
	assert_eq(str(r_hi_hi.reason), "realm_too_high", "exact realm_too_high reason")

	var brood_ok1: Dictionary = s.items.insect_brood("thiet_khai", 0)
	brood_ok1["owner_id"] = s.player.id
	var brood_ok1_id: String = s.db.add("items", brood_ok1)
	var r_hi_ok: Dictionary = s.hatch_insect(brood_ok1_id)
	assert_true(bool(r_hi_ok.ok), "hatch_insect succeeds")
	assert_true(_event_kinds(r_hi_ok).has("insect_hatched"), "emits insect_hatched")
	assert_true(_event_kinds(r_hi_ok).has("season_passed"), "emits season_passed")
	var col_id: String = str(r_hi_ok.colony_id)

	var brood_dup: Dictionary = s.items.insect_brood("thiet_khai", 0)
	brood_dup["owner_id"] = s.player.id
	var brood_dup_id: String = s.db.add("items", brood_dup)
	var r_hi_dup: Dictionary = s.hatch_insect(brood_dup_id)
	assert_false(bool(r_hi_dup.ok), "duplicate species refused")
	assert_eq(str(r_hi_dup.reason), "duplicate_species", "exact duplicate_species reason")

	# 3. bind_natal_beast & unbind_natal_beast: loyalty_too_low, natal_slot_occupied, bind + unbind
	var b1: String = str(s.player.beasts[0])
	var b2: String = str(s.player.beasts[1])
	s.db.get_record("people", b1)["loyalty"] = 50
	var r_bind_low: Dictionary = s.bind_natal_beast(b1)
	assert_false(bool(r_bind_low.ok), "bind with loyalty < 70 refused")
	assert_eq(str(r_bind_low.reason), "loyalty_too_low", "exact loyalty_too_low reason")

	s.db.get_record("people", b1)["loyalty"] = 85
	var r_bind_ok: Dictionary = s.bind_natal_beast(b1)
	assert_true(bool(r_bind_ok.ok), "bind_natal_beast succeeds")
	assert_true(_event_kinds(r_bind_ok).has("natal_beast_bound"), "emits natal_beast_bound")

	s.db.get_record("people", b2)["loyalty"] = 85
	var r_bind_occ: Dictionary = s.bind_natal_beast(b2)
	assert_false(bool(r_bind_occ.ok), "second Natal bind refused")
	assert_eq(str(r_bind_occ.reason), "natal_slot_occupied", "exact natal_slot_occupied reason")

	# 4. tend_beast: beast_healthy_and_loyal, insufficient_stones, then heal
	s.db.get_record("people", b1)["injured_seasons"] = 0
	s.db.get_record("people", b1)["loyalty"] = 90
	var r_tend_healthy: Dictionary = s.tend_beast(b1)
	assert_false(bool(r_tend_healthy.ok), "tend on healthy loyal beast refused")
	assert_eq(str(r_tend_healthy.reason), "beast_healthy_and_loyal", "exact beast_healthy_and_loyal reason")

	s.db.get_record("people", b1)["injured_seasons"] = 2
	s.player.linh_thach = 0
	var r_tend_poor: Dictionary = s.tend_beast(b1)
	assert_false(bool(r_tend_poor.ok), "tend with 0 LT refused")
	assert_eq(str(r_tend_poor.reason), "insufficient_stones", "exact insufficient_stones reason")

	s.player.linh_thach = 5000
	var r_tend_ok: Dictionary = s.tend_beast(b1)
	assert_true(bool(r_tend_ok.ok), "tend_beast succeeds")
	assert_eq(int(s.db.get_record("people", b1).injured_seasons), 0, "injury healed")
	assert_true(_event_kinds(r_tend_ok).has("beast_tended"), "emits beast_tended")

	# 5. advance_beast: beast_injured, cross_realm_beast_cap_reached, then success
	var rec_b1: Dictionary = s.db.get_record("people", b1)
	rec_b1["realm_index"] = 1
	rec_b1["stage"] = 3
	rec_b1["injured_seasons"] = 2
	var cat_id: String = _add_material(s, "yeu_dan_kim", 2) # beast catalyst, rarity 3
	var mat_id: String = _add_material(s, "han_thiet", 5)   # kim material, rarity 3
	var r_adv_inj: Dictionary = s.advance_beast(b1, [{"id": cat_id, "qty": 1}, {"id": mat_id, "qty": 2}], {"roll_override": 0.01})
	assert_false(bool(r_adv_inj.ok), "advance_beast on injured beast refused")
	assert_eq(str(r_adv_inj.reason), "beast_injured", "exact beast_injured reason")

	rec_b1["injured_seasons"] = 0
	s.db.get_record("people", b2)["realm_index"] = 2 # existing +1 realm beast blocks elevating another to +1
	var r_adv_cap: Dictionary = s.advance_beast(b1, [{"id": cat_id, "qty": 1}, {"id": mat_id, "qty": 2}], {"roll_override": 0.01})
	assert_false(bool(r_adv_cap.ok), "advance_beast blocked by existing +1 beast")
	assert_eq(str(r_adv_cap.reason), "cross_realm_beast_cap_reached", "exact cross_realm_beast_cap_reached reason")

	s.db.get_record("people", b2)["realm_index"] = 1
	var r_adv_ok: Dictionary = s.advance_beast(b1, [{"id": cat_id, "qty": 1}, {"id": mat_id, "qty": 4}], {"roll_override": 0.01})
	assert_true(bool(r_adv_ok.ok) and bool(r_adv_ok.success), "advance_beast succeeds: %s" % str(r_adv_ok))
	assert_eq(int(s.db.get_record("people", b1).realm_index), 2, "beast advanced to realm 2")
	assert_true(_event_kinds(r_adv_ok).has("beast_advanced"), "emits beast_advanced")

	# 6. unbind_natal_beast succeeds
	var r_unbind: Dictionary = s.unbind_natal_beast(b1)
	assert_true(bool(r_unbind.ok), "unbind_natal_beast succeeds")
	assert_false(bool(s.db.get_record("people", b1).is_natal), "is_natal cleared")
	assert_true(_event_kinds(r_unbind).has("natal_beast_unbound"), "emits natal_beast_unbound")

	# 7. evolve_swarm: colony_dormant refusal, then deterministic success + sovereign_awakened
	var col_rec: Dictionary = s.colonies.find_colony(s.player, col_id)
	col_rec["count"] = 150
	col_rec["tier"] = 0
	col_rec["mode"] = "dormant"
	var evo_mat: String = _add_material(s, "huyen_thiet", 10)
	var r_evo_dorm: Dictionary = s.evolve_swarm(col_id, [{"id": evo_mat, "qty": 5}], {"roll_override": 0.01})
	assert_false(bool(r_evo_dorm.ok), "evolve_swarm on dormant colony refused")
	assert_eq(str(r_evo_dorm.reason), "colony_dormant", "exact colony_dormant reason")

	col_rec["mode"] = "maintain"
	var r_evo_ok: Dictionary = s.evolve_swarm(col_id, [{"id": evo_mat, "qty": 5}], {"roll_override": 0.01, "sovereign_roll_override": 0.001})
	assert_true(bool(r_evo_ok.ok) and bool(r_evo_ok.success), "evolve_swarm succeeds: %s" % str(r_evo_ok))
	assert_true(bool(r_evo_ok.sovereign_awakened), "sovereign awakened on low roll")
	assert_true(_event_kinds(r_evo_ok).has("swarm_evolved"), "emits swarm_evolved")
	assert_true(_event_kinds(r_evo_ok).has("sovereign_awakened"), "emits sovereign_awakened")
	s.shutdown()


# --- AC-1 Edge Cases: event_waiting, focus_low, succession, ended ---------------------------

func test_ac1_guards_event_waiting_focus_low_succession_and_ended() -> void:
	var s := _make_session(8104)
	var bid: String = _add_beast(s, "Gác Hạc", 1, 3, 60, false, {"injured_seasons": 2})
	var cid: String = _add_colony(s, "col_g", "thiet_khai", 0, 120, "breed", 80)

	# 1. Blocking event refuses ALL 0-season and 1-season commands with event_waiting & zero mutation
	s.pending_event = {"title": "Chặn", "choices": []}
	var before_ev: String = _snapshot_json(s)
	for res in [
		s.toggle_beast_active(bid, false),
		s.rename_beast(bid, "Mới"),
		s.release_beast(bid, true),
		s.set_colony_mode(cid, "maintain", true),
		s.reorder_colony(cid, 1),
		s.set_colony_deploy(cid, 10),
		s.set_colony_breed_target(cid, 200),
		s.set_colony_stone_substitute(cid, true),
		s.cull_colony(cid, 50),
		s.disband_colony(cid),
		s.tend_beast(bid),
		s.bind_natal_beast(bid),
		s.advance_beast(bid, []),
		s.evolve_swarm(cid, []),
	]:
		assert_false(bool(res.ok), "event_waiting blocks companion command")
		assert_eq(str(res.reason), "event_waiting", "exact event_waiting reason")
	assert_eq(_snapshot_json(s), before_ev, "zero partial mutation while event_waiting")
	s.pending_event = {}

	# 2. focus_yield_share == 0.25 (< 0.50) refuses all 1-season jobs with focus_low (0 seasons), allows 0-season actions
	s.season_time_used = 0.75
	assert_near(InteractionRules.focus_yield_share(s.season_time_used), 0.25, 1e-6, "precondition: focus_yield_share == 0.25")
	var before_foc: String = _snapshot_json(s)
	for res in [
		s.hatch_beast("missing_egg"),
		s.hatch_insect("missing_brood"),
		s.advance_beast(bid, []),
		s.bind_natal_beast(bid),
		s.unbind_natal_beast(bid),
		s.tend_beast(bid),
		s.evolve_swarm(cid, []),
	]:
		assert_false(bool(res.ok), "focus_low blocks 1-season companion job")
		assert_eq(str(res.reason), "focus_low", "exact focus_low reason")
		assert_eq(int(res.seasons_spent), 0, "0 seasons spent on focus_low refusal")
	assert_eq(_snapshot_json(s), before_foc, "zero partial mutation on focus_low")
	# 0-season action still permitted at low focus
	var r_zero_ok: Dictionary = s.set_colony_breed_target(cid, 250)
	assert_true(bool(r_zero_ok.ok), "0-season action still allowed at focus 0.25")
	s.season_time_used = 0.0

	# 3. Continue-mode "succession" refuses all mutating companion commands with life_ended
	s.playthrough_status = KarmicRules.STATUS_SUCCESSION
	var before_succ: String = _snapshot_json(s)
	for res in [
		s.toggle_beast_active(bid, false),
		s.rename_beast(bid, "Nope"),
		s.set_colony_deploy(cid, 10),
		s.cull_colony(cid, 50),
		s.tend_beast(bid),
		s.disband_colony(cid),
	]:
		assert_false(bool(res.ok), "succession status blocks companion commands")
		assert_eq(str(res.reason), "life_ended", "exact life_ended reason during succession")
	assert_eq(_snapshot_json(s), before_succ, "zero mutation during succession")

	# 4. "ended" life refuses all mutating companion commands with life_ended
	s.playthrough_status = KarmicRules.STATUS_ENDED
	s.life_over = true
	var before_end: String = _snapshot_json(s)
	for res in [
		s.toggle_beast_active(bid, false),
		s.set_colony_mode(cid, "dormant", true),
		s.tend_beast(bid),
	]:
		assert_false(bool(res.ok), "ended life blocks companion commands")
		assert_eq(str(res.reason), "life_ended", "exact life_ended reason during ended life")
	assert_eq(_snapshot_json(s), before_end, "zero mutation during ended life")
	s.shutdown()


# --- AC-2: GameQuery.beasts() Purity, Isolation, 7 Breakdowns, & < 50 ms Budget -------------

func test_ac2_game_query_beasts_purity_isolation_7_breakdowns_and_perf_budget() -> void:
	var s := _make_session(8201)
	# Set up fading beast_pen at home
	var home_p: Dictionary = s.db.get_record("places", s.player.home_id)
	if not home_p.has("qi") or not (home_p.qi is Dictionary):
		home_p["qi"] = {}
	var qi: Dictionary = home_p.qi
	if not qi.has("residences"):
		qi["residences"] = {}
	qi["residences"][s.player.id] = {"grade": 2, "order": [BeastKeeper.PEN_KEY], "dormant": []}
	if not qi.has("layer1"):
		qi["layer1"] = {}
	qi["layer1"][s.player.id] = {BeastKeeper.PEN_WORK_ID: {"level": 2, "unpaid": 1, "left": false}}

	# 4 Spirit Beasts (Natal + Mount + Fallback Mount + Injured)
	var b1: String = _add_beast(s, "Thiên Hạc", 2, 2, 92, true, {
		"family_id": "crane_raptor",
		"tags": ["crane", "bird", "mount", "companion"],
		"element": "kim",
		"age": 600.0, # near 650 lifespan -> lifespan_warn
	})
	var _b2: String = _add_beast(s, "Linh Mã", 1, 1, 80, false, {
		"family_id": "spirit_steed",
		"tags": ["horse", "mount", "companion"],
		"element": "phong",
	})
	var _b3: String = _add_beast(s, "Thương Lang", 1, 3, 75, false, {
		"family_id": "wolf_hound",
		"tags": ["wolf", "companion"],
		"element": "kim",
		"injured_seasons": 2,
		"injured_this_season": true,
	})
	var _b4: String = _add_beast(s, "Ấu Điểu", 0, 0, 85, false, {
		"family_id": "spirit_bird",
		"tags": ["bird", "companion"],
		"element": "moc",
		"hatched_this_season": true,
	})

	# 4 Spirit Insect Colonies: overloaded deploy + secondary zeroed_stump + heirloom_locked (tier 3 > realm 1 + 1) + rare-herb skip
	s.player.skills["ngu_thu"] = {"level": 3, "xp": 10.0}
	s.sync_player()
	var b_swarm: int = s.colonies.swarm_budget(s.player, s.sheet())
	# Tier 1 unit_load = 0.5 (with Pack Resonance on c1 = 0.45): pick c1 deploy so ~4 load remains (< 12*0.5=6 for c2)
	var c1_dep: int = maxi(20, int(floor(float(maxi(10, b_swarm - 4)) / 0.45)))
	var c1: String = _add_colony(s, "col_ov1", "thiet_khai", 1, c1_dep + 50, "breed", c1_dep) # primary fills ~B_swarm - 4
	var c2: String = _add_colony(s, "col_ov2", "han_tam", 1, 100, "breed", 40)               # secondary trimmed < 12 -> zeroed_stump
	var c3: String = _add_colony(s, "col_ov3", "xich_diem", 1, 80, "maintain", 50)           # tertiary trimmed to 0
	var c4: String = _add_colony(s, "col_hl", "u_anh", 3, 200, "dormant", 0, {"heirloom_locked": true})

	# Add a very aged thuy herb (thanh_tam_lien) that triggers han_tam's rare/aged auto-feed skip guard
	_add_herb(s, "thanh_tam_lien", 500.0)
	s._bump_state_revision()

	var before_json: String = _snapshot_json(s)
	var before_rng_state: int = s.rng.state

	# Measure cold-cache latency (< 50 ms budget on 4 beasts + 4 colonies)
	var t0: int = Time.get_ticks_usec()
	var view: Dictionary = GameQuery.beasts(s)
	var elapsed_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	print("m1-sb-008 perf: GameQuery.beasts(4 beasts + 4 colonies, cold) = %.3f ms" % elapsed_ms)
	assert_true(elapsed_ms < 50.0, "GameQuery.beasts completes in < 50 ms (got %.3f ms)" % elapsed_ms)

	# Purity: session.to_dict() and rng.state byte-identical
	assert_eq(_snapshot_json(s), before_json, "GameQuery.beasts left session.to_dict() byte-identical")
	assert_eq(s.rng.state, before_rng_state, "GameQuery.beasts left rng.state unchanged")
	assert_true(s._read_cache.has("beasts"), "memoized in session._read_cache")

	# Verify core snapshot sections
	assert_eq(Array(view.beasts).size(), 4, "4 beasts returned")
	assert_eq(Array(view.colonies).size(), 4, "4 colonies returned in priority order")
	assert_eq(str(view.pen.state), "fading", "pen fading state detected")
	assert_eq(str(view.mount.active_name), "Thiên Hạc", "active mount is realm 2 crane")
	assert_eq(int(view.mount.bonus_pct), 35, "active mount bonus +35%")
	assert_eq(str(view.mount.fallback_name), "Linh Mã", "fallback mount is realm 1 steed")
	assert_eq(int(view.mount.fallback_pct), 25, "fallback mount bonus +25%")
	assert_true(bool(view.swarm_budget.overloaded), "overloaded detected")
	assert_false(Array(view.swarm_budget.trims).is_empty(), "overload trims populated")
	var saw_zeroed_stump: bool = false
	for tr in Array(view.swarm_budget.trims):
		if bool((tr as Dictionary).get("zeroed_stump", false)):
			saw_zeroed_stump = true
	assert_true(saw_zeroed_stump, "secondary sub-N_deploy_min colony reported with zeroed_stump=true")

	# Verify Heirloom Dormant required realm == tier - 1 (tier 3 -> realm 2) & rare/aged skip count
	var col_hl_view: Dictionary = view.colonies[3]
	assert_true(bool(col_hl_view.heirloom_locked), "col_hl is heirloom_locked")
	assert_eq(int(col_hl_view.heirloom_req_realm), 2, "Heirloom Dormant required realm is tier - 1 == 2")
	assert_eq(str(col_hl_view.heirloom_req_realm_name), str(s.gd.realm(2).name), "Heirloom required realm name matches gd.realm(2)")
	var col_ht_view: Dictionary = view.colonies[1]
	assert_true(int(col_ht_view.rare_aged_skipped_count) >= 1, "han_tam reports rare_aged_skipped_count >= 1")

	# Verify Step 13b payment order: Natal beast first
	assert_eq(str(view.payment_order[0].id), b1, "Step 13b payment order puts Natal beast first")

	# Verify ALL 7 mandatory structured Breakdown.to_dict() payloads have non-empty `steps`
	var bds: Dictionary = view.breakdowns
	for bk_key in ["capacity", "colony_capacity", "swarm_budget", "f2_odds", "combat", "feed", "vitality", "mount"]:
		assert_true(bds.has(bk_key), "breakdowns has %s" % bk_key)
		var bd: Dictionary = bds[bk_key]
		assert_true(bd.has("label") and bd.has("total") and bd.has("steps"), "%s has Breakdown.to_dict schema" % bk_key)
		assert_false(Array(bd.steps).is_empty(), "%s steps non-empty" % bk_key)
	assert_eq(str(bds.vitality.label), "Companion Vitality / Endurance", "vitality Breakdown uses exact UX label")

	# Verify deep-copy isolation: aggressively mutate returned dict, re-query from cache, confirm untouched
	view["capacity"]["beast_used"] = 999
	view["beasts"][0]["name"] = "CORRUPTED"
	view["colonies"][0]["count"] = 999999
	view["breakdowns"]["capacity"]["steps"].clear()
	var view2: Dictionary = GameQuery.beasts(s)
	assert_eq(int(view2.capacity.beast_used), 4, "cache isolated from top-level dict mutation")
	assert_eq(str(view2.beasts[0].name), "Thiên Hạc", "cache isolated from beast dict mutation")
	assert_eq(int(view2.colonies[0].count), c1_dep + 50, "cache isolated from colony dict mutation")
	assert_false(Array(view2.breakdowns.capacity.steps).is_empty(), "cache isolated from Breakdown steps mutation")
	assert_eq(_snapshot_json(s), before_json, "mutating returned view never touched WorldDB")

	# Keep c1/c2/c3 referenced cleanly
	assert_eq(str(view2.colonies[0].id), c1)
	assert_eq(str(view2.colonies[1].id), c2)
	assert_eq(str(view2.colonies[2].id), c3)
	assert_eq(str(view2.colonies[3].id), c4)
	s.shutdown()


# --- AC-2: GameQuery.companion_materials() & Dead/S11-Compacted Beast Fallback --------------

func test_ac2_companion_materials_and_dead_compacted_beast_fallback() -> void:
	var s := _make_session(8202)
	var bid: String = _add_beast(s, "Kim Ưng", 1, 3, 90, true, {"element": "kim", "family_id": "crane_raptor"})
	var cid: String = _add_colony(s, "col_mat", "han_tam", 0, 150, "breed", 80)

	# Build mixed eligible & ineligible inventory items
	var id_cat: String = _add_material(s, "yeu_dan_kim", 2)                        # beast catalyst, rarity 3
	var id_mat_ok: String = _add_material(s, "han_thiet", 3)                       # kim, rarity 3
	var id_forbid: String = _add_material(s, "linh_thach_khoang", 2)               # forbidden_material
	var id_bound: String = _add_material(s, "han_thiet", 1, {"bound": true})       # bound_item
	var id_resv: String = _add_material(s, "han_thiet", 1, {"reserved": true})     # reserved_item
	var id_low: String = _add_material(s, "tinh_thiet", 2)                         # rarity 1 -> low_rarity for target_r=2 (min_rarity=3)
	var id_herb_ok: String = _add_herb(s, "thanh_tam_lien", 200.0)                 # aged thuy herb -> eligible for han_tam, exact herb_credit < held_value
	var id_herb_planted: String = _add_herb(s, "thanh_tam_lien", 50.0, {"plot": 0}) # planted_herb
	var bt_herbs: Array = Market.breakthrough_main_herbs(s.gd)
	var id_herb_bt: String = _add_herb(s, str(bt_herbs[0]), 200.0) if not bt_herbs.is_empty() else ""

	var before_json: String = _snapshot_json(s)
	var before_rng: int = s.rng.state

	var mb: Dictionary = GameQuery.companion_materials(s, "beast", bid)
	var mc: Dictionary = GameQuery.companion_materials(s, "colony", cid)

	assert_eq(_snapshot_json(s), before_json, "companion_materials leaves session.to_dict() byte-identical")
	assert_eq(s.rng.state, before_rng, "companion_materials leaves rng.state unchanged")

	# Verify beast material pool
	assert_true(bool(mb.ok), "beast material query ok")
	assert_true(bool(mb.needs_beast_catalyst), "beast advancement requires catalyst")
	assert_eq(int(mb.min_rarity), 3, "CF target min_rarity == 3")
	assert_false(Array(mb.odds_breakdown.steps).is_empty(), "beast odds_breakdown has structured steps")
	var by_id_b: Dictionary = {}
	for it in Array(mb.items):
		by_id_b[str(it.id)] = it
	assert_true(bool(by_id_b[id_cat].eligible) and bool(by_id_b[id_cat].is_beast_catalyst), "catalyst eligible")
	assert_true(bool(by_id_b[id_mat_ok].eligible), "matching kim material eligible")
	assert_eq(str(by_id_b[id_forbid].ineligible_reason), "forbidden_material", "linh_thach_khoang rejected")
	assert_eq(str(by_id_b[id_bound].ineligible_reason), "bound_item", "bound item rejected")
	assert_eq(str(by_id_b[id_resv].ineligible_reason), "reserved_item", "reserved item rejected")
	assert_eq(str(by_id_b[id_low].ineligible_reason), "low_rarity", "low rarity rejected")
	assert_eq(str(by_id_b[id_herb_planted].ineligible_reason), "planted_herb", "planted herb rejected")
	if id_herb_bt != "":
		assert_eq(str(by_id_b[id_herb_bt].ineligible_reason), "breakthrough_herb", "breakthrough main herb rejected")

	# Verify colony material pool: exact herb_credit, 0.20x / 0.60x preview counts, p_sovereign
	assert_true(bool(mc.ok), "colony material query ok")
	assert_false(bool(mc.needs_beast_catalyst), "colony evolution needs no beast catalyst")
	assert_eq(int(mc.preview_success_count), 30, "150 * 0.20 == 30 success survivors")
	assert_eq(int(mc.preview_fail_count), 90, "150 * 0.60 == 90 failure survivors")
	assert_false(bool(mc.already_sovereign), "not yet sovereign")
	assert_true(float(mc.p_sovereign) > 0.0, "p_sovereign > 0")
	assert_false(Array(mc.odds_breakdown.steps).is_empty(), "colony odds_breakdown has structured steps")

	var by_id_c: Dictionary = {}
	for it in Array(mc.items):
		by_id_c[str(it.id)] = it
	var expected_credit: int = BeastKeeper.herb_credit(s.gd, s.db.get_record("items", id_herb_ok))
	assert_eq(int(by_id_c[id_herb_ok].credit_value), expected_credit, "exact herb_credit formula applied")
	assert_eq(int(by_id_c[id_herb_ok].herb_credit), expected_credit, "herb_credit field matches")
	assert_true(int(by_id_c[id_herb_ok].credit_value) < int(by_id_c[id_herb_ok].held_value), "aged herb credit capped below held_value")

	# Deep-copy isolation on companion_materials
	mc["items"][0]["credit_value"] = -999
	var mc2: Dictionary = GameQuery.companion_materials(s, "colony", cid)
	assert_true(int(mc2.items[0].credit_value) > 0, "companion_materials cache isolated from caller mutation")

	# Dead beast still in WorldDB AND completely S11-compacted/missing beast ID fallback
	var dead_bid: String = _add_beast(s, "Cổ Hạc Đã Khuất", 1, 2, 80, false, {"family_id": "crane_raptor"})
	s.beasts.on_beast_death(s.player, s.sheet(), dead_bid, "old_age")
	var v_dead: Dictionary = GameQuery.beasts(s, dead_bid)
	assert_true(bool(v_dead.get("dead", false)), "dead beast subject flagged dead=true")
	assert_eq(str(v_dead.get("name", "")), "Cổ Hạc Đã Khuất", "dead beast name preserved")
	assert_eq(str(v_dead.get("codex_key", "")), "family:crane_raptor", "dead beast codex_key resolved")

	# Hard-delete record to simulate S11 compaction after retain_full_years = 10
	s.db.remove("people", dead_bid)
	var v_compacted: Dictionary = GameQuery.beasts(s, dead_bid)
	assert_true(bool(v_compacted.get("dead", false)), "S11-compacted beast ID returns dead=true cleanly")
	assert_eq(str(v_compacted.get("name", "")), dead_bid, "S11-compacted beast has non-empty fallback name")
	assert_true(v_compacted.has("codex_key"), "S11-compacted beast has codex_key key without null dereference")
	var subj_comp: Dictionary = GameQuery.beast_subject(s, "p_compacted_missing_999")
	assert_true(bool(subj_comp.get("dead", false)), "beast_subject returns dead=true for unknown compacted id")
	assert_eq(str(subj_comp.get("name", "")), "p_compacted_missing_999", "safe fallback name")
	s.shutdown()


# --- AC-3: Legacy Advisor & StateSnapshot v2 Migration --------------------------------------

func test_ac3_advisor_and_state_snapshot_v2_migration_and_empty_rosters() -> void:
	var s := _make_session(8301)
	# Verify creatures_linh_thu v2 has no legacy v1 feed_lt_by_realm
	assert_eq(int(s.gd.file("creatures_linh_thu").get("schema_version", 0)), 2, "creatures_linh_thu is schema_version 2")
	assert_false(s.gd.file("creatures_linh_thu").has("feed_lt_by_realm"), "no legacy v1 feed_lt_by_realm key")

	# 1. Empty beast & colony rosters -> safe zero defaults, zero errors, byte-identical state
	var empty_before: String = _snapshot_json(s)
	var empty_rng: int = s.rng.state
	var up_empty: Dictionary = Advisor.companion_seasonal_upkeep(s)
	assert_eq(int(up_empty.total_feed_lt), 0, "empty roster upkeep == 0")
	assert_eq(int(up_empty.beast_feed_lt), 0, "empty beast upkeep == 0")
	assert_eq(int(up_empty.colony_feed_lt), 0, "empty colony upkeep == 0")
	var goals_empty: Array = Advisor.goals(s)
	assert_true(goals_empty is Array, "Advisor.goals runs cleanly on empty companion roster")
	var snap_empty: Dictionary = StateSnapshot.of(s)
	assert_false(bool(snap_empty.look_only), "active session not look_only")
	assert_eq(int(snap_empty.beast_count), 0, "empty snapshot beast_count == 0")
	assert_eq(int(snap_empty.colony_count), 0, "empty snapshot colony_count == 0")
	assert_eq(int(snap_empty.companion_feed_lt), 0, "empty snapshot feed == 0")
	assert_false(bool(snap_empty.companion_overloaded), "empty snapshot not overloaded")
	assert_false(bool(snap_empty.companion_injured), "empty snapshot not injured")
	assert_false(bool(snap_empty.companion_unfed), "empty snapshot not unfed")
	assert_eq(_snapshot_json(s), empty_before, "empty Advisor & StateSnapshot.of left state byte-identical")
	assert_eq(s.rng.state, empty_rng, "empty Advisor & StateSnapshot.of left rng unchanged")

	# 2. Populated v2 beasts + colonies -> exact v2 seasonal upkeep, low-loyalty warning, guard flags
	var bid: String = _add_beast(s, "Huyền Quy", 1, 1, 25, true, {"injured_seasons": 2})
	var b_swarm_v2: int = s.colonies.swarm_budget(s.player, s.sheet())
	var ov_count: int = maxi(200, b_swarm_v2 * 3)
	var cid: String = _add_colony(s, "col_v2", "thiet_khai", 1, ov_count, "maintain", ov_count)
	s.player.linh_thach = 1 # short of seasonal bill -> unfed risk
	s.season_time_used = 0.75
	s.pending_event = {"title": "Chờ", "choices": []}
	s.sync_player()

	var pop_before: String = _snapshot_json(s)
	var pop_rng: int = s.rng.state
	var expected_b_feed: int = s.beasts.beast_feed_season(s.player, s.db.get_record("people", bid))
	var expected_c_feed: int = s.colonies.maintain_feed(s.player, s.colonies.find_colony(s.player, cid))
	var up_pop: Dictionary = Advisor.companion_seasonal_upkeep(s)
	assert_eq(int(up_pop.beast_feed_lt), expected_b_feed, "v2 beast seasonal feed matches BeastKeeper")
	assert_eq(int(up_pop.colony_feed_lt), expected_c_feed, "v2 colony seasonal feed matches InsectColonyKeeper")
	assert_eq(int(up_pop.total_feed_lt), expected_b_feed + expected_c_feed, "v2 total seasonal feed exact")

	var goals_pop: Array = Advisor.goals(s)
	var has_beast_goal: bool = false
	var has_col_goal: bool = false
	for g in goals_pop:
		if str(g.id) == "beast_" + bid:
			has_beast_goal = true
			assert_true(str(g.text).contains("%d LT a season" % expected_b_feed), "beast warning uses v2 seasonal bill: %s" % g.text)
		elif str(g.id) == "colony_" + cid:
			has_col_goal = true
	assert_true(has_beast_goal, "Advisor emits low-loyalty v2 beast goal")
	assert_true(has_col_goal, "Advisor emits unpaid-risk v2 colony goal")

	var snap_pop: Dictionary = StateSnapshot.of(s)
	assert_true(bool(snap_pop.look_only), "pending_event sets look_only=true")
	assert_near(float(snap_pop.focus_yield_share), 0.25, 1e-6, "focus_yield_share == 0.25")
	assert_eq(str(snap_pop.playthrough_status), KarmicRules.STATUS_ACTIVE, "playthrough_status active")
	assert_false(bool(snap_pop.life_over), "life_over false")
	assert_eq(int(snap_pop.beast_count), 1, "beast_count == 1")
	assert_eq(int(snap_pop.colony_count), 1, "colony_count == 1")
	assert_eq(int(snap_pop.companion_feed_lt), expected_b_feed + expected_c_feed, "snapshot seasonal feed exact")
	assert_true(bool(snap_pop.companion_overloaded), "snapshot detects overload")
	assert_true(bool(snap_pop.companion_injured), "snapshot detects injured beast")
	assert_true(bool(snap_pop.companion_unfed), "snapshot detects unfed risk")
	assert_eq(_snapshot_json(s), pop_before, "populated Advisor & StateSnapshot.of left state byte-identical")
	assert_eq(s.rng.state, pop_rng, "populated Advisor & StateSnapshot.of left rng unchanged")
	s.shutdown()
