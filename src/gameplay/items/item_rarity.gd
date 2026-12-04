class_name ItemRarity
extends RefCounted
## The shared rarity ladder (item-database.md rule 7, Formulas A) and Lost-item decay (rule 14). Data: items_rarity.json.
##
## Usage:
## [codeblock]
## var r: int = ItemRarity.of(gd, item)                       # 1..rarity_max
## var gone: Array = ItemRarity.decay_lost(gd, db, year)       # removes decayed Lost items, returns them
## [/codeblock]


## An item's rarity: its kind's rank plus the kind's offset, clamped to 1..rarity_max.
static func of(gd: GameData, item: Dictionary) -> int:
	var cfg: Dictionary = gd.file("items_rarity")
	var kind: String = str(item.get("kind", ""))
	var rank: int = 1
	match kind:
		"herb":
			rank = int(gd.herb(str(item.get("template", ""))).get("rarity", item.get("rarity", 1)))
		"material":
			rank = int(gd.material(str(item.get("template", ""))).get("rarity", 1))
		"artifact":
			rank = int(item.get("grade", 0))
		"cong_phap":
			rank = int(item.get("tier", 0))
		"artifact_blueprint":
			rank = int(item.get("grade", 1))
		"diagram_manual":   # a formation manual: its formation's grade 0-4 as rarity 1-5
			rank = int(item.get("grade", 0)) + 1
		"pill":
			var price: float = float(gd.recipe(str(item.get("template", ""))).get("price", 1))
			rank = 1
			for edge in cfg.pill_band_edges:
				if price > float(edge):
					rank += 1
		"talisman":
			var max_r: int = _max_realm(gd)
			if bool(item.get("is_phu_bao", false)):
				var pb_min: int = mini(2, max_r)
				rank = clampi(int(item.get("tier", pb_min)), pb_min, max_r) + 1
			elif item.has("tier"):
				rank = clampi(int(item.get("tier", 0)), 0, max_r)
			else:
				var td: Dictionary = _talisman(gd, str(item.get("template", "")))
				if str(td.get("tier_mode", "")) == "fixed" and td.get("fixed_tier", null) != null:
					rank = clampi(int(td.fixed_tier), 0, max_r)
				else:
					rank = clampi(int(td.get("material_rarity", 1)) - 1, 0, max_r)
		"talisman_pattern":
			var max_r_pat: int = _max_realm(gd)
			var pat_r: int = int(item.get("rarity", 2))
			if bool(item.get("is_phu_bao_pattern", false)):
				var pb_min_pat: int = mini(2, max_r_pat)
				pat_r = clampi(int(item.get("tier_hint", pb_min_pat)), pb_min_pat, max_r_pat) + 2
			return clampi(pat_r + int(cfg.kind_offset.get(kind, 0)), 2, int(cfg.rarity_max))
		"storage":
			rank = int(item.get("rarity", 1))
		"beast_egg":
			rank = int(item.get("rarity", 1))
		"insect_brood":
			rank = int(item.get("tier", 0))
		"treasure":
			rank = int(_treasure(gd, str(item.get("template", ""))).get("rarity", 4))
	return clampi(rank + int(cfg.kind_offset.get(kind, 0)), 1, int(cfg.rarity_max))


## Owner prefixes that hold market, escrow, or claim-box custody rather than bare Lost ground (`<place_id>`).
## Items under these owners must never be swept by [method decay_lost] (market.md Rules 9-10, AC-MK-13e).
const PROTECTED_OWNER_PREFIXES: Array[String] = ["claim:", "showcase:", "vault:", "auction:", "market:"]


## True when [param owner_id] uses a non-decaying custody prefix (`claim:`, `showcase:`, `vault:`, `auction:`, `market:`).
static func is_protected_owner(owner_id: String) -> bool:
	for pref in PROTECTED_OWNER_PREFIXES:
		if owner_id.begins_with(pref):
			return true
	return false


## Whether a Lost item may decay at all: bare place owner (never claim/showcase/vault/auction/market custody),
## not named, bound or reserved, and under `lost_decay_rarity_max`.
static func can_decay(gd: GameData, item: Dictionary) -> bool:
	var owner_id: String = str(item.get("owner_id", ""))
	if is_protected_owner(owner_id) or owner_id.contains(":"):
		return false
	if str(item.get("named", "")) != "" or bool(item.get("bound", false)) or bool(item.get("reserved", false)):
		return false
	return of(gd, item) < int(gd.file("items_rarity").lost_decay_rarity_max)


## Removes every ordinary item Lost at a bare `<place_id>` for `lost_decay_years` or more by [param year].
## Returns the removed records. Items owned by prefixed custody owners (`claim:`, `showcase:`, `vault:`,
## `auction:`, `market:`) are skipped untouched. An item Lost before tracking began (no `lost_since`) starts
## its count now.
static func decay_lost(gd: GameData, db: WorldDB, year: int) -> Array:
	var wait: int = int(gd.file("items_rarity").lost_decay_years)
	var gone: Array = []
	for item in db.lost_items():
		var owner_id: String = str(item.get("owner_id", ""))
		if is_protected_owner(owner_id) or owner_id.contains(":"):
			continue
		if not item.has("lost_since"):
			item["lost_since"] = year
			continue
		if year - int(item.lost_since) >= wait and can_decay(gd, item):
			gone.append(item)
	for item in gone:
		db.remove("items", str(item.id))
	return gone


static func _max_realm(gd: GameData) -> int:
	if gd != null and gd.registry != null and gd.registry.has_file("cultivation_realms"):
		var n: int = gd.realms().size()
		if n > 0:
			return n - 1
	return 4


static func _talisman(gd: GameData, talisman_id: String) -> Dictionary:
	for t in gd.file("crafting_talismans").get("talismans", []):
		if str(t.id) == talisman_id:
			return t
	return {}


static func _treasure(gd: GameData, treasure_id: String) -> Dictionary:
	for t in gd.file("items_treasures").get("treasures", []):
		if str(t.id) == treasure_id:
			return t
	return {}
