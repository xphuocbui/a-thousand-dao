extends RefCounted
## Venue/active-auction indices, house lot pool spawning, bidder affordability pools,
## and formula helpers for [MarketAuctions].

const _MarketAppraisal := preload("res://src/gameplay/economy/market_appraisal.gd")
const _MarketEval := preload("res://src/gameplay/economy/market_eval.gd")
const _MarketPavilion := preload("res://src/gameplay/economy/market_pavilion.gd")

const TABLE := "auctions"
const AUCTION_OWNER_PREFIX := "auction:"
const CLAIM_OWNER_PREFIX := "claim:"
const PENDING_REFUND_KEY := "_pending_auction_refund"

## Canonical House-lot category key order for `auction.house_category_weights`
## (and uniform `1/8` fallback when weights are absent/empty).
const _HOUSE_CATS: Array[String] = [
	"artifact",
	"phu_bao",
	"artifact_blueprint",
	"diagram_manual",
	"talisman_pattern",
	"storage",
	"beast_egg",
	"insect_brood",
]

## Cached per-WorldDB static venue list (`great_seat`/`city` with `market == true`, pre-sorted by `id`
## with precomputed `RngUtils.keyed_index("auc_sched:%s" % pid, 16)`) and `place_id -> region_id` map.
## Keyed by `(db_id, place_count)` with `is_same(instance_from_id(db_id), db)` validation (zero WeakRef / RefCounted leaks).
static var place_cache_db_id: int = 0
static var place_cache_count: int = -1
static var place_cache_venue_ids := PackedStringArray()
static var place_cache_venue_hashes := PackedInt64Array()
static var place_cache_region_map: Dictionary = {}        # place_id -> region_id
static var place_cache_places_by_region: Dictionary = {}  # region_id -> Array[String] of place_id

## Cached per-WorldDB set of active (`"announced"` / `"open"`) auction IDs plus `(place_id, fire_season)`
## lookup so settled/cancelled historical auctions are not linearly scanned on every tick/death.
## Invalidates automatically if `db` or `db.count(TABLE)` changes.
static var active_auc_db_id: int = 0
static var active_auc_total_count: int = -1
static var active_auc_ids: Dictionary = {}        # auc_id -> true
static var auc_by_place_fire: Dictionary = {}     # "place_id|fire_season" -> auc_id

## Cached per-GameData sorted House-lot candidate pools (validated by `instance_from_id`; zero strong refs).
static var house_gd_id: int = 0
static var house_cache: Dictionary = {}


## Clears cached per-WorldDB venue and active-auction indices (primarily for test isolation).

## Pool/cache helper `clear_caches` for [MarketAuctions].
static func clear_caches() -> void:
	place_cache_db_id = 0
	place_cache_count = -1
	place_cache_venue_ids.clear()
	place_cache_venue_hashes.clear()
	place_cache_region_map.clear()
	place_cache_places_by_region.clear()
	active_auc_db_id = 0
	active_auc_total_count = -1
	active_auc_ids.clear()
	auc_by_place_fire.clear()
	house_gd_id = 0
	house_cache.clear()

## Evicts per-WorldDB venue and active-auction indices for [param db_id] without touching global GameData caches.
static func evict_db_cache(db_id: int) -> void:
	if place_cache_db_id == db_id:
		place_cache_db_id = 0
		place_cache_count = -1
		place_cache_venue_ids.clear()
		place_cache_venue_hashes.clear()
		place_cache_region_map.clear()
		place_cache_places_by_region.clear()
	if active_auc_db_id == db_id:
		active_auc_db_id = 0
		active_auc_total_count = -1
		active_auc_ids.clear()
		auc_by_place_fire.clear()

# --- Config & Pure Formula Helpers ------------------------------------------------

## Returns the `auction` configuration block from `assets/data/economy.json`.
static func config(gd: GameData) -> Dictionary:
	if gd == null or gd.registry == null or not gd.registry.has_file(WorldEconomy.FILE):
		return {}
	var raw: Variant = gd.file(WorldEconomy.FILE).get("auction", null)
	return raw as Dictionary if raw is Dictionary else {}

## Picks a House-lot category deterministically in canonical `_HOUSE_CATS` key order
## using `auction.house_category_weights` from `assets/data/economy.json`.
## Falls back to a uniform `1/8` draw over `_HOUSE_CATS` when `house_category_weights`
## is absent, empty, or contains no positive weights for canonical categories.
static func pick_house_category(gd: GameData, arng: RandomNumberGenerator) -> String:
	var raw_w: Variant = config(gd).get("house_category_weights", null)
	if raw_w is Dictionary and not (raw_w as Dictionary).is_empty():
		var wmap: Dictionary = raw_w as Dictionary
		var cats: Array[String] = []
		var weights: Array[float] = []
		var total: float = 0.0
		for cat in _HOUSE_CATS:
			var w: float = maxf(0.0, float(wmap.get(cat, 0.0)))
			if w > 0.0:
				cats.append(cat)
				weights.append(w)
				total += w
		if total > 0.0:
			var u: float = arng.randf() * total
			var acc: float = 0.0
			for i in cats.size():
				acc += weights[i]
				if u < acc:
					return cats[i]
			return cats[cats.size() - 1]
	return _HOUSE_CATS[arng.randi_range(0, _HOUSE_CATS.size() - 1)]

## Owner id used for items held in escrow by auction [param auction_id].
static func auction_owner(auction_id: String) -> String:
	return AUCTION_OWNER_PREFIX + auction_id

## Owner id used for a player's non-decaying Place Claim Box at [param place_id].
static func claim_owner(place_id: String, person_id: String) -> String:
	return "%s%s:%s" % [CLAIM_OWNER_PREFIX, place_id, person_id]

## Minimum bid step `step(b) = max(bid_step_min, ceil(bid_step_rate * b))` (default `max(10, ceil(0.05 * b))`).
static func bid_step(gd: GameData, bid: int) -> int:
	var cfg: Dictionary = config(gd)
	var smin: int = maxi(1, int(cfg.get("bid_step_min", 10)))
	var rate: float = float(cfg.get("bid_step_rate", 0.05))
	return maxi(smin, int(ceil(rate * float(maxi(0, bid)) - 1e-9)))

## Player listing fee deposit `max(1, floor(listing_fee_rate * V_appraised))` (`0.02 * V`).
static func listing_fee_of(gd: GameData, v_appraised: int) -> int:
	var rate: float = float(config(gd).get("listing_fee_rate", 0.02))
	return maxi(1, int(floor(rate * float(maxi(1, v_appraised)))))

## House lot reserve `max(1, ceil(house_reserve_mult * V_appraised - 1e-6))` (`1.15 * V`).
static func house_reserve_of(gd: GameData, v_appraised: int) -> int:
	var mult: float = float(config(gd).get("house_reserve_mult", 1.15))
	return maxi(1, int(ceil(mult * float(maxi(1, v_appraised)) - 1e-6)))

## NPC consignment reserve `max(1, ceil(npc_reserve_mult * V_appraised - 1e-6))` (`0.90 * V`).
static func npc_reserve_of(gd: GameData, v_appraised: int) -> int:
	var mult: float = float(config(gd).get("npc_reserve_mult", 0.90))
	return maxi(1, int(ceil(mult * float(maxi(1, v_appraised)) - 1e-6)))

## Maximum allowed player reserve `max(listing_fee, floor(player_reserve_max_mult * V_appraised))` (`10 * V`).
static func player_reserve_max_of(gd: GameData, v_appraised: int) -> int:
	var fee: int = listing_fee_of(gd, v_appraised)
	var mult: float = float(config(gd).get("player_reserve_max_mult", 10.0))
	return maxi(fee, int(floor(mult * float(maxi(1, v_appraised)))))

## Returns a Dictionary `{region_id: true}` for every region whose Great Seat currently has an
## `"announced"` auction (`T-4..T-1`), used by `WorldMoney` to pause Formula J `s_spend` for living
## `realm >= 2` NPCs (market.md Rule 10 Ch. 2C, AC-MK-13d). Pure read-only.
static func s_spend_paused_regions(db: WorldDB) -> Dictionary:
	var out: Dictionary = {}
	if db == null or db.count(TABLE) == 0:
		return out
	for auc in active_auctions(db):
		if str(auc.get("status", "")) != "announced":
			continue
		var is_gs: bool = bool(auc.get("is_great_seat", false))
		var pid: String = str(auc.get("place_id", ""))
		if not is_gs and pid != "":
			is_gs = str(db.get_record("places", pid).get("kind", "")) == "great_seat"
		if not is_gs:
			continue
		var rid: String = str(auc.get("region_id", ""))
		if rid == "" and pid != "":
			ensure_place_cache(db)
			rid = str(place_cache_region_map.get(pid, ""))
		if rid != "":
			out[rid] = true
	return out

## Per-sect seasonal cash cost (`stipends + cash_costs`) used for surplus treasury calculations (Formula F7).
static func sect_cost(db: WorldDB, sect_id: String) -> float:
	if db == null or sect_id == "":
		return 0.0
	var stip_rec: Dictionary = db.get_record(MoneyLedger.TABLE, "m_stipends")
	var by_s: Variant = stip_rec.get("by_sect", null)
	var stip: float = float((by_s as Dictionary).get(sect_id, 0.0)) if by_s is Dictionary else 0.0
	var srec: Dictionary = db.get_record("sects", sect_id)
	return stip + float(srec.get("cash_costs", 0.0))

## Initializes per-sect conserved Elder auction budgets `sect_auction_budget_rem[sid]` at fire time `T`
## (`floor(sect_support_frac * max(0.0, treasury - reserve_mult * sect_cost(sid)))` for active, non-Strained
## sects at Great-Seat Auctions; empty Dictionary at non-Great-Seat Auctions; market.md Formula F7).
static func init_sect_auction_budgets(gd: GameData, db: WorldDB, is_great_seat: bool) -> Dictionary:
	var out: Dictionary = {}
	if not is_great_seat or gd == null or db == null:
		return out
	var frac: float = float(config(gd).get("sect_support_frac", 0.15))
	var reserve_mult: float = float(gd.file(WorldEconomy.FILE).get("money", {}).get("reserve_mult", 4)) if gd.registry != null and gd.registry.has_file(WorldEconomy.FILE) else 4.0
	for s in db.all("sects"):
		if str(s.get("status", "")) != "active":
			continue
		var st_state: String = str(s.get("state", "steady"))
		if st_state == "strained" or st_state == "collapsing":
			continue
		var sid: String = str(s.get("id", ""))
		if sid == "":
			continue
		var tr: float = float(s.get("treasury", 0.0))
		var cost: float = sect_cost(db, sid)
		var surplus: float = maxf(0.0, tr - reserve_mult * cost)
		out[sid] = maxi(0, int(floor(frac * surplus)))
	return out

## Un-gated projected Great-Seat Elder sect support (`sect_support_est`), scoped strictly to `T-2`
## Stage-2A affordability pre-filtering or as the live remaining pool read before gating into `sect_support_2b`
## at fire time `T` (market.md Formula F7, AC-MK-13a). Always `0` when `npc.sect_id == consignor_sect_id`.
static func sect_support_est_of(
	gd: GameData,
	db: WorldDB,
	npc: Dictionary,
	is_great_seat: bool,
	consignor_sect_id: String,
	sect_budgets_rem: Variant = null
) -> int:
	if not is_great_seat or npc.is_empty():
		return 0
	var rank: String = str(npc.get("sect_rank", ""))
	if rank != "truong_lao" and rank != "tong_chu":
		return 0
	var sid: String = str(npc.get("sect_id", ""))
	if sid == "" or sid == consignor_sect_id:
		return 0
	if sect_budgets_rem is Dictionary:
		return maxi(0, int((sect_budgets_rem as Dictionary).get(sid, 0)))
	if db == null:
		return 0
	var srec: Dictionary = db.get_record("sects", sid)
	if srec.is_empty() or str(srec.get("status", "")) != "active":
		return 0
	var st_state: String = str(srec.get("state", "steady"))
	if st_state == "strained" or st_state == "collapsing":
		return 0
	var frac: float = float(config(gd).get("sect_support_frac", 0.15))
	var reserve_mult: float = float(gd.file(WorldEconomy.FILE).get("money", {}).get("reserve_mult", 4)) if gd != null and gd.registry != null and gd.registry.has_file(WorldEconomy.FILE) else 4.0
	var tr: float = float(srec.get("treasury", 0.0))
	var surplus: float = maxf(0.0, tr - reserve_mult * sect_cost(db, sid))
	return maxi(0, int(floor(frac * surplus)))

## Exact `g_eval > 0.0 AND fit_raw >= 0.0`-gated Great-Seat Elder sect support (`sect_support` / `sect_support_2b`,
## market.md Formula F7). Enforces `sect_support == 0` whenever `g_eval <= 0.0`, `fit_raw < 0.0`, or
## `npc.sect_id == consignor_sect_id`.
static func sect_support_gated(
	gd: GameData,
	db: WorldDB,
	npc: Dictionary,
	is_great_seat: bool,
	consignor_sect_id: String,
	g_eval: float,
	fit_raw: float,
	v_npc: int,
	cash_max: int,
	sect_budgets_rem: Variant = null
) -> int:
	if g_eval <= 0.0 or fit_raw < 0.0:
		return 0
	var est: int = sect_support_est_of(gd, db, npc, is_great_seat, consignor_sect_id, sect_budgets_rem)
	if est <= 0:
		return 0
	return mini(est, maxi(0, v_npc - cash_max))

## Pool/cache helper `house_pool_for` for [MarketAuctions].
static func house_pool_for(gd: GameData, items: ItemFactory) -> Dictionary:
	if gd == null:
		return {}
	var gid: int = gd.get_instance_id()
	if house_gd_id == gid and is_instance_id_valid(house_gd_id) and is_same(instance_from_id(house_gd_id), gd):
		return house_cache
	var max_uses_pills: Array[String] = []
	for r in gd.recipes():
		if not (r is Dictionary):
			continue
		var eff_v: Variant = r.get("effect", null)
		if eff_v is Dictionary and int((eff_v as Dictionary).get("max_uses", 0)) > 0:
			var rid: String = str(r.get("id", ""))
			if rid != "":
				max_uses_pills.append(rid)
	max_uses_pills.sort()

	var bp_g2: Array[String] = []
	var bp_g23: Array[String] = []
	if gd.registry != null and gd.registry.has_file("items_named"):
		for nv in Array(gd.file("items_named").get("named", [])):
			if nv is Dictionary:
				var nd: Dictionary = nv as Dictionary
				var g: int = int(nd.get("grade", -1))
				var nid: String = str(nd.get("id", ""))
				if nid != "" and (g == 2 or g == 3) and items.is_craftable_named(nid):
					if g == 2:
						bp_g2.append(nid)
					bp_g23.append(nid)
	bp_g2.sort()
	bp_g23.sort()

	var dm_g2: Array[String] = []
	var dm_g23: Array[String] = []
	if gd.registry != null and gd.registry.has_file("crafting_diagrams"):
		for dv in Array(gd.file("crafting_diagrams").get("diagrams", [])):
			if dv is Dictionary:
				var dd: Dictionary = dv as Dictionary
				var g: int = int(dd.get("grade", -1))
				var did: String = str(dd.get("id", ""))
				if did != "" and did != "truong_xa" and (g == 2 or g == 3):
					if g == 2:
						dm_g2.append(did)
					dm_g23.append(did)
	dm_g2.sort()
	dm_g23.sort()

	var fams: Array[String] = []
	if gd.registry != null and gd.registry.has_file("creatures_linh_thu"):
		var fm: Variant = gd.file("creatures_linh_thu").get("beast_families", null)
		if fm is Dictionary:
			for k in (fm as Dictionary).keys():
				fams.append(str(k))
	fams.sort()

	var sps: Array[String] = []
	if gd.registry != null and gd.registry.has_file("creatures_linh_trung"):
		var sm: Variant = gd.file("creatures_linh_trung").get("species", null)
		if sm is Dictionary:
			for k in (sm as Dictionary).keys():
				sps.append(str(k))
	sps.sort()

	house_gd_id = gid
	house_cache = {
		"max_uses_pills": max_uses_pills,
		"bp_g2": bp_g2,
		"bp_g23": bp_g23,
		"dm_g2": dm_g2,
		"dm_g23": dm_g23,
		"beast_fams": fams,
		"insect_sps": sps,
	}
	return house_cache

## Pool/cache helper `spawn_house_max_uses_pill` for [MarketAuctions].
static func spawn_house_max_uses_pill(gd: GameData, items: ItemFactory, arng: RandomNumberGenerator, house_pools: Dictionary = {}) -> Dictionary:
	var pools: Dictionary = house_pools if not house_pools.is_empty() else house_pool_for(gd, items)
	var cands: Array = pools.get("max_uses_pills", []) as Array
	if cands.is_empty():
		return {}
	var chosen: String = str(cands[arng.randi_range(0, cands.size() - 1)])
	return items.pill(chosen, 1, 1)

## Pool/cache helper `spawn_house_lot_item` for [MarketAuctions].
static func spawn_house_lot_item(gd: GameData, items: ItemFactory, arng: RandomNumberGenerator, is_great_seat: bool, house_pools: Dictionary = {}) -> Dictionary:
	var pools: Dictionary = house_pools if not house_pools.is_empty() else house_pool_for(gd, items)
	var cat: String = pick_house_category(gd, arng)
	match cat:
		"artifact":
			var tier: int = arng.randi_range(2, 4) if is_great_seat else arng.randi_range(2, 3)
			var grade: int = arng.randi_range(2, 3) if is_great_seat else 2
			return items.artifact(arng, tier, grade)
		"phu_bao":
			var pb_tier: int = arng.randi_range(2, 3) if is_great_seat else 2
			var elems: Array[String] = ["kim", "moc", "thuy", "hoa", "tho"]
			var el: String = elems[arng.randi_range(0, elems.size() - 1)]
			var pb_tpl: String = "phu_bao_t%d" % pb_tier
			return items.phu_bao(pb_tier, pb_tpl, el, -1, "", {
				"template": pb_tpl,
				"name": "Phù Bảo T%d (%s)" % [pb_tier, el],
			})
		"artifact_blueprint":
			var bps: Array = (pools.get("bp_g23", []) if is_great_seat else pools.get("bp_g2", [])) as Array
			if bps.is_empty():
				return items.artifact(arng, 2, 2)
			return items.artifact_blueprint(str(bps[arng.randi_range(0, bps.size() - 1)]), 1)
		"diagram_manual":
			var dms: Array = (pools.get("dm_g23", []) if is_great_seat else pools.get("dm_g2", [])) as Array
			if dms.is_empty():
				return items.artifact(arng, 2, 2)
			return items.diagram_manual(str(dms[arng.randi_range(0, dms.size() - 1)]))
		"talisman_pattern":
			var pb_tier_p: int = 3 if (is_great_seat and arng.randf() < 0.4) else 2
			return items.talisman_pattern("phu_bao_t%d" % pb_tier_p, pb_tier_p, true)
		"storage":
			var sr: int = arng.randi_range(3, 5) if is_great_seat else arng.randi_range(3, 4)
			return items.storage(sr)
		"beast_egg":
			var fams: Array = pools.get("beast_fams", []) as Array
			if fams.is_empty():
				return items.storage(3)
			var er: int = arng.randi_range(3, 4) if is_great_seat else 3
			return items.beast_egg(str(fams[arng.randi_range(0, fams.size() - 1)]), er)
		"insect_brood":
			var sps: Array = pools.get("insect_sps", []) as Array
			if sps.is_empty():
				return items.storage(3)
			return items.insect_brood(str(sps[arng.randi_range(0, sps.size() - 1)]), 1)
	return items.artifact(arng, 2, 2)

# --- Internal Helpers -------------------------------------------------------------

## Pool/cache helper `ensure_place_cache` for [MarketAuctions].
static func ensure_place_cache(db: WorldDB) -> void:
	if db == null:
		return
	var db_id: int = db.get_instance_id()
	var pcount: int = db.count("places")
	if place_cache_db_id == db_id and place_cache_count == pcount \
			and is_instance_id_valid(place_cache_db_id) \
			and is_same(instance_from_id(place_cache_db_id), db):
		return
	place_cache_db_id = db_id
	place_cache_count = pcount
	place_cache_venue_ids.clear()
	place_cache_venue_hashes.clear()
	place_cache_region_map.clear()
	place_cache_places_by_region.clear()
	var vids: Array[String] = []
	for p in db.all("places"):
		var pid: String = str(p.get("id", ""))
		if pid == "":
			continue
		var rid: String = str(p.get("region_id", ""))
		place_cache_region_map[pid] = rid
		if rid != "":
			if not place_cache_places_by_region.has(rid):
				place_cache_places_by_region[rid] = []
			(place_cache_places_by_region[rid] as Array).append(pid)
		if not bool(p.get("market", false)):
			continue
		var pk: String = str(p.get("kind", ""))
		if pk == "great_seat" or pk == "city":
			vids.append(pid)
	vids.sort()
	var n: int = vids.size()
	place_cache_venue_ids.resize(n)
	place_cache_venue_hashes.resize(n)
	for i in n:
		var vid: String = vids[i]
		place_cache_venue_ids[i] = vid
		place_cache_venue_hashes[i] = RngUtils.keyed_index("auc_sched:%s" % vid, 16)

## Pool/cache helper `ensure_active_auctions` for [MarketAuctions].
static func ensure_active_auctions(db: WorldDB) -> void:
	if db == null:
		return
	var db_id: int = db.get_instance_id()
	var acount: int = db.count(TABLE)
	if active_auc_db_id == db_id and active_auc_total_count == acount \
			and is_instance_id_valid(active_auc_db_id) \
			and is_same(instance_from_id(active_auc_db_id), db):
		return
	active_auc_db_id = db_id
	active_auc_total_count = acount
	active_auc_ids.clear()
	auc_by_place_fire.clear()
	if acount == 0:
		return
	for raw_a in db.all(TABLE):
		if not (raw_a is Dictionary):
			continue
		var a: Dictionary = raw_a as Dictionary
		var aid: String = str(a.get("id", ""))
		if aid == "":
			continue
		var st: String = str(a.get("status", ""))
		if st == "announced" or st == "open":
			active_auc_ids[aid] = true
		var pfk: String = "%s|%d" % [str(a.get("place_id", "")), int(a.get("fire_season", -1))]
		if not auc_by_place_fire.has(pfk):
			auc_by_place_fire[pfk] = aid

## Pool/cache helper `active_auctions` for [MarketAuctions].
static func active_auctions(db: WorldDB) -> Array:
	var out: Array = []
	if db == null or db.count(TABLE) == 0:
		return out
	ensure_active_auctions(db)
	var stale: Array = []
	for aid_v in active_auc_ids:
		var aid: String = str(aid_v)
		var auc: Dictionary = db.get_record(TABLE, aid)
		if auc.is_empty():
			stale.append(aid)
			continue
		var st: String = str(auc.get("status", ""))
		if st != "announced" and st != "open":
			stale.append(aid)
			continue
		out.append(auc)
	for sid in stale:
		active_auc_ids.erase(sid)
	return out

## Pool/cache helper `register_active_auction` for [MarketAuctions].
static func register_active_auction(db: WorldDB, auc_id: String, place_id: String, fire_season: int) -> void:
	if db == null or auc_id == "":
		return
	var db_id: int = db.get_instance_id()
	var acount: int = db.count(TABLE)
	if active_auc_db_id == db_id and active_auc_total_count == acount - 1 \
			and is_instance_id_valid(active_auc_db_id) \
			and is_same(instance_from_id(active_auc_db_id), db):
		active_auc_total_count = acount
		active_auc_ids[auc_id] = true
		var pfk: String = "%s|%d" % [place_id, fire_season]
		if not auc_by_place_fire.has(pfk):
			auc_by_place_fire[pfk] = auc_id
	else:
		active_auc_total_count = -1

## Pool/cache helper `mark_auction_inactive` for [MarketAuctions].
static func mark_auction_inactive(db: WorldDB, auc_id: String) -> void:
	if db == null or auc_id == "":
		return
	if active_auc_db_id == db.get_instance_id() \
			and is_instance_id_valid(active_auc_db_id) \
			and is_same(instance_from_id(active_auc_db_id), db):
		active_auc_ids.erase(auc_id)

## Pool/cache helper `find_auction` for [MarketAuctions].
static func find_auction(db: WorldDB, place_id: String, fire_season: int) -> String:
	if db == null or db.count(TABLE) == 0:
		return ""
	ensure_active_auctions(db)
	return str(auc_by_place_fire.get("%s|%d" % [place_id, fire_season], ""))

## Pool/cache helper `active_holder_sect_id` for [MarketAuctions].
static func active_holder_sect_id(db: WorldDB, place_id: String) -> String:
	if db == null or place_id == "":
		return ""
	var place: Dictionary = db.get_record("places", place_id)
	for pk in ["holder", "sect_id"]:
		var sid: String = str(place.get(pk, ""))
		if sid != "":
			var srec: Dictionary = db.get_record("sects", sid)
			if not srec.is_empty() and str(srec.get("status", "active")) == "active":
				return sid
	return ""

## Pool/cache helper `is_venue_closed` for [MarketAuctions].
static func is_venue_closed(db: WorldDB, place_id: String) -> bool:
	if db == null or place_id == "":
		return true
	var place: Dictionary = db.get_record("places", place_id)
	if place.is_empty():
		return true
	# Check holding sect if place names one.
	for pk in ["holder", "sect_id"]:
		var sid: String = str(place.get(pk, ""))
		if sid != "":
			var srec: Dictionary = db.get_record("sects", sid)
			if srec.is_empty() or str(srec.get("status", "active")) != "active":
				return true
			return false
	# Otherwise check regional market sect.
	var msid: String = MoneyLedger.market_sect_of(db, place_id)
	if msid != "":
		var msrec: Dictionary = db.get_record("sects", msid)
		if msrec.is_empty() or str(msrec.get("status", "active")) != "active":
			return true
	return false

## Pool/cache helper `consignor_sect_of` for [MarketAuctions].
static func consignor_sect_of(db: WorldDB, lot: Dictionary) -> String:
	var cid: String = str(lot.get("consignor_id", ""))
	if cid == "":
		return ""
	var stored: String = str(lot.get("consignor_sect_id", ""))
	if stored != "":
		return stored
	if db != null:
		return str(db.peek_record("people", cid).get("sect_id", ""))
	return ""

## Pool/cache helper `auction_has_player_lot` for [MarketAuctions].
static func auction_has_player_lot(auc: Dictionary, player_id: String) -> bool:
	if player_id == "":
		return false
	for raw_l in Array(auc.get("lots", [])):
		if raw_l is Dictionary and str((raw_l as Dictionary).get("consignor_id", "")) == player_id:
			return true
	return false

## Pool/cache helper `sort_npcs_by_id` for [MarketAuctions].
static func sort_npcs_by_id(arr: Array) -> void:
	var n: int = arr.size()
	if n <= 1:
		return
	var id_map: Dictionary = {}
	var ids := PackedStringArray()
	ids.resize(n)
	for i in n:
		var p: Dictionary = arr[i] as Dictionary
		var pid: String = str(p.id)
		ids[i] = pid
		id_map[pid] = p
	ids.sort()
	for i in n:
		arr[i] = id_map[ids[i]]

## Pool/cache helper `collect_allowed_regions` for [MarketAuctions].
static func collect_allowed_regions(db: WorldDB, place_id: String, reg_id: String, market_sect_id: String, out_regs: Dictionary) -> bool:
	var eff_reg: String = reg_id
	if eff_reg == "" and place_id != "":
		eff_reg = str(place_cache_region_map.get(place_id, ""))
	var place_reg: String = str(place_cache_region_map.get(place_id, "")) if place_id != "" else ""
	var local_regs: Dictionary = {}
	if eff_reg != "":
		local_regs[eff_reg] = true
	if market_sect_id != "":
		var mrec: Dictionary = db.get_record(WorldEconomy.TABLE, WorldEconomy.market_id(market_sect_id))
		var mregs: Variant = mrec.get("regions", null)
		if mregs is Dictionary:
			for rk in (mregs as Dictionary):
				var rks: String = str(rk)
				if rks != "":
					local_regs[rks] = true
	if local_regs.is_empty():
		return false
	if place_id != "" and (place_reg == "" or not local_regs.has(place_reg)):
		return false
	for rk in local_regs:
		out_regs[rk] = true
	return true

## Pool/cache helper `top_k_npcs_by_id` for [MarketAuctions].
static func top_k_npcs_by_id(arr: Array, k: int) -> Array:
	var n: int = arr.size()
	if n <= 1 or k <= 0:
		return arr.slice(0, maxi(0, k)) if n > 0 and k > 0 else []
	if n <= k * 2:
		var cp: Array = arr.duplicate()
		sort_npcs_by_id(cp)
		return cp if n <= k else cp.slice(0, k)
	var top_ids: Array[String] = []
	var id_map: Dictionary = {}
	var cutoff: String = ""
	for raw_p in arr:
		var p: Dictionary = raw_p as Dictionary
		var pid: String = str(p.id)
		if top_ids.size() < k:
			top_ids.append(pid)
			id_map[pid] = p
			if top_ids.size() == k:
				top_ids.sort()
				cutoff = top_ids[k - 1]
		elif pid < cutoff:
			var evicted: String = top_ids[k - 1]
			id_map.erase(evicted)
			id_map[pid] = p
			var ins: int = k - 2
			while ins >= 0 and top_ids[ins] > pid:
				top_ids[ins + 1] = top_ids[ins]
				ins -= 1
			top_ids[ins + 1] = pid
			cutoff = top_ids[k - 1]
	if top_ids.size() < k:
		top_ids.sort()
	var out: Array = []
	out.resize(top_ids.size())
	for i in top_ids.size():
		out[i] = id_map[top_ids[i]]
	return out

## Pool/cache helper `v_appraised_fast` for [MarketAuctions].
static func v_appraised_fast(gd: GameData, items: ItemFactory, item: Dictionary) -> int:
	if gd == null or item.is_empty():
		return 1
	var kind: String = str(item.get("kind", ""))
	if kind == "artifact":
		return _MarketAppraisal.v_appraised(gd, item)
	if kind == "talisman":
		if bool(item.get("is_phu_bao", false)):
			return items.phu_bao_value(item)
		return maxi(1, items.talisman_value(item))
	return maxi(1, items.value_of(item))

## Pool/cache helper `build_season_region_index` for [MarketAuctions].
static func build_season_region_index(
	gd: GameData,
	db: WorldDB,
	venues: Array,
	to_open: Array,
	player_id: String,
	has_money: bool,
	reserve_arr: Array,
	shared_econ_idx: Variant = null
) -> Dictionary:
	ensure_place_cache(db)
	var ann_k: int = 48
	var ann_regs: Dictionary = {}
	for p in venues:
		var pd: Dictionary = p as Dictionary
		var pid: String = str(pd.get("id", ""))
		collect_allowed_regions(db, pid, str(pd.get("region_id", "")), MoneyLedger.market_sect_of(db, pid), ann_regs)

	var open_regs: Dictionary = {}
	var reg_min_thresh_map: Dictionary = {}
	var reg_need_gs_map: Dictionary = {}
	var auc_open_meta: Dictionary = {}
	if player_id == "" and has_money:
		for auc_v in to_open:
			var auc: Dictionary = auc_v as Dictionary
			if auction_has_player_lot(auc, player_id):
				continue
			var aid: String = str(auc.get("id", ""))
			if aid == "":
				continue
			var local_regs: Dictionary = {}
			if not collect_allowed_regions(db, str(auc.get("place_id", "")), str(auc.get("region_id", "")), str(auc.get("market_sect_id", "")), local_regs):
				continue
			var is_gs: bool = bool(auc.get("is_great_seat", false))
			var eval_cache_v: Variant = auc.get("eval_cache", null)
			var eval_cache_empty: bool = not (eval_cache_v is Dictionary) or (eval_cache_v as Dictionary).is_empty()
			var lots_v: Variant = auc.get("lots", null)
			var lots_arr: Array = lots_v as Array if lots_v is Array else []
			var min_thresh: int = 999999999
			var lot_consignors: Dictionary = {}
			for lj_v in lots_arr:
				if not (lj_v is Dictionary):
					continue
				var lj: Dictionary = lj_v as Dictionary
				if str(lj.get("status", "pending")) != "pending":
					continue
				var rj: int = maxi(1, int(lj.get("reserve", 1)))
				if rj < min_thresh:
					min_thresh = rj
				var cid_j: String = str(lj.get("consignor_id", ""))
				if cid_j != "":
					lot_consignors[cid_j] = true
				if eval_cache_empty:
					var it_j: Dictionary = db.get_record("items", str(lj.get("item_id", "")))
					if not it_j.is_empty() and str(it_j.get("kind", "")) == "artifact":
						var vj: int = int(lj.get("v_appraised", _MarketAppraisal.v_appraised(gd, it_j)))
						var af_j: int = int(floor(0.90 * float(maxi(rj, int(floor(0.55 * float(vj)))))))
						if af_j < min_thresh:
							min_thresh = af_j
			if min_thresh == 999999999:
				min_thresh = 1
			auc_open_meta[aid] = {
				"regs": local_regs.keys(),
				"allowed_regs": local_regs,
				"min_thresh": min_thresh,
				"is_gs": is_gs,
				"lot_consignors": lot_consignors,
			}
			for rk in local_regs:
				open_regs[rk] = true
				if not reg_min_thresh_map.has(rk) or min_thresh < int(reg_min_thresh_map[rk]):
					reg_min_thresh_map[rk] = min_thresh
				if is_gs:
					reg_need_gs_map[rk] = true

	var reg_to_idx: Dictionary = {}
	var reg_list: Array[String] = []
	for rk in ann_regs:
		var rks: String = str(rk)
		if not reg_to_idx.has(rks):
			reg_to_idx[rks] = reg_list.size()
			reg_list.append(rks)
	for rk in open_regs:
		var rks: String = str(rk)
		if not reg_to_idx.has(rks):
			reg_to_idx[rks] = reg_list.size()
			reg_list.append(rks)

	var n_regs: int = reg_list.size()
	if n_regs == 0:
		return {}

	var r_sz: int = reserve_arr.size()
	var r_max: int = r_sz - 1
	var res_f := PackedFloat64Array()
	res_f.resize(r_sz)
	var min_res_f: float = 0.0
	for ri in r_sz:
		var rv: float = float(reserve_arr[ri])
		res_f[ri] = rv
		if ri == 0 or rv < min_res_f:
			min_res_f = rv

	var use_soa: bool = false
	var soa_recs: Array = []
	var soa_reg := PackedInt32Array()
	var soa_rl := PackedInt32Array()
	var soa_reg_ids := PackedStringArray()
	var soa_slot := PackedInt32Array()
	var soa_has_deaths: bool = false
	var final_purses := PackedFloat64Array()
	var head_upd: Dictionary = {}
	var has_head_upd: bool = false
	var slot_ids := PackedStringArray()
	if shared_econ_idx is Dictionary:
		var sxd: Dictionary = shared_econ_idx as Dictionary
		if sxd.has("soa_recs") and sxd.has("soa_reg") and sxd.has("soa_rl") and sxd.has("soa_reg_ids"):
			soa_recs = sxd["soa_recs"] as Array
			soa_reg = sxd["soa_reg"] as PackedInt32Array
			soa_rl = sxd["soa_rl"] as PackedInt32Array
			soa_reg_ids = sxd["soa_reg_ids"] as PackedStringArray
			if soa_reg.size() == soa_recs.size() and soa_rl.size() == soa_recs.size() and soa_reg_ids.size() == db.count("regions"):
				use_soa = true
				soa_has_deaths = bool(sxd.get("soa_has_deaths", false))
				if sxd.has("soa_slot"):
					var ss_v: PackedInt32Array = sxd["soa_slot"] as PackedInt32Array
					if ss_v.size() == soa_recs.size():
						soa_slot = ss_v
						if db.are_person_slots_ready():
							slot_ids = db.slot_ids_view()
				if sxd.has("final_purses"):
					var fp_v: PackedFloat64Array = sxd["final_purses"] as PackedFloat64Array
					if fp_v.size() == soa_recs.size():
						final_purses = fp_v
						var hu_v: Variant = sxd.get("head_purse_updates", null)
						if hu_v is Dictionary and not (hu_v as Dictionary).is_empty():
							if not soa_slot.is_empty():
								head_upd = hu_v as Dictionary
								has_head_upd = true
							else:
								final_purses = PackedFloat64Array()

	var place_to_ridx: Dictionary = {}
	var reg_flags := PackedByteArray()   # bit 1: ann, bit 2: open, bit 4: gs
	reg_flags.resize(n_regs)
	var reg_min_thresh := PackedInt32Array()
	reg_min_thresh.resize(n_regs)
	var reg_min_purse := PackedFloat64Array()
	reg_min_purse.resize(n_regs)
	var reg_top_ids: Array = []
	reg_top_ids.resize(n_regs)
	var reg_top_map: Array = []
	reg_top_map.resize(n_regs)
	var reg_top_cut: Array[String] = []
	reg_top_cut.resize(n_regs)
	var reg_rich: Array = []
	reg_rich.resize(n_regs)
	var reg_elders: Array = []
	reg_elders.resize(n_regs)

	for i in n_regs:
		var rk: String = reg_list[i]
		if not use_soa:
			var plist_v: Variant = place_cache_places_by_region.get(rk, null)
			if plist_v is Array:
				for pid_w in (plist_v as Array):
					place_to_ridx[pid_w] = i
		var fl: int = 0
		if ann_regs.has(rk):
			fl |= 1
			var empty_ids: Array[String] = []
			reg_top_ids[i] = empty_ids
			reg_top_map[i] = {}
			reg_top_cut[i] = "\uffff"
		if open_regs.has(rk):
			fl |= 2
			var mt: int = int(reg_min_thresh_map[rk])
			reg_min_thresh[i] = mt
			reg_min_purse[i] = float(mt) + min_res_f - 1e-6
			reg_rich[i] = []
			if reg_need_gs_map.has(rk):
				fl |= 4
				reg_elders[i] = []
		reg_flags[i] = fl

	if use_soa:
		var n_soa_regs: int = soa_reg_ids.size()
		var soa_to_local_ridx := PackedInt32Array()
		soa_to_local_ridx.resize(n_soa_regs)
		soa_to_local_ridx.fill(-1)
		for sri in n_soa_regs:
			var lr_v: Variant = reg_to_idx.get(soa_reg_ids[sri])
			if lr_v != null:
				soa_to_local_ridx[sri] = int(lr_v)
		var use_fp: bool = not final_purses.is_empty()
		var use_slot_ids: bool = not soa_slot.is_empty() and not slot_ids.is_empty()
		var slot_ids_sz: int = slot_ids.size()
		var max_realm: int = maxi(0, gd.realms().size() - 1) if (gd != null and not gd.realms().is_empty()) else 4
		var rl_exact: bool = (r_max == max_realm)
		var n_soa: int = soa_recs.size()
		for k in n_soa:
			var sri: int = soa_reg[k]
			if sri < 0 or sri >= n_soa_regs:
				continue
			var ridx: int = soa_to_local_ridx[sri]
			if ridx < 0:
				continue
			var p: Dictionary = soa_recs[k] as Dictionary
			if soa_has_deaths and not bool(p.get("alive", false)):
				continue
			var fl: int = reg_flags[ridx]
			if (fl & 1) != 0:
				var pid_s: String = ""
				if use_slot_ids:
					var sl_k: int = soa_slot[k]
					if sl_k >= 0 and sl_k < slot_ids_sz:
						pid_s = slot_ids[sl_k]
				if pid_s == "":
					var pid_v: Variant = p.get("id")
					if pid_v is String:
						pid_s = pid_v as String
				if pid_s != "" and pid_s < reg_top_cut[ridx]:
					var tids: Array[String] = reg_top_ids[ridx] as Array[String]
					tids.append(pid_s)
					(reg_top_map[ridx] as Dictionary)[pid_s] = p
					var tsz: int = tids.size()
					if tsz == ann_k and reg_top_cut[ridx] == "\uffff":
						tids.sort()
						reg_top_cut[ridx] = tids[ann_k - 1]
					elif tsz >= 128:
						tids.sort()
						tids.resize(ann_k)
						reg_top_cut[ridx] = tids[ann_k - 1]
			if (fl & 2) != 0:
				var purse: float
				if use_fp:
					purse = final_purses[k]
					if has_head_upd:
						var sl_h: int = soa_slot[k]
						if head_upd.has(sl_h):
							purse = float(head_upd[sl_h])
				else:
					var lt_v: Variant = p.get("linh_thach")
					purse = float(lt_v) if lt_v != null else 0.0
				var rich_cand: bool = purse >= reg_min_purse[ridx]
				var elder_cand: bool = false
				if (fl & 4) != 0:
					var rk_v: Variant = p.get("sect_rank")
					if rk_v == "truong_lao" or rk_v == "tong_chu":
						elder_cand = true
				if rich_cand or elder_cand:
					if str(p.get("id", "")) == "":
						continue
					if rich_cand:
						var r_clamped: int
						if rl_exact:
							r_clamped = soa_rl[k]
						else:
							var r_idx: int = int(p.get("realm_index", 0))
							r_clamped = 0 if r_idx < 0 else (r_max if r_idx > r_max else r_idx)
						if int(floor(purse - res_f[r_clamped])) >= reg_min_thresh[ridx]:
							(reg_rich[ridx] as Array).append(p)
					if elder_cand:
						(reg_elders[ridx] as Array).append(p)
	else:
		var liv: Array = db.living_raw()
		for p: Dictionary in liv:
			var ridx: int = int(place_to_ridx.get(p.get("location_id"), -1))
			if ridx < 0:
				continue
			var fl: int = reg_flags[ridx]
			var valid_checked: bool = false
			if (fl & 1) != 0:
				var pid_v: Variant = p.get("id")
				if pid_v is String:
					var pid_s: String = pid_v as String
					if pid_s != "" and pid_s < reg_top_cut[ridx]:
						if not bool(p.get("alive", false)) or bool(p.get("is_player", false)) or bool(p.get("is_beast", false)):
							continue
						valid_checked = true
						var tids: Array[String] = reg_top_ids[ridx] as Array[String]
						tids.append(pid_s)
						(reg_top_map[ridx] as Dictionary)[pid_s] = p
						var tsz: int = tids.size()
						if tsz == ann_k and reg_top_cut[ridx] == "\uffff":
							tids.sort()
							reg_top_cut[ridx] = tids[ann_k - 1]
						elif tsz >= 128:
							tids.sort()
							tids.resize(ann_k)
							reg_top_cut[ridx] = tids[ann_k - 1]
			if (fl & 2) != 0:
				var lt_v: Variant = p.get("linh_thach")
				var purse: float = float(lt_v) if lt_v != null else 0.0
				var rich_cand: bool = purse >= reg_min_purse[ridx]
				var elder_cand: bool = false
				if (fl & 4) != 0:
					var rk_v: Variant = p.get("sect_rank")
					if rk_v == "truong_lao" or rk_v == "tong_chu":
						elder_cand = true
				if rich_cand or elder_cand:
					if not valid_checked:
						if not bool(p.get("alive", false)) or bool(p.get("is_player", false)) or bool(p.get("is_beast", false)):
							continue
					if str(p.get("id", "")) == "":
						continue
					if rich_cand:
						var r_idx: int = int(p.get("realm_index", 0))
						var r_clamped: int = 0 if r_idx < 0 else (r_max if r_idx > r_max else r_idx)
						if int(floor(purse - res_f[r_clamped])) >= reg_min_thresh[ridx]:
							(reg_rich[ridx] as Array).append(p)
					if elder_cand:
						(reg_elders[ridx] as Array).append(p)

	var reg_top_npcs: Array = []
	reg_top_npcs.resize(n_regs)
	for i in n_regs:
		if (reg_flags[i] & 1) != 0:
			var tids: Array[String] = reg_top_ids[i] as Array[String]
			tids.sort()
			var take_n: int = mini(ann_k, tids.size())
			var tmap: Dictionary = reg_top_map[i] as Dictionary
			var top_npcs: Array = []
			top_npcs.resize(take_n)
			for ti in take_n:
				top_npcs[ti] = tmap[tids[ti]]
			reg_top_npcs[i] = top_npcs

	return {
		"ann_top_k": ann_k,
		"reg_to_idx": reg_to_idx,
		"ann_regs": ann_regs,
		"open_regs": open_regs,
		"reg_top_npcs": reg_top_npcs,
		"reg_rich": reg_rich,
		"reg_elders": reg_elders,
		"auc_open_meta": auc_open_meta,
	}

## Pool/cache helper `top_k_npcs_for_auction` for [MarketAuctions].
static func top_k_npcs_for_auction(db: WorldDB, auc: Dictionary, pool_ctx: Variant, k: int) -> Array:
	if pool_ctx is Dictionary and (pool_ctx as Dictionary).has("season_idx"):
		var sidx: Dictionary = (pool_ctx as Dictionary)["season_idx"] as Dictionary
		if k <= int(sidx.get("ann_top_k", 0)):
			ensure_place_cache(db)
			var local_regs: Dictionary = {}
			if collect_allowed_regions(db, str(auc.get("place_id", "")), str(auc.get("region_id", "")), str(auc.get("market_sect_id", "")), local_regs):
				var ann_regs: Dictionary = sidx["ann_regs"] as Dictionary
				var all_ok: bool = true
				for rk in local_regs:
					if not ann_regs.has(rk):
						all_ok = false
						break
				if all_ok:
					var reg_to_idx: Dictionary = sidx["reg_to_idx"] as Dictionary
					var reg_top_npcs: Array = sidx["reg_top_npcs"] as Array
					if local_regs.size() == 1:
						var only_rk: String = str(local_regs.keys()[0])
						var bucket: Array = reg_top_npcs[int(reg_to_idx[only_rk])] as Array
						return bucket if bucket.size() <= k else bucket.slice(0, k)
					var merged: Array = []
					for rk in local_regs:
						merged.append_array(reg_top_npcs[int(reg_to_idx[rk])] as Array)
					return top_k_npcs_by_id(merged, k)
	var pool: Array = regional_bidder_pool_ctx(db, auc, pool_ctx as Dictionary, false) if pool_ctx is Dictionary else regional_bidder_pool(db, auc, "")
	return top_k_npcs_by_id(pool, k)

## Pool/cache helper `build_auction_budget_idx_from_season` for [MarketAuctions].
static func build_auction_budget_idx_from_season(
	_gd: GameData,
	db: WorldDB,
	auc: Dictionary,
	_lots: Array,
	_start_idx: int,
	pool_ctx: Dictionary,
	reserve_arr: Array
) -> Variant:
	var sidx: Dictionary = pool_ctx["season_idx"] as Dictionary
	var aid: String = str(auc.get("id", ""))
	var auc_meta_map: Dictionary = sidx["auc_open_meta"] as Dictionary
	if not auc_meta_map.has(aid):
		return null
	var meta: Dictionary = auc_meta_map[aid] as Dictionary
	var allowed_regs: Dictionary = meta["allowed_regs"] as Dictionary
	var regs: Array = meta["regs"] as Array
	var is_gs: bool = bool(meta["is_gs"])
	var min_thresh: int = int(meta["min_thresh"])
	var lot_consignors: Dictionary = meta["lot_consignors"] as Dictionary
	var reg_to_idx: Dictionary = sidx["reg_to_idx"] as Dictionary
	var reg_rich: Array = sidx["reg_rich"] as Array
	var reg_elders: Array = sidx["reg_elders"] as Array

	var r_sz: int = reserve_arr.size()
	var r_max: int = r_sz - 1
	var res_f := PackedFloat64Array()
	res_f.resize(r_sz)
	for ri in r_sz:
		res_f[ri] = float(reserve_arr[ri])

	var cash_entries: Array = []
	var elders: Array = []
	var entry_by_id: Dictionary = {}
	var consignor_npcs: Dictionary = {}

	for rk in regs:
		var ridx: int = int(reg_to_idx[rk])
		for raw_npc in (reg_rich[ridx] as Array):
			var npc: Dictionary = raw_npc as Dictionary
			var nid: String = str(npc.id)
			var r_idx: int = int(npc.get("realm_index", 0))
			var r_clamped: int = 0 if r_idx < 0 else (r_max if r_idx > r_max else r_idx)
			var cm: int = int(floor(float(npc.get("linh_thach", 0.0)) - res_f[r_clamped]))
			if cm < 0:
				cm = 0
			var is_elder: bool = false
			var sid: String = ""
			if is_gs:
				var rk_v: Variant = npc.get("sect_rank", "")
				if rk_v == "truong_lao" or rk_v == "tong_chu":
					is_elder = true
					sid = str(npc.get("sect_id", ""))
			if cm >= min_thresh:
				var ent := {
					"npc": npc,
					"nid": nid,
					"cash_max": cm,
					"realm": r_idx,
					"is_elder": is_elder,
					"sect_id": sid,
					"in_cash": true,
				}
				cash_entries.append(ent)
				entry_by_id[nid] = ent
				if is_elder:
					elders.append(ent)
			elif is_elder:
				var e_ent := {
					"npc": npc,
					"nid": nid,
					"cash_max": cm,
					"realm": r_idx,
					"is_elder": true,
					"sect_id": sid,
					"in_cash": false,
				}
				elders.append(e_ent)
				entry_by_id[nid] = e_ent
		if is_gs:
			var elist_v: Variant = reg_elders[ridx]
			if elist_v is Array:
				for raw_npc in (elist_v as Array):
					var npc: Dictionary = raw_npc as Dictionary
					var nid: String = str(npc.id)
					if entry_by_id.has(nid):
						continue
					var r_idx: int = int(npc.get("realm_index", 0))
					var r_clamped: int = 0 if r_idx < 0 else (r_max if r_idx > r_max else r_idx)
					var cm: int = int(floor(float(npc.get("linh_thach", 0.0)) - res_f[r_clamped]))
					if cm < 0:
						cm = 0
					var in_c: bool = cm >= min_thresh
					var e_ent := {
						"npc": npc,
						"nid": nid,
						"cash_max": cm,
						"realm": r_idx,
						"is_elder": true,
						"sect_id": str(npc.get("sect_id", "")),
						"in_cash": in_c,
					}
					elders.append(e_ent)
					entry_by_id[nid] = e_ent
					if in_c:
						cash_entries.append(e_ent)

	# Any NPC consignor whose purse grew from an earlier auction settlement in this same season.
	var sold_c_v: Variant = pool_ctx.get("season_sold_consignors", null)
	if sold_c_v is Dictionary and not (sold_c_v as Dictionary).is_empty():
		for cid_k in (sold_c_v as Dictionary):
			var cid: String = str(cid_k)
			if entry_by_id.has(cid):
				continue
			var npc: Dictionary = db.peek_record("people", cid)
			if npc.is_empty() or not bool(npc.get("alive", false)) or bool(npc.get("is_player", false)) or bool(npc.get("is_beast", false)):
				continue
			var pr: String = str(place_cache_region_map.get(str(npc.get("location_id", "")), ""))
			if not allowed_regs.has(pr):
				continue
			var r_idx: int = int(npc.get("realm_index", 0))
			var r_clamped: int = 0 if r_idx < 0 else (r_max if r_idx > r_max else r_idx)
			var cm: int = int(floor(float(npc.get("linh_thach", 0.0)) - res_f[r_clamped]))
			if cm < min_thresh:
				continue
			var is_elder: bool = false
			var sid: String = ""
			if is_gs:
				var rk_v: Variant = npc.get("sect_rank", "")
				if rk_v == "truong_lao" or rk_v == "tong_chu":
					is_elder = true
					sid = str(npc.get("sect_id", ""))
			var ent := {
				"npc": npc,
				"nid": cid,
				"cash_max": cm,
				"realm": r_idx,
				"is_elder": is_elder,
				"sect_id": sid,
				"in_cash": true,
			}
			cash_entries.append(ent)
			entry_by_id[cid] = ent
			if is_elder:
				elders.append(ent)

	# Track regional consignors of this auction's pending lots so selling Lot k can promote them for Lot k+1.
	if not lot_consignors.is_empty():
		for cid_k in lot_consignors:
			var cid: String = str(cid_k)
			if entry_by_id.has(cid):
				continue
			var npc: Dictionary = db.peek_record("people", cid)
			if npc.is_empty() or not bool(npc.get("alive", false)) or bool(npc.get("is_player", false)) or bool(npc.get("is_beast", false)):
				continue
			var pr: String = str(place_cache_region_map.get(str(npc.get("location_id", "")), ""))
			if allowed_regs.has(pr):
				consignor_npcs[cid] = npc

	cash_entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["cash_max"]) > int(b["cash_max"])
	)
	return {
		"min_thresh": min_thresh,
		"is_gs": is_gs,
		"cash_entries": cash_entries,
		"elders": elders,
		"entry_by_id": entry_by_id,
		"consignor_npcs": consignor_npcs,
	}

## Pool/cache helper `build_auction_budget_idx` for [MarketAuctions].
static func build_auction_budget_idx(
	gd: GameData,
	db: WorldDB,
	auc: Dictionary,
	lots: Array,
	start_idx: int,
	pool: Array,
	reserve_arr: Array
) -> Dictionary:
	var is_gs: bool = bool(auc.get("is_great_seat", false))
	var eval_cache_v: Variant = auc.get("eval_cache", null)
	var eval_cache_empty: bool = not (eval_cache_v is Dictionary) or (eval_cache_v as Dictionary).is_empty()
	var min_thresh: int = 999999999
	var lot_consignors: Dictionary = {}
	for j in range(start_idx, lots.size()):
		if not (lots[j] is Dictionary):
			continue
		var lj: Dictionary = lots[j] as Dictionary
		if str(lj.get("status", "pending")) != "pending":
			continue
		var rj: int = maxi(1, int(lj.get("reserve", 1)))
		if rj < min_thresh:
			min_thresh = rj
		var cid_j: String = str(lj.get("consignor_id", ""))
		if cid_j != "":
			lot_consignors[cid_j] = true
		if eval_cache_empty:
			var it_j: Dictionary = db.get_record("items", str(lj.get("item_id", "")))
			if not it_j.is_empty() and str(it_j.get("kind", "")) == "artifact":
				var vj: int = int(lj.get("v_appraised", _MarketAppraisal.v_appraised(gd, it_j)))
				var af_j: int = int(floor(0.90 * float(maxi(rj, int(floor(0.55 * float(vj)))))))
				if af_j < min_thresh:
					min_thresh = af_j
	if min_thresh == 999999999:
		min_thresh = 1

	var r_sz: int = reserve_arr.size()
	var r_max: int = r_sz - 1
	var res_f := PackedFloat64Array()
	res_f.resize(r_sz)
	for ri in r_sz:
		res_f[ri] = float(reserve_arr[ri])

	var cash_entries: Array = []
	var elders: Array = []
	var entry_by_id: Dictionary = {}
	var consignor_npcs: Dictionary = {}
	var has_consignors: bool = not lot_consignors.is_empty()

	for raw_npc in pool:
		var npc: Dictionary = raw_npc as Dictionary
		var nid: String = str(npc.id)
		if has_consignors and lot_consignors.has(nid):
			consignor_npcs[nid] = npc
		var r_idx: int = int(npc.get("realm_index", 0))
		var r_clamped: int = 0 if r_idx < 0 else (r_max if r_idx > r_max else r_idx)
		var purse: float = float(npc.get("linh_thach", 0.0))
		var cm: int = int(floor(purse - res_f[r_clamped]))
		if cm < 0:
			cm = 0
		var is_elder: bool = false
		var sid: String = ""
		if is_gs:
			var rk_s: String = str(npc.get("sect_rank", ""))
			if rk_s == "truong_lao" or rk_s == "tong_chu":
				is_elder = true
				sid = str(npc.get("sect_id", ""))
		if cm >= min_thresh:
			var ent := {
				"npc": npc,
				"nid": nid,
				"cash_max": cm,
				"realm": r_idx,
				"is_elder": is_elder,
				"sect_id": sid,
				"in_cash": true,
			}
			cash_entries.append(ent)
			entry_by_id[nid] = ent
			if is_elder:
				elders.append(ent)
		elif is_elder:
			var e_ent := {
				"npc": npc,
				"nid": nid,
				"cash_max": cm,
				"realm": r_idx,
				"is_elder": true,
				"sect_id": sid,
				"in_cash": false,
			}
			elders.append(e_ent)
			entry_by_id[nid] = e_ent

	cash_entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["cash_max"]) > int(b["cash_max"])
	)
	return {
		"min_thresh": min_thresh,
		"is_gs": is_gs,
		"cash_entries": cash_entries,
		"elders": elders,
		"entry_by_id": entry_by_id,
		"consignor_npcs": consignor_npcs,
	}

## Pool/cache helper `update_auction_budget_idx` for [MarketAuctions].
static func update_auction_budget_idx(bidx: Dictionary, db: WorldDB, npc_id: String, reserve_arr: Array) -> void:
	if npc_id == "":
		return
	var entry_by_id: Dictionary = bidx["entry_by_id"] as Dictionary
	var cash_entries: Array = bidx["cash_entries"] as Array
	var min_thresh: int = int(bidx["min_thresh"])
	var npc: Dictionary
	var ent: Dictionary
	if entry_by_id.has(npc_id):
		ent = entry_by_id[npc_id] as Dictionary
		npc = ent["npc"] as Dictionary
	else:
		var cons_npcs: Dictionary = bidx["consignor_npcs"] as Dictionary
		if not cons_npcs.has(npc_id):
			return
		npc = cons_npcs[npc_id] as Dictionary
	var r_idx: int = int(npc.get("realm_index", 0))
	var r_clamped: int = clampi(r_idx, 0, reserve_arr.size() - 1)
	var new_cm: int = maxi(0, int(floor(float(npc.get("linh_thach", 0.0)) - float(reserve_arr[r_clamped]))))
	if entry_by_id.has(npc_id):
		var old_cm: int = int(ent["cash_max"])
		if new_cm == old_cm:
			return
		ent["cash_max"] = new_cm
		if not bool(ent["in_cash"]) and new_cm >= min_thresh:
			ent["in_cash"] = true
			cash_entries.append(ent)
		if bool(ent["in_cash"]):
			cash_entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				return int(a["cash_max"]) > int(b["cash_max"])
			)
	elif new_cm >= min_thresh:
		var is_gs: bool = bool(bidx["is_gs"])
		var is_elder: bool = false
		var sid: String = ""
		if is_gs:
			var rk_s: String = str(npc.get("sect_rank", ""))
			if rk_s == "truong_lao" or rk_s == "tong_chu":
				is_elder = true
				sid = str(npc.get("sect_id", ""))
		var new_ent := {
			"npc": npc,
			"nid": npc_id,
			"cash_max": new_cm,
			"realm": r_idx,
			"is_elder": is_elder,
			"sect_id": sid,
			"in_cash": true,
		}
		entry_by_id[npc_id] = new_ent
		cash_entries.append(new_ent)
		if is_elder:
			(bidx["elders"] as Array).append(new_ent)
		cash_entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return int(a["cash_max"]) > int(b["cash_max"])
		)

## Pool/cache helper `affordable_from_budget_idx` for [MarketAuctions].
static func affordable_from_budget_idx(
	bidx: Dictionary,
	thresh: int,
	is_gs: bool,
	consignor_id: String,
	consignor_sect_id: String,
	sect_budgets_rem: Dictionary
) -> Array:
	var out: Array = []
	for e in (bidx["cash_entries"] as Array):
		var cash_max: int = int(e["cash_max"])
		if cash_max < thresh:
			break
		var nid: String = str(e["nid"])
		if consignor_id != "" and nid == consignor_id:
			continue
		var s_est: int = 0
		if is_gs and bool(e["is_elder"]):
			var sid_e: String = str(e["sect_id"])
			if sid_e != "" and sid_e != consignor_sect_id:
				s_est = maxi(0, int(sect_budgets_rem.get(sid_e, 0)))
		out.append([e["npc"], nid, cash_max, s_est, int(e["realm"])])
	if is_gs:
		for e in (bidx["elders"] as Array):
			var cash_max: int = int(e["cash_max"])
			if cash_max >= thresh:
				continue
			var nid: String = str(e["nid"])
			if consignor_id != "" and nid == consignor_id:
				continue
			var sid_e: String = str(e["sect_id"])
			if sid_e == "" or sid_e == consignor_sect_id:
				continue
			var s_est: int = maxi(0, int(sect_budgets_rem.get(sid_e, 0)))
			if cash_max + s_est < thresh:
				continue
			out.append([e["npc"], nid, cash_max, s_est, int(e["realm"])])
	return out

## Pool/cache helper `regional_bidder_pool_ctx` for [MarketAuctions].
static func regional_bidder_pool_ctx(db: WorldDB, auc: Dictionary, pool_ctx: Dictionary, sorted_by_id: bool = true) -> Array:
	if db == null:
		return []
	ensure_place_cache(db)
	var place_id: String = str(auc.get("place_id", ""))
	var reg_id: String = str(auc.get("region_id", ""))
	if reg_id == "" and place_id != "":
		reg_id = str(place_cache_region_map.get(place_id, ""))
	var allowed_regs: Dictionary = {}
	if reg_id != "":
		allowed_regs[reg_id] = true
	var msid: String = str(auc.get("market_sect_id", ""))
	if msid != "":
		var mrec: Dictionary = db.get_record(WorldEconomy.TABLE, WorldEconomy.market_id(msid))
		var mregs: Variant = mrec.get("regions", null)
		if mregs is Dictionary:
			for rk in (mregs as Dictionary):
				allowed_regs[str(rk)] = true
	var place_reg: String = str(place_cache_region_map.get(place_id, ""))

	# Verify whether a partial wanted_regs build covers this auction; if not, upgrade to full build.
	var need_full: bool = allowed_regs.is_empty() or (place_id != "" and not allowed_regs.has(place_reg))
	if not need_full and bool(pool_ctx.get("built", false)) and bool(pool_ctx.get("partial", false)):
		var covered: Dictionary = pool_ctx.get("wanted_regs", {}) as Dictionary
		for rk in allowed_regs:
			if not covered.has(rk):
				need_full = true
				break

	if not bool(pool_ctx.get("built", false)) or (need_full and bool(pool_ctx.get("partial", false))):
		var wanted_v: Variant = pool_ctx.get("wanted_regs", null) if not need_full else null
		if wanted_v is Dictionary and not (wanted_v as Dictionary).is_empty():
			var wregs: Dictionary = wanted_v as Dictionary
			var wanted_place_to_reg: Dictionary = {}
			var by_region_p: Dictionary = {}
			for rk in wregs:
				by_region_p[rk] = []
				var plist_v: Variant = place_cache_places_by_region.get(rk, null)
				if plist_v is Array:
					for pid_w in (plist_v as Array):
						wanted_place_to_reg[pid_w] = rk
			for p in db.living_raw():
				var pr_v: Variant = wanted_place_to_reg.get(p.get("location_id", ""), null)
				if pr_v == null:
					continue
				if not bool(p.get("alive", false)) or bool(p.get("is_player", false)) or bool(p.get("is_beast", false)):
					continue
				if str(p.get("id", "")) == "":
					continue
				(by_region_p[pr_v] as Array).append(p)
			pool_ctx["built"] = true
			pool_ctx["partial"] = true
			pool_ctx["by_region"] = by_region_p
			pool_ctx["sorted_regions"] = {}
			pool_ctx["auc_pools"] = {}
			pool_ctx["auc_pools_raw"] = {}
		else:
			var by_region: Dictionary = {}
			var by_place: Dictionary = {}
			var all_living: Array = []
			for p in db.living_raw():
				if not bool(p.get("alive", false)) or bool(p.get("is_player", false)) or bool(p.get("is_beast", false)):
					continue
				var pid: String = str(p.get("id", ""))
				if pid == "":
					continue
				all_living.append(p)
				var loc: String = str(p.get("location_id", ""))
				var pr: String = str(place_cache_region_map.get(loc, ""))
				if not by_region.has(pr):
					by_region[pr] = []
				(by_region[pr] as Array).append(p)
				if loc != "":
					if not by_place.has(loc):
						by_place[loc] = []
					(by_place[loc] as Array).append(p)
			pool_ctx["built"] = true
			pool_ctx["partial"] = false
			pool_ctx["all_living"] = all_living
			pool_ctx["all_sorted"] = false
			pool_ctx["by_region"] = by_region
			pool_ctx["sorted_regions"] = {}
			pool_ctx["by_place"] = by_place
			pool_ctx["auc_pools"] = {}
			pool_ctx["auc_pools_raw"] = {}

	if allowed_regs.is_empty():
		var all_l: Array = pool_ctx["all_living"] as Array
		if sorted_by_id and not bool(pool_ctx["all_sorted"]):
			sort_npcs_by_id(all_l)
			pool_ctx["all_sorted"] = true
		return all_l

	var by_region_cur: Dictionary = pool_ctx["by_region"] as Dictionary
	if allowed_regs.size() == 1:
		var only_reg: String = str(allowed_regs.keys()[0])
		if place_id == "" or place_reg == only_reg:
			var bucket_v: Variant = by_region_cur.get(only_reg, null)
			if not (bucket_v is Array):
				return []
			var bucket: Array = bucket_v as Array
			if sorted_by_id:
				var sorted_regs: Dictionary = pool_ctx["sorted_regions"] as Dictionary
				if not sorted_regs.has(only_reg):
					sort_npcs_by_id(bucket)
					sorted_regs[only_reg] = true
			return bucket

	var regs_arr: Array[String] = []
	for rk in allowed_regs:
		regs_arr.append(str(rk))
	regs_arr.sort()
	var ckey: String = "%s|%s" % [place_id, ",".join(regs_arr)]
	if sorted_by_id:
		var auc_pools: Dictionary = pool_ctx["auc_pools"] as Dictionary
		var cached_v: Variant = auc_pools.get(ckey, null)
		if cached_v is Array:
			return cached_v as Array
	else:
		var auc_pools_raw: Dictionary = pool_ctx["auc_pools_raw"] as Dictionary
		var cached_raw: Variant = auc_pools_raw.get(ckey, null)
		if cached_raw is Array:
			return cached_raw as Array

	var out: Array = []
	for rk in regs_arr:
		var b_v: Variant = by_region_cur.get(rk, null)
		if b_v is Array:
			out.append_array(b_v as Array)
	if place_id != "" and not allowed_regs.has(place_reg):
		var bp_v: Variant = (pool_ctx["by_place"] as Dictionary).get(place_id, null)
		if bp_v is Array:
			out.append_array(bp_v as Array)
	if sorted_by_id:
		sort_npcs_by_id(out)
		(pool_ctx["auc_pools"] as Dictionary)[ckey] = out
	else:
		(pool_ctx["auc_pools_raw"] as Dictionary)[ckey] = out
	return out

## Pool/cache helper `regional_bidder_pool` for [MarketAuctions].
static func regional_bidder_pool(db: WorldDB, auc: Dictionary, exclude_id: String) -> Array:
	var out: Array = []
	if db == null:
		return out
	ensure_place_cache(db)
	var place_id: String = str(auc.get("place_id", ""))
	var reg_id: String = str(auc.get("region_id", ""))
	if reg_id == "" and place_id != "":
		reg_id = str(place_cache_region_map.get(place_id, ""))
	var allowed_regs: Dictionary = {}
	if reg_id != "":
		allowed_regs[reg_id] = true
	var msid: String = str(auc.get("market_sect_id", ""))
	if msid != "":
		var mrec: Dictionary = db.get_record(WorldEconomy.TABLE, WorldEconomy.market_id(msid))
		var mregs: Variant = mrec.get("regions", null)
		if mregs is Dictionary:
			for rk in (mregs as Dictionary):
				allowed_regs[str(rk)] = true
	for p in db.living_raw():
		if not bool(p.get("alive", false)) or bool(p.get("is_player", false)) or bool(p.get("is_beast", false)):
			continue
		var pid: String = str(p.get("id", ""))
		if pid == "" or pid == exclude_id:
			continue
		if not allowed_regs.is_empty():
			var loc: String = str(p.get("location_id", ""))
			if loc != place_id:
				var pr: String = str(place_cache_region_map.get(loc, ""))
				if not allowed_regs.has(pr):
					continue
		out.append(p)
	sort_npcs_by_id(out)
	return out

## Pool/cache helper `sweep_dead_npc_lots` for [MarketAuctions].
static func sweep_dead_npc_lots(db: WorldDB, auc: Dictionary) -> void:
	var place_id: String = str(auc.get("place_id", ""))
	for raw_l in Array(auc.get("lots", [])):
		if not (raw_l is Dictionary):
			continue
		var lot: Dictionary = raw_l as Dictionary
		if str(lot.get("status", "pending")) != "pending":
			continue
		var iid: String = str(lot.get("item_id", ""))
		var item: Dictionary = db.get_record("items", iid)
		if item.is_empty() or (item.has("destroyed_year") and item.get("destroyed_year", null) != null):
			lot["status"] = "cancelled"
			continue
		var cid: String = str(lot.get("consignor_id", ""))
		if cid == "":
			continue
		var crec: Dictionary = db.peek_record("people", cid)
		if crec.is_empty() or not bool(crec.get("alive", false)):
			lot["status"] = "cancelled"
			lot["reserved_listing_fee"] = 0
			item.erase("consigned")
			item.erase("consignor_id")
			item.erase("consigned_auction_id")
			db.set_owner(item, place_id)
			db.mark_lost(item, true)

## Pool/cache helper `refund_person_deposit` for [MarketAuctions].
static func refund_person_deposit(db: WorldDB, person_id: String, amount: int, player: Character) -> void:
	if amount <= 0 or person_id == "":
		return
	var p_rec: Dictionary = db.get_record("people", person_id)
	if player != null and player.id == person_id:
		player.linh_thach += amount
		if not p_rec.is_empty():
			p_rec["linh_thach"] = player.linh_thach
		return
	if not p_rec.is_empty():
		db.sync_purse(person_id)
		if bool(p_rec.get("is_player", false)):
			p_rec["linh_thach"] = int(p_rec.get("linh_thach", 0)) + amount
			p_rec[PENDING_REFUND_KEY] = int(p_rec.get(PENDING_REFUND_KEY, 0)) + amount
		else:
			p_rec["linh_thach"] = float(p_rec.get("linh_thach", 0.0)) + float(amount)

## Pool/cache helper `log_auction_news` for [MarketAuctions].
static func log_auction_news(db: WorldDB, year: int, season: int, ev_type: String, auc: Dictionary, text: String) -> String:
	var pid: String = str(auc.get("place_id", ""))
	return db.log_event(year, season, ev_type, text, [], [pid] if pid != "" else [], [], {
		"news": true,
		"auction_id": str(auc.get("id", "")),
		"place_id": pid,
		"fire_season": int(auc.get("fire_season", 0)),
		"text_key": "news." + ev_type,
		"text_params": {
			"place": str(auc.get("place_name", pid)),
			"auction_id": str(auc.get("id", "")),
			"fire_season": int(auc.get("fire_season", 0)),
		},
	})
