class_name Discovery
extends RefCounted

## Hidden places, clues, searching and tile secrets (design/gdd/travel-map.md rules 15-17 and 28-30, Formula F).
## The truth (which tile each hidden slot and tile secret rolled) lives in the world's ledger (WorldBuilder, World
## Generation Core Rule 10) and is never shown; the player learns it only through [MapKnowledge].
##
## - A rumour names the region a hidden place lies in (or, for a false one, a region where it does not), heard while
##   exploring a settlement (travel_rules.json search.rumour_chance).
## - Searching a season in a clue's region finds the place with Formula F's chance
##   P = 1 - exp(-q * (v_wild_eff / c_area) * (2r + 1) * p_detect / A), p_detect = DS / (DS + H); a false clue gives 0.
## - Arriving on (or passing over) a hidden place's or secret's tile is one roll of p_detect (x fly_detect_mult when
##   flying over); an exact map makes arrival a sure find.
## - A found blessed land's layer 3 becomes active for everyone there; a found secret is the finder's alone.
##
## Usage:
## [codeblock]
## var line: String = Discovery.rumour(gd, db, knowledge, rng, region_id, year)
## var res: Dictionary = Discovery.search(gd, db, knowledge, rng, player, ds, region_id, year, season)
## [/codeblock]

const RULES_FILE := "travel_rules"


static func _cfg(gd: GameData) -> Dictionary:
	return gd.file(RULES_FILE).get("search", {})


## Returns the world discovery ledger dictionary stored on `w_meta`.
static func ledger(db: WorldDB) -> Dictionary:
	return db.get_record("world", "w_meta").get("ledger", {})


static func _slot_region(db: WorldDB, _slot: String, roll: Dictionary) -> String:
	if roll.has("place_id"):
		return str(db.get_record("places", str(roll.place_id)).get("region_id", ""))
	var cid: int = int(roll.get("region", 0))
	for r in db.all("regions"):
		if int(r.get("continent_id", -1)) == cid:
			return str(r.id)
	return ""


## Maybe hears a rumour in [param region_id] (rule 16): about an unfound hidden place, true with
## 1 - rumour_false_share, else false (naming this region for a place that lies elsewhere). Returns a line or "".
static func rumour(gd: GameData, db: WorldDB, k: MapKnowledge, rng: RandomNumberGenerator, region_id: String) -> String:
	var cfg: Dictionary = _cfg(gd)
	if rng.randf() >= float(cfg.get("rumour_chance", 0.25)):
		return ""
	var led: Dictionary = ledger(db)
	var here: Array = []
	var elsewhere: Array = []
	for slot in led:
		var roll: Dictionary = led[slot]
		if str(roll.get("family", "")) != "slot" or k.found.has(str(slot)):
			continue
		if k.clues.any(func(c): return str(c.slot) == str(slot) and str(c.region) == region_id):
			continue
		(here if _slot_region(db, str(slot), roll) == region_id else elsewhere).append(str(slot))
	var false_one: bool = rng.randf() < float(cfg.get("rumour_false_share", 0.2))
	var pool: Array = elsewhere if (false_one or here.is_empty()) else here
	if pool.is_empty():
		return ""
	var slot: String = str(pool[rng.randi_range(0, pool.size() - 1)])
	var qr: Array = cfg.get("rumour_quality", [0.5, 1.0])
	k.clues.append(
		{
			"slot": slot,
			"kind": "rumour",
			"region": region_id,
			"quality": snappedf(rng.randf_range(float(qr[0]), float(qr[1])), 0.01),
			"false": not here.has(slot)
		}
	)
	return (
		"  A rumour: somewhere in %s lies %s. ('clues', then 'search' in that region)"
		% [str(db.get_record("regions", region_id).get("name", "")), _kind_words(str(led[slot].get("kind", "")))]
	)


static func _kind_words(kind: String) -> String:
	match kind:
		"secret_realm":
			return "the gate of a secret realm"
		"ruin":
			return "the ruins of a vanished sect"
		"abode":
			return "a dead cultivator's cave abode"
		"blessed_small", "blessed_large":
			return "a blessed land"
	return "something hidden"


## Monotonic Q1 Channel 3 detection probability with [param co_duyen_pct] (progression-edges.md Formula F4, AC-PE-16):
## [code]m_disc = clamp(1.0 + k_disc * max(0.0, co_duyen_pct) / 100.0, 1.0, m_disc_max)[/code],
## [code]p_detect_eff = p_detect if m_disc <= 1.0 else min(max(p_detect, cap), p_detect * m_disc)[/code].
static func effective_detect(gd: GameData, ds: float, h: float, co_duyen_pct: float = 0.0) -> float:
	var p_detect: float = MapKnowledge.detect(ds, h)
	if p_detect <= 0.0:
		return 0.0
	var cd_cfg: Dictionary = Dictionary(gd.file("character_edges").get("co_duyen", {})) if gd != null else {}
	var m_disc: float = clampf(
		1.0 + float(cd_cfg.get("discovery_scale", 0.5)) * maxf(0.0, co_duyen_pct) / 100.0,
		1.0,
		float(cd_cfg.get("discovery_mult_max", 2.0))
	)
	if m_disc <= 1.0:
		return p_detect
	return minf(maxf(p_detect, float(cd_cfg.get("detect_chance_cap", 0.99))), p_detect * m_disc)


## Formula F's search chance for a season with [param clue], divine sense [param ds], speed factor [param f],
## region wilderness tiles [param region_tiles], mean tile cost [param c_area], and optional [param co_duyen_pct].
static func search_chance(
	gd: GameData,
	clue: Dictionary,
	ds: float,
	h: float,
	f: float,
	region_tiles: int,
	c_area: float,
	co_duyen_pct: float = 0.0
) -> float:
	if bool(clue.get("false", false)):
		return 0.0
	var cfg: Dictionary = _cfg(gd)
	var area: float
	match str(clue.kind):
		"jade_slip":
			area = float(cfg.get("jade_slip_area", 400))
		"map":
			return 1.0
		_:
			area = maxf(1.0, float(region_tiles) * float(cfg.get("rumour_area_share", 0.2)))
	var v: float = float(gd.file(RULES_FILE).speed.wilderness) * f
	return (
		1.0
		- exp(
			(
				-float(clue.get("quality", 1.0))
				* (v / maxf(c_area, 0.1))
				* float(2 * MapKnowledge.sight_radius(gd, ds) + 1)
				* effective_detect(gd, ds, h, co_duyen_pct)
				/ area
			)
		)
	)


## A season of searching in [param region_id] with every clue held for it. Returns {lines, found: [slot]}.
static func search(
	gd: GameData,
	db: WorldDB,
	k: MapKnowledge,
	rng: RandomNumberGenerator,
	c: Character,
	ds: float,
	f: float,
	region_id: String,
	year: int,
	season: int,
	co_duyen_pct: float = 0.0
) -> Dictionary:
	var led: Dictionary = ledger(db)
	var lines: Array = []
	var found: Array = []
	var clues: Array = k.clues.filter(func(x): return str(x.region) == region_id and not k.found.has(str(x.slot)))
	var region: Dictionary = db.get_record("regions", region_id)
	if clues.is_empty():
		return {
			"lines":
			[
				(
					"You hold no clue for %s; you search the wilds and find nothing you were looking for."
					% region.get("name", "")
				)
			],
			"found": []
		}
	var stats: Dictionary = TravelGrid.of(gd).region_stats(int(region.get("continent_id", 0)))
	for clue in clues:
		var roll: Dictionary = led.get(str(clue.slot), {})
		var h: float = float(db.get_record("places", str(roll.get("place_id", ""))).get("hidden_h", 1000.0))
		var p: float = search_chance(gd, clue, ds, h, f, int(stats.tiles), float(stats.mean_cost), co_duyen_pct)
		var shown: float = search_chance(
			gd, clue.merged({"false": false}, true), ds, h, f, int(stats.tiles), float(stats.mean_cost), co_duyen_pct
		)
		if RngUtils.chance(rng, p):
			lines.append_array(discover(gd, db, k, c, str(clue.slot), year, season, "search"))
			found.append(str(clue.slot))
		else:
			lines.append(
				(
					"  You search for %s in %s, without luck (%.1f%% a season)."
					% [_kind_words(str(roll.get("kind", ""))), region.get("name", ""), shown * 100.0]
				)
			)
	return {"lines": lines, "found": found}


## Rolls p_detect for every hidden place and tile secret whose tile is on [param tiles] (rule 30; flying over a tile
## counts at fly_detect_mult). Returns the lines of what was found.
static func check_path(
	gd: GameData,
	db: WorldDB,
	k: MapKnowledge,
	rng: RandomNumberGenerator,
	c: Character,
	ds: float,
	tiles: Array,
	flying: bool,
	year: int,
	season: int,
	co_duyen_pct: float = 0.0
) -> Array:
	var cfg: Dictionary = _cfg(gd)
	var on := {}
	for t in tiles:
		on[Vector2i(t) if t is Vector2i else Vector2i(int(t[0]), int(t[1]))] = true
	var lines: Array = []
	var led: Dictionary = ledger(db)
	for slot in led:
		if k.found.has(str(slot)):
			continue
		var roll: Dictionary = led[slot]
		if not roll.has("tile") or not on.has(Vector2i(int(roll.tile[0]), int(roll.tile[1]))):
			continue
		var sure: bool = k.clues.any(
			func(x): return str(x.slot) == str(slot) and str(x.kind) == "map" and not bool(x.get("false", false))
		)
		var h: float = float(
			db.get_record("places", str(roll.get("place_id", ""))).get(
				"hidden_h", float(cfg.get("secret_hidden", {}).get(str(roll.get("kind", "")), 300.0))
			)
		)
		var p: float = (
			effective_detect(gd, ds, h, co_duyen_pct) * (float(cfg.get("fly_detect_mult", 0.5)) if flying else 1.0)
		)
		if sure or RngUtils.chance(rng, p):
			lines.append_array(discover(gd, db, k, c, str(slot), year, season, "map" if sure else "passing"))
	return lines


static func _active_l10n_provider(loc: Object = null) -> Object:
	if loc != null and loc.has_method(&"resolve_optional_data"):
		return loc
	if not Engine.has_meta(&"_game_query_l10n_provider"):
		return null
	var ref_v: Variant = Engine.get_meta(&"_game_query_l10n_provider", null)
	if ref_v is WeakRef:
		var inst: Variant = (ref_v as WeakRef).get_ref()
		if inst != null and inst is Object and (inst as Object).has_method(&"resolve_optional_data"):
			return inst as Object
	return null


static func _find_legacy_tile_secret(wh: Dictionary, slot: String) -> Dictionary:
	var raw_leg: Variant = wh.get("legacy_tile_secrets", null)
	if raw_leg is Array:
		for raw_r in raw_leg as Array:
			if raw_r is Dictionary and str((raw_r as Dictionary).get("slot", "")) == slot:
				return raw_r as Dictionary
	elif raw_leg is Dictionary:
		var leg_d: Dictionary = raw_leg as Dictionary
		if leg_d.has(slot) and leg_d[slot] is Dictionary:
			return leg_d[slot] as Dictionary
	return {}


## Resolves authored metadata (`name`, `name_han`, `lore`, `kind`, `family`) for hidden slot or
## tile secret [param slot] from `l10n/{en,vi}/world_history.json` (`hidden_slot.<slot>` /
## `tile_secret.<slot>`), falling back to base `world_history.json` (`hidden_slots`, `tile_secrets`,
## `legacy_tile_secrets`) and [param roll].
static func secret_info(gd: GameData, slot: String, roll: Dictionary = {}, loc: Object = null) -> Dictionary:
	var base: Dictionary = {}
	var family: String = str(roll.get("family", ""))
	if gd != null and gd.registry != null and gd.registry.has_file("world_history"):
		var wh: Dictionary = gd.file("world_history")
		for raw_s in Array(wh.get("hidden_slots", [])):
			if raw_s is Dictionary and str((raw_s as Dictionary).get("slot", "")) == slot:
				base = raw_s as Dictionary
				family = "slot"
				break
		if base.is_empty():
			for raw_ts in Array(wh.get("tile_secrets", [])):
				if raw_ts is Dictionary and str((raw_ts as Dictionary).get("slot", "")) == slot:
					base = raw_ts as Dictionary
					family = "tile_secret"
					break
		if base.is_empty():
			base = _find_legacy_tile_secret(wh, slot)
			if not base.is_empty():
				family = "tile_secret"
	if family == "":
		family = "slot" if roll.has("place_id") else "tile_secret"
	var rec_prefix: String = "hidden_slot." if family == "slot" else "tile_secret."
	var rec_key: String = rec_prefix + slot if slot != "" else ""
	var provider: Object = _active_l10n_provider(loc)
	var nm: String = ""
	var lore: String = ""
	if provider != null and rec_key != "":
		nm = str(provider.call(&"resolve_optional_data", "world_history", rec_key, "name")).strip_edges()
		lore = str(provider.call(&"resolve_optional_data", "world_history", rec_key, "lore")).strip_edges()
	if nm == "":
		nm = str(base.get("name", roll.get("name", ""))).strip_edges()
	if lore == "":
		lore = str(base.get("lore", roll.get("lore", ""))).strip_edges()
	return {
		"slot": slot,
		"family": family,
		"kind": str(base.get("kind", roll.get("kind", ""))).strip_edges(),
		"name": nm,
		"name_han": str(base.get("name_han", roll.get("name_han", ""))).strip_edges(),
		"lore": lore,
	}


## Records a find (rule 17, 30): the slot joins the finder's knowledge, a hidden place joins their map and the World
## Database's log, a found blessed land's layer 3 turns on for everyone there, and a secret pays what it holds.
static func discover(
	gd: GameData, db: WorldDB, k: MapKnowledge, c: Character, slot: String, year: int, season: int, how: String
) -> Array:
	var roll: Dictionary = ledger(db).get(slot, {})
	var info: Dictionary = secret_info(gd, slot, roll)
	var sec_name: String = str(info.get("name", "")).strip_edges()
	var sec_lore: String = str(info.get("lore", "")).strip_edges()
	var found_rec: Dictionary = {"year": year, "how": how, "slot": slot, "family": str(info.get("family", ""))}
	if sec_name != "":
		found_rec["name"] = sec_name
	k.found[slot] = found_rec
	var lines: Array = []
	if roll.has("place_id"):
		var place: Dictionary = db.get_record("places", str(roll.place_id))
		k.places[str(place.id)] = true
		place["found_by"] = Array(place.get("found_by", [])) + [c.id]
		if str(place.get("slot", "")) == "":
			place["slot"] = slot
		if str(place.get("hidden_slot_id", "")) == "":
			place["hidden_slot_id"] = slot
		var disp_place: String = sec_name if sec_name != "" else str(place.get("name", slot))
		if str(place.get("kind", "")) == "blessed_land":
			for p in db.all("places"):
				var activated: bool = false
				for item in p.get("qi", {}).get("layer3", []):
					if str(item.get("slot", "")) == slot:
						item["active"] = true
						activated = true
				if activated:
					TalentPlace.invalidate_place_q(db, str(p.get("id", "")))
		WorldTicker.invalidate_settled_cache(db)
		db.log_event(
			year,
			season,
			"discovery",
			"%s tìm thấy %s." % [c.name, disp_place],
			[c.id],
			[str(place.id)],
			[],
			{
				"slot": slot,
				"hidden_slot_id": slot,
				"secret_name": sec_name,
				"secret_lore": sec_lore,
				"how": how,
				"text_key": "history.discovery_place",
				"text_params": {"actor": c.name, "place": disp_place},
			}
		)
		lines.append(
			"  !!! You find %s (%s). It is on your map now." % [disp_place, _kind_words(str(roll.get("kind", "")))]
		)
		if sec_lore != "":
			lines.append("  %s" % sec_lore)
	else:
		var ev_text: String = "%s tìm thấy %s." % [c.name, sec_name] if sec_name != "" else "%s tìm thấy một bí mật nhỏ." % c.name
		var ev_tkey: String = "history.secret_found_named" if sec_name != "" else "history.secret_found"
		var ev_tparams: Dictionary = (
			{"actor": c.name, "secret": sec_name} if sec_name != "" else {"actor": c.name}
		)
		db.log_event(
			year,
			season,
			"secret_found",
			ev_text,
			[c.id],
			[],
			[],
			{
				"slot": slot,
				"kind": str(roll.get("kind", info.get("kind", ""))),
				"tile": roll.get("tile", []),
				"secret_name": sec_name,
				"secret_lore": sec_lore,
				"text_key": ev_tkey,
				"text_params": ev_tparams,
			}
		)
		if sec_name != "":
			lines.append(
				"  !!! You find %s (%s, tile %s). It is yours to know."
				% [sec_name, str(roll.get("kind", info.get("kind", "secret"))), str(roll.get("tile", []))]
			)
		else:
			lines.append(
				(
					"  !!! You find a %s here (tile %s). It is yours to know."
					% [str(roll.get("kind", "secret")), str(roll.get("tile", []))]
				)
			)
		if sec_lore != "":
			lines.append("  %s" % sec_lore)
		var pay: Dictionary = _cfg(gd).get("secret_pay", {}).get(str(roll.get("kind", "")), {})
		if pay.has("linh_thach_frac"):
			var lt: int = int(
				round(float(gd.realm_budget(c.realm_index).get("linh_thach_max", 0)) * float(pay.linh_thach_frac))
			)
			lt = MoneyLedger.player_take(
				db, c, "stash:%s" % MoneyLedger.market_sect_of(db, str(c.location_id)), lt, "found"
			)
			lines.append("  The cache holds %d linh thạch." % lt)
	return lines
