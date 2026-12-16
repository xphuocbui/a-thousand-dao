class_name WorldBuilder
extends RefCounted

## Builds a new game's world on the authored continent with its authored history (design/gdd/world-generation.md).

const HISTORY_FILE := "world_history"
const TRAVEL_FILE := "travel_rules"
const WORLD_SCHEMA_MIGRATION := 2
const _QCommon := preload("res://src/gameplay/session/query_common.gd")
const _NpcArcEngine := preload("res://src/gameplay/world/npc_arc_engine.gd")

## The year play starts (world_history.json start_year, Core Rule 11).
var current_year: int = 0
## The per-game rolls (Core Rule 10): slot id -> {kind, tile, candidate}; saved with the world, never shown.
var ledger: Dictionary = {}
## Problems found while building; empty on success (World Generation's Failed state names them).
var errors: PackedStringArray = []
## Continent place id -> World DB place id; sect key -> World DB sect id; cast key -> World DB person id.
var place_ids: Dictionary = {}
var sect_ids: Dictionary = {}
var person_ids: Dictionary = {}
## Rule 8a census stats populated by _step_random_fill.
var fill_report: Dictionary = {}
## Optional spy hook called during Rule 8a birth draws and admission checks (AC-WG-42 / AC-WG-45).
var birth_spy: Callable = Callable()

var _gd: GameData
var _tree: DaoDoTree
var _db: WorldDB
var _builds: BuildGenerator
var _items: ItemFactory
var _cd: ContinentData
var _hist: Dictionary
var _cfg: Dictionary
var _seed: String = ""


func _init(gd: GameData, tree: DaoDoTree) -> void:
	_gd = gd
	_tree = tree


## Builds the whole world into a new WorldDB. [param rng] drives random cultivators; [param game_seed] keys hidden rolls.
func generate(rng: RandomNumberGenerator, game_seed: String = "") -> WorldDB:
	_seed = game_seed if game_seed != "" else str(rng.seed)
	fill_report = {}
	_db = WorldDB.new()
	_builds = BuildGenerator.new(_gd, _tree, _db)
	_builds.trait_seed = _seed
	_items = ItemFactory.new(_gd)
	_cd = ContinentData.from_game_data(_gd)
	_hist = _gd.file(HISTORY_FILE)
	_cfg = _gd.world_gen().get("continent", {})
	if not _cd.errors.is_empty():
		errors.append_array(_cd.errors)
	if _hist.is_empty():
		errors.append("world_history.json is not in the game data (run tools/design/world/export_world.py)")
	if not errors.is_empty():
		return _db
	current_year = int(_hist.start_year)
	var spy: int = maxi(1, int(_gd.cultivation_rules().get("seasons_per_year", 4)))
	Ties.set_now(_db, current_year * spy)
	_step_base()
	_step_sects()
	_step_history()
	_step_cast()
	_step_beasts()
	_step_cast_legendary_items()
	_step_ties()
	_step_rolls()
	_step_sites()
	_step_resource_sites()
	_step_herb_grounds()
	_step_settlement_output()
	Provinces.build(_gd, _db)
	MapProduction.season(_gd, _db, true, false)
	Provinces.season(_gd, _db)
	ProvinceBuildings.place_start(_gd, _db)
	for v in _db.all(Provinces.TABLE):
		ProvinceBuildings.grow_sites(_gd, _db, v)
		ProvinceBuildings.project(_gd, _db, v)
	ProvinceBuildings.tally_halls(_gd, _db)
	_step_random_fill(rng)
	Families.at_start(_gd, _db, _seed, current_year * spy)
	_step_named_items(rng)
	_step_money()
	SectEconomy.seed_investment(_gd, _db)
	SectPolitics.setup(_gd, _db, _hist.get("territory", {}).get("grudges", []))
	_refresh_region_populations()
	WorldEconomy.build(_gd, _db, TravelGrid.of(_gd))
	GreatProjects.init_starting_projects(_gd, _db)
	_db.add(
		"world",
		{
			"id": "w_meta",
			"builder": "continent",
			"data_version": str(_hist.get("data_version", "")),
			"world_data_version": int(_hist.get("world_data_version", 0)),
			"map_version": str(_gd.file(ContinentData.DATA_FILE).get("map_version", "")),
			"seed": _seed,
			"ledger": ledger,
			"provinces_version": int(_gd.file(Provinces.FILE).get("provinces_version", 0)),
			"world_schema_migration": WORLD_SCHEMA_MIGRATION
		}
	)
	Market.new(_gd, _db, ItemFactory.new(_gd)).stock_guaranteed()
	if (
		_gd.registry != null
		and _gd.registry.has_file(InteractionRules.INTERACTIONS_FILE)
		and _db.get_record("world", InteractionService.LOANS_REC).is_empty()
	):
		InteractionService.tick_world_season(_gd, _db, current_year * spy, current_year, 0, "")
	StorytellerRules.ensure_default(_db, _gd)
	WorldLedgers.seed_from_history(_db, _gd)
	DaoLineages.bootstrap_initial_lineages(_db, current_year)
	DynamicAgesEngine.bootstrap_y1200(_db, _gd)
	var arc_seed: int = int(_seed) if _seed.is_valid_int() else int(RngUtils.stable_hash(_seed))
	_NpcArcEngine.bootstrap_y1200(_db, _gd, arc_seed, current_year * spy)
	WorldTicker.warm_world_caches(_gd, _db)
	return _db


func _refresh_region_populations() -> void:
	var pop := {}
	for person in _db.living_raw():
		if bool(person.get("alive", false)) and not bool(person.get("is_beast", false)):
			var rid: String = str(_db.get_record("places", str(person.get("location_id", ""))).get("region_id", ""))
			if rid != "":
				pop[rid] = int(pop.get(rid, 0)) + 1
	for r in _db.all("regions"):
		r["population"] = int(pop.get(str(r.id), 0))


func _step_money() -> void:
	var cfg: Dictionary = _gd.file("economy").get("money", {})
	if cfg.is_empty():
		return
	var res: Array = cfg.reserve_by_realm
	var lo: float = float(cfg.purse_start[0])
	var hi: float = float(cfg.purse_start[1])
	for p in _db.find("people", func(x): return x.alive and not x.get("is_beast", false)):
		var u: float = float(slot_pick("purse", str(p.id), 1000)) / 999.0
		p["linh_thach"] = snappedf(
			float(res[clampi(int(p.get("realm_index", 0)), 0, res.size() - 1)]) * (lo + (hi - lo) * u), 0.01
		)
	for s in _db.find(
		"sects", func(x): return str(x.get("kind", "")) == "great" and str(x.get("status", "")) == "active"
	):
		_db.put(MoneyLedger.TABLE, {"id": "pool:%s" % s.id, "balance": float(cfg.pool_start)})
		_db.put(MoneyLedger.TABLE, {"id": "stash:%s" % s.id, "balance": float(cfg.get("stash_start", 0.0))})
	MoneyLedger.new(_db).open_season()


## The database being built (valid after [method generate]).
func db() -> WorldDB:
	return _db


func _step_base() -> void:
	var kinds: Dictionary = _cfg.kinds
	var travel: Dictionary = _gd.file(TRAVEL_FILE)
	var grid := ContinentGrid.load_file(str(_gd.file(ContinentData.DATA_FILE).get("grid_file", "")))
	var works_cfg: Dictionary = _gd.file(MapWorks.DATA_FILE)
	var settled_kinds_w: Array = works_cfg.get("settled_kinds", [])
	var settled_cap_w: Array = works_cfg.get("settled_cap_kinds", settled_kinds_w)
	var prebuilt_w: Dictionary = works_cfg.get("prebuilt_density", {})
	for rid in _sorted_keys(_cd.regions):
		var r: Dictionary = _cd.regions[rid]
		r["_db"] = _db.add(
			"regions",
			{
				"name": str(r.name),
				"name_han": str(r.get("name_han", "")),
				"gloss": str(r.get("gloss", "")),
				"places": [],
				"continent_id": int(rid),
				"holder": str(r.get("holder", "")),
				"centre_tile": r.get("centre_tile", [0, 0])
			}
		)
	for pid in _sorted_keys(_cd.places):
		var p: Dictionary = _cd.places[pid]
		var k: Dictionary = kinds.get(str(p.kind), {"type": "son", "market": false, "bounties": false})
		var region: Dictionary = _cd.regions.get(int(p.region), {})
		var rec := {
			"name": str(p.name),
			"type": str(k.type),
			"kind": str(p.kind),
			"region_id": str(region.get("_db", "")),
			"density": float(p.get("density", 1.0)),
			"danger": int(p.get("danger", 1)),
			"market": bool(k.market),
			"bounties": bool(k.bounties),
			"links": [],
			"sect_id": "",
			"continent_id": int(pid),
			"tile": p.tile,
			"qi": Dictionary(p.get("qi", {})).duplicate(true),
			"holder": str(p.get("holder", "")),
			"territory": str(p.get("territory", "")),
			"name_han": str(p.get("name_han", "")),
			"gloss": str(p.get("gloss", ""))
		}
		for key in [
			"founded",
			"former",
			"lived",
			"former_name",
			"port",
			"river",
			"coast",
			"array",
			"resource",
			"livability",
			"site_grade",
			"no_site",
			"province",
			"v2_slot",
			"site_kind",
			"hall_of",
			"seat_moved"
		]:
			if p.has(key):
				rec[key] = p[key]
		_climate(rec, grid)
		if not rec.qi.is_empty() and str(p.kind) in settled_kinds_w:
			if str(p.kind) in settled_cap_w:
				rec.qi["settled"] = true
			rec.qi["prebuilt"] = float(prebuilt_w.get(str(p.kind), 0.0))
		var id: String = _db.add("places", rec)
		place_ids[int(pid)] = id
		if not region.is_empty():
			_db.get_record("regions", str(region._db)).places.append(id)
	for rt in _cd.routes:
		var a: String = place_ids.get(int(rt.a), "")
		var b: String = place_ids.get(int(rt.b), "")
		if a == "" or b == "":
			continue
		var t: float = snappedf(ContinentData.trip_seasons(rt, travel), 0.001)
		_link(a, b, t, rt)
		_link(b, a, t, rt)


func _link(a: String, b: String, t: float, rt: Dictionary) -> void:
	var links: Array = _db.get_record("places", a).links
	for l in links:
		if str(l.to) == b:
			if t < float(l.seasons):
				l.seasons = t
				l.kind = str(rt.kind)
				l.km = float(rt.km)
			return
	links.append({"to": b, "seasons": t, "kind": str(rt.kind), "km": float(rt.km)})


func _step_sects() -> void:
	var align_names := {}
	for a in _gd.world_gen().sects.alignments:
		align_names[str(a.id)] = str(a.name)
	for s in _hist.sects:
		var seat: String = place_ids.get(int(s.seat), "")
		var hq: Dictionary = _db.get_record("places", seat)
		var mp_raw: Variant = s.get("marriage_policy", null)
		var mp: String = str(mp_raw).strip_edges().to_lower() if mp_raw != null else ""
		var rec := {
			"name": str(s.name),
			"key": str(s.key),
			"kind": str(s.kind),
			"name_han": str(s.get("name_han", "")),
			"gloss": str(s.get("gloss", "")),
			"alignment": str(s.alignment),
			"alignment_name": str(align_names.get(str(s.alignment), "")),
			"specialty": str(s.specialty),
			"hq_place_id": seat,
			"region_id": str(hq.get("region_id", "")),
			"leader_id": "",
			"members": [],
			"status": "active",
			"founded_year": int(s.founded),
			"levels": Dictionary(s.levels).duplicate(true),
			"treasury": int(s.treasury),
			"leans": Array(s.get("leans", [])).duplicate(true),
			"tier": int(s.get("tier", 0)),
			"loyalty": s.get("loyalty", null),
			"doctrine": str(s.get("doctrine", "")),
			"archetype": str(s.get("archetype", "")),
			"marriage_policy": mp if mp != "" else "open",
			"capacity_mult": maxf(0.1, float(s.get("capacity_mult", 1.0)))
		}
		if s.has("lineage_elements"):
			rec["lineage_elements"] = Array(s.get("lineage_elements", [])).duplicate(true)
		if s.has("accepted_variants") and s.accepted_variants is Array:
			var av_out: Array = []
			for av in Array(s.get("accepted_variants", [])):
				var avs: String = str(av).strip_edges().to_lower()
				if avs != "" and not av_out.has(avs):
					av_out.append(avs)
			rec["accepted_variants"] = av_out
		if s.has("lineage") and s.lineage is Dictionary:
			rec["lineage"] = Dictionary(s.lineage).duplicate(true)
		if s.has("recruit_by") and s.recruit_by is Dictionary:
			rec["recruit_by"] = Dictionary(s.recruit_by).duplicate(true)
		var id: String = _db.add("sects", rec)
		sect_ids[str(s.key)] = id
		if not hq.is_empty():
			hq["sect_id"] = id
			if float(s.get("seat_array_density", 0.0)) > 0.0 and hq.has("qi") and not Dictionary(hq.qi).is_empty():
				hq.qi["seat_array"] = {"name": str(s.get("seat_array", "")), "density": float(s.seat_array_density)}
	for s in _hist.sects:
		var rec: Dictionary = _db.get_record("sects", sect_ids[str(s.key)])
		rec["lord_id"] = sect_ids.get(str(s.get("lord", "")), "")
		var regions: Array = []
		for rid in s.get("regions", []):
			var r: Dictionary = _cd.regions.get(int(rid), {})
			if not r.is_empty():
				regions.append(str(r._db))
		rec["regions"] = regions
	for f in _hist.fallen_sects:
		var ruin: String = _resolve_place_ref(f.get("ruin", null))
		var ruin_place: Dictionary = _db.get_record("places", ruin) if ruin != "" else {}
		var rs_raw: Variant = f.get("ruin_slot", null)
		var fmp_raw: Variant = f.get("marriage_policy", null)
		var fmp: String = str(fmp_raw).strip_edges().to_lower() if fmp_raw != null else ""
		sect_ids[str(f.key)] = _db.add(
			"sects",
			{
				"name": str(f.name),
				"key": str(f.key),
				"name_han": str(f.get("name_han", "")),
				"gloss": str(f.get("gloss", "")),
				"status": "fallen",
				"founded_year": int(f.founded),
				"fell_year": int(f.fell),
				"cause": str(f.get("cause", "")),
				"hq_place_id": ruin,
				"region_id": str(ruin_place.get("region_id", "")),
				"leader_id": "",
				"members": [],
				"alignment": "",
				"alignment_name": "",
				"specialty": "",
				"doctrine": str(f.get("doctrine", "")),
				"archetype": str(f.get("archetype", "")),
				"marriage_policy": fmp if fmp != "" else "open",
				"ruin_slot": str(rs_raw).strip_edges() if rs_raw != null else ""
			}
		)
	for p in _db.all("places"):
		for key in ["holder", "territory"]:
			p[key] = sect_ids.get(str(p.get(key, "")), "")
	for r in _db.all("regions"):
		r["holder"] = sect_ids.get(str(r.get("holder", "")), "")


func _step_history() -> void:
	for p in _hist.people:
		person_ids[str(p.key)] = _db.add("people", {"name": str(p.name), "alive": false, "pending": true})
	for e in _hist.events:
		var people: Array = []
		var places: Array = []
		for k in e.get("people", []):
			if person_ids.has(str(k)):
				people.append(person_ids[str(k)])
		for k in e.get("sects", []):
			if sect_ids.has(str(k)):
				people.append(sect_ids[str(k)])
		if e.has("place"):
			var pl_id: String = place_ids.get(int(e.place), "")
			if pl_id != "":
				places.append(pl_id)
		var data := {"id": str(e.id), "tier": str(e.tier), "authored": true, "text_en": str(e.get("text_en", ""))}
		for key in [
			"region", "slot", "item", "war", "famous", "feature", "tile", "secret", "writ", "judgement", "note"
		]:
			if e.has(key):
				data[key] = e[key]
		if e.has("region"):
			data["region_id"] = str(_cd.regions.get(int(e.region), {}).get("_db", ""))
		_db.log_event(int(e.year), 0, str(e.kind), str(e.text_vi), people, places, [], data)


func _step_cast() -> void:
	var ranks: Dictionary = _cfg.authored_rank
	var spy: int = maxi(1, int(_gd.cultivation_rules().get("seasons_per_year", 4)))
	for p in _hist.people:
		var pid: String = person_ids[str(p.key)]
		var sect: String = sect_ids.get(str(p.get("sect", "")), "")
		var raw_rank: String = str(p.get("rank", "")).strip_edges()
		if not bool(p.alive):
			var c := Character.new()
			c.name = str(p.name)
			c.alive = false
			c.gender = "female" if str(p.sex) == "F" else "male"
			c.realm_index = _realm_index(str(p.get("peak_realm", "luyen_khi")))
			c.death_cause = str(p.get("cause", ""))
			c.sect_id = sect
			c.sect_rank = str(ranks.get(raw_rank, ""))
			c.age = float(int(p.get("died", 0)) - int(p.born))
			var dead_r_life: float = maxf(1.0, float(_gd.realm(c.realm_index).get("lifespan", 120.0)))
			if (
				_QCommon.CANON_OLD_CAST.has(str(p.key))
				or c.age >= 0.92 * dead_r_life
			):
				c.aged_old = true
			var rec: Dictionary = c.to_dict()
			rec.merge(
				{
					"id": pid,
					"death_year": int(p.get("died", 0)),
					"born_year": int(p.born),
					"created_by": "history",
					"cast_key": str(p.key),
					"role": str(p.get("role", "")),
					"authored_rank": raw_rank
				},
				true
			)
			for key in ["abode_slot", "served_under"]:
				if p.has(key):
					rec[key] = str(p[key])
			_apply_social_fields(rec, p)
			_db.put("people", rec)
			continue
		var home: String = place_ids.get(int(p.home), "") if p.get("home") != null else ""
		var birthplace: String = place_ids.get(int(p.birthplace), home) if p.get("birthplace") != null else home
		var opts := {
			"realm_index": _realm_index(str(p.realm)),
			"sect_id": sect,
			"sect_rank": str(ranks.get(raw_rank, "")),
			"location_id": home,
			"birthplace": birthplace,
			"name": str(p.name),
			"gender": "female" if str(p.sex) == "F" else "male",
			"age": float(current_year - int(p.born)),
			"created_by": "cast",
			"id": pid
		}
		var sect_rec: Dictionary = _db.get_record("sects", sect) if sect != "" else {}
		if not sect_rec.is_empty():
			opts["archetype"] = str(sect_rec.specialty)
		var authored: Dictionary = _hist.get("cast_builds", {}).get(str(p.key), {})
		if not authored.is_empty():
			CastBuilds.make(
				_gd, _tree, _db, _items, _builds, p, authored, pid, sect, str(opts.sect_rank), home, current_year, _seed
			)
		else:
			var crng := RandomNumberGenerator.new()
			crng.seed = RngUtils.stable_hash("cast:" + str(p.key))
			opts["tree_alloc_budget_ms"] = 0.0
			opts["skip_power"] = true
			if p.has("fates") and p.fates != null:
				opts["fates"] = p.fates.duplicate(true) if (p.fates is Dictionary or p.fates is Array) else p.fates
			_builds.create_person(crng, opts)
		var rec: Dictionary = _db.get_record("people", pid)
		rec["birthplace"] = birthplace
		rec["cast_key"] = str(p.key)
		rec["born_year"] = int(p.born)
		rec["role"] = str(p.get("role", ""))
		rec["authored_rank"] = raw_rank
		var cast_r_life: float = maxf(1.0, float(_gd.realm(int(rec.get("realm_index", 0))).get("lifespan", 120.0)))
		if (
			_QCommon.CANON_OLD_CAST.has(str(p.key))
			or float(rec.get("age", 16.0)) >= 0.92 * cast_r_life
		):
			rec["aged_old"] = true
		_apply_social_fields(rec, p)
		if p.has("fates") and p.fates != null:
			rec["fates"] = p.fates.duplicate(true) if (p.fates is Dictionary or p.fates is Array) else p.fates
		var sec_txt: String = (
			str(p.secret)
			if (p.has("secret") and str(p.secret).strip_edges() != "")
			else (str(p.secrets) if (p.has("secrets") and str(p.secrets).strip_edges() != "") else "")
		)
		if sec_txt != "":
			rec["secret"] = sec_txt
			rec["secrets"] = sec_txt
		if p.has("wants") and str(p.wants).strip_edges() != "":
			rec["wants"] = str(p.wants)
		if authored.is_empty():
			rec["npc_traits"] = NpcTraits.from_authored(_gd, p.get("traits", {}), current_year * spy)
			NpcTraits.grant_authored(_gd, rec, Array(p.get("traits", {}).get("gained", [])), current_year * spy)
			_builds.refresh_power(pid)
		rec["build_source"] = "authored" if not authored.is_empty() else "stand-in"
		rec.erase("pending")
		if not sect_rec.is_empty():
			sect_rec.members.append(pid)
			if str(p.get("rank", "")) == "tong_chu":
				sect_rec.leader_id = pid
	for p in _hist.people:
		if p.has("master"):
			Ties.set_master(
				_gd, _db, str(person_ids[str(p.key)]), str(person_ids.get(str(p.master), "")), current_year * spy
			)
	for s in _db.find("sects", func(x): return x.status == "active" and str(x.leader_id) == ""):
		errors.append("sect %s has no living leader" % s.name)


func _step_beasts() -> void:
	var beast_cfg: Dictionary = _gd.file("creatures_linh_thu") if _gd.registry.has_file("creatures_linh_thu") else {}
	var nb_cfg: Dictionary = _gd.world_gen().get("npc_builds", {})
	var lv_base: int = int(nb_cfg.get("skill_level_base", 1))
	var lv_min: int = int(nb_cfg.get("skill_level_min", 1))
	var lv_max: int = maxi(lv_min, int(nb_cfg.get("skill_level_max", 9)))
	for b in _hist.get("beasts", []):
		var raw_owner: String = str(b.get("owner_id", ""))
		var is_wild: bool = raw_owner == ""
		var owner_id: String = "" if is_wild else str(person_ids.get(raw_owner, ""))
		var owner: Dictionary = _db.get_record("people", owner_id) if owner_id != "" else {}
		if not is_wild and (owner.is_empty() or not bool(owner.get("alive", false))):
			continue
		if is_wild and not bool(b.get("alive", true)):
			continue
		var pid: String = _db.add("people", {"name": str(b.name_hv), "alive": false, "pending": true})
		var crng := RandomNumberGenerator.new()
		crng.seed = RngUtils.stable_hash("beast:" + str(b.key))
		var fallback_loc: String = "" if is_wild else str(owner.get("location_id", ""))
		var home: String = (
			place_ids.get(int(b.home), fallback_loc)
			if b.get("home") != null
			else fallback_loc
		)
		if home == "" and not place_ids.is_empty():
			home = str(place_ids.values()[0])
		var opts := {
			"realm_index": _realm_index(str(b.realm)),
			"is_beast": true,
			"location_id": home,
			"name": str(b.name_hv),
			"gender": "female" if str(b.get("sex", "")) == "F" else "male",
			"age": float(current_year - int(b.born)),
			"created_by": "cast",
			"id": pid
		}
		if b.has("stage"):
			opts["stage"] = int(b.stage)
		if b.has("root") and b.root is Dictionary:
			opts["linh_can"] = Dictionary(b.root).duplicate(true)
		_builds.create_person(crng, opts)
		var rec: Dictionary = _db.get_record("people", pid)
		rec.erase("pending")
		rec.erase("beast_tags")
		var btags: Array = Array(b.get("tags", [])).duplicate()
		var fid: String = str(b.get("family_id", ""))
		if fid == "" and not beast_cfg.is_empty():
			fid = BeastKeeper.infer_family(beast_cfg, btags)
		rec.merge(
			{
				"cast_key": str(b.key),
				"born_year": int(b.born),
				"owner_id": owner_id,
				"loyalty": 0 if is_wild else int(b.get("loyalty", 50)),
				"species": str(b.get("species", "")),
				"tags": btags,
				"family_id": fid,
				"tu_vi": 0.0,
				"is_natal": false,
				"bond_years": 0.0,
				"injured_seasons": 0,
				"injured_this_season": false,
				"hatched_this_season": false,
				"advance_insight_pp": 0.0,
				"active_in_combat": not is_wild,
				"nickname": ""
			},
			true
		)
		var ppath: String = str(b.get("portrait_path", ""))
		if ppath != "":
			rec["portrait_path"] = ppath
		for dk in ["root", "combat", "bond"]:
			if b.has(dk) and b[dk] is Dictionary:
				rec[dk] = Dictionary(b[dk]).duplicate(true)
		_db.put("people", rec)
		person_ids[str(b.key)] = pid
		if not is_wild:
			var owned: Array = Array(owner.get("beasts", []))
			if not owned.has(pid):
				owned.append(pid)
			owner["beasts"] = owned
			var nt_floor: int = clampi(lv_base + int(owner.get("realm_index", 0)), lv_min, lv_max)
			var owner_skills: Dictionary = owner.get("skills", {}) if owner.get("skills") is Dictionary else {}
			var cur_nt_v: Variant = owner_skills.get("ngu_thu", null)
			var cur_nt_lv: int = (
				int((cur_nt_v as Dictionary).get("level", 0))
				if cur_nt_v is Dictionary
				else (int(cur_nt_v) if (cur_nt_v is int or cur_nt_v is float) else 0)
			)
			if cur_nt_lv < nt_floor:
				owner_skills["ngu_thu"] = {"level": nt_floor, "xp": 0.0}
				owner["skills"] = owner_skills
			_db.put("people", owner)
			_builds.refresh_power(owner_id)


func _step_ties() -> void:
	var season: int = current_year * maxi(1, int(_gd.cultivation_rules().get("seasons_per_year", 4)))
	var pinned: Array = []
	var master_ties: Array = []
	var soft: Array = []
	for t in _hist.get("ties", []):
		var kind: String = str(t.kind)
		if kind == "master":
			master_ties.append(t)
		elif kind in ["kin", "ket_nghia", "dao_lu", "feud"]:
			pinned.append(t)
		elif kind in ["friend", "rival", "enmity", "debt"]:
			soft.append(t)
	for t in master_ties:
		var disciple_id: String = str(person_ids.get(str(t.get("a", "")), ""))
		var master_id: String = str(person_ids.get(str(t.get("b", "")), ""))
		if disciple_id == "" or master_id == "" or disciple_id == master_id:
			continue
		var disciple: Dictionary = _db.get_record("people", disciple_id)
		if disciple.is_empty():
			continue
		var existing_master: String = str(disciple.get("master_id", ""))
		if (
			existing_master != ""
			and existing_master != master_id
			and not _db.peek_record("people", existing_master).is_empty()
		):
			continue
		Ties.set_master(_gd, _db, disciple_id, master_id, season)
	for t in pinned:
		var a: String = str(person_ids.get(str(t.a), ""))
		var b: String = str(person_ids.get(str(t.b), ""))
		if a == "" or b == "":
			continue
		if str(t.kind) == "feud":
			Ties.set_feud(_gd, _db, a, b, season)
		else:
			Ties.add_pinned(_gd, _db, a, b, str(t.kind), season, true)
	soft.sort_custom(
		func(x, y):
			var sx: int = int(x.get("s", 0))
			var sy: int = int(y.get("s", 0))
			if sx != sy:
				return sx > sy
			return str(x.a) < str(y.a) if str(x.a) != str(y.a) else str(x.b) < str(y.b)
	)
	for t in soft:
		var a: String = str(person_ids.get(str(t.a), ""))
		var b: String = str(person_ids.get(str(t.b), ""))
		if a == "" or b == "":
			continue
		if str(t.kind) == "debt":
			Ties.write_debt(_gd, _db, a, b, int(t.get("s", 0)), season)
		else:
			Ties.write_soft(_gd, _db, a, b, str(t.kind), int(t.get("s", 0)), season)


## Formula C: the candidate index for [param slot_id] of [param kind] among [param n].
func slot_pick(kind: String, slot_id: String, n: int) -> int:
	return RngUtils.stable_hash("%s:%s:%s" % [_seed, kind, slot_id]) % maxi(n, 1)


func _step_rolls() -> void:
	for s in _hist.hidden_slots:
		var slot_id: String = str(s.slot)
		var i: int = slot_pick("slot", slot_id, s.candidates.size())
		ledger[slot_id] = {
			"family": "slot",
			"slot": slot_id,
			"kind": str(s.kind),
			"tile": s.candidates[i],
			"candidate": i,
			"origin": str(s.get("origin", "")),
			"name": str(s.get("name", "")).strip_edges(),
			"name_han": str(s.get("name_han", "")).strip_edges(),
			"lore": str(s.get("lore", "")).strip_edges(),
		}
	for s in _hist.tile_secrets:
		var slot_id: String = str(s.slot)
		var i: int = slot_pick("tile_secret", slot_id, s.candidates.size())
		ledger[slot_id] = {
			"family": "tile_secret",
			"slot": slot_id,
			"kind": str(s.kind),
			"tile": s.candidates[i],
			"candidate": i,
			"region": int(s.region),
			"name": str(s.get("name", "")).strip_edges(),
			"name_han": str(s.get("name_han", "")).strip_edges(),
			"lore": str(s.get("lore", "")).strip_edges(),
		}


static func _climate(rec: Dictionary, grid: ContinentGrid) -> void:
	if grid == null or not grid.errors.is_empty() or not rec.has("tile"):
		return
	rec["temp_c"] = snappedf(grid.temperature_c(int(rec.tile[0]), int(rec.tile[1])), 0.1)
	rec["rain_mm"] = grid.rainfall_mm(int(rec.tile[0]), int(rec.tile[1]))


func _step_sites() -> void:
	var kinds: Dictionary = _cfg.kinds
	var lands: Array = []
	var grid := ContinentGrid.load_file(str(_gd.file(ContinentData.DATA_FILE).get("grid_file", "")))
	for f in _hist.get("famous_sites", []):
		var k: Dictionary = kinds.get(str(f.kind), {"type": "son"})
		var tile: Array = f.tile
		var region_cid: int = int(f.region) if int(f.region) > 0 else grid.region(int(tile[0]), int(tile[1]))
		var raw_fs_key: String = str(f.get("key", "")).strip_edges()
		if raw_fs_key == "":
			raw_fs_key = str(f.get("id", "")).strip_edges()
		if raw_fs_key == "":
			raw_fs_key = str(f.name).strip_edges()
		var fs_key: String = (
			raw_fs_key
			if raw_fs_key.begins_with("site.")
			else ("site." + raw_fs_key if raw_fs_key != "" else "")
		)
		var rec := {
			"name": str(f.name),
			"type": str(k.type),
			"kind": str(f.kind),
			"region_id": _region_db(region_cid),
			"density": float(f.get("density", 1.0)),
			"danger": int(f.get("danger", 1)),
			"market": false,
			"bounties": false,
			"links": [],
			"sect_id": "",
			"tile": tile,
			"qi": f.get("qi", {}).duplicate(true),
			"famous": true,
			"famous_site_key": fs_key,
			"holder": sect_ids.get(str(f.get("holder", "")), ""),
			"name_han": str(f.get("name_han", "")),
			"gloss": str(f.get("gloss", "")),
			"note": str(f.get("note", "")).strip_edges(),
			"lore": str(f.get("lore", "")).strip_edges()
		}
		if f.has("cycle"):
			rec["cycle"] = f.cycle
		_climate(rec, grid)
		var id: String = _db.add("places", rec)
		_add_to_region(id, rec.region_id)
		if str(f.kind) == "blessed_land":
			lands.append(
				{
					"name": str(f.name),
					"tiles": f.get("tile_list", [tile]),
					"dD": float(f.get("dD3", 0.0)),
					"element": str(f.get("element", "")),
					"push": float(f.get("push", 0)),
					"slot": "",
					"active": true
				}
			)
	for s in _hist.hidden_slots:
		var roll: Dictionary = ledger[str(s.slot)]
		var i: int = int(roll.candidate)
		var cq: Dictionary = s.candidate_qi[i] if i < s.candidate_qi.size() else {}
		var kind: String = "blessed_land" if str(s.kind).begins_with("blessed") else str(s.kind)
		var k: Dictionary = kinds.get(kind, {"type": "son"})
		var region: String = _region_db(int(s.regions[i]) if i < s.regions.size() else 0)
		var rec := {
			"name": _hidden_name(s, kind, region),
			"type": str(k.type),
			"kind": kind,
			"region_id": region,
			"density": float(cq.get("density", 1.0)),
			"danger": int(cq.get("danger", 1)),
			"market": false,
			"bounties": false,
			"links": [],
			"sect_id": "",
			"tile": s.candidates[i],
			"qi": cq.get("qi", {}).duplicate(true),
			"hidden": true,
			"slot": str(s.slot),
			"hidden_slot_id": str(s.slot),
			"name_han": str(s.get("name_han", "")).strip_edges(),
			"lore": str(s.get("lore", "")).strip_edges(),
			"hidden_h": float(s.get("hidden_h", 1000)),
			"origin_event": str(s.get("origin", "")),
			"owner_key": str(s.get("owner", ""))
		}
		_climate(rec, grid)
		var id: String = _db.add("places", rec)
		_add_to_region(id, region)
		roll["place_id"] = id
		if kind == "blessed_land":
			lands.append(
				{
					"name": rec.name,
					"tiles": s.tile_lists[i] if s.has("tile_lists") else [s.candidates[i]],
					"dD": float(s.get("dD3", 0.0)),
					"element": str(s.get("element", "")),
					"push": float(s.get("push", 0)),
					"slot": str(s.slot),
					"active": false
				}
			)
	var names: Dictionary = _cfg.get("element_names", {})
	var by_tile := {}
	for p in _db.all("places"):
		if p.has("tile"):
			var key := Vector2i(int(p.tile[0]), int(p.tile[1]))
			if not by_tile.has(key):
				by_tile[key] = []
			by_tile[key].append(p)
	for land in lands:
		var push := {}
		var el: String = str(names.get(str(land.element), ""))
		if el != "":
			push[el] = float(land.push)
		for t in land.tiles:
			for p in by_tile.get(Vector2i(int(t[0]), int(t[1])), []):
				if not p.qi.has("layer3"):
					p.qi["layer3"] = []
				p.qi.layer3.append(
					{"name": land.name, "dD": land.dD, "push": push, "slot": land.slot, "active": land.active}
				)


func _step_resource_sites() -> void:
	var mp: Dictionary = _gd.file(MapProduction.DATA_FILE)
	var kinds: Array = mp.get("site_kinds", [])
	var n: int = Array(mp.get("reserve_start_choices", [1.0])).size()
	for p in _db.all("places"):
		if (
			str(p.get("site_kind", p.get("kind", ""))) in kinds
			and not bool(p.get("hidden", false))
			and not bool(p.get("no_site", false))
		):
			var cid_s: String = str(p.get("continent_id", p.id))
			var pick: int = slot_pick("reserve", cid_s, n)
			p["site"] = MapProduction.init_site(_gd, p, pick)
			ledger["reserve:%s" % cid_s] = {"family": "reserve", "candidate": pick, "place_id": str(p.id)}


func _herb_fit_ctx() -> Dictionary:
	var mp_data: Dictionary = _gd.file(MapProduction.DATA_FILE)
	var herbs_doc: Dictionary = _gd.file(HerbFit.HERBS_FILE)
	var map_data: Dictionary = _gd.file(LandQi.DATA_FILE)
	var ci: Dictionary = map_data.get("climate_index", {"t_c": [-20.0, 30.0], "r_mm": [0.0, 4000.0]})
	return {
		"mp": mp_data,
		"fit_min": float(mp_data.get("herb_ground", {}).get("fit_min", 0.6)),
		"fit_cfg": herbs_doc.get("fit", {}),
		"all_herbs": herbs_doc.get("herbs", []),
		"t_lo": float(ci.t_c[0]),
		"t_span": float(ci.t_c[1]) - float(ci.t_c[0]),
		"r_lo": float(ci.r_mm[0]),
		"r_span": float(ci.r_mm[1]) - float(ci.r_mm[0]),
		"d_cap_l3": float(map_data.get("match", {}).get("density_cap_l3", 1.0))
	}


func _step_settlement_output() -> void:
	var ctx: Dictionary = _herb_fit_ctx()
	var w: Dictionary = ctx.mp.get("settlement_output", {}).get("w_size", {})
	for p in _db.all("places"):
		if not w.has(str(p.get("kind", ""))) or p.get("qi", {}).is_empty() or bool(p.get("hidden", false)):
			continue
		p["local"] = MapProduction.init_local(
			_gd,
			p,
			_place_herb_fits(
				p, ctx.fit_cfg, ctx.all_herbs, ctx.fit_min, ctx.t_lo, ctx.t_span, ctx.r_lo, ctx.r_span, ctx.d_cap_l3
			)
		)


func _step_herb_grounds() -> void:
	var ctx: Dictionary = _herb_fit_ctx()
	var hg: Dictionary = ctx.mp.get("herb_ground", {})
	var kinds_set := {}
	for k in hg.get("kinds", []):
		kinds_set[str(k)] = true
	var reserve_n: int = Array(ctx.mp.get("reserve_start_choices", [1.0])).size()
	for p in _db.all("places"):
		if not kinds_set.has(str(p.get("kind", ""))) or p.get("qi", {}).is_empty():
			continue
		var grounds: Array = _place_herb_fits(
			p, ctx.fit_cfg, ctx.all_herbs, ctx.fit_min, ctx.t_lo, ctx.t_span, ctx.r_lo, ctx.r_span, ctx.d_cap_l3
		)
		if not grounds.is_empty():
			p["herb_grounds"] = grounds
			if not bool(p.get("no_site", false)):
				p["herb_site"] = MapProduction.init_herb_site(
					_gd, p, slot_pick("herb_reserve", str(p.get("continent_id", p.id)), reserve_n)
				)


static func _place_herb_fits(
	p: Dictionary,
	fit_cfg: Dictionary,
	all_herbs: Array,
	fit_min: float,
	t_lo: float,
	t_span: float,
	r_lo: float,
	r_span: float,
	d_cap_l3: float
) -> Array:
	if not p.has("temp_c") or not p.has("rain_mm"):
		return []
	var qi: Dictionary = p.get("qi", {})
	if qi.is_empty():
		return []
	var cl_t: float = clampf((float(p.temp_c) - t_lo) / t_span * 100.0, 0.0, 100.0)
	var cl_r: float = clampf((float(p.rain_mm) - r_lo) / r_span * 100.0, 0.0, 100.0)
	var l3_d: float = 0.0
	var l3_pushes: Dictionary = {}
	if qi.has("layer3"):
		var l3_items: Array = LandQi.active_layer3(qi)
		if not l3_items.is_empty():
			var add_d: float = 0.0
			for item in l3_items:
				add_d += float(item.get("dD", 0.0))
				if item.get("push", null) is Dictionary:
					for ek in item["push"] as Dictionary:
						l3_pushes[ek] = float(l3_pushes.get(ek, 0.0)) + float((item["push"] as Dictionary)[ek])
			l3_d = minf(d_cap_l3, add_d)
	var d_eff: float = float(p.get("density", 1.0)) + l3_d
	var out: Array = []
	for h in all_herbs:
		var f: float = HerbFit.fit_value(fit_cfg, h, qi, cl_t, cl_r, d_eff, l3_pushes)
		if f >= fit_min:
			out.append({"herb": str(h.id), "fit": snappedf(f, 0.01)})
	return out


static func _resolve_l10n_optional(domain: String, rec_id: String, field: String) -> String:
	if rec_id == "" or not Engine.has_meta(&"_game_query_l10n_provider"):
		return ""
	var ref_v: Variant = Engine.get_meta(&"_game_query_l10n_provider", null)
	if ref_v is WeakRef:
		var inst: Variant = (ref_v as WeakRef).get_ref()
		if inst != null and inst is Object and (inst as Object).has_method(&"resolve_optional_data"):
			return str((inst as Object).call(&"resolve_optional_data", domain, rec_id, field)).strip_edges()
	return ""


func _hidden_name(s: Dictionary, kind: String, region: String) -> String:
	var slot_id: String = str(s.get("slot", "")).strip_edges()
	if slot_id != "":
		var ov_name: String = _resolve_l10n_optional("world_history", "hidden_slot." + slot_id, "name")
		if ov_name != "":
			return ov_name
	var authored_name: String = str(s.get("name", "")).strip_edges()
	if authored_name != "":
		return authored_name
	var rname: String = str(_db.get_record("regions", region).get("name", ""))
	var owner: String = str(s.get("owner", ""))
	if owner != "":
		var person: String = person_ids.get(owner, "")
		if person != "":
			return "Động phủ của %s" % _db.get_record("people", person).name
		for f in _hist.fallen_sects:
			if str(f.key) == owner:
				return "Di chỉ %s" % f.name
	match kind:
		"secret_realm":
			return "Bí cảnh ở %s" % rname
		"blessed_land":
			return "Phúc địa ở %s" % rname
		"ruin":
			return "Di tích ở %s" % rname
	return "Động phủ ở %s" % rname


func _region_db(continent_region: int) -> String:
	return str(_cd.regions.get(continent_region, {}).get("_db", ""))


func _add_to_region(place_id: String, region_id: String) -> void:
	var r: Dictionary = _db.get_record("regions", region_id)
	if not r.is_empty():
		r.places.append(place_id)


## Formula A: the realm headcount targets for a world of [param n] (largest remainder, ties to the lower realm).
static func realm_targets(n: int, weights: Array) -> Array:
	var total: float = 0.0
	for w in weights:
		total += float(w)
	var raw: Array = []
	var t: Array = []
	var left: int = n
	for w in weights:
		var rv: float = float(n) * float(w) / total
		var iv: int = int(floor(rv))
		raw.append(rv)
		t.append(iv)
		left -= iv
	var order: Array = range(weights.size())
	order.sort_custom(
		func(a, b): return (raw[a] - t[a]) > (raw[b] - t[b]) or ((raw[a] - t[a]) == (raw[b] - t[b]) and a < b)
	)
	for k in left:
		t[order[k]] += 1
	return t


## Formula E: draws a birthplace place Dictionary on [param rng] (duck-typed: randf()).
static func draw_birthplace(
	rng: Variant,
	own_places: Array,
	own_weights: Array,
	all_places: Array,
	all_weights: Array,
	local_recruit: float,
	is_wind: bool
) -> Dictionary:
	var u_g: float = rng.randf()
	if not is_wind and u_g < local_recruit and not own_places.is_empty():
		var ow: float = 0.0
		for w in own_weights:
			ow += maxf(float(w), 0.0)
		if ow > 0.0:
			return _weighted_variant(rng, own_places, own_weights, ow)
	return _weighted_variant(rng, all_places, all_weights)


## Runs Rule 8a random fill directly on an existing [param db] (used by unit tests with minimal fixtures). Returns [member fill_report].
func run_random_fill(
	rng: RandomNumberGenerator, db: WorldDB, builds: BuildGenerator, game_seed: String, year: int = 1200
) -> Dictionary:
	_db = db
	_builds = builds
	_cfg = _gd.world_gen().get("continent", {})
	_seed = game_seed
	current_year = year
	fill_report = {}
	_step_random_fill(rng)
	return fill_report


func _step_random_fill(rng: RandomNumberGenerator) -> void:
	var pc: Dictionary = _gd.world_gen().people
	var n: int = maxi(int(pc.world_cultivators), int(pc.world_cultivators_min))
	var targets: Array = realm_targets(n, _gd.world_gen().realm_distribution.map(func(x): return float(x.weight)))
	var living: Array = _db.find("people", func(p): return p.alive and not p.get("is_beast", false))
	var fill: Array = []
	for r in targets.size():
		var k_r: int = living.filter(func(p): return int(p.realm_index) == r).size()
		for i in maxi(int(targets[r]) - k_r, 0):
			fill.append(r)
	fill = RngUtils.shuffled(rng, fill)
	var active_sects: Array = _db.find("sects", func(x): return str(x.get("status", "")) == "active")
	active_sects.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool: return str(a.get("key", a.id)) < str(b.get("key", b.id))
	)
	var cap: Dictionary = _cfg.sect_capacity
	var fill_frac: float = float(cap.fill)
	var openings := {}
	var initial_openings := {}
	var target_by_sect := {}
	var total_targets: int = 0
	var total_openings: int = 0
	for s in active_sects:
		var sid: String = str(s.id)
		var base: float = float(cap.cap_base.great if str(s.get("kind", "")) == "great" else cap.cap_base.minor)
		var capacity: int = int(
			floor(
				(
					base
					* maxf(0.1, float(s.get("capacity_mult", 1.0)))
					* (1.0 + float(cap.i) * float(s.get("levels", {}).get("institutions", 0)))
				)
			)
		)
		s["capacity"] = capacity
		var target_s: int = int(floor(fill_frac * float(capacity)))
		var open_s: int = maxi(0, target_s - Array(s.get("members", [])).size())
		target_by_sect[sid] = target_s
		openings[sid] = open_s
		initial_openings[sid] = open_s
		total_targets += target_s
		total_openings += open_s
	var k_out: int = living.filter(func(p): return str(p.get("sect_id", "")) == "").size()
	var loose_budget: int = n - total_targets - k_out
	var local_recruit: float = float(_cfg.get("local_recruit", 0.75))
	var admit_tries: int = int(_cfg.get("admit_tries", 8))
	var place_cmp := func(a: Dictionary, b: Dictionary) -> bool:
		var ca: int = int(a.get("continent_id", 0))
		var cb: int = int(b.get("continent_id", 0))
		return ca < cb if ca != cb else str(a.id) < str(b.id)
	var settled_all: Array = _db.find(
		"places", func(p): return str(p.get("kind", "")) in _cfg.settled_kinds and not bool(p.get("hidden", false))
	)
	if settled_all.is_empty():
		settled_all = _db.all("places").duplicate()
	settled_all.sort_custom(place_cmp)
	var settle_w_cfg: Dictionary = _cfg.settle_weight
	var settled_all_w: Array = settled_all.map(func(p): return float(settle_w_cfg.get(str(p.get("kind", "")), 1)))
	var settled_by_region := {}
	for i in settled_all.size():
		var p: Dictionary = settled_all[i]
		var rid: String = str(p.get("region_id", ""))
		if not settled_by_region.has(rid):
			settled_by_region[rid] = {"places": [], "weights": []}
		settled_by_region[rid].places.append(p)
		settled_by_region[rid].weights.append(settled_all_w[i])
	var wild_all: Array = _db.find(
		"places", func(p): return str(p.get("kind", "")) in _cfg.wild_kinds and not bool(p.get("hidden", false))
	)
	wild_all.sort_custom(place_cmp)
	var wild_by_region := {}
	for p in wild_all:
		var rid: String = str(p.get("region_id", ""))
		if not wild_by_region.has(rid):
			wild_by_region[rid] = []
		wild_by_region[rid].append(p)
	var own_ground := {}
	var own_ground_w := {}
	var own_ground_set := {}
	var seat_tile := {}
	var is_wind_by_sect := {}
	var random_by_sect := {}
	var local_by_sect := {}
	for s in active_sects:
		var sid: String = str(s.id)
		var og: Array = []
		if str(s.get("kind", "")) == "great":
			og = settled_all.filter(func(p): return str(p.get("territory", "")) == sid)
			if og.is_empty():
				var regs: Array = Array(s.get("regions", []))
				og = settled_all.filter(func(p): return regs.has(str(p.get("region_id", ""))))
		else:
			var lord_id: String = str(s.get("lord_id", ""))
			var seat_reg: String = str(s.get("region_id", ""))
			if lord_id != "":
				og = settled_all.filter(
					func(p): return str(p.get("territory", "")) == lord_id and str(p.get("region_id", "")) == seat_reg
				)
			if og.is_empty() and seat_reg != "":
				og = settled_all.filter(func(p): return str(p.get("region_id", "")) == seat_reg)
		if og.is_empty():
			og = settled_all
		var og_set := {}
		for p in og:
			og_set[str(p.id)] = true
		own_ground[sid] = og
		own_ground_w[sid] = og.map(func(p): return float(settle_w_cfg.get(str(p.get("kind", "")), 1)))
		own_ground_set[sid] = og_set
		seat_tile[sid] = _tile_vec(_db.get_record("places", str(s.get("hq_place_id", ""))))
		is_wind_by_sect[sid] = SectAdmission.variants_of(_gd, s).has("phong")
		random_by_sect[sid] = 0
		local_by_sect[sid] = 0

	var realm_by_rank: Array = _cfg.rank_by_realm
	var est_members: int = mini(total_openings, fill.size()) + (living.size() - k_out)
	var est_loose: int = maxi(1, fill.size() + living.size() - est_members)
	var loose_settle_est: float = clampf(
		(float(_cfg.npc_settled_share) * float(fill.size() + living.size()) - float(est_members)) / float(est_loose),
		0.0,
		1.0
	)
	var fill_idx: int = 0
	var idx_by_realm := {}
	var empty_openings: int = 0
	var redraws: int = 0
	var loose_count: int = 0
	var created_pids: Array = []
	for sect in active_sects:
		var sid: String = str(sect.id)
		var skey: String = str(sect.get("key", sid))
		var is_wind: bool = bool(is_wind_by_sect[sid])
		var og_places: Array = own_ground[sid]
		var og_weights: Array = own_ground_w[sid]
		while int(openings[sid]) > 0 and fill_idx < fill.size():
			var k: int = fill_idx
			var r: int = int(fill[fill_idx])
			fill_idx += 1
			var k_realm: int = int(idx_by_realm.get(r, 0))
			idx_by_realm[r] = k_realm + 1
			var rank: String = str(realm_by_rank[clampi(r, 0, realm_by_rank.size() - 1)])
			var chosen_sect: Dictionary = {}
			var birthplace: Dictionary = {}
			var lc: LinhCan = null
			for try_idx in range(admit_tries + 1):
				var stream_key: String = "%s:birth:%d:%d" % [_seed, k, try_idx]
				var brng := RandomNumberGenerator.new()
				brng.seed = RngUtils.stable_hash(stream_key)
				birthplace = draw_birthplace(
					brng, og_places, og_weights, settled_all, settled_all_w, local_recruit, is_wind
				)
				var land: Dictionary = LinhCan.province_land(_gd, birthplace)
				lc = LinhCan.roll(_gd, brng, land)
				if birth_spy.is_valid():
					birth_spy.call(
						{
							"event": "birth_rolled",
							"phase": "sect",
							"candidate_index": k,
							"try_index": try_idx,
							"sect_id": sid,
							"sect_key": skey,
							"birthplace_id": str(birthplace.get("id", "")),
							"birthplace": birthplace,
							"land": land,
							"linh_can": lc,
							"stream_key": stream_key
						}
					)
				var ok_self: bool = SectAdmission.admits_for_rank(_gd, sect, lc, rank)
				if birth_spy.is_valid():
					birth_spy.call(
						{
							"event": "admission_test",
							"candidate_index": k,
							"try_index": try_idx,
							"sect_id": sid,
							"sect_key": skey,
							"rank": rank,
							"passed": ok_self
						}
					)
				if ok_self:
					chosen_sect = sect
					break
				var bp_id: String = str(birthplace.get("id", ""))
				var bp_tile: Vector2i = _tile_vec(birthplace)
				var tier_own: Array = []
				var tier_other: Array = []
				for other in active_sects:
					var osid: String = str(other.id)
					if osid == sid or int(openings[osid]) <= 0:
						continue
					var ok_other: bool = SectAdmission.admits_for_rank(_gd, other, lc, rank)
					if birth_spy.is_valid():
						birth_spy.call(
							{
								"event": "admission_test",
								"candidate_index": k,
								"try_index": try_idx,
								"sect_id": osid,
								"sect_key": str(other.get("key", osid)),
								"rank": rank,
								"passed": ok_other
							}
						)
					if not ok_other:
						continue
					var entry := {
						"sect": other, "dist": _sq_dist(seat_tile[osid], bp_tile), "key": str(other.get("key", osid))
					}
					if Dictionary(own_ground_set[osid]).has(bp_id):
						tier_own.append(entry)
					else:
						tier_other.append(entry)
				var pick_tier: Array = tier_own if not tier_own.is_empty() else tier_other
				if not pick_tier.is_empty():
					pick_tier.sort_custom(
						func(a: Dictionary, b: Dictionary) -> bool:
							return int(a.dist) < int(b.dist) if int(a.dist) != int(b.dist) else str(a.key) < str(b.key)
					)
					chosen_sect = pick_tier[0].sect
					break
				if loose_budget > 0:
					loose_budget -= 1
					chosen_sect = {}
					break
				elif try_idx < admit_tries:
					redraws += 1
					continue
				else:
					empty_openings += 1
					openings[sid] = int(openings[sid]) - 1
					chosen_sect = {}
					break
			var bp_id_final: String = str(birthplace.get("id", ""))
			var opts := {
				"realm_index": r,
				"created_by": "worldgen",
				"linh_can": lc,
				"birthplace": bp_id_final,
				"take_linh_can": not birth_spy.is_valid()
			}
			if not chosen_sect.is_empty():
				var csid: String = str(chosen_sect.id)
				opts["sect_id"] = csid
				opts["sect_rank"] = rank
				opts["location_id"] = str(chosen_sect.hq_place_id)
				opts["skip_power"] = true
				if rng.randf() < float(_gd.world_gen().sects.member_archetype_share):
					opts["archetype"] = str(chosen_sect.specialty)
				var pid: String = _builds.create_person(rng, opts)
				created_pids.append(pid)
				var rec: Dictionary = _db.get_record("people", pid)
				rec["born_year"] = current_year - int(floor(float(rec.age)))
				openings[csid] = int(openings[csid]) - 1
				chosen_sect.members.append(pid)
				random_by_sect[csid] = int(random_by_sect[csid]) + 1
				if Dictionary(own_ground_set[csid]).has(bp_id_final):
					local_by_sect[csid] = int(local_by_sect[csid]) + 1
				_join(rec, chosen_sect, r, k_realm, false)
				_builds.refresh_power(pid)
			else:
				loose_count += 1
				var bp_reg: String = str(birthplace.get("region_id", ""))
				var reg_settled: Dictionary = settled_by_region.get(bp_reg, {})
				var reg_wild: Array = wild_by_region.get(bp_reg, [])
				if reg_wild.is_empty() or rng.randf() < loose_settle_est:
					opts["location_id"] = (
						str(_weighted_variant(rng, reg_settled.places, reg_settled.weights).id)
						if not reg_settled.is_empty()
						else bp_id_final
					)
				else:
					opts["archetype"] = "tan_tu" if rng.randf() < float(pc.loose_tan_tu_share) else ""
				var pid: String = _builds.create_person(rng, opts)
				created_pids.append(pid)
				var rec: Dictionary = _db.get_record("people", pid)
				rec["born_year"] = current_year - int(floor(float(rec.age)))
				if str(rec.location_id) == "":
					rec["location_id"] = _wild_home_in_region(rec, bp_reg, rng, reg_wild, bp_id_final)

	var remaining: int = fill.size() - fill_idx
	if remaining > 0:
		var settled_kinds_set := {}
		for sk in _cfg.settled_kinds:
			settled_kinds_set[str(sk)] = true
		var total_people: int = fill.size() + living.size()
		var already_settled: int = 0
		for p in _db.find("people", func(x): return x.alive and not x.get("is_beast", false)):
			if str(p.get("sect_id", "")) != "":
				already_settled += 1
			else:
				var loc: Dictionary = _db.get_record("places", str(p.get("location_id", "")))
				if not loc.is_empty() and settled_kinds_set.has(str(loc.get("kind", ""))):
					already_settled += 1
		var loose_settle: float = clampf(
			(float(_cfg.npc_settled_share) * float(total_people) - float(already_settled)) / float(remaining), 0.0, 1.0
		)
		while fill_idx < fill.size():
			var k: int = fill_idx
			var r: int = int(fill[fill_idx])
			fill_idx += 1
			loose_count += 1
			var go_settled: bool = wild_all.is_empty() or rng.randf() < loose_settle
			var loc_id: String = ""
			var region_id: String = ""
			if go_settled:
				var loc_place: Dictionary = _weighted_variant(rng, settled_all, settled_all_w)
				loc_id = str(loc_place.get("id", ""))
				region_id = str(loc_place.get("region_id", ""))
			else:
				region_id = str(RngUtils.pick(rng, wild_all).get("region_id", ""))
			var reg_settled: Dictionary = settled_by_region.get(region_id, {})
			var stream_key: String = "%s:birth:%d:0" % [_seed, k]
			var brng := RandomNumberGenerator.new()
			brng.seed = RngUtils.stable_hash(stream_key)
			var birthplace: Dictionary = _weighted_variant(
				brng,
				reg_settled.places if not reg_settled.is_empty() else settled_all,
				reg_settled.weights if not reg_settled.is_empty() else settled_all_w
			)
			var bp_id: String = str(birthplace.get("id", ""))
			var land: Dictionary = LinhCan.province_land(_gd, birthplace)
			var lc: LinhCan = LinhCan.roll(_gd, brng, land)
			if birth_spy.is_valid():
				birth_spy.call(
					{
						"event": "birth_rolled",
						"phase": "loose",
						"candidate_index": k,
						"try_index": 0,
						"sect_id": "",
						"sect_key": "",
						"birthplace_id": bp_id,
						"birthplace": birthplace,
						"land": land,
						"linh_can": lc,
						"stream_key": stream_key
					}
				)
			var opts := {
				"realm_index": r,
				"created_by": "worldgen",
				"linh_can": lc,
				"birthplace": bp_id,
				"take_linh_can": not birth_spy.is_valid()
			}
			if go_settled:
				opts["location_id"] = loc_id
			else:
				opts["archetype"] = "tan_tu" if rng.randf() < float(pc.loose_tan_tu_share) else ""
			var pid: String = _builds.create_person(rng, opts)
			created_pids.append(pid)
			var rec: Dictionary = _db.get_record("people", pid)
			rec["born_year"] = current_year - int(floor(float(rec.age)))
			if not go_settled:
				rec["location_id"] = _wild_home_in_region(rec, region_id, rng, wild_by_region.get(region_id, []), bp_id)

	var comp_report: Dictionary = _builds.spawn_procedural_companions(_seed, created_pids, true)
	var per_sect: Dictionary = {}
	var total_shortfall: int = 0
	for s in active_sects:
		var sid: String = str(s.id)
		var skey: String = str(s.get("key", sid))
		var target_s: int = int(target_by_sect[sid])
		var rand_n: int = int(random_by_sect[sid])
		var local_n: int = int(local_by_sect[sid])
		var shortfall_s: int = maxi(0, target_s - Array(s.get("members", [])).size())
		total_shortfall += shortfall_s
		per_sect[skey] = {
			"random": rand_n,
			"target": target_s,
			"shortfall": shortfall_s,
			"local_births": local_n,
			"own_ground_share": float(local_n) / float(rand_n) if rand_n > 0 else 0.0,
			"openings": int(initial_openings[sid])
		}
	fill_report = {
		"per_sect": per_sect,
		"empty_openings": empty_openings,
		"redraws": redraws,
		"loose_count": loose_count,
		"total_openings": total_openings,
		"total_shortfall": total_shortfall,
		"companions": comp_report
	}


func _join(rec: Dictionary, sect: Dictionary, realm: int, k: int, do_refresh_power: bool = true) -> void:
	var lo: int = mini(maxi(current_year - int(floor(float(rec.age))) + 16, int(sect.founded_year)), current_year)
	rec["joined_year"] = lo + RngUtils.stable_hash("%s:join:%d:%d" % [_seed, realm, k]) % (current_year - lo + 1)
	if float(RngUtils.stable_hash("%s:master:%s" % [_seed, rec.id]) % 10000) / 10000.0 >= float(_cfg.master_share):
		return
	var masters: Array = []
	for mid in sect.members:
		var m: Dictionary = _db.get_record("people", str(mid))
		if (
			not m.is_empty()
			and str(m.id) != str(rec.id)
			and int(m.realm_index) > realm
			and int(m.get("joined_year", m.get("born_year", 0))) <= int(rec.joined_year)
		):
			masters.append(m)
	if masters.is_empty():
		return
	var pick: Dictionary = masters[RngUtils.stable_hash("%s:master_pick:%s" % [_seed, rec.id]) % masters.size()]
	var spy: int = maxi(1, int(_gd.cultivation_rules().get("seasons_per_year", 4)))
	Ties.set_master(_gd, _db, str(rec.id), str(pick.id), current_year * spy)
	if rec.has("npc_traits") and not rec.has("cast_key") and _gd.registry.has_file(NpcTraits.FILE):
		var bp_id: String = str(rec.get("birthplace", ""))
		var bp_kind: String = str(_db.get_record("places", bp_id).get("kind", "")) if bp_id != "" else ""
		rec["npc_traits"] = NpcTraits.roll(
			_gd,
			_builds.trait_key(str(rec.id)),
			str(rec.get("archetype", "")),
			true,
			pick.get("npc_traits", {}).get("personality", []),
			rec.get("thien_phu", {}),
			{
				"realm_index": int(rec.get("realm_index", 0)),
				"linh_can": rec.get("linh_can", {}),
				"birthplace_kind": bp_kind,
				"parents": [],
				"now": current_year * spy
			}
		)
		var nb_cfg: Dictionary = _gd.world_gen().get("npc_builds", {})
		var call_sk: String = str(
			nb_cfg.get("calling_skills", BuildGenerator.default_calling_skills()).get(
				str(rec.npc_traits.get("calling", "")), ""
			)
		)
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
		_builds.ensure_npc_talisman_pouch(str(rec.id), _seed)
		if do_refresh_power:
			_builds.refresh_power(str(rec.id))


func _wild_home_in_region(
	rec: Dictionary, region: String, rng: RandomNumberGenerator, region_wild: Array = [], fallback_id: String = ""
) -> String:
	var here: Array = (
		region_wild.duplicate()
		if not region_wild.is_empty()
		else _db.find(
			"places",
			func(p):
				return (
					str(p.get("kind", "")) in _cfg.wild_kinds
					and not bool(p.get("hidden", false))
					and str(p.get("region_id", "")) == region
				))
	)
	if here.is_empty():
		return fallback_id if fallback_id != "" else str(RngUtils.pick(rng, _db.all("places")).id)
	var c := Character.new()
	c.id = str(rec.get("id", ""))
	var lc_v: Variant = rec.get("linh_can", null)
	if lc_v is Dictionary:
		var lc_d: Dictionary = lc_v as Dictionary
		var lc := LinhCan.new()
		if lc_d.get("elements") is Dictionary:
			lc.elements = lc_d["elements"]
		if lc_d.get("variants") is Dictionary:
			lc.variants = lc_d["variants"]
		if lc_d.get("road") is Dictionary:
			lc.road = lc_d["road"]
		c.linh_can = lc
	var scores := {}
	for p in here:
		var qi: Dictionary = p.get("qi", {})
		scores[str(p.id)] = (
			float(p.get("density", 1.0)) * (LandQi.land_match(c, _gd, qi).total if not qi.is_empty() else 1.0)
		)
	here.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			var sa: float = float(scores[str(a.id)])
			var sb: float = float(scores[str(b.id)])
			if not is_equal_approx(sa, sb):
				return sa > sb
			var ca: int = int(a.get("continent_id", 0))
			var cb: int = int(b.get("continent_id", 0))
			return ca < cb if ca != cb else str(a.id) < str(b.id)
	)
	var tops: Array = _cfg.npc_wild_pick_top
	var share: float = float(tops[clampi(int(rec.realm_index), 0, tops.size() - 1)])
	return str(here[rng.randi_range(0, maxi(1, int(ceil(share * float(here.size())))) - 1)].id)


## Resolves a named item template's optional authored `holder` cast key:
## returns `{status: "living", holder: Dictionary}` for a living non-beast person in `person_ids`,
## `{status: "historical", holder: {}}` for a deceased or beast cast key, or `{status: "none", holder: {}}`.
func _resolve_template_holder(t: Dictionary) -> Dictionary:
	var hkey_raw: Variant = t.get("holder", null)
	var hkey: String = str(hkey_raw).strip_edges() if hkey_raw != null else ""
	if hkey == "":
		return {"status": "none", "holder": {}}
	var hid: String = str(person_ids.get(hkey, ""))
	if hid == "":
		return {"status": "none", "holder": {}}
	var hrec: Dictionary = _db.get_record("people", hid)
	if hrec.is_empty():
		return {"status": "none", "holder": {}}
	if bool(hrec.get("alive", false)) and not bool(hrec.get("is_beast", false)):
		return {"status": "living", "holder": hrec}
	return {"status": "historical", "holder": {}}


## Spawns canonical living-cast-held legendary and named-holder items before `_step_random_fill` so their
## WorldDB item IDs and `RatingService.build_sig()` stay deterministic across `world_cultivators`
## settings (precomputed `cast_ratings.json` vs full 5,000-NPC worldgen).
func _step_cast_legendary_items() -> void:
	var leg_by_key := {}
	var leg_by_name := {}
	for raw_leg in _hist.get("legendary_items", []):
		if not (raw_leg is Dictionary):
			continue
		var leg_d: Dictionary = raw_leg as Dictionary
		var lk: String = str(leg_d.get("key", "")).strip_edges()
		if lk != "":
			leg_by_key[lk] = leg_d
		var lname: String = str(leg_d.get("name", "")).strip_edges().to_lower()
		if lname != "" and not leg_by_name.has(lname):
			leg_by_name[lname] = leg_d
	if not leg_by_key.is_empty() or not leg_by_name.is_empty():
		for t in _gd.named_items():
			if not _items.is_unique(str(t.id)):
				continue
			var leg: Dictionary = _match_legendary_item(t, leg_by_key, leg_by_name)
			if leg.is_empty():
				continue
			if str(leg.get("status", "lost")).strip_edges().to_lower() != "held":
				continue
			if not _items.named_available(_db, str(t.id), current_year):
				continue
			var hkey_raw: Variant = leg.get("holder", null)
			var hkey: String = str(hkey_raw).strip_edges() if hkey_raw != null else ""
			var hid: String = str(person_ids.get(hkey, "")) if hkey != "" else ""
			if hid == "":
				continue
			var hrec: Dictionary = _db.get_record("people", hid)
			if hrec.is_empty() or not bool(hrec.get("alive", false)) or bool(hrec.get("is_beast", false)):
				continue
			var ltier: int = int(hrec.get("realm_index", 0))
			var lart: Dictionary = _items.named_artifact(str(t.id), ltier, _db, current_year)
			if lart.is_empty():
				continue
			var laid: String = _db.add("items", lart)
			_db.set_owner(lart, str(hrec.id))
			if not BuildGenerator.is_record_npc_forbidden(_gd, t):
				_equip_held(hrec, laid)
	for t in _gd.named_items():
		if not _items.is_unique(str(t.id)):
			continue
		if not _match_legendary_item(t, leg_by_key, leg_by_name).is_empty():
			continue
		if not _items.named_available(_db, str(t.id), current_year):
			continue
		var th: Dictionary = _resolve_template_holder(t)
		if str(th.status) != "living":
			continue
		var hrec: Dictionary = th.holder
		var htier: int = int(hrec.get("realm_index", 0))
		var hart: Dictionary = _items.named_artifact(str(t.id), htier, _db, current_year)
		if hart.is_empty():
			continue
		var haid: String = _db.add("items", hart)
		_db.set_owner(hart, str(hrec.id))
		if not BuildGenerator.is_record_npc_forbidden(_gd, t):
			_equip_held(hrec, haid)


func _step_named_items(rng: RandomNumberGenerator) -> void:
	var cfg: Dictionary = _gd.artifacts_file().named
	var held_chance: float = float(_gd.world_gen().history.legend_held_chance)
	var candidates: Array = _db.find(
		"people",
		func(p):
			return (
				p.alive
				and not p.get("is_beast", false)
				and not p.has("cast_key")
				and int(p.realm_index) >= int(cfg.holder_realm_min)
			)
	)
	var wild: Array = _db.find("places", func(p): return str(p.kind) in _cfg.wild_kinds or str(p.kind) == "ruin")
	var leg_by_key := {}
	var leg_by_name := {}
	for raw_leg in _hist.get("legendary_items", []):
		if not (raw_leg is Dictionary):
			continue
		var leg_d: Dictionary = raw_leg as Dictionary
		var lk: String = str(leg_d.get("key", "")).strip_edges()
		if lk != "":
			leg_by_key[lk] = leg_d
		var lname: String = str(leg_d.get("name", "")).strip_edges().to_lower()
		if lname != "" and not leg_by_name.has(lname):
			leg_by_name[lname] = leg_d
	var slot_places := {}
	for sk in ledger:
		var entry: Variant = ledger[sk]
		if entry is Dictionary:
			var spid: String = str((entry as Dictionary).get("place_id", ""))
			if spid != "":
				slot_places[str(sk)] = spid
	var place_by_name := {}
	for pl in _db.all("places"):
		var pl_id: String = str(pl.get("id", ""))
		var pl_slot: String = str(pl.get("slot", "")).strip_edges()
		if pl_slot != "" and not slot_places.has(pl_slot):
			slot_places[pl_slot] = pl_id
		var pl_name: String = str(pl.get("name", "")).strip_edges().to_lower()
		if pl_name != "" and not place_by_name.has(pl_name):
			place_by_name[pl_name] = pl_id
	for t in _gd.named_items():
		if not _items.is_unique(str(t.id)):
			continue
		var leg: Dictionary = _match_legendary_item(t, leg_by_key, leg_by_name)
		if not leg.is_empty():
			if not _items.named_available(_db, str(t.id), current_year):
				continue
			var leg_status: String = str(leg.get("status", "lost")).strip_edges().to_lower()
			var canon_holder: Dictionary = {}
			if leg_status == "held":
				var hkey_raw: Variant = leg.get("holder", null)
				var hkey: String = str(hkey_raw).strip_edges() if hkey_raw != null else ""
				var hid: String = str(person_ids.get(hkey, "")) if hkey != "" else ""
				if hid != "":
					var hrec: Dictionary = _db.get_record("people", hid)
					if (
						not hrec.is_empty()
						and bool(hrec.get("alive", false))
						and not bool(hrec.get("is_beast", false))
					):
						canon_holder = hrec
			if not canon_holder.is_empty():
				var ltier: int = int(canon_holder.get("realm_index", 0))
				var lart: Dictionary = _items.named_artifact(str(t.id), ltier, _db, current_year)
				if lart.is_empty():
					continue
				var laid: String = _db.add("items", lart)
				_db.set_owner(lart, str(canon_holder.id))
				if not BuildGenerator.is_record_npc_forbidden(_gd, t):
					_equip_held(canon_holder, laid)
			else:
				var ltier: int = rng.randi_range(int(cfg.holder_realm_min), _gd.realms().size() - 1)
				var lart: Dictionary = _items.named_artifact(str(t.id), ltier, _db, current_year)
				if lart.is_empty():
					continue
				_db.add("items", lart)
				var dest_place: String = _resolve_legendary_place(leg, slot_places, place_by_name, wild)
				if dest_place == "":
					var pool: Array = wild if not wild.is_empty() else _db.all("places")
					if not pool.is_empty():
						dest_place = str(RngUtils.pick(rng, pool).id)
				if dest_place != "":
					_db.set_owner(lart, dest_place)
				_db.mark_lost(lart, true)
			continue
		if not _items.named_available(_db, str(t.id), current_year):
			continue
		var tpl_holder: Dictionary = _resolve_template_holder(t)
		var tpl_status: String = str(tpl_holder.status)
		if tpl_status == "living":
			var hrec: Dictionary = tpl_holder.holder
			var htier: int = int(hrec.get("realm_index", 0))
			var hart: Dictionary = _items.named_artifact(str(t.id), htier, _db, current_year)
			if hart.is_empty():
				continue
			var haid: String = _db.add("items", hart)
			_db.set_owner(hart, str(hrec.id))
			if not BuildGenerator.is_record_npc_forbidden(_gd, t):
				_equip_held(hrec, haid)
			continue
		if tpl_status == "historical":
			var hist_tier: int = rng.randi_range(int(cfg.holder_realm_min), _gd.realms().size() - 1)
			var hist_art: Dictionary = _items.named_artifact(str(t.id), hist_tier, _db, current_year)
			if hist_art.is_empty():
				continue
			_db.add("items", hist_art)
			var hist_pool: Array = wild if not wild.is_empty() else _db.all("places")
			if not hist_pool.is_empty():
				_db.set_owner(hist_art, str(RngUtils.pick(rng, hist_pool).id))
			_db.mark_lost(hist_art, true)
			continue
		var holder: Dictionary = {}
		if (
			not BuildGenerator.is_record_npc_forbidden(_gd, t)
			and not candidates.is_empty()
			and rng.randf() < held_chance
		):
			holder = RngUtils.pick(rng, candidates)
			candidates.erase(holder)
		var tier: int = (
			int(holder.realm_index)
			if not holder.is_empty()
			else rng.randi_range(int(cfg.holder_realm_min), _gd.realms().size() - 1)
		)
		var art: Dictionary = _items.named_artifact(str(t.id), tier, _db, current_year)
		if art.is_empty():
			continue
		var aid: String = _db.add("items", art)
		if not holder.is_empty():
			_db.set_owner(art, holder.id)
			_equip_held(holder, aid)
		else:
			var fallback_pool: Array = wild if not wild.is_empty() else _db.all("places")
			if not fallback_pool.is_empty():
				_db.set_owner(art, str(RngUtils.pick(rng, fallback_pool).id))
			_db.mark_lost(art, true)


static func _apply_social_fields(rec: Dictionary, p: Dictionary) -> void:
	var vab_raw: Variant = p.get("visual_age_band", null)
	var vab: String = str(vab_raw).strip_edges().to_lower() if vab_raw != null else ""
	if p.get("aged_old", false) is bool and bool(p.get("aged_old", false)):
		rec["aged_old"] = true
	if vab == "elderly":
		rec["aged_old"] = true
	elif bool(rec.get("aged_old", false)):
		vab = "elderly"
	rec["visual_age_band"] = vab
	var ms_raw: Variant = p.get("marital_status", null)
	rec["marital_status"] = str(ms_raw).strip_edges().to_lower() if ms_raw != null else ""
	var ro_raw: Variant = p.get("romance_open", null)
	rec["romance_open"] = bool(ro_raw) if ro_raw != null else false
	var ls_raw: Variant = p.get("late_spouse", null)
	if ls_raw == null:
		rec["late_spouse"] = ""
	elif ls_raw is Dictionary or ls_raw is Array:
		rec["late_spouse"] = ls_raw.duplicate(true)
	else:
		rec["late_spouse"] = str(ls_raw).strip_edges()
	var ldl_raw: Variant = p.get("late_dao_lu", null)
	rec["late_dao_lu"] = str(ldl_raw).strip_edges() if ldl_raw != null else ""
	var cid_raw: Variant = p.get("clan_id", null)
	var cid_s: String = str(cid_raw).strip_edges().to_lower() if cid_raw != null else ""
	if cid_s != "":
		rec["clan_id"] = cid_s


func _resolve_place_ref(ref: Variant, place_by_name: Dictionary = {}) -> String:
	if ref == null:
		return ""
	if ref is int or ref is float:
		return str(place_ids.get(int(ref), ""))
	var s: String = str(ref).strip_edges()
	if s == "":
		return ""
	if s.is_valid_int():
		return str(place_ids.get(int(s), ""))
	if _db != null and _db.has_record("places", s):
		return s
	if ledger.has(s) and ledger[s] is Dictionary:
		var spid: String = str((ledger[s] as Dictionary).get("place_id", ""))
		if spid != "":
			return spid
	var sl: String = s.to_lower()
	if place_by_name.has(sl):
		return str(place_by_name[sl])
	if _db != null:
		for pl in _db.all("places"):
			if str(pl.get("name", "")).strip_edges().to_lower() == sl:
				return str(pl.get("id", ""))
	return ""


static func _match_legendary_item(t: Dictionary, leg_by_key: Dictionary, leg_by_name: Dictionary) -> Dictionary:
	if leg_by_key.is_empty() and leg_by_name.is_empty():
		return {}
	var lk_raw: Variant = t.get("legendary_key", null)
	var lk: String = str(lk_raw).strip_edges() if lk_raw != null else ""
	if lk != "" and leg_by_key.has(lk):
		return leg_by_key[lk]
	var tid: String = str(t.get("id", "")).strip_edges()
	if tid != "" and leg_by_key.has(tid):
		return leg_by_key[tid]
	var raw_name: String = str(t.get("name", "")).strip_edges()
	if raw_name == "":
		return {}
	var cands: Array = [raw_name.to_lower()]
	var lp: int = raw_name.rfind("(")
	var rp: int = raw_name.rfind(")")
	if lp >= 0 and rp > lp:
		cands.append(raw_name.substr(lp + 1, rp - lp - 1).strip_edges().to_lower())
	var cm: int = raw_name.find(",")
	if cm > 0:
		cands.append(raw_name.substr(0, cm).strip_edges().to_lower())
	for c in cands:
		if leg_by_name.has(c):
			return leg_by_name[c]
	return {}


func _resolve_legendary_place(
	leg: Dictionary, slot_places: Dictionary, place_by_name: Dictionary, wild: Array
) -> String:
	var slot_raw: Variant = leg.get("slot", null)
	var slot_key: String = str(slot_raw).strip_edges() if slot_raw != null else ""
	if slot_key != "":
		var spid: String = str(slot_places.get(slot_key, ""))
		if spid != "" and _db.has_record("places", spid):
			return spid
	var pid: String = _resolve_place_ref(leg.get("place", null), place_by_name)
	if pid != "":
		return pid
	var fsid: String = _resolve_place_ref(leg.get("famous_site", null), place_by_name)
	if fsid != "":
		return fsid
	var tile_v: Variant = leg.get("tile", null)
	if tile_v is Array and (tile_v as Array).size() >= 2:
		var target_tile := Vector2i(int((tile_v as Array)[0]), int((tile_v as Array)[1]))
		var pool: Array = wild if not wild.is_empty() else _db.all("places")
		var best_id: String = ""
		var best_d2: int = 2147483647
		var best_cid: int = 2147483647
		for pl in pool:
			if not pl.has("tile"):
				continue
			var d2: int = _sq_dist(_tile_vec(pl), target_tile)
			var cid: int = int(pl.get("continent_id", 2147483647))
			var pl_id: String = str(pl.get("id", ""))
			if (
				d2 < best_d2
				or (d2 == best_d2 and (cid < best_cid or (cid == best_cid and (best_id == "" or pl_id < best_id))))
			):
				best_d2 = d2
				best_cid = cid
				best_id = pl_id
		if best_id != "":
			return best_id
	return ""


func _equip_held(holder: Dictionary, item_id: String) -> void:
	_builds.try_equip_acquired(
		str(holder.id), item_id, {"source": "named_items", "reselect_natal": true, "now_season": Ties.now(_db)}
	)


func _realm_index(id: String) -> int:
	return maxi(_gd.realm_index(id), 0)


static func _sorted_keys(d: Dictionary) -> Array:
	var k: Array = d.keys()
	k.sort()
	return k


static func _weighted_variant(rng: Variant, items: Array, weights: Array, pre_total: float = -1.0) -> Dictionary:
	if items.is_empty():
		return {}
	var total: float = pre_total
	if total < 0.0:
		total = 0.0
		for w in weights:
			total += maxf(float(w), 0.0)
	if total <= 0.0:
		return items[clampi(int(floorf(rng.randf() * float(items.size()))), 0, items.size() - 1)]
	var x: float = rng.randf() * total
	for i in items.size():
		x -= maxf(float(weights[i]), 0.0)
		if x < 0.0:
			return items[i]
	return items[-1]


static func _tile_vec(place: Dictionary) -> Vector2i:
	var t: Variant = place.get("tile", [0, 0])
	if t is Vector2i:
		return t as Vector2i
	return Vector2i(int(t[0]), int(t[1])) if (t is Array and t.size() >= 2) else Vector2i.ZERO


static func _sq_dist(a: Vector2i, b: Vector2i) -> int:
	var dx: int = a.x - b.x
	var dy: int = a.y - b.y
	return dx * dx + dy * dy
