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


static func _fail(msg: String, reason: String = "") -> Dictionary:
	var r := {"ok": false, "message": msg, "changes": []}
	if reason != "":
		r["reason"] = reason
	return r


static func _consume_one_treasure(db: WorldDB, item_id: String, item: Dictionary) -> void:
	var q: int = int(item.get("qty", 1))
	if q > 1:
		item["qty"] = q - 1
		db.put("items", item)
	else:
		db.remove("items", item_id)


## Uses one treasure from the player's possessions. Returns {ok, message, changes} (and optional
## `tu_vi`, `needs_element`, `preview_kind`, `preview_fx`). A refused treasure is kept.
## Optional [param ctx] may pass `{"abs_season": int}` for timed buffs (`craft_catalyst`).
static func use(
	c: Character,
	gd: GameData,
	db: WorldDB,
	rng: Variant,
	item_id: String,
	element: String = "",
	ctx: Dictionary = {}
) -> Dictionary:
	var item: Dictionary = db.get_record("items", item_id)
	if item.is_empty() or str(item.get("owner_id", "")) != c.id or str(item.get("kind", "")) != "treasure":
		return _fail("You have no treasure %s." % item_id)
	if (
		bool(item.get("reserved", false))
		or bool(item.get("consigned", false))
		or item.get("destroyed_year", null) != null
	):
		return _fail("%s is currently unavailable." % str(item.get("name", item_id)))
	var tpl_id: String = str(item.get("template", ""))
	var fx: Dictionary = gd.treasure(tpl_id).get("effect", {})
	var max_uses: int = int(fx.get("max_uses", 0))
	if max_uses > 0 and int(c.pill_uses.get(tpl_id, 0)) >= max_uses:
		return _fail(
			"Your body can no longer absorb %s (limit %d per life)." % [str(item.get("name", tpl_id)), max_uses],
			"max_uses_reached"
		)
	var msg: String = ""
	var changes: Array = []
	var extra: Dictionary = {}
	match str(fx.get("type", "")):
		"add_element":
			var missing: Array = gd.element_cycle().filter(func(e): return not c.linh_can.elements.has(e))
			if not missing.is_empty() and not missing.has(element):
				return {"ok": false, "needs_element": true, "options": missing, "message": "", "changes": []}
			var r: Dictionary = apply_fruit(c, gd, rng, fx, element)
			if not r.ok:
				return _fail("%s can do nothing for a root already perfect." % item.name)
			msg = r.message
			changes = r.changes
		"unseal_item":
			return {"ok": true, "message": "", "changes": [], "unseal_item": item_id}
		"dao_glimpse_slip":
			return _use_dao_slip(c, gd, db, item_id, item)
		"variant_catalyst":
			var vr: Dictionary = _apply_variant_catalyst(c, gd, rng, item, fx)
			if not vr.ok:
				return vr
			msg = str(vr.message)
			changes = Array(vr.get("changes", []))
		"targeted_purity":
			var tpr: Dictionary = _apply_targeted_purity(c, gd, item, fx, element)
			if not tpr.ok:
				return tpr
			msg = str(tpr.message)
			changes = Array(tpr.get("changes", []))
		"cleanse_tolerance":
			var ctr: Dictionary = _apply_cleanse_tolerance(c, gd, item, fx)
			if not ctr.ok:
				return ctr
			msg = str(ctr.message)
			changes = Array(ctr.get("changes", []))
		"dao_tea":
			var dtr: Dictionary = _apply_dao_tea(c, gd, item, fx)
			if not dtr.ok:
				return dtr
			msg = str(dtr.message)
			changes = Array(dtr.get("changes", []))
			if float(dtr.get("tu_vi", 0.0)) > 0.0:
				extra["tu_vi"] = float(dtr["tu_vi"])
		"abode_vein_core":
			var avr: Dictionary = _apply_abode_vein_core(c, gd, db, item, fx, element)
			if not avr.ok:
				return avr
			msg = str(avr.message)
			changes = Array(avr.get("changes", []))
		"soul_longevity":
			var slr: Dictionary = _apply_soul_longevity(c, gd, item, fx)
			if not slr.ok:
				return slr
			msg = str(slr.message)
			changes = Array(slr.get("changes", []))
		"craft_catalyst":
			var ccr: Dictionary = _apply_craft_catalyst(c, gd, item, fx, ctx)
			if not ccr.ok:
				return ccr
			msg = str(ccr.message)
			changes = Array(ccr.get("changes", []))
		_:
			return _fail("%s has no use yet." % item.name)
	if max_uses > 0:
		c.pill_uses[tpl_id] = int(c.pill_uses.get(tpl_id, 0)) + 1
	_consume_one_treasure(db, item_id, item)
	var out := {"ok": true, "message": "You consume %s. %s" % [item.name, msg], "changes": changes}
	for k in extra:
		out[k] = extra[k]
	return out


static func _use_dao_slip(c: Character, gd: GameData, db: WorldDB, item_id: String, item: Dictionary) -> Dictionary:
	var item_name: String = str(item.get("name", "Đạo Giản"))
	var way_id: String = str(item.get("way_id", "")).strip_edges()
	var w: Dictionary = {}
	if way_id != "":
		if gd == null or gd.registry == null or not gd.registry.has_file(DaoWay.DATA_FILE):
			return _fail("%s bears an unreadable Dao inscription." % item_name, "unknown_way")
		w = DaoWay.way(gd, way_id)
		if w.is_empty():
			return _fail("%s bears an unreadable Dao inscription." % item_name, "unknown_way")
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
				"changes": [{"what": "tree_point", "id": way_id, "delta": 1}]
			}
		var slip_fx: Dictionary = (
			gd.treasure(str(item.get("template", "dao_slip"))).get("effect", {})
			if (gd != null and gd.registry != null and gd.registry.has_file("items_treasures"))
			else {}
		)
		var tv_gain: float = (
			float(slip_fx.get("repeat_tu_vi_frac", DAO_SLIP_REPEAT_TU_VI_FRAC)) * CultivationRules.stage_cost(c, gd)
		)
		var tv_res: Dictionary = CultivationRules.add_tu_vi(c, gd, tv_gain)
		var before_tm: float = c.tam_ma
		CharacterRules.add_tam_ma(c, gd, null, float(slip_fx.get("repeat_tam_ma_delta", DAO_SLIP_REPEAT_TAM_MA_DELTA)))
		var tm_delta: float = c.tam_ma - before_tm
		var tm_note: String = ", tâm ma %.0f" % tm_delta if tm_delta < -0.05 else ""
		return {
			"ok": true,
			"dao_slip_mode": "resonance_repeat",
			"way_id": way_id,
			"tu_vi": tv_gain,
			"tu_vi_res": tv_res,
			"tam_ma_delta": tm_delta,
			"message":
			"You revisit %s to deepen your grasp of %s (tu vi +%.0f%s)." % [item_name, way_name, tv_gain, tm_note],
			"changes": [{"what": "tu_vi", "id": way_id, "delta": tv_gain}]
		}

	var min_realm: int = DaoWay.glimpse_realm_min(gd)
	if c.realm_index < min_realm:
		return _fail(
			(
				"You cannot yet comprehend %s at %s; reach %s first."
				% [
					item_name,
					str(gd.realm(c.realm_index).get("name", "Qi Refining")),
					str(gd.realm(min_realm).get("name", "Foundation Establishment"))
				]
			),
			"realm_too_low"
		)
	var way_cap: int = DaoWay.max_ways(c, gd)
	if c.ways_unlocked.size() >= way_cap:
		return _fail(
			"You have already attained your maximum of %d Ways; %s cannot open another." % [way_cap, item_name],
			"way_cap_reached"
		)
	var slot_key: String = DaoWay.glimpse_slot_key(c, gd)
	if slot_key == "":
		return _fail(
			"Your Dao Glimpse (Ngộ Đạo) for this realm is already spent; keep %s for your next realm." % item_name,
			"glimpse_already_used"
		)
	if way_id != "":
		if not DaoWay.meets_requirement(c, gd, w):
			return _fail(
				(
					"You do not yet meet the root or technique requirement for %s; keep %s until you qualify."
					% [way_name, item_name]
				),
				"requirement_unmet"
			)
	elif DaoWay.eligible_ways(c, gd).is_empty():
		return _fail("No eligible Ways remain to glimpse with %s." % item_name, "no_eligible_ways")
	return {
		"ok": true,
		"message": "",
		"changes": [],
		"dao_glimpse_slip": {"item_id": item_id, "item_name": item_name, "way_id": way_id, "slot_key": slot_key}
	}


## What each pick would do (linh-can.md UI): supports `"add_element"` (Linh Căn Quả default),
## `"targeted_purity"` (choosing an owned root to refine), and `"abode_vein_core"` (choosing
## which base element vein to anchor at the player's cave abode).
static func preview_lines(
	c: Character,
	gd: GameData,
	options: Array,
	item_id: String,
	preview_kind: String = "add_element",
	preview_fx: Dictionary = {}
) -> Array:
	var lc: LinhCan = c.linh_can
	if preview_kind == "targeted_purity":
		var raise_amt: float = float(preview_fx.get("raise", 12.0))
		var cap_v: float = float(preview_fx.get("cap", 100.0))
		var cap_note: String = "uncapped" if cap_v < 0.0 else ("cap %d" % int(roundf(cap_v)))
		var tp_lines: Array = [
			"Choose the root to refine (+%d purity, %s): use %s <element>" % [int(roundf(raise_amt)), cap_note, item_id]
		]
		for e in options:
			var es: String = str(e)
			var cur_p: float = lc.purity(es)
			var gain_p: float = raise_amt if cap_v < 0.0 else clampf(cap_v - cur_p, 0.0, raise_amt)
			tp_lines.append(
				"  %-5s %s: purity %s -> %s"
				% [es, gd.element_label(es), LinhCan.fmt(cur_p), LinhCan.fmt(cur_p + gain_p)]
			)
		return tp_lines
	if preview_kind == "abode_vein_core":
		var d_val: float = float(preview_fx.get("density", 0.25))
		var p_amt: float = float(preview_fx.get("push_amount", 20.0))
		var av_lines: Array = [
			"Choose the spirit-vein element to anchor at your abode (+%.2f density, +%.0f share): use %s <element>"
			% [d_val, p_amt, item_id]
		]
		for e in options:
			var es: String = str(e)
			av_lines.append(
				"  %-5s %s: +%.2f density, +%.0f %s vein share"
				% [es, gd.element_label(es), d_val, p_amt, gd.element_label(es)]
			)
		return av_lines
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
		lines.append(
			(
				"  %-5s %s: %s -> %s, row %d -> %d, speed x%.2f -> x%.2f, pairs +%d%% -> +%d%%%s"
				% [
					e,
					gd.element_label(str(e)),
					lc.tier_name(gd),
					next.tier_name(gd),
					lc.n_eff(gd),
					next.n_eff(gd),
					before,
					after,
					pair * lc.generating_pairs(gd).size(),
					pair * next.generating_pairs(gd).size(),
					(", may form " + ", ".join(eligible)) if not eligible.is_empty() else ""
				]
			)
		)
	return lines


static func _apply_variant_catalyst(
	c: Character, gd: GameData, rng: Variant, item: Dictionary, fx: Dictionary
) -> Dictionary:
	var item_name: String = str(item.get("name", ""))
	var vid: String = str(fx.get("variant", ""))
	var vdef: Dictionary = gd.variant(vid)
	if vid == "" or vdef.is_empty():
		return _fail("%s carries an unknown variant essence." % item_name, "unknown_variant")
	var lc: LinhCan = c.linh_can
	var is_innate: bool = str(vdef.get("origin", "")) == "innate"
	var raise_amt: float = float(fx.get("raise", 10.0))
	if lc.variants.has(vid):
		if is_innate:
			var before_v: float = lc.purity(vid)
			if before_v >= 100.0:
				return _fail(
					"%s can do nothing: your %s variant root is already at full purity."
					% [item_name, gd.element_label(vid)],
					"already_max"
				)
			var gain_v: float = clampf(100.0 - before_v, 0.0, raise_amt)
			lc.variants[vid] = float(lc.variants[vid]) + gain_v
			lc.recompute_derived(gd)
			return {
				"ok": true,
				"message":
				"Your %s variant root deepens: %s -> %s."
				% [gd.element_label(vid), LinhCan.fmt(before_v), LinhCan.fmt(lc.purity(vid))],
				"changes": [{"what": "variant_purity", "id": vid, "from": before_v, "to": lc.purity(vid)}]
			}
		var weakest_p: String = ""
		for raw_req in Array(vdef.get("requires", [])):
			var re: String = str(raw_req)
			if lc.elements.has(re) and (weakest_p == "" or lc.purity(re) < lc.purity(weakest_p)):
				weakest_p = re
		if weakest_p == "":
			return _fail("%s finds no parent root to temper." % item_name, "requirement_unmet")
		var before_p: float = lc.purity(weakest_p)
		lc.raise_purity(gd, weakest_p, raise_amt, -1.0)
		return {
			"ok": true,
			"message":
			"Your %s root deepens (%s -> %s), lifting %s to %s."
			% [
				gd.element_label(weakest_p),
				LinhCan.fmt(before_p),
				LinhCan.fmt(lc.purity(weakest_p)),
				gd.element_label(vid),
				LinhCan.fmt(lc.purity(vid))
			],
			"changes": [{"what": "purity", "id": weakest_p, "from": before_p, "to": lc.purity(weakest_p)}]
		}
	if bool(fx.get("require_parents", true)):
		if is_innate:
			var void_max: int = int(gd.attributes().linh_can.void_max_elements)
			if vid == "hu_khong" and lc.base_count() > void_max:
				return _fail(
					"%s requires %d or fewer base spiritual roots to awaken %s."
					% [item_name, void_max, gd.element_label(vid)],
					"requirement_unmet"
				)
		elif not lc.requirement_met(gd, vid):
			return _fail(
				"%s requires the parent roots for %s before it can awaken." % [item_name, gd.element_label(vid)],
				"requirement_unmet"
			)
	if is_innate:
		var p_arr: Array = Array(fx.get("purity", [25, 45]))
		var lo: int = int(p_arr[0]) if p_arr.size() >= 1 else 25
		var hi: int = int(p_arr[1]) if p_arr.size() >= 2 else lo
		var span: int = maxi(1, hi - lo + 1)
		var rolled_p: float = float(lo + mini(int(floorf(rng.randf() * float(span))), span - 1))
		lc.variants[vid] = maxf(rolled_p, lc.parent_purity(gd, vid))
	else:
		lc.variants[vid] = lc.derived_purity(gd, vid)
	if not lc.rolled.has(vid):
		lc.rolled.append(vid)
	if lc.declined.has(vid):
		lc.declined.erase(vid)
	lc.recompute_derived(gd)
	return {
		"ok": true,
		"message": "A variant root awakens: %s %s!" % [gd.element_label(vid), LinhCan.fmt(lc.purity(vid))],
		"changes": [{"what": "variant", "id": vid, "from": 0, "to": lc.purity(vid)}]
	}


static func _apply_targeted_purity(
	c: Character, gd: GameData, item: Dictionary, fx: Dictionary, element: String
) -> Dictionary:
	var item_name: String = str(item.get("name", ""))
	var raise_amt: float = float(fx.get("raise", 12.0))
	var cap_v: float = float(fx.get("cap", 100.0))
	var eligible: Array = []
	for raw_e in gd.element_cycle():
		var e: String = str(raw_e)
		if c.linh_can.elements.has(e) and (cap_v < 0.0 or c.linh_can.purity(e) < cap_v):
			eligible.append(e)
	if eligible.is_empty():
		return _fail(
			"%s can do nothing: all of your spiritual roots have reached this treasure's limit." % item_name,
			"already_max"
		)
	var chosen: String = ""
	if eligible.size() == 1:
		chosen = str(eligible[0])
	elif eligible.has(element):
		chosen = element
	else:
		return {
			"ok": false,
			"needs_element": true,
			"options": eligible,
			"preview_kind": "targeted_purity",
			"preview_fx": fx,
			"message": "",
			"changes": []
		}
	var before_p: float = c.linh_can.purity(chosen)
	c.linh_can.raise_purity(gd, chosen, raise_amt, cap_v)
	return {
		"ok": true,
		"message":
		"Your %s root is refined: %s -> %s."
		% [gd.element_label(chosen), LinhCan.fmt(before_p), LinhCan.fmt(c.linh_can.purity(chosen))],
		"changes": [{"what": "purity", "id": chosen, "from": before_p, "to": c.linh_can.purity(chosen)}]
	}


static func _apply_cleanse_tolerance(c: Character, gd: GameData, item: Dictionary, fx: Dictionary) -> Dictionary:
	var item_name: String = str(item.get("name", ""))
	var clear_dd: bool = bool(fx.get("dan_doc_clear", true))
	var tm_delta: float = float(fx.get("tam_ma_delta", 0.0))
	var reset_n: int = maxi(0, int(fx.get("reset_pill_uses", 1)))
	var recipe_keys: Array[String] = []
	if reset_n > 0:
		for raw_k in c.pill_uses.keys():
			var rk: String = str(raw_k)
			if int(c.pill_uses.get(rk, 0)) > 0:
				var rec: Dictionary = gd.recipe(rk)
				if not rec.is_empty() and int(Dictionary(rec.get("effect", {})).get("max_uses", 0)) > 0:
					recipe_keys.append(rk)
		recipe_keys.sort()
	var can_dd: bool = clear_dd and c.dan_doc > 0.0
	var can_tm: bool = tm_delta < 0.0 and c.tam_ma > 0.0
	var can_reset: bool = not recipe_keys.is_empty()
	if not can_dd and not can_tm and not can_reset:
		return _fail(
			"%s finds no pill toxicity, heart-demon taint, or pill tolerance to wash away." % item_name,
			"nothing_to_cleanse"
		)
	var parts: PackedStringArray = []
	if can_dd:
		var before_dd: float = c.dan_doc
		c.dan_doc = 0.0
		parts.append("đan độc %.0f -> 0" % before_dd)
	if can_tm:
		var before_tm: float = c.tam_ma
		c.tam_ma = maxf(c.tam_ma + tm_delta, 0.0)
		parts.append("tâm ma %.0f -> %.0f" % [before_tm, c.tam_ma])
	if can_reset:
		for rk in recipe_keys:
			c.pill_uses[rk] = maxi(0, int(c.pill_uses[rk]) - reset_n)
		parts.append("pill tolerance eased (-%d use on %d elixir(s))" % [reset_n, recipe_keys.size()])
	return {"ok": true, "message": "; ".join(parts) + ".", "changes": []}


static func _apply_dao_tea(c: Character, gd: GameData, _item: Dictionary, fx: Dictionary) -> Dictionary:
	var tp: int = maxi(0, int(fx.get("tree_points", 0)))
	var stat_k: String = str(fx.get("stat", ""))
	var stat_v: int = int(fx.get("stat_value", 0))
	var tm_delta: float = float(fx.get("tam_ma_delta", 0.0))
	var tv_frac: float = maxf(0.0, float(fx.get("tu_vi_frac", 0.0)))
	var parts: PackedStringArray = []
	if tp > 0:
		c.tree_points += tp
		parts.append("+%d Đạo Đồ point(s)" % tp)
	if stat_k != "" and stat_v > 0:
		c.thien_phu[stat_k] = clampi(c.base_stat(stat_k) + stat_v, 1, 100)
		parts.append("%s now %d" % [gd.stat_name(stat_k), c.base_stat(stat_k)])
	if tm_delta < 0.0 and c.tam_ma > 0.0:
		var before_tm: float = c.tam_ma
		c.tam_ma = maxf(c.tam_ma + tm_delta, 0.0)
		parts.append("tâm ma %.0f -> %.0f" % [before_tm, c.tam_ma])
	var tv_gain: float = 0.0
	if tv_frac > 0.0:
		tv_gain = tv_frac * CultivationRules.stage_cost(c, gd)
		parts.append("+%.0f tu vi" % tv_gain)
	var out := {"ok": true, "message": "; ".join(parts) + ".", "changes": []}
	if tv_gain > 0.0:
		out["tu_vi"] = tv_gain
	return out


static func _apply_abode_vein_core(
	c: Character, gd: GameData, db: WorldDB, item: Dictionary, fx: Dictionary, element: String
) -> Dictionary:
	var item_name: String = str(item.get("name", ""))
	if c.home_id == "":
		return _fail("%s must be anchored in your own cave abode (you have no home)." % item_name, "no_home")
	if c.location_id != c.home_id:
		return _fail("%s must be anchored while you are at your cave abode." % item_name, "not_at_home")
	var home: Dictionary = db.get_record("places", c.home_id)
	if home.is_empty() or not (home.get("qi", null) is Dictionary) or (home["qi"] as Dictionary).is_empty():
		return _fail("%s finds no spirit vein to anchor at your abode." % item_name, "no_home_qi")
	var qi: Dictionary = home["qi"] as Dictionary
	if not CaveAbode.is_abode(CaveAbode.home_rec(qi, c.id)):
		return _fail(
			"%s can only be anchored in your own cave abode (not a rented or settled residence)." % item_name,
			"not_an_abode"
		)
	var fx_el: String = str(fx.get("element", "pick"))
	var push_dict: Dictionary = {}
	if fx_el == "pick":
		var base_els: Array = gd.element_cycle()
		if not base_els.has(element):
			return {
				"ok": false,
				"needs_element": true,
				"options": base_els,
				"preview_kind": "abode_vein_core",
				"preview_fx": fx,
				"message": "",
				"changes": []
			}
		push_dict = {element: float(fx.get("push_amount", 20.0))}
	else:
		var raw_push: Variant = fx.get("push", null)
		if raw_push is Dictionary and not (raw_push as Dictionary).is_empty():
			push_dict = (raw_push as Dictionary).duplicate(true)
		elif fx_el != "":
			push_dict = {fx_el: float(fx.get("push_amount", 20.0))}
	if not (qi.get("layer3", null) is Array):
		qi["layer3"] = []
	var d_val: float = float(fx.get("density", 0.25))
	(qi["layer3"] as Array).append({"name": item_name, "active": true, "dD": d_val, "push": push_dict})
	db.put("places", home)
	TalentPlace.invalidate_place_q(db, c.home_id)
	var push_parts: PackedStringArray = []
	for pk in push_dict.keys():
		push_parts.append("+%.0f %s" % [float(push_dict[pk]), gd.element_label(str(pk))])
	var push_txt: String = (", " + ", ".join(push_parts) + " share") if not push_parts.is_empty() else ""
	return {
		"ok": true,
		"message": "The spirit vein anchors into your abode (+%.2f density%s)." % [d_val, push_txt],
		"changes": []
	}


static func _apply_soul_longevity(c: Character, gd: GameData, item: Dictionary, fx: Dictionary) -> Dictionary:
	var item_name: String = str(item.get("name", ""))
	var stat_k: String = str(fx.get("stat", ""))
	var stat_v: int = int(fx.get("stat_value", 0))
	var life_y: float = float(fx.get("lifespan_years", 0.0))
	var tm_delta: float = float(fx.get("tam_ma_delta", 0.0))
	var vit_full: bool = bool(fx.get("vitality_full", false))
	var can_stat: bool = stat_k != "" and stat_v > 0 and c.base_stat(stat_k) < 100
	var can_life: bool = life_y > 0.0
	var can_tm: bool = tm_delta < 0.0 and c.tam_ma > 0.0
	var can_vit: bool = vit_full and c.vitality < 1.0
	if not can_stat and not can_life and not can_tm and not can_vit:
		return _fail("%s can do nothing: your body and soul are already at peak condition." % item_name, "already_max")
	var parts: PackedStringArray = []
	if can_stat:
		c.thien_phu[stat_k] = clampi(c.base_stat(stat_k) + stat_v, 1, 100)
		parts.append("%s now %d" % [gd.stat_name(stat_k), c.base_stat(stat_k)])
	if can_life:
		c.lifespan_bonus += life_y
		parts.append("+%.0f years thọ nguyên" % life_y)
	if can_tm:
		var before_tm: float = c.tam_ma
		c.tam_ma = maxf(c.tam_ma + tm_delta, 0.0)
		parts.append("tâm ma %.0f -> %.0f" % [before_tm, c.tam_ma])
	if can_vit:
		c.vitality = 1.0
		parts.append("khí huyết restored to 100%")
	return {"ok": true, "message": "; ".join(parts) + ".", "changes": []}


static func _skill_xp_params(gd: GameData, skill_id: String) -> Dictionary:
	var file_by_skill := {
		"dan_dao": "crafting_alchemy",
		"luyen_khi": "crafting_refining",
		"tran_phap": "crafting_formations",
		"phu_luc": "crafting_talismans",
	}
	var fname: String = str(file_by_skill.get(skill_id, ""))
	if fname != "" and gd != null and gd.registry != null and gd.registry.has_file(fname):
		var cfg: Dictionary = gd.file(fname)
		return {
			"xp_per_level": float(cfg.get("xp_per_level", 100.0)),
			"max_level": int(cfg.get("max_skill_level", 9)),
		}
	return {"xp_per_level": 100.0, "max_level": 9}


static func _apply_craft_catalyst(
	c: Character, gd: GameData, item: Dictionary, fx: Dictionary, ctx: Dictionary
) -> Dictionary:
	var item_name: String = str(item.get("name", ""))
	var sk: String = str(fx.get("skill", ""))
	var xp_v: float = maxf(0.0, float(fx.get("xp", 0.0)))
	var b_stat: String = str(fx.get("bonus_stat", ""))
	var b_val: float = float(fx.get("bonus_value", 0.0))
	var dur: int = maxi(1, int(fx.get("duration_seasons", 8)))
	var parts: PackedStringArray = []
	if sk != "" and xp_v > 0.0:
		var sp: Dictionary = _skill_xp_params(gd, sk)
		var gained: int = c.add_skill_xp(sk, xp_v, float(sp["xp_per_level"]), int(sp["max_level"]))
		var lv_note: String = " (now Lv.%d)" % c.skill_level(sk) if gained > 0 else ""
		parts.append("+%.0f %s XP%s" % [xp_v, sk, lv_note])
	if b_stat != "" and b_val != 0.0:
		var abs_s: int = int(ctx.get("abs_season", 0))
		c.interaction_buffs.append(
			{"source": item_name, "stat": b_stat, "value": b_val, "expires_season": abs_s + dur}
		)
		parts.append("%s for %d seasons" % [gd.format_mod(b_stat, b_val), dur])
	return {"ok": true, "message": "; ".join(parts) + ".", "changes": []}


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
		return {
			"ok": true,
			"message":
			(
				"Your %s root deepens: %s -> %s."
				% [gd.element_label(target), LinhCan.fmt(before), LinhCan.fmt(lc.purity(target))]
			),
			"changes": [{"what": "purity", "id": target, "from": before, "to": lc.purity(target)}]
		}
	var elem: String = (
		named
		if missing.has(named)
		else str(missing[mini(int(floorf(rng.randf() * float(missing.size()))), missing.size() - 1)])
	)
	var lo: int = int(fx.purity[0])
	var span: int = maxi(1, int(fx.purity[1]) - lo + 1)
	lc.add_element(elem, lo + mini(int(floorf(rng.randf() * float(span))), span - 1))
	var changes: Array = [{"what": "element", "id": elem, "from": 0, "to": lc.purity(elem)}]
	var msg: String = (
		"A new spiritual root grows: %s %s. You are now %s."
		% [gd.element_label(elem), LinhCan.fmt(lc.purity(elem)), lc.tier_name(gd)]
	)
	var formed: Array = lc.roll_newly_eligible(gd, rng)
	msg += variants_text(gd, lc, formed)
	for id in formed:
		changes.append({"what": "variant", "id": id, "from": 0, "to": lc.purity(id)})
	return {"ok": true, "message": msg, "changes": changes}


## " A variant root forms: X 47!" for the ids given, or "".
static func variants_text(gd: GameData, lc: LinhCan, ids: Array) -> String:
	return (
		""
		if ids.is_empty()
		else (
			" A variant root forms: %s!"
			% ", ".join(ids.map(func(b): return "%s %s" % [gd.element_label(b), LinhCan.fmt(lc.purity(b))]))
		)
	)
