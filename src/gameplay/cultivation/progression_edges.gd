class_name ProgressionEdges
extends RefCounted
## Edges over the baseline progression. Baseline: about 3 in 10 make each realm
## breakthrough; the main character's edge (thiên mệnh perk, starting items, cơ duyên)
## lifts that toward 7 in 10; NPC edges (strong root, sect value, rich family, a
## blessing) do the same for NPCs, up to the player's level. Spec:
## design/gdd/progression-edges.md. Data: character_edges.json.
##
## Usage:
## [codeblock]
## var offered: Array = ProgressionEdges.roll_perk_choices(gd, rng)   # three perk ids
## ProgressionEdges.apply_birth(player, gd, offered[0])
## ProgressionEdges.add_perk_mods(player, gd, sheet)                   # StatSheet.build does this
## var p: Breakdown = ProgressionEdges.npc_step_chance(npc_record, gd, db) # gate_steps[g].base .. max
## [/codeblock]


## character_edges.json content.
static func config(gd: GameData) -> Dictionary:
	return gd.file("character_edges")


## Perk definition by id, or {}.
static func perk(gd: GameData, perk_id: String) -> Dictionary:
	for p in config(gd).get("perks", []):
		if p.id == perk_id:
			return p
	return {}


## Every perk definition.
static func perks(gd: GameData) -> Array:
	return config(gd).get("perks", [])


## Distinct perk ids offered at birth.
## In Self-made (`tu_dinh`) mode, returns all perk ids in stable catalogue order (0 RNG draws).
## In Fated (`thien_dinh`, default) mode, shuffles via [param rng] and returns `perk_choices` ids.
static func roll_perk_choices(gd: GameData, rng: RandomNumberGenerator, birth_mode: String = "thien_dinh") -> Array:
	var all_perks: Array = perks(gd)
	if birth_mode == "tu_dinh":
		return all_perks.map(func(p): return str(p.id))
	var n: int = int(config(gd).player.perk_choices)
	return RngUtils.shuffled(rng, all_perks).slice(0, n).map(func(p): return str(p.id))


## Gives a perk at birth: records it and applies its one-time birth effects.
static func apply_birth(c: Character, gd: GameData, perk_id: String) -> void:
	var p: Dictionary = perk(gd, perk_id)
	if p.is_empty() or c.perks.has(perk_id):
		return
	c.perks.append(perk_id)
	var birth: Dictionary = p.get("birth", {})
	if birth.has("purity_all"):
		for e in c.linh_can.elements.keys():
			c.linh_can.raise_purity(gd, e, int(birth.purity_all))


## Adds every owned perk's effects to a stat sheet (source "Thiên mệnh: <name>").
static func add_perk_mods(c: Character, gd: GameData, sheet: StatSheet) -> void:
	for id in c.perks:
		var p: Dictionary = perk(gd, str(id))
		for fx in p.get("effects", []):
			sheet.add_mod("Thiên mệnh: %s" % p.name, str(fx.stat), float(fx.value), StatSheet.KIND_PERK)


## Active protagonist gate bonus (in percentage points) for [param realm_index], or 0.0 when
## out of range (e.g., negative index or top realm with no next gate; ADR-0013).
static func protagonist_gate_bonus(gd: GameData, realm_index: int) -> float:
	if gd == null:
		return 0.0
	var by_gate: Array = config(gd).get("player", {}).get("breakthrough_bonus_by_gate", [])
	if realm_index < 0 or realm_index >= by_gate.size():
		return 0.0
	return float(by_gate[realm_index])


## The protagonist's own breakthrough bonus (user decision 2026-11-13): a life with the edge gets
## `player.breakthrough_bonus_by_gate[gate]` points on pill attempts at the gate out of its realm, as a Thiên mệnh line,
## so it sits outside the extras ceiling like the destiny perk.
static func add_protagonist_mods(c: Character, gd: GameData, sheet: StatSheet) -> void:
	if c == null or gd == null or sheet == null:
		return
	var bonus: float = protagonist_gate_bonus(gd, c.realm_index)
	if bonus != 0.0:
		sheet.add_mod("Thiên mệnh: nhân vật chính", "breakthrough_chance", bonus, StatSheet.KIND_PERK)


## Fortuitous encounters a life with the edge may receive in [param realm_index].
## Returns 0 whenever [param realm_index] is outside [code]0 .. per.size() - 1[/code]
## (e.g., negative index or top realm with no next gate; ADR-0013).
static func co_duyen_limit(gd: GameData, realm_index: int) -> int:
	var per: Array = config(gd).get("player", {}).get("co_duyen_per_realm", [])
	if realm_index < 0 or realm_index >= per.size():
		return 0
	return int(per[realm_index])


## Gives a new NPC its background edges (rich family, a blessing) by chance. Call it after the
## root is rolled: a blessing is a perk given at birth, birth effects included (linh-can.md
## rules 2 and 15).
static func assign_npc_edges(c: Character, gd: GameData, rng: RandomNumberGenerator) -> void:
	var cfg: Dictionary = config(gd).get("npc", {})
	if RngUtils.chance(rng, float(cfg.get("rich_family", {}).get("chance", 0.0))):
		c.background = "rich_family"
	if RngUtils.chance(rng, float(cfg.get("blessing", {}).get("chance", 0.0))):
		var all_perks: Array = perks(gd)
		if not all_perks.is_empty():
			var picked: Variant = RngUtils.pick(rng, all_perks)
			if picked is Dictionary and (picked as Dictionary).has("id"):
				apply_birth(c, gd, str((picked as Dictionary).id))


## An NPC's edge score (0..) from its innate record, as a breakdown.
## Guards against zero or inverted [code]strong_root[/code] purity spans ([code]purity_to <= purity_from[/code])
## by contributing 0.0 for root purity instead of dividing by zero.
static func npc_edge_score(rec: Dictionary, gd: GameData) -> Breakdown:
	var cfg: Dictionary = config(gd).npc
	var b := Breakdown.new("Edge score")
	b.base("No edge", 0.0)
	var lc: Dictionary = rec.get("linh_can", {})
	var elements: Dictionary = lc.get("elements", {})
	if not elements.is_empty():
		var avg: float = 0.0
		for e in elements.keys():
			avg += float(elements[e])
		avg /= float(elements.size())
		var sr: Dictionary = cfg.strong_root
		var span: float = float(sr.purity_to) - float(sr.purity_from)
		if span > 0.0:
			var frac: float = clampf((avg - float(sr.purity_from)) / span, 0.0, 1.0)
			if frac > 0.0:
				b.add("Strong linh căn (purity %d)" % int(avg), frac * float(sr.weight))
		var bd: int = lc.get("variants", {}).size()
		if bd > 0:
			b.add("Biến dị ×%d" % bd, minf(float(bd) * float(sr.per_variant), float(sr.variant_max)))
	var rank: String = str(rec.get("sect_rank", ""))
	if cfg.sect_rank.has(rank):
		b.add("Valued by the sect (%s)" % rank, float(cfg.sect_rank[rank]))
	if str(rec.get("background", "")) == "rich_family":
		b.add("Rich family", float(cfg.rich_family.weight))
	for id in rec.get("perks", []):
		var p: Dictionary = perk(gd, str(id))
		if not p.is_empty():
			b.add("Blessing: %s" % p.name, float(cfg.blessing.weight))
	return b


## Chance (0..1) that an NPC is fated at its next gate, as a breakdown (canh-gioi.md Formulas C2).
static func npc_step_chance(rec: Dictionary, gd: GameData, db: WorldDB = null) -> Breakdown:
	var cfg: Dictionary = config(gd).get("npc", {})
	var steps: Array = Array(cfg.get("gate_steps", []))
	var b := Breakdown.new("Breakthrough chance (NPC)")
	if steps.is_empty():
		b.base("Baseline", 0.0)
		return b
	var gate: Dictionary = steps[clampi(int(rec.get("realm_index", 0)), 0, steps.size() - 1)]
	var lo: float = float(gate.base)
	var hi: float = float(gate.max)
	var score: Breakdown = npc_edge_score(rec, gd)
	b.base("Baseline", lo)
	var e: float = minf(score.total, 1.0)
	if e > 0.0:
		b.add("Edges (score %.2f)" % score.total, pow(e, float(gate.edge_power)) * (hi - lo))
	for id in rec.get("capabilities", []):
		var fx: Dictionary = gd.capability(int(id)).get("npc_effect", {})
		if str(fx.get("type", "")) == "p_step_add":
			b.add("Capability: %s" % gd.capability(int(id)).name, float(fx.value))
	if db != null:   # provinces Stage 4: a meditation chamber at the member's sect seat
		var ch: int = ProvinceBuildings.sect_hall(db, str(rec.get("sect_id", "")), "meditation_chamber")
		if ch > 0:
			b.add("Meditation chamber %d" % ch, float(ProvinceBuildings.kind(gd, "meditation_chamber").get("step_per_level", 0.0)) * float(ch))
	b.clamp_to(lo, hi)
	return b


## Parses an authored cast member's gate fate override for [param realm_index] from `p.fates`
## (living-world-tick.md Rule 15, PE-B05, AC-PE-19). Supports Dictionary (keyed by `str(r)` or `int(r)`)
## or Array (indexed by `r`). Accepts native `bool` or canonical case-insensitive trimmed strings
## (`"will"` -> `true`, `"won't"` / `"wont"` -> `false`); returns `null` when absent, empty, or unknown
## (never raw GDScript `bool(string)`).
static func authored_fate(p: Dictionary, realm_index: int) -> Variant:
	if p.is_empty():
		return null
	var raw: Variant = p.get("fates", null)
	if raw == null:
		return null
	var val: Variant = null
	if raw is Dictionary:
		var d: Dictionary = raw as Dictionary
		var k_str: String = str(realm_index)
		if d.has(k_str):
			val = d[k_str]
		elif d.has(realm_index):
			val = d[realm_index]
		else:
			return null
	elif raw is Array:
		var arr: Array = raw as Array
		if realm_index < 0 or realm_index >= arr.size():
			return null
		val = arr[realm_index]
	else:
		return null
	if val is bool:
		return val
	if val is String:
		var s: String = (val as String).strip_edges().to_lower()
		if s == "will":
			return true
		if s == "won't" or s == "wont":
			return false
		return null
	return null


## Lightweight allocation-free sum of `lifespan_pct` effects across an NPC record's `perks`
## (PE-B07, AC-PE-20, Formula F7). Fast-returns `0.0` in O(1) when `perks` is absent or empty;
## never instantiates [StatSheet] or [Character] (ADR-0014).
static func npc_perk_lifespan_pct(p: Dictionary, gd: GameData) -> float:
	if gd == null or not p.has("perks"):
		return 0.0
	var ps_v: Variant = p["perks"]
	if not (ps_v is Array):
		return 0.0
	var ps: Array = ps_v as Array
	if ps.is_empty():
		return 0.0
	var pct: float = 0.0
	for pid in ps:
		var pk: Dictionary = perk(gd, str(pid))
		if pk.is_empty():
			continue
		for fx in pk.get("effects", []):
			if str(fx.get("stat", "")) == "lifespan_pct":
				pct += float(fx.get("value", 0.0))
	return pct
