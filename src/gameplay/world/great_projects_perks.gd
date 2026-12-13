extends RefCounted
## All 10 signature landmark perks and structured UI breakdown queries for [GreatProjects].

const _Catalog := preload("res://src/gameplay/world/great_projects_catalog.gd")
const _Sim := preload("res://src/gameplay/world/great_projects_sim.gd")

const _MOUNTAIN_BIOMES := {
	"high_mountain": true,
	"high mountain": true,
	"mountain": true,
	"mountains": true,
	"karst": true,
	"highland": true,
	"highlands": true,
	"gorge": true,
	"canyon": true,
	"cliff": true,
	"peak": true,
	"alpine": true,
}
const _BASE_ELEMENTS := ["moc", "hoa", "tho", "kim", "thuy"]


## Formula F4: `L_eff(per_stage, s, R) = per_stage * (s + ln(1 + R))`.
static func l_eff(per_stage: float, s: int, r: int = 0) -> float:
	return 0.0 if (s <= 0 or per_stage <= 0.0) else per_stage * (float(s) + log(1.0 + float(maxi(0, r))))


## Formula F4: effective scale argument `E = s_eff + ln(1 + R_eff)`.
static func eff_scale_e(gd: GameData, rec: Dictionary) -> float:
	var s_eff: int = _Catalog.effective_stage(rec)
	return 0.0 if s_eff <= 0 else float(s_eff) + log(1.0 + float(_Catalog.effective_refinement(gd, rec)))


## Formula F4: hyperbolic reduction multiplier `H_red(x, c) = 1 / (1 + c * x)`.
static func h_red(x: float, c: float) -> float:
	return 1.0 if (x <= 0.0 or c <= 0.0) else 1.0 / (1.0 + c * x)


## Formula F4: asymptotic bounded cap bonus `A_cap`.
static func a_cap(is_complete: bool, r: int, m_asym: float, c_a: float = 0.5) -> float:
	if not is_complete or m_asym <= 0.0 or c_a <= 0.0:
		return 0.0
	var z: float = c_a * float(1 + maxi(0, r))
	return m_asym * (z / (1.0 + z))


## Formula F4: divide-the-miss probability/fit lift `D_miss(p, c_m, x)`.
static func d_miss(p: float, c_m: float, x: float) -> float:
	var p_clamped: float = clampf(p, 0.0, 1.0)
	return p_clamped if (x <= 0.0 or c_m <= 0.0) else clampf(1.0 - (1.0 - p_clamped) / (1.0 + c_m * x), 0.0, 1.0)


## Lightweight O(K) revision signature across all standing Great Projects.
static func state_signature(db: WorldDB) -> int:
	if db == null or db.count(_Catalog.TABLE) == 0:
		return 0
	var sig: int = db.count(_Catalog.TABLE) * 1000003
	for rec_v in db.all(_Catalog.TABLE):
		if not (rec_v is Dictionary):
			continue
		var rec: Dictionary = rec_v as Dictionary
		var st_code: int = (
			1
			if str(rec.get("standing_state", "")) == _Catalog.STANDING_INTACT
			else (2 if str(rec.get("standing_state", "")) == _Catalog.STANDING_DAMAGED else 0)
		)
		sig = (
			(
				sig * 33
				+ (
					(int(rec.get("stage", 0)) * 31 + int(rec.get("refinement", 0)) * 7 + st_code)
					^ str(rec.get("place_id", "")).hash()
				)
			)
			& 0x7fffffff
		)
	return sig


static func _vid_of(province_or_id: Variant) -> String:
	return str((province_or_id as Dictionary).get("id", "")) if province_or_id is Dictionary else str(province_or_id)


static func _resolve_rec(
	gd: GameData, db: WorldDB, place_or_id: Variant, expected_kind: String = "", require_perk: bool = false
) -> Dictionary:
	if gd == null or db == null or db.count(_Catalog.TABLE) == 0:
		return {}
	var place: Dictionary = _Catalog.resolve_place(db, place_or_id)
	if place.is_empty():
		return {}
	var rec: Dictionary = _Catalog.place_record(db, str(place.get("id", "")))
	if rec.is_empty() or (expected_kind != "" and str(rec.get("kind", "")) != expected_kind):
		return {}
	if require_perk and not _Catalog.is_perk_active(gd, rec):
		return {}
	return rec


static func _min_prov_hred(
	gd: GameData, db: WorldDB, vid: String, kind: String, sec: String, key: String, def_c: float, require_perk: bool
) -> float:
	if gd == null or db == null or vid == "" or db.count(_Catalog.TABLE) == 0:
		return 1.0
	var c_val: float = float(Dictionary(_Catalog.kind_def(gd, kind).get(sec, {})).get(key, def_c))
	var best: float = 1.0
	for rec_v in db.all(_Catalog.TABLE):
		if not (rec_v is Dictionary):
			continue
		var rec: Dictionary = rec_v as Dictionary
		if str(rec.get("province_id", "")) != vid or str(rec.get("kind", "")) != kind:
			continue
		if require_perk:
			if not _Catalog.is_perk_active(gd, rec):
				continue
			best = minf(best, h_red(float(1 + _Catalog.effective_refinement(gd, rec)), c_val))
		else:
			var e_val: float = eff_scale_e(gd, rec)
			if e_val > 0.0:
				best = minf(best, h_red(e_val, c_val))
	return best


static func _max_region_leff(
	gd: GameData, db: WorldDB, region_id: String, kind: String, key: String, def_v: float
) -> float:
	if gd == null or db == null or region_id == "" or db.count(_Catalog.TABLE) == 0:
		return 0.0
	var per_v: float = float(Dictionary(_Catalog.kind_def(gd, kind).get("per_stage", {})).get(key, def_v))
	var best: float = 0.0
	for rec_v in db.all(_Catalog.TABLE):
		if not (rec_v is Dictionary):
			continue
		var rec: Dictionary = rec_v as Dictionary
		if str(rec.get("kind", "")) != kind:
			continue
		var s_eff: int = _Catalog.effective_stage(rec)
		if s_eff > 0 and _Catalog.record_region_id(db, rec) == region_id:
			best = maxf(best, l_eff(per_v, s_eff, _Catalog.effective_refinement(gd, rec)))
	return best


## Evaluates Formula F5 gates for a per-stage active lever (`effective_stage >= 1`).
static func access_check_lever(gd: GameData, db: WorldDB, player: Character, place_or_id: Variant) -> Dictionary:
	return _Sim.access_check(gd, db, player, place_or_id, false)


## Checks whether an active Signature Landmark Perk at [param place_or_id] is usable for [param player].
static func is_active_perk_enabled(
	gd: GameData,
	db: WorldDB,
	player: Character,
	place_or_id: Variant,
	expected_kind: String = "",
	require_toggle_for_paid: bool = true
) -> Dictionary:
	if gd == null or db == null or db.count(_Catalog.TABLE) == 0:
		return {
			"ok": false,
			"active": false,
			"fee": 0,
			"holder_id": "",
			"access_tier": "none",
			"reason": "no_project",
			"refinement": 0,
			"stage": 0,
			"kind": "",
			"place_id": ""
		}
	var place: Dictionary = _Catalog.resolve_place(db, place_or_id)
	if place.is_empty():
		return {
			"ok": false,
			"active": false,
			"fee": 0,
			"holder_id": "",
			"access_tier": "none",
			"reason": "missing_place",
			"refinement": 0,
			"stage": 0,
			"kind": "",
			"place_id": ""
		}
	var pid: String = str(place.get("id", ""))
	var rec: Dictionary = _Catalog.place_record(db, pid)
	if rec.is_empty():
		return {
			"ok": false,
			"active": false,
			"fee": 0,
			"holder_id": "",
			"access_tier": "none",
			"reason": "no_project",
			"refinement": 0,
			"stage": 0,
			"kind": "",
			"place_id": pid
		}
	var kind: String = str(rec.get("kind", ""))
	if expected_kind != "" and kind != expected_kind:
		return {
			"ok": false,
			"active": false,
			"fee": 0,
			"holder_id": "",
			"access_tier": "none",
			"reason": "wrong_kind",
			"refinement": 0,
			"stage": 0,
			"kind": kind,
			"place_id": pid
		}
	var s_eff: int = _Catalog.effective_stage(rec)
	if not _Catalog.is_perk_active(gd, rec):
		return {
			"ok": false,
			"active": false,
			"fee": 0,
			"holder_id": "",
			"access_tier": "locked",
			"reason": "monument_incomplete",
			"refinement": 0,
			"stage": s_eff,
			"kind": kind,
			"place_id": pid
		}
	var chk: Dictionary = _Sim.access_check(gd, db, player, place)
	var r_eff: int = _Catalog.effective_refinement(gd, rec)
	if not bool(chk.get("ok", false)):
		return {
			"ok": false,
			"active": false,
			"fee": 0,
			"holder_id": str(chk.get("holder_id", "")),
			"access_tier": str(chk.get("access_tier", "refused")),
			"reason": str(chk.get("reason", "refused")),
			"refinement": r_eff,
			"stage": s_eff,
			"kind": kind,
			"place_id": pid
		}
	var fee: int = int(chk.get("fee", 0))
	var cadence: String = str(chk.get("cadence", ""))
	if (
		require_toggle_for_paid
		and fee > 0
		and (cadence == "seasonal" or cadence == "yearly_array")
		and not (player != null and player.gp_access_toggles.has(pid))
	):
		return {
			"ok": true,
			"active": false,
			"fee": fee,
			"holder_id": str(chk.get("holder_id", "")),
			"access_tier": str(chk.get("access_tier", "outsider")),
			"reason": "pass_not_enabled",
			"refinement": r_eff,
			"stage": s_eff,
			"kind": kind,
			"place_id": pid
		}
	return {
		"ok": true,
		"active": true,
		"fee": fee,
		"holder_id": str(chk.get("holder_id", "")),
		"access_tier": str(chk.get("access_tier", "")),
		"reason": "",
		"refinement": r_eff,
		"stage": s_eff,
		"kind": kind,
		"place_id": pid
	}


## Charges a per-use outsider access fee (`dan_lo`, `tinh_that`) via `MoneyLedger.player_pay`.
static func charge_per_use_perk_fee(
	gd: GameData,
	db: WorldDB,
	player: Character,
	place_or_id: Variant,
	expected_kind: String = "",
	allow_partial_stage: bool = false
) -> Dictionary:
	var rec: Dictionary = _resolve_rec(gd, db, place_or_id, expected_kind)
	if rec.is_empty():
		return {"ok": true, "paid": 0, "fee": 0, "holder_id": "", "access_tier": "none", "reason": ""}
	var place: Dictionary = _Catalog.resolve_place(db, place_or_id)
	var chk: Dictionary = _Sim.access_check(gd, db, player, place, not allow_partial_stage)
	if not bool(chk.get("ok", false)):
		return {
			"ok": false,
			"paid": 0,
			"fee": 0,
			"holder_id": str(chk.get("holder_id", "")),
			"access_tier": str(chk.get("access_tier", "refused")),
			"reason": str(chk.get("reason", "refused"))
		}
	var fee: int = int(chk.get("fee", 0))
	var holder_id: String = str(chk.get("holder_id", ""))
	if fee <= 0 or holder_id == "" or _Catalog.holder_kind(holder_id) != "sect":
		return {
			"ok": true,
			"paid": 0,
			"fee": 0,
			"holder_id": holder_id,
			"access_tier": str(chk.get("access_tier", "")),
			"reason": ""
		}
	if player == null or player.linh_thach < fee:
		return {
			"ok": false,
			"paid": 0,
			"fee": fee,
			"holder_id": holder_id,
			"access_tier": str(chk.get("access_tier", "outsider")),
			"reason": "insufficient_stones"
		}
	var paid: int = MoneyLedger.player_pay(db, player, "sect:" + holder_id, fee, "great_project_fee")
	return {
		"ok": paid >= fee,
		"paid": paid,
		"fee": fee,
		"holder_id": holder_id,
		"access_tier": str(chk.get("access_tier", "outsider")),
		"reason": "" if paid >= fee else "insufficient_stones"
	}


## Resolves the dominant vein element (`moc`/`hoa`/`tho`/`kim`/`thuy`) for a `linh_mach_cu`.
static func vein_element_for_place(gd: GameData, db: WorldDB, place: Dictionary, rec: Dictionary = {}) -> String:
	for cand in [str(rec.get("vein_element", "")), str(place.get("element", ""))]:
		if _BASE_ELEMENTS.has(cand):
			return cand
	var vid: String = str(place.get("province_id", ""))
	if db != null and vid != "":
		for raw_pid in Array(db.peek_record(Provinces.TABLE, vid).get("places", [])):
			var vp: Dictionary = db.peek_record("places", str(raw_pid))
			if str(vp.get("kind", "")) in ["spirit_vein", "hot_spring"]:
				var ve: String = _dominant_base_element(vp)
				if ve != "":
					return ve
	return _dominant_base_element(place)


static func _dominant_base_element(place: Dictionary) -> String:
	if place.is_empty():
		return ""
	var pe: String = str(place.get("element", ""))
	if _BASE_ELEMENTS.has(pe):
		return pe
	var qi_v: Variant = place.get("qi", null)
	if not (qi_v is Dictionary):
		return ""
	var qi: Dictionary = qi_v as Dictionary
	var src: Dictionary = (
		qi["natural"] as Dictionary
		if (qi.get("natural", null) is Dictionary and not (qi["natural"] as Dictionary).is_empty())
		else (qi["shares"] as Dictionary if qi.get("shares", null) is Dictionary else {})
	)
	var best_e: String = ""
	var best_v: float = -1.0
	for e in _BASE_ELEMENTS:
		var v: float = float(src.get(e, 0.0))
		if v > best_v:
			best_v = v
			best_e = e
	return best_e if best_v > 0.0 else ""


## Returns place-scoped Layer-2 density bonus from `tu_linh_dai_tran` (`ΔD2u`) or `linh_mach_cu` (`ΔD2p`).
static func place_density_bonus(gd: GameData, db: WorldDB, place_or_id: Variant) -> Dictionary:
	var rec: Dictionary = _resolve_rec(gd, db, place_or_id)
	if rec.is_empty():
		return {"total": 0.0, "d2u": 0.0, "d2p": 0.0, "kind": "", "label": "", "breakdown": null}
	var kind: String = str(rec.get("kind", ""))
	var s_eff: int = _Catalog.effective_stage(rec)
	if s_eff <= 0 or not (kind in ["tu_linh_dai_tran", "linh_mach_cu"]):
		return {"total": 0.0, "d2u": 0.0, "d2p": 0.0, "kind": kind, "label": "", "breakdown": null}
	var r_eff: int = _Catalog.effective_refinement(gd, rec)
	var kd: Dictionary = _Catalog.kind_def(gd, kind)
	var ps: Dictionary = Dictionary(kd.get("per_stage", {}))
	var d2u: float = l_eff(float(ps.get("density_d2u", 0.12)), s_eff, r_eff) if kind == "tu_linh_dai_tran" else 0.0
	var d2p: float = l_eff(float(ps.get("density_d2p", 0.05)), s_eff, r_eff) if kind == "linh_mach_cu" else 0.0
	var total: float = d2u + d2p
	var lbl: String = _Catalog.project_display_name(gd, rec)
	var bd := Breakdown.new("Great Project Density")
	bd.add(lbl, total)
	return {"total": total, "d2u": d2u, "d2p": d2p, "kind": kind, "label": lbl, "breakdown": bd}


## Returns `tu_linh_dai_tran` city `settled_density_cap` lift (`< +0.30`).
static func settled_cap_lift(gd: GameData, db: WorldDB, place_or_id: Variant) -> Dictionary:
	var rec: Dictionary = _resolve_rec(gd, db, place_or_id, "tu_linh_dai_tran", true)
	if rec.is_empty():
		var raw: Dictionary = _resolve_rec(gd, db, place_or_id)
		return {"lift": 0.0, "active": false, "kind": str(raw.get("kind", "")), "label": "", "breakdown": null}
	var kd: Dictionary = _Catalog.kind_def(gd, "tu_linh_dai_tran")
	var pk: Dictionary = Dictionary(kd.get("perk", {}))
	var lift: float = a_cap(
		true,
		_Catalog.effective_refinement(gd, rec),
		float(pk.get("settled_density_cap_m", 0.30)),
		float(pk.get("settled_density_cap_c", 0.5))
	)
	var lbl: String = str(kd.get("perk_name_en", "Qi Spiral Convergence"))
	var bd := Breakdown.new("Settled Density Cap Lift")
	bd.add(lbl, lift)
	return {"lift": lift, "active": true, "kind": "tu_linh_dai_tran", "label": lbl, "breakdown": bd}


## Returns `linh_mach_cu` vein element share push `Δs_2 = +5 * (s + ln(1+R))`.
static func place_element_push(gd: GameData, db: WorldDB, place_or_id: Variant) -> Dictionary:
	var rec: Dictionary = _resolve_rec(gd, db, place_or_id, "linh_mach_cu")
	if rec.is_empty():
		return {"element": "", "push": 0.0, "kind": "", "label": ""}
	var s_eff: int = _Catalog.effective_stage(rec)
	var elem: String = vein_element_for_place(gd, db, _Catalog.resolve_place(db, place_or_id), rec) if s_eff > 0 else ""
	if s_eff <= 0 or elem == "":
		return {"element": "", "push": 0.0, "kind": "linh_mach_cu", "label": ""}
	var kd: Dictionary = _Catalog.kind_def(gd, "linh_mach_cu")
	var push: float = l_eff(
		float(Dictionary(kd.get("per_stage", {})).get("vein_element_push", 5.0)),
		s_eff,
		_Catalog.effective_refinement(gd, rec)
	)
	return {"element": elem, "push": push, "kind": "linh_mach_cu", "label": str(kd.get("name_en", "Vein Canal"))}


## Returns `tu_linh_dai_tran` Layer-1 yearly `Tụ Linh Trận` upkeep multiplier (F5-gated).
static func layer1_array_upkeep_mult(gd: GameData, db: WorldDB, player: Character, place_or_id: Variant) -> Dictionary:
	var st: Dictionary = is_active_perk_enabled(gd, db, player, place_or_id, "tu_linh_dai_tran", true)
	if not bool(st.active):
		return {
			"mult": 1.0,
			"active": false,
			"min_upkeep": 1,
			"fee": int(st.fee),
			"access_tier": str(st.access_tier),
			"label": "",
			"breakdown": null
		}
	var kd: Dictionary = _Catalog.kind_def(gd, "tu_linh_dai_tran")
	var pk: Dictionary = Dictionary(kd.get("perk", {}))
	var mult: float = h_red(float(1 + int(st.refinement)), float(pk.get("layer1_array_upkeep_c", 0.20)))
	var lbl: String = str(kd.get("perk_name_en", "Qi Spiral Convergence"))
	var bd := Breakdown.new("Tụ Linh Trận Yearly Upkeep")
	bd.base("Base upkeep multiplier", 1.0)
	bd.mul(lbl, mult)
	return {
		"mult": mult,
		"active": true,
		"min_upkeep": maxi(1, int(pk.get("layer1_array_upkeep_min", 1))),
		"fee": int(st.fee),
		"access_tier": str(st.access_tier),
		"label": lbl,
		"breakdown": bd
	}


## Applies `linh_mach_cu` Living Vein Irrigation divide-the-miss `D_miss` at [param place_or_id].
static func herb_fit_apply(
	gd: GameData, db: WorldDB, place_or_id: Variant, base_fit: float, herb_element: String = ""
) -> Dictionary:
	var bf: float = clampf(base_fit, 0.0, 1.0)
	var rec: Dictionary = _resolve_rec(gd, db, place_or_id, "linh_mach_cu", true)
	if rec.is_empty():
		return {"fit": bf, "base_fit": bf, "active": false, "vein_element": "", "label": "", "breakdown": null}
	var ve: String = vein_element_for_place(gd, db, _Catalog.resolve_place(db, place_or_id), rec)
	if herb_element != "" and ve != "" and herb_element != ve:
		return {"fit": bf, "base_fit": bf, "active": false, "vein_element": ve, "label": "", "breakdown": null}
	var kd: Dictionary = _Catalog.kind_def(gd, "linh_mach_cu")
	var fit_p: float = d_miss(
		bf,
		float(Dictionary(kd.get("perk", {})).get("herb_fit_cm", 0.25)),
		float(1 + _Catalog.effective_refinement(gd, rec))
	)
	var lbl: String = str(kd.get("perk_name_en", "Living Vein Irrigation"))
	var bd := Breakdown.new("Herb Fit")
	bd.base("Base herb fit", bf)
	bd.add(lbl, fit_p - bf)
	return {"fit": fit_p, "base_fit": bf, "active": true, "vein_element": ve, "label": lbl, "breakdown": bd}


## Returns `linh_mach_cu` excess reserve drain multiplier for [param site_kind] (`1.0` for `linh_thach`).
static func reserve_drain_mult(gd: GameData, db: WorldDB, province_or_id: Variant, site_kind: String) -> float:
	if gd == null or db == null or db.count(_Catalog.TABLE) == 0:
		return 1.0
	var excl: Array = Array(
		Dictionary(_Catalog.kind_def(gd, "linh_mach_cu").get("perk", {})).get("exclude_site_kinds", ["linh_thach"])
	)
	if site_kind == "linh_thach" or _Catalog.str_array_has(excl, site_kind):
		return 1.0
	return _min_prov_hred(gd, db, _vid_of(province_or_id), "linh_mach_cu", "perk", "reserve_drain_c", 0.25, true)


## Batch O(K) map `province_id -> non-linh_thach reserve drain multiplier`.
static func reserve_drain_by_province(gd: GameData, db: WorldDB) -> Dictionary:
	var out := {}
	if gd == null or db == null or db.count(_Catalog.TABLE) == 0:
		return out
	var c_drain: float = float(
		Dictionary(_Catalog.kind_def(gd, "linh_mach_cu").get("perk", {})).get("reserve_drain_c", 0.25)
	)
	for rec_v in db.all(_Catalog.TABLE):
		if not (rec_v is Dictionary):
			continue
		var rec: Dictionary = rec_v as Dictionary
		if str(rec.get("kind", "")) != "linh_mach_cu" or not _Catalog.is_perk_active(gd, rec):
			continue
		var vid: String = str(rec.get("province_id", ""))
		if vid == "":
			continue
		var m: float = h_red(float(1 + _Catalog.effective_refinement(gd, rec)), c_drain)
		if not out.has(vid) or m < float(out[vid]):
			out[vid] = m
	return out


## Sums additive `linh_dien` province herb output and mortal population capacity.
static func province_herb_out_and_cap(gd: GameData, db: WorldDB, province_or_id: Variant) -> Dictionary:
	var vid: String = _vid_of(province_or_id)
	if gd == null or db == null or vid == "" or db.count(_Catalog.TABLE) == 0:
		return {"herb_out": 0.0, "cap_b": 0.0, "breakdown": null}
	var kd: Dictionary = _Catalog.kind_def(gd, "linh_dien")
	var ps: Dictionary = Dictionary(kd.get("per_stage", {}))
	var per_herb: float = float(ps.get("herb_out", 150.0))
	var per_cap: float = float(ps.get("cap_b", 0.04))
	var herb_out: float = 0.0
	var cap_b: float = 0.0
	for rec_v in db.all(_Catalog.TABLE):
		if not (rec_v is Dictionary):
			continue
		var rec: Dictionary = rec_v as Dictionary
		if str(rec.get("province_id", "")) != vid or str(rec.get("kind", "")) != "linh_dien":
			continue
		var s_eff: int = _Catalog.effective_stage(rec)
		if s_eff <= 0:
			continue
		var r_eff: int = _Catalog.effective_refinement(gd, rec)
		herb_out += l_eff(per_herb, s_eff, r_eff)
		cap_b += l_eff(per_cap, s_eff, r_eff)
	var bd: Breakdown = null
	if herb_out > 0.0:
		bd = Breakdown.new("Spirit Field Terraces (Linh Điền)")
		bd.add(str(kd.get("name_en", "Spirit Field Terraces")), herb_out)
	return {"herb_out": herb_out, "cap_b": cap_b, "breakdown": bd}


## Sums additive `infra[gp]` across `thien_the`, `thuong_hoi_quan`, and `hai_de`.
static func province_infra_bonus(gd: GameData, db: WorldDB, province_or_id: Variant) -> float:
	var vid: String = _vid_of(province_or_id)
	if gd == null or db == null or vid == "" or db.count(_Catalog.TABLE) == 0:
		return 0.0
	var total: float = 0.0
	for rec_v in db.all(_Catalog.TABLE):
		if not (rec_v is Dictionary):
			continue
		var rec: Dictionary = rec_v as Dictionary
		var s_eff: int = _Catalog.effective_stage(rec)
		if s_eff <= 0 or str(rec.get("province_id", "")) != vid:
			continue
		var per_inf: float = float(
			Dictionary(_Catalog.kind_def(gd, str(rec.get("kind", ""))).get("per_stage", {})).get("infra", 0.0)
		)
		if per_inf > 0.0:
			total += l_eff(per_inf, s_eff, _Catalog.effective_refinement(gd, rec))
	return total


## Batch O(K) province bonus maps `{infra, cap_b, herb_out}`.
static func province_flow_maps(gd: GameData, db: WorldDB) -> Dictionary:
	var infra_map := {}
	var capb_map := {}
	var herb_map := {}
	if gd == null or db == null or db.count(_Catalog.TABLE) == 0:
		return {"infra": infra_map, "cap_b": capb_map, "herb_out": herb_map}
	for rec_v in db.all(_Catalog.TABLE):
		if not (rec_v is Dictionary):
			continue
		var rec: Dictionary = rec_v as Dictionary
		var s_eff: int = _Catalog.effective_stage(rec)
		var vid: String = str(rec.get("province_id", ""))
		if s_eff <= 0 or vid == "":
			continue
		var ps: Dictionary = Dictionary(_Catalog.kind_def(gd, str(rec.get("kind", ""))).get("per_stage", {}))
		var r_eff: int = _Catalog.effective_refinement(gd, rec)
		for pair in [[infra_map, "infra"], [capb_map, "cap_b"], [herb_map, "herb_out"]]:
			var pv: float = float(ps.get(pair[1], 0.0))
			if pv > 0.0:
				(pair[0] as Dictionary)[vid] = float((pair[0] as Dictionary).get(vid, 0.0)) + l_eff(pv, s_eff, r_eff)
	return {"infra": infra_map, "cap_b": capb_map, "herb_out": herb_map}


## Returns multiplicative shock mitigation (`min` multiplier in province) for `Provinces._apply_event_hits`.
static func province_shock_mult(gd: GameData, db: WorldDB, province_or_id: Variant, event_kind: String) -> float:
	var vid: String = _vid_of(province_or_id)
	if event_kind == "raid" or event_kind == "beast_tide":
		return _min_prov_hred(gd, db, vid, "ho_thanh_dai_tran", "per_stage", "shock_c", 0.25, false)
	if event_kind == "blight":
		return _min_prov_hred(gd, db, vid, "linh_dien", "perk", "blight_c", 0.40, true)
	return 1.0


static func _active_acap_mult(
	gd: GameData,
	db: WorldDB,
	player: Character,
	place_or_id: Variant,
	kind: String,
	m_key: String,
	def_m: float,
	c_key: String,
	def_c: float,
	def_lbl: String,
	bd_title: String,
	base_lbl: String
) -> Dictionary:
	var st: Dictionary = is_active_perk_enabled(gd, db, player, place_or_id, kind, true)
	if not bool(st.active):
		return {
			"mult": 1.0,
			"bonus": 0.0,
			"active": false,
			"fee": int(st.fee),
			"access_tier": str(st.access_tier),
			"label": "",
			"breakdown": null
		}
	var kd: Dictionary = _Catalog.kind_def(gd, kind)
	var pk: Dictionary = Dictionary(kd.get("perk", {}))
	var bonus: float = a_cap(true, int(st.refinement), float(pk.get(m_key, def_m)), float(pk.get(c_key, def_c)))
	var mult: float = 1.0 + bonus
	var lbl: String = str(kd.get("perk_name_en", def_lbl))
	var bd := Breakdown.new(bd_title)
	bd.base(base_lbl, 1.0)
	bd.mul(lbl, mult)
	return {
		"mult": mult,
		"bonus": bonus,
		"active": true,
		"fee": int(st.fee),
		"access_tier": str(st.access_tier),
		"label": lbl,
		"breakdown": bd
	}


## Returns `linh_dien` Century Terrace direct `Δage` multiplier (F5-gated).
static func private_field_age_mult(gd: GameData, db: WorldDB, player: Character, place_or_id: Variant) -> Dictionary:
	return _active_acap_mult(
		gd,
		db,
		player,
		place_or_id,
		"linh_dien",
		"field_age_m",
		0.10,
		"field_age_c",
		0.5,
		"Century Terrace Microclimate",
		"Private Spirit Field Aging",
		"Base aging multiplier"
	)


## True if [param biome_name] is a mountain/karst/highland/gorge biome eligible for `thien_the`.
static func is_mountain_biome(biome_name: String) -> bool:
	var n: String = biome_name.strip_edges().to_lower()
	return _MOUNTAIN_BIOMES.has(n) or _MOUNTAIN_BIOMES.has(n.replace("_", " "))


## Returns `thien_the` terrain cost multiplier `H_red(E, 0.15)` for mountain biomes.
static func travel_terrain_mult(gd: GameData, db: WorldDB, province_or_id: Variant, biome_name: String) -> float:
	if not is_mountain_biome(biome_name):
		return 1.0
	return _min_prov_hred(gd, db, _vid_of(province_or_id), "thien_the", "per_stage", "terrain_cost_c", 0.15, false)


## Returns `thien_the` province encounter hazard multiplier `H_red(1 + R, 0.30)`.
static func travel_hazard_mult(gd: GameData, db: WorldDB, province_or_id: Variant) -> float:
	return _min_prov_hred(gd, db, _vid_of(province_or_id), "thien_the", "perk", "hazard_c", 0.30, true)


## Returns `thien_the` arrival leftover-season cultivation multiplier at destination.
static func travel_arrival_eta_mult(gd: GameData, db: WorldDB, place_or_id: Variant) -> Dictionary:
	var rec: Dictionary = _resolve_rec(gd, db, place_or_id, "thien_the", true)
	if rec.is_empty():
		return {"mult": 1.0, "bonus": 0.0, "active": false, "label": "", "breakdown": null}
	var kd: Dictionary = _Catalog.kind_def(gd, "thien_the")
	var pk: Dictionary = Dictionary(kd.get("perk", {}))
	var bonus: float = a_cap(
		true,
		_Catalog.effective_refinement(gd, rec),
		float(pk.get("arrival_eta_m", 0.20)),
		float(pk.get("arrival_eta_c", 0.5))
	)
	var mult: float = 1.0 + bonus
	var lbl: String = str(kd.get("perk_name_en", "Lantern Sky-Bridge Waystation"))
	var bd := Breakdown.new("Arrival Cultivation Efficiency")
	bd.base("Base efficiency", 1.0)
	bd.mul(lbl, mult)
	return {"mult": mult, "bonus": bonus, "active": true, "label": lbl, "breakdown": bd}


## Returns `hai_de` coastal/river port route time and storm hazard multipliers.
static func port_route_mult(gd: GameData, db: WorldDB, province_or_place_id: Variant) -> Dictionary:
	if gd == null or db == null or db.count(_Catalog.TABLE) == 0:
		return {"time_mult": 1.0, "hazard_mult": 1.0, "active": false}
	var vid: String = ""
	var pid: String = ""
	if province_or_place_id is Dictionary:
		var d: Dictionary = province_or_place_id as Dictionary
		if d.has("province_id"):
			vid = str(d.get("province_id", ""))
			pid = str(d.get("id", ""))
		else:
			vid = str(d.get("id", ""))
	else:
		var s_id: String = str(province_or_place_id)
		var p_rec: Dictionary = db.peek_record("places", s_id)
		if not p_rec.is_empty():
			pid = s_id
			vid = str(p_rec.get("province_id", ""))
		else:
			vid = s_id
	var kd: Dictionary = _Catalog.kind_def(gd, "hai_de")
	var c_sp: float = float(Dictionary(kd.get("per_stage", {})).get("port_speed_c", 0.12))
	var c_hz: float = float(Dictionary(kd.get("perk", {})).get("port_hazard_c", 0.35))
	var best_t: float = 1.0
	var best_h: float = 1.0
	for rec_v in db.all(_Catalog.TABLE):
		if not (rec_v is Dictionary):
			continue
		var rec: Dictionary = rec_v as Dictionary
		if str(rec.get("kind", "")) != "hai_de":
			continue
		if not (
			(vid != "" and str(rec.get("province_id", "")) == vid)
			or (pid != "" and str(rec.get("place_id", "")) == pid)
		):
			continue
		var e_val: float = eff_scale_e(gd, rec)
		if e_val > 0.0:
			best_t = minf(best_t, h_red(e_val, c_sp))
		if _Catalog.is_perk_active(gd, rec):
			best_h = minf(best_h, h_red(float(1 + _Catalog.effective_refinement(gd, rec)), c_hz))
	return {"time_mult": best_t, "hazard_mult": best_h, "active": best_t < 1.0 or best_h < 1.0}


## Batch O(K) travel modifier lookup keyed by `province_id` and `region_id` for `Travel.plan`.
static func travel_modifier_maps(gd: GameData, db: WorldDB) -> Dictionary:
	var by_prov := {}
	var by_reg := {}
	if gd == null or db == null or db.count(_Catalog.TABLE) == 0:
		return {"by_prov": by_prov, "by_reg": by_reg}
	var tt_kd: Dictionary = _Catalog.kind_def(gd, "thien_the")
	var hd_kd: Dictionary = _Catalog.kind_def(gd, "hai_de")
	var c_tc: float = float(Dictionary(tt_kd.get("per_stage", {})).get("terrain_cost_c", 0.15))
	var c_thz: float = float(Dictionary(tt_kd.get("perk", {})).get("hazard_c", 0.30))
	var c_ps: float = float(Dictionary(hd_kd.get("per_stage", {})).get("port_speed_c", 0.12))
	var c_phz: float = float(Dictionary(hd_kd.get("perk", {})).get("port_hazard_c", 0.35))
	for rec_v in db.all(_Catalog.TABLE):
		if not (rec_v is Dictionary):
			continue
		var rec: Dictionary = rec_v as Dictionary
		var kind: String = str(rec.get("kind", ""))
		if kind != "thien_the" and kind != "hai_de":
			continue
		var e_val: float = eff_scale_e(gd, rec)
		if e_val <= 0.0:
			continue
		var vid: String = str(rec.get("province_id", ""))
		var place: Dictionary = db.peek_record("places", str(rec.get("place_id", "")))
		var rid: String = str(place.get("region_id", ""))
		if vid == "" and not place.is_empty():
			vid = str(place.get("province_id", ""))
		var complete: bool = _Catalog.is_perk_active(gd, rec)
		var r_eff: int = _Catalog.effective_refinement(gd, rec)
		var entry: Dictionary = by_prov.get(
			vid, {"terrain_mult": 1.0, "hazard_mult": 1.0, "port_time_mult": 1.0, "port_hazard_mult": 1.0}
		)
		if kind == "thien_the":
			entry["terrain_mult"] = minf(float(entry["terrain_mult"]), h_red(e_val, c_tc))
			if complete:
				entry["hazard_mult"] = minf(float(entry["hazard_mult"]), h_red(float(1 + r_eff), c_thz))
		else:
			entry["port_time_mult"] = minf(float(entry["port_time_mult"]), h_red(e_val, c_ps))
			if complete:
				entry["port_hazard_mult"] = minf(float(entry["port_hazard_mult"]), h_red(float(1 + r_eff), c_phz))
		if vid != "":
			by_prov[vid] = entry
		if rid != "":
			var r_ent: Dictionary = by_reg.get(
				rid, {"terrain_mult": 1.0, "hazard_mult": 1.0, "port_time_mult": 1.0, "port_hazard_mult": 1.0}
			)
			for k_m in ["terrain_mult", "hazard_mult", "port_time_mult", "port_hazard_mult"]:
				r_ent[k_m] = minf(float(r_ent[k_m]), float(entry[k_m]))
			by_reg[rid] = r_ent
	return {"by_prov": by_prov, "by_reg": by_reg}


## Returns `hai_de` Formula F water/port market-link transport threshold `τ` multiplier.
static func water_link_tau_mult(gd: GameData, db: WorldDB, market_a_id: String, market_b_id: String) -> float:
	if gd == null or db == null or db.count(_Catalog.TABLE) == 0:
		return 1.0
	var c_tau: float = float(Dictionary(_Catalog.kind_def(gd, "hai_de").get("perk", {})).get("water_tau_c", 0.25))
	var regs := {}
	for mid in [market_a_id, market_b_id]:
		if mid == "":
			continue
		var m_regs: Variant = db.peek_record(WorldEconomy.TABLE, mid).get("regions", null)
		if m_regs is Dictionary:
			for rid in (m_regs as Dictionary).keys():
				regs[str(rid)] = true
	if regs.is_empty():
		return 1.0
	var best: float = 1.0
	for rec_v in db.all(_Catalog.TABLE):
		if not (rec_v is Dictionary):
			continue
		var rec: Dictionary = rec_v as Dictionary
		if str(rec.get("kind", "")) != "hai_de" or not _Catalog.is_perk_active(gd, rec):
			continue
		if regs.has(_Catalog.record_region_id(db, rec)):
			best = minf(best, h_red(float(1 + _Catalog.effective_refinement(gd, rec)), c_tau))
	return best


## Returns `thuong_hoi_quan` Trade-level equivalent (`max` in [param region_id]).
static func region_trade_equiv(gd: GameData, db: WorldDB, region_id: String) -> float:
	return _max_region_leff(gd, db, region_id, "thuong_hoi_quan", "trade_equiv", 0.5)


## Returns `thuong_hoi_quan` Trade-level equivalent (`max` across regions served by [param market_rec]).
static func market_trade_equiv(gd: GameData, db: WorldDB, market_rec: Dictionary) -> float:
	if gd == null or db == null or market_rec.is_empty() or db.count(_Catalog.TABLE) == 0:
		return 0.0
	var regs_v: Variant = market_rec.get("regions", null)
	if not (regs_v is Dictionary):
		return 0.0
	var best: float = 0.0
	for rid in (regs_v as Dictionary).keys():
		best = maxf(best, region_trade_equiv(gd, db, str(rid)))
	return best


## Sums additive `ho_thanh_dai_tran` Military-level equivalent into province `safe_v`.
static func province_military_safe_equiv(gd: GameData, db: WorldDB, province_or_id: Variant) -> float:
	var vid: String = _vid_of(province_or_id)
	if gd == null or db == null or vid == "" or db.count(_Catalog.TABLE) == 0:
		return 0.0
	var per_mil: float = float(
		Dictionary(_Catalog.kind_def(gd, "ho_thanh_dai_tran").get("per_stage", {})).get("military_equiv", 0.5)
	)
	var total: float = 0.0
	for rec_v in db.all(_Catalog.TABLE):
		if not (rec_v is Dictionary):
			continue
		var rec: Dictionary = rec_v as Dictionary
		if str(rec.get("province_id", "")) != vid or str(rec.get("kind", "")) != "ho_thanh_dai_tran":
			continue
		var s_eff: int = _Catalog.effective_stage(rec)
		if s_eff > 0:
			total += l_eff(per_mil, s_eff, _Catalog.effective_refinement(gd, rec))
	return total


## Returns `ho_thanh_dai_tran` Military-level equivalent for [param region_id] (`max` of province sums).
static func region_military_safe_equiv(gd: GameData, db: WorldDB, region_id: String) -> float:
	if gd == null or db == null or region_id == "" or db.count(_Catalog.TABLE) == 0:
		return 0.0
	var per_mil: float = float(
		Dictionary(_Catalog.kind_def(gd, "ho_thanh_dai_tran").get("per_stage", {})).get("military_equiv", 0.5)
	)
	var by_prov := {}
	for rec_v in db.all(_Catalog.TABLE):
		if not (rec_v is Dictionary):
			continue
		var rec: Dictionary = rec_v as Dictionary
		var s_eff: int = _Catalog.effective_stage(rec)
		if (
			s_eff <= 0
			or str(rec.get("kind", "")) != "ho_thanh_dai_tran"
			or _Catalog.record_region_id(db, rec) != region_id
		):
			continue
		var vid: String = str(rec.get("province_id", ""))
		by_prov[vid] = float(by_prov.get(vid, 0.0)) + l_eff(per_mil, s_eff, _Catalog.effective_refinement(gd, rec))
	var best: float = 0.0
	for v_val in by_prov.values():
		best = maxf(best, float(v_val))
	return best


## Returns `thuong_hoi_quan` Guild Broker Exchange VIP terms at [param place_or_id] (F5-gated).
static func market_vip_terms(gd: GameData, db: WorldDB, player: Character, place_or_id: Variant) -> Dictionary:
	var st: Dictionary = is_active_perk_enabled(gd, db, player, place_or_id, "thuong_hoi_quan", true)
	if not bool(st.active):
		return {
			"active": false,
			"dp_mult": 1.0,
			"bm_eff": -1.0,
			"universal_buy_floor": 0.84,
			"fee": int(st.fee),
			"access_tier": str(st.access_tier),
			"label": "",
			"breakdown": null
		}
	var r_eff: int = int(st.refinement)
	var kd: Dictionary = _Catalog.kind_def(gd, "thuong_hoi_quan")
	var pk: Dictionary = Dictionary(kd.get("perk", {}))
	var bm_floor: float = float(pk.get("bm_floor", 1.30))
	var bm_base: float = float(pk.get("bm_base", 1.50))
	var bm_eff: float = bm_floor + (bm_base - bm_floor) * h_red(float(1 + r_eff), float(pk.get("bm_c", 0.25)))
	var lbl: String = str(kd.get("perk_name_en", "Guild Broker Exchange"))
	var bd := Breakdown.new("VIP Broker Exchange")
	bd.base("Finished buy markup", bm_base)
	bd.add(lbl, bm_eff - bm_base)
	return {
		"active": true,
		"dp_mult": 1.0 + float(pk.get("slip_dp_c", 0.35)) * float(1 + r_eff),
		"bm_eff": bm_eff,
		"universal_buy_floor": float(pk.get("universal_buy_floor", 0.84)),
		"fee": int(st.fee),
		"access_tier": str(st.access_tier),
		"label": lbl,
		"breakdown": bd
	}


## Returns `ho_thanh_dai_tran` F8 `def` lift (`max` per region across intact completed monuments).
static func region_defense_bonus(
	gd: GameData, db: WorldDB, region_id: String, is_seat: bool = false, base_seat_def: float = 1.20
) -> Dictionary:
	var base_def: float = base_seat_def if is_seat else 1.0
	if gd == null or db == null or region_id == "" or db.count(_Catalog.TABLE) == 0:
		return {
			"bonus": 0.0, "def_mult": base_def, "base_def": base_def, "active": false, "label": "", "breakdown": null
		}
	var kd: Dictionary = _Catalog.kind_def(gd, "ho_thanh_dai_tran")
	var pk: Dictionary = Dictionary(kd.get("perk", {}))
	var m_def: float = float(pk.get("def_m", 0.08))
	var c_def: float = float(pk.get("def_c", 0.5))
	var best: float = 0.0
	for rec_v in db.all(_Catalog.TABLE):
		if not (rec_v is Dictionary):
			continue
		var rec: Dictionary = rec_v as Dictionary
		if (
			str(rec.get("kind", "")) == "ho_thanh_dai_tran"
			and _Catalog.is_perk_active(gd, rec)
			and _Catalog.record_region_id(db, rec) == region_id
		):
			best = maxf(best, a_cap(true, _Catalog.effective_refinement(gd, rec), m_def, c_def))
	var lbl: String = str(kd.get("perk_name_en", "Script-Banded Bastion Dome"))
	var bd: Breakdown = null
	if best > 0.0:
		bd = Breakdown.new("Regional Defense (F8)")
		bd.base("Seat defense" if is_seat else "Regional defense", base_def)
		bd.add(lbl, best)
	return {
		"bonus": best,
		"def_mult": base_def + best,
		"base_def": base_def,
		"active": best > 0.0,
		"label": lbl,
		"breakdown": bd
	}


## Returns `tang_kinh_cac` sect-scoped intake tier-roll bonus and Institutions equivalent.
static func sect_scripture_bonus(gd: GameData, db: WorldDB, sect_id: String) -> Dictionary:
	if gd == null or db == null or sect_id == "" or db.count(_Catalog.TABLE) == 0:
		return {"intake_tier_bonus": 0.0, "institutions_equiv": 0.0, "active": false, "breakdown": null}
	var ps: Dictionary = Dictionary(_Catalog.kind_def(gd, "tang_kinh_cac").get("per_stage", {}))
	var per_tier: float = float(ps.get("intake_tier_roll", 0.15))
	var per_inst: float = float(ps.get("institutions_equiv", 1.0))
	var best_tier: float = 0.0
	var best_inst: float = 0.0
	for rec_v in db.all(_Catalog.TABLE):
		if not (rec_v is Dictionary):
			continue
		var rec: Dictionary = rec_v as Dictionary
		var s_eff: int = _Catalog.effective_stage(rec)
		if s_eff <= 0 or str(rec.get("kind", "")) != "tang_kinh_cac":
			continue
		var place: Dictionary = db.peek_record("places", str(rec.get("place_id", "")))
		if (
			_Catalog.gp_holder(db, place, _Catalog.resolve_province(db, place, str(rec.get("province_id", ""))), rec)
			!= sect_id
		):
			continue
		var r_eff: int = _Catalog.effective_refinement(gd, rec)
		best_tier = maxf(best_tier, l_eff(per_tier, s_eff, r_eff))
		best_inst = maxf(best_inst, l_eff(per_inst, s_eff, r_eff))
	var bd: Breakdown = null
	if best_tier > 0.0 or best_inst > 0.0:
		bd = Breakdown.new("Scripture Pavilion (Tàng Kinh Các)")
		bd.add("Intake tier roll", best_tier)
	return {
		"intake_tier_bonus": best_tier,
		"institutions_equiv": best_inst,
		"active": best_tier > 0.0 or best_inst > 0.0,
		"breakdown": bd
	}


## Returns `tang_kinh_cac` Grand Archive Study Hall mastery multiplier (F5-gated).
static func study_mastery_mult(gd: GameData, db: WorldDB, player: Character, place_or_id: Variant) -> Dictionary:
	return _active_acap_mult(
		gd,
		db,
		player,
		place_or_id,
		"tang_kinh_cac",
		"mastery_m",
		0.25,
		"mastery_c",
		0.5,
		"Grand Archive Study Hall",
		"Technique Mastery Speed",
		"Base mastery multiplier"
	)


## Returns `tang_kinh_cac` extra manual/blueprint shelf slots at [param place_or_id].
static func archive_extra_slots(gd: GameData, db: WorldDB, place_or_id: Variant) -> int:
	var rec: Dictionary = _resolve_rec(gd, db, place_or_id, "tang_kinh_cac", true)
	if rec.is_empty():
		return 0
	var pk: Dictionary = Dictionary(_Catalog.kind_def(gd, "tang_kinh_cac").get("perk", {}))
	return mini(
		int(pk.get("extra_shelf_cap", 2)),
		(
			int(pk.get("extra_shelf_r4", 2))
			if _Catalog.effective_refinement(gd, rec) >= int(pk.get("extra_shelf_r4_min_r", 4))
			else int(pk.get("extra_shelf_base", 1))
		)
	)


## Returns `dan_lo` regional hall-level equivalent (`max` in [param region_id]).
static func region_craft_ps_equiv(gd: GameData, db: WorldDB, region_id: String) -> float:
	return _max_region_leff(gd, db, region_id, "dan_lo", "craft_ps_hall_equiv", 1.5)


## Returns `dan_lo` seat craft bonuses at [param place_or_id] for [param player] (F5-gated).
static func seat_craft_bonus(
	gd: GameData, db: WorldDB, player: Character, place_or_id: Variant, is_unbound: bool = false
) -> Dictionary:
	var neutral := {
		"active": false,
		"perk_active": false,
		"craft_divider_pts": 0.0,
		"fuel_mult_gp": 1.0,
		"unbound_fuel_cut_bonus": 0.0,
		"grade_heat_bonus": 0.0,
		"alchemy_rho_bonus": 0.0,
		"fee": 0,
		"holder_id": "",
		"access_tier": "none",
		"label": "",
		"breakdown": null
	}
	var rec: Dictionary = _resolve_rec(gd, db, place_or_id, "dan_lo")
	var s_eff: int = _Catalog.effective_stage(rec)
	if rec.is_empty() or s_eff <= 0:
		return neutral
	var chk: Dictionary = access_check_lever(gd, db, player, _Catalog.resolve_place(db, place_or_id))
	if not bool(chk.get("ok", false)):
		neutral["access_tier"] = str(chk.get("access_tier", "refused"))
		neutral["holder_id"] = str(chk.get("holder_id", ""))
		return neutral
	var r_eff: int = _Catalog.effective_refinement(gd, rec)
	var perk_on: bool = _Catalog.is_perk_active(gd, rec)
	var kd: Dictionary = _Catalog.kind_def(gd, "dan_lo")
	var ps: Dictionary = Dictionary(kd.get("per_stage", {}))
	var pk: Dictionary = Dictionary(kd.get("perk", {}))
	var div_pts: float = l_eff(float(ps.get("seat_craft_divider", 4.0)), s_eff, r_eff)
	var fuel_mult: float = 1.0
	var unb_cut: float = 0.0
	var gh_bonus: float = 0.0
	var rho_bonus: float = 0.0
	if perk_on:
		if is_unbound:
			unb_cut = a_cap(
				true, r_eff, float(pk.get("unbound_fuel_cut_m", 0.12)), float(pk.get("unbound_fuel_cut_c", 0.5))
			)
		else:
			var f_floor: float = float(pk.get("fuel_floor", 0.70))
			fuel_mult = f_floor + (1.0 - f_floor) * h_red(float(1 + r_eff), float(pk.get("fuel_c", 0.25)))
		gh_bonus = a_cap(true, r_eff, float(pk.get("grade_heat_m", 0.08)), float(pk.get("grade_heat_c", 0.5)))
		rho_bonus = a_cap(true, r_eff, float(pk.get("alchemy_rho_m", 0.05)), float(pk.get("alchemy_rho_c", 0.5)))
	var lbl: String = (
		str(kd.get("perk_name_en", "Earth-Vein Master Kiln")) if perk_on else str(kd.get("name_en", "Great Furnace"))
	)
	var bd := Breakdown.new("Great Furnace (Đan Lô)")
	bd.add("Seat craft divider", div_pts)
	if perk_on and not is_unbound:
		bd.mul(lbl + " fuel", fuel_mult)
	return {
		"active": true,
		"perk_active": perk_on,
		"craft_divider_pts": div_pts,
		"fuel_mult_gp": fuel_mult,
		"unbound_fuel_cut_bonus": unb_cut,
		"grade_heat_bonus": gh_bonus,
		"alchemy_rho_bonus": rho_bonus,
		"fee": int(chk.get("fee", 0)),
		"holder_id": str(chk.get("holder_id", "")),
		"access_tier": str(chk.get("access_tier", "")),
		"label": lbl,
		"breakdown": bd
	}


## Returns `tinh_that` battle-scar density loss multiplier `H_red(E, 0.40)`.
static func scar_mult(gd: GameData, db: WorldDB, place_or_id: Variant) -> float:
	var rec: Dictionary = _resolve_rec(gd, db, place_or_id, "tinh_that")
	var e_val: float = eff_scale_e(gd, rec)
	if rec.is_empty() or e_val <= 0.0:
		return 1.0
	return h_red(e_val, float(Dictionary(_Catalog.kind_def(gd, "tinh_that").get("per_stage", {})).get("scar_c", 0.40)))


## Returns `tinh_that` residence `max_grade` lift (`{lift, cap, active}`).
static func max_grade_lift(gd: GameData, db: WorldDB, place_or_id: Variant) -> Dictionary:
	var rec: Dictionary = _resolve_rec(gd, db, place_or_id, "tinh_that")
	var s_eff: int = _Catalog.effective_stage(rec)
	if rec.is_empty() or s_eff <= 0:
		return {"lift": 0, "cap": 5, "active": false}
	var ps: Dictionary = Dictionary(_Catalog.kind_def(gd, "tinh_that").get("per_stage", {}))
	var by_s: Array = Array(ps.get("max_grade_by_stage", [1, 2]))
	var lift: int = int(by_s[clampi(s_eff - 1, 0, by_s.size() - 1)]) if not by_s.is_empty() else 0
	return {"lift": lift, "cap": int(ps.get("max_grade_cap", 5)), "active": lift > 0}


## Computes effective residence `max_grade` at [param place_or_id], applying `tinh_that` lift capped at `5`.
static func effective_max_grade(gd: GameData, db: WorldDB, place_or_id: Variant) -> int:
	var place: Dictionary = _Catalog.resolve_place(db, place_or_id)
	var base_g: int = int(MapWorks.cfg(gd).get("max_grade", {}).get(str(place.get("kind", "")), 1))
	if db == null or db.count(_Catalog.TABLE) == 0 or place.is_empty():
		return base_g
	var ml: Dictionary = max_grade_lift(gd, db, place)
	return mini(int(ml.cap), base_g + int(ml.lift)) if bool(ml.active) else base_g


## Returns `tinh_that` Still-Mind Breakthrough Pavilion bonus at [param place_or_id] for [param player].
static func breakthrough_pavilion_bonus(
	gd: GameData, db: WorldDB, player: Character, place_or_id: Variant
) -> Dictionary:
	var st: Dictionary = is_active_perk_enabled(gd, db, player, place_or_id, "tinh_that", false)
	if not bool(st.active):
		return {
			"active": false,
			"q_extras_pp": 0.0,
			"backlash_mult": 1.0,
			"fee": int(st.fee),
			"holder_id": str(st.holder_id),
			"access_tier": str(st.access_tier),
			"label": "",
			"breakdown": null
		}
	var r_eff: int = int(st.refinement)
	var kd: Dictionary = _Catalog.kind_def(gd, "tinh_that")
	var pk: Dictionary = Dictionary(kd.get("perk", {}))
	var q_pp: float = a_cap(true, r_eff, float(pk.get("q_extras_pp_m", 3.0)), float(pk.get("q_extras_c", 0.5)))
	var bl_m: float = h_red(float(1 + r_eff), float(pk.get("backlash_c", 0.25)))
	var lbl: String = str(kd.get("perk_name_en", "Still-Mind Breakthrough Pavilion"))
	var bd := Breakdown.new("Breakthrough Pavilion (Tĩnh Thất)")
	bd.add(lbl, q_pp / 100.0)
	return {
		"active": true,
		"q_extras_pp": q_pp,
		"backlash_mult": bl_m,
		"fee": int(st.fee),
		"holder_id": str(st.holder_id),
		"access_tier": str(st.access_tier),
		"label": lbl,
		"breakdown": bd
	}


## Structured Formula F1 `Breakdown.to_dict()` for stage/refinement step [param e].
static func cost_breakdown(gd: GameData, k: String, e: int, free_lvl: int) -> Dictionary:
	var bd := Breakdown.new("Stage Cost")
	bd.base("Base step cost", _Catalog.base_cost(gd, k, e))
	var over: int = maxi(0, e - free_lvl)
	if over > 0:
		bd.mul(
			"Above free level (%d > %d)" % [e, free_lvl],
			pow(float(_Catalog.constants(gd).get("track_surcharge", 2.0)), float(over))
		)
	bd.clamp_to(0.0, float(_Catalog.cost_int_guard(gd)), "Overflow guard", "ceil")
	var out: Dictionary = bd.to_dict()
	out["total"] = float(_Catalog.stage_cost(gd, k, e, free_lvl))
	return out


## Structured Formula F6 `Breakdown.to_dict()` for repairing [param damaged_stage].
static func repair_cost_breakdown(gd: GameData, k: String, damaged_stage: int, free_lvl: int) -> Dictionary:
	var bd := Breakdown.new("Repair Cost")
	bd.base("Stage %d cost" % damaged_stage, float(_Catalog.stage_cost(gd, k, damaged_stage, free_lvl)))
	bd.mul("Repair fraction", float(_Catalog.constants(gd).get("repair_frac", 0.5)))
	bd.clamp_to(0.0, float(_Catalog.cost_int_guard(gd)), "Overflow guard", "ceil")
	var out: Dictionary = bd.to_dict()
	out["total"] = float(_Sim.repair_cost(gd, k, damaged_stage, free_lvl))
	return out


## Structured Formula F2 `Breakdown.to_dict()` for seasonal upkeep.
static func upkeep_breakdown(
	gd: GameData, k: String, s: int, r: int, is_player_ground: bool, tho_purity: float = 0.0
) -> Dictionary:
	var bd := Breakdown.new("Seasonal Upkeep")
	if gd == null or k == "" or s <= 0 or not _Catalog.is_upkept(gd, k):
		bd.base("Permanent (0 upkeep)", 0.0)
		return bd.to_dict()
	bd.base("Cumulative base cost", _Catalog.cumulative_base_cost(gd, k, s, r))
	bd.mul("Seasonal upkeep rate", float(_Catalog.constants(gd).get("u_gp", 0.005)))
	var guard: float = float(_Catalog.cost_int_guard(gd))
	if is_player_ground:
		var cut: float = _Sim.tho_upkeep_cut(gd, tho_purity)
		if cut > 0.0:
			bd.add_pct("Earth purity discount", -cut * 100.0)
		bd.clamp_to(1.0, guard, "Minimum upkeep", "range")
		var out_pg: Dictionary = bd.to_dict()
		out_pg["total"] = float(_Catalog.upkeep_player_ground(gd, k, s, r, tho_purity))
		return out_pg
	bd.clamp_to(0.0, guard, "Overflow guard", "ceil")
	var out_s: Dictionary = bd.to_dict()
	out_s["total"] = float(_Catalog.upkeep_season(gd, k, s, r))
	return out_s


static func _push_leff_lever(
	out: Array[Dictionary],
	ps: Dictionary,
	id: String,
	key: String,
	def_v: float,
	fmt: String,
	agg: String,
	title: String,
	s_eff: int,
	r_eff: int,
	scale_txt: float = 1.0
) -> void:
	var per: float = float(ps.get(key, def_v))
	var val: float = l_eff(per, s_eff, r_eff)
	out.append(
		_lever_entry(
			id, "gp.lever." + id, val, fmt % (val * scale_txt), agg, _make_lever_bd(title, per, s_eff, r_eff, val)
		)
	)


static func _push_hred_lever(
	out: Array[Dictionary],
	ps: Dictionary,
	id: String,
	key: String,
	def_c: float,
	agg: String,
	title: String,
	base_lbl: String,
	mul_lbl: String,
	e_arg: float
) -> void:
	var mult: float = h_red(e_arg, float(ps.get(key, def_c)))
	var bd := Breakdown.new(title)
	bd.base(base_lbl, 1.0)
	if e_arg > 0.0:
		bd.mul(mul_lbl, mult)
	out.append(_lever_entry(id, "gp.lever." + id, mult, "×%.3f" % mult, agg, bd))


## Structured Formula F4 per-stage lever breakdown list.
static func lever_breakdowns_for(gd: GameData, db: WorldDB, place: Dictionary, rec: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var kind: String = str(rec.get("kind", ""))
	if gd == null or rec.is_empty() or kind == "":
		return out
	var ps: Dictionary = Dictionary(_Catalog.kind_def(gd, kind).get("per_stage", {}))
	var s_eff: int = _Catalog.effective_stage(rec)
	var r_eff: int = _Catalog.effective_refinement(gd, rec)
	var e_arg: float = eff_scale_e(gd, rec)
	match kind:
		"tu_linh_dai_tran":
			_push_leff_lever(
				out, ps, "density_d2u", "density_d2u", 0.12, "+%.2f", "place", "Place Density", s_eff, r_eff
			)
		"linh_mach_cu":
			_push_leff_lever(
				out, ps, "density_d2p", "density_d2p", 0.05, "+%.2f", "place", "Place Density", s_eff, r_eff
			)
			_push_leff_lever(
				out,
				ps,
				"vein_element_push",
				"vein_element_push",
				5.0,
				"+%.1f",
				"place",
				"Vein Element Share",
				s_eff,
				r_eff
			)
		"linh_dien":
			_push_leff_lever(
				out, ps, "herb_out", "herb_out", 150.0, "+%.0f", "sum", "Province Herb Output", s_eff, r_eff
			)
			_push_leff_lever(
				out, ps, "cap_b", "cap_b", 0.04, "+%.1f%%", "sum", "Population Capacity", s_eff, r_eff, 100.0
			)
		"thien_the":
			_push_leff_lever(out, ps, "infra", "infra", 300.0, "+%.0f", "sum", "Province Infrastructure", s_eff, r_eff)
			_push_hred_lever(
				out,
				ps,
				"terrain_cost",
				"terrain_cost_c",
				0.15,
				"min",
				"Mountain Terrain Cost",
				"Base cost multiplier",
				"Cloud Ladder reduction",
				e_arg
			)
		"thuong_hoi_quan":
			_push_leff_lever(out, ps, "infra", "infra", 350.0, "+%.0f", "sum", "Province Infrastructure", s_eff, r_eff)
			_push_leff_lever(
				out, ps, "trade_equiv", "trade_equiv", 0.5, "+%.2f", "max", "Trade Track Equivalent", s_eff, r_eff
			)
		"hai_de":
			_push_leff_lever(out, ps, "infra", "infra", 400.0, "+%.0f", "sum", "Province Infrastructure", s_eff, r_eff)
			_push_hred_lever(
				out,
				ps,
				"port_speed",
				"port_speed_c",
				0.12,
				"min",
				"Port Route Time",
				"Base travel time",
				"Harbour Works speed",
				e_arg
			)
		"ho_thanh_dai_tran":
			_push_hred_lever(
				out,
				ps,
				"shock_reduction",
				"shock_c",
				0.25,
				"min",
				"Raid & Tide Shock",
				"Base shock damage",
				"Warding Wall mitigation",
				e_arg
			)
			_push_leff_lever(
				out,
				ps,
				"military_equiv",
				"military_equiv",
				0.5,
				"+%.2f",
				"max",
				"Military Track Equivalent",
				s_eff,
				r_eff
			)
		"tang_kinh_cac":
			_push_leff_lever(
				out,
				ps,
				"intake_tier_roll",
				"intake_tier_roll",
				0.15,
				"+%.2f",
				"max",
				"Disciple Intake Tier",
				s_eff,
				r_eff
			)
			_push_leff_lever(
				out,
				ps,
				"institutions_equiv",
				"institutions_equiv",
				1.0,
				"+%.2f",
				"max",
				"Institutions Equivalent",
				s_eff,
				r_eff
			)
		"dan_lo":
			_push_leff_lever(
				out,
				ps,
				"craft_ps_hall_equiv",
				"craft_ps_hall_equiv",
				1.5,
				"+%.2f",
				"max",
				"Craft Hall Equivalent",
				s_eff,
				r_eff
			)
			var div: float = maxf(1.0, float(ps.get("seat_craft_divider", 4.0)))
			var seat_b: float = e_arg / div
			var bd_sc := Breakdown.new("Seat Craft Bonus")
			bd_sc.base("Effective stage scale", e_arg)
			bd_sc.mul("Seat craft divider", 1.0 / div)
			out.append(
				_lever_entry(
					"seat_craft_divider", "gp.lever.seat_craft_divider", seat_b, "+%.2f" % seat_b, "place", bd_sc
				)
			)
		"tinh_that":
			_push_hred_lever(
				out,
				ps,
				"scar_reduction",
				"scar_c",
				0.40,
				"place",
				"Breakthrough Scar Risk",
				"Base scar severity",
				"Sanctuary calm",
				e_arg
			)
			var mg_arr: Array = Array(ps.get("max_grade_by_stage", [1, 2]))
			var lift: int = (
				int(mg_arr[clampi(s_eff - 1, 0, mg_arr.size() - 1)]) if (s_eff >= 1 and not mg_arr.is_empty()) else 0
			)
			var bd_mg := Breakdown.new("Abode Max Grade Lift")
			bd_mg.base("Stage %d max grade lift" % s_eff, float(lift))
			bd_mg.clamp_to(0.0, float(ps.get("max_grade_cap", 5)), "Max grade ceiling", "ceil")
			out.append(
				_lever_entry("max_grade_lift", "gp.lever.max_grade_lift", float(lift), "+%d" % lift, "place", bd_mg)
			)
	return out


static func _make_lever_bd(title: String, per_stage: float, s_eff: int, r_eff: int, val: float) -> Breakdown:
	var bd := Breakdown.new(title)
	bd.base("Per stage", per_stage)
	bd.mul("Stage scale (s + ln(1+R))", float(s_eff) + (log(1.0 + float(r_eff)) if s_eff > 0 else 0.0))
	bd.total = val
	return bd


static func _lever_entry(
	id: String, label_key: String, value: float, value_text: String, aggregation: String, bd: Breakdown
) -> Dictionary:
	var d: Dictionary = bd.to_dict()
	return {
		"id": id,
		"label_key": label_key,
		"value": value,
		"value_text": value_text,
		"aggregation": aggregation,
		"breakdown": d,
		"breakdown_steps": Array(d.get("steps", [])).duplicate(true)
	}


## Structured Formula F4 Signature Landmark Perk `Breakdown.to_dict()`.
static func perk_breakdown_for(
	gd: GameData, kind: String, rec: Dictionary = {}, preview_at_completion: bool = false
) -> Dictionary:
	if gd == null or kind == "":
		return Breakdown.new("Signature Perk").to_dict()
	var pk: Dictionary = Dictionary(_Catalog.kind_def(gd, kind).get("perk", {}))
	var active: bool = _Catalog.is_perk_active(gd, rec) if not rec.is_empty() else false
	var use_active: bool = active or preview_at_completion
	var r_eff: int = _Catalog.effective_refinement(gd, rec) if active else 0
	var r1: float = float(1 + r_eff)
	var bd := Breakdown.new(str(pk.get("name_en", kind)))
	match kind:
		"tu_linh_dai_tran":
			bd.base("Settled density cap", 1.80)
			bd.add(
				"Qi Spiral Convergence lift",
				a_cap(
					use_active,
					r_eff,
					float(pk.get("settled_density_cap_m", 0.30)),
					float(pk.get("settled_density_cap_c", 0.5))
				)
			)
			bd.clamp_to(0.0, 2.10, "Asymptotic cap (< 2.10)", "ceil")
			bd.mul(
				"Tụ Linh Trận yearly upkeep multiplier",
				h_red(r1, float(pk.get("layer1_array_upkeep_c", 0.20))) if use_active else 1.0
			)
		"linh_mach_cu":
			bd.base("Herb fit miss divisor (1 + c*(1+R))", 1.0 + float(pk.get("herb_fit_cm", 0.25)) * r1)
			bd.mul(
				"Reserve drain multiplier (excl. spirit stone mines)",
				h_red(r1, float(pk.get("reserve_drain_c", 0.25))) if use_active else 1.0
			)
		"linh_dien":
			bd.base("Blight loss multiplier", h_red(r1, float(pk.get("blight_c", 0.40))) if use_active else 1.0)
			bd.add(
				"Private spirit field age boost",
				a_cap(use_active, r_eff, float(pk.get("field_age_m", 0.10)), float(pk.get("field_age_c", 0.5)))
			)
		"thien_the":
			bd.base("Mountain hazard multiplier", h_red(r1, float(pk.get("hazard_c", 0.30))) if use_active else 1.0)
			bd.add(
				"Arrival ETA bonus",
				a_cap(use_active, r_eff, float(pk.get("arrival_eta_m", 0.20)), float(pk.get("arrival_eta_c", 0.5)))
			)
		"thuong_hoi_quan":
			var bm_floor: float = float(pk.get("bm_floor", 1.30))
			var bm_base: float = float(pk.get("bm_base", 1.50))
			bd.base("Slippage multiplier", h_red(r1, float(pk.get("slip_dp_c", 0.35))) if use_active else 1.0)
			bd.mul(
				"Broker margin (floor 1.30, buy floor 0.84)",
				bm_floor + (bm_base - bm_floor) * h_red(r1, float(pk.get("bm_c", 0.25))) if use_active else bm_base
			)
		"hai_de":
			bd.base("Port hazard multiplier", h_red(r1, float(pk.get("port_hazard_c", 0.35))) if use_active else 1.0)
			bd.mul("Water trade tau multiplier", h_red(r1, float(pk.get("water_tau_c", 0.25))) if use_active else 1.0)
		"ho_thanh_dai_tran":
			bd.base(
				"Seat defense bonus",
				a_cap(use_active, r_eff, float(pk.get("def_m", 0.08)), float(pk.get("def_c", 0.5)))
			)
			bd.mul("Province setback multiplier", h_red(r1, float(pk.get("setback_c", 0.50))) if use_active else 1.0)
		"tang_kinh_cac":
			var extra_s: int = (
				int(pk.get("extra_shelf_r4", 2))
				if r_eff >= int(pk.get("extra_shelf_r4_min_r", 4))
				else int(pk.get("extra_shelf_base", 1))
			)
			bd.base(
				"Study mastery bonus",
				a_cap(use_active, r_eff, float(pk.get("mastery_m", 0.25)), float(pk.get("mastery_c", 0.5)))
			)
			bd.add("Extra archive shelf slots", float(extra_s if use_active else 0))
		"dan_lo":
			var f_floor: float = float(pk.get("fuel_floor", 0.70))
			bd.base(
				"Fuel multiplier (floor 0.70, Unbound < 0.40 cut)",
				f_floor + (1.0 - f_floor) * h_red(r1, float(pk.get("fuel_c", 0.25))) if use_active else 1.0
			)
			bd.add(
				"Grade heat bonus",
				a_cap(use_active, r_eff, float(pk.get("grade_heat_m", 0.08)), float(pk.get("grade_heat_c", 0.5)))
			)
			bd.add(
				"Alchemy rho bonus",
				a_cap(use_active, r_eff, float(pk.get("alchemy_rho_m", 0.05)), float(pk.get("alchemy_rho_c", 0.5)))
			)
		"tinh_that":
			var bt_r: Dictionary = gd.breakthrough_rules()
			var ceil_pp: float = float(bt_r.get("q_extras_ceiling_pp", 10.0))
			var knee_pp: float = ceil_pp * float(bt_r.get("q_extras_soft_knee_frac", 0.6))
			bd.base(
				(
					"Breakthrough q_extras (+pp; C1 soft-knee from %.1f pp, >%.0f pp mitigates backlash)"
					% [knee_pp, ceil_pp]
				),
				a_cap(use_active, r_eff, float(pk.get("q_extras_pp_m", 3.0)), float(pk.get("q_extras_c", 0.5)))
			)
			bd.mul("Backlash multiplier", h_red(r1, float(pk.get("backlash_c", 0.25))) if use_active else 1.0)
	return bd.to_dict()


## Structured Formula F5 outsider fee `Breakdown.to_dict()`.
static func fee_breakdown_for(gd: GameData, player: Character, kind: String, chk: Dictionary) -> Dictionary:
	var bd := Breakdown.new("Outsider Access Fee")
	var tier: String = str(chk.get("access_tier", "none"))
	var fee: int = int(chk.get("fee", 0))
	if tier != "outsider" or fee <= 0:
		bd.base("Access tier (%s)" % tier, 0.0)
		return bd.to_dict()
	var c: Dictionary = _Catalog.constants(gd)
	var r_scales: Array = c.get("realm_fee_scale", [1, 5, 30, 150, 750])
	var o_dial: int = int(chk.get("open_dial", 2))
	var o_mults: Array = c.get("openness_fee_mult", [0.0, 2.0, 1.5, 1.2, 1.0])
	var st: float = float(chk.get("standing", 0.0))
	var st_mult: float = (
		float(c.get("standing_discount_friendly", 0.5))
		if st >= float(c.get("friendly_standing", 40))
		else (1.0 - float(c.get("standing_slope", 0.002)) * st)
	)
	bd.base("Base fee", float(int(_Catalog.kind_def(gd, kind).get("fee_base", 0))))
	bd.mul(
		"Realm fee scale", float(r_scales[clampi(player.realm_index if player != null else 0, 0, r_scales.size() - 1)])
	)
	bd.mul("Openness O%d multiplier" % o_dial, float(o_mults[clampi(o_dial, 1, o_mults.size() - 1)]))
	bd.mul("Standing multiplier (St %.0f)" % st, st_mult)
	bd.clamp_to(1.0, INF, "Minimum outsider fee", "floor")
	var out: Dictionary = bd.to_dict()
	out["total"] = float(fee)
	return out


## Structured Formula F6 setback probability `Breakdown.to_dict()` for [param province_id].
static func setback_breakdown_for(
	gd: GameData, db: WorldDB, province_id: String, cause: String = "beast_tide"
) -> Dictionary:
	var bd := Breakdown.new("Setback Risk")
	if gd == null:
		return bd.to_dict()
	var c: Dictionary = _Catalog.constants(gd)
	var prov: Dictionary = db.peek_record(Provinces.TABLE, province_id) if (db != null and province_id != "") else {}
	var wall_lvl: int = _Sim.wall_level_in_province(gd, prov)
	var ward_f: float = _Sim.ward_factor_in_province(gd, db, province_id)
	bd.base("Base setback chance (%s)" % cause, float(Dictionary(c.get("p_base", {})).get(cause, 0.25)))
	if wall_lvl > 0:
		bd.mul(
			"Province warding walls (lv %d)" % wall_lvl,
			1.0 / (1.0 + float(c.get("wall_setback_k", 0.20)) * float(wall_lvl))
		)
	if ward_f < 1.0:
		bd.mul("Warding Wall monument dome", ward_f)
	bd.clamp_to(0.0, 1.0, "Probability bounds", "range")
	return bd.to_dict()
