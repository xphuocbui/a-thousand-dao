extends RefCounted
## Read-only Regions, Provinces, and World Economy projections (ADR-0006).
##
## Extracted read-only collaborator behind [GameQuery]. Holds zero `static var` mutable caches
## (ADR-0006, AC-GL-30) and zero back-references to [GameQuery] or [GameSession].

const _QCommon := preload("res://src/gameplay/session/query_common.gd")
const _QueryMarket := preload("res://src/gameplay/session/query_market.gd")
const _PlantPlan := preload("res://src/gameplay/session/advisor_plant_plan.gd")


## The regions for the map's names and the political map (art bible 7.14; hud.md Map zoom and the political map):
## [{id, name, name_han, centre: [x, y] tile, grid_id (the grid's REGN value), holder_id, holder_key, and holder_name
## (the holding great sect, "" when none)}], every region: names and great sects' holdings are common knowledge
## (travel-map.md rule 14).
static func regions(s: Object) -> Array:
	if s == null or s.db == null:
		return []
	var out: Array = []
	for r in s.db.all("regions"):
		var h: Dictionary = _holder_sect(s, str(r.get("holder", "")))
		var great: bool = str(h.get("kind", "")) == "great"
		out.append(
			{
				"id": str(r.id),
				"name": str(r.get("name", "")),
				"name_han": str(r.get("name_han", "")),
				"centre": Array(r.get("centre_tile", [0, 0])),
				"grid_id": int(r.get("continent_id", 0)),
				"holder_id": str(h.get("id", "")) if great else "",
				"holder_key": str(h.get("key", "")) if great else "",
				"holder_name": str(h.get("name", "")) if great else ""
			}
		)
	return out


## The sect a region's holder names: the holder is the sect's record id once politics runs, its authored key before.
static func _holder_sect(s: Object, holder: String) -> Dictionary:
	if holder == "":
		return {}
	var rec: Dictionary = s.db.get_record("sects", holder)
	if not rec.is_empty():
		return rec
	var by_key: Array = s.db.find("sects", func(x): return str(x.get("key", "")) == holder)
	return by_key[0] if not by_key.is_empty() else {}


## The provinces' records (assets/data/world_provinces.json, branch provinces-v2: land, places, lore and the start
## record; design/ux/province-panel.md). Returns deep copies enriched with live stats and named main trade good
## metadata when live province records exist (or bake fallback icons otherwise).
static func provinces(s: Object) -> Array:
	if s == null or s.gd == null:
		return []
	var has_live: bool = s.db != null and s.db.count(Provinces.TABLE) > 0
	var spec_map: Dictionary = {}
	if has_live:
		Provinces.flush_values(s.db)
		spec_map = _world_specialties_cached(s)
	var out: Array = []
	for r_v in s.gd.file("world_provinces").get("provinces", []):
		if not (r_v is Dictionary):
			continue
		var r: Dictionary = r_v as Dictionary
		var live: Dictionary = s.db.get_record(Provinces.TABLE, Provinces.rid(int(r.get("id", 0)))) if has_live else {}
		var c: Dictionary = r.duplicate(true)
		var st: Dictionary = _QCommon.as_dict(c.get("stats", null))
		if live.is_empty():
			_enrich_bake_good_fields(st, s.gd)
		else:
			_live_numbers(st, live, s.gd, spec_map)
		c["stats"] = st
		out.append(c)
	return out


static func _trade_good_icon(good_id: String, good_class: String = "") -> String:
	if good_id != "":
		return "res://assets/icons/trade_goods/%s.png" % good_id
	return ("res://assets/icons/trade_goods/class_%s.png" % good_class) if good_class != "" else ""


static func _trade_good_class_icon(good_class: String) -> String:
	return ("res://assets/icons/trade_goods/class_%s.png" % good_class) if good_class != "" else ""


static func _trade_good_display_name(gd: GameData, good_id: String) -> String:
	if good_id == "" or gd == null:
		return good_id
	var h: Dictionary = gd.herb(good_id)
	if not h.is_empty():
		return str(h.get("name", good_id))
	var m: Dictionary = gd.material(good_id)
	return str(m.get("name", good_id)) if not m.is_empty() else good_id


static func _trade_good_meta(gd: GameData, good_id: String) -> Dictionary:
	var kind: String = WorldEconomy.kind_of(gd, good_id) if gd != null else "ore"
	var good_class: String = WorldEconomy.class_of(gd, good_id) if gd != null else "ore1"
	var def_d: Dictionary = {}
	if gd != null:
		def_d = gd.herb(good_id)
		if not def_d.is_empty():
			kind = "herb"
		else:
			def_d = gd.material(good_id)
	return {
		"id": good_id,
		"name": str(def_d.get("name", good_id)),
		"kind": kind,
		"good_class": good_class,
		"element": str(def_d.get("element", "")),
		"rarity": int(def_d.get("rarity", 1)),
		"unit_value": TradeGoods.unit_value(gd, good_id) if not def_d.is_empty() else 1.0,
		"weight": float(def_d.get("weight", 1.0)),
		"icon": _trade_good_icon(good_id, good_class),
		"class_icon": _trade_good_class_icon(good_class),
	}


static func _top_good_id(val_map: Dictionary, gd: GameData = null, class_filter: String = "") -> String:
	var best_id: String = ""
	var best_v: float = 0.0
	var filter_cls: bool = class_filter != "" and gd != null
	for g_k in val_map:
		var gv: float = float(val_map[g_k])
		if gv <= 0.0:
			continue
		var gs: String = str(g_k)
		if filter_cls and WorldEconomy.class_of(gd, gs) != class_filter:
			continue
		if best_id == "" or gv > best_v + 1e-9 or (absf(gv - best_v) <= 1e-9 and gs < best_id):
			best_id = gs
			best_v = gv
	return best_id


static func _sorted_val_pairs(src_map: Dictionary) -> Array:
	var pairs: Array = []
	for g_k in src_map:
		var gv: float = float(src_map[g_k])
		if gv > 0.0:
			pairs.append([str(g_k), gv])
	pairs.sort_custom(
		func(a: Array, b: Array) -> bool:
			return float(a[1]) > float(b[1]) if absf(float(a[1]) - float(b[1])) > 1e-9 else str(a[0]) < str(b[0])
	)
	return pairs


static func _enrich_bake_good_fields(st: Dictionary, gd: GameData) -> void:
	var main_item: String = str(st.get("main_good_item", ""))
	var mg_v: Variant = st.get("main_good", null)
	st["main_good_item"] = main_item
	st["main_good_item_name"] = _trade_good_display_name(gd, main_item) if main_item != "" else ""
	st["main_good_icon"] = _trade_good_icon(main_item, "" if mg_v == null else str(mg_v))
	st["main_good_is_specialty"] = false
	st["main_good_output"] = 0.0


static func _live_numbers(st: Dictionary, live: Dictionary, gd: GameData = null, spec_map: Dictionary = {}) -> void:
	var levels: int = 0
	for b in live.get("buildings", []):
		if str(b.get("state", "")) != "cancelled":
			levels += int(b.get("level", 0))
	st["population"] = snappedf(float(live.get("population", 0.0)), 0.01)
	st["capacity"] = snappedf(float(live.get("capacity", live.get("population", 0.0))), 0.01)
	st["development"] = int(round(float(levels) + float(live.get("population", 0.0))))
	var mg_str: String = str(live.get("main_good", ""))
	st["main_good"] = null if mg_str == "" else mg_str
	st["secondary_goods"] = Array(live.get("secondary_goods", [])).duplicate()
	var pv: Dictionary = _QCommon.as_dict(live.get("production_value", null))
	var ov: Dictionary = _QCommon.as_dict(live.get("own_value", null))
	var main_item: String = _top_good_id(pv, gd, mg_str)
	if main_item == "":
		main_item = _top_good_id(ov, gd, mg_str)
	if main_item == "" and mg_str != "":
		main_item = _top_good_id(pv)
		if main_item == "":
			main_item = _top_good_id(ov)
	if main_item == "":
		main_item = str(st.get("main_good_item", ""))
	var mg_out: float = float(pv.get(main_item, 0.0)) if main_item != "" else 0.0
	if main_item != "" and mg_out <= 0.0:
		mg_out = float(ov.get(main_item, 0.0))
	st["main_good_item"] = main_item
	st["main_good_item_name"] = _trade_good_display_name(gd, main_item) if main_item != "" else ""
	st["main_good_icon"] = _trade_good_icon(main_item, mg_str)
	st["main_good_is_specialty"] = main_item != "" and spec_map.has(main_item)
	st["main_good_output"] = snappedf(mg_out, 0.01)
	st["slots"] = int(live.get("slots", st.get("slots", 0)))
	if str(live.get("kind", "")) == "settlement":
		st["access"] = snappedf(float(live.get("access", 1.0)), 0.001)
		st["infrastructure"] = int(round(float(live.get("infra", 0.0))))
		st["infra_old"] = int(round(maxf(0.0, float(live.get("infra_old", 0.0)))))
		st["usage"] = int(round(float(live.get("usage", 0.0))))


static func _region_production_map(db: WorldDB) -> Dictionary:
	if db == null:
		return {}
	var by_region: Dictionary = {}
	var prov_regions: Dictionary = {}
	if db.count(Provinces.TABLE) > 0:
		Provinces.flush_values(db)
		for v in db.all(Provinces.TABLE):
			var rid: String = str(v.get("region_id", ""))
			var pv: Dictionary = _QCommon.as_dict(v.get("production_value", null))
			if str(v.get("kind", "")) != "settlement" or rid == "" or pv.is_empty():
				continue
			prov_regions[rid] = true
			var acc: Dictionary = _QCommon.as_dict(by_region.get(rid, null))
			for g_k in pv:
				var gv: float = float(pv[g_k])
				if gv > 0.0:
					acc[str(g_k)] = float(acc.get(str(g_k), 0.0)) + gv
			by_region[rid] = acc
	for r in db.all("regions"):
		var rid: String = str(r.get("id", ""))
		var rpv: Dictionary = _QCommon.as_dict(r.get("production_value", null))
		if rid == "" or prov_regions.has(rid) or rpv.is_empty():
			continue
		var acc: Dictionary = {}
		for g_k in rpv:
			if float(rpv[g_k]) > 0.0:
				acc[str(g_k)] = float(rpv[g_k])
		if not acc.is_empty():
			by_region[rid] = acc
	return by_region


static func _world_specialties(gd: GameData, db: WorldDB, by_region_opt: Dictionary = {}) -> Dictionary:
	if gd == null or db == null:
		return {}
	var econ_cfg: Dictionary = gd.file(WorldEconomy.FILE)
	if econ_cfg.is_empty() or not econ_cfg.has("goods"):
		return {}
	var by_region: Dictionary = by_region_opt if not by_region_opt.is_empty() else _region_production_map(db)
	return (
		TradeGoods.specialties(econ_cfg, by_region, TradeGoods.unit_value_map(gd)) if not by_region.is_empty() else {}
	)


static func _world_specialties_cached(s: Object) -> Dictionary:
	if s == null or s.gd == null or s.db == null:
		return {}
	var cached_v: Variant = s._read_cache.get("world_specialties", null)
	if (
		cached_v is Dictionary
		and int((cached_v as Dictionary).get("rev", -1)) == s.state_revision
		and (cached_v as Dictionary).get("data", null) is Dictionary
	):
		return (cached_v as Dictionary)["data"] as Dictionary
	var spec_map: Dictionary = _world_specialties(s.gd, s.db)
	s.cache_put("world_specialties", {"rev": s.state_revision, "data": spec_map})
	return spec_map


static func _province_good_rows(
	gd: GameData, src_map: Dictionary, own_map: Dictionary, spec_map: Dictionary, own_only: bool
) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for p in _sorted_val_pairs(src_map):
		var gid: String = str(p[0])
		var val: float = float(p[1])
		var own_v: float = val if own_only else float(own_map.get(gid, 0.0))
		var meta: Dictionary = _trade_good_meta(gd, gid)
		var uval: float = maxf(1.0, float(meta.unit_value))
		(
			out
			. append(
				{
					"id": gid,
					"name": str(meta.name),
					"good_class": str(meta.good_class),
					"kind": str(meta.kind),
					"element": str(meta.element),
					"rarity": int(meta.rarity),
					"value": snappedf(val, 0.01),
					"own_value": snappedf(own_v, 0.01),
					"from_wilds": snappedf(0.0 if own_only else maxf(0.0, val - own_v), 0.01),
					"unit_value": uval,
					"units_est": snappedf(val / uval, 0.01),
					"is_specialty": spec_map.has(gid),
					"icon": str(meta.icon),
					"class_icon": str(meta.class_icon),
				}
			)
		)
	return out


## The province window's view (design/ux/province-panel.md) for province [param province_id]: a copy of its record
## plus region_id, market_id, region_name, holder_name (the region's great sect), lord_name (a minor sect seated
## in the province, Provinces rule 2), place_ids ({continent id: session place id} for the places the player knows,
## the links), art_order (continent ids, seat first, to look for a painting), and rich named trade-good breakdowns
## (main_good_item, main_good_item_name, main_good_icon, production_goods, own_goods, goods_by_class,
## secondary_good_items). {} for an unknown id. A copy.
static func province(s: Object, province_id: int) -> Dictionary:
	if s == null or s.gd == null:
		return {}
	var shapes: Array = s.gd.file("world_provinces").get("provinces", [])
	var shape: Dictionary = {}
	if (
		province_id >= 1
		and province_id <= shapes.size()
		and int((shapes[province_id - 1] as Dictionary).get("id", -1)) == province_id
	):
		shape = shapes[province_id - 1] as Dictionary
	else:
		for r in shapes:
			if int((r as Dictionary).get("id", -1)) == province_id:
				shape = r as Dictionary
				break
	if shape.is_empty():
		return {}
	var rec: Dictionary = shape.duplicate(true)
	var live: Dictionary = s.db.get_record(Provinces.TABLE, Provinces.rid(province_id)) if s.db != null else {}
	var region: Dictionary = {}
	if s.db != null:
		if not live.is_empty() and str(live.get("region_id", "")) != "":
			region = s.db.get_record("regions", str(live.region_id))
		if region.is_empty():
			var want_reg: int = int(rec.get("region", 0))
			for r in s.db.all("regions"):
				if int(r.get("continent_id", -1)) == want_reg:
					region = r
					break
	rec["region_id"] = str(region.get("id", "")) if not region.is_empty() else str(live.get("region_id", ""))
	rec["market_id"] = WorldEconomy.market_of_region(s.db, region) if (s.db != null and not region.is_empty()) else ""
	rec["region_name"] = str(region.get("name", ""))
	var holder: String = str(region.get("holder", ""))
	rec["holder_name"] = (
		str(s.db.get_record("sects", holder).get("name", "")) if (s.db != null and holder != "") else ""
	)

	var by_cid: Dictionary = {}
	if s.db != null:
		if not live.is_empty() and live.has("places"):
			var pids: Array = Array(live["places"]).duplicate()
			if str(live.get("seat_place", "")) != "":
				pids.append(str(live["seat_place"]))
			for pid in pids:
				var p: Dictionary = s.db.get_record("places", str(pid))
				if not p.is_empty():
					by_cid[int(p.get("continent_id", -1))] = p
		else:
			for p in s.db.all("places"):
				by_cid[int(p.get("continent_id", -1))] = p

	var ids: Dictionary = {}
	var order: Array = [int(rec.seat_place)] if rec.get("seat_place") != null else []
	rec["lord_name"] = ""
	for q in rec.get("places", []):
		if not q.has("id"):
			continue
		var cid: int = int(q.id)
		order.append(cid)
		var p: Dictionary = by_cid.get(cid, {})
		if p.is_empty():
			continue
		if _QCommon.shown(s, p):
			ids[str(cid)] = str(p.id)
		if (
			s.db != null
			and str(p.get("kind", "")) == "minor_seat"
			and str(p.get("sect_id", "")) != ""
			and str(rec.lord_name) == ""
		):
			rec["lord_name"] = str(s.db.get_record("sects", str(p.sect_id)).get("name", ""))
	rec["place_ids"] = ids
	rec["art_order"] = order

	var st: Dictionary = rec.get("stats", {})
	if not live.is_empty():
		Provinces.flush_values(s.db)
		var prod := {}
		var live_pcls: Dictionary = _QCommon.as_dict(live.get("production_class", null))
		for k in live_pcls:
			if float(live_pcls[k]) > 0.05:
				prod[k] = snappedf(float(live_pcls[k]), 0.1)
		st["production"] = prod
		var own := {}
		var raw_own: Dictionary = _QCommon.as_dict(live.get("own_value", null))
		for g in raw_own:
			var k: String = WorldEconomy.class_of(s.gd, str(g))
			own[k] = float(own.get(k, 0.0)) + float(raw_own[g])
		for k in own.keys():
			own[k] = snappedf(float(own[k]), 0.1)
		st["own_output"] = own
		var spec_map: Dictionary = _world_specialties_cached(s)
		_live_numbers(st, live, s.gd, spec_map)
		var raw_prod: Dictionary = _QCommon.as_dict(live.get("production_value", null))
		var prod_goods: Array[Dictionary] = _province_good_rows(
			s.gd, raw_prod if not raw_prod.is_empty() else raw_own, raw_own, spec_map, false
		)
		var by_cls: Dictionary = {}
		var main_item_id: String = str(st.get("main_good_item", ""))
		var sec_items: Array[Dictionary] = []
		for row in prod_goods:
			var gc: String = str(row.good_class)
			if not by_cls.has(gc):
				by_cls[gc] = ([] as Array[Dictionary])
			(by_cls[gc] as Array).append(row.duplicate(true))
			if str(row.id) != main_item_id and sec_items.size() < 3:
				sec_items.append(
					{
						"id": str(row.id),
						"name": str(row.name),
						"good_class": gc,
						"value": float(row.value),
						"icon": str(row.icon),
						"is_specialty": bool(row.is_specialty)
					}
				)
		st["production_goods"] = prod_goods
		st["own_goods"] = _province_good_rows(s.gd, raw_own, raw_own, spec_map, true)
		st["goods_by_class"] = by_cls
		st["secondary_good_items"] = sec_items
		st["buildings"] = (
			Array(live.get("buildings", []))
			. filter(func(b): return str(b.get("state", "")) != "cancelled")
			. map(
				func(b):
					return {
						"kind": str(b.kind),
						"name": str(ProvinceBuildings.kind(s.gd, str(b.kind)).get("name", b.kind)),
						"level": int(b.get("level", 0)),
						"target": int(b.get("target", 0)),
						"state": str(b.get("state", "active"))
					})
		)
		st["live"] = true
		st["modifiers"] = Array(live.get("modifiers", [])).map(
			func(m):
				var what: String = (
					"%s%s %+d %%"
					% [
						str(m.get("stat", "")),
						(" of " + str(m.scope)) if str(m.get("scope", "")) != "" else "",
						int(round(float(m.get("value", 0.0)) * 100.0))
					]
				)
				var left: String = (" (%d seasons)" % int(m.seasons)) if int(m.get("seasons", -1)) > 0 else ""
				return {"text": what + left, "source": str(m.get("source", "")), "event": str(m.get("event", ""))}
		)
		st["states"] = Array(live.get("states", ["normal"])).duplicate()
		rec["stats"] = st
		rec["orders"] = province_orders(s, province_id)
	else:
		_enrich_bake_good_fields(st, s.gd)
		st["production_goods"] = ([] as Array[Dictionary])
		st["own_goods"] = ([] as Array[Dictionary])
		st["goods_by_class"] = {}
		st["secondary_good_items"] = ([] as Array[Dictionary])
		rec["stats"] = st
	return rec


static func _build_recipe_herb_index(gd: GameData) -> Dictionary:
	var by_herb: Dictionary = {}
	var by_elem: Dictionary = {}
	if gd == null:
		return {"by_herb": by_herb, "by_elem": by_elem, "ref_min": [1, 2, 3, 4, 4], "tal_min": [1, 2, 3, 4, 4]}
	var r_idx: int = 0
	for r_v in gd.recipes():
		if r_v is Dictionary:
			var r: Dictionary = r_v as Dictionary
			var rname: String = str(r.get("name", r.get("id", "")))
			var direct_herbs: Dictionary = {}
			var elem_set: Dictionary = {}
			if r.get("ingredients", null) is Array:
				for ing_v in r["ingredients"] as Array:
					if ing_v is Dictionary:
						var ing: Dictionary = ing_v as Dictionary
						for k in ["herb", "usual"]:
							if str(ing.get(k, "")) != "":
								direct_herbs[str(ing.get(k, ""))] = true
						if str(ing.get("element", "")) != "":
							elem_set[str(ing.get("element", ""))] = true
			for hid in direct_herbs:
				var arr: Array = by_herb[hid] as Array if by_herb.has(hid) else []
				by_herb[hid] = arr
				if not arr.has(rname):
					arr.append(rname)
			for el_s in elem_set:
				var earr: Array = by_elem[el_s] as Array if by_elem.has(el_s) else []
				by_elem[el_s] = earr
				earr.append([r_idx, rname])
		r_idx += 1
	return {
		"by_herb": by_herb,
		"by_elem": by_elem,
		"ref_min": Array(gd.file("crafting_refining").get("min_rarity", [1, 2, 3, 4, 4])),
		"tal_min": Array(gd.file("crafting_talismans").get("min_rarity", [1, 2, 3, 4, 4]))
	}


static func _tier_use_label(prefix: String, rarity: int, min_arr: Array) -> String:
	var max_t: int = 0
	for i in min_arr.size():
		if rarity >= int(min_arr[i]):
			max_t = i + 1
	return "" if max_t <= 0 else ("%s (T1)" % prefix if max_t == 1 else "%s (T1–T%d)" % [prefix, max_t])


static func _good_crafting_uses(
	gd: GameData, good_id: String, kind: String, rarity: int, element: String, recipe_index: Dictionary = {}
) -> Array[String]:
	var uses: Array[String] = []
	if gd == null:
		return uses
	var idx: Dictionary = recipe_index if not recipe_index.is_empty() else _build_recipe_herb_index(gd)
	if kind == "herb":
		var direct_v: Variant = _QCommon.as_dict(idx.get("by_herb", null)).get(good_id, null)
		if direct_v is Array and not (direct_v as Array).is_empty():
			for rname in direct_v as Array:
				uses.append(str(rname))
			return uses
		var h_elems_v: Variant = gd.herb(good_id).get("elements", null)
		var h_elems: Array = h_elems_v as Array if h_elems_v is Array else []
		if h_elems.is_empty() and element != "":
			h_elems = [element]
		var by_elem: Dictionary = _QCommon.as_dict(idx.get("by_elem", null))
		var merged: Array = []
		for el_v in h_elems:
			var rows_v: Variant = by_elem.get(str(el_v), null)
			if rows_v is Array:
				merged.append_array(rows_v as Array)
		if h_elems.size() > 1:
			merged.sort_custom(func(a: Array, b: Array) -> bool: return int(a[0]) < int(b[0]))
		for pair in merged:
			var rn: String = str((pair as Array)[1])
			if not uses.has(rn):
				uses.append(rn)
				if uses.size() >= 3:
					break
		if uses.is_empty():
			uses.append("Alchemy")
		return uses
	if good_id == "linh_thach_khoang":
		uses.append("Spirit Stone Smelting")
		return uses
	for spec in [
		["Artifacts", idx.get("ref_min", [1, 2, 3, 4, 4])], ["Talismans", idx.get("tal_min", [1, 2, 3, 4, 4])]
	]:
		var lbl: String = _tier_use_label(str(spec[0]), rarity, spec[1] as Array)
		if lbl != "":
			uses.append(lbl)
	if kind == "ore" and (good_id == "huyen_hoang_thach" or element == "tho"):
		uses.append("Formations")
	elif kind == "beast" and (good_id.contains("yeu_dan") or good_id == "yeu_hon_tinh"):
		uses.append("Spirit Beasts & Insects")
	elif kind == "special":
		uses.append("High-Tier Catalysts")
	return uses


static func _player_needed_craft_goods(s: Object, gd: GameData, c: Character) -> Dictionary:
	var needed: Dictionary = {}
	if gd == null or c == null:
		return needed

	# 1. Alchemy: known recipes (unlocked by dan_dao skill, explicit known_recipes, or active Plant Plan).
	var dan_lv: int = c.skill_level(Alchemy.SKILL)
	var explicit_recipes: Dictionary = {}
	var kr: Variant = c.get("known_recipes")
	if kr is Array:
		for rid_v in kr as Array:
			var rids: String = str(rid_v).strip_edges()
			if rids != "":
				explicit_recipes[rids] = true
	elif kr is Dictionary:
		for rid_k in kr as Dictionary:
			if bool((kr as Dictionary)[rid_k]):
				explicit_recipes[str(rid_k)] = true

	var plant_plan_rid: String = ""
	if s != null and s.get("field") != null and s.get("alchemy") != null:
		var pp: Dictionary = _PlantPlan.plant_plan(s)
		plant_plan_rid = str(pp.get("recipe_id", ""))
		for raw_step in Array(pp.get("recommended_steps", [])):
			if raw_step is Dictionary:
				var sd: Dictionary = raw_step as Dictionary
				for k in ["herb_id", "target_id"]:
					var hv: String = str(sd.get(k, ""))
					if hv != "" and not gd.herb(hv).is_empty():
						needed[hv] = true
		for raw_uh in Array(pp.get("unplantable_herbs", [])):
			var uhs: String = str(raw_uh)
			if uhs != "" and not gd.herb(uhs).is_empty():
				needed[uhs] = true

	var all_herbs: Array = Array(gd.herbs())
	var max_herb_r: int = maxi(1, c.realm_index + 1)
	for raw_r in gd.recipes():
		if not (raw_r is Dictionary):
			continue
		var rec: Dictionary = raw_r as Dictionary
		var rid: String = str(rec.get("id", ""))
		if rid == "":
			continue
		var req_lv: int = int(rec.get("min_level", 0))
		var is_known_rec: bool = (
			(dan_lv > 0 and dan_lv >= req_lv)
			or explicit_recipes.has(rid)
			or (plant_plan_rid != "" and rid == plant_plan_rid)
		)
		if not is_known_rec:
			continue
		for raw_ing in Array(rec.get("ingredients", [])):
			if not (raw_ing is Dictionary):
				continue
			var ing: Dictionary = raw_ing as Dictionary
			for direct_k in ["herb", "usual"]:
				var hid: String = str(ing.get(direct_k, ""))
				if hid != "" and not gd.herb(hid).is_empty():
					needed[hid] = true
			var el_s: String = str(ing.get("element", ""))
			if el_s != "":
				var bh: String = Alchemy.basic_herb(gd, el_s)
				if bh != "":
					needed[bh] = true
				for raw_h in all_herbs:
					if raw_h is Dictionary:
						var hd: Dictionary = raw_h as Dictionary
						var hid_h: String = str(hd.get("id", ""))
						if (
							hid_h != ""
							and int(hd.get("rarity", 1)) <= max_herb_r
							and ItemFactory.herb_elements(hd).has(el_s)
						):
							needed[hid_h] = true

	# 2. Talisman patterns & unlocked non-pattern talismans (when phu_luc > 0 or patterns known).
	var all_mats: Array = Array(gd.materials())
	var tal_cfg: Dictionary = (
		gd.file(Talismans.CONFIG_FILE)
		if (gd.registry != null and gd.registry.has_file(Talismans.CONFIG_FILE))
		else {}
	)
	var tal_min_r_arr: Array = Array(tal_cfg.get("min_rarity", [1, 2, 3, 4, 4]))
	var phu_lv: int = c.skill_level(str(tal_cfg.get("skill", "phu_luc")))
	var tal_reqs: Array = []
	for pat_v in c.known_talisman_patterns:
		var pat_id: String = str(pat_v).strip_edges()
		if pat_id == "":
			continue
		if pat_id.begins_with("phu_bao"):
			var pb_t: int = int(pat_id.get_slice("_t", 1)) if pat_id.contains("_t") else 2
			var pb_min_r: int = (
				int(tal_min_r_arr[clampi(pb_t, 0, tal_min_r_arr.size() - 1)]) if not tal_min_r_arr.is_empty() else 3
			)
			tal_reqs.append(["", pb_min_r])
		else:
			var tdef: Dictionary = Talismans.def_of(gd, pat_id)
			if not tdef.is_empty():
				var ft_v: Variant = tdef.get("fixed_tier", null)
				var t_idx: int = int(ft_v) if (ft_v is int or ft_v is float) else c.realm_index
				var mr: int = (
					int(tal_min_r_arr[clampi(t_idx, 0, tal_min_r_arr.size() - 1)])
					if not tal_min_r_arr.is_empty()
					else 1
				)
				tal_reqs.append([str(tdef.get("element", "")), mr])
	if phu_lv > 0:
		for raw_t in Array(tal_cfg.get("talismans", [])):
			if not (raw_t is Dictionary):
				continue
			var td: Dictionary = raw_t as Dictionary
			if bool(td.get("requires_pattern", false)) or int(td.get("min_level", 0)) > phu_lv:
				continue
			var ft_v: Variant = td.get("fixed_tier", null)
			var t_idx: int = int(ft_v) if (ft_v is int or ft_v is float) else c.realm_index
			var mr: int = (
				int(tal_min_r_arr[clampi(t_idx, 0, tal_min_r_arr.size() - 1)]) if not tal_min_r_arr.is_empty() else 1
			)
			tal_reqs.append([str(td.get("element", "")), mr])

	for req in tal_reqs:
		var req_el: String = str((req as Array)[0])
		var req_r: int = int((req as Array)[1])
		for raw_m in all_mats:
			if not (raw_m is Dictionary):
				continue
			var md: Dictionary = raw_m as Dictionary
			var mid_m: String = str(md.get("id", ""))
			if mid_m == "" or mid_m == Talismans.FORBIDDEN_MATERIAL_ID or int(md.get("rarity", 1)) < req_r:
				continue
			var mat_el: String = str(md.get("element", ""))
			if req_el == "":
				if int(md.get("rarity", 1)) <= req_r + 1:
					needed[mid_m] = true
			elif Talismans.input_matches_element(gd, [mat_el], req_el):
				needed[mid_m] = true

	# 3. Refining blueprints (known_blueprints + held blueprint items) & active refining skill.
	var ref_cfg: Dictionary = (
		gd.file("crafting_refining")
		if (gd.registry != null and gd.registry.has_file("crafting_refining"))
		else {}
	)
	var ref_min_r_arr: Array = Array(ref_cfg.get("min_rarity", [1, 2, 3, 4, 4]))
	var bp_min_t_arr: Array = Array(ref_cfg.get("blueprint_min_tier", [0, 0, 1, 2]))
	var bp_ids: Dictionary = {}
	for bp_v in c.known_blueprints:
		var bps: String = str(bp_v).strip_edges()
		if bps != "":
			bp_ids[bps] = true
	if s != null and s.db != null:
		for raw_it in s.db.items_of(c.id):
			if not (raw_it is Dictionary):
				continue
			var it_d: Dictionary = raw_it as Dictionary
			if it_d.has("destroyed_year") and it_d.get("destroyed_year", null) != null:
				continue
			var ik: String = str(it_d.get("kind", ""))
			if ik == "artifact_blueprint" or ik == "blueprint":
				var bpid: String = str(it_d.get("template", "")).strip_edges()
				if bpid != "":
					bp_ids[bpid] = true

	for bp_id in bp_ids:
		var nd: Dictionary = gd.named_item(str(bp_id))
		var bp_el: String = str(nd.get("element", ""))
		var bp_grade: int = int(nd.get("grade", 0))
		var min_t: int = (
			int(bp_min_t_arr[clampi(bp_grade, 0, bp_min_t_arr.size() - 1)]) if not bp_min_t_arr.is_empty() else 0
		)
		var min_r: int = (
			int(ref_min_r_arr[clampi(min_t, 0, ref_min_r_arr.size() - 1)]) if not ref_min_r_arr.is_empty() else 1
		)
		for raw_m in all_mats:
			if not (raw_m is Dictionary):
				continue
			var md: Dictionary = raw_m as Dictionary
			var mid_m: String = str(md.get("id", ""))
			if mid_m == "" or mid_m == Talismans.FORBIDDEN_MATERIAL_ID or int(md.get("rarity", 1)) < min_r:
				continue
			var mat_el: String = str(md.get("element", ""))
			var mat_k: String = WorldEconomy.kind_of(gd, mid_m)
			if bp_el == "":
				if int(md.get("rarity", 1)) <= min_r + 1:
					needed[mid_m] = true
			elif Talismans.input_matches_element(gd, [mat_el], bp_el) or mat_k == "special":
				needed[mid_m] = true

	var lk_lv: int = c.skill_level(str(ref_cfg.get("skill", "luyen_khi")))
	if lk_lv > 0:
		var ref_min_lv: Array = Array(ref_cfg.get("min_level", [0, 2, 4, 6, 8]))
		var best_t: int = 0
		for ti in ref_min_lv.size():
			if lk_lv >= int(ref_min_lv[ti]):
				best_t = ti
		var cur_t: int = mini(best_t, maxi(0, c.realm_index))
		var cur_min_r: int = (
			int(ref_min_r_arr[clampi(cur_t, 0, ref_min_r_arr.size() - 1)]) if not ref_min_r_arr.is_empty() else 1
		)
		var root_els: Array[String] = []
		if c.linh_can != null:
			for el_k in ["kim", "moc", "thuy", "hoa", "tho"]:
				if c.linh_can.purity(el_k) > 0.0:
					root_els.append(el_k)
		for raw_m in all_mats:
			if not (raw_m is Dictionary):
				continue
			var md: Dictionary = raw_m as Dictionary
			var mid_m: String = str(md.get("id", ""))
			if mid_m == "" or mid_m == Talismans.FORBIDDEN_MATERIAL_ID:
				continue
			var mr_m: int = int(md.get("rarity", 1))
			if mr_m < cur_min_r or mr_m > cur_min_r + 1:
				continue
			var mat_el: String = str(md.get("element", ""))
			if mat_el == "" or root_els.is_empty() or root_els.has(mat_el):
				needed[mid_m] = true

	return needed


static func _is_observer_mode_obj(s: Object) -> bool:
	if s == null:
		return false
	if s.get("player") == null:
		return true
	if s.has_method(&"is_observer_mode"):
		return bool(s.call(&"is_observer_mode"))
	return false


static func _is_sandbox_mode_obj(s: Object) -> bool:
	if s == null:
		return false
	if s.has_method(&"is_sandbox_mode"):
		return bool(s.call(&"is_sandbox_mode"))
	return false


static func _active_locale_tag() -> String:
	if Engine.has_meta(&"_game_query_l10n_provider"):
		var ref_v: Variant = Engine.get_meta(&"_game_query_l10n_provider", null)
		if ref_v is WeakRef:
			var inst: Variant = (ref_v as WeakRef).get_ref()
			if inst != null and inst is Object and (inst as Object).has_method(&"active_locale"):
				var aloc: String = str((inst as Object).call(&"active_locale")).strip_edges()
				if aloc != "":
					return aloc
	return TranslationServer.get_locale().strip_edges()


static func _economy_table_sig(db: WorldDB) -> Array:
	if db == null:
		return [0, 0, 0.0]
	var econ_tbl: Dictionary = db.table_view(WorldEconomy.TABLE)
	var mk_season_sum: int = 0
	for raw_v in econ_tbl.values():
		if raw_v is Dictionary:
			var d: Dictionary = raw_v as Dictionary
			if str(d.get("id", "")).begins_with("mk:"):
				mk_season_sum += int(d.get("season", 0))
	var flow_sum: float = 0.0
	var mk_links_v: Variant = econ_tbl.get("mk_links", null)
	if mk_links_v is Dictionary:
		for raw_l in Array((mk_links_v as Dictionary).get("links", [])):
			if raw_l is Dictionary:
				var ld: Dictionary = raw_l as Dictionary
				flow_sum += float(ld.get("flow_ab", 0.0)) + float(ld.get("flow_ba", 0.0))
	return [econ_tbl.size(), mk_season_sum, snappedf(flow_sum, 0.01)]


static func _player_craft_sig(s: Object, db: WorldDB) -> Array:
	if s == null or not (s.player is Character):
		return []
	var c: Character = s.player as Character
	var skill_pairs: Array = []
	for sk in c.skills:
		var sk_s: String = str(sk)
		skill_pairs.append("%s:%d" % [sk_s, c.skill_level(sk_s)])
	skill_pairs.sort()
	var rec_ids: Array = []
	var kr: Variant = c.get("known_recipes")
	if kr is Array:
		for rid_v in kr as Array:
			var rids: String = str(rid_v).strip_edges()
			if rids != "":
				rec_ids.append(rids)
	elif kr is Dictionary:
		for rid_k in kr as Dictionary:
			if bool((kr as Dictionary)[rid_k]):
				rec_ids.append(str(rid_k))
	rec_ids.sort()
	var tal_pats: Array = []
	for pat_v in c.known_talisman_patterns:
		var ps: String = str(pat_v).strip_edges()
		if ps != "":
			tal_pats.append(ps)
	tal_pats.sort()
	var bps: Array = []
	for bp_v in c.known_blueprints:
		var bs: String = str(bp_v).strip_edges()
		if bs != "":
			bps.append(bs)
	if db != null and c.id != "":
		for raw_it in db.items_of(c.id):
			if not (raw_it is Dictionary):
				continue
			var it_d: Dictionary = raw_it as Dictionary
			if it_d.has("destroyed_year") and it_d.get("destroyed_year", null) != null:
				continue
			var ik: String = str(it_d.get("kind", ""))
			if ik == "artifact_blueprint" or ik == "blueprint":
				var bpid: String = str(it_d.get("template", "")).strip_edges()
				if bpid != "":
					bps.append(bpid)
	bps.sort()
	var roots: int = 0
	if c.linh_can != null:
		var els := ["kim", "moc", "thuy", "hoa", "tho"]
		for ei in els.size():
			if c.linh_can.purity(els[ei]) > 0.0:
				roots |= (1 << ei)
	return [c.realm_index, roots, skill_pairs, rec_ids, tal_pats, bps]


static func _pure_world_money_m(db: WorldDB) -> float:
	if db == null:
		return 0.0
	var total_m: float = 0.0
	for raw_s in db.all("sects"):
		if raw_s is Dictionary:
			var tr_v: Variant = (raw_s as Dictionary).get("treasury")
			if tr_v != null:
				total_m += maxf(0.0, float(tr_v))
	var check_player: bool = db.player_id() != ""
	var dirty_p: bool = db.has_dirty_purses()
	for raw_p in db.living_raw():
		if not (raw_p is Dictionary):
			continue
		var p: Dictionary = raw_p as Dictionary
		if check_player and bool(p.get("is_player", false)):
			continue
		var al: Variant = p.get("alive")
		if al != null and not bool(al):
			continue
		if dirty_p:
			var pid_s: String = str(p.get("id", ""))
			if pid_s != "":
				total_m += maxf(0.0, db.peek_purse(pid_s))
				continue
		var lt_v: Variant = p.get("linh_thach")
		if lt_v != null:
			total_m += maxf(0.0, float(lt_v))
	for raw_m in db.all(MoneyLedger.TABLE):
		if raw_m is Dictionary:
			var md: Dictionary = raw_m as Dictionary
			if str(md.get("id", "")) != MoneyLedger.BOOKS:
				var bal_v: Variant = md.get("balance")
				if bal_v != null:
					total_m += maxf(0.0, float(bal_v))
	return total_m


static func _empty_economy_view(
	year_i: int, season_i: int, pm_id: String, pr_id: String, pr_name: String, is_obs: bool = false
) -> Dictionary:
	var eg: Array[Dictionary] = []
	var em: Array[Dictionary] = []
	var ec: Array[Dictionary] = []
	return {
		"observer_mode": is_obs,
		"season": season_i,
		"year": year_i,
		"elapsed_seasons": 0,
		"market_initialized": false,
		"player_market_id": pm_id,
		"player_region_id": pr_id,
		"player_region_name": pr_name,
		"summary":
		{
			"total_goods": 0,
			"active_goods": 0,
			"specialty_count": 0,
			"market_count": 0,
			"active_markets": 0,
			"active_links": 0,
			"world_output_lt": 0.0,
			"world_stock_lt": 0.0,
			"world_money_m": 0.0,
			"avg_price_index": 1.0,
		},
		"goods": eg,
		"markets": em,
		"classes": ec,
	}


static func _market_price_end(mp: Dictionary) -> Dictionary:
	return {
		"market_id": str(mp.market_id),
		"region_name": str(mp.region_name),
		"price_mult": float(mp.price_mult),
		"unit_price": float(mp.unit_price)
	}


## Pure read-only snapshot of the Trade Goods & World Economy ledger (ADR-0006 deep copy, zero mutations,
## safe on null or uninitialized sessions). Returns summary KPIs, all 36 catalogued raw trade goods with
## global output/stock/pricing/top provinces/market prices/crafting uses, all active regional markets with
## specialties/top goods/class prices/trade links, and raw class aggregates (herb1..3, ore1..2, beast1..2,
## special1..2).
static func economy_view(s: Object) -> Dictionary:
	if s == null:
		return _empty_economy_view(0, 0, "", "", "", false)
	var is_obs: bool = _is_observer_mode_obj(s)
	var is_sb: bool = _is_sandbox_mode_obj(s)
	var gd: GameData = s.gd
	var db: WorldDB = s.db
	var loc_id_k: String = str(s.player.location_id) if s.player != null else ""
	var rev_k: int = int(s.get("state_revision")) if s.get("state_revision") != null else 0
	var s_idx_k: int = int(s.call("season_index")) if s.has_method("season_index") else (int(s.year) * 4 + int(s.season))
	var econ_cache_key: Array = [
		rev_k,
		s_idx_k,
		loc_id_k,
		is_obs,
		is_sb,
		_active_locale_tag(),
		s.player.linh_thach if s.player != null else 0,
		_player_craft_sig(s, db),
		_economy_table_sig(db),
		db.count(Provinces.TABLE) if db != null else 0,
	]
	if s.has_method(&"cache_get"):
		var hit_ev: Variant = s.call(&"cache_get", "economy_view", null)
		if hit_ev is Dictionary and (hit_ev as Dictionary).get("key", null) == econ_cache_key:
			return ((hit_ev as Dictionary)["data"] as Dictionary).duplicate(true)
	var player_region_id: String = ""
	var player_region_name: String = ""
	var player_market_id: String = ""
	if db != null and s.player != null and str(s.player.location_id) != "":
		player_region_id = str(db.get_record("places", str(s.player.location_id)).get("region_id", ""))
		if player_region_id != "":
			var pr_rec: Dictionary = db.get_record("regions", player_region_id)
			player_region_name = str(pr_rec.get("name", ""))
			player_market_id = WorldEconomy.market_of_region(db, pr_rec)
	if gd == null:
		return _empty_economy_view(s.year, s.season, player_market_id, player_region_id, player_region_name, is_obs)

	# 1. Build canonical catalogue of all 36 raw trade goods (11 herbs + 25 materials).
	var catalog_ids: Array[String] = []
	var catalog_set: Dictionary = {}
	var catalog_meta: Dictionary = {}
	for raw_entry in Array(gd.herbs()) + Array(gd.materials()):
		if raw_entry is Dictionary:
			var gid: String = str((raw_entry as Dictionary).get("id", ""))
			if gid != "" and not catalog_set.has(gid):
				catalog_set[gid] = true
				catalog_ids.append(gid)
				catalog_meta[gid] = _trade_good_meta(gd, gid)
	var kind_order := {"herb": 0, "ore": 1, "beast": 2, "special": 3}
	catalog_ids.sort_custom(
		func(a: String, b: String) -> bool:
			var ma: Dictionary = catalog_meta[a]
			var mb: Dictionary = catalog_meta[b]
			var ka: int = int(kind_order.get(str(ma.kind), 99))
			var kb: int = int(kind_order.get(str(mb.kind), 99))
			if ka != kb:
				return ka < kb
			if int(ma.rarity) != int(mb.rarity):
				return int(ma.rarity) < int(mb.rarity)
			return a < b
	)

	var class_list: Array = WorldEconomy.class_ids(gd)
	var econ_cfg: Dictionary = gd.file(WorldEconomy.FILE)
	var uval_map: Dictionary = TradeGoods.unit_value_map(gd)

	# 2. Index sects, regions, markets, provinces, production, and specialties from WorldDB.
	var sect_names: Dictionary = {}
	var reg_names: Dictionary = {}
	var reg_holder_names: Dictionary = {}
	var reg_to_market: Dictionary = {}
	var market_recs: Array = []
	var market_by_id: Dictionary = {}
	var market_hub_rid: Dictionary = {}
	var market_reg_name: Dictionary = {}
	var market_holder_name: Dictionary = {}
	var market_prov_count: Dictionary = {}
	var market_settle_acc_sum: Dictionary = {}
	var market_settle_acc_n: Dictionary = {}
	var by_region: Dictionary = {}
	var good_provs: Dictionary = {}

	if db != null:
		for sec in db.all("sects"):
			sect_names[str(sec.get("id", ""))] = str(sec.get("name", ""))
		for reg in db.all("regions"):
			var rid: String = str(reg.get("id", ""))
			reg_names[rid] = str(reg.get("name", ""))
			var h_id: String = str(reg.get("holder", ""))
			reg_holder_names[rid] = str(sect_names.get(h_id, "")) if h_id != "" else ""
		for m_rec in db.all(WorldEconomy.TABLE):
			var mid_s: String = str(m_rec.get("id", ""))
			if mid_s.begins_with("mk:"):
				market_recs.append(m_rec)
				market_by_id[mid_s] = m_rec
		market_recs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.id) < str(b.id))
		for m_rec in market_recs:
			var mid_s: String = str(m_rec.id)
			var h_name: String = str(sect_names.get(str(m_rec.get("sect_id", "")), ""))
			market_holder_name[mid_s] = h_name
			var m_regs: Dictionary = _QCommon.as_dict(m_rec.get("regions", null))
			var hub_pid: String = str(m_rec.get("hub_place_id", ""))
			var hub_rid: String = str(db.get_record("places", hub_pid).get("region_id", "")) if hub_pid != "" else ""
			if hub_rid == "" or (not m_regs.is_empty() and not m_regs.has(hub_rid)):
				var rkeys: Array = m_regs.keys()
				rkeys.sort()
				hub_rid = str(rkeys[0]) if not rkeys.is_empty() else ""
			market_hub_rid[mid_s] = hub_rid
			var r_disp: String = str(reg_names.get(hub_rid, ""))
			market_reg_name[mid_s] = r_disp if r_disp != "" else h_name
			for rid_k in m_regs:
				reg_to_market[str(rid_k)] = mid_s
			market_prov_count[mid_s] = 0
			market_settle_acc_sum[mid_s] = 0.0
			market_settle_acc_n[mid_s] = 0

		var prov_regions_populated: Dictionary = {}
		if db.count(Provinces.TABLE) > 0:
			Provinces.flush_values(db)
			for v in db.all(Provinces.TABLE):
				var rid: String = str(v.get("region_id", ""))
				var mid_v: String = str(reg_to_market.get(rid, ""))
				if mid_v != "":
					market_prov_count[mid_v] = int(market_prov_count.get(mid_v, 0)) + 1
				if str(v.get("kind", "")) != "settlement":
					continue
				if mid_v != "":
					market_settle_acc_sum[mid_v] = (
						float(market_settle_acc_sum.get(mid_v, 0.0)) + float(v.get("access", 1.0))
					)
					market_settle_acc_n[mid_v] = int(market_settle_acc_n.get(mid_v, 0)) + 1
				var pv: Dictionary = _QCommon.as_dict(v.get("production_value", null))
				if pv.is_empty():
					continue
				if rid != "":
					prov_regions_populated[rid] = true
				var mg_str: String = str(v.get("main_good", ""))
				var main_g: String = _top_good_id(pv, gd, mg_str)
				if main_g == "" and mg_str != "":
					main_g = _top_good_id(_QCommon.as_dict(v.get("own_value", null)), gd, mg_str)
				if main_g == "" and mg_str != "":
					main_g = _top_good_id(pv)
				var vid_s: String = str(v.get("id", ""))
				var pid_num: int = (
					int(vid_s.substr(1)) if vid_s.begins_with("v") and vid_s.substr(1).is_valid_int() else 0
				)
				var reg_acc: Dictionary = _QCommon.as_dict(by_region.get(rid, null)) if rid != "" else {}
				for g_k in pv:
					var gid_s: String = str(g_k)
					var gv: float = float(pv[g_k])
					if not catalog_set.has(gid_s) or gv <= 0.0:
						continue
					if rid != "":
						reg_acc[gid_s] = float(reg_acc.get(gid_s, 0.0)) + gv
					if not good_provs.has(gid_s):
						good_provs[gid_s] = []
					(
						(good_provs[gid_s] as Array)
						. append(
							{
								"province_id": pid_num,
								"name": str(v.get("name", vid_s)),
								"region_name": str(reg_names.get(rid, "")),
								"holder_name": str(reg_holder_names.get(rid, "")),
								"value": gv,
								"is_main_good": gid_s == main_g,
							}
						)
					)
				if rid != "":
					by_region[rid] = reg_acc

		for reg in db.all("regions"):
			var rid: String = str(reg.get("id", ""))
			var rpv: Dictionary = _QCommon.as_dict(reg.get("production_value", null))
			if rid == "" or prov_regions_populated.has(rid) or rpv.is_empty():
				continue
			var reg_acc: Dictionary = {}
			for g_k in rpv:
				var gid_s: String = str(g_k)
				if catalog_set.has(gid_s) and float(rpv[g_k]) > 0.0:
					reg_acc[gid_s] = float(rpv[g_k])
			if not reg_acc.is_empty():
				by_region[rid] = reg_acc

	var spec_map: Dictionary = _world_specialties(gd, db, by_region)
	if db != null:
		s.cache_put("world_specialties", {"rev": s.state_revision, "data": spec_map})

	# 3. Per-good and per-market seasonal output, stock & scarcity tables.
	var good_world_out: Dictionary = {}
	var good_producing_regs: Dictionary = {}
	var good_top_reg_out: Dictionary = {}
	var good_reg_vals: Dictionary = {}
	var market_good_out: Dictionary = {}
	var market_total_out: Dictionary = {}
	for m_rec in market_recs:
		market_good_out[str(m_rec.id)] = {}
		market_total_out[str(m_rec.id)] = 0.0
	for rid in by_region:
		var rmap: Dictionary = _QCommon.as_dict(by_region[rid])
		var mid_r: String = str(reg_to_market.get(rid, ""))
		for gid_s in rmap:
			var gv: float = float(rmap[gid_s])
			if gv <= 0.0:
				continue
			good_world_out[gid_s] = float(good_world_out.get(gid_s, 0.0)) + gv
			good_producing_regs[gid_s] = int(good_producing_regs.get(gid_s, 0)) + 1
			if gv > float(good_top_reg_out.get(gid_s, 0.0)):
				good_top_reg_out[gid_s] = gv
			if good_reg_vals.has(gid_s):
				(good_reg_vals[gid_s] as Array).append(gv)
			else:
				good_reg_vals[gid_s] = [gv]
			if mid_r != "":
				var mg_d: Dictionary = market_good_out[mid_r]
				mg_d[gid_s] = float(mg_d.get(gid_s, 0.0)) + gv
				market_total_out[mid_r] = float(market_total_out[mid_r]) + gv

	var theta_s: float = float(_QCommon.as_dict(econ_cfg.get("goods", null)).get("theta_s", 0.25))
	var wsh_rec: Dictionary = db.get_record(WorldEconomy.TABLE, "mk_world_shares") if db != null else {}
	var scarcity_by_mc: Dictionary = {}
	var good_world_stock: Dictionary = {}
	var market_total_stock: Dictionary = {}
	for m_rec in market_recs:
		var mid_s: String = str(m_rec.id)
		scarcity_by_mc[mid_s] = {}
		var m_stock_tot: float = 0.0
		var m_cls: Dictionary = _QCommon.as_dict(m_rec.get("classes", null))
		for cid_k in m_cls:
			var cid_s: String = str(cid_k)
			var c_pool: Dictionary = _QCommon.as_dict(_QCommon.as_dict(m_cls[cid_k]).get("pool", null))
			for g_k in c_pool:
				var sv: float = float(c_pool[g_k])
				if sv > 0.0 and catalog_set.has(str(g_k)):
					good_world_stock[str(g_k)] = float(good_world_stock.get(str(g_k), 0.0)) + sv
					m_stock_tot += sv
			var wsh_c: Dictionary = _QCommon.as_dict(wsh_rec.get(cid_s, null))
			scarcity_by_mc[mid_s][cid_s] = (
				TradeGoods.scarcity(econ_cfg, c_pool, wsh_c, uval_map)
				if (not wsh_c.is_empty() and econ_cfg.has("goods"))
				else {}
			)
		market_total_stock[mid_s] = m_stock_tot

	# 4. Build the 36 goods rows.
	var recipe_index: Dictionary = _build_recipe_herb_index(gd)
	var needed_crafts_set: Dictionary = _player_needed_craft_goods(s, gd, s.player)
	var realized_arb_by_good: Dictionary = {}
	if db != null and not market_recs.is_empty():
		var arb_v: Dictionary = _QueryMarket.net_arbitrage_view(s, 0)
		for list_spec in [["routes", true], ["hypothetical_routes", false]]:
			var is_exec_list: bool = bool(list_spec[1])
			for raw_rt in Array(arb_v.get(str(list_spec[0]), [])):
				if not (raw_rt is Dictionary):
					continue
				var rt: Dictionary = raw_rt as Dictionary
				var rgid: String = str(rt.get("good_id", ""))
				if rgid == "":
					continue
				var margin_v: float = (
					float(rt.get("realized_net_margin_pct", 0.0))
					if is_exec_list
					else float(rt.get("hypothetical_net_margin_pct", 0.0))
				)
				if margin_v <= 0.0:
					continue
				var rt_exec: bool = bool(rt.get("executable", is_exec_list)) if not is_obs else false
				var prev_v: Variant = realized_arb_by_good.get(rgid, null)
				var take: bool = false
				if not (prev_v is Dictionary):
					take = true
				else:
					var pd: Dictionary = prev_v as Dictionary
					var prev_exec: bool = bool(pd.get("executable", false))
					if rt_exec and not prev_exec:
						take = true
					elif rt_exec == prev_exec and margin_v > float(pd.get("margin", 0.0)) + 1e-6:
						take = true
				if take:
					realized_arb_by_good[rgid] = {
						"margin": snappedf(margin_v, 0.1),
						"executable": rt_exec,
						"net_profit": int(rt.get("realized_net_profit", 0)) if is_exec_list else 0,
						"origin_market_id": str(rt.get("origin_market_id", "")),
						"dest_market_id": str(rt.get("dest_market_id", "")),
					}
	var player_market: Dictionary = _QCommon.as_dict(market_by_id.get(player_market_id, null))
	var player_market_cls: Dictionary = (
		_QCommon.as_dict(player_market.get("classes", null)) if not player_market.is_empty() else {}
	)
	var player_reg_pi: Dictionary = (
		_QCommon.as_dict(db.get_record("regions", player_region_id).get("price_index", null))
		if (db != null and player_region_id != "")
		else {}
	)
	var goods_out: Array[Dictionary] = []
	var active_goods_n: int = 0
	var spec_count_n: int = 0
	var world_output_sum: float = 0.0
	var world_stock_sum: float = 0.0
	var class_out_sum: Dictionary = {}
	var class_stock_sum: Dictionary = {}

	for gid_s in catalog_ids:
		var meta: Dictionary = catalog_meta[gid_s]
		var cid_s: String = str(meta.good_class)
		var uval: float = float(meta.unit_value)
		var w_out: float = float(good_world_out.get(gid_s, 0.0))
		var w_stk: float = float(good_world_stock.get(gid_s, 0.0))
		world_output_sum += w_out
		world_stock_sum += w_stk
		class_out_sum[cid_s] = float(class_out_sum.get(cid_s, 0.0)) + w_out
		class_stock_sum[cid_s] = float(class_stock_sum.get(cid_s, 0.0)) + w_stk
		if w_out > 0.0 or w_stk > 0.0:
			active_goods_n += 1
		var is_spec: bool = spec_map.has(gid_s)
		if is_spec:
			spec_count_n += 1

		var qual_regs_n: int = 0
		if good_top_reg_out.has(gid_s) and econ_cfg.has("goods"):
			var bar_g: float = maxf(float(uval_map.get(gid_s, 1.0)) / 16.0, theta_s * float(good_top_reg_out[gid_s]))
			for rv_f in Array(good_reg_vals.get(gid_s, [])):
				if float(rv_f) >= bar_g and float(rv_f) > 0.0:
					qual_regs_n += 1
		var spec_region_names: Array[String] = []
		if is_spec:
			for s_rid in Array(spec_map[gid_s]):
				var s_rname: String = str(reg_names.get(str(s_rid), str(s_rid)))
				if s_rname != "":
					spec_region_names.append(s_rname)

		var m_prices: Array[Dictionary] = []
		var all_mult_sum: float = 0.0
		for m_rec in market_recs:
			var mid_s: String = str(m_rec.id)
			var c_rec: Dictionary = _QCommon.as_dict(_QCommon.as_dict(m_rec.get("classes", null)).get(cid_s, null))
			var sf: float = float(
				_QCommon.as_dict(_QCommon.as_dict(scarcity_by_mc.get(mid_s, null)).get(cid_s, null)).get(gid_s, 1.0)
			)
			var p_mult: float = float(c_rec.get("p", 1.0)) * sf
			all_mult_sum += p_mult
			var stk: float = float(_QCommon.as_dict(c_rec.get("pool", null)).get(gid_s, 0.0))
			var sup: float = float(_QCommon.as_dict(market_good_out.get(mid_s, null)).get(gid_s, 0.0))
			if stk > 0.0 or sup > 0.0:
				(
					m_prices
					. append(
						{
							"market_id": mid_s,
							"region_id": str(market_hub_rid.get(mid_s, "")),
							"region_name": str(market_reg_name.get(mid_s, "")),
							"holder_name": str(market_holder_name.get(mid_s, "")),
							"price_mult": snappedf(p_mult, 0.001),
							"scarcity": snappedf(sf, 0.001),
							"unit_price": snappedf(uval * p_mult, 0.1),
							"stock": snappedf(stk, 0.1),
							"supply": snappedf(sup, 0.1),
						}
					)
				)
		m_prices.sort_custom(
			func(a: Dictionary, b: Dictionary) -> bool:
				return (
					float(a.unit_price) < float(b.unit_price)
					if absf(float(a.unit_price) - float(b.unit_price)) > 1e-6
					else str(a.market_id) < str(b.market_id)
				)
		)

		var avg_mult: float = 1.0
		if not m_prices.is_empty():
			var mp_sum: float = 0.0
			for mp in m_prices:
				mp_sum += float(mp.price_mult)
			avg_mult = mp_sum / float(m_prices.size())
		elif not market_recs.is_empty():
			avg_mult = all_mult_sum / float(market_recs.size())

		var local_cls_p: float = 1.0
		var local_sf: float = 1.0
		var local_stk: float = 0.0
		if not player_market.is_empty():
			var pc_rec: Dictionary = _QCommon.as_dict(player_market_cls.get(cid_s, null))
			local_cls_p = float(player_reg_pi.get(cid_s, float(pc_rec.get("p", 1.0))))
			local_sf = float(
				_QCommon.as_dict(_QCommon.as_dict(scarcity_by_mc.get(player_market_id, null)).get(cid_s, null)).get(
					gid_s, 1.0
				)
			)
			local_stk = float(_QCommon.as_dict(pc_rec.get("pool", null)).get(gid_s, 0.0))
		else:
			# Detached Observer Mode / unattached: use real continental avg price, avg scarcity, and world stock
			# instead of flat 100% / Stock: 0.
			var sf_sum: float = 0.0
			if not m_prices.is_empty():
				for mp_s in m_prices:
					sf_sum += float(mp_s.scarcity)
				local_sf = sf_sum / float(m_prices.size())
			else:
				local_sf = 1.0
			local_cls_p = avg_mult / maxf(0.01, local_sf)
			local_stk = w_stk
		var local_mult: float = local_cls_p * local_sf
		var local_unit_p: float = snappedf(uval * local_mult, 0.1)
		var def_end := {"market_id": "", "region_name": "", "price_mult": 1.0, "unit_price": snappedf(uval, 0.1)}

		var top_p: Array[Dictionary] = []
		if good_provs.has(gid_s):
			var raw_p: Array = good_provs[gid_s]
			raw_p.sort_custom(
				func(a: Dictionary, b: Dictionary) -> bool:
					return (
						float(a.value) > float(b.value)
						if absf(float(a.value) - float(b.value)) > 1e-9
						else int(a.province_id) < int(b.province_id)
					)
			)
			for i in mini(6, raw_p.size()):
				var pr: Dictionary = raw_p[i]
				top_p.append(
					{
						"province_id": int(pr.province_id),
						"name": str(pr.name),
						"region_name": str(pr.region_name),
						"holder_name": str(pr.holder_name),
						"value": snappedf(float(pr.value), 0.1),
						"is_main_good": bool(pr.is_main_good)
					}
				)

		var arb_info: Dictionary = (
			realized_arb_by_good.get(gid_s, {}) as Dictionary
			if realized_arb_by_good.get(gid_s, null) is Dictionary
			else {}
		)
		var r_margin: float = float(arb_info.get("margin", 0.0))
		var min_end: Dictionary = _market_price_end(m_prices[0]) if not m_prices.is_empty() else def_end.duplicate()
		var max_end: Dictionary = (
			_market_price_end(m_prices[m_prices.size() - 1]) if not m_prices.is_empty() else def_end.duplicate()
		)
		var cont_spread_pct: float = (
			snappedf(maxf(0.0, ((float(max_end.price_mult) / maxf(0.01, float(min_end.price_mult))) - 1.0) * 100.0), 0.1)
			if not m_prices.is_empty()
			else 0.0
		)
		var r_orig_mk: String = str(arb_info.get("origin_market_id", ""))
		var r_dest_mk: String = str(arb_info.get("dest_market_id", ""))
		if is_obs and r_orig_mk == "" and not m_prices.is_empty():
			r_orig_mk = str(min_end.market_id)
			r_dest_mk = str(max_end.market_id)
		(
			goods_out
			. append(
				{
					"id": gid_s,
					"name": str(meta.name),
					"kind": str(meta.kind),
					"good_class": cid_s,
					"element": str(meta.element),
					"rarity": int(meta.rarity),
					"unit_value": uval,
					"weight": float(meta.weight),
					"icon": str(meta.icon),
					"class_icon": str(meta.class_icon),
					"is_specialty": is_spec,
					"producing_regions": int(good_producing_regs.get(gid_s, 0)),
					"qualifying_regions": qual_regs_n,
					"specialty_region_names": spec_region_names,
					"world_output": snappedf(w_out, 0.1),
					"world_stock": snappedf(w_stk, 0.1),
					"avg_price_mult": snappedf(avg_mult, 0.001),
					"local_price_mult": snappedf(local_mult, 0.001),
					"local_scarcity": snappedf(local_sf, 0.001),
					"local_stock": snappedf(local_stk, 0.1),
					"local_unit_price": local_unit_p,
					"price_breakdown":
					{
						"base_value": uval,
						"class_price_mult": snappedf(local_cls_p, 0.001),
						"scarcity_factor": snappedf(local_sf, 0.001),
						"local_unit_price": local_unit_p
					},
					"min_market": min_end,
					"max_market": max_end,
					"continental_spread_pct": cont_spread_pct,
					"realized_net_margin": r_margin,
					"realized_net_margin_pct": r_margin,
					"realized_net_profitable": r_margin > 0.0,
					"realized_executable": bool(arb_info.get("executable", false)),
					"realized_net_profit": int(arb_info.get("net_profit", 0)),
					"realized_origin_market": r_orig_mk,
					"realized_dest_market": r_dest_mk,
					"needed_for_player_crafts": needed_crafts_set.has(gid_s),
					"top_provinces": top_p,
					"market_prices": m_prices,
					"used_in_crafts":
					_good_crafting_uses(gd, gid_s, str(meta.kind), int(meta.rarity), str(meta.element), recipe_index),
				}
			)
		)

	# 5. Open trade links, directional flows, and war-severed links.
	var open_links: Array = WorldEconomy.links(gd, db) if db != null else []
	var links_by_market: Dictionary = {}
	var war_severed_by_market: Dictionary = {}
	for m_rec in market_recs:
		links_by_market[str(m_rec.id)] = ([] as Array[Dictionary])
		war_severed_by_market[str(m_rec.id)] = ([] as Array[Dictionary])
	if db != null:
		var mk_links_rec: Dictionary = db.peek_record(WorldEconomy.TABLE, "mk_links")
		for raw_ml in Array(mk_links_rec.get("links", [])):
			if not (raw_ml is Dictionary):
				continue
			var ml: Dictionary = raw_ml as Dictionary
			var ml_a: String = str(ml.get("a", ""))
			var ml_b: String = str(ml.get("b", ""))
			if not market_by_id.has(ml_a) or not market_by_id.has(ml_b):
				continue
			var sa_id: String = str((market_by_id[ml_a] as Dictionary).get("sect_id", ""))
			var sb_id: String = str((market_by_id[ml_b] as Dictionary).get("sect_id", ""))
			var sa_rec: Dictionary = db.peek_record("sects", sa_id) if sa_id != "" else {}
			var sb_rec: Dictionary = db.peek_record("sects", sb_id) if sb_id != "" else {}
			if (
				str(sa_rec.get("status", "")) == "active"
				and str(sb_rec.get("status", "")) == "active"
				and (Array(sa_rec.get("wars", [])).has(sb_id) or Array(sb_rec.get("wars", [])).has(sa_id))
			):
				var is_arr_w: bool = bool(ml.get("array", false))
				(war_severed_by_market[ml_a] as Array).append(
					{
						"other_market_id": ml_b,
						"other_region_name": str(market_reg_name.get(ml_b, "")),
						"other_sect_id": sb_id,
						"other_sect_name": str(sect_names.get(sb_id, sb_id)),
						"is_array": is_arr_w,
						"reason": "war",
					}
				)
				(war_severed_by_market[ml_b] as Array).append(
					{
						"other_market_id": ml_a,
						"other_region_name": str(market_reg_name.get(ml_a, "")),
						"other_sect_id": sa_id,
						"other_sect_name": str(sect_names.get(sa_id, sa_id)),
						"is_array": is_arr_w,
						"reason": "war",
					}
				)
	for l_v in open_links:
		if not (l_v is Dictionary):
			continue
		var l: Dictionary = l_v as Dictionary
		var aid: String = str(l.get("a", ""))
		var bid: String = str(l.get("b", ""))
		if not market_by_id.has(aid) or not market_by_id.has(bid):
			continue
		var ab_flow: float = float(l.get("flow_ab", 0.0))
		var ba_flow: float = float(l.get("flow_ba", 0.0))
		var is_array: bool = bool(l.get("array", false))
		var tot_flow: float = snappedf(ab_flow + ba_flow, 0.1)
		var dir_a: String = (
			"export"
			if (ab_flow > ba_flow * 1.1 and ab_flow > 0.0)
			else ("import" if (ba_flow > ab_flow * 1.1 and ba_flow > 0.0) else "balanced")
		)
		var dir_b: String = "import" if dir_a == "export" else ("export" if dir_a == "import" else "balanced")
		(links_by_market[aid] as Array).append(
			{
				"other_market_id": bid,
				"other_region_name": str(market_reg_name.get(bid, "")),
				"flow_lt": tot_flow,
				"direction": dir_a,
				"is_array": is_array
			}
		)
		(links_by_market[bid] as Array).append(
			{
				"other_market_id": aid,
				"other_region_name": str(market_reg_name.get(aid, "")),
				"flow_lt": tot_flow,
				"direction": dir_b,
				"is_array": is_array
			}
		)

	# 6. Build markets array sorted by total_output descending.
	var cls_cfg: Dictionary = _QCommon.as_dict(econ_cfg.get("classes", null))
	var p_min_map: Dictionary = _QCommon.as_dict(cls_cfg.get("p_min", null))
	var p_max_map: Dictionary = _QCommon.as_dict(cls_cfg.get("p_max", null))
	var p_maxeff_map: Dictionary = _QCommon.as_dict(cls_cfg.get("p_maxeff", null))
	var price_cfg: Dictionary = _QCommon.as_dict(econ_cfg.get("price", null))
	var c_short_f: float = float(price_cfg.get("c_short", 0.35))
	var streak_thr: int = maxi(1, int(price_cfg.get("shortage_streak_seasons", 4)))
	var max_market_season: int = 0
	var markets_out: Array[Dictionary] = []
	var market_class_details: Dictionary = {}
	var chronic_markets_by_class: Dictionary = {}
	for m_rec in market_recs:
		var mid_s: String = str(m_rec.id)
		max_market_season = maxi(max_market_season, int(m_rec.get("season", 0)))
		var m_regs: Dictionary = _QCommon.as_dict(m_rec.get("regions", null))
		var m_cls: Dictionary = _QCommon.as_dict(m_rec.get("classes", null))
		var m_streaks: Dictionary = _QCommon.as_dict(m_rec.get("shortage_streaks", null))
		var m_active_short: Array = Array(m_rec.get("active_shortages", []))
		var m_war_sev: Array[Dictionary] = war_severed_by_market.get(mid_s, [] as Array[Dictionary])
		m_war_sev.sort_custom(
			func(a: Dictionary, b: Dictionary) -> bool: return str(a.other_market_id) < str(b.other_market_id)
		)
		var war_sev_n: int = m_war_sev.size()
		var cls_prices: Dictionary = {}
		var cls_details: Dictionary = {}
		var m_chronic_list: Array[String] = []
		var p_sum: float = 0.0
		for cid_k in m_cls:
			var cid_s: String = str(cid_k)
			var c_rec: Dictionary = _QCommon.as_dict(m_cls[cid_k])
			var c_kind: String = str(c_rec.get("kind", WorldEconomy.kind_of_class(cid_s)))
			var pv_c: float = float(c_rec.get("p", 1.0))
			var imp_c: float = float(c_rec.get("imp", 0.0))
			var exp_c: float = float(c_rec.get("exp", 0.0))
			var streak_n: int = int(m_streaks.get(cid_s, 0))
			var is_chronic: bool = m_active_short.has(cid_s) or streak_n >= streak_thr
			if is_chronic:
				m_chronic_list.append(cid_s)
				if not chronic_markets_by_class.has(cid_s):
					chronic_markets_by_class[cid_s] = ([] as Array[String])
				(chronic_markets_by_class[cid_s] as Array).append(mid_s)
			cls_prices[cid_s] = snappedf(pv_c, 0.001)
			var cov_c: float = float(c_rec.get("cover", 0.0))
			var p_max_base: float = float(p_max_map.get(c_kind, 1.8))
			var p_max_short: float = float(p_maxeff_map.get(c_kind, p_max_base))
			var shortage_ceil_on: bool = cov_c < c_short_f and p_max_short > p_max_base + 1e-6
			var p_max_eff: float = p_max_short if shortage_ceil_on else p_max_base
			cls_details[cid_s] = {
				"price_mult": snappedf(pv_c, 0.001),
				"cover": snappedf(cov_c, 0.001),
				"demand": snappedf(float(c_rec.get("d", 0.0)), 0.1),
				"supply": snappedf(float(c_rec.get("s", 0.0)), 0.1),
				"shortage": snappedf(float(c_rec.get("short", 0.0)), 0.1),
				"net_trade": snappedf(imp_c - exp_c, 0.1),
				"imports": snappedf(imp_c, 0.1),
				"exports": snappedf(exp_c, 0.1),
				"p_min": snappedf(float(p_min_map.get(c_kind, 0.5)), 0.001),
				"p_max": snappedf(p_max_base, 0.001),
				"p_max_shortage": snappedf(p_max_short, 0.001),
				"p_max_effective": snappedf(p_max_eff, 0.001),
				"shortage_ceiling_active": shortage_ceil_on,
				"shortage_streak": streak_n,
				"chronic_shortage": is_chronic,
				"war_severed_links": war_sev_n,
			}
			p_sum += pv_c
		m_chronic_list.sort()
		market_class_details[mid_s] = cls_details
		var avg_p: float = (p_sum / float(m_cls.size())) if not m_cls.is_empty() else 1.0

		var acc_sum: float = 0.0
		var acc_n: int = 0
		for rid_k in m_regs:
			var rm: Dictionary = _QCommon.as_dict(m_regs[rid_k])
			if rm.has("acc"):
				acc_sum += float(rm.get("acc", 1.0))
				acc_n += 1
		var avg_acc: float = (
			(acc_sum / float(acc_n))
			if acc_n > 0
			else (
				float(market_settle_acc_sum[mid_s]) / float(market_settle_acc_n[mid_s])
				if int(market_settle_acc_n.get(mid_s, 0)) > 0
				else 1.0
			)
		)

		var m_specs: Array[Dictionary] = []
		for gid_s in catalog_ids:
			if not spec_map.has(gid_s):
				continue
			for s_rid in Array(spec_map[gid_s]):
				if m_regs.has(str(s_rid)):
					var meta: Dictionary = catalog_meta[gid_s]
					m_specs.append(
						{
							"id": gid_s,
							"name": str(meta.name),
							"icon": str(meta.icon),
							"good_class": str(meta.good_class)
						}
					)
					break

		var mg_pairs: Array = _sorted_val_pairs(_QCommon.as_dict(market_good_out.get(mid_s, null)))
		var top_g: Array[Dictionary] = []
		for i in mini(5, mg_pairs.size()):
			var gid_s: String = str(mg_pairs[i][0])
			var meta: Dictionary = catalog_meta[gid_s]
			top_g.append(
				{
					"id": gid_s,
					"name": str(meta.name),
					"icon": str(meta.icon),
					"good_class": str(meta.good_class),
					"value": snappedf(float(mg_pairs[i][1]), 0.1)
				}
			)

		var m_links: Array[Dictionary] = links_by_market.get(mid_s, [] as Array[Dictionary])
		m_links.sort_custom(
			func(a: Dictionary, b: Dictionary) -> bool:
				return (
					float(a.flow_lt) > float(b.flow_lt)
					if absf(float(a.flow_lt) - float(b.flow_lt)) > 1e-6
					else str(a.other_market_id) < str(b.other_market_id)
				)
		)

		(
			markets_out
			. append(
				{
					"market_id": mid_s,
					"region_id": str(market_hub_rid.get(mid_s, "")),
					"region_name": str(market_reg_name.get(mid_s, "")),
					"holder_name": str(market_holder_name.get(mid_s, "")),
					"is_player_here": mid_s == player_market_id and player_market_id != "",
					"avg_price_mult": snappedf(avg_p, 0.001),
					"total_output": snappedf(float(market_total_out.get(mid_s, 0.0)), 0.1),
					"total_stock": snappedf(float(market_total_stock.get(mid_s, 0.0)), 0.1),
					"province_count": int(market_prov_count.get(mid_s, 0)),
					"avg_access": snappedf(avg_acc, 0.001),
					"specialties": m_specs,
					"top_goods": top_g,
					"class_prices": cls_prices,
					"class_details": cls_details,
					"chronic_shortages": m_chronic_list,
					"links": m_links,
					"war_severed_links": m_war_sev,
					"war_severed_count": war_sev_n,
				}
			)
		)
	markets_out.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			return (
				float(a.total_output) > float(b.total_output)
				if absf(float(a.total_output) - float(b.total_output)) > 1e-6
				else str(a.market_id) < str(b.market_id)
			)
	)

	# 7. Build raw good class summaries (herb1..3, ore1..2, beast1..2, special1..2).
	var player_cls_details: Dictionary = _QCommon.as_dict(market_class_details.get(player_market_id, null))
	var player_war_sev_n: int = (war_severed_by_market.get(player_market_id, []) as Array).size()
	var classes_out: Array[Dictionary] = []
	for cid_v in class_list:
		var cid_s: String = str(cid_v)
		var kind_s: String = WorldEconomy.kind_of_class(cid_s)
		var band_str: String = cid_s.substr(kind_s.length())
		var cp_sum: float = 0.0
		var cp_n: int = 0
		for m_rec in market_recs:
			var m_cls: Dictionary = _QCommon.as_dict(m_rec.get("classes", null))
			if m_cls.has(cid_s):
				cp_sum += float(_QCommon.as_dict(m_cls[cid_s]).get("p", 1.0))
				cp_n += 1
		var avg_cp_v: float = (cp_sum / float(cp_n)) if cp_n > 0 else 1.0
		var loc_cp: float = (
			float(player_reg_pi.get(cid_s, float(_QCommon.as_dict(player_market_cls.get(cid_s, null)).get("p", 1.0))))
			if not player_market.is_empty()
			else avg_cp_v
		)
		var pcd: Dictionary = _QCommon.as_dict(player_cls_details.get(cid_s, null))
		var c_pmin: float = snappedf(float(p_min_map.get(kind_s, 0.5)), 0.001)
		var c_pmax: float = snappedf(float(p_max_map.get(kind_s, 1.8)), 0.001)
		var chr_mkts: Array[String] = []
		if chronic_markets_by_class.has(cid_s):
			for cm in chronic_markets_by_class[cid_s] as Array:
				chr_mkts.append(str(cm))
			chr_mkts.sort()
		(
			classes_out
			. append(
				{
					"id": cid_s,
					"kind": kind_s,
					"rarity_band": int(band_str) if band_str.is_valid_int() else 1,
					"icon": _trade_good_class_icon(cid_s),
					"world_output": snappedf(float(class_out_sum.get(cid_s, 0.0)), 0.1),
					"world_stock": snappedf(float(class_stock_sum.get(cid_s, 0.0)), 0.1),
					"avg_price_mult": snappedf((cp_sum / float(cp_n)) if cp_n > 0 else 1.0, 0.001),
					"local_price_mult": snappedf(loc_cp, 0.001),
					"cover": float(pcd.get("cover", 0.0)),
					"demand": float(pcd.get("demand", 0.0)),
					"supply": float(pcd.get("supply", 0.0)),
					"shortage": float(pcd.get("shortage", 0.0)),
					"net_trade": float(pcd.get("net_trade", 0.0)),
					"p_min": float(pcd.get("p_min", c_pmin)),
					"p_max": float(pcd.get("p_max", c_pmax)),
					"shortage_streak": int(pcd.get("shortage_streak", 0)),
					"chronic_shortage": bool(pcd.get("chronic_shortage", false)),
					"chronic_shortage_markets": chr_mkts,
					"war_severed_links": int(pcd.get("war_severed_links", player_war_sev_n)),
				}
			)
		)

	var spy: int = maxi(1, int(gd.cultivation_rules().get("seasons_per_year", 4)))
	var start_year: int = (
		int(gd.file(WorldBuilder.HISTORY_FILE).get("start_year", 1200))
		if (gd.registry != null and gd.registry.has_file(WorldBuilder.HISTORY_FILE))
		else 1200
	)
	var start_abs: int = start_year * spy
	var cur_abs: int = int(s.season_index()) if s.has_method("season_index") else (int(s.year) * spy + int(s.season))
	var elapsed_seasons: int = maxi(0, maxi(cur_abs - start_abs, max_market_season))
	var market_initialized: bool = elapsed_seasons > 0 or max_market_season > 0

	var cont_price_sum: float = 0.0
	for m_o in markets_out:
		cont_price_sum += float(m_o.get("avg_price_mult", 1.0))
	var cont_avg_price_idx: float = (cont_price_sum / float(markets_out.size())) if not markets_out.is_empty() else 1.0
	var world_money_m: float = _pure_world_money_m(db)

	var out_view := {
		"observer_mode": is_obs,
		"season": s.season,
		"year": s.year,
		"elapsed_seasons": elapsed_seasons,
		"market_initialized": market_initialized,
		"player_market_id": player_market_id,
		"player_region_id": player_region_id,
		"player_region_name": player_region_name,
		"summary":
		{
			"total_goods": catalog_ids.size(),
			"active_goods": active_goods_n,
			"specialty_count": spec_count_n,
			"market_count": markets_out.size(),
			"active_markets": markets_out.size(),
			"active_links": open_links.size(),
			"world_output_lt": snappedf(world_output_sum, 0.1),
			"world_stock_lt": snappedf(world_stock_sum, 0.1),
			"world_money_m": snappedf(world_money_m, 0.1),
			"avg_price_index": snappedf(cont_avg_price_idx, 0.001),
		},
		"goods": goods_out,
		"markets": markets_out,
		"classes": classes_out,
	}
	if s.has_method(&"cache_put"):
		s.call(&"cache_put", "economy_view", {"key": econ_cache_key, "data": out_view})
	return out_view.duplicate(true)


## Pure read-only, cached Economy & Trade Map Lens DTO (ADR-0006, `< 8 ms`, zero `net_arbitrage_view()`,
## zero DB writes, zero RNG). Returns per-province prosperity & pricing, continental market hubs, active and
## war-severed trade flow arcs, and a summary header for the Grand-Strategy Economy & Trade map mode.
static func economy_trade_lens(s: Object) -> Dictionary:
	var empty := {
		"provinces": {},
		"markets": [],
		"trade_flows": [],
		"summary": {
			"total_output_lt": 0.0,
			"total_flow_lt": 0.0,
			"active_routes": 0,
			"severed_routes": 0,
			"richest_market": "",
		},
	}
	if s == null or s.db == null:
		return empty
	var db: WorldDB = s.db
	var gd: GameData = s.gd
	var is_obs: bool = _is_observer_mode_obj(s)
	var omniscient: bool = is_obs or _is_sandbox_mode_obj(s)
	var rev_k: int = int(s.get("state_revision")) if s.get("state_revision") != null else 0
	var s_idx_k: int = int(s.call("season_index")) if s.has_method("season_index") else (int(s.year) * 4 + int(s.season))
	var cache_key: Array = [
		rev_k,
		s_idx_k,
		is_obs,
		omniscient,
		_active_locale_tag(),
		_economy_table_sig(db),
		db.count(Provinces.TABLE),
		db.count("auctions"),
		db.count("sects"),
	]
	if s.has_method(&"cache_get"):
		var hit_v: Variant = s.call(&"cache_get", "economy_trade_lens", null)
		if hit_v is Dictionary and (hit_v as Dictionary).get("key", null) == cache_key:
			return ((hit_v as Dictionary)["data"] as Dictionary).duplicate(true)

	var places_tbl: Dictionary = db.table_view("places")
	var regions_tbl: Dictionary = db.table_view("regions")
	var sects_tbl: Dictionary = db.table_view("sects")
	var econ_tbl: Dictionary = db.table_view(WorldEconomy.TABLE)
	var prov_tbl: Dictionary = db.table_view(Provinces.TABLE)
	var auc_tbl: Dictionary = db.table_view("auctions")

	# 1. Index open auctions by place_id and region_id.
	var open_auc_place: Dictionary = {}
	var open_auc_region: Dictionary = {}
	for raw_a in auc_tbl.values():
		if not (raw_a is Dictionary):
			continue
		var a: Dictionary = raw_a as Dictionary
		var st_a: String = str(a.get("status", "")).strip_edges().to_lower()
		if st_a == "open" or st_a == "active" or st_a == "bidding":
			var apid: String = str(a.get("place_id", ""))
			if apid != "":
				open_auc_place[apid] = true
				var ap_rec: Variant = places_tbl.get(apid, null)
				if ap_rec is Dictionary:
					var arid: String = str((ap_rec as Dictionary).get("region_id", ""))
					if arid != "":
						open_auc_region[arid] = true

	# 2. Index active markets, region -> market mapping, hub tiles, average prices, and chronic shortages.
	var reg_to_market: Dictionary = {}
	var market_by_id: Dictionary = {}
	var market_ids: Array[String] = []
	var market_hub_pid: Dictionary = {}
	var market_hub_tile: Dictionary = {}
	var market_reg_name: Dictionary = {}
	var market_avg_price: Dictionary = {}
	var market_chronic: Dictionary = {}
	var market_auc_open: Dictionary = {}
	var market_output: Dictionary = {}
	var market_good_out: Dictionary = {}
	var econ_cfg: Dictionary = gd.file(WorldEconomy.FILE) if gd != null else {}
	var streak_thr: int = maxi(1, int(_QCommon.as_dict(econ_cfg.get("price", null)).get("shortage_streak_seasons", 4)))

	for raw_mk in econ_tbl.values():
		if not (raw_mk is Dictionary):
			continue
		var m_rec: Dictionary = raw_mk as Dictionary
		var mid: String = str(m_rec.get("id", ""))
		if not mid.begins_with("mk:"):
			continue
		market_by_id[mid] = m_rec
		market_ids.append(mid)
	market_ids.sort()

	for mid in market_ids:
		var m_rec: Dictionary = market_by_id[mid] as Dictionary
		var m_regs: Dictionary = _QCommon.as_dict(m_rec.get("regions", null))
		var hub_pid: String = str(m_rec.get("hub_place_id", ""))
		var hub_tile := Vector2i.ZERO
		var hub_rid: String = ""
		if hub_pid != "" and places_tbl.get(hub_pid) is Dictionary:
			var hp: Dictionary = places_tbl[hub_pid] as Dictionary
			hub_rid = str(hp.get("region_id", ""))
			var t_arr: Array = Array(hp.get("tile", []))
			if t_arr.size() >= 2:
				hub_tile = Vector2i(int(t_arr[0]), int(t_arr[1]))
		if hub_rid == "" or (not m_regs.is_empty() and not m_regs.has(hub_rid)):
			var rkeys: Array = m_regs.keys()
			rkeys.sort()
			if not rkeys.is_empty():
				hub_rid = str(rkeys[0])
		if hub_tile == Vector2i.ZERO and hub_rid != "" and regions_tbl.get(hub_rid) is Dictionary:
			var hr: Dictionary = regions_tbl[hub_rid] as Dictionary
			var ct: Array = Array(hr.get("centre_tile", []))
			if ct.size() >= 2:
				hub_tile = Vector2i(int(ct[0]), int(ct[1]))
		var r_disp: String = ""
		if hub_rid != "" and regions_tbl.get(hub_rid) is Dictionary:
			r_disp = str((regions_tbl[hub_rid] as Dictionary).get("name", ""))
		if r_disp == "":
			var m_sid: String = str(m_rec.get("sect_id", ""))
			if m_sid != "" and sects_tbl.get(m_sid) is Dictionary:
				r_disp = str((sects_tbl[m_sid] as Dictionary).get("name", mid))
			else:
				r_disp = mid

		var has_auc: bool = hub_pid != "" and open_auc_place.has(hub_pid)
		for rid_k in m_regs:
			var rid_s: String = str(rid_k)
			reg_to_market[rid_s] = mid
			if open_auc_region.has(rid_s):
				has_auc = true

		var m_cls: Dictionary = _QCommon.as_dict(m_rec.get("classes", null))
		var m_streaks: Dictionary = _QCommon.as_dict(m_rec.get("shortage_streaks", null))
		var m_active_short: Array = Array(m_rec.get("active_shortages", []))
		var p_sum: float = 0.0
		var chronic_list: Array[String] = []
		for cid_k in m_cls:
			var cid_s: String = str(cid_k)
			var c_rec: Dictionary = _QCommon.as_dict(m_cls[cid_k])
			p_sum += float(c_rec.get("p", 1.0))
			if m_active_short.has(cid_s) or int(m_streaks.get(cid_s, 0)) >= streak_thr:
				chronic_list.append(cid_s)
		chronic_list.sort()
		var avg_p: float = (p_sum / float(m_cls.size())) if not m_cls.is_empty() else 1.0

		market_hub_pid[mid] = hub_pid
		market_hub_tile[mid] = hub_tile
		market_reg_name[mid] = r_disp
		market_avg_price[mid] = snappedf(avg_p, 0.001)
		market_chronic[mid] = chronic_list
		market_auc_open[mid] = has_auc
		market_output[mid] = 0.0
		market_good_out[mid] = {}

	# 3. Single read-only pass over provinces for prosperity, output_lt, treasury_lt, access, and market output.
	var provinces_out: Dictionary = {}
	var total_output_lt: float = 0.0
	var reg_has_prov_output: Dictionary = {}
	for raw_v in prov_tbl.values():
		if not (raw_v is Dictionary):
			continue
		var v: Dictionary = raw_v as Dictionary
		var vid_s: String = str(v.get("id", ""))
		var pid_num: int = (
			int(vid_s.substr(1))
			if vid_s.begins_with("v") and vid_s.substr(1).is_valid_int()
			else int(v.get("province_id", 0))
		)
		if pid_num <= 0:
			continue
		var rid: String = str(v.get("region_id", ""))
		var mid_v: String = str(reg_to_market.get(rid, ""))
		var pv: Dictionary = _QCommon.as_dict(v.get("production_value", null))
		if pv.is_empty():
			pv = _QCommon.as_dict(v.get("own_value", null))
		var out_lt: float = 0.0
		var mg_d: Dictionary = market_good_out[mid_v] as Dictionary if (mid_v != "" and market_good_out.has(mid_v)) else {}
		for g_k in pv:
			var gv: float = float(pv[g_k])
			if gv > 0.0:
				out_lt += gv
				if mid_v != "" and market_good_out.has(mid_v):
					var gs: String = str(g_k)
					mg_d[gs] = float(mg_d.get(gs, 0.0)) + gv
		if out_lt > 0.0:
			total_output_lt += out_lt
			if rid != "":
				reg_has_prov_output[rid] = true
			if mid_v != "":
				market_output[mid_v] = float(market_output.get(mid_v, 0.0)) + out_lt
		var access_f: float = float(v.get("access", 1.0))
		var treas_f: float = float(v.get("treasury", v.get("wealth", 0.0)))
		var dev_f: float = float(v.get("development", v.get("dev", 0.0)))
		var p_mult: float = float(market_avg_price.get(mid_v, 1.0))
		var m_chr: Array = market_chronic.get(mid_v, []) as Array if mid_v != "" else []
		var surplus_s: String = (
			"shortage"
			if (p_mult >= 1.25 or not m_chr.is_empty())
			else ("surplus" if p_mult <= 0.85 else "balanced")
		)
		var out_norm: float = clampf(log(1.0 + maxf(0.0, out_lt)) / 7.5, 0.0, 1.0)
		var acc_norm: float = clampf(access_f / 1.25, 0.0, 1.0)
		var dev_norm: float = clampf(dev_f / 100.0, 0.0, 1.0)
		var prosp: float = snappedf(clampf(out_norm * 0.60 + acc_norm * 0.25 + dev_norm * 0.15, 0.0, 1.0), 0.001)
		provinces_out[pid_num] = {
			"prosperity_score": prosp,
			"output_lt": snappedf(out_lt, 0.1),
			"treasury_lt": snappedf(treas_f, 0.1),
			"access": snappedf(access_f, 0.001),
			"market_id": mid_v,
			"price_mult": p_mult,
			"surplus_status": surplus_s,
		}

	# Fallback for regions without settlement-level production_value records.
	for raw_rg in regions_tbl.values():
		if not (raw_rg is Dictionary):
			continue
		var rg: Dictionary = raw_rg as Dictionary
		var rid_r: String = str(rg.get("id", ""))
		if rid_r == "" or reg_has_prov_output.has(rid_r):
			continue
		var rpv: Dictionary = _QCommon.as_dict(rg.get("production_value", null))
		if rpv.is_empty():
			continue
		var mid_r: String = str(reg_to_market.get(rid_r, ""))
		var r_out: float = 0.0
		for g_k in rpv:
			var gv: float = float(rpv[g_k])
			if gv > 0.0:
				r_out += gv
				if mid_r != "" and market_good_out.has(mid_r):
					var mg_d2: Dictionary = market_good_out[mid_r] as Dictionary
					mg_d2[str(g_k)] = float(mg_d2.get(str(g_k), 0.0)) + gv
		total_output_lt += r_out
		if mid_r != "":
			market_output[mid_r] = float(market_output.get(mid_r, 0.0)) + r_out

	# 4. Build markets summary array and top good name per market.
	var market_top_good_name: Dictionary = {}
	var markets_out: Array = []
	var richest_market: String = ""
	var richest_out: float = -1.0
	for mid in market_ids:
		var m_out_lt: float = snappedf(float(market_output.get(mid, 0.0)), 0.1)
		if m_out_lt > richest_out:
			richest_out = m_out_lt
			richest_market = str(market_reg_name.get(mid, mid))
		var top_gid: String = ""
		var top_gv: float = -1.0
		var mg_map: Dictionary = market_good_out.get(mid, {}) as Dictionary
		for gk in mg_map:
			var gv2: float = float(mg_map[gk])
			if gv2 > top_gv:
				top_gv = gv2
				top_gid = str(gk)
		var top_gname: String = ""
		if top_gid != "":
			if gd != null:
				var hdef: Dictionary = gd.herb(top_gid)
				if not hdef.is_empty():
					top_gname = str(hdef.get("name", top_gid))
				else:
					var mdef: Dictionary = gd.material(top_gid)
					top_gname = str(mdef.get("name", top_gid)) if not mdef.is_empty() else top_gid
			else:
				top_gname = top_gid
		market_top_good_name[mid] = top_gname
		markets_out.append({
			"market_id": mid,
			"hub_place_id": str(market_hub_pid.get(mid, "")),
			"hub_tile": market_hub_tile.get(mid, Vector2i.ZERO),
			"region_name": str(market_reg_name.get(mid, mid)),
			"output_lt": m_out_lt,
			"avg_price_mult": float(market_avg_price.get(mid, 1.0)),
			"chronic_shortages": (market_chronic.get(mid, []) as Array).duplicate(),
			"auction_open": bool(market_auc_open.get(mid, false)),
		})
	markets_out.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			if absf(float(a.output_lt) - float(b.output_lt)) > 1e-6:
				return float(a.output_lt) > float(b.output_lt)
			return str(a.market_id) < str(b.market_id)
	)

	# 5. Build active & war-severed trade_flows.
	var trade_flows: Array = []
	var seen_pairs: Dictionary = {}
	var total_flow_lt: float = 0.0
	var active_routes_n: int = 0
	var severed_routes_n: int = 0
	var open_links: Array = WorldEconomy.links(gd, db) if gd != null else []
	for raw_l in open_links:
		if not (raw_l is Dictionary):
			continue
		var l: Dictionary = raw_l as Dictionary
		var aid: String = str(l.get("a", ""))
		var bid: String = str(l.get("b", ""))
		if not market_by_id.has(aid) or not market_by_id.has(bid):
			continue
		var pair_k: String = "%s|%s" % [aid, bid] if aid < bid else "%s|%s" % [bid, aid]
		seen_pairs[pair_k] = true
		var ab_flow: float = float(l.get("flow_ab", 0.0))
		var ba_flow: float = float(l.get("flow_ba", 0.0))
		var tot_flow: float = snappedf(ab_flow + ba_flow, 0.1)
		var dir_i: int = 1 if (ab_flow > ba_flow * 1.1 and ab_flow > 0.0) else (-1 if (ba_flow > ab_flow * 1.1 and ba_flow > 0.0) else 0)
		var exporter_id: String = aid if dir_i >= 0 else bid
		total_flow_lt += tot_flow
		active_routes_n += 1
		trade_flows.append({
			"from_id": aid,
			"to_id": bid,
			"from_name": str(market_reg_name.get(aid, aid)),
			"to_name": str(market_reg_name.get(bid, bid)),
			"from_tile": market_hub_tile.get(aid, Vector2i.ZERO),
			"to_tile": market_hub_tile.get(bid, Vector2i.ZERO),
			"flow_lt": tot_flow,
			"direction": dir_i,
			"is_array": bool(l.get("array", false)),
			"severed": false,
			"top_good_name": str(market_top_good_name.get(exporter_id, "")),
		})

	var mk_links_rec: Dictionary = db.peek_record(WorldEconomy.TABLE, "mk_links")
	for raw_ml in Array(mk_links_rec.get("links", [])):
		if not (raw_ml is Dictionary):
			continue
		var ml: Dictionary = raw_ml as Dictionary
		var aid2: String = str(ml.get("a", ""))
		var bid2: String = str(ml.get("b", ""))
		if not market_by_id.has(aid2) or not market_by_id.has(bid2):
			continue
		var pair_k2: String = "%s|%s" % [aid2, bid2] if aid2 < bid2 else "%s|%s" % [bid2, aid2]
		if seen_pairs.has(pair_k2):
			continue
		var sa_id: String = str((market_by_id[aid2] as Dictionary).get("sect_id", ""))
		var sb_id: String = str((market_by_id[bid2] as Dictionary).get("sect_id", ""))
		var sa_rec: Dictionary = sects_tbl.get(sa_id, {}) as Dictionary if (sa_id != "" and sects_tbl.get(sa_id) is Dictionary) else {}
		var sb_rec: Dictionary = sects_tbl.get(sb_id, {}) as Dictionary if (sb_id != "" and sects_tbl.get(sb_id) is Dictionary) else {}
		var at_war_ab: bool = (
			str(sa_rec.get("status", "")) == "active"
			and str(sb_rec.get("status", "")) == "active"
			and (Array(sa_rec.get("wars", [])).has(sb_id) or Array(sb_rec.get("wars", [])).has(sa_id))
		)
		if at_war_ab:
			seen_pairs[pair_k2] = true
			severed_routes_n += 1
			trade_flows.append({
				"from_id": aid2,
				"to_id": bid2,
				"from_name": str(market_reg_name.get(aid2, aid2)),
				"to_name": str(market_reg_name.get(bid2, bid2)),
				"from_tile": market_hub_tile.get(aid2, Vector2i.ZERO),
				"to_tile": market_hub_tile.get(bid2, Vector2i.ZERO),
				"flow_lt": 0.0,
				"direction": 0,
				"is_array": bool(ml.get("array", false)),
				"severed": true,
				"top_good_name": str(market_top_good_name.get(aid2, "")),
			})

	var out := {
		"provinces": provinces_out,
		"markets": markets_out,
		"trade_flows": trade_flows,
		"summary": {
			"total_output_lt": snappedf(total_output_lt, 0.1),
			"total_flow_lt": snappedf(total_flow_lt, 0.1),
			"active_routes": active_routes_n,
			"severed_routes": severed_routes_n,
			"richest_market": richest_market,
		},
	}
	if s.has_method(&"cache_put"):
		s.call(&"cache_put", "economy_trade_lens", {"key": cache_key, "data": out})
	return out.duplicate(true)


## Provinces Stage 8: what the player could fund in province [param province_id] for their sect now (its candidates
## there: kind, name, level, cost, repair, the player's purse against it). [] with no sect or nothing to order. A copy.
static func province_orders(s: Object, province_id: int) -> Array:
	if s.player == null or s.player.sect_id == "" or not s.db.has_record("sects", s.player.sect_id):
		return []
	var sect: Dictionary = s.db.get_record("sects", s.player.sect_id)
	var rid: String = Provinces.rid(province_id)
	return (
		SectWorks
		. candidates(s.gd, s.db, sect)
		. filter(func(c): return str(c.province) == rid)
		. map(
			func(c):
				var cost_i: int = int(ceil(float(c.cost)))
				return {
					"kind": str(c.kind),
					"name": str(ProvinceBuildings.kind(s.gd, str(c.kind)).get("name", c.kind)),
					"level": int(c.level),
					"cost": cost_i,
					"repair": bool(c.get("repair", false)),
					"affordable": s.player.linh_thach >= cost_i
				})
	)
