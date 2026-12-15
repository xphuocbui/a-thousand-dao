class_name MapKnowledge
extends RefCounted

## What the player knows of the map (design/gdd/travel-map.md rules 14-17 and 29-30, Formula F). NPCs know their own
## region, kept abstract, so only the player carries this.
##
## - Known tiles show their main biome; crossed tiles (stood on or travelled over) also show their full mix.
## - Known places: the overview's common knowledge (every city, the sect seats, the famous sites), the home region,
##   and every place seen, visited or heard of since.
## - Clues to hidden places (a rumour names a region, a jade slip a small area, a map the exact tile), each with a
##   quality and sometimes false; the truth stays in the world's ledger and is never shown.
## - Found hidden places and tile secrets (per-character knowledge, rule 29).
##
## Sight (Formula F): r = min(r_max, round(r_k * sqrt(DS / DS_ref))) tiles around each tile of a trip (Chebyshev).
##
## Usage:
## [codeblock]
## var k := MapKnowledge.start(gd, db, player)
## k.reveal_path(trip.tiles, MapKnowledge.sight_radius(gd, divine_sense))
## print(k.knows_place("l52"), " ", k.known_tile_count())
## [/codeblock]

const RULES_FILE := "travel_rules"
const DEFAULT_MAX_DIM := 4096

var width: int = 0
var height: int = 0
var _known: PackedByteArray
var _crossed: PackedByteArray
## Place ids the player knows.
var places: Dictionary = {}
## Clues held: [{slot, kind (rumour | jade_slip | map), region, area: [[x, y]...] or [], tile, quality, false}].
var clues: Array = []
## Slot ids of hidden places and tile secrets found: {slot: {year, how}}.
var found: Dictionary = {}
## NPC ids whose ambitions/travel plans were recently heard via rumours or inquiries: `{pid: abs_season}`.
## Kept strictly on [MapKnowledge] (never [WorldDB]) so simulation hashes stay invariant (ADR-0002).
var rumour_seen: Dictionary = {}


## Formula F's sight radius in tiles for divine sense [param ds].
static func sight_radius(gd: GameData, ds: float) -> int:
	var f: Dictionary = gd.file(RULES_FILE).get("search", {})
	return mini(
		int(f.get("r_max", 36)),
		int(round(float(f.get("r_k", 4.4)) * sqrt(maxf(ds, 0.0) / float(f.get("sense_ref", 135.0)))))
	)


## Formula F's chance to notice something hidden at [param h] with divine sense [param ds]: DS / (DS + H).
static func detect(ds: float, h: float) -> float:
	return ds / maxf(ds + h, 0.0001)


## The player's knowledge at the start of a life (rule 14): the overview (cities, sect seats, famous sites, the trunk
## roads between cities) and the home region's tiles and places.
static func start(gd: GameData, db: WorldDB, c: Character) -> MapKnowledge:
	var k := MapKnowledge.new()
	var grid := ContinentGrid.from_continent(gd)
	if not grid.errors.is_empty():
		return k
	k.width = grid.width
	k.height = grid.height
	k._known.resize(k.width * k.height / 8 + 1)
	k._crossed.resize(k.width * k.height / 8 + 1)
	var home: Dictionary = db.get_record("places", c.home_id)
	var home_rid: String = str(home.get("region_id", ""))
	var region_cid: int = int(db.get_record("regions", home_rid).get("continent_id", -1))
	for y in k.height:
		for x in k.width:
			if grid.road(x, y) == ContinentGrid.ROAD_TRUNK or (region_cid > 0 and grid.region(x, y) == region_cid):
				k._bit_set(k._known, x, y)
	var overview: Array = gd.file(RULES_FILE).get("overview_kinds", ["city", "great_seat", "minor_seat"])
	for p in db.all("places"):
		if (
			not bool(p.get("hidden", false))
			and (
				str(p.get("kind", "")) in overview
				or bool(p.get("famous", false))
				or str(p.get("region_id", "")) == home_rid
			)
		):
			k.places[str(p.id)] = true
	k.places[str(c.home_id)] = true
	k.places[str(c.location_id)] = true
	k.signposts(db, str(c.location_id))
	return k


## The places a road or lane from [param place_id] leads to become known (the signposts where one stands).
func signposts(db: WorldDB, place_id: String) -> void:
	places[place_id] = true
	for l in db.get_record("places", place_id).get("links", []):
		places[str(l.to)] = true


## Marks the tiles of a trip crossed and the band of [param r] tiles around them known; places on those tiles become
## known. Returns the ids of places newly seen.
func reveal_path(db: WorldDB, tiles: Array, r: int) -> Array:
	if width == 0:
		return []
	for t in tiles:
		var v := Vector2i(t) if t is Vector2i else Vector2i(int(t[0]), int(t[1]))
		_bit_set(_crossed, v.x, v.y)
		for y in range(maxi(0, v.y - r), mini(height, v.y + r + 1)):
			for x in range(maxi(0, v.x - r), mini(width, v.x + r + 1)):
				_bit_set(_known, x, y)
	var fresh: Array = []
	for p in db.all("places"):
		if bool(p.get("hidden", false)) or places.has(str(p.id)) or not p.has("tile"):
			continue
		if knows_tile(int(p.tile[0]), int(p.tile[1])):
			places[str(p.id)] = true
			fresh.append(str(p.id))
	return fresh


## Returns true if tile ([param x], [param y]) is revealed in the known bitmask.
func knows_tile(x: int, y: int) -> bool:
	return _bit_get(_known, x, y)


## Returns true if tile ([param x], [param y]) has been traversed in the crossed bitmask.
func crossed_tile(x: int, y: int) -> bool:
	return _bit_get(_crossed, x, y)


## Returns true if place [param id] is known.
func knows_place(id: String) -> bool:
	return places.has(id)


## Records that the mortal player heard rumours about NPC [param pid] at absolute season [param abs_season].
## Monotonic: never downgrades a newer timestamp to an older season.
func mark_rumour_seen(pid: String, abs_season: int) -> void:
	var clean_pid: String = pid.strip_edges()
	if clean_pid == "" or abs_season < 0:
		return
	var prev: int = int(rumour_seen.get(clean_pid, -1))
	if abs_season > prev:
		rumour_seen[clean_pid] = abs_season


## Returns the latest absolute season a rumour was heard about [param pid], or `-1` if absent.
func rumour_seen_season(pid: String) -> int:
	var clean_pid: String = pid.strip_edges()
	if clean_pid == "" or not rumour_seen.has(clean_pid):
		return -1
	return int(rumour_seen[clean_pid])


## Counts the total number of revealed tiles in the known bitmask.
func known_tile_count() -> int:
	var n: int = 0
	for b in _known:
		var v: int = b
		while v:
			n += v & 1
			v >>= 1
	return n


func _bit_set(bits: PackedByteArray, x: int, y: int) -> void:
	if x < 0 or y < 0 or x >= width or y >= height:
		return
	var i: int = y * width + x
	var bi: int = i >> 3
	if bi >= 0 and bi < bits.size():
		bits[bi] |= 1 << (i & 7)


func _bit_get(bits: PackedByteArray, x: int, y: int) -> bool:
	if x < 0 or y < 0 or x >= width or y >= height or bits.is_empty():
		return false
	var i: int = y * width + x
	var bi: int = i >> 3
	return bi >= 0 and bi < bits.size() and (bits[bi] & (1 << (i & 7))) != 0


## Serializes the map knowledge bitmasks, known places, clues, found secrets, and rumour timestamps to a save dictionary.
func to_dict() -> Dictionary:
	var out := {
		"w": width,
		"h": height,
		"known": Marshalls.raw_to_base64(_known),
		"crossed": Marshalls.raw_to_base64(_crossed),
		"places": places.keys(),
		"clues": clues.duplicate(true),
		"found": found.duplicate(true),
	}
	if not rumour_seen.is_empty():
		out["rumour_seen"] = rumour_seen.duplicate(true)
	return out


static func _base64_pad(s: String) -> int:
	var n: int = s.length()
	if n == 0 or s.unicode_at(n - 1) != 61:
		return 0
	return 2 if (n >= 2 and s.unicode_at(n - 2) == 61) else 1


## Validates standard padded Base64 syntax before calling [method Marshalls.base64_to_raw],
## preventing Godot engine ERROR logs on malformed save data (ADR-0011 Section 3).
static func is_valid_base64(s: String) -> bool:
	var n: int = s.length()
	if n == 0:
		return true
	if (n & 3) != 0:
		return false
	for i in n - _base64_pad(s):
		var c: int = s.unicode_at(i)
		if not ((c >= 65 and c <= 90) or (c >= 97 and c <= 122) or (c >= 48 and c <= 57) or c == 43 or c == 47):
			return false
	return true


## Validates a serialized MapKnowledge dictionary without calling [method Marshalls.base64_to_raw].
## Returns "" when valid, or an error description when malformed (ADR-0011 Section 3).
static func validate_dict(d: Variant, max_w: int = DEFAULT_MAX_DIM, max_h: int = DEFAULT_MAX_DIM) -> String:
	if not (d is Dictionary):
		return "MapKnowledge must be a Dictionary."
	var data: Dictionary = d
	var cap_w: int = max_w if max_w > 0 else DEFAULT_MAX_DIM
	var cap_h: int = max_h if max_h > 0 else DEFAULT_MAX_DIM
	for dim_k in ["w", "h"]:
		if data.has(dim_k) and not DataRegistry.is_json_int(data[dim_k]):
			return "MapKnowledge '%s' must be an exact integer." % dim_k
	var w: int = int(data.get("w", 0))
	var h: int = int(data.get("h", 0))
	if w < 0 or h < 0 or w > cap_w or h > cap_h:
		return "MapKnowledge dimensions (%d x %d) out of bounds (max %d x %d)." % [w, h, cap_w, cap_h]
	if (w == 0) != (h == 0):
		return "MapKnowledge dimensions must both be zero or both positive (%d x %d)." % [w, h]
	var min_bytes: int = 0 if w == 0 else ((w * h + 7) >> 3)
	var max_bytes: int = maxi(min_bytes + 64, ((cap_w * cap_h + 7) >> 3) + 64)
	for field in ["known", "crossed"]:
		if data.has(field) and not (data[field] is String):
			return "MapKnowledge '%s' must be a base64 String." % field
		var b64: String = str(data.get(field, ""))
		if not is_valid_base64(b64):
			return "MapKnowledge '%s' is not valid base64." % field
		var dec_len: int = 0 if b64.is_empty() else (b64.length() >> 2) * 3 - _base64_pad(b64)
		if dec_len < min_bytes or dec_len > max_bytes:
			return "MapKnowledge '%s' byte length %d outside [%d, %d]." % [field, dec_len, min_bytes, max_bytes]
	for ak in ["places", "clues"]:
		if data.has(ak) and not (data[ak] is Array):
			return "MapKnowledge '%s' must be an Array." % ak
	if data.has("found") and not (data["found"] is Dictionary):
		return "MapKnowledge 'found' must be a Dictionary."
	if data.has("rumour_seen"):
		if not (data["rumour_seen"] is Dictionary):
			return "MapKnowledge 'rumour_seen' must be a Dictionary."
		var rs_d: Dictionary = data["rumour_seen"] as Dictionary
		for rk in rs_d.keys():
			if not (rk is String) or str(rk).strip_edges() == "":
				return "MapKnowledge 'rumour_seen' keys must be non-empty Strings."
			if not DataRegistry.is_json_int(rs_d[rk]) or int(rs_d[rk]) < 0:
				return "MapKnowledge 'rumour_seen[%s]' must be a non-negative integer." % str(rk)
	return ""


## Restores MapKnowledge from a validated dictionary; returns null if malformed (ADR-0011 Section 3).
static func from_dict(d: Dictionary, max_w: int = DEFAULT_MAX_DIM, max_h: int = DEFAULT_MAX_DIM) -> MapKnowledge:
	if validate_dict(d, max_w, max_h) != "":
		return null
	var k := MapKnowledge.new()
	k.width = int(d.get("w", 0))
	k.height = int(d.get("h", 0))
	var min_bytes: int = 0 if k.width == 0 else ((k.width * k.height + 7) >> 3)
	var kb: String = str(d.get("known", ""))
	var cb: String = str(d.get("crossed", ""))
	k._known = Marshalls.base64_to_raw(kb) if not kb.is_empty() else PackedByteArray()
	k._crossed = Marshalls.base64_to_raw(cb) if not cb.is_empty() else PackedByteArray()
	if k._known.size() < min_bytes or k._crossed.size() < min_bytes:
		return null
	for id in Array(d.get("places", [])):
		k.places[str(id)] = true
	k.clues = Array(d.get("clues", [])).duplicate(true)
	k.found = Dictionary(d.get("found", {})).duplicate(true)
	if d.has("rumour_seen") and d["rumour_seen"] is Dictionary:
		var rs_in: Dictionary = d["rumour_seen"] as Dictionary
		for rk in rs_in.keys():
			var clean_k: String = str(rk).strip_edges()
			if clean_k != "":
				k.rumour_seen[clean_k] = int(rs_in[rk])
	return k
