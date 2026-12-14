extends DaoTestSuite
## Permanent regression gate for lower-realm NPC breakthrough & Đạo Đồ growth fixes
## (production/qa/npc-breakthrough-growth-audit-2026-12-10.md, Ranks 1-6).
##
## Verifies across real LK -> TC -> KD and TC -> KD -> NA breakthroughs (seed = 0, cast-only world):
##   1. 28/28 LK/TC canonical_dao cast preserve exact canonical_dao at Kết Đan (including 11/11 Heroines).
##   2. 0 combat compile errors at +1 and +2 (incl. 3-beast Tier-A ta_thanh_loan with not has_capability(17)).
##   3. tan_dao_anh preserves idle-cloud-reflection-canon & cloud-in-the-pool across KD & NA.
##   4. lam_chieu_loan, hua_van_cung, and all 11 Heroines take 0 unauthored greedy keystones.
##   5. 0 displaced named/unique/ward relics; Heroines with combat named relics attune a named/unique Natal.
##   6. 100% GDScript <-> C++ NativeDaoDoAllocator parity under build-aware profiles & multi-beast Cap #17 guard.

const _NativeDaoDoAllocator = preload("res://src/gameplay/dao_do/native_dao_do_allocator.gd")
const SEED_INT := 0
const SEED_STR := "0"

const HEROINES := [
	"yen_thinh_dang",
	"lieu_binh_lan",
	"tham_chieu_anh",
	"ninh_da_dang",
	"vuong_kim_tri",
	"kim_ngoc_khe",
	"ly_hong_sa",
	"trieu_xich_ha",
	"bach_ngung_lo",
	"do_thanh_tieu",
	"hua_thai_diep",
]

const SPOTLIGHT_CAST := [
	"ta_thanh_loan",
	"tan_dao_anh",
	"lam_chieu_loan",
	"hua_van_cung",
	"doan_hi_hoa",
	"ky_ngao_mai",
	"cu_van_ly",
]

const SIGNATURE_RELIC_WATCH := {
	"vuong_kim_tri": "s2c-d2-shadow-ledger-brush",
	"ninh_da_dang": "s2c-d2-wreck-oil-ferry-lantern",
	"tham_chieu_anh": "s2a-a12-sun-stele-sanctuary-shield",
	"yen_thinh_dang": "s2c-d1-black-lacquer-skiff-lantern",
	"kim_ngoc_khe": "s2c-d2-brook-clear-abacus",
}

const SAFE_SYNERGY_KEYSTONES := {
	"Nirvana": true,
	"Heaven's Eye": true,
	"Fire Feeds Fire": true,
	"Frost Seal": true,
	"Ageless Pine": true,
	"Strangling Vines": true,
	"Water Begets Wood": true,
	"Wood Begets Fire": true,
	"Metal Begets Water": true,
	"Rising Tide": true,
}


static var _cast_world_gd: GameData = null
static var _cast_world_snap: Dictionary = {}
static var _cast_world_by_key: Dictionary = {}


func after_test() -> void:
	BuildGenerator.force_gdscript_allocator = false
	super.after_test()


func _build_cast_world() -> Dictionary:
	var tree: DaoDoTree = TestFixtures.tree()
	if _cast_world_gd == null or _cast_world_snap.is_empty():
		var shipped_gd: GameData = game_data()
		var files_copy: Dictionary = shipped_gd.registry.files().duplicate()
		var wg_copy: Dictionary = shipped_gd.world_gen().duplicate(true)
		wg_copy["people"]["world_cultivators"] = 0
		wg_copy["people"]["world_cultivators_min"] = 0
		if wg_copy.has("npc_builds") and wg_copy["npc_builds"] is Dictionary:
			wg_copy["npc_builds"]["tree_alloc_budget_ms"] = 0.0
		files_copy["world_generation"] = wg_copy
		var build_gd := GameData.new()
		build_gd.setup(DataRegistry.from_files(files_copy))
		build_gd.freeze()
		var builder := WorldBuilder.new(build_gd, tree)
		var r := DaoTestSuite.rng(SEED_INT)
		var db0: WorldDB = builder.generate(r, SEED_STR)
		var by_key0: Dictionary = {}
		for p in db0.living():
			if not (p is Dictionary) or bool((p as Dictionary).get("is_beast", false)):
				continue
			var ck: String = str((p as Dictionary).get("cast_key", ""))
			if ck != "":
				by_key0[ck] = str((p as Dictionary).get("id", ""))
		_cast_world_gd = build_gd
		_cast_world_snap = db0.to_dict(false)
		_cast_world_by_key = by_key0
	var db: WorldDB = WorldDB.from_dict(_cast_world_snap, true, true)
	return {
		"gd": _cast_world_gd,
		"tree": tree,
		"db": db,
		"bg": BuildGenerator.new(_cast_world_gd, tree, db),
		"by_key": _cast_world_by_key.duplicate(),
	}


func _advance_one_realm(
	gd: GameData, db: WorldDB, bg: BuildGenerator, pid: String, now_season_start: int
) -> int:
	var now_s: int = now_season_start
	var rec: Dictionary = db.get_record("people", pid)
	var r0: int = int(rec.get("realm_index", 0))
	var s0: int = int(rec.get("stage", 0))
	var max_st: int = gd.stage_count(r0) - 1
	for st in range(s0 + 1, max_st + 1):
		now_s += 12
		var p: Dictionary = db.get_record("people", pid)
		p["stage"] = st
		p["level"] = Ladder.stage_first_level(gd, r0, st)
		bg.on_stage_up(pid, SEED_STR, now_s, true, 0.0, p)
	var r1: int = r0 + 1
	now_s += 20
	var p_bt: Dictionary = db.get_record("people", pid)
	p_bt["realm_index"] = r1
	p_bt["stage"] = 0
	p_bt["level"] = Ladder.stage_first_level(gd, r1, 0)
	bg.on_breakthrough(pid, SEED_STR, now_s, true, 0.0)
	return now_s


func _compile_check(gd: GameData, db: WorldDB, bg: BuildGenerator, rec: Dictionary) -> Dictionary:
	var c := Character.from_dict(rec)
	var sheet: StatSheet = bg.sheet_of(c)
	var bf: Dictionary = FighterCompiler.character_build_file(c, gd, db, sheet, [], {"for_ranking": true})
	var pay: Dictionary = Diagrams.panel_payload(gd, c, sheet)
	if not pay.is_empty():
		bf["diagram"] = pay
	var cerrs: Array = []
	var prof: RefCounted = (
		FightBackend.compile_build_file(gd, bf, cerrs)
		if FightBackend.get_core() != null
		else FighterCompiler.from_build_file(bf, gd, [], cerrs)
	)
	var art_ids: Array = []
	for a_v in Array(bf.get("arts", [])):
		if a_v is Dictionary:
			art_ids.append(str((a_v as Dictionary).get("lib", (a_v as Dictionary).get("id", ""))))
		else:
			art_ids.append(str(a_v))
	return {"ok": (prof != null and cerrs.is_empty()), "errors": cerrs, "arts": art_ids, "bf": bf}


func _unauthored_keystones(tree: DaoDoTree, rec: Dictionary, authored_targets: Array) -> Array:
	var auth_set: Dictionary = {}
	for t in authored_targets:
		auth_set[int(t)] = true
	var bad: Array = []
	for raw_nid in Array(rec.get("tree_nodes", [])):
		var nid: int = int(raw_nid)
		var nd: Dictionary = tree.node(nid)
		if str(nd.get("kind", "")) == "keystone" and not auth_set.has(nid):
			bad.append("%d:%s" % [nid, str(nd.get("effect", nd.get("name", "")))])
	return bad


func _block_notables(tree: DaoDoTree, rec: Dictionary) -> Array:
	var out: Array = []
	for raw_nid in Array(rec.get("tree_nodes", [])):
		var nid: int = int(raw_nid)
		var nd: Dictionary = tree.node(nid)
		if str(nd.get("kind", "")) != "notable":
			continue
		for m_v in Array(nd.get("mods", [])):
			if m_v is Dictionary:
				var st: String = str((m_v as Dictionary).get("stat", ""))
				if (st == "block_rating" or st == "block_pct") and float((m_v as Dictionary).get("value", 0.0)) > 0.0:
					out.append("%d:%s" % [nid, str(nd.get("name", ""))])
					break
	return out


func _all_keystones(tree: DaoDoTree, rec: Dictionary) -> Array:
	var out: Array = []
	for raw_nid in Array(rec.get("tree_nodes", [])):
		var nid: int = int(raw_nid)
		var nd: Dictionary = tree.node(nid)
		if str(nd.get("kind", "")) == "keystone":
			out.append(str(nd.get("effect", nd.get("name", ""))).split(" (")[0].strip_edges())
	return out


func _find_equipped_named(db: WorldDB, rec: Dictionary, named_id: String) -> Dictionary:
	for raw_iid in Array(rec.get("equipped", [])):
		var it: Dictionary = db.get_record("items", str(raw_iid))
		if str(it.get("named", "")) == named_id:
			return it
	return {}


func _protected_item_ids(db: WorldDB, gd: GameData, rec: Dictionary) -> Array:
	var out: Array = []
	for raw_iid in Array(rec.get("equipped", [])):
		var iid: String = str(raw_iid)
		var it: Dictionary = db.get_record("items", iid)
		if it.is_empty():
			continue
		var is_named: bool = str(it.get("named", "")) != ""
		var is_uniq: bool = bool(it.get("unique", false))
		var is_ward: bool = not Array(it.get("wards", [])).is_empty() or EquipSlots.roles(gd, it).has("ward_gear")
		if is_named or is_uniq or is_ward:
			out.append(iid)
	return out


func test_lower_realm_breakthrough_growth_fixes_and_canonical_dao_preservation() -> void:
	var w: Dictionary = _build_cast_world()
	var gd: GameData = w.gd as GameData
	var tree: DaoDoTree = w.tree as DaoDoTree
	var db: WorldDB = w.db as WorldDB
	var bg: BuildGenerator = w.bg as BuildGenerator
	var by_key: Dictionary = w.by_key as Dictionary
	var wh: Dictionary = gd.file("world_history")
	var cast_builds: Dictionary = wh.get("cast_builds", {})

	# 1. Collect all 28 LK/TC living cast with canonical_dao + 11 Heroines + 4 spotlight cast.
	var canon_expected: Dictionary = {}
	for p_v in Array(wh.get("people", [])):
		if not (p_v is Dictionary):
			continue
		var p: Dictionary = p_v as Dictionary
		if not bool(p.get("alive", false)):
			continue
		var realm_s: String = str(p.get("realm", ""))
		if realm_s != "luyen_khi" and realm_s != "truc_co":
			continue
		var ck: String = str(p.get("key", ""))
		var b: Dictionary = cast_builds.get(ck, {})
		var cd: String = str(b.get("canonical_dao", p.get("canonical_dao", ""))).strip_edges()
		if cd != "":
			var live_id: String = DaoWay.resolve_live_way_id(gd, cd, "")
			assert_true(live_id != "", "%s canonical_dao '%s' must resolve in dao.json" % [ck, cd])
			canon_expected[ck] = live_id
	assert_eq(canon_expected.size(), 28, "exactly 28 LK/TC living cast have canonical_dao")

	var test_set: Dictionary = {}
	for ck in HEROINES:
		test_set[ck] = true
	for ck in SPOTLIGHT_CAST:
		test_set[ck] = true
	for ck in canon_expected.keys():
		test_set[str(ck)] = true
	var test_keys: Array = test_set.keys()
	test_keys.sort()

	var canon_preserved: int = 0
	var compile_failures: Array = []
	var unauthored_ks_failures: Array = []
	var bad_synergy_ks_failures: Array = []
	var displaced_failures: Array = []
	var main_overwrite_failures: Array = []
	var natal_hijack_failures: Array = []
	var tier_raise_failures: Array = []
	var block_notable_failures: Array = []

	for ck in test_keys:
		assert_true(by_key.has(ck), "cast member '%s' must exist in cast-only world" % ck)
		var pid: String = str(by_key[ck])
		var authored_b: Dictionary = cast_builds.get(ck, {})
		var authored_targets: Array = Array(Dictionary(authored_b.get("tree", {})).get("targets", []))
		var rec0: Dictionary = db.get_record("people", pid)
		var orig_main: String = str(rec0.get("main_tech", ""))
		var prot0: Array = _protected_item_ids(db, gd, rec0)
		var is_heroine: bool = HEROINES.has(ck)
		var has_combat_named0: bool = false
		for raw_iid in Array(rec0.get("equipped", [])):
			var it0: Dictionary = db.get_record("items", str(raw_iid))
			if (str(it0.get("named", "")) != "" or bool(it0.get("unique", false))) and (
				float(it0.get("attack", 0.0)) > 0.0 or float(it0.get("defense", 0.0)) > 0.0
			):
				has_combat_named0 = true
				break

		# Capture initial watched signature relic snapshot (for Tier Raising verification)
		var watch_named: String = str(SIGNATURE_RELIC_WATCH.get(ck, ""))
		var watch_snap0: Dictionary = _find_equipped_named(db, rec0, watch_named).duplicate(true) if watch_named != "" else {}
		if watch_named != "":
			assert_false(watch_snap0.is_empty(), "%s must equip watched signature relic '%s' at Y0" % [ck, watch_named])
		var dtt_pendant0: Dictionary = {}
		if ck == "do_thanh_tieu":
			for raw_iid in Array(rec0.get("equipped", [])):
				var it_d: Dictionary = db.get_record("items", str(raw_iid))
				if str(it_d.get("base", "")) == "ngoc_boi" or str(it_d.get("base", "")) == "nhan":
					dtt_pendant0 = it_d.duplicate(true)
					break

		# Live Y0 check: 0 unauthored greedy keystones on all tested cast
		var ks_y0: Array = _unauthored_keystones(tree, rec0, authored_targets)
		var init_ks_cnt: int = _all_keystones(tree, rec0).size()
		if not ks_y0.is_empty():
			unauthored_ks_failures.append("%s@Y0:%s" % [ck, str(ks_y0)])
		if ck == "lam_chieu_loan" or ck == "doan_hi_hoa" or ck == "ky_ngao_mai":
			var bn0: Array = _block_notables(tree, rec0)
			if not bn0.is_empty():
				block_notable_failures.append("%s@Y0:%s" % [ck, str(bn0)])

		# Advance +1 realm
		var now_s: int = _advance_one_realm(gd, db, bg, pid, 0)
		var rec1: Dictionary = db.get_record("people", pid)
		var cc1: Dictionary = _compile_check(gd, db, bg, rec1)
		if not bool(cc1.ok):
			compile_failures.append("%s@+1:%s" % [ck, str(cc1.errors)])
		var r1_idx: int = int(rec1.get("realm_index", 0))
		var ks_p1: Array = _unauthored_keystones(tree, rec1, authored_targets)
		var all_ks1: Array = _all_keystones(tree, rec1)
		if all_ks1.size() > maxi(1, init_ks_cnt):
			bad_synergy_ks_failures.append("%s@+1:too_many_ks(%s)" % [ck, str(all_ks1)])
		if init_ks_cnt >= 1 and not ks_p1.is_empty():
			bad_synergy_ks_failures.append("%s@+1:stacked_on_authored(%s)" % [ck, str(ks_p1)])
		if r1_idx < 2 and not ks_p1.is_empty():
			unauthored_ks_failures.append("%s@+1(r<2):%s" % [ck, str(ks_p1)])
		elif r1_idx >= 2 and not ks_p1.is_empty():
			for raw_k in ks_p1:
				var kshort: String = str(raw_k).split(":")[1].split(" (")[0].strip_edges() if str(raw_k).contains(":") else str(raw_k)
				if not SAFE_SYNERGY_KEYSTONES.has(kshort):
					bad_synergy_ks_failures.append("%s@+1:unsafe_ks(%s)" % [ck, kshort])
		for piid in prot0:
			if not Array(rec1.get("equipped", [])).has(piid):
				displaced_failures.append("%s@+1:%s" % [ck, str(piid)])
		if orig_main != "" and str(rec1.get("main_tech", "")) != orig_main:
			main_overwrite_failures.append("%s@+1:%s->%s" % [ck, orig_main, str(rec1.get("main_tech", ""))])
		if ck == "lam_chieu_loan" or ck == "doan_hi_hoa" or ck == "ky_ngao_mai":
			var bn1: Array = _block_notables(tree, rec1)
			if not bn1.is_empty():
				block_notable_failures.append("%s@+1:%s" % [ck, str(bn1)])

		# If +1 reached Kết Đan, verify canonical_dao immediately
		if r1_idx == 2 and canon_expected.has(ck):
			if Array(rec1.get("ways_unlocked", [])) == [str(canon_expected[ck])]:
				canon_preserved += 1

		# Advance +2 realms
		_advance_one_realm(gd, db, bg, pid, now_s)
		var rec2: Dictionary = db.get_record("people", pid)
		var cc2: Dictionary = _compile_check(gd, db, bg, rec2)
		if not bool(cc2.ok):
			compile_failures.append("%s@+2:%s" % [ck, str(cc2.errors)])
		var r2_idx: int = int(rec2.get("realm_index", 0))
		var ks_p2: Array = _unauthored_keystones(tree, rec2, authored_targets)
		var all_ks2: Array = _all_keystones(tree, rec2)
		if all_ks2.size() > maxi(1, init_ks_cnt):
			bad_synergy_ks_failures.append("%s@+2:too_many_ks(%s)" % [ck, str(all_ks2)])
		if init_ks_cnt >= 1 and not ks_p2.is_empty():
			bad_synergy_ks_failures.append("%s@+2:stacked_on_authored(%s)" % [ck, str(ks_p2)])
		if r2_idx < 2 and not ks_p2.is_empty():
			unauthored_ks_failures.append("%s@+2(r<2):%s" % [ck, str(ks_p2)])
		elif r2_idx >= 2 and not ks_p2.is_empty():
			for raw_k2 in ks_p2:
				var kshort2: String = str(raw_k2).split(":")[1].split(" (")[0].strip_edges() if str(raw_k2).contains(":") else str(raw_k2)
				if not SAFE_SYNERGY_KEYSTONES.has(kshort2):
					bad_synergy_ks_failures.append("%s@+2:unsafe_ks(%s)" % [ck, kshort2])
		for piid in prot0:
			if not Array(rec2.get("equipped", [])).has(piid):
				displaced_failures.append("%s@+2:%s" % [ck, str(piid)])
		if orig_main != "" and str(rec2.get("main_tech", "")) != orig_main:
			main_overwrite_failures.append("%s@+2:%s->%s" % [ck, orig_main, str(rec2.get("main_tech", ""))])
		if ck == "lam_chieu_loan" or ck == "doan_hi_hoa" or ck == "ky_ngao_mai":
			var bn2: Array = _block_notables(tree, rec2)
			if not bn2.is_empty():
				block_notable_failures.append("%s@+2:%s" % [ck, str(bn2)])
		if ck == "lam_chieu_loan":
			assert_false(Array(rec1.get("aux_tech", [])).has("army-breaker-spear"),
				"lam_chieu_loan (Keen Edge) must not take army-breaker-spear at +1")
			assert_false(Array(rec2.get("aux_tech", [])).has("army-breaker-spear"),
				"lam_chieu_loan (Keen Edge) must not take army-breaker-spear at +2")

		# Verify watched Heroine signature relic ascended +2 tiers with bound=true and preserved properties
		if watch_named != "":
			var watch_after: Dictionary = _find_equipped_named(db, rec2, watch_named)
			var exp_tier: int = mini(int(watch_snap0.get("tier", 0)) + 2, mini(r2_idx, 4))
			if int(watch_after.get("tier", -1)) != exp_tier:
				tier_raise_failures.append("%s:%s tier=%d expected=%d" % [ck, watch_named, int(watch_after.get("tier", -1)), exp_tier])
			if not bool(watch_after.get("bound", false)):
				tier_raise_failures.append("%s:%s not bound after tier raise" % [ck, watch_named])
			if watch_after.get("effects", []) != watch_snap0.get("effects", []):
				tier_raise_failures.append("%s:%s effects mutated" % [ck, watch_named])
			if watch_after.get("modifiers", []) != watch_snap0.get("modifiers", []):
				tier_raise_failures.append("%s:%s modifiers mutated" % [ck, watch_named])
			if watch_after.get("arts", []) != watch_snap0.get("arts", []):
				tier_raise_failures.append("%s:%s arts mutated" % [ck, watch_named])
			if float(watch_after.get("attack", 0.0)) + float(watch_after.get("defense", 0.0)) <= float(watch_snap0.get("attack", 0.0)) + float(watch_snap0.get("defense", 0.0)):
				tier_raise_failures.append("%s:%s combat stats did not scale up" % [ck, watch_named])

		# Verify 0/0 jewellery (do_thanh_tieu necklace pendant) is NEVER tier-raised
		if ck == "do_thanh_tieu" and not dtt_pendant0.is_empty():
			var pend_after: Dictionary = db.get_record("items", str(dtt_pendant0.get("id", "")))
			if int(pend_after.get("tier", -1)) != int(dtt_pendant0.get("tier", 0)):
				tier_raise_failures.append("do_thanh_tieu 0/0 jewellery tier changed %d->%d" % [int(dtt_pendant0.get("tier", 0)), int(pend_after.get("tier", -1))])

		# If +2 reached Kết Đan (LK -> TC -> KD), verify canonical_dao now
		if r2_idx == 2 and canon_expected.has(ck):
			if Array(rec2.get("ways_unlocked", [])) == [str(canon_expected[ck])]:
				canon_preserved += 1

		# Heroine Natal priority check: signature named/unique relic beats vanilla rolled weapon
		if is_heroine and has_combat_named0 and r2_idx >= 2:
			var nid_n: String = str(rec2.get("natal_item_id", ""))
			var nit: Dictionary = db.get_record("items", nid_n) if nid_n != "" else {}
			if str(nit.get("named", "")) == "" and not bool(nit.get("unique", false)):
				natal_hijack_failures.append("%s:natal=%s(base=%s)" % [ck, nid_n, str(nit.get("base", ""))])

		# Spotlight assertions
		if ck == "ta_thanh_loan":
			assert_true(Array(rec2.get("beasts", [])).size() > 1, "ta_thanh_loan owns >1 bonded beasts")
			assert_false(Array(rec2.get("capabilities", [])).has(17),
				"ta_thanh_loan (3 beasts) must NEVER open Cap #17 on breakthrough")
		elif ck == "tan_dao_anh":
			assert_eq(str(rec1.get("main_tech", "")), "idle-cloud-reflection-canon",
				"tan_dao_anh keeps idle-cloud-reflection-canon at KD")
			assert_eq(str(rec2.get("main_tech", "")), "idle-cloud-reflection-canon",
				"tan_dao_anh keeps idle-cloud-reflection-canon at NA")
			assert_true((cc1.arts as Array).has("cloud-in-the-pool"),
				"tan_dao_anh keeps cloud-in-the-pool on compiled bar at KD")
			assert_true((cc2.arts as Array).has("cloud-in-the-pool"),
				"tan_dao_anh keeps cloud-in-the-pool on compiled bar at NA")

	assert_eq(canon_preserved, 28, "all 28/28 LK/TC canonical_dao cast must preserve exact Way at Kết Đan")
	assert_eq(compile_failures, [], "0 combat compile errors across all tested cast at +1 and +2")
	assert_eq(unauthored_ks_failures, [], "0 unauthored keystones at Y0 or r < 2 across all tested cast")
	assert_eq(bad_synergy_ks_failures, [], "0 unsafe or stacked (>1) keystones across all tested cast at r >= 2")
	assert_eq(displaced_failures, [], "0 displaced named/unique/ward relics across +1 and +2")
	assert_eq(main_overwrite_failures, [], "0 authored main_tech overwrites across tested cast")
	assert_eq(natal_hijack_failures, [], "Heroines with combat named relics must attune named/unique Natal")
	assert_eq(tier_raise_failures, [], "Breakthrough Tier Raising scales combat signature relics & skips 0/0 jewellery")
	assert_eq(block_notable_failures, [], "Keen Edge cast (lam_chieu_loan/doan_hi_hoa/ky_ngao_mai) open 0 +block notables")


func test_build_aware_allocator_gdscript_native_parity_and_cap17_multi_beast_guard() -> void:
	assert_true(_NativeDaoDoAllocator.is_available(), "Native DaoDoAllocator GDExtension must be available")
	var gd: GameData = game_data()
	var tree: DaoDoTree = TestFixtures.tree()
	var items := ItemFactory.new(gd)

	# 1. Multi-beast Cap #17 guard parity (both GDScript and C++ block Cap #17 when beasts.size() > 1)
	var mini := DaoDoTree.new()
	mini._read({
		"baseline": "v5",
		"starts": {"moc": 1},
		"nodes": [
			{"id": 1, "x": 0.0, "y": 0.0, "kind": "start", "name": "Wood Start", "area": "exact"},
			{"id": 6542, "x": 1.0, "y": 0.0, "kind": "notable", "name": "Beast Soul Union", "area": "el:moc", "cap": 17},
			{"id": 10, "x": -1.0, "y": 0.0, "kind": "small", "name": "Legal Mark", "area": "el:moc"},
		],
		"edges": [[1, 6542], [1, 10]],
	})
	for use_gd in [true, false]:
		BuildGenerator.force_gdscript_allocator = use_gd
		var c_mb := Character.new()
		c_mb.realm_index = 3
		c_mb.linh_can.elements = {"moc": 80.0}
		c_mb.tree_nodes = [1]
		c_mb.tree_points = 5
		c_mb.beasts = ["b1", "b2", "b3"]
		BuildGenerator.new(gd, mini, WorldDB.new()).allocate(c_mb, rng(777), ["moc"], {}, 0.0)
		assert_false(c_mb.has_capability(17), "Cap #17 blocked for 3-beast character (gdscript=%s)" % str(use_gd))
		assert_false(c_mb.tree_nodes.has(6542), "Cap #17 node not opened for 3-beast character (gdscript=%s)" % str(use_gd))
		assert_true(c_mb.tree_nodes.has(10), "legal node opened (gdscript=%s)" % str(use_gd))

	# 2. Full v5 map bit-for-bit parity with real technique + authored cast & procedural build profiles
	var tpl: Dictionary = {}
	for t in gd.cong_phap_file().get("templates", []):
		if str(t.get("id", "")) == "lamp-ward-seal-canon":
			tpl = t
			break
	assert_false(tpl.is_empty(), "lamp-ward-seal-canon template exists")

	for is_cast in [true, false]:
		var db_gd := WorldDB.new()
		var db_nat := WorldDB.new()
		var c_gd := Character.new()
		c_gd.realm_index = 2
		c_gd.stage = 2
		c_gd.linh_can.elements = {"hoa": 85.0}
		c_gd.tree_nodes = [int(tree.starts["hoa"])]
		c_gd.tree_points = 120
		var cp_gd: Dictionary = items.manual_from_template(tpl)
		CongPhap.learn(c_gd, cp_gd)
		c_gd.main_tech = str(cp_gd.tech_id)
		c_gd.techniques[c_gd.main_tech]["layer"] = 9

		var c_nat := Character.from_dict(c_gd.to_dict())
		var opts := {"is_authored_cast": is_cast}
		var rng_gd := RandomNumberGenerator.new()
		rng_gd.seed = 424242
		var rng_nat := RandomNumberGenerator.new()
		rng_nat.seed = 424242

		BuildGenerator.force_gdscript_allocator = true
		BuildGenerator.new(gd, tree, db_gd).allocate(c_gd, rng_gd, ["hoa"], {}, 0.0, opts)
		BuildGenerator.force_gdscript_allocator = false
		BuildGenerator.new(gd, tree, db_nat).allocate(c_nat, rng_nat, ["hoa"], {}, 0.0, opts)

		assert_eq(c_nat.tree_nodes, c_gd.tree_nodes, "build-aware parity tree_nodes (is_cast=%s)" % str(is_cast))
		assert_eq(c_nat.tree_points, c_gd.tree_points, "build-aware parity tree_points (is_cast=%s)" % str(is_cast))
		assert_eq(c_nat.capabilities, c_gd.capabilities, "build-aware parity capabilities (is_cast=%s)" % str(is_cast))
		assert_eq(rng_nat.state, rng_gd.state, "build-aware parity rng.state (is_cast=%s)" % str(is_cast))
		if is_cast:
			var ks_cnt: int = 0
			for nid in c_nat.tree_nodes:
				if str(tree.node(int(nid)).get("kind", "")) == "keystone":
					ks_cnt += 1
			assert_eq(ks_cnt, 0, "authored cast opens 0 greedy keystones during Year-0 allocate()")

	# 3. Full v5 map bit-for-bit parity under Phase 2 flags: Keen Edge (PROF_CLOSED_BLOCK) + allow_synergistic_keystone
	for mode in ["keen_edge_closed_block", "synergy_ks_breakthrough"]:
		var db_gd2 := WorldDB.new()
		var db_nat2 := WorldDB.new()
		var c_gd2 := Character.new()
		c_gd2.realm_index = 2
		c_gd2.stage = 2
		c_gd2.linh_can.elements = {"hoa": 85.0, "kim": 75.0}
		c_gd2.tree_nodes = [int(tree.starts["hoa"])]
		if mode == "keen_edge_closed_block":
			c_gd2.tree_nodes.append(9000) # Keen Edge (closes block)
		c_gd2.tree_points = 120
		var cp_gd2: Dictionary = items.manual_from_template(tpl)
		CongPhap.learn(c_gd2, cp_gd2)
		c_gd2.main_tech = str(cp_gd2.tech_id)
		c_gd2.techniques[c_gd2.main_tech]["layer"] = 9

		var c_nat2 := Character.from_dict(c_gd2.to_dict())
		var opts2 := {"is_authored_cast": true, "allow_synergistic_keystone": (mode == "synergy_ks_breakthrough")}
		var rng_gd2 := RandomNumberGenerator.new()
		rng_gd2.seed = 515151
		var rng_nat2 := RandomNumberGenerator.new()
		rng_nat2.seed = 515151

		BuildGenerator.force_gdscript_allocator = true
		BuildGenerator.new(gd, tree, db_gd2).allocate(c_gd2, rng_gd2, ["hoa", "kim"], {}, 0.0, opts2)
		BuildGenerator.force_gdscript_allocator = false
		BuildGenerator.new(gd, tree, db_nat2).allocate(c_nat2, rng_nat2, ["hoa", "kim"], {}, 0.0, opts2)

		assert_eq(c_nat2.tree_nodes, c_gd2.tree_nodes, "phase2 parity tree_nodes (%s)" % mode)
		assert_eq(c_nat2.tree_points, c_gd2.tree_points, "phase2 parity tree_points (%s)" % mode)
		assert_eq(c_nat2.capabilities, c_gd2.capabilities, "phase2 parity capabilities (%s)" % mode)
		assert_eq(rng_nat2.state, rng_gd2.state, "phase2 parity rng.state (%s)" % mode)
		if mode == "keen_edge_closed_block":
			assert_eq(_block_notables(tree, c_nat2.to_dict()), [], "Keen Edge opens 0 +block notables in parity run")


func test_high_realm_polish_cap6_tu_khong_hac_nien_and_tham_tich_vu() -> void:
	var w: Dictionary = _build_cast_world()
	var gd: GameData = w.gd as GameData
	var tree: DaoDoTree = w.tree as DaoDoTree
	var db: WorldDB = w.db as WorldDB
	var bg: BuildGenerator = w.bg as BuildGenerator
	var by_key: Dictionary = w.by_key as Dictionary

	# 1. Heroine tham_tich_vu: Year-0 main_tech is legally usable, and KD -> NA -> HT never takes bow aux on base:cham
	assert_true(by_key.has("tham_tich_vu"), "tham_tich_vu must exist in cast-only world")
	var ttv_pid: String = str(by_key["tham_tich_vu"])
	var ttv_rec0: Dictionary = db.get_record("people", ttv_pid)
	var ttv_c0 := Character.from_dict(ttv_rec0)
	var ttv_main0: Dictionary = CongPhap.main_entry(ttv_c0)
	assert_false(ttv_main0.is_empty(), "tham_tich_vu must have a legally usable Year-0 main_tech")
	assert_true(CongPhap.usable(ttv_c0, ttv_main0.def), "tham_tich_vu Year-0 main_tech must pass CongPhap.usable()")
	var ttv_cc0: Dictionary = _compile_check(gd, db, bg, ttv_rec0)
	assert_true(bool(ttv_cc0.ok), "tham_tich_vu compiles cleanly at Year-0: %s" % str(ttv_cc0.errors))
	var ttv_s1: int = _advance_one_realm(gd, db, bg, ttv_pid, 0)
	var ttv_rec1: Dictionary = db.get_record("people", ttv_pid)
	var ttv_cc1: Dictionary = _compile_check(gd, db, bg, ttv_rec1)
	assert_true(bool(ttv_cc1.ok), "tham_tich_vu compiles cleanly at NA: %s" % str(ttv_cc1.errors))
	assert_false(Array(ttv_rec1.get("aux_tech", [])).has("whale-line-harpoon"),
		"tham_tich_vu (base:cham needles) must not take bow aux whale-line-harpoon at NA")
	_advance_one_realm(gd, db, bg, ttv_pid, ttv_s1)
	var ttv_rec2: Dictionary = db.get_record("people", ttv_pid)
	var ttv_cc2: Dictionary = _compile_check(gd, db, bg, ttv_rec2)
	assert_true(bool(ttv_cc2.ok), "tham_tich_vu compiles cleanly at HT: %s" % str(ttv_cc2.errors))
	assert_false(Array(ttv_rec2.get("aux_tech", [])).has("whale-line-harpoon"),
		"tham_tich_vu (base:cham needles) must not take bow aux whale-line-harpoon at HT")

	# 2. tu_khong_hac_nien: Keen Edge (forbid_block) NA -> HT has 0 block / no army-breaker-spear & compiles cleanly
	assert_true(by_key.has("tu_khong_hac_nien"), "tu_khong_hac_nien must exist in cast-only world")
	var tk_pid: String = str(by_key["tu_khong_hac_nien"])
	_advance_one_realm(gd, db, bg, tk_pid, 0)
	var tk_rec_ht: Dictionary = db.get_record("people", tk_pid)
	var tk_cc_ht: Dictionary = _compile_check(gd, db, bg, tk_rec_ht)
	assert_true(bool(tk_cc_ht.ok), "tu_khong_hac_nien compiles cleanly at HT: %s" % str(tk_cc_ht.errors))
	assert_false(Array(tk_rec_ht.get("aux_tech", [])).has("army-breaker-spear"),
		"tu_khong_hac_nien (Keen Edge) must not take block aux army-breaker-spear on NA -> HT")
	var tk_c_ht := Character.from_dict(tk_rec_ht)
	var tk_sh_ht: StatSheet = bg.sheet_of(tk_c_ht)
	assert_eq(tk_sh_ht.total("block_rating"), 0.0,
		"tu_khong_hac_nien (Keen Edge) must keep block_rating == 0 on NA -> HT")
	assert_eq(_block_notables(tree, tk_rec_ht), [],
		"tu_khong_hac_nien (Keen Edge) must open 0 +block notables on NA -> HT")

	# 3. Positive Cap #6 (second_tech) breakthrough unlock on a synthetic Chaos-gate NPC
	var items := ItemFactory.new(gd)
	var syn := Character.new()
	syn.id = "test_chaos_cap6_npc"
	syn.name = "Synthetic Chaos Cap6 NPC"
	syn.alive = true
	syn.realm_index = 2
	syn.stage = 3
	syn.level = Ladder.stage_first_level(gd, 2, 3)
	syn.level_peak = syn.level
	syn.archetype = "kiem_tu"
	syn.linh_can.elements = {"kim": 85.0}
	syn.linh_can.road = {"hon_don": 90.0}
	syn.tree_nodes = [int(tree.starts["kim"]), 8219]
	syn.capabilities = [6]
	syn.tree_points = 0
	var main_tpl: Dictionary = {}
	for t in gd.cong_phap_file().get("templates", []):
		if str(t.get("id", "")) == "lone-crane-metal-canon":
			main_tpl = t
			break
	assert_false(main_tpl.is_empty(), "lone-crane-metal-canon template exists")
	var cp_main: Dictionary = items.manual_from_template(main_tpl)
	CongPhap.learn(syn, cp_main)
	syn.main_tech = str(cp_main.tech_id)
	syn.techniques[syn.main_tech]["layer"] = 9
	syn.second_tech = ""
	var syn_rec: Dictionary = syn.to_dict()
	db.put("people", syn_rec)
	# Advance KD s3 -> NA s0 breakthrough
	var p_bt: Dictionary = db.get_record("people", syn.id)
	p_bt["realm_index"] = 3
	p_bt["stage"] = 0
	p_bt["level"] = Ladder.stage_first_level(gd, 3, 0)
	var bt_res: Dictionary = bg.on_breakthrough(syn.id, SEED_STR, 20, true, 0.0)
	assert_true(bool(bt_res.get("ok", false)), "synthetic Cap #6 breakthrough succeeds")
	var syn_after_rec: Dictionary = db.get_record("people", syn.id)
	var syn_after := Character.from_dict(syn_after_rec)
	assert_true(syn_after.has_capability(6), "synthetic Chaos-gate NPC retains Capability #6")
	assert_true(syn_after.second_tech != "", "Cap #6 breakthrough populates second_tech")
	assert_true(syn_after.second_tech != syn_after.main_tech, "second_tech is distinct from main_tech")
	var sec_entry: Dictionary = syn_after.techniques.get(syn_after.second_tech, {})
	assert_false(sec_entry.is_empty(), "second_tech exists in techniques dictionary")
	assert_true(CongPhap.usable(syn_after, sec_entry.def), "populated second_tech is legally usable")
	var syn_cc: Dictionary = _compile_check(gd, db, bg, syn_after_rec)
	assert_true(bool(syn_cc.ok), "synthetic Cap #6 NPC compiles cleanly after breakthrough: %s" % str(syn_cc.errors))

	# 4. Symmetric remnant-next-movement guard: wutong-dawn-breath LK (kha_thanh_mieu) must not take shao-remnant-score without Unbroken Measure
	if by_key.has("kha_thanh_mieu"):
		var ktm_pid: String = str(by_key["kha_thanh_mieu"])
		var ktm_s1: int = _advance_one_realm(gd, db, bg, ktm_pid, 0)
		_advance_one_realm(gd, db, bg, ktm_pid, ktm_s1)
		var ktm_rec2: Dictionary = db.get_record("people", ktm_pid)
		assert_false(Array(ktm_rec2.get("aux_tech", [])).has("shao-remnant-score"),
			"kha_thanh_mieu (no Unbroken Measure) must not take shao-remnant-score on LK -> TC -> KD")
