class_name MarketPavilion
extends RefCounted
## Two-way *Vạn Bảo Lâu* Treasure Pavilion Desk (Phase C1):
## - Instant Tier-2 Pawn (`0.55x` V_appraised, `25%` per-market seasonal pool cap, outside-territory
##   sect-forbidden `chân truyền` `0.825x`/`0.55x` black-market absorption + `sects.md` F16 leak discovery,
##   *Phù Bảo* delegation to F4, atomic `qty == 1` stack splitting, off-continent direct-purse Pawn).
## - Arbitrage-proof `1.80x` Appraised Showcase (`buy_showcase` -> `100%` to `pool:<market_sect>`,
##   `turnover_player`, `AC-TG-45` cargo cap, `origin_market` + `cong_phap` `market_bought`).
## - Keyed yearly auto-Showcase curation (`mkt_showcase:%d:%s:%d`, `ADR-0002`, zero `session.rng` draws,
##   zero `grade >= 3` / unique / named / `max_uses` pills / `T2 g <= 1` junk).
## - FIFO regional vault forwarding (`"vault:<dest_place_id>"`) and `showcase_hold_years = 2` expiry
##   (`destroyed_year = year`, `owner_id = ""`).
##
## Spec: design/gdd/market.md (Rules 3, 7, 10 Ch. 2A, Formula F6, AC-MK-08c, AC-MK-12b, AC-MK-14).
## Data: assets/data/economy.json (`appraisal`, `showcase`, `manual_leak`).

const _MarketAppraisal := preload("res://src/gameplay/economy/market_appraisal.gd")

const SHOWCASE_PREFIX := "showcase:"
const VAULT_PREFIX := "vault:"
const LEAK_WORLD_RECORD := "w_manual_leaks"

const _CATEGORY_ORDER: Array[String] = [
	"artifact",
	"artifact_blueprint",
	"diagram_manual",
	"talisman_pattern",
	"storage",
	"beast_egg",
	"insect_brood",
]

static var _pool_cache: Dictionary = {}   # gd_instance_id -> Dictionary of static sorted candidate arrays
static var _cached_items: ItemFactory = null
static var _cached_mkt: Market = null
static var _evictor_registered: bool = false


## Clears cached static Showcase candidate pools and helper instances (useful in tests building fresh GameData/WorldDB instances).
static func clear_cache() -> void:
	_pool_cache.clear()
	_cached_items = null
	_cached_mkt = null


## Evicts cached per-WorldDB helper instances for [param db_id] without clearing GameData pools.
static func evict_db_cache(db_id: int) -> void:
	if db_id == 0:
		return
	if _cached_mkt != null and _cached_mkt._db != null and _cached_mkt._db.get_instance_id() == db_id:
		_cached_mkt = null


static func _ensure_evictor_registered() -> void:
	if not _evictor_registered:
		_evictor_registered = true
		WorldDB.register_cache_evictor(&"MarketPavilion", Callable(MarketPavilion, "evict_db_cache"))


static func _helper_items(gd: GameData, items_opt: ItemFactory = null) -> ItemFactory:
	if items_opt != null:
		return items_opt
	if _cached_items != null and is_same(_cached_items._gd, gd):
		return _cached_items
	_cached_items = ItemFactory.new(gd)
	return _cached_items


static func _helper_market(gd: GameData, db: WorldDB, items: ItemFactory, mkt_opt: Market = null) -> Market:
	if mkt_opt != null:
		return mkt_opt
	if _cached_mkt != null and is_same(_cached_mkt._gd, gd) and is_same(_cached_mkt._db, db) and is_same(_cached_mkt._items, items):
		return _cached_mkt
	_ensure_evictor_registered()
	_cached_mkt = Market.new(gd, db, items)
	return _cached_mkt


## Owner id used for a settlement's *Vạn Bảo Lâu* Showcase pedestals.
static func showcase_owner(place_id: String) -> String:
	return SHOWCASE_PREFIX + place_id


## Owner id used for a settlement's FIFO regional Pavilion vault.
static func vault_owner(place_id: String) -> String:
	return VAULT_PREFIX + place_id


## Returns the `showcase` configuration section from `assets/data/economy.json`.
static func showcase_config(gd: GameData) -> Dictionary:
	if gd == null or gd.registry == null or not gd.registry.has_file(WorldEconomy.FILE):
		return {}
	var raw: Variant = gd.file(WorldEconomy.FILE).get("showcase", null)
	return raw as Dictionary if raw is Dictionary else {}


## Returns the `manual_leak` (F16) configuration section from `assets/data/economy.json`.
static func leak_config(gd: GameData) -> Dictionary:
	if gd == null or gd.registry == null or not gd.registry.has_file(WorldEconomy.FILE):
		return {}
	var raw: Variant = gd.file(WorldEconomy.FILE).get("manual_leak", null)
	return raw as Dictionary if raw is Dictionary else {}


## Pure-peek balance lookup for a `MoneyLedger` pool/stash record without creating missing records.
static func peek_pool_balance(db: WorldDB, pool_id: String) -> float:
	if db == null or pool_id == "" or not db.has_record(MoneyLedger.TABLE, pool_id):
		return 0.0
	return float(db.get_record(MoneyLedger.TABLE, pool_id).get("balance", 0.0))


## Maximum visible Showcase slots for [param place_kind] (`city`: 2, `great_seat`: 4, others: 0).
static func max_showcase_slots_for_kind(gd: GameData, place_kind: String) -> int:
	var slots_map: Variant = showcase_config(gd).get("slots", null)
	if not (slots_map is Dictionary):
		return 0
	var kind_cfg: Variant = (slots_map as Dictionary).get(place_kind, null)
	if not (kind_cfg is Dictionary):
		return 0
	var counts: Array = Array((kind_cfg as Dictionary).get("counts", []))
	var mx: int = 0
	for c_v in counts:
		mx = maxi(mx, int(c_v))
	return mx


## Returns active (non-destroyed) Showcase items currently on display at [param place_id].
static func showcase_items(db: WorldDB, place_id: String) -> Array:
	if db == null or place_id == "":
		return []
	var out: Array = []
	for it in db.items_of(showcase_owner(place_id)):
		if not _is_destroyed(it):
			out.append(it)
	return out


## Returns active (non-destroyed) regional vault items at [param place_id] in strict FIFO order.
static func vault_items_fifo(db: WorldDB, place_id: String) -> Array:
	if db == null or place_id == "":
		return []
	var out: Array = []
	for it in db.items_of(vault_owner(place_id)):
		if not _is_destroyed(it):
			out.append(it)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var sa: int = int(a.get("vault_seq", 0))
		var sb: int = int(b.get("vault_seq", 0))
		if sa != sb:
			return sa < sb
		var ya: int = int(a.get("pawned_year", 0))
		var yb: int = int(b.get("pawned_year", 0))
		if ya != yb:
			return ya < yb
		return str(a.get("id", "")) < str(b.get("id", ""))
	)
	return out


## True iff [param item] is rolled `T2 grade <= 1` (*Phàm/Hạ*) junk excluded from Showcase and vaults
## (market.md Rule 10, AC-MK-12b). Eligible for Pawn and Barter only.
static func is_t2_low_grade_junk(gd: GameData, item: Dictionary) -> bool:
	if item.is_empty() or str(item.get("kind", "")) != "artifact":
		return false
	if bool(item.get("unique", false)) or str(item.get("named", "")) != "":
		return false
	var sc_cfg: Dictionary = showcase_config(gd)
	var junk_tier: int = int(sc_cfg.get("t2_junk_tier", 2))
	var junk_max_g: int = int(sc_cfg.get("t2_junk_max_grade", 1))
	return int(item.get("tier", 0)) == junk_tier and int(item.get("grade", 0)) <= junk_max_g


## Resolves the destination settlement id for FIFO vault forwarding from [param place_id]:
## - `city`/`great_seat` (places with Showcase slots) use their own `"vault:<place_id>"`.
## - `0`-slot settlements (`village`, `town`, `sect_hall`, `minor_seat`, `market`) forward to their
##   regional market's primary `great_seat`/`city` (preferring `m.primary_market_place_id` when it has
##   Showcase slots, else the highest-priority `great_seat` > `city` in the market).
static func resolve_vault_destination(gd: GameData, db: WorldDB, place_id: String) -> String:
	if db == null or place_id == "":
		return place_id
	var place: Dictionary = db.get_record("places", place_id)
	if place.is_empty():
		return place_id
	if max_showcase_slots_for_kind(gd, str(place.get("kind", ""))) > 0:
		return place_id
	if db.count(WorldEconomy.TABLE) > 0:
		var reg: Dictionary = db.get_record("regions", str(place.get("region_id", "")))
		var mid: String = WorldEconomy.market_of_region(db, reg)
		if mid != "":
			var m: Dictionary = db.get_record(WorldEconomy.TABLE, mid)
			if not m.is_empty():
				var prim_id: String = str(m.get("primary_market_place_id", ""))
				if prim_id == "":
					prim_id = _peek_primary_market_place(gd, db, m)
				if prim_id != "":
					var prim_p: Dictionary = db.get_record("places", prim_id)
					if not prim_p.is_empty() and max_showcase_slots_for_kind(gd, str(prim_p.get("kind", ""))) > 0:
						return prim_id
				var best_m: String = _pick_best_vault_place_in_market(gd, db, m)
				if best_m != "":
					return best_m
				if prim_id != "":
					return prim_id
	# Off-continent or marketless fallback: prefer nearest/lexicographic great_seat or city market.
	var best_id: String = ""
	var best_rank: int = -1
	for p in db.all("places"):
		if not bool(p.get("market", false)):
			continue
		var pk: String = str(p.get("kind", ""))
		var rk: int = 2 if pk == "great_seat" else (1 if pk == "city" else 0)
		if rk <= 0:
			continue
		var pid: String = str(p.get("id", ""))
		if best_id == "" or rk > best_rank or (rk == best_rank and pid < best_id):
			best_id = pid
			best_rank = rk
	return best_id if best_id != "" else place_id


## Computes seasonal Pawn liquidity cap metadata for [param place_id] purely read-only (zero DB writes).
## Returns `{on_continent, market_id, sect_id, pool_id, pool_balance, pool_start_of_season,
## pawn_season_cap, pawn_paid_season, pawn_cap_remaining}`.
static func pawn_pool_status(gd: GameData, db: WorldDB, place_id: String) -> Dictionary:
	var on_cont: bool = db != null and db.count(WorldEconomy.TABLE) > 0
	if not on_cont:
		return {
			"on_continent": false,
			"market_id": "",
			"sect_id": "",
			"pool_id": "",
			"pool_balance": -1.0,
			"pool_start_of_season": -1.0,
			"pawn_season_cap": -1,
			"pawn_paid_season": 0,
			"pawn_cap_remaining": -1,
		}
	var sect_id: String = MoneyLedger.market_sect_of(db, place_id)
	if sect_id == "":
		return {
			"on_continent": true,
			"market_id": "",
			"sect_id": "",
			"pool_id": "",
			"pool_balance": 0.0,
			"pool_start_of_season": 0.0,
			"pawn_season_cap": 0,
			"pawn_paid_season": 0,
			"pawn_cap_remaining": 0,
		}
	var mid: String = WorldEconomy.market_id(sect_id)
	var m: Dictionary = db.get_record(WorldEconomy.TABLE, mid)
	var pool_id: String = "pool:%s" % sect_id
	var pool_bal: float = peek_pool_balance(db, pool_id)
	var pool_start: float = float(m.get("pool_start_of_season", 0.0))
	var cap_frac: float = float(_MarketAppraisal.config(gd).get("pawn_season_pool_frac", 0.25))
	var season_cap: int = 0
	if pool_start >= 1.0:
		season_cap = maxi(1, int(floor(cap_frac * pool_start)))
	var pl_v: Variant = m.get("player", null)
	var paid_so_far: int = int((pl_v as Dictionary).get("pawn_paid_season", 0)) if pl_v is Dictionary else 0
	var cap_rem: int = maxi(0, season_cap - paid_so_far)
	return {
		"on_continent": true,
		"market_id": mid,
		"sect_id": sect_id,
		"pool_id": pool_id,
		"pool_balance": pool_bal,
		"pool_start_of_season": pool_start,
		"pawn_season_cap": season_cap,
		"pawn_paid_season": paid_so_far,
		"pawn_cap_remaining": cap_rem,
	}


## Pure read-only quote for pawning one unit of [param item_id] at [param place_id] (zero DB/RNG mutations).
## Handles all outbound guards, Tier-2 eligibility, *Phù Bảo* F4 delegation, outside-territory *chân truyền*
## `0.825x`/`0.55x`, seasonal `25%` pool cap, off-continent direct payout, and confirmation warning list.
static func pawn_quote(
	gd: GameData,
	db: WorldDB,
	c: Character,
	place_id: String,
	item_id: String,
	mkt_opt: Market = null,
	items_opt: ItemFactory = null
) -> Dictionary:
	var items: ItemFactory = _helper_items(gd, items_opt)
	var mkt: Market = _helper_market(gd, db, items, mkt_opt)
	var vchk: Dictionary = mkt.validate_outbound_item(c, place_id, item_id, true)
	if not bool(vchk.ok):
		return {
			"ok": false,
			"reason": str(vchk.reason),
			"code": str(vchk.code),
			"message": str(vchk.message),
			"v_appraised": 0,
			"offer_raw": 0,
			"capped_offer": 0,
			"is_capped": false,
			"shortfall": 0,
			"warnings": [],
		}
	var item: Dictionary = vchk.item
	if _is_destroyed(item):
		return {
			"ok": false,
			"reason": "not_owned",
			"code": "not_owned",
			"message": "That item is no longer available.",
			"v_appraised": 0,
			"offer_raw": 0,
			"capped_offer": 0,
			"is_capped": false,
			"shortfall": 0,
			"warnings": [],
		}
	if not _MarketAppraisal.is_non_fungible(gd, item):
		return {
			"ok": false,
			"reason": "not_tier2",
			"code": "not_tier2",
			"message": "Only Tier-2 treasures can be pawned at the Pavilion Desk.",
			"v_appraised": 0,
			"offer_raw": 0,
			"capped_offer": 0,
			"is_capped": false,
			"shortfall": 0,
			"warnings": [],
		}
	# Phù Bảo delegates to F4 3-branch private collector contract (pure-peek variant avoids MoneyLedger._init writes).
	if bool(item.get("is_phu_bao", false)):
		var pbq: Dictionary = _pure_phu_bao_quote(gd, db, c, mkt, items, item, place_id)
		var pb_warns: Array[String] = []
		if bool(vchk.get("is_natal", false)):
			pb_warns.append("natal_treasure")
		if bool(pbq.get("is_capped", false)):
			pb_warns.append("pool_shortfall")
		return {
			"ok": bool(pbq.ok),
			"reason": str(pbq.get("reason", "")),
			"code": str(pbq.get("reason", "")),
			"message": str(pbq.get("message", "")),
			"is_phu_bao": true,
			"branch": int(pbq.get("branch", 0)),
			"v_appraised": int(pbq.get("value_of", 0)),
			"offer_raw": int(pbq.get("offer_raw", 0)),
			"capped_offer": int(pbq.get("capped_offer", 0)),
			"pool_avail": int(pbq.get("pool_avail", 0)),
			"is_capped": bool(pbq.get("is_capped", false)),
			"shortfall": int(pbq.get("shortfall", 0)),
			"slip_eff": float(pbq.get("slip_eff", 1.0)),
			"is_natal": bool(vchk.get("is_natal", false)),
			"natal_seasons": int(vchk.get("natal_seasons", 0)),
			"is_unique": false,
			"is_forbidden_outside": false,
			"will_split": false,
			"warnings": pb_warns,
		}

	var is_forbidden_outside: bool = str(item.get("sect_owner_id", "")) != "" and not mkt.is_forbidden_manual_here(item, place_id)
	var v_app: int = _MarketAppraisal.v_appraised(gd, item)
	var offer_raw: int = _MarketAppraisal.pawn_offer_raw(gd, item, is_forbidden_outside)
	var is_uniq: bool = _is_unique_item(gd, items, item)
	var is_nat: bool = bool(vchk.get("is_natal", false))
	var nat_seasons: int = int(vchk.get("natal_seasons", 0))
	var will_split: bool = int(item.get("qty", 1)) > 1
	var pstat: Dictionary = pawn_pool_status(gd, db, place_id)
	var on_cont: bool = bool(pstat.on_continent)

	var payout: int = offer_raw
	var pool_avail: int = offer_raw
	var is_capped: bool = false
	var shortfall: int = 0
	if on_cont:
		if str(pstat.sect_id) == "":
			return {
				"ok": false,
				"reason": "no_regional_market",
				"code": "no_regional_market",
				"message": "No regional Pavilion Desk operates here.",
				"v_appraised": v_app,
				"offer_raw": offer_raw,
				"capped_offer": 0,
				"is_capped": false,
				"shortfall": 0,
				"warnings": [],
			}
		pool_avail = int(floorf(float(pstat.pool_balance)))
		var cap_rem: int = int(pstat.pawn_cap_remaining)
		payout = mini(mini(pool_avail, cap_rem), offer_raw)
		if payout < 1:
			var rsn: String = "pawn_cap_exhausted" if cap_rem < 1 else "pool_empty"
			var msg: String = (
				"This market's seasonal Pavilion Pawn allowance is exhausted."
				if rsn == "pawn_cap_exhausted"
				else "The traders here have no spirit stones left this season."
			)
			return {
				"ok": false,
				"reason": rsn,
				"code": rsn,
				"message": msg,
				"is_phu_bao": false,
				"v_appraised": v_app,
				"offer_raw": offer_raw,
				"capped_offer": 0,
				"pool_avail": pool_avail,
				"pawn_season_cap": int(pstat.pawn_season_cap),
				"pawn_paid_season": int(pstat.pawn_paid_season),
				"pawn_cap_remaining": cap_rem,
				"is_capped": true,
				"shortfall": offer_raw,
				"slip_eff": 1.0,
				"is_natal": is_nat,
				"natal_seasons": nat_seasons,
				"is_unique": is_uniq,
				"is_forbidden_outside": is_forbidden_outside,
				"will_split": will_split,
				"warnings": [],
			}
		is_capped = payout < offer_raw
		shortfall = maxi(0, offer_raw - payout)

	var warns: Array[String] = []
	if is_nat:
		warns.append("natal_treasure")
	if is_uniq:
		warns.append("unique_item")
	if is_capped:
		warns.append("pool_shortfall")
	if is_forbidden_outside:
		warns.append("forbidden_leak")

	return {
		"ok": true,
		"reason": "",
		"code": "",
		"message": "",
		"is_phu_bao": false,
		"on_continent": on_cont,
		"market_id": str(pstat.market_id),
		"sect_id": str(pstat.sect_id),
		"pool_id": str(pstat.pool_id),
		"v_appraised": v_app,
		"offer_raw": offer_raw,
		"capped_offer": payout,
		"pool_avail": pool_avail,
		"pawn_season_cap": int(pstat.pawn_season_cap),
		"pawn_paid_season": int(pstat.pawn_paid_season),
		"pawn_cap_remaining": int(pstat.pawn_cap_remaining),
		"is_capped": is_capped,
		"shortfall": shortfall,
		"slip_eff": 1.0,
		"is_natal": is_nat,
		"natal_seasons": nat_seasons,
		"is_unique": is_uniq,
		"is_forbidden_outside": is_forbidden_outside,
		"will_split": will_split,
		"warnings": warns,
	}


## Structured [Breakdown] for pawning one unit of [param item_id] at [param place_id] (ADR-0013, F6).
## Strictly read-only (zero DB or RNG mutations).
static func pawn_breakdown(
	gd: GameData,
	db: WorldDB,
	c: Character,
	place_id: String,
	item_id: String,
	mkt_opt: Market = null,
	items_opt: ItemFactory = null
) -> Breakdown:
	var item: Dictionary = db.get_record("items", item_id) if db != null else {}
	if bool(item.get("is_phu_bao", false)):
		var pbq: Dictionary = pawn_quote(gd, db, c, place_id, item_id, mkt_opt, items_opt)
		var b_pb := Breakdown.new("Phù Bảo collector offer")
		var v_pb: int = int(pbq.get("v_appraised", 0))
		if v_pb <= 0:
			b_pb.base("Unavailable", 0.0)
			return b_pb
		var ratio: float = float(gd.file(WorldEconomy.FILE).get("shop", {}).get("phu_bao_collector_ratio", 0.6))
		b_pb.base("Charge-prorated value", float(v_pb))
		b_pb.mul("Collector ratio", ratio)
		var sl: float = float(pbq.get("slip_eff", 1.0))
		if sl < 1.0 - 1e-9:
			b_pb.mul("Tier-4 talisman slippage (read-only)", sl)
		var raw_pb: int = int(pbq.get("offer_raw", 0))
		if absf(float(raw_pb) - b_pb.total) > 1e-9:
			b_pb.add("Rounding (floor)", float(raw_pb) - b_pb.total)
		if bool(pbq.get("is_capped", false)):
			b_pb.clamp_to(-INF, float(int(pbq.get("capped_offer", 0))), "Pool liquidity cap", "ceil")
		return b_pb

	var q: Dictionary = pawn_quote(gd, db, c, place_id, item_id, mkt_opt, items_opt)
	var b := Breakdown.new("Pavilion Pawn offer")
	var v_app: int = int(q.get("v_appraised", 0))
	if v_app <= 0:
		b.base("Unavailable", 0.0)
		return b
	var app_cfg: Dictionary = _MarketAppraisal.config(gd)
	var rate: float = float(app_cfg.get("pawn_rate", 0.55))
	b.base("Appraised value (V_appraised)", float(v_app))
	b.mul("Pavilion Pawn rate", rate)
	if bool(q.get("is_forbidden_outside", false)):
		if not bool(item.get("shelf_origin", false)) and not bool(item.get("market_bought", false)):
			b.mul("Outside-territory black-market bonus", float(app_cfg.get("pawn_forbidden_mult", 1.5)))
	var offer_raw: int = int(q.get("offer_raw", 0))
	if absf(float(offer_raw) - b.total) > 1e-9:
		b.add("Rounding (floor)", float(offer_raw) - b.total)
	if bool(q.get("is_capped", false)):
		var cap_to: int = int(q.get("capped_offer", 0))
		b.clamp_to(-INF, float(cap_to), "Seasonal Pawn / pool liquidity cap", "ceil")
	return b


## Structured [Breakdown] for buying [param item] from the *Vạn Bảo Lâu* Showcase (ADR-0013, F6).
## Strictly read-only (zero DB or RNG mutations).
static func showcase_price_breakdown(gd: GameData, item: Dictionary) -> Breakdown:
	var b := Breakdown.new("Pavilion Showcase price")
	var v_app: int = _MarketAppraisal.v_appraised(gd, item)
	var markup: float = float(_MarketAppraisal.config(gd).get("showcase_markup", 1.8))
	b.base("Appraised value (V_appraised)", float(v_app))
	b.mul("Vạn Bảo Lâu Showcase markup", markup)
	var final_p: int = _MarketAppraisal.showcase_buy_price(gd, item)
	if absf(float(final_p) - b.total) > 1e-9:
		b.add("Rounding (ceil)", float(final_p) - b.total)
	return b


## Executes an instant Tier-2 Pavilion Pawn for one unit (`qty == 1` split) of [param item_id] at [param place_id]
## (market.md Rules 3, 7, 10 Ch. 2A, Formula F6, AC-MK-08c, AC-MK-12b).
## - Delegates unbound *Phù Bảo* to `Market.sell_phu_bao_collector` (F4).
## - Enforces seasonal `25%` pool cap on-continent (`m.player.pawn_paid_season`), `0` commodity mutation,
##   and direct-purse payout off-continent.
## - Absorbs outside-territory `chân truyền` manuals (`destroyed_year = year`, F16 leak) and `T2 g <= 1` junk
##   without placing them on Showcase or vaults; routes all other Tier-2 pawns to `"showcase:<place_id>"`
##   (if open) or FIFO `"vault:<dest_place_id>"`.
static func pawn_item(
	gd: GameData,
	db: WorldDB,
	c: Character,
	place_id: String,
	item_id: String,
	year: int,
	confirmed_flags: Dictionary = {},
	season: int = 0
) -> Dictionary:
	var items: ItemFactory = _helper_items(gd)
	var mkt: Market = _helper_market(gd, db, items)
	var q: Dictionary = pawn_quote(gd, db, c, place_id, item_id, mkt, items)
	if not bool(q.ok):
		var fail := q.duplicate(true)
		fail["paid"] = 0
		return fail

	if bool(q.get("is_phu_bao", false)):
		var pb_opts: Dictionary = confirmed_flags.duplicate()
		if bool(confirmed_flags.get("confirmed", false)) or bool(confirmed_flags.get("confirm_all", false)):
			pb_opts["confirm_shortfall"] = true
			pb_opts["confirm_natal"] = true
		return mkt.sell_phu_bao_collector(c, place_id, item_id, pb_opts)

	var warnings: Array = Array(q.get("warnings", []))
	var blanket: bool = bool(confirmed_flags.get("confirmed", false)) or bool(confirmed_flags.get("confirm_all", false))
	if not blanket and not warnings.is_empty():
		var missing: Array[String] = []
		for w_v in warnings:
			var w: String = str(w_v)
			match w:
				"natal_treasure":
					if not bool(confirmed_flags.get("confirm_natal", false)):
						missing.append(w)
				"unique_item":
					if not bool(confirmed_flags.get("confirm_unique", false)):
						missing.append(w)
				"pool_shortfall":
					if not bool(confirmed_flags.get("confirm_shortfall", false)):
						missing.append(w)
				"forbidden_leak":
					if not bool(confirmed_flags.get("confirm_forbidden_leak", false)):
						missing.append(w)
		if not missing.is_empty():
			var item_ref: Dictionary = db.get_record("items", item_id)
			var iname_c: String = str(item_ref.get("name", item_id))
			var msg_parts: PackedStringArray = []
			if missing.has("natal_treasure"):
				msg_parts.append("break your Natal Treasure bond (%d seasons)" % int(q.get("natal_seasons", 0)))
			if missing.has("unique_item"):
				msg_parts.append("pawn unique treasure %s" % iname_c)
			if missing.has("pool_shortfall"):
				msg_parts.append("accept capped payout %d of %d linh thạch (forfeit %d)" % [
					int(q.capped_offer), int(q.offer_raw), int(q.shortfall)
				])
			if missing.has("forbidden_leak"):
				msg_parts.append("risk -40 sect standing if leak is discovered (F16)")
			return {
				"ok": false,
				"needs_confirm": true,
				"reason": missing[0],
				"code": missing[0],
				"warnings": warnings.duplicate(),
				"missing_confirmations": missing,
				"v_appraised": int(q.v_appraised),
				"offer_raw": int(q.offer_raw),
				"capped_offer": int(q.capped_offer),
				"shortfall": int(q.shortfall),
				"paid": 0,
				"message": "Confirm Pavilion Pawn: %s." % "; ".join(msg_parts),
			}

	var src_item: Dictionary = db.get_record("items", item_id)
	var unit_item: Dictionary = _MarketAppraisal.split_single_unit(db, src_item)
	var unit_id: String = str(unit_item.get("id", item_id))
	var was_split: bool = unit_id != item_id
	var iname: String = str(unit_item.get("name", unit_id))

	var payout: int = int(q.capped_offer)
	var paid: int = 0
	var new_pawn_paid_season: int = int(q.get("pawn_paid_season", 0))
	if bool(q.on_continent):
		var pool_id: String = str(q.pool_id)
		var money := MoneyLedger.new(db, c)
		paid = int(money.transfer(pool_id, MoneyLedger.PLAYER, float(payout), "pavilion_pawn"))
		var m_rec: Dictionary = db.get_record(WorldEconomy.TABLE, str(q.market_id))
		if not m_rec.has("player") or not (m_rec["player"] is Dictionary):
			m_rec["player"] = {}
		new_pawn_paid_season = int((m_rec["player"] as Dictionary).get("pawn_paid_season", 0)) + paid
		(m_rec["player"] as Dictionary)["pawn_paid_season"] = new_pawn_paid_season
	else:
		c.linh_thach += payout
		paid = payout

	if not was_split:
		mkt.clear_natal_on_voluntary_outbound(c, unit_id)

	var dest_bucket: String = ""
	var dest_place_id: String = ""
	var leak_armed: bool = false
	var leak_id: String = ""
	var is_forbidden_outside: bool = bool(q.is_forbidden_outside)
	var is_junk: bool = is_t2_low_grade_junk(gd, unit_item)

	if is_forbidden_outside:
		# Black-market broker absorption: never enters public Showcase or vault; marks destroyed_year & arms F16 leak.
		var owner_sect_id: String = str(unit_item.get("sect_owner_id", ""))
		db.set_owner(unit_item, "")
		unit_item["destroyed_year"] = year
		db.put("items", unit_item)
		dest_bucket = "black_market"
		leak_id = arm_manual_leak(gd, db, owner_sect_id, c.id, "", place_id, unit_id, iname, year, season, "pawn")
		leak_armed = leak_id != ""
	elif is_junk:
		# Rolled T2 grade <= 1 junk drops cleanly without entering Showcase or vault.
		db.set_owner(unit_item, "")
		unit_item["destroyed_year"] = year
		db.put("items", unit_item)
		dest_bucket = "dropped_junk"
	else:
		var place: Dictionary = db.get_record("places", place_id)
		var max_slots: int = max_showcase_slots_for_kind(gd, str(place.get("kind", "")))
		unit_item["pavilion_source"] = "pawned"
		unit_item["pawned_year"] = year
		unit_item["pawned_from"] = place_id
		if max_slots > 0 and showcase_items(db, place_id).size() < max_slots:
			unit_item["showcase_year"] = year
			db.set_owner(unit_item, showcase_owner(place_id))
			dest_bucket = "showcase"
			dest_place_id = place_id
		else:
			dest_place_id = place_id if max_slots > 0 else resolve_vault_destination(gd, db, place_id)
			unit_item["vault_seq"] = _next_vault_seq_for(db, dest_place_id)
			db.set_owner(unit_item, vault_owner(dest_place_id))
			dest_bucket = "vault"

	var sync_events: Array = []
	if str(unit_item.get("kind", "")) == "talisman":
		sync_events = Array(Talismans.sync_slotted_loadout(db, c, [unit_id]).get("events", []))

	return {
		"ok": true,
		"reason": "",
		"code": "",
		"paid": paid,
		"v_appraised": int(q.v_appraised),
		"offer_raw": int(q.offer_raw),
		"capped_offer": payout,
		"capped": bool(q.is_capped),
		"shortfall": int(q.shortfall),
		"item_id": unit_id,
		"source_item_id": item_id,
		"split": was_split,
		"dest_bucket": dest_bucket,
		"dest_place_id": dest_place_id,
		"forbidden_outside": is_forbidden_outside,
		"leak_armed": leak_armed,
		"leak_id": leak_id,
		"pawn_season_cap": int(q.pawn_season_cap),
		"pawn_paid_season": new_pawn_paid_season,
		"sync_events": sync_events,
		"message": "Pawned %s at Vạn Bảo Lâu for %d linh thạch." % [iname, paid],
	}


## Purchases [param item_id] from the *Vạn Bảo Lâu* Showcase at [param place_id] for
## `P_showcase = max(1, ceil(V_appraised * 1.80 - 1e-6))` (immune to Tier-1 F1 modifiers;
## market.md Rule 10 Ch. 2A, Formula F6, AC-MK-12b).
## Routes `100%` of payment to `"pool:<market_sect>"` via `MoneyLedger` (`gap == 0`), increments
## `turnover_player`, enforces `AC-TG-45` cargo cap atomically, and stamps `origin_market`
## (plus `market_bought: true` on `cong_phap`).
static func buy_showcase(
	gd: GameData,
	db: WorldDB,
	c: Character,
	place_id: String,
	item_id: String,
	confirmed: Variant = true
) -> Dictionary:
	var items: ItemFactory = _helper_items(gd)
	var mkt: Market = _helper_market(gd, db, items)
	var acc: Dictionary = mkt.market_access_check(place_id, c.sect_id)
	if not bool(acc.ok):
		return {"ok": false, "reason": str(acc.reason), "code": str(acc.reason), "message": str(acc.message)}
	var item: Dictionary = db.get_record("items", item_id)
	if item.is_empty() or _is_destroyed(item) or str(item.get("owner_id", "")) != showcase_owner(place_id):
		return {"ok": false, "reason": "not_in_showcase", "code": "not_in_showcase", "message": "That item is not on the Pavilion Showcase here."}
	if mkt.is_forbidden_manual_here(item, place_id):
		return {"ok": false, "reason": "forbidden_sect_manual", "code": "forbidden_sect_manual", "message": "Forbidden sect manual — traders here refuse to touch it."}

	var v_app: int = _MarketAppraisal.v_appraised(gd, item)
	var price: int = _MarketAppraisal.showcase_buy_price(gd, item)
	var iname: String = str(item.get("name", item_id))
	var is_confirmed: bool = true
	if confirmed is Dictionary:
		var cd: Dictionary = confirmed as Dictionary
		is_confirmed = bool(cd.get("confirmed", cd.get("confirm_showcase", true)))
	else:
		is_confirmed = bool(confirmed)
	if not is_confirmed:
		return {
			"ok": false,
			"needs_confirm": true,
			"reason": "showcase_confirm_required",
			"code": "showcase_confirm_required",
			"v_appraised": v_app,
			"price": price,
			"pawn_offer_raw": _MarketAppraisal.pawn_offer_raw(gd, item),
			"message": "Confirm buying %s from Vạn Bảo Lâu Showcase for %d linh thạch?" % [iname, price],
		}

	var add_w: int = Market.item_weight_unit(gd, item)
	if add_w > 0 and Market.cargo_weight(gd, db, c.id) + add_w > Market.cargo_capacity(gd, db, c.id):
		return {"ok": false, "reason": "cargo_full", "code": "cargo_full", "message": "Not enough carry capacity for %s." % iname}
	if c.linh_thach < price:
		return {"ok": false, "reason": "insufficient_stones", "code": "insufficient_stones", "message": "%s costs %d linh thạch; you have %d." % [iname, price, c.linh_thach]}

	var on_cont: bool = db.count(WorldEconomy.TABLE) > 0
	var origin_mid: String = ""
	if on_cont:
		var sect_id: String = MoneyLedger.market_sect_of(db, place_id)
		if sect_id == "":
			return {"ok": false, "reason": "no_regional_market", "code": "no_regional_market", "message": "No regional Pavilion Desk operates here."}
		origin_mid = WorldEconomy.market_id(sect_id)
		var m_rec: Dictionary = db.get_record(WorldEconomy.TABLE, origin_mid)
		var pool_id: String = "pool:%s" % sect_id
		var money := MoneyLedger.new(db, c)
		var moved: int = int(money.transfer(MoneyLedger.PLAYER, pool_id, float(price), "showcase_buy"))
		if moved < price:
			return {"ok": false, "reason": "insufficient_stones", "code": "insufficient_stones", "message": "Could not settle %d linh thạch." % price}
		m_rec["turnover_player"] = float(m_rec.get("turnover_player", 0.0)) + float(moved)
	else:
		c.linh_thach -= price

	item.erase("pavilion_source")
	item.erase("pawned_year")
	item.erase("pawned_from")
	item.erase("showcase_year")
	item.erase("vault_seq")
	if origin_mid != "":
		item["origin_market"] = origin_mid
	if str(item.get("kind", "")) == "cong_phap":
		item["market_bought"] = true

	db.set_owner(item, c.id)
	var bought_id: String = item_id
	if ItemFactory.is_stackable(item):
		db.remove("items", item_id)
		item.erase("id")
		bought_id = mkt.add_or_merge(c, item)

	return {
		"ok": true,
		"reason": "",
		"code": "",
		"item_id": bought_id,
		"price": price,
		"v_appraised": v_app,
		"origin_market": origin_mid,
		"message": "Bought %s from Vạn Bảo Lâu Showcase for %d linh thạch." % [iname, price],
	}


## Expires player-pawned items held in `"showcase:<place_id>"` or `"vault:<place_id>"` for
## `year - pawned_year >= showcase_hold_years` (default `2`), transferring ownership to `""` and
## stamping `destroyed_year = year` (preserving `WorldDB` history & `unique_return_years`;
## market.md Rule 10 Ch. 2A, AC-MK-12b). Returns the array of expired item IDs.
static func expire_showcase_and_vault(
	db: WorldDB,
	place_id: String,
	year: int,
	gd: GameData = null
) -> Array:
	if db == null or place_id == "":
		return []
	var hold_years: int = int(_MarketAppraisal.config(gd).get("showcase_hold_years", 2)) if gd != null else 2
	var expired: Array[String] = []
	for owner_id in [showcase_owner(place_id), vault_owner(place_id)]:
		for it in db.items_of(owner_id).duplicate():
			if _is_destroyed(it):
				continue
			if str(it.get("pavilion_source", "")) == "auto":
				continue
			var py: int = int(it.get("pawned_year", it.get("showcase_year", year)))
			if year - py >= hold_years:
				db.set_owner(it, "")
				it["destroyed_year"] = year
				db.put("items", it)
				expired.append(str(it.id))
	return expired


## Yearly keyed Showcase curation for [param place_id] (`ADR-0002`:
## `RngUtils.stable_hash("mkt_showcase:%d:%s:%d" % [game_seed, place_id, year])`, zero `session.rng` draws).
## - Runs [method expire_showcase_and_vault] first.
## - Preserves surviving player-pawned Showcase items, promotes FIFO items from `"vault:<place_id>"`
##   into open slots up to the rolled target slot count, and fills remaining open slots with bounded
##   auto-curated curiosities (`0` `grade >= 3`, `0` unique/named, `0` `max_uses` pills, `0` `T2 g <= 1` junk).
## Returns the current Showcase item array at [param place_id].
static func refresh_showcase(
	gd: GameData,
	db: WorldDB,
	place_id: String,
	year: int,
	game_seed: int,
	force: bool = false
) -> Array:
	if gd == null or db == null or place_id == "":
		return []
	var place: Dictionary = db.get_record("places", place_id)
	if place.is_empty() or not bool(place.get("market", false)):
		return []
	if not force and place.has("showcase_year") and int(place.get("showcase_year", -999999)) == year:
		return showcase_items(db, place_id)

	expire_showcase_and_vault(db, place_id, year, gd)

	var pkind: String = str(place.get("kind", ""))
	var sc_cfg: Dictionary = showcase_config(gd)
	var slots_map: Dictionary = sc_cfg.get("slots", {}) as Dictionary if sc_cfg.get("slots", null) is Dictionary else {}
	if not slots_map.has(pkind):
		place["showcase_year"] = year
		return []

	var owner_id: String = showcase_owner(place_id)
	# Clear previous year's auto-curated items; keep surviving player-pawned items.
	for old in db.items_of(owner_id).duplicate():
		if str(old.get("pavilion_source", "")) == "auto":
			db.remove("items", str(old.id))

	var srng := RandomNumberGenerator.new()
	srng.seed = RngUtils.stable_hash("mkt_showcase:%d:%s:%d" % [game_seed, place_id, year])

	var kind_slots: Dictionary = slots_map[pkind] as Dictionary
	var counts: Array = Array(kind_slots.get("counts", []))
	var weights: Array = Array(kind_slots.get("weights", []))
	var target_slots: int = 0
	if not counts.is_empty():
		var sidx: int = _roll_weighted_index(srng, weights)
		target_slots = int(counts[clampi(sidx, 0, counts.size() - 1)])

	var cur_count: int = showcase_items(db, place_id).size()
	# Promote FIFO player-pawned items from this settlement's vault before rolling auto-curated items.
	if cur_count < target_slots:
		var v_fifo: Array = vault_items_fifo(db, place_id)
		for vit in v_fifo:
			if cur_count >= target_slots:
				break
			vit["showcase_year"] = year
			db.set_owner(vit, owner_id)
			cur_count += 1

	var open_slots: int = maxi(0, target_slots - cur_count)
	if open_slots > 0:
		var items: ItemFactory = _helper_items(gd)
		var pools: Dictionary = _static_showcase_pools(gd, items)
		var cat_weights_cfg: Dictionary = sc_cfg.get("category_weights", {}) as Dictionary if sc_cfg.get("category_weights", null) is Dictionary else {}
		var active_cats: Array[String] = []
		var active_weights: Array = []
		for cat in _CATEGORY_ORDER:
			var w: float = float(cat_weights_cfg.get(cat, 0.0))
			if w <= 0.0:
				continue
			if _category_has_candidates(cat, pools):
				active_cats.append(cat)
				active_weights.append(w)
		if not active_cats.is_empty():
			for _i in open_slots:
				var cidx: int = _roll_weighted_index(srng, active_weights)
				var chosen_cat: String = active_cats[clampi(cidx, 0, active_cats.size() - 1)]
				var generated: Dictionary = _spawn_showcase_item(gd, items, srng, pkind, chosen_cat, sc_cfg, pools)
				if not generated.is_empty():
					generated["owner_id"] = owner_id
					generated["pavilion_source"] = "auto"
					generated["showcase_year"] = year
					db.add("items", generated)

	place["showcase_year"] = year
	return showcase_items(db, place_id)


# --- Sects F16 Forbidden Manual Leak Discovery ------------------------------------

## Arms a `sects.md` Rule 23a / Formula F16 seasonal leak discovery record in `WorldDB`
## after an outside-territory outbound transfer (Pawn, Barter, or Auction) of a `sect_owner_id != ""`
## forbidden manual. Persists automatically across Save/Load. Returns the new leak id.
static func arm_manual_leak(
	gd: GameData,
	db: WorldDB,
	owner_sect_id: String,
	seller_id: String,
	holder_id: String,
	place_id: String,
	item_id: String,
	item_name: String,
	year: int,
	season: int = 0,
	channel: String = "pawn"
) -> String:
	if db == null or owner_sect_id == "" or seller_id == "":
		return ""
	var lcfg: Dictionary = leak_config(gd)
	var trail: int = maxi(1, int(lcfg.get("trail_seasons", 20)))
	var dist: float = _distance_to_sect_seat(db, place_id, owner_sect_id)
	var rec: Dictionary
	if db.has_record("world", LEAK_WORLD_RECORD):
		rec = db.get_record("world", LEAK_WORLD_RECORD)
	else:
		rec = {"id": LEAK_WORLD_RECORD, "next_seq": 0, "leaks": []}
		db.put("world", rec)
	var seq: int = int(rec.get("next_seq", 0)) + 1
	rec["next_seq"] = seq
	var lid: String = "leak_%d" % seq
	var leaks: Array = rec.get("leaks", []) as Array if rec.get("leaks", null) is Array else []
	leaks.append({
		"id": lid,
		"owner_sect_id": owner_sect_id,
		"seller_id": seller_id,
		"holder_id": holder_id,
		"place_id": place_id,
		"item_id": item_id,
		"item_name": item_name,
		"channel": channel,
		"dist": dist,
		"seasons_remaining": trail,
		"armed_year": year,
		"armed_season": season,
		"discovered": false,
	})
	rec["leaks"] = leaks
	return lid


## Returns active (undiscovered, `seasons_remaining > 0`) F16 manual leak records (read-only deep copies).
static func active_manual_leaks(db: WorldDB) -> Array:
	if db == null or not db.has_record("world", LEAK_WORLD_RECORD):
		return []
	var rec: Dictionary = db.get_record("world", LEAK_WORLD_RECORD)
	var out: Array = []
	for lv in Array(rec.get("leaks", [])):
		if lv is Dictionary:
			var ld: Dictionary = lv as Dictionary
			if not bool(ld.get("discovered", false)) and int(ld.get("seasons_remaining", 0)) > 0:
				out.append(ld.duplicate(true))
	return out


## Computes `sects.md` Formula F16 per-season leak discovery probability:
## `p = clamp(p0 * (1 + military_step * M_owner) * max(min_dist_factor, 1 - dist / d_reach), 0.0, 1.0)`.
static func leak_discovery_chance(gd: GameData, db: WorldDB, leak: Dictionary) -> float:
	var lcfg: Dictionary = leak_config(gd)
	var p0: float = float(lcfg.get("p0", 0.15))
	var mil_step: float = float(lcfg.get("military_step", 0.1))
	var d_reach: float = maxf(1.0, float(lcfg.get("d_reach", 200.0)))
	var min_df: float = float(lcfg.get("min_dist_factor", 0.1))
	var owner_sect_id: String = str(leak.get("owner_sect_id", ""))
	var m_owner: float = 0.0
	if db != null and owner_sect_id != "":
		var srec: Dictionary = db.get_record("sects", owner_sect_id)
		if srec.is_empty() or str(srec.get("status", "active")) != "active":
			return 0.0
		m_owner = float(srec.get("levels", {}).get("military", 0.0))
	var dist: float = maxf(0.0, float(leak.get("dist", 0.0)))
	var df: float = maxf(min_df, 1.0 - dist / d_reach)
	return clampf(p0 * (1.0 + mil_step * m_owner) * df, 0.0, 1.0)


## Processes one season of active F16 manual leaks using per-life keyed RNG (`ADR-0002`, zero `session.rng` draws).
## On discovery, applies `standing_events.leak_discovered` (`-40`) via `SectMembers` to seller (and holder if any)
## and appends a non-blocking News chronicle event. Returns newly logged event IDs.
static func tick_manual_leaks(
	gd: GameData,
	db: WorldDB,
	year: int,
	season: int,
	game_seed: int
) -> Array:
	var news: Array = []
	if db == null or not db.has_record("world", LEAK_WORLD_RECORD):
		return news
	var rec: Dictionary = db.get_record("world", LEAK_WORLD_RECORD)
	var leaks: Array = rec.get("leaks", []) as Array if rec.get("leaks", null) is Array else []
	if leaks.is_empty():
		return news
	var sm := SectMembers.new(gd, db)
	var penalty: float = sm.event("leak_discovered")
	if penalty == 0.0:
		penalty = -40.0
	for lv in leaks:
		if not (lv is Dictionary):
			continue
		var ld: Dictionary = lv as Dictionary
		if bool(ld.get("discovered", false)) or int(ld.get("seasons_remaining", 0)) <= 0:
			continue
		var p: float = leak_discovery_chance(gd, db, ld)
		ld["seasons_remaining"] = int(ld.get("seasons_remaining", 0)) - 1
		if p <= 0.0:
			continue
		var lrng := RandomNumberGenerator.new()
		lrng.seed = RngUtils.stable_hash("sect_leak:%d:%s:%d:%d" % [game_seed, str(ld.get("id", "")), year, season])
		if RngUtils.chance(lrng, p):
			ld["discovered"] = true
			ld["discovered_year"] = year
			ld["discovered_season"] = season
			var sid: String = str(ld.get("owner_sect_id", ""))
			var seller_id: String = str(ld.get("seller_id", ""))
			var holder_id: String = str(ld.get("holder_id", ""))
			if sid != "" and seller_id != "":
				sm.change_standing(sid, seller_id, penalty)
			if sid != "" and holder_id != "" and holder_id != seller_id:
				sm.change_standing(sid, holder_id, penalty)
			var sname: String = str(db.get_record("sects", sid).get("name", sid))
			var iname: String = str(ld.get("item_name", ld.get("item_id", "")))
			var eid: String = db.add("events", {
				"year": year,
				"season": season,
				"kind": "manual_leak_discovered",
				"news": true,
				"sect": sid,
				"seller": seller_id,
				"holder": holder_id,
				"place": str(ld.get("place_id", "")),
				"item": str(ld.get("item_id", "")),
				"text": "%s discovered the leak of its forbidden manual %s (standing %.0f)." % [sname, iname, penalty],
				"text_key": "news.manual_leak_discovered",
				"text_params": {"sect": sname, "manual": iname, "penalty": int(penalty)},
			})
			news.append(eid)
	return news


# --- Internal Helpers -------------------------------------------------------------

static func _is_destroyed(item: Dictionary) -> bool:
	if item.is_empty():
		return true
	if not item.has("destroyed_year"):
		return false
	var dy: Variant = item.get("destroyed_year", null)
	return dy != null and int(dy) >= 0


static func _is_unique_item(gd: GameData, items: ItemFactory, item: Dictionary) -> bool:
	if bool(item.get("unique", false)):
		return true
	var nid: String = str(item.get("named", ""))
	return nid != "" and items.is_unique(nid)


static func _next_vault_seq_for(db: WorldDB, dest_place_id: String) -> int:
	var mx: int = 0
	for it in db.items_of(vault_owner(dest_place_id)):
		var sq: int = int(it.get("vault_seq", 0))
		if sq > mx:
			mx = sq
	return mx + 1


static func _roll_weighted_index(r: RandomNumberGenerator, weights: Array) -> int:
	if weights.is_empty():
		return 0
	var total: float = 0.0
	for w in weights:
		total += maxf(0.0, float(w))
	if total <= 0.0:
		return 0
	var u: float = r.randf() * total
	var acc: float = 0.0
	for i in weights.size():
		acc += maxf(0.0, float(weights[i]))
		if u < acc:
			return i
	return weights.size() - 1


static func _static_showcase_pools(gd: GameData, items: ItemFactory) -> Dictionary:
	var gid: int = gd.get_instance_id()
	var hit: Variant = _pool_cache.get(gid, null)
	if hit is Dictionary:
		return hit as Dictionary
	var sc_cfg: Dictionary = showcase_config(gd)
	var bp_grade: int = int(sc_cfg.get("blueprint_grade", 2))
	var dm_grade: int = int(sc_cfg.get("diagram_grade", 2))
	var pat_rarity: int = int(sc_cfg.get("talisman_pattern_rarity", 4))

	var bp_pool: Array[String] = []
	if gd.registry != null and gd.registry.has_file("items_named"):
		for n_v in Array(gd.file("items_named").get("named", [])):
			if not (n_v is Dictionary):
				continue
			var nd: Dictionary = n_v as Dictionary
			var nid: String = str(nd.get("id", ""))
			if nid != "" and int(nd.get("grade", -1)) == bp_grade and items.is_craftable_named(nid):
				bp_pool.append(nid)
		bp_pool.sort()

	var dm_pool: Array[String] = []
	if gd.registry != null and gd.registry.has_file("crafting_diagrams"):
		for d_v in Array(gd.file("crafting_diagrams").get("diagrams", [])):
			if not (d_v is Dictionary):
				continue
			var dd: Dictionary = d_v as Dictionary
			var did: String = str(dd.get("id", ""))
			if did != "" and did != "truong_xa" and int(dd.get("grade", -1)) == dm_grade:
				dm_pool.append(did)
		dm_pool.sort()

	var pat_pool: Array = []
	if gd.registry != null and gd.registry.has_file("crafting_talismans"):
		var t_file: Dictionary = gd.file("crafting_talismans")
		for t_v in Array(t_file.get("talismans", [])):
			if not (t_v is Dictionary):
				continue
			var td: Dictionary = t_v as Dictionary
			var tid: String = str(td.get("id", ""))
			if tid == "" or tid == "pha_canh":
				continue
			if bool(td.get("is_phu_bao", false)) or not bool(td.get("market_shelved", true)):
				continue
			if not bool(td.get("requires_pattern", false)):
				continue
			var t_hint: int = 1
			if str(td.get("tier_mode", "")) == "fixed" and td.get("fixed_tier", null) != null:
				t_hint = clampi(int(td.get("fixed_tier", 1)), 0, 4)
			var def_r: int = clampi(t_hint + 1, 2, 5)
			if def_r == pat_rarity:
				pat_pool.append({"id": tid, "tier_hint": t_hint, "is_pb": false})
		# Include matching-rarity Phù Bảo patterns (e.g. T2 Phù Bảo pattern -> rarity 4).
		var pb_rarities: Array = Array(t_file.get("phu_bao_pattern_rarities", [4, 5, 6]))
		for pi in pb_rarities.size():
			if int(pb_rarities[pi]) == pat_rarity:
				var pb_tier: int = 2 + pi
				pat_pool.append({"id": "phu_bao_t%d" % pb_tier, "tier_hint": pb_tier, "is_pb": true})
		pat_pool.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.id) < str(b.id))

	var beast_fams: Array[String] = []
	if gd.registry != null and gd.registry.has_file("creatures_linh_thu"):
		var fams: Variant = gd.file("creatures_linh_thu").get("beast_families", null)
		if fams is Dictionary:
			for k in (fams as Dictionary).keys():
				beast_fams.append(str(k))
			beast_fams.sort()

	var insect_species: Array[String] = []
	if gd.registry != null and gd.registry.has_file("creatures_linh_trung"):
		var sp_map: Variant = gd.file("creatures_linh_trung").get("species", null)
		if sp_map is Dictionary:
			for k in (sp_map as Dictionary).keys():
				insect_species.append(str(k))
			insect_species.sort()

	var pools := {
		"artifact_blueprint": bp_pool,
		"diagram_manual": dm_pool,
		"talisman_pattern": pat_pool,
		"beast_egg": beast_fams,
		"insect_brood": insect_species,
	}
	_pool_cache[gid] = pools
	return pools


static func _category_has_candidates(cat: String, pools: Dictionary) -> bool:
	match cat:
		"artifact", "storage":
			return true
		"artifact_blueprint", "diagram_manual", "talisman_pattern", "beast_egg", "insect_brood":
			return not Array(pools.get(cat, [])).is_empty()
		_:
			return false


static func _spawn_showcase_item(
	gd: GameData,
	items: ItemFactory,
	srng: RandomNumberGenerator,
	place_kind: String,
	category: String,
	sc_cfg: Dictionary,
	pools: Dictionary
) -> Dictionary:
	match category:
		"artifact":
			var atw_all: Dictionary = sc_cfg.get("artifact_tier_weights", {}) as Dictionary if sc_cfg.get("artifact_tier_weights", null) is Dictionary else {}
			var atw_kind: Dictionary = atw_all.get(place_kind, atw_all.get("city", {"2": 80, "3": 20})) as Dictionary
			var tiers: Array[int] = []
			var t_weights: Array = []
			var tkeys: Array = atw_kind.keys()
			tkeys.sort()
			for tk in tkeys:
				var ti: int = int(str(tk))
				var tw: float = float(atw_kind[tk])
				if ti >= 2 and tw > 0.0:
					tiers.append(ti)
					t_weights.append(tw)
			var rolled_tier: int = tiers[clampi(_roll_weighted_index(srng, t_weights), 0, tiers.size() - 1)] if not tiers.is_empty() else 2
			var art_grade: int = clampi(int(sc_cfg.get("artifact_grade", 2)), 2, 2)
			return items.artifact(srng, rolled_tier, art_grade)
		"artifact_blueprint":
			var bp_pool: Array = Array(pools.get("artifact_blueprint", []))
			if bp_pool.is_empty():
				return {}
			return items.artifact_blueprint(str(RngUtils.pick(srng, bp_pool)), 1)
		"diagram_manual":
			var dm_pool: Array = Array(pools.get("diagram_manual", []))
			if dm_pool.is_empty():
				return {}
			return items.diagram_manual(str(RngUtils.pick(srng, dm_pool)))
		"talisman_pattern":
			var pat_pool: Array = Array(pools.get("talisman_pattern", []))
			if pat_pool.is_empty():
				return {}
			var pick_p: Dictionary = RngUtils.pick(srng, pat_pool) as Dictionary
			return items.talisman_pattern(str(pick_p.id), int(pick_p.tier_hint), bool(pick_p.is_pb))
		"storage":
			var sr: int = clampi(int(sc_cfg.get("storage_rarity", 3)), 3, 6)
			return items.storage(sr)
		"beast_egg":
			var fams: Array = Array(pools.get("beast_egg", []))
			if fams.is_empty():
				return {}
			var er: int = clampi(int(sc_cfg.get("beast_egg_rarity", 3)), 3, 5)
			return items.beast_egg(str(RngUtils.pick(srng, fams)), er)
		"insect_brood":
			var sps: Array = Array(pools.get("insect_brood", []))
			if sps.is_empty():
				return {}
			var bt: int = clampi(int(sc_cfg.get("insect_brood_tier", 1)), 1, 4)
			return items.insect_brood(str(RngUtils.pick(srng, sps)), bt)
	return {}


static func _peek_primary_market_place(gd: GameData, db: WorldDB, m: Dictionary) -> String:
	var hub_id: String = str(m.get("hub_place_id", ""))
	if hub_id != "":
		var hub: Dictionary = db.get_record("places", hub_id)
		if not hub.is_empty() and bool(hub.get("market", false)):
			return hub_id
	return _pick_best_vault_place_in_market(gd, db, m)


static func _pick_best_vault_place_in_market(gd: GameData, db: WorldDB, m: Dictionary) -> String:
	var mid: String = str(m.get("id", ""))
	var hub_tile: Array = Array(m.get("hub_tile", [0, 0]))
	var hx: float = float(hub_tile[0]) if hub_tile.size() >= 2 else 0.0
	var hy: float = float(hub_tile[1]) if hub_tile.size() >= 2 else 0.0
	var candidates: Array = []
	var reg_map: Variant = m.get("regions", null)
	if reg_map is Dictionary and not (reg_map as Dictionary).is_empty():
		for rid in (reg_map as Dictionary):
			var r_rec: Dictionary = db.get_record("regions", str(rid))
			for pid_v in Array(r_rec.get("places", [])):
				var p_rec: Dictionary = db.get_record("places", str(pid_v))
				if not p_rec.is_empty() and bool(p_rec.get("market", false)):
					candidates.append(p_rec)
	if candidates.is_empty():
		for p in db.all("places"):
			if not bool(p.get("market", false)):
				continue
			if WorldEconomy.market_of_region(db, db.get_record("regions", str(p.get("region_id", "")))) == mid:
				candidates.append(p)
	var best_id: String = ""
	var best_rank: int = -1
	var best_dist_sq: float = INF
	for p in candidates:
		var pk: String = str(p.get("kind", ""))
		var rk: int = 2 if pk == "great_seat" else (1 if pk == "city" else 0)
		if rk <= 0:
			continue
		var pid: String = str(p.get("id", ""))
		var dist_sq: float = INF
		var tile_v: Variant = p.get("tile", null)
		if tile_v is Array and (tile_v as Array).size() >= 2:
			var dx: float = float((tile_v as Array)[0]) - hx
			var dy: float = float((tile_v as Array)[1]) - hy
			dist_sq = dx * dx + dy * dy
		var better: bool = false
		if best_id == "" or rk > best_rank:
			better = true
		elif rk == best_rank:
			if dist_sq < best_dist_sq - 1e-9:
				better = true
			elif (is_inf(dist_sq) and is_inf(best_dist_sq)) or absf(dist_sq - best_dist_sq) <= 1e-9:
				if pid < best_id:
					better = true
		if better:
			best_id = pid
			best_rank = rk
			best_dist_sq = dist_sq
	return best_id


static func _distance_to_sect_seat(db: WorldDB, place_id: String, sect_id: String) -> float:
	var place: Dictionary = db.get_record("places", place_id)
	var sect: Dictionary = db.get_record("sects", sect_id)
	var hq_id: String = str(sect.get("hq_place_id", ""))
	var hq: Dictionary = db.get_record("places", hq_id) if hq_id != "" else {}
	var pt: Variant = place.get("tile", null)
	var ht: Variant = hq.get("tile", null)
	if pt is Array and (pt as Array).size() >= 2 and ht is Array and (ht as Array).size() >= 2:
		var dx: float = float((pt as Array)[0]) - float((ht as Array)[0])
		var dy: float = float((pt as Array)[1]) - float((ht as Array)[1])
		return sqrt(dx * dx + dy * dy)
	return 0.0


# Pure-peek mirror of Market.phu_bao_collector_quote that never instantiates MoneyLedger (zero DB writes).
static func _pure_phu_bao_quote(
	gd: GameData,
	db: WorldDB,
	c: Character,
	mkt: Market,
	items: ItemFactory,
	item: Dictionary,
	place_id: String
) -> Dictionary:
	var cfg: Dictionary = gd.file(WorldEconomy.FILE)
	var ratio: float = float(cfg.get("shop", {}).get("phu_bao_collector_ratio", cfg.get("shop", {}).get("sr_fin", 0.6)))
	if int(item.get("charges", 0)) <= 0:
		return {"ok": false, "reason": "spent_phu_bao", "branch": 0, "value_of": 0, "slip_eff": 1.0, "offer_raw": 0, "capped_offer": 0, "pool_avail": 0, "is_capped": false, "shortfall": 0}
	var eff_pid: String = place_id if place_id != "" else (c.location_id if c != null else "")
	var place: Dictionary = db.get_record("places", eff_pid)
	var v_pb: int = items.value_of(item)
	if v_pb <= 0:
		return {"ok": false, "reason": "spent_phu_bao", "branch": 0, "value_of": 0, "slip_eff": 1.0, "offer_raw": 0, "capped_offer": 0, "pool_avail": 0, "is_capped": false, "shortfall": 0}
	if db.count(WorldEconomy.TABLE) == 0:
		if place.is_empty() or not bool(place.get("market", false)):
			return {"ok": false, "reason": "no_market", "branch": 1, "value_of": v_pb, "slip_eff": 1.0, "offer_raw": 0, "capped_offer": 0, "pool_avail": 0, "is_capped": false, "shortfall": 0}
		var offer_b1: int = maxi(1, int(floor(float(v_pb) * ratio)))
		return {"ok": true, "reason": "", "branch": 1, "value_of": v_pb, "slip_eff": 1.0, "offer_raw": offer_b1, "capped_offer": offer_b1, "pool_avail": offer_b1, "is_capped": false, "shortfall": 0}
	var sect_id: String = MoneyLedger.market_sect_of(db, eff_pid)
	if sect_id == "":
		return {"ok": false, "reason": "no_regional_market", "branch": 2, "value_of": v_pb, "slip_eff": 1.0, "offer_raw": maxi(1, int(floor(float(v_pb) * ratio))), "capped_offer": 0, "pool_avail": 0, "is_capped": false, "shortfall": 0}
	var acc: Dictionary = mkt.market_access_check(eff_pid, c.sect_id if c != null else "")
	if not bool(acc.ok):
		return {"ok": false, "reason": str(acc.reason), "branch": 3, "value_of": v_pb, "slip_eff": 1.0, "offer_raw": 0, "capped_offer": 0, "pool_avail": 0, "is_capped": false, "shortfall": 0}
	var mid: String = WorldEconomy.market_id(sect_id)
	var m: Dictionary = db.get_record(WorldEconomy.TABLE, mid)
	var slip_eff: float = 1.0
	var q_sold: float = float(m.get("player", {}).get("sold_at", {}).get(eff_pid, {}).get("talisman4", 0.0))
	var cr_v: Variant = m.get("crafted", null)
	if cr_v is Dictionary and (cr_v as Dictionary).has("talisman4"):
		var t4: Dictionary = (cr_v as Dictionary)["talisman4"] as Dictionary
		var d_t4: float = maxf(float(t4.get("d", 0.0)), float(t4.get("d_min", 0.0)))
		var w_map: Dictionary = cfg.get("shop", {}).get("w_place", {})
		var pkind: String = str(place.get("kind", ""))
		var w_p: float = float(w_map.get(pkind, 1.0))
		var tot_w: float = 0.0
		var reg: Dictionary = db.get_record("regions", str(place.get("region_id", "")))
		for pid_r in Array(reg.get("places", [])):
			var pr: Dictionary = db.get_record("places", str(pid_r))
			if pr.is_empty():
				continue
			var pk_r: String = str(pr.get("kind", ""))
			if bool(pr.get("market", false)) or w_map.has(pk_r):
				tot_w += float(w_map.get(pk_r, 1.0))
		if tot_w <= 0.0:
			tot_w = w_p
		var dp_t4: float = maxf(1.0, d_t4 * w_p / maxf(1.0, tot_w))
		slip_eff = EconomyRules.slip_read_only(cfg, "talisman", q_sold, dp_t4)
	var offer_raw: int = maxi(1, int(floor(float(v_pb) * ratio * slip_eff)))
	var pool_avail: int = int(floorf(peek_pool_balance(db, "pool:%s" % sect_id)))
	if pool_avail < 1:
		return {"ok": false, "reason": "pool_empty", "branch": 3, "value_of": v_pb, "slip_eff": slip_eff, "offer_raw": offer_raw, "capped_offer": 0, "pool_avail": 0, "is_capped": true, "shortfall": offer_raw}
	var capped_offer: int = mini(pool_avail, offer_raw)
	return {"ok": true, "reason": "", "branch": 3, "value_of": v_pb, "slip_eff": slip_eff, "offer_raw": offer_raw, "capped_offer": capped_offer, "pool_avail": pool_avail, "is_capped": capped_offer < offer_raw, "shortfall": maxi(0, offer_raw - capped_offer)}
