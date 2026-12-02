class_name SectEconomy
extends RefCounted

## The sects' development and money (design/gdd/sects.md rules 4, 8-10; Formulas F1, F2, F4, F17, F19; Regional
## Economy & Trade Formula H's treasury rule): four tracks whose levels come from what was invested in them, upkeep
## each season (its goods share met in kind, its cash share burned), tribute from vassal to lord, the track the
## season's investment goes to, and the members a seat takes in. Values are sects_members.json's [code]economy[/code]
## block; money moves through [MoneyLedger].
##
## A sect record keeps [code]invested[/code] (C_own per track, F1) and [code]levels[/code] (the level the investment
## buys, floor of F1's inverse); a great sect's effective level counts half its vassals' investment
## ([method effective_level]).
##
## Usage:
## [codeblock]
## SectEconomy.seed_investment(gd, db)               # once, at world generation
## SectEconomy.season(gd, db, money)                 # each season, before WorldMoney's treasury rule
## [/codeblock]

const TRACKS := ["holdings", "institutions", "military", "trade"]


static func _cfg(gd: GameData) -> Dictionary:
	return gd.file("sects_members").get("economy", {})


## F1: the cost of level [param level] of [param track].
static func level_cost(gd: GameData, track: String, level: int) -> float:
	var c: Dictionary = _cfg(gd)
	return float(c.c0[track]) * pow(float(c.g), level - 1)


## F1: the total invested to reach [param level].
static func total_cost(gd: GameData, track: String, level: float) -> float:
	var c: Dictionary = _cfg(gd)
	var g: float = float(c.g)
	return float(c.c0[track]) * (pow(g, level) - 1.0) / (g - 1.0)


## F1's inverse: the (real) level [param invested] buys; floor it for the sect's own level.
static func level_of(gd: GameData, track: String, invested: float) -> float:
	var c: Dictionary = _cfg(gd)
	var g: float = float(c.g)
	return log(1.0 + (g - 1.0) * maxf(0.0, invested) / float(c.c0[track])) / log(g)


## F1: a great sect's effective level, its own investment plus w_v of its vassals'.
static func effective_level(gd: GameData, db: WorldDB, sect: Dictionary, track: String) -> float:
	var own: float = float(sect.get("invested", {}).get(track, 0.0))
	var sid: String = str(sect.id)
	var vass: float = 0.0
	for s in db.all("sects"):
		if str(s.get("lord_id", "")) == sid and str(s.get("status", "")) == "active":
			vass += float(s.get("invested", {}).get(track, 0.0))
	return level_of(gd, track, own + float(_cfg(gd).w_v) * vass)


## F1/F2 batch helper: computes free_level = ceil(effective_level / 2) for all 4 tracks in ONE scan.
static func free_levels_all(gd: GameData, db: WorldDB, sect: Dictionary) -> Dictionary:
	var inv: Dictionary = sect.get("invested", {})
	var lvs: Dictionary = sect.get("levels", {})
	if str(sect.get("kind", "")) != "great":
		return {
			"holdings": int(ceil(float(lvs.get("holdings", 0)) * 0.5 - 1e-9)),
			"institutions": int(ceil(float(lvs.get("institutions", 0)) * 0.5 - 1e-9)),
			"military": int(ceil(float(lvs.get("military", 0)) * 0.5 - 1e-9)),
			"trade": int(ceil(float(lvs.get("trade", 0)) * 0.5 - 1e-9)),
		}
	var c: Dictionary = _cfg(gd)
	var g: float = float(c.g)
	var gm1: float = g - 1.0
	var inv_lg: float = 1.0 / log(g)
	var c0: Dictionary = c.c0
	var wv: float = float(c.w_v)
	var sid: String = str(sect.id)
	var vh: float = 0.0; var vi: float = 0.0; var vm: float = 0.0; var vt: float = 0.0
	for s in db.all("sects"):
		if str(s.get("lord_id", "")) == sid and str(s.get("status", "")) == "active":
			var sinv: Dictionary = s.get("invested", {})
			vh += float(sinv.get("holdings", 0.0))
			vi += float(sinv.get("institutions", 0.0))
			vm += float(sinv.get("military", 0.0))
			vt += float(sinv.get("trade", 0.0))
	var th: float = log(1.0 + gm1 * maxf(0.0, float(inv.get("holdings", 0.0)) + wv * vh) / float(c0["holdings"])) * inv_lg
	var ti: float = log(1.0 + gm1 * maxf(0.0, float(inv.get("institutions", 0.0)) + wv * vi) / float(c0["institutions"])) * inv_lg
	var tm: float = log(1.0 + gm1 * maxf(0.0, float(inv.get("military", 0.0)) + wv * vm) / float(c0["military"])) * inv_lg
	var tt: float = log(1.0 + gm1 * maxf(0.0, float(inv.get("trade", 0.0)) + wv * vt) / float(c0["trade"])) * inv_lg
	return {
		"holdings": int(ceil(th * 0.5 - 1e-9)),
		"institutions": int(ceil(ti * 0.5 - 1e-9)),
		"military": int(ceil(tm * 0.5 - 1e-9)),
		"trade": int(ceil(tt * 0.5 - 1e-9)),
	}


## F1/F2 world-wide batch helper: computes `free_levels_all` for EVERY active sect in ONE O(S) pass
## (eliminating the O(G x S) per-great-sect vassal scan inside WorldMoney._treasury_rule -> SectWorks.build_best).
static func free_levels_by_sect(gd: GameData, db: WorldDB) -> Dictionary:
	var all_sects: Array = db.all("sects")
	var vass_by_lord: Dictionary = {}   # lord_id -> [vh, vi, vm, vt]
	for s: Dictionary in all_sects:
		if str(s.get("status", "")) != "active":
			continue
		var lid: String = str(s.get("lord_id", ""))
		if lid == "":
			continue
		var sinv: Dictionary = s.get("invested", {})
		var acc_v: Variant = vass_by_lord.get(lid)
		if acc_v == null:
			vass_by_lord[lid] = [
				float(sinv.get("holdings", 0.0)),
				float(sinv.get("institutions", 0.0)),
				float(sinv.get("military", 0.0)),
				float(sinv.get("trade", 0.0)),
			]
		else:
			var acc: Array = acc_v as Array
			acc[0] = float(acc[0]) + float(sinv.get("holdings", 0.0))
			acc[1] = float(acc[1]) + float(sinv.get("institutions", 0.0))
			acc[2] = float(acc[2]) + float(sinv.get("military", 0.0))
			acc[3] = float(acc[3]) + float(sinv.get("trade", 0.0))
	var c: Dictionary = _cfg(gd)
	var g: float = float(c.g)
	var gm1: float = g - 1.0
	var inv_lg: float = 1.0 / log(g)
	var c0: Dictionary = c.c0
	var c0_h: float = float(c0["holdings"])
	var c0_i: float = float(c0["institutions"])
	var c0_m: float = float(c0["military"])
	var c0_t: float = float(c0["trade"])
	var wv: float = float(c.w_v)
	var out: Dictionary = {}
	for s: Dictionary in all_sects:
		if str(s.get("status", "")) != "active":
			continue
		var sid: String = str(s.id)
		if str(s.get("kind", "")) != "great":
			var lvs: Dictionary = s.get("levels", {})
			out[sid] = {
				"holdings": int(ceil(float(lvs.get("holdings", 0)) * 0.5 - 1e-9)),
				"institutions": int(ceil(float(lvs.get("institutions", 0)) * 0.5 - 1e-9)),
				"military": int(ceil(float(lvs.get("military", 0)) * 0.5 - 1e-9)),
				"trade": int(ceil(float(lvs.get("trade", 0)) * 0.5 - 1e-9)),
			}
		else:
			var inv: Dictionary = s.get("invested", {})
			var vh: float = 0.0; var vi: float = 0.0; var vm: float = 0.0; var vt: float = 0.0
			var va_v: Variant = vass_by_lord.get(sid)
			if va_v is Array:
				var va: Array = va_v as Array
				vh = float(va[0]); vi = float(va[1]); vm = float(va[2]); vt = float(va[3])
			var th: float = log(1.0 + gm1 * maxf(0.0, float(inv.get("holdings", 0.0)) + wv * vh) / c0_h) * inv_lg
			var ti: float = log(1.0 + gm1 * maxf(0.0, float(inv.get("institutions", 0.0)) + wv * vi) / c0_i) * inv_lg
			var tm: float = log(1.0 + gm1 * maxf(0.0, float(inv.get("military", 0.0)) + wv * vm) / c0_m) * inv_lg
			var tt: float = log(1.0 + gm1 * maxf(0.0, float(inv.get("trade", 0.0)) + wv * vt) / c0_t) * inv_lg
			out[sid] = {
				"holdings": int(ceil(th * 0.5 - 1e-9)),
				"institutions": int(ceil(ti * 0.5 - 1e-9)),
				"military": int(ceil(tm * 0.5 - 1e-9)),
				"trade": int(ceil(tt * 0.5 - 1e-9)),
			}
	return out


## The active vassals of a great sect (minor sects whose lord it is).
static func vassals(db: WorldDB, sect: Dictionary) -> Array:
	var sid: String = str(sect.id)
	var out: Array = []
	for s in db.all("sects"):
		if str(s.get("lord_id", "")) == sid and str(s.get("status", "")) == "active":
			out.append(s)
	return out


## F1: a season's upkeep of every track, u · C.
static func upkeep(gd: GameData, sect: Dictionary) -> float:
	var u: float = float(_cfg(gd).u)
	var t: float = 0.0
	for tr in TRACKS:
		t += u * float(sect.get("invested", {}).get(tr, 0.0))
	return t


## Once at world generation: each sect's investment is what its authored levels cost (F1), so the levels are its own.
static func seed_investment(gd: GameData, db: WorldDB) -> void:
	for s in db.all("sects"):
		var inv := {}
		for tr in TRACKS:
			inv[tr] = total_cost(gd, tr, float(s.get("levels", {}).get(tr, 0)))
		s["invested"] = inv
		s["spend"] = {}
		for tr in TRACKS:   # last season's track spending (Regional Economy Formula C): upkeep at the start
			s.spend[tr] = float(_cfg(gd).u) * float(inv[tr])
		if not s.has("dials"):
			s["dials"] = Dictionary(gd.file("sects_members").get("default_dials", {})).duplicate()


## F19: the track a season's investment goes to.
static func invest_track(gd: GameData, sect: Dictionary, first_track: String = "") -> String:
	var c: Dictionary = _cfg(gd)
	var recent: Dictionary = sect.get("track_trouble", {})
	for tr in TRACKS:
		if int(recent.get(tr, 0)) > 0:
			return tr
	var inv: Dictionary = sect.get("invested", {})
	var total: float = 0.0
	for tr in TRACKS:
		total += float(inv.get(tr, 0.0))
	var war: int = int(sect.get("dials", {}).get("war_readiness", 2))
	var mil: float = clampf(float(c.mix_military_base) + float(c.mix_military_step) * (war - 2), float(c.mix_military_min), float(c.mix_military_max))
	var rest: Dictionary = c.mix_rest
	var rest_sum: float = 0.0
	for tr in rest:
		rest_sum += float(rest[tr])
	if total <= 0.0 and TRACKS.has(first_track):
		return first_track
	var best_d: float = -INF
	var dd0: float = 0.0; var dd1: float = 0.0; var dd2: float = 0.0; var dd3: float = 0.0
	var inv_rest: float = (1.0 - mil) / maxf(rest_sum, 1e-9)
	var inv_tot: float = (1.0 / total) if total > 0.0 else 0.0
	dd0 = inv_rest * float(rest.get("holdings", 0.0)) - float(inv.get("holdings", 0.0)) * inv_tot
	dd1 = inv_rest * float(rest.get("institutions", 0.0)) - float(inv.get("institutions", 0.0)) * inv_tot
	dd2 = mil - float(inv.get("military", 0.0)) * inv_tot
	dd3 = inv_rest * float(rest.get("trade", 0.0)) - float(inv.get("trade", 0.0)) * inv_tot
	best_d = maxf(maxf(dd0, dd1), maxf(dd2, dd3))
	var bar_d: float = best_d - 1e-9
	var tied: Array = []
	if dd0 >= bar_d: tied.append("holdings")
	if dd1 >= bar_d: tied.append("institutions")
	if dd2 >= bar_d: tied.append("military")
	if dd3 >= bar_d: tied.append("trade")
	if tied.size() == 1:
		return str(tied[0])
	if tied.has(first_track):
		return first_track
	var best: String = str(tied[0])   # the cheapest next level among the tied tracks
	var best_c: float = INF
	for tr in tied:
		var lv: int = int(floor(level_of(gd, tr, float(inv.get(tr, 0.0)))))
		var cost: float = total_cost(gd, tr, lv + 1) - total_cost(gd, tr, lv)
		if cost < best_c - 1e-9:
			best_c = cost
			best = tr
	return best


## Effective Institutions level for sect manual stock refill & mission-board breadth (`sects.md` F12,
## `great-projects.md` Rule 3): base `Institutions` level plus `max` `tang_kinh_cac` `+1.0 * (s + ln(1+R))`
## held by [param sect] (never applied to F1 `free_lvl` construction discounts).
static func institutions_for_stock_and_board(gd: GameData, db: WorldDB, sect: Dictionary) -> float:
	var base_i: float = effective_level(gd, db, sect, "institutions") if str(sect.get("kind", "")) == "great" else float(sect.get("levels", {}).get("institutions", 0))
	if db == null or sect.is_empty() or db.count(GreatProjects.TABLE) == 0:
		return base_i
	return base_i + float(GreatProjects.sect_scripture_bonus(gd, db, str(sect.get("id", ""))).institutions_equiv)


## F2's seat capacity: cap_base · (1 + i · I), rounded down.
static func capacity(gd: GameData, db: WorldDB, sect: Dictionary) -> int:
	var c: Dictionary = _cfg(gd)
	var base: float = float(c.cap_base.great if str(sect.get("kind", "")) == "great" else c.cap_base.minor)
	var i_lv: float = effective_level(gd, db, sect, "institutions") if str(sect.get("kind", "")) == "great" else float(sect.get("levels", {}).get("institutions", 0))
	return int(floor(base * (1.0 + float(c.i) * i_lv) + 1e-6))   # the inverse of F1 lands a hair under whole levels


## One season of every active sect: upkeep (goods share in kind, cash share burned; two unpaid seasons drop a level),
## tribute from vassal to lord (F4), and the members' count for intake (F17). Returns {upkeep_cash, tribute}.
static func season(gd: GameData, db: WorldDB, money: MoneyLedger) -> Dictionary:
	var c: Dictionary = _cfg(gd)
	var u_f: float = float(c.u)
	var gf: float = float(gd.file(WorldEconomy.FILE).demand.goods_frac)
	var cash_frac: float = 1.0 - gf
	var unpaid_fall: int = int(c.unpaid_seasons_to_fall)
	var trouble_s: int = int(c.trouble_seasons)
	var mil_w_m1: int = int(gd.file(WorldEconomy.FILE).demand.get("mil_window", 1)) - 1
	var r_floor: float = float(c.r_floor)
	var r_step: float = (float(c.r_ceil) - r_floor) / 4.0
	var pay_by_state: Dictionary = c.pay_by_state
	var out := {"upkeep_cash": 0.0, "tribute": 0.0}
	var all_sects: Array = db.all("sects")
	var upkeep_total: float = 0.0
	for s in all_sects:
		if str(s.get("status", "")) != "active" or not s.has("invested"):
			continue
		var inv: Dictionary = s.invested
		var up: float = 0.0
		var spend := {}
		if mil_w_m1 > 0:
			var hist: Array = s.get("mil_hist", [])
			hist.push_front(float(s.get("spend", {}).get("military", 0.0)))
			if hist.size() > mil_w_m1:
				hist.resize(mil_w_m1)
			s["mil_hist"] = hist
		for tr in TRACKS:
			var sp_t: float = u_f * float(inv.get(tr, 0.0))
			spend[tr] = sp_t
			up += sp_t
		s["spend"] = spend
		var cash_due: float = up * cash_frac
		var tr_bal: float = float(s.get("treasury", 0.0))
		var paid: float = minf(maxf(0.0, cash_due), tr_bal)
		if paid > 0.0:
			s["treasury"] = tr_bal - paid
		s["kind_due"] = float(s.get("kind_due", 0.0)) + up * gf
		s["cash_costs"] = paid
		upkeep_total += paid
		var trouble: Dictionary = s.get("track_trouble", {})
		for tr in TRACKS:
			var tv: int = int(trouble.get(tr, 0))
			trouble[tr] = tv - 1 if tv > 0 else 0
		var dropped: bool = false
		if paid + 1e-6 < cash_due:
			var unp_n: int = int(s.get("unpaid", 0)) + 1
			s["unpaid"] = unp_n
			if unp_n >= unpaid_fall:
				var top: String = TRACKS[0]
				var top_v: float = float(inv.get(top, 0.0))
				for tr in TRACKS:
					var iv: float = float(inv.get(tr, 0.0))
					if iv > top_v:
						top_v = iv
						top = tr
				var lv: int = int(floor(level_of(gd, top, top_v)))
				inv[top] = total_cost(gd, top, maxi(0, lv - 1))
				trouble[top] = trouble_s
				s["unpaid"] = 0
				dropped = true
		else:
			s["unpaid"] = 0
		s["track_trouble"] = trouble
		if dropped or not s.has("levels"):
			_refresh_levels(gd, s)
	if upkeep_total > 0.0:
		money.book_burned("upkeep", upkeep_total)
	out.upkeep_cash = upkeep_total
	var trib_total: float = 0.0
	for v in all_sects:   # F4: tribute, vassal to lord, on the vassal's income before costs
		if str(v.get("status", "")) != "active":
			continue
		var lid: String = str(v.get("lord_id", ""))
		if lid == "":
			continue
		var lord: Dictionary = db.get_record("sects", lid)
		if lord.is_empty() or str(lord.get("status", "")) != "active":
			continue
		var tax: int = int(lord.get("dials", {}).get("tax", 2))
		var rate: float = r_floor + r_step * float(tax)
		var gross: float = float(v.get("gross_income", 0.0))
		var due: float = rate * gross * float(pay_by_state.get(str(v.get("loyalty_state", "loyal")), 1.0))
		var v_tr: float = float(v.get("treasury", 0.0))
		var moved: float = minf(maxf(0.0, due), v_tr)
		if moved > 0.0:
			v["treasury"] = v_tr - moved
			lord["treasury"] = float(lord.get("treasury", 0.0)) + moved
			v["cash_costs"] = float(v.get("cash_costs", 0.0)) + moved
			trib_total += moved
	if trib_total > 0.0:
		money.book_moved("tribute", trib_total)
	out.tribute = trib_total
	return out


## Trade Goods H's spend_Mil (Regional Economy C's spend_T for Military): the mean of the last `mil_window` committed
## seasons of Military spending, fewer at the start of a game. Read before this season's spending is reset (the markets
## read last season's committed values).
static func mil_spend_mean(sect: Dictionary) -> float:
	var hist: Array = sect.get("mil_hist", [])
	var t: float = float(sect.get("spend", {}).get("military", 0.0))
	for v in hist:
		t += float(v)
	return t / float(hist.size() + 1)


# Keeps the committed Military spending of the seasons before last (mil_window − 1 of them) before a season resets it.
static func _note_mil(gd: GameData, s: Dictionary) -> void:
	var n: int = int(gd.file(WorldEconomy.FILE).demand.get("mil_window", 1)) - 1
	if n <= 0:
		return
	var hist: Array = s.get("mil_hist", [])
	hist.push_front(float(s.get("spend", {}).get("military", 0.0)))
	s["mil_hist"] = hist.slice(0, n)


## Adds a season's track investment (the treasury rule's track share) to the track F19 picks and refreshes its level.
static func invest(gd: GameData, sect: Dictionary, amount: float, first_track: String = "") -> String:
	if amount <= 0.0 or not sect.has("invested"):
		return ""
	var tr: String = invest_track(gd, sect, first_track)
	sect.invested[tr] = float(sect.invested.get(tr, 0.0)) + amount
	if not sect.has("spend"):
		sect["spend"] = {}
	sect.spend[tr] = float(sect.spend.get(tr, 0.0)) + amount
	_refresh_levels(gd, sect)
	return tr


static func _refresh_levels(gd: GameData, sect: Dictionary) -> void:
	var lv: Dictionary = sect.get("levels", {})
	for tr in TRACKS:
		lv[tr] = int(floor(level_of(gd, tr, float(sect.invested.get(tr, 0.0))) + 1e-9))
	sect["levels"] = lv


## Rule 20a: the master [param sect] gives a newcomer of realm [param realm], or "" (user decision 2026-11-21). With
## chance master_share (World Generation rule 8's), a living member of a higher realm with fewer than disciples_max
## living disciples, weighted 1 + rank index. Disciples are counted among the sect's members (masters are given only
## within a sect).
static func pick_master(gd: GameData, db: WorldDB, sect: Dictionary, realm: int, rng: RandomNumberGenerator, season_cache: Variant = null) -> String:
	var share: float = float(gd.world_gen().get("continent", {}).get("master_share", 0.0))
	if share <= 0.0 or rng.randf() >= share:
		return ""
	var cap: int = int(gd.file("sects_members").get("masters", {}).get("disciples_max", 0))
	if season_cache is Dictionary:
		var cache: Dictionary = season_cache as Dictionary
		var sid: String = str(sect.id)
		var entry: Variant = cache.get(sid)
		if entry == null:
			var ladder: Array = gd.world_gen().sects.rank_ladder
			var rank_w := {}
			for ri in ladder.size():
				rank_w[str(ladder[ri])] = 1.0 + float(ri)
			var held := {}
			var living_m: Array = []   # [id, realm_index, weight]
			for mid in sect.get("members", []):
				var m: Dictionary = db.peek_record("people", str(mid))
				if m.is_empty() or not bool(m.get("alive", true)):
					continue
				var mm: String = str(m.get("master_id", ""))
				if mm != "":
					held[mm] = int(held.get(mm, 0)) + 1
				var mrl: int = int(m.get("realm_index", 0))
				if mrl > 0:
					living_m.append([str(m.id), mrl, float(rank_w.get(str(m.get("sect_rank", "")), 1.0))])
			entry = [living_m, held]
			cache[sid] = entry
		var lm: Array = (entry as Array)[0]
		var held_c: Dictionary = (entry as Array)[1]
		var w_c: Array = []
		for row in lm:
			if int(row[1]) > realm and int(held_c.get(row[0], 0)) < cap:
				w_c.append({"id": row[0], "weight": row[2]})
		if w_c.is_empty():
			return ""
		var picked_id: String = str(RngUtils.weighted_pick(rng, w_c).id)
		held_c[picked_id] = int(held_c.get(picked_id, 0)) + 1
		return picked_id
	var ladder: Array = gd.world_gen().sects.rank_ladder
	var members: Array = []
	var held := {}
	for mid in sect.get("members", []):
		var m: Dictionary = db.peek_record("people", str(mid))
		if m.is_empty() or not bool(m.get("alive", true)):
			continue
		members.append(m)
		var mm: String = str(m.get("master_id", ""))
		if mm != "":
			held[mm] = int(held.get(mm, 0)) + 1
	var w: Array = []
	for m in members:
		if int(m.get("realm_index", 0)) > realm and int(held.get(str(m.id), 0)) < cap:
			w.append({"id": str(m.id), "weight": 1.0 + float(maxi(ladder.find(str(m.get("sect_rank", ""))), 0))})
	return "" if w.is_empty() else str(RngUtils.weighted_pick(rng, w).id)


## F17: Luyện Khí members a sect takes in this season.
static func intake(gd: GameData, db: WorldDB, sect: Dictionary, members: int) -> int:
	var c: Dictionary = _cfg(gd)
	var target: float = float(c.intake_target) * capacity(gd, db, sect)
	if members >= target:
		return 0
	var rec: int = clampi(int(sect.get("dials", {}).get("recruitment", 2)), 0, 4)
	var hall: float = 1.0 + float(ProvinceBuildings.kind(gd, "recruitment_hall").get("intake_per_level", 0.0)) * float(int(sect.get("halls", {}).get("recruitment_hall", 0)))   # provinces Stage 4
	return int(round(float(c.rec_k[rec]) * (target - members) * hall))
