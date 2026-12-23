class_name WorldBuilderCache
extends RefCounted
## Content-hashed, Zstd-compressed binary cache for the seed-independent prefix of
## [WorldBuilder.generate] (`_step_base` through `_step_ties`, including all authored
## [CastBuilds] builds). Seed-dependent `bt_fate` and `talisman_pouch` rolls are re-applied
## per `game_seed` after restore so every seed produces bit-identical [WorldDB] state.

## Bump whenever prefix caching semantics or payload layout changes.
const PREFIX_CACHE_VERSION := 2
## Cache file prefix under `DataBinCache.cache_dir()`.
const CACHE_PREFIX := "cast_builds_prebaked_"
## Sentinel passed for `bp_kind` when callers want [method join_member] to look up birthplace kind.
const BP_KIND_UNSET := "__unset__"
## Max stale prefix snapshots retained on disk.
const MAX_CACHE_FILES := 4
## Skip disk caching for tiny synthetic test fixtures below this total history people count.
const MIN_CACHE_PEOPLE := 200


class _MasterBucket extends RefCounted:
	var ids := PackedStringArray()
	var years := PackedInt32Array()
	var recs: Array = []
	var min_y: int = 2147483647
	var max_y: int = -2147483648


## Builds an incremental per-sect master candidate index (`sect_id -> Array[_MasterBucket]`) seeded
## from each sect's existing `members` in exact insertion order using read-only [method WorldDB.peek_record].
## Only members with `realm_index > 0` are indexed because masters must outrank their disciples.
static func build_master_index(db: WorldDB, sects: Array) -> Dictionary:
	var index: Dictionary = {}
	for sect_v in sects:
		var sect: Dictionary = sect_v as Dictionary
		var sid: String = str(sect.id)
		var buckets: Array = []
		index[sid] = buckets
		for mid in sect.get("members", []):
			var m: Dictionary = db.peek_record("people", str(mid))
			if not m.is_empty():
				_append_master_to_buckets(buckets, m)
	return index


## Appends a newly joined eligible member [param m] (`realm_index > 0`) to [param master_index] for
## [param sect_id] in exact `sect.members` insertion order.
static func register_master(master_index: Dictionary, sect_id: String, m: Dictionary) -> void:
	if m.is_empty() or sect_id == "":
		return
	var buckets_v: Variant = master_index.get(sect_id, null)
	if not (buckets_v is Array):
		var created: Array = []
		master_index[sect_id] = created
		buckets_v = created
	_append_master_to_buckets(buckets_v as Array, m)


## Picks an eligible master (`m.realm_index > realm`, `joined_or_born <= joined_year`, optional
## self-exclusion) from [param buckets] in exact `sect.members` insertion order using zero-allocation
## scans and an O(1) fast path when [param joined_year] clears the bucket's maximum year.
static func pick_master(
	buckets: Array,
	realm: int,
	rec_id: String,
	joined_year: int,
	game_seed: String,
	may_contain_self: bool = true
) -> Dictionary:
	if realm < 0 or realm >= buckets.size():
		return {}
	var b: _MasterBucket = buckets[realm] as _MasterBucket
	var sz: int = b.years.size()
	if sz == 0 or joined_year < b.min_y:
		return {}
	if not may_contain_self and joined_year >= b.max_y:
		return b.recs[RngUtils.stable_hash("%s:master_pick:%s" % [game_seed, rec_id]) % sz]
	var years: PackedInt32Array = b.years
	var ids: PackedStringArray = b.ids
	var count: int = 0
	for i in sz:
		if years[i] <= joined_year and (not may_contain_self or ids[i] != rec_id):
			count += 1
	if count == 0:
		return {}
	var target: int = RngUtils.stable_hash("%s:master_pick:%s" % [game_seed, rec_id]) % count
	for i in sz:
		if years[i] <= joined_year and (not may_contain_self or ids[i] != rec_id):
			if target == 0:
				return b.recs[i] as Dictionary
			target -= 1
	return {}


## Joins [param rec] into [param sect] (setting `joined_year`, optionally linking a higher-realm master,
## re-rolling traits with master personality lean, granting missing calling skill, ensuring talisman pouch,
## and refreshing combat power only when needed). When [param master_index] is populated, master lookup
## uses the incremental per-sect index in exact insertion order and registers [param rec] afterward.
## When [param power_precomputed] is true, `create_person` already ran with `skip_power = false`, `sect_id != ""`,
## `master_id == ""`, and no parents, so duplicate `NpcTraits.roll`, `ensure_npc_talisman_pouch`, and
## `refresh_power` calls are skipped whenever traits are unchanged.
static func join_member(
	wb: WorldBuilder,
	rec: Dictionary,
	sect: Dictionary,
	realm: int,
	k: int,
	master_index: Dictionary,
	bp_kind: String = BP_KIND_UNSET,
	power_precomputed: bool = false,
	do_refresh_power: bool = true
) -> void:
	var pid: String = str(rec.id)
	var sid: String = str(sect.id)
	var lo: int = mini(maxi(wb.current_year - int(floor(float(rec.age))) + 16, int(sect.founded_year)), wb.current_year)
	var jy: int = lo + RngUtils.stable_hash("%s:join:%d:%d" % [wb._seed, realm, k]) % (wb.current_year - lo + 1)
	rec["joined_year"] = jy
	var has_index: bool = not master_index.is_empty() and master_index.has(sid)
	var pick: Dictionary = {}
	if float(RngUtils.stable_hash("%s:master:%s" % [wb._seed, pid]) % 10000) / 10000.0 < float(wb._cfg.master_share):
		if has_index and realm >= 0:
			pick = pick_master(master_index[sid] as Array, realm, pid, jy, wb._seed, not power_precomputed)
		else:
			var masters: Array = []
			for mid in sect.members:
				var m: Dictionary = wb._db.peek_record("people", str(mid))
				if (
					not m.is_empty()
					and str(m.id) != pid
					and int(m.realm_index) > realm
					and int(m.get("joined_year", m.get("born_year", 0))) <= jy
				):
					masters.append(m)
			if not masters.is_empty():
				pick = masters[RngUtils.stable_hash("%s:master_pick:%s" % [wb._seed, pid]) % masters.size()]
	if not pick.is_empty():
		var spy: int = maxi(1, int(wb._gd.cultivation_rules().get("seasons_per_year", 4)))
		var now_season: int = wb.current_year * spy
		Ties.set_master(wb._gd, wb._db, pid, str(pick.id), now_season)
		if rec.has("npc_traits") and not rec.has("cast_key") and wb._gd.registry.has_file(NpcTraits.FILE):
			var pick_pers: Array = pick.get("npc_traits", {}).get("personality", [])
			var old_traits: Dictionary = rec.get("npc_traits", {})
			var can_skip_roll: bool = (
				power_precomputed
				and pick_pers.is_empty()
				and not old_traits.is_empty()
				and Ties.now(wb._db) == now_season
			)
			if not can_skip_roll:
				var eff_bp_kind: String = bp_kind
				if eff_bp_kind == BP_KIND_UNSET:
					var bp_id: String = str(rec.get("birthplace", ""))
					eff_bp_kind = (
						str(wb._db.peek_record("places", bp_id).get("kind", "")) if bp_id != "" else ""
					)
				var new_traits: Dictionary = NpcTraits.roll(
					wb._gd,
					wb._builds.trait_key(pid),
					str(rec.get("archetype", "")),
					true,
					pick_pers,
					rec.get("thien_phu", {}),
					{
						"realm_index": int(rec.get("realm_index", 0)),
						"linh_can": rec.get("linh_can", {}),
						"birthplace_kind": eff_bp_kind,
						"parents": [],
						"now": now_season
					}
				)
				var traits_changed: bool = (not power_precomputed) or (new_traits != old_traits)
				if traits_changed:
					rec["npc_traits"] = new_traits
					var nb_cfg: Dictionary = wb._gd.world_gen().get("npc_builds", {})
					var call_sk: String = str(
						nb_cfg.get("calling_skills", BuildGenerator.default_calling_skills()).get(
							str(new_traits.get("calling", "")), ""
						)
					)
					var added_phu_luc: bool = false
					if call_sk != "":
						var sks: Dictionary = rec.get("skills", {}) if rec.get("skills") is Dictionary else {}
						var cur_v: Variant = sks.get(call_sk, null)
						var cur_lv: int = (
							int((cur_v as Dictionary).get("level", 0))
							if cur_v is Dictionary
							else (int(cur_v) if (cur_v is int or cur_v is float) else 0)
						)
						if cur_lv < 1:
							var lv_min: int = int(nb_cfg.get("skill_level_min", 1))
							var lv_max: int = maxi(lv_min, int(nb_cfg.get("skill_level_max", 9)))
							sks[call_sk] = {
								"level":
								clampi(
									(
										int(nb_cfg.get("skill_level_base", 1))
										+ int(rec.get("realm_index", 0)) * int(nb_cfg.get("skill_level_per_realm", 2))
									),
									lv_min,
									lv_max
								),
								"xp": 0.0
							}
							rec["skills"] = sks
							added_phu_luc = (call_sk == "phu_luc")
					if (
						not power_precomputed
						or added_phu_luc
						or (
							not _npc_traits_has(old_traits, "talisman_maker")
							and _npc_traits_has(new_traits, "talisman_maker")
						)
					):
						wb._builds.ensure_npc_talisman_pouch(pid, wb._seed)
					if power_precomputed:
						BuildGenerator.erase_db_power_cache(wb._db, pid)
						wb._builds.refresh_power(pid)
					elif do_refresh_power:
						wb._builds.refresh_power(pid)
	if has_index and realm > 0:
		register_master(master_index, sid, wb._db.peek_record("people", pid))


static func _append_master_to_buckets(buckets: Array, m: Dictionary) -> void:
	var r: int = int(m.get("realm_index", 0))
	if r <= 0:
		return
	var mid: String = str(m.get("id", ""))
	var jy: int = int(m.get("joined_year", m.get("born_year", 0)))
	while buckets.size() < r:
		buckets.append(_MasterBucket.new())
	for q_r in r:
		var b: _MasterBucket = buckets[q_r] as _MasterBucket
		b.ids.append(mid)
		b.years.append(jy)
		b.recs.append(m)
		if jy < b.min_y:
			b.min_y = jy
		if jy > b.max_y:
			b.max_y = jy


static func _npc_traits_has(nt: Dictionary, target_id: String) -> bool:
	if nt.is_empty():
		return false
	for k in ["calling", "upbringing", "lifestyle"]:
		if str(nt.get(k, "")) == target_id:
			return true
	for k in ["personality", "fate", "path", "health"]:
		var v: Variant = nt.get(k, null)
		if (v is Array and (v as Array).has(target_id)) or (v is String and str(v) == target_id):
			return true
	for k in ["gained", "talent"]:
		var gv: Variant = nt.get(k, null)
		if gv is Array:
			for e in gv as Array:
				if (str((e as Dictionary).get("id", "")) if e is Dictionary else str(e)) == target_id:
					return true
	var cop_v: Variant = nt.get("coping", null)
	return (
		(cop_v is Dictionary and str((cop_v as Dictionary).get("id", "")) == target_id)
		or (cop_v is String and str(cop_v) == target_id)
	)


## Returns the absolute disk cache path for a prefix [param fingerprint].
static func cache_path(fingerprint: String) -> String:
	return DataBinCache.cache_dir().path_join("%s%s.bin" % [CACHE_PREFIX, fingerprint])


## Computes the content-addressed fingerprint for the seed-independent [WorldBuilder] prefix,
## or returns `""` when caching is disabled, [param gd] is not a frozen canonical disk load of
## `res://assets/data`, [param wb]._tree is not the default [DaoDoTree], or the world data contains
## seed-sensitive cast entries.
static func prefix_fingerprint(gd: GameData, wb: WorldBuilder) -> String:
	if DataBinCache.is_disabled() or gd == null or gd.registry == null or wb == null or wb._tree == null:
		return ""
	if not gd.is_frozen() or not gd.registry.is_canonical_disk_dir("res://assets/data"):
		return ""
	if wb._tree != DaoDoTree.load_map(gd):
		return ""
	var hist: Dictionary = wb._hist
	var raw_people: Variant = hist.get("people", null)
	var raw_cb: Variant = hist.get("cast_builds", null)
	if not (raw_people is Array) or not (raw_cb is Dictionary):
		return ""
	var people: Array = raw_people as Array
	if people.size() < MIN_CACHE_PEOPLE:
		return ""
	var cast_builds: Dictionary = raw_cb as Dictionary
	if not _all_living_cast_seed_clean(gd, people, cast_builds):
		return ""
	var data_fp: String = DataBinCache.fingerprint_res_data("res://assets/data")
	if data_fp.is_empty():
		return ""
	var code_sig: String = WorldCacheBin.world_code_version_sig()
	var mem_key: String = _mem_key(gd, hist, wb._cd)
	var parts := PackedStringArray([
		"wb_prefix_v%d" % PREFIX_CACHE_VERSION,
		DataBinCache.godot_version_sig(),
		data_fp,
		code_sig,
		mem_key,
	])
	return "\n".join(parts).sha256_text().substr(0, 24)


## Restores the seed-independent prefix through `_step_ties()` from disk cache (or bakes and
## publishes it on cache miss), then applies `wb._seed`-dependent `bt_fate` and `talisman_pouch`
## rolls. Falls back cleanly to uncached prefix execution on any mismatch or error.
static func run_or_restore_prefix(wb: WorldBuilder) -> void:
	var fp: String = prefix_fingerprint(wb._gd, wb)
	if fp.is_empty():
		_run_prefix_steps(wb)
		return
	var spy: int = maxi(1, int(wb._gd.cultivation_rules().get("seasons_per_year", 4)))
	var cpath: String = cache_path(fp)
	var cached_v: Variant = DataBinCache.read_zstd_var(cpath, PREFIX_CACHE_VERSION)
	if cached_v is Dictionary and _restore_payload(wb, cached_v as Dictionary):
		return
	# Cold bake with empty game_seed so the persisted snapshot carries zero seed-specific state.
	var saved_seed: String = wb._seed
	var unk_before: int = CastBuilds.unknown_ids.size()
	wb._seed = ""
	wb._builds.trait_seed = ""
	_run_prefix_steps(wb)
	wb._seed = saved_seed
	wb._builds.trait_seed = saved_seed
	if not wb.errors.is_empty():
		return
	var fate_entries: Array = _collect_fate_entries(wb)
	var talisman_entries: Array = _collect_talisman_entries(wb)
	if CastBuilds.unknown_ids.size() == unk_before:
		var region_ids: Dictionary = {}
		for rid in wb._cd.regions:
			var r: Dictionary = wb._cd.regions[rid] as Dictionary
			region_ids[int(rid)] = str(r.get("_db", ""))
		var payload: Dictionary = {
			"db_snap": wb._db.to_dict(true),
			"place_ids": wb.place_ids.duplicate(),
			"sect_ids": wb.sect_ids.duplicate(),
			"person_ids": wb.person_ids.duplicate(),
			"region_ids": region_ids,
			"fate_entries": fate_entries,
			"talisman_entries": talisman_entries,
		}
		DataBinCache.write_zstd_var(cpath, payload, PREFIX_CACHE_VERSION, CACHE_PREFIX, MAX_CACHE_FILES)
	_apply_cast_fates(wb._db, fate_entries, saved_seed)
	if not _apply_talisman_pouches(wb, talisman_entries):
		_reset_and_run_uncached(wb, spy, saved_seed)


static func _run_prefix_steps(wb: WorldBuilder) -> void:
	wb._step_base()
	wb._step_sects()
	wb._step_history()
	wb._step_cast()
	wb._step_beasts()
	wb._step_cast_legendary_items()
	wb._step_ties()


static func _reset_and_run_uncached(wb: WorldBuilder, spy: int, saved_seed: String) -> void:
	wb._db = WorldDB.new()
	wb._builds = BuildGenerator.new(wb._gd, wb._tree, wb._db)
	wb._builds.trait_seed = saved_seed
	wb.place_ids.clear()
	wb.sect_ids.clear()
	wb.person_ids.clear()
	wb.errors.clear()
	for rid in wb._cd.regions:
		(wb._cd.regions[rid] as Dictionary).erase("_db")
	Ties.set_now(wb._db, wb.current_year * spy)
	_run_prefix_steps(wb)


static func _restore_payload(wb: WorldBuilder, payload: Dictionary) -> bool:
	for req_k in ["db_snap", "place_ids", "sect_ids", "person_ids", "region_ids", "fate_entries", "talisman_entries"]:
		if not payload.has(req_k):
			return false
	var restored_db: WorldDB = WorldDB.from_dict(payload["db_snap"] as Dictionary, false, true)
	if restored_db == null:
		return false
	var saved_seed: String = wb._seed
	var spy: int = maxi(1, int(wb._gd.cultivation_rules().get("seasons_per_year", 4)))
	wb._db = restored_db
	wb._builds = BuildGenerator.new(wb._gd, wb._tree, wb._db)
	wb._builds.trait_seed = saved_seed
	wb.place_ids = (payload["place_ids"] as Dictionary).duplicate()
	wb.sect_ids = (payload["sect_ids"] as Dictionary).duplicate()
	wb.person_ids = (payload["person_ids"] as Dictionary).duplicate()
	var region_ids: Dictionary = payload["region_ids"] as Dictionary
	for rid in region_ids:
		if wb._cd.regions.has(rid):
			(wb._cd.regions[rid] as Dictionary)["_db"] = str(region_ids[rid])
	_apply_cast_fates(wb._db, payload["fate_entries"] as Array, saved_seed)
	if not _apply_talisman_pouches(wb, payload["talisman_entries"] as Array):
		_reset_and_run_uncached(wb, spy, saved_seed)
	return true


static func _all_living_cast_seed_clean(gd: GameData, people: Array, cast_builds: Dictionary) -> bool:
	for p_v in people:
		if not (p_v is Dictionary):
			return false
		var p: Dictionary = p_v as Dictionary
		if not bool(p.get("alive", false)):
			continue
		var pkey: String = str(p.get("key", ""))
		if not cast_builds.has(pkey):
			return false
		var b_v: Variant = cast_builds[pkey]
		if not (b_v is Dictionary) or (b_v as Dictionary).is_empty():
			return false
		var b: Dictionary = b_v as Dictionary
		var r_idx: int = maxi(gd.realm_index(str(p.get("realm", ""))), 0)
		if (
			r_idx >= 2
			and not b.has("ways_unlocked")
			and not p.has("ways_unlocked")
			and bool(b.get("roll_dao_way", true))
		):
			var raw_sd: Variant = b.get("scripted_dao", p.get("scripted_dao", null))
			if not (raw_sd is Dictionary) or (raw_sd as Dictionary).is_empty():
				return false
	return true


static func _collect_fate_entries(wb: WorldBuilder) -> Array:
	var gd: GameData = wb._gd
	var age_mins: Array = gd.world_gen().get("people", {}).get("age_min_by_realm", [])
	var q0: Array = ProgressionEdges.config(gd).npc.get("fate_start_share", [])
	var max_realm: int = gd.realms().size() - 1
	var cast_builds: Dictionary = wb._hist.get("cast_builds", {}) as Dictionary
	var out: Array = []
	for p_v in wb._hist.get("people", []) as Array:
		var p: Dictionary = p_v as Dictionary
		if not bool(p.get("alive", false)):
			continue
		var pkey: String = str(p.get("key", ""))
		var b: Dictionary = cast_builds.get(pkey, {}) as Dictionary
		if b.is_empty():
			continue
		var r_idx: int = maxi(gd.realm_index(str(p.get("realm", ""))), 0)
		if r_idx >= max_realm:
			continue
		var stage: int = clampi(int(b.get("stage", 0)), 0, gd.stage_count(r_idx) - 1)
		var age: float = float(wb.current_year - int(p.get("born", 0)))
		var min_age: float = float(age_mins[r_idx]) if r_idx < age_mins.size() else 0.0
		var is_mature: bool = age > min_age + BuildGenerator.realm_climb_years(gd, r_idx)
		var is_peak: bool = stage == gd.stage_count(r_idx) - 1
		if not (is_peak or is_mature):
			continue
		if ProgressionEdges.authored_fate(p, r_idx) != null:
			continue
		var custom_q_raw: Variant = b.get("bt_fate_chance", p.get("bt_fate_chance", null))
		var custom_q: float = float(custom_q_raw) if custom_q_raw != null else -1.0
		if custom_q < 0.0 and r_idx >= q0.size():
			continue
		var q_eff: float = clampf(custom_q, 0.0, 1.0) if custom_q >= 0.0 else float(q0[r_idx])
		var pid: String = str(wb.person_ids.get(pkey, ""))
		if pid != "":
			out.append({"pid": pid, "key": pkey, "realm": r_idx, "q": q_eff})
	return out


static func _collect_talisman_entries(wb: WorldBuilder) -> Array:
	var out: Array = []
	for p_v in wb._hist.get("people", []) as Array:
		var p: Dictionary = p_v as Dictionary
		if not bool(p.get("alive", false)):
			continue
		var pid: String = str(wb.person_ids.get(str(p.get("key", "")), ""))
		if pid == "":
			continue
		var rec: Dictionary = wb._db.peek_record("people", pid)
		var pouch_v: Variant = rec.get("talisman_pouch", null)
		if pouch_v is Array and not (pouch_v as Array).is_empty():
			out.append({"pid": pid, "old_ids": (pouch_v as Array).duplicate()})
	return out


static func _apply_cast_fates(db: WorldDB, fate_entries: Array, game_seed: String) -> void:
	for entry_v in fate_entries:
		var entry: Dictionary = entry_v as Dictionary
		var rec: Dictionary = db.get_record("people", str(entry["pid"]))
		if rec.is_empty():
			continue
		var fate_rng := RandomNumberGenerator.new()
		fate_rng.seed = RngUtils.stable_hash("%s:cast_fate:%s" % [game_seed, str(entry["key"])])
		rec["bt_fate"] = {"realm": int(entry["realm"]), "ok": fate_rng.randf() < float(entry["q"])}
		db.put("people", rec)


static func _apply_talisman_pouches(wb: WorldBuilder, talisman_entries: Array) -> bool:
	var db: WorldDB = wb._db
	for entry_v in talisman_entries:
		var entry: Dictionary = entry_v as Dictionary
		var pid: String = str(entry["pid"])
		var old_ids: Array = entry["old_ids"] as Array
		var rec: Dictionary = db.get_record("people", pid)
		if rec.is_empty():
			return false
		var c := Character.from_dict(rec)
		c.talisman_pouch = []
		var tmp_db := WorldDB.new()
		for eq_id_v in c.equipped:
			var eq_id: String = str(eq_id_v)
			var eq_it: Dictionary = db.peek_record("items", eq_id)
			if not eq_it.is_empty():
				tmp_db.put("items", eq_it)
		var new_ids: Array = BuildGenerator.populate_talisman_pouch(c, wb._gd, tmp_db, wb._items, wb._seed, false)
		if new_ids.size() != old_ids.size():
			return false
		for i in old_ids.size():
			var oid: String = str(old_ids[i])
			var nit: Dictionary = tmp_db.get_record("items", str(new_ids[i])).duplicate(true)
			nit["id"] = oid
			db.put("items", nit)
		rec["talisman_pouch"] = old_ids.duplicate()
		db.put("people", rec)
	return true


static func _mem_key(gd: GameData, hist: Dictionary, cd: ContinentData) -> String:
	var cont: Dictionary = gd.file(ContinentData.DATA_FILE)
	var wg: Dictionary = gd.world_gen()
	var parts := PackedStringArray([
		str(hist.get("data_version", "")),
		str(hist.get("world_data_version", 0)),
		str(hist.get("start_year", 0)),
		str((hist.get("people", []) as Array).size()),
		str((hist.get("cast_builds", {}) as Dictionary).size()),
		str((hist.get("sects", []) as Array).size()),
		str((hist.get("fallen_sects", []) as Array).size()),
		str((hist.get("events", []) as Array).size()),
		str((hist.get("beasts", []) as Array).size()),
		str((hist.get("ties", []) as Array).size()),
		str((hist.get("legendary_items", []) as Array).size()),
		str(cont.get("map_version", "")),
		str(cont.get("grid_file", "")),
		str(cont.get("qi_file", "")),
		str(cd.places.size()),
		str(cd.regions.size()),
		str(cd.routes.size()),
		str(gd.realms().size()),
		str(gd.named_items().size()),
		str(gd.cultivation_rules().get("seasons_per_year", 4)),
		JSON.stringify(wg.get("continent", {}).get("authored_rank", {}), "", true, true),
		JSON.stringify(wg.get("npc_builds", {}), "", true, true),
		JSON.stringify(wg.get("sects", {}).get("alignments", []), "", true, true),
		JSON.stringify(wg.get("people", {}).get("age_min_by_realm", []), "", true, true),
		JSON.stringify(gd.file(Talismans.CONFIG_FILE) if gd.registry.has_file(Talismans.CONFIG_FILE) else {}, "", true, true),
		JSON.stringify(gd.file("character_edges") if gd.registry.has_file("character_edges") else {}, "", true, true),
		JSON.stringify(gd.file(MapWorks.DATA_FILE) if gd.registry.has_file(MapWorks.DATA_FILE) else {}, "", true, true),
		JSON.stringify(gd.file(WorldBuilder.TRAVEL_FILE) if gd.registry.has_file(WorldBuilder.TRAVEL_FILE) else {}, "", true, true),
	])
	return "\n".join(parts).sha256_text().substr(0, 24)
