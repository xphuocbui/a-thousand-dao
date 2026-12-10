extends SceneTree
## High-Realm NPC Breakthrough & Growth Path 100% Census Audit Runner.
##
## Builds the deterministic cast world (WorldBuilder, seed 0, zero random cultivators,
## wall-clock tree budget disabled), selects 100% of living Kết Đan (r = 2) and
## Nguyên Anh (r = 3) non-beast cast characters, advances every KD character through
## remaining KD stages -> Nguyên Anh s0 (+1) -> remaining NA stages -> Hóa Thần s0 (+2)
## and every NA character through remaining NA stages -> Hóa Thần s0 (+1) via real
## BuildGenerator.on_stage_up() + on_breakthrough() calls, computes live post-breakthrough
## Elo via native FightBackend.run_panels_batch, and exports Year-0 / +1 / +2 snapshots
## to production/qa/npc_high_realm_breakthrough_snapshots.json.
##
## Usage:
##   C:/Godot/Godot_v4.7.1-stable_win64_console.exe --headless --path . --script res://tools/qa/audit_high_realm_breakthrough_growth.gd

const OUT_PATH := "res://production/qa/npc_high_realm_breakthrough_snapshots.json"
const SEED_INT := 0
const SEED_STR := "0"
const REALM_IDS := ["luyen_khi", "truc_co", "ket_dan", "nguyen_anh", "hoa_than"]


func _init() -> void:
	quit(_main())


static func _load_json_dict(res_path: String) -> Dictionary:
	var abs_p: String = ProjectSettings.globalize_path(res_path)
	if not FileAccess.file_exists(abs_p):
		return {}
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(abs_p))
	return raw as Dictionary if raw is Dictionary else {}


static func _compute_heroine_set(people_by_key: Dictionary) -> Dictionary:
	var cands: Dictionary = {}
	var pack: Dictionary = _load_json_dict("res://design/world/depth/overnight_2026_12_05/pack_heroines.json")
	for entry_v in Array(pack.get("heroines", [])):
		if not (entry_v is Dictionary):
			continue
		var entry: Dictionary = entry_v as Dictionary
		var pobj: Dictionary = entry["person"] as Dictionary if (entry.get("person") is Dictionary) else entry
		var ck: String = str(pobj.get("key", pobj.get("id", ""))).strip_edges()
		if ck != "":
			cands[ck] = true
	var stories: Dictionary = _load_json_dict("res://assets/data/events_stories.json")
	for st_v in Array(stories.get("stories", [])):
		if not (st_v is Dictionary):
			continue
		var st: Dictionary = st_v as Dictionary
		var sid: String = str(st.get("id", ""))
		if not (sid.begins_with("story_dl_") or sid.begins_with("story_her_") or sid.begins_with("story_her2_")):
			continue
		var scopes: Variant = st.get("scopes", null)
		if scopes is Dictionary:
			for sv in (scopes as Dictionary).values():
				if sv is Dictionary and str((sv as Dictionary).get("mode", "")) == "cast_key":
					var sk: String = str((sv as Dictionary).get("key", "")).strip_edges()
					if sk != "":
						cands[sk] = true
	var cle: Dictionary = _load_json_dict("res://assets/data/cast_life_events.json")
	for ta_v in Array(cle.get("timed_arrivals", [])):
		if not (ta_v is Dictionary):
			continue
		var ta: Dictionary = ta_v as Dictionary
		var gender: String = str(ta.get("gender", ta.get("sex", ""))).strip_edges().to_upper()
		if bool(ta.get("romanceable", false)) and gender == "F":
			var tk: String = str(ta.get("cast_key", ta.get("key", ""))).strip_edges()
			if tk != "":
				cands[tk] = true
	var out: Dictionary = {}
	for ck in cands.keys():
		if people_by_key.has(ck):
			var p: Dictionary = people_by_key[ck] as Dictionary
			if str(p.get("sex", "")).strip_edges().to_upper() == "F":
				out[ck] = true
	return out


static func _build_cast_world(shipped_gd: GameData) -> Dictionary:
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
	BuildGenerator.alloc_timeout_count = 0
	var tree := DaoDoTree.load_map(build_gd)
	var builder := WorldBuilder.new(build_gd, tree)
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED_INT
	var db: WorldDB = builder.generate(rng, SEED_STR)
	return {"gd": build_gd, "tree": tree, "db": db, "errors": builder.errors}


static func _tech_info(c: Character, tid: String) -> Dictionary:
	if tid == "":
		return {}
	var entry: Dictionary = c.techniques.get(tid, {})
	var tdef: Dictionary = entry.get("def", {}) if entry is Dictionary else {}
	return {
		"tech": tid,
		"layer": int(entry.get("layer", 1)) if entry is Dictionary else 1,
		"tier": int(tdef.get("tier", 0)) if tdef is Dictionary else 0,
		"origin": str(tdef.get("origin", "")) if tdef is Dictionary else "",
		"adapted_copy": bool(entry.get("adapted_copy", false)) if entry is Dictionary else false,
		"bound": bool(tdef.get("bound", false)) if tdef is Dictionary else false,
		"abilities": Array(tdef.get("abilities", [])).duplicate(true) if tdef is Dictionary else [],
	}


static func _snapshot_char(
	rec: Dictionary,
	gd: GameData,
	db: WorldDB,
	tree: DaoDoTree,
	bg: BuildGenerator,
	authored_build: Dictionary,
	now_season: int
) -> Dictionary:
	var c := Character.from_dict(rec)
	var pid: String = c.id
	var r_idx: int = clampi(c.realm_index, 0, REALM_IDS.size() - 1)
	var r_name: String = REALM_IDS[r_idx]

	# Techniques (main, second_tech, aux)
	var main_info: Dictionary = _tech_info(c, c.main_tech)
	var second_info: Dictionary = _tech_info(c, c.second_tech)
	var aux_arr: Array = []
	for raw_ax in c.aux_tech:
		var ax_id: String = str(raw_ax)
		if ax_id == "":
			continue
		aux_arr.append(_tech_info(c, ax_id))

	# Gear (equipped + held) with bound / attack / defense / 0/0 jewellery flags
	var eq_set := {}
	var gear_arr: Array = []
	for raw_iid in c.equipped:
		var iid: String = str(raw_iid)
		eq_set[iid] = true
		var it: Dictionary = db.get_record("items", iid)
		if it.is_empty():
			continue
		var base_id: String = str(it.get("base", ""))
		var bdef: Dictionary = gd.artifact_base(base_id) if base_id != "" else {}
		var b_atk: float = float(bdef.get("attack", 0.0))
		var b_def: float = float(bdef.get("defense", 0.0))
		gear_arr.append({
			"item_id": iid,
			"slot": str(c.equip_slots.get(iid, "")),
			"named": str(it.get("named", "")),
			"unique": bool(it.get("unique", false)),
			"base": base_id,
			"grade": int(it.get("grade", 0)),
			"tier": int(it.get("tier", 0)),
			"bound": bool(it.get("bound", false)),
			"attack": float(it.get("attack", 0.0)),
			"defense": float(it.get("defense", 0.0)),
			"base_attack": b_atk,
			"base_defense": b_def,
			"is_jewellery_00": (b_atk <= 0.0 and b_def <= 0.0),
			"element": str(it.get("element", "")),
			"name": str(it.get("name", "")),
			"is_natal": (iid == c.natal_item_id and c.natal_item_id != ""),
			"wards_count": Array(it.get("wards", [])).size(),
			"reserve_count": Array(it.get("reserve_arts", [])).size(),
		})
	var held_arr: Array = []
	for raw_it in db.items_of(pid):
		if not (raw_it is Dictionary):
			continue
		var it: Dictionary = raw_it as Dictionary
		if str(it.get("kind", "")) != "artifact":
			continue
		var iid: String = str(it.get("id", ""))
		if iid == "" or eq_set.has(iid):
			continue
		var base_id: String = str(it.get("base", ""))
		var bdef: Dictionary = gd.artifact_base(base_id) if base_id != "" else {}
		var b_atk: float = float(bdef.get("attack", 0.0))
		var b_def: float = float(bdef.get("defense", 0.0))
		held_arr.append({
			"item_id": iid,
			"named": str(it.get("named", "")),
			"unique": bool(it.get("unique", false)),
			"base": base_id,
			"grade": int(it.get("grade", 0)),
			"tier": int(it.get("tier", 0)),
			"bound": bool(it.get("bound", false)),
			"attack": float(it.get("attack", 0.0)),
			"defense": float(it.get("defense", 0.0)),
			"is_jewellery_00": (b_atk <= 0.0 and b_def <= 0.0),
			"element": str(it.get("element", "")),
			"name": str(it.get("name", "")),
		})

	# Tree
	var alloc_nodes: Array = []
	var notable_ids: Array = []
	var keystone_ids: Array = []
	var keystone_names: Array = []
	var small_ids: Array = []
	for raw_nid in c.tree_nodes:
		var nid: int = int(raw_nid)
		alloc_nodes.append(nid)
		var nd: Dictionary = tree.node(nid)
		var kd: String = str(nd.get("kind", ""))
		if kd == "notable":
			notable_ids.append(nid)
		elif kd == "keystone":
			keystone_ids.append(nid)
			var ef: String = str(nd.get("effect", nd.get("name", "")))
			keystone_names.append(ef)
		elif kd == "small":
			small_ids.append(nid)
	var authored_tree: Dictionary = authored_build.get("tree", {}) if authored_build.get("tree") is Dictionary else {}
	var authored_targets: Array = Array(authored_tree.get("targets", []))

	# Skills
	var skills_out: Dictionary = {}
	for sk in c.skills.keys():
		var sv: Variant = c.skills[sk]
		skills_out[str(sk)] = int((sv as Dictionary).get("level", 0)) if sv is Dictionary else int(sv)

	# Natal item metadata & seasons preservation
	var natal_named: String = ""
	var natal_base: String = ""
	var natal_tier: int = -1
	var natal_bound: bool = false
	if c.natal_item_id != "":
		var nit: Dictionary = db.get_record("items", c.natal_item_id)
		natal_named = str(nit.get("named", ""))
		natal_base = str(nit.get("base", ""))
		natal_tier = int(nit.get("tier", -1))
		natal_bound = bool(nit.get("bound", false))

	# Compile combat build profile for real Elo panel evaluation + compile health check
	var sheet: StatSheet = bg.sheet_of(c)
	var build_file: Dictionary = FighterCompiler.character_build_file(c, gd, db, sheet, [], {"for_ranking": true})
	var pay: Dictionary = Diagrams.panel_payload(gd, c, sheet)
	if not pay.is_empty():
		build_file["diagram"] = pay
	var cerrs: Array = []
	var profile: RefCounted = (
		FightBackend.compile_build_file(gd, build_file, cerrs)
		if FightBackend.get_core() != null
		else FighterCompiler.from_build_file(build_file, gd, [], cerrs)
	)
	var compiled_arts: Array = []
	for a_v in Array(build_file.get("arts", [])):
		if a_v is Dictionary:
			var ad: Dictionary = a_v as Dictionary
			compiled_arts.append(str(ad.get("lib", ad.get("id", ""))))
		else:
			compiled_arts.append(str(a_v))

	var snap := {
		"now_season": now_season,
		"realm_index": r_idx,
		"realm": r_name,
		"stage": c.stage,
		"level": c.level,
		"level_peak": c.level_peak,
		"tree_points": c.tree_points,
		"archetype": c.archetype,
		"main": main_info,
		"second_tech": c.second_tech,
		"second_info": second_info,
		"aux": aux_arr,
		"gear": gear_arr,
		"held_gear": held_arr,
		"tree": {
			"start": str(authored_tree.get("start", "")),
			"targets": authored_targets,
			"allocated": alloc_nodes,
			"notables": notable_ids,
			"keystones": keystone_ids,
			"keystone_names": keystone_names,
			"small_count": small_ids.size(),
			"allocated_count": alloc_nodes.size(),
			"masteries": c.dao_do_masteries.duplicate(true),
		},
		"capabilities": c.capabilities.duplicate(),
		"ways_unlocked": c.ways_unlocked.duplicate(),
		"canonical_dao": c.canonical_dao,
		"dao_facet": c.dao_facet,
		"scripted_dao": c.scripted_dao.duplicate(true),
		"natal_item_id": c.natal_item_id,
		"natal_named": natal_named,
		"natal_base": natal_base,
		"natal_tier": natal_tier,
		"natal_bound": natal_bound,
		"natal_base_seasons": c.natal_base_seasons,
		"natal_anchor_season": c.natal_anchor_season,
		"natal_paused": c.natal_paused,
		"natal_seasons": c.natal_seasons,
		"natal_seasons_eff": BuildGenerator.natal_seasons_eff(rec, now_season),
		"skills": skills_out,
		"root": {
			"elements": c.linh_can.elements.duplicate(true),
			"variants": c.linh_can.variants.duplicate(true),
			"road": c.linh_can.road.duplicate(true),
		},
		"beasts": c.beasts.duplicate(),
		"diagram_id": str(c.diagram.get("id", "")) if c.diagram is Dictionary else "",
		"power": float(rec.get("power", 0.0)),
		"compiled_arts": compiled_arts,
		"compile_ok": (profile != null and cerrs.is_empty()),
		"compile_errors": cerrs.map(func(x): return str(x)),
		"elo_base": null,
	}
	return {"snap": snap, "profile": profile, "realm": r_idx}


static func _main() -> int:
	var t0: int = Time.get_ticks_msec()
	var shipped_gd := GameData.load_from("res://assets/data")
	var built: Dictionary = _build_cast_world(shipped_gd)
	if not (built.errors as PackedStringArray).is_empty():
		printerr("[FAIL] WorldBuilder errors: %s" % "; ".join(built.errors))
		return 1
	var gd: GameData = built.gd
	var tree: DaoDoTree = built.tree
	var db: WorldDB = built.db
	var bg := BuildGenerator.new(gd, tree, db)
	var rs := RatingService.new(gd, db)
	rs.sheet_fn = bg.sheet_of

	var hist: Dictionary = gd.file(WorldBuilder.HISTORY_FILE)
	var cast_builds: Dictionary = hist.get("cast_builds", {})
	var people_by_key: Dictionary = {}
	for p_v in Array(hist.get("people", [])):
		if p_v is Dictionary:
			var pd: Dictionary = p_v as Dictionary
			people_by_key[str(pd.get("key", ""))] = pd
	var heroine_set: Dictionary = _compute_heroine_set(people_by_key)
	var cast_ratings: Dictionary = _load_json_dict("res://assets/data/cast_ratings.json").get("entries", {})

	# 100% Census: collect ALL living Kết Đan (r = 2) and Nguyên Anh (r = 3) non-beast cast from WorldDB
	var by_key: Dictionary = {}
	var kd_keys: Array = []
	var na_keys: Array = []
	var heroine_keys: Array = []
	var tier_ab_keys: Array = []
	var tier_c_keys: Array = []
	var skipped_no_build: Array = []

	for rec_v in db.all("people"):
		if not (rec_v is Dictionary):
			continue
		var rec: Dictionary = rec_v as Dictionary
		if not bool(rec.get("alive", true)) or bool(rec.get("is_player", false)) or bool(rec.get("is_beast", false)):
			continue
		var r_idx: int = int(rec.get("realm_index", -1))
		if r_idx != 2 and r_idx != 3:
			continue
		var ck: String = str(rec.get("cast_key", ""))
		if ck == "":
			continue
		if not cast_builds.has(ck):
			skipped_no_build.append(ck)
			continue
		var hrow: Dictionary = people_by_key.get(ck, {})
		var tier: String = str(hrow.get("tier", ""))
		var is_h: bool = heroine_set.has(ck)
		by_key[ck] = {
			"rec": rec,
			"pid": str(rec.get("id", "")),
			"tier": tier,
			"is_heroine": is_h,
			"realm_index": r_idx,
			"sect": str(rec.get("sect_id", "")),
		}
		if r_idx == 2:
			kd_keys.append(ck)
		else:
			na_keys.append(ck)
		if is_h:
			heroine_keys.append(ck)
		if tier == "A" or tier == "B":
			tier_ab_keys.append(ck)
		else:
			tier_c_keys.append(ck)

	if not skipped_no_build.is_empty():
		printerr("[WARN] Skipped %d living KD/NA cast without cast_builds: %s" % [skipped_no_build.size(), ", ".join(skipped_no_build)])

	var selected_keys: Array = by_key.keys()
	selected_keys.sort()
	kd_keys.sort()
	na_keys.sort()
	heroine_keys.sort()

	print("[HIGH-REALM AUDIT] World built in %.2fs | 100%% Census: KD=%d, NA=%d, Total=%d | Heroines=%d, Tier-A/B=%d, Tier-C/other=%d" % [
		float(Time.get_ticks_msec() - t0) / 1000.0,
		kd_keys.size(), na_keys.size(), selected_keys.size(),
		heroine_keys.size(), tier_ab_keys.size(), tier_c_keys.size()
	])

	var records_out: Dictionary = {}
	var batch_jobs: Array = []
	var batch_meta: Array = []  # [{key, snap}]

	var stage_counts: Array = []
	for r_i in 5:
		stage_counts.append(gd.stage_count(r_i))

	for ck in selected_keys:
		var meta: Dictionary = by_key[ck]
		var pid: String = str(meta.pid)
		var authored_b: Dictionary = cast_builds.get(ck, {})
		var rec0: Dictionary = db.get_record("people", pid)
		var r0: int = int(rec0.get("realm_index", 2))
		var s0: int = int(rec0.get("stage", 0))
		var now_season: int = 0

		# Year-0 snapshot
		var y0_pack: Dictionary = _snapshot_char(rec0, gd, db, tree, bg, authored_b, now_season)
		var y0_snap: Dictionary = y0_pack.snap
		if cast_ratings.has(ck) and cast_ratings[ck] is Dictionary and (cast_ratings[ck] as Dictionary).get("base", null) != null:
			y0_snap["elo_base"] = float((cast_ratings[ck] as Dictionary).get("base", 0.0))
		elif y0_pack.profile != null:
			batch_jobs.append({
				"profile": y0_pack.profile,
				"id": "%s__y0" % ck,
				"realm": int(y0_pack.realm),
				"warm": false,
				"start_k": 0,
				"coarse": false,
				"counts": {},
			})
			batch_meta.append({"key": ck, "snap": "year0"})

		var trace: Array = []

		# Advance through remaining stages of r0 -> Breakthrough 1 (r0 -> r0 + 1, stage 0)
		var max_st_r0: int = int(stage_counts[r0]) - 1
		for st in range(s0 + 1, max_st_r0 + 1):
			now_season += 12
			var p: Dictionary = db.get_record("people", pid)
			p["stage"] = st
			p["level"] = Ladder.stage_first_level(gd, r0, st)
			var sr: Dictionary = bg.on_stage_up(pid, SEED_STR, now_season, true, 0.0, p)
			trace.append({"step": "stage_up", "realm": r0, "stage": st, "now_season": now_season, "delta_points": int(sr.get("delta_points", 0))})

		var r1: int = r0 + 1
		now_season += 20
		var p_bt1: Dictionary = db.get_record("people", pid)
		p_bt1["realm_index"] = r1
		p_bt1["stage"] = 0
		p_bt1["level"] = Ladder.stage_first_level(gd, r1, 0)
		var bt1_res: Dictionary = bg.on_breakthrough(pid, SEED_STR, now_season, true, 0.0)
		trace.append({
			"step": "breakthrough",
			"from_realm": r0,
			"to_realm": r1,
			"now_season": now_season,
			"delta_points": int(bt1_res.get("delta_points", 0)),
			"aux_unlocked": int(bt1_res.get("aux_unlocked", 0)),
			"baseline_tech_upgraded": bool(bt1_res.get("baseline_tech_upgraded", false)),
			"baseline_artifact_rolled": bool(bt1_res.get("baseline_artifact_rolled", false)),
			"relics_raised": int(bt1_res.get("relics_raised", 0)),
			"equipped_held_count": Array(bt1_res.get("equipped_held", [])).size(),
		})
		var rec1: Dictionary = db.get_record("people", pid)
		var p1_pack: Dictionary = _snapshot_char(rec1, gd, db, tree, bg, authored_b, now_season)
		if p1_pack.profile != null:
			batch_jobs.append({
				"profile": p1_pack.profile,
				"id": "%s__p1" % ck,
				"realm": int(p1_pack.realm),
				"warm": false,
				"start_k": 0,
				"coarse": false,
				"counts": {},
			})
			batch_meta.append({"key": ck, "snap": "plus1"})

		# For starting Kết Đan (r0 == 2): advance through NA stages 1..3 -> Breakthrough 2 (NA -> Hóa Thần s0)
		var p2_snap: Variant = null
		if r0 == 2:
			var max_st_r1: int = int(stage_counts[r1]) - 1
			for st in range(1, max_st_r1 + 1):
				now_season += 12
				var p: Dictionary = db.get_record("people", pid)
				p["stage"] = st
				p["level"] = Ladder.stage_first_level(gd, r1, st)
				var sr: Dictionary = bg.on_stage_up(pid, SEED_STR, now_season, true, 0.0, p)
				trace.append({"step": "stage_up", "realm": r1, "stage": st, "now_season": now_season, "delta_points": int(sr.get("delta_points", 0))})

			var r2: int = r0 + 2  # 4 = hoa_than
			now_season += 20
			var p_bt2: Dictionary = db.get_record("people", pid)
			p_bt2["realm_index"] = r2
			p_bt2["stage"] = 0
			p_bt2["level"] = Ladder.stage_first_level(gd, r2, 0)
			var bt2_res: Dictionary = bg.on_breakthrough(pid, SEED_STR, now_season, true, 0.0)
			trace.append({
				"step": "breakthrough",
				"from_realm": r1,
				"to_realm": r2,
				"now_season": now_season,
				"delta_points": int(bt2_res.get("delta_points", 0)),
				"aux_unlocked": int(bt2_res.get("aux_unlocked", 0)),
				"baseline_tech_upgraded": bool(bt2_res.get("baseline_tech_upgraded", false)),
				"baseline_artifact_rolled": bool(bt2_res.get("baseline_artifact_rolled", false)),
				"relics_raised": int(bt2_res.get("relics_raised", 0)),
				"equipped_held_count": Array(bt2_res.get("equipped_held", [])).size(),
			})
			var rec2: Dictionary = db.get_record("people", pid)
			var p2_pack: Dictionary = _snapshot_char(rec2, gd, db, tree, bg, authored_b, now_season)
			p2_snap = p2_pack.snap
			if p2_pack.profile != null:
				batch_jobs.append({
					"profile": p2_pack.profile,
					"id": "%s__p2" % ck,
					"realm": int(p2_pack.realm),
					"warm": false,
					"start_k": 0,
					"coarse": false,
					"counts": {},
				})
				batch_meta.append({"key": ck, "snap": "plus2"})

		var cohorts: Array = []
		if r0 == 2:
			cohorts.append("start_kd")
		else:
			cohorts.append("start_na")
		if bool(meta.is_heroine):
			cohorts.append("heroines")
		if str(meta.tier) == "A" or str(meta.tier) == "B":
			cohorts.append("tier_ab")
		else:
			cohorts.append("tier_c")

		records_out[ck] = {
			"cast_key": ck,
			"person_id": pid,
			"name": str(rec0.get("name", ck)),
			"tier": str(meta.tier),
			"is_heroine": bool(meta.is_heroine),
			"cohorts": cohorts,
			"sect_id": str(meta.sect),
			"sect_rank": str(rec0.get("sect_rank", "")),
			"start_realm": REALM_IDS[r0],
			"start_realm_index": r0,
			"start_stage": s0,
			"year0": y0_snap,
			"plus1": p1_pack.snap,
			"plus2": p2_snap,
			"trace": trace,
		}

	var t_sim: int = Time.get_ticks_msec()
	print("[HIGH-REALM AUDIT] Breakthrough simulation finished in %.2fs | Running %d combat Elo panels via native std::thread batch..." % [
		float(t_sim - t0) / 1000.0, batch_jobs.size()
	])

	if not batch_jobs.is_empty():
		var out_native: Array = FightBackend.run_panels_batch(batch_jobs, rs.ladder, rs._knobs, SEED_INT, 0, rs._k, 0)
		if out_native.size() == batch_jobs.size():
			for j in batch_jobs.size():
				var bm: Dictionary = batch_meta[j]
				var entry: Dictionary = out_native[j] as Dictionary
				var res: Dictionary = entry["result"] as Dictionary
				var base_v: float = RatingService._snap(float(res.base))
				records_out[str(bm.key)][str(bm.snap)]["elo_base"] = base_v
			print("[HIGH-REALM AUDIT] Native Elo batch completed in %.2fs" % [float(Time.get_ticks_msec() - t_sim) / 1000.0])
		else:
			printerr("[WARN] Native Elo batch returned %d/%d results; Elo left null" % [out_native.size(), batch_jobs.size()])

	var doc := {
		"seed": SEED_INT,
		"counts": {
			"start_kd": kd_keys.size(),
			"start_na": na_keys.size(),
			"heroines": heroine_keys.size(),
			"tier_ab": tier_ab_keys.size(),
			"tier_c": tier_c_keys.size(),
			"total_unique": selected_keys.size(),
			"elo_panels_evaluated": batch_jobs.size(),
		},
		"records": records_out,
	}
	var abs_out: String = ProjectSettings.globalize_path(OUT_PATH)
	var wf := FileAccess.open(abs_out, FileAccess.WRITE)
	if wf == null:
		printerr("[FAIL] Cannot write %s (error %d)" % [abs_out, FileAccess.get_open_error()])
		return 1
	wf.store_string(JSON.stringify(doc, " ", false) + "\n")
	wf.close()
	print("[OK] Wrote %s (%d characters, total wall=%.2fs)" % [OUT_PATH, selected_keys.size(), float(Time.get_ticks_msec() - t0) / 1000.0])
	return 0
