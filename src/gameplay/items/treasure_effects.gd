class_name TreasureEffects
extends RefCounted
## Using rare treasures (items_treasures.json). Linh Căn Quả grows a new base element, or
## raises the weakest one when all five are owned; a new element lets the derived variants it
## makes eligible roll once. Design: design/gdd/linh-can.md rule 13, Formulas F.
## Dao Comprehension Slips (`dao_slip`, `dao_glimpse_slip`) focus a realm's Dao Glimpse onto
## their attuned Way or grant Dao Resonance (`+1` Đạo Đồ point once per Way, then budgeted tu vi
## and tâm ma relief) when the Way is already held.
##
## Usage:
## [codeblock]
## var r: Dictionary = TreasureEffects.use(player, gd, db, rng, item_id)   # {ok, message, changes}
## [/codeblock]

const _EventStore := preload("res://src/gameplay/events/event_store.gd")
const DAO_SLIP_RESONANCE_PREFIX := "dao_slip_res:"
const DAO_SLIP_REPEAT_TU_VI_FRAC := 0.15
const DAO_SLIP_REPEAT_TAM_MA_DELTA := -5.0


static func _consume_one_treasure(db: WorldDB, item_id: String, item: Dictionary) -> void:
	var q: int = int(item.get("qty", 1))
	if q > 1:
		item["qty"] = q - 1
		db.put("items", item)
	else:
		db.remove("items", item_id)


## Uses one treasure from the player's possessions. Returns {ok, message, changes}. A refused
## treasure is kept.
static func use(c: Character, gd: GameData, db: WorldDB, rng: Variant, item_id: String, element: String = "") -> Dictionary:
	var item: Dictionary = db.get_record("items", item_id)
	if item.is_empty() or str(item.get("owner_id", "")) != c.id or str(item.get("kind", "")) != "treasure":
		return {"ok": false, "message": "You have no treasure %s." % item_id, "changes": []}
	if bool(item.get("reserved", false)) or bool(item.get("consigned", false)) or item.get("destroyed_year", null) != null:
		return {"ok": false, "message": "%s is currently unavailable." % str(item.get("name", item_id)), "changes": []}
	var def: Dictionary = gd.treasure(str(item.template))
	var fx: Dictionary = def.get("effect", {})
	var msg: String = ""
	var changes: Array = []
	match str(fx.get("type", "")):
		"add_element":
			var missing: Array = gd.element_cycle().filter(func(e): return not c.linh_can.elements.has(e))
			if not missing.is_empty() and not missing.has(element):
				return {"ok": false, "needs_element": true, "options": missing, "message": "", "changes": []}
			var r: Dictionary = apply_fruit(c, gd, rng, fx, element)
			if not r.ok:
				return {"ok": false, "message": "%s can do nothing for a root already perfect." % item.name, "changes": []}
			msg = r.message
			changes = r.changes
		"unseal_item":
			return {"ok": true, "message": "", "changes": [], "unseal_item": item_id}
		"dao_glimpse_slip":
			return _use_dao_slip(c, gd, db, item_id, item)
		_:
			return {"ok": false, "message": "%s has no use yet." % item.name, "changes": []}
	_consume_one_treasure(db, item_id, item)
	return {"ok": true, "message": "You consume %s. %s" % [item.name, msg], "changes": changes}


## Evaluates and applies a Way-attuned Dao Comprehension Slip (`dao_slip`).
## - Already holds `way_id`: consumes slip for Dao Resonance (`+1` Đạo Đồ point once per Way
##   tracked via persistent `EventStore` flag `dao_slip_res:<way_id>`, else `0.15 * stage_cost`
##   tu vi and `-5` tâm ma).
## - Does not hold `way_id` and eligible to glimpse: returns a `dao_glimpse_slip` handoff so
##   [GameSession] opens `pending_way_glimpse` with `way_id` pinned as Card #1 and consumes the slip.
## - Otherwise (Qi Refining, realm glimpse spent, Way cap reached, or unmet requirement): refuses
##   cleanly and keeps the slip.
static func _use_dao_slip(c: Character, gd: GameData, db: WorldDB, item_id: String, item: Dictionary) -> Dictionary:
	var item_name: String = str(item.get("name", "Đạo Giản"))
	var way_id: String = str(item.get("way_id", "")).strip_edges()
	var w: Dictionary = {}
	if way_id != "":
		if gd == null or gd.registry == null or not gd.registry.has_file(DaoWay.DATA_FILE):
			return {"ok": false, "reason": "unknown_way", "message": "%s bears an unreadable Dao inscription." % item_name, "changes": []}
		w = DaoWay.way(gd, way_id)
		if w.is_empty():
			return {"ok": false, "reason": "unknown_way", "message": "%s bears an unreadable Dao inscription." % item_name, "changes": []}
	var way_name: String = str(w.get("name", way_id)) if way_id != "" else "The Way"

	if way_id != "" and c.ways_unlocked.has(way_id):
		var flag_key: String = DAO_SLIP_RESONANCE_PREFIX + way_id
		var already_resonated: bool = _EventStore.has_flag(db, c.id, flag_key, 0)
		_consume_one_treasure(db, item_id, item)
		if not already_resonated:
			c.tree_points += 1
			_EventStore.set_flag(db, c.id, flag_key, -1, true)
			return {
				"ok": true,
				"dao_slip_mode": "resonance_first",
				"way_id": way_id,
				"tree_points": 1,
				"message": "You study %s and resonate with %s (+1 Đạo Đồ point)." % [item_name, way_name],
				"changes": [{"what": "tree_point", "id": way_id, "delta": 1}],
			}
		var slip_fx: Dictionary = {}
		if gd != null and gd.registry != null and gd.registry.has_file("items_treasures"):
			slip_fx = gd.treasure(str(item.get("template", "dao_slip"))).get("effect", {})
		var repeat_tu_vi_frac: float = float(slip_fx.get("repeat_tu_vi_frac", DAO_SLIP_REPEAT_TU_VI_FRAC))
		var repeat_tam_ma_delta: float = float(slip_fx.get("repeat_tam_ma_delta", DAO_SLIP_REPEAT_TAM_MA_DELTA))
		var tv_gain: float = repeat_tu_vi_frac * CultivationRules.stage_cost(c, gd)
		var tv_res: Dictionary = CultivationRules.add_tu_vi(c, gd, tv_gain)
		var before_tm: float = c.tam_ma
		CharacterRules.add_tam_ma(c, gd, null, repeat_tam_ma_delta)
		var tm_delta: float = c.tam_ma - before_tm
		var tm_note: String = ", tâm ma %.0f" % tm_delta if tm_delta < -0.05 else ""
		return {
			"ok": true,
			"dao_slip_mode": "resonance_repeat",
			"way_id": way_id,
			"tu_vi": tv_gain,
			"tu_vi_res": tv_res,
			"tam_ma_delta": tm_delta,
			"message": "You revisit %s to deepen your grasp of %s (tu vi +%.0f%s)." % [item_name, way_name, tv_gain, tm_note],
			"changes": [{"what": "tu_vi", "id": way_id, "delta": tv_gain}],
		}

	var min_realm: int = DaoWay.glimpse_realm_min(gd)
	if c.realm_index < min_realm:
		var realm_lbl: String = str(gd.realm(c.realm_index).get("name", "Qi Refining"))
		var req_lbl: String = str(gd.realm(min_realm).get("name", "Foundation Establishment"))
		return {
			"ok": false,
			"reason": "realm_too_low",
			"message": "You cannot yet comprehend %s at %s; reach %s first." % [item_name, realm_lbl, req_lbl],
			"changes": [],
		}
	var way_cap: int = DaoWay.max_ways(c, gd)
	if c.ways_unlocked.size() >= way_cap:
		return {
			"ok": false,
			"reason": "way_cap_reached",
			"message": "You have already attained your maximum of %d Ways; %s cannot open another." % [way_cap, item_name],
			"changes": [],
		}
	var slot_key: String = DaoWay.glimpse_slot_key(c, gd)
	if slot_key == "":
		return {
			"ok": false,
			"reason": "glimpse_already_used",
			"message": "Your Dao Glimpse (Ngộ Đạo) for this realm is already spent; keep %s for your next realm." % item_name,
			"changes": [],
		}
	if way_id != "":
		if not DaoWay.meets_requirement(c, gd, w):
			return {
				"ok": false,
				"reason": "requirement_unmet",
				"message": "You do not yet meet the root or technique requirement for %s; keep %s until you qualify." % [way_name, item_name],
				"changes": [],
			}
	else:
		if DaoWay.eligible_ways(c, gd).is_empty():
			return {
				"ok": false,
				"reason": "no_eligible_ways",
				"message": "No eligible Ways remain to glimpse with %s." % item_name,
				"changes": [],
			}

	return {
		"ok": true,
		"message": "",
		"changes": [],
		"dao_glimpse_slip": {
			"item_id": item_id,
			"item_name": item_name,
			"way_id": way_id,
			"slot_key": slot_key,
		},
	}


## What each pick would do (linh-can.md UI): tier, n_eff, curve factor, pair bonus and the
## derived variants it would make eligible. The added purity stays a roll, 20-35.
static func preview_lines(c: Character, gd: GameData, options: Array, item_id: String) -> Array:
	var lc: LinhCan = c.linh_can
	var pair: int = int(gd.attributes().linh_can.pair_bonus_pct)
	var before: float = CultivationRules.curve_factor(c, gd)
	var groups: Array = gd.realm(c.realm_index).get("stage_curve_groups", [])
	var group: String = str(groups[clampi(c.stage, 0, groups.size() - 1)]) if not groups.is_empty() else ""
	var curve_tbl: Dictionary = gd.attributes().get("element_count_curve", {})
	var lines: Array = ["Choose the element this fruit grows (purity 20-35): use %s <element>" % item_id]
	for e in options:
		var next: LinhCan = LinhCan.from_dict(lc.to_dict())
		next.add_element(str(e), int(gd.attributes().linh_can.purity_mean))
		var after: float = float(curve_tbl.get(str(next.n_eff(gd)), {}).get(group, 1.0)) if group != "" else 1.0
		var eligible: Array = []
		for def in gd.variant_defs():
			var id: String = str(def.id)
			if not next.rolled.has(id) and not next.declined.has(id) and next.requirement_met(gd, id):
				eligible.append(gd.element_label(id))
		lines.append("  %-5s %s: %s -> %s, row %d -> %d, speed x%.2f -> x%.2f, pairs +%d%% -> +%d%%%s" % [e, gd.element_label(str(e)), lc.tier_name(gd), next.tier_name(gd), lc.n_eff(gd), next.n_eff(gd), before, after, pair * lc.generating_pairs(gd).size(), pair * next.generating_pairs(gd).size(), (", may form " + ", ".join(eligible)) if not eligible.is_empty() else ""])
	return lines


## Applies a Linh Căn Quả to [param c]. Draw order (Formulas F): element (an NPC's only; the
## player picks), purity, then one per newly eligible derived variant. With
## all five owned the weakest gains the raise past 100 too (rule 13, rule 8a), no draws; never refused.
## Returns {ok, message, changes}, where changes are {what, id, from, to} for the World Database.
static func apply_fruit(c: Character, gd: GameData, rng: Variant, fx: Dictionary, named: String = "") -> Dictionary:
	var lc: LinhCan = c.linh_can
	var missing: Array = gd.element_cycle().filter(func(e): return not lc.elements.has(e))
	if missing.is_empty():
		var target: String = lc.weakest_element(gd)
		var before: float = lc.purity(target)
		lc.raise_purity(gd, target, float(fx.raise), -1.0)
		return {"ok": true, "message": "Your %s root deepens: %s -> %s." % [gd.element_label(target), LinhCan.fmt(before), LinhCan.fmt(lc.purity(target))],
			"changes": [{"what": "purity", "id": target, "from": before, "to": lc.purity(target)}]}
	var elem: String = named if missing.has(named) else str(missing[mini(int(floorf(rng.randf() * float(missing.size()))), missing.size() - 1)])
	var lo: int = int(fx.purity[0])
	var span: int = maxi(1, int(fx.purity[1]) - lo + 1)
	var p: int = lo + mini(int(floorf(rng.randf() * float(span))), span - 1)
	lc.add_element(elem, p)
	var changes: Array = [{"what": "element", "id": elem, "from": 0, "to": lc.purity(elem)}]
	var msg: String = "A new spiritual root grows: %s %s. You are now %s." % [gd.element_label(elem), LinhCan.fmt(lc.purity(elem)), lc.tier_name(gd)]
	var formed: Array = lc.roll_newly_eligible(gd, rng)
	msg += variants_text(gd, lc, formed)
	for id in formed:
		changes.append({"what": "variant", "id": id, "from": 0, "to": lc.purity(id)})
	return {"ok": true, "message": msg, "changes": changes}


## " A variant root forms: X 47!" for the ids given, or "".
static func variants_text(gd: GameData, lc: LinhCan, ids: Array) -> String:
	if ids.is_empty():
		return ""
	return " A variant root forms: %s!" % ", ".join(ids.map(func(b): return "%s %s" % [gd.element_label(b), LinhCan.fmt(lc.purity(b))]))
