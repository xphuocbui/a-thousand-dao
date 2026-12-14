class_name CraftEconomy
extends RefCounted

## Crafted goods as priced classes (design/gdd/trade-goods.md rules 11-14, Formulas E, F, G, H): each market's
## workshops turn raw goods into pills, talismans and artifacts, each kind split into value tiers, on a plan that answers
## the class's price against its inputs' cost and its cover. A recipe's inputs are named goods (a pill's herbs) or a
## group ("any material of rarity r or more", a talisman's or an artifact's), spread over the group's goods on the shelf
## by their available value. The plan's inputs are demand in the raw classes (craft_in) and a draw from their pools
## (cd), capped by what the shelves hold; its output is the crafted class's supply. Demand: the pill share of the
## provision baskets (each realm buys its own tier), Military's goods spending on talismans and artifacts (spread over
## tiers by the realms' heads and baskets), and the player's buying. Price and stock follow Regional Economy Formulas D
## and E with each kind's parameters. All in base value; workshops move goods, not money.
##
## Not yet (plan production/plans/world-economy.md): breakthrough demand (D_bt, a Realms handoff), crafted flows between
## markets, origin tags, regional crafted supply. State lives on each market record's [code]crafted[/code] block.

const KINDS := ["pill", "talisman", "artifact"]

static var _specs_cache: Dictionary = {}
static var _recipe_meta_cache: Dictionary = {}
static var _native_meta_cache: Dictionary = {}
static var _di_avail := PackedFloat64Array()
static var _di_raw := PackedFloat64Array()
static var _di_ratio := PackedFloat64Array()
static var _di_bought := PackedFloat64Array()
static var _di_ci := PackedFloat64Array()
static var _di_grp_tot := PackedFloat64Array()
static var _di_grp_sc := PackedFloat64Array()
static var _di_grp_bs := PackedFloat64Array()
static var _di_grp_cs := PackedFloat64Array()
static var _di_grp_rn := PackedFloat64Array()
static var _di_nu_ci := PackedInt32Array()
static var _di_nu_share := PackedFloat64Array()
static var _di_nu_need := PackedFloat64Array()
static var _di_nu_f := PackedFloat64Array()
static var _di_gu_ci := PackedInt32Array()
static var _di_gu_share := PackedFloat64Array()
static var _di_gu_gidx := PackedInt32Array()
static var _di_gu_need := PackedFloat64Array()
static var _di_gu_f := PackedFloat64Array()
static var _di_out_c := PackedFloat64Array()
static var _di_c_fill := PackedFloat64Array()
static var _st_psf := PackedFloat64Array()
static var _st_grp_psf := PackedFloat64Array()
static var _st_hb := PackedFloat64Array()


static func _cfg(gd: GameData) -> Dictionary:
	return gd.file(WorldEconomy.FILE)


## Formula E: the tier of a value against the band edges.
static func tier_of(gd: GameData, value: float) -> int:
	var t: int = 1
	for e in gd.file("items_rarity").get("pill_band_edges", [20, 150, 1500, 8000, 60000]):
		if float(e) < value:
			t += 1
	return t


## The crafted class of a pill recipe ("pill3").
static func class_of_recipe(gd: GameData, recipe: Dictionary) -> String:
	return "pill%d" % tier_of(gd, float(recipe.get("price", 1)))


## Trade Goods Formula E amendment (talismans.md Rule 9, AC-TL-16): resolves the crafted class of a
## normal talisman strictly by tier (`min(4, tier + 1)` -> `"talisman1"`..`"talisman4"`). Fixed-tier
## utilities use their authored `fixed_tier`; bespoke `is_phu_bao: true` instances return `""` (private
## collector resale only; never mutate `(talisman, 4)` books).
static func talisman_class_of(gd: GameData, item: Dictionary) -> String:
	if bool(item.get("is_phu_bao", false)):
		return ""
	var tpl: String = str(item.get("template", ""))
	var d: Dictionary = Talismans.def_of(gd, tpl) if (gd != null and tpl != "") else {}
	var max_t: int = maxi(0, gd.realms().size() - 1) if (gd != null and not gd.realms().is_empty()) else 4
	var t: int = 0
	if not d.is_empty() and str(d.get("tier_mode", "scaled")) == "fixed" and d.get("fixed_tier", null) != null:
		t = clampi(int(d.fixed_tier), 0, max_t)
	elif item.has("tier"):
		t = clampi(int(item.get("tier", 0)), 0, max_t)
	return TradeGoods.talisman_class_of(t)


## The crafted class of a finished item: a pill by its recipe's price, a normal talisman strictly by
## talisman tier (`min(4, tier + 1)` -> `talisman1..4`; bespoke Phù Bảo returns `""`), or an artifact
## by its value at quality 0 (Formula E's V_q0). "" for anything else.
static func class_of_item(gd: GameData, item: Dictionary, value: float) -> String:
	match str(item.get("kind", "")):
		"pill":
			var r: Dictionary = gd.recipe(str(item.get("template", "")))
			return "" if r.is_empty() else class_of_recipe(gd, r)
		"talisman":
			return talisman_class_of(gd, item)
		"artifact":
			return "artifact%d" % tier_of(gd, value)
	return ""


## The kind of a crafted class id ("artifact3" -> "artifact").
static func kind_of_class(cid: String) -> String:
	return cid.rstrip("0123456789")


static func _group(gd: GameData, r: int) -> Dictionary:
	var goods: Array = []
	var v_min: float = INF
	for m in gd.materials():
		if int(m.get("rarity", 1)) >= r and str(m.id) != "linh_thach_khoang":
			goods.append(str(m.id))
			v_min = minf(v_min, float(m.get("base_value", 1)))
	goods.sort()
	return {"goods": goods, "v": v_min if v_min < INF else 1.0}


## Every crafted class and its recipes: {cid: {kind, tier, realm, recipes: [{id, out, share, mu, a | group}]}}. A pill
## recipe's inputs are its herbs at their mature-equivalent value (Item Database Formula B); a talisman's are
## `materials` of `material_rarity` or more; an artifact's (one per refining tier) are that tier's materials of its
## minimum rarity, valued at the cheapest eligible good (what a workshop uses), its output the tier's expected value
## over the grades. A class's realm is the realm whose basket or Military spending it serves (Formula H's ω).
static func specs(gd: GameData) -> Dictionary:
	var key: int = gd.get_instance_id()
	if not _specs_cache.has(key):
		_specs_cache[key] = _build_specs(gd)
	return _specs_cache[key]


static func _recipe_meta(gd: GameData) -> Dictionary:
	var key: int = gd.get_instance_id()
	var hit: Variant = _recipe_meta_cache.get(key)
	if hit is Dictionary:
		return hit as Dictionary
	var sp: Dictionary = specs(gd)
	var cids_sorted: Array = sp.keys()
	cids_sorted.sort()
	var goods_rc: Dictionary = {}
	var all_goods := PackedStringArray()
	var good_to_gi: Dictionary = {}
	var gi_to_rcid := PackedStringArray()
	var rcid_list := PackedStringArray()
	var rcid_to_rci: Dictionary = {}
	var gi_to_rci := PackedInt32Array()
	var groups_key_to_idx: Dictionary = {}
	var groups_gi: Array = []
	var groups_inv_n := PackedFloat64Array()
	var class_recipes: Dictionary = {}
	var intern_good := func(gs: String) -> int:
		if good_to_gi.has(gs):
			return int(good_to_gi[gs])
		var gi: int = all_goods.size()
		good_to_gi[gs] = gi
		all_goods.append(gs)
		var rc: String = WorldEconomy.class_of(gd, gs)
		goods_rc[gs] = rc
		gi_to_rcid.append(rc)
		var rci: int
		if rcid_to_rci.has(rc):
			rci = int(rcid_to_rci[rc])
		else:
			rci = rcid_list.size()
			rcid_to_rci[rc] = rci
			rcid_list.append(rc)
		gi_to_rci.append(rci)
		return gi
	var max_nu: int = 0
	var max_gu: int = 0
	for cid in cids_sorted:
		var compiled: Array = []
		for rr in sp[cid].recipes:
			var share_f: float = float(rr.share)
			var inv_mu_f: float = 1.0 / maxf(float(rr.mu), 1e-9)
			if rr.has("a"):
				var gi_arr := PackedInt32Array()
				var a_arr := PackedFloat64Array()
				for g in rr.a:
					gi_arr.append(intern_good.call(str(g)))
					a_arr.append(float(rr.a[g]))
				compiled.append([true, share_f, inv_mu_f, gi_arr, a_arr])
				max_nu += 1
			else:
				var grp: Array = rr.group
				var gkey: String = ",".join(grp)
				var gidx: int
				if groups_key_to_idx.has(gkey):
					gidx = int(groups_key_to_idx[gkey])
				else:
					gidx = groups_gi.size()
					groups_key_to_idx[gkey] = gidx
					var g_gis := PackedInt32Array()
					for g in grp:
						g_gis.append(intern_good.call(str(g)))
					groups_gi.append(g_gis)
					groups_inv_n.append(1.0 / float(g_gis.size()) if g_gis.size() > 0 else 0.0)
				compiled.append([false, share_f, inv_mu_f, gidx])
				max_gu += 1
		class_recipes[cid] = compiled
	var hk_by_kind: Dictionary = {}
	var pb_kinds: Dictionary = ProvinceBuildings.cfg(gd).get("kinds", {})
	for k in pb_kinds:
		var mk: String = str(pb_kinds[k].get("market_kind", ""))
		if mk != "":
			hk_by_kind[mk] = str(k)
	var rc_to_gis: Dictionary = {}
	var gi_is_herb := PackedByteArray()
	gi_is_herb.resize(all_goods.size())
	for gi_r in all_goods.size():
		var rcs: String = gi_to_rcid[gi_r]
		var pa: PackedInt32Array = rc_to_gis.get(rcs, PackedInt32Array())
		pa.append(gi_r)
		rc_to_gis[rcs] = pa
		gi_is_herb[gi_r] = 1 if rcs.begins_with("herb") else 0
	var herb_band_order: Array = []
	for hb in ["herb3", "herb2", "herb1"]:
		if rc_to_gis.has(hb):
			herb_band_order.append(hb)
	var out := {
		"cids_sorted": cids_sorted,
		"goods_rc": goods_rc,
		"all_goods": all_goods,
		"good_to_gi": good_to_gi,
		"gi_to_rcid": gi_to_rcid,
		"gi_is_herb": gi_is_herb,
		"rc_to_gis": rc_to_gis,
		"herb_band_order": herb_band_order,
		"rcid_list": rcid_list,
		"gi_to_rci": gi_to_rci,
		"groups_gi": groups_gi,
		"groups_inv_n": groups_inv_n,
		"class_recipes": class_recipes,
		"hk_by_kind": hk_by_kind,
		"max_nu": max_nu,
		"max_gu": max_gu,
	}
	_recipe_meta_cache[key] = out
	return out


## Returns a cached static CSR recipe/group topology bundle for [method WorldSimBackend.step_economy_markets]
## remapped onto [param good_to_gi], or `{}` if any recipe good or crafted kind is outside the dense schema.
static func native_settle_meta(gd: GameData, good_to_gi: Dictionary) -> Dictionary:
	var gid: int = gd.get_instance_id()
	var g_count: int = good_to_gi.size()
	var hit: Variant = _native_meta_cache.get(gid)
	if (
		hit is Dictionary
		and is_instance_id_valid(gid)
		and is_same(instance_from_id(gid), gd)
		and int((hit as Dictionary).get("good_count", -1)) == g_count
	):
		return hit as Dictionary
	var sp: Dictionary = specs(gd)
	var rmeta: Dictionary = _recipe_meta(gd)
	var rmeta_goods: PackedStringArray = rmeta.all_goods
	var n_rg: int = rmeta_goods.size()
	var rgi_to_gi := PackedInt32Array()
	rgi_to_gi.resize(n_rg)
	for rgi in n_rg:
		var gi_v: Variant = good_to_gi.get(rmeta_goods[rgi])
		if gi_v == null:
			return {}
		rgi_to_gi[rgi] = int(gi_v)
	var ck_names := PackedStringArray(KINDS)
	var n_ck: int = ck_names.size()
	var ck_has_classes := PackedByteArray()
	ck_has_classes.resize(n_ck)
	ck_has_classes.fill(0)
	var cc_list: Array = rmeta.cids_sorted
	var n_cc: int = cc_list.size()
	if n_cc == 0:
		return {}
	var groups_gi_raw: Array = rmeta.groups_gi
	var n_grp: int = groups_gi_raw.size()
	var grp_offsets := PackedInt32Array()
	var grp_gi := PackedInt32Array()
	for gidx in n_grp:
		grp_offsets.append(grp_gi.size())
		for rgi in groups_gi_raw[gidx] as PackedInt32Array:
			grp_gi.append(rgi_to_gi[rgi])
	grp_offsets.append(grp_gi.size())
	var cc_kind := PackedInt32Array()
	cc_kind.resize(n_cc)
	var cc_tier := PackedInt32Array()
	cc_tier.resize(n_cc)
	var cc_realm := PackedInt32Array()
	cc_realm.resize(n_cc)
	var cc_rec_offsets := PackedInt32Array()
	var rec_is_named := PackedByteArray()
	var rec_share := PackedFloat64Array()
	var rec_grp_idx := PackedInt32Array()
	var rec_ing_offsets := PackedInt32Array()
	var rec_ing_gi := PackedInt32Array()
	var rec_ing_a := PackedFloat64Array()
	for cci in n_cc:
		var cid: String = str(cc_list[cci])
		var spec: Dictionary = sp[cid]
		var ck_i: int = KINDS.find(str(spec.kind))
		if ck_i < 0:
			return {}
		cc_kind[cci] = ck_i
		ck_has_classes[ck_i] = 1
		cc_tier[cci] = int(spec.tier)
		cc_realm[cci] = int(spec.realm)
		cc_rec_offsets.append(rec_is_named.size())
		for cr in rmeta.class_recipes[cid] as Array:
			var is_n: bool = bool(cr[0])
			rec_is_named.append(1 if is_n else 0)
			rec_share.append(float(cr[1]))
			rec_ing_offsets.append(rec_ing_gi.size())
			if is_n:
				rec_grp_idx.append(-1)
				var gi_arr: PackedInt32Array = cr[3]
				var a_arr: PackedFloat64Array = cr[4]
				for k in gi_arr.size():
					rec_ing_gi.append(rgi_to_gi[gi_arr[k]])
					rec_ing_a.append(a_arr[k])
			else:
				rec_grp_idx.append(int(cr[3]))
	cc_rec_offsets.append(rec_is_named.size())
	rec_ing_offsets.append(rec_ing_gi.size())
	var built := {
		"good_count": g_count,
		"ck_names": ck_names,
		"ck_has_classes": ck_has_classes,
		"cc_list": cc_list,
		"n_craft_classes": n_cc,
		"n_craft_kinds": n_ck,
		"n_groups": n_grp,
		"grp_offsets": grp_offsets,
		"grp_gi": grp_gi,
		"grp_inv_n": rmeta.groups_inv_n,
		"cc_kind": cc_kind,
		"cc_tier": cc_tier,
		"cc_realm": cc_realm,
		"cc_rec_offsets": cc_rec_offsets,
		"rec_is_named": rec_is_named,
		"rec_share": rec_share,
		"rec_grp_idx": rec_grp_idx,
		"rec_ing_offsets": rec_ing_offsets,
		"rec_ing_gi": rec_ing_gi,
		"rec_ing_a": rec_ing_a,
	}
	if _native_meta_cache.size() >= 16:
		var dead: Array = []
		for k in _native_meta_cache:
			if not is_instance_id_valid(int(k)):
				dead.append(k)
		for k in dead:
			_native_meta_cache.erase(k)
		if _native_meta_cache.size() >= 16:
			_native_meta_cache.clear()
	_native_meta_cache[gid] = built
	return built


static func _build_specs(gd: GameData) -> Dictionary:
	var by := {}
	for r in gd.recipes():
		var cid: String = class_of_recipe(gd, r)
		var a := {}
		var tot: float = 0.0
		for ing in r.ingredients:
			var good: String = (
				str(ing.herb)
				if Alchemy.is_herb_entry(ing)
				else str(ing.get("usual", Alchemy.basic_herb(gd, str(ing.element))))
			)
			var v: float = Alchemy.entry_need(gd, ing)
			a[good] = float(a.get(good, 0.0)) + v
			tot += v
		for g in a:
			a[g] = float(a[g]) / maxf(tot, 1e-9)
		_add(
			by,
			cid,
			int(cid.substr(4)) - 1,
			{"id": str(r.id), "out": float(r.get("price", 1)) * float(r.get("yield", 1)), "a": a, "in": tot}
		)
	var tf: Dictionary = gd.file("crafting_talismans")
	var v_mat_t: Array = Array(tf.get("V_mat_talisman", []))
	var min_r_t: Array = Array(tf.get("min_rarity", []))
	var val_sc_t: Array = Array(tf.get("talisman_value_scale", []))
	if not v_mat_t.is_empty() and not min_r_t.is_empty() and not val_sc_t.is_empty():
		var ref_batch_base: float = 0.0
		for t_def in tf.get("talismans", []):
			if t_def is Dictionary and str((t_def as Dictionary).get("tier_mode", "scaled")) == "scaled":
				var td: Dictionary = t_def as Dictionary
				var bv_t: float = float(td.get("base_value", 0))
				var yb_t: float = float(td.get("yield_base", td.get("yield", 0)))
				if bv_t > 0.0 and yb_t > 0.0:
					ref_batch_base = bv_t * yb_t
					break
		if ref_batch_base <= 0.0:
			ref_batch_base = 24.0
		for ti in mini(4, mini(v_mat_t.size(), mini(min_r_t.size(), val_sc_t.size()))):
			var g: Dictionary = _group(gd, int(min_r_t[ti]))
			var cid: String = TradeGoods.talisman_class_of(ti)
			_add(
				by,
				cid,
				ti,
				{
					"id": cid,
					"out": ref_batch_base * float(val_sc_t[ti]),
					"group": g.goods,
					"in": maxf(1.0, float(v_mat_t[ti]))
				}
			)
	else:
		var max_t_tal: int = maxi(0, gd.realms().size() - 1) if (gd != null and not gd.realms().is_empty()) else 4
		for t in tf.get("talismans", []):
			var g: Dictionary = _group(gd, int(t.get("material_rarity", 1)))
			var cid: String = "talisman%d" % tier_of(gd, float(t.base_value))
			_add(
				by,
				cid,
				clampi(int(t.get("material_rarity", 1)) - 1, 0, max_t_tal),
				{
					"id": str(t.id),
					"out": float(t.base_value) * float(t.get("yield", 1)),
					"group": g.goods,
					"in": float(t.get("materials", 1)) * float(g.v)
				}
			)
	var rf: Dictionary = gd.file("crafting_refining")
	var af: Dictionary = gd.file("items_artifacts")
	var base_mean: float = 0.0
	for b in af.get("bases", []):
		base_mean += float(b.get("base_value", 1))
	base_mean /= maxf(1.0, float(af.get("bases", []).size()))
	var gw: float = 0.0
	var gv: float = 0.0
	for gr in af.get("grades", []):
		var w: float = float(gr.get("weight", 1))
		gw += w
		gv += w * float(gr.get("value_mult", 1))
	var has_v_mat: bool = rf.has("v_mat")
	for ti in Array(rf.get("v_mat", [])).size() if has_v_mat else Array(rf.get("materials", [])).size():
		var g: Dictionary = _group(gd, int(rf.min_rarity[ti]))
		var out_v: float = base_mean * gv / maxf(gw, 1e-9) * float(af.tiers[ti].get("value_scale", 1))
		var in_v: float = float(rf.v_mat[ti]) if has_v_mat else float(rf.materials[ti]) * float(g.v)
		_add(
			by,
			"artifact%d" % tier_of(gd, out_v),
			ti,
			{"id": "refine_%d" % ti, "out": out_v, "group": g.goods, "in": in_v}
		)
	for cid in by:
		var tot: float = 0.0
		for rr in by[cid].recipes:
			tot += float(rr.out)
		for rr in by[cid].recipes:
			rr["share"] = float(rr.out) / maxf(tot, 1e-9)
			rr["mu"] = float(rr.out) / maxf(float(rr["in"]), 1e-9)
	return by


static func _add(by: Dictionary, cid: String, realm: int, recipe: Dictionary) -> void:
	if not by.has(cid):
		var k: String = kind_of_class(cid)
		by[cid] = {"kind": k, "tier": int(cid.substr(k.length())), "realm": realm, "recipes": []}
	by[cid].recipes.append(recipe)
	by[cid].realm = mini(int(by[cid].realm), realm)


## Formula H: a class's demand this season. Pills: the heads of the realms whose basket buys that tier * basket *
## bmix[pill] * fill. Talismans and artifacts: Military's goods spending * mil_cr[kind] * omega, omega the class's share of the
## kind's classes by the heads * baskets of the realms they serve.
static func class_demand(
	gd: GameData, spec: Dictionary, all_specs: Dictionary, heads: Array, fill: Array, mil_spend: float
) -> float:
	var cfg: Dictionary = _cfg(gd)
	var basket: Array = cfg.demand.basket
	var kind: String = str(spec.kind)
	if kind == "pill":
		var tp: Array = cfg.crafted.tp_by_realm
		var d: float = 0.0
		for rl in mini(heads.size(), basket.size()):
			if int(tp[rl]) == int(spec.tier):
				d += (
					float(heads[rl])
					* float(basket[rl])
					* float(cfg.classes.bmix.get("pill", 0.0))
					* (float(fill[rl]) if rl < fill.size() else 1.0)
				)
		return d
	var w_self: float = 0.0
	var w_all: float = 0.0
	for cid in all_specs:
		if str(all_specs[cid].kind) != kind:
			continue
		var rl: int = clampi(int(all_specs[cid].realm), 0, mini(heads.size(), basket.size()) - 1)
		var w: float = float(heads[rl]) * float(basket[rl])
		w_all += w
		if all_specs[cid] == spec:
			w_self = w
	return (
		float(cfg.demand.goods_frac)
		* mil_spend
		* float(cfg.demand.mix.military.get(kind, 0.0))
		* (0.0 if w_all <= 0.0 else w_self / w_all)
	)


## Formula H's basket term of a pill class (kept for callers and tests): heads of the realms whose basket buys that tier.
static func basket_demand(gd: GameData, cid: String, heads: Array, fill: Array) -> float:
	return class_demand(gd, {"kind": "pill", "tier": int(cid.substr(4))}, {}, heads, fill, 0.0)


## Military's track spending (Formula H's spend_Mil, the mean of the last mil_window seasons) over a market's sects (its great sect and their vassals).
static func military_spend(db: WorldDB, m: Dictionary) -> float:
	var t: float = 0.0
	for s in db.all("sects"):
		if (
			str(s.get("status", "")) == "active"
			and (str(s.id) == str(m.sect_id) or str(s.get("lord_id", "")) == str(m.sect_id))
		):
			t += SectEconomy.mil_spend_mean(s)
	return t


## Season 0 (Formula E's calibration): each market's crafted classes, the plan at rest plan_ref = D · (1 + dk (c_ref −
## 1)), starting stock c_ref · D − plan_ref. [param reached_g] {market id: {good: value}} spreads a group's inputs over
## its goods by the market's own supply. Returns the craft input each market draws at rest {market id: {good: value}},
## which the raw calibration adds to demand (AC-RE-51).
static func build(gd: GameData, db: WorldDB, heads_by_market: Dictionary, reached_g: Dictionary = {}) -> Dictionary:
	var cfg: Dictionary = _cfg(gd)
	var sp := specs(gd)
	var ps: float = float(cfg.crafted.ps)
	var r_cnt: int = maxi(1, gd.realms().size())
	var zero_heads: Array = []
	zero_heads.resize(r_cnt)
	zero_heads.fill(0)
	var full_fill: Array = []
	full_fill.resize(r_cnt)
	full_fill.fill(1.0)
	var draws := {}
	var cids: Array = sp.keys()
	cids.sort()
	for m in WorldEconomy._sorted_markets(db):
		var heads: Array = heads_by_market.get(str(m.id), zero_heads)
		var mil: float = military_spend(db, m)
		var crafted := {}
		var draw := {}
		for cid in cids:
			var kind: String = str(sp[cid].kind)
			var dk: float = float(cfg.classes.dk[kind])
			var cref: float = float(cfg.classes.c_ref[kind])
			var d: float = class_demand(gd, sp[cid], sp, heads, full_fill, mil)
			var plan_ref: float = d * (1.0 + dk * (cref - 1.0))
			var t: int = int(sp[cid].tier)
			var v_lo: float = float(cfg.crafted.v_lo[clampi(t - 1, 0, cfg.crafted.v_lo.size() - 1)])
			crafted[cid] = {
				"kind": kind,
				"tier": t,
				"p": 1.0,
				"plan": plan_ref,
				"plan_ref": plan_ref,
				"fill": 1.0,
				"stock": maxf(0.0, cref * d - plan_ref),
				"s": plan_ref,
				"d": d,
				"cover": cref,
				"d_min": maxf(v_lo, 0.05 * d),
			}
			var ps_m: float = ps_at(gd, db, m, kind, ps)
			for rr in sp[cid].recipes:
				var sp_d: Dictionary = _spread(
					rr, plan_ref * float(rr.share) / (float(rr.mu) * ps_m), reached_g.get(str(m.id), {})
				)
				for g in sp_d:
					draw[g] = float(draw.get(g, 0.0)) + float(sp_d[g])
		m["crafted"] = crafted
		draws[str(m.id)] = draw
	return draws


static func _spread(rr: Dictionary, need: float, avail: Dictionary) -> Dictionary:
	var out := {}
	if rr.has("a"):
		for g in rr.a:
			out[g] = need * float(rr.a[g])
		return out
	var tot: float = 0.0
	for g in rr.group:
		tot += maxf(0.0, float(avail.get(g, 0.0)))
	for g in rr.group:
		out[g] = need / float(rr.group.size()) if tot <= 0.0 else need * maxf(0.0, float(avail.get(g, 0.0))) / tot
	return out


## Formulas F and G before the raw stock update: for each market, each recipe's share of its class's plan draws its
## inputs (a group's spread over the shelved goods by what each holds), the draw is capped by what each good holds on
## the shelf (fill, then scaled so no good gives more than it holds), the draw [code]cd[/code] and last season's
## craft_in demand are added to the raw rows ([param pre] from WorldEconomy), and the output becomes the class's supply.
static func draw_inputs(
	gd: GameData, db: WorldDB, pre: Dictionary, markets: Array = [], ins_opt: Variant = null
) -> void:
	if markets.is_empty():
		markets = WorldEconomy._sorted_markets(db)
	var cfg: Dictionary = _cfg(gd)
	var rmeta: Dictionary = _recipe_meta(gd)
	var all_goods: PackedStringArray = rmeta.all_goods
	var good_to_gi: Dictionary = rmeta.good_to_gi
	var gi_to_rcid: PackedStringArray = rmeta.gi_to_rcid
	var gi_is_herb: PackedByteArray = rmeta.gi_is_herb
	var rc_to_gis: Dictionary = rmeta.rc_to_gis
	var herb_band_order: Array = rmeta.herb_band_order
	var rcid_list: PackedStringArray = rmeta.rcid_list
	var gi_to_rci: PackedInt32Array = rmeta.gi_to_rci
	var groups_gi: Array = rmeta.groups_gi
	var groups_inv_n: PackedFloat64Array = rmeta.groups_inv_n
	var class_recipes: Dictionary = rmeta.class_recipes
	var hk_by_kind: Dictionary = rmeta.hk_by_kind
	var cids_sorted: Array = rmeta.cids_sorted
	var n_goods: int = all_goods.size()
	var n_rc: int = rcid_list.size()
	var n_groups: int = groups_gi.size()
	var ps: float = float(cfg.crafted.ps)
	var macro_sub_eff: float = clampf(float(cfg.crafted.get("macro_sub_eff", 0.85)), 0.1, 1.0)
	var inv_sub_eff: float = 1.0 / macro_sub_eff
	var ps_k: float = float(ProvinceBuildings.cfg(gd).get("market_ps_k", 0.1))

	var avail_a: PackedFloat64Array = _di_avail
	_di_avail = PackedFloat64Array()
	var raw_a: PackedFloat64Array = _di_raw
	_di_raw = PackedFloat64Array()
	var ratio_a: PackedFloat64Array = _di_ratio
	_di_ratio = PackedFloat64Array()
	var bought_a: PackedFloat64Array = _di_bought
	_di_bought = PackedFloat64Array()
	var ci_a: PackedFloat64Array = _di_ci
	_di_ci = PackedFloat64Array()
	if avail_a.size() < n_goods:
		avail_a.resize(n_goods)
		raw_a.resize(n_goods)
		ratio_a.resize(n_goods)
		bought_a.resize(n_goods)
		ci_a.resize(n_goods)
	var group_tot: PackedFloat64Array = _di_grp_tot
	_di_grp_tot = PackedFloat64Array()
	var group_sc: PackedFloat64Array = _di_grp_sc
	_di_grp_sc = PackedFloat64Array()
	var group_bought_sum: PackedFloat64Array = _di_grp_bs
	_di_grp_bs = PackedFloat64Array()
	var group_ci_sum: PackedFloat64Array = _di_grp_cs
	_di_grp_cs = PackedFloat64Array()
	var group_raw_need: PackedFloat64Array = _di_grp_rn
	_di_grp_rn = PackedFloat64Array()
	if group_tot.size() < n_groups:
		group_tot.resize(n_groups)
		group_sc.resize(n_groups)
		group_bought_sum.resize(n_groups)
		group_ci_sum.resize(n_groups)
		group_raw_need.resize(n_groups)
	var r_by_rci: Array = []
	r_by_rci.resize(n_rc)
	var r_bt_by_rci: Array = []
	r_bt_by_rci.resize(n_rc)
	var max_nu: int = int(rmeta.max_nu)
	var max_gu: int = int(rmeta.max_gu)
	var nu_ci: PackedInt32Array = _di_nu_ci
	_di_nu_ci = PackedInt32Array()
	var nu_share: PackedFloat64Array = _di_nu_share
	_di_nu_share = PackedFloat64Array()
	var nu_need: PackedFloat64Array = _di_nu_need
	_di_nu_need = PackedFloat64Array()
	var nu_f: PackedFloat64Array = _di_nu_f
	_di_nu_f = PackedFloat64Array()
	if nu_ci.size() < max_nu:
		nu_ci.resize(max_nu)
		nu_share.resize(max_nu)
		nu_need.resize(max_nu)
		nu_f.resize(max_nu)
	var nu_gi: Array = []
	nu_gi.resize(max_nu)
	var nu_a: Array = []
	nu_a.resize(max_nu)
	var gu_ci: PackedInt32Array = _di_gu_ci
	_di_gu_ci = PackedInt32Array()
	var gu_share: PackedFloat64Array = _di_gu_share
	_di_gu_share = PackedFloat64Array()
	var gu_gidx: PackedInt32Array = _di_gu_gidx
	_di_gu_gidx = PackedInt32Array()
	var gu_need: PackedFloat64Array = _di_gu_need
	_di_gu_need = PackedFloat64Array()
	var gu_f: PackedFloat64Array = _di_gu_f
	_di_gu_f = PackedFloat64Array()
	if gu_ci.size() < max_gu:
		gu_ci.resize(max_gu)
		gu_share.resize(max_gu)
		gu_gidx.resize(max_gu)
		gu_need.resize(max_gu)
		gu_f.resize(max_gu)
	var out_c: PackedFloat64Array = _di_out_c
	_di_out_c = PackedFloat64Array()
	var c_fill_a: PackedFloat64Array = _di_c_fill
	_di_c_fill = PackedFloat64Array()
	if out_c.size() < cids_sorted.size():
		out_c.resize(cids_sorted.size())
		c_fill_a.resize(cids_sorted.size())

	for m in markets:
		if not m.has("crafted"):
			continue
		var mid_s: String = str(m.id)
		var rows: Dictionary = pre.get(mid_s, {})
		avail_a.fill(0.0)
		raw_a.fill(0.0)
		bought_a.fill(0.0)
		ci_a.fill(0.0)
		for rci in n_rc:
			var r_v: Variant = rows.get(rcid_list[rci])
			r_by_rci[rci] = r_v
			if r_v == null:
				r_bt_by_rci[rci] = null
				continue
			var rd: Dictionary = r_v as Dictionary
			var ex_d: Dictionary = rd.ex
			var xp_d: Dictionary = rd.x_pre
			var bt_d: Dictionary = rd.bought
			r_bt_by_rci[rci] = bt_d
			var has_bt: bool = not bt_d.is_empty()
			for g in ex_d:
				if float(ex_d[g]) > 0.0:
					var gi_v: Variant = good_to_gi.get(g)
					if gi_v != null:
						avail_a[int(gi_v)] = maxf(
							0.0, float(xp_d.get(g, 0.0)) - (float(bt_d.get(g, 0.0)) if has_bt else 0.0)
						)
		for gidx in n_groups:
			var tot: float = 0.0
			for gi in groups_gi[gidx] as PackedInt32Array:
				tot += avail_a[gi]
			group_tot[gidx] = tot
			group_bought_sum[gidx] = 0.0
			group_ci_sum[gidx] = 0.0
			group_raw_need[gidx] = 0.0

		var ps_by_kind := {}
		var reg_halls_list: Array = []
		var x_rrecs: Variant = (
			(ins_opt as Dictionary).get(mid_s, {}).get("reg_recs")
			if (ins_opt is Dictionary and (ins_opt as Dictionary).get(mid_s) is Dictionary)
			else null
		)
		if x_rrecs is Dictionary:
			for r_rec in (x_rrecs as Dictionary).values():
				var rh_v: Variant = (r_rec as Dictionary).get("halls")
				if rh_v is Dictionary and not (rh_v as Dictionary).is_empty():
					reg_halls_list.append(rh_v)
		elif m.get("regions") is Dictionary:
			for rid in m["regions"] as Dictionary:
				var rh_v: Variant = db.get_record("regions", str(rid)).get("halls")
				if rh_v is Dictionary and not (rh_v as Dictionary).is_empty():
					reg_halls_list.append(rh_v)
		var gp_ps_eq: float = 0.0
		if db.count(GreatProjects.TABLE) > 0 and m.get("regions") is Dictionary:
			for rid_gp in m["regions"] as Dictionary:
				gp_ps_eq = maxf(gp_ps_eq, GreatProjects.region_craft_ps_equiv(gd, db, str(rid_gp)))
		for kk in KINDS:
			var hk: String = str(hk_by_kind.get(kk, ""))
			var gp_add: float = gp_ps_eq if (kk == "pill" or kk == "artifact") else 0.0
			if (hk == "" or reg_halls_list.is_empty()) and gp_add <= 0.0:
				ps_by_kind[kk] = ps
			else:
				var lv: float = gp_add
				if hk != "":
					for rh in reg_halls_list:
						lv += float(int((rh as Dictionary).get(hk, 0)))
				ps_by_kind[kk] = 1.0 - (1.0 - ps) / (1.0 + ps_k * lv)

		var m_crafted: Dictionary = m.crafted
		var cids: Array = cids_sorted
		if m_crafted.size() != cids_sorted.size():
			cids = []
			for cid in cids_sorted:
				if m_crafted.has(cid):
					cids.append(cid)
			if cids.size() != m_crafted.size():
				cids = m_crafted.keys()
				cids.sort()
		var n_cids: int = cids.size()
		if out_c.size() < n_cids:
			out_c.resize(n_cids)
			c_fill_a.resize(n_cids)
		for ci_z in n_cids:
			out_c[ci_z] = 0.0
		var nu_n: int = 0
		var gu_n: int = 0
		for c_i in n_cids:
			var cid: Variant = cids[c_i]
			var c: Dictionary = m_crafted[cid]
			c_fill_a[c_i] = float(c.get("fill", 1.0))
			var inv_ps_m: float = 1.0 / float(ps_by_kind.get(str(c.kind), ps))
			var c_plan: float = float(c.plan)
			var crecs: Variant = class_recipes.get(cid)
			if crecs == null:
				continue
			var crecs_arr: Array = crecs as Array
			var n_crecs: int = crecs_arr.size()
			# Adaptive regional workshop recipe re-weighting for multi-recipe named classes (pills):
			# shifts production share onto recipes whose ingredients exist locally so absent regional
			# specialty herbs never hard-starve the entire class; remaining shortfalls may draw from
			# locally-available herbs in the same or lower herb band at bounded `macro_sub_eff`.
			var eff_shares: PackedFloat64Array = PackedFloat64Array()
			var use_adaptive: bool = n_crecs > 1 and bool((crecs_arr[0] as Array)[0]) and c_plan > 0.0
			if use_adaptive:
				eff_shares.resize(n_crecs)
				var w_exact_sum: float = 0.0
				var exact_caps: PackedFloat64Array = PackedFloat64Array()
				exact_caps.resize(n_crecs)
				for ri in n_crecs:
					var cr_r: Array = crecs_arr[ri] as Array
					var sh_r: float = float(cr_r[1])
					var base_need_r: float = c_plan * sh_r * float(cr_r[2]) * inv_ps_m
					var gi_r: PackedInt32Array = cr_r[3]
					var a_r: PackedFloat64Array = cr_r[4]
					var f_ex: float = 1.0
					if base_need_r > 0.0:
						for k in gi_r.size():
							var ng_k: float = base_need_r * a_r[k]
							if ng_k > 0.0:
								f_ex = minf(f_ex, avail_a[gi_r[k]] / ng_k)
					exact_caps[ri] = f_ex
					var w_r: float = sh_r * clampf(f_ex, 0.0, 1.0)
					eff_shares[ri] = w_r
					w_exact_sum += w_r
				if w_exact_sum >= 0.35:
					var inv_ws: float = 1.0 / w_exact_sum
					for ri in n_crecs:
						eff_shares[ri] = eff_shares[ri] * inv_ws
				else:
					for ri in n_crecs:
						var sh_b: float = float((crecs_arr[ri] as Array)[1])
						eff_shares[ri] = sh_b * (0.25 + 0.75 * clampf(exact_caps[ri], 0.0, 1.0))
					var ws_b: float = 0.0
					for ri in n_crecs:
						ws_b += eff_shares[ri]
					if ws_b > 1e-9:
						var inv_wsb: float = 1.0 / ws_b
						for ri in n_crecs:
							eff_shares[ri] = eff_shares[ri] * inv_wsb
					else:
						for ri in n_crecs:
							eff_shares[ri] = float((crecs_arr[ri] as Array)[1])
			for ri in n_crecs:
				var cr: Array = crecs_arr[ri] as Array
				var share_f: float = eff_shares[ri] if use_adaptive else float(cr[1])
				if share_f <= 1e-12:
					continue
				var need: float = c_plan * share_f * float(cr[2]) * inv_ps_m
				if bool(cr[0]):
					var gi_arr: PackedInt32Array = cr[3]
					var a_arr: PackedFloat64Array = cr[4]
					var eff_gi_arr: PackedInt32Array = gi_arr
					var eff_a_arr: PackedFloat64Array = a_arr
					var f: float = 1.0
					var needs_sub: bool = false
					if need > 0.0:
						for k in gi_arr.size():
							var ng: float = need * a_arr[k]
							if ng > 0.0:
								var av_k: float = avail_a[gi_arr[k]]
								if av_k < ng and gi_is_herb[gi_arr[k]] == 1:
									needs_sub = true
								f = minf(f, av_k / ng)
					if needs_sub and need > 0.0:
						var sub_weights: Dictionary = {}
						var f_sub: float = 1.0
						for k in gi_arr.size():
							var gi_k: int = gi_arr[k]
							var ak: float = a_arr[k]
							var ng: float = need * ak
							if ng <= 0.0:
								continue
							var av_k: float = avail_a[gi_k]
							if av_k >= ng or gi_is_herb[gi_k] == 0:
								sub_weights[gi_k] = float(sub_weights.get(gi_k, 0.0)) + ak
								f_sub = minf(f_sub, av_k / ng)
								continue
							var exact_frac: float = clampf(av_k / ng, 0.0, 1.0)
							if av_k > 0.0:
								sub_weights[gi_k] = float(sub_weights.get(gi_k, 0.0)) + ak * exact_frac
							var rem_ng: float = (ng - av_k) * inv_sub_eff
							var rem_ak: float = ak * (1.0 - exact_frac) * inv_sub_eff
							var target_rc: String = gi_to_rcid[gi_k]
							var sub_pool_tot: float = 0.0
							var sub_bands: Array = [target_rc]
							var hb_pos: int = herb_band_order.find(target_rc)
							if hb_pos >= 0:
								for hbi in range(hb_pos + 1, herb_band_order.size()):
									sub_bands.append(herb_band_order[hbi])
							var chosen_band: String = ""
							for b_rc in sub_bands:
								var b_tot: float = 0.0
								for sgi in rc_to_gis.get(b_rc, PackedInt32Array()) as PackedInt32Array:
									if sgi != gi_k and avail_a[sgi] > 0.0:
										b_tot += avail_a[sgi]
								if b_tot > 0.0:
									chosen_band = str(b_rc)
									sub_pool_tot = b_tot
									if b_tot >= rem_ng:
										break
							if chosen_band != "" and sub_pool_tot > 0.0:
								var cov_sub: float = minf(1.0, sub_pool_tot / maxf(rem_ng, 1e-9))
								var inv_spt: float = 1.0 / sub_pool_tot
								for sgi in rc_to_gis.get(chosen_band, PackedInt32Array()) as PackedInt32Array:
									if sgi != gi_k and avail_a[sgi] > 0.0:
										sub_weights[sgi] = float(sub_weights.get(sgi, 0.0)) + rem_ak * (avail_a[sgi] * inv_spt)
								f_sub = minf(f_sub, exact_frac + (1.0 - exact_frac) * cov_sub)
							else:
								sub_weights[gi_k] = float(sub_weights.get(gi_k, 0.0)) + ak * (1.0 - exact_frac)
								f_sub = minf(f_sub, exact_frac)
						var new_gi := PackedInt32Array()
						var new_a := PackedFloat64Array()
						new_gi.resize(sub_weights.size())
						new_a.resize(sub_weights.size())
						var sw_i: int = 0
						for sgi_k in sub_weights:
							new_gi[sw_i] = int(sgi_k)
							new_a[sw_i] = float(sub_weights[sgi_k])
							sw_i += 1
						eff_gi_arr = new_gi
						eff_a_arr = new_a
						f = f_sub
					if f > 0.0 and need > 0.0:
						var nf: float = need * f
						for k in eff_gi_arr.size():
							raw_a[eff_gi_arr[k]] += nf * eff_a_arr[k]
					nu_ci[nu_n] = c_i
					nu_share[nu_n] = share_f
					nu_gi[nu_n] = eff_gi_arr
					nu_a[nu_n] = eff_a_arr
					nu_need[nu_n] = need
					nu_f[nu_n] = f
					nu_n += 1
				else:
					var gidx: int = int(cr[3])
					var gt: float = group_tot[gidx]
					var f: float = minf(1.0, gt / need) if need > 0.0 else 1.0
					if f > 0.0 and gt > 0.0:
						group_raw_need[gidx] += need * f
					gu_ci[gu_n] = c_i
					gu_share[gu_n] = share_f
					gu_gidx[gu_n] = gidx
					gu_need[gu_n] = need
					gu_f[gu_n] = f
					gu_n += 1

		for gidx in n_groups:
			var rn: float = group_raw_need[gidx]
			if rn > 0.0:
				var inv_gt: float = rn / group_tot[gidx]
				for gi in groups_gi[gidx] as PackedInt32Array:
					raw_a[gi] += avail_a[gi] * inv_gt
		for gi in n_goods:
			ratio_a[gi] = minf(1.0, avail_a[gi] / raw_a[gi]) if raw_a[gi] > 0.0 else 1.0
		for gidx in n_groups:
			var sc_g: float = 1.0
			for gi in groups_gi[gidx] as PackedInt32Array:
				sc_g = minf(sc_g, ratio_a[gi])
			group_sc[gidx] = sc_g
		for ui in nu_n:
			var gi_arr: PackedInt32Array = nu_gi[ui]
			var a_arr: PackedFloat64Array = nu_a[ui]
			var sc: float = 1.0
			for k in gi_arr.size():
				sc = minf(sc, ratio_a[gi_arr[k]])
			var f_eff: float = nu_f[ui] * sc
			var c_i: int = nu_ci[ui]
			var nf_eff: float = nu_need[ui] * f_eff
			var n_ci: float = nu_need[ui] * c_fill_a[c_i]
			for k in gi_arr.size():
				var gi: int = gi_arr[k]
				var ak: float = a_arr[k]
				bought_a[gi] += nf_eff * ak
				ci_a[gi] += n_ci * ak
			out_c[c_i] += nu_share[ui] * f_eff
		for ui in gu_n:
			var gidx: int = gu_gidx[ui]
			var f_eff: float = gu_f[ui] * group_sc[gidx]
			var c_i: int = gu_ci[ui]
			group_bought_sum[gidx] += gu_need[ui] * f_eff
			group_ci_sum[gidx] += gu_need[ui] * c_fill_a[c_i]
			out_c[c_i] += gu_share[ui] * f_eff
		for gidx in n_groups:
			var bs_g: float = group_bought_sum[gidx]
			var cs_g: float = group_ci_sum[gidx]
			if bs_g == 0.0 and cs_g == 0.0:
				continue
			var grp: PackedInt32Array = groups_gi[gidx]
			var gt: float = group_tot[gidx]
			if gt > 0.0:
				var inv_gt: float = 1.0 / gt
				var bm: float = bs_g * inv_gt
				var cm: float = cs_g * inv_gt
				for gi in grp:
					var av: float = avail_a[gi]
					if av > 0.0:
						bought_a[gi] += av * bm
						ci_a[gi] += av * cm
			else:
				var cm0: float = cs_g * groups_inv_n[gidx]
				for gi in grp:
					ci_a[gi] += cm0
		for gi in n_goods:
			var b_v: float = bought_a[gi]
			var ci_v: float = ci_a[gi]
			if b_v == 0.0 and ci_v == 0.0:
				continue
			var rci: int = gi_to_rci[gi]
			var r_v: Variant = r_by_rci[rci]
			if r_v == null:
				continue
			var r: Dictionary = r_v as Dictionary
			if b_v != 0.0:
				var g: String = all_goods[gi]
				var r_bought: Dictionary = r_bt_by_rci[rci]
				r_bought[g] = float(r_bought.get(g, 0.0)) + b_v
			if ci_v != 0.0:
				r["craft_in"] = float(r.get("craft_in", 0.0)) + ci_v
				r["d"] = float(r.d) + ci_v
		for c_i in n_cids:
			var c: Dictionary = m_crafted[cids[c_i]]
			var fn: float = out_c[c_i]
			c["fill_now"] = fn
			c["out"] = float(c.plan) * fn

	_di_avail = avail_a
	_di_raw = raw_a
	_di_ratio = ratio_a
	_di_bought = bought_a
	_di_ci = ci_a
	_di_grp_tot = group_tot
	_di_grp_sc = group_sc
	_di_grp_bs = group_bought_sum
	_di_grp_cs = group_ci_sum
	_di_grp_rn = group_raw_need
	_di_nu_ci = nu_ci
	_di_nu_share = nu_share
	_di_nu_need = nu_need
	_di_nu_f = nu_f
	_di_gu_ci = gu_ci
	_di_gu_share = gu_share
	_di_gu_gidx = gu_gidx
	_di_gu_need = gu_need
	_di_gu_f = gu_f
	_di_out_c = out_c
	_di_c_fill = c_fill_a


## Provinces Stage 4: market [param m]'s success rate for crafted [param kind]: the halls of that kind over its regions
## (region["halls"]) plus `max` `dan_lo` regional hall equivalent (`+1.5 * (s + ln(1+R))` for pill/artifact, `AC-GP-28`)
## divide the miss, ps' = 1 - (1 - ps) / (1 + market_ps_k x levels); [param ps] with none.
static func ps_at(gd: GameData, db: WorldDB, m: Dictionary, kind: String, ps: float) -> float:
	var hk: String = ""
	var kinds: Dictionary = ProvinceBuildings.cfg(gd).get("kinds", {})
	for k in kinds:
		if str(kinds[k].get("market_kind", "")) == kind:
			hk = str(k)
	var gp_eq: float = 0.0
	if (kind == "pill" or kind == "artifact") and db != null and db.count(GreatProjects.TABLE) > 0:
		for rid_gp in m.get("regions", {}):
			gp_eq = maxf(gp_eq, GreatProjects.region_craft_ps_equiv(gd, db, str(rid_gp)))
	if hk == "" and gp_eq <= 0.0:
		return ps
	var lv: float = gp_eq
	if hk != "":
		for rid in m.get("regions", {}):
			lv += float(int(db.get_record("regions", str(rid)).get("halls", {}).get(hk, 0)))
	return 1.0 - (1.0 - ps) / (1.0 + float(ProvinceBuildings.cfg(gd).get("market_ps_k", 0.1)) * lv)


## After the raw classes' prices (step (e)): each crafted class's demand, price, stock and next plan (Formulas E, F, H).
static func settle(
	gd: GameData, db: WorldDB, heads_by_market: Dictionary, markets: Array = [], mil_by_great_opt: Variant = null
) -> void:
	if markets.is_empty():
		markets = WorldEconomy._sorted_markets(db)
	var cfg: Dictionary = _cfg(gd)
	var sp := specs(gd)
	var rmeta: Dictionary = _recipe_meta(gd)
	var all_goods: PackedStringArray = rmeta.all_goods
	var groups_gi: Array = rmeta.groups_gi
	var groups_inv_n: PackedFloat64Array = rmeta.groups_inv_n
	var class_recipes: Dictionary = rmeta.class_recipes
	var n_goods: int = all_goods.size()
	var n_groups: int = groups_gi.size()
	var wsh_rec: Dictionary = db.get_record(WorldEconomy.TABLE, "mk_world_shares")
	var uval_map: Dictionary = TradeGoods.unit_value_map(gd)
	var mil_by_great: Dictionary = mil_by_great_opt as Dictionary if mil_by_great_opt is Dictionary else {}
	if not (mil_by_great_opt is Dictionary):
		for s: Dictionary in db.all("sects"):
			if str(s.get("status", "")) != "active":
				continue
			var ms: float = SectEconomy.mil_spend_mean(s)
			if ms == 0.0:
				continue
			var sid: String = str(s.id)
			var lord: String = str(s.get("lord_id", ""))
			mil_by_great[sid] = float(mil_by_great.get(sid, 0.0)) + ms
			if lord != "" and lord != sid:
				mil_by_great[lord] = float(mil_by_great.get(lord, 0.0)) + ms
	var basket: Array = cfg.demand.basket
	var tp_by_realm: Array = cfg.crafted.tp_by_realm
	var bmix_pill: float = float(cfg.classes.bmix.get("pill", 0.0))
	var goods_frac: float = float(cfg.demand.goods_frac)
	var mil_mix: Dictionary = cfg.demand.mix.military
	var player_cap: float = float(cfg.shop.player_cap)
	var c_short: float = float(cfg.price.c_short)
	var p_alpha: float = float(cfg.price.alpha)
	var cls_cfg: Dictionary = cfg.classes
	var cr_cfg: Dictionary = cfg.crafted
	var cr_deltap: float = float(cr_cfg.delta_p)
	var cr_inv_deltap: float = 1.0 / cr_deltap
	var cr_rho_ref: float = float(cr_cfg.get("rho_ref", 0.0))
	var gcfg: Dictionary = cfg.goods
	var sc_sigma: float = float(gcfg.sigma)
	var sc_neg_eta: float = -float(gcfg.eta)
	var sc_wmin: float = float(gcfg.wsh_min)
	var sc_one_p_sig: float = 1.0 + sc_sigma
	if _st_psf.size() < n_goods:
		_st_psf.resize(n_goods)
	if _st_grp_psf.size() < n_groups:
		_st_grp_psf.resize(n_groups)
	var r_cnt_s: int = maxi(1, gd.realms().size())
	var zero_heads_s: Array = []
	zero_heads_s.resize(r_cnt_s)
	zero_heads_s.fill(0)

	for m in markets:
		if not m.has("crafted"):
			continue
		var heads: Array = heads_by_market.get(str(m.id), zero_heads_s)
		var mil: float = float(mil_by_great.get(str(m.sect_id), 0.0))
		var pl: Dictionary = m.get("player", {})
		var pl_buy: Dictionary = pl.get("buy", {})
		var pl_sell: Dictionary = pl.get("sell", {})
		var has_pl: bool = not pl_buy.is_empty() or not pl_sell.is_empty()
		var m_fill: Array = m.fill
		var n_hb: int = mini(heads.size(), basket.size())
		var w_all_by_kind: Dictionary = {}
		if _st_hb.size() < n_hb:
			_st_hb.resize(n_hb)
		for rl in n_hb:
			_st_hb[rl] = float(heads[rl]) * float(basket[rl])
		for scid in sp:
			var sk: String = str(sp[scid].kind)
			if sk != "pill":
				var rl: int = clampi(int(sp[scid].realm), 0, n_hb - 1)
				w_all_by_kind[sk] = float(w_all_by_kind.get(sk, 0.0)) + _st_hb[rl]
		var m_classes: Dictionary = m.classes
		var rc_to_gis: Dictionary = rmeta.rc_to_gis
		_st_psf.fill(1.0)
		for rc in m_classes:
			var rc_s: String = str(rc)
			var gis_v: Variant = rc_to_gis.get(rc_s)
			if gis_v == null:
				continue
			var gis_rc: PackedInt32Array = gis_v as PackedInt32Array
			var mc_rc: Dictionary = m_classes[rc_s]
			var p_rc: float = float(mc_rc.get("p", 1.0))
			var wsh_rc_v: Variant = wsh_rec.get(rc_s)
			if not (wsh_rc_v is Dictionary) or (wsh_rc_v as Dictionary).is_empty():
				for gi_u in gis_rc:
					_st_psf[gi_u] = p_rc
				continue
			var wsh_d: Dictionary = wsh_rc_v as Dictionary
			var pool_d: Dictionary = mc_rc.pool
			var tot_c: float = float(mc_rc.stock)
			var sh_c: float = float(mc_rc.stock_sh)
			var inv_tot_c: float = 1.0 / tot_c if tot_c > 0.0 else 0.0
			var inv_sh_c: float = 1.0 / sh_c if sh_c > 0.0 else 0.0
			var sc_mean: float = 0.0
			var sc_rv_map: Dictionary = {}
			if sh_c > 0.0:
				for wg_k in wsh_d:
					var pv_w: float = float(pool_d.get(wg_k, 0.0))
					if pv_w > 0.0 and pv_w >= float(uval_map.get(wg_k, 1.0)):
						var wg_v: float = float(wsh_d[wg_k])
						var w_eff: float = wg_v if wg_v >= sc_wmin else sc_wmin
						var rv_w: float = pow(
							(pv_w * inv_tot_c + sc_sigma * w_eff) / (sc_one_p_sig * w_eff), sc_neg_eta
						)
						sc_mean += pv_w * inv_sh_c * rv_w
						sc_rv_map[wg_k] = rv_w
			var use_norm: bool = sh_c > 0.0 and sc_mean > 0.0
			var inv_mean: float = (1.0 / sc_mean) if use_norm else 1.0
			for gi_u in gis_rc:
				var g_u: String = all_goods[gi_u]
				var wg_v_u: Variant = wsh_d.get(g_u)
				if wg_v_u == null:
					_st_psf[gi_u] = p_rc
				else:
					var wg_f: float = float(wg_v_u)
					var rv_hit: Variant = sc_rv_map.get(g_u)
					var rv_u: float
					if rv_hit != null:
						rv_u = float(rv_hit)
					else:
						var w_eff_u: float = wg_f if wg_f >= sc_wmin else sc_wmin
						rv_u = pow(
							(float(pool_d.get(g_u, 0.0)) * inv_tot_c + sc_sigma * w_eff_u) / (sc_one_p_sig * w_eff_u),
							sc_neg_eta
						)
					_st_psf[gi_u] = p_rc * ((rv_u * inv_mean) if (use_norm and wg_f > 0.0) else rv_u)
		for gidx in n_groups:
			var gsum: float = 0.0
			for gi in groups_gi[gidx] as PackedInt32Array:
				gsum += _st_psf[gi]
			_st_grp_psf[gidx] = gsum * groups_inv_n[gidx]

		var m_crafted: Dictionary = m.crafted
		for cid in m_crafted:
			var sp_v: Variant = sp.get(cid)
			if sp_v == null:
				continue
			var spec: Dictionary = sp_v as Dictionary
			var c: Dictionary = m_crafted[cid]
			var kind: String = str(c.kind)
			var d_pre: float = 0.0
			if kind == "pill":
				var tier_i: int = int(spec.tier)
				for rl in n_hb:
					if int(tp_by_realm[rl]) == tier_i:
						d_pre += _st_hb[rl] * bmix_pill * (float(m_fill[rl]) if rl < m_fill.size() else 1.0)
			else:
				var w_all: float = float(w_all_by_kind.get(kind, 0.0))
				if w_all > 0.0:
					d_pre = (
						goods_frac
						* mil
						* float(mil_mix.get(kind, 0.0))
						* (_st_hb[clampi(int(spec.realm), 0, n_hb - 1)] / w_all)
					)
			var d: float = maxf(0.0, d_pre)
			var imp_f: float = float(c.get("imp_flow", 0.0))
			var exp_f: float = float(c.get("exp_flow", 0.0))
			var s_net: float = float(c.get("out", 0.0)) + imp_f - exp_f
			if has_pl:
				var cap: float = player_cap * d_pre
				d = maxf(0.0, d_pre + clampf(float(pl_buy.get(cid, 0.0)) - float(pl_sell.get(cid, 0.0)), -cap, cap))
				s_net += float(pl_sell.get(cid, 0.0))
			var c_stock: float = float(c.stock)
			var c_dmin: float = float(c.d_min)
			var c_p_old: float = float(c.p)
			var p_hi: float = float(cls_cfg.p_maxeff[kind] if float(c.cover) < c_short else cls_cfg.p_max[kind])
			var cover: float = maxf(0.0, c_stock + s_net) / maxf(d, c_dmin)
			var cref_k: float = float(cls_cfg.c_ref[kind])
			var p_star: float = (
				1.0
				if d <= 1e-6
				else (
					p_hi
					if cover <= 0.0
					else clampf(pow(cover / cref_k, -float(cls_cfg.eps[kind])), float(cls_cfg.p_min[kind]), p_hi)
				)
			)
			var dl_k: float = float(cls_cfg.delta[kind])
			var new_p: float = snappedf(
				clampf(c_p_old * pow(p_star / c_p_old, p_alpha), c_p_old / dl_k, c_p_old * dl_k), 0.000001
			)
			c.p = new_p
			c.cover = cover
			c.s = maxf(0.0, s_net)
			c.d = d
			c["imp"] = imp_f
			c["exp"] = exp_f
			c["imp_flow"] = 0.0
			c["exp_flow"] = 0.0
			c.stock = minf(
				(1.0 - float(cls_cfg.dk[kind])) * maxf(0.0, c_stock + s_net - d),
				float(cls_cfg.s_cap[kind]) * maxf(d, c_dmin)
			)
			var cost: float = 0.0
			for cr in class_recipes[cid] as Array:
				var rc_cost: float = 0.0
				if bool(cr[0]):
					var gi_arr: PackedInt32Array = cr[3]
					var a_arr: PackedFloat64Array = cr[4]
					for k in gi_arr.size():
						rc_cost += a_arr[k] * _st_psf[gi_arr[k]]
				else:
					rc_cost = _st_grp_psf[int(cr[3])]
				cost += float(cr[1]) * rc_cost
			var plan_now: float = float(c.plan)
			var plan_ref_now: float = float(c.plan_ref)
			var fill_now: float = float(c.get("fill_now", 1.0))
			if plan_ref_now <= 0.0:
				c.plan = 0.0
			else:
				var star: float = (
					plan_ref_now
					* pow(new_p / maxf(cost, 1e-9), float(cr_cfg.kappa))
					* pow(cref_k / maxf(cover, float(cr_cfg.c_lo)), float(cr_cfg.lambda))
				)
				var p_hat: float = maxf(plan_now, float(cr_cfg.phi_p) * plan_ref_now)
				var nxt: float = clampf(
					p_hat * pow(star / p_hat, float(cr_cfg.alpha_p)), p_hat * cr_inv_deltap, p_hat * cr_deltap
				)
				var fill_tol_v: float = float(cr_cfg.fill_tol)
				if fill_now < fill_tol_v:
					if cover < c_short and fill_now > 0.0 and nxt > plan_now:
						var short_step_min: float = clampf(float(cr_cfg.get("shortage_plan_step_min", 0.15)), 0.0, 1.0)
						var step_sc: float = clampf(fill_now / maxf(fill_tol_v, 1e-6), short_step_min, 1.0)
						c.plan = plan_now + (nxt - plan_now) * step_sc
					else:
						c.plan = minf(nxt, plan_now)
				else:
					c.plan = nxt
			c.plan_ref = plan_ref_now + cr_rho_ref * (d - plan_ref_now)
			c.fill = fill_now


## Formula F's drift of the plan at rest toward this season's demand [param d]: plan_ref + ρ_ref (d − plan_ref) (user
## decision 2026-11-21: workshops follow lasting demand).
static func ref_next(cfg: Dictionary, plan_ref: float, d: float) -> float:
	return plan_ref + float(cfg.crafted.get("rho_ref", 0.0)) * (d - plan_ref)


## Formula F's plan update from the plan, the plan at rest, the price over the inputs' cost [param ratio], the cover and
## this season's fill: plan* = plan_ref · r^κ · (c_ref / max(c, c_lo))^λ; plan' = clamp(p̂ (plan*/p̂)^α_p, p̂/δ_p, p̂ δ_p)
## with p̂ = max(plan, φ_p plan_ref); never above the plan when the fill is under fill_tol. {star, plan}.
static func plan_next(
	cfg: Dictionary, plan: float, plan_ref: float, ratio: float, cover: float, fill: float, kind: String = "pill"
) -> Dictionary:
	var cr: Dictionary = cfg.crafted
	if plan_ref <= 0.0:
		return {"star": 0.0, "plan": 0.0}
	var star: float = (
		plan_ref
		* pow(ratio, float(cr.kappa))
		* pow(float(cfg.classes.c_ref[kind]) / maxf(cover, float(cr.c_lo)), float(cr.lambda))
	)
	var p_hat: float = maxf(plan, float(cr.phi_p) * plan_ref)
	var nxt: float = clampf(
		p_hat * pow(star / p_hat, float(cr.alpha_p)), p_hat / float(cr.delta_p), p_hat * float(cr.delta_p)
	)
	var fill_tol_v: float = float(cr.fill_tol)
	var c_short_v: float = float(cfg.get("price", {}).get("c_short", 0.5))
	var next_plan: float = nxt
	if fill < fill_tol_v:
		if cover < c_short_v and fill > 0.0 and nxt > plan:
			var short_step_min: float = clampf(float(cr.get("shortage_plan_step_min", 0.15)), 0.0, 1.0)
			var step_sc: float = clampf(fill / maxf(fill_tol_v, 1e-6), short_step_min, 1.0)
			next_plan = plan + (nxt - plan) * step_sc
		else:
			next_plan = minf(nxt, plan)
	return {"star": star, "plan": next_plan}


## Heads by realm in each market (the contract's pop_cultivators summed over its regions).
static func heads_by_market(
	db: WorldDB, heads_by_region: Dictionary, markets: Array = [], n_realms_hint: int = 0
) -> Dictionary:
	if markets.is_empty():
		markets = WorldEconomy._sorted_markets(db)
	var r_cnt: int = n_realms_hint
	if r_cnt <= 0:
		for v in heads_by_region.values():
			if v is Array:
				r_cnt = maxi(r_cnt, (v as Array).size())
		if r_cnt <= 0:
			r_cnt = 5
	var out := {}
	for m in markets:
		var h: Array = []
		h.resize(r_cnt)
		h.fill(0)
		for rid in m.regions:
			var hr: Variant = heads_by_region.get(rid, null)
			if hr is Array:
				for i in mini(r_cnt, (hr as Array).size()):
					h[i] = int(h[i]) + int((hr as Array)[i])
		out[str(m.id)] = h
	return out
