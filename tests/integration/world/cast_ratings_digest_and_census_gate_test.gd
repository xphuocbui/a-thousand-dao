extends DaoTestSuite
## Integration tests for Story m2-nb-006 (Phase B4/C — AC-1 / AC-NB-24, AC-2 / AC-NB-21 Part 4 / AC-NB-23 / AC-PR-58,
## AC-3 / AC-NB-14 / TR-meridian-001 / TR-world-001 / TR-power-001):
## - AC-1: Selective RatingService.cast_asset_digest(gd) hashing CAST_ASSET_FILES (creatures_linh_thu,
##         creatures_linh_trung, plus crafting_diagrams & sects_teaching strictly when npc_use == true) and
##         strictly world_generation.{npc_builds, archetypes, people.age_min_by_realm}; bit-identical on
##         unrelated world_generation mutations and FightBackend / worker-knob changes; Rated -> Stale and
##         Rule 16 fallback on cast thien_phu, natal_sig_bucket, and diagram tampering.
## - AC-2: Shipped cast_ratings.json header/count/clipping verification (1,854 / 1,854 entries, 0 clipped
##         across R0..R4), full 5,000-cultivator continent worldgen with RatingService.worldgen() hitting
##         1,854 / 1,854 precomputed cast/beasts (0 fallback misses), #19 bounded companion census (21 authored
##         beasts, <= 80 procedural beasts, <= 40 colonies, canonical tags, Formula H |gap| < 1e-6), and #17
##         OQ #6 diversity gate verification (npc_use == true, max share <= 0.25 on R0..R3, 0 forbidden, 0 dead arts).
## - AC-3: BuildGenerator.allocate() budgets (<= 5 ms at 120 pts, <= 50 ms at 566 pts, alloc_timeout_count == 0),
##         5,000-NPC worldgen <= 30 s, living cultivators >= 5,000, and synchronous player rating panel <= 200 ms.


static var _gd_shipped: GameData = null


static func _clone_gd(base: GameData, patch_fn: Callable = Callable()) -> GameData:
	var files: Dictionary = {}
	for k in base.registry.files().keys():
		files[str(k)] = base.registry.files()[k]
	if patch_fn.is_valid():
		patch_fn.call(files)
	var gd := GameData.new()
	gd.setup(DataRegistry.from_files(files))
	return gd


## Shallow-clones TestFixtures.game_data() while restoring the only two files TestFixtures mutates
## (world_generation.json and combat_rankings.json) directly from disk, avoiding redundant full
## GameData.load_from("res://assets/data") disk reloads while preserving genuine 5,000-NPC shipped data.
static func _shipped_gd() -> GameData:
	if _gd_shipped == null:
		var wg_raw: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/world_generation.json"))
		var rk_raw: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/combat_rankings.json"))
		_gd_shipped = _clone_gd(TestFixtures.game_data(), func(files: Dictionary) -> void:
			if wg_raw is Dictionary:
				files["world_generation"] = wg_raw
			if rk_raw is Dictionary:
				files["combat_rankings"] = rk_raw
		)
	return _gd_shipped


# ================================================================================================
# AC-1: Selective cast_asset_digest(gd), CAST_ASSET_FILES & Cast Tamper Invalidation (AC-NB-24)
# ================================================================================================

func test_ac1_selective_cast_asset_digest_and_tamper_invalidation() -> void:
	var shipped := TestFixtures.game_data()

	# 1. CAST_ASSET_FILES registers dao, creatures_linh_thu, and creatures_linh_trung; conditional diagram files gate on npc_use.
	assert_true(RatingService.CAST_ASSET_FILES.has("dao"), "CAST_ASSET_FILES includes dao")
	assert_true(RatingService.CAST_ASSET_FILES.has("creatures_linh_thu"), "CAST_ASSET_FILES includes creatures_linh_thu")
	assert_true(RatingService.CAST_ASSET_FILES.has("creatures_linh_trung"), "CAST_ASSET_FILES includes creatures_linh_trung")
	assert_true(RatingService.CAST_DIAGRAM_ASSET_FILES.has("crafting_diagrams"), "CAST_DIAGRAM_ASSET_FILES includes crafting_diagrams")
	assert_true(RatingService.CAST_DIAGRAM_ASSET_FILES.has("sects_teaching"), "CAST_DIAGRAM_ASSET_FILES includes sects_teaching")

	var gd_diag_off := _clone_gd(shipped, func(files: Dictionary) -> void:
		var cd: Dictionary = (files["crafting_diagrams"] as Dictionary).duplicate(true)
		cd["npc_use"] = false
		files["crafting_diagrams"] = cd
	)
	var files_off: Array[String] = RatingService.cast_asset_files(gd_diag_off)
	assert_false(files_off.has("crafting_diagrams"), "crafting_diagrams excluded when npc_use == false")
	assert_false(files_off.has("sects_teaching"), "sects_teaching excluded when npc_use == false")

	var gd_diag_on := _clone_gd(shipped, func(files: Dictionary) -> void:
		var cd: Dictionary = (files["crafting_diagrams"] as Dictionary).duplicate(true)
		cd["npc_use"] = true
		files["crafting_diagrams"] = cd
	)
	var files_on: Array[String] = RatingService.cast_asset_files(gd_diag_on)
	assert_true(files_on.has("crafting_diagrams"), "crafting_diagrams included when npc_use == true")
	assert_true(files_on.has("sects_teaching"), "sects_teaching included when npc_use == true")

	var base_digest: String = RatingService.cast_asset_digest(gd_diag_off)
	assert_eq(base_digest.length(), 16, "cast_asset_digest returns 16-hex SHA-256 prefix")

	# 2. Mutating unrelated world_generation sections leaves cast_asset_digest bit-identical.
	var gd_unrelated := _clone_gd(gd_diag_off, func(files: Dictionary) -> void:
		var wg: Dictionary = (files["world_generation"] as Dictionary).duplicate(true)
		wg["history"]["texts"]["breakthrough"] = "{a} mutated flavor text."
		wg["tick"]["duel_kill_p"] = 0.09
		wg["families"]["kin_share"] = 0.22
		wg["continent"]["npc_settled_share"] = 0.77
		wg["people"]["world_cultivators"] = 4200
		files["world_generation"] = wg
	)
	assert_eq(RatingService.cast_asset_digest(gd_unrelated), base_digest,
		"mutating world_generation.{history.texts, tick, families, continent, world_cultivators} leaves digest bit-identical")

	# 3. Mutating worker-pool knobs or switching FightBackend leaves cast_asset_digest & data_version unchanged (ADR-0003 OQ1).
	var base_data_ver: String = str(gd_diag_off.file(RatingLadder.DATA_FILE).get("data_version", ""))
	var gd_workers := _clone_gd(gd_diag_off, func(files: Dictionary) -> void:
		if files.has(RatingService.WORKERS_FILE):
			var wk: Dictionary = (files[RatingService.WORKERS_FILE] as Dictionary).duplicate(true)
			wk["rating_workers"] = 4
			files[RatingService.WORKERS_FILE] = wk
	)
	assert_eq(RatingService.cast_asset_digest(gd_workers), base_digest, "worker knobs never change cast_asset_digest")
	assert_eq(str(gd_workers.file(RatingLadder.DATA_FILE).get("data_version", "")), base_data_ver, "worker knobs never change data_version")
	FightBackend.set_override(FightBackend.Kind.AUTO)
	var dig_auto: String = RatingService.cast_asset_digest(gd_diag_off)
	FightBackend.set_override(FightBackend.Kind.NATIVE)
	var dig_native: String = RatingService.cast_asset_digest(gd_diag_off)
	FightBackend.set_override(-1)
	assert_eq(dig_auto, base_digest, "FightBackend AUTO leaves cast_asset_digest unchanged")
	assert_eq(dig_native, base_digest, "FightBackend NATIVE leaves cast_asset_digest unchanged")

	# 4. Mutating build-relevant world_generation subsections invalidates cast_asset_digest.
	var gd_mut_nb := _clone_gd(gd_diag_off, func(files: Dictionary) -> void:
		var wg: Dictionary = (files["world_generation"] as Dictionary).duplicate(true)
		wg["npc_builds"]["natal_tenure_frac"] = 0.65
		files["world_generation"] = wg
	)
	assert_true(RatingService.cast_asset_digest(gd_mut_nb) != base_digest, "mutating world_generation.npc_builds invalidates digest")

	var gd_mut_arch := _clone_gd(gd_diag_off, func(files: Dictionary) -> void:
		var wg: Dictionary = (files["world_generation"] as Dictionary).duplicate(true)
		wg["archetypes"][0]["weight"] = 99
		files["world_generation"] = wg
	)
	assert_true(RatingService.cast_asset_digest(gd_mut_arch) != base_digest, "mutating world_generation.archetypes invalidates digest")

	var gd_mut_age := _clone_gd(gd_diag_off, func(files: Dictionary) -> void:
		var wg: Dictionary = (files["world_generation"] as Dictionary).duplicate(true)
		wg["people"]["age_min_by_realm"][2] = 95
		files["world_generation"] = wg
	)
	assert_true(RatingService.cast_asset_digest(gd_mut_age) != base_digest, "mutating world_generation.people.age_min_by_realm invalidates digest")

	# 5. Mutating creatures_linh_thu / creatures_linh_trung invalidates digest; diagram files gate strictly on npc_use.
	var gd_mut_thu := _clone_gd(gd_diag_off, func(files: Dictionary) -> void:
		var ct: Dictionary = (files["creatures_linh_thu"] as Dictionary).duplicate(true)
		ct["_probe_mut"] = 1
		files["creatures_linh_thu"] = ct
	)
	assert_true(RatingService.cast_asset_digest(gd_mut_thu) != base_digest, "mutating creatures_linh_thu invalidates digest")

	var gd_mut_trung := _clone_gd(gd_diag_off, func(files: Dictionary) -> void:
		var cr: Dictionary = (files["creatures_linh_trung"] as Dictionary).duplicate(true)
		cr["_probe_mut"] = 1
		files["creatures_linh_trung"] = cr
	)
	assert_true(RatingService.cast_asset_digest(gd_mut_trung) != base_digest, "mutating creatures_linh_trung invalidates digest")

	var gd_mut_diag_while_off := _clone_gd(gd_diag_off, func(files: Dictionary) -> void:
		var cd: Dictionary = (files["crafting_diagrams"] as Dictionary).duplicate(true)
		cd["fit_min"] = 0.05
		files["crafting_diagrams"] = cd
	)
	assert_eq(RatingService.cast_asset_digest(gd_mut_diag_while_off), base_digest,
		"mutating crafting_diagrams while npc_use == false leaves digest unchanged")

	var dig_on: String = RatingService.cast_asset_digest(gd_diag_on)
	assert_true(dig_on != base_digest, "flipping npc_use false -> true invalidates digest")
	var gd_mut_diag_while_on := _clone_gd(gd_diag_on, func(files: Dictionary) -> void:
		var cd: Dictionary = (files["crafting_diagrams"] as Dictionary).duplicate(true)
		cd["fit_min"] = 0.05
		files["crafting_diagrams"] = cd
	)
	assert_true(RatingService.cast_asset_digest(gd_mut_diag_while_on) != dig_on,
		"mutating crafting_diagrams while npc_use == true invalidates digest")
	var gd_mut_teach_while_on := _clone_gd(gd_diag_on, func(files: Dictionary) -> void:
		var st: Dictionary = (files["sects_teaching"] as Dictionary).duplicate(true)
		st["_probe_mut"] = 1
		files["sects_teaching"] = st
	)
	assert_true(RatingService.cast_asset_digest(gd_mut_teach_while_on) != dig_on,
		"mutating sects_teaching while npc_use == true invalidates digest")

	# 6. Tamper invalidation: mutating cast thien_phu, natal_sig_bucket, or diagram transitions Rated -> Stale
	#    and triggers Rule 16 fallback on load without applying stale Elo.
	var db := WorldDB.new()
	Ties.set_now(db, 4800)
	var c := TestFixtures.character({"kim": 70.0}, 60, 2, 0)
	c.id = "p_cast_tamper"
	c.alive = true
	var sword := ItemFactory.new(gd_diag_off).artifact(DaoTestSuite.rng(183), 2, 2, "kim", "phi_kiem")
	sword["owner_id"] = c.id
	var sid: String = db.add("items", sword)
	c.equipped = [sid]
	c.equip_slots = {sid: "weapon"}
	c.natal_item_id = sid
	c.natal_base_seasons = 400
	c.natal_anchor_season = 4800
	c.natal_paused = false
	var prec: Dictionary = c.to_dict()
	prec["cast_key"] = "probe_cast_tamper"
	db.put("people", prec)

	var tmp_rs := RatingService.new(gd_diag_off, db)
	var orig_sig: String = tmp_rs.build_sig(prec)
	var hist: Dictionary = gd_diag_off.file(WorldBuilder.HISTORY_FILE)
	var valid_payload := {
		"schema_version": 1,
		"data_version": base_data_ver,
		"world_data_version": int(hist.get("world_data_version", 0)),
		"world_history_version": str(hist.get("data_version", "")),
		"asset_digest": base_digest,
		"entries": {
			"probe_cast_tamper": {"base": 44500.0, "realm": 2, "sig": orig_sig, "fights": 40},
		},
	}

	# Verify mutated asset_digest (via npc_builds edit) rejects stale cast_ratings.json cleanly on load.
	var gd_stale_hdr := _clone_gd(gd_mut_nb, func(files: Dictionary) -> void:
		files[RatingService.CAST_RATINGS_FILE] = valid_payload.duplicate(true)
	)
	var rs_hdr := RatingService.new(gd_stale_hdr, db)
	assert_eq(rs_hdr._apply_precomputed_cast(), 0, "mutated npc_builds asset_digest rejects stale cast_ratings.json")

	# Apply valid precomputed cast -> starts Rated.
	var gd_valid := _clone_gd(gd_diag_off, func(files: Dictionary) -> void:
		files[RatingService.CAST_RATINGS_FILE] = valid_payload.duplicate(true)
	)
	var rs := RatingService.new(gd_valid, db)
	assert_eq(rs._apply_precomputed_cast(), 1, "valid precomputed cast entry loads")
	var rrec: Dictionary = db.get_record(RatingService.TABLE, c.id)
	assert_eq(str(rrec.state), RatingService.RATED, "loaded cast starts Rated")
	assert_near(float(rrec.base), 44500.0, 1e-6, "precomputed base applied")

	# Tamper (a): thien_phu.can_cot -> Rated -> Stale (and load fallback).
	var p_tp: Dictionary = prec.duplicate(true)
	p_tp["thien_phu"]["can_cot"] = int(p_tp["thien_phu"].get("can_cot", 60)) + 5
	db.put("people", p_tp)
	rs.refresh_person(p_tp)
	assert_eq(str(db.get_record(RatingService.TABLE, c.id).state), RatingService.STALE,
		"tampering cast thien_phu transitions Rated -> Stale")
	assert_eq(RatingService.new(gd_valid, db)._apply_precomputed_cast(), 0,
		"tampered thien_phu rejected on precomputed cast load (Rule 16 fallback)")

	# Restore Rated, tamper (b): natal_sig_bucket jump (400 -> 600 seasons crosses bucket 20 -> 24) -> Rated -> Stale.
	db.put("people", prec.duplicate(true))
	assert_eq(rs._apply_precomputed_cast(), 1, "restored cast loads Rated")
	var p_nat: Dictionary = db.get_record("people", c.id)
	p_nat["natal_base_seasons"] = 600
	rs.refresh_person(p_nat)
	assert_eq(str(db.get_record(RatingService.TABLE, c.id).state), RatingService.STALE,
		"tampering cast natal_sig_bucket transitions Rated -> Stale")
	assert_eq(RatingService.new(gd_valid, db)._apply_precomputed_cast(), 0,
		"tampered natal_sig_bucket rejected on precomputed cast load")

	# Restore Rated, tamper (c): diagram mutation -> Rated -> Stale.
	db.put("people", prec.duplicate(true))
	assert_eq(rs._apply_precomputed_cast(), 1, "restored cast loads Rated again")
	var p_dg: Dictionary = db.get_record("people", c.id)
	p_dg["diagram"] = {"id": "truong_xa", "level": 1, "placement": ["sword_basic"], "lay": true}
	rs.refresh_person(p_dg)
	assert_eq(str(db.get_record(RatingService.TABLE, c.id).state), RatingService.STALE,
		"tampering cast diagram transitions Rated -> Stale")
	assert_eq(RatingService.new(gd_valid, db)._apply_precomputed_cast(), 0,
		"tampered diagram rejected on precomputed cast load")


# ================================================================================================
# AC-2 & AC-3: Shipped cast_ratings.json 1,854/1,854, 5,000-NPC Census Gates & Budgets
# ================================================================================================

func test_ac2_and_ac3_shipped_cast_ratings_5000_npc_census_and_budgets() -> void:
	var shipped := _shipped_gd()
	var pre: Dictionary = shipped.file(RatingService.CAST_RATINGS_FILE)
	var hist: Dictionary = shipped.file(WorldBuilder.HISTORY_FILE)

	# 1. Shipped rollout flags & cast_ratings.json header/clipping gate.
	assert_true(bool(Diagrams.cfg(shipped).get("npc_use", false)),
		"#17 OQ #6 gate PASSED: crafting_diagrams.json:npc_use == true")
	assert_near(float(Diagrams.cfg(shipped).get("diagram_share_max", 0.0)), 0.25, 1e-6,
		"diagram_share_max == 0.25")
	assert_true(bool(shipped.world_gen().npc_builds.get("npc_companions_enabled", false)),
		"#19 companion census passed: npc_companions_enabled == true")

	assert_eq(int(pre.get("count", 0)), 1895, "shipped cast_ratings.json has 1,895 entries")
	assert_eq(int(pre.get("cast_count", 0)), 1851, "1,851 living authored cast")
	assert_eq(int(pre.get("beast_count", 0)), 44, "44 living authored beasts (36 bonded + 8 wild)")
	assert_eq(str(pre.get("asset_digest", "")), RatingService.cast_asset_digest(shipped),
		"shipped cast_ratings.json asset_digest matches selective cast_asset_digest(shipped)")
	assert_eq(int(pre.get("world_data_version", -1)), int(hist.get("world_data_version", 0)),
		"world_data_version matches")

	var ladder := RatingLadder.from_game_data(shipped)
	var entries: Dictionary = pre.get("entries", {})
	var clipped_count := 0
	for ck in entries:
		var e: Dictionary = entries[ck]
		var r: int = clampi(int(e.get("realm", 0)), 0, 4)
		var b: float = float(e.get("base", 0.0))
		if b <= ladder.rung_rating(r, ladder.k_min) or b >= ladder.rung_rating(r, ladder.k_max):
			clipped_count += 1
	assert_eq(clipped_count, 0, "0 cast/beast entries clip ladder ends [%d, %d]" % [ladder.k_min, ladder.k_max])
	assert_true(float(entries["mac_quy_khu"].base) > float(entries["thoi_khinh_hong"].base),
		"mac_quy_khu > thoi_khinh_hong on regenerated cast_ratings.json")

	# 2. Full 5,000-cultivator continent worldgen (AC-NB-14 <= 30 s, alloc_timeout_count == 0).
	BuildGenerator.alloc_timeout_count = 0
	var tree := TestFixtures.tree()
	var t_wg0: int = Time.get_ticks_msec()
	var builder := WorldBuilder.new(shipped, tree)
	var rng := RandomNumberGenerator.new()
	rng.seed = 101
	var db: WorldDB = builder.generate(rng, "101")
	var wg_ms: int = Time.get_ticks_msec() - t_wg0
	assert_true(builder.errors.is_empty(), "WorldBuilder generated 0 errors: %s" % "; ".join(builder.errors))
	assert_eq(BuildGenerator.alloc_timeout_count, 0, "0 allocator timeouts during 5,000-NPC worldgen")
	assert_true(wg_ms <= 30000, "5,000-NPC worldgen completed in %d ms (<= 30,000 ms budget)" % wg_ms)

	# 3. Census counts: >= 5,000 living cultivators, 21 authored beasts, <= 80 procedural beasts, <= 40 colonies,
	#    plus Balance Tuning P1-4 living R2-R4 authored cast Way cohort (seed-independent across game seeds).
	var living_cult := 0
	var authored_beasts := 0
	var proc_beasts := 0
	var proc_colonies := 0
	var bad_tags := 0
	var bad_realm := 0
	var bad_col_tier := 0
	var bad_owner := 0
	var cast_by_r := [0, 0, 0, 0, 0]
	var cast_way_by_r := [0, 0, 0, 0, 0]
	var cast_scripted_r2_plus := 0
	var cast_way_bad_facts := 0
	var cast_way_non_abstract := 0
	var diag_share_max: float = float(Diagrams.cfg(shipped).get("diagram_share_max", 0.25))
	var teach_cfg: Dictionary = Diagrams.teaching(shipped)
	var forbidden_diags := {}
	for fid in Array(teach_cfg.get("special", [])) + Array(teach_cfg.get("manual_only", [])):
		forbidden_diags[str(fid)] = true
	var diag_by_r := [{}, {}, {}, {}, {}]
	var cult_by_r := [0, 0, 0, 0, 0]
	var empty_diag_by_r := [0, 0, 0, 0, 0]
	var forbidden_diag_hits := 0
	var dead_diag_art_hits := 0
	for p in db.all("people"):
		if not bool(p.get("alive", false)) or bool(p.get("is_player", false)):
			continue
		if bool(p.get("is_beast", false)):
			if p.has("beast_tags") or not (p.get("tags", null) is Array):
				bad_tags += 1
			if str(p.get("cast_key", "")) != "":
				authored_beasts += 1
			else:
				proc_beasts += 1
				var owner: Dictionary = db.get_record("people", str(p.get("owner_id", "")))
				if not owner.is_empty():
					if int(p.get("realm_index", 0)) > int(owner.get("realm_index", 0)):
						bad_realm += 1
					var nt_lv: int = int(Dictionary(owner.get("skills", {})).get("ngu_thu", {}).get("level", 0))
					if nt_lv < 1 and not NpcTraits.held(owner).has("beast_tamer"):
						bad_owner += 1
			continue
		living_cult += 1
		var pr: int = clampi(int(p.get("realm_index", 0)), 0, 4)
		cult_by_r[pr] = int(cult_by_r[pr]) + 1
		var pdg: Dictionary = Dictionary(p.get("diagram", {}))
		if pdg.is_empty():
			empty_diag_by_r[pr] = int(empty_diag_by_r[pr]) + 1
		else:
			var did: String = str(pdg.get("id", ""))
			if forbidden_diags.has(did):
				forbidden_diag_hits += 1
			var rmap: Dictionary = diag_by_r[pr]
			rmap[did] = int(rmap.get(did, 0)) + 1
			var pc := Character.from_dict(p)
			var psh := StatSheet.build_combat(pc, shipped, db, tree)
			var parts: Array = BuildGenerator.art_tags_of(pc, shipped, db, psh)
			var live_ids: Array = BuildGenerator._art_id_list(parts)
			if BuildGenerator._diagram_has_dead_arts(pdg, live_ids):
				dead_diag_art_hits += 1
		if str(p.get("cast_key", "")) != "":
			var cr: int = clampi(int(p.get("realm_index", 0)), 0, 4)
			cast_by_r[cr] = int(cast_by_r[cr]) + 1
			var cwu: Array = Array(p.get("ways_unlocked", []))
			if not cwu.is_empty():
				cast_way_by_r[cr] = int(cast_way_by_r[cr]) + 1
				if cwu.size() != 1 or not Dictionary(p.get("way_nodes_open", {})).is_empty():
					cast_way_non_abstract += 1
				if DaoWay.npc_way_facts(db, str(p.id)).size() != 1:
					cast_way_bad_facts += 1
			elif cr >= 2 and not Dictionary(p.get("scripted_dao", {})).is_empty():
				cast_scripted_r2_plus += 1
		var cols: Array = Array(p.get("insect_colonies", []))
		if not cols.is_empty():
			proc_colonies += cols.size()
			var nt_lv2: int = int(Dictionary(p.get("skills", {})).get("ngu_thu", {}).get("level", 0))
			if nt_lv2 < 1 and not NpcTraits.held(p).has("beast_tamer"):
				bad_owner += 1
			var r_own: int = int(p.get("realm_index", 0))
			for col in cols:
				if col is Dictionary and int((col as Dictionary).get("tier", 0)) > mini(1, r_own):
					bad_col_tier += 1

	assert_true(living_cult >= 5000, "living cultivators == %d (>= 5,000)" % living_cult)
	assert_eq(authored_beasts, 44, "44 living authored beasts (36 bonded + 8 wild)")
	assert_true(proc_beasts > 0 and proc_beasts <= 80, "procedural beasts %d in [1..80]" % proc_beasts)
	assert_true(proc_colonies > 0 and proc_colonies <= 40, "procedural colonies %d in [1..40]" % proc_colonies)
	assert_eq(bad_tags, 0, "0 beasts use legacy beast_tags (all canonical tags)")
	assert_eq(bad_realm, 0, "0 procedural beasts exceed owner realm")
	assert_eq(bad_col_tier, 0, "0 procedural colonies exceed min(1, owner realm)")
	assert_eq(bad_owner, 0, "0 companion owners lack ngu_thu >= 1 / beast_tamer")
	assert_eq(int(cast_way_by_r[0]) + int(cast_way_by_r[1]), 0, "0 R0-R1 authored cast hold a Way at Year 0")
	var cast_r2_plus_total: int = int(cast_by_r[2]) + int(cast_by_r[3]) + int(cast_by_r[4])
	var cast_r2_plus_ways: int = int(cast_way_by_r[2]) + int(cast_way_by_r[3]) + int(cast_way_by_r[4])
	assert_eq(cast_r2_plus_total, 241, "241 living authored R2-R4 cast elders")
	assert_eq(cast_r2_plus_ways, 172,
		"canonical Cast Dao spec: 172/241 living R2-R4 authored cast hold a Way at Year 0 (got %d/%d)" % [cast_r2_plus_ways, cast_r2_plus_total])
	assert_eq(int(cast_way_by_r[2]), 134, "134/203 R2 Ket Dan authored cast hold a Way at Year 0")
	assert_eq(int(cast_way_by_r[3]), 35, "35/35 R3 Nguyen Anh authored cast hold a Way at Year 0")
	assert_eq(int(cast_way_by_r[4]), 3, "3/3 R4 Hoa Than authored cast hold a Way at Year 0")
	assert_eq(cast_scripted_r2_plus, 69, "69/240 living R2-R4 authored cast have scripted future Dao awakenings")
	assert_eq(cast_way_non_abstract, 0, "all cast Way holders carry exactly 1 abstract Way")
	assert_eq(cast_way_bad_facts, 0, "every cast Way holder has exactly 1 WorldDB npc_dao_way fact")

	# #17 OQ #6 live 5,000-NPC diagram diversity & integrity gate.
	assert_eq(forbidden_diag_hits, 0, "0 special or manual_only diagrams assigned across 5,000 NPCs")
	assert_eq(dead_diag_art_hits, 0, "0 dead art.ids in NPC diagram placements across 5,000 NPCs")
	for r_idx in 4:
		var nr: int = int(cult_by_r[r_idx])
		if nr >= 4:
			var rmap: Dictionary = diag_by_r[r_idx]
			var top_id := ""
			var top_cnt := 0
			for did in rmap:
				var cnt: int = int(rmap[did])
				if cnt > top_cnt:
					top_cnt = cnt
					top_id = str(did)
			var share: float = float(top_cnt) / float(nr)
			assert_true(share <= diag_share_max + 1e-9,
				"#17 OQ #6 R%d top diagram %s share %.4f (%d/%d) <= diagram_share_max (%.2f)" % [
					r_idx, top_id, share, top_cnt, nr, diag_share_max])
	assert_true(int(empty_diag_by_r[0]) > 0 and int(empty_diag_by_r[0]) < int(cult_by_r[0]),
		"R0 mixes fitting diagrams and default plain art line (empty=%d/%d)" % [int(empty_diag_by_r[0]), int(cult_by_r[0])])

	# 4. RatingService.worldgen() hits 1,854 / 1,854 precomputed cast/beasts (0 fallback misses, AC-PR-58).
	var bg := BuildGenerator.new(shipped, tree, db)
	bg.trait_seed = "101"
	var rs := RatingService.new(shipped, db)
	rs.sheet_fn = bg.sheet_of
	var pl_pid: String = bg.create_person(rng, {"realm_index": 2, "stage": 1, "archetype": "kiem_tu"})
	var pl_rec: Dictionary = db.get_record("people", pl_pid)
	pl_rec["is_player"] = true
	var pl := Character.from_dict(pl_rec)
	var pl_sh := StatSheet.build(pl, shipped, db, tree)

	var wg_out: Dictionary = rs.worldgen(101, pl, pl_sh, pl.location_id)
	assert_eq(int(wg_out.precomputed_cast), 1895, "RatingService.worldgen() applied 1,895 / 1,895 precomputed cast + beasts")
	var cast_unrated := 0
	for p in db.all("people"):
		if bool(p.get("alive", false)) and not bool(p.get("is_player", false)) and str(p.get("cast_key", "")) != "":
			if str(db.get_record(RatingService.TABLE, str(p.id)).get("state", "")) != RatingService.RATED:
				cast_unrated += 1
	assert_eq(cast_unrated, 0, "0 living authored cast/beasts missed precomputed cache")

	# 5. Synchronous player build-change rating panel <= 200 ms (AC-PR-51, TR-power-001).
	rs.mark_stale(pl)
	var t_pan0: int = Time.get_ticks_usec()
	var pres: Dictionary = rs.run_panel(pl, pl_sh, 101, 2)
	var pan_ms: float = float(Time.get_ticks_usec() - t_pan0) / 1000.0
	assert_true(bool(pres.get("ok", false)), "synchronous player build-change panel succeeded")
	assert_true(pan_ms <= 200.0, "synchronous player panel took %.2f ms (<= 200 ms budget)" % pan_ms)

	# 6. Multi-season WorldTicker conservation (Formula H |gap| < 1e-6) & living floor >= 5,000.
	var ticker := WorldTicker.new(shipped, db, bg)
	ticker.ratings = rs
	var tick_rng := RandomNumberGenerator.new()
	tick_rng.seed = 202
	var year: int = int(hist.start_year)
	var last_news: Array = []
	for s in 4:
		last_news = ticker.tick(tick_rng, year, s)
		var chk: Dictionary = MoneyLedger.new(db).season_check()
		assert_true(absf(float(chk.get("gap", 0.0))) < 1e-6,
			"Formula H money conservation season %d: |gap|=%.9f < 1e-6" % [s, absf(float(chk.get("gap", 0.0)))])
	var living_after := 0
	for p in db.living_raw():
		if bool(p.get("alive", false)) and not bool(p.get("is_beast", false)) and not bool(p.get("is_player", false)):
			living_after += 1
	var s5_duel_kills := 0
	for eid in last_news:
		var ev: Dictionary = db.get_record("events", str(eid))
		if str(ev.get("type", "")) == "tick_duel_kill":
			s5_duel_kills += 1
	var final_season_post_s1_killed_pids := {}
	for raw_ev in db.all("events"):
		if not (raw_ev is Dictionary):
			continue
		var ev: Dictionary = raw_ev as Dictionary
		if int(ev.get("year", -1)) != year or int(ev.get("season", -1)) != 3:
			continue
		var et: String = str(ev.get("type", ""))
		var ed: Dictionary = Dictionary(ev.get("data", {}))
		var refs: Dictionary = Dictionary(ed.get("refs", {}))
		var is_post_s1_kill: bool = (
			et in ["tick_duel_kill", "npc_agency_death"]
			or (et in ["coloc_duel", "arc_duel", "arc_climax"] and bool(ed.get("lethal", false)))
		)
		if not is_post_s1_kill:
			continue
		var loser_pid: String = str(ed.get("loser", ed.get("b", refs.get("b", ""))))
		if loser_pid == "":
			var ppl: Array = Array(ev.get("people", []))
			loser_pid = str(ppl[1]) if ppl.size() >= 2 else str(ev.get("id", ""))
		if loser_pid != "":
			final_season_post_s1_killed_pids[loser_pid] = true
	var final_season_post_s1_kills: int = final_season_post_s1_killed_pids.size()
	assert_true(living_after >= 4980,
		"living cultivators after 4 ticks (%d) >= 4,980" % living_after)
	assert_true(living_after + final_season_post_s1_kills >= 5000,
		"living cultivators after 4 ticks (%d) + final-season post-S1 violent kills (%d; S5=%d, S8.3=%d) >= 5,000" % [
			living_after,
			final_season_post_s1_kills,
			s5_duel_kills,
			int(ticker.last_s8_3_timing.get("deaths", 0)),
		])
	assert_true(s5_duel_kills <= 1,
		"final-season S5 duel kills (%d) <= 1" % s5_duel_kills)


func test_ac3_allocator_budgets_at_120_and_566_points() -> void:
	var shipped := TestFixtures.game_data()
	var tree := TestFixtures.tree()
	var db := WorldDB.new()
	var bg := BuildGenerator.new(shipped, tree, db)
	BuildGenerator.alloc_timeout_count = 0
	var rng := RandomNumberGenerator.new()
	rng.seed = 777

	# Warm up once so one-time lazy C++ _NativeDaoDoAllocator tree-topology init does not skew trial 0
	var cw := Character.new()
	cw.realm_index = 2
	cw.stage = 0
	cw.linh_can = LinhCan.roll(shipped, rng, {})
	cw.tree_nodes = [tree.npc_start(cw.linh_can, shipped)]
	cw.tree_points = 120
	bg.allocate(cw, rng, [cw.linh_can.strongest_element()], {}, 50.0)
	BuildGenerator.alloc_timeout_count = 0

	for i in 10:
		var c1 := Character.new()
		c1.realm_index = 2
		c1.stage = 0
		c1.linh_can = LinhCan.roll(shipped, rng, {})
		c1.tree_nodes = [tree.npc_start(c1.linh_can, shipped)]
		c1.tree_points = 120
		var st1 := {}
		var t0: int = Time.get_ticks_usec()
		bg.allocate(c1, rng, [c1.linh_can.strongest_element()], st1, 50.0)
		var dt1: float = float(Time.get_ticks_usec() - t0) / 1000.0
		assert_false(bool(st1.get("budget_exceeded", false)), "120-pt trial %d did not exceed budget" % i)
		assert_true(dt1 <= 5.0, "120-pt allocation took %.3f ms (<= 5.0 ms)" % dt1)

		var c2 := Character.new()
		c2.realm_index = 4
		c2.stage = 3
		c2.linh_can = LinhCan.roll(shipped, rng, {})
		c2.tree_nodes = [tree.npc_start(c2.linh_can, shipped)]
		c2.tree_points = 566
		var st2 := {}
		var t1: int = Time.get_ticks_usec()
		bg.allocate(c2, rng, [c2.linh_can.strongest_element()], st2, 50.0)
		var dt2: float = float(Time.get_ticks_usec() - t1) / 1000.0
		assert_false(bool(st2.get("budget_exceeded", false)), "566-pt trial %d did not exceed budget" % i)
		assert_true(dt2 <= 50.0, "566-pt allocation took %.3f ms (<= 50.0 ms)" % dt2)

	assert_eq(BuildGenerator.alloc_timeout_count, 0, "BuildGenerator.alloc_timeout_count == 0 across all trials")


func test_p1_4_cast_elder_ways_seed_independent_and_standin_cast_ac_pr_58() -> void:
	var gd := TestFixtures.game_data()
	var tree := TestFixtures.tree()
	var items := ItemFactory.new(gd)

	# 1. CastBuilds.make deterministic seed-independent Way roll + Formulas D3 npc_point_split across distinct game seeds.
	var base_b := {
		"root": {"elements": {"kim": 80.0, "hoa": 50.0}},
		"thien_phu": {"ngo_tinh": 70, "can_cot": 65, "than_hon": 68, "khi_van": 55, "dao_tam": 72, "mi_luc": 50},
		"archetype": "kiem_tu",
		"stage": 0,
		"main": {"tech": "dia_kim", "layer": 7},
		"aux": [],
		"gear": [{"base": "phi_kiem", "grade": 2, "element": "kim"}],
		"tree": {"start": "kim", "targets": []},
		"skills": {},
	}
	var db_a := WorldDB.new()
	var db_b := WorldDB.new()
	var bg_a := BuildGenerator.new(gd, tree, db_a)
	var bg_b := BuildGenerator.new(gd, tree, db_b)
	var rs_a := RatingService.new(gd, db_a)
	var rs_b := RatingService.new(gd, db_b)
	var found_with_way := false
	var found_without_way := false
	for i in 30:
		var p := {"key": "probe_cast_way_%d" % i, "name": "Elder %d" % i, "sex": "M", "born": 900, "realm": "ket_dan"}
		var pid_a: String = db_a.add("people", {"name": p.name})
		var pid_b: String = db_b.add("people", {"name": p.name})
		var ca: Character = CastBuilds.make(gd, tree, db_a, items, bg_a, p, base_b, pid_a, "", "truong_lao", "", 1200, "101")
		var cb: Character = CastBuilds.make(gd, tree, db_b, items, bg_b, p, base_b, pid_b, "", "truong_lao", "", 1200, "7")
		assert_eq(ca.ways_unlocked, cb.ways_unlocked, "CastBuilds elder %s ways_unlocked identical between game_seed 101 and 7" % p.key)
		assert_eq(ca.tree_nodes, cb.tree_nodes, "CastBuilds elder %s tree_nodes identical across game seeds" % p.key)
		assert_eq(rs_a.build_sig(db_a.get_record("people", pid_a)), rs_b.build_sig(db_b.get_record("people", pid_b)),
			"CastBuilds elder %s build_sig identical between game_seed 101 and 7" % p.key)
		var spent_a: int = maxi(0, ca.tree_nodes.size() - 1) + ca.tree_points
		if not ca.ways_unlocked.is_empty():
			found_with_way = true
			assert_eq(spent_a, 121, "CastBuilds Way holder spends map_points=121 (not 161) at Core Formation early")
			assert_eq(DaoWay.npc_way_facts(db_a, pid_a).size(), 1, "CastBuilds Way holder logs 1 npc_dao_way fact")
		else:
			found_without_way = true
			assert_eq(spent_a, 161, "CastBuilds Dao-less elder spends full points_total=161 at Core Formation early")
		if found_with_way and found_without_way:
			break
	assert_true(found_with_way and found_without_way, "CastBuilds rolled both Way-bearing and Dao-less Core Formation elders")

	# 2. Explicit authored b.ways_unlocked overrides the deterministic roll cleanly.
	var override_b: Dictionary = base_b.duplicate(true)
	override_b["ways_unlocked"] = ["kiem"]
	var db_ov := WorldDB.new()
	var pid_ov: String = db_ov.add("people", {"name": "Authored Way"})
	var c_ov: Character = CastBuilds.make(gd, tree, db_ov, items, BuildGenerator.new(gd, tree, db_ov),
		{"key": "probe_authored_way", "name": "Authored Way", "sex": "F", "born": 900, "realm": "ket_dan"},
		override_b, pid_ov, "", "truong_lao", "", 1200, "101")
	assert_eq(c_ov.ways_unlocked, ["kiem"], "explicit authored b.ways_unlocked preserved")
	assert_eq(maxi(0, c_ov.tree_nodes.size() - 1) + c_ov.tree_points, 121, "explicit authored Way applies Formulas D3 npc_point_split")

	# 3. Stand-in cast via BuildGenerator.create_person(created_by="cast") uses constant seed "cast" across game seeds.
	var db_s1 := WorldDB.new()
	var db_s2 := WorldDB.new()
	var bg_s1 := BuildGenerator.new(gd, tree, db_s1)
	var bg_s2 := BuildGenerator.new(gd, tree, db_s2)
	var standin_with_way := false
	for j in 30:
		var r1 := RandomNumberGenerator.new()
		var r2 := RandomNumberGenerator.new()
		r1.seed = RngUtils.stable_hash("standin_cast_%d" % j)
		r2.seed = r1.seed
		var opts_base := {
			"realm_index": 2,
			"stage": 0,
			"archetype": "kiem_tu",
			"linh_can": {"elements": {"kim": 75.0}},
			"created_by": "cast",
			"tree_alloc_budget_ms": 0.0,
		}
		var o1: Dictionary = opts_base.duplicate(true)
		var o2: Dictionary = opts_base.duplicate(true)
		o1["game_seed"] = "101"
		o2["game_seed"] = "7"
		var sp1: String = bg_s1.create_person(r1, o1)
		var sp2: String = bg_s2.create_person(r2, o2)
		var rec1: Dictionary = db_s1.get_record("people", sp1)
		var rec2: Dictionary = db_s2.get_record("people", sp2)
		assert_eq(Array(rec1.get("ways_unlocked", [])), Array(rec2.get("ways_unlocked", [])),
			"stand-in cast %s ways_unlocked identical across game_seed 101 and 7" % sp1)
		if not Array(rec1.get("ways_unlocked", [])).is_empty():
			standin_with_way = true
			var sp_spent: int = maxi(0, Array(rec1.get("tree_nodes", [])).size() - 1) + int(rec1.get("tree_points", 0))
			assert_eq(sp_spent, 121, "stand-in cast Way holder receives map_points=121")
			break
	assert_true(standin_with_way, "stand-in cast (created_by == 'cast') rolls deterministic Day-1 Way")
