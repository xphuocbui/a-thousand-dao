class_name MapChange
extends RefCounted

## How the map changes (design/gdd/travel-map.md rule 26), worked out once a season or when an event calls it:
## - secret realms on cycles: a realm with a cycle {every_seasons, open_seasons, rumour_lead} opens for open_seasons
##   every every_seasons, its phase offset rolled per game (keyed on the seed and the realm's name, so the entrance
##   never moves but its timing is not guessable); a rumour runs rumour_lead seasons ahead of each opening;
## - territory changes hands: [method transfer] moves a place or a region to a sect and records it;
## - great battles scar the land: [method scar] changes a place's density and shares for good and records it.
## Sites thinning and recovering is MapProduction's (rules 21-22). The authored terrain never changes otherwise.
##
## Usage:
## [codeblock]
## var news: Array = MapChange.season(db, year, season, seed)
## MapChange.transfer(db, region_id, sect_id, year, season, "the War of the Frost Coast")
## [/codeblock]

## Canonical cause code for territory conquest transfers (replaces hardcoded display text).
const CAUSE_CONQUEST := "conquest"
## Legacy Vietnamese cause string retained strictly for saved-data compatibility.
const LEGACY_CAUSE_CONQUEST := "chiến thắng"
## Canonical cause code for divine sect-shatter territory transfers (P1-11 / R-12).
const CAUSE_GOD_SHATTER := "god_shatter"

static var _cycle_db_id: int = 0
static var _cycle_n_places: int = -1
static var _cycle_seed: String = ""
static var _cycle_rows: Array = []
static var _evictor_registered: bool = false


## Returns true when [param cause] denotes a conquest transfer (canonical code or legacy save string).
static func is_conquest_cause(cause: String) -> bool:
	return cause == CAUSE_CONQUEST or cause == LEGACY_CAUSE_CONQUEST


## The season count since year 0 (reads `seasons_per_year` when [param gd] is supplied, else 4).
static func abs_season(year: int, season: int, gd: GameData = null) -> int:
	var spy: int = (
		maxi(1, int(gd.cultivation_rules().get("seasons_per_year", 4)))
		if (gd != null and gd.registry != null and gd.registry.has_file("cultivation_realms"))
		else 4
	)
	return year * spy + season


## Whether a place with a cycle is open at [param t] (an absolute season), and the seasons until its next opening.
static func realm_state(place: Dictionary, t: int, game_seed: String) -> Dictionary:
	var cy: Dictionary = place.get("cycle", {})
	if cy.is_empty():
		return {"cycled": false, "open": true, "next_open_in": 0}
	var every: int = maxi(1, int(cy.get("every_seasons", 120)))
	var phase: int = posmod(t + RngUtils.keyed_index("%s:cycle:%s" % [game_seed, str(place.name)], every), every)
	var open_n: int = int(cy.get("open_seasons", 4))
	return {
		"cycled": true,
		"open": phase < open_n,
		"next_open_in": 0 if phase < open_n else every - phase,
		"closes_in": open_n - phase if phase < open_n else 0
	}


static func _ensure_evictor_registered() -> void:
	if not _evictor_registered:
		_evictor_registered = true
		WorldDB.register_cache_evictor(&"MapChange", Callable(MapChange, "evict_db_cache"))


## Evicts cached secret-realm cycle rows for [param db_id].
static func evict_db_cache(db_id: int) -> void:
	if db_id != 0 and _cycle_db_id == db_id:
		_cycle_db_id = 0
		_cycle_n_places = -1
		_cycle_seed = ""
		_cycle_rows = []


## One season of change: secret realms open, close and are rumoured. Returns the news lines.
static func season(db: WorldDB, year: int, season_i: int, game_seed: String) -> Array:
	var news: Array = []
	var t: int = abs_season(year, season_i)
	var db_id: int = db.get_instance_id()
	var n_places: int = db.count("places")
	if (
		_cycle_db_id != db_id
		or _cycle_n_places != n_places
		or _cycle_seed != game_seed
		or not is_instance_id_valid(_cycle_db_id)
		or not is_same(instance_from_id(_cycle_db_id), db)
	):
		var rows: Array = []
		for p in db.all("places"):
			var cy_v: Variant = p.get("cycle", null)
			if not (cy_v is Dictionary):
				continue
			var cy: Dictionary = cy_v as Dictionary
			var empty: bool = cy.is_empty()
			var every: int = 1 if empty else maxi(1, int(cy.get("every_seasons", 120)))
			var offset: int = 0 if empty else RngUtils.keyed_index("%s:cycle:%s" % [game_seed, str(p.name)], every)
			rows.append(
				[p, empty, every, offset, 1 if empty else int(cy.get("open_seasons", 4)), int(cy.get("rumour_lead", 4))]
			)
		_ensure_evictor_registered()
		_cycle_rows = rows
		_cycle_db_id = db_id
		_cycle_n_places = n_places
		_cycle_seed = game_seed
	for row in _cycle_rows:
		var p: Dictionary = row[0]
		var is_open: bool = true
		var next_open_in: int = 0
		var closes_in: int = 0
		if not bool(row[1]):
			var every: int = int(row[2])
			var phase: int = posmod(t + int(row[3]), every)
			var open_n: int = int(row[4])
			is_open = phase < open_n
			next_open_in = 0 if is_open else every - phase
			closes_in = open_n - phase if is_open else 0
		var was: bool = bool(p.get("open", false))
		if was != is_open or not p.has("open"):
			p["open"] = is_open
		var lead: int = int(row[5])
		if not is_open and next_open_in == lead:
			news.append("  [tin đồn] Người ta đồn rằng cổng %s sẽ mở sau %d mùa." % [p.name, lead])
		elif is_open and not was:
			var pname_open: String = str(p.name)
			db.log_event(
				year,
				season_i,
				"realm_opened",
				"Cổng %s mở." % pname_open,
				[],
				[str(p.id)],
				[],
				{
					"cycle": true,
					"newsworthy": true,
					"text_key": "history.realm_opened",
					"text_params": {"place": pname_open, "place_id": str(p.id), "seasons": closes_in},
				}
			)
			news.append("  [tin tức] Cổng %s đã mở (%d mùa)." % [pname_open, closes_in])
		elif was and not is_open:
			var pname_close: String = str(p.name)
			db.log_event(
				year,
				season_i,
				"realm_closed",
				"Cổng %s đã đóng." % pname_close,
				[],
				[str(p.id)],
				[],
				{
					"cycle": true,
					"newsworthy": true,
					"text_key": "history.realm_closed",
					"text_params": {"place": pname_close, "place_id": str(p.id)},
				}
			)
			news.append("  [tin tức] Cổng %s đã đóng." % pname_close)
	return news


## Moves a place or a region (by World DB id) to the sect [param sect_id] and records it (rule 26). A region moves
## its places with it. Returns false for an unknown id.
static func transfer(
	db: WorldDB, target_id: String, sect_id: String, year: int, season_i: int, cause: String, gd: GameData = null
) -> bool:
	ProvinceBuildings.invalidate_bills(db)
	var table: String = db.table_of(target_id)
	if table != "places" and table != "regions":
		if db.has_record("regions", target_id):
			table = "regions"
		elif db.has_record("places", target_id):
			table = "places"
		else:
			return false
	var rec: Dictionary = db.get_record(table, target_id)
	if rec.is_empty():
		return false
	var before: String = str(rec.get("holder", ""))
	rec["holder"] = sect_id
	var places: Array = [target_id] if table == "places" else Array(rec.get("places", []))
	for pid in places:
		var p: Dictionary = db.get_record("places", str(pid))
		p["holder"] = sect_id
		p["territory"] = sect_id
	WorldSimBackend.invalidate_geo_cache(db)
	GreatProjects.on_holder_changed(gd, db, target_id, before, sect_id, is_conquest_cause(cause), year, season_i)
	var rec_name: String = str(rec.get("name", target_id))
	var sect_name: String = str(db.get_record("sects", sect_id).get("name", sect_id))
	var clean_cause: String = cause.strip_edges()
	var is_god_shatter: bool = clean_cause == CAUSE_GOD_SHATTER
	var tc_key: String = (
		"history.territory_change_conquest"
		if is_conquest_cause(clean_cause)
		else (
			"history.territory_change_god_shatter"
			if is_god_shatter
			else ("history.territory_change_simple" if clean_cause == "" else "history.territory_change")
		)
	)
	var tc_params: Dictionary = {"place": rec_name, "sect": sect_name}
	if tc_key == "history.territory_change":
		tc_params["cause"] = clean_cause
	var fallback_vi: String = (
		"%s về tay %s sau khi tông môn bị phá diệt." % [rec_name, sect_name]
		if is_god_shatter
		else (
			"%s về tay %s." % [rec_name, sect_name]
			if clean_cause == ""
			else "%s về tay %s (%s)." % [rec_name, sect_name, clean_cause]
		)
	)
	db.log_event(
		year,
		season_i,
		"territory_change",
		fallback_vi,
		[sect_id] + ([before] if before != "" else []),
		places.map(func(x): return str(x)),
		[],
		{
			"from": before,
			"to": sect_id,
			"cause": clean_cause,
			"newsworthy": true,
			"text_key": tc_key,
			"text_params": tc_params,
		}
	)
	return true


## A battle scar (rule 26): changes place [param place_id]'s land density by [param d_density] and adds [param push]
## points to its shares (renormalised to 100), for good; the change is stored on the place and recorded.
## Pass [param gd] (or default null) to apply `tinh_that` battle-scar density loss reduction `H_red(E, scar_c)`
## and read scar clamps from `world_generation.json:scar`.
static func scar(
	db: WorldDB,
	place_id: String,
	d_density: float,
	push: Dictionary,
	year: int,
	season_i: int,
	cause: String,
	gd: GameData = null
) -> bool:
	var p: Dictionary = db.get_record("places", place_id)
	if p.is_empty() or not p.has("qi"):
		return false
	var scar_cfg: Dictionary = (
		gd.world_gen().get("scar", {})
		if (gd != null and gd.registry != null and gd.registry.has_file("world_generation"))
		else {}
	)
	var eff_d: float = d_density
	if eff_d < 0.0 and db.count(GreatProjects.TABLE) > 0:
		eff_d *= (
			GreatProjects.scar_mult(gd, db, place_id)
			if gd != null
			else _scar_mult_default(db, place_id, float(scar_cfg.get("default_scar_c", 0.40)))
		)
	p["density"] = clampf(
		float(p.density) + eff_d, float(scar_cfg.get("density_min", 0.3)), float(scar_cfg.get("density_max", 2.4))
	)
	var sh: Dictionary = p.qi.get("shares", {})
	for e in push:
		sh[e] = maxf(0.0, float(sh.get(e, 0.0)) + float(push[e]))
	var tot: float = 0.0
	for e in sh:
		tot += float(sh[e])
	if tot > 0.0:
		for e in sh:
			sh[e] = float(sh[e]) * 100.0 / tot
	p["scars"] = Array(p.get("scars", [])) + [{"year": year, "density": eff_d, "push": push, "cause": cause}]
	if p.has("site"):
		p.site["scar"] = clampf(
			float(p.site.get("scar", 1.0)) * (1.0 + eff_d), 0.0, float(scar_cfg.get("site_scar_max", 1.5))
		)
	db.bump_places_version()
	TalentPlace.invalidate_place_q(db, place_id)
	var scar_cause: String = cause.strip_edges()
	var scar_key: String = "history.land_scar_simple" if scar_cause == "" else "history.land_scar"
	var scar_params: Dictionary = {"place": str(p.name)}
	if scar_cause != "":
		scar_params["cause"] = scar_cause
	db.log_event(
		year,
		season_i,
		"scar",
		"Đất ở %s đổi khác sau %s." % [p.name, cause],
		[],
		[place_id],
		[],
		{
			"density": eff_d,
			"push": push,
			"newsworthy": true,
			"text_key": scar_key,
			"text_params": scar_params,
		}
	)
	return true


static func _scar_mult_default(db: WorldDB, place_id: String, scar_c: float = 0.40) -> float:
	var rec: Dictionary = GreatProjects.place_record(db, place_id)
	if rec.is_empty() or str(rec.get("kind", "")) != "tinh_that":
		return 1.0
	var s_eff: int = GreatProjects.effective_stage(rec)
	if s_eff <= 0:
		return 1.0
	var r_eff: int = (
		maxi(0, int(rec.get("refinement", 0)))
		if (str(rec.get("standing_state", "")) == GreatProjects.STANDING_INTACT and s_eff >= 2)
		else 0
	)
	return GreatProjects.h_red(float(s_eff) + log(1.0 + float(r_eff)), scar_c)
