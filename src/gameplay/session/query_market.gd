extends RefCounted
## Read-only Market, Auction, Claim Box, and Barter projections (ADR-0006).
##
## Extracted read-only collaborator behind [GameQuery]. Holds zero `static var` mutable caches
## (ADR-0006, AC-GL-30) and zero back-references to [GameQuery] or [GameSession].

const _QCommon := preload("res://src/gameplay/session/query_common.gd")
const _PlantPlan := preload("res://src/gameplay/session/advisor_plant_plan.gd")
const _MarketAppraisal := preload("res://src/gameplay/economy/market_appraisal.gd")
const _MarketPavilion := preload("res://src/gameplay/economy/market_pavilion.gd")
const _MarketEval := preload("res://src/gameplay/economy/market_eval.gd")
const _MarketBarter := preload("res://src/gameplay/economy/market_barter.gd")
const _MarketAuctions := preload("res://src/gameplay/economy/market_auctions.gd")
const _EventStore := preload("res://src/gameplay/events/event_store.gd")
const _RARITY_WORDS := {"1": "Phàm", "2": "Hạ", "3": "Trung", "4": "Thượng", "5": "Cực", "6": "Thánh"}


static func _active_art_tag_sets(gd: GameData, c: Character, db: WorldDB, sh: StatSheet) -> Array:
	if c == null or gd == null:
		return []
	var pf: Dictionary = BuildPreflightAnalyzer.analyze(c, gd, db, sh)
	var arts_lib: Dictionary = (
		Dictionary(gd.file("combat_library").get("arts", {}))
		if (gd.registry != null and gd.registry.has_file("combat_library"))
		else {}
	)
	var out: Array = []
	for aid_v in Array(pf.get("active_art_ids", [])):
		var aid: String = str(aid_v)
		var rec: Dictionary = Dictionary(arts_lib.get(aid, {}))
		var tset: Dictionary = {}
		for raw_t in Array(rec.get("tags", [])):
			var ct: String = BuildPreflightAnalyzer.canon_tag(str(raw_t))
			if ct != "":
				tset[ct] = true
		var el_s: String = BuildPreflightAnalyzer.canon_tag(str(rec.get("element", "")))
		if el_s != "":
			tset[el_s] = true
		var dt_s: String = BuildPreflightAnalyzer.canon_tag(str(rec.get("damage_type", rec.get("dtype", ""))))
		if dt_s != "":
			tset[dt_s] = true
		out.append(BuildPreflightAnalyzer.expand_aliased_tags(tset, float(rec.get("cooldown", 0.0))))
	return out


static func _session_sheet(s: Object) -> StatSheet:
	if s == null:
		return null
	if s.has_method("sheet"):
		return s.call("sheet") as StatSheet
	if s.player != null and s.gd != null:
		return StatSheet.build(s.player, s.gd, s.db, s.get("tree"))
	return null


static func _equip_ctx(s: Object) -> Dictionary:
	var gd: GameData = s.gd
	var sh: StatSheet = _session_sheet(s)
	var placed: Dictionary = EquipSlots.assign(s.player, gd, s.db, sh)
	var holders: Dictionary = {}
	for slot in EquipSlots.base_slot_names(gd):
		holders[str(slot)] = []
	holders[EquipSlots.EXTRA] = []
	for iid in placed.slot_of:
		var sl: String = str(placed.slot_of[iid])
		if sl != EquipSlots.EXTRA and holders.has(sl):
			holders[sl].append(str(iid))
	for extra_id in Array(placed.get("extra", [])):
		holders[EquipSlots.EXTRA].append(str(extra_id))
	var icon_cache: Dictionary = _QCommon.icon_cache(s)
	return {
		"sh": sh,
		"sheet": sh,
		"player": s.player,
		"db": s.db,
		"tree": s.get("tree"),
		"session": s,
		"active_art_tags": _active_art_tag_sets(gd, s.player, s.db, sh),
		"equipped_named_ids": _QCommon.equipped_named_ids(s.db, placed),
		"holders": holders,
		"icon_cache": icon_cache,
		"owned_counts": _owned_counts(s.db, s.player),
		"art_icon_fn": func(aid: String) -> String: return _QCommon.art_icon(aid, icon_cache),
	}


## Computes compact 2-tier inline comparison summary fields (`delta_power_pct`, `set_progress`,
## `matched_arts_count`) purely from [param card] and [param ectx] (T1-04, ADR-0006).
static func _inline_item_summary(
	gd: GameData, db: WorldDB, c: Character, it: Dictionary, card: Dictionary, ectx: Dictionary
) -> Dictionary:
	var delta_pwr_pct: float = 0.0
	var cmp: Dictionary = card.get("compare", {}) as Dictionary if card.get("compare", null) is Dictionary else {}
	if not cmp.is_empty() and cmp.has("delta_power"):
		var bp: float = float(cmp.get("before_power", 0.0))
		var dp: float = float(cmp.get("delta_power", 0.0))
		if bp > 1e-6:
			delta_pwr_pct = snappedf((dp / bp) * 100.0, 0.1)
	elif str(it.get("kind", "")) == "artifact" and c != null and gd != null and db != null:
		var iid: String = str(it.get("id", ""))
		if iid != "" and not c.equipped.has(iid) and db.has_record("items", iid):
			var target_sl: String = EquipSlots.EXTRA
			for bslot in EquipSlots.base_slot_names(gd):
				if EquipSlots.fits(gd, it, str(bslot)):
					target_sl = str(bslot)
					break
			var sh_opt: StatSheet = ectx.get("sheet", ectx.get("sh", null)) as StatSheet
			var tree_opt: DaoDoTree = ectx.get("tree", null) as DaoDoTree
			var pwr: Dictionary = ItemCard._compare_power_delta(
				gd, it, {}, target_sl, c, db, tree_opt, sh_opt, {}
			)
			var bp2: float = float(pwr.get("before_power", 0.0))
			var dp2: float = float(pwr.get("delta_power", 0.0))
			if bp2 > 1e-6:
				delta_pwr_pct = snappedf((dp2 / bp2) * 100.0, 0.1)

	var set_prog: String = ""
	var set_d: Dictionary = card.get("set", {}) as Dictionary if card.get("set", null) is Dictionary else {}
	var set_tot: int = int(set_d.get("total", 0))
	if set_tot > 0:
		set_prog = "%d/%d" % [int(set_d.get("worn", 0)), set_tot]

	var matched_arts: int = 0
	if not cmp.is_empty() and cmp.has("matched_art_count"):
		matched_arts = int(cmp.get("matched_art_count", 0))
	elif str(it.get("kind", "")) == "artifact" and gd != null and ectx.get("active_art_tags", null) is Array:
		var match_d: Dictionary = ItemCard._count_matching_mods(gd, it, ectx["active_art_tags"] as Array)
		matched_arts = int(match_d.get("matched_art_count", 0))

	return {
		"delta_power_pct": delta_pwr_pct,
		"set_progress": set_prog,
		"matched_arts_count": matched_arts,
	}


## Pure O(1) Stage-1 fit classification (`"usable_fit"` / `"collector"` / `"fodder"`) and canonical
## `wtp_mult` for Auction lots and Barter entries before clicking Appraise (T1-04, ADR-0006).
static func _stage1_fit_and_wtp(
	gd: GameData,
	db: WorldDB,
	evaluator_rec: Dictionary,
	it: Dictionary,
	channel: String,
	s_abs: int,
	consignor_id: String,
	v_app: int,
	builds: BuildGenerator,
	tags_cache: Dictionary,
	combat_cache: Dictionary,
	cached_eval: Dictionary = {}
) -> Dictionary:
	if gd == null or db == null or evaluator_rec.is_empty() or it.is_empty():
		return {"stage1_fit": "fodder", "wtp_mult": 0.55}
	var s1: Dictionary = _MarketEval.stage1_usability_and_fit(
		gd, db, evaluator_rec, it, builds, null, false, tags_cache, combat_cache
	)
	var eligible: bool = bool(s1.get("eligible", false))
	var fit_raw: float = float(s1.get("fit_raw", 0.0))
	var is_coll: bool = false
	if not eligible:
		is_coll = _MarketEval.is_collector_or_heir_fit(
			gd, db, evaluator_rec, it, null, tags_cache, combat_cache, builds
		)
	var stage1_fit: String = "usable_fit" if eligible else ("collector" if is_coll else "fodder")
	var wtp_mult: float = 0.55
	if not cached_eval.is_empty() and cached_eval.has("wtp_mult"):
		wtp_mult = float(cached_eval.get("wtp_mult", 0.55))
	else:
		var proxy_g: float = clampf(fit_raw * 0.50, 0.0, 0.70) if (eligible and fit_raw >= 0.0) else 0.0
		var wtp_res: Dictionary = _MarketEval.compute_wtp(
			gd,
			db,
			evaluator_rec,
			it,
			channel,
			s_abs,
			proxy_g,
			fit_raw,
			consignor_id,
			false,
			v_app,
			null,
			tags_cache,
			combat_cache,
			builds
		)
		wtp_mult = float(wtp_res.get("wtp_mult", 0.55))
	return {
		"stage1_fit": stage1_fit,
		"wtp_mult": snappedf(wtp_mult, 0.001),
	}


static func _auction_specialty_and_screen(gd: GameData, auc: Dictionary, place: Dictionary) -> Dictionary:
	var specs: Array[String] = []
	for raw_c in Array(auc.get("specialty_categories", [])):
		var cs: String = str(raw_c).strip_edges()
		if cs != "" and not specs.has(cs):
			specs.append(cs)
	if specs.is_empty() and not place.is_empty():
		specs = _MarketAuctions.venue_specialty_categories(gd, place)
	var sealed_scr: bool = bool(auc.get("sealed_screen", false))
	if not auc.has("sealed_screen") and not place.is_empty():
		var gv: Dictionary = _MarketAuctions.grand_venue_for_place(gd, place)
		sealed_scr = (
			not gv.is_empty()
			and (bool(gv.get("flagship", false)) or str(gv.get("co_host_sect", "")) == "thien_bao")
		)
	return {"specialty_categories": specs, "sealed_screen": sealed_scr}


static func _returning_reserve_note(gd: GameData, returning_unsold: bool, unsold_count: int) -> String:
	if not returning_unsold:
		return ""
	var ret_mult_pct: int = roundi(float(_MarketAuctions.config(gd).get("returning_lot_reserve_mult", 0.80)) * 100.0)
	if unsold_count > 1:
		return "Returning unsold lot x%d (reduced %d%% reserve)" % [unsold_count, ret_mult_pct]
	return "Returning unsold lot (reduced %d%% reserve)" % ret_mult_pct


static func _check_host_sect_admission(
	db: WorldDB, c: Character, host_sect_id: String, min_standing: float = -1000.0
) -> Dictionary:
	if db == null or c == null or host_sect_id == "":
		return {"ok": true, "blocker": ""}
	var h_sect: Dictionary = db.peek_record("sects", host_sect_id)
	if not h_sect.is_empty() and str(h_sect.get("status", "active")) != "active":
		return {"ok": false, "blocker": "host_sect_fallen"}
	var st_rec: Dictionary = db.peek_record(SectMembers.TABLE, "%s:%s" % [host_sect_id, c.id])
	if bool(st_rec.get("expelled_from_sect", false)):
		return {"ok": false, "blocker": "expelled"}
	if c.sect_id != "" and c.sect_id != host_sect_id:
		var p_sect: Dictionary = db.peek_record("sects", c.sect_id)
		if (
			Array(h_sect.get("wars", [])).has(c.sect_id)
			or Array(p_sect.get("wars", [])).has(host_sect_id)
		):
			return {"ok": false, "blocker": "host_hostile"}
	var st_val: float = float(st_rec.get("standing", 0.0))
	if st_val <= -30.0:
		return {"ok": false, "blocker": "host_hostile"}
	if min_standing > -999.0 and st_val < min_standing:
		return {"ok": false, "blocker": "insufficient_standing"}
	return {"ok": true, "blocker": ""}


## Canonical signature used to aggregate player-owned bag quantities across market and auction rows.
static func _item_ownership_key(it: Dictionary) -> String:
	var kind: String = str(it.get("kind", ""))
	match kind:
		"pill", "herb", "material", "treasure":
			var tpl: String = str(it.get("template", ""))
			return ("%s:%s" % [kind, tpl]) if tpl != "" else ""
		"talisman":
			if bool(it.get("is_phu_bao", false)):
				var pb_id: String = str(it.get("template", it.get("art_id", "")))
				return ("phu_bao:%s" % pb_id) if pb_id != "" else ""
			var tal_id: String = str(it.get("template", ""))
			return ("talisman:%s" % tal_id) if tal_id != "" else ""
		"talisman_pattern":
			var pat_id: String = str(it.get("template_id", it.get("template", "")))
			return ("talisman_pattern:%s" % pat_id) if pat_id != "" else ""
		"cong_phap":
			var tid: String = str(it.get("tech_id", it.get("template", "")))
			return ("cong_phap:%s" % tid) if tid != "" else ""
		"diagram_manual", "diagram":
			var did: String = str(it.get("diagram_id", it.get("template", "")))
			return ("diagram_manual:%s" % did) if did != "" else ""
		"artifact_blueprint", "blueprint":
			var bp_id: String = str(it.get("template", ""))
			return ("artifact_blueprint:%s" % bp_id) if bp_id != "" else ""
		"recipe", "recipe_manual", "alchemy_recipe":
			var rid: String = str(it.get("recipe_id", it.get("template", "")))
			return ("recipe:%s" % rid) if rid != "" else ""
		"artifact":
			var named_id: String = str(it.get("named", ""))
			return ("artifact_named:%s" % named_id) if named_id != "" else ""
		"storage":
			var st_id: String = str(it.get("template", it.get("name", "")))
			return ("storage:%s" % st_id) if st_id != "" else ""
		"beast_egg":
			var sp_id: String = str(it.get("species", it.get("family_id", "")))
			return ("beast_egg:%s" % sp_id) if sp_id != "" else ""
		"insect_brood":
			var ins_id: String = str(it.get("species_id", ""))
			return ("insect_brood:%s" % ins_id) if ins_id != "" else ""
		_:
			var fallback_tpl: String = str(it.get("template", ""))
			return ("%s:%s" % [kind, fallback_tpl]) if (kind != "" and fallback_tpl != "") else ""


static func _owned_counts(db: WorldDB, c: Character) -> Dictionary:
	var counts: Dictionary = {}
	if db == null or c == null or c.id == "":
		return counts
	for raw_it in db.items_of(c.id):
		if not (raw_it is Dictionary):
			continue
		var inv_it: Dictionary = raw_it as Dictionary
		if inv_it.has("destroyed_year") and inv_it.get("destroyed_year", null) != null:
			continue
		var sig: String = _item_ownership_key(inv_it)
		if sig != "":
			counts[sig] = int(counts.get(sig, 0)) + maxi(1, int(inv_it.get("qty", 1)))
	return counts


static func _owned_qty_for(owned_counts: Dictionary, it: Dictionary) -> int:
	if owned_counts.is_empty() or it.is_empty():
		return 0
	var sig: String = _item_ownership_key(it)
	return int(owned_counts.get(sig, 0)) if sig != "" else 0


## True when [param c] already knows the technique, diagram, blueprint, talisman pattern, or recipe taught by [param it].
static func _is_item_already_learned(c: Character, it: Dictionary) -> bool:
	if c == null or it.is_empty():
		return false
	match str(it.get("kind", "")):
		"cong_phap":
			var tid: String = str(it.get("tech_id", ""))
			return tid != "" and c.techniques.has(tid)
		"diagram_manual", "diagram":
			var did: String = str(it.get("diagram_id", ""))
			if did == "":
				return false
			for k in c.known_diagrams:
				if k is Dictionary and str((k as Dictionary).get("id", "")) == did:
					return true
			return false
		"artifact_blueprint", "blueprint":
			var bp_id: String = str(it.get("template", ""))
			return bp_id != "" and c.has_blueprint(bp_id)
		"talisman_pattern":
			var pat_id: String = str(it.get("template_id", it.get("template", "")))
			return pat_id != "" and c.has_talisman_pattern(pat_id)
		"recipe", "recipe_manual", "alchemy_recipe":
			var rid: String = str(it.get("recipe_id", it.get("template", "")))
			if rid == "":
				return false
			var kr: Variant = c.get("known_recipes")
			if kr is Array:
				return (kr as Array).has(rid)
			if kr is Dictionary:
				return (kr as Dictionary).has(rid)
			return false
	return false


static func _is_breakthrough_pill(gd: GameData, it: Dictionary) -> bool:
	if str(it.get("kind", "")) != "pill":
		return false
	if bool(it.get("is_breakthrough", false)):
		return true
	if str(Dictionary(it.get("effect", {})).get("type", "")) == "breakthrough":
		return true
	var tpl: String = str(it.get("template", ""))
	if tpl != "" and gd != null:
		var rec: Dictionary = gd.recipe(tpl)
		if not rec.is_empty():
			if str(Dictionary(rec.get("effect", {})).get("type", "")) == "breakthrough":
				return true
			if Alchemy.is_breakthrough(rec):
				return true
	return false


static func _collect_needed_herbs(s: Object, gd: GameData, c: Character) -> Dictionary:
	var pp_set: Dictionary = {}
	var rec_set: Dictionary = {}
	if gd != null and c != null:
		# Active Plant Plan herbs (pure read-only; zero DB/RNG mutations).
		if s != null and s.get("field") != null and s.get("alchemy") != null:
			var pp: Dictionary = _PlantPlan.plant_plan(s)
			for raw_step in Array(pp.get("recommended_steps", [])):
				if raw_step is Dictionary:
					var sd: Dictionary = raw_step as Dictionary
					for k in ["herb_id", "target_id"]:
						var hv: String = str(sd.get(k, ""))
						if hv != "":
							pp_set[hv] = true
			for raw_bs in Array(pp.get("blocked_seed_steps", [])):
				if raw_bs is Dictionary:
					var bh: String = str((raw_bs as Dictionary).get("herb_id", ""))
					if bh != "":
						pp_set[bh] = true
			for raw_plot_sched in Array(pp.get("schedule", [])):
				for raw_task in Array(raw_plot_sched):
					if raw_task is Dictionary:
						var td: Dictionary = raw_task as Dictionary
						for k in ["herb", "item_id"]:
							var tv: String = str(td.get(k, ""))
							if tv != "":
								pp_set[tv] = true
			for raw_uh in Array(pp.get("unplantable_herbs", [])):
				var uhs: String = str(raw_uh)
				if uhs != "":
					pp_set[uhs] = true
			var plan_rid: String = str(pp.get("recipe_id", ""))
			if plan_rid != "":
				var plan_rec: Dictionary = gd.recipe(plan_rid)
				for ing in Array(plan_rec.get("ingredients", [])):
					if ing is Dictionary and Alchemy.is_herb_entry(ing as Dictionary):
						var mh: String = str((ing as Dictionary).get("herb", ""))
						if mh != "":
							pp_set[mh] = true
				var ing_plan: Dictionary = s.alchemy.find_ingredients(c, plan_rec)
				for raw_pid in Array(ing_plan.get("items", [])):
					var pid_s: String = str(raw_pid)
					if pid_s != "":
						pp_set[pid_s] = true
		# Next-realm & breakthrough recipe main herbs.
		if c.realm_index < gd.realms().size() - 1:
			var next_req: Dictionary = Dictionary(gd.realm(c.realm_index + 1).get("entry_requirement", {}))
			var next_tag: String = str(next_req.get("item_tag", ""))
			if next_tag != "":
				var next_rec: Dictionary = _PlantPlan.recipe_for_tag(gd, next_tag)
				for ing in Array(next_rec.get("ingredients", [])):
					if ing is Dictionary and Alchemy.is_herb_entry(ing as Dictionary):
						var mh: String = str((ing as Dictionary).get("herb", ""))
						if mh != "":
							rec_set[mh] = true
		for raw_r in gd.recipes():
			if not (raw_r is Dictionary):
				continue
			var r: Dictionary = raw_r as Dictionary
			if not Alchemy.is_breakthrough(r):
				continue
			for ing in Array(r.get("ingredients", [])):
				if ing is Dictionary and Alchemy.is_herb_entry(ing as Dictionary):
					var mh: String = str((ing as Dictionary).get("herb", ""))
					if mh != "":
						rec_set[mh] = true
	var union_set: Dictionary = {}
	var pp_herbs: Array[String] = []
	for k in pp_set.keys():
		var ks: String = str(k)
		pp_herbs.append(ks)
		union_set[ks] = true
	pp_herbs.sort()
	var rec_herbs: Array[String] = []
	for k in rec_set.keys():
		var ks: String = str(k)
		rec_herbs.append(ks)
		union_set[ks] = true
	rec_herbs.sort()
	var needed_herbs: Array[String] = []
	for k in union_set.keys():
		needed_herbs.append(str(k))
	needed_herbs.sort()
	return {
		"plant_plan_herbs": pp_herbs,
		"recipe_herbs": rec_herbs,
		"needed_herbs": needed_herbs,
		"needed_set": union_set,
	}


static func _base_item_row(s: Object, it: Dictionary, ectx: Dictionary, include_meta: bool = true) -> Dictionary:
	var gd: GameData = s.gd
	var text: String = s.items.describe(it)
	var gd_info: Dictionary = _market_item_grade_detail(gd, s.items, it, text)
	var icon_path: String = _QCommon.item_icon(it, ectx.icon_cache)
	var owned_qty: int = _owned_qty_for(ectx.get("owned_counts", {}) as Dictionary, it)
	var already_learned: bool = _is_item_already_learned(s.player, it)
	var card_ctx: Dictionary = _market_card_ctx(
		gd, s.db, s.items, s.player, it, ectx.equipped_named_ids, ectx.holders, icon_path, ectx.art_icon_fn, ectx
	)
	card_ctx["known"] = already_learned
	var card: Dictionary = ItemCard.build(gd, it, card_ctx)
	var inline_sum: Dictionary = _inline_item_summary(gd, s.db, s.player, it, card, ectx)
	var row := {
		"id": str(it.get("id", "")),
		"name": str(it.get("name", "")),
		"kind": str(it.get("kind", "")),
		"rarity": ItemRarity.of(gd, it),
		"qty": maxi(1, int(it.get("qty", 1))) if include_meta else int(it.get("qty", 1)),
		"owned_qty": owned_qty,
		"already_learned": already_learned,
		"grade": str(gd_info.grade),
		"detail": str(gd_info.detail),
		"text": text,
		"icon": icon_path,
		"delta_power_pct": float(inline_sum.delta_power_pct),
		"set_progress": str(inline_sum.set_progress),
		"matched_arts_count": int(inline_sum.matched_arts_count),
		"card": card,
	}
	if include_meta:
		row["tier"] = _market_item_tier(gd, it)
		row["grade_rank"] = int(it.get("grade", 0))
		row["item"] = it.duplicate(true)
	return row


## The market's goods at [param place_id] as display lines (a stand-in until the trade window is designed).
static func market_lines(s: Object, place_id: String) -> Array:
	var out: Array = []
	for it in s.market.stock(place_id):
		out.append(s.items.describe(it))
	return out


## The market's goods at [param place_id] as structured item rows with PoE2-style [ItemCard] data.
## Strictly read-only (zero RNG draws, never calls ensure_stock / restock_raw); returns deep copies.
static func market_items(s: Object, place_id: String) -> Array:
	if s == null or s.market == null or s.player == null or s.gd == null:
		return []
	var ectx: Dictionary = _equip_ctx(s)
	var out: Array = []
	for it in s.market.stock(place_id):
		var row: Dictionary = _base_item_row(s, it, ectx, false)
		row["price"] = s.market.buy_price(s.player, ectx.sh, it, place_id)
		out.append(row)
	return out


## Composite pure-peek read-only market & *Vạn Bảo Lâu* Pavilion view for [param place_id]
## (defaults to `s.player.location_id` when empty; ADR-0006, ADR-0013, market.md UI Requirements & AC-MK-14).
## Builds `s.sheet()` ONCE per call, performs zero DB/RNG mutations (leaves `s.to_dict()` and `s.rng.state`
## bit-identical), and returns complete deep copies (`duplicate(true)`) including `Breakdown.to_dict()` payloads.
static func market_view(s: Object, place_id: String = "") -> Dictionary:
	if s == null or s.market == null or s.player == null or s.gd == null or s.db == null:
		return {}
	var gd: GameData = s.gd
	var db: WorldDB = s.db
	var c: Character = s.player
	var eff_pid: String = place_id if place_id != "" else c.location_id
	var place: Dictionary = db.get_record("places", eff_pid)
	var pkind: String = str(place.get("kind", ""))
	var has_mkt: bool = bool(place.get("market", false))
	var acc: Dictionary = s.market.market_access_check(eff_pid, c.sect_id)
	var ectx: Dictionary = _equip_ctx(s)
	var sh: StatSheet = ectx.sh

	var m_cfg: Dictionary = gd.session().market
	var profiles: Dictionary = (
		m_cfg.get("by_place_kind", {}) as Dictionary if m_cfg.get("by_place_kind", null) is Dictionary else {}
	)
	var prof: Dictionary = profiles.get(pkind, profiles.get("town", {})) as Dictionary if has_mkt else {}
	var cargo_w: int = Market.cargo_weight(gd, db, c.id)
	var cargo_cap: int = Market.cargo_capacity(gd, db, c.id)
	var pstat: Dictionary = _MarketPavilion.pawn_pool_status(gd, db, eff_pid)

	# 1. Tier-1 Buy shelf rows
	var buy_rows: Array = []
	for it in s.market.stock(eff_pid):
		var row: Dictionary = _base_item_row(s, it, ectx)
		var ic: Dictionary = s.market.item_class(it)
		var bd_buy: Breakdown = s.market.buy_price_breakdown(c, sh, it, eff_pid)
		(
			row
			. merge(
				{
					"price": int(roundi(bd_buy.total)),
					"breakdown": bd_buy.to_dict(),
					"is_raw": bool(ic.get("raw", false)),
					"shelf_protected": bool(it.get("shelf_protected", false)),
					"origin_market": str(it.get("origin_market", "")),
					"weight_unit": Market.item_weight_unit(gd, it),
				},
				true
			)
		)
		buy_rows.append(row)

	# 2. Tier-1 Sell & Tier-2 Pawn candidate rows from player's owned items
	var needed_info: Dictionary = _collect_needed_herbs(s, gd, c)
	var needed_set: Dictionary = Dictionary(needed_info.get("needed_set", {}))
	var armed_belt_ids: Dictionary = {}
	var fp_t: Variant = s.get("_fight_prep_talismans")
	if fp_t is Dictionary:
		var fp_dict: Dictionary = fp_t as Dictionary
		var bp_single: Variant = fp_dict.get("combat_belt_pill", null)
		if bp_single is Dictionary:
			var bp_iid: String = str((bp_single as Dictionary).get("item_id", ""))
			if bp_iid != "":
				armed_belt_ids[bp_iid] = true
		var bp_multi: Variant = fp_dict.get("combat_belt_pills", null)
		if bp_multi is Array:
			for raw_bp in bp_multi as Array:
				if raw_bp is Dictionary:
					var bp_id: String = str((raw_bp as Dictionary).get("item_id", ""))
					if bp_id != "":
						armed_belt_ids[bp_id] = true
				elif raw_bp is String and str(raw_bp) != "":
					armed_belt_ids[str(raw_bp)] = true
	var sell_rows: Array = []
	var pawn_rows: Array = []
	for it in db.items_of(c.id):
		if it.has("destroyed_year") and it.get("destroyed_year", null) != null:
			continue
		var iid: String = str(it.get("id", ""))
		var base_row: Dictionary = _base_item_row(s, it, ectx)
		var is_t2: bool = _MarketAppraisal.is_non_fungible(gd, it)
		var is_pb: bool = bool(it.get("is_phu_bao", false))
		var is_bt: bool = _is_breakthrough_pill(gd, it)
		var is_armed_belt: bool = armed_belt_ids.has(iid)
		var tpl_s: String = str(it.get("template", ""))
		var is_rec_needed: bool = (
			str(it.get("kind", "")) == "herb"
			and (needed_set.has(iid) or (tpl_s != "" and needed_set.has(tpl_s)))
		)
		var vchk: Dictionary = s.market.validate_outbound_item(c, eff_pid, iid, true)
		var bd_sell: Breakdown = s.market.sell_price_breakdown(c, sh, it, eff_pid)
		var srow: Dictionary = base_row.duplicate(false)
		(
			srow
			. merge(
				{
					"price": int(roundi(bd_sell.total)),
					"breakdown": bd_sell.to_dict(),
					"is_non_fungible": is_t2,
					"is_phu_bao": is_pb,
					"is_breakthrough": is_bt,
					"armed_combat_belt": is_armed_belt,
					"reserved": bool(it.get("reserved", false)) or is_armed_belt,
					"recipe_needed": is_rec_needed,
					"outbound_ok": bool(vchk.get("ok", false)),
					"outbound_reason": str(vchk.get("reason", "")),
					"outbound_message": str(vchk.get("message", "")),
					"is_natal": bool(vchk.get("is_natal", false)),
					"natal_seasons": int(vchk.get("natal_seasons", 0)),
					"weight_unit": Market.item_weight_unit(gd, it),
				},
				true
			)
		)
		sell_rows.append(srow)
		if is_t2:
			var pq: Dictionary = _MarketPavilion.pawn_quote(gd, db, c, eff_pid, iid)
			var prow: Dictionary = base_row.duplicate(false)
			(
				prow
				. merge(
					{
						"will_split": int(it.get("qty", 1)) > 1,
						"v_appraised": int(pq.get("v_appraised", _MarketAppraisal.v_appraised(gd, it))),
						"offer_raw": int(pq.get("offer_raw", 0)),
						"capped_offer": int(pq.get("capped_offer", 0)),
						"is_capped": bool(pq.get("is_capped", false)),
						"shortfall": int(pq.get("shortfall", 0)),
						"ok": bool(pq.get("ok", false)),
						"reason": str(pq.get("reason", "")),
						"message": str(pq.get("message", "")),
						"warnings": Array(pq.get("warnings", [])).duplicate(),
						"is_phu_bao": is_pb,
						"is_forbidden_outside": bool(pq.get("is_forbidden_outside", false)),
						"breakdown": _pawn_breakdown_from_quote(gd, it, pq).to_dict(),
					},
					true
				)
			)
			pawn_rows.append(prow)

	# 3. Pavilion Showcase rows
	var showcase_rows: Array = []
	for it in _MarketPavilion.showcase_items(db, eff_pid):
		var row: Dictionary = _base_item_row(s, it, ectx)
		var w_unit: int = Market.item_weight_unit(gd, it)
		var bd_sc: Breakdown = _MarketPavilion.showcase_price_breakdown(gd, it)
		var sc_price: int = int(roundi(bd_sc.total))
		(
			row
			. merge(
				{
					"v_appraised": _MarketAppraisal.v_appraised(gd, it),
					"price": sc_price,
					"breakdown": bd_sc.to_dict(),
					"pavilion_source": str(it.get("pavilion_source", "auto")),
					"pawned_year": int(it.get("pawned_year", -1)),
					"market_bought_note": str(it.get("kind", "")) == "cong_phap",
					"weight_unit": w_unit,
					"can_afford": c.linh_thach >= sc_price,
					"fits_cargo": cargo_w + w_unit <= cargo_cap,
				},
				true
			)
		)
		showcase_rows.append(row)

	# 4. Periodic Auctions & Place Claim Box blocks (Phase C2, pure read-only)
	var auc_rows: Array = []
	var s_now: int = s.season_index()
	for raw_a in db.all(_MarketAuctions.TABLE):
		if not (raw_a is Dictionary):
			continue
		var a: Dictionary = raw_a as Dictionary
		var ast: String = str(a.get("status", ""))
		if str(a.get("place_id", "")) != eff_pid or (ast != "announced" and ast != "open"):
			continue
		var fire_s: int = int(a.get("fire_season", 0))
		var rev_meta: Dictionary = _auction_specialty_and_screen(gd, a, place)
		(
			auc_rows
			. append(
				{
					"id": str(a.get("id", "")),
					"place_id": eff_pid,
					"place_name": str(a.get("place_name", eff_pid)),
					"is_great_seat": bool(a.get("is_great_seat", false)),
					"specialty_categories": rev_meta.specialty_categories,
					"sealed_screen": bool(rev_meta.sealed_screen),
					"status": ast,
					"announce_season": int(a.get("announce_season", 0)),
					"fire_season": fire_s,
					"seasons_until_fire": maxi(0, fire_s - s_now),
					"lot_count": Array(a.get("lots", [])).size(),
					"can_consign": ast == "announced" and s_now < fire_s and eff_pid == c.location_id and bool(acc.ok),
					"can_attend": ast == "open" and eff_pid == c.location_id and bool(acc.ok),
				}
			)
		)
	auc_rows.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			return (
				int(a.fire_season) < int(b.fire_season)
				if int(a.fire_season) != int(b.fire_season)
				else str(a.id) < str(b.id)
			)
	)

	var p_cid: int = int(place.get("continent_id", -1))
	var provider: Object = active_l10n_provider(null)
	var bm: Dictionary = black_market_by_continent_id(gd, p_cid, provider)
	var feats: Array = continent_features_for_place(gd, db, place, provider)

	return (
		{
			"place_id": eff_pid,
			"place_name": str(place.get("name", eff_pid)),
			"place_kind": pkind,
			"has_market": has_mkt,
			"access": acc,
			"is_here": eff_pid == c.location_id,
			"look_only": s.has_pending_event() or s.has_pending_mercy(),
			"max_tier_consumable": int(prof.get("max_tier_consumable", 0)) if has_mkt else 0,
			"cargo_weight": cargo_w,
			"cargo_capacity": cargo_cap,
			"player_stones": c.linh_thach,
			"on_continent": bool(pstat.on_continent),
			"market_id": str(pstat.market_id),
			"market_sect_id": str(pstat.sect_id),
			"pool_balance": float(pstat.pool_balance),
			"pool_start_of_season": float(pstat.pool_start_of_season),
			"black_market": bm,
			"black_market_id": str(bm.get("id", "")),
			"black_market_name": str(bm.get("name", "")),
			"black_market_lore": str(bm.get("lore", "")),
			"black_market_opening": str(bm.get("opening_condition", "")),
			"features": feats,
			"buy": buy_rows,
			"sell": sell_rows,
			"plant_plan_herbs": needed_info.get("plant_plan_herbs", []),
			"recipe_herbs": needed_info.get("recipe_herbs", []),
			"needed_herbs": needed_info.get("needed_herbs", []),
			"pavilion":
			{
				"showcase_slot_max": _MarketPavilion.max_showcase_slots_for_kind(gd, pkind),
				"vault_dest_place_id": _MarketPavilion.resolve_vault_destination(gd, db, eff_pid),
				"vault_count": _MarketPavilion.vault_items_fifo(db, eff_pid).size(),
				"pawn_season_cap": int(pstat.pawn_season_cap),
				"pawn_paid_season": int(pstat.pawn_paid_season),
				"pawn_cap_remaining": int(pstat.pawn_cap_remaining),
				"pool_balance": float(pstat.pool_balance),
				"pool_start_of_season": float(pstat.pool_start_of_season),
				"showcase": showcase_rows,
				"pawn_candidates": pawn_rows,
			},
			"auctions": auc_rows,
			"claim_box": claim_box(s, eff_pid),
			"shadow_desk": shadow_desk_view(s, eff_pid),
		}
		. duplicate(true)
	)


## Pure-peek read-only *Hắc Thị* Shadow Desk view for [param place_id] (defaults to `s.player.location_id`;
## T2-07, ADR-0006). Calls Wave 1 [Market] readers (`black_market_hub_for`, `black_market_access_check`,
## `fence_quote`, and `shadow_showcase_lots`) while guaranteeing zero `WorldDB` or `rng` mutations
## (uses an ephemeral scratch `WorldDB` when seasonal shadow lots have not yet been materialized on `s.db`).
static func shadow_desk_view(s: Object, place_id: String = "") -> Dictionary:
	if s == null or s.player == null or s.gd == null or s.db == null:
		return {
			"ok": false,
			"has_shadow_desk": false,
			"reason": "invalid_session",
			"message": "",
			"place_id": place_id,
			"showcase_lots": [],
			"fence_candidates": [],
		}
	var gd: GameData = s.gd
	var db: WorldDB = s.db
	var c: Character = s.player
	var eff_pid: String = place_id if place_id != "" else c.location_id
	var place: Dictionary = db.peek_record("places", eff_pid)
	var items_fac: ItemFactory = s.items if s.items != null else ItemFactory.new(gd)
	var mkt: Market = s.market if s.market != null else Market.new(gd, db, items_fac)
	var hub: Dictionary = Market.black_market_hub_for(gd, place)
	var acc: Dictionary = mkt.black_market_access_check(eff_pid)
	var access_ok: bool = bool(acc.get("ok", false))
	var has_desk: bool = not hub.is_empty()
	var reg_acc: Dictionary = mkt.market_access_check(eff_pid, c.sect_id) if not place.is_empty() else {"ok": false}
	var embargo_bypassed: bool = (
		access_ok
		and not bool(reg_acc.get("ok", true))
		and str(reg_acc.get("reason", "")) == "market_embargoed"
	)

	var provider: Object = active_l10n_provider(null)
	var p_cid: int = int(place.get("continent_id", -1))
	var bm_loc: Dictionary = black_market_by_continent_id(gd, p_cid, provider) if p_cid >= 0 else {}
	var hub_id: String = str(hub.get("id", bm_loc.get("id", "")))
	var hub_name_en: String = str(hub.get("name_en", bm_loc.get("name_en", "")))
	var hub_name_vi: String = str(hub.get("name_vi", bm_loc.get("name_vi", "")))
	var hub_name: String = str(bm_loc.get("name", ""))
	if hub_name == "":
		hub_name = (
			"%s (%s)" % [hub_name_en, hub_name_vi]
			if (hub_name_en != "" and hub_name_vi != "")
			else (hub_name_en if hub_name_en != "" else hub_name_vi)
		)
	var hub_lore: String = str(bm_loc.get("lore", hub.get("lore_en", hub.get("lore_vi", ""))))
	var hub_open: String = str(
		bm_loc.get("opening_condition", hub.get("opening_condition_en", hub.get("opening_condition_vi", "")))
	)
	var bm_cfg: Dictionary = (
		gd.file(WorldEconomy.FILE).get("black_markets", {}) as Dictionary
		if (gd.registry != null and gd.registry.has_file(WorldEconomy.FILE))
		else {}
	)
	var markup_mult: float = float(hub.get("markup_mult", bm_cfg.get("default_markup_mult", 1.35)))
	var fence_mult: float = float(hub.get("fence_buyback_mult", bm_cfg.get("default_fence_buyback_mult", 0.72)))
	var base_scandal_risk: float = float(hub.get("scandal_risk", bm_cfg.get("scandal_risk_base", 0.15)))
	var scandal_risk: float = mkt.effective_black_market_scandal_risk(c, hub, int(s.year))
	var cargo_w: int = Market.cargo_weight(gd, db, c.id)
	var cargo_cap: int = Market.cargo_capacity(gd, db, c.id)
	var p_rec: Dictionary = db.peek_record("people", c.id)
	var heat: int = Market.effective_thien_xu_heat(gd, db, c.id, int(s.year))

	if not has_desk:
		return (
			{
				"ok": false,
				"has_shadow_desk": false,
				"access_ok": false,
				"reason": str(acc.get("reason", "not_black_market")),
				"message": str(acc.get("message", "No Hắc Thị shadow desk operates here.")),
				"place_id": eff_pid,
				"place_name": str(place.get("name", eff_pid)),
				"continent_id": p_cid,
				"is_here": eff_pid == c.location_id,
				"look_only": s.has_pending_event() or s.has_pending_mercy(),
				"embargo_bypassed": false,
				"hub_id": "",
				"hub_name": "",
				"hub_name_vi": "",
				"hub_name_en": "",
				"hub_name_han": "",
				"hub_lore": "",
				"opening_condition": "",
				"patron_sect": "",
				"sovereign_sect": "",
				"markup_mult": markup_mult,
				"fence_buyback_mult": fence_mult,
				"base_scandal_risk": base_scandal_risk,
				"scandal_risk": scandal_risk,
				"contraband_tags": [],
				"player_stones": c.linh_thach,
				"player_thien_xu_heat": heat,
				"cargo_weight": cargo_w,
				"cargo_capacity": cargo_cap,
				"pool_id": "",
				"pool_avail": 0,
				"showcase_lots": [],
				"fence_candidates": [],
			}
			. duplicate(true)
		)

	var ectx: Dictionary = _equip_ctx(s)
	var spy: int = maxi(1, int(gd.cultivation_rules().get("seasons_per_year", 4)))
	var s_abs: int = int(s.year) * spy + int(s.season)
	var game_seed: Variant = s.get("seed_value")

	var raw_lots: Array = []
	if access_ok:
		if int(place.get("shadow_season", -1)) == s_abs:
			raw_lots = mkt.shadow_showcase_lots(eff_pid, int(s.year), int(s.season), game_seed, c)
		else:
			# Pure ADR-0006 peek: materialize seasonal shadow showcase into an ephemeral scratch WorldDB
			# so live s.db and s.rng remain bit-identical until an action actually mutates state.
			var scratch_db := WorldDB.new()
			scratch_db.put("places", place.duplicate(true))
			var wm: Dictionary = db.peek_record("world", "w_meta")
			if not wm.is_empty():
				scratch_db.put("world", wm.duplicate(true))
			var scratch_mkt := Market.new(gd, scratch_db, items_fac)
			raw_lots = scratch_mkt.shadow_showcase_lots(eff_pid, int(s.year), int(s.season), game_seed)

	var showcase_rows: Array = []
	for raw_l in raw_lots:
		if not (raw_l is Dictionary):
			continue
		var ld: Dictionary = raw_l as Dictionary
		var it: Dictionary = ld.get("item", {}) as Dictionary if ld.get("item", null) is Dictionary else {}
		if it.is_empty():
			continue
		var row: Dictionary = _base_item_row(s, it, ectx)
		var price_i: int = int(ld.get("price", 0))
		var w_unit: int = Market.item_weight_unit(gd, it)
		row.merge(
			{
				"lot_id": str(ld.get("lot_id", "")),
				"item_id": str(ld.get("item_id", it.get("id", ""))),
				"hub_id": str(ld.get("hub_id", hub_id)),
				"hub_name": str(ld.get("hub_name", hub_name)),
				"contraband_tag": str(ld.get("contraband_tag", "")),
				"contraband_tags": Array(ld.get("contraband_tags", [])).duplicate(),
				"v_appraised": int(ld.get("v_appraised", 0)),
				"markup_mult": float(ld.get("markup_mult", markup_mult)),
				"price": price_i,
				"base_scandal_risk": base_scandal_risk,
				"scandal_risk": scandal_risk,
				"weight_unit": w_unit,
				"can_afford": c.linh_thach >= price_i,
				"fits_cargo": cargo_w + w_unit <= cargo_cap,
			},
			true
		)
		showcase_rows.append(row)

	var fence_rows: Array = []
	var pool_id_out: String = ""
	var pool_avail_out: int = 0
	if access_ok:
		var fence_mkt: Market = mkt
		if not db.has_record(MoneyLedger.TABLE, "m_books"):
			# Pure ADR-0006 guard: MoneyLedger.new(db, c) inside Market.fence_quote() auto-inserts
			# "m_books" when absent. Isolate fence_quote onto an ephemeral scratch WorldDB.
			var f_db := WorldDB.new()
			f_db.put("places", place.duplicate(true))
			if not p_rec.is_empty():
				f_db.put("people", p_rec.duplicate(true))
			var wm_f: Dictionary = db.peek_record("world", "w_meta")
			if not wm_f.is_empty():
				f_db.put("world", wm_f.duplicate(true))
			for raw_sec in db.all("sects"):
				if raw_sec is Dictionary:
					f_db.put("sects", (raw_sec as Dictionary).duplicate(true))
			for raw_reg in db.all("regions"):
				if raw_reg is Dictionary:
					f_db.put("regions", (raw_reg as Dictionary).duplicate(true))
			for raw_mk in db.all(WorldEconomy.TABLE):
				if raw_mk is Dictionary:
					f_db.put(WorldEconomy.TABLE, (raw_mk as Dictionary).duplicate(true))
			for raw_mon in db.all(MoneyLedger.TABLE):
				if raw_mon is Dictionary:
					f_db.put(MoneyLedger.TABLE, (raw_mon as Dictionary).duplicate(true))
			for raw_it in db.items_of(c.id):
				if raw_it is Dictionary:
					f_db.put("items", (raw_it as Dictionary).duplicate(true))
			fence_mkt = Market.new(gd, f_db, items_fac)
		for it in db.items_of(c.id):
			if it.has("destroyed_year") and it.get("destroyed_year", null) != null:
				continue
			var iid: String = str(it.get("id", ""))
			if iid == "":
				continue
			var fq: Dictionary = fence_mkt.fence_quote(c, eff_pid, iid)
			var fq_ok: bool = bool(fq.get("ok", false))
			var fq_reason: String = str(fq.get("reason", ""))
			if not fq_ok and fq_reason != "pool_empty" and fq_reason != "fence_season_cap":
				continue
			if pool_id_out == "" and str(fq.get("pool_id", "")) != "":
				pool_id_out = str(fq.get("pool_id", ""))
				pool_avail_out = int(fq.get("pool_avail", 0))
			var frow: Dictionary = _base_item_row(s, it, ectx)
			var is_forb: bool = str(it.get("sect_owner_id", "")) != ""
			var is_prov_cap: bool = (
				bool(it.get("shelf_origin", false))
				or (str(it.get("kind", "")) == "cong_phap" and bool(it.get("market_bought", false)))
			)
			frow.merge(
				{
					"ok": fq_ok,
					"reason": fq_reason,
					"message": str(fq.get("message", "")),
					"will_split": int(it.get("qty", 1)) > 1,
					"v_appraised": int(fq.get("v_appraised", _MarketAppraisal.v_appraised(gd, it))),
					"fence_buyback_mult": float(fq.get("fence_buyback_mult", fence_mult)),
					"offer_raw": int(fq.get("offer_raw", 0)),
					"capped_offer": int(fq.get("capped_offer", 0)),
					"is_capped": bool(fq.get("is_capped", false)),
					"shortfall": int(fq.get("shortfall", 0)),
					"pool_avail": int(fq.get("pool_avail", 0)),
					"scandal_risk": float(fq.get("scandal_risk", scandal_risk)),
					"is_natal": bool(fq.get("is_natal", false)),
					"is_forbidden": is_forb,
					"is_provenance_capped": is_prov_cap,
					"weight_unit": Market.item_weight_unit(gd, it),
				},
				true
			)
			fence_rows.append(frow)

	return (
		{
			"ok": access_ok,
			"has_shadow_desk": true,
			"access_ok": access_ok,
			"reason": str(acc.get("reason", "")),
			"message": str(acc.get("message", "")),
			"place_id": eff_pid,
			"place_name": str(place.get("name", eff_pid)),
			"continent_id": p_cid,
			"is_here": eff_pid == c.location_id,
			"look_only": s.has_pending_event() or s.has_pending_mercy(),
			"embargo_bypassed": embargo_bypassed,
			"hub_id": hub_id,
			"hub_name": hub_name,
			"hub_name_vi": hub_name_vi,
			"hub_name_en": hub_name_en,
			"hub_name_han": str(hub.get("name_han", bm_loc.get("name_han", ""))),
			"hub_lore": hub_lore,
			"opening_condition": hub_open,
			"patron_sect": str(hub.get("patron_sect", "")),
			"sovereign_sect": str(hub.get("sovereign_sect", "")),
			"markup_mult": markup_mult,
			"fence_buyback_mult": fence_mult,
			"base_scandal_risk": base_scandal_risk,
			"scandal_risk": scandal_risk,
			"contraband_tags": Array(hub.get("contraband_tags", [])).duplicate(),
			"player_stones": c.linh_thach,
			"player_thien_xu_heat": heat,
			"cargo_weight": cargo_w,
			"cargo_capacity": cargo_cap,
			"pool_id": pool_id_out,
			"pool_avail": pool_avail_out,
			"showcase_lots": showcase_rows,
			"fence_candidates": fence_rows,
		}
		. duplicate(true)
	)


## Returns the active [Loc]-compatible localization provider registered via weak reference on [Engine],
## or [param loc] when explicitly injected.
static func active_l10n_provider(loc: Variant = null) -> Object:
	if loc != null and loc is Object and (loc as Object).has_method(&"resolve_data"):
		return loc as Object
	if not Engine.has_meta(&"_game_query_l10n_provider"):
		return null
	var ref_v: Variant = Engine.get_meta(&"_game_query_l10n_provider", null)
	if ref_v is WeakRef:
		var inst: Variant = (ref_v as WeakRef).get_ref()
		if inst != null and inst is Object and (inst as Object).has_method(&"resolve_data"):
			return inst as Object
	return null


static func _resolve_optional_l10n(provider: Object, domain: String, rec_id: String, field: String) -> String:
	if provider == null or rec_id == "" or not provider.has_method(&"resolve_optional_data"):
		return ""
	return str(provider.call(&"resolve_optional_data", domain, rec_id, field)).strip_edges()


## Single shared Black Market (`economy.json["black_markets"]["hubs"]`) index keyed by `continent_id`,
## localized through Tier-2 `l10n/{en,vi}/economy.json` (`black_market.<id>`) via [method Loc.resolve_optional_data].
static func black_markets_index(gd: GameData, provider: Object = null) -> Dictionary:
	var out := {}
	if gd == null:
		return out
	var econ: Dictionary = gd.file("economy")
	var bm_v: Variant = econ.get("black_markets", null)
	if not (bm_v is Dictionary):
		return out
	var prov: Object = provider if provider != null else active_l10n_provider(null)
	for raw_h in Array((bm_v as Dictionary).get("hubs", [])):
		if not (raw_h is Dictionary):
			continue
		var h: Dictionary = raw_h as Dictionary
		var pid: int = int(h.get("place_id", -1))
		if pid < 0:
			continue
		var hid: String = str(h.get("id", "")).strip_edges()
		var rec_key: String = ("black_market." + hid) if hid != "" else ""
		var name_vi: String = str(h.get("name_vi", "")).strip_edges()
		var name_en: String = str(h.get("name_en", "")).strip_edges()
		var lore_vi: String = str(h.get("lore_vi", "")).strip_edges()
		var lore_en: String = str(h.get("lore_en", "")).strip_edges()
		var cond_vi: String = str(h.get("opening_condition_vi", "")).strip_edges()
		var cond_en: String = str(h.get("opening_condition_en", "")).strip_edges()
		var default_name: String = (
			"%s (%s)" % [name_en, name_vi]
			if (name_en != "" and name_vi != "")
			else (name_en if name_en != "" else name_vi)
		)
		var ov_name: String = _resolve_optional_l10n(prov, "economy", rec_key, "name")
		var ov_lore: String = _resolve_optional_l10n(prov, "economy", rec_key, "lore")
		var ov_open: String = _resolve_optional_l10n(prov, "economy", rec_key, "opening")
		out[pid] = {
			"id": hid,
			"place_id": pid,
			"name": ov_name if ov_name != "" else default_name,
			"name_vi": name_vi,
			"name_en": name_en,
			"name_han": str(h.get("name_han", "")),
			"lore": ov_lore if ov_lore != "" else (lore_en if lore_en != "" else lore_vi),
			"lore_vi": lore_vi,
			"lore_en": lore_en,
			"opening_condition": ov_open if ov_open != "" else (cond_en if cond_en != "" else cond_vi),
			"opening_condition_vi": cond_vi,
			"opening_condition_en": cond_en,
			"patron_sect": str(h.get("patron_sect", "")),
			"sovereign_sect": str(h.get("sovereign_sect", "")),
			"markup_mult": float(h.get("markup_mult", 1.35)),
			"fence_buyback_mult": float(h.get("fence_buyback_mult", 0.72)),
			"scandal_risk": float(h.get("scandal_risk", 0.15)),
			"contraband_tags": Array(h.get("contraband_tags", [])).duplicate(),
		}
	return out


## Single shared lookup of any Black Market hub at [param continent_id].
static func black_market_by_continent_id(gd: GameData, continent_id: int, provider: Object = null) -> Dictionary:
	if gd == null or continent_id < 0:
		return {}
	var idx: Dictionary = black_markets_index(gd, provider)
	return (idx.get(continent_id, {}) as Dictionary).duplicate(true) if idx.has(continent_id) else {}


## Resolves localized Grand Auction venue display fields (`grand_auction.<place_id>`) from
## Tier-2 `l10n/{en,vi}/economy.json` overlays with clean fallbacks to base `economy.json`.
static func grand_auction_venue_info(venue: Dictionary, provider: Object = null) -> Dictionary:
	var prov: Object = provider if provider != null else active_l10n_provider(null)
	var vpid: int = int(venue.get("place_id", -1))
	var rec_key: String = ("grand_auction.%d" % vpid) if vpid >= 0 else ""
	var name_vi: String = str(venue.get("name_vi", "")).strip_edges()
	var name_en: String = str(venue.get("name_en", "")).strip_edges()
	var theme_vi: String = str(venue.get("theme_vi", "")).strip_edges()
	var theme_en: String = str(venue.get("theme_en", "")).strip_edges()
	var lore_vi: String = str(venue.get("lore_vi", "")).strip_edges()
	var lore_en: String = str(venue.get("lore_en", "")).strip_edges()
	var ov_name: String = _resolve_optional_l10n(prov, "economy", rec_key, "name")
	var ov_theme: String = _resolve_optional_l10n(prov, "economy", rec_key, "theme")
	var ov_lore: String = _resolve_optional_l10n(prov, "economy", rec_key, "lore")
	return {
		"place_id": vpid,
		"name": ov_name if ov_name != "" else (name_en if name_en != "" else name_vi),
		"name_vi": name_vi,
		"name_en": name_en,
		"theme": ov_theme if ov_theme != "" else (theme_en if theme_en != "" else theme_vi),
		"theme_vi": theme_vi,
		"theme_en": theme_en,
		"lore": ov_lore if ov_lore != "" else (lore_en if lore_en != "" else lore_vi),
	}


## Single shared index of canonical continental features (`world_continent.json["features"]`),
## localized through Tier-2 `l10n/{en,vi}/world_continent.json` (`feature.<id>`).
static func continent_features_index(gd: GameData, provider: Object = null) -> Dictionary:
	var by_place := {}
	var by_region := {}
	var all_feats: Array = []
	if gd == null:
		return {"by_place": by_place, "by_region": by_region, "all": all_feats}
	var prov: Object = provider if provider != null else active_l10n_provider(null)
	var wc: Dictionary = gd.file("world_continent")
	for raw_f in Array(wc.get("features", [])):
		if not (raw_f is Dictionary):
			continue
		var f: Dictionary = raw_f as Dictionary
		var fid: String = str(f.get("id", "")).strip_edges()
		var rec_key: String = ("feature." + fid) if fid != "" else ""
		var nm: String = str(f.get("name", ""))
		var gloss: String = str(f.get("gloss", ""))
		var lore: String = str(f.get("lore", ""))
		if prov != null and rec_key != "":
			var ov_nm: String = _resolve_optional_l10n(prov, "world_continent", rec_key, "name")
			if not ov_nm.is_empty():
				nm = ov_nm
			var ov_gl: String = _resolve_optional_l10n(prov, "world_continent", rec_key, "gloss")
			if not ov_gl.is_empty():
				gloss = ov_gl
			var ov_lr: String = _resolve_optional_l10n(prov, "world_continent", rec_key, "lore")
			if not ov_lr.is_empty():
				lore = ov_lr
		var pid_v: Variant = f.get("place_id", null)
		var has_pid: bool = pid_v != null and (pid_v is int or pid_v is float)
		var pid_i: int = int(pid_v) if has_pid else -1
		var reg_i: int = int(f.get("region", -1))
		var entry := {
			"id": fid,
			"kind": str(f.get("kind", "")),
			"name": nm,
			"name_han": str(f.get("name_han", "")),
			"gloss": gloss,
			"lore": lore,
			"region": reg_i,
			"place_id": pid_i if has_pid else null,
			"tile": Array(f.get("tile", [])).duplicate(),
			"holder": str(f.get("holder", "")),
		}
		all_feats.append(entry)
		if has_pid:
			if not by_place.has(pid_i):
				by_place[pid_i] = []
			(by_place[pid_i] as Array).append(entry)
		elif reg_i >= 0:
			if not by_region.has(reg_i):
				by_region[reg_i] = []
			(by_region[reg_i] as Array).append(entry)
	return {"by_place": by_place, "by_region": by_region, "all": all_feats}


static func features_for_place_from_index(idx: Dictionary, place_cid: int, region_cid: int) -> Array:
	var out: Array = []
	var by_place: Dictionary = idx.get("by_place", {}) as Dictionary
	var by_region: Dictionary = idx.get("by_region", {}) as Dictionary
	if place_cid >= 0 and by_place.has(place_cid):
		for f in by_place[place_cid] as Array:
			var fd: Dictionary = (f as Dictionary).duplicate(true)
			fd["scope"] = "place"
			out.append(fd)
	if region_cid >= 0 and by_region.has(region_cid):
		for f in by_region[region_cid] as Array:
			var fd: Dictionary = (f as Dictionary).duplicate(true)
			fd["scope"] = "region"
			out.append(fd)
	return out


static func continent_features_for_place(gd: GameData, db: WorldDB, p: Dictionary, provider: Object = null) -> Array:
	if gd == null or p.is_empty():
		return []
	var place_cid: int = int(p.get("continent_id", -1))
	var reg_cid: int = -1
	var rid_s: String = str(p.get("region_id", ""))
	if db != null and rid_s != "":
		reg_cid = int(db.get_record("regions", rid_s).get("continent_id", -1))
	return features_for_place_from_index(continent_features_index(gd, provider), place_cid, reg_cid)


static func _is_observer_mode_obj(s: Object) -> bool:
	if s == null:
		return false
	if s.get("player") == null:
		return true
	if s.has_method(&"is_observer_mode"):
		return bool(s.call(&"is_observer_mode"))
	return false


## Pure-peek read-only view of one Periodic Auction [param auction_id] (ADR-0006, market.md Rule 10 Ch. 2C).
## Leaves `WorldDB` and `rng` completely untouched; returns a complete deep copy.
## Safe when `s.player == null` (detached Observer Mode).
static func auction_view(s: Object, auction_id: String) -> Dictionary:
	if s == null or s.gd == null or s.db == null or auction_id == "":
		return {}
	var gd: GameData = s.gd
	var db: WorldDB = s.db
	var c: Character = s.player
	var is_obs: bool = _is_observer_mode_obj(s)
	var auc: Dictionary = db.peek_record(_MarketAuctions.TABLE, auction_id)
	if auc.is_empty():
		return {}
	var pid: String = str(auc.get("place_id", ""))
	var place: Dictionary = db.peek_record("places", pid) if pid != "" else {}
	var rev_meta: Dictionary = _auction_specialty_and_screen(gd, auc, place)
	var sealed_scr: bool = bool(rev_meta.sealed_screen)
	var st: String = str(auc.get("status", ""))
	var fire_s: int = int(auc.get("fire_season", 0))
	var s_now: int = s.season_index()
	var watched_set: Dictionary = _watched_auction_set(s, db, c, s_now) if c != null else {}
	var is_watched: bool = bool(auc.get("watched", false)) or watched_set.has(auction_id)
	var acc: Dictionary = (
		s.market.market_access_check(pid, c.sect_id) if (c != null and s.market != null) else {"ok": true}
	)
	var max_consign: int = maxi(1, int(_MarketAuctions.config(gd).get("consign_max_lots", 2)))
	var ectx: Dictionary = _equip_ctx(s) if c != null else {}
	var icon_cache: Dictionary = (
		ectx.icon_cache if not ectx.is_empty() else _QCommon.icon_cache(s)
	)
	var owned_counts: Dictionary = ectx.owned_counts if not ectx.is_empty() else {}
	var items_fac: ItemFactory = s.items if s.items != null else ItemFactory.new(gd)
	var player_rec: Dictionary = c.to_dict() if c != null else {}
	var p_tags_cache: Dictionary = {}
	var p_combat_cache: Dictionary = {}
	var builds_opt: BuildGenerator = s.get("builds") as BuildGenerator
	var lot_rows: Array = []
	var player_consigned: int = 0
	for raw_l in Array(auc.get("lots", [])):
		if not (raw_l is Dictionary):
			continue
		var lot: Dictionary = raw_l as Dictionary
		var iid: String = str(lot.get("item_id", ""))
		var it: Dictionary = db.peek_record("items", iid)
		var cid: String = str(lot.get("consignor_id", ""))
		var lst: String = str(lot.get("status", "pending"))
		if c != null and cid == c.id and lst == "pending":
			player_consigned += 1
		var lot_icon: String = _QCommon.item_icon(it, icon_cache) if not it.is_empty() else ""
		var lot_learned: bool = _is_item_already_learned(c, it) if (c != null and not it.is_empty()) else false
		var lot_card: Dictionary = {}
		if not it.is_empty():
			if c != null:
				var lctx: Dictionary = _market_card_ctx(
					gd, db, items_fac, c, it, ectx.equipped_named_ids, ectx.holders, lot_icon, ectx.art_icon_fn, ectx
				)
				lctx["known"] = lot_learned
				lot_card = ItemCard.build(gd, it, lctx)
			else:
				lot_card = ItemCard.build(gd, it, {"icon": lot_icon, "known": false})
		var v_app_i: int = int(lot.get("v_appraised", _MarketAppraisal.v_appraised(gd, it) if not it.is_empty() else 0))
		var inline_sum: Dictionary = (
			_inline_item_summary(gd, db, c, it, lot_card, ectx)
			if (c != null and not it.is_empty())
			else {"delta_power_pct": 0.0, "set_progress": "", "matched_arts_count": 0}
		)
		var s1_info: Dictionary = (
			_stage1_fit_and_wtp(
				gd, db, player_rec, it, "auction", s_now, cid, v_app_i, builds_opt, p_tags_cache, p_combat_cache
			)
			if (c != null and not it.is_empty())
			else {"stage1_fit": "fodder", "wtp_mult": 0.55}
		)
		var unsold_cnt: int = int(lot.get("unsold_count", it.get("auction_unsold_count", 0)))
		var ret_unsold: bool = bool(lot.get("returning_unsold", false)) or unsold_cnt >= 1
		var ret_note: String = _returning_reserve_note(gd, ret_unsold, unsold_cnt)
		(
			lot_rows
			. append(
				{
					"lot_id": str(lot.get("lot_id", "")),
					"item_id": iid,
					"name": str(it.get("name", iid)),
					"kind": str(it.get("kind", "")),
					"named": str(it.get("named", "")),
					"tech_id": str(it.get("tech_id", "")),
					"template": str(it.get("template", "")),
					"rarity": ItemRarity.of(gd, it) if not it.is_empty() else 1,
					"tier": _market_item_tier(gd, it) if not it.is_empty() else 0,
					"owned_qty": _owned_qty_for(owned_counts, it) if (c != null and not it.is_empty()) else 0,
					"already_learned": lot_learned,
					"text": s.items.describe(it) if (s.items != null and not it.is_empty()) else "",
					"icon": lot_icon,
					"delta_power_pct": float(inline_sum.delta_power_pct),
					"set_progress": str(inline_sum.set_progress),
					"matched_arts_count": int(inline_sum.matched_arts_count),
					"stage1_fit": str(s1_info.stage1_fit),
					"wtp_mult": float(s1_info.wtp_mult),
					"card": lot_card,
					"consignor_id": cid,
					"is_player_consignor": c != null and cid == c.id,
					"source": str(lot.get("source", "")),
					"v_appraised": v_app_i,
					"reserve": int(lot.get("reserve", 0)),
					"returning_unsold": ret_unsold,
					"unsold_count": unsold_cnt,
					"returning_reserve_note": ret_note,
					"listing_fee": int(lot.get("listing_fee", 0)),
					"reserved_listing_fee": int(lot.get("reserved_listing_fee", 0)),
					"hammer": int(lot.get("hammer", 0)),
					"winner_id": str(lot.get("winner_id", "")),
					"status": lst,
					"delivery": str(lot.get("delivery", "")),
				}
			)
		)
	var ls_v: Variant = auc.get("live_state", {})
	var ls_out: Dictionary = (ls_v as Dictionary).duplicate(true) if ls_v is Dictionary else {}
	var spite_bidders: Dictionary = {}
	var spite_count: int = 0
	var last_is_spite: bool = false
	if ls_out.get("log", null) is Array:
		var log_out: Array = []
		for raw_le in Array(ls_out["log"]):
			if raw_le is Dictionary:
				var le: Dictionary = (raw_le as Dictionary).duplicate(true)
				var is_sp: bool = bool(le.get("spite_bid", false))
				le["spite_bid"] = is_sp
				last_is_spite = is_sp
				if is_sp:
					spite_count += 1
					var bid_id: String = str(le.get("bidder_id", ""))
					if bid_id != "":
						spite_bidders[bid_id] = true
				log_out.append(le)
			else:
				log_out.append(raw_le)
		ls_out["log"] = log_out
	var has_feud_rival: bool = false
	if ls_out.get("bidders", null) is Array:
		var bidders_out: Array = []
		for raw_b in Array(ls_out["bidders"]):
			if raw_b is Dictionary:
				var bd: Dictionary = (raw_b as Dictionary).duplicate(true)
				var bnid: String = str(bd.get("npc_id", ""))
				if bnid != "":
					var bnpc: Dictionary = (
						c.to_dict() if (c != null and bnid == c.id) else db.peek_record("people", bnid)
					)
					if not bnpc.is_empty():
						var bsid: String = str(bnpc.get("sect_id", bd.get("sect_id", "")))
						var bsect: Dictionary = db.peek_record("sects", bsid) if bsid != "" else {}
						bd["portrait"] = _QCommon.portrait_fields(gd, bnpc, bsect)
						if str(bd.get("sect_name", "")) == "" and not bsect.is_empty():
							bd["sect_name"] = str(bsect.get("name", ""))
						if str(bd.get("realm_label", "")) == "":
							bd["realm_label"] = gd.realm_label(
								int(bnpc.get("realm_index", 0)), int(bnpc.get("stage", 0))
							)
				var has_feud: bool = bool(bd.get("has_player_feud", false))
				if has_feud:
					has_feud_rival = true
				bd["has_player_feud"] = has_feud
				bd["spite_bid"] = bool(bd.get("spite_bid", false)) or spite_bidders.has(bnid)
				bidders_out.append(bd)
			else:
				bidders_out.append(raw_b)
		ls_out["bidders"] = bidders_out

	var any_spite: bool = last_is_spite or spite_count > 0
	ls_out["sealed_screen"] = sealed_scr
	ls_out["spite_bid"] = any_spite
	ls_out["last_bid_is_spite"] = last_is_spite
	ls_out["spite_bid_count"] = spite_count
	ls_out["has_feud_rival"] = has_feud_rival

	# Jump (+15% / +30%) & Proxy Max pure bid quotes for the active pending lot.
	var p_stones: int = maxi(0, c.linh_thach) if c != null else 0
	var bid_quotes := {
		"min_next_bid": 0,
		"jump_bid_15": 0,
		"jump_bid_30": 0,
		"can_jump_15": false,
		"can_jump_30": false,
		"proxy_max_bid": int(ls_out.get("proxy_max_bid", 0)),
		"proxy_min_bid": 0,
		"proxy_max_affordable": p_stones,
		"proxy_active": false,
		"can_set_proxy": false,
	}
	var raw_lots_arr: Array = Array(auc.get("lots", []))
	var active_lot_idx: int = int(ls_out.get("lot_idx", -1))
	if (
		st == "open"
		and bool(ls_out.get("active", false))
		and active_lot_idx >= 0
		and active_lot_idx < raw_lots_arr.size()
		and raw_lots_arr[active_lot_idx] is Dictionary
	):
		var act_lot: Dictionary = raw_lots_arr[active_lot_idx] as Dictionary
		if str(act_lot.get("status", "pending")) == "pending":
			var cur_bid: int = int(ls_out.get("current_bid", 0))
			var leader_id: String = str(ls_out.get("leader_id", ""))
			var res_amt: int = maxi(1, int(act_lot.get("reserve", 1)))
			var min_next: int = res_amt if leader_id == "" else cur_bid + _MarketAuctions.bid_step(gd, cur_bid)
			var j15: int = _MarketAuctions.compute_jump_bid(gd, cur_bid, res_amt, leader_id, 0.15)
			var j30: int = _MarketAuctions.compute_jump_bid(gd, cur_bid, res_amt, leader_id, 0.30)
			var pmax_cur: int = int(ls_out.get("proxy_max_bid", 0))
			var pmax_aff: int = p_stones
			var can_bid_now: bool = (
				c != null
				and not is_obs
				and not bool(ls_out.get("is_consignor_spectator", false))
				and not bool(ls_out.get("player_passed", false))
				and leader_id != c.id
			)
			bid_quotes = {
				"min_next_bid": min_next,
				"jump_bid_15": j15,
				"jump_bid_30": j30,
				"can_jump_15": can_bid_now and pmax_aff >= j15,
				"can_jump_30": can_bid_now and pmax_aff >= j30,
				"proxy_max_bid": pmax_cur,
				"proxy_min_bid": min_next,
				"proxy_max_affordable": pmax_aff,
				"proxy_active": c != null and pmax_cur > 0 and leader_id == c.id,
				"can_set_proxy": can_bid_now and pmax_aff >= min_next,
			}
	ls_out.merge(bid_quotes, true)

	var is_here_a: bool = c != null and pid == c.location_id
	return (
		{
			"id": auction_id,
			"observer_mode": is_obs,
			"place_id": pid,
			"place_name": str(auc.get("place_name", pid)),
			"place_kind": str(auc.get("place_kind", "")),
			"is_great_seat": bool(auc.get("is_great_seat", false)),
			"specialty_categories": rev_meta.specialty_categories,
			"sealed_screen": sealed_scr,
			"spite_bid": any_spite,
			"bid_quotes": bid_quotes,
			"status": st,
			"announce_season": int(auc.get("announce_season", 0)),
			"fire_season": fire_s,
			"seasons_until_fire": maxi(0, fire_s - s_now),
			"is_here": is_here_a,
			"watched": is_watched,
			"look_only": is_obs or s.has_pending_event() or s.has_pending_mercy(),
			"access": acc,
			"player_stones": p_stones,
			"consign_count": player_consigned,
			"consign_max_lots": max_consign,
			"can_consign":
			(
				not is_obs
				and c != null
				and st == "announced"
				and s_now < fire_s
				and is_here_a
				and bool(acc.get("ok", false))
				and player_consigned < max_consign
			),
			"can_attend": not is_obs and c != null and st == "open" and is_here_a and bool(acc.get("ok", false)),
			"lots": lot_rows,
			"live_state": ls_out,
			"resolved_lots": Array(auc.get("resolved_lots", [])).duplicate(true),
		}
		. duplicate(true)
	)


## Pure-peek read-only view of the player's non-decaying Place Claim Box at [param place_id]
## (`"claim:<place_id>:<player_id>"`; ADR-0006, market.md Rule 10 Ch. 2C, AC-MK-13e).
static func claim_box(s: Object, place_id: String = "") -> Dictionary:
	if s == null or s.player == null or s.gd == null or s.db == null:
		return {}
	var gd: GameData = s.gd
	var db: WorldDB = s.db
	var c: Character = s.player
	var eff_pid: String = place_id if place_id != "" else c.location_id
	var icon_cache: Dictionary = _QCommon.icon_cache(s)
	var rows: Array = []
	var total_wt: int = 0
	for it in _MarketAuctions.claim_box_items(db, eff_pid, c.id):
		var w_u: int = Market.item_weight_unit(gd, it)
		var q: int = maxi(1, int(it.get("qty", 1)))
		total_wt += w_u * q
		(
			rows
			. append(
				{
					"id": str(it.get("id", "")),
					"name": str(it.get("name", it.get("id", ""))),
					"kind": str(it.get("kind", "")),
					"rarity": ItemRarity.of(gd, it),
					"tier": _market_item_tier(gd, it),
					"qty": q,
					"weight_unit": w_u,
					"text": s.items.describe(it) if s.items != null else "",
					"icon": _QCommon.item_icon(it, icon_cache),
					"item": it.duplicate(true),
				}
			)
		)
	return (
		{
			"place_id": eff_pid,
			"place_name": str(db.get_record("places", eff_pid).get("name", eff_pid)),
			"is_here": eff_pid == c.location_id,
			"look_only": s.has_pending_event() or s.has_pending_mercy(),
			"count": rows.size(),
			"total_weight": total_wt,
			"cargo_weight": Market.cargo_weight(gd, db, c.id),
			"cargo_capacity": Market.cargo_capacity(gd, db, c.id),
			"items": rows,
		}
		. duplicate(true)
	)


## Pure-peek read-only Tier-2 Direct NPC Barter view for [param npc_id] (ADR-0006, market.md
## Rule 10 Ch. 2B, AC-MK-13b). Lists the NPC's unequipped Tier-2 surplus (strictly omitting
## equipped gear per `#30` Rule 9) and the player's Tier-2 inventory with outbound/provenance metadata.
## Leaves `s.to_dict()` and `s.rng` bit-identical; returns a complete deep copy (`duplicate(true)`).
static func barter_view(s: Object, npc_id: String) -> Dictionary:
	if s == null or s.player == null or s.gd == null or s.db == null or npc_id == "":
		return {}
	var gd: GameData = s.gd
	var db: WorldDB = s.db
	var c: Character = s.player
	var npc: Dictionary = db.peek_record("people", npc_id)
	if npc.is_empty():
		return {"ok": false, "reason": "not_found", "npc_id": npc_id}

	var offer: Dictionary = _MarketBarter.npc_barter_items(gd, db, npc)
	var held_traits: Array = NpcTraits.held(npc)
	var auc_lock_s: int = int(_MarketAppraisal.config(gd).get("auction_resale_lock_seasons", 4))
	var s_abs: int = s.season_index()
	var items_fac: ItemFactory = s.items if s.items != null else ItemFactory.new(gd)
	var mkt: Market = s.market if s.market != null else Market.new(gd, db, items_fac)
	var ectx: Dictionary = _equip_ctx(s)
	var icon_cache: Dictionary = ectx.icon_cache
	var builds_opt: BuildGenerator = s.get("builds") as BuildGenerator
	var npc_build_sig_s: String = _MarketEval.npc_build_sig(gd, db, npc)
	var npc_tags_cache: Dictionary = {}
	var npc_combat_cache: Dictionary = {}
	var player_rec: Dictionary = c.to_dict()
	var p_tags_cache: Dictionary = {}
	var p_combat_cache: Dictionary = {}
	var cached_barter_items: Dictionary = {}
	var cache_prefix: String = "%d|%s|%s" % [int(s.get("state_revision")), npc_id, npc_build_sig_s]
	var rc_v: Variant = s.get("_read_cache")
	if rc_v is Dictionary:
		var be_v: Variant = (rc_v as Dictionary).get("barter_eval", null)
		if be_v is Dictionary and int((be_v as Dictionary).get("rev", -1)) == int(s.get("state_revision")):
			var it_c: Variant = (be_v as Dictionary).get("items", null)
			if it_c is Dictionary:
				cached_barter_items = it_c as Dictionary

	var player_rows: Array = []
	for it in db.items_of(c.id):
		if (
			(it.has("destroyed_year") and it.get("destroyed_year", null) != null)
			or not _MarketAppraisal.is_non_fungible(gd, it)
		):
			continue
		var iid: String = str(it.get("id", ""))
		var vchk: Dictionary = mkt.validate_outbound_item(c, c.location_id, iid, false)
		var is_forb_here: bool = mkt.is_forbidden_manual_here(it, c.location_id)
		var banned: bool = Market.is_npc_trade_banned(it)
		var out_reason: String = str(vchk.get("reason", ""))
		if out_reason == "":
			out_reason = "npc_trade_banned" if banned else ("forbidden_sect_manual" if is_forb_here else "")
		var lock_rem: int = (
			maxi(0, auc_lock_s - (s_abs - int(it.get("auction_bought_s", 0)))) if it.has("auction_bought_s") else 0
		)
		var p_icon: String = _QCommon.item_icon(it, icon_cache)
		var p_card_ctx: Dictionary = _market_card_ctx(
			gd, db, items_fac, c, it, ectx.equipped_named_ids, ectx.holders, p_icon, ectx.art_icon_fn, ectx
		)
		p_card_ctx["known"] = _is_item_already_learned(c, it)
		if c.equipped.has(iid):
			p_card_ctx["equipped"] = true
			p_card_ctx.erase("compare_against")
			p_card_ctx.erase("compare_slot")
		var p_card: Dictionary = ItemCard.build(gd, it, p_card_ctx)
		var p_inline: Dictionary = _inline_item_summary(gd, db, c, it, p_card, ectx)
		var v_app_p: int = _MarketAppraisal.v_appraised(gd, it)
		var cached_ev: Dictionary = (
			cached_barter_items.get("%s|%s" % [cache_prefix, iid], {}) as Dictionary
			if cached_barter_items.get("%s|%s" % [cache_prefix, iid], null) is Dictionary
			else {}
		)
		var p_s1: Dictionary = _stage1_fit_and_wtp(
			gd, db, npc, it, "barter", s_abs, c.id, v_app_p, builds_opt, npc_tags_cache, npc_combat_cache, cached_ev
		)
		(
			player_rows
			. append(
				{
					"id": iid,
					"name": str(it.get("name", iid)),
					"kind": str(it.get("kind", "")),
					"rarity": ItemRarity.of(gd, it),
					"tier": _market_item_tier(gd, it),
					"grade_rank": int(it.get("grade", 0)),
					"qty": maxi(1, int(it.get("qty", 1))),
					"will_split": int(it.get("qty", 1)) > 1,
					"v_appraised": v_app_p,
					"delta_power_pct": float(p_inline.delta_power_pct),
					"set_progress": str(p_inline.set_progress),
					"matched_arts_count": int(p_inline.matched_arts_count),
					"stage1_fit": str(p_s1.stage1_fit),
					"wtp_mult": float(p_s1.wtp_mult),
					"outbound_ok": bool(vchk.get("ok", false)) and not banned and not is_forb_here,
					"outbound_reason": out_reason,
					"outbound_message": str(vchk.get("message", "")),
					"is_natal": bool(vchk.get("is_natal", false)),
					"natal_seasons": int(vchk.get("natal_seasons", 0)),
					"is_forbidden_outside": str(it.get("sect_owner_id", "")) != "" and not is_forb_here,
					"is_max_uses_pill": _MarketAppraisal.is_permanent_max_uses_pill(gd, it),
					"shelf_origin": bool(it.get("shelf_origin", false)),
					"market_bought": bool(it.get("market_bought", false)),
					"auction_lock_remaining": lock_rem,
					"weight_unit": Market.item_weight_unit(gd, it),
					"icon": p_icon,
					"card": p_card,
					"item": it.duplicate(true),
				}
			)
		)

	var attach_npc_cards := func(raw_list: Array) -> Array:
		var out_list: Array = []
		for raw_entry in raw_list:
			if not (raw_entry is Dictionary):
				continue
			var entry: Dictionary = (raw_entry as Dictionary).duplicate(true)
			var raw_it: Variant = entry.get("item", null)
			var it_dict: Dictionary = raw_it as Dictionary if (raw_it is Dictionary and not (raw_it as Dictionary).is_empty()) else {}
			if it_dict.is_empty():
				var eid: String = str(entry.get("id", ""))
				if eid != "":
					it_dict = db.peek_record("items", eid)
			if not it_dict.is_empty():
				var e_icon: String = str(entry.get("icon", ""))
				if e_icon == "":
					e_icon = _QCommon.item_icon(it_dict, icon_cache)
					entry["icon"] = e_icon
				var n_ctx: Dictionary = _market_card_ctx(
					gd, db, items_fac, c, it_dict, ectx.equipped_named_ids, ectx.holders, e_icon, ectx.art_icon_fn, ectx
				)
				n_ctx["known"] = _is_item_already_learned(c, it_dict)
				var n_card: Dictionary = ItemCard.build(gd, it_dict, n_ctx)
				var n_inline: Dictionary = _inline_item_summary(gd, db, c, it_dict, n_card, ectx)
				var n_s1: Dictionary = _stage1_fit_and_wtp(
					gd,
					db,
					player_rec,
					it_dict,
					"barter",
					s_abs,
					npc_id,
					int(entry.get("v_appraised", _MarketAppraisal.v_appraised(gd, it_dict))),
					builds_opt,
					p_tags_cache,
					p_combat_cache
				)
				entry["delta_power_pct"] = float(n_inline.delta_power_pct)
				entry["set_progress"] = str(n_inline.set_progress)
				entry["matched_arts_count"] = int(n_inline.matched_arts_count)
				entry["stage1_fit"] = str(n_s1.stage1_fit)
				entry["wtp_mult"] = snappedf(float(entry.get("ask_mult", 1.25)), 0.001)
				entry["card"] = n_card
			else:
				entry["delta_power_pct"] = 0.0
				entry["set_progress"] = ""
				entry["matched_arts_count"] = 0
				entry["stage1_fit"] = "fodder"
				entry["wtp_mult"] = snappedf(float(entry.get("ask_mult", 1.25)), 0.001)
			out_list.append(entry)
		return out_list

	var nsid: String = str(npc.get("sect_id", ""))
	var nsect: Dictionary = db.peek_record("sects", nsid) if nsid != "" else {}
	return (
		{
			"ok": true,
			"npc_id": npc_id,
			"npc_name": str(npc.get("name", npc_id)),
			"npc_alive": bool(npc.get("alive", false)),
			"portrait": _QCommon.portrait_fields(gd, npc, nsect),
			"is_here": str(npc.get("location_id", "")) == c.location_id,
			"attitude": int(offer.get("attitude", 0)),
			"band": str(offer.get("band", "neutral")),
			"can_barter_non_unique": bool(offer.get("can_barter_non_unique", false)),
			"can_barter_unique": bool(offer.get("can_barter_unique", false)),
			"cash_max": int(offer.get("cash_max", 0)),
			"is_collector": held_traits.has("collector"),
			"is_refiner": held_traits.has("refiner"),
			"npc_build_sig": npc_build_sig_s,
			"look_only": s.has_pending_event() or s.has_pending_mercy(),
			"player_stones": c.linh_thach,
			"cargo_weight": Market.cargo_weight(gd, db, c.id),
			"cargo_capacity": Market.cargo_capacity(gd, db, c.id),
			"rule9_equipped_excluded": true,
			"npc_items": attach_npc_cards.call(Array(offer.get("offered", []))),
			"npc_locked": attach_npc_cards.call(Array(offer.get("locked", []))),
			"player_items": player_rows,
		}
		. duplicate(true)
	)


## Pure-peek off-thread-safe Tier-2 Direct NPC Barter appraisal (`ADR-0006`, `AC-MK-13a`).
## Evaluates [param player_ids] and [param npc_ids] via `MarketEval` (running Stage-2A mirror duels
## on immutable clones or Stage-2B domain dispatch) with structured `Breakdown.to_dict()` payloads.
## Memoizes strictly inside non-serialized `s._read_cache` keyed by `(state_revision, npc_id, item_id, build_sig)`
## (never in a `static var`, never serialized in `s.to_dict()`), leaving `s.to_dict()` and `s.rng`
## bit-identical before and after every call. Safe to run off the main thread via `BackgroundCall`
## under `ADR-0006`'s one-job guard.
static func appraise_barter(s: Object, npc_id: String, player_ids: Array, npc_ids: Array) -> Dictionary:
	if s == null or s.player == null or s.gd == null or s.db == null:
		return {"ok": false, "valid": false, "reason": "invalid_session", "from_cache": false}
	var build_sig: String = _MarketEval.npc_build_sig(s.gd, s.db, s.db.peek_record("people", npc_id))
	var cache_v: Variant = s._read_cache.get("barter_eval", null)
	var cache: Dictionary
	if cache_v is Dictionary and int((cache_v as Dictionary).get("rev", -1)) == s.state_revision:
		cache = cache_v as Dictionary
	else:
		cache = {"rev": s.state_revision, "items": {}, "proposals": {}}
		s.cache_put("barter_eval", cache)

	var prop_key: String = (
		"%d|%s|%s|%s|%s" % [s.state_revision, npc_id, build_sig, _sorted_csv(player_ids), _sorted_csv(npc_ids)]
	)
	var proposals: Dictionary = cache["proposals"] as Dictionary
	if proposals.has(prop_key):
		var hit: Dictionary = (proposals[prop_key] as Dictionary).duplicate(true)
		hit["from_cache"] = true
		hit["cache_hits"] = maxi(1, int(hit.get("cache_hits", 0)))
		hit["mirror_fights_run"] = 0
		return hit

	var res: Dictionary = _MarketBarter.appraise_barter(
		s.gd,
		s.db,
		s.player,
		npc_id,
		player_ids,
		npc_ids,
		s.season_index(),
		s.seed_value,
		s.builds,
		cache["items"] as Dictionary,
		"%d|%s|%s" % [s.state_revision, npc_id, build_sig]
	)
	res["from_cache"] = false
	proposals[prop_key] = res.duplicate(true)
	return res.duplicate(true)


static func _sorted_csv(ids: Array) -> String:
	var arr: Array[String] = []
	for id in ids:
		arr.append(str(id))
	arr.sort()
	return ",".join(arr)


static func _pawn_breakdown_from_quote(gd: GameData, item: Dictionary, q: Dictionary) -> Breakdown:
	var is_pb: bool = bool(item.get("is_phu_bao", false))
	var b := Breakdown.new("Phù Bảo collector offer" if is_pb else "Pavilion Pawn offer")
	var v_app: int = int(q.get("v_appraised", 0))
	if v_app <= 0:
		b.base("Unavailable", 0.0)
		return b
	if is_pb:
		b.base("Charge-prorated value", float(v_app))
		b.mul("Collector ratio", float(gd.file(WorldEconomy.FILE).get("shop", {}).get("phu_bao_collector_ratio", 0.6)))
		var sl: float = float(q.get("slip_eff", 1.0))
		if sl < 1.0 - 1e-9:
			b.mul("Tier-4 talisman slippage (read-only)", sl)
	else:
		var app_cfg: Dictionary = _MarketAppraisal.config(gd)
		b.base("Appraised value (V_appraised)", float(v_app))
		b.mul("Pavilion Pawn rate", float(app_cfg.get("pawn_rate", 0.55)))
		if (
			bool(q.get("is_forbidden_outside", false))
			and not bool(item.get("shelf_origin", false))
			and not bool(item.get("market_bought", false))
		):
			b.mul("Outside-territory black-market bonus", float(app_cfg.get("pawn_forbidden_mult", 1.5)))
	var offer_raw: int = int(q.get("offer_raw", 0))
	if absf(float(offer_raw) - b.total) > 1e-9:
		b.add("Rounding (floor)", float(offer_raw) - b.total)
	if bool(q.get("is_capped", false)):
		b.clamp_to(
			-INF,
			float(int(q.get("capped_offer", 0))),
			"Pool liquidity cap" if is_pb else "Seasonal Pawn / pool liquidity cap",
			"ceil"
		)
	return b


static func _market_card_ctx(
	gd: GameData,
	db: WorldDB,
	items: ItemFactory,
	c: Character,
	it: Dictionary,
	equipped_named_ids: Array,
	holders: Dictionary,
	icon_path: String,
	art_icon_fn: Variant = null,
	ectx: Dictionary = {}
) -> Dictionary:
	var card_ctx: Dictionary = {
		"linh_can": c.linh_can,
		"equipped_named_ids": equipped_named_ids,
		"value": items.value_of(it),
		"icon": icon_path,
		"art_icon_fn": art_icon_fn if art_icon_fn is Callable else Callable(_QCommon, "art_icon"),
	}
	if ectx.get("active_art_tags", null) is Array:
		card_ctx["active_art_tags"] = ectx["active_art_tags"]
	if str(it.get("kind", "")) == "artifact":
		var check_slots: Array = EquipSlots.base_slot_names(gd).duplicate()
		check_slots.append(EquipSlots.EXTRA)
		var it_id: String = str(it.get("id", ""))
		for slot in check_slots:
			var sl_s: String = str(slot)
			if EquipSlots.fits(gd, it, sl_s) and holders.has(sl_s) and not Array(holders[sl_s]).is_empty():
				var cmp_id: String = ""
				for raw_hid in Array(holders[sl_s]):
					var hid_s: String = str(raw_hid)
					if hid_s != "" and hid_s != it_id:
						cmp_id = hid_s
						break
				if cmp_id == "":
					continue
				var cmp_rec: Dictionary = db.peek_record("items", cmp_id)
				if not cmp_rec.is_empty():
					card_ctx["compare_against"] = cmp_rec
					card_ctx["compare_slot"] = sl_s
					card_ctx["player"] = c
					card_ctx["db"] = db
					if ectx.has("tree") and ectx["tree"] != null:
						card_ctx["tree"] = ectx["tree"]
					var sh_v: Variant = ectx.get("sheet", ectx.get("sh", null))
					if sh_v != null:
						card_ctx["sheet"] = sh_v
				break
	return card_ctx


static func _market_item_tier(gd: GameData, it: Dictionary) -> int:
	if it.has("tier"):
		return int(it.get("tier", 0))
	match str(it.get("kind", "")):
		"pill":
			var max_r: int = maxi(0, gd.realms().size() - 1) if (gd != null and not gd.realms().is_empty()) else 4
			var rec: Dictionary = gd.recipe(str(it.get("template", "")))
			if not rec.is_empty():
				return clampi(
					(
						int(rec.get("tier", 0))
						if rec.has("tier")
						else CraftEconomy.tier_of(gd, float(rec.get("price", 1))) - 1
					),
					0,
					max_r
				)
		"talisman_pattern":
			return int(it.get("tier_hint", 0))
		"beast_egg":
			return int(it.get("realm_index", 0))
	return 0


static func _market_item_grade_detail(
	gd: GameData, items: ItemFactory, it: Dictionary, text: String, rarity_words: Dictionary = {}
) -> Dictionary:
	var rarity: int = ItemRarity.of(gd, it)
	var rwords: Dictionary = rarity_words if not rarity_words.is_empty() else _RARITY_WORDS
	var rword: String = str(rwords.get(str(rarity), str(rarity)))
	var rb: int = text.find("]")
	match str(it.get("kind", "")):
		"artifact":
			var elem: String = str(it.get("element", ""))
			var g: String = (
				"%s %s%s"
				% [
					str(gd.artifact_grade(int(it.get("grade", 0))).get("name", "")),
					str(gd.artifact_tier(int(it.get("tier", 0))).get("name", "")),
					(", " + gd.element_name(elem)) if elem != "" else ""
				]
			)
			return {
				"grade": g.strip_edges(),
				"detail":
				(
					text.substr(rb + 1).strip_edges()
					if rb >= 0
					else ("ATK %.0f DEF %.0f" % [float(it.get("attack", 0.0)), float(it.get("defense", 0.0))])
				)
			}
		"cong_phap":
			return {
				"grade": ("%s %s" % [str(it.get("tier_name", "")), str(it.get("tech_kind", ""))]).strip_edges(),
				"detail": text.substr(rb + 1).strip_edges() if rb >= 0 else ("%d layers" % int(it.get("layers", 0)))
			}
		"diagram_manual":
			var drec: Dictionary = Diagrams.record_of(gd, str(it.get("diagram_id", "")))
			return {
				"grade": "Grade %d" % int(drec.get("grade", it.get("grade", 0))), "detail": str(drec.get("idea", ""))
			}
		"pill":
			return {
				"grade": "phẩm %d" % int(it.get("quality", 0)),
				"detail": str(gd.recipe(str(it.get("template", ""))).get("desc", ""))
			}
		"herb":
			return {
				"grade": gd.element_name(str(it.get("element", ""))),
				"detail": "%.1f năm, E %.2f" % [float(it.get("age", 0.0)), items.herb_equivalents(it)]
			}
		"treasure":
			return {"grade": rword, "detail": str(gd.treasure(str(it.get("template", ""))).get("desc", ""))}
		"talisman":
			return {"grade": rword, "detail": str(Talismans.def_of(gd, str(it.get("template", ""))).get("desc", ""))}
		"material":
			var elem: String = str(it.get("element", ""))
			return {"grade": gd.element_name(elem) if elem != "" else rword, "detail": "x%d" % int(it.get("qty", 1))}
	return {"grade": rword, "detail": text}


static func _watched_auction_set(s: Object, db: WorldDB, c: Character, now_s: int = 0) -> Dictionary:
	var out: Dictionary = {}
	var ingest := func(raw: Variant) -> void:
		if raw is Array:
			for v in raw as Array:
				var sid: String = str(v).strip_edges()
				if sid != "":
					out[sid] = true
		elif raw is Dictionary:
			for k in (raw as Dictionary):
				if bool((raw as Dictionary)[k]):
					out[str(k)] = true
	if s != null:
		if s.has_meta(&"watched_auctions"):
			ingest.call(s.get_meta(&"watched_auctions"))
		var sw: Variant = s.get("watched_auctions")
		if sw != null:
			ingest.call(sw)
	if c != null:
		var cw: Variant = c.get("watched_auctions")
		if cw != null:
			ingest.call(cw)
	if db != null:
		ingest.call(_EventStore.get_flag(db, "world", "watched_auctions", now_s, {}))
	return out


static func _pure_travel_seasons(
	gd: GameData, db: WorldDB, c: Character, sh: StatSheet, from_id: String, to_id: String, cache: Dictionary
) -> float:
	if from_id == "" or to_id == "":
		return -1.0
	if from_id == to_id:
		return 0.0
	var key: String = "%s>%s" % [from_id, to_id]
	if cache.has(key):
		return float(cache[key])
	var eta: float = -1.0
	if c != null and from_id == c.location_id:
		var plan: Dictionary = Travel.plan(gd, db, c, sh, to_id, "ground")
		if bool(plan.get("ok", false)):
			eta = float(plan.get("seasons", 0.0))
	if eta < 0.0:
		var f: float = Travel.speed_factor(gd, sh.total("travel_speed_pct") if sh != null else 0.0)
		var tg: TravelGrid = TravelGrid.of(gd)
		var fp: Dictionary = db.peek_record("places", from_id)
		var tp: Dictionary = db.peek_record("places", to_id)
		if tg.errors.is_empty() and fp.has("tile") and tp.has("tile"):
			var trip: Dictionary = tg.trip(
				Vector2i(int(fp.tile[0]), int(fp.tile[1])),
				Vector2i(int(tp.tile[0]), int(tp.tile[1])),
				"ground",
				f
			)
			if not trip.is_empty():
				eta = float(trip.seasons)
		if eta < 0.0:
			var route: Dictionary = Travel.quickest(db, from_id, to_id, f)
			if not route.is_empty():
				eta = float(route.seasons)
	cache[key] = eta
	return eta


## Pure-peek continent-wide calendar of ALL announced & open Periodic / Grand Auctions
## (`Council P0-6`, ADR-0006): venue, region, seasons until open, travel ETA via [method Travel.plan],
## `watched` state, and featured lot names. In detached Observer Mode (`s.player == null`), also
## surfaces recent settled continental auctions and sets `observer_mode: true`.
## Zero mutation to WorldDB, Character, or RNG.
static func continental_auctions_view(s: Object, loc: Variant = null) -> Dictionary:
	if s == null or s.gd == null or s.db == null:
		return {
			"ok": false,
			"observer_mode": false,
			"season": 0,
			"total": 0,
			"open_count": 0,
			"announced_count": 0,
			"settled_count": 0,
			"auctions": [],
		}
	var gd: GameData = s.gd
	var db: WorldDB = s.db
	var c: Character = s.player
	var is_obs: bool = _is_observer_mode_obj(s)
	var sh: StatSheet = _session_sheet(s) if c != null else null
	var s_now: int = s.season_index()
	var watched_set: Dictionary = _watched_auction_set(s, db, c, s_now) if c != null else {}
	var provider: Object = active_l10n_provider(loc)
	var econ_cfg: Dictionary = gd.file(WorldEconomy.FILE)
	var ga_venues_by_cid: Dictionary = {}
	var ga_cfg: Variant = econ_cfg.get("grand_auctions", null)
	if ga_cfg is Dictionary:
		for raw_v in Array((ga_cfg as Dictionary).get("venues", [])):
			if raw_v is Dictionary:
				var vcid: int = int((raw_v as Dictionary).get("place_id", -1))
				if vcid >= 0:
					ga_venues_by_cid[vcid] = raw_v as Dictionary
	var eta_cache: Dictionary = {}
	var rows: Array = []
	var open_n: int = 0
	var ann_n: int = 0
	var settled_n: int = 0
	for raw_a in db.all(_MarketAuctions.TABLE):
		if not (raw_a is Dictionary):
			continue
		var a: Dictionary = raw_a as Dictionary
		var ast: String = str(a.get("status", ""))
		var fire_s: int = int(a.get("fire_season", 0))
		var is_recent_settled: bool = (
			is_obs
			and (ast == "settled" or ast == "closed")
			and absi(s_now - int(a.get("settled_season", fire_s))) <= 12
		)
		if ast != "announced" and ast != "open" and not is_recent_settled:
			continue
		if ast == "open":
			open_n += 1
		elif ast == "announced":
			ann_n += 1
		else:
			settled_n += 1
		var aid: String = str(a.get("id", ""))
		var pid: String = str(a.get("place_id", ""))
		var place: Dictionary = db.peek_record("places", pid) if pid != "" else {}
		var rid: String = str(place.get("region_id", ""))
		var reg: Dictionary = db.peek_record("regions", rid) if rid != "" else {}
		var pcid: int = int(place.get("continent_id", -1))
		var place_name: String = str(a.get("place_name", place.get("name", pid)))
		var venue_name: String = place_name
		var venue_theme: String = ""
		if ga_venues_by_cid.has(pcid):
			var vi: Dictionary = grand_auction_venue_info(ga_venues_by_cid[pcid] as Dictionary, provider)
			if str(vi.get("name", "")) != "":
				venue_name = str(vi.name)
			venue_theme = str(vi.get("theme", ""))
		var until_open: int = 0 if ast != "announced" else maxi(0, fire_s - s_now)
		var travel_s: float = -1.0
		var reachable: bool = false
		var is_here: bool = false
		var arrival_seasons: int = -1
		var can_arrive: bool = false
		var travel_feasible: bool = false
		var seasons_remaining: int = (
			(1 if s_now <= fire_s else 0) if ast == "open" else (until_open if ast == "announced" else 0)
		)
		var window_ok: bool = ast == "open" or ast == "announced"
		var acc: Dictionary = {"ok": true}
		var admission_ok: bool = true
		var admission_blocker: String = ""
		if c != null:
			travel_s = _pure_travel_seasons(gd, db, c, sh, c.location_id, pid, eta_cache)
			reachable = travel_s >= 0.0
			is_here = pid == c.location_id
			var used_t: float = clampf(float(s.season_time_used), 0.0, 1.0)
			arrival_seasons = (
				0
				if is_here
				else (
					int(Travel.split(used_t + maxf(0.0, travel_s)).seasons)
					if reachable
					else -1
				)
			)
			can_arrive = is_here or (reachable and ast == "announced" and arrival_seasons <= until_open)
			travel_feasible = is_here or reachable
			window_ok = (
				((s_now <= fire_s) and (is_here or (reachable and (s_now + arrival_seasons) <= fire_s)))
				if ast == "open"
				else (is_here or (reachable and arrival_seasons <= until_open))
			)
			acc = s.market.market_access_check(pid, c.sect_id) if (s.market != null and pid != "") else {"ok": true}
			if not bool(acc.get("ok", true)):
				admission_ok = false
				admission_blocker = str(acc.get("reason", "market_closed"))
			else:
				var host_sid: String = str(a.get("holder_sect_id", place.get("holder", place.get("sect_id", ""))))
				var min_st: float = float(a.get("min_standing", -1000.0)) if a.has("min_standing") else -1000.0
				var host_chk: Dictionary = _check_host_sect_admission(db, c, host_sid, min_st)
				if not bool(host_chk.ok):
					admission_ok = false
					admission_blocker = str(host_chk.blocker)
		var rev_meta: Dictionary = _auction_specialty_and_screen(gd, a, place)
		var raw_lots: Array = Array(a.get("lots", []))
		var lot_entries: Array = []
		for raw_l in raw_lots:
			if not (raw_l is Dictionary):
				continue
			var ld: Dictionary = raw_l as Dictionary
			var iid: String = str(ld.get("item_id", ""))
			var it: Dictionary = db.peek_record("items", iid) if iid != "" else {}
			var lname: String = str(it.get("name", ld.get("name", iid)))
			var v_app: int = int(ld.get("v_appraised", _MarketAppraisal.v_appraised(gd, it) if not it.is_empty() else 0))
			var unsold_cnt: int = int(ld.get("unsold_count", it.get("auction_unsold_count", 0)))
			var ret_unsold: bool = bool(ld.get("returning_unsold", false)) or unsold_cnt >= 1
			lot_entries.append(
				{
					"lot_id": str(ld.get("lot_id", "")),
					"item_id": iid,
					"name": lname,
					"kind": str(it.get("kind", "")),
					"rarity": ItemRarity.of(gd, it) if not it.is_empty() else 1,
					"v_appraised": v_app,
					"reserve": int(ld.get("reserve", 0)),
					"hammer": int(ld.get("hammer", 0)),
					"returning_unsold": ret_unsold,
					"returning_reserve_note": _returning_reserve_note(gd, ret_unsold, unsold_cnt),
				}
			)
		lot_entries.sort_custom(
			func(x: Dictionary, y: Dictionary) -> bool:
				if int(x.v_appraised) != int(y.v_appraised):
					return int(x.v_appraised) > int(y.v_appraised)
				return str(x.lot_id) < str(y.lot_id)
		)
		var featured_lots: Array = lot_entries.slice(0, mini(4, lot_entries.size()))
		var featured_names: Array[String] = []
		for fl in featured_lots:
			featured_names.append(str((fl as Dictionary).get("name", "")))
		var resolved_lots_copy: Array = Array(a.get("resolved_lots", [])).duplicate(true)
		var is_watched: bool = (bool(a.get("watched", false)) or watched_set.has(aid)) if c != null else false
		rows.append(
			{
				"id": aid,
				"observer_mode": is_obs,
				"place_id": pid,
				"place_name": place_name,
				"venue": venue_name,
				"venue_theme": venue_theme,
				"place_kind": str(a.get("place_kind", place.get("kind", ""))),
				"continent_id": pcid,
				"region_id": rid,
				"region_name": str(reg.get("name", rid)),
				"is_great_seat": bool(a.get("is_great_seat", false)),
				"is_grand_auction": bool(a.get("evergreen_grand_auction", false)) or ga_venues_by_cid.has(pcid),
				"specialty_categories": rev_meta.specialty_categories,
				"sealed_screen": bool(rev_meta.sealed_screen),
				"status": ast,
				"announce_season": int(a.get("announce_season", 0)),
				"fire_season": fire_s,
				"seasons_until_open": until_open,
				"seasons_until_fire": until_open,
				"seasons_remaining": seasons_remaining,
				"travel_seasons": snappedf(travel_s, 0.01) if reachable else -1.0,
				"arrival_seasons": arrival_seasons,
				"travel_reachable": reachable,
				"travel_feasible": travel_feasible,
				"admission_ok": admission_ok,
				"admission_blocker": admission_blocker,
				"window_ok": window_ok,
				"can_arrive_in_time": can_arrive,
				"is_here": is_here,
				"access": acc,
				"watched": is_watched,
				"lot_count": raw_lots.size(),
				"featured_lot_names": featured_names,
				"featured_lots": featured_lots,
				"resolved_lots": resolved_lots_copy,
				"can_consign": (
					not is_obs
					and c != null
					and ast == "announced"
					and s_now < fire_s
					and is_here
					and bool(acc.get("ok", false))
					and admission_ok
				),
				"can_attend": (
					not is_obs
					and c != null
					and ast == "open"
					and is_here
					and bool(acc.get("ok", false))
					and admission_ok
				),
			}
		)
	rows.sort_custom(
		func(x: Dictionary, y: Dictionary) -> bool:
			var xst: String = str(x.status)
			var yst: String = str(y.status)
			var xrank: int = 0 if xst == "open" else (1 if xst == "announced" else 2)
			var yrank: int = 0 if yst == "open" else (1 if yst == "announced" else 2)
			if xrank != yrank:
				return xrank < yrank
			if xrank == 2:
				if int(x.fire_season) != int(y.fire_season):
					return int(x.fire_season) > int(y.fire_season)
			elif int(x.seasons_until_open) != int(y.seasons_until_open):
				return int(x.seasons_until_open) < int(y.seasons_until_open)
			var xr: bool = bool(x.travel_reachable)
			var yr: bool = bool(y.travel_reachable)
			if xr != yr:
				return xr
			if xr and not is_equal_approx(float(x.travel_seasons), float(y.travel_seasons)):
				return float(x.travel_seasons) < float(y.travel_seasons)
			return str(x.id) < str(y.id)
	)
	return (
		{
			"ok": true,
			"observer_mode": is_obs,
			"season": s_now,
			"total": rows.size(),
			"open_count": open_n,
			"announced_count": ann_n,
			"settled_count": settled_n,
			"auctions": rows,
			"evergreen_tournament": evergreen_tournament_view(s),
		}
		. duplicate(true)
	)


## Pure-peek 3-indicator feasibility projection for the active Evergreen Great Sect Tournament
## (`Codex P2-09`, ADR-0006): independently evaluates `travel_feasible` + `travel_seasons`,
## `admission_ok` + `admission_blocker` (host hostility, expelled, fallen host, standing), and
## `window_ok` + `seasons_remaining` (whether the challenge window expires before arrival).
## Safe when `s.player == null` (detached Observer Mode).
static func evergreen_tournament_view(s: Object) -> Dictionary:
	var is_obs: bool = _is_observer_mode_obj(s)
	var empty := {
		"ok": false,
		"observer_mode": is_obs,
		"has_tournament": false,
		"place_id": "",
		"place_name": "",
		"host_sect_id": "",
		"host_sect_name": "",
		"incumbent_id": "",
		"incumbent_name": "",
		"is_here": false,
		"travel_feasible": false,
		"travel_seasons": -1.0,
		"arrival_seasons": -1,
		"admission_ok": false,
		"admission_blocker": "no_open_tournament",
		"window_ok": false,
		"seasons_remaining": 0,
		"can_enter": false,
		"reason": "no_open_tournament",
		"tournament": {},
	}
	if s == null or s.gd == null or s.db == null:
		return empty
	var gd: GameData = s.gd
	var db: WorldDB = s.db
	var c: Character = s.player
	var s_now: int = s.season_index()
	var chk: Dictionary = EvergreenWorldCycles.can_enter_tournament(db, c, s_now)
	var trn: Dictionary = chk.get("tournament", {}) as Dictionary if chk.get("tournament", null) is Dictionary else {}
	if trn.is_empty():
		return empty
	var pid: String = str(chk.get("place_id", trn.get("place_id", "")))
	var host_sid: String = str(chk.get("host_sect_id", trn.get("host_sect_id", "")))
	var place: Dictionary = db.peek_record("places", pid) if pid != "" else {}
	var host_sect: Dictionary = db.peek_record("sects", host_sid) if host_sid != "" else {}
	var seasons_remaining: int = maxi(0, int(chk.get("seasons_left", 0)))
	var trn_open: bool = str(trn.get("status", "")) == "announced" and not bool(trn.get("player_challenged", false))
	var is_here: bool = false
	var travel_s: float = -1.0
	var travel_feasible: bool = false
	var arrival_seasons: int = -1
	var window_ok: bool = trn_open and seasons_remaining > 0
	var admission_ok: bool = true
	var admission_blocker: String = ""
	if c != null:
		is_here = pid == "" or c.location_id == pid
		var sh: StatSheet = _session_sheet(s)
		var eta_cache: Dictionary = {}
		travel_s = 0.0 if is_here else _pure_travel_seasons(gd, db, c, sh, c.location_id, pid, eta_cache)
		travel_feasible = is_here or travel_s >= 0.0
		var used_t: float = clampf(float(s.season_time_used), 0.0, 1.0)
		arrival_seasons = (
			0
			if is_here
			else (
				int(Travel.split(used_t + maxf(0.0, travel_s)).seasons)
				if travel_feasible
				else -1
			)
		)
		window_ok = (
			trn_open
			and seasons_remaining > 0
			and (is_here or (travel_feasible and arrival_seasons < seasons_remaining))
		)
		if not c.alive:
			admission_ok = false
			admission_blocker = "player_unavailable"
		elif str(chk.get("incumbent_id", "")) == "":
			admission_ok = false
			admission_blocker = "no_incumbent"
		elif host_sid != "":
			var min_st: float = float(trn.get("min_standing", -1000.0)) if trn.has("min_standing") else -1000.0
			var host_chk: Dictionary = _check_host_sect_admission(db, c, host_sid, min_st)
			if not bool(host_chk.ok):
				admission_ok = false
				admission_blocker = str(host_chk.blocker)
	return (
		{
			"ok": true,
			"observer_mode": is_obs,
			"has_tournament": true,
			"place_id": pid,
			"place_name": str(place.get("name", pid)),
			"host_sect_id": host_sid,
			"host_sect_name": str(host_sect.get("name", host_sid)),
			"incumbent_id": str(chk.get("incumbent_id", "")),
			"incumbent_name": str(chk.get("incumbent_name", "")),
			"is_here": is_here,
			"travel_feasible": travel_feasible,
			"travel_seasons": snappedf(travel_s, 0.01) if travel_feasible else -1.0,
			"arrival_seasons": arrival_seasons,
			"admission_ok": admission_ok,
			"admission_blocker": admission_blocker,
			"window_ok": window_ok,
			"seasons_remaining": seasons_remaining,
			"can_enter": not is_obs and c != null and bool(chk.get("ok", false)),
			"reason": str(chk.get("reason", "")),
			"tournament": trn,
		}
		. duplicate(true)
	)


static func _arb_place_demand(
	econ_cfg: Dictionary, db: WorldDB, m: Dictionary, region_id: String, place_kind: String, cls_k: String
) -> float:
	var w_map: Dictionary = Dictionary(Dictionary(econ_cfg.get("shop", {})).get("w_place", {}))
	var w_p: float = float(w_map.get(place_kind, 1.0))
	var base_d: float = float(
		Dictionary(Dictionary(Dictionary(m.get("regions", {})).get(region_id, {})).get("d_r", {})).get(cls_k, 0.0)
	)
	if base_d <= 0.0:
		base_d = float(Dictionary(Dictionary(m.get("classes", {})).get(cls_k, {})).get("d_tot", 100.0))
	var tot: float = 0.0
	var reg: Dictionary = db.peek_record("regions", region_id)
	for raw_pid in Array(reg.get("places", [])):
		var pr: Dictionary = db.peek_record("places", str(raw_pid))
		if pr.is_empty():
			continue
		var pk: String = str(pr.get("kind", ""))
		if bool(pr.get("market", false)) or w_map.has(pk):
			tot += float(w_map.get(pk, 1.0))
	return maxf(1.0, base_d * w_p / maxf(1.0, tot if tot > 0.0 else w_p))


static func _arb_market_hub_place(
	db: WorldDB, m: Dictionary, mkt: Market, player_sect_id: String, econ_cfg: Dictionary = {}
) -> Dictionary:
	var best: Dictionary = {}
	var best_w: float = -1.0
	var best_mg_buy: float = 999.0
	var shop_cfg: Dictionary = Dictionary(econ_cfg.get("shop", {}))
	var w_map: Dictionary = Dictionary(shop_cfg.get("w_place", {}))
	var mg_buy_map: Dictionary = Dictionary(shop_cfg.get("mg_buy", {}))
	var reg_ids: Array = Dictionary(m.get("regions", {})).keys()
	reg_ids.sort()
	for raw_rid in reg_ids:
		var rid: String = str(raw_rid)
		var reg: Dictionary = db.peek_record("regions", rid)
		for raw_pid in Array(reg.get("places", [])):
			var pid: String = str(raw_pid)
			var pl: Dictionary = db.peek_record("places", pid)
			if pl.is_empty() or not bool(pl.get("market", false)):
				continue
			if mkt != null and not bool(mkt.market_access_check(pid, player_sect_id).get("ok", true)):
				continue
			var pk: String = str(pl.get("kind", "town"))
			var wp: float = (
				float(w_map.get(pk, 1.0))
				if not w_map.is_empty()
				else (8.0 if (pk == "city" or pk == "great_seat") else (4.0 if (pk == "town" or pk == "sect_hall" or pk == "minor_seat") else (3.0 if pk == "market" else 1.0)))
			)
			var mg_b: float = (
				float(mg_buy_map.get(pk, 1.05))
				if not mg_buy_map.is_empty()
				else (1.0 if (pk == "city" or pk == "great_seat") else (1.05 if pk != "village" else 1.15))
			)
			var better: bool = false
			if best.is_empty():
				better = true
			elif wp > best_w + 1e-9:
				better = true
			elif absf(wp - best_w) <= 1e-9:
				if mg_b < best_mg_buy - 1e-9:
					better = true
				elif absf(mg_b - best_mg_buy) <= 1e-9 and pid < str(best.get("id", "")):
					better = true
			if better:
				best = pl
				best_w = wp
				best_mg_buy = mg_b
	return best


static func _arb_market_tot_w(db: WorldDB, m: Dictionary, mid: String, w_map: Dictionary) -> float:
	var tot_w: float = 0.0
	var used_reg_places: bool = false
	for raw_rid in Dictionary(m.get("regions", {})):
		var rp_v: Variant = db.peek_record("regions", str(raw_rid)).get("places", null)
		if rp_v is Array and not (rp_v as Array).is_empty():
			used_reg_places = true
			for pid_v in rp_v as Array:
				var p: Dictionary = db.peek_record("places", str(pid_v))
				if not p.is_empty() and bool(p.get("market", false)):
					tot_w += float(w_map.get(str(p.get("kind", "")), 1.0))
	if not used_reg_places:
		for raw_p in db.all("places"):
			if not (raw_p is Dictionary):
				continue
			var p: Dictionary = raw_p as Dictionary
			if (
				bool(p.get("market", false))
				and WorldEconomy.market_of_region(db, db.peek_record("regions", str(p.get("region_id", "")))) == mid
			):
				tot_w += float(w_map.get(str(p.get("kind", "")), 1.0))
	return tot_w


static func _arb_primary_place_id(db: WorldDB, m: Dictionary, mid: String, w_map: Dictionary) -> String:
	var hub_id: String = str(m.get("hub_place_id", ""))
	var cached: String = str(m.get("primary_market_place_id", ""))
	if cached != "":
		var cp: Dictionary = db.peek_record("places", cached)
		if not cp.is_empty() and bool(cp.get("market", false)):
			if (
				cached == hub_id
				or WorldEconomy.market_of_region(db, db.peek_record("regions", str(cp.get("region_id", "")))) == mid
			):
				return cached
	if hub_id != "":
		var hub: Dictionary = db.peek_record("places", hub_id)
		if not hub.is_empty() and bool(hub.get("market", false)):
			return hub_id
	var hub_tile: Array = Array(m.get("hub_tile", [0, 0]))
	var hx: float = float(hub_tile[0]) if hub_tile.size() >= 2 else 0.0
	var hy: float = float(hub_tile[1]) if hub_tile.size() >= 2 else 0.0
	var best_id: String = ""
	var best_w: float = -1.0
	var best_d2: float = 1e30
	var reg_ids: Array = Dictionary(m.get("regions", {})).keys()
	reg_ids.sort()
	for raw_rid in reg_ids:
		var reg: Dictionary = db.peek_record("regions", str(raw_rid))
		for raw_pid in Array(reg.get("places", [])):
			var pid: String = str(raw_pid)
			var pl: Dictionary = db.peek_record("places", pid)
			if pl.is_empty() or not bool(pl.get("market", false)):
				continue
			var wp: float = float(w_map.get(str(pl.get("kind", "")), 1.0))
			var pt: Array = Array(pl.get("tile", [0, 0]))
			var px: float = float(pt[0]) if pt.size() >= 2 else 0.0
			var py: float = float(pt[1]) if pt.size() >= 2 else 0.0
			var d2: float = (px - hx) * (px - hx) + (py - hy) * (py - hy)
			if (
				best_id == ""
				or wp > best_w + 1e-9
				or (absf(wp - best_w) <= 1e-9 and (d2 < best_d2 - 1e-9 or (absf(d2 - best_d2) <= 1e-9 and pid < best_id)))
			):
				best_id = pid
				best_w = wp
				best_d2 = d2
	return best_id


static func _arb_standing_for(db: WorldDB, c: Character, place: Dictionary, market_sect_id: String) -> float:
	if db == null or c == null:
		return 0.0
	var cands: Array[String] = [
		str(place.get("holder", "")),
		str(place.get("sect_id", "")),
		market_sect_id,
	]
	for cand in cands:
		if cand == "":
			continue
		var srec: Dictionary = db.peek_record("sects", cand)
		if not srec.is_empty() and str(srec.get("status", "active")) == "active":
			var mrec: Dictionary = db.peek_record(SectMembers.TABLE, "%s:%s" % [cand, c.id])
			return clampf(float(mrec.get("standing", 0.0)), -100.0, 100.0)
	return 0.0


## Pure-peek Realized Net Arbitrage across regional markets (`Council P0-6`, `Opus P1-05`, ADR-0006):
## factors `bm_raw = 1.10`, `sr_raw = 0.90`, `5-20%` import tariffs, progressive slippage, settlement
## shelf caps (`herb_max`/`material_max`) and pool share, live player pricing/VIP terms, cargo
## capacity, destination market pool cash, and travel ETA via [method Travel.plan]. Strictly clamps
## executable batches to `0` when wallet or cargo is exhausted (excluded from `profitable_count` and
## surfaced separately in `hypothetical_routes` with `wallet_blocked` / `cargo_blocked` flags).
## Safe when `s.player == null` (detached Observer Mode): computes real continental `min_market -> max_market`
## spreads with neutral baseline terms and sets `observer_mode: true`.
static func net_arbitrage_view(s: Object, max_routes: int = 25) -> Dictionary:
	if s == null or s.gd == null or s.db == null:
		return {
			"ok": false,
			"observer_mode": false,
			"profitable_count": 0,
			"hypothetical_count": 0,
			"routes": [],
			"hypothetical_routes": [],
		}
	var gd: GameData = s.gd
	var db: WorldDB = s.db
	var c: Character = s.player
	var is_obs: bool = _is_observer_mode_obj(s)
	var loc_id_k: String = c.location_id if c != null else ""
	var rev_k: int = int(s.get("state_revision")) if s.get("state_revision") != null else 0
	var s_idx_k: int = int(s.call("season_index")) if s.has_method("season_index") else 0
	var wallet_k: int = c.linh_thach if c != null else 0
	var cargo_w_k: int = Market.cargo_weight(gd, db, c.id) if c != null else 0
	var arb_cache_key: Array = [rev_k, s_idx_k, loc_id_k, is_obs, wallet_k, cargo_w_k, db.count(WorldEconomy.TABLE)]
	if s.has_method(&"cache_get"):
		var hit_v: Variant = s.call(&"cache_get", "net_arbitrage_full", null)
		if hit_v is Dictionary and (hit_v as Dictionary).get("key", null) == arb_cache_key:
			var full_d: Dictionary = (hit_v as Dictionary)["data"] as Dictionary
			var out_hit: Dictionary = full_d.duplicate(false)
			var r_src: Array = full_d["routes"] as Array
			var h_src: Array = full_d["hypothetical_routes"] as Array
			out_hit["routes"] = (r_src.slice(0, max_routes) if (max_routes > 0 and r_src.size() > max_routes) else r_src).duplicate(true)
			out_hit["hypothetical_routes"] = (h_src.slice(0, max_routes) if (max_routes > 0 and h_src.size() > max_routes) else h_src).duplicate(true)
			return out_hit
	var sh: StatSheet = _session_sheet(s) if c != null else null
	var econ_cfg: Dictionary = gd.file(WorldEconomy.FILE)
	var shop_cfg: Dictionary = Dictionary(econ_cfg.get("shop", {}))
	var shelf_cfg: Dictionary = Dictionary(econ_cfg.get("shelf", {}))
	var w_map: Dictionary = Dictionary(shop_cfg.get("w_place", {}))
	var bm_raw: float = float(shop_cfg.get("bm_raw", 1.10))
	var sr_raw: float = float(shop_cfg.get("sr_raw", 0.90))
	var herb_max: int = maxi(1, int(shelf_cfg.get("herb_max", 6)))
	var mat_max: int = maxi(1, int(shelf_cfg.get("material_max", 20)))
	var mi_luc: float = (
		(sh.effective("mi_luc", c) if sh != null else float(c.base_stat("mi_luc")))
		if c != null
		else 0.0
	)
	var b_pct: float = sh.total("buy_price_pct") if (c != null and sh != null) else 0.0
	var s_pct: float = sh.total("sell_price_pct") if (c != null and sh != null) else 0.0
	var has_gp_table: bool = (
		gd.registry != null and gd.registry.has_file(GreatProjects.DATA_FILE) and db.count(GreatProjects.TABLE) > 0
	)
	var cargo_w: int = Market.cargo_weight(gd, db, c.id) if c != null else 0
	var cargo_cap: int = Market.cargo_capacity(gd, db, c.id) if c != null else 200
	var free_cargo: int = maxi(0, cargo_cap - cargo_w)
	var mkt: Market = s.market
	var uval_map: Dictionary = TradeGoods.unit_value_map(gd)
	var wsh_rec: Dictionary = db.peek_record(WorldEconomy.TABLE, "mk_world_shares")

	var barred_bt: Dictionary = {}
	for bh in Market.breakthrough_main_herbs(gd):
		barred_bt[str(bh)] = true

	# Collect live markets with open hub places, tariffs, pool cash, shelf share, VIP terms, and scarcity.
	var player_sect_id: String = c.sect_id if c != null else ""
	var markets: Array = []
	for raw_m in db.all(WorldEconomy.TABLE):
		if not (raw_m is Dictionary):
			continue
		var m: Dictionary = raw_m as Dictionary
		var mid: String = str(m.get("id", ""))
		if mid == "" or mid == "mk_world_shares" or not (m.get("classes", null) is Dictionary):
			continue
		var hub: Dictionary = _arb_market_hub_place(db, m, mkt, player_sect_id, econ_cfg)
		if hub.is_empty():
			continue
		var hub_pid: String = str(hub.get("id", ""))
		var hub_kind: String = str(hub.get("kind", "town"))
		var hub_rid: String = str(hub.get("region_id", ""))
		var hub_reg: Dictionary = db.peek_record("regions", hub_rid)
		var sid: String = str(m.get("sect_id", ""))
		var srec: Dictionary = db.peek_record("sects", sid) if sid != "" else {}
		var openness: int = int(Dictionary(srec.get("dials", {})).get("openness", 2))
		var tariff_arr: Array = Array(Dictionary(econ_cfg.get("links", {})).get("tariff", []))
		var tar_raw: Variant = (
			tariff_arr[clampi(openness, 0, tariff_arr.size() - 1)] if not tariff_arr.is_empty() else 0.12
		)
		var border_closed: bool = tar_raw == null
		var tar_in: float = 0.0 if border_closed else float(tar_raw)
		var pool_id: String = ("pool:%s" % sid) if sid != "" else ("pool:%s" % mid)
		var pool_rec: Dictionary = db.peek_record(MoneyLedger.TABLE, pool_id)
		var pool_cash: float = (
			maxf(0.0, _MarketPavilion.peek_pool_balance(db, pool_id))
			if not pool_rec.is_empty()
			else maxf(0.0, float(m.get("pool", m.get("pool_start_of_season", 0.0))))
		)
		var tot_w: float = _arb_market_tot_w(db, m, mid, w_map)
		var hub_share: float = float(w_map.get(hub_kind, 1.0)) / maxf(tot_w, 1.0)
		var primary_pid: String = _arb_primary_place_id(db, m, mid, w_map)
		var is_primary: bool = hub_pid == primary_pid
		var st_here: float = _arb_standing_for(db, c, hub, sid) if c != null else 0.0
		var vip: Dictionary = (
			GreatProjects.market_vip_terms(gd, db, c, hub) if (c != null and has_gp_table) else {"active": false}
		)
		var vip_active: bool = bool(vip.get("active", false))
		var bm_ov: float = float(vip.get("bm_eff", -1.0)) if vip_active else -1.0
		var dp_mult: float = float(vip.get("dp_mult", 1.0)) if vip_active else 1.0
		var m_cls: Dictionary = m["classes"] as Dictionary
		var reg_pi: Dictionary = Dictionary(hub_reg.get("price_index", {}))
		var scarcity_by_cls: Dictionary = {}
		for cid_k in m_cls:
			var cid_s: String = str(cid_k)
			var c_pool: Dictionary = Dictionary(Dictionary(m_cls[cid_k]).get("pool", {}))
			var wsh_c: Dictionary = Dictionary(wsh_rec.get(cid_s, {}))
			scarcity_by_cls[cid_s] = (
				TradeGoods.scarcity(econ_cfg, c_pool, wsh_c, uval_map)
				if (not wsh_c.is_empty() and econ_cfg.has("goods"))
				else {}
			)
		markets.append(
			{
				"market_id": mid,
				"rec": m,
				"place_id": hub_pid,
				"place_name": str(hub.get("name", hub_pid)),
				"place_kind": hub_kind,
				"region_id": hub_rid,
				"region_name": str(hub_reg.get("name", hub_rid)),
				"hub_share": hub_share,
				"is_primary": is_primary,
				"standing": st_here,
				"bm_ov": bm_ov,
				"dp_mult": dp_mult,
				"openness": openness,
				"border_closed": border_closed,
				"tariff": tar_in,
				"pool_cash": pool_cash,
				"classes": m_cls,
				"reg_pi": reg_pi,
				"scarcity": scarcity_by_cls,
			}
		)

	var good_ids: Array = uval_map.keys()
	good_ids.sort()
	var eta_cache: Dictionary = {}
	var routes: Array = []
	var hypothetical_routes: Array = []

	for raw_gid in good_ids:
		var gid: String = str(raw_gid)
		if gid == "" or gid == "linh_thach_khoang" or barred_bt.has(gid):
			continue
		var uval: float = float(uval_map.get(gid, 0.0))
		if uval <= 0.0:
			continue
		var cls_k: String = WorldEconomy.class_of(gd, gid)
		if cls_k == "":
			continue
		var is_herb: bool = not gd.herb(gid).is_empty()
		var good_def: Dictionary = gd.herb(gid) if is_herb else gd.material(gid)
		var good_name: String = str(good_def.get("name", gid))
		var syn_it: Dictionary = {"kind": "herb" if is_herb else "material", "template": gid}
		var w_unit: int = maxi(1, Market.item_weight_unit(gd, syn_it))
		var max_free_units: int = int(floor(float(free_cargo) / float(w_unit)))
		var max_cap_units: int = maxi(1, int(floor(float(cargo_cap) / float(w_unit))))
		var shelf_cap: int = herb_max if is_herb else mat_max

		for bi in markets.size():
			var mb: Dictionary = markets[bi] as Dictionary
			var b_crec: Dictionary = Dictionary((mb.classes as Dictionary).get(cls_k, {}))
			var b_pool: Dictionary = Dictionary(b_crec.get("pool", {}))
			var stk_val: float = float(b_pool.get(gid, 0.0))
			if stk_val < uval - 1e-6:
				continue
			# Mirror Market.restock_raw(): settlement pool share + primary-place 1-unit floor + shelf cap.
			var raw_shelf_units: int = int(floor(float(mb.hub_share) * stk_val / maxf(1.0, uval)))
			if bool(mb.is_primary) and raw_shelf_units < 1:
				raw_shelf_units = 1
			var avail_units: int = mini(raw_shelf_units, shelf_cap)
			if avail_units <= 0:
				continue
			var p_buy: float = float((mb.reg_pi as Dictionary).get(cls_k, float(b_crec.get("p", 1.0))))
			var sf_buy: float = float(Dictionary((mb.scarcity as Dictionary).get(cls_k, {})).get(gid, 1.0))
			var unit_buy: int = EconomyRules.buy_price(
				econ_cfg,
				uval,
				p_buy,
				true,
				str(mb.place_kind),
				mi_luc,
				float(mb.standing),
				sf_buy,
				b_pct,
				float(mb.bm_ov)
			)
			if unit_buy <= 0:
				continue

			for si in markets.size():
				if si == bi:
					continue
				var ms: Dictionary = markets[si] as Dictionary
				if bool(ms.border_closed):
					continue
				var dest_pool: float = float(ms.pool_cash)
				if dest_pool < float(unit_buy + 1):
					continue
				var s_crec: Dictionary = Dictionary((ms.classes as Dictionary).get(cls_k, {}))
				var p_sell: float = float((ms.reg_pi as Dictionary).get(cls_k, float(s_crec.get("p", 1.0))))
				var sf_sell: float = float(Dictionary((ms.scarcity as Dictionary).get(cls_k, {})).get(gid, 1.0))
				var tar_in: float = float(ms.tariff)
				var dp: float = (
					_arb_place_demand(
						econ_cfg, db, ms.rec as Dictionary, str(ms.region_id), str(ms.place_kind), cls_k
					)
					* float(ms.dp_mult)
				)
				var q_sold_0: float = float(
					Dictionary(
						Dictionary(Dictionary((ms.rec as Dictionary).get("player", {})).get("sold_at", {})).get(
							str(ms.place_id), {}
						)
					)
					. get(cls_k, 0.0)
				)
				var slip_kind: String = WorldEconomy.kind_of_class(cls_k)
				var has_eps: bool = Dictionary(Dictionary(econ_cfg.get("classes", {})).get("eps", {})).has(slip_kind)
				var slip_1: float = EconomyRules.slip(econ_cfg, slip_kind, q_sold_0, uval, dp) if has_eps else 1.0
				var unit_sell_1: int = EconomyRules.sell_price(
					econ_cfg,
					uval,
					p_sell,
					true,
					str(ms.place_kind),
					mi_luc,
					float(ms.standing),
					sf_sell,
					tar_in,
					slip_1,
					s_pct
				)
				if unit_sell_1 <= unit_buy:
					continue
				# Strictly clamp executable batch to actual minimum including 0 when wallet or cargo is exhausted.
				# In detached Observer Mode (`c == null`), evaluate continental market-to-market shelf spreads
				# without requiring a player purse or location.
				var wallet_units: int = (
					int(floor(float(maxi(0, c.linh_thach)) / float(unit_buy))) if c != null else avail_units
				)
				var cargo_blocked: bool = (max_free_units <= 0) if c != null else false
				var wallet_blocked: bool = (wallet_units <= 0) if c != null else false
				var exec_cap_units: int = (
					mini(avail_units, mini(max_free_units, wallet_units)) if c != null else avail_units
				)
				var hyp_cap_units: int = mini(avail_units, max_cap_units) if c != null else avail_units
				var sim_limit: int = maxi(exec_cap_units, hyp_cap_units)
				var wallet_limited: bool = (
					(wallet_units < mini(avail_units, maxi(0, max_free_units))) if c != null else false
				)

				var exec_qty: int = 0
				var exec_rev: int = 0
				var exec_last_slip: float = slip_1
				var hyp_qty: int = 0
				var hyp_rev: int = 0
				var hyp_last_slip: float = slip_1
				for u_idx in sim_limit:
					var q_prev: float = q_sold_0 + float(u_idx) * uval
					var sl_u: float = EconomyRules.slip(econ_cfg, slip_kind, q_prev, uval, dp) if has_eps else 1.0
					var sell_u: int = EconomyRules.sell_price(
						econ_cfg,
						uval,
						p_sell,
						true,
						str(ms.place_kind),
						mi_luc,
						float(ms.standing),
						sf_sell,
						tar_in,
						sl_u,
						s_pct
					)
					if sell_u <= unit_buy:
						break
					if float(hyp_rev + sell_u) > dest_pool + 1e-6:
						break
					hyp_rev += sell_u
					hyp_qty += 1
					hyp_last_slip = sl_u
					if u_idx < exec_cap_units:
						exec_rev += sell_u
						exec_qty += 1
						exec_last_slip = sl_u
				var hyp_cost: int = hyp_qty * unit_buy
				var hyp_net_profit: int = hyp_rev - hyp_cost
				if hyp_qty <= 0 or hyp_net_profit <= 0:
					continue
				var exec_cost: int = exec_qty * unit_buy
				var exec_net_profit: int = (exec_rev - exec_cost) if exec_qty > 0 else 0
				var is_executable: bool = (c != null and not is_obs) and exec_qty > 0 and exec_net_profit > 0
				var is_observer_spread: bool = (c == null or is_obs) and hyp_qty > 0 and hyp_net_profit > 0
				var leg_to_origin: float = (
					_pure_travel_seasons(gd, db, c, sh, c.location_id, str(mb.place_id), eta_cache)
					if c != null
					else 0.0
				)
				var leg_trade: float = _pure_travel_seasons(
					gd, db, c, sh, str(mb.place_id), str(ms.place_id), eta_cache
				)
				if c != null:
					if leg_to_origin < 0.0 or leg_trade < 0.0:
						continue
				elif leg_trade < 0.0:
					leg_trade = 1.0
				var total_travel: float = leg_to_origin + leg_trade
				var eff_qty: int = exec_qty if is_executable else (hyp_qty if is_observer_spread else 0)
				var eff_cost: int = exec_cost if is_executable else (hyp_cost if is_observer_spread else 0)
				var eff_rev: int = exec_rev if is_executable else (hyp_rev if is_observer_spread else 0)
				var eff_net_profit: int = exec_net_profit if is_executable else (hyp_net_profit if is_observer_spread else 0)
				var eff_pps: float = (
					float(eff_net_profit) / maxf(0.25, total_travel) if (is_executable or is_observer_spread) else 0.0
				)
				var hyp_pps: float = float(hyp_net_profit) / maxf(0.25, total_travel)
				var gross_buy_raw: float = uval * p_buy * sf_buy
				var gross_sell_raw: float = uval * p_sell * sf_sell
				var gross_spread_pct: float = (
					((gross_sell_raw - gross_buy_raw) / maxf(1e-6, gross_buy_raw)) * 100.0
				)
				var eff_margin_pct: float = (
					(float(eff_net_profit) / float(maxi(1, eff_cost))) * 100.0
					if (is_executable or is_observer_spread)
					else 0.0
				)
				var hyp_margin_pct: float = (float(hyp_net_profit) / float(maxi(1, hyp_cost))) * 100.0
				var route_row := {
					"observer_mode": is_obs,
					"continental_spread": is_observer_spread,
					"good_id": gid,
					"good_name": good_name,
					"good_class": cls_k,
					"unit_value": uval,
					"weight_unit": w_unit,
					"origin_market_id": str(mb.market_id),
					"origin_place_id": str(mb.place_id),
					"origin_place_name": str(mb.place_name),
					"origin_place_kind": str(mb.place_kind),
					"origin_region_name": str(mb.region_name),
					"dest_market_id": str(ms.market_id),
					"dest_place_id": str(ms.place_id),
					"dest_place_name": str(ms.place_name),
					"dest_place_kind": str(ms.place_kind),
					"dest_region_name": str(ms.region_name),
					"bm_raw": bm_raw,
					"sr_raw": sr_raw,
					"tariff_rate": tar_in,
					"tariff_pct": snappedf(tar_in * 100.0, 0.1),
					"slip_first": snappedf(slip_1, 0.0001),
					"slip_last": snappedf(exec_last_slip if is_executable else hyp_last_slip, 0.0001),
					"unit_buy": unit_buy,
					"unit_sell_first": unit_sell_1,
					"unit_sell_avg": (
						snappedf(float(eff_rev) / float(eff_qty), 0.1)
						if eff_qty > 0
						else float(unit_sell_1)
					),
					"unit_net_first": unit_sell_1 - unit_buy,
					"shelf_avail_units": avail_units,
					"executable": is_executable,
					"executable_units": eff_qty,
					"batch_qty": eff_qty,
					"batch_cost": eff_cost,
					"batch_revenue": eff_rev,
					"realized_net_profit": eff_net_profit,
					"gross_spread_pct": snappedf(gross_spread_pct, 0.1),
					"realized_net_margin_pct": snappedf(eff_margin_pct, 0.1),
					"hypothetical_units": hyp_qty,
					"hypothetical_cost": hyp_cost,
					"hypothetical_revenue": hyp_rev,
					"hypothetical_net_profit": hyp_net_profit,
					"hypothetical_net_margin_pct": snappedf(hyp_margin_pct, 0.1),
					"hypothetical_profit_per_season": snappedf(hyp_pps, 0.1),
					"cargo_weight_used": eff_qty * w_unit,
					"cargo_blocked": cargo_blocked,
					"wallet_blocked": wallet_blocked,
					"wallet_limited": wallet_limited,
					"dest_pool_cash": snappedf(dest_pool, 0.1),
					"travel_to_origin_seasons": snappedf(leg_to_origin, 0.01),
					"leg_seasons": snappedf(leg_trade, 0.01),
					"travel_seasons": snappedf(total_travel, 0.01),
					"net_profit_per_season": snappedf(eff_pps, 0.1),
				}
				if is_executable or is_observer_spread:
					routes.append(route_row)
				else:
					hypothetical_routes.append(route_row)
	routes.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			if not is_equal_approx(float(a.net_profit_per_season), float(b.net_profit_per_season)):
				return float(a.net_profit_per_season) > float(b.net_profit_per_season)
			if int(a.realized_net_profit) != int(b.realized_net_profit):
				return int(a.realized_net_profit) > int(b.realized_net_profit)
			return str(a.good_id) < str(b.good_id)
	)
	hypothetical_routes.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			if not is_equal_approx(float(a.hypothetical_profit_per_season), float(b.hypothetical_profit_per_season)):
				return float(a.hypothetical_profit_per_season) > float(b.hypothetical_profit_per_season)
			if int(a.hypothetical_net_profit) != int(b.hypothetical_net_profit):
				return int(a.hypothetical_net_profit) > int(b.hypothetical_net_profit)
			return str(a.good_id) < str(b.good_id)
	)
	var total_prof: int = routes.size()
	var total_hyp: int = hypothetical_routes.size()
	var full_payload := {
		"ok": true,
		"observer_mode": is_obs,
		"bm_raw": bm_raw,
		"sr_raw": sr_raw,
		"herb_shelf_cap": herb_max,
		"material_shelf_cap": mat_max,
		"cargo_weight": cargo_w,
		"cargo_capacity": cargo_cap,
		"free_cargo": free_cargo,
		"player_stones": c.linh_thach if c != null else 0,
		"player_mi_luc": snappedf(mi_luc, 0.1),
		"player_sell_price_pct": snappedf(s_pct, 0.1),
		"profitable_count": total_prof,
		"hypothetical_count": total_hyp,
		"routes": routes,
		"hypothetical_routes": hypothetical_routes,
	}
	if s.has_method(&"cache_put"):
		s.call(&"cache_put", "net_arbitrage_full", {"key": arb_cache_key, "data": full_payload})
	var sliced_r: Array = routes.slice(0, max_routes) if (max_routes > 0 and routes.size() > max_routes) else routes
	var sliced_h: Array = (
		hypothetical_routes.slice(0, max_routes)
		if (max_routes > 0 and hypothetical_routes.size() > max_routes)
		else hypothetical_routes
	)
	var res_out: Dictionary = full_payload.duplicate(false)
	res_out["routes"] = sliced_r.duplicate(true)
	res_out["hypothetical_routes"] = sliced_h.duplicate(true)
	return res_out
