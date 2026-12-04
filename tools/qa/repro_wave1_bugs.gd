extends SceneTree
## Standalone Wave 1 bug reproduction and verification probes.
## Usage:
##   C:/Godot/Godot_v4.7.1-stable_win64_console.exe --headless --path . -s res://tools/qa/repro_wave1_bugs.gd

const _MarketPavilion := preload("res://src/gameplay/economy/market_pavilion.gd")
const _MarketAuctions := preload("res://src/gameplay/economy/market_auctions.gd")
const _MarketBarter := preload("res://src/gameplay/economy/market_barter.gd")

var gd: GameData
var tree: DaoDoTree
var _results: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _record(probe_id: String, reproduced: bool, detail: String) -> void:
	var tag: String = "REPRODUCED" if reproduced else "NOT_REPRODUCED"
	_results.append({"id": probe_id, "status": tag, "detail": detail})
	print("[%s] %s | %s" % [tag, probe_id, detail])


func _load_gd() -> void:
	gd = GameData.load_from("res://assets/data")
	gd.freeze()
	tree = DaoDoTree.load_map(gd)


func _make_minimal_db(seed_str: String = "101") -> WorldDB:
	var db := WorldDB.new()
	db.add("regions", {"id": "reg_0", "name": "Test Region", "places": ["pl_0", "pl_1"], "holder": "sec_0"})
	db.add("places", {
		"id": "pl_0", "name": "Town A", "type": "town", "kind": "town", "region_id": "reg_0",
		"density": 1.0, "market": true, "sect_id": "", "holder": "", "qi": {"land_density": 1.0},
	})
	db.add("places", {
		"id": "pl_1", "name": "Sect Peak", "type": "sect", "kind": "peak", "region_id": "reg_0",
		"density": 2.0, "market": true, "sect_id": "sec_0", "holder": "sec_0", "qi": {"land_density": 2.0},
	})
	db.add("sects", {
		"id": "sec_0", "name": "Test Sect", "kind": "great", "alignment": "chinh",
		"hq_place_id": "pl_1", "region_id": "reg_0", "leader_id": "", "members": [],
		"status": "active", "treasury": 5000.0, "levels": {}, "attitude": {}, "grudge": {}, "relation": {}, "truce": {}, "wars": [],
	})
	db.add("world", {"id": "w_meta", "builder": "continent", "seed": seed_str, "year": 1, "season": 0})
	return db


func _make_char(pid: String = "p_test", realm: int = 0) -> Character:
	var c := Character.new()
	c.id = pid
	c.name = "Tester"
	c.realm_index = realm
	c.stage = 0
	c.level = 1
	c.location_id = "pl_0"
	c.home_id = "pl_0"
	c.linh_can = LinhCan.self_made(gd, {"kim": 60})
	return c


func _cleanup_dir(user_dir: String) -> void:
	var abs_dir: String = ProjectSettings.globalize_path(user_dir)
	if DirAccess.dir_exists_absolute(abs_dir):
		for f in DirAccess.get_files_at(abs_dir):
			DirAccess.remove_absolute(abs_dir.path_join(f))
		DirAccess.remove_absolute(abs_dir)


func _run() -> void:
	_load_gd()
	print("=== WAVE 1 BUG REPRODUCTION PROBES ===")

	_probe_01_savestore_delete_non_ascii()
	_probe_02_llm_parse_url_ipv6()
	_probe_03_cultivation_top_realm_guard()
	_probe_04_effect_compiler_not_art_id()
	_probe_05_prep_choices_compiler()
	_probe_06_daoway_prep_catalog_fallback()
	_probe_07_fighter_compiler_typical_talisman_drop()
	_probe_08_fighter_compiler_swap_track_c_drop()
	_probe_09_fighter_compiler_second_tech_empty_main()
	_probe_10_tribulation_prep_pill_and_feeds()
	_probe_11_build_file_compiler_no_ward_and_empty_slots()
	_probe_12_pawn_vs_pawned_mismatch()
	_probe_13_inheritance_player_heir_leak()
	_probe_14_continue_heirloom_named_id()
	_probe_15_quest_knockout_mark_dead()
	_probe_16_sect_war_losses_cleanup()
	_probe_17_barter_double_slot_alloc()
	_probe_18_trade_curio_omits_guards()
	_probe_19_game_query_person_verbs_desync()
	_probe_20_character_natal_attuned_roundtrip()
	_probe_21_material_bag_edge_cases()
	_probe_22a_people_soa_direct_mutation()
	_probe_22b_people_soa_clan_family()
	_probe_22c_people_soa_desert_non_soa()

	var n_repro: int = 0
	var n_not: int = 0
	for r in _results:
		if r.status == "REPRODUCED":
			n_repro += 1
		else:
			n_not += 1
	print("=== SUMMARY: total=%d reproduced=%d not_reproduced=%d ===" % [_results.size(), n_repro, n_not])
	quit(0)


func _probe_01_savestore_delete_non_ascii() -> void:
	var dir_path := "user://repro_savestore_tmp"
	_cleanup_dir(dir_path)
	var store := SaveStore.new(dir_path)
	var w_err: int = store.write("修仙", {"ok": 1})
	var r_val: Variant = store.read("修仙")
	var d_err: int = store.delete("修仙")
	var still_there: Variant = store.read("修仙")
	var norm: String = SaveStore.normalize_slot("修仙")
	_cleanup_dir(dir_path)
	var ok_repro: bool = (w_err == OK and r_val is Dictionary and d_err == ERR_INVALID_PARAMETER and still_there != null)
	_record("PROBE_01_SAVESTORE_DELETE_NON_ASCII", ok_repro,
		"norm='%s' write=%d read_ok=%s delete=%d (ERR_INVALID_PARAMETER=%d) still_present=%s" % [
			norm, w_err, str(r_val is Dictionary), d_err, ERR_INVALID_PARAMETER, str(still_there != null)
		])


func _probe_02_llm_parse_url_ipv6() -> void:
	var u1: Dictionary = LlmClient.parse_url("http://[::1]:11434/v1/chat/completions")
	var u2: Dictionary = LlmClient.parse_url("http://[::1]/v1")
	var repro: bool = (str(u1.get("host", "")) != "::1" or str(u2.get("host", "")) != "::1" or int(u2.get("port", 0)) != 80)
	_record("PROBE_02_LLM_PARSE_URL_IPV6", repro,
		"with_port={host='%s',port=%d} no_port={host='%s',port=%d}" % [
			str(u1.get("host", "")), int(u1.get("port", -1)), str(u2.get("host", "")), int(u2.get("port", -1))
		])


func _probe_03_cultivation_top_realm_guard() -> void:
	var c := _make_char("p_top", 4)
	c.has_insight = false
	var sh := StatSheet.new()
	var cond: Dictionary = CultivationRules.breakthrough_condition(c, gd, 1.0)
	var br: Breakdown = CultivationRules.breakthrough_chance(c, gd, sh, -1)
	var gf: float = CultivationRules.gate_factor(c, gd)
	var repro: bool = (not bool(cond.get("met", true))) or (br.total < 0.99)
	_record("PROBE_03_CULTIVATION_TOP_REALM_GUARD", repro,
		"realm=4 cond={met=%s,text='%s'} bare_chance=%.4f gate_factor=%.2f" % [
			str(cond.get("met")), str(cond.get("text")), br.total, gf
		])


func _probe_04_effect_compiler_not_art_id() -> void:
	var k := CombatConstants.from_game_data(gd)
	var ec := EffectCompiler.new(k)
	var rec := {
		"id": "probe:not_art_id",
		"on": "always",
		"do": [{"mod": {"dmg_more": 0.2, "not_art_id": "a-branch-in-spring"}}],
	}
	var ed: EffectDef = ec.compile(rec, "probe[0]", {})
	var repro: bool = (ed == null or not ec.errors.is_empty())
	_record("PROBE_04_EFFECT_COMPILER_NOT_ART_ID", repro,
		"compiled=%s errors=%s" % [str(ed != null), str(ec.errors)])


func _probe_05_prep_choices_compiler() -> void:
	var bfc := BuildFileCompiler.new(gd)
	var bf := {
		"name": "prep_probe",
		"realm": 2,
		"layers": [1.0, 0.0, 0.0, 0.0, 0.0],
		"arts": [{"lib": "a-branch-in-spring"}],
		"prep_choices": {
			"_situation": "foreseen",
			"kiep_trials": ["half_qi", "seventy_hp"],
			"thien_dao_rule": ["no_refusal"],
			"ky_go_sacrifice": -1,
		},
	}
	var res: Dictionary = bfc.compile(bf)
	var eff_ids: Array = []
	for ef in Array(res.get("effects", [])):
		if ef is Dictionary:
			eff_ids.append(str((ef as Dictionary).get("id", "")))
	var life: Dictionary = Dictionary(res.get("life", {}))
	var bf2 := bf.duplicate(true)
	bf2.prep_choices["ky_go_sacrifice"] = 5
	var res2: Dictionary = bfc.compile(bf2)
	var life2: Dictionary = Dictionary(res2.get("life", {}))
	var miss_kiep: bool = not eff_ids.has("prep:kiep_trials")
	var miss_no_refusal: bool = not eff_ids.has("prep:thien_dao_rule:no_refusal")
	var sac_neg_clamped: bool = float(life.get("prep.ky_go_sacrifice", -99.0)) != -1.0
	var sac_5_clamped: bool = float(life2.get("prep.ky_go_sacrifice", -99.0)) != 5.0
	var repro: bool = miss_kiep and miss_no_refusal and sac_neg_clamped and sac_5_clamped and bfc.errors.is_empty()
	_record("PROBE_05_PREP_CHOICES_COMPILER", repro,
		"has_prep_kiep_trials=%s has_no_refusal_passive=%s ky_go(-1)=%.1f ky_go(5)=%.1f errors=%s" % [
			str(not miss_kiep), str(not miss_no_refusal),
			float(life.get("prep.ky_go_sacrifice", -99.0)),
			float(life2.get("prep.ky_go_sacrifice", -99.0)),
			str(bfc.errors)
		])


func _probe_06_daoway_prep_catalog_fallback() -> void:
	var reg := DataRegistry.new()
	var min_gd := GameData.new()
	min_gd.registry = reg
	var cat: Array = DaoWay.prep_choice_catalog(min_gd)
	var by_id := {}
	for entry in cat:
		if entry is Dictionary:
			by_id[str((entry as Dictionary).get("id", ""))] = entry
	var has_rewrite: bool = by_id.has("thien_dao_rewrite")
	var has_law: bool = by_id.has("thien_dao_law")
	var lh_mode: String = str(Dictionary(by_id.get("luan_hoi_path", {})).get("mode", ""))
	var kg_mode: String = str(Dictionary(by_id.get("ky_go_sacrifice", {})).get("mode", ""))
	var repro: bool = has_rewrite and not has_law and lh_mode == "single" and kg_mode == "single"
	_record("PROBE_06_DAOWAY_PREP_CATALOG_FALLBACK", repro,
		"has_thien_dao_rewrite=%s has_thien_dao_law=%s luan_hoi_path.mode='%s' ky_go_sacrifice.mode='%s'" % [
			str(has_rewrite), str(has_law), lh_mode, kg_mode
		])


func _probe_07_fighter_compiler_typical_talisman_drop() -> void:
	var db := _make_minimal_db()
	var c := _make_char("p_tal_drop", 0)
	c.slotted_talismans = [{"template": "hoa_cau", "tier": 2, "free_slot": false, "guard_spec": []}]
	db.add("people", c.to_dict())
	var sh := StatSheet.build_combat(c, gd, db, tree)
	var report: Array = []
	var bf: Dictionary = FighterCompiler.character_build_file(c, gd, db, sh, report)
	var arts: Array = Array(bf.get("arts", []))
	var found_tal: bool = false
	for a in arts:
		if a is Dictionary and (bool((a as Dictionary).get("is_talisman", false)) or str((a as Dictionary).get("id", "")).contains("hoa_cau")):
			found_tal = true
	var repro: bool = (not found_tal) and arts.size() == 3
	_record("PROBE_07_FIGHTER_COMPILER_TYPICAL_TALISMAN_DROP", repro,
		"arts_count=%d found_slotted_hoa_cau=%s report=%s" % [arts.size(), str(found_tal), str(report)])


func _probe_08_fighter_compiler_swap_track_c_drop() -> void:
	var db := _make_minimal_db()
	var c := _make_char("p_swap_c", 2)
	c.prep_choice_presets = {"ky_go_sacrifice": 1}
	c.si_chosen_tag = "hoa"
	var pdict: Dictionary = c.to_dict()
	db.add("people", pdict)
	var npc: Dictionary = db.get_record("people", c.id)
	var sh := StatSheet.build_combat(c, gd, db, tree)
	var direct_bf: Dictionary = FighterCompiler.character_build_file(c, gd, db, sh, [], {})
	var baseline: Dictionary = FighterCompiler.build_swap_baseline(npc, gd, db, tree, {"include_diagram": true})
	var build_a: Dictionary = Dictionary(baseline.get("build_a", {}))
	var repro: bool = (direct_bf.has("prep_choices") and not build_a.has("prep_choices")) or (str(direct_bf.get("chosen_tag", "")) == "hoa" and not build_a.has("chosen_tag"))
	_record("PROBE_08_FIGHTER_COMPILER_SWAP_TRACK_C_DROP", repro,
		"direct{prep=%s,chosen_tag='%s'} vs swap_build_a{prep=%s,chosen_tag='%s'}" % [
			str(direct_bf.has("prep_choices")), str(direct_bf.get("chosen_tag", "")),
			str(build_a.has("prep_choices")), str(build_a.get("chosen_tag", ""))
		])


func _probe_09_fighter_compiler_second_tech_empty_main() -> void:
	var db := _make_minimal_db()
	var c := _make_char("p_sec_tech", 1)
	var items_f := ItemFactory.new(gd)
	var cp: Dictionary = items_f.cong_phap(RandomNumberGenerator.new(), 0, ["kim"])
	cp["owner_id"] = c.id
	db.add("items", cp)
	CongPhap.learn(c, cp)
	var tid: String = str(cp.tech_id)
	c.main_tech = ""
	c.second_tech = tid
	db.add("people", c.to_dict())
	var slotted: Array = CongPhap.slotted(c)
	var sh := StatSheet.build_combat(c, gd, db, tree)
	var bf: Dictionary = FighterCompiler.character_build_file(c, gd, db, sh)
	var tl: Dictionary = Dictionary(bf.get("tech_layers", {}))
	var repro: bool = slotted.is_empty() and tl.has(tid)
	_record("PROBE_09_FIGHTER_COMPILER_SECOND_TECH_EMPTY_MAIN", repro,
		"CongPhap.slotted.size=%d FighterCompiler.tech_layers=%s" % [slotted.size(), str(tl)])


func _probe_10_tribulation_prep_pill_and_feeds() -> void:
	var a0 := ArtDef.new()
	a0.id = &"legacy_tal"
	a0.tags = [&"talisman"]
	var a1 := ArtDef.new()
	a1.id = &"art_src"
	var a2 := ArtDef.new()
	a2.id = &"art_dst"
	var prof := FighterProfile.new()
	prof.id = "player"
	prof.realm = 4
	prof.n_body = 100.0
	prof.n_qi = 100.0
	prof.arts = [a0, a1, a2]
	prof.feeds = [[1, 2]]
	prof.pill = {"id": "old_pill", "restore_hp": 10.0}

	var observed_pills: Array = []
	var observed_feeds: Array = []
	var observed_arts_count: Array = []
	var fight_stub := func(req: FightRequest) -> FightResult:
		var p_wave: FighterProfile = req.a
		observed_pills.append(str(p_wave.pill.get("id", "")))
		observed_feeds.append(p_wave.feeds.duplicate(true))
		observed_arts_count.append(p_wave.arts.size())
		var fr := FightResult.new()
		fr.winner = FightResult.Winner.A
		fr.ending = FightResult.Ending.KNOCKOUT
		return fr

	var step: Dictionary = TribulationRules.step_for(gd, 3)
	var bosses: Array = TribulationRules.bosses_for_step(gd, str(step.get("id", "")))
	var params := {
		"world_seed": 77,
		"char_id": "p_trib",
		"abs_season": 10,
		"step": step,
		"pool": bosses,
		"player_profile": prof,
		"prep": {
			"pill": {"id": "new_pill", "restore_hp": 50.0},
			"consumable_stock": {"legacy_tal": 0},
		},
		"log_enabled": false,
	}
	var run_res: Dictionary = TribulationRunner.run(params, gd, fight_stub)
	var pill_ignored: bool = not observed_pills.is_empty() and str(observed_pills[0]) == "old_pill"
	var feeds_unshifted: bool = not observed_feeds.is_empty() and observed_feeds[0] == [[1, 2]] and int(observed_arts_count[0]) == 2
	_record("PROBE_10_TRIBULATION_PREP_PILL_AND_FEEDS", pill_ignored and feeds_unshifted,
		"run_ok=%s reason='%s' wave0_pill='%s' wave0_arts_count=%s wave0_feeds=%s" % [
			str(run_res.get("ok", false)), str(run_res.get("reason", "")),
			str(observed_pills[0]) if not observed_pills.is_empty() else "none",
			str(observed_arts_count[0]) if not observed_arts_count.is_empty() else "-1",
			str(observed_feeds[0]) if not observed_feeds.is_empty() else "[]"
		])


func _probe_11_build_file_compiler_no_ward_and_empty_slots() -> void:
	var bfc := BuildFileCompiler.new(gd)
	var bf := {
		"name": "no_ward_probe",
		"realm": 2,
		"layers": [1.0, 0.0, 0.0, 0.0, 0.0],
		"arts": [{"lib": "a-branch-in-spring"}],
		"ward": {"we": 0.0},
		"wards": [{
			"id": "test_ward",
			"own_slot": true,
			"fields": {"model": "reserved", "payload": {"phys": 10.0}, "reserve": 0.30},
		}],
		"reserved": 0.80,
		"no_ward": true,
	}
	var res: Dictionary = bfc.compile(bf)
	var got_res: float = float(res.get("reserved", -1.0))
	var d_cnt := {
		"realm": 0,
		"arts": [{"lib": "a-branch-in-spring"}, {"lib": "a-branch-in-spring", "talisman_free_slot": true}],
	}
	var cnts: Dictionary = bfc.build_counts(d_cnt)
	var empty_slots: int = int(cnts.get("empty_art_slots", -1))
	var repro: bool = absf(got_res - 0.60) < 1e-4 and empty_slots == 1
	_record("PROBE_11_BUILD_FILE_COMPILER_NO_WARD_AND_EMPTY_SLOTS", repro,
		"no_ward_reserved=%.3f (expected 0.80, got 0.60) empty_art_slots_with_1_free_slot=%d (expected 2) errors=%s" % [
			got_res, empty_slots, str(bfc.errors)
		])


func _probe_12_pawn_vs_pawned_mismatch() -> void:
	var db := _make_minimal_db()
	var pl1: Dictionary = db.get_record("places", "pl_1")
	pl1["market"] = true
	var c := _make_char("p_pawn", 2)
	c.location_id = "pl_1"
	c.linh_thach = 100.0
	db.add("people", c.to_dict())
	db.put(MoneyLedger.TABLE, {"id": "pool:sec_0", "balance": 100000.0})
	var items_f := ItemFactory.new(gd)
	var art: Dictionary = items_f.artifact(RandomNumberGenerator.new(), 2, 2)
	art["owner_id"] = c.id
	art["grade"] = 2
	var aid: String = db.add("items", art)
	var res: Dictionary = _MarketPavilion.pawn_item(gd, db, c, "pl_1", aid, 1, {"confirm_all": true}, 0)
	var pawned_rec: Dictionary = db.get_record("items", aid)
	var src_tag: String = str(pawned_rec.get("pavilion_source", ""))
	db.set_owner(pawned_rec, _MarketAuctions.auction_owner("auc_test"))
	pawned_rec["consigned"] = true
	pawned_rec["consignor_id"] = ""
	pawned_rec["consigned_auction_id"] = "auc_test"
	db.add("auctions", {
		"id": "auc_test", "place_id": "pl_1", "status": "open",
		"lots": [{"lot_id": "lot_0", "item_id": aid, "consignor_id": "", "reserved_listing_fee": 0}],
	})
	_MarketAuctions.cancel_auction(db, "auc_test", null)
	var exists_after: bool = db.has_record("items", aid)
	var repro: bool = bool(res.get("ok", false)) and src_tag == "pawn" and not exists_after
	_record("PROBE_12_PAWN_VS_PAWNED_MISMATCH", repro,
		"pawn_ok=%s reason='%s' pavilion_source='%s' item_exists_after_cancel_auction=%s" % [
			str(res.get("ok", false)), str(res.get("reason", "")), src_tag, str(exists_after)
		])


func _probe_13_inheritance_player_heir_leak() -> void:
	var db := _make_minimal_db()
	db.add(WorldEconomy.TABLE, {"id": WorldEconomy.market_id("sec_0"), "sect_id": "sec_0", "place_id": "pl_1"})
	var c := _make_char("p_master", 1)
	c.is_player = true
	c.linh_thach = 50.0
	db.add("people", c.to_dict())
	db.add("people", {
		"id": "npc_disc", "name": "Disciple", "alive": true, "is_player": false, "is_beast": false,
		"realm_index": 0, "stage": 0, "age": 20.0, "location_id": "pl_0", "sect_id": "",
		"master_id": c.id, "linh_thach": 123.0, "equipped": [], "equip_slots": {},
	})
	db.put(MoneyLedger.TABLE, {"id": "pool:sec_0", "balance": 1000.0})
	var ledger := MoneyLedger.new(db, c)
	ledger.open_season()
	var ticker := WorldTicker.new(gd, db, BuildGenerator.new(gd, tree, db))
	var npc_rec: Dictionary = db.get_record("people", "npc_disc")
	var heir: String = Inheritance.heir_of(db, gd, npc_rec)
	ticker.npc_death(npc_rec, 1, 0, "old_age", "old_age", "", "tick_death", {"a": "npc_disc", "realm": "Luyện Khí", "realm_index": 0}, null, null, ledger)
	var chk: Dictionary = ledger.season_check()
	db.sync_purse(c.id)
	var pl_db_after_death: float = float(db.get_record("people", c.id).get("linh_thach", -1.0))
	var pl_obj_lt: float = c.linh_thach
	# Simulate GameSession.sync_player() at end of _pass_season()
	db.put("people", c.to_dict())
	var pl_db_after_sync: float = float(db.get_record("people", c.id).get("linh_thach", -1.0))
	var repro: bool = (heir == c.id and absf(float(chk.get("gap", 0.0)) + 123.0) < 0.01 and absf(pl_db_after_death - 173.0) < 0.01 and absf(pl_db_after_sync - 50.0) < 0.01)
	_record("PROBE_13_INHERITANCE_PLAYER_HEIR_LEAK", repro,
		"heir='%s' ledger_gap=%.2f db_after_death=%.2f char_obj_lt=%.2f db_after_sync_player=%.2f" % [
			heir, float(chk.get("gap", 0.0)), pl_db_after_death, pl_obj_lt, pl_db_after_sync
		])


func _probe_14_continue_heirloom_named_id() -> void:
	var sess := GameSession.new(gd, LlmService.new(gd), tree)
	sess.new_game(43, {"origin": "tan_tu", "playthrough_mode": "continue"})
	var items_f := ItemFactory.new(gd)
	var named_def: Dictionary = gd.named_items()[0]
	var named_id: String = str(named_def.get("id", ""))
	var art: Dictionary = items_f.named_artifact(named_id, 0)
	art["owner_id"] = sess.player.id
	art["unique"] = false
	art["bound"] = false
	art["grade"] = 1
	art["value"] = 1
	var aid: String = sess.db.add("items", art)
	for k in 8:
		var m_it := {"kind": "material", "template": "linh_thach_khoang", "name": "M%d" % k, "tier": 2, "value": 999999, "qty": 1, "owner_id": sess.player.id}
		sess.db.add("items", m_it)
	var heir_id: String = sess.builds.create_person(sess.rng, {"realm_index": 0, "stage": 0, "age": 20.0, "location_id": sess.player.location_id})
	var hrec: Dictionary = sess.db.get_record("people", heir_id)
	hrec["master_id"] = sess.player.id
	sess.db.put("people", hrec)
	sess._end_life("test")
	sess._settle_continue_heir_estate(sess.player.id, heir_id)
	var art_after: Dictionary = sess.db.get_record("items", aid)
	var owner_after: String = str(art_after.get("owner_id", ""))
	var has_named_key: bool = str(art.get("named", "")) != ""
	var has_named_id_key: bool = str(art.get("named_id", "")) != ""
	var repro: bool = has_named_key and not has_named_id_key and owner_after != heir_id
	_record("PROBE_14_CONTINUE_HEIRLOOM_NAMED_ID", repro,
		"item.named='%s' item.named_id='%s' owner_after='%s' (heir='%s', lost=%s)" % [
			str(art.get("named", "")), str(art.get("named_id", "")), owner_after, heir_id, str(art_after.get("lost", false))
		])


func _probe_15_quest_knockout_mark_dead() -> void:
	var db := _make_minimal_db()
	var pl := _make_char("p_qpl", 1)
	pl.is_player = true
	db.add("people", pl.to_dict())
	db.add("people", {
		"id": "npc_adv", "name": "Adversary", "alive": true, "is_player": false, "is_beast": false,
		"realm_index": 0, "stage": 0, "age": 25.0, "location_id": "pl_0", "sect_id": "",
		"linh_thach": 10.0, "equipped": [], "equip_slots": {},
	})
	var qs := QuestService.new(gd, db, BuildGenerator.new(gd, tree, db), ItemFactory.new(gd))
	var pre_liv: int = db.living_raw().size()
	var adv_rec: Dictionary = db.get_record("people", "npc_adv")
	qs._kill_adversary_at_knockout(pl, adv_rec, {"id": "q_1", "name": "Test Quest", "place_id": "pl_0"}, 1, 0)
	var rec_alive: bool = bool(db.peek_record("people", "npc_adv").get("alive", true))
	var in_living_raw: bool = false
	for r in db.living_raw():
		if str((r as Dictionary).get("id", "")) == "npc_adv":
			in_living_raw = true
	var repro: bool = (not rec_alive) and in_living_raw
	_record("PROBE_15_QUEST_KNOCKOUT_MARK_DEAD", repro,
		"pre_living_raw=%d adv.alive=%s still_in_living_raw=%s" % [pre_liv, str(rec_alive), str(in_living_raw)])


func _probe_16_sect_war_losses_cleanup() -> void:
	var db := _make_minimal_db()
	var items_f := ItemFactory.new(gd)
	var nat_art: Dictionary = items_f.artifact(RandomNumberGenerator.new(), 0, 1)
	nat_art["owner_id"] = "npc_war"
	var nid: String = db.add("items", nat_art)
	var claim_item: Dictionary = items_f.artifact(RandomNumberGenerator.new(), 0, 1)
	claim_item["owner_id"] = _MarketAuctions.claim_owner("pl_0", "npc_war")
	db.add("items", claim_item)
	var npc_w := {
		"id": "npc_war", "name": "Warrior", "alive": true, "is_player": false, "is_beast": false,
		"realm_index": 2, "stage": 0, "age": 40.0, "location_id": "pl_1", "sect_id": "sec_0",
		"linh_thach": 10.0, "equipped": [nid], "equip_slots": {}, "natal_item_id": nid,
	}
	db.add("people", npc_w)
	var srec: Dictionary = db.get_record("sects", "sec_0")
	var money := MoneyLedger.new(db)
	SectPolitics._war_losses(gd, db, money, srec, 1.0, 1, 0, [db.get_record("people", "npc_war")])
	var dead_rec: Dictionary = db.peek_record("people", "npc_war")
	var claim_still_held: bool = db.has_claim_items("npc_war")
	var natal_still_set: bool = str(dead_rec.get("natal_item_id", "")) == nid
	var repro: bool = (not bool(dead_rec.get("alive", true))) and claim_still_held and natal_still_set
	_record("PROBE_16_SECT_WAR_LOSSES_CLEANUP", repro,
		"alive=%s has_claim_items=%s natal_item_id='%s'" % [
			str(dead_rec.get("alive", true)), str(claim_still_held), str(dead_rec.get("natal_item_id", ""))
		])


func _probe_17_barter_double_slot_alloc() -> void:
	var db := _make_minimal_db()
	var pl := _make_char("p_bart", 2)
	pl.linh_thach = 500.0
	db.add("people", pl.to_dict())
	db.add("people", {
		"id": "npc_bart", "name": "Trader", "alive": true, "is_player": false, "is_beast": false,
		"realm_index": 2, "stage": 0, "age": 30.0, "location_id": "pl_0", "sect_id": "",
		"attitude": 50, "met_player": true, "linh_thach": 500.0, "equipped": [], "equip_slots": {},
		"linh_can": {"elements": {"kim": 80}, "variants": {}, "road": {}, "rolled": [], "declined": []},
	})
	var items_f := ItemFactory.new(gd)
	var art_rng := RandomNumberGenerator.new()
	art_rng.seed = 7
	var w1: Dictionary = items_f.artifact(art_rng, 2, 2)
	w1["base"] = "phi_kiem"
	w1["grade"] = 2
	w1["tier"] = 2
	w1["affixes"] = [{"stat": "damage_pct", "value": 25.0}]
	w1["owner_id"] = pl.id
	w1["value"] = 5000
	var id1: String = db.add("items", w1)
	var w2: Dictionary = w1.duplicate(true)
	w2.erase("id")
	var id2: String = db.add("items", w2)
	var npc_gift: Dictionary = items_f.artifact(RandomNumberGenerator.new(), 2, 2)
	npc_gift["grade"] = 2
	npc_gift["value"] = 100
	npc_gift["owner_id"] = "npc_bart"
	var nid: String = db.add("items", npc_gift)
	var res: Dictionary = _MarketBarter.commit_barter(gd, db, pl, "npc_bart", [id1, id2], [nid], "none", 0, 1, 0, 99, true)
	var npc_after: Dictionary = db.peek_record("people", "npc_bart")
	var eslots: Dictionary = Dictionary(npc_after.get("equip_slots", {}))
	var s1: String = str(eslots.get(id1, ""))
	var s2: String = str(eslots.get(id2, ""))
	var weapon_count: int = 0
	for k in eslots:
		if str(eslots[k]) == "weapon":
			weapon_count += 1
	var repro: bool = bool(res.get("ok", false)) and weapon_count >= 2
	_record("PROBE_17_BARTER_DOUBLE_SLOT_ALLOC", repro,
		"barter_ok=%s reason='%s' slot1='%s' slot2='%s' weapon_slots_assigned=%d" % [
			str(res.get("ok", false)), str(res.get("reason", "")), s1, s2, weapon_count
		])


func _probe_18_trade_curio_omits_guards() -> void:
	var db := _make_minimal_db()
	var pl := _make_char("p_curio", 2)
	db.add("people", pl.to_dict())
	var items_f := ItemFactory.new(gd)
	var bound_art: Dictionary = items_f.artifact(RandomNumberGenerator.new(), 2, 2)
	bound_art["owner_id"] = pl.id
	bound_art["bound"] = true
	bound_art["grade"] = 2
	var bid: String = db.add("items", bound_art)
	var q_art: Dictionary = items_f.artifact(RandomNumberGenerator.new(), 2, 2)
	q_art["owner_id"] = pl.id
	q_art["quest_token"] = true
	q_art["grade"] = 2
	var qid: String = db.add("items", q_art)
	var builds := BuildGenerator.new(gd, tree, db)
	var mkt := Market.new(gd, db, items_f)
	var sm := SectMembers.new(gd, db)
	var res := EventResolver.new(gd, db, builds, items_f)
	var tpl := EventTemplateSource.new(gd, db, builds)
	var val := EventValidator.new(gd, db, builds)
	var svc := InteractionService.new(gd, db, builds, items_f, mkt, sm, res, tpl, val)
	var picked_bound: Dictionary = svc._pick_curio(pl, bid)
	var picked_quest: Dictionary = svc._pick_curio(pl, qid)
	var picked_auto: Dictionary = svc._pick_curio(pl, "")
	var repro: bool = (not picked_bound.is_empty()) and (not picked_quest.is_empty()) and (not picked_auto.is_empty())
	_record("PROBE_18_TRADE_CURIO_OMITS_GUARDS", repro,
		"picked_bound=%s picked_quest_token=%s auto_picked='%s'" % [
			str(not picked_bound.is_empty()), str(not picked_quest.is_empty()), str(picked_auto.get("id", ""))
		])


func _probe_19_game_query_person_verbs_desync() -> void:
	var sess := GameSession.new(gd, null, tree)
	sess.new_game(55, {"origin": "tan_tu"})
	var items_f := ItemFactory.new(gd)
	var bound_art: Dictionary = items_f.artifact(sess.rng, 0, 1)
	bound_art["owner_id"] = sess.player.id
	bound_art["bound"] = true
	var bid: String = sess.db.add("items", bound_art)
	var npc_id: String = ""
	for p in sess.db.living_raw():
		var pd: Dictionary = p as Dictionary
		if not bool(pd.get("is_player", false)) and not bool(pd.get("is_beast", false)):
			npc_id = str(pd.get("id", ""))
			break
	var npc_rec: Dictionary = sess.db.get_record("people", npc_id)
	npc_rec["location_id"] = sess.player.location_id
	npc_rec["attitude"] = 50
	npc_rec["met_player"] = true
	var pouch_tal: Dictionary = items_f.talisman("hoa_cau", 1)
	pouch_tal["owner_id"] = npc_id
	var ptid: String = sess.db.add("items", pouch_tal)
	npc_rec["talisman_pouch"] = [ptid]
	var q: Dictionary = GameQuery.person_verbs(sess, npc_id)
	var in_giftable: bool = false
	for g_it in Array(q.get("giftable_items", [])):
		if str((g_it as Dictionary).get("id", "")) == bid:
			in_giftable = true
	var in_trade: bool = false
	for t_it in Array(Dictionary(q.get("trade_preview", {})).get("shown", [])):
		if str((t_it as Dictionary).get("id", "")) == ptid:
			in_trade = true
	for t_lk in Array(Dictionary(q.get("trade_preview", {})).get("locked", [])):
		if str((t_lk as Dictionary).get("id", "")) == ptid:
			in_trade = true
	var filtered_npc: Dictionary = Market.filter_npc_trade_offer(npc_rec, InteractionRules.trade_items_for(gd, sess.db, npc_rec))
	var in_filtered_trade: bool = false
	for f_it in Array(filtered_npc.get("shown", [])):
		if str((f_it as Dictionary).get("id", "")) == ptid:
			in_filtered_trade = true
	var repro: bool = in_giftable and in_trade and not in_filtered_trade
	_record("PROBE_19_GAME_QUERY_PERSON_VERBS_DESYNC", repro,
		"bound_in_giftable=%s pouch_in_trade_preview=%s pouch_in_filtered_offer=%s" % [
			str(in_giftable), str(in_trade), str(in_filtered_trade)
		])


func _probe_20_character_natal_attuned_roundtrip() -> void:
	var c := _make_char("p_nat", 2)
	c.natal_attuned_this_season = true
	var d: Dictionary = c.to_dict()
	var c2 := Character.from_dict(d)
	var repro: bool = (not d.has("natal_attuned_this_season")) and (c2.natal_attuned_this_season == false)
	_record("PROBE_20_CHARACTER_NATAL_ATTUNED_ROUNDTRIP", repro,
		"to_dict_has_key=%s after_from_dict=%s" % [str(d.has("natal_attuned_this_season")), str(c2.natal_attuned_this_season)])


func _probe_21_material_bag_edge_cases() -> void:
	var db := _make_minimal_db()
	var c := _make_char("p_mat", 0)
	db.add("people", c.to_dict())
	var mat_tpl: String = ""
	var mat_rar: int = 1
	for m in gd.materials():
		if m is Dictionary and int((m as Dictionary).get("rarity", 0)) >= 1:
			mat_tpl = str((m as Dictionary).get("id", ""))
			mat_rar = int((m as Dictionary).get("rarity", 1))
			break
	var mat_id: String = db.add("items", {
		"kind": "material", "template": mat_tpl, "name": "Reserved Mat",
		"qty": 2, "owner_id": c.id, "reserved": true,
	})
	var cnt: int = MaterialBag.count(c, gd, db, mat_rar)
	var spent: int = MaterialBag.spend(c, gd, db, mat_rar, 1)
	var remaining: int = int(db.peek_record("items", mat_id).get("qty", 0))
	var repro: bool = cnt == 2 and spent == 1 and remaining == 1
	_record("PROBE_21_MATERIAL_BAG_EDGE_CASES", repro,
		"tpl='%s' rarity=%d reserved_mat_counted=%d spent=%d remaining_qty=%d" % [mat_tpl, mat_rar, cnt, spent, remaining])


func _probe_22a_people_soa_direct_mutation() -> void:
	var wb := WorldBuilder.new(gd, tree)
	var r := RandomNumberGenerator.new()
	r.seed = 101
	var db2: WorldDB = wb.generate(r, "101")
	var first_npc: Dictionary = {}
	for p in db2.all("people"):
		var pd: Dictionary = p as Dictionary
		if bool(pd.get("alive", true)) and not bool(pd.get("is_player", false)) and not bool(pd.get("is_beast", false)):
			first_npc = pd
			break
	var nid: String = str(first_npc.get("id", ""))
	var nsl: int = int(db2._person_slot.get(nid, -1))
	var old_age: float = float(first_npc.get("age", 0.0))
	first_npc["age"] = old_age + 500.0
	first_npc["alive"] = false
	db2.ensure_people_soa()
	var soa_age: float = db2._s2_age[nsl]
	var soa_alive: bool = (db2._s2_flags[nsl] & WorldDB.S2_FLAG_ALIVE) != 0
	var direct_stale: bool = absf(soa_age - old_age) < 1e-4 and soa_alive
	_record("PROBE_22A_PEOPLE_SOA_DIRECT_MUTATION", direct_stale,
		"npc=%s dict_age=%.1f soa_age=%.1f dict_alive=false soa_alive=%s" % [
			nid, old_age + 500.0, soa_age, str(soa_alive)
		])


func _probe_22b_people_soa_clan_family() -> void:
	var sess := GameSession.new(gd, null, tree)
	sess.new_game(101, {"origin": "gia_toc"})
	var par_id: String = sess.player.parent_id
	var par_dict: Dictionary = sess.db.peek_record("people", par_id)
	var expected_loc: String = str(par_dict.get("location_id", ""))
	var p_slot_i: int = int(sess.db._person_slot.get(par_id, -1))
	var expected_pidx: int = int(sess.db._s2_ctx_place_to_idx.get(expected_loc, -1))
	var soa_pidx_before: int = sess.db._s2_place_idx[p_slot_i] if p_slot_i >= 0 else -99
	sess.db.ensure_people_soa()
	var soa_pidx_after: int = sess.db._s2_place_idx[p_slot_i] if p_slot_i >= 0 else -99
	var stale_after_flush: bool = (par_id == "" or expected_pidx < 0 or soa_pidx_after != expected_pidx)
	_record("PROBE_22B_PEOPLE_SOA_CLAN_FAMILY", stale_after_flush,
		"par=%s home_pidx=%d soa_pidx_before_rebuild=%d soa_pidx_after_flush=%d" % [
			par_id, expected_pidx, soa_pidx_before, soa_pidx_after
		])


func _probe_22c_people_soa_desert_non_soa() -> void:
	var db := _make_minimal_db()
	for i in 100:
		db.add("people", {
			"id": "npc_m%d" % i, "name": "Mem%d" % i, "alive": true, "is_player": false, "is_beast": false,
			"realm_index": 0, "stage": 0, "age": 20.0, "location_id": "pl_1", "sect_id": "sec_0", "sect_rank": "ngoai_mon",
			"linh_thach": 0.0,
		})
	db.ensure_people_soa({"gd": gd, "player_id": ""})
	var mems: Array = db.living_raw().duplicate()
	WorldMoney._desert(gd, db, mems)
	db.ensure_people_soa()
	var deserted_id: String = ""
	var dict_sid: String = "sec_0"
	var soa_sidx: int = -1
	for m in mems:
		var md: Dictionary = m as Dictionary
		if str(md.get("sect_id", "")) == "":
			deserted_id = str(md.get("id", ""))
			dict_sid = str(md.get("sect_id", ""))
			var sl: int = int(db._person_slot.get(deserted_id, -1))
			soa_sidx = db._s2_sect_idx[sl]
			break
	var stale: bool = (deserted_id != "" and dict_sid == "" and soa_sidx >= 0)
	_record("PROBE_22C_PEOPLE_SOA_DESERT_NON_SOA", stale,
		"npc=%s dict.sect_id='%s' soa_sect_idx=%d (still points to sec_0)" % [deserted_id, dict_sid, soa_sidx])
