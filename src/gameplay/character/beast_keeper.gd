class_name BeastKeeper
extends RefCounted
## Spirit Beasts (Linh Thú) v2 lifecycle, capacity, wild taming, egg hatching,
## deterministic Beast Advancement (Thú Đột Phá), Blood-Soul Contract (Huyết Khế)
## Natal Spirit Beasts, tending, mount travel utility, and Cave Abode Beast Pen
## (`beast_pen`) effective reads.
##
## Owned beasts are `WorldDB` `"people"` records with `is_beast: true` and `owner_id`;
## their owners list their IDs in [member Character.beasts]. All balance constants come
## from frozen `creatures_linh_thu.json` v2, `events_budgets.json`, `cultivation_realms.json`,
## `dao_do_capabilities.json`, and `traits.json` (`ADR-0012`). All probabilistic rolls use
## keyed deterministic streams via [method RngUtils.keyed_rng] (`ADR-0002`).
## Spec: `design/gdd/spirit-beasts.md` (Rules 2-7, 10-11; Formulas F1-F4).
##
## Usage:
## [codeblock]
## var keeper := BeastKeeper.new(gd, db)
## var cap: Breakdown = keeper.capacity_breakdown(player, sheet)
## var chance: Breakdown = keeper.tame_chance(player, sheet, beast_id)
## var res: Dictionary = keeper.try_tame(player, sheet, null, beast_id, {"game_seed": 42, "season_index": 0, "event_id": "ev_1"})
## var adv: Dictionary = keeper.advance_beast(player, sheet, beast_id, [{"id": cat_id, "qty": 1}, {"id": mat_id, "qty": 1}], {"game_seed": 42, "season_index": 1})
## [/codeblock]

const PEN_WORK_ID := "beast_pen"
const PEN_KEY := "w:beast_pen"
const FORBIDDEN_MATERIAL_ID := "linh_thach_khoang"
const CRAFT_BEASTS_HOOK := "craft:beasts"
const SPIRIT_GARDEN_EFFECT := "Spirit Garden"

## Cached Spirit Garden node IDs per GameData instance id -> Array[int].
static var _spirit_garden_nodes_cache: Dictionary = {}

var _gd: GameData
var _db: WorldDB


func _init(gd: GameData, db: WorldDB) -> void:
	_gd = gd
	_db = db


# --- Cave Abode Beast Pen (`beast_pen`) Split Reads (m1-sb-002) -----------------------------

## Resolves the character's effective active Spirit Beast Pen & Insect Garden (Linh Thú Viên) level at home
## (spirit-beasts.md Rule 4, AC-SB-12). Enforces all four caller pre-guards:
## (1) `c.home_id != ""` and `c.location_id == c.home_id`,
## (2) `not entry.get("left", false)`,
## (3) `level > 0`, and
## (4) `not CaveAbode.home_rec(qi, c.id).is_empty()`
## strictly before calling [method CaveAbode.eff_level] (preserving `CaveAbode.eff_level`'s legacy fallback).
## Capability #14 (Portable Cave Abode) never applies to `beast_pen`: away from home always returns `0`.
static func pen_eff_here(gd: GameData, db: WorldDB, c: Character) -> int:
	if gd == null or db == null or c == null:
		return 0
	if c.home_id == "" or c.location_id != c.home_id:
		return 0
	return _pen_eff_at_home(gd, db, c)


## True iff the character has an active (non-dormant, non-left, level >= 1, valid `home_rec`) Spirit Beast Pen
## (`beast_pen`) at their home place regardless of current `c.location_id` (spirit-beasts.md Rule 4, AC-SB-12).
## Preserves BOTH the `+1` Insect Colony slot AND `0` dormancy decay anywhere on the map while active.
static func has_active_pen(gd: GameData, db: WorldDB, c: Character) -> bool:
	return _pen_eff_at_home(gd, db, c) >= 1


## Persistent `+1` Insect Colony slot bonus granted anywhere on the map while [method has_active_pen] is true.
static func colony_slots_pen_bonus(gd: GameData, db: WorldDB, c: Character) -> int:
	return 1 if has_active_pen(gd, db, c) else 0


## True iff dormant Spirit Insect colonies are protected from post-grace (`> 8` seasons) dormancy decay
## anywhere on the map via an active Cave Abode `beast_pen` (spirit-beasts.md Rule 4 & Rule 8, AC-SB-12).
static func dormancy_decay_protected(gd: GameData, db: WorldDB, c: Character) -> bool:
	return has_active_pen(gd, db, c)


static func _pen_eff_at_home(gd: GameData, db: WorldDB, c: Character) -> int:
	if gd == null or db == null or c == null:
		return 0
	if c.home_id == "":
		return 0
	var place: Dictionary = db.get_record("places", c.home_id)
	if place.is_empty():
		return 0
	var qi: Dictionary = place.get("qi", {})
	if qi.is_empty():
		return 0
	if CaveAbode.home_rec(qi, c.id).is_empty():
		return 0
	var mine: Variant = qi.get("layer1", {}).get(c.id, {})
	if not (mine is Dictionary):
		return 0
	var entry: Variant = (mine as Dictionary).get(PEN_WORK_ID, {})
	if not (entry is Dictionary) or (entry as Dictionary).is_empty():
		return 0
	var ed: Dictionary = entry as Dictionary
	if bool(ed.get("left", false)):
		return 0
	var lv: int = int(ed.get("level", 0))
	if lv <= 0:
		return 0
	return CaveAbode.eff_level(gd, qi, c.id, PEN_KEY, lv, 0)


# --- Config, Traits, & Keystone Helpers -----------------------------------------------------

## Returns the frozen `creatures_linh_thu.json` v2 dictionary (never mutate in place).
func config() -> Dictionary:
	return _gd.file("creatures_linh_thu")


## True iff [param c] holds any trait opening `"craft:beasts"` (`beast_tamer`, `beast_bonded`, `wild_raised`).
## Non-stacking boolean: grants `+0.20` raw feed-discount share (F4) and `+5 pp` F2 odds strictly once
## while trait `companion_health_pct` modifiers stack normally via [StatSheet] (Rule 11, AC-SB-23).
static func character_has_craft_beasts(gd: GameData, c: Character) -> bool:
	if gd == null or c == null or c.npc_traits.is_empty():
		return false
	if gd.registry == null or not gd.registry.has_file(NpcTraits.FILE):
		return false
	return NpcTraits.opened_hooks(gd, {"npc_traits": c.npc_traits}).has(CRAFT_BEASTS_HOOK)


## Instance helper forwarding to [method character_has_craft_beasts].
func has_craft_beasts(c: Character) -> bool:
	return character_has_craft_beasts(_gd, c)


## True iff [param c] has the Đạo Đồ Wood keystone **Spirit Garden** (*Linh Viên*) active
## (Rule 5, F1, `effects.md:813`). Checks [param sheet], [param tree], and `c.tree_nodes`
## against `dao_do_map.json` cleanly without mutating frozen [GameData].
static func has_spirit_garden(c: Character, gd: GameData, sheet: StatSheet = null, tree: DaoDoTree = null) -> bool:
	if sheet != null and (sheet.has_held_effect(SPIRIT_GARDEN_EFFECT) or sheet.has_flag("spirit_garden")):
		return true
	if c == null:
		return false
	if tree != null:
		for ename in tree.held_effects(c):
			var s: String = str(ename)
			if s == SPIRIT_GARDEN_EFFECT or s.split(" (")[0] == SPIRIT_GARDEN_EFFECT:
				return true
	if c.tree_nodes.is_empty() or gd == null or gd.registry == null or not gd.registry.has_file("dao_do_map"):
		return false
	var sg_ids: Array = _spirit_garden_node_ids(gd)
	for nid in sg_ids:
		if c.tree_nodes.has(nid):
			return true
	return false


static func _spirit_garden_node_ids(gd: GameData) -> Array:
	var gid: int = gd.get_instance_id()
	if _spirit_garden_nodes_cache.has(gid):
		return _spirit_garden_nodes_cache[gid]
	var out: Array = []
	var dm: Dictionary = gd.file("dao_do_map")
	for raw_n in dm.get("nodes", []):
		if not (raw_n is Dictionary):
			continue
		var nd: Dictionary = raw_n as Dictionary
		var eff: String = str(nd.get("effect", ""))
		if eff == SPIRIT_GARDEN_EFFECT or eff.split(" (")[0] == SPIRIT_GARDEN_EFFECT:
			out.append(int(nd.get("id", -1)))
	_spirit_garden_nodes_cache[gid] = out
	return out


# --- Beast Metadata, Elements, & Mount Maturation -------------------------------------------

## Returns a mutable copy of the beast's tags, reading canonical `"tags"` and falling back to legacy `"beast_tags"`.
static func beast_tags(rec: Dictionary) -> Array:
	var raw: Variant = rec.get("tags", null)
	if raw is Array and not (raw as Array).is_empty():
		return Array(raw).duplicate()
	var legacy: Variant = rec.get("beast_tags", null)
	if legacy is Array and not (legacy as Array).is_empty():
		return Array(legacy).duplicate()
	return Array(raw).duplicate() if raw is Array else []


## Infers the canonical `family_id` from [param tags] in `creatures_linh_thu.json` `family_inference_order`.
static func infer_family(cfg: Dictionary, tags: Array) -> String:
	var fams: Dictionary = cfg.get("beast_families", {})
	var order: Array = Array(cfg.get("family_inference_order", fams.keys()))
	for fid in order:
		var fkey: String = str(fid)
		var fdef: Dictionary = fams.get(fkey, {})
		for mt in Array(fdef.get("match_tags", [])):
			if tags.has(str(mt)):
				return fkey
	return ""


## Resolves the canonical `family_id` of beast record [param rec], falling back to tag inference.
static func beast_family_id(gd: GameData, rec: Dictionary) -> String:
	var fid: String = str(rec.get("family_id", ""))
	if fid != "":
		return fid
	if gd == null:
		return ""
	return infer_family(gd.file("creatures_linh_thu"), beast_tags(rec))


## Resolves the beast's primary element per Rule 6:
## (1) `combat.strikes` if non-empty,
## (2) highest-purity key across `root.variants` then `root.elements` (tie-break: variants before elements, alphabetical key),
## (3) family's `default_element` from `creatures_linh_thu.json`.
static func beast_primary_element(gd: GameData, rec: Dictionary) -> String:
	var combat: Variant = rec.get("combat", null)
	if combat is Dictionary:
		var strikes: String = str((combat as Dictionary).get("strikes", ""))
		if strikes != "":
			return strikes
	for root_key in ["root", "linh_can"]:
		var rdict: Variant = rec.get(root_key, null)
		if not (rdict is Dictionary):
			continue
		var rd: Dictionary = rdict as Dictionary
		var best_var: String = _highest_purity_key(rd.get("variants", {}))
		if best_var != "":
			return best_var
		var best_el: String = _highest_purity_key(rd.get("elements", {}))
		if best_el != "":
			return best_el
	var fid: String = beast_family_id(gd, rec)
	if fid != "" and gd != null:
		var fdef: Dictionary = gd.file("creatures_linh_thu").get("beast_families", {}).get(fid, {})
		return str(fdef.get("default_element", ""))
	return ""


static func _highest_purity_key(raw_map: Variant) -> String:
	if not (raw_map is Dictionary) or (raw_map as Dictionary).is_empty():
		return ""
	var d: Dictionary = raw_map as Dictionary
	var keys: Array = d.keys()
	keys.sort()
	var best_k: String = ""
	var best_v: float = -INF
	for k in keys:
		var ks: String = str(k)
		var v: float = float(d[k])
		if v > best_v:
			best_v = v
			best_k = ks
	return best_k


## Owner's matching-element purity `Elem_match` for [param primary_el] (Rule 3, F2).
## For variant elements, returns `max(variant_purity, constituent_base_purities...)` consulting both
## `character_elements.json` `requires` and `creatures_linh_thu.json` `variant_constituents`.
static func elem_match_purity(gd: GameData, c: Character, primary_el: String) -> float:
	if c == null or primary_el == "":
		return 0.0
	var best: float = maxf(0.0, c.linh_can.purity(primary_el))
	if gd == null:
		return best
	var checked := {primary_el: true}
	var vdef: Dictionary = gd.variant(primary_el)
	for req_el in Array(vdef.get("requires", [])):
		var es: String = str(req_el)
		if not checked.has(es):
			checked[es] = true
			best = maxf(best, c.linh_can.purity(es))
	var vconst: Dictionary = gd.file("creatures_linh_thu").get("variant_constituents", {})
	for cel in Array(vconst.get(primary_el, [])):
		var es: String = str(cel)
		if not checked.has(es):
			checked[es] = true
			best = maxf(best, c.linh_can.purity(es))
	return best


## Returns the set (`{element_id: true}`) of legal matching structural material/herb elements for advancing [param rec]
## (Rule 6: primary element or its canonical `variant_constituents`, plus all base elements in `beast.root.elements`).
static func allowed_advance_elements(gd: GameData, rec: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	var primary_el: String = beast_primary_element(gd, rec)
	var vconst: Dictionary = gd.file("creatures_linh_thu").get("variant_constituents", {}) if gd != null else {}
	if primary_el != "":
		if vconst.has(primary_el):
			for cel in Array(vconst[primary_el]):
				out[str(cel)] = true
		else:
			out[primary_el] = true
	for root_key in ["root", "linh_can"]:
		var rdict: Variant = rec.get(root_key, null)
		if rdict is Dictionary:
			var els: Variant = (rdict as Dictionary).get("elements", null)
			if els is Dictionary:
				for k in (els as Dictionary).keys():
					if float((els as Dictionary)[k]) > 0.0:
						out[str(k)] = true
	return out


## Minimum loyalty required for [param rec] to deploy in combat or grant mount travel speed
## (`loyalty.min_deploy_cross_realm = 60` when `beast.realm_index > owner_realm`, else `loyalty.min_deploy = 30`).
static func loyalty_min_for(gd: GameData, owner_realm: int, rec: Dictionary) -> int:
	var loy_cfg: Dictionary = gd.file("creatures_linh_thu").get("loyalty", {}) if gd != null else {}
	if int(rec.get("realm_index", 0)) > owner_realm:
		return int(loy_cfg.get("min_deploy_cross_realm", 60))
	return int(loy_cfg.get("min_deploy", 30))


## Grants `"mount"` strictly once to a hatched juvenile beast when it reaches its family's
## `mount_unlock` threshold (`crane_raptor`: `stage >= 1`; `wolf_hound`/`lynx_tiger`/`cattle_turtle`: `realm_index >= 1`;
## `spirit_steed`: `realm_index >= 0, stage >= 0`). Leaves untagged authored non-mount beasts untouched
## unless [param force_hatched] is true. Returns true iff `"mount"` was newly added.
static func sync_mount_maturation(gd: GameData, rec: Dictionary, force_hatched: bool = false) -> bool:
	if gd == null or rec.is_empty():
		return false
	if not force_hatched and not bool(rec.get("hatched", false)):
		return false
	var tags: Array = beast_tags(rec)
	if tags.has("mount"):
		return false
	var fid: String = beast_family_id(gd, rec)
	if fid == "":
		return false
	var fdef: Dictionary = gd.file("creatures_linh_thu").get("beast_families", {}).get(fid, {})
	if not bool(fdef.get("mount_eligible", false)):
		return false
	var unlock: Variant = fdef.get("mount_unlock", null)
	if not (unlock is Dictionary):
		return false
	var ud: Dictionary = unlock as Dictionary
	var min_r: int = int(ud.get("min_realm", 0))
	var min_s: int = int(ud.get("min_stage", 0))
	if int(rec.get("realm_index", 0)) >= min_r and int(rec.get("stage", 0)) >= min_s:
		tags.append("mount")
		rec["tags"] = tags
		return true
	return false


## Adds [param tu_vi_gain] to beast [param rec], promotes normalized stages (`0..max_stage`),
## clamps `tu_vi = 0.0` at `max_stage`, and triggers [method sync_mount_maturation] on stage promotion.
## Returns `{prev_stage, curr_stage, promoted, mount_unlocked}`.
static func apply_beast_tu_vi(gd: GameData, rec: Dictionary, tu_vi_gain: float) -> Dictionary:
	var cfg: Dictionary = gd.file("creatures_linh_thu")
	var max_stage: int = int(cfg.get("max_stage", 3))
	var stage_req: float = maxf(1.0, float(cfg.get("stage_req", 100.0)))
	var prev_stage: int = int(rec.get("stage", 0))
	var curr_stage: int = prev_stage
	var tv: float = maxf(0.0, float(rec.get("tu_vi", 0.0)) + maxf(0.0, tu_vi_gain))
	while curr_stage < max_stage and tv >= stage_req:
		tv -= stage_req
		curr_stage += 1
	if curr_stage >= max_stage:
		curr_stage = max_stage
		tv = 0.0
	rec["stage"] = curr_stage
	rec["tu_vi"] = tv
	if curr_stage != prev_stage:
		rec["level"] = Ladder.stage_first_level(gd, int(rec.get("realm_index", 0)), curr_stage)
	var unlocked: bool = sync_mount_maturation(gd, rec)
	return {
		"prev_stage": prev_stage,
		"curr_stage": curr_stage,
		"promoted": curr_stage > prev_stage,
		"mount_unlocked": unlocked,
	}


# --- AC-1: Beast Capacity & Breakdown (F1) --------------------------------------------------

## Itemized [Breakdown] of [param c]'s Spirit Beast Slot capacity (`beast_slots_total`, F1).
## `max_beasts_base + floor(eff(than_hon) / than_hon_per_extra_beast) + max(0, floor(beast_slots)) + (cap16 ? extra_beasts : 0)`,
## clamped to `min(1, ...)` for new acquisitions while **Spirit Garden** is active (never deleting existing beasts).
func capacity_breakdown(c: Character, sheet: StatSheet, tree: DaoDoTree = null) -> Breakdown:
	var cfg: Dictionary = config()
	var base_slots: int = int(cfg.get("max_beasts_base", 1))
	var step: float = maxf(1.0, float(cfg.get("than_hon_per_extra_beast", 40.0)))
	var eff_th: float = sheet.effective("than_hon", c)
	var th_bonus: int = int(floorf(eff_th / step))
	var mod_slots: int = maxi(0, int(floorf(sheet.total("beast_slots"))))
	var cap16_bonus: int = gd_extra_beasts(c)

	var b := Breakdown.new("Spirit Beast slots")
	b.base("Base", float(base_slots))
	if th_bonus > 0:
		b.add("Thần hồn %d" % int(eff_th), float(th_bonus))
	if mod_slots > 0:
		b.add("beast_slots", float(mod_slots))
	if cap16_bonus > 0:
		var cap16_name: String = str(_gd.capability(16).get("name", "Vạn Thú Đồng Tâm"))
		b.add(cap16_name, float(cap16_bonus))
	if has_spirit_garden(c, _gd, sheet, tree):
		b.clamp_to(-INF, 1.0, "Spirit Garden (Linh Viên)", "ceil")
	b.clamp_to(1.0, INF, "minimum")
	return b


## Structural Spirit Beast slot ceiling `beast_slots_total` for [param c] (F1, AC-SB-01, AC-SB-18).
func beast_slots_total(c: Character, sheet: StatSheet, tree: DaoDoTree = null) -> int:
	return int(capacity_breakdown(c, sheet, tree).total)


## Compatibility alias for [method beast_slots_total].
func capacity(c: Character, sheet: StatSheet, tree: DaoDoTree = null) -> int:
	return beast_slots_total(c, sheet, tree)


# --- F4: Asymptotic Feed Discount, Seasonal Feed Bill, Tend Cost, & Advance Fuel ------------

## Static helper computing [param c]'s asymptotic feed discount `feed_cut` (F4) without instantiating a keeper.
static func character_feed_cut(gd: GameData, db: WorldDB, c: Character) -> float:
	if gd == null or c == null:
		return 0.0
	var cfg: Dictionary = gd.file("creatures_linh_thu")
	var moc: float = maxf(0.0, c.linh_can.purity("moc"))
	var pen: int = pen_eff_here(gd, db, c)
	var raw: float = moc * float(cfg.get("feed_cut_moc_per_purity", 0.0025))
	raw += float(pen) * float(cfg.get("feed_cut_pen_per_level", 0.03))
	if character_has_craft_beasts(gd, c):
		raw += float(cfg.get("feed_cut_craft_beasts", 0.20))
	raw = maxf(0.0, raw)
	if raw <= 0.0:
		return 0.0
	var asym: float = float(cfg.get("feed_cut_asym", 0.45))
	var half: float = maxf(1e-9, float(cfg.get("feed_cut_half", 0.45)))
	return asym * raw / (raw + half)


## Uncapped raw feed-discount share `feed_cut_raw` (F4):
## `max(0, Moc) * 0.0025 + pen_eff_here * 0.03 + (0.20 if has_craft_beasts else 0.0)`.
func feed_cut_raw(c: Character) -> float:
	var cfg: Dictionary = config()
	var moc: float = maxf(0.0, c.linh_can.purity("moc"))
	var pen: int = pen_eff_here(_gd, _db, c)
	var raw: float = moc * float(cfg.get("feed_cut_moc_per_purity", 0.0025))
	raw += float(pen) * float(cfg.get("feed_cut_pen_per_level", 0.03))
	if has_craft_beasts(c):
		raw += float(cfg.get("feed_cut_craft_beasts", 0.20))
	return maxf(0.0, raw)


## Asymptotic feed discount `feed_cut = asym * raw / (raw + half)` strictly in `[0.0, feed_cut_asym)` (F4).
func feed_cut(c: Character) -> float:
	var cfg: Dictionary = config()
	var raw: float = feed_cut_raw(c)
	if raw <= 0.0:
		return 0.0
	var asym: float = float(cfg.get("feed_cut_asym", 0.45))
	var half: float = maxf(1e-9, float(cfg.get("feed_cut_half", 0.45)))
	return asym * raw / (raw + half)


## Seasonal spirit-stone feed cost `beast_feed_season` for one beast record (F4).
## Uses half-up rounding for QR/FE (`r_b <= 1`) and epsilon-guarded `ceil` for CF+ (`r_b >= 2`), floor `1`.
func beast_feed_season(c: Character, beast_rec: Dictionary) -> int:
	var cfg: Dictionary = config()
	var by_season: Array = Array(cfg.get("feed_lt_by_season", [2, 10, 75, 500, 3750]))
	var r_b: int = clampi(int(beast_rec.get("realm_index", 0)), 0, maxi(0, by_season.size() - 1))
	var base_lt: float = float(by_season[r_b])
	var cross_mult: float = float(cfg.get("cross_realm_feed_mult", 2.0)) if r_b > c.realm_index else 1.0
	var cut: float = feed_cut(c)
	var raw: float = base_lt * cross_mult * (1.0 - cut)
	if r_b <= 1:
		return maxi(1, int(floor(raw + 0.5)))
	return maxi(1, int(ceil(raw - 1e-9)))


## Itemized [Breakdown] of seasonal feeding cost `beast_feed_season` for [param beast_id_or_rec] (F4).
func feed_cost_breakdown(c: Character, beast_id_or_rec: Variant) -> Breakdown:
	var rec: Dictionary = beast_id_or_rec if beast_id_or_rec is Dictionary else _db.get_record("people", str(beast_id_or_rec))
	var cfg: Dictionary = config()
	var by_season: Array = Array(cfg.get("feed_lt_by_season", [2, 10, 75, 500, 3750]))
	var r_b: int = clampi(int(rec.get("realm_index", 0)), 0, maxi(0, by_season.size() - 1))
	var base_lt: float = float(by_season[r_b])
	var cross: bool = r_b > c.realm_index
	var cross_mult: float = float(cfg.get("cross_realm_feed_mult", 2.0)) if cross else 1.0
	var cut: float = feed_cut(c)
	var final_lt: int = beast_feed_season(c, rec)

	var b := Breakdown.new("Seasonal beast feed")
	b.base("Realm %d base" % r_b, base_lt)
	if cross:
		b.mul("Cross-realm (+1)", cross_mult)
	if cut > 0.0:
		b.add_pct("Feed discount", -cut * 100.0)
	var delta_round: float = float(final_lt) - b.total
	if absf(delta_round) > 1e-9:
		b.add("Rounding" if r_b <= 1 else "Ceiling", delta_round)
	b.clamp_to(1.0, INF, "minimum")
	return b


## Paid healing cost `tend_cost = max(1, ceil(0.50 * beast_feed_season - 1e-9))` (F4, Rule 2, AC-SB-11b).
func tend_cost(c: Character, beast_rec: Dictionary) -> int:
	var frac: float = float(config().get("tend_cost_frac", 0.50))
	return maxi(1, int(ceil(frac * float(beast_feed_season(c, beast_rec)) - 1e-9)))


## Upfront spirit-stone fuel `beast_advance_fuel` for advancing a beast to [param target_r] (F4).
## Reads `linh_thach_max` from `events_budgets.json` via `gd.realm(target_r).id` (no hardcoded realm arrays).
func advance_fuel(c: Character, target_r: int) -> int:
	var cfg: Dictionary = config()
	var realm_rec: Dictionary = _gd.realm(target_r)
	var realm_id: String = str(realm_rec.get("id", ""))
	var eb: Dictionary = _gd.file("events_budgets")
	var pr: Dictionary = eb.get("per_realm", {}).get(realm_id, {})
	var lt_max: float = float(pr.get("linh_thach_max", 80))
	var frac: float = float(cfg.get("adv_fuel_frac", 0.35))
	var cut: float = feed_cut(c)
	return maxi(1, int(ceil(lt_max * frac * (1.0 - cut) - 1e-9)))


# --- AC-1: Wild Taming (`try_tame`), Op D Divider, & Egg Hatching (`hatch_beast`) -----------

## Canonical keyed RNG stream string for wild taming (`ADR-0002`, Rule 10, AC-SB-02).
## Handles both integer `fight_seed` and String `event_id` safely via `%s`.
static func tame_stream_key(game_seed: int, season_index: int, fight_seed_or_event_id: Variant, beast_id: String) -> String:
	return "%d:beast_tame:%d:%s:%s" % [game_seed, season_index, str(fight_seed_or_event_id), beast_id]


## Applies F2's Op D failure-divider formula with a single linear negative penalty guard:
## `clamp(1 - (1 - p_raw) / (1 + (max(0, s_tame) + pen_per_level * pen_eff) / 100) + min(0, s_tame) / 100, p_min, p_max)`.
static func apply_taming_divider(
	p_raw: float,
	s_tame: float,
	pen_eff: int,
	pen_per_level: float,
	p_min: float,
	p_max: float
) -> float:
	var pos_pts: float = maxf(0.0, s_tame) + maxf(0.0, float(pen_eff)) * pen_per_level
	var denom: float = 1.0 + pos_pts / 100.0
	var p_pos: float = 1.0 - (1.0 - p_raw) / denom
	var neg_shift: float = minf(0.0, s_tame) / 100.0
	return clampf(p_pos + neg_shift, p_min, p_max)


## Pre-modifier wild taming probability `p_raw,tame` (F2, clamped to `[tame.min, tame.max_pre]`).
func tame_raw_chance(c: Character, sheet: StatSheet) -> float:
	var cfg: Dictionary = config()
	var t: Dictionary = cfg.tame
	var skill: String = str(cfg.skill)
	var eff_th: float = sheet.effective("than_hon", c)
	var lv: int = c.skill_level(skill)
	var raw: float = float(t.base)
	raw += (eff_th - float(t.than_hon_neutral)) * float(t.than_hon_per_point)
	raw += float(lv) * float(t.per_skill_level)
	if has_craft_beasts(c):
		raw += float(t.get("craft_beasts_bonus", 0.05))
	return clampf(raw, float(t.min), float(t.get("max_pre", 0.80)))


## Chance (0..1) to tame an eligible wild beast, as an itemized [Breakdown] (F2, AC-SB-02).
func tame_chance(c: Character, sheet: StatSheet, _beast_id: String = "") -> Breakdown:
	var cfg: Dictionary = config()
	var t: Dictionary = cfg.tame
	var skill: String = str(cfg.skill)
	var eff_th: float = sheet.effective("than_hon", c)
	var lv: int = c.skill_level(skill)
	var t_min: float = float(t.min)
	var t_max_pre: float = float(t.get("max_pre", 0.80))
	var t_max: float = float(t.max)

	var b := Breakdown.new("Tame chance")
	b.base("Base", float(t.base))
	b.add("Thần hồn %d" % int(eff_th), (eff_th - float(t.than_hon_neutral)) * float(t.than_hon_per_point))
	b.add("Ngự thú level %d" % lv, float(lv) * float(t.per_skill_level))
	if has_craft_beasts(c):
		b.add("craft:beasts", float(t.get("craft_beasts_bonus", 0.05)))
	b.clamp_to(t_min, t_max_pre, "pre-modifier clamp")

	var p_raw: float = b.total
	var s_tame: float = sheet.total("taming_chance")
	if s_tame > 0.0:
		var pos_after: float = 1.0 - (1.0 - p_raw) / (1.0 + s_tame / 100.0)
		b.add("taming_chance (+%.1f)" % s_tame, pos_after - p_raw)
	elif s_tame < 0.0:
		b.add("taming_chance (%.1f)" % s_tame, s_tame / 100.0)
	b.clamp_to(t_min, t_max)
	return b


## True iff [param c] already has at least one combat-active living companion (beast or deployed non-dormant colony).
## Used by Capability #17 (Beast Soul Union) Blind-ambush auto-bench safety guard (Rule 6 & Rule 11).
func has_any_active_companion(c: Character) -> bool:
	if c == null:
		return false
	for b in owned(c):
		if bool(b.get("active_in_combat", true)):
			return true
	var cols: Variant = c.get("insect_colonies")
	if cols is Array:
		for raw_col in cols as Array:
			if raw_col is Dictionary:
				var cd: Dictionary = raw_col as Dictionary
				if str(cd.get("mode", "")) != "dormant" and int(cd.get("deploy_count", 0)) > 0:
					return true
	return false


## Rolls to tame a defeated wild beast (`AC-SB-02`, Rule 6, `ADR-0002`).
## Refuses higher-realm wild beasts (`beast.realm_index > c.realm_index`) and full Beast Slots with `0` RNG draws.
## When [param ctx] supplies `"game_seed"`, rolls deterministically on [method tame_stream_key]
## (`"%d:beast_tame:%d:%s:%s"`) without drawing from [param rng]. Optional [param ctx] keys:
## `game_seed: int`, `season_index: int`, `fight_seed` / `event_id` (int or String),
## `roll_override: float`, `codex: Codex`, `tree: DaoDoTree`, `cheated: bool`, `year: int`.
func try_tame(
	c: Character,
	sheet: StatSheet,
	rng: RandomNumberGenerator,
	beast_id: String,
	ctx: Dictionary = {}
) -> Dictionary:
	var rec: Dictionary = _db.get_record("people", beast_id)
	if rec.is_empty() or not bool(rec.get("is_beast", false)) or not bool(rec.get("alive", false)) or str(rec.get("owner_id", "")) != "":
		return {"ok": false, "tamed": false, "reason": "not_eligible", "draws": 0, "message": ""}

	if int(rec.get("realm_index", 0)) > c.realm_index:
		return {
			"ok": false,
			"tamed": false,
			"reason": "realm_too_high",
			"draws": 0,
			"message": "%s is beyond your realm and cannot be tamed." % str(rec.get("name", beast_id)),
		}

	var tree: DaoDoTree = ctx.get("tree", null) as DaoDoTree
	var cap: int = beast_slots_total(c, sheet, tree)
	if owned(c).size() >= cap:
		return {
			"ok": false,
			"tamed": false,
			"reason": "slots_full",
			"draws": 0,
			"message": "%s flees; you cannot keep more linh thú (limit %d)." % [str(rec.get("name", beast_id)), cap],
		}

	var cb: Breakdown = tame_chance(c, sheet, beast_id)
	var chance: float = cb.total
	var game_seed: int = int(ctx.get("game_seed", 0))
	var season_idx: int = int(ctx.get("season_index", 0))
	var src_key: Variant = ctx.get("fight_seed", ctx.get("event_id", ctx.get("fight_seed_or_event_id", 0)))
	var stream_key: String = tame_stream_key(game_seed, season_idx, src_key, beast_id)

	var roll: float = 0.0
	if ctx.has("roll_override"):
		roll = float(ctx.roll_override)
	elif ctx.has("game_seed") or rng == null:
		roll = RngUtils.keyed_rng(stream_key).randf()
	else:
		roll = rng.randf()

	if roll >= chance:
		return {
			"ok": true,
			"tamed": false,
			"chance": chance,
			"roll": roll,
			"stream_key": stream_key,
			"draws": 1,
			"breakdown": cb,
			"message": "%s escapes into the wilds (tame %.0f%%, roll %.0f)." % [str(rec.get("name", beast_id)), chance * 100.0, roll * 100.0],
		}

	var tame_res: Dictionary = tame(c, beast_id, ctx)
	return {
		"ok": true,
		"tamed": true,
		"beast_id": beast_id,
		"chance": chance,
		"roll": roll,
		"stream_key": stream_key,
		"draws": 1,
		"breakdown": cb,
		"codex_entry": str(tame_res.get("codex_entry", "")),
		"auto_benched": bool(tame_res.get("auto_benched", false)),
		"message": "%s bows its head: it is your linh thú now (tame %.0f%%, roll %.0f)." % [str(rec.get("name", beast_id)), chance * 100.0, roll * 100.0],
	}


## Makes an existing wild beast record belong to [param c] without rolling, initializing all v2 fields,
## applying Cap #17 auto-bench safety, awarding `xp_per_tame` (`60.0`), and recording to `Codex.BOOK_BEASTS`
## when `ctx.codex` is provided.
func tame(c: Character, beast_id: String, ctx: Dictionary = {}) -> Dictionary:
	var rec: Dictionary = _db.get_record("people", beast_id)
	if rec.is_empty() or not bool(rec.get("is_beast", false)):
		return {"ok": false, "message": "No beast %s." % beast_id}
	var cfg: Dictionary = config()
	var already_active: bool = has_any_active_companion(c)
	var auto_benched: bool = c.has_capability(17) and already_active
	var tags: Array = beast_tags(rec)
	var fid: String = beast_family_id(_gd, rec)
	if fid != "":
		rec["family_id"] = fid
	if not tags.is_empty():
		rec["tags"] = tags

	rec["owner_id"] = c.id
	rec["loyalty"] = int(cfg.loyalty.start)
	rec["location_id"] = c.location_id
	rec["tu_vi"] = 0.0
	rec["is_natal"] = false
	rec["bond_years"] = 0.0
	rec["injured_seasons"] = 0
	rec["injured_this_season"] = false
	rec["hatched_this_season"] = false
	rec["advance_insight_pp"] = 0.0
	rec["active_in_combat"] = not auto_benched
	if not rec.has("nickname"):
		rec["nickname"] = ""
	if not c.beasts.has(beast_id):
		c.beasts.append(beast_id)
	c.add_skill_xp(str(cfg.skill), float(cfg.xp_per_tame), float(cfg.xp_per_level), int(cfg.max_level))

	var codex_entry: String = _record_beast_codex(c, rec, ctx)
	return {
		"ok": true,
		"beast_id": beast_id,
		"codex_entry": codex_entry,
		"auto_benched": auto_benched,
		"message": "%s is now your linh thú." % str(rec.get("name", beast_id)),
	}


## Hatches an owned `beast_egg` item (`egg_item_id`) into a living owned Spirit Beast (Rule 6, AC-SB-16, AC-SB-18).
## Refuses in `0` seasons if the item is not an owned unreserved `beast_egg`, if `egg.realm_index > c.realm_index`,
## or if `owned(c).size() >= beast_slots_total`. On success, consumes the egg (`1` season), spawns a beast at
## `stage = 0, loyalty = 85, hatched_this_season = true` (honoring juvenile mount maturation and Cap #17 auto-bench),
## awards `xp_per_hatch_beast` (`60.0`), and records `"family:" + family_id` to `Codex.BOOK_BEASTS`.
func hatch_beast(c: Character, sheet: StatSheet, egg_item_id: String, ctx: Dictionary = {}) -> Dictionary:
	var egg: Dictionary = _db.get_record("items", egg_item_id)
	if egg.is_empty() or str(egg.get("owner_id", "")) != c.id or str(egg.get("kind", "")) != "beast_egg":
		return {"ok": false, "seasons_spent": 0, "reason": "invalid_egg", "message": "Invalid beast egg."}
	if bool(egg.get("reserved", false)):
		return {"ok": false, "seasons_spent": 0, "reason": "reserved", "message": "That egg is currently reserved."}

	var egg_realm: int = clampi(int(egg.get("realm_index", 0)), 0, maxi(0, _gd.realms().size() - 1))
	if egg_realm > c.realm_index:
		return {
			"ok": false,
			"seasons_spent": 0,
			"reason": "realm_too_high",
			"message": "Cannot hatch a higher-realm Spirit Beast egg.",
		}

	var tree: DaoDoTree = ctx.get("tree", null) as DaoDoTree
	var cap: int = beast_slots_total(c, sheet, tree)
	if owned(c).size() >= cap:
		return {
			"ok": false,
			"seasons_spent": 0,
			"reason": "slots_full",
			"message": "No free Spirit Beast slots (limit %d)." % cap,
		}

	var cfg: Dictionary = config()
	var fid: String = str(egg.get("family_id", ""))
	var fams: Dictionary = cfg.get("beast_families", {})
	var fdef: Dictionary = fams.get(fid, {}) if fams.has(fid) else {}
	var elem: String = str(egg.get("element", fdef.get("default_element", "phong")))
	var species: String = str(egg.get("species", fdef.get("name_vi", fdef.get("name", fid))))
	var beast_name: String = str(ctx.get("name", species if species != "" else "Linh Thú"))

	# Build juvenile tags without premature "mount"; sync_mount_maturation grants "mount" when threshold is met.
	var btags: Array = []
	for raw_tg in Array(fdef.get("tags", [])):
		var ts: String = str(raw_tg)
		if ts != "" and ts != "mount" and not btags.has(ts):
			btags.append(ts)
	if not btags.has("companion"):
		btags.append("companion")

	var lc := LinhCan.new()
	var default_purity: float = float(_gd.attributes().get("linh_can", {}).get("purity_mean", 60.0))
	if _gd.element_cycle().has(elem):
		lc.elements[elem] = default_purity
	elif elem != "":
		lc.variants[elem] = default_purity

	var already_active: bool = has_any_active_companion(c)
	var auto_benched: bool = c.has_capability(17) and already_active

	var rec := {
		"name": beast_name,
		"gender": "male",
		"age": 0.0,
		"alive": true,
		"is_player": false,
		"is_beast": true,
		"archetype": "yeu_thu",
		"sect_id": "",
		"traits": [],
		"attitude": 0,
		"thien_phu": {"khi_van": 50},
		"hatched": true,
		"species": species,
		"family_id": fid,
		"tags": btags,
		"realm_index": egg_realm,
		"stage": 0,
		"level": Ladder.stage_first_level(_gd, egg_realm, 0),
		"tu_vi": 0.0,
		"linh_can": lc.to_dict(),
		"root": {"elements": lc.elements.duplicate(), "variants": lc.variants.duplicate()},
		"combat": {"strikes": elem, "power_share": float(cfg.get("beast_base_share", 0.35))},
		"owner_id": c.id,
		"location_id": c.location_id,
		"loyalty": int(cfg.loyalty.get("hatch_start", 85)),
		"is_natal": false,
		"bond_years": 0.0,
		"injured_seasons": 0,
		"injured_this_season": false,
		"hatched_this_season": true,
		"advance_insight_pp": 0.0,
		"active_in_combat": not auto_benched,
		"nickname": "",
		"tree_baseline": DaoDoTree.BASELINE,
		"created_by": "hatch",
	}
	sync_mount_maturation(_gd, rec)

	var beast_id: String = _db.add("people", rec)
	c.beasts.append(beast_id)
	_db.remove("items", egg_item_id)
	c.add_skill_xp(str(cfg.skill), float(cfg.get("xp_per_hatch_beast", 60.0)), float(cfg.xp_per_level), int(cfg.max_level))
	var codex_entry: String = _record_beast_codex(c, _db.get_record("people", beast_id), ctx)

	return {
		"ok": true,
		"seasons_spent": 1,
		"beast_id": beast_id,
		"family_id": fid,
		"codex_entry": codex_entry,
		"auto_benched": auto_benched,
		"message": "%s hatches from the egg and bonds with you." % beast_name,
	}


func _record_beast_codex(c: Character, rec: Dictionary, ctx: Dictionary) -> String:
	var cast_key: String = str(rec.get("cast_key", rec.get("key", "")))
	var fid: String = beast_family_id(_gd, rec)
	var entry_id: String = cast_key if cast_key != "" else (("family:" + fid) if fid != "" else "")
	var codex_v: Variant = ctx.get("codex", null)
	if codex_v is Codex and entry_id != "":
		(codex_v as Codex).record(
			Codex.BOOK_BEASTS,
			entry_id,
			CodexStore.LEVEL_KNOWN,
			c,
			bool(ctx.get("cheated", false)),
			int(ctx.get("year", 0))
		)
	return entry_id


# --- AC-2: Deterministic Beast Advancement (`advance_beast`) --------------------------------

## Canonical keyed RNG stream string for Beast Advancement (`ADR-0002`, Rule 10, AC-SB-04).
static func advance_stream_key(game_seed: int, season_index: int, beast_id: String, target_r: int) -> String:
	return "%d:beast_advance:%d:%s:%d" % [game_seed, season_index, beast_id, target_r]


## Companion-input valuation of an herb item (Rule 6 & Rule 8, AC-SB-04, AC-SB-17):
## `max(1, floor(base_value * min(1.0, E(age))))`. Prevents both aged-herb inflation and immature over-credit.
static func herb_credit(gd: GameData, item: Dictionary) -> int:
	var tpl: String = str(item.get("template", ""))
	var hdef: Dictionary = gd.herb(tpl)
	var base_v: float = float(hdef.get("base_value", item.get("base_value", 1)))
	var age: float = float(item.get("age", 0.0))
	var eq: float = ItemFactory.equivalents_at(gd, tpl, age)
	return maxi(1, int(floor(base_v * minf(1.0, eq))))


## Counts living owned Spirit Beasts whose `realm_index > c.realm_index` (Rule 5 single `+1` cap).
## Counts ALL living `+1` beasts (Natal, peacefully unbound, or inherited) to close the Peaceful Unbinding exploit.
func count_cross_realm_beasts(c: Character) -> int:
	var n: int = 0
	for b in owned(c):
		if int(b.get("realm_index", 0)) > c.realm_index:
			n += 1
	return n


## True iff [param beast_id] is the sole combat-active companion of [param c] (for Cap #17 eligibility).
func is_sole_active_companion(c: Character, beast_id: String) -> bool:
	var found_self: bool = false
	for b in owned(c):
		if bool(b.get("active_in_combat", true)):
			if str(b.get("id", "")) == beast_id:
				found_self = true
			else:
				return false
	if not found_self:
		return false
	var cols: Variant = c.get("insect_colonies")
	if cols is Array:
		for raw_col in cols as Array:
			if raw_col is Dictionary:
				var cd: Dictionary = raw_col as Dictionary
				if str(cd.get("mode", "")) != "dormant" and int(cd.get("deploy_count", 0)) > 0:
					return false
	return true


## Maximum major realm index [param rec] may advance to under Rule 5 & Rule 7.
func max_allowed_realm_for(c: Character, beast_id: String, rec: Dictionary) -> int:
	var max_realm: int = maxi(0, _gd.realms().size() - 1)
	var can_cross: bool = bool(rec.get("is_natal", false)) or (c.has_capability(17) and is_sole_active_companion(c, beast_id))
	if can_cross:
		return mini(max_realm, c.realm_index + 1)
	return mini(max_realm, c.realm_index)


## Pre-modifier Beast Advancement probability `p_raw,adv` (F2, clamped to `[adv_min, adv_max_pre]`).
func advance_raw_chance(c: Character, beast_id: String) -> float:
	var rec: Dictionary = _db.get_record("people", beast_id)
	var cfg: Dictionary = config()
	var adv_base: Array = Array(cfg.get("adv_base", [0.0, 0.55, 0.45, 0.35, 0.25]))
	var target_r: int = clampi(int(rec.get("realm_index", 0)) + 1, 0, maxi(0, adv_base.size() - 1))
	var lv: int = c.skill_level(str(cfg.skill))
	var primary_el: String = beast_primary_element(_gd, rec)
	var elem_match: float = elem_match_purity(_gd, c, primary_el)
	var insight_pp: float = maxf(0.0, float(rec.get("advance_insight_pp", 0.0)))

	var raw: float = float(adv_base[target_r])
	raw += float(lv) * float(cfg.get("adv_per_skill_level", 0.04))
	raw += elem_match * float(cfg.get("adv_elem_match_per_purity", 0.0015))
	raw += insight_pp / 100.0
	if has_craft_beasts(c):
		raw += float(cfg.get("adv_craft_beasts_bonus", 0.05))
	if target_r > c.realm_index:
		raw -= float(cfg.get("adv_cross_realm_penalty", 0.15))
	return clampf(raw, float(cfg.get("adv_min", 0.10)), float(cfg.get("adv_max_pre", 0.90)))


## Itemized [Breakdown] of active Beast Advancement probability `advance_chance` (F2, AC-SB-02, AC-SB-04).
func advance_chance(c: Character, sheet: StatSheet, beast_id: String) -> Breakdown:
	var rec: Dictionary = _db.get_record("people", beast_id)
	var cfg: Dictionary = config()
	var adv_base: Array = Array(cfg.get("adv_base", [0.0, 0.55, 0.45, 0.35, 0.25]))
	var target_r: int = clampi(int(rec.get("realm_index", 0)) + 1, 0, maxi(0, adv_base.size() - 1))
	var lv: int = c.skill_level(str(cfg.skill))
	var primary_el: String = beast_primary_element(_gd, rec)
	var elem_match: float = elem_match_purity(_gd, c, primary_el)
	var insight_pp: float = maxf(0.0, float(rec.get("advance_insight_pp", 0.0)))
	var p_min: float = float(cfg.get("adv_min", 0.10))
	var p_max_pre: float = float(cfg.get("adv_max_pre", 0.90))
	var p_max: float = float(cfg.get("adv_max", 0.95))

	var b := Breakdown.new("Beast advancement chance")
	b.base("Target realm %d base" % target_r, float(adv_base[target_r]))
	if lv > 0:
		b.add("Ngự thú level %d" % lv, float(lv) * float(cfg.get("adv_per_skill_level", 0.04)))
	if elem_match > 0.0:
		b.add("Element match (%s %.1f)" % [primary_el, elem_match], elem_match * float(cfg.get("adv_elem_match_per_purity", 0.0015)))
	if insight_pp > 0.0:
		b.add("Failure insight (+%.0f pp)" % insight_pp, insight_pp / 100.0)
	if has_craft_beasts(c):
		b.add("craft:beasts", float(cfg.get("adv_craft_beasts_bonus", 0.05)))
	if target_r > c.realm_index:
		b.add("Cross-realm (+1) penalty", -float(cfg.get("adv_cross_realm_penalty", 0.15)))
	b.clamp_to(p_min, p_max_pre, "pre-modifier clamp")

	var p_raw: float = b.total
	var s_tame: float = sheet.total("taming_chance")
	var pen: int = pen_eff_here(_gd, _db, c)
	var pen_pts: float = float(pen) * float(cfg.get("adv_pen_taming_per_level", 4.0))
	var pos_pts: float = maxf(0.0, s_tame) + pen_pts
	if pos_pts > 0.0:
		var pos_after: float = 1.0 - (1.0 - p_raw) / (1.0 + pos_pts / 100.0)
		b.add("Failure divider (+%.1f)" % pos_pts, pos_after - p_raw)
	if s_tame < 0.0:
		b.add("taming_chance (%.1f)" % s_tame, s_tame / 100.0)
	b.clamp_to(p_min, p_max)
	return b


## Pure validation of [param material_selection] (`Array` of item IDs or `{id, qty}` / `{id, take}` dicts)
## for advancing [param beast_rec] to [param target_r] (Rule 6, AC-SB-04). Zero WorldDB mutations, zero RNG draws.
func validate_advance_materials(c: Character, beast_rec: Dictionary, target_r: int, material_selection: Array) -> Dictionary:
	var cfg: Dictionary = config()
	var v_core_arr: Array = Array(cfg.get("v_core", [0, 80, 240, 800, 2800]))
	var min_r_arr: Array = Array(cfg.get("min_rarity", [0, 2, 3, 4, 5]))
	var v_req: int = int(v_core_arr[clampi(target_r, 0, maxi(0, v_core_arr.size() - 1))])
	var min_r: int = int(min_r_arr[clampi(target_r, 0, maxi(0, min_r_arr.size() - 1))])
	var bt_herbs: Array = Market.breakthrough_main_herbs(_gd)
	var allowed_els: Dictionary = allowed_advance_elements(_gd, beast_rec)

	var taken_by_id: Dictionary = {}
	var v_total: int = 0
	var has_catalyst: bool = false

	for raw in material_selection:
		var iid: String = ""
		var take: int = 1
		if raw is String:
			iid = raw
			take = 1
		elif raw is Dictionary:
			var ed: Dictionary = raw as Dictionary
			iid = str(ed.get("id", ""))
			take = int(ed.get("take", ed.get("qty", 1)))
		else:
			return {"ok": false, "reason": "invalid_entry", "message": "Invalid material entry."}

		if iid == "" or take <= 0:
			return {"ok": false, "reason": "invalid_qty", "message": "Material entry must specify a valid id and positive quantity."}

		var it: Dictionary = _db.get_record("items", iid)
		if it.is_empty() or str(it.get("owner_id", "")) != c.id:
			return {"ok": false, "reason": "not_owned", "message": "Item %s is not in your inventory." % iid}

		var kind: String = str(it.get("kind", ""))
		if kind != "material" and kind != "herb":
			return {"ok": false, "reason": "invalid_kind", "message": "Only materials and herbs can be used for Beast Advancement."}
		if bool(it.get("bound", false)):
			return {"ok": false, "reason": "bound_item", "message": "Bound items cannot be consumed for Beast Advancement."}
		if bool(it.get("reserved", false)):
			return {"ok": false, "reason": "reserved_item", "message": "Reserved items cannot be consumed for Beast Advancement."}

		var stack_qty: int = maxi(1, int(it.get("qty", 1)))
		var accum: int = int(taken_by_id.get(iid, 0)) + take
		if accum > stack_qty:
			return {"ok": false, "reason": "qty_exceeds_stack", "message": "Requested quantity exceeds available stack."}
		taken_by_id[iid] = accum

		var item_r: int = ItemRarity.of(_gd, it)
		if item_r < min_r:
			return {"ok": false, "reason": "low_rarity", "message": "Requires ItemRarity >= %d (got %d)." % [min_r, item_r]}

		if kind == "material":
			var tpl: String = str(it.get("template", ""))
			if tpl == FORBIDDEN_MATERIAL_ID:
				return {"ok": false, "reason": "forbidden_material", "message": "linh_thach_khoang cannot be used for Beast Advancement."}
			var mdef: Dictionary = _gd.material(tpl)
			if mdef.is_empty():
				return {"ok": false, "reason": "unknown_material", "message": "Unknown material %s." % tpl}
			var rk: String = str(mdef.get("resource_kind", ""))
			var mel: String = str(mdef.get("element", ""))
			if rk == "beast":
				has_catalyst = true
			elif mel == "" or not allowed_els.has(mel):
				return {"ok": false, "reason": "element_mismatch", "message": "Material %s does not match the beast's element." % tpl}
			var unit_v: int = maxi(1, int(mdef.get("base_value", it.get("value", 1))))
			v_total += take * unit_v
		else:
			if int(it.get("plot", -1)) >= 0:
				return {"ok": false, "reason": "planted_herb", "message": "Planted herbs cannot be consumed for Beast Advancement."}
			var tpl: String = str(it.get("template", ""))
			if bt_herbs.has(tpl):
				return {"ok": false, "reason": "breakthrough_herb", "message": "Breakthrough main herbs cannot be consumed for Beast Advancement."}
			var hdef: Dictionary = _gd.herb(tpl)
			if hdef.is_empty():
				return {"ok": false, "reason": "unknown_herb", "message": "Unknown herb %s." % tpl}
			var h_els: Array = ItemFactory.herb_elements(hdef)
			var el_ok: bool = false
			for he in h_els:
				if allowed_els.has(str(he)):
					el_ok = true
					break
			if not el_ok:
				return {"ok": false, "reason": "element_mismatch", "message": "Herb %s does not match the beast's element." % tpl}
			var unit_v: int = herb_credit(_gd, it)
			v_total += take * unit_v

	if not has_catalyst:
		return {
			"ok": false,
			"reason": "missing_beast_catalyst",
			"v_total": v_total,
			"v_req": v_req,
			"message": "Requires at least 1 beast-class catalyst material.",
		}
	if v_total < v_req:
		return {
			"ok": false,
			"reason": "insufficient_value",
			"v_total": v_total,
			"v_req": v_req,
			"message": "Submitted materials credit %d, requiring at least %d." % [v_total, v_req],
		}
	return {
		"ok": true,
		"reason": "",
		"v_total": v_total,
		"v_req": v_req,
		"taken_by_id": taken_by_id,
	}


## Executes active 1-season deterministic **Beast Advancement** (*Thú Đột Phá*, Rule 6, AC-SB-04).
## Refuses in `0` seasons (consuming `0` items, `0` stones, `0` RNG draws) if any gate fails:
## ownership, `stage == 3`, `injured_seasons == 0`, `target_r <= max_allowed_realm`,
## Rule 5 single living `+1` Spirit Beast cap, upfront `c.linh_thach >= beast_advance_fuel`, or
## [method validate_advance_materials]. Rolls on `"%d:beast_advance:%d:%s:%d"`.
func advance_beast(
	c: Character,
	sheet: StatSheet,
	beast_id: String,
	material_selection: Array,
	ctx: Dictionary = {}
) -> Dictionary:
	var rec: Dictionary = _db.get_record("people", beast_id)
	if rec.is_empty() or not bool(rec.get("is_beast", false)) or not bool(rec.get("alive", false)) or str(rec.get("owner_id", "")) != c.id or not c.beasts.has(beast_id):
		return {"ok": false, "seasons_spent": 0, "reason": "not_owned", "draws": 0, "message": "Beast is not an active owned Spirit Beast."}

	var cfg: Dictionary = config()
	var max_stage: int = int(cfg.get("max_stage", 3))
	if int(rec.get("stage", 0)) < max_stage:
		return {"ok": false, "seasons_spent": 0, "reason": "stage_not_peak", "draws": 0, "message": "Beast must reach Great Perfection (stage %d) to advance." % max_stage}
	if int(rec.get("injured_seasons", 0)) > 0:
		return {"ok": false, "seasons_spent": 0, "reason": "injured", "draws": 0, "message": "An injured Spirit Beast cannot attempt advancement."}

	var max_realm: int = maxi(0, _gd.realms().size() - 1)
	var cur_r: int = int(rec.get("realm_index", 0))
	var target_r: int = cur_r + 1
	if target_r > max_realm:
		return {"ok": false, "seasons_spent": 0, "reason": "max_realm", "draws": 0, "message": "Beast has already reached the highest realm."}

	var allowed_r: int = max_allowed_realm_for(c, beast_id, rec)
	if target_r > allowed_r:
		return {"ok": false, "seasons_spent": 0, "reason": "realm_cap", "draws": 0, "message": "Beast cannot advance above your realm without a Natal contract or Beast Soul Union."}

	if target_r > c.realm_index and count_cross_realm_beasts(c) >= 1:
		return {
			"ok": false,
			"seasons_spent": 0,
			"reason": "cross_realm_beast_cap",
			"draws": 0,
			"message": "You already command a cross-realm Spirit Beast — break through yourself before elevating another.",
		}

	var fuel: int = advance_fuel(c, target_r)
	if c.linh_thach < fuel:
		return {
			"ok": false,
			"seasons_spent": 0,
			"reason": "insufficient_stones",
			"fuel": fuel,
			"draws": 0,
			"message": "Requires %d spirit stones for advancement fuel." % fuel,
		}

	var mat_check: Dictionary = validate_advance_materials(c, rec, target_r, material_selection)
	if not bool(mat_check.get("ok", false)):
		return {
			"ok": false,
			"seasons_spent": 0,
			"reason": str(mat_check.get("reason", "invalid_materials")),
			"v_total": int(mat_check.get("v_total", 0)),
			"v_req": int(mat_check.get("v_req", 0)),
			"draws": 0,
			"message": str(mat_check.get("message", "Invalid advancement materials.")),
		}

	# All gates passed: deduct fuel via MoneyLedger ("craft_fuel") and consume validated items.
	MoneyLedger.player_pay(_db, c, "", fuel, "craft_fuel")
	var taken_by_id: Dictionary = mat_check.taken_by_id
	for iid in taken_by_id:
		var it: Dictionary = _db.get_record("items", str(iid))
		var left: int = int(it.get("qty", 1)) - int(taken_by_id[iid])
		if left <= 0:
			_db.remove("items", str(iid))
		else:
			it["qty"] = left

	var cb: Breakdown = advance_chance(c, sheet, beast_id)
	var chance: float = cb.total
	var game_seed: int = int(ctx.get("game_seed", 0))
	var season_idx: int = int(ctx.get("season_index", 0))
	var stream_key: String = advance_stream_key(game_seed, season_idx, beast_id, target_r)
	var roll: float = float(ctx.roll_override) if ctx.has("roll_override") else RngUtils.keyed_rng(stream_key).randf()

	if roll < chance:
		rec["realm_index"] = target_r
		rec["stage"] = 0
		rec["level"] = Ladder.stage_first_level(_gd, target_r, 0)
		rec["tu_vi"] = 0.0
		rec["advance_insight_pp"] = 0.0
		var mount_unlocked: bool = sync_mount_maturation(_gd, rec)
		var xp_arr: Array = Array(cfg.get("xp_per_advance", [0, 80, 160, 320, 600]))
		var xp_gain: float = float(xp_arr[clampi(target_r, 0, maxi(0, xp_arr.size() - 1))])
		c.add_skill_xp(str(cfg.skill), xp_gain, float(cfg.xp_per_level), int(cfg.max_level))
		return {
			"ok": true,
			"success": true,
			"seasons_spent": 1,
			"beast_id": beast_id,
			"target_realm": target_r,
			"fuel_paid": fuel,
			"v_total": int(mat_check.v_total),
			"chance": chance,
			"roll": roll,
			"stream_key": stream_key,
			"draws": 1,
			"xp_gained": xp_gain,
			"mount_unlocked": mount_unlocked,
			"breakdown": cb,
			"message": "%s breaks through to %s!" % [str(rec.get("name", beast_id)), str(_gd.realm(target_r).get("name", ""))],
		}

	# Safe failure: beast never dies, becomes injured (2 seasons) with injured_this_season guard, gains +15 pp insight (cap 45).
	rec["alive"] = true
	rec["injured_seasons"] = maxi(int(rec.get("injured_seasons", 0)), int(cfg.get("adv_fail_injured_seasons", 2)))
	rec["injured_this_season"] = true
	var step_pp: float = float(cfg.get("adv_insight_step_pp", 15.0))
	var cap_pp: float = float(cfg.get("adv_insight_cap_pp", 45.0))
	var new_insight: float = minf(cap_pp, float(rec.get("advance_insight_pp", 0.0)) + step_pp)
	rec["advance_insight_pp"] = new_insight
	return {
		"ok": true,
		"success": false,
		"seasons_spent": 1,
		"beast_id": beast_id,
		"target_realm": target_r,
		"fuel_paid": fuel,
		"v_total": int(mat_check.v_total),
		"chance": chance,
		"roll": roll,
		"stream_key": stream_key,
		"draws": 1,
		"insight_pp": new_insight,
		"breakdown": cb,
		"message": "%s fails advancement and is injured for %d seasons (+%.0f%% insight)." % [str(rec.get("name", beast_id)), int(rec["injured_seasons"]), new_insight],
	}


# --- AC-3: Blood-Soul Contract (Natal), Peaceful Unbinding, Severance, & `tend_beast` -------

## Returns the living Natal Spirit Beast record of [param c], or `{}` if none is bound.
func natal_beast(c: Character) -> Dictionary:
	for b in owned(c):
		if bool(b.get("is_natal", false)):
			return b
	return {}


## Uncapped Natal bond multiplier percentage `natal_bond_pct = 5.0 * sqrt(max(0, bond_years))` (F3, Rule 7, AC-SB-05).
## Returns `0.0` for non-Natal beasts.
static func natal_bond_pct(gd: GameData, rec: Dictionary) -> float:
	if rec.is_empty() or not bool(rec.get("is_natal", false)):
		return 0.0
	var k: float = float(gd.file("creatures_linh_thu").get("natal_bond_k", 5.0)) if gd != null else 5.0
	return k * sqrt(maxf(0.0, float(rec.get("bond_years", 0.0))))


## Loyalty floor for [param rec] (`50` if Natal, `30` under Cap #16, `0` otherwise; Rule 6 & Rule 7).
func loyalty_floor(c: Character, rec: Dictionary) -> int:
	var cfg: Dictionary = config()
	if bool(rec.get("is_natal", false)):
		return int(cfg.loyalty.get("natal_floor", 50))
	if c.has_capability(16):
		return int(_gd.capability(16).get("params", {}).get("loyalty_floor", 30))
	return 0


## Forges a lifelong **Blood-Soul Contract** (*Huyết Khế*) binding [param beast_id] as [param c]'s Natal Spirit Beast
## (`1` season, `0` stones; Rule 7, AC-SB-05). Refuses in `0` seasons if `loyalty < 70` or a Natal beast is already active.
func bind_natal_beast(c: Character, beast_id: String) -> Dictionary:
	var rec: Dictionary = _db.get_record("people", beast_id)
	if rec.is_empty() or not bool(rec.get("is_beast", false)) or not bool(rec.get("alive", false)) or str(rec.get("owner_id", "")) != c.id or not c.beasts.has(beast_id):
		return {"ok": false, "seasons_spent": 0, "reason": "not_owned", "message": "Beast is not an owned Spirit Beast."}
	if bool(rec.get("is_natal", false)):
		return {"ok": false, "seasons_spent": 0, "reason": "already_natal", "message": "That Spirit Beast is already your Natal Beast."}
	if not natal_beast(c).is_empty():
		return {"ok": false, "seasons_spent": 0, "reason": "natal_slot_occupied", "message": "You already have an active Natal Spirit Beast."}
	var min_loy: int = int(config().loyalty.get("natal_bind_min", 70))
	if int(rec.get("loyalty", 0)) < min_loy:
		return {
			"ok": false,
			"seasons_spent": 0,
			"reason": "loyalty_too_low",
			"message": "Requires loyalty >= %d to forge a Blood-Soul Contract." % min_loy,
		}
	rec["is_natal"] = true
	rec["bond_years"] = 0.0
	return {
		"ok": true,
		"seasons_spent": 1,
		"beast_id": beast_id,
		"message": "%s is now bound as your Natal Spirit Beast." % str(rec.get("name", beast_id)),
	}


## Safely dissolves the Blood-Soul Contract on [param beast_id] while keeping the beast owned (`1` season; Rule 7, AC-SB-05).
## Clears `is_natal = false, bond_years = 0.0`, inflicts `+5` Heart Demon via [method CharacterRules.add_tam_ma],
## and incurs `0` `tu_vi` loss. A living `+1` realm beast still counts toward Rule 5's single-`+1` Spirit Beast cap.
func unbind_natal_beast(c: Character, sheet: StatSheet, beast_id: String) -> Dictionary:
	var rec: Dictionary = _db.get_record("people", beast_id)
	if rec.is_empty() or not bool(rec.get("is_beast", false)) or not bool(rec.get("alive", false)) or str(rec.get("owner_id", "")) != c.id or not c.beasts.has(beast_id):
		return {"ok": false, "seasons_spent": 0, "reason": "not_owned", "message": "Beast is not an owned Spirit Beast."}
	if not bool(rec.get("is_natal", false)):
		return {"ok": false, "seasons_spent": 0, "reason": "not_natal", "message": "That Spirit Beast is not your Natal Beast."}
	rec["is_natal"] = false
	rec["bond_years"] = 0.0
	var eff_sheet: StatSheet = sheet if sheet != null else StatSheet.build(c, _gd, _db, null)
	var delta_tm: float = float(config().get("natal_peaceful_tam_ma", 5.0))
	var applied_tm: float = CharacterRules.add_tam_ma(c, _gd, eff_sheet, delta_tm)
	return {
		"ok": true,
		"seasons_spent": 1,
		"beast_id": beast_id,
		"tam_ma_added": applied_tm,
		"tu_vi_lost": 0.0,
		"message": "You peacefully unbind %s (+%.1f Heart Demon)." % [str(rec.get("name", beast_id)), applied_tm],
	}


## Releases [param beast_id] into the wilds (`0` seasons; Rule 7, AC-SB-05, AC-SB-16).
## If Natal, executes Violent Severance (`+15` Heart Demon via [method CharacterRules.add_tam_ma] and `-10%`
## strictly on the current level/bottleneck `tu_vi` bar, never dropping a level or stage).
## Non-Natal release incurs `0` Heart Demon and `0` `tu_vi` loss.
func release_beast(c: Character, sheet: StatSheet, beast_id: String) -> Dictionary:
	if not c.beasts.has(beast_id):
		return {"ok": false, "seasons_spent": 0, "reason": "not_owned", "message": "%s is not your linh thú." % beast_id}
	var rec: Dictionary = _db.get_record("people", beast_id)
	var was_natal: bool = bool(rec.get("is_natal", false))
	var bname: String = str(rec.get("name", beast_id))
	if not rec.is_empty():
		rec["owner_id"] = ""
		rec["is_natal"] = false
		rec["bond_years"] = 0.0
		_db.put("people", rec)
	c.beasts.erase(beast_id)

	if not was_natal:
		return {
			"ok": true,
			"seasons_spent": 0,
			"was_natal": false,
			"tam_ma_added": 0.0,
			"tu_vi_lost": 0.0,
			"message": "You release %s into the wilds." % bname,
		}

	var sev: Dictionary = _apply_violent_severance(c, sheet)
	return {
		"ok": true,
		"seasons_spent": 0,
		"was_natal": true,
		"tam_ma_added": float(sev.tam_ma_added),
		"tu_vi_lost": float(sev.tu_vi_lost),
		"message": "Violent Blood-Soul Severance! You release %s (+%.1f Heart Demon, -%.1f tu vi)." % [bname, float(sev.tam_ma_added), float(sev.tu_vi_lost)],
	}


## Compatibility alias delegating to [method release_beast].
func release(c: Character, beast_id: String, sheet: StatSheet = null) -> Dictionary:
	return release_beast(c, sheet, beast_id)


## Handles an owned Spirit Beast's death (old age or lethal event; Rule 6 & Rule 7, AC-SB-05).
## Marks `alive = false`, clears `owner_id` / `is_natal`, removes from `c.beasts`, and applies Lethal Severance
## (`+15` Heart Demon, `-10%` current `tu_vi` bar, never dropping level/stage) if the beast was Natal.
func on_beast_death(c: Character, sheet: StatSheet, beast_id: String, cause: String = "old_age") -> Dictionary:
	var rec: Dictionary = _db.get_record("people", beast_id)
	if rec.is_empty():
		c.beasts.erase(beast_id)
		return {"ok": false, "was_natal": false, "tam_ma_added": 0.0, "tu_vi_lost": 0.0}
	var was_natal: bool = bool(rec.get("is_natal", false)) and str(rec.get("owner_id", "")) == c.id
	rec["alive"] = false
	rec["death_cause"] = cause
	rec["owner_id"] = ""
	rec["is_natal"] = false
	rec["bond_years"] = 0.0
	_db.mark_dead(beast_id)
	_db.put("people", rec)
	c.beasts.erase(beast_id)
	if not was_natal:
		return {"ok": true, "was_natal": false, "tam_ma_added": 0.0, "tu_vi_lost": 0.0}
	var sev: Dictionary = _apply_violent_severance(c, sheet)
	return {
		"ok": true,
		"was_natal": true,
		"tam_ma_added": float(sev.tam_ma_added),
		"tu_vi_lost": float(sev.tu_vi_lost),
	}


func _apply_violent_severance(c: Character, sheet: StatSheet) -> Dictionary:
	var cfg: Dictionary = config()
	var eff_sheet: StatSheet = sheet if sheet != null else StatSheet.build(c, _gd, _db, null)
	var delta_tm: float = float(cfg.get("natal_violent_tam_ma", 15.0))
	var applied_tm: float = CharacterRules.add_tam_ma(c, _gd, eff_sheet, delta_tm)
	var loss_frac: float = clampf(float(cfg.get("natal_violent_tu_vi_loss_frac", 0.10)), 0.0, 1.0)
	var before_tv: float = maxf(0.0, c.tu_vi)
	var after_tv: float = maxf(0.0, before_tv * (1.0 - loss_frac))
	c.tu_vi = after_tv
	return {"tam_ma_added": applied_tm, "tu_vi_lost": before_tv - after_tv}


## Treats an injured or low-loyalty owned Spirit Beast (`1` season; Rule 2, AC-SB-11b).
## Refuses in `0` seasons if `injured_seasons == 0 AND loyalty >= 70` or if `c.linh_thach < tend_cost`.
## Burns `tend_cost` via [method MoneyLedger.player_pay] (`"craft_fuel"`), clears `injured_seasons = 0`,
## and restores `+15` loyalty (capped at `100`).
func tend_beast(c: Character, beast_id: String) -> Dictionary:
	var rec: Dictionary = _db.get_record("people", beast_id)
	if rec.is_empty() or not bool(rec.get("is_beast", false)) or not bool(rec.get("alive", false)) or str(rec.get("owner_id", "")) != c.id or not c.beasts.has(beast_id):
		return {"ok": false, "seasons_spent": 0, "reason": "not_owned", "cost": 0, "message": "Beast is not an owned Spirit Beast."}

	var cfg: Dictionary = config()
	var healthy_min: int = int(cfg.loyalty.get("tend_healthy_min", 70))
	if int(rec.get("injured_seasons", 0)) <= 0 and int(rec.get("loyalty", 0)) >= healthy_min:
		return {
			"ok": false,
			"seasons_spent": 0,
			"reason": "already_healthy",
			"cost": 0,
			"message": "%s is already healthy and loyal." % str(rec.get("name", beast_id)),
		}

	var cost: int = tend_cost(c, rec)
	if c.linh_thach < cost:
		return {
			"ok": false,
			"seasons_spent": 0,
			"reason": "insufficient_stones",
			"cost": cost,
			"message": "Requires %d spirit stones to tend %s." % [cost, str(rec.get("name", beast_id))],
		}

	MoneyLedger.player_pay(_db, c, "", cost, "craft_fuel")
	rec["injured_seasons"] = 0
	rec["injured_this_season"] = false
	var gain: int = int(cfg.loyalty.get("tend_gain", 15))
	var max_loy: int = int(cfg.loyalty.get("max", 100))
	rec["loyalty"] = mini(max_loy, int(rec.get("loyalty", 0)) + gain)
	return {
		"ok": true,
		"seasons_spent": 1,
		"beast_id": beast_id,
		"cost": cost,
		"injured_seasons": 0,
		"loyalty": int(rec["loyalty"]),
		"message": "You tend %s (%d LT): fully healed, loyalty %d." % [str(rec.get("name", beast_id)), cost, int(rec["loyalty"])],
	}


# --- AC-4: Mount Travel Speed & Breakdown (StatSheet Phase 8) -------------------------------

## Selects the single highest-bonus living owned `"mount"` beast of [param c] that is uninjured
## (`injured_seasons == 0`) and loyal (`loyalty >= loyalty_min`, whether Active or Benched for combat).
## Pure read (never mutates [param db] or [param gd]). Returns `{}` when no eligible mount exists.
static func best_mount(c: Character, gd: GameData, db: WorldDB) -> Dictionary:
	if c == null or gd == null or db == null or c.beasts.is_empty():
		return {}
	var cfg: Dictionary = gd.file("creatures_linh_thu")
	var table: Array = Array(cfg.get("mount_travel_speed_pct", [15, 25, 35, 45, 55]))
	if table.is_empty():
		return {}
	var best: Dictionary = {}
	var best_pct: float = -1.0
	var best_r: int = -1
	var best_stage: int = -1
	var best_id: String = ""
	for raw_id in c.beasts:
		var bid: String = str(raw_id)
		var rec: Dictionary = db.get_record("people", bid)
		if rec.is_empty() or not bool(rec.get("alive", false)) or str(rec.get("owner_id", "")) != c.id:
			continue
		if not beast_tags(rec).has("mount"):
			continue
		if int(rec.get("injured_seasons", 0)) > 0:
			continue
		var min_loy: int = loyalty_min_for(gd, c.realm_index, rec)
		if int(rec.get("loyalty", 0)) < min_loy:
			continue
		var r_b: int = clampi(int(rec.get("realm_index", 0)), 0, table.size() - 1)
		var pct: float = float(table[r_b])
		var st: int = int(rec.get("stage", 0))
		var better: bool = pct > best_pct
		if not better and is_equal_approx(pct, best_pct):
			if r_b != best_r:
				better = r_b > best_r
			elif st != best_stage:
				better = st > best_stage
			else:
				better = best_id == "" or bid < best_id
		if better:
			best_pct = pct
			best_r = r_b
			best_stage = st
			best_id = bid
			best = {
				"id": bid,
				"name": str(rec.get("name", bid)),
				"realm_index": r_b,
				"stage": st,
				"bonus_pct": pct,
			}
	return best


## Itemized [Breakdown] of [param c]'s non-stacking mount `travel_speed_pct` bonus (Rule 6, AC-SB-06).
static func mount_bonus_breakdown(c: Character, gd: GameData, db: WorldDB) -> Breakdown:
	var best: Dictionary = best_mount(c, gd, db)
	var b := Breakdown.new("Mount travel speed (%)")
	if best.is_empty():
		b.base("No eligible mount", 0.0)
	else:
		b.base("Tọa kỵ: %s" % str(best.name), float(best.bonus_pct))
	return b


# --- Shared Owned Queries & Legacy Compatibility Helpers ------------------------------------

## Living owned beast records belonging to [param c].
func owned(c: Character) -> Array:
	var out: Array = []
	for id in c.beasts:
		var r: Dictionary = _db.get_record("people", str(id))
		if not r.is_empty() and bool(r.get("alive", false)):
			out.append(r)
	return out


## Total seasonal spirit stones to feed every living owned beast of [param c] (F4).
func feed_cost(c: Character) -> int:
	var total: int = 0
	for b in owned(c):
		total += beast_feed_season(c, b)
	return total


## Legacy feeding helper retained for backwards compatibility; `GameSession._pass_season()` now calls [method player_season] at Step 13b.
func feed(c: Character) -> Array:
	var cfg: Dictionary = config()
	var xp_fed: float = float(cfg.get("xp_per_season_fed", 3.0))
	var lines: Array = []
	for id in c.beasts.duplicate():
		var b: Dictionary = _db.get_record("people", str(id))
		if b.is_empty() or not bool(b.get("alive", false)):
			c.beasts.erase(id)
			lines.append("Your linh thú %s has died." % str(b.get("name", id)))
			continue
		var cost: int = beast_feed_season(c, b)
		if c.linh_thach >= cost:
			MoneyLedger.player_pay(_db, c, "", cost, "craft_fuel")
			b["loyalty"] = mini(int(b.get("loyalty", 0)) + int(cfg.loyalty.fed_gain), int(cfg.loyalty.max))
			c.add_skill_xp(str(cfg.skill), xp_fed, float(cfg.xp_per_level), int(cfg.max_level))
			continue
		var new_loy: int = int(b.get("loyalty", 0)) - int(cfg.loyalty.unfed_loss)
		var fl: int = loyalty_floor(c, b)
		b["loyalty"] = maxi(new_loy, fl)
		if int(b.loyalty) <= 0:
			b["owner_id"] = ""
			c.beasts.erase(id)
			lines.append("Unfed, %s turns wild and leaves you." % str(b.get("name", id)))
		else:
			lines.append("%s goes hungry (needs %d linh thạch): loyalty %d." % [str(b.get("name", id)), cost, int(b.loyalty)])
	return lines


# --- Step 13b Player Companion Tick & S6 Conserved NPC Upkeep (m1-sb-004) -------------------

## Natural lifespan (in years) for a Spirit Beast at [param realm_index], read from frozen
## `creatures_linh_thu.json` `beast_lifespan` (Rule 6, AC-SB-03, AC-SB-23).
static func beast_lifespan_for(gd: GameData, realm_index: int) -> float:
	if gd == null:
		return 150.0
	var cfg: Dictionary = gd.file("creatures_linh_thu")
	var arr: Array = Array(cfg.get("beast_lifespan", [150, 260, 650, 1400, 3000]))
	if arr.is_empty():
		return float(gd.realm(realm_index).get("lifespan", 120.0))
	return float(arr[clampi(realm_index, 0, arr.size() - 1)])


## Seasonal Spirit Beast cultivation growth `tu_vi_gain` (Formula F3, Rule 6):
## `beast_base_tu_vi[r] * (1.0 + 0.10*L + 0.003*max(0, Moc) + 0.12*pen_eff_here + 0.005*max(0, companion_health_pct))`.
func beast_growth_season(c: Character, sheet: StatSheet, beast_rec: Dictionary = {}) -> float:
	var cfg: Dictionary = config()
	var raw_base: Variant = cfg.get("beast_base_tu_vi", 10.0)
	var base_tv: float = 10.0
	if raw_base is Array and not (raw_base as Array).is_empty():
		var arr: Array = raw_base as Array
		var r_b: int = clampi(int(beast_rec.get("realm_index", 0)), 0, arr.size() - 1)
		base_tv = float(arr[r_b])
	else:
		base_tv = float(raw_base)
	var lv: int = c.skill_level(str(cfg.get("skill", "ngu_thu")))
	var moc: float = maxf(0.0, c.linh_can.purity("moc"))
	var pen: int = pen_eff_here(_gd, _db, c)
	var vit: float = maxf(0.0, sheet.total("companion_health_pct")) if sheet != null else 0.0
	var mult: float = 1.0
	mult += float(lv) * float(cfg.get("growth_per_skill_level", 0.10))
	mult += moc * float(cfg.get("growth_per_moc_purity", 0.003))
	mult += float(pen) * float(cfg.get("growth_per_pen_level", 0.12))
	mult += vit * float(cfg.get("growth_per_vitality_pct", 0.005))
	return base_tv * mult


## Executes Step 13b seasonal player companion upkeep, growth, aging, and rising-edge seclusion
## auto-stop detection strictly AFTER `WorldTicker.tick()` (`ADR-0014`, `AC-SB-03`, `AC-SB-09`, `AC-SB-14a`).
## Payment priority: (1) Natal Spirit Beast -> (2) remaining beasts in acquisition order ->
## (3) Spirit Insect colonies in player priority order via [method InsectColonyKeeper.tick_all_colonies].
## Routine personal notices return in `notices` (for `GameSession._notices`); world-notable milestones
## return in `milestones` (for `GameSession._log` -> `out.news` event IDs).
func player_season(c: Character, sheet: StatSheet, _ctx: Dictionary = {}) -> Dictionary:
	var cfg: Dictionary = config()
	var eff_sheet: StatSheet = sheet if sheet != null else StatSheet.build(c, _gd, _db, null)
	var spy: int = maxi(1, int(_gd.cultivation_rules().get("seasons_per_year", 4)))
	var season_years: float = 1.0 / float(spy)
	var max_stage: int = int(cfg.get("max_stage", 3))
	var max_loy: int = int(cfg.loyalty.get("max", 100))
	var fed_gain: int = int(cfg.loyalty.get("fed_gain", 2))
	var unfed_base: float = float(cfg.loyalty.get("unfed_loss", 8))
	var cross_unrest: int = int(cfg.loyalty.get("cross_realm_unrest", 5))
	var xp_fed: float = float(cfg.get("xp_per_season_fed", 3.0))
	var xp_per_lv: float = float(cfg.get("xp_per_level", 100.0))
	var max_lv: int = int(cfg.get("max_level", 9))
	var skill_id: String = str(cfg.get("skill", "ngu_thu"))
	var vit_pct: float = eff_sheet.total("companion_health_pct") if eff_sheet != null else 0.0
	var v_mit: float = vitality_mitigation(vit_pct)

	var notices: Array = []
	var milestones: Array = []
	var beast_results: Array = []
	var closed_door_stops: Array = []
	var any_unpaid: bool = false

	# Partition living owned beasts into priority order: (1) Natal first, (2) remaining in acquisition order.
	var natal_ids: Array = []
	var other_ids: Array = []
	for raw_id in c.beasts.duplicate():
		var bid: String = str(raw_id)
		var rec: Dictionary = _db.get_record("people", bid)
		if rec.is_empty() or not bool(rec.get("alive", false)) or str(rec.get("owner_id", "")) != c.id:
			c.beasts.erase(raw_id)
			if not rec.is_empty() and not bool(rec.get("alive", false)):
				notices.append("Your linh thú %s has died." % str(rec.get("name", bid)))
			continue
		if bool(rec.get("is_natal", false)):
			natal_ids.append(bid)
		else:
			other_ids.append(bid)
	var ordered_ids: Array = natal_ids + other_ids

	for raw_bid in ordered_ids:
		var bid: String = str(raw_bid)
		var rec: Dictionary = _db.get_record("people", bid)
		if rec.is_empty() or not bool(rec.get("alive", false)):
			continue
		var bname: String = str(rec.get("name", bid))

		# Same-turn hatch guard: skip billing, growth, and aging; clear flags at Step 13b end.
		if bool(rec.get("hatched_this_season", false)):
			rec["hatched_this_season"] = false
			rec["injured_this_season"] = false
			_db.put("people", rec)
			beast_results.append({
				"beast_id": bid,
				"skipped": true,
				"skip_reason": "hatched_this_season",
				"paid": true,
				"unpaid": false,
				"cost": 0,
				"age": float(rec.get("age", 0.0)),
				"stage": int(rec.get("stage", 0)),
				"loyalty": int(rec.get("loyalty", 0)),
			})
			continue

		var inj_this_season: bool = bool(rec.get("injured_this_season", false))
		var cost: int = beast_feed_season(c, rec)
		var paid: bool = false
		var abandoned: bool = false
		var died: bool = false
		var prev_stage: int = int(rec.get("stage", 0))
		var curr_stage: int = prev_stage
		var mount_unlocked: bool = false

		# Upfront purse pre-check prevents MoneyLedger.player_pay's silent partial clamp on short purse.
		if c.linh_thach >= cost:
			MoneyLedger.player_pay(_db, c, "", cost, "craft_fuel")
			paid = true
			rec["loyalty"] = mini(max_loy, int(rec.get("loyalty", 0)) + fed_gain)
			if not inj_this_season and int(rec.get("injured_seasons", 0)) > 0:
				rec["injured_seasons"] = maxi(0, int(rec.get("injured_seasons", 0)) - 1)
			var gain: float = beast_growth_season(c, eff_sheet, rec)
			var prog: Dictionary = apply_beast_tu_vi(_gd, rec, gain)
			prev_stage = int(prog.prev_stage)
			curr_stage = int(prog.curr_stage)
			mount_unlocked = bool(prog.mount_unlocked)
			c.add_skill_xp(skill_id, xp_fed, xp_per_lv, max_lv)
			if bool(prog.promoted):
				if prev_stage < max_stage and curr_stage >= max_stage:
					notices.append("%s reaches Great Perfection (stage %d) and is ready for Beast Advancement." % [bname, curr_stage])
					closed_door_stops.append({"kind": "beast_peak_stage", "beast_id": bid, "name": bname, "stage": curr_stage})
				else:
					notices.append("%s advances to stage %d." % [bname, curr_stage])
			if mount_unlocked:
				notices.append("%s matures into a mount." % bname)
		else:
			any_unpaid = true
			closed_door_stops.append({"kind": "beast_unpaid", "beast_id": bid, "name": bname, "cost": cost})
			var base_loss: int = maxi(1, int(floor(unfed_base * v_mit + 0.5)))
			var unrest: int = cross_unrest if int(rec.get("realm_index", 0)) > c.realm_index else 0
			var fl: int = loyalty_floor(c, rec)
			var new_loy: int = maxi(fl, int(rec.get("loyalty", 0)) - (base_loss + unrest))
			rec["loyalty"] = new_loy
			if new_loy <= 0 and not bool(rec.get("is_natal", false)):
				abandoned = true
				rec["owner_id"] = ""
				rec["is_natal"] = false
				rec["bond_years"] = 0.0
				c.beasts.erase(bid)
				notices.append("Unfed, %s turns wild and leaves you." % bname)
			else:
				notices.append("%s goes hungry (needs %d linh thạch): loyalty %d." % [bname, cost, new_loy])

		# Clear same-turn flags at end of beast processing.
		rec["hatched_this_season"] = false
		rec["injured_this_season"] = false

		# Age strictly once (+0.25 yr/season), advance Natal bond_years, and check beast_lifespan.
		var new_age: float = float(rec.get("age", 0.0)) + season_years
		rec["age"] = new_age
		if not abandoned and bool(rec.get("is_natal", false)):
			rec["bond_years"] = float(rec.get("bond_years", 0.0)) + season_years
		var max_life: float = beast_lifespan_for(_gd, int(rec.get("realm_index", 0)))
		if new_age >= max_life:
			died = true
			if not abandoned:
				var dres: Dictionary = on_beast_death(c, eff_sheet, bid, "old_age")
				if bool(dres.get("was_natal", false)):
					notices.append("Your Natal Spirit Beast %s has died of old age (+%.1f Heart Demon, -%.1f tu vi)." % [
						bname, float(dres.get("tam_ma_added", 0.0)), float(dres.get("tu_vi_lost", 0.0))
					])
					milestones.append({
						"type": "player_natal_beast_death",
						"refs": {"a": c.id, "b": bid},
						"text": "Bản mệnh linh thú %s của %s thọ nguyên cạn kiệt mà tọa hóa." % [bname, c.name],
					})
				else:
					notices.append("Your linh thú %s has died of old age." % bname)
			else:
				rec["alive"] = false
				rec["death_cause"] = "old_age"
				_db.mark_dead(bid)
				_db.put("people", rec)
		else:
			_db.put("people", rec)

		beast_results.append({
			"beast_id": bid,
			"skipped": false,
			"paid": paid,
			"unpaid": not paid,
			"cost": cost if paid else 0,
			"abandoned": abandoned,
			"died": died,
			"prev_stage": prev_stage,
			"stage": curr_stage,
			"tu_vi": float(rec.get("tu_vi", 0.0)),
			"age": float(rec.get("age", 0.0)),
			"loyalty": int(rec.get("loyalty", 0)),
			"injured_seasons": int(rec.get("injured_seasons", 0)),
			"bond_years": float(rec.get("bond_years", 0.0)),
			"mount_unlocked": mount_unlocked,
		})

	# Step 3 of priority order: Spirit Insect colonies in player priority order.
	# Unlock any heirloom-locked colonies whose owner has reached the required realm (tier <= realm_index + 1)
	# before ticking so dormant_seasons starts from 0 with zero immediate decay on breakthrough turn.
	unlock_eligible_heirloom_colonies(c)
	# Use injected keeper from ctx (or runtime load) to avoid cyclic BeastKeeper <-> InsectColonyKeeper preloads.
	var colonies: Variant = _ctx.get("colonies", null)
	if colonies == null and not c.insect_colonies.is_empty():
		var ck_script: GDScript = load("res://src/gameplay/character/insect_colony_keeper.gd") as GDScript
		if ck_script != null:
			colonies = ck_script.new(_gd, _db)
	var colony_results: Array = colonies.tick_all_colonies(c, eff_sheet) if colonies != null else []
	for raw_cr in colony_results:
		if not (raw_cr is Dictionary):
			continue
		var cr: Dictionary = raw_cr as Dictionary
		var cid: String = str(cr.get("colony_id", ""))
		var col_rec: Dictionary = colonies.find_colony(c, cid) if colonies != null else {}
		var sp_id: String = str(col_rec.get("species_id", cid))
		var sp_name: String = str(colonies.species_def(sp_id).get("name_vi", sp_id)) if colonies != null else sp_id
		if bool(cr.get("unpaid", false)):
			any_unpaid = true
			var shock: String = str(cr.get("shock", "hunger_shock"))
			closed_door_stops.append({"kind": "colony_unpaid", "colony_id": cid, "species_id": sp_id, "shock": shock})
			if shock == "swarm_backlash":
				notices.append("Swarm Backlash! %s went unpaid: count -> %d, +%.1f Heart Demon, entered dormant." % [
					sp_name, int(cr.get("count", 1)), float(cr.get("tam_ma_added", 0.0))
				])
			else:
				notices.append("Hunger Shock! %s went unpaid: count -> %d, entered dormant." % [sp_name, int(cr.get("count", 1))])
		if bool(cr.get("crossed_breed_target", false)):
			closed_door_stops.append({"kind": "colony_breed_target", "colony_id": cid, "species_id": sp_id, "count": int(cr.get("count", 0))})
			notices.append("%s reached its breed target (%d) and switched to maintain." % [sp_name, int(cr.get("count", 0))])
		if bool(cr.get("crossed_evolve_min", false)):
			closed_door_stops.append({"kind": "colony_evolve_ready", "colony_id": cid, "species_id": sp_id, "count": int(cr.get("count", 0))})
			notices.append("%s reached %d insects and is ready for Devouring Evolution." % [sp_name, int(cr.get("count", 0))])
		var skipped_rare: Array = Array(cr.get("skipped_rare_aged", []))
		if not skipped_rare.is_empty():
			notices.append("%s skipped %d rare/aged item(s) during auto-feed." % [sp_name, skipped_rare.size()])
		if bool(cr.get("decayed", false)):
			notices.append("Dormant %s decayed to %d insects." % [sp_name, int(cr.get("count", 1))])

	return {
		"notices": notices,
		"milestones": milestones,
		"beast_results": beast_results,
		"colony_results": colony_results,
		"closed_door_stops": closed_door_stops,
		"should_stop_closed_door": not closed_door_stops.is_empty(),
		"any_unpaid": any_unpaid,
	}


## Conserved S6 NPC Spirit Beast & Spirit Insect Colony upkeep (Rule 6, `npc-builds.md` Rule 9c, `ADR-0014`,
## `AC-SB-23`, `AC-NB-23`, `TR-world-002`/`004`).
## Runs strictly after S2 deaths and `CaveAbode.npc_season()`, guarded on `money != null`.
## Operates strictly on plain `WorldDB` Dictionaries (ZERO `Character` or `StatSheet` allocations),
## taking solely from disposable surplus above `reserve_by_realm[owner_r]` via a single batched
## `money.burn_many(takes, "craft_fuel")` call (Formula H `|gap| == 0`).
## Optional [param beasts_opt] supplies the pre-filtered Array of living NPC-owned beast records from S2.
static var _npc_upkeep_gd_id: int = 0
static var _npc_upkeep_cache: Dictionary = {}


static func _npc_upkeep_cfg(gd: GameData) -> Dictionary:
	var gid: int = gd.get_instance_id()
	if _npc_upkeep_gd_id == gid and is_instance_id_valid(_npc_upkeep_gd_id) and is_same(instance_from_id(_npc_upkeep_gd_id), gd):
		return _npc_upkeep_cache
	if gd.registry == null or not gd.registry.has_file("creatures_linh_thu"):
		_npc_upkeep_cache = {"ok": false}
		_npc_upkeep_gd_id = gid
		return _npc_upkeep_cache
	var cfg: Dictionary = gd.file("creatures_linh_thu")
	var feed_arr: Array = Array(cfg.get("feed_lt_by_season", [2, 10, 75, 500, 3750]))
	if feed_arr.is_empty():
		_npc_upkeep_cache = {"ok": false}
		_npc_upkeep_gd_id = gid
		return _npc_upkeep_cache
	var feed_vals := PackedFloat64Array()
	feed_vals.resize(feed_arr.size())
	for i in feed_arr.size():
		feed_vals[i] = float(feed_arr[i])
	var econ_money: Dictionary = gd.file("economy").get("money", {}) if gd.registry.has_file("economy") else {}
	var res_arr: Array = Array(econ_money.get("reserve_by_realm", [20, 160, 1200, 8000, 60000]))
	var res_vals := PackedFloat64Array()
	res_vals.resize(res_arr.size())
	for i in res_arr.size():
		res_vals[i] = float(res_arr[i])
	_npc_upkeep_cache = {
		"ok": true,
		"feed_vals": feed_vals,
		"feed_max_i": feed_vals.size() - 1,
		"cross_mult": float(cfg.get("cross_realm_feed_mult", 2.0)),
		"res_vals": res_vals,
		"res_max_i": res_vals.size() - 1,
	}
	_npc_upkeep_gd_id = gid
	return _npc_upkeep_cache


static func npc_season(gd: GameData, db: WorldDB, money: MoneyLedger, beasts_opt: Variant = null) -> float:
	if gd == null or db == null or money == null:
		return 0.0
	if beasts_opt is Array and (beasts_opt as Array).is_empty():
		return 0.0
	var ucfg: Dictionary = _npc_upkeep_cfg(gd)
	if not bool(ucfg.get("ok", false)):
		return 0.0
	var feed_vals: PackedFloat64Array = ucfg.feed_vals
	var feed_max_i: int = int(ucfg.feed_max_i)
	var cross_mult: float = float(ucfg.cross_mult)
	var res_vals: PackedFloat64Array = ucfg.res_vals
	var res_max_i: int = int(ucfg.res_max_i)

	var due_by_owner: Dictionary = {}
	var owner_recs: Dictionary = {}
	var cand_list: Array = beasts_opt as Array if beasts_opt is Array else db.living_raw()
	for raw_b in cand_list:
		var b: Dictionary = raw_b
		if not bool(b.get("alive", false)) or not bool(b.get("is_beast", false)):
			continue
		var oid: String = str(b.get("owner_id", ""))
		if oid == "":
			continue
		var owner: Dictionary
		if owner_recs.has(oid):
			owner = owner_recs[oid]
		else:
			owner = db.peek_record("people", oid)
			if owner.is_empty() or not bool(owner.get("alive", false)) or bool(owner.get("is_player", false)):
				continue
			owner_recs[oid] = owner
		var r_b: int = clampi(int(b.get("realm_index", 0)), 0, feed_max_i)
		var owner_r: int = int(owner.get("realm_index", 0))
		var bill: float = feed_vals[r_b] * (cross_mult if r_b > owner_r else 1.0)
		due_by_owner[oid] = float(due_by_owner.get(oid, 0.0)) + bill

	# Conserved NPC Spirit Insect Colony seasonal upkeep (npc-builds.md Rule 9c, AC-NB-23; zero Character allocs).
	if gd.registry.has_file("creatures_linh_trung"):
		var colony_holders: Array = db.living_colony_holders()
		if not colony_holders.is_empty():
			var icfg: Dictionary = gd.file("creatures_linh_trung")
			var fpr: Array = Array(icfg.get("feed_per_ref", [3, 15, 110, 750, 5500]))
			var nref: Array = Array(icfg.get("n_ref", [50, 120, 300, 750, 1800]))
			var ic_max_i: int = mini(fpr.size(), nref.size()) - 1
			if ic_max_i >= 0:
				var ic_cross: float = float(icfg.get("cross_realm_feed_mult", 2.0))
				var maint_frac: float = float(icfg.get("maintain_feed_frac", 0.35))
				for raw_p in colony_holders:
					var p: Dictionary = raw_p
					if not bool(p.get("alive", false)) or bool(p.get("is_player", false)) or bool(p.get("is_beast", false)):
						continue
					var cols_v: Variant = p.get("insect_colonies", null)
					if not (cols_v is Array) or (cols_v as Array).is_empty():
						continue
					var pid: String = str(p.get("id", ""))
					if pid == "":
						continue
					var owner_r_c: int = int(p.get("realm_index", 0))
					var col_due: float = 0.0
					for raw_col in cols_v as Array:
						if not (raw_col is Dictionary):
							continue
						var col: Dictionary = raw_col as Dictionary
						var mode_s: String = str(col.get("mode", "maintain"))
						if mode_s == "dormant":
							continue
						var t_c: int = clampi(int(col.get("tier", 0)), 0, ic_max_i)
						var cnt_c: float = float(maxi(1, int(col.get("count", 1))))
						var raw_c: float = float(fpr[t_c]) * (cnt_c / maxf(1.0, float(nref[t_c]))) * (ic_cross if t_c > owner_r_c else 1.0)
						var full_c: float = maxf(1.0, ceil(raw_c - 1e-9))
						var eff_c: float = maxf(1.0, ceil(full_c * maint_frac - 1e-9)) if mode_s == "maintain" else full_c
						col_due += eff_c
					if col_due > 0.0:
						owner_recs[pid] = p
						due_by_owner[pid] = float(due_by_owner.get(pid, 0.0)) + col_due

	if due_by_owner.is_empty():
		return 0.0

	var owner_ids: Array = due_by_owner.keys()
	if owner_ids.size() > 1:
		owner_ids.sort()
	var any_dirty: bool = db._any_purse_dirty
	var total: float = 0.0
	for raw_oid in owner_ids:
		var oid: String = str(raw_oid)
		var owner: Dictionary = owner_recs[oid]
		if any_dirty:
			db.sync_purse(oid)
		var purse: float = float(owner.get("linh_thach", 0.0))
		var owner_r: int = clampi(int(owner.get("realm_index", 0)), 0, maxi(0, res_max_i))
		var reserve: float = res_vals[owner_r] if res_max_i >= 0 else 0.0
		var surplus: float = maxf(0.0, floor(purse - reserve))
		var take: float = minf(minf(float(due_by_owner[oid]), surplus), purse)
		if take > 0.0:
			owner["linh_thach"] = purse - take
			total += take

	if total > 0.0:
		money.book_burned("craft_fuel", total)
	return total


## Spawns a deterministic procedural Spirit Beast owned by [param owner_rec] at [param beast_realm]
## (`<= owner.realm_index`) using keyed stream [param rng] (`npc-builds.md` Rule 9c & F8, `AC-NB-23`).
## Writes canonical `tags` (NEVER `beast_tags`), v2 `family_id`, `linh_can` & `root`, respects Capability `#17`
## 1-active-companion auto-bench, registers the beast in [param db], and appends its ID to `owner_rec["beasts"]`.
## Returns the new beast person ID (or `""` on failure).
static func create_procedural_beast(
	gd: GameData,
	db: WorldDB,
	owner_rec: Dictionary,
	beast_realm: int,
	rng: RandomNumberGenerator,
	opts: Dictionary = {}
) -> String:
	if gd == null or db == null or owner_rec.is_empty() or rng == null:
		return ""
	if gd.registry == null or not gd.registry.has_file("creatures_linh_thu"):
		return ""
	var oid: String = str(owner_rec.get("id", ""))
	if oid == "" or not bool(owner_rec.get("alive", false)) or bool(owner_rec.get("is_beast", false)):
		return ""
	var owner_r: int = clampi(int(owner_rec.get("realm_index", 0)), 0, maxi(0, gd.realms().size() - 1))
	var b_realm: int = clampi(beast_realm, 0, owner_r)
	var cfg: Dictionary = gd.file("creatures_linh_thu")
	var fams: Dictionary = cfg.get("beast_families", {})
	if fams.is_empty():
		return ""
	var all_fids: Array = fams.keys()
	all_fids.sort()
	# Prefer families whose default_element matches the owner's Spiritual Root when available.
	var owner_els: Dictionary = {}
	var olc: Variant = owner_rec.get("linh_can", null)
	if olc is Dictionary:
		for ek in Dictionary((olc as Dictionary).get("elements", {})).keys():
			owner_els[str(ek)] = true
		for vk in Dictionary((olc as Dictionary).get("variants", {})).keys():
			owner_els[str(vk)] = true
	var matching_fids: Array = []
	for raw_fid in all_fids:
		var fid_k: String = str(raw_fid)
		var def_el: String = str((fams[fid_k] as Dictionary).get("default_element", ""))
		if def_el != "" and owner_els.has(def_el):
			matching_fids.append(fid_k)
	var pool: Array = matching_fids if not matching_fids.is_empty() else all_fids
	var fid: String = str(pool[rng.randi_range(0, pool.size() - 1)])
	var fdef: Dictionary = fams[fid] as Dictionary

	var btags: Array = []
	for raw_tg in Array(fdef.get("tags", [])):
		var ts: String = str(raw_tg)
		if ts != "" and not btags.has(ts):
			btags.append(ts)
	if not btags.has("companion"):
		btags.append("companion")

	var elem: String = str(fdef.get("default_element", "phong"))
	var lc := LinhCan.new()
	var default_purity: float = float(gd.attributes().get("linh_can", {}).get("purity_mean", 60.0))
	if gd.element_cycle().has(elem):
		lc.elements[elem] = default_purity
	elif elem != "":
		lc.variants[elem] = default_purity
	lc.recompute_derived(gd)

	var max_stage: int = maxi(0, gd.stage_count(b_realm) - 1)
	var b_stage: int = clampi(rng.randi_range(0, max_stage), 0, max_stage)
	var b_level: int = Ladder.stage_first_level(gd, b_realm, b_stage)
	var blife: float = maxf(10.0, beast_lifespan_for(gd, b_realm))
	var b_age: float = snappedf(rng.randf_range(1.0, maxf(2.0, blife * 0.55)), 0.25)
	var species: String = str(fdef.get("name_vi", fdef.get("name", fid)))
	var b_name: String = str(opts.get("name", ""))
	if b_name == "":
		var b_cfg: Dictionary = gd.combat().get("beast", {})
		var pref: Array = Array(b_cfg.get("name_prefixes", []))
		var bases: Array = Array(b_cfg.get("name_bases", []))
		if not pref.is_empty() and not bases.is_empty():
			b_name = "%s %s" % [str(pref[rng.randi_range(0, pref.size() - 1)]), str(bases[rng.randi_range(0, bases.size() - 1)])]
		else:
			b_name = species if species != "" else "Linh Thú"

	var owner_has_cap17: bool = false
	for raw_cap in Array(owner_rec.get("capabilities", [])):
		if int(raw_cap) == 17:
			owner_has_cap17 = true
			break
	var already_active: bool = false
	if owner_has_cap17:
		for raw_bid in Array(owner_rec.get("beasts", [])):
			var brec_ex: Dictionary = db.get_record("people", str(raw_bid))
			if not brec_ex.is_empty() and bool(brec_ex.get("alive", false)) and bool(brec_ex.get("active_in_combat", true)):
				already_active = true
				break
		if not already_active:
			for raw_col in Array(owner_rec.get("insect_colonies", [])):
				if raw_col is Dictionary and str((raw_col as Dictionary).get("mode", "maintain")) != "dormant" and int((raw_col as Dictionary).get("deploy_count", 0)) > 0:
					already_active = true
					break

	var lc_dict: Dictionary = lc.to_dict()
	var rec := {
		"name": b_name,
		"gender": "female" if rng.randf() < 0.5 else "male",
		"age": b_age,
		"alive": true,
		"is_player": false,
		"is_beast": true,
		"archetype": "yeu_thu",
		"sect_id": "",
		"sect_rank": "",
		"traits": [],
		"attitude": 0,
		"thien_phu": {"khi_van": 50},
		"species": species,
		"family_id": fid,
		"tags": btags,
		"realm_index": b_realm,
		"stage": b_stage,
		"level": b_level,
		"level_peak": b_level,
		"tu_vi": 0.0,
		"linh_can": lc_dict,
		"root": lc_dict.duplicate(true),
		"owner_id": oid,
		"location_id": str(owner_rec.get("location_id", "")),
		"loyalty": int(cfg.get("loyalty", {}).get("start", 80)),
		"is_natal": false,
		"bond_years": 0.0,
		"injured_seasons": 0,
		"injured_this_season": false,
		"hatched": false,
		"hatched_this_season": false,
		"advance_insight_pp": 0.0,
		"active_in_combat": not (owner_has_cap17 and already_active),
		"nickname": "",
		"created_by": "worldgen_companion",
	}
	var bid: String = db.add("people", rec)
	var owned_arr: Array = Array(owner_rec.get("beasts", [])).duplicate()
	if not owned_arr.has(bid):
		owned_arr.append(bid)
	owner_rec["beasts"] = owned_arr
	db.sync_purse(oid)
	db.put("people", owner_rec)
	return bid


## Resolves the beast's combat `dtype` via 2-step resolution (Rule 9):
## (1) primary element (`beast_primary_element`) -> `combat_engine.json` `CHARACTER_MODS.scope_element`,
## (2) engine element -> `combat_engine.json` `ELEM_TYPE` extended with `metal -> phys`, `earth -> phys`,
## falling back to the family's `default_dtype`, then `"phys"`.
static func beast_combat_dtype(gd: GameData, rec: Dictionary) -> String:
	var primary_el: String = beast_primary_element(gd, rec)
	if gd != null and primary_el != "":
		var ce: Dictionary = gd.file("combat_engine")
		var scope_map: Dictionary = ce.get("CHARACTER_MODS", {}).get("scope_element", {})
		var eng_el: String = str(scope_map.get(primary_el, primary_el))
		if eng_el == "metal" or eng_el == "earth":
			return "phys"
		var elem_type: Dictionary = ce.get("ELEM_TYPE", {})
		if elem_type.has(eng_el):
			var dt: String = str(elem_type[eng_el])
			if dt != "":
				return dt
	var fid: String = beast_family_id(gd, rec)
	if fid != "" and gd != null:
		var fdef: Dictionary = gd.file("creatures_linh_thu").get("beast_families", {}).get(fid, {})
		var fdt: String = str(fdef.get("default_dtype", ""))
		if fdt != "":
			return fdt
	return "phys"


## Checks Đạo Đồ capability mutual exclusivity (Rule 11, AC-EF-32: e.g. `#16` vs `#17`).
## Returns `{ok: bool, reason?, conflict_id?, message?}`.
static func can_grant_capability(c: Character, gd: GameData, cap_id: int) -> Dictionary:
	if c == null or gd == null:
		return {"ok": true}
	var cap_def: Dictionary = gd.capability(cap_id)
	for raw_ex in Array(cap_def.get("mutually_exclusive_with", [])):
		var ex_id: int = int(raw_ex)
		if c.has_capability(ex_id):
			var ex_name: String = str(gd.capability(ex_id).get("name", "#%d" % ex_id))
			return {
				"ok": false,
				"reason": "mutually_exclusive",
				"conflict_id": ex_id,
				"message": "Capability #%d is mutually exclusive with #%d (%s)." % [cap_id, ex_id, ex_name],
			}
	for held_raw in c.capabilities:
		var held_id: int = int(held_raw)
		if held_id == cap_id:
			continue
		var held_def: Dictionary = gd.capability(held_id)
		for raw_ex in Array(held_def.get("mutually_exclusive_with", [])):
			if int(raw_ex) == cap_id:
				var held_name: String = str(held_def.get("name", "#%d" % held_id))
				return {
					"ok": false,
					"reason": "mutually_exclusive",
					"conflict_id": held_id,
					"message": "Capability #%d is mutually exclusive with #%d (%s)." % [cap_id, held_id, held_name],
				}
	return {"ok": true}


## Enforces Capability #17 (*Beast Soul Union*) 1-active-companion invariant (Rule 11, AC-EF-62):
## keeps the single highest-priority active companion (Natal Beast -> highest-realm active Beast by id asc ->
## first non-dormant deployed Insect Colony) and sets all remaining beasts `active_in_combat = false`
## and remaining colonies `deploy_count = 0` so `Blind` ambushes never fail compilation.
static func enforce_cap17_auto_bench(c: Character, gd: GameData, db: WorldDB) -> Dictionary:
	var out := {"kept_kind": "none", "kept_id": "", "benched_beasts": [], "benched_colonies": []}
	if c == null or not c.has_capability(17):
		return out
	var active_beasts: Array = []
	if db != null:
		for raw_id in c.beasts:
			var bid: String = str(raw_id)
			var rec: Dictionary = db.get_record("people", bid)
			if rec.is_empty() or not bool(rec.get("alive", false)) or str(rec.get("owner_id", "")) != c.id:
				continue
			if bool(rec.get("active_in_combat", true)):
				active_beasts.append(rec)
	if not active_beasts.is_empty():
		active_beasts.sort_custom(func(x: Dictionary, y: Dictionary) -> bool:
			var nx: bool = bool(x.get("is_natal", false))
			var ny: bool = bool(y.get("is_natal", false))
			if nx != ny:
				return nx
			var rx: int = int(x.get("realm_index", 0))
			var ry: int = int(y.get("realm_index", 0))
			if rx != ry:
				return rx > ry
			var sx: int = int(x.get("stage", 0))
			var sy: int = int(y.get("stage", 0))
			if sx != sy:
				return sx > sy
			return str(x.get("id", "")) < str(y.get("id", "")))
		var kept_b: Dictionary = active_beasts[0]
		out["kept_kind"] = "beast"
		out["kept_id"] = str(kept_b.get("id", ""))
		for i in range(1, active_beasts.size()):
			var bx: Dictionary = active_beasts[i]
			var bx_id: String = str(bx.get("id", ""))
			bx["active_in_combat"] = false
			if db != null and bx_id != "":
				db.sync_purse(bx_id)
				db.put("people", bx)
			(out["benched_beasts"] as Array).append(bx_id)
		for raw_col in c.insect_colonies:
			if raw_col is Dictionary:
				var col: Dictionary = raw_col as Dictionary
				if int(col.get("deploy_count", 0)) > 0:
					col["deploy_count"] = 0
					(out["benched_colonies"] as Array).append(str(col.get("id", "")))
		return out
	# No active beast: keep the first non-dormant deployed colony, bench all remaining colonies.
	for raw_col in c.insect_colonies:
		if not (raw_col is Dictionary):
			continue
		var col: Dictionary = raw_col as Dictionary
		if str(col.get("mode", "maintain")) == "dormant" or int(col.get("deploy_count", 0)) <= 0:
			continue
		if str(out["kept_kind"]) == "none":
			out["kept_kind"] = "swarm"
			out["kept_id"] = str(col.get("id", ""))
		else:
			col["deploy_count"] = 0
			(out["benched_colonies"] as Array).append(str(col.get("id", "")))
	return out


## Companion Vitality / Endurance mitigation factor `V_mit = 1 / max(0.25, 1 + companion_health_pct / 100)` (F6).
static func vitality_mitigation(companion_health_pct: float) -> float:
	return 1.0 / maxf(0.25, 1.0 + companion_health_pct / 100.0)


## Canonical keyed stream key for post-fight Spirit Beast injury rolls (Rule 10, ADR-0002).
static func beast_injury_stream_key(game_seed: int, fight_seed: int, beast_id: String) -> String:
	return "%d:beast_injury:%d:%s" % [game_seed, fight_seed, beast_id]


## Canonical keyed stream key for post-run Heavenly Tribulation Spirit Beast injury rolls (Rule 10, AC-TK-20).
static func tribulation_beast_injury_stream_key(game_seed: int, tribulation_id: Variant, beast_id: String) -> String:
	return "%d:tribulation_beast_injury:%s:%s" % [game_seed, str(tribulation_id), beast_id]


## Applies F6 post-fight Spirit Beast injury and Spirit Insect swarm attrition outcomes (Rule 10, F6, AC-SB-11a/11b).
## Skips completely on Clean Victory, opponent-only flee, RatingService, practice fights, and friendly spars (`0` RNG draws).
## Optional [param ctx] keys: `owner_side` ("a"|"b"), `game_seed`, `fight_seed`, `is_boss`, `is_tribulation`,
## `tribulation_id`, `is_rating`, `is_practice`, `is_spar`, `skip_f6`, `outcome_override`, `active_beast_ids`,
## `n_eff_by_id`, `fight_prep`.
func apply_post_fight_outcomes(c: Character, sheet: StatSheet, res: FightResult, ctx: Dictionary = {}) -> Dictionary:
	var beast_cfg: Dictionary = config()
	var insect_cfg: Dictionary = _gd.file("creatures_linh_trung")
	var outcome: String = str(ctx.get("outcome_override", ""))
	if outcome == "":
		outcome = CombatService.classify_companion_outcome(res, str(ctx.get("owner_side", "a")), ctx)
	var eff_sheet: StatSheet = sheet if sheet != null else StatSheet.build(c, _gd, _db, null)
	var vit_pct: float = eff_sheet.total("companion_health_pct") if eff_sheet != null else 0.0
	var rates: Dictionary = CombatService.compute_f6_rates(outcome, vit_pct, beast_cfg, insect_cfg)
	var out := {
		"outcome": outcome,
		"skipped": (outcome == "none" or outcome == "clean"),
		"v_mit": float(rates.v_mit),
		"loss_rate": float(rates.loss_rate),
		"p_injure": float(rates.p_injure),
		"swarm_losses": [],
		"beast_injuries": [],
		"beast_rolls": [],
	}
	if bool(out.skipped) or (float(rates.loss_rate) <= 0.0 and float(rates.p_injure) <= 0.0):
		return out
	var active_beast_ids: Array = []
	var n_eff_by_id: Dictionary = {}
	if ctx.has("active_beast_ids") and ctx.has("n_eff_by_id"):
		active_beast_ids = Array(ctx.get("active_beast_ids", [])).duplicate()
		n_eff_by_id = Dictionary(ctx.get("n_eff_by_id", {})).duplicate()
	else:
		var compiled: Dictionary = FighterCompiler.compile_companions(c, _gd, _db, eff_sheet, Dictionary(ctx.get("fight_prep", {})))
		active_beast_ids = Array(compiled.get("active_beast_ids", [])) if not ctx.has("active_beast_ids") else Array(ctx.get("active_beast_ids", [])).duplicate()
		n_eff_by_id = Dictionary(compiled.get("n_eff_by_id", {})) if not ctx.has("n_eff_by_id") else Dictionary(ctx.get("n_eff_by_id", {})).duplicate()
	# Swarm attrition (F6): deployed colonies only (`n_eff > 0` and `count > 1`), clamped `count_after >= 1`.
	var loss_rate: float = float(rates.loss_rate)
	for raw_col in c.insect_colonies:
		if not (raw_col is Dictionary):
			continue
		var col: Dictionary = raw_col as Dictionary
		var cid: String = str(col.get("id", ""))
		var n_eff: int = int(n_eff_by_id.get(cid, 0))
		var before: int = maxi(1, int(col.get("count", 1)))
		var lost: int = CombatService.swarm_attrition_loss(before, n_eff, loss_rate)
		if lost > 0:
			var after: int = maxi(1, before - lost)
			col["count"] = after
			col["deploy_count"] = mini(int(col.get("deploy_count", 0)), after)
			(out["swarm_losses"] as Array).append({
				"colony_id": cid,
				"species_id": str(col.get("species_id", "")),
				"n_eff": n_eff,
				"before": before,
				"lost": before - after,
				"after": after,
			})
	# Beast injury rolls (F6): active deployed beasts only, deterministic keyed stream, zero outer rng draws.
	var sorted_bids: Array = active_beast_ids.map(func(x): return str(x))
	sorted_bids.sort()
	var game_seed: int = int(ctx.get("game_seed", 0))
	var fight_seed: int = int(ctx.get("fight_seed", 0))
	var is_trib: bool = bool(ctx.get("is_tribulation", false))
	var trib_id: Variant = ctx.get("tribulation_id", "")
	var inj_dur: int = int(beast_cfg.get("injured_combat_seasons", 4))
	var p_inj: float = float(rates.p_injure)
	for bid in sorted_bids:
		var rec: Dictionary = _db.get_record("people", bid) if _db != null else {}
		if rec.is_empty() or not bool(rec.get("alive", false)) or str(rec.get("owner_id", "")) != c.id:
			continue
		var skey: String = tribulation_beast_injury_stream_key(game_seed, trib_id, bid) if is_trib else beast_injury_stream_key(game_seed, fight_seed, bid)
		var rng: RandomNumberGenerator = RngUtils.keyed_rng(skey)
		var u: float = rng.randf()
		var injured: bool = u < p_inj
		(out["beast_rolls"] as Array).append({
			"beast_id": bid,
			"stream_key": skey,
			"roll": u,
			"p_injure": p_inj,
			"injured": injured,
		})
		if injured:
			rec["injured_seasons"] = maxi(int(rec.get("injured_seasons", 0)), inj_dur)
			rec["injured_this_season"] = true
			if _db != null:
				_db.sync_purse(bid)
				_db.put("people", rec)
			(out["beast_injuries"] as Array).append({
				"beast_id": bid,
				"name": str(rec.get("name", bid)),
				"injured_seasons": int(rec["injured_seasons"]),
				"stream_key": skey,
				"roll": u,
				"p_injure": p_inj,
			})
	return out


## Single post-run F6 pass for multi-wave Heavenly Tribulation (Rule 10, AC-SB-11b, AC-TK-20).
## Zero inter-wave attrition; runs once post-run on `"%d:tribulation_beast_injury:%s:%s"` (`narrow_win` on full
## knockout survival; `loss` on any failed wave, leaving outer world `rng` byte-identical).
func apply_tribulation_outcomes(c: Character, sheet: StatSheet, survived_all_waves: bool, ctx: Dictionary = {}) -> Dictionary:
	var tctx: Dictionary = ctx.duplicate()
	tctx["is_tribulation"] = true
	tctx["outcome_override"] = CombatService.classify_tribulation_outcome(survived_all_waves, ctx)
	return apply_post_fight_outcomes(c, sheet, null, tctx)


## Capability #16's extra Spirit Beast slots (`dao_do_capabilities.json` `#16`).
func gd_extra_beasts(c: Character) -> int:
	if not c.has_capability(16):
		return 0
	return int(_gd.capability(16).get("params", {}).get("extra_beasts", 2))


## Unlocks any `heirloom_locked` Spirit Insect colonies whose `tier <= c.realm_index + 1`
## (Spirit Beasts Rule 8, `AC-SB-22`). Leaves `dormant_seasons` unchanged (paused at `0` while locked)
## so unlocking at the required realm causes zero immediate decay on the breakthrough turn.
## Returns the IDs of newly unlocked colonies.
static func unlock_eligible_heirloom_colonies(c: Character) -> Array:
	var unlocked: Array = []
	if c == null or c.insect_colonies.is_empty():
		return unlocked
	for raw_col in c.insect_colonies:
		if not (raw_col is Dictionary):
			continue
		var col: Dictionary = raw_col as Dictionary
		if bool(col.get("heirloom_locked", false)) and int(col.get("tier", 0)) <= c.realm_index + 1:
			col["heirloom_locked"] = false
			unlocked.append(str(col.get("id", "")))
	return unlocked


## Enforces the combined companion roster guard across [param c]'s full roster (`pre-existing + inherited`,
## Spirit Beasts Rule 5 & `AC-SB-22`):
## (1) Rule 5 max `1` combat-active `+1` Spirit Beast (`realm_index > c.realm_index`), keeping the #1 sorted
##     `(is_natal desc, realm_index desc, stage desc, bond_years desc, id asc)` and setting `active_in_combat = false`
##     on all remaining active `+1` beasts via `db.put("people", rec)`;
## (2) Capability #17 (*Beast Soul Union*) max `1` combat-active companion total across both Spirit Beasts and
##     Spirit Insect colonies via [method enforce_cap17_auto_bench] (`active_in_combat = false` on extra beasts
##     AND `deploy_count = 0` on extra colonies).
static func enforce_combined_roster_guard(c: Character, gd: GameData, db: WorldDB) -> Dictionary:
	var out := {
		"benched_cross_realm_beasts": [],
		"cap17": {},
	}
	if c == null:
		return out
	if db != null and not c.beasts.is_empty():
		var active_cross: Array = []
		for raw_id in c.beasts:
			var bid: String = str(raw_id)
			var rec: Dictionary = db.get_record("people", bid)
			if rec.is_empty() or not bool(rec.get("alive", false)) or str(rec.get("owner_id", "")) != c.id:
				continue
			if bool(rec.get("active_in_combat", true)) and int(rec.get("realm_index", 0)) > c.realm_index:
				active_cross.append(rec)
		if active_cross.size() > 1:
			active_cross.sort_custom(func(x: Dictionary, y: Dictionary) -> bool:
				var nx: bool = bool(x.get("is_natal", false))
				var ny: bool = bool(y.get("is_natal", false))
				if nx != ny:
					return nx
				var rx: int = int(x.get("realm_index", 0))
				var ry: int = int(y.get("realm_index", 0))
				if rx != ry:
					return rx > ry
				var sx: int = int(x.get("stage", 0))
				var sy: int = int(y.get("stage", 0))
				if sx != sy:
					return sx > sy
				var bx: float = float(x.get("bond_years", 0.0))
				var by: float = float(y.get("bond_years", 0.0))
				if not is_equal_approx(bx, by):
					return bx > by
				return str(x.get("id", "")) < str(y.get("id", "")))
			for i in range(1, active_cross.size()):
				var rec: Dictionary = active_cross[i]
				var bid: String = str(rec.get("id", ""))
				rec["active_in_combat"] = false
				if bid != "":
					db.sync_purse(bid)
					db.put("people", rec)
					(out["benched_cross_realm_beasts"] as Array).append(bid)
	if c.has_capability(17):
		out["cap17"] = enforce_cap17_auto_bench(c, gd, db)
	return out


## Additive idempotent `SAVE_VERSION = 3` companion migration and JSON integer coercion on a `WorldDB`
## `"people"` record (`ADR-0011`, `TR-save-001`, `AC-SB-14c`).
## Coerces JSON-widened floats back to `int` on all Spirit Beast and `insect_colonies` fields,
## migrates legacy `beast_tags` -> `tags` and missing `family_id`, and fills additive defaults
## (`active_in_combat = true`, `insect_colonies = []`, `injured_seasons = 0`, `tu_vi = 0.0`, same-turn flags `false`).
static func migrate_companion_record(rec: Dictionary, gd: GameData) -> void:
	if rec.is_empty():
		return
	if bool(rec.get("is_beast", false)):
		if not rec.has("tags") and rec.has("beast_tags") and rec["beast_tags"] is Array:
			rec["tags"] = Array(rec["beast_tags"]).duplicate()
			rec.erase("beast_tags")
		var fid: String = str(rec.get("family_id", ""))
		if fid == "" and gd != null and gd.registry != null and gd.registry.has_file("creatures_linh_thu"):
			fid = infer_family(gd.file("creatures_linh_thu"), beast_tags(rec))
			if fid != "":
				rec["family_id"] = fid
		rec["realm_index"] = int(rec.get("realm_index", 0))
		rec["stage"] = int(rec.get("stage", 0))
		if rec.has("level"):
			rec["level"] = int(rec.get("level", 1))
		if rec.has("level_peak"):
			rec["level_peak"] = int(rec.get("level_peak", rec.get("level", 1)))
		rec["loyalty"] = int(rec.get("loyalty", 0))
		rec["injured_seasons"] = maxi(0, int(rec.get("injured_seasons", 0)))
		if rec.has("born_year") and rec["born_year"] != null and (rec["born_year"] is int or rec["born_year"] is float):
			rec["born_year"] = int(rec["born_year"])
		if rec.get("bond") is Dictionary:
			var bond_d: Dictionary = rec["bond"] as Dictionary
			if bond_d.has("since") and bond_d["since"] != null and (bond_d["since"] is int or bond_d["since"] is float):
				bond_d["since"] = int(bond_d["since"])
		rec["tu_vi"] = maxf(0.0, float(rec.get("tu_vi", 0.0)))
		rec["bond_years"] = maxf(0.0, float(rec.get("bond_years", 0.0)))
		rec["advance_insight_pp"] = maxf(0.0, float(rec.get("advance_insight_pp", 0.0)))
		rec["is_natal"] = bool(rec.get("is_natal", false))
		rec["injured_this_season"] = bool(rec.get("injured_this_season", false))
		rec["hatched_this_season"] = bool(rec.get("hatched_this_season", false))
		rec["active_in_combat"] = bool(rec.get("active_in_combat", true))
		rec["nickname"] = str(rec.get("nickname", ""))
		rec["owner_id"] = str(rec.get("owner_id", ""))
		return
	if rec.has("insect_colonies") and rec["insect_colonies"] is Array:
		var norm: Array = []
		for raw_col in rec["insect_colonies"] as Array:
			if raw_col is Dictionary:
				norm.append(Character.normalize_insect_colony(raw_col as Dictionary))
		rec["insect_colonies"] = norm
	elif bool(rec.get("is_player", false)):
		rec["insect_colonies"] = []
