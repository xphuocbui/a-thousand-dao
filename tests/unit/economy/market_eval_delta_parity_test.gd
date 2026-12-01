extends DaoTestSuite
## Parity tests for Tier 1 Item 3 Phases 1 & 3:
## - 50 real NPC x item swaps across R0-R4 (including named set completion/breaking, natal item displacement,
##   extra-slot overflow, Cap #2/#3/#4, Hundred Refinements `sheet_from`, and combat diagram re-placement)
##   comparing `FighterCompiler.build_swap_baseline` + `character_build_file_with_item_swap` and
##   `MarketEval.eval_mirror_duels()` against full `Character.from_dict` + `StatSheet.build` +
##   `FighterCompiler.character_build_file` + `FighterCompiler.from_build_file`.
## - `StatSheet.build_combat()` parity vs `StatSheet.build()`.
## - `CombatConstants.from_game_data()` weak cache & invalidation.
## - `RatingLadder.rung_profile()` shallow-clone parity vs full `FighterProfileLoader.from_sim_build()`.
## - `MarketAuctions.compile_mirror_pair()` Clone A reuse & parity.

const _MarketEval := preload("res://src/gameplay/economy/market_eval.gd")
const _MarketAuctions := preload("res://src/gameplay/economy/market_auctions.gd")

const HUNDRED_REFINEMENTS := 9012


static var _gd_rankings_on_cache: GameData = null


static func _make_gd_rankings_on() -> GameData:
	if _gd_rankings_on_cache != null:
		return _gd_rankings_on_cache
	var base := game_data()
	var files_copy: Dictionary = base.registry.files().duplicate()
	var rk: Dictionary = base.file("combat_rankings").duplicate(true)
	rk["enabled"] = true
	files_copy["combat_rankings"] = rk
	var gd := GameData.new()
	gd.setup(DataRegistry.from_files(files_copy))
	_gd_rankings_on_cache = gd
	return gd


static func _sum_modifiers_by_bucket(mods: Array) -> Dictionary:
	var out: Dictionary = {}
	for raw in mods:
		if not (raw is Dictionary):
			continue
		var m: Dictionary = raw as Dictionary
		var key: String = str(m.get("key", ""))
		var sc: Array = Array(m.get("scope", []))
		var bk: String = key if sc.is_empty() else StatSheet.scope_key(key, sc)
		out[bk] = float(out.get(bk, 0.0)) + float(m.get("value", 0.0))
	return out


func _assert_build_file_parity(got: Dictionary, ref: Dictionary, label: String) -> void:
	assert_eq(str(got.get("name", "")), str(ref.get("name", "")), "%s: name" % label)
	assert_eq(int(got.get("realm", -1)), int(ref.get("realm", -1)), "%s: realm" % label)
	assert_near(float(got.get("n_body", 0.0)), float(ref.get("n_body", 0.0)), 1e-12, "%s: n_body" % label)
	assert_near(float(got.get("n_qi", 0.0)), float(ref.get("n_qi", 0.0)), 1e-12, "%s: n_qi" % label)
	assert_near(float(got.get("stage_mult", 0.0)), float(ref.get("stage_mult", 0.0)), 1e-12, "%s: stage_mult" % label)

	var gl: Array = Array(got.get("layers", []))
	var rl: Array = Array(ref.get("layers", []))
	assert_eq(gl.size(), rl.size(), "%s: layers size" % label)
	for i in mini(gl.size(), rl.size()):
		assert_near(float(gl[i]), float(rl[i]), 1e-12, "%s: layers[%d]" % [label, i])

	var gw: Dictionary = got.get("ward", {}) as Dictionary
	var rw: Dictionary = ref.get("ward", {}) as Dictionary
	assert_near(float(gw.get("ws_base", 0.0)), float(rw.get("ws_base", 0.0)), 1e-12, "%s: ward.ws_base" % label)
	assert_near(float(gw.get("we", 0.0)), float(rw.get("we", 0.0)), 1e-12, "%s: ward.we" % label)
	assert_near(float(gw.get("block", 0.0)), float(rw.get("block", 0.0)), 1e-12, "%s: ward.block" % label)
	var gwl: Array = Array(gw.get("layers", []))
	var rwl: Array = Array(rw.get("layers", []))
	assert_eq(gwl.size(), rwl.size(), "%s: ward.layers size" % label)
	for i in mini(gwl.size(), rwl.size()):
		assert_near(float(gwl[i]), float(rwl[i]), 1e-12, "%s: ward.layers[%d]" % [label, i])

	var gb: Dictionary = got.get("body", {}) as Dictionary
	var rb: Dictionary = ref.get("body", {}) as Dictionary
	assert_eq(gb.is_empty(), rb.is_empty(), "%s: body presence" % label)
	if not rb.is_empty():
		assert_near(float(gb.get("block", 0.0)), float(rb.get("block", 0.0)), 1e-12, "%s: body.block" % label)
		var gbl: Array = Array(gb.get("layers", []))
		var rbl: Array = Array(rb.get("layers", []))
		for i in mini(gbl.size(), rbl.size()):
			assert_near(float(gbl[i]), float(rbl[i]), 1e-12, "%s: body.layers[%d]" % [label, i])

	assert_eq(Array(got.get("items", [])), Array(ref.get("items", [])), "%s: items" % label)
	assert_eq(Array(got.get("arts", [])), Array(ref.get("arts", [])), "%s: arts" % label)
	assert_eq(Array(got.get("wards", [])), Array(ref.get("wards", [])), "%s: wards" % label)
	assert_eq(Dictionary(got.get("purity", {})), Dictionary(ref.get("purity", {})), "%s: purity" % label)
	assert_eq(Array(got.get("tree_effects", [])), Array(ref.get("tree_effects", [])), "%s: tree_effects" % label)
	assert_eq(Dictionary(got.get("counts", {})), Dictionary(ref.get("counts", {})), "%s: counts" % label)
	assert_eq(int(got.get("bonus_slots", 0)), int(ref.get("bonus_slots", 0)), "%s: bonus_slots" % label)

	var gmods: Dictionary = _sum_modifiers_by_bucket(Array(got.get("modifiers", [])))
	var rmods: Dictionary = _sum_modifiers_by_bucket(Array(ref.get("modifiers", [])))
	for bk in rmods:
		assert_near(float(gmods.get(bk, 0.0)), float(rmods[bk]), 1e-12, "%s: mod[%s]" % [label, str(bk)])
	for bk in gmods:
		assert_near(float(gmods[bk]), float(rmods.get(bk, 0.0)), 1e-12, "%s: mod_extra[%s]" % [label, str(bk)])

	var gdiag: Dictionary = got.get("diagram", {}) as Dictionary
	var rdiag: Dictionary = ref.get("diagram", {}) as Dictionary
	assert_eq(gdiag.is_empty(), rdiag.is_empty(), "%s: diagram presence" % label)
	if not rdiag.is_empty():
		assert_eq(str((gdiag.get("record", {}) as Dictionary).get("id", "")),
			str((rdiag.get("record", {}) as Dictionary).get("id", "")), "%s: diagram id" % label)
		assert_eq(int(gdiag.get("slots", 0)), int(rdiag.get("slots", 0)), "%s: diagram slots" % label)
		assert_near(float(gdiag.get("s", 0.0)), float(rdiag.get("s", 0.0)), 1e-12, "%s: diagram s" % label)
		assert_near(float(gdiag.get("eff", 0.0)), float(rdiag.get("eff", 0.0)), 1e-12, "%s: diagram eff" % label)


static func _run_ref_mirror_duels(
	gd: GameData,
	db: WorldDB,
	tree: DaoDoTree,
	npc: Dictionary,
	item_id: String,
	target_slot: String,
	displaced_id: String,
	game_seed: int
) -> Dictionary:
	var clone_a := Character.from_dict(npc)
	var clone_b := Character.from_dict(npc)
	if displaced_id != "":
		clone_b.equipped.erase(displaced_id)
		clone_b.equip_slots.erase(displaced_id)
	if not clone_b.equipped.has(item_id):
		clone_b.equipped.append(item_id)
	if target_slot != "":
		clone_b.equip_slots[item_id] = target_slot

	var sh_a := StatSheet.build(clone_a, gd, db, tree)
	var sh_b := StatSheet.build(clone_b, gd, db, tree)
	var build_a: Dictionary = FighterCompiler.character_build_file(clone_a, gd, db, sh_a, [], {"for_ranking": true})
	var pay_a: Dictionary = Diagrams.panel_payload(gd, clone_a, sh_a)
	if not pay_a.is_empty():
		build_a["diagram"] = pay_a
	var build_b: Dictionary = FighterCompiler.character_build_file(clone_b, gd, db, sh_b, [], {"for_ranking": true})
	var pay_b: Dictionary = Diagrams.panel_payload(gd, clone_b, sh_b)
	if not pay_b.is_empty():
		build_b["diagram"] = pay_b

	var errs_a: Array = []
	var errs_b: Array = []
	var prof_a: FighterProfile = FighterCompiler.from_build_file(build_a, gd, [], errs_a)
	var prof_b: FighterProfile = FighterCompiler.from_build_file(build_b, gd, [], errs_b)
	if prof_a == null or prof_b == null:
		push_error("ref compile failed for %s + %s: a=%s b=%s" % [str(npc.id), item_id, str(errs_a), str(errs_b)])
		return {}
	var k := CombatConstants.from_game_data(gd)
	var n_mirror: int = 6
	var npc_id: String = str(npc.id)
	var wins_a: int = 0
	var wins_b: int = 0
	var hp_sum: float = 0.0
	for duel_idx in range(n_mirror):
		var fseed: int = RngUtils.stable_hash("mkt_eval:%d:%s:%s:%d" % [game_seed, npc_id, item_id, duel_idx])
		var swap_sides: bool = (duel_idx % 2 == 1)
		var res: FightResult = FightBackend.run(
			prof_b if swap_sides else prof_a,
			prof_a if swap_sides else prof_b,
			k, fseed, Fight.Order.COIN, {}, false
		)
		var end_a: FighterEnd = res.b_end if swap_sides else res.a_end
		var end_b: FighterEnd = res.a_end if swap_sides else res.b_end
		if swap_sides:
			if res.winner == FightResult.Winner.A:
				wins_b += 1
			elif res.winner == FightResult.Winner.B:
				wins_a += 1
		else:
			if res.winner == FightResult.Winner.B:
				wins_b += 1
			elif res.winner == FightResult.Winner.A:
				wins_a += 1
		hp_sum += clampf(end_b.health / maxf(1.0, end_b.health_max), 0.0, 1.0) \
			- clampf(end_a.health / maxf(1.0, end_a.health_max), 0.0, 1.0)
	var mean_hp: float = hp_sum / float(n_mirror)
	var g_eval: float = clampf(float(wins_b - wins_a) / float(n_mirror) + 0.25 * mean_hp, -1.0, 1.0)
	return {
		"build_a": build_a,
		"build_b": build_b,
		"g_eval": g_eval,
		"wins_a": wins_a,
		"wins_b": wins_b,
		"draws": maxi(0, n_mirror - wins_a - wins_b),
		"mean_hp_margin": mean_hp,
	}


func test_50_npc_item_swaps_delta_compile_and_mirror_duels_parity() -> void:
	_MarketEval.clear_baseline_cache()
	var gd: GameData = _make_gd_rankings_on()
	var tree: DaoDoTree = DaoDoTree.load_map(gd)
	var db := WorldDB.new()
	var gen := BuildGenerator.new(gd, tree, db)
	var fac := ItemFactory.new(gd)
	var rgen := rng(20261201)

	# Pick two distinct real 2+ piece sets from items_sets.json (one for set completion, one for set breaking).
	var sets_arr: Array = Array(gd.file("items_sets").get("sets", []))
	var set_pairs: Array = []
	for raw_s in sets_arr:
		if raw_s is Dictionary:
			var pcs: Array = Array((raw_s as Dictionary).get("pieces", []))
			if pcs.size() >= 2:
				set_pairs.append([str(pcs[0]), str(pcs[1])])
			if set_pairs.size() >= 2:
				break
	assert_true(set_pairs.size() >= 2, "at least two real item sets exist in items_sets.json")
	var set1_a: String = str(set_pairs[0][0])
	var set1_b: String = str(set_pairs[0][1])
	var set2_a: String = str(set_pairs[1][0])
	var set2_b: String = str(set_pairs[1][1])

	# Pick a real diagram from crafting_diagrams.json for diagram re-placement cases.
	var diag_id: String = str(Diagrams.cfg(gd).get("starter", ""))
	if diag_id == "":
		var diags: Array = Array(Diagrams.cfg(gd).get("diagrams", []))
		if not diags.is_empty():
			diag_id = str((diags[0] as Dictionary).get("id", ""))
	assert_true(diag_id != "", "real diagram exists in crafting_diagrams.json")

	var archetypes := ["kiem_tu", "the_tu", "kiem_tu", "the_tu", "kiem_tu", "the_tu", "kiem_tu", "the_tu", "kiem_tu", "the_tu"]
	var npcs: Array = []
	for idx in range(10):
		var realm: int = int(idx / 2)
		var pid: String = gen.create_person(rgen, {
			"realm_index": realm,
			"stage": idx % 4,
			"archetype": archetypes[idx],
		})
		var npc: Dictionary = db.get_record("people", pid)
		# Inject edge cases onto dedicated NPCs across realms:
		if idx == 2:
			# Named set #1 piece A equipped -> candidate piece B will complete the set.
			var sp_a: Dictionary = fac.named_artifact(set1_a, realm, db)
			assert_false(sp_a.is_empty(), "named set1 piece A created")
			sp_a["owner_id"] = pid
			var sp_a_id: String = db.add("items", sp_a)
			var eq2: Array = Array(npc.get("equipped", [])).duplicate()
			eq2.append(sp_a_id)
			npc["equipped"] = eq2
			db.put("people", npc)
		elif idx == 4:
			# Natal item attunement + Cap #3 + natal item displacement.
			var eq4: Array = Array(npc.get("equipped", []))
			if not eq4.is_empty():
				npc["natal_item_id"] = str(eq4[0])
				npc["natal_seasons"] = 16
				npc["natal_paused"] = false
				var caps4: Array = Array(npc.get("capabilities", [])).duplicate()
				if not caps4.has(3):
					caps4.append(3)
				npc["capabilities"] = caps4
				db.put("people", npc)
		elif idx == 5:
			# Extra-slot overflow + Cap #2 + Cap #4.
			var caps5: Array = Array(npc.get("capabilities", [])).duplicate()
			for cid in [2, 4]:
				if not caps5.has(cid):
					caps5.append(cid)
			npc["capabilities"] = caps5
			var eq5: Array = Array(npc.get("equipped", [])).duplicate()
			for _k in range(6):
				var extra_it: Dictionary = fac.artifact(rgen, realm, 1, "hoa")
				extra_it["owner_id"] = pid
				eq5.append(db.add("items", extra_it))
			npc["equipped"] = eq5
			db.put("people", npc)
		elif idx == 6:
			# Active combat diagram set -> tests Diagrams.panel_payload re-placement on swap.
			var sk6: Dictionary = Dictionary(npc.get("skills", {})).duplicate(true)
			sk6["tran_phap"] = {"level": 4, "xp": 0.0}
			npc["skills"] = sk6
			npc["diagram"] = {"id": diag_id, "level": 2, "placement": [], "lay": true}
			db.put("people", npc)
		elif idx == 7:
			# Hundred Refinements (sheet_from) keystone + artifact_power_pct swap!
			var tn7: Array = Array(npc.get("tree_nodes", [])).duplicate()
			if not tn7.has(HUNDRED_REFINEMENTS):
				tn7.append(HUNDRED_REFINEMENTS)
			npc["tree_nodes"] = tn7
			db.put("people", npc)
		elif idx == 8:
			# Named set #2 already completed (both pieces worn) -> displacing breaks set!
			var sp1: Dictionary = fac.named_artifact(set2_a, realm, db)
			var sp2: Dictionary = fac.named_artifact(set2_b, realm, db)
			assert_false(sp1.is_empty(), "named set2 piece A created")
			assert_false(sp2.is_empty(), "named set2 piece B created")
			sp1["owner_id"] = pid
			sp2["owner_id"] = pid
			var eq8: Array = Array(npc.get("equipped", [])).duplicate()
			eq8.append(db.add("items", sp1))
			eq8.append(db.add("items", sp2))
			npc["equipped"] = eq8
			db.put("people", npc)
		npcs.append(db.get_record("people", pid))

	var swap_count: int = 0
	var game_seed: int = 777123
	for n_idx in range(npcs.size()):
		var npc: Dictionary = npcs[n_idx] as Dictionary
		var realm: int = int(npc.get("realm_index", 0))
		var baseline: Dictionary = FighterCompiler.build_swap_baseline(
			npc, gd, db, tree, {"for_ranking": true, "include_diagram": true}
		)

		# Build 5 candidate items per NPC (total 50 swaps).
		var cands: Array = []   # [{item, target_slot, displaced_id, tag}]
		var eq_ids: Array = Array(npc.get("equipped", []))
		for c_idx in range(5):
			var it_dict: Dictionary
			var t_slot: String = ""
			var disp_id: String = ""
			var tag: String = "r%d_n%d_c%d" % [realm, n_idx, c_idx]
			if n_idx == 2 and c_idx == 0:
				# Set completion!
				it_dict = fac.named_artifact(set1_b, realm, db)
				assert_false(it_dict.is_empty(), "named set1 piece B created")
				t_slot = EquipSlots.EXTRA
				tag += "_set_complete"
			elif n_idx == 4 and c_idx == 0 and not eq_ids.is_empty():
				# Natal item displacement!
				it_dict = fac.artifact(rgen, realm, 2, "kim")
				disp_id = str(npc.get("natal_item_id", eq_ids[0]))
				tag += "_natal_displace"
			elif n_idx == 7 and c_idx == 0:
				# Explicit artifact_power_pct affix to exercise Hundred Refinements sheet_from!
				it_dict = fac.artifact(rgen, realm, 2, "hoa")
				var affs: Array = Array(it_dict.get("affixes", [])).duplicate(true)
				affs.append({"id": "test_ap", "word": "", "stat": "artifact_power_pct", "value": 25.0})
				it_dict["affixes"] = affs
				if not eq_ids.is_empty():
					disp_id = str(eq_ids[0])
				tag += "_sheet_from"
			elif n_idx == 8 and c_idx == 0 and eq_ids.size() >= 2:
				# Set breaking by displacing the second set piece!
				it_dict = fac.artifact(rgen, realm, 2, "hoa")
				disp_id = str(eq_ids[eq_ids.size() - 1])
				tag += "_set_break"
			else:
				var els := ["hoa", "kim", "thuy", "moc", "tho", ""]
				it_dict = fac.artifact(rgen, realm, c_idx % 3, els[(n_idx + c_idx) % els.size()])
				if c_idx % 2 == 1 and not eq_ids.is_empty():
					disp_id = str(eq_ids[c_idx % eq_ids.size()])
				elif c_idx == 4:
					t_slot = EquipSlots.EXTRA
			it_dict["owner_id"] = "market_test"
			var iid: String = db.add("items", it_dict)
			cands.append({
				"item": db.get_record("items", iid),
				"target_slot": t_slot,
				"displaced_id": disp_id,
				"tag": tag,
			})

		for cand in cands:
			var item: Dictionary = cand.item as Dictionary
			var item_id: String = str(item.id)
			var t_slot: String = str(cand.target_slot)
			var disp_id: String = str(cand.displaced_id)
			var tag: String = str(cand.tag)

			var ref: Dictionary = _run_ref_mirror_duels(gd, db, tree, npc, item_id, t_slot, disp_id, game_seed)
			var got_b: Dictionary = FighterCompiler.character_build_file_with_item_swap(
				baseline, item_id, t_slot, disp_id, {"for_ranking": true, "include_diagram": true}
			)
			if swap_count % 5 == 0:
				_assert_build_file_parity(baseline.build_a as Dictionary, ref.build_a as Dictionary, tag + "_A")
			_assert_build_file_parity(got_b, ref.build_b as Dictionary, tag + "_B")

			var got_duels: Dictionary = _MarketEval.eval_mirror_duels(
				gd, db, npc, item, game_seed, t_slot, disp_id, gen, 0.5, false
			)
			assert_false(bool(got_duels.get("used_proxy", true)), "%s: ran real mirror duels" % tag)
			assert_eq(int(got_duels.wins_a), int(ref.wins_a), "%s: wins_a exact" % tag)
			assert_eq(int(got_duels.wins_b), int(ref.wins_b), "%s: wins_b exact" % tag)
			assert_eq(int(got_duels.draws), int(ref.draws), "%s: draws exact" % tag)
			assert_near(float(got_duels.mean_hp_margin), float(ref.mean_hp_margin), 1e-12, "%s: mean_hp_margin" % tag)
			assert_near(float(got_duels.g_eval), float(ref.g_eval), 1e-12, "%s: g_eval" % tag)
			swap_count += 1

	assert_eq(swap_count, 50, "verified all 50 NPC x item swaps")


func test_stat_sheet_build_combat_matches_build_across_all_realms() -> void:
	var gd := game_data()
	var tree := DaoDoTree.load_map(gd)
	var db := WorldDB.new()
	var gen := BuildGenerator.new(gd, tree, db)
	var rgen := rng(998877)
	var cm: Dictionary = gd.file("combat_engine").get("CHARACTER_MODS", {})
	var combat_keys: Array = Array(cm.get("passive", {}).keys()) + Array(cm.get("static", []))
	var extra_keys: Array = ["can_cot", "ngo_tinh", "than_hon", "khi_van", "bonus_slots",
		"artifact_power_pct", "artifact_slots", "single_artifact", "formation_power_pct",
		"reserve_eff_pct", "talisman_power_pct", "swarm_control_pct", "companion_health_pct"]

	for r in range(5):
		var pid: String = gen.create_person(rgen, {"realm_index": r, "stage": 2, "archetype": "kiem_tu"})
		var c := Character.from_dict(db.get_record("people", pid))
		var sh_full := StatSheet.build(c, gd, db, tree)
		var sh_fast := StatSheet.build_combat(c, gd, db, tree)
		for k in combat_keys + extra_keys:
			var ks: String = str(k)
			assert_near(sh_fast.total(ks), sh_full.total(ks), 1e-12, "R%d total(%s)" % [r, ks])
			assert_near(sh_fast.total_except_kind(ks, StatSheet.KIND_ITEM),
				sh_full.total_except_kind(ks, StatSheet.KIND_ITEM), 1e-12, "R%d total_except_item(%s)" % [r, ks])
		for tp in ["can_cot", "ngo_tinh", "than_hon", "khi_van"]:
			assert_near(sh_fast.effective(tp, c), sh_full.effective(tp, c), 1e-12, "R%d effective(%s)" % [r, tp])
		var bf_full: Dictionary = FighterCompiler.character_build_file(c, gd, db, sh_full)
		var bf_fast: Dictionary = FighterCompiler.character_build_file(c, gd, db, sh_fast)
		_assert_build_file_parity(bf_fast, bf_full, "build_combat_R%d" % r)


func test_combat_constants_cache_and_invalidation() -> void:
	var base := game_data()
	var files_copy: Dictionary = base.registry.files().duplicate()
	var gd := GameData.new()
	gd.setup(DataRegistry.from_files(files_copy))
	CombatConstants.clear_cache()
	var k1 := CombatConstants.from_game_data(gd)
	var k2 := CombatConstants.from_game_data(gd)
	assert_true(is_same(k1, k2), "repeat from_game_data returns cached instance")
	# Replacing combat_engine file invalidates cache entry immediately.
	var patched: Dictionary = gd.file("combat_engine").duplicate(true)
	patched["K"]["time_limit"] = 250.0
	gd.registry.set_file("combat_engine", patched)
	var k3 := CombatConstants.from_game_data(gd)
	assert_false(is_same(k1, k3), "set_file replaces cached CombatConstants")
	assert_near(k3.time_limit, 250.0, 1e-9, "patched time_limit reflected")


func test_rating_ladder_shallow_clone_matches_full_loader() -> void:
	var gd := game_data()
	var k := CombatConstants.from_game_data(gd)
	var lad := RatingLadder.from_game_data(gd)
	var typical: Array = gd.file("combat_reference_fighters").get("fighters", {}).get("typical", [])
	for r in range(5):
		lad.prebuild(r)
		for rung_k in [-12, 0, 12]:
			var got: FighterProfile = lad.rung_profile(r, rung_k)
			assert_true(got != null, "R%d@%d prebuilt" % [r, rung_k])
			var g: float = pow(2.0, float(rung_k) / (2.0 * float(lad.rung_div)))
			var rec: Dictionary = (typical[r] as Dictionary).duplicate(true)
			rec["stage_mult"] = float(rec.get("stage_mult", 1.0)) * g
			rec["n_body"] = float(rec.n_body) * g
			rec["n_qi"] = float(rec.n_qi) * g
			rec["block"] = float(rec.block) / g
			rec["body_block"] = float(rec.get("body_block", 0.0)) / g
			rec["name"] = "%s@%d" % [str(rec.get("name", "rung")), rung_k]
			var ref: FighterProfile = FighterProfileLoader.new(k).from_sim_build(rec, str(rec.name))
			assert_eq(got.id, ref.id, "R%d@%d id" % [r, rung_k])
			assert_near(got.stage_mult, ref.stage_mult, 1e-12, "R%d@%d stage_mult" % [r, rung_k])
			assert_near(got.n_body, ref.n_body, 1e-12, "R%d@%d n_body" % [r, rung_k])
			assert_near(got.n_qi, ref.n_qi, 1e-12, "R%d@%d n_qi" % [r, rung_k])
			assert_near(got.block, ref.block, 1e-12, "R%d@%d block" % [r, rung_k])
			assert_near(got.body_block, ref.body_block, 1e-12, "R%d@%d body_block" % [r, rung_k])
			var f_got: FightResult = FightBackend.run(got, ref, k, 100 + r * 31 + rung_k, Fight.Order.COIN, {}, false)
			var f_ref: FightResult = FightBackend.run(ref, ref, k, 100 + r * 31 + rung_k, Fight.Order.COIN, {}, false)
			assert_eq(f_got.winner, f_ref.winner, "R%d@%d fight winner parity" % [r, rung_k])
			assert_near(f_got.a_end.health, f_ref.a_end.health, 1e-9, "R%d@%d fight hp parity" % [r, rung_k])


func test_market_auctions_compile_mirror_pair_reuses_clone_a() -> void:
	var gd: GameData = _make_gd_rankings_on()
	var tree: DaoDoTree = DaoDoTree.load_map(gd)
	var db := WorldDB.new()
	var gen := BuildGenerator.new(gd, tree, db)
	var fac := ItemFactory.new(gd)
	var rgen := rng(554433)

	var pid: String = gen.create_person(rgen, {"realm_index": 3, "stage": 2, "archetype": "kiem_tu"})
	var npc: Dictionary = db.get_record("people", pid)
	var it1: Dictionary = fac.artifact(rgen, 3, 2, "hoa")
	var it2: Dictionary = fac.artifact(rgen, 3, 2, "kim")
	var iid1: String = db.add("items", it1)
	var iid2: String = db.add("items", it2)

	var bcache: Dictionary = {}
	var p1: Dictionary = _MarketAuctions.compile_mirror_pair(gd, db, npc, iid1, "", "", gen.sheet_of, bcache)
	var p2: Dictionary = _MarketAuctions.compile_mirror_pair(gd, db, npc, iid2, "", "", gen.sheet_of, bcache)
	assert_false(p1.is_empty(), "pair 1 compiled")
	assert_false(p2.is_empty(), "pair 2 compiled")
	assert_true(is_same(p1.prof_a, p2.prof_a), "Clone A FighterProfile reused across lots for same NPC")
	assert_false(is_same(p1.prof_b, p2.prof_b), "Clone B FighterProfile distinct per candidate lot")
