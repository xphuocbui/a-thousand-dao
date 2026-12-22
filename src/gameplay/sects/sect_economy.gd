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
const _FastHelpers := preload("res://src/gameplay/economy/auction_fast_helpers.gd")
const _MAX_GD_CACHE := 8
static var _cfg_cache: Dictionary = {}


static func _prune_cfg_cache() -> void:
	if _cfg_cache.size() < _MAX_GD_CACHE:
		return
	var stale: Array = []
	for k in _cfg_cache:
		var ev: Variant = _cfg_cache[k]
		if not (ev is Dictionary):
			stale.append(k)
			continue
		var wr_v: Variant = (ev as Dictionary).get("gd_ref", null)
		if not (wr_v is WeakRef) or (wr_v as WeakRef).get_ref() == null:
			stale.append(k)
	for k in stale:
		_cfg_cache.erase(k)
	if _cfg_cache.size() >= _MAX_GD_CACHE:
		_cfg_cache.clear()


static func _econ_bundle(gd: GameData) -> Dictionary:
	if gd != null and gd.is_frozen():
		var gid: int = gd.get_instance_id()
		var hit: Variant = _cfg_cache.get(gid, null)
		if hit is Dictionary:
			var entry: Dictionary = hit as Dictionary
			var wr_v: Variant = entry.get("gd_ref", null)
			if wr_v is WeakRef and is_same((wr_v as WeakRef).get_ref(), gd):
				return entry
		_prune_cfg_cache()
		var c_f: Dictionary = gd.file("sects_members").get("economy", {})
		var g_f: float = float(c_f.g)
		var lg_f: float = log(g_f)
		var b_f: Dictionary = {
			"gd_ref": weakref(gd),
			"c": c_f,
			"g": g_f,
			"gm1": g_f - 1.0,
			"lg": lg_f,
			"inv_lg": 1.0 / lg_f,
			"c0": c_f.c0,
			"wv": float(c_f.w_v),
			"u": float(c_f.u),
		}
		_cfg_cache[gid] = b_f
		return b_f
	var c_u: Dictionary = gd.file("sects_members").get("economy", {})
	var g_u: float = float(c_u.g)
	var lg_u: float = log(g_u)
	return {
		"c": c_u,
		"g": g_u,
		"gm1": g_u - 1.0,
		"lg": lg_u,
		"inv_lg": 1.0 / lg_u,
		"c0": c_u.c0,
		"wv": float(c_u.w_v),
		"u": float(c_u.u),
	}


static func _cfg(gd: GameData) -> Dictionary:
	return _econ_bundle(gd).c as Dictionary


## F1: the cost of level [param level] of [param track].
static func level_cost(gd: GameData, track: String, level: int) -> float:
	var b: Dictionary = _econ_bundle(gd)
	return float((b.c0 as Dictionary)[track]) * pow(float(b.g), level - 1)


## F1: the total invested to reach [param level].
static func total_cost(gd: GameData, track: String, level: float) -> float:
	var b: Dictionary = _econ_bundle(gd)
	return float((b.c0 as Dictionary)[track]) * (pow(float(b.g), level) - 1.0) / float(b.gm1)


## F1's inverse: the (real) level [param invested] buys; floor it for the sect's own level.
static func level_of(gd: GameData, track: String, invested: float) -> float:
	var b: Dictionary = _econ_bundle(gd)
	return log(1.0 + float(b.gm1) * maxf(0.0, invested) / float((b.c0 as Dictionary)[track])) / float(b.lg)


## F1: a great sect's effective level, its own investment plus w_v of its vassals'.
static func effective_level(gd: GameData, db: WorldDB, sect: Dictionary, track: String) -> float:
	var inv_v: Variant = sect.get("invested", null)
	var own: float = float((inv_v as Dictionary).get(track, 0.0)) if inv_v is Dictionary else 0.0
	var sid: String = str(sect.id)
	var vass: float = 0.0
	for s_v in db.table_view("sects").values():
		var s: Dictionary = s_v as Dictionary
		if str(s.get("lord_id", "")) == sid and str(s.get("status", "")) == "active":
			var sinv_v: Variant = s.get("invested", null)
			if sinv_v is Dictionary:
				vass += float((sinv_v as Dictionary).get(track, 0.0))
	var b: Dictionary = _econ_bundle(gd)
	return log(1.0 + float(b.gm1) * maxf(0.0, own + float(b.wv) * vass) / float((b.c0 as Dictionary)[track])) / float(b.lg)


static func _free_minor(lvs: Dictionary) -> Dictionary:
	var out := {}
	for tr in TRACKS:
		out[tr] = int(ceil(float(lvs.get(tr, 0)) * 0.5 - 1e-9))
	return out


static func _free_great(
	inv: Dictionary, vass: Array, c0: Dictionary, gm1: float, inv_lg: float, wv: float
) -> Dictionary:
	var out := {}
	for i in 4:
		var tr: String = TRACKS[i]
		var t: float = (
			log(1.0 + gm1 * maxf(0.0, float(inv.get(tr, 0.0)) + wv * float(vass[i])) / float(c0[tr])) * inv_lg
		)
		out[tr] = int(ceil(t * 0.5 - 1e-9))
	return out


## F1/F2 batch helper: computes free_level = ceil(effective_level / 2) for all 4 tracks in ONE scan.
static func free_levels_all(gd: GameData, db: WorldDB, sect: Dictionary) -> Dictionary:
	if str(sect.get("kind", "")) != "great":
		return _free_minor(sect.get("levels", {}))
	var b: Dictionary = _econ_bundle(gd)
	var sid: String = str(sect.id)
	var vass := [0.0, 0.0, 0.0, 0.0]
	for s_v in db.table_view("sects").values():
		var s: Dictionary = s_v as Dictionary
		if str(s.get("lord_id", "")) == sid and str(s.get("status", "")) == "active":
			var sinv: Dictionary = s.get("invested", {})
			for i in 4:
				vass[i] = float(vass[i]) + float(sinv.get(TRACKS[i], 0.0))
	return _free_great(sect.get("invested", {}), vass, b.c0 as Dictionary, float(b.gm1), float(b.inv_lg), float(b.wv))


## F1/F2 world-wide batch helper: computes `free_levels_all` for EVERY active sect in ONE O(S) pass
## (eliminating the O(G x S) per-great-sect vassal scan inside WorldMoney._treasury_rule -> SectWorks.build_best).
static func free_levels_by_sect(gd: GameData, db: WorldDB) -> Dictionary:
	var sects_tbl: Dictionary = db.table_view("sects")
	var vass_by_lord := {}
	for s_v in sects_tbl.values():
		var s: Dictionary = s_v as Dictionary
		if str(s.get("status", "")) != "active":
			continue
		var lid: String = str(s.get("lord_id", ""))
		if lid == "":
			continue
		var sinv: Dictionary = s.get("invested", {})
		var acc_v: Variant = vass_by_lord.get(lid, null)
		var acc: Array = acc_v as Array if acc_v is Array else [0.0, 0.0, 0.0, 0.0]
		for i in 4:
			acc[i] = float(acc[i]) + float(sinv.get(TRACKS[i], 0.0))
		if acc_v == null:
			vass_by_lord[lid] = acc
	var b: Dictionary = _econ_bundle(gd)
	var gm1: float = float(b.gm1)
	var inv_lg: float = float(b.inv_lg)
	var c0: Dictionary = b.c0 as Dictionary
	var wv: float = float(b.wv)
	var zeros := [0.0, 0.0, 0.0, 0.0]
	var out := {}
	for s_v in sects_tbl.values():
		var s: Dictionary = s_v as Dictionary
		if str(s.get("status", "")) != "active":
			continue
		var sid: String = str(s.id)
		out[sid] = (
			_free_great(s.get("invested", {}), vass_by_lord.get(sid, zeros), c0, gm1, inv_lg, wv)
			if str(s.get("kind", "")) == "great"
			else _free_minor(s.get("levels", {}))
		)
	return out


## The active vassals of a great sect (minor sects whose lord it is).
static func vassals(db: WorldDB, sect: Dictionary) -> Array:
	var sid: String = str(sect.id)
	var out: Array = []
	for s_v in db.table_view("sects").values():
		var s: Dictionary = s_v as Dictionary
		if str(s.get("lord_id", "")) == sid and str(s.get("status", "")) == "active":
			out.append(s)
	return out


## F1: a season's upkeep of every track, u · C.
static func upkeep(gd: GameData, sect: Dictionary) -> float:
	var u: float = float(_econ_bundle(gd).u)
	var t: float = 0.0
	for tr in TRACKS:
		t += u * float(sect.get("invested", {}).get(tr, 0.0))
	return t


## Once at world generation: each sect's investment is what its authored levels cost (F1), so the levels are its own.
static func seed_investment(gd: GameData, db: WorldDB) -> void:
	var u: float = float(_cfg(gd).u)
	for s in db.all("sects"):
		var inv := {}
		var sp := {}
		for tr in TRACKS:
			var c_val: float = total_cost(gd, tr, float(s.get("levels", {}).get(tr, 0)))
			inv[tr] = c_val
			sp[tr] = u * c_val
		s["invested"] = inv
		s["spend"] = sp
		if not s.has("dials") or not (s.get("dials") is Dictionary) or (s.get("dials") as Dictionary).is_empty():
			s["dials"] = SectMembers.starting_dials_for_sect(gd, s)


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
	if total <= 0.0 and TRACKS.has(first_track):
		return first_track
	var war: int = int(sect.get("dials", {}).get("war_readiness", 2))
	var mil: float = clampf(
		float(c.mix_military_base) + float(c.mix_military_step) * (war - 2),
		float(c.mix_military_min),
		float(c.mix_military_max)
	)
	var rest: Dictionary = c.mix_rest
	var rest_sum: float = 0.0
	for tr in rest:
		rest_sum += float(rest[tr])
	var inv_rest: float = (1.0 - mil) / maxf(rest_sum, 1e-9)
	var inv_tot: float = 1.0 / total if total > 0.0 else 0.0
	var dds := PackedFloat64Array(
		[
			inv_rest * float(rest.get("holdings", 0.0)) - float(inv.get("holdings", 0.0)) * inv_tot,
			inv_rest * float(rest.get("institutions", 0.0)) - float(inv.get("institutions", 0.0)) * inv_tot,
			mil - float(inv.get("military", 0.0)) * inv_tot,
			inv_rest * float(rest.get("trade", 0.0)) - float(inv.get("trade", 0.0)) * inv_tot,
		]
	)
	var bar_d: float = maxf(maxf(dds[0], dds[1]), maxf(dds[2], dds[3])) - 1e-9
	var tied: Array = []
	for i in 4:
		if dds[i] >= bar_d:
			tied.append(TRACKS[i])
	if tied.size() == 1:
		return str(tied[0])
	if tied.has(first_track):
		return first_track
	var best: String = str(tied[0])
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
	var base_i: float = (
		effective_level(gd, db, sect, "institutions")
		if str(sect.get("kind", "")) == "great"
		else float(sect.get("levels", {}).get("institutions", 0))
	)
	if db == null or sect.is_empty() or db.count(GreatProjects.TABLE) == 0:
		return base_i
	return base_i + float(GreatProjects.sect_scripture_bonus(gd, db, str(sect.get("id", ""))).institutions_equiv)


## F2's seat capacity: cap_base · capacity_mult · (1 + i · I), rounded down.
static func capacity(gd: GameData, db: WorldDB, sect: Dictionary) -> int:
	var c: Dictionary = _cfg(gd)
	var base: float = float(c.cap_base.great if str(sect.get("kind", "")) == "great" else c.cap_base.minor)
	var i_lv: float = (
		effective_level(gd, db, sect, "institutions")
		if str(sect.get("kind", "")) == "great"
		else float(sect.get("levels", {}).get("institutions", 0))
	)
	return int(floor(base * maxf(0.1, float(sect.get("capacity_mult", 1.0))) * (1.0 + float(c.i) * i_lv) + 1e-6))


## One season of every active sect: upkeep (goods share in kind, cash share burned; two unpaid seasons drop a level),
## tribute from vassal to lord (F4), and the members' count for intake (F17). Returns {upkeep_cash, tribute}.
static func season(gd: GameData, db: WorldDB, money: MoneyLedger) -> Dictionary:
	var c: Dictionary = _cfg(gd)
	var u_f: float = float(c.u)
	var gf: float = float(gd.file(WorldEconomy.FILE).demand.goods_frac)
	var cash_frac: float = 1.0 - gf
	var unpaid_fall: int = int(c.unpaid_seasons_to_fall)
	var trouble_s: int = int(c.trouble_seasons)
	var collapse_s: int = int(gd.file("sects_members").get("politics", {}).get("collapse_seasons", 4))
	var mil_w_m1: int = int(gd.file(WorldEconomy.FILE).demand.get("mil_window", 1)) - 1
	var r_floor: float = float(c.r_floor)
	var r_step: float = (float(c.r_ceil) - r_floor) / 4.0
	var pay_by_state: Dictionary = c.pay_by_state
	var sects_tbl: Dictionary = db.table_view("sects")
	var all_sects: Array = sects_tbl.values()
	var upkeep_total: float = 0.0
	for s in all_sects:
		if str(s.get("status", "")) != "active" or not s.has("invested"):
			continue
		var inv: Dictionary = s.invested
		if mil_w_m1 > 0:
			var hist: Array = s.get("mil_hist", [])
			hist.push_front(float(s.get("spend", {}).get("military", 0.0)))
			if hist.size() > mil_w_m1:
				hist.resize(mil_w_m1)
			s["mil_hist"] = hist
		var up: float = 0.0
		var spend := {}
		for tr in TRACKS:
			var sp_t: float = u_f * float(inv.get(tr, 0.0))
			spend[tr] = sp_t
			up += sp_t
		s["spend"] = spend
		var cash_due: float = up * cash_frac
		var tr_bal: float = float(s.get("treasury", 0.0))
		var paid: float = minf(maxf(0.0, cash_due), maxf(0.0, tr_bal))
		if paid > 0.0:
			s["treasury"] = tr_bal - paid
		s["kind_due"] = float(s.get("kind_due", 0.0)) + up * gf
		s["cash_costs"] = paid
		upkeep_total += paid
		var trouble: Dictionary = s.get("track_trouble", {})
		for tr in TRACKS:
			trouble[tr] = maxi(0, int(trouble.get(tr, 0)) - 1)
		var dropped: bool = false
		if (
			paid + 1e-6 < cash_due
			or str(s.get("state", "")) == "collapsing"
			or int(s.get("strained_for", 0)) >= collapse_s
		):
			var unp_n: int = int(s.get("unpaid", 0)) + 1
			s["unpaid"] = unp_n
			if unp_n >= unpaid_fall:
				var top: String = ""
				var top_v: float = 0.0
				var top_lv: int = 0
				for tr in TRACKS:
					var iv: float = float(inv.get(tr, 0.0))
					var lv_tr: int = int(floor(level_of(gd, tr, iv) + 1e-9))
					if lv_tr > 0 and iv > top_v:
						top_v = iv
						top_lv = lv_tr
						top = tr
				if top != "":
					inv[top] = total_cost(gd, top, maxi(0, top_lv - 1))
					trouble[top] = trouble_s
					dropped = true
				s["unpaid"] = 0
		else:
			s["unpaid"] = 0
		s["track_trouble"] = trouble
		if dropped or not s.has("levels"):
			_refresh_levels(gd, s)
	if upkeep_total > 0.0:
		money.book_burned("upkeep", upkeep_total)
	var trib_total: float = 0.0
	for v in all_sects:
		if str(v.get("status", "")) != "active":
			continue
		var lid: String = str(v.get("lord_id", ""))
		if lid == "":
			continue
		var lord_v: Variant = sects_tbl.get(lid, null)
		if not (lord_v is Dictionary):
			continue
		var lord: Dictionary = lord_v as Dictionary
		if str(lord.get("status", "")) != "active":
			continue
		var ldials_v: Variant = lord.get("dials", null)
		var rate: float = r_floor + r_step * float(int((ldials_v as Dictionary).get("tax", 2)) if ldials_v is Dictionary else 2)
		var due: float = (
			rate
			* float(v.get("gross_income", 0.0))
			* float(pay_by_state.get(str(v.get("loyalty_state", "loyal")), 1.0))
		)
		var v_tr: float = float(v.get("treasury", 0.0))
		var moved: float = minf(maxf(0.0, due), v_tr)
		if moved > 0.0:
			v["treasury"] = v_tr - moved
			lord["treasury"] = float(lord.get("treasury", 0.0)) + moved
			v["cash_costs"] = float(v.get("cash_costs", 0.0)) + moved
			trib_total += moved
	if trib_total > 0.0:
		money.book_moved("tribute", trib_total)
	return {"upkeep_cash": upkeep_total, "tribute": trib_total}


## Trade Goods H's spend_Mil (Regional Economy C's spend_T for Military): the mean of the last `mil_window` committed
## seasons of Military spending, fewer at the start of a game. Read before this season's spending is reset (the markets
## read last season's committed values).
static func mil_spend_mean(sect: Dictionary) -> float:
	var hist: Array = sect.get("mil_hist", [])
	var t: float = float(sect.get("spend", {}).get("military", 0.0))
	for v in hist:
		t += float(v)
	return t / float(hist.size() + 1)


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


static func _build_master_entry(gd: GameData, db: WorldDB, sect: Dictionary) -> Array:
	return _FastHelpers.build_master_entry(gd, db, sect)


## Rule 20a: the master [param sect] gives a newcomer of realm [param realm], or "" (user decision 2026-11-21). With
## chance master_share (World Generation rule 8's), a living member of a higher realm with fewer than disciples_max
## living disciples, weighted 1 + rank index. Disciples are counted among the sect's members (masters are given only
## within a sect).
static func pick_master(
	gd: GameData, db: WorldDB, sect: Dictionary, realm: int, rng: RandomNumberGenerator, season_cache: Variant = null
) -> String:
	var share: float = float(gd.world_gen().get("continent", {}).get("master_share", 0.0))
	if share <= 0.0 or rng.randf() >= share:
		return ""
	var cap: int = int(gd.file("sects_members").get("masters", {}).get("disciples_max", 0))
	var entry: Array
	if season_cache is Dictionary:
		var sid: String = str(sect.id)
		var hit: Variant = (season_cache as Dictionary).get(sid)
		if hit == null:
			hit = _build_master_entry(gd, db, sect)
			(season_cache as Dictionary)[sid] = hit
		entry = hit as Array
	else:
		entry = _build_master_entry(gd, db, sect)
	var held: Dictionary = entry[1]
	var w: Array = []
	for row in entry[0] as Array:
		if int(row[1]) > realm and int(held.get(row[0], 0)) < cap:
			w.append({"id": row[0], "weight": row[2]})
	if w.is_empty():
		return ""
	var picked_id: String = str(RngUtils.weighted_pick(rng, w).id)
	if season_cache is Dictionary:
		held[picked_id] = int(held.get(picked_id, 0)) + 1
	return picked_id


## F17: Luyện Khí members a sect takes in this season.
static func intake(gd: GameData, db: WorldDB, sect: Dictionary, members: int) -> int:
	var c: Dictionary = _cfg(gd)
	var target: float = float(c.intake_target) * capacity(gd, db, sect)
	if members >= target:
		return 0
	var rec: int = clampi(int(sect.get("dials", {}).get("recruitment", 2)), 0, 4)
	var hall: float = (
		1.0
		+ (
			float(ProvinceBuildings.kind(gd, "recruitment_hall").get("intake_per_level", 0.0))
			* float(int(sect.get("halls", {}).get("recruitment_hall", 0)))
		)
	)
	return int(round(float(c.rec_k[rec]) * (target - members) * hall))


# --- Sect Treasury Rotating Seasonal Catalog ------------------------------------------------------


static func _treasury_catalog_cfg(gd: GameData) -> Dictionary:
	var fallback := {
		"slot_min": 3,
		"slot_max": 6,
		"stone_share": 0.85,
		"raw_stone_share": 0.95,
		"contrib_share": 0.35,
		"min_stone_cost": 10,
		"min_contrib_cost": 15,
		"cleansing_pills": [
			{"id": "thanh_doc_dan", "min_institutions": 0, "qty": 2, "quality": 1},
			{"id": "tinh_tam_dan", "min_institutions": 1, "qty": 1, "quality": 1},
			{"id": "tay_mach_dan", "min_institutions": 1, "qty": 1, "quality": 1},
			{"id": "tay_tuy_dan", "min_institutions": 2, "qty": 1, "quality": 1},
			{"id": "tuyet_lien_giai_doc_dan", "min_institutions": 3, "qty": 1, "quality": 1},
			{"id": "bang_tam_ngung_than_dan", "min_institutions": 4, "qty": 1, "quality": 1},
			{"id": "thanh_hu_tinh_tran_dan", "min_institutions": 5, "qty": 1, "quality": 1},
		],
		"breakthrough_sub_ingredients": [
			{"herb_id": "hoa_linh_chi", "age": 8.0, "min_institutions": 0},
			{"herb_id": "bach_kim_hoa", "age": 10.0, "min_institutions": 1},
			{"herb_id": "xich_huyet_dang", "age": 24.0, "min_institutions": 2},
			{"herb_id": "bang_tam_thao", "age": 35.0, "min_institutions": 3},
		],
		"element_purity_pills": {
			"kim": "canh_kim_tinh_can_dan",
			"moc": "thanh_moc_tinh_can_dan",
			"thuy": "huyen_thuy_tinh_can_dan",
			"hoa": "xich_diem_tinh_can_dan",
			"tho": "hau_tho_tinh_can_dan",
		},
	}
	if gd == null:
		return fallback
	var raw: Variant = _cfg(gd).get("treasury_catalog", null)
	if raw is Dictionary:
		var out: Dictionary = fallback.duplicate(true)
		for k in (raw as Dictionary).keys():
			out[k] = (raw as Dictionary)[k]
		return out
	return fallback


static func _treasury_min_rank_for_rarity(rarity: int) -> String:
	if rarity >= 5:
		return "truong_lao"
	if rarity >= 3:
		return "noi_mon"
	return "ngoai_mon"


static func _live_p_loc_for_item(
	gd: GameData, sect: Dictionary, item: Dictionary, unit_val: int, db: WorldDB = null
) -> float:
	if gd == null or sect.is_empty():
		return 1.0
	var kind_s: String = str(item.get("kind", ""))
	var tpl: String = str(item.get("template", ""))
	var is_raw: bool = kind_s == "herb" or kind_s == "material"
	var cid: String = ""
	var fallback_k: String = kind_s
	if is_raw and tpl != "":
		cid = WorldEconomy.class_of(gd, tpl)
		fallback_k = WorldEconomy.kind_of(gd, tpl)
	elif not is_raw:
		cid = CraftEconomy.class_of_item(gd, item, float(unit_val))
		if cid != "":
			fallback_k = CraftEconomy.kind_of_class(cid)
	var p_loc: float = 1.0
	if db != null and db.count(WorldEconomy.TABLE) > 0:
		var hq_pid: String = str(sect.get("hq_place_id", ""))
		var rid: String = ""
		if hq_pid != "":
			rid = str(db.peek_record("places", hq_pid).get("region_id", ""))
		if rid == "":
			var regs: Array = Array(sect.get("regions", []))
			if not regs.is_empty():
				rid = str(regs[0])
		if rid != "":
			var pi_v: Variant = db.peek_record("regions", rid).get("price_index", null)
			if pi_v is Dictionary and not (pi_v as Dictionary).is_empty():
				var pi: Dictionary = pi_v as Dictionary
				if cid != "" and pi.has(cid):
					p_loc = float(pi[cid])
				elif fallback_k != "" and pi.has(fallback_k):
					p_loc = float(pi[fallback_k])
	else:
		var lpi_v: Variant = sect.get("local_price_index", null)
		if lpi_v is Dictionary and not (lpi_v as Dictionary).is_empty():
			var lpi: Dictionary = lpi_v as Dictionary
			if cid != "" and lpi.has(cid):
				p_loc = float(lpi[cid])
			elif fallback_k != "" and lpi.has(fallback_k):
				p_loc = float(lpi[fallback_k])
	return maxf(1.0, p_loc)


static func _make_treasury_entry(
	gd: GameData,
	factory: ItemFactory,
	tcfg: Dictionary,
	sid: String,
	season_idx: int,
	slot_idx: int,
	category: String,
	item: Dictionary,
	rarity: int,
	sect: Dictionary = {},
	db: WorldDB = null
) -> Dictionary:
	var qty: int = maxi(1, int(item.get("qty", 1)))
	var unit_val: int = maxi(1, factory.value_of(item))
	var total_val: int = maxi(1, unit_val * qty)
	var kind_s: String = str(item.get("kind", ""))
	var is_raw: bool = kind_s == "herb" or kind_s == "material"
	var stone_share: float = float(tcfg.get("raw_stone_share", 0.95)) if is_raw else float(tcfg.get("stone_share", 0.85))
	var contrib_share: float = float(tcfg.get("contrib_share", 0.35))
	var min_stone: int = maxi(1, int(tcfg.get("min_stone_cost", 10)))
	var min_contrib: int = maxi(1, int(tcfg.get("min_contrib_cost", 15)))
	var p_loc: float = _live_p_loc_for_item(gd, sect, item, unit_val, db)
	var max_sell_total: int = 0
	if gd != null and gd.registry != null and gd.registry.has_file(WorldEconomy.FILE):
		var econ_cfg: Dictionary = gd.file(WorldEconomy.FILE)
		if is_raw:
			max_sell_total = EconomyRules.sell_price(econ_cfg, float(unit_val), p_loc, true, "city") * qty
		else:
			max_sell_total = EconomyRules.sell_price_ceil_universal(econ_cfg, float(unit_val), p_loc, "city") * qty
	var stone_cost: int = maxi(maxi(min_stone, int(ceil(float(total_val) * stone_share))), max_sell_total)
	return {
		"slot_id": "%s:%d:%d" % [sid, season_idx, slot_idx],
		"category": category,
		"name": str(item.get("name", item.get("template", ""))),
		"kind": kind_s,
		"template": str(item.get("template", "")),
		"qty": qty,
		"min_rank": _treasury_min_rank_for_rarity(rarity),
		"contribution_cost": maxi(min_contrib, int(roundf(float(total_val) * contrib_share))),
		"stone_cost": stone_cost,
		"market_value": total_val,
		"p_loc": p_loc,
		"item": item,
	}


static func _pick_specialty_herb(
	gd: GameData, factory: ItemFactory, rng: RandomNumberGenerator, elems: Array, max_rarity: int, exclude_ids: Dictionary
) -> Array:
	var all_h: Array = gd.herbs()
	var barred: Dictionary = {}
	for bh in Market.breakthrough_main_herbs(gd):
		barred[str(bh)] = true
	var pool: Array = []
	for raw_h in all_h:
		if not (raw_h is Dictionary):
			continue
		var hd: Dictionary = raw_h as Dictionary
		var hid: String = str(hd.get("id", ""))
		if hid == "" or exclude_ids.has(hid) or barred.has(hid) or int(hd.get("rarity", 1)) > max_rarity:
			continue
		if elems.is_empty():
			pool.append(hd)
		else:
			var hels: Array = ItemFactory.herb_elements(hd)
			for e in elems:
				if hels.has(str(e)):
					pool.append(hd)
					break
	if pool.is_empty():
		for raw_h in all_h:
			if raw_h is Dictionary:
				var fhid: String = str((raw_h as Dictionary).get("id", ""))
				if fhid != "" and not exclude_ids.has(fhid) and not barred.has(fhid):
					if int((raw_h as Dictionary).get("rarity", 1)) <= max_rarity:
						pool.append(raw_h)
	if pool.is_empty():
		return [{}, 1]
	pool.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.get("id", "")) < str(b.get("id", "")))
	var chosen: Dictionary = pool[rng.randi() % pool.size()] as Dictionary
	var mat_yrs: float = maxf(1.0, float(chosen.get("mature_years", 1.0)))
	var age: float = snappedf(mat_yrs * rng.randf_range(1.0, 1.5), 0.5)
	return [factory.herb(str(chosen.get("id", "")), age), int(chosen.get("rarity", 1))]


static func _pick_refining_material(
	gd: GameData,
	factory: ItemFactory,
	rng: RandomNumberGenerator,
	elems: Array,
	archetype: String,
	max_rarity: int,
	exclude_ids: Dictionary
) -> Array:
	var all_m: Array = gd.materials()
	var prefer_kind: String = "beast" if archetype == "beast_taming" else ("ore" if archetype == "artisan_forge" else "")
	var pool: Array = []
	for raw_m in all_m:
		if not (raw_m is Dictionary):
			continue
		var md: Dictionary = raw_m as Dictionary
		var mid: String = str(md.get("id", ""))
		if mid == "" or exclude_ids.has(mid) or int(md.get("rarity", 1)) > max_rarity:
			continue
		var mel: String = str(md.get("element", ""))
		var rk: String = str(md.get("resource_kind", ""))
		if (prefer_kind != "" and rk == prefer_kind) or (not elems.is_empty() and mel != "" and elems.has(mel)):
			pool.append(md)
	if pool.is_empty():
		for raw_m in all_m:
			if raw_m is Dictionary and not exclude_ids.has(str((raw_m as Dictionary).get("id", ""))):
				if int((raw_m as Dictionary).get("rarity", 1)) <= max_rarity:
					pool.append(raw_m)
	if pool.is_empty():
		return [{}, 1]
	pool.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.get("id", "")) < str(b.get("id", "")))
	var chosen: Dictionary = pool[rng.randi() % pool.size()] as Dictionary
	var rar: int = int(chosen.get("rarity", 1))
	var qty: int = 3 if rar <= 1 else (2 if rar == 2 else 1)
	return [factory.material(str(chosen.get("id", "")), qty), rar]


## Deterministic seasonal Sect Treasury catalog for [param sect] at [param season_idx]:
## generates 3-6 rotating sect-specialty herbs, cleansing/respec pills, refining materials, and
## breakthrough sub-ingredients purchasable with Sect Contribution + Spirit Stones.
static func treasury_stock_for(sect: Dictionary, season_idx: int, gd: GameData, db: WorldDB = null) -> Array:
	var out: Array = []
	if gd == null or sect.is_empty():
		return out
	var sid: String = str(sect.get("id", sect.get("key", "")))
	if sid == "":
		return out
	var tcfg: Dictionary = _treasury_catalog_cfg(gd)
	var slot_min: int = clampi(int(tcfg.get("slot_min", 3)), 3, 6)
	var slot_max: int = clampi(int(tcfg.get("slot_max", 6)), slot_min, 6)
	var is_great: bool = str(sect.get("kind", "")) == "great"
	var inst_lv: int = int(Dictionary(sect.get("levels", {})).get("institutions", 2 if is_great else 1))
	var target_slots: int = clampi(
		(4 if is_great else 3) + (1 if inst_lv >= 3 else 0) + (1 if (is_great and inst_lv >= 5) else 0),
		slot_min,
		slot_max
	)
	var max_rarity: int = clampi(2 + int(inst_lv / 2) + (1 if is_great else 0), 2, 5)
	var rng := RandomNumberGenerator.new()
	rng.seed = RngUtils.stable_hash("sect_treasury:%s:%d" % [sid, season_idx])
	var factory := ItemFactory.new(gd)
	var elems: Array = SectAdmission.base_elements_of(gd, sect)
	var arch: String = SectMembers.archetype_for_sect(gd, sect)
	var used_herbs := {}
	var used_mats := {}

	# Slot 1: Sect-specialty herb
	var herb_pick: Array = _pick_specialty_herb(gd, factory, rng, elems, max_rarity, used_herbs)
	if not (herb_pick[0] as Dictionary).is_empty():
		var h_item: Dictionary = herb_pick[0] as Dictionary
		used_herbs[str(h_item.get("template", ""))] = true
		out.append(_make_treasury_entry(gd, factory, tcfg, sid, season_idx, out.size(), "specialty_herb", h_item, int(herb_pick[1]), sect, db))

	# Slot 2: Cleansing / respec pill
	var pill_pool: Array = []
	for raw_p in Array(tcfg.get("cleansing_pills", [])):
		if not (raw_p is Dictionary):
			continue
		var pd: Dictionary = raw_p as Dictionary
		var pid: String = str(pd.get("id", ""))
		if pid != "" and int(pd.get("min_institutions", 0)) <= inst_lv and not gd.recipe(pid).is_empty():
			pill_pool.append(pd)
	if not pill_pool.is_empty():
		var chosen_p: Dictionary = pill_pool[rng.randi() % pill_pool.size()] as Dictionary
		var p_item: Dictionary = factory.pill(
			str(chosen_p.get("id", "")), int(chosen_p.get("quality", 1)), int(chosen_p.get("qty", 1))
		)
		var p_rar: int = clampi(1 + int(chosen_p.get("min_institutions", 0)), 1, 5)
		out.append(_make_treasury_entry(gd, factory, tcfg, sid, season_idx, out.size(), "cleansing_pill", p_item, p_rar, sect, db))

	# Slot 3: Refining material
	var mat_pick: Array = _pick_refining_material(gd, factory, rng, elems, arch, max_rarity, used_mats)
	if not (mat_pick[0] as Dictionary).is_empty():
		var m_item: Dictionary = mat_pick[0] as Dictionary
		used_mats[str(m_item.get("template", ""))] = true
		out.append(_make_treasury_entry(gd, factory, tcfg, sid, season_idx, out.size(), "refining_material", m_item, int(mat_pick[1]), sect, db))

	# Slot 4: Breakthrough sub-ingredient (guaranteed whenever target_slots >= 4; never breakthrough main herbs)
	if out.size() < target_slots:
		var barred_bt: Dictionary = {}
		for bh in Market.breakthrough_main_herbs(gd):
			barred_bt[str(bh)] = true
		var bt_pool: Array = []
		for raw_b in Array(tcfg.get("breakthrough_sub_ingredients", [])):
			if not (raw_b is Dictionary):
				continue
			var bd: Dictionary = raw_b as Dictionary
			var bhid: String = str(bd.get("herb_id", ""))
			if (
				bhid != ""
				and not barred_bt.has(bhid)
				and int(bd.get("min_institutions", 0)) <= inst_lv
				and not gd.herb(bhid).is_empty()
			):
				bt_pool.append(bd)
		if not bt_pool.is_empty():
			var chosen_b: Dictionary = bt_pool[rng.randi() % bt_pool.size()] as Dictionary
			var bhid: String = str(chosen_b.get("herb_id", ""))
			var b_item: Dictionary = factory.herb(bhid, float(chosen_b.get("age", 10.0)))
			used_herbs[bhid] = true
			var b_rar: int = int(gd.herb(bhid).get("rarity", 2))
			out.append(_make_treasury_entry(gd, factory, tcfg, sid, season_idx, out.size(), "breakthrough_ingredient", b_item, b_rar, sect, db))

	# Slot 5 (high-institution / great sects): Element purity pill matching sect lineage, or second specialty herb
	if out.size() < target_slots:
		var ep_map: Dictionary = Dictionary(tcfg.get("element_purity_pills", {}))
		var ep_cands: Array = []
		for e in elems:
			var epid: String = str(ep_map.get(str(e), ""))
			if epid != "" and not gd.recipe(epid).is_empty():
				ep_cands.append(epid)
		if not ep_cands.is_empty():
			var epid: String = str(ep_cands[rng.randi() % ep_cands.size()])
			var ep_item: Dictionary = factory.pill(epid, 1, 1)
			out.append(_make_treasury_entry(gd, factory, tcfg, sid, season_idx, out.size(), "cleansing_pill", ep_item, 3, sect, db))
		else:
			var h2: Array = _pick_specialty_herb(gd, factory, rng, elems, max_rarity, used_herbs)
			if not (h2[0] as Dictionary).is_empty():
				used_herbs[str((h2[0] as Dictionary).get("template", ""))] = true
				out.append(_make_treasury_entry(gd, factory, tcfg, sid, season_idx, out.size(), "specialty_herb", h2[0] as Dictionary, int(h2[1]), sect, db))

	# Slot 6 (top-tier great sects): Second refining material
	if out.size() < target_slots:
		var m2: Array = _pick_refining_material(gd, factory, rng, elems, arch, max_rarity, used_mats)
		if not (m2[0] as Dictionary).is_empty():
			out.append(_make_treasury_entry(gd, factory, tcfg, sid, season_idx, out.size(), "refining_material", m2[0] as Dictionary, int(m2[1]), sect, db))

	return out
