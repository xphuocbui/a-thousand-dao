extends DaoTestSuite
## Comprehensive unit tests for Đạo Đồ Cluster Mastery (Tinh Thông Đạo Cụm — Expansion 3 Lane M5a):
## - 863/863 non-keystone cluster classification to 19 valid groups (0 orphans) & 43 keystone clusters -> ""
## - Budget curve [0, 1, 2, 4, 8] from level_peak (monotonic under level drop, retroactive on legacy saves)
## - Notable unlock gate, global per-mastery_id uniqueness, and transactional all-or-nothing rollback
## - cluster_amp_pct + plain & scoped option mods: exact 3-path StatSheet parity + FighterCompiler compile & swap baseline
## - Save compatibility under SAVE_VERSION = 3 (omitted when empty, round-trip when populated, validate_dict rejections)
## - End-to-end GameSession.tree_mastery_apply, ended-life & modal guards, GameQuery VI/EN L10n & pure-peek invariance,
##   RatingService.build_sig sensitivity/bit-identity, NPC Mastery allocation, and cast_ratings.json 1,769/1,769 digest validity under npc_use: true.

const PARITY_EPS := 1e-9


func _t() -> DaoDoTree:
	return TestFixtures.tree()


func _find_clusters_for_group(t: DaoDoTree, group_id: String, need: int = 1) -> Array[int]:
	var found: Array[int] = []
	for cid in DaoDoMastery.non_keystone_clusters(t):
		if DaoDoMastery.cluster_group(t, cid) == group_id:
			found.append(cid)
			if found.size() >= need:
				break
	return found


func _char_at_realm(purities: Dictionary, realm_index: int, stage: int = 0) -> Character:
	var c := TestFixtures.character(purities, 55, realm_index, stage)
	c.linh_can.recompute_derived(game_data())
	var start: int = _t().npc_start(c.linh_can, game_data())
	c.tree_nodes = [start] if start >= 0 else []
	return c


static func _scoped_totals(sheet: StatSheet) -> Dictionary:
	var acc: Dictionary = {}
	for ln in sheet.scoped_lines():
		var st: String = str(ln.stat)
		var sc: Array = Array(ln.scope).duplicate()
		sc.sort()
		var key: String = "%s|%s" % [st, ",".join(PackedStringArray(sc))]
		acc[key] = float(acc.get(key, 0.0)) + float(ln.value)
	return acc


# --- 1. Cluster Classification & Catalog Schema (863 non-keystone + 43 keystones) -------------------------

func test_all_863_clusters_classify_to_19_valid_groups_and_43_keystones_empty() -> void:
	var gd: GameData = game_data()
	var t: DaoDoTree = _t()

	assert_true(gd.registry.has_file(DaoDoMastery.DATA_FILE), "dao_do_masteries.json registered in GameData")
	var raw: Dictionary = gd.dao_do_masteries()
	assert_eq(int(raw.get("schema_version", 0)), 1, "schema_version == 1")
	assert_eq(DaoDoMastery.budget_by_realm(gd), [0, 1, 2, 4, 8], "budget_by_realm == [0, 1, 2, 4, 8]")
	assert_true(DaoDoMastery.allow_reallocate(gd), "allow_reallocate ships enabled (true; MP-16)")
	assert_true(DaoDoMastery.npc_use(gd), "npc_use ships enabled (true)")
	assert_eq(DaoDoMastery.npc_budget_by_realm(gd), [0, 0, 1, 2, 3], "npc_budget_by_realm == [0, 0, 1, 2, 3]")

	# Verify exact 19 groups x 5 options = 95 unique choices, all stats backed by character_stat_labels.json.
	var valid_set: Dictionary = {}
	for vg in DaoDoMastery.VALID_GROUPS:
		valid_set[str(vg)] = true
	var gmap: Dictionary = DaoDoMastery.groups(gd)
	assert_eq(gmap.size(), 19, "exactly 19 Mastery groups")
	var stat_labels: Dictionary = gd.file("character_stat_labels").get("labels", {}) as Dictionary
	var seen_opt_ids: Dictionary = {}
	var total_options: int = 0
	for vg in DaoDoMastery.VALID_GROUPS:
		var gid: String = str(vg)
		assert_true(gmap.has(gid), "catalog contains group '%s'" % gid)
		var opts: Array = DaoDoMastery.group_options(gd, gid)
		assert_eq(opts.size(), 5, "group '%s' has exactly 5 options" % gid)
		total_options += opts.size()
		for raw_opt in opts:
			var opt: Dictionary = raw_opt as Dictionary
			var oid: String = str(opt.get("id", ""))
			assert_true(oid != "", "non-empty option id in group '%s'" % gid)
			assert_false(seen_opt_ids.has(oid), "globally unique option id '%s'" % oid)
			seen_opt_ids[oid] = gid
			assert_eq(DaoDoMastery.option_group(gd, oid), gid, "option_group('%s') == '%s'" % [oid, gid])
			for raw_m in Array(opt.get("mods", [])):
				var m: Dictionary = raw_m as Dictionary
				var st: String = str(m.get("stat", ""))
				assert_true(stat_labels.has(st), "option '%s' stat '%s' exists in character_stat_labels.json" % [oid, st])
	assert_eq(total_options, 95, "19 groups x 5 options == 95 total Mastery choices")

	# Verify 863 non-keystone clusters classify cleanly to the 19 groups (0 orphans) & 43 keystones return "".
	var non_ks: Array[int] = DaoDoMastery.non_keystone_clusters(t)
	var ks: Array[int] = DaoDoMastery.keystone_clusters(t)
	assert_eq(non_ks.size(), 863, "exactly 863 non-keystone clusters on v5 map")
	assert_eq(ks.size(), 58, "exactly 58 keystone clusters on map")
	assert_eq(non_ks.size() + ks.size(), 921, "total 921 clusters on map")

	var group_counts: Dictionary = {}
	var orphans: Array = []
	for cid in non_ks:
		var gid: String = DaoDoMastery.cluster_group(t, cid)
		if gid == "" or not valid_set.has(gid):
			orphans.append(cid)
		else:
			group_counts[gid] = int(group_counts.get(gid, 0)) + 1
		assert_true(DaoDoMastery.cluster_notables(t, cid).size() >= 1, "non-keystone cluster #%d has >= 1 notable" % cid)
		assert_true(DaoDoMastery.cluster_nodes(t, cid).size() >= 3, "non-keystone cluster #%d has >= 3 nodes" % cid)
	assert_eq(orphans, [], "0 orphan clusters across all 863 non-keystone clusters")
	assert_eq(group_counts.size(), 19, "all 19 Mastery groups are represented on the v5 map")

	var c_r4 := _char_at_realm({"hoa": 80.0}, 4)
	for kcid in ks:
		assert_eq(DaoDoMastery.cluster_group(t, kcid), "", "keystone cluster #%d returns empty group" % kcid)
		assert_eq(DaoDoMastery.cluster_notables(t, kcid).size(), 0, "keystone cluster #%d has 0 notables" % kcid)
		var chk: Dictionary = DaoDoMastery.can_allocate(c_r4, gd, t, kcid, "fire_cluster_amp")
		assert_false(bool(chk.ok), "keystone cluster #%d cannot allocate Mastery" % kcid)
		assert_eq(str(chk.reason_code), "invalid_cluster", "keystone rejection reason_code")

	assert_eq(DaoDoMastery.cluster_group(t, -1), "", "negative cluster id -> empty group")
	assert_eq(DaoDoMastery.cluster_group(t, 999999), "", "unknown cluster id -> empty group")


# --- 2. Budget Curve [0, 1, 2, 4, 8] from level_peak, Monotonicity & Legacy Retroactivity ----------------

func test_budget_curve_monotonic_under_level_drop_and_retroactive_on_legacy_save() -> void:
	var gd: GameData = game_data()
	var expected_curve := [0, 1, 2, 4, 8]

	for r in range(5):
		var c := _char_at_realm({"hoa": 70.0}, r, 0)
		assert_eq(DaoDoMastery.peak_realm(c, gd), r, "peak_realm at realm %d" % r)
		assert_eq(DaoDoMastery.points_total(c, gd), int(expected_curve[r]), "budget at realm %d == %d" % [r, int(expected_curve[r])])
		assert_eq(DaoDoMastery.points_spent(c), 0, "0 spent initially at realm %d" % r)
		assert_eq(DaoDoMastery.points_unspent(c, gd), int(expected_curve[r]), "unspent == total at realm %d" % r)

	# Monotonic under level drop: dropping current level/realm never reduces budget when level_peak stays high.
	var c_drop := _char_at_realm({"hoa": 75.0}, 4, 0)
	var peak_r4: int = c_drop.level_peak
	assert_eq(DaoDoMastery.points_total(c_drop, gd), 8, "R4 character starts with 8 Mastery Points")
	c_drop.realm_index = 0
	c_drop.stage = 0
	c_drop.level = 1
	assert_eq(c_drop.level_peak, peak_r4, "level_peak preserved across level drop")
	assert_eq(DaoDoMastery.peak_realm(c_drop, gd), 4, "peak_realm remains 4 after level drop")
	assert_eq(DaoDoMastery.points_total(c_drop, gd), 8, "Mastery budget remains 8 under level drop")

	# Retroactive credit on legacy SAVE_VERSION = 3 save lacking `dao_do_masteries` key.
	for pair in [[3, 4], [4, 8]]:
		var r_idx: int = int(pair[0])
		var want_pts: int = int(pair[1])
		var legacy_src := _char_at_realm({"kim": 70.0}, r_idx, 1)
		legacy_src.is_player = true
		var legacy_dict: Dictionary = legacy_src.to_dict()
		legacy_dict.erase("dao_do_masteries")
		assert_false(legacy_dict.has("dao_do_masteries"), "legacy dict has no dao_do_masteries key")
		var loaded := Character.from_dict(JSON.parse_string(JSON.stringify(legacy_dict)))
		assert_true(loaded.dao_do_masteries.is_empty(), "loaded legacy save starts with empty dao_do_masteries")
		assert_eq(DaoDoMastery.points_total(loaded, gd), want_pts, "R%d legacy save retroactively receives %d Mastery Points" % [r_idx, want_pts])
		assert_eq(DaoDoMastery.points_unspent(loaded, gd), want_pts, "R%d legacy save has all %d points unspent" % [r_idx, want_pts])


# --- 3. Notable Unlock Gate, Global Uniqueness & Transactional All-or-Nothing Rollback --------------------

func test_unlock_gate_global_uniqueness_and_transactional_rollback() -> void:
	var gd: GameData = game_data()
	var t: DaoDoTree = _t()

	var vit_cids: Array[int] = _find_clusters_for_group(t, "vitality_regen", 2)
	var fire_cids: Array[int] = _find_clusters_for_group(t, "fire_offense", 1)
	assert_eq(vit_cids.size(), 2, "at least 2 vitality_regen clusters found")
	assert_eq(fire_cids.size(), 1, "at least 1 fire_offense cluster found")
	var cid_a: int = vit_cids[0]
	var cid_b: int = vit_cids[1]
	var cid_fire: int = fire_cids[0]

	var not_a: int = DaoDoMastery.cluster_notables(t, cid_a)[0]
	var not_b: int = DaoDoMastery.cluster_notables(t, cid_b)[0]
	var not_fire: int = DaoDoMastery.cluster_notables(t, cid_fire)[0]

	# Small-only nodes in cid_a do NOT unlock Mastery.
	var c := _char_at_realm({"hoa": 75.0}, 3)   # R3 -> 4 Mastery Points
	for nid in DaoDoMastery.cluster_nodes(t, cid_a):
		if str(t.node(nid).get("kind", "")) != "notable":
			c.tree_nodes.append(nid)
	assert_false(DaoDoMastery.is_cluster_unlocked(c, t, cid_a), "small marks alone do not unlock cluster Mastery")
	var chk_locked: Dictionary = DaoDoMastery.can_allocate(c, gd, t, cid_a, "vitality_blood_sea")
	assert_false(bool(chk_locked.ok), "allocation rejected when cluster has 0 opened notables")
	assert_eq(str(chk_locked.reason_code), "cluster_locked", "reason_code == cluster_locked")

	# Opening 1 notable unlocks cid_a.
	c.tree_nodes.append(not_a)
	assert_true(DaoDoMastery.is_cluster_unlocked(c, t, cid_a), "opening 1 notable unlocks cluster Mastery")
	assert_true(DaoDoMastery.unlocked_clusters(c, t).has(cid_a), "unlocked_clusters includes cid_a")

	# R0 character with unlocked cluster still rejected for insufficient_points (budget 0).
	var c_r0 := _char_at_realm({"hoa": 75.0}, 0)
	c_r0.tree_nodes.append(not_a)
	var chk_r0: Dictionary = DaoDoMastery.can_allocate(c_r0, gd, t, cid_a, "vitality_blood_sea")
	assert_false(bool(chk_r0.ok), "R0 character has 0 Mastery Points")
	assert_eq(str(chk_r0.reason_code), "insufficient_points", "reason_code == insufficient_points")

	# Group mismatch rejected cleanly.
	var chk_mismatch: Dictionary = DaoDoMastery.can_allocate(c, gd, t, cid_a, "fire_cluster_amp")
	assert_false(bool(chk_mismatch.ok), "Fire option rejected on Vitality cluster")
	assert_eq(str(chk_mismatch.reason_code), "group_mismatch", "reason_code == group_mismatch")

	# Unlock second vitality_regen cluster cid_b & test global per-mastery_id uniqueness.
	c.tree_nodes.append(not_b)
	var r1: Dictionary = DaoDoMastery.apply_masteries(c, gd, t, [{"cluster_id": cid_a, "mastery_id": "vitality_blood_sea"}])
	assert_true(bool(r1.ok), "first Vitality Mastery commits cleanly")
	assert_eq(int(r1.spent), 1, "spent 1 point")
	assert_eq(int(r1.mastery_points_left), 3, "3 points left at R3")
	assert_eq(str(c.dao_do_masteries.get(str(cid_a), "")), "vitality_blood_sea", "stored on cid_a")

	# Second pick on already-allocated cluster rejected when allow_reallocate == false (inline override),
	# and permitted on live gd (allow_reallocate == true; MP-16).
	var gd_locked: GameData = TestFixtures.mutable_game_data(
		{DaoDoMastery.DATA_FILE: {"allow_reallocate": false}},
		gd
	)
	var chk_dup_cluster: Dictionary = DaoDoMastery.can_allocate(c, gd_locked, t, cid_a, "vitality_steady_regen")
	assert_false(bool(chk_dup_cluster.ok), "cannot overwrite allocated cluster when allow_reallocate == false")
	assert_eq(str(chk_dup_cluster.reason_code), "cluster_already_allocated", "reason_code == cluster_already_allocated")
	var chk_realloc_live: Dictionary = DaoDoMastery.can_allocate(c, gd, t, cid_a, "vitality_steady_regen")
	assert_true(bool(chk_realloc_live.ok), "live gd allows cluster mastery reallocation (MP-16)")

	# Same mastery_id on second cluster of same group blocked by global uniqueness.
	var chk_dup_opt: Dictionary = DaoDoMastery.can_allocate(c, gd, t, cid_b, "vitality_blood_sea")
	assert_false(bool(chk_dup_opt.ok), "cannot pick vitality_blood_sea twice across two Vitality clusters")
	assert_eq(str(chk_dup_opt.reason_code), "already_taken_globally", "reason_code == already_taken_globally")

	# Distinct option from the same group succeeds on cid_b.
	var r2: Dictionary = DaoDoMastery.apply_masteries(c, gd, t, [{"cluster_id": cid_b, "mastery_id": "vitality_steady_regen"}])
	assert_true(bool(r2.ok), "distinct Vitality option allowed on second Vitality cluster")
	assert_eq(DaoDoMastery.points_spent(c), 2, "2 total Mastery Points spent")
	assert_eq(DaoDoMastery.points_unspent(c, gd), 2, "2 Mastery Points remaining")

	# Transactional all-or-nothing rollback on invalid batches (zero partial mutation).
	var tx := _char_at_realm({"hoa": 75.0}, 3)
	tx.tree_nodes.append(not_a)
	tx.tree_nodes.append(not_b)
	tx.tree_nodes.append(not_fire)

	# Batch A: valid first pick + duplicate mastery_id on second pick -> full rollback.
	var b_dup := DaoDoMastery.apply_masteries(tx, gd, t, [
		{"cluster_id": cid_a, "mastery_id": "vitality_blood_sea"},
		{"cluster_id": cid_b, "mastery_id": "vitality_blood_sea"},
	])
	assert_false(bool(b_dup.ok), "batch with duplicate mastery_id fails")
	assert_eq(str(b_dup.reason_code), "already_taken_globally", "batch failure reports already_taken_globally")
	assert_true(tx.dao_do_masteries.is_empty(), "all-or-nothing rollback leaves dao_do_masteries empty")

	# Batch B: valid first pick + duplicate cluster_id in same batch -> full rollback.
	var b_same_c := DaoDoMastery.apply_masteries(tx, gd, t, [
		{"cluster_id": cid_a, "mastery_id": "vitality_blood_sea"},
		{"cluster_id": cid_a, "mastery_id": "vitality_steady_regen"},
	])
	assert_false(bool(b_same_c.ok), "batch with duplicate cluster_id fails")
	assert_eq(str(b_same_c.reason_code), "duplicate_cluster_in_batch", "reason_code == duplicate_cluster_in_batch")
	assert_true(tx.dao_do_masteries.is_empty(), "rollback leaves dao_do_masteries empty after duplicate cluster")

	# Batch C: valid first pick + locked cluster -> full rollback.
	var locked_cids: Array[int] = _find_clusters_for_group(t, "guard_ward", 1)
	var b_lock := DaoDoMastery.apply_masteries(tx, gd, t, [
		{"cluster_id": cid_a, "mastery_id": "vitality_blood_sea"},
		{"cluster_id": locked_cids[0], "mastery_id": "guard_body_shield"},
	])
	assert_false(bool(b_lock.ok), "batch containing locked cluster fails")
	assert_eq(str(b_lock.reason_code), "cluster_locked", "reason_code == cluster_locked")
	assert_true(tx.dao_do_masteries.is_empty(), "rollback leaves dao_do_masteries empty after locked cluster")

	# Batch D: budget overflow on R1 (1 pt) with 2 valid unlocked picks -> full rollback.
	var tx_r1 := _char_at_realm({"hoa": 75.0}, 1)
	tx_r1.tree_nodes.append(not_a)
	tx_r1.tree_nodes.append(not_fire)
	var b_over := DaoDoMastery.apply_masteries(tx_r1, gd, t, [
		{"cluster_id": cid_a, "mastery_id": "vitality_blood_sea"},
		{"cluster_id": cid_fire, "mastery_id": "fire_cluster_amp"},
	])
	assert_false(bool(b_over.ok), "batch exceeding R1 budget of 1 fails")
	assert_eq(str(b_over.reason_code), "insufficient_points", "reason_code == insufficient_points")
	assert_true(tx_r1.dao_do_masteries.is_empty(), "rollback leaves R1 dao_do_masteries empty on budget overflow")

	# Batch E: valid multi-cluster batch commits atomically.
	var b_ok := DaoDoMastery.apply_masteries(tx, gd, t, [
		{"cluster_id": cid_a, "mastery_id": "vitality_blood_sea"},
		{"cluster_id": cid_fire, "mastery_id": "fire_cluster_amp"},
	])
	assert_true(bool(b_ok.ok), "valid 2-pick batch succeeds")
	assert_eq(int(b_ok.spent), 2, "batch spent 2 points")
	assert_eq(tx.dao_do_masteries.size(), 2, "both masteries committed")
	assert_eq(str(tx.dao_do_masteries[str(cid_a)]), "vitality_blood_sea")
	assert_eq(str(tx.dao_do_masteries[str(cid_fire)]), "fire_cluster_amp")


# --- 4. cluster_amp_pct + Plain & Scoped Mods: 3-Path Parity & FighterCompiler ----------------------------

func test_cluster_amp_and_scoped_mods_3path_parity_and_fighter_compiler() -> void:
	var gd: GameData = game_data()
	var t: DaoDoTree = _t()
	var db := WorldDB.new()

	var fire_cids: Array[int] = _find_clusters_for_group(t, "fire_offense", 2)
	var vit_cids: Array[int] = _find_clusters_for_group(t, "vitality_regen", 1)
	var metal_cids: Array[int] = _find_clusters_for_group(t, "metal_blade", 2)
	var soul_cids: Array[int] = _find_clusters_for_group(t, "soul_mind", 1)
	assert_eq(fire_cids.size(), 2)
	assert_eq(vit_cids.size(), 1)
	assert_eq(metal_cids.size(), 2)
	assert_eq(soul_cids.size(), 1)

	var cid_fire_amp: int = fire_cids[0]
	var cid_fire_pen: int = fire_cids[1]
	var cid_vit_amp: int = vit_cids[0]
	var cid_metal_slot: int = metal_cids[0]
	var cid_metal_sw: int = metal_cids[1]
	var cid_soul: int = soul_cids[0]

	var c := _char_at_realm({"hoa": 80.0, "kim": 65.0}, 4, 1)   # R4 -> 8 Mastery Points
	c.id = "mastery_parity_fighter"
	c.name = "Hỏa Kiếm Tu"

	# Open all nodes in cid_fire_amp & cid_vit_amp so cluster_amp_pct amplifies multiple purity-scaled Dao marks,
	# plus one notable in each other chosen cluster.
	var opened_set: Dictionary = {}
	for nid in c.tree_nodes:
		opened_set[int(nid)] = true
	for cid_all in [cid_fire_amp, cid_vit_amp]:
		for nid in DaoDoMastery.cluster_nodes(t, cid_all):
			if not opened_set.has(nid):
				opened_set[nid] = true
				c.tree_nodes.append(nid)
	for cid_one in [cid_fire_pen, cid_metal_slot, cid_metal_sw, cid_soul]:
		var not_id: int = DaoDoMastery.cluster_notables(t, cid_one)[0]
		if not opened_set.has(not_id):
			opened_set[not_id] = true
			c.tree_nodes.append(not_id)

	# Equip two artifacts so Phase 7 artifact control & build_swap_baseline item-swap clone are exercised too.
	var art_a: String = db.add("items", {
		"kind": "artifact", "name": "Xích Diễm Kiếm", "base": "phi_kiem",
		"element": "hoa", "grade": 4, "attack": 22.0, "defense": 8.0,
		"affixes": [{"stat": "attack_pct", "value": 10.0}], "owner_id": c.id, "value": 500,
	})
	var art_b: String = db.add("items", {
		"kind": "artifact", "name": "Huyền Kim Chung", "base": "chuong",
		"element": "kim", "grade": 4, "attack": 6.0, "defense": 26.0,
		"affixes": [{"stat": "defense_pct", "value": 12.0}], "owner_id": c.id, "value": 500,
	})
	var art_swap: String = db.add("items", {
		"kind": "artifact", "name": "Bạch Hồng Kiếm", "base": "phi_kiem",
		"element": "kim", "grade": 4, "attack": 28.0, "defense": 10.0,
		"affixes": [{"stat": "crit_damage_pct", "value": 15.0}], "owner_id": c.id, "value": 600,
	})
	c.equipped = [art_a, art_b]

	# Baseline sheets & compiled fighter with NO masteries.
	var base_full := StatSheet.build(c, gd, db, t)
	var base_num := StatSheet.build_numeric(c, gd, db, t)
	var base_cbt := StatSheet.build_combat(c, gd, db, t)
	var base_err: Array = []
	var base_profile: FighterProfile = FighterCompiler.compile(c, gd, db, base_full, [], base_err)
	assert_eq(base_err, [], "baseline FighterCompiler.compile succeeds without errors")
	assert_true(base_profile != null, "baseline FighterProfile built")

	# Commit 6 diverse Masteries: cluster_amp_pct (plain + scoped), plain option mods, scoped option mods,
	# artifact_slots & than_thuc_pct (must apply before Phase 7 CombatPower.controlled()).
	var apply_res: Dictionary = DaoDoMastery.apply_masteries(c, gd, t, [
		{"cluster_id": cid_fire_amp, "mastery_id": "fire_cluster_amp"},
		{"cluster_id": cid_fire_pen, "mastery_id": "fire_resist_pen"},
		{"cluster_id": cid_vit_amp, "mastery_id": "vitality_cluster_amp"},
		{"cluster_id": cid_metal_slot, "mastery_id": "metal_extra_slot"},
		{"cluster_id": cid_metal_sw, "mastery_id": "metal_sword_edge"},
		{"cluster_id": cid_soul, "mastery_id": "soul_divine_sense"},
	])
	assert_true(bool(apply_res.ok), "all 6 diverse Masteries apply cleanly: %s" % str(apply_res))
	assert_eq(int(apply_res.spent), 6, "spent 6 of 8 R4 Mastery Points")

	# Build all 3 StatSheet paths with masteries active.
	var sh_full := StatSheet.build(c, gd, db, t)
	var sh_num := StatSheet.build_numeric(c, gd, db, t)
	var sh_cbt := StatSheet.build_combat(c, gd, db, t)

	# Compute exact per-line quantized cluster_amp_pct + direct option deltas (matching StatSheet's integer grid).
	var exp_plain_delta: Dictionary = {
		"khi_huyet_pct": sh_full._quantize("khi_huyet_pct", 6.0),      # vitality_cluster_amp direct mod
		"artifact_slots": sh_full._quantize("artifact_slots", 1.0),    # metal_extra_slot direct mod
		"than_thuc_pct": sh_full._quantize("than_thuc_pct", 9.0),      # soul_divine_sense direct mod
	}
	var exp_scoped_delta: Dictionary = {
		"attack_pct|hoa": sh_full._quantize("attack_pct", 8.0),             # fire_cluster_amp direct scoped mod
		"resist_pen_pct|fire": sh_full._quantize("resist_pen_pct", 100.0),  # fire_resist_pen direct scoped mod
		"attack_pct|sword": sh_full._quantize("attack_pct", 14.0),          # metal_sword_edge direct scoped mod
		"art_speed_pct|sword": sh_full._quantize("art_speed_pct", 12.0),    # metal_sword_edge direct scoped mod
	}
	for cid_amp in [cid_fire_amp, cid_vit_amp]:
		for nid in DaoDoMastery.cluster_nodes(t, cid_amp):
			var nd: Dictionary = t.node(nid)
			var sc_scale: float = t.node_scale(nid, c.linh_can, gd)
			for raw_m in Array(nd.get("mods", [])):
				var m: Dictionary = raw_m as Dictionary
				var st: String = str(m.get("stat", ""))
				var dv: float = float(m.get("value", 0.0)) * sc_scale * 0.25
				if st == "" or dv == 0.0:
					continue
				var qv: float = sh_full._quantize(st, dv)
				var sc_arr: Array = Array(m.get("scope", [])).duplicate()
				if sc_arr.is_empty():
					exp_plain_delta[st] = float(exp_plain_delta.get(st, 0.0)) + qv
				else:
					sc_arr.sort()
					var sk: String = "%s|%s" % [st, ",".join(PackedStringArray(sc_arr))]
					exp_scoped_delta[sk] = float(exp_scoped_delta.get(sk, 0.0)) + qv

	# Verify exact mathematical deltas on plain stats across all 3 paths.
	var checked_stats: Array = [
		"khi_huyet_pct", "attack_pct", "defense_pct", "linh_luc_pct", "than_thuc_pct",
		"artifact_slots", "artifact_power_pct", "health_regen_pct", "health_regen_inc_pct",
		"crit_chance_pct", "crit_damage_pct", "art_speed_pct", "resist_pen_pct",
	]
	for st_k in exp_plain_delta.keys():
		if not checked_stats.has(st_k):
			checked_stats.append(st_k)

	for st in checked_stats:
		var st_s: String = str(st)
		var v_num: float = sh_num.total(st_s)
		var v_cbt: float = sh_cbt.total(st_s)
		var want_delta: float = float(exp_plain_delta.get(st_s, 0.0))
		if st_s == "breakthrough_chance":
			# StatSheet.build curves tree breakthrough_chance (Formulas F), whereas build_numeric/build_combat store raw sum.
			var raw_full: float = sh_full.tree_breakthrough_raw() + sh_full.other_breakthrough() + sh_full.perk_breakthrough()
			assert_near(v_num, raw_full, PARITY_EPS, "build_numeric == build raw sum for 'breakthrough_chance'")
			assert_near(v_cbt, raw_full, PARITY_EPS, "build_combat == build raw sum for 'breakthrough_chance'")
			var base_raw: float = base_full.tree_breakthrough_raw() + base_full.other_breakthrough() + base_full.perk_breakthrough()
			assert_near(raw_full - base_raw, want_delta, 1e-6, "exact raw Mastery + cluster_amp_pct delta for 'breakthrough_chance'")
		else:
			var v_full: float = sh_full.total(st_s)
			assert_near(v_num, v_full, PARITY_EPS, "build_numeric == build for stat '%s'" % st_s)
			assert_near(v_cbt, v_full, PARITY_EPS, "build_combat == build for stat '%s'" % st_s)
			assert_near(v_full - base_full.total(st_s), want_delta, 1e-6, "exact plain Mastery + cluster_amp_pct delta for '%s'" % st_s)

	# Verify CombatPower numeric parity (full vs numeric).
	var pow_full: float = float(CombatPower.compute(c, gd, db, sh_full).total)
	var pow_num: float = CombatPower.compute_total(c, gd, db, sh_num)
	assert_near(pow_num, pow_full, PARITY_EPS, "CombatPower.compute_total == CombatPower.compute with Masteries")
	assert_true(pow_full > float(CombatPower.compute(c, gd, db, base_full).total), "Masteries increase CombatPower")

	# Verify exact scoped mod totals match between StatSheet.build and StatSheet.build_combat.
	var base_sc: Dictionary = _scoped_totals(base_full)
	var full_sc: Dictionary = _scoped_totals(sh_full)
	var cbt_sc: Dictionary = _scoped_totals(sh_cbt)
	assert_eq(cbt_sc.size(), full_sc.size(), "build_combat and build have identical scoped key count")
	for sk in full_sc:
		assert_true(cbt_sc.has(sk), "build_combat contains scoped key '%s'" % str(sk))
		assert_near(float(cbt_sc[sk]), float(full_sc[sk]), PARITY_EPS, "build_combat == build for scoped '%s'" % str(sk))
		var want_sd: float = float(exp_scoped_delta.get(sk, 0.0))
		assert_near(float(full_sc[sk]) - float(base_sc.get(sk, 0.0)), want_sd, 1e-6, "exact scoped Mastery + cluster_amp_pct delta for '%s'" % str(sk))

	# Verify FighterCompiler.compile() and FighterCompiler.build_swap_baseline() preserve Mastery bonuses.
	var bf_direct: Dictionary = FighterCompiler.character_build_file(c, gd, db, sh_full)
	var comp_err: Array = []
	var comp_profile: FighterProfile = FighterCompiler.compile(c, gd, db, sh_full, [], comp_err)
	assert_eq(comp_err, [], "FighterCompiler.compile succeeds with Masteries")
	assert_true(comp_profile != null, "FighterProfile compiled with Masteries")
	assert_true(comp_profile.n_body > base_profile.n_body, "vitality_cluster_amp increases compiled FighterProfile.n_body")

	var swap_base: Dictionary = FighterCompiler.build_swap_baseline(c.to_dict(), gd, db, t)
	assert_false(swap_base.is_empty(), "build_swap_baseline returns valid baseline")
	var bf_swap_a: Dictionary = swap_base["build_a"] as Dictionary
	var sum_mods := func(bf: Dictionary, key: String, scope: Array) -> float:
		var total_v: float = 0.0
		var want_sc: Array = scope.duplicate()
		want_sc.sort()
		for raw_ln in Array(bf.get("mods", [])):
			var ln: Dictionary = raw_ln as Dictionary
			if str(ln.get("key", "")) != key:
				continue
			var lsc: Array = Array(ln.get("scope", [])).duplicate()
			lsc.sort()
			if lsc == want_sc:
				total_v += float(ln.get("value", 0.0))
		return total_v

	# Check plain & scoped mastery mods appear identically in direct character_build_file and build_swap_baseline.build_a.
	assert_near(sum_mods.call(bf_swap_a, "khi_huyet_pct", []), sum_mods.call(bf_direct, "khi_huyet_pct", []), 1e-6, "build_swap_baseline preserves khi_huyet_pct")
	assert_near(sum_mods.call(bf_swap_a, "attack_pct", ["hoa"]), sum_mods.call(bf_direct, "attack_pct", ["hoa"]), 1e-6, "build_swap_baseline preserves scoped attack_pct [hoa]")
	assert_near(sum_mods.call(bf_swap_a, "resist_pen_pct", ["fire"]), sum_mods.call(bf_direct, "resist_pen_pct", ["fire"]), 1e-6, "build_swap_baseline preserves scoped resist_pen_pct [fire]")
	assert_near(sum_mods.call(bf_swap_a, "attack_pct", ["sword"]), sum_mods.call(bf_direct, "attack_pct", ["sword"]), 1e-6, "build_swap_baseline preserves scoped attack_pct [sword]")

	# Verify incremental item swap (_shallow_clone_for_swap) keeps dao_do_masteries intact.
	var bf_swapped: Dictionary = FighterCompiler.character_build_file_with_item_swap(swap_base, art_swap, "weapon", art_a)
	assert_near(sum_mods.call(bf_swapped, "khi_huyet_pct", []), sum_mods.call(bf_direct, "khi_huyet_pct", []), 1e-6, "item swap clone preserves Mastery khi_huyet_pct")
	assert_near(sum_mods.call(bf_swapped, "resist_pen_pct", ["fire"]), sum_mods.call(bf_direct, "resist_pen_pct", ["fire"]), 1e-6, "item swap clone preserves Mastery resist_pen_pct [fire]")


# --- 5. Save Compatibility (SAVE_VERSION = 3, Empty Omission, Round-Trip, validate_dict) -----------------

func test_save_compatibility_omitted_when_empty_roundtrip_and_validate_dict() -> void:
	var gd: GameData = game_data()
	var t: DaoDoTree = _t()
	assert_eq(GameSession.SAVE_VERSION, 3, "SAVE_VERSION stays 3 (strictly additive)")

	# Empty dao_do_masteries omitted from to_dict() for both player and NPC -> byte-identical golden save.
	for is_pl in [true, false]:
		var c_empty := _char_at_realm({"hoa": 70.0}, 2)
		c_empty.is_player = bool(is_pl)
		var d_empty: Dictionary = c_empty.to_dict()
		assert_false(d_empty.has("dao_do_masteries"), "empty dao_do_masteries omitted (is_player=%s)" % str(is_pl))
		assert_eq(Character.validate_dict(d_empty), "", "empty-omitted dict validates cleanly (is_player=%s)" % str(is_pl))
		var json1: String = JSON.stringify(d_empty)
		var c_back := Character.from_dict(JSON.parse_string(json1))
		assert_true(c_back.dao_do_masteries.is_empty(), "reloaded empty dao_do_masteries stays empty")
		assert_eq(JSON.stringify(c_back.to_dict()), json1, "byte-identical golden save round-trip (is_player=%s)" % str(is_pl))

	# Populated dao_do_masteries round-trips cleanly with canonical sorted string keys (both player & NPC).
	var fire_cids: Array[int] = _find_clusters_for_group(t, "fire_offense", 1)
	var vit_cids: Array[int] = _find_clusters_for_group(t, "vitality_regen", 1)
	var c_pop := _char_at_realm({"hoa": 75.0}, 3)
	c_pop.is_player = true
	c_pop.tree_nodes.append(DaoDoMastery.cluster_notables(t, fire_cids[0])[0])
	c_pop.tree_nodes.append(DaoDoMastery.cluster_notables(t, vit_cids[0])[0])
	assert_true(bool(DaoDoMastery.apply_masteries(c_pop, gd, t, [
		{"cluster_id": vit_cids[0], "mastery_id": "vitality_blood_sea"},
		{"cluster_id": fire_cids[0], "mastery_id": "fire_cluster_amp"},
	]).ok))
	var d_pop: Dictionary = c_pop.to_dict()
	assert_true(d_pop.has("dao_do_masteries"), "populated dao_do_masteries emitted in to_dict()")
	assert_eq(Character.validate_dict(d_pop), "", "populated dict validates cleanly")
	var json_pop: String = JSON.stringify(d_pop)
	var c_pop_back := Character.from_dict(JSON.parse_string(json_pop))
	assert_eq(c_pop_back.dao_do_masteries, c_pop.dao_do_masteries, "populated dao_do_masteries round-trips identically")
	assert_eq(JSON.stringify(c_pop_back.to_dict()), json_pop, "re-serialized populated dict is byte-identical")

	# GameSession.to_dict() -> load_dict() round-trip under SAVE_VERSION = 3.
	var s := track_session(cached_small_session(5510, {
		"mode": "custom", "name": "Lưu Trữ Thử", "gender": "male", "origin": "tan_tu",
		"thien_phu": {}, "purities": {"hoa": 75}, "variants": [], "edge": false,
	}))
	s.pending_event = {}
	s.player.realm_index = 3
	s.player.level = Ladder.stage_first_level(gd, 3, 0)
	s.player.level_peak = s.player.level
	s.player.tree_nodes.append(DaoDoMastery.cluster_notables(t, fire_cids[0])[0])
	assert_true(bool(s.tree_mastery_apply([{"cluster_id": fire_cids[0], "mastery_id": "fire_cluster_amp"}]).ok))
	var snap: Dictionary = s.to_dict()
	assert_eq(int(snap.get("version", 0)), 3, "session snapshot uses SAVE_VERSION = 3")
	var llm2 := LlmService.new(s.gd)
	llm2.enabled = false
	var s2 := track_session(GameSession.new(s.gd, llm2, t))
	s2.ratings_background = false
	var load_res: Dictionary = s2.load_dict(JSON.parse_string(JSON.stringify(snap)))
	assert_true(bool(load_res.get("ok", false)), "SAVE_VERSION = 3 session loads cleanly: %s" % str(load_res))
	assert_eq(s2.player.dao_do_masteries, {str(fire_cids[0]): "fire_cluster_amp"}, "session round-trip preserves player.dao_do_masteries")
	s.shutdown()
	s2.shutdown()

	# Character.validate_dict() rejects every malformed dao_do_masteries payload.
	var valid_base: Dictionary = c_pop.to_dict()
	var bad_payloads: Array = [
		["non-Dictionary Array", ["fire_cluster_amp"]],
		["non-Dictionary String", "fire_cluster_amp"],
		["non-integer cluster key", {"abc": "fire_cluster_amp"}],
		["negative cluster key", {"-1": "fire_cluster_amp"}],
		["float non-int cluster key", {"12.5": "fire_cluster_amp"}],
		["empty mastery id string", {"100": ""}],
		["whitespace mastery id string", {"100": "   "}],
		["non-String mastery id int", {"100": 42}],
	]
	for entry in bad_payloads:
		var mut: Dictionary = valid_base.duplicate(true)
		mut["dao_do_masteries"] = entry[1]
		var err: String = Character.validate_dict(mut)
		assert_true(err != "", "validate_dict rejects %s (got '%s')" % [str(entry[0]), err])


# --- 6. End-to-End GameSession, GameQuery L10n & Pure-Peek, RatingService & cast_ratings.json ------------

func test_session_apply_ended_guard_query_l10n_pure_peek_and_ratings() -> void:
	var gd: GameData = game_data()
	var t: DaoDoTree = _t()
	var fire_cids: Array[int] = _find_clusters_for_group(t, "fire_offense", 2)
	var vit_cids: Array[int] = _find_clusters_for_group(t, "vitality_regen", 1)
	var cid_fire: int = fire_cids[0]
	var cid_fire_2: int = fire_cids[1]
	var cid_vit: int = vit_cids[0]

	var s := track_session(cached_small_session(5510, {
		"mode": "custom", "name": "Tinh Thông Thử", "gender": "male", "origin": "tan_tu",
		"thien_phu": {}, "purities": {"hoa": 80}, "variants": [], "edge": false,
	}))
	s.pending_event = {}
	s.player.realm_index = 3
	s.player.stage = 0
	s.player.level = Ladder.stage_first_level(gd, 3, 0)
	s.player.level_peak = s.player.level
	s.player.tree_nodes.append(DaoDoMastery.cluster_notables(t, cid_fire)[0])
	s.player.tree_nodes.append(DaoDoMastery.cluster_notables(t, cid_vit)[0])
	s.sync_player()

	# Pure-peek bit-identity on GameQuery.dao_do & GameQuery.dao_do_cluster_mastery (including deep-copy mutation).
	var before_state: String = TestFixtures.state_digest(s)
	var before_rng: int = s.rng.state
	var q_tree: Dictionary = GameQuery.dao_do(s)
	assert_eq(int(q_tree.mastery_budget), 4, "R3 mastery_budget == 4")
	assert_eq(int(q_tree.mastery_spent), 0, "mastery_spent == 0")
	assert_eq(int(q_tree.mastery_remaining), 4, "mastery_remaining == 4")
	assert_eq(Array(q_tree.mastery_budget_by_realm), [0, 1, 2, 4, 8], "query exposes budget curve")
	assert_true(Array(q_tree.unlocked_mastery_clusters).has(cid_fire), "cid_fire listed in unlocked_mastery_clusters")
	assert_true(Array(q_tree.unlocked_mastery_clusters).has(cid_vit), "cid_vit listed in unlocked_mastery_clusters")

	var pending_notable_2: int = DaoDoMastery.cluster_notables(t, cid_fire_2)[0]
	var q_cm: Dictionary = GameQuery.dao_do_cluster_mastery(
		s, cid_fire_2, [pending_notable_2], {str(cid_fire): "fire_cluster_amp"}
	)
	assert_true(bool(q_cm.valid), "cid_fire_2 popover DTO valid")
	assert_true(bool(q_cm.unlocked), "cid_fire_2 unlocked via pending_nodes preview")
	assert_false(bool(q_cm.unlocked_committed), "cid_fire_2 not yet unlocked in committed state")
	assert_eq(int(q_cm.pending_spent), 1, "pending_spent counts staged mastery on cid_fire")
	assert_eq(int(q_cm.remaining_after_plan), 3, "remaining_after_plan == 3")
	var found_taken: bool = false
	for opt_v in Array(q_cm.options):
		var opt_d: Dictionary = opt_v as Dictionary
		if str(opt_d.id) == "fire_cluster_amp":
			found_taken = true
			assert_true(bool(opt_d.taken_elsewhere), "staged fire_cluster_amp on cid_fire marked taken_elsewhere on cid_fire_2")
			assert_false(bool(opt_d.selectable), "taken_elsewhere option not selectable")
			assert_eq(str(opt_d.reason_code), "already_taken_globally")
	assert_true(found_taken, "fire_cluster_amp present in fire_offense popover options")

	# Mutate returned DTOs aggressively -> session state & RNG remain bit-identical.
	(q_tree["masteries"] as Dictionary)["999"] = "hacked"
	(q_tree["unlocked_mastery_clusters"] as Array).clear()
	(q_cm["options"] as Array)[0]["name"] = "MUTATED"
	assert_eq(TestFixtures.state_digest(s), before_state, "GameQuery.dao_do & dao_do_cluster_mastery leave session state bit-identical")
	assert_eq(s.rng.state, before_rng, "GameQuery pure-peek leaves session.rng bit-identical")

	# VI & EN Tier-2 L10n overlay localization via injected Loc; loc == null resolves strictly from base GameData.
	var dto_en: Dictionary = GameQuery.dao_do_cluster_mastery(s, cid_fire, [], {}, TestFixtures.shared_loc("en"))
	var dto_vi: Dictionary = GameQuery.dao_do_cluster_mastery(s, cid_fire, [], {}, TestFixtures.shared_loc("vi"))
	assert_eq(str(dto_en.group_name), "Fire Mastery (Hỏa Đạo Tinh Thông)", "EN group_name from en/dao_do_masteries.json")
	assert_eq(str(dto_vi.group_name), "Hỏa Đạo Tinh Thông", "VI group_name from vi/dao_do_masteries.json")
	assert_eq(Array(dto_en.options).size(), 5, "EN popover lists 5 options")
	assert_eq(Array(dto_vi.options).size(), 5, "VI popover lists 5 options")
	for i in range(5):
		var oe: Dictionary = (dto_en.options as Array)[i] as Dictionary
		var ov: Dictionary = (dto_vi.options as Array)[i] as Dictionary
		assert_true(str(oe.name).strip_edges() != "", "EN option #%d has non-empty name" % i)
		assert_true(str(oe.desc).strip_edges() != "", "EN option #%d has non-empty desc" % i)
		assert_true(str(ov.name).strip_edges() != "", "VI option #%d has non-empty name" % i)
		assert_true(str(ov.desc).strip_edges() != "", "VI option #%d has non-empty desc" % i)
		assert_true(str(ov.name) != str(oe.name), "VI option '%s' name differs from EN" % str(oe.id))
		assert_true(str(ov.desc) != str(oe.desc), "VI option '%s' desc differs from EN" % str(oe.id))

	# When loc == null, GameQuery resolves strictly from base GameData without reading s.llm.language or touching disk.
	var prev_lang: String = s.llm.language
	s.llm.language = "vi"
	var dto_base_vi: Dictionary = GameQuery.dao_do_cluster_mastery(s, cid_fire)
	assert_eq(str(dto_base_vi.group_name), "Fire Mastery (Hỏa Đạo Tinh Thông)", "loc == null resolves base GameData even when s.llm.language='vi'")
	assert_eq(Array(dto_base_vi.options).size(), 5, "loc == null base GameData lists 5 options")
	assert_eq(str(((dto_base_vi.options as Array)[0] as Dictionary).name), "Blazing Confluence (Liệt Hỏa Hội Tụ)", "loc == null option 0 name from base GameData")
	s.llm.language = "en"
	var dto_base_en: Dictionary = GameQuery.dao_do_cluster_mastery(s, cid_fire)
	assert_eq(str(dto_base_en.group_name), "Fire Mastery (Hỏa Đạo Tinh Thông)", "loc == null resolves base GameData when s.llm.language='en'")
	s.llm.language = prev_lang

	# End-to-end GameSession.tree_mastery_apply: commits, logs WorldDB event, bumps state_revision.
	var rev_before: int = s.state_revision
	var res_ok: Dictionary = s.tree_mastery_apply([{"cluster_id": cid_fire, "mastery_id": "fire_cluster_amp"}])
	assert_true(bool(res_ok.ok), "tree_mastery_apply commits valid pick: %s" % str(res_ok))
	assert_eq(int(res_ok.spent), 1, "total spent == 1")
	assert_eq(int(res_ok.remaining), 3, "remaining == 3")
	assert_eq(int(res_ok.budget), 4, "budget == 4")
	assert_eq(str((res_ok.masteries as Dictionary).get(str(cid_fire), "")), "fire_cluster_amp")
	assert_true(str(res_ok.get("world_event_id", "")) != "", "WorldDB dao_do_mastery event logged")
	assert_true(s.state_revision > rev_before, "state_revision bumped on tree_mastery_apply")

	var q_after: Dictionary = GameQuery.dao_do(s)
	assert_eq(int(q_after.mastery_spent), 1, "GameQuery.dao_do reflects spent == 1")
	assert_eq(int(q_after.mastery_remaining), 3, "GameQuery.dao_do reflects remaining == 3")
	assert_eq(str((q_after.masteries as Dictionary).get(str(cid_fire), "")), "fire_cluster_amp")

	# Blocking modal guard rejects mutation without changing masteries.
	s.pending_event = {"id": "test_guard", "choices": []}
	var res_modal: Dictionary = s.tree_mastery_apply([{"cluster_id": cid_vit, "mastery_id": "vitality_blood_sea"}])
	assert_false(bool(res_modal.ok), "tree_mastery_apply rejected while pending_event active")
	assert_false(s.player.dao_do_masteries.has(str(cid_vit)), "pending_event guard leaves masteries untouched")
	s.pending_event = {}

	# "ended" playthrough guard rejects mutation with reason_code == "life_ended".
	s.playthrough_status = KarmicRules.STATUS_ENDED
	var res_ended: Dictionary = s.tree_mastery_apply([{"cluster_id": cid_vit, "mastery_id": "vitality_blood_sea"}])
	assert_false(bool(res_ended.ok), "tree_mastery_apply rejected when playthrough_status == 'ended'")
	assert_eq(str(res_ended.reason_code), "life_ended", "ended guard reason_code == 'life_ended'")
	assert_false(s.player.dao_do_masteries.has(str(cid_vit)), "ended guard leaves masteries untouched")
	s.shutdown()

	# RatingService.build_sig: bit-identical when empty, sensitive when non-empty.
	var db_r := WorldDB.new()
	var rs := RatingService.new(gd, db_r)
	var npc := _char_at_realm({"hoa": 70.0}, 2)
	npc.id = "sig_test_npc"
	var p_rec: Dictionary = npc.to_dict()
	assert_false(p_rec.has("dao_do_masteries"), "NPC rec omits empty dao_do_masteries")
	var sig_absent: String = rs.build_sig(p_rec)
	p_rec["dao_do_masteries"] = {}
	assert_eq(rs.build_sig(p_rec), sig_absent, "build_sig is bit-identical for absent vs empty dao_do_masteries")
	p_rec["dao_do_masteries"] = {str(cid_fire): "fire_cluster_amp"}
	var sig_m1: String = rs.build_sig(p_rec)
	assert_true(sig_m1 != sig_absent, "build_sig changes when non-empty dao_do_masteries added")
	p_rec["dao_do_masteries"] = {str(cid_fire): "fire_resist_pen"}
	var sig_m2: String = rs.build_sig(p_rec)
	assert_true(sig_m2 != sig_m1, "build_sig changes when mastery_id changes")

	# cast_ratings.json 1,895/1,895 digest validity under shipped npc_use: true.
	# TestFixtures.game_data() preserves every file and selective world_generation field hashed by cast_asset_digest().
	var shipped: GameData = gd
	assert_true(DaoDoMastery.npc_use(shipped), "shipped dao_do_masteries.json has npc_use: true")
	assert_true(RatingService.cast_asset_files(shipped).has(DaoDoMastery.DATA_FILE), "cast_asset_files includes dao_do_masteries while npc_use == true")
	var pre: Dictionary = shipped.file(RatingService.CAST_RATINGS_FILE)
	var shipped_digest: String = RatingService.cast_asset_digest(shipped)
	assert_eq(str(pre.get("asset_digest", "")), shipped_digest, "cast_ratings.json asset_digest matches shipped data under npc_use: true")
	assert_eq(int(pre.get("count", 0)), 1895, "cast_ratings.json count == 1,895")
	assert_eq((pre.get("entries", {}) as Dictionary).size(), 1895, "cast_ratings.json has 1,895/1,895 entries")

	# Verify toggling npc_use -> false in a cloned GameData excludes dao_do_masteries and changes cast_asset_digest.
	var gd_off: GameData = TestFixtures.mutable_game_data(
		{DaoDoMastery.DATA_FILE: {"npc_use": false}},
		shipped
	)
	assert_false(DaoDoMastery.npc_use(gd_off), "cloned GameData has npc_use == false")
	assert_false(RatingService.cast_asset_files(gd_off).has(DaoDoMastery.DATA_FILE), "cast_asset_files excludes dao_do_masteries when npc_use == false")
	assert_true(RatingService.cast_asset_digest(gd_off) != shipped_digest, "cast_asset_digest changes when npc_use toggles to false")

	# Verify deterministic NPC Cluster Mastery allocation under shipped npc_use: true:
	# - Trúc Cơ (realm 1) NPC stays at 0 Masteries (generation + stage-up fast path).
	# - Kết Đan (realm 2) NPC deterministically allocates > 0 valid Masteries (<= npc_budget_by_realm[peak_realm]),
	#   and growing into Nguyên Anh (realm 3) unlocks its next Mastery slot cleanly.
	var db_n1 := WorldDB.new()
	var db_n2 := WorldDB.new()
	var bg_n1 := BuildGenerator.new(shipped, t, db_n1)
	var bg_n2 := BuildGenerator.new(shipped, t, db_n2)
	var r_r1 := RandomNumberGenerator.new()
	r_r1.seed = 4101
	var pid_r1: String = bg_n1.create_person(r_r1, {
		"realm_index": 1,
		"stage": 2,
		"archetype": "kiem_tu",
		"linh_can": {"elements": {"kim": 75.0, "tho": 45.0}},
		"tree_alloc_budget_ms": 0.0,
	})
	var rec_r1: Dictionary = db_n1.get_record("people", pid_r1)
	assert_false(rec_r1.has("dao_do_masteries"), "Trúc Cơ (realm 1) NPC omits empty dao_do_masteries on creation")
	rec_r1["stage"] = 3
	var su_r1: Dictionary = bg_n1.on_stage_up(pid_r1, "npc_m_seed", 40, true, 0.0)
	assert_true(bool(su_r1.ok), "Trúc Cơ stage-up succeeds on native fast path")
	var rec_r1_after: Dictionary = db_n1.get_record("people", pid_r1)
	assert_eq((rec_r1_after.get("dao_do_masteries", {}) as Dictionary).size(), 0, "Trúc Cơ NPC stays at 0 Masteries after stage-up")

	var npc_r2_opts := {
		"id": "npc_mastery_det_r2",
		"realm_index": 2,
		"stage": 0,
		"archetype": "phap_tu",
		"linh_can": {"elements": {"hoa": 80.0, "moc": 50.0}},
		"tree_alloc_budget_ms": 0.0,
	}
	var r_a := RandomNumberGenerator.new()
	var r_b := RandomNumberGenerator.new()
	r_a.seed = 4202
	r_b.seed = 4202
	var pid_r2a: String = bg_n1.create_person(r_a, npc_r2_opts.duplicate(true))
	var pid_r2b: String = bg_n2.create_person(r_b, npc_r2_opts.duplicate(true))
	var c_r2a := Character.from_dict(db_n1.get_record("people", pid_r2a))
	var c_r2b := Character.from_dict(db_n2.get_record("people", pid_r2b))
	var npc_curve: Array = DaoDoMastery.npc_budget_by_realm(shipped)
	var cap_r2: int = int(npc_curve[DaoDoMastery.peak_realm(c_r2a, shipped)])
	assert_true(c_r2a.dao_do_masteries.size() > 0, "Kết Đan NPC allocates > 0 Masteries under shipped npc_use: true")
	assert_true(c_r2a.dao_do_masteries.size() <= cap_r2, "Kết Đan NPC Masteries (%d) <= npc_budget_by_realm[2] (%d)" % [c_r2a.dao_do_masteries.size(), cap_r2])
	assert_eq(c_r2a.dao_do_masteries, c_r2b.dao_do_masteries, "Kết Đan NPC Mastery allocation is deterministic across identical seeds")
	for raw_ck in c_r2a.dao_do_masteries:
		var m_cid: int = int(str(raw_ck))
		var m_id: String = str(c_r2a.dao_do_masteries[raw_ck])
		assert_true(DaoDoMastery.is_cluster_unlocked(c_r2a, t, m_cid), "NPC Mastery cluster #%d has >= 1 allocated notable" % m_cid)
		assert_eq(DaoDoMastery.option_group(shipped, m_id), DaoDoMastery.cluster_group(t, m_cid), "NPC Mastery '%s' matches cluster #%d group" % [m_id, m_cid])

	# Growing the Kết Đan NPC within realm 2 stays capped; advancing to Nguyên Anh (realm 3) unlocks slot #2.
	var rec_r2a: Dictionary = db_n1.get_record("people", pid_r2a)
	rec_r2a["stage"] = 1
	var su_r2: Dictionary = bg_n1.on_stage_up(pid_r2a, "npc_m_seed", 44, true, 0.0)
	assert_true(bool(su_r2.ok), "Kết Đan within-realm stage-up succeeds")
	assert_eq((db_n1.get_record("people", pid_r2a).get("dao_do_masteries", {}) as Dictionary).size(), cap_r2,
		"Kết Đan NPC remains capped at %d Mastery across within-realm stage-up" % cap_r2)

	rec_r2a = db_n1.get_record("people", pid_r2a)
	rec_r2a["realm_index"] = 3
	rec_r2a["stage"] = 0
	var su_r3: Dictionary = bg_n1.on_stage_up(pid_r2a, "npc_m_seed", 48, true, 0.0)
	assert_true(bool(su_r3.ok), "Nguyên Anh stage-up allocates new Mastery slot when unspent budget opens")
	var c_r3 := Character.from_dict(db_n1.get_record("people", pid_r2a))
	var cap_r3: int = int(npc_curve[DaoDoMastery.peak_realm(c_r3, shipped)])
	assert_eq(cap_r3, 2, "Nguyên Anh npc_budget_by_realm[3] == 2")
	assert_eq(c_r3.dao_do_masteries.size(), cap_r3, "Growing Kết Đan NPC into Nguyên Anh fills 2nd Mastery slot")
	var seen_r3_ids: Dictionary = {}
	for raw_ck3 in c_r3.dao_do_masteries:
		var m_cid3: int = int(str(raw_ck3))
		var m_id3: String = str(c_r3.dao_do_masteries[raw_ck3])
		assert_false(seen_r3_ids.has(m_id3), "NPC Mastery '%s' globally unique across clusters" % m_id3)
		seen_r3_ids[m_id3] = true
		assert_true(DaoDoMastery.is_cluster_unlocked(c_r3, t, m_cid3), "R3 NPC Mastery cluster #%d has >= 1 allocated notable" % m_cid3)
		assert_eq(DaoDoMastery.option_group(shipped, m_id3), DaoDoMastery.cluster_group(t, m_cid3), "R3 NPC Mastery '%s' matches cluster #%d group" % [m_id3, m_cid3])


# --- 7. Unallocate / Respec Guard & Point Conservation ---------------------------------------------------

func test_unallocate_mastery_guards_target_resolution_and_point_conservation() -> void:
	var gd: GameData = game_data()
	var t: DaoDoTree = _t()
	var fire_cids: Array[int] = _find_clusters_for_group(t, "fire_offense", 1)
	var vit_cids: Array[int] = _find_clusters_for_group(t, "vitality_regen", 1)
	var cid_fire: int = fire_cids[0]
	var cid_vit: int = vit_cids[0]

	var c := _char_at_realm({"hoa": 75.0}, 3) # R3 -> 4 Mastery Points
	c.linh_thach = 50000
	c.tree_nodes.append(DaoDoMastery.cluster_notables(t, cid_fire)[0])
	c.tree_nodes.append(DaoDoMastery.cluster_notables(t, cid_vit)[0])

	# 1. Missing context, unallocated, negative, empty, and unknown target IDs are rejected cleanly.
	var chk_null: Dictionary = DaoDoMastery.can_unallocate_mastery(null, cid_fire, gd, t)
	assert_false(bool(chk_null.ok), "null character rejected")
	assert_eq(str(chk_null.reason_code), "missing_context")
	for bad_target in [cid_fire, -1, 999999, "", "unknown_mastery_xyz"]:
		var chk_bad: Dictionary = DaoDoMastery.can_unallocate_mastery(c, bad_target, gd, t)
		assert_false(bool(chk_bad.ok), "unallocated/invalid target '%s' rejected" % str(bad_target))
		assert_eq(str(chk_bad.reason_code), "not_allocated", "reason_code == not_allocated for '%s'" % str(bad_target))

	# 2. Allocate 2 masteries and verify point conservation across cluster_id, mastery_id, and group_id unallocation.
	var total_pts: int = DaoDoMastery.points_total(c, gd)
	assert_eq(total_pts, 4, "R3 total Mastery Points == 4")
	var app: Dictionary = DaoDoMastery.apply_masteries(c, gd, t, [
		{"cluster_id": cid_fire, "mastery_id": "fire_cluster_amp"},
		{"cluster_id": cid_vit, "mastery_id": "vitality_blood_sea"},
	])
	assert_true(bool(app.ok), "2 masteries allocated")
	assert_eq(DaoDoMastery.points_spent(c) + DaoDoMastery.points_unspent(c, gd), total_pts, "points conserved after allocation")

	# Disabled reallocation blocks can_unallocate_mastery.
	var gd_locked: GameData = TestFixtures.mutable_game_data(
		{DaoDoMastery.DATA_FILE: {"allow_reallocate": false}},
		gd
	)
	var chk_dis: Dictionary = DaoDoMastery.can_unallocate_mastery(c, cid_fire, gd_locked, t)
	assert_false(bool(chk_dis.ok), "allow_reallocate=false blocks unallocation")
	assert_eq(str(chk_dis.reason_code), "reallocate_disabled")

	# Insufficient LT fails without mutating allocated masteries.
	var fee: int = DaoDoMastery.reallocate_cost_lt(c, gd)
	if fee > 0:
		c.linh_thach = fee - 1
		var u_poor: Dictionary = DaoDoMastery.unallocate_mastery(c, cid_fire, gd, null, false, t)
		assert_false(bool(u_poor.ok), "insufficient LT blocks unallocation")
		assert_eq(str(u_poor.reason_code), "insufficient_linh_thach")
		assert_eq(DaoDoMastery.points_spent(c), 2, "failed unallocation preserves allocated masteries")

	# Missing respec pill fails closed when use_pill == true.
	var u_nopill: Dictionary = DaoDoMastery.unallocate_mastery(c, cid_fire, gd, WorldDB.new(), true, t)
	assert_false(bool(u_nopill.ok), "use_pill=true without pill fails closed")
	assert_eq(str(u_nopill.reason_code), "no_respec_pill")
	assert_eq(DaoDoMastery.points_spent(c), 2, "failed pill unallocation preserves allocated masteries")

	# Unallocate first by cluster_id (int), then second by mastery_id (string), verifying strict point conservation.
	c.linh_thach = 50000
	var u1: Dictionary = DaoDoMastery.unallocate_mastery(c, cid_fire, gd, null, false, t)
	assert_true(bool(u1.ok), "unallocate by cluster_id succeeds")
	assert_eq(DaoDoMastery.points_spent(c), 1, "spent drops 2 -> 1")
	assert_eq(DaoDoMastery.points_unspent(c, gd), 3, "unspent rises 2 -> 3")
	assert_eq(DaoDoMastery.points_spent(c) + DaoDoMastery.points_unspent(c, gd), total_pts, "points conserved after unallocate #1")
	assert_eq(c.linh_thach, 50000 - fee, "reallocate fee deducted once")

	var u2: Dictionary = DaoDoMastery.unallocate_mastery(c, "vitality_blood_sea", gd, null, false, t)
	assert_true(bool(u2.ok), "unallocate by mastery_id succeeds")
	assert_eq(DaoDoMastery.points_spent(c), 0, "spent drops 1 -> 0")
	assert_eq(DaoDoMastery.points_unspent(c, gd), total_pts, "all Mastery Points restored")

	# Re-allocate and resolve via group_id ("fire_offense").
	assert_true(bool(DaoDoMastery.apply_masteries(c, gd, t, [{"cluster_id": cid_fire, "mastery_id": "fire_cluster_amp"}]).ok))
	var chk_grp: Dictionary = DaoDoMastery.can_unallocate_mastery(c, "fire_offense", gd, t)
	assert_true(bool(chk_grp.ok), "group_id resolves allocated cluster cleanly")
	assert_eq(int(chk_grp.cluster_id), cid_fire, "group_id matched cid_fire")
	var u3: Dictionary = DaoDoMastery.unallocate_mastery(c, "fire_offense", gd, null, false, t)
	assert_true(bool(u3.ok), "unallocate by group_id succeeds")
	assert_eq(DaoDoMastery.points_spent(c), 0, "group_id unallocation restores point cleanly")
