class_name QuestBoard
extends RefCounted
## Standing quest board manager for sect halls and towns (Template Quests #31).

const _BOARD_TABLE := "quest_boards"
const _FALLBACK_TABLE := "world"
const _FALLBACK_PREFIX := "w_qboard_"
const _QuestRules := preload("res://src/gameplay/quests/quest_rules.gd")
const _QuestGenerator := preload("res://src/gameplay/quests/quest_generator.gd")

var _gd: GameData
var _db: WorldDB
var _builds: BuildGenerator
var _generator: RefCounted


func _init(gd: GameData, db: WorldDB, builds: BuildGenerator = null) -> void:
	_gd = gd
	_db = db
	_builds = builds
	_generator = _QuestGenerator.new(gd, db, builds)


## Returns true if [param place_id] is a registered place that hosts a standing quest board.
func has_board(place_id: String) -> bool:
	if _db == null or place_id == "":
		return false
	var place: Dictionary = _db.get_record("places", place_id)
	if place.is_empty():
		return false
	if bool(place.get("bounties", false)) or str(place.get("holder", "")) != "":
		return true
	var kind: String = str(place.get("kind", place.get("type", "")))
	var allowed: Array = Array(_QuestRules.config(_gd).get("board_place_kinds", []))
	return allowed.has(kind)


## Pure read of currently open board quests at [param place_id].
func list_board(place_id: String) -> Array:
	var rec: Dictionary = _read_board_rec(place_id)
	if rec.is_empty():
		return []
	return Array(rec.get("slots", [])).duplicate(true)


## Pure read of regional `major` rumor leads posted on [param place_id]'s board (Council P1-9).
func list_rumor_leads(place_id: String) -> Array:
	var rec: Dictionary = _read_board_rec(place_id)
	if rec.is_empty():
		return []
	return Array(rec.get("rumor_leads", [])).duplicate(true)


## Refreshes the standing board at [param place_id] for [param season_idx]: - Drops quests whose place or bound targets disappeared.
func refresh_place(
	place_id: String, player: Character, sheet: StatSheet, seed_v: int, season_idx: int, opts: Dictionary = {}
) -> Array:
	if not has_board(place_id) or player == null:
		return []
	var rules_override: Dictionary = Dictionary(opts.get("rules_override", {}))
	var cfg: Dictionary = _QuestRules.config(_gd, rules_override)
	var board_size: int = int(cfg.get("board_size", 3))
	var rec: Dictionary = _read_board_rec(place_id)
	if rec.is_empty():
		rec = {
			"id": _record_id(place_id),
			"place_id": place_id,
			"last_refresh_season": -1,
			"next_offer_idx": 0,
			"slots": [],
			"rumor_leads": [],
			"spent_pairs": {}
		}
	var slots: Array = Array(rec.get("slots", []))
	var last_season: int = int(rec.get("last_refresh_season", -1))
	# Prune quests referencing dead targets or vanished places.
	var kept: Array = []
	for q_raw in slots:
		if q_raw is Dictionary and _board_quest_still_valid(q_raw as Dictionary):
			kept.append(q_raw)
	slots = kept
	# On a new season, if full, drop the oldest slot so it is replaced (Formulas C, AC-QS-04).
	if last_season >= 0 and season_idx > last_season and slots.size() >= board_size:
		slots.remove_at(0)
	var next_idx: int = int(rec.get("next_offer_idx", 0))
	var spent_pairs: Dictionary = Dictionary(rec.get("spent_pairs", {}))
	var open_tpl_ids: Array = []
	for q in slots:
		open_tpl_ids.append(str((q as Dictionary).get("template_id", "")))
	var needed: int = board_size - slots.size()
	var shared_dists: Variant = opts.get("_travel_dists", null)
	var shared_region_places: Variant = opts.get("_region_places", null)
	if needed > 0:
		if not (shared_dists is Dictionary):
			shared_dists = Travel.distances_from(_db, place_id, 1.0)
		if not (shared_region_places is Dictionary):
			shared_region_places = _generator.build_region_places_cache(place_id)
	for _slot_attempt in range(needed):
		var gen_opts: Dictionary = {}
		for k in opts.keys():
			if k == "_travel_dists" or k == "_region_places":
				continue
			var v: Variant = opts[k]
			gen_opts[k] = v.duplicate(true) if (v is Dictionary or v is Array) else v
		gen_opts["spent_board_pairs"] = spent_pairs
		gen_opts["_travel_dists"] = shared_dists
		gen_opts["_region_places"] = shared_region_places
		if not gen_opts.has("exclude_template_ids"):
			gen_opts["exclude_template_ids"] = open_tpl_ids.duplicate()
		var res: Dictionary = _generator.generate_offer(
			player, sheet, "board", "", place_id, seed_v, season_idx, next_idx, gen_opts
		)
		next_idx += 1
		# Retry without duplicate-template exclusion if the fixture has fewer unique templates than board_size.
		if not bool(res.ok) and not open_tpl_ids.is_empty() and not opts.has("exclude_template_ids"):
			gen_opts["exclude_template_ids"] = []
			res = _generator.generate_offer(
				player, sheet, "board", "", place_id, seed_v, season_idx, next_idx, gen_opts
			)
			next_idx += 1
		if bool(res.ok):
			var q_rec: Dictionary = res.quest
			q_rec["board_slot_season"] = season_idx
			q_rec["board_no_attitude"] = true
			slots.append(q_rec)
			open_tpl_ids.append(str(q_rec.get("template_id", "")))
	# Council P1-9: maintain up to `board_major_rumor_leads_max` (default 1) regional `major` rumor lead
	# pointing to a living regional contact who can offer an epic quest via person/sect offer flow.
	# Leads remain valid until their `expires_season` (`posted_season + 4`) or contact invalidation.
	var max_leads: int = maxi(0, int(cfg.get("board_major_rumor_leads_max", 1)))
	var leads: Array = []
	for raw_l in Array(rec.get("rumor_leads", [])):
		if raw_l is Dictionary and _rumor_lead_still_valid(raw_l as Dictionary, season_idx):
			leads.append(raw_l)
	while max_leads >= 0 and leads.size() > max_leads:
		leads.remove_at(0)
	if leads.size() < max_leads:
		var new_lead: Dictionary = _discover_regional_major_lead(place_id, player, seed_v, season_idx, opts)
		if not new_lead.is_empty():
			leads.append(new_lead)
	rec["slots"] = slots
	rec["rumor_leads"] = leads
	rec["last_refresh_season"] = season_idx
	rec["next_offer_idx"] = next_idx
	rec["spent_pairs"] = spent_pairs
	_write_board_rec(rec)
	return slots.duplicate(true)


## Removes and returns the board quest with [param quest_id] from [param place_id], or {} if not found.
func take_from_board(place_id: String, quest_id: String) -> Dictionary:
	var rec: Dictionary = _read_board_rec(place_id)
	if rec.is_empty():
		return {}
	var slots: Array = Array(rec.get("slots", []))
	for i in range(slots.size()):
		if slots[i] is Dictionary and str((slots[i] as Dictionary).get("id", "")) == quest_id:
			var picked: Dictionary = (slots[i] as Dictionary).duplicate(true)
			slots.remove_at(i)
			rec["slots"] = slots
			_write_board_rec(rec)
			return picked
	return {}


## Marks a completed board quest's [code](template_id, fact_id)[/code] pair as spent at [param place_id]
func mark_place_fact_spent(place_id: String, template_id: String, fact_id: String) -> void:
	if place_id == "" or template_id == "" or fact_id == "":
		return
	var rec: Dictionary = _read_board_rec(place_id)
	if rec.is_empty():
		rec = {
			"id": _record_id(place_id),
			"place_id": place_id,
			"last_refresh_season": -1,
			"next_offer_idx": 0,
			"slots": [],
			"rumor_leads": [],
			"spent_pairs": {}
		}
	var spent: Dictionary = Dictionary(rec.get("spent_pairs", {}))
	spent["%s|%s" % [template_id, fact_id]] = true
	rec["spent_pairs"] = spent
	_write_board_rec(rec)


## Returns true if [code](template_id, fact_id)[/code] has already been completed at [param place_id].
func is_place_fact_spent(place_id: String, template_id: String, fact_id: String) -> bool:
	var rec: Dictionary = _read_board_rec(place_id)
	if rec.is_empty():
		return false
	return Dictionary(rec.get("spent_pairs", {})).has("%s|%s" % [template_id, fact_id])


func _table_name() -> String:
	return _BOARD_TABLE if WorldDB.TABLES.has(_BOARD_TABLE) else _FALLBACK_TABLE


func _record_id(place_id: String) -> String:
	return place_id if WorldDB.TABLES.has(_BOARD_TABLE) else "%s%s" % [_FALLBACK_PREFIX, place_id]


func _read_board_rec(place_id: String) -> Dictionary:
	if _db == null or place_id == "":
		return {}
	return _db.get_record(_table_name(), _record_id(place_id))


func _write_board_rec(rec: Dictionary) -> void:
	if _db == null:
		return
	var tbl: String = _table_name()
	if _db.has_record(tbl, str(rec.id)):
		_db.put(tbl, rec)
	else:
		_db.add(tbl, rec)


func _board_quest_still_valid(q: Dictionary) -> bool:
	var place_id: String = str(q.get("place_id", ""))
	if place_id != "" and not _db.has_record("places", place_id):
		return false
	var plan: Dictionary = Dictionary(q.get("plan", {}))
	for raw_st in Array(plan.get("stages", [])):
		if not (raw_st is Dictionary):
			continue
		var st: Dictionary = raw_st as Dictionary
		var sp: String = str(st.get("place_id", ""))
		if sp != "" and not _db.has_record("places", sp):
			return false
		var tid: String = str(st.get("target_id", ""))
		if tid != "" and _db.table_of(tid) == "people":
			var p: Dictionary = _db.peek_record("people", tid)
			if p.is_empty() or not bool(p.get("alive", false)):
				return false
	return true


func _rumor_lead_still_valid(lead: Dictionary, season_idx: int = -1) -> bool:
	var exp_s: int = int(lead.get("expires_season", -1))
	if season_idx >= 0 and exp_s >= 0 and season_idx >= exp_s:
		return false
	var npc_id: String = str(lead.get("contact_npc_id", ""))
	if npc_id == "":
		return false
	var prec: Dictionary = _db.peek_record("people", npc_id)
	if prec.is_empty() or not bool(prec.get("alive", false)):
		return false
	if _gd != null and int(prec.get("attitude", 0)) <= _QuestRules.hostile_threshold(_gd):
		return false
	var cpl: String = str(lead.get("contact_place_id", ""))
	if cpl != "":
		if not _db.has_record("places", cpl):
			return false
		if bool(_db.peek_record("places", cpl).get("hidden", false)):
			return false
	return true


func _is_contact_eligible_for_major_tpl(contact: Dictionary, contact_pl: Dictionary, tpl: Dictionary) -> bool:
	var okinds: Array = Array(tpl.get("offer_kinds", []))
	var allows_person: bool = okinds.has("person")
	var allows_sect: bool = okinds.has("sect")
	if not allows_person and not allows_sect:
		return false
	var c_sid: String = str(contact.get("sect_id", ""))
	var sect_active: bool = (
		c_sid != ""
		and _db.has_record("sects", c_sid)
		and str(_db.peek_record("sects", c_sid).get("status", "active")) == "active"
	)
	if not allows_person and not sect_active:
		return false
	if bool(tpl.get("requires_sect_war", false)):
		if not sect_active or not SectPolitics.is_sect_at_war(_db, c_sid):
			return false
	var p_kinds: Array = Array(tpl.get("place_kinds", ["any"]))
	var c_pkind: String = str(contact_pl.get("kind", contact_pl.get("type", "")))
	if not p_kinds.is_empty() and not p_kinds.has("any") and not p_kinds.has(c_pkind):
		return false
	return true


func _render_major_lead_title(
	raw_name: String,
	contact: Dictionary,
	c_place_name: String,
	reg_name: String,
	target_place_name: String,
	other_npc_name: String
) -> String:
	var npc_name: String = str(contact.get("name", "người liên quan"))
	var c_sid: String = str(contact.get("sect_id", ""))
	var sect_name: String = (
		str(_db.peek_record("sects", c_sid).get("name", "Tán Tu"))
		if (c_sid != "" and _db.has_record("sects", c_sid))
		else "Tán Tu"
	)
	var tp_disp: String = target_place_name if target_place_name != "" else (c_place_name if c_place_name != "" else reg_name)
	var other_disp: String = other_npc_name if other_npc_name != "" else "đối thủ bí ẩn"
	var out: String = raw_name
	var reps := {
		"{offerer}": npc_name,
		"{place}": c_place_name,
		"{target_place}": tp_disp,
		"{sect}": sect_name,
		"{adversary}": other_disp,
		"{target_person}": other_npc_name if other_npc_name != "" else npc_name,
	}
	for tok in reps.keys():
		if out.contains(tok):
			out = out.replace(tok, str(reps[tok]))
	# Strip any remaining unrecognized `{...}` token cleanly so 0 raw placeholders leak to UI.
	while true:
		var lb: int = out.find("{")
		if lb < 0:
			break
		var rb: int = out.find("}", lb + 1)
		if rb < 0:
			break
		out = out.substr(0, lb) + "mục tiêu" + out.substr(rb + 1)
	return out


func _discover_regional_major_lead(
	place_id: String, player: Character, seed_v: int, season_idx: int, opts: Dictionary
) -> Dictionary:
	if _db == null or _gd == null or player == null:
		return {}
	var board_pl: Dictionary = _db.peek_record("places", place_id)
	if board_pl.is_empty():
		return {}
	var reg_id: String = str(board_pl.get("region_id", ""))
	var reg_name: String = str(_db.peek_record("regions", reg_id).get("name", "")) if reg_id != "" else ""
	var h_thresh: int = _QuestRules.hostile_threshold(_gd)
	var raw_templates: Array = Array(opts.get("templates", _QuestRules.templates(_gd)))
	var major_tpls: Array = []
	for raw_t in raw_templates:
		if not (raw_t is Dictionary):
			continue
		var t: Dictionary = raw_t as Dictionary
		if str(t.get("tier", "")) != "major":
			continue
		var r_min: int = int(t.get("realm_min", 0))
		var r_max: int = int(t.get("realm_max", _gd.realms().size() - 1))
		if player.realm_index < r_min or player.realm_index > r_max:
			continue
		var okinds: Array = Array(t.get("offer_kinds", []))
		if okinds.has("person") or okinds.has("sect"):
			major_tpls.append(t)
	if major_tpls.is_empty():
		return {}
	major_tpls.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.get("id", "")) < str(b.get("id", "")))

	# Collect non-hostile living regional NPCs at visible places.
	var contacts: Array = []
	for raw_p in _db.living_raw():
		if not (raw_p is Dictionary):
			continue
		var p: Dictionary = raw_p as Dictionary
		if not bool(p.get("alive", false)) or bool(p.get("is_player", false)) or bool(p.get("is_beast", false)):
			continue
		var pid: String = str(p.get("id", ""))
		if pid == "" or pid == player.id:
			continue
		if int(p.get("attitude", 0)) <= h_thresh:
			continue
		var loc_id: String = str(p.get("location_id", ""))
		if loc_id == "" or not _db.has_record("places", loc_id):
			continue
		var loc_pl: Dictionary = _db.peek_record("places", loc_id)
		if bool(loc_pl.get("hidden", false)):
			continue
		if reg_id != "" and str(loc_pl.get("region_id", "")) != reg_id:
			continue
		contacts.append(p)
	if contacts.is_empty():
		return {}
	contacts.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.get("id", "")) < str(b.get("id", "")))

	# Pair each contact with templates they are genuinely eligible to offer (giver/sect/war/place_kind).
	var eligible_pairs: Array = []
	var relaxed_pairs: Array = []
	for raw_c in contacts:
		var c_rec: Dictionary = raw_c as Dictionary
		var c_pl: Dictionary = _db.peek_record("places", str(c_rec.get("location_id", "")))
		var c_sid: String = str(c_rec.get("sect_id", ""))
		var c_sect_ok: bool = (
			c_sid != ""
			and _db.has_record("sects", c_sid)
			and str(_db.peek_record("sects", c_sid).get("status", "active")) == "active"
		)
		for raw_t in major_tpls:
			var t_rec: Dictionary = raw_t as Dictionary
			if _is_contact_eligible_for_major_tpl(c_rec, c_pl, t_rec):
				eligible_pairs.append({"contact": c_rec, "tpl": t_rec})
			else:
				# Relax only place_kinds when no exact place_kind match exists, still enforcing sect/war/offer_kind rules.
				var okinds: Array = Array(t_rec.get("offer_kinds", []))
				if (okinds.has("person") or c_sect_ok) and (not bool(t_rec.get("requires_sect_war", false)) or (c_sect_ok and SectPolitics.is_sect_at_war(_db, c_sid))):
					relaxed_pairs.append({"contact": c_rec, "tpl": t_rec})
	var pair_pool: Array = eligible_pairs if not eligible_pairs.is_empty() else relaxed_pairs
	if pair_pool.is_empty():
		return {}

	var rng := RandomNumberGenerator.new()
	rng.seed = RngUtils.stable_hash("qboard_major_lead:%d:%s:%d" % [seed_v, place_id, season_idx])
	var picked: Dictionary = pair_pool[rng.randi_range(0, pair_pool.size() - 1)] as Dictionary
	var contact: Dictionary = picked.contact as Dictionary
	var tpl: Dictionary = picked.tpl as Dictionary
	var npc_id: String = str(contact.get("id", ""))
	var npc_name: String = str(contact.get("name", npc_id))
	var c_place_id: String = str(contact.get("location_id", place_id))
	var c_place_name: String = str(_db.peek_record("places", c_place_id).get("name", c_place_id))
	var target_place_name: String = ""
	for raw_pl in _db.all("places"):
		if raw_pl is Dictionary:
			var pd: Dictionary = raw_pl as Dictionary
			if not bool(pd.get("hidden", false)) and str(pd.get("id", "")) != c_place_id:
				if reg_id == "" or str(pd.get("region_id", "")) == reg_id:
					target_place_name = str(pd.get("name", ""))
					if target_place_name != "":
						break
	var other_npc_name: String = ""
	for raw_o in contacts:
		var od: Dictionary = raw_o as Dictionary
		if str(od.get("id", "")) != npc_id:
			other_npc_name = str(od.get("name", ""))
			if other_npc_name != "":
				break
	var tpl_id: String = str(tpl.get("id", ""))
	var raw_tpl_name: String = str(tpl.get("name", tpl_id))
	var rendered_name: String = _render_major_lead_title(
		raw_tpl_name, contact, c_place_name, reg_name, target_place_name, other_npc_name
	)
	return {
		"id": "lead_%s_%d" % [place_id, season_idx],
		"tier": "major",
		"kind": "major_rumor_lead",
		"board_place_id": place_id,
		"region_id": reg_id,
		"contact_npc_id": npc_id,
		"contact_npc_name": npc_name,
		"contact_place_id": c_place_id,
		"contact_place_name": c_place_name,
		"template_id": tpl_id,
		"template_name": rendered_name,
		"posted_season": season_idx,
		"expires_season": season_idx + 4,
	}
