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
## Cumulative searched coverage threshold at which a false rumour auto-debunks (Council P1-8, Codex GP07).
const DEBUNK_COVERAGE_THRESHOLD := 0.85
## Minimum independent sweep coverage credit per failed season so false leads debunk in 3-4 seasons.
const MIN_COVERAGE_PER_SEARCH := 0.40
## Maximum independent sweep coverage credit per failed season.
const MAX_COVERAGE_PER_SEARCH := 0.54
## Default Spirit Stone fee for corroborating a rumour with a non-friendly local contact.
const CORROBORATE_LT_COST := 5
const CORROBORATE_FRIENDLY_THRESHOLD := 30
const CORROBORATE_HOSTILE_THRESHOLD := -30


static func _cfg(gd: GameData) -> Dictionary:
	return gd.file(RULES_FILE).get("search", {})


static func _session_disc_cfg(gd: GameData) -> Dictionary:
	if gd == null:
		return {}
	var sess: Dictionary = gd.session()
	var d: Variant = sess.get("discovery", null)
	return d as Dictionary if d is Dictionary else {}


static func _clue_human_params(db: WorldDB, clue: Dictionary) -> Dictionary:
	var reg_id: String = str(clue.get("region", ""))
	var reg_name: String = (
		str(db.peek_record("regions", reg_id).get("name", ""))
		if (db != null and reg_id != "")
		else ""
	)
	var slot_id: String = str(clue.get("slot", ""))
	var roll: Dictionary = ledger(db).get(slot_id, {}) if (db != null and slot_id != "") else {}
	var place_kind: String = str(roll.get("kind", ""))
	var kind_label: String = _kind_words(place_kind)
	var clue_label: String = "%s (%s)" % [kind_label, reg_name] if reg_name != "" else kind_label
	return {
		"region": reg_name,
		"place_kind": place_kind,
		"kind_label": kind_label,
		"clue_label": clue_label,
	}


static func _err_res(reason: String, line: String, params: Dictionary = {}, extra: Dictionary = {}) -> Dictionary:
	var out: Dictionary = {
		"ok": false,
		"reason": reason,
		"text_key": "ui.discovery.err_%s" % reason,
		"params": params.duplicate(true),
		"line": line,
	}
	for k in extra.keys():
		out[k] = extra[k]
	return out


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
	var clue_id: String = "%s|%s" % [slot, region_id]
	k.clues.append(
		{
			"id": clue_id,
			"slot": slot,
			"kind": "rumour",
			"region": region_id,
			"quality": snappedf(rng.randf_range(float(qr[0]), float(qr[1])), 0.01),
			"false": not here.has(slot),
			"searches_done": 0,
			"cumulative_coverage": 0.0,
			"shown_conditional": true,
			"debunked": false,
			"corroborated": "",
			"corroborated_by_ids": [],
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


static func _clue_coverage_floor(clue: Dictionary, region_id: String, gd: GameData = null) -> float:
	var key: String = "%s|%s|%s" % [str(clue.get("id", "")), str(clue.get("slot", "")), region_id]
	var h: int = int(RngUtils.stable_hash("disc_cov:%s" % key) & 0xFFFF)
	var u: float = float(h) / 65535.0
	var scfg: Dictionary = _session_disc_cfg(gd)
	var min_cov: float = float(scfg.get("min_coverage_per_search", MIN_COVERAGE_PER_SEARCH))
	var max_cov: float = float(scfg.get("max_coverage_per_search", MAX_COVERAGE_PER_SEARCH))
	return lerpf(min_cov, max_cov, u)


## Returns true if [param k] holds at least one active (unfound, non-debunked) clue for [param region_id].
static func has_searchable_clues_in_region(db: WorldDB, k: MapKnowledge, region_id: String) -> bool:
	if k == null or region_id == "":
		return false
	var led: Dictionary = ledger(db) if db != null else {}
	for raw_c in k.clues:
		if not (raw_c is Dictionary):
			continue
		var c: Dictionary = raw_c as Dictionary
		if str(c.get("region", "")) != region_id:
			continue
		if bool(c.get("debunked", false)):
			continue
		var slot: String = str(c.get("slot", ""))
		if slot == "" or k.found.has(slot):
			continue
		if not led.is_empty() and not led.has(slot):
			continue
		return true
	return false


## A season of searching in [param region_id] with every active (non-debunked) clue held for it.
## Retains `searches_done` and `cumulative_coverage` on each clue, labels displayed `%` as conditional
## on a true lead (`shown_conditional: true`), and auto-debunks false rumours once `cumulative_coverage >= 0.85`.
## Returns `{lines, found: [slot], debunked: [clue_id], shown_conditional: true}`.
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
	var debunked: Array = []
	var clues: Array = k.clues.filter(
		func(x):
			return (
				str(x.get("region", "")) == region_id
				and not k.found.has(str(x.get("slot", "")))
				and not bool(x.get("debunked", false))
			)
	)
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
			"found": [],
			"debunked": [],
			"shown_conditional": true,
		}
	var stats: Dictionary = TravelGrid.of(gd).region_stats(int(region.get("continent_id", 0)))
	for clue_v in clues:
		var clue: Dictionary = clue_v as Dictionary
		if not clue.has("id") or str(clue.get("id", "")) == "":
			clue["id"] = "%s|%s" % [str(clue.get("slot", "")), region_id]
		var roll: Dictionary = led.get(str(clue.slot), {})
		var h: float = float(db.get_record("places", str(roll.get("place_id", ""))).get("hidden_h", 1000.0))
		var p: float = search_chance(gd, clue, ds, h, f, int(stats.tiles), float(stats.mean_cost), co_duyen_pct)
		var shown: float = search_chance(
			gd, clue.merged({"false": false}, true), ds, h, f, int(stats.tiles), float(stats.mean_cost), co_duyen_pct
		)
		clue["shown_conditional"] = true
		if RngUtils.chance(rng, p):
			lines.append_array(discover(gd, db, k, c, str(clue.slot), year, season, "search"))
			found.append(str(clue.slot))
		else:
			var done_n: int = int(clue.get("searches_done", 0)) + 1
			var prev_cov: float = clampf(float(clue.get("cumulative_coverage", 0.0)), 0.0, 1.0)
			var step_floor: float = _clue_coverage_floor(clue, region_id, gd)
			var step_cov: float = clampf(maxf(shown, step_floor), 0.0, 1.0)
			var new_cov: float = 1.0 - (1.0 - prev_cov) * (1.0 - step_cov)
			clue["searches_done"] = done_n
			clue["cumulative_coverage"] = snappedf(new_cov, 0.0001)
			var debunk_thresh: float = float(
				_session_disc_cfg(gd).get("debunk_coverage_threshold", DEBUNK_COVERAGE_THRESHOLD)
			)
			if bool(clue.get("false", false)) and new_cov >= debunk_thresh - 1e-9:
				clue["debunked"] = true
				clue["debunked_reason"] = "exhausted_search"
				debunked.append(str(clue.id))
				lines.append(
					(
						"  After %d seasons combing %s (%.0f%% covered), you conclude this rumour of %s is false and strike it from your leads."
						% [done_n, region.get("name", ""), new_cov * 100.0, _kind_words(str(roll.get("kind", "")))]
					)
				)
			else:
				lines.append(
					(
						"  You search for %s in %s, without luck (%.1f%% a season if true; %.0f%% searched)."
						% [_kind_words(str(roll.get("kind", ""))), region.get("name", ""), shown * 100.0, new_cov * 100.0]
					)
				)
	return {"lines": lines, "found": found, "debunked": debunked, "shown_conditional": true}


static func _resolve_knowledge_and_player(target: Variant, explicit_k: MapKnowledge = null) -> Dictionary:
	var k: MapKnowledge = explicit_k
	var c: Character = null
	if target is MapKnowledge:
		if k == null:
			k = target as MapKnowledge
	elif target is Character:
		c = target as Character
		if k == null and c.has_meta(&"_map_knowledge"):
			var mk: Variant = c.get_meta(&"_map_knowledge")
			if mk is MapKnowledge:
				k = mk as MapKnowledge
	elif target is Object:
		var obj: Object = target as Object
		var kv: Variant = obj.get("knowledge")
		if k == null and kv is MapKnowledge:
			k = kv as MapKnowledge
		var pv: Variant = obj.get("player")
		if pv is Character:
			c = pv as Character
	return {"k": k, "player": c}


static func _find_clue_index(k: MapKnowledge, clue_id: String) -> int:
	if k == null or clue_id == "":
		return -1
	for i in k.clues.size():
		var raw_c: Variant = k.clues[i]
		if not (raw_c is Dictionary):
			continue
		var c: Dictionary = raw_c as Dictionary
		var cid: String = str(c.get("id", ""))
		var pair_id: String = "%s|%s" % [str(c.get("slot", "")), str(c.get("region", ""))]
		if cid == clue_id or pair_id == clue_id or str(c.get("slot", "")) == clue_id:
			return i
	return -1


## Corroborates a held rumour/clue with a local contact NPC (Council P1-8, Codex GP07).
## Friendly contacts (`attitude >= 30`) corroborate as a favor (`0` Spirit Stones); neutral contacts
## charge a small conserved fee (`CORROBORATE_LT_COST`, transferred via `MoneyLedger`).
## Verified true clues gain a quality bonus; false clues are immediately marked `debunked = true`.
static func corroborate_clue(
	db: WorldDB,
	player_or_session: Variant,
	clue_id: String,
	contact_npc_id: String,
	knowledge: MapKnowledge = null,
	opts: Dictionary = {}
) -> Dictionary:
	if db == null or clue_id == "" or contact_npc_id == "":
		return _err_res("missing_context", "Missing rumour or contact details.")
	var gd: GameData = opts.get("gd", null) as GameData
	if gd == null and player_or_session is Object:
		var gdv: Variant = (player_or_session as Object).get("gd")
		if gdv is GameData:
			gd = gdv as GameData
	var scfg: Dictionary = _session_disc_cfg(gd)
	var hostile_thresh: int = int(scfg.get("corroborate_hostile_threshold", CORROBORATE_HOSTILE_THRESHOLD))
	var friendly_thresh: int = int(scfg.get("corroborate_friendly_threshold", CORROBORATE_FRIENDLY_THRESHOLD))
	var default_lt_cost: int = int(scfg.get("corroborate_lt_cost", CORROBORATE_LT_COST))
	var ctx: Dictionary = _resolve_knowledge_and_player(player_or_session, knowledge)
	var k: MapKnowledge = ctx.k as MapKnowledge
	if k == null and opts.get("knowledge") is MapKnowledge:
		k = opts["knowledge"] as MapKnowledge
	var player: Character = ctx.player as Character
	if player == null and opts.get("player") is Character:
		player = opts["player"] as Character
	if k == null:
		return _err_res("no_knowledge", "No discovery records are active in this world.")
	var idx: int = _find_clue_index(k, clue_id)
	if idx < 0:
		return _err_res("clue_not_found", "That rumour could not be found in your leads.")
	var clue: Dictionary = k.clues[idx] as Dictionary
	var hparams: Dictionary = _clue_human_params(db, clue)
	var clue_label: String = str(hparams.get("clue_label", "a hidden place"))
	if bool(clue.get("debunked", false)):
		return _err_res(
			"already_debunked",
			"That rumour about %s has already been debunked." % clue_label,
			hparams,
			{"clue": clue.duplicate(true)}
		)
	if k.found.has(str(clue.get("slot", ""))):
		return _err_res(
			"already_found",
			"You have already discovered %s." % clue_label,
			hparams,
			{"clue": clue.duplicate(true)}
		)
	var by_ids: Array = []
	if clue.get("corroborated_by_ids") is Array:
		for raw_id in clue["corroborated_by_ids"] as Array:
			var s_id: String = str(raw_id)
			if s_id != "" and not by_ids.has(s_id):
				by_ids.append(s_id)
	var legacy_by: String = str(clue.get("corroborated_by", ""))
	if legacy_by != "" and not by_ids.has(legacy_by):
		by_ids.append(legacy_by)
	if not by_ids.is_empty():
		clue["corroborated_by_ids"] = by_ids
	if str(clue.get("corroborated", "")) == "verified":
		return _err_res(
			"already_verified",
			"That rumour about %s has already been verified." % clue_label,
			hparams,
			{"clue": clue.duplicate(true)}
		)
	var npc: Dictionary = db.get_record("people", contact_npc_id)
	var npc_name: String = str(npc.get("name", contact_npc_id)) if not npc.is_empty() else contact_npc_id
	var npc_params: Dictionary = hparams.duplicate(true)
	npc_params["npc"] = npc_name
	if by_ids.has(contact_npc_id):
		return _err_res(
			"repeat_witness",
			"%s has already weighed in on this rumour." % npc_name,
			npc_params,
			{"clue": clue.duplicate(true)}
		)

	if npc.is_empty() or not bool(npc.get("alive", false)) or bool(npc.get("is_beast", false)) or bool(npc.get("is_player", false)):
		return _err_res("contact_unavailable", "That contact is unavailable to corroborate rumours.", hparams)
	var att: int = int(npc.get("attitude", 0))
	if att <= hostile_thresh:
		return _err_res(
			"contact_hostile",
			"%s is too hostile to share local records with you." % npc_name,
			npc_params
		)

	var npc_loc: String = str(npc.get("location_id", ""))
	var npc_reg: String = str(db.peek_record("places", npc_loc).get("region_id", "")) if npc_loc != "" else ""
	var clue_reg: String = str(clue.get("region", ""))
	var ignore_loc: bool = bool(opts.get("ignore_location", false))
	if not ignore_loc:
		var same_place: bool = player != null and player.location_id != "" and npc_loc == player.location_id
		var in_clue_reg: bool = clue_reg != "" and npc_reg == clue_reg
		if not same_place and not in_clue_reg:
			var reg_disp: String = str(hparams.get("region", ""))
			var loc_line: String = (
				"%s is neither here nor familiar with %s." % [npc_name, reg_disp]
				if reg_disp != ""
				else "%s is not a local contact for this rumour." % npc_name
			)
			return _err_res("contact_not_local", loc_line, npc_params)

	var favor_used: bool = att >= friendly_thresh
	var lt_cost: int = 0 if favor_used else maxi(0, int(opts.get("lt_cost", default_lt_cost)))
	var lt_spent: int = 0
	if lt_cost > 0:
		if player == null:
			return _err_res(
				"missing_player_for_fee",
				"Cannot settle the corroboration fee without an active cultivator.",
				npc_params
			)
		if player.linh_thach < lt_cost:
			var fee_params: Dictionary = npc_params.duplicate(true)
			fee_params["required_lt"] = lt_cost
			return _err_res(
				"insufficient_linh_thach",
				"Not enough Spirit Stones (%d required) to ask %s." % [lt_cost, npc_name],
				fee_params,
				{"required_lt": lt_cost}
			)
		lt_spent = int(MoneyLedger.player_pay(db, player, "npc:%s" % contact_npc_id, float(lt_cost), "corroborate_clue"))

	var led: Dictionary = ledger(db)
	var slot_id: String = str(clue.get("slot", ""))
	var is_false: bool = bool(clue.get("false", false))
	if not is_false and led.has(slot_id) and clue_reg != "":
		var true_reg: String = _slot_region(db, slot_id, led[slot_id] as Dictionary)
		if true_reg != "" and true_reg != clue_reg:
			is_false = true
			clue["false"] = true

	clue["shown_conditional"] = true
	if not by_ids.has(contact_npc_id):
		by_ids.append(contact_npc_id)
	clue["corroborated_by_ids"] = by_ids
	clue["corroborated_by"] = contact_npc_id
	var ok_params: Dictionary = npc_params.duplicate(true)
	ok_params["lt_spent"] = lt_spent
	ok_params["favor_used"] = favor_used
	if is_false:
		clue["debunked"] = true
		clue["corroborated"] = "contradicted"
		clue["debunked_reason"] = "corroborated_false"
		return {
			"ok": true,
			"verdict": "contradicted",
			"is_true": false,
			"debunked": true,
			"lt_spent": lt_spent,
			"favor_used": favor_used,
			"clue": clue.duplicate(true),
			"text_key": "ui.discovery.corroborated_false",
			"params": ok_params,
			"line": "%s shakes their head—that rumour of %s does not match local records; you mark it false." % [npc_name, clue_label],
		}

	clue["corroborated"] = "verified"
	clue["quality"] = snappedf(clampf(float(clue.get("quality", 0.7)) + 0.15, 0.0, 1.0), 0.01)
	return {
		"ok": true,
		"verdict": "verified",
		"is_true": true,
		"debunked": false,
		"lt_spent": lt_spent,
		"favor_used": favor_used,
		"clue": clue.duplicate(true),
		"text_key": "ui.discovery.corroborated_true",
		"params": ok_params,
		"line": "%s confirms the rumour of %s and narrows your search area." % [npc_name, clue_label],
	}


## Discards a held clue by [param clue_id] (matching `id`, `"slot|region"`, or `slot`) from
## [param player_or_knowledge]'s [MapKnowledge] (Council P1-8, Codex GP07).
static func discard_clue(
	player_or_knowledge: Variant, clue_id: String, knowledge: MapKnowledge = null, db: WorldDB = null
) -> Dictionary:
	var ctx: Dictionary = _resolve_knowledge_and_player(player_or_knowledge, knowledge)
	var k: MapKnowledge = ctx.k as MapKnowledge
	if k == null:
		return _err_res("no_knowledge", "No discovery records are active in this world.", {}, {"removed": false})
	var idx: int = _find_clue_index(k, clue_id)
	if idx < 0:
		return _err_res("clue_not_found", "That rumour could not be found in your leads.", {}, {"removed": false})
	var resolved_db: WorldDB = db
	if resolved_db == null and player_or_knowledge is Object:
		var dbv: Variant = (player_or_knowledge as Object).get("db")
		if dbv is WorldDB:
			resolved_db = dbv as WorldDB
	var removed_rec: Dictionary = (k.clues[idx] as Dictionary).duplicate(true)
	k.clues.remove_at(idx)
	var dparams: Dictionary = _clue_human_params(resolved_db, removed_rec)
	var dlabel: String = str(dparams.get("clue_label", "a hidden place"))
	return {
		"ok": true,
		"removed": true,
		"clue_id": clue_id,
		"clue": removed_rec,
		"text_key": "ui.discovery.discarded_ok",
		"params": dparams,
		"line": "Discarded rumour of %s." % dlabel,
	}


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
