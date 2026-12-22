class_name MarketAppraisal
extends RefCounted
## Tier-2 non-fungible item classification, Option A reference appraisal (`V_appraised`),
## Pavilion Pawn / Showcase reference pricing, and atomic `qty == 1` stack splitting.
## Spec: design/gdd/market.md (Rules 9-10, Formula F6, AC-MK-08d, AC-MK-12a).
## Data: assets/data/economy.json (`appraisal`), assets/data/items_artifacts.json, assets/data/items_sets.json.
##
## Usage:
## [codeblock]
## var tier2: bool = MarketAppraisal.is_non_fungible(gd, item)
## var v: int = MarketAppraisal.v_appraised(gd, item)
## var single: Dictionary = MarketAppraisal.split_single_unit(db, stacked_item)
## [/codeblock]

const _ItemSets := preload("res://src/gameplay/items/item_sets.gd")
const _FastHelpers := preload("res://src/gameplay/economy/auction_fast_helpers.gd")


## Returns the `appraisal` configuration section from `assets/data/economy.json`.
static func config(gd: GameData) -> Dictionary:
	if gd == null or gd.registry == null or not gd.registry.has_file("economy"):
		return {}
	var raw: Variant = gd.file("economy").get("appraisal", null)
	return raw as Dictionary if raw is Dictionary else {}


## True iff [param item] is a permanent `max_uses > 0` pill (e.g. `huyet_khi_dan`, `tay_tuy_dan`, `dien_tho_dan`).
static func is_permanent_max_uses_pill(gd: GameData, item: Dictionary) -> bool:
	if gd == null or str(item.get("kind", "")) != "pill":
		return false
	var eff: Variant = gd.recipe(str(item.get("template", ""))).get("effect", null)
	return eff is Dictionary and int((eff as Dictionary).get("max_uses", 0)) > 0


## True iff [param item] belongs to Tier-2 non-fungible / high-rarity treasure channels (market.md Rule 10).
## Covers all 10 Tier-2 item kinds:
## 1. `artifact` with `tier >= 2`, `grade >= 3`, `named != ""`, or `unique == true`
## 2. `talisman` with `is_phu_bao == true`
## 3. `cong_phap` with `tier >= 2`, `origin == "authored"`, or `sect_owner_id != ""`
## 4. `diagram_manual` with `grade >= 2`
## 5. `artifact_blueprint` with `grade >= 2`
## 6. `talisman_pattern` with `is_phu_bao_pattern == true` or `rarity >= 4`
## 7. `storage` ring with `rarity >= 3`
## 8. `beast_egg` with `rarity >= 3`
## 9. `insect_brood` with `tier >= 1`
## 10. Permanent `max_uses > 0` `pill` or `rarity >= 3` `treasure`
static func is_non_fungible(gd: GameData, item: Dictionary) -> bool:
	if item.is_empty():
		return false
	match str(item.get("kind", "")):
		"artifact":
			return (
				int(item.get("tier", 0)) >= 2
				or int(item.get("grade", 0)) >= 3
				or str(item.get("named", "")) != ""
				or bool(item.get("unique", false))
			)
		"talisman":
			return bool(item.get("is_phu_bao", false))
		"cong_phap":
			return (
				int(item.get("tier", 0)) >= 2
				or str(item.get("origin", "")) == "authored"
				or str(item.get("sect_owner_id", "")) != ""
			)
		"diagram_manual", "artifact_blueprint":
			return int(item.get("grade", 0)) >= 2
		"talisman_pattern":
			return (
				bool(item.get("is_phu_bao_pattern", false))
				or (ItemRarity.of(gd, item) >= 4 if gd != null else int(item.get("rarity", 2)) >= 4)
			)
		"storage", "beast_egg":
			return int(item.get("rarity", 1)) >= 3
		"insect_brood":
			return int(item.get("tier", 0)) >= 1
		"pill":
			return is_permanent_max_uses_pill(gd, item)
		"treasure":
			return ItemRarity.of(gd, item) >= 3 if gd != null else int(item.get("rarity", 4)) >= 3
		_:
			return false


## Reference appraisal value (`V_appraised`, market.md Formula F6) under Option A across all 10 Tier-2 kinds
## (per single unit `qty == 1`). Returns `0` only for spent `is_phu_bao` (`charges <= 0`), and `>= 1` otherwise.
static func v_appraised(gd: GameData, item: Dictionary) -> int:
	if gd == null or item.is_empty():
		return 1
	match str(item.get("kind", "")):
		"artifact":
			var base: Dictionary = gd.artifact_base(str(item.get("base", "")))
			if base.is_empty():
				return maxi(1, int(item.get("value", 1)))
			var app_cfg: Dictionary = config(gd)
			var named_id: String = str(item.get("named", ""))
			var class_idx: int = (
				2
				if (bool(item.get("unique", false)) or (named_id != "" and _is_named_unique(gd, named_id)))
				else (1 if named_id != "" else 0)
			)
			var set_mult: float = (
				1.0
				+ (
					float(app_cfg.get("set_piece_bonus", 0.15))
					* (1.0 if (named_id != "" and _ItemSets.set_of(gd, named_id) != "") else 0.0)
				)
			)
			var raw: float = (
				float(base.get("base_value", 1))
				* float(gd.artifact_tier(int(item.get("tier", 0))).get("value_scale", 1.0))
				* float(gd.artifact_grade(int(item.get("grade", 0))).get("value_mult", 1.0))
				* _class_mult(app_cfg, class_idx)
				* set_mult
			)
			return maxi(1, ItemFactory.round_half_up(raw))
		"talisman":
			return _FastHelpers.item_factory_for(gd).phu_bao_value(item) if bool(item.get("is_phu_bao", false)) else maxi(1, _FastHelpers.item_factory_for(gd).talisman_value(item))
		_:
			return maxi(1, _FastHelpers.item_factory_for(gd).value_of(item))


## Uncapped Pavilion Pawn offer (`pawn_offer_raw`, market.md Formula F6) for a single unit of [param item].
## Outside-territory `chân truyền` forbidden manuals receive `pawn_forbidden_mult` (1.5x) ONLY when neither
## `shelf_origin` nor `market_bought` is set.
static func pawn_offer_raw(gd: GameData, item: Dictionary, is_forbidden_outside: bool = false) -> int:
	var v: int = v_appraised(gd, item)
	if v <= 0:
		return 0
	var app_cfg: Dictionary = config(gd)
	var rate: float = float(app_cfg.get("pawn_rate", 0.55))
	if (
		is_forbidden_outside
		and not bool(item.get("shelf_origin", false))
		and not bool(item.get("market_bought", false))
	):
		rate *= float(app_cfg.get("pawn_forbidden_mult", 1.5))
	return maxi(1, int(floor(float(v) * rate)))


## Arbitrage-proof *Vạn Bảo Lâu* Showcase buy price (`P_showcase = max(1, ceil(V_appraised * showcase_markup - 1e-6))`,
## market.md Formula F6).
static func showcase_buy_price(gd: GameData, item: Dictionary) -> int:
	var v: int = v_appraised(gd, item)
	if v <= 0:
		return 1
	return maxi(1, int(ceil(float(v) * float(config(gd).get("showcase_markup", 1.8)) - 1e-6)))


## Atomically splits exactly one unit (`qty == 1`) from [param item] when a stacked Tier-2 item
## (e.g., permanent `max_uses` pill or `grade >= 2` `artifact_blueprint` with `qty > 1`) enters a Tier-2 channel
## (market.md Rule 9, AC-MK-08d).
##
## If `qty <= 1`, returns [param item] untouched without creating a duplicate record.
## If `qty > 1`, decrements [param item]'s `qty` by 1 and inserts a clean `qty = 1` record into [param db]
## under the same `owner_id`, returning the newly created record.
static func split_single_unit(db: WorldDB, item: Dictionary) -> Dictionary:
	if db == null or item.is_empty():
		return {}
	var cur_qty: int = int(item.get("qty", 1))
	if cur_qty <= 1:
		return item
	item["qty"] = cur_qty - 1
	var single: Dictionary = item.duplicate(true)
	single.erase("id")
	single["qty"] = 1
	return db.get_record("items", db.add("items", single))


static func _class_mult(app_cfg: Dictionary, class_idx: int) -> float:
	var raw: Variant = app_cfg.get("tier2_class_mult", [1.0, 1.2, 1.45])
	if raw is Array and not (raw as Array).is_empty():
		var arr: Array = raw as Array
		return float(arr[clampi(class_idx, 0, arr.size() - 1)])
	if raw is Dictionary:
		return float((raw as Dictionary).get(["rolled", "named", "unique"][clampi(class_idx, 0, 2)], 1.0))
	return [1.0, 1.2, 1.45][clampi(class_idx, 0, 2)]


static func _is_named_unique(gd: GameData, named_id: String) -> bool:
	var tpl: Dictionary = gd.named_item(named_id)
	if tpl.is_empty():
		return false
	if bool(tpl.get("unique", false)):
		return true
	var named_cfg: Dictionary = gd.artifacts_file().get("named", {})
	return (
		int(tpl.get("grade", 0)) + int(named_cfg.get("rarity_offset", 1)) >= int(named_cfg.get("unique_rarity_min", 5))
	)
