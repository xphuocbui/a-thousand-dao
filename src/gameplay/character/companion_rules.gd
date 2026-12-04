class_name CompanionRules
extends RefCounted
## Shared pure rules and helpers for Spirit Beasts ([BeastKeeper]) and Spirit Insect Colonies
## ([InsectColonyKeeper]) so both keepers depend strictly downward on [CompanionRules] with zero
## cyclic class references or runtime `load()` calls (`ADR-0001`).
##
## Covers:
## - Item spendability checks (`bound` / `reserved` / `consigned` / `destroyed_year`)
## - Spirit Garden Đạo Đồ keystone lookup (thread-safe frozen-[GameData] cache)
## - Cave Abode Spirit Beast Pen (`beast_pen`) effective level & protection helpers
## - Shared feeding discount, herb valuation, element matching, loyalty floors, and active-companion checks

const PEN_WORK_ID := "beast_pen"
const PEN_KEY := "w:beast_pen"
const FORBIDDEN_MATERIAL_ID := "linh_thach_khoang"
const CRAFT_BEASTS_HOOK := "craft:beasts"
const SPIRIT_GARDEN_EFFECT := "Spirit Garden"

const _MAX_CACHE: int = 64

static var _spirit_garden_nodes_cache: Dictionary = {}
static var _cache_mutex: Mutex = Mutex.new()


## Returns the unavailability reason code for [param item] when spending/consuming it:
## `"bound_item"` (unless [param allow_bound] is true), `"reserved_item"`, `"unavailable_item"`
## (consigned or destroyed), or `""` when the item is spendable.
static func item_unavailable_reason(item: Dictionary, allow_bound: bool = false) -> String:
	if item.is_empty():
		return "unavailable_item"
	if not allow_bound and bool(item.get("bound", false)):
		return "bound_item"
	if bool(item.get("reserved", false)):
		return "reserved_item"
	if bool(item.get("consigned", false)) or item.get("destroyed_year", null) != null:
		return "unavailable_item"
	return ""


## True iff [param item] is non-empty and not `bound` (unless [param allow_bound]), `reserved`,
## `consigned`, or `destroyed_year`-marked.
static func is_item_spendable(item: Dictionary, allow_bound: bool = false) -> bool:
	return item_unavailable_reason(item, allow_bound) == ""


## Returns the cached Đạo Đồ node IDs hosting the **Spirit Garden** keystone in [param gd].
static func spirit_garden_node_ids(gd: GameData) -> Array:
	if gd == null:
		return []
	var gid: int = gd.get_instance_id()
	var dm_src: Variant = gd.file("dao_do_map") if (gd.registry != null and gd.registry.has_file("dao_do_map")) else null
	_cache_mutex.lock()
	var existing: Variant = _spirit_garden_nodes_cache.get(gid, null)
	if existing is Dictionary and is_instance_id_valid(gid) and is_same(instance_from_id(gid), gd):
		var ed: Dictionary = existing as Dictionary
		if is_same(ed.get("src", null), dm_src):
			var cached_ids: Array = ed.get("ids", [])
			_cache_mutex.unlock()
			return cached_ids
	_cache_mutex.unlock()

	var out: Array = []
	if dm_src is Dictionary:
		for raw_n in (dm_src as Dictionary).get("nodes", []):
			if not (raw_n is Dictionary):
				continue
			var nd: Dictionary = raw_n as Dictionary
			var eff: String = str(nd.get("effect", ""))
			if eff == SPIRIT_GARDEN_EFFECT or eff.split(" (")[0] == SPIRIT_GARDEN_EFFECT:
				out.append(int(nd.get("id", -1)))

	_cache_mutex.lock()
	if _spirit_garden_nodes_cache.size() >= _MAX_CACHE:
		var dead_ids: Array = []
		for cid in _spirit_garden_nodes_cache:
			if not is_instance_id_valid(int(cid)) or instance_from_id(int(cid)) == null:
				dead_ids.append(cid)
		for cid in dead_ids:
			_spirit_garden_nodes_cache.erase(cid)
		if _spirit_garden_nodes_cache.size() >= _MAX_CACHE:
			_spirit_garden_nodes_cache.clear()
	_spirit_garden_nodes_cache[gid] = {"src": dm_src, "ids": out}
	_cache_mutex.unlock()
	return out


## True iff [param c] has the Đạo Đồ Wood keystone **Spirit Garden** (*Linh Viên*) active
## (Rule 5, F1, `effects.md:813`). Checks [param sheet], [param tree], and `c.tree_nodes`.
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
	for nid in spirit_garden_node_ids(gd):
		if c.tree_nodes.has(nid):
			return true
	return false


## Effective level of [param c]'s home Spirit Beast Pen (`beast_pen`) regardless of current location.
static func pen_eff_at_home(gd: GameData, db: WorldDB, c: Character) -> int:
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


## Effective Spirit Beast Pen level at [param c]'s current location (`0` when away from home).
static func pen_eff_here(gd: GameData, db: WorldDB, c: Character) -> int:
	if gd == null or db == null or c == null:
		return 0
	if c.home_id == "" or c.location_id != c.home_id:
		return 0
	return pen_eff_at_home(gd, db, c)


## True iff [param c] has an active (`level >= 1`, non-left) Spirit Beast Pen at their home place.
static func has_active_pen(gd: GameData, db: WorldDB, c: Character) -> bool:
	return pen_eff_at_home(gd, db, c) >= 1


## Persistent `+1` Insect Colony slot bonus granted anywhere on the map while [method has_active_pen] is true.
static func colony_slots_pen_bonus(gd: GameData, db: WorldDB, c: Character) -> int:
	return 1 if has_active_pen(gd, db, c) else 0


## True iff dormant Spirit Insect colonies are protected from post-grace (`> 8` seasons) dormancy decay.
static func dormancy_decay_protected(gd: GameData, db: WorldDB, c: Character) -> bool:
	return has_active_pen(gd, db, c)


## True iff [param c] holds any trait opening `"craft:beasts"` (`beast_tamer`, `beast_bonded`, `wild_raised`).
static func character_has_craft_beasts(gd: GameData, c: Character) -> bool:
	if gd == null or c == null or c.npc_traits.is_empty():
		return false
	if gd.registry == null or not gd.registry.has_file(NpcTraits.FILE):
		return false
	return NpcTraits.opened_hooks(gd, {"npc_traits": c.npc_traits}).has(CRAFT_BEASTS_HOOK)


## Uncapped raw feed-discount share `feed_cut_raw` (F4) for [param c].
static func character_feed_cut_raw(gd: GameData, db: WorldDB, c: Character) -> float:
	if gd == null or c == null:
		return 0.0
	var cfg: Dictionary = gd.file("creatures_linh_thu")
	var moc: float = maxf(0.0, c.linh_can.purity("moc"))
	var pen: int = pen_eff_here(gd, db, c)
	var raw: float = moc * float(cfg.get("feed_cut_moc_per_purity", 0.0025))
	raw += float(pen) * float(cfg.get("feed_cut_pen_per_level", 0.03))
	if character_has_craft_beasts(gd, c):
		raw += float(cfg.get("feed_cut_craft_beasts", 0.20))
	return maxf(0.0, raw)


## Asymptotic feed discount `feed_cut` (F4) strictly in `[0.0, feed_cut_asym)` for [param c].
static func character_feed_cut(gd: GameData, db: WorldDB, c: Character) -> float:
	if gd == null or c == null:
		return 0.0
	var raw: float = character_feed_cut_raw(gd, db, c)
	if raw <= 0.0:
		return 0.0
	var cfg: Dictionary = gd.file("creatures_linh_thu")
	var asym: float = float(cfg.get("feed_cut_asym", 0.45))
	var half: float = maxf(1e-9, float(cfg.get("feed_cut_half", 0.45)))
	return asym * raw / (raw + half)


## Companion-input valuation of an herb item: `max(1, floor(base_value * min(1.0, E(age))))`.
static func herb_credit(gd: GameData, item: Dictionary) -> int:
	var tpl: String = str(item.get("template", ""))
	var hdef: Dictionary = gd.herb(tpl)
	var base_v: float = float(hdef.get("base_value", item.get("base_value", 1)))
	var age: float = float(item.get("age", 0.0))
	var eq: float = ItemFactory.equivalents_at(gd, tpl, age)
	return maxi(1, int(floor(base_v * minf(1.0, eq))))


## Minimum loyalty required for beast [param rec] to deploy in combat or grant mount travel speed.
static func loyalty_min_for(gd: GameData, owner_realm: int, rec: Dictionary) -> int:
	var loy_cfg: Dictionary = gd.file("creatures_linh_thu").get("loyalty", {}) if gd != null else {}
	if int(rec.get("realm_index", 0)) > owner_realm:
		return int(loy_cfg.get("min_deploy_cross_realm", 60))
	return int(loy_cfg.get("min_deploy", 30))


## Returns a mutable copy of a beast's tags, reading canonical `"tags"` and falling back to `"beast_tags"`.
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


## Resolves a beast record's primary element per Rule 6 (`combat.strikes` -> highest root purity -> family default).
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


## True iff [param c] already has at least one combat-active living companion (beast or deployed non-dormant colony).
static func has_any_active_companion(db: WorldDB, c: Character) -> bool:
	if c == null:
		return false
	if db != null:
		for raw_id in c.beasts:
			var rec: Dictionary = db.peek_record("people", str(raw_id))
			if rec.is_empty() or not bool(rec.get("alive", false)) or str(rec.get("owner_id", "")) != c.id:
				continue
			if bool(rec.get("active_in_combat", true)):
				return true
	var cols: Variant = c.get("insect_colonies")
	if cols is Array:
		for raw_col in cols as Array:
			if raw_col is Dictionary:
				var cd: Dictionary = raw_col as Dictionary
				if str(cd.get("mode", "")) != "dormant" and int(cd.get("deploy_count", 0)) > 0:
					return true
	return false
