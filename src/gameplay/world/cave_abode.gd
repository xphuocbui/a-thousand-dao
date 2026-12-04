class_name CaveAbode
extends RefCounted
## Cave Abode & Home Works (design/gdd/cave-abode.md, #47): a home's grade (1-5) sets its work slots and the level
## ceiling of its works (F3); a self-built or claimed abode is raised with stones (F1) and costs upkeep each season
## (F2), and falls a grade after grade_fade_seasons unpaid seasons; a left abode can be claimed (F4); NPCs raise
## theirs from their purses (F5). Data: cave_abode.json. Stones on the abode itself are burn_abode (Formula H).
##
## Usage:
## [codeblock]
## var cost: int = CaveAbode.grade_cost(gd, 3, 2)       # F1: 3,750 at Core Formation
## var up: int = CaveAbode.grade_upkeep(gd, 5, 3, 0.0)  # F2: 400 a season at Nascent Soul
## [/codeblock]

const FILE := "cave_abode"
const _WorldSimBackend := preload("res://src/gameplay/world/world_sim_backend.gd")

static var _ca_purses := PackedFloat64Array()
static var _ca_grades := PackedInt32Array()
static var _ca_unpaid := PackedInt32Array()
static var _ca_realms := PackedInt32Array()
static var _ca_tho := PackedFloat64Array()
static var _ca_offsets := PackedInt32Array()


## Returns the parsed `cave_abode.json` configuration dictionary.
static func cfg(gd: GameData) -> Dictionary:
	return gd.file(FILE)


static func _budget(gd: GameData, realm: int) -> float:
	return float(gd.realm_budget(clampi(realm, 0, gd.realms().size() - 1)).get("linh_thach_max", 0))


## F1: linh thạch to raise an abode to grade [param g] (2-5) for an owner of [param realm]; 0 for grade 1 (only the
## opening fee).
static func grade_cost(gd: GameData, g: int, realm: int) -> int:
	if g <= 1:
		return 0
	return int(round(_budget(gd, realm) * float(cfg(gd).grade_cost_frac.get(str(g), 0.0))))


## F2: a grade-[param g] abode's upkeep a season for an owner of [param realm] with Thổ purity [param tho]:
## max(1, ceil(round(budget × upkeep_frac[g] × (1 − tho_cut), 6))), tho_cut = clamp(tho × 0.004, 0, 0.9).
static func grade_upkeep(gd: GameData, g: int, realm: int, tho: float) -> int:
	var fr: Array = cfg(gd).upkeep_frac
	var cut: float = clampf(tho * float(MapWorks.cfg(gd).get("tho_upkeep_cut_per_purity", 0.004)), 0.0, 0.9)
	var v: float = snappedf(_budget(gd, realm) * float(fr[clampi(g, 1, fr.size()) - 1]) * (1.0 - cut), 0.000001)
	return maxi(1, int(ceil(v)))


## F3: work slots at grade [param g].
static func slots(gd: GameData, g: int) -> int:
	var s: Array = cfg(gd).slots_by_grade
	return int(s[clampi(g, 1, s.size()) - 1])


## F3 (user decision 2026-11-24: a price, not a ceiling): the free level at grade [param g], g + level_margin; works have no
## highest level, and each level above the free level costs grade_surcharge more again ([method price_mult]).
static func free_level(gd: GameData, g: int) -> int:
	return g + int(cfg(gd).level_margin)


## F3's price factor for level [param level] at grade [param g]: grade_surcharge^max(0, level - free level).
static func price_mult(gd: GameData, g: int, level: int) -> float:
	return pow(float(cfg(gd).get("grade_surcharge", 2.0)), float(maxi(0, level - free_level(gd, g))))


## The free level at grade [param g] ([param work_max] is ignored since works have no highest level); kept for the
## abode view until it shows the price instead.
static func ceiling(gd: GameData, g: int, work_max: int) -> int:
	return free_level(gd, g)


## Rule 2 and F4: the highest grade [param realm] can hold.
static func top_grade(gd: GameData, realm: int) -> int:
	var t: Array = cfg(gd).top_grade_by_realm
	return int(t[clampi(realm, 0, t.size() - 1)])


## Effective residence `max_grade` at [param place_or_id], applying `tinh_that` Sanctuary lift (`+1`/`+2`, capped at `5`),
## while callers continue to enforce `grade_realm_min` (`travel-map.md` Formula M, `great-projects.md` Rule 3).
static func effective_max_grade(gd: GameData, db: WorldDB, place_or_id: Variant) -> int:
	return GreatProjects.effective_max_grade(gd, db, place_or_id)


## Highest residence grade [param realm] can rent/hold at [param place_or_id]: honors both `effective_max_grade`
## (including `tinh_that` lift, capped at 5) AND `grade_realm_min`.
static func max_allowed_grade_for_realm(gd: GameData, db: WorldDB, place_or_id: Variant, realm: int) -> int:
	var max_g: int = effective_max_grade(gd, db, place_or_id)
	var min_map: Dictionary = MapWorks.cfg(gd).get("grade_realm_min", {})
	var best: int = 0
	for gr in range(1, max_g + 1):
		if realm >= int(min_map.get(str(gr), 0)):
			best = gr
	return best


## F4: the claim fee for a claimant of [param realm], round(budget × abode_cost_frac × claim_frac).
static func claim_fee(gd: GameData, realm: int) -> int:
	return int(round(_budget(gd, realm) * float(MapWorks.cfg(gd).get("abode_cost_frac", 0.05)) * float(cfg(gd).claim_frac)))


## F4: the grade a claimed abode comes back at, min(max(1, grade_before − 1), top_grade[claimant realm]).
static func grade_after(gd: GameData, grade_before: int, realm: int) -> int:
	return mini(maxi(1, grade_before - 1), top_grade(gd, realm))


## F5: whether an NPC at grade [param g] with [param purse] raises this season, given its roll [param u] (0-1).
static func npc_raises(gd: GameData, g: int, realm: int, purse: float, u: float) -> bool:
	if g >= top_grade(gd, realm):
		return false
	return purse >= float(grade_cost(gd, g + 1, realm)) * float(cfg(gd).npc_reserve_mult) and u < float(cfg(gd).npc_raise_p)


## F5's keyed seasonal roll for [param pid] in [param season] (no draw from the tick's random stream).
static func npc_roll(seed_s: String, pid: String, season: int) -> float:
	return RngUtils.keyed_rng("abode:%s:%s:%d" % [seed_s, pid, season]).randf()


# --- The home record (rules 1-3, 9) -------------------------------------------------------------------------------
# A home record lives in its place's qi: qi.abode for a self-built or claimed abode (owner, grade, unpaid, pending,
# state, order, dormant) and qi.residences[person id] for a rented, bought, sect or starting residence (grade, and
# order and dormant once works stand there). "order" is the build order of the home's works ("w:<map work>" for a
# layer-1 work, "f:<formation>" for a standing array), "dormant" the works out of their slots (rule 9).

## [param pid]'s home record at a place with [param qi] (a reference, to write), or {} when it is not their home here.
static func home_rec(qi: Dictionary, pid: String) -> Dictionary:
	var ab: Dictionary = qi.get("abode", {})
	if not ab.is_empty() and str(ab.get("owner", "")) == pid and str(ab.get("state", "open")) in ["open", "claimed"]:
		return ab
	return qi.get("residences", {}).get(pid, {})


## Whether the record is a self-built or claimed abode (its grade can be raised and it pays grade upkeep).
static func is_abode(rec: Dictionary) -> bool:
	return rec.has("owner")


## The home's grade (1-5), or 0 with no record.
static func grade_of(rec: Dictionary) -> int:
	return int(rec.get("grade", 0))


## Rule 9: the level a work counts at, 0 when dormant, else its full level (no ceiling since 2026-11-24). With no home
## record here the level counts as stored.
static func eff_level(gd: GameData, qi: Dictionary, pid: String, key: String, level: int, work_max: int) -> int:
	var rec: Dictionary = home_rec(qi, pid)
	if rec.is_empty():
		return level
	if Array(rec.get("dormant", [])).has(key):
		return 0
	return level


## The keys of the works [param c] holds at a home with [param qi]: its layer-1 works and its standing arrays.
static func held(qi: Dictionary, c: Character) -> Array:
	var out: Array = []
	for id in qi.get("layer1", {}).get(c.id, {}):
		out.append("w:%s" % id)
	for id in c.formations:
		if int(c.formations[id]) > 0:
			out.append("f:%s" % id)
	return out


## Rule 3: the slots the active works take (each existing work takes 1).
static func used(qi: Dictionary, c: Character) -> int:
	var rec: Dictionary = home_rec(qi, c.id)
	var dormant: Array = rec.get("dormant", [])
	return held(qi, c).filter(func(k): return not dormant.has(k)).size()


## Rule 9: keeps the build order in step with the works held, sends the latest built to dormancy while the works pass
## the slots, and brings dormant ones back, earliest built first, while a slot is free. Returns the lines to show.
static func reconcile(gd: GameData, qi: Dictionary, c: Character) -> Array:
	var rec: Dictionary = home_rec(qi, c.id)
	if rec.is_empty():
		return []
	var have: Array = held(qi, c)
	var order: Array = Array(rec.get("order", [])).filter(func(k): return have.has(k))
	for k in have:
		if not order.has(k):
			order.append(k)
	rec["order"] = order
	var dormant: Array = Array(rec.get("dormant", [])).filter(func(k): return have.has(k))
	var out: Array = []
	var cap: int = slots(gd, grade_of(rec))
	var active: Array = order.filter(func(k): return not dormant.has(k))
	while active.size() > cap:
		var k: String = active.pop_back()
		dormant.append(k)
		out.append("  %s goes dormant: the home has %d slot(s)." % [k.substr(2), cap])
	for k in order:
		if dormant.has(k) and active.size() < cap:
			dormant.erase(k)
			active.append(k)
			out.append("  %s wakes: a slot is free." % k.substr(2))
	rec["dormant"] = dormant
	return out


## Rule 9, the owner's choice (user decision 2026-11-21): while works are dormant for lost slots, [param c] may send the
## active work [param id] to dormancy in exchange for the dormant [param wake] (the earliest built when ""). A swap, so
## the dormant count never changes: dormancy is never chosen to dodge upkeep. [param id] is a map work or formation id.
## {ok, lines}.
static func sleep(gd: GameData, qi: Dictionary, c: Character, id: String, wake: String = "") -> Dictionary:
	var rec: Dictionary = home_rec(qi, c.id)
	if rec.is_empty():
		return {"ok": false, "lines": ["You are not at your home."]}
	var dormant: Array = rec.get("dormant", [])
	if dormant.is_empty():
		return {"ok": false, "lines": ["No work is dormant: a work sleeps only when a lost slot forces it (rule 9)."]}
	var key: String = _key_of(qi, c, id)
	if key == "" or dormant.has(key):
		return {"ok": false, "lines": ["%s is not an active work here." % id]}
	var back: String = _key_of(qi, c, wake) if wake != "" else ""
	if wake != "" and not dormant.has(back):
		return {"ok": false, "lines": ["%s is not dormant." % wake]}
	if back == "":
		for k in rec.get("order", []):
			if dormant.has(k):
				back = str(k)
				break
	dormant.erase(back)
	dormant.append(key)
	rec["dormant"] = dormant
	return {"ok": true, "lines": ["%s goes dormant; %s wakes in its slot." % [key.substr(2), back.substr(2)]]}


static func _key_of(qi: Dictionary, c: Character, id: String) -> String:
	for k in held(qi, c):
		if str(k).substr(2) == id:
			return str(k)
	return ""


## Rules 3 and 7: whether [param c] may raise work [param key] to [param level] at the home with [param qi] (a free slot
## for a new work; no level ceiling since 2026-11-24, the grade prices the level instead). {ok, reason}.
static func can_raise(gd: GameData, qi: Dictionary, c: Character, key: String, level: int, work_max: int) -> Dictionary:
	var rec: Dictionary = home_rec(qi, c.id)
	if rec.is_empty():
		return {"ok": true, "reason": ""}
	var g: int = grade_of(rec)
	if not held(qi, c).has(key) and used(qi, c) >= slots(gd, g):
		return {"ok": false, "reason": "no free slot (%d of %d used at grade %d)" % [used(qi, c), slots(gd, g), g]}
	return {"ok": true, "reason": ""}


# --- Raising the grade and the seasonal upkeep (rules 6, 8) -------------------------------------------------------

## Rule 6 and F1: starts raising [param c]'s home a grade: only a self-built or claimed abode, only to a grade the realm
## can hold; the stones (burn_abode) are paid now and the new grade applies from the next season. {ok, lines}.
static func raise(gd: GameData, db: WorldDB, c: Character, qi: Dictionary) -> Dictionary:
	var rec: Dictionary = home_rec(qi, c.id)
	if rec.is_empty():
		return {"ok": false, "lines": ["You have no home here to raise."]}
	if not is_abode(rec):
		return {"ok": false, "lines": ["The residence's grade is fixed: rent or buy a better one, or open a cave abode."]}
	var g: int = grade_of(rec) + 1
	if int(rec.get("pending", 0)) > 0:
		return {"ok": false, "lines": ["The abode is already being raised to grade %d." % int(rec.pending)]}
	if g > 5 or g > top_grade(gd, c.realm_index):
		return {"ok": false, "lines": ["Grade %d needs a higher realm (%s can hold grade %d)." % [g, gd.realm(c.realm_index).name, top_grade(gd, c.realm_index)]]}
	var cost: int = grade_cost(gd, g, c.realm_index)
	if c.linh_thach < cost:
		return {"ok": false, "lines": ["Raising the abode to grade %d costs %d linh thạch; you have %d." % [g, cost, c.linh_thach]]}
	MoneyLedger.player_pay(db, c, "", cost, "abode")   # rule 14: burn_abode
	rec["pending"] = g
	return {"ok": true, "lines": ["You raise the abode toward grade %d (%d linh thạch, a season's work)." % [g, cost]]}


## Rules 6, 8 and 9 for [param c]'s home, once a season: a self-built or claimed abode pays its grade upkeep at the
## grade it stood at this season (burn_abode), counting consecutive unpaid seasons, and falls a grade at
## grade_fade_seasons (grade 1 never falls); a raise paid this season then takes effect; dormancy is reconciled.
## Returns the lines to show.
static func season(gd: GameData, db: WorldDB, c: Character, qi: Dictionary) -> Array:
	var rec: Dictionary = home_rec(qi, c.id)
	if rec.is_empty():
		return []
	var out: Array = []
	if is_abode(rec):
		if bool(rec.get("claim_season", false)):
			rec.erase("claim_season")   # rule 11: no grade upkeep in the claim season
		else:
			var up: int = grade_upkeep(gd, grade_of(rec), c.realm_index, c.linh_can.purity("tho"))
			if c.linh_thach >= up:
				MoneyLedger.player_pay(db, c, "", up, "abode")
				rec["unpaid"] = 0
			else:
				rec["unpaid"] = int(rec.get("unpaid", 0)) + 1
				if grade_of(rec) > 1 and int(rec.unpaid) >= int(cfg(gd).grade_fade_seasons):
					rec["grade"] = grade_of(rec) - 1
					rec["unpaid"] = 0
					out.append("  The abode's upkeep has gone unpaid: it falls to grade %d." % grade_of(rec))
		if int(rec.get("pending", 0)) > 0:
			rec["grade"] = int(rec.pending)
			rec["pending"] = 0
			out.append("  The abode reaches grade %d: %d slots." % [grade_of(rec), slots(gd, grade_of(rec))])
	out.append_array(reconcile(gd, qi, c))
	return out


## Rule 13: the abode stat block for [param c] at the home with [param qi] (grade, slots, works with level and state,
## the grade upkeep, the next grade).
static func lines(gd: GameData, qi: Dictionary, c: Character, l1u_arrays: float = 0.0, power_pct: float = 0.0) -> Array:
	var rec: Dictionary = home_rec(qi, c.id)
	if rec.is_empty():
		return ["This is not your home."]
	var g: int = grade_of(rec)
	var out: Array = ["%s, grade %d: %d of %d slots used%s." % ["Cave abode" if is_abode(rec) else "Residence", g, used(qi, c), slots(gd, g),
		(", upkeep %d linh thạch a season" % grade_upkeep(gd, g, c.realm_index, c.linh_can.purity("tho"))) if is_abode(rec) else ""]]
	var dormant: Array = rec.get("dormant", [])
	for k in rec.get("order", []):
		var id: String = str(k).substr(2)
		var is_w: bool = str(k).begins_with("w:")
		var lv: int = int(qi.get("layer1", {}).get(c.id, {}).get(id, {}).get("level", 0)) if is_w else int(c.formations.get(id, 0))
		var d: Dictionary = MapWorks.work(gd, id) if is_w else _formation_def(gd, id)
		var wmax: int = int(d.get("max", d.get("max_level", lv)))
		var eff: int = eff_level(gd, qi, c.id, str(k), lv, wmax)
		var stat: String = str(d.get("stat", ""))
		var gain: String
		if is_w and id == BeastKeeper.PEN_WORK_ID:
			if eff > 0:
				var bt: Dictionary = gd.file("creatures_linh_thu")
				var lt: Dictionary = gd.file("creatures_linh_trung")
				var b_grow: float = float(bt.get("growth_per_pen_level", 0.12)) * 100.0 * float(eff)
				var i_breed: float = float(lt.get("breed_per_pen_level", 0.08)) * 100.0 * float(eff)
				var tame_pts: float = float(bt.get("adv_pen_taming_per_level", 4.0)) * float(eff)
				var feed_pct: float = float(bt.get("feed_cut_pen_per_level", 0.03)) * 100.0 * float(eff)
				gain = "+%.0f%% beast growth, +%.0f%% insect breeding, +%.0f taming/adv/evolve, +%.0f%% feed-discount share, +1 colony slot, dormancy decay protected" % [b_grow, i_breed, tame_pts, feed_pct]
			else:
				gain = "nothing"
		elif is_w and id == Refinery.FURNACE_WORK_ID:
			if eff > 0:
				var rf: Dictionary = gd.file("crafting_refining")
				var rs_pts: float = float(rf.get("furnace_success_per_level", 4.0)) * float(eff)
				var heat_v: float = float(rf.get("furnace_grade_heat", 0.08)) * float(eff)
				var cut_pct: float = float(rf.get("furnace_fuel_cut_per_level", 0.03)) * 100.0 * float(eff)
				gain = "+%.0f refining success, +%.2f grade heat, +%.0f%% fuel-cut share" % [rs_pts, heat_v, cut_pct]
			else:
				gain = "nothing"
		elif is_w and id == Talismans.ALTAR_WORK_ID:
			if eff > 0:
				var tc: Dictionary = gd.file("crafting_talismans")
				var ts_pts: float = float(tc.get("altar_success_per_level", 4.0)) * float(eff)
				var cut_pct: float = float(tc.get("altar_ink_cut_per_level", 0.03)) * 100.0 * float(eff)
				var yk: float = maxf(1e-6, float(tc.get("altar_yield_k", 10.0)))
				var p_altar_pct: float = 100.0 * float(eff) / (float(eff) + yk)
				gain = "+%.0f talisman success, +%.0f%% ink-cut share, %.1f%% bonus yield" % [ts_pts, cut_pct, p_altar_pct]
			else:
				gain = "nothing"
		else:
			gain = gd.format_mod("density_bonus" if stat == "density" else stat, float(d.get("per_level", 0.0)) * eff) if eff > 0 and stat != "" else "nothing"
		var state: String = " (dormant)" if dormant.has(k) else ""
		if not dormant.has(k) and lv + 1 > free_level(gd, g):   # F3: the grade prices the next level
			state += " (next level at x%d: above the grade's free level %d)" % [int(price_mult(gd, g, lv + 1)), free_level(gd, g)]
		out.append("  %-16s [%s] level %d: %s%s" % [str(d.get("name", id)), id, lv, gain, state])
	for l in MapWorks.density(gd, qi, c, 0, l1u_arrays, power_pct).lines:   # rule 13: every clamp line
		if str(l).contains("clamped"):
			out.append("  " + str(l))
	if is_abode(rec) and g < 5:
		out.append("  next grade %d: %d linh thạch, %d slots%s" % [g + 1, grade_cost(gd, g + 1, c.realm_index), slots(gd, g + 1),
			"" if g + 1 <= top_grade(gd, c.realm_index) else " (needs a higher realm)"])
	return out


## Old saves (user decision 2026-11-21): the lowest grade, up to 5 and the realm's top grade, whose slots hold every
## work [param c] has at the home with [param qi] (no level ceiling since 2026-11-24). Nothing gets weaker on the first
## load.
static func grade_to_hold(gd: GameData, qi: Dictionary, c: Character) -> int:
	var keys: Array = held(qi, c)
	var top: int = mini(5, top_grade(gd, c.realm_index))
	for g in range(1, top + 1):
		var fits: bool = keys.size() <= slots(gd, g)
		if fits:
			return g
	return top


static func _formation_def(gd: GameData, id: String) -> Dictionary:
	for f in gd.file("crafting_formations").get("formations", []):
		if str(f.id) == id:
			return f
	return {}


# --- Leaving, claiming, ruin (rules 10, 11) -----------------------------------------------------------------------

## Rule 10: [param c] leaves the home at [param place] (its home moves elsewhere). A self-built or claimed abode is
## Left at its grade with its clock at 0; a residence returns to its holder. The standing arrays stay behind with the
## place (qi.arrays_left), stop counting and fade on the abode's clock; layer-1 works stay and their upkept ones fade
## (MapWorks.upkeep no longer bills them). The new home starts with no works.
static func leave(gd: GameData, c: Character, place: Dictionary) -> void:
	var qi: Dictionary = place.get("qi", {})
	if qi.is_empty():
		return
	var rec: Dictionary = home_rec(qi, c.id)
	if not rec.is_empty() and is_abode(rec):
		rec["state"] = "left"
		rec["unpaid"] = 0
		rec["pending"] = 0
		rec["dormant"] = []
	elif not rec.is_empty():
		qi.residences.erase(c.id)
	for id in qi.get("layer1", {}).get(c.id, {}):   # the works stay with the place and stop counting for the owner
		qi.layer1[c.id][id]["left"] = true
	if not c.formations.is_empty():
		if not qi.has("arrays_left"):
			qi["arrays_left"] = {}
		var left: Dictionary = qi.arrays_left.get(c.id, {})
		for id in c.formations:
			left[id] = {"level": int(c.formations[id]), "unpaid": 0}
		qi.arrays_left[c.id] = left
		c.formations = {}


## Formations rule 14 and Cave Abode rule 10: arrays left behind lose a level every array_fade_seasons and are gone at
## 0. Once a season for [param pid]. Returns lines.
static func fade_left(gd: GameData, db: WorldDB, pid: String) -> Array:
	var out: Array = []
	var every: int = int(cfg(gd).get("array_fade_seasons", 4))
	for p in db.all("places"):
		var left: Dictionary = p.get("qi", {}).get("arrays_left", {}).get(pid, {})
		for id in left.keys():
			left[id]["unpaid"] = int(left[id].get("unpaid", 0)) + 1
			if int(left[id].unpaid) >= every:
				left[id]["unpaid"] = 0
				left[id]["level"] = int(left[id].level) - 1
				if int(left[id].level) <= 0:
					left.erase(id)
					out.append("  The %s you left at %s has faded away." % [id, p.get("name", "")])
	return out


## Rule 11 and F4: whether the abode at [param place] can be claimed by [param c] (Left or a Ruin, not their own).
static func claimable(place: Dictionary, c: Character) -> bool:
	var ab: Dictionary = place.get("qi", {}).get("abode", {})
	if ab.is_empty() or not str(ab.get("state", "")) in ["left", "ruin"]:
		return false
	return str(ab.get("state", "")) == "left" or str(ab.get("owner", "")) != c.id   # rule 11: anyone, its old owner too


## Rule 11 and F4: [param c] claims the Left or ruined abode at [param place]: pays the fee (burn_abode), the abode
## comes back at grade_after, its permanent works and any upkept work that has not faded away pass to the claimant,
## arrays left there are gone, and its grade upkeep falls due from the next season. The caller leaves the old home
## first and passes the season. {ok, lines}.
static func claim(gd: GameData, db: WorldDB, c: Character, place: Dictionary) -> Dictionary:
	if not claimable(place, c):
		return {"ok": false, "lines": ["There is no left or ruined abode here to claim."]}
	var fee: int = claim_fee(gd, c.realm_index)
	if c.linh_thach < fee:
		return {"ok": false, "lines": ["Claiming this abode costs %d linh thạch; you have %d." % [fee, c.linh_thach]]}
	var qi: Dictionary = place.qi
	var ab: Dictionary = qi.abode
	var old: String = str(ab.get("owner", ""))
	MoneyLedger.player_pay(db, c, "", fee, "abode")   # rule 14: burn_abode
	var was: int = grade_of(ab)
	var works: Dictionary = qi.get("layer1", {}).get(old, {})
	if not qi.has("layer1"):
		qi["layer1"] = {}
	var kept: Dictionary = works.duplicate(true)
	qi.layer1.erase(old)
	qi.layer1[c.id] = kept
	for id in qi.layer1[c.id]:
		qi.layer1[c.id][id].erase("left")   # they count again for the claimant
	if qi.has("arrays_left"):
		qi.arrays_left.erase(old)
	ab["owner"] = c.id
	ab["grade"] = grade_after(gd, was, c.realm_index)
	ab["state"] = "claimed"
	ab["unpaid"] = 0
	ab["pending"] = 0
	ab["claim_season"] = true
	ab["order"] = []
	ab["dormant"] = []
	place["owner_id"] = c.id
	var lines: Array = ["You claim the abode for %d linh thạch: grade %d (it stood at %d)." % [fee, grade_of(ab), was]]
	lines.append_array(reconcile(gd, qi, c))
	return {"ok": true, "lines": lines}


## Rule 10: the owner of the abode at [param place] died: it becomes a Ruin (a claim target; an heir claims like
## anyone, rule 11).
static func ruin(place: Dictionary) -> void:
	var ab: Dictionary = place.get("qi", {}).get("abode", {})
	if not ab.is_empty():
		ab["state"] = "ruin"
		ab["unpaid"] = 0
		ab["pending"] = 0


# --- NPC abodes (rule 12, F5) -------------------------------------------------------------------------------------

## Rule 12 and F5, once a season for every living loose cultivator (no sect, not a beast, not the player): the grade
## (p.abode_grade, 1 when unset) may rise by the keyed roll when the purse read before the upkeep passes the gate,
## the grade upkeep of the old grade is paid from the NPC's own purse (rule 6: the old grade holds this season), and
## an NPC that cannot pay advances only its own fade clock (p.abode_unpaid, rule 8). Every payment is burned in one
## burn_abode aggregate ([param money] may be null in a world without books: the stones are still taken). Returns
## the aggregate paid.
static var _npc_cfg_gd_id: int = 0
static var _npc_cfg_cache: Dictionary = {}
static var _npc_rng: RandomNumberGenerator = null


static func _fnv_bytes_fast(h: int, bytes: PackedByteArray) -> int:
	var n: int = bytes.size()
	var i: int = 0
	while i + 4 <= n:
		h = ((h ^ bytes[i]) * 16777619) & 0xFFFFFFFF
		h = ((h ^ bytes[i + 1]) * 16777619) & 0xFFFFFFFF
		h = ((h ^ bytes[i + 2]) * 16777619) & 0xFFFFFFFF
		h = ((h ^ bytes[i + 3]) * 16777619) & 0xFFFFFFFF
		i += 4
	while i < n:
		h = ((h ^ bytes[i]) * 16777619) & 0xFFFFFFFF
		i += 1
	return h


static func _npc_season_cfg(gd: GameData) -> Dictionary:
	var gid: int = gd.get_instance_id()
	if _npc_cfg_gd_id == gid and is_instance_id_valid(_npc_cfg_gd_id) and is_same(instance_from_id(_npc_cfg_gd_id), gd):
		return _npc_cfg_cache
	var c: Dictionary = cfg(gd)
	var top_arr: Array = c.top_grade_by_realm
	var up_arr: Array = c.upkeep_frac
	var gc_frac: Dictionary = c.grade_cost_frac
	var n_rl: int = gd.realms().size()
	var budgets := PackedFloat64Array()
	var top_g := PackedInt32Array()
	budgets.resize(n_rl)
	top_g.resize(n_rl)
	for ri in n_rl:
		budgets[ri] = float(gd.realm_budget(ri).get("linh_thach_max", 0))
		top_g[ri] = int(top_arr[clampi(ri, 0, top_arr.size() - 1)])
	var up_f := PackedFloat64Array()
	up_f.resize(up_arr.size())
	for i in up_arr.size():
		up_f[i] = float(up_arr[i])
	var gc_f := PackedFloat64Array()
	gc_f.resize(6)
	for g in range(2, 6):
		gc_f[g] = float(gc_frac.get(str(g), 0.0))
	_npc_cfg_cache = {
		"fade": int(c.grade_fade_seasons),
		"min_g": int(c.get("ruin_min_grade", 3)),
		"res_mult": float(c.npc_reserve_mult),
		"raise_p": float(c.npc_raise_p),
		"tho_cut_k": float(MapWorks.cfg(gd).get("tho_upkeep_cut_per_purity", 0.004)),
		"n_rl": n_rl,
		"budgets": budgets,
		"top_g": top_g,
		"up_f": up_f,
		"up_max_i": up_f.size() - 1,
		"gc_f": gc_f,
	}
	_npc_cfg_gd_id = gid
	return _npc_cfg_cache


## Advances NPC aggregate cave abode upkeep, upgrades, and ruin events for [param abs_season], returning net linh thạch burned.
static func npc_season(gd: GameData, db: WorldDB, money: MoneyLedger, seed_s: String, abs_season: int, loose_recs_opt: Variant = null) -> float:
	var ncfg: Dictionary = _npc_season_cfg(gd)
	var fade: int = int(ncfg.fade)
	var min_g: int = int(ncfg.min_g)
	var res_mult: float = float(ncfg.res_mult)
	var raise_p: float = float(ncfg.raise_p)
	var tho_cut_k: float = float(ncfg.tho_cut_k)
	var n_rl: int = int(ncfg.n_rl)
	var budgets: PackedFloat64Array = ncfg.budgets
	var top_g: PackedInt32Array = ncfg.top_g
	var up_f: PackedFloat64Array = ncfg.up_f
	var up_max_i: int = int(ncfg.up_max_i)
	var gc_f: PackedFloat64Array = ncfg.gc_f

	var w_rec: Dictionary = db.get_record("world", "w_abode_npcs")
	if w_rec.is_empty():
		w_rec = {"id": "w_abode_npcs", "tracked": {}}
		db.put("world", w_rec)
	var tracked: Dictionary = w_rec.tracked
	# Handle dead or newly-admitted tracked hermits first (same order as npc_ruins)
	if not tracked.is_empty():
		for pid in tracked.keys():
			var dp: Dictionary = db.peek_record("people", str(pid))
			if dp.is_empty() or not bool(dp.get("alive", true)):
				_npc_ruin(gd, db, dp, int(tracked[pid]), abs_season)
				tracked.erase(pid)
			elif str(dp.get("sect_id", "")) != "" or bool(dp.get("is_player", false)) or bool(dp.get("is_beast", false)):
				tracked.erase(pid)

	var any_dirty: bool = db.has_dirty_purses()
	var pslot: Dictionary = db.person_slots_view() if any_dirty else {}
	var pdirty: PackedByteArray = db.purse_dirty_view() if any_dirty else PackedByteArray()
	var pdirty_n: int = pdirty.size()
	var cand_list: Array = loose_recs_opt as Array if loose_recs_opt is Array else db.living_raw()
	var has_money: bool = money != null

	# Native C++17 FNV-1a + PCG32 loose-NPC abode upkeep/upgrade batch fast path.
	if _WorldSimBackend.is_native_available():
		var cap_n: int = cand_list.size()
		var valid_recs: Array = []
		valid_recs.resize(cap_n)
		var valid_pids := PackedStringArray()
		valid_pids.resize(cap_n)
		_ca_purses.resize(cap_n)
		_ca_grades.resize(cap_n)
		_ca_unpaid.resize(cap_n)
		_ca_realms.resize(cap_n)
		_ca_tho.resize(cap_n)
		_ca_offsets.resize(cap_n + 1)
		var n_valid: int = 0
		var char_off: int = 0
		var filter_all: bool = loose_recs_opt == null
		for p_v in cand_list:
			var p: Dictionary = p_v as Dictionary
			if not p.get("alive", true):
				continue
			var sid_v: Variant = p.get("sect_id")
			if (sid_v is String and not (sid_v as String).is_empty()) or (sid_v != null and not (sid_v is String) and str(sid_v) != ""):
				continue
			if filter_all and (bool(p.get("is_player", false)) or bool(p.get("is_beast", false))):
				continue
			if not filter_all and (p.get("is_player") or p.get("is_beast")):
				continue
			var pid_v: Variant = p["id"]
			var pid_s: String = pid_v if pid_v is String else str(pid_v)
			var purse: float
			if any_dirty:
				var sl_v: Variant = pslot.get(pid_s)
				if sl_v != null:
					var sl: int = int(sl_v)
					if sl < pdirty_n and pdirty[sl] == 1:
						purse = db.sync_and_get_purse(pid_s)
					else:
						purse = float(p.get("linh_thach", 0.0))
				else:
					purse = float(p.get("linh_thach", 0.0))
			else:
				purse = float(p.get("linh_thach", 0.0))
			var prev_g_v: Variant = p.get("abode_grade")
			var g_v: int
			if prev_g_v != null:
				g_v = int(prev_g_v)
			else:
				g_v = 1
				p["abode_grade"] = 1
			var prev_u_v: Variant = p.get("abode_unpaid")
			var u_v: int
			if prev_u_v != null:
				u_v = int(prev_u_v)
			else:
				u_v = 0
				p["abode_unpaid"] = 0
			var tho_v: float = 0.0
			var lc_v: Variant = p.get("linh_can")
			if lc_v is Dictionary:
				var lc: Dictionary = lc_v as Dictionary
				var rd_v: Variant = lc.get("road")
				if rd_v is Dictionary:
					var rtv: Variant = (rd_v as Dictionary).get("tho")
					if rtv != null:
						tho_v = float(rtv)
				var el_v: Variant = lc.get("elements")
				if el_v is Dictionary and (el_v as Dictionary).has("tho"):
					tho_v += float((el_v as Dictionary)["tho"])
				else:
					var vr_v: Variant = lc.get("variants")
					if vr_v is Dictionary:
						var vtv: Variant = (vr_v as Dictionary).get("tho")
						if vtv != null:
							tho_v += float(vtv)
			valid_recs[n_valid] = p
			valid_pids[n_valid] = pid_s
			_ca_offsets[n_valid] = char_off
			char_off += pid_s.length()
			_ca_purses[n_valid] = purse
			_ca_grades[n_valid] = g_v
			_ca_unpaid[n_valid] = u_v
			_ca_realms[n_valid] = int(p.get("realm_index", 0))
			_ca_tho[n_valid] = tho_v
			n_valid += 1
		if n_valid == 0:
			return 0.0
		if n_valid != cap_n:
			valid_recs.resize(n_valid)
			valid_pids.resize(n_valid)
			_ca_purses.resize(n_valid)
			_ca_grades.resize(n_valid)
			_ca_unpaid.resize(n_valid)
			_ca_realms.resize(n_valid)
			_ca_tho.resize(n_valid)
			_ca_offsets.resize(n_valid + 1)
		_ca_offsets[n_valid] = char_off
		var pid_utf8: PackedByteArray = "".join(valid_pids).to_utf8_buffer()
		if pid_utf8.size() != char_off:
			var boff: int = 0
			for i in n_valid:
				_ca_offsets[i] = boff
				boff += valid_pids[i].to_utf8_buffer().size()
			_ca_offsets[n_valid] = boff
		var abode_params := {
			"seed_s": seed_s,
			"abs_season": abs_season,
			"pid_utf8": pid_utf8,
			"pid_offsets": _ca_offsets,
			"purses": _ca_purses,
			"grades": _ca_grades,
			"unpaid": _ca_unpaid,
			"realms": _ca_realms,
			"tho_purities": _ca_tho,
			"budgets": budgets,
			"top_g": top_g,
			"up_f": up_f,
			"gc_f": gc_f,
			"fade": fade,
			"min_g": min_g,
			"res_mult": res_mult,
			"raise_p": raise_p,
			"tho_cut_k": tho_cut_k,
			"has_money": has_money,
		}
		var res: Dictionary = _WorldSimBackend.step_cave_abode(abode_params)
		if not res.is_empty():
			var out_purses: PackedFloat64Array = res.purses
			var out_grades: PackedInt32Array = res.grades
			var out_unpaid: PackedInt32Array = res.unpaid
			var changed_idx: PackedInt32Array = res.changed_indices
			var tracked_idx: PackedInt32Array = res.tracked_indices
			var has_tracked: bool = not tracked.is_empty()
			for k in changed_idx.size():
				var ci: int = changed_idx[k]
				var p: Dictionary = valid_recs[ci]
				var np: float = out_purses[ci]
				if np != _ca_purses[ci]:
					p["linh_thach"] = np
				var ng: int = out_grades[ci]
				if ng != _ca_grades[ci]:
					p["abode_grade"] = ng
					if ng < min_g and has_tracked:
						tracked.erase(valid_pids[ci])
				var nu: int = out_unpaid[ci]
				if nu != _ca_unpaid[ci]:
					p["abode_unpaid"] = nu
			for k in tracked_idx.size():
				var ti: int = tracked_idx[k]
				tracked[valid_pids[ti]] = out_grades[ti]
			var booked_total_n: float = float(res.booked_total)
			if has_money and booked_total_n > 0.0:
				money.book_burned("abode", booked_total_n)
			return float(res.total)

	var total: float = 0.0
	var booked_total: float = 0.0
	if _npc_rng == null:
		_npc_rng = RandomNumberGenerator.new()
	var rng: RandomNumberGenerator = _npc_rng
	var h_pref: int = RngUtils.stable_hash("abode:%s:" % seed_s)
	var suf_bytes: PackedByteArray = (":%d" % abs_season).to_utf8_buffer()
	for p in cand_list:
		if not bool(p.get("alive", true)):
			continue
		if str(p.get("sect_id", "")) != "" or bool(p.get("is_player", false)) or bool(p.get("is_beast", false)):
			continue
		var pid_s: String = str(p.id)
		var purse: float
		if any_dirty:
			var sl_v: Variant = pslot.get(pid_s)
			if sl_v != null:
				var sl: int = int(sl_v)
				if sl < pdirty_n and pdirty[sl] == 1:
					purse = db.sync_and_get_purse(pid_s)
				else:
					purse = float(p.get("linh_thach", 0.0))
			else:
				purse = float(p.get("linh_thach", 0.0))
		else:
			purse = float(p.get("linh_thach", 0.0))
		var prev_g_v: Variant = p.get("abode_grade", null)
		var g: int = int(prev_g_v) if prev_g_v != null else 1
		var realm: int = clampi(int(p.get("realm_index", 0)), 0, n_rl - 1)
		var bud: float = budgets[realm]
		var raise_cost: float = 0.0
		if g < top_g[realm]:
			var next_cost: float = float(int(round(bud * gc_f[clampi(g + 1, 0, 5)])))
			if purse >= next_cost * res_mult:
				var h_roll: int = _fnv_bytes_fast(h_pref, pid_s.to_utf8_buffer())
				rng.seed = _fnv_bytes_fast(h_roll, suf_bytes)
				if rng.randf() < raise_p:
					raise_cost = next_cost
		var tho: float = _npc_tho(p)
		var cut: float = clampf(tho * tho_cut_k, 0.0, 0.9)
		var up_v: float = snappedf(bud * up_f[clampi(g - 1, 0, up_max_i)] * (1.0 - cut), 0.000001)
		var up: float = float(maxi(1, int(ceil(up_v))))
		var pay: float = raise_cost
		var prev_u_v: Variant = p.get("abode_unpaid", null)
		var prev_u: int = int(prev_u_v) if prev_u_v != null else 0
		var new_u: int
		if purse - raise_cost >= up:
			pay += up
			new_u = 0
		else:
			new_u = prev_u + 1
			if g > 1 and new_u >= fade:
				g -= 1
				new_u = 0
		if prev_u_v == null or prev_u != new_u:
			p["abode_unpaid"] = new_u
		if raise_cost > 0.0:
			g += 1
		if prev_g_v == null or int(prev_g_v) != g:
			p["abode_grade"] = g
		if g >= min_g:
			tracked[pid_s] = g
		elif not tracked.is_empty() and tracked.has(pid_s):
			tracked.erase(pid_s)
		if pay > 0.0:
			total += pay
			if has_money:
				var actual: float = minf(pay, purse)
				if actual > 0.0:
					p["linh_thach"] = purse - actual
					booked_total += actual
			else:
				p["linh_thach"] = purse - pay
	if has_money and booked_total > 0.0:
		money.book_burned("abode", booked_total)
	return total


## Rule 12, the dead hermit's Ruin (user decision 2026-11-21: rare and capped). The loose cultivators whose abode is
## at least ruin_min_grade are tracked in the world record w_abode_npcs; one found dead leaves a Ruin place on open
## land near where they were, at their grade, claimable by anyone (rule 11). At ruin_cap NPC Ruins the oldest one is
## reused for the new one (the places table stays bounded). Returns the ids of the Ruins made.
static func npc_ruins(gd: GameData, db: WorldDB, abs_season: int) -> Array:
	var made: Array = []
	var min_g: int = int(cfg(gd).get("ruin_min_grade", 3))
	if not db.has_record("world", "w_abode_npcs"):
		db.put("world", {"id": "w_abode_npcs", "tracked": {}})
	var tracked: Dictionary = db.get_record("world", "w_abode_npcs").tracked
	for pid in tracked.keys():
		var p: Dictionary = db.peek_record("people", str(pid))
		if p.is_empty() or not bool(p.get("alive", true)):
			var id: String = _npc_ruin(gd, db, p, int(tracked[pid]), abs_season)
			if id != "":
				made.append(id)
			tracked.erase(pid)
	for p in db.living():
		if int(p.get("abode_grade", 1)) >= min_g and str(p.get("sect_id", "")) == "" and bool(p.get("alive", true)):
			tracked[str(p.id)] = int(p.abode_grade)
		elif tracked.has(str(p.id)):
			tracked.erase(str(p.id))
	return made


const _MAX_GRID_CACHE: int = 16
static var _grid_cache: Dictionary = {}   # gd_id -> {"gd": GameData, "grid": ContinentGrid}


static func _grid_for(gd: GameData) -> ContinentGrid:
	var gd_id: int = gd.get_instance_id()
	var hit: Variant = _grid_cache.get(gd_id)
	if hit is Dictionary:
		var hd: Dictionary = hit as Dictionary
		if is_instance_id_valid(gd_id) and is_same(hd.get("gd"), gd):
			var cached_grid: Variant = hd.get("grid")
			if cached_grid is ContinentGrid:
				return cached_grid as ContinentGrid
	if _grid_cache.size() >= _MAX_GRID_CACHE:
		var dead: Array = []
		for k in _grid_cache:
			if not is_instance_id_valid(int(k)):
				dead.append(k)
		for k in dead:
			_grid_cache.erase(k)
		if _grid_cache.size() >= _MAX_GRID_CACHE:
			_grid_cache.clear()
	var g := ContinentGrid.from_continent(gd)
	_grid_cache[gd_id] = {"gd": gd, "grid": g}
	return g


static func _npc_ruin(gd: GameData, db: WorldDB, p: Dictionary, grade: int, abs_season: int) -> String:
	var near: Dictionary = db.get_record("places", str(p.get("location_id", p.get("home_id", ""))))
	if not near.has("tile"):
		return ""
	var tg: TravelGrid = TravelGrid.of(gd)
	if not tg.errors.is_empty():
		return ""
	var grid: ContinentGrid = _grid_for(gd)
	var taken := {}
	for q in db.all("places"):
		if q.has("tile"):
			taken[Vector2i(int(q.tile[0]), int(q.tile[1]))] = true
	var at := Vector2i(-1, -1)
	var r_max: int = int(cfg(gd).get("ruin_search_radius", 6))
	for r in range(1, r_max + 1):
		for dx in range(-r, r + 1):
			for dy in [-r, r] if absi(dx) != r else range(-r, r + 1):
				var t := Vector2i(int(near.tile[0]) + dx, int(near.tile[1]) + int(dy))
				if at.x < 0 and tg.passable(t) and not taken.has(t):
					at = t
		if at.x >= 0:
			break
	if at.x < 0:
		return ""
	var part: int = -1
	var q: Dictionary = {}
	for k in 3:
		var pq: Dictionary = grid.part_qi(at.x, at.y, k)
		if not pq.is_empty() and not int(grid.value("BIO%d" % (k + 1), at.x, at.y)) in [ContinentGrid.SEA_ID, ContinentGrid.LAKE_ID]:
			if part < 0 or float(pq.density) > float(q.density):
				part = k
				q = pq
	if part < 0:
		return ""
	var ruins: Array = db.find("places", func(x): return str(x.get("kind", "")) == "abode" and bool(x.get("npc_ruin", false)) and str(x.get("qi", {}).get("abode", {}).get("state", "")) == "ruin")
	var rec := {"name": "Phế động phủ của %s" % str(p.get("name", "?")), "type": "dong_phu", "kind": "abode", "region_id": str(near.get("region_id", "")),
		"density": float(q.density), "danger": int(q.danger), "market": false, "bounties": false, "links": [], "sect_id": "",
		"tile": [at.x, at.y], "qi": {"shares": q.shares, "variants": q.variants, "land_density": float(q.density), "part": part, "layer1": {},
			"abode": {"owner": str(p.get("id", "")), "grade": grade, "unpaid": 0, "pending": 0, "state": "ruin", "order": [], "dormant": []}},
		"owner_id": str(p.get("id", "")), "npc_ruin": true, "ruin_season": abs_season}
	WorldBuilder._climate(rec, grid)
	if ruins.size() >= int(cfg(gd).get("ruin_cap", 40)):
		ruins.sort_custom(func(a, b): return int(a.get("ruin_season", 0)) < int(b.get("ruin_season", 0)))
		var old: Dictionary = ruins[0]   # reused: the oldest Ruin has decayed past finding
		var keep_id: String = str(old.id)
		old.clear()
		old.merge(rec)
		old["id"] = keep_id
		TalentPlace.invalidate_place_q(db, keep_id)
		WorldSimBackend.invalidate_geo_cache(db)
		return keep_id
	var id: String = db.add("places", rec)
	var region: Dictionary = db.get_record("regions", str(rec.region_id))
	if not region.is_empty():
		region.places.append(id)
	TalentPlace.invalidate_place_q(db, id)
	WorldSimBackend.invalidate_geo_cache(db)
	return id


## One NPC's F5 season on its record [param p] with roll [param u]: sets abode_grade and abode_unpaid and returns the
## stones it pays (the raise plus the old grade's upkeep, or 0 when it cannot pay the upkeep). The purse is not
## touched here (the caller burns the sum).
static func npc_pay(gd: GameData, p: Dictionary, u: float, fade: int) -> float:
	var g: int = int(p.get("abode_grade", 1))
	var realm: int = int(p.get("realm_index", 0))
	var purse: float = float(p.get("linh_thach", 0.0))
	var raise_cost: float = 0.0
	if npc_raises(gd, g, realm, purse, u):
		raise_cost = float(grade_cost(gd, g + 1, realm))
	var tho: float = _npc_tho(p)
	var up: float = float(grade_upkeep(gd, g, realm, tho))
	var pay: float = raise_cost
	if purse - raise_cost >= up:
		pay += up
		p["abode_unpaid"] = 0
	else:
		p["abode_unpaid"] = int(p.get("abode_unpaid", 0)) + 1
		if g > 1 and int(p.abode_unpaid) >= fade:
			g -= 1
			p["abode_unpaid"] = 0
	if raise_cost > 0.0:
		g += 1
	p["abode_grade"] = g
	return pay


## Thổ purity on an NPC record's linh căn (LinhCan.purity without building the object).
static func _npc_tho(p: Dictionary) -> float:
	var lc_v: Variant = p.get("linh_can", null)
	if not (lc_v is Dictionary):
		return 0.0
	var lc: Dictionary = lc_v as Dictionary
	var rd_v: Variant = lc.get("road", null)
	var r: float = float((rd_v as Dictionary).get("tho", 0.0)) if rd_v is Dictionary else 0.0
	var el_v: Variant = lc.get("elements", null)
	if el_v is Dictionary and (el_v as Dictionary).has("tho"):
		return float((el_v as Dictionary)["tho"]) + r
	var vr_v: Variant = lc.get("variants", null)
	return (float((vr_v as Dictionary).get("tho", 0.0)) if vr_v is Dictionary else 0.0) + r
