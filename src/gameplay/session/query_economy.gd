extends RefCounted
## Read-only Regions, Provinces, and World Economy projections (ADR-0006).
##
## Extracted read-only collaborator behind [GameQuery]. Holds zero `static var` mutable caches
## (ADR-0006, AC-GL-30) and zero back-references to [GameQuery] or [GameSession].

const _QCommon := preload("res://src/gameplay/session/query_common.gd")


## The regions for the map's names and the political map (art bible 7.14; hud.md Map zoom and the political map):
## [{id, name, name_han, centre: [x, y] tile, grid_id (the grid's REGN value), holder_key and holder_name (the holding
## great sect, "" when none)}], every region: names and great sects' holdings are common knowledge (travel-map.md
## rule 14).
static func regions(s: Object) -> Array:
	var out: Array = []
	for r in s.db.all("regions"):
		var h: Dictionary = _holder_sect(s, str(r.get("holder", "")))
		var great: bool = str(h.get("kind", "")) == "great"
		out.append({"id": str(r.id), "name": str(r.get("name", "")), "name_han": str(r.get("name_han", "")),
			"centre": Array(r.get("centre_tile", [0, 0])), "grid_id": int(r.get("continent_id", 0)),
			"holder_key": str(h.get("key", "")) if great else "", "holder_name": str(h.get("name", "")) if great else ""})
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
	var shapes: Array = s.gd.file("world_provinces").get("provinces", [])
	var has_live: bool = s.db != null and s.db.count(Provinces.TABLE) > 0
	var spec_map: Dictionary = {}
	if has_live:
		Provinces.flush_values(s.db)
		spec_map = _world_specialties_cached(s)
	# provinces-runtime Stage 8: the map modes read the live development, goods, population and access (deep copies)
	var out: Array = []
	for r_v in shapes:
		if not (r_v is Dictionary):
			continue
		var r: Dictionary = r_v as Dictionary
		var live: Dictionary = s.db.get_record(Provinces.TABLE, Provinces.rid(int(r.get("id", 0)))) if has_live else {}
		var c: Dictionary = r.duplicate(true)
		var r_st_v: Variant = c.get("stats", null)
		var st: Dictionary = (r_st_v as Dictionary) if r_st_v is Dictionary else {}
		if live.is_empty():
			_enrich_bake_good_fields(st, s.gd)
		else:
			_live_numbers(st, live, s.gd, spec_map)
		c["stats"] = st
		out.append(c)
	return out


# Canonical trade-good icon path: individual good icon when main_good_item is set, else class icon, else "".
static func _trade_good_icon(good_id: String, good_class: String = "") -> String:
	if good_id != "":
		return "res://assets/icons/trade_goods/%s.png" % good_id
	if good_class != "":
		return "res://assets/icons/trade_goods/class_%s.png" % good_class
	return ""


static func _trade_good_class_icon(good_class: String) -> String:
	return ("res://assets/icons/trade_goods/class_%s.png" % good_class) if good_class != "" else ""


static func _trade_good_display_name(gd: GameData, good_id: String) -> String:
	if good_id == "":
		return ""
	if gd == null:
		return good_id
	var h: Dictionary = gd.herb(good_id)
	if not h.is_empty():
		return str(h.get("name", good_id))
	var m: Dictionary = gd.material(good_id)
	if not m.is_empty():
		return str(m.get("name", good_id))
	return good_id


static func _trade_good_meta(gd: GameData, good_id: String) -> Dictionary:
	var kind: String = WorldEconomy.kind_of(gd, good_id) if gd != null else "ore"
	var good_class: String = WorldEconomy.class_of(gd, good_id) if gd != null else "ore1"
	var h: Dictionary = gd.herb(good_id) if gd != null else {}
	var name_s: String = good_id
	var element_s: String = ""
	var rarity_i: int = 1
	var uval: float = 1.0
	var weight_f: float = 1.0
	if not h.is_empty():
		name_s = str(h.get("name", good_id))
		kind = "herb"
		element_s = str(h.get("element", ""))
		rarity_i = int(h.get("rarity", 1))
		uval = TradeGoods.unit_value(gd, good_id)
		weight_f = float(h.get("weight", 1.0))
	elif gd != null:
		var m: Dictionary = gd.material(good_id)
		if not m.is_empty():
			name_s = str(m.get("name", good_id))
			element_s = str(m.get("element", ""))
			rarity_i = int(m.get("rarity", 1))
			uval = TradeGoods.unit_value(gd, good_id)
			weight_f = float(m.get("weight", 1.0))
	return {
		"id": good_id,
		"name": name_s,
		"kind": kind,
		"good_class": good_class,
		"element": element_s,
		"rarity": rarity_i,
		"unit_value": uval,
		"weight": weight_f,
		"icon": _trade_good_icon(good_id, good_class),
		"class_icon": _trade_good_class_icon(good_class),
	}


# Highest-output individual named trade good ID from a {good_id: value} map, tie-broken deterministically by id.
# When [param class_filter] is non-empty and [param gd] is provided, restricts candidates to goods of that raw class.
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


static func _enrich_bake_good_fields(st: Dictionary, gd: GameData) -> void:
	var main_item: String = str(st.get("main_good_item", ""))
	var mg_v: Variant = st.get("main_good", null)
	var mg_cls: String = "" if mg_v == null else str(mg_v)
	st["main_good_item"] = main_item
	st["main_good_item_name"] = _trade_good_display_name(gd, main_item) if main_item != "" else ""
	st["main_good_icon"] = _trade_good_icon(main_item, mg_cls)
	st["main_good_is_specialty"] = false
	st["main_good_output"] = 0.0


# The live numbers a province view and the map modes share: population, capacity, development (built levels plus
# population units, the panel's index), main and secondary goods, named main good item/icon, slots, access,
# infrastructure and usage (F6).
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
	if main_item == "" and str(st.get("main_good_item", "")) != "":
		main_item = str(st.get("main_good_item", ""))
	var mg_out: float = 0.0
	if main_item != "":
		mg_out = float(pv.get(main_item, 0.0))
		if mg_out <= 0.0:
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
			if str(v.get("kind", "")) != "settlement":
				continue
			var rid: String = str(v.get("region_id", ""))
			if rid == "":
				continue
			var pv: Dictionary = _QCommon.as_dict(v.get("production_value", null))
			if pv.is_empty():
				continue
			prov_regions[rid] = true
			var acc_v: Variant = by_region.get(rid, null)
			var acc: Dictionary = acc_v as Dictionary if acc_v is Dictionary else {}
			for g_k in pv:
				var gv: float = float(pv[g_k])
				if gv > 0.0:
					var gs: String = str(g_k)
					acc[gs] = float(acc.get(gs, 0.0)) + gv
			by_region[rid] = acc
	for r in db.all("regions"):
		var rid: String = str(r.get("id", ""))
		if rid == "" or prov_regions.has(rid):
			continue
		var rpv: Dictionary = _QCommon.as_dict(r.get("production_value", null))
		if rpv.is_empty():
			continue
		var acc: Dictionary = {}
		for g_k in rpv:
			var gv: float = float(rpv[g_k])
			if gv > 0.0:
				acc[str(g_k)] = gv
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
	if by_region.is_empty():
		return {}
	return TradeGoods.specialties(econ_cfg, by_region, TradeGoods.unit_value_map(gd))


# Session-scoped ephemeral cache for world specialties in non-serialized s._read_cache (ADR-0006; zero static vars).
static func _world_specialties_cached(s: Object) -> Dictionary:
	if s == null or s.gd == null or s.db == null:
		return {}
	var cached_v: Variant = s._read_cache.get("world_specialties", null)
	if cached_v is Dictionary and int((cached_v as Dictionary).get("rev", -1)) == s.state_revision:
		var data_v: Variant = (cached_v as Dictionary).get("data", null)
		if data_v is Dictionary:
			return data_v as Dictionary
	var spec_map: Dictionary = _world_specialties(s.gd, s.db)
	s.cache_put("world_specialties", {"rev": s.state_revision, "data": spec_map})
	return spec_map


static func _province_good_rows(gd: GameData, src_map: Dictionary, own_map: Dictionary, spec_map: Dictionary, own_only: bool) -> Array[Dictionary]:
	var pairs: Array = []
	for g_k in src_map:
		var gv: float = float(src_map[g_k])
		if gv <= 0.0:
			continue
		pairs.append([str(g_k), gv])
	pairs.sort_custom(func(a: Array, b: Array) -> bool:
		var va: float = float(a[1])
		var vb: float = float(b[1])
		if absf(va - vb) > 1e-9:
			return va > vb
		return str(a[0]) < str(b[0])
	)
	var out: Array[Dictionary] = []
	for p in pairs:
		var gid: String = str(p[0])
		var val: float = float(p[1])
		var own_v: float = val if own_only else float(own_map.get(gid, 0.0))
		var wild_v: float = 0.0 if own_only else maxf(0.0, val - own_v)
		var meta: Dictionary = _trade_good_meta(gd, gid)
		var uval: float = maxf(1.0, float(meta.unit_value))
		out.append({
			"id": gid,
			"name": str(meta.name),
			"good_class": str(meta.good_class),
			"kind": str(meta.kind),
			"element": str(meta.element),
			"rarity": int(meta.rarity),
			"value": snappedf(val, 0.01),
			"own_value": snappedf(own_v, 0.01),
			"from_wilds": snappedf(wild_v, 0.01),
			"unit_value": uval,
			"units_est": snappedf(val / uval, 0.01),
			"is_specialty": spec_map.has(gid),
			"icon": str(meta.icon),
			"class_icon": str(meta.class_icon),
		})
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
	if province_id >= 1 and province_id <= shapes.size() and int((shapes[province_id - 1] as Dictionary).get("id", -1)) == province_id:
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
	rec["holder_name"] = str(s.db.get_record("sects", holder).get("name", "")) if (s.db != null and holder != "") else ""
	var by_cid: Dictionary = {}
	if s.db != null:
		if not live.is_empty() and live.has("places"):
			for pid in Array(live["places"]):
				var p: Dictionary = s.db.get_record("places", str(pid))
				if not p.is_empty():
					by_cid[int(p.get("continent_id", -1))] = p
			var sp_id: String = str(live.get("seat_place", ""))
			if sp_id != "":
				var sp: Dictionary = s.db.get_record("places", sp_id)
				if not sp.is_empty():
					by_cid[int(sp.get("continent_id", -1))] = sp
		else:
			for p in s.db.all("places"):
				by_cid[int(p.get("continent_id", -1))] = p
	var ids: Dictionary = {}
	var order: Array = []
	if rec.get("seat_place") != null:
		order.append(int(rec.seat_place))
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
		if s.db != null and str(p.get("kind", "")) == "minor_seat" and str(p.get("sect_id", "")) != "" and str(rec.lord_name) == "":
			rec["lord_name"] = str(s.db.get_record("sects", str(p.sect_id)).get("name", ""))
	rec["place_ids"] = ids
	rec["art_order"] = order
	# ADR-0008 Stage 1: the live province record replaces the bake for what is live (production by class, goods,
	# population, slots); buildings, infrastructure and access stay the bake's start values until Stages 2 and 6
	if not live.is_empty():
		Provinces.flush_values(s.db)
		var st: Dictionary = rec.get("stats", {})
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
		st["main_good"] = null if str(live.get("main_good", "")) == "" else str(live.main_good)
		st["secondary_goods"] = Array(live.get("secondary_goods", [])).duplicate()
		st["population"] = snappedf(float(live.get("population", 0.0)), 0.01)
		var spec_map: Dictionary = _world_specialties_cached(s)
		_live_numbers(st, live, s.gd, spec_map)   # Stage 8: population, capacity, development, main_good_item/icon, access, infra, usage
		var raw_prod: Dictionary = _QCommon.as_dict(live.get("production_value", null))
		var eff_prod: Dictionary = raw_prod if not raw_prod.is_empty() else raw_own
		var prod_goods: Array[Dictionary] = _province_good_rows(s.gd, eff_prod, raw_own, spec_map, false)
		var own_goods: Array[Dictionary] = _province_good_rows(s.gd, raw_own, raw_own, spec_map, true)
		var by_cls: Dictionary = {}
		for row in prod_goods:
			var gc: String = str(row.good_class)
			if not by_cls.has(gc):
				var bucket: Array[Dictionary] = []
				by_cls[gc] = bucket
			(by_cls[gc] as Array).append(row.duplicate(true))
		var main_item_id: String = str(st.get("main_good_item", ""))
		var sec_items: Array[Dictionary] = []
		for row in prod_goods:
			if str(row.id) == main_item_id:
				continue
			sec_items.append({
				"id": str(row.id),
				"name": str(row.name),
				"good_class": str(row.good_class),
				"value": float(row.value),
				"icon": str(row.icon),
				"is_specialty": bool(row.is_specialty),
			})
			if sec_items.size() >= 3:
				break
		st["production_goods"] = prod_goods
		st["own_goods"] = own_goods
		st["goods_by_class"] = by_cls
		st["secondary_good_items"] = sec_items
		# Stage 2: the live buildings with their states (the panel lists kind, name and level)
		st["buildings"] = Array(live.get("buildings", [])).filter(func(b): return str(b.get("state", "")) != "cancelled").map(func(b):
			return {"kind": str(b.kind), "name": str(ProvinceBuildings.kind(s.gd, str(b.kind)).get("name", b.kind)),
				"level": int(b.get("level", 0)), "target": int(b.get("target", 0)), "state": str(b.get("state", "active"))})
		st["live"] = true
		# Stage 7: each modifier as its own line with its source (rule 12), and the province's states
		st["modifiers"] = Array(live.get("modifiers", [])).map(func(m):
			var pct: int = int(round(float(m.get("value", 0.0)) * 100.0))
			var what: String = "%s%s %+d %%" % [str(m.get("stat", "")), (" of " + str(m.scope)) if str(m.get("scope", "")) != "" else "", pct]
			var left: String = (" (%d seasons)" % int(m.seasons)) if int(m.get("seasons", -1)) > 0 else ""
			return {"text": what + left, "source": str(m.get("source", "")), "event": str(m.get("event", ""))})
		st["states"] = Array(live.get("states", ["normal"])).duplicate()
		rec["stats"] = st
		rec["orders"] = province_orders(s, province_id)   # Stage 8: what the player could fund here
	else:
		var st_empty: Dictionary = rec.get("stats", {})
		_enrich_bake_good_fields(st_empty, s.gd)
		var empty_prod: Array[Dictionary] = []
		var empty_own: Array[Dictionary] = []
		var empty_sec: Array[Dictionary] = []
		st_empty["production_goods"] = empty_prod
		st_empty["own_goods"] = empty_own
		st_empty["goods_by_class"] = {}
		st_empty["secondary_good_items"] = empty_sec
		rec["stats"] = st_empty
	return rec


static func _build_recipe_herb_index(gd: GameData) -> Dictionary:
	var by_herb: Dictionary = {}   # herb_id -> Array[String]
	var by_elem: Dictionary = {}   # element -> Array of [recipe_idx: int, rname: String]
	if gd == null:
		return {"by_herb": by_herb, "by_elem": by_elem, "ref_min": [1, 2, 3, 4, 4], "tal_min": [1, 2, 3, 4, 4]}
	var r_idx: int = 0
	for r_v in gd.recipes():
		if not (r_v is Dictionary):
			r_idx += 1
			continue
		var r: Dictionary = r_v as Dictionary
		var rname: String = str(r.get("name", r.get("id", "")))
		var direct_herbs: Dictionary = {}
		var elem_set: Dictionary = {}
		var ings_v: Variant = r.get("ingredients", null)
		if ings_v is Array:
			for ing_v in ings_v as Array:
				if not (ing_v is Dictionary):
					continue
				var ing: Dictionary = ing_v as Dictionary
				var h_id: String = str(ing.get("herb", ""))
				if h_id != "":
					direct_herbs[h_id] = true
				var u_id: String = str(ing.get("usual", ""))
				if u_id != "":
					direct_herbs[u_id] = true
				var el_s: String = str(ing.get("element", ""))
				if el_s != "":
					elem_set[el_s] = true
		for hid in direct_herbs:
			var arr_v: Variant = by_herb.get(hid, null)
			var arr: Array
			if arr_v is Array:
				arr = arr_v as Array
			else:
				arr = []
				by_herb[hid] = arr
			if not arr.has(rname):
				arr.append(rname)
		for el_s in elem_set:
			var earr_v: Variant = by_elem.get(el_s, null)
			var earr: Array
			if earr_v is Array:
				earr = earr_v as Array
			else:
				earr = []
				by_elem[el_s] = earr
			earr.append([r_idx, rname])
		r_idx += 1
	return {
		"by_herb": by_herb,
		"by_elem": by_elem,
		"ref_min": Array(gd.file("crafting_refining").get("min_rarity", [1, 2, 3, 4, 4])),
		"tal_min": Array(gd.file("crafting_talismans").get("min_rarity", [1, 2, 3, 4, 4])),
	}


static func _good_crafting_uses(gd: GameData, good_id: String, kind: String, rarity: int, element: String, recipe_index: Dictionary = {}) -> Array[String]:
	var uses: Array[String] = []
	if gd == null:
		return uses
	var idx: Dictionary = recipe_index if not recipe_index.is_empty() else _build_recipe_herb_index(gd)
	if kind == "herb":
		var by_herb: Dictionary = _QCommon.as_dict(idx.get("by_herb", null))
		var direct_v: Variant = by_herb.get(good_id, null)
		if direct_v is Array and not (direct_v as Array).is_empty():
			for rname in direct_v as Array:
				uses.append(str(rname))
			return uses
		var h: Dictionary = gd.herb(good_id)
		var h_elems_v: Variant = h.get("elements", null)
		var h_elems: Array = h_elems_v as Array if h_elems_v is Array else []
		if h_elems.is_empty() and element != "":
			h_elems = [element]
		var by_elem: Dictionary = _QCommon.as_dict(idx.get("by_elem", null))
		if h_elems.size() == 1:
			var rows_v: Variant = by_elem.get(str(h_elems[0]), null)
			if rows_v is Array:
				for pair in rows_v as Array:
					var rn: String = str((pair as Array)[1])
					if not uses.has(rn):
						uses.append(rn)
						if uses.size() >= 3:
							break
		elif h_elems.size() > 1:
			var merged: Array = []
			for el_v in h_elems:
				var rows_v: Variant = by_elem.get(str(el_v), null)
				if rows_v is Array:
					merged.append_array(rows_v as Array)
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
	var ref_min: Array = idx.get("ref_min", [1, 2, 3, 4, 4]) as Array
	var ref_max_t: int = 0
	for i in ref_min.size():
		if rarity >= int(ref_min[i]):
			ref_max_t = i + 1
	if ref_max_t == 1:
		uses.append("Artifacts (T1)")
	elif ref_max_t > 1:
		uses.append("Artifacts (T1–T%d)" % ref_max_t)
	var tal_min: Array = idx.get("tal_min", [1, 2, 3, 4, 4]) as Array
	var tal_max_t: int = 0
	for i in tal_min.size():
		if rarity >= int(tal_min[i]):
			tal_max_t = i + 1
	if tal_max_t == 1:
		uses.append("Talismans (T1)")
	elif tal_max_t > 1:
		uses.append("Talismans (T1–T%d)" % tal_max_t)
	if kind == "ore" and (good_id == "huyen_hoang_thach" or element == "tho"):
		uses.append("Formations")
	elif kind == "beast" and (good_id.contains("yeu_dan") or good_id == "yeu_hon_tinh"):
		uses.append("Spirit Beasts & Insects")
	elif kind == "special":
		uses.append("High-Tier Catalysts")
	return uses


## Pure read-only snapshot of the Trade Goods & World Economy ledger (ADR-0006 deep copy, zero mutations,
## safe on null or uninitialized sessions). Returns summary KPIs, all 36 catalogued raw trade goods with
## global output/stock/pricing/top provinces/market prices/crafting uses, all active regional markets with
## specialties/top goods/class prices/trade links, and raw class aggregates (herb1..3, ore1..2, beast1..2,
## special1..2).
static func economy_view(s: Object) -> Dictionary:
	var empty_summary := {
		"total_goods": 0,
		"active_goods": 0,
		"specialty_count": 0,
		"market_count": 0,
		"active_links": 0,
		"world_output_lt": 0.0,
		"world_stock_lt": 0.0,
	}
	if s == null:
		var empty_goods: Array[Dictionary] = []
		var empty_markets: Array[Dictionary] = []
		var empty_classes: Array[Dictionary] = []
		return {
			"season": 0,
			"year": 0,
			"player_market_id": "",
			"player_region_id": "",
			"player_region_name": "",
			"summary": empty_summary,
			"goods": empty_goods,
			"markets": empty_markets,
			"classes": empty_classes,
		}
	var gd: GameData = s.gd
	var db: WorldDB = s.db
	var season_i: int = s.season
	var year_i: int = s.year
	var player_region_id: String = ""
	var player_region_name: String = ""
	var player_market_id: String = ""
	if db != null and s.player != null and str(s.player.location_id) != "":
		var pl_rec: Dictionary = db.get_record("places", str(s.player.location_id))
		player_region_id = str(pl_rec.get("region_id", ""))
		if player_region_id != "":
			var pr_rec: Dictionary = db.get_record("regions", player_region_id)
			player_region_name = str(pr_rec.get("name", ""))
			player_market_id = WorldEconomy.market_of_region(db, pr_rec)
	if gd == null:
		var empty_goods2: Array[Dictionary] = []
		var empty_markets2: Array[Dictionary] = []
		var empty_classes2: Array[Dictionary] = []
		return {
			"season": season_i,
			"year": year_i,
			"player_market_id": player_market_id,
			"player_region_id": player_region_id,
			"player_region_name": player_region_name,
			"summary": empty_summary,
			"goods": empty_goods2,
			"markets": empty_markets2,
			"classes": empty_classes2,
		}

	# 1. Build the canonical catalogue of all 36 raw trade goods (11 herbs + 25 materials).
	var catalog_ids: Array[String] = []
	var catalog_set: Dictionary = {}
	var catalog_meta: Dictionary = {}
	for h_v in gd.herbs():
		if not (h_v is Dictionary):
			continue
		var hid: String = str((h_v as Dictionary).get("id", ""))
		if hid == "" or catalog_set.has(hid):
			continue
		catalog_set[hid] = true
		catalog_ids.append(hid)
		catalog_meta[hid] = _trade_good_meta(gd, hid)
	for m_v in gd.materials():
		if not (m_v is Dictionary):
			continue
		var mid_g: String = str((m_v as Dictionary).get("id", ""))
		if mid_g == "" or catalog_set.has(mid_g):
			continue
		catalog_set[mid_g] = true
		catalog_ids.append(mid_g)
		catalog_meta[mid_g] = _trade_good_meta(gd, mid_g)

	var kind_order := {"herb": 0, "ore": 1, "beast": 2, "special": 3}
	catalog_ids.sort_custom(func(a: String, b: String) -> bool:
		var ma: Dictionary = catalog_meta[a]
		var mb: Dictionary = catalog_meta[b]
		var ka: int = int(kind_order.get(str(ma.kind), 99))
		var kb: int = int(kind_order.get(str(mb.kind), 99))
		if ka != kb:
			return ka < kb
		var ra: int = int(ma.rarity)
		var rb: int = int(mb.rarity)
		if ra != rb:
			return ra < rb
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
	var good_provs: Dictionary = {}   # gid -> Array[Dictionary]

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
			if not mid_s.begins_with("mk:"):
				continue
			market_recs.append(m_rec)
			market_by_id[mid_s] = m_rec
		market_recs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.id) < str(b.id))
		for m_rec in market_recs:
			var mid_s: String = str(m_rec.id)
			var m_sect: String = str(m_rec.get("sect_id", ""))
			var h_name: String = str(sect_names.get(m_sect, ""))
			market_holder_name[mid_s] = h_name
			var m_regs: Dictionary = _QCommon.as_dict(m_rec.get("regions", null))
			var hub_rid: String = ""
			var hub_pid: String = str(m_rec.get("hub_place_id", ""))
			if hub_pid != "":
				hub_rid = str(db.get_record("places", hub_pid).get("region_id", ""))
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

		# Aggregate province production (settlements only for totals to prevent wild double-counting) and province metadata.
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
					market_settle_acc_sum[mid_v] = float(market_settle_acc_sum.get(mid_v, 0.0)) + float(v.get("access", 1.0))
					market_settle_acc_n[mid_v] = int(market_settle_acc_n.get(mid_v, 0)) + 1
				var pv: Dictionary = _QCommon.as_dict(v.get("production_value", null))
				if pv.is_empty():
					continue
				if rid != "":
					prov_regions_populated[rid] = true
				var mg_str: String = str(v.get("main_good", ""))
				var main_g: String = _top_good_id(pv, gd, mg_str)
				if main_g == "" and mg_str != "":
					var ov: Dictionary = _QCommon.as_dict(v.get("own_value", null))
					main_g = _top_good_id(ov, gd, mg_str)
				if main_g == "" and mg_str != "":
					main_g = _top_good_id(pv)
				var vid_s: String = str(v.get("id", ""))
				var pid_num: int = int(vid_s.substr(1)) if vid_s.begins_with("v") and vid_s.substr(1).is_valid_int() else 0
				var pname: String = str(v.get("name", vid_s))
				var rname: String = str(reg_names.get(rid, ""))
				var hname: String = str(reg_holder_names.get(rid, ""))
				var reg_acc_v: Variant = by_region.get(rid, null) if rid != "" else null
				var reg_acc: Dictionary = reg_acc_v as Dictionary if reg_acc_v is Dictionary else {}
				for g_k in pv:
					var gid_s: String = str(g_k)
					if not catalog_set.has(gid_s):
						continue
					var gv: float = float(pv[g_k])
					if gv <= 0.0:
						continue
					if rid != "":
						reg_acc[gid_s] = float(reg_acc.get(gid_s, 0.0)) + gv
					if not good_provs.has(gid_s):
						good_provs[gid_s] = []
					(good_provs[gid_s] as Array).append({
						"province_id": pid_num,
						"name": pname,
						"region_name": rname,
						"holder_name": hname,
						"value": gv,
						"is_main_good": gid_s == main_g,
					})
				if rid != "":
					by_region[rid] = reg_acc

		# Fallback to region.production_value for regions without live settlement province production.
		for reg in db.all("regions"):
			var rid: String = str(reg.get("id", ""))
			if rid == "" or prov_regions_populated.has(rid):
				continue
			var rpv: Dictionary = _QCommon.as_dict(reg.get("production_value", null))
			if rpv.is_empty():
				continue
			var reg_acc: Dictionary = {}
			for g_k in rpv:
				var gid_s: String = str(g_k)
				if not catalog_set.has(gid_s):
					continue
				var gv: float = float(rpv[g_k])
				if gv > 0.0:
					reg_acc[gid_s] = gv
			if not reg_acc.is_empty():
				by_region[rid] = reg_acc

	var spec_map: Dictionary = _world_specialties(gd, db, by_region)
	if db != null:
		s.cache_put("world_specialties", {"rev": s.state_revision, "data": spec_map})

	# 3. Per-good and per-market seasonal output & stock + per-(market, class) scarcity tables.
	var good_world_out: Dictionary = {}
	var good_producing_regs: Dictionary = {}
	var good_top_reg_out: Dictionary = {}
	var good_reg_vals: Dictionary = {}   # gid -> Array[float]
	var market_good_out: Dictionary = {}
	var market_total_out: Dictionary = {}
	for m_rec in market_recs:
		var mid_s: String = str(m_rec.id)
		market_good_out[mid_s] = {}
		market_total_out[mid_s] = 0.0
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
			var rv_arr_v: Variant = good_reg_vals.get(gid_s, null)
			if rv_arr_v is Array:
				(rv_arr_v as Array).append(gv)
			else:
				good_reg_vals[gid_s] = [gv]
			if mid_r != "":
				var mg_d: Dictionary = market_good_out[mid_r]
				mg_d[gid_s] = float(mg_d.get(gid_s, 0.0)) + gv
				market_total_out[mid_r] = float(market_total_out[mid_r]) + gv

	var goods_cfg: Dictionary = _QCommon.as_dict(econ_cfg.get("goods", null))
	var theta_s: float = float(goods_cfg.get("theta_s", 0.25))

	var wsh_rec: Dictionary = db.get_record(WorldEconomy.TABLE, "mk_world_shares") if db != null else {}
	var scarcity_by_mc: Dictionary = {}   # mid -> {cid -> {good -> sf}}
	var good_world_stock: Dictionary = {}
	var market_total_stock: Dictionary = {}
	for m_rec in market_recs:
		var mid_s: String = str(m_rec.id)
		scarcity_by_mc[mid_s] = {}
		var m_stock_tot: float = 0.0
		var m_cls: Dictionary = _QCommon.as_dict(m_rec.get("classes", null))
		for cid_k in m_cls:
			var cid_s: String = str(cid_k)
			var c_rec: Dictionary = _QCommon.as_dict(m_cls[cid_k])
			var c_pool: Dictionary = _QCommon.as_dict(c_rec.get("pool", null))
			for g_k in c_pool:
				var gid_s: String = str(g_k)
				var sv: float = float(c_pool[g_k])
				if sv > 0.0 and catalog_set.has(gid_s):
					good_world_stock[gid_s] = float(good_world_stock.get(gid_s, 0.0)) + sv
					m_stock_tot += sv
			var wsh_c: Dictionary = _QCommon.as_dict(wsh_rec.get(cid_s, null))
			if not wsh_c.is_empty() and econ_cfg.has("goods"):
				scarcity_by_mc[mid_s][cid_s] = TradeGoods.scarcity(econ_cfg, c_pool, wsh_c, uval_map)
			else:
				scarcity_by_mc[mid_s][cid_s] = {}
		market_total_stock[mid_s] = m_stock_tot

	# 4. Build the 36 goods rows.
	var recipe_index: Dictionary = _build_recipe_herb_index(gd)
	var player_market: Dictionary = _QCommon.as_dict(market_by_id.get(player_market_id, null))
	var player_market_cls: Dictionary = _QCommon.as_dict(player_market.get("classes", null)) if not player_market.is_empty() else {}
	var player_reg_pi: Dictionary = _QCommon.as_dict(db.get_record("regions", player_region_id).get("price_index", null)) if (db != null and player_region_id != "") else {}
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
			var rv_list_v: Variant = good_reg_vals.get(gid_s, null)
			if rv_list_v is Array:
				for rv_f in rv_list_v as Array:
					var gvf: float = float(rv_f)
					if gvf >= bar_g and gvf > 0.0:
						qual_regs_n += 1
		var spec_region_names: Array[String] = []
		if is_spec:
			for s_rid in Array(spec_map[gid_s]):
				var s_rname: String = str(reg_names.get(str(s_rid), str(s_rid)))
				if s_rname != "":
					spec_region_names.append(s_rname)

		# Market prices (markets where this good has stock or supply, sorted by unit_price asc).
		var m_prices: Array[Dictionary] = []
		var all_mult_sum: float = 0.0
		var all_mult_n: int = 0
		for m_rec in market_recs:
			var mid_s: String = str(m_rec.id)
			var m_cls: Dictionary = _QCommon.as_dict(m_rec.get("classes", null))
			var c_rec: Dictionary = _QCommon.as_dict(m_cls.get(cid_s, null))
			var cls_p: float = float(c_rec.get("p", 1.0))
			var sc_m: Dictionary = _QCommon.as_dict(scarcity_by_mc.get(mid_s, null))
			var sc_c: Dictionary = _QCommon.as_dict(sc_m.get(cid_s, null))
			var sf: float = float(sc_c.get(gid_s, 1.0))
			var p_mult: float = cls_p * sf
			all_mult_sum += p_mult
			all_mult_n += 1
			var c_pool: Dictionary = _QCommon.as_dict(c_rec.get("pool", null))
			var stk: float = float(c_pool.get(gid_s, 0.0))
			var m_gout: Dictionary = _QCommon.as_dict(market_good_out.get(mid_s, null))
			var sup: float = float(m_gout.get(gid_s, 0.0))
			if stk > 0.0 or sup > 0.0:
				m_prices.append({
					"market_id": mid_s,
					"region_id": str(market_hub_rid.get(mid_s, "")),
					"region_name": str(market_reg_name.get(mid_s, "")),
					"holder_name": str(market_holder_name.get(mid_s, "")),
					"price_mult": snappedf(p_mult, 0.001),
					"scarcity": snappedf(sf, 0.001),
					"unit_price": snappedf(uval * p_mult, 0.1),
					"stock": snappedf(stk, 0.1),
					"supply": snappedf(sup, 0.1),
				})
		m_prices.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var pa: float = float(a.unit_price)
			var pb: float = float(b.unit_price)
			if absf(pa - pb) > 1e-6:
				return pa < pb
			return str(a.market_id) < str(b.market_id)
		)

		var avg_mult: float = 1.0
		if not m_prices.is_empty():
			var mp_sum: float = 0.0
			for mp in m_prices:
				mp_sum += float(mp.price_mult)
			avg_mult = mp_sum / float(m_prices.size())
		elif all_mult_n > 0:
			avg_mult = all_mult_sum / float(all_mult_n)

		var local_cls_p: float = 1.0
		var local_sf: float = 1.0
		var local_stk: float = 0.0
		if not player_market.is_empty():
			var pc_rec: Dictionary = _QCommon.as_dict(player_market_cls.get(cid_s, null))
			local_cls_p = float(player_reg_pi.get(cid_s, float(pc_rec.get("p", 1.0))))
			var pm_sc: Dictionary = _QCommon.as_dict(scarcity_by_mc.get(player_market_id, null))
			local_sf = float(_QCommon.as_dict(pm_sc.get(cid_s, null)).get(gid_s, 1.0))
			local_stk = float(_QCommon.as_dict(pc_rec.get("pool", null)).get(gid_s, 0.0))
		var local_mult: float = local_cls_p * local_sf
		var local_unit_p: float = snappedf(uval * local_mult, 0.1)

		var min_m := {"market_id": "", "region_name": "", "price_mult": 1.0, "unit_price": snappedf(uval, 0.1)}
		var max_m := {"market_id": "", "region_name": "", "price_mult": 1.0, "unit_price": snappedf(uval, 0.1)}
		if not m_prices.is_empty():
			var lo_mp: Dictionary = m_prices[0]
			var hi_mp: Dictionary = m_prices[m_prices.size() - 1]
			min_m = {
				"market_id": str(lo_mp.market_id),
				"region_name": str(lo_mp.region_name),
				"price_mult": float(lo_mp.price_mult),
				"unit_price": float(lo_mp.unit_price),
			}
			max_m = {
				"market_id": str(hi_mp.market_id),
				"region_name": str(hi_mp.region_name),
				"price_mult": float(hi_mp.price_mult),
				"unit_price": float(hi_mp.unit_price),
			}

		var top_p: Array[Dictionary] = []
		if good_provs.has(gid_s):
			var raw_p: Array = good_provs[gid_s]
			raw_p.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				var va: float = float(a.value)
				var vb: float = float(b.value)
				if absf(va - vb) > 1e-9:
					return va > vb
				return int(a.province_id) < int(b.province_id)
			)
			for i in mini(6, raw_p.size()):
				var pr: Dictionary = raw_p[i]
				top_p.append({
					"province_id": int(pr.province_id),
					"name": str(pr.name),
					"region_name": str(pr.region_name),
					"holder_name": str(pr.holder_name),
					"value": snappedf(float(pr.value), 0.1),
					"is_main_good": bool(pr.is_main_good),
				})

		goods_out.append({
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
			"price_breakdown": {
				"base_value": uval,
				"class_price_mult": snappedf(local_cls_p, 0.001),
				"scarcity_factor": snappedf(local_sf, 0.001),
				"local_unit_price": local_unit_p,
			},
			"min_market": min_m,
			"max_market": max_m,
			"top_provinces": top_p,
			"market_prices": m_prices,
			"used_in_crafts": _good_crafting_uses(gd, gid_s, str(meta.kind), int(meta.rarity), str(meta.element), recipe_index),
		})

	# 5. Open trade links & persisted executed directional flows from WorldEconomy._flows().
	var open_links: Array = WorldEconomy.links(gd, db) if db != null else []
	var links_by_market: Dictionary = {}
	for m_rec in market_recs:
		var empty_links: Array[Dictionary] = []
		links_by_market[str(m_rec.id)] = empty_links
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
		var dir_a: String = "balanced"
		var dir_b: String = "balanced"
		if ab_flow > ba_flow * 1.1 and ab_flow > 0.0:
			dir_a = "export"
			dir_b = "import"
		elif ba_flow > ab_flow * 1.1 and ba_flow > 0.0:
			dir_a = "import"
			dir_b = "export"
		(links_by_market[aid] as Array).append({
			"other_market_id": bid,
			"other_region_name": str(market_reg_name.get(bid, "")),
			"flow_lt": tot_flow,
			"direction": dir_a,
			"is_array": is_array,
		})
		(links_by_market[bid] as Array).append({
			"other_market_id": aid,
			"other_region_name": str(market_reg_name.get(aid, "")),
			"flow_lt": tot_flow,
			"direction": dir_b,
			"is_array": is_array,
		})

	# 6. Build markets array sorted by total_output descending.
	var markets_out: Array[Dictionary] = []
	for m_rec in market_recs:
		var mid_s: String = str(m_rec.id)
		var m_regs: Dictionary = _QCommon.as_dict(m_rec.get("regions", null))
		var m_cls: Dictionary = _QCommon.as_dict(m_rec.get("classes", null))
		var cls_prices: Dictionary = {}
		var p_sum: float = 0.0
		var p_n: int = 0
		for cid_k in m_cls:
			var pv_c: float = float(_QCommon.as_dict(m_cls[cid_k]).get("p", 1.0))
			cls_prices[str(cid_k)] = snappedf(pv_c, 0.001)
			p_sum += pv_c
			p_n += 1
		var avg_p: float = (p_sum / float(p_n)) if p_n > 0 else 1.0

		var acc_sum: float = 0.0
		var acc_n: int = 0
		for rid_k in m_regs:
			var rm: Dictionary = _QCommon.as_dict(m_regs[rid_k])
			if rm.has("acc"):
				acc_sum += float(rm.get("acc", 1.0))
				acc_n += 1
		var avg_acc: float = 1.0
		if acc_n > 0:
			avg_acc = acc_sum / float(acc_n)
		elif int(market_settle_acc_n.get(mid_s, 0)) > 0:
			avg_acc = float(market_settle_acc_sum[mid_s]) / float(market_settle_acc_n[mid_s])

		var m_specs: Array[Dictionary] = []
		for gid_s in catalog_ids:
			if not spec_map.has(gid_s):
				continue
			var spec_regs: Array = Array(spec_map[gid_s])
			var belongs: bool = false
			for s_rid in spec_regs:
				if m_regs.has(str(s_rid)):
					belongs = true
					break
			if belongs:
				var meta: Dictionary = catalog_meta[gid_s]
				m_specs.append({
					"id": gid_s,
					"name": str(meta.name),
					"icon": str(meta.icon),
					"good_class": str(meta.good_class),
				})

		var mg_d: Dictionary = _QCommon.as_dict(market_good_out.get(mid_s, null))
		var mg_pairs: Array = []
		for gid_s in mg_d:
			var gv: float = float(mg_d[gid_s])
			if gv > 0.0:
				mg_pairs.append([str(gid_s), gv])
		mg_pairs.sort_custom(func(a: Array, b: Array) -> bool:
			var va: float = float(a[1])
			var vb: float = float(b[1])
			if absf(va - vb) > 1e-9:
				return va > vb
			return str(a[0]) < str(b[0])
		)
		var top_g: Array[Dictionary] = []
		for i in mini(5, mg_pairs.size()):
			var gid_s: String = str(mg_pairs[i][0])
			var meta: Dictionary = catalog_meta[gid_s]
			top_g.append({
				"id": gid_s,
				"name": str(meta.name),
				"icon": str(meta.icon),
				"good_class": str(meta.good_class),
				"value": snappedf(float(mg_pairs[i][1]), 0.1),
			})

		var m_links: Array[Dictionary] = []
		if links_by_market.has(mid_s):
			m_links = links_by_market[mid_s]
		m_links.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var fa: float = float(a.flow_lt)
			var fb: float = float(b.flow_lt)
			if absf(fa - fb) > 1e-6:
				return fa > fb
			return str(a.other_market_id) < str(b.other_market_id)
		)

		markets_out.append({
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
			"links": m_links,
		})

	markets_out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var oa: float = float(a.total_output)
		var ob: float = float(b.total_output)
		if absf(oa - ob) > 1e-6:
			return oa > ob
		return str(a.market_id) < str(b.market_id)
	)

	# 7. Build raw good class summaries (herb1..3, ore1..2, beast1..2, special1..2).
	var classes_out: Array[Dictionary] = []
	for cid_v in class_list:
		var cid_s: String = str(cid_v)
		var kind_s: String = WorldEconomy.kind_of_class(cid_s)
		var band_str: String = cid_s.substr(kind_s.length())
		var band_i: int = int(band_str) if band_str.is_valid_int() else 1
		var cp_sum: float = 0.0
		var cp_n: int = 0
		for m_rec in market_recs:
			var m_cls: Dictionary = _QCommon.as_dict(m_rec.get("classes", null))
			if m_cls.has(cid_s):
				cp_sum += float(_QCommon.as_dict(m_cls[cid_s]).get("p", 1.0))
				cp_n += 1
		var avg_cp: float = (cp_sum / float(cp_n)) if cp_n > 0 else 1.0
		var loc_cp: float = 1.0
		if not player_market.is_empty():
			var pc_rec: Dictionary = _QCommon.as_dict(player_market_cls.get(cid_s, null))
			loc_cp = float(player_reg_pi.get(cid_s, float(pc_rec.get("p", 1.0))))
		var c_stk: float = float(class_stock_sum.get(cid_s, 0.0))
		classes_out.append({
			"id": cid_s,
			"kind": kind_s,
			"rarity_band": band_i,
			"icon": _trade_good_class_icon(cid_s),
			"world_output": snappedf(float(class_out_sum.get(cid_s, 0.0)), 0.1),
			"world_stock": snappedf(c_stk, 0.1),
			"avg_price_mult": snappedf(avg_cp, 0.001),
			"local_price_mult": snappedf(loc_cp, 0.001),
		})

	return {
		"season": season_i,
		"year": year_i,
		"player_market_id": player_market_id,
		"player_region_id": player_region_id,
		"player_region_name": player_region_name,
		"summary": {
			"total_goods": catalog_ids.size(),
			"active_goods": active_goods_n,
			"specialty_count": spec_count_n,
			"market_count": markets_out.size(),
			"active_links": open_links.size(),
			"world_output_lt": snappedf(world_output_sum, 0.1),
			"world_stock_lt": snappedf(world_stock_sum, 0.1),
		},
		"goods": goods_out,
		"markets": markets_out,
		"classes": classes_out,
	}




## Provinces Stage 8: what the player could fund in province [param province_id] for their sect now (its candidates
## there: kind, name, level, cost, repair, the player's purse against it). [] with no sect or nothing to order. A copy.
static func province_orders(s: Object, province_id: int) -> Array:
	if s.player == null or s.player.sect_id == "" or not s.db.has_record("sects", s.player.sect_id):
		return []
	var sect: Dictionary = s.db.get_record("sects", s.player.sect_id)
	var rid: String = Provinces.rid(province_id)
	return SectWorks.candidates(s.gd, s.db, sect).filter(func(c): return str(c.province) == rid).map(func(c):
		return {"kind": str(c.kind), "name": str(ProvinceBuildings.kind(s.gd, str(c.kind)).get("name", c.kind)), "level": int(c.level),
			"cost": int(ceil(float(c.cost))), "repair": bool(c.get("repair", false)), "affordable": s.player.linh_thach >= int(ceil(float(c.cost)))})

