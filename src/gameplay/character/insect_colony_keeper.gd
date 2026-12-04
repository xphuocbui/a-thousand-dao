class_name InsectColonyKeeper
extends RefCounted
## Spirit Insect Colonies (Linh Trùng) lifecycle, colony slots, Swarm Control Budget (`B_swarm`),
## symmetric realm-gated Pack Resonance, deterministic Reverse-Priority Overload Trim,
## care modes (`breed` / `maintain` / `dormant`) with `prepaid_feed_lt` wake-up offset,
## auto-feed `diet_credit` + rare/aged-herb guard + `3.5×` `stone_substitute`,
## `cull_colony` / `disband_colony`, deterministic Devouring Evolution (`evolve_swarm`),
## Swarm Sovereign awakening, and F5 share-weighted Hölder-conjugate combat metrics.
##
## Colonies live strictly as lightweight dictionaries on [member Character.insect_colonies]
## (never `WorldDB` `"people"` rows; `ADR-0014`, max 1 owned colony per `species_id`).
## All balance constants are read from frozen `creatures_linh_trung.json`,
## `creatures_linh_thu.json`, `dao_do_capabilities.json`, `events_budgets.json`,
## `combat_engine.json`, and `cultivation_realms.json` (`ADR-0012`).
## All probabilistic rolls use keyed `RngUtils.keyed_rng()` streams (`ADR-0002`).
## Spec: `design/gdd/spirit-beasts.md` (Rules 2, 5, 8, 10, 11; Formulas F1, F2, F5).
##
## Usage:
## [codeblock]
## var colonies := InsectColonyKeeper.new(gd, db)
## var cap: int = colonies.colony_slots_total(player)
## var budget: Breakdown = colonies.swarm_budget_breakdown(player, sheet)
## var hatch: Dictionary = colonies.hatch_insect(player, brood_item_id, {"season_index": 0})
## var trim: Dictionary = colonies.evaluate_overload_trim(player, sheet)
## var evo: Dictionary = colonies.evolve_swarm(player, sheet, col_id, [mat_id], {"game_seed": 42, "season_index": 5})
## [/codeblock]

const VALID_MODES: Array[String] = ["breed", "maintain", "dormant"]

var _gd: GameData
var _db: WorldDB


func _init(gd: GameData, db: WorldDB) -> void:
	_gd = gd
	_db = db


# --- Config & Colony Lookups ----------------------------------------------------------------

## Returns the frozen `creatures_linh_trung.json` dictionary (never mutate in place).
func config() -> Dictionary:
	return _gd.file("creatures_linh_trung")


## Returns the species definition for [param species_id], or `{}` if unknown.
func species_def(species_id: String) -> Dictionary:
	return config().get("species", {}).get(species_id, {})


## Returns the live colony dictionary matching [param colony_id] on [param c], or `{}`.
func find_colony(c: Character, colony_id: String) -> Dictionary:
	if c == null or colony_id == "":
		return {}
	for raw in c.insect_colonies:
		if raw is Dictionary and str((raw as Dictionary).get("id", "")) == colony_id:
			return raw as Dictionary
	return {}


## Returns the array index of [param colony_id] in `c.insect_colonies`, or `-1`.
func find_colony_index(c: Character, colony_id: String) -> int:
	if c == null or colony_id == "":
		return -1
	for i in c.insect_colonies.size():
		var raw: Variant = c.insect_colonies[i]
		if raw is Dictionary and str((raw as Dictionary).get("id", "")) == colony_id:
			return i
	return -1


## Returns the owned colony matching [param species_id], or `{}` if none.
func find_by_species(c: Character, species_id: String) -> Dictionary:
	if c == null or species_id == "":
		return {}
	for raw in c.insect_colonies:
		if raw is Dictionary and str((raw as Dictionary).get("species_id", "")) == species_id:
			return raw as Dictionary
	return {}


## True iff [param c] already owns a colony of [param species_id] (Rule 5 1-per-species invariant).
func has_species(c: Character, species_id: String) -> bool:
	return not find_by_species(c, species_id).is_empty()


# --- AC-1: Colony Slots, `hatch_insect`, `B_swarm`, Pack Resonance & Overload Trim ----------

## Itemized [Breakdown] of [param c]'s Spirit Insect Colony slots (`colony_slots_total`, F1).
## `colony_slots_base + floor(L / colony_slots_per_skill_levels) + (1 if has_active_pen else 0) + (cap16 ? extra_colony_slots : 0)`.
## Strictly unaffected by Đạo Đồ Wood keystone **Spirit Garden** (which caps Spirit Beasts only).
func colony_slots_breakdown(c: Character) -> Breakdown:
	var cfg: Dictionary = config()
	var base_slots: int = int(cfg.get("colony_slots_base", 1))
	var per_lv: int = maxi(1, int(cfg.get("colony_slots_per_skill_levels", 3)))
	var lv: int = c.skill_level(str(cfg.get("skill", "ngu_thu")))
	var skill_bonus: int = int(floor(float(lv) / float(per_lv)))
	var pen_bonus: int = CompanionRules.colony_slots_pen_bonus(_gd, _db, c)
	var cap16_bonus: int = int(_gd.capability(16).get("params", {}).get("extra_colony_slots", 1)) if c.has_capability(16) else 0

	var b := Breakdown.new("Spirit Insect colony slots")
	b.base("Base", float(base_slots))
	if skill_bonus > 0:
		b.add("Ngự thú level %d" % lv, float(skill_bonus))
	if pen_bonus > 0:
		b.add("Active Beast Pen", float(pen_bonus))
	if cap16_bonus > 0:
		var cap16_name: String = str(_gd.capability(16).get("name", "Vạn Thú Đồng Tâm"))
		b.add(cap16_name, float(cap16_bonus))
	b.clamp_to(1.0, INF, "minimum")
	return b


## Structural Spirit Insect Colony slot ceiling `colony_slots_total` for [param c] (F1, AC-SB-01, AC-SB-18).
func colony_slots_total(c: Character) -> int:
	return int(colony_slots_breakdown(c).total)


## Pure itemized [Breakdown] of Swarm Control Budget `B_swarm` from explicit numeric inputs (F1, AC-SB-01).
## `max(1, floor(max(1.0, than_thuc) * (1.0 + swarm_budget_per_level * L) * max(0.25, 1.0 + (swarm_control_pct + cap16_pct) / 100.0)))`.
static func swarm_budget_from_values(
	gd: GameData,
	than_thuc: float,
	skill_level: int,
	swarm_control_pct: float,
	has_cap16: bool
) -> Breakdown:
	var cfg: Dictionary = gd.file("creatures_linh_trung")
	var per_lv: float = float(cfg.get("swarm_budget_per_level", 0.12))
	var min_mult: float = float(cfg.get("swarm_control_min_mult", 0.25))
	var cap16_pct: float = float(gd.capability(16).get("params", {}).get("swarm_control_pct", 50.0)) if has_cap16 else 0.0
	var base_ts: float = maxf(1.0, than_thuc)
	var total_ctrl_pct: float = swarm_control_pct + cap16_pct
	var raw_ctrl_factor: float = 1.0 + total_ctrl_pct / 100.0
	var ctrl_factor: float = maxf(min_mult, raw_ctrl_factor)

	var b := Breakdown.new("Swarm control budget (B_swarm)")
	b.base("Thần thức", base_ts)
	if skill_level > 0:
		b.add_pct("Ngự thú level %d" % skill_level, float(skill_level) * per_lv * 100.0)
	if raw_ctrl_factor < min_mult:
		b.mul("Swarm control (clamped %.0f%%)" % (min_mult * 100.0), ctrl_factor)
	elif not is_zero_approx(total_ctrl_pct):
		b.add_pct("Swarm control", total_ctrl_pct)
	var floored: float = floor(b.total)
	if absf(floored - b.total) > 1e-9:
		b.add("Floor", floored - b.total)
	b.clamp_to(1.0, INF, "minimum")
	return b


## Itemized [Breakdown] of [param c]'s Swarm Control Budget `B_swarm` (F1, AC-SB-01).
## Reads canonical `CharacterRules.than_thuc(c, gd, sheet)` and `sheet.total("swarm_control_pct")`.
func swarm_budget_breakdown(c: Character, sheet: StatSheet) -> Breakdown:
	var cfg: Dictionary = config()
	var eff_sheet: StatSheet = sheet if sheet != null else StatSheet.build(c, _gd, _db, null)
	var ts: float = CharacterRules.than_thuc(c, _gd, eff_sheet).total
	var lv: int = c.skill_level(str(cfg.get("skill", "ngu_thu")))
	var ctrl_pct: float = eff_sheet.total("swarm_control_pct")
	return swarm_budget_from_values(_gd, ts, lv, ctrl_pct, c.has_capability(16))


## Integer Swarm Control Budget `B_swarm` (`>= 1`) for [param c] (F1, AC-SB-01).
func swarm_budget(c: Character, sheet: StatSheet) -> int:
	return maxi(1, int(swarm_budget_breakdown(c, sheet).total))


## Canonical symmetric Pack Resonance element set `res_set(el)` (Rule 5):
## base elements yield `{el}`; variant elements yield `{el} ∪ variant_constituents[el]`.
static func pack_resonance_set(gd: GameData, elem: String) -> Dictionary:
	var out: Dictionary = {}
	if elem == "":
		return out
	out[elem] = true
	if gd == null:
		return out
	var vconst: Dictionary = gd.file("creatures_linh_thu").get("variant_constituents", {})
	if vconst.has(elem):
		for cel in Array(vconst[elem]):
			var s: String = str(cel)
			if s != "":
				out[s] = true
	return out


## True iff two elements share a non-empty symmetric Pack Resonance intersection `res_set(a) ∩ res_set(b) != ∅`.
static func elements_resonate(gd: GameData, elem_a: String, elem_b: String) -> bool:
	if elem_a == "" or elem_b == "":
		return false
	var set_a: Dictionary = pack_resonance_set(gd, elem_a)
	var set_b: Dictionary = pack_resonance_set(gd, elem_b)
	for k in set_a:
		if set_b.has(k):
			return true
	return false


## True iff [param col] receives symmetric realm-gated Pack Resonance from at least one loyal combat-active
## Spirit Beast of [param c] (Rule 5: `beast.realm_index >= max(0, col.tier - 1)` AND
## `res_set(beast_primary_el) ∩ res_set(species_primary_el) != ∅`).
## Optional [param active_beasts_override] supplies a custom Array of beast dicts (e.g. Fight Prep overrides).
func has_pack_resonance(c: Character, col: Dictionary, active_beasts_override: Variant = null) -> bool:
	if c == null or col.is_empty():
		return false
	var sdef: Dictionary = species_def(str(col.get("species_id", "")))
	var sp_el: String = str(sdef.get("element", ""))
	if sp_el == "":
		return false
	var min_beast_realm: int = maxi(0, int(col.get("tier", 0)) - 1)
	var beasts_list: Array = []
	if active_beasts_override is Array:
		beasts_list = active_beasts_override as Array
	else:
		for raw_id in c.beasts:
			var rec: Dictionary = _db.peek_record("people", str(raw_id))
			if rec.is_empty() or not bool(rec.get("alive", false)) or str(rec.get("owner_id", "")) != c.id:
				continue
			if not bool(rec.get("active_in_combat", true)):
				continue
			var min_loy: int = CompanionRules.loyalty_min_for(_gd, c.realm_index, rec)
			if int(rec.get("loyalty", 0)) < min_loy:
				continue
			beasts_list.append(rec)
	for raw_b in beasts_list:
		if not (raw_b is Dictionary):
			continue
		var b: Dictionary = raw_b as Dictionary
		if int(b.get("realm_index", 0)) < min_beast_realm:
			continue
		var bel: String = CompanionRules.beast_primary_element(_gd, b)
		if elements_resonate(_gd, bel, sp_el):
			return true
	return false


## Effective Swarm Control Load per deployed insect `eff_unit_load_i` (F1):
## `unit_load[t] * (cross_realm_load_mult if t > owner_realm) * (sovereign_load_mult if sovereign) * (pack_resonance_load_mult if pack_resonance)`.
func eff_unit_load(c: Character, col: Dictionary, pack_res: bool = false) -> float:
	var cfg: Dictionary = config()
	var ul_arr: Array = Array(cfg.get("unit_load", [0.25, 0.5, 1.0, 2.0, 4.0]))
	var t: int = clampi(int(col.get("tier", 0)), 0, maxi(0, ul_arr.size() - 1))
	var ul: float = float(ul_arr[t])
	if t > c.realm_index:
		ul *= float(cfg.get("cross_realm_load_mult", 3.0))
	if bool(col.get("sovereign", false)):
		ul *= float(cfg.get("sovereign_load_mult", 0.85))
	if pack_res:
		ul *= float(cfg.get("pack_resonance_load_mult", 0.90))
	return ul


## Integer Swarm Control Load `load_i` for [param n_deploy] insects (`0` if `n_deploy <= 0`, else `ceil(n * eff_unit_load - 1e-9)`).
static func load_for_count(n_deploy: int, unit_load_eff: float) -> int:
	if n_deploy <= 0:
		return 0
	return maxi(1, int(ceil(float(n_deploy) * unit_load_eff - 1e-9)))


## Itemized [Breakdown] of [param col]'s Swarm Control Load `load_i` (F1).
func colony_load_breakdown(c: Character, col: Dictionary, n_deploy_override: int = -1, active_beasts_override: Variant = null) -> Breakdown:
	var cfg: Dictionary = config()
	var ul_arr: Array = Array(cfg.get("unit_load", [0.25, 0.5, 1.0, 2.0, 4.0]))
	var t: int = clampi(int(col.get("tier", 0)), 0, maxi(0, ul_arr.size() - 1))
	var mode: String = str(col.get("mode", "maintain"))
	var cnt: int = maxi(1, int(col.get("count", 1)))
	var raw_dep: int = int(col.get("deploy_count", 0)) if n_deploy_override < 0 else n_deploy_override
	var n_dep: int = 0 if mode == "dormant" else clampi(raw_dep, 0, cnt)
	var pr: bool = has_pack_resonance(c, col, active_beasts_override)

	var b := Breakdown.new("Colony load")
	if n_dep <= 0:
		b.base("Not deployed", 0.0)
		return b
	b.base("Deployed count", float(n_dep))
	b.mul("Tier %d unit load" % t, float(ul_arr[t]))
	if t > c.realm_index:
		b.mul("Cross-realm (+1)", float(cfg.get("cross_realm_load_mult", 3.0)))
	if bool(col.get("sovereign", false)):
		b.mul("Swarm Sovereign", float(cfg.get("sovereign_load_mult", 0.85)))
	if pr:
		b.mul("Pack Resonance", float(cfg.get("pack_resonance_load_mult", 0.90)))
	var ceiled: float = float(load_for_count(n_dep, eff_unit_load(c, col, pr)))
	if absf(ceiled - b.total) > 1e-9:
		b.add("Ceiling", ceiled - b.total)
	return b


## Pure, deterministic, side-effect-free Reverse-Priority Overload Trim (F1, AC-SB-09, AC-SB-19).
## Trims deployed colonies from lowest priority (`k = d - 1`) down to `0` while `Σ load > B_swarm`,
## zeroing any secondary (`k > 0`) deployed colony trimmed into `0 < N_eff < N_deploy_min[t]` while
## preserving a sole or primary (`k == 0`) colony's direct strikes (`N_eff,0 > 0`).
## NEVER mutates saved `deploy_count` on `c.insect_colonies`.
## Optional [param opts]: `budget_override: int`, `deploy_overrides: Dictionary` (`colony_id -> int`),
## `active_beasts_override: Array`.
func evaluate_overload_trim(c: Character, sheet: StatSheet, opts: Dictionary = {}) -> Dictionary:
	var cfg: Dictionary = config()
	var min_arr: Array = Array(cfg.get("n_deploy_min", [5, 12, 30, 75, 180]))
	var b_swarm: int = int(opts.get("budget_override", swarm_budget(c, sheet)))
	b_swarm = maxi(1, b_swarm)
	var dep_overrides: Dictionary = opts.get("deploy_overrides", {}) if opts.get("deploy_overrides", null) is Dictionary else {}
	var active_beasts_ov: Variant = opts.get("active_beasts_override", null)

	var n_eff_by_id: Dictionary = {}
	var load_by_id: Dictionary = {}
	var eff_ul_by_id: Dictionary = {}
	var pr_by_id: Dictionary = {}
	var deployed_entries: Array = [] # priority-ordered entries with initial N_deploy > 0

	for raw_col in c.insect_colonies:
		if not (raw_col is Dictionary):
			continue
		var col: Dictionary = raw_col as Dictionary
		var cid: String = str(col.get("id", ""))
		var mode: String = str(col.get("mode", "maintain"))
		var cnt: int = maxi(1, int(col.get("count", 1)))
		var t: int = clampi(int(col.get("tier", 0)), 0, maxi(0, min_arr.size() - 1))
		var raw_dep: int = int(dep_overrides.get(cid, col.get("deploy_count", 0)))
		var n_dep: int = 0 if mode == "dormant" else clampi(raw_dep, 0, cnt)
		var pr: bool = has_pack_resonance(c, col, active_beasts_ov)
		var eul: float = eff_unit_load(c, col, pr)
		var ld: int = load_for_count(n_dep, eul)
		n_eff_by_id[cid] = n_dep
		load_by_id[cid] = ld
		eff_ul_by_id[cid] = eul
		pr_by_id[cid] = pr
		if n_dep > 0:
			deployed_entries.append({
				"id": cid,
				"species_id": str(col.get("species_id", "")),
				"tier": t,
				"n_before": n_dep,
				"n_eff": n_dep,
				"load_before": ld,
				"load": ld,
				"eff_ul": eul,
				"n_deploy_min": int(min_arr[t]),
			})

	var raw_total_load: int = 0
	for e in deployed_entries:
		raw_total_load += int(e.load)

	var total_load: int = raw_total_load
	var overloaded: bool = raw_total_load > b_swarm
	var trims: Array = []

	if overloaded:
		for k in range(deployed_entries.size() - 1, -1, -1):
			var excess: int = total_load - b_swarm
			if excess <= 0:
				break
			var e: Dictionary = deployed_entries[k]
			var ld_k: int = int(e.load)
			if ld_k <= 0:
				continue
			var old_n: int = int(e.n_eff)
			var old_l: int = ld_k
			var new_n: int = 0
			var new_l: int = 0
			var zeroed_stump: bool = false
			if ld_k <= excess:
				new_n = 0
				new_l = 0
			else:
				var target_load: int = ld_k - excess
				var eul_k: float = float(e.eff_ul)
				new_n = maxi(0, int(floor(float(target_load) / eul_k + 1e-9)))
				new_l = load_for_count(new_n, eul_k)
				while new_n > 0 and new_l > target_load:
					new_n -= 1
					new_l = load_for_count(new_n, eul_k)
				# Zero secondary (k > 0) sub-N_deploy_min stumps; preserve sole/primary (k == 0) direct strikes.
				if k > 0 and new_n > 0 and new_n < int(e.n_deploy_min):
					new_n = 0
					new_l = 0
					zeroed_stump = true
			e["n_eff"] = new_n
			e["load"] = new_l
			total_load = total_load - old_l + new_l
			var cid: String = str(e.id)
			n_eff_by_id[cid] = new_n
			load_by_id[cid] = new_l
			if new_n != old_n:
				trims.append({
					"id": cid,
					"species_id": str(e.species_id),
					"tier": int(e.tier),
					"before": old_n,
					"after": new_n,
					"zeroed_stump": zeroed_stump,
					"load_before": old_l,
					"load_after": new_l,
				})

	return {
		"budget": b_swarm,
		"raw_total_load": raw_total_load,
		"total_load": total_load,
		"overloaded": overloaded,
		"n_eff_by_id": n_eff_by_id,
		"load_by_id": load_by_id,
		"eff_unit_load_by_id": eff_ul_by_id,
		"pack_resonance_by_id": pr_by_id,
		"trims": trims,
	}


## Hatches an owned `insect_brood` item (`brood_item_id`) into a lightweight colony on
## [member Character.insect_colonies] (`1` season, `0` rows added to `WorldDB` `"people"`; Rule 8, AC-SB-07).
## Refuses in `0` seasons if item is invalid/reserved, `brood.tier > c.realm_index`, duplicate `species_id`,
## or `c.insect_colonies.size() >= colony_slots_total`.
func hatch_insect(c: Character, brood_item_id: String, ctx: Dictionary = {}) -> Dictionary:
	var brood: Dictionary = _db.get_record("items", brood_item_id)
	if brood.is_empty() or str(brood.get("owner_id", "")) != c.id or str(brood.get("kind", "")) != "insect_brood":
		return {"ok": false, "seasons_spent": 0, "reason": "invalid_brood", "message": "Invalid insect brood."}
	var unavail_r: String = CompanionRules.item_unavailable_reason(brood, true)
	if unavail_r == "reserved_item":
		return {"ok": false, "seasons_spent": 0, "reason": "reserved", "message": "That brood is currently reserved."}
	if unavail_r != "":
		return {"ok": false, "seasons_spent": 0, "reason": "unavailable", "message": "That brood is currently unavailable."}

	var cfg: Dictionary = config()
	var species_id: String = str(brood.get("species_id", ""))
	var sdef: Dictionary = species_def(species_id)
	if species_id == "" or sdef.is_empty():
		return {"ok": false, "seasons_spent": 0, "reason": "unknown_species", "message": "Unknown insect species %s." % species_id}

	var brood_tier: int = clampi(int(brood.get("tier", 0)), 0, maxi(0, _gd.realms().size() - 1))
	if brood_tier > c.realm_index:
		return {
			"ok": false,
			"seasons_spent": 0,
			"reason": "realm_too_high",
			"message": "Its aura exceeds your realm — advance before hatching.",
		}

	if has_species(c, species_id):
		return {
			"ok": false,
			"seasons_spent": 0,
			"reason": "duplicate_species",
			"message": "You already tend a colony of this species — cultivate or disband it first.",
		}

	var cap: int = colony_slots_total(c)
	if c.insect_colonies.size() >= cap:
		return {
			"ok": false,
			"seasons_spent": 0,
			"reason": "slots_full",
			"message": "No free Spirit Insect colony slots (limit %d)." % cap,
		}

	var start_count: int = maxi(1, int(brood.get("start_count", int(cfg.get("hatch_start_count", 20)))))
	var already_active: bool = CompanionRules.has_any_active_companion(_db, c)
	var auto_benched: bool = c.has_capability(17) and already_active
	var init_deploy: int = 0 if auto_benched else start_count

	var col_id: String = _mint_colony_id(c, species_id, ctx)
	var col := {
		"id": col_id,
		"species_id": species_id,
		"tier": brood_tier,
		"count": start_count,
		"mode": "breed",
		"deploy_count": init_deploy,
		"breed_target": 0,
		"diet_credit": 0.0,
		"stone_substitute": false,
		"sovereign": false,
		"evolve_insight_pp": 0.0,
		"dormant_seasons": 0,
		"prepaid_feed_lt": 0,
		"hatched_this_season": true,
		"evolved_this_season": false,
		"heirloom_locked": false,
	}
	c.insect_colonies.append(col)
	_db.remove("items", brood_item_id)

	var beast_cfg: Dictionary = _gd.file("creatures_linh_thu")
	var xp_gain: float = float(cfg.get("xp_per_hatch_insect", 40.0))
	c.add_skill_xp(str(cfg.get("skill", "ngu_thu")), xp_gain, float(beast_cfg.get("xp_per_level", 100.0)), int(beast_cfg.get("max_level", 9)))

	var codex_entry: String = "insect:" + species_id
	var codex_v: Variant = ctx.get("codex", null)
	if codex_v is Codex:
		(codex_v as Codex).record(
			Codex.BOOK_BEASTS,
			codex_entry,
			CodexStore.LEVEL_KNOWN,
			c,
			bool(ctx.get("cheated", false)),
			int(ctx.get("year", 0))
		)

	return {
		"ok": true,
		"seasons_spent": 1,
		"colony_id": col_id,
		"species_id": species_id,
		"tier": brood_tier,
		"count": start_count,
		"deploy_count": init_deploy,
		"auto_benched": auto_benched,
		"codex_entry": codex_entry,
		"xp_gained": xp_gain,
		"message": "%s colony established (%d insects)." % [str(sdef.get("name_vi", species_id)), start_count],
	}


func _mint_colony_id(c: Character, species_id: String, ctx: Dictionary) -> String:
	if ctx.has("colony_id") and str(ctx.colony_id) != "":
		return str(ctx.colony_id)
	var season_idx: int = int(ctx.get("season_index", 0))
	var base: String = "col_%s_%d" % [species_id, season_idx]
	if find_colony(c, base).is_empty():
		return base
	var suffix: int = 2
	while not find_colony(c, "%s_%d" % [base, suffix]).is_empty():
		suffix += 1
	return "%s_%d" % [base, suffix]


# --- AC-2 & AC-3: Breeding Rate, Seasonal Feed/Diet Formulas, Care Modes & Upkeep -----------

## Seasonal breeding rate `g_breed` (F5):
## `g_breed_base * (1 + 0.06*L + 0.002*max(0, Moc) + 0.08*pen_eff_here + 0.004*max(0, companion_health_pct))`.
func g_breed(c: Character, sheet: StatSheet) -> float:
	var cfg: Dictionary = config()
	var base: float = float(cfg.get("g_breed_base", 0.16))
	var lv: int = c.skill_level(str(cfg.get("skill", "ngu_thu")))
	var moc: float = maxf(0.0, c.linh_can.purity("moc"))
	var pen: int = CompanionRules.pen_eff_here(_gd, _db, c)
	var vit: float = maxf(0.0, sheet.total("companion_health_pct")) if sheet != null else 0.0
	var mult: float = 1.0
	mult += float(lv) * float(cfg.get("breed_per_skill_level", 0.06))
	mult += moc * float(cfg.get("breed_per_moc_purity", 0.002))
	mult += float(pen) * float(cfg.get("breed_per_pen_level", 0.08))
	mult += vit * float(cfg.get("breed_per_vitality_pct", 0.004))
	return base * mult


## Seasonal full stone feed `swarm_feed_season` (`>= 1`) for [param col] (F5).
## `max(1, ceil(feed_per_ref[t] * (N / N_ref[t]) * cross_mult * (1 - feed_cut) - 1e-9))`.
func swarm_feed_season(c: Character, col: Dictionary) -> int:
	var cfg: Dictionary = config()
	var fpr: Array = Array(cfg.get("feed_per_ref", [3, 15, 110, 750, 5500]))
	var nref: Array = Array(cfg.get("n_ref", [50, 120, 300, 750, 1800]))
	var t: int = clampi(int(col.get("tier", 0)), 0, maxi(0, mini(fpr.size(), nref.size()) - 1))
	var cnt: float = float(maxi(1, int(col.get("count", 1))))
	var cross_mult: float = float(cfg.get("cross_realm_feed_mult", 2.0)) if t > c.realm_index else 1.0
	var cut: float = CompanionRules.character_feed_cut(_gd, _db, c)
	var raw: float = float(fpr[t]) * (cnt / maxf(1.0, float(nref[t]))) * cross_mult * (1.0 - cut)
	return maxi(1, int(ceil(raw - 1e-9)))


## Itemized [Breakdown] of `swarm_feed_season` for [param col] (F5).
func swarm_feed_breakdown(c: Character, col: Dictionary) -> Breakdown:
	var cfg: Dictionary = config()
	var fpr: Array = Array(cfg.get("feed_per_ref", [3, 15, 110, 750, 5500]))
	var nref: Array = Array(cfg.get("n_ref", [50, 120, 300, 750, 1800]))
	var t: int = clampi(int(col.get("tier", 0)), 0, maxi(0, mini(fpr.size(), nref.size()) - 1))
	var cnt: int = maxi(1, int(col.get("count", 1)))
	var cross: bool = t > c.realm_index
	var cross_mult: float = float(cfg.get("cross_realm_feed_mult", 2.0)) if cross else 1.0
	var cut: float = CompanionRules.character_feed_cut(_gd, _db, c)
	var final_lt: int = swarm_feed_season(c, col)

	var b := Breakdown.new("Seasonal swarm feed (LT)")
	b.base("Tier %d feed / N_ref" % t, float(fpr[t]))
	b.mul("Count %d / %d" % [cnt, int(nref[t])], float(cnt) / maxf(1.0, float(nref[t])))
	if cross:
		b.mul("Cross-realm (+1)", cross_mult)
	if cut > 0.0:
		b.add_pct("Feed discount", -cut * 100.0)
	if absf(float(final_lt) - b.total) > 1e-9:
		b.add("Ceiling", float(final_lt) - b.total)
	b.clamp_to(1.0, INF, "minimum")
	return b


## Seasonal maintain stone bill & upfront wake-up fee `maintain_feed = max(1, ceil(0.35 * swarm_feed_season - 1e-9))` (F5).
func maintain_feed(c: Character, col: Dictionary) -> int:
	var frac: float = float(config().get("maintain_feed_frac", 0.35))
	return maxi(1, int(ceil(frac * float(swarm_feed_season(c, col)) - 1e-9)))


## Seasonal species-diet material value `V_diet_season` (`>= 1`) required in `breed` mode (F5).
## `max(1, ceil(diet_val_per_ref[t] * (N / N_ref[t]) * cross_mult * (1 - feed_cut) - 1e-9))`.
func v_diet_season(c: Character, col: Dictionary) -> int:
	var cfg: Dictionary = config()
	var dpr: Array = Array(cfg.get("diet_val_per_ref", [12, 48, 190, 760, 3000]))
	var nref: Array = Array(cfg.get("n_ref", [50, 120, 300, 750, 1800]))
	var t: int = clampi(int(col.get("tier", 0)), 0, maxi(0, mini(dpr.size(), nref.size()) - 1))
	var cnt: float = float(maxi(1, int(col.get("count", 1))))
	var cross_mult: float = float(cfg.get("cross_realm_feed_mult", 2.0)) if t > c.realm_index else 1.0
	var cut: float = CompanionRules.character_feed_cut(_gd, _db, c)
	var raw: float = float(dpr[t]) * (cnt / maxf(1.0, float(nref[t]))) * cross_mult * (1.0 - cut)
	return maxi(1, int(ceil(raw - 1e-9)))


## Itemized [Breakdown] of `V_diet_season` for [param col] (F5).
func v_diet_breakdown(c: Character, col: Dictionary) -> Breakdown:
	var cfg: Dictionary = config()
	var dpr: Array = Array(cfg.get("diet_val_per_ref", [12, 48, 190, 760, 3000]))
	var nref: Array = Array(cfg.get("n_ref", [50, 120, 300, 750, 1800]))
	var t: int = clampi(int(col.get("tier", 0)), 0, maxi(0, mini(dpr.size(), nref.size()) - 1))
	var cnt: int = maxi(1, int(col.get("count", 1)))
	var cross: bool = t > c.realm_index
	var cross_mult: float = float(cfg.get("cross_realm_feed_mult", 2.0)) if cross else 1.0
	var cut: float = CompanionRules.character_feed_cut(_gd, _db, c)
	var final_v: int = v_diet_season(c, col)

	var b := Breakdown.new("Seasonal diet value (V_diet)")
	b.base("Tier %d diet / N_ref" % t, float(dpr[t]))
	b.mul("Count %d / %d" % [cnt, int(nref[t])], float(cnt) / maxf(1.0, float(nref[t])))
	if cross:
		b.mul("Cross-realm (+1)", cross_mult)
	if cut > 0.0:
		b.add_pct("Feed discount", -cut * 100.0)
	if absf(float(final_v) - b.total) > 1e-9:
		b.add("Ceiling", float(final_v) - b.total)
	b.clamp_to(1.0, INF, "minimum")
	return b


## Switches [param colony_id]'s seasonal care mode (`"breed"`, `"maintain"`, `"dormant"`; `0` seasons; Rule 8, AC-SB-07).
## Waking `dormant → maintain|breed` charges upfront `maintain_feed` via `MoneyLedger` `"craft_fuel"`,
## sets `prepaid_feed_lt = maintain_feed`, and locks re-entering `"dormant"` until Step 13b clears `prepaid_feed_lt`.
func set_colony_mode(c: Character, colony_id: String, new_mode: String) -> Dictionary:
	if not VALID_MODES.has(new_mode):
		return {"ok": false, "seasons_spent": 0, "reason": "invalid_mode", "message": "Invalid care mode %s." % new_mode}
	var col: Dictionary = find_colony(c, colony_id)
	if col.is_empty():
		return {"ok": false, "seasons_spent": 0, "reason": "not_found", "message": "Colony %s not found." % colony_id}

	var cur_mode: String = str(col.get("mode", "maintain"))
	if new_mode == cur_mode:
		return {"ok": true, "seasons_spent": 0, "changed": false, "mode": cur_mode, "wake_fee_paid": 0}

	if new_mode == "dormant":
		if int(col.get("prepaid_feed_lt", 0)) > 0:
			return {
				"ok": false,
				"seasons_spent": 0,
				"reason": "prepaid_lock",
				"message": "Cannot return to dormant until after the next seasonal tick.",
			}
		col["mode"] = "dormant"
		return {"ok": true, "seasons_spent": 0, "changed": true, "mode": "dormant", "wake_fee_paid": 0}

	if cur_mode == "dormant":
		if bool(col.get("heirloom_locked", false)) or int(col.get("tier", 0)) > c.realm_index + 1:
			return {
				"ok": false,
				"seasons_spent": 0,
				"reason": "heirloom_locked",
				"message": "This heirloom colony exceeds your realm and cannot be woken yet.",
			}
		var wake_fee: int = maintain_feed(c, col)
		if c.linh_thach < wake_fee:
			return {
				"ok": false,
				"seasons_spent": 0,
				"reason": "insufficient_stones",
				"cost": wake_fee,
				"message": "Requires %d spirit stones to wake this colony." % wake_fee,
			}
		MoneyLedger.player_pay(_db, c, "", wake_fee, "craft_fuel")
		col["prepaid_feed_lt"] = wake_fee
		col["mode"] = new_mode
		return {
			"ok": true,
			"seasons_spent": 0,
			"changed": true,
			"mode": new_mode,
			"wake_fee_paid": wake_fee,
			"prepaid_feed_lt": wake_fee,
			"message": "Colony woken (%d LT prepaid; re-hibernation locked until next season)." % wake_fee,
		}

	col["mode"] = new_mode
	return {"ok": true, "seasons_spent": 0, "changed": true, "mode": new_mode, "wake_fee_paid": 0}


## Culls surplus insects from [param colony_id] down to [param keep_count] (`0` seasons, `0` refund; Rule 8, AC-SB-07).
## Refuses `keep_count < 1` or `keep_count >= count`. Clamps `deploy_count <= keep_count`.
func cull_colony(c: Character, colony_id: String, keep_count: int) -> Dictionary:
	var col: Dictionary = find_colony(c, colony_id)
	if col.is_empty():
		return {"ok": false, "seasons_spent": 0, "reason": "not_found", "refund_lt": 0, "refund_items": 0, "message": "Colony not found."}
	var cur_count: int = int(col.get("count", 1))
	if keep_count < 1 or keep_count >= cur_count:
		return {
			"ok": false,
			"seasons_spent": 0,
			"reason": "invalid_keep_count",
			"refund_lt": 0,
			"refund_items": 0,
			"message": "keep_count must be strictly between 1 and %d." % (cur_count - 1),
		}
	col["count"] = keep_count
	col["deploy_count"] = mini(int(col.get("deploy_count", 0)), keep_count)
	return {
		"ok": true,
		"seasons_spent": 0,
		"colony_id": colony_id,
		"count": keep_count,
		"deploy_count": int(col["deploy_count"]),
		"refund_lt": 0,
		"refund_items": 0,
		"message": "Colony culled from %d to %d (0 refund)." % [cur_count, keep_count],
	}


## Permanently disbands [param colony_id] (`0` seasons, `0` stones / `0` materials refunded; Rule 8, AC-SB-07).
func disband_colony(c: Character, colony_id: String) -> Dictionary:
	var idx: int = find_colony_index(c, colony_id)
	if idx < 0:
		return {"ok": false, "seasons_spent": 0, "reason": "not_found", "refund_lt": 0, "refund_items": 0, "message": "Colony not found."}
	c.insect_colonies.remove_at(idx)
	return {
		"ok": true,
		"seasons_spent": 0,
		"colony_id": colony_id,
		"refund_lt": 0,
		"refund_items": 0,
		"message": "Colony disbanded (0 refund).",
	}


## Updates saved `deploy_count` on [param colony_id], clamped to `0..count` (`0` seasons).
func set_deploy_count(c: Character, colony_id: String, deploy_count: int) -> Dictionary:
	var col: Dictionary = find_colony(c, colony_id)
	if col.is_empty():
		return {"ok": false, "seasons_spent": 0, "reason": "not_found", "message": "Colony not found."}
	var clamped: int = clampi(deploy_count, 0, maxi(1, int(col.get("count", 1))))
	col["deploy_count"] = clamped
	return {"ok": true, "seasons_spent": 0, "colony_id": colony_id, "deploy_count": clamped}


## Sets `breed_target` (`>= 0`; `0` disables auto-stop) on [param colony_id] (`0` seasons).
func set_breed_target(c: Character, colony_id: String, target: int) -> Dictionary:
	var col: Dictionary = find_colony(c, colony_id)
	if col.is_empty():
		return {"ok": false, "seasons_spent": 0, "reason": "not_found", "message": "Colony not found."}
	var v: int = maxi(0, target)
	col["breed_target"] = v
	return {"ok": true, "seasons_spent": 0, "colony_id": colony_id, "breed_target": v}


## Toggles `stone_substitute` (`3.5×` emergency shortfall billing) on [param colony_id] (`0` seasons).
func set_stone_substitute(c: Character, colony_id: String, enabled: bool) -> Dictionary:
	var col: Dictionary = find_colony(c, colony_id)
	if col.is_empty():
		return {"ok": false, "seasons_spent": 0, "reason": "not_found", "message": "Colony not found."}
	col["stone_substitute"] = enabled
	return {"ok": true, "seasons_spent": 0, "colony_id": colony_id, "stone_substitute": enabled}


## Moves [param colony_id] to priority index [param new_index] in `c.insect_colonies` (`0` seasons).
func reorder_colony(c: Character, colony_id: String, new_index: int) -> Dictionary:
	var idx: int = find_colony_index(c, colony_id)
	if idx < 0:
		return {"ok": false, "seasons_spent": 0, "reason": "not_found", "message": "Colony not found."}
	var target: int = clampi(new_index, 0, maxi(0, c.insect_colonies.size() - 1))
	if target != idx:
		var col: Variant = c.insect_colonies[idx]
		c.insect_colonies.remove_at(idx)
		c.insect_colonies.insert(target, col)
	return {"ok": true, "seasons_spent": 0, "colony_id": colony_id, "index": target}


## Pure, side-effect-free simulation of Step 13b `breed` auto-feed for [param col] (Rule 8, AC-SB-17).
## Evaluates species diet matches, skips planted/bound/reserved/breakthrough/`linh_thach_khoang` and
## rare/aged items matching `held_value > max(60, 3 * V_diet_season) OR (kind == "herb" and held_value > 2 * herb_credit)`,
## sorts deterministically by `(held_value asc, age asc, item_id asc)`, and computes atomic `stone_due`
## and `can_pay` without mutating any inventory, credit, or purse state.
func plan_auto_feed(c: Character, col: Dictionary) -> Dictionary:
	var cfg: Dictionary = config()
	var full_feed: int = swarm_feed_season(c, col)
	var prepaid: int = maxi(0, int(col.get("prepaid_feed_lt", 0)))
	var base_stone_due: int = maxi(0, full_feed - prepaid)
	var v_diet: int = v_diet_season(c, col)
	var cur_credit: float = maxf(0.0, float(col.get("diet_credit", 0.0)))
	var need: float = maxf(0.0, float(v_diet) - cur_credit)

	var sdef: Dictionary = species_def(str(col.get("species_id", "")))
	var diet: Dictionary = sdef.get("diet", {})
	var diet_mats: Array = Array(diet.get("materials", []))
	var diet_herb_els: Array = Array(diet.get("herb_elements", []))
	var bt_herbs: Array = Market.breakthrough_main_herbs(_gd)
	var items_f := ItemFactory.new(_gd)

	var rare_floor: float = float(cfg.get("auto_feed_rare_floor", 60))
	var rare_mult: float = float(cfg.get("auto_feed_rare_mult", 3.0))
	var herb_ratio_max: float = float(cfg.get("auto_feed_herb_ratio_max", 2.0))
	var rare_cap: float = maxf(rare_floor, rare_mult * float(v_diet))

	var candidates: Array = []
	var skipped_rare_aged: Array = []
	var skipped_protected: Array = []

	for raw_it in _db.items_of(c.id):
		var it: Dictionary = raw_it
		var kind: String = str(it.get("kind", ""))
		if kind != "material" and kind != "herb":
			continue
		var tpl: String = str(it.get("template", ""))
		if kind == "material":
			if tpl == CompanionRules.FORBIDDEN_MATERIAL_ID or not diet_mats.has(tpl):
				continue
		else:
			if diet_herb_els.is_empty():
				continue
			var hdef: Dictionary = _gd.herb(tpl)
			if hdef.is_empty():
				continue
			var el_match: bool = false
			for he in ItemFactory.herb_elements(hdef):
				if diet_herb_els.has(str(he)):
					el_match = true
					break
			if not el_match:
				continue

		var iid: String = str(it.get("id", ""))
		if not CompanionRules.is_item_spendable(it):
			skipped_protected.append(iid)
			continue
		if kind == "herb":
			if int(it.get("plot", -1)) >= 0 or bt_herbs.has(tpl):
				skipped_protected.append(iid)
				continue

		var held_value: int = items_f.value_of(it)
		var unit_credit: int = 1
		if kind == "herb":
			unit_credit = CompanionRules.herb_credit(_gd, it)
		else:
			var mdef: Dictionary = _gd.material(tpl)
			unit_credit = maxi(1, int(mdef.get("base_value", it.get("value", 1))))

		var too_rare: bool = float(held_value) > rare_cap
		var aged_herb_guard: bool = (kind == "herb" and float(held_value) > herb_ratio_max * float(unit_credit))
		if too_rare or aged_herb_guard:
			skipped_rare_aged.append(iid)
			continue

		candidates.append({
			"id": iid,
			"kind": kind,
			"held_value": held_value,
			"age": float(it.get("age", 0.0)),
			"qty": maxi(1, int(it.get("qty", 1))),
			"unit_credit": unit_credit,
		})

	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a.held_value) != int(b.held_value):
			return int(a.held_value) < int(b.held_value)
		if not is_equal_approx(float(a.age), float(b.age)):
			return float(a.age) < float(b.age)
		return str(a.id) < str(b.id)
	)

	var picks: Array = []
	var matched_value: float = 0.0
	if need > 1e-9:
		for cand in candidates:
			var rem: float = need - matched_value
			if rem <= 1e-9:
				break
			var uc: int = maxi(1, int(cand.unit_credit))
			var max_q: int = int(cand.qty)
			var take: int = mini(max_q, maxi(1, int(ceil(rem / float(uc) - 1e-9))))
			picks.append({"id": str(cand.id), "take": take, "unit_credit": uc})
			matched_value += float(take * uc)

	var shortfall: float = maxf(0.0, need - matched_value)
	var overshoot: float = maxf(0.0, matched_value - need)
	var sub_enabled: bool = bool(col.get("stone_substitute", false))
	var sub_cost: int = 0
	if shortfall > 1e-9 and sub_enabled:
		var sub_mult: float = float(cfg.get("stone_substitute_mult", 3.5))
		sub_cost = int(ceil(sub_mult * shortfall - 1e-9))
	var stone_due: int = base_stone_due + sub_cost
	var can_pay: bool = (c.linh_thach >= stone_due) and (shortfall <= 1e-9 or sub_enabled)

	return {
		"full_feed": full_feed,
		"prepaid_feed_lt": prepaid,
		"base_stone_due": base_stone_due,
		"v_diet_season": v_diet,
		"diet_credit_before": cur_credit,
		"need": need,
		"rare_cap": rare_cap,
		"picks": picks,
		"matched_value": matched_value,
		"shortfall": shortfall,
		"overshoot": overshoot,
		"sub_cost": sub_cost,
		"stone_due": stone_due,
		"can_pay": can_pay,
		"skipped_rare_aged": skipped_rare_aged,
		"skipped_protected": skipped_protected,
	}


## Executes one Step 13b seasonal tick for colony [param col] on [param c] (Rules 2, 5, 8; F5; AC-SB-07, AC-SB-08, AC-SB-09, AC-SB-17).
## Honors `hatched_this_season` and `evolved_this_season` skip flags (clearing them),
## `prepaid_feed_lt` offset (`0` double-billing, `0` negative refund), atomic `breed` auto-feed,
## `breed_target` auto-switch, same-realm Hunger Shock / `+1` Swarm Backlash, and `dormant` decay / `has_active_pen` / `heirloom_locked`.
func tick_colony(c: Character, sheet: StatSheet, col: Dictionary) -> Dictionary:
	var cid: String = str(col.get("id", ""))
	var cfg: Dictionary = config()

	if bool(col.get("hatched_this_season", false)):
		col["hatched_this_season"] = false
		col["evolved_this_season"] = false
		return {
			"colony_id": cid,
			"skipped": true,
			"skip_reason": "hatched_this_season",
			"paid": true,
			"unpaid": false,
			"stone_paid": 0,
			"count": int(col.get("count", 1)),
			"mode": str(col.get("mode", "breed")),
			"crossed_evolve_min": false,
			"crossed_breed_target": false,
		}

	if bool(col.get("evolved_this_season", false)):
		col["evolved_this_season"] = false
		return {
			"colony_id": cid,
			"skipped": true,
			"skip_reason": "evolved_this_season",
			"paid": true,
			"unpaid": false,
			"stone_paid": 0,
			"count": int(col.get("count", 1)),
			"mode": str(col.get("mode", "breed")),
			"crossed_evolve_min": false,
			"crossed_breed_target": false,
		}

	var mode: String = str(col.get("mode", "maintain"))

	if mode == "dormant":
		col["prepaid_feed_lt"] = 0
		if bool(col.get("heirloom_locked", false)):
			return {
				"colony_id": cid,
				"skipped": false,
				"paid": true,
				"unpaid": false,
				"mode": "dormant",
				"heirloom_locked": true,
				"dormant_seasons": int(col.get("dormant_seasons", 0)),
				"decayed": false,
				"protected_by_pen": false,
				"stone_paid": 0,
				"count": int(col.get("count", 1)),
				"crossed_evolve_min": false,
				"crossed_breed_target": false,
			}
		var ds: int = int(col.get("dormant_seasons", 0)) + 1
		col["dormant_seasons"] = ds
		var grace: int = int(cfg.get("dormant_grace_seasons", 8))
		var pen_prot: bool = CompanionRules.dormancy_decay_protected(_gd, _db, c)
		var decayed: bool = false
		if ds > grace and not pen_prot:
			var decay_frac: float = float(cfg.get("dormant_decay_frac", 0.05))
			var old_c: int = maxi(1, int(col.get("count", 1)))
			var new_c: int = maxi(1, int(floor(float(old_c) * (1.0 - decay_frac) + 1e-9)))
			decayed = new_c < old_c
			col["count"] = new_c
			col["deploy_count"] = mini(int(col.get("deploy_count", 0)), new_c)
		return {
			"colony_id": cid,
			"skipped": false,
			"paid": true,
			"unpaid": false,
			"mode": "dormant",
			"heirloom_locked": false,
			"dormant_seasons": ds,
			"decayed": decayed,
			"protected_by_pen": pen_prot,
			"stone_paid": 0,
			"count": int(col.get("count", 1)),
			"crossed_evolve_min": false,
			"crossed_breed_target": false,
		}

	if mode == "maintain":
		var full_bill: int = maintain_feed(c, col)
		var prepaid: int = maxi(0, int(col.get("prepaid_feed_lt", 0)))
		var stone_due: int = maxi(0, full_bill - prepaid)
		if c.linh_thach < stone_due:
			return _apply_unpaid_shock(c, sheet, col)
		if stone_due > 0:
			MoneyLedger.player_pay(_db, c, "", stone_due, "craft_fuel")
		col["dormant_seasons"] = 0
		col["prepaid_feed_lt"] = 0
		return {
			"colony_id": cid,
			"skipped": false,
			"paid": true,
			"unpaid": false,
			"mode": "maintain",
			"full_bill": full_bill,
			"prepaid_applied": mini(prepaid, full_bill),
			"stone_paid": stone_due,
			"count": int(col.get("count", 1)),
			"crossed_evolve_min": false,
			"crossed_breed_target": false,
		}

	# mode == "breed"
	var plan: Dictionary = plan_auto_feed(c, col)
	if not bool(plan.can_pay):
		return _apply_unpaid_shock(c, sheet, col)

	var stone_due: int = int(plan.stone_due)
	if stone_due > 0:
		MoneyLedger.player_pay(_db, c, "", stone_due, "craft_fuel")

	var v_diet: float = float(plan.v_diet_season)
	var cur_credit: float = float(plan.diet_credit_before)
	var credit_used: float = minf(cur_credit, v_diet)
	var credit_after_use: float = cur_credit - credit_used
	var credit_cap: float = float(cfg.get("diet_credit_cap_mult", 2.0)) * v_diet
	col["diet_credit"] = minf(credit_cap, credit_after_use + float(plan.overshoot))

	for pk in Array(plan.picks):
		var iid: String = str(pk.id)
		var it: Dictionary = _db.get_record("items", iid)
		if it.is_empty():
			continue
		var left: int = int(it.get("qty", 1)) - int(pk.take)
		if left <= 0:
			_db.remove("items", iid)
		else:
			it["qty"] = left

	var prev_count: int = maxi(1, int(col.get("count", 1)))
	var gb: float = g_breed(c, sheet)
	var gain: int = maxi(1, int(floor(float(prev_count) * gb + 1e-9)))
	var new_count: int = prev_count + gain
	col["count"] = new_count
	col["dormant_seasons"] = 0
	col["prepaid_feed_lt"] = 0

	var beast_cfg: Dictionary = _gd.file("creatures_linh_thu")
	var xp_gain: float = float(cfg.get("xp_per_season_colony", 3.0))
	c.add_skill_xp(str(cfg.get("skill", "ngu_thu")), xp_gain, float(beast_cfg.get("xp_per_level", 100.0)), int(beast_cfg.get("max_level", 9)))

	var target: int = int(col.get("breed_target", 0))
	var crossed_bt: bool = target > 0 and prev_count < target and new_count >= target
	if target > 0 and new_count >= target:
		col["mode"] = "maintain"

	var t: int = int(col.get("tier", 0))
	var min_counts: Array = Array(cfg.get("evolve_min_count", [100, 250, 600, 1500]))
	var max_allowed_t: int = mini(maxi(0, _gd.realms().size() - 1), c.realm_index + 1)
	var crossed_evo: bool = false
	if t < max_allowed_t and t >= 0 and t < min_counts.size():
		var ev_min: int = int(min_counts[t])
		crossed_evo = prev_count < ev_min and new_count >= ev_min

	return {
		"colony_id": cid,
		"skipped": false,
		"paid": true,
		"unpaid": false,
		"mode": str(col.mode),
		"prev_count": prev_count,
		"count": new_count,
		"gain": gain,
		"stone_paid": stone_due,
		"sub_cost": int(plan.sub_cost),
		"v_diet_season": int(plan.v_diet_season),
		"diet_credit": float(col.diet_credit),
		"picks": Array(plan.picks),
		"skipped_rare_aged": Array(plan.skipped_rare_aged),
		"skipped_protected": Array(plan.skipped_protected),
		"xp_gained": xp_gain,
		"crossed_breed_target": crossed_bt,
		"crossed_evolve_min": crossed_evo,
	}


## Executes Step 13b seasonal ticks for all colonies on [param c] in player priority order.
func tick_all_colonies(c: Character, sheet: StatSheet) -> Array:
	var out: Array = []
	for raw_col in c.insect_colonies:
		if raw_col is Dictionary:
			out.append(tick_colony(c, sheet, raw_col as Dictionary))
	return out


func _apply_unpaid_shock(c: Character, sheet: StatSheet, col: Dictionary) -> Dictionary:
	var cfg: Dictionary = config()
	var cid: String = str(col.get("id", ""))
	var is_cross: bool = int(col.get("tier", 0)) > c.realm_index
	var cull_frac: float = float(cfg.get("unpaid_cull_cross_realm", 0.15)) if is_cross else float(cfg.get("unpaid_cull_same_realm", 0.10))
	var old_c: int = maxi(1, int(col.get("count", 1)))
	var new_c: int = maxi(1, int(floor(float(old_c) * (1.0 - cull_frac) + 1e-9)))
	col["count"] = new_c
	col["deploy_count"] = mini(int(col.get("deploy_count", 0)), new_c)
	col["prepaid_feed_lt"] = 0
	col["mode"] = "dormant"

	var tam_ma_added: float = 0.0
	if is_cross:
		var eff_sheet: StatSheet = sheet if sheet != null else StatSheet.build(c, _gd, _db, null)
		var delta_tm: float = float(cfg.get("unpaid_backlash_tam_ma", 5.0))
		tam_ma_added = CharacterRules.add_tam_ma(c, _gd, eff_sheet, delta_tm)

	return {
		"colony_id": cid,
		"skipped": false,
		"paid": false,
		"unpaid": true,
		"cross_realm": is_cross,
		"shock": "swarm_backlash" if is_cross else "hunger_shock",
		"prev_count": old_c,
		"count": new_c,
		"deploy_count": int(col["deploy_count"]),
		"mode": "dormant",
		"stone_paid": 0,
		"tam_ma_added": tam_ma_added,
		"crossed_evolve_min": false,
		"crossed_breed_target": false,
	}


# --- AC-4: Deterministic Devouring Evolution, Swarm Sovereign, & F5 Combat Metrics ----------

## Canonical keyed RNG stream string for Devouring Evolution (`ADR-0002`, Rule 10, AC-SB-08).
static func evolve_stream_key(game_seed: int, season_index: int, colony_id: String, target_t: int) -> String:
	return "%d:swarm_evolve:%d:%s:%d" % [game_seed, season_index, colony_id, target_t]


## Canonical keyed RNG stream string for Swarm Sovereign awakening (`ADR-0002`, Rule 10, AC-SB-08).
static func sovereign_stream_key(game_seed: int, season_index: int, colony_id: String, target_t: int) -> String:
	return "%d:swarm_sovereign:%d:%s:%d" % [game_seed, season_index, colony_id, target_t]


## Upfront spirit-stone fuel `evolve_fuel` for Devouring Evolution to [param target_t] (F5).
## Reads `linh_thach_max` from `events_budgets.json` via `gd.realm(target_t).id` (no hardcoded realm arrays).
func evolve_fuel(c: Character, target_t: int) -> int:
	var cfg: Dictionary = config()
	var realm_rec: Dictionary = _gd.realm(target_t)
	var realm_id: String = str(realm_rec.get("id", ""))
	var eb: Dictionary = _gd.file("events_budgets")
	var pr: Dictionary = eb.get("per_realm", {}).get(realm_id, {})
	var lt_max: float = float(pr.get("linh_thach_max", 80))
	var frac: float = float(cfg.get("evolve_fuel_frac", 0.40))
	var cut: float = CompanionRules.character_feed_cut(_gd, _db, c)
	return maxi(1, int(ceil(lt_max * frac * (1.0 - cut) - 1e-9)))


## Pre-modifier Devouring Evolution probability `p_raw,evo` (F2, clamped to `[evolve_min, evolve_max_pre]`).
func evolve_raw_chance(c: Character, colony_id: String) -> float:
	var col: Dictionary = find_colony(c, colony_id)
	var cfg: Dictionary = config()
	var ev_base: Array = Array(cfg.get("evolve_base", [0.0, 0.65, 0.55, 0.45, 0.35]))
	var target_t: int = clampi(int(col.get("tier", 0)) + 1, 0, maxi(0, ev_base.size() - 1))
	var lv: int = c.skill_level(str(cfg.get("skill", "ngu_thu")))
	var sp_el: String = str(species_def(str(col.get("species_id", ""))).get("element", ""))
	var elem_match: float = CompanionRules.elem_match_purity(_gd, c, sp_el)
	var insight_pp: float = maxf(0.0, float(col.get("evolve_insight_pp", 0.0)))

	var raw: float = float(ev_base[target_t])
	raw += float(lv) * float(cfg.get("evolve_per_skill_level", 0.04))
	raw += elem_match * float(cfg.get("evolve_elem_match_per_purity", 0.0015))
	raw += insight_pp / 100.0
	if CompanionRules.character_has_craft_beasts(_gd, c):
		raw += float(cfg.get("evolve_craft_beasts_bonus", 0.05))
	if target_t > c.realm_index:
		raw -= float(cfg.get("evolve_cross_realm_penalty", 0.15))
	return clampf(raw, float(cfg.get("evolve_min", 0.10)), float(cfg.get("evolve_max_pre", 0.90)))


## Itemized [Breakdown] of Devouring Evolution probability `evolve_chance` (F2, AC-SB-08).
func evolve_chance(c: Character, sheet: StatSheet, colony_id: String) -> Breakdown:
	var col: Dictionary = find_colony(c, colony_id)
	var cfg: Dictionary = config()
	var ev_base: Array = Array(cfg.get("evolve_base", [0.0, 0.65, 0.55, 0.45, 0.35]))
	var target_t: int = clampi(int(col.get("tier", 0)) + 1, 0, maxi(0, ev_base.size() - 1))
	var lv: int = c.skill_level(str(cfg.get("skill", "ngu_thu")))
	var sp_el: String = str(species_def(str(col.get("species_id", ""))).get("element", ""))
	var elem_match: float = CompanionRules.elem_match_purity(_gd, c, sp_el)
	var insight_pp: float = maxf(0.0, float(col.get("evolve_insight_pp", 0.0)))
	var p_min: float = float(cfg.get("evolve_min", 0.10))
	var p_max_pre: float = float(cfg.get("evolve_max_pre", 0.90))
	var p_max: float = float(cfg.get("evolve_max", 0.95))

	var b := Breakdown.new("Devouring Evolution chance")
	b.base("Target tier T%d base" % target_t, float(ev_base[target_t]))
	if lv > 0:
		b.add("Ngự thú level %d" % lv, float(lv) * float(cfg.get("evolve_per_skill_level", 0.04)))
	if elem_match > 0.0:
		b.add("Element match (%s %.1f)" % [sp_el, elem_match], elem_match * float(cfg.get("evolve_elem_match_per_purity", 0.0015)))
	if insight_pp > 0.0:
		b.add("Failure insight (+%.0f pp)" % insight_pp, insight_pp / 100.0)
	if CompanionRules.character_has_craft_beasts(_gd, c):
		b.add("craft:beasts", float(cfg.get("evolve_craft_beasts_bonus", 0.05)))
	if target_t > c.realm_index:
		b.add("Cross-realm (+1) penalty", -float(cfg.get("evolve_cross_realm_penalty", 0.15)))
	b.clamp_to(p_min, p_max_pre, "pre-modifier clamp")

	var p_raw: float = b.total
	var eff_sheet: StatSheet = sheet if sheet != null else StatSheet.build(c, _gd, _db, null)
	var s_tame: float = eff_sheet.total("taming_chance")
	var pen: int = CompanionRules.pen_eff_here(_gd, _db, c)
	var pen_pts: float = float(pen) * float(cfg.get("evolve_pen_taming_per_level", 4.0))
	var pos_pts: float = maxf(0.0, s_tame) + pen_pts
	if pos_pts > 0.0:
		var pos_after: float = 1.0 - (1.0 - p_raw) / (1.0 + pos_pts / 100.0)
		b.add("Failure divider (+%.1f)" % pos_pts, pos_after - p_raw)
	if s_tame < 0.0:
		b.add("taming_chance (%.1f)" % s_tame, s_tame / 100.0)
	b.clamp_to(p_min, p_max)
	return b


## Pure Swarm Sovereign awakening probability `p_sovereign` from explicit [param eff_khi_van] (F5, AC-SB-20).
## `clamp(sovereign_base + sovereign_per_tier * target_t + eff_khi_van * sovereign_per_khi_van, sovereign_min, sovereign_max)`.
static func sovereign_chance_from_values(gd: GameData, target_t: int, eff_khi_van: float) -> float:
	var cfg: Dictionary = gd.file("creatures_linh_trung")
	var base: float = float(cfg.get("sovereign_base", 0.10))
	var per_t: float = float(cfg.get("sovereign_per_tier", 0.05))
	var per_kv: float = float(cfg.get("sovereign_per_khi_van", 0.001))
	var lo: float = float(cfg.get("sovereign_min", 0.05))
	var hi: float = float(cfg.get("sovereign_max", 0.50))
	return clampf(base + per_t * float(target_t) + eff_khi_van * per_kv, lo, hi)


## Swarm Sovereign awakening probability `p_sovereign` for [param c] evolving to [param target_t] (F5, AC-SB-20).
func sovereign_chance(c: Character, sheet: StatSheet, target_t: int) -> float:
	var eff_sheet: StatSheet = sheet if sheet != null else StatSheet.build(c, _gd, _db, null)
	var eff_kv: float = eff_sheet.effective("khi_van", c)
	return sovereign_chance_from_values(_gd, target_t, eff_kv)


## Pure validation of [param material_selection] (`Array` of item IDs or `{id, qty}` / `{id, take}` dicts)
## for evolving [param col] to [param target_t] (Rule 8, AC-SB-08). Zero WorldDB mutations, zero RNG draws.
func validate_evolve_materials(c: Character, col: Dictionary, target_t: int, material_selection: Array) -> Dictionary:
	var cfg: Dictionary = config()
	var v_arr: Array = Array(cfg.get("v_evolve", [0, 100, 320, 1100, 3800]))
	var min_r_arr: Array = Array(cfg.get("min_rarity", [0, 2, 3, 4, 5]))
	var v_req: int = int(v_arr[clampi(target_t, 0, maxi(0, v_arr.size() - 1))])
	var min_r: int = int(min_r_arr[clampi(target_t, 0, maxi(0, min_r_arr.size() - 1))])
	var bt_herbs: Array = Market.breakthrough_main_herbs(_gd)
	var sdef: Dictionary = species_def(str(col.get("species_id", "")))
	var diet: Dictionary = sdef.get("diet", {})
	var diet_mats: Array = Array(diet.get("materials", []))
	var diet_herb_els: Array = Array(diet.get("herb_elements", []))

	var taken_by_id: Dictionary = {}
	var v_total: int = 0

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
			return {"ok": false, "reason": "invalid_kind", "message": "Only materials and herbs can be used for Devouring Evolution."}
		var unavail_r: String = CompanionRules.item_unavailable_reason(it)
		if unavail_r == "bound_item":
			return {"ok": false, "reason": "bound_item", "message": "Bound items cannot be consumed for Devouring Evolution."}
		if unavail_r == "reserved_item":
			return {"ok": false, "reason": "reserved_item", "message": "Reserved items cannot be consumed for Devouring Evolution."}
		if unavail_r != "":
			return {"ok": false, "reason": "unavailable_item", "message": "Consigned or destroyed items cannot be consumed for Devouring Evolution."}

		var stack_qty: int = maxi(1, int(it.get("qty", 1)))
		var accum: int = int(taken_by_id.get(iid, 0)) + take
		if accum > stack_qty:
			return {"ok": false, "reason": "qty_exceeds_stack", "message": "Requested quantity exceeds available stack."}
		taken_by_id[iid] = accum

		var tpl: String = str(it.get("template", ""))
		if kind == "material" and tpl == CompanionRules.FORBIDDEN_MATERIAL_ID:
			return {"ok": false, "reason": "forbidden_material", "message": "linh_thach_khoang cannot be used for Devouring Evolution."}
		if kind == "herb":
			if int(it.get("plot", -1)) >= 0:
				return {"ok": false, "reason": "planted_herb", "message": "Planted herbs cannot be consumed for Devouring Evolution."}
			if bt_herbs.has(tpl):
				return {"ok": false, "reason": "breakthrough_herb", "message": "Breakthrough main herbs cannot be consumed for Devouring Evolution."}

		var item_r: int = ItemRarity.of(_gd, it)
		if item_r < min_r:
			return {"ok": false, "reason": "low_rarity", "message": "Requires ItemRarity >= %d (got %d)." % [min_r, item_r]}

		if kind == "material":
			var mdef: Dictionary = _gd.material(tpl)
			if mdef.is_empty():
				return {"ok": false, "reason": "unknown_material", "message": "Unknown material %s." % tpl}
			if not diet_mats.has(tpl):
				return {"ok": false, "reason": "diet_mismatch", "message": "Material %s is not in this species' diet." % tpl}
			var unit_v: int = maxi(1, int(mdef.get("base_value", it.get("value", 1))))
			v_total += take * unit_v
		else:
			var hdef: Dictionary = _gd.herb(tpl)
			if hdef.is_empty():
				return {"ok": false, "reason": "unknown_herb", "message": "Unknown herb %s." % tpl}
			var el_ok: bool = false
			for he in ItemFactory.herb_elements(hdef):
				if diet_herb_els.has(str(he)):
					el_ok = true
					break
			if not el_ok:
				return {"ok": false, "reason": "diet_mismatch", "message": "Herb %s does not match this species' diet." % tpl}
			var unit_v: int = CompanionRules.herb_credit(_gd, it)
			v_total += take * unit_v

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


## Executes active 1-season deterministic **Devouring Evolution** (*Thôn Phệ Tiến Hóa*, Rule 8, AC-SB-08).
## Refuses in `0` seasons (`0` items, `0` stones, `0` RNG draws) if colony is missing, `"dormant"`,
## at `tier >= min(4, owner.realm_index + 1)`, `count < evolve_min_count[tier]`, short of `evolve_fuel`,
## or fails [method validate_evolve_materials].
## Rolls on `"%d:swarm_evolve:%d:%s:%d"` and (on success iff `not sovereign`) on `"%d:swarm_sovereign:%d:%s:%d"`.
func evolve_swarm(
	c: Character,
	sheet: StatSheet,
	colony_id: String,
	material_selection: Array,
	ctx: Dictionary = {}
) -> Dictionary:
	var col: Dictionary = find_colony(c, colony_id)
	if col.is_empty():
		return {"ok": false, "seasons_spent": 0, "reason": "not_found", "draws": 0, "message": "Colony not found."}

	if str(col.get("mode", "dormant")) == "dormant":
		return {
			"ok": false,
			"seasons_spent": 0,
			"reason": "colony_dormant",
			"draws": 0,
			"message": "Wake the colony before attempting Devouring Evolution.",
		}

	var cfg: Dictionary = config()
	var max_realm: int = maxi(0, _gd.realms().size() - 1)
	var cur_t: int = int(col.get("tier", 0))
	var max_allowed_t: int = mini(max_realm, c.realm_index + 1)
	if cur_t >= max_allowed_t:
		return {
			"ok": false,
			"seasons_spent": 0,
			"reason": "tier_cap",
			"draws": 0,
			"message": "Colony has reached its maximum tier for your realm.",
		}

	var target_t: int = cur_t + 1
	var min_counts: Array = Array(cfg.get("evolve_min_count", [100, 250, 600, 1500]))
	var min_c: int = int(min_counts[clampi(cur_t, 0, maxi(0, min_counts.size() - 1))])
	if int(col.get("count", 0)) < min_c:
		return {
			"ok": false,
			"seasons_spent": 0,
			"reason": "count_too_low",
			"min_count": min_c,
			"draws": 0,
			"message": "Requires at least %d insects for Devouring Evolution." % min_c,
		}

	var fuel: int = evolve_fuel(c, target_t)
	if c.linh_thach < fuel:
		return {
			"ok": false,
			"seasons_spent": 0,
			"reason": "insufficient_stones",
			"fuel": fuel,
			"draws": 0,
			"message": "Requires %d spirit stones for evolution fuel." % fuel,
		}

	var mat_check: Dictionary = validate_evolve_materials(c, col, target_t, material_selection)
	if not bool(mat_check.get("ok", false)):
		return {
			"ok": false,
			"seasons_spent": 0,
			"reason": str(mat_check.get("reason", "invalid_materials")),
			"v_total": int(mat_check.get("v_total", 0)),
			"v_req": int(mat_check.get("v_req", 0)),
			"draws": 0,
			"message": str(mat_check.get("message", "Invalid evolution materials.")),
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

	var cb: Breakdown = evolve_chance(c, sheet, colony_id)
	var chance: float = cb.total
	var game_seed: int = int(ctx.get("game_seed", 0))
	var season_idx: int = int(ctx.get("season_index", 0))
	var ev_key: String = evolve_stream_key(game_seed, season_idx, colony_id, target_t)
	var u_roll: float = float(ctx.roll_override) if ctx.has("roll_override") else RngUtils.keyed_rng(ev_key).randf()
	var draws: int = 1

	if u_roll < chance:
		var dev_ratio: float = float(cfg.get("devour_ratio", 0.80))
		var surv_floor: int = int(cfg.get("devour_survivor_floor", 10))
		var count_new: int = maxi(surv_floor, int(floor(float(col.count) * (1.0 - dev_ratio) + 1e-9)))
		col["tier"] = target_t
		col["count"] = count_new
		col["deploy_count"] = mini(int(col.get("deploy_count", 0)), count_new)
		col["evolve_insight_pp"] = 0.0
		col["evolved_this_season"] = true

		var xp_arr: Array = Array(cfg.get("xp_per_evolve", [0, 80, 160, 320, 600]))
		var xp_gain: float = float(xp_arr[clampi(target_t, 0, maxi(0, xp_arr.size() - 1))])
		var beast_cfg: Dictionary = _gd.file("creatures_linh_thu")
		c.add_skill_xp(str(cfg.get("skill", "ngu_thu")), xp_gain, float(beast_cfg.get("xp_per_level", 100.0)), int(beast_cfg.get("max_level", 9)))

		var sov_rolled: bool = false
		var sov_awakened: bool = false
		var sov_key: String = ""
		var sov_chance: float = 0.0
		var v_roll: float = -1.0
		if not bool(col.get("sovereign", false)):
			sov_rolled = true
			draws += 1
			sov_key = sovereign_stream_key(game_seed, season_idx, colony_id, target_t)
			sov_chance = sovereign_chance(c, sheet, target_t)
			v_roll = float(ctx.sovereign_roll_override) if ctx.has("sovereign_roll_override") else RngUtils.keyed_rng(sov_key).randf()
			if v_roll < sov_chance:
				col["sovereign"] = true
				sov_awakened = true

		return {
			"ok": true,
			"success": true,
			"seasons_spent": 1,
			"colony_id": colony_id,
			"target_tier": target_t,
			"count": count_new,
			"deploy_count": int(col["deploy_count"]),
			"fuel_paid": fuel,
			"v_total": int(mat_check.v_total),
			"chance": chance,
			"roll": u_roll,
			"stream_key": ev_key,
			"draws": draws,
			"sovereign": bool(col.get("sovereign", false)),
			"sovereign_rolled": sov_rolled,
			"sovereign_awakened": sov_awakened,
			"sovereign_chance": sov_chance,
			"sovereign_roll": v_roll,
			"sovereign_stream_key": sov_key,
			"xp_gained": xp_gain,
			"breakdown": cb,
			"message": "Devouring Evolution succeeds! Colony reaches Tier T%d (%d survivors)." % [target_t, count_new],
		}

	# Failure: 40% cull, deploy_count clamped, evolved_this_season = true, +10 pp insight capped at 30 pp.
	var fail_ratio: float = float(cfg.get("evolve_fail_cull_ratio", 0.40))
	var count_fail: int = maxi(1, int(floor(float(col.count) * (1.0 - fail_ratio) + 1e-9)))
	col["count"] = count_fail
	col["deploy_count"] = mini(int(col.get("deploy_count", 0)), count_fail)
	col["evolved_this_season"] = true
	var step_pp: float = float(cfg.get("evolve_insight_step_pp", 10.0))
	var cap_pp: float = float(cfg.get("evolve_insight_cap_pp", 30.0))
	var new_insight: float = minf(cap_pp, float(col.get("evolve_insight_pp", 0.0)) + step_pp)
	col["evolve_insight_pp"] = new_insight
	return {
		"ok": true,
		"success": false,
		"seasons_spent": 1,
		"colony_id": colony_id,
		"target_tier": target_t,
		"count": count_fail,
		"deploy_count": int(col["deploy_count"]),
		"fuel_paid": fuel,
		"v_total": int(mat_check.v_total),
		"chance": chance,
		"roll": u_roll,
		"stream_key": ev_key,
		"draws": draws,
		"sovereign": bool(col.get("sovereign", false)),
		"sovereign_rolled": false,
		"sovereign_awakened": false,
		"insight_pp": new_insight,
		"breakdown": cb,
		"message": "Devouring Evolution fails (%d survivors, +%.0f%% insight)." % [count_fail, new_insight],
	}


# --- F5 Share-Weighted Hölder-Conjugate Combat Scaling Helpers (shared with Story 006 / UI) ---

## Computes exact F5 compile-time swarm metrics (`S_N`, `z_i`, `colony_split_mult`, `payload_split_mult`,
## `c_comp_base`, `cd_swarm_base`, `payload_scale`) for an Array of deployed colony specs
## `[{id, species_id, tier, n_eff, sovereign, pack_resonance}]`.
## Reads `U` and `K.basic_cooldown` strictly from frozen `combat_engine.json` unless [param u_override]
## is explicitly supplied (e.g. for pre-A4 reference comparison tests).
static func compute_swarm_metrics(
	gd: GameData,
	owner_realm: int,
	has_cap17: bool,
	entries: Array,
	u_override: Array = []
) -> Dictionary:
	var cfg: Dictionary = gd.file("creatures_linh_trung")
	var ce: Dictionary = gd.file("combat_engine")
	var u_table: Array = u_override if not u_override.is_empty() else Array(ce.get("U", [6.31, 15.85, 39.81, 100.0, 1758.33]))
	var basic_cd: float = float(ce.get("K", {}).get("basic_cooldown", 1.0))
	var nref_arr: Array = Array(cfg.get("n_ref", [50, 120, 300, 750, 1800]))
	var min_arr: Array = Array(cfg.get("n_deploy_min", [5, 12, 30, 75, 180]))
	var c_base: float = float(cfg.get("c_swarm_base", 0.45))
	var s_exp: float = float(cfg.get("s_n_exp", 0.35))
	var cd_scale: float = float(cfg.get("swarm_cd_scale", 0.25))
	var sov_pow: float = float(cfg.get("sovereign_power_mult", 1.15))
	var pr_pay: float = float(cfg.get("pack_resonance_payload_mult", 1.10))
	var cap17_mult: float = float(gd.capability(17).get("params", {}).get("share_mult", 2.0)) if has_cap17 else 1.0
	var sp_map: Dictionary = cfg.get("species", {})

	var r_o: int = clampi(owner_realm, 0, maxi(0, u_table.size() - 1))
	var u_owner: float = maxf(1e-9, float(u_table[r_o]))

	var pre: Array = []
	var z_all: float = 0.0
	var z_pay: float = 0.0

	for raw in entries:
		if not (raw is Dictionary):
			continue
		var e: Dictionary = raw as Dictionary
		var n_eff: int = int(e.get("n_eff", 0))
		if n_eff <= 0:
			continue
		var t: int = clampi(int(e.get("tier", 0)), 0, maxi(0, mini(u_table.size(), mini(nref_arr.size(), min_arr.size())) - 1))
		var u_ratio: float = float(u_table[t]) / u_owner
		var n_ratio: float = float(n_eff) / maxf(1.0, float(nref_arr[t]))
		var s_n: float = pow(n_ratio, s_exp)
		var z_i: float = pow(u_ratio, 1.0 / s_exp) * n_ratio
		var pay_active: bool = n_eff >= int(min_arr[t])
		z_all += z_i
		if pay_active:
			z_pay += z_i
		pre.append({
			"id": str(e.get("id", "")),
			"species_id": str(e.get("species_id", "")),
			"tier": t,
			"n_eff": n_eff,
			"u_ratio": u_ratio,
			"s_n": s_n,
			"z_i": z_i,
			"payload_active": pay_active,
			"sovereign": bool(e.get("sovereign", false)),
			"pack_resonance": bool(e.get("pack_resonance", false)),
		})

	var by_id: Dictionary = {}
	var rows: Array = []
	var sum_c: float = 0.0
	var sum_pay: float = 0.0

	for p in pre:
		var cid: String = str(p.id)
		var sid: String = str(p.species_id)
		var sdef: Dictionary = sp_map.get(sid, {})
		var sp_cd_mult: float = float(sdef.get("species_cd_mult", 1.0))
		var z_i: float = float(p.z_i)
		var s_n: float = float(p.s_n)
		var u_ratio: float = float(p.u_ratio)
		var c_split: float = pow(z_i / z_all, 1.0 - s_exp) if z_all > 0.0 else 0.0
		var p_split: float = pow(z_i / z_pay, 1.0 - s_exp) if (bool(p.payload_active) and z_pay > 0.0) else 0.0
		var sov_m: float = sov_pow if bool(p.sovereign) else 1.0
		var pr_m: float = pr_pay if bool(p.pack_resonance) else 1.0
		var c_comp: float = maxf(0.0, c_base * cap17_mult * u_ratio * s_n * c_split * sov_m)
		var cd_base: float = (sp_cd_mult * basic_cd) / (1.0 + cd_scale * log(1.0 + s_n))
		var pay_scale: float = 0.0 if not bool(p.payload_active) else s_n * p_split * u_ratio * sov_m * pr_m
		var row := {
			"id": cid,
			"species_id": sid,
			"tier": int(p.tier),
			"n_eff": int(p.n_eff),
			"s_n": s_n,
			"z_i": z_i,
			"colony_split_mult": c_split,
			"payload_split_mult": p_split,
			"payload_active": bool(p.payload_active),
			"c_comp_base": c_comp,
			"cd_swarm_base": cd_base,
			"payload_scale": pay_scale,
			"sovereign": bool(p.sovereign),
			"pack_resonance": bool(p.pack_resonance),
		}
		by_id[cid] = row
		rows.append(row)
		sum_c += c_comp
		sum_pay += pay_scale

	return {
		"rows": rows,
		"by_id": by_id,
		"z_all": z_all,
		"z_pay": z_pay,
		"sum_c_comp_base": sum_c,
		"sum_payload_scale": sum_pay,
	}


## Evaluates F1 Overload Trim and F5 combat metrics together for [param c] without mutating saved `deploy_count`.
func evaluate_swarm_combat_metrics(c: Character, sheet: StatSheet, opts: Dictionary = {}) -> Dictionary:
	var trim: Dictionary = evaluate_overload_trim(c, sheet, opts)
	var entries: Array = []
	for raw_col in c.insect_colonies:
		if not (raw_col is Dictionary):
			continue
		var col: Dictionary = raw_col as Dictionary
		var cid: String = str(col.get("id", ""))
		var n_eff: int = int(trim.n_eff_by_id.get(cid, 0))
		if n_eff <= 0:
			continue
		entries.append({
			"id": cid,
			"species_id": str(col.get("species_id", "")),
			"tier": int(col.get("tier", 0)),
			"n_eff": n_eff,
			"sovereign": bool(col.get("sovereign", false)),
			"pack_resonance": bool(trim.pack_resonance_by_id.get(cid, false)),
		})
	var u_ov: Array = Array(opts.get("u_table", []))
	var metrics: Dictionary = compute_swarm_metrics(_gd, c.realm_index, c.has_capability(17), entries, u_ov)
	metrics["trim"] = trim
	return metrics


## Convenience F5 `payload_scale` calculation for a single deployed colony (`K_deployed == 1`).
static func single_colony_payload_scale(
	gd: GameData,
	tier: int,
	n_eff: int,
	owner_realm: int,
	sovereign: bool = false,
	pack_resonance: bool = false,
	u_override: Array = []
) -> float:
	var res: Dictionary = compute_swarm_metrics(gd, owner_realm, false, [{
		"id": "single",
		"species_id": "thiet_khai",
		"tier": tier,
		"n_eff": n_eff,
		"sovereign": sovereign,
		"pack_resonance": pack_resonance,
	}], u_override)
	return float(res.by_id.get("single", {}).get("payload_scale", 0.0))


## Spawns a deterministic starter Spirit Insect Colony (`tier <= min(1, owner.realm_index)`) on [param owner_rec]
## using keyed stream [param rng] (`npc-builds.md` Rule 9c & F8, `AC-NB-23`).
## Enforces 1-per-`species_id` invariant and Capability `#17` auto-bench, appends the normalized colony to
## `owner_rec["insect_colonies"]`, and persists to [param db] when non-null. Returns the created colony dict (or `{}`).
static func create_procedural_colony(
	gd: GameData,
	db: WorldDB,
	owner_rec: Dictionary,
	col_tier: int,
	rng: RandomNumberGenerator
) -> Dictionary:
	if gd == null or owner_rec.is_empty() or rng == null:
		return {}
	if gd.registry == null or not gd.registry.has_file("creatures_linh_trung"):
		return {}
	var oid: String = str(owner_rec.get("id", ""))
	if oid == "" or not bool(owner_rec.get("alive", false)) or bool(owner_rec.get("is_beast", false)):
		return {}
	var cfg: Dictionary = gd.file("creatures_linh_trung")
	var sp_map: Dictionary = cfg.get("species", {})
	if sp_map.is_empty():
		return {}
	var owner_r: int = clampi(int(owner_rec.get("realm_index", 0)), 0, maxi(0, gd.realms().size() - 1))
	var tier: int = clampi(col_tier, 0, mini(1, owner_r))

	var existing_cols: Array = Array(owner_rec.get("insect_colonies", [])).duplicate(true)
	var owned_species: Dictionary = {}
	for raw_c in existing_cols:
		if raw_c is Dictionary:
			owned_species[str((raw_c as Dictionary).get("species_id", ""))] = true

	var all_sp: Array = sp_map.keys()
	all_sp.sort()
	var avail: Array = []
	var matching: Array = []
	var owner_els: Dictionary = {}
	var olc: Variant = owner_rec.get("linh_can", null)
	if olc is Dictionary:
		for ek in Dictionary((olc as Dictionary).get("elements", {})).keys():
			owner_els[str(ek)] = true
		for vk in Dictionary((olc as Dictionary).get("variants", {})).keys():
			owner_els[str(vk)] = true
	for raw_sid in all_sp:
		var sid_k: String = str(raw_sid)
		if owned_species.has(sid_k):
			continue
		avail.append(sid_k)
		var sp_el: String = str((sp_map[sid_k] as Dictionary).get("element", ""))
		if sp_el != "" and owner_els.has(sp_el):
			matching.append(sid_k)
	if avail.is_empty():
		return {}
	var pool: Array = matching if not matching.is_empty() else avail
	var sp_id: String = str(pool[rng.randi_range(0, pool.size() - 1)])

	var start_count: int = maxi(1, int(cfg.get("hatch_start_count", 20)))
	var min_arr: Array = Array(cfg.get("n_deploy_min", [5, 12, 30, 75, 180]))
	var dep_default: int = mini(start_count, int(min_arr[clampi(tier, 0, maxi(0, min_arr.size() - 1))]))
	var owner_has_cap17: bool = false
	for raw_cap in Array(owner_rec.get("capabilities", [])):
		if int(raw_cap) == 17:
			owner_has_cap17 = true
			break
	var already_active: bool = false
	if owner_has_cap17:
		if db != null:
			for raw_bid in Array(owner_rec.get("beasts", [])):
				var brec_ex: Dictionary = db.peek_record("people", str(raw_bid))
				if not brec_ex.is_empty() and bool(brec_ex.get("alive", false)) and bool(brec_ex.get("active_in_combat", true)):
					already_active = true
					break
		if not already_active:
			for raw_c in existing_cols:
				if raw_c is Dictionary and str((raw_c as Dictionary).get("mode", "maintain")) != "dormant" and int((raw_c as Dictionary).get("deploy_count", 0)) > 0:
					already_active = true
					break

	var col: Dictionary = Character.normalize_insect_colony({
		"id": "col_%s_%s" % [oid, sp_id],
		"species_id": sp_id,
		"tier": tier,
		"count": start_count,
		"mode": "maintain",
		"deploy_count": 0 if (owner_has_cap17 and already_active) else dep_default,
		"breed_target": 0,
		"diet_credit": 0.0,
		"stone_substitute": false,
		"sovereign": false,
		"evolve_insight_pp": 0.0,
		"dormant_seasons": 0,
		"prepaid_feed_lt": 0,
		"hatched_this_season": false,
		"evolved_this_season": false,
		"heirloom_locked": false,
	}, maxi(0, gd.realms().size() - 1))
	existing_cols.append(col)
	owner_rec["insect_colonies"] = existing_cols
	if db != null:
		db.sync_purse(oid)
		db.put("people", owner_rec)
	return col
