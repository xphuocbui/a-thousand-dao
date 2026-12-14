extends DaoTestSuite
## Integration tests for Story m2-nb-005 (Phase B4 — AC-1 / AC-NB-21, AC-2 / AC-NB-22, AC-3 / AC-NB-23):
## - AC-1: Flag-gated #17 pre-selected person.diagram behind crafting_diagrams.json:npc_use,
##         lightweight BuildGenerator.art_tags_of() (zero FighterProfile/BuildFileCompiler construction),
##         all 5 eligibility gates (realm_min/skill_min, open_count <= slots, Diagrams.can_set reserve_cap,
##         0 special & 0 manual_only [phong_hoa_luan, van_tuong], sect rank vs loose grade <= 1),
##         O(1) Diagrams.panel_payload() compile, and art-change refresh in on_stage_up, on_breakthrough,
##         and try_equip_acquired leaving 0 dead art.ids.
## - AC-2: #18 real-fight talisman_pouch on keyed "%s:npc_talisman:%s:%d" stream strictly for
##         phu_luc >= 1 or talisman_maker (200-NPC cohort across realms 0..4, 0 pha_canh, 0 requires_pattern,
##         0/200 is_phu_bao, boundary checks r==0 / phu_luc==0 / phu_luc==9), live CombatService fight vs
##         bit-identical #44 RatingService.build_sig(p) & panel rating on pouch mutation, #30 Rule 9 Barter/
##         Auction exclusion, db.items_on_death lootability, and clean on_breakthrough deletion of prior rows.
## - AC-3: #19 bounded procedural companions (80 beasts / 40 colonies) behind npc_companions_enabled,
##         0 spawned when false or when caps == 0, canonical tags (never beast_tags), beast.realm_index <= owner.realm_index,
##         colony.tier <= min(1, owner.realm_index), conserved BeastKeeper.npc_season() & WorldTicker upkeep
##         preserving Formula H |MoneyLedger.season_check().gap| < 1e-6, and SAVE_VERSION = 3 round-trip
##         of diagram, talisman_pouch, beasts, and insect_colonies.


func _cloned_gd(patch_fn: Callable = Callable()) -> GameData:
	var base := game_data()
	var files: Dictionary = {}
	for k in base.registry.files().keys():
		files[str(k)] = base.registry.files()[k]
	if patch_fn.is_valid():
		patch_fn.call(files)
	var gd := GameData.new()
	gd.setup(DataRegistry.from_files(files))
	gd.freeze()
	return gd


func _gd_with_diagrams(npc_use: bool, extra_patch: Callable = Callable()) -> GameData:
	return _cloned_gd(func(files: Dictionary) -> void:
		var cd: Dictionary = (files["crafting_diagrams"] as Dictionary).duplicate(true)
		cd["npc_use"] = npc_use
		files["crafting_diagrams"] = cd
		if extra_patch.is_valid():
			extra_patch.call(files)
	)


func _gd_with_companions(enabled: bool, beasts_max: int = 80, colonies_max: int = 40, beast_p: float = 0.25, insect_p: float = 0.10) -> GameData:
	return _cloned_gd(func(files: Dictionary) -> void:
		var wg: Dictionary = (files["world_generation"] as Dictionary).duplicate(true)
		var nb: Dictionary = (wg["npc_builds"] as Dictionary).duplicate(true)
		nb["npc_companions_enabled"] = enabled
		nb["npc_generated_beasts_max"] = beasts_max
		nb["npc_generated_colonies_max"] = colonies_max
		nb["npc_beast_tamer_spawn_chance"] = beast_p
		nb["npc_insect_tamer_spawn_chance"] = insect_p
		wg["npc_builds"] = nb
		files["world_generation"] = wg
	)


func _teach_template(gd: GameData, db: WorldDB, c: Character, tech_id: String, layer: int, is_main: bool = true) -> String:
	var items := ItemFactory.new(gd)
	for t in gd.cong_phap_file().get("templates", []):
		if str(t.get("id", "")) == tech_id:
			var cp: Dictionary = items.manual_from_template(t)
			cp["owner_id"] = c.id
			db.add("items", cp)
			CongPhap.learn(c, cp)
			var tid: String = str(cp.tech_id)
			c.techniques[tid]["layer"] = clampi(layer, 1, int(cp.layers))
			if is_main:
				c.main_tech = tid
			return tid
	return ""


func _equip_rolled(gd: GameData, db: WorldDB, c: Character, base_id: String, tier: int, elem: String = "kim", slot: String = "weapon", grade: int = 2) -> String:
	var items := ItemFactory.new(gd)
	var rng := RandomNumberGenerator.new()
	rng.seed = RngUtils.stable_hash("b4_eq:%s:%s:%d:%d" % [c.id, base_id, tier, db.count("items")])
	var art: Dictionary = items.artifact(rng, tier, grade, elem, base_id)
	art["owner_id"] = c.id
	var aid: String = db.add("items", art)
	c.equipped.append(aid)
	c.equip_slots[aid] = slot
	return aid


func _equip_named(gd: GameData, db: WorldDB, c: Character, named_id: String, tier: int, slot: String) -> String:
	var items := ItemFactory.new(gd)
	var art: Dictionary = items.named_artifact(named_id, tier, db, 1200)
	art["owner_id"] = c.id
	var aid: String = db.add("items", art)
	c.equipped.append(aid)
	c.equip_slots[aid] = slot
	return aid


# ================================================================================================
# AC-1: Flag-Gated #17 Pre-Selected person.diagram, 5 Gates, art_tags_of(), O(1) Compile & Refresh
# ================================================================================================

func test_ac1_flag_gated_diagrams_five_gates_art_tags_o1_compile_and_refresh() -> void:
	# 1. Shipped rollout flag & externalized diagram_share_max check.
	var live_gd := game_data()
	assert_true(bool(Diagrams.cfg(live_gd).get("npc_use", false)), "shipped crafting_diagrams.json:npc_use enabled after #17 OQ #6 census")
	assert_near(float(Diagrams.cfg(live_gd).get("diagram_share_max", 0.0)), 0.25, 1e-6, "diagram_share_max externalized to 0.25")

	# 2. npc_use == false leaves procedural & non-authored cast on default plain art line (c.diagram == {}).
	var gd_off := _gd_with_diagrams(false)
	var db_off := WorldDB.new()
	Ties.set_now(db_off, 4800)
	var tree := TestFixtures.tree()
	var builds_off := BuildGenerator.new(gd_off, tree, db_off)
	builds_off.trait_seed = "b4_ac1_off"
	var rng_off := RandomNumberGenerator.new()
	rng_off.seed = RngUtils.stable_hash("b4_ac1_off_rng")
	for i in 12:
		var pid_off: String = builds_off.create_person(rng_off, {"realm_index": i % 4, "archetype": "tran_su", "tree_alloc_budget_ms": 0.0})
		var rec_off: Dictionary = db_off.get_record("people", pid_off)
		assert_true(Dictionary(rec_off.get("diagram", {})).is_empty(), "npc_use == false keeps c.diagram empty on procedural NPC %d" % i)

	# Hand-authored CastBuilds b.diagram is preserved even when npc_use == false.
	var cast_auth_p := {"key": "probe_auth_diag", "name": "Thử Trận Chủ", "sex": "M", "born": 900, "realm": "ket_dan"}
	var cast_auth_b := {
		"root": {"elements": {"kim": 85.0}},
		"thien_phu": {"ngo_tinh": 70, "can_cot": 65, "than_hon": 70, "khi_van": 55, "dao_tam": 75, "mi_luc": 55},
		"archetype": "tran_su",
		"stage": 1,
		"main": {"tech": "afterimage-sword-canon", "layer": 4},
		"aux": [],
		"gear": [{"base": "phi_kiem", "grade": 2, "element": "kim"}],
		"tree": {"start": "kim", "targets": []},
		"skills": {"tran_phap": 4},
		"diagram": {"id": "luong_nghi", "level": 1, "placement": ["flurry-stance", "phantom-sword"], "lay": true},
	}
	var pid_ca: String = db_off.add("people", {"name": "placeholder"})
	var c_auth: Character = CastBuilds.make(gd_off, tree, db_off, ItemFactory.new(gd_off), builds_off, cast_auth_p, cast_auth_b, pid_ca, "", "tong_chu", "", 1200, "seed_off")
	assert_eq(str(c_auth.diagram.get("id", "")), "luong_nghi", "CastBuilds preserves explicit hand-authored b.diagram")

	# Non-authored CastBuilds: npc_use == false stays {}; npc_use == true pre-selects valid c.diagram.
	var cast_auto_b: Dictionary = cast_auth_b.duplicate(true)
	cast_auto_b.erase("diagram")
	var pid_ca_off: String = db_off.add("people", {"name": "placeholder"})
	var c_cast_off: Character = CastBuilds.make(gd_off, tree, db_off, ItemFactory.new(gd_off), builds_off, cast_auth_p, cast_auto_b, pid_ca_off, "", "tong_chu", "", 1200, "seed_off")
	assert_true(c_cast_off.diagram.is_empty(), "CastBuilds without b.diagram leaves c.diagram == {} when npc_use == false")

	# 3. npc_use == true: test all 5 eligibility gates, lightweight art_tags_of(), O(1) compile, & refresh.
	var gd_on := _gd_with_diagrams(true)
	var db := WorldDB.new()
	Ties.set_now(db, 4800)
	var builds := BuildGenerator.new(gd_on, tree, db)
	builds.trait_seed = "b4_ac1_on"
	var sect_id: String = db.add("sects", {"key": "thien_xu", "name": "Thiên Xu Các", "status": "active"})
	var pid_ca_on: String = db.add("people", {"name": "placeholder"})
	var c_cast_on: Character = CastBuilds.make(gd_on, tree, db, ItemFactory.new(gd_on), builds, cast_auth_p, cast_auto_b, pid_ca_on, sect_id, "tong_chu", "", 1200, "seed_on")
	assert_false(c_cast_on.diagram.is_empty(), "CastBuilds without b.diagram pre-selects valid c.diagram when npc_use == true")

	# 3a. Lightweight art_tags_of() parity vs FighterCompiler arts (0 FighterProfile construction).
	var c := TestFixtures.character({"kim": 82.0, "hoa": 40.0}, 65, 2, 0)
	c.is_player = false
	c.is_beast = false
	c.alive = true
	c.sect_id = sect_id
	c.sect_rank = "ngoai_mon"
	c.skills["tran_phap"] = {"level": 5, "xp": 0.0}
	var pid: String = db.add("people", {"alive": true, "is_beast": false, "is_player": false})
	c.id = pid
	_teach_template(gd_on, db, c, "afterimage-sword-canon", 2, true)   # unlocks flurry-stance (L1), phantom-sword (L2)
	var axe_id: String = _equip_rolled(gd_on, db, c, "phu", 2, "kim", "weapon")
	db.put("people", c.to_dict())

	var sh := StatSheet.build(c, gd_on, db, tree)
	var light_arts: Array = BuildGenerator.art_tags_of(c, gd_on, db, sh)
	var light_ids: Array = light_arts.map(func(a): return str(a.id))
	assert_true(light_ids.has("flurry-stance"), "art_tags_of includes unlocked L1 technique ability")
	assert_true(light_ids.has("phantom-sword"), "art_tags_of includes unlocked L2 technique ability")
	assert_false(light_ids.has("triple-draw"), "art_tags_of excludes locked L4 technique ability")
	assert_eq(light_arts.size(), 3, "2 unlocked technique arts + 1 rolled weapon common_art")

	# Verify exact ID parity against FighterCompiler.character_build_file arts.
	var bf: Dictionary = FighterCompiler.character_build_file(c, gd_on, db, sh, [], {"for_ranking": true})
	var bf_ids: Array = Array(bf.get("arts", [])).map(func(a): return str((a as Dictionary).get("lib", (a as Dictionary).get("id", ""))))
	assert_eq(light_ids, bf_ids, "lightweight art_tags_of matches FighterCompiler art ID order verbatim")

	# 3b. Gate 4 & Gate 5: sect rank gate (ngoai_mon vs truong_lao) + 0 special / 0 manual_only.
	var teach: Dictionary = Diagrams.teaching(gd_on)
	var forbidden_ids: Array = Array(teach.get("special", [])) + Array(teach.get("manual_only", []))
	assert_true(forbidden_ids.has("phong_hoa_luan"), "manual_only includes phong_hoa_luan")
	assert_true(forbidden_ids.has("van_tuong"), "manual_only includes van_tuong")

	var allow_outer: Array = BuildGenerator.allowed_npc_diagrams(c, gd_on, db, sh, tree)
	var allow_outer_ids: Array = allow_outer.map(func(d): return str(d.id))
	assert_true(allow_outer_ids.has("truong_xa"), "sect member allowed starter truong_xa")
	assert_true(allow_outer_ids.has("tam_tai"), "thien_xu ngoai_mon allowed ngoai_mon diagram tam_tai")
	assert_false(allow_outer_ids.has("tu_tuong"), "thien_xu ngoai_mon blocked from noi_mon diagram tu_tuong")
	assert_false(allow_outer_ids.has("bat_quai"), "thien_xu ngoai_mon blocked from truong_lao diagram bat_quai")
	for fid in forbidden_ids:
		assert_false(allow_outer_ids.has(str(fid)), "sect ngoai_mon never allowed special/manual_only %s" % str(fid))

	# Promote to truong_lao at realm 3 with tran_phap 5 -> unlocks noi_mon & truong_lao diagrams within slot/realm/skill gates.
	c.sect_rank = "truong_lao"
	c.realm_index = 3
	var sh_elder := StatSheet.build(c, gd_on, db, tree)
	var allow_elder_ids: Array = BuildGenerator.allowed_npc_diagrams(c, gd_on, db, sh_elder, tree).map(func(d): return str(d.id))
	assert_true(allow_elder_ids.has("tu_tuong"), "thien_xu truong_lao unlocks noi_mon tu_tuong")
	assert_true(allow_elder_ids.has("ngu_hanh"), "thien_xu truong_lao unlocks noi_mon ngu_hanh")
	for fid in forbidden_ids:
		assert_false(allow_elder_ids.has(str(fid)), "sect truong_lao never allowed special/manual_only %s" % str(fid))

	# Gate 1: skill_min enforcement (dropping tran_phap to 0 blocks skill_min >= 1 diagrams like tu_tuong/ngu_hanh).
	c.skills["tran_phap"] = {"level": 0, "xp": 0.0}
	var allow_sk0_ids: Array = BuildGenerator.allowed_npc_diagrams(c, gd_on, db, sh_elder, tree).map(func(d): return str(d.id))
	assert_false(allow_sk0_ids.has("tu_tuong"), "skill_min gate blocks tu_tuong when tran_phap == 0")
	assert_false(allow_sk0_ids.has("ngu_hanh"), "skill_min gate blocks ngu_hanh when tran_phap == 0")
	c.skills["tran_phap"] = {"level": 5, "xp": 0.0}

	# Gate 5 (loose cultivator): strictly grade <= 1 and 0 special/manual_only.
	c.sect_id = ""
	c.sect_rank = ""
	var allow_loose: Array = BuildGenerator.allowed_npc_diagrams(c, gd_on, db, sh_elder, tree)
	assert_false(allow_loose.is_empty(), "loose cultivator has legal grade <= 1 diagrams")
	for ld in allow_loose:
		assert_true(int((ld as Dictionary).get("grade", 99)) <= 1, "loose diagram %s obeys grade <= 1" % str((ld as Dictionary).id))
		assert_false(forbidden_ids.has(str((ld as Dictionary).id)), "loose diagram %s excludes special/manual_only" % str((ld as Dictionary).id))

	# Gate 3 (Diagrams.can_set reserve_cap = 0.90): high-reserved NPC drops heavy diagrams and stays {} if none fits.
	var c_res := TestFixtures.character({"tho": 80.0, "hoa": 70.0, "kim": 70.0}, 70, 3, 0)
	c_res.is_player = false
	c_res.is_beast = false
	c_res.alive = true
	c_res.skills["tran_phap"] = {"level": 5, "xp": 0.0}
	var pid_res: String = db.add("people", {"alive": true, "is_beast": false, "is_player": false})
	c_res.id = pid_res
	_teach_template(gd_on, db, c_res, "afterimage-sword-canon", 4, true)
	# Stack named reserve items totaling > 0.85 reserved share (under 0.90 cap, blocking heavy reserve_share diagrams).
	_equip_named(gd_on, db, c_res, "earth-dust-veil-robe", 3, "armour")            # ~0.376 ward reserve
	_equip_named(gd_on, db, c_res, "fire-undying-ember-lantern", 3, EquipSlots.EXTRA)   # 0.20 reserve_art
	_equip_named(gd_on, db, c_res, "blade-unbroken-edge-ring", 3, "ring")         # 0.15 reserve_art
	_equip_named(gd_on, db, c_res, "fire-hearth-keeper-pendant", 3, "necklace")   # 0.12 reserve_art
	_equip_named(gd_on, db, c_res, "blade-sword-intent-jade", 3, EquipSlots.EXTRA) # 0.10 reserve_art
	var sh_res := StatSheet.build(c_res, gd_on, db, tree)
	var est_res: float = BuildGenerator.estimate_reserved_share(c_res, gd_on, db, sh_res, tree)
	assert_true(est_res > 0.85, "stacked reserve gear pushes p_reserved > 0.85 (got %.3f)" % est_res)
	var k_res: CombatConstants = CombatConstants.from_game_data(gd_on)
	var eff_res: float = sh_res.total("reserve_eff_pct")
	var allow_res: Array = BuildGenerator.allowed_npc_diagrams(c_res, gd_on, db, sh_res, tree)
	for ad in allow_res:
		var d_res: Dictionary = ad as Dictionary
		assert_true(est_res + Diagrams.reserved(d_res, eff_res) <= k_res.reserve_cap + 1e-6,
			"allowed diagram %s never breaches reserve_cap" % str(d_res.id))
	# Push reserved right to cap 0.90 -> no diagram fits -> select_npc_diagram cleanly returns {}.
	_equip_named(gd_on, db, c_res, "body-stone-marrow-pendant", 3, EquipSlots.EXTRA)   # +0.10 -> hits cap 0.90
	var sh_res2 := StatSheet.build(c_res, gd_on, db, tree)
	assert_true(BuildGenerator.select_npc_diagram(c_res, gd_on, db, sh_res2, tree).is_empty(),
		"when no diagram fits reserve_cap, c.diagram cleanly stays {} (default art line)")

	# Edge case: fit <= fit_min stays {} cleanly (high fit_min fixture).
	var gd_high_fit := _gd_with_diagrams(true, func(files: Dictionary) -> void:
		var cd: Dictionary = (files["crafting_diagrams"] as Dictionary).duplicate(true)
		cd["fit_min"] = 9999.0
		files["crafting_diagrams"] = cd
	)
	assert_true(BuildGenerator.select_npc_diagram(c, gd_high_fit, db, sh_elder, tree).is_empty(),
		"when no allowed diagram beats fit_min, select_npc_diagram cleanly returns {}")

	# 3c. Select & persist c.diagram, verify O(1) Diagrams.panel_payload(), and verify compile_for_info does not scan.
	c.realm_index = 2
	c.stage = 0
	c.level = Ladder.stage_first_level(gd_on, 2, 0)
	c.level_peak = c.level
	c.sect_id = sect_id
	c.sect_rank = "noi_mon"
	var sh_sel := StatSheet.build(c, gd_on, db, tree)
	c.diagram = BuildGenerator.select_npc_diagram(c, gd_on, db, sh_sel, tree)
	assert_false(c.diagram.is_empty(), "eligible NPC with npc_use == true pre-selects a valid c.diagram")
	assert_eq(int(c.diagram.get("level", 0)), 1, "NPC diagram starts at level 1")
	assert_true(bool(c.diagram.get("lay", false)), "NPC diagram sets lay = true")
	db.put("people", c.to_dict())

	var pay: Dictionary = Diagrams.panel_payload(gd_on, c, sh_sel)
	assert_false(pay.is_empty(), "Diagrams.panel_payload returns non-empty payload for persisted c.diagram")
	assert_eq(str((pay.record as Dictionary).id), str(c.diagram.id), "panel_payload resolves persisted diagram in O(1)")
	var prof_err: Array = []
	var prof: FighterProfile = FighterCompiler.compile(c, gd_on, db, sh_sel, [], prof_err, {"for_ranking": true})
	assert_true(prof != null and prof_err.is_empty(), "FighterCompiler compiles NPC cleanly")
	Diagrams.apply_payload(gd_on, prof, pay)
	assert_true(prof.formation_standing, "Diagrams.apply_payload compiles persisted diagram onto FighterProfile")

	# Confirm Diagrams.compile_for_info does NOT scan catalogue when c.diagram == {} even with npc_use == true.
	var c_empty_diag := Character.from_dict(c.to_dict())
	c_empty_diag.diagram = {}
	var prof_no_scan: FighterProfile = FighterCompiler.compile(c_empty_diag, gd_on, db, sh_sel, [], [], {"for_ranking": true})
	var info_no_scan: Dictionary = Diagrams.compile_for_info(gd_on, db, c_empty_diag, prof_no_scan, sh_sel, FightRequest.Situation.FORESEEN, -1, [])
	assert_false(bool(info_no_scan.applied), "compile_for_info never scans catalogue on the fly when c.diagram == {}")

	# 3d. Art-change refresh on on_stage_up (new unlocked ability), try_equip_acquired (weapon swap), & on_breakthrough.
	var rec_su: Dictionary = db.get_record("people", pid)
	rec_su["techniques"][c.main_tech]["layer"] = 3
	rec_su["stage"] = 1
	db.put("people", rec_su)
	var su_res: Dictionary = builds.on_stage_up(pid, "seed_su", 4804, true, 0.0)
	assert_true(bool(su_res.ok), "on_stage_up succeeded")
	var c_after_su := Character.from_dict(db.get_record("people", pid))
	var arts_after_su: Array = BuildGenerator.art_tags_of(c_after_su, gd_on, db, StatSheet.build(c_after_su, gd_on, db, tree)).map(func(a): return str(a.id))
	assert_true(arts_after_su.has("triple-draw"), "on_stage_up raised layer 3 -> 4 unlocking triple-draw")
	assert_false(BuildGenerator._diagram_has_dead_arts(c_after_su.diagram, arts_after_su), "0 dead art.ids after on_stage_up")

	# Weapon swap via try_equip_acquired: replace axe (mountain-cleave) with a higher-grade sword (flying-sword-strike)!
	var items_on := ItemFactory.new(gd_on)
	var swap_rng := RandomNumberGenerator.new()
	swap_rng.seed = RngUtils.stable_hash("b4_swap_sword")
	var sword_item: Dictionary = items_on.artifact(swap_rng, 2, 4, "kim", "phi_kiem")
	sword_item["owner_id"] = pid
	var sword_id: String = db.add("items", sword_item)
	var rec_pre_swap: Dictionary = db.get_record("people", pid)
	var axe_art: String = str(gd_on.file("combat_library").get("bases", {}).get("phu", {}).get("common_art", ""))
	assert_eq(axe_art, "mountain-cleave", "phu weapon base maps to mountain-cleave")
	if not Dictionary(rec_pre_swap.get("diagram", {})).is_empty():
		var pl_pre: Array = Array(rec_pre_swap["diagram"].get("placement", [])).duplicate()
		if not pl_pre.is_empty():
			pl_pre[0] = axe_art
			rec_pre_swap["diagram"]["placement"] = pl_pre
	rec_pre_swap["equipped"] = [axe_id]
	rec_pre_swap["equip_slots"] = {axe_id: "weapon"}
	db.put("people", rec_pre_swap)
	var gd_1slot := _gd_with_diagrams(true, func(files: Dictionary) -> void:
		var art_f: Dictionary = (files["items_artifacts"] as Dictionary).duplicate(true)
		art_f["equip"]["extra_slots_by_realm"] = [0, 0, 0, 0, 0]
		art_f["equip"]["artifact_slot_sense_step"] = 999.0
		files["items_artifacts"] = art_f
	)
	var builds_1slot := BuildGenerator.new(gd_1slot, tree, db)
	var swap_res: Dictionary = builds_1slot.try_equip_acquired(pid, sword_id, {"source": "loot", "g_eval": 0.5, "fit_raw": 0.5})
	assert_true(bool(swap_res.equipped), "try_equip_acquired swapped axe for sword")
	assert_eq(str(swap_res.displaced_id), axe_id, "old axe was displaced")
	var c_after_swap := Character.from_dict(db.get_record("people", pid))
	var arts_after_swap: Array = BuildGenerator.art_tags_of(c_after_swap, gd_1slot, db, StatSheet.build(c_after_swap, gd_1slot, db, tree)).map(func(a): return str(a.id))
	assert_false(arts_after_swap.has(axe_art), "axe common_art is no longer in live arts")
	assert_false(BuildGenerator._diagram_has_dead_arts(c_after_swap.diagram, arts_after_swap), "0 dead art.ids in c.diagram.placement after try_equip_acquired weapon swap")
	if not c_after_swap.diagram.is_empty():
		assert_false(Array(c_after_swap.diagram.get("placement", [])).has(axe_art), "displaced axe art.id purged from c.diagram.placement")

	# Breakthrough refresh: 0 dead art.ids after on_breakthrough.
	var rec_bt: Dictionary = db.get_record("people", pid)
	rec_bt["realm_index"] = 3
	db.put("people", rec_bt)
	var bt_res: Dictionary = builds.on_breakthrough(pid, "seed_bt", 4808, true, 0.0)
	assert_true(bool(bt_res.ok), "on_breakthrough succeeded")
	var c_after_bt := Character.from_dict(db.get_record("people", pid))
	var arts_after_bt: Array = BuildGenerator.art_tags_of(c_after_bt, gd_on, db, StatSheet.build(c_after_bt, gd_on, db, tree)).map(func(a): return str(a.id))
	assert_false(BuildGenerator._diagram_has_dead_arts(c_after_bt.diagram, arts_after_bt), "0 dead art.ids after on_breakthrough")


func test_on_stage_up_native_fast_path_refreshes_diagram_on_ability_unlock() -> void:
	assert_true(NativeDaoDoAllocator.is_available(), "native DaoDoAllocator GDExtension is loaded for fast-path parity test")
	var gd := game_data()
	var tree := TestFixtures.tree()
	var prev_force: bool = BuildGenerator.force_gdscript_allocator

	# Part (a): ability-unlock refresh path AND steady skip/no-refresh path — native fast path vs GDScript fallback twin.
	var make_a := func() -> Dictionary:
		var db_a := WorldDB.new()
		Ties.set_now(db_a, 4800)
		var builds_a := BuildGenerator.new(gd, tree, db_a)
		builds_a.trait_seed = "fast_path_diag"
		var sect_id: String = db_a.add("sects", {"key": "bang_tam", "name": "Băng Tâm Kiếm Phái", "status": "active"})
		# R0 NPC with 1 sword art (phi_kiem -> flying-sword-strike) + L1 non-sword art (flurry-stance):
		# thanh_phong_kiem fit=12 <= fit_min=16, truong_xa fit=6 <= 16, so diagram starts {}.
		var c := TestFixtures.character({"kim": 75.0}, 60, 0, 0)
		c.is_player = false
		c.is_beast = false
		c.alive = true
		c.sect_id = sect_id
		c.sect_rank = "ngoai_mon"
		c.tree_nodes = [tree.npc_start(c.linh_can, gd)]
		c.tree_baseline = tree.baseline
		c.id = db_a.add("people", {"alive": true, "is_beast": false, "is_player": false})
		var tid: String = _teach_template(gd, db_a, c, "afterimage-sword-canon", 1, true)
		assert_false(tid.is_empty(), "taught afterimage-sword-canon")
		_equip_rolled(gd, db_a, c, "phi_kiem", 0, "kim", "weapon")
		var sh0 := StatSheet.build_combat(c, gd, db_a, tree)
		c.diagram = BuildGenerator.select_npc_diagram(c, gd, db_a, sh0, tree)
		assert_true(c.diagram.is_empty(), "L1 with 1 sword art (fit=12 <= fit_min=16) starts on default plain line {}")
		db_a.put("people", c.to_dict())
		return {"db": db_a, "builds": builds_a, "pid": c.id}

	var nat_a: Dictionary = make_a.call()
	var gd_a: Dictionary = make_a.call()

	# Stage-up 0 -> 1 raises technique L1 -> L2, unlocking phantom-sword (2nd sword art -> thanh_phong_kiem fit=22 > 16).
	for pair in [nat_a, gd_a]:
		var r1: Dictionary = (pair.db as WorldDB).get_record("people", str(pair.pid))
		r1["stage"] = 1
		(pair.db as WorldDB).put("people", r1)
	BuildGenerator.force_gdscript_allocator = false
	var res1_nat: Dictionary = (nat_a.builds as BuildGenerator).on_stage_up(str(nat_a.pid), "fast_path_diag", 4804, true, 0.0)
	BuildGenerator.force_gdscript_allocator = true
	var res1_gd: Dictionary = (gd_a.builds as BuildGenerator).on_stage_up(str(gd_a.pid), "fast_path_diag", 4804, true, 0.0)
	BuildGenerator.force_gdscript_allocator = prev_force

	assert_true(bool(res1_nat.ok) and bool(res1_gd.ok), "stage 0->1 on_stage_up succeeded on native & GDScript twins")
	var c1_nat := Character.from_dict((nat_a.db as WorldDB).get_record("people", str(nat_a.pid)))
	var c1_gd := Character.from_dict((gd_a.db as WorldDB).get_record("people", str(gd_a.pid)))
	var arts1: Array = BuildGenerator.art_tags_of(c1_nat, gd, nat_a.db, StatSheet.build_combat(c1_nat, gd, nat_a.db, tree)).map(func(a): return str(a.id))
	assert_true(arts1.has("flurry-stance") and arts1.has("phantom-sword"), "layer 1 -> 2 unlocked phantom-sword")
	assert_eq(str(c1_nat.diagram.get("id", "")), "thanh_phong_kiem", "native fast path detected ability unlock and selected thanh_phong_kiem")
	assert_false(BuildGenerator._diagram_has_dead_arts(c1_nat.diagram, arts1), "0 dead art.ids after fast-path unlock refresh")
	assert_eq(c1_nat.diagram, c1_gd.diagram, "stage 0->1 ability-unlock diagram is bit-identical between native fast path and GDScript fallback")

	# Stage-up 1 -> 2 (layer 2 -> 3, no ability unlocks at L3) stays on fast-path skip branch and preserves valid thanh_phong_kiem.
	for pair in [nat_a, gd_a]:
		var r2: Dictionary = (pair.db as WorldDB).get_record("people", str(pair.pid))
		r2["stage"] = 2
		(pair.db as WorldDB).put("people", r2)
	BuildGenerator.force_gdscript_allocator = false
	var res2_nat: Dictionary = (nat_a.builds as BuildGenerator).on_stage_up(str(nat_a.pid), "fast_path_diag", 4808, true, 0.0)
	BuildGenerator.force_gdscript_allocator = true
	var res2_gd: Dictionary = (gd_a.builds as BuildGenerator).on_stage_up(str(gd_a.pid), "fast_path_diag", 4808, true, 0.0)
	BuildGenerator.force_gdscript_allocator = prev_force

	assert_true(bool(res2_nat.ok) and bool(res2_gd.ok), "stage 1->2 on_stage_up succeeded on native & GDScript twins")
	var c2_nat := Character.from_dict((nat_a.db as WorldDB).get_record("people", str(nat_a.pid)))
	var c2_gd := Character.from_dict((gd_a.db as WorldDB).get_record("people", str(gd_a.pid)))
	var arts2: Array = BuildGenerator.art_tags_of(c2_nat, gd, nat_a.db, StatSheet.build_combat(c2_nat, gd, nat_a.db, tree)).map(func(a): return str(a.id))
	assert_eq(str(c2_nat.diagram.get("id", "")), "thanh_phong_kiem", "diagram preserved cleanly when no new ability unlocks")
	assert_false(BuildGenerator._diagram_has_dead_arts(c2_nat.diagram, arts2), "0 dead art.ids after steady fast-path stage-up")
	assert_eq(c2_nat.diagram, c2_gd.diagram, "stage 1->2 skip-path diagram is bit-identical between native fast path and GDScript fallback")

	# Part (b): Cap 17 (Thú Hồn Hợp Thể, node 6542) allocated during on_stage_up on an R2 NPC with a full 5-art bar
	# and active 5-slot diagram (cuu_cung) drops bonus_slots by -1 -> native fast path MUST refresh diagram with 0 dead
	# arts, Diagrams.can_set(...).ok == true, and bit-identical parity vs force_gdscript_allocator = true twin.
	var make_cap17 := func() -> Dictionary:
		var db_c := WorldDB.new()
		Ties.set_now(db_c, 4800)
		var builds_c := BuildGenerator.new(gd, tree, db_c)
		builds_c.trait_seed = "fast_path_cap17"
		var sect_id: String = db_c.add("sects", {"key": "thien_xu", "name": "Thiên Xu Các", "status": "active"})
		var c := TestFixtures.character({"moc": 85.0, "kim": 75.0}, 60, 2, 0)
		c.is_player = false
		c.is_beast = false
		c.alive = true
		c.sect_id = sect_id
		c.sect_rank = "noi_mon"
		c.archetype = "tan_tu"
		c.skills["tran_phap"] = {"level": 5, "xp": 0.0}
		# Pre-fill R2 mastery budget (1) so track_mastery == false and on_stage_up enters the native fast path.
		c.dao_do_masteries = {"9711": "cap17_budget_filled"}
		c.tree_nodes = [6541]
		c.tree_baseline = tree.baseline
		c.id = db_c.add("people", {"alive": true, "is_beast": false, "is_player": false})
		# Layer 9 is already at R2 cap (3 * 3 = 9), so no technique layer advance / ability unlock occurs on stage-up.
		_teach_template(gd, db_c, c, "afterimage-sword-canon", 9, true)
		_equip_rolled(gd, db_c, c, "phi_kiem", 2, "kim", "weapon")
		var sh0 := StatSheet.build_combat(c, gd, db_c, tree)
		var arts0: Array = BuildGenerator.art_tags_of(c, gd, db_c, sh0).map(func(a): return str(a.id))
		assert_eq(arts0.size(), 5, "Cap 17 fixture starts with full 5-art R2 bar")
		c.diagram = BuildGenerator.select_npc_diagram(c, gd, db_c, sh0, tree)
		assert_eq(str(c.diagram.get("id", "")), "cuu_cung", "Cap 17 fixture starts with active 5-slot cuu_cung diagram")
		db_c.put("people", c.to_dict())
		return {"db": db_c, "builds": builds_c, "pid": c.id}

	var nat_17: Dictionary = make_cap17.call()
	var gd_17: Dictionary = make_cap17.call()
	for pair in [nat_17, gd_17]:
		var rc: Dictionary = (pair.db as WorldDB).get_record("people", str(pair.pid))
		rc["stage"] = 1
		(pair.db as WorldDB).put("people", rc)
	BuildGenerator.force_gdscript_allocator = false
	var res17_nat: Dictionary = (nat_17.builds as BuildGenerator).on_stage_up(str(nat_17.pid), "fast_path_cap17", 4804, true, 0.0)
	BuildGenerator.force_gdscript_allocator = true
	var res17_gd: Dictionary = (gd_17.builds as BuildGenerator).on_stage_up(str(gd_17.pid), "fast_path_cap17", 4804, true, 0.0)
	BuildGenerator.force_gdscript_allocator = prev_force

	assert_true(bool(res17_nat.ok) and bool(res17_gd.ok), "Cap 17 on_stage_up succeeded on native & GDScript twins")
	var c17_nat := Character.from_dict((nat_17.db as WorldDB).get_record("people", str(nat_17.pid)))
	var c17_gd := Character.from_dict((gd_17.db as WorldDB).get_record("people", str(gd_17.pid)))
	assert_true(c17_nat.tree_nodes.has(6542) and c17_nat.has_capability(17),
		"native fast-path on_stage_up allocated node 6542 (Cap 17 Thú Hồn Hợp Thể)")
	assert_true(c17_gd.tree_nodes.has(6542) and c17_gd.has_capability(17),
		"GDScript fallback twin also allocated node 6542 (Cap 17)")
	var sh17_nat := StatSheet.build_combat(c17_nat, gd, nat_17.db, tree)
	var arts17: Array = BuildGenerator.art_tags_of(c17_nat, gd, nat_17.db, sh17_nat).map(func(a): return str(a.id))
	assert_eq(arts17.size(), 4, "Cap 17 bonus_slots = -1 trimmed art bar from 5 -> 4")
	assert_false(c17_nat.diagram.is_empty(), "Cap 17 refresh re-chose a legal <=4-slot diagram")
	assert_true(str(c17_nat.diagram.get("id", "")) != "cuu_cung", "Cap 17 replaced un-settable 5-slot cuu_cung diagram")
	assert_false(BuildGenerator._diagram_has_dead_arts(c17_nat.diagram, arts17), "0 dead art.ids after Cap 17 native fast-path refresh")
	var drec17: Dictionary = Diagrams.record_of(gd, str(c17_nat.diagram.get("id", "")))
	var slot_cnt17: int = BuildGenerator._art_slot_limit(c17_nat, gd, sh17_nat)
	var p_res17: float = BuildGenerator.estimate_reserved_share(c17_nat, gd, nat_17.db, sh17_nat, tree, {}, arts17.size())
	var reserve_cap17: float = float(gd.file("combat_engine").get("K", {}).get("reserve_cap", 0.9))
	var l_eff17: int = Diagrams.level_eff(gd, maxi(1, int(c17_nat.diagram.get("level", 1))), c17_nat.skill_level("tran_phap"), c17_nat.has_capability(15), int(drec17.get("max_level", 99)))
	assert_true(bool(Diagrams.can_set(drec17, slot_cnt17, p_res17, sh17_nat.total("reserve_eff_pct"), reserve_cap17, l_eff17).ok),
		"Diagrams.can_set(...).ok == true after Cap 17 native fast-path refresh")
	assert_eq(c17_nat.diagram, c17_gd.diagram, "Cap 17 diagram refresh is bit-identical between native fast path and GDScript fallback")

	# Part (c): R0 NPC (extra_slots_by_realm[0] = 2, than_hon = 72, stage 0 -> 1) with 4 items (eq_len = 4 <= 7) where
	# 3 spill into EXTRA (1 base weapon + 2 utility items + 1 extra phi_kiem initially unslotted at stage 0 and pulled
	# into used at stage 1 by stage_m = 1.15 -> 82.8 >= 78.75) MUST trigger native fast-path diagram refresh identically
	# to a force_gdscript_allocator = true twin with 0 dead art.ids and Diagrams.can_set(...).ok == true.
	var make_overflow := func() -> Dictionary:
		var db_o := WorldDB.new()
		Ties.set_now(db_o, 4800)
		var builds_o := BuildGenerator.new(gd, tree, db_o)
		builds_o.trait_seed = "fast_path_extra_overflow"
		var sect_id: String = db_o.add("sects", {"key": "bang_tam", "name": "Băng Tâm Kiếm Phái", "status": "active"})
		var c := TestFixtures.character({"kim": 75.0}, 72, 0, 0)
		c.is_player = false
		c.is_beast = false
		c.alive = true
		c.sect_id = sect_id
		c.sect_rank = "ngoai_mon"
		c.level_peak = Ladder.stage_first_level(gd, 0, 1)
		c.tree_nodes = [tree.npc_start(c.linh_can, gd)]
		c.tree_baseline = tree.baseline
		c.id = db_o.add("people", {"alive": true, "is_beast": false, "is_player": false})
		# Layer 3 is already at R0 cap (3 * 1 = 3) with 1 unlocked sword art (bare-winter), so no technique unlock occurs.
		var tid: String = _teach_template(gd, db_o, c, "lone-branch-sword", 3, true)
		assert_false(tid.is_empty(), "taught lone-branch-sword")
		# 4 grade-0 (0 affixes) items: phien in base weapon slot + ky & kinh + phi_kiem spilling into 3 EXTRA slots.
		_equip_rolled(gd, db_o, c, "phien", 0, "kim", "weapon", 0)
		_equip_rolled(gd, db_o, c, "ky", 0, "kim", EquipSlots.EXTRA, 0)
		_equip_rolled(gd, db_o, c, "kinh", 0, "kim", EquipSlots.EXTRA, 0)
		var extra_sword_id: String = _equip_rolled(gd, db_o, c, "phi_kiem", 0, "kim", EquipSlots.EXTRA, 0)
		assert_eq(c.equipped.size(), 4, "overflow fixture has eq_len == 4 <= base_cap(5) + realm_extra(2)")
		var sh0 := StatSheet.build_combat(c, gd, db_o, tree)
		var slots0: Dictionary = EquipSlots.assign(c, gd, db_o, sh0)
		assert_eq(int(slots0.limit), 2, "at stage 0 (than_hon=72, ds=72.0 < 78.75) extra_limit == 2")
		assert_true(Array(slots0.unslotted).has(extra_sword_id), "extra phi_kiem starts unslotted at stage 0")
		var arts0: Array = BuildGenerator.art_tags_of(c, gd, db_o, sh0).map(func(a): return str(a.id))
		assert_false(arts0.has("flying-sword-strike"), "unslotted extra phi_kiem contributes no art at stage 0")
		c.diagram = BuildGenerator.select_npc_diagram(c, gd, db_o, sh0, tree)
		assert_true(c.diagram.is_empty(), "stage 0 with only 1 sword art (bare-winter) starts on default plain line {}")
		db_o.put("people", c.to_dict())
		return {"db": db_o, "builds": builds_o, "pid": c.id, "extra_sword_id": extra_sword_id}

	var nat_ov: Dictionary = make_overflow.call()
	var gd_ov: Dictionary = make_overflow.call()
	for pair in [nat_ov, gd_ov]:
		var ro: Dictionary = (pair.db as WorldDB).get_record("people", str(pair.pid))
		ro["stage"] = 1
		(pair.db as WorldDB).put("people", ro)
	BuildGenerator.force_gdscript_allocator = false
	var res_ov_nat: Dictionary = (nat_ov.builds as BuildGenerator).on_stage_up(str(nat_ov.pid), "fast_path_extra_overflow", 4804, true, 0.0)
	BuildGenerator.force_gdscript_allocator = true
	var res_ov_gd: Dictionary = (gd_ov.builds as BuildGenerator).on_stage_up(str(gd_ov.pid), "fast_path_extra_overflow", 4804, true, 0.0)
	BuildGenerator.force_gdscript_allocator = prev_force

	assert_true(bool(res_ov_nat.ok) and bool(res_ov_gd.ok), "extra-slot overflow on_stage_up succeeded on native & GDScript twins")
	var c_ov_nat := Character.from_dict((nat_ov.db as WorldDB).get_record("people", str(nat_ov.pid)))
	var c_ov_gd := Character.from_dict((gd_ov.db as WorldDB).get_record("people", str(gd_ov.pid)))
	var sh_ov_nat := StatSheet.build_combat(c_ov_nat, gd, nat_ov.db, tree)
	var slots_ov_nat: Dictionary = EquipSlots.assign(c_ov_nat, gd, nat_ov.db, sh_ov_nat)
	assert_eq(int(slots_ov_nat.limit), 3, "at stage 1 (stage_m=1.15, ds=82.8 >= 78.75) extra_limit rises to 3")
	assert_true(Array(slots_ov_nat.extra).has(str(nat_ov.extra_sword_id)), "extra phi_kiem pulled from unslotted into used at stage 1")
	var arts_ov: Array = BuildGenerator.art_tags_of(c_ov_nat, gd, nat_ov.db, sh_ov_nat).map(func(a): return str(a.id))
	assert_true(arts_ov.has("bare-winter") and arts_ov.has("flying-sword-strike"), "stage 1 active arts include both bare-winter and flying-sword-strike")
	assert_eq(str(c_ov_nat.diagram.get("id", "")), "thanh_phong_kiem", "native fast path detected extra-slot overflow unlock and selected thanh_phong_kiem")
	assert_false(BuildGenerator._diagram_has_dead_arts(c_ov_nat.diagram, arts_ov), "0 dead art.ids after extra-slot overflow native fast-path refresh")
	var drec_ov: Dictionary = Diagrams.record_of(gd, str(c_ov_nat.diagram.get("id", "")))
	var slot_cnt_ov: int = BuildGenerator._art_slot_limit(c_ov_nat, gd, sh_ov_nat)
	var p_res_ov: float = BuildGenerator.estimate_reserved_share(c_ov_nat, gd, nat_ov.db, sh_ov_nat, tree, {}, arts_ov.size())
	var reserve_cap_ov: float = float(gd.file("combat_engine").get("K", {}).get("reserve_cap", 0.9))
	var l_eff_ov: int = Diagrams.level_eff(gd, maxi(1, int(c_ov_nat.diagram.get("level", 1))), c_ov_nat.skill_level("tran_phap"), c_ov_nat.has_capability(15), int(drec_ov.get("max_level", 99)))
	assert_true(bool(Diagrams.can_set(drec_ov, slot_cnt_ov, p_res_ov, sh_ov_nat.total("reserve_eff_pct"), reserve_cap_ov, l_eff_ov).ok),
		"Diagrams.can_set(...).ok == true after extra-slot overflow native fast-path refresh")
	assert_eq(c_ov_nat.diagram, c_ov_gd.diagram, "extra-slot overflow diagram refresh is bit-identical between native fast path and GDScript fallback")

	# Part (d): R0 NPC (realm_extra = 2, than_hon = 72, stage 0 -> 1) with negative tie_rows artifact_slots = -2
	# wearing 1 base weapon (phien) + 1 extra phi_kiem (eq_len = 2 <= realm_extra, extra_count = 1): phi_kiem starts
	# unslotted at stage 0 (extra_limit = 0) and moves into used at stage 1 (extra_limit = 1), triggering native
	# fast-path refresh to thanh_phong_kiem with 0 dead art.ids and bit-identical parity vs GDScript fallback twin.
	var make_neg_tie := func() -> Dictionary:
		var db_t := WorldDB.new()
		Ties.set_now(db_t, 4800)
		var builds_t := BuildGenerator.new(gd, tree, db_t)
		builds_t.trait_seed = "fast_path_neg_tie_slots"
		var sect_id: String = db_t.add("sects", {"key": "bang_tam", "name": "Băng Tâm Kiếm Phái", "status": "active"})
		var c := TestFixtures.character({"kim": 75.0}, 72, 0, 0)
		c.is_player = false
		c.is_beast = false
		c.alive = true
		c.sect_id = sect_id
		c.sect_rank = "ngoai_mon"
		c.level_peak = Ladder.stage_first_level(gd, 0, 1)
		c.tree_nodes = [tree.npc_start(c.linh_can, gd)]
		c.tree_baseline = tree.baseline
		c.tie_rows = [{"stat": "artifact_slots", "value": -2}]
		c.id = db_t.add("people", {"alive": true, "is_beast": false, "is_player": false})
		var tid: String = _teach_template(gd, db_t, c, "lone-branch-sword", 3, true)
		assert_false(tid.is_empty(), "taught lone-branch-sword for neg tie_rows fixture")
		_equip_rolled(gd, db_t, c, "phien", 0, "kim", "weapon", 0)
		var extra_sword_id: String = _equip_rolled(gd, db_t, c, "phi_kiem", 0, "kim", EquipSlots.EXTRA, 0)
		assert_eq(c.equipped.size(), 2, "neg tie_rows fixture has eq_len == 2 <= realm_extra(2)")
		var sh0 := StatSheet.build_combat(c, gd, db_t, tree)
		var slots0: Dictionary = EquipSlots.assign(c, gd, db_t, sh0)
		assert_eq(int(slots0.limit), 0, "at stage 0 (realm_extra=2, tie_rows=-2, sense=0) extra_limit == 0")
		assert_true(Array(slots0.unslotted).has(extra_sword_id), "extra phi_kiem starts unslotted at stage 0")
		var arts0: Array = BuildGenerator.art_tags_of(c, gd, db_t, sh0).map(func(a): return str(a.id))
		assert_false(arts0.has("flying-sword-strike"), "unslotted extra phi_kiem contributes no art at stage 0")
		c.diagram = BuildGenerator.select_npc_diagram(c, gd, db_t, sh0, tree)
		assert_true(c.diagram.is_empty(), "stage 0 with only 1 sword art (bare-winter) starts on default plain line {}")
		var rec_d: Dictionary = c.to_dict()
		rec_d["tie_rows"] = [{"stat": "artifact_slots", "value": -2}]
		db_t.put("people", rec_d)
		return {"db": db_t, "builds": builds_t, "pid": c.id, "extra_sword_id": extra_sword_id}

	var nat_nt: Dictionary = make_neg_tie.call()
	var gd_nt: Dictionary = make_neg_tie.call()
	for pair in [nat_nt, gd_nt]:
		var rt: Dictionary = (pair.db as WorldDB).get_record("people", str(pair.pid))
		rt["stage"] = 1
		(pair.db as WorldDB).put("people", rt)
	BuildGenerator.force_gdscript_allocator = false
	var res_nt_nat: Dictionary = (nat_nt.builds as BuildGenerator).on_stage_up(str(nat_nt.pid), "fast_path_neg_tie_slots", 4804, true, 0.0)
	BuildGenerator.force_gdscript_allocator = true
	var res_nt_gd: Dictionary = (gd_nt.builds as BuildGenerator).on_stage_up(str(gd_nt.pid), "fast_path_neg_tie_slots", 4804, true, 0.0)
	BuildGenerator.force_gdscript_allocator = prev_force

	assert_true(bool(res_nt_nat.ok) and bool(res_nt_gd.ok), "neg tie_rows on_stage_up succeeded on native & GDScript twins")
	var c_nt_nat := Character.from_dict((nat_nt.db as WorldDB).get_record("people", str(nat_nt.pid)))
	var c_nt_gd := Character.from_dict((gd_nt.db as WorldDB).get_record("people", str(gd_nt.pid)))
	var sh_nt_nat := StatSheet.build_combat(c_nt_nat, gd, nat_nt.db, tree)
	var slots_nt_nat: Dictionary = EquipSlots.assign(c_nt_nat, gd, nat_nt.db, sh_nt_nat)
	assert_eq(int(slots_nt_nat.limit), 1, "at stage 1 (realm_extra=2, tie_rows=-2, sense=+1) extra_limit rises to 1")
	assert_true(Array(slots_nt_nat.extra).has(str(nat_nt.extra_sword_id)), "extra phi_kiem moves from unslotted to used at stage 1")
	var arts_nt: Array = BuildGenerator.art_tags_of(c_nt_nat, gd, nat_nt.db, sh_nt_nat).map(func(a): return str(a.id))
	assert_true(arts_nt.has("bare-winter") and arts_nt.has("flying-sword-strike"), "stage 1 active arts include both bare-winter and flying-sword-strike")
	assert_eq(str(c_nt_nat.diagram.get("id", "")), "thanh_phong_kiem", "native fast path detected per-record neg tie_rows slot unlock and selected thanh_phong_kiem")
	assert_false(BuildGenerator._diagram_has_dead_arts(c_nt_nat.diagram, arts_nt), "0 dead art.ids after neg tie_rows native fast-path refresh")
	var drec_nt: Dictionary = Diagrams.record_of(gd, str(c_nt_nat.diagram.get("id", "")))
	var slot_cnt_nt: int = BuildGenerator._art_slot_limit(c_nt_nat, gd, sh_nt_nat)
	var p_res_nt: float = BuildGenerator.estimate_reserved_share(c_nt_nat, gd, nat_nt.db, sh_nt_nat, tree, {}, arts_nt.size())
	var reserve_cap_nt: float = float(gd.file("combat_engine").get("K", {}).get("reserve_cap", 0.9))
	var l_eff_nt: int = Diagrams.level_eff(gd, maxi(1, int(c_nt_nat.diagram.get("level", 1))), c_nt_nat.skill_level("tran_phap"), c_nt_nat.has_capability(15), int(drec_nt.get("max_level", 99)))
	assert_true(bool(Diagrams.can_set(drec_nt, slot_cnt_nt, p_res_nt, sh_nt_nat.total("reserve_eff_pct"), reserve_cap_nt, l_eff_nt).ok),
		"Diagrams.can_set(...).ok == true after neg tie_rows native fast-path refresh")
	assert_eq(c_nt_nat.diagram, c_nt_gd.diagram, "neg tie_rows diagram refresh is bit-identical between native fast path and GDScript fallback")


# ================================================================================================
# AC-2: #18 Real-Fight Talisman Pouch, #44 Exclusion, #30 Trade Protection, Clean Refill & 0 Phù Bảo
# ================================================================================================

func test_ac2_talisman_pouch_cohort_live_fight_rating_trade_refill_and_death() -> void:
	var gd := game_data()
	var tree := TestFixtures.tree()
	assert_near(float(gd.world_gen().npc_builds.get("talisman_lower_tier_chance", -1.0)), 0.35, 1e-6,
		"talisman_lower_tier_chance externalized to 0.35")

	# 1. 200-NPC cohort across realms 0..4 spanning talisman_maker/phu_luc >= 1 and non-talisman callings.
	var db := WorldDB.new()
	Ties.set_now(db, 4800)
	var builds := BuildGenerator.new(gd, tree, db)
	builds.trait_seed = "b4_ac2_cohort"
	var items := ItemFactory.new(gd)
	var rng := RandomNumberGenerator.new()
	rng.seed = RngUtils.stable_hash("b4_ac2_200")

	var eligible_count := 0
	var ineligible_count := 0
	var phu_bao_found := 0
	var pha_canh_found := 0
	var req_pattern_found := 0
	var sample_fight_pid := ""
	var sample_bt_pid := ""

	for i in 200:
		var r: int = i % 5
		var pid: String = builds.create_person(rng, {"realm_index": r, "tree_alloc_budget_ms": 0.0, "game_seed": "ac2_seed"})
		var rec: Dictionary = db.get_record("people", pid)
		var c := Character.from_dict(rec)
		if i % 4 == 0 and not BuildGenerator.is_talisman_pouch_eligible(c):
			c.skills["phu_luc"] = {"level": clampi(1 + r * 2, 1, 9), "xp": 0.0}
			BuildGenerator.populate_talisman_pouch(c, gd, db, items, "ac2_seed", true)
			rec["skills"] = c.skills.duplicate(true)
			rec["talisman_pouch"] = Character.normalize_talisman_pouch(c.talisman_pouch)
			db.put("people", rec)

		var is_elig: bool = BuildGenerator.is_talisman_pouch_eligible(c)
		var pouch: Array = Array(rec.get("talisman_pouch", []))
		if is_elig:
			eligible_count += 1
			var expected_max_tpl: int = 1 if r <= 1 else 2
			assert_true(pouch.size() >= 1, "eligible NPC %d (r=%d) has >= 1 pouch template" % [i, r])
			assert_true(pouch.size() <= expected_max_tpl, "eligible NPC %d (r=%d) has <= %d templates" % [i, r, expected_max_tpl])
			for raw_iid in pouch:
				var iid: String = str(raw_iid)
				var it: Dictionary = db.get_record("items", iid)
				assert_false(it.is_empty(), "pouch item %s exists in WorldDB" % iid)
				assert_eq(str(it.get("owner_id", "")), pid, "pouch item owned by NPC")
				assert_eq(str(it.get("kind", "")), "talisman", "pouch item kind is talisman")
				var tid: String = str(it.get("template", ""))
				var tdef: Dictionary = Talismans.def_of(gd, tid)
				if tid == "pha_canh" or str(tdef.get("category", "")) == "breakthrough":
					pha_canh_found += 1
				if bool(tdef.get("requires_pattern", false)):
					req_pattern_found += 1
				if bool(it.get("is_phu_bao", false)):
					phu_bao_found += 1
				assert_true(int(it.get("tier", 99)) <= r, "pouch item tier <= owner realm")
				assert_true(int(it.get("tier", -1)) >= 0, "pouch item tier >= 0")
				assert_true(int(it.get("qty", 0)) >= 1, "pouch item qty >= 1")
				assert_true(int(it.get("qty", 99)) <= 3, "pouch item qty <= 3")
			if sample_fight_pid == "" and r == 2:
				sample_fight_pid = pid
			if sample_bt_pid == "" and r == 1:
				sample_bt_pid = pid
		else:
			ineligible_count += 1
			assert_true(pouch.is_empty(), "non-eligible NPC %d carries empty talisman_pouch" % i)

		for inv_it in db.items_of(pid):
			if bool(inv_it.get("is_phu_bao", false)):
				phu_bao_found += 1

	assert_true(eligible_count >= 50, "cohort exercised >= 50 eligible talisman NPCs across realms 0..4 (got %d)" % eligible_count)
	assert_true(ineligible_count >= 50, "cohort exercised >= 50 ineligible NPCs (got %d)" % ineligible_count)
	assert_eq(phu_bao_found, 0, "0 / 200 procedural NPCs spawn with is_phu_bao == true")
	assert_eq(pha_canh_found, 0, "0 pha_canh breakthrough talismans in NPC pouches")
	assert_eq(req_pattern_found, 0, "0 requires_pattern talismans in NPC pouches")

	# 2. Boundary checks: r == 0 -> tier == 0; phu_luc == 0 on talisman_maker -> qty == 1; phu_luc == 9 -> qty == 3.
	var gd_low100 := _cloned_gd(func(files: Dictionary) -> void:
		var wg: Dictionary = (files["world_generation"] as Dictionary).duplicate(true)
		var nb: Dictionary = (wg["npc_builds"] as Dictionary).duplicate(true)
		nb["talisman_lower_tier_chance"] = 1.0
		wg["npc_builds"] = nb
		files["world_generation"] = wg
	)
	var items_low := ItemFactory.new(gd_low100)
	var c_r0 := TestFixtures.character({"hoa": 70.0}, 55, 0, 0)
	c_r0.is_player = false
	c_r0.alive = true
	c_r0.npc_traits = {"calling": "talisman_maker", "personality": ["calm"], "fate": [], "gained": []}
	c_r0.id = db.add("people", c_r0.to_dict())
	var ids_r0: Array = BuildGenerator.populate_talisman_pouch(c_r0, gd_low100, db, items_low, "bnd_seed", true)
	assert_eq(ids_r0.size(), 1, "r == 0 talisman_maker (phu_luc == 0) gets 1 template")
	var it_r0: Dictionary = db.get_record("items", str(ids_r0[0]))
	assert_eq(int(it_r0.get("tier", -1)), 0, "r == 0 forces pouch_tier == 0 even at lower_tier_chance == 1.0")
	assert_eq(int(it_r0.get("qty", -1)), 1, "phu_luc == 0 on talisman_maker yields pouch_qty == 1")

	var c_lv9 := TestFixtures.character({"hoa": 80.0, "thuy": 70.0}, 70, 3, 0)
	c_lv9.is_player = false
	c_lv9.alive = true
	c_lv9.skills["phu_luc"] = {"level": 9, "xp": 0.0}
	c_lv9.id = db.add("people", c_lv9.to_dict())
	var ids_lv9: Array = BuildGenerator.populate_talisman_pouch(c_lv9, gd, db, items, "bnd_seed", true)
	assert_eq(ids_lv9.size(), 2, "r == 3 phu_luc == 9 gets 2 templates")
	for raw_id in ids_lv9:
		assert_eq(int(db.get_record("items", str(raw_id)).get("qty", -1)), 3, "phu_luc == 9 clamps pouch_qty == 3")

	# 3. Live CombatService fight compiles & fires pouch talismans; #44 RatingService.build_sig & panel bit-identical on mutation.
	var c_f := Character.from_dict(db.get_record("people", sample_fight_pid))
	var hoa_it: Dictionary = items.talisman("hoa_cau", 3, 2)
	hoa_it["owner_id"] = c_f.id
	var hoa_id: String = db.add("items", hoa_it)
	var prep_it: Dictionary = items.talisman("liet_hoa_phu", 2, 2)
	prep_it["owner_id"] = c_f.id
	var prep_id: String = db.add("items", prep_it)
	c_f.talisman_pouch = [hoa_id, prep_id]
	var rec_f: Dictionary = db.get_record("people", c_f.id)
	rec_f["talisman_pouch"] = c_f.talisman_pouch.duplicate()
	db.put("people", rec_f)

	var sh_f := StatSheet.build(c_f, gd, db, tree)
	var live_err: Array = []
	var live_prof: FighterProfile = CombatService.compile_live_fighter(c_f, gd, db, sh_f, {"situation": "foreseen"}, [], live_err)
	assert_true(live_prof != null and live_err.is_empty(), "CombatService.compile_live_fighter compiles pouch cleanly")
	var live_has_tal: bool = false
	for a in live_prof.arts:
		if a.is_talisman and a.talisman_template == "hoa_cau":
			live_has_tal = true
			break
	assert_true(live_has_tal, "live CombatService profile includes NPC pouch slotted combat talisman")

	# Run an actual CombatService fight with low start_qi_share so hoa_cau (guard own_qi_pct <= 50) fires!
	var foe_prof: FighterProfile = FighterCompiler.from_data("typical", 2, gd)
	var req := FightRequest.new()
	req.a = live_prof
	req.b = foe_prof
	req.fight_seed = 20261201
	req.situation = FightRequest.Situation.FORESEEN
	req.log_enabled = true
	req.start_qi_share = 0.25
	var cs := CombatService.new(CombatConstants.from_game_data(gd))
	var fres: FightResult = cs.resolve(req)
	assert_true(fres != null and cs.errors.is_empty(), "live CombatService fight resolved cleanly")
	var a_usages: Variant = fres.talisman_usages.get("A", [])
	var tal_fired: int = 0
	if a_usages is Array:
		for ev in a_usages as Array:
			tal_fired += int((ev as Dictionary).get("fired", 1)) if ev is Dictionary else 1
	elif a_usages is Dictionary:
		for k in (a_usages as Dictionary):
			tal_fired += int((a_usages as Dictionary)[k])
	assert_true(tal_fired > 0, "NPC talisman_pouch talisman actually fired in live CombatService fight (fired=%d)" % tal_fired)

	# #44 RatingService exclusion: build_sig(p) and panel rating MUST be bit-identical when talisman_pouch mutates!
	var rs := RatingService.new(gd, db)
	rs.sheet_fn = builds.sheet_of
	var rec_with_pouch: Dictionary = db.get_record("people", c_f.id).duplicate(true)
	var rec_no_pouch: Dictionary = rec_with_pouch.duplicate(true)
	rec_no_pouch["talisman_pouch"] = []
	assert_eq(rs.build_sig(rec_with_pouch), rs.build_sig(rec_no_pouch),
		"RatingService.build_sig(p) is bit-identical when talisman_pouch mutates")

	var panel_with: Dictionary = rs.run_panel(c_f, sh_f, 12345, 4800, true)
	assert_true(bool(panel_with.get("ok", false)), "RatingService panel with pouch succeeded")
	db.remove(RatingService.TABLE, c_f.id)
	var c_f_empty := Character.from_dict(rec_no_pouch)
	var rec_mut: Dictionary = db.get_record("people", c_f.id)
	rec_mut["talisman_pouch"] = []
	db.put("people", rec_mut)
	var sh_f_empty := StatSheet.build(c_f_empty, gd, db, tree)
	var panel_without: Dictionary = rs.run_panel(c_f_empty, sh_f_empty, 12345, 4800, true)
	assert_true(bool(panel_without.get("ok", false)), "RatingService panel without pouch succeeded")
	assert_eq(float(panel_with.base), float(panel_without.base),
		"#44 RatingService panel base rating is bit-identical with vs without talisman_pouch")
	# Restore pouch for trade & death checks.
	rec_mut["talisman_pouch"] = [hoa_id, prep_id]
	db.put("people", rec_mut)

	# 4. #30 Rule 9 Trade Protection: 0 pouch item IDs in Barter, Direct Trade, or Auction consignment.
	var npc_t: Dictionary = db.get_record("people", c_f.id)
	var raw_barter := {
		"offered": [
			{"id": hoa_id, "item": db.get_record("items", hoa_id)},
			{"id": prep_id, "item": db.get_record("items", prep_id)},
		],
		"locked": [],
	}
	var filtered_barter: Dictionary = Market.filter_npc_barter_offer(npc_t, raw_barter)
	assert_true(Array(filtered_barter.offered).is_empty(), "0 talisman_pouch items in #30 Barter offers")
	var raw_trade := {
		"shown": [db.get_record("items", hoa_id), db.get_record("items", prep_id)],
		"locked": [],
	}
	var filtered_trade: Dictionary = Market.filter_npc_trade_offer(npc_t, raw_trade)
	assert_true(Array(filtered_trade.shown).is_empty(), "0 talisman_pouch items in #30 Direct Trade offers")
	var auction_cands: Array = Market.npc_auction_consignment_candidates(gd, db, npc_t)
	for ac in auction_cands:
		var acid: String = str((ac as Dictionary).get("id", ""))
		assert_false(acid == hoa_id or acid == prep_id, "0 talisman_pouch items in #30 Auction consignment")

	# 5. on_breakthrough clean refill: deletes superseded prior pouch item rows from WorldDB (0 surplus leak).
	var rec_bt: Dictionary = db.get_record("people", sample_bt_pid)
	var prior_pouch: Array = Array(rec_bt.get("talisman_pouch", [])).duplicate()
	assert_false(prior_pouch.is_empty(), "breakthrough fixture starts with populated pouch")
	rec_bt["realm_index"] = 2
	db.put("people", rec_bt)
	var bt_r: Dictionary = builds.on_breakthrough(sample_bt_pid, "ac2_seed", 4808, true, 0.0)
	assert_true(bool(bt_r.ok), "on_breakthrough succeeded")
	for old_id in prior_pouch:
		assert_true(db.get_record("items", str(old_id)).is_empty(),
			"superseded pouch item %s deleted cleanly from WorldDB on breakthrough refill" % str(old_id))
	var new_pouch: Array = Array(db.get_record("people", sample_bt_pid).get("talisman_pouch", []))
	assert_eq(new_pouch.size(), 2, "Core Formation breakthrough refills to 2 talisman templates")
	for nid in new_pouch:
		assert_false(prior_pouch.has(nid), "new pouch IDs are fresh items")
		assert_true(int(db.get_record("items", str(nid)).get("tier", 99)) <= 2, "refilled pouch tier <= new realm 2")

	# 6. items_on_death includes pouch items on death (lootable).
	var killer_id: String = db.add("people", {"name": "Sát Thủ", "alive": true, "is_beast": false, "is_player": false})
	var looted_ids: Array = db.items_on_death(c_f.id, killer_id)
	assert_true(looted_ids.has(hoa_id) and looted_ids.has(prep_id),
		"db.items_on_death includes talisman_pouch items as lootable on death")


# ================================================================================================
# AC-3: #19 Bounded Procedural Companions (80/40), Conserved Upkeep & SAVE_VERSION = 3 Round-Trip
# ================================================================================================

func test_ac3_bounded_procedural_companions_conserved_upkeep_and_save_v3_roundtrip() -> void:
	# 1. Shipped safe off-default & externalized companion constants check.
	var live_gd := game_data()
	var live_nb: Dictionary = live_gd.world_gen().npc_builds
	assert_true(bool(live_nb.get("npc_companions_enabled", false)), "shipped npc_companions_enabled enabled after Story 006 #19 census")
	assert_near(float(live_nb.get("npc_beast_tamer_spawn_chance", 0.0)), 0.25, 1e-6, "npc_beast_tamer_spawn_chance == 0.25")
	assert_near(float(live_nb.get("npc_insect_tamer_spawn_chance", 0.0)), 0.10, 1e-6, "npc_insect_tamer_spawn_chance == 0.10")
	assert_eq(int(live_nb.get("npc_generated_beasts_max", -1)), 80, "npc_generated_beasts_max == 80")
	assert_eq(int(live_nb.get("npc_generated_colonies_max", -1)), 40, "npc_generated_colonies_max == 40")

	# Verify authored living beasts in world_history.json == 21.
	var authored_living_beasts: int = 0
	for b in Array(live_gd.file("world_history").get("beasts", [])):
		if b is Dictionary and bool((b as Dictionary).get("alive", true)):
			authored_living_beasts += 1
	assert_eq(authored_living_beasts, 44, "world_history.json defines 44 living authored beasts (36 bonded + 8 wild)")

	# Helper to build a cap-stress fixture DB with 140 eligible procedural ngu_thu/beast_tamer NPCs,
	# 5 cast beast_tamers, and 15 ineligible procedural NPCs.
	var build_cohort_db := func(_gd_use: GameData) -> Dictionary:
		var db_c := WorldDB.new()
		Ties.set_now(db_c, 4800)
		var place_id: String = db_c.add("places", {"name": "Thử Thành", "kind": "market_town", "type": "town"})
		var candidate_pids: Array = []
		var cast_pids: Array = []
		var inelig_pids: Array = []
		for i in 140:
			var r: int = i % 5
			var c := TestFixtures.character({"moc": 65.0, "hoa": 55.0}, 55, r, 0)
			c.is_player = false
			c.is_beast = false
			c.alive = true
			c.location_id = place_id
			if i % 2 == 0:
				c.skills["ngu_thu"] = {"level": clampi(1 + r, 1, 9), "xp": 0.0}
			else:
				c.npc_traits = {"calling": "beast_tamer", "personality": ["calm"], "fate": [], "gained": []}
			var rec: Dictionary = c.to_dict()
			rec["created_by"] = "worldgen"
			rec["linh_thach"] = 50000.0
			var pid: String = db_c.add("people", rec)
			candidate_pids.append(pid)
		for i in 5:
			var cc := TestFixtures.character({"moc": 70.0}, 60, 2, 0)
			cc.is_player = false
			cc.is_beast = false
			cc.alive = true
			cc.location_id = place_id
			cc.skills["ngu_thu"] = {"level": 4, "xp": 0.0}
			var crec: Dictionary = cc.to_dict()
			crec["created_by"] = "cast"
			crec["cast_key"] = "cast_tamer_%d" % i
			crec["linh_thach"] = 50000.0
			var cpid: String = db_c.add("people", crec)
			cast_pids.append(cpid)
			candidate_pids.append(cpid)
		for i in 15:
			var ic := TestFixtures.character({"kim": 60.0}, 55, 1, 0)
			ic.is_player = false
			ic.is_beast = false
			ic.alive = true
			ic.location_id = place_id
			var irec: Dictionary = ic.to_dict()
			irec["created_by"] = "worldgen"
			irec["linh_thach"] = 50000.0
			var ipid: String = db_c.add("people", irec)
			inelig_pids.append(ipid)
			candidate_pids.append(ipid)
		return {"db": db_c, "pids": candidate_pids, "cast": cast_pids, "inelig": inelig_pids, "place_id": place_id}

	var tree := TestFixtures.tree()

	# 2. npc_companions_enabled == false spawns 0 procedural companions.
	var gd_off := _gd_with_companions(false)
	var f_off: Dictionary = build_cohort_db.call(gd_off)
	var b_off := BuildGenerator.new(gd_off, tree, f_off.db)
	var res_off: Dictionary = b_off.spawn_procedural_companions("comp_seed_1", f_off.pids, false)
	assert_false(bool(res_off.enabled), "flag false reports enabled == false")
	assert_eq(int(res_off.beasts_spawned), 0, "flag false spawns 0 procedural beasts")
	assert_eq(int(res_off.colonies_spawned), 0, "flag false spawns 0 procedural colonies")

	# 3. Edge case: caps == 0 spawns 0 cleanly even with npc_companions_enabled == true.
	var gd_zero := _gd_with_companions(true, 0, 0, 1.0, 1.0)
	var f_zero: Dictionary = build_cohort_db.call(gd_zero)
	var b_zero := BuildGenerator.new(gd_zero, tree, f_zero.db)
	var res_zero: Dictionary = b_zero.spawn_procedural_companions("comp_seed_1", f_zero.pids, false)
	assert_true(bool(res_zero.enabled), "zero-cap reports enabled == true")
	assert_eq(int(res_zero.beasts_spawned), 0, "cap 0 spawns 0 procedural beasts")
	assert_eq(int(res_zero.colonies_spawned), 0, "cap 0 spawns 0 procedural colonies")

	# 4. Cap-stress fixture: npc_companions_enabled == true with 1.0 rates & 80/40 caps stops cleanly at 80 / 40.
	var gd_cap := _gd_with_companions(true, 80, 40, 1.0, 1.0)
	var f_cap: Dictionary = build_cohort_db.call(gd_cap)
	var db_cap: WorldDB = f_cap.db
	var b_cap := BuildGenerator.new(gd_cap, tree, db_cap)
	var res_cap: Dictionary = b_cap.spawn_procedural_companions("comp_seed_cap", f_cap.pids, false)
	assert_eq(int(res_cap.beasts_spawned), 80, "cap-stress stops strictly at npc_generated_beasts_max == 80")
	assert_eq(int(res_cap.colonies_spawned), 40, "cap-stress stops strictly at npc_generated_colonies_max == 40")

	# Verify invariants on every spawned beast & colony, and 0 on cast / ineligible NPCs.
	for cpid in f_cap.cast:
		var crec: Dictionary = db_cap.get_record("people", str(cpid))
		assert_true(Array(crec.get("beasts", [])).is_empty(), "cast member never gets procedural beast")
		assert_true(Array(crec.get("insect_colonies", [])).is_empty(), "cast member never gets procedural colony")
	for ipid in f_cap.inelig:
		var irec: Dictionary = db_cap.get_record("people", str(ipid))
		assert_true(Array(irec.get("beasts", [])).is_empty(), "ineligible NPC never gets procedural beast")
		assert_true(Array(irec.get("insect_colonies", [])).is_empty(), "ineligible NPC never gets procedural colony")

	for bid in Array(res_cap.beast_ids):
		var brec: Dictionary = db_cap.get_record("people", str(bid))
		assert_true(bool(brec.get("is_beast", false)), "spawned beast has is_beast == true")
		assert_true(brec.has("tags") and not Array(brec.get("tags", [])).is_empty(), "spawned beast writes canonical tags")
		assert_false(brec.has("beast_tags"), "spawned beast never writes deprecated beast_tags")
		assert_true(str(brec.get("family_id", "")) != "", "spawned beast has valid v2 family_id")
		var orec: Dictionary = db_cap.get_record("people", str(brec.get("owner_id", "")))
		assert_true(int(brec.get("realm_index", 99)) <= int(orec.get("realm_index", -1)),
			"spawned beast realm_index <= owner.realm_index")

	for cid in Array(res_cap.colony_owners):
		var orec: Dictionary = db_cap.get_record("people", str(cid))
		var cols: Array = Array(orec.get("insect_colonies", []))
		assert_eq(cols.size(), 1, "colony owner holds 1 starter colony")
		var col: Dictionary = cols[0] as Dictionary
		assert_true(int(col.get("tier", 99)) <= mini(1, int(orec.get("realm_index", 0))),
			"spawned colony tier <= min(1, owner.realm_index)")

	# Determinism: realistic 0.25 / 0.10 rates reproduce identical results across two fresh DBs.
	var gd_real := _gd_with_companions(true, 80, 40, 0.25, 0.10)
	var f_r1: Dictionary = build_cohort_db.call(gd_real)
	var f_r2: Dictionary = build_cohort_db.call(gd_real)
	var res_r1: Dictionary = BuildGenerator.new(gd_real, tree, f_r1.db).spawn_procedural_companions("det_seed", f_r1.pids, false)
	var res_r2: Dictionary = BuildGenerator.new(gd_real, tree, f_r2.db).spawn_procedural_companions("det_seed", f_r2.pids, false)
	assert_eq(int(res_r1.beasts_spawned), int(res_r2.beasts_spawned), "deterministic procedural beast count")
	assert_eq(int(res_r1.colonies_spawned), int(res_r2.colonies_spawned), "deterministic procedural colony count")
	assert_true(int(res_r1.beasts_spawned) <= 80, "realistic rate obeys <= 80 beasts")
	assert_true(int(res_r1.colonies_spawned) <= 40, "realistic rate obeys <= 40 colonies")
	assert_true(int(res_r1.beasts_spawned) > 0, "realistic 0.25 rate spawns > 0 beasts in 140-tamer cohort")
	assert_true(int(res_r1.colonies_spawned) > 0, "realistic 0.10 rate spawns > 0 colonies in 140-tamer cohort")

	# 5. Conserved seasonal upkeep via BeastKeeper.npc_season() & WorldTicker (Formula H |gap| < 1e-6).
	var money := MoneyLedger.new(db_cap)
	for p in db_cap.all("people"):
		var pd: Dictionary = p as Dictionary
		if not bool(pd.get("is_beast", false)):
			var lt: float = float(pd.get("linh_thach", 0.0))
			pd["linh_thach"] = 0.0
			db_cap.put("people", pd)
			if lt > 0.0:
				money.mint("npc:%s" % str(pd.id), lt, "test_open")
	money.open_season()
	var upkeep_burnt: float = BeastKeeper.npc_season(gd_cap, db_cap, money)
	assert_true(upkeep_burnt > 0.0, "BeastKeeper.npc_season burns conserved upkeep for procedural beasts & colonies (burnt=%.2f)" % upkeep_burnt)
	var sc: Dictionary = money.season_check()
	assert_true(absf(float(sc.get("gap", 999.0))) < 1e-6,
		"Formula H |MoneyLedger.season_check().gap| < 1e-6 after BeastKeeper.npc_season with 80 beasts & 40 colonies")

	# Also run WorldTicker.tick() season step on the companion-populated DB to verify end-to-end Formula H conservation.
	db_cap.add("world", {"id": "w_meta", "seed": "comp_tick_seed"})
	var ticker := WorldTicker.new(gd_cap, db_cap, b_cap)
	var tick_rng := RandomNumberGenerator.new()
	tick_rng.seed = RngUtils.stable_hash("b4_tick_rng")
	money.open_season()
	ticker.tick(tick_rng, 1200, 1)
	var sc_tick: Dictionary = money.season_check()
	assert_true(absf(float(sc_tick.get("gap", 999.0))) < 1e-6,
		"WorldTicker.tick() preserves Formula H |MoneyLedger.season_check().gap| < 1e-6 with procedural beasts & colonies")

	# 6. SAVE_VERSION = 3 round-trip of diagram, talisman_pouch, beasts, and insect_colonies.
	assert_eq(GameSession.SAVE_VERSION, 3, "SAVE_VERSION == 3")
	var sample_owner_id: String = str(res_cap.colony_owners[0])
	var owner_rec: Dictionary = db_cap.get_record("people", sample_owner_id)
	var c_save := Character.from_dict(owner_rec)
	c_save.diagram = {"id": "truong_xa", "level": 1, "placement": ["sword-slash", "", "", ""], "lay": true}
	var itf := ItemFactory.new(gd_cap)
	var tal_rec: Dictionary = itf.talisman("kim_cuong", 2, c_save.realm_index)
	tal_rec["owner_id"] = c_save.id
	var tal_iid: String = db_cap.add("items", tal_rec)
	c_save.talisman_pouch = [tal_iid]
	assert_false(c_save.beasts.is_empty(), "round-trip owner carries >= 1 procedural beast")
	assert_false(c_save.insect_colonies.is_empty(), "round-trip owner carries >= 1 procedural insect colony")

	# Character JSON serialize -> validate_dict -> from_dict round-trip.
	var serialized: String = JSON.stringify(c_save.to_dict())
	var parsed: Dictionary = JSON.parse_string(serialized) as Dictionary
	var val_err: String = Character.validate_dict(parsed)
	assert_eq(val_err, "", "Character.validate_dict accepts SAVE_VERSION=3 diagram + talisman_pouch + beasts + insect_colonies")
	var c_loaded := Character.from_dict(parsed)
	assert_eq(c_loaded.diagram, c_save.diagram, "diagram survives SAVE_VERSION=3 JSON round-trip identically")
	assert_eq(c_loaded.talisman_pouch, c_save.talisman_pouch, "talisman_pouch survives SAVE_VERSION=3 JSON round-trip identically")
	assert_eq(c_loaded.beasts, c_save.beasts, "beasts survives SAVE_VERSION=3 JSON round-trip identically")
	assert_eq(c_loaded.insect_colonies, c_save.insect_colonies, "insect_colonies survives SAVE_VERSION=3 JSON round-trip identically")

	# WorldDB snapshot round-trip preserving all 4 fields on the persisted person record.
	db_cap.put("people", c_save.to_dict())
	var db_json: String = JSON.stringify(db_cap.to_dict())
	var db_reloaded := WorldDB.from_dict(JSON.parse_string(db_json) as Dictionary)
	var rec_reloaded: Dictionary = db_reloaded.get_record("people", sample_owner_id)
	assert_eq(Dictionary(rec_reloaded.get("diagram", {})), c_save.diagram, "WorldDB round-trip preserves diagram")
	assert_eq(Array(rec_reloaded.get("talisman_pouch", [])), c_save.talisman_pouch, "WorldDB round-trip preserves talisman_pouch")
	assert_eq(Array(rec_reloaded.get("beasts", [])), c_save.beasts, "WorldDB round-trip preserves beasts")
	assert_eq(Array(rec_reloaded.get("insect_colonies", [])), c_save.insect_colonies, "WorldDB round-trip preserves insect_colonies")
