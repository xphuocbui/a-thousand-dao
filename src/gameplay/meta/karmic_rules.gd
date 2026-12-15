class_name KarmicRules
extends RefCounted
## Pure math, validation, and succession rule helpers for Codex & Karmic Carryover (#12).

const CONFIG_FILE := "meta_codex"
const MODE_ONE_LIFE := "one_life"
const MODE_CONTINUE := "continue"
const STATUS_ACTIVE := "active"
const STATUS_SUCCESSION := "succession"
const STATUS_ENDED := "ended"


## Raw `meta_codex.json` dictionary.
static func config(gd: GameData) -> Dictionary:
	return gd.file(CONFIG_FILE)


## Every new playthrough starts with 0 karma regardless of prior playthroughs (Rule 6, AC-CK-10).
static func starting_karma() -> int:
	return 0


## Validates a playthrough mode id ("one_life" or "continue"), defaulting to "one_life".
static func normalize_mode(mode: String) -> String:
	return MODE_CONTINUE if mode == MODE_CONTINUE else MODE_ONE_LIFE


## Formula A: karma earned when a life ends.
## Optional [param fresh_milestones] / [param generation] / [param already_credited] evaluate the
## Gen 2+ fresh-achievement Karma floor (Q4b) without altering Formula A's fresh-vs-inherited realm check.
## ADR-0017 Decision 1.2: callers (`session_succession.gd:346, 367`) pass
## `s.cheated or s.is_sandbox_mode() or s.is_observer_mode()` for [param cheated] so Observer/Sandbox lives earn 0 karma.
static func karma_earned(
	gd: GameData,
	mode: String,
	birth_mode: String,
	cheated: bool,
	r_max: int,
	is_heir_life: bool,
	start_realm: int,
	k_new: int,
	fresh_milestones: Dictionary = {},
	generation: int = 1,
	already_credited: Dictionary = {}
) -> int:
	if mode != MODE_CONTINUE or birth_mode != "thien_dinh" or cheated:
		return 0
	var cfg: Dictionary = config(gd)
	var realm_table: Array = cfg.get("realm_karma", [0, 1, 2, 4, 6])
	var realm_part: int = 0
	if not (is_heir_life and r_max <= start_realm):
		var r_idx: int = clampi(r_max, 0, maxi(0, realm_table.size() - 1))
		realm_part = int(realm_table[r_idx])
	var per_karma: int = maxi(1, int(cfg.get("known_per_karma", 10)))
	var discovery_part: int = int(floor(float(maxi(0, k_new)) / float(per_karma)))
	var fresh_part: int = 0
	if not fresh_milestones.is_empty():
		var fres: Dictionary = fresh_achievement_karma(
			gd, mode, birth_mode, cheated, generation, is_heir_life, fresh_milestones, already_credited
		)
		fresh_part = int(fres.get("karma", 0))
	return realm_part + discovery_part + fresh_part


## Data-driven Gen 2+ fresh-achievement Karma floor configuration from `meta_codex.json` (Q4b).
static func fresh_achievement_config(gd: GameData) -> Dictionary:
	if gd == null:
		return {}
	var raw: Variant = config(gd).get("fresh_achievement_karma", {})
	return raw as Dictionary if raw is Dictionary else {}


## Data-driven Gen 2+ fresh-achievement Karma floor (Q4b): awards +1..2 Karma per fresh lifetime
## milestone not already credited (completed Great Project patronage, Major/Legendary quest clear,
## fresh NA/HT small-stage climbs, Ascension clear). Preserves Formula A's fresh-vs-inherited gate
## and leaves `heir_cost` untouched. Returns {karma: int, breakdown: Dictionary, newly_credited: Array}.
## ADR-0017 Decision 1.2: callers (`session_succession.gd:346, 367`) pass
## `s.cheated or s.is_sandbox_mode() or s.is_observer_mode()` for [param cheated] so Observer/Sandbox lives earn 0 karma.
static func fresh_achievement_karma(
	gd: GameData,
	mode: String,
	birth_mode: String,
	cheated: bool,
	generation: int,
	is_heir_life: bool,
	fresh_milestones: Dictionary,
	already_credited: Dictionary = {}
) -> Dictionary:
	if mode != MODE_CONTINUE or birth_mode != "thien_dinh" or cheated or fresh_milestones.is_empty():
		return {"karma": 0, "breakdown": {}, "newly_credited": []}
	var fa_cfg: Dictionary = fresh_achievement_config(gd)
	var min_gen: int = maxi(2, int(fa_cfg.get("min_generation", 2)))
	if generation < min_gen and not is_heir_life:
		return {"karma": 0, "breakdown": {}, "newly_credited": []}
	var ms_cfg_v: Variant = fa_cfg.get("milestones", {})
	var ms_cfg: Dictionary = ms_cfg_v as Dictionary if ms_cfg_v is Dictionary else {}
	var cap_per_life: int = int(fa_cfg.get("cap_per_life", 6))
	var climb_max: int = maxi(1, int(fa_cfg.get("na_ht_stage_climb_max", 2)))

	var breakdown: Dictionary = {}
	var newly_credited: Array = []
	var seen_credit: Dictionary = {}
	var total: int = 0

	var _mark_credit := func(ck: String) -> void:
		if ck != "" and not seen_credit.has(ck):
			seen_credit[ck] = true
			newly_credited.append(ck)

	var _award_bucket := func(bucket_key: String, default_pts: int, default_credit: String) -> int:
		if not fresh_milestones.has(bucket_key):
			return 0
		var pts: int = maxi(0, int(ms_cfg.get(bucket_key, default_pts)))
		if pts <= 0:
			return 0
		var raw_v: Variant = fresh_milestones[bucket_key]
		var fresh_keys: Array = []
		if raw_v is Array:
			for raw_k in raw_v as Array:
				var ks: String = str(raw_k).strip_edges()
				if ks != "" and not bool(already_credited.get(ks, false)):
					fresh_keys.append(ks)
		elif raw_v is String:
			var ks: String = (raw_v as String).strip_edges()
			if ks != "" and not bool(already_credited.get(ks, false)):
				fresh_keys.append(ks)
		elif raw_v is bool and bool(raw_v):
			if not bool(already_credited.get(default_credit, false)):
				fresh_keys.append(default_credit)
		if fresh_keys.is_empty():
			return 0
		breakdown[bucket_key] = pts
		for fk in fresh_keys:
			_mark_credit.call(str(fk))
		return pts

	total += int(_award_bucket.call("great_project_patronage", 2, "fresh:great_project_patronage"))
	total += int(_award_bucket.call("major_quest_clear", 1, "fresh:major_quest_clear"))
	total += int(_award_bucket.call("legendary_quest_clear", 2, "fresh:legendary_quest_clear"))

	# Fresh NA/HT small-stage climbs (+1 per fresh climb up to na_ht_stage_climb_max, default 2 -> +1..2).
	if fresh_milestones.has("na_ht_stage_climb"):
		var per_stage: int = maxi(0, int(ms_cfg.get("na_ht_stage_climb", 1)))
		if per_stage > 0:
			var raw_climb: Variant = fresh_milestones["na_ht_stage_climb"]
			var climb_keys: Array = []
			var climb_count: int = 0
			if raw_climb is Array:
				for raw_k in raw_climb as Array:
					var ks: String = str(raw_k).strip_edges()
					if ks != "" and not bool(already_credited.get(ks, false)):
						climb_keys.append(ks)
				climb_count = climb_keys.size()
			elif raw_climb is bool:
				if bool(raw_climb) and not bool(already_credited.get("fresh:na_ht_stage_climb", false)):
					climb_count = 1
					climb_keys.append("fresh:na_ht_stage_climb")
			else:
				var n_climbs: int = maxi(0, int(raw_climb))
				for idx in n_climbs:
					var ck: String = "fresh:na_ht_stage_climb:%d" % (idx + 1)
					if not bool(already_credited.get(ck, false)):
						climb_keys.append(ck)
				climb_count = climb_keys.size()
			var eff_climbs: int = mini(climb_max, climb_count)
			if eff_climbs > 0:
				var climb_pts: int = eff_climbs * per_stage
				breakdown["na_ht_stage_climb"] = climb_pts
				total += climb_pts
				for i in eff_climbs:
					_mark_credit.call(str(climb_keys[i]))

	total += int(_award_bucket.call("ascension_clear", 2, "fresh:ascension_clear"))

	if cap_per_life > 0 and total > cap_per_life:
		total = cap_per_life
	return {"karma": total, "breakdown": breakdown, "newly_credited": newly_credited}


## Formula B: karma cost to succeed as an heir at [param realm_index] (0/1/3/6/10; mortal/negative = 0).
static func heir_cost(gd: GameData, realm_index: int) -> int:
	var table: Array = config(gd).get("heir_cost", [0, 1, 3, 6, 10])
	if table.is_empty():
		return 0
	return int(table[clampi(realm_index, 0, table.size() - 1)])


## Formula B: karma cost of a lineage rebirth into the dead life's sect or clan (3).
static func lineage_cost(gd: GameData) -> int:
	return int(config(gd).get("lineage_cost", 3))


## Formula B: maximum extra destiny perk options purchasable with karma (3).
static func perk_extra_max(gd: GameData) -> int:
	return int(config(gd).get("perk_extra_max", 3))


## Base number of destiny perk options rolled for Fated birth (3, from `character_edges.json`).
static func base_perk_choices(gd: GameData) -> int:
	return int(ProgressionEdges.config(gd).get("player", {}).get("perk_choices", 3))


## Formula B: maximum valid `perk_extra` given available karma, base choice cost (`heir_cost` or
static func max_perk_extra(
	gd: GameData, karma_avail: int, base_cost: int, unheld_perks: int, birth_mode: String
) -> int:
	if birth_mode != "thien_dinh":
		return 0
	var base_opts: int = base_perk_choices(gd)
	var cap_data: int = perk_extra_max(gd)
	var cap_karma: int = karma_avail - base_cost
	var cap_pool: int = maxi(0, unheld_perks - base_opts)
	return maxi(0, mini(mini(cap_data, cap_karma), cap_pool))


## Formula B: validates a karma spend at succession.
static func validate_spend(
	gd: GameData,
	karma: int,
	is_heir: bool,
	r_heir: int,
	lineage: bool,
	perk_extra: int,
	unheld: int,
	birth_mode: String
) -> Dictionary:
	var avail: int = maxi(0, karma)
	var unheld_clamped: int = maxi(0, unheld)
	var base_opts: int = base_perk_choices(gd)
	if is_heir and lineage:
		return {
			"ok": false,
			"reason": "lineage_with_heir",
			"total_cost": 0,
			"base_cost": 0,
			"perk_extra": perk_extra,
			"karma_left": avail,
			"options": 0,
			"max_perk_extra": 0
		}
	if perk_extra < 0:
		return {
			"ok": false,
			"reason": "negative_perk_extra",
			"total_cost": 0,
			"base_cost": 0,
			"perk_extra": perk_extra,
			"karma_left": avail,
			"options": 0,
			"max_perk_extra": 0
		}
	var base_cost: int = heir_cost(gd, r_heir) if is_heir else (lineage_cost(gd) if lineage else 0)
	var allowed_extra: int = max_perk_extra(gd, avail, base_cost, unheld_clamped, birth_mode)
	if base_cost > avail:
		return {
			"ok": false,
			"reason": "insufficient_karma",
			"total_cost": base_cost + perk_extra,
			"base_cost": base_cost,
			"perk_extra": perk_extra,
			"karma_left": avail,
			"options": 0,
			"max_perk_extra": 0,
		}
	if birth_mode != "thien_dinh" and perk_extra > 0:
		return {
			"ok": false,
			"reason": "perk_extra_self_made",
			"total_cost": base_cost + perk_extra,
			"base_cost": base_cost,
			"perk_extra": perk_extra,
			"karma_left": avail,
			"options": unheld_clamped,
			"max_perk_extra": 0,
		}
	if perk_extra > allowed_extra:
		var reason: String = "perk_extra_above_unheld"
		if perk_extra > perk_extra_max(gd):
			reason = "perk_extra_above_max"
		elif base_cost + perk_extra > avail:
			reason = "insufficient_karma"
		return {
			"ok": false,
			"reason": reason,
			"total_cost": base_cost + perk_extra,
			"base_cost": base_cost,
			"perk_extra": perk_extra,
			"karma_left": avail,
			"options": 0,
			"max_perk_extra": allowed_extra,
		}
	var total_cost: int = base_cost + perk_extra
	var options: int = unheld_clamped if birth_mode != "thien_dinh" else mini(unheld_clamped, base_opts + perk_extra)
	return {
		"ok": true,
		"reason": "",
		"total_cost": total_cost,
		"base_cost": base_cost,
		"perk_extra": perk_extra,
		"karma_left": avail - total_cost,
		"options": options,
		"max_perk_extra": allowed_extra,
	}


## Edge Cases (AC-CK-11): resolves whether a paid lineage rebirth survived the rebirth gap.
static func resolve_lineage_survival(
	gd: GameData, karma_after_spend: int, lineage_kind: String, lineage_alive: bool, fallback_region_id: String
) -> Dictionary:
	if lineage_kind == "" or lineage_alive:
		return {
			"refunded": false,
			"refund_amount": 0,
			"karma": karma_after_spend,
			"fallback_origin": "",
			"fallback_region_id": ""
		}
	var refund: int = lineage_cost(gd)
	return {
		"refunded": true,
		"refund_amount": refund,
		"karma": karma_after_spend + refund,
		"fallback_origin": "tan_tu",
		"fallback_region_id": fallback_region_id
	}


## Formula C: years the world advances before a reborn enters (`start_age(origin)`, 16).
static func rebirth_years(gd: GameData, origin_id: String = "") -> int:
	var orig: Dictionary = gd.origin(origin_id) if origin_id != "" else {}
	if orig.has("start_age"):
		return int(roundf(float(orig.start_age)))
	var start_cfg: Dictionary = gd.attributes().get("start", {})
	if start_cfg.has("age"):
		return int(roundf(float(start_cfg.age)))
	var spy: int = maxi(1, int(gd.cultivation_rules().get("seasons_per_year", 4)))
	return int(roundf(float(config(gd).get("rebirth_seasons_default", 64)) / float(spy)))


## Formula C: seasons the world ticks before a reborn enters (`4 * rebirth_years` = 64; AC-CK-06).
static func rebirth_seasons(gd: GameData, origin_id: String = "") -> int:
	var spy: int = maxi(1, int(gd.cultivation_rules().get("seasons_per_year", 4)))
	return rebirth_years(gd, origin_id) * spy


## Formula C: maximum past-life recognition events a reborn's life may draw (2; AC-CK-22).
static func recognition_max(gd: GameData) -> int:
	return int(config(gd).get("recognition_max", 2))


## Rule 5 (AC-CK-07): starting talisman grants for a successor.
static func successor_starting_talismans(gd: GameData, is_heir: bool) -> Array:
	if is_heir:
		return []
	return Array(ProgressionEdges.config(gd).get("player", {}).get("starting_items", [])).duplicate(true)


## Rule 5 (AC-CK-07): every successor (heir or reborn) receives the protagonist's edge.
static func successor_gets_edge() -> bool:
	return true


## Rule 5: an heir keeps the dead life's birth mode; a reborn chooses it as at a new game.
static func successor_birth_mode(dead_birth_mode: String, is_heir: bool, chosen_birth_mode: String = "") -> String:
	if is_heir:
		return dead_birth_mode if dead_birth_mode != "" else "thien_dinh"
	return chosen_birth_mode if chosen_birth_mode != "" else "thien_dinh"


## Perk definitions from `character_edges.json` not already held by the successor.
static func unheld_perks(gd: GameData, held_perks: Array) -> Array:
	var held: Dictionary = {}
	for pid in held_perks:
		held[str(pid)] = true
	var out: Array = []
	for p in ProgressionEdges.perks(gd):
		if not held.has(str(p.get("id", ""))):
			out.append(p)
	return out


## Rule 5 (AC-CK-07, AC-CK-17): rolls unheld destiny perk ids for a successor using [param rng].
static func roll_successor_perks(
	gd: GameData, rng: RandomNumberGenerator, held_perks: Array, extra: int = 0, birth_mode: String = "thien_dinh"
) -> Array:
	var pool: Array = unheld_perks(gd, held_perks)
	if pool.is_empty():
		return []
	if birth_mode != "thien_dinh":
		return pool.map(func(p): return str(p.id))
	var capped_extra: int = clampi(extra, 0, perk_extra_max(gd))
	var count: int = mini(pool.size(), base_perk_choices(gd) + capped_extra)
	return RngUtils.shuffled(rng, pool).slice(0, count).map(func(p): return str(p.id))


## Rule 4 (AC-CK-04, AC-CK-20): builds the list of eligible heir candidates (living children and
static func heir_candidates(
	gd: GameData, db: WorldDB, dead_id: String, known_killer_id: String, karma: int, pre_death_disciples: Array = []
) -> Array:
	if db == null or dead_id == "":
		return []
	var is_child: Dictionary = {}
	for cid in db.children_of(dead_id):
		is_child[str(cid)] = true
	var is_disciple: Dictionary = {}
	for did in pre_death_disciples:
		var ds: String = str(did)
		if ds != "":
			is_disciple[ds] = true
	for p in db.living():
		if str(p.get("master_id", "")) == dead_id:
			is_disciple[str(p.id)] = true
	for rec in db.ties_of(dead_id):
		var pin: Dictionary = rec.get("pin", {})
		if str(pin.get("su_do", "")) == dead_id:
			var other: String = str(rec.b) if str(rec.a) == dead_id else str(rec.a)
			if other != "":
				is_disciple[other] = true
	var all_ids: Dictionary = {}
	for cid in is_child:
		all_ids[cid] = true
	for did in is_disciple:
		all_ids[did] = true
	var out: Array = []
	for raw_id in all_ids:
		var hid: String = str(raw_id)
		if hid == "" or hid == dead_id:
			continue
		if known_killer_id != "" and hid == known_killer_id:
			continue
		var rec: Dictionary = db.peek_record("people", hid)
		if rec.is_empty() or not bool(rec.get("alive", false)) or bool(rec.get("is_beast", false)):
			continue
		var r_idx: int = int(rec.get("realm_index", 0))
		var stg: int = int(rec.get("stage", 0))
		var cost: int = heir_cost(gd, r_idx)
		var affordable: bool = cost <= karma
		var rel: String = (
			"child & disciple"
			if (is_child.has(hid) and is_disciple.has(hid))
			else ("child" if is_child.has(hid) else "disciple")
		)
		var sect_id: String = str(rec.get("sect_id", ""))
		var place_id: String = str(rec.get("location_id", ""))
		var notable_ties: Array = []
		for t in db.ties_of(hid):
			var other_id: String = str(t.b) if str(t.a) == hid else str(t.a)
			var other_rec: Dictionary = db.peek_record("people", other_id)
			if not other_rec.is_empty() and bool(other_rec.get("alive", false)):
				var pin: Dictionary = t.get("pin", {})
				if not pin.is_empty():
					notable_ties.append(
						{"id": other_id, "name": str(other_rec.get("name", other_id)), "kinds": pin.keys()}
					)
		var heir_perks: Array = Array(rec.get("perks", [])).duplicate(true)
		var heir_unheld: int = unheld_perks(gd, heir_perks).size() if gd != null else 0
		var heir_traits: Array = _heir_traits_list(rec)
		var heir_linh_can: Dictionary = _heir_linh_can_dto(gd, rec)
		var heir_thien_phu: Dictionary = _heir_thien_phu_dto(rec)
		var heir_top_talents: Array = _heir_top_talents(heir_thien_phu)
		var heir_perk_labels: Dictionary = _heir_perk_labels(gd, heir_perks)
		(
			out
			. append(
				{
					"id": hid,
					"name": str(rec.get("name", hid)),
					"relation": rel,
					"realm_index": r_idx,
					"realm_label": _gd_realm_label(gd, r_idx, stg),
					"age": float(rec.get("age", 16.0)),
					"sect_id": sect_id,
					"sect_name": str(db.get_record("sects", sect_id).get("name", "")) if sect_id != "" else "",
					"place_id": place_id,
					"place_name": str(db.get_record("places", place_id).get("name", "")) if place_id != "" else "",
					"cost": cost,
					"affordable": affordable,
					"greyed": not affordable,
					"linh_can": heir_linh_can,
					"thien_phu": heir_thien_phu,
					"top_talents": heir_top_talents,
					"perks": heir_perks,
					"perk_labels": heir_perk_labels,
					"unheld_perks": heir_unheld,
					"traits": heir_traits,
					"notable_ties": notable_ties,
				}
			)
		)
	out.sort_custom(
		func(a, b):
			if int(a.cost) != int(b.cost):
				return int(a.cost) < int(b.cost)
			return str(a.id) < str(b.id)
	)
	return out


static func _gd_realm_label(gd: GameData, realm_idx: int, stage: int) -> String:
	if gd == null or gd.realms().is_empty():
		return "Realm %d" % realm_idx
	return gd.realm_label(realm_idx, stage)


static func _heir_linh_can_dto(gd: GameData, rec: Dictionary) -> Dictionary:
	var raw_lc: Variant = rec.get("linh_can", null)
	if not (raw_lc is Dictionary) or (raw_lc as Dictionary).is_empty():
		return {"elements": {}, "variants": {}, "grade": "", "label": "", "base_count": 0, "strongest": ""}
	var lc: LinhCan = LinhCan.from_dict(raw_lc as Dictionary)
	var elems_out: Dictionary = {}
	for raw_e in lc.elements.keys():
		var eid: String = str(raw_e)
		elems_out[eid] = lc.purity(eid)
	var vars_out: Dictionary = {}
	for raw_v in lc.variants.keys():
		var vid: String = str(raw_v)
		vars_out[vid] = lc.purity(vid)
	var grade_s: String = ""
	var label_s: String = ""
	if not lc.elements.is_empty():
		if gd != null and not gd.elements_file().is_empty():
			grade_s = lc.tier_name(gd)
			label_s = lc.describe(gd)
		else:
			const FALLBACK_TIERS := {1: "Heavenly root", 2: "Dual root", 3: "Triple root", 4: "Quad root", 5: "Five-element root"}
			grade_s = str(FALLBACK_TIERS.get(lc.base_count(), "Mortal"))
	return {
		"elements": elems_out,
		"variants": vars_out,
		"grade": grade_s,
		"label": label_s,
		"base_count": lc.base_count(),
		"strongest": lc.strongest_element(),
	}


static func _heir_thien_phu_dto(rec: Dictionary) -> Dictionary:
	var raw_tp: Variant = rec.get("thien_phu", null)
	var out: Dictionary = {}
	if raw_tp is Dictionary:
		for k in (raw_tp as Dictionary).keys():
			out[str(k)] = int((raw_tp as Dictionary)[k])
	return out


static func _heir_top_talents(tp: Dictionary) -> Array:
	if tp.is_empty():
		return []
	const CANONICAL_ORDER := ["ngo_tinh", "can_cot", "than_hon", "khi_van", "dao_tam", "mi_luc"]
	var rows: Array = []
	for k in tp.keys():
		var ks: String = str(k)
		var ord_idx: int = CANONICAL_ORDER.find(ks)
		rows.append({"id": ks, "value": int(tp[k]), "_ord": ord_idx if ord_idx >= 0 else 99})
	rows.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			if int(a["value"]) != int(b["value"]):
				return int(a["value"]) > int(b["value"])
			return int(a["_ord"]) < int(b["_ord"])
	)
	var out: Array = []
	for r in rows.slice(0, 3):
		out.append({"id": str(r["id"]), "value": int(r["value"])})
	return out


static func _heir_traits_list(rec: Dictionary) -> Array:
	var out: Array = []
	var seen: Dictionary = {}
	for raw_t in Array(rec.get("traits", [])):
		var ts: String = str(raw_t).strip_edges()
		if ts != "" and not seen.has(ts):
			seen[ts] = true
			out.append(ts)
	var raw_nt: Variant = rec.get("npc_traits", null)
	if raw_nt is Dictionary:
		var nt: Dictionary = raw_nt as Dictionary
		for raw_p in Array(nt.get("personality", [])):
			var ps: String = str(raw_p).strip_edges()
			if ps != "" and not seen.has(ps):
				seen[ps] = true
				out.append(ps)
		var calling_s: String = str(nt.get("calling", "")).strip_edges()
		if calling_s != "" and not seen.has(calling_s):
			seen[calling_s] = true
			out.append(calling_s)
		for raw_f in Array(nt.get("fate", [])):
			var fs: String = str(raw_f).strip_edges()
			if fs != "" and not seen.has(fs):
				seen[fs] = true
				out.append(fs)
	return out


static func _heir_perk_labels(gd: GameData, perk_ids: Array) -> Dictionary:
	var out: Dictionary = {}
	if gd == null or perk_ids.is_empty():
		return out
	for raw_pid in perk_ids:
		var pid: String = str(raw_pid).strip_edges()
		if pid == "":
			continue
		var pdef: Dictionary = ProgressionEdges.perk(gd, pid)
		if not pdef.is_empty():
			out[pid] = str(pdef.get("name", pid))
	return out
