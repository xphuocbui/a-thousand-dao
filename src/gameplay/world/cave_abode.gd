class_name CaveAbode
extends RefCounted
## Cave Abode & Home Works (design/gdd/cave-abode.md, #47): abode grades, work slots, upkeep, claiming, and NPC abodes.

const FILE := "cave_abode"
const _WorldSimBackend := preload("res://src/gameplay/world/world_sim_backend.gd")
const _MAX_GRID_CACHE: int = 16
const _EMPTY_DICT := {}

static var _EMPTY_ARR: Array = []
static var _EMPTY_BYTES := PackedByteArray()
static var _EMPTY_F64 := PackedFloat64Array()
static var _EMPTY_I32 := PackedInt32Array()
static var _ca_purses := PackedFloat64Array()
static var _ca_grades := PackedInt32Array()
static var _ca_unpaid := PackedInt32Array()
static var _ca_realms := PackedInt32Array()
static var _ca_tho := PackedFloat64Array()
static var _ca_offsets := PackedInt32Array()
static var _ca_step_params: Dictionary = {}
static var _npc_cfg_gd_id: int = 0
static var _npc_cfg_cache: Dictionary = {}
static var _npc_rng: RandomNumberGenerator = null
static var _grid_cache: Dictionary = {}


## Returns the parsed `cave_abode.json` configuration dictionary.
static func cfg(gd: GameData) -> Dictionary:
	return gd.file(FILE)


static func _budget(gd: GameData, realm: int) -> float:
	return float(gd.realm_budget(clampi(realm, 0, gd.realms().size() - 1)).get("linh_thach_max", 0))


## F1: linh thạch to raise an abode to grade [param g] (2-5) for an owner of [param realm]; 0 for grade 1.
static func grade_cost(gd: GameData, g: int, realm: int) -> int:
	return 0 if g <= 1 else int(round(_budget(gd, realm) * float(cfg(gd).grade_cost_frac.get(str(g), 0.0))))


## F2: a grade-[param g] abode's upkeep a season for an owner of [param realm] with Thổ purity [param tho].
static func grade_upkeep(gd: GameData, g: int, realm: int, tho: float) -> int:
	var fr: Array = cfg(gd).upkeep_frac
	var cut: float = clampf(tho * float(MapWorks.cfg(gd).get("tho_upkeep_cut_per_purity", 0.004)), 0.0, 0.9)
	return maxi(
		1, int(ceil(snappedf(_budget(gd, realm) * float(fr[clampi(g, 1, fr.size()) - 1]) * (1.0 - cut), 0.000001)))
	)


## F3: work slots at grade [param g].
static func slots(gd: GameData, g: int) -> int:
	var s: Array = cfg(gd).slots_by_grade
	return int(s[clampi(g, 1, s.size()) - 1])


## F3: the free level at grade [param g], g + level_margin.
static func free_level(gd: GameData, g: int) -> int:
	return g + int(cfg(gd).level_margin)


## F3's price factor for level [param level] at grade [param g]: grade_surcharge^max(0, level - free level).
static func price_mult(gd: GameData, g: int, level: int) -> float:
	return pow(float(cfg(gd).get("grade_surcharge", 2.0)), float(maxi(0, level - free_level(gd, g))))


## The free level at grade [param g] ([param work_max] is ignored since works have no highest level).
static func ceiling(gd: GameData, g: int, _work_max: int) -> int:
	return free_level(gd, g)


## Rule 2 and F4: the highest grade [param realm] can hold.
static func top_grade(gd: GameData, realm: int) -> int:
	var t: Array = cfg(gd).top_grade_by_realm
	return int(t[clampi(realm, 0, t.size() - 1)])


## Effective residence `max_grade` at [param place_or_id], applying `tinh_that` Sanctuary lift (`+1`/`+2`, capped at `5`).
static func effective_max_grade(gd: GameData, db: WorldDB, place_or_id: Variant) -> int:
	return GreatProjects.effective_max_grade(gd, db, place_or_id)


## Highest residence grade [param realm] can rent/hold at [param place_or_id]: honors both `effective_max_grade` and `grade_realm_min`.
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
	return int(
		round(_budget(gd, realm) * float(MapWorks.cfg(gd).get("abode_cost_frac", 0.05)) * float(cfg(gd).claim_frac))
	)


## F4: the grade a claimed abode comes back at, min(max(1, grade_before − 1), top_grade[claimant realm]).
static func grade_after(gd: GameData, grade_before: int, realm: int) -> int:
	return mini(maxi(1, grade_before - 1), top_grade(gd, realm))


## F5: whether an NPC at grade [param g] with [param purse] raises this season, given its roll [param u] (0-1).
static func npc_raises(gd: GameData, g: int, realm: int, purse: float, u: float) -> bool:
	return (
		g < top_grade(gd, realm)
		and purse >= float(grade_cost(gd, g + 1, realm)) * float(cfg(gd).npc_reserve_mult)
		and u < float(cfg(gd).npc_raise_p)
	)


## F5's keyed seasonal roll for [param pid] in [param season] (no draw from the tick's random stream).
static func npc_roll(seed_s: String, pid: String, season: int) -> float:
	return RngUtils.keyed_rng("abode:%s:%s:%d" % [seed_s, pid, season]).randf()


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


## Rule 9: the level a work counts at, 0 when dormant, else its full level.
static func eff_level(_gd: GameData, qi: Dictionary, pid: String, key: String, level: int, _work_max: int) -> int:
	var rec: Dictionary = home_rec(qi, pid)
	return 0 if (not rec.is_empty() and Array(rec.get("dormant", [])).has(key)) else level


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
	var dormant: Array = home_rec(qi, c.id).get("dormant", [])
	return held(qi, c).filter(func(k): return not dormant.has(k)).size()


## Rule 9: keeps build order in step with works held, sends excess latest works to dormancy, wakes earliest when free.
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


## Rule 9: swaps an active work [param id] to dormancy in exchange for dormant [param wake] (or earliest built). {ok, lines}.
static func sleep(_gd: GameData, qi: Dictionary, c: Character, id: String, wake: String = "") -> Dictionary:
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


## Rules 3 and 7: whether [param c] may raise work [param key] to [param level] at the home with [param qi]. {ok, reason}.
static func can_raise(
	gd: GameData, qi: Dictionary, c: Character, key: String, _level: int, _work_max: int
) -> Dictionary:
	var rec: Dictionary = home_rec(qi, c.id)
	if rec.is_empty():
		return {"ok": true, "reason": ""}
	var g: int = grade_of(rec)
	if not held(qi, c).has(key) and used(qi, c) >= slots(gd, g):
		return {"ok": false, "reason": "no free slot (%d of %d used at grade %d)" % [used(qi, c), slots(gd, g), g]}
	return {"ok": true, "reason": ""}


## Rule 6 and F1: starts raising [param c]'s home a grade (burn_abode); applies next season. {ok, lines}.
static func raise(gd: GameData, db: WorldDB, c: Character, qi: Dictionary) -> Dictionary:
	var rec: Dictionary = home_rec(qi, c.id)
	if rec.is_empty():
		return {"ok": false, "lines": ["You have no home here to raise."]}
	if not is_abode(rec):
		return {
			"ok": false, "lines": ["The residence's grade is fixed: rent or buy a better one, or open a cave abode."]
		}
	var g: int = grade_of(rec) + 1
	if int(rec.get("pending", 0)) > 0:
		return {"ok": false, "lines": ["The abode is already being raised to grade %d." % int(rec.pending)]}
	if g > 5 or g > top_grade(gd, c.realm_index):
		return {
			"ok": false,
			"lines":
			[
				(
					"Grade %d needs a higher realm (%s can hold grade %d)."
					% [g, gd.realm(c.realm_index).name, top_grade(gd, c.realm_index)]
				)
			]
		}
	var cost: int = grade_cost(gd, g, c.realm_index)
	if c.linh_thach < cost:
		return {
			"ok": false,
			"lines": ["Raising the abode to grade %d costs %d linh thạch; you have %d." % [g, cost, c.linh_thach]]
		}
	MoneyLedger.player_pay(db, c, "", cost, "abode")
	rec["pending"] = g
	return {"ok": true, "lines": ["You raise the abode toward grade %d (%d linh thạch, a season's work)." % [g, cost]]}


## Rules 6, 8 and 9 for [param c]'s home, once a season: pays grade upkeep, applies pending raise, reconciles dormancy.
static func season(gd: GameData, db: WorldDB, c: Character, qi: Dictionary) -> Array:
	var rec: Dictionary = home_rec(qi, c.id)
	if rec.is_empty():
		return []
	var out: Array = []
	if is_abode(rec):
		if bool(rec.get("claim_season", false)):
			rec.erase("claim_season")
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


## Rule 13: the abode stat block for [param c] at the home with [param qi].
static func lines(gd: GameData, qi: Dictionary, c: Character, l1u_arrays: float = 0.0, power_pct: float = 0.0) -> Array:
	var rec: Dictionary = home_rec(qi, c.id)
	if rec.is_empty():
		return ["This is not your home."]
	var g: int = grade_of(rec)
	var out: Array = [
		(
			"%s, grade %d: %d of %d slots used%s."
			% [
				"Cave abode" if is_abode(rec) else "Residence",
				g,
				used(qi, c),
				slots(gd, g),
				(
					(", upkeep %d linh thạch a season" % grade_upkeep(gd, g, c.realm_index, c.linh_can.purity("tho")))
					if is_abode(rec)
					else ""
				)
			]
		)
	]
	var dormant: Array = rec.get("dormant", [])
	for k in rec.get("order", []):
		var id: String = str(k).substr(2)
		var is_w: bool = str(k).begins_with("w:")
		var lv: int = (
			int(qi.get("layer1", {}).get(c.id, {}).get(id, {}).get("level", 0))
			if is_w
			else int(c.formations.get(id, 0))
		)
		var d: Dictionary = MapWorks.work(gd, id) if is_w else _formation_def(gd, id)
		var eff: int = eff_level(gd, qi, c.id, str(k), lv, int(d.get("max", d.get("max_level", lv))))
		var stat: String = str(d.get("stat", ""))
		var gain: String = "nothing"
		if eff > 0:
			if is_w and id == BeastKeeper.PEN_WORK_ID:
				var bt: Dictionary = gd.file("creatures_linh_thu")
				var lt: Dictionary = gd.file("creatures_linh_trung")
				gain = (
					"+%.0f%% beast growth, +%.0f%% insect breeding, +%.0f taming/adv/evolve, +%.0f%% feed-discount share, +1 colony slot, dormancy decay protected"
					% [
						float(bt.get("growth_per_pen_level", 0.12)) * 100.0 * float(eff),
						float(lt.get("breed_per_pen_level", 0.08)) * 100.0 * float(eff),
						float(bt.get("adv_pen_taming_per_level", 4.0)) * float(eff),
						float(bt.get("feed_cut_pen_per_level", 0.03)) * 100.0 * float(eff)
					]
				)
			elif is_w and id == Refinery.FURNACE_WORK_ID:
				var rf: Dictionary = gd.file("crafting_refining")
				gain = (
					"+%.0f refining success, +%.2f grade heat, +%.0f%% fuel-cut share"
					% [
						float(rf.get("furnace_success_per_level", 4.0)) * float(eff),
						float(rf.get("furnace_grade_heat", 0.08)) * float(eff),
						float(rf.get("furnace_fuel_cut_per_level", 0.03)) * 100.0 * float(eff)
					]
				)
			elif is_w and id == Talismans.ALTAR_WORK_ID:
				var tc: Dictionary = gd.file("crafting_talismans")
				var yk: float = maxf(1e-6, float(tc.get("altar_yield_k", 10.0)))
				gain = (
					"+%.0f talisman success, +%.0f%% ink-cut share, %.1f%% bonus yield"
					% [
						float(tc.get("altar_success_per_level", 4.0)) * float(eff),
						float(tc.get("altar_ink_cut_per_level", 0.03)) * 100.0 * float(eff),
						100.0 * float(eff) / (float(eff) + yk)
					]
				)
			elif stat != "":
				gain = gd.format_mod(
					"density_bonus" if stat == "density" else stat, float(d.get("per_level", 0.0)) * eff
				)
		var state: String = " (dormant)" if dormant.has(k) else ""
		if not dormant.has(k) and lv + 1 > free_level(gd, g):
			state += (
				" (next level at x%d: above the grade's free level %d)"
				% [int(price_mult(gd, g, lv + 1)), free_level(gd, g)]
			)
		out.append("  %-16s [%s] level %d: %s%s" % [str(d.get("name", id)), id, lv, gain, state])
	for l in MapWorks.density(gd, qi, c, 0, l1u_arrays, power_pct).lines:
		if str(l).contains("clamped"):
			out.append("  " + str(l))
	if is_abode(rec) and g < 5:
		out.append(
			(
				"  next grade %d: %d linh thạch, %d slots%s"
				% [
					g + 1,
					grade_cost(gd, g + 1, c.realm_index),
					slots(gd, g + 1),
					"" if g + 1 <= top_grade(gd, c.realm_index) else " (needs a higher realm)"
				]
			)
		)
	return out


## Old saves: the lowest grade, up to 5 and the realm's top grade, whose slots hold every work [param c] has.
static func grade_to_hold(gd: GameData, qi: Dictionary, c: Character) -> int:
	var n_keys: int = held(qi, c).size()
	var top: int = mini(5, top_grade(gd, c.realm_index))
	for g in range(1, top + 1):
		if n_keys <= slots(gd, g):
			return g
	return top


static func _formation_def(gd: GameData, id: String) -> Dictionary:
	for f in gd.file("crafting_formations").get("formations", []):
		if str(f.id) == id:
			return f
	return {}


## Rule 10: [param c] leaves the home at [param place].
static func leave(_gd: GameData, c: Character, place: Dictionary) -> void:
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
	for id in qi.get("layer1", {}).get(c.id, {}):
		qi.layer1[c.id][id]["left"] = true
	if not c.formations.is_empty():
		if not qi.has("arrays_left"):
			qi["arrays_left"] = {}
		var left: Dictionary = qi.arrays_left.get(c.id, {})
		for id in c.formations:
			left[id] = {"level": int(c.formations[id]), "unpaid": 0}
		qi.arrays_left[c.id] = left
		c.formations = {}


## Formations rule 14 and Cave Abode rule 10: arrays left behind lose a level every array_fade_seasons and vanish at 0.
static func fade_left(gd: GameData, db: WorldDB, pid: String) -> Array:
	var out: Array = []
	var every: int = int(cfg(gd).get("array_fade_seasons", 4))
	var places_tbl: Dictionary = db.table_view("places")
	for pl_id in places_tbl:
		var p: Dictionary = places_tbl[pl_id]
		var left: Dictionary = p.get("qi", {}).get("arrays_left", {}).get(pid, {})
		if left.is_empty():
			continue
		var erase_ids: Variant = null
		for id in left:
			left[id]["unpaid"] = int(left[id].get("unpaid", 0)) + 1
			if int(left[id].unpaid) >= every:
				left[id]["unpaid"] = 0
				left[id]["level"] = int(left[id].level) - 1
				if int(left[id].level) <= 0:
					if erase_ids == null:
						erase_ids = [id]
					else:
						(erase_ids as Array).append(id)
					out.append("  The %s you left at %s has faded away." % [id, p.get("name", "")])
		if erase_ids != null:
			for id in erase_ids as Array:
				left.erase(id)
	return out


## Rule 11 and F4: whether the abode at [param place] can be claimed by [param c] (Left or a Ruin).
static func claimable(place: Dictionary, c: Character) -> bool:
	var ab: Dictionary = place.get("qi", {}).get("abode", {})
	if ab.is_empty() or not str(ab.get("state", "")) in ["left", "ruin"]:
		return false
	return str(ab.get("state", "")) == "left" or str(ab.get("owner", "")) != c.id


## Rule 11 and F4: [param c] claims the Left or ruined abode at [param place]. {ok, lines}.
static func claim(gd: GameData, db: WorldDB, c: Character, place: Dictionary) -> Dictionary:
	if not claimable(place, c):
		return {"ok": false, "lines": ["There is no left or ruined abode here to claim."]}
	var fee: int = claim_fee(gd, c.realm_index)
	if c.linh_thach < fee:
		return {"ok": false, "lines": ["Claiming this abode costs %d linh thạch; you have %d." % [fee, c.linh_thach]]}
	var qi: Dictionary = place.qi
	var ab: Dictionary = qi.abode
	var old: String = str(ab.get("owner", ""))
	MoneyLedger.player_pay(db, c, "", fee, "abode")
	var was: int = grade_of(ab)
	var works: Dictionary = qi.get("layer1", {}).get(old, {})
	if not qi.has("layer1"):
		qi["layer1"] = {}
	var kept: Dictionary = works.duplicate(true)
	qi.layer1.erase(old)
	qi.layer1[c.id] = kept
	for id in qi.layer1[c.id]:
		qi.layer1[c.id][id].erase("left")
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
	var lines_out: Array = [
		"You claim the abode for %d linh thạch: grade %d (it stood at %d)." % [fee, grade_of(ab), was]
	]
	lines_out.append_array(reconcile(gd, qi, c))
	return {"ok": true, "lines": lines_out}


## Rule 10: the owner of the abode at [param place] died: it becomes a Ruin.
static func ruin(place: Dictionary) -> void:
	var ab: Dictionary = place.get("qi", {}).get("abode", {})
	if not ab.is_empty():
		ab["state"] = "ruin"
		ab["unpaid"] = 0
		ab["pending"] = 0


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
	_ca_step_params = {
		"cand_list": _EMPTY_ARR,
		"seed_s": "",
		"abs_season": 0,
		"budgets": budgets,
		"top_g": top_g,
		"up_f": up_f,
		"gc_f": gc_f,
		"fade": int(_npc_cfg_cache.fade),
		"min_g": int(_npc_cfg_cache.min_g),
		"res_mult": float(_npc_cfg_cache.res_mult),
		"raise_p": float(_npc_cfg_cache.raise_p),
		"tho_cut_k": float(_npc_cfg_cache.tho_cut_k),
		"has_money": false,
		"any_dirty": false,
		"person_slot": _EMPTY_DICT,
		"purse_dirty": _EMPTY_BYTES,
		"purse_buf": _EMPTY_F64,
		"tracked": _EMPTY_DICT,
	}
	_npc_cfg_gd_id = gid
	return _npc_cfg_cache


static func _read_npc_purse(
	db: WorldDB,
	p: Dictionary,
	pid_s: String,
	any_dirty: bool,
	pslot: Dictionary,
	pdirty: PackedByteArray,
	pdirty_n: int
) -> float:
	if any_dirty:
		var sl_v: Variant = pslot.get(pid_s)
		if sl_v != null and int(sl_v) < pdirty_n and pdirty[int(sl_v)] == 1:
			return db.sync_and_get_purse(pid_s)
	return float(p.get("linh_thach", 0.0))


## Advances NPC aggregate cave abode upkeep, upgrades, and ruin events for [param abs_season], returning net linh thạch burned.
static func npc_season(
	gd: GameData, db: WorldDB, money: MoneyLedger, seed_s: String, abs_season: int, loose_recs_opt: Variant = null
) -> float:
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
	var w_rec: Dictionary = db.peek_record("world", "w_abode_npcs")
	if w_rec.is_empty():
		w_rec = {"id": "w_abode_npcs", "tracked": {}}
		db.put("world", w_rec)
	var tracked: Dictionary = w_rec.tracked
	if not tracked.is_empty():
		var people_tbl: Dictionary = db.table_view("people")
		var stale_pids: Variant = null
		for pid in tracked:
			var dp_v: Variant = people_tbl.get(pid)
			if dp_v == null and not (pid is String):
				dp_v = people_tbl.get(str(pid))
			var drop: bool = false
			if not (dp_v is Dictionary):
				_npc_ruin(gd, db, {}, int(tracked[pid]), abs_season)
				drop = true
			else:
				var dp: Dictionary = dp_v as Dictionary
				if not bool(dp.get("alive", true)):
					_npc_ruin(gd, db, dp, int(tracked[pid]), abs_season)
					drop = true
				else:
					var dsid_v: Variant = dp.get("sect_id")
					if dsid_v is String:
						drop = not (dsid_v as String).is_empty()
					elif dsid_v != null:
						drop = not str(dsid_v).is_empty()
					if not drop:
						drop = bool(dp.get("is_player", false)) or bool(dp.get("is_beast", false))
			if drop:
				if stale_pids == null:
					stale_pids = [pid]
				else:
					(stale_pids as Array).append(pid)
		if stale_pids != null:
			for pid in stale_pids as Array:
				tracked.erase(pid)
	var any_dirty: bool = db.has_dirty_purses()
	var pslot: Dictionary = db.person_slots_view() if any_dirty else _EMPTY_DICT
	var pdirty: PackedByteArray = db.purse_dirty_view() if any_dirty else _EMPTY_BYTES
	var pdirty_n: int = pdirty.size()
	var cand_list: Array = loose_recs_opt as Array if loose_recs_opt is Array else db.living_raw()
	var has_money: bool = money != null

	if _WorldSimBackend.is_native_available():
		if loose_recs_opt is Array:
			var params_c: Dictionary = _ca_step_params
			params_c["cand_list"] = cand_list
			params_c["seed_s"] = seed_s
			params_c["abs_season"] = abs_season
			params_c["has_money"] = has_money
			params_c["any_dirty"] = any_dirty
			params_c["person_slot"] = pslot
			params_c["purse_dirty"] = pdirty
			params_c["purse_buf"] = db.purse_buf_view() if any_dirty else _EMPTY_F64
			params_c["tracked"] = tracked
			var res_c: Dictionary = _WorldSimBackend.step_cave_abode_cached(params_c)
			params_c["cand_list"] = _EMPTY_ARR
			params_c["person_slot"] = _EMPTY_DICT
			params_c["purse_dirty"] = _EMPTY_BYTES
			params_c["purse_buf"] = _EMPTY_F64
			params_c["tracked"] = _EMPTY_DICT
			if not res_c.is_empty():
				if any_dirty:
					var sd_slots: PackedInt32Array = res_c.get("synced_dirty_slots", _EMPTY_I32) as PackedInt32Array
					if not sd_slots.is_empty():
						db.clear_dirty_purse_slots(sd_slots)
				var bt_c: float = float(res_c.booked_total)
				if has_money and bt_c > 0.0:
					money.book_burned("abode", bt_c)
				return float(res_c.total)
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
			if (
				(sid_v is String and not (sid_v as String).is_empty())
				or (sid_v != null and not (sid_v is String) and str(sid_v) != "")
			):
				continue
			if filter_all and (bool(p.get("is_player", false)) or bool(p.get("is_beast", false))):
				continue
			if not filter_all and (p.get("is_player") or p.get("is_beast")):
				continue
			var pid_v: Variant = p["id"]
			var pid_s: String = pid_v if pid_v is String else str(pid_v)
			var prev_g_v: Variant = p.get("abode_grade")
			var g_v: int = int(prev_g_v) if prev_g_v != null else 1
			if prev_g_v == null:
				p["abode_grade"] = 1
			var prev_u_v: Variant = p.get("abode_unpaid")
			var u_v: int = int(prev_u_v) if prev_u_v != null else 0
			if prev_u_v == null:
				p["abode_unpaid"] = 0
			valid_recs[n_valid] = p
			valid_pids[n_valid] = pid_s
			_ca_offsets[n_valid] = char_off
			char_off += pid_s.length()
			_ca_purses[n_valid] = _read_npc_purse(db, p, pid_s, any_dirty, pslot, pdirty, pdirty_n)
			_ca_grades[n_valid] = g_v
			_ca_unpaid[n_valid] = u_v
			_ca_realms[n_valid] = int(p.get("realm_index", 0))
			_ca_tho[n_valid] = _npc_tho(p)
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
		var res: Dictionary = (
			_WorldSimBackend
			. step_cave_abode(
				{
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
			)
		)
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
				if out_purses[ci] != _ca_purses[ci]:
					p["linh_thach"] = out_purses[ci]
				if out_grades[ci] != _ca_grades[ci]:
					p["abode_grade"] = out_grades[ci]
					if out_grades[ci] < min_g and has_tracked:
						tracked.erase(valid_pids[ci])
				if out_unpaid[ci] != _ca_unpaid[ci]:
					p["abode_unpaid"] = out_unpaid[ci]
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
		var sid_v: Variant = p.get("sect_id")
		if (
			(sid_v is String and not (sid_v as String).is_empty())
			or (sid_v != null and not (sid_v is String) and str(sid_v) != "")
			or bool(p.get("is_player", false))
			or bool(p.get("is_beast", false))
		):
			continue
		var pid_v: Variant = p["id"]
		var pid_s: String = pid_v if pid_v is String else str(pid_v)
		var purse: float = _read_npc_purse(db, p, pid_s, any_dirty, pslot, pdirty, pdirty_n)
		var prev_g_v: Variant = p.get("abode_grade", null)
		var g: int = int(prev_g_v) if prev_g_v != null else 1
		var realm: int = clampi(int(p.get("realm_index", 0)), 0, n_rl - 1)
		var bud: float = budgets[realm]
		var raise_cost: float = 0.0
		if g < top_g[realm]:
			var next_cost: float = float(int(round(bud * gc_f[clampi(g + 1, 0, 5)])))
			if purse >= next_cost * res_mult:
				rng.seed = _fnv_bytes_fast(_fnv_bytes_fast(h_pref, pid_s.to_utf8_buffer()), suf_bytes)
				if rng.randf() < raise_p:
					raise_cost = next_cost
		var cut: float = clampf(_npc_tho(p) * tho_cut_k, 0.0, 0.9)
		var up: float = float(
			maxi(1, int(ceil(snappedf(bud * up_f[clampi(g - 1, 0, up_max_i)] * (1.0 - cut), 0.000001))))
		)
		var pay: float = raise_cost
		var prev_u_v: Variant = p.get("abode_unpaid", null)
		var prev_u: int = int(prev_u_v) if prev_u_v != null else 0
		var new_u: int = 0
		if purse - raise_cost >= up:
			pay += up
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


## Rule 12: tracks high-grade hermits and creates capped claimable Ruins when they die. Returns ids of Ruins made.
static func npc_ruins(gd: GameData, db: WorldDB, abs_season: int) -> Array:
	var made: Array = []
	var min_g: int = int(cfg(gd).get("ruin_min_grade", 3))
	if not db.has_record("world", "w_abode_npcs"):
		db.put("world", {"id": "w_abode_npcs", "tracked": {}})
	var tracked: Dictionary = db.peek_record("world", "w_abode_npcs").tracked
	if not tracked.is_empty():
		var people_tbl: Dictionary = db.table_view("people")
		var stale_pids: Variant = null
		for pid in tracked:
			var dp_v: Variant = people_tbl.get(pid)
			if dp_v == null and not (pid is String):
				dp_v = people_tbl.get(str(pid))
			var p: Dictionary = dp_v as Dictionary if dp_v is Dictionary else {}
			if p.is_empty() or not bool(p.get("alive", true)):
				var id: String = _npc_ruin(gd, db, p, int(tracked[pid]), abs_season)
				if id != "":
					made.append(id)
				if stale_pids == null:
					stale_pids = [pid]
				else:
					(stale_pids as Array).append(pid)
		if stale_pids != null:
			for pid in stale_pids as Array:
				tracked.erase(pid)
	for p in db.living_raw():
		if int(p.get("abode_grade", 1)) >= min_g and str(p.get("sect_id", "")) == "" and bool(p.get("alive", true)):
			tracked[str(p.id)] = int(p.abode_grade)
		elif tracked.has(str(p.id)):
			tracked.erase(str(p.id))
	return made


static func _grid_for(gd: GameData) -> ContinentGrid:
	var gd_id: int = gd.get_instance_id()
	var hit: Variant = _grid_cache.get(gd_id)
	if (
		hit is Dictionary
		and is_instance_id_valid(gd_id)
		and is_same((hit as Dictionary).get("gd"), gd)
		and (hit as Dictionary).get("grid") is ContinentGrid
	):
		return (hit as Dictionary)["grid"] as ContinentGrid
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
	var near: Dictionary = db.peek_record("places", str(p.get("location_id", p.get("home_id", ""))))
	if not near.has("tile"):
		return ""
	var tg: TravelGrid = TravelGrid.of(gd)
	if not tg.errors.is_empty():
		return ""
	var grid: ContinentGrid = _grid_for(gd)
	var c: Dictionary = cfg(gd)
	var taken := {}
	var ruins: Array = []
	var places_tbl: Dictionary = db.table_view("places")
	for pl_id in places_tbl:
		var q: Dictionary = places_tbl[pl_id]
		if q.has("tile"):
			taken[Vector2i(int(q.tile[0]), int(q.tile[1]))] = true
		if (
			str(q.get("kind", "")) == "abode"
			and bool(q.get("npc_ruin", false))
			and str(q.get("qi", {}).get("abode", {}).get("state", "")) == "ruin"
		):
			ruins.append(q)
	var at := Vector2i(-1, -1)
	var r_max: int = int(c.get("ruin_search_radius", 6))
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
		if (
			not pq.is_empty()
			and not int(grid.value("BIO%d" % (k + 1), at.x, at.y)) in [ContinentGrid.SEA_ID, ContinentGrid.LAKE_ID]
		):
			if part < 0 or float(pq.density) > float(q.density):
				part = k
				q = pq
	if part < 0:
		return ""
	var ruin_cache: Dictionary = _build_npc_ruin_cache(gd, p, grade, q, abs_season)
	var rec := {
		"name": "Phế động phủ của %s" % str(p.get("name", "?")),
		"type": "dong_phu",
		"kind": "abode",
		"region_id": str(near.get("region_id", "")),
		"density": float(q.density),
		"danger": int(q.danger),
		"market": false,
		"bounties": false,
		"links": [],
		"sect_id": "",
		"tile": [at.x, at.y],
		"qi":
		{
			"shares": q.shares,
			"variants": q.variants,
			"land_density": float(q.density),
			"part": part,
			"layer1": {},
			"abode":
			{
				"owner": str(p.get("id", "")),
				"grade": grade,
				"unpaid": 0,
				"pending": 0,
				"state": "ruin",
				"order": [],
				"dormant": []
			}
		},
		"owner_id": str(p.get("id", "")),
		"npc_ruin": true,
		"ruin_season": abs_season,
		"ruin_cache": ruin_cache,
	}
	WorldBuilder._climate(rec, grid)
	if ruins.size() >= int(c.get("ruin_cap", 40)):
		ruins.sort_custom(func(a, b): return int(a.get("ruin_season", 0)) < int(b.get("ruin_season", 0)))
		var old: Dictionary = ruins[0]
		var old_had_prod: bool = old.has("local") or old.has("herb_site") or old.has("site")
		var keep_id: String = str(old.id)
		old.clear()
		old.merge(rec)
		old["id"] = keep_id
		TalentPlace.invalidate_place_q(db, keep_id)
		if old_had_prod:
			WorldSimBackend.invalidate_geo_cache(db)
		else:
			db.bump_places_version()
		return keep_id
	var id: String = db.add("places", rec)
	var region: Dictionary = db.get_record("regions", str(rec.region_id))
	if not region.is_empty():
		region.places.append(id)
	TalentPlace.invalidate_place_q(db, id)
	if rec.has("local") or rec.has("herb_site") or rec.has("site"):
		WorldSimBackend.invalidate_geo_cache(db)
	return id


## One NPC's F5 season on its record [param p] with roll [param u]: sets abode_grade and abode_unpaid and returns stones paid.
static func npc_pay(gd: GameData, p: Dictionary, u: float, fade: int) -> float:
	var g: int = int(p.get("abode_grade", 1))
	var realm: int = int(p.get("realm_index", 0))
	var purse: float = float(p.get("linh_thach", 0.0))
	var raise_cost: float = float(grade_cost(gd, g + 1, realm)) if npc_raises(gd, g, realm, purse, u) else 0.0
	var up: float = float(grade_upkeep(gd, g, realm, _npc_tho(p)))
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


## Deterministic ancient-abode cache seeded when an NPC's cave abode falls into ruin (`_npc_ruin` — P2-1).
static func _build_npc_ruin_cache(
	gd: GameData, p: Dictionary, grade: int, q: Dictionary, abs_season: int
) -> Dictionary:
	var pid: String = str(p.get("id", "npc"))
	var pname: String = str(p.get("name", "Cổ Tu"))
	var realm_idx: int = clampi(int(p.get("realm_index", 0)), 0, 4)
	var rng := RngUtils.keyed_rng("npc_ruin_cache:%s:%d:%d" % [pid, grade, abs_season])
	var dom_el: String = "moc"
	var best_sh: float = -1.0
	var shares: Dictionary = Dictionary(q.get("shares", {}))
	for el_k in shares:
		var sh_v: float = float(shares[el_k])
		if sh_v > best_sh:
			best_sh = sh_v
			dom_el = str(el_k)
	var herb_count: int = 2 if (realm_idx >= 2 or grade >= 2) else 1
	var aged_herbs: Array = []
	var herbs_all: Array = gd.herbs() if gd != null else []
	var matching_herbs: Array = []
	for h in herbs_all:
		if h is Dictionary:
			var h_els: Array = ItemFactory.herb_elements(h as Dictionary)
			if h_els.has(dom_el):
				matching_herbs.append(str((h as Dictionary).get("id", "")))
	if matching_herbs.is_empty():
		for h in herbs_all:
			if h is Dictionary and str((h as Dictionary).get("id", "")) != "":
				matching_herbs.append(str((h as Dictionary).get("id", "")))
	matching_herbs.sort()
	for i in herb_count:
		var hid: String = (
			str(matching_herbs[rng.randi_range(0, matching_herbs.size() - 1)])
			if not matching_herbs.is_empty()
			else "linh_thao"
		)
		var base_age: float = snappedf(rng.randf_range(20.0 + float(realm_idx) * 10.0, 55.0 + float(realm_idx) * 20.0), 0.5)
		aged_herbs.append({"herb_id": hid, "base_age": base_age, "element": dom_el})
	var array_remnant: Dictionary = {}
	if grade >= 2 or realm_idx >= 1:
		var arr_id: String = "tu_linh_tran" if (rng.randf() < 0.65) else "canh_gioi_tran"
		array_remnant = {
			"array_id": arr_id,
			"level": mini(2, maxi(1, grade - 1)),
			"damaged": true,
			"restore_cost_mult": 0.5,
		}
	var relic_note: Dictionary = {}
	if realm_idx >= 2:
		relic_note = {
			"title": "Ngọc Giản Di Lưu của %s" % pname,
			"author_name": pname,
			"author_realm": realm_idx,
			"tu_vi_bonus": float(20 + realm_idx * 35),
			"has_material_relic": true,
			"text": "Ghi chép tu hành còn sót lại trong động phủ cũ của %s." % pname,
		}
	return {
		"scavenged": false,
		"scavenged_by": "",
		"original_owner_id": pid,
		"original_owner_name": pname,
		"original_realm_index": realm_idx,
		"dominant_element": dom_el,
		"aged_herbs": aged_herbs,
		"array_remnant": array_remnant,
		"relic_note": relic_note,
	}


## Scavenges an ancient `_npc_ruin` abode's `ruin_cache` (overgrown aged herbs, damaged array remnant,
## and Kết Đan+ Fallen Senior's Jade Slip / material relic) with zero MoneyLedger minting.
static func scavenge_ruin(
	gd: GameData,
	db: WorldDB,
	player: Character,
	place_id: String,
	now_season: int,
	rng: RandomNumberGenerator = null
) -> Dictionary:
	if gd == null or db == null or player == null or place_id == "":
		return {"ok": false, "reason": "missing_context", "lines": ["Missing ruin details."]}
	var pl: Dictionary = db.get_record("places", place_id)
	if pl.is_empty() or not bool(pl.get("npc_ruin", false)):
		return {"ok": false, "reason": "not_npc_ruin", "lines": ["This location is not an ancient cultivator ruin."]}
	var cache_v: Variant = pl.get("ruin_cache", null)
	if not (cache_v is Dictionary) or (cache_v as Dictionary).is_empty():
		return {"ok": false, "reason": "empty_ruin", "lines": ["Nothing of value remains in this ruin."]}
	var cache: Dictionary = (cache_v as Dictionary).duplicate(true)
	if bool(cache.get("scavenged", false)):
		return {"ok": false, "reason": "already_scavenged", "lines": ["This ancient abode has already been scavenged."]}
	var ruin_s: int = int(pl.get("ruin_season", now_season))
	var elapsed_years: float = maxf(0.0, float(now_season - ruin_s) * 0.25)
	var item_f := ItemFactory.new(gd)
	var r: RandomNumberGenerator = rng if rng != null else RngUtils.keyed_rng("scavenge_ruin:%s:%s:%d" % [place_id, player.id, now_season])
	var items_found: Array = []
	var lines: Array = []
	for raw_h in Array(cache.get("aged_herbs", [])):
		if not (raw_h is Dictionary):
			continue
		var hd: Dictionary = raw_h as Dictionary
		var hid: String = str(hd.get("herb_id", ""))
		var age_y: float = minf(300.0, float(hd.get("base_age", 25.0)) + elapsed_years)
		var herb_it: Dictionary = item_f.herb(hid, age_y) if (hid != "" and not gd.herb(hid).is_empty()) else item_f.random_herb(r, 3, [age_y, age_y])
		herb_it["owner_id"] = player.id
		herb_it["source"] = "ancient_ruin"
		var iid: String = db.add("items", herb_it)
		herb_it["id"] = iid
		items_found.append(herb_it)
		lines.append("Recovered overgrown herb: %s (%.0f years old)." % [str(herb_it.get("name", hid)), age_y])
	var tu_vi_gained: float = 0.0
	var tu_vi_res: Dictionary = {}
	var note: Dictionary = Dictionary(cache.get("relic_note", {}))
	if not note.is_empty():
		tu_vi_gained = float(note.get("tu_vi_bonus", 0.0))
		if tu_vi_gained > 0.0:
			tu_vi_res = CultivationRules.add_tu_vi(player, gd, tu_vi_gained)
		lines.append("Found %s (+%.0f tu vi)." % [str(note.get("title", "Fallen Senior's Jade Slip")), tu_vi_gained])
		if bool(note.get("has_material_relic", false)):
			var rel_r: int = clampi(int(cache.get("original_realm_index", 2)) + 1, 2, 5)
			var mat_it: Dictionary = item_f.random_material(r, rel_r, str(cache.get("dominant_element", "")))
			mat_it["owner_id"] = player.id
			mat_it["source"] = "ancient_ruin"
			var mid: String = db.add("items", mat_it)
			mat_it["id"] = mid
			items_found.append(mat_it)
			lines.append("Uncovered ancient relic material: %s." % str(mat_it.get("name", mid)))
	var arr_rem: Dictionary = Dictionary(cache.get("array_remnant", {}))
	if not arr_rem.is_empty():
		lines.append("Discovered damaged array remnant (%s, 50%% restoration cost if claimed)." % str(arr_rem.get("array_id", "array")))
	cache["scavenged"] = true
	cache["scavenged_by"] = player.id
	cache["scavenged_season"] = now_season
	pl["ruin_cache"] = cache
	db.put("places", pl)
	return {
		"ok": true,
		"place_id": place_id,
		"items_found": items_found,
		"array_remnant": arr_rem,
		"tu_vi_gained": tu_vi_gained,
		"tu_vi_result": tu_vi_res,
		"note": note,
		"lines": lines,
	}


static func _is_alarm_array_key(k: String) -> bool:
	var ks: String = k.to_lower()
	return ks.find("canh") >= 0 or ks.find("alarm") >= 0 or ks.find("ho_") >= 0 or ks.find("guard") >= 0


static func _alarm_entry_active(v: Variant) -> bool:
	if v is Dictionary:
		var vd: Dictionary = v as Dictionary
		return bool(vd.get("active", true)) and int(vd.get("level", 1)) > 0
	if typeof(v) == TYPE_BOOL:
		return bool(v)
	if typeof(v) in [TYPE_INT, TYPE_FLOAT]:
		return float(v) > 0.0
	return v != null and str(v) != ""


## Returns true if [param place_id] has an active Alarm / Protective Array installed in
## [member Character.formations] or nested `qi.layer1[pid]` (skipping dormant entries).
static func has_alarm_array(db: WorldDB, place_id: String, player: Character = null) -> bool:
	if db == null or place_id == "":
		return false
	var pl: Dictionary = db.peek_record("places", place_id)
	if pl.is_empty():
		return false
	var qi: Dictionary = Dictionary(pl.get("qi", {}))
	var l1: Dictionary = Dictionary(qi.get("layer1", {}))

	# 1. Inspect the explicit player's standing formations (when at their home) and nested layer1[player.id].
	if player != null and player.id != "":
		var prec: Dictionary = home_rec(qi, player.id)
		var pdorm: Array = Array(prec.get("dormant", []))
		if player.home_id == place_id or not prec.is_empty():
			for fk in player.formations:
				var fks: String = str(fk)
				if _is_alarm_array_key(fks) and int(player.formations[fk]) > 0 and not pdorm.has("f:%s" % fks):
					return true
		var p_l1_v: Variant = l1.get(player.id, null)
		if p_l1_v is Dictionary:
			for wk in p_l1_v as Dictionary:
				var wks: String = wk if wk is String else str(wk)
				if _is_alarm_array_key(wks) and not pdorm.has("w:%s" % wks) and _alarm_entry_active((p_l1_v as Dictionary)[wk]):
					return true

	# 2. Inspect nested `qi.layer1[owner_id][work_id]` (and flat work keys for legacy fixtures).
	for k in l1:
		var ks: String = k if k is String else str(k)
		var v: Variant = l1[k]
		if _is_alarm_array_key(ks) and _alarm_entry_active(v):
			return true
		if v is Dictionary:
			var sub: Dictionary = v as Dictionary
			var rec_k: Dictionary = home_rec(qi, ks)
			var dorm_k: Array = Array(rec_k.get("dormant", []))
			for wk in sub:
				var wks: String = wk if wk is String else str(wk)
				if _is_alarm_array_key(wks) and not dorm_k.has("w:%s" % wks) and _alarm_entry_active(sub[wk]):
					return true

	# 3. Inspect abode owner's persisted formations when no explicit Character was passed.
	var owner_id: String = str(Dictionary(qi.get("abode", {})).get("owner", pl.get("owner_id", "")))
	if owner_id != "" and (player == null or player.id != owner_id):
		var o_rec: Dictionary = db.peek_record("people", owner_id)
		var o_forms: Variant = o_rec.get("formations", null)
		if o_forms is Dictionary:
			var odorm: Array = Array(home_rec(qi, owner_id).get("dormant", []))
			for fk in o_forms as Dictionary:
				var fks: String = fk if fk is String else str(fk)
				if _is_alarm_array_key(fks) and int((o_forms as Dictionary)[fk]) > 0 and not odorm.has("f:%s" % fks):
					return true
	return false


## Convenience wrapper syncing a co-residing `dao_lu` spouse into [param abode_place_id].
static func sync_co_residing_dao_lu(
	gd: GameData, db: WorldDB, player: Character, abode_place_id: String
) -> Dictionary:
	if gd == null or db == null or player == null or abode_place_id == "":
		return {"ok": false, "reason": "missing_context"}
	var sp_id: String = Ties.dao_lu_of(db, player.id)
	if sp_id == "":
		return {"ok": false, "reason": "no_dao_lu"}
	return Ties.co_reside_dao_lu(gd, db, player, sp_id, abode_place_id)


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
